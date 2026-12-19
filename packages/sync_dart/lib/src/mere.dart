/// LE POSTE MÈRE — service de synchronisation (spec §1-§10). Port Dart du banc `packages/sync/banc/mere.js` :
/// mêmes routes, mêmes refus nommés, mêmes familles de fusion. Le dépôt est SQLite ou PostgreSQL (`Depot`) : la cible
/// est « le PostgreSQL du serveur local » (`--db=postgres://…`). Aucune règle n'est inventée ici : le banc est l'exécutable
/// de référence. Toute opération sur le dépôt passe par le `Verrou` : une seule connexion, une seule opération à la fois.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart' as cr show sha256;
import 'package:cryptography/cryptography.dart' show Argon2id;
import 'package:sigh_domaine/sigh_domaine.dart'
    show AccParametresHachage, rhColSecretsBadges, cfbConfigurationMereVague2, cfbActiviteSynchroniseeVague2, cfbActiviteSynchroniseeAjoutSeul, rhCollectionsActivite, rhAffectationRefusDroit, rhAffectationDecider, rhChampRoleAuteur, hosCollectionsFusion, appEvtPremiereConnexion, uaCollectionComptes, uaCollectionEmpreintes, UaFicheCompte, uaComptesDuPoste, uaRefusEmpreinteDuPoste, appEvtCodeEmis, appEvtCodeModifie, appEvtCodeAnnule, appEvtAppareilAppaire, appEvtAppareilModifie, appEvtAppareilRevoque, appEvtEchec, appRefusMotif, appLibelleEvenement, hosDecider, hosRefusDroit, champRoleAuteur, DroitsOperation, IdentiteClinique, mobProfilDirection, cfbFichesDuJeuConservees, cfbEstFicheDuJeuConservee, mrbCleFenetreReinit, mereCleDelaiSauvegardeQuotidienne, demandesImportCollection, refusDemandeImportDuFileul, Parametres, RefusMobile, cfbEssentielles, cfbMotifArchivageJeuDemo, codePatient, anneeCreationDossier, lireCodePatient, mobMotifFonctionNonHabilitee, mobPeutPrescrire, mobRefusAffectation, mobRefusFonctionPiece, parCollectionParametres, parCollectionUsages, reCodePatient, DocErreur, valCollectionValidations, collectionsCircuitAchat, champEtatCircuit, refusCircuitAchat, colFichesAide, colDocumentsFiscaux, refusEcritureFicheAide, ptaCollections, ptaCollectionActions, ptaCollectionPlans, ptaPlanVersion, refusPlanTravail, refusActionPta, planningCollectionsSync, refusPlanningRh, facturesTiersCollectionsSync, refusEcritureFactureTiers, tiersNumeroProvisoire, tiersNumeroDefinitifDe, tiersRefusRejeu, commandeReferenceProvisoire, commandeAnneeProvisoire, commandeRangMinimalDefinitif, commandeReferenceDefinitive, collectionsIdentiteContenu, gestionReferenceProvisoire, gestionReferenceDefinitiveDe, PlageNumeros, rattacherPlagesAnciennes, refusChevauchementPlage, debutProchainePlage, plagesCarnetsControles, refusNumeroHorsPlage, schemaCleMeta, schemaDonneesCourant, appEvtCodeRetire, cleDelaiReponseRelais, seuilEntierA, DroitsGestes, gesteValiderADistance, gesteConsulterTableauMobile, decisionSigneeDeposeeControler, decisionSigneeNormaliserDepot, decisionRefusPublicationSuspendue, refusRejeuSessionCloturee, mereCleSauvegardeScansMinutes, mobGenresService, mobRefusPublicationSuspendue, mobRefusServiceNonAffecte, mobDepotServiceControler, mobPeutExecuterService, mobDepotServiceNormaliser, syncV3Fiches, syncV3AjoutSeul, syncV3ConfigurationMere, syncV3JamaisMobile, registresNumerotes, registreNumerosDefinitifs, registreNumerosEnDoublon, mecefColSecrets, carnetsRegistres, registreRangMaximal, registreRangsNonUtilises, colRangsNonUtilises, idRangNonUtilise, anneeRegistre;

import 'canal_local.dart';
import 'commun.dart';
import 'console_exploitation.dart';
import 'contact_editeur_mere.dart';
import 'depot.dart';
import 'export_portable.dart' show gardeSchemaDepot, extraireMere;
import 'maj_mere.dart';
import 'demande_acces.dart';
import 'fichiers.dart';
import 'horssite_mere.dart';
import 'sauvegarde_horssite.dart' show ErreurSauvegarde;
import 'pont.dart';
import 'pont_pair.dart';
import 'reglages_mere.dart';
import 'supervision.dart';
import 'synchro_sante.dart';

/// Une famille par collection (PRD §8) : A fiche descriptive · B journal · C pièce émise · D agrégat à invariant ·
/// R référentiel (la mère seule écrit).
final familles = <String, String>{
  ...familleDeBase,
  // LA PASSE D'INTÉGRATION DE LA VAGUE 2 (07/12/2026) : les collections d'activité des chantiers du 06/12 et du 07/12 sont des fiches descriptives (famille A, champ à champ, dans les deux
  // sens) ; sans cette ligne, la mère les refusait `collection_inconnue`. Jamais vers un téléphone (exclusion ci-dessous). Liste du domaine : `cfbActiviteSynchroniseeVague2`.
  for (final n in cfbActiviteSynchroniseeVague2) n: 'A',
  for (final n in cfbActiviteSynchroniseeAjoutSeul) n: 'B',
  // La CONFIGURATION de la clinique (PRD-POSTE-premiere-installation) : référentiels, droits, comptes. Famille R : la mère seule écrit, les postes fileuls la reprennent.
  for (final n in collectionsConfigurationPoste) n: 'R',
  // L0 : les paramètres versionnés par date (une fiche = une version immuable, la mère seule écrit) et leurs usages par les pièces (ajout seul, écrits par les postes).
  parCollectionParametres: 'R',
  parCollectionUsages: 'B',
  // Les validations écrites des artefacts du code (lot V) : le publicateur du poste mère les pousse avec la configuration, donc la mère DOIT les connaître. Sans cette
  // ligne, la première fiche refusée (`collection_inconnue`) arrêtait la publication (`pousser` s'interrompt à la première erreur) et rien de ce qui suit, prix compris,
  // n'atteignait les fileuls (lot T6).
  valCollectionValidations: 'R',
  // La clé de signature des badges (Direction, 06/12/2026) : la mère seule l'écrit (elle la tire au premier badge) ; les postes desktop la reçoivent, jamais un téléphone.
  rhColSecretsBadges: 'R',
  // La configuration du 07/12/2026 (catégories BI-RADS, validations des paramètres) : la mère seule l'écrit, les postes desktop la reçoivent, jamais un téléphone.
  for (final n in cfbConfigurationMereVague2) n: 'R',
  // TOUT SYNCHRONISER (décision de l'utilisateur du 10/12/2026) : les collections que le poste écrivait sans qu'aucune table les déclare (maternité, soins et urgences, laboratoire,
  // banque de sang, bloc, pharmacie et achats, comptabilité, paie…). Une seule liste, au domaine (`tout_synchroniser.dart`) : fiches descriptives (A, fusion champ à champ, conflit
  // consigné ; les registres numérotés reçoivent ici leur rang définitif), journal fiscal en ajout seul (B), référentiels de configuration (R, la mère seule écrit). Jamais vers un
  // téléphone (`syncV3JamaisMobile`).
  for (final n in syncV3Fiches) n: 'A',
  for (final n in syncV3AjoutSeul) n: 'B',
  for (final n in syncV3ConfigurationMere) n: 'R',
};
const familleDeBase = <String, String>{
  'patients': 'A', 'rendezvous': 'A',
  // L'ACTIVITÉ que le pont du poste synchronise (E2130). Factures, avoirs, écritures, stock (lots, mouvements, variations `deltasCompteurs`) et admissions VOYAGENT, avec leurs
  // règles de fusion propres (numérotation et doublons marqués, RG-03 par les variations et la réserve de chaque poste, unicité du lit marquée `litEnConflit`) : plus bas et dans
  // `fusion_activite.dart` du poste. (Commentaire corrigé le 10/12/2026 : il disait encore qu'ils n'en faisaient pas partie.)
  // Les fiches des SCANS (courriers M13, documents du dossier patient M1) et leur registre par empreinte : des fiches descriptives. Le FICHIER ne voyage pas ici : il reste
  // chez la mère et un fileul le lit par `/sync/fichier/*` (blocs scellés).
  'courriers': 'A', 'documentsPatient': 'A', 'fichiers': 'A',
  // Les DOCUMENTS COMPTABLES NUMÉRISÉS (Direction, 01/12/2026) : fiches de scan des pièces de la clinique (factures, chèques, relevés…), même régime que les courriers ; jamais vers un téléphone
  // (`collectionsDocumentsJamaisMobile`).
  'documentsComptables': 'A',
  // Les ÉLÉMENTS DE RÉFÉRENCE enrichissables (Direction, 23/11/2026) : allergies, antécédents, natures de visite : des fiches descriptives (A), partagées par tous les postes. Aucune donnée nominative.
  'elementsReference': 'A',
  // Lot OCR-C : les LECTURES du texte des scans (versions de texte lu par machine et CORRECTIONS signées d'une personne) sont des lignes de journal : ajout seul, identité commune
  // (deux postes qui lisent le même scan avec le même moteur ne font qu'une version : la seconde création est acceptée sans effet), jamais vers un téléphone. Le RÉGLAGE de la lecture
  // (moteur actif, délai, activation) est un référentiel : la MÈRE seule l'écrit, les fileuls le reçoivent. La FILE de lecture (`fileOcr`) reste locale à chaque poste : elle n'est pas ici.
  'lecturesOcr': 'B', 'reglagesOcr': 'R',
  // LOT 2 (16/11/2026) : le RÉFÉRENTIEL DE NUMÉROTATION des pièces (une fiche par version datée de série) : la mère seule l'écrit ; un fileul DÉPOSE sa modification
  // (`validationsDeposees`, genre `serie_numerotation`) et la mère l'applique sous le rôle de son auteur.
  'seriesNumerotation': 'R',
  // La liasse déposée et le classeur de baseline (documents IMPORTÉS, une fiche par dépôt) : la mère les écrit, les fileuls les reçoivent.
  'documentsFiscaux': 'R',
  'releves': 'A', 'observations': 'A', 'visites': 'A', 'appels': 'A', 'consultations': 'A', 'dossiersConsultation': 'A', 'antecedents': 'A',
  // Les hachés des mots de passe : écrits par le poste où l'agent change son mot de passe, dans les DEUX sens (E2131).
  'identifiants': 'A',
  // Les pièces et les compteurs que le pont fusionne par des règles PROPRES à chaque famille (E2140 à E2146) : voir `fusion_activite.dart` du poste.
  'avoirs': 'A', 'ecritures': 'A', 'mouvements': 'A', 'lots': 'A', 'admissions': 'A',
  // Les VARIATIONS de stock (une fiche par variation, jamais modifiée) : le stock se reconstitue par addition.
  'deltasCompteurs': 'A',
  // Un battement par poste : de quoi compter les postes d'une clinique.
  'postesClinique': 'A',
  // Les DÉCISIONS DE DROITS (10/11/2026) : un poste habilité (ou la mère) y dépose sa demande de modification d'un droit de rôle ; la mère la juge, l'applique à
  // `rbac` (qu'elle seule écrit, famille R) et marque l'issue sur la même fiche. Rien ne s'y supprime.
  'decisionsDroits': 'A',
  // CONTINUITÉ DES VALIDATIONS (15/11/2026) : la validation d'un référentiel qu'un fileul dépose ; la mère l'applique sous le rôle de l'auteur et écrit le verdict sur la même fiche. Jamais vers un téléphone.
  'validationsDeposees': 'A',
  // Lot IMP-C (Direction, 12/11/2026) : la DEMANDE D'IMPORT d'un fileul — il écrit chez lui ET dépose cette fiche ; la mère (le poste qui la porte) rejoue l'analyse sous le rôle de
  // l'auteur et complète la MÊME fiche de son verdict. Famille A, champ à champ, dans les deux sens ; le verdict n'est écrit que par la mère (voir `traiter`) ; jamais vers un téléphone.
  'demandesImport': 'A',
  'constantes': 'B', 'notes': 'B',
  'cpn': 'B', 'cpon': 'B', 'surveillances': 'B', 'orientations': 'B', // suite du mobile (E1650 à E1660)
  'factures': 'C', 'prescriptions': 'C',
  'stock': 'D',
  'tarifs': 'R', 'chambres': 'R', 'produits': 'R', 'transcriptions': 'B',
  // Lot T6 (PRD-TARIFS) : le référentiel de prix unique. `tarifs` (l'identité d'une prestation) est déjà R ; `versionsTarif` (une fiche immuable par version) l'est aussi : la
  // mère seule écrit, un fileul reçoit. Les DEMANDES de prix d'un fileul (proposition, décision, retrait) sont des fiches descriptives que le fileul dépose et que la mère
  // complète du verdict : famille A, champ à champ, dans les deux sens.
  'versionsTarif': 'R', 'propositionsTarif': 'A',
  // T13 : la COUVERTURE d'assurance d'un assuré (datée, close la veille) suit la famille des fiches patient : une fiche descriptive, champ à champ, dans les deux sens. La garantie, elle, est de
  // la configuration (`garanties` est dans `cfbEssentielles` : famille R, la mère seule écrit, une fiche par version immuable).
  'couverturesAssurance': 'A',
  // LA GRILLE PROPRE D'UN ASSURÉ (11/12/2026, PRD-M8-M9-grilles-par-patient) : une ligne par version, rattachée à la couverture, jamais réécrite : journal, ajout seul. Saisie à la caisse
  // d'un fileul comme à la mère (ce n'est pas la configuration : la grille de la convention, elle, reste R).
  'garantiesAssure': 'B',
  // CIRCUITS D'ACHAT QUI TRAVERSENT LES POSTES (Direction, 16/11/2026) : le bon d'expression de besoins et la commande sont des fiches complétées par plusieurs postes, fusionnées champ à champ ;
  // l'ÉTAT d'un bon ne régresse jamais et l'arbitrage n'est écrit que par la mère (dépôt du validateur, genre `circuit_achat`) : voir `refusCircuitAchat` du domaine, appliqué dans `traiter`.
  'besoins': 'A', 'commandes': 'A',
  // Q26 (Direction, 16/11/2026) : budgets et immobilisations rejoignent la synchronisation (sinon un import fait chez un fileul resterait local au poste, contre la continuité de service). Fiches
  // descriptives sans invariant entre fiches : famille A, champ à champ, dans les deux sens ; les numéros de référence en doublon sont des marqueurs que chaque poste déduit (`numeroEnDoublon`).
  'budgets': 'A', 'immobilisations': 'A',
  // LES VERSEMENTS (Direction de Baguidi, 20/11/2026, §13) : le règlement d'une facture en plusieurs versements de modes différents. Un versement est une ligne de JOURNAL (famille B, ajout seul) :
  // jamais réécrit, son annulation est une contre-passation (une autre ligne). Deux postes qui encaissent deux versements sur la même facture le même jour ajoutent deux lignes, jamais un doublon
  // (identité propre à chaque ligne) ; le numéro (VRS) se prend dans la série du poste, un doublon éventuel est MARQUÉ par le pont. Montants et références de transaction : jamais vers un téléphone.
  'versements': 'B',
  // LE RAPPROCHEMENT MOBILE MONEY (Direction, 23/11/2026) : une ligne de JOURNAL par versement rapproché (famille B, ajout seul : date, auteur, référence et montant du relevé), jamais réécrite ; même famille et même
  // cloisonnement que les versements dont elle dépend (jamais vers un téléphone).
  'rapprochementsVersement': 'B',
  // L'INSTANTANÉ DATÉ DU STOCK (décision AC, 23/11/2026) : une fiche par jour, figée en fin de journée par la MÈRE et jamais réécrite (famille B, ajout seul) ; les fileuls la reçoivent et ne l'écrivent pas
  // (`collectionsDeLaMereSeule` du poste). Elle ne part pas vers un téléphone (`collectionsInstantanesJamaisMobile`) : aucun écran du mobile ne la lit et elle est volumineuse.
  'instantanesStock': 'B',
  // LA CAISSE PAR SESSIONS (Direction, 23/11/2026) : la session (vacation) et le bon de retour sont des fiches descriptives (A, statut qui avance, champ à champ) ; les mouvements de caisse
  // (remboursements, alimentations) sont des lignes de JOURNAL (B, ajout seul). Donnée financière : jamais vers un téléphone.
  'sessionsCaisse': 'A', 'bonsRetour': 'A', 'mouvementsCaisse': 'B',
  // LA PROGRAMMATION DU BLOC (Direction, 23/11/2026) : les salles d'opération et les textes de consentement (référentiels de l'établissement), les interventions programmées et les consentements signés
  // sont des fiches descriptives (A, champ à champ, identité propre à chaque poste) : deux postes qui programment la même salle hors ligne ne le savent qu'à la synchronisation, que l'écran SIGNALE
  // (`blocConflitsExistants` du domaine). L'état d'une intervention terminée ou annulée et la signature d'un consentement sont figés par les gardes du poste (`blocGardeIntervention`, `blocGardeConsentement`).
  // Jamais vers un téléphone (`collectionsBlocJamaisMobile`) : donnée médicale nominative (RG-13), aucun écran du mobile ne la lit.
  'sallesBloc': 'A', 'interventionsBloc': 'A', 'consentementsBloc': 'A', 'textesConsentementBloc': 'A',
  // LES MODÈLES DE RAPPORTS (Direction, 23/11/2026) : une version de modèle (nom, destinataire, sections, textes riches) est IMMUABLE et datée : famille B, ajout seul ; la mère fait foi. Modifier ou archiver = ajouter
  // la version suivante (motif obligatoire, RG-14). Jamais vers un téléphone (`collectionsRapportsModelesJamaisMobile`) : aucun écran du mobile ne les lit.
  'modelesRapports': 'B',
  // SATISFACTION EN LIGNE (Direction, 16/11/2026) : les LIENS de partage d'une enquête (le poste en ouvre un, la mère le publie au relais et écrit l'issue sur la même fiche) et les
  // RÉPONSES (recueillies au guichet d'un poste, ou relevées du relais et déchiffrées par la mère) : des fiches descriptives, champ à champ, dans les deux sens, pour que les statistiques
  // comptent partout les mêmes réponses. Jamais vers un téléphone (voir `collectionsPosteSeulement`).
  'jetonsEnquete': 'A', 'reponsesEnquetes': 'A',
  // PLANNING INDIVIDUEL (Direction, 16/11/2026, §8) : une version de régime individuel est IMMUABLE et datée (elle explique des vacations déjà posées) : famille B, ajout seul ;
  // la poser chez un fileul la fait connaître de la mère et des autres postes (primes, paie). Elle porte l'honoraire de l'agent : jamais vers un téléphone.
  'regimesIndividuels': 'B',
  // PLANNING PERSONNALISÉ (AW, Direction, 23/11/2026) : une version du modèle d'un agent est IMMUABLE et datée (famille B, ajout seul) ; la définir chez un fileul la fait connaître de la mère
  // et des autres postes (le planning se pose sur le poste qui applique). Jamais vers un téléphone (`collectionsPlanningPersoJamaisMobile`).
  'planningsPersonnalises': 'B',
  // LE PLAN DE TRAVAIL ANNUEL (lot PTA, Direction de Baguidi, 17/11/2026) : les actions (`planAnnuel`), les en-têtes par exercice et version (`plansTravail`) et les trois référentiels
  // administrables (axes, états d'avancement, sources de financement) passent entre postes, champ à champ, dans les deux sens. L'ADOPTION et la CLÔTURE ne s'écrivent que par le dépôt du détenteur du geste,
  // appliqué par la mère ; un plan adopté ne se réécrit pas (programme figé) : voir `refusPlanTravail` et `refusActionPta` du domaine, appliqués dans `traiter`. Une action porte un budget :
  // jamais vers un téléphone (`collectionsPlanTravailJamaisMobile`).
  'planAnnuel': 'A', 'plansTravail': 'A', 'ptaAxes': 'A', 'ptaEtats': 'A', 'ptaFinancements': 'A',
  // LE PLANNING À TRAVERS LES POSTES (Direction de Baguidi, 17/11/2026, décision 12) : les vacations, leurs propositions, les congés, les ordres de mission et les présences (pointage par badge compris)
  // sont des fiches modifiables champ par champ : famille A. `presences` était poussée par le pont mais ABSENTE de cette table : la mère la refusait `collection_inconnue`. La VALIDATION ne s'écrit
  // pas par un poste : elle se dépose (`validationsDeposees`, genre `planning_rh`) et la mère l'applique sous le rôle de l'auteur ; un poste ne crée pas une pièce déjà validée, ne défait pas une
  // validation et ne réécrit pas une vacation validée : `refusPlanningRh` du domaine, appliqué dans `traiter`. Jamais vers un téléphone (`collectionsPlanningJamaisMobile`).
  'planning': 'A', 'propositionsPlanning': 'A', 'conges': 'A', 'missions': 'A', 'presences': 'A',
  // LA FACTURE À UNE ENTREPRISE (Direction de Baguidi, 17/11/2026, point 2) : la pièce émise et son avoir sont des fiches d'identité commune, lues par tous les postes (famille A : la mère complète la
  // certification MECeF et le cumul d'avoirs sur la même fiche, champ à champ). L'ÉMISSION reste à la MÈRE, qui tient la numérotation et le boîtier : un fileul n'écrit rien ici (refus nommé,
  // `refusEcritureFactureTiers` du domaine, appliqué dans `traiter`) et dépose une demande (`validationsDeposees`, genre `facture_tiers`). Jamais vers un téléphone
  // (`collectionsFacturesTiersJamaisMobile`). Elles ne sont PAS de la configuration : la mise en production les archive comme toute pièce d'activité.
  'facturesTiers': 'A', 'avoirsTiers': 'A',
  // 23/11/2026 (BE 4, BE 7, BE 8, BE 12) : la fiche du tiers (versions datées), le règlement reçu et le lettrage voyagent comme la pièce (famille A, identité commune : l'identifiant porte l'étiquette du poste) ; l'avoir d'un
  // tiers est dans la collection UNIQUE `avoirs`. La pièce née des LIGNES s'écrit sur le poste émetteur (rang PROVISOIRE) : la mère lui donne son rang DÉFINITIF à la création (`tiersNumeroDefinitifDe`).
  'tiersPayeurs': 'A', 'reglementsTiers': 'A', 'lettragesTiers': 'A',
  // LES FICHES D'AIDE DE L'ASSISTANT (Direction de Baguidi, 17/11/2026) : écrites depuis n'importe quel poste (fiches descriptives, champ à champ, dans les deux sens). La VALIDATION ne s'écrit que
  // par la mère (elle seule vérifie le geste réservé et que l'auteur n'est pas le validateur) : un fileul la DÉPOSE (`validationsDeposees`, genre `fiche_aide_valider`, 18/11/2026) et la mère l'applique ;
  // une fiche validée ne se réécrit pas : `refusEcritureFicheAide` du domaine, appliqué dans `traiter`.
  // Jamais vers un téléphone (`collectionsDocumentsJamaisMobile`) : aucun écran du mobile ne les lit.
  'fichesAide': 'A',
  // L'HOSPITALISATION QUI VOYAGE DES FILEULS (Direction, 23/11/2026) : la feuille de soins, les ordres médicaux (`taches` de type `acte`) et les administrations sont des fiches complétées par plusieurs
  // postes, mais NON fusionnées « dernier geste gagne » : la mère applique les règles du domaine à chaque écriture (`hosDecider` : un acte fait ne se défait jamais, double administration nommée, version la
  // plus récente d'un ordre avec historique, annulation qui l'emporte, droit relu dans sa matrice). `prescriptions` (famille C) reçoit aussi celles des postes (`origine` différente de `mobile`).
  // Jamais vers un téléphone brut (`collectionsHospitalisationJamaisMobile`) : le téléphone ne reçoit que la vue « Mon service » établie par la mère.
  'soins': 'A', 'taches': 'A', 'administrations': 'A',
  // LE MODULE RH À TRAVERS LES POSTES (lot 6, Direction, 24/11/2026) : les AFFECTATIONS suivent le dossier du personnel vers la mère (une fiche par VERSION de lignée, identité par le contenu, jamais
  // réécrite). Elles quittent la configuration (famille R) : un poste fileul qui détient le geste les écrit ; la MÈRE applique les règles du domaine (`rhAffectationDecider` : clôture jamais défaite,
  // version la plus récente avec historique, chevauchement né hors ligne nommé) après avoir relu le droit dans SA matrice. Lignes de rémunération et grille restent R : un fileul les DÉPOSE
  // (`validationsDeposees`, genre `rh_remuneration`). Jamais vers un téléphone (`collectionsCarriereRhJamaisMobile`).
  'affectations': 'A',
};
const essentielles = {'tarifs', 'versionsTarif', 'chambres'};

/// Les collections de CONFIGURATION que la mère diffuse aux POSTES : les essentielles du paramétrage plus les comptes. Les noms viennent du domaine (la même
/// liste que le vidage des jeux de test conserve), jamais recopiés ici. Le poste en choisit l'usage ; la mère ne fait que les accepter et les journaliser.
final Set<String> collectionsConfigurationPoste = {...cfbEssentielles, 'utilisateurs'}
    .difference({'rolesBase', 'modulesManifeste', 'reglages', 'audit'})
    .difference(familleDeBase.keys.toSet());

/// Ce qu'un MOBILE ne reçoit JAMAIS : les hachés des mots de passe (`identifiants`). Le téléphone reçoit toute la configuration de la clinique (référentiels,
/// droits, modules, comptes sans secret : Direction, 03/11/2026) mais il ne vérifie pas les mots de passe du poste, il a son code PIN ; un téléphone perdu ne
/// doit pas emporter les empreintes de tous les comptes (RG-13). La rémunération du personnel n'est publiée à personne.
// `secretsRh` : la clé de signature des badges (Direction, 06/12/2026) — configuration de la mère diffusée aux postes desktop, JAMAIS vers un téléphone.
final Set<String> collectionsPosteSeulement = {rhColSecretsBadges, ...cfbConfigurationMereVague2, 'identifiants', 'demandesImport', 'lecturesOcr', 'reglagesOcr', 'validationsDeposees', 'jetonsEnquete', 'reponsesEnquetes'};

/// Décision du 13/11/2026 : le journal des demandes d'import (lignes en clair jusqu'au verdict) est RÉSERVÉ à la mère et au poste AUTEUR. Un fileul ne reçoit ni ne modifie la demande d'un autre.
/// L'auteur est l'appareil de l'opération `creer` (authentifié par le jeton), jamais un champ de la fiche qu'un fileul pourrait falsifier.
const _sqlDemandesDuPoste = " AND NOT (collection='demandesImport' AND fiche NOT IN (SELECT fiche FROM operations WHERE collection='demandesImport' AND type='creer' AND appareil=?))";

/// Le PRIX ne part JAMAIS vers un téléphone (lot T6, RG-13) : ni le référentiel (`tarifs`, `versionsTarif`), ni les demandes d'un fileul (`propositionsTarif`) avec leurs
/// refus et leurs motifs. Aucun lecteur de prix n'existe à `apps/mobile` ; l'exclusion est posée ici, au chemin de lecture du mobile, comme celle des hachés.
/// LES SECRETS DE LA CLINIQUE (10/12/2026) : la clé de signature des badges (`secretsRh`) et le jeton e-MECeF (`secretsEmecef`). Ils ne descendent JAMAIS vers un téléphone, quelle que
/// soit la liste de configuration qui les porte (garde EXPLICITE, en plus de `collectionsPosteSeulement`) : au chemin de lecture du mobile (`tirerPour`) et à la diffusion par le relais
/// (`Pont.diffuser`, même si une portée les désignait). Preuve : `secrets_jamais_mobile_test.dart`.
final Set<String> collectionsSecretsJamaisMobile = {rhColSecretsBadges, mecefColSecrets};

const Set<String> collectionsPrixJamaisMobile = {'tarifs', 'versionsTarif', 'propositionsTarif', 'besoins', 'commandes'}; // besoins et commandes portent le prix d'achat des lignes (16/11/2026)

/// Les PRESTATAIRES externes (tarif par acte = rémunération, IFU) voyagent de la mère aux postes fileuls (décision du 14/11/2026, jeu d'import « direct et demande ») mais ne partent
/// JAMAIS vers un téléphone : aucun écran du mobile ne les lit, et la rémunération n'est publiée à aucun appareil qui n'en a pas l'usage (RG-13). Même exclusion que le prix.
/// PLANNING INDIVIDUEL (16/11/2026) : le régime individuel d'un agent porte son honoraire propre : même exclusion.
const Set<String> collectionsRemunerationJamaisMobile = {'prestataires', 'regimesIndividuels'};

/// MODULE RH, lot 3 (24/11/2026) : les lignes de rémunération et les versions de la grille salariale (de la configuration, famille R : la mère seule écrit) ne partent JAMAIS vers un téléphone ;
/// les affectations non plus (aucun écran du mobile ne les lit). Vers le relais, elles ne voyagent que chiffrées, comme toute la configuration.
const Set<String> collectionsCarriereRhJamaisMobile = {'affectations', 'lignesRemuneration', 'grillesSalariales'};

