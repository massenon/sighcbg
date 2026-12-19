// L'assistant s'ouvre en TIROIR par-dessus l'écran de travail en cours : l'écran dessous reste monté (saisie non perdue), la conversation se tient dans le tiroir, et un lien
// de réponse referme le tiroir avant d'ouvrir l'écran visé.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_poste/core/config_poste.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/main.dart';
import 'package:sigh_poste/modules/auth/ast_ecran.dart';
import 'package:sigh_poste/shell/contexte_ecran.dart';
import 'package:sigh_poste/shell/page_standard.dart';

import 'aide_polices.dart';

final donnees = DonneesNavigation.depuisDossier();

Future<void> pomper(WidgetTester t, [int n = 6]) async {
  for (var i = 0; i < n; i++) {
    await t.pump(const Duration(milliseconds: 120));
  }
}

void main() {
  setUpAll(chargerPolices);
  tearDown(ToastsSigh.viderPourTests);

  testWidgets('depuis un écran de travail, « Assistant » ouvre un tiroir : l\'écran dessous reste, aucun écran « Assistant » n\'est ouvert', (t) async {
    t.view.physicalSize = const Size(1600, 1000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    final m = Magasin.depuisDossier(Magasin.collectionsDuJeu);
    await t.pumpWidget(SighPoste(
        key: UniqueKey(),
        donnees: donnees,
        config: ConfigPoste(mode: ModePoste.fileul, role: 'admin'),
        ecranInitial: 'm10-personnel',
        magasin: m,
        horloge: () => DateTime(2026, 11, 26, 10)));
    await pomper(t);
    final avant = find.byType(PageStandard).evaluate().length;
    expect(find.byType(EcranAssistant), findsNothing);
    ContexteEcran.of(t.element(find.byType(PageStandard).first)).aller('sup-assistant');
    await pomper(t);
    expect(find.byKey(const Key('kit:tiroir-panneau')), findsOneWidget);
    expect(find.byType(EcranAssistant), findsOneWidget);
    expect(find.byKey(const Key('assistant:champ')), findsOneWidget);
    expect(find.byType(PageStandard).evaluate().length, avant, reason: 'l\'écran de travail reste en place');
    // Se ferme par la croix / le voile, l'écran de travail est toujours là.
    await t.tapAt(const Offset(20, 500));
    await pomper(t);
    expect(find.byType(EcranAssistant), findsNothing);
    await t.pumpWidget(const SizedBox());
  });
}
