'use strict';
/* Garde-fous de la matrice engendrée : chaque ligne encode une DÉCISION de la Direction écrite dans CLAUDE.md.
 * Si ce test échoue après une régénération (`node prototype_html/build/extraire.js rbac`), soit la maquette a
 * changé — et la décision doit être revue —, soit l'extraction est cassée. Ne jamais « corriger » le test seul. */
const test = require('node:test');
const assert = require('node:assert/strict');
const rbac = require('../data/rbac.json');
const manifeste = require('../../referentiels/data/manifeste.json');
const droit = (role, ecran) => (rbac.parRole[role] || {})[ecran] || null;
const ecransConnus = new Set(manifeste.ecrans.map((e) => e.id));

test('chaque écran cité existe au manifeste', () => {
  for (const [role, ecrans] of Object.entries(rbac.parRole)) for (const id of Object.keys(ecrans)) assert.ok(ecransConnus.has(id), `${role} → ${id}`);
});
test('chaque rôle de la matrice est déclaré', () => {
  const ids = new Set(rbac.roles.map((r) => r.id));
  for (const role of Object.keys(rbac.parRole)) assert.ok(ids.has(role), role);
});
test('Pharmacie reste archivée à l\'extraction (RG-14) : aucun écran, jamais supprimée (rouverte par sa fiche de rôle du jeu)', () => {
  for (const r of ['pharmacien']) { assert.ok(rbac.roles.find((x) => x.id === r).archive, r); assert.equal(Object.keys(rbac.parRole[r]).length, 0, r); }
});
// CLIQUET (Direction, 24/11/2026 : « donne la matrice des droits avec la fiche du personnel ») : le rôle RH, rouvert, porte dans la matrice les écrans de SON domaine,
// reportés de sa fiche de base par `tools/baguidi/reporter-role-rouvert.mjs --role=rh` ; jamais plus un rôle RH sans aucun écran.
test('RH : actif, la fiche du personnel et le domaine RH (M10, paie M11, tableau de bord RH), rien de comptable, de caisse, de stock, de soins ni de paramétrage', () => {
  const r = rbac.roles.find((x) => x.id === 'rh');
  assert.equal(r.archive, false);
  const ecrans = Object.keys(rbac.parRole.rh);
  assert.ok(ecrans.length > 0, 'le rôle RH n\'a AUCUN écran');
  for (const id of ['m10-personnel', 'm10-employe-profil', 'm10-contrats', 'm10-conges', 'm10-primes', 'm10-cout-agent', 'm11-calcul', 'm11-bulletins', 'dash-rh']) assert.deepEqual(droit('rh', id), [1, 1, 1], id);
  assert.ok(droit('rh', r.home), 'son accueil');
  for (const id of ecrans) assert.ok(!/^(m[1-689]|m12|m13|m14|cfg|mecef|mere|rls|imp|ged|pil|adm)-/.test(id) || id === 'm7-besoins', id);
  for (const id of ecrans.filter((x) => x.startsWith('dash-'))) assert.equal(id, 'dash-rh', id);
  for (const mod of ['M1', 'M6', 'M8', 'M9', 'M12', 'MECEF', 'M14', 'CFG']) assert.equal(rbac.matriceModules.rh[mod].voir, false, mod);
  for (const mod of ['M10', 'M11']) assert.equal(rbac.matriceModules.rh[mod].editer, true, mod);
});
// CLIQUET (Direction, 25/11/2026 : rôle « Responsable Bloc Opératoire » créé) : reporté de sa fiche de base par `tools/baguidi/reporter-role-rouvert.mjs --role=responsable_bloc`.
// Son accueil (`dash-responsable-bloc`) est un écran AJOUTÉ par le poste (droits dérivés du tableau du chirurgien) : il n'a pas d'entrée dans la matrice.
test('Responsable Bloc Opératoire : les écrans du bloc, les dossiers en lecture, rien de financier, de RH, de paramétrage ni d’administration', () => {
  const r = rbac.roles.find((x) => x.id === 'responsable_bloc');
  assert.ok(r && r.archive === false);
  assert.equal(r.home, 'dash-responsable-bloc');
  assert.equal(r.short, 'Resp. Bloc');
  for (const id of ['m3-cpa', 'm3-bloc-checklist', 'dash-chirurgien']) assert.deepEqual(droit('responsable_bloc', id), [1, 1, 0], id);
  for (const id of ['m3-bloc-cro', 'm3-cr-anesthesie', 'm3-stats-bloc', 'm1-patients', 'm1-patient-profil', 'm1-antecedents', 'm1-dossier-medical', 'm10-planning']) assert.deepEqual(droit('responsable_bloc', id), [1, 0, 0], id);
  for (const id of Object.keys(rbac.parRole.responsable_bloc)) assert.ok(!/^(m[2456789]|m11|m12|m13|m14|cfg|mecef|mere|rls|imp|ged|rapports)-/.test(id) || id === 'm7-besoins', id);
  for (const [mod, d] of Object.entries(rbac.matriceModules.responsable_bloc)) if (!['PIL', 'DASH', 'AUTH', 'SUP'].includes(mod)) assert.equal(d.voir, false, mod);
});
test('caissier : ni stock en gros, ni dépenses ; avoir en lecture seule ; caisse en écriture sans annulation', () => {
  assert.equal(droit('caissier', 'm6-stock-gros'), null);
  assert.equal(droit('caissier', 'm12-depenses'), null);
  assert.deepEqual(droit('caissier', 'm8-facture-avoir'), [1, 0, 0]);
  assert.deepEqual(droit('caissier', 'm8-caisse'), [1, 1, 0]);
});
test('biologiste (id laborantin) : pas de bon de livraison', () => { assert.equal(droit('laborantin', 'm7-livraisons'), null); });
test('échographiste : exécute l\'imagerie sans prescrire, aucun accès financier', () => {
  assert.equal(droit('echographiste', 'm2-imagerie')[1], 1);
  assert.equal(droit('echographiste', 'm2-ordonnances'), null);
  for (const [id] of Object.entries(rbac.parRole.echographiste)) assert.ok(!/^m(8|9|12)-/.test(id) && !id.startsWith('mecef-'), id);
});
test('assistant de direction : pas de résultats de laboratoire, mais l\'inventaire des réactifs', () => {
  assert.equal(droit('assistant_comptable', 'm5-resultats'), null);
  assert.ok(droit('assistant_comptable', 'm5-reactifs'));
});
test('la Direction signe la paie (surcharge d\'écran), signer n\'est pas saisir', () => { assert.equal(droit('direction', 'm11-validation')[1], 1); });
// Décision de la Direction du 07/12/2026 : la VALIDATION DE LA PAIE entre dans l'accès complet du comptable (écriture) ; la séparation des tâches reste au moteur (A2 : celui qui a
// généré le lot ne le valide pas, refus nommé).
test('le comptable génère les bulletins et valide la paie (décision du 07/12/2026) ; le moteur refuse à l’auteur du lot de le valider', () => {
  assert.deepEqual(droit('comptable', 'm11-validation'), [1, 1, 0]);
  assert.equal(droit('comptable', 'm11-calcul')[1], 1, 'il garde la génération');
});
test('écran universel : exprimer un besoin est ouvert à tout rôle actif, mais jamais annulable par le passant', () => {
  for (const r of rbac.roles.filter((x) => !x.archive)) { const d = droit(r.id, 'm7-besoins'); assert.ok(d && d[0] === 1 && d[1] === 1, r.id); }
  for (const r of ['medecin', 'caissier', 'reception']) assert.equal(droit(r, 'm7-besoins')[2], 0, r);
});
test('une page de saisie hérite des droits du registre qu\'elle alimente (servant)', () => {
  for (const e of manifeste.ecrans.filter((x) => x.servant)) {
    for (const role of Object.keys(rbac.parRole)) {
      const page = droit(role, e.id); const registre = droit(role, e.servant);
      assert.equal(!!page, !!registre, `${role} : ${e.id} ≠ ${e.servant}`);
    }
  }
});
test('spécialités (P0-12) : le répertoire et les visites de médecine du travail sont cliniques — fermés à l\'accueil et au technicien d\'échographie', () => {
  for (const r of ['reception', 'echographiste']) for (const e of ['m2-specialites', 'm2-mdt-visites']) assert.equal(droit(r, e), null, `${r} → ${e}`);
  assert.deepEqual(droit('infirmier', 'm2-specialites'), [1, 0, 0], 'l\'infirmier lit le répertoire sans le modifier');
  assert.deepEqual(droit('medecin', 'm2-mdt-visites'), [1, 1, 1]);
});
test('spécialités : les entreprises et conventions se lisent à l\'accueil, aucun rôle sans le module M2 n\'y entre', () => {
  assert.ok(droit('reception', 'm2-mdt-entreprises') && droit('reception', 'm2-mdt-conventions'));
  for (const r of ['caissier', 'comptable', 'stock', 'laborantin', 'rh', 'pharmacien', 'da'])
    for (const e of ['m2-specialites', 'm2-mdt-visites', 'm2-mdt-entreprises', 'm2-mdt-conventions']) assert.equal(droit(r, e), null, `${r} → ${e}`);
});