/// T13 : ce qu'un téléphone ne reçoit JAMAIS de l'assurance : les GARANTIES (taux et plafonds conventionnés avec chaque compagnie) et les COUVERTURES (quelle compagnie couvre quel patient, sous quelle
/// police : donnée nominative, RG-13). Aucun écran du mobile ne les lit ; l'exclusion est posée ici, au chemin de lecture du mobile, comme celle des prix.
const Set<String> collectionsAssuranceJamaisMobile = {'garanties', 'couverturesAssurance', 'garantiesAssure'};
/// Q26 : le prévisionnel financier (budgets) et le patrimoine (immobilisations) ne partent JAMAIS vers un téléphone : donnée financière, réservée aux profils comptables (RG-13) ; aucun écran du mobile ne les lit.
const Set<String> collectionsFinanceJamaisMobile = {'budgets', 'immobilisations', 'versements', 'rapprochementsVersement', 'sessionsCaisse', 'bonsRetour', 'mouvementsCaisse'};
/// L'instantané daté du stock (23/11/2026) : une ligne par article et par lot, chaque soir ; aucun écran du téléphone ne le lit, il ne part JAMAIS vers un téléphone (charge inutile, RG-13).
const Set<String> collectionsInstantanesJamaisMobile = {'instantanesStock'};
/// La programmation du bloc (23/11/2026) : interventions (patient, acte, équipe), consentements signés (texte lu, signataire) et leurs référentiels ne partent JAMAIS vers un téléphone (RG-13) ; aucun écran du mobile ne les lit.
const Set<String> collectionsBlocJamaisMobile = {'sallesBloc', 'interventionsBloc', 'consentementsBloc', 'textesConsentementBloc'};

/// Les modèles de rapports éditables (23/11/2026) : aucun écran du téléphone ne les lit, ils ne partent JAMAIS vers un téléphone.
const Set<String> collectionsRapportsModelesJamaisMobile = {'modelesRapports'};

/// L'hospitalisation des postes (23/11/2026) : soins, ordres, administrations (donnée médicale nominative, RG-13) ne partent JAMAIS brutes vers un téléphone ; il reçoit la vue « Mon service » de son service.
/// Les prescriptions des POSTES non plus : le téléphone ne voit que les pièces qu'un téléphone a créées (`sqlPrescriptionsDesMobilesSeules`).
const Set<String> collectionsHospitalisationJamaisMobile = {'soins', 'taches', 'administrations'};

/// La lecture d'un mobile ne montre, parmi les prescriptions, que celles créées par un APPAREIL MOBILE (l'auteur est l'appareil de l'opération `creer`, jamais un champ de la fiche).
const String sqlPrescriptionsDesMobilesSeules = " AND NOT (collection='prescriptions' AND fiche NOT IN (SELECT o.fiche FROM operations o JOIN appareils a ON a.uuid=o.appareil WHERE o.collection='prescriptions' AND o.type='creer' AND a.role='mobile'))";
/// Lot PTA (17/11/2026) : le plan de travail annuel porte des budgets prévus et des liens vers les budgets : il ne part JAMAIS vers un téléphone (RG-13) ; aucun écran du mobile ne le lit.
final Set<String> collectionsPlanTravailJamaisMobile = {...ptaCollections};
/// Décision 12 du 17/11/2026 : le planning (vacations, propositions, congés, missions, présences) porte des honoraires, des motifs d'absence et des horaires nominatifs : il ne part JAMAIS vers un téléphone
/// (RG-13) ; aucun écran du mobile ne le lit. Même exclusion que la rémunération.
final Set<String> collectionsPlanningJamaisMobile = {...planningCollectionsSync};

/// AW (23/11/2026) : le modèle de planning personnalisé d'un agent (équipe du Surveillant) ne part jamais vers un téléphone : aucun écran du mobile ne le lit.
const Set<String> collectionsPlanningPersoJamaisMobile = {'planningsPersonnalises'};
/// 17/11/2026 : la facture à une entreprise et son avoir portent l'IFU et le nom d'une entreprise et le souscripteur qu'elle prend en charge : nominatif (RG-13), jamais vers un téléphone.
final Set<String> collectionsFacturesTiersJamaisMobile = {...facturesTiersCollectionsSync, 'avoirs'};
/// 23/11/2026 (BE 12) : l'avoir d'une facture à un tiers est écrit dans la collection UNIQUE `avoirs` et porte l'IFU et le nom d'une entreprise (nominatif, RG-13) ; aucun écran du téléphone ne lit un avoir : la
/// collection `avoirs` entière ne part plus vers un téléphone.
/// 17/11/2026 : les fiches d'aide de l'assistant (aucun écran du mobile ne les lit) et les documents fiscaux déposés (liasse, classeur : donnée financière, réservée aux profils comptables, RG-13)
/// ne partent JAMAIS vers un téléphone. 01/12/2026 : les documents comptables numérisés (pièces de la clinique, montants, tiers) non plus.
const Set<String> collectionsDocumentsJamaisMobile = {colFichesAide, colDocumentsFiscaux, 'documentsComptables'};
const _clinique = IdentiteClinique.confirmationReinit;
const _deriveMaxMs = 2 * 60 * 1000;
const autorise = <String, Set<String>>{
  'reception': {'patients', 'rendezvous', 'constantes', 'orientations'},
  // « Mon service » (23/11/2026) : le soignant dépose « Fait » et « Administrer » en dépôts SIGNÉS (collection `validationsDeposees`, genres `service_*` seulement : `refusDepotServiceMobile`).
  'soignant': {'patients', 'constantes', 'notes', 'rendezvous', 'prescriptions', 'cpn', 'cpon', 'surveillances', 'validationsDeposees'},
  // Le téléphone de la Direction (23/11/2026) CONSULTE ; la seule chose qu'il dépose est une DÉCISION SIGNÉE de validation (collection `validationsDeposees`, genre `referentiel_signe`) que la mère
  // contrôle à l'arrivée (`refusDecisionMobile` : rôle fixé à l'appairage, empreinte, geste réservé dans sa matrice, publication ouverte) puis applique sous le rôle de l'auteur. Aucune autre collection.
  mobProfilDirection: <String>{valCollectionValidationsDeposees},
};

/// La collection des décisions déposées (celle des validations déposées par un fileul) : un téléphone de la Direction n'y dépose que des décisions signées.
const String valCollectionValidationsDeposees = 'validationsDeposees';

/// La prescription d'un mobile est une pièce ÉMISE : la mère REFAIT le contrôle d'habilitation (un bouton absent sur le téléphone ne protège rien).
/// La règle est celle du domaine (`PR.peutPrescrire` de la maquette, vecteurs de `mobile.json`), jamais recopiée ici. La fonction est celle que la
/// mère a FIXÉE à l'appairage et relue dans sa table des appareils (E1600) : le téléphone ne la déclare plus.
Map<String, Object?>? refusPrescriptionMobile(Map op, Appareil app) {
  final champs = ((op['champs'] ?? {}) as Map).cast<String, Object?>();
  final fonction = app.fonction ?? '';
  final nature = '${champs['nature'] ?? ''}';
  if (mobPeutPrescrire(fonction, nature)) return null;
  return {
    'id': op['id'], 'statut': 'refusee', 'code': 'droit_refuse',
    'motif': mobMotifFonctionNonHabilitee(fonction, nature),
    'geste': 'Demander la prescription à un médecin',
  };
}

/// Le contrôle de la fonction écrite sur une note ou une prescription d'un mobile soignant : refus nommé ou `null`.
Map<String, Object?>? refusFonctionMobile(Map op, Appareil app) {
  final champs = ((op['champs'] ?? {}) as Map).cast<String, Object?>();
  final r = mobRefusFonctionPiece(fixee: app.fonction, declaree: champs['fonction'] == null ? '' : '${champs['fonction']}');
  return r == null ? null : refusDe('${op['id']}', r);
}

Map<String, Object?> refusDe(String id, RefusMobile r) => {'id': id, 'statut': 'refusee', 'code': r.code, 'motif': r.motif, 'geste': r.geste};

const _ddl = '''
  CREATE TABLE IF NOT EXISTS meta (k TEXT PRIMARY KEY, v TEXT);
  CREATE TABLE IF NOT EXISTS operations (seq {AUTO}, id TEXT UNIQUE, appareil TEXT, epoch BIGINT, hlc BIGINT, collection TEXT, fiche TEXT, type TEXT, champs TEXT, famille TEXT);
  CREATE TABLE IF NOT EXISTS resultats (id TEXT PRIMARY KEY, corps TEXT);
  CREATE TABLE IF NOT EXISTS fiches (collection TEXT, id TEXT, data TEXT, fieldseq TEXT, archive INTEGER, PRIMARY KEY (collection, id));
  CREATE TABLE IF NOT EXISTS appareils (uuid TEXT PRIMARY KEY, etiquette TEXT, role TEXT, etat TEXT, jeton_hash TEXT, jeton_expire BIGINT,
    renouv_hash TEXT, dernier_contact BIGINT, dernier_seq BIGINT DEFAULT 0, derive_ms BIGINT DEFAULT 0, profil TEXT, fonction TEXT, appaire_le BIGINT, dernier_releve BIGINT);
  CREATE TABLE IF NOT EXISTS codes (code TEXT PRIMARY KEY, etiquette TEXT, role TEXT, expire BIGINT, utilise INTEGER DEFAULT 0, profil TEXT, fonction TEXT);
  CREATE TABLE IF NOT EXISTS conflits (id {AUTO}, collection TEXT, fiche TEXT, champ TEXT, a TEXT, b TEXT, appareil TEXT, etat TEXT DEFAULT 'ouvert', decision TEXT);
  CREATE TABLE IF NOT EXISTS plages (appareil TEXT, nom TEXT, debut BIGINT, fin BIGINT);
  CREATE TABLE IF NOT EXISTS baux (appareil TEXT, article TEXT, reste BIGINT, PRIMARY KEY (appareil, article));
  CREATE TABLE IF NOT EXISTS pair_ops (id TEXT PRIMARY KEY, json TEXT, seq BIGINT);
  CREATE TABLE IF NOT EXISTS pair_curseurs (appareil TEXT PRIMARY KEY, n BIGINT);
  CREATE TABLE IF NOT EXISTS pair_sortie (n BIGINT PRIMARY KEY, enveloppe TEXT, depose INTEGER DEFAULT 0);
  CREATE TABLE IF NOT EXISTS acks (marque TEXT, appareil TEXT, PRIMARY KEY (marque, appareil));
  CREATE TABLE IF NOT EXISTS portee (appareil TEXT, collection TEXT, fiche TEXT, PRIMARY KEY (appareil, collection, fiche));
  CREATE TABLE IF NOT EXISTS sortie (appareil TEXT, n BIGINT, charge TEXT, depose INTEGER DEFAULT 0, PRIMARY KEY (appareil, n));
  CREATE TABLE IF NOT EXISTS evenements (id {AUTO}, quand BIGINT, niveau TEXT, source TEXT, message TEXT);
  CREATE TABLE IF NOT EXISTS appairage_journal (id {AUTO}, quand BIGINT, type TEXT, ref TEXT, appareil TEXT, etiquette TEXT, role TEXT, utilisateur TEXT, utilisateur_libelle TEXT,
    profil TEXT, par TEXT, motif TEXT, motif_code TEXT)
''';

/// MIGRATION DES SÉRIES DE CODES DE DOSSIER (lot 0, E3830). Avant le lot 0, la mère tenait UN compteur (`next_patient`, parti de [rangInitialSeriePatients]) et ses plages ne
/// portaient pas d'année : tous les codes qu'elle attribuait étaient de l'année en cours au moment de la mise à jour. À la première ouverture, ce compteur
/// devient celui de l'année courante et les plages sans année lui sont rattachées. Une base neuve ouvre sa série de l'année à [rangInitialSeriePatients], comme avant (les codes
/// des postes non rattachés restent ainsi au-dessous) ; les années suivantes repartent à 1. Limite : une mère mise à jour APRÈS le changement d'année
/// rattacherait ses plages antérieures à la nouvelle année (le lot 0 se livre avant le 1er janvier 2027).
/// Le premier rang de la série de l'année où une base de mère NAÎT (et où elle est réinitialisée) : 1, comme toutes les années (format de la Direction du
/// 09/12/2026 : `<sigle>/001/26`, remise à 1 le 1er janvier). L'ancienne convention (1000, pour laisser au-dessous les codes d'un poste encore autonome) faisait
/// sortir `…/1001/26` sur une installation NEUVE (constat de l'utilisateur, 11/12/2026). Elle n'est plus nécessaire : la série de l'année reprend au-dessus des
/// codes que la mère détient déjà ([Mere._debutSeriePatients]) et du minimum que le poste demandeur déclare pour ses propres dossiers ([Mere.allouerPlage]) ; un code
/// déjà attribué n'est jamais réattribué ni réécrit (RG-01).
const int rangInitialSeriePatients = 1;

Future<void> migrerSeriesPatients(Depot base) async {
  try {
    await base.exec('ALTER TABLE plages ADD COLUMN annee BIGINT');
  } catch (_) {/* déjà présente */}
  if (await base.meta('series_patients_depuis') != null) return;
  final annee = DateTime.now().year;
  final herite = await base.meta('next_patient');
  // Sans ancien compteur, rien n'est posé : la série de l'année se calcule au premier tirage depuis les codes et les plages déjà tenus (1 sur une base neuve).
  if (herite != null && await base.meta(Mere.cleSeriePatients(annee)) == null) await base.poserMeta(Mere.cleSeriePatients(annee), int.parse(herite));
  // Les plages sans année sont rattachées à l'année que leurs CODES déjà attribués désignent (un compteur unique numérotait alors tous les dossiers : le rang identifie l'année du code, RG-01 — aucun
  // code n'est réécrit) ; une plage dont aucun code n'a été attribué prend l'année courante, comme avant (limite documentée plus haut).
  final sansAnnee = [
    for (final r in await base.select("SELECT appareil, nom, debut, fin, annee FROM plages WHERE nom='patients' AND annee IS NULL")) r
  ];
  if (sansAnnee.isNotEmpty) {
    final codes = [for (final r in await base.select("SELECT ${base.champJson('data', 'code')} AS c FROM fiches WHERE collection='patients'")) r['c']];
    final rat = rattacherPlagesAnciennes([for (final r in sansAnnee) PlageNumeros.depuis(r)!], codes, reference: DateTime.now(), anneeParDefaut: annee);
    for (final e in rat.rattachees.entries) {
      await base.exec("UPDATE plages SET annee=? WHERE nom='patients' AND annee IS NULL AND appareil=? AND debut=? AND fin=?",
          [e.value, sansAnnee[e.key]['appareil'], sansAnnee[e.key]['debut'], sansAnnee[e.key]['fin']]);
    }
  }
  await base.exec("DELETE FROM meta WHERE k='next_patient'");
  await base.poserMeta('series_patients_depuis', annee);
}

class Appareil {
  Appareil(this.uuid, this.role, [this.profil, this.fonction, this.service, this.utilisateur]);

  /// L'UTILISATEUR SYSTÈME attribué à l'appareil par son code (24/11/2026), lu dans la table de la mère à chaque échange ; `null` : appareil partagé (ou téléphone non attribué).
  final String? utilisateur;
  final String uuid;
  final String role;
  final String? profil;

  /// La fonction du soignant, FIXÉE à l'appairage par le code (E1600) et lue dans la table de la mère à chaque dépôt ; jamais celle du téléphone.
  final String? fonction;

  /// Le SERVICE (aile) du soignant, FIXÉ à l'appairage par le code (23/11/2026) : le périmètre de « Mon service », jamais choisi par le téléphone (RG-13). `null` : aucun service affecté.
  final String? service;
}

class Fiche {
  Fiche(this.data, this.fieldseq, this.archive);
  Map<String, Object?> data;
  Map<String, Object?> fieldseq;
  bool archive;
}

class ConfigMere {
  ConfigMere({
    required this.port,
    required this.dbChemin,
    this.admin = 'admin-banc',
    this.delaiReponseRelaisMs,
    this.jetonTtl = 24 * 3600 * 1000,
    this.relais = '',
    this.secretRelais = 'secret-mere',
    this.restaurer = false,
    this.cleBase64 = '',
    this.dossierSauvegardes = 'sauvegardes',
    this.heureSauvegarde = 2,
    this.conservation = 7,
    this.cleStockage = '',
    this.droits = 'matrice',
    this.matriceChemin = '',
    this.droitsBancChemin = '',
    this.versionApplication = '0.1.0',
    this.dossierFichiers = '',
    this.ecouteReseau = false,
  });

  /// `true` : la mère écoute sur TOUTES les interfaces du réseau local (les fileuls d'AUTRES machines la joignent par `http://adresse:port`) ; `false` (défaut des bancs et des tests) : cette machine seulement
  /// (127.0.0.1). Le poste réel l'ouvre au démarrage de la mère (réglage `SIGH_ECOUTE`, `reseau` par défaut, `local` pour la fermer) ; chaque requête reste soumise aux secrets et aux jetons.
  final bool ecouteReseau;

  /// LE DOSSIER DES SCANS (courriers, dossier patient) : sur la mère seule, jamais sur le relais. Vide : le service des fichiers est fermé (`fichiers_non_configures`).
  /// Réglable à chaud par `POST /admin/fichiers/dossier`.
  final String dossierFichiers;

  /// La taille maximale d'un scan, LUE À CHAQUE DÉPÔT dans le réglage de la clinique (le poste branche son magasin après la construction, comme [droitsPair] ;
  /// la mère n'en tient pas de copie). `null` : 10 Mo.
  int Function()? tailleMaxFichier;

  /// Numéro de version de l'application, publié dans les indicateurs agrégés (forme imposée : `1.2.3` ou `1.2.3+4`).
  final String versionApplication;

  /// Les droits de l'échange entre pairs : `matrice` (production : la matrice RBAC engendrée `rbac.json`) ou `banc` (la table des rôles du banc d'essai).
  final String droits;

  /// Chemin de `rbac.json` ; vide : cherché en remontant depuis le dossier courant (`packages/rbac/data/rbac.json`).
  final String matriceChemin;

  /// Chemin de `droits-banc.json` (mode `banc` seulement) ; vide : cherché en remontant depuis le dossier courant (`packages/sync/banc/droits-banc.json`).
  final String droitsBancChemin;

  /// Les droits de l'échange entre pairs fournis par le poste qui porte la mère, À ÉVALUER à chaque opération (la matrice EN FORCE : les décisions de droits y sont
  /// déjà). Posé après la construction : la mère démarre avant le magasin du poste. `null` : la matrice engendrée `rbac.json`, qui n'est que la graine.
  DroitsOperation? droitsPair;

  /// La clé (hexadécimale, 256 bits) qui chiffre la base SQLite de la mère au repos ; `''` : base en clair (bancs, développement).
  final String cleStockage;
  final int port;

  /// Chemin SQLite, `:memory:` ou `postgres://utilisateur:mot_de_passe@hôte:port/base`.
  final String dbChemin;
  final String admin;

  /// SURCHARGE du délai d'attente d'une réponse du relais (millisecondes) ; `null` : le réglage daté `relais.delaiReponseMs` de la mère, relu en service (voir `Mere.delaiRelaisMs`).
  final int? delaiReponseRelaisMs;
  final int jetonTtl;
  final String relais;
  final String secretRelais;
  final bool restaurer;
  final String cleBase64;

  /// Sauvegarde quotidienne, CHIFFRÉE avec la clé de clinique : dossier, heure locale de déclenchement, nombre conservé.
  final String dossierSauvegardes;
  final int heureSauvegarde;
  final int conservation;
}

/// La durée de la fenêtre de réinitialisation est un RÉGLAGE (`mere.fenetreReinitMinutes`, borné 1 à 120 ; valeur d'attente 30 minutes, arbitrage de la Direction du 04/11/2026 :
/// jamais 24 heures) : la mère la lit à son registre daté (`Mere.fenetreReinit`). C'est la MÈRE qui la tient : console fermée, la fenêtre se referme quand même.

class Mere {
  Mere._(this.cfg, this.base);

  final ConfigMere cfg;
  final Depot base;
  final Verrou verrou = Verrou();
  late final Pont pont = Pont(this);
  late final PontPair pair = PontPair(this);

  /// LES DEMANDES D'ACCÈS des postes fileuls non appairés (Direction, 24/11/2026) : canal chiffré sans clé de clinique, approbation à la console.
  late final DemandesAccesMere acces = DemandesAccesMere(this);
  HttpServer? _serveur;
  Timer? _sauvegardeur;
  Timer? _sauvegardeurScans;
  Timer? _relectureDelaiRelais;

  /// Le délai d'attente d'une réponse du relais en vigueur (millisecondes) : la surcharge de lancement, sinon le réglage daté `relais.delaiReponseMs` relu dans la base
  /// ([relireDelaiRelais], à l'ouverture puis chaque minute), sinon la valeur d'attente de la définition. Lu par le pont à chaque appel du relais.
  late int delaiRelaisMs = cfg.delaiReponseRelaisMs ?? delaiReponseRelaisDefautMs();
  bool _scansEnCours = false;
  bool _destinationScansAbsente = false;

  /// Le dossier des scans, ouvert à la création quand [ConfigMere.dossierFichiers] est posé.
  StockFichiers? stockFichiers;

  /// Lot BAK (ADR-0008) : la copie hors site (relais web ou dossier distant), désactivée par défaut ; planificateur, journal technique, alertes, restauration.
  late final HorsSiteMere horsSite;

  /// Le port d'écoute réel (utile quand [ConfigMere.port] vaut 0).
  int get portEcoute => _serveur!.port;

  /// Le rapport de la dernière sauvegarde des scans (copiés, inchangés, altérés, manquants) ; `null` : service des fichiers fermé.
  Map<String, Object?>? dernierRapportScans;

  /// [relaisActive] / [secretActive] : l'adresse et le secret du relais saisis à L'ACTIVATION de la mère par le poste (assistant, dialogue « Activer la mère »). Ils sont POSÉS dans la
  /// base (comme « Changer de relais ») et l'emportent donc aussi aux démarrages suivants. Sans eux, la mère d'une application installée ne connaissait jamais son relais : son pont
  /// restait inactif (aucune relève, aucun battement) et chaque code de mobile était annulé « relais injoignable » (essai piloté du 24/11/2026).
  static Future<Mere> creer(ConfigMere cfg, {String? relaisActive, String? secretActive}) async {
    final base = await Depot.ouvrir(cfg.dbChemin, cfg.cleStockage);
    await base.initialiser(_ddl);
    // LA VERSION DU FORMAT DES DONNÉES (décision 12, 17/11/2026) : un dépôt écrit par une version PLUS RÉCENTE du logiciel est REFUSÉ en le nommant, avant tout geste qui le
    // modifierait. Un dépôt sans numéro (écrit avant la chaîne) est au schéma 1 et reçoit son numéro.
    try {
      await gardeSchemaDepot(base);
    } catch (_) {
      await base.fermer();
      rethrow;
    }
    // Migration (E1600) : une base d'avant la fonction authentifiée reçoit les colonnes ; un appareil déjà appairé garde `fonction` à NULL et la mère
    // refuse alors ses pièces en le disant (nouvel appairage).
    for (final (t, c) in const [('codes', 'profil'), ('codes', 'fonction'), ('appareils', 'fonction'), ('codes', 'reprise'), ('codes', 'service'), ('appareils', 'service')]) {
      try {
        await base.exec('ALTER TABLE $t ADD COLUMN $c TEXT');
      } catch (_) {/* déjà présente */}
    }
    // Décision U 11 : la date d'appairage d'un appareil (pour l'alerte « jamais vu » après un jour). Une base d'avant la reçoit vide ; l'écran « Synchronisation » compte alors à partir de sa première lecture.
    try {
      await base.exec('ALTER TABLE appareils ADD COLUMN appaire_le BIGINT');
    } catch (_) {/* déjà présente */}
    // Le dernier dépôt RELEVÉ au relais pour un appareil (signe de vie par le relais), distinct de `dernier_contact` (appel DIRECT authentifié à la mère, P1) : un
    // téléphone ne parle qu'au relais, son `dernier_contact` reste vide. Une base d'avant la reçoit vide.
    try {
      await base.exec('ALTER TABLE appareils ADD COLUMN dernier_releve BIGINT');
    } catch (_) {/* déjà présente */}
    // APPAIRAGE ATTRIBUÉ (Direction, 24/11/2026) : un code = un utilisateur système + un profil ; le code a une RÉFÉRENCE (jamais le code lui-même à l'écran), peut être annulé
    // (archivé, RG-14) ; l'appareil garde l'utilisateur, la version datée de son profil, la version de son format de données, la date et le motif de sa révocation.
    for (final (t, c, ty) in const [
      ('codes', 'ref', 'TEXT'), ('codes', 'utilisateur', 'TEXT'), ('codes', 'utilisateur_libelle', 'TEXT'), ('codes', 'annule', 'INTEGER DEFAULT 0'), ('codes', 'motif', 'TEXT'),
      ('codes', 'cree_le', 'BIGINT'), ('codes', 'masque', 'INTEGER DEFAULT 0'), ('codes', 'expire_note', 'INTEGER DEFAULT 0'), ('codes', 'appareil', 'TEXT'), ('codes', 'par', 'TEXT'),
      ('appareils', 'utilisateur', 'TEXT'), ('appareils', 'utilisateur_libelle', 'TEXT'), ('appareils', 'version', 'TEXT'), ('appareils', 'profil_version', 'BIGINT'),
      ('appareils', 'revoque_le', 'BIGINT'), ('appareils', 'motif_revocation', 'TEXT'), ('appareils', 'code_ref', 'TEXT'),
      // L'UTILISATEUR ATTRIBUÉ (24/11/2026) : la date de sa PREMIÈRE connexion sur l'appareil et « mot de passe défini » (oui/non), jamais le secret.
      ('appareils', 'premiere_connexion', 'BIGINT'), ('appareils', 'mdp_defini', 'INTEGER DEFAULT 0'),

      // LA RÉATTRIBUTION D'UN POSTE (Direction, 24/11/2026) : l'EMPREINTE Argon2id du code de première connexion émis pour le nouvel utilisateur (jamais le code), en JSON.
      ('appareils', 'code_reattribution', 'TEXT'),

      // LA DEMANDE D'ACCÈS (24/11/2026) : un code émis à l'approbation ne sert qu'au poste qui a déposé la demande.
      ('codes', 'pour_appareil', 'TEXT'),
    ]) {
      try {
        await base.exec('ALTER TABLE $t ADD COLUMN $c $ty');
      } catch (_) {/* déjà présente */}
    }
    if (await base.meta('epoch') == null) await base.poserMeta('epoch', 1);
    await migrerSeriesPatients(base);
    if (await base.meta('reinit_ouverte') == null) await base.poserMeta('reinit_ouverte', 0);
    final m = Mere._(cfg, base);
    if (cfg.dossierFichiers.isNotEmpty) m.stockFichiers = StockFichiers(cfg.dossierFichiers);
    await m.relireDelaiRelais();
    if ((relaisActive ?? '').trim().isNotEmpty && (secretActive ?? '').trim().isNotEmpty) {
      await base.poserMeta('relais_adresse', normaliserAdresseRelais(relaisActive!));
      await base.poserMeta('relais_secret', secretActive!.trim());
    }
    // ADR-0010 (déplacement du relais) : l'adresse et le secret posés par « Changer de relais » (ou à l'activation) l'emportent sur ceux du lancement.
    final adr = await base.meta('relais_adresse') ?? '';
    if (adr.isNotEmpty) {
      m.adresseRelais = adr;
      m.secretRelais = await base.meta('relais_secret') ?? cfg.secretRelais;
    }
    await m.pont.initialiser();
    await m.pair.initialiser();
    m.horsSite = HorsSiteMere(
        base: base,
        verrou: m.verrou,
        cle: () => base64.decode(m.pont.cleBase64),
        relais: m.adresseRelais,
        secretRelais: m.secretRelais,
        dossierSauvegardes: cfg.dossierSauvegardes,
        evenement: m.evenementAsync,
        stockage: () => m.stockFichiers);
    return m;
  }

  // --- fiches ------------------------------------------------------------------------------
  Future<Fiche?> lire(String c, String id) async {
    final r = await base.select('SELECT * FROM fiches WHERE collection=? AND id=?', [c, id]);
    if (r.isEmpty) return null;
    final x = r.first;
    return Fiche((jsonDecode(x['data'] as String) as Map).cast<String, Object?>(),
        (jsonDecode(x['fieldseq'] as String) as Map).cast<String, Object?>(), (x['archive'] as int) != 0);
  }

  Future<void> ecrire(String c, String id, Fiche f) => base.exec('''
    INSERT INTO fiches(collection,id,data,fieldseq,archive) VALUES(?,?,?,?,?)
    ON CONFLICT(collection,id) DO UPDATE SET data=excluded.data, fieldseq=excluded.fieldseq, archive=excluded.archive''',
      [c, id, enJson(f.data), enJson(f.fieldseq), f.archive ? 1 : 0]);

  Future<int> journaliser(Map op, Map<String, Object?> champs, String appareil) async {
    final r = await base.select(
        'INSERT INTO operations(id,appareil,epoch,hlc,collection,fiche,type,champs,famille) VALUES(?,?,?,?,?,?,?,?,?) RETURNING seq',
        [op['id'], appareil, await base.metaInt('epoch'), op['hlc'] ?? 0, op['collection'], op['fiche'], op['type'], enJson(champs), familles[op['collection']]]);
    return r.first['seq'] as int;
  }

  /// Journal technique de la mère (RG-12) : erreurs, alertes, gestes d'administration. Jamais de donnée de santé.
  /// Vrai si la fenêtre est ouverte ET non échue. Une fenêtre échue (ou ouverte sans heure connue) est refermée et l'événement est écrit.
  Future<bool> reinitOuverte() async {
    if (await base.meta('reinit_ouverte') != '1') return false;
    final depuis = await base.metaInt('reinit_ouverte_ms');
    final duree = await fenetreReinit();
    if (depuis > 0 && maintenantMs() - depuis <= duree.inMilliseconds) return true;
    await base.poserMeta('reinit_ouverte', 0);
    await base.poserMeta('reinit_ouverte_ms', 0);
    await evenement('info', 'administration', 'Fenêtre de réinitialisation refermée (échéance de ${duree.inMinutes} minutes)');
    return false;
  }

  /// La durée EN VIGUEUR de la fenêtre de réinitialisation : le réglage daté `mere.fenetreReinitMinutes` lu au registre de la mère, sinon sa valeur d'attente.
  Future<Duration> fenetreReinit() async => Duration(minutes: await seuilMere(base, mrbCleFenetreReinit, DateTime.fromMillisecondsSinceEpoch(maintenantMs())));

