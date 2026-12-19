#!/usr/bin/env node
// LIVRABLES AVEC LES COORDONNÉES RÉELLES DE L'ÉDITEUR ET DE LA MAÎTRISE D'ŒUVRE (décision de la Direction du 25/11/2026 : dans le poste, le relais, le mobile et
// TOUS les manuels, JAMAIS dans git). Ce script ne porte AUCUNE valeur : il lit le fichier PRIVÉ de la machine de construction (SIGH_COUVERTURE, sinon
// ~/.sigh-cbg/couverture.json ; structure de docs/manuels/couverture.exemple.json), écrit tout HORS de git, puis CONTRÔLE qu'aucune valeur privée n'est dans un
// fichier suivi par git (ou qu'un `git add -A` prendrait) ni dans un message de commit. Aucune valeur n'est jamais affichée : seulement le chemin de la clé.
//
//   node tools/baguidi/construire-livrables-prives.mjs                 tout : manuels, graines du poste, du relais et du mobile, contrôle
//   node tools/baguidi/construire-livrables-prives.mjs --sans-manuels  sans régénérer les 16 manuels (long : Playwright + pdftotext)
//   node tools/baguidi/construire-livrables-prives.mjs --paquet-relais copie aussi apps/web en livraison/relais/web/ avec sa graine (preparer-paquet-relais.mjs)
//   node tools/baguidi/construire-livrables-prives.mjs --controle      ne fait que le contrôle de fuite
//
// Ce qui est écrit (tout est ignoré par git, vérifié avant d'écrire) :
//   livraison/manuels/            les 16 manuels à couverture réelle (node docs/manuels/generer-tous.mjs --livraison)
//   apps/poste/installer/donnees-editeur.json   graine de l'installateur du poste (même format que build_windows.bat, qui la réécrit à la construction)
//   livraison/relais/editeur.json graine du relais (à poser dans storage/app/ du relais téléversé ; --paquet-relais le fait dans le paquet)
//   livraison/mobile/editeur-define.json        graine du mobile : `flutter build apk --dart-define-from-file=<ce fichier>` (constantes SIGH_EDITEUR et, avec la clé relais, SIGH_RELAIS)
//   livraison/relais/.env.modele  (clé `relais` du fichier privé) modèle de .env du relais avec APP_URL = adresse du relais, secrets vides
// La clé `relais` (adresse https complète du relais de la clinique) va aussi dans la graine du poste : défaut du champ relais de « Activer la mère ».
// Code de sortie : 0 si tout est fait et le contrôle propre ; 1 au moindre manquement ; 2 sans fichier privé.
import { mkdirSync, writeFileSync } from 'node:fs';
import { join, relative, dirname } from 'node:path';
import { spawnSync } from 'node:child_process';
import { racineDepot, cheminPrive, lireFichierPrive, graineDe, controleFuite, estIgnore, relaisDe } from './graine-editeur.mjs';
import { ecrireGraineRelais, copierPaquet, dossierPaquet, ecrireEnvModele } from './preparer-paquet-relais.mjs';

const arg = (a) => process.argv.includes(a);
let echec = false;
const ok = (m) => console.log(`  OK : ${m}`);
const ko = (m) => { console.error(`  ÉCHEC : ${m}`); echec = true; };

let prive;
try {
  prive = lireFichierPrive();
} catch (e) {
  console.error(`ÉCHEC : ${e.message}`);
  process.exit(1);
}
if (!prive) {
  console.error(`ÉCHEC : fichier privé absent (${cheminPrive()}). Le poser (structure de docs/manuels/couverture.exemple.json) ou définir SIGH_COUVERTURE.`);
  process.exit(2);
}
console.log(`Fichier privé : ${prive.chemin} (valeurs non affichées)`);
const graine = graineDe(prive.donnees);
// L'ADRESSE DU RELAIS de la clinique (clé `relais`, Direction 25/11/2026) : préremplie dans le poste (assistant « Activer la mère »), le paquet du relais (.env.modele)
// et le mobile (relais par défaut de l'appairage). Absente : ignorée, avec un message. Invalide : échec nommé (sans la valeur).
let relais = null;
try {
  relais = relaisDe(prive.donnees);
} catch (e) {
  console.error(`ÉCHEC : ${e.message}`);
  process.exit(1);
}
console.log(relais ? 'Adresse du relais : présente (clé « relais », valeur non affichée)' : 'Adresse du relais : clé « relais » absente du fichier privé, ignorée (rien n’est prérempli ; l’adresse se saisit à l’activation de la mère)');

/** Écrit `contenu` à `rel` (relatif au dépôt) seulement si git ignore ce chemin. */
function ecrireHorsGit(rel, contenu) {
  if (!estIgnore(rel)) {
    ko(`${rel} ne serait pas ignoré par git : rien n'est écrit (compléter .gitignore)`);
    return false;
  }
  const abs = join(racineDepot, rel);
  mkdirSync(dirname(abs), { recursive: true });
  writeFileSync(abs, contenu);
  return true;
}

