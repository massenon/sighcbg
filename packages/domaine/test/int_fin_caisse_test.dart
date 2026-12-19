// INT-FIN-01 (Direction, 06/12/2026 ; passe d'intégration du 07/12/2026) : la caisse applique les règles des Assurances M9 en temps réel — la SUSPENSION d'une couverture,
// le BON de prise en charge contrôlé contre sa fiche, le PLAFOND PAR SÉJOUR cumulé sur les pièces d'une même hospitalisation.
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

typedef F = Map<String, Object?>;

void main() {
  const patient = <String, Object?>{'id': 'P1', 'nom': 'ESSAI', 'prenom': 'Un', 'code': 'ESSAI/1/26', 'assureur': 'AAA', 'souscripteurId': 'S1', 'carteExpiration': '2026-12-31'};
  const souscripteurs = <F>[
    {'id': 'S1', 'nom': 'Souscripteur Un', 'assureur': 'AAA', 'police': 'POL-1'}
  ];
  F couverture({bool suspendue = false, String? le}) => {
        'id': 'COU1',
        'patientId': 'P1',
        'assureur': 'AAA',
        'souscripteurId': 'S1',
        'carteExpiration': '2026-12-31',
        'debut': '2026-01-01',
        if (suspendue) 'suspendue': true,
        if (le != null) 'suspendueLe': le,
        'suspendueMotif': 'prime impayée',
      };
  const analyses = <F>[
    {'id': 'G3', 'souscripteurId': 'S1', 'assureur': 'AAA', 'categorie': 'analyse', 'libelle': 'Analyses de laboratoire', 'taux': 80, 'plafond': null, 'unitePlafond': null}
  ];
  const sejour = <F>[
    {'id': 'GS', 'souscripteurId': 'S1', 'assureur': 'AAA', 'categorie': 'hospitalisation', 'libelle': 'Séjour', 'taux': 100, 'plafond': 50000, 'unitePlafond': 'sejour'}
  ];
  F ligne(String categorie, num prix, {String designation = 'Prestation'}) => {'designation': designation, 'categorie': categorie, 'quantite': 1, 'prixUnitaire': prix};

  group('suspension de la couverture', () {
    test('suspendue au jour du soin : aucune part assurance, le motif le dit', () {
      final t = totauxEmission(patient: patient, lignes: [ligne('analyse', 10000)], date: '2026-08-10', couvertures: [couverture(suspendue: true, le: '2026-08-01')], souscripteurs: souscripteurs, garanties: analyses);
      expect(t.partAssureur, 0);
      expect(t.repartition.carteValide, isFalse);
      expect('${t.repartition.lignes.single['motif']}', contains('suspendue'));
    });
    test('suspension datée APRÈS le soin : la couverture joue encore', () {
      final t = totauxEmission(patient: patient, lignes: [ligne('analyse', 10000)], date: '2026-07-10', couvertures: [couverture(suspendue: true, le: '2026-08-01')], souscripteurs: souscripteurs, garanties: analyses);
      expect(t.partAssureur, 8000);
    });
    test('suspension levée : la couverture joue', () {
      final t = totauxEmission(patient: patient, lignes: [ligne('analyse', 10000)], date: '2026-08-10', couvertures: [couverture()], souscripteurs: souscripteurs, garanties: analyses);
      expect(t.partAssureur, 8000);
    });
  });

  group('bon de prise en charge contrôlé à la facturation', () {
    ResultatEmission emettre(List<F> bons) => emettreFacture(
        patient: patient,
        lignes: [ligne('analyse', 10000)],
        dateRepartition: '2026-08-10',
        dateFacture: '2026-08-10',
        type: 'Laboratoire',
        mode: 'especes',
        rangDebut: 0,
        couvertures: [couverture()],
        souscripteurs: souscripteurs,
        garanties: analyses,
        bonPriseEnCharge: 'BON-1',
        bonsPriseEnCharge: bons);
    test('bon refusé par la compagnie : refus nommé, rien n’est émis', () {
      expect(() => emettre([{'numeroBon': 'BON-1', 'assureur': 'AAA', 'statutBon': 'refusee'}]), throwsA(isA<RefusEmission>().having((e) => e.code, 'code', 'BON_REFUSE')));
    });
    test('bon en attente d’accord : refus nommé', () {
      expect(() => emettre([{'numeroBon': 'BON-1', 'assureur': 'AAA'}]), throwsA(isA<RefusEmission>().having((e) => e.code, 'code', 'BON_EN_ATTENTE')));
    });
    test('bon hors de sa validité : refus nommé', () {
      expect(() => emettre([{'numeroBon': 'BON-1', 'assureur': 'AAA', 'statutBon': 'accordee', 'validiteDu': '2026-01-01', 'validiteAu': '2026-03-31'}]),
          throwsA(isA<RefusEmission>().having((e) => e.code, 'code', 'BON_HORS_VALIDITE')));
    });
    test('bon accordé et valide, ou bon papier non enregistré : la pièce s’émet', () {
      expect(emettre([{'numeroBon': 'BON-1', 'assureur': 'AAA', 'statutBon': 'accordee', 'validiteDu': '2026-08-01', 'validiteAu': '2026-08-31'}]).pieces, isNotEmpty);
      expect(emettre(const []).pieces, isNotEmpty);
    });
  });

  group('plafond par séjour', () {
    test('cumulé sur les pièces déjà émises de la même admission : l’excédent passe au patient', () {
      final deja = <F>[
        {
          'id': 'F1',
          'admissionId': 'ADM1',
          'lignes': [
            {'garantieId': 'GS', 'unitePlafond': 'sejour', 'partAssureur': 30000}
          ]
        }
      ];
      final t = totauxEmission(patient: patient, lignes: [ligne('hospitalisation', 40000)], date: '2026-08-10', couvertures: [couverture()], souscripteurs: souscripteurs, garanties: sejour, admissionId: 'ADM1', factures: deja);
      expect(t.partAssureur, 20000, reason: '50 000 de plafond, 30 000 déjà pris en charge');
      expect(t.partPatient, 20000);
      expect('${t.repartition.lignes.single['motif']}', contains('plafond par séjour'));
    });
    test('une autre admission ne consomme rien', () {
      final autre = <F>[
        {
          'id': 'F1',
          'admissionId': 'ADM9',
          'lignes': [
            {'garantieId': 'GS', 'unitePlafond': 'sejour', 'partAssureur': 30000}
          ]
        }
      ];
      final t = totauxEmission(patient: patient, lignes: [ligne('hospitalisation', 40000)], date: '2026-08-10', couvertures: [couverture()], souscripteurs: souscripteurs, garanties: sejour, admissionId: 'ADM1', factures: autre);
      expect(t.partAssureur, 40000);
    });
    test('deux lignes d’une même pièce se partagent le plafond', () {
      final t = totauxEmission(
          patient: patient, lignes: [ligne('hospitalisation', 40000), ligne('hospitalisation', 30000)], date: '2026-08-10', couvertures: [couverture()], souscripteurs: souscripteurs, garanties: sejour);
      expect(t.partAssureur, 50000);
      expect(t.partPatient, 20000);
    });
  });
}