  /// Une ligne du journal technique ; [quand] (ms) date l'événement à l'heure d'un relevé qui en est l'auteur (par défaut l'horloge de la mère).
  Future<void> evenement(String niveau, String source, String message, {int? quand}) =>
      base.exec('INSERT INTO evenements(quand,niveau,source,message) VALUES(?,?,?,?)', [quand ?? maintenantMs(), niveau, source, message]);

  /// À appeler HORS verrou (alerte venue d'une minuterie, erreur interne d'une requête).
  void evenementAsync(String niveau, String source, String message) {
    unawaited(verrou.executer(() => evenement(niveau, source, message)).catchError((Object _) {}));
  }

  /// LE JOURNAL D'APPAIRAGE (RG-12, Direction du 24/11/2026) : une ligne par événement du CRUD (code émis, modifié, annulé, expiré ; appareil appairé, modifié, révoqué ; échec
  /// nommé). Jamais le code ni un secret. Le poste de la mère le relit (`GET /admin/appairage/journal`) et en fait les notifications de la cloche ; le journal technique en garde la trace.
  Future<void> journalAppairage(String type,
      {String? ref, String? appareil, Object? etiquette, Object? role, Object? utilisateur, Object? utilisateurLibelle, Object? profil, Object? par, String? motif, String? motifCode}) async {
    String? t(Object? v) => v == null || '$v'.trim().isEmpty ? null : '$v'.trim();
    await base.exec(
        'INSERT INTO appairage_journal(quand,type,ref,appareil,etiquette,role,utilisateur,utilisateur_libelle,profil,par,motif,motif_code) VALUES(?,?,?,?,?,?,?,?,?,?,?,?)',
        [maintenantMs(), type, ref, appareil, t(etiquette), t(role), t(utilisateur), t(utilisateurLibelle), t(profil), t(par), t(motif), t(motifCode)]);
    await evenement('info', 'appairage', '${appLibelleEvenement(type)} : ${t(etiquette) ?? appareil ?? ''}${t(utilisateurLibelle) == null ? '' : ' (${t(utilisateurLibelle)})'}');
  }

  /// Un utilisateur système n'a qu'UN appairage actif (appareil non révoqué ou code en attente). [sauf] : la référence d'un code ou l'uuid d'un appareil à ignorer (modification).
  Future<void> refuserSiUtilisateurDejaAppaire(String? utilisateur, {String? sauf}) async {
    if (utilisateur == null || utilisateur.isEmpty) return;
    final app = await base.select("SELECT uuid FROM appareils WHERE utilisateur=? AND etat<>'revoque'", [utilisateur]);
    final codes = await base.select('SELECT ref FROM codes WHERE utilisateur=? AND utilise=0 AND COALESCE(annule,0)=0', [utilisateur]);
    if (app.any((a) => a['uuid'] != sauf) || codes.any((c) => c['ref'] != sauf)) {
      throw Err(409, 'utilisateur_deja_appaire', 'Cet utilisateur système a déjà un appairage actif ou un code en attente.',
          {'geste': 'Révoquer son appareil ou annuler son code, puis émettre le nouveau code'});
    }
  }

  /// L'attribution portée par un corps de requête : l'utilisateur système (identifiant de compte) et son libellé d'affichage (nom et rôle, donné par la console).
  ({String? utilisateur, String? libelle}) attributionDe(Map<String, Object?> b) {
    final u = '${b['utilisateur'] ?? ''}'.trim();
    if (u.isEmpty) return (utilisateur: null, libelle: null);
    if (!RegExp(r'^[A-Za-z0-9_.:-]{1,64}$').hasMatch(u)) throw Err(422, 'utilisateur_invalide', 'Utilisateur système invalide.', {'geste': 'Choisir l’utilisateur dans la liste'});
    final l = '${b['utilisateur_libelle'] ?? ''}'.trim();
    return (utilisateur: u, libelle: l.isEmpty ? u : (l.length > 120 ? l.substring(0, 120) : l));
  }

  // --- L'UTILISATEUR ATTRIBUÉ (Direction, 24/11/2026) -------------------------------------------------------------------------------------------
  /// L'INSTANTANÉ DE COMPTES d'un poste fileul : les fiches `utilisateurs` et `identifiants` qu'il a le droit de détenir (règle du domaine `uaComptesDuPoste` : un poste attribué, le
  /// seul compte de son utilisateur ; un poste partagé, les comptes, sans l'empreinte des comptes qui n'ouvrent pas de session sur lui). Rendu avec une version (`v`, empreinte du
  /// contenu) : le poste la renvoie au tirage suivant et ne reçoit l'instantané que s'il a changé (création, modification, révocation, changement d'attribution).
  Future<Map<String, Object?>> comptesDuPoste(Appareil app) async {
    final lignes = await base.select("SELECT collection,id,data,fieldseq,archive FROM fiches WHERE collection IN ('$uaCollectionComptes','$uaCollectionEmpreintes') ORDER BY collection,id");
    final comptes = <UaFicheCompte>[
      for (final r in lignes)
        if (r['collection'] == uaCollectionComptes) (id: '${r['id']}', data: (jsonDecode(r['data'] as String) as Map).cast<String, Object?>(), archive: (r['archive'] as int) != 0)
    ];
    final ailleurs = {
      for (final r in await base.select("SELECT utilisateur FROM appareils WHERE role='fileul' AND etat<>'revoque' AND uuid<>? AND COALESCE(utilisateur,'')<>''", [app.uuid])) '${r['utilisateur']}'
    };
    final sel = uaComptesDuPoste(utilisateurAttribue: app.utilisateur, comptes: comptes, attribuesAilleurs: ailleurs);
    final fiches = [
      for (final r in lignes)
        if ((r['collection'] == uaCollectionComptes && sel.comptes.contains(r['id'])) || (r['collection'] == uaCollectionEmpreintes && sel.empreintes.contains(r['id'])))
          {'collection': r['collection'], 'id': r['id'], 'data': jsonDecode(r['data'] as String), 'fieldseq': jsonDecode(r['fieldseq'] as String), 'archive': (r['archive'] as int) != 0}
    ];
    return {'v': sha256hex(enJson(fiches)), 'fiches': fiches};
  }

  /// La PREMIÈRE CONNEXION de l'utilisateur attribué sur son appareil (code d'appairage consommé, mot de passe défini) : datée une fois, « mot de passe défini » à oui, une ligne au
  /// journal d'appairage (RG-12, sans secret) qui devient la notification « Première connexion de X ». Sans utilisateur attribué : rien.
  Future<void> noterPremiereConnexion(String uuid) async {
    final r = await base.select('SELECT etiquette,role,utilisateur,utilisateur_libelle,profil,premiere_connexion FROM appareils WHERE uuid=?', [uuid]);
    if (r.isEmpty || '${r.first['utilisateur'] ?? ''}'.isEmpty) return;
    final a = r.first;
    if (a['premiere_connexion'] != null) {
      await base.exec('UPDATE appareils SET mdp_defini=1 WHERE uuid=?', [uuid]);
      return;
    }
    await base.exec('UPDATE appareils SET premiere_connexion=?, mdp_defini=1, code_reattribution=NULL WHERE uuid=?', [maintenantMs(), uuid]);
    await journalAppairage(appEvtPremiereConnexion,
        appareil: uuid, etiquette: a['etiquette'], role: a['role'], utilisateur: a['utilisateur'], utilisateurLibelle: a['utilisateur_libelle'], profil: a['profil']);
  }

  /// LA RÉATTRIBUTION D'UN POSTE FILEUL (décision de la Direction du 24/11/2026 : « nouveau code d'appairage à usage unique pour le nouvel utilisateur, qui définit son mot de passe à sa première
  /// connexion »). La mère tire un code, en garde l'EMPREINTE Argon2id (paramètres de production, sel aléatoire : jamais le code), remet « première connexion » et « mot de passe défini » à zéro,
  /// journalise (RG-12, sans secret : la cloche le dit) et rend le code UNE fois, à l'écran de la console. Le poste reçoit l'empreinte à son prochain tirage (`poste.code_premiere_connexion`) :
  /// le nouvel utilisateur s'y connecte avec le code, puis définit son mot de passe ; le code est consommé (usage unique) ; l'empreinte est effacée à la mère à la première connexion.
  Future<({String code})> emettreCodeReattribution(String uuid, {required String utilisateur, String? libelle, Object? etiquette, Object? profil, Object? par}) async {
    final code = codeAppairage();
    final sel = List<int>.generate(16, (_) => Random.secure().nextInt(256));
    const p = AccParametresHachage.production;
    final cle = await Argon2id(parallelism: p.parallelisme, memory: p.memoireKio, iterations: p.iterations, hashLength: p.longueur).deriveKeyFromPassword(password: code, nonce: sel);
    final fiche = <String, Object?>{
      'ref': uuid7(),
      'utilisateurId': utilisateur,
      'hash': base64.encode(await cle.extractBytes()),
      'sel': base64.encode(sel),
      'memoireKio': p.memoireKio,
      'iterations': p.iterations,
      'parallelisme': p.parallelisme,
      'longueur': p.longueur,
      'poseLe': DateTime.fromMillisecondsSinceEpoch(maintenantMs(), isUtc: true).toIso8601String(),
    };
    await base.exec('UPDATE appareils SET code_reattribution=?, premiere_connexion=NULL, mdp_defini=0 WHERE uuid=?', [jsonEncode(fiche), uuid]);
    await journalAppairage(appEvtCodeEmis,
        ref: '${fiche['ref']}', appareil: uuid, etiquette: etiquette, role: 'fileul', utilisateur: utilisateur, utilisateurLibelle: libelle, profil: profil, par: par, motif: 'réattribution du poste : code de première connexion du nouvel utilisateur');
    return (code: code);
  }

  /// L'IDENTITÉ ATTRIBUÉE qu'un téléphone affiche (nom, rôle, agent rattaché, fonction), lue de la fiche du compte à la mère ; `null` : téléphone non attribué. Jamais d'empreinte.
  Future<Map<String, Object?>?> identiteAttribuee(String? utilisateur, String? libelle) async {
    if (utilisateur == null || utilisateur.isEmpty) return null;
    final f = await lire(uaCollectionComptes, utilisateur);
    final d = f?.data ?? const <String, Object?>{};
    String? v(Object? x) => x == null || '$x'.trim().isEmpty ? null : '$x'.trim();
    return {
      'id': utilisateur,
      'nom': v(d['nomComplet']) ?? v(d['nom']) ?? v(d['identifiant']) ?? v(libelle) ?? utilisateur,
      'identifiant': ?v(d['identifiant']),
      'role': ?v(d['role']),
      'agent': ?(v(d['employeId']) ?? v(d['personnelId'])),
      'fonction': ?v(d['fonction']),
      'libelle': ?v(libelle),
    };
  }

  /// RG-01 — LA SÉRIE DES CODES DE DOSSIER EST ANNUELLE (lot 0, E3830) : un compteur PAR ANNÉE, `next_patient_<AAAA>`. Une année qui n'a pas encore de
  /// compteur commence au-dessus de ce que la mère sait déjà d'elle (codes de cette année détenus, plages de cette année allouées), donc à 1 pour une année
  /// neuve : la série repart à 1 au changement d'année, et un code attribué n'est jamais réattribué.
  static String cleSeriePatients(int annee) => 'next_patient_$annee';

  Future<int> _debutSeriePatients(int annee) async {
    final v = await base.meta(cleSeriePatients(annee));
    if (v != null) return int.parse(v);
    var max = 0;
    for (final r in await base.select("SELECT ${base.champJson('data', 'code')} AS c FROM fiches WHERE collection='patients'")) {
      final c = lireCodePatient(r['c']);
      if (c != null && int.parse(c.annee) == annee % 100 && c.rang > max) max = c.rang;
    }
    final f = (await base.select("SELECT CAST(COALESCE(MAX(fin),0) AS BIGINT) AS f FROM plages WHERE nom='patients' AND annee=?", [annee])).first['f'] as int;
    return (f > max ? f : max) + 1;
  }

  /// Réserve [taille] rangs CONSÉCUTIFS de la série [annee], à partir d'au moins [minimum]. Sans transaction propre : l'appelant la tient.
  Future<int> reserverRangsPatients(int annee, int taille, int minimum) async {
    var debut = await _debutSeriePatients(annee);
    if (minimum > debut) debut = minimum;
    await base.poserMeta(cleSeriePatients(annee), debut + taille);
    return debut;
  }

  /// L'année demandée pour une plage de dossiers : celle que le poste demandeur donne (l'année de création des dossiers qu'il va coder), sinon l'année en cours.
  static int anneePlage(Object? annee) {
    final a = int.tryParse('${annee ?? ''}'.split('.').first);
    return a != null && a >= 2000 && a <= 2099 ? a : DateTime.now().year;
  }

  /// Alloue une plage de numéros de dossier à [appareil] (RG-01). [minimum] : le plus petit rang acceptable (le poste demandeur connaît ses propres dossiers ;
  /// une plage qui commencerait en dessous réattribuerait un code déjà donné).
  /// Un carnet de numéros PAR NOM : les dossiers patients gardent `next_patient` (inchangé) ; chaque autre série (bons de besoins, commandes : 16/11/2026) a son propre compteur,
  /// de sorte qu'une plage de bons ne brûle aucun numéro de dossier.
  /// Une plage de DOSSIERS appartient à UNE année ([annee], l'année courante à défaut) : ses codes ne servent qu'aux dossiers créés cette année-là.
  Future<Map<String, Object?>> allouerPlage(String appareil, Object nom, int taille, int minimum, {Object? annee}) => base.tx(() async {
        // Les plages déjà attribuées : le contrôle de chevauchement et la reprise lisent la même table.
        Future<List<PlageNumeros>> attribuees() async => [
              for (final r in await base.select('SELECT appareil, nom, debut, fin, annee FROM plages')) PlageNumeros.depuis(r)!,
            ];
        // Un refus NOMMÉ : une plage ne se superpose jamais à une autre de la même série et de la même année (deux postes produiraient le même numéro).
        Future<void> verifier(int debut, int fin, int? an) async {
          final r = refusChevauchementPlage(await attribuees(), nom: '$nom', annee: an, debut: debut, fin: fin);
          if (r != null) throw Err(409, r.code, r.motif, {'geste': r.geste, ...r.extra});
        }

        if ('$nom' == 'patients') {
          final a = anneePlage(annee);
          final debut = await reserverRangsPatients(a, taille, minimum);
          final fin = debut + taille - 1;
          await verifier(debut, fin, a);
          await base.exec('INSERT INTO plages(appareil,nom,debut,fin,annee) VALUES(?,?,?,?,?)', [appareil, nom, debut, fin, a]);
          return {'debut': debut, 'fin': fin, 'annee': a};
        }
        // Une série NOMMÉE à remise annuelle demande sa plage POUR UNE ANNÉE : un carnet par nom ET par année (la série repart à 1), la plage porte son année. Sans année demandée, la règle d'avant
        // (un carnet par nom, plage sans année) reste valable pour les séries qui ne se remettent pas à 1.
        final an = annee == null ? null : anneePlage(annee);
        final cle = an == null ? 'next_plage_$nom' : 'next_plage_${nom}_$an';
        var debut = await base.metaInt(cle);
        if (debut < 1) debut = debutProchainePlage(await attribuees(), nom: '$nom', annee: an);
        if (minimum > debut) debut = minimum;
        // UNE PLAGE DE SECOURS D'UN REGISTRE (10/12/2026) commence au-dessus de tout rang que la mère a déjà donné cette année (un numéro ne se réattribue jamais).
        final cReg = an == null ? null : carnetsRegistres['$nom'];
        if (cReg != null && an != null) {
          final fiches = [for (final x in await base.select('SELECT data FROM fiches WHERE collection=?', [cReg.collection])) (jsonDecode(x['data'] as String) as Map).cast<String, Object?>()];
          final m = registreRangMaximal(cReg.regle, fiches, annee: an) + 1;
          if (m > debut) debut = m;
        }
        final fin = debut + taille - 1;
        await verifier(debut, fin, an);
        await base.poserMeta(cle, fin + 1);
        if (an == null) {
          await base.exec('INSERT INTO plages(appareil,nom,debut,fin) VALUES(?,?,?,?)', [appareil, nom, debut, fin]);
          return {'debut': debut, 'fin': fin};
        }
        await base.exec('INSERT INTO plages(appareil,nom,debut,fin,annee) VALUES(?,?,?,?,?)', [appareil, nom, debut, fin, an]);
        return {'debut': debut, 'fin': fin, 'annee': an};
      });

  Future<num> reserve(String article) async =>
      (await base.select('SELECT CAST(COALESCE(SUM(reste),0) AS BIGINT) AS s FROM baux WHERE article=?', [article])).first['s'] as num;

  Future<int> seqMax() async => (await base.select('SELECT CAST(COALESCE(MAX(seq),0) AS BIGINT) AS s FROM operations')).first['s'] as int;

