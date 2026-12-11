#!/usr/bin/env node
// GÉNÉRATEUR COMMUN DES MANUELS SIGH-CBG : HTML/CSS → PDF A4 par Playwright (Chromium), reproductible.
//
//   node docs/manuels/generer.mjs [--neutre] <dossier-source> <pdf-de-sortie>
//   ex. node docs/manuels/generer.mjs docs/manuels/src/utilisateur docs/manuels/Manuel-utilisateur-SIGH-CBG.pdf
//
// PAGE DE GARDE : le bloc éditeur / maîtrise d'œuvre / version est inséré dans la section `.couverture` par docs/manuels/couverture.mjs. La couverture RÉELLE est lue hors
// du dépôt (SIGH_COUVERTURE, puis ~/.sigh-cbg/couverture.json) ; sans fichier, ou avec `--neutre`, la couverture est NEUTRE (dite à la console). `--livraison` est accepté
// (alias sans effet ici : il ne change que le dossier de sortie de generer-tous.mjs et generer-profils.mjs).
// Le dossier source contient `manuel.html` (le document) et, au besoin, `captures/<nom>.png` + `captures/<nom>.json` (repères écrits par un test de
// capture Flutter : rectangles des boutons, des clés, des infobulles). Ce que fait le script :
//   1. CAPTURES ANNOTÉES — chaque `<figure class="capture" data-capture="captures/NOM" data-cibles='[…]'>` devient un SVG : la capture, un cadre et une
//      FLÈCHE rouge vers chaque cible, et une pastille numérotée. Une cible se désigne par `{"bouton":"Libellé"}`, `{"cle":"cle-flutter"}`,
//      `{"info":"Infobulle"}`, `{"onglet":"Libellé"}` ou `{"rect":[x,y,l,h]}` (coordonnées logiques de l'écran), avec `"de":"haut|bas|gauche|droite"`
//      (côté d'où vient la flèche) et `"n"` (rang parmi les homonymes). `data-recadrage="x,y,l,h"` ne montre qu'une partie de l'écran. Une cible
//      introuvable ARRÊTE la génération en la nommant : une flèche qui pointe le vide est pire que pas de flèche.
//   2. PAGINATION — premier rendu, lecture du numéro de page de chaque titre (marqueurs invisibles `§P<id>§` relus par `pdftotext`), puis second rendu
//      avec les numéros dans la table des matières (liens internes dans les deux cas). Sans `pdftotext`, la table garde ses liens sans numéros.
//   3. SIGNETS — le plan du PDF suit les titres h1/h2 (option `outline` de Chromium) ; pied de page « page X / Y ».
//   3 bis. ENCADRÉS ET RÉFÉRENCES — `data-titre="…"` sur un `.encadre` devient son titre ; les classes `bonne`, `observer`, `param` se ramènent à `astuce`, `info`,
//      `info` ; `.ch` et `.flux` (chemins de menu) reçoivent leurs flèches ; si `references.json` est à côté du manuel, les tableaux `<tbody data-ref="gestes">` et
//      `<div data-ref="parametres">` en sont remplis (extraction du code par outils/extraire_references.dart) et `data-compte` y compte ses éléments.
//   3 ter. PARTIES — un `<h1 class="partie">` ouvre une partie : il figure dans le sommaire comme bandeau, avant ses chapitres.
//   4. INCLUSIONS — une ligne `<!-- INCLURE fichier.html -->` est remplacée par le contenu du fichier (chemin relatif au dossier source ; s'il est un
//      document complet, seul le contenu de son <body>, ou de son <main>, est repris). Fichier ABSENT : la directive disparaît sans erreur (l'annexe
//      « Catalogue de tous les écrans » n'existe pas toujours). Les captures des fichiers inclus suivent les mêmes règles que celles du manuel.
//   5. ÉDITION ABRÉGÉE (`--abrege`, demande de l'utilisateur du 11/12/2026) : le MÊME contenu (textes, tableaux, captures, catalogue) mis en page serré pour tenir
//      en 120 à 150 pages : texte plus petit, marges réduites, deux colonnes, chapitres enchaînés sans saut de page, captures à la largeur d'une colonne. Les sources
//      ne changent pas ; seule une feuille de style est ajoutée au rendu (FEUILLE_ABREGEE).
import { createRequire } from 'node:module';
import { readFileSync, writeFileSync, existsSync, readdirSync, mkdtempSync, mkdirSync, rmSync } from 'node:fs';
import { resolve, join, dirname, basename } from 'node:path';
import { execFileSync } from 'node:child_process';
import { tmpdir } from 'node:os';
import { pathToFileURL } from 'node:url';
import { lireCouverture, htmlGarde, textePied } from './couverture.mjs';

