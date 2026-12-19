// COORDONNÉES DE L'ÉDITEUR ET DE LA MAÎTRISE D'ŒUVRE : lecture du fichier PRIVÉ, graines des livrables et CONTRÔLE DE FUITE vers git.
// Décision de la Direction du 25/11/2026 : ces coordonnées sont dans le poste, le relais, le mobile et tous les manuels, mais JAMAIS dans git (dépôt public).
// Ce module ne porte AUCUNE valeur : il lit le fichier privé (SIGH_COUVERTURE, sinon ~/.sigh-cbg/couverture.json ; structure de
// docs/manuels/couverture.exemple.json) et n'affiche jamais une valeur, seulement le CHEMIN de la clé (ex. « editeur.courriels[1] »).
// Utilisé par tools/baguidi/construire-livrables-prives.mjs, preparer-paquet-relais.mjs et controle-identite.mjs.
import { readFileSync, existsSync, statSync } from 'node:fs';
import { join, resolve, dirname } from 'node:path';
import { homedir } from 'node:os';
import { execFileSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';

export const racineDepot = resolve(dirname(fileURLToPath(import.meta.url)), '..', '..');
export const CLES_GRAINE = ['editeur', 'editeurAdditionnel', 'maitriseOeuvre'];

/** Le chemin du fichier privé (qu'il existe ou non). */
export function cheminPrive() {
  return resolve(process.env.SIGH_COUVERTURE || join(homedir(), '.sigh-cbg', 'couverture.json'));
}

/** { chemin, donnees } ou null sans fichier. Un JSON illisible lève une erreur (sans citer le contenu). */
export function lireFichierPrive() {
  const chemin = cheminPrive();
  if (!existsSync(chemin)) return null;
  try {
    return { chemin, donnees: JSON.parse(readFileSync(chemin, 'utf8')) };
  } catch {
    throw new Error(`fichier privé illisible (JSON invalide) : ${chemin}`);
  }
}

/** La graine des livrables : le sous-ensemble { editeur, editeurAdditionnel, maitriseOeuvre } du fichier privé (même format que la graine du poste, tr-t68). */
export function graineDe(donnees) {
  const g = {};
  for (const k of CLES_GRAINE) if (donnees?.[k] && typeof donnees[k] === 'object') g[k] = donnees[k];
  return g;
}

/**
 * L'ADRESSE DU RELAIS de la clinique (clé `relais` du fichier privé ; Direction, 25/11/2026 : le relais est sur l'hébergement de la clinique et son adresse n'est écrite
 * NULLE PART dans git). Rend l'adresse normalisée (`https://hôte[:port]`, sans barre finale) ou `null` (clé absente) ; une adresse qui n'est pas en https:// lève une
 * erreur qui ne cite pas la valeur.
 */
export function relaisDe(donnees) {
  const brut = donnees?.relais;
  if (brut == null || (typeof brut === 'string' && !brut.trim())) return null;
  const v = typeof brut === 'string' ? brut.trim().replace(/\/+$/, '') : '';
  if (!/^https:\/\/[^\s/:?#]+(:\d{1,5})?$/i.test(v)) throw new Error('clé « relais » du fichier privé invalide : une adresse https:// complète est attendue (https://hôte, sans chemin)');
  return v;
}

/** Les valeurs privées à ne jamais retrouver dans git, avec le chemin de leur clé. Les titres génériques (« ÉDITEUR »…) et les textes courts sont écartés. */
export function valeursPrivees(donnees) {
  const out = [];
  // L'adresse du relais : l'adresse complète ET le nom d'hôte seul (un domaine cité sans « https:// » est aussi une fuite).
  const relais = typeof donnees?.relais === 'string' ? donnees.relais.trim().replace(/\/+$/, '') : '';
  if (relais) {
    out.push({ cle: 'relais', valeur: relais });
    const hote = relais.replace(/^[a-z]+:\/\//i, '').replace(/[:/].*$/, '');
    if (hote.length >= 5 && hote !== relais) out.push({ cle: 'relais (nom d’hôte)', valeur: hote });
  }
  const visiter = (v, chemin) => {
    if (typeof v === 'string') {
      const t = v.trim();
      if (t.length >= 5) out.push({ cle: chemin, valeur: t });
    } else if (Array.isArray(v)) v.forEach((x, i) => visiter(x, `${chemin}[${i}]`));
    else if (v && typeof v === 'object') for (const [k, x] of Object.entries(v)) if (k !== 'titre') visiter(x, `${chemin}.${k}`);
  };
  for (const k of CLES_GRAINE) visiter(donnees?.[k], k);
  return out;
}

const normaliser = (s) => s.normalize('NFC').toLowerCase().replace(/[’‘`]/g, "'").replace(/\s+/g, ' ');
const echapper = (s) => s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');

/** Un détecteur par valeur : un numéro de téléphone est cherché chiffre à chiffre (séparateurs libres), un texte sans casse ni écart d'apostrophe ou d'espaces. */
function detecteur(valeur) {
  const chiffres = valeur.replace(/\D/g, '');
  if (chiffres.length >= 8 && /^[+\d\s().-]+$/.test(valeur)) {
    const re = new RegExp(chiffres.split('').join('[\\s.()+-]{0,3}'));
    return (texte) => re.test(texte);
  }
  const v = normaliser(valeur);
  return (texte) => texte.includes(v);
}

/** Les fichiers qui peuvent entrer dans git : suivis, plus les non suivis NON ignorés (un `git add -A` les prendrait). */
export function fichiersSuivis(racine = racineDepot) {
  const lister = (args) => execFileSync('git', ['ls-files', '-z', ...args], { cwd: racine, maxBuffer: 256 * 1024 * 1024 }).toString('utf8').split('\0').filter(Boolean);
  return [...new Set([...lister([]), ...lister(['--others', '--exclude-standard'])])];
}

/**
 * CONTRÔLE DE FUITE : cherche chaque valeur privée dans les fichiers qui peuvent entrer dans git et dans les messages de commit de la branche.
 * Rend la liste des trouvailles { ou, cle } : jamais la valeur (propriété `nonControles` : nombre de PDF illisibles faute de pdftotext). `racine` : le dépôt.
 */
export function controleFuite(donnees, { racine = racineDepot, messages = true } = {}) {
  const valeurs = valeursPrivees(donnees).map((x) => ({ ...x, trouve: detecteur(x.valeur) }));
  const trouvailles = [];
  let pdfNonLus = 0;
  if (!valeurs.length) return trouvailles;
  for (const f of fichiersSuivis(racine)) {
    const p = join(racine, f);
    let st;
    try { st = statSync(p); } catch { continue; } // suivi mais supprimé de l'arbre de travail
    if (!st.isFile() || st.size > 64e6) continue;
    let brut;
    if (/\.pdf$/i.test(f)) {
      // PDF : le texte des deux premières pages (page de garde et pied de page) par pdftotext ; sans pdftotext, le PDF est dit non contrôlé.
      try { brut = execFileSync('pdftotext', ['-l', '2', '-enc', 'UTF-8', p, '-'], { maxBuffer: 64 * 1024 * 1024, stdio: ['ignore', 'pipe', 'ignore'] }).toString('utf8'); } catch { pdfNonLus++; continue; }
    } else {
      const b = readFileSync(p);
      if (b.subarray(0, 8000).includes(0)) continue; // binaire (image, police, archive) : aucune valeur saisie n'y est lisible
      brut = b.toString('utf8');
    }
    const texte = normaliser(brut);
    for (const v of valeurs) if (v.trouve(texte)) trouvailles.push({ ou: f, cle: v.cle });
  }
  if (pdfNonLus) trouvailles.nonControles = pdfNonLus;
  if (messages) {
    const log = normaliser(execFileSync('git', ['log', '--format=%B'], { cwd: racine, maxBuffer: 512 * 1024 * 1024 }).toString('utf8'));
    for (const v of valeurs) if (v.trouve(log)) trouvailles.push({ ou: '(messages de commit de la branche)', cle: v.cle });
  }
  return trouvailles;
}

/** Vrai si git ignore ce chemin (relatif au dépôt) : une graine écrite là n'entre jamais dans git. */
export function estIgnore(cheminRelatif, racine = racineDepot) {
  try {
    execFileSync('git', ['check-ignore', '-q', cheminRelatif.replace(/\\/g, '/')], { cwd: racine, stdio: 'ignore' });
    return true;
  } catch {
    return false;
  }
}
