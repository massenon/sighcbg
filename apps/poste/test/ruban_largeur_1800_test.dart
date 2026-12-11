import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/core/theme.dart';
import 'package:sigh_poste/shell/ruban.dart';

import 'aide_polices.dart';

/// MESURE (Direction, 08/12/2026, nuit) : la largeur de la barre des rubans de l'ADMINISTRATEUR à 1 800 px, sur le poste mère et sur un fileul, avec les vraies polices. Le test
/// ne règle rien (la Direction décidera) : il MESURE, imprime la largeur occupée et les rubans qui débordent, et vérifie seulement que la mesure est faite.
void main() {
  setUpAll(chargerPolices);
  final nav = DonneesNavigation.depuisDossier();

  // Nuit du 08 au 09/12/2026 (Direction) : sous [Ruban.largeurLibellesCompacts], la barre passe en « libellés compacts » ; à 1 600 px, les quatorze rubans de
  // l'administrateur de la mère TIENNENT (aucun débordement, aucun libellé coupé).
  for (final (largeur, mere) in [for (final l in [1800.0, 1600.0]) for (final m in [true, false]) (l, m)]) {
    testWidgets('largeur de la barre des rubans de l’administrateur à ${largeur.toStringAsFixed(0)} px (${mere ? 'poste mère' : 'fileul'})', (t) async {
      t.view.physicalSize = Size(largeur, 900);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final ruban = nav.manifeste.ruban(nav.matrice, 'admin', estMere: mere);
      await t.pumpWidget(MaterialApp(
          theme: ThemeSigh.clair(),
          home: Scaffold(
              body: Column(children: [
            Ruban(
                domaines: ruban,
                raccourcis: nav.manifeste.raccourcis(ruban),
                domaineOuvert: null,
                ecranCourant: null,
                panneauOuvert: false,
                surDomaine: (_) {},
                surEcran: (_) {},
                surBascule: () {}),
          ]))));
      await t.pump();
      final scroll = t.state<ScrollableState>(find.descendant(of: find.byKey(const Key('onglets-domaines')), matching: find.byType(Scrollable)).first);
      final visible = scroll.position.viewportDimension;
      final gauche = t.getTopLeft(find.byKey(const Key('onglets-domaines'))).dx;
      final debordent = <String>[];
      for (final d in ruban) {
        final f = find.byKey(Key('domaine-${d.nom}'));
        if (f.evaluate().isEmpty || t.getTopRight(f).dx > gauche + visible + 0.5) debordent.add(d.nom);
      }
      // La longueur EXACTE : on fait défiler jusqu'au bout (tous les onglets sont alors mis en page) ; le bord droit du dernier onglet ou raccourci, défilement compris.
      for (var i = 0; i < 3; i++) {
        scroll.position.jumpTo(scroll.position.maxScrollExtent);
        await t.pump();
      }
      final derniers = [
        ...find.byWidgetPredicate((w) => w.key is ValueKey<String> && ((w.key as ValueKey<String>).value.startsWith('domaine-') || (w.key as ValueKey<String>).value.startsWith('raccourci-'))).evaluate(),
      ];
      var bord = 0.0;
      for (final e in derniers) {
        final r = (e.renderObject as RenderBox);
        final x = r.localToGlobal(Offset(r.size.width, 0)).dx;
        if (x > bord) bord = x;
      }
      final total = bord - gauche + scroll.position.pixels;
      // ignore: avoid_print
      print('LARGEUR RUBANS admin ${mere ? 'mère' : 'fileul'} à ${largeur.toStringAsFixed(0)} px : ${ruban.length} rubans, ${total.toStringAsFixed(0)} px occupés pour ${visible.toStringAsFixed(0)} px visibles'
          '${debordent.isEmpty ? ', aucun débordement' : ', débordent : ${debordent.join(', ')}'} — ${[for (final d in ruban) d.nom].join(' · ')}');
      expect(total, greaterThan(0));
      if (largeur <= 1600 && mere) {
        expect(ruban.length, 14);
        expect(debordent, isEmpty, reason: 'à 1 600 px, libellés compacts : les quatorze rubans tiennent');
      }
      expect(ruban, isA<List<DomaineRuban>>());
    });
  }
}
