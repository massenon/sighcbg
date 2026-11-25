import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/donnees/tarifs_poste.dart';
import 'package:sigh_poste/kit/kit.dart';

import 'aide_polices.dart';
import 'm14_aide.dart';

/// « Types de pièces certifiantes » (Direction, 21/11/2026) : plus de champ « Acte du catalogue » dans la modale ; le prix se pose depuis la ligne (« Tarifer » / « Modifier le prix ») par la modale de
/// « Tarifs et prix » ; la collision de sigles se CALCULE (modifier un sigle la lève), sans texte fixe.
Future<void> chercher(WidgetTester t, String texte) async {
  await t.enterText(find.byKey(const Key('kit:tableau-recherche')).first, texte);
  await t.pump(const Duration(milliseconds: 500));
}

/// Le jeu livré, plus des types de pièces de TEST : le jeu livré n'en porte plus aucun (Direction, 25/11/2026) ; ceux de la référence de test (`jeu_reference`, deux collisions CMA et CMD) sont posés.
Magasin jeuLivre() {
  final m = Magasin.depuisDossier(Magasin.collectionsDuJeu, 'assets/donnees/jeu');
  m.collection('typesPiece').remplacerContenu([
    for (final x in jsonDecode(File('test/fixtures/jeu_reference/typesPiece.json').readAsStringSync()) as List) (x as Map).cast<String, Object?>()
  ]);
  return m;
}

void main() {
  setUpAll(chargerPolices);
  tearDown(ToastsSigh.viderPourTests);

  casM14('la modale d\'un type n\'a plus le champ « Acte du catalogue » : sigle, intitulé, direction seulement', (t) async {
    final m = jeuLivre();
    await ouvrirM14(t, m, 'cfg-types-piece', role: 'admin');
    await toucherM14(t, find.widgetWithText(BoutonSigh, 'Nouveau type de pièce'));
    expect(find.byKey(const Key('kit:champ:tarifCode')), findsNothing);
    expect(find.text('Acte du catalogue'), findsNothing);
    for (final k in ['sigle', 'libelle', 'direction']) {
      expect(find.byKey(Key('kit:champ:$k')), findsOneWidget, reason: k);
    }
  });

  casM14('« Tarifer » un type sans prix crée sa prestation CERTIFICAT, la tarife et rattache le type', (t) async {
    final m = jeuLivre();
    await ouvrirM14(t, m, 'cfg-types-piece', role: 'admin');
    await chercher(t, 'prénuptial');
    expect(find.byTooltip('Tarifer'), findsOneWidget);
    await toucherM14(t, find.byTooltip('Tarifer'));
    // Direction, 25/11/2026 : la modale de prix d'un type s'intitule « Fixer le prix », jamais « Nouvelle prestation ».
    expect(find.text('Fixer le prix'), findsWidgets);
    expect(find.text('Nouvelle prestation'), findsNothing);
    await saisir(t, 'prixNonAssure', '7000');
    await saisir(t, 'motif', 'Tarif du certificat prénuptial');
    await choisirM14(t, 'secteur', 'Médecine générale');
    await toucherM14(t, find.widgetWithText(BoutonSigh, 'Valider'));
    final type = m.collection('typesPiece').actives.firstWhere((x) => x['sigle'] == 'CMP');
    expect('${type['tarifCode']}', startsWith('CERT-'), reason: 'le type est rattaché à sa prestation');
    final h = TarifsPoste.lire(m);
    expect(h.parCode['${type['tarifCode']}'], isNotNull);
    expect(h.parCode['${type['tarifCode']}']!['famille'], 'CERTIFICAT');
    expect(TarifsPoste.prix(m, '${type['tarifCode']}', '2026-11-21', false, aujourdhui: DateTime(2026, 11, 21)).montant, 7000);
  });

  casM14('la collision de sigles se calcule : modifier un sigle la retire, sans texte fixe', (t) async {
    final m = jeuLivre();
    await ouvrirM14(t, m, 'cfg-types-piece', role: 'admin');
    expect(find.text('collision'), findsNWidgets(4));
    expect(find.textContaining('Trancher appartient à la Direction'), findsNothing);
    // On renomme l'un des deux CMA : la collision de ce sigle disparaît d'elle-même.
    final cma = m.collection('typesPiece').actives.firstWhere((x) => x['id'] == 'TPC03');
    m.collection('typesPiece').mettreAJour(cma['id'], {'sigle': 'CMACC'});
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('collision'), findsNWidgets(2), reason: 'il ne reste que CMD en collision');
  });
}
