// La facture de sortie d'une hospitalisation : journées × prix de la catégorie, refus nommés, une seule facture par séjour.
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

void main() {
  final adm = <String, Object?>{'id': 'ADM1', 'statut': 'en_cours', 'lit': 'A1 LIT1', 'dateEntree': '2026-12-01', 'patientId': 'P1'};

  HosResultatFactureSortie calcul({Map<String, Object?>? a, String? type = 'vip', num? tarif = 15000, Object? sortie = '2026-12-04', List<Map<String, Object?>> factures = const [], List<Map<String, Object?>> sup = const []}) =>
      hosFactureSortie(admission: a ?? adm, typeChambre: type, libelleType: 'VIP', tarifJournee: tarif, dateSortie: sortie, facturesActives: factures, supplements: sup);

  test('trois nuits en chambre VIP : une ligne « hospitalisation », 3 × 15 000', () {
    final r = calcul();
    expect(r.ok, isTrue);
    final f = r.facture!;
    expect(f.journees, 3);
    expect(f.lignes, hasLength(1));
    expect(f.lignes.first['nature'], 'hospitalisation');
    expect(f.lignes.first['quantite'], 3);
    expect(f.lignes.first['prixUnitaire'], 15000);
    expect(f.lignes.first['categorie'], isNotNull);
    expect(f.total, 45000);
    expect(f.convention, isNot(contains('provisoire')));
    expect(f.convention, contains('Direction'));
  });

  test('entrée et sortie le même jour : une journée au minimum', () {
    expect(calcul(sortie: '2026-12-01').facture!.journees, 1);
  });

  test('sans prix de journée : refus nommé, jamais un zéro', () {
    for (final t in <num?>[null, 0]) {
      final r = calcul(tarif: t);
      expect(r.ok, isFalse);
      expect(r.refus!.code, 'TARIF_JOURNEE_A_VALIDER');
      expect(r.refus!.geste, contains('Chambres & lits'));
    }
  });

  test('refus nommés : lit sans chambre, sortie avant entrée, date inconnue, entrée inconnue, admission archivée', () {
    expect(calcul(type: null).refus!.code, 'CHAMBRE_INCONNUE');
    expect(calcul(sortie: '2026-11-30').refus!.code, 'SORTIE_AVANT_ENTREE');
    expect(calcul(sortie: null).refus!.code, 'SORTIE_INCONNUE');
    expect(calcul(a: {...adm, 'dateEntree': null}).refus!.code, 'ENTREE_INCONNUE');
    expect(calcul(a: {...adm, 'statut': 'archive'}).refus!.code, 'ADMISSION_ARCHIVEE');
  });

  test('un séjour ne se facture qu’une fois ; une pièce archivée ne compte plus (RG-14 : on archive, on ne supprime pas)', () {
    final piece = {'id': 'F1', 'numero': 'FAC-0001', 'admissionId': 'ADM1', 'origine': 'sortie', 'statut': 'actif'};
    final r = calcul(factures: [piece]);
    expect(r.refus!.code, 'SORTIE_DEJA_FACTUREE');
    expect(r.refus!.motif, contains('FAC-0001'));
    expect(calcul(factures: [{...piece, 'statut': 'archive'}]).ok, isTrue);
    expect(calcul(factures: [{...piece, 'admissionId': 'ADM2'}]).ok, isTrue);
    expect(calcul(factures: [{...piece, 'proforma': true}]).ok, isTrue);
  });

  test('les prestations tarifées du séjour s’ajoutent ; une ligne sans prix refuse toute la facture', () {
    final ligne = ligneSaisie(nature: 'acte', designation: 'Pansement', quantite: 2, prixUnitaire: 1500);
    final r = calcul(sup: [ligne]);
    expect(r.facture!.lignes, hasLength(2));
    expect(r.facture!.total, 48000);
    final sans = calcul(sup: [{'designation': 'Perfusion', 'quantite': 1, 'prixUnitaire': 0}]);
    expect(sans.refus!.code, 'LIGNE_SANS_PRIX');
  });
}
