import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/core/service_parametres.dart' show serviceParametres;
import 'package:sigh_poste/kit/kit.dart';

import 'aide_polices.dart';
import 'm14_aide.dart';

/// M12 `m12-aib` — LE TAUX DE L'AIB SE SAISIT (décision du 01/12/2026) : plus de barème par situation de l'acheteur, plus de taux semé, plus de validation. L'écran donne les
/// deux TAUX GÉNÉRAUX (salaires, prestations de service), paramètres datés réglés ici, et les registres de l'AIB retenu et subi. Un patient ne paie jamais d'AIB.
Magasin magasinAib() => Magasin.depuisDossier(Magasin.collectionsDuJeu);

void main() {
  setUpAll(chargerPolices);
  tearDown(ToastsSigh.viderPourTests);
  final auj = DateTime(2026, 10, 30);

  casM14('l’écran dit les taux en vigueur (0 % tant qu’ils ne sont pas réglés), que les patients ne paient jamais d’AIB, et n’offre plus aucun barème', (t) async {
    final m = magasinAib();
    await ouvrirM14(t, m, 'm12-aib', role: 'comptable');
    expect(find.textContaining('salaires 0 %, prestations de service 0 %'), findsOneWidget);
    expect(find.textContaining('ne paient jamais d’AIB'), findsOneWidget);
    expect(find.text('Taux de l’AIB sur les salaires (%)'), findsOneWidget);
    expect(find.text('Taux de l’AIB sur les prestations de service externes (%)'), findsOneWidget);
    expect(find.text('Situations de l’acheteur'), findsNothing, reason: 'plus de barème par situation');
    expect(find.text('Taux à une date'), findsNothing);
    expect(find.byKey(const Key('aib:imputation')), findsOneWidget, reason: 'les registres restent');
  });

  casM14('un taux général réglé (2,5 %, décimal) se lit à l’écran à partir de sa date d’effet', (t) async {
    final m = magasinAib();
    final s = serviceParametres(m, auteur: () => 'COMPTABLE Test', horloge: () => auj);
    s.semerDefauts();
    final r = s.regler(aibCleTauxSalaires, 2.5, parametreDateIso(DateTime(2026, 10, 1)));
    expect(r.ok, isTrue, reason: '${r.refus?.motif}');
    await ouvrirM14(t, m, 'm12-aib', role: 'comptable');
    expect(find.textContaining('salaires 2,5 %'), findsOneWidget);
  });

  casM14('la Direction lit ; un rôle clinique n’accède pas à l’écran', (t) async {
    final m = magasinAib();
    await ouvrirM14(t, m, 'm12-aib', role: 'direction');
    expect(find.byKey(const Key('aib:m12:en-vigueur')), findsOneWidget);
    await ouvrirM14(t, m, 'm12-aib', role: 'caissier');
    expect(find.byKey(const Key('aib:m12:en-vigueur')), findsNothing);
  });
}
