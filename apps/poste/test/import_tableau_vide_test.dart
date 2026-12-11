import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/core/config_poste.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/main.dart';

import 'aide_polices.dart';

/// UN TABLEAU VIDE PROPOSE L'IMPORTATION (Direction, 28/11/2026) : quand l'écran appartient à un module qui importe ses données, le tableau sans ligne offre « Importer »,
/// dont la fenêtre s'ouvre par-dessus l'écran courant (on ne le quitte pas) ; sans le droit d'importer, le bouton est ABSENT ; une liste d'archives n'en propose pas.
final donnees = DonneesNavigation.depuisDossier();

Future<void> ouvrir(WidgetTester t, Magasin m, String ecran, {required String role}) async {
  t.view.physicalSize = const Size(1600, 1400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  await t.pumpWidget(SighPoste(
      key: UniqueKey(),
      donnees: donnees,
      config: ConfigPoste(mode: ModePoste.fileul, role: role),
      ecranInitial: ecran,
      magasin: m,
      horloge: () => DateTime(2026, 11, 1)));
  for (var i = 0; i < 4; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  setUpAll(chargerPolices);

  Magasin vide() => Magasin({'patients': const [], collectionLots: const [], 'audit': const []});

  testWidgets('patients vides : le tableau propose « Importer », la fenêtre s’ouvre sans quitter l’écran', (t) async {
    await ouvrir(t, vide(), 'm1-patients', role: 'reception');
    expect(find.byKey(const Key('kit:vide')), findsWidgets);
    final bouton = find.byKey(const Key('vide-importer-patients'));
    expect(bouton, findsOneWidget);
    await t.tap(bouton);
    await t.pump(const Duration(milliseconds: 400));
    expect(find.text('Importation de données'), findsOneWidget);
    // L'écran courant reste dessous (le tableau vide est toujours là).
    expect(find.byKey(const Key('kit:vide')), findsWidgets);
  });

  testWidgets('sans le droit d’importer, le tableau vide ne propose rien', (t) async {
    await ouvrir(t, vide(), 'm1-patients', role: 'medecin');
    expect(find.byKey(const Key('kit:vide')), findsWidgets);
    expect(find.byKey(const Key('vide-importer-patients')), findsNothing);
    expect(find.byKey(const Key('importer-patients')), findsNothing);
  });

}
