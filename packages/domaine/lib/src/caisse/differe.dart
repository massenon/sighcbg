/// LE RÈGLEMENT DIFFÉRÉ À L'ÉMISSION (Direction, 01/12/2026).
///
/// Le règlement mixte reste d'UN SEUL JOUR (règle du 20/11/2026, §13) ; le différé en est la PRÉCISION, non l'exception : c'est le RESTE DÛ d'une facture, porté par un ENGAGEMENT DE PAIEMENT daté posé à
/// l'émission (même format que l'engagement de l'écran « Reliquats »). La facture naît `partielle` ou `impayee` comme avant ; les prestations non réglées restent bloquées (une prestation n'est
/// débloquée que lorsque sa ligne est entièrement payée : le moteur de blocage ne change pas).
///
/// Refus nommés : `DIFFERE_RESERVE` (geste `caisse_accorder_differe`), `DIFFERE_SANS_PATIENT`, `DIFFERE_SANS_RESTE`, `DIFFERE_ECHEANCE_INVALIDE`, `DIFFERE_TROP_LONG`
/// (paramètre `caisse.differeJoursMax`), `DIFFERE_AU_DESSUS_DU_PLAFOND` (paramètre `caisse.differePlafondMontant`, 0 = aucun plafond).
library;

import '../droits/gestes_reserves.dart' show DroitsGestes, gesteCaisseAccorderDiffere;
import 'emission.dart' show RefusEmission;

const String codeDiffereReserve = 'DIFFERE_RESERVE';
const String codeDiffereSansPatient = 'DIFFERE_SANS_PATIENT';
const String codeDiffereSansReste = 'DIFFERE_SANS_RESTE';
const String codeDiffereEcheanceInvalide = 'DIFFERE_ECHEANCE_INVALIDE';
const String codeDiffereTropLong = 'DIFFERE_TROP_LONG';
const String codeDiffereAuDessusDuPlafond = 'DIFFERE_AU_DESSUS_DU_PLAFOND';

String _fr(String iso) {
  final p = iso.split('-');
  return p.length == 3 ? '${p[2]}/${p[1]}/${p[0]}' : iso;
}

String _montant(num v) {
  final s = (v == v.roundToDouble() ? v.round() : v).toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0 && s[i - 1] != '-') b.write(' ');
    b.write(s[i]);
  }
  return '$b FCFA';
}

/// Le contrôle d'un règlement différé à l'émission : le refus nommé, ou `null`.
///
///  * [role], [gestes] : le geste réservé `caisse_accorder_differe` ;
///  * [patientIdentifie] : un dossier patient (ni client libre, ni opération détachée) ;
///  * [resteDu] : la somme des restes dus des pièces émises ; [dateFacture] et [dateEcheance] : dates ISO `AAAA-MM-JJ` ;
///  * [joursMax] : `caisse.differeJoursMax` ; [plafond] : `caisse.differePlafondMontant` (0 ou moins : aucun plafond).
RefusEmission? refusDiffere({
  required DroitsGestes gestes,
  required String role,
  required bool patientIdentifie,
  required num resteDu,
  required String dateFacture,
  required String dateEcheance,
  required int joursMax,
  required num plafond,
}) {
  if (!gestes.peut(role, gesteCaisseAccorderDiffere)) {
    return const RefusEmission(codeDiffereReserve, 'Accorder un règlement différé est le geste réservé « Accorder un règlement différé » : votre rôle ne le détient pas.',
        geste: 'Régler la facture en entier, ou la faire émettre par un rôle qui détient le geste caisse_accorder_differe.');
  }
  if (!patientIdentifie) {
    return const RefusEmission(codeDiffereSansPatient, 'Un règlement différé exige un dossier patient : la vente au comptoir (client libre, opération détachée du dossier) ne peut pas être à crédit.',
        geste: 'Choisir un patient du répertoire, ou régler la vente en entier.');
  }
  if (resteDu <= 0) {
    return const RefusEmission(codeDiffereSansReste, 'Aucun reste dû à différer : le montant réglé couvre la part du patient.',
        geste: 'Décocher « Règlement différé », ou diminuer le montant réglé.');
  }
  final d0 = DateTime.tryParse(dateFacture);
  final d1 = DateTime.tryParse(dateEcheance);
  if (d0 == null || d1 == null || !d1.isAfter(d0)) {
    return RefusEmission(codeDiffereEcheanceInvalide, 'La date de règlement promise doit être postérieure à la date de la facture (${_fr(dateFacture)}).',
        geste: 'Saisir « Reste dû à régler avant le » après la date de la facture.');
  }
  final jours = d1.difference(d0).inDays;
  if (jours > joursMax) {
    return RefusEmission(codeDiffereTropLong, 'Le règlement différé est de $jours jours : il dépasse la durée maximale de $joursMax jours (valeur d’attente, à valider par la Direction).',
        geste: 'Avancer la date promise, ou faire régler la durée maximale aux paramètres de caisse.');
  }
  if (plafond > 0 && resteDu > plafond) {
    return RefusEmission(codeDiffereAuDessusDuPlafond, 'Le reste dû de ${_montant(resteDu)} dépasse le plafond du règlement différé de ${_montant(plafond)} par facture.',
        geste: 'Augmenter le montant réglé, ou faire régler le plafond aux paramètres de caisse.');
  }
  return null;
}

/// L'ENGAGEMENT DE PAIEMENT posé à l'émission : le même format que celui de l'écran « Reliquats » (`date`, `modalite`, `tranches`, `recuPar`, `observation`, `prisLe`, `montant`),
/// plus `accordePar` (l'auteur du geste, absent à « Reliquats ») et `origine` : `emission` (règlement différé accordé) ou `reliquats`. [modalite] : `unique` ou `echeancier` ; [tranches] est ramené à 1 (unique) ou borné de 1 à 12.
Map<String, Object?> engagementDePaiement({
  required String dateEcheance,
  required String modalite,
  required int tranches,
  required num montant,
  required String recuPar,
  required String prisLe,
  String? accordePar,
  String origine = 'reliquats',
  String observation = '',
}) {
  final echeancier = modalite == 'echeancier';
  return {
    'date': dateEcheance,
    'modalite': echeancier ? 'echeancier' : 'unique',
    'tranches': echeancier ? (tranches < 1 ? 1 : (tranches > 12 ? 12 : tranches)) : 1,
    'recuPar': recuPar,
    'observation': observation,
    'prisLe': prisLe,
    'montant': montant,
    if (accordePar != null) 'accordePar': accordePar,
    'origine': origine,
  };
}

/// Une facture porte-t-elle un engagement posé à l'émission (règlement différé accordé) ? Il n'y a alors pas de second engagement possible à « Reliquats ».
bool aEngagementALEmission(Map<String, Object?> facture) {
  final e = facture['engagement'];
  return e is Map && e['origine'] == 'emission';
}
