import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/core/parametres_poste.dart' show ParametresPoste, StockageMemoire;
import 'package:sigh_poste/core/service_installation.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/donnees/service_droits.dart';
import 'package:sigh_poste/kit/kit.dart';

import 'aide_polices.dart';
import 'm14_aide.dart';

/// « On n'arrive pas à changer le statut » (Direction, 21/11/2026) : la validation de l'AIB, AU GESTE, par l'ADMINISTRATEUR SYSTÈME, sur le JEU LIVRÉ (pas le jeu sobre des autres tests).
/// LE TAUX SE SAISIT (décision du 01/12/2026) : plus d'onglet « Barème AIB », plus de « Arrêter ce taux » ni de « Confirmer » ; le jeu livré ne sème aucun taux à valider.
/// Pour chaque onglet de « Validations de l'AIB » : la commande est offerte, la validation s'écrit (version datée, auteur, rôle, journal), le statut change aussitôt. Les refus se nomment.
Magasin jeuLivre() => Magasin.depuisDossier(Magasin.collectionsDuJeu, 'assets/donnees/jeu');

Future<void> choisirDateAib(WidgetTester t, String champ, String jour) async {
  await toucherM14(t, find.descendant(of: find.byKey(Key('kit:champ:$champ')), matching: find.byType(InkWell)).first);
  await t.pump(const Duration(milliseconds: 400));
  await t.tap(find.byIcon(Icons.edit_outlined));
  await t.pump(const Duration(milliseconds: 300));
  await t.enterText(find.descendant(of: find.byType(Dialog), matching: find.byType(TextField)).first, jourFr(jour));
  await t.pump();
  await t.tap(find.text('OK'));
  await t.pump(const Duration(milliseconds: 400));
  await t.pump(const Duration(milliseconds: 600));
}

Future<void> decision(WidgetTester t, {String effet = '10/30/2026', String motif = 'Avis de l’expert-comptable reçu'}) async {
  await choisirDateAib(t, 'dateEffet', effet);
  await saisir(t, 'decideur', 'Direction');
  await choisirDateAib(t, 'dateDecision', '10/30/2026');
  await saisir(t, 'motif', motif);
}

Fiche? derniereVersion(Magasin m, String rubrique) {
  final l = cpaVersionsDe(m.collection(cpaCollection).actives, rubrique);
  return l.isEmpty ? null : l.last;
}

bool journalise(Magasin m, String action, String reference) => m.collection('audit').toutes.any((a) => a['action'] == action && a['reference'] == reference);

