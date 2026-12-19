#!/usr/bin/env node
// CAPTURES DU RELAIS WEB POUR LE MANUEL ADMINISTRATEUR : un relais RÉEL (Laravel + Livewire), peuplé par ses vraies routes d'API, photographié page par page.
//
// Ce que fait le script (reproductible, sans rien committer de secret) :
//   1. prépare un relais jetable : `.env` engendré (SQLite hors dépôt, secret de la mère tiré au hasard, messagerie vers un faux serveur SMTP local),
//      `php artisan migrate:fresh`, compte superadmin par `php artisan relais:superadmin` ;
//   2. démarre `php artisan serve` sur 127.0.0.1:8123 (le PID est noté, le serveur est arrêté à la fin) ;
//   3. PEUPLE le relais comme le feraient la mère, deux mobiles et le navigateur d'un patient : activation de la mère, battement, codes d'appairage,
//      appairage de deux mobiles, enveloppes chiffrées (vers la mère, vers les mobiles, journal, copie), indicateurs et instantané de la clinique (signé
//      HMAC), SMS déposés, lien de satisfaction, copies de sauvegarde hors site, tâche planifiée `relais:surveiller`, `relais:sms-envoyer` ;
//   4. photographie CHAQUE page et chaque étape d'un parcours (Chromium, 1440 px de large, thème clair ; variantes étroites à 390 px) :
//      `docs/manuels/src/admin/captures/relais-NN-sujet.png` + `.json` des repères au format de `docs/manuels/generer.mjs` (boutons, champs, cartes,
//      pastilles, lignes de tableau, messages) ;
//   5. TEST DE COUVERTURE : le script ÉCHOUE si une page du panneau (`php artisan route:list`) ou une entrée de l'inventaire n'a pas son PNG.
//
// Les données sont FICTIVES (noms inventés, numéros non composables, secret et clé tirés au hasard à chaque passage) : le manuel le dit.
// Aucun mot de passe réel n'apparaît : celui du compte de démonstration est écrit ci-dessous, il ne sert qu'à ce relais jetable.
//
// Prérequis : PHP >= 8.2, `cd apps/web && composer install` (vendor/ présent), Node >= 22, module `playwright` installé HORS du dépôt, par exemple
//   npm install --prefix %TEMP%\pw3 playwright@1.55.0        puis       set NODE_PATH=%TEMP%\pw3\node_modules
// Chromium : celui de Playwright, sinon CHROMIUM_EXE=<chemin de chrome.exe> (ex. ...\ms-playwright\chromium-1155\chrome-win\chrome.exe).
//
// Commande (depuis la racine du dépôt) :
//   node tools/manuel/capturer-relais.mjs                 # tout refaire
//   node tools/manuel/capturer-relais.mjs --verifier      # ne photographie rien : vérifie seulement la couverture des PNG existants
// Variables : RELAIS_PORT (8123), RELAIS_TRAVAIL (dossier temporaire du relais jetable), CHROMIUM_EXE.
import { createRequire } from 'node:module';
import { spawn, spawnSync } from 'node:child_process';
import { createServer } from 'node:net';
import { createHmac, createHash, randomBytes, generateKeyPairSync, webcrypto } from 'node:crypto';
import { existsSync, mkdirSync, readFileSync, writeFileSync, rmSync, readdirSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { tmpdir } from 'node:os';

const require = createRequire(import.meta.url);
const RACINE = resolve(dirname(fileURLToPath(import.meta.url)), '..', '..');
const WEB = join(RACINE, 'apps', 'web');
const SORTIE = join(RACINE, 'docs', 'manuels', 'src', 'admin', 'captures');
const PORT = Number(process.env.RELAIS_PORT || 8123);
const BASE = `http://127.0.0.1:${PORT}`;
const PORT_SMTP = 2526;
const TRAVAIL = process.env.RELAIS_TRAVAIL || join(tmpdir(), 'relais-manuel-m3');
const COURRIEL = 'administrateur@exemple.bj';
const MDP = 'demo-relais-2026';
const NOUVEAU_MDP = 'nouveau-mot-de-passe-2026';
const SECRET_MERE = randomBytes(32).toString('hex');
const MARQUE_ENV = '# GENERE PAR tools/manuel/capturer-relais.mjs (relais jetable, ignoré par git)';

// ------------------------------------------------------------------------------------------------------------------------------------------------
// L'INVENTAIRE : chaque page du relais accessible à un humain, avec le PNG attendu (préfixe relais-NN-sujet). Miroir de docs/modifications/manuel-m3-inventaire.md.
// `route` : nom de la route Laravel (null = page publique ou erreur). La couverture exige un PNG pour chaque entrée ET pour chaque route GET « panneau.* ».
export const INVENTAIRE = [
  { page: 'connexion', route: 'panneau.connexion', png: ['01-connexion', '02-connexion-etroite', '03-connexion-refusee', '04-connexion-oeil'] },
  { page: 'tableau', route: 'panneau.tableau', png: ['05-tableau'] },
  { page: 'clinique', route: 'panneau.clinique', png: ['06-tableau-clinique'] },
  { page: 'synchronisation', route: 'panneau.synchronisation', png: ['07-synchronisation', '08-synchronisation-historique'] },
  { page: 'alertes', route: 'panneau.alertes', png: ['09-alertes', '10-alertes-test'] },
  { page: 'appareils', route: 'panneau.appareils', png: ['11-appareils', '12-appareils-revoque'] },
  { page: 'boites', route: 'panneau.boites', png: ['13-boites'] },
  { page: 'codes', route: 'panneau.codes', png: ['14-codes', '15-codes-nouveau'] },
  { page: 'indicateurs', route: 'panneau.indicateurs', png: ['16-indicateurs'] },
  { page: 'consultation', route: 'panneau.consultation', png: ['17-consultation-vide', '18-consultation-cle-fausse', '19-consultation-dossiers', '20-consultation-recherche', '21-consultation-coffre'] },
  { page: 'journal', route: 'panneau.journal', png: ['22-journal'] },
  { page: 'superadmin', route: 'panneau.superadmin', png: ['23-superadmin', '24-superadmin-sms', '25-superadmin-sms-envoyes', '26-superadmin-sms-vonage', '27-superadmin-mdp-refuse', '28-superadmin-mdp-oeil', '29-superadmin-mdp-change'] },
  { page: 'opacite', route: 'panneau.opacite', png: ['30-opacite'] },
  { page: 'parametres', route: 'panneau.parametres', png: ['31-parametres', '32-parametres-synchro', '33-parametres-smtp', '34-parametres-smtp-enregistre', '35-parametres-smtp-test', '36-parametres-smtp-echec', '37-parametres-recuperation', '38-parametres-coffre-envoye'] },
  { page: 'hebergement', route: 'panneau.hebergement', png: ['39-hebergement'] },
  { page: 'securite', route: 'panneau.securite', png: ['51-securite'] },
  { page: 'sauvegarde', route: 'panneau.sauvegarde', png: ['40-sauvegarde', '41-sauvegarde-export', '42-sauvegarde-horssite', '43-sauvegarde-limites-refus'] },
  { page: 'satisfaction', route: null, png: ['44-satisfaction', '45-satisfaction-etroite', '46-satisfaction-merci', '47-satisfaction-invalide'] },
  { page: 'menu-etroit', route: null, png: ['48-menu-tiroir-etroit'] },
  { page: 'deconnexion', route: null, png: ['49-deconnexion', '50-erreur-404'] },
];
// Routes GET du panneau qui ne sont pas des pages : points d'API JSON appelés par la page elle-même (couverts par la page qui les appelle).
// `panneau.totp` : saisie du code de la double authentification, servie seulement à une session dont la double authentification est ACTIVE (le relais jetable n'en active aucune) : pas de capture.
const ROUTES_SANS_PAGE = new Set(['panneau.consultation.appareils', 'panneau.consultation.enveloppes', 'panneau.consultation.reglage', 'panneau.smtp', 'panneau.totp']);

// ------------------------------------------------------------------------------------------------------------------------------------------------
const journal = (m) => console.log(`[relais-manuel] ${m}`);
const dormir = (ms) => new Promise((r) => setTimeout(r, ms));

function lirePngAttendus() {
  const attendus = INVENTAIRE.flatMap((e) => e.png.map((p) => ({ page: e.page, nom: `relais-${p}` })));
  return attendus;
}

/** Le test de couverture : un PNG (et son JSON de repères) par entrée de l'inventaire, et une entrée par route de page du panneau. */
function verifierCouverture(avecRoutes = true) {
  const manque = [];
  for (const { page, nom } of lirePngAttendus()) {
    for (const ext of ['png', 'json']) if (!existsSync(join(SORTIE, `${nom}.${ext}`))) manque.push(`${page} : ${nom}.${ext}`);
  }
  if (avecRoutes) {
    const r = spawnSync('php', ['artisan', 'route:list', '--json'], { cwd: WEB, encoding: 'utf8', env: { ...process.env, ...envRelais() } });
    if (r.status !== 0) manque.push(`route:list impossible : ${(r.stderr || '').slice(0, 200)}`);
    else {
      const routes = JSON.parse(r.stdout).filter((x) => /(^|\|)GET/.test(x.method) && x.name && x.name.startsWith('panneau.'));
      const couvertes = new Set(INVENTAIRE.map((e) => e.route).filter(Boolean));
      for (const x of routes) if (!couvertes.has(x.name) && !ROUTES_SANS_PAGE.has(x.name)) manque.push(`route du panneau sans entrée d'inventaire : ${x.name} (${x.uri})`);
    }
  }
  const png = existsSync(SORTIE) ? readdirSync(SORTIE).filter((f) => /^relais-.*\.png$/.test(f)) : [];
  journal(`couverture : ${lirePngAttendus().length} captures attendues, ${png.length} PNG « relais-* » présents.`);
  if (manque.length) {
    console.error('COUVERTURE INCOMPLÈTE :\n - ' + manque.join('\n - '));
    process.exit(1);
  }
  journal('couverture complète : chaque page de l’inventaire a son PNG et ses repères.');
}

if (process.argv.includes('--verifier')) {
  verifierCouverture();
  process.exit(0);
}

// ------------------------------------------------------------------------------------------------------------------------------------------------
// 1. Le relais jetable
function envRelais(pilote = 'journal') {
  return {
    APP_ENV: 'local', APP_DEBUG: 'false', APP_URL: BASE, DB_CONNECTION: 'sqlite', DB_DATABASE: join(TRAVAIL, 'relais.sqlite'),
    RELAIS_SECRET_MERE: SECRET_MERE, MAIL_MAILER: 'log', RELAIS_SMS_PILOTE: pilote, SESSION_DRIVER: 'database', CACHE_STORE: 'database', QUEUE_CONNECTION: 'database',
  };
}

function ecrireEnv(pilote = 'journal') {
  const f = join(WEB, '.env');
  if (existsSync(f) && !readFileSync(f, 'utf8').startsWith(MARQUE_ENV)) {
    console.error(`Un .env qui n'est pas celui de ce script existe déjà dans apps/web : le sauvegarder ou le retirer (jamais écrasé sans le dire).`);
    process.exit(2);
  }
  let t = readFileSync(join(WEB, '.env.example'), 'utf8');
  const cle = readFileSync(join(WEB, '.env'), 'utf8').match(/^APP_KEY=(.*)$/m);
  const poser = (k, v) => {
    const re = new RegExp(`^${k}=.*$`, 'm');
    t = re.test(t) ? t.replace(re, `${k}=${v}`) : `${t.trimEnd()}\n${k}=${v}\n`;
  };
  for (const [k, v] of Object.entries(envRelais(pilote))) poser(k, v);
  poser('APP_KEY', cle && cle[1] ? cle[1] : 'base64:' + randomBytes(32).toString('base64'));
  writeFileSync(f, `${MARQUE_ENV}\n${t}`);
}

function artisan(args, { env = {}, silencieux = false } = {}) {
  const r = spawnSync('php', ['artisan', ...args], { cwd: WEB, encoding: 'utf8', env: { ...process.env, ...envRelais(), ...env } });
  if (!silencieux && r.status !== 0) {
    console.error(`php artisan ${args.join(' ')} a échoué :\n${r.stdout}\n${r.stderr}`);
    process.exit(3);
  }
  return (r.stdout || '') + (r.stderr || '');
}

let serveur = null;
async function demarrerServeur() {
  serveur = spawn('php', ['artisan', 'serve', '--host=127.0.0.1', `--port=${PORT}`, '--no-reload'], { cwd: WEB, env: { ...process.env, ...envRelais(pilote) }, stdio: 'ignore', windowsHide: true });
  writeFileSync(join(TRAVAIL, 'serveur.pid'), String(serveur.pid));
  for (let i = 0; i < 80; i++) {
    try {
      const r = await fetch(`${BASE}/panneau/connexion`);
      if (r.ok) return;
    } catch { /* pas encore prêt */ }
    await dormir(500);
  }
  throw new Error('le relais ne répond pas sur ' + BASE);
}
/** Arrête le serveur par son PID (sous Windows, `artisan serve` lance un serveur PHP fils : on arrête l'arbre). */
function arreterServeur() {
  if (!serveur) return;
  if (process.platform === 'win32') spawnSync('taskkill', ['/PID', String(serveur.pid), '/T', '/F'], { stdio: 'ignore' });
  else serveur.kill('SIGTERM');
  serveur = null;
}
let pilote = 'journal';

// Faux serveur SMTP local : accepte tout, garde le dernier message (pour le coffre de la clé), sans rien envoyer hors de la machine.
const courriels = [];
let smtpActif = true;
function demarrerSmtp() {
  const s = createServer((sock) => {
    let data = false, tampon = '', msg = '';
    sock.write('220 faux-smtp.local ESMTP\r\n');
    sock.on('data', (b) => {
      tampon += b.toString('latin1');
      let i;
      while ((i = tampon.indexOf('\r\n')) >= 0) {
        const ligne = tampon.slice(0, i);
        tampon = tampon.slice(i + 2);
        if (data) {
          if (ligne === '.') { data = false; courriels.push(msg); msg = ''; sock.write('250 OK message accepté\r\n'); } else msg += ligne + '\n';
        } else if (/^(EHLO|HELO)/i.test(ligne)) sock.write('250 faux-smtp.local\r\n');
        else if (/^DATA/i.test(ligne)) { data = true; sock.write('354 envoyer\r\n'); } else if (/^QUIT/i.test(ligne)) { sock.write('221 au revoir\r\n'); sock.end(); } else sock.write('250 OK\r\n');
      }
    });
    sock.on('error', () => {});
  });
  s.listen(PORT_SMTP, '127.0.0.1');
  return s;
}
const decodeQP = (t) => t.replace(/=\r?\n/g, '').replace(/=([0-9A-F]{2})/g, (_, h) => String.fromCharCode(parseInt(h, 16)));

// ------------------------------------------------------------------------------------------------------------------------------------------------
// 3. Le peuplement par les vraies routes
const signer = (corps) => 'sha256=' + createHmac('sha256', SECRET_MERE).update(corps).digest('hex');
async function api(methode, chemin, { corps, mere = true, signe = false, bearer, brut } = {}) {
  const entetes = { Accept: 'application/json' };
  if (mere) entetes['x-mere'] = SECRET_MERE;
  if (bearer) entetes.Authorization = `Bearer ${bearer}`;
  let body;
  if (brut !== undefined) { body = brut; entetes['Content-Type'] = 'application/octet-stream'; } else if (corps !== undefined) {
    body = JSON.stringify(corps);
    entetes['Content-Type'] = 'application/json';
    if (signe) entetes['x-signature'] = signer(body);
  }
  const r = await fetch(BASE + chemin, { method: methode, headers: entetes, body });
  const txt = await r.text();
  let json = null;
  try { json = JSON.parse(txt); } catch { /* binaire ou vide */ }
  return { statut: r.status, json };
}
async function exiger(methode, chemin, opts) {
  const r = await api(methode, chemin, opts);
  if (r.statut >= 300) throw new Error(`${methode} ${chemin} → ${r.statut} ${JSON.stringify(r.json)}`);
  return r.json;
}

const uuid = () => { const h = randomBytes(16).toString('hex'); return `${h.slice(0, 8)}-${h.slice(8, 12)}-4${h.slice(13, 16)}-a${h.slice(17, 20)}-${h.slice(20)}`; };
const b64 = (o) => Buffer.from(o).toString('base64');
const b64u = (o) => Buffer.from(o).toString('base64url');

const MERE = uuid();
const MOBILE_A = uuid();
const MOBILE_B = uuid();
const CLE_CLINIQUE = randomBytes(32).toString('hex'); // clé de DÉMONSTRATION : tirée au hasard, propre à ce relais jetable
const PHRASE = 'phrase-secrete-de-demonstration';
const JETON_SATISFACTION = 'abcdefghijkmnpqrstuvwxyz';

async function chiffrerCopie(fiche, n) {
  // Même format que les postes : nonce 12 octets, ct = chiffré || étiquette GCM, AAD = « id|appareil|dir|n » (public/js/consultation.js).
  const id = uuid();
  const nonce = randomBytes(12);
  const cle = await webcrypto.subtle.importKey('raw', Buffer.from(CLE_CLINIQUE, 'hex'), { name: 'AES-GCM' }, false, ['encrypt']);
  const ct = new Uint8Array(await webcrypto.subtle.encrypt({ name: 'AES-GCM', iv: nonce, additionalData: Buffer.from(`${id}|mere|copie|${n}`), tagLength: 128 }, cle, Buffer.from(JSON.stringify(fiche))));
  return { id, appareil: 'mere', dir: 'copie', n, nonce: b64(nonce), ct: b64(ct) };
}
function enveloppeOpaque(appareil, dir, n, octets = 400 + Math.floor(Math.random() * 1500)) {
  return { id: uuid(), appareil, dir, n, nonce: b64(randomBytes(12)), ct: b64(randomBytes(octets)) };
}

async function peupler() {
  const maintenant = Date.now();
  journal('peuplement : activation de la mère et battement');
  await exiger('POST', '/mere/activer', { corps: { uuid: MERE, etiquette: 'Poste mère de la clinique (démonstration)' } });
  await exiger('POST', '/mere/battement', { corps: {} });

  journal('peuplement : codes d’appairage et deux mobiles');
  const code = (c) => createHash('sha256').update(c).digest('hex');
  await exiger('POST', '/mere/code', { corps: { hash: code('4821-7730'), profil: 'soignant', fonction: 'infirmier_de_garde', expire_le: maintenant + 15 * 60000 } });
  await exiger('POST', '/mere/code', { corps: { hash: code('5937-2204'), profil: 'reception', fonction: null, expire_le: maintenant + 15 * 60000 } });
  await exiger('POST', '/mere/code', { corps: { hash: code('1166-0498'), profil: 'soignant', fonction: 'medecin_de_garde', expire_le: maintenant - 3600000 } }); // déjà expiré
  const a = await exiger('POST', '/appairage', { mere: false, corps: { code: '4821-7730', uuid: MOBILE_A } });
  const b = await exiger('POST', '/appairage', { mere: false, corps: { code: '5937-2204', uuid: MOBILE_B } });
  const jetonA = a.jeton, jetonB = b.jeton;

  journal('peuplement : enveloppes chiffrées (opaques)');
  for (let n = 1; n <= 8; n++) await exiger('POST', '/depot', { mere: false, bearer: jetonA, corps: { enveloppe: enveloppeOpaque(MOBILE_A, 'vers_mere', n) } });
  for (let n = 1; n <= 3; n++) await exiger('POST', '/depot', { mere: false, bearer: jetonB, corps: { enveloppe: enveloppeOpaque(MOBILE_B, 'vers_mere', n) } });
  for (let n = 1; n <= 5; n++) await exiger('POST', '/depot', { corps: { enveloppe: enveloppeOpaque(MOBILE_A, 'vers_mobile', n) } });
  for (let n = 1; n <= 2; n++) await exiger('POST', '/depot', { corps: { enveloppe: enveloppeOpaque(MOBILE_B, 'vers_mobile', n) } });
  for (let n = 1; n <= 12; n++) await exiger('POST', '/depot', { corps: { enveloppe: enveloppeOpaque('mere', 'journal', n, 900) } });
  // Le mobile A relève sa boîte jusqu'au rang 9 : « Dernière relève » renseignée et boîte à jour.
  await exiger('GET', '/releve?dir=vers_mobile&appareil=' + MOBILE_A + '&depuis_n=0&limite=50', { mere: false, bearer: jetonA });

  journal('peuplement : copie chiffrée des dossiers (lisible avec la clé de démonstration)');
  const patients = [
    ['P-000101', { nom: 'LOKOSSOU', prenom: 'Mariam', sexe: 'F', naissance: '1987-03-14', quartier: 'Banikanni' }],
    ['P-000102', { nom: 'FAGBEMI', prenom: 'Rodrigue', sexe: 'M', naissance: '1975-11-02', quartier: 'Titirou' }],
    ['P-000103', { nom: 'TCHANHOUN', prenom: 'Aïcha', sexe: 'F', naissance: '2001-07-29', quartier: 'Arafat' }],
    ['P-000104', { nom: 'BIO', prenom: 'Samuel', sexe: 'M', naissance: '1992-01-08', quartier: 'Zongo' }],
    ['P-000105', { nom: 'AKPLOGAN', prenom: 'Odile', sexe: 'F', naissance: '1968-09-21', quartier: 'Madina' }],
    ['P-000106', { nom: 'ZINSOU', prenom: 'Bertrand', sexe: 'M', naissance: '2015-05-17', quartier: 'Banikanni' }],
  ];
  let n = 1;
  for (const [fiche, data] of patients) {
    const env = await chiffrerCopie({ collection: 'patients', fiche, data: { ...data, note: 'fiche de démonstration' }, archive: false, ordre: [n, n, 'mere', fiche] }, n);
    await exiger('POST', '/depot', { corps: { enveloppe: env } });
    n++;
  }

  journal('peuplement : indicateurs agrégés et instantané de la clinique');
  const fileuls = [
    { poste: 'Poste accueil', dernierContact: maintenant - 90000, retardJournal: 3, conflitsOuverts: 0, demandesImportEnAttente: 0 },
    { poste: 'Poste caisse', dernierContact: maintenant - 5 * 3600000, retardJournal: 41, conflitsOuverts: 2, demandesImportEnAttente: 1 }, // silencieux : lève l'alerte « fileul silencieux »
  ];
  for (const k of [1, 2, 3]) {
    await exiger('POST', '/mere/indicateurs', { corps: { indicateurs: { seq_max: 18400 + k * 17, protocole: 3, appareils_bloques: 0, conflits_ouverts: 2, operations_en_attente: 5 - k, enveloppes_journal: 40, fileuls } } });
    await dormir(150);
  }
  const inst = (decalage, f, p) => ({
    schema: 1, genere_le: maintenant - decalage, version_application: '1.0.0', etat_jeu: 'demonstration',
    patients: { actifs: 1204 + p, nouveaux_mois: 31 + p },
    activite_mois: { m2_consultations: 412 + 9 * p, m2_visites: 58, m2_rendezvous: 133, m3_admissions: 17 },
    facturation_mois: { factures_emises: 366 + 7 * p, montant_facture: 14250000 + f, montant_encaisse: 11980000 + f, reste_du: 2270000 },
    stock: { articles_sous_seuil: 6 - p, lots_proches_peremption: 3, lots_perimes: 0 },
    comptabilite: { echeances_en_retard: 0, brouillons_non_valides: 11 - p, prochaine_echeance_code: 'AIB', prochaine_echeance_date: '2026-12-10' },
    utilisateurs_actifs: 14, taux_occupation_lits_pct: 58 + p,
    postes: [{ appareil: 'poste-accueil', derniere_synchro: maintenant - decalage - 60000 }, { appareil: 'poste-caisse', derniere_synchro: maintenant - decalage - 7200000 }],
  });
  for (const [d, f, p] of [[3 * 3600000, 0, 0], [2 * 3600000, 380000, 1], [3600000, 720000, 2], [120000, 1100000, 3]]) await exiger('POST', '/mere/indicateurs-clinique', { signe: true, corps: { instantane: inst(d, f, p) } });

  journal('peuplement : SMS déposés (en file, pilote « journal »)');
  const sms = [
    ['rappel-0001-demo', '+22901000001', 'Clinique Baguidi : rappel de votre rendez-vous demain a 09h00.'],
    ['rappel-0002-demo', '+22901000002', 'Clinique Baguidi : rappel de votre rendez-vous demain a 10h30.'],
    ['rappel-0003-demo', '+22901000003', 'Clinique Baguidi : rappel de votre rendez-vous demain a 14h00.'],
  ];
  for (const [id, numero, texte] of sms) await exiger('POST', '/mere/sms', { signe: true, corps: { sms: { id, numero, texte } } });

  journal('peuplement : lien de satisfaction publié');
  const { publicKey } = generateKeyPairSync('x25519');
  const pk = publicKey.export({ format: 'der', type: 'spki' }).subarray(-32);
  await exiger('POST', '/mere/satisfaction/publier', { signe: true, corps: {
    jeton_hash: createHash('sha256').update(JETON_SATISFACTION).digest('hex'), ref: 'JET-0001', expire_le: new Date(maintenant + 60 * 86400000).toISOString().slice(0, 10),
    clinique: 'Clinique Baguidi', titre: 'Votre avis compte', description: 'Quelques questions sur votre passage à la clinique.',
    champs: [
      { nom: 'Q_ACCUEIL', libelle: 'Qualité de l’accueil (1 à 5)', type: 'select', requis: true, options: ['1', '2', '3', '4', '5'], lignes: 3 },
      { nom: 'Q_ATTENTE', libelle: 'Le temps d’attente vous a paru…', type: 'select', requis: true, options: ['Court', 'Acceptable', 'Trop long'], lignes: 3 },
      { nom: 'Q_COM', libelle: 'Un commentaire pour nous aider à nous améliorer ?', type: 'textarea', requis: false, options: [], lignes: 3 },
    ],
    cle_publique: b64u(pk), kid: randomBytes(8).toString('hex'),
  } });

  journal('peuplement : copies de sauvegarde hors site (blocs opaques)');
  const poserBloc = async (octets) => { const id = createHash('sha256').update(octets).digest('hex'); await exiger('PUT', `/sauvegarde/bloc/${id}`, { brut: octets }); return id; };
  const copie = async (type, jours, taille, graine) => {
    const bloc = await poserBloc(randomBytes(taille));
    const manifeste = await poserBloc(randomBytes(640));
    const id = createHash('sha256').update('copie' + type + graine).digest('hex');
    await exiger('POST', '/sauvegarde/copie', { corps: { id, type, date: maintenant - jours * 86400000, garder: 7 } });
    await exiger('POST', `/sauvegarde/copie/${id}/blocs`, { corps: { ids: [bloc, manifeste] } });
    await exiger('POST', `/sauvegarde/copie/${id}/valider`, { corps: { racine: [manifeste] } });
  };
  for (const [j, t] of [[3, 1500000], [2, 1560000], [1, 1620000], [0, 1700000]]) await copie('magasin', j, t, 'm' + j);
  await copie('fichiers', 1, 1900000, 'f1');

  journal('peuplement : tâche planifiée (alertes, passage du cron) et export');
  artisan(['relais:surveiller'], { silencieux: true });
  await dormir(300);
}

// ------------------------------------------------------------------------------------------------------------------------------------------------
// 4. Les captures
let navigateur, contexte, page;
const dejaFaites = [];

/** Rectangles utiles de la page courante, en pixels CSS de la page (origine : coin haut gauche du document). Évalué DANS la page. */
function repereDansPage() {
  const visible = (e) => { const r = e.getBoundingClientRect(); const s = getComputedStyle(e); return r.width > 1 && r.height > 1 && s.visibility !== 'hidden' && s.display !== 'none'; };
  const rect = (e) => { const r = e.getBoundingClientRect(); return [r.left + scrollX, r.top + scrollY, r.width, r.height]; };
  const txt = (e) => (e.getAttribute('aria-label') || e.innerText || e.value || '').replace(/\s+/g, ' ').trim();
  const boutons = [], cles = {};
  const poser = (k, r) => { if (k && !(k in cles)) cles[k] = r; };
  for (const e of document.querySelectorAll('button, a.btn, a.nav-lien, a.deconnexion, summary, input[type=submit]')) if (visible(e)) boutons.push({ libelle: txt(e), rect: rect(e) });
  for (const e of document.querySelectorAll('.carte > h2, .carte > div > h2, h1')) if (visible(e)) poser('carte:' + txt(e), rect(e.closest('.carte') || e));
  for (const e of document.querySelectorAll('input, select, textarea')) if (visible(e)) poser('champ:' + (e.getAttribute('aria-label') || e.id || e.name), rect(e.closest('.mdp') || e));
  for (const e of document.querySelectorAll('label.champ, label.case')) if (visible(e)) poser('champ:' + txt(e.querySelector('span') || e), rect(e));
  for (const e of document.querySelectorAll('.puce')) if (visible(e)) poser('puce:' + txt(e), rect(e));
  for (const e of document.querySelectorAll('th')) if (visible(e)) poser('col:' + txt(e), rect(e));
  for (const t of document.querySelectorAll('tbody')) [...t.querySelectorAll(':scope > tr')].forEach((tr, i) => { if (visible(tr)) poser(`ligne:${i + 1}:${t.closest('.carte')?.querySelector('h2')?.innerText.trim() || ''}`, rect(tr)); });
  for (const e of document.querySelectorAll('.message, [role=status], .erreur, [role=alert], .vide, p.note, .valeur')) if (visible(e) && txt(e)) poser((e.className.split(' ')[0] || e.getAttribute('role')) + ':' + txt(e).slice(0, 50), rect(e));
  const barre = document.querySelector('#barre');
  if (barre && visible(barre)) poser('barre', rect(barre));
  const ent = document.querySelector('.page-entete');
  if (ent && visible(ent)) poser('entete', rect(ent));
  const logo = document.querySelector('.accueil-tete');
  if (logo && visible(logo)) poser('logo', rect(logo));
  return { boutons, cles };
}

/**
 * Photographie la page courante et écrit le PNG + le JSON de repères.
 * @param {string} nom       relais-NN-sujet (sans extension)
 * @param {object} o         { region: sélecteur à cadrer ; hmax: hauteur maximale de la fenêtre ; largeur ; cles: {nom: sélecteur} repères supplémentaires }
 */
async function figer(nom, o = {}) {
  const largeur = o.largeur || 1440;
  await page.setViewportSize({ width: largeur, height: 900 });
  await page.waitForLoadState('load');
  await page.evaluate(() => document.fonts.ready);
  await dormir(o.attente || 450);
  const haut = await page.evaluate(() => Math.ceil(Math.max(document.documentElement.scrollHeight, document.body.scrollHeight)));
  const hauteur = Math.max(o.hmin || 700, Math.min(haut, o.region ? 4200 : (o.hmax || 1300)));
  await page.setViewportSize({ width: largeur, height: hauteur });
  await dormir(250);
  let clip = { x: 0, y: 0, width: largeur, height: hauteur };
  if (o.region) {
    const r = await page.locator(o.region).first().evaluate((e) => { const b = e.getBoundingClientRect(); return { x: b.left + scrollX, y: b.top + scrollY, w: b.width, h: b.height }; }).catch(() => null);
    if (!r) throw new Error(`${nom} : région introuvable ${o.region}`);
    const m = o.marge ?? 14;
    const x = Math.max(0, Math.floor(r.x - m)), y = Math.max(0, Math.floor(r.y - m));
    clip = { x, y, width: Math.min(largeur - x, Math.ceil(r.w + 2 * m)), height: Math.min(Math.max(hauteur, haut) - y, Math.ceil(r.h + 2 * m)) };
  }
  const { boutons, cles } = await page.evaluate(repereDansPage);
  for (const [k, sel] of Object.entries(o.cles || {})) {
    const r = await page.locator(sel).first().evaluate((e) => { const b = e.getBoundingClientRect(); return [b.left + scrollX, b.top + scrollY, b.width, b.height]; }).catch(() => null);
    if (!r) throw new Error(`${nom} : repère « ${k} » introuvable (${sel})`);
    cles[k] = r;
  }
  const relatif = (r) => [r[0] - clip.x, r[1] - clip.y, r[2], r[3]].map((v) => Math.round(v * 10) / 10);
  const dedans = (r) => { const cx = r[0] + r[2] / 2 - clip.x, cy = r[1] + r[3] / 2 - clip.y; return cx >= 0 && cy >= 0 && cx <= clip.width && cy <= clip.height; };
  const sortie = {
    nom, ecran: new URL(page.url()).pathname, role: 'superadmin', taille: [clip.width, clip.height], echelle: 2, largeurReference: 1440,
    boutons: boutons.filter((b) => dedans(b.rect)).map((b) => ({ libelle: b.libelle, rect: relatif(b.rect) })),
    cles: Object.fromEntries(Object.entries(cles).filter(([, r]) => dedans(r)).map(([k, r]) => [k, relatif(r)])),
    infobulles: [], onglets: [],
  };
  mkdirSync(SORTIE, { recursive: true });
  await page.screenshot({ path: join(SORTIE, `${nom}.png`), clip });
  writeFileSync(join(SORTIE, `${nom}.json`), JSON.stringify(sortie, null, 1));
  dejaFaites.push(nom);
  journal(`capture ${nom}.png (${clip.width}×${clip.height}, ${sortie.boutons.length} boutons, ${Object.keys(sortie.cles).length} repères)`);
}

const aller = async (chemin) => { await page.goto(BASE + chemin, { waitUntil: 'load' }); };
const battre = () => exiger('POST', '/mere/battement', { corps: {} });
const nomDe = (n) => `relais-${n}`;

async function seConnecter(mdp) {
  await aller('/panneau/connexion');
  if (!(await page.locator('#courriel').count())) return; // session déjà ouverte (le cookie survit au redémarrage du serveur)
  await page.fill('#courriel', COURRIEL);
  await page.fill('#mot_de_passe', mdp);
  await Promise.all([page.waitForURL('**/panneau'), page.click('button.btn[type=submit]')]);
}

async function capturer() {
  const chromium = require('playwright').chromium;
  let exe = process.env.CHROMIUM_EXE;
  if (!exe) {
    const base = join(process.env.LOCALAPPDATA || '', 'ms-playwright');
    if (existsSync(base)) {
      const c = readdirSync(base).filter((d) => /^chromium-\d+$/.test(d)).sort().reverse()[0];
      if (c && existsSync(join(base, c, 'chrome-win', 'chrome.exe'))) exe = join(base, c, 'chrome-win', 'chrome.exe');
    }
  }
  // CHROMIUM_EXE désigné l'emporte : la page de satisfaction exige Web Crypto X25519, absent des Chromium antérieurs à la version 137.
  if (process.env.CHROMIUM_EXE) navigateur = await chromium.launch({ executablePath: process.env.CHROMIUM_EXE });
  else try { navigateur = await chromium.launch(); } catch (e) {
    if (!exe) throw e;
    navigateur = await chromium.launch({ executablePath: exe });
  }
  // bypassCSP : la politique de sécurité du relais (script-src sans 'unsafe-eval') refuse l'évaluation des attentes `waitForFunction` de Playwright ; la capture n'en dépend pas.
  contexte = await navigateur.newContext({ viewport: { width: 1440, height: 900 }, deviceScaleFactor: 2, bypassCSP: true, locale: 'fr-FR', timezoneId: 'Africa/Porto-Novo', colorScheme: 'light' });
  page = await contexte.newPage();
  page.on('dialog', (d) => d.accept());

  // --- Connexion -------------------------------------------------------------------------------------------------------------------------------
  await aller('/panneau/connexion');
  await figer(nomDe('01-connexion'), { hmin: 900, hmax: 900 });
  {
    const etroit = await navigateur.newContext({ viewport: { width: 390, height: 844 }, deviceScaleFactor: 2, bypassCSP: true, locale: 'fr-FR', colorScheme: 'light' });
    const p2 = await etroit.newPage();
    const ancien = page; page = p2;
    await aller('/panneau/connexion');
    await figer(nomDe('02-connexion-etroite'), { largeur: 390, hmin: 844, hmax: 844 });
    page = ancien;
    await etroit.close();
  }
  await page.fill('#courriel', COURRIEL);
  await page.fill('#mot_de_passe', 'un-mauvais-mot-de-passe');
  await page.click('button.btn[type=submit]');
  await page.waitForSelector('.erreur');
  await figer(nomDe('03-connexion-refusee'), { hmin: 900, hmax: 900 });
  await page.fill('#courriel', COURRIEL);
  await page.fill('#mot_de_passe', MDP);
  await page.click('[data-oeil-mdp]');
  await figer(nomDe('04-connexion-oeil'), { hmin: 900, hmax: 900 });
  await Promise.all([page.waitForURL('**/panneau'), page.click('button.btn[type=submit]')]);

  // --- Supervision -----------------------------------------------------------------------------------------------------------------------------
  await battre();
  await aller('/panneau');
  await figer(nomDe('05-tableau'));
  await battre();
  await aller('/panneau/clinique');
  await figer(nomDe('06-tableau-clinique'), { hmax: 1900 });
  await battre();
  await aller('/panneau/synchronisation');
  await figer(nomDe('07-synchronisation'), { hmax: 1300 });
  await figer(nomDe('08-synchronisation-historique'), { region: '.carte:has(> h2:text-is("Historique"))' });
  await aller('/panneau/alertes');
  await figer(nomDe('09-alertes'));
  await page.click('button:has-text("Envoyer un courriel de test")');
  await page.waitForSelector('.message');
  await figer(nomDe('10-alertes-test'));

  // --- Appareils et données --------------------------------------------------------------------------------------------------------------------
  await aller('/panneau/appareils');
  await figer(nomDe('11-appareils'));
  await page.click(`tr:has(code[title="${MOBILE_B}"]) button:has-text("Révoquer"), tr:has(td:has-text("Mobile ${MOBILE_B.slice(0, 8)}")) button:has-text("Révoquer")`);
  await page.waitForSelector('.message, .puce.alerte:has-text("Révoqué")');
  await dormir(600);
  await figer(nomDe('12-appareils-revoque'));
  await aller('/panneau/boites');
  await figer(nomDe('13-boites'));
  await aller('/panneau/codes');
  await figer(nomDe('14-codes'));
  // La mère émet un nouveau code (c'est SA console qui le génère ; le relais n'en garde que l'empreinte) : l'écran le montre « Valide ».
  await exiger('POST', '/mere/code', { corps: { hash: createHash('sha256').update('7305-6612').digest('hex'), profil: 'soignant', fonction: 'medecin_de_garde', expire_le: Date.now() + 15 * 60000 } });
  await aller('/panneau/codes');
  await figer(nomDe('15-codes-nouveau'));
  await battre();
  await aller('/panneau/indicateurs');
  await figer(nomDe('16-indicateurs'));

  // --- Consultation des copies -----------------------------------------------------------------------------------------------------------------
  await aller('/panneau/consultation');
  await page.waitForFunction(() => /fiche\(s\)|Aucune copie|indisponible/.test(document.body.innerText));
  await figer(nomDe('17-consultation-vide'), { hmax: 1100 });
  await page.fill('input[aria-label="Clé de la clinique"]', randomBytes(32).toString('hex'));
  await page.click('button:has-text("Charger et déchiffrer")');
  await page.waitForFunction(() => /Déchiffrement impossible/.test(document.body.innerText));
  await figer(nomDe('18-consultation-cle-fausse'), { hmax: 1100 });
  await page.fill('input[aria-label="Clé de la clinique"]', CLE_CLINIQUE);
  await page.click('button:has-text("Charger et déchiffrer")');
  await page.waitForFunction(() => /dossier\(s\) lisible/.test(document.body.innerText));
  await figer(nomDe('19-consultation-dossiers'), { hmax: 1500 });
  await page.fill('input[aria-label="Rechercher un dossier"]', 'banikanni');
  await dormir(700);
  await figer(nomDe('20-consultation-recherche'), { hmax: 1500 });

  // --- Journal, comptes, SMS -------------------------------------------------------------------------------------------------------------------
  await aller('/panneau/journal');
  await figer(nomDe('22-journal'), { hmax: 1500 });
  await aller('/panneau/superadmin');
  await figer(nomDe('23-superadmin'), { hmax: 1300 });
  await figer(nomDe('24-superadmin-sms'), { region: '#sms' });
  const sortieSms = artisan(['relais:sms-envoyer']);
  journal('bilan des SMS : ' + sortieSms.trim().split('\n').pop());
  await exiger('POST', '/mere/sms', { signe: true, corps: { sms: { id: 'rappel-0004-demo', numero: '+22901000004', texte: 'Clinique Baguidi : rappel de votre rendez-vous demain a 15h30.' } } });
  await aller('/panneau/superadmin');
  await figer(nomDe('25-superadmin-sms-envoyes'), { region: '#sms' });
  // Mot de passe : refusé (confirmation différente), puis visible par l'œil, puis changé.
  await page.fill('#actuel', MDP);
  await page.fill('#nouveau', NOUVEAU_MDP);
  await page.fill('#confirmation', NOUVEAU_MDP + 'x');
  await page.click('button:has-text("Changer le mot de passe")');
  await page.waitForSelector('.erreur');
  await page.evaluate(() => { const m = document.querySelector('.erreur, .message'); const c = document.querySelector('.carte:has(#actuel)'); if (m && c) c.querySelector('h2').after(m); }); // rapproche le message (affiché en haut de page) du formulaire
  await figer(nomDe('27-superadmin-mdp-refuse'), { region: 'form:has(#actuel), .carte:has(#actuel)' });
  await page.fill('#confirmation', NOUVEAU_MDP);
  for (const o of await page.locator('.carte:has(#actuel) [data-oeil-mdp]').all()) await o.click();
  await figer(nomDe('28-superadmin-mdp-oeil'), { region: '.carte:has(#actuel)' });
  await page.click('button:has-text("Changer le mot de passe")');
  await page.waitForSelector('.message:has-text("Mot de passe changé")');
  await page.evaluate(() => { const m = document.querySelector('.erreur, .message'); const c = document.querySelector('.carte:has(#actuel)'); if (m && c) c.querySelector('h2').after(m); }); // rapproche le message (affiché en haut de page) du formulaire
  await figer(nomDe('29-superadmin-mdp-change'), { region: '.carte:has(#actuel)' });
  await aller('/panneau/opacite');
  await figer(nomDe('30-opacite'), { hmax: 1500 });

  // --- Paramètres, SMTP, récupération de la clé ------------------------------------------------------------------------------------------------
  await aller('/panneau/parametres');
  await page.waitForFunction(() => document.querySelector('input[aria-label="Serveur SMTP"]'));
  await figer(nomDe('31-parametres'), { hmax: 1100 });
  await figer(nomDe('32-parametres-synchro'), { region: '.carte:has(> h2:text-is("Synchronisation : conservation et seuils"))' });
  await page.fill('input[aria-label="Serveur SMTP"]', '127.0.0.1');
  await page.fill('input[aria-label="Port"]', String(PORT_SMTP));
  await page.selectOption('select[aria-label="Chiffrement"]', 'aucun');
  await page.fill('input[aria-label="Adresse d\'expéditeur"]', 'relais@exemple.bj');
  await page.fill('input[aria-label="Nom d\'expéditeur"]', 'Relais de la clinique');
  await page.fill('input[aria-label="Adresse de réponse"]', 'secretariat@exemple.bj');
  await page.fill('input[aria-label="Nom de réponse"]', 'Secrétariat');
  await page.locator('label.case:has-text("Vérifier le certificat")').locator('input').uncheck();
  await figer(nomDe('33-parametres-smtp'), { region: '.carte:has(> h2:text-is("Messagerie SMTP du relais"))' });
  await page.click('.carte:has(> h2:text-is("Messagerie SMTP du relais")) button:text-is("Enregistrer")');
  await page.waitForFunction(() => /Réglages enregistrés/.test(document.body.innerText));
  await figer(nomDe('34-parametres-smtp-enregistre'), { region: '.carte:has(> h2:text-is("Messagerie SMTP du relais"))' });
  await page.fill('input[aria-label="Destinataire du test"]', 'direction@exemple.bj');
  await page.click('button:has-text("Envoyer un message de test")');
  await page.waitForFunction(() => /Message de test envoyé/.test(document.body.innerText), null, { timeout: 30000 });
  await figer(nomDe('35-parametres-smtp-test'), { region: '.carte:has(> h2:text-is("Messagerie SMTP du relais"))' });
  // Échec nommé : le serveur de messagerie est arrêté (étape « connexion »).
  smtpEtat.arreter();
  await dormir(300);
  await page.fill('input[aria-label="Destinataire du test"]', 'direction@exemple.bj');
  await page.click('button:has-text("Envoyer un message de test")');
  await page.waitForFunction(() => /Échec à l/.test(document.body.innerText), null, { timeout: 40000 });
  await figer(nomDe('36-parametres-smtp-echec'), { region: '.carte:has(> h2:text-is("Messagerie SMTP du relais"))' });
  smtpEtat.relancer();
  await dormir(300);
  // Récupération de la clé par courriel : activée, puis le coffre est envoyé par courriel et collé dans la consultation.
  await page.locator('label.case:has-text("Activer la récupération par courriel") input').check();
  await page.fill('input[aria-label="Courriel de récupération"]', 'direction@exemple.bj');
  await page.fill('.carte:has(> h2:text-is("Récupération de la clé par courriel")) input[aria-label="Clé de la clinique"]', CLE_CLINIQUE);
  await page.fill('input[aria-label="Phrase secrète"]', PHRASE);
  await figer(nomDe('37-parametres-recuperation'), { region: '.carte:has(> h2:text-is("Récupération de la clé par courriel"))' });
  await page.click('.carte:has(> h2:text-is("Récupération de la clé par courriel")) button:text-is("Enregistrer")');
  await page.waitForFunction(() => /Récupération activée/.test(document.body.innerText), null, { timeout: 30000 });
  await page.click('button:has-text("Envoyer le coffre par courriel")');
  await page.waitForFunction(() => /Coffre envoyé/.test(document.body.innerText), null, { timeout: 30000 });
  await figer(nomDe('38-parametres-coffre-envoye'), { region: '.carte:has(> h2:text-is("Récupération de la clé par courriel"))' });
  artisan(['queue:work', '--stop-when-empty', '--tries=1'], { silencieux: true });
  await dormir(800);
  // Le coffre reçu par courriel : collé à la page « Consultation des copies », avec la phrase secrète.
  const coffre = trouverCoffre();
  await aller('/panneau/consultation');
  await page.waitForFunction(() => /fiche\(s\)/.test(document.body.innerText));
  await page.click('summary:has-text("Ouvrir un coffre")');
  await page.fill('textarea[aria-label="Coffre reçu par courriel"]', coffre);
  await page.fill('.champs input[aria-label="Phrase secrète"]', PHRASE);
  await page.click('button:has-text("Retrouver la clé")');
  await page.waitForFunction(() => /Clé retrouvée/.test(document.body.innerText));
  await figer(nomDe('21-consultation-coffre'), { hmax: 1300 });

  // --- Hébergement, sauvegardes ----------------------------------------------------------------------------------------------------------------
  await aller('/panneau/hebergement');
  await figer(nomDe('39-hebergement'));
  await aller('/panneau/securite');
  await figer(nomDe('51-securite'));
  await aller('/panneau/sauvegarde');
  await figer(nomDe('40-sauvegarde'), { hmax: 1300 });
  await page.click('button:has-text("Exporter maintenant")');
  await page.waitForSelector('.message:has-text("Export créé")');
  await figer(nomDe('41-sauvegarde-export'), { hmax: 1300 });
  await figer(nomDe('42-sauvegarde-horssite'), { region: '#hors-site' });
  await page.fill('#limite-rotation_plancher', '99');
  await page.click('button:has-text("Enregistrer les limites")');
  await page.waitForSelector('ul.refus');
  await figer(nomDe('43-sauvegarde-limites-refus'), { region: '#hors-site' });

  // --- Pages publiques -------------------------------------------------------------------------------------------------------------------------
  const publique = await navigateur.newContext({ viewport: { width: 1440, height: 900 }, deviceScaleFactor: 2, bypassCSP: true, locale: 'fr-FR', colorScheme: 'light' });
  const pp = await publique.newPage();
  const sauve = page; page = pp;
  await aller(`/satisfaction/${JETON_SATISFACTION}`);
  await page.waitForSelector('#sat-formulaire:not([hidden])');
  await figer(nomDe('44-satisfaction'), { hmax: 1100 });
  await page.setViewportSize({ width: 390, height: 844 });
  await figer(nomDe('45-satisfaction-etroite'), { largeur: 390, hmin: 844, hmax: 1400 });
  await page.selectOption('#sat-Q_ACCUEIL', '4');
  await page.selectOption('#sat-Q_ATTENTE', 'Acceptable');
  await page.fill('#sat-Q_COM', 'Personnel aimable, merci.');
  await page.click('#sat-formulaire button[type=submit]');
  await page.waitForSelector('#sat-merci:not([hidden])', { timeout: 30000 });
  await figer(nomDe('46-satisfaction-merci'), { largeur: 390, hmin: 844, hmax: 1000 });
  await aller('/satisfaction/aaaaaaaaaaaaaaaaaaaaaaaa');
  await figer(nomDe('47-satisfaction-invalide'), { hmin: 600, hmax: 700 });
  page = sauve;
  await publique.close();

  // --- Menu étroit, SMS Vonage (paramètres manquants), déconnexion, erreur ---------------------------------------------------------------------
  {
    const etroit = await navigateur.newContext({ viewport: { width: 390, height: 844 }, deviceScaleFactor: 2, bypassCSP: true, locale: 'fr-FR', colorScheme: 'light' });
    const p2 = await etroit.newPage();
    const ancien = page; page = p2;
    await seConnecter(NOUVEAU_MDP);
    await battre();
    await aller('/panneau/synchronisation');
    await page.click('#menu-ouvrir');
    await dormir(500);
    await figer(nomDe('48-menu-tiroir-etroit'), { largeur: 390, hmin: 844, hmax: 844, attente: 300 });
    page = ancien;
    await etroit.close();
  }
  // Variante « fournisseur choisi, identifiants absents » : le relais redémarre avec RELAIS_SMS_PILOTE=vonage et SANS identifiants (rien n'est inventé).
  arreterServeur();
  pilote = 'vonage';
  ecrireEnv('vonage');
  await demarrerServeur();
  await seConnecter(NOUVEAU_MDP).catch(async () => { await aller('/panneau/connexion'); await seConnecter(NOUVEAU_MDP); });
  await aller('/panneau/superadmin');
  await figer(nomDe('26-superadmin-sms-vonage'), { region: '#sms' });
  arreterServeur();
  pilote = 'journal';
  ecrireEnv('journal');
  await demarrerServeur();
  await seConnecter(NOUVEAU_MDP).catch(async () => { await aller('/panneau/connexion'); await seConnecter(NOUVEAU_MDP); });
  await aller('/panneau');
  await Promise.all([page.waitForURL('**/panneau/connexion'), page.click('button.deconnexion')]);
  await figer(nomDe('49-deconnexion'), { hmin: 900, hmax: 900 });
  await seConnecter(NOUVEAU_MDP);
  await aller('/panneau/cette-page-n-existe-pas');
  await figer(nomDe('50-erreur-404'), { hmin: 600, hmax: 700 });
  await navigateur.close();
}

function trouverCoffre() {
  for (const m of courriels.slice().reverse()) {
    const t = decodeQP(m);
    const j = t.match(/\{"v":1[^}]*\}/);
    if (j) return j[0];
  }
  throw new Error('aucun coffre reçu par le faux serveur SMTP');
}

