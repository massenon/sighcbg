import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_poste/kit/kit.dart';

import 'aide_polices.dart';
import 'dash_aide.dart';

/// `dash-rh` : comparé au relevé de l'écran réel. Le compte RH est archivé : l'écran est ouvert sous l'administrateur.
/// Le relevé de la maquette porte deux défauts corrigés ici (PRD RH, C7 et C8) : « Évaluations du mois » affichait l'EFFECTIF (44) et l'indice de l'effectif écrivait « 44 agents » en dur.
/// Le jeu de référence ne porte aucune évaluation du mois : 0 ; l'indice de l'effectif ne cite plus de nombre.
M corrigeDeLaMaquette(M releve) {
  final c = obj(jsonDecode(jsonEncode(releve)));
  for (final k in liste(bloc(c, 'kpis')!['kpis'])) {
    if (k['label'] == 'Effectif total') k['indice'] = 'Organigramme de la clinique';
    if (k['label'] == 'Évaluations du mois') {
      k['valeur'] = '0';
      k.remove('indice');
    }
  }
  return c;
}

void main() {
  setUpAll(chargerPolices);
  tearDown(ToastsSigh.viderPourTests);
  final v = corrigeDeLaMaquette(obj(vecteurs()['dash-rh']));

  testWidgets('relevé de la maquette : compte fermé dit, indicateurs, effectif par fonction', (t) async {
    await ouvrir(t, magasin(), 'dash-rh');
    comparer(t, v);
    expect(find.text('Le compte RH a été fermé — les ressources humaines relèvent de la DAF.'), findsOneWidget);
    expect(find.text('Y aller'), findsNothing, reason: 'un compte fermé n\'offre aucun lien');
    await finir(t);
  });

  testWidgets('l\'effectif se recompte : un agent de plus, un agent de plus au total et à la masse salariale', (t) async {
    final m = magasin();
    await ouvrir(t, m, 'dash-rh');
    final avant = {for (final k in kpis(t)) k.$1: k.$2};
    m.collection('personnel').inserer({'nom': 'TEST', 'prenom': 'Dash', 'fonction': 'infirmier', 'service': 'Direction', 'salaireBase': 100000, 'statut': 'actif'});
    await t.pump(const Duration(milliseconds: 300));
    final apres = {for (final k in kpis(t)) k.$1: k.$2};
    expect(int.parse(apres['Effectif total']!), int.parse(avant['Effectif total']!) + 1);
    expect(apres['Masse salariale (base)'], isNot(avant['Masse salariale (base)']));
    await finir(t);
  });
}
