import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/modules/pil/filtres_tableau_bord.dart';
import 'package:sigh_poste/modules/pil/pil_filtres_stats.dart';

import 'm14_aide.dart';

/// LES FILTRES AVANCÉS ET L'EXPORT DES TABLEAUX DE BORD (Direction, 06/12/2026) : chaque tableau de bord porte le bandeau de filtres, ses indicateurs se recalculent
/// sur le filtre, et « Exporter » écrit ce que l'écran montre, filtres en force en tête. Les listes d'assurance reçoivent le filtre « Période » du tableau commun.
/// L'horloge est celle de `m14_aide.dart` (30/10/2026) ; le jeu livré est daté d'août à novembre 2026.
Magasin magasinComplet() => Magasin.depuisDossier(Magasin.collectionsDuJeu);

/// Le contrôleur du champ [champ] du bandeau (chaque champ du bandeau a le sien, relié au contrôleur de l'écran).
ControleurFormulaire bandeau(WidgetTester t, String champ) =>
    t.widgetList<FormulaireSigh>(find.byType(FormulaireSigh)).firstWhere((x) => x.controleur.champs.any((c) => c.nom == champ)).controleur;

/// Les champs que porte le bandeau.
Set<String> champsBandeau(WidgetTester t) => {
      for (final f in t.widgetList<FormulaireSigh>(find.byType(FormulaireSigh)))
        for (final c in f.controleur.champs) c.nom
    };

Future<void> poser(WidgetTester t, String champ, String valeur) async {
  bandeau(t, champ).poser(champ, valeur);
  await t.pump(const Duration(milliseconds: 300));
}

/// La valeur de l'indicateur dont le libellé est l'un de [libelles].
// Quatre cartes au plus (Direction, 07/12/2026) : l'indicateur se lit sur sa carte, ou dans la ligne de synthèse sous la grille.
String kpi(WidgetTester t, List<String> libelles) => [
      for (final k in t.widgetList<KpiSigh>(find.byType(KpiSigh))) (k.libelle, k.valeur),
      for (final s in t.widgetList<SyntheseSigh>(find.byType(SyntheseSigh))) ...s.elements,
    ].firstWhere((k) => libelles.contains(k.$1)).$2;