void main() {
  setUpAll(chargerPolices);
  tearDown(ToastsSigh.viderPourTests);

  group('l’administrateur système sur le jeu livré : chaque onglet offre sa commande', () {
    casM14('état des lieux : synthèse « à valider », commandes présentes sur les cinq onglets, droits dits à l’écran', (t) async {
      final m = jeuLivre();
      await ouvrirM14(t, m, 'cfg-validations-aib', role: 'admin');
      expect(find.byKey(const Key('aib:ecriture:reserve')), findsNothing, reason: 'aucun message d’absence : le droit est détenu');
      expect(find.text('À valider (graine)'), findsNWidgets(2), reason: 'comptes et base : versions « graine, à valider »');
      expect(find.textContaining('Salaires 0 % · prestations 0 %'), findsOneWidget, reason: 'aucun taux semé, pas même le 5 % (01/12/2026)');
      expect(find.textContaining('Vous pouvez valider les comptes et la base'), findsOneWidget);
      expect(find.byKey(const Key('aib:vers-taux')), findsOneWidget, reason: 'le taux se saisit à l’écran « Acompte sur impôt (AIB) »');
      expect(find.text('Barème AIB'), findsNothing, reason: 'plus d’onglet de validation du barème');
      expect(find.byKey(const Key('aib:valider:bareme')), findsNothing);
      expect(m.collection('baremeAib').actives, isEmpty, reason: 'le jeu livré ne sème plus aucun taux');
      await toucherM14(t, find.text('Base des factures fournisseurs'));
      expect(find.byKey(const Key('aib:aller:base')), findsOneWidget);
      expect(find.byKey(const Key('aib:valider:base')), findsOneWidget);
      expect(find.text('Branchement IFU'), findsNothing, reason: 'onglet retiré (01/12/2026)');
      await toucherM14(t, find.text('Comptes de l’AIB'));
      expect(find.byKey(const Key('aib:aller:comptes')), findsOneWidget);
      expect(find.byKey(const Key('aib:valider:comptes')), findsOneWidget);
      expect(find.byKey(const Key('aib:comptes-a-confirmer')), findsOneWidget);
      await toucherM14(t, find.text('Échéance de l’AIB'));
      expect(find.textContaining('Modifier l’échéance'), findsWidgets, reason: 'la modification de l’échéance est offerte (le geste complet est testé dans echeances_installation_test)');
      expect(m.collection(cpaCollection).actives.length, 3, reason: 'rien n’a été écrit par la seule ouverture');
    });

    casM14('« Acompte sur impôt (AIB) » : l’administrateur règle les taux généraux ; plus aucun barème ni « Confirmer »', (t) async {
      final m = jeuLivre();
      await ouvrirM14(t, m, 'm12-aib', role: 'admin');
      expect(find.byKey(const Key('aib:m12:en-vigueur')), findsOneWidget);
      expect(find.text('Taux de l’AIB sur les salaires (%)'), findsOneWidget);
      expect(find.byKey(const Key('fco:aib:confirmer')), findsNothing);
    });
  });

  group('1. Comptes de l’AIB : « graine, à valider » vers « validée »', () {
    casM14('l’administrateur valide : version 2 datée, auteur et rôle tracés, graine conservée, journal RG-12, le statut change aussitôt', (t) async {
      final m = jeuLivre();
      await ouvrirM14(t, m, 'cfg-validations-aib', role: 'admin');
      await toucherM14(t, find.text('Comptes de l’AIB'));
      expect(find.text('Graine, à valider'), findsOneWidget);
      expect(find.text('À valider'), findsOneWidget, reason: 'tableau des versions : confirmation en attente');
      await decision(t);
      await toucherM14(t, find.byKey(const Key('aib:valider:comptes')));
      final v = derniereVersion(m, cpaRubriqueComptes)!;
      expect([v['id'], v['version'], v['decideur'], v['dateDecision'], v['dateEffet'], v['motif']],
          ['PAA-COMPTES-2', 2, 'Direction', '2026-10-30', '2026-10-30', 'Avis de l’expert-comptable reçu']);
      expect([v['compteAibSubi'], v['compteAibRetenu'], v['compteImputation'], v['compteFournisseur']], ['4492', '447000', '891', '401000'],
          reason: 'les comptes proposés sont validés tels quels (AIB retenu : 447000, compte validé par le comptable le 07/12/2026, ancienne graine 4478)');
      expect(v['saisiPar'], isNotEmpty, reason: 'l’auteur est tracé');
      expect(m.collection(cpaCollection).parId('PAA-COMPTES-1')!['graine'], isTrue, reason: 'la graine n’est jamais écrasée');
      expect(journalise(m, 'Validation des comptes de l’AIB', 'PAA-COMPTES-2'), isTrue, reason: 'RG-12');
      expect(find.text('Comptes de l’AIB validés.'), findsOneWidget);
      // le statut change aussitôt : badge de la synthèse, note « à confirmer » levée, tableau, bouton d'accès retiré
      expect(find.byKey(const Key('aib:comptes-a-confirmer')), findsNothing);
      expect(find.byKey(const Key('aib:aller:comptes')), findsNothing);
      // ADAPTÉ (décision du 09/12, K4) : « Validé par <nom> (<rôle>) le JJ/MM/AAAA », suivi de la décision portée.
      expect(find.textContaining(RegExp(r'^Validés — Validé par .+ \(.+\) le \d\d/\d\d/\d{4}\. Décision : Direction du 30/10/2026\.$')), findsOneWidget);
      expect(v['saisiRole'], 'admin', reason: 'K4 : le rôle de qui valide est gardé');
      expect(find.text('En vigueur'), findsOneWidget);
      expect(find.text('Validée'), findsOneWidget);
      expect(find.text('À valider (graine)'), findsOneWidget, reason: 'la base reste à valider');
    });

    casM14('refus nommé : sans motif, rien n’est écrit', (t) async {
      final m = jeuLivre();
      await ouvrirM14(t, m, 'cfg-validations-aib', role: 'admin');
      await toucherM14(t, find.text('Comptes de l’AIB'));
      await choisirDateAib(t, 'dateEffet', '10/30/2026');
      await saisir(t, 'decideur', 'Direction');
      await choisirDateAib(t, 'dateDecision', '10/30/2026');
      await toucherM14(t, find.byKey(const Key('aib:valider:comptes')));
      expect(m.collection(cpaCollection).actives.length, 3, reason: 'le motif est obligatoire : le formulaire refuse');
      expect(derniereVersion(m, cpaRubriqueComptes)!['version'], 1);
    });
  });

  group('2. Base des factures fournisseurs', () {
    casM14('l’administrateur valide « hors taxes » à la date du jour : v2, statut « Validée » aussitôt', (t) async {
      final m = jeuLivre();
      await ouvrirM14(t, m, 'cfg-validations-aib', role: 'admin');
      await toucherM14(t, find.text('Base des factures fournisseurs'));
      await decision(t, motif: 'Choix de la Direction : hors taxes');
      await toucherM14(t, find.byKey(const Key('aib:valider:base')));
      final v = derniereVersion(m, cpaRubriqueBase)!;
      expect([v['id'], v['version'], v['base'], v['decideur'], v['dateEffet']], ['PAA-BASE-2', 2, 'ht', 'Direction', '2026-10-30']);
      expect(journalise(m, 'Validation de la base de l’AIB des factures fournisseurs', 'PAA-BASE-2'), isTrue);
      expect(find.text('Base de l’AIB validée.'), findsOneWidget);
      expect(find.byKey(const Key('aib:aller:base')), findsNothing, reason: 'plus de version à valider');
      // ADAPTÉ (décision du 09/12, K4) : « Validé par <nom> (<rôle>) le JJ/MM/AAAA », suivi de la décision portée.
      expect(find.textContaining(RegExp(r'^Validée — Validé par .+ \(.+\) le \d\d/\d\d/\d{4}\. Décision : Direction du 30/10/2026\.$')), findsOneWidget);
      expect(m.collection(cpaCollection).parId('PAA-BASE-1'), isNotNull, reason: 'rien n’est écrasé');
    });
  });

  group('refus : le droit absent se dit à l’écran', () {
    casM14('la Direction (écran en écriture) : base et comptes offerts ; aucune validation de taux', (t) async {
      final m = jeuLivre();
      await ouvrirM14(t, m, 'cfg-validations-aib', role: 'direction');
      expect(find.byKey(const Key('aib:valider:bareme')), findsNothing);
      await toucherM14(t, find.text('Comptes de l’AIB'));
      expect(find.byKey(const Key('aib:valider:comptes')), findsOneWidget);
    });

    casM14('lecture seule (aide-comptable) : chaque onglet dit pourquoi la validation est absente', (t) async {
      final m = jeuLivre();
      await ouvrirM14(t, m, 'cfg-validations-aib', role: 'aide_comptable');
      expect(find.byKey(const Key('aib:ecriture:reserve')), findsOneWidget);
      expect(find.textContaining('ÉDITER l’écran « Validations de l’AIB »'), findsWidgets);
      for (final onglet in [('Base des factures fournisseurs', 'base'), ('Comptes de l’AIB', 'comptes')]) {
        await toucherM14(t, find.text(onglet.$1));
        expect(find.byKey(Key('aib:ecriture:reserve:${onglet.$2}')), findsOneWidget, reason: onglet.$1);
        expect(find.byKey(Key('aib:valider:${onglet.$2}')), findsNothing, reason: onglet.$1);
        expect(find.byKey(Key('aib:aller:${onglet.$2}')), findsNothing, reason: onglet.$1);
      }
    });

    casM14('poste fileul rattaché : tout est en lecture, le message renvoie au poste principal, la configuration n’est pas écrite', (t) async {
      final m = jeuLivre();
      await t.runAsync(() => ServiceInstallation.de(m).attacher(StockageMemoire(), const ParametresPoste(uuidPoste: 'u', rejoint: true)));
      await ouvrirM14(t, m, 'cfg-validations-aib', role: 'admin');
      expect(find.textContaining('Réglé sur la mère'), findsWidgets);
      await toucherM14(t, find.text('Comptes de l’AIB'));
      expect(find.byKey(const Key('aib:valider:comptes')), findsNothing);
      expect(find.byKey(const Key('aib:ecriture:reserve:comptes')), findsOneWidget);
      expect(m.collection(cpaCollection).actives.length, 3);
    });

    casM14('« Acompte sur impôt (AIB) » en lecture (Direction, droit de voir seulement) : les taux se lisent, rien ne se règle', (t) async {
      final m = jeuLivre();
      await ouvrirM14(t, m, 'm12-aib', role: 'direction');
      expect(find.byKey(const Key('aib:m12:en-vigueur')), findsOneWidget);
      expect(find.byKey(const Key('fco:aib:confirmer')), findsNothing);
    });
  });
}

/// Le sélecteur est en français depuis le 05/12/2026 (`fr_FR`) : il attend jj/mm/aaaa ; les cas restent écrits mm/jj/aaaa.
String jourFr(String mmjj) {
  final p = mmjj.split('/');
  return p.length == 3 ? '${p[1]}/${p[0]}/${p[2]}' : mmjj;
}
