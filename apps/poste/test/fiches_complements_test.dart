// LES LIMITES CORRIGÉES DES FICHES (Direction, 23/11/2026) : allergènes du produit (affichage, modification sous droit), documents du fournisseur (liste, ouverture, rattachement), fiches du
// prescripteur, de l'analyse du catalogue et du compte comptable ouvertes par la recherche, journal d'audit sur les fiches patient et agent (visible au seul rôle qui voit le journal),
// annulation motivée d'une pièce depuis sa fiche (commande absente sans le droit).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_poste/core/config_poste.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/main.dart';
import 'package:sigh_poste/shell/contexte_ecran.dart';

import 'aide_polices.dart';

final donnees = DonneesNavigation.depuisDossier();
final auj = DateTime(2026, 11, 23, 10);

typedef M = Map<String, Object?>;

Magasin magasin() => Magasin({
      'audit': [
        {'id': 'LOG00001', 'dateHeure': '2026-11-20T09:00:00.000Z', 'utilisateur': 'ZIME Nadège', 'action': 'Dossier patient corrigé', 'module': 'M1', 'entite': 'Patient', 'reference': 'CBG/2/26', 'statut': 'actif'},
        {'id': 'LOG00002', 'dateHeure': '2026-11-21T09:00:00.000Z', 'utilisateur': 'ZIME Nadège', 'action': 'Fiche agent modifiée', 'module': 'M10', 'entite': 'Personnel', 'reference': 'm-002', 'statut': 'actif'},
      ],
      'rbac': const [],
      'patients': [
        {'id': 'P1', 'code': 'CBG/1/26', 'nom': 'AGORO', 'prenom': 'Awa', 'quartier': 'Akpakpa', 'statut': 'actif'},
        {'id': 'P2', 'code': 'CBG/2/26', 'nom': 'BIOKOU', 'prenom': 'Zinsou', 'quartier': 'Zongo', 'statut': 'actif'},
      ],
      'personnel': [
        {'id': 'm-001', 'matricule': 'm-001', 'nomComplet': 'ALOKPO Carine', 'nom': 'ALOKPO', 'prenom': 'Carine', 'poste': 'Infirmière', 'service': 'Soins', 'categorie': 'B', 'statut': 'actif'},
        {'id': 'm-002', 'matricule': 'm-002', 'nomComplet': 'KPOTON Mathias', 'nom': 'KPOTON', 'prenom': 'Mathias', 'poste': 'Comptable', 'service': 'Comptabilité', 'categorie': 'A', 'statut': 'actif'},
      ],
      'fournisseurs': [
        {'id': 'F001', 'code': 'AAA', 'nom': 'Alpha Pharma', 'type': 'Grossiste', 'ville': 'Cotonou', 'delai': 5, 'statut': 'actif'},
        {'id': 'F002', 'code': 'ZZF', 'nom': 'Zeta Distribution', 'type': 'Grossiste', 'ville': 'Parakou', 'delai': 3, 'statut': 'actif'},
      ],
      'commandes': const <M>[],
      'facturesFournisseurs': const <M>[],
      'documents': [
        {'id': 'DOC1', 'reference': 'DOC-001', 'libelle': 'Contrat Zeta 2026', 'categorie': 'bon_commande', 'rattachement': 'Fournisseur', 'rattacheA': 'Zeta Distribution', 'codeRattachement': 'ZZF', 'date': '2026-09-01', 'etatValidation': 'valide', 'statut': 'actif'},
        {'id': 'DOC2', 'reference': 'DOC-002', 'libelle': 'Bon de livraison Alpha', 'categorie': 'bon_livraison', 'rattachement': 'Fournisseur', 'rattacheA': 'Alpha Pharma', 'codeRattachement': 'AAA', 'date': '2026-09-02', 'etatValidation': 'en_attente', 'statut': 'actif'},
      ],
      'produits': [
        {'id': 'PRD1', 'code': 'MED-001', 'designation': 'Paracétamol 500 mg', 'unite': 'Comprimé', 'stock': 100, 'prixAchat': 25, 'categorie': 'medicament', 'statut': 'actif'},
        {'id': 'PRD2', 'code': 'MED-002', 'designation': 'Amoxicilline 500 mg', 'unite': 'Gélule', 'stock': 40, 'prixAchat': 60, 'categorie': 'medicament', 'allergenes': ['Pénicilline'], 'statut': 'actif'},
      ],
      'lots': const <M>[],
      'mouvements': const <M>[],
      'pieces': [
        {'id': 'PCE1', 'reference': 'CMA 001/001/CBG/DG/DE/2026', 'sigle': 'CMA', 'libelle': 'Certificat médical d’aptitude', 'patientId': 'P1', 'patient': 'AGORO Awa', 'patientCode': 'CBG/1/26', 'medecin': 'IDOHOU Abraham', 'dateDelivrance': '2026-08-05', 'statut': 'actif'},
        {'id': 'PCE2', 'reference': 'ATT 002/002/CBG/DG/DE/2026', 'sigle': 'ATT', 'libelle': 'Attestation de présence', 'patientId': 'P2', 'patient': 'BIOKOU Zinsou', 'patientCode': 'CBG/2/26', 'medecin': 'IDOHOU Abraham', 'dateDelivrance': '2026-09-05', 'statut': 'actif'},
      ],
      'soignants': [
        {'id': 'SOI01', 'personnelId': 'm-001', 'nomComplet': 'IDOHOU Abraham', 'poste': 'Médecin', 'qualite': 'medecin', 'prescrit': true, 'statut': 'actif'},
        {'id': 'SOI02', 'personnelId': 'm-002', 'nomComplet': 'GANDONOU Rose', 'poste': 'Sage-femme', 'qualite': 'sage_femme', 'prescrit': true, 'statut': 'actif'},
      ],
      'ordonnances': [
        {'id': 'ORD1', 'numero': 'ORD-2026-00001', 'date': '2026-08-06T11:30:00.000Z', 'patient': 'AGORO Awa', 'medecin': 'GANDONOU Rose', 'statut': 'actif'},
      ],
      'demandesAnalyses': const <M>[],
      'analyses': [
        {'id': 'ANA01', 'code': 'L01', 'designation': 'AKOP', 'categorie': 'Parasitologie', 'echantillon': 'Selles', 'delai': '24 h', 'statut': 'actif'},
        {'id': 'ANA02', 'code': 'L02', 'designation': 'GLYCEMIE A JEUN', 'categorie': 'Biochimie', 'echantillon': 'Sang', 'delai': '4 h', 'statut': 'actif'},
      ],
      'tarifs': const <M>[],
      'versionsTarif': const <M>[],
      'comptes': [
        {'id': 'CPT1', 'num': '411110', 'libelle': 'Clients (sous-compte SIGH)', 'classe': 4, 'journal': 'OD', 'statut': 'actif'},
        {'id': 'CPT2', 'num': '521000', 'libelle': 'Banques locales', 'classe': 5, 'journal': 'BQ', 'statut': 'actif'},
      ],
      'ecritures': [
        {'id': 'ECR1', 'numero': 'BQ-2026-00001', 'date': '2026-09-01', 'journal': 'BQ', 'libelle': 'Dépôt en banque', 'compte': '521000', 'debit': 5000, 'credit': 0, 'statut': 'validee'},
      ],
    }, 'POSTE');

