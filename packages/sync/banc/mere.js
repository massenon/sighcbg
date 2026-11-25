'use strict';
/* =============================================================================
 * SIGH-CBG — BANC DE SYNCHRONISATION : le POSTE MÈRE (implémentation de référence)
 * -----------------------------------------------------------------------------
 * Ce fichier n'est PAS le produit : c'est l'exécutable de référence du protocole
 * décrit dans docs/specs/SPEC-protocole-synchronisation.md. Il sert à éprouver
 * l'architecture (coupures, rejeux, conflits, bail de stock, époque) avant d'écrire
 * le service Dart. Stockage : SQLite pour le banc ; la cible est PostgreSQL derrière
 * la même interface de transactions. Aucune dépendance.
 *
 * Lancement : node mere.js --port=9000 --db=mere.sqlite --admin=secret
 * ========================================================================== */
const fs = require('node:fs');
const path = require('node:path');
const http = require('node:http');
const crypto = require('node:crypto');
const { DatabaseSync } = require('node:sqlite');

const arg = (n, d) => { const a = process.argv.find((x) => x.startsWith('--' + n + '=')); return a ? a.split('=').slice(1).join('=') : d; };
const PORT = +arg('port', 0);
const DB = arg('db', ':memory:');
const ADMIN = arg('admin', 'admin-banc');
/* SURCHARGE de lancement (millisecondes) de la validité d'un code d'appairage : un banc d'essai qui éprouve l'expiration. Absente (production) : la durée est le RÉGLAGE de la mère, voir `validiteCodeMs`. */
const CODE_TTL_ARG = arg('code-ttl', '') === '' ? null : +arg('code-ttl', '');
const JETON_TTL = +arg('jeton-ttl', 24 * 3600 * 1000);
const CLINIQUE = 'BAGUIDI'; // la même phrase que IdentiteClinique.confirmationReinit (Dart)
const DERIVE_MAX_MS = 2 * 60 * 1000;
const RELAIS = arg('relais', ''); const SECRET_RELAIS = arg('secret-relais', 'secret-mere');
const FICHIERS = arg('fichiers', ''); const DOSSIER_SAUV = arg('sauvegardes', 'sauvegardes');
const RESTAURER = arg('restaurer', '0') === '1'; const CLE_ARG = arg('cle', '');

/* Une famille par collection (PRD §8) : A fiche descriptive · B journal · C pièce
   émise · D agrégat à invariant · R référentiel (la mère seule écrit). */
const FAMILLES = {
  patients: 'A', rendezvous: 'A',
  /* les FICHES des scans (courriers, documents du dossier patient) et leur registre par empreinte : des fiches descriptives ; le FICHIER reste chez la mère (voir fichiers-ref.js) */
  courriers: 'A', documentsPatient: 'A', fichiers: 'A',
  /* LES ÉLÉMENTS DE RÉFÉRENCE (23/11/2026) : allergies, antécédents, natures de visite (A, fiches descriptives) ; miroir de `sync_dart/lib/src/mere.dart`. */
  elementsReference: 'A',
  /* Lot OCR-C : les LECTURES du texte des scans (lecture machine, correction signée d'une personne) : ajout seul, identité commune, jamais vers un téléphone. Le RÉGLAGE de la lecture est un
     référentiel (R : la mère seule l'écrit, les fileuls le reçoivent). La file de lecture (`fileOcr`) reste locale au poste. */
  lecturesOcr: 'B', reglagesOcr: 'R',
  /* LOT 2 : le référentiel de numérotation des pièces (une fiche par version datée de série) : la mère seule l'écrit, un fileul dépose (validationsDeposees). */
  seriesNumerotation: 'R',
  /* La liasse déposée et le classeur de baseline (documents IMPORTÉS, une fiche par dépôt) : la mère les écrit, les fileuls les reçoivent. */
  documentsFiscaux: 'R',
  constantes: 'B', notes: 'B',
  cpn: 'B', cpon: 'B', surveillances: 'B', orientations: 'B', /* suite du mobile (E1650 à E1660) */
  factures: 'C', prescriptions: 'C',
  stock: 'D',
  tarifs: 'R', chambres: 'R', produits: 'R', transcriptions: 'B',
  /* L0 : les paramètres versionnés par date (R : la mère seule écrit, une fiche = une version immuable) et leurs usages par les pièces (B : ajout seul). */
  parametres: 'R', usagesParametres: 'B',
  /* Lot T6 : le référentiel de prix unique (versions immuables, R) et les demandes de prix d'un fileul (A : le fileul dépose, la mère complète du verdict). */
  versionsTarif: 'R', propositionsTarif: 'A',
  /* T13 : la couverture d'assurance datée suit les fiches patient (A) ; miroir de `sync_dart/lib/src/mere.dart`. */
  couverturesAssurance: 'A',
  /* Les DROITS (10/11/2026) : la fiche de chaque rôle et les activités fermées sont de la configuration (R : la mère seule écrit, les fileuls reçoivent) ; les
     DÉCISIONS de droits sont une fiche descriptive (A) qu'un poste habilité dépose à la mère, qui la juge, l'applique à `rbac` et marque l'issue sur la même fiche. */
  rbac: 'R', modulesActifs: 'R', decisionsDroits: 'A',
  /* CONTINUITÉ DES VALIDATIONS (15/11/2026) : la validation d'un référentiel déposée par un fileul ; la mère l'applique sous le rôle de l'auteur et écrit le verdict sur la même fiche. Miroir de `mere.dart`. */
  validationsDeposees: 'A',
  /* SATISFACTION EN LIGNE (16/11/2026) : les liens de partage d'une enquête et les réponses (guichet ou relevées du relais et déchiffrées par la mère), fiches descriptives (A). Miroir de `mere.dart`. */
  jetonsEnquete: 'A', reponsesEnquetes: 'A',
  /* Lot IMP-C (Direction, 12/11/2026) : la DEMANDE D'IMPORT d'un fileul. Il écrit chez lui ET dépose cette fiche ; la mère rejoue l'analyse sous le rôle de l'auteur et complète la MÊME
     fiche de son verdict. Famille A, champ à champ, dans les deux sens ; le verdict n'est écrit que par la mère ; jamais vers un téléphone. */
  demandesImport: 'A',
  /* Lot IMP-E : le stock que le pont du poste synchronise comme la mère Dart (`sync_dart/lib/src/mere.dart`) : les lots et les mouvements sont des fiches descriptives (A, une identité par fiche,
     jamais dédoublée), les variations de stock sont des fiches AJOUTÉES (une par variation, jamais modifiées : `fiche_existe` à la seconde création du même identifiant). */
  lots: 'A', mouvements: 'A', deltasCompteurs: 'A',
  /* Décision du 14/11/2026 : les PRESTATAIRES externes (jeu d'import « direct et demande », comme les natures de facture) sont de la configuration : la mère seule écrit, les fileuls reçoivent. */
  prestataires: 'R',
  /* MODULE RH, lot 3 (24/11/2026) : les lignes de rémunération et les versions de la grille salariale sont de la configuration : la mère seule écrit, les fileuls reçoivent (un fileul les DÉPOSE,
     genre `rh_remuneration`) ; jamais vers un téléphone (MOBILE_JAMAIS). Lot 6 (24/11/2026) : les AFFECTATIONS (une fiche par version de lignée) suivent le dossier du personnel vers la mère :
     famille A, la mère relit le droit puis applique `decider` de `rh-synchro.js` (miroir du domaine, mêmes vecteurs). */
  affectations: 'A', lignesRemuneration: 'R', grillesSalariales: 'R',
  /* CIRCUITS D'ACHAT (16/11/2026) : miroir de `sync_dart/lib/src/mere.dart` — fiches complétées par plusieurs postes, état protégé (voir `refusCircuitAchat`). */
  besoins: 'A', commandes: 'A',
  /* Q26 (16/11/2026) : budgets et immobilisations rejoignent la synchronisation (famille A) ; miroir de `mere.dart`. Jamais vers un téléphone (donnée financière, RG-13). */
  budgets: 'A', immobilisations: 'A',
  /* LES VERSEMENTS (20/11/2026, §13) : lignes de journal (B, ajout seul), jamais vers un téléphone ; miroir de `sync_dart/lib/src/mere.dart`. */
  versements: 'B',
  /* LE RAPPROCHEMENT MOBILE MONEY (23/11/2026) : lignes de journal (B, ajout seul), jamais vers un téléphone ; miroir de `sync_dart/lib/src/mere.dart`. */
  rapprochementsVersement: 'B',
  /* L'INSTANTANÉ DATÉ DU STOCK (23/11/2026) : une fiche par jour figée par la mère (B, ajout seul), jamais vers un téléphone ; miroir de `sync_dart/lib/src/mere.dart`. */
  instantanesStock: 'B',
  /* LES MODÈLES DE RAPPORTS (23/11/2026) : versions immuables et datées (B, ajout seul), jamais vers un téléphone ; miroir de `sync_dart/lib/src/mere.dart`. */
  modelesRapports: 'B',
  /* LA CAISSE PAR SESSIONS (23/11/2026) : sessions et bons de retour (A), mouvements de caisse (B, ajout seul), jamais vers un téléphone ; miroir de `sync_dart/lib/src/mere.dart`. */
  sessionsCaisse: 'A', bonsRetour: 'A', mouvementsCaisse: 'B',
  // Programmation du bloc (23/11/2026) : fiches descriptives (A), jamais vers un téléphone.
  sallesBloc: 'A', interventionsBloc: 'A', consentementsBloc: 'A', textesConsentementBloc: 'A',
  /* L'HOSPITALISATION DES FILEULS (23/11/2026) : miroir de mere.dart. Soins, ordres (`taches` de type `acte`), administrations en famille A ; les prescriptions (C) reçoivent aussi celles des postes. La mère applique `decider` de `hos-fusion.js`. */
  soins: 'A', taches: 'A', administrations: 'A',
  /* PLANNING INDIVIDUEL (16/11/2026) : une version de régime individuel est immuable et datée (B, ajout seul), jamais vers un téléphone (honoraire de l'agent). Miroir de `mere.dart`. */
  regimesIndividuels: 'B',
  /* PLANNING PERSONNALISÉ (AW, 23/11/2026) : une version du modèle d'un agent est immuable et datée (B, ajout seul), jamais vers un téléphone ; miroir de `sync_dart/lib/src/mere.dart`. */
  planningsPersonnalises: 'B',
  /* PLAN DE TRAVAIL ANNUEL (lot PTA, 17/11/2026) : actions, en-têtes de plan et trois référentiels administrables, fiches descriptives (A). Miroir de `mere.dart` ; l'adoption et la clôture
     ne s'écrivent que par le dépôt du détenteur du geste (voir `refusPlanTravail`), jamais vers un téléphone (une action porte un budget). */
  planAnnuel: 'A', plansTravail: 'A', ptaAxes: 'A', ptaEtats: 'A', ptaFinancements: 'A',
  /* LE PLANNING À TRAVERS LES POSTES (17/11/2026, décision 12) : vacations, propositions, congés, ordres de mission et présences, fiches descriptives (A) ; miroir de `mere.dart`.
     `presences` était poussée par le pont mais absente de la table : refusée `collection_inconnue`. La validation se dépose (genre `planning_rh`) ; jamais vers un téléphone. */
  planning: 'A', propositionsPlanning: 'A', conges: 'A', missions: 'A', presences: 'A',
  /* LA FACTURE À UNE ENTREPRISE (17/11/2026, point 2) : la pièce émise et son avoir, fiches d'identité commune lues par tous les postes (A) ; l'ÉMISSION reste à la mère (refus nommé à un poste,
     `refusEcritureFactureTiers`), un fileul dépose une demande (`validationsDeposees`, genre `facture_tiers`) ; jamais vers un téléphone. Miroir de `mere.dart`. */
  facturesTiers: 'A', avoirsTiers: 'A',
  /* 23/11/2026 (BE 4, 7, 8, 12) : fiche du tiers, règlement reçu et lettrage, fiches d'identité commune (A) ; la pièce née des LIGNES s'écrit sur le poste émetteur sous un numéro PROVISOIRE que la mère remplace par le rang
     DÉFINITIF à la création ; l'avoir d'un tiers est dans `avoirs`, qui ne part plus vers un téléphone. Miroir de `mere.dart`. */
  tiersPayeurs: 'A', reglementsTiers: 'A', lettragesTiers: 'A',
  /* LES FICHES D'AIDE DE L'ASSISTANT (17/11/2026) : fiches descriptives écrites depuis n'importe quel poste (A) ; la VALIDATION ne s'écrit que par la mère : un fileul la DÉPOSE (`validationsDeposees`, genre
     `fiche_aide_valider`, 18/11/2026) et la mère l'applique ; une fiche validée ne se réécrit pas (`refusEcritureFicheAide`) ; jamais vers un téléphone. Miroir de `mere.dart`. */
  fichesAide: 'A',
};
/* Miroir de `packages/domaine/lib/src/assistant/fiches_aide.dart` (`refusEcritureFicheAide`) : la mère REFAIT le contrôle d'une fiche d'aide écrite par un poste. */
const FICHE_AIDE_CHAMPS_VALIDATION = ['validateurId', 'validePar', 'valideLe', 'professionnel', 'professionnelLe'];
const FICHE_AIDE_CHAMPS_CONTENU = ['type', 'titre', 'motsCles', 'roles', 'ecrans', 'etapes', 'definition', 'domainePro', 'questionAttendue', 'remplace'];
/* LA VALIDATION LIVRÉE DE LA DIRECTION (25/11/2026) : posée à l'identique par chaque poste au chargement des fiches rédigées (Q4, Q29, Q58, Q64, Q68, Q80, Q84, Q94, Q99 : toutes, décision du 25/11/2026, suite), validateur « Direction »,
   date du 25/11/2026, auteur = la rédaction livrée. Miroir de `estValidationLivreeDirection` (domaine). */
const FICHES_AIDE_VALIDEES_DIRECTION = [4, 29, 58, 64, 68, 80, 84, 94, 99];
function estValidationLivreeDirection(champs, actuelle) {
  const v = (k) => (Object.prototype.hasOwnProperty.call(champs, k) ? champs[k] : actuelle ? actuelle[k] : undefined);
  const plein = (x) => x != null && String(x).trim() !== '';
  if (String(v('validateurId')) !== 'validation-livree-direction' || String(v('validePar')) !== 'Direction' || String(v('valideLe')) !== '2026-11-25') return false;
  if (String(v('statut')) !== 'validee' || String(v('auteurId')) !== 'redaction-livree') return false;
  if (plein(v('professionnel')) || plein(v('professionnelLe'))) return false; // le domaine pro (Q94) ne bloque plus (25/11/2026, suite)
  return FICHES_AIDE_VALIDEES_DIRECTION.some((n) => String(n) === String(v('questionAttendue')));
}
function refusFicheAideEcriture(type, champs, actuelle) {
  const change = (k) => Object.prototype.hasOwnProperty.call(champs, k) && champs[k] != null && String(champs[k]) !== String(actuelle ? actuelle[k] : undefined);
  const validation = FICHE_AIDE_CHAMPS_VALIDATION.some(change) || (champs.statut === 'validee' && !(actuelle && actuelle.statut === 'validee'));
  const livree = validation && estValidationLivreeDirection(champs, actuelle) && (!actuelle || !FICHE_AIDE_CHAMPS_CONTENU.some(change));
  if (validation && !livree) return ['validation_reservee_mere', 'La validation d’une fiche d’aide ne s’écrit pas depuis un poste rattaché : elle se dépose, et la mère la rejoue (elle seule écrit la validation, après avoir vérifié le geste réservé et que l’auteur n’est pas le validateur).', 'Utiliser « Valider » : la demande est transmise à la mère, qui répond sur la fiche.'];
  if (type === 'creer' && champs.statut != null && champs.statut !== 'proposee' && !livree) return ['validation_reservee_mere', 'Une fiche naît « proposée » : seule la mère l’écrit validée, sur une demande de validation déposée.', 'Écrire la fiche, puis demander sa validation.'];
  if (actuelle && actuelle.statut === 'validee' && FICHE_AIDE_CHAMPS_CONTENU.some(change)) return ['fiche_validee', 'Une fiche validée ne se réécrit pas : ce que la Direction a relu est ce que l’assistant cite.', 'La réviser : une fiche nouvelle la remplacera quand elle sera validée à son tour.'];
  return null;
}
/* Miroir de `packages/domaine/lib/src/mecef/facture_tiers_synchro.dart` (`refusEcritureFactureTiers`) : la pièce née du RELEVÉ de M9 et l'ancienne collection d'avoirs ne s'écrivent que sur la mère ; la pièce née des LIGNES
   (origine `lignes`) s'écrit sur le poste émetteur, seul le numéro MECeF du boîtier lui est refusé ; tiers, règlements et lettrages s'écrivent sur tout poste. */
