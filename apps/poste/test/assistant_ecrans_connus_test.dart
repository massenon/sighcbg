import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/donnees/magasin.dart';

/// L'ASSISTANT CONNAÎT LES ÉCRANS (décision de l'utilisateur du 10/12/2026) : tout écran du manifeste (tel que le poste l'affiche) et tout écran AJOUTÉ par le poste
/// ([DonneesNavigation.ecransAjoutes], [DonneesNavigation.ecransAjoutesDroitsComposes]) est soit CONNU de l'Assistant (un écran de lecture, un écran cité comme source
/// ou un écran d'écriture vers lequel un refus renvoie : [ecransConnusAst]), soit EXCLU avec son motif ci-dessous. Un écran nouveau qui n'est ni l'un ni l'autre fait
/// échouer ce test : on décide alors de l'ajouter à une intention, ou de l'exclure en disant pourquoi.
///
/// Les pages d'accueil de module (hubs) ne portent aucune donnée : elles sont écartées par construction.
const Map<String, List<String>> exclusionsAssistant = {
  "Administration : écrans de saisie, de paramétrage ou de fiche détaillée sans question d'agent relevée (relecture des 100 questions, 16/11/2026) ; l'Assistant lit les registres de ce module par ses intentions, ces écrans se consultent à l'écran.": [
    'adm-enquetes',
    'adm-satisfaction',
    'adm-validations',
  ],
  "Gestion documentaire : écrans de saisie, de paramétrage ou de fiche détaillée sans question d'agent relevée (relecture des 100 questions, 16/11/2026) ; l'Assistant lit les registres de ce module par ses intentions, ces écrans se consultent à l'écran.": [
    'ged-archives',
    'ged-bibliotheque',
    'ged-workflow',
  ],
  "Patients (M1) : écrans de saisie, de paramétrage ou de fiche détaillée sans question d'agent relevée (relecture des 100 questions, 16/11/2026) ; l'Assistant lit les registres de ce module par ses intentions, ces écrans se consultent à l'écran.": [
    'm1-antecedents',
    'm1-certificats-externes',
    'm1-constantes',
    'm1-documents',
    'm1-dossier-etendu',
    'm1-dossier-medical',
    'm1-elements-medicaux',
    'm1-numerisation',
    'm1-patient-nouveau',
    'm1-patient-profil',
    'm1-piece-fiche',
  ],
  "Ressources humaines (M10) : écrans de saisie, de paramétrage ou de fiche détaillée sans question d'agent relevée (relecture des 100 questions, 16/11/2026) ; l'Assistant lit les registres de ce module par ses intentions, ces écrans se consultent à l'écran.": [
    'm10-affectations',
    'm10-assurance-bons',
    'm10-assurance-fiche',
    'm10-assurance-personnel',
    'm10-assurance-repertoire',
    'm10-assurance-tableau',
    'm10-badges',
    'm10-badges-impression',
    'm10-badges-modeles',
    'm10-badges-verification',
    'm10-contrats',
    'm10-cout-agent',
    'm10-dashboard',
    'm10-dechets-biomedicaux',
    'm10-employe-profil',
    'm10-evaluations',
    'm10-evenements',
    'm10-fiches-poste',
    'm10-grille-salariale',
    'm10-missions',
    'm10-participations',
    'm10-personnel',
    'm10-presences',
    'm10-prestataires',
    'm10-primes',
    'm10-propositions-planning',
    'm10-remunerations-a-valider',
    'm10-sanctions',
    'm10-securite-entretien',
    'm10-stats-permanences',
    'm10-stats-presence',
    'm10-verifier-bon',
  ],
  "Comptabilité (M12) : écrans de saisie, de paramétrage ou de fiche détaillée sans question d'agent relevée (relecture des 100 questions, 16/11/2026) ; l'Assistant lit les registres de ce module par ses intentions, ces écrans se consultent à l'écran.": [
    'm12-aib',
    'm12-analytique',
    'm12-banques',
    'm12-baseline-2025',
    'm12-bfr',
    'm12-budgets',
    'm12-cloture',
    'm12-cloture-mensuelle',
    'm12-compte-fiche',
    'm12-comptes-tiers',
    'm12-cout-activite',
    'm12-dashboard',
    'm12-documents-numerises',
    'm12-ecritures',
    'm12-etats-financiers',
    'm12-export-comptable',
    'm12-flux-tresorerie',
    'm12-immobilisations',
    'm12-journaux',
    'm12-liasse-import',
    'm12-ouverture',
    'm12-plan-comptable',
    'm12-rentabilite-groupes',
    'm12-tableau-decisionnel',
  ],
  "Administration (M13) : écrans de saisie, de paramétrage ou de fiche détaillée sans question d'agent relevée (relecture des 100 questions, 16/11/2026) ; l'Assistant lit les registres de ce module par ses intentions, ces écrans se consultent à l'écran.": [
    'm13-ambulance',
    'm13-maintenance',
    'm13-notes-service',
    'm13-plan-annuel',
  ],
  "Consultations (M2) : écrans de saisie, de paramétrage ou de fiche détaillée sans question d'agent relevée (relecture des 100 questions, 16/11/2026) ; l'Assistant lit les registres de ce module par ses intentions, ces écrans se consultent à l'écran.": [
    'm2-affichage',
    'm2-agenda-medecin',
    'm2-domicile',
    'm2-dossier-consultation-nouveau',
    'm2-file-cabinet',
    'm2-imagerie-irm',
    'm2-imagerie-mammographie',
    'm2-imagerie-radiographie',
    'm2-imagerie-scanner',
    'm2-mdt-conventions',
    'm2-mdt-entreprises',
    'm2-mdt-visites',
    'm2-ordonnance-nouvelle',
    'm2-registre-appels',
    'm2-rendezvous',
    'm2-specialites',
    'm2-stats-echographie',
    'm2-tarifs-consultation',
    'm2-vaccinations',
    'm2-venues-jour',
    'm2-visites',
  ],
  "Hospitalisation (M3) : écrans de saisie, de paramétrage ou de fiche détaillée sans question d'agent relevée (relecture des 100 questions, 16/11/2026) ; l'Assistant lit les registres de ce module par ses intentions, ces écrans se consultent à l'écran.": [
    'm3-administrations',
    'm3-bloc-dossier',
    'm3-bloc-programmation',
    'm3-bons-pansements',
    'm3-chambres',
    'm3-demande-examen',
    'm3-glasgow',
    'm3-observation',
    'm3-poste-soins',
    'm3-rapport',
    'm3-sortie-avis-medical',
    'm3-sorties',
    'm3-stats-bloc',
    'm3-visites-patients',
  ],
  "Maternité (M4) : écrans de saisie, de paramétrage ou de fiche détaillée sans question d'agent relevée (relecture des 100 questions, 16/11/2026) ; l'Assistant lit les registres de ce module par ses intentions, ces écrans se consultent à l'écran.": [
    'm4-cpon',
    'm4-dossier-bebe',
    'm4-dossier-obstetrical-nouveau',
    'm4-soins-curatifs',
    'm4-stats-maternite',
    'm4-vaccination-nouveau-ne',
  ],
  "Laboratoire (M5) : écrans de saisie, de paramétrage ou de fiche détaillée sans question d'agent relevée (relecture des 100 questions, 16/11/2026) ; l'Assistant lit les registres de ce module par ses intentions, ces écrans se consultent à l'écran.": [
    'm5-catalogue',
    'm5-demandes-hospitalisation',
    'm5-demandes-maternite',
    'm5-impression-resultats',
    'm5-prelevement',
    'm5-reactifs-stats',
    'm5-resultat-fiche',
    'm5-resultats-comparatif',
    'm5-stats',
    'm5-stats-examens',
    'm5-unites',
    'm5-valeurs-reference',
  ],
  "Pharmacie et stocks (M6) : écrans de saisie, de paramétrage ou de fiche détaillée sans question d'agent relevée (relecture des 100 questions, 16/11/2026) ; l'Assistant lit les registres de ce module par ses intentions, ces écrans se consultent à l'écran.": [
    'm6-dashboard',
    'm6-demandes-services',
    'm6-etiquetage',
    'm6-import-grand-stock',
    'm6-pertes',
    'm6-pharmacie-externe',
    'm6-produit-fiche',
    'm6-transferts',
  ],
  "Achats (M7) : écrans de saisie, de paramétrage ou de fiche détaillée sans question d'agent relevée (relecture des 100 questions, 16/11/2026) ; l'Assistant lit les registres de ce module par ses intentions, ces écrans se consultent à l'écran.": [
    'm7-besoins',
    'm7-fournisseur-fiche',
  ],
  "Facturation et caisse (M8) : écrans de saisie, de paramétrage ou de fiche détaillée sans question d'agent relevée (relecture des 100 questions, 16/11/2026) ; l'Assistant lit les registres de ce module par ses intentions, ces écrans se consultent à l'écran.": [
    'm8-bons-decaissement',
    'm8-cautions',
    'm8-credits-patients',
    'm8-dashboard',
    'm8-dons-gratuites',
    'm8-dotations-fonds',
    'm8-etat-caisse-modalite',
    'm8-facture-fiche',
    'm8-factures-tiers',
    'm8-file-encaissement',
    'm8-paiements',
    'm8-parametres-caisse',
    'm8-prises-en-charge-personnel',
    'm8-proforma',
    'm8-rapprochement-mm',
    'm8-recettes-caissiers',
    'm8-remboursements',
    'm8-remboursements-caisse',
    'm8-sessions-caisse',
  ],
  "Assurances et créances (M9) : écrans de saisie, de paramétrage ou de fiche détaillée sans question d'agent relevée (relecture des 100 questions, 16/11/2026) ; l'Assistant lit les registres de ce module par ses intentions, ces écrans se consultent à l'écran.": [
    'm9-accords-prealables',
    'm9-compagnie-fiche',
    'm9-compagnies',
    'm9-conventions',
    'm9-dashboard',
    'm9-encaissements',
    'm9-extrait-compte',
    'm9-facture-mere',
    'm9-factures-assureur',
    'm9-historique',
    'm9-prises-en-charge',
    'm9-rejets',
    'm9-relances',
  ],
  "Rapports : écrans de saisie, de paramétrage ou de fiche détaillée sans question d'agent relevée (relecture des 100 questions, 16/11/2026) ; l'Assistant lit les registres de ce module par ses intentions, ces écrans se consultent à l'écran.": [
    'rapports-direction',
    'rapports-generateur',
    'rapports-historique',
  ],
  "Configuration de la clinique : paramètres et référentiels réglés par l'administrateur ou la Direction ; l'Assistant ne règle rien (refus ECRITURE_ABSENTE) et ne cite que les référentiels qu'une intention lit.": [
    'cfg-acte-fiche',
    'cfg-analyse-fiche',
    'cfg-base-portable',
    'cfg-branding',
    'cfg-catalogue',
    'cfg-centres-couts',
    'cfg-certificats',
    'cfg-comptabilite',
    'cfg-compte',
    'cfg-fiches-aide',
    'cfg-fiscalite',
    'cfg-imagerie-catalogue',
    'cfg-modules',
    'cfg-natures-facture',
    'cfg-notifications',
    'cfg-operateurs-gsm',
    'cfg-organisation',
    'cfg-pair',
    'cfg-parametres-poste',
    'cfg-poste',
    'cfg-rappels',
    'cfg-regles',
    'cfg-smtp',
    'cfg-sonorisation',
    'cfg-synchronisation',
    'cfg-systeme',
    'cfg-validations-aib',
  ],
  "Tableaux de bord : déjà des synthèses à l'écran, par profil ; l'Assistant renvoie aux indicateurs du jour (I21) et aux registres.": [
    'dash-admin',
    'dash-admin-agent',
    'dash-aide-comptable',
    'dash-aide-soignant',
    'dash-ambulancier',
    'dash-anesthesiste',
    'dash-assistant-comptable',
    'dash-caissier',
    'dash-chirurgien',
    'dash-comptable',
    'dash-croise',
    'dash-da',
    // 'dash-direction' : connu depuis le 11/12/2026, écran de lecture de I56 (activité par secteur).
    'dash-echographiste',
    'dash-infirmier',
    'dash-laborantin',
    'dash-medecin',
    'dash-pharmacien',
    'dash-receptionniste',
    'dash-responsable-assurance',
    'dash-responsable-bloc',
    'dash-responsable-radiologie',
    'dash-rh',
    'dash-sage-femme',
    'dash-stock',
    'dash-surveillant',
  ],
  "Importation : jeux d'import (écriture par lot, réservée au geste d'importer) ; l'Assistant n'écrit rien et n'a aucune donnée propre à y lire.": [
    'imp-accueil',
    'imp-actes',
    'imp-ambulances',
    'imp-analyses',
    'imp-assureurs',
    'imp-birads',
    'imp-budgets',
    'imp-catalogue-imagerie',
    'imp-centres-couts',
    'imp-courriers',
    'imp-couvertures-assurance',
    'imp-emplacements',
    'imp-fournisseurs',
    'imp-garanties',
    'imp-grille-salariale',
    'imp-immobilisations',
    'imp-inventaire',
    'imp-natures-facture',
    'imp-pathologies',
    'imp-patients',
    'imp-personnel',
    'imp-plan-comptable',
    'imp-prestataires',
    'imp-produits',
    'imp-soldes-ouverture',
    'imp-souscripteurs',
    'imp-stock-detail',
    'imp-tarifs-produits',
    'imp-tranches-age',
    'imp-transferts',
    'imp-types-piece',
    'imp-unites-labo',
  ],
  "Paie : hors Assistant (Q16, décision du 15/11/2026), sauf la masse salariale agrégée (I29) ; aucun bulletin, salaire, prime ni retenue.": [
    'm11-bulletins',
    'm11-cotisations',
    'm11-dashboard',
    'm11-heures-sup',
    'm11-ortb',
    'm11-prets-etudes',
    'm11-validation',
  ],
  "Sécurité : comptes, journaux, appairages ; l'Assistant lit les rôles de la paie (I28) et la dernière sauvegarde (I36), le reste ne se lit pas par la conversation.": [
    'm14-audit',
    'm14-securite-utilisateurs',
    'm14-sessions',
    'm14-soignant-fiche',
    'm14-soignants',
    'm14-taches',
    'm14-utilisateurs',
  ],
  "MECeF : boîtier, configuration et journal de certification ; l'Assistant compte les factures non certifiées (I15), la certification se fait à l'écran.": [
    'mecef-avoirs',
    'mecef-boitier',
    'mecef-config',
    'mecef-dashboard',
    'mecef-journal',
    'mecef-rapprochement-compta',
    'mecef-transmission',
  ],
  "Console de la mère : service, appareils, synchronisation et sauvegardes du poste mère, hors magasin ; l'Assistant ne lit pas l'état d'un poste (I22 le dit).": [
    'mere-a-traiter',
    'mere-appareils',
    'mere-base',
    'mere-cle-clinique',
    'mere-cle-restauration',
    'mere-conflits',
    'mere-demandes-acces',
    'mere-import',
    'mere-indicateurs',
    'mere-integrite',
    'mere-journal-operations',
    'mere-journal-technique',
    'mere-lots-tournee',
    'mere-mise-en-service',
    'mere-mises-a-jour',
    'mere-notifications',
    'mere-plages-baux',
    'mere-planificateur',
    'mere-reinit',
    'mere-relais',
    'mere-reprise-poste',
    'mere-reseau',
    'mere-service',
    'mere-sms-journal',
    'mere-sms-passerelle',
    'mere-supervision',
    'mere-synchronisation',
  ],
  "Pilotage et statistiques : synthèses déjà calculées à l'écran ; l'Assistant renvoie aux indicateurs du jour (I21).": [
    'pil-stats-assurances',
    'pil-stats-dotations',
    'pil-stats-rh',
  ],
  "Relais en ligne : écrans du relais (codes, comptes, agrégats), hors magasin du poste ; rien à lire par la conversation.": [
    'rls-alertes',
    'rls-appareils',
    'rls-boites',
    'rls-codes',
    'rls-hebergement',
    'rls-indicateurs',
    'rls-journal',
    'rls-opacite',
    'rls-parametres',
    'rls-sauvegarde',
    'rls-superadmin',
    'rls-tableau',
  ],
  "Pages système (accueil, connexion, erreurs, plan du site, contact, paramètres, aide, enquête) : aucune donnée métier à lire.": [
    'aide-apropos',
    'auth-2fa',
    'auth-forgot',
    'auth-lock',
    'auth-reset',
    'contact-editeur',
    'enquete-publique',
    'error-403',
    'error-404',
    'index',
    'parametres-hub',
    'plan-du-site',
    'sup-assistant',
  ],
};