if (!arg('--controle')) {
  if (!Object.keys(graine).length && !relais) ko('le fichier privé ne porte aucune des clés editeur, editeurAdditionnel, maitriseOeuvre, relais');

  // 1. Les manuels : TOUS (administrateur, utilisateur, 13 profils dont Responsables Radiologie et Assurance, guide général), couverture réelle, livraison/manuels/.
  if (!arg('--sans-manuels')) {
    console.log('\n[1/4] Manuels à couverture réelle -> livraison/manuels/');
    if (!estIgnore('livraison/manuels/x.pdf')) ko('livraison/ n’est pas ignoré par git');
    else {
      const r = spawnSync(process.execPath, [join(racineDepot, 'docs', 'manuels', 'generer-tous.mjs'), '--livraison'], { stdio: 'inherit', cwd: racineDepot, env: { ...process.env, SIGH_COUVERTURE: prive.chemin } });
      if (r.status === 0) ok('16 manuels générés et contrôlés dans livraison/manuels/');
      else ko(`génération des manuels (code ${r.status})`);
    }
  } else console.log('\n[1/4] Manuels : non régénérés (--sans-manuels)');

  // 2. La graine du poste (format de build_windows.bat : les trois clés du fichier privé, JSON UTF-8 sans BOM).
  console.log('\n[2/4] Graine du poste -> apps/poste/installer/donnees-editeur.json');
  // Clé `relais` en plus : le poste la propose comme adresse PAR DÉFAUT du relais dans « Activer la mère » (jamais si une adresse est déjà réglée).
  const grainePoste = relais ? { ...graine, relais } : graine;
  if (ecrireHorsGit('apps/poste/installer/donnees-editeur.json', JSON.stringify(grainePoste, null, 2))) ok(`graine du poste écrite${relais ? ' (avec l’adresse du relais)' : ''} (build_windows.bat la réécrit à la construction de l’installateur)`);

  // 3. La graine du relais.
  console.log('\n[3/4] Graine du relais -> livraison/relais/editeur.json');
  if (ecrireHorsGit('livraison/relais/editeur.json', `${JSON.stringify(graine, null, 2)}\n`)) ok('graine du relais écrite (à déposer dans storage/app/editeur.json du relais)');
  if (arg('--paquet-relais')) {
    const vendor = copierPaquet();
    if (!vendor) console.warn('  ATTENTION : paquet du relais sans vendor/ (composer install --no-dev --optimize-autoloader dans apps/web)');
    if (ecrireGraineRelais(dossierPaquet, prive) === 'ecrite') ok(`paquet du relais prêt : ${relative(racineDepot, dossierPaquet)} (graine dans storage/app/editeur.json)`);
    else ko('graine du paquet du relais non écrite');
  }
  // Le modèle de .env du relais : APP_URL = adresse du relais, secrets vides (à côté de la graine, et à la racine du paquet s'il est construit).
  if (relais) {
    if (!estIgnore('livraison/relais/.env.modele')) ko('livraison/relais/.env.modele ne serait pas ignoré par git : rien n’est écrit');
    else {
      ecrireEnvModele(join(racineDepot, 'livraison', 'relais'), prive);
      if (arg('--paquet-relais')) ecrireEnvModele(dossierPaquet, prive);
      ok(`modèle .env du relais écrit : livraison/relais/.env.modele${arg('--paquet-relais') ? ' (et à la racine du paquet)' : ''} (APP_URL renseignée, secrets à saisir sur le serveur)`);
    }
  } else console.log('  ATTENTION : pas de clé « relais » : aucun .env.modele (APP_URL se saisit sur le serveur)');

  // 4. La graine du mobile : une constante de compilation (dart-define), jamais un fichier du dépôt.
  console.log('\n[4/4] Graine du mobile -> livraison/mobile/editeur-define.json');
  // SIGH_RELAIS en plus : le relais par défaut du téléphone (champ « Adresse du relais » laissé vide à l'appairage = le relais de la clinique).
  const defines = { SIGH_EDITEUR: JSON.stringify(graine), ...(relais ? { SIGH_RELAIS: relais } : {}) };
  if (ecrireHorsGit('livraison/mobile/editeur-define.json', `${JSON.stringify(defines, null, 2)}\n`)) {
    ok(`graine du mobile écrite${relais ? ' (avec le relais par défaut)' : ''}. Construire l’APK depuis apps/mobile avec : flutter build apk --release --dart-define-from-file=../../livraison/mobile/editeur-define.json${relais ? '' : ' --dart-define=SIGH_RELAIS=<adresse du relais>'} --dart-define=SIGH_VERSION=<version>`);
  }
}

// 5. CONTRÔLE DE FUITE : aucune valeur du fichier privé dans un fichier suivi par git (ni dans un message de commit).
console.log('\nContrôle : aucune valeur du fichier privé dans git (fichiers suivis, non suivis non ignorés, messages de commit)…');
const t = controleFuite(prive.donnees);
if (t.nonControles) console.warn(`  ATTENTION : ${t.nonControles} PDF suivi(s) non contrôlé(s) (pdftotext absent du PATH)`);
if (t.length) {
  for (const x of t) console.error(`  FUITE : ${x.ou} porte la valeur de « ${x.cle} »`);
  ko(`${t.length} valeur(s) privée(s) retrouvée(s) dans git : les retirer AVANT tout commit (les valeurs ne sont pas affichées ici)`);
} else ok('aucune valeur privée dans git');

console.log(echec ? '\nLIVRABLES PRIVÉS : ÉCHEC (voir ci-dessus).' : '\nLIVRABLES PRIVÉS : prêts (hors git).');
process.exit(echec ? 1 : 0);