const FACTURES_TIERS_COLLECTIONS = ['facturesTiers', 'tiersPayeurs', 'reglementsTiers', 'lettragesTiers', 'avoirsTiers'];
const TIERS_LIBRES = ['tiersPayeurs', 'reglementsTiers', 'lettragesTiers'];
function refusFactureTiersEcriture(collection, mere, champs, actuelle) {
  if (mere || !FACTURES_TIERS_COLLECTIONS.includes(collection)) return null;
  if (TIERS_LIBRES.includes(collection)) return null;
  if (collection === 'facturesTiers') {
    const origine = (champs && champs.origine) || (actuelle && actuelle.origine);
    if (origine === 'lignes') {
      if (champs && champs.numeroMecef != null && String(champs.numeroMecef) !== '' && champs.numeroMecef !== (actuelle && actuelle.numeroMecef)) {
        return ['emission_reservee_mere', 'Le numéro MECeF d’une facture à un tiers est posé par le boîtier de la mère : un poste ne le certifie pas.', 'Laisser la mère transmettre la pièce au dispositif fiscal.'];
      }
      return null;
    }
  }
  return ['emission_reservee_mere', 'Une facture à une entreprise née du relevé de M9 ne s’écrit que sur le poste mère : elle seule tient la numérotation et la normalisation fiscale.', 'Déposer une demande (« Émettre une facture à une entreprise ») : la mère l’applique sous votre rôle.'];
}
/* Miroir de `packages/domaine/lib/src/comptabilite/tiers_payeurs.dart` (`tiersNumeroProvisoire`, `tiersNumeroDefinitifDe`, `tiersRefusRejeu`). Le format du rang définitif est celui de la série `caisse.factures-tiers` (préfixe FT, année, 4 chiffres). */
const TIERS_CHAMPS_FIGES = ['tiersCode', 'tiersVersionId', 'tiersVersion', 'tiersNom', 'acheteurIfu', 'acheteurNom', 'tiersAdresse', 'delaiPaiementJours', 'date', 'lignes', 'base', 'montantHT', 'tva', 'montantTTC', 'aibDecision', 'aibTaux', 'aibMontant', 'netAPayer', 'montantDu', 'modeMontantDu', 'partPatientRestante', 'sourcesCle', 'patients'];
const tiersNumeroProvisoire = (n) => /^[A-Z]+-\d{4}-PROV-/.test(String(n == null ? '' : n));
function tiersNumeroDefinitifDe(provisoire, numeros) {
  const m = /^([A-Z]+)-(\d{4})-PROV-/.exec(String(provisoire));
  if (!m) return null;
  let max = 0;
  for (const n of numeros) { const d = new RegExp('^' + m[1] + '-' + m[2] + '-(\\d+)$').exec(String(n == null ? '' : n)); if (d && +d[1] > max) max = +d[1]; }
  return m[1] + '-' + m[2] + '-' + String(max + 1).padStart(4, '0');
}
function tiersRefusRejeu(avant, apres) {
  if (!avant || avant.statut !== 'actif' || avant.origine !== 'lignes') return null;
  const j = (o) => (o === null || o === undefined ? '' : (typeof o === 'object' ? JSON.stringify(o) : String(o)));
  for (const k of TIERS_CHAMPS_FIGES) if (Object.prototype.hasOwnProperty.call(avant, k) && j(avant[k]) !== j(apres[k])) {
    return ['FACTURE_TIERS_FIGEE', 'La facture à un tiers ' + j(avant.numero) + ' est émise : le champ « ' + k + ' » ne se réécrit jamais (une pièce émise se corrige par un avoir).', 'Émettre un avoir, puis refaire la facture.'];
  }
  const na = j(avant.numero), nb = j(apres.numero);
  if (na !== nb) {
    const an = /^[A-Z]+-(\d{4})-/.exec(na);
    const ok = tiersNumeroProvisoire(na) && !tiersNumeroProvisoire(nb) && an && new RegExp('^[A-Z]+-' + an[1] + '-\\d+$').test(nb);
    if (!ok) return ['FACTURE_TIERS_NUMERO_FIGE', 'Le numéro ' + na + ' est posé : seul le rang définitif de la mère remplace un numéro provisoire.', 'Laisser le numéro tel que la mère l’a attribué.'];
  }
  if (j(avant.numeroMecef) !== '' && j(avant.numeroMecef) !== j(apres.numeroMecef)) return ['FACTURE_TIERS_NUMERO_MECEF_FIGE', 'Un numéro MECeF posé ne se réécrit jamais.', 'Laisser le numéro tel que l’appareil l’a rendu.'];
  return null;
}
/* Miroir de `packages/domaine/lib/src/rh/planning_synchro.dart` (`refusPlanningRh`) : la mère REFAIT le contrôle d'une pièce du planning écrite par un poste (jamais validée par lui, une validation
   ne se défait pas, une vacation validée ne se réécrit pas). */
const PLANNING_COLLECTIONS = ['planning', 'propositionsPlanning', 'conges', 'missions', 'presences'];
const PLANNING_PIECES = ['presences', 'conges', 'missions'];
const RANG_PIECE = { a_valider: 0, valide_surveillant: 1, valide: 2, refuse: 2 };
const ETATS_PIECE_RESERVES = ['valide_surveillant', 'valide', 'refuse'];
const CHAMPS_DECISION_PIECE = ['validePar', 'valideLe', 'motifRefus', 'refuseePar', 'refuseeLe', 'valideePar', 'valideeLe'];
const CHAMPS_DECISION_PROPOSITION = ['tranchePar', 'trancheLe', 'appliquees', 'motifRefus', 'motifValidation'];
const CHAMPS_PROGRAMME_VACATION = ['date', 'employeId', 'type', 'employe', 'fonction', 'service'];
const RANG_PROPOSITION = { proposee: 0, annulee: 1, validee: 2, refusee: 2 };
const sP = (v) => (v == null ? '' : String(v));
const videP = (v) => v == null || v === '' || (Array.isArray(v) && v.length === 0);
const memeP = (a, b) => JSON.stringify(a === undefined ? null : a) === JSON.stringify(b === undefined ? null : b);
function etatPiece(collection, rec) {
  const e = sP(rec.validationEtat);
  if (e) return e;
  if (collection === 'conges') { const s = sP(rec.statutConge); return s === 'en_attente' ? 'a_valider' : (s === 'refuse' ? 'refuse' : 'valide'); }
  if (collection === 'missions') { const s = sP(rec.statutMission); return (s === 'a_valider' || s === 'projet') ? 'a_valider' : (s === 'refusee' ? 'refuse' : 'valide'); }
  return 'valide';
}
const vacationValidee = (v) => { const e = sP(v.validationEtat); return e === '' || e === 'validee'; };
function refusPlanningRh(collection, type, champs, actuelle) {
  if (!PLANNING_COLLECTIONS.includes(collection)) return null;
  const creation = type === 'creer';
  const reserve = (quoi) => ['validation_reservee', quoi + ' : la décision ne s’écrit pas par un poste, elle se DÉPOSE depuis le poste du validateur et la mère l’applique sous son rôle, ses contrôles refaits.', 'Déposer la décision depuis l’écran du circuit'];
  const champReserve = (k) => ['champ_reserve', 'Le champ « ' + k + ' » est la trace d’une décision : il n’est écrit que par la mère, à l’application du dépôt du validateur.', 'Déposer la décision depuis l’écran du circuit'];
  const has = (o, k) => Object.prototype.hasOwnProperty.call(o, k);
  if (PLANNING_PIECES.includes(collection)) {
    const nouveau = champs.validationEtat;
    const courant = actuelle ? etatPiece(collection, actuelle) : 'a_valider';
    if (creation) {
      if (nouveau != null && String(nouveau) !== 'a_valider' && String(nouveau) !== '') return reserve('Une pièce ne naît pas déjà « ' + nouveau + ' »');
      if (collection === 'conges' && champs.statutConge != null && String(champs.statutConge) !== 'en_attente') return reserve('Une demande de congé ne naît pas déjà « ' + champs.statutConge + ' »');
      if (collection === 'missions' && champs.statutMission != null && !['a_valider', 'projet'].includes(String(champs.statutMission))) return reserve('Un ordre de mission ne naît pas déjà « ' + champs.statutMission + ' »');
    } else if (nouveau != null && String(nouveau) !== courant) {
      const rn = RANG_PIECE[String(nouveau)], rc = RANG_PIECE[courant];
      if (rn === undefined) return ['etat_inconnu', 'État de validation inconnu : ' + nouveau + '.', 'Choisir a_valider, valide_surveillant, valide ou refuse'];
      if (rc !== undefined && rn < rc) return ['validation_defaite', 'Une validation ne se défait pas : la pièce est « ' + courant + ' », elle ne repasse pas à « ' + nouveau + ' ».', 'Faire une nouvelle demande plutôt que de défaire la décision'];
      if (ETATS_PIECE_RESERVES.includes(String(nouveau))) return reserve('L’état « ' + nouveau + ' »');
    }
    if (collection === 'conges' && !creation && champs.statutConge != null && ['valide', 'refuse'].includes(String(champs.statutConge)) && sP(actuelle && actuelle.statutConge) !== String(champs.statutConge)) return reserve('Le statut « ' + champs.statutConge + ' » du congé');
    if (collection === 'missions' && !creation && champs.statutMission != null && ['validee', 'refusee'].includes(String(champs.statutMission)) && sP(actuelle && actuelle.statutMission) !== String(champs.statutMission)) return reserve('Le statut « ' + champs.statutMission + ' » de l’ordre de mission');
    for (const k of CHAMPS_DECISION_PIECE) if (has(champs, k) && !videP(champs[k]) && (creation || !memeP(champs[k], actuelle && actuelle[k]))) return champReserve(k);
    if (collection === 'presences' && !creation && actuelle && actuelle.validationEtat === 'valide') {
      const apres = { ...actuelle, ...champs };
      const v = (o, k) => (o[k] == null ? '' : String(o[k]));
      const change = ['etat', 'date', 'employeId', 'heureArrivee', 'heureDepart', 'motifCode'].some((k) => v(actuelle, k) !== v(apres, k));
      const regularise = ((apres.regularisations || []).length) > ((actuelle.regularisations || []).length);
      if (change && !regularise) return ['presence_validee', 'Un pointage validé ne se modifie pas directement : il se régularise (motif, date et auteur consignés).', 'Régulariser le pointage depuis l’écran des présences'];
    }
    return null;
  }
  if (collection === 'propositionsPlanning') {
    const nouveau = champs.etat;
    const courant = actuelle ? sP(actuelle.etat) : 'proposee';
    if (creation) {
      if (nouveau != null && String(nouveau) !== 'proposee') return reserve('Une proposition ne naît pas déjà « ' + nouveau + ' »');
    } else if (nouveau != null && String(nouveau) !== courant) {
      const rn = RANG_PROPOSITION[String(nouveau)], rc = RANG_PROPOSITION[courant];
      if (rn === undefined) return ['etat_inconnu', 'État de proposition inconnu : ' + nouveau + '.', 'Choisir proposee, validee, refusee ou annulee'];
      if (rc !== undefined && rn < rc) return ['etat_regressif', 'Une proposition tranchée ne recule pas : elle est « ' + courant + ' », elle ne repasse pas à « ' + nouveau + ' ».', 'Faire une nouvelle proposition'];
      if (String(nouveau) === 'validee' || String(nouveau) === 'refusee') return reserve('L’état « ' + nouveau + ' » d’une proposition');
    }
    for (const k of CHAMPS_DECISION_PROPOSITION) if (has(champs, k) && !videP(champs[k]) && (creation || !memeP(champs[k], actuelle && actuelle[k]))) return champReserve(k);
    return null;
  }
  const etat = champs.validationEtat;
  if (creation) {
    if (etat == null || String(etat) !== 'a_valider') return reserve('Une vacation ne naît pas validée (état « ' + (videP(etat) ? 'absent' : etat) + ' »)');
    for (const k of ['validePar', 'valideLe']) if (!videP(champs[k])) return champReserve(k);
    return null;
  }
  const validee = !!actuelle && vacationValidee(actuelle);
  if (etat != null && String(etat) !== sP(actuelle && actuelle.validationEtat)) {
    if (String(etat) === 'a_valider' && validee) return ['validation_defaite', 'Une validation ne se défait pas : la vacation est validée, elle ne repasse pas « à valider ».', 'Retirer la vacation (dépôt) plutôt que de défaire la décision'];
    if (String(etat) === 'validee' || String(etat) === '') return reserve('L’état « validée » d’une vacation');
  }
  for (const k of ['validePar', 'valideLe']) if (has(champs, k) && !videP(champs[k]) && !memeP(champs[k], actuelle && actuelle[k])) return champReserve(k);
  if (validee) {
    for (const k of CHAMPS_PROGRAMME_VACATION) if (has(champs, k) && !memeP(champs[k], actuelle[k])) return ['vacation_validee', 'Une vacation validée ne se réécrit pas (« ' + k + ' ») : le remplacement se DÉPOSE depuis le poste du validateur, la mère le contrôle et l’applique.', 'Déposer le remplacement, ou proposer la modification'];
    if (sP(champs.statut) === 'archive' && sP(actuelle.statut) !== 'archive') return ['vacation_validee', 'Une vacation validée ne se retire pas par un poste : le retrait se DÉPOSE depuis le poste du validateur, la mère l’applique.', 'Déposer le retrait'];
  }
  return null;
}
/* Miroir de `packages/domaine/lib/src/achats/circuit_synchro.dart` (`refusCircuitAchat`) : la mère REFAIT le contrôle de l'état d'un bon écrit par un poste. */
const RANG_BESOIN = { brouillon: 0, soumis: 1, controle_stock: 2, validation_da: 3, accorde: 4, rejete: 4, complement: 4, prepare: 5, livre: 6, distribue: 6, cloture: 7 };
const RANG_COMMANDE = { brouillon: 0, attente_validation: 1, validee: 2, transmise: 3, livree: 4, soldee: 5 };
const CIRCUIT = {
  besoins: { champ: 'etape', rang: RANG_BESOIN, reserves: ['accorde', 'rejete', 'complement'], aval: ['prepare', 'livre', 'distribue', 'cloture'], detenu: ['accorde', 'prepare', 'livre', 'distribue', 'cloture'], maxCreation: 3, quoi: 'un bon de besoins' },
  commandes: { champ: 'statutCommande', rang: RANG_COMMANDE, reserves: ['validee'], aval: ['transmise', 'livree', 'soldee'], detenu: ['validee', 'transmise', 'livree', 'soldee'], maxCreation: 1, quoi: 'une commande' },
};
function refusCircuitAchat(collection, type, champs, etatActuel) {
  const c = CIRCUIT[collection];
  if (!c) return null;
  const nouveau = champs[c.champ];
  if (type === 'creer') {
    if (nouveau == null) return null;
    const r = c.rang[nouveau];
    if (r === undefined) return ['etat_inconnu', 'État inconnu : ' + nouveau + '.', 'Choisir un état du circuit'];
    if (r > c.maxCreation) return ['arbitrage_requis', 'Un poste ne crée pas ' + c.quoi + ' déjà décidé (« ' + nouveau + ' ») : l’arbitrage ne s’écrit que par le dépôt du validateur, appliqué par la mère.', 'Créer le bon, puis le soumettre à l’arbitrage'];
    return null;
  }
  if (nouveau == null || String(nouveau) === String(etatActuel)) return null;
  const rn = c.rang[nouveau], ra = c.rang[etatActuel];
  if (rn === undefined) return ['etat_inconnu', 'État inconnu : ' + nouveau + '.', 'Choisir un état du circuit'];
  if (ra !== undefined && rn < ra) return ['etat_regressif', c.quoi + ' ne revient jamais en arrière : il est « ' + etatActuel + ' », il ne repasse pas à « ' + nouveau + ' ».', 'Établir un nouveau bon plutôt que de faire reculer celui-ci'];
  if (c.reserves.includes(nouveau)) return ['arbitrage_reserve', 'L’état « ' + nouveau + ' » est le fait du validateur : il se DÉPOSE depuis son poste et la mère l’applique sous son rôle ; un poste ne l’écrit pas lui-même.', 'Déposer l’arbitrage depuis l’écran du circuit'];
  if (c.aval.includes(nouveau) && !c.detenu.includes(etatActuel)) return ['arbitrage_requis', 'L’état « ' + nouveau + ' » suppose l’arbitrage, que la mère ne détient pas encore (état actuel : « ' + etatActuel + ' »).', 'Attendre la confirmation de la mère, puis reprendre'];
  return null;
}
/* Miroir de `packages/domaine/lib/src/administration/pta.dart` (`refusPlanTravail`, `refusActionPta`) : la mère REFAIT le contrôle d'un en-tête de plan et d'une action écrits par un poste. */
const RANG_PLAN = { brouillon: 0, soumis: 1, adopte: 2, execution: 3, cloture: 4, remplace: 5 };
const LIBELLE_PLAN = { brouillon: 'Brouillon', soumis: 'Soumis à l’adoption', adopte: 'Adopté', execution: 'En exécution', cloture: 'Clôturé', remplace: 'Remplacé par une révision' };
const PLAN_RESERVES = ['adopte', 'cloture', 'remplace'];
const PLAN_FIGES = ['adopte', 'execution', 'cloture', 'remplace'];
const PLAN_CHAMPS_RESERVES = ['adopteLe', 'adoptePar', 'adopteRole', 'motifAdoption', 'renvoyeLe', 'renvoyePar', 'motifRenvoi', 'clotureLe', 'cloturePar', 'bilan', 'remplaceLe', 'remplaceParVersion'];
const PTA_CHAMPS_PROGRAMME = ['action', 'axe', 'objectif', 'resultatAttendu', 'indicateur', 'valeurDepart', 'cibleValeur', 'cibleUnite', 'calendrier', 'debut', 'fin',
  'responsableType', 'responsableId', 'responsable', 'service', 'partenaires', 'budgetPrevu', 'sourceFinancement', 'budgetReference', 'avancementMode', 'exercice', 'planVersion', 'reference'];
const libPlan = (e) => LIBELLE_PLAN[e] || String(e);
function refusPlanTravail(type, champs, etatActuel) {
  for (const k of PLAN_CHAMPS_RESERVES) if (Object.prototype.hasOwnProperty.call(champs, k)) return ['champ_reserve', 'Le champ « ' + k + ' » d’un plan de travail n’est écrit que par la décision réservée, appliquée par la mère.', 'Déposer la décision depuis l’écran du plan'];
  const nouveau = champs.etat;
  if (type === 'creer') {
    if (nouveau == null || nouveau === 'brouillon' || nouveau === 'soumis') return null;
    return ['adoption_requise', 'Un poste ne crée pas un plan déjà « ' + libPlan(nouveau) + ' » : l’adoption ne s’écrit que par le dépôt du détenteur du geste, appliqué par la mère.', 'Créer le plan en brouillon, puis le soumettre'];
  }
  if (nouveau == null || String(nouveau) === String(etatActuel)) return null;
  const rn = RANG_PLAN[nouveau], ra = RANG_PLAN[etatActuel];
  if (rn === undefined) return ['etat_inconnu', 'État de plan inconnu : ' + nouveau + '.', 'Choisir un état du cycle'];
  if (PLAN_RESERVES.includes(String(nouveau))) return ['adoption_reservee', 'L’état « ' + libPlan(nouveau) + ' » est le fait du détenteur du geste : il se DÉPOSE depuis son poste et la mère l’applique sous son rôle.', 'Déposer la décision depuis l’écran du plan'];
  if (ra !== undefined && rn < ra && !(String(etatActuel) === 'soumis' && nouveau === 'brouillon')) return ['etat_regressif', 'Le plan ne revient jamais en arrière : il est « ' + libPlan(etatActuel) + ' », il ne repasse pas « ' + libPlan(nouveau) + ' ».', 'Réviser le plan (nouvelle version)'];
  if (nouveau === 'execution' && String(etatActuel) !== 'adopte') return ['adoption_requise', 'Mettre en exécution suppose l’adoption, que la mère ne détient pas (état actuel : « ' + libPlan(etatActuel) + ' »).', 'Attendre la confirmation de la mère, puis reprendre'];
  return null;
}
/* L'en-tête que la mère détient pour (exercice, version) : le plus avancé dans le cycle, puis le plus ancien (même choix que `ptaPlansExercice`). */
function planDe(annee, version) {
  let r = null;
  for (const x of db.prepare("SELECT id,data FROM fiches WHERE collection='plansTravail' AND archive=0").all()) {
    const d = JSON.parse(x.data);
    if (String(d.exercice) !== String(annee) || Number(d.version) !== Number(version) || d.statut === 'archive') continue;
    const rd = RANG_PLAN[d.etat] ?? -1, rr = r ? (RANG_PLAN[r.etat] ?? -1) : -2;
    if (!r || rd > rr || (rd === rr && String(d.creeLe || '') + x.id < String(r.creeLe || '') + r._id)) r = { ...d, _id: x.id };
  }
  return r;
}
function refusActionPta(type, champs, actuelle, plan) {
  if (!plan || !PLAN_FIGES.includes(String(plan.etat))) return null;
  if (plan.etat === 'cloture' || plan.etat === 'remplace') return ['plan_arrete', 'Le plan est ' + libPlan(plan.etat).toLowerCase() + ' : ses actions ne se modifient plus.', 'Aucun : l’historique reste tel qu’il a été arrêté'];
  if (type === 'creer') return ['plan_adopte', 'Le plan est adopté : une action ne s’y ajoute pas.', 'Réviser le plan (nouvelle version)'];
  for (const k of PTA_CHAMPS_PROGRAMME) {
    if (Object.prototype.hasOwnProperty.call(champs, k) && (!actuelle || JSON.stringify(actuelle[k]) !== JSON.stringify(champs[k]))) return ['plan_adopte', 'Le plan est adopté : le programme (« ' + k + ' ») ne se réécrit pas, seul le suivi reste ouvert.', 'Réviser le plan (nouvelle version)'];
  }
  return null;
}
/* Les champs que SEULE la mère écrit sur une demande d'import (miroir de `champsVerdictDemandeImport`, packages/domaine/lib/src/import/demande_import.dart). */
const CHAMPS_VERDICT_DEMANDE_IMPORT = ['resultatCode', 'resultatMotif', 'resultatGeste', 'resultatLot', 'resultatEcrits', 'resultatAdoptee', 'resultatSerie', 'traitePar', 'traiteLe'];
/* Ce qu'un téléphone ne reçoit JAMAIS de la mère : les lignes d'un fichier d'import (patients, prix, soldes) et leur verdict (RG-13). */

