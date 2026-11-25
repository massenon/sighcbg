#!/usr/bin/env node
// PAQUET DE DÉPLOIEMENT DU RELAIS (cPanel, docs/guides/DEPLOIEMENT-CPANEL.md) : copie de apps/web dans livraison/relais/web/ (dossier IGNORÉ par git), prête à
// téléverser, avec la GRAINE des coordonnées de l'éditeur et de la maîtrise d'œuvre dans storage/app/editeur.json (lue par App\Relais\GraineEditeur, affichée au
// pied du panneau). La graine vient du fichier PRIVÉ de la machine de construction (SIGH_COUVERTURE, sinon ~/.sigh-cbg/couverture.json) : elle n'entre
// JAMAIS dans git (décision de la Direction du 25/11/2026). Aucune valeur n'est affichée.
//
//   node tools/baguidi/preparer-paquet-relais.mjs              copie + graine (sans fichier privé : paquet SANS graine, le panneau n'affiche rien)
//   node tools/baguidi/preparer-paquet-relais.mjs --graine-seule   n'écrit que la graine dans un paquet déjà copié
//   node tools/baguidi/preparer-paquet-relais.mjs --zip        produit aussi livraison/relais/relais-web.zip (tar de Windows 10+ ou zip)
//
// Avant : `cd apps/web && composer install --no-dev --optimize-autoloader` (le vendor/ copié est celui de l'arbre de travail ; sans vendor/, le script le dit).
// Ce qui n'est PAS copié : .env et .env.* (sauf les modèles), tests/, node_modules/, .phpunit.cache/, bases *.sqlite, journaux, caches et sessions de storage/.
import { cpSync, existsSync, mkdirSync, rmSync, writeFileSync, readdirSync } from 'node:fs';
import { join, relative, sep, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { spawnSync } from 'node:child_process';
import { racineDepot, lireFichierPrive, graineDe, estIgnore } from './graine-editeur.mjs';

const source = join(racineDepot, 'apps', 'web');
export const dossierPaquet = join(racineDepot, 'livraison', 'relais', 'web');

// Exclusions : par NOM de fichier (partout), par CHEMIN depuis apps/web (à la racine du paquet seulement : un dossier « tests » d'un paquet de vendor/ reste).
const PAR_NOM = [/^\.env(\..*)?$/, /\.sqlite3?$/, /\.db$/, /\.log$/, /^\.phpunit\.result\.cache$/];
const PAR_CHEMIN = [
  /^tests$/, /^node_modules$/, /^\.phpunit\.cache$/, /^storage\/logs\/.+/, /^storage\/framework\/(cache|sessions|views|testing)\/.+/,
  /^storage\/app\/(?!\.gitignore$|private$|public$).+/, /^bootstrap\/cache\/.+\.php$/, /^public\/hot$/, /^public\/storage$/,
];
const MODELES = /^\.env\.(example|exemple)$/;

function exclu(rel) {
  const r = rel.split(sep).join('/');
  const base = r.split('/').pop();
  if (MODELES.test(r)) return false;
  return PAR_NOM.some((re) => re.test(base)) || PAR_CHEMIN.some((re) => re.test(r));
}

/** Écrit la graine dans `<paquet>/storage/app/editeur.json`. Rend 'ecrite' | 'sans-fichier-prive' | 'sans-cle'. */
export function ecrireGraineRelais(paquet = dossierPaquet, prive = lireFichierPrive()) {
  const cible = join(paquet, 'storage', 'app', 'editeur.json');
  rmSync(cible, { force: true });
  if (!prive) return 'sans-fichier-prive';
  const g = graineDe(prive.donnees);
  if (!Object.keys(g).length) return 'sans-cle';
  mkdirSync(join(paquet, 'storage', 'app'), { recursive: true });
  writeFileSync(cible, `${JSON.stringify(g, null, 2)}\n`);
  const rel = relative(racineDepot, cible);
  if (!rel.startsWith('..') && !estIgnore(rel)) throw new Error(`la graine du relais serait suivie par git : ${rel}`);
  return 'ecrite';
}

export function copierPaquet() {
  rmSync(dossierPaquet, { recursive: true, force: true });
  mkdirSync(dossierPaquet, { recursive: true });
  cpSync(source, dossierPaquet, { recursive: true, filter: (src) => src === source || !exclu(relative(source, src)) });
  for (const d of ['storage/logs', 'storage/framework/cache', 'storage/framework/sessions', 'storage/framework/views', 'bootstrap/cache']) mkdirSync(join(dossierPaquet, d), { recursive: true });
  return existsSync(join(dossierPaquet, 'vendor', 'autoload.php'));
}

function zipper() {
  const zip = join(racineDepot, 'livraison', 'relais', 'relais-web.zip');
  rmSync(zip, { force: true });
  const r = spawnSync('tar', ['-a', '-c', '-f', zip, '-C', dossierPaquet, ...readdirSync(dossierPaquet)], { stdio: 'inherit' });
  return r.status === 0 ? zip : null;
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  if (!estIgnore('livraison/relais/web/x')) {
    console.error('ÉCHEC : livraison/ n’est pas ignoré par git (.gitignore). Rien n’est écrit.');
    process.exit(1);
  }
  if (!process.argv.includes('--graine-seule')) {
    console.log(`Copie de apps/web vers ${relative(racineDepot, dossierPaquet)} …`);
    const vendor = copierPaquet();
    console.log(vendor ? '  OK : vendor/ présent' : '  ATTENTION : aucun vendor/ (lancer `composer install --no-dev --optimize-autoloader` dans apps/web, puis relancer)');
  } else if (!existsSync(dossierPaquet)) {
    console.error(`ÉCHEC : ${relative(racineDepot, dossierPaquet)} n’existe pas (lancer sans --graine-seule).`);
    process.exit(1);
  }
  const etat = ecrireGraineRelais();
  console.log({
    ecrite: '  OK : graine des coordonnées de l’éditeur écrite dans storage/app/editeur.json (valeurs non affichées)',
    'sans-fichier-prive': '  ATTENTION : fichier privé des coordonnées absent : paquet SANS graine (le panneau n’affichera aucune coordonnée)',
    'sans-cle': '  ATTENTION : le fichier privé ne porte aucune des clés editeur, editeurAdditionnel, maitriseOeuvre : paquet SANS graine',
  }[etat]);
  if (process.argv.includes('--zip')) {
    const z = zipper();
    console.log(z ? `  OK : ${relative(racineDepot, z)}` : '  ÉCHEC : archive non produite (tar indisponible) ; téléverser le dossier.');
    if (!z) process.exit(1);
  }
  console.log('Téléverser le CONTENU de livraison/relais/web/ (voir docs/guides/DEPLOIEMENT-CPANEL.md). La graine se remplace à chaque livraison ; sans elle, rien ne s’affiche.');
}
