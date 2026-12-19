#!/usr/bin/env node
// Sauvegarde du jeu de démonstration en Excel (Direction, 23/11/2026) : un classeur .xlsx par collection de `Magasin.collectionsDuJeu`,
// plus `00-index.xlsx` et `referentiels.xlsx` (le fichier `referentiels.json` du jeu). Aucune dépendance : le classeur est écrit en OOXML
// minimal (zip écrit à la main avec zlib de Node). L'outil se contrôle lui-même en relisant chaque fichier écrit.
//
// Usage : node tools/baguidi/exporter-jeu-xlsx.mjs [--sortie=<dossier>] [--jeu=<dossier du jeu>]
// Par défaut : sortie C:\Projects\sighcbg-exports-jeu (HORS dépôt : le jeu est fictif mais les classeurs sont volumineux, jamais commités).
import fs from 'node:fs';
import path from 'node:path';
import zlib from 'node:zlib';
import { fileURLToPath } from 'node:url';

const racine = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..', '..');
const arg = (n, d) => (process.argv.find((a) => a.startsWith(`--${n}=`)) || '').slice(n.length + 3) || d;
const dossierJeu = path.resolve(racine, arg('jeu', 'apps/poste/assets/donnees/jeu'));
const sortie = path.resolve(racine, arg('sortie', 'C:\\Projects\\sighcbg-exports-jeu'));
const magasinDart = path.join(racine, 'apps/poste/lib/donnees/magasin.dart');
const MAX_CELLULE = 32000; // Excel : 32 767 caractères par cellule ; au-delà, la valeur déborde sur des colonnes « (suite n) » (rien n'est tronqué).

// ---------- Collections et modules lus dans le source du poste (une source, jamais deux) ----------
const src = fs.readFileSync(magasinDart, 'utf8');
const bloc = (debut) => {
  const i = src.indexOf(debut);
  if (i < 0) throw new Error(`introuvable dans magasin.dart : ${debut}`);
  return src.slice(i, src.indexOf('];', i) > 0 && debut.includes('[') ? src.indexOf('];', i) : src.indexOf('};', i));
};
const collections = [...bloc('static const collectionsDuJeu = [').matchAll(/^\s*'([^']+)',/gm)].map((m) => m[1]);
const modules = Object.fromEntries([...bloc('static const _modules = {').matchAll(/'([^']+)':\s*'([^']+)'/g)].map((m) => [m[1], m[2]]));