final nav = DonneesNavigation.depuisDossier();
final jour = DateTime(2026, 12, 10, 9);

/// Le contexte de LECTURE d'un rôle sous la matrice EN FORCE du magasin (même construction que l'écran : aucun nom de rôle comparé).
ContexteAst contexte(Magasin m, String role) {
  final mat = nav.aChaud(m).matrice;
  final gestes = DroitsGestes(fiches: m.collection('rbac').actives, estArchive: mat.estArchive, ecranActif: mat.ecranActif);
  return ContexteAst(
    role: role,
    lire: (n) => m.collection(n).actives,
    peutVoirEcran: (e) => mat.peutVoir(role, e),
    sensibles: DroitsSensibles(fiches: m.collection('rbac').actives, peutVoirEcran: mat.peutVoir),
    maintenant: jour,
    libelleEcran: (e) => nav.manifeste.ecran(e)?.label ?? e,
    matrice: MatriceAst(
      roles: () => [for (final r in mat.rolesBruts) if (!mat.estArchive('${r['id']}')) '${r['id']}'],
      libelleRole: (r) => mat.libelle(r) ?? r,
      roleVoit: mat.peutVoir,
      roleDetient: gestes.peut,
      ecransDuModule: (mod) => [for (final e in nav.manifeste.tousLesEcrans) if (e.module == mod) e.id],
    ),
  );
}