const MOBILE_JAMAIS = ['soins', 'taches', 'administrations', 'fichesAide', 'documentsFiscaux', 'facturesTiers', 'avoirsTiers', 'besoins', 'commandes', 'demandesImport', 'validationsDeposees', 'lecturesOcr', 'reglagesOcr', 'prestataires', 'garanties', 'couverturesAssurance', 'budgets', 'immobilisations', 'versements', 'rapprochementsVersement', 'jetonsEnquete', 'reponsesEnquetes', 'regimesIndividuels', 'planningsPersonnalises', 'instantanesStock', 'planAnnuel', 'plansTravail', 'ptaAxes', 'ptaEtats', 'ptaFinancements', 'planning', 'propositionsPlanning', 'conges', 'missions', 'presences', 'tiersPayeurs', 'reglementsTiers', 'lettragesTiers', 'avoirs', 'import (lignes en clair jusqu', 'sessionsCaisse', 'bonsRetour', 'mouvementsCaisse', 'sallesBloc', 'interventionsBloc', 'consentementsBloc', 'textesConsentementBloc', 'modelesRapports', 'affectations', 'lignesRemuneration', 'grillesSalariales']; /* prestataires : la rémunération ne part jamais vers un téléphone ; garanties et couvertures : donnée conventionnée et nominative (RG-13) *//* Décision du 13/11/2026 : le journal des demandes d'import (lignes en clair jusqu'au verdict) est RÉSERVÉ à la mère et au poste AUTEUR. Une demande est lue (pull) et écrite (push) par
   la mère et par l'appareil qui l'a CRÉÉE — la fiche d'un autre fileul n'est ni reçue ni modifiable. L'auteur est l'appareil de l'opération `creer` (authentifié), jamais un champ de la fiche. */
const PORTEE_DEMANDES_IMPORT = "collection='demandesImport'";
function auteurDemandeImport(fiche) {
  const r = db.prepare("SELECT appareil FROM operations WHERE collection='demandesImport' AND fiche=? AND type='creer' ORDER BY seq LIMIT 1").get(fiche);
  return r ? r.appareil : null;
}
/* Miroir de `refusDemandeImportDuFileul` (domaine Dart) : un fileul dépose « en attente », sans verdict, et ne réécrit ni l'état ni le verdict d'une demande déposée. */
function refusDemandeImportDuFileul(type, champs, etatActuel) {
  const verdict = CHAMPS_VERDICT_DEMANDE_IMPORT.filter((k) => Object.prototype.hasOwnProperty.call(champs, k));
  const etat = champs.etat;
  if (type === 'creer') {
    if (verdict.length || (etat !== undefined && etat !== null && etat !== 'en_attente')) {
      return ['verdict_reserve_a_la_mere', 'Le verdict d’une demande d’import n’appartient qu’à la mère : un fileul dépose sa demande « en attente », sans verdict.', 'Déposer la demande à l’état « en attente » et attendre la réponse de la mère'];
    }
    return null;
  }
  /* Le fileul RETIRE sa propre demande tant que la mère n'a pas statué (état inconnu : permis, la mère ne traite que les demandes en attente) ; jamais avec un verdict. */
  if (!verdict.length && etat === 'retiree' && (!etatActuel || etatActuel === 'en_attente' || etatActuel === 'retiree')) return null;
  if (verdict.length || Object.prototype.hasOwnProperty.call(champs, 'etat')) {
    return ['verdict_reserve_a_la_mere', 'Une demande déposée ne se réécrit pas : son état et son verdict ne se modifient que par la mère (le fileul peut seulement la RETIRER tant qu’elle attend).', 'Déposer une nouvelle demande si le fichier a changé'];
  }
  return null;
}
const ESSENTIELLES = new Set(['tarifs', 'versionsTarif', 'chambres']);
const MOTIF_ARCHIVAGE = 'Jeu de démonstration, mise en production'; /* le même que cfbMotifArchivageJeuDemo (Dart) */

const PARAMETRES = require('./parametres');
/* Miroir de la définition `mere.validiteCodeAppairageMinutes` (packages/domaine/lib/src/parametres/definitions.dart) : clé, valeur d'attente et bornes. Un test de parité (domaine) lit ces trois lignes. */
const REGLAGE_CODE = { cle: 'mere.validiteCodeAppairageMinutes', defaut: 15, min: 1, max: 120 };
const db = new DatabaseSync(DB);
db.exec(`
  PRAGMA journal_mode = WAL;
  CREATE TABLE IF NOT EXISTS meta (k TEXT PRIMARY KEY, v TEXT);
  CREATE TABLE IF NOT EXISTS operations (seq INTEGER PRIMARY KEY AUTOINCREMENT, id TEXT UNIQUE, appareil TEXT, epoch INTEGER,
    hlc INTEGER, collection TEXT, fiche TEXT, type TEXT, champs TEXT, famille TEXT);
  CREATE TABLE IF NOT EXISTS resultats (id TEXT PRIMARY KEY, json TEXT);
  CREATE TABLE IF NOT EXISTS fiches (collection TEXT, id TEXT, data TEXT, fieldseq TEXT, archive INTEGER, PRIMARY KEY (collection, id));
  CREATE TABLE IF NOT EXISTS appareils (uuid TEXT PRIMARY KEY, etiquette TEXT, role TEXT, etat TEXT, jeton_hash TEXT, jeton_expire INTEGER,
    renouv_hash TEXT, dernier_contact INTEGER, dernier_seq INTEGER DEFAULT 0, derive_ms INTEGER DEFAULT 0, profil TEXT, fonction TEXT);
  CREATE TABLE IF NOT EXISTS codes (code TEXT PRIMARY KEY, etiquette TEXT, role TEXT, expire INTEGER, utilise INTEGER DEFAULT 0, profil TEXT, fonction TEXT);
  CREATE TABLE IF NOT EXISTS conflits (id INTEGER PRIMARY KEY AUTOINCREMENT, collection TEXT, fiche TEXT, champ TEXT, a TEXT, b TEXT,
    appareil TEXT, etat TEXT DEFAULT 'ouvert', decision TEXT);
  CREATE TABLE IF NOT EXISTS plages (appareil TEXT, nom TEXT, debut INTEGER, fin INTEGER);
  CREATE TABLE IF NOT EXISTS baux (appareil TEXT, article TEXT, reste INTEGER, PRIMARY KEY (appareil, article));
  CREATE TABLE IF NOT EXISTS acks (marque TEXT, appareil TEXT, PRIMARY KEY (marque, appareil));
  CREATE TABLE IF NOT EXISTS portee (appareil TEXT, collection TEXT, fiche TEXT, PRIMARY KEY (appareil, collection, fiche));
  CREATE TABLE IF NOT EXISTS sortie (appareil TEXT, n INTEGER, enveloppe TEXT, depose INTEGER DEFAULT 0, PRIMARY KEY (appareil, n));
`);
/* Migration (E1600) : une base d'avant la fonction authentifiée reçoit les colonnes ; un appareil déjà appairé garde `fonction` NULL,
   et la mère refuse alors ses prescriptions en le disant (nouvel appairage). */
for (const [t, c] of [['codes', 'profil'], ['codes', 'fonction'], ['appareils', 'fonction'], ['codes', 'reprise']]) {
  try { db.exec(`ALTER TABLE ${t} ADD COLUMN ${c} TEXT`); } catch (e) { /* déjà présente */ }
}
const meta = (k, d) => { const r = db.prepare('SELECT v FROM meta WHERE k=?').get(k); return r ? r.v : d; };
const setMeta = (k, v) => db.prepare('INSERT INTO meta(k,v) VALUES(?,?) ON CONFLICT(k) DO UPDATE SET v=excluded.v').run(k, String(v));
/* LA VERSION DU FORMAT DES DONNÉES (décision 12, 17/11/2026) — miroir de `gardeSchemaDepot` (export_portable.dart). Le numéro est la constante UNIQUE du domaine Dart, lue à sa source : le
   banc ne la recopie pas. Une base écrite par une version PLUS RÉCENTE est refusée en le nommant, avant tout geste qui la modifierait ; une base sans numéro reçoit le sien. */
const SCHEMA_DONNEES = +/schemaDonneesCourant\s*=\s*(\d+)/.exec(require('node:fs').readFileSync(require('node:path').join(__dirname, '..', '..', 'domaine', 'lib', 'src', 'sauvegarde', 'schema_donnees.dart'), 'utf8'))[1];
{
  const lu = meta('schema');
  if (lu === undefined) setMeta('schema', SCHEMA_DONNEES);
  else if (!(Number.isInteger(+lu) && +lu >= 0)) { console.error('SCHEMA_ILLISIBLE : la base de la mère porte un numéro de schéma illisible (' + lu + ')'); process.exit(3); }
  else if (+lu > SCHEMA_DONNEES) { console.error('SCHEMA_PLUS_RECENT : la base de la mère est au schéma ' + lu + ', ce logiciel ne connaît que jusqu’au schéma ' + SCHEMA_DONNEES); process.exit(3); }
}
if (meta('epoch') === undefined) setMeta('epoch', 1);
/* SÉRIES ANNUELLES DES CODES DE DOSSIER (lot 0, E3830) — miroir de `migrerSeriesPatients` (mere.dart) : un compteur PAR ANNÉE (`next_patient_<AAAA>`), des
   plages qui portent leur année. L'ancien compteur unique devient celui de l'année courante ; une base neuve ouvre l'année à 1000 ; les années suivantes repartent à 1. */
try { db.exec('ALTER TABLE plages ADD COLUMN annee INTEGER'); } catch (e) { /* déjà présente */ }
const cleSerie = (annee) => 'next_patient_' + annee;
if (meta('series_patients_depuis') === undefined) {
  const an = new Date().getFullYear();
  const herite = meta('next_patient');
  if (meta(cleSerie(an)) === undefined) setMeta(cleSerie(an), herite === undefined ? 1000 : +herite);
  /* Les plages sans année sont rattachées à l'année que leurs codes DÉJÀ attribués désignent (miroir de `rattacherPlagesAnciennes`, domaine) ; sans code attribué, l'année courante comme avant. Aucun code réécrit. */
  const codesAvant = db.prepare("SELECT json_extract(data,'$.code') AS c FROM fiches WHERE collection='patients'").all().map((r) => /^[A-Z]{2,6}\/?(\d+)\/(\d{2})$/.exec(r.c || '')).filter(Boolean);
  for (const p of db.prepare("SELECT appareil, debut, fin FROM plages WHERE nom='patients' AND annee IS NULL").all()) {
    const annees = new Set(codesAvant.filter((m) => +m[1] >= p.debut && +m[1] <= p.fin).map((m) => Math.floor(an / 100) * 100 + +m[2]));
    db.prepare("UPDATE plages SET annee=? WHERE nom='patients' AND annee IS NULL AND appareil=? AND debut=? AND fin=?").run(annees.size === 1 ? [...annees][0] : an, p.appareil, p.debut, p.fin);
  }
  db.prepare("DELETE FROM meta WHERE k='next_patient'").run();
  setMeta('series_patients_depuis', an);
}
/* L'année d'un code de dossier est celle de la CRÉATION du dossier (`dateCreation`, sinon l'horloge du geste en heure locale), jamais celle de la synchronisation. */
const anneeCreation = (dateCreation, hlc) => { const m = /^(\d{4})-\d{2}-\d{2}/.exec(String(dateCreation || '').trim()); return m ? +m[1] : new Date(+hlc || Date.now()).getFullYear(); };
const codePatientDe = (n, annee) => `CBG/${n}/${String(annee).slice(-2)}`; // le sigle de la Clinique Baguidi
/* Le premier rang libre d'une série : son compteur, sinon au-dessus des codes de l'année détenus et des plages de l'année allouées (donc 1 pour une année neuve). */
function debutSerie(annee) {
  const v = meta(cleSerie(annee)); if (v !== undefined) return +v;
  let max = 0;
  for (const r of db.prepare("SELECT json_extract(data,'$.code') AS c FROM fiches WHERE collection='patients'").all()) {
    const m = /^[A-Z]{2,6}\/?(\d+)\/(\d{2})$/.exec(r.c || ''); if (m && +m[2] === annee % 100 && +m[1] > max) max = +m[1];
  }
  const f = +db.prepare("SELECT COALESCE(MAX(fin),0) AS f FROM plages WHERE nom='patients' AND annee=?").get(annee).f;
  return Math.max(f, max) + 1;
}
function reserverRangs(annee, taille, minimum) { const debut = Math.max(debutSerie(annee), +minimum || 0); setMeta(cleSerie(annee), debut + taille); return debut; }
const anneePlage = (a) => { const n = parseInt(String(a ?? ''), 10); return n >= 2000 && n <= 2099 ? n : new Date().getFullYear(); };
/* Une plage ne se superpose jamais à une autre de la même série et de la même année (miroir de `refusChevauchementPlage`, domaine) : refus NOMMÉ, la plage et son poste dits. */
function verifierPlage(nom, annee, debut, fin) {
  const memeAnnee = annee == null ? 'annee IS NULL' : 'annee=?';
  const args = annee == null ? [nom, fin, debut] : [nom, annee, fin, debut];
  const p = db.prepare(`SELECT appareil, debut, fin FROM plages WHERE nom=? AND ${memeAnnee} AND debut<=? AND fin>=?`).get(...args);
  if (!p) return;
  const reprise = +db.prepare(`SELECT COALESCE(MAX(fin),0) AS f FROM plages WHERE nom=? AND ${memeAnnee}`).get(...(annee == null ? [nom] : [nom, annee])).f + 1;
  throw new Err(409, 'plage_chevauchement', `La plage ${debut} à ${fin} de la série « ${nom} »${annee == null ? '' : ` (${annee})`} chevauche la plage ${p.debut} à ${p.fin} déjà attribuée au poste ${p.appareil} : deux postes pourraient produire le même numéro.`,
    { geste: `Reprendre au rang ${reprise} (le plus grand rang attribué + 1) ou demander une nouvelle plage`, plage: { debut: p.debut, fin: p.fin, appareil: p.appareil } });
}
if (meta('reinit_ouverte') === undefined) setMeta('reinit_ouverte', 0);

const sha = (s) => crypto.createHash('sha256').update(s).digest('hex');
let profondeur = 0;
const tx = (fn) => {
  if (profondeur) return fn(); /* transaction imbriquée : la plus extérieure décide */
  profondeur++; db.exec('BEGIN IMMEDIATE');
  try { const r = fn(); db.exec('COMMIT'); return r; } catch (e) { db.exec('ROLLBACK'); throw e; } finally { profondeur--; }
};
class Err extends Error { constructor(status, code, motif, extra) { super(motif || code); this.status = status; this.body = Object.assign({ code, motif }, extra || {}); } }

/* --- fiches ---------------------------------------------------------------- */
function lire(c, id) {
  const r = db.prepare('SELECT * FROM fiches WHERE collection=? AND id=?').get(c, id);
  return r ? { data: JSON.parse(r.data), fieldseq: JSON.parse(r.fieldseq), archive: !!r.archive } : null;
}
function ecrire(c, id, f) {
  db.prepare(`INSERT INTO fiches(collection,id,data,fieldseq,archive) VALUES(?,?,?,?,?)
    ON CONFLICT(collection,id) DO UPDATE SET data=excluded.data, fieldseq=excluded.fieldseq, archive=excluded.archive`)
    .run(c, id, JSON.stringify(f.data), JSON.stringify(f.fieldseq), f.archive ? 1 : 0);
}
function journaliser(op, champs, appareil) {
  const r = db.prepare('INSERT INTO operations(id,appareil,epoch,hlc,collection,fiche,type,champs,famille) VALUES(?,?,?,?,?,?,?,?,?)')
    .run(op.id, appareil, +meta('epoch'), op.hlc || 0, op.collection, op.fiche, op.type, JSON.stringify(champs || {}), FAMILLES[op.collection]);
  return Number(r.lastInsertRowid);
}
const reserve = (article) => db.prepare('SELECT COALESCE(SUM(reste),0) AS s FROM baux WHERE article=?').get(article).s;