// ---------- Zip minimal ----------
const crc32 = zlib.crc32 || ((buf) => { let c, crc = ~0; for (const b of buf) { c = (crc ^ b) & 0xff; for (let k = 0; k < 8; k++) c = c & 1 ? (c >>> 1) ^ 0xedb88320 : c >>> 1; crc = (crc >>> 8) ^ c; } return ~crc >>> 0; });
function zip(entrees) {
  const locaux = [], centraux = []; let pos = 0;
  for (const [nom, texte] of entrees) {
    const n = Buffer.from(nom), brut = Buffer.from(texte, 'utf8'), d = zlib.deflateRawSync(brut), crc = crc32(brut);
    const l = Buffer.alloc(30); l.writeUInt32LE(0x04034b50, 0); l.writeUInt16LE(20, 4); l.writeUInt16LE(0x0800, 6); l.writeUInt16LE(8, 8);
    l.writeUInt16LE(0, 10); l.writeUInt16LE(0x21, 12); l.writeUInt32LE(crc, 14); l.writeUInt32LE(d.length, 18); l.writeUInt32LE(brut.length, 22); l.writeUInt16LE(n.length, 26);
    const c = Buffer.alloc(46); c.writeUInt32LE(0x02014b50, 0); c.writeUInt16LE(20, 4); c.writeUInt16LE(20, 6); c.writeUInt16LE(0x0800, 8); c.writeUInt16LE(8, 10);
    c.writeUInt16LE(0, 12); c.writeUInt16LE(0x21, 14); c.writeUInt32LE(crc, 16); c.writeUInt32LE(d.length, 20); c.writeUInt32LE(brut.length, 24); c.writeUInt16LE(n.length, 28); c.writeUInt32LE(pos, 42);
    locaux.push(l, n, d); centraux.push(c, n); pos += 30 + n.length + d.length;
  }
  const cd = Buffer.concat(centraux), fin = Buffer.alloc(22);
  fin.writeUInt32LE(0x06054b50, 0); fin.writeUInt16LE(entrees.length, 8); fin.writeUInt16LE(entrees.length, 10); fin.writeUInt32LE(cd.length, 12); fin.writeUInt32LE(pos, 16);
  return Buffer.concat([...locaux, cd, fin]);
}
function dezip(buf) {
  let e = buf.length - 22; while (e >= 0 && buf.readUInt32LE(e) !== 0x06054b50) e--;
  if (e < 0) throw new Error('zip illisible');
  const n = buf.readUInt16LE(e + 10); let p = buf.readUInt32LE(e + 16); const out = {};
  for (let i = 0; i < n; i++) {
    const tc = buf.readUInt32LE(p + 20), ln = buf.readUInt16LE(p + 28), ex = buf.readUInt16LE(p + 30), co = buf.readUInt16LE(p + 32), lo = buf.readUInt32LE(p + 42);
    const nom = buf.toString('utf8', p + 46, p + 46 + ln), dl = buf.readUInt16LE(lo + 26), el = buf.readUInt16LE(lo + 28), deb = lo + 30 + dl + el;
    out[nom] = zlib.inflateRawSync(buf.subarray(deb, deb + tc)).toString('utf8'); p += 46 + ln + ex + co;
  }
  return out;
}

// ---------- Classeur ----------
const nettoyer = (s) => s.replace(/[\u0000-\u0008\u000b\u000c\u000e-\u001f\ufffe\uffff]/g, '').replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;');
const colonne = (i) => { let s = ''; for (i++; i > 0; i = Math.floor((i - 1) / 26)) s = String.fromCharCode(65 + ((i - 1) % 26)) + s; return s; };
const cellule = (r, c, v) => {
  const ref = `${colonne(c)}${r}`;
  if (v === null || v === undefined || v === '') return '';
  if (typeof v === 'number' && Number.isFinite(v)) return `<c r="${ref}"><v>${v}</v></c>`;
  if (typeof v === 'boolean') return `<c r="${ref}" t="b"><v>${v ? 1 : 0}</v></c>`;
  return `<c r="${ref}" t="inlineStr"><is><t xml:space="preserve">${nettoyer(String(v))}</t></is></c>`;
};
const feuille = (lignes, largeurs) => `<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><sheetViews><sheetView workbookViewId="0"><pane ySplit="1" topLeftCell="A2" activePane="bottomLeft" state="frozen"/></sheetView></sheetViews>${largeurs ? `<cols>${largeurs.map((w, i) => `<col min="${i + 1}" max="${i + 1}" width="${w}" customWidth="1"/>`).join('')}</cols>` : ''}<sheetData>${lignes.map((l, i) => `<row r="${i + 1}">${l.map((v, c) => cellule(i + 1, c, v)).join('')}</row>`).join('')}</sheetData></worksheet>`;
function classeur(feuilles) { // feuilles : [{nom, lignes, largeurs}]
  const ct = `<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>${feuilles.map((_, i) => `<Override PartName="/xl/worksheets/sheet${i + 1}.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>`).join('')}</Types>`;
  const rels = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/></Relationships>';
  const wb = `<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><sheets>${feuilles.map((f, i) => `<sheet name="${nettoyer(f.nom).slice(0, 31)}" sheetId="${i + 1}" r:id="rId${i + 1}"/>`).join('')}</sheets></workbook>`;
  const wbr = `<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">${feuilles.map((_, i) => `<Relationship Id="rId${i + 1}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet${i + 1}.xml"/>`).join('')}</Relationships>`;
  return zip([['[Content_Types].xml', ct], ['_rels/.rels', rels], ['xl/workbook.xml', wb], ['xl/_rels/workbook.xml.rels', wbr], ...feuilles.map((f, i) => [`xl/worksheets/sheet${i + 1}.xml`, feuille(f.lignes, f.largeurs)])]);
}

