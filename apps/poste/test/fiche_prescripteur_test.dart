import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_poste/core/config_poste.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/main.dart';
import 'package:sigh_poste/shell/contexte_ecran.dart';

import 'aide_polices.dart';
import 'package:sigh_poste/modules/fiches/fiches.dart' show defsFiches;
import 'fiches_complements_test.dart' show magasin;

/// « Fiche prescripteur / exécutant » (Direction, 24/11/2026, image 150) : sélecteur sans sélection, état vide utile, fiche à onglets avec indicateurs ; l'écran et sa liste sont au ruban RH.
/// Captures (sur demande) : `SIGH_CAPTURES=1 flutter test test/fiche_prescripteur_test.dart` écrit dans docs/modifications/captures-direction-2026-11-24.
final donnees = DonneesNavigation.depuisDossier();
final auj = DateTime(2026, 11, 24, 10);
final bool _captures = Platform.environment['SIGH_CAPTURES'] != null;
const _sortie = '../../docs/modifications/captures-direction-2026-11-24';

Future<void> monter(WidgetTester t, Magasin m, {String role = 'admin', String ecran = 'm14-soignant-fiche'}) async {
  t.view.physicalSize = const Size(1440, 1000);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  await t.pumpWidget(RepaintBoundary(
      key: const Key('cap'),
      child: SighPoste(key: UniqueKey(), donnees: donnees, config: ConfigPoste(mode: ModePoste.fileul, role: role), ecranInitial: ecran, magasin: m, horloge: () => auj)));
  await attendre(t);
}

Future<void> attendre(WidgetTester t) async {
  for (var i = 0; i < 6; i++) {
    await t.pump(const Duration(milliseconds: 150));
  }
}

Future<void> capturer(WidgetTester t, String nom) async {
  if (!_captures) return;
  await t.runAsync(() async {
    final RenderRepaintBoundary b = t.renderObject(find.byKey(const Key('cap')));
    final ui.Image img = await b.toImage(pixelRatio: 1.0);
    final d = await img.toByteData(format: ui.ImageByteFormat.png);
    Directory(_sortie).createSync(recursive: true);
    File('$_sortie/$nom.png').writeAsBytesSync(d!.buffer.asUint8List());
  });
}

Finder onglet(String t) => find.descendant(of: find.byKey(const Key('kit:onglets-barre')), matching: find.textContaining(t));

void cas(String nom, Future<void> Function(WidgetTester) corps) => testWidgets(nom, (t) async {
      await corps(t);
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 10));
    });