const RHS = require('./rh-synchro.js');
/* LES AFFECTATIONS D'UN POSTE (module RH, lot 6) : le droit relu dans la matrice de la mère, puis la décision du domaine (miroir). `null` : la suite ordinaire s'applique (création). */
function traiterAffectationRh(op, app, f) {
  const refus = (code, motif, geste) => ({ id: op.id, statut: 'refusee', code, motif, geste });
  const champs = op.champs || (op.champs = {});
  if (app.role !== 'mere') {
    const rbac = db.prepare("SELECT data FROM fiches WHERE collection='rbac' AND archive=0").all().map((r) => JSON.parse(r.data));
    const d = RHS.refusDroit(Object.assign({}, f ? f.data : {}, champs), rbac);
    if (d) { db.prepare('INSERT INTO evenements(quand,niveau,source,message) VALUES(?,?,?,?)').run(Date.now(), 'alerte', 'module_rh', d[0] + ' : affectation ' + op.fiche + ' refusée'); return refus(d[0], d[1], d[2]); }
  }
  delete champs[RHS.CHAMP_ROLE];
  const maintenant = new Date().toISOString();
  const agent = String(champs.agentId || (f && f.data.agentId) || '');
  const existantes = db.prepare("SELECT id, data FROM fiches WHERE collection=? AND json_extract(data,'$.agentId')=?").all(op.collection, agent).map((r) => Object.assign(JSON.parse(r.data), { id: r.id }));
  const actuel = f ? Object.assign({}, f.data, { id: op.fiche }) : null;
  const dec = RHS.decider({ type: op.type === 'modifier' && !f ? 'creer' : op.type, champs: Object.assign({}, champs, { id: op.fiche }), actuel, existantes, maintenant });
  const alertes = dec.alertes.map((a) => Object.assign({}, a, { le: maintenant }));
  for (const a of dec.alertes) db.prepare('INSERT INTO evenements(quand,niveau,source,message) VALUES(?,?,?,?)').run(Date.now(), 'alerte', 'module_rh', a.code + ' : affectation ' + op.fiche);
  if (dec.refus) return refus(dec.refus[0], dec.refus[1], dec.refus[2]);
  if (!f) { Object.assign(champs, dec.ecrire); if (alertes.length) champs.alertesRh = alertes; return null; }
  const ecrit = Object.assign({}, dec.ecrire);
  if (alertes.length) ecrit.alertesRh = [...(Array.isArray(f.data.alertesRh) ? f.data.alertesRh : []), ...alertes];
  let seq = null;
  if (Object.keys(ecrit).length) {
    seq = journaliser(op, ecrit, app.uuid);
    for (const [k, v] of Object.entries(ecrit)) { f.data[k] = v; f.fieldseq[k] = seq; }
    ecrire(op.collection, op.fiche, f);
  }
  return Object.assign({ id: op.id, statut: 'acceptee', seq: seq === null ? Number(db.prepare('SELECT COALESCE(MAX(seq),0) AS s FROM operations').get().s) : seq, fusion: true }, seq === null ? { rejeu: true } : {});
}

const HOS = require('./hos-fusion.js');
function traiterHospitalisation(op, app, f) {
  const refus = (code, motif, geste) => ({ id: op.id, statut: 'refusee', code, motif, geste });
  const champs = op.champs || (op.champs = {});
  if (app.role !== 'mere') {
    const rbac = db.prepare("SELECT data FROM fiches WHERE collection='rbac' AND archive=0").all().map((r) => JSON.parse(r.data));
    const d = HOS.refusDroit(op.collection, op.type, champs, rbac);
    if (d) return refus(d[0], d[1], d[2]);
  }
  delete champs[HOS.CHAMP_ROLE];
  const maintenant = new Date().toISOString();
  let prescription = null; let administrations = [];
  if (op.collection === 'administrations' || op.collection === 'prescriptions') {
    const pid = op.collection === 'prescriptions' ? op.fiche : String(champs.prescriptionId || '');
    if (op.collection === 'administrations') {
      const p = lire('prescriptions', pid);
      if (p) prescription = Object.assign({}, p.data, { id: pid }, p.archive ? { statut: 'archive' } : {});
    }
    administrations = db.prepare("SELECT data FROM fiches WHERE collection='administrations' AND archive=0 AND json_extract(data,'$.prescriptionId')=?").all(pid).map((r) => JSON.parse(r.data));
  }
  const actuel = f ? Object.assign({}, f.data, { id: op.fiche }, f.archive ? { statut: 'archive' } : {}) : null;
  const fusion = !!f && op.type === 'creer' && op.collection !== 'administrations';
  const dec = HOS.decider({ collection: op.collection, type: fusion ? 'modifier' : op.type, champs, actuel, maintenant, prescription, administrations });
  const alertes = dec.alertes.map((a) => Object.assign({}, a, { le: maintenant }));
  for (const a of dec.alertes) db.prepare('INSERT INTO evenements(quand,niveau,source,message) VALUES(?,?,?,?)').run(Date.now(), 'alerte', 'hospitalisation', a.code + ' : fiche ' + op.fiche + ' (' + op.collection + ')');
  if (!f) {
    if (dec.refus) return refus(dec.refus[0], dec.refus[1], dec.refus[2]);
    Object.assign(champs, dec.ecrire);
    if (alertes.length) champs.alertesHospitalisation = alertes;
    return null;
  }
  if (op.type === 'archiver') return dec.refus ? refus(dec.refus[0], dec.refus[1], dec.refus[2]) : null;
  if (op.collection === 'administrations' && op.type === 'creer') return null;
  const ecrit = Object.assign({}, dec.ecrire);
  if (alertes.length) ecrit.alertesHospitalisation = [...(Array.isArray(f.data.alertesHospitalisation) ? f.data.alertesHospitalisation : []), ...alertes];
  let seq = null;
  if (Object.keys(ecrit).length) {
    seq = journaliser(op, ecrit, app.uuid);
    for (const [k, v] of Object.entries(ecrit)) { f.data[k] = v; f.fieldseq[k] = seq; }
    ecrire(op.collection, op.fiche, f);
  }
  if (dec.refus) return refus(dec.refus[0], dec.refus[1], dec.refus[2]);
  return Object.assign({ id: op.id, statut: 'acceptee', seq: seq === null ? Number(db.prepare('SELECT COALESCE(MAX(seq),0) AS s FROM operations').get().s) : seq }, seq === null ? { rejeu: true } : {}, fusion ? { fusion: true } : {});
}

/* --- le cœur : une opération → un résultat NOMMÉ ----------------------------- */
function traiter(op, app) {
  const fam = FAMILLES[op.collection];
  const refus = (code, motif, geste) => ({ id: op.id, statut: 'refusee', code, motif, geste });
  if (!fam) return refus('collection_inconnue', 'Collection inconnue : ' + op.collection, 'Mettre le poste à jour');
  if (op.type === 'supprimer') return refus('suppression_interdite', 'Aucune suppression physique (RG-14).', 'Archiver la fiche');
  if (fam === 'R' && app.role !== 'mere') return refus('droit_refuse', 'Un référentiel ne se modifie qu’à la console de la mère.', 'Demander la modification à l’administrateur');
  const f = lire(op.collection, op.fiche);
  /* LES AFFECTATIONS DU MODULE RH (lot 6) : un téléphone n'en écrit jamais ; d'un poste, la mère relit le droit puis applique les règles du domaine (miroir : rh-synchro.js). */
  if (RHS.COLLECTIONS.includes(op.collection)) {
    if (app.role === 'mobile') return refus('droit_refuse', 'Un téléphone n’écrit pas d’affectation de poste.', 'Faire le geste depuis un poste');
    const r = traiterAffectationRh(op, app, f);
    if (r) return r;
  }
  /* L'HOSPITALISATION D'UN POSTE : la mère relit le droit puis applique les règles du domaine (miroir : hos-fusion.js, mêmes vecteurs que le Dart). */
  if (HOS.concerne(op.collection, op.champs || {}, f && f.data) && app.role !== 'mobile' && ['creer', 'modifier', 'archiver'].includes(op.type)) {
    const r = traiterHospitalisation(op, app, f);
    if (r) return r;
  }
  /* CIRCUITS D'ACHAT : la mère refait le contrôle de l'état d'un bon (jamais de régression, arbitrage réservé, aval qui suppose l'arbitrage). */
  if (CIRCUIT[op.collection] && app.role !== 'mere' && ((op.type === 'creer' && !f) || op.type === 'modifier')) {
    const r = refusCircuitAchat(op.collection, op.type, op.champs || {}, f && f.data ? f.data[CIRCUIT[op.collection].champ] : undefined);
    if (r) return refus(r[0], r[1], r[2]);
  }
  /* PLAN DE TRAVAIL ANNUEL : la mère refait le contrôle d'un en-tête (états et champs réservés, pas de recul) et d'une action (programme figé d'un plan adopté). */
  if (op.collection === 'plansTravail' && app.role !== 'mere' && ((op.type === 'creer' && !f) || op.type === 'modifier')) {
    const r = refusPlanTravail(op.type, op.champs || {}, f && f.data ? f.data.etat : undefined);
    if (r) return refus(r[0], r[1], r[2]);
  }
  if (op.collection === 'planAnnuel' && app.role !== 'mere' && ((op.type === 'creer' && !f) || op.type === 'modifier')) {
    const source = (f && f.data) || op.champs || {};
    if (source.exercice != null && source.planVersion != null) {
      const r = refusActionPta(op.type, op.champs || {}, f && f.data, planDe(source.exercice, source.planVersion));
      if (r) return refus(r[0], r[1], r[2]);
    }
  }
  /* LES FICHES D'AIDE : la mère refait le contrôle (validation écrite par la seule mère, fiche validée non réécrite). */
  if (op.collection === 'fichesAide' && app.role !== 'mere' && ((op.type === 'creer' && !f) || op.type === 'modifier')) {
    const r = refusFicheAideEcriture(op.type, op.champs || {}, f && f.data ? f.data : undefined);
    if (r) return refus(r[0], r[1], r[2]);
  }
  /* LA FACTURE À UNE ENTREPRISE : la mère seule l'écrit (refus nommé à un poste, qui dépose une demande). */
  const reserveFT = refusFactureTiersEcriture(op.collection, app.role === 'mere', op.champs || {}, f && f.data ? f.data : undefined);
  if (reserveFT) return refus(reserveFT[0], reserveFT[1], reserveFT[2]);
  /* BE 8 : une pièce émise née des lignes ne se réécrit jamais ; son numéro ne change que de provisoire à définitif, une fois. */
  if (op.collection === 'facturesTiers' && op.type === 'modifier' && f && f.data) {
    const rj = tiersRefusRejeu(f.data, Object.assign({}, f.data, op.champs || {}));
    if (rj) return refus(rj[0], rj[1], rj[2]);
  }
  /* LE PLANNING : la mère refait le contrôle d'un poste (pièce jamais créée validée, validation non écrite par un poste ni défaite, vacation validée non réécrite). */
  if (PLANNING_COLLECTIONS.includes(op.collection) && app.role !== 'mere' && ((op.type === 'creer' && !f) || op.type === 'modifier')) {
    const r = refusPlanningRh(op.collection, op.type, op.champs || {}, f && f.data ? f.data : undefined);
    if (r) return refus(r[0], r[1], r[2]);
  }
  if (op.collection === 'demandesImport' && app.role !== 'mere') {
    const auteur = f ? auteurDemandeImport(op.fiche) : null;
    if (auteur && auteur !== app.uuid) return refus('demande_d_un_autre_poste', 'Cette demande d’import appartient à un autre poste : elle n’est ni lisible ni modifiable ici.', 'Déposer sa propre demande');
    const r = refusDemandeImportDuFileul(op.type === 'creer' ? 'creer' : 'modifier', op.champs || {}, f && f.data ? f.data.etat : undefined);
    if (r) return refus(r[0], r[1], r[2]);
  }


  /* L0 : une version de paramètre est une fiche IMMUABLE. La mère REFAIT le contrôle du poste (même fonction que l'émission) : version croissante, type, date d'effet,
     valeur déjà utilisée par une pièce (usages relevés des postes), téléphone interdit pour un paramètre réservé. Un refus est nommé, jamais avalé. */
  if (op.collection === 'parametres') {
    if (op.type !== 'creer') return refus('version_immuable', 'Une version de paramètre ne se réécrit jamais : on ajoute une version.', 'Ajouter une nouvelle version avec sa date d’effet');
    if (f) return refus('fiche_existe', 'Cette version existe déjà.', 'Aucun');
    const existantes = db.prepare("SELECT data FROM fiches WHERE collection='parametres'").all().map((r) => JSON.parse(r.data)).filter((d) => d.cle === op.champs.cle);
    const usages = db.prepare("SELECT data FROM fiches WHERE collection='usagesParametres'").all().map((r) => JSON.parse(r.data));
    const v = PARAMETRES.validerFiche(op.champs, existantes, usages);
    if (!v.ok) return refus(v.code, v.motif, v.geste);
  }

  if (fam === 'D') {
    if (op.type === 'creer') {
      if (app.role !== 'mere') return refus('droit_refuse', 'Le stock initial s’ouvre à la console de la mère.', 'Contacter l’administrateur');
      const seq = journaliser(op, op.champs, app.uuid);
      ecrire(op.collection, op.fiche, { data: { qte: +op.champs.qte || 0 }, fieldseq: { qte: seq }, archive: false });
      return { id: op.id, statut: 'acceptee', seq };
    }
    if (op.type === 'sortie') {
      if (!f) return refus('fiche_inconnue', 'Article inconnu : ' + op.fiche, 'Vérifier la référence');
      const q = +op.champs.qte;
      const bail = db.prepare('SELECT reste FROM baux WHERE appareil=? AND article=?').get(app.uuid, op.fiche);
      let surBail = false;
      if (op.bail && bail && bail.reste >= q) {
        db.prepare('UPDATE baux SET reste=reste-? WHERE appareil=? AND article=?').run(q, app.uuid, op.fiche);
        surBail = true;
      } else {
        const dispo = f.data.qte - reserve(op.fiche);
        if (dispo < q) return refus('invariant_viole', `Stock insuffisant pour ${op.fiche} : disponible ${dispo}, demandé ${q} (RG-03).`, 'Réduire la quantité ou attendre un réapprovisionnement');
      }
      f.data.qte -= q;
      const seq = journaliser(op, { qte: q }, app.uuid);
      f.fieldseq.qte = seq;
      ecrire(op.collection, op.fiche, f);
      return { id: op.id, statut: 'acceptee', seq, surBail };
    }
    return refus('type_invalide', 'Opération non prévue sur le stock : ' + op.type, 'Utiliser une sortie');
  }

  if (fam === 'B') {
    if (op.type !== 'creer') return refus('journal_immuable', 'Un journal ne se modifie pas : on ajoute une ligne.', 'Ajouter une nouvelle ligne');
    /* Lot OCR-C : deux postes qui lisent le même scan avec le même moteur créent la même version (identifiant déterministe) : la seconde création est ACCEPTÉE SANS EFFET. */
    if (f && op.collection === 'lecturesOcr') return { id: op.id, statut: 'acceptee', seq: Number(db.prepare('SELECT COALESCE(MAX(seq),0) AS s FROM operations').get().s), rejeu: true };
    if (f) return refus('fiche_existe', 'Cette ligne existe déjà.', 'Aucun');
    const seq = journaliser(op, op.champs, app.uuid);
    ecrire(op.collection, op.fiche, { data: op.champs, fieldseq: Object.fromEntries(Object.keys(op.champs).map((k) => [k, seq])), archive: false });
    return { id: op.id, statut: 'acceptee', seq };
  }

  /* AN : l'action d'un plan de travail qui désigne un budget par sa référence provisoire désigne sa définitive (traduction au passage du pont, miroir de mere.dart). */
  if (op.collection === 'planAnnuel' && op.champs && /^BG-\d{4}-P[A-Z0-9]+-\d{3,}$/.test(String(op.champs.budgetReference || '').trim())) {
    const prov = String(op.champs.budgetReference).trim();
    for (const r of db.prepare("SELECT data FROM fiches WHERE collection='budgets'").all()) { const d = JSON.parse(r.data); if (d.referenceProvisoire === prov) { op.champs.budgetReference = d.reference; break; } }
  }
  /* A, C et R : fusion par champ */
  if (op.type === 'creer') {
    /* REJEU IDEMPOTENT (parité avec la mère Dart) : le jeu d'origine existe à l'identique sur tous les postes ; une seconde création STRICTEMENT identique à ce que la mère détient (fiche non archivée) est acceptée sans effet. Un contenu qui diffère reste refusé. */
    if (f && !f.archive && Object.entries(op.champs || {}).every(([k, v]) => JSON.stringify(f.data[k]) === JSON.stringify(v))) {
      return { id: op.id, statut: 'acceptee', seq: Number(db.prepare('SELECT COALESCE(MAX(seq),0) AS s FROM operations').get().s), rejeu: true };
    }
    /* AN (23/11/2026) : budget, bien et couverture ont une identité commune par le contenu (miroir de mere.dart) : la même fiche écrite par un second poste est une MODIFICATION (fusion champ à champ, première valeur gardée, conflit nommé). */
    if (f && !f.archive && ['budgets', 'immobilisations', 'couverturesAssurance'].includes(op.collection)) {
      const ch = Object.assign({}, op.champs); delete ch.reference; delete ch.referenceProvisoire;
      return traiter(Object.assign({}, op, { type: 'modifier', vu: {}, champs: ch }), app);
    }
    /* BB 1-2 : identité par le contenu (miroir de mere.dart) : la seconde création de la même commande (même empreinte) est FUSIONNÉE, le poste adopte la référence de la mère. */
    if (f && !f.archive && op.collection === 'commandes' && op.champs && op.champs.empreinte != null && f.data.empreinte === op.champs.empreinte) {
      return Object.assign({ id: op.id, statut: 'acceptee', seq: Number(db.prepare('SELECT COALESCE(MAX(seq),0) AS s FROM operations').get().s), rejeu: true, fusion: true }, f.data.reference != null ? { numero: f.data.reference } : {}, { champNumero: 'reference' });
    }
    if (f) return refus('fiche_existe', 'Cette fiche existe déjà.', 'Aucun');
    const champs = Object.assign({}, op.champs);
    let numero;
    if (op.collection === 'patients') {
      const m = /^[A-Z]{2,6}\/?(\d+)\/(\d{2})$/.exec(String(champs.code || '')); // tout sigle se relit (CBG, CBG…)
      if (!champs.code || String(champs.code).startsWith('PROV-')) {
        /* L'année est celle de la CRÉATION du dossier, pas celle de la synchronisation (E3830) ; un rang déjà pris n'entraîne jamais de refus. */
        const annee = anneeCreation(champs.dateCreation, op.hlc);
        let n = reserverRangs(annee, 1, 0);
        while (db.prepare("SELECT 1 FROM fiches WHERE collection='patients' AND json_extract(data,'$.code')=?").get(codePatientDe(n, annee))) n = reserverRangs(annee, 1, n + 1);
        champs.code = codePatientDe(n, annee); numero = champs.code;
      } else if (!m) {
        return refus('numero_invalide', 'Code patient mal formé : ' + champs.code, 'Laisser le poste attribuer le code');
      } else {
        const n = +m[1];
        /* La plage doit être de la MÊME ANNÉE que le code. */
        const ok = app.role === 'mere' || db.prepare('SELECT 1 FROM plages WHERE appareil=? AND nom=? AND debut<=? AND fin>=? AND annee % 100 = ?').get(app.uuid, 'patients', n, n, +m[2]);
        if (!ok) return refus('numero_hors_plage', `Le code ${champs.code} n’appartient pas à la plage de ce poste.`, 'Demander une nouvelle plage');
      }
      const dup = db.prepare("SELECT 1 FROM fiches WHERE collection='patients' AND json_extract(data,'$.code')=?").get(champs.code);
      if (dup) return refus('doublon_numero', 'Code patient déjà attribué : ' + champs.code, 'Demander une nouvelle plage');
    }
    /* BE 8 : la mère attribue le rang DÉFINITIF d'une facture à un tiers créée sur un poste (numéro provisoire). */
    let champNumero;
    if (op.collection === 'facturesTiers' && tiersNumeroProvisoire(champs.numero)) {
      const refs = db.prepare("SELECT data FROM fiches WHERE collection='facturesTiers'").all().map((r) => JSON.parse(r.data).numero);
      const def = tiersNumeroDefinitifDe(champs.numero, refs);
      if (def) { champs.numero = def; numero = def; champNumero = 'numero'; }
    }
    /* BB 1-3 : la mère numérote aussi les commandes par le service (miroir de mere.dart) : la référence provisoire `BC-AAAA-PROV-…` reçoit un rang DÉFINITIF tiré du carnet `commandes` de la mère. */
    if (op.collection === 'commandes') {
      const pm = /^[A-Z]+-(\d{4})-(?:PROV-|P[A-Z0-9]+-\d{4,}$)/.exec(String(champs.reference == null ? '' : champs.reference));
      if (pm) {
        const an = +pm[1];
        const pref = String(champs.reference).split('-')[0];
        let max = 0;
        for (const r of db.prepare("SELECT data FROM fiches WHERE collection='commandes'").all()) { const d = new RegExp('^[A-Z]+-' + an + '-(\\d+)$').exec(String(JSON.parse(r.data).reference || '')); if (d && +d[1] > max) max = +d[1]; }
        const cle = `next_plage_commandes_${an}`;
        let debut = +meta(cle) || 0;
        if (debut < 1) debut = +db.prepare('SELECT COALESCE(MAX(fin),0) AS f FROM plages WHERE nom=? AND annee=?').get('commandes', an).f + 1;
        debut = Math.max(1, debut, max + 1);
        setMeta(cle, debut + 1);
        champs.reference = pref + '-' + an + '-' + String(debut).padStart(4, '0'); numero = champs.reference; champNumero = 'reference';
      }
    }
    /* AN : la mère numérote aussi budgets (BG-AAAA-NNN, par exercice) et biens (IM-NNN) créés sous une référence PROVISOIRE (miroir de mere.dart). */
    if (op.collection === 'budgets' || op.collection === 'immobilisations') {
      const bud = op.collection === 'budgets';
      const pm = (bud ? /^BG-(\d{4})-P[A-Z0-9]+-\d{3,}$/ : /^IM-P[A-Z0-9]+-\d{3,}$/).exec(String(champs.reference == null ? '' : champs.reference));
      if (pm) {
        const an = bud ? pm[1] : null;
        const re = bud ? new RegExp('^BG-' + an + '-(\\d+)$') : /^IM-(\d+)$/;
        let max = 0;
        for (const r of db.prepare('SELECT data FROM fiches WHERE collection=?').all(op.collection)) { const d = re.exec(String(JSON.parse(r.data).reference || '')); if (d && +d[1] > max) max = +d[1]; }
        champs.referenceProvisoire = champs.reference;
        champs.reference = (bud ? 'BG-' + an + '-' : 'IM-') + String(max + 1).padStart(3, '0'); numero = champs.reference; champNumero = 'reference';
      }
    }
    let doublon = null;
    if (op.collection === 'patients' && champs.nom && champs.naissance) {
      const nomK = String(champs.nom).trim().toLowerCase();
      for (const r of db.prepare("SELECT id,data FROM fiches WHERE collection='patients'").all()) {
        const d = JSON.parse(r.data);
        if (String(d.nom || '').trim().toLowerCase() === nomK && String(d.naissance || '') === String(champs.naissance)) { doublon = r.id; break; }
      }
    }
    const seq = journaliser(op, champs, app.uuid);
    ecrire(op.collection, op.fiche, { data: champs, fieldseq: Object.fromEntries(Object.keys(champs).map((k) => [k, seq])), archive: false });
    if (doublon) db.prepare('INSERT INTO conflits(collection,fiche,champ,a,b,appareil) VALUES(?,?,?,?,?,?)').run(op.collection, op.fiche, 'doublon_possible', JSON.stringify(doublon), JSON.stringify(op.fiche), app.uuid);
    return Object.assign({ id: op.id, statut: 'acceptee', seq }, numero ? { numero } : {}, champNumero ? { champNumero } : {}, doublon ? { doublon_possible: doublon } : {});
  }
  if (!f) return refus('fiche_inconnue', 'Fiche inconnue : ' + op.fiche, 'Rafraîchir le poste');
  if (op.type === 'archiver' || op.type === 'restaurer') {
    f.archive = op.type === 'archiver';
    const seq = journaliser(op, {}, app.uuid);
    ecrire(op.collection, op.fiche, f);
    return { id: op.id, statut: 'acceptee', seq };
  }
  if (op.type === 'modifier') {
    if (f.archive) return refus('fiche_archivee', 'La fiche est archivée : restaurez-la d’abord (RG-14).', 'Restaurer la fiche');
    if (fam === 'C' && f.data.emise) return refus('piece_emise_immuable', 'Une pièce émise ne se réécrit jamais : émettre un avoir.', 'Établir une pièce de correction');
    const appliques = {}; const conflits = [];
    for (const [champ, val] of Object.entries(op.champs)) {
      const vu = (op.vu && op.vu[champ]) || 0;
      if ((f.fieldseq[champ] || 0) > vu && JSON.stringify(f.data[champ]) !== JSON.stringify(val)) {
        const r = db.prepare('INSERT INTO conflits(collection,fiche,champ,a,b,appareil) VALUES(?,?,?,?,?,?)')
          .run(op.collection, op.fiche, champ, JSON.stringify(f.data[champ] === undefined ? null : f.data[champ]), JSON.stringify(val), app.uuid);
        conflits.push({ conflit: Number(r.lastInsertRowid), champ });
      } else appliques[champ] = val;
    }
    let seq = null;
    if (Object.keys(appliques).length) {
      seq = journaliser(op, appliques, app.uuid);
      for (const k of Object.keys(appliques)) { f.data[k] = appliques[k]; f.fieldseq[k] = seq; }
      ecrire(op.collection, op.fiche, f);
    }
    return conflits.length ? { id: op.id, statut: 'fusionnee', seq, conflits } : { id: op.id, statut: 'acceptee', seq };
  }
  return refus('type_invalide', 'Type d’opération inconnu : ' + op.type, 'Mettre le poste à jour');
}