const require = createRequire(import.meta.url);
const { chromium } = require('playwright');

const [srcArg, sortieArg] = process.argv.slice(2).filter((a) => !a.startsWith('--'));
if (!srcArg || !sortieArg) {
  console.error('Usage : node docs/manuels/generer.mjs [--neutre] [--abrege] <dossier-source> <pdf-de-sortie>');
  process.exit(2);
}
const abrege = process.argv.includes('--abrege');
const src = resolve(srcArg);
const sortie = resolve(sortieArg);
const couverture = lireCouverture(process.argv.includes('--neutre'), sortie);
const page_html = join(src, 'manuel.html');
if (!existsSync(page_html)) {
  console.error(`Introuvable : ${page_html}`);
  process.exit(2);
}

// Les repères des captures, lus côté Node (le navigateur ne lit pas file:// par fetch).
const reperes = {};
const dossierCaptures = join(src, 'captures');
if (existsSync(dossierCaptures)) {
  for (const f of readdirSync(dossierCaptures)) {
    if (f.endsWith('.json')) reperes[`captures/${f.replace(/\.json$/, '')}`] = JSON.parse(readFileSync(join(dossierCaptures, f), 'utf8'));
  }
}

// Les inclusions : le document assemblé est écrit à côté du manuel (même dossier, donc mêmes chemins relatifs pour les images et la feuille de style),
// sous un nom temporaire supprimé à la fin.
function inclure(texte) {
  return texte.replace(/<!--\s*INCLURE\s+([^\s>]+)\s*-->/g, (_, nom) => {
    const f = join(src, nom);
    if (!existsSync(f)) {
      console.warn(`Inclusion absente (ignorée) : ${nom}`);
      return '';
    }
    let contenu = readFileSync(f, 'utf8');
    const corps = contenu.match(/<main[^>]*>([\s\S]*)<\/main>/i) || contenu.match(/<body[^>]*>([\s\S]*)<\/body>/i);
    if (corps) contenu = corps[1];
    console.log(`Inclusion : ${nom} (${(contenu.length / 1024).toFixed(0)} Ko)`);
    return contenu;
  });
}
const fichierReferences = join(src, 'references.json');
const references = existsSync(fichierReferences) ? JSON.parse(readFileSync(fichierReferences, 'utf8')) : null;
const html = inclure(readFileSync(page_html, 'utf8'));
const page_assemblee = join(src, `.manuel-assemble-${process.pid}.html`);
writeFileSync(page_assemblee, html);
process.on('exit', () => rmSync(page_assemblee, { force: true }));
// PIED DE PAGE UNIQUE (Direction, 25/11/2026) : « SIGH-CBG — Manuel d’utilisation » sur tous les manuels (la balise `pied` des sources n'est plus lue).
const pied = abrege ? 'SIGH-CBG — Manuel d’utilisation (édition abrégée)' : 'SIGH-CBG — Manuel d’utilisation';
const margePied = abrege ? '8mm' : '20mm';
// Mise en page serrée de l'édition abrégée : rien n'est retiré, tout est resserré.
const FEUILLE_ABREGEE = `
@page { size: A4; margin: 7mm 8mm 12mm 8mm; }
@page couverture { margin: 0; }
html { font-size: 6.8pt !important; line-height: 1.2 !important; }
main { column-count: 2; column-gap: 5mm; column-fill: auto; }
main h1 { break-before: auto !important; column-span: all; font-size: 12pt !important; margin: 0.5em 0 0.3em !important; padding-bottom: 0.15em !important; border-bottom-width: 2px !important; }
main h1.partie { break-before: auto !important; margin: 0.8em 0 0.3em !important; font-size: 15pt !important; border-bottom: 2px solid currentColor !important; }
main h2 { font-size: 9.5pt !important; margin: 0.7em 0 0.2em !important; }
main h3 { font-size: 8.4pt !important; margin: 0.6em 0 0.15em !important; }
main h4 { font-size: 7.8pt !important; margin: 0.5em 0 0.1em !important; }
main p, main li { margin-top: 0.15em !important; margin-bottom: 0.25em !important; }
main ul, main ol { padding-left: 1.2em !important; margin: 0.2em 0 0.3em !important; }
main table { font-size: 6.6pt !important; margin: 0.3em 0 0.5em !important; }
main table th, main table td { padding: 0.18em 0.3em !important; }
main figure.capture .capture-svg { max-height: 60mm; }
main figure.capture:not(.telephone) { width: 92%; margin-left: auto !important; margin-right: auto !important; }
main figure.capture, main figure.schema { margin: 0.3em 0 0.5em !important; }
main figure figcaption { font-size: 6.4pt !important; margin-top: 0.15em !important; }
main figure.capture.telephone { width: 36mm !important; }
main figure.capture.telephone.haut { width: 33mm !important; }
main .encadre { font-size: 6.8pt !important; padding: 0.3em 0.5em 0.3em 2.5em !important; margin: 0.3em 0 0.5em !important; }
main .encadre::before { left: 0.5em !important; top: 0.4em !important; width: 1.4em !important; height: 1.4em !important; }
main .encadre .titre { font-size: 6.8pt !important; }
main pre, main code { font-size: 6.6pt !important; }
main .cat-fiche { margin: 0 0 0.6em !important; break-inside: avoid; }
main .cat-fiche h4 { font-size: 8pt !important; margin: 0.3em 0 0.1em !important; }
main .cat-chemin, main .cat-desc, main .cat-acces { font-size: 7pt !important; margin: 0 0 0.1em !important; }
main .cat-role { font-size: 6.2pt !important; }
main .cat-capture img { width: 78% !important; }
main .cat-capture figcaption, main .cat-id { font-size: 6pt !important; }
.tdm { column-count: 2; column-gap: 6mm; font-size: 7pt; }
.tdm h1 { column-span: all; }
`;

