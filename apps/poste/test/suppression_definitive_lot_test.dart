import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/core/config_poste.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/kit/suppression_definitive.dart';
import 'package:sigh_poste/main.dart';
import 'package:sigh_poste/shell/contexte_ecran.dart';

import 'aide_polices.dart';

/// LA SUPPRESSION DÉFINITIVE EN MASSE de l'onglet « Archivés » (Direction, 03/12/2026) : la même fonction que la commande de ligne (décision du 29/11/2026), appliquée à la sélection.
/// Administrateur seul (commande ABSENTE sinon), jamais une fiche active, une fiche encore utilisée refusée avec code, motif et geste, un lot partiel dit ce qui est supprimé et ce qui est refusé,
/// confirmation avec le nombre de fiches et « IRRÉVERSIBLE », journalisée.
final donnees = DonneesNavigation.depuisDossier();

Map<String, Object?> patient(String id, {String statut = 'actif'}) => {'id': id, 'code': 'CBG/$id/26', 'nom': 'NOM$id', 'prenom': 'Prenom$id', 'sexe': 'F', 'statut': statut, 'telephone': '97000000'};

Magasin magasin({List<Map<String, Object?>> consultations = const []}) => Magasin({
      'patients': [patient('P1', statut: 'archive'), patient('P2'), patient('P3', statut: 'archive'), patient('P4', statut: 'archive')],
      'consultations': consultations,
      collectionLots: const [],
      'audit': const [],
    });

