import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_poste/kit/kit.dart';

import 'aide_polices.dart';

/// LE BOUTON DU KIT SOUS LA CONTRAINTE (demande du 10/12/2026) : à 1440 px, la colonne « Actions » d'un tableau large (sessions de caisse) resserrait
/// « Valider la clôture » sous sa largeur naturelle et le `Row` du bouton débordait. Le libellé passe désormais à la ligne (deux lignes au plus), puis
/// s'abrège ; sans contrainte, rien ne change (une ligne, hauteur de la maquette).
void _rien() {}

Future<void> _monter(WidgetTester t, Widget w) async {
  t.view.physicalSize = const Size(800, 600);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(theme: ThemeData(fontFamily: 'Inter'), home: Scaffold(body: Align(alignment: Alignment.topLeft, child: w))));
  await t.pump();
}

void main() {
  setUpAll(chargerPolices);

  testWidgets('largeur resserrée : le libellé passe à la ligne au lieu de déborder, le libellé lu reste entier', (t) async {
    await _monter(
        t,
        const SizedBox(
            width: 104,
            child: BoutonSigh(libelle: 'Valider la clôture', icone: LucideIcons.circleCheck, taille: TailleBouton.sm, onPressed: _rien)));
    expect(t.takeException(), isNull, reason: 'aucun débordement du Row du bouton');
    final b = t.getSize(find.byType(BoutonSigh));
    expect(b.width, lessThanOrEqualTo(104));
    expect(b.height, greaterThan(28), reason: 'deux lignes');
    expect(find.bySemanticsLabel('Valider la clôture'), findsOneWidget);
  });

  testWidgets('largeur très faible : le libellé s’abrège (deux lignes au plus), toujours sans débordement', (t) async {
    await _monter(
        t,
        const SizedBox(
            width: 70,
            child: BoutonSigh(libelle: 'Approvisionner la caisse depuis le coffre', icone: LucideIcons.landmark, taille: TailleBouton.sm, onPressed: _rien)));
    expect(t.takeException(), isNull);
    expect(t.getSize(find.byType(BoutonSigh)).height, lessThanOrEqualTo(28 + 16 + 1), reason: 'deux lignes au plus');
  });

  testWidgets('sans contrainte (défilement horizontal, Wrap) : une ligne, hauteurs de la maquette (28 / 36)', (t) async {
    await _monter(
        t,
        const SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: [
              BoutonSigh(libelle: 'Valider la clôture', icone: LucideIcons.circleCheck, taille: TailleBouton.sm, onPressed: _rien),
              BoutonSigh(libelle: 'Enregistrer', onPressed: _rien),
            ])));
    expect(t.takeException(), isNull);
    expect(t.getSize(find.byType(BoutonSigh).at(0)).height, 28);
    expect(t.getSize(find.byType(BoutonSigh).at(1)).height, 36);
  });
}