/* --- authentification ---------------------------------------------------------- */
function auth(req) {
  const m = /^Bearer ([^.]+)\.(.+)$/.exec(req.headers.authorization || '');
  if (!m) throw new Err(401, 'jeton_invalide', 'Jeton absent.');
  const a = db.prepare('SELECT * FROM appareils WHERE uuid=?').get(m[1]);
  if (!a) throw new Err(401, 'jeton_invalide', 'Appareil inconnu.');
  if (a.etat === 'revoque') throw new Err(401, 'appareil_revoque', 'Cet appareil a été révoqué.');
  if (sha(m[2]) !== a.jeton_hash) throw new Err(401, 'jeton_invalide', 'Jeton invalide.');
  if (Date.now() > a.jeton_expire) throw new Err(401, 'jeton_expire', 'Jeton expiré.');
  db.prepare('UPDATE appareils SET dernier_contact=? WHERE uuid=?').run(Date.now(), a.uuid);
  return a;
}
const adminOk = (req) => { if (req.headers['x-admin'] !== ADMIN) throw new Err(403, 'admin_requis', 'Accès administrateur requis.'); };
/* Un poste ne se reprend qu'UNE fois : une fois ses plages et ses baux passés à un nouveau poste, plus rien ne lui appartient. Refus nommé (409) avant tout effet. */
const refuserSiDejaRepris = (uuid) => { if (db.prepare('SELECT 1 FROM codes WHERE reprise=? AND utilise=1').get(uuid)) throw new Err(409, 'deja_repris', 'Ce poste a déjà été repris par un autre poste : ses plages de numéros et ses baux ne sont plus les siens.'); };
function emettreJetons(uuid) {
  const secret = crypto.randomBytes(24).toString('hex');
  const renouv = crypto.randomBytes(24).toString('hex');
  db.prepare('UPDATE appareils SET jeton_hash=?, jeton_expire=?, renouv_hash=? WHERE uuid=?').run(sha(secret), Date.now() + JETON_TTL, sha(renouv), uuid);
  return { jeton: uuid + '.' + secret, renouvellement: uuid + '.' + renouv };
}

/* --- l'envoi d'un lot, commun aux postes (P1) et aux mobiles (P2/P3) ------------------------- */
const AUTORISE = { reception: new Set(['patients', 'rendezvous', 'constantes', 'orientations']), soignant: new Set(['patients', 'constantes', 'notes', 'rendezvous', 'prescriptions', 'cpn', 'cpon', 'surveillances']) };
/* La prescription d'un mobile est une pièce ÉMISE : la mère REFAIT le contrôle d'habilitation. La règle n'est pas recopiée : elle est LUE dans les
   vecteurs de la maquette (PR.peutPrescrire, `mobile.json`), comme le fait le test du domaine Dart. La fonction est celle que la mère a FIXÉE à l'appairage (E1600). */
const PRESCRIPTION = (() => {
  try { return JSON.parse(fs.readFileSync(path.join(__dirname, '..', '..', 'domaine', 'test', 'vecteurs', 'mobile.json'), 'utf8')).droitsPrescription; } catch (e) { return null; }
})();
function refusPrescriptionMobile(op, app) {
  const fonction = String((app && app.fonction) || ''), nature = String((op.champs || {}).nature || '');
  const ligne = PRESCRIPTION && PRESCRIPTION.lignes.find((l) => l.fonction === fonction && l.nature === nature);
  if (ligne && ligne.autorise) return null;
  const libelle = PRESCRIPTION && PRESCRIPTION.labels[fonction];
  return { id: op.id, statut: 'refusee', code: 'droit_refuse',
    motif: `${libelle || fonction} n’est pas habilité à prescrire « ${nature} ».`,
    geste: 'Demander la prescription à un médecin' };
}

/* E1600 : la FONCTION du soignant est fixée par le code d'appairage que la console de la mère émet. Le téléphone ne la déclare plus : il la
   REÇOIT (bienvenue chiffrée) et la mère la relit dans sa propre table à chaque dépôt. Les fonctions du profil soignant sont celles de `mobFonctions`. */
const PROFILS_MOBILE = ['soignant', 'reception'];
const FONCTIONS_MOBILE = ['medecin', 'sage_femme', 'infirmier', 'aide_soignant'];
const FONCTIONS_AVEC_SERVICE = ['sage_femme', 'infirmier', 'aide_soignant'];
function affectationMobile(b) {
  const profil = String(b.profil || '');
  if (!PROFILS_MOBILE.includes(profil)) throw new Err(422, 'profil_requis', 'Choisir le profil du téléphone : soignant ou réception de secours.');
  const fonction = String(b.fonction || '');
  if (profil === 'reception') {
    if (fonction) throw new Err(422, 'fonction_non_applicable', 'La réception de secours n’a pas de fonction de soignant.');
    return { profil, fonction: null };
  }
  if (!FONCTIONS_MOBILE.includes(fonction)) throw new Err(422, 'fonction_inconnue', `Fonction « ${fonction || 'vide'} » inconnue : choisir parmi ${FONCTIONS_MOBILE.join(', ')}.`);
  // Essai piloté du 25/11/2026 (domaine `mobServiceRequis`) : une fonction qui ouvre « Mon service » exige son service ; refus nommé avec le geste.
  if (FONCTIONS_AVEC_SERVICE.includes(fonction) && !String(b.service || '').trim()) {
    throw new Err(422, 'SERVICE_REQUIS', 'Le service du soignant est obligatoire : sa fonction ouvre « Mon service » et, sans service (aile), la mère ne lui enverrait aucun patient. Le téléphone serait connecté mais inutilisable.', { geste: 'Choisir le service du soignant dans la liste, puis générer le code' });
  }
  return { profil, fonction };
}
/* Le contrôle de fonction d'une pièce émise par un mobile soignant : refus NOMMÉS, jamais une valeur du téléphone prise pour argent comptant. */
function refusFonctionMobile(app, op) {
  const champs = op.champs || {};
  const declaree = champs.fonction == null ? '' : String(champs.fonction);
  if (!app.fonction) {
    return { id: op.id, statut: 'refusee', code: 'fonction_non_fixee', motif: 'Cet appareil a été appairé avant que la clinique fixe la fonction du soignant : la mère ne peut pas vérifier son habilitation.', geste: 'Réappairer le téléphone avec un nouveau code émis par la console (Appareils)' };
  }
  if (declaree && declaree !== app.fonction) {
    return { id: op.id, statut: 'refusee', code: 'fonction_falsifiee', motif: `Le téléphone déclare « ${declaree} » mais la clinique l’a appairé comme « ${app.fonction} » : la fonction est fixée à l’appairage et ne se change pas depuis le téléphone.`, geste: 'Faire corriger la fonction par la console de la mère : nouveau code d’appairage (Appareils)' };
  }
  return null;
}
/* E1559 : une pièce du soignant ne se rattache qu'à un dossier DE SA TOURNÉE (le lot que la mère lui a déposé) : un patient hors lot est refusé en le disant. */
function refusHorsLot(app, op) {
  const patientId = String((op.champs || {}).patientId || '');
  if (patientId && db.prepare("SELECT 1 FROM portee WHERE appareil=? AND collection='patients' AND fiche=?").get(app.uuid, patientId)) return null;
  return { id: op.id, statut: 'refusee', code: 'patient_hors_lot', motif: 'Ce patient n’est pas dans le lot de ce téléphone.', geste: 'Recevoir le lot du jour à la prochaine synchronisation' };
}
function pousser(app, b) {
  if (b.epoch !== +meta('epoch')) throw new Err(409, 'epoch_inconnue', 'Époque inconnue de la mère.', { epoch_mere: +meta('epoch') });
  const derive = Math.abs(Date.now() - (b.horloge || Date.now()));
  db.prepare('UPDATE appareils SET derive_ms=? WHERE uuid=?').run(derive, app.uuid);
  const resultats = tx(() => (b.ops || []).map((op) => {
    const deja = db.prepare('SELECT json FROM resultats WHERE id=?').get(op.id);
    if (deja) return Object.assign(JSON.parse(deja.json), { rejeu: true });
    let r;
    if (app.role === 'mobile' && !(AUTORISE[app.profil] || new Set()).has(op.collection)) {
      r = { id: op.id, statut: 'refusee', code: 'droit_refuse', motif: `Le profil « ${app.profil} » ne couvre pas la collection ${op.collection}.`, geste: 'Utiliser un poste' };
    } else if (app.role === 'mobile' && app.profil === 'soignant' && ['notes', 'prescriptions'].includes(op.collection) && op.type === 'creer' && refusHorsLot(app, op)) {
      r = refusHorsLot(app, op);
    } else if (app.role === 'mobile' && app.profil === 'soignant' && ['notes', 'prescriptions'].includes(op.collection) && op.type === 'creer' && refusFonctionMobile(app, op)) {
      r = refusFonctionMobile(app, op);
    } else if (app.role === 'mobile' && op.collection === 'prescriptions' && op.type === 'creer' && refusPrescriptionMobile(op, app)) {
      r = refusPrescriptionMobile(op, app);
    } else {
      // La fonction ÉCRITE sur la pièce est celle que la mère tient pour l'appareil, jamais celle du téléphone.
      if (app.role === 'mobile' && app.profil === 'soignant' && ['notes', 'prescriptions'].includes(op.collection) && op.type === 'creer') op.champs = Object.assign({}, op.champs, { fonction: app.fonction });
      r = traiter(op, app);
    }
    if (app.role === 'mobile' && r.statut === 'acceptee' && op.type === 'creer') db.prepare('INSERT OR IGNORE INTO portee(appareil,collection,fiche) VALUES(?,?,?)').run(app.uuid, op.collection, op.fiche);
    /* E1559 : le COMPTE RENDU de la transcription (écrit par un poste) revient au téléphone qui a émis la prescription, et à lui seul. */
    if (r.statut === 'acceptee' && op.collection === 'transcriptions' && op.type === 'creer') {
      const src = db.prepare("SELECT appareil FROM operations WHERE collection='prescriptions' AND fiche=?").get(String((op.champs || {}).prescriptionId || ''));
      if (src) db.prepare('INSERT OR IGNORE INTO portee(appareil,collection,fiche) VALUES(?,?,?)').run(src.appareil, 'transcriptions', op.fiche);
    }
    db.prepare('INSERT INTO resultats(id,json) VALUES(?,?)').run(op.id, JSON.stringify(r));
    return r;
  }));
  return { resultats, seq_max: Number(db.prepare('SELECT COALESCE(MAX(seq),0) AS s FROM operations').get().s) };
}

/* --- routes ------------------------------------------------------------------- */
/* La DURÉE DE VALIDITÉ d'un code d'appairage (ms) : le RÉGLAGE de la mère en vigueur AUJOURD'HUI — version datée la plus récente dont la date d'effet est passée, relue dans SA base à chaque émission ;
   hors bornes ou illisible : la valeur d'attente, jamais zéro. La surcharge de lancement l'emporte (bancs). Miroir de `Mere.validiteCodeMs` (Dart). */
