#!/usr/bin/env node
// MANUEL UTILISATEUR « IMPORTATION ET EXPORTATION DES DONNÉES » : docs/manuels/Manuel-Import-Export-SIGH-CBG.pdf (avec --livraison : livraison/manuels/).
//
//   node docs/manuels/generer-importexport.mjs [--neutre] [--livraison]
//
// Sources : docs/manuels/src/importexport/ (manuel.html, manuel.css, ch-catalogue-jeux.html et ch-recap-jeux.html ENGENDRÉS par engendrer-catalogue.mjs).
// Les captures sont reprises du manuel utilisateur (src/utilisateur/captures : `ie-*` produites par capture_manuel_test.dart) et du manuel administrateur (src/admin/captures : `cfg-*`).
import { readFileSync, existsSync, mkdirSync, rmSync, cpSync, readdirSync } from 'node:fs';
import { join, dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { spawnSync } from 'node:child_process';

const ici = dirname(fileURLToPath(import.meta.url));
const racine = resolve(ici, '..', '..');
const src = join(ici, 'src', 'importexport');
const tmp = join(ici, 'src', '.importexport-assemblage');
const livraison = process.argv.includes('--livraison');
const sortie = join(livraison ? join(racine, 'livraison', 'manuels') : ici, 'Manuel-Import-Export-SIGH-CBG.pdf');
const flag = process.argv.includes('--neutre') ? ['--neutre'] : [];

rmSync(tmp, { recursive: true, force: true });
mkdirSync(join(tmp, 'captures'), { recursive: true });
for (const f of readdirSync(src)) if (/\.(html|css)$/.test(f)) cpSync(join(src, f), join(tmp, f));
const html = ['manuel.html', 'ch-catalogue-jeux.html', 'ch-recap-jeux.html'].map((f) => readFileSync(join(src, f), 'utf8')).join('\n');
const noms = new Set([...html.matchAll(/data-capture="captures\/([^"]+)"/g)].map((m) => m[1]));
let manquantes = [];
for (const nom of noms) {
  let trouve = false;
  for (const d of [join(src, 'captures'), join(ici, 'src', 'utilisateur', 'captures'), join(ici, 'src', 'admin', 'captures')]) {
    if (existsSync(join(d, `${nom}.png`))) {
      for (const ext of ['png', 'json']) if (existsSync(join(d, `${nom}.${ext}`))) cpSync(join(d, `${nom}.${ext}`), join(tmp, 'captures', `${nom}.${ext}`));
      trouve = true;
      break;
    }
  }
  if (!trouve) manquantes.push(nom);
}
console.log(`Captures reprises : ${noms.size - manquantes.length} / ${noms.size}.`);
if (manquantes.length) {
  console.error(`CAPTURES ABSENTES : ${manquantes.join(', ')}`);
  process.exit(1);
}
mkdirSync(dirname(sortie), { recursive: true });
const r = spawnSync(process.execPath, [join(ici, 'generer.mjs'), ...flag, tmp, sortie], { stdio: 'inherit', cwd: racine });
rmSync(tmp, { recursive: true, force: true });
process.exit(r.status ?? 1);