  // --- le cœur : une opération → un résultat NOMMÉ -----------------------------------------------
  Future<Map<String, Object?>> traiter(Map op, Appareil app) async {
    final id = op['id'];
    final collection = op['collection'] as String;
    final fam = familles[collection];
    Map<String, Object?> refus(String code, String motif, String geste) =>
        {'id': id, 'statut': 'refusee', 'code': code, 'motif': motif, 'geste': geste};
    if (fam == null) return refus('collection_inconnue', 'Collection inconnue : $collection', 'Mettre le poste à jour');
    final type = op['type'];
    if (type == 'supprimer') return refus('suppression_interdite', 'Aucune suppression physique (RG-14).', 'Archiver la fiche');
    if (fam == 'R' && app.role != 'mere') {
      return refus('droit_refuse', 'Un référentiel ne se modifie qu’à la console de la mère.', 'Demander la modification à l’administrateur');
    }
    final ficheId = op['fiche'] as String;
    final champsOp = ((op['champs'] ?? {}) as Map).cast<String, Object?>();
    // AN (23/11/2026) : l'action d'un plan de travail qui désigne un budget par sa référence PROVISOIRE (numérotée depuis par la mère) désigne sa référence DÉFINITIVE : la traduction se fait au passage du pont.
    if (collection == ptaCollectionActions && gestionReferenceProvisoire(champsOp['budgetReference'])) {
      final trad = await base.select("SELECT data FROM fiches WHERE collection='budgets' AND ${base.champJson('data', 'referenceProvisoire')}=?", ['${champsOp['budgetReference']}'.trim()]);
      if (trad.isNotEmpty) champsOp['budgetReference'] = (jsonDecode(trad.first['data'] as String) as Map)['reference'];
    }
    // Lot IMP-C : le verdict d'une demande d'import n'appartient qu'à la mère. Un fileul qui dépose une demande « déjà appliquée », ou qui réécrit l'état ou le verdict d'une demande
    // déposée (pour la remettre en attente et la faire rejouer, ou pour se délivrer son propre verdict), est refusé en le nommant — la règle est celle du domaine, jamais recopiée.
    final f = await lire(collection, ficheId);
    if (collection == demandesImportCollection && app.role != 'mere') {
      if (f != null) {
        final a = await base.select("SELECT appareil FROM operations WHERE collection='demandesImport' AND fiche=? AND type='creer' ORDER BY seq LIMIT 1", [ficheId]);
        if (a.isNotEmpty && a.first['appareil'] != app.uuid) {
          return refus('demande_d_un_autre_poste', 'Cette demande d’import appartient à un autre poste : elle n’est ni lisible ni modifiable ici.', 'Déposer sa propre demande');
        }
      }
      // L'état que la mère détient : un fileul ne retire sa demande (`retiree`) que tant qu'elle attend.
      final r = refusDemandeImportDuFileul('${type == 'creer' ? 'creer' : 'modifier'}', champsOp, etatActuel: f == null || '${f.data['etat'] ?? ''}'.isEmpty ? null : '${f.data['etat']}');
      if (r != null) return refus(r[0], r[1], r[2]);
    }
    // L'UTILISATEUR ATTRIBUÉ (24/11/2026) : un poste fileul attribué n'écrit que l'empreinte du mot de passe de SON utilisateur ; l'empreinte d'un compte révoqué ne s'accepte de
    // personne. Refus nommé (règle du domaine), journal technique sans secret (le compte et le poste, jamais l'empreinte).
    if (collection == uaCollectionEmpreintes && app.role == 'fileul') {
      final compte = await lire(uaCollectionComptes, ficheId);
      final r = uaRefusEmpreinteDuPoste(utilisateurAttribue: app.utilisateur, compteId: ficheId, compte: compte?.data, compteArchive: compte?.archive ?? false);
      if (r != null) {
        await evenement('alerte', 'comptes', '${r.code} : empreinte du compte $ficheId refusée (poste ${app.uuid})');
        return refus(r.code, r.motif, r.geste);
      }
    }

    // LES AFFECTATIONS DU MODULE RH (lot 6, 24/11/2026) : un téléphone n'en écrit jamais ; d'un poste, la mère relit le droit puis applique les règles du domaine (jamais recopiées ici).
    if (rhCollectionsActivite.contains(collection)) {
      if (app.role == 'mobile') return refus('droit_refuse', 'Un téléphone n’écrit pas d’affectation de poste.', 'Faire le geste depuis un poste');
      final r = await traiterAffectationRh(op, app, collection, ficheId, '$type', champsOp, f);
      if (r != null) return r;
    }

    // L'HOSPITALISATION (23/11/2026) : soins, ordres, prescriptions et administrations d'un poste. La mère applique les règles du domaine (droit relu, acte fait jamais défait, double administration,
    // version d'un ordre, annulation) ; elle ne les recopie pas.
    if (hosCollectionsFusion.contains(collection) && app.role != 'mobile' && (type == 'creer' || type == 'modifier' || type == 'archiver') &&
        (collection != 'taches' || '${champsOp['type'] ?? f?.data['type'] ?? ''}' == 'acte') && (collection != 'prescriptions' || ('${champsOp['origine'] ?? ''}' != 'mobile' && '${f?.data['origine'] ?? ''}' != 'mobile'))) {
      final r = await traiterHospitalisation(op, app, collection, ficheId, '$type', champsOp, f);
      if (r != null) return r;
    }

    // CIRCUITS D'ACHAT (16/11/2026) : la mère REFAIT le contrôle de l'état d'un bon. Un poste ne régresse jamais un état, n'écrit jamais un arbitrage (il le dépose) et n'écrit pas
    // l'aval d'un arbitrage que la mère ne détient pas. La règle est celle du domaine, jamais recopiée.
    if (collectionsCircuitAchat.contains(collection) && app.role != 'mere' && ((type == 'creer' && f == null) || type == 'modifier')) {
      final etatActuel = f?.data[champEtatCircuit(collection)];
      final r = refusCircuitAchat(collection, '$type', champsOp, etatActuel: etatActuel);
      if (r != null) return refus(r.code, r.motif, r.geste);
    }

    // LE PLAN DE TRAVAIL ANNUEL (lot PTA, 17/11/2026) : la mère REFAIT le contrôle d'un poste. Un en-tête ne naît qu'en brouillon ou soumis, l'adoption et la clôture (états et champs) ne
    // s'écrivent que par le dépôt du détenteur du geste (appliqué ici sous le rôle de son auteur), un plan ne recule pas ; le programme d'une action d'un plan adopté ne se réécrit pas.
    // Les règles sont celles du domaine, jamais recopiées.
    if (collection == ptaCollectionPlans && app.role != 'mere' && ((type == 'creer' && f == null) || type == 'modifier')) {
      final r = refusPlanTravail('$type', champsOp, etatActuel: f?.data['etat']);
      if (r != null) return refus(r.code, r.motif, r.geste);
    }
    if (collection == ptaCollectionActions && app.role != 'mere' && ((type == 'creer' && f == null) || type == 'modifier')) {
      final source = f?.data ?? champsOp;
      final annee = int.tryParse('${source['exercice'] ?? ''}');
      final version = int.tryParse('${source['planVersion'] ?? ''}');
      if (annee != null && version != null) {
        final plans = [
          for (final r in await base.select("SELECT data FROM fiches WHERE collection=? AND archive=0", [ptaCollectionPlans])) (jsonDecode(r['data'] as String) as Map).cast<String, Object?>()
        ];
        final r = refusActionPta('$type', champsOp, actuelle: f?.data, plan: ptaPlanVersion(plans, annee, version));
        if (r != null) return refus(r.code, r.motif, r.geste);
      }
    }

    // LE PLANNING (décision 12 du 17/11/2026) : la mère REFAIT le contrôle d'un poste. Une pièce ou une vacation ne naît pas déjà validée, la validation ne s'écrit pas (elle se dépose : la mère
    // l'applique sous le rôle de l'auteur), une validation ne se défait pas, une vacation validée ne se réécrit pas. La règle est celle du domaine, jamais recopiée.
    if (planningCollectionsSync.contains(collection) && app.role != 'mere' && ((type == 'creer' && f == null) || type == 'modifier')) {
      final r = refusPlanningRh(collection, '$type', champsOp, actuelle: f?.data);
      if (r != null) return refus(r.code, r.motif, r.geste);
    }

    // LA CAISSE PAR SESSIONS (BK, 23/11/2026) : la mère refuse au REJEU un encaissement (versement, mouvement) daté APRÈS la clôture de sa session. La règle est celle du domaine, jamais recopiée.
    if ((collection == 'versements' || collection == 'mouvementsCaisse') && app.role != 'mere' && type == 'creer' && f == null && '${champsOp['sessionId'] ?? ''}'.isNotEmpty) {
      final rs = await base.select('SELECT data FROM fiches WHERE collection=? AND id=?', ['sessionsCaisse', '${champsOp['sessionId']}']);
      final session = rs.isEmpty ? null : (jsonDecode(rs.first['data'] as String) as Map).cast<String, Object?>();
      final r = refusRejeuSessionCloturee(collection, champsOp, session);
      if (r != null) return refus(r.code, r.motif, r.geste ?? '');
    }

    // LES FICHES D'AIDE (17/11/2026) : la mère REFAIT le contrôle d'un poste. La validation (statut, validateur, date, professionnel) ne s'écrit que sur la mère, et une fiche validée ne se réécrit
    // pas (on la révise). La règle est celle du domaine, jamais recopiée.
    if (collection == colFichesAide && app.role != 'mere' && ((type == 'creer' && f == null) || type == 'modifier')) {
      final r = refusEcritureFicheAide('$type', champsOp, actuelle: f?.data);
      if (r != null) return refus(r.code, r.motif, r.geste);
    }

    // LA FACTURE À UNE ENTREPRISE (17/11/2026) : la mère seule l'écrit. Un poste (fileul, mobile) est refusé en nommant le geste : il dépose une demande, la mère l'applique sous son rôle. La règle est
    // celle du domaine, jamais recopiée.
    final reserveFt = refusEcritureFactureTiers(collection, mere: app.role == 'mere', champs: champsOp, actuelle: f?.data);
    if (reserveFt != null) return refus(reserveFt.code, reserveFt.motif, reserveFt.geste);
    // BE 8 : une pièce émise née des lignes ne se réécrit jamais (montants, tiers, lignes figés) ; son numéro ne change que de provisoire à définitif, une fois. La mère refait le contrôle du poste.
    if (collection == 'facturesTiers' && type == 'modifier' && f != null) {
      final r = tiersRefusRejeu(f.data, {...f.data, ...champsOp});
      if (r != null) return refus(r['code']!, r['motif']!, r['geste']!);
    }

    // L0 : une version de paramètre est une fiche IMMUABLE. La mère REFAIT le contrôle du poste (même fonction, domaine) : version croissante, type, date d'effet,
    // valeur déjà utilisée par une pièce (usages relevés des postes), téléphone interdit pour un paramètre réservé. Un refus est nommé, jamais avalé.
    if (collection == parCollectionParametres) {
      if (type != 'creer') return refus('version_immuable', 'Une version de paramètre ne se réécrit jamais : on ajoute une version.', 'Ajouter une nouvelle version avec sa date d’effet');
      if (f != null) return refus('fiche_existe', 'Cette version existe déjà.', 'Aucun');
      final existantes = [
        for (final r in await base.select("SELECT data FROM fiches WHERE collection=?", [parCollectionParametres]))
          (jsonDecode(r['data'] as String) as Map).cast<String, Object?>()
      ].where((d) => d['cle'] == champsOp['cle']).toList();
      final usages = [
        for (final r in await base.select("SELECT data FROM fiches WHERE collection=?", [parCollectionUsages])) (jsonDecode(r['data'] as String) as Map).cast<String, Object?>()
      ];
      final r = Parametres.validerChamps(champsOp, existantes, usages);
      if (r != null) return refus(r.code, r.motif, r.geste);
    }

    if (fam == 'D') {
      if (type == 'creer') {
        if (app.role != 'mere') return refus('droit_refuse', 'Le stock initial s’ouvre à la console de la mère.', 'Contacter l’administrateur');
        final seq = await journaliser(op, champsOp, app.uuid);
        await ecrire(collection, ficheId, Fiche({'qte': nb(champsOp['qte'])}, {'qte': seq}, false));
        return {'id': id, 'statut': 'acceptee', 'seq': seq};
      }
      if (type == 'sortie') {
        if (f == null) return refus('fiche_inconnue', 'Article inconnu : $ficheId', 'Vérifier la référence');
        final q = nb(champsOp['qte']);
        final bail = await base.select('SELECT reste FROM baux WHERE appareil=? AND article=?', [app.uuid, ficheId]);
        var surBail = false;
        if (op['bail'] == true && bail.isNotEmpty && (bail.first['reste'] as num) >= q) {
          await base.exec('UPDATE baux SET reste=reste-? WHERE appareil=? AND article=?', [q, app.uuid, ficheId]);
          surBail = true;
        } else {
          final dispo = (f.data['qte'] as num) - await reserve(ficheId);
          if (dispo < q) {
            return refus('invariant_viole', 'Stock insuffisant pour $ficheId : disponible $dispo, demandé $q (RG-03).',
                'Réduire la quantité ou attendre un réapprovisionnement');
          }
        }
        f.data['qte'] = (f.data['qte'] as num) - q;
        final seq = await journaliser(op, {'qte': q}, app.uuid);
        f.fieldseq['qte'] = seq;
        await ecrire(collection, ficheId, f);
        return {'id': id, 'statut': 'acceptee', 'seq': seq, 'surBail': surBail};
      }
      return refus('type_invalide', 'Opération non prévue sur le stock : $type', 'Utiliser une sortie');
    }

    if (fam == 'B') {
      if (type != 'creer') return refus('journal_immuable', 'Un journal ne se modifie pas : on ajoute une ligne.', 'Ajouter une nouvelle ligne');
      // Lot OCR-C : deux postes qui lisent le même scan avec le même moteur créent la même version (identifiant déterministe) : la seconde création est ACCEPTÉE SANS EFFET.
      if (f != null && collection == 'lecturesOcr') return {'id': id, 'statut': 'acceptee', 'seq': await seqMax(), 'rejeu': true};
      if (f != null) return refus('fiche_existe', 'Cette ligne existe déjà.', 'Aucun');
      final seq = await journaliser(op, champsOp, app.uuid);
      await ecrire(collection, ficheId, Fiche({...champsOp}, {for (final k in champsOp.keys) k: seq}, false));
      return {'id': id, 'statut': 'acceptee', 'seq': seq};
    }

    // A, C et R : fusion par champ
    // LES NUMÉROS DES BONS M10 ET DES FACTURES À LA COMPAGNIE (raccord du 07/12/2026), comme les codes de dossier : un numéro DÉFINITIF venu d'un fileul doit appartenir à une plage
    // réservée à CE poste, et n'être porté par aucune autre fiche. Sinon : refus nommé (`numero_hors_plage`, `doublon_numero`), et le conflit est consigné pour la synchronisation.
    final carnetControle = plagesCarnetsControles[collection];
    if (carnetControle != null &&
        app.role != 'mere' &&
        (type == 'creer' || type == 'modifier') &&
        champsOp.containsKey(carnetControle.champ) &&
        !(f != null && enJson(f.data[carnetControle.champ]) == enJson(champsOp[carnetControle.champ]))) {
      final autres = <Object?>[
        for (final r in await base.select('SELECT id, data FROM fiches WHERE collection=?', [collection]))
          if (r['id'] != ficheId) (jsonDecode(r['data'] as String) as Map)[carnetControle.champ]
      ];
      final hors = refusNumeroHorsPlage(collection, champsOp[carnetControle.champ],
          appareil: app.uuid, plages: [for (final p in await base.select('SELECT appareil, nom, debut, fin, annee FROM plages')) PlageNumeros.depuis(p)!], numerosDesAutresFiches: autres);
      if (hors != null) {
        await base.exec('INSERT INTO conflits(collection,fiche,champ,a,b,appareil) VALUES(?,?,?,?,?,?)',
            [collection, ficheId, hors.code, enJson(champsOp[carnetControle.champ]), enJson(app.uuid), app.uuid]);
        return refus(hors.code, hors.motif, hors.geste);
      }
    }
    if (type == 'creer') {
      // REJEU IDEMPOTENT : le jeu d'origine existe à l'identique sur tous les postes (mère comprise, mêmes identifiants). Deux postes qui le créent avant de s'être parlé font UNE fiche :
      // la seconde création, STRICTEMENT identique à ce que la mère détient (chaque champ proposé y est déjà, fiche non archivée), est acceptée sans effet. Un contenu qui diffère reste refusé.
      if (f != null && !f.archive && champsOp.entries.every((e) => enJson(f.data[e.key]) == enJson(e.value))) {
        return {'id': id, 'statut': 'acceptee', 'seq': await seqMax(), 'rejeu': true};
      }
      // BB 1-2 (23/11/2026) : l'identité d'une commande se lit dans son CONTENU (identifiant déduit de l'empreinte). Deux postes qui écrivent la même commande (même fournisseur, même jour, mêmes lignes) font UNE fiche :
      // la seconde création est FUSIONNÉE (acceptée sans effet) et le poste adopte la référence que la mère détient (`champNumero`). Une empreinte différente sous le même identifiant reste refusée.
      if (f != null && !f.archive && collection == 'commandes' && champsOp['empreinte'] != null && f.data['empreinte'] == champsOp['empreinte']) {
        return {'id': id, 'statut': 'acceptee', 'seq': await seqMax(), 'rejeu': true, 'fusion': true, 'numero': ?f.data['reference'], 'champNumero': 'reference'};
      }
      // AN (23/11/2026) : budget, bien et couverture ont une identité COMMUNE par le contenu. La même fiche écrite par un second poste (créée avant qu'il ait vu la première) est une MODIFICATION : fusion champ à
      // champ, la première valeur reçue est gardée, une valeur différente devient un CONFLIT NOMMÉ (`fusionnee`), jamais un écrasement. La référence propre au poste n'entre pas dans la fusion.
      if (f != null && !f.archive && collectionsIdentiteContenu.contains(collection)) {
        return traiter({...op, 'type': 'modifier', 'vu': <String, Object?>{}, 'champs': {...champsOp}..remove('reference')..remove('referenceProvisoire')}, app);
      }
      if (f != null) return refus('fiche_existe', 'Cette fiche existe déjà.', 'Aucun');
      final champs = {...champsOp};
      String? numero;
      if (collection == 'patients') {
        final code = '${champs['code'] ?? ''}';
        final m = reCodePatient.firstMatch(code);
        if (code.isEmpty || code.startsWith('PROV-')) {
          // L'année du code est celle de la CRÉATION du dossier (sa date, sinon l'horloge du geste), pas celle du jour où il est synchronisé (lot 0, E3830).
          final annee = anneeCreationDossier(champs['dateCreation'], nb(op['hlc']).toInt() == 0 ? maintenantMs() : nb(op['hlc']).toInt());
          var n = await reserverRangsPatients(annee, 1, 0);
          // Un dossier provisoire n'est jamais refusé pour un code que la mère choisit elle-même : un rang déjà pris (dossier de la mère d'avant les séries) est sauté.
          while ((await base.select("SELECT 1 FROM fiches WHERE collection='patients' AND ${base.champJson('data', 'code')}=?", [codePatient(n, annee)])).isNotEmpty) {
            n = await reserverRangsPatients(annee, 1, n + 1);
          }
          champs['code'] = codePatient(n, annee);
          numero = '${champs['code']}';
        } else if (m == null) {
          return refus('numero_invalide', 'Code patient mal formé : $code', 'Laisser le poste attribuer le code');
        } else {
          final n = int.parse(m.group(1)!);
          // La MÈRE fait foi : ses dossiers déjà existants (d'avant les plages) ne sont pas refusés ; l'unicité du code est contrôlée juste après.
          // La plage doit être de la MÊME ANNÉE que le code : un rang d'une plage 2026 ne code pas un dossier de 2027 (séries annuelles, E3830).
          final ok = app.role == 'mere'
              ? [1]
              : await base.select('SELECT 1 FROM plages WHERE appareil=? AND nom=? AND debut<=? AND fin>=? AND annee % 100 = ?', [app.uuid, 'patients', n, n, int.parse(m.group(2)!)]);
          if (ok.isEmpty) return refus('numero_hors_plage', 'Le code $code n’appartient pas à la plage de ce poste.', 'Demander une nouvelle plage');
        }
        final dup = await base.select("SELECT 1 FROM fiches WHERE collection='patients' AND ${base.champJson('data', 'code')}=?", ['${champs['code']}']);
        if (dup.isNotEmpty) return refus('doublon_numero', 'Code patient déjà attribué : ${champs['code']}', 'Demander une nouvelle plage');
      }
      // BE 8 (23/11/2026) : la MÈRE attribue le rang DÉFINITIF d'une facture à un tiers créée sur un poste (numéro provisoire `FT-AAAA-PROV-…`) ; un numéro définitif ne se réécrit jamais.
      String? champNumero;
      if (collection == 'facturesTiers' && tiersNumeroProvisoire(champs['numero'])) {
        final refs = <Object?>[
          for (final r in await base.select("SELECT data FROM fiches WHERE collection='facturesTiers'")) (jsonDecode(r['data'] as String) as Map)['numero']
        ];
        final def = tiersNumeroDefinitifDe('${champs['numero']}', refs);
        if (def != null) {
          champs['numero'] = def;
          numero = def;
          champNumero = 'numero';
        }
      }
      // BB 1-3 (23/11/2026) : la MÈRE numérote aussi les commandes par le service. Une commande créée avec une référence PROVISOIRE (plage épuisée hors ligne, `BC-AAAA-PROV-…`) reçoit son rang
      // DÉFINITIF ici : tiré du carnet `commandes` de la mère (jamais dans une plage déjà allouée à un poste), au-dessus du plus grand rang déjà écrit. Unique par construction : plus de simple marquage.
      if (collection == 'commandes' && commandeReferenceProvisoire(champs['reference'])) {
        final an = commandeAnneeProvisoire(champs['reference'])!;
        final refs = <Object?>[
          for (final r in await base.select("SELECT data FROM fiches WHERE collection='commandes'")) (jsonDecode(r['data'] as String) as Map)['reference']
        ];
        final cle = 'next_plage_commandes_$an';
        var debut = await base.metaInt(cle);
        if (debut < 1) {
          debut = debutProchainePlage([for (final r in await base.select('SELECT appareil, nom, debut, fin, annee FROM plages')) PlageNumeros.depuis(r)!], nom: 'commandes', annee: an);
        }
        final mini = commandeRangMinimalDefinitif(an, refs);
        if (mini > debut) debut = mini;
        await base.poserMeta(cle, debut + 1);
        final def = commandeReferenceDefinitive(an, debut);
        champs['reference'] = def;
        numero = def;
        champNumero = 'reference';
      }
      // AN (23/11/2026) : la MÈRE attribue aussi le rang DÉFINITIF d'un budget (`BG-AAAA-NNN`, par exercice) et d'un bien (`IM-NNN`) créés sur un fileul sous une référence PROVISOIRE (`BG-AAAA-P<poste>-nnn`) ;
      // elle garde la provisoire sur la fiche (`referenceProvisoire`) pour que les fiches qui la désignent soient traduites au passage du pont. Une référence définitive ne se réécrit jamais.
      if (collectionsIdentiteContenu.contains(collection) && gestionReferenceProvisoire(champs['reference'])) {
        final refs = <Object?>[for (final r in await base.select('SELECT data FROM fiches WHERE collection=?', [collection])) (jsonDecode(r['data'] as String) as Map)['reference']];
        final def = gestionReferenceDefinitiveDe(collection, champs, refs);
        if (def != null) {
          champs['referenceProvisoire'] = champs['reference'];
          champs['reference'] = def;
          numero = def;
          champNumero = 'reference';
        }
      }
      // LES REGISTRES NUMÉROTÉS (décision de l'utilisateur du 10/12/2026 : naissances, avortements, SONU, accouchements, décès) : un poste rattaché écrit un numéro PROVISOIRE ; la MÈRE
      // attribue ici le rang DÉFINITIF (le plus grand de l'année, archives comprises, + 1 : séquentiel, sans trou, jamais réattribué) et le poste l'adopte par le flux. Un numéro
      // définitif venu d'un poste qui en double un autre n'est jamais renuméroté en silence : la fiche est gardée, le doublon est CONSIGNÉ (`conflits`). Règles : `tout_synchroniser.dart`.
      Map<String, Object?>? numeros;
      if (registresNumerotes.containsKey(collection)) {
        final existantes = <Map<String, Object?>>[
          for (final r in await base.select('SELECT id, data FROM fiches WHERE collection=?', [collection]))
            if (r['id'] != ficheId) (jsonDecode(r['data'] as String) as Map).cast<String, Object?>()
        ];
        // Les PLAGES DE SECOURS des postes (10/12/2026) : un rang réservé à un poste n'est jamais donné par la mère.
        final plagesR = [for (final p in await base.select('SELECT appareil, nom, debut, fin, annee FROM plages')) PlageNumeros.depuis(p)!];
        final defs = registreNumerosDefinitifs(collection, champs, existantes,
            maintenant: DateTime.fromMillisecondsSinceEpoch(nb(op['hlc']).toInt() == 0 ? maintenantMs() : nb(op['hlc']).toInt()), plagesReservees: plagesR);
        if (defs.isNotEmpty) {
          champs.addAll(defs);
          numeros = defs;
          final premier = registresNumerotes[collection]!.firstWhere((r) => defs.containsKey(r.champ)).champ;
          numero = '${defs[premier]}';
          champNumero = premier;
        }
        for (final e in registreNumerosEnDoublon(collection, champs, existantes).entries) {
          await base.exec('INSERT INTO conflits(collection,fiche,champ,a,b,appareil) VALUES(?,?,?,?,?,?)', [collection, ficheId, 'doublon_numero', enJson(e.value), enJson(e.key), app.uuid]);
          await evenement('alerte', 'synchronisation', 'Numéro de registre en double : ${e.value} (« $collection », champ ${e.key}) — fiche $ficheId gardée, conflit consigné.');
        }
      }
      String? doublon;
      if (collection == 'patients' && champs['nom'] != null && '${champs['nom']}'.isNotEmpty && champs['naissance'] != null && '${champs['naissance']}'.isNotEmpty) {
        final nomK = '${champs['nom']}'.trim().toLowerCase();
        for (final r in await base.select("SELECT id,data FROM fiches WHERE collection='patients'")) {
          final d = (jsonDecode(r['data'] as String) as Map);
          if ('${d['nom'] ?? ''}'.trim().toLowerCase() == nomK && '${d['naissance'] ?? ''}' == '${champs['naissance']}') {
            doublon = r['id'] as String;
            break;
          }
        }
      }
      final seq = await journaliser(op, champs, app.uuid);
      await ecrire(collection, ficheId, Fiche(champs, {for (final k in champs.keys) k: seq}, false));
      if (doublon != null) {
        await base.exec('INSERT INTO conflits(collection,fiche,champ,a,b,appareil) VALUES(?,?,?,?,?,?)',
            [collection, ficheId, 'doublon_possible', enJson(doublon), enJson(ficheId), app.uuid]);
      }
      return {'id': id, 'statut': 'acceptee', 'seq': seq, 'numero': ?numero, 'champNumero': ?champNumero, 'numeros': ?numeros, 'doublon_possible': ?doublon};
    }
    if (f == null) return refus('fiche_inconnue', 'Fiche inconnue : $ficheId', 'Rafraîchir le poste');
    if (type == 'archiver' || type == 'restaurer') {
      f.archive = type == 'archiver';
      final seq = await journaliser(op, {}, app.uuid);
      await ecrire(collection, ficheId, f);
      return {'id': id, 'statut': 'acceptee', 'seq': seq};
    }
    if (type == 'modifier') {
      if (f.archive) return refus('fiche_archivee', 'La fiche est archivée : restaurez-la d’abord (RG-14).', 'Restaurer la fiche');
      if (fam == 'C' && (f.data['emise'] == true)) {
        return refus('piece_emise_immuable', 'Une pièce émise ne se réécrit jamais : émettre un avoir.', 'Établir une pièce de correction');
      }
      final appliques = <String, Object?>{};
      final conflits = <Map<String, Object?>>[];
      final vu = ((op['vu'] ?? {}) as Map);
      for (final e in champsOp.entries) {
        final dejaVu = nb(vu[e.key]);
        final courant = (f.fieldseq[e.key] == null) ? 0 : nb(f.fieldseq[e.key]);
        if (courant > dejaVu && enJson(f.data[e.key]) != enJson(e.value)) {
          final r = await base.select('INSERT INTO conflits(collection,fiche,champ,a,b,appareil) VALUES(?,?,?,?,?,?) RETURNING id',
              [collection, ficheId, e.key, enJson(f.data[e.key]), enJson(e.value), app.uuid]);
          conflits.add({'conflit': r.first['id'], 'champ': e.key});
        } else {
          appliques[e.key] = e.value;
        }
      }
      int? seq;
      if (appliques.isNotEmpty) {
        seq = await journaliser(op, appliques, app.uuid);
        for (final k in appliques.keys) {
          f.data[k] = appliques[k];
          f.fieldseq[k] = seq;
        }
        await ecrire(collection, ficheId, f);
      }
      return conflits.isNotEmpty
          ? {'id': id, 'statut': 'fusionnee', 'seq': seq, 'conflits': conflits}
          : {'id': id, 'statut': 'acceptee', 'seq': seq};
    }
    return refus('type_invalide', 'Type d’opération inconnu : $type', 'Mettre le poste à jour');
  }

  // --- authentification ---------------------------------------------------------------------------
  /// LES EN-TÊTES D'UNE REQUÊTE DU CANAL LOCAL CHIFFRÉ (10/12/2026) : le jeton et le format des données voyagent DANS l'enveloppe ; pour une telle requête, seuls ceux-là comptent
  /// (un en-tête clair joint à l'enveloppe est ignoré).
  final Expando<Map<String, String?>> _entetesCanal = Expando<Map<String, String?>>('entetesCanal');

  /// L'en-tête [nom] d'une requête : celui de l'enveloppe pour une requête du canal, sinon celui de HTTP.
  String? entete(HttpRequest req, String nom) {
    final c = _entetesCanal[req];
    return c != null ? c[nom] : req.headers.value(nom);
  }

  /// OUVRE une enveloppe du canal local : mode `jeton` (appareil appairé : clé dérivée de l'empreinte de son jeton, gardée par la mère) ou `code` (appairage : clé dérivée du code,
  /// essayée sur les seuls codes de poste ouverts). Refus nommés, sans rien révéler : `enveloppe_invalide`, `appareil_inconnu`, `enveloppe_illisible`, `code_invalide`.
  Future<({Map<String, Object?> charge, Enveloppes env, String id, String appareil, bool modeCode})> ouvrirCanalLocal(Map<String, Object?> b) async {
    final id = '${b['id'] ?? ''}', appareil = '${b['appareil'] ?? ''}';
    if (id.isEmpty || appareil.isEmpty || b['dir'] != dirLocalVersMere || b['nonce'] is! String || b['ct'] is! String || '${b['ct']}'.length > 64 * 1024 * 1024) {
      throw Err(400, 'enveloppe_invalide', 'Enveloppe du canal local mal formée.', {'geste': 'Mettre à jour ce poste (la même version que la mère)'});
    }
    Future<Map<String, Object?>?> essayer(Enveloppes env) async {
      try {
        return await env.dechiffrer(b);
      } catch (_) {
        return null;
      }
    }

    if (b['mode'] == 'code') {
      final codes = await verrou.executer(() async => [
            for (final r in await base.select("SELECT code FROM codes WHERE utilise=0 AND COALESCE(annule,0)=0 AND (pour_appareil IS NULL OR pour_appareil='' OR pour_appareil=?)", [appareil]))
              '${r['code']}'
          ]);
      // Puis les codes récemment consommés ou annulés : l'appairage rend alors son refus NOMMÉ (`code_utilise`, `code_annule`), chiffré, comme avant.
      final recents = await verrou.executer(() async => [
            for (final r in await base.select('SELECT code FROM codes WHERE NOT (utilise=0 AND COALESCE(annule,0)=0) ORDER BY ref DESC LIMIT 20')) '${r['code']}'
          ]);
      for (final code in [...codes, ...recents]) {
        final env = Enveloppes(await cleCanalDuCode(code, appareil));
        final charge = await essayer(env);
        if (charge != null) return (charge: charge, env: env, id: id, appareil: appareil, modeCode: true);
      }
      await verrou.executer(() => journalAppairage(appEvtEchec, role: 'fileul', motifCode: 'code_invalide'));
      throw Err(403, 'code_invalide', 'Code d’appairage inconnu.', {'geste': 'Demander un nouveau code à la console de la mère'});
    }
    final r = await verrou.executer(() => base.select('SELECT jeton_hash FROM appareils WHERE uuid=?', [appareil]));
    if (r.isEmpty || '${r.first['jeton_hash'] ?? ''}'.isEmpty) throw Err(401, 'appareil_inconnu', 'Appareil inconnu de la mère.', {'geste': 'Appairer ce poste'});
    final env = Enveloppes(cleCanalDuJetonHash('${r.first['jeton_hash']}'));
    final charge = await essayer(env);
    if (charge == null) {
      throw Err(401, 'enveloppe_illisible', 'L’enveloppe du canal local ne s’ouvre pas avec la clé de cet appareil (jeton remplacé ?).', {'geste': 'Réappairer ce poste si le refus persiste'});
    }
    return (charge: charge, env: env, id: id, appareil: appareil, modeCode: false);
  }

  /// V-SEC-1012-PURGE (décision de l'utilisateur du 10/12/2026) : les lignes du JOURNAL D'OPÉRATIONS (et l'état courant `fiches`) qui portent encore un secret de configuration EN CLAIR
  /// (`secretsEmecef.jeton`, `secretsRh.cle`, publiés avant le chiffrement des secrets) sont RÉÉCRITES chiffrées : même `seq`, même identifiant, le champ clair vidé, la valeur rangée
  /// dans `valeurChiffree` (AES-256-GCM, clé de la clinique, données authentifiées `secret|collection|fiche` : le format que lit le poste). Rien n'est supprimé (RG-14) ; chaque
  /// réécriture est dite au journal technique. Idempotent (une ligne déjà chiffrée n'est plus touchée) ; SQLite comme PostgreSQL (SQL commun). Appelée sous le verrou.
  Future<int> purgerSecretsEnClair() async {
    const clairs = {'secretsEmecef': 'jeton', 'secretsRh': 'cle'};
    var n = 0;
    final seqs = <Object?>[];
    Future<Map<String, Object?>> chiffre(String collection, String fiche, Map<String, Object?> champs, String clair) async {
      final v = '${champs[clair] ?? ''}'.trim();
      final o = await pont.env.chiffrerOctets(utf8.encode(v), 'secret|$collection|$fiche');
      return {...champs, clair: null, 'valeurChiffree': base64.encode(o), 'cle_de': 'clinique'};
    }

    for (final e in clairs.entries) {
      for (final r in await base.select('SELECT seq, fiche, champs FROM operations WHERE collection=?', [e.key])) {
        final champs = (jsonDecode('${r['champs'] ?? '{}'}') as Map).cast<String, Object?>();
        if ('${champs[e.value] ?? ''}'.trim().isEmpty) continue;
        await base.exec('UPDATE operations SET champs=? WHERE seq=?', [enJson(await chiffre(e.key, '${r['fiche']}', champs, e.value)), r['seq']]);
        seqs.add(r['seq']);
        n++;
      }
      for (final r in await base.select('SELECT id, data, fieldseq FROM fiches WHERE collection=?', [e.key])) {
        final data = (jsonDecode('${r['data'] ?? '{}'}') as Map).cast<String, Object?>();
        if ('${data[e.value] ?? ''}'.trim().isEmpty) continue;
        final fs = (jsonDecode('${r['fieldseq'] ?? '{}'}') as Map).cast<String, Object?>();
        final s0 = fs[e.value];
        await base.exec('UPDATE fiches SET data=?, fieldseq=? WHERE collection=? AND id=?',
            [enJson(await chiffre(e.key, '${r['id']}', data, e.value)), enJson({...fs, 'valeurChiffree': s0, 'cle_de': s0}), e.key, r['id']]);
        n++;
      }
    }
    if (n > 0) {
      await evenement('info', 'securite', 'Secrets rechiffrés dans le journal d’opérations (lignes seq ${seqs.join(', ')}) et l’état courant : $n réécriture(s), même seq, rien de supprimé (RG-14).');
    }
    await base.poserMeta('purge_secrets_v1', maintenantMs());
    return n;
  }

  /// LES RANGS NON UTILISÉS DES PLAGES DE SECOURS DES REGISTRES (décision de l'utilisateur du 10/12/2026) : pour chaque plage d'un registre de l'année [annee] (sans année : toutes les
  /// années RÉVOLUES, dont plus aucun rang ne servira), chaque rang qu'aucune fiche ne porte est inscrit au registre (`rangsNonUtilises`, famille A, identité déterministe : une seule
  /// inscription par rang), avec son motif. Le registre a donc des trous JUSTIFIÉS, jamais de doublon. Rend le nombre d'inscriptions nouvelles.
  Future<int> cloreRangsNonUtilises({int? annee}) async {
    final anneeCourante = DateTime.fromMillisecondsSinceEpoch(maintenantMs()).year;
    final (plages, fichesParCol, postes) = await verrou.executer(() async {
      final p = [for (final x in await base.select('SELECT appareil, nom, debut, fin, annee FROM plages')) PlageNumeros.depuis(x)!];
      final f = <String, List<Map<String, Object?>>>{};
      for (final c in {for (final v in carnetsRegistres.values) v.collection}) {
        f[c] = [for (final x in await base.select('SELECT data FROM fiches WHERE collection=?', [c])) (jsonDecode(x['data'] as String) as Map).cast<String, Object?>()];
      }
      final noms = {for (final x in await base.select('SELECT uuid, etiquette FROM appareils')) '${x['uuid']}': '${x['etiquette'] ?? x['uuid']}'};
      return (p, f, noms);
    });
    var n = 0;
    final carnets = carnetsRegistres;
    final annees = {for (final p in plages) if (carnets.containsKey(p.nom) && p.annee != null && (annee == null ? p.annee! < anneeCourante : p.annee == annee)) p.annee!};
    for (final a in annees) {
      for (final c in {for (final v in carnets.values) v.collection}) {
        final fiches = [for (final f in fichesParCol[c] ?? const <Map<String, Object?>>[]) if (anneeRegistre(carnets.values.firstWhere((v) => v.collection == c).regle, f, repli: a) == a) f];
        for (final t in registreRangsNonUtilises([for (final p in plages) if (carnets[p.nom]?.collection == c) p], fiches, annee: a, nomPoste: (u) => postes[u] ?? u)) {
          final id = idRangNonUtilise(t.carnet, t.annee, t.rang);
          if (await verrou.executer(() => lire(colRangsNonUtilises, id)) != null) continue;
          final r = await verrou.executer(() => traiter({
                'id': 'op-$id',
                'collection': colRangsNonUtilises,
                'fiche': id,
                'type': 'creer',
                'hlc': maintenantMs(),
                'champs': {
                  'collection': t.collection, 'champ': t.champ, 'carnet': t.carnet, 'annee': t.annee, 'rang': t.rang, 'numero': t.numero, 'appareil': t.appareil,
                  'poste': postes[t.appareil] ?? t.appareil, 'motif': t.motif, 'statut': 'actif', 'inscritLe': DateTime.fromMillisecondsSinceEpoch(maintenantMs()).toIso8601String(),
                },
                'vu': <String, Object?>{},
              }, Appareil('mere', 'mere')));
          if (r['statut'] == 'acceptee') n++;
        }
      }
    }
    if (n > 0) evenementAsync('info', 'registres', '$n rang(s) non utilisé(s) des plages de secours inscrit(s) au registre (trous justifiés).');
    return n;
  }

  Future<Appareil> auth(HttpRequest req) async {
    final m = RegExp(r'^Bearer ([^.]+)\.(.+)$').firstMatch(entete(req, 'authorization') ?? '');
    if (m == null) throw Err(401, 'jeton_invalide', 'Jeton absent.');
    final r = await base.select('SELECT * FROM appareils WHERE uuid=?', [m.group(1)]);
    if (r.isEmpty) throw Err(401, 'jeton_invalide', 'Appareil inconnu.');
    final a = r.first;
    if (a['etat'] == 'revoque') throw Err(401, 'appareil_revoque', 'Cet appareil a été révoqué.');
    if (sha256hex(m.group(2)!) != a['jeton_hash']) throw Err(401, 'jeton_invalide', 'Jeton invalide.');
    if (maintenantMs() > (a['jeton_expire'] as int)) throw Err(401, 'jeton_expire', 'Jeton expiré.');
    await base.exec('UPDATE appareils SET dernier_contact=? WHERE uuid=?', [maintenantMs(), a['uuid']]);
    // Le CHEMIN du dernier échange d'un poste (décision du 24/11/2026 : réseau local d'abord, relais en secours) : affiché au tableau des appareils.
    if (a['role'] == 'fileul' && await base.meta('chemin:${a['uuid']}') != 'local') await base.poserMeta('chemin:${a['uuid']}', 'local');
    // La VERSION que l'appareil annonce (format de ses données) : la colonne « Version » du tableau des appareils (24/11/2026).
    final schema = entete(req, 'x-sigh-schema');
    if (schema != null && schema.isNotEmpty) await base.exec('UPDATE appareils SET version=? WHERE uuid=?', ['format $schema', a['uuid']]);
    // ÉCART DE VERSION (BG 2 et BG 5, 23/11/2026) : un fileul dont le format des données s'écarte de celui de la mère de plus que la tolérance reçoit l'erreur 426 nommée ; il garde sa file.
    if (a['role'] == 'fileul') await controlerEcartFileul(base, '${a['uuid']}', entete(req, 'x-sigh-schema'), DateTime.fromMillisecondsSinceEpoch(maintenantMs()));
    return Appareil(a['uuid'] as String, a['role'] as String, a['profil'] as String?, a['fonction'] as String?, a['service'] as String?, a['utilisateur'] as String?);
  }

  /// L'icône de synchronisation de la barre supérieure (24/11/2026) : l'état RÉEL de la liaison au relais, et les trois gestes (envoyer, recevoir, demander aux fileuls). Droit d'administration ;
  /// un refus se nomme (`code`, `motif`, `geste`).
  Future<Map<String, Object?>> routeSynchroBarre(String cle, HttpRequest req) async {
    adminOk(req);
    switch (cle) {
      case 'GET /admin/synchro/liaison':
        return liaisonRelaisMere(this);
      case 'POST /admin/synchro/envoyer':
        return pont.envoyerMaintenant();
      case 'POST /admin/synchro/recevoir':
        return pont.recevoirMaintenant();
      case 'POST /admin/synchro/fileuls':
        return demanderSynchroFileuls(this);
    }
    throw Err(404, 'commande_inconnue', 'Cette commande de synchronisation n’existe pas.');
  }