function validiteCodeMs() {
  if (CODE_TTL_ARG !== null) return CODE_TTL_ARG;
  const versions = db.prepare("SELECT data FROM fiches WHERE collection='parametres'").all().map((r) => JSON.parse(r.data)).filter((d) => d.statut !== 'archive');
  const j = new Date();
  const jour = `${String(j.getFullYear()).padStart(4, '0')}-${String(j.getMonth() + 1).padStart(2, '0')}-${String(j.getDate()).padStart(2, '0')}`;
  const r = PARAMETRES.resoudre(REGLAGE_CODE.cle, versions, jour, REGLAGE_CODE);
  const v = r.ok ? r.valeur : null;
  const minutes = Number.isInteger(v) && v >= REGLAGE_CODE.min && v <= REGLAGE_CODE.max ? v : REGLAGE_CODE.defaut;
  return minutes * 60 * 1000;
}
const routes = {
  /* --- les scans : la mère les range, un fileul les lit chez elle (blocs scellés). Jamais le relais. --- */
  'GET /sync/fichier/info': (req) => { fAppareil(req); return fInfo(); },
  'GET /sync/fichier/etat': (req, b, q) => { fAppareil(req); return fEtat(q.sha || ''); },
  'POST /sync/fichier/bloc': (req, b) => { const a = fAppareil(req); return fRecevoir(a.uuid, b, true); },
  'GET /sync/fichier/bloc': (req, b, q) => { const a = fAppareil(req); return fServir(a.uuid, q, true); },
  'GET /admin/fichiers/info': (req) => { adminOk(req); return fInfo(); },
  'GET /admin/fichiers/etat': (req, b, q) => { adminOk(req); return fEtat(q.sha || ''); },
  'POST /admin/fichiers/bloc': (req, b) => { adminOk(req); return fRecevoir('mere', b, false); },
  'GET /admin/fichiers/bloc': (req, b, q) => { adminOk(req); return fServir('mere', q, false); },
  'GET /admin/fichiers/controle': (req) => { adminOk(req); return fStock().controler(); },
  'POST /admin/fichiers/sauvegarder': (req, b) => { adminOk(req); return fSauvegarder(b.destination); },
  'POST /admin/fichiers/restaurer': (req, b) => { adminOk(req); return fRefus(() => fStock().restaurer(String(b.source || ''))); },
  /* Lot BAK (ADR-0008) : la copie chiffrée hors site (relais web ou dossier distant), désactivée par défaut ; mêmes routes que la mère Dart. */
  'GET /admin/horssite/etat': (req) => { adminOk(req); return HORSSITE.etat(); },
  'GET /admin/horssite/copies': (req, b, q) => { adminOk(req); return HORSSITE.copies(q.type); },
  'GET /admin/horssite/journal': (req) => { adminOk(req); return { lignes: db.prepare("SELECT niveau, message FROM evenements WHERE source='sauvegarde' ORDER BY id").all() }; },
  'POST /admin/horssite/lancer': (req, b) => { adminOk(req); return HORSSITE.lancer(b); },
  'POST /admin/horssite/controler': (req) => { adminOk(req); return HORSSITE.controler(); },
  'POST /admin/horssite/restaurer': (req, b) => { adminOk(req); return HORSSITE.restaurer(b); },
  'POST /admin/sauvegarder': (req) => { adminOk(req); sauvScans = fSauvegarder(''); return { fichier: null, scans: sauvScans }; },
  'POST /admin/code': (req, b) => {
    adminOk(req);
    const alphabet = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
    const code = Array.from(crypto.randomBytes(8)).map((x) => alphabet[x % alphabet.length]).join('');
    const role = b.role || 'fileul';
    const aff = role === 'mobile' ? affectationMobile(b) : { profil: null, fonction: null };
    /* REPRISE D'IDENTITÉ (export portable d'un fileul) : le code désigne le poste qu'un nouveau poste REMPLACE ; il doit exister et être un fileul. */
    const reprise = b.reprise ? String(b.reprise) : null;
    if (reprise) {
      const anc = db.prepare('SELECT role FROM appareils WHERE uuid=?').get(reprise);
      if (!anc || anc.role !== 'fileul') throw new Err(404, 'appareil_inconnu', 'Le poste à reprendre est inconnu de la mère (ou n’est pas un fileul).');
      refuserSiDejaRepris(reprise);
    }
    const ttl = validiteCodeMs();
    const expire = Date.now() + ttl;
    db.prepare('INSERT INTO codes(code,etiquette,role,expire,profil,fonction,reprise) VALUES(?,?,?,?,?,?,?)').run(code, b.etiquette || '', role, expire, aff.profil, aff.fonction, reprise);
    /* La DURÉE DE VALIDITÉ est le RÉGLAGE de la mère (daté, borné), jamais une valeur écrite dans la console : elle est rendue avec le code. */
    return { code, expire, validite_s: Math.floor(ttl / 1000) };
  },
  'POST /appairage': (req, b) => {
    const c = db.prepare('SELECT * FROM codes WHERE code=?').get(String(b.code || ''));
    if (!c) throw new Err(403, 'code_invalide', 'Code d’appairage inconnu.');
    if (c.utilise) throw new Err(403, 'code_utilise', 'Ce code a déjà servi (usage unique).');
    if (Date.now() > c.expire) throw new Err(403, 'code_expire', 'Ce code a expiré.');
    /* Un poste ne se reprend qu'UNE fois : refus nommé AVANT de consumer le code. */
    if (c.reprise) refuserSiDejaRepris(c.reprise);
    db.prepare('UPDATE codes SET utilise=1 WHERE code=?').run(c.code);
    db.prepare('INSERT INTO appareils(uuid,etiquette,role,etat) VALUES(?,?,?,?)').run(b.uuid, c.etiquette, c.role, 'actif');
    /* REPRISE D'IDENTITÉ : les plages et les baux du poste remplacé passent au nouveau (c'est ce qui rend ses saisies en file REJOUABLES : un code de dossier ne s'accepte que dans la
       plage de son poste) ; l'ancien est RÉVOQUÉ (RG-14 : il reste au registre). Les opérations déjà confirmées ne bougent pas. */
    let reprisePassee;
    if (c.reprise) {
      reprisePassee = { de: c.reprise, plages: db.prepare('SELECT COUNT(*) AS n FROM plages WHERE appareil=?').get(c.reprise).n, baux: db.prepare('SELECT COUNT(*) AS n FROM baux WHERE appareil=?').get(c.reprise).n };
      db.prepare('UPDATE plages SET appareil=? WHERE appareil=?').run(b.uuid, c.reprise);
      db.prepare('UPDATE baux SET appareil=? WHERE appareil=?').run(b.uuid, c.reprise);
      db.prepare("UPDATE appareils SET etat='revoque' WHERE uuid=?").run(c.reprise);
    }
    return Object.assign({ epoch: +meta('epoch') }, emettreJetons(b.uuid), reprisePassee ? { reprise: reprisePassee } : {});
  },
  'POST /renouveler': (req, b) => {
    const m = /^([^.]+)\.(.+)$/.exec(String(b.renouvellement || ''));
    const a = m && db.prepare('SELECT * FROM appareils WHERE uuid=?').get(m[1]);
    if (!a || a.etat === 'revoque') throw new Err(401, 'appareil_revoque', 'Appareil révoqué.');
    if (sha(m[2]) !== a.renouv_hash) {
      db.prepare("UPDATE appareils SET etat='revoque' WHERE uuid=?").run(a.uuid);
      throw new Err(401, 'appareil_revoque', 'Renouvellement rejoué : appareil révoqué par précaution.');
    }
    return emettreJetons(a.uuid);
  },
  'POST /sync/push': (req, b) => pousser(auth(req), b),
  'GET /sync/pull': (req, b, q) => {
    const app = auth(req);
    if (+q.epoch !== +meta('epoch')) throw new Err(409, 'epoch_inconnue', 'Époque inconnue de la mère.', { epoch_mere: +meta('epoch') });
    const depuis = +q.depuis || 0; const limite = Math.min(+q.limite || 500, 500);
    /* Un téléphone ne reçoit pas les demandes d'import (le filtre est dans la requête : chaque page est pleine d'opérations visibles, le curseur avance toujours). */
    const exclues = app.role === 'mobile' ? MOBILE_JAMAIS : [];
    const filtre = exclues.length ? ` AND collection NOT IN (${exclues.map(() => '?').join(',')})` : '';
    /* Un fileul ne reçoit que les demandes d'import qu'il a créées (la mère reçoit tout) : le filtre est dans la requête, comme pour le téléphone. */
    const reserve = app.role === 'mere' ? '' : ` AND NOT (${PORTEE_DEMANDES_IMPORT} AND fiche NOT IN (SELECT fiche FROM operations WHERE collection='demandesImport' AND type='creer' AND appareil=?))`;
    /* Un mobile ne voit, parmi les prescriptions, que celles créées par un appareil mobile (jamais celles des postes : hospitalisation, RG-13). */
    const prescMobile = app.role === 'mobile' ? " AND NOT (collection='prescriptions' AND fiche NOT IN (SELECT o.fiche FROM operations o JOIN appareils a ON a.uuid=o.appareil WHERE o.collection='prescriptions' AND o.type='creer' AND a.role='mobile'))" : '';
    const ops = db.prepare(`SELECT seq,id,appareil,collection,fiche,type,champs FROM operations WHERE seq>?${filtre}${reserve}${prescMobile} ORDER BY seq LIMIT ?`).all(depuis, ...exclues, ...(app.role === 'mere' ? [] : [app.uuid]), limite)
      .map((o) => Object.assign({}, o, { champs: JSON.parse(o.champs) }));
    db.prepare('UPDATE appareils SET dernier_seq=MAX(dernier_seq,?) WHERE uuid=?').run(depuis, app.uuid);
    return { ops, fin: ops.length < limite, epoch: +meta('epoch'), resync: meta('resync') || null };
  },
  'POST /sync/plage': (req, b) => {
    const app = auth(req);
    const taille = Math.max(1, Math.min(+b.taille || 50, 1000));
    return tx(() => {
      /* Un carnet PAR NOM (16/11/2026) : les dossiers gardent `next_patient`, les bons ont leur propre compteur. */
      const nom = b.nom || 'patients';
      if (nom === 'patients') {
        /* Une plage de dossiers appartient à UNE année (celle demandée, l'année courante à défaut) — séries annuelles, E3830. */
        const annee = anneePlage(b.annee); const debut = reserverRangs(annee, taille, b.minimum); const fin = debut + taille - 1;
        verifierPlage(nom, annee, debut, fin);
        db.prepare('INSERT INTO plages(appareil,nom,debut,fin,annee) VALUES(?,?,?,?,?)').run(app.uuid, nom, debut, fin, annee);
        return { debut, fin, annee };
      }
      /* Une série nommée à remise annuelle demande sa plage POUR UNE ANNÉE : un carnet par nom ET par année, la plage porte son année. Sans année demandée, la règle d'avant. */
      const an = b.annee == null ? null : anneePlage(b.annee);
      const cle = an == null ? 'next_plage_' + nom : `next_plage_${nom}_${an}`;
      let debut = +meta(cle) || 0;
      if (debut < 1) debut = +db.prepare(`SELECT COALESCE(MAX(fin),0) AS f FROM plages WHERE nom=? AND ${an == null ? 'annee IS NULL' : 'annee=?'}`).get(...(an == null ? [nom] : [nom, an])).f + 1;
      debut = Math.max(1, debut, +b.minimum || 0); const fin = debut + taille - 1;
      verifierPlage(nom, an, debut, fin);
      setMeta(cle, fin + 1);
      if (an == null) { db.prepare('INSERT INTO plages(appareil,nom,debut,fin) VALUES(?,?,?,?)').run(app.uuid, nom, debut, fin); return { debut, fin }; }
      db.prepare('INSERT INTO plages(appareil,nom,debut,fin,annee) VALUES(?,?,?,?,?)').run(app.uuid, nom, debut, fin, an);
      return { debut, fin, annee: an };
    });
  },
  'POST /sync/bail': (req, b) => {
    const app = auth(req);
    return tx(() => {
      const f = lire('stock', b.article);
      if (!f) throw new Err(422, 'fiche_inconnue', 'Article inconnu : ' + b.article);
      const dispo = f.data.qte - reserve(b.article);
      const accorde = Math.max(0, Math.min(+b.qte, dispo));
      db.prepare('INSERT INTO baux(appareil,article,reste) VALUES(?,?,?) ON CONFLICT(appareil,article) DO UPDATE SET reste=reste+excluded.reste').run(app.uuid, b.article, accorde);
      return { accorde, reste: db.prepare('SELECT reste FROM baux WHERE appareil=? AND article=?').get(app.uuid, b.article).reste };
    });
  },
  'POST /sync/ack-resync': (req, b) => { const app = auth(req); db.prepare('INSERT OR IGNORE INTO acks(marque,appareil) VALUES(?,?)').run(String(b.marque), app.uuid); return { ok: true }; },

  'POST /admin/revoquer': (req, b) => {
    adminOk(req); db.prepare("UPDATE appareils SET etat='revoque' WHERE uuid=?").run(b.uuid);
    if (RELAIS) rel('POST', '/mere/revoquer', { uuid: b.uuid }).catch(() => alerter({ type: 'revocation_relais_differee', appareil: b.uuid }));
    return { ok: true };
  },
  'POST /admin/code-mobile': async (req, b) => {
    adminOk(req);
    const alphabet = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
    const code = Array.from(crypto.randomBytes(8)).map((x) => alphabet[x % alphabet.length]).join('');
    const aff = affectationMobile(b);
    const ttl = validiteCodeMs();
    const expire = Date.now() + ttl;
    db.prepare('INSERT INTO codes(code,etiquette,role,expire,profil,fonction) VALUES(?,?,?,?,?,?)').run(code, b.etiquette || '', 'mobile', expire, aff.profil, aff.fonction);
    // Le relais ne reçoit que l'empreinte ET, à titre d'étiquette d'affichage (jamais d'autorité), le profil et la fonction du code.
    await rel('POST', '/mere/code', { hash: sha(code), profil: aff.profil, fonction: aff.fonction });
    /* Comme pour un poste : la durée de validité est celle de la mère, rendue avec le code. */
    return { code, cle: CLE.toString('base64'), profil: aff.profil, fonction: aff.fonction, expire, validite_s: Math.floor(ttl / 1000) };
  },
  'POST /admin/lot': (req, b) => {
    adminOk(req);
    const fiches = [];
    const lot = b.fiches.slice();
    /* E1600/E1559 : le CATALOGUE des produits (prix d'achat, stock du jour, RG-02) part avec le lot d'un soignant habilité à prescrire des médicaments ;
       jamais à une infirmière ni à une réception. Ce n'est pas une donnée patient : il ne sort pas du périmètre de la tournée. */
    const dest = db.prepare('SELECT * FROM appareils WHERE uuid=?').get(b.uuid);
    if (b.catalogue !== false && dest && dest.profil === 'soignant' && PRESCRIPTION && PRESCRIPTION.lignes.some((l) => l.fonction === dest.fonction && l.nature === 'medicament' && l.autorise)) {
      for (const x of db.prepare("SELECT id FROM fiches WHERE collection='produits' AND archive=0").all()) lot.push({ collection: 'produits', id: x.id });
    }
    for (const f of lot) {
      const x = lire(f.collection, f.id); if (!x) continue;
      db.prepare('INSERT OR IGNORE INTO portee(appareil,collection,fiche) VALUES(?,?,?)').run(b.uuid, f.collection, f.id);
      fiches.push({ collection: f.collection, id: f.id, data: x.data, fieldseq: x.fieldseq, archive: x.archive });
    }
    publier(b.uuid, { type: 'lot', expire: Date.now() + (b.ttl_ms || 48 * 3600 * 1000), fiches });
    return { fiches: fiches.length };
  },
  'POST /admin/debloquer': (req, b) => { adminOk(req); setMeta('bloque:' + b.uuid, ''); return { ok: true }; },
  'POST /admin/resync': (req) => { adminOk(req); const m = String(Date.now()); setMeta('resync', m); return { marque: m }; },
  /* ADR-0006 : l'état pair vu par la mère (fonction pure des opérations relevées) et la décision de la personne habilitée sur un conflit marqué. */
  'GET /admin/pair/etat': (req) => {
    adminOk(req);
    const e = pairMod.etat(pairOps(), pairMod.droitsBanc);
    return { fiches: e.fiches, stock: e.stock, besoins: e.besoins, conflits: e.conflits, tranches: e.tranches, refusees: e.refusees, provisoire: [...e.provisoire].sort(), ops: pairOps().length, seq_max: +meta('pair_seq', 0) };
  },
  'POST /admin/pair/trancher': (req, b) => {
    adminOk(req);
    const [collection, fiche] = String(b.fiche || '').split('/');
    const e = pairMod.etat(pairOps(), pairMod.droitsBanc);
    if (!e.conflits.some((c) => c.fiche === b.fiche && c.champ === b.champ)) throw new Err(409, 'aucun_conflit', 'Aucun conflit marqué sur ce champ : rien à trancher.');
    const op = { id: 'mere-trancher-' + require('node:crypto').randomUUID(), appareil: 'mere', hlc: horlogePair.emettre(), collection, fiche, type: 'trancher', champs: { [b.champ]: b.valeur }, role: 'mere' };
    setMeta('pair_hlc', horlogePair.dernier);
    const seq = +meta('pair_seq', 0) + 1; setMeta('pair_seq', seq);
    tx(() => { db.prepare('INSERT INTO pair_ops(id,json,seq) VALUES(?,?,?)').run(op.id, JSON.stringify(op), seq); pairPublier({ type: 'op', op: Object.assign({}, op, { seq }) }); });
    return { ok: true, id: op.id, seq };
  },
  'GET /admin/etat': (req) => {
    adminOk(req);
    const marque = meta('resync') || null;
    return {
      epoch: +meta('epoch'),
      seq_max: Number(db.prepare('SELECT COALESCE(MAX(seq),0) AS s FROM operations').get().s),
      appareils: db.prepare('SELECT uuid,etiquette,role,etat,dernier_contact,dernier_seq,derive_ms FROM appareils').all(),
      derives: db.prepare('SELECT uuid FROM appareils WHERE derive_ms>?').all(DERIVE_MAX_MS).map((x) => x.uuid),
      conflits_ouverts: db.prepare("SELECT COUNT(*) AS n FROM conflits WHERE etat='ouvert'").get().n,
      resync: { marque, acks: marque ? db.prepare('SELECT appareil FROM acks WHERE marque=?').all(marque).map((x) => x.appareil) : [] },
      reinit_ouverte: meta('reinit_ouverte') === '1',
      nb_operations: Number(db.prepare('SELECT COUNT(*) AS n FROM operations').get().n),
      rep_seq: +meta('rep_seq', 0), rep_n: +meta('rep_n', 0), alertes, restauration: meta('restauration') || null,
      bloques: db.prepare("SELECT k FROM meta WHERE k LIKE 'bloque:%' AND v<>''").all().map((x) => x.k.slice(7)),
    };
  },
  'GET /admin/fiche': (req, b, q) => { adminOk(req); return lire(q.collection, q.id) || { absente: true }; },
  'GET /admin/compte': (req, b, q) => { adminOk(req); return { n: db.prepare('SELECT COUNT(*) AS n FROM fiches WHERE collection=? AND archive=0').get(q.collection).n }; },
  'GET /admin/empreinte': (req) => { adminOk(req); const rows = db.prepare('SELECT collection,id,data,archive FROM fiches ORDER BY collection,id').all(); return { empreinte: sha(JSON.stringify(rows)), n: rows.length }; },
  'GET /admin/conflits': (req) => { adminOk(req); return db.prepare('SELECT * FROM conflits').all(); },
  'POST /admin/trancher': (req, b) => tx(() => {
    adminOk(req);
    const c = db.prepare('SELECT * FROM conflits WHERE id=?').get(b.id);
    if (!c || c.etat !== 'ouvert') throw new Err(422, 'conflit_inconnu', 'Conflit inexistant ou déjà tranché.');
    if (b.decision === 'b') {
      const f = lire(c.collection, c.fiche);
      const val = JSON.parse(c.b);
      const op = { id: 'tranche-' + c.id + '-' + crypto.randomUUID(), collection: c.collection, fiche: c.fiche, type: 'modifier', champs: { [c.champ]: val }, hlc: Date.now() };
      const seq = journaliser(op, op.champs, 'mere');
      f.data[c.champ] = val; f.fieldseq[c.champ] = seq; ecrire(c.collection, c.fiche, f);
    }
    db.prepare("UPDATE conflits SET etat='tranche', decision=? WHERE id=?").run(b.decision, c.id);
    return { ok: true };
  }),
  'POST /admin/referentiel': (req, b) => tx(() => {
    adminOk(req);
    const restaure = b.type === 'restaurer' && !!lire(b.collection, b.fiche); /* la mère remet en activité une fiche qu'elle a archivée (D6, RG-14) */
    const op = { id: 'ref-' + crypto.randomUUID(), collection: b.collection, fiche: b.fiche, type: restaure ? 'restaurer' : (lire(b.collection, b.fiche) ? 'modifier' : 'creer'), champs: b.champs || {}, hlc: Date.now(), vu: {} };
    if (op.type === 'modifier') { const f = lire(b.collection, b.fiche); op.vu = Object.fromEntries(Object.keys(b.champs).map((k) => [k, f.fieldseq[k] || 0])); }
    return traiter(op, { uuid: 'mere', role: 'mere' });
  }),
  'POST /admin/stock': (req, b) => tx(() => {
    adminOk(req);
    return traiter({ id: 'stk-' + crypto.randomUUID(), collection: 'stock', fiche: b.article, type: 'creer', champs: { qte: b.qte }, hlc: Date.now() }, { uuid: 'mere', role: 'mere' });
  }),
  'POST /admin/reinit-fenetre': (req, b) => { adminOk(req); setMeta('reinit_ouverte', b.ouvrir ? 1 : 0); return { ouverte: !!b.ouvrir }; },
  'POST /admin/reinitialiser': (req, b) => {
    adminOk(req);
    /* Deux modes, et le défaut ARCHIVE (décision D6 de la Direction, 09/11/2026, RG-14) : `archiver` passe chaque fiche active des collections d'activité à
       l'état archivé par des opérations `archiver` du journal (propagées aux fileuls, sans purge ni changement d'époque, numérotation intacte) ; `supprimer`
       est le vidage destructif d'origine, qui exige `suppression_physique: true`. Miroir de `Mere.reinitialiser` (mere.dart). */
    const mode = b.mode === undefined ? 'archiver' : String(b.mode);
    if (mode !== 'archiver' && mode !== 'supprimer') throw new Err(422, 'mode_invalide', 'Mode de réinitialisation inconnu : ' + mode + ' (archiver ou supprimer).');
    if (meta('reinit_ouverte') !== '1') throw new Err(403, 'reinit_fermee', 'La réinitialisation est fermée : l’administrateur doit ouvrir la fenêtre.');
    if (b.confirmation !== CLINIQUE) throw new Err(422, 'confirmation_invalide', 'Saisir le nom de la clinique pour confirmer.');
    if (!b.second) throw new Err(422, 'second_profil_requis', 'Un second profil (DAF ou Direction) doit confirmer.');
    const motif = String(b.motif || '').trim();
    if (mode === 'archiver' && !motif) throw new Err(422, 'motif_requis', 'Un motif est obligatoire pour archiver le jeu de démonstration (journalisé, RG-12).');
    if (mode === 'supprimer' && b.suppression_physique !== true) throw new Err(422, 'suppression_physique_non_confirmee', 'La suppression physique contredit RG-14 : la confirmer explicitement (suppression_physique), ou archiver le jeu de démonstration.');
    const sauvegarde = `${DB === ':memory:' ? 'mere' : DB}.avant-reinit-${Date.now()}.bak`;
    db.exec(`VACUUM INTO '${sauvegarde.replace(/'/g, '')}'`);
    if (mode === 'archiver') {
      const conservees = new Set([...ESSENTIELLES, ...Object.keys(FAMILLES).filter((c) => FAMILLES[c] === 'R'), 'identifiants', 'postesClinique', 'deltasCompteurs']);
      const marques = { _archiveLe: new Date().toISOString(), _archivePar: 'mere', _motifArchivage: MOTIF_ARCHIVAGE };
      const archivees = {}; const brouillons = {};
      tx(() => {
        for (const { collection: c } of db.prepare('SELECT DISTINCT collection FROM fiches ORDER BY collection').all()) {
          if (conservees.has(c)) continue;
          for (const { id } of db.prepare('SELECT id FROM fiches WHERE collection=? AND archive=0 ORDER BY id').all(c)) {
            const f = lire(c, id);
            const seq = journaliser({ id: 'archi-m-' + crypto.randomUUID(), collection: c, fiche: id, type: 'modifier', hlc: Date.now() }, marques, 'mere');
            journaliser({ id: 'archi-a-' + crypto.randomUUID(), collection: c, fiche: id, type: 'archiver', hlc: Date.now() }, {}, 'mere');
            if (f.data.statut === 'brouillon') brouillons[c] = (brouillons[c] || 0) + 1;
            f.archive = true; Object.assign(f.data, marques); for (const k of Object.keys(marques)) f.fieldseq[k] = seq;
            ecrire(c, id, f);
            archivees[c] = (archivees[c] || 0) + 1;
          }
        }
        setMeta('reinit_ouverte', 0);
      });
      return { mode, sauvegarde, epoch: +meta('epoch'), archivees, brouillons, total: Object.values(archivees).reduce((a, n) => a + n, 0), motif: MOTIF_ARCHIVAGE };
    }
    /* La suppression physique GARDE ce que l'archivage garde (essentielles du moteur, référentiels de la famille R, comptes, battement, compteurs) ; tout le reste est de l'ACTIVITÉ, archivée comprise.
       Miroir de `Mere.reinitialiser` (mere.dart). Le journal technique part aussi : une seule ligne de trace le remplace (RG-12). */
    const gardees = new Set([...ESSENTIELLES, ...Object.keys(FAMILLES).filter((c) => FAMILLES[c] === 'R'), 'identifiants', 'postesClinique', 'deltasCompteurs']);
    const nFiches = db.prepare(`SELECT COUNT(*) AS n FROM fiches WHERE collection NOT IN (${Array.from(gardees).map(() => '?').join(',')})`).get(...gardees).n;
    tx(() => {
      const liste = Array.from(gardees).map((c) => `'${c}'`).join(',');
      db.exec(`DELETE FROM operations WHERE collection NOT IN (${liste});
               DELETE FROM fiches WHERE collection NOT IN (${liste});
               DELETE FROM resultats; DELETE FROM conflits; DELETE FROM plages; DELETE FROM baux; DELETE FROM acks; DELETE FROM evenements;`);
      db.exec('DELETE FROM portee;');
      setMeta('epoch', +meta('epoch') + 1); setMeta('reinit_ouverte', 0); db.prepare("DELETE FROM meta WHERE k LIKE 'next_patient%'").run(); setMeta(cleSerie(new Date().getFullYear()), 1000); setMeta('marqueur_epoch', 1);
    });
    journalEvenement('alerte', 'administration', `Réinitialisation des données : SUPPRESSION PHYSIQUE du jeu de test : ${nFiches} fiche(s) supprimée(s) ; second profil : ${b.second} ; sauvegarde préalable : ${sauvegarde}`);
    return { mode, sauvegarde, epoch: +meta('epoch'), fiches: nFiches };
  },
};


