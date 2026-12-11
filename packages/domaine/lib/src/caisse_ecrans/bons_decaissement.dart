/// BONS DE DÉCAISSEMENT (M8, écran `m8-bons-decaissement`, demande de la Direction du 11/12/2026).
///
/// Un bon de décaissement (BD-AAAA-NNNN) AUTORISE une sortie de fonds AVANT qu'elle n'ait lieu : l'émetteur le saisit, la DAF le VISE, la Direction générale
/// l'APPROUVE, le caissier le DÉCAISSE. Chaque visa est un geste réservé (`bd_viser_daf`, `bd_approuver_dg`, `bd_decaisser`) ; les rôles par défaut de ces
/// gestes sont une proposition à valider.
///
///  * Montants : HT, AIB et NET (= HT − AIB), le net en chiffres et en lettres. Le taux d'AIB vient du paramètre `aib.tauxPrestations` (modifiable sur le bon,
///    borné par `aibControlerTaux`) ; il ne s'applique JAMAIS à un patient (un remboursement à un patient n'est pas une prestation).
///  * Le décaissement écrit une écriture ÉQUILIBRÉE (RG-10) en BROUILLON : débit de la charge (HT), crédit de la trésorerie (net), crédit du compte d'AIB
///    retenu (AIB). Aucun compte n'est écrit ici : la charge est choisie au plan comptable, la trésorerie et le compte d'AIB sont passés par l'appelant.
///  * En espèces, la sortie passe par la session de caisse (plafond de décaissement compris) ; l'écriture complémentaire ne porte alors que l'AIB.
///  * Un bon ne se supprime pas (RG-14) : il se REJETTE ou s'ANNULE, motif obligatoire ; un bon décaissé ne se modifie plus.
///
/// Fonctions PURES ; un refus se nomme (code, motif, geste).
library;

import '../comptabilite/aib_taux.dart' show aibControlerTaux, aibMontant;
import '../comptabilite/cpa_ecritures.dart' show CpaRefus, cpaGardeEcriture;
import '../comptabilite/cpa_referentiels.dart' show CpaFiche, cpaCompteLibelle, cpaMontant;
import '../droits/gestes_reserves.dart' show gesteBdApprouverDg, gesteBdDecaisser, gesteBdViserDaf;
import '../format/format_fr.dart' show montantEnLettres;
import '../hospitalisation/hos_passerelles.dart' show RefusHosMat;
import '../numerotation/numerotation.dart' show numeroSuivant;

typedef FicheBd = Map<String, Object?>;

String _t(Object? v) => '${v ?? ''}'.trim();
double _n(Object? v) => v is num ? v.toDouble() : (double.tryParse(_t(v).replaceAll(',', '.').replaceAll(' ', '').replaceAll(' ', '')) ?? 0);

// ---------------------------------------------------------------------------------------------------------------------------------------------
// RÉFÉRENTIELS
// ---------------------------------------------------------------------------------------------------------------------------------------------

const String bdBrouillon = 'brouillon';
const String bdSoumis = 'soumis';
const String bdVise = 'vise';
const String bdApprouve = 'approuve';
const String bdDecaisse = 'decaisse';
const String bdRejete = 'rejete';
const String bdAnnule = 'annule';

/// Les états du bon. « Validé » est l'état approuvé par la Direction générale : il attend le caissier.
const List<({String code, String libelle})> bdEtats = [
  (code: bdBrouillon, libelle: 'Brouillon'),
  (code: bdSoumis, libelle: 'En attente du visa DAF'),
  (code: bdVise, libelle: 'En attente de l’approbation DG'),
  (code: bdApprouve, libelle: 'Validé, à décaisser'),
  (code: bdDecaisse, libelle: 'Décaissé'),
  (code: bdRejete, libelle: 'Rejeté'),
  (code: bdAnnule, libelle: 'Annulé'),
];

String bdLibelleEtat(String c) => bdEtats.where((e) => e.code == c).map((e) => e.libelle).firstOrNull ?? c;