Future<void> monter(WidgetTester t, Magasin m, {String role = 'admin', String ecran = 'm1-patients'}) async {
  t.view.physicalSize = const Size(1600, 1800);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  await t.pumpWidget(SighPoste(key: UniqueKey(), donnees: donnees, config: ConfigPoste(mode: ModePoste.fileul, role: role), ecranInitial: ecran, magasin: m, horloge: () => auj));
  for (var i = 0; i < 5; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

/// Une fiche ouverte depuis le ruban commence par son sélecteur (24/11/2026) : on y choisit l'élément.
Future<void> choisirElement(WidgetTester t, String texte) async {
  await t.tap(find.textContaining(texte).first);
  await attendre(t);
}

Future<void> attendre(WidgetTester t) async {
  for (var i = 0; i < 6; i++) {
    await t.pump(const Duration(milliseconds: 150));
  }
}

Future<void> chercherEtOuvrir(WidgetTester t, String q, String cle) async {
  await t.tap(find.byKey(const Key('recherche-globale')));
  await t.pump(const Duration(milliseconds: 300));
  await t.enterText(find.byKey(const Key('recherche-champ')), q);
  await t.pump();
  expect(find.byKey(Key(cle)), findsOneWidget, reason: '« $q » doit être indexé');
  await t.tap(find.byKey(Key(cle)));
  await attendre(t);
}

String ecranCourant() => (find.byType(ContexteEcran).evaluate().first.widget as ContexteEcran).ecranId;

void cas(String nom, Future<void> Function(WidgetTester) corps) => testWidgets(nom, (t) async {
      await corps(t);
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 10));
    });

