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
/// Pour chaque onglet de « Validations de l'AIB » : la commande est offerte, la validation s'écrit (version datée, auteur, rôle, journal), le statut change aussitôt. Les refus se nomment.
Magasin jeuLivre() => Magasin.depuisDossier(Magasin.collectionsDuJeu, 'assets/donnees/jeu');

Future<void> choisirDateAib(WidgetTester t, String champ, String jour) async {
  await toucherM14(t, find.descendant(of: find.byKey(Key('kit:champ:$champ')), matching: find.byType(InkWell)).first);
  await t.pump(const Duration(milliseconds: 400));
  await t.tap(find.byIcon(Icons.edit_outlined));
  await t.pump(const Duration(milliseconds: 300));
  await t.enterText(find.descendant(of: find.byType(Dialog), matching: find.byType(TextField)).first, jour);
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
      expect(find.text('À valider (graine)'), findsNWidgets(3), reason: 'comptes, base, branchement : versions « graine, à valider »');
      expect(find.textContaining('1 arrêtée sur 5'), findsOneWidget, reason: 'le 5 % est arrêté, 1 % et 3 % ne le sont pas');
      expect(find.textContaining('Vous pouvez valider les comptes, la base et le branchement de l’IFU'), findsOneWidget);
      expect(find.textContaining('Vous pouvez arrêter une version du barème'), findsOneWidget);
      // barème : un bouton par version non arrêtée, plus le formulaire
      expect(find.byKey(const Key('aib:valider:bareme')), findsOneWidget);
      for (final id in ['BAI02', 'BAI03', 'BAI04', 'BAI05']) {
        expect(find.byKey(Key('aib:arreter:$id')), findsOneWidget, reason: id);
      }
      expect(find.byKey(const Key('aib:arreter:BAI01')), findsNothing, reason: 'une version déjà arrêtée n’offre pas « Arrêter »');
      await toucherM14(t, find.text('Base des factures fournisseurs'));
      expect(find.byKey(const Key('aib:aller:base')), findsOneWidget);
      expect(find.byKey(const Key('aib:valider:base')), findsOneWidget);
      await toucherM14(t, find.text('Branchement IFU'));
      expect(find.byKey(const Key('aib:aller:ifu')), findsOneWidget);
      expect(find.byKey(const Key('aib:valider:ifu')), findsOneWidget);
      expect(find.textContaining('aucun taux arrêté : repli à 0 %'), findsWidgets, reason: 'tant que 1 % et 3 % ne sont pas arrêtés');
      await toucherM14(t, find.text('Comptes de l’AIB'));
      expect(find.byKey(const Key('aib:aller:comptes')), findsOneWidget);
      expect(find.byKey(const Key('aib:valider:comptes')), findsOneWidget);
      expect(find.byKey(const Key('aib:comptes-a-confirmer')), findsOneWidget);
      await toucherM14(t, find.text('Échéance de l’AIB'));
      expect(find.textContaining('Modifier l’échéance'), findsWidgets, reason: 'la modification de l’échéance est offerte (le geste complet est testé dans echeances_installation_test)');
      expect(m.collection(cpaCollection).actives.length, 3, reason: 'rien n’a été écrit par la seule ouverture');
    });

    casM14('« Acompte sur impôt (AIB) » : l’administrateur voit le pointeur de validation, la ligne s’ouvre sur « Confirmer »', (t) async {
      final m = jeuLivre();
      await ouvrirM14(t, m, 'm12-aib', role: 'admin');
      expect(find.byKey(const Key('aib:m12:reserve')), findsNothing, reason: 'le droit est détenu : aucun message d’absence');
      expect(find.textContaining('Pour arrêter un taux : ouvrir sa ligne puis « Confirmer »'), findsOneWidget);
      await toucherM14(t, find.text('3 %').first);
      await t.pump(const Duration(milliseconds: 600));
      expect(find.byKey(const Key('fco:aib:confirmer')), findsOneWidget);
      expect(find.byKey(const Key('fco:aib:sans-droit')), findsNothing);
    });
  });

  group('1. Comptes de l’AIB : « graine, à valider » vers « validée »', () {
    casM14('l’administrateur valide : version 2 datée, auteur et rôle tracés, graine conservée, journal RG-12, le statut change aussitôt', (t) async {
      final m = jeuLivre();
      await ouvrirM14(t, m, 'cfg-validations-aib', role: 'admin');
      await toucherM14(t, find.text('Comptes de l’AIB'));
      expect(find.text('Graine, à valider'), findsOneWidget);
      expect(find.text('À confirmer par l’expert-comptable'), findsOneWidget, reason: 'tableau des versions : confirmation en attente');
      await decision(t);
      await toucherM14(t, find.byKey(const Key('aib:valider:comptes')));
      final v = derniereVersion(m, cpaRubriqueComptes)!;
      expect([v['id'], v['version'], v['decideur'], v['dateDecision'], v['dateEffet'], v['motif']],
          ['PAA-COMPTES-2', 2, 'Direction', '2026-10-30', '2026-10-30', 'Avis de l’expert-comptable reçu']);
      expect([v['compteAibSubi'], v['compteAibRetenu'], v['compteImputation'], v['compteFournisseur']], ['4492', '4478', '891', '401000'], reason: 'les comptes proposés sont validés tels quels');
      expect(v['saisiPar'], isNotEmpty, reason: 'l’auteur est tracé');
      expect(m.collection(cpaCollection).parId('PAA-COMPTES-1')!['graine'], isTrue, reason: 'la graine n’est jamais écrasée');
      expect(journalise(m, 'Validation des comptes de l’AIB', 'PAA-COMPTES-2'), isTrue, reason: 'RG-12');
      expect(find.text('Comptes de l’AIB validés.'), findsOneWidget);
      // le statut change aussitôt : badge de la synthèse, note « à confirmer » levée, tableau, bouton d'accès retiré
      expect(find.byKey(const Key('aib:comptes-a-confirmer')), findsNothing);
      expect(find.byKey(const Key('aib:aller:comptes')), findsNothing);
      expect(find.text('Validés : Direction le 30/10/2026'), findsOneWidget);
      expect(find.text('En vigueur'), findsOneWidget);
      expect(find.text('Validée'), findsOneWidget);
      expect(find.text('À valider (graine)'), findsNWidgets(2), reason: 'base et branchement restent à valider');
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
      expect(find.text('Validée : Direction le 30/10/2026'), findsOneWidget);
      expect(m.collection(cpaCollection).parId('PAA-BASE-1'), isNotNull, reason: 'rien n’est écrasé');
    });
  });

  group('3. Branchement de l’IFU', () {
    casM14('l’administrateur valide le branchement (taux de repli fourni) : v2, statut « Validé » aussitôt', (t) async {
      final m = jeuLivre();
      await ouvrirM14(t, m, 'cfg-validations-aib', role: 'admin');
      await toucherM14(t, find.text('Branchement IFU'));
      await decision(t, motif: 'Branchement revu avec la Direction');
      await toucherM14(t, find.byKey(const Key('aib:valider:ifu')));
      final v = derniereVersion(m, cpaRubriqueBranchement)!;
      expect([v['id'], v['version'], v['longueurIfu'], v['tauxRepli'], v['decideur'], v['dateEffet']], ['PAA-IFU-2', 2, 13, 0, 'Direction', '2026-10-30']);
      expect(journalise(m, 'Validation du branchement IFU', 'PAA-IFU-2'), isTrue);
      expect(find.text('Branchement IFU validé.'), findsOneWidget);
      expect(find.byKey(const Key('aib:aller:ifu')), findsNothing);
      expect(find.text('Validé : Direction le 30/10/2026'), findsOneWidget);
      // le branchement LIT le taux au barème : valider le branchement n'arrête aucun taux
      expect(cpdEstArretee(m.collection('baremeAib').parId('BAI02')!), isFalse);
      expect(cpdEstArretee(m.collection('baremeAib').parId('BAI03')!), isFalse);
    });
  });

  group('4. Barème : arrêter une version, jamais d’office', () {
    casM14('« Arrêter ce taux » prépare le formulaire ; la validation arrête le 1 % seul (BAI02), le 3 % reste non arrêté, le tableau et la synthèse changent aussitôt', (t) async {
      final m = jeuLivre();
      await ouvrirM14(t, m, 'cfg-validations-aib', role: 'admin');
      await toucherM14(t, find.byKey(const Key('aib:arreter:BAI02')));
      await t.pump(const Duration(milliseconds: 400));
      await choisirDateAib(t, 'dateEffet', '12/01/2026');
      await saisir(t, 'decideur', 'Direction');
      await choisirDateAib(t, 'dateDecision', '10/30/2026');
      await saisir(t, 'motif', 'Texte de la DGI reçu : 1 % arrêté pour un acheteur avec IFU actif');
      await toucherM14(t, find.byKey(const Key('aib:valider:bareme')));
      final bai = m.collection('baremeAib').parId('BAI02')!;
      expect([bai['arrete'], bai['statutArret'], bai['dateEffet'], bai['decideurArret'], bai['dateArret'], bai['aValider']], [true, 'arrete', '2026-12-01', 'Direction', '2026-10-30', false]);
      for (final id in ['BAI03', 'BAI04', 'BAI05']) {
        expect(cpdEstArretee(m.collection('baremeAib').parId(id)!), isFalse, reason: '$id : l’application n’arrête jamais un taux d’elle-même');
      }
      expect(m.collection('baremeAib').parId('BAI01')!['taux'], 5, reason: 'le 5 % arrêté reste tel quel');
      final v = derniereVersion(m, cpaRubriqueBareme)!;
      expect([v['id'], v['choix'], v['versionBaremeId'], v['decideur']], ['PAA-BAR-1', 'arreter', 'BAI02', 'Direction']);
      expect(m.collection(cpaCollection).parId('PAA-BAR-1')!['saisiPar'], isNotEmpty);
      expect(journalise(m, 'Validation du barème AIB : version arrêtée', 'PAA-BAR-1'), isTrue);
      expect(find.text('Version du barème arrêtée.'), findsOneWidget);
      expect(find.byKey(const Key('aib:arreter:BAI02')), findsNothing, reason: 'plus de bouton sur une version arrêtée');
      expect(find.byKey(const Key('aib:arreter:BAI03')), findsOneWidget);
      expect(find.textContaining('2 arrêtées sur 5'), findsOneWidget);
    });

    casM14('refus nommé : sans motif, rien n’est arrêté', (t) async {
      final m = jeuLivre();
      await ouvrirM14(t, m, 'cfg-validations-aib', role: 'admin');
      await toucherM14(t, find.byKey(const Key('aib:arreter:BAI02')));
      await t.pump(const Duration(milliseconds: 400));
      await choisirDateAib(t, 'dateEffet', '12/01/2026');
      await saisir(t, 'decideur', 'Direction');
      await choisirDateAib(t, 'dateDecision', '10/30/2026');
      await toucherM14(t, find.byKey(const Key('aib:valider:bareme')));
      expect(cpdEstArretee(m.collection('baremeAib').parId('BAI02')!), isFalse);
      expect(m.collection(cpaCollection).actives.length, 3);
    });
  });

  group('refus : le droit absent se dit à l’écran', () {
    casM14('geste retiré à l’administrateur par la clinique : le barème n’offre rien, la note dit « retiré » et où le rendre ; les autres onglets restent offerts', (t) async {
      final m = jeuLivre();
      ServiceDroits.de(m).decider(role: 'admin', valeurs: {'droitsGestes': {gesteFiscalConfirmer: false}}, journal: 'Geste réservé', motif: 'Essai du refus', auteurRole: 'admin');
      await ouvrirM14(t, m, 'cfg-validations-aib', role: 'admin');
      expect(find.byKey(const Key('aib:valider:bareme')), findsNothing);
      expect(find.byKey(const Key('aib:arreter:BAI02')), findsNothing);
      expect(find.byKey(const Key('aib:arret:reserve')), findsOneWidget);
      expect(find.textContaining('fiscal_confirmer'), findsWidgets, reason: 'le code du geste est cité');
      expect(find.textContaining('RETIRÉ'), findsWidgets, reason: 'la cause est dite : décision de la clinique');
      expect(find.textContaining('Rôles et permissions'), findsWidgets, reason: 'et comment l’obtenir');
      await toucherM14(t, find.text('Comptes de l’AIB'));
      expect(find.byKey(const Key('aib:valider:comptes')), findsOneWidget);
    });

    casM14('la Direction (écran en écriture, geste non détenu d’origine) : barème en lecture, message nommé ; base, IFU et comptes offerts', (t) async {
      final m = jeuLivre();
      await ouvrirM14(t, m, 'cfg-validations-aib', role: 'direction');
      expect(find.byKey(const Key('aib:arret:reserve')), findsOneWidget);
      expect(find.textContaining('fiscal_confirmer'), findsWidgets);
      expect(find.byKey(const Key('aib:arreter:BAI02')), findsNothing, reason: 'commande absente, jamais grisée');
      await toucherM14(t, find.text('Comptes de l’AIB'));
      expect(find.byKey(const Key('aib:valider:comptes')), findsOneWidget);
    });

    casM14('lecture seule (aide-comptable) : chaque onglet dit pourquoi la validation est absente', (t) async {
      final m = jeuLivre();
      await ouvrirM14(t, m, 'cfg-validations-aib', role: 'aide_comptable');
      expect(find.byKey(const Key('aib:ecriture:reserve')), findsOneWidget);
      expect(find.textContaining('ÉDITER l’écran « Validations de l’AIB »'), findsWidgets);
      for (final onglet in [('Base des factures fournisseurs', 'base'), ('Branchement IFU', 'ifu'), ('Comptes de l’AIB', 'comptes')]) {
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
      expect(find.byKey(const Key('aib:valider:bareme')), findsNothing);
      expect(find.byKey(const Key('aib:arreter:BAI02')), findsNothing);
      await toucherM14(t, find.text('Comptes de l’AIB'));
      expect(find.byKey(const Key('aib:valider:comptes')), findsNothing);
      expect(find.byKey(const Key('aib:ecriture:reserve:comptes')), findsOneWidget);
      expect(m.collection(cpaCollection).actives.length, 3);
    });

    casM14('« Acompte sur impôt (AIB) » sans le geste : le message est à l’écran et dans le détail de la ligne', (t) async {
      final m = jeuLivre();
      await ouvrirM14(t, m, 'm12-aib', role: 'direction');
      expect(find.byKey(const Key('aib:m12:reserve')), findsOneWidget);
      await toucherM14(t, find.text('3 %').first);
      await t.pump(const Duration(milliseconds: 600));
      expect(find.byKey(const Key('fco:aib:sans-droit')), findsOneWidget);
      expect(find.byKey(const Key('fco:aib:confirmer')), findsNothing);
    });
  });
}