Future<void> ouvrir(WidgetTester t, Magasin m, {required String role, bool archives = true}) async {
  t.view.physicalSize = const Size(1600, 1400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  await t.pumpWidget(SighPoste(
      key: UniqueKey(),
      donnees: donnees,
      config: ConfigPoste(mode: ModePoste.fileul, role: role),
      ecranInitial: 'm1-patients',
      magasin: m,
      horloge: () => DateTime(2026, 12, 3)));
  for (var i = 0; i < 4; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
  if (archives) {
    await t.tap(find.textContaining('Archivés').first);
    await t.pump(const Duration(milliseconds: 300));
  }
}

Finder get groupe => find.byKey(const Key('archives:suppression-definitive-groupe'));

Future<void> pomper(WidgetTester t) async {
  for (var i = 0; i < 6; i++) {
    await t.pump(const Duration(milliseconds: 150));
  }
}

void main() {
  setUpAll(chargerPolices);
  tearDown(() => sauvegardeAvantSuppressionInjectee = null);

  testWidgets('l’administrateur coche des fiches archivées : « Supprimer définitivement » paraît (danger) ; sans sélection, rien', (t) async {
    await ouvrir(t, magasin(), role: 'admin');
    expect(groupe, findsNothing);
    await t.tap(find.bySemanticsLabel('Sélectionner la ligne').first);
    await t.pump();
    expect(groupe, findsOneWidget);
    expect(find.descendant(of: groupe, matching: find.text('Supprimer définitivement')), findsOneWidget);
    expect((t.widget(groupe) as BoutonSigh).variante, VarianteBouton.danger);
    await t.tap(find.text('Tout désélectionner'));
    await t.pump();
    expect(groupe, findsNothing);
    await t.pump(const Duration(seconds: 6));
  });

  testWidgets('un autre rôle : la commande en masse est ABSENTE (jamais grisée)', (t) async {
    await ouvrir(t, magasin(), role: 'reception');
    final cases = find.bySemanticsLabel('Sélectionner la ligne');
    if (cases.evaluate().isNotEmpty) {
      await t.tap(cases.first);
      await t.pump();
    }
    expect(groupe, findsNothing);
    expect(find.text('Supprimer définitivement'), findsNothing);
    await t.pump(const Duration(seconds: 6));
  });

  testWidgets('l’onglet des fiches ACTIVES n’offre jamais la suppression définitive en masse (seulement « Archiver »)', (t) async {
    await ouvrir(t, magasin(), role: 'admin', archives: false);
    await t.tap(find.bySemanticsLabel('Sélectionner la ligne').first);
    await t.pump();
    expect(groupe, findsNothing);
    expect(find.text('Supprimer définitivement'), findsNothing);
    expect(find.byKey(const Key('kit:tableau-archiver-selection')), findsOneWidget);
    await t.pump(const Duration(seconds: 6));
  });

  testWidgets('lot avec un refus : la fiche utilisée est refusée (code, motif, geste), les autres sont supprimées, le journal l’écrit', (t) async {
    final m = magasin(consultations: [
      {'id': 'C1', 'patientId': 'P1', 'statut': 'actif'}
    ]);
    sauvegardeAvantSuppressionInjectee = (_) async => 'C:/donnees/sauvegardes-avant-suppression/sigh-avant-suppression-essai.sghx';
    await ouvrir(t, m, role: 'admin');
    await t.tap(find.bySemanticsLabel('Tout sélectionner'));
    await t.pump();
    expect(find.text('3 lignes sélectionnées'), findsOneWidget);
    await t.tap(groupe);
    await pomper(t);
    // La confirmation dit le nombre de fiches ACCEPTÉES (2 sur 3) et l'irréversibilité.
    expect(find.text('Supprimer définitivement 2 fiches ?'), findsOneWidget);
    expect(find.textContaining('IRRÉVERSIBLE'), findsOneWidget);
    expect(find.textContaining('1 fiche(s) du lot ne seront pas supprimées'), findsOneWidget);
    await t.enterText(find.byType(TextField).last, 'doublons');
    await t.tap(find.widgetWithText(BoutonSigh, 'Supprimer définitivement').last);
    await pomper(t);
    final col = m.collection('patients');
    expect(col.archivees.map((f) => f['id']), ['P1'], reason: 'la fiche utilisée reste archivée, restaurable');
    expect(col.toutesAvecSupprimees.where((f) => f['statut'] == 'supprime').map((f) => f['id']).toSet(), {'P3', 'P4'});
    expect(col.parId('P2'), isNotNull, reason: 'une fiche active n’est jamais touchée');
    expect(find.text('2 fiches supprimées définitivement.'), findsOneWidget);
    expect(find.text('1 fiche n’a pas été supprimée.'), findsOneWidget);
    expect(find.textContaining('FICHE_UTILISEE'), findsOneWidget);
    final journal = m.collection('audit').toutes.where((e) => '${e['action']}' == 'Suppression définitive (sauvegarde)').toList();
    expect(journal, hasLength(1));
    expect('${journal.first['utilisateur']}', isNotEmpty, reason: 'aucune action anonyme');
    await t.pump(const Duration(seconds: 10));
  });

  testWidgets('tout le lot refusé : aucune confirmation, rien n’est supprimé, un refus nommé par fiche', (t) async {
    final m = magasin(consultations: [
      {'id': 'C1', 'patientId': 'P1', 'statut': 'actif'},
      {'id': 'C3', 'patientId': 'P3', 'statut': 'actif'},
    ]);
    sauvegardeAvantSuppressionInjectee = (_) async => throw StateError('ne doit pas être appelée');
    await ouvrir(t, m, role: 'admin');
    final cases = find.bySemanticsLabel('Sélectionner la ligne');
    // P1 et P3 sont les deux premières lignes archivées (P4 reste libre et non cochée).
    await t.tap(cases.at(0));
    await t.tap(cases.at(1));
    await t.pump();
    await t.tap(groupe);
    await pomper(t);
    expect(find.textContaining('DÉFINITIVE et IRRÉVERSIBLE'), findsNothing, reason: 'le refus vient AVANT la fenêtre de confirmation');
    expect(find.text('2 fiches refusées, rien n’est supprimé.'), findsOneWidget);
    expect(m.collection('patients').archivees.length, 3);
    await t.pump(const Duration(seconds: 10));
  });

  testWidgets('le refus d’une fiche est le même pour l’unitaire et le lot ; jamais sur une fiche non archivée', (t) async {
    final m = magasin(consultations: [
      {'id': 'C1', 'patientId': 'P1', 'statut': 'actif'}
    ]);
    late ContexteEcran c;
    await t.pumpWidget(MaterialApp(
        home: ContexteEcran(
            ecranId: 'm1-patients',
            role: 'admin',
            droit: const Droit(voir: true, editer: true, annuler: true),
            magasin: m,
            aller: (_) {},
            utilisateur: 'Admin',
            horloge: () => DateTime(2026, 12, 3),
            child: Builder(builder: (ctx) {
              c = ContexteEcran.of(ctx);
              return const SizedBox();
            }))));
    final col = m.collection('patients');
    expect(refusFicheSuppressionDefinitive(c, col, col.parId('P2')!)!.code, 'FICHE_NON_ARCHIVEE');
    expect(refusFicheSuppressionDefinitive(c, col, col.parId('P1')!)!.code, 'FICHE_UTILISEE');
    expect(refusFicheSuppressionDefinitive(c, col, col.parId('P3')!), isNull);
    expect(refusSuppressionDefinitive(c, col, [col.parId('P3')!, col.parId('P1')!]), contains('est encore utilisée par'));
  });
}