/// L'état d'un bon (un bon sans état est un brouillon).
String bdEtat(FicheBd b) => _t(b['etat']).isEmpty ? bdBrouillon : _t(b['etat']);

/// Un bon EN ATTENTE : soumis, visé ou approuvé (il reste un geste à faire).
bool bdEnAttente(FicheBd b) => const {bdSoumis, bdVise, bdApprouve}.contains(bdEtat(b));

/// Un bon se MODIFIE tant qu'il n'a reçu aucun visa : brouillon ou soumis.
bool bdModifiable(FicheBd b) => const {bdBrouillon, bdSoumis}.contains(bdEtat(b));

/// Les journaux de sortie (d'où partent les fonds).
const List<({String code, String libelle})> bdJournaux = [
  (code: 'caisse_principale', libelle: 'Caisse principale'),
  (code: 'menue_caisse', libelle: 'Menue caisse'),
  (code: 'mobile_money', libelle: 'Mobile money'),
  (code: 'banque', libelle: 'Banque'),
];

/// Les modes de paiement.
const List<({String code, String libelle})> bdModes = [
  (code: 'especes', libelle: 'Espèces'),
  (code: 'mobile_money', libelle: 'Mobile money'),
  (code: 'cheque', libelle: 'Chèque'),
  (code: 'virement', libelle: 'Virement'),
];

/// Les types de bénéficiaire. Le patient n'est jamais soumis à l'AIB ; le personnel non plus par défaut (le taux par défaut ne s'applique qu'aux tiers
/// fournisseurs et prestataires).
const List<({String code, String libelle, bool aibParDefaut})> bdBeneficiaires = [
  (code: 'fournisseur', libelle: 'Fournisseur', aibParDefaut: true),
  (code: 'prestataire', libelle: 'Prestataire de services', aibParDefaut: true),
  (code: 'personnel', libelle: 'Membre du personnel', aibParDefaut: false),
  (code: 'patient', libelle: 'Patient (remboursement)', aibParDefaut: false),
  (code: 'autre', libelle: 'Autre tiers', aibParDefaut: false),
];

String bdLibelle(List<({String code, String libelle})> l, String c) => l.where((e) => e.code == c).map((e) => e.libelle).firstOrNull ?? c;

/// Le taux d'AIB PROPOSÉ pour un type de bénéficiaire : le taux général des prestations pour un fournisseur ou un prestataire, 0 sinon.
double bdTauxAibParDefaut(String typeBeneficiaire, double tauxPrestations) =>
    bdBeneficiaires.where((e) => e.code == typeBeneficiaire).map((e) => e.aibParDefaut).firstOrNull == true ? tauxPrestations : 0;

/// Le numéro suivant de la série `caisse.bons-decaissement` (BD-AAAA-NNNN, remise à un chaque année).
String bdNumeroSuivant(String date, Iterable<FicheBd> existants) => numeroSuivant('caisse.bons-decaissement', date: date, existants: existants);

// ---------------------------------------------------------------------------------------------------------------------------------------------
// MONTANTS
// ---------------------------------------------------------------------------------------------------------------------------------------------

typedef BdMontants = ({int ht, double taux, int aib, int net, String netEnLettres});

