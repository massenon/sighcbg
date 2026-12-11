import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/core/config_poste.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/main.dart';

import 'aide_polices.dart';

/// Comportement de `m8-factures` (tranche 1) : les mêmes gestes que le scénario de la maquette — compte des KPI = recompte du magasin, onglets
/// avec leur compte, fiche en tiroir, archivage annulable et visible, commandes d'écriture ABSENTES sans le droit (jamais grisées).
final donnees = DonneesNavigation.depuisDossier();

Future<Magasin> magasin() async =>
    Magasin.depuisDossier(Magasin.collectionsDuJeu);

Future<void> ouvrir(WidgetTester t, Magasin m, {String role = 'admin'}) async {
  t.view.physicalSize = const Size(1600, 1000);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  await t.pumpWidget(SighPoste(
      key: UniqueKey(),
      donnees: donnees,
      config: ConfigPoste(mode: ModePoste.fileul, role: role),
      ecranInitial: 'm8-factures',
      magasin: m));
  for (var i = 0; i < 4; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Future<void> toucher(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.pump();
  await t.tap(f);
}

void main() {
  setUpAll(chargerPolices);
  tearDown(ToastsSigh.viderPourTests);

  testWidgets(
      'les KPI sont recalculés depuis le magasin (comme la maquette), pas recopiés',
      (t) async {
    final m = await magasin();
    await ouvrir(t, m);
    final f = m.collection('factures').actives;
    num somme(String k) => f.fold<num>(0, (a, r) => a + ((r[k] as num?) ?? 0));
    // Quatre cartes au plus (Direction, 07/12/2026) : les quatre premiers indicateurs sur leurs cartes, les trois autres dans la ligne de synthèse, dans le même ordre.
    final valeurs = [
      for (final w
          in t.widgetList<Text>(find.byKey(const Key('kit:kpi-valeur'))))
        w.data,
      for (final s in t.widgetList<SyntheseSigh>(find.byType(SyntheseSigh)))
        for (final e in s.elements) e.$2,
    ];
    expect(valeurs, [
      nombre(f.length),
      // Chiffre d'affaires : hors part prise en charge du personnel (Direction, 06/12/2026).
      money(somme('montantTTC') - somme('partPersonnel')),
      money(somme('montantPaye')),
      money(somme('reliquat')),
      // Les totaux du filtre (Direction, 06/12/2026) : le montant total des pièces, la part des assureurs, la part des assurés.
      money(somme('montantTTC')),
      money(f.where((r) => r['assureur'] != null).fold<num>(0, (a, r) => a + ((r['partAssurance'] as num?) ?? 0))),
      money(somme('partPatient')),
    ]);
  });

  testWidgets(
      'onglets « Toutes les factures » et « Archivés » avec leurs comptes ; 15 lignes par page',
      (t) async {
    final m = await magasin();
    await ouvrir(t, m);
    expect(find.byKey(const Key('kit:onglet:liste:actif')), findsOneWidget);
    expect(
        find.text(
            'Affichage de 1 à 15 sur ${m.collection('factures').actives.length} enregistrements'),
        findsOneWidget);
    await toucher(t, find.byKey(const Key('kit:onglet:archives')));
    await t.pump();
    expect(find.text('Aucun enregistrement archivé.'), findsOneWidget);
  });

  testWidgets(
      'archiver est confirmé, visible et ANNULABLE ; la fiche reste au magasin',
      (t) async {
    final m = await magasin();
    await ouvrir(t, m);
    final col = m.collection('factures');
    final avant = col.actives.length;
    final cible = (col.actives
          ..sort((a, b) => '${b['date']}'.compareTo('${a['date']}')))
        .first;
    await toucher(t, find.byTooltip('Archiver').first);
    await t.pumpAndSettle();
    expect(find.text('Archiver cet enregistrement ?'), findsOneWidget);
    await t.tap(find.text('Archiver').last);
    await t.pumpAndSettle();
    expect(col.actives.length, avant - 1);
    expect(col.parId(cible['id']), isNotNull,
        reason: 'archivage LOGIQUE : jamais de suppression physique');
    expect(find.text('Enregistrement archivé.'), findsOneWidget);
    await t.tap(find.text('Annuler'));
    await t.pumpAndSettle();
    expect(col.actives.length, avant);
    expect(find.text('Action annulée.'), findsOneWidget,
        reason: 'l’annulation doit être VISIBLE');
    await t.pump(
        const Duration(seconds: 10)); // les messages se referment d'eux-mêmes
  });

  testWidgets(
      'clic sur une ligne : fiche en tiroir avec le détail et l’archivage au pied',
      (t) async {
    final m = await magasin();
    await ouvrir(t, m);
    final f = (m.collection('factures').actives
          ..sort((a, b) => '${b['date']}'.compareTo('${a['date']}')))
        .first;
    await toucher(t, find.text('${f['patient']}').first);
    await t.pumpAndSettle();
    expect(find.byKey(const Key('kit:tiroir-panneau')), findsOneWidget);
    expect(find.text('Montant TTC'), findsOneWidget);
    expect(find.text('Mode de règlement'), findsWidgets, reason: 'la fiche, et l’axe du bandeau de filtres');
    expect(find.text('Archiver'), findsWidgets);
  });

  testWidgets(
      'RBAC : le caissier (voir+éditer, sans annuler) n’a AUCUNE commande d’archivage ; la direction (lecture) n’a pas « Nouveau »',
      (t) async {
    final m = await magasin();
    await ouvrir(t, m, role: 'caissier');
    expect(find.text('Nouveau'), findsOneWidget);
    expect(find.byTooltip('Archiver'), findsNothing,
        reason: 'commande ABSENTE, pas grisée');
    expect(find.byTooltip('Consulter'), findsWidgets);
    await ouvrir(t, m, role: 'direction');
    expect(find.text('Nouveau'), findsNothing);
    expect(find.widgetWithText(BoutonSigh, 'Nouvelle facture'), findsNothing);
    expect(find.textContaining('Lecture seule'), findsOneWidget,
        reason: 'une restriction s’annonce');
    expect(find.byTooltip('Archiver'), findsNothing);
  });

  testWidgets('un magasin vide affiche l’état vide, pas une erreur', (t) async {
    await ouvrir(t, Magasin());
    expect(find.text('Aucune facture enregistrée.'), findsOneWidget);
    expect(find.text('Affichage'), findsNothing);
  });

  test('le jeu de démonstration est celui de la maquette (engendré, non édité)',
      () {
    final f =
        jsonDecode(File('test/fixtures/jeu_reference/factures.json').readAsStringSync())
            as List;
    expect(f.length, greaterThan(100));
    expect((f.first as Map).containsKey('numero'), isTrue);
  });

  testWidgets(
      'accès rapides DÉDUITS du manifeste : voisins du module puis accueil du module, sans doublon d\'une action déclarée',
      (t) async {
    final m = await magasin();
    await ouvrir(t, m);
    // Factures déclare 2 actions (Avoirs, Nouvelle facture) → UN seul raccourci déduit (le voisin), « Nouvelle facture » n'est pas reproposé.
    expect(find.widgetWithText(BoutonSigh, 'Tableau de bord facturation'),
        findsOneWidget);
    expect(find.widgetWithText(BoutonSigh, 'Nouvelle facture'), findsOneWidget);
    await toucher(
        t, find.widgetWithText(BoutonSigh, 'Tableau de bord facturation'));
    for (var i = 0; i < 3; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Chiffre d’affaires du jour'), findsOneWidget);
    // Sans le droit de VOIR l'écran voisin, le raccourci est ABSENT (le ruban est déjà filtré par le rôle).
    await ouvrir(t, m, role: 'caissier');
    expect(
        find.widgetWithText(BoutonSigh, 'Facturation & Caisse'), findsNothing,
        reason: '3 raccourcis au plus : 1 déclaré (Avoirs) + voisins');
  });
}