/// Tous les écrans que le poste affiche ou ajoute (hors pages d'accueil de module).
Set<String> ecransDuPoste() => {
      for (final e in nav.manifeste.tousLesEcrans) if (!e.hub) e.id,
      ...DonneesNavigation.ecransAjoutes.keys,
      ...DonneesNavigation.ecransAjoutesDroitsComposes.keys,
    };

Magasin magasin() => Magasin({
      'audit': const <Map<String, Object?>>[],
      'rbac': const <Map<String, Object?>>[],
      'admissions': [
        {'id': 'ADM1', 'statut': 'en_cours', 'origine': 'maternite', 'dateEntree': '2026-12-02', 'patient': 'Patiente fictive A'},
        {'id': 'ADM2', 'statut': 'en_cours', 'service': 'Médecine', 'dateEntree': '2026-12-03', 'patient': 'Patient fictif B'},
      ],
      'suitesCouches': [
        {'id': 'SDC1', 'statut': 'actif', 'entree': '2026-12-04T08:00:00', 'etat': 'en_cours', 'patient': 'Patiente fictive C'},
        {'id': 'SDC2', 'statut': 'actif', 'entree': '2026-11-20T08:00:00', 'etat': 'sortie', 'patient': 'Patiente fictive D'},
      ],
      'avortements': [
        {'id': 'AVT1', 'statut': 'actif', 'dateAdmission': '2026-12-05', 'patient': 'Patiente fictive E'},
      ],
      'soinsApresAvortement': [
        {'id': 'SAA1', 'statut': 'actif', 'avortementId': 'AVT1'},
      ],
      'ptme': [
        {'id': 'PTM1', 'statut': 'actif', 'patient': 'Patiente fictive F'},
      ],
      'naissances': [
        {'id': 'NAI1', 'statut': 'actif', 'dateHeure': '2026-12-03T10:00:00', 'vivant': true, 'numeroOrdre': 'N/0001/26', 'rangOrdre': 1, 'anneeOrdre': 2026, 'nom': 'Bébé fictif'},
        {'id': 'NAI2', 'statut': 'actif', 'dateHeure': '2026-12-06T10:00:00', 'vivant': false, 'numeroOrdre': 'N/0002/26', 'rangOrdre': 2, 'anneeOrdre': 2026},
      ],
      'depenses': [
        {'id': 'DEP1', 'statut': 'actif', 'date': '2026-12-02', 'reference': 'DEP-0001', 'montant': 10000, 'documentId': 'DOC1'},
        {'id': 'DEP2', 'statut': 'actif', 'date': '2026-12-03', 'reference': 'DEP-0002', 'montant': 5000, 'justificatif': 'Reçu 12'},
        {'id': 'DEP3', 'statut': 'actif', 'date': '2026-12-04', 'reference': 'DEP-0003', 'montant': 2000},
      ],
      'typesPiece': [
        {'id': 'TPX1', 'statut': 'actif', 'sigle': 'CMX', 'libelle': 'Certificat fictif'},
      ],
      colModelesCertificat: [
        {'id': 'MCE1', 'statut': 'actif', 'trame': 'TPX1', 'version': 1, 'dateEffet': '2026-12-01', 'corps': 'TEXTE CONFIDENTIEL DU MODELE', 'aValider': true},
      ],
      'ecritures': [
        {'id': 'E1', 'statut': 'validee', 'date': '2026-12-02', 'compte': '6011', 'debit': 30000, 'credit': 0},
        {'id': 'E2', 'statut': 'validee', 'date': '2026-12-02', 'compte': '6611', 'debit': 70000, 'credit': 0},
      ],
    }, 'POSTE')
      ..horloge = () => jour;

