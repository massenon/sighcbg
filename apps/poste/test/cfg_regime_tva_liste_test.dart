import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/modules/cfg/cfb_fiscal.dart' show idRegimeTva, libelleRegimeTva;

import 'aide_polices.dart';
import 'm14_aide.dart';

/// « Paramètres fiscaux (IFU / RCCM) » : le régime de TVA est un champ de SÉLECTION (Direction, 21/11/2026) : « Exonéré » ou « Pas d'exonération — TVA incluse (taux %) », le taux étant celui du
/// référentiel fiscal en vigueur. Les deux bandeaux explicatifs des écrans « Activité des modules » et « Paramètres fiscaux » sont supprimés.
void main() {
  setUpAll(chargerPolices);

  test('les libellés viennent du référentiel : exonéré, ou assujetti avec le taux en vigueur ; un ancien texte libre est reconnu', () {
    final exo = regimesTvaSemence.firstWhere((r) => r.taux == 0);
    final normal = regimesTvaSemence.firstWhere((r) => r.taux != 0);
    expect(libelleRegimeTva(exo), 'Exonéré de TVA');
    expect(libelleRegimeTva(normal), 'Assujetti à la TVA');
    expect(idRegimeTva('exonere', regimesTvaSemence), exo.id);
    expect(idRegimeTva('  EXONÉRÉ DE TVA ', regimesTvaSemence), exo.id);
    expect(idRegimeTva(libelleRegimeTva(normal), regimesTvaSemence), normal.id);
    expect(idRegimeTva('', regimesTvaSemence), '', reason: 'rien d’enregistré : à choisir');
    expect(idRegimeTva('texte inconnu', regimesTvaSemence), '');
  });

  casM14('le champ « Régime de TVA » est une liste, sans le bandeau d\'identité légale', (t) async {
    final m = Magasin.depuisDossier(Magasin.collectionsDuJeu, 'assets/donnees/jeu');
    await ouvrirM14(t, m, 'cfg-fiscalite', role: 'admin');
    expect(find.byKey(const Key('kit:champ:regimeTva')), findsOneWidget);
    expect(find.text('Exonéré de TVA'), findsWidgets, reason: 'exonéré par défaut : la liste propose « Exonéré de TVA » tant qu’aucun régime n’est enregistré');
    expect(find.byKey(const Key('kit:champ:regimeImposition')), findsOneWidget, reason: 'le régime d’imposition est un second champ de sélection');
    expect(find.descendant(of: find.byKey(const Key('kit:champ:regimeImposition')), matching: find.byType(TextField)), findsNothing);
    expect(find.descendant(of: find.byKey(const Key('kit:champ:regimeTva')), matching: find.byType(TextField)), findsNothing, reason: 'une liste, pas une saisie libre');
    expect(find.textContaining('L’identité légale se vérifie et se valide'), findsNothing);
  });

  casM14('« Activité des modules » ne porte plus le bandeau « Fermer une activité… »', (t) async {
    final m = Magasin.depuisDossier(Magasin.collectionsDuJeu, 'assets/donnees/jeu');
    await ouvrirM14(t, m, 'cfg-modules', role: 'admin');
    expect(find.textContaining('Fermer une activité la retire'), findsNothing);
  });
}