/* =============================================================================
 * LE PONT VERS LE RELAIS (P2) ET LES MOBILES (P3)
 * Tout ce qui sort est chiffré de bout en bout ; la mère relève le relais, il ne la contacte jamais.
 * ========================================================================== */
const { chiffrer, dechiffrer, nouvelleCle } = require('./crypto');
let CLE;
{ const c = CLE_ARG || meta('cle'); CLE = c ? Buffer.from(c, 'base64') : nouvelleCle(); setMeta('cle', CLE.toString('base64')); }
/* LES SCANS : le dossier de la mère (jamais le relais). Blocs scellés AES-GCM par la clé de clinique ; implémentation de référence : `fichiers-ref.js`. */
const Fichiers = require('./fichiers-ref');
const STOCK = FICHIERS ? new Fichiers.Stock(FICHIERS) : null;
let sauvScans = null;
db.exec('CREATE TABLE IF NOT EXISTS evenements (id INTEGER PRIMARY KEY AUTOINCREMENT, quand INTEGER, niveau TEXT, source TEXT, message TEXT)');
function journalEvenement(niveau, source, message) { db.prepare('INSERT INTO evenements(quand,niveau,source,message) VALUES(?,?,?,?)').run(Date.now(), niveau, source, message); }
const HORSSITE = require('./horssite-mere')({ db, stock: () => STOCK, cle: () => CLE, relais: RELAIS, secretRelais: SECRET_RELAIS, Err,
  evenement: (niveau, source, message) => { try { journalEvenement(niveau, source, message); } catch (e) { /* le journal technique ne bloque jamais la copie */ } } });
const alertes = [];
const alerter = (a) => { alertes.push(Object.assign({ quand: Date.now() }, a)); };
async function rel(methode, chemin, corps) {
  const r = await fetch(RELAIS + chemin, { method: methode, headers: { 'Content-Type': 'application/json', 'x-mere': SECRET_RELAIS }, body: corps ? JSON.stringify(corps) : undefined, signal: AbortSignal.timeout(1500) });
  const j = await r.json();
  if (!r.ok) throw Object.assign(new Error(j.code || 'http_' + r.status), { code: j.code, status: r.status });
  return j;
}
/** Une charge pour un mobile : mise en file PERSISTANTE (rang contigu) puis déposée dans l'ordre. */
function publier(uuid, payload) {
  const n = +meta('sortie_n:' + uuid, 0) + 1; setMeta('sortie_n:' + uuid, n);
  db.prepare('INSERT INTO sortie(appareil,n,enveloppe) VALUES(?,?,?)').run(uuid, n, JSON.stringify(chiffrer(CLE, payload, { id: `m-${uuid}-${n}`, appareil: uuid, dir: 'vers_mobile', n })));
}
async function expedier() {
  for (const r of db.prepare('SELECT * FROM sortie WHERE depose=0 ORDER BY appareil, n').all()) {
    await rel('POST', '/depot', { enveloppe: JSON.parse(r.enveloppe) });
    db.prepare('UPDATE sortie SET depose=1 WHERE appareil=? AND n=?').run(r.appareil, r.n);
  }
}
async function repliquer() {
  if (meta('restauration') === 'en_cours') return;
  if (meta('marqueur_epoch')) {
    const n = +meta('rep_n', 0) + 1;
    await rel('POST', '/depot', { enveloppe: chiffrer(CLE, { type: 'epoch', epoch: +meta('epoch') }, { id: 'journal-' + n, appareil: 'mere', dir: 'journal', n }) });
    setMeta('rep_n', n); setMeta('marqueur_epoch', '');
  }
  const ops = db.prepare('SELECT seq,id,appareil,epoch,hlc,collection,fiche,type,champs,famille FROM operations WHERE seq>? ORDER BY seq LIMIT 100').all(+meta('rep_seq', 0))
    .map((o) => Object.assign({}, o, { seq: Number(o.seq), champs: JSON.parse(o.champs) }));
  if (!ops.length) return;
  const n = +meta('rep_n', 0) + 1;
  await rel('POST', '/depot', { enveloppe: chiffrer(CLE, { type: 'journal', ops }, { id: 'journal-' + n, appareil: 'mere', dir: 'journal', n }) });
  setMeta('rep_n', n); setMeta('rep_seq', ops[ops.length - 1].seq);
}
/* Les DROITS (10/11/2026) : la fiche de droits d'un rôle (`rbac`) et les activités fermées (`modulesActifs`) sont de la configuration que la mère seule écrit. Un mobile
   les reçoit, hors de toute portée de tournée, pour ÉVALUER la matrice comme le poste (le téléphone n'a pas d'autre source) : un instantané complet à la première
   diffusion (un téléphone appairé AVANT cette règle le reçoit aussi), puis chaque opération de ces deux collections. Aucune donnée de santé n'y figure. */
const COLLECTIONS_DROITS = ['rbac', 'modulesActifs'];
function fichesDroits() {
  return db.prepare("SELECT collection,id FROM fiches WHERE collection IN ('rbac','modulesActifs') ORDER BY collection,id").all()
    .map((x) => Object.assign({ collection: x.collection, id: x.id }, lire(x.collection, x.id)));
}
/* LES RÉGLAGES MOBILES (18/11/2026) : l'instantané de configuration (message `droits`) porte aussi les versions de la LISTE BLANCHE des paramètres (déclarés `mobile`, non sensibles,
   famille non réservée). Même message, aucun type nouveau : un téléphone neuf ne verrait sinon que les versions postérieures à son appairage. */
function fichesParametresMobile() {
  return db.prepare("SELECT id FROM fiches WHERE collection='parametres' ORDER BY id").all()
    .map((x) => Object.assign({ collection: 'parametres', id: x.id }, lire('parametres', x.id)))
    .filter((f) => !f.archive && PARAMETRES.autoriseMobile(f.data));
}
function diffuser() {
  for (const a of db.prepare("SELECT uuid FROM appareils WHERE role='mobile' AND etat='actif'").all()) {
    const cur = +meta('sortie_seq:' + a.uuid, -1); if (cur < 0) continue;
    const droitsFaits = meta('droits_ok:' + a.uuid) === '1', parametresFaits = meta('parametres_ok:' + a.uuid) === '1';
    if (!droitsFaits || !parametresFaits) {
      publier(a.uuid, { type: 'droits', fiches: [...(droitsFaits ? [] : fichesDroits()), ...fichesParametresMobile()] });
      setMeta('droits_ok:' + a.uuid, 1); setMeta('parametres_ok:' + a.uuid, 1);
    }
    const ops = db.prepare('SELECT seq,id,appareil,collection,fiche,type,champs FROM operations WHERE seq>? ORDER BY seq LIMIT 100').all(cur);
    if (!ops.length) continue;
    /* L0 : un mobile ne reçoit de la configuration que les paramètres de la LISTE BLANCHE (déclarés `mobile`, non sensibles, famille non réservée : RG-13) ; le reste de
       `parametres`, comme toute autre collection hors de sa portée, ne part pas. */
    const mine = ops.filter((o) => (COLLECTIONS_DROITS.includes(o.collection) ? true : o.collection === 'parametres' ? PARAMETRES.autoriseMobile(JSON.parse(o.champs)) : db.prepare('SELECT 1 FROM portee WHERE appareil=? AND collection=? AND fiche=?').get(a.uuid, o.collection, o.fiche)))
      .map((o) => Object.assign({}, o, { seq: Number(o.seq), champs: JSON.parse(o.champs) }));
    setMeta('sortie_seq:' + a.uuid, Number(ops[ops.length - 1].seq));
    if (mine.length) publier(a.uuid, { type: 'ops', ops: mine });
  }
}
function traiterEnveloppe(uuid, p) {
  if (p.type === 'hello') {
    const c = db.prepare('SELECT * FROM codes WHERE code=?').get(String(p.code || ''));
    if (db.prepare('SELECT 1 FROM appareils WHERE uuid=?').get(uuid)) return;
    if (!c || c.role !== 'mobile' || c.utilise || Date.now() > c.expire) { alerter({ type: 'appareil_inconnu', appareil: uuid }); setMeta('bloque:' + uuid, 'inconnu'); return; }
    db.prepare('UPDATE codes SET utilise=1 WHERE code=?').run(c.code);
    // Le profil et la fonction viennent du CODE (table de la mère), jamais du `hello` : un profil déclaré différent est signalé.
    if (p.profil && p.profil !== c.profil) alerter({ type: 'profil_declare_different', appareil: uuid, declare: String(p.profil), code: c.profil });
    db.prepare("INSERT INTO appareils(uuid,etiquette,role,etat,profil,fonction) VALUES(?,?,'mobile','actif',?,?)").run(uuid, c.etiquette, c.profil || 'soignant', c.fonction || null);
    const annee = new Date().getFullYear(); const debut = reserverRangs(annee, 20, 0); const fin = debut + 19;
    db.prepare('INSERT INTO plages(appareil,nom,debut,fin,annee) VALUES(?,?,?,?,?)').run(uuid, 'patients', debut, fin, annee);
    setMeta('sortie_seq:' + uuid, Number(db.prepare('SELECT COALESCE(MAX(seq),0) AS s FROM operations').get().s));
    publier(uuid, { type: 'bienvenue', epoch: +meta('epoch'), plage: { debut, fin, annee }, profil: c.profil || 'soignant', fonction: c.fonction || null });
    return;
  }
  const app = db.prepare('SELECT * FROM appareils WHERE uuid=?').get(uuid);
  if (!app || app.etat === 'revoque') return;
  if (p.type === 'push') {
    try { publier(uuid, { type: 'accuse', resultats: pousser(app, p).resultats }); }
    catch (e) { if (e instanceof Err) publier(uuid, { type: 'accuse', erreur: e.body.code, epoch_mere: e.body.epoch_mere }); else throw e; }
  }
}
async function relever() {
  const { appareils } = await rel('GET', '/mere/appareils');
  for (const a of appareils) {
    if (meta('bloque:' + a.uuid)) continue;
    const dernier = +meta('recu_n:' + a.uuid, 0);
    if (a.max_n <= dernier) continue;
    const { env } = await rel('GET', `/releve?dir=vers_mere&appareil=${a.uuid}&depuis_n=${dernier}&limite=50`);
    for (const e of env) {
      const attendu = +meta('recu_n:' + a.uuid, 0) + 1;
      if (e.n < attendu) continue;
      if (e.n > attendu) { alerter({ type: 'trou', appareil: a.uuid, attendu, recu: e.n }); setMeta('bloque:' + a.uuid, 'trou'); break; }
      let p; try { p = dechiffrer(CLE, e); } catch (x) { alerter({ type: 'authentification', appareil: a.uuid, n: e.n }); setMeta('bloque:' + a.uuid, 'auth'); break; }
      tx(() => { traiterEnveloppe(a.uuid, p); setMeta('recu_n:' + a.uuid, e.n); });
    }
  }
}
/** Restauration depuis le relais : TOUT est déchiffré et vérifié AVANT la moindre écriture. */
async function restaurer() {
  setMeta('restauration', 'en_cours');
  try {
    const charges = []; let n = 0;
    for (;;) {
      const { env, fin } = await rel('GET', `/releve?dir=journal&appareil=mere&depuis_n=${n}&limite=100`);
      for (const e of env) { if (e.n !== n + 1) throw new Error('trou dans le journal au rang ' + (n + 1)); charges.push(dechiffrer(CLE, e)); n = e.n; }
      if (fin) break;
    }
    if (!charges.length) throw new Error('journal vide');
    let maxSeq = 0; let maxEpoch = 1;
    tx(() => {
      for (const p of charges) {
        if (p.type === 'epoch') {
          const liste = Array.from(ESSENTIELLES).map((c) => `'${c}'`).join(',');
          db.exec(`DELETE FROM operations WHERE collection NOT IN (${liste}); DELETE FROM fiches WHERE collection NOT IN (${liste});`);
          maxEpoch = Math.max(maxEpoch, p.epoch); continue;
        }
        for (const op of p.ops) {
          db.prepare('INSERT INTO operations(seq,id,appareil,epoch,hlc,collection,fiche,type,champs,famille) VALUES(?,?,?,?,?,?,?,?,?,?)')
            .run(op.seq, op.id, op.appareil, op.epoch, op.hlc, op.collection, op.fiche, op.type, JSON.stringify(op.champs), op.famille);
          const f = lire(op.collection, op.fiche) || { data: {}, fieldseq: {}, archive: false };
          if (op.type === 'creer' || op.type === 'modifier') { Object.assign(f.data, op.champs); for (const k of Object.keys(op.champs)) f.fieldseq[k] = op.seq; }
          else if (op.type === 'archiver') f.archive = true; else if (op.type === 'restaurer') f.archive = false;
          else if (op.type === 'sortie') { f.data.qte -= +op.champs.qte; f.fieldseq.qte = op.seq; }
          ecrire(op.collection, op.fiche, f);
          maxSeq = Math.max(maxSeq, op.seq); maxEpoch = Math.max(maxEpoch, op.epoch);
        }
      }
      /* Les séries annuelles se reconstruisent depuis les codes rejoués ; l'année courante garde le plancher de 1000. */
      const an = new Date().getFullYear(); const series = { [an]: 1000 };
      for (const r of db.prepare("SELECT json_extract(data,'$.code') AS c FROM fiches WHERE collection='patients'").all()) {
        const m = /^[A-Z]{2,6}\/?(\d+)\/(\d{2})$/.exec(r.c || ''); if (!m) continue;
        const a = Math.floor(an / 100) * 100 + +m[2]; series[a] = Math.max(series[a] || 0, +m[1]);
      }
      db.prepare("DELETE FROM meta WHERE k LIKE 'next_patient%'").run();
      for (const [a, r] of Object.entries(series)) setMeta(cleSerie(a), r + 1);
      setMeta('rep_seq', maxSeq); setMeta('rep_n', n); setMeta('epoch', maxEpoch + 1);
      db.exec(`INSERT OR REPLACE INTO sqlite_sequence(name,seq) VALUES('operations',${maxSeq})`);
    });
    setMeta('restauration', 'terminee');
  } catch (e) { setMeta('restauration', 'echec: ' + e.message); }
}

