import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/modules/m10/rhb_planning.dart' show honoraireReserve, honoraireReserveCourt;

import 'aide_polices.dart';

/// COMPTEURS DANS UN PANNEAU LATÉRAL (Direction, 08/12/2026) : les quatre compteurs du planning individuel tiennent dans un panneau étroit (grille 2 × 2), les libellés
/// se lisent EN ENTIER, et un texte de remplacement n'est jamais rendu à la taille d'un chiffre (correction du composant, pour tous les écrans).
void main() {
  setUpAll(chargerPolices);

  Future<void> monter(WidgetTester t, Widget w, {double largeur = 528}) async {
    await t.binding.setSurfaceSize(const Size(900, 900));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(MaterialApp(
        theme: ThemeData(fontFamily: 'Inter'),
        home: Scaffold(body: Align(alignment: Alignment.topLeft, child: SizedBox(width: largeur, child: w)))));
  }

  bool tronque(WidgetTester t, Element e) {
    final w = e.widget as Text;
    final style = DefaultTextStyle.of(e).style.merge(w.style);
    final tp = TextPainter(text: TextSpan(text: w.data, style: style), textDirection: TextDirection.ltr, maxLines: w.maxLines ?? 1)
      ..layout(maxWidth: (e.renderObject! as RenderBox).size.width);
    return tp.didExceedMaxLines;
  }

  testWidgets('panneau de 576 px : grille 2 × 2, libellés et mention lus en entier, tiret à la place du montant', (t) async {
    await monter(
        t,
        KpiGrilleSigh(colonnes: 2, kpis: const [
          KpiSigh(libelle: 'Vacations travaillées', valeur: '12'),
          KpiSigh(libelle: 'Gardes', valeur: '3'),
          KpiSigh(libelle: 'Repos et congés', valeur: '8'),
          KpiSigh(libelle: 'Honoraire (décembre 2026)', valeur: '—', indice: honoraireReserveCourt),
        ]));
    expect(t.takeException(), isNull);
    for (final e in find.byKey(const Key('kit:kpi-libelle')).evaluate()) {
      expect(tronque(t, e), isFalse, reason: 'libellé tronqué : ${(e.widget as Text).data}');
    }
    final indice = find.byKey(const Key('kit:kpi-indice')).evaluate().single;
    expect(tronque(t, indice), isFalse, reason: 'mention tronquée');
    expect((indice.widget as Text).style!.fontSize, 12);
    // Deux colonnes : les deux premières cartes sur la même ligne, la troisième dessous.
    final r = [for (final e in find.byKey(const Key('kit:kpi')).evaluate()) t.getRect(find.byWidget(e.widget))];
    expect(r[0].top, r[1].top);
    expect(r[2].top, greaterThan(r[0].bottom));
  });

  testWidgets('un texte de remplacement se lit en taille normale, un chiffre ou un tiret gardent la taille de la valeur', (t) async {
    await monter(
        t,
        KpiGrilleSigh(colonnes: 2, kpis: const [
          KpiSigh(libelle: 'Honoraire', valeur: honoraireReserve),
          KpiSigh(libelle: 'Total', valeur: '1 250 000 FCFA'),
          KpiSigh(libelle: 'Montant', valeur: '—'),
        ]));
    expect(t.takeException(), isNull);
    final v = [for (final e in find.byKey(const Key('kit:kpi-valeur')).evaluate()) e.widget as Text];
    expect(v[0].style!.fontSize, 14);
    expect(v[0].maxLines, 2);
    expect(v[1].style!.fontSize, 24);
    expect(v[2].style!.fontSize, 24);
    expect(kpiValeurTextuelle('non disponible'), isTrue);
    expect(kpiValeurTextuelle('Oui'), isFalse);
    expect(kpiValeurTextuelle('12 %'), isFalse);
  });
}