void main() {
  setUpAll(chargerPolices);
  tearDown(ToastsSigh.viderPourTests);

  test('« Prescripteurs & exécutants de soins » et sa fiche quittent Système pour le ruban RH (rangée « Personnel de soins »), droits inchangés', () {
    for (final id in ['m14-soignants', 'm14-soignant-fiche']) {
      final e = donnees.manifeste.ecran(id)!;
      expect(e.domaine, DonneesNavigation.domaineRubanRh, reason: id);
      expect(e.moduleLabel, DonneesNavigation.libelleRangeePersonnelSoins, reason: id);
      expect(e.module, 'M14', reason: id);
      expect(donnees.manifeste.rangeeDe(id)!.domaine, DonneesNavigation.domaineRubanRh, reason: id);
    }
    final secu = donnees.manifeste.rangees.firstWhere((r) => r.domaine == 'Système' && r.code == 'M14');
    expect(secu.ecrans, isNot(contains('m14-soignants')));
    expect(secu.ecrans, containsAll(['m14-utilisateurs', 'm14-roles', 'm14-audit']));
    final rolesSoignants = donnees.matrice.rolesBruts.map((r) => '${r['id']}').where((r) => donnees.matrice.peutVoir(r, 'm14-soignants')).toSet();
    expect(rolesSoignants, isNotEmpty);
    for (final r in donnees.matrice.rolesBruts.map((x) => '${x['id']}')) {
      expect(donnees.matrice.peutVoir(r, 'm14-soignant-fiche'), donnees.matrice.peutVoir(r, 'm14-soignants'), reason: r);
      final ruban = donnees.manifeste.ruban(donnees.matrice, r, estMere: false);
      final rh = ruban.where((d) => d.nom == 'RH').expand((d) => d.rangees).where((g) => g.label == 'Personnel de soins');
      expect(rh.isNotEmpty, rolesSoignants.contains(r), reason: 'ruban RH, rôle $r');
      final sys = ruban.where((d) => d.nom == 'Système').expand((d) => d.rangees).expand((g) => g.ecrans).map((e) => e.id);
      expect(sys, isNot(contains('m14-soignants')), reason: r);
    }
  });

  cas('sans sélection et sans soignant : état vide utile, avec les commandes du rôle', (t) async {
    final m = magasin();
    // Paie v2 (06/12/2026) : la liste est consolidée (personnel soignant RH compris) ; l'état vide suppose ni soignant ni personnel soignant.
    m.collection('soignants').remplacerContenu([]);
    m.collection('personnel').remplacerContenu([]);
    await monter(t, m);
    expect(find.byKey(const Key('fiche-selecteur-vide')), findsOneWidget);
    expect(find.textContaining('fiches du personnel'), findsOneWidget);
    expect(find.byKey(const Key('fiche-soignant-vide-personnel')), findsOneWidget);
    expect(find.byKey(const Key('fiche-soignant-vide-declarer')), findsOneWidget);
    await capturer(t, '150-apres-sans-selection-vide');
    await t.tap(find.byKey(const Key('fiche-soignant-vide-personnel')));
    await attendre(t);
    expect((find.byType(ContexteEcran).evaluate().first.widget as ContexteEcran).ecranId, 'm10-personnel');
  });

  cas('sans sélection : le sélecteur liste les soignants, on cherche, on choisit', (t) async {
    await monter(t, magasin());
    expect(find.byKey(const Key('fiche-selecteur')), findsOneWidget);
    expect(find.text('IDOHOU Abraham'), findsOneWidget);
    expect(find.text('GANDONOU Rose'), findsOneWidget);
    await capturer(t, '150-apres-sans-selection-soignants');
    await t.enterText(find.byType(TextField).first, 'gandonou');
    await attendre(t);
    expect(find.text('IDOHOU Abraham'), findsNothing);
    await t.tap(find.text('GANDONOU Rose'));
    await attendre(t);
    expect(find.byKey(const Key('fiche-soignant-entete')), findsOneWidget);
  });

  cas('fiche choisie : en-tête, indicateurs, onglets, ordonnances lues du magasin ; retour au sélecteur', (t) async {
    await monter(t, magasin());
    await t.tap(find.text('GANDONOU Rose'));
    await attendre(t);
    expect(find.byKey(const Key('kit:kpi')), findsNWidgets(3));
    for (final n in ['Habilitations', 'Secteurs', 'Ordonnances', 'Analyses prescrites', 'Journal']) {
      expect(onglet(n), findsOneWidget, reason: n);
    }
    await capturer(t, '150-apres-fiche-selectionnee');
    await t.tap(onglet('Ordonnances'));
    await attendre(t);
    expect(find.textContaining('ORD-2026-00001'), findsWidgets);
    await t.tap(onglet('Analyses prescrites'));
    await attendre(t);
    expect(find.text('Aucune analyse prescrite par ce soignant.'), findsOneWidget);
    await t.tap(onglet('Secteurs'));
    await attendre(t);
    expect(find.text('Aucun secteur affecté à ce soignant.'), findsOneWidget);
    expect(t.getSize(find.byKey(const Key('fiche-soignant-changer'))).height, greaterThanOrEqualTo(36));
    await t.tap(find.byKey(const Key('fiche-soignant-changer')));
    await attendre(t);
    expect(find.byKey(const Key('fiche-selecteur')), findsOneWidget);
  });

  cas('fiche certificat / attestation sans sélection : sélecteur des pièces (ou état vide utile) au lieu de « Aucun élément enregistré »', (t) async {
    await monter(t, magasin(), ecran: 'm1-piece-fiche');
    expect(find.byKey(const Key('fiche-selecteur')), findsOneWidget);
    expect(find.textContaining('CMA 001/001'), findsOneWidget);
    expect(find.text('Aucun élément enregistré.'), findsNothing);
    await capturer(t, '151-apres-fiche-certificat-sans-selection');
    await t.tap(find.textContaining('CMA 001/001'));
    await attendre(t);
    expect(find.byKey(const Key('fiche-selecteur')), findsNothing);
    expect((find.byType(ContexteEcran).evaluate().first.widget as ContexteEcran).ecranId, 'm1-piece-fiche');
  });

  cas('fiche certificat / attestation sans pièce : état vide utile avec la commande vers le registre', (t) async {
    final m = magasin();
    m.collection('pieces').remplacerContenu([]);
    await monter(t, m, ecran: 'm1-piece-fiche');
    expect(find.byKey(const Key('fiche-selecteur-vide')), findsOneWidget);
    expect(find.byKey(const Key('fiche-selecteur-vide-liste')), findsOneWidget);
    await capturer(t, '151-apres-fiche-certificat-vide');
    await t.tap(find.byKey(const Key('fiche-selecteur-vide-liste')));
    await attendre(t);
    expect((find.byType(ContexteEcran).evaluate().first.widget as ContexteEcran).ecranId, 'm1-pieces');
  });

  for (final ecran in defsFiches.keys) {
    cas('« $ecran » sans sélection : jamais le message nu « Aucun élément enregistré »', (t) async {
      await monter(t, magasin(), ecran: ecran);
      expect(find.text('Aucun élément enregistré.'), findsNothing);
      expect(find.byKey(const Key('fiche-selecteur')).evaluate().length + find.byKey(const Key('fiche-selecteur-vide')).evaluate().length, 1);
      expect(t.takeException(), isNull);
    });
  }
}
