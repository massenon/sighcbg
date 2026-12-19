import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_poste/kit/kit.dart';

/// QUATRE CARTES AU PLUS PAR ÉCRAN (Direction, 07/12/2026, sans exception) : les indicateurs au-delà des quatre cartes se lisent dans la ligne de synthèse (`SyntheseSigh`),
/// même libellé, même valeur. Ces aides lisent les deux, dans l'ordre de l'écran (les cartes, puis les lignes de synthèse) : un test qui relit les indicateurs de la maquette
/// les retrouve tous, sans exiger qu'ils soient des cartes.

/// (libellé, valeur) des cartes puis des lignes de synthèse affichées.
List<(String, String)> indicateursAffiches(WidgetTester t) => [
      for (final k in t.widgetList<KpiSigh>(find.byType(KpiSigh))) (k.libelle, k.valeur),
      for (final s in t.widgetList<SyntheseSigh>(find.byType(SyntheseSigh))) ...s.elements,
    ];

/// Les libellés des indicateurs affichés (cartes, puis synthèse).
List<String> libellesIndicateurs(WidgetTester t) => [for (final x in indicateursAffiches(t)) x.$1];

/// La valeur de l'indicateur [libelle] (carte ou synthèse) ; lève si aucun ne le porte.
String valeurIndicateur(WidgetTester t, String libelle) =>
    indicateursAffiches(t).firstWhere((x) => x.$1 == libelle, orElse: () => throw StateError('indicateur absent (ni carte ni synthèse) : $libelle')).$2;

/// L'indicateur [libelle] est-il une CARTE (et non une ligne de synthèse) ?
bool estUneCarte(WidgetTester t, String libelle) => find.byWidgetPredicate((w) => w is KpiSigh && w.libelle == libelle).evaluate().isNotEmpty;

/// Les seules lignes de synthèse (libellé, valeur), dans l'ordre de l'écran.
List<(String, String)> syntheseAffichee(WidgetTester t) => [for (final s in t.widgetList<SyntheseSigh>(find.byType(SyntheseSigh))) ...s.elements];

/// La carte [libelle], ou, si l'indicateur est passé dans la ligne de synthèse, une carte RECONSTITUÉE (même libellé, même valeur, sans indice) pour les tests qui lisent `.valeur`.
KpiSigh carteOuSynthese(WidgetTester t, String libelle) {
  final f = find.byWidgetPredicate((w) => w is KpiSigh && w.libelle == libelle);
  if (f.evaluate().isNotEmpty) return t.widget<KpiSigh>(f);
  return KpiSigh(libelle: libelle, valeur: valeurIndicateur(t, libelle), indice: indiceEnSynthese(t, libelle));
}

/// L'indice dit dans la ligne de synthèse pour [libelle] (null s'il n'y en a pas).
String? indiceEnSynthese(WidgetTester t, String libelle) {
  for (final s in t.widgetList<SyntheseSigh>(find.byType(SyntheseSigh))) {
    for (final (i, (l, _)) in s.elements.indexed) {
      if (l == libelle) return i < s.indices.length ? s.indices[i] : null;
    }
  }
  return null;
}
