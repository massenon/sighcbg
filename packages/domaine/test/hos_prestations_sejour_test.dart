// L'agrégation des prestations d'un séjour dans la facture de sortie : sans consommation, lignes déjà facturées, ligne sans prix, double facturation, pièce archivée.
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

void main() {
  final adm = <String, Object?>{'id': 'ADM1', 'statut': 'en_cours', 'lit': 'A1 LIT1', 'dateEntree': '2026-12-01', 'patientId': 'P1'};
  final prixRef = <String, num?>{'ACT01': 1500, 'ACT02': 8000, 'LAB1': 3000, 'SANS': null};
  HosPrixPrestation? prix(String code, Object? date) => prixRef.containsKey(code) ? (montant: prixRef[code], libelle: 'Prestation $code', secteur: null) : null;

  Map<String, Object?> p(String id, {String? code = 'ACT01', String service = 'soin', Object? admission = 'ADM1', Map<String, Object?> plus = const {}}) =>
      {'collection': 'soins', 'id': id, 'service': service, 'admissionId': admission, 'patientId': 'P1', 'code': code, 'designation': 'Soin $id', 'date': '2026-12-02', ...plus};

  HosResultatFactureSortie sortie(List<Map<String, Object?>> prestations, {List<Map<String, Object?>> factures = const []}) => hosFactureSortie(
      admission: adm,
      typeChambre: 'standard',
      libelleType: 'Standard',
      tarifJournee: 5000,
      dateSortie: '2026-12-04',
      factures: factures,
      prestations: prestations,
      prix: prix);

  test('séjour sans consommation : la journée seule, rien d’inventé', () {
    final f = sortie(const []).facture!;
    expect(f.lignes, hasLength(1));
    expect(f.total, 15000);
    expect(f.dejaFacturees, isEmpty);
    expect(f.sansPrix, isEmpty);
  });

  test('les consommations s’agrègent, regroupées par prestation, au prix du référentiel', () {
    final f = sortie([p('S1'), p('S2'), p('S3', code: 'ACT02', service: 'bloc'), p('E1', code: 'LAB1', service: 'examen')]).facture!;
    expect(f.lignes, hasLength(4));
    final soin = f.lignes.firstWhere((l) => l['codePrestation'] == 'ACT01');
    expect(soin['quantite'], 2);
    expect(soin['prixUnitaire'], 1500);
    expect((soin['sejourSources'] as List), hasLength(2));
    expect(f.total, 15000 + 3000 + 8000 + 3000);
  });

  test('une prestation d’un autre séjour, ou non rattachée, n’entre pas', () {
    final f = sortie([p('S1', admission: 'ADM9'), p('S2', admission: null)]).facture!;
    expect(f.lignes, hasLength(1));
  });

  test('une prestation planifiée ou archivée est ignorée', () {
    final f = sortie([p('S1', plus: {'realisee': false}), p('S2', plus: {'statut': 'archive'})]).facture!;
    expect(f.lignes, hasLength(1));
  });

  test('ce qui est déjà facturé ou réglé à la caisse est exclu et dit, jamais refacturé', () {
    final pieces = [
      {'id': 'F1', 'numero': 'FAC-0001', 'statutPaiement': 'soldee', 'statut': 'actif'},
      {'id': 'F2', 'numero': 'FAC-0002', 'statutPaiement': 'impayee', 'statut': 'actif', 'origine': 'sortie'},
    ];
    final f = sortie([p('S1', plus: {'factureId': 'F1'}), p('S2', plus: {'factureId': 'F2'}), p('S3', plus: {'reglee': true}), p('S4')], factures: pieces).facture!;
    expect(f.dejaFacturees, hasLength(3));
    expect(f.dejaFacturees[0].motif, 'Déjà réglé à la caisse (pièce FAC-0001)');
    expect(f.dejaFacturees[0].reglee, isTrue);
    expect(f.dejaFacturees[1].motif, contains('facture de sortie'));
    expect(f.dejaFacturees[2].motif, 'Déjà réglé à la caisse');
    final soin = f.lignes.firstWhere((l) => l['codePrestation'] == 'ACT01');
    expect(soin['quantite'], 1, reason: 'seule S4 reste à facturer');
  });

  test('ligne sans prix ou sans code : refus nommé, jamais zéro, la facture des autres lignes reste proposée', () {
    final f = sortie([p('S1', code: 'SANS'), p('S2', code: null), p('S3', code: 'INCONNU'), p('S4', plus: {'quantite': 0})]).facture!;
    expect(f.lignes, hasLength(1), reason: 'la journée seule');
    expect(f.sansPrix.map((x) => x.refus.code), ['LIGNE_SANS_PRIX', 'LIGNE_SANS_CODE', 'LIGNE_SANS_PRIX', 'LIGNE_QUANTITE_NULLE']);
    for (final x in f.sansPrix) {
      expect(x.refus.motif, isNotEmpty);
      expect(x.refus.geste, isNotEmpty);
    }
    expect(f.lignes.every((l) => (l['prixUnitaire'] as num) > 0), isTrue);
  });

  test('double facturation refusée : une seconde facture de sortie du séjour est refusée, et une ligne portée par la pièce n’est plus proposée', () {
    final piece = {'id': 'F9', 'numero': 'FAC-0009', 'admissionId': 'ADM1', 'origine': 'sortie', 'statut': 'actif', 'statutPaiement': 'impayee'};
    expect(sortie([p('S1')], factures: [piece]).refus!.code, 'SORTIE_DEJA_FACTUREE');
    final c = hosClasserPrestations(prestations: [p('S1', plus: {'factureId': 'F9'})], factures: [piece], prix: prix);
    expect(c.lignes, isEmpty);
    expect(c.dejaFacturees.single.motif, contains('FAC-0009'));
  });

  test('une pièce archivée libère la ligne (RG-14) ; une pièce pro-forma ne la tient pas', () {
    final archivee = {'id': 'F1', 'numero': 'FAC-0001', 'statut': 'archive', 'origine': 'sortie', 'admissionId': 'ADM1'};
    final f = sortie([p('S1', plus: {'factureId': 'F1'})], factures: [archivee]).facture!;
    expect(f.dejaFacturees, isEmpty);
    expect(f.lignes.any((l) => l['codePrestation'] == 'ACT01'), isTrue, reason: 'redevenue à facturer, et la sortie archivée ne bloque plus');
    final proforma = {'id': 'F2', 'numero': 'PRO-1', 'proforma': true, 'statut': 'actif'};
    expect(hosClasserPrestations(prestations: [p('S1', plus: {'factureId': 'F2'})], factures: [proforma], prix: prix).lignes, hasLength(1));
  });

  test('deux jours, deux prix en vigueur : deux lignes, chacune au prix de sa date', () {
    HosPrixPrestation? parDate(String code, Object? date) => (montant: date == '2026-12-02' ? 1000 : 1200, libelle: null, secteur: null);
    final c = hosClasserPrestations(prestations: [p('S1'), p('S2', plus: {'date': '2026-12-03'})], factures: const [], prix: parDate);
    expect(c.lignes.map((l) => l['prixUnitaire']), [1000, 1200]);
  });

  test('une nature fixée par la prestation (consommable du bloc) est respectée ; le médicament dispensé n’a pas de produitId (aucune sortie de stock double)', () {
    final c = hosClasserPrestations(prestations: [p('B1', code: 'ACT02', service: 'bloc', plus: {'nature': 'consommable'}), p('M1', service: 'medicament')], factures: const [], prix: prix);
    expect(c.lignes.map((l) => l['nature']), ['consommable', 'medicament']);
    expect(c.lignes.every((l) => l['produitId'] == null), isTrue);
  });

  test('sans résolveur de prix, aucune consommation n’est agrégée (la règle d’origine est inchangée)', () {
    final r = hosFactureSortie(admission: adm, typeChambre: 'standard', tarifJournee: 5000, dateSortie: '2026-12-04', prestations: [p('S1')]);
    expect(r.facture!.lignes, hasLength(1));
  });

  test('parcours sans admission (bloc ambulatoire) : les prestations du patient, sinon un refus nommé', () {
    final cand = [p('B1', code: 'ACT02', service: 'bloc', admission: null), p('S1')];
    final amb = hosPrestationsAmbulatoires('P1', cand, services: {'bloc'});
    expect(amb, hasLength(1));
    final r = hosFacturePrestations(prestations: amb, factures: const [], prix: prix);
    expect(r.facture!.total, 8000);
    final vide = hosFacturePrestations(prestations: amb, factures: [{'id': 'F1', 'numero': 'FAC-1', 'statutPaiement': 'soldee'}], prix: prix);
    expect(vide.ok, isTrue);
    final deja = hosFacturePrestations(prestations: [p('B1', admission: null, plus: {'factureId': 'F1'})], factures: [{'id': 'F1', 'numero': 'FAC-1', 'statutPaiement': 'soldee'}], prix: prix);
    expect(deja.refus!.code, 'AUCUNE_PRESTATION_A_FACTURER');
    expect(hosFacturePrestations(prestations: [p('B2', code: 'SANS', admission: null)], factures: const [], prix: prix).refus!.code, 'AUCUNE_PRESTATION_A_FACTURER');
  });

  test('maternité : l’acte d’accouchement se lit au référentiel d’actes ; absent, null (ligne sans prix, aucun prix inventé)', () {
    final actes = [
      {'code': 'MAT01', 'libelle': 'Accouchement eutocique'},
      {'code': 'MAT02', 'libelle': 'Accouchement dystocique'},
      {'code': 'MAT03', 'libelle': 'Césarienne'},
      {'code': 'CS01', 'libelle': 'Consultation'},
    ];
    expect(hosCodeActeAccouchement('Eutocique', actes), 'MAT01');
    expect(hosCodeActeAccouchement('Dystocique', actes), 'MAT02');
    expect(hosCodeActeAccouchement('Césarienne', actes), 'MAT03');
    expect(hosCodeActeAccouchement('Gémellaire', actes), isNull);
    expect(hosCodeActeAccouchement('', actes), isNull);
    expect(hosCodeActeAccouchement('Eutocique', const []), isNull);
    // Un référentiel qui ne connaît que l'acte « Accouchement » : il vaut pour l'eutocique seul ; la césarienne ou la dystocie restent sans code (aucun prix supposé).
    final simple = [{'code': 'MA02', 'libelle': 'Accouchement'}];
    expect(hosCodeActeAccouchement('Eutocique', simple), 'MA02');
    expect(hosCodeActeAccouchement('Césarienne', simple), isNull);
    expect(hosCodeActeAccouchement('Dystocique', simple), isNull);
    final c = hosClasserPrestations(prestations: [p('A1', code: hosCodeActeAccouchement('Gémellaire', actes), service: 'maternite')], factures: const [], prix: prix);
    expect(c.sansPrix.single.refus.code, 'LIGNE_SANS_CODE');
  });

  test('la sortie attend la facture de sortie : proposable et non émise = refus nommé ; émise, refusée ou dérogée = libre', () {
    final ok = sortie(const []);
    expect(hosRefusSortieSansFactureDeSortie(proposition: ok, pieceExistante: null)!.code, 'FACTURE_SORTIE_A_EMETTRE');
    expect(hosRefusSortieSansFactureDeSortie(proposition: ok, pieceExistante: 'FAC-1'), isNull);
    expect(hosRefusSortieSansFactureDeSortie(proposition: ok, pieceExistante: null, derogation: 'Accord de la Direction'), isNull);
    final refusee = hosFactureSortie(admission: adm, typeChambre: null, tarifJournee: null, dateSortie: '2026-12-04');
    expect(hosRefusSortieSansFactureDeSortie(proposition: refusee, pieceExistante: null), isNull);
  });
}