const piedTemplate = `<div style="width:100%;font-family:'Liberation Sans',Arial,sans-serif;font-size:16px;color:#475569;padding:0 ${margePied};display:flex;justify-content:space-between;">
  <span>${textePied(pied, couverture)}</span><span>Page <span class="pageNumber"></span> / <span class="totalPages"></span></span></div>`;

/** Dans la page : annote les captures, pose les marqueurs de pagination. Rend la liste des erreurs. */
function preparer({ reperes, references }) {
  const NS = 'http://www.w3.org/2000/svg';
  const erreurs = [];
  const esc = (s) => String(s ?? '').replace(/[&<>]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;' })[c]);
  // Annexes remplies depuis references.json (gestes réservés, paramètres de clinique).
  if (references) {
    const tg = document.querySelector('[data-ref="gestes"]');
    if (tg) {
      tg.innerHTML = references.gestes
        .map((g) => `<tr><td><code>${esc(g.id)}</code></td><td><strong>${esc(g.libelle)}</strong><br><span class="petit">${esc(g.aide)}</span></td>`
          + `<td>${esc(g.module === '*' ? 'Tous' : g.module)}${g.ecran ? `<br><code>${esc(g.ecran)}</code>` : ''}</td>`
          + `<td>${g.rolesDefaut.length ? g.rolesDefaut.map(esc).join(', ') : (g.suitEcran ? 'Suit la lecture de l’écran' : 'Aucun')}</td></tr>`)
        .join('');
    }
    const dp = document.querySelector('[data-ref="parametres"]');
    if (dp) {
      const parFamille = {};
      for (const p of references.parametres) (parFamille[p.famille] ||= []).push(p);
      const val = (p) => {
        if (p.contact || String(p.cle).startsWith('support.editeur')) return '<em>à renseigner par la clinique</em>';
        if (p.defaut === '' || p.defaut === null) return '<em>vide</em>';
        if (p.defaut === true) return 'oui';
        if (p.defaut === false) return 'non';
        return esc(p.libellesChoix?.[p.defaut] ?? p.defaut);
      };
      dp.innerHTML = Object.entries(parFamille)
        .map(([f, ps]) => `<h3 class="famille">${esc(references.familles[f] || f)}</h3><table class="tableau ref"><thead><tr><th style="width:34%">Clé</th><th>Paramètre</th><th style="width:15%">Défaut semé</th><th style="width:11%">Bornes</th></tr></thead><tbody>`
          + ps.map((p) => `<tr><td><code>${esc(p.cle)}</code></td><td>${esc(p.libelle)}${p.branche ? '' : ' <span class="nb">non branché</span>'}${p.geste ? ` <span class="petit">(geste <code>${esc(p.geste)}</code>)</span>` : ''}</td><td>${val(p)}</td><td>${p.min != null && p.max != null ? `${p.min} à ${p.max}` : ''}</td></tr>`).join('')
          + '</tbody></table>')
        .join('');
    }
    for (const n of document.querySelectorAll('[data-compte]')) n.textContent = String(references[n.dataset.compte]?.length ?? '?');
  }
  // Encadrés : titre par `data-titre`, classes ramenées à la feuille commune.
  const RAMENE = { bonne: 'astuce', observer: 'info', param: 'info' };
  for (const e of document.querySelectorAll('.encadre')) {
    for (const [de, vers] of Object.entries(RAMENE)) if (e.classList.contains(de)) { e.classList.remove(de); e.classList.add(vers); }
    if (!e.querySelector(':scope > .titre')) {
      const titre = e.dataset.titre;
      if (titre) {
        const t = document.createElement('span');
        t.className = 'titre';
        t.textContent = titre;
        e.prepend(t);
      }
    }
  }
  // Chemins de menu (éléments en gras) et enchaînements de gestes, séparés par ➔.
  for (const n of document.querySelectorAll('.ch, .flux')) {
    const parts = n.textContent.split('➔').map((x) => x.trim());
    const gras = n.classList.contains('ch');
    n.innerHTML = parts.map((x) => (gras ? `<strong>${esc(x)}</strong>` : esc(x))).join('<span class="fleche">➔</span>');
  }
  const el = (n, a = {}) => {
    const e = document.createElementNS(NS, n);
    for (const [k, v] of Object.entries(a)) e.setAttribute(k, v);
    return e;
  };
  for (const fig of document.querySelectorAll('figure.capture')) {
    const nom = fig.dataset.capture;
    const r = reperes[nom];
    if (!r) {
      erreurs.push(`capture sans repères : ${nom}`);
      continue;
    }
    const [W, H] = r.taille;
    let [cx, cy, cw, ch] = (fig.dataset.recadrage || `0,0,${W},${H}`).split(',').map(Number);
    const cibles = JSON.parse(fig.dataset.cibles || '[]');
    const svg = el('svg', { viewBox: `${cx} ${cy} ${cw} ${ch}`, class: 'capture-svg', role: 'img' });
    // Une capture haute ne doit jamais dépasser la page : au-delà d'un rapport hauteur/largeur de 1,3, elle se réduit et se centre.
    if (ch / cw > 1.3 && !fig.classList.contains('telephone')) {
      svg.style.width = `${(130 / (ch / cw)).toFixed(1)}%`;
      svg.style.margin = '0 auto';
    }
    const defs = el('defs');
    const clip = el('clipPath', { id: `clip-${Math.random().toString(36).slice(2)}` });
    clip.append(el('rect', { x: cx, y: cy, width: cw, height: ch, rx: 0 }));
    defs.append(clip);
    svg.append(defs);
    const img = el('image', { href: `${nom}.png`, x: 0, y: 0, width: W, height: H, preserveAspectRatio: 'none' });
    svg.append(img);
    // Échelle de dessin : épaisseurs et pastilles constantes à l'impression, quelle que soit la largeur recadrée.
    const k = (cw / (r.largeurReference || 1440)) * 1.35;
    cibles.forEach((c, i) => {
      let rect = null;
      const n = c.n || 0;
      if (c.rect) rect = c.rect;
      else if (c.bouton) rect = (r.boutons.filter((b) => b.libelle === c.bouton)[n] || {}).rect;
      else if (c.cle) rect = r.cles[c.cle];
      else if (c.info) rect = (r.infobulles.filter((b) => b.message === c.info)[n] || {}).rect;
      else if (c.onglet) rect = (r.onglets.filter((b) => b.libelle === c.onglet)[n] || {}).rect;
      if (!rect) {
        erreurs.push(`${nom} : cible introuvable ${JSON.stringify(c)}`);
        return;
      }
      const [x, y, w, h] = rect;
      const m = 4 * k;
      svg.append(el('rect', { x: x - m, y: y - m, width: w + 2 * m, height: h + 2 * m, rx: 6 * k, fill: 'none', stroke: '#D32F2F', 'stroke-width': 3 * k }));
      // La flèche vient du côté demandé, sinon du côté où il y a le plus de place dans le cadre visible.
      const mx = x + w / 2, my = y + h / 2;
      let de = c.de;
      if (!de) {
        const place = { bas: cy + ch - (y + h), haut: y - cy, gauche: x - cx, droite: cx + cw - (x + w) };
        de = Object.entries(place).sort((a, b) => b[1] - a[1])[0][0];
      }
      const L = (c.long || 90) * k;
      const d = 0.55; // inclinaison légère : la flèche se lit mieux en biais
      const R = 15 * k;
      const trace = (cote) => {
        if (cote === 'bas') return [mx + L * d, y + h + m + 2 * k + L, mx, y + h + m + 2 * k];
        if (cote === 'haut') return [mx - L * d, y - m - 2 * k - L, mx, y - m - 2 * k];
        if (cote === 'gauche') return [x - m - 2 * k - L, my + L * d, x - m - 2 * k, my];
        return [x + w + m + 2 * k + L, my + L * d, x + w + m + 2 * k, my];
      };
      // La pastille doit rester DANS le cadre visible : sinon la flèche change de côté.
      const dedans = ([px, py]) => px - 1.6 * R >= cx && px + 1.6 * R <= cx + cw && py - 1.6 * R >= cy && py + 1.6 * R <= cy + ch;
      if (!dedans(trace(de))) de = ['bas', 'gauche', 'droite', 'haut'].find((cote) => dedans(trace(cote))) || de;
      let [x1, y1, x2, y2] = trace(de);
      const ang = Math.atan2(y2 - y1, x2 - x1);
      const tete = 16 * k, ouv = 0.45;
      const bx = x2 - Math.cos(ang) * tete * 0.8, by = y2 - Math.sin(ang) * tete * 0.8;
      svg.append(el('line', { x1, y1, x2: bx, y2: by, stroke: '#D32F2F', 'stroke-width': 5 * k, 'stroke-linecap': 'round' }));
      svg.append(el('polygon', {
        points: `${x2},${y2} ${x2 - tete * Math.cos(ang - ouv)},${y2 - tete * Math.sin(ang - ouv)} ${x2 - tete * Math.cos(ang + ouv)},${y2 - tete * Math.sin(ang + ouv)}`,
        fill: '#D32F2F',
      }));
      const px = x1 + Math.cos(ang) * -R * 0.6, py = y1 + Math.sin(ang) * -R * 0.6;
      svg.append(el('circle', { cx: px, cy: py, r: R, fill: '#D32F2F', stroke: '#fff', 'stroke-width': 3 * k }));
      const t = el('text', { x: px, y: py + 6 * k, 'text-anchor': 'middle', 'font-size': 17 * k, 'font-weight': 700, fill: '#fff', 'font-family': 'Liberation Sans, Arial, sans-serif' });
      t.textContent = String(c.num || i + 1);
      svg.append(t);
    });
    fig.prepend(svg);
  }
  // Table des matières ENGENDRÉE des titres (h1 et h2 du contenu) : elle ne peut pas diverger du document. Un titre sans id en reçoit un.
  const liste = document.getElementById('tdm-liste');
  if (liste) {
    const slug = (s) => s.normalize('NFD').replace(/[̀-ͯ]/g, '').toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/^-|-$/g, '');
    const vus = new Set();
    let courant = null;
    for (const h of document.querySelectorAll('main h1, main h2')) {
      if (h.closest('.hors-tdm')) continue;
      const estPartie = h.classList.contains('partie');
      if (!h.id) {
        let id = slug(h.textContent).slice(0, 60) || 'titre';
        while (vus.has(id)) id += '-';
        h.id = id;
      }
      vus.add(h.id);
      const li = document.createElement('li');
      const a = document.createElement('a');
      a.href = `#${h.id}`;
      a.innerHTML = `<span class="t"></span><span class="points"></span><span class="tdm-page" data-cible="${h.id}">00</span>`;
      a.querySelector('.t').textContent = h.textContent.replace(/\s+/g, ' ').trim();
      li.append(a);
      if (estPartie) {
        li.className = 'tdm-partie';
        liste.append(li);
        courant = null;
      } else if (h.tagName === 'H1') {
        liste.append(li);
        courant = document.createElement('ol');
        li.append(courant);
      } else if (courant) courant.append(li);
    }
    for (const ol of liste.querySelectorAll('ol')) if (!ol.children.length) ol.remove();
  }
  // Un titre ne reste jamais seul en bas de page : il est groupé avec les deux blocs qui le suivent dans un conteneur insécable (Chromium ignore
  // `break-after: avoid` entre un titre et un bloc conteneur). Un bloc `.tache` est d'abord déplié pour que son premier paragraphe rejoigne le titre.
  for (const h of document.querySelectorAll('main h2, main h3')) {
    const suivant = h.nextElementSibling;
    if (suivant && suivant.classList.contains('tache')) suivant.replaceWith(...suivant.childNodes);
    const groupe = document.createElement('div');
    groupe.className = 'groupe-titre';
    h.before(groupe);
    groupe.append(h);
    let pris = 0;
    while (pris < 2 && groupe.nextElementSibling && !/^H[123]$/.test(groupe.nextElementSibling.tagName)) {
      const e = groupe.nextElementSibling;
      if (pris >= 1 && e.matches('figure, table, ol.etapes')) break;
      groupe.append(e);
      pris++;
    }
  }
  // Marqueurs de pagination : un texte minuscule et blanc juste après chaque titre numéroté (jamais dans le titre : il polluerait les signets).
  for (const h of document.querySelectorAll('main h1[id], main h2[id]')) {
    const s = document.createElement('div');
    s.className = 'marqueur-page';
    s.textContent = `§P${h.id}§`;
    h.after(s);
  }
  return erreurs;
}