// Une valeur imbriquée devient un JSON lisible ; une valeur trop longue déborde sur des colonnes « (suite n) ».
const texte = (v) => (v !== null && typeof v === 'object' ? JSON.stringify(v) : v);
// Aucun secret dans un classeur : un champ qui porte une empreinte ou un haché de mot de passe n'est jamais exporté (le jeu n'en contient aucun ; la garde le prouve et le dit).
const SECRET = /^(hash|hache|empreinte|sel|salt|secret|motDePasseHache|motDePasseHash|cleSecrete|codeSecours)$/i;
let secretsExclus = 0;
function donnees(fiches) {
  const champs = []; const vus = new Set();
  for (const f of fiches) for (const k of Object.keys(f)) if (!vus.has(k)) { vus.add(k); if (SECRET.test(k)) secretsExclus++; else champs.push(k); }
  const suites = Object.fromEntries(champs.map((k) => [k, 0]));
  const cellules = fiches.map((f) => Object.fromEntries(champs.map((k) => {
    const v = texte(f[k]);
    if (typeof v === 'string' && v.length > MAX_CELLULE) { const morceaux = v.match(new RegExp(`[\\s\\S]{1,${MAX_CELLULE}}`, 'g')); suites[k] = Math.max(suites[k], morceaux.length - 1); return [k, morceaux]; }
    return [k, [v]];
  })));
  const entetes = champs.flatMap((k) => [k, ...Array.from({ length: suites[k] }, (_, i) => `${k} (suite ${i + 2})`)]);
  const lignes = cellules.map((c) => champs.flatMap((k) => [...c[k], ...Array(suites[k] + 1 - c[k].length).fill('')]));
  return { entetes, lignes: [entetes, ...lignes], nbColonnes: entetes.length };
}
const sansSuite = (e) => e.filter((x) => !/ \(suite \d+\)$/.test(x));

