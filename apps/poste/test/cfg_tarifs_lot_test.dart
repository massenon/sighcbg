import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/donnees/tarifs_poste.dart';
import 'package:sigh_poste/kit/kit.dart';

import 'aide_polices.dart';
import 'aide_prix.dart';
import 'm14_aide.dart';

/// « Tarifs et prix » sur le jeu livré SANS PRIX (Direction, 21/11/2026) et « Valider les prix provisoires » (validation en lot, dérogation à « un geste = un élément »).
Magasin jeuLivre() => Magasin.depuisDossier(Magasin.collectionsDuJeu, 'assets/donnees/jeu');

const jour = '2026-11-20';

bool provisoire(Magasin m, String code) {
  final h = TarifsPoste.lire(m);
  return h.instantane(h.parCode[code]!, jour)!.provisoire;
}

void main() {
  setUpAll(chargerPolices);
  tearDown(ToastsSigh.viderPourTests);

  test('le jeu livré démarre sans aucun prix : aucune version, aucune prestation avec un prix en vigueur', () {
    final m = jeuLivre();
    final h = TarifsPoste.lire(m);
    expect(h.tarifs, isNotEmpty);
    // 03/12/2026 : le jeu ne porte plus que les 206 prix de DÉPART validés par la Direction (journées, analyses, imagerie, consultations, actes, gynéco, AMI, certificats), datés du 03/12/2026 : à la date du test (20/11/2026) aucun n'est en vigueur.
    expect(h.versions.length, 206);
    expect(h.versions.every((v) => v['dateEffet'] == '2026-12-03' && v['statut'] == 'valide'), isTrue);
    expect([for (final p in h.tarifs) if (h.instantane(p, jour) != null) p['code']], isEmpty);
    // La lecture d'un acte rend « sans prix » (null), jamais zéro.
    final actes = TarifsPoste.actes(m, aujourdhui: DateTime.utc(2026, 11, 20));
    expect(actes, isNotEmpty);
    expect(actes.every((a) => a['prix'] == null), isTrue);
  });

  casM14('l\'écran des tarifs dit « à valider » (jamais zéro) et propose « Tarifer » ; aucun prix provisoire : pas de commande de lot', (t) async {
    final m = jeuLivre();
    await ouvrirM14(t, m, 'cfg-tarifs', role: 'admin');
    expect(find.byKey(const Key('cft:valider-lot')), findsNothing, reason: 'rien de provisoire : la commande de lot est absente');
    await t.enterText(find.byKey(const Key('kit:tableau-recherche')).first, 'MG01');
    await t.pump(const Duration(milliseconds: 500));
    expect(find.text('à valider'), findsWidgets);
    expect(find.textContaining('0 FCFA'), findsNothing, reason: 'jamais un zéro');
    expect(find.byKey(const Key('cft:tarifer:MG01')), findsOneWidget);
  });

  casM14('lot : tout cocher, motif et secteur exigés, une version et une ligne de journal par prix, récapitulatif', (t) async {
    final m = jeuLivre();
    semerPrix(m, {'ABCG': 4000, 'MG01': 5000, 'MG02': 7000});
    // Un secteur manque sur ABCG (aucun secteur au référentiel), les autres en ont un.
    final h0 = TarifsPoste.lire(m);
    expect('${h0.parCode['ABCG']!['secteur'] ?? ''}', isEmpty);
    expect(h0.parCode['MG01']!['secteur'], isNotNull);
    await ouvrirM14(t, m, 'cfg-tarifs', role: 'admin');
    await toucherM14(t, find.byKey(const Key('cft:valider-lot')));
    expect(find.byKey(const Key('cft:lot')), findsOneWidget);
    expect(find.text('ABCG'), findsWidgets);
    // Rien de coché : refus.
    await toucherM14(t, find.byKey(const Key('cft:lot:valider')));
    expect(find.text('Aucun prix n’est coché.'), findsOneWidget);
    await toucherM14(t, find.byKey(const Key('cft:lot:tout-cocher')));
    // Sans motif : refus, rien n'est validé.
    await toucherM14(t, find.byKey(const Key('cft:lot:valider')));
    expect(find.text('Renseignez le motif.'), findsOneWidget);
    expect(provisoire(m, 'MG01'), isTrue);
    // Motif saisi, secteur manquant pour ABCG : refus avant toute écriture.
    await saisir(t, 'motif', 'Grille reçue de la Direction');
    await toucherM14(t, find.byKey(const Key('cft:lot:valider')));
    expect(find.textContaining('Le secteur manque'), findsOneWidget);
    expect(provisoire(m, 'MG01'), isTrue, reason: 'aucune ligne n\'est écrite tant que le secteur manque');
    final versionsAvant = TarifsPoste.lire(m).versions.length;
    final journalAvant = m.collection('audit').toutes.length;
    await choisirM14(t, 'secteur', 'Médecine générale');
    await toucherM14(t, find.byKey(const Key('cft:lot:valider')));
    final h = TarifsPoste.lire(m);
    for (final code in ['ABCG', 'MG01', 'MG02']) {
      expect(provisoire(m, code), isFalse, reason: '$code : le Oui lève le marquage provisoire');
    }
    expect(h.parCode['ABCG']!['secteur'], 'Médecine générale');
    // Une version PAR prix (rien d'écrasé) : la version 1 provisoire reste lisible, une version 2 validée la remplace.
    expect(h.versions.length, versionsAvant + 3);
    expect(h.versionsDe('MG01').length, 2);
    expect(h.versionsDe('MG01').where((v) => v['motif'] == 'Grille reçue de la Direction').length, 1);
    // Une ligne de journal PAR prix, plus une pour le lot.
    final journal = m.collection('audit').toutes.skip(journalAvant).toList();
    expect(journal.where((j) => '${j['entite'] ?? j['cible'] ?? ''}'.isNotEmpty).length, greaterThanOrEqualTo(4));
    expect(find.byKey(const Key('cft:lot:recap')), findsOneWidget);
    expect(find.textContaining('3 prix validé(s), 0 refusé(s)'), findsOneWidget);
  });

  casM14('lot : un refus nommé par ligne, les autres sont validés (prix sans secteur ni choix, ligne refusée listée)', (t) async {
    final m = jeuLivre();
    semerPrix(m, {'MG01': 5000, 'MG02': 7000});
    await ouvrirM14(t, m, 'cfg-tarifs', role: 'admin');
    await toucherM14(t, find.byKey(const Key('cft:valider-lot')));
    await toucherM14(t, find.byKey(const Key('cft:lot:case:MG01')));
    await toucherM14(t, find.byKey(const Key('cft:lot:case:MG02')));
    // MG02 reçoit une proposition en attente PENDANT que la fenêtre est ouverte : le moteur le refuse, MG01 passe quand même.
    TarifsPoste.lire(m); // relu
    m.collection('versionsTarif').ajouterSansJournal({
      'id': 'MG02@ecran@2',
      'code': 'MG02',
      'version': 2,
      'prixNonAssure': 8000,
      'prixAssure': 8000,
      'etatAssure': 'montant',
      'origine': 'ecran',
      'statut': 'propose',
      'dateEffet': '2026-12-01',
      'proposePar': 'test',
    });
    await saisir(t, 'motif', 'Accord de la Direction');
    await toucherM14(t, find.byKey(const Key('cft:lot:valider')));
    expect(provisoire(m, 'MG01'), isFalse);
    expect(find.byKey(const Key('cft:lot:recap')), findsOneWidget);
    expect(find.textContaining('1 prix validé(s), 1 refusé(s)'), findsOneWidget);
    expect(find.text('MG02'), findsWidgets, reason: 'la ligne refusée est listée avec sa cause');
  });

  casM14('lot : « tout décocher » vide la sélection', (t) async {
    final m = jeuLivre();
    semerPrix(m, {'MG01': 5000, 'MG02': 7000});
    await ouvrirM14(t, m, 'cfg-tarifs', role: 'admin');
    await toucherM14(t, find.byKey(const Key('cft:valider-lot')));
    await toucherM14(t, find.byKey(const Key('cft:lot:tout-cocher')));
    expect(find.text('2 coché(s) sur 2'), findsOneWidget);
    await toucherM14(t, find.byKey(const Key('cft:lot:tout-decocher')));
    expect(find.text('0 coché(s) sur 2'), findsOneWidget);
  });

  casM14('droits : un profil qui ne décide pas les prix n\'a PAS la commande de lot (absente, pas grisée)', (t) async {
    final m = jeuLivre();
    semerPrix(m, {'MG01': 5000});
    await ouvrirM14(t, m, 'cfg-tarifs', role: 'comptable');
    expect(find.byKey(const Key('cft:valider-lot')), findsNothing);
    expect(find.textContaining('Valider les prix provisoires'), findsNothing);
  });
}