async function rendre(navigateur, numeros, masquer = false) {
  const page = await navigateur.newPage();
  await page.goto(pathToFileURL(page_assemblee).href, { waitUntil: 'load' });
  if (abrege) await page.addStyleTag({ content: FEUILLE_ABREGEE });
  // La page de garde (éditeur, maîtrise d'œuvre, version) est insérée dans la page chargée, jamais dans le fichier assemblé écrit sur le disque.
  await page.evaluate((g) => document.querySelector('.couverture .meta')?.insertAdjacentHTML('beforebegin', g), htmlGarde(couverture));
  const erreurs = await page.evaluate(preparer, { reperes, references });
  if (erreurs.length) {
    console.error(erreurs.join('\n'));
    process.exit(1);
  }
  // GARDE-FOU DE LARGEUR : un élément plus large que la page fait réduire TOUT le document (« ajuster à la page » de Chromium : texte à 2/3 de sa taille, page de garde comprise).
  // On le nomme à la console (une fois, au premier rendu) ; la feuille commune borne tableaux, images, blocs de code.
  if (!numeros) {
    await page.setViewportSize({ width: 794, height: 1123 });
    await page.emulateMedia({ media: 'print' });
    const largeur = await page.evaluate(() => {
      const maxi = document.querySelector('main')?.getBoundingClientRect().width ?? document.documentElement.clientWidth;
      const gauche = document.querySelector('main')?.getBoundingClientRect().left ?? 0;
      return [...document.querySelectorAll('main *:not(svg *)')].map((e) => ({ e, r: e.getBoundingClientRect() })).filter(({ r }) => r.width > 0 && r.right > gauche + maxi + 2).slice(0, 8)
        .map(({ e, r }) => e.tagName.toLowerCase() + (e.id ? '#' + e.id : '') + (e.className && typeof e.className === 'string' ? '.' + e.className.split(' ')[0] : '') + ' dépasse de ' + Math.round(r.right - gauche - maxi) + ' px');
    });
    if (largeur.length) console.warn('ATTENTION largeur : ' + largeur.join(' ; '));
    // GARDE-FOU DES LÉGENDES (Direction, 25/11/2026) : une légende de figure s'étend sur la largeur de son image, sur une à deux lignes ; jamais resserrée sur son mot le
    // plus long (« un mot par ligne »). Chaque légende est mesurée au premier rendu ; les écarts sont nommés à la console.
    const legendes = await page.evaluate(() => {
      const res = { n: 0, plusDeDeux: 0, ecarts: [], longues: [] };
      for (const cap of document.querySelectorAll('main figure > figcaption')) {
        const fig = cap.parentElement;
        const rc = cap.getBoundingClientRect();
        if (rc.width === 0 || rc.height === 0) continue;
        res.n++;
        const visuel = fig.querySelector(':scope > svg, :scope > img');
        const ref = Math.min((visuel || fig).getBoundingClientRect().width || rc.width, fig.getBoundingClientRect().width);
        const lh = parseFloat(getComputedStyle(cap).lineHeight) || parseFloat(getComputedStyle(cap).fontSize) * 1.4;
        const lignes = Math.max(1, Math.round(rc.height / lh));
        const mots = (getComputedStyle(cap, '::before').content.replace(/^none$|^"|"$/g, '') + ' ' + cap.textContent).trim().split(/\s+/).length;
        if (lignes > 2) { res.plusDeDeux++; if (res.longues.length < 12) res.longues.push(`« ${cap.textContent.trim().slice(0, 60)} » (${lignes} lignes)`); }
        const etroite = rc.width < 0.9 * ref - 1;
        const motParLigne = lignes >= 3 && mots / lignes < 3;
        if ((etroite || motParLigne) && res.ecarts.length < 8) {
          res.ecarts.push(`« ${cap.textContent.trim().slice(0, 50)} » : ${Math.round(rc.width)} px pour une image de ${Math.round(ref)} px, ${lignes} ligne(s)`);
        }
      }
      return res;
    });
    console.log(`Légendes de figure : ${legendes.n} mesurée(s), ${legendes.plusDeDeux} sur plus de deux lignes.`);
    if (legendes.longues.length) console.warn("ATTENTION légendes de plus de deux lignes : " + legendes.longues.join(" ; "));
    if (legendes.ecarts.length) console.warn('ATTENTION légendes : ' + legendes.ecarts.join(' ; '));
  }
  if (numeros) {
    await page.evaluate((num) => {
      for (const s of document.querySelectorAll('.tdm-page')) s.textContent = num[s.dataset.cible] ?? '';
    }, numeros);
  }
  // Rendu final : marqueurs masqués (même place, donc même pagination, mais plus aucun texte parasite dans le PDF).
  if (masquer) await page.addStyleTag({ content: '.marqueur-page{visibility:hidden}' });
  await page.evaluate(() => document.fonts.ready);
  await page.waitForTimeout(300);
  const pdf = await page.pdf({
    format: 'A4',
    printBackground: true,
    preferCSSPageSize: true,
    displayHeaderFooter: true,
    headerTemplate: '<div></div>',
    footerTemplate: piedTemplate,
    outline: true,
    tagged: true,
  });
  await page.close();
  return pdf;
}

