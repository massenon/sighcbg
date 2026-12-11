import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/donnees/service_droits.dart';
import 'package:sigh_poste/kit/kit.dart';

import 'aide_polices.dart';
import 'm14_aide.dart';

/// `cfg-validations-aib` — les FORMULAIRES DE VALIDATION de l'AIB aux Paramètres (Direction, 09/11/2026, D4, D7, D8) : la base de la retenue des factures
/// fournisseurs, le branchement de l'IFU, les comptes. Le taux ne se valide plus ici : l'administrateur le SAISIT à l'écran « Acompte sur impôt (AIB) » (01/12/2026). Chacun : des choix, un décideur et une date de décision OBLIGATOIRES,
/// une version DATÉE ajoutée (jamais d'écrasement), le journal (RG-12), et la lecture seule sans le droit d'écrire.
Magasin magasinAib() => Magasin.depuisDossier(Magasin.collectionsDuJeu);

Future<void> choisirDate(WidgetTester t, String champ, String jour) async {
  await toucherM14(t, find.descendant(of: find.byKey(Key('kit:champ:$champ')), matching: find.byType(InkWell)).first);
  await t.pump(const Duration(milliseconds: 400));
  await t.tap(find.byIcon(Icons.edit_outlined));
  await t.pump(const Duration(milliseconds: 300));
  await t.enterText(find.descendant(of: find.byType(Dialog), matching: find.byType(TextField)).first, jourFr(jour));
  await t.pump();
  await t.tap(find.text('OK'));
  await t.pump(const Duration(milliseconds: 400));
  // la fermeture du sélecteur dure plus longtemps que le premier battement : sans ce second, le champ suivant se trouve sous le fond du dialogue
  await t.pump(const Duration(milliseconds: 600));
}

Future<void> ongletAib(WidgetTester t, String libelle) => toucherM14(t, find.text(libelle));

Fiche? derniere(Magasin m, String rubrique) {
  final l = cpaVersionsDe(m.collection(cpaCollection).actives, rubrique);
  return l.isEmpty ? null : l.last;
}

