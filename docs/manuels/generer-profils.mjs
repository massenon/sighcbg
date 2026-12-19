#!/usr/bin/env node
// GÉNÉRATEUR DES MANUELS PAR PROFIL (SIGH-CBG) : un PDF par profil, assemblé à partir de
//   - docs/manuels/profils.json            la SEULE table profil -> rôle(s) (aucun rôle n'est écrit dans ce script) ;
//   - docs/manuels/src/profils/<profil>/profil.html   le texte propre au profil (scénarios, aide-mémoire) ;
//   - docs/manuels/src/profils/commun/*.html           les chapitres partagés par tous les profils (connexion, recherche, synchronisation…) ;
//   - docs/manuels/src/utilisateur/manuel.html         le manuel complet : ses sections sont REPRISES par identifiant (une source, jamais deux) ;
//   - packages/rbac/data/rbac.json, packages/referentiels/data/manifeste.json, docs/manuels/src/admin/references.json : les droits, les écrans, les gestes.
// Le rendu PDF est celui de docs/manuels/generer.mjs (captures annotées, table des matières paginée, signets).
//
//   node docs/manuels/generer-profils.mjs [--plan] [--sans-pdf] [--garder] [--sans-controle] [--neutre] [--livraison] [<profil>…]
//   Page de garde : réelle si un fichier de couverture existe hors du dépôt (SIGH_COUVERTURE, puis ~/.sigh-cbg/couverture.json), sinon neutre ; `--neutre` force la neutre ;
//   `--livraison` écrit les PDF dans livraison/manuels/profils/ (dossier ignoré par git) au lieu de docs/manuels/profils/.
//   `--agents <fichier.json>` : MANUELS PERSONNELS. Le fichier (PRIVÉ, HORS DU DÉPÔT) liste { agents: [{ n, nom, poste, profil }] } ; pour chaque agent, le manuel de son
//   profil reçoit en couverture « Remis à <nom> — <poste> » et s'écrit dans le dossier `pdf/` voisin du fichier, sous le nom `NN-<poste translittéré>-SIGH-xxx.pdf`.
//   Aucun nom n'est écrit ailleurs : pas de copie à plat, ni pages.json, ni LISEZ-MOI ; le dossier d'assemblage est toujours supprimé ; une sortie dans le dépôt est refusée.
// Libellés de rôle : ceux de la matrice, remplacés par les libellés RÉGLABLES par défaut de l'installation (`IdentiteClinique.libellesRolesDefaut`, domaine) pour l'affichage.
// Directives d'un fichier de profil (commentaires HTML) :
//   <!-- SECTION id -->     reprend la section `id` du manuel complet ; le script ARRÊTE la génération si un écran de ses captures n'est pas ouvert au rôle
//   <!-- SECTION id? -->    même chose, mais la section est simplement OMISE quand le rôle n'ouvre pas son écran
//   <!-- SECTION id~ -->    la section est reprise, seules les FIGURES d'un écran fermé au rôle sont retirées (dites en avertissement)
//   <!-- COMMUN nom -->     insère src/profils/commun/nom.html (omis tout entier si toutes ses sections facultatives sont omises)
//   <!-- ECRANS -->         tableau des écrans du profil, lu de la matrice des droits et du manifeste
//   <!-- GESTES -->         tableau des gestes réservés que les rôles du profil détiennent par défaut (references.json)
//   <!-- JOURNEES -->       (manuel général) une page par métier : sa journée type, lue du fichier profil.html de chaque profil, avec le renvoi vers son manuel détaillé
//   <!-- REFUS -->          tableau des refus nommés rencontrés dans les sections reprises (code, ce qu'il veut dire, geste)
// Une capture prise avec un autre rôle que ceux du profil est REFAITE avec le rôle du profil : `--plan` écrit la liste dans
// docs/manuels/src/profils/plan-captures.json, que apps/poste/test/capture_manuel_test.dart (SIGH_PROFILS=1) lit pour produire
// docs/manuels/src/profils/captures/<profil>--<capture>.png/.json avec le MÊME geste que la capture d'origine.
import { readFileSync, writeFileSync, existsSync, mkdirSync, copyFileSync, rmSync, readdirSync } from 'node:fs';
import { resolve, join, dirname, relative, isAbsolute } from 'node:path';
import { execFileSync, spawnSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';

const racine = resolve(dirname(fileURLToPath(import.meta.url)), '..', '..');
const dManuels = join(racine, 'docs', 'manuels');
const srcUtil = join(dManuels, 'src', 'utilisateur');
const srcProfils = join(dManuels, 'src', 'profils');
const LIVRAISON = process.argv.includes('--livraison');
const sortieDir = LIVRAISON ? join(racine, 'livraison', 'manuels', 'profils') : join(dManuels, 'profils');
// Copie À PLAT (demande de la Direction du 24/11/2026) : chaque PDF est aussi placé dans le dossier parent (docs/manuels/ ou livraison/manuels/), même nom ; une seule génération, deux emplacements.
const platDir = dirname(sortieDir);
const lire = (f) => readFileSync(f, 'utf8').replace(/\r\n/g, '\n');
const json = (f) => JSON.parse(lire(f));

const args = process.argv.slice(2);
const drapeau = (n) => args.includes(`--${n}`);
const PLAN = drapeau('plan'), SANS_PDF = drapeau('sans-pdf'), GARDER = drapeau('garder'), SANS_CONTROLE = drapeau('sans-controle');
// Manuels personnels : `--agents <fichier.json>` (voir l'en-tête). Le fichier et ses PDF restent hors du dépôt.
const iAgents = args.indexOf('--agents');
const fichierAgents = iAgents >= 0 && args[iAgents + 1] ? resolve(args[iAgents + 1]) : null;
if (iAgents >= 0 && !fichierAgents) {
  console.error('--agents attend le chemin du fichier des agents.');
  process.exit(2);
}
const demandes = args.filter((a, i) => !a.startsWith('--') && !(iAgents >= 0 && i === iAgents + 1));
const AGENTS = fichierAgents ? JSON.parse(readFileSync(fichierAgents, 'utf8')).agents : null;
const dossierPerso = fichierAgents ? join(dirname(fichierAgents), 'pdf') : null;
if (dossierPerso) {
  const rel = relative(racine, dossierPerso);
  if (!rel.startsWith('..') && !isAbsolute(rel)) {
    console.error(`Refusé : les manuels personnels portent des noms, ils s'écrivent HORS du dépôt (${dossierPerso}).`);
    process.exit(2);
  }
}
// Le poste translittéré : accents retirés, tout ce qui n'est ni lettre ni chiffre devient un tiret, tirets répétés fusionnés.
const slug = (s) => String(s).normalize('NFD').replace(/[̀-ͯ]/g, '').replace(/[^A-Za-z0-9]+/g, '-').replace(/^-|-$/g, '');

const config = json(join(dManuels, 'profils.json'));
const rbac = json(join(racine, 'packages/rbac/data/rbac.json'));
const manifeste = json(join(racine, 'packages/referentiels/data/manifeste.json'));
const references = json(join(srcUtil, '..', 'admin', 'references.json'));
const manuel = lire(join(srcUtil, 'manuel.html'));
const ecrans = Object.fromEntries(manifeste.ecrans.map((e) => [e.id, e]));
// Les écrans que le LOGICIEL ajoute au manifeste de la maquette (apps/poste/lib/core/donnees_navigation.dart, `ecransAjoutes` : écran ajouté -> écran modèle) reçoivent les
// droits de leur modèle, rôle par rôle : le générateur lit la même table que le poste (une source, jamais deux). Les fiches (`…-fiche`) ne sont pas des écrans de menu.
const modele = {};
// Écrans réservés à un geste (`ecransReservesAGeste` : écran -> identifiant du geste) : seuls les rôles qui détiennent le geste PAR DÉFAUT (references.json) l'ouvrent.
const reservesAGeste = {};
{
  const dart = lire(join(racine, 'apps/poste/lib/core/donnees_navigation.dart'));
  // Constantes de texte : celles de la navigation, de la rémunération (`rem.`) et des gestes réservés du domaine ; une constante qui en reprend une autre (`= rem.x`) est résolue.
  const sources = [dart, lire(join(racine, 'apps/poste/lib/donnees/remunerations_poste.dart')), lire(join(racine, 'packages/domaine/lib/src/droits/gestes_reserves.dart'))];
  const constantes = {};
  for (const s of sources) for (const m of s.matchAll(/const String (\w+) = '([^']+)';/g)) constantes[m[1]] = m[2];
  for (const s of sources) for (const m of s.matchAll(/const String (\w+) = (?:\w+\.)?(\w+);/g)) if (constantes[m[2]] && !constantes[m[1]]) constantes[m[1]] = constantes[m[2]];
  const resoudre = (v) => (v.startsWith("'") ? v.slice(1, -1) : constantes[v.replace(/^\w+\./, '')] || v);
  const reserves = (dart.match(/ecransReservesAGeste = \{([^}]*)\}/) || [])[1] || '';
  for (const m of reserves.matchAll(/(\w+|'[^']+'):\s*(\w+)/g)) reservesAGeste[resoudre(m[1])] = resoudre(m[2]);
  const bloc = (dart.match(/ecransAjoutes = \{([\s\S]*?)\n  \};/) || [])[1] || '';
  const fiches = (dart.match(/_fichesAjoutees = \{([\s\S]*?)\n  \};/) || [])[1] || '';
  const libelles = {};
  for (const m of fiches.matchAll(/^\s*(?:'([^']+)'|(\w+)):\s*\(label: '((?:[^'\\]|\\.)*)'/gm)) libelles[m[1] || constantes[m[2]] || m[2]] = m[3].replace(/\\'/g, "'");
  for (const m of bloc.matchAll(/^\s*(?:'([^']+)'|(\w+)):\s*('[^']+'|\w+)\s*,/gm)) {
    const id = m[1] || constantes[m[2]] || m[2];
    const parent = ecrans[resoudre(m[3])];
    if (!parent || /-fiche$/.test(id) || ecrans[id]) continue;
    modele[id] = resoudre(m[3]);
    ecrans[id] = { ...parent, id, label: libelles[id] || id, hub: false, ajoute: true };
  }
  manifeste.ecrans.push(...Object.values(ecrans).filter((e) => e.ajoute && !manifeste.ecrans.includes(e)));
}
const roleParId = Object.fromEntries(rbac.roles.map((r) => [r.id, r]));
// Libellés AFFICHÉS : le poste remplace le libellé de la matrice par le libellé réglable de l'installation (« id=Libellé ; … », lu du domaine : une source).
// Les gestes réservés (references.json) restent comparés au libellé de la matrice.
const libellesRegles = {};
{
  const f = join(racine, 'packages/domaine/lib/src/impression/identite.dart');
  const m = existsSync(f) ? lire(f).match(/libellesRolesDefaut = '([^']*)'/) : null;
  for (const e of (m ? m[1] : '').split(';')) {
    const [id, ...l] = e.split('=');
    if (id && id.trim() && l.join('=').trim()) libellesRegles[id.trim()] = l.join('=').trim();
  }
}
const libelleAffiche = (r) => libellesRegles[r] || roleParId[r]?.label || r;
// Captures de l'écran de travail prises avec le rôle d'un autre profil (le tableau de bord de l'accueil…) : pour un profil qui n'ouvre pas cet écran,
// elles sont REFAITES sur le tableau de bord du profil, avec le même geste (type : accueil, ruban, recherche, notifications, profil).
const SUBSTITUTS = { '03-accueil-tableau': 'accueil', '04-ruban-accueil': 'ruban', '05-recherche': 'recherche', '06-notifications': 'notifications', '07-profil': 'profil' };
const esc = (s) => String(s ?? '').replace(/[&<>]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;' })[c]);

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Sections du manuel complet
// ---------------------------------------------------------------------------------------------------------------------------------------------
function sectionDuManuel(id) {
  const re = new RegExp(`<h([23]) id="${id.replace(/[-]/g, '\\-')}"`);
  const m = manuel.match(re);
  if (!m) return null;
  const debut = m.index;
  const fin = manuel.slice(debut + 10).search(m[1] === '2' ? /<h[12][ >]/ : /<h[123][ >]/);
  const finMain = manuel.indexOf('</main>', debut);
  const f = fin < 0 ? finMain : Math.min(debut + 10 + fin, finMain);
  return manuel.slice(debut, f).replace(/\s+$/, '') + '\n';
}

function reperes(nom) {
  const f = join(srcUtil, 'captures', `${nom}.json`);
  return existsSync(f) ? json(f) : null;
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Un profil
// ---------------------------------------------------------------------------------------------------------------------------------------------
function construire(profil, destinataire = null) {
  const roles = profil.roles.filter((r) => roleParId[r]);
  const erreurs = [], avertissements = [];
  const dejaPris = new Set();
  const aRefaire = new Map(); // nom d'origine -> { sortie, role }
  const detientGeste = (r, geste) => !!references.gestes.find((g) => g.id === geste)?.rolesDefaut.includes(roleParId[r].label);
  const droit = (r, e) => {
    if (reservesAGeste[e] && !detientGeste(r, reservesAGeste[e])) return undefined;
    return rbac.parRole[r]?.[e] ?? (modele[e] ? rbac.parRole[r]?.[modele[e]] : undefined);
  };
  const permis = (e) => {
    if (!e) return true;
    const x = ecrans[e];
    if (!x || x.universel || x.module === 'AUTH') return true;
    return roles.some((r) => droit(r, e)?.[0]);
  };
  const roleDe = (e) => roles.find((r) => droit(r, e)?.[0]) ?? roles[0];
  const libelles = roles.map((r) => roleParId[r].label);
  const affiches = roles.map(libelleAffiche);

  function sectionPourProfil(id, facultative, douce) {
    if (dejaPris.has(id)) {
      avertissements.push(`section « ${id} » déjà reprise : ignorée la seconde fois`);
      return { html: '', omise: false };
    }
    let html = sectionDuManuel(id);
    if (html === null) {
      erreurs.push(`section inconnue du manuel complet : ${id}`);
      return { html: '', omise: false };
    }
    const interdits = [];
    for (const m of html.matchAll(/data-capture="captures\/([^"]+)"/g)) {
      const r = reperes(m[1]);
      if (r && r.ecran && !permis(r.ecran) && !SUBSTITUTS[m[1]]) interdits.push(`${m[1]} (${r.ecran})`);
    }
    if (interdits.length && douce) {
      for (const m of html.matchAll(/<figure class="capture[^"]*"[^>]*? data-capture="captures\/([^"]+)"[\s\S]*?<\/figure>\n?/g)) {
        const r = reperes(m[1]);
        if (r && r.ecran && !permis(r.ecran) && !SUBSTITUTS[m[1]]) {
          html = html.replace(m[0], '');
          avertissements.push(`figure retirée (écran fermé au rôle) dans « ${id} » : ${m[1]}`);
        }
      }
    } else if (interdits.length) {
      if (facultative) {
        avertissements.push(`section facultative omise (écran fermé au rôle) : ${id}`);
        return { html: '', omise: true };
      }
      erreurs.push(`section « ${id} » : écran(s) fermé(s) aux rôles du profil : ${interdits.join(', ')}`);
      return { html: '', omise: false };
    }
    dejaPris.add(id);
    return { html, omise: false };
  }

  function lireFichier(f) {
    if (!existsSync(f)) {
      erreurs.push(`fichier introuvable : ${f}`);
      return '';
    }
    return lire(f);
  }

  const DIRECTIVE = /<!--\s*(SECTION|COMMUN|ECRANS|GESTES|JOURNEES)\b\s*([^>]*?)\s*-->/g;
  function expandre(texte, profondeur = 0) {
    if (profondeur > 4) throw new Error('inclusions trop profondes');
    return texte.replace(DIRECTIVE, (_, genre, arg) => {
      if (genre === 'SECTION') {
        const facultative = arg.endsWith('?'), douce = arg.endsWith('~');
        return sectionPourProfil(arg.replace(/[?~]$/, '').trim(), facultative, douce).html;
      }
      if (genre === 'COMMUN') {
        const brut = lireFichier(join(srcProfils, 'commun', `${arg}.html`));
        const total = (brut.match(/<!--\s*SECTION\b/g) || []).length;
        const interne = expandre(brut, profondeur + 1);
        if (total > 0 && !/<h2 id=/.test(interne)) return '';
        return interne;
      }
      if (genre === 'ECRANS') return tableauEcrans();
      if (genre === 'GESTES') return tableauGestes();
      if (genre === 'JOURNEES') return pagesMetiers();
      return '';
    });
  }

  // --- Les écrans du profil : droits (matrice) x manifeste ---
  function tableauEcrans() {
    const modulesPermis = profil.modules ? new Set(profil.modules) : null;
    const groupes = new Map();
    for (const e of manifeste.ecrans) {
      if (e.hub || e.module === 'AUTH') continue;
      if (modulesPermis && !modulesPermis.has(e.module)) continue;
      const d = roles.map((r) => droit(r, e.id)).filter((x) => x && x[0]);
      if (!d.length) continue;
      const ecrit = d.some((x) => x[1]);
      const cle = `${e.domaine}\u0001${e.moduleLabel}`;
      if (!groupes.has(cle)) groupes.set(cle, { domaine: e.domaine, module: e.moduleLabel, ecriture: [], lecture: [] });
      (ecrit ? groupes.get(cle).ecriture : groupes.get(cle).lecture).push(e.label);
    }
    const ordreDomaines = manifeste.domaines.map((d) => d.nom);
    const lignes = [...groupes.values()].sort((a, b) => ordreDomaines.indexOf(a.domaine) - ordreDomaines.indexOf(b.domaine) || a.module.localeCompare(b.module, 'fr'));
    const liste = (l) => (l.length ? l.map(esc).join(' · ') : '<em>aucun</em>');
    const total = lignes.reduce((n, g) => n + g.ecriture.length + g.lecture.length, 0);
    const ecr = lignes.reduce((n, g) => n + g.ecriture.length, 0);
    return `<p>Votre profil ouvre <strong>${total} écrans</strong> : vous pouvez <strong>saisir</strong> sur ${ecr} d’entre eux et <strong>consulter</strong> les ${total - ecr} autres. Le tableau les range comme le menu : domaine ➔ module.</p>\n`
      + '<table class="simple"><tr><th style="width:22%">Où le trouver</th><th style="width:44%">Vous pouvez saisir et modifier</th><th>Vous pouvez seulement consulter</th></tr>\n'
      + lignes.map((g) => `<tr><td><strong>${esc(g.domaine)}</strong> ➔ ${esc(g.module)}</td><td>${liste(g.ecriture)}</td><td>${liste(g.lecture)}</td></tr>`).join('\n')
      + '\n</table>\n';
  }

  // Les aides des gestes citent parfois leur origine (décision datée, numéro de règle) : le manuel de l'agent n'en garde que l'effet.
  const nettoyer = (t) => t
    .replace(/\s*Décision de la Direction du \d\d\/\d\d\/\d{4}[^.]*\./gi, '')
    .replace(/,?\s*valorisation SAGE(?=[,.])/g, '')
    .replace(/\s*\(RG-\d\d\)/g, '')
    .replace(/\s*\((?:décision|demande) du \d\d\/\d\d\/\d{4}\)/gi, '')
    .replace(/\s+/g, ' ').trim();

  // Manuel général : une page par métier (journée type lue de son profil.html, renvoi vers son manuel détaillé).
  function pagesMetiers() {
    return config.profils.filter((p) => !p.general).map((p) => {
      const src = lireFichier(join(srcProfils, p.id, 'profil.html'));
      const j = src.match(/<h1 id="journee">[\s\S]*?(<ol class="etapes">[\s\S]*?<\/ol>)/);
      const rl = p.roles.filter((r) => roleParId[r]).map(libelleAffiche);
      return `<div class="page-metier" style="break-before:page">
<h2 id="metier-${p.id}">${esc(p.titre)}</h2>
<p><strong>Rôle :</strong> ${rl.map(esc).join(' ou ')}.</p>
<p>${esc(p.resume || '')}</p>
<p><strong>Votre journée type</strong></p>
${j ? j[1] : ''}
<div class="encadre info"><span class="titre">Pour aller plus loin</span><p>Le manuel détaillé de ce profil : <strong>${esc(p.fichier)}</strong> (dossier <code>docs/manuels/profils</code>).</p></div>
</div>`;
    }).join('\n');
  }

  function tableauGestes() {
    const modulesPermis = profil.modules ? new Set(profil.modules) : null;
    const gestes = references.gestes.filter((g) => g.rolesDefaut.some((l) => libelles.includes(l)) && (!modulesPermis || g.module === '*' || modulesPermis.has(g.module)));
    if (!gestes.length) return '<p>Aucun geste réservé n’est accordé par défaut à votre profil : tout ce qu’il fait suit les droits de ses écrans.</p>\n';
    return `<p>${gestes.length} geste(s) réservé(s) vous sont accordés par défaut. Un geste que vous ne détenez pas est <strong>absent</strong> de l’écran, pas grisé.</p>\n`
      + '<table class="simple"><tr><th style="width:38%">Geste réservé</th><th>Ce qu’il permet</th></tr>\n'
      + gestes.map((g) => `<tr><td><strong>${esc(g.libelle)}</strong></td><td>${esc(nettoyer(g.aide))}</td></tr>`).join('\n')
      + '\n</table>\n';
  }

  // --- Le document ---
  const fichierProfil = join(srcProfils, profil.id, 'profil.html');
  let corps = expandre(lireFichier(fichierProfil))
    .replace(/\{\{titre\}\}/g, esc(profil.titre))
    .replace(/\{\{resume\}\}/g, esc(profil.resume || ''))
    .replace(/\{\{domaine\}\}/g, esc(profil.domaineRuban || ''))
    .replace(/\{\{roles\}\}/g, esc(profil.rolesLibelle || affiches.join(' ou ')));

  // Tableau des refus nommés : lu des encadrés « Refus » / « Alertes » des sections reprises.
  corps = corps.replace(/<!--\s*REFUS\s*-->/g, () => {
    const codes = new Map();
    for (const m of corps.matchAll(/<div class="encadre[^"]*"[^>]*>\s*<span class="titre">([^<]*)<\/span>([\s\S]*?)<\/div>/g)) {
      if (!/refus|alerte/i.test(m[1])) continue;
      for (const p of m[2].matchAll(/<strong>([A-Z][A-Z0-9_]{4,})<\/strong>\s*:?\s*([^<]*(?:<(?!strong>[A-Z][A-Z0-9_]{4,}<)[^<]*)*)/g)) {
        const texte = p[2].replace(/<[^>]+>/g, '').replace(/\s+/g, ' ').replace(/^[\s:,;)(]+/, '').trim();
        if (!codes.has(p[1]) && texte.length > 12) codes.set(p[1], texte.replace(/[,;]\s*[A-Z][A-Z0-9_]{4,}\s*:?\s*$/, ''));
      }
    }
    if (!codes.size) return '<p>Les écrans de votre profil n’ont pas de refus propre : le logiciel dit toujours la cause et le geste dans le message.</p>';
    const l = [...codes].slice(0, 16);
    return '<table class="simple"><tr><th style="width:32%">Le logiciel affiche</th><th>Ce que cela veut dire, et que faire</th></tr>\n'
      + l.map(([c, t]) => `<tr><td><code>${esc(c)}</code></td><td>${esc(t)}</td></tr>`).join('\n') + '\n</table>\n';
  });

  // Captures : refaites avec le rôle du profil quand l'original est pris avec un autre rôle ; cibles introuvables écartées (et dites).
  const copies = new Map(); // nom final -> dossier source
  function resoudre(r, c) {
    const n = c.n || 0;
    if (c.rect) return c.rect;
    if (c.bouton) return (r.boutons.filter((b) => b.libelle === c.bouton)[n] || {}).rect;
    if (c.cle) return r.cles[c.cle];
    if (c.info) return (r.infobulles.filter((b) => b.message === c.info)[n] || {}).rect;
    if (c.onglet) return (r.onglets.filter((b) => b.libelle === c.onglet)[n] || {}).rect;
    return null;
  }
  corps = corps.replace(/<figure class="capture([^"]*)"([^>]*?) data-capture="captures\/([^"]+)"([^>]*)>/g, (tout, classes, avant, nom, reste) => {
    const orig = nom.startsWith('@') ? null : reperes(nom);
    const ecranDirect = nom.startsWith('@ecran-') ? nom.slice(7) : null;
    const type = ecranDirect ? 'ecran' : nom.startsWith('@') ? nom.slice(1) : (SUBSTITUTS[nom] && orig && orig.ecran && !roles.includes(orig.role) && !permis(orig.ecran) ? SUBSTITUTS[nom] : null);
    const synthetique = !!type;
    const gouverne = (e) => !!e && !!ecrans[e] && !ecrans[e].universel && ecrans[e].module !== 'AUTH';
    let final = nom, dossier = join(srcUtil, 'captures');
    if (synthetique) {
      // Capture propre au profil : @accueil (son tableau de bord), @ruban (le ruban ouvert sur son domaine principal).
      const cible = ecranDirect || profil.accueil;
      final = ecranDirect ? `${profil.id}--ecran-${ecranDirect}` : `${profil.id}--${type}`;
      dossier = join(srcProfils, 'captures');
      if (!ecrans[cible] || !permis(cible)) erreurs.push(`écran fermé aux rôles du profil ou inconnu : ${cible}`);
      aRefaire.set(final, { originale: nom, type, sortie: final, role: roleDe(cible), ecran: cible, ...(type === 'ruban' ? { domaine: profil.domaineRuban } : {}) });
    } else if (orig && gouverne(orig.ecran) && !roles.includes(orig.role)) {
      final = `${profil.id}--${nom}`;
      dossier = join(srcProfils, 'captures');
      aRefaire.set(final, { originale: nom, sortie: final, role: roleDe(orig.ecran), ecran: orig.ecran });
    }
    const rep = (final === nom && !synthetique) ? orig : (existsSync(join(dossier, `${final}.json`)) ? json(join(dossier, `${final}.json`)) : null);
    let nouveauReste = reste;
    if (rep) {
      const m = reste.match(/data-cibles='([^']*)'/);
      if (m) {
        const cibles = JSON.parse(m[1]).map((c, i) => ({ ...c, num: c.num || i + 1 }));
        const gardees = cibles.filter((c) => {
          const ok = !!resoudre(rep, c);
          if (!ok) avertissements.push(`${final} : cible absente pour ce rôle ${JSON.stringify(c).slice(0, 80)}`);
          return ok;
        });
        nouveauReste = reste.replace(m[0], `data-cibles='${JSON.stringify(gardees)}'`);
      }
    }
    copies.set(final, dossier);
    return `<figure class="capture${classes}"${avant} data-capture="captures/${final}"${nouveauReste}>`;
  });

  // Les images relatives du manuel complet (dossier src/utilisateur) sont reprises d'un dossier de plus en profondeur.
  corps = corps.replace(/(<img[^>]*\ssrc=")(\.\.\/)/g, '$1../$2');

  // Liens vers une section absente : le texte reste, le lien disparaît.
  const ids = new Set([...corps.matchAll(/\sid="([^"]+)"/g)].map((m) => m[1]));
  corps = corps.replace(/<a ([^>]*?)href="#([^"]+)"([^>]*)>([\s\S]*?)<\/a>/g, (t, a, id, b, inner) => (ids.has(id) ? t : inner));

  // Textes qui ne doivent jamais paraître dans un manuel remis aux agents.
  const rg = [...corps.matchAll(/\(?\bRG-\d\d\b\)?/g)].length;
  if (rg) avertissements.push(`${rg} mention(s) RG-xx dans le texte repris`);
  const dd = [...corps.matchAll(/décision de la Direction du \d\d\/\d\d(?:\/\d{4})?/gi)].length;
  if (dd) avertissements.push(`${dd} mention(s) « décision de la Direction du … » dans le texte repris`);

  const sage = [...corps.matchAll(/\bSAGE\b/g)].length;
  if (sage) erreurs.push(`${sage} mention(s) du mot SAGE dans le texte`);

  // Numérotation des chapitres.
  let n = 0;
  corps = corps.replace(/<h1([^>]*)>(?!<span class="num">)([\s\S]*?)<\/h1>/g, (t, a, inner) => (/class="partie"/.test(a) ? t : `<h1${a}><span class="num">${++n}</span> ${inner}</h1>`));

  const html = `<!doctype html>
<html lang="fr">
<head>
<meta charset="utf-8">
<meta name="pied" content="SIGH-CBG — Manuel d’utilisation, ${profil.general ? 'général simplifié' : `profil ${esc(profil.titre)}`}">
<title>Manuel d’utilisation — ${esc(profil.titre)} — SIGH-CBG</title>
<link rel="stylesheet" href="../../commun/manuel.css">
</head>
<body>
<section class="couverture">
  <div class="bandeau"></div>
  <div class="contenu">
    <img class="logo" src="../../../../images/logo.png" alt="Logo de la Clinique Baguidi">
    <div class="clinique">CLINIQUE BAGUIDI « L’AS DU CŒUR »</div>
    <div class="ville">Parakou — République du Bénin</div>
    <div class="devise">Votre bien-être est notre raison d’être.</div>
    <div class="titre-manuel">Manuel d’utilisation<br>${esc(profil.couverture || profil.titre)}</div>
    <div class="sous-titre">${esc(profil.sousTitre || `SIGH-CBG — guide de l’agent, profil ${profil.titre}`)}</div>
${destinataire ? `    <div class="destinataire" style="margin-top:8mm;font-size:15pt;font-weight:600;text-align:center">Remis à ${esc(destinataire.nom)} — ${esc(destinataire.poste)}</div>\n` : ''}    <div class="filets"></div>
  </div>
  <div class="meta">
    <span>${profil.general ? 'Tous les métiers' : `Rôle : ${affiches.map(esc).join(' ou ')}`}</span>
    <span>Édition du ${esc(config.edition)}</span>
    <span>Document interne</span>
  </div>
</section>
<nav class="tdm">
  <h1>Table des matières</h1>
  <ol id="tdm-liste"></ol>
</nav>
<main>
${corps}
</main>
</body>
</html>
`;
  return { html, erreurs, avertissements, copies, aRefaire, roles, libelles, affiches };
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Rendu, contrôles, index
// ---------------------------------------------------------------------------------------------------------------------------------------------
function pagesDuPdf(pdf) {
  const txt = execFileSync('pdftotext', ['-enc', 'UTF-8', '-layout', pdf, '-'], { maxBuffer: 256 * 1024 * 1024 }).toString('utf8');
  const pages = txt.split('\f');
  if (pages.length && !pages[pages.length - 1].trim()) pages.pop();
  const blanches = [];
  pages.forEach((p, i) => {
    const sans = p.replace(/Page\s+\d+\s*\/\s*\d+/g, '').replace(/SIGH-CBG[^\n]*/g, '').replace(/\s+/g, '');
    if (sans.length < 15) blanches.push(i + 1);
  });
  return { n: pages.length, blanches };
}

const profils = config.profils.filter((p) => !demandes.length || demandes.includes(p.id));
if (!profils.length) {
  console.error('Aucun profil : ' + config.profils.map((p) => p.id).join(', '));
  process.exit(2);
}
mkdirSync(sortieDir, { recursive: true });
mkdirSync(platDir, { recursive: true });
if (dossierPerso) mkdirSync(dossierPerso, { recursive: true });
const fichierPages = join(sortieDir, 'pages.json');
const pagesConnues = existsSync(fichierPages) ? json(fichierPages) : {};
const plan = {};
let echec = false;

// Une tâche par profil ; avec --agents, une tâche par agent (le manuel de son profil, à son nom, dans le dossier privé).
const taches = AGENTS
  ? AGENTS.filter((a) => !demandes.length || demandes.includes(a.profil) || demandes.includes(String(a.n))).map((a) => {
      const profil = config.profils.find((p) => p.id === a.profil);
      if (!profil) {
        console.error(`Agent n° ${a.n} : profil inconnu « ${a.profil} » (profils.json).`);
        process.exit(2);
      }
      const nn = String(a.n).padStart(2, '0');
      const suffixe = (profil.fichier.match(/(SIGH-[A-Za-z]+)\.pdf$/) || [])[1] || 'SIGH';
      return { profil, destinataire: { nom: a.nom, poste: a.poste }, pdf: join(dossierPerso, `${nn}-${slug(a.poste)}-${suffixe}.pdf`), build: join(srcProfils, `.build-${profil.id}-${nn}`), etiquette: ` — manuel personnel n° ${nn}` };
    })
  : profils.map((profil) => ({ profil, destinataire: null, pdf: join(sortieDir, profil.fichier), build: join(srcProfils, `.build-${profil.id}`), etiquette: '' }));

for (const { profil, destinataire, pdf, build, etiquette } of taches) try {
  const r = construire(profil, destinataire);
  console.log(`\n== ${profil.titre} (${r.affiches.join(', ')})${etiquette}`);
  for (const a of r.avertissements) console.warn(`  avertissement : ${a}`);
  plan[profil.id] = [...r.aRefaire.values()];
  const manquantes = [];
  for (const [nom, dossier] of r.copies) for (const ext of ['png', 'json']) if (!existsSync(join(dossier, `${nom}.${ext}`))) manquantes.push(`${nom}.${ext}`);
  if (r.erreurs.length) {
    for (const e of r.erreurs) console.error(`  ERREUR : ${e}`);
    echec = true;
    continue;
  }
  if (PLAN) {
    console.log(`  ${r.copies.size} captures, dont ${r.aRefaire.size} à refaire avec le rôle du profil.`);
    continue;
  }
  if (manquantes.length) {
    console.error(`  ERREUR : ${manquantes.length} fichier(s) de capture absents (lancer --plan puis la capture SIGH_PROFILS=1) : ${manquantes.slice(0, 6).join(', ')}…`);
    echec = true;
    continue;
  }
  rmSync(build, { recursive: true, force: true });
  mkdirSync(join(build, 'captures'), { recursive: true });
  writeFileSync(join(build, 'manuel.html'), r.html);
  for (const [nom, dossier] of r.copies) for (const ext of ['png', 'json']) copyFileSync(join(dossier, `${nom}.${ext}`), join(build, 'captures', `${nom}.${ext}`));
  if (!SANS_PDF) {
    const g = spawnSync(process.execPath, [join(dManuels, 'generer.mjs'), ...(process.argv.includes('--neutre') ? ['--neutre'] : []), build, pdf], { stdio: 'inherit', cwd: racine });
    if (g.status !== 0) {
      echec = true;
      continue;
    }
    const p = pagesDuPdf(pdf);
    if (!destinataire) {
      copyFileSync(pdf, join(platDir, profil.fichier));
      pagesConnues[profil.id] = p.n;
    }
    console.log(`  ${p.n} pages${p.blanches.length ? `, PAGES BLANCHES : ${p.blanches.join(', ')}` : ', aucune page blanche'}.`);
    if (p.blanches.length) echec = true;
    if (profil.maxPages && p.n > profil.maxPages) {
      console.error(`  ERREUR : ${p.n} pages, plafond de ${profil.maxPages} dépassé`);
      echec = true;
    }
    if (!SANS_CONTROLE) {
      const c = spawnSync(process.execPath, [join(racine, 'tools/manuel/controle-manuel.mjs'), '--profil', build, pdf], { stdio: 'inherit', cwd: racine, env: { ...process.env, PATH: `/mingw64/bin${process.platform === 'win32' ? ';' : ':'}${process.env.PATH}` } });
      if (c.status !== 0) echec = true;
    }
  }
  if (!GARDER && !SANS_PDF) rmSync(build, { recursive: true, force: true });
} finally {
  // Le HTML d'assemblage d'un manuel personnel porte le nom de l'agent : il ne reste jamais dans le dépôt.
  if (destinataire) rmSync(build, { recursive: true, force: true });
}

if (PLAN) {
  const f = join(srcProfils, 'plan-captures.json');
  const sortie = {};
  for (const [id, l] of Object.entries(plan)) if (l.length) sortie[id] = l;
  writeFileSync(f, JSON.stringify({ _doc: 'ENGENDRÉ par docs/manuels/generer-profils.mjs --plan : captures du manuel complet à refaire avec le rôle du profil (lu par capture_manuel_test.dart, SIGH_PROFILS=1).', profils: sortie }, null, 1) + '\n');
  console.log(`\nPlan écrit : ${f}`);
}

// L'index LISEZ-MOI : profil -> rôle(s) -> écrans principaux -> pages.
if (!PLAN && !SANS_PDF && !LIVRAISON && !AGENTS) {
  writeFileSync(fichierPages, JSON.stringify(pagesConnues, null, 1) + '\n');
  const PEU_UTILES = new Set(['AUTH', 'SUP', 'RAP', 'DASH', 'PIL', 'IMP', 'M10X']);
  const lignes = config.profils.map((p) => {
    const rl = p.roles.filter((r) => roleParId[r]);
    const compte = new Map();
    for (const e of manifeste.ecrans) {
      if (e.hub || PEU_UTILES.has(e.module)) continue;
      if (p.modules && !p.modules.includes(e.module)) continue;
      const d = rl.map((r) => (reservesAGeste[e.id] && !references.gestes.find((g) => g.id === reservesAGeste[e.id])?.rolesDefaut.includes(roleParId[r].label) ? undefined : rbac.parRole[r]?.[e.id] ?? (modele[e.id] ? rbac.parRole[r]?.[modele[e.id]] : undefined))).filter((x) => x && x[0]);
      if (!d.length) continue;
      if (e.module === 'M10' && /^m10-(mes|propositions-planning)$/.test(e.id) && !p.modules) continue;
      const k = e.moduleLabel;
      compte.set(k, (compte.get(k) || 0) + (d.some((x) => x[1]) ? 2 : 1));
    }
    const principaux = [...compte].sort((a, b) => b[1] - a[1]).slice(0, 5).map(([k]) => k);
    if (p.general) return `| **${p.couverture || p.titre}** | Tous les métiers (découverte) | Connexion, navigation, journée type de chaque métier, gestes de base, glossaire | ${pagesConnues[p.id] ?? '—'} (plafond ${p.maxPages}) | \`${p.fichier}\` |`;
    return `| ${p.titre} | ${rl.map(libelleAffiche).join(' ; ')} | ${principaux.join(' ; ')} | ${pagesConnues[p.id] ?? '—'} | \`${p.fichier}\` |`;
  });
  const md = `# Manuels d'utilisation par profil

Un manuel PDF par profil de poste : première connexion, journée type pas à pas (scénarios avec captures de l'écran **tel que ce rôle le voit**), refus fréquents, synchronisation hors ligne, ce qu'on ne fait jamais, aide-mémoire. Chaque manuel ne décrit que les écrans et les gestes que le rôle du profil détient par défaut ; les droits se règlent dans **Rôles et permissions**. Le manuel complet reste \`docs/manuels/Manuel-utilisateur-SIGH-CBG.pdf\`. Chaque PDF est aussi placé À PLAT dans \`docs/manuels/\` (même nom, même source : voir \`docs/manuels/LISEZ-MOI.md\`).

| Profil | Rôle(s) (matrice des droits) | Écrans principaux | Pages | Fichier |
|---|---|---|---|---|
${lignes.join('\n')}

## Produire les PDF

\`\`\`bash
node docs/manuels/generer-profils.mjs --plan                  # liste des captures à refaire avec le rôle du profil
cd apps/poste && SIGH_PROFILS=1 SIGH_CAPTURES=../../docs/manuels/src/profils/captures flutter test test/capture_manuel_test.dart
node docs/manuels/generer-profils.mjs [profil…]               # assemble, rend le PDF, compte les pages, contrôle
\`\`\`

La table profil -> rôle(s) est \`docs/manuels/profils.json\` (seule source : le générateur ne code aucun rôle). Le texte propre à chaque profil est \`docs/manuels/src/profils/<profil>/profil.html\` ; les chapitres communs sont \`docs/manuels/src/profils/commun/\` ; les sections détaillées sont reprises par identifiant du manuel complet (\`docs/manuels/src/utilisateur/manuel.html\`) : une source, jamais deux.
`;
  writeFileSync(join(sortieDir, 'LISEZ-MOI.md'), md);
}
process.exit(echec ? 1 : 0);
