#!/usr/bin/env node
// REPORTER UN RÔLE ROUVERT DANS LA MATRICE DES DROITS (décision de la Direction du 24/11/2026 : « donne la matrice des droits avec la fiche du personnel »).
//
// La matrice `packages/rbac/data/rbac.json` a été engendrée par la maquette (`prototype_html/build/extraire.js`, absente de ce dépôt) avec le rôle RH ARCHIVÉ et SANS
// AUCUN ÉCRAN. Le rôle a été rouvert par sa fiche de rôle datée (`RBAC05`, `apps/poste/tool/jeu_baguidi/socle.dart`, `_rouvrirLeRh`) ; le générateur du jeu calcule alors
// les écrans que la matrice EN FORCE lui ouvre et les écrit dans `rolesBase` (`apps/poste/assets/donnees/jeu/rolesBase.json`). Ce script REPORTE cette fiche de base dans la
// matrice, sans rien inventer :
//   * `roles[].archive` = celui de la fiche de base (false : rôle actif) ;
//   * `parRole[rôle]` = les écrans de la fiche de base qui sont des écrans du MANIFESTE de la maquette (hors pages d'accueil de module) : les écrans AJOUTÉS par le poste
//     (affectations, propositions de rémunération, grille salariale, statistiques RH, import de la grille) n'ont jamais d'entrée dans la matrice, leurs droits DÉRIVENT de
//     leur modèle ou de leur geste réservé (`DonneesNavigation.ecransAjoutes`, `ecransReservesAGeste`) ;
//   * `matriceModules[rôle]` = les modules de la fiche de base (cases `[voir, éditer, annuler]`), les modules hors matrice (AUTH, SUP) inchangés.
// Ordre des écrans : celui de la matrice (ordre d'apparition dans les rôles déjà extraits), puis celui du manifeste. Écrit à l'identique dans les trois copies
// (paquet, poste, mobile), JSON à un espace d'indentation et fins de ligne CRLF, comme l'extraction. La fiche du rôle dans la RÉFÉRENCE de la superposition
// (`rbac.reference.json`, poste et mobile) devient celle du jeu livré (voir plus bas).
//
// RÔLE CRÉÉ (décision de la Direction du 25/11/2026, Responsable Bloc Opératoire) : un rôle ABSENT de la matrice mais porté par le jeu livré comme rôle créé (fiche `nouveau`, avec sa
// fiche de base) y est AJOUTÉ à la fin de `roles` (identifiant, libellés, couleur, accueil de la fiche de base ; jamais saisis ici), puis reporté comme ci-dessus ; sa fiche
// est ajoutée à la référence. Un rôle absent du jeu ou sans fiche `nouveau` est refusé.
//
// Usage : node tools/baguidi/reporter-role-rouvert.mjs --role=rh [--verifier]
//   --verifier : n'écrit rien ; code de sortie 1 si une copie diffère de ce que donnerait le report.
import { readFileSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const racine = join(dirname(fileURLToPath(import.meta.url)), '..', '..');
const args = Object.fromEntries(process.argv.slice(2).map((a) => { const [k, v] = a.replace(/^--/, '').split('='); return [k, v ?? true]; }));
const role = args.role;
if (!role || role === true) { console.error('Rôle manquant : --role=<identifiant>'); process.exit(2); }

const lire = (p) => JSON.parse(readFileSync(join(racine, p), 'utf8'));
const copies = ['packages/rbac/data/rbac.json', 'apps/poste/assets/donnees/rbac.json', 'apps/mobile/assets/droits/rbac.json'];
const rbac = lire(copies[0]);
const manifeste = lire('packages/referentiels/data/manifeste.json');
const base = lire('apps/poste/assets/donnees/jeu/rolesBase.json').find((r) => r.id === role);
if (!base) { console.error(`Rôle ${role} absent de la fiche de base du jeu (rolesBase.json).`); process.exit(2); }
let fiche = rbac.roles.find((r) => r.id === role);
const ficheJeuCree = lire('apps/poste/assets/donnees/jeu/rbac.json').find((f) => f.role === role && f.nouveau === true);
if (!fiche && !ficheJeuCree) { console.error(`Rôle ${role} absent de la matrice (et pas créé par le jeu livré).`); process.exit(2); }
if (!fiche) {
  fiche = { id: role, label: base.label, short: base.short, color: base.color, home: base.home, labelOrigine: base.labelOrigine, shortOrigine: base.shortOrigine, archive: false };
  rbac.roles.push(fiche);
  rbac.matriceModules[role] = Object.fromEntries(Object.entries(base.modules).map(([code, v]) => [code, Array.isArray(v) ? { voir: !!v[0], editer: !!v[1], annuler: !!v[2] } : { horsMatrice: true }]));
}

const ecransManifeste = manifeste.ecrans.filter((e) => !e.hub).map((e) => e.id);
const connus = new Set(ecransManifeste);
const ordre = [];
const vus = new Set();
for (const r of Object.keys(rbac.parRole)) for (const id of Object.keys(rbac.parRole[r])) if (!vus.has(id)) { vus.add(id); ordre.push(id); }
for (const id of ecransManifeste) if (!vus.has(id)) { vus.add(id); ordre.push(id); }

// Un écran de la fiche de base n'entre dans la matrice que si la matrice EN FORCE le lui ouvre réellement : son module est ouvert au rôle, ou hors matrice (AUTH, SUP),
// ou l'écran est universel, ou la fiche de rôle l'ouvre écran par écran (`droitsEcrans`). Une page commune que la fiche de base ajoute par défaut sans que la
// superposition l'ouvre (la fiche d'enquête publique, module M13 fermé) n'y entre pas : la parité « matrice recalculée = matrice extraite » tient.
const ficheRole = lire('apps/poste/assets/donnees/jeu/rbac.json').find((f) => f.role === role);
const parId = new Map(manifeste.ecrans.map((e) => [e.id, e]));
const ouvert = (id) => {
  const e = parId.get(id);
  const mod = base.modules?.[e.module];
  // Une page de saisie (`servant`) suit le registre qu'elle alimente (le rôle créé du 25/11/2026 ouvre le répertoire écran par écran, son module restant fermé).
  return !Array.isArray(mod) || !!mod[0] || e.universel === true || ficheRole?.droitsEcrans?.[id]?.voir === true || (!!e.servant && e.servant !== id && ouvert(e.servant));
};
const ecrans = {};
for (const id of ordre) {
  const d = base.ecrans?.[id];
  if (connus.has(id) && d && d[0] && ouvert(id)) ecrans[id] = [d[0] ? 1 : 0, d[1] ? 1 : 0, d[2] ? 1 : 0];
}
if (Object.keys(ecrans).length === 0) { console.error(`Le rôle ${role} n'aurait AUCUN écran : report refusé.`); process.exit(1); }

const modules = {};
for (const [code, actuel] of Object.entries(rbac.matriceModules[role])) {
  const b = base.modules?.[code];
  modules[code] = Array.isArray(b) ? { voir: !!b[0], editer: !!b[1], annuler: !!b[2] } : actuel;
}

fiche.archive = base.archive === true;
rbac.parRole[role] = ecrans;
rbac.matriceModules[role] = modules;
const texte = JSON.stringify(rbac, null, 1).replace(/\n/g, '\r\n') + '\r\n';

// La RÉFÉRENCE de la superposition à chaud (`rbac.reference.json` : les fiches `rbac` avec lesquelles la matrice a été extraite) reçoit la fiche du rôle du jeu livré :
// la matrice porte désormais ce que cette fiche ouvre, la fiche du jeu n'est donc plus une DIFFÉRENCE à superposer (sinon la parité « matrice recalculée = matrice
// extraite » ne tiendrait plus). Une fiche modifiée ensuite dans « Rôles et permissions » redevient une différence, effective à chaud.
const ficheJeu = ficheRole;
if (!ficheJeu) { console.error(`Rôle ${role} sans fiche dans le jeu livré (jeu/rbac.json).`); process.exit(2); }
const references = ['apps/poste/assets/donnees/rbac.reference.json', 'apps/mobile/assets/droits/rbac.reference.json'];
const sorties = copies.map((c) => [c, texte]);
for (const c of references) {
  const avant = readFileSync(join(racine, c), 'utf8');
  const fin = avant.slice(avant.trimEnd().length);
  const lues = JSON.parse(avant);
  const fiches = lues.some((f) => f.role === role) ? lues.map((f) => (f.role === role ? ficheJeu : f)) : [...lues, ficheJeu];
  sorties.push([c, JSON.stringify(fiches) + fin]);
}

let ecarts = 0;
for (const [c, contenu] of sorties) {
  const avant = readFileSync(join(racine, c), 'utf8');
  if (avant === contenu) continue;
  if (args.verifier) { console.error(`À reporter : ${c}`); ecarts++; } else { writeFileSync(join(racine, c), contenu, 'utf8'); console.log(`Écrit : ${c}`); }
}
console.log(`${role} : ${Object.keys(ecrans).length} écrans dans la matrice (${Object.values(ecrans).filter((d) => d[1]).length} en écriture), archivé : ${fiche.archive}`);
process.exit(ecarts ? 1 : 0);