/* --- Trois rôles créés par la Direction de Baguidi le 10/11/2026 : un rôle propre à chaque responsable de l'organisation (RR, RM, RA). --- */
const rolesEnModule = (role, mod) => Object.keys(rbac.parRole[role]).filter((id) => (manifeste.ecrans.find((e) => e.id === id) || {}).module === mod);
// Les écrans UNIVERSELS (« Mon espace », « Propositions de planning » : un agent exprime son besoin, propose son planning et lit sa paie) sont ouverts à tout poste : ils ne
// donnent pas accès au module qui les porte, ce que ces tests mesurent.
const modulesDe = (role) => new Set(Object.keys(rbac.parRole[role]).filter((id) => !(manifeste.ecrans.find((e) => e.id === id) || {}).universel).map((id) => (manifeste.ecrans.find((e) => e.id === id) || {}).module));
test('les trois rôles du 10/11/2026 sont déclarés, actifs, avec leur tableau de bord pour accueil', () => {
  const attendu = { responsable_radiologie: 'dash-responsable-radiologie', sage_femme: 'dash-sage-femme', responsable_assurance: 'dash-responsable-assurance' };
  for (const [role, home] of Object.entries(attendu)) {
    const r = rbac.roles.find((x) => x.id === role);
    assert.ok(r && !r.archive, role);
    assert.equal(r.home, home);
    assert.ok(droit(role, home), `${role} voit son accueil`);
  }
});
test('Responsable Radiologie : exécute l\'imagerie sans prescrire, comme l\'échographiste ; aucun accès financier', () => {
  const echo = Object.keys(rbac.parRole.echographiste).filter((id) => id !== 'dash-echographiste');
  const rr = Object.keys(rbac.parRole.responsable_radiologie).filter((id) => id !== 'dash-responsable-radiologie');
  assert.deepEqual(rr, echo);
  for (const id of rr) assert.deepEqual(droit('responsable_radiologie', id), droit('echographiste', id), id);
  assert.equal(droit('responsable_radiologie', 'm2-imagerie-demandes')[1], 1);
  assert.equal(droit('responsable_radiologie', 'm2-ordonnances'), null);
  assert.deepEqual(droit('responsable_radiologie', 'cfg-imagerie-catalogue'), [1, 0, 0]);
  for (const mod of ['M8', 'M9', 'MECEF', 'M12', 'M10', 'M11']) assert.equal(modulesDe('responsable_radiologie').has(mod), false, mod);
});
test('Responsable Maternité (sage-femme) : M4 en écriture, M1 et M2 en lecture, constantes saisies, ni finance ni imagerie', () => {
  assert.equal(rolesEnModule('sage_femme', 'M4').length, 15);
  for (const id of rolesEnModule('sage_femme', 'M4')) assert.equal(droit('sage_femme', id)[1], 1, id);
  assert.deepEqual(droit('sage_femme', 'm1-patients'), [1, 0, 0]);
  assert.equal(droit('sage_femme', 'm1-constantes')[1], 1);
  assert.deepEqual(droit('sage_femme', 'm2-consultations'), [1, 0, 0]);
  assert.ok(droit('sage_femme', 'm5-resultats') && droit('sage_femme', 'm5-demandes-maternite'));
  for (const id of ['m5-demandes', 'm2-imagerie', 'm2-imagerie-demandes', 'm5-banque-sang']) assert.equal(droit('sage_femme', id), null, id);
  for (const mod of ['M3', 'M6', 'M8', 'M9', 'MECEF', 'M10', 'M11', 'M12', 'M13', 'M14', 'CFG']) assert.equal(modulesDe('sage_femme').has(mod), false, mod);
});
test('Responsable Assurance : M9 en écriture, M8 en lecture, répertoire sans dossier médical, rien en comptabilité ni clinique', () => {
  assert.equal(rolesEnModule('responsable_assurance', 'M9').length, 10);
  for (const id of rolesEnModule('responsable_assurance', 'M9')) assert.equal(droit('responsable_assurance', id)[1], 1, id);
  for (const id of rolesEnModule('responsable_assurance', 'M8')) assert.equal(droit('responsable_assurance', id)[1], 0, id);
  assert.deepEqual(droit('responsable_assurance', 'm1-patients'), [1, 0, 0]);
  for (const id of ['m1-dossier-medical', 'm1-antecedents', 'm1-constantes', 'm1-pieces', 'm8-caisse', 'm12-ecritures', 'm5-resultats', 'm2-consultations']) assert.equal(droit('responsable_assurance', id), null, id);
  for (const mod of ['M2', 'M3', 'M4', 'M5', 'M6', 'M10', 'M11', 'M12', 'MECEF', 'M13', 'M14', 'CFG']) assert.equal(modulesDe('responsable_assurance').has(mod), false, mod);
});
test('droit d\'archiver : chaque nouveau rôle suit le rôle existant le plus proche, sans l\'élargir (Direction, 11/11/2026)', () => {
  const ecrans = (role) => Object.keys(rbac.parRole[role]).filter((id) => !id.startsWith('dash-'));
  for (const id of ecrans('responsable_radiologie')) assert.equal(droit('responsable_radiologie', id)[2], droit('echographiste', id)[2], `radiologie/échographiste ${id}`);
  for (const id of rolesEnModule('sage_femme', 'M4')) assert.equal(droit('sage_femme', id)[2], droit('infirmier', id)[2], `sage-femme/infirmier ${id}`);
  for (const id of rolesEnModule('responsable_assurance', 'M9')) {
    assert.equal(droit('responsable_assurance', id)[2], 0, `M9 sans archivage ${id}`);
    assert.deepEqual(droit('responsable_assurance', id), droit('comptable', id), `comme le comptable ${id}`);
  }
  for (const id of rolesEnModule('responsable_assurance', 'M8')) assert.deepEqual(droit('responsable_assurance', id), [1, 0, 0], `M8 en lecture seule ${id}`);
  for (const mod of ['M9']) assert.equal(rbac.matriceModules.responsable_assurance[mod].annuler, false);
});
test('un tableau de bord de rôle n\'est ouvert qu\'à son rôle et aux profils qui lisent tout', () => {
  for (const [role, dash] of [['responsable_radiologie', 'dash-responsable-radiologie'], ['sage_femme', 'dash-sage-femme'], ['responsable_assurance', 'dash-responsable-assurance']]) {
    for (const r of rbac.roles) assert.equal(!!droit(r.id, dash), r.id === role || ['admin', 'da', 'direction'].includes(r.id), `${dash} sous ${r.id}`);
  }
});

