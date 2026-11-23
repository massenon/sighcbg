'use strict';
/* MIROIR JS de `packages/domaine/lib/src/hospitalisation/hos_fusion.dart` (23/11/2026) pour la mère du banc : l'hospitalisation qui voyage des fileuls (soins, ordres `taches` de type `acte`, prescriptions
   des postes, administrations). Les règles chiffrées sont celles des VECTEURS `packages/domaine/test/vecteurs/hos_fusion.json`, rejoués par `hos-fusion.test.js` : une seule expression, deux lecteurs.
   Aucune règle n'est inventée ici : ce fichier ne fait que traduire le domaine. */
const fs = require('fs');
const path = require('path');

const VECTEURS = JSON.parse(fs.readFileSync(path.join(__dirname, '..', '..', 'domaine', 'test', 'vecteurs', 'hos_fusion.json'), 'utf8'));
const ORIGINES = VECTEURS.droits.origines;

const COLLECTIONS = ['soins', 'taches', 'prescriptions', 'administrations'];
const CHAMP_ROLE = 'roleAuteur';
const GESTE_SOINS = 'hos_deposer_soins', GESTE_ORDRES = 'hos_deposer_ordres', GESTE_REGLEMENT = 'hos_deposer_reglement';
const CONTENU = { taches: ['detail', 'urgent'], prescriptions: ['lignes', 'modalite'] };
const EXEC = { soins: ['realiseLe', 'soignant'], taches: ['faitLe', 'faitPar'] };
const REGLEMENT = { taches: ['montant', 'factureId', 'factureNumero'], prescriptions: ['statutPaiement', 'montant', 'factureId', 'factureNumero'] };
const ETAT = { soins: 'etat', taches: 'statut', prescriptions: 'statut' };
const RANGS = { soins: { planifie: 0, realise: 1 }, taches: { bloque: 0, en_attente: 1, fait: 2 }, prescriptions: { en_cours: 0, termine: 1 } };
const FAIT = { soins: 'realise', taches: 'fait' };

const s = (v) => (v === undefined || v === null ? '' : String(v));
const egal = (a, b) => JSON.stringify(a === undefined ? null : a) === JSON.stringify(b === undefined ? null : b);
const archivee = (f) => f.statut === 'archive';
const liste = (v) => (Array.isArray(v) ? v.filter((x) => x && typeof x === 'object') : []);
const version = (f) => (typeof f.version === 'number' ? Math.trunc(f.version) : 1);
const aKey = (o, k) => Object.prototype.hasOwnProperty.call(o, k);
const faitDe = (c, f) => FAIT[c] !== undefined && s(f[ETAT[c]]) === FAIT[c];
const execPar = (c, f) => (EXEC[c] ? s(f[EXEC[c][1]]) : '');
const execLe = (c, f) => (EXEC[c] ? s(f[EXEC[c][0]]) : '');

function peut(role, geste, fichesRbac) {
  for (const f of fichesRbac || []) {
    if (f.role === role && f.statut !== 'archive' && f.droitsGestes && typeof f.droitsGestes[geste] === 'boolean') return f.droitsGestes[geste];
  }
  return (ORIGINES[geste] || []).includes(role);
}

function gestesRequis(collection, type, champs) {
  if (collection === 'administrations' || collection === 'soins') return [GESTE_SOINS];
  if (type === 'creer') return [GESTE_ORDRES];
  const requis = new Set();
  const etat = ETAT[collection];
  const fait = FAIT[collection] || 'termine';
  for (const k of Object.keys(champs)) {
    if (k === CHAMP_ROLE || k.startsWith('_') || k === 'idSync' || k === 'id') continue;
    if ((CONTENU[collection] || []).includes(k) || k === 'statutAvantArchivage' || (k === etat && champs[k] === 'archive')) requis.add(GESTE_ORDRES);
    else if ((EXEC[collection] || []).includes(k) || (k === etat && champs[k] === fait) || k === 'versionExecutee') requis.add(GESTE_SOINS);
    else if ((REGLEMENT[collection] || []).includes(k) || k === etat) requis.add(GESTE_REGLEMENT);
    else requis.add(GESTE_ORDRES);
  }
  return [...requis];
}

/* (f) le droit relu dans la matrice de la mère : [code, motif, geste] ou null. */
function refusDroit(collection, type, champs, fichesRbac) {
  const role = s(champs[CHAMP_ROLE]).trim();
  if (!role) return ['ROLE_AUTEUR_ABSENT', 'L’écriture d’hospitalisation (« ' + collection + ' ») ne dit pas le rôle de son auteur : la mère ne peut pas relire le droit.', 'Mettre le poste à jour, puis refaire le geste'];
  for (const g of gestesRequis(collection, type, champs)) {
    if (!peut(role, g, fichesRbac)) return ['DROIT_HOSPITALISATION_REQUIS', 'Le rôle « ' + role + ' » ne détient pas le geste réservé « ' + g + ' » : il ne dépose pas cette écriture d’hospitalisation (« ' + collection + ' »).', 'Demander à un rôle qui détient le geste, ou à la Direction de l’accorder dans Rôles et permissions › Gestes réservés'];
  }
  return null;
}

