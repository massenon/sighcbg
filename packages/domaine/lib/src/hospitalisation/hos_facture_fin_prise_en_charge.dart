/// LA FACTURE DE FIN DE PRISE EN CHARGE d'un patient SANS admission (Direction, 03/12/2026) : la consultation seule, les urgences et l'ambulatoire (soins externes) se facturent, comme un
/// séjour, en UNE pièce portant ce qui a réellement été consommé et pas encore facturé : l'acte de consultation tarifé, les soins, les administrations, les examens, les médicaments délivrés.
///
/// Aucun second moteur : cette règle PURE délègue à `hosClasserPrestations` (regroupement, prix du référentiel à la date de chaque consommation, « déjà facturé ou réglé » exclu et dit, ligne sans
/// code ou sans prix signalée). Elle ne fait que BORNER le parcours (les services du type de prise en charge, le jour du parcours) et NOMMER le refus quand rien ne se facture :
///   - `SORTIE_DEJA_FACTUREE` : tout ce que le parcours a consommé est déjà sur une pièce (double facturation refusée) ;
///   - `LIGNE_SANS_CODE`, `LIGNE_SANS_PRIX`, `LIGNE_QUANTITE_NULLE` : seules des lignes sans code ou sans prix restent (jamais un zéro, jamais un prix supposé) ;
///   - `AUCUNE_PRESTATION_A_FACTURER` : rien n'a été consommé ;
///   - `PATIENT_INCONNU` : le parcours ne désigne aucun patient.
/// RG-14 : aucune suppression ; une pièce archivée libère ses lignes (elles redeviennent à facturer).
library;

import 'hos_prestations_sejour.dart';
import 'hos_regles.dart' show hosVersDate;

/// Un type de fin de prise en charge : son code, le libellé de la commande, et les services de consommation qu'il porte.
class HosTypePriseEnCharge {
  const HosTypePriseEnCharge({required this.code, required this.libelleCommande, required this.services, required this.natureFacture});
  final String code;

  /// Le code de la nature de facture que la pièce porte (référentiel `naturesFacture`) : une fin de prise en charge n'est pas une « Hospitalisation ».
  final String natureFacture;

  /// Le libellé de la commande qui émet la facture (« Facturer la consultation »).
  final String libelleCommande;

  /// Les services de consommation repris (voir `hosServicesPrestation`).
  final Set<String> services;
}

/// La consultation seule : l'acte de consultation, et ce qui l'accompagne le jour même.
const hosFinConsultation = HosTypePriseEnCharge(
    code: 'consultation', natureFacture: 'CONS', libelleCommande: 'Facturer la consultation', services: {'consultation', 'examen', 'soin', 'administration', 'medicament'});

/// Les urgences : la consultation d'urgence et tout ce qui a été fait le jour même.
const hosFinUrgences = HosTypePriseEnCharge(
    code: 'urgences', natureFacture: 'CONS', libelleCommande: 'Facturer les urgences', services: {'consultation', 'examen', 'soin', 'administration', 'medicament'});

/// L'ambulatoire (soins externes) : soins, administrations, examens et médicaments, sans acte de consultation.
const hosFinAmbulatoire = HosTypePriseEnCharge(
    code: 'ambulatoire', natureFacture: 'SOIN', libelleCommande: 'Facturer les soins ambulatoires', services: {'examen', 'soin', 'administration', 'medicament'});

/// Les types connus, par code.
const hosTypesPriseEnCharge = <HosTypePriseEnCharge>[hosFinConsultation, hosFinUrgences, hosFinAmbulatoire];

/// Les services que `hosFacturePrestations` reprend quand l'appelant n'en borne aucun : tous, SAUF la consultation ambulatoire (elle n'entre que par ses trois commandes).
Set<String> hosServicesHorsConsultation() => {
      for (final s in hosServicesPrestation.keys)
        if (s != 'consultation') s
    };

bool _memeJour(Object? a, DateTime jour) {
  final d = hosVersDate(a);
  return d != null && d.year == jour.year && d.month == jour.month && d.day == jour.day;
}

/// Les prestations candidates du parcours : du patient, hors admission, des services du [type], et (si [jour] est donné) du jour du parcours.
List<Map<String, Object?>> hosPrestationsFinPriseEnCharge(HosTypePriseEnCharge type, Object? patientId, Iterable<Map<String, Object?>> candidates, {DateTime? jour}) => [
      for (final p in hosPrestationsAmbulatoires(patientId, candidates, services: type.services))
        if (jour == null || _memeJour(p['date'], jour)) p
    ];

/// Propose la facture de fin de prise en charge d'un patient. [prestations] : TOUTES les prestations candidates du magasin ; [factures] : TOUTES les pièces, archivées comprises ; [prix] : le moteur
/// de prix unique ; [jour] : le jour du parcours (consultation, venue aux urgences, passage en soins), `null` pour ne pas borner.
HosResultatFacturePrestations hosFactureFinPriseEnCharge({
  required HosTypePriseEnCharge type,
  required Object? patientId,
  required Iterable<Map<String, Object?>> prestations,
  required Iterable<Map<String, Object?>> factures,
  required HosResolveurPrix prix,
  DateTime? jour,
}) {
  HosResultatFacturePrestations non(String code, String motif, String geste) => HosResultatFacturePrestations.refuse(HosRefusSortie(code, motif, geste));
  if ('${patientId ?? ''}'.isEmpty) {
    return non('PATIENT_INCONNU', 'Le parcours ne désigne aucun patient : rien ne se facture.', 'Ouvrir le parcours depuis le dossier du patient.');
  }
  final c = hosClasserPrestations(prestations: hosPrestationsFinPriseEnCharge(type, patientId, prestations, jour: jour), factures: factures, prix: prix);
  if (c.lignes.isNotEmpty) return HosResultatFacturePrestations.ok(HosFacturePrestations(classement: c));
  if (c.sansPrix.isNotEmpty) {
    final r = c.sansPrix.first.refus;
    return non(r.code, '${r.motif}${c.sansPrix.length > 1 ? ' (${c.sansPrix.length} lignes concernées)' : ''}', r.geste);
  }
  if (c.dejaFacturees.isNotEmpty) {
    final piece = c.dejaFacturees.map((e) => e.piece).whereType<String>().firstOrNull;
    return non(
        'SORTIE_DEJA_FACTUREE',
        piece == null ? 'Tout ce que ce parcours a consommé est déjà réglé à la caisse : il ne se facture qu’une fois.' : 'Ce parcours est déjà facturé (pièce $piece) : il ne se facture qu’une fois.',
        'La régler à la caisse, ou l’archiver (jamais la supprimer) avant d’en établir une autre.');
  }
  return non('AUCUNE_PRESTATION_A_FACTURER', 'Rien n’a été consommé par ce patient pour ce parcours : aucune prestation à facturer.', 'Enregistrer l’acte, le soin, l’examen ou la dispensation, puis facturer.');
}
