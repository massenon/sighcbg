import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_poste/kit/kit.dart';

/// GARDES DE PRÉSENTATION (Direction, 23/11/2026) : cartes d'accès et compteurs uniformes. Deux lignes au plus (titre, description), une ligne (sous-texte de compteur),
/// hauteurs égales par rangée, aucun débordement, même avec un texte très long.
void main() {
  final long = List.filled(60, 'mot très long de description').join(' ');
  final titreLong = List.filled(30, 'Titre interminable').join(' ');

  Future<void> monter(WidgetTester t, Widget w, {double largeur = 900}) async {
    await t.binding.setSurfaceSize(Size(largeur, 900));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(MaterialApp(home: Scaffold(body: Padding(padding: const EdgeInsets.all(16), child: SingleChildScrollView(child: w)))));
  }

  CarteAccesSigh carte(String titre, String desc, {String? pied}) =>
      CarteAccesSigh(titre: titre, description: desc, icone: LucideIcons.fileText, surClic: () {}, pied: pied);

  testWidgets('carte d\'accès : titre et description coupés à deux lignes, sans débordement', (t) async {
    await monter(t, RangeesEgalesSigh(colonnes: 2, enfants: [carte(titreLong, long, pied: long), carte('Court', 'Court')]));
    expect(t.takeException(), isNull);
    final titre = t.widget<Text>(find.byKey(const Key('kit:carte-acces-titre')).first);
    final desc = t.widget<Text>(find.byKey(const Key('kit:carte-acces-description')).first);
    expect(titre.maxLines, 2);
    expect(desc.maxLines, 2);
    expect(titre.overflow, TextOverflow.ellipsis);
    expect(desc.overflow, TextOverflow.ellipsis);
    // 12 pt x 1,625 = 19,5 par ligne : jamais plus de deux lignes rendues.
    expect(t.getSize(find.byKey(const Key('kit:carte-acces-description')).first).height, lessThanOrEqualTo(2 * 19.5 + 1.5));
    expect(t.getSize(find.byKey(const Key('kit:carte-acces-titre')).first).height, lessThanOrEqualTo(2 * 20 + 1.5));
  });

  testWidgets('cartes d\'accès : même hauteur sur la rangée, et chaque texte reste dans sa carte', (t) async {
    await monter(t, RangeesEgalesSigh(colonnes: 3, enfants: [carte(titreLong, long), carte('Court', 'Une ligne'), carte('Moyen', 'Deux lignes ' * 8)]));
    expect(t.takeException(), isNull);
    final cartes = find.byType(CarteAccesSigh);
    final hauteurs = [for (var i = 0; i < 3; i++) t.getSize(cartes.at(i)).height];
    expect(hauteurs.toSet(), hasLength(1), reason: 'hauteurs : $hauteurs');
    for (var i = 0; i < 3; i++) {
      final r = t.getRect(cartes.at(i));
      for (final cle in ['kit:carte-acces-titre', 'kit:carte-acces-description']) {
        final f = find.descendant(of: cartes.at(i), matching: find.byKey(Key(cle)));
        expect(r.contains(t.getRect(f).bottomRight - const Offset(1, 1)), isTrue, reason: '$cle sort de la carte $i');
      }
    }
  });

  testWidgets('compteurs : même hauteur sur la rangée, sous-texte sur une ligne coupée, sans débordement', (t) async {
    await monter(t, KpiGrilleSigh(colonnes: 3, kpis: [
      KpiSigh(libelle: 'Dans l\'agenda', valeur: '0', icone: LucideIcons.calendar, indice: long),
      const KpiSigh(libelle: 'À venir', valeur: '12'),
      KpiSigh(libelle: List.filled(20, 'Libellé interminable').join(' '), valeur: '1 234 567', icone: LucideIcons.users, indice: 'court'),
    ]));
    expect(t.takeException(), isNull);
    final kpis = find.byKey(const Key('kit:kpi'));
    final hauteurs = [for (var i = 0; i < 3; i++) t.getSize(kpis.at(i)).height];
    expect(hauteurs.toSet(), hasLength(1), reason: 'hauteurs : $hauteurs');
    final indice = t.widget<Text>(find.byKey(const Key('kit:kpi-indice')).first);
    expect(indice.maxLines, 1);
    expect(indice.overflow, TextOverflow.ellipsis);
    final r = t.getRect(kpis.first);
    expect(r.contains(t.getRect(find.byKey(const Key('kit:kpi-indice')).first).bottomRight - const Offset(1, 1)), isTrue);
    expect(t.getSize(find.byKey(const Key('kit:kpi-libelle')).last).height, lessThanOrEqualTo(16.5));
  });
}
