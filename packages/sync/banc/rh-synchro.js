'use strict';
/* MIROIR JS de `packages/domaine/lib/src/rh/rh_synchro.dart` (module RH, lot 6, 24/11/2026) pour la mère du banc : les AFFECTATIONS qui voyagent des postes (une fiche par version de lignée).
   Les règles sont celles des VECTEURS `packages/domaine/test/vecteurs/rh_synchro.json`, rejoués par `rh-synchro.test.js` : une seule expression, deux lecteurs. Rien n'est inventé ici. */
const fs = require('fs');
const path = require('path');

const VECTEURS = JSON.parse(fs.readFileSync(path.join(__dirname, '..', '..', 'domaine', 'test', 'vecteurs', 'rh_synchro.json'), 'utf8'));
const ORIGINES = VECTEURS.origines;

const COLLECTIONS = ['affectations'];
const CHAMP_ROLE = 'roleAuteur';
const GESTE_AFFECTER = 'rh_affecter_poste', GESTE_CLOTURER = 'rh_cloturer_affectation';
const IDENTITE = ['agentId', 'posteId', 'debut', 'type', 'lignee', 'version'];

const s = (v) => (v === undefined || v === null ? '' : String(v));
const jour = (v) => { const t = s(v).trim(); return t.length >= 10 ? t.slice(0, 10) : t; };
const egal = (a, b) => JSON.stringify(a === undefined ? null : a) === JSON.stringify(b === undefined ? null : b);
const version = (f) => (typeof f.version === 'number' ? Math.trunc(f.version) : (parseInt(s(f.version), 10) || 1));
const archivee = (f) => f.statut === 'archive';
const close = (f) => jour(f.fin) !== '';
const lignee = (f) => (s(f.lignee) === '' ? s(f.id) : s(f.lignee));
const liste = (v) => (Array.isArray(v) ? v.filter((x) => x && typeof x === 'object') : []);

function peut(role, geste, fichesRbac) {
  for (const f of fichesRbac || []) {
    if (f.role === role && f.statut !== 'archive' && f.droitsGestes && typeof f.droitsGestes[geste] === 'boolean') return f.droitsGestes[geste];
  }
  return (ORIGINES[geste] || []).includes(role);
}

const gesteDe = (champs) => (version(champs) > 1 && (close(champs) || archivee(champs)) ? GESTE_CLOTURER : GESTE_AFFECTER);

function refusDroit(champs, fichesRbac) {
  const role = s(champs[CHAMP_ROLE]).trim();
  if (!role) return ['ROLE_AUTEUR_ABSENT', 'L’affectation ne dit pas le rôle de son auteur : la mère ne peut pas relire le droit.', 'Mettre le poste à jour, puis refaire le geste'];
  const g = gesteDe(champs);
  if (!peut(role, g, fichesRbac)) return ['DROIT_AFFECTATION_REQUIS', 'Le rôle « ' + role + ' » ne détient pas le geste réservé « ' + g + ' » : l’affectation n’est pas écrite.', 'Demander à un rôle qui détient le geste, ou à la Direction de l’accorder dans Rôles et permissions › Gestes réservés'];
  return null;
}

function chevauche(a, b) {
  const d1 = jour(a.debut), f1 = jour(a.fin), d2 = jour(b.debut), f2 = jour(b.fin);
  if (!d1 || !d2) return false;
  return !((f1 && f1 < d2) || (f2 && d1 > f2));
}

function courantes(toutes) {
  const m = new Map();
  for (const a of toutes) { const c = m.get(lignee(a)); if (!c || version(a) >= version(c)) m.set(lignee(a), a); }
  return [...m.values()];
}

function decider({ type, champs, actuel, existantes, maintenant }) {
  const metier = Object.assign({}, champs); delete metier[CHAMP_ROLE];
  if (type === 'archiver') return { refus: ['AFFECTATION_IMMUABLE', 'Une affectation ne s’archive pas sur place : l’archivage est une nouvelle version de sa lignée.', 'Archiver l’affectation depuis l’écran « Affectation de poste » (une version archivée est ajoutée)'], ecrire: {}, alertes: [], rejeu: false };
  if (!actuel) {
    const ecrire = {}; const alertes = [];
    if (!archivee(metier)) {
      for (const a of courantes(existantes || [])) {
        if (lignee(a) === lignee(metier) || archivee(a)) continue;
        if (s(a.agentId) === s(metier.agentId) && s(a.posteId) === s(metier.posteId) && chevauche(a, metier)) {
          ecrire.conflitAffectation = { code: 'AFFECTATION_CHEVAUCHANTE', avec: lignee(a), le: maintenant };
          alertes.push({ code: 'AFFECTATION_CHEVAUCHANTE', message: 'Deux affectations du même agent au même poste se chevauchent (nées hors ligne sur deux postes) : la RH clôture ou archive l’une des deux. Rien n’est perdu.' });
          break;
        }
      }
    }
    return { refus: null, ecrire, alertes, rejeu: false };
  }
  const idChange = IDENTITE.filter((k) => Object.prototype.hasOwnProperty.call(metier, k) && !egal(actuel[k], metier[k]) && !(k === 'debut' && jour(actuel[k]) === jour(metier[k])));
  if (idChange.length) return { refus: ['AFFECTATION_IMMUABLE', 'Une version d’affectation ne change ni d’agent, ni de poste, ni de date de début, ni de type (' + idChange.join(', ') + ').', 'Ouvrir une nouvelle affectation, ou corriger par une nouvelle version'], ecrire: {}, alertes: [], rejeu: false };
  const differents = {};
  for (const [k, v] of Object.entries(metier)) if (k !== 'id' && k !== 'idSync' && !k.startsWith('_') && !egal(actuel[k], v)) differents[k] = v;
  if (!Object.keys(differents).length) return { refus: null, ecrire: {}, alertes: [], rejeu: true };
  if (version(actuel) <= 1) {
    const deja = liste(actuel.saisiesConcurrentes);
    if (deja.some((x) => egal(x.champs, differents))) return { refus: null, ecrire: {}, alertes: [], rejeu: true };
    return { refus: null, ecrire: { saisiesConcurrentes: [...deja, { le: maintenant, champs: differents }] }, alertes: [], rejeu: false };
  }
  const ecrire = Object.assign({}, differents); const alertes = [];
  const precedent = {}; for (const k of Object.keys(differents)) precedent[k] = actuel[k] === undefined ? null : actuel[k];
  if (close(actuel) && Object.prototype.hasOwnProperty.call(differents, 'fin') && !jour(differents.fin)) {
    delete ecrire.fin;
    alertes.push({ code: 'CLOTURE_MAINTENUE', message: 'Une version concurrente rouvrait une affectation close : la clôture est maintenue, la version concurrente est gardée en historique.' });
  }
  if (archivee(actuel) && Object.prototype.hasOwnProperty.call(differents, 'statut') && differents.statut !== 'archive') {
    delete ecrire.statut;
    alertes.push({ code: 'CLOTURE_MAINTENUE', message: 'Une version concurrente levait l’archivage d’une affectation : l’archivage est maintenu, la version concurrente est gardée en historique.' });
  }
  const entree = { remplaceeLe: maintenant, champs: precedent }; if (alertes.length) entree.versionRefusee = differents;
  ecrire.historique = [...liste(actuel.historique), entree];
  return { refus: null, ecrire, alertes, rejeu: false };
}

module.exports = { COLLECTIONS, CHAMP_ROLE, ORIGINES, refusDroit, decider, peut, gesteDe };
