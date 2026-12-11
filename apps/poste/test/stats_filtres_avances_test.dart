import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/modules/pil/pil_filtres_stats.dart';

import 'm14_aide.dart';

/// LES FILTRES AVANCÉS ET L'EXPORT DES STATISTIQUES CLINIQUES (Direction, 05/12/2026) : la période prédéfinie, le sexe, la tranche d'âge et les axes propres
/// à chaque écran ; un bouton d'export des indicateurs ; un tableau de détail exportable. Filtre vide = les chiffres d'avant (les vecteurs de la maquette le prouvent
/// dans `pil_ecrans_test.dart`).
Magasin magasinComplet() => Magasin.depuisDossier(Magasin.collectionsDuJeu);

Future<void> poserChamp(WidgetTester t, String champ, String valeur) async {
  final f = t.widgetList<FormulaireSigh>(find.byType(FormulaireSigh)).firstWhere((x) => x.controleur.champs.any((c) => c.nom == champ));
  f.controleur.poser(champ, valeur);
  await t.pump(const Duration(milliseconds: 300));
}

Object? valeurChamp(WidgetTester t, String champ) =>
    t.widgetList<FormulaireSigh>(find.byType(FormulaireSigh)).firstWhere((x) => x.controleur.champs.any((c) => c.nom == champ)).controleur[champ];

