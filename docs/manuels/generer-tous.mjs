#!/usr/bin/env node
// GÉNÈRE LES 14 MANUELS d'un coup : administrateur, utilisateur complet, 11 profils et guide général simplifié.
//
//   node docs/manuels/generer-tous.mjs             page de garde réelle (fichier hors dépôt) ou neutre faute de fichier -> docs/manuels/
//   node docs/manuels/generer-tous.mjs --neutre    force la page de garde neutre
//   node docs/manuels/generer-tous.mjs --livraison écrit dans livraison/manuels/ (dossier ignoré par git) au lieu de docs/manuels/
// Le catalogue des écrans (docs/manuels/src/utilisateur/catalogue.html) n'est PAS régénéré ici : voir generer-catalogue.mjs (il dépend des captures).
import { spawnSync } from 'node:child_process';
import { mkdirSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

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
];
let echec = false;
for (const [nom, args] of etapes) {
  console.log(`\n=== ${nom} (${livraison ? "livraison" : "docs/manuels"})`);
  const r = spawnSync(process.execPath, args, { stdio: 'inherit', cwd: racine });
  if (r.status !== 0) {
    console.error(`ÉCHEC : ${nom} (code ${r.status})`);
    echec = true;
  }
}
process.exit(echec ? 1 : 0);
