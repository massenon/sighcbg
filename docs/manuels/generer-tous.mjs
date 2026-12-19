#!/usr/bin/env node
// GÉNÈRE LES 17 MANUELS d’un coup : administrateur, utilisateur complet, 14 profils et guide général simplifié, tous À PLAT dans docs/manuels/.
//
//   node docs/manuels/generer-tous.mjs             page de garde réelle (fichier hors dépôt) ou neutre faute de fichier -> docs/manuels/
//   node docs/manuels/generer-tous.mjs --neutre    force la page de garde neutre
//   node docs/manuels/generer-tous.mjs --controle   ne génère rien : ne fait que le contrôle final des PDF déjà présents
//   node docs/manuels/generer-tous.mjs --livraison écrit dans livraison/manuels/ (dossier ignoré par git) au lieu de docs/manuels/
// Les PDF des profils et le guide sont aussi gardés dans docs/manuels/profils/ (même fichier, copié à plat par generer-profils.mjs : une seule génération).
// Le catalogue des écrans (docs/manuels/src/utilisateur/catalogue.html) n'est PAS régénéré ici : voir generer-catalogue.mjs (il dépend des captures).
// En fin de course, CONTRÔLE FINAL des 17 PDF à plat : présents, nombre de pages, aucune page blanche, aucune image manquante dans les sources, guide général de 100 pages au plus ;
// aucun texte interdit dans le texte extrait (tools/manuel/controle-textes-interdits.mjs : « NS 131 », « (NS », « RG- », « SAGE », « décision de la Direction du », textes retirés des écrans) ;
// le tableau des pages est écrit dans docs/manuels/pages.json (hors livraison). Le code de sortie est 1 au moindre manquement.
import { spawnSync, execFileSync } from 'node:child_process';
import { mkdirSync, existsSync, readFileSync, writeFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { controler as textesInterdits } from '../../tools/manuel/controle-textes-interdits.mjs';

const ici = dirname(fileURLToPath(import.meta.url));
const racine = resolve(ici, '..', '..');
const livraison = process.argv.includes('--livraison');
const sortie = livraison ? join(racine, 'livraison', 'manuels') : ici;
mkdirSync(sortie, { recursive: true });
const flag = [...(livraison ? ['--livraison'] : []), ...(process.argv.includes('--neutre') ? ['--neutre'] : [])];
const etapes = [
  ['administrateur', [join(ici, 'generer.mjs'), ...flag, join(ici, 'src', 'admin'), join(sortie, 'Manuel-administrateur-SIGH-CBG.pdf')]],
  ['utilisateur', [join(ici, 'generer.mjs'), ...flag, join(ici, 'src', 'utilisateur'), join(sortie, 'Manuel-utilisateur-SIGH-CBG.pdf')]],
  ['profils et guide général', [join(ici, 'generer-profils.mjs'), ...flag]],
  ['importation et exportation', [join(ici, 'generer-importexport.mjs'), ...flag]],
];
let echec = false;
for (const [nom, args] of process.argv.includes('--controle') ? [] : etapes) {
  console.log(`\n=== ${nom} (${livraison ? 'livraison' : 'docs/manuels'})`);
  const r = spawnSync(process.execPath, args, { stdio: 'inherit', cwd: racine });
  if (r.status !== 0) {
    console.error(`ÉCHEC : ${nom} (code ${r.status})`);
    echec = true;
  }
}

const profilsConfig = JSON.parse(readFileSync(join(ici, 'profils.json'), 'utf8')).profils;
const attendus = [
  ['administrateur', 'Manuel-administrateur-SIGH-CBG.pdf', join(ici, 'src', 'admin'), 0],
  ['utilisateur', 'Manuel-utilisateur-SIGH-CBG.pdf', join(ici, 'src', 'utilisateur'), 0],
  ['import-export', 'Manuel-Import-Export-SIGH-CBG.pdf', null, 0],
  ...profilsConfig.map((p) => [p.id, p.fichier, null, p.maxPages || 0]),
];

function pagesBlanches(pdf) {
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

function imagesManquantes(dossier) {
  const f = join(dossier, 'manuel.html');
  if (!existsSync(f)) return [];
  const html = readFileSync(f, 'utf8');
  const noms = new Set();
  for (const m of html.matchAll(/data-capture="([^"]+)"/g)) noms.add(`${m[1]}.png`);
  for (const m of html.matchAll(/<img[^>]+src="([^"#?]+)"/g)) if (!/^(https?:|data:)/.test(m[1])) noms.add(m[1]);
  return [...noms].filter((n) => !existsSync(join(dossier, n)));
}

const resume = {};
let ok = !echec;
console.log(`\n=== CONTRÔLE FINAL (à plat dans ${livraison ? 'livraison/manuels' : 'docs/manuels'})`);
for (const [, fichier, src, max] of attendus) {
  const pdf = join(sortie, fichier);
  if (!existsSync(pdf)) {
    console.error(`  ABSENT : ${fichier}`);
    ok = false;
    continue;
  }
  const { n, blanches } = pagesBlanches(pdf);
  const manquantes = src ? imagesManquantes(src) : [];
  resume[fichier] = n;
  const pb = [];
  if (blanches.length) pb.push(`pages blanches ${blanches.join(',')}`);
  if (manquantes.length) pb.push(`images manquantes ${manquantes.slice(0, 5).join(',')}`);
  if (max && n > max) pb.push(`plafond ${max} dépassé`);
  const interdits = textesInterdits(pdf);
  if (interdits.length) pb.push(`textes interdits ${interdits.map((x) => `« ${x.libelle} » ×${x.n}`).join(', ')}`);
  console.log(`  ${pb.length ? 'ÉCHEC' : 'ok   '} ${fichier} : ${n} pages${max ? ` (plafond ${max})` : ''}${pb.length ? ` : ${pb.join(' ; ')}` : ''}`);
  if (pb.length) ok = false;
}
if (!livraison && ok) writeFileSync(join(ici, 'pages.json'), `${JSON.stringify(resume, null, 1)}\n`);
process.exit(ok ? 0 : 1);