function paginer(pdf) {
  try {
    execFileSync('pdftotext', ['-v'], { stdio: 'ignore' });
  } catch (e) {
    // `pdftotext -v` rend le code 99 chez xpdf alors qu'il fonctionne : seul « introuvable » compte.
    if (e.code === 'ENOENT') {
      console.warn('pdftotext absent : la table des matières garde ses liens, sans numéros de page.');
      return null;
    }
  }
  const tmp = mkdtempSync(join(tmpdir(), 'manuel-'));
  try {
    const f = join(tmp, 'm.pdf');
    writeFileSync(f, pdf);
    const texte = execFileSync('pdftotext', ['-enc', 'UTF-8', f, '-'], { maxBuffer: 64 * 1024 * 1024 }).toString('utf8');
    const pages = texte.split('\f');
    const num = {};
    pages.forEach((p, i) => {
      for (const m of p.replace(/\s+/g, '').matchAll(/§P([^§]+)§/g)) num[m[1]] ??= String(i + 1);
    });
    return { num, total: pages.filter((p) => p.trim()).length };
  } finally {
    rmSync(tmp, { recursive: true, force: true });
  }
}

// CHROMIUM_EXE (même convention que tools/manuel/capturer-relais.mjs) : un Chromium désigné quand celui de Playwright manque (ex. ...\ms-playwright\chromium-1155\chrome-win\chrome.exe).
const navigateur = await chromium.launch(process.env.CHROMIUM_EXE ? { executablePath: process.env.CHROMIUM_EXE } : {});
try {
  let pdf = await rendre(navigateur, null);
  const p1 = paginer(pdf);
  if (p1) {
    pdf = await rendre(navigateur, p1.num);
    const p2 = paginer(pdf);
    const derives = Object.keys(p1.num).filter((k) => p2.num[k] !== p1.num[k]);
    // Les numéros ont pu décaler la mise en page (rare) : on retient alors ceux relus au second rendu.
    if (derives.length) console.warn(`Numéros relus au second rendu pour : ${derives.join(', ')}`);
    pdf = await rendre(navigateur, derives.length ? p2.num : p1.num, true);
    console.log(`${Object.keys(p1.num).length} titres paginés.`);
  }
  mkdirSync(dirname(sortie), { recursive: true });
  writeFileSync(sortie, pdf);
  console.log(`PDF écrit : ${sortie} (${(pdf.length / 1024 / 1024).toFixed(1)} Mo)`);
} finally {
  await navigateur.close();
}