/* --- Ouvertures de droits en LECTURE (décision de la Direction du 16/11/2026, DECISIONS-16-11 § 2) : une surcharge d'ÉCRAN nommée dans la fiche du rôle,
 * voir sans éditer ni annuler — jamais un module ouvert. Le détail rôle par rôle (trois lectures de la matrice, catégories sensibles, mobile) est sondé par
 * packages/domaine/test/ouvertures_lecture_16_11_test.dart. --- */
const ouvertures16_11 = {
  dm: ['m10-planning'], infirmier: ['m10-planning'], reception: ['m10-planning'], ambulancier: ['m10-planning'], chirurgien: ['m10-planning'],
  laborantin: ['cfg-tarifs', 'cfg-catalogue'], echographiste: ['cfg-tarifs', 'cfg-catalogue'], responsable_radiologie: ['cfg-tarifs', 'cfg-catalogue'], comptable: ['cfg-tarifs', 'cfg-catalogue'],
  // 30/11/2026 : l'ouverture du stock de la pharmacie à l'anesthésiste est retirée (hors de son rôle).
  agentadmin: ['m3-plan-lits'], surveillant: ['m3-plan-lits', 'm10-personnel', 'm10-employe-profil'], aide_soignant: ['m3-plan-lits'],
  assistant_comptable: ['m2-stats-consultations', 'm3-stats-hospitalisations', 'm6-point-ventes'],
};
test('16/11/2026 : chaque ouverture est une lecture seule [1, 0, 0] sur un écran du manifeste', () => {
  for (const [role, ecrans] of Object.entries(ouvertures16_11)) for (const e of ecrans) {
    assert.ok(ecransConnus.has(e), e);
    assert.deepEqual(droit(role, e), [1, 0, 0], `${role} → ${e}`);
  }
});
test('16/11/2026 : la fiche nomme l\'écran, le module reste fermé ; ni caisse, ni mouvement, ni inventaire, ni admission', () => {
  const fiches = require('../../../apps/poste/assets/donnees/jeu/rbac.json');
  for (const [role, ecrans] of Object.entries(ouvertures16_11)) {
    const f = fiches.find((x) => x.role === role);
    for (const e of ecrans) assert.deepEqual(f.droitsEcrans[e], { voir: true, editer: false, annuler: false }, `${role} → ${e}`);
  }
  // Les prix sans la caisse : le biologiste et le technicien d'échographie n'ont toujours aucun écran de facturation (le comptable garde la sienne, M8).
  for (const r of ['laborantin', 'echographiste', 'responsable_radiologie']) for (const id of Object.keys(rbac.parRole[r])) assert.ok(!/^m(8|9|12)-/.test(id) && !id.startsWith('mecef-'), `${r} → ${id}`);
  for (const e of ['m6-mouvements', 'm6-inventaire', 'm6-transferts', 'm6-dispensation', 'm6-stock-gros']) assert.equal(droit('anesthesiste', e), null, e);
  for (const r of ['agentadmin', 'surveillant', 'aide_soignant']) for (const e of ['m3-admissions', 'm1-dossier-medical', 'm2-dossiers-consultation']) assert.equal(droit(r, e), null, `${r} → ${e}`);
  for (const r of ['dm', 'infirmier', 'reception', 'ambulancier', 'chirurgien']) for (const e of ['m10-primes', 'm10-presences', 'm11-calcul']) assert.equal(droit(r, e), null, `${r} → ${e}`);
});
// Décision de la Direction du 08/12/2026 : la couverture d'assurance quitte l'ouverture du dossier et se gère à « Assurés et cartes » ; l'accueil et la caisse y ajoutent, modifient et
// archivent une couverture (voir + éditer ; l'archivage d'une couverture est un geste d'écriture de l'écran). Rien d'autre du module Assurances n'est ouvert à l'accueil.
test('08/12/2026 : l’accueil et la caisse gèrent les couvertures à « Assurés et cartes » ; l’accueil n’a aucun autre écran du module Assurances', () => {
  for (const r of ['reception', 'caissier']) assert.deepEqual(droit(r, 'm9-assures'), [1, 1, 0], r);
  for (const id of Object.keys(rbac.parRole.reception)) if (id.startsWith('m9-')) assert.equal(id, 'm9-assures', id);
});
test('16/11/2026 : les copies de la matrice et des fiches sont identiques octet pour octet', () => {
  const fs = require('node:fs'); const path = require('node:path'); const racine = path.join(__dirname, '../../..');
  const lire = (p) => fs.readFileSync(path.join(racine, p));
  const egal = (a, b) => assert.ok(lire(a).equals(lire(b)), `${a} ≠ ${b}`);
  egal('packages/rbac/data/rbac.json', 'apps/poste/assets/donnees/rbac.json');
  egal('packages/rbac/data/rbac.json', 'apps/mobile/assets/droits/rbac.json');
  egal('apps/poste/assets/donnees/jeu/rbac.json', 'apps/mobile/assets/droits/rbac.livre.json');
  egal('apps/poste/assets/donnees/rbac.reference.json', 'apps/mobile/assets/droits/rbac.reference.json');
  egal('packages/referentiels/data/manifeste.json', 'apps/poste/assets/donnees/manifeste.json');
  egal('packages/referentiels/data/manifeste.json', 'apps/mobile/assets/droits/manifeste.json');
});