/// HT, AIB et NET d'un bon. Le taux est ramené à 0 pour un patient (jamais d'AIB sur un patient).
BdMontants bdMontants({required Object? montantHt, required Object? tauxAib, required String typeBeneficiaire}) {
  final ht = _n(montantHt).round();
  final taux = typeBeneficiaire == 'patient' ? 0.0 : _n(tauxAib);
  final aib = taux <= 0 ? 0 : aibMontant(ht, taux);
  final net = ht - aib;
  return (ht: ht, taux: taux, aib: aib, net: net, netEnLettres: montantEnLettres(net));
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// SAISIE
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Le refus d'une SAISIE de bon, ou `null`. [compteCharge] : le compte de charge choisi au plan (classe 6 ou immobilisation de classe 2).
RefusHosMat? bdRefusSaisie({
  required String typeBeneficiaire,
  required String beneficiaire,
  required String motif,
  required Object? montantHt,
  required Object? tauxAib,
  required String compteCharge,
  required String journal,
  required String mode,
}) {
  if (typeBeneficiaire.trim().isEmpty) return const RefusHosMat('BD_TYPE_BENEFICIAIRE', 'Le bon ne dit pas qui reçoit les fonds.', 'Choisir le type de bénéficiaire.');
  if (beneficiaire.trim().isEmpty) return const RefusHosMat('BD_BENEFICIAIRE', 'Le bon ne nomme pas le bénéficiaire.', 'Saisir le nom du bénéficiaire.');
  if (motif.trim().isEmpty) return const RefusHosMat('BD_MOTIF', 'Le bon ne porte pas son motif.', 'Saisir le motif de la dépense.');
  final ht = _n(montantHt);
  if (ht <= 0) return const RefusHosMat('BD_MONTANT', 'Le montant hors taxes doit être positif.', 'Saisir le montant HT.');
  final taux = _n(tauxAib);
  if (typeBeneficiaire == 'patient' && taux > 0) {
    return const RefusHosMat('BD_AIB_PATIENT', 'L’AIB ne s’applique pas à un patient : un remboursement n’est pas une prestation.', 'Ramener le taux d’AIB à 0.');
  }
  if (taux > 0) {
    final m = aibControlerTaux(taux);
    if (m != null) return RefusHosMat('BD_AIB_TAUX', m, 'Corriger le taux d’AIB.');
  }
  final c = compteCharge.trim();
  if (c.isEmpty) return const RefusHosMat('BD_COMPTE', 'Le bon n’est imputé à aucun compte.', 'Choisir le compte de charge au plan comptable.');
  if (!c.startsWith('6') && !c.startsWith('2')) {
    return RefusHosMat('BD_COMPTE_CLASSE', 'Le compte $c n’est ni une charge (classe 6) ni une immobilisation (classe 2).', 'Choisir un compte de charge.');
  }
  if (journal.trim().isEmpty) return const RefusHosMat('BD_JOURNAL', 'Le bon ne dit pas d’où partent les fonds.', 'Choisir le journal de sortie.');
  if (mode.trim().isEmpty) return const RefusHosMat('BD_MODE', 'Le bon ne porte pas son mode de paiement.', 'Choisir le mode de paiement.');
  if (mode == 'especes' && !const {'caisse_principale', 'menue_caisse'}.contains(journal)) {
    return const RefusHosMat('BD_MODE_JOURNAL', 'Un paiement en espèces sort d’une caisse.', 'Choisir la caisse principale ou la menue caisse.');
  }
  if (mode != 'especes' && const {'caisse_principale', 'menue_caisse'}.contains(journal)) {
    return const RefusHosMat('BD_MODE_JOURNAL', 'Une caisse ne paie qu’en espèces.', 'Choisir le mode « Espèces », ou la banque ou le mobile money.');
  }
  return null;
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// CIRCUIT
// ---------------------------------------------------------------------------------------------------------------------------------------------

const String bdActionSoumettre = 'soumettre';
const String bdActionViser = 'viser';
const String bdActionApprouver = 'approuver';
const String bdActionDecaisser = 'decaisser';
const String bdActionRejeter = 'rejeter';
const String bdActionAnnuler = 'annuler';

/// Le geste réservé qu'exige une [action] sur un bon dans l'état [etat], ou `null` (soumettre et annuler un brouillon relèvent du droit d'écrire sur l'écran).
/// Un rejet est un geste du visa en cours : la DAF rejette un bon soumis, la DG un bon visé.
String? bdGesteRequis(String etat, String action) {
  switch (action) {
    case bdActionViser:
      return gesteBdViserDaf;
    case bdActionApprouver:
      return gesteBdApprouverDg;
    case bdActionDecaisser:
      return gesteBdDecaisser;
    case bdActionRejeter:
      return etat == bdVise ? gesteBdApprouverDg : gesteBdViserDaf;
  }
  return null;
}

/// L'état APRÈS [action], ou un refus nommé. Rejeter et annuler exigent un [motif]. Le décaissement en espèces au-delà du [plafond] de la caisse est refusé.
({String? etat, RefusHosMat? refus}) bdTransition(FicheBd b, String action, {String motif = '', int? plafond}) {
  final e = bdEtat(b);
  ({String? etat, RefusHosMat? refus}) non(String code, String m, String g) => (etat: null, refus: RefusHosMat(code, m, g));
  ({String? etat, RefusHosMat? refus}) oui(String s) => (etat: s, refus: null);
  switch (action) {
    case bdActionSoumettre:
      return e == bdBrouillon ? oui(bdSoumis) : non('BD_DEJA_SOUMIS', 'Le bon est déjà ${bdLibelleEtat(e).toLowerCase()}.', 'Aucun geste à faire.');
    case bdActionViser:
      return e == bdSoumis ? oui(bdVise) : non('BD_VISA_HORS_ORDRE', 'Seul un bon soumis se vise (état : ${bdLibelleEtat(e)}).', 'Soumettre le bon d’abord.');
    case bdActionApprouver:
      return e == bdVise ? oui(bdApprouve) : non('BD_APPROBATION_HORS_ORDRE', 'La DG approuve un bon visé par la DAF (état : ${bdLibelleEtat(e)}).', 'Obtenir le visa DAF d’abord.');
    case bdActionDecaisser:
      if (e != bdApprouve) return non('BD_NON_APPROUVE', 'Seul un bon approuvé par la DG se décaisse (état : ${bdLibelleEtat(e)}).', 'Obtenir l’approbation DG.');
      if (_t(b['mode']) == 'especes' && plafond != null && plafond > 0) {
        final net = _n(b['net']).round();
        if (net > plafond) {
          return non('BD_PLAFOND', 'Le net ($net F) dépasse le plafond de décaissement de la caisse ($plafond F).', 'Payer par chèque ou virement, ou relever le plafond.');
        }
      }
      return oui(bdDecaisse);
    case bdActionRejeter:
      if (!const {bdSoumis, bdVise}.contains(e)) return non('BD_REJET_HORS_ORDRE', 'Seul un bon en attente de visa se rejette (état : ${bdLibelleEtat(e)}).', 'Annuler le bon s’il n’est plus voulu.');
      if (motif.trim().isEmpty) return non('BD_MOTIF_REJET', 'Un rejet porte son motif.', 'Saisir le motif du rejet.');
      return oui(bdRejete);
    case bdActionAnnuler:
      if (const {bdDecaisse, bdRejete, bdAnnule}.contains(e)) return non('BD_CLOS', 'Le bon est ${bdLibelleEtat(e).toLowerCase()} : il ne s’annule plus.', 'Une sortie décaissée se corrige par une écriture.');
      if (motif.trim().isEmpty) return non('BD_MOTIF_ANNULATION', 'Une annulation porte son motif.', 'Saisir le motif de l’annulation.');
      return oui(bdAnnule);
  }
  return non('BD_ACTION', 'Geste inconnu : $action.', 'Choisir un geste du circuit.');
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// ÉCRITURES
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// L'écriture du DÉCAISSEMENT, en BROUILLON et équilibrée (RG-10, contrôlée avant de rendre).
///
/// [tresorerie] : la fiche du compte de trésorerie de sortie (collection `banques`), ou `null` quand la sortie passe par la session de caisse (espèces) : la
/// session écrit déjà débit charge / crédit caisse du NET, l'écriture rendue ne porte alors QUE l'AIB (débit charge, crédit [compteAib]).
/// [compteAib] : le compte d'AIB retenu (paramètre de la clinique). La garde de l'exercice clos refuse AVANT toute écriture.
List<CpaFiche> bdEcrituresDecaissement(FicheBd b, {CpaFiche? tresorerie, required String compteAib, Iterable<CpaFiche> exercices = const []}) {
  final date = _t(b['decaisseLe']).isNotEmpty ? _t(b['decaisseLe']).substring(0, 10) : _t(b['date']);
  final garde = cpaGardeEcriture(date, exercices: exercices);
  if (garde != null) throw CpaRefus('Écriture refusée.', garde);
  final ht = _n(b['montantHt']).round();
  final aib = _n(b['aib']).round();
  final net = _n(b['net']).round();
  if (ht - aib != net) throw CpaRefus('Écriture refusée.', 'Le net ($net) ne vaut pas HT ($ht) moins AIB ($aib).');
  final caisse = tresorerie == null || tresorerie['nature'] == 'caisse';
  final base = <String, Object?>{
    'numero': b['numero'],
    'date': date,
    'journal': caisse ? 'CAI' : 'BQE',
    'journalLibelle': caisse ? 'Journal de caisse-dépenses' : 'Journal de banque',
    'libelle': 'BD ${b['numero']} : ${_t(b['motif'])}',
    'pieceId': b['id'],
    'pieceNumero': b['numero'],
    'origine': 'Bon de décaissement',
    'statut': 'brouillon',
  };
  final charge = _t(b['compteCharge']);
  final lignes = <CpaFiche>[
    if (tresorerie != null) ...[
      {...base, 'compte': charge, 'compteLibelle': cpaCompteLibelle(charge), 'debit': ht, 'credit': 0},
      {
        ...base,
        'compte': tresorerie['compteComptable'],
        'compteLibelle': '${tresorerie['intitule']}',
        'libelle': 'Décaissement BD ${b['numero']} : ${b['beneficiaire']}',
        'debit': 0,
        'credit': net,
      },
    ] else if (aib > 0)
      {...base, 'compte': charge, 'compteLibelle': cpaCompteLibelle(charge), 'libelle': 'AIB retenue, BD ${b['numero']}', 'debit': aib, 'credit': 0},
    if (aib > 0) {...base, 'compte': compteAib, 'compteLibelle': cpaCompteLibelle(compteAib), 'libelle': 'AIB retenue, BD ${b['numero']}', 'debit': 0, 'credit': aib},
  ];
  final d = lignes.fold<double>(0, (a, l) => a + _n(l['debit']));
  final c = lignes.fold<double>(0, (a, l) => a + _n(l['credit']));
  if (d != c) throw CpaRefus('Écriture refusée.', 'Débit ${cpaMontant(d)} contre crédit ${cpaMontant(c)}.');
  return lignes;
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// INDICATEURS
// ---------------------------------------------------------------------------------------------------------------------------------------------

typedef BdIndicateurs = ({int enAttente, int aDecaisser, double montantADecaisser, double decaisseMois, int nbDecaisseMois, int nbRefuses, double montantRefuse});

/// Les indicateurs de l'écran sur les bons non archivés [rows] : en attente de visa, à décaisser (et leur net), décaissé dans le mois de [jour], et les bons
/// rejetés ou annulés (leur net n'est jamais sorti de la caisse : on le compte à part, il ne se lit ni comme une dépense ni comme un engagement).
BdIndicateurs bdIndicateurs(Iterable<FicheBd> rows, String jour) {
  final mois = jour.length >= 7 ? jour.substring(0, 7) : jour;
  var att = 0, aDec = 0, nbMois = 0, nbRef = 0;
  var mAdec = 0.0, mMois = 0.0, mRef = 0.0;
  for (final b in rows) {
    final e = bdEtat(b);
    if (e == bdSoumis || e == bdVise) att++;
    if (e == bdApprouve) {
      aDec++;
      mAdec += _n(b['net']);
    }
    if (e == bdDecaisse && _t(b['decaisseLe']).startsWith(mois)) {
      nbMois++;
      mMois += _n(b['net']);
    }
    if (e == bdRejete || e == bdAnnule) {
      nbRef++;
      mRef += _n(b['net']);
    }
  }
  return (enAttente: att, aDecaisser: aDec, montantADecaisser: mAdec, decaisseMois: mMois, nbDecaisseMois: nbMois, nbRefuses: nbRef, montantRefuse: mRef);
}