void main() {
  group('les périodes prédéfinies', () {
    final auj = DateTime(2026, 12, 5);
    test('ce mois-ci, le mois précédent, le trimestre, l’année et l’année précédente', () {
      expect(pilBornesPeriode('mois', auj), ('2026-12-01', '2026-12-31'));
      expect(pilBornesPeriode('mois-1', auj), ('2026-11-01', '2026-11-30'));
      expect(pilBornesPeriode('trim', auj), ('2026-10-01', '2026-12-31'));
      expect(pilBornesPeriode('annee', auj), ('2026-01-01', '2026-12-31'));
      expect(pilBornesPeriode('annee-1', auj), ('2025-01-01', '2025-12-31'));
      expect(pilBornesPeriode('30j', auj), ('2026-11-06', '2026-12-05'));
    });
    test('« Toute la période » et « Dates libres » ne posent aucune borne', () {
      expect(pilBornesPeriode('', auj), isNull);
      expect(pilBornesPeriode('perso', auj), isNull);
    });
    test('janvier : le mois précédent est décembre de l’année d’avant', () {
      expect(pilBornesPeriode('mois-1', DateTime(2027, 1, 15)), ('2026-12-01', '2026-12-31'));
    });
  });

  group('la liaison période / bornes', () {
    test('choisir une période pose « Du » et « Au » ; saisir une date à la main passe en « Dates libres » ; « Toute la période » vide les bornes', () {
      final f = pilControleurAvance();
      pilLierPeriode(f, () => DateTime(2026, 12, 5));
      f.poser('periode', 'trim');
      expect(f['du'], '2026-10-01');
      expect(f['au'], '2026-12-31');
      f.poser('du', '2026-11-15');
      expect(f['periode'], 'perso');
      f.poser('periode', '');
      expect(f['du'], '');
      expect(f['au'], '');
    });
  });

  group('la population filtrée', () {
    final patients = [
      {'id': 'P1', 'sexe': 'F', 'dateNaissance': '1995-03-10'},
      {'id': 'P2', 'sexe': 'M', 'dateNaissance': '2020-06-01'},
      {'id': 'P3', 'sexe': 'F'},
    ];
    final auj = DateTime(2026, 12, 5);
    final parPatient = pilParPatient(patients);
    final tranche = pilTranchesAgeExamens.firstWhere((t) => t.$3 <= 31 && t.$4 >= 31);

    test('sans axe, toute fiche passe, même sans patient connu', () {
      expect(pilPatientRetenu({'patientId': 'X'}, parPatient, const PilAxesPatient(), auj), isTrue);
    });
    test('le sexe filtre ; une fiche sans patient connu est écartée dès qu’un axe est posé', () {
      expect(pilPatientRetenu({'patientId': 'P1'}, parPatient, const PilAxesPatient(sexe: 'F'), auj), isTrue);
      expect(pilPatientRetenu({'patientId': 'P2'}, parPatient, const PilAxesPatient(sexe: 'F'), auj), isFalse);
      expect(pilPatientRetenu({'patientId': 'X'}, parPatient, const PilAxesPatient(sexe: 'F'), auj), isFalse);
    });
    test('la tranche d’âge filtre sur l’âge à aujourd’hui ; sans date de naissance, la fiche est écartée', () {
      final a = PilAxesPatient(age: tranche.$1);
      expect(pilPatientRetenu({'patientId': 'P1'}, parPatient, a, auj), isTrue);
      expect(pilPatientRetenu({'patientId': 'P2'}, parPatient, a, auj), isFalse);
      expect(pilPatientRetenu({'patientId': 'P3'}, parPatient, a, auj), isFalse);
    });
    test('la clé de liaison peut être celle de la mère (naissances)', () {
      expect(pilPatientRetenu({'mereId': 'P1'}, parPatient, PilAxesPatient(age: tranche.$1), auj, cle: 'mereId'), isTrue);
    });
    test('par tranche : les âges inconnus sont comptés à part, rien ne disparaît', () {
      final g = pilGraphParTranche([
        {'patientId': 'P1'},
        {'patientId': 'P2'},
        {'patientId': 'P3'},
      ], parPatient, auj, 'Fiches', 'Essai');
      expect(g.etiquettes.last, 'Âge inconnu');
      expect(g.series.first.donnees.fold<num>(0, (a, b) => a + b), 3);
    });
    test('par mois : les derniers mois portant des fiches, triés', () {
      final g = pilGraphParMois([
        {'d': '2026-10-02'},
        {'d': '2026-10-20'},
        {'d': '2026-11-03'},
        {'d': ''},
      ], 'd', 'Fiches', 'Essai');
      expect(g.etiquettes, ['2026-10', '2026-11']);
      expect(g.series.first.donnees, [2, 1]);
    });
  });

  group('l’export des indicateurs', () {
    test('une ligne par indicateur, par barre de graphique, par élément de classement et par ligne de tableau', () {
      final v = PilVue(
        kpis: [const PilKpi('Total', '12')],
        graphiques: [
          const PilGraphique('barres', ['a', 'b'], [PilSerie('S', [1, 2])], titre: 'G')
        ],
        classements: [
          const PilClassement([('x', 3)])
        ],
        tables: [
          const PilTable('T', ['Col', 'Val'], [
            ['r1', '5']
          ])
        ],
      );
      final l = pilLignesVue(v);
      expect(l.map((e) => e['rubrique']).toList(), ['Indicateur', 'G', 'G', 'Classement', 'T']);
      expect(l.first['valeur'], '12');
    });
  });

  group('les cinq écrans portent le bandeau avancé, le bouton d’export et un tableau de détail', () {
    const ecrans = {
      'm4-stats-maternite': ('stats-maternite', 'Détail des accouchements'),
      'm2-stats-echographie': ('stats-imagerie', 'Détail des comptes rendus'),
      'm2-stats-consultations': ('stats-consultations', 'Détail des consultations'),
      'm3-stats-bloc': ('stats-bloc', 'Détail des interventions'),
      'm3-stats-hospitalisations': ('stats-hospitalisations', 'Détail des séjours'),
    };
    for (final e in ecrans.entries) {
      casM14('${e.key} : période prédéfinie, tranche d’âge, bouton « Exporter les indicateurs », ${e.value.$2}', (t) async {
        await ouvrirM14(t, magasinComplet(), e.key);
        expect(find.byKey(Key('pil:exporter:${e.value.$1}')), findsOneWidget);
        expect(find.byKey(const Key('pil:toute-periode')), findsOneWidget);
        expect(valeurChamp(t, 'periode'), anyOf(isNull, ''));
        expect(find.text(e.value.$2), findsWidgets);
        await poserChamp(t, 'periode', 'annee-1');
        expect(valeurChamp(t, 'du'), '2025-01-01');
        expect(valeurChamp(t, 'au'), '2025-12-31');
      });
    }

    casM14('maternité : la tranche d’âge de la mère réduit les accouchements du détail, sans en perdre aucun hors tranche à l’affichage', (t) async {
      await ouvrirM14(t, magasinComplet(), 'm4-stats-maternite');
      for (var i = 0; i < 3; i++) {
        await t.drag(find.byType(Scrollable).first, const Offset(0, -1500));
        await t.pump(const Duration(milliseconds: 200));
      }
      int lignes() => (find.byType(TableauSigh).evaluate().first.widget as TableauSigh).lignes.length;
      final tous = lignes();
      expect(tous, greaterThan(0));
      final tranche = pilTranchesAgeExamens.last;
      await poserChamp(t, 'age', tranche.$1);
      final retenus = lignes();
      expect(retenus, lessThan(tous));
      // Toutes les lignes gardées portent un âge dans la tranche.
      final lignesVisibles = (find.byType(TableauSigh).evaluate().first.widget as TableauSigh).lignes;
      for (final l in lignesVisibles) {
        final age = int.parse('${l['age']}');
        expect(age >= tranche.$3 && age <= tranche.$4, isTrue, reason: 'âge ${l['age']}');
      }
      // Un type d’accouchement ajoute un axe : le détail ne grossit jamais.
      await poserChamp(t, 'age', '');
      expect(lignes(), tous);
    });

    casM14('« Réinitialiser les filtres » remet tous les axes à zéro', (t) async {
      await ouvrirM14(t, magasinComplet(), 'm3-stats-bloc');
      await poserChamp(t, 'periode', 'annee-1');
      await t.tap(find.byKey(const Key('pil:toute-periode')));
      await t.pump(const Duration(milliseconds: 300));
      expect(valeurChamp(t, 'du'), '');
      expect(valeurChamp(t, 'periode'), '');
    });
  });
}
