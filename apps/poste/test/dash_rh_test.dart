import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_poste/kit/kit.dart';

import 'aide_polices.dart';
import 'dash_aide.dart';

/// `dash-rh` : comparé au relevé de l'écran réel, vecteurs CORRIGÉS (docs/modifications/vecteurs-rh-corriges-24-11.md). Relevé du 07/12/2026 : le rôle RH est actif
/// (écart voulu, ci-dessous) ; l'écran est ouvert sous l'administrateur.
void main() {
  setUpAll(chargerPolices);
  tearDown(ToastsSigh.viderPourTests);
  final v = obj(vecteurs()['dash-rh']);

  // ÉCART VOULU (relevé du 07/12/2026) : le rôle RH est ACTIF — « compte RH fermé » était faux. Le premier regard compte les demandes de congé en attente et trois
  // indicateurs s'ajoutent APRÈS les quatre de la maquette (congés en cours, contrats à échéance proche, badges actifs) ; les quatre de la maquette restent, à l'identique.
  testWidgets('relevé de la maquette : les quatre indicateurs d’origine, puis les ajouts ; le rôle RH actif (plus de « compte fermé »)', (t) async {
    await ouvrir(t, magasin(), 'dash-rh');
    final attendus = [for (final k in liste(bloc(v, 'kpis')!['kpis'])) (sp('${k['label']}'), sp('${k['valeur']}'))];
    expect(kpis(t).take(attendus.length).toList(), attendus, reason: 'les indicateurs de la maquette, à l’identique');
    expect([for (final k in kpis(t).skip(attendus.length)) k.$1], ['Congés en cours', 'Contrats à échéance proche', 'Badges actifs']);
    expect(find.text('Le compte RH a été fermé — les ressources humaines relèvent de la Direction.'), findsNothing);
    expect(find.textContaining('congé', findRichText: true), findsWidgets, reason: 'le premier regard parle des demandes de congé');
    expect(find.text('Effectif par fonction'), findsOneWidget);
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
