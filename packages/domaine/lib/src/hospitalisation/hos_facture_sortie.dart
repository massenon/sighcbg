/// LA FACTURE DE SORTIE d'une hospitalisation (Direction, 02/12/2026) : à la sortie d'un patient hospitalisé, une seule facture consolidée porte le séjour, au lieu d'autant de pièces que
/// de gestes. Cette règle est PURE (Dart, aucune lecture de base) : elle calcule les lignes que « Nouvelle facture » reçoit préremplies ; l'émission, la prise en charge (RG-09), le
/// règlement différé et la normalisation restent ceux de `emettreFacture`. Elle n'invente aucun prix : sans prix de journée en vigueur, elle REFUSE en nommant (code, motif, geste).
///
/// Ce qu'elle consolide : la JOURNÉE d'hébergement (journées × prix de la catégorie de la chambre, `HO01` à `HO03`) et TOUT ce qui a été consommé pendant le séjour sans être encore facturé
/// (soins, administrations, examens, médicaments dispensés, visites, actes du bloc, accouchement : voir `hos_prestations_sejour.dart`), chacune au prix du référentiel à sa date. Ce qui est
/// déjà facturé ou réglé à la caisse est exclu et dit ; ce qui n'a ni code ni prix est signalé avec son refus nommé. [supplements] : des lignes déjà tarifées que l'appelant ajoute.
library;

import '../caisse/emission.dart';
import '../format/js.dart';
import 'hos_prestations_sejour.dart';
import 'hos_regles.dart';

/// La facture de sortie proposée : les lignes (prêtes pour `emettreFacture`) et ce qui les fonde.
class HosFactureSortie {
  const HosFactureSortie(
      {required this.journees,
      required this.tarifJournee,
      required this.typeChambre,
      required this.lit,
      required this.lignes,
      required this.convention,
      this.dejaFacturees = const [],
      this.sansPrix = const []});
  final int journees;
  final num tarifJournee;
  final String typeChambre;
  final String lit;

  /// Les lignes de la facture (`nature`, `designation`, `quantite`, `prixUnitaire`…), la journée d'hébergement en premier.
  final List<Map<String, Object?>> lignes;

  /// La règle de comptage des journées, dite à l'écran (décidée par la Direction le 02/12/2026).
  final String convention;

  /// Ce qui a été consommé pendant le séjour et qui est DÉJÀ facturé ou réglé à la caisse : exclu de la facture, dit à l'écran.
  final List<HosPrestationEcartee> dejaFacturees;

  /// Ce qui a été consommé et ne peut pas se facturer automatiquement (aucun code, aucun prix) : signalé avec son refus nommé.
  final List<HosPrestationSansPrix> sansPrix;

  num get total => lignes.fold<num>(0, (a, l) => a + (l['quantite'] as num) * (l['prixUnitaire'] as num));
}

class HosResultatFactureSortie {
  const HosResultatFactureSortie.ok(HosFactureSortie f)
      : facture = f,
        refus = null;
  const HosResultatFactureSortie.refuse(HosRefusSortie r)
      : facture = null,
        refus = r;
  final HosFactureSortie? facture;
  final HosRefusSortie? refus;
  bool get ok => refus == null;
}

/// La règle de comptage, DÉCIDÉE par la Direction (02/12/2026) : le nombre de nuits entre la date d'entrée et la date de sortie, avec UNE journée au minimum (une entrée et une sortie
/// le même jour se facturent une journée).
const hosConventionJournees = 'Journées = nuits entre l’entrée et la sortie, une journée au minimum (règle décidée par la Direction).';

/// Une pièce de sortie déjà établie pour cette admission (non archivée) : le numéro de la pièce, ou `null`.
String? hosFactureSortieExistante(Object? admissionId, Iterable<Map<String, Object?>> factures) {
  for (final f in factures) {
    if (f['statut'] == 'archive' || f['archive'] == true) continue;
    if ('${f['admissionId'] ?? ''}' == '$admissionId' && f['origine'] == 'sortie' && f['proforma'] != true) return '${f['numero'] ?? f['id']}';
  }
  return null;
}

