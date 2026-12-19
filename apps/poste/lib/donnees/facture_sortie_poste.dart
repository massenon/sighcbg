import 'package:flutter/foundation.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import 'chambres_poste.dart';
import 'magasin.dart';
import 'prestations_sejour_poste.dart';
import 'prix_chambre_poste.dart';

/// LA FACTURE DE SORTIE au poste (Direction, 02/12/2026) : la colle entre la règle pure du domaine ([hosFactureSortie]) et les écrans. « Sorties d'hospitalisation » CALCULE la
/// proposition (journées × prix de la catégorie de la chambre, plus TOUT ce qui a été consommé pendant le séjour et pas encore facturé : voir [PrestationsSejourPoste]) et la dépose ici ; « Nouvelle facture » la reçoit PRÉREMPLIE (patient, nature « Hospitalisation », lignes) et l'émet par le
/// circuit ordinaire (prise en charge RG-09, règlement différé, normalisation). Aucune règle n'est écrite ici et rien ne s'écrit avant l'émission : la pièce qui en naît porte
/// `admissionId` et `origine: sortie`, ce qui interdit une seconde facture de sortie pour le même séjour.
class FactureSortiePoste {
  const FactureSortiePoste._();

  /// La proposition en attente d'être reprise par « Nouvelle facture » : `{patientId, admissionId, lit, lignes}`. Consommée une seule fois.
  static final ValueNotifier<Map<String, Object?>?> enAttente = ValueNotifier(null);

  /// La catégorie de la chambre qui porte ce lit (`standard`, `vip`, `vvip`), ou `null` si le lit n'est rattaché à aucune chambre en service.
  static String? typeDuLit(Magasin m, String lit) {
    for (final c in ChambresPoste.lire(m)) {
      if (c.lits.contains(lit)) return c.type;
    }
    return null;
  }

  /// Propose la facture de sortie d'une admission à [jour] (la date de sortie retenue). Les prix viennent du référentiel de prix, au jour de la sortie.
  static HosResultatFactureSortie proposer(Magasin m, Map<String, Object?> admission, {required DateTime jour, Object? dateSortie}) {
    final type = typeDuLit(m, '${admission['lit'] ?? ''}');
    final libelle = type == null ? null : PrixChambrePoste.types(m).where((t) => t.id == type).map((t) => t.label).firstOrNull;
    return hosFactureSortie(
      admission: admission,
      typeChambre: type,
      libelleType: libelle,
      tarifJournee: type == null ? null : PrixChambrePoste.prixDuJour(m, type, jour)?.na,
      dateSortie: dateSortie ?? admission['dateSortie'] ?? iso(jour),
      facturesActives: m.collection('factures').actives,
      // Tout ce que le séjour a consommé, au prix du référentiel à sa date ; les pièces archivées comprises (une pièce archivée libère ses lignes).
      factures: m.collection('factures').toutes,
      prestations: PrestationsSejourPoste.candidats(m, aujourdhui: jour),
      prix: PrestationsSejourPoste.resolveur(m, jour),
    );
  }

  /// Dépose la proposition pour « Nouvelle facture ».
  static void deposer(Map<String, Object?> admission, HosFactureSortie f) {
    enAttente.value = {'patientId': admission['patientId'], 'admissionId': admission['id'], 'lit': admission['lit'], 'lignes': f.lignes};
  }

  /// Dépose la facture des prestations d'un patient HORS admission (bloc ambulatoire, urgences, observation, consultation) : même « Nouvelle facture » préremplie, sans journée ni admission.
  static void deposerPrestations(Object? patientId, HosFacturePrestations f, {String? service}) {
    enAttente.value = {'patientId': patientId, 'admissionId': null, 'origine': 'prestations', 'service': service, 'lignes': f.lignes};
  }

  /// La facture de sortie de l'admission, ÉMISE et non archivée (numéro de la pièce), ou `null` : la sortie est débloquée quand elle existe (RG-06 : la pièce émise porte le solde).
  static String? pieceDeSortie(Magasin m, Object? admissionId) => hosFactureSortieExistante(admissionId, m.collection('factures').actives);

  /// Les prestations NON facturées d'un séjour : de quoi décider d'ouvrir la facture de sortie à la finalisation (la proposition porte au moins une ligne autre que la journée).
  static int aFacturer(HosResultatFactureSortie r) => r.facture == null ? 0 : r.facture!.lignes.length;
}