  /// Contact de l'éditeur (11/12/2026) : le poste de la mère (secret d'administration) ou un fileul (jeton d'appareil, canal local chiffré) ; un téléphone n'y a pas droit.
  Future<Map<String, Object?>> _contactEditeur(String cle, HttpRequest req, Map<String, Object?> b) async {
    if (cle == 'POST /admin/contact-editeur') {
      adminOk(req);
    } else {
      final app = await verrou.executer(() => auth(req));
      if (app.role != 'fileul') throw Err(403, 'poste_requis', 'Seul un poste écrit à l’éditeur depuis le logiciel.', {'geste': 'Utiliser un poste'});
    }
    return relayerContactEditeur(this, b);
  }

  void adminOk(HttpRequest req) {
    if (req.headers.value('x-admin') != cfg.admin) throw Err(403, 'admin_requis', 'Accès administrateur requis.');
  }

  Future<Map<String, Object?>> emettreJetons(String uuid) async {
    final secret = hexAlea(24);
    final renouv = hexAlea(24);
    await base.exec('UPDATE appareils SET jeton_hash=?, jeton_expire=?, renouv_hash=? WHERE uuid=?',
        [sha256hex(secret), maintenantMs() + cfg.jetonTtl, sha256hex(renouv), uuid]);
    return {'jeton': '$uuid.$secret', 'renouvellement': '$uuid.$renouv'};
  }

  /// L'affectation d'un code de mobile (profil, fonction), validée par le domaine : refus 422 nommé.
  ({String profil, String? fonction, String? service}) affectationMobile(Map<String, Object?> b) {
    final profil = '${b['profil'] ?? ''}';
    final fonction = '${b['fonction'] ?? ''}';
    final service = '${b['service'] ?? ''}'.trim();
    final r = mobRefusAffectation(profil, fonction, service: service);
    if (r != null) throw Err(422, r.code, r.motif, {'geste': r.geste});
    return (profil: profil, fonction: profil == 'reception' ? null : fonction, service: service.isEmpty ? null : service);
  }

  /// Le profil d'un POSTE fileul (24/11/2026) : l'identifiant d'un rôle de la matrice, fixé par le code ; facultatif (sans profil, le poste n'est pas borné). Forme contrôlée ici, existence et archivage par la console.
  String? profilPoste(Map<String, Object?> b) {
    final p = '${b['profil'] ?? ''}'.trim();
    if (p.isEmpty) return null;
    if (!RegExp(r'^[a-z0-9_]{1,40}$').hasMatch(p)) throw Err(422, 'profil_invalide', 'Profil « $p » invalide : un identifiant de rôle de la matrice est attendu.', {'geste': 'Choisir le profil dans la liste'});
    return p;
  }

  String codeAppairage() {
    const alphabet = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
    final r = Random.secure();
    return List.generate(8, (_) => alphabet[r.nextInt(alphabet.length)]).join();
  }

  /// LA VALIDATION DEPUIS LE TÉLÉPHONE DE LA DIRECTION (23/11/2026) : la mère CONTRÔLE la décision signée à l'arrivée, chez elle. Refus nommé (`PUBLICATION_SUSPENDUE`, `EMPREINTE_INVALIDE`,
  /// `VALIDATION_A_DISTANCE_RESERVEE`…) et RIEN n'est écrit ; sinon `null`, et le dépôt est écrit sous le rôle FIXÉ à l'appairage, sans aucun champ de verdict venu du téléphone. Le droit réservé est lu dans
  /// la matrice de la mère (fiches `rbac`), à chaque dépôt : le retirer coupe la validation sans réappairage. Le canal suit l'interrupteur de publication.
  Future<Map<String, Object?>?> refusDecisionMobile(Map op, Appareil app) async {
    Map<String, Object?> refus(String code, String motif, String geste) => {'id': op['id'], 'statut': 'refusee', 'code': code, 'motif': motif, 'geste': geste};
    if (op['type'] != 'creer') {
      return refus('droit_refuse', 'Un téléphone de la Direction ne fait que déposer une décision signée (une création).', 'Déposer une nouvelle décision signée');
    }
    if (!await pont.indicateurs.publicationOuverte()) {
      final r = decisionRefusPublicationSuspendue;
      return refus(r.code, r.motif, r.geste);
    }
    final fonction = app.fonction ?? '';
    final rbac = [for (final r in await base.select("SELECT data FROM fiches WHERE collection='rbac' AND archive=0")) (jsonDecode(r['data'] as String) as Map).cast<String, Object?>()];
    final gestes = DroitsGestes(fiches: rbac);
    final champs = ((op['champs'] ?? {}) as Map).cast<String, Object?>();
    final r = decisionSigneeDeposeeControler(champs, fonctionAppairee: fonction, peutADistance: gestes.peut(fonction, gesteValiderADistance) && gestes.peut(fonction, gesteConsulterTableauMobile));
    if (r != null) return refus(r.code, r.motif, r.geste);
    op['champs'] = decisionSigneeNormaliserDepot(champs, fonctionAppairee: fonction);
    return null;
  }

  /// « FAIT » ET « ADMINISTRER » DEPUIS LE TÉLÉPHONE D'UN SOIGNANT (23/11/2026) : la mère CONTRÔLE le dépôt signé à l'arrivée, chez elle. Refus nommé (`PUBLICATION_SUSPENDUE`, `GENRE_INCONNU`,
  /// `EMPREINTE_INVALIDE`, `EXECUTION_RESERVEE`, `SOIN_NON_HABILITE`, `SERVICE_NON_AFFECTE`…) et RIEN n'est écrit ; sinon `null`, et le dépôt est écrit sous le rôle et le service FIXÉS à l'appairage,
  /// sans aucun champ de verdict venu du téléphone. Le geste réservé est lu dans la matrice de la mère (fiches `rbac`) à chaque dépôt : le retirer coupe l'exécution sans réappairage.
  Future<Map<String, Object?>?> refusDepotServiceMobile(Map op, Appareil app) async {
    Map<String, Object?> refus(String code, String motif, String geste) => {'id': op['id'], 'statut': 'refusee', 'code': code, 'motif': motif, 'geste': geste};
    if (op['type'] != 'creer') {
      return refus('droit_refuse', 'Un téléphone de soignant ne fait que déposer un geste signé (une création).', 'Déposer un nouveau geste signé');
    }
    final champs = ((op['champs'] ?? {}) as Map).cast<String, Object?>();
    if (!mobGenresService.contains('${champs['genre'] ?? ''}')) {
      return refus('droit_refuse', 'Un téléphone de soignant ne dépose, dans cette collection, que « Fait » et « Administrer ».', 'Utiliser un poste');
    }
    if (!await pont.indicateurs.publicationOuverte()) {
      final r = mobRefusPublicationSuspendue;
      return refus(r.code, r.motif, r.geste);
    }
    if ((app.service ?? '').isEmpty) {
      final r = mobRefusServiceNonAffecte;
      return refus(r.code, r.motif, r.geste);
    }
    final fonction = app.fonction ?? '';
    final rbac = [for (final r in await base.select("SELECT data FROM fiches WHERE collection='rbac' AND archive=0")) (jsonDecode(r['data'] as String) as Map).cast<String, Object?>()];
    final r = mobDepotServiceControler(champs, fonctionAppairee: fonction, peutExecuter: mobPeutExecuterService(DroitsGestes(fiches: rbac), fonction));
    if (r != null) return refus(r.code, r.motif, r.geste);
    op['champs'] = mobDepotServiceNormaliser(champs, fonctionAppairee: fonction, service: app.service, utilisateur: app.utilisateur);
    return null;
  }

  /// E1559 : une pièce du soignant ne se rattache qu'à un dossier DE SA TOURNÉE (le lot que la mère lui a déposé) : un patient hors lot est refusé en le disant.
  Future<Map<String, Object?>?> refusHorsLot(Map op, Appareil app) async {
    final champs = ((op['champs'] ?? {}) as Map).cast<String, Object?>();
    final patientId = '${champs['patientId'] ?? ''}';
    if (patientId.isNotEmpty && (await base.select("SELECT 1 FROM portee WHERE appareil=? AND collection='patients' AND fiche=?", [app.uuid, patientId])).isNotEmpty) return null;
    return refusDe('${op['id']}', const RefusMobile('patient_hors_lot', 'Ce patient n’est pas dans le lot de ce téléphone.', 'Recevoir le lot du jour à la prochaine synchronisation'));
  }

  /// L'envoi d'un lot, commun aux postes (P1) et aux mobiles (P2/P3).
  Future<Map<String, Object?>> pousser(Appareil app, Map b) async {
    final epoch = await base.metaInt('epoch');
    if (b['epoch'] != epoch) throw Err(409, 'epoch_inconnue', 'Époque inconnue de la mère.', {'epoch_mere': epoch, 'epoch_suppression': await base.metaInt('epoch_suppression')});
    final derive = (maintenantMs() - (b['horloge'] is num ? (b['horloge'] as num).toInt() : maintenantMs())).abs();
    await base.exec('UPDATE appareils SET derive_ms=? WHERE uuid=?', [derive, app.uuid]);
    final resultats = await base.tx(() async {
      final sortie = <Map<String, Object?>>[];
      for (final o in ((b['ops'] ?? []) as List)) {
        final op = (o as Map);
        final deja = await base.select('SELECT corps FROM resultats WHERE id=?', [op['id']]);
        if (deja.isNotEmpty) {
          sortie.add({...(jsonDecode(deja.first['corps'] as String) as Map).cast<String, Object?>(), 'rejeu': true});
          continue;
        }
        Map<String, Object?> r;
        if (app.role == 'mobile' && !(autorise[app.profil] ?? <String>{}).contains(op['collection'])) {
          r = {
            'id': op['id'], 'statut': 'refusee', 'code': 'droit_refuse',
            'motif': 'Le profil « ${app.profil} » ne couvre pas la collection ${op['collection']}.', 'geste': 'Utiliser un poste',
          };
        } else if (app.role == 'mobile' && app.profil == mobProfilDirection) {
          // La décision signée du téléphone de la Direction : contrôlée ICI (refus nommé, rien d'écrit), puis écrite comme dépôt que la mère applique.
          r = (await refusDecisionMobile(op, app)) ?? await traiter(op, app);
        } else if (app.role == 'mobile' && app.profil == 'soignant' && op['collection'] == valCollectionValidationsDeposees) {
          // « Fait » / « Administrer » depuis « Mon service » : contrôlé ICI (refus nommé, rien d'écrit), puis écrit comme dépôt que la mère applique par les gestes existants.
          r = (await refusDepotServiceMobile(op, app)) ?? await traiter(op, app);
        } else if (app.role == 'mobile' && app.profil == 'soignant' && const ['notes', 'prescriptions'].contains(op['collection']) && op['type'] == 'creer' && await refusHorsLot(op, app) != null) {
          r = (await refusHorsLot(op, app))!;
        } else if (app.role == 'mobile' && app.profil == 'soignant' && const ['notes', 'prescriptions'].contains(op['collection']) && op['type'] == 'creer' && refusFonctionMobile(op, app) != null) {
          r = refusFonctionMobile(op, app)!;
        } else if (app.role == 'mobile' && op['collection'] == 'prescriptions' && op['type'] == 'creer' && refusPrescriptionMobile(op, app) != null) {
          r = refusPrescriptionMobile(op, app)!;
        } else {
          // La fonction ÉCRITE sur la pièce est celle que la mère tient pour l'appareil, jamais celle du téléphone.
          if (app.role == 'mobile' && app.profil == 'soignant' && const ['notes', 'prescriptions'].contains(op['collection']) && op['type'] == 'creer') {
            op['champs'] = {...((op['champs'] ?? {}) as Map).cast<String, Object?>(), 'fonction': app.fonction};
          }
          r = await traiter(op, app);
        }
        // L'utilisateur attribué a défini (ou changé) son mot de passe sur son poste : la première fois, c'est sa PREMIÈRE CONNEXION (datée, notifiée, sans secret).
        if (app.role == 'fileul' && op['collection'] == uaCollectionEmpreintes && (r['statut'] == 'acceptee' || r['statut'] == 'fusionnee') && op['fiche'] == app.utilisateur) {
          await noterPremiereConnexion(app.uuid);
        }
        if (app.role == 'mobile' && r['statut'] == 'acceptee' && op['type'] == 'creer') {
          await base.exec('INSERT INTO portee(appareil,collection,fiche) VALUES(?,?,?) ON CONFLICT DO NOTHING', [app.uuid, op['collection'], op['fiche']]);
        }
        // E1559 : le COMPTE RENDU de la transcription (écrit par un poste) revient au téléphone qui a émis la prescription, et à lui seul.
        if (r['statut'] == 'acceptee' && op['collection'] == 'transcriptions' && op['type'] == 'creer') {
          final champsT = ((op['champs'] ?? {}) as Map).cast<String, Object?>();
          final src = await base.select("SELECT appareil FROM operations WHERE collection='prescriptions' AND fiche=?", ['${champsT['prescriptionId'] ?? ''}']);
          if (src.isNotEmpty) {
            await base.exec('INSERT INTO portee(appareil,collection,fiche) VALUES(?,?,?) ON CONFLICT DO NOTHING', [src.first['appareil'], 'transcriptions', op['fiche']]);
          }
        }
        await base.exec('INSERT INTO resultats(id,corps) VALUES(?,?)', [op['id'], enJson(r)]);
        sortie.add(r);
      }
      return sortie;
    });
    return {'resultats': resultats, 'seq_max': await seqMax()};
  }

  /// L'HOSPITALISATION D'UN POSTE (23/11/2026) : le droit relu dans la matrice de la mère, puis la décision du domaine (`hosDecider`). `null` : la suite ordinaire de `traiter` s'applique (création d'une
  /// fiche nouvelle, avec les marques que la règle ajoute ; archivage permis). Sinon le résultat nommé de l'opération. Rien n'est recopié ici : la règle est celle du domaine.
  Future<Map<String, Object?>?> traiterHospitalisation(Map op, Appareil app, String collection, String ficheId, String type, Map<String, Object?> champsOp, Fiche? f) async {
    final id = op['id'];
    Map<String, Object?> refus(String code, String motif, String geste) => {'id': id, 'statut': 'refusee', 'code': code, 'motif': motif, 'geste': geste};
    if (app.role != 'mere') {
      final rbac = [for (final r in await base.select("SELECT data FROM fiches WHERE collection='rbac' AND archive=0")) (jsonDecode(r['data'] as String) as Map).cast<String, Object?>()];
      final d = hosRefusDroit(collection, type, champsOp, gestes: DroitsGestes(fiches: rbac));
      if (d != null) return refus(d.code, d.motif, d.geste);
    }
    champsOp.remove(champRoleAuteur);
    final maintenant = DateTime.fromMillisecondsSinceEpoch(maintenantMs(), isUtc: true).toIso8601String();
    Map<String, Object?>? prescription;
    var administrations = <Map<String, Object?>>[];
    if (collection == 'administrations' || collection == 'prescriptions') {
      final pid = collection == 'prescriptions' ? ficheId : '${champsOp['prescriptionId'] ?? ''}';
      if (collection == 'administrations') {
        final p = await lire('prescriptions', pid);
        if (p != null) prescription = {...p.data, 'id': pid, if (p.archive) 'statut': 'archive'};
      }
      administrations = [
        for (final r in await base.select("SELECT data FROM fiches WHERE collection='administrations' AND archive=0 AND ${base.champJson('data', 'prescriptionId')}=?", [pid]))
          (jsonDecode(r['data'] as String) as Map).cast<String, Object?>()
      ];
    }
    final actuel = f == null ? null : <String, Object?>{...f.data, 'id': ficheId, if (f.archive) 'statut': 'archive'};
    final fusion = f != null && type == 'creer' && collection != 'administrations';
    final dec = hosDecider(
        collection: collection, type: fusion ? 'modifier' : type, champs: champsOp, actuel: actuel, maintenant: maintenant, prescription: prescription, administrations: administrations);
    final alertes = [for (final a in dec.alertes) {...a.versJson(), 'le': maintenant}];
    for (final a in dec.alertes) {
      // Le journal technique ne porte jamais de donnée de santé : le code et la fiche, pas le motif.
      await evenement('alerte', 'hospitalisation', '${a.code} : fiche $ficheId ($collection)');
    }
    if (f == null) {
      if (dec.refus != null) return refus(dec.refus!.code, dec.refus!.motif, dec.refus!.geste);
      champsOp.addAll(dec.ecrire);
      if (alertes.isNotEmpty) champsOp['alertesHospitalisation'] = alertes;
      return null;
    }
    if (type == 'archiver') return dec.refus == null ? null : refus(dec.refus!.code, dec.refus!.motif, dec.refus!.geste);
    if (collection == 'administrations' && type == 'creer') return null;
    final ecrit = <String, Object?>{...dec.ecrire};
    if (alertes.isNotEmpty) ecrit['alertesHospitalisation'] = [...((f.data['alertesHospitalisation'] as List?) ?? const []), ...alertes];
    int? seq;
    if (ecrit.isNotEmpty) {
      seq = await journaliser(op, ecrit, app.uuid);
      for (final e in ecrit.entries) {
        f.data[e.key] = e.value;
        f.fieldseq[e.key] = seq;
      }
      await ecrire(collection, ficheId, f);
    }
    if (dec.refus != null) return refus(dec.refus!.code, dec.refus!.motif, dec.refus!.geste);
    return {'id': id, 'statut': 'acceptee', 'seq': seq ?? await seqMax(), if (seq == null) 'rejeu': true, if (fusion) 'fusion': true};
  }

  /// LES AFFECTATIONS D'UN POSTE (module RH, lot 6, 24/11/2026) : le droit relu dans la matrice de la mère (`rhAffectationRefusDroit`), puis la décision du domaine (`rhAffectationDecider`).
  /// `null` : la suite ordinaire de `traiter` s'applique (création d'une version nouvelle, avec les marques que la règle ajoute). Sinon le résultat nommé de l'opération.
  Future<Map<String, Object?>?> traiterAffectationRh(Map op, Appareil app, String collection, String ficheId, String type, Map<String, Object?> champsOp, Fiche? f) async {
    final id = op['id'];
    Map<String, Object?> refus(String code, String motif, String geste) => {'id': id, 'statut': 'refusee', 'code': code, 'motif': motif, 'geste': geste};
    if (app.role != 'mere') {
      final rbac = [for (final r in await base.select("SELECT data FROM fiches WHERE collection='rbac' AND archive=0")) (jsonDecode(r['data'] as String) as Map).cast<String, Object?>()];
      // Le droit porte sur la VERSION écrite : ses champs, complétés de ce que la mère détient déjà (une écriture partielle d'une version connue).
      final d = rhAffectationRefusDroit({...?f?.data, ...champsOp}, gestes: DroitsGestes(fiches: rbac));
      if (d != null) {
        await evenement('alerte', 'module_rh', '${d.code} : affectation $ficheId refusée (poste ${app.uuid})');
        return refus(d.code, d.motif, d.geste);
      }
    }
    champsOp.remove(rhChampRoleAuteur);
    final maintenant = DateTime.fromMillisecondsSinceEpoch(maintenantMs(), isUtc: true).toIso8601String();
    final agent = '${champsOp['agentId'] ?? f?.data['agentId'] ?? ''}';
    final existantes = [
      for (final r in await base.select("SELECT id, data FROM fiches WHERE collection=? AND ${base.champJson('data', 'agentId')}=?", [collection, agent]))
        <String, Object?>{...(jsonDecode(r['data'] as String) as Map).cast<String, Object?>(), 'id': r['id']}
    ];
    final actuel = f == null ? null : <String, Object?>{...f.data, 'id': ficheId};
    final dec = rhAffectationDecider(type: type == 'modifier' && f == null ? 'creer' : type, champs: {...champsOp, 'id': ficheId}, actuel: actuel, existantes: existantes, maintenant: maintenant);
    final alertes = [for (final a in dec.alertes) {...a.versJson(), 'le': maintenant}];
    for (final a in dec.alertes) {
      // Le journal technique ne porte ni nom ni motif : le code et la fiche.
      await evenement('alerte', 'module_rh', '${a.code} : affectation $ficheId');
    }
    if (dec.refus != null) return refus(dec.refus!.code, dec.refus!.motif, dec.refus!.geste);
    if (f == null) {
      champsOp.addAll(dec.ecrire);
      if (alertes.isNotEmpty) champsOp['alertesRh'] = alertes;
      return null;
    }
    final ecrit = <String, Object?>{...dec.ecrire};
    if (alertes.isNotEmpty) ecrit['alertesRh'] = [...((f.data['alertesRh'] as List?) ?? const []), ...alertes];
    int? seq;
    if (ecrit.isNotEmpty) {
      seq = await journaliser(op, ecrit, app.uuid);
      for (final e in ecrit.entries) {
        f.data[e.key] = e.value;
        f.fieldseq[e.key] = seq;
      }
      await ecrire(collection, ficheId, f);
    }
    return {'id': id, 'statut': 'acceptee', 'seq': seq ?? await seqMax(), if (seq == null) 'rejeu': true, 'fusion': true};
  }

  /// Un poste ne se reprend qu'UNE fois : une fois ses plages et ses baux passés à un nouveau poste, il est révoqué ET plus rien ne lui appartient. Refus nommé (409) avant tout effet.
  Future<void> refuserSiDejaRepris(String uuid) async {
    final deja = await base.select('SELECT 1 AS x FROM codes WHERE reprise=? AND utilise=1', [uuid]);
    if (deja.isNotEmpty) throw Err(409, 'deja_repris', 'Ce poste a déjà été repris par un autre poste : ses plages de numéros et ses baux ne sont plus les siens.');
  }

  // --- routes ---------------------------------------------------------------------------------------
  Future<Object?> route(String cle, HttpRequest req, Map<String, Object?> b, Map<String, String> q) async {
    switch (cle) {
      case 'POST /admin/code':
        adminOk(req);
        final code = codeAppairage();
        final roleCode = '${b['role'] ?? 'fileul'}';
        final aff = roleCode == 'mobile' ? affectationMobile(b) : (profil: profilPoste(b), fonction: null, service: null);
        // REPRISE D'IDENTITÉ (export portable d'un fileul, 17/11/2026) : le code désigne le poste qu'un nouveau poste REMPLACE. Le poste remplacé doit exister et être un fileul.
        final reprise = b['reprise'] == null || '${b['reprise']}'.isEmpty ? null : '${b['reprise']}';
        if (reprise != null) {
          final anc = await base.select('SELECT role,etat FROM appareils WHERE uuid=?', [reprise]);
          if (anc.isEmpty || anc.first['role'] != 'fileul') throw Err(404, 'appareil_inconnu', 'Le poste à reprendre est inconnu de la mère (ou n’est pas un fileul).');
          await refuserSiDejaRepris(reprise);
        }
        // APPAIRAGE ATTRIBUÉ (24/11/2026) : le code est attribué à un utilisateur système (un seul appairage actif par utilisateur) ; sa durée peut être choisie dans les bornes du réglage.
        final att = attributionDe(b);
        await refuserSiUtilisateurDejaAppaire(att.utilisateur);
        final ref = uuid7();
        await base.exec('INSERT INTO codes(code,etiquette,role,profil,fonction,reprise,service,ref,utilisateur,utilisateur_libelle,cree_le,par) VALUES(?,?,?,?,?,?,?,?,?,?,?,?)',
            [code, b['etiquette'] ?? '', roleCode, aff.profil, aff.fonction, reprise, aff.service, ref, att.utilisateur, att.libelle, maintenantMs(), b['par']]);
        await journalAppairage(appEvtCodeEmis, ref: ref, etiquette: b['etiquette'], role: roleCode, utilisateur: att.utilisateur, utilisateurLibelle: att.libelle, profil: aff.profil, par: b['par']);
        // Un code d'appairage n'a PAS de durée de validité (Direction, 03/12/2026) : usage unique, annulable, régénérable.
        return {'code': code, 'ref': ref};
      case 'POST /appairage':
        final r = await base.select('SELECT * FROM codes WHERE code=?', ['${b['code'] ?? ''}']);
        // Un ÉCHEC d'appairage est nommé ET journalisé (sans le code saisi) : la cloche des gestionnaires de l'appairage le dit.
        Future<Never> echec(String code, String motif, [Map<String, Object?>? c]) async {
          await journalAppairage(appEvtEchec, ref: c?['ref'] as String?, etiquette: c?['etiquette'], role: c?['role'] ?? 'fileul', utilisateurLibelle: c?['utilisateur_libelle'], motifCode: code);
          throw Err(403, code, motif);
        }
        if (r.isEmpty) await echec('code_invalide', 'Code d’appairage inconnu.');
        final c = r.first;
        if (((c['annule'] ?? 0) as int) != 0) await echec('code_annule', 'Ce code a été annulé sur la mère.', c);
        if ((c['utilise'] as int) != 0) await echec('code_utilise', 'Ce code a déjà servi (usage unique).', c);
        // Un code émis à l'APPROBATION d'une demande d'accès ne sert qu'au poste qui a déposé la demande (24/11/2026) : saisi ailleurs, il est inconnu.
        final pour = '${c['pour_appareil'] ?? ''}';
        if (pour.isNotEmpty && pour != '${b['uuid'] ?? ''}') await echec('code_invalide', 'Code d’appairage inconnu.', c);
        // Un fileul NEUF d'un format trop récent (la mère n'est pas encore migrée) est refusé AVANT que le code ne se consume : 426 nommé (BG 5).
        if (c['role'] == 'fileul') await controlerEcartFileul(base, '${b['uuid']}', entete(req, 'x-sigh-schema'), DateTime.fromMillisecondsSinceEpoch(maintenantMs()));
        // Un poste ne se reprend qu'UNE fois : deux codes de reprise émis pour le même poste, le second à passer est refusé AVANT de se consumer.
        final aReprendre = c['reprise'] as String?;
        if (aReprendre != null && aReprendre.isNotEmpty) await refuserSiDejaRepris(aReprendre);
        await base.exec('UPDATE codes SET utilise=1, appareil=? WHERE code=?', [b['uuid'], c['code']]);
        // 24/11/2026 : le PROFIL du poste (rôle de la matrice) et l'UTILISATEUR SYSTÈME attribué sont fixés par le code et enregistrés avec l'appareil : le tableau les montre, le
        // poste les reçoit à son appairage puis à chaque tirage (une modification lui parvient sans nouvel appairage).
        await base.exec('INSERT INTO appareils(uuid,etiquette,role,etat,appaire_le,profil,utilisateur,utilisateur_libelle,profil_version,code_ref,version) VALUES(?,?,?,?,?,?,?,?,?,?,?)', [
          b['uuid'], c['etiquette'], c['role'], 'actif', maintenantMs(), c['profil'], c['utilisateur'], c['utilisateur_libelle'], maintenantMs(), c['ref'],
          entete(req, 'x-sigh-schema') == null ? null : 'format ${entete(req, 'x-sigh-schema')}'
        ]);
        await journalAppairage(appEvtAppareilAppaire,
            ref: c['ref'] as String?, appareil: '${b['uuid']}', etiquette: c['etiquette'], role: c['role'], utilisateur: c['utilisateur'], utilisateurLibelle: c['utilisateur_libelle'], profil: c['profil']);
        // REPRISE D'IDENTITÉ : les plages de numéros et les baux du poste remplacé passent au nouveau (c'est ce qui rend ses saisies en file REJOUABLES : un code de dossier ne
        // s'accepte que dans la plage de son poste) ; l'ancien est RÉVOQUÉ (RG-14 : il reste au registre). Les opérations déjà confirmées ne bougent pas.
        final repriseDe = c['reprise'] as String?;
        Map<String, Object?>? reprisePassee;
        if (repriseDe != null && repriseDe.isNotEmpty) {
          final nPlages = (await base.select('SELECT COUNT(*) AS n FROM plages WHERE appareil=?', [repriseDe])).first['n'];
          final nBaux = (await base.select('SELECT COUNT(*) AS n FROM baux WHERE appareil=?', [repriseDe])).first['n'];
          reprisePassee = {'de': repriseDe, 'plages': nPlages, 'baux': nBaux};
          await base.exec('UPDATE plages SET appareil=? WHERE appareil=?', [b['uuid'], repriseDe]);
          await base.exec('UPDATE baux SET appareil=? WHERE appareil=?', [b['uuid'], repriseDe]);
          await base.exec("UPDATE appareils SET etat='revoque' WHERE uuid=?", [repriseDe]);
          await evenement('info', 'appairage', 'Reprise d’identité : le poste $repriseDe est remplacé par ${b['uuid']} (plages et baux repris, ancien poste révoqué)');
        }
        return {
          'epoch': await base.metaInt('epoch'),
          ...await emettreJetons(b['uuid'] as String),
          if (c['profil'] != null) 'profil': c['profil'],
          if (c['utilisateur'] != null) 'utilisateur': c['utilisateur'],
          if (reprisePassee != null) 'reprise': reprisePassee,
          // LE CANAL LOCAL CHIFFRÉ (10/12/2026) : le poste reçoit, DANS l'enveloppe de son appairage, la clé de la clinique (secrets de configuration, scans). Jamais en clair : cette route
          // n'existe plus hors du canal.
          if (_entetesCanal[req] != null && c['role'] == 'fileul') 'cle_clinique': cleCliniqueHex(pont.cleBase64)
        };
      case 'POST /renouveler':
        final m = RegExp(r'^([^.]+)\.(.+)$').firstMatch('${b['renouvellement'] ?? ''}');
        final rr = m == null ? null : await base.select('SELECT * FROM appareils WHERE uuid=?', [m.group(1)]);
        if (rr == null || rr.isEmpty || rr.first['etat'] == 'revoque') throw Err(401, 'appareil_revoque', 'Appareil révoqué.');
        final a = rr.first;
        if (sha256hex(m!.group(2)!) != a['renouv_hash']) {
          await base.exec("UPDATE appareils SET etat='revoque' WHERE uuid=?", [a['uuid']]);
          throw Err(401, 'appareil_revoque', 'Renouvellement rejoué : appareil révoqué par précaution.');
        }
        return emettreJetons(a['uuid'] as String);
      case 'POST /sync/push':
        return pousser(await auth(req), b);
      case 'GET /sync/pull':
        final app = await auth(req);
        final epoch = await base.metaInt('epoch');
        if ((int.tryParse(q['epoch'] ?? '') ?? -1) != epoch) throw Err(409, 'epoch_inconnue', 'Époque inconnue de la mère.', {'epoch_mere': epoch, 'epoch_suppression': await base.metaInt('epoch_suppression')});
        final depuis = int.tryParse(q['depuis'] ?? '') ?? 0;
        final limite = min(int.tryParse(q['limite'] ?? '') ?? 500, 500);
        final page = await tirerPour(app, depuis, limite, q: q);
        await base.exec('UPDATE appareils SET dernier_seq = CASE WHEN dernier_seq > ? THEN dernier_seq ELSE ? END WHERE uuid=?', [depuis, depuis, app.uuid]);
        // ADR-0010 : le relais EN VIGUEUR et, après un changement de relais, l'ordre de s'y relier (le poste garde toutes ses données ; il redemande ses lettres de créance).
        final annonce = app.role == 'fileul' && pont.actif ? {'adresse': adresseRelais, 'a_relier': await base.meta('a_reappairer:${app.uuid}') == '1'} : null;
        return {...page, 'epoch': epoch, 'relais': ?annonce};
      case 'POST /sync/plage':
        final app2 = await auth(req);
        final taille = max(1, min(nb(b['taille']).toInt() == 0 ? 50 : nb(b['taille']).toInt(), 1000));
        return allouerPlage(app2.uuid, b['nom'] ?? 'patients', taille, nb(b['minimum']).toInt(), annee: b['annee']);
      default:
        return routeSuite(cle, req, b, q);
    }
  }

