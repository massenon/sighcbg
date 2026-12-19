#!/usr/bin/env node
// Récupère le moteur OCR LOCAL du poste (Tesseract, décision de la Direction du 23/11/2026) et prépare le dossier que l'installateur copie sous {app}\ocr\.
//
// Les binaires ne sont JAMAIS dans le dépôt : ce script les télécharge depuis les sources officielles, VÉRIFIE leur empreinte SHA-256 (épinglée ci-dessous) et refuse tout fichier dont
// l'empreinte diffère. Sorties (ignorées par .gitignore) :
//   tools/ocr/.cache/                     téléchargements vérifiés
//   apps/poste/installer/ocr/             tesseract.exe, DLL, tessdata/fra.traineddata, tessdata/eng.traineddata, LICENSE-TESSERACT.txt
//
// Usage :  node tools/ocr/telecharger-tesseract.mjs              télécharge, vérifie, extrait
//          node tools/ocr/telecharger-tesseract.mjs --verifier   vérifie seulement ce qui est déjà là (code 1 sinon), sans réseau
//
// Extraction : l'installateur UB Mannheim est un exécutable NSIS ; il s'ouvre avec 7-Zip (7z.exe dans le PATH, ou « C:\Program Files\7-Zip »). Aucun programme téléchargé n'est exécuté ici.
// Sources et empreintes : docs/modifications/ocr-tesseract-23-11.md.
import { createHash } from 'node:crypto';
import { existsSync, mkdirSync, readFileSync, writeFileSync, readdirSync, copyFileSync, rmSync, statSync } from 'node:fs';
import { spawnSync } from 'node:child_process';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const racine = resolve(dirname(fileURLToPath(import.meta.url)), '..', '..');
const cache = join(racine, 'tools', 'ocr', '.cache');
const sortie = join(racine, 'apps', 'poste', 'installer', 'ocr');

// Moteur : build Windows de la communauté UB Mannheim (licence Apache 2.0), version précise. Données : tessdata_fast, étiquette 4.1.0.
export const SOURCES = [
  {
    nom: 'tesseract-ocr-w64-setup-5.4.0.20240606.exe',
    url: 'https://github.com/UB-Mannheim/tesseract/releases/download/v5.4.0.20240606/tesseract-ocr-w64-setup-5.4.0.20240606.exe',
    sha256: 'c885fff6998e0608ba4bb8ab51436e1c6775c2bafc2559a19b423e18678b60c9',
  },
  {
    nom: 'fra.traineddata',
    url: 'https://raw.githubusercontent.com/tesseract-ocr/tessdata_fast/4.1.0/fra.traineddata',
    sha256: 'ced037562e8c80c13122dece28dd477d399af80911a28791a66a63ac1e3445ca',
  },
  {
    nom: 'eng.traineddata',
    url: 'https://raw.githubusercontent.com/tesseract-ocr/tessdata_fast/4.1.0/eng.traineddata',
    sha256: '7d4322bd2a7749724879683fc3912cb542f19906c83bcc1a52132556427170b2',
  },
];

const sha = (octets) => createHash('sha256').update(octets).digest('hex');

function verifierFichier(chemin, attendu) {
  return existsSync(chemin) && sha(readFileSync(chemin)) === attendu;
}

async function telecharger(src) {
  const chemin = join(cache, src.nom);
  if (verifierFichier(chemin, src.sha256)) return chemin;
  console.log(`Téléchargement : ${src.url}`);
  const r = await fetch(src.url, { redirect: 'follow' });
  if (!r.ok) throw new Error(`ECHEC_TELECHARGEMENT ${src.nom} : HTTP ${r.status}`);
  const octets = Buffer.from(await r.arrayBuffer());
  const vu = sha(octets);
  if (vu !== src.sha256) throw new Error(`EMPREINTE_DIFFERENTE ${src.nom} : attendue ${src.sha256}, lue ${vu}. Fichier refusé, rien n'est écrit.`);
  writeFileSync(chemin, octets);
  return chemin;
}

function trouver7z() {
  const candidats = ['7z', '7z.exe', 'C:\\Program Files\\7-Zip\\7z.exe', 'C:\\Program Files (x86)\\7-Zip\\7z.exe'];
  for (const c of candidats) {
    const r = spawnSync(c, ['i'], { stdio: 'ignore' });
    if (!r.error && r.status === 0) return c;
  }
  return null;
}

/** Le dossier de sortie est-il complet et conforme ? Rend la liste des manques. */
export function manques(dossier = sortie) {
  const m = [];
  if (!existsSync(join(dossier, 'tesseract.exe'))) m.push('tesseract.exe');
  for (const l of ['fra', 'eng']) {
    const src = SOURCES.find((s) => s.nom === `${l}.traineddata`);
    if (!verifierFichier(join(dossier, 'tessdata', `${l}.traineddata`), src.sha256)) m.push(`tessdata/${l}.traineddata`);
  }
  return m;
}

async function main() {
  if (process.argv.includes('--verifier')) {
    const m = manques();
    if (m.length) {
      console.error(`OCR : incomplet (${m.join(', ')}). Lancez : node tools/ocr/telecharger-tesseract.mjs`);
      process.exit(1);
    }
    console.log('OCR : moteur et données de langue présents, empreintes des données conformes.');
    return;
  }
  mkdirSync(cache, { recursive: true });
  const chemins = [];
  for (const s of SOURCES) chemins.push(await telecharger(s));
  const [cSetup, cFra, cEng] = chemins;

  const z = trouver7z();
  if (!z) throw new Error('SEPT_ZIP_ABSENT : 7-Zip est nécessaire pour ouvrir l’installateur de Tesseract (https://www.7-zip.org). Installez-le puis relancez.');
  const tmp = join(cache, 'extraction');
  rmSync(tmp, { recursive: true, force: true });
  mkdirSync(tmp, { recursive: true });
  const x = spawnSync(z, ['x', '-y', `-o${tmp}`, cSetup], { stdio: 'inherit' });
  if (x.status !== 0) throw new Error('EXTRACTION_ECHOUEE : 7-Zip n’a pas pu ouvrir l’installateur de Tesseract.');
  if (!existsSync(join(tmp, 'tesseract.exe'))) throw new Error('EXTRACTION_INCOMPLETE : tesseract.exe est introuvable dans l’installateur.');

  rmSync(sortie, { recursive: true, force: true });
  mkdirSync(join(sortie, 'tessdata'), { recursive: true });
  for (const f of readdirSync(tmp)) {
    const p = join(tmp, f);
    if (statSync(p).isFile() && /^(tesseract\.exe|.*\.dll)$/i.test(f)) copyFileSync(p, join(sortie, f));
  }
  copyFileSync(cFra, join(sortie, 'tessdata', 'fra.traineddata'));
  copyFileSync(cEng, join(sortie, 'tessdata', 'eng.traineddata'));
  writeFileSync(
    join(sortie, 'LICENSE-TESSERACT.txt'),
    'Tesseract OCR est distribué sous licence Apache 2.0 (https://github.com/tesseract-ocr/tesseract/blob/main/LICENSE).\n' +
      'Binaire Windows : UB Mannheim, version 5.4.0.20240606. Données de langue : tessdata_fast 4.1.0 (licence Apache 2.0).\n'
  );
  const m = manques();
  if (m.length) throw new Error(`SORTIE_INCOMPLETE : ${m.join(', ')}`);
  console.log(`OCR : ${sortie} prêt (moteur + fra + eng).`);
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  main().catch((e) => {
    console.error(String(e.message ?? e));
    process.exit(1);
  });
}