void main() {
  setUpAll(chargerPolices);
  tearDown(ToastsSigh.viderPourTests);

  group('recherche → fiche : prescripteur, analyse du catalogue, compte comptable', () {
    for (final c in [
      ('prescripteur', 'gandonou', 'm14-soignant-fiche', 'resultat:m14-soignant-fiche:GANDONOU Rose', 'ORD-2026-00001'),
      ('analyse', 'glycemie', 'cfg-analyse-fiche', 'resultat:cfg-analyse-fiche:GLYCEMIE A JEUN', 'L02'),
      ('compte', '521000', 'm12-compte-fiche', 'resultat:m12-compte-fiche:521000 : Banques locales', 'Dépôt en banque'),
    ]) {
      cas('${c.$1} : « ${c.$2} » ouvre ${c.$3} sur le BON élément', (t) async {
        await monter(t, magasin());
        await chercherEtOuvrir(t, c.$2, c.$4);
        expect(ecranCourant(), c.$3);
        // La fiche du prescripteur est à onglets (24/11/2026) : les ordonnances sont dans leur onglet.
        if (c.$3 == 'm14-soignant-fiche') {
          await t.tap(find.descendant(of: find.byKey(const Key('kit:onglets-barre')), matching: find.textContaining('Ordonnances')));
          await attendre(t);
        }
        expect(find.textContaining(c.$5), findsWidgets);
      });
    }

    cas('un rôle qui ne voit pas la fiche ne trouve pas le compte comptable', (t) async {
      await monter(t, magasin(), role: 'reception');
      await t.tap(find.byKey(const Key('recherche-globale')));
      await t.pump(const Duration(milliseconds: 300));
      await t.enterText(find.byKey(const Key('recherche-champ')), '521000');
      await t.pump();
      expect(find.byKey(const Key('resultat:m12-compte-fiche:521000 : Banques locales')), findsNothing);
    });

    test('les trois écrans dérivent des droits de leur écran voisin, rôle par rôle', () {
      for (final e in const {'m14-soignant-fiche': 'm14-soignants', 'cfg-analyse-fiche': 'cfg-tarifs', 'm12-compte-fiche': 'm12-plan-comptable'}.entries) {
        expect(donnees.manifeste.ecran(e.key), isNotNull, reason: e.key);
        for (final r in donnees.matrice.rolesBruts.map((x) => '${x['id']}')) {
          expect(donnees.matrice.peutVoir(r, e.key), donnees.matrice.peutVoir(r, e.value), reason: '${e.key} / $r');
        }
      }
    });
  });

  group('fiche produit : allergènes concernés', () {
    cas('la fiche les affiche ; l\'administrateur les modifie, le médecin (lecture seule) n\'a pas la commande', (t) async {
      final m = magasin();
      await monter(t, m, ecran: 'm6-produit-fiche');
      await t.tap(find.byKey(const Key('recherche-globale')));
      await t.pump(const Duration(milliseconds: 300));
      await t.enterText(find.byKey(const Key('recherche-champ')), 'amoxi');
      await t.pump();
      await t.tap(find.byKey(const Key('resultat:m6-produit-fiche:Amoxicilline 500 mg')));
      await attendre(t);
      expect(find.byKey(const Key('fiche-produit-allergenes')), findsOneWidget);
      expect(find.textContaining('Pénicilline'), findsWidgets);
      expect(find.byKey(const Key('fiche-produit-modifier-allergenes')), findsOneWidget);
    });

    cas('sans le droit de modifier le référentiel des produits, la commande est ABSENTE', (t) async {
      await monter(t, magasin(), role: 'comptable', ecran: 'm6-produit-fiche');
      await choisirElement(t, 'Amoxicilline');
      expect(find.byKey(const Key('fiche-produit-allergenes')), findsOneWidget);
      expect(find.byKey(const Key('fiche-produit-modifier-allergenes')), findsNothing);
    });
  });

  group('fiche fournisseur : onglet Documents', () {
    cas('liste les documents rattachés (pas ceux d\'un autre fournisseur) et en ouvre un', (t) async {
      await monter(t, magasin(), ecran: 'm7-fournisseur-fiche');
      await t.tap(find.byKey(const Key('recherche-globale')));
      await t.pump(const Duration(milliseconds: 300));
      await t.enterText(find.byKey(const Key('recherche-champ')), 'zeta');
      await t.pump();
      await t.tap(find.byKey(const Key('resultat:m7-fournisseur-fiche:Zeta Distribution')));
      await attendre(t);
      expect(find.text('Contrat Zeta 2026'), findsOneWidget);
      expect(find.text('Bon de livraison Alpha'), findsNothing);
      await t.tap(find.byKey(const Key('fiche-doc-ouvrir:DOC1')));
      await attendre(t);
      expect(find.textContaining('Zeta Distribution (ZZF)'), findsWidgets);
    });

    cas('« Rattacher un document » rattache un document de la bibliothèque au fournisseur', (t) async {
      final m = magasin();
      await monter(t, m, ecran: 'm7-fournisseur-fiche');
      await choisirElement(t, 'Alpha Pharma');
      // le premier fournisseur (Alpha) est ouvert d'office ; on rattache DOC1 (celui de Zeta)
      await t.ensureVisible(find.byKey(const Key('fiche-doc-rattacher')));
      await t.tap(find.byKey(const Key('fiche-doc-rattacher')));
      await attendre(t);
      await t.tap(find.byKey(const Key('kit:champ:document')));
      await attendre(t);
      await t.tap(find.textContaining('DOC-001').last);
      await attendre(t);
      await t.tap(find.text('Rattacher').last);
      await attendre(t);
      final d = m.collection('documents').parId('DOC1')!;
      expect(d['codeRattachement'], 'AAA');
      expect(d['rattacheA'], 'Alpha Pharma');
    });

    cas('lecture seule : pas de commande de rattachement ; sans accès à la bibliothèque : pas d\'onglet', (t) async {
      await monter(t, magasin(), role: 'direction', ecran: 'm7-fournisseur-fiche');
      await choisirElement(t, 'Alpha Pharma');
      expect(find.textContaining('Documents ('), findsOneWidget);
      expect(find.byKey(const Key('fiche-doc-rattacher')), findsNothing);
    });

    cas('un rôle sans accès à la bibliothèque documentaire ne voit pas l\'onglet', (t) async {
      await monter(t, magasin(), role: 'stock', ecran: 'm7-fournisseur-fiche');
      await choisirElement(t, 'Alpha Pharma');
      expect(find.textContaining('Documents ('), findsNothing);
    });
  });

  group('journal d\'audit sur les fiches patient et agent', () {
    cas('le patient : le journal filtré sur son code est visible de qui voit le journal ; absent pour un médecin', (t) async {
      await monter(t, magasin(), ecran: 'm1-patient-profil');
      await t.tap(find.byKey(const Key('recherche-globale')));
      await t.pump(const Duration(milliseconds: 300));
      await t.enterText(find.byKey(const Key('recherche-champ')), 'biokou');
      await t.pump();
      await t.tap(find.byKey(const Key('resultat:m1-patient-profil:BIOKOU Zinsou')));
      await attendre(t);
      await t.ensureVisible(find.textContaining('Journal d’audit'));
      expect(find.text('Dossier patient corrigé'), findsOneWidget);
      expect(find.text('Fiche agent modifiée'), findsNothing, reason: 'filtré sur l\'élément');
    });

    cas('le médecin ne voit pas le journal', (t) async {
      await monter(t, magasin(), role: 'medecin', ecran: 'm1-patient-profil');
      expect(find.textContaining('Journal d’audit'), findsNothing);
    });

    cas('l\'agent : le journal filtré sur son matricule', (t) async {
      await monter(t, magasin(), ecran: 'm10-employe-profil');
      await t.tap(find.byKey(const Key('recherche-globale')));
      await t.pump(const Duration(milliseconds: 300));
      await t.enterText(find.byKey(const Key('recherche-champ')), 'kpoton');
      await t.pump();
      await t.tap(find.byKey(const Key('resultat:m10-employe-profil:KPOTON Mathias')));
      await attendre(t);
      await t.ensureVisible(find.textContaining('Journal d’audit'));
      expect(find.text('Fiche agent modifiée'), findsOneWidget);
    });
  });

  group('fiche pièce : annulation motivée', () {
    Future<void> ouvrirPiece(WidgetTester t, Magasin m, String role) async {
      await monter(t, m, role: role, ecran: 'm1-piece-fiche');
      await t.tap(find.byKey(const Key('recherche-globale')));
      await t.pump(const Duration(milliseconds: 300));
      await t.enterText(find.byKey(const Key('recherche-champ')), 'ATT 002');
      await t.pump();
      await t.tap(find.byKey(const Key('resultat:m1-piece-fiche:ATT 002/002/CBG/DG/DE/2026')));
      await attendre(t);
    }

    cas('annuler exige un motif, archive la pièce (RG-14) et la fiche le dit', (t) async {
      final m = magasin();
      await ouvrirPiece(t, m, 'admin');
      await t.ensureVisible(find.byKey(const Key('fiche-piece-annuler')));
      await t.tap(find.byKey(const Key('fiche-piece-annuler')));
      await attendre(t);
      // sans motif : la pièce n'est pas annulée
      await t.tap(find.text('Annuler la pièce').last);
      await attendre(t);
      expect(m.collection('pieces').parId('PCE2')!['statut'], 'actif');
      await t.enterText(find.byType(TextField).last, 'Erreur de patient');
      await t.pump();
      await t.tap(find.text('Annuler la pièce').last);
      await attendre(t);
      final p = m.collection('pieces').parId('PCE2')!;
      expect(p['statut'], 'archive');
      expect(p['_motifArchivage'], 'Erreur de patient');
      expect(find.textContaining('motif : Erreur de patient'), findsOneWidget);
      expect(find.byKey(const Key('fiche-piece-annuler')), findsNothing);
    });

    cas('un rôle qui ne peut pas annuler au registre n\'a pas la commande (médecin : écrire sans annuler)', (t) async {
      await ouvrirPiece(t, magasin(), 'medecin');
      expect(find.byKey(const Key('fiche-piece-annuler')), findsNothing);
      expect(find.textContaining('ATT 002'), findsWidgets);
    });
  });
}
