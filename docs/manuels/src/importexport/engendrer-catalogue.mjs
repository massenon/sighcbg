#!/usr/bin/env node
// ENGENDRE le catalogue des jeux d'import du manuel « Importation et exportation des données » : docs/manuels/src/importexport/ch-catalogue-jeux.html.
// Rien n'est écrit à la main : les jeux (colonnes, drapeaux) viennent du moteur (packages/domaine/tool/jeux_import_en_json.dart), les écrans et leurs chemins de
// menu du manifeste, les droits de la matrice (packages/rbac/data/rbac.json) et les boutons « Importer » des écrans du poste (actionsImporter dans apps/poste/lib/modules).
//
//   (cd packages/domaine && dart run tool/jeux_import_en_json.dart <jeux.json>)
//   node docs/manuels/src/importexport/engendrer-catalogue.mjs <jeux.json> [racine-du-depot]
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const ici = path.dirname(fileURLToPath(import.meta.url));
const racine = path.resolve(process.argv[3] || path.join(ici, '..', '..', '..', '..'));
const jeux = JSON.parse(fs.readFileSync(process.argv[2], 'utf8'));
const lire = (f) => fs.readFileSync(path.join(racine, f), 'utf8');
const rbac = JSON.parse(lire('packages/rbac/data/rbac.json'));
// Libellés de rôle RÉGLABLES : le défaut de l'installation (`IdentiteClinique.libellesRolesDefaut`, « id=Libellé ; … ») remplace l'abréviation de la matrice à l'affichage.
const libellesRegles = {};
for (const e of ((lire('packages/domaine/lib/src/impression/identite.dart').match(/libellesRolesDefaut = '([^']*)'/) || [])[1] || '').split(';')) {
  const [id, ...l] = e.split('=');
  if (id && id.trim() && l.join('=').trim()) libellesRegles[id.trim()] = l.join('=').trim();
}
const man = JSON.parse(lire('packages/referentiels/data/manifeste.json'));
const refs = JSON.parse(lire('docs/manuels/src/admin/references.json'));
const ecr = Object.fromEntries(man.ecrans.map((e) => [e.id, e]));
const esc = (s) => String(s ?? '').replace(/[&<>]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;' })[c]);
const DOMAINE = { Financier: 'Finances' };
const nomDomaine = (d) => DOMAINE[d] || d;

// Les écrans ajoutés par le poste héritent des droits de leur modèle (donnees_navigation.dart : ecransAjoutes).
const modele = {
  'imp-grille-salariale': 'imp-personnel', 'imp-types-piece': 'cfg-types-piece',
  // Jeux ajoutés les 07 et 08/12/2026 (donnees_navigation.dart : ecransAjoutes).
  'imp-ambulances': 'imp-courriers', 'imp-pathologies': 'imp-actes', 'imp-tranches-age': 'imp-actes', 'imp-birads': 'imp-catalogue-imagerie',
};
const ajoutes = {
  'imp-grille-salariale': { label: 'Importation de la grille salariale', domaine: 'Système', moduleLabel: 'Importation de données' },
  'imp-types-piece': { label: 'Importation des types de pièces certifiantes', domaine: 'Système', moduleLabel: 'Importation de données' },
  'imp-ambulances': { label: 'Importation du répertoire des ambulances', domaine: 'Système', moduleLabel: 'Importation de données' },
  'imp-pathologies': { label: 'Importation du référentiel des pathologies (CIM-10)', domaine: 'Système', moduleLabel: 'Importation de données' },
  'imp-tranches-age': { label: 'Importation des tranches d’âge du ministère', domaine: 'Système', moduleLabel: 'Importation de données' },
  'imp-birads': { label: 'Importation des catégories BI-RADS', domaine: 'Système', moduleLabel: 'Importation de données' },
};
const infoEcran = (id) => ecr[id] || ajoutes[id];
const cheminDe = (id) => {
  const e = infoEcran(id);
  return e ? `${nomDomaine(e.domaine)} ➔ ${e.moduleLabel} ➔ ${e.label}` : id;
};

// Écrans de travail qui portent le bouton « Importer » : classe -> identifiants (registres), puis jeu -> classes (actionsImporter).
const registres = {};
const parcourir = (d, f) => {
  for (const x of fs.readdirSync(d, { withFileTypes: true })) {
    const p = path.join(d, x.name);
    if (x.isDirectory()) parcourir(p, f);
    else f(p);
  }
};
const lib = path.join(racine, 'apps/poste/lib/modules');
parcourir(lib, (p) => {
  if (!/registre_.*\.dart$/.test(p)) return;
  for (const m of fs.readFileSync(p, 'utf8').matchAll(/'([\w-]+)':\s*\(c,\s*cfg\)\s*=>\s*(?:const\s+)?(\w+)(?:\.(\w+))?\(/g)) (registres[m[2] + (m[3] ? '.' + m[3] : '')] ??= []).push(m[1]);
});
const sources = {};
parcourir(lib, (p) => {
  if (!p.endsWith('.dart') || p.includes(`${path.sep}fiches${path.sep}`)) return;
  let classe = null;
  for (const l of fs.readFileSync(p, 'utf8').split('\n')) {
    const c = l.match(/^class (\w+)/);
    if (c) classe = c[1];
    for (const m of l.matchAll(/actionsImporter\(\w+, ([^)]*)\)/g)) {
      const jeu = m[1].trim();
      const noms = jeu.startsWith('type ==') ? ['stock-detail', 'grand-stock'] : [jeu.replace(/'/g, '')];
      for (const n of noms) {
        const ids = classe === 'EcranNiveauStock' ? [n === 'stock-detail' ? 'm6-stock-detail' : 'm6-stock-gros'] : registres[classe] || [];
        for (const id of ids) ((sources[n] ??= new Set())).add(id);
      }
    }
  }
});

// Qui peut importer : voir ET éditer l'écran du jeu (matrice) ; un écran réservé à un geste n'est ouvert qu'aux rôles qui le détiennent par défaut.
const gestesReserves = { 'imp-grille-salariale': 'rh_importer_grille' };
const rolesDe = (j) => {
  const g = gestesReserves[j.ecran];
  const parGeste = g ? refs.gestes.find((x) => x.id === g)?.rolesDefaut || [] : null;
  return rbac.roles
    .filter((r) => !r.archive)
    .filter((r) => {
      if (parGeste && !parGeste.includes(r.label)) return false;
      const d = rbac.parRole[r.id]?.[j.ecran] ?? rbac.parRole[r.id]?.[modele[j.ecran]];
      return !!(d && d[0] && d[1]);
    })
    .map((r) => libellesRegles[r.id] || r.short);
};

const FAMILLES = [
  ['Personnes et dossiers', ['patients', 'personnel', 'grille-salariale', 'courriers', 'ambulances']],
  ['Tarifs, prix et catalogues de soins', ['tarifs', 'analyses', 'unites-labo', 'catalogue-imagerie', 'types-piece', 'natures-facture']],
  ['Nomenclatures médicales', ['pathologies-cim10', 'tranches-age', 'birads']],
  ['Pharmacie et stocks', ['produits', 'tarifs-produits', 'grand-stock', 'stock-detail', 'transferts', 'inventaire', 'emplacements']],
  ['Achats et prestataires', ['fournisseurs', 'prestataires']],
  ['Assurances', ['assureurs', 'souscripteurs', 'garanties', 'couvertures-assurance']],
  ['Comptabilité et pilotage', ['plan-comptable', 'soldes-ouverture', 'immobilisations', 'budgets', 'centres-couts']],
];
const kb = (n) => (n >= 1024 * 1024 ? `${n / 1024 / 1024} Mo` : `${n / 1024} Ko`);

function notes(j) {
  const n = [];
  if (j.restreint) n.push('<b>Jeu restreint</b> : données nominatives, de paie, de comptabilité ou de stock vivant ; ses lignes ne voyagent jamais vers la mère sous forme de demande');
  if (j.voyageSiDroitPaie) n.push('Exception décidée : depuis un fileul, le personnel part à la mère en demande chiffrée, seulement si l’auteur détient le droit paie (refus <code>DROIT_PAIE_REQUIS</code>)');
  if (j.reservees.length) n.push(`Colonne réservée au droit paie : ${j.reservees.map((c) => `« ${esc(jeuColonne(j, c))} »`).join(', ')} (absente du modèle sans ce droit, <code>COLONNE_RESERVEE</code> si le fichier la porte)`);
  if (j.ignorable) n.push('« Ignorer les existants » permis');
  else n.push('« Ignorer les existants » refusé (<code>IGNORER_INTERDIT</code>) : une ligne déjà enregistrée est un doublon à corriger');
  if (j.lotParIdentite) n.push('Lot identifié par son contenu : le même fichier importé deux fois est refusé (<code>LOT_DEJA_IMPORTE</code>)');
  if (j.reserveMere) n.push('S’importe au poste mère seulement');
  if (j.limite) n.push(esc(j.limite));
  n.push(`Taille maximale du fichier : ${kb(j.octetsMax)} (réglable)`);
  return n;
}
const jeuColonne = (j, cle) => j.colonnes.find((c) => c.cle === cle)?.label || cle;

let html = `<!-- ENGENDRÉ par engendrer-catalogue.mjs : ne pas éditer à la main -->\n`;
const dits = new Set();
for (const [titre, ids] of FAMILLES) {
  html += `<h3>${esc(titre)}</h3>\n`;
  for (const id of ids) {
    const j = jeux.find((x) => x.id === id);
    if (!j) continue;
    dits.add(id);
    const src = [...(sources[id] || [])].filter((e) => infoEcran(e));
    const oblig = j.colonnes.filter((c) => c.oblig).map((c) => `<b>${esc(c.label)}</b>`);
    const facult = j.colonnes.filter((c) => !c.oblig && !j.reservees.includes(c.cle)).map((c) => esc(c.label));
    html += `<div class="jeu">\n<h4>${esc(j.libelle)}</h4>\n<table class="tableau jeu-fiche"><tbody>\n`;
    html += `<tr><th>À quoi ça sert</th><td>${esc(j.description)}</td></tr>\n`;
    html += `<tr><th>Où cliquer</th><td>${src.length ? src.map((e) => `<b>${esc(cheminDe(e))}</b>, bouton <b>Importer</b>`).join(' ; ') + '<br>' : ''}Ou : <b>${esc(cheminDe(j.ecran))}</b>${src.length ? '' : ' (page du jeu : modèle, téléversement, historique)'}.</td></tr>\n`;
    html += `<tr><th>Qui (par défaut)</th><td>${rolesDe(j).map(esc).join(', ') || 'Aucun rôle par défaut'}</td></tr>\n`;
    html += `<tr><th>Colonnes</th><td>${oblig.join(', ')}${oblig.length && facult.length ? ' (obligatoires) ; facultatives : ' : ''}${facult.join(', ')}.</td></tr>\n`;
    html += `<tr><th>Particularités</th><td><ul>${notes(j).map((x) => `<li>${x}</li>`).join('')}</ul></td></tr>\n`;
    html += `</tbody></table>\n</div>\n`;
  }
}
const oublies = jeux.filter((j) => !dits.has(j.id)).map((j) => j.id);
if (oublies.length) {
  console.error(`ATTENTION : jeux absents des familles : ${oublies.join(', ')}`);
  process.exit(1);
}
fs.writeFileSync(path.join(ici, 'ch-catalogue-jeux.html'), html);

// Le tableau récapitulatif « Je veux importer… » (une ligne par jeu).
let rec = `<!-- ENGENDRÉ par engendrer-catalogue.mjs : ne pas éditer à la main -->\n<table class="tableau"><thead><tr><th>Je veux importer…</th><th>Écran (bouton Importer)</th><th>Rôles par défaut</th></tr></thead><tbody>\n`;
for (const [, ids] of FAMILLES)
  for (const id of ids) {
    const j = jeux.find((x) => x.id === id);
    const src = [...(sources[id] || [])].filter((e) => infoEcran(e));
    const lieu = src.length ? infoEcran(src[0]).label : infoEcran(j.ecran).label;
    rec += `<tr><td>${esc(j.libelle.replace(/^Importation (du |de la |de l’|des |d’un |d’une |de )?/, ''))}</td><td>${esc(lieu)}</td><td>${rolesDe(j).map(esc).join(', ')}</td></tr>\n`;
  }
rec += `</tbody></table>\n`;
fs.writeFileSync(path.join(ici, 'ch-recap-jeux.html'), rec);
console.log(`${jeux.length} jeux, catalogue écrit.`);