const alerteDouble = (groupe) => {
  const qui = [...new Set(groupe.map((a) => (s(a.executant) === '' ? '—' : s(a.executant))))].join(' et ');
  return { code: 'DOUBLE_ADMINISTRATION', motif: s(groupe[0].libelle) + ' : le passage n° ' + groupe[0].rang + ' a été administré ' + groupe.length + ' fois (par ' + qui + '). Les deux administrations sont gardées.' };
};

/* La décision de la mère pour une écriture : { refus: [code,motif,geste]|null, ecrire, alertes:[{code,motif}], rejeu }. */
function decider({ collection, type, champs, actuel, maintenant, prescription, administrations }) {
  administrations = administrations || [];
  const metier = Object.assign({}, champs); delete metier[CHAMP_ROLE];
  const archivage = type === 'archiver' || s(metier.statut) === 'archive';

  if (collection === 'administrations') {
    if (type === 'creer' && !actuel) {
      const ecrire = {}; const alertes = [];
      if (prescription) {
        ecrire.versionExecutee = version(prescription);
        if (archivee(prescription)) {
          ecrire.executionApresAnnulation = true;
          alertes.push({ code: 'EXECUTION_APRES_ANNULATION', motif: s(metier.libelle) + ' : administré après l’annulation de la prescription ' + s(prescription.reference) + ' : l’annulation l’emporte, l’administration est gardée et signalée.' });
        }
      }
      const doubles = administrations.filter((a) => s(a.prescriptionId) === s(metier.prescriptionId) && String(a.ligneIndex) === String(metier.ligneIndex) && String(a.rang) === String(metier.rang) && !archivee(a));
      if (doubles.length) { ecrire.doubleAdministration = true; alertes.push(alerteDouble([...doubles, metier])); }
      return { refus: null, ecrire, alertes, rejeu: false };
    }
    if (archivage && !(actuel && archivee(actuel))) {
      return { refus: ['ACTE_IRREVERSIBLE', 'Une administration enregistrée ne se défait jamais (RG-14) : elle ne s’archive pas par un poste.', 'Signaler l’erreur à l’infirmier responsable : une correction se fait par une nouvelle écriture motivée'], ecrire: {}, alertes: [], rejeu: false };
    }
    const change = {};
    for (const [k, v] of Object.entries(metier)) if (!actuel || !egal(actuel[k], v)) change[k] = v;
    return { refus: null, ecrire: change, alertes: [], rejeu: Object.keys(change).length === 0 };
  }

  const etat = ETAT[collection];
  const contenu = CONTENU[collection] || [];
  const exec = EXEC[collection] || [];

  if (!actuel) {
    const ecrire = contenu.length ? { version: 1, versionLe: maintenant } : {};
    return { refus: null, ecrire, alertes: [], rejeu: false };
  }

  const ecrire = {}; const alertes = [];
  const annule = archivee(actuel);

  if (archivage && !annule && faitDe(collection, actuel)) {
    return { refus: ['ACTE_IRREVERSIBLE', (collection === 'soins' ? 'Ce soin est déjà réalisé (' : 'Cet ordre est déjà fait (') + execPar(collection, actuel) + ') : un acte fait ne se défait jamais (RG-14).', 'Signaler l’erreur à l’infirmier responsable : une correction se fait par une nouvelle écriture motivée'], ecrire: {}, alertes: [], rejeu: false };
  }

  const contenuModifie = {};
  for (const k of contenu) if (aKey(metier, k) && !egal(actuel[k], metier[k])) contenuModifie[k] = metier[k];
  let refus = null;
  if (Object.keys(contenuModifie).length && !annule) {
    const executee = collection === 'taches' ? s(actuel.statut) === 'fait' : administrations.some((a) => s(a.prescriptionId) === s(actuel.id) && !archivee(a));
    const precedent = {}; for (const k of Object.keys(contenuModifie)) precedent[k] = actuel[k];
    const v = version(actuel);
    if (executee) {
      refus = ['ORDRE_DEJA_EXECUTE', 'Cet ordre a déjà été exécuté (version ' + v + ') : l’exécution reste attachée à la version qu’elle a exécutée, elle ne se réécrit pas. La modification est gardée dans l’historique, sans effet.', 'Établir un nouvel ordre plutôt que de modifier celui-ci'];
      const deja = liste(actuel.versionsRefusees);
      if (!deja.some((x) => egal(x.champs, contenuModifie))) ecrire.versionsRefusees = [...deja, { sur: v, le: maintenant, champs: contenuModifie }];
    } else {
      ecrire.historique = [...liste(actuel.historique), { version: v, le: s(actuel.versionLe), remplaceeLe: maintenant, champs: precedent }];
      ecrire.version = v + 1;
      ecrire.versionLe = maintenant;
      Object.assign(ecrire, contenuModifie);
    }
  }

  for (const [k, val] of Object.entries(metier)) {
    if (contenu.includes(k)) continue;
    if (['version', 'versionLe', 'historique', 'versionsRefusees'].includes(k)) continue;
    if (egal(actuel[k], val)) continue;
    if (exec.includes(k)) continue;
    if (k === etat) {
      const ra = RANGS[collection][actuel[k]], rn = RANGS[collection][val];
      if (s(val) === 'archive') {
        if (!annule) { ecrire[k] = val; if (aKey(metier, 'statutAvantArchivage')) ecrire.statutAvantArchivage = metier.statutAvantArchivage; }
        continue;
      }
      if (annule) continue;
      if (ra !== undefined && rn !== undefined && rn <= ra) continue;
      ecrire[k] = val;
      continue;
    }
    if (k === 'statutAvantArchivage') continue;
    ecrire[k] = val;
  }

  const poseFait = FAIT[collection] !== undefined && s(metier[etat]) === FAIT[collection];
  if (poseFait && exec.length) {
    const entrant = {}; for (const k of exec) entrant[k] = metier[k];
    const par = s(metier[exec[1]]), le = s(metier[exec[0]]);
    if (annule) {
      for (const k of exec) if (aKey(metier, k) && s(actuel[k]) === '') ecrire[k] = metier[k];
      ecrire.executionApresAnnulation = true;
      alertes.push({ code: 'EXECUTION_APRES_ANNULATION', motif: 'Un ordre annulé a été exécuté après son annulation (' + (par === '' ? 'exécutant non dit' : par) + ') : l’annulation l’emporte, l’exécution est gardée et signalée.' });
    } else if (!faitDe(collection, actuel)) {
      for (const k of exec) if (aKey(metier, k)) ecrire[k] = metier[k];
      ecrire[etat] = FAIT[collection];
      if (contenu.length) ecrire.versionExecutee = version(actuel);
    } else {
      const parA = execPar(collection, actuel), leA = execLe(collection, actuel);
      const memeActe = parA === par && (le === '' || leA === '' || le === leA);
      if (!memeActe) {
        const entrantPlusTot = le !== '' && leA !== '' && le < leA;
        const perdant = entrantPlusTot ? { par: parA, le: leA } : { par, le };
        const retenu = entrantPlusTot ? par : parA;
        if (entrantPlusTot) for (const k of exec) if (entrant[k] !== undefined && entrant[k] !== null) ecrire[k] = entrant[k];
        const deja = liste(actuel.executionsEnConflit);
        if (!deja.some((x) => s(x.par) === perdant.par && s(x.le) === perdant.le)) {
          ecrire.executionsEnConflit = [...deja, { par: perdant.par, le: perdant.le, retenu }];
          alertes.push({ code: 'EXECUTION_EN_DOUBLE', motif: 'Cet acte a été marqué fait deux fois (' + perdant.par + ' et ' + retenu + ') : le premier est gardé, le second est noté.' });
        }
      }
    }
  } else if (exec.length) {
    for (const k of exec) if (aKey(metier, k) && s(actuel[k]) === '' && s(metier[k]) !== '') ecrire[k] = metier[k];
  }

  for (const k of Object.keys(ecrire)) if (egal(actuel[k], ecrire[k])) delete ecrire[k];
  return { refus, ecrire, alertes, rejeu: Object.keys(ecrire).length === 0 && refus === null };
}

/* Cette écriture relève-t-elle de l'hospitalisation qui voyage ? (ordre = tâche `acte` ; prescription d'un poste ≠ pièce du téléphone). */
function concerne(collection, champs, actuelData) {
  if (!COLLECTIONS.includes(collection)) return false;
  if (collection === 'taches') return s((champs && champs.type) || (actuelData && actuelData.type)) === 'acte';
  if (collection === 'prescriptions') return s(champs && champs.origine) !== 'mobile' && s(actuelData && actuelData.origine) !== 'mobile';
  return true;
}

module.exports = { COLLECTIONS, CHAMP_ROLE, ORIGINES, refusDroit, decider, concerne, peut };
