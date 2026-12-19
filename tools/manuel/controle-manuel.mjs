#!/usr/bin/env node
// CONTRÔLE AUTOMATIQUE DU MANUEL ADMINISTRATEUR (Direction, 21/11/2026). Lit le manuel assemblé (manuel.html + ses `<!-- INCLURE ch-….html -->`) et ÉCHOUE (code 1) si :
//   1. une phrase interdite apparaît (« non vérifié », « non testé », « n'est pas vérifié », « à vérifier »… ; « 99 / 100 », « question 65 », « à confirmer par la Direction »…) ;
//   2. une figure référence une capture inexistante (PNG ou repères JSON absents) ;
//   3. un écran des inventaires (docs/modifications/manuel-m1-inventaire.md, m2, m3) n'a aucune figure dans le manuel ;
//   4. une taille de police du CSS est sous les minimums de la Direction (corps >= 12 pt, tableaux >= 11 pt, légendes >= 10,5 pt, tout le reste >= 10,5 pt) ;
//   5. la table des matières du PDF n'a pas de numéros de page (le PDF est lu par `pdftotext` ; absent : le contrôle le dit et échoue).
//
//   node tools/manuel/controle-manuel.mjs [--sans-pdf] [dossier-source] [pdf]
//   (par défaut : docs/manuels/src/admin et docs/manuels/Manuel-administrateur-SIGH-CBG.pdf ; `--sans-pdf` saute le contrôle 5.)
import { readFileSync, existsSync, mkdtempSync, rmSync } from 'node:fs';
import { resolve, join, dirname } from 'node:path';
import { execFileSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import { tmpdir } from 'node:os';

const racine = resolve(dirname(fileURLToPath(import.meta.url)), '..', '..');
const args = process.argv.slice(2).filter((a) => !a.startsWith('--'));
const sansPdf = process.argv.includes('--sans-pdf');
// `--profil` : un manuel PAR PROFIL (docs/manuels/generer-profils.mjs) : pas d'inventaire d'écrans de l'administrateur (3), et le sommaire s'appelle « Table des matières » (5).
const profil = process.argv.includes('--profil');
const src = resolve(args[0] || join(racine, 'docs/manuels/src/admin'));
const pdf = resolve(args[1] || join(racine, 'docs/manuels/Manuel-administrateur-SIGH-CBG.pdf'));
const echecs = [];
const echec = (n, m) => echecs.push(`[${n}] ${m}`);

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Le manuel assemblé
// ---------------------------------------------------------------------------------------------------------------------------------------------
function assembler() {
  const page = readFileSync(join(src, 'manuel.html'), 'utf8');
  return page.replace(/<!--\s*INCLURE\s+([^\s>]+)\s*-->/g, (_, nom) => {
    const f = join(src, nom);
    if (!existsSync(f)) {
      echec('assemblage', `inclusion absente : ${nom}`);
      return '';
    }
    return readFileSync(f, 'utf8');
  });
}
const html = assembler();
const sansCommentaires = html.replace(/<!--[\s\S]*?-->/g, '');
const texte = sansCommentaires
  .replace(/<style[\s\S]*?<\/style>/g, ' ')
  .replace(/<[^>]+>/g, ' ')
  .replace(/&nbsp;/g, ' ')
  .replace(/&amp;/g, '&')
  .replace(/[\u2019\u2018]/g, "'")
  .replace(/\s+/g, ' ');
const bas = texte.toLowerCase();

// ---------------------------------------------------------------------------------------------------------------------------------------------
// 1. Phrases interdites
// ---------------------------------------------------------------------------------------------------------------------------------------------
const INTERDITES = [
  /non[ -]v[ée]rifi/, /non[ -]test[ée]/, /n'est pas v[ée]rifi/, /n'a pas [ée]t[ée] v[ée]rifi/, /n'ont pas [ée]t[ée] v[ée]rifi/, /reste à contr[ôo]ler/, /pas encore essay[ée]/,
  /limites? de v[ée]rification/, /(?<!horloge )(?<!sert )(?<!servent )à v[ée]rifier/, /ce qui n'est pas v[ée]rifi/, /non v[ée]rifi[ée]e? à l'[ée]cran/,
  /99 ?\/ ?100/, /question 65/, /deux refus sont gard[ée]s/, /à confirmer par la direction/, /d[ée]cision en attente/, /en attente de d[ée]cision/, /en attente de la direction/,
  /listes\.socle\.services/, /n'[ée]coute que (?:sur )?127\.0\.0\.1/, /ne peut pas joindre la m[èe]re/,
];
for (const re of INTERDITES) {
  const m = bas.match(re);
  if (m) {
    const i = m.index;
    echec('phrase interdite', `« ${m[0]} » dans : …${texte.slice(Math.max(0, i - 70), i + 90)}…`);
  }
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// 2. Figures et captures
// ---------------------------------------------------------------------------------------------------------------------------------------------
const captures = [...sansCommentaires.matchAll(/data-capture="([^"]+)"/g)].map((m) => m[1]);
const utilisees = new Set(captures.map((c) => c.replace(/^captures\//, '')));
for (const c of new Set(captures)) {
  if (!existsSync(join(src, `${c}.png`))) echec('figure', `capture inexistante : ${c}.png`);
  if (!existsSync(join(src, `${c}.json`))) echec('figure', `repères inexistants : ${c}.json`);
}
for (const m of sansCommentaires.matchAll(/<img[^>]*src="([^"]+)"/g)) {
  if (/^(https?:|data:)/.test(m[1])) continue;
  if (!existsSync(join(src, m[1]))) echec('figure', `image inexistante : ${m[1]}`);
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// 3. Inventaires : chaque écran a au moins une figure
// ---------------------------------------------------------------------------------------------------------------------------------------------
function lignesTableau(fichier) {
  const t = readFileSync(join(racine, 'docs/modifications', fichier), 'utf8').replace(/\r/g, '').split('\n');
  const lignes = [];
  let entete = null;
  for (const l of t) {
    if (!l.startsWith('|')) {
      entete = null;
      continue;
    }
    const cells = l.split('|').slice(1, -1).map((c) => c.trim());
    if (cells.every((c) => /^:?-{2,}:?$/.test(c))) continue;
    if (!entete) {
      entete = cells;
      continue;
    }
    lignes.push({ entete, cells });
  }
  return lignes;
}
function cherche(fichier, prefixe, colonne) {
  let nb = 0;
  let sans = 0;
  for (const { entete, cells } of lignesTableau(fichier)) {
    const k = entete.findIndex((e) => colonne.test(e));
    if (k < 0) continue;
    const nom = cells[0].replace(/`/g, '');
    if (!nom) continue;
    nb++;
    const cap = cells[k];
    const numeros = new Set();
    // « 23 à 29 », « 01, 02 (390 px) », « 22-config-entete » : on collecte les rangs
    for (const m of cap.matchAll(/(\d{1,3})\s*(?:à|-)\s*(\d{1,3})(?![-a-z])/g)) {
      const a = Number(m[1]);
      const b = Number(m[2]);
      if (b > a && b - a < 40) for (let i = a; i <= b; i++) numeros.add(i);
    }
    for (const m of cap.matchAll(/(?<![\d])(\d{1,3})(?=[-\s,)]|$)/g)) numeros.add(Number(m[1]));
    const ok = [...numeros].some((n) => {
      const nn = String(n).padStart(2, '0');
      return [...utilisees].some((u) => u.startsWith(`${prefixe}-${nn}-`) || u.startsWith(`${prefixe}-${n}-`));
    });
    if (!ok) {
      sans++;
      echec('inventaire', `${fichier} : l'écran « ${nom} » n'a aucune figure dans le manuel (captures : ${cap || 'aucune'})`);
    }
  }
  return { nb, sans };
}
const vide = { nb: 0, sans: 0 };
const inv = profil
  ? [vide, vide, vide]
  : [
      cherche('manuel-m1-inventaire.md', 'mere', /captures? (de ce chapitre|du chapitre)/i),
      cherche('manuel-m2-inventaire.md', 'cfg', /captures? du chapitre/i),
      cherche('manuel-m3-inventaire.md', 'relais', /captures?/i),
    ];

// ---------------------------------------------------------------------------------------------------------------------------------------------
// 4. Tailles de police du CSS : feuilles chargées par le manuel, dans l'ordre ; pour chaque sélecteur, la DERNIÈRE valeur compte
// ---------------------------------------------------------------------------------------------------------------------------------------------
const feuilles = [...html.matchAll(/<link[^>]*rel="stylesheet"[^>]*href="([^"]+)"/g)].map((m) => resolve(src, m[1]));
const tailles = new Map(); // sélecteur -> { pt, fichier }
const enPt = (v) => {
  const m = String(v).trim().match(/^([\d.]+)(pt|px)$/);
  if (!m) return null;
  return m[2] === 'pt' ? Number(m[1]) : Number(m[1]) * 0.75;
};
for (const f of feuilles) {
  if (!existsSync(f)) {
    echec('police', `feuille de style absente : ${f}`);
    continue;
  }
  const css = readFileSync(f, 'utf8').replace(/\/\*[\s\S]*?\*\//g, '');
  for (const m of css.matchAll(/([^{}@]+)\{([^{}]*)\}/g)) {
    const fs = m[2].match(/(?:^|;)\s*font-size\s*:\s*([^;]+)/);
    if (!fs) continue;
    const pt = enPt(fs[1]);
    if (pt === null) continue; // em, %, inherit : relatif, hérite d'une taille déjà contrôlée
    for (const sel of m[1].split(',').map((s) => s.trim().replace(/\s+/g, ' '))) tailles.set(sel, { pt, fichier: f.split(/[\\/]/).slice(-2).join('/') });
  }
}
// Minimums ABAISSÉS d'un cran (Direction, 29/11 puis 01/12/2026 : « réduire la taille des textes » des manuels) : corps 10,5 pt, tableaux 9 pt, légendes 8,5 pt, le reste 8,5 pt.
const MIN_GENERAL = 8.5;
for (const [sel, { pt, fichier }] of tailles) {
  if (sel === '.marqueur-page') continue; // marqueur de pagination invisible (1 px, blanc, masqué au rendu final)
  let min = MIN_GENERAL;
  if (sel === 'html') min = 10.5;
  else if (/(^|[ >])(table|th|td)\b|\.tableau|table\./.test(sel) && !/code/.test(sel)) min = 9;
  else if (/figcaption/.test(sel)) min = 8.5;
  // Ces minimums (10,5 / 9 / 8,5 pt) sont ceux du manuel administrateur ; la feuille commune du manuel d'utilisation (10 pt) ne les suit pas : un manuel par profil la reprend telle quelle.
  if (pt < min && !profil) echec('police', `${sel} { font-size: ${pt} pt } sous le minimum de ${min} pt (${fichier})`);
}
if (!tailles.has('html')) echec('police', 'aucune taille de police sur « html » (corps du texte)');

// ---------------------------------------------------------------------------------------------------------------------------------------------
// 5. Table des matières : numéros de page (lus dans le PDF)
// ---------------------------------------------------------------------------------------------------------------------------------------------
let toc = null;
if (!sansPdf) {
  if (!existsSync(pdf)) echec('sommaire', `PDF introuvable : ${pdf} (le générer d'abord, ou lancer avec --sans-pdf)`);
  else {
    let pages = null;
    const dossier = mkdtempSync(join(tmpdir(), 'controle-'));
    try {
      const sortie = execFileSync('pdftotext', ['-enc', 'UTF-8', '-layout', pdf, '-'], { maxBuffer: 256 * 1024 * 1024 }).toString('utf8');
      pages = sortie.split('\f');
    } catch (e) {
      echec('sommaire', `pdftotext inutilisable (${e.code || e.status}) : le sommaire ne peut pas être lu dans le PDF (PATH="/mingw64/bin:$PATH" sous Git Bash)`);
    } finally {
      rmSync(dossier, { recursive: true, force: true });
    }
    if (pages) {
      const i0 = pages.findIndex((p) => (profil ? /Table des mati/.test(p) : /Sommaire/.test(p) && /Partie I/.test(p)));
      if (i0 < 0) echec('sommaire', 'aucune page « Sommaire » trouvée dans le PDF');
      else {
        let lignes = [];
        for (let i = i0; i < pages.length; i++) {
          const l = pages[i].split('\n').map((x) => x.replace(/\s+$/, '')).filter(Boolean);
          const avecNumero = l.filter((x) => /\s\d{1,3}$/.test(x)).length;
          if (i > i0 && avecNumero < 3) break;
          lignes = lignes.concat(l);
        }
        // titres attendus : h1 et h2 de <main>, hors « hors-tdm »
        const main = sansCommentaires.match(/<main[\s\S]*<\/main>/)?.[0] || '';
        const titres = [...main.matchAll(/<h([12])\b[^>]*>([\s\S]*?)<\/h\1>/g)].map((m) => m[2].replace(/<[^>]+>/g, ' ').replace(/&amp;/g, '&').replace(/\s+/g, ' ').trim());
        const norm = (x) => x.toLowerCase().replace(/[’‘]/g, "'").replace(/[^a-z0-9à-ÿ]+/g, ' ').trim();
        // une entrée du sommaire = un titre, des espaces, un numéro de page en fin de ligne (une ligne de titre trop long se replie sans numéro)
        const entrees = lignes
          .map((l) => l.match(/^\s*(.+?)\s{2,}(\d{1,3})\s*$/))
          .filter(Boolean)
          .map((m) => ({ t: norm(m[1]), n: Number(m[2]) }));
        let trouves = 0;
        let sansNumero = 0;
        let desordre = 0;
        let precedent = 0;
        for (const e of entrees) {
          if (e.n < precedent) desordre++;
          precedent = Math.max(precedent, e.n);
        }
        for (const t of titres) {
          const cle = norm(t).slice(0, 18);
          if (!cle) continue;
          const e = entrees.find((x) => x.t.includes(cle) || cle.includes(x.t.slice(0, 18)));
          if (e) trouves++;
          else if (norm(lignes.join(' ')).includes(cle)) sansNumero++;
        }
        toc = { titres: titres.length, trouves, sansNumero, desordre, lignes: lignes.length };
        if (titres.length === 0) echec('sommaire', 'aucun titre dans le manuel');
        if (trouves < titres.length * 0.9) echec('sommaire', `le sommaire du PDF ne reprend que ${trouves} des ${titres.length} titres`);
        if (sansNumero > 0) echec('sommaire', `${sansNumero} titre(s) du sommaire sans numéro de page`);
        if (desordre > Math.ceil(titres.length * 0.02)) echec('sommaire', `numéros de page non croissants (${desordre} reculs) : le sommaire ne suit pas le document`);
      }
    }
  }
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
console.log(`Manuel : ${(html.length / 1024).toFixed(0)} Ko assemblés, ${captures.length} figures annotées (${utilisees.size} captures distinctes).`);
console.log(`Inventaires : m1 ${inv[0].nb} écrans (${inv[0].sans} sans figure), m2 ${inv[1].nb} (${inv[1].sans}), m3 ${inv[2].nb} (${inv[2].sans}).`);
console.log(`Polices : ${tailles.size} tailles absolues contrôlées, html = ${tailles.get('html')?.pt} pt.`);
if (toc) console.log(`Sommaire du PDF : ${toc.trouves}/${toc.titres} titres retrouvés, ${toc.sansNumero} sans numéro.`);
if (echecs.length) {
  console.error(`\nÉCHEC : ${echecs.length} problème(s)\n` + echecs.map((e) => ` - ${e}`).join('\n'));
  process.exit(1);
}
console.log('OK : le manuel passe tous les contrôles.');