  /// CE QU'UN APPAREIL REÇOIT DU JOURNAL (ADR-0010) : une seule fonction pour les deux chemins d'un fileul (réseau local `GET /sync/pull`, relais `Pont.diffuserFileuls`) et pour le
  /// mobile ; tout filtrage (RG-13 : profil, utilisateur attribué, rémunération) se place ICI, une fois, et vaut pour les deux chemins. Sans réseau ; sous le verrou de l'appelant.
  Future<Map<String, Object?>> tirerPour(Appareil app, int depuis, int limite, {Map<String, String> q = const {}, bool viaRelais = false}) async {
    {
      {
        // Un mobile ne reçoit pas la configuration de la clinique (comptes, hachés, droits…) : le filtre est dans la requête, de sorte que chaque page soit pleine
        // d'opérations visibles et que le curseur du téléphone avance toujours.
        // L0 : les paramètres ne passent JAMAIS par ce chemin pour un mobile ; la liste blanche lui est publiée par le pont (`Pont.diffuser`), qui la contrôle fiche par fiche.

        final exclues = app.role == 'mobile' ? [...collectionsPosteSeulement, ...cfbActiviteSynchroniseeVague2, ...cfbActiviteSynchroniseeAjoutSeul, ...collectionsPrixJamaisMobile, ...collectionsRemunerationJamaisMobile, ...collectionsCarriereRhJamaisMobile, ...collectionsAssuranceJamaisMobile, ...collectionsFinanceJamaisMobile, ...collectionsPlanTravailJamaisMobile, ...collectionsPlanningJamaisMobile, ...collectionsPlanningPersoJamaisMobile, ...collectionsInstantanesJamaisMobile, ...collectionsBlocJamaisMobile, ...collectionsRapportsModelesJamaisMobile, ...collectionsFacturesTiersJamaisMobile, ...collectionsDocumentsJamaisMobile, ...collectionsHospitalisationJamaisMobile, ...syncV3JamaisMobile, ...collectionsSecretsJamaisMobile, parCollectionParametres] : const <String>[];
        final filtre = exclues.isEmpty ? '' : ' AND collection NOT IN (${List.filled(exclues.length, '?').join(',')})';
        // Un fileul ne reçoit que les demandes d'import qu'il a créées (la mère, jamais appelée ici par un fileul, garde tout) : le filtre est dans la requête.
        final reserve = (app.role == 'mere' ? '' : _sqlDemandesDuPoste) + (app.role == 'mobile' ? sqlPrescriptionsDesMobilesSeules : '');
        // L'UTILISATEUR ATTRIBUÉ (24/11/2026) : un poste fileul ne reçoit PLUS les comptes par le flux d'opérations. Un poste qui sait lire l'INSTANTANÉ DE COMPTES (il envoie
        // `comptes`) le reçoit filtré pour lui (`comptesDuPoste`) ; un poste attribué d'une version antérieure ne reçoit, par le flux, que les fiches de SON utilisateur. Le filtre est
        // dans la requête : jamais une empreinte d'un autre compte ne quitte la mère vers un poste attribué.
        final attribue = app.role == 'fileul' ? (app.utilisateur ?? '') : '';
        // Par le RELAIS, le poste est toujours d'une version qui lit l'instantané de comptes : la version déjà envoyée est tenue ici (pas de paramètre de requête).
        final instantane = app.role == 'fileul' && (viaRelais || q.containsKey('comptes'));
        final comptesSql = instantane
            ? " AND collection NOT IN ('$uaCollectionComptes','$uaCollectionEmpreintes')"
            : attribue.isNotEmpty
                ? " AND NOT (collection IN ('$uaCollectionComptes','$uaCollectionEmpreintes') AND fiche<>?)"
                : '';
        final ops = (await base.select('SELECT seq,id,appareil,collection,fiche,type,champs FROM operations WHERE seq>?$filtre$reserve$comptesSql ORDER BY seq LIMIT ?',
                [depuis, ...exclues, if (app.role != 'mere') app.uuid, if (!instantane && attribue.isNotEmpty) attribue, limite]))
            .map((o) => {...o, 'champs': jsonDecode(o['champs'] as String)})
            .toList();
        final marque = await base.meta('resync');
        // L'ATTRIBUTION DU POSTE (24/11/2026) : à chaque tirage, un fileul reçoit son profil et son utilisateur système EN VIGUEUR (avec la version datée du profil) ; une
        // modification faite à la console de la mère lui parvient ainsi à son prochain échange, sans nouvel appairage.
        Map<String, Object?>? poste;
        if (app.role == 'fileul') {
          final p = (await base.select('SELECT profil,utilisateur,profil_version,code_reattribution FROM appareils WHERE uuid=?', [app.uuid])).first;
          poste = {'profil': p['profil'], 'utilisateur': p['utilisateur'], 'profil_version': p['profil_version']};
          // RÉATTRIBUTION (24/11/2026) : l'EMPREINTE du code de première connexion du nouvel utilisateur (jamais le code), tant qu'elle n'a pas servi et n'a pas expiré.
          final cr = p['code_reattribution'] == null ? null : (jsonDecode('${p['code_reattribution']}') as Map).cast<String, Object?>();
          if (cr != null && cr['utilisateurId'] == p['utilisateur']) poste['code_premiere_connexion'] = cr;
          if (instantane) {
            final cp = await comptesDuPoste(app);
            final connue = viaRelais ? await base.meta('comptes_v:${app.uuid}') : q['comptes'];
            if (cp['v'] != connue) {
              poste['comptes'] = cp;
              if (viaRelais) await base.poserMeta('comptes_v:${app.uuid}', '${cp['v']}');
            }
          }
        }
        return {'ops': ops, 'fin': ops.length < limite, 'resync': (marque == null || marque.isEmpty) ? null : marque, if (poste != null) 'poste': poste};
      }
    }
  }

  /// À instant égal, « [a] est postérieur à [b] » : l'ordre d'insertion (`rowid`) en SQLite ; PostgreSQL n'a pas de `rowid` (la requête échouait et rendait
  /// `/admin/etat` inutilisable, banc PostgreSQL du 10/12/2026) : le code, unique, départage de façon déterministe.
  String _ordreInsertion(String a, String b) => base.dialecte == 'pg' ? '$a.code>$b.code' : '$a.rowid>$b.rowid';

  Future<Object?> routeSuite(String cle, HttpRequest req, Map<String, Object?> b, Map<String, String> q) async {
    switch (cle) {
      // LES RANGS NON UTILISÉS DES PLAGES DE SECOURS (10/12/2026) : inscrits au registre (trous justifiés). Sans année : les années révolues ; avec : cette année (clôture demandée).
      case 'POST /admin/registres/clore':
        adminOk(req);
        return {'inscrits': await cloreRangsNonUtilises(annee: b['annee'] is num ? (b['annee'] as num).toInt() : null)};
      case 'POST /admin/plage':
        // La MÈRE, poste qui crée aussi des dossiers, prend ses numéros dans le même carnet que les fileuls : jamais deux plages qui se chevauchent.
        adminOk(req);
        return allouerPlage('mere', b['nom'] ?? 'patients', max(1, min(nb(b['taille']).toInt() == 0 ? 50 : nb(b['taille']).toInt(), 1000)), nb(b['minimum']).toInt(), annee: b['annee']);
      case 'POST /sync/bail':
        final app3 = await auth(req);
        return base.tx(() => accorderBail(app3.uuid, '${b['article']}', b['qte']));
      // LA CLÉ DE LA CLINIQUE d'un poste appairé avant le canal chiffré (10/12/2026) : rendue UNE fois qu'il la demande, et seulement dans le canal (jamais en clair).
      case 'GET /sync/cle-clinique':
        final appCle = await auth(req);
        if (appCle.role != 'fileul') throw Err(403, 'poste_requis', 'Seul un poste fileul reçoit la clé de la clinique.', {'geste': 'Appairer ce poste comme poste fileul'});
        if (_entetesCanal[req] == null) throw Err(426, codeEnveloppeRequise, 'La clé de la clinique ne voyage que dans le canal chiffré.', {'geste': 'Mettre à jour ce poste (même version que la mère)'});
        return {'cle_clinique': cleCliniqueHex(pont.cleBase64)};
      case 'POST /sync/ack-resync':
        final app4 = await auth(req);
        await base.exec('INSERT INTO acks(marque,appareil) VALUES(?,?) ON CONFLICT DO NOTHING', ['${b['marque']}', app4.uuid]);
        return {'ok': true};
      case 'POST /admin/revoquer':
        adminOk(req);
        await base.exec("UPDATE appareils SET etat='revoque' WHERE uuid=?", [b['uuid']]);
        await evenement('info', 'administration', 'Appareil révoqué : ${b['uuid']}');
        pont.revoquerAuRelais('${b['uuid']}');
        return {'ok': true};
      // --- LE CRUD DE L'APPAIRAGE (Direction, 24/11/2026). Aucune suppression (RG-14) : un code s'ANNULE, un appareil se RÉVOQUE ; la ligne reste au registre. ---
      case 'POST /admin/appareil/tourner-cle':
        // ADR-0010 : une clé d'appareil neuve pour un poste relié au relais (soupçon de fuite, rotation périodique). Rien ne se perd : la bascule se fait à un rang annoncé.
        adminOk(req);
        final tc = await pont.tournerCle('${b['uuid'] ?? ''}');
        await journalAppairage(appEvtAppareilModifie, appareil: '${b['uuid']}', par: b['par'], motif: 'clé du relais tournée');
        return tc;
      case 'POST /admin/appareil/revoquer':
        adminOk(req);
        final refusMotif = appRefusMotif('${b['motif'] ?? ''}');
        if (refusMotif != null) throw Err(422, refusMotif.code, refusMotif.motif, {'geste': refusMotif.geste});
        final ar = await base.select('SELECT * FROM appareils WHERE uuid=?', ['${b['uuid'] ?? ''}']);
        if (ar.isEmpty) throw Err(404, 'appareil_inconnu', 'Appareil inconnu de la mère.', {'geste': 'Actualiser le tableau'});
        if (ar.first['etat'] == 'revoque') throw Err(409, 'deja_revoque', 'Cet appareil est déjà révoqué.', {'geste': 'Actualiser le tableau'});
        await base.exec("UPDATE appareils SET etat='revoque', revoque_le=?, motif_revocation=? WHERE uuid=?", [maintenantMs(), '${b['motif']}'.trim(), b['uuid']]);
        final a0 = ar.first;
        await journalAppairage(appEvtAppareilRevoque,
            appareil: '${b['uuid']}', etiquette: a0['etiquette'], role: a0['role'], utilisateur: a0['utilisateur'], utilisateurLibelle: a0['utilisateur_libelle'], profil: a0['profil'], par: b['par'], motif: '${b['motif']}');
        pont.revoquerAuRelais('${b['uuid']}');
        return {'ok': true};
      case 'POST /admin/appareil/modifier':
        adminOk(req);
        final am = await base.select('SELECT * FROM appareils WHERE uuid=?', ['${b['uuid'] ?? ''}']);
        if (am.isEmpty) throw Err(404, 'appareil_inconnu', 'Appareil inconnu de la mère.', {'geste': 'Actualiser le tableau'});
        final a1 = am.first;
        if (a1['etat'] == 'revoque') throw Err(409, 'appareil_revoque', 'Un appareil révoqué ne se modifie plus.', {'geste': 'Émettre un nouveau code'});
        final etiq = b.containsKey('etiquette') ? '${b['etiquette'] ?? ''}'.trim() : a1['etiquette'];
        if (etiq == null || '$etiq'.isEmpty) throw Err(422, 'nom_requis', 'Le nom de l’appareil est obligatoire.', {'geste': 'Saisir le nom'});
        var util = a1['utilisateur'] as String?, utilLib = a1['utilisateur_libelle'] as String?;
        if (b.containsKey('utilisateur')) {
          final att = attributionDe(b);
          await refuserSiUtilisateurDejaAppaire(att.utilisateur, sauf: '${b['uuid']}');
          util = att.utilisateur;
          utilLib = att.libelle;
        }
        // Le profil d'un MOBILE se fixe par son code (profil et fonction relus à chaque dépôt) : il ne change que par un nouvel appairage.
        var profil = a1['profil'] as String?;
        var versionProfil = a1['profil_version'];
        if (b.containsKey('profil') && a1['role'] == 'fileul') {
          final p = profilPoste(b);
          if (p != profil) {
            profil = p;
            versionProfil = maintenantMs();
          }
        }
        await base.exec('UPDATE appareils SET etiquette=?, utilisateur=?, utilisateur_libelle=?, profil=?, profil_version=? WHERE uuid=?', [etiq, util, utilLib, profil, versionProfil, b['uuid']]);
        // RÉATTRIBUTION D'UN POSTE FILEUL (Direction, 24/11/2026) : un NOUVEL utilisateur reçoit un code à usage unique, rendu une seule fois ; l'ancien n'est plus reconnu au prochain échange du poste.
        // Le code est émis AVANT la ligne « appareil modifié » du journal (qui reste la dernière du geste).
        ({String code})? reattrib;
        if (a1['role'] == 'fileul' && util != null && util.isNotEmpty && util != a1['utilisateur']) {
          reattrib = await emettreCodeReattribution('${b['uuid']}', utilisateur: util, libelle: utilLib, etiquette: etiq, profil: profil, par: b['par']);
        } else if (a1['role'] == 'fileul' && util != a1['utilisateur']) {
          await base.exec('UPDATE appareils SET code_reattribution=NULL WHERE uuid=?', [b['uuid']]);
        }
        await journalAppairage(appEvtAppareilModifie, appareil: '${b['uuid']}', etiquette: etiq, role: a1['role'], utilisateur: util, utilisateurLibelle: utilLib, profil: profil, par: b['par']);
        // Un TÉLÉPHONE dont l'utilisateur attribué change reçoit sa nouvelle identité (nom, rôle, agent) par un message chiffré : il la signe et l'affiche sans nouvel appairage.
        if (a1['role'] == 'mobile' && util != a1['utilisateur']) await pont.publier('${b['uuid']}', {'type': 'attribution', 'utilisateur': await identiteAttribuee(util, utilLib)});
        return {'ok': true, 'profil_version': versionProfil, if (reattrib != null) 'code': reattrib.code};
      case 'POST /admin/code/retirer':
        // RETIRER DE LA LISTE un code clos (expiré ou annulé), avec motif (Direction, 26/11/2026) : jamais de suppression physique (RG-14), le code reste au registre et au journal d'appairage.
        adminOk(req);
        final cx = await base.select('SELECT * FROM codes WHERE ref=?', ['${b['ref'] ?? ''}']);
        if (cx.isEmpty) throw Err(404, 'code_inconnu', 'Code d’appairage inconnu de la mère.', {'geste': 'Actualiser le tableau'});
        final c1 = cx.first;
        if ((c1['utilise'] as int) != 0) throw Err(409, 'code_utilise', 'Ce code a déjà servi : il fait partie de l’appairage de l’appareil.', {'geste': 'Actualiser le tableau'});
        if (((c1['annule'] ?? 0) as int) == 0) {
          throw Err(409, 'code_ouvert', 'Ce code est encore valable : l’annuler avant de le retirer de la liste.', {'geste': 'Annuler le code'});
        }
        final rmr = appRefusMotif('${b['motif'] ?? ''}');
        if (rmr != null) throw Err(422, rmr.code, rmr.motif, {'geste': rmr.geste});
        await base.exec('UPDATE codes SET masque=1 WHERE ref=?', [b['ref']]);
        await journalAppairage(appEvtCodeRetire,
            ref: '${b['ref']}', etiquette: c1['etiquette'], role: c1['role'], utilisateur: c1['utilisateur'], utilisateurLibelle: c1['utilisateur_libelle'], profil: c1['profil'], par: b['par'], motif: '${b['motif']}'.trim());
        return {'ok': true};
      case 'POST /admin/code/modifier':
      case 'POST /admin/code/annuler':
        adminOk(req);
        final cr = await base.select('SELECT * FROM codes WHERE ref=?', ['${b['ref'] ?? ''}']);
        if (cr.isEmpty) throw Err(404, 'code_inconnu', 'Code d’appairage inconnu de la mère.', {'geste': 'Actualiser le tableau'});
        final c0 = cr.first;
        if ((c0['utilise'] as int) != 0) throw Err(409, 'code_utilise', 'Ce code a déjà servi : modifier l’appareil appairé.', {'geste': 'Actualiser le tableau'});
        if (((c0['annule'] ?? 0) as int) != 0) throw Err(409, 'code_annule', 'Ce code est déjà annulé.', {'geste': 'Actualiser le tableau'});
        if (cle == 'POST /admin/code/annuler') {
          final rm = appRefusMotif('${b['motif'] ?? ''}');
          if (rm != null) throw Err(422, rm.code, rm.motif, {'geste': rm.geste});
          await base.exec('UPDATE codes SET annule=1, motif=? WHERE ref=?', ['${b['motif']}'.trim(), b['ref']]);
          await journalAppairage(appEvtCodeAnnule,
              ref: '${b['ref']}', etiquette: c0['etiquette'], role: c0['role'], utilisateur: c0['utilisateur'], utilisateurLibelle: c0['utilisateur_libelle'], profil: c0['profil'], par: b['par'], motif: '${b['motif']}');
          return {'ok': true};
        }
        final etiqC = b.containsKey('etiquette') ? '${b['etiquette'] ?? ''}'.trim() : '${c0['etiquette'] ?? ''}';
        if (etiqC.isEmpty) throw Err(422, 'nom_requis', 'Le nom de l’appareil est obligatoire.', {'geste': 'Saisir le nom'});
        var utilC = c0['utilisateur'] as String?, libC = c0['utilisateur_libelle'] as String?;
        if (b.containsKey('utilisateur')) {
          final att = attributionDe(b);
          await refuserSiUtilisateurDejaAppaire(att.utilisateur, sauf: '${b['ref']}');
          utilC = att.utilisateur;
          libC = att.libelle;
        }
        final profilC = b.containsKey('profil') && c0['role'] != 'mobile' ? profilPoste(b) : c0['profil'] as String?;
        await base.exec('UPDATE codes SET etiquette=?, utilisateur=?, utilisateur_libelle=?, profil=? WHERE ref=?', [etiqC, utilC, libC, profilC, b['ref']]);
        await journalAppairage(appEvtCodeModifie, ref: '${b['ref']}', etiquette: etiqC, role: c0['role'], utilisateur: utilC, utilisateurLibelle: libC, profil: profilC, par: b['par']);
        return {'ok': true};
      case 'GET /admin/appairage/journal':
        adminOk(req);
        final depuisJ = int.tryParse(q['depuis'] ?? '') ?? 0;
        return {
          'evenements': (await base.select('SELECT * FROM appairage_journal WHERE id>? ORDER BY id LIMIT 200', [depuisJ])).toList(),
        };
      case 'POST /admin/lot':
        adminOk(req);
        return pont.lot(b);
      // LES TROIS LECTURES D'EXPLOITATION DE LA CONSOLE (Direction, 24/11/2026) : servies sous le verrou de la route, sans le reprendre ; aucune n'écrit (`console_exploitation.dart`).
      case 'GET /admin/plages-baux':
        adminOk(req);
        return lirePlagesEtBaux(this);
      case 'GET /admin/operations':
        adminOk(req);
        return lireJournalOperations(this, q);
      case 'GET /admin/lots':
        adminOk(req);
        return lireLotsTournee(this);
      case 'POST /admin/debloquer':
        adminOk(req);
        await base.poserMeta('bloque:${b['uuid']}', '');
        return {'ok': true};
      case 'POST /admin/resync':
        adminOk(req);
        final m2 = '${maintenantMs()}';
        await base.poserMeta('resync', m2);
        return {'marque': m2};
      case 'GET /admin/synchronisation':
        // Décision U 12 : l'écran « Synchronisation » du poste mère (santé des fileuls et des téléphones, battement, boîte du relais, publication).
        adminOk(req);
        return etatSynchronisationMere(this);
      case 'GET /admin/indicateurs-clinique':
        adminOk(req);
        return pont.indicateurs.etat();
      case 'GET /admin/indicateurs-clinique/apercu':
        adminOk(req);
        return {'instantane': await pont.indicateurs.instantane()};
      case 'POST /admin/indicateurs-clinique/reglages':
        adminOk(req);
        return pont.indicateurs.regler(b);
      case 'POST /admin/indicateurs-clinique/publier':
        adminOk(req);
        return pont.indicateurs.publier();
      // « Mon service » (23/11/2026) : le poste de la mère remet la vue de chaque service ; la mère la livre au seul téléphone de ce service.
      case 'POST /admin/mon-service':
        adminOk(req);
        return {'envoyes': await pont.indicateurs.diffuserMonService(((b['services'] ?? const {}) as Map).cast<String, Object?>(), forcer: b['forcer'] == true)};
      // ADR-0009 : la passerelle SMS (état et journal, réglage, dépôt d'un SMS composé par le poste, suivi des statuts).
      case 'GET /admin/sms':
        adminOk(req);
        return pont.sms.etat();
      case 'POST /admin/sms/reglages':
        adminOk(req);
        return pont.sms.regler(b);
      case 'POST /admin/sms/envoyer':
        adminOk(req);
        return pont.sms.envoyer(b);
      case 'POST /admin/sms/suivre':
        adminOk(req);
        return {'changes': await pont.sms.suivre()};
      case 'GET /admin/pair/etat':
        adminOk(req);
        return pair.etat();
      case 'POST /admin/pair/trancher':
        adminOk(req);
        return pair.trancher(b);
      case 'GET /admin/etat':
        adminOk(req);
        final marque = await base.meta('resync');
        final marqueOk = (marque == null || marque.isEmpty) ? null : marque;
        return {
          'epoch': await base.metaInt('epoch'),
          'seq_max': await seqMax(),
          'appareils': (await base.select(
                  'SELECT uuid,etiquette,role,etat,dernier_contact,dernier_releve,dernier_seq,derive_ms,profil,fonction,appaire_le,service,utilisateur,utilisateur_libelle,version,profil_version,revoque_le,motif_revocation,premiere_connexion,mdp_defini FROM appareils'))
              .toList(),
          // ADR-0010 : les appareils « À réappairer » après un changement de relais, et le relais en vigueur.
          'a_reappairer': [for (final r in await base.select("SELECT k FROM meta WHERE k LIKE 'a_reappairer:%' AND v='1'")) '${r['k']}'.substring('a_reappairer:'.length)],
          // LES TÉLÉPHONES APPAIRÉS AVANT L'UTILISATEUR ATTRIBUÉ (24/11/2026) : leur code ne portait aucun utilisateur ; le téléphone n'a pas l'empreinte du code et garde le code PIN. La console
          // les dit « à réappairer » (un code attribué ouvre la première connexion par mot de passe).
          'a_reappairer_pin': [
            for (final r in await base.select(
                "SELECT a.uuid FROM appareils a LEFT JOIN codes c ON c.ref=a.code_ref WHERE a.role='mobile' AND a.etat<>'revoque' AND COALESCE(a.utilisateur,'')<>'' AND COALESCE(c.utilisateur,'')='' AND a.premiere_connexion IS NULL"))
              '${r['uuid']}'
          ],
          'relais_adresse': adresseRelais,
          // ALERTE DE SILENCE PAR POSTE (24/11/2026, lot G) : les appareils que le relais dit silencieux (identifiant, type, dernier signe, délai, début), effacés à leur retour.
          'silences': jsonDecode(await base.meta('silences_relais') ?? '[]'),
          // Le chemin du dernier échange de chaque poste fileul (`local` ou `relais`) ; absent : jamais échangé.
          'chemins': {for (final r in await base.select("SELECT k, v FROM meta WHERE k LIKE 'chemin:%'")) '${r['k']}'.substring('chemin:'.length): '${r['v']}'},
          // Les codes ÉMIS et pas encore saisis (jamais le code lui-même, seulement sa RÉFÉRENCE) : le tableau des appareils montre « Code émis » dès l'émission.
          'codes': (await base.select(
                  'SELECT ref,etiquette,role,profil,fonction,service,cree_le,utilisateur,utilisateur_libelle FROM codes WHERE utilise=0 AND COALESCE(annule,0)=0 ORDER BY cree_le DESC'))
              .toList(),
          // Les codes jamais utilisés et EXPIRÉS ou ANNULÉS (RG-14 : ils restent au registre et au journal d'appairage) ; les 100 derniers. Un code clos n'est LISTÉ que s'il est le dernier de son
          // utilisateur : chaque « Régénérer » laissait une ligne de plus (doublons constatés à la clinique, 26/11/2026) ; un utilisateur déjà appairé (ou qui a un code ouvert) n'en montre plus aucun.
          'codes_clos': (await base.select(
                  'SELECT c.ref,c.etiquette,c.role,c.profil,c.fonction,c.service,c.cree_le,c.utilisateur,c.utilisateur_libelle,COALESCE(c.annule,0) AS annule,c.motif FROM codes c '
                  'WHERE c.utilise=0 AND COALESCE(c.masque,0)=0 AND COALESCE(c.annule,0)=1 '
                  "AND (COALESCE(c.utilisateur,'')='' OR NOT EXISTS (SELECT 1 FROM codes d WHERE d.utilisateur=c.utilisateur AND d.code<>c.code AND "
                  '(d.utilise=1 OR COALESCE(d.annule,0)=0 OR COALESCE(d.cree_le,0)>COALESCE(c.cree_le,0) OR (COALESCE(d.cree_le,0)=COALESCE(c.cree_le,0) AND ${_ordreInsertion('d', 'c')})))) '
                  'ORDER BY c.cree_le DESC LIMIT 100'))
              .toList(),
          'derives': (await base.select('SELECT uuid FROM appareils WHERE derive_ms>?', [_deriveMaxMs])).map((x) => x['uuid']).toList(),
          'conflits_ouverts': (await base.select("SELECT COUNT(*) AS n FROM conflits WHERE etat='ouvert'")).first['n'],
          'resync': {
            'marque': marqueOk,
            'acks': marqueOk == null ? [] : (await base.select('SELECT appareil FROM acks WHERE marque=?', [marqueOk])).map((x) => x['appareil']).toList(),
          },
          'reinit_ouverte': await reinitOuverte(),
          'nb_operations': (await base.select('SELECT COUNT(*) AS n FROM operations')).first['n'],
          'rep_seq': await base.metaInt('rep_seq'),
          'rep_n': await base.metaInt('rep_n'),
          'alertes': pont.alertes,
          'restauration': await base.meta('restauration'),
          'bloques': (await base.select("SELECT k FROM meta WHERE k LIKE 'bloque:%' AND v<>''")).map((x) => (x['k'] as String).substring(7)).toList(),
          'depot': base.dialecte,
        };
      case 'POST /admin/sauvegarder':
        adminOk(req);
        final chemin = await sauvegarderChiffre(prefixe: 'manuelle');
        return {'fichier': chemin, 'scans': dernierRapportScans};
      case 'POST /admin/sauvegarde/verifier':
        // Mise à jour du logiciel (17/11/2026) : la dernière sauvegarde chiffrée est RELUE (déchiffrée, base ouverte, intégrité contrôlée), sans rien écrire hors d'un fichier temporaire.
        adminOk(req);
        return verifierDerniereSauvegarde();
      case 'GET /admin/maj/etat':
        // L'écran « Mise à jour du logiciel » : formats, déploiement en cours, fileuls et format déclaré par chacun (aucune donnée de santé).
        adminOk(req);
        return etatMiseAJourMere(base, DateTime.fromMillisecondsSinceEpoch(maintenantMs()));
      case 'POST /admin/maj/deploiement':
        adminOk(req);
        await declarerDeploiement(base, b['actif'] == true);
        await evenement('info', 'maj', b['actif'] == true ? 'Déploiement de la mise à jour déclaré en cours' : 'Déploiement de la mise à jour déclaré terminé');
        return etatMiseAJourMere(base, DateTime.fromMillisecondsSinceEpoch(maintenantMs()));
      case 'POST /admin/maj/schema':
        // Le format de la mère se pose EXPLICITEMENT, après la migration du magasin (le démarrage ne migre jamais seul).
        adminOk(req);
        await marquerSchemaMere(base, nb(b['schema']).toInt(), retourArriere: b['retourArriere'] == true);
        await evenement('info', 'maj', 'Format des données de la mère posé : ${nb(b['schema']).toInt()}');
        return etatMiseAJourMere(base, DateTime.fromMillisecondsSinceEpoch(maintenantMs()));
      case 'GET /admin/schema':
        adminOk(req);
        return {'schema': await base.metaInt(schemaCleMeta), 'logiciel': schemaDonneesCourant, 'importee_le': await base.meta('importee_le')};
      case 'GET /admin/export-contenu':
        // L'export portable de la mère : les lignes de sa base, SANS la clé ni les codes d'appairage (retirés au scellement par le poste, qui détient la clé). Réservé à l'administrateur.
        adminOk(req);
        return await verrou.executer(() => extraireMere(base));
      // --- les scans : la mère les range, un fileul les lit chez elle (blocs scellés). Jamais le relais. ---
      case 'GET /sync/fichier/info':
        await _appareilFichiers(req);
        return _infoFichiers();
      case 'GET /sync/fichier/etat':
        await _appareilFichiers(req);
        return _etatFichier(q['sha'] ?? '');
      case 'POST /sync/fichier/bloc':
        final af = await _appareilFichiers(req);
        return _recevoirFichier(af.uuid, b, scelle: true);
      case 'GET /sync/fichier/bloc':
        final ag = await _appareilFichiers(req);
        return _servirFichier(ag.uuid, q, scelle: true);
      case 'GET /admin/fichiers/info':
        adminOk(req);
        return _infoFichiers();
      case 'GET /admin/fichiers/etat':
        adminOk(req);
        return _etatFichier(q['sha'] ?? '');
      case 'POST /admin/fichiers/bloc':
        adminOk(req);
        return _recevoirFichier('mere', b, scelle: false);
      case 'GET /admin/fichiers/bloc':
        adminOk(req);
        return _servirFichier('mere', q, scelle: false);
      case 'GET /admin/fichiers/controle':
        adminOk(req);
        return _stock().controler();
      case 'POST /admin/fichiers/sauvegarder':
        adminOk(req);
        return _sauvegarderScans(destination: '${b['destination'] ?? ''}');
      case 'POST /admin/fichiers/restaurer':
        adminOk(req);
        return _fichiersErr(() => _stock().restaurer('${b['source'] ?? ''}'));
      case 'POST /admin/fichiers/dossier':
        adminOk(req);
        final r = _fichiersErr(() => _stock().changerDossier('${b['dossier'] ?? ''}'));
        await evenement('info', 'fichiers', 'Dossier des scans déplacé : ${r['ancien']} vers ${r['nouveau']} (${r['copies']} copié(s), ancien dossier conservé)');
        return r;
      case 'GET /admin/supervision':
        adminOk(req);
        final controles = await controlesMere(this);
        return {'etat': etatGlobal(controles), 'controles': controles, 'depot': base.dialecte, 'quand': maintenantMs()};
      case 'GET /admin/journal':
        adminOk(req);
        final lim = min(int.tryParse(q['limite'] ?? '') ?? 100, 500);
        return (await base.select('SELECT id,quand,niveau,source,message FROM evenements ORDER BY id DESC LIMIT ?', [lim])).toList();
      case 'GET /admin/liste':
        adminOk(req);
        final lignes = await base.select('SELECT id,data,archive FROM fiches WHERE collection=? ORDER BY id', [q['collection'] ?? '']);
        return [
          for (final r in lignes) {'id': r['id'], 'data': jsonDecode(r['data'] as String), 'archive': (r['archive'] as num) != 0}
        ];
      case 'GET /admin/fiche':
        adminOk(req);
        final f = await lire(q['collection'] ?? '', q['id'] ?? '');
        return f == null ? {'absente': true} : {'data': f.data, 'fieldseq': f.fieldseq, 'archive': f.archive};
      case 'GET /admin/compte':
        adminOk(req);
        return {'n': (await base.select('SELECT COUNT(*) AS n FROM fiches WHERE collection=? AND archive=0', [q['collection']])).first['n']};
      // L'EMPREINTE DE LA CLÉ DE LA CLINIQUE (SHA-256, jamais la clé) : l'écran « Clé de clinique » la montre pour la comparer au scellé (essai de parcours du 25/11/2026 :
      // la console disait « non disponible » alors que la mère la connaît).
      case 'GET /admin/cle/empreinte':
        adminOk(req);
        return {'empreinte': cr.sha256.convert(base64.decode(pont.cleBase64)).toString()};
      case 'GET /admin/empreinte':
        adminOk(req);
        final rows = (await base.select('SELECT collection,id,data,archive FROM fiches ORDER BY collection,id')).toList();
        return {'empreinte': sha256hex(enJson(rows)), 'n': rows.length};
      case 'GET /admin/conflits':
        adminOk(req);
        return (await base.select('SELECT * FROM conflits ORDER BY id')).toList();
      case 'POST /admin/trancher':
        adminOk(req);
        return base.tx(() async {
          final r = await base.select('SELECT * FROM conflits WHERE id=?', [b['id']]);
          if (r.isEmpty || r.first['etat'] != 'ouvert') throw Err(422, 'conflit_inconnu', 'Conflit inexistant ou déjà tranché.');
          final c = r.first;
          if (b['decision'] == 'b') {
            final f = (await lire(c['collection'] as String, c['fiche'] as String))!;
            final val = jsonDecode(c['b'] as String);
            final op = {'id': 'tranche-${c['id']}-${uuid7()}', 'collection': c['collection'], 'fiche': c['fiche'], 'type': 'modifier', 'champs': {c['champ']: val}, 'hlc': maintenantMs()};
            final seq = await journaliser(op, {c['champ'] as String: val}, 'mere');
            f.data[c['champ'] as String] = val;
            f.fieldseq[c['champ'] as String] = seq;
            await ecrire(c['collection'] as String, c['fiche'] as String, f);
          }
          await base.exec("UPDATE conflits SET etat='tranche', decision=? WHERE id=?", [b['decision'], c['id']]);
          return {'ok': true};
        });
      case 'POST /admin/referentiel':
        adminOk(req);
        return base.tx(() async {
          final existe = await lire('${b['collection']}', '${b['fiche']}');
          final champs = ((b['champs'] ?? {}) as Map).cast<String, Object?>();
          // `type: restaurer` : la mère remet en activité une fiche qu'elle a archivée (D6, RG-14) ; toute autre valeur est ignorée.
          final restaure = b['type'] == 'restaurer' && existe != null;
          final op = <String, Object?>{
            'id': 'ref-${uuid7()}', 'collection': b['collection'], 'fiche': b['fiche'], 'type': restaure ? 'restaurer' : (existe != null ? 'modifier' : 'creer'),
            'champs': champs, 'hlc': maintenantMs(), 'vu': <String, Object?>{},
          };
          if (existe != null && !restaure) op['vu'] = {for (final k in champs.keys) k: nb(existe.fieldseq[k])};
          return traiter(op, Appareil('mere', 'mere'));
        });
      case 'POST /admin/stock':
        adminOk(req);
        return base.tx(() => traiter({
              'id': 'stk-${uuid7()}', 'collection': 'stock', 'fiche': b['article'], 'type': 'creer', 'champs': {'qte': b['qte']}, 'hlc': maintenantMs(),
            }, Appareil('mere', 'mere')));
      case 'POST /admin/reinit-fenetre':
        adminOk(req);
        await base.poserMeta('reinit_ouverte', b['ouvrir'] == true ? 1 : 0);
        await base.poserMeta('reinit_ouverte_ms', b['ouvrir'] == true ? maintenantMs() : 0);
        return {'ouverte': b['ouvrir'] == true, 'duree_minutes': (await fenetreReinit()).inMinutes};
      case 'POST /admin/reinitialiser':
        adminOk(req);
        return reinitialiser(b);
    }
    throw Err(404, 'route_inconnue', 'Route inconnue.');
  }