// ---------- Export ----------
const date = new Date().toISOString();
fs.mkdirSync(sortie, { recursive: true });
const lisezMoi = (lignes) => ({ nom: 'Lisez-moi', lignes: [['Rubrique', 'Valeur'], ...lignes], largeurs: [28, 90] });
const index = [], erreurs = []; let totalFiches = 0, fichiers = 0;
const verifier = (fichier, attenduLignes, nom) => {
  const z = dezip(fs.readFileSync(fichier));
  const nbLignes = (z['xl/worksheets/sheet1.xml'].match(/<row /g) || []).length - 1;
  if (nbLignes !== attenduLignes) erreurs.push(`${nom} : ${nbLignes} ligne(s) lue(s), ${attenduLignes} fiche(s) attendue(s)`);
};
for (const nom of collections) {
  const chemin = path.join(dossierJeu, `${nom}.json`);
  if (!fs.existsSync(chemin)) { erreurs.push(`${nom} : fichier de jeu absent`); continue; }
  const fiches = JSON.parse(fs.readFileSync(chemin, 'utf8'));
  const d = donnees(fiches);
  const fichier = `${nom}.xlsx`;
  fs.writeFileSync(path.join(sortie, fichier), classeur([
    { nom: 'Données', lignes: d.entetes.length ? d.lignes : [['(collection vide)']], largeurs: d.entetes.map((e) => Math.min(40, Math.max(10, e.length + 4))) },
    lisezMoi([['Collection', nom], ['Module', modules[nom] || ''], ['Nombre de fiches', fiches.length], ['Date de l’export', date], ['Origine', 'apps/poste/assets/donnees/jeu/' + nom + '.json (jeu de démonstration FICTIF)'], ['Valeurs imbriquées', 'Sérialisées en JSON lisible dans la cellule']]),
  ]));
  verifier(path.join(sortie, fichier), d.entetes.length ? fiches.length : 0, nom);
  index.push([nom, modules[nom] || '', fiches.length, fichier]); totalFiches += fiches.length; fichiers++;
}
// `referentiels.json` : un objet {liste: [fiches]} ; une feuille par liste.
const refs = JSON.parse(fs.readFileSync(path.join(dossierJeu, 'referentiels.json'), 'utf8'));
const cles = Object.keys(refs);
const feuillesRef = cles.map((k) => { const l = Array.isArray(refs[k]) ? refs[k] : [refs[k]]; const d = donnees(l.map((x) => (x !== null && typeof x === 'object' && !Array.isArray(x) ? x : { valeur: x }))); return { nom: k, lignes: d.lignes, largeurs: d.entetes.map((e) => Math.min(40, Math.max(10, e.length + 4))), n: l.length }; });
fs.writeFileSync(path.join(sortie, 'referentiels.xlsx'), classeur([...feuillesRef, lisezMoi([['Fichier du jeu', 'referentiels.json'], ['Listes', cles.map((k, i) => `${k} (${feuillesRef[i].n})`).join(' ; ')], ['Date de l’export', date]])]));
const z = dezip(fs.readFileSync(path.join(sortie, 'referentiels.xlsx')));
feuillesRef.forEach((f, i) => { const n = (z[`xl/worksheets/sheet${i + 1}.xml`].match(/<row /g) || []).length - 1; if (n !== f.n) erreurs.push(`referentiels/${f.nom} : ${n} ligne(s), ${f.n} attendue(s)`); });
index.push(['(referentiels.json : ' + cles.join(', ') + ')', 'CFG', feuillesRef.reduce((s, f) => s + f.n, 0), 'referentiels.xlsx']);
fs.writeFileSync(path.join(sortie, '00-index.xlsx'), classeur([
  { nom: 'Index', lignes: [['Collection', 'Module', 'Nombre de fiches', 'Fichier'], ...index], largeurs: [34, 10, 18, 40] },
  lisezMoi([['Collections', collections.length], ['Fiches (hors referentiels.json)', totalFiches], ['Date de l’export', date], ['Jeu', 'FICTIF (numéros non composables) : sauvegarde avant purge du jeu de démonstration']]),
]));

// ---------- Contrôle et récapitulatif ----------
const xlsx = fs.readdirSync(sortie).filter((f) => f.endsWith('.xlsx') && f !== '00-index.xlsx' && f !== 'referentiels.xlsx');
if (xlsx.length !== collections.length) erreurs.push(`fichiers : ${xlsx.length} classeur(s) pour ${collections.length} collection(s)`);
const jsonJeu = fs.readdirSync(dossierJeu).filter((f) => f.endsWith('.json') && f !== 'referentiels.json').map((f) => f.slice(0, -5));
const horsListe = jsonJeu.filter((n) => !collections.includes(n));
if (horsListe.length) erreurs.push(`fichiers de jeu absents de collectionsDuJeu : ${horsListe.join(', ')}`);
console.log(`Export du jeu en Excel -> ${sortie}`);
console.log(`  collections            : ${collections.length}`);
console.log(`  classeurs par collection: ${xlsx.length}  (+ 00-index.xlsx + referentiels.xlsx)`);
console.log(`  fiches exportées       : ${totalFiches}`);
console.log(`  listes de référentiels : ${cles.length} (${feuillesRef.reduce((s, f) => s + f.n, 0)} lignes)`);
console.log(`  collections vides      : ${index.filter((l) => l[2] === 0 && l[3] !== 'referentiels.xlsx').length}`);
console.log(`  champs de secret exclus: ${secretsExclus} (comptes : jamais de mot de passe haché)`);
console.log(`  taille totale          : ${(fs.readdirSync(sortie).reduce((s, f) => s + fs.statSync(path.join(sortie, f)).size, 0) / 1048576).toFixed(1)} Mo`);
if (erreurs.length) { console.error('ECHEC du contrôle :\n  ' + erreurs.join('\n  ')); process.exit(1); }
console.log('Contrôle : OK (nombre de fichiers = nombre de collections ; lignes relues = fiches du jeu).');
