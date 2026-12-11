// La facture de fin de prise en charge (consultation seule, urgences, ambulatoire) : même moteur que la facture de sortie, refus nommés, double facturation refusée.
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

void main() {
  final prixRef = <String, num?>{'CONS1': 5000, 'SO03': 1500, 'LAB1': 3000, 'SANS': null};
  HosPrixPrestation? prix(String code, Object? date) => prixRef.containsKey(code) ? (montant: prixRef[code], libelle: 'Prestation $code', secteur: null) : null;
  final jour = DateTime(2026, 12, 3);

  Map<String, Object?> p(String id, {String? code = 'SO03', String service = 'soin', String patient = 'P1', Object? admission, String date = '2026-12-03', Map<String, Object?> plus = const {}}) =>
      {'collection': 'x', 'id': id, 'service': service, 'admissionId': admission, 'patientId': patient, 'code': code, 'designation': 'Prestation $id', 'date': date, ...plus};

  HosResultatFacturePrestations propose(HosTypePriseEnCharge t, List<Map<String, Object?>> prestations, {List<Map<String, Object?>> factures = const [], Object? patient = 'P1', DateTime? j}) =>
      hosFactureFinPriseEnCharge(type: t, patientId: patient, prestations: prestations, factures: factures, prix: prix, jour: j ?? jour);

  group('consultation seule', () {
    test('l’acte de consultation, l’examen, le soin et le médicament du jour se facturent au prix du référentiel', () {
      final r = propose(hosFinConsultation, [
        p('C1', code: 'CONS1', service: 'consultation'),
        p('S1'),
        p('E1', code: 'LAB1', service: 'examen'),
        p('M1', code: 'produit:X', service: 'medicament', plus: {'quantite': 2}),
      ]);
      // Le médicament n'a pas de prix au résolveur d'essai : il est signalé, jamais facturé.
      expect(r.ok, isTrue, reason: '${r.refus}');
      expect(r.facture!.lignes, hasLength(3));
      expect(r.facture!.total, 5000 + 1500 + 3000);
      expect(r.facture!.classement.sansPrix.single.refus.code, 'LIGNE_SANS_PRIX');
    });

    test('une prestation d’un autre jour, d’une admission, d’un autre patient ou d’un autre service n’entre pas', () {
      final r = propose(hosFinConsultation, [
        p('C1', code: 'CONS1', service: 'consultation'),
        p('S0', date: '2026-12-01'),
        p('S2', admission: 'ADM1'),
        p('S3', patient: 'P2'),
        p('B1', service: 'bloc'),
      ]);
      expect(r.facture!.lignes.map((l) => l['codePrestation']), ['CONS1']);
    });

    test('rien à facturer : AUCUNE_PRESTATION_A_FACTURER', () {
      final r = propose(hosFinConsultation, const []);
      expect(r.ok, isFalse);
      expect(r.refus!.code, 'AUCUNE_PRESTATION_A_FACTURER');
      expect(r.refus!.geste, isNotEmpty);
    });

    test('ligne sans code : LIGNE_SANS_CODE ; ligne sans prix : LIGNE_SANS_PRIX ; jamais à zéro', () {
      expect(propose(hosFinConsultation, [p('C1', code: null, service: 'consultation')]).refus!.code, 'LIGNE_SANS_CODE');
      expect(propose(hosFinConsultation, [p('C1', code: 'SANS', service: 'consultation')]).refus!.code, 'LIGNE_SANS_PRIX');
      expect(propose(hosFinConsultation, [p('C1', code: 'INCONNU', service: 'consultation')]).refus!.code, 'LIGNE_SANS_PRIX');
    });

    test('double facturation refusée : une fois la pièce posée, SORTIE_DEJA_FACTUREE ; archivée, elle libère (RG-14)', () {
      final facturee = [p('C1', code: 'CONS1', service: 'consultation', plus: {'factureId': 'F1'})];
      final piece = {'id': 'F1', 'numero': 'FAC-0001', 'origine': 'prestations', 'statut': 'actif'};
      final r = propose(hosFinConsultation, facturee, factures: [piece]);
      expect(r.refus!.code, 'SORTIE_DEJA_FACTUREE');
      expect(r.refus!.motif, contains('FAC-0001'));
      final libre = propose(hosFinConsultation, facturee, factures: [{...piece, 'statut': 'archive'}]);
      expect(libre.ok, isTrue);
      expect(libre.facture!.total, 5000);
    });
  });

  group('urgences', () {
    test('la consultation d’urgence et les gestes du jour se facturent ; sans patient, refus nommé', () {
      final r = propose(hosFinUrgences, [p('C1', code: 'CONS1', service: 'consultation'), p('S1'), p('S2')]);
      expect(r.facture!.lignes.firstWhere((l) => l['codePrestation'] == 'SO03')['quantite'], 2);
      expect(r.facture!.total, 5000 + 2 * 1500);
      expect(propose(hosFinUrgences, [p('S1')], patient: null).refus!.code, 'PATIENT_INCONNU');
    });
    test('déjà réglé à la caisse sans pièce portée : SORTIE_DEJA_FACTUREE', () {
      final r = propose(hosFinUrgences, [p('S1', plus: {'reglee': true})]);
      expect(r.refus!.code, 'SORTIE_DEJA_FACTUREE');
    });
  });

  group('ambulatoire', () {
    test('soins, administrations, examens, médicaments ; jamais l’acte de consultation', () {
      final r = propose(hosFinAmbulatoire, [p('C1', code: 'CONS1', service: 'consultation'), p('S1'), p('A1', service: 'administration'), p('E1', code: 'LAB1', service: 'examen')]);
      expect(r.facture!.lignes.map((l) => l['codePrestation']).toSet(), {'SO03', 'LAB1'});
      expect(r.facture!.total, 2 * 1500 + 3000);
    });
    test('une prestation planifiée (non réalisée) ou archivée est ignorée', () {
      final r = propose(hosFinAmbulatoire, [p('S1', plus: {'realisee': false}), p('S2', plus: {'statut': 'archive'})]);
      expect(r.refus!.code, 'AUCUNE_PRESTATION_A_FACTURER');
    });
  });

  test('sans borne de jour, tout le parcours du patient est repris ; les trois types sont distincts', () {
    final r = hosFactureFinPriseEnCharge(type: hosFinAmbulatoire, patientId: 'P1', prestations: [p('S0', date: '2026-11-01'), p('S1')], factures: const [], prix: prix);
    expect(r.facture!.lignes.single['quantite'], 2);
    expect({for (final t in hosTypesPriseEnCharge) t.code}, {'consultation', 'urgences', 'ambulatoire'});
    expect(hosServicesHorsConsultation(), isNot(contains('consultation')));
  });
}