  /// Les collections que la mise en production ne touche JAMAIS à la mère : les essentielles du moteur, les référentiels (famille R : la mère seule les écrit,
  /// donc aussi la configuration diffusée aux postes), les hachés de mots de passe, le battement des postes et les variations de compteur (un compteur n'est
  /// pas une fiche qu'on archive : il se reconstitue par addition).
  Set<String> get collectionsConserveesParArchivage => {
        ...essentielles,
        for (final e in familles.entries)
          if (e.value == 'R') e.key,
        'identifiants',
        'postesClinique',
        'deltasCompteurs',
      };

  /// `POST /admin/reinitialiser` : la mise en production de la mère. DEUX modes, et le défaut ARCHIVE (décision D6 de la Direction, 09/11/2026, RG-14) :
  ///
  /// * `archiver` (défaut, motif OBLIGATOIRE) : chaque fiche ACTIVE des collections d'activité passe à l'état archivé, par une opération `archiver` du journal
  ///   — donc propagée aux fileuls et aux mobiles comme n'importe quel archivage, sans purge ni changement d'époque. Les brouillons sont archivés comme les
  ///   autres. L'époque, les plages de numéros et les compteurs de séries `next_patient_<année>` ne bougent pas : un code archivé n'est jamais réattribué (RG-01). Rend le bilan par collection.
  /// * `supprimer` (exige `suppression_physique: true`) : le vidage destructif d'origine — il CONTREDIT RG-14, change l'époque et remet la numérotation à
  ///   zéro. Gardé pour remettre à neuf une mère d'essai.
  ///
  /// Mêmes garde-fous dans les deux cas : fenêtre ouverte (30 min), nom de la clinique à l'identique, second profil, sauvegarde préalable non désactivable.
  Future<Map<String, Object?>> reinitialiser(Map<String, Object?> b) async {
    final mode = '${b['mode'] ?? 'archiver'}';
    if (mode != 'archiver' && mode != 'supprimer') throw Err(422, 'mode_invalide', 'Mode de réinitialisation inconnu : $mode (archiver ou supprimer).');
    if (!await reinitOuverte()) throw Err(403, 'reinit_fermee', 'La réinitialisation est fermée : l’administrateur doit ouvrir la fenêtre.');
    if (b['confirmation'] != _clinique) throw Err(422, 'confirmation_invalide', 'Saisir le nom de la clinique pour confirmer.');
    if (b['second'] == null || b['second'] == '' || b['second'] == false) throw Err(422, 'second_profil_requis', 'Un second profil (Direction) doit confirmer.');
    final motif = '${b['motif'] ?? ''}'.trim();
    if (mode == 'archiver' && motif.isEmpty) throw Err(422, 'motif_requis', 'Un motif est obligatoire pour archiver le jeu de démonstration (journalisé, RG-12).');
    if (mode == 'supprimer' && b['suppression_physique'] != true) {
      throw Err(422, 'suppression_physique_non_confirmee',
          'La suppression physique contredit RG-14 : la confirmer explicitement (suppression_physique), ou archiver le jeu de démonstration.');
    }
    final sauvegarde = await base.sauvegarder('avant-reinit');
    if (mode == 'archiver') {
      await evenement('alerte', 'administration', 'Archivage du jeu de démonstration (motif : $motif ; second profil : ${b['second']} ; sauvegarde préalable : $sauvegarde)');
      final conservees = collectionsConserveesParArchivage;
      final archivees = <String, int>{}, brouillons = <String, int>{};
      final marques = <String, Object?>{'_archiveLe': DateTime.now().toIso8601String(), '_archivePar': 'mere', '_motifArchivage': cfbMotifArchivageJeuDemo};
      await base.tx(() async {
        final collections = [for (final r in await base.select('SELECT DISTINCT collection FROM fiches ORDER BY collection')) r['collection'] as String];
        for (final c in collections) {
          if (conservees.contains(c)) continue;
          for (final r in await base.select('SELECT id FROM fiches WHERE collection=? AND archive=0 ORDER BY id', [c])) {
            final id = r['id'] as String;
            final f = (await lire(c, id))!;
            // Deux opérations STANDARD, que tout récepteur (fileul, mobile, restauration du relais) sait déjà rejouer : les marques (date, auteur, motif) en
            // `modifier`, puis l'`archiver`. Aucun type nouveau, donc aucun récepteur à toucher.
            final seq = await journaliser({'id': 'archi-m-${uuid7()}', 'collection': c, 'fiche': id, 'type': 'modifier', 'hlc': maintenantMs()}, marques, 'mere');
            await journaliser({'id': 'archi-a-${uuid7()}', 'collection': c, 'fiche': id, 'type': 'archiver', 'hlc': maintenantMs()}, <String, Object?>{}, 'mere');
            if (f.data['statut'] == 'brouillon') brouillons[c] = (brouillons[c] ?? 0) + 1;
            f.archive = true;
            f.data.addAll(marques);
            for (final k in marques.keys) {
              f.fieldseq[k] = seq;
            }
            await ecrire(c, id, f);
            archivees[c] = (archivees[c] ?? 0) + 1;
          }
        }
        // Les fiches FICTIVES des collections conservées (vacataires « fictifs de démonstration » des prestataires externes, `cfbFichesDuJeuConservees`) sont du jeu : archivées aussi.
        for (final c in cfbFichesDuJeuConservees.keys) {
          for (final r in await base.select('SELECT id FROM fiches WHERE collection=? AND archive=0 ORDER BY id', [c])) {
            final id = r['id'] as String;
            final f = (await lire(c, id))!;
            if (!cfbEstFicheDuJeuConservee(c, f.data)) continue;
            final seq = await journaliser({'id': 'archi-m-${uuid7()}', 'collection': c, 'fiche': id, 'type': 'modifier', 'hlc': maintenantMs()}, marques, 'mere');
            await journaliser({'id': 'archi-a-${uuid7()}', 'collection': c, 'fiche': id, 'type': 'archiver', 'hlc': maintenantMs()}, <String, Object?>{}, 'mere');
            f.archive = true;
            f.data.addAll(marques);
            for (final k in marques.keys) {
              f.fieldseq[k] = seq;
            }
            await ecrire(c, id, f);
            archivees[c] = (archivees[c] ?? 0) + 1;
          }
        }
        await base.poserMeta('reinit_ouverte', 0);
        await base.poserMeta('reinit_ouverte_ms', 0);
      });
      final total = archivees.values.fold<int>(0, (a, n) => a + n);
      await evenement('info', 'administration',
          'Archivage du jeu de démonstration : $total fiche(s) archivée(s) dans ${archivees.length} collection(s), dont ${brouillons.values.fold<int>(0, (a, n) => a + n)} brouillon(s)');
      return {'mode': 'archiver', 'sauvegarde': sauvegarde, 'epoch': await base.metaInt('epoch'), 'archivees': archivees, 'brouillons': brouillons, 'total': total, 'motif': cfbMotifArchivageJeuDemo};
    }
    await evenement('alerte', 'administration', 'Réinitialisation des données : SUPPRESSION PHYSIQUE (sauvegarde préalable : $sauvegarde)');
    // CE QUE LA SUPPRESSION PHYSIQUE GARDE : exactement ce que l'archivage garde ([collectionsConserveesParArchivage] : essentielles du moteur, référentiels et configuration diffusée aux postes,
    // comptes, battement des postes, compteurs). Avant le 21/11/2026 elle ne gardait que `essentielles` et effaçait aussi les référentiels et la configuration de la mère.
    // Tout le reste est de l'ACTIVITÉ : fiches actives ET ARCHIVÉES (celles de l'utilisateur et celles de la mise en production), journal d'opérations, journal technique, scans.
    final conservees = collectionsConserveesParArchivage;
    final liste = conservees.map((c) => "'$c'").join(',');
    final nFiches = ((await base.select('SELECT COUNT(*) AS n FROM fiches WHERE collection NOT IN ($liste)')).first['n'] as num).toInt();
    final nArchivees = ((await base.select('SELECT COUNT(*) AS n FROM fiches WHERE archive=1 AND collection NOT IN ($liste)')).first['n'] as num).toInt();
    var nFictives = 0;
    await base.tx(() async {
      await base.exec('DELETE FROM operations WHERE collection NOT IN ($liste)');
      await base.exec('DELETE FROM fiches WHERE collection NOT IN ($liste)');
      // Les fiches FICTIVES des collections conservées (prestataires externes du jeu) partent aussi, avec leurs opérations : ni archivées ni actives ne restent.
      for (final c in cfbFichesDuJeuConservees.keys) {
        for (final r in await base.select('SELECT id FROM fiches WHERE collection=?', [c])) {
          final id = r['id'] as String;
          final f = await lire(c, id);
          if (f == null || !cfbEstFicheDuJeuConservee(c, f.data)) continue;
          await base.exec('DELETE FROM operations WHERE collection=? AND fiche=?', [c, id]);
          await base.exec('DELETE FROM fiches WHERE collection=? AND id=?', [c, id]);
          nFictives++;
        }
      }
      for (final t in ['resultats', 'conflits', 'plages', 'baux', 'acks', 'portee']) {
        await base.exec('DELETE FROM $t');
      }
      // Le JOURNAL TECHNIQUE du jeu de test part aussi : une seule ligne le remplace, ci-dessous (RG-12).
      await base.exec('DELETE FROM evenements');
      await base.poserMeta('epoch', await base.metaInt('epoch') + 1);
      // L'époque de la SUPPRESSION PHYSIQUE est dite aux fileuls (réponse 409 `epoch_inconnue`) : un fileul qui change d'époque à cause d'elle purge aussi son activité locale. Un changement d'époque dû à
      // une restauration de la mère ne la porte pas : le fileul n'efface rien.
      await base.poserMeta('epoch_suppression', await base.metaInt('epoch'));
      await base.poserMeta('reinit_ouverte', 0);
      await base.poserMeta('reinit_ouverte_ms', 0);
      await base.exec("DELETE FROM meta WHERE k LIKE 'next_patient%'");
      await base.poserMeta(Mere.cleSeriePatients(DateTime.now().year), rangInitialSeriePatients);
      await base.poserMeta('marqueur_epoch', 1);
    });
    // Les DOCUMENTS NUMÉRISÉS (courriers, dossiers patient) sont de l'activité : leurs fiches viennent de partir, leurs fichiers aussi (jamais d'orphelin qui garderait une donnée de patient).
    final scans = stockFichiers?.purger() ?? 0;
    await evenement('alerte', 'administration',
        'Réinitialisation des données : SUPPRESSION PHYSIQUE du jeu de test : ${nFiches + nFictives} fiche(s) supprimée(s) (dont $nArchivees archivée(s)), $scans fichier(s) numérisé(s) effacé(s), journal technique vidé ; second profil : ${b['second']} ; sauvegarde préalable : $sauvegarde');
    return {'mode': 'supprimer', 'sauvegarde': sauvegarde, 'epoch': await base.metaInt('epoch'), 'fiches': nFiches + nFictives, 'archiveesSupprimees': nArchivees, 'fichiers': scans};
  }


  // --- fichiers numérisés -------------------------------------------------------------------------------------------
  StockFichiers _stock() {
    final s = stockFichiers;
    if (s == null) throw Err(503, 'fichiers_non_configures', 'Le dossier des scans n’est pas configuré sur la mère.', {'geste': 'Régler le dossier des scans dans les paramètres de la mère.'});
    return s;
  }

  /// Un téléphone ne reçoit AUCUN scan (RG-13 : le mobile ne porte ni le dossier ni les courriers). Un poste fileul révoqué est refusé par `auth`.
  Future<Appareil> _appareilFichiers(HttpRequest req) async {
    final a = await auth(req);
    if (a.role == 'mobile') throw Err(403, 'mobile_sans_scans', 'Un téléphone ne reçoit ni courrier ni document de dossier patient (RG-13).', {'geste': 'Utiliser un poste.'});
    return a;
  }

  T _fichiersErr<T>(T Function() f) {
    try {
      return f();
    } on DocErreur catch (e) {
      throw Err(e.code == 'FICHIER_ALTERE' ? 409 : 422, e.code, e.motif, {'geste': e.geste});
    }
  }

  Map<String, Object?> _infoFichiers() {
    final s = _stock();
    return {'dossier': s.dossier, 'fichiers': s.nombre, 'octets': s.octetsTotal, 'tailleMax': (cfg.tailleMaxFichier ?? () => 10 * 1024 * 1024)()};
  }

  Map<String, Object?> _etatFichier(String sha) {
    final s = _stock();
    return {'present': s.existe(sha), 'recus': s.blocsRecus(sha)};
  }

  Future<Map<String, Object?>> _recevoirFichier(String appareil, Map<String, Object?> b, {required bool scelle}) async {
    final s = _stock();
    Map<String, Object?> c;
    if (scelle) {
      final e = (b['enveloppe'] as Map?)?.cast<String, Object?>();
      if (e == null) throw Err(400, 'enveloppe_absente', 'Le bloc doit être scellé avec la clé de clinique.');
      if (e['appareil'] != appareil || e['dir'] != 'fichier') throw Err(403, 'enveloppe_deplacee', 'Enveloppe émise par un autre appareil ou pour un autre usage.');
      try {
        c = await pont.env.dechiffrer(e);
      } catch (_) {
        throw Err(400, 'enveloppe_alteree', 'Le bloc ne s’authentifie pas : altéré, ou scellé avec une autre clé.');
      }
    } else {
      c = (b['charge'] as Map?)?.cast<String, Object?>() ?? (throw Err(400, 'charge_absente', 'Charge absente.'));
    }
    try {
      final octets = base64.decode('${c['b64']}');
      if (c['rattacher'] == true) {
        // Le fichier est déjà chez la mère : un second NOM normalisé pour les mêmes octets (même contenu, autre fiche).
        await s.deposer(octets: octets, sha256: '${c['sha']}', nomNormalise: '${c['nom']}');
        return {'recu': 1, 'complet': true};
      }
      return await s.recevoirBloc(
          sha256: '${c['sha']}',
          nomNormalise: '${c['nom']}',
          nomOrigine: '${c['nomOrigine'] ?? ''}',
          famille: '${c['famille'] ?? ''}',
          taille: (c['taille'] as num).toInt(),
          index: (c['index'] as num).toInt(),
          total: (c['total'] as num).toInt(),
          octets: octets,
          tailleMax: (cfg.tailleMaxFichier ?? () => 10 * 1024 * 1024)());
    } on DocErreur catch (e) {
      throw Err(422, e.code, e.motif, {'geste': e.geste});
    }
  }

  /// UN BAIL DE STOCK (part réservée à un poste, consommable hors ligne sans jamais rendre le stock négatif : RG-03). Le même calcul pour le réseau local (`POST /sync/bail`) et
  /// pour le relais (message `bail`, ADR-0010, 24/11/2026). Sous la transaction de l'appelant.
  Future<Map<String, Object?>> accorderBail(String appareil, String article, Object? qte) async {
    final f = await lire('stock', article);
    if (f == null) throw Err(422, 'fiche_inconnue', 'Article inconnu : $article', {'geste': 'Vérifier l’article demandé (référence du stock de la mère).'});
    final dispo = (f.data['qte'] as num) - await reserve(article);
    final accorde = max(0, min(nb(qte), dispo));
    await base.exec('INSERT INTO baux(appareil,article,reste) VALUES(?,?,?) ON CONFLICT(appareil,article) DO UPDATE SET reste=baux.reste+excluded.reste', [appareil, article, accorde]);
    final reste = (await base.select('SELECT reste FROM baux WHERE appareil=? AND article=?', [appareil, article])).first['reste'];
    return {'accorde': accorde, 'reste': reste};
  }

  /// LES SCANS PAR LE RELAIS (24/11/2026, limites du relais corrigées) : une demande `fichier` déposée par un poste fileul au relais (chiffrée par SA clé d'appareil) est servie
  /// par EXACTEMENT les mêmes fonctions que `/sync/fichier/*` en réseau local : chaque bloc (au plus [tailleBloc] octets) reste scellé par la clé de clinique À L'INTÉRIEUR de
  /// l'enveloppe d'appareil ; la reprise est celle du réseau local (`etat` dit les blocs déjà reçus). Liste FERMÉE de quatre demandes ; un téléphone n'y a pas droit (RG-13).
  /// Rend (statut, corps) : un refus est nommé (`code`, `motif`, `geste`), jamais levé.
  Future<(int, Map<String, Object?>)> fichierParRelais(Appareil app, String methode, String chemin, Map<String, Object?> corps) async {
    try {
      if (app.role == 'mobile') throw Err(403, 'mobile_sans_scans', 'Un téléphone ne reçoit ni courrier ni document de dossier patient (RG-13).', {'geste': 'Utiliser un poste.'});
      final u = Uri.parse(chemin);
      final q = u.queryParameters;
      switch ('$methode ${u.path}') {
        case 'GET /sync/fichier/info':
          return (200, _infoFichiers());
        case 'GET /sync/fichier/etat':
          return (200, _etatFichier(q['sha'] ?? ''));
        case 'POST /sync/fichier/bloc':
          return (200, await _recevoirFichier(app.uuid, corps, scelle: true));
        case 'GET /sync/fichier/bloc':
          return (200, await _servirFichier(app.uuid, q, scelle: true));
        // Contact de l'éditeur (11/12/2026) : la demande d'un poste qui ne joint la mère que par le relais, remise au relais par la mère (secret + signature).
        case 'POST /sync/contact-editeur':
          return (200, await relayerContactEditeur(this, corps));
      }
      return (404, {'code': 'demande_inconnue', 'motif': 'Demande de fichier inconnue : $methode ${u.path}.', 'geste': 'Mettre à jour le poste.'});
    } on Err catch (e) {
      return (e.statut, e.corps);
    }
  }

  Future<Map<String, Object?>> _servirFichier(String appareil, Map<String, String> q, {required bool scelle}) async {
    final s = _stock();
    try {
      final r = await s.bloc(q['sha'] ?? '', int.tryParse(q['i'] ?? '') ?? 0);
      if (r == null) throw Err(404, 'fichier_absent', 'La mère ne détient pas ce fichier.', {'geste': 'Vérifier le dossier des scans de la mère (contrôle, restauration).'});
      final charge = <String, Object?>{'sha': q['sha'], 'nom': r.nomNormalise, 'taille': r.taille, 'index': int.parse(q['i'] ?? '0'), 'total': r.total, 'b64': base64.encode(r.octets)};
      if (!scelle) return {'charge': charge};
      final n = int.parse(q['i'] ?? '0');
      return {'enveloppe': await pont.env.chiffrer(charge, id: 'fichier-${q['sha']}-$n', appareil: appareil, dir: 'fichier', n: n)};
    } on DocErreur catch (e) {
      throw Err(e.code == 'FICHIER_ALTERE' ? 409 : 422, e.code, e.motif, {'geste': e.geste});
    }
  }

  /// Copie incrémentale et VÉRIFIÉE du dossier des scans, avec la sauvegarde chiffrée de la base (même cadence). `null` : service des fichiers fermé.
  Map<String, Object?>? _sauvegarderScans({String destination = ''}) {
    final s = stockFichiers;
    if (s == null) return null;
    final dest = destination.isNotEmpty ? destination : '${cfg.dossierSauvegardes}${Platform.pathSeparator}scans';
    return _fichiersErr(() => s.sauvegarder(dest));
  }

  /// LA COPIE LOCALE DES SCANS, à la période du réglage `fichiers.periodeSauvegardeMinutes` (60 par défaut) : incrémentale (seuls les fichiers nouveaux ou changés) et VÉRIFIÉE (chaque
  /// fichier relu et comparé à son empreinte). Une destination qui disparaît (disque débranché, dossier effacé) lève l'alerte `DESTINATION_SCANS_ABSENTE` une fois, puis
  /// `DESTINATION_SCANS_RETROUVEE` ; elle n'est pas recréée en silence quand son dossier PARENT a disparu. Rend `null` si ce n'est pas l'heure, ou si le service est fermé.
  Future<Map<String, Object?>?> copierScansSiDu({bool force = false}) async {
    final s = stockFichiers;
    if (s == null || _scansEnCours) return null;
    final periodeMs = await verrou.executer(() => seuilMere(base, mereCleSauvegardeScansMinutes, DateTime.fromMillisecondsSinceEpoch(maintenantMs()))) * 60 * 1000;
    if (!force && maintenantMs() - await verrou.executer(() => base.metaInt('derniere_copie_scans')) < periodeMs) return null;
    _scansEnCours = true;
    try {
      final dest = '${cfg.dossierSauvegardes}${Platform.pathSeparator}scans';
      final parent = Directory(cfg.dossierSauvegardes);
      if (!parent.existsSync() && cfg.dossierSauvegardes.isNotEmpty && !_peutCreer(parent)) {
        if (!_destinationScansAbsente) evenementAsync('alerte', 'sauvegarde', 'DESTINATION_SCANS_ABSENTE : le dossier de sauvegarde des scans (${cfg.dossierSauvegardes}) a disparu ; la copie des scans est suspendue. Rebrancher le disque ou rétablir le dossier.');
        _destinationScansAbsente = true;
        return {'code': 'DESTINATION_SCANS_ABSENTE', 'destination': dest};
      }
      if (_destinationScansAbsente) evenementAsync('info', 'sauvegarde', 'DESTINATION_SCANS_RETROUVEE : la copie des scans reprend.');
      _destinationScansAbsente = false;
      final r = dernierRapportScans = _sauvegarderScans();
      await verrou.executer(() => base.poserMeta('derniere_copie_scans', maintenantMs()));
      if (r != null) {
        final anomalies = (r['alteres'] as List).length + (r['manquants'] as List).length;
        evenementAsync(anomalies == 0 ? 'info' : 'alerte', 'sauvegarde', 'Copie des scans : ${r['copies']} copié(s), ${r['inchanges']} inchangé(s), $anomalies anomalie(s) (${r['destination']})');
      }
      return r;
    } catch (e) {
      evenementAsync('erreur', 'sauvegarde', 'Copie des scans impossible : $e');
      return {'code': 'COPIE_SCANS_IMPOSSIBLE', 'motif': '$e'};
    } finally {
      _scansEnCours = false;
    }
  }