/// Propose la facture de sortie d'une admission.
///
/// [typeChambre] et [libelleType] : la catégorie de la chambre du lit (`standard`, `VIP`…) ; [tarifJournee] : le prix EN VIGUEUR de la journée de cette catégorie, `null` si absent (jamais zéro) ;
/// [dateSortie] : la date de sortie retenue ; [facturesActives] : les pièces déjà établies (une sortie ne se facture qu'une fois) ; [supplements] : des lignes tarifées du séjour à ajouter.
/// [prestations] : les prestations candidates du séjour (voir `hosClasserPrestations`) ; [prix] : le moteur de prix ; [factures] : TOUTES les pièces, archivées comprises (une pièce archivée libère
/// ses lignes ; à défaut, [facturesActives]).
HosResultatFactureSortie hosFactureSortie({
  required Map<String, Object?> admission,
  required String? typeChambre,
  String? libelleType,
  required num? tarifJournee,
  required Object? dateSortie,
  Iterable<Map<String, Object?>> facturesActives = const [],
  List<Map<String, Object?>> supplements = const [],
  Iterable<Map<String, Object?>> prestations = const [],
  HosResolveurPrix? prix,
  Iterable<Map<String, Object?>>? factures,
}) {
  HosResultatFactureSortie non(String code, String motif, String geste) => HosResultatFactureSortie.refuse(HosRefusSortie(code, motif, geste));
  if (admission['statut'] == 'archive') {
    return non('ADMISSION_ARCHIVEE', 'L’admission est archivée : elle ne se facture pas.', 'Restaurer l’admission depuis la Corbeille, ou choisir une autre admission.');
  }
  if (hosVersDate(admission['dateEntree']) == null) {
    return non('ENTREE_INCONNUE', 'L’admission ne porte pas de date d’entrée : les journées ne se comptent pas.', 'Renseigner la date d’entrée à « Admissions ».');
  }
  final sortie = hosVersDate(dateSortie);
  if (sortie == null) return non('SORTIE_INCONNUE', 'La date de sortie manque.', 'Saisir la date de sortie.');
  if (hosJoursEntre(admission['dateEntree'], dateSortie) < 0) {
    return non('SORTIE_AVANT_ENTREE', 'La date de sortie précède la date d’entrée.', 'Corriger la date de sortie.');
  }
  final toutes = factures ?? facturesActives;
  final deja = hosFactureSortieExistante(admission['id'], toutes);
  if (deja != null) {
    return non('SORTIE_DEJA_FACTUREE', 'La facture de sortie de cette admission existe déjà (pièce $deja) : un séjour ne se facture qu’une fois.',
        'La régler à la caisse, ou l’archiver (jamais la supprimer) avant d’en établir une autre.');
  }
  if (typeChambre == null || typeChambre.isEmpty) {
    return non('CHAMBRE_INCONNUE', 'Le lit « ${admission['lit']} » ne se rattache à aucune chambre en service : la catégorie de la journée est inconnue.', 'Rattacher le lit à une chambre à « Chambres & lits ».');
  }
  if (tarifJournee == null || tarifJournee <= 0) {
    return non('TARIF_JOURNEE_A_VALIDER', 'La journée en chambre ${libelleType ?? typeChambre} n’a pas de prix en vigueur : elle ne se facture ni à zéro ni à un prix supposé.',
        'Fixer le prix de la journée à « Chambres & lits » (ou « Tarifs et prix »), puis établir la facture.');
  }
  final nuits = hosJoursEntre(admission['dateEntree'], dateSortie);
  final journees = nuits < 1 ? 1 : nuits;
  final lit = '${admission['lit'] ?? ''}';
  final lignes = <Map<String, Object?>>[
    ligneSaisie(
        nature: 'hospitalisation',
        designation: 'Journée — chambre ${libelleType ?? typeChambre}${lit.isEmpty ? '' : ' (lit $lit)'}',
        quantite: journees,
        prixUnitaire: tarifJournee,
        // Le RÉGIME d'hospitalisation que lit la cascade des taux (06/12/2026) : le type de chambre du séjour.
        regime: libelleType ?? typeChambre),
  ];
  for (final s in supplements) {
    final q = s['quantite'], p = s['prixUnitaire'];
    if (q is! num || q <= 0 || p is! num || p <= 0) {
      return non('LIGNE_SANS_PRIX', 'La ligne « ${s['designation'] ?? '?'} » n’a ni quantité ni prix en vigueur : elle ne se facture pas.', 'Tarifer la prestation, puis établir la facture.');
    }
    lignes.add(s);
  }
  // Tout ce qui a été consommé pendant le séjour et pas encore facturé, chacune au prix du référentiel à sa date (sans résolveur : aucune consommation n'est agrégée).
  final classement = hosClasserPrestations(
      prestations: prix == null ? const [] : hosPrestationsDeAdmission(admission['id'], prestations), factures: toutes, prix: prix ?? (_, __) => null);
  lignes.addAll(classement.lignes);
  return HosResultatFactureSortie.ok(HosFactureSortie(
      journees: journees,
      tarifJournee: tarifJournee,
      typeChambre: typeChambre,
      lit: lit,
      lignes: lignes,
      convention: hosConventionJournees,
      dejaFacturees: classement.dejaFacturees,
      sansPrix: classement.sansPrix));
}

/// Le total d'une proposition, arrondi comme le moteur d'émission.
num hosTotalFactureSortie(HosFactureSortie f) => arrondiJs(f.total.toDouble());

/// LA SORTIE ATTEND LA FACTURE DE SORTIE (Direction, 02/12/2026) : à la finalisation, quand une facture de sortie est PROPOSABLE et qu'aucune n'est encore émise pour le séjour, la sortie reste
/// bloquée (refus nommé) : la facture s'ouvre, préremplie, et la sortie se finalise une fois la pièce émise (son solde relève alors de RG-06, avec sa dérogation motivée). Une proposition refusée
/// (chambre inconnue, journée sans prix : son refus est dit à l'écran) ne bloque pas ; une dérogation motivée de la Direction lève le blocage. Rend le refus, ou `null`.
HosRefusSortie? hosRefusSortieSansFactureDeSortie({required HosResultatFactureSortie proposition, required String? pieceExistante, String? derogation}) {
  if (pieceExistante != null) return null;
  if (!proposition.ok) return null;
  if ((derogation ?? '').trim().isNotEmpty) return null;
  return const HosRefusSortie('FACTURE_SORTIE_A_EMETTRE', 'La facture de sortie du séjour n’est pas encore émise : la sortie ne se finalise pas avant.',
      'Émettre la facture de sortie (elle s’ouvre préremplie), ou motiver une dérogation de la Direction.');
}