const smtpEtat = { serveur: null, arreter() { this.serveur?.close(); this.serveur?.closeAllConnections?.(); this.serveur = null; }, relancer() { this.serveur = demarrerSmtp(); } };

// ------------------------------------------------------------------------------------------------------------------------------------------------
async function main() {
  if (!existsSync(join(WEB, 'vendor', 'autoload.php'))) { console.error('apps/web/vendor absent : lancer `composer install` dans apps/web.'); process.exit(2); }
  rmSync(TRAVAIL, { recursive: true, force: true });
  mkdirSync(TRAVAIL, { recursive: true });
  writeFileSync(join(TRAVAIL, 'relais.sqlite'), '');
  if (!existsSync(join(WEB, '.env'))) {
    // Sans .env, `key:generate` en exige un : on part du modèle.
    writeFileSync(join(WEB, '.env'), `${MARQUE_ENV}\n` + readFileSync(join(WEB, '.env.example'), 'utf8'));
    artisan(['key:generate', '--force']);
  }
  ecrireEnv('journal');
  journal('migration de la base jetable (SQLite hors dépôt)');
  artisan(['migrate:fresh', '--force']);
  artisan(['relais:superadmin', COURRIEL, `--mot-de-passe=${MDP}`]);
  smtpEtat.relancer();
  try {
    await demarrerServeur();
    journal(`relais démarré (PID ${serveur.pid}) sur ${BASE}`);
    await peupler();
    await capturer();
  } finally {
    arreterServeur();
    smtpEtat.arreter();
    journal('serveur arrêté.');
  }
  verifierCouverture();
  journal('terminé.');
  process.exit(0);
}
main().catch((e) => { console.error(e); arreterServeur(); process.exit(1); });
