// BORNES VITALES RÉGLÉES, MORBIDITÉ VENTILÉE ET IMPORT DU RÉFÉRENTIEL DES PATHOLOGIES (Direction, 06/12/2026). Aucune nomenclature n'est semée ; les bornes vitales le sont depuis le 08/12/2026 (valeurs proposées, à valider par le médecin chef).
import 'dart:convert';
import 'dart:io';

import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

void main() {
  group('bornes vitales', () {
    test('réglage vide : aucune alerte complémentaire, et c’est dit', () {
      expect(patBornesVitalesNonReglees(''), isTrue);
      expect(patAnomaliesComplementaires({'tension': '160/95'}, patBornesVitales('')), isEmpty);
    });
    test('tension lue du texte « 160/95 », bornes réglées, côté vide ignoré', () {
      final b = patBornesVitales('tas=90-140; tad=60-90; eva=-6; inconnue=1-2; glycemie=abc');
      expect(b.keys, unorderedEquals(['tas', 'tad', 'eva']));
      expect(patAnomaliesComplementaires({'tension': '160/95'}, b), ['tension systolique', 'tension diastolique']);
      expect(patAnomaliesComplementaires({'tas': 120, 'tad': 80, 'eva': 8}, b), ['douleur (EVA)']);
      expect(patAnomaliesReleve({'temperature': 39.2, 'tension': '120/80'}, 'tas=90-140'), ['température']);
    });

    // Graine PROPOSÉE à deux niveaux (Direction, 08/12/2026) : les alertes s'activent sans attendre le réglage du médecin chef.
    test('graine proposée : défaut du registre, lisible en entier, aucune borne du périmètre crânien', () {
      expect(definitionDeParametre(cleBornesVitales)!.defaut, patBornesVitalesProposees, reason: 'le défaut du registre est la graine');
      // Validations du 08/12/2026 (registre VM-03) : graine adoptée par la Direction, la contresignature du médecin chef reste à recueillir.
      expect(definitionDeParametre(cleBornesVitales)!.source, contains('à contresigner par le médecin chef'));
      expect(patBornesVitalesNonReglees(patBornesVitalesProposees), isFalse);
      expect(patBornesVitalesErreurs(patBornesVitalesProposees), isEmpty);
      final regles = patBornesVitalesRegles(patBornesVitalesProposees);
      // Température et SpO₂ : seuil critique ajouté par la Spécification Hospitalisation & Bloc (08/12/2026), à valider par le médecin chef.
      expect(regles.map((b) => b.cle).toSet(), {'tas', 'tad', 'glycemie', 'eva', 'tt', 'pb', 'temperature', 'spo2'});
      expect(regles.where((b) => b.niveau == patNiveauCritique).map((b) => b.cle).toSet(), {'tas', 'tad', 'glycemie', 'eva', 'tt', 'pb', 'temperature', 'spo2'});
      expect(patAnomaliesReleve({'tension': '185/112'}, null), isEmpty, reason: 'sans réglage lu, aucune borne inventée par la règle');
    });

    final vecteurs = (jsonDecode(File('test/vecteurs/bornes_vitales.json').readAsStringSync()) as Map).cast<String, Object?>();
    final patients = (vecteurs['patients'] as Map).cast<String, Object?>();
    for (final c in (vecteurs['cas'] as List).cast<Map>()) {
      test('vecteur : ${c['nom']}', () {
        final reglage = c.containsKey('reglage') ? c['reglage'] : patBornesVitalesProposees;
        final patient = (patients['${c['patient']}'] as Map).cast<String, Object?>();
        expect(patAnomaliesReleve((c['releve'] as Map).cast<String, Object?>(), reglage, patient: patient, jour: DateTime(2026, 12, 8)), [for (final x in c['attendu'] as List) '$x']);
      });
    }

    test('illisible : chaque entrée refusée est NOMMÉE ; compatibilité de l’ancien format', () {
      expect(patBornesVitalesErreurs('tas=90-139; tas.X=1-2; zz=1-2; eva=abc; tt.H.18-a=-93'), hasLength(3));
      expect(patBornesVitales('tas=90-139; tas.critique=-179; tt.H.18-a=-93'), {'tas': (min: 90, max: 139)}, reason: 'l’ancienne lecture ne garde que les bornes d’alerte sans qualificatif');
      expect(patAnomalieCritique(['tension systolique (critique)']), isTrue);
      expect(patAnomalieCritique(['tension systolique']), isFalse);
      expect(patBornesVitalesRegles('tt.F.18-a.critique=-87').single.lisible, 'tour de taille, femme, dès 18 ans : CRITIQUE au-dessus de 87');
    });

    test('graine datée : une base semée VIDE reçoit la version du 08/12/2026 ; une valeur réglée n’est jamais réécrite', () {
      List<Map<String, Object?>> base(String valeur) => [
            {'id': '$cleBornesVitales@0', 'statut': 'actif', 'cle': cleBornesVitales, 'famille': 'consultation', 'type': 'texte', 'valeur': valeur, 'defaut': '', 'version': 0, 'auteur': 'semis'}
          ];
      ServiceParametres service(List<Map<String, Object?>> versions) => ServiceParametres(
          definitions: definitionsParametres,
          lireVersions: () => versions,
          lireUsages: () => const [],
          ecrireVersion: (id, c) => versions.add({'id': id, ...c}),
          ecrireUsage: (_, __) {},
          auteur: () => 'Poste mère',
          maintenant: () => DateTime(2026, 12, 8, 9));
      final vide = base('');
      final s = service(vide);
      expect(patSemerBornesVitalesProposees(s), isTrue);
      expect(s.valeur(cleBornesVitales, '2026-12-07'), '', reason: 'avant la graine, la valeur d’alors');
      expect(s.valeur(cleBornesVitales, patBornesVitalesDateGraine), patBornesVitalesProposees);
      expect(patSemerBornesVitalesProposees(s), isFalse, reason: 'idempotent');
      final premiere = base('tas=90-139; tad=60-89; glycemie=0.70-1.99; eva=-3');
      expect(patSemerBornesVitalesProposees(service(premiere)), isTrue, reason: 'la première graine du matin n’a pas été choisie par la clinique : la graine complète la remplace');
      expect(service(premiere).valeur(cleBornesVitales, patBornesVitalesDateGraine), patBornesVitalesProposees);
      final deuxieme = base(patBornesVitalesProposees.replaceAll('; temperature.critique=-38.4; spo2.critique=92-; temperature=-37.9', ''));
      expect(patSemerBornesVitalesProposees(service(deuxieme)), isTrue, reason: 'la graine d’avant la température et la SpO₂ n’a pas été choisie par la clinique : la graine en vigueur la remplace');
      expect(service(deuxieme).valeur(cleBornesVitales, patBornesVitalesDateGraine), patBornesVitalesProposees);
      final reglee = base('tas=95-150');
      expect(patSemerBornesVitalesProposees(service(reglee)), isFalse);
      expect(reglee, hasLength(1), reason: 'une valeur réglée par la clinique n’est jamais réécrite');
    });
  });

  group('morbidité', () {
    test('tranches réglées, valeur d’attente si illisible', () {
      expect(csTranchesAgeMorbidite('1; 5; 15; 50'), [1, 5, 15, 50]);
      expect(csTranchesAgeMorbidite('5; 1'), [1, 5, 15, 50]);
      expect(csLibellesTranches([1, 5, 15, 50]), ['< 1 an', '1-4 ans', '5-14 ans', '15-49 ans', '≥ 50 ans']);
      expect(csTrancheDe(0, [1, 5, 15, 50]), 0);
      expect(csTrancheDe(4, [1, 5, 15, 50]), 1);
      expect(csTrancheDe(50, [1, 5, 15, 50]), 4);
      expect(csTrancheDe(null, [1, 5, 15, 50]), isNull);
    });
    test('ventilation par tranche et sexe, mois filtré, code saisi hors référentiel', () {
      final ref = [
        {'code': 'A00', 'libelle': 'Libellé A', 'notifiable': true},
      ];
      final patients = {
        'P1': {'code': 'P1', 'sexe': 'F', 'dateNaissance': '2026-05-01'},
        'P2': {'code': 'P2', 'sexe': 'M', 'dateNaissance': '1970-01-01'},
      };
      final cons = [
        {'patientCode': 'P1', 'date': '2026-11-10T09:00', 'pathologies': ['A00']},
        {'patientCode': 'P2', 'date': '2026-11-12T09:00', 'pathologies': ['A00']},
        {'patientCode': 'P2', 'date': '2026-11-13T09:00', 'diagnosticCode': 'Z99', 'diagnosticLibelle': 'Saisi'},
        {'patientCode': 'P2', 'date': '2026-10-13T09:00', 'pathologies': ['A00']},
      ];
      final l = csMorbiditeVentilee(consultations: cons, referentiel: ref, patientsParCode: patients, debuts: const [1, 5, 15, 50], mois: '2026-11');
      expect([for (final x in l) x.code], ['A00', 'Z99']);
      expect(l.first.total, 2);
      expect(l.first.femmes[0], 1);
      expect(l.first.hommes[4], 1);
      expect(l.first.notifiable, isTrue);
      expect(l.last.horsReferentiel, isTrue);
      expect(l.last.libelle, 'Saisi');
    });
  });

  test('import du référentiel : entêtes, doublons, déjà présents, lignes incomplètes nommés', () {
    final r = csLireReferentielPathologies([
      ['Code', 'Libellé', 'Chapitre', 'Déclaration obligatoire'],
      ['A00', 'Premier', '', 'oui'],
      ['B01', 'Deuxième', 'inconnu', ''],
      ['A00', 'Doublon', '', ''],
      ['C02', '', '', ''],
      ['D03', 'Existant', '', ''],
      ['', '', '', ''],
    ], existants: [
      {'code': 'D03'}
    ]);
    expect([for (final f in r.fiches) f['code']], ['A00', 'B01']);
    expect(r.fiches.first['notifiable'], isTrue);
    expect(r.fiches[1]['chapitre'], 'autres');
    expect([for (final x in r.refus) x.$1], [4, 5, 6]);
    expect(csLireReferentielPathologies([
      ['x', 'y']
    ]).refus.single.$2, contains('code'));
  });
}
