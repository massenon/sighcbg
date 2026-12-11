import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/kit/kit.dart';

import 'aide_polices.dart';
import 'm14_aide.dart';

/// M12 — compléments du 06/12/2026 : tableau de bord par racine de compte sans les brouillons, totaux et exports des écritures, grand livre auxiliaire,
/// balances à colonnes, balance âgée des fournisseurs, recettes par service et marge par centre, registre de l'AIB au taux saisi (plus aucun barème).
/// Les règles chiffrées sont rejouées au domaine (`packages/domaine/test/cpa_v2_test.dart`) ; ici, ce que l'écran montre et ce qu'il n'offre pas.
Magasin magasinComplet() => Magasin.depuisDossier(Magasin.collectionsDuJeu);

Map<String, Object?> ligne(String numero, String compte, num debit, num credit, {String statut = 'validee', String journal = 'OD'}) => {
      'numero': numero, 'date': '2026-10-30', 'journal': journal, 'compte': compte, 'libelle': 'Essai', 'debit': debit, 'credit': credit, 'statut': statut, 'origine': 'Saisie manuelle',
    };

void main() {
  setUpAll(chargerPolices);
  tearDown(ToastsSigh.viderPourTests);

  group('m12-dashboard', () {
    casM14('un sous-compte de trésorerie compte, un brouillon ne compte pas, les créances des assureurs sont séparées', (t) async {
      final m = magasinComplet();
      final avant = cpaTableauDeBord(cpaEcrituresExercice(m.collection('ecritures').actives, 2026), racines: cpaRacinesDuReferentiel());
      m.collection('ecritures').inserer(ligne('OD-2026-90001', '521100', 70000, 0));
      m.collection('ecritures').inserer(ligne('OD-2026-90001', '706000', 0, 70000));
      m.collection('ecritures').inserer(ligne('OD-2026-90002', '521000', 999999, 0, statut: 'brouillon'));
      final apres = cpaTableauDeBord(cpaEcrituresExercice(m.collection('ecritures').actives, 2026), racines: cpaRacinesDuReferentiel());
      expect(apres.tresorerie, avant.tresorerie + 70000, reason: 'le sous-compte 521100 compte, le brouillon non');
      expect(apres.brouillonsDesequilibres, avant.brouillonsDesequilibres + 1);
      await ouvrirM14(t, m, 'm12-dashboard');
      expect(find.byKey(const Key('tb:brouillons-desequilibres')), findsOneWidget);
      expect(find.text('Créances sur les patients'), findsOneWidget);
      expect(find.text('Créances sur les assureurs'), findsOneWidget);
      expect(find.textContaining(money(apres.tresorerie)), findsWidgets);
      expect(find.textContaining('Clinique'), findsNothing, reason: 'une clinique par installation : aucun filtre « Clinique »');
    });
  });

  group('m12-ecritures', () {
    casM14('totaux débit, crédit, écart ; brouillon déséquilibré signalé ; exports FEC et Sage Saari (à valider) offerts', (t) async {
      final m = magasinComplet();
      m.collection('ecritures').inserer(ligne('OD-2026-90003', '601100', 1234, 0, statut: 'brouillon'));
      await ouvrirM14(t, m, 'm12-ecritures');
      final tot = cpaTotauxEcritures(m.collection('ecritures').actives);
      expect(find.byKey(const Key('ecr:totaux')), findsOneWidget);
      expect(find.descendant(of: find.byKey(const Key('ecr:totaux')), matching: find.textContaining(money(tot.debit))), findsWidgets);
      expect(find.descendant(of: find.byKey(const Key('ecr:totaux')), matching: find.text('1')), findsOneWidget, reason: 'un brouillon déséquilibré');
      expect(find.byKey(const Key('ecr:export-fec')), findsOneWidget);
      expect(find.text('Export Sage Saari (à valider)'), findsOneWidget);
    });
  });

  group('m12-grand-livre et m12-balance', () {
    casM14('le grand livre porte l\'auxiliaire par tiers', (t) async {
      await ouvrirM14(t, magasinComplet(), 'm12-grand-livre');
      expect(find.byKey(const Key('gla:tableau')), findsOneWidget);
      expect(find.text('Solde des tiers'), findsOneWidget);
    });
    casM14('la balance porte la balance âgée des fournisseurs (Non échu) et la balance à six colonnes', (t) async {
      await ouvrirM14(t, magasinComplet(), 'm12-balance');
      expect(find.byKey(const Key('bal:agee-fournisseurs')), findsOneWidget);
      expect(find.text('Non échu'), findsOneWidget);
      expect(find.byKey(const ValueKey('bal:colonnes-6')), findsOneWidget);
      expect(find.textContaining('Balance à six colonnes'), findsWidgets);
    });
  });

  group('m12-analytique', () {
    casM14('recettes par service de ligne, marge par centre et clés de répartition', (t) async {
      await ouvrirM14(t, magasinComplet(), 'm12-analytique');
      expect(find.byKey(const Key('ana:recettes-service')), findsOneWidget);
      expect(find.byKey(const Key('ana:marge-centre')), findsOneWidget);
      expect(find.byKey(const Key('ana:cles')), findsOneWidget);
      expect(find.textContaining('Aucune clé : charges non réparties'), findsWidgets);
    });
  });

  group('m12-aib', () {
    casM14('le registre réunit les flux au taux saisi ; l\'AIB retenu par un assureur y paraît ; plus aucun texte de barème', (t) async {
      final m = magasinComplet();
      m.collection(colFacturesTiers).inserer({
        'numero': 'FT-ESSAI-1', 'date': '2026-10-05', 'statut': 'actif', 'tiersNom': 'Assureur Essai', 'montantHT': 200000, 'aibTaux': 2.5, 'aibMontant': 5000, 'modeMontantDu': tiersModeAibSoustrait,
      });
      await ouvrirM14(t, m, 'm12-aib');
      expect(find.byKey(const Key('aib:registre')), findsOneWidget);
      expect(find.text('AIB retenu par un assureur'), findsOneWidget);
      expect(find.text('2,5 %'), findsWidgets);
      expect(find.textContaining('barème'), findsNothing);
      expect(find.textContaining('Barème'), findsNothing);
      expect(find.byKey(const Key('aib:etat-mensuel')), findsOneWidget);
      expect(find.byKey(const Key('aib:attestation')), findsOneWidget);
      expect(find.byKey(const Key('aib:payer')), findsOneWidget);
    });
    casM14('sans le droit d\'écrire, « Comptabiliser le paiement » est absent', (t) async {
      await ouvrirM14(t, magasinComplet(), 'm12-aib', role: 'direction');
      expect(find.byKey(const Key('aib:registre')), findsOneWidget);
      expect(find.byKey(const Key('aib:payer')), findsNothing);
    });
  });

  group('m12-documents-numerises', () {
    casM14('la colonne « Écriture » dit lié ou orphelin', (t) async {
      final m = magasinComplet();
      m.collection('documentsComptables').inserer({'type': 'Facture', 'date': '2026-10-01', 'numeroPiece': 'X-1', 'natureTiers': 'fournisseur', 'tiers': 'Essai', 'statut': 'actif'});
      m.collection('documentsComptables').inserer({'type': 'Facture', 'date': '2026-10-02', 'numeroPiece': 'X-2', 'natureTiers': 'fournisseur', 'tiers': 'Essai', 'statut': 'actif', 'ecritureNumero': 'OD-2026-00001'});
      await ouvrirM14(t, m, 'm12-documents-numerises');
      expect(find.text('Orphelin'), findsOneWidget);
      expect(find.text('Lié — OD-2026-00001'), findsOneWidget);
    });
  });
}