/* =============================================================================
 * LE RETOUR DE LA MÈRE EN MODE PAIR (ADR-0006)
 * Pendant son absence, les fileuls se sont échangé leurs opérations dans leurs journaux « pair » au relais. À son retour, la mère les RELÈVE, les rejoue par la règle
 * de fusion de pair.js (même résultat que les fileuls), leur attribue un `seq` qui FAIT FOI (le provisoire tombe), et publie ce résultat dans SON journal pair
 * (appareil « mere ») : les fileuls le relèvent comme celui d'un pair. Les conflits restent MARQUÉS : la mère ne les tranche pas seule, la console (la personne
 * habilitée) le fait par une décision `trancher`, publiée de la même façon.
 * ========================================================================== */
const pairMod = require('./pair');
const copieOrdre = require('./copie-ordre');
db.exec(`CREATE TABLE IF NOT EXISTS pair_ops (id TEXT PRIMARY KEY, json TEXT, seq INTEGER);
  CREATE TABLE IF NOT EXISTS pair_curseurs (appareil TEXT PRIMARY KEY, n INTEGER);
  CREATE TABLE IF NOT EXISTS pair_sortie (n INTEGER PRIMARY KEY, enveloppe TEXT, depose INTEGER DEFAULT 0);`);
const horlogePair = new pairMod.Horloge(() => Date.now());
horlogePair.dernier = +meta('pair_hlc', 0);
function pairOps() { return db.prepare('SELECT json, seq FROM pair_ops').all().map((r) => Object.assign(JSON.parse(r.json), r.seq == null ? {} : { seq: Number(r.seq) })); }
function pairPublier(payload) {
  const n = +meta('pair_n', 0) + 1; setMeta('pair_n', n);
  db.prepare('INSERT INTO pair_sortie(n,enveloppe) VALUES(?,?)').run(n, JSON.stringify(chiffrer(CLE, payload, { id: `pair-mere-${n}`, appareil: 'mere', dir: 'pair', n })));
}
async function pairExpedier() {
  for (const r of db.prepare('SELECT n,enveloppe FROM pair_sortie WHERE depose=0 ORDER BY n').all()) {
    await rel('POST', '/depot', { enveloppe: JSON.parse(r.enveloppe) });
    db.prepare('UPDATE pair_sortie SET depose=1 WHERE n=?').run(r.n);
  }
}
async function pairRelever() {
  const { appareils } = await rel('GET', '/pair/appareils');
  for (const a of appareils.filter((x) => x.uuid !== 'mere')) {
    if (meta('pair_bloque:' + a.uuid)) continue;
    for (;;) {
      const depuis = (db.prepare('SELECT n FROM pair_curseurs WHERE appareil=?').get(a.uuid) || { n: 0 }).n;
      const { env, fin } = await rel('GET', `/releve?dir=pair&appareil=${encodeURIComponent(a.uuid)}&depuis_n=${depuis}&limite=50`);
      if (!env.length) break;
      let attendu = depuis + 1; const nouveaux = [];
      for (const e of env) {
        if (e.n !== attendu) { alerter({ type: 'trou_pair', appareil: a.uuid, attendu, recu: e.n }); setMeta('pair_bloque:' + a.uuid, 'trou'); break; }
        let op; try { op = dechiffrer(CLE, e); } catch (x) { alerter({ type: 'authentification_pair', appareil: a.uuid, n: e.n }); setMeta('pair_bloque:' + a.uuid, 'auth'); break; }
        tx(() => {
          const neuf = db.prepare('INSERT OR IGNORE INTO pair_ops(id,json) VALUES(?,?)').run(op.id, JSON.stringify(op));
          if (neuf.changes) nouveaux.push(op);
          db.prepare('INSERT INTO pair_curseurs(appareil,n) VALUES(?,?) ON CONFLICT(appareil) DO UPDATE SET n=excluded.n').run(a.uuid, e.n);
        });
        horlogePair.recevoir(op.hlc); setMeta('pair_hlc', horlogePair.dernier);
        attendu += 1;
      }
      // le seq qui FAIT FOI : attribué à l'acceptation, dans l'ordre total de la fusion, jamais l'horloge murale
      if (nouveaux.length) {
        const liste = [];
        for (const op of nouveaux.sort(pairMod.comparer)) {
          const seq = +meta('pair_seq', 0) + 1; setMeta('pair_seq', seq);
          db.prepare('UPDATE pair_ops SET seq=? WHERE id=?').run(seq, op.id); liste.push([op.id, seq]);
        }
        pairPublier({ type: 'foi', liste });
      }
      if (fin || attendu === depuis + 1) break;
    }
  }
}

/* PRD relais consultable : la COPIE consolidée de la mère (état fusionné des fiches de famille A, un lot par tour qui a des changements, sens « copie », appareil « mere »). */
db.exec(`CREATE TABLE IF NOT EXISTS copie_sortie (n INTEGER PRIMARY KEY, enveloppe TEXT, depose INTEGER DEFAULT 0);
  CREATE TABLE IF NOT EXISTS copie_etat (cle TEXT PRIMARY KEY, empreinte TEXT);`);
async function pairCopie() {
  const ops = pairOps(); const fiches = pairMod.etat(ops, pairMod.droitsBanc).fiches; const ordres = copieOrdre.ordresDesFiches(ops); const lot = []; const empreintes = [];
  for (const [cle, f] of Object.entries(fiches)) {
    const i = cle.indexOf('/'); const col = cle.slice(0, i);
    if (pairMod.FAMILLES[col] !== 'A') continue;
    const charge = copieOrdre.chargeCopie(cle, f, ordres); const texte = copieOrdre.contenu(charge);
    const deja = db.prepare('SELECT empreinte FROM copie_etat WHERE cle=?').get(cle);
    if (deja && deja.empreinte === texte) continue;
    lot.push(charge); empreintes.push([cle, texte]);
  }
  if (lot.length) {
    tx(() => {
      const n = +meta('copie_n', 0) + 1; setMeta('copie_n', n);
      db.prepare('INSERT INTO copie_sortie(n,enveloppe) VALUES(?,?)').run(n, JSON.stringify(chiffrer(CLE, { lot }, { id: `copie-mere-${n}`, appareil: 'mere', dir: 'copie', n })));
      for (const [cle, texte] of empreintes) db.prepare('INSERT INTO copie_etat(cle,empreinte) VALUES(?,?) ON CONFLICT(cle) DO UPDATE SET empreinte=excluded.empreinte').run(cle, texte);
    });
  }
  for (const r of db.prepare('SELECT n,enveloppe FROM copie_sortie WHERE depose=0 ORDER BY n').all()) {
    await rel('POST', '/depot', { enveloppe: JSON.parse(r.enveloppe) });
    db.prepare('UPDATE copie_sortie SET depose=1 WHERE n=?').run(r.n);
  }
}

function demarrerPont() {
  if (!RELAIS) return;
  const tour = (nom, f, ms) => { let occupe = false; setInterval(async () => { if (occupe) return; occupe = true; try { await f(); } catch (e) { /* relais injoignable : on réessaie */ } occupe = false; }, ms); };
  if (RESTAURER && !+db.prepare('SELECT COUNT(*) AS n FROM operations').get().n) restaurer();
  tour('relever', () => (meta('restauration') === 'en_cours' ? null : relever()), 250);
  tour('diffuser', () => { diffuser(); return expedier(); }, 250);
  tour('repliquer', repliquer, 250);
  tour('pair', async () => { await pairRelever(); await pairExpedier(); }, 250);
  tour('copie', pairCopie, 500);
  tour('battement', async () => {
    await rel('POST', '/mere/battement', {});
    const indicateurs = { patients_actifs: db.prepare("SELECT COUNT(*) AS n FROM fiches WHERE collection='patients' AND archive=0").get().n,
      seq_max: Number(db.prepare('SELECT COALESCE(MAX(seq),0) AS s FROM operations').get().s), retard_replication: Number(db.prepare('SELECT COALESCE(MAX(seq),0) AS s FROM operations').get().s) - +meta('rep_seq', 0) };
    /* Lot RLS-SYNC : l'état de synchronisation des fileuls (compteurs et horodatages seulement), au plus toutes les 2 s. Illisible : OMIS, le relais dit « non publié ». */
    const fileuls = fileulsPublies(); if (fileuls) indicateurs.fileuls = fileuls;
    await rel('POST', '/mere/indicateurs', { indicateurs });
  }, 300);
}

/* LOT RLS-SYNC : ce que la mère publie de ses fileuls : un poste par ligne, son nom technique, son dernier contact, son retard de journal, ses conflits ouverts, ses demandes d'import
   en attente. JAMAIS un identifiant de patient, un nom ni un libellé : la liste blanche est celle de synchro.js, appliquée une dernière fois par `assainir`. */
const SYNCHRO = require('./synchro');
const INTERVALLE_FILEULS_MS = 2000; let fileulsCache = null; let fileulsLe = 0;
function fileulsPublies() {
  const maintenant = Date.now();
  if (fileulsCache && maintenant - fileulsLe < INTERVALLE_FILEULS_MS) return fileulsCache;
  try {
    const seqMax = Number(db.prepare('SELECT COALESCE(MAX(seq),0) AS s FROM operations').get().s);
    const conflits = Object.fromEntries(db.prepare("SELECT appareil, COUNT(*) AS n FROM conflits WHERE etat='ouvert' GROUP BY appareil").all().map((c) => [c.appareil, Number(c.n)]));
    const demandes = {};
    for (const f of db.prepare("SELECT id, data FROM fiches WHERE collection='demandesImport' AND archive=0").all()) {
      const d = JSON.parse(f.data);
      if (d.statut === 'archive' || d.etat !== 'en_attente') continue;
      const o = db.prepare("SELECT appareil FROM operations WHERE collection='demandesImport' AND fiche=? ORDER BY seq LIMIT 1").get(f.id);
      if (o) demandes[o.appareil] = (demandes[o.appareil] || 0) + 1;
    }
    const brut = db.prepare("SELECT uuid, etiquette, dernier_contact, dernier_seq FROM appareils WHERE etat='actif' AND role<>'mobile' ORDER BY etiquette, uuid").all().map((p) => SYNCHRO.construire({
      etiquette: p.etiquette, uuid: p.uuid, dernierContact: p.dernier_contact == null ? null : Number(p.dernier_contact), dernierSeq: Number(p.dernier_seq || 0), seqMax,
      conflitsOuverts: conflits[p.uuid] || 0, demandesEnAttente: demandes[p.uuid] || 0 }));
    fileulsCache = SYNCHRO.assainir(brut); fileulsLe = maintenant;
    return fileulsCache;
  } catch (e) { return null; }
}

/* --- fichiers numérisés (référence) ---------------------------------------------------- */
const fStock = () => { if (!STOCK) throw new Err(503, 'fichiers_non_configures', 'Le dossier des scans n’est pas configuré sur la mère.', { geste: 'Régler le dossier des scans dans les paramètres de la mère.' }); return STOCK; };
function fRefus(f) { try { return f(); } catch (e) { if (e instanceof Fichiers.Refus) throw new Err(e.code === 'FICHIER_ALTERE' ? 409 : 422, e.code, e.motif, { geste: e.geste }); throw e; } }
function fAppareil(req) { const a = auth(req); if (a.role === 'mobile') throw new Err(403, 'mobile_sans_scans', 'Un téléphone ne reçoit ni courrier ni document de dossier patient (RG-13).', { geste: 'Utiliser un poste.' }); return a; }
const fInfo = () => { const s = fStock(); return { dossier: s.dossier, fichiers: s.nombre(), octets: s.octets(), tailleMax: Fichiers.TAILLE_DEFAUT }; };
const fEtat = (h) => { const s = fStock(); return { present: s.existe(h), recus: s.blocsRecus(h) }; };
function fRecevoir(appareil, b, scelle) {
  const s = fStock(); let c;
  if (scelle) {
    const e = b.enveloppe; if (!e) throw new Err(400, 'enveloppe_absente', 'Le bloc doit être scellé avec la clé de clinique.');
    if (e.appareil !== appareil || e.dir !== 'fichier') throw new Err(403, 'enveloppe_deplacee', 'Enveloppe émise par un autre appareil ou pour un autre usage.');
    try { c = dechiffrer(CLE, e); } catch (x) { throw new Err(400, 'enveloppe_alteree', 'Le bloc ne s’authentifie pas : altéré, ou scellé avec une autre clé.'); }
  } else { c = b.charge; if (!c) throw new Err(400, 'charge_absente', 'Charge absente.'); }
  return fRefus(() => {
    if (c.rattacher) { s.deposer(Buffer.from(c.b64, 'base64'), c.sha, c.nom); return { recu: 1, complet: true }; }
    return s.recevoirBloc(c, Fichiers.TAILLE_DEFAUT);
  });
}
function fServir(appareil, q, scelle) {
  const s = fStock(); const i = parseInt(q.i || '0', 10) || 0;
  const r = fRefus(() => s.bloc(q.sha || '', i));
  if (!r) throw new Err(404, 'fichier_absent', 'La mère ne détient pas ce fichier.', { geste: 'Vérifier le dossier des scans de la mère (contrôle, restauration).' });
  const charge = { sha: q.sha, nom: r.nom, taille: r.taille, index: i, total: r.total, b64: r.octets.toString('base64') };
  return scelle ? { enveloppe: chiffrer(CLE, charge, { id: `fichier-${q.sha}-${i}`, appareil, dir: 'fichier', n: i }) } : { charge };
}
function fSauvegarder(dest) { if (!STOCK) return null; return fRefus(() => STOCK.sauvegarder(dest || path.join(DOSSIER_SAUV, 'scans'))); }

const serveur = http.createServer((req, res) => {
  const chunks = [];
  req.on('data', (c) => chunks.push(c));
  req.on('end', async () => {
    const u = new URL(req.url, 'http://x');
    const q = Object.fromEntries(u.searchParams);
    let body = {};
    try { body = chunks.length ? JSON.parse(Buffer.concat(chunks).toString()) : {}; } catch (e) { /* corps vide */ }
    const h = routes[req.method + ' ' + u.pathname];
    let status = 200; let out;
    try {
      if (!h) throw new Err(404, 'route_inconnue', 'Route inconnue.');
      out = await h(req, body, q);
    } catch (e) {
      if (e instanceof Err) { status = e.status; out = e.body; } else { status = 500; out = { code: 'erreur_interne', motif: String(e && e.message) }; }
    }
    const txt = JSON.stringify(out);
    res.writeHead(status, { 'Content-Type': 'application/json', 'Content-Length': Buffer.byteLength(txt) });
    res.end(txt);
  });
});
serveur.listen(PORT, '127.0.0.1', () => { demarrerPont(); if (process.send) process.send({ pret: true, port: serveur.address().port }); });
process.on('SIGTERM', () => process.exit(0));
