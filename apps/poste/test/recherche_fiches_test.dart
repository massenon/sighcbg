// LA RECHERCHE OUVRE LA FICHE (Direction, 23/11/2026) : pour chacun des neuf types, la recherche globale retrouve l'élément et le résultat ouvre SA fiche PAR IDENTIFIANT (pas une liste filtrée).
// Un résultat n'est proposé que si le rôle voit l'écran de la fiche cible (RG-13) ; Entrée ouvre le premier résultat ; « Patients : … » filtre par type.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/core/config_poste.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/main.dart';
import 'package:sigh_poste/shell/contexte_ecran.dart';
import 'package:sigh_poste/shell/recherche_globale.dart';

import 'aide_polices.dart';

final donnees = DonneesNavigation.depuisDossier();
final auj = DateTime(2026, 11, 23, 10);

typedef M = Map<String, Object?>;

/// Un magasin avec DEUX éléments de chaque type : la fiche ouverte doit être celle de l'identifiant demandé (le second), pas la première de la liste.
Magasin magasin() => Magasin({
      'audit': [
        {'id': 'LOG00001', 'dateHeure': '2026-11-20T09:00:00.000Z', 'utilisateur': 'ZIME Nadège', 'action': 'Fiche fournisseur modifiée', 'module': 'M7', 'entite': 'Fournisseur', 'reference': 'ZZF', 'statut': 'actif'},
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
      'facturesFournisseurs': [
        {'id': 'FF0001', 'reference': 'FF-2026-0001', 'numeroFournisseur': 'FA-AAA-1', 'fournisseur': 'AAA', 'fournisseurNom': 'Alpha Pharma', 'date': '2026-08-12', 'montantFacture': 1000, 'statutPaiement': 'payee', 'statut': 'actif'},
        {'id': 'FF0002', 'reference': 'FF-2026-0002', 'numeroFournisseur': 'FA-ZZF-9', 'fournisseur': 'ZZF', 'fournisseurNom': 'Zeta Distribution', 'date': '2026-09-12', 'montantFacture': 2500, 'statutPaiement': 'impayee', 'statut': 'actif'},
      ],
      'assureurs': [
        {'id': 'ASS01', 'code': 'AFR', 'nom': 'AFRICAINE DES ASSURANCES', 'convention': 'Aucune', 'statut': 'actif'},
        {'id': 'ASS02', 'code': 'NSIA', 'nom': 'NSIA ASSURANCE', 'convention': 'Signée', 'statut': 'actif'},
      ],
      'souscripteurs': const <M>[],
      'garanties': const <M>[],
      'facturesMere': const <M>[],
      'factures': [
        {'id': 'FAC1', 'numero': 'FN-2026-00001', 'patient': 'AGORO Awa', 'patientId': 'P1', 'patientCode': 'CBG/1/26', 'date': '2026-11-01', 'montantTTC': 1500, 'montantHT': 1500, 'statutPaiement': 'soldee', 'lignes': <M>[], 'statut': 'actif'},
        {'id': 'FAC2', 'numero': 'FN-2026-00002', 'patient': 'BIOKOU Zinsou', 'patientId': 'P2', 'patientCode': 'CBG/2/26', 'date': '2026-11-02', 'montantTTC': 4200, 'montantHT': 4200, 'statutPaiement': 'impayee', 'reliquat': 4200, 'lignes': <M>[], 'statut': 'actif'},
      ],
      'avoirs': const <M>[],
      'produits': [
        {'id': 'PRD1', 'code': 'MED-001', 'designation': 'Paracétamol 500 mg', 'unite': 'Comprimé', 'stock': 100, 'prixAchat': 25, 'statut': 'actif'},
        {'id': 'PRD2', 'code': 'MED-002', 'designation': 'Amoxicilline 500 mg', 'unite': 'Gélule', 'stock': 40, 'prixAchat': 60, 'statut': 'actif'},
      ],
      'lots': const <M>[],
      'mouvements': const <M>[],
      'tarifs': [
        {'id': 'T1', 'code': 'CONS-GEN', 'libelle': 'Consultation généraliste', 'famille': 'CONSULTATION', 'codeActe': 'MG01', 'secteur': 'Médecine générale', 'statut': 'actif'},
        {'id': 'T2', 'code': 'PANS-01', 'libelle': 'Pansement simple', 'famille': 'SOINS', 'codeActe': 'SO01', 'secteur': 'Soins', 'statut': 'actif'},
      ],
      'versionsTarif': [
        {'id': 'V1', 'code': 'PANS-01', 'version': 1, 'dateEffet': '2026-08-01', 'statut': 'valide', 'etatNonAssure': 'montant', 'prixNonAssure': 1000, 'etatAssure': 'unique'},
      ],
      'pieces': [
        {'id': 'PCE1', 'reference': 'CMA 001/001/CBG/DG/DE/2026', 'sigle': 'CMA', 'libelle': 'Certificat médical d’aptitude', 'patientId': 'P1', 'patient': 'AGORO Awa', 'patientCode': 'CBG/1/26', 'medecin': 'IDOHOU Abraham', 'dateDelivrance': '2026-08-05', 'statut': 'actif'},
        {'id': 'PCE2', 'reference': 'ATT 002/002/CBG/DG/DE/2026', 'sigle': 'ATT', 'libelle': 'Attestation de présence', 'patientId': 'P2', 'patient': 'BIOKOU Zinsou', 'patientCode': 'CBG/2/26', 'medecin': 'IDOHOU Abraham', 'dateDelivrance': '2026-09-05', 'statut': 'actif'},
      ],
      'demandesAnalyses': [
        {'id': 'DEM1', 'reference': 'LAB-00001', 'patientId': 'P1', 'patient': 'AGORO Awa', 'patientCode': 'CBG/1/26', 'analyseCode': 'L09', 'analyse': 'CREATININE', 'dateHeure': '2026-08-06T11:30:00.000Z', 'etatAnalyse': 'valide', 'resultat': 'Créatinine 8.7 mg/l', 'statut': 'actif'},
        {'id': 'DEM2', 'reference': 'LAB-00002', 'patientId': 'P2', 'patient': 'BIOKOU Zinsou', 'patientCode': 'CBG/2/26', 'analyseCode': 'L10', 'analyse': 'GLYCEMIE', 'dateHeure': '2026-09-06T11:30:00.000Z', 'etatAnalyse': 'valide', 'resultat': 'Glycémie 0.9 g/l', 'statut': 'actif'},
      ],
    }, 'POSTE');

Future<void> monter(WidgetTester t, Magasin m, {String role = 'admin', String ecran = 'm1-patients'}) async {
  t.view.physicalSize = const Size(1600, 1400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  await t.pumpWidget(SighPoste(key: UniqueKey(), donnees: donnees, config: ConfigPoste(mode: ModePoste.fileul, role: role), ecranInitial: ecran, magasin: m, horloge: () => auj));
  for (var i = 0; i < 5; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Future<void> chercher(WidgetTester t, String q) async {
  await t.tap(find.byKey(const Key('recherche-globale')));
  await t.pump(const Duration(milliseconds: 300));
  await t.enterText(find.byKey(const Key('recherche-champ')), q);
  await t.pump();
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

  // Pour chaque type : (requête, écran de la fiche, clé du résultat, texte que la fiche de CET élément montre et que l'autre élément ne montre pas).
  final cas9 = <(String, String, String, String, String)>[
    ('patient', 'biokou', 'm1-patient-profil', 'resultat:m1-patient-profil:BIOKOU Zinsou', 'CBG/2/26'),
    ('facture patient', 'FN-2026-00002', 'm8-facture-fiche', 'resultat:m8-facture-fiche:FN-2026-00002', 'BIOKOU Zinsou'),
    ('facture fournisseur', 'FF-2026-0002', 'm7-facture-fournisseur-fiche', 'resultat:m7-facture-fournisseur-fiche:FF-2026-0002', 'FA-ZZF-9'),
    ('fournisseur', 'zeta', 'm7-fournisseur-fiche', 'resultat:m7-fournisseur-fiche:Zeta Distribution', 'Parakou'),
    ('compagnie', 'nsia', 'm9-compagnie-fiche', 'resultat:m9-compagnie-fiche:NSIA ASSURANCE', 'NSIA'),
    ('personnel', 'kpoton', 'm10-employe-profil', 'resultat:m10-employe-profil:KPOTON Mathias', 'Comptable'),
    ('produit', 'amoxi', 'm6-produit-fiche', 'resultat:m6-produit-fiche:Amoxicilline 500 mg', 'MED-002'),
    ('acte', 'pansement', 'cfg-acte-fiche', 'resultat:cfg-acte-fiche:Pansement simple', 'PANS-01'),
    ('certificat', 'ATT 002', 'm1-piece-fiche', 'resultat:m1-piece-fiche:ATT 002/002/CBG/DG/DE/2026', 'Attestation de présence'),
    ('résultat de laboratoire', 'LAB-00002', 'm5-resultat-fiche', 'resultat:m5-resultat-fiche:LAB-00002', 'GLYCEMIE'),
  ];

  group('recherche → fiche, par identifiant (admin)', () {
    for (final c in cas9) {
      cas('${c.$1} : « ${c.$2} » ouvre ${c.$3} sur le BON élément', (t) async {
        await monter(t, magasin());
        await chercher(t, c.$2);
        final res = find.byKey(Key(c.$4));
        expect(res, findsOneWidget, reason: '« ${c.$2} » doit être indexé');
        await t.tap(res);
        for (var i = 0; i < 6; i++) {
          await t.pump(const Duration(milliseconds: 150));
        }
        expect(ecranCourant(), c.$3);
        expect(find.textContaining(c.$5), findsWidgets, reason: 'la fiche de l\'élément demandé (le second), pas la première de la liste');
      });
    }
  });

  group('pastille, filtre de type, Entrée', () {
    cas('le résultat porte la pastille de son type et son sous-titre utile', (t) async {
      await monter(t, magasin());
      await chercher(t, 'FN-2026-00002');
      expect(find.byKey(const Key('pastille:facture')), findsOneWidget);
      expect(find.textContaining('BIOKOU Zinsou · 4'), findsOneWidget, reason: 'facture : patient · montant · règlement');
      expect(find.textContaining('impayée'), findsOneWidget);
    });

    cas('« Fournisseurs : zeta » ne cherche que les fournisseurs ; la puce pose le filtre', (t) async {
      await monter(t, magasin());
      await chercher(t, 'Fournisseurs : zeta');
      expect(find.byKey(const Key('resultat:m7-fournisseur-fiche:Zeta Distribution')), findsOneWidget);
      expect(find.byKey(const Key('resultat:m7-factures-fournisseurs:Factures fournisseurs')), findsNothing, reason: 'le filtre ne cherche que les fiches du type');
      expect(find.byKey(const Key('pastille:facture')), findsNothing);
      await t.tap(find.byKey(const Key('recherche-type:patient')));
      await t.pump();
      expect(find.byKey(const Key('resultat:m7-fournisseur-fiche:Zeta Distribution')), findsNothing);
    });

    cas('Entrée ouvre le premier résultat', (t) async {
      await monter(t, magasin());
      await chercher(t, 'biokou');
      await t.testTextInput.receiveAction(TextInputAction.done);
      for (var i = 0; i < 6; i++) {
        await t.pump(const Duration(milliseconds: 150));
      }
      expect(ecranCourant(), 'm1-patient-profil');
      expect(find.textContaining('CBG/2/26'), findsWidgets);
    });

    cas('une fiche déjà ouverte reçoit la recherche suivante sans se refermer', (t) async {
      await monter(t, magasin(), ecran: 'm7-fournisseur-fiche');
      expect(find.textContaining('Alpha Pharma'), findsWidgets);
      await chercher(t, 'zeta');
      await t.tap(find.byKey(const Key('resultat:m7-fournisseur-fiche:Zeta Distribution')));
      for (var i = 0; i < 6; i++) {
        await t.pump(const Duration(milliseconds: 150));
      }
      expect(find.textContaining('Parakou'), findsWidgets);
    });
  });

  group('droits : une entrée n\'est proposée que si le rôle voit l\'écran de la fiche (RG-13)', () {
    cas('la réception ne trouve ni facture fournisseur, ni résultat de laboratoire, ni produit', (t) async {
      await monter(t, magasin(), role: 'reception');
      var premiere = true;
      for (final (q, cle) in [
        ('FF-2026-0002', 'resultat:m7-facture-fournisseur-fiche:FF-2026-0002'),
        ('LAB-00002', 'resultat:m5-resultat-fiche:LAB-00002'),
        ('amoxi', 'resultat:m6-produit-fiche:Amoxicilline 500 mg'),
      ]) {
        if (premiere) {
          await chercher(t, q);
          premiere = false;
        } else {
          await t.enterText(find.byKey(const Key('recherche-champ')), q);
          await t.pump();
        }
        expect(find.byKey(Key(cle)), findsNothing, reason: '$q : la réception ne voit pas cet écran');
        expect(find.byKey(const Key('recherche-aucun')), findsOneWidget);
      }
    });

    test('les écrans de fiche ajoutés suivent les droits de lecture de leur écran de liste, rôle par rôle', () {
      final nav = donnees;
      for (final e in DonneesNavigation.ecransAjoutes.entries) {
        if (!e.key.endsWith('-fiche')) continue;
        expect(nav.manifeste.ecran(e.key), isNotNull, reason: e.key);
        for (final r in nav.matrice.rolesBruts.map((x) => '${x['id']}')) {
          expect(nav.matrice.peutVoir(r, e.key), nav.matrice.peutVoir(r, e.value), reason: '${e.key} / $r');
        }
      }
    });

    test('rechercheGlobale (fiches) : le filtre par droit est celui de l\'écran de la fiche', () {
      final m = magasin();
      final nav = donnees.aChaud(m);
      final admin = rechercheGlobale(requete: 'LAB-00002', role: 'admin', nav: nav, magasin: m, fiches: true);
      expect(admin.any((g) => g.groupe == TypeFiche.resultat.pluriel), isTrue);
      final reception = rechercheGlobale(requete: 'LAB-00002', role: 'reception', nav: nav, magasin: m, fiches: true);
      expect(reception.any((g) => g.groupe == TypeFiche.resultat.pluriel), isFalse);
    });
  });
}