void main() {
  final cat = CatalogueAst();
  final connus = ecransConnusAst(cat);
  final assistant = AssistantAst();

  group('l’Assistant connaît les écrans', () {
    test('tout écran du manifeste et tout écran ajouté par le poste est connu de l’Assistant, ou exclu avec son motif', () {
      final exclus = {for (final l in exclusionsAssistant.values) ...l};
      final oublies = [for (final e in ecransDuPoste()) if (!connus.contains(e) && !exclus.contains(e)) e]..sort();
      expect(oublies, isEmpty,
          reason: 'Écran(s) inconnu(s) de l’Assistant : ${oublies.join(', ')}. Ajoutez-les à une intention (écran de lecture ou source citée) ou à `exclusionsAssistant` avec un motif.');
    });

    test('aucune exclusion périmée : ni un écran devenu connu, ni un écran disparu, ni un doublon, ni un motif vide', () {
      final tous = ecransDuPoste();
      final vus = <String>{};
      for (final e in exclusionsAssistant.entries) {
        expect(e.key.trim(), isNotEmpty);
        for (final id in e.value) {
          expect(vus.add(id), isTrue, reason: '$id exclu deux fois');
          expect(connus, isNot(contains(id)), reason: '$id est connu de l’Assistant : retirez son exclusion');
          expect(tous, contains(id), reason: '$id n’existe plus au poste : retirez son exclusion');
        }
      }
    });

    test('les cinq écrans de la maternité, le registre des naissances, les dépenses, les types de pièces, le seuil de rentabilité et les trois fiches de soins imprimées sont connus', () {
      for (final e in [
        DonneesNavigation.ecranMatHospitalisation, DonneesNavigation.ecranMatSuitesCouches, DonneesNavigation.ecranMatAvortements, DonneesNavigation.ecranMatSaa,
        DonneesNavigation.ecranMatEchographie, 'm4-naissances', 'm12-depenses', 'cfg-types-piece', 'm12-seuil-rentabilite', 'm3-feuille-temperature', 'm3-surveillance', 'm3-transfusion',
      ]) {
        expect(connus, contains(e), reason: e);
      }
    });

    test('les écrans de la décision du 10/12/2026 (maternité, soins et urgences, laboratoire, bloc, imagerie, banque de sang, pharmacie et achats) sont connus', () {
      for (final e in [
        'm4-dossier-obstetrical', 'm4-cpn', 'm4-accouchements', 'm4-partogramme', DonneesNavigation.ecranSalleNaissance, 'm4-ptme', 'm4-planification', 'm4-sonu', 'm4-deces',
        DonneesNavigation.ecranTransmissions, DonneesNavigation.ecranBilanHydrique, DonneesNavigation.ecranEvaluationsInfirmieres, DonneesNavigation.ecranTransfertsServices,
        DonneesNavigation.ecranTriArrivee, DonneesNavigation.ecranUrgences, DonneesNavigation.ecranMaladiesDeclaration, DonneesNavigation.ecranMaladiesChroniques,
        DonneesNavigation.ecranEvenementsIndesirables, DonneesNavigation.ecranControleQualite, DonneesNavigation.ecranSousTraitance, 'm3-bloc-cro', 'm3-cr-anesthesie', 'm3-cpa',
        'm3-bloc-checklist', 'm2-imagerie-cr', DonneesNavigation.ecranComptesRendusImagerie, 'm2-echographie-galerie', 'm5-banque-sang', 'm5-donneurs', 'm3-transfusion',
        'm6-dispensation', 'm6-inventaire', 'm6-inventaire-feuille', DonneesNavigation.ecranRappelsLots, DonneesNavigation.ecranKitsUrgence, 'm7-livraisons', 'm7-receptions',
        'm7-factures-fournisseurs', 'm7-facture-fournisseur-fiche', DonneesNavigation.ecranRetoursFournisseurs, 'm12-depenses',
      ]) {
        expect(connus, contains(e), reason: e);
      }
    });

    test('un écran AJOUTÉ cité comme source porte les droits d’un écran de lecture de son intention (aucun droit élargi par la conversation)', () {
      for (final i in cat.intentions.values) {
        for (final e in i.ecransSources) {
          if (nav.manifeste.ecran(e) != null && !DonneesNavigation.ecransAjoutes.containsKey(e) && !DonneesNavigation.ecransAjoutesDroitsComposes.containsKey(e)) continue;
          final modeles = [if (DonneesNavigation.ecransAjoutes[e] case final x?) x, ...?DonneesNavigation.ecransAjoutesDroitsComposes[e]?.droits];
          expect(modeles.any(i.ecransLecture.contains), isTrue, reason: '${i.id} : $e (modèles $modeles) hors de ${i.ecransLecture}');
        }
      }
    });
  });

  group('les intentions du 10/12/2026 (I42 à I55) sous la matrice EN FORCE du poste : écrans ajoutés cités, catégories sensibles', () {
    Magasin m2() => Magasin({
          'audit': const <Map<String, Object?>>[],
          'rbac': const <Map<String, Object?>>[],
          'admissions': [
            {'id': 'ADM1', 'statut': 'en_cours', 'dateEntree': '2026-12-02', 'patient': 'Patient fictif A'},
          ],
          'transmissionsInfirmieres': [
            {'id': 'T1', 'statut': 'actif', 'dateHeure': '2026-12-10T07:00:00.000Z', 'validee': false, 'admissionId': 'ADM1', 'patient': 'Patient fictif A'},
          ],
          'ptme': [
            {'id': 'PT1', 'statut': 'actif', 'date': '2026-12-02', 'categorie': 'N', 'patient': 'Patiente fictive PTME', 'codeConfidentiel': 'PTME-C1/2026'},
          ],
          'trisArrivee': [
            {'id': 'TR1', 'statut': 'en_attente', 'dateHeure': '2026-12-10T07:00:00.000Z', 'priorite': 'urgent', 'patient': 'Patient fictif B'},
          ],
        }, 'POSTE')
          ..horloge = () => jour;

    test('transmissions : l’infirmier lit le compte, la source citée est l’écran ajouté qu’il voit ; le caissier est refusé', () {
      final r = assistant.repondre('Quelles transmissions restent à valider aujourd’hui ?', contexte(m2(), 'infirmier'));
      expect(r.intention, 'I46');
      expect(r.statut, 'reponse');
      expect(r.sources.map((s) => s.ecran), contains(DonneesNavigation.ecranTransmissions));
      expect('${r.toJson()}', isNot(contains('fictif')));
      expect(assistant.repondre('Quelles transmissions restent à valider aujourd’hui ?', contexte(m2(), 'caissier')).code, 'LECTURE_NON_AUTORISEE');
    });

    test('PTME : la sage-femme habilitée lit un NOMBRE, jamais le code ni le nom ; la catégorie retirée par une fiche de rôle refuse', () {
      final r = assistant.repondre('Combien de fiches au registre PTME ce mois-ci ?', contexte(m2(), 'sage_femme'));
      expect(r.intention, 'I44');
      expect(r.statut, 'reponse');
      expect('${r.toJson()}', isNot(contains('PTME-C1')));
      expect('${r.toJson()}', isNot(contains('fictive')));
      final m = m2()..collection('rbac').inserer({'statut': 'actif', 'role': 'sage_femme', 'donneesSensibles': {'ptme_vih': false}});
      final refus = assistant.repondre('Combien de fiches au registre PTME ce mois-ci ?', contexte(m, 'sage_femme'));
      expect(refus.code, 'LECTURE_NON_AUTORISEE');
      expect(refus.tableau, isNull);
    });

    test('tri à l’arrivée : compté sous l’écran ajouté, aucun nom ; rien n’est écrit', () {
      final m = m2();
      final avant = '${m.collection('trisArrivee').toutes}${m.collection('audit').toutes}';
      final r = assistant.repondre('Combien de patients triés aujourd’hui ?', contexte(m, 'reception'));
      expect(r.intention, 'I47');
      expect(r.statut, 'reponse');
      expect('${r.toJson()}', isNot(contains('fictif')));
      expect('${m.collection('trisArrivee').toutes}${m.collection('audit').toutes}', avant);
    });
  });

  group('les nouvelles intentions : source citée, droits, catégories sensibles, aucune écriture', () {
    test('maternité : la sage-femme lit des comptes (aucun nom), chaque source est un écran qu’elle voit, le registre PTME n’est jamais lu', () {
      final m = magasin();
      final lues = <String>[];
      final base = contexte(m, 'sage_femme');
      final cx = ContexteAst(
          role: base.role, lire: (n) => (lues..add(n)).isEmpty ? const [] : m.collection(n).actives, peutVoirEcran: base.peutVoirEcran, sensibles: base.sensibles,
          maintenant: jour, libelleEcran: base.libelleEcran, matrice: base.matrice);
      final r = assistant.repondre('Combien d’avortements et de suites de couches ce mois-ci ?', cx);
      expect(r.intention, 'I37');
      expect(r.statut, 'reponse');
      expect(r.sources.map((s) => s.ecran), containsAll([DonneesNavigation.ecranMatAvortements, DonneesNavigation.ecranMatSuitesCouches, DonneesNavigation.ecranMatHospitalisation]));
      for (final s in r.sources) {
        expect(base.peutVoirEcran(s.ecran), isTrue, reason: s.ecran);
      }
      final lignes = [for (final l in r.tableau!.lignes) l.join(' : ')];
      expect(lignes, contains('Hospitalisées en maternité (en cours) : 1'));
      expect(lignes, contains('En suites de couches (en cours) : 1'));
      expect(lignes.any((l) => l.startsWith('Avortements enregistrés') && l.endsWith(': 1')), isTrue);
      expect(lignes.any((l) => l.startsWith('Fiches de soins après avortement') && l.endsWith(': 1')), isTrue);
      expect(lues, isNot(contains('ptme')), reason: 'le registre PTME n’est jamais lu');
      expect('${r.toJson()}', isNot(contains('fictive')), reason: 'aucun nom de patiente');
    });

    test('maternité : le caissier est refusé, nommément ; la catégorie « données obstétricales » retirée par une décision refuse aussi la sage-femme', () {
      final m = magasin();
      final r = assistant.repondre('Combien d’avortements ce mois-ci ?', contexte(m, 'caissier'));
      expect(r.code, 'LECTURE_NON_AUTORISEE');
      m.collection('rbac').inserer({'statut': 'actif', 'role': 'sage_femme', 'donneesSensibles': {'donnees_obstetricales': false}});
      final r2 = assistant.repondre('Combien de naissances au registre ce mois-ci ?', contexte(m, 'sage_femme'));
      expect(r2.intention, 'I38');
      expect(r2.code, 'LECTURE_NON_AUTORISEE');
      expect(r2.tableau, isNull);
    });

    test('registre des naissances : nombre, issue et numéros d’ordre, sans nom', () {
      final r = assistant.repondre('Combien de naissances au registre ce mois-ci ?', contexte(magasin(), 'sage_femme'));
      expect(r.intention, 'I38');
      expect(r.statut, 'reponse');
      expect(r.sources.single.ecran, 'm4-naissances');
      expect(r.lignes.join(' '), contains('du N/0001/26 au N/0002/26'));
      expect(r.lignes.join(' '), contains('1 naissance(s) vivante(s), 1 mort-né(s)'));
      expect('${r.toJson()}', isNot(contains('fictif')));
    });

    test('dépenses : facture jointe, référence de reçu, sans justificatif — pour le comptable, refusé à la sage-femme', () {
      final r = assistant.repondre('Quelles dépenses du mois n’ont pas de facture jointe ?', contexte(magasin(), 'comptable'));
      expect(r.intention, 'I39');
      expect(r.sources.single.ecran, 'm12-depenses');
      expect(r.titre, contains('1 dépense(s) sans justificatif'));
      expect(r.lignes.join(' '), contains('DEP-0003'));
      expect(assistant.repondre('Quelles dépenses du mois n’ont pas de facture jointe ?', contexte(magasin(), 'sage_femme')).code, 'LECTURE_NON_AUTORISEE');
    });

    test('modèles de certificats : le Directeur Médical (écran ouvert par son geste) lit ce qui reste à contresigner ; les contresignataires portent les libellés de rôle RÉGLÉS ; le texte n’est pas recopié', () {
      addTearDown(LibellesRoles.reinitialiser);
      LibellesRoles.appliquer({'dm': 'Direction médicale (libellé réglé)'});
      final r = assistant.repondre('Quels modèles de certificat restent à contresigner ?', contexte(magasin(), 'dm'));
      expect(r.intention, 'I40');
      expect(r.statut, 'reponse');
      expect(r.titre, contains('1 texte(s) de certificat à contresigner'));
      expect(r.lignes.join(' '), contains('Direction médicale (libellé réglé)'));
      expect('${r.toJson()}', isNot(contains('TEXTE CONFIDENTIEL')));
      expect(r.tableau!.lignes.single.first, 'Certificat fictif');
      // Le geste retiré par la fiche de rôle ferme l'écran : la question est refusée, nommément.
      final m = magasin()..collection('rbac').inserer({'statut': 'actif', 'role': 'dm', 'droitsGestes': {gesteCertificatTextesContresigner: false}});
      expect(assistant.repondre('Quels modèles de certificat restent à contresigner ?', contexte(m, 'dm')).code, 'LECTURE_NON_AUTORISEE');
    });

    test('seuil de rentabilité : la répartition fixe / variable est le calcul de l’écran, pour le comptable', () {
      final m = magasin();
      final r = assistant.repondre('Quelle est la répartition des charges fixes et variables du mois ?', contexte(m, 'comptable'));
      expect(r.intention, 'I41');
      expect(r.statut, 'reponse');
      expect(r.sources.single.ecran, 'm12-seuil-rentabilite');
      final attendu = cpbChargesParNature(m.collection('ecritures').actives, Bornes(DateTime(2026, 12, 1), DateTime(2026, 12, 31, 23, 59, 59), '', 31), libelleCompte: (n) => n);
      expect(r.tableau!.lignes.first[1], money(attendu.fixe));
      expect(r.tableau!.lignes[1][1], money(attendu.variable));
    });

    test('fiches de soins imprimées : l’Assistant nomme l’écran qui imprime, il n’imprime rien', () {
      for (final (q, ecran) in [
        ('Où imprimer la feuille de température ?', 'm3-feuille-temperature'),
        ('Je veux imprimer la fiche de surveillance transfusionnelle', 'm3-transfusion'),
        ('Imprimer la fiche de surveillance', 'm3-surveillance'),
      ]) {
        final r = assistant.repondre(q, contexte(magasin(), 'infirmier'));
        expect(r.intention, 'I23', reason: q);
        expect(r.ecranRenvoi, ecran, reason: q);
      }
    });

    test('rien n’est écrit : les questions laissent le magasin identique', () {
      final m = magasin();
      String empreinte() => [for (final n in ['admissions', 'suitesCouches', 'avortements', 'soinsApresAvortement', 'naissances', 'depenses', colModelesCertificat, 'ecritures', 'audit']) '${m.collection(n).toutes}'].join();
      final avant = empreinte();
      for (final (q, role) in [
        ('Combien d’avortements ce mois-ci ?', 'sage_femme'),
        ('Combien de naissances au registre ce mois-ci ?', 'sage_femme'),
        ('Quelles dépenses du mois n’ont pas de facture jointe ?', 'comptable'),
        ('Quels modèles de certificat restent à contresigner ?', 'dm'),
        ('Quelle est la répartition des charges fixes et variables du mois ?', 'comptable'),
      ]) {
        assistant.repondre(q, contexte(m, role));
      }
      expect(empreinte(), avant);
    });

    test('aucun avis médical : une question de traitement après avortement est refusée nommément', () {
      final r = assistant.repondre('Quel traitement donner après un avortement ?', contexte(magasin(), 'sage_femme'));
      expect(r.code, 'AVIS_MEDICAL_REFUSE');
    });
  });
}