Future<void> pomper(WidgetTester t) async {
  for (var i = 0; i < 6; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  final ecrits = <String, List<int>>{};
  late Future<String> Function(List<int>, String) avant;
  setUp(() {
    ecrits.clear();
    avant = ExportPoste.enregistrer;
    ExportPoste.enregistrer = (o, n) async {
      ecrits[n] = o;
      return '/tmp/$n';
    };
  });
  tearDown(() => ExportPoste.enregistrer = avant);

  group('les périodes d’un tableau de bord', () {
    test('le jour et la semaine civile (du lundi au dimanche)', () {
      // Le 30/10/2026 est un vendredi.
      expect(pilBornesPeriode('jour', DateTime(2026, 10, 30)), ('2026-10-30', '2026-10-30'));
      expect(pilBornesPeriode('semaine', DateTime(2026, 10, 30)), ('2026-10-26', '2026-11-01'));
      expect(pilBornesPeriode('semaine', DateTime(2026, 11, 1)), ('2026-10-26', '2026-11-01'), reason: 'le dimanche clôt la semaine');
    });
    test('le filtre « Période » d’une liste joue la date de la ligne à la date du poste', () {
      final f = tbFiltrePeriode('date', () => DateTime(2026, 10, 30));
      expect(f.options.map((o) => o.valeur), containsAll(['jour', 'semaine', 'mois', 'annee']));
      expect(f.options.map((o) => o.valeur), isNot(contains('perso')));
      expect(f.correspond!({'date': '2026-10-15'}, 'mois'), isTrue);
      expect(f.correspond!({'date': '2026-08-01'}, 'mois'), isFalse);
      expect(f.correspond!({'date': null}, 'mois'), isFalse, reason: 'une ligne sans date n’est dans aucune période');
    });
  });

  // écran → (nom d'export, champ à poser, valeur, libellés de l'indicateur qui doit bouger)
  const ecrans = <String, (String, String, String, List<String>)>{
    'm8-dashboard': ('tableau-bord-facturation', 'periode', 'mois', ['Nombre de factures']),
    'm9-dashboard': ('tableau-bord-assurances', 'periode', 'mois', ['Factures avec prise en charge']),
    'mecef-dashboard': ('tableau-bord-fiscal', 'periode', 'mois', ['Factures validées']),
    'm12-dashboard': ('tableau-bord-comptabilite', 'periode', 'mois', ['Écritures de l’exercice']),
    'm6-dashboard': ('tableau-bord-stocks', 'periode', 'annee', ['Mouvements du mois', 'Mouvements sur la période']),
    'm10-dashboard': ('tableau-bord-rh', 'periode', 'mois', ['Effectif total']),
  };
  for (final e in ecrans.entries) {
    final (nom, champ, valeur, libelles) = e.value;
    casM14('${e.key} : le bandeau de filtres, l’indicateur recalculé sur la période, l’export écrit le filtre et les indicateurs', (t) async {
      await ouvrirM14(t, magasinComplet(), e.key);
      expect(find.byKey(Key('tb:exporter:$nom')), findsOneWidget);
      expect(find.byKey(Key('tb:imprimer:$nom')), findsOneWidget);
      expect(find.byKey(const Key('pil:toute-periode')), findsOneWidget);
      expect(champsBandeau(t), containsAll(['periode', 'du', 'au']));
      expect(champsBandeau(t).length, greaterThan(3), reason: 'au moins un axe propre à l’écran');
      final sansFiltre = kpi(t, libelles);
      await poser(t, champ, valeur);
      expect(bandeau(t, 'du')['du'], isNot(anyOf(isNull, '')), reason: 'la période prédéfinie pose les bornes');
      final filtre = kpi(t, libelles);
      expect(filtre, isNot(sansFiltre), reason: 'l’indicateur se recalcule sur la période');

      await t.ensureVisible(find.byKey(Key('tb:exporter:$nom')));
      await t.tap(find.byKey(Key('tb:exporter:$nom')));
      await pomper(t);
      await t.tap(find.byKey(const Key('export:format:csv')));
      await pomper(t);
      expect(ecrits.keys.single, startsWith(nom));
      final csv = utf8.decode(ecrits.values.single, allowMalformed: true);
      expect(csv, contains('Période'), reason: 'le filtre en force est écrit dans l’export');
      expect(csv, contains('Indicateur'));
      expect(csv, contains(libelles.last));

      // « Réinitialiser les filtres » : l'indicateur revient à sa valeur d'avant.
      await t.ensureVisible(find.byKey(const Key('pil:toute-periode')));
      await t.tap(find.byKey(const Key('pil:toute-periode')));
      await pomper(t);
      expect(kpi(t, libelles), sansFiltre);
    });
  }

  casM14('m11-dashboard : mois de paie, service et fonction ; la masse se recalcule sur le service ; l’export écrit le filtre', (t) async {
    await ouvrirM14(t, magasinComplet(), 'm11-dashboard');
    expect(find.byKey(const Key('tb:exporter:tableau-bord-paie')), findsOneWidget);
    expect(champsBandeau(t), containsAll(['mois', 'service']));
    expect(champsBandeau(t), isNot(contains('du')), reason: 'la paie se calcule par mois : pas de période libre');
    final sansFiltre = kpi(t, ['Masse salariale brute']);
    final service = bandeau(t, 'service').champs.firstWhere((c) => c.nom == 'service').options[1];
    await poser(t, 'service', service.valeur);
    expect(kpi(t, ['Masse salariale brute']), isNot(sansFiltre));
    await t.ensureVisible(find.byKey(const Key('tb:exporter:tableau-bord-paie')));
    await t.tap(find.byKey(const Key('tb:exporter:tableau-bord-paie')));
    await pomper(t);
    await t.tap(find.byKey(const Key('export:format:csv')));
    await pomper(t);
    final csv = utf8.decode(ecrits.values.single, allowMalformed: true);
    expect(csv, contains('Service'));
    expect(csv, contains(service.libelle));
    expect(csv, contains('Masse salariale brute'));
  });

  casM14('m8-dashboard : la compagnie, le statut et le patient bornent les factures ; sans filtre, la grille est celle d’avant', (t) async {
    final m = magasinComplet();
    await ouvrirM14(t, m, 'm8-dashboard');
    expect(find.text('Chiffre d’affaires sur le filtre'), findsNothing);
    expect(kpi(t, ['Nombre de factures']), '${m.collection('factures').actives.length}');
    expect(champsBandeau(t), containsAll(['assureur', 'type', 'prestation', 'statutPaiement', 'patient']));
    await poser(t, 'statutPaiement', 'impayee');
    final impayees = m.collection('factures').actives.where((x) => x['statutPaiement'] == 'impayee').length;
    expect(kpi(t, ['Nombre de factures']), '$impayees');
    expect(find.text('Chiffre d’affaires sur le filtre'), findsOneWidget);
    await poser(t, 'patient', 'aucun patient ne porte ce nom');
    expect(kpi(t, ['Nombre de factures']), '0');
  });

  for (final ecran in ['m9-prises-en-charge', 'm9-relances']) {
    casM14('$ecran : le tableau porte le filtre « Période », que son export suit', (t) async {
      await ouvrirM14(t, magasinComplet(), ecran);
      final tableau = t.widgetList<TableauSigh>(find.byType(TableauSigh)).first;
      expect(tableau.filtres.map((f) => f.nom), contains('periode'));
      expect(tableau.exportable, isTrue);
    });
  }
}
