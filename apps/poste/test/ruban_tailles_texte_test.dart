import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/core/jetons_shell.dart';
import 'package:sigh_poste/core/theme.dart';
import 'package:sigh_poste/shell/ruban.dart';

import 'aide_polices.dart';

/// TAILLE DES TEXTES DU MÉGA-MENU (Direction, 09/12/2026) : la référence est la taille des TITRES DES RUBANS ; les textes du méga-menu (titres de rangée, pastilles
/// d'écran) l'adoptent, en taille normale comme en « libellés compacts ». Pour CHAQUE ruban de l'administrateur de la mère (dont la Maternité, le plus long), à grande
/// et à petite largeur : même taille partout, aucun débordement, aucun libellé coupé.
void main() {
  setUpAll(chargerPolices);
  final nav = DonneesNavigation.depuisDossier();
  final ruban = nav.manifeste.ruban(nav.matrice, 'admin', estMere: true);

  for (final largeur in [1920.0, 1366.0, 1024.0]) {
    testWidgets('à ${largeur.toStringAsFixed(0)} px, les textes du méga-menu ont la taille des titres des rubans, sans débordement ni coupure', (t) async {
      t.view.physicalSize = Size(largeur, 1000);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final attendue = JetonsShell.tailleTexteRuban(compact: largeur < Ruban.largeurLibellesCompacts);
      expect(ruban.any((d) => d.nom == 'Maternité'), isTrue);
      for (final d in ruban) {
        await t.pumpWidget(MaterialApp(
            theme: ThemeSigh.clair(),
            home: Scaffold(
                body: Column(children: [
              Ruban(
                  domaines: ruban,
                  raccourcis: nav.manifeste.raccourcis(ruban),
                  domaineOuvert: d.nom,
                  ecranCourant: null,
                  panneauOuvert: true,
                  surDomaine: (_) {},
                  surEcran: (_) {},
                  surBascule: () {}),
            ]))));
        await t.pump();
        expect(t.takeException(), isNull, reason: '${d.nom} à $largeur px');
        // Les titres des rubans (référence) : ceux que la barre a mis en page (à petite largeur, la barre défile et ne construit pas les onglets hors de vue).
        final titres = find.descendant(
            of: find.byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key as ValueKey<String>).value.startsWith('domaine-')), matching: find.byType(Text));
        expect(titres, findsWidgets);
        for (final e in titres.evaluate()) {
          expect((e.widget as Text).style?.fontSize, attendue, reason: 'titre de ruban « ${(e.widget as Text).data} » ($largeur px)');
        }
        // Tous les textes du méga-menu.
        final textes = find.descendant(of: find.byKey(const Key('panneau-ruban')), matching: find.byType(Text));
        expect(textes, findsWidgets, reason: d.nom);
        for (final e in textes.evaluate()) {
          final w = e.widget as Text;
          expect(w.style?.fontSize, attendue, reason: '« ${w.data} » (${d.nom}, $largeur px)');
          final p = e.findRenderObject()! as RenderParagraph;
          expect(p.didExceedMaxLines, isFalse, reason: '« ${w.data} » coupé (${d.nom}, $largeur px)');
          expect(p.size.width, lessThanOrEqualTo(largeur), reason: '« ${w.data} » déborde (${d.nom}, $largeur px)');
        }
      }
    });
  }
}