  /// Le dossier parent peut-il être créé ? (un disque débranché : non). Un dossier simplement absent d'un disque présent se recrée.
  bool _peutCreer(Directory d) {
    try {
      d.createSync(recursive: true);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Lot BAK : les routes d'administration de la copie hors site, HORS verrou (elles travaillent sur le réseau et le disque ; seules les lectures et écritures de la base prennent le verrou).
  Future<Object?> routeHorsSite(String cle, HttpRequest req, Map<String, Object?> b, Map<String, String> q) async {
    adminOk(req);
    try {
      switch (cle) {
        case 'GET /admin/horssite/etat':
          return await horsSite.etat();
        case 'GET /admin/horssite/journal':
          // le journal technique de la copie hors site (sans nom de fichier, sans nom de patient, sans contenu) : lu par le banc pour le prouver
          return {
            'lignes': [
              for (final r in await verrou.executer(() => base.select("SELECT niveau, message FROM evenements WHERE source='sauvegarde' ORDER BY id"))) {'niveau': '${r['niveau']}', 'message': '${r['message']}'}
            ]
          };
        case 'GET /admin/horssite/copies':
          return {'copies': await horsSite.copies(q['type'] ?? 'magasin')};
        case 'POST /admin/horssite/lancer':
          return await horsSite.lancer('${b['type']}', manuel: true);
        case 'POST /admin/horssite/controler':
          return await horsSite.controler();
        case 'POST /admin/horssite/restaurer':
          return await horsSite.restaurer(type: '${b['type']}', copie: '${b['copie']}', cible: '${b['cible']}');
      }
    } on ErreurSauvegarde catch (e) {
      final statut = switch (e.code) {
        'HORSSITE_DESACTIVEE' || 'COPIE_EN_COURS' || 'CIBLE_EXISTE' => 409,
        'SAUVEGARDE_TROP_GROSSE' => 413,
        'ESPACE_RELAIS_INSUFFISANT' => 507,
        'DOSSIER_INTROUVABLE' => 503,
        _ => (e.refus.plus['statut'] as int?) ?? 422,
      };
      throw Err(statut, e.code, e.refus.motif, {'geste': e.refus.geste, ...e.refus.plus});
    }
    throw Err(404, 'route_inconnue', 'Route inconnue.');
  }

  /// Sauvegarde chiffrée (AES-256-GCM, clé de clinique) : le fichier en clair n'existe que le temps de l'écriture.
  /// Conserve les `conservation` dernières ; rend le chemin du fichier chiffré. Appelée sous le verrou.
  Future<String> sauvegarderChiffre({String prefixe = 'quotidienne'}) async {
    final clair = await base.sauvegarder(prefixe, dossier: cfg.dossierSauvegardes);
    final fichier = File(clair);
    final chiffre = File('$clair.enc');
    chiffre.writeAsBytesSync(await pont.env.chiffrerOctets(fichier.readAsBytesSync(), 'sauvegarde-mere'));
    fichier.deleteSync();
    final dossier = Directory(cfg.dossierSauvegardes);
    final anciennes = dossier.listSync().whereType<File>().where((f) => f.path.contains('.$prefixe-') && f.path.endsWith('.enc')).toList()..sort((a, b) => a.path.compareTo(b.path));
    for (final f in anciennes.take(anciennes.length > cfg.conservation ? anciennes.length - cfg.conservation : 0)) {
      f.deleteSync();
    }
    await base.poserMeta('derniere_sauvegarde', maintenantMs());
    await evenement('info', 'sauvegarde', 'Sauvegarde chiffrée : ${chiffre.path}');
    // Les scans sont sauvegardés AVEC la base : sans eux, restaurer la base rendrait des fiches dont les fichiers ont disparu.
    try {
      final scans = dernierRapportScans = _sauvegarderScans();
      if (scans != null) {
        final anomalies = (scans['alteres'] as List).length + (scans['manquants'] as List).length;
        await evenement(anomalies == 0 ? 'info' : 'alerte', 'sauvegarde', 'Sauvegarde des scans : ${scans['copies']} copié(s), ${scans['inchanges']} inchangé(s), $anomalies anomalie(s) (${scans['destination']})');
      }
    } catch (e) {
      await evenement('erreur', 'sauvegarde', 'Sauvegarde des scans impossible : $e');
    }
    return chiffre.path;
  }

  /// Relit le réglage daté `relais.delaiReponseMs` (version en vigueur aujourd'hui ; hors bornes : la valeur d'attente). La surcharge de lancement l'emporte.
  Future<void> relireDelaiRelais() async {
    if (cfg.delaiReponseRelaisMs != null) return;
    final fiches = [
      for (final r in await base.select('SELECT data FROM fiches WHERE collection=?', [parCollectionParametres])) (jsonDecode(r['data'] as String) as Map).cast<String, Object?>()
    ];
    final j = DateTime.fromMillisecondsSinceEpoch(maintenantMs());
    final jour = '${j.year.toString().padLeft(4, '0')}-${j.month.toString().padLeft(2, '0')}-${j.day.toString().padLeft(2, '0')}';
    delaiRelaisMs = seuilEntierA(fiches, cleDelaiReponseRelais, jour);
  }

  /// LES LETTRES DE CRÉANCE DU RELAIS D'UN FILEUL (ADR-0010). Un fileul appairé (jeton de la mère) les demande en réseau local : la mère tire une CLÉ D'APPAREIL (256 bits, jamais
  /// transmise au relais) et un code relais à usage unique dont elle déclare l'EMPREINTE au relais ; le fileul échange ce code contre un jeton d'appareil au relais, puis chiffre ses
  /// dépôts avec sa clé. La base d'abord (sous verrou), le relais ensuite (hors verrou). Refus nommés : relais non configuré, relais injoignable, appareil qui n'est pas un poste.
  Future<Object?> liaisonRelaisFileul(HttpRequest req) async {
    if (!pont.actif) throw Err(409, 'relais_non_configure', 'La mère n’a pas de relais configuré : ce poste reste sur le réseau local.', {'geste': 'Renseigner l’adresse du relais web à l’activation de la mère'});
    final code = codeAppairage();
    final cle = base64.encode(List<int>.generate(32, (_) => _hasard.nextInt(256)));
    await verrou.executer(() async {
      final app = await auth(req);
      if (app.role != 'fileul') throw Err(403, 'poste_requis', 'Seul un poste fileul reçoit des lettres de créance du relais.', {'geste': 'Appairer ce poste comme poste fileul'});
      await base.poserMeta('cle_relais:${app.uuid}', cle);
      await base.poserMeta('cle_relais_prec:${app.uuid}', '');
      await base.poserMeta('cle_bascule_n:${app.uuid}', 0);
      await base.poserMeta('a_reappairer:${app.uuid}', 0);
    });
    try {
      await pont.declarerCode(sha256hex(code), profil: 'poste');
    } on Err catch (e) {
      throw Err(503, 'relais_refuse_code', 'Le relais a refusé le code de liaison (${e.code}).', {'geste': 'Vérifier le secret de la mère et l’adresse du relais'});
    } catch (_) {
      throw Err(503, 'relais_injoignable', 'Le relais ne répond pas : ce poste reste sur le réseau local pour l’instant.', {'geste': 'Vérifier la connexion Internet de la mère ; le poste réessaiera seul'});
    }
    return {'adresse': adresseRelais, 'code': code, 'cle': cle};
  }

  static final Random _hasard = Random.secure();

  /// LOT F (ADR-0010) : APPAIRAGE D'UN POSTE PAR LE RELAIS SEUL. Pour un code de POSTE déjà émis (`ref`), la mère tire une CLÉ D'APPAIRAGE (256 bits, rangée sous `cle_code:<ref>`,
  /// jamais transmise au relais) et déclare au relais l'EMPREINTE du code (profil « poste », même échéance). La console montre la clé UNE fois, avec le code et l'adresse du relais :
  /// le poste hors du bâtiment les saisit à l'écran « Rejoindre une clinique existante ». La mère validera l'appairage à sa relève (`Pont.helloPoste`). Refus nommés : relais non
  /// configuré, code inconnu, déjà utilisé, annulé ou échu, code qui n'est pas celui d'un poste, relais injoignable ou qui refuse. La base d'abord (sous verrou), le relais ensuite.
  Future<Object?> codeRelaisPoste(HttpRequest req, Map<String, Object?> b) async {
    adminOk(req);
    if (!pont.actif) throw Err(409, 'relais_non_configure', 'La mère n’a pas de relais configuré : ce poste ne peut s’appairer qu’en réseau local.', {'geste': 'Renseigner l’adresse du relais web à l’activation de la mère, ou appairer le poste dans le bâtiment'});
    final ref = '${b['ref'] ?? ''}';
    final cle = base64.encode(List<int>.generate(32, (_) => _hasard.nextInt(256)));
    final c = await verrou.executer(() async {
      final r = await base.select('SELECT * FROM codes WHERE ref=?', [ref]);
      if (r.isEmpty) throw Err(404, 'code_inconnu', 'Aucun code d’appairage ne porte cette référence.', {'geste': 'Générer un nouveau code de poste'});
      final c = r.first;
      if (c['role'] != 'fileul') throw Err(409, 'code_pas_poste', 'Ce code est celui d’un téléphone : il s’appaire déjà par le relais.', {'geste': 'Générer un code de poste'});
      if (((c['annule'] ?? 0) as int) != 0) throw Err(409, 'code_annule', 'Ce code a été annulé.', {'geste': 'Générer un nouveau code de poste'});
      if ((c['utilise'] as int) != 0) throw Err(409, 'code_utilise', 'Ce code a déjà servi.', {'geste': 'Générer un nouveau code de poste'});
      await base.poserMeta('cle_code:$ref', cle);
      return c;
    });
    try {
      await pont.declarerCode(sha256hex('${c['code']}'), profil: 'poste');
    } on Err catch (e) {
      await verrou.executer(() => base.exec('DELETE FROM meta WHERE k=?', ['cle_code:$ref']));
      throw Err(503, 'relais_refuse_code', 'Le relais a refusé le code (${e.code}) : ce poste ne peut pas encore s’appairer par le relais.', {'geste': 'Vérifier le secret de la mère et l’adresse du relais'});
    } catch (_) {
      await verrou.executer(() => base.exec('DELETE FROM meta WHERE k=?', ['cle_code:$ref']));
      throw Err(503, 'relais_injoignable', 'Le relais ne répond pas : la clé d’appairage n’a pas été émise.', {'geste': 'Vérifier la connexion Internet de la mère, puis recommencer'});
    }
    return {'ref': ref, 'cle': cle, 'adresse': adresseRelais};
  }

  /// L'ADRESSE DU RELAIS EN VIGUEUR : celle du lancement, sauf si « Changer de relais » en a posé une autre (ADR-0010). Le secret de la mère auprès de ce relais va avec.
  late String adresseRelais = cfg.relais;
  late String secretRelais = cfg.secretRelais;

  /// CHANGER DE RELAIS (ADR-0010 : déplacement vers un autre hébergement cPanel ou un VPS, sans désinstaller aucun poste). Le nouveau relais est d'abord ÉPROUVÉ (battement, puis
  /// activation de la mère avec le secret donné) : rien ne change s'il refuse. Puis, sous le verrou : l'adresse et le secret sont posés (ils survivent au redémarrage), la RÉPLICATION
  /// repart de zéro (le journal chiffré est republié au nouveau relais, clé de clinique inchangée), les curseurs et les clés des boîtes de l'ancien relais sont oubliés, et chaque
  /// appareil qui passait par le relais est marqué « À réappairer » (ses données locales sont gardées : un poste qui joint la mère en réseau local se relie seul au nouveau relais ;
  /// un téléphone, ou un poste hors du bâtiment, reçoit un nouveau code). Aucune donnée de la clinique n'est touchée. Le réseau, hors verrou.
  Future<Object?> changerRelais(HttpRequest req, Map<String, Object?> b) async {
    adminOk(req);
    final adresse = normaliserAdresseRelais('${b['adresse'] ?? ''}');
    final secret = '${b['secret'] ?? ''}';
    if (!adresseRelaisValide(adresse)) {
      throw Err(422, 'adresse_relais_invalide', 'L’adresse « $adresse » n’est pas celle d’un relais.', {'geste': 'Saisir l’adresse complète du nouveau relais, en https://'});
    }
    if (secret.isEmpty) throw Err(422, 'secret_requis', 'Le secret de la mère du NOUVEAU relais est obligatoire.', {'geste': 'Recopier RELAIS_SECRET_MERE du fichier .env du nouveau relais'});
    if (adresse == adresseRelais) throw Err(409, 'meme_relais', 'C’est déjà le relais de la clinique.', {'geste': 'Saisir l’adresse du nouveau relais'});
    final delai = Duration(milliseconds: delaiRelaisMs);
    final c = HttpClient()..connectionTimeout = delai;
    try {
      for (final (chemin, corps) in [
        ('/mere/battement', <String, Object?>{}),
        ('/mere/activer', <String, Object?>{'uuid': '${b['uuid'] ?? 'mere'}', 'etiquette': '${b['etiquette'] ?? 'Poste mère'}'}),
      ]) {
        final r = await c.postUrl(Uri.parse('$adresse$chemin')).timeout(delai);
        r.headers.contentType = ContentType.json;
        r.headers.set('x-mere', secret);
        r.add(utf8.encode(enJson(corps)));
        final rep = await r.close().timeout(delai);
        final t = await utf8.decoder.bind(rep).join().timeout(delai);
        if (rep.statusCode >= 400) {
          final j = t.trim().startsWith('{') ? (jsonDecode(t) as Map) : const {};
          throw Err(409, '${j['code'] ?? 'relais_refuse'}', 'Le nouveau relais refuse la mère (${j['code'] ?? rep.statusCode}) : rien n’a changé.', {'geste': 'Vérifier le secret de la mère du nouveau relais (RELAIS_SECRET_MERE), puis recommencer'});
        }
      }
    } on Err {
      rethrow;
    } catch (_) {
      throw Err(503, 'relais_injoignable', 'Le nouveau relais ne répond pas à $adresse : rien n’a changé.', {'geste': 'Vérifier l’adresse (https, certificat valide) et que le relais est installé, puis recommencer'});
    } finally {
      c.close(force: true);
    }
    final ancienne = adresseRelais;
    // MESSAGE DÉDIÉ SUR LE TÉLÉPHONE (24/11/2026) : avant de quitter l'ancien relais, la mère dépose dans la boîte de chaque téléphone actif l'annonce « à réappairer » (avec l'adresse du
    // nouveau relais, pour la saisie du nouveau code). Au mieux : l'ancien relais éteint, le téléphone le dira par « relais injoignable » ou « à réappairer » (jeton inconnu du nouveau).
    if (ancienne.isNotEmpty && pont.actif) {
      try {
        await verrou.executer(() async {
          for (final t in await base.select("SELECT uuid FROM appareils WHERE etat='actif' AND role='mobile'")) {
            await pont.publier('${t['uuid']}', {'type': 'a_reappairer', 'adresse': adresse});
          }
        });
        await pont.expedier().timeout(delai * 4);
      } catch (_) {/* ancien relais injoignable : rien n'empêche le changement */}
    }
    final marques = await verrou.executer(() async {
      await base.poserMeta('relais_adresse', adresse);
      await base.poserMeta('relais_secret', secret);
      adresseRelais = adresse;
      secretRelais = secret;
      await base.poserMeta('rep_n', 0);
      await base.poserMeta('rep_seq', 0);
      // La file de sortie est celle des boîtes de l'ANCIEN relais (rangs 1, 2, … par appareil) : les boîtes du nouveau repartent au rang 1 ; ce qui n'était pas relevé est republié
      // (abonnement neuf du poste, bienvenue du téléphone réappairé). Une file de transport, pas une donnée de la clinique.
      await base.exec('DELETE FROM sortie');
      var n = 0;
      for (final a in await base.select("SELECT uuid, role FROM appareils WHERE etat='actif'")) {
        final uuid = '${a['uuid']}';
        final parRelais = a['role'] == 'mobile' || (await base.meta('cle_relais:$uuid') ?? '').isNotEmpty;
        for (final k in const ['recu_n', 'bloque', 'sortie_n', 'sortie_seq', 'droits_ok', 'parametres_ok', 'fr_seq', 'fr_abo', 'fr_ack', 'fr_poste', 'fr_resync', 'cle_relais', 'cle_relais_prec', 'cle_bascule_n', 'accuse_vers_mere', 'accuse_vers_mobile']) {
          await base.exec('DELETE FROM meta WHERE k=?', ['$k:$uuid']);
        }
        if (parRelais) {
          await base.poserMeta('a_reappairer:$uuid', 1);
          n++;
        }
      }
      await base.exec("DELETE FROM meta WHERE k LIKE 'cle_code:%'");
      await evenement('info', 'relais', 'Relais changé : $ancienne → $adresse ; $n appareil(s) à réappairer');
      // Le journal d'appairage (et donc la cloche des rôles qui gèrent l'appairage) le dit aussi : chaque appareil passé par le relais est à réappairer.
      await journalAppairage(appEvtAppareilModifie, etiquette: 'Relais de la clinique', par: b['par'], motif: 'relais changé : $n appareil(s) à réappairer');
      return n;
    });
    return {'ok': true, 'adresse': adresse, 'a_reappairer': marques};
  }

  /// Le code d'un mobile : la base d'abord (sous verrou), puis le relais (réseau, hors verrou — une panne d'Internet
  /// ne doit jamais bloquer les postes de la clinique).
  Future<Object?> codeMobile(HttpRequest req, Map<String, Object?> b) async {
    adminOk(req);
    // Un téléphone ne parle qu'au relais : sans relais configuré, aucun code n'est créé (pas de ligne « Code annulé » fantôme au tableau) et le refus est nommé (24/11/2026).
    if (!pont.actif) {
      throw Err(409, 'relais_non_configure', 'La mère n’a pas de relais configuré : un téléphone ne peut pas s’appairer, aucun code n’a été créé.',
          {'geste': 'Renseigner l’adresse et le secret du relais (écran Relais, « Changer de relais »), puis générer le code'});
    }
    final code = codeAppairage();
    final aff = affectationMobile(b);
    final att = attributionDe(b);
    final ref = uuid7();
    await verrou.executer(() async {
      await refuserSiUtilisateurDejaAppaire(att.utilisateur);
      await base.exec('INSERT INTO codes(code,etiquette,role,profil,fonction,service,ref,utilisateur,utilisateur_libelle,cree_le,par) VALUES(?,?,?,?,?,?,?,?,?,?,?)',
          [code, b['etiquette'] ?? '', 'mobile', aff.profil, aff.fonction, aff.service, ref, att.utilisateur, att.libelle, maintenantMs(), b['par']]);
    });
    // Le relais ne reçoit que l'empreinte ET, comme étiquette d'affichage (jamais une autorité), le profil et la fonction du code.
    try {
      await pont.declarerCode(sha256hex(code), profil: aff.profil, fonction: aff.fonction);
    } catch (e) {
      // Un code que le relais ne connaît pas ne peut appairer personne : il est RETIRÉ et le refus est nommé (avant, l'erreur remontait brute et le code restait émis, jamais appairable).
      // RG-14 : le code jamais émis est ANNULÉ (il reste au registre), jamais effacé ; aucun téléphone ne peut l'utiliser.
      // Le motif de la ligne annulée NOMME le refus (code et geste) : la ligne du tableau s'explique seule, même après la fermeture du message d'émission.
      final refuse = e is Err && e.statut != 0;
      final motifLigne = refuse
          ? 'relais_refuse_code (${e.code}) : code jamais émis. Vérifier le secret de la mère et l’adresse du relais, puis générer un nouveau code'
          : 'relais_injoignable : code jamais émis. Vérifier l’adresse du relais et la connexion, puis générer un nouveau code';
      await verrou.executer(() => base.exec('UPDATE codes SET annule=1, motif=?, expire_note=1 WHERE code=?', [motifLigne, code]));
      if (refuse) {
        throw Err(503, 'relais_refuse_code', 'Le relais a refusé le code d’appairage (${e.code}${e.corps['motif'] == null || '${e.corps['motif']}'.isEmpty ? '' : ' : ${e.corps['motif']}'}).', {'geste': 'Vérifier le secret de la mère et l’adresse du relais (écran Relais), puis générer un nouveau code'});
      }
      throw Err(503, 'relais_injoignable', 'Le relais ne répond pas : le code n’a pas été émis, aucun téléphone ne pourrait l’utiliser.', {'geste': 'Vérifier l’adresse du relais et la connexion Internet de ce poste, puis générer un nouveau code'});
    }
    await verrou.executer(() => journalAppairage(appEvtCodeEmis, ref: ref, etiquette: b['etiquette'], role: 'mobile', utilisateur: att.utilisateur, utilisateurLibelle: att.libelle, profil: aff.profil, par: b['par']));
    return {'code': code, 'ref': ref, 'cle': pont.cleBase64, 'profil': aff.profil, 'fonction': aff.fonction, 'service': aff.service};
  }

  Future<void> demarrer() async {
    _serveur = await HttpServer.bind(cfg.ecouteReseau ? InternetAddress.anyIPv4 : InternetAddress.loopbackIPv4, cfg.port);
    pont.demarrer();
    // V-SEC-1012-PURGE (10/12/2026) : les anciennes lignes du journal qui portent un secret en clair sont rechiffrées, une fois, de façon rejouable ; puis les rangs non utilisés des
    // plages de secours des années révolues sont inscrits au registre.
    try {
      await verrou.executer(purgerSecretsEnClair);
    } catch (e) {
      evenementAsync('erreur', 'securite', 'Rechiffrement des secrets du journal impossible : $e');
    }
    try {
      await cloreRangsNonUtilises();
    } catch (e) {
      evenementAsync('erreur', 'registres', 'Inscription des rangs non utilisés impossible : $e');
    }
    horsSite.demarrer();
    // Sauvegarde quotidienne : toutes les 5 minutes on regarde si l'heure est venue et si la dernière date de plus de `mere.delaiSauvegardeQuotidienneHeures` (réglage daté, 20 h d'attente).
    _sauvegardeur = Timer.periodic(const Duration(minutes: 5), (_) async {
      try {
        final delaiMs = await seuilMere(base, mereCleDelaiSauvegardeQuotidienne, DateTime.fromMillisecondsSinceEpoch(maintenantMs())) * 3600 * 1000;
        final due = DateTime.now().hour >= cfg.heureSauvegarde && maintenantMs() - await base.metaInt('derniere_sauvegarde') > delaiMs;
        if (due) await verrou.executer(() => sauvegarderChiffre());
      } catch (e) {
        evenementAsync('erreur', 'sauvegarde', 'Sauvegarde quotidienne impossible : $e');
      }
    });
    // Copie locale des scans : on regarde chaque minute si la période réglée est écoulée (la copie est incrémentale : elle ne coûte presque rien tant que rien ne change).
    _sauvegardeurScans = Timer.periodic(const Duration(minutes: 1), (_) => unawaited(copierScansSiDu()));
    _relectureDelaiRelais = Timer.periodic(const Duration(minutes: 1), (_) => unawaited(verrou.executer(relireDelaiRelais).catchError((Object _) {})));
    // ROBUSTESSE (10/12/2026) : la lecture du corps est DANS le `try` (un client qui coupe pendant l'envoi reçoit un refus nommé, la mère continue) ; et la zone du serveur
    // garde toute erreur imprévue d'une requête (`onError`) au lieu de laisser tomber le processus.
    _serveur!.listen((req) async {
      var q = req.uri.queryParameters;
      int statut = 200;
      Object? out;
      // LE CANAL LOCAL CHIFFRÉ (10/12/2026) : une requête de poste arrive DANS une enveloppe (`POST /sync/local`) ; elle est ouverte ici, traitée comme avant, et sa réponse repart
      // dans une enveloppe de même identifiant. Une route de poste reçue EN CLAIR est refusée en nommant (`enveloppe_requise`).
      ({Enveloppes env, String id, String appareil})? canal;
      try {
        var b = await corpsJson(req);
        var chemin = req.uri.path;
        var methode = req.method;
        if (req.method == 'POST' && chemin == cheminCanalLocal) {
          final o = await ouvrirCanalLocal(b);
          canal = (env: o.env, id: o.id, appareil: o.appareil);
          final uri = Uri.parse('${o.charge['c'] ?? ''}');
          if (!cheminExigeEnveloppe(uri.path)) throw Err(403, 'route_hors_canal', 'Cette route ne passe pas par le canal des postes.', {'geste': 'Aucun'});
          _entetesCanal[req] = {'authorization': o.charge['j'] == null ? null : 'Bearer ${o.charge['j']}', 'x-sigh-schema': o.charge['s'] == null ? null : '${o.charge['s']}'};
          chemin = uri.path;
          methode = '${o.charge['m'] ?? 'GET'}';
          q = uri.queryParameters;
          b = o.charge['b'] is Map ? (o.charge['b'] as Map).cast<String, Object?>() : <String, Object?>{};
          if (o.modeCode && chemin != '/appairage') throw Err(403, 'route_hors_canal', 'Le code d’appairage n’ouvre que l’appairage.', {'geste': 'Aucun'});
        } else if (cheminExigeEnveloppe(chemin)) {
          throw Err(426, codeEnveloppeRequise, 'Ce poste parle à la mère EN CLAIR sur le réseau local : depuis le 10/12/2026 la mère n’accepte plus que le canal chiffré.',
              {'geste': 'Mettre à jour ce poste (la même version que la mère)'});
        }
        final cle = '$methode $chemin';
        out = cle == 'POST /admin/code-mobile'
            ? await codeMobile(req, b)
            : cle == 'POST /admin/relais/changer'
                ? await changerRelais(req, b) // réseau (nouveau relais) : jamais sous le verrou de la base
            : cle == 'POST /sync/relais'
                ? await liaisonRelaisFileul(req) // réseau (relais) : jamais sous le verrou de la base

            : cle == 'POST /admin/code-relais'
                ? await codeRelaisPoste(req, b) // réseau (relais) : jamais sous le verrou de la base
            : cle == 'POST /admin/contact-editeur' || cle == 'POST /sync/contact-editeur'
                ? await _contactEditeur(cle, req, b) // réseau (relais) : jamais sous le verrou de la base

            : chemin == '/acces' || chemin.startsWith('/acces/') || chemin.startsWith('/admin/acces/')
                ? await acces.route(cle, req, b, q) // chiffrement hors verrou ; la base sous le verrou, dans la route
            : chemin.startsWith('/admin/synchro/')
                ? await routeSynchroBarre(cle, req) // réseau (relais) : jamais sous le verrou de la base
            : chemin.startsWith('/admin/horssite/')
                ? await routeHorsSite(cle, req, b, q) // réseau et disque : jamais sous le verrou de la base
                : chemin.startsWith('/admin/satisfaction/')
                    ? await pont.satisfaction.route(cle, req, b) // réseau (relais) : jamais sous le verrou de la base
                    : await verrou.executer(() => route(cle, req, b, q));
      } on Err catch (e) {
        statut = e.statut;
        out = e.corps;
      } catch (e, s) {
        statut = 500;
        out = {'code': 'erreur_interne', 'motif': '$e', 'pile': '$s'.split('\n').take(3).join(' | ')};
        evenementAsync('erreur', 'requete', '${req.method} ${req.uri.path} : $e');
      }
      // La réponse d'une requête du canal repart CHIFFRÉE (même identifiant, sens « vers le poste ») : son statut voyage dans l'enveloppe.
      if (canal != null) {
        try {
          out = await canal.env.chiffrer({'statut': statut, 'corps': out}, id: canal.id, appareil: canal.appareil, dir: dirLocalVersPoste, n: 0);
          statut = 200;
        } catch (e) {
          statut = 500;
          out = {'code': 'erreur_interne', 'motif': 'Réponse du canal impossible à chiffrer.'};
        }
      }
      try {
        await repondre(req, statut, out);
      } catch (_) {/* le client est parti */}
    }, onError: (Object e) => evenementAsync('erreur', 'requete', 'Erreur du serveur HTTP (requête abandonnée) : $e'));
    annoncerPret(_serveur!.port);
  }

  /// Relit la DERNIÈRE sauvegarde chiffrée de la mère : la déchiffre, ouvre la base copiée et en contrôle l'intégrité. `ok: false` avec le motif si elle manque ou ne se relit pas.
  Future<Map<String, Object?>> verifierDerniereSauvegarde() async {
    final dossier = Directory(cfg.dossierSauvegardes);
    if (!dossier.existsSync()) return {'ok': false, 'code': 'SAUVEGARDE_ABSENTE', 'motif': 'aucune sauvegarde chiffrée n’existe'};
    final enc = dossier.listSync().whereType<File>().where((f) => f.path.endsWith('.enc')).toList()..sort((a, b) => a.statSync().modified.compareTo(b.statSync().modified));
    if (enc.isEmpty) return {'ok': false, 'code': 'SAUVEGARDE_ABSENTE', 'motif': 'aucune sauvegarde chiffrée n’existe'};
    final f = enc.last;
    final tmp = File('${Directory.systemTemp.path}/verif-sauvegarde-${DateTime.now().microsecondsSinceEpoch}.db');
    try {
      final clair = await pont.env.dechiffrerOctets(f.readAsBytesSync(), 'sauvegarde-mere');
      tmp.writeAsBytesSync(clair);
      final d = DepotSqlite(tmp.path);
      try {
        final integrite = (await d.select('PRAGMA integrity_check')).first.values.first;
        final ops = (await d.select('SELECT COUNT(*) AS n FROM operations')).first['n'];
        final ok = integrite == 'ok';
        return {'ok': ok, if (!ok) 'code': 'SAUVEGARDE_ALTEREE', if (!ok) 'motif': 'le contrôle d’intégrité de la copie a échoué : $integrite', 'fichier': f.path.split(RegExp(r'[\\/]')).last, 'date': f.statSync().modified.toUtc().toIso8601String(), 'operations': ops};
      } finally {
        await d.fermer();
      }
    } catch (e) {
      return {'ok': false, 'code': 'SAUVEGARDE_ILLISIBLE', 'motif': 'la dernière sauvegarde ne se relit pas avec la clé en service', 'fichier': f.path.split(RegExp(r'[\\/]')).last};
    } finally {
      if (tmp.existsSync()) tmp.deleteSync();
    }
  }

  Future<void> arreter() async {
    horsSite.arreter();
    _sauvegardeur?.cancel();
    _sauvegardeurScans?.cancel();
    _relectureDelaiRelais?.cancel();
    await _serveur?.close(force: true);
    await base.fermer();
  }
}
