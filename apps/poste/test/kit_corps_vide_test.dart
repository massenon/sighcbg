import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_poste/kit/kit.dart';

/// Direction, 01/12/2026 : l'état vide du corps occupe la hauteur restante, sans débordement, le bouton principal DANS la carte.
Widget _page(Size taille, {bool avecAction = true}) => MaterialApp(
    home: Scaffold(
        body: SizedBox(
            width: taille.width,
            height: taille.height,
            child: Padding(
                padding: const EdgeInsets.all(24),
                child: SingleChildScrollView(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  const CarteSigh(child: SizedBox(height: 80, child: Text('Carte de sélection'))),
                  const SizedBox(height: 16),
                  CorpsVideSigh('Aucun élément.',
                      icone: LucideIcons.inbox,
                      indice: 'Phrase d’aide courte.',
                      action: avecAction ? BoutonSigh(key: const Key('b'), libelle: 'Créer', onPressed: () {}) : null),
                ]))))));

void main() {
  for (final t in const [Size(1600, 1100), Size(1280, 720)]) {
    testWidgets('corps vide ${t.width.toInt()}x${t.height.toInt()} : remplit le reste, sans débordement', (tester) async {
      tester.view.physicalSize = t;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_page(t));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final carte = tester.getRect(find.byKey(const Key('kit:corps-vide')));
      // le bas de la carte atteint le bas de la zone (marge 24) : aucun espace nu
      expect(carte.bottom, closeTo(t.height - 24, 2));
      expect(find.descendant(of: find.byKey(const Key('kit:corps-vide')), matching: find.byKey(const Key('b'))), findsOneWidget);
      // bouton centré horizontalement dans la carte
      expect(tester.getCenter(find.byKey(const Key('b'))).dx, closeTo(carte.center.dx, 2));
      // pas de défilement supplémentaire
      final defil = tester.state<ScrollableState>(find.byType(Scrollable).first);
      expect(defil.position.maxScrollExtent, 0);
    });
  }

  testWidgets('sans action : pas de bouton', (tester) async {
    await tester.pumpWidget(_page(const Size(1280, 720), avecAction: false));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('b')), findsNothing);
    expect(find.text('Aucun élément.'), findsOneWidget);
  });
}