void main() {
  setUpAll(chargerPolices);
  tearDown(ToastsSigh.viderPourTests);

  group('droits : écriture Direction, DAF, comptable, administrateur ; lecture aide-comptable et assistant de direction ; rien ailleurs', () {
    test('la matrice du poste', () {
      for (final r in ['admin', 'direction', 'da', 'comptable']) {
        expect(donneesNav.matrice.peutEditer(r, 'cfg-validations-aib'), isTrue, reason: r);
      }
      for (final r in ['aide_comptable', 'assistant_comptable']) {
        expect(donneesNav.matrice.peutVoir(r, 'cfg-validations-aib'), isTrue, reason: r);
        expect(donneesNav.matrice.peutEditer(r, 'cfg-validations-aib'), isFalse, reason: r);
      }
      // Le directeur médical n'a PAS accès (liste arrêtée par la Direction le 09/11/2026 : comptable, DAF, administrateur, aide-comptable, assistant de direction, et la Direction elle-même, qui valide aussi : décision du 10/11/2026, réglable à la matrice des droits des Paramètres).
      for (final r in ['dm', 'caissier', 'medecin', 'reception', 'stock', 'laborantin', 'infirmier']) {
        expect(donneesNav.matrice.peutVoir(r, 'cfg-validations-aib'), isFalse, reason: r);
      }
      expect(donneesNav.manifeste.ecran('cfg-validations-aib')!.module, 'CFG');
    });

    casM14('lecture seule : l\'aide-comptable lit les quatre onglets, aucune commande de validation n\'est offerte', (t) async {
      final m = magasinAib();
      await ouvrirM14(t, m, 'cfg-validations-aib', role: 'aide_comptable');
      expect(find.byKey(const Key('aib:ecriture:reserve')), findsOneWidget);
      expect(find.textContaining('Lecture seule'), findsWidgets);
      expect(find.byKey(const Key('aib:valider:bareme')), findsNothing);
      expect(find.text('Validation du barème AIB'), findsNothing, reason: 'le formulaire est ABSENT, jamais grisé');
      await ongletAib(t, 'Base des factures fournisseurs');
      expect(find.byKey(const Key('aib:valider:base')), findsNothing);
      expect(find.text('Branchement IFU'), findsNothing, reason: 'onglet retiré (01/12/2026)');
      await ongletAib(t, 'Comptes de l’AIB');
      expect(find.byKey(const Key('aib:valider:comptes')), findsNothing);
      expect(find.textContaining('Comptes en vigueur'), findsOneWidget, reason: 'les comptes se lisent');
      expect(m.collection(cpaCollection).actives.length, 3, reason: 'rien n\'a été écrit');
    });

    casM14('lecture seule : l\'assistant de direction lit, ne valide rien', (t) async {
      final m = magasinAib();
      await ouvrirM14(t, m, 'cfg-validations-aib', role: 'assistant_comptable');
      expect(find.byKey(const Key('aib:ecriture:reserve')), findsOneWidget);
      expect(find.textContaining('Lecture seule'), findsWidgets);
      expect(find.byKey(const Key('aib:valider:bareme')), findsNothing);
      await ongletAib(t, 'Comptes de l’AIB');
      expect(find.byKey(const Key('aib:valider:comptes')), findsNothing);
    });

    casM14('le directeur médical n\'a plus l\'écran : l\'adresse renvoie à l\'accès refusé, aucune ligne dans la matrice', (t) async {
      final m = magasinAib();
      await ouvrirM14(t, m, 'cfg-validations-aib', role: 'dm');
      expect(find.text('Validations de l’AIB'), findsNothing);
      expect(find.byKey(const Key('aib:valider:bareme')), findsNothing);
    });

    // LE TAUX SE SAISIT (décision du 01/12/2026) : plus de formulaire « Validation du barème AIB », pour aucun rôle, même avec le geste.
    casM14('plus de validation du barème : ni onglet, ni « Arrêter ce taux », ni formulaire, même pour qui détient le geste ; un lien mène à la saisie du taux', (t) async {
      final m = magasinAib();
      await ouvrirM14(t, m, 'cfg-validations-aib', role: 'admin');
      expect(find.text('Barème AIB'), findsNothing);
      expect(find.text('Validation du barème AIB'), findsNothing);
      expect(find.byKey(const Key('aib:valider:bareme')), findsNothing);
      expect(find.byKey(const Key('aib:arreter:BAI02')), findsNothing);
      expect(find.byKey(const Key('aib:arret:reserve')), findsNothing);
      await toucherM14(t, find.byKey(const Key('aib:vers-taux')));
      await t.pump(const Duration(milliseconds: 400));
      expect(find.byKey(const Key('aib:m12:en-vigueur')), findsOneWidget, reason: 'le lien ouvre « Acompte sur impôt (AIB) »');
    });

    casM14('le comptable écrit : les formulaires sont offerts', (t) async {
      await ouvrirM14(t, magasinAib(), 'cfg-validations-aib', role: 'comptable');
      expect(find.textContaining('Lecture seule'), findsNothing);
      expect(find.text('Validation du barème AIB'), findsNothing);
      expect(find.byKey(const Key('aib:valider:base')), findsOneWidget);
    });
  });

  group('2. Validation de la base de l\'AIB des factures fournisseurs', () {
    casM14('choisir « montant facturé » à compter du 01/12/2026 : une version v2 est AJOUTÉE, la v1 reste, la base de la date est lue par le moteur', (t) async {
      final m = magasinAib();
      await ouvrirM14(t, m, 'cfg-validations-aib');
      await ongletAib(t, 'Base des factures fournisseurs');
      expect(find.textContaining('Base en vigueur au 30/10/2026'), findsOneWidget);
      await choisirM14(t, 'base', 'Montant facturé (toujours)');
      await choisirDate(t, 'dateEffet', '12/01/2026');
      await saisir(t, 'decideur', 'Direction');
      await choisirDate(t, 'dateDecision', '10/30/2026');
      await saisir(t, 'motif', 'Avis de l\'expert-comptable : la base est le montant facturé');
      await toucherM14(t, find.byKey(const Key('aib:valider:base')));
      final fiches = m.collection(cpaCollection).actives;
      final v = derniere(m, cpaRubriqueBase)!;
      expect([v['id'], v['version'], v['base'], v['dateEffet'], v['decideur'], v['dateDecision']], ['PAA-BASE-2', 2, 'facture', '2026-12-01', 'Direction', '2026-10-30']);
      expect(fiches.any((f) => f['id'] == 'PAA-BASE-1'), isTrue, reason: 'jamais d\'écrasement : la version 1 reste');
      expect(cpaParametresALaDate(fiches, DateTime(2026, 11, 30)).base, 'ht');
      expect(cpaParametresALaDate(fiches, DateTime(2026, 12, 1)).base, 'facture');
      expect(m.collection('audit').toutes.any((a) => a['action'] == 'Validation de la base de l’AIB des factures fournisseurs' && a['reference'] == 'PAA-BASE-2'), isTrue);
      expect(find.text('Base de l’AIB validée.'), findsOneWidget);
    });

    casM14('une date d\'effet qui ne dépasse pas la version la plus récente est refusée : une version ne se réécrit pas', (t) async {
      final m = magasinAib();
      m.collection(cpaCollection).ajouterSansJournal({
        'id': 'PAA-BASE-2', 'statut': 'actif', 'rubrique': cpaRubriqueBase, 'version': 2, 'base': 'facture', 'dateEffet': '2026-10-15',
        'decideur': 'Direction', 'dateDecision': '2026-10-10', 'motif': 'x',
      });
      await ouvrirM14(t, m, 'cfg-validations-aib');
      await ongletAib(t, 'Base des factures fournisseurs');
      await choisirDate(t, 'dateEffet', '10/15/2026');
      await saisir(t, 'decideur', 'Direction');
      await choisirDate(t, 'dateDecision', '10/30/2026');
      await saisir(t, 'motif', 'Test');
      await toucherM14(t, find.byKey(const Key('aib:valider:base')));
      expect(find.textContaining('PARAM_DATE_ANTERIEURE'), findsOneWidget);
      expect(derniere(m, cpaRubriqueBase)!['version'], 2);
    });

    casM14('décideur obligatoire', (t) async {
      final m = magasinAib();
      await ouvrirM14(t, m, 'cfg-validations-aib');
      await ongletAib(t, 'Base des factures fournisseurs');
      await choisirDate(t, 'dateEffet', '12/01/2026');
      await choisirDate(t, 'dateDecision', '10/30/2026');
      await saisir(t, 'motif', 'Test');
      await toucherM14(t, find.byKey(const Key('aib:valider:base')));
      expect(find.text('Le formulaire comporte des erreurs.'), findsOneWidget);
      expect(m.collection(cpaCollection).actives.length, 3);
    });
  });

  group('4. Comptes de l\'AIB — lus par les moteurs à la date de la pièce, marqués à confirmer tant qu\'aucun décideur n\'a validé', () {
    casM14('la graine semée : 4492 / 447000 / 891 / 401000, le marquage « à confirmer par l\'expert-comptable » est visible', (t) async {
      final m = magasinAib();
      await ouvrirM14(t, m, 'cfg-validations-aib');
      await ongletAib(t, 'Comptes de l’AIB');
      expect(find.textContaining('AIB subi 4492, AIB retenu 447000, imputation 891, fournisseur 401000'), findsOneWidget);
      expect(find.byKey(const Key('aib:comptes-a-confirmer')), findsOneWidget);
      // ADAPTÉ (validations du 10/12/2026) : l'AIB subi validé est 449200 ; la note le dit (une base qui porte encore 4492 garde sa version).
      expect(find.textContaining('À VALIDER : le compte de l’AIB subi validé est 449200'), findsWidgets);
      expect(find.byKey(const Key('aib:valider:comptes')), findsOneWidget);
    });

    casM14('collection vide : la graine du code répond, et l\'écran DIT que c\'est un repli', (t) async {
      final m = magasinAib();
      for (final f in m.collection(cpaCollection).actives) {
        m.collection(cpaCollection).archiver(f['id']);
      }
      await ouvrirM14(t, m, 'cfg-validations-aib');
      await ongletAib(t, 'Comptes de l’AIB');
      expect(find.textContaining('la graine du code répond (repli)'), findsOneWidget);
    });

    casM14('valider un compte d\'AIB subi à 4491 à compter du 01/12/2026 : v2 AJOUTÉE, v1 intacte, marquage levé, journalisée, lue à la date', (t) async {
      final m = magasinAib();
      await ouvrirM14(t, m, 'cfg-validations-aib');
      await ongletAib(t, 'Comptes de l’AIB');
      await choisirDate(t, 'dateEffet', '12/01/2026');
      await choisirDate(t, 'dateDecision', '10/30/2026');
      await saisir(t, 'compteAibSubi', '4491');
      await saisir(t, 'decideur', 'Expert-comptable');
      await saisir(t, 'motif', 'Confirmation écrite de l\'expert-comptable');
      await toucherM14(t, find.byKey(const Key('aib:valider:comptes')));
      final v = derniere(m, cpaRubriqueComptes)!;
      expect([v['id'], v['version'], v['compteAibSubi'], v['compteAibRetenu'], v['compteImputation'], v['compteFournisseur'], v['dateEffet'], v['decideur']],
          ['PAA-COMPTES-2', 2, '4491', '447000', '891', '401000', '2026-12-01', 'Expert-comptable']);
      final fiches = m.collection(cpaCollection).actives;
      expect(fiches.any((f) => f['id'] == 'PAA-COMPTES-1'), isTrue, reason: 'jamais d\'écrasement : la version 1 reste');
      expect(cpaComptesALaDate(fiches, DateTime(2026, 11, 30)).subi, '4492', reason: 'les pièces antérieures gardent leurs comptes');
      final apres = cpaComptesALaDate(fiches, DateTime(2026, 12, 1));
      expect([apres.subi, apres.aConfirmer], ['4491', false]);
      expect(m.collection('audit').toutes.any((a) => a['action'] == 'Validation des comptes de l’AIB' && a['reference'] == 'PAA-COMPTES-2'), isTrue);
      expect(find.text('Comptes de l’AIB validés.'), findsOneWidget);
    });

    casM14('refus nommés : compte invalide, comptes confondus, date d\'effet non postérieure ; décideur obligatoire', (t) async {
      final m = magasinAib();
      await ouvrirM14(t, m, 'cfg-validations-aib');
      await ongletAib(t, 'Comptes de l’AIB');
      await choisirDate(t, 'dateEffet', '12/01/2026');
      await choisirDate(t, 'dateDecision', '10/30/2026');
      await saisir(t, 'compteAibSubi', '44X2');
      await saisir(t, 'decideur', 'Direction');
      await saisir(t, 'motif', 'Test');
      await toucherM14(t, find.byKey(const Key('aib:valider:comptes')));
      expect(find.textContaining('PARAM_COMPTE_INVALIDE'), findsOneWidget);
      await saisir(t, 'compteAibSubi', '447000');
      await toucherM14(t, find.byKey(const Key('aib:valider:comptes')));
      expect(find.textContaining('PARAM_COMPTES_CONFONDUS'), findsOneWidget);
      await saisir(t, 'compteAibSubi', '4491');
      await saisir(t, 'decideur', '');
      await toucherM14(t, find.byKey(const Key('aib:valider:comptes')));
      expect(find.text('Le formulaire comporte des erreurs.'), findsOneWidget);
      expect(derniere(m, cpaRubriqueComptes)!['version'], 1, reason: 'rien n\'a été écrit');
    });

    casM14('une version déjà posée au 15/10/2026 : une date d\'effet qui ne la dépasse pas est refusée (le passé ne se réécrit pas)', (t) async {
      final m = magasinAib();
      m.collection(cpaCollection).ajouterSansJournal({
        'id': 'PAA-COMPTES-2', 'statut': 'actif', 'rubrique': cpaRubriqueComptes, 'version': 2, 'dateEffet': '2026-10-15', 'compteAibSubi': '4491',
        'compteAibRetenu': '4478', 'compteImputation': '891', 'compteFournisseur': '401000', 'decideur': 'Expert-comptable', 'dateDecision': '2026-10-10', 'motif': 'x',
      });
      await ouvrirM14(t, m, 'cfg-validations-aib');
      await ongletAib(t, 'Comptes de l’AIB');
      expect(find.byKey(const Key('aib:comptes-a-confirmer')), findsNothing, reason: 'une version validée lève le marquage');
      await choisirDate(t, 'dateEffet', '10/15/2026');
      await choisirDate(t, 'dateDecision', '10/30/2026');
      await saisir(t, 'decideur', 'Direction');
      await saisir(t, 'motif', 'Test');
      await toucherM14(t, find.byKey(const Key('aib:valider:comptes')));
      expect(find.textContaining('PARAM_DATE_ANTERIEURE'), findsOneWidget);
      expect(derniere(m, cpaRubriqueComptes)!['version'], 2);
    });
  });
}

/// Le sélecteur est en français depuis le 05/12/2026 (`fr_FR`) : il attend jj/mm/aaaa ; les cas restent écrits mm/jj/aaaa.
String jourFr(String mmjj) {
  final p = mmjj.split('/');
  return p.length == 3 ? '${p[1]}/${p[0]}/${p[2]}' : mmjj;
}
