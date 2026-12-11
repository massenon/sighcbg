import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart' show rootBundle;
import 'package:sigh_domaine/sigh_domaine.dart';

import '../donnees/magasin.dart';
import '../donnees/remunerations_poste.dart' as rem show ecranRemunerationsAValider, ecranGrilleSalariale;
import '../modules/cfg/cfb_livraison.dart' show LivraisonJeu;
import 'referentiel_barre.dart';

/// Ce que la coque sait de la maquette : le manifeste de navigation, la matrice des droits et l'état de parité de chaque
/// écran. Tout est ENGENDRÉ (`prototype_html/build/gen-poste-assets.js`) ; rien n'est écrit à la main, sauf `modulesActifs.reference.json` : la copie
/// figée des deux fiches d'activité (MOD01, MOD02) avec lesquelles `rbac.json` a été engendré, que la maquette ne livre pas dans ce dépôt.
class DonneesNavigation {
  DonneesNavigation(
      {required this.manifeste,
      required this.matrice,
      required Map<String, Map<String, Object?>> parite,
      this.referenceRbac,
      this.referenceModules,
      this.matriceEngendree,
      this.perimetreLivre = const {},
      this.barre = const ReferentielBarre(),
      Map<String, Map<String, bool>> modulesVoir = const {},
      Map<String, ({String titre, String description})> descriptions = const {}})
      : _parite = parite,
        _modulesVoir = modulesVoir,
        _descriptions = descriptions;

  /// Droit de VOIR un module, par rôle, tel que la matrice engendrée le porte (`matriceModules` de `rbac.json`). Sert à décider si la page d'accueil d'un module
  /// (hub) est ouverte au rôle. Une décision prise sur le MODULE entier dans la fiche de rôle (`droits.<module>.voir`, « Rôles & permissions » ou graine de
  /// l'installation), quand elle diffère de la fiche de référence, la remplace ([aChaud], [modulesDecides], 10/12/2026) ; une surcharge d'un écran seul ne l'ouvre pas.
  final Map<String, Map<String, bool>> _modulesVoir;

  /// Le module est-il ouvert au rôle ? Inconnu (matrice sans modules) : réputé ouvert, ce sont alors les écrans qui décident.
  ///
  /// Un rôle que `rbac.json` a extrait ARCHIVÉ (pharmacien, RH) n'a que des refus dans `matriceModules` ; rouvert depuis (jeu livré du 06/11/2026), il est jugé sur ce que la matrice EN FORCE lui ouvre : le module est visible dès qu'un de ses écrans l'est. Tout autre rôle suit `matriceModules`.
  bool moduleVisible(String role, String code) {
    if (_modulesVoir.isEmpty) return true;
    if (_modulesVoir[role]?[code] ?? false) return true;
    if (matrice.estArchive(role)) return false;
    // Seul un rôle extrait ARCHIVÉ (drapeau `archive` de `rbac.json`) est jugé sur ses écrans : pour les autres, le module décide (matrice engendrée).
    final extraitArchive = matrice.rolesBruts.any((r) => '${r['id']}' == role && r['archive'] == true);
    if (!extraitArchive) return false;
    return manifeste.tousLesEcrans.any((e) => !e.hub && e.module == code && matrice.peutVoir(role, e.id));
  }

  /// L'écran « Opérateurs GSM (Mobile Money) » (Direction, 21/11/2026) : absent de la maquette, ajouté au ruban par [adapterManifeste].
  static const String ecranOperateursGsm = 'cfg-operateurs-gsm';

  /// « Sonorisation » (Direction, 02/12/2026) : les annonces vocales du poste (PRD `docs/prd/PRD-sonorisation.md`). Rangé après « Système » (modèle `cfg-systeme` : droits de l'administrateur système et de la Direction).
  static const String ecranSonorisation = 'cfg-sonorisation';

  /// « Boîtier de ce poste » (Direction, 26/11/2026) : le boîtier MECeF est branché au poste de caisse, pas à la mère ; cet écran (mode, boîtier, imprimante, « Tester le boîtier ») est rangé dans la rangée MECeF, juste après le journal, avec ses droits de lecture.
  static const String ecranBoitierPoste = 'mecef-boitier';

  /// Les écrans que le LOGICIEL ajoute au manifeste de la maquette (le manifeste engendré n'est jamais modifié à la main) : `écran ajouté → écran modèle`. L'écran ajouté est rangé DANS LA
  /// RANGÉE de son modèle (domaine « Système », rangée « Configuration clinique » pour les opérateurs : ruban et méga-menu), juste après lui, et reçoit les DROITS DE LECTURE de son modèle
  /// (aucune entrée dans `rbac.json` : ses droits sont dérivés, comme ceux des spécialités, et suivent les décisions à chaud). Écrire dessus relève du geste réservé `versement_regler`.
  static const Map<String, String> ecransAjoutes = {
    ecranBoitierPoste: 'mecef-journal',
    // Opérateurs GSM : droits de « Natures de facture », mais rangé dans « Configuration Clinique » ([ecransAjoutesDroitsComposes]) depuis que « Natures de facture » est passé à l'Accueil (08/12/2026).
    ecranSonorisation: 'cfg-systeme',
    ecranEtatCaisseModalite: 'm8-recettes',
    ecranFacturesTiers: 'm8-factures',
    ecranRapprochementMobileMoney: 'm8-recettes',
    // « Prises en charge du personnel » : droits de « Recettes par période », rangé au méga-menu « Facturation » ([ecransAjoutesDroitsComposes], A ter, 08/12/2026, nuit).
    ecranSessionsCaisse: 'm8-caisse',
    ecranRemboursementsCaisse: 'm8-caisse',
    ecranCreditsPatients: 'm8-caisse',
    ecranParametresCaisse: 'm8-caisse',
    ecranElementsMedicaux: 'm1-antecedents',
    ecranBlocProgrammation: 'm3-cpa',
    ecranBlocDossier: 'm3-cpa',
    ecranDashResponsableBloc: ecranModeleDashResponsableBloc,
    ecranPosteSoins: 'm3-soins',
    'm8-facture-fiche': 'm8-factures',
    'm7-facture-fournisseur-fiche': 'm7-factures-fournisseurs',
    'm7-fournisseur-fiche': 'm7-fournisseurs',
    'm9-compagnie-fiche': 'm9-compagnies',
    // Assurances (Direction, 08/12/2026) : deux écrans de la rangée « Assurances & Créances », aux droits de « Créances » (mêmes détenteurs ; écrire un rejet ou une issue reste
    // sous le geste réservé du lettrage).
    ecranEncaissementsAssureurs: 'm9-creances',
    ecranRejetsAssureurs: 'm9-creances',
    'm6-produit-fiche': 'm6-produits',
    'cfg-acte-fiche': 'cfg-tarifs',
    'm1-piece-fiche': 'm1-pieces',
    'm5-resultat-fiche': 'm5-resultats',
    'm14-soignant-fiche': 'm14-soignants',
    'cfg-analyse-fiche': 'cfg-tarifs',
    'm12-compte-fiche': 'm12-plan-comptable',
    ecranSynchronisationMere: 'mere-supervision',
    ecranSynchronisationFileul: 'cfg-poste',
    ecranDemandesAcces: 'mere-appareils',
    ecranAffectations: ecranModeleAffectations,

    ecranStatsRh: ecranModeleStatsRh,
    // Rapport d'activité par secteur (11/12/2026) : droits de l'écran « Direction », rangé après les statistiques des dotations.
    ecranActiviteSecteurs: ecranModeleActiviteSecteurs,

    ecranRemunerationsAValider: ecranModeleAffectations,
    ecranGrilleSalariale: ecranModeleAffectations,
    ecranAssuranceTableau: ecranModeleAssurancePersonnel,
    ecranAssuranceRepertoire: ecranModeleAssurancePersonnel,
    ecranAssuranceFiche: ecranModeleAssurancePersonnel,
    ecranAssuranceBons: ecranModeleAssurancePersonnel,
    ecranAssuranceVerifierBon: ecranModeleAssurancePersonnel,
    ecranImportGrilleSalariale: 'imp-personnel',
    // Importation des types de pièces : droits de « Types de pièces certifiantes », rangée dans « Configuration Clinique » ([ecransAjoutesDroitsComposes], 08/12/2026).
    // Administration v3 (Direction, 07/12/2026) : l'import du répertoire des ambulances, aux droits du jeu des courriers (même module, même public).
    'imp-ambulances': 'imp-courriers',
    // Configuration v2 (07/12/2026) : les imports des nomenclatures normées, aux droits de leur écran métier (qui tient le référentiel l'importe) ; rangés juste après lui.
    // Passe d'intégration (07/12/2026) : comme toute importation, aux droits d'un jeu de la rangée IMP (celui des actes, nomenclature médicale voisine) — l'administrateur et la
    // Direction importent tout, et qui importe voit la rangée « Importation » (décision du 15/11/2026, `import_importer_test`).
    ecranImportPathologies: 'imp-actes',
    ecranImportTranchesAge: 'imp-actes',
    // L'import des catégories BI-RADS tire ses droits de l'import du catalogue d'imagerie (passe d'intégration, 07/12/2026) : mêmes détenteurs que tout jeu d'import de la rangée IMP.
    ecranImportBirads: 'imp-catalogue-imagerie',
    // Spécification Maternité (Direction, 08/12/2026) : cinq écrans ajoutés au module M4, aux droits d'un écran voisin du même module (mêmes détenteurs dans la matrice engendrée).
    ecranMatEchographie: 'm4-cpn',
    ecranMatHospitalisation: 'm4-maternite',
    ecranMatSuitesCouches: 'm4-accouchements',
    // Registre des avortements et SAA : droits des accouchements, rangés au méga-menu « Registres & comptes rendus » ([ecransAjoutesDroitsComposes], A ter, 08/12/2026, nuit).
    // LOT 1 DES ÉCRANS (Direction, 08/12/2026 : `docs/suivi/LOTS-ECRANS-2026-12-08.md`) : droits dérivés de l'écran voisin, place fixée par [planRubans] ([ecransLot1]).
    ecranVenuesJour: 'm2-file-attente',
    ecranTriArrivee: 'm2-file-attente',
    ecranTransmissions: 'm3-surveillance',
    ecranEvaluationsInfirmieres: 'm3-surveillance',
    ecranBilanHydrique: 'm3-surveillance',
    ecranTransfertsServices: 'm3-admissions',
    ecranSalleNaissance: 'm4-partogramme',
    ecranVaccinationNouveauNe: 'm4-accouchements',
    ecranCautions: 'm8-caisse',
    ecranFileEncaissement: 'm8-caisse',
    ecranRecettesCaissiers: 'm8-recettes',
    // SUITE DU LOT 1 (Direction, 08/12/2026 : RD-L1-03 à 06, 11 à 13) : droits de l'écran voisin, place fixée par [planRubans] ([ecransLot1Suite]).
    ecranUrgences: 'm2-salle-soins',
    ecranMaladiesDeclaration: 'm2-pathologies',
    ecranVaccinations: 'm2-salle-soins',
    ecranMaladiesChroniques: 'm2-dossiers-consultation',
    ecranControleQualite: 'm5-resultats',
    ecranSousTraitance: 'm5-resultats',
    ecranComptesRendusImagerie: 'm2-imagerie',
    // LOT 2 DES ÉCRANS (Direction, 08/12/2026 : RD-L2-01 à 12) : droits de l'écran voisin, place fixée par [planRubans] ([ecransLot3]). Les demandes des services, les
    // kits d'urgence et les événements indésirables ont des droits composés ([ecransAjoutesDroitsComposes]) : les services de soins y écrivent aussi.
    ecranRetoursFournisseurs: 'm7-ecarts',
    ecranRappelsLots: 'm6-lots',
    ecranRapprochementMecefCompta: 'm12-ecritures',
    ecranComptesTiers: 'm12-grand-livre',
    ecranClotureMensuelle: 'm12-cloture',
    ecranExportComptable: 'm12-ecritures',
    ecranAccordsPrealables: 'm9-prises-en-charge',
    ecranExtraitCompteAssureur: 'm9-historique',
    ecranStatsAssurances: 'm9-dashboard',
    ecranDechetsBiomedicaux: 'm10-securite-entretien',
  };

  /// LOT 2 DES ÉCRANS (Direction, 08/12/2026 ; fiche `docs/suivi/LOTS-ECRANS-2026-12-08.md`, RD-L2-01 à 12) : douze écrans, rangés où [planRubans] les place.
  static const String ecranRetoursFournisseurs = 'm7-retours-fournisseurs';
  static const String ecranDemandesServices = 'm6-demandes-services';
  static const String ecranKitsUrgence = 'm6-kits-urgence';
  static const String ecranRappelsLots = 'm6-rappels-lots';
  static const String ecranRapprochementMecefCompta = 'mecef-rapprochement-compta';
  static const String ecranComptesTiers = 'm12-comptes-tiers';
  static const String ecranClotureMensuelle = 'm12-cloture-mensuelle';
  static const String ecranExportComptable = 'm12-export-comptable';
  static const String ecranAccordsPrealables = 'm9-accords-prealables';
  static const String ecranExtraitCompteAssureur = 'm9-extrait-compte';
  static const String ecranStatsAssurances = 'pil-stats-assurances';
  static const String ecranEvenementsIndesirables = 'm13-evenements-indesirables';
  static const Set<String> ecransLot3 = {
    ecranRetoursFournisseurs, ecranDemandesServices, ecranKitsUrgence, ecranRappelsLots, ecranRapprochementMecefCompta, ecranComptesTiers, ecranClotureMensuelle,
    ecranExportComptable, ecranAccordsPrealables, ecranExtraitCompteAssureur, ecranStatsAssurances, ecranEvenementsIndesirables
  };

  /// BON DE DÉCAISSEMENT et REGISTRE DES DÉCHETS BIOMÉDICAUX (demande du 11/12/2026) : deux écrans nouveaux, rangés où [planRubans] les place. Le bon (caisse) prend les droits des
  /// « Opérations de caisse », sinon des « Dépenses » ([ecransAjoutesDroitsComposes]) ; le registre DASRI prend ceux de « Sécurité & entretien » et ouvre la rangée
  /// « Hygiène, sécurité & environnement » de la Logistique. Le visa, l'approbation, le décaissement et le constat de traitement restent sous leurs gestes réservés.
  static const String ecranBonsDecaissement = 'm8-bons-decaissement';
  static const String ecranDechetsBiomedicaux = 'm10-dechets-biomedicaux';
  static const Set<String> ecransLot4 = {ecranBonsDecaissement, ecranDechetsBiomedicaux};
  static const String libelleRangeeHygiene = 'Hygiène, sécurité & environnement';

  /// LOT 1 DES ÉCRANS (Direction, 08/12/2026, nuit) : onze écrans nouveaux, rangés où [planRubans] les place (le méga-menu « Accueil du jour » n'existe que par eux).
  static const String ecranVenuesJour = 'm2-venues-jour';
  static const String ecranTriArrivee = 'm2-tri-arrivee';
  static const String ecranTransmissions = 'm3-transmissions';
  static const String ecranEvaluationsInfirmieres = 'm3-evaluations-infirmieres';
  static const String ecranBilanHydrique = 'm3-bilan-hydrique';
  static const String ecranTransfertsServices = 'm3-transferts-services';
  static const String ecranSalleNaissance = 'm4-salle-naissance';
  static const String ecranVaccinationNouveauNe = 'm4-vaccination-nouveau-ne';
  static const String ecranCautions = 'm8-cautions';
  static const String ecranFileEncaissement = 'm8-file-encaissement';
  static const String ecranRecettesCaissiers = 'm8-recettes-caissiers';
  static const Set<String> ecransLot1 = {
    ecranVenuesJour, ecranTriArrivee, ecranTransmissions, ecranEvaluationsInfirmieres, ecranBilanHydrique, ecranTransfertsServices, ecranSalleNaissance,
    ecranVaccinationNouveauNe, ecranCautions, ecranFileEncaissement, ecranRecettesCaissiers
  };
  static const String libelleRangeeAccueilDuJour = 'Accueil du jour';

  /// SUITE DU LOT 1 DES ÉCRANS (Direction, 08/12/2026 ; RD-L1-03 à 06 et 11 à 13) : sept écrans, rangés où [planRubans] les place (le méga-menu « Urgences & santé
  /// publique » n'existe que par quatre d'entre eux).
  static const String ecranUrgences = 'm2-urgences';
  static const String ecranMaladiesDeclaration = 'm2-maladies-declaration';
  static const String ecranVaccinations = 'm2-vaccinations';
  static const String ecranMaladiesChroniques = 'm2-maladies-chroniques';
  static const String ecranControleQualite = 'm5-controle-qualite';
  static const String ecranSousTraitance = 'm5-sous-traitance';
  static const String ecranComptesRendusImagerie = 'm2-comptes-rendus-imagerie';
  static const Set<String> ecransLot1Suite = {
    ecranUrgences, ecranMaladiesDeclaration, ecranVaccinations, ecranMaladiesChroniques, ecranControleQualite, ecranSousTraitance, ecranComptesRendusImagerie
  };
  static const String libelleRangeeUrgencesSantePublique = 'Urgences & santé publique';

  /// Les écrans de la spécification Maternité du 08/12/2026 (ruban « Maternité »).
  static const String ecranMatEchographie = 'm4-demande-imagerie';
  static const String ecranMatHospitalisation = 'm4-hospitalisation';
  static const String ecranMatSuitesCouches = 'm4-suites-couches';
  static const String ecranMatAvortements = 'm4-avortements';
  static const String ecranMatSaa = 'm4-saa';

  /// « CRÉER SON DOSSIER » depuis la maternité (Direction, 09/12/2026 : la sage-femme crée un dossier patient depuis la maternité) : le droit SURCOUCHÉ est celui d'ÉCRIRE sur
  /// le dossier obstétrical, lu à la matrice EN FORCE (décisions à chaud et fiches de rôle comprises). Qui écrit le cahier de la parturiente ouvre le dossier patient qui lui
  /// manque ; une fiche de rôle qui retire l'écriture du dossier obstétrical retire aussi la commande. « Ouvrir un dossier patient » (accueil) garde ses droits.
  static const String droitCreationPatientMaternite = 'm4-dossier-obstetrical';

  /// « Documents comptables numérisés » (Direction, 01/12/2026) : le registre des pièces scannées (factures, chèques, reçus, relevés, bons de livraison, bordereaux d'assurance) que le comptable,
  /// le gestionnaire de stock et le Responsable Assurance enregistrent, avec leur fichier. Rangé dans la rangée « Comptabilité SYSCOHADA » (module M12, propriétaire de la collection
  /// `documentsComptables`), juste après « Dépenses de trésorerie ». Ses droits ne sont ceux d'AUCUN écran unique : chaque rôle reçoit ceux du PREMIER de ses modèles qu'il voit
  /// ([ecransAjoutesDroitsComposes]) : la saisie des écritures (comptabilité), les factures fournisseurs (achats et stock), le tableau du Responsable Assurance. Un rôle qui n'en voit
  /// aucun (les rôles cliniques) n'a pas l'écran. Aucun nom de rôle n'est écrit : la matrice en force décide, fiches de rôle comprises.
  static const String ecranDocumentsComptables = 'm12-documents-numerises';

  /// « Paramètres de ce poste » (Direction, 01/12/2026) : ce qu'un poste FILEUL règle lui-même (son compte, la désignation de poste de secours, l'export de sa base et la mise à jour),
  /// et ce qu'il lit de sa liaison avec la mère, sans toucher à la configuration de la clinique. Rangé dans « Configuration Clinique », juste après « Ce poste » ; ouvert à tout profil
  /// (droits de la page « Paramètres système », ouverte à tous) ; chaque commande réservée suit SON geste. ABSENT de la navigation d'un poste mère (la coque le retire), qui a les écrans complets.
  static const String ecranParametresFileul = 'cfg-parametres-poste';

  /// Les écrans ajoutés dont les droits viennent de PLUSIEURS modèles (`écran → rangement, modèles de droits par priorité`) : rangés comme [ecransAjoutes] (dans la rangée de l'écran
  /// de rangement, juste après lui ou après [_fichesAjoutees]`.apres`), mais chaque rôle reçoit les droits du premier modèle qu'il voit ([MatriceDroits.avecDroitDeriveDeModeles]).
  static const Map<String, ({String rangement, List<String> droits})> ecransAjoutesDroitsComposes = {
    ecranDocumentsComptables: (rangement: 'm12-depenses', droits: ['m12-ecritures', 'm7-factures-fournisseurs', 'dash-responsable-assurance']),
    ecranBonsDecaissement: (rangement: 'm8-operations', droits: ['m8-operations', 'm12-depenses']),
    ecranParametresFileul: (rangement: 'cfg-poste', droits: ['parametres-hub']),
    // Tarification à l'Accueil (Direction, 08/12/2026) : « Natures de facture » et « Types de pièces certifiantes » quittent « Configuration Clinique » ; les opérateurs GSM et l'importation
    // des types de pièces y RESTENT (même place qu'avant), avec les droits inchangés de leur écran modèle (un seul modèle : mêmes droits que par [ecransAjoutes]).
    // 08/12/2026 (nuit, réorganisation arbitrée) : les opérateurs GSM vont à « Identité & organisation », l'import des types de pièces à « Règles & paramètres » ([planRubans]).
    ecranOperateursGsm: (rangement: 'cfg-centres-couts', droits: ['cfg-natures-facture']),
    // « Papier à en-tête officiel » est fondu dans « Identité & papier à en-tête » (08/12/2026 au soir) : l'import se range après l'écran qui reste (même place).
    ecranImportTypesPiece: (rangement: 'cfg-fiches-aide', droits: [ecranModeleImportTypesPiece]),
    // Dotations & action sociale (Direction, 08/12/2026) : rangés par l'étape 11 quater de [adapterManifesteJson] (le rangement nommé ici ne sert pas). « Fonds & donateurs » : droits de
    // la comptabilité, sinon des lots du stock (le pharmacien intègre un don en stock) ; « Dons & gratuités » : droits des recettes de caisse, sinon des lots (remise d'un médicament
    // donné). Chaque écriture reste sous son geste réservé (`dotation_gerer`, `dotation_accorder`, `dotation_stock`).
    ecranDotationsFonds: (rangement: 'm8-recettes', droits: ['m12-ecritures', 'm6-lots']),
    ecranDonsGratuites: (rangement: 'm8-recettes', droits: ['m8-recettes', 'm6-lots']),
    // « Statistiques des dotations & action sociale » (Direction, 08/12/2026 au soir) : rangé par l'étape 11 quinquies de [adapterManifesteJson] au méga-menu « Pilotage &
    // analyse » ; LECTURE de qui ouvre « Fonds & donateurs » OU « Dons & gratuités » (dérivés après eux). L'écran n'a aucune commande d'écriture.
    ecranStatsDotations: (rangement: 'm8-recettes', droits: [ecranDotationsFonds, ecranDonsGratuites]),
    // A ter (Direction, 08/12/2026, nuit) : la rangée suit le méga-menu demandé, les droits restent ceux du modèle d'origine.
    ecranPrisesEnChargePersonnel: (rangement: 'm8-facture-avoir', droits: ['m8-recettes']),
    ecranMatAvortements: (rangement: 'm4-deces', droits: ['m4-accouchements']),
    ecranMatSaa: (rangement: 'm4-deces', droits: ['m4-accouchements']),
    // Lot 2 des écrans (Direction, 08/12/2026) : la pharmacie (pharmacie interne) d'abord, puis les services de soins (feuille de soins) qui demandent, contrôlent leurs kits et
    // déclarent les événements indésirables ; pour ces derniers, d'abord les droits de « Événements & notifications » (Direction, administration).
    ecranDemandesServices: (rangement: 'm6-stock-detail', droits: ['m6-pharmacie-interne', 'm3-soins']),
    ecranKitsUrgence: (rangement: 'm6-dispensation', droits: ['m6-pharmacie-interne', 'm3-soins']),
    ecranEvenementsIndesirables: (rangement: 'm13-evenements', droits: ['m13-evenements', 'm3-soins']),
  };

  /// « Statistiques des dotations & action sociale » (Direction, 08/12/2026 au soir).
  static const String ecranStatsDotations = 'pil-stats-dotations';

  /// « Rapport d'activité par secteur » (décision de l'utilisateur du 11/12/2026) : la grille de répartition des activités par secteur, au méga-menu « Pilotage & analyse »,
  /// juste après les statistiques des dotations ; droits de l'écran « Direction » (écran modèle du pilotage, [ecransAjoutes]). Lecture seule.
  static const String ecranActiviteSecteurs = 'pil-activite-secteurs';
  static const String ecranModeleActiviteSecteurs = 'dash-direction';

  /// Les écrans des Dotations & action sociale (Direction, 08/12/2026, `docs/prd/ANALYSE-DOTATIONS-2026-12-08.md`).
  static const String ecranDotationsFonds = 'm8-dotations-fonds';
  static const String ecranDonsGratuites = 'm8-dons-gratuites';
  static const List<String> ecransRangeeDotations = [ecranDotationsFonds, ecranDonsGratuites];

  /// Le ruban qui porte la rangée « Dotations & action sociale » : un SEUL réglage de nom, d'icône et de rangée, lu ici. La rangée est SECONDAIRE du module M8 (identifiants et
  /// fermeture de module inchangés). Le ruban « Dotations » de l'analyse du 08/12/2026 est SUPPRIMÉ (Direction, 08/12/2026 au soir) : la rangée devient le TROISIÈME méga-menu
  /// du ruban « Assurance », après « Assurances & Créances » et « Assurance du personnel » ; le ruban garde son nom ; droits et identifiants d'écran inchangés.
  static const String domaineRubanDotations = domaineRubanAssurance;
  static const String iconeRubanDotations = 'hand-heart';
  static const String libelleRangeeDotations = 'Dotations & action sociale';
  static const String iconeRangeeDotations = 'heart-handshake';

  /// Les écrans où QUI ÉCRIT ARCHIVE : tout rôle qui y édite (par son modèle de droits) reçoit aussi l'annulation (« supprimer » = archiver, RG-14). Documents comptables numérisés : « aucune
  /// restriction » (Direction, 01/12/2026) : le comptable, l'aide-comptable, le gestionnaire de stock, le Responsable Assurance, l'administrateur et la Direction Administrative
  /// enregistrent ET archivent. Un rôle qui ne fait que LIRE son modèle (la Direction / Gérance lit la comptabilité sans la tenir) garde la lecture seule. Aucun nom de rôle ici.
  static const Set<String> ecransQuiEcritArchive = {ecranDocumentsComptables};

  /// Titre et description des écrans ajoutés à droits composés (les hubs et la recherche les affichent ; `ecrans-descriptions.json` est engendré et ne les porte pas).
  static const Map<String, ({String titre, String description})> descriptionsAjoutees = {
    ecranDocumentsComptables: (
      titre: 'Documents comptables numérisés',
      description: 'Factures, chèques, reçus, relevés bancaires, bons de livraison et bordereaux d’assurance scannés : enregistrés, joints, consultés et imprimés.'
    ),
    ecranParametresFileul: (
      titre: 'Paramètres de ce poste',
      description: 'Ce que ce poste règle lui-même : mon mot de passe, poste de secours, valeurs propres (délais de verrou, imprimante de caisse), affichage, export de la base et mise à jour ; la liaison avec la mère en lecture.'
    ),
    ecranDotationsFonds: (
      titre: 'Fonds & donateurs',
      description: 'Dotations reçues : donateurs, enveloppes financières (solde, périmètre, expiration), dons en nature entrés au stock, équipements reçus ; rapport d’utilisation au donateur.'
    ),
    ecranStatsDotations: (
      titre: 'Statistiques des dotations & action sociale',
      description: 'Fonds reçus, consommation par fonds, donateur, service et motif, coût des soins et médicaments offerts, enveloppes proches de l’épuisement ou de l’expiration.'
    ),
    ecranDemandesServices: (
      titre: 'Demandes des services',
      description: 'Ce que les services demandent à la pharmacie : visa du chef de service, délivrance (sortie FEFO), réception par le service ; les dotations, lues.'
    ),
    ecranKitsUrgence: (
      titre: 'Kits d’urgence',
      description: 'Les kits rangés aux urgences, au bloc et à la maternité : composition, contrôle périodique, réassort par une demande à la pharmacie.'
    ),
    ecranEvenementsIndesirables: (
      titre: 'Événements indésirables',
      description: 'Déclarer un événement indésirable, l’analyser, engager l’action corrective, le clore ; typologie et gravité à valider par le médecin chef.'
    ),
    ecranDonsGratuites: (
      titre: 'Dons & gratuités',
      description: 'Prises en charge sociales (indigence, campagnes), soins et médicaments offerts, campagnes gratuites ; réglés en caisse par la dotation, jamais par une remise.'
    ),
  };

  /// « Importation des types de pièces certifiantes » (Direction, 25/11/2026 : le jeu livré des types est VIDÉ, le mécanisme d'importation reste) : l'écran du jeu `types-piece`, rangé juste après
  /// « Types de pièces certifiantes » dont il reçoit les droits (qui écrit les types les importe ; le texte exige en plus le geste `certificat_modeles_regler`, relu par le moteur).
  static const String ecranImportTypesPiece = 'imp-types-piece';
  static const String ecranModeleImportTypesPiece = 'cfg-types-piece';

  /// « Affectation de poste » (module RH, lot 3, Direction, 24/11/2026) : le registre des affectations et l'organigramme des postes, dans une rangée secondaire « Affectations et carrière » du
  /// ruban RH ([adapterManifesteJson], étape 7). Ses droits de lecture sont ceux du « Personnel » (dérivés, [ecransAjoutes]) ; écrire relève des gestes réservés `rh_affecter_poste` et
  /// `rh_cloturer_affectation`.
  static const String ecranAffectations = 'm10-affectations';
  static const String ecranModeleAffectations = 'm10-personnel';
  static const String libelleRangeeAffectations = 'Affectations et carrière';


  /// « Statistiques RH » (module RH, lot 5b, Direction, 24/11/2026) : l'écran du ruban Pilotage, au méga-menu « Pilotage & analyse » ([adapterManifesteJson], étape 8).
  /// Il s'ouvre SEULEMENT sous le geste réservé `rh_statistiques` ([ecransReservesAGeste]) : Direction, DAF, RH et administrateur à l'origine, réglable par la fiche de rôle. Masse salariale et
  /// salaire moyen exigent en plus `rh_consulter_remuneration` (l'écran les retire sans lui). Modèle de rangement : « Coût global de l'agent ».
  static const String ecranStatsRh = 'pil-stats-rh';
  static const String ecranModeleStatsRh = 'm10-cout-agent';

  /// « Propositions à valider » et « Grille salariale » (module RH, lot 4, Direction, 24/11/2026) : deux écrans de la rangée « Affectations et carrière », droits de lecture du « Personnel »
  /// (dérivés) ; décider relève du geste `rh_valider_remuneration`, régler la grille de `rh_regler_grille`, lire un montant de `rh_consulter_remuneration`. L'import du classeur de la grille
  /// (`imp-grille-salariale`) se range à la rangée « Importation » et n'est ouvert qu'aux détenteurs de `rh_importer_grille` ([ecransReservesAGeste] ; validation de la Direction du 25/11/2026 :
  /// la RH importe la grille, elle seule ; le geste de régler la grille ne suffit pas).
  static const String ecranRemunerationsAValider = rem.ecranRemunerationsAValider;
  static const String ecranGrilleSalariale = rem.ecranGrilleSalariale;
  static const String ecranImportGrilleSalariale = 'imp-grille-salariale';

  /// « Assurance du personnel » (module M10, Direction, 06/12/2026) : prise en charge interne à 100 %, hors recettes, hors comptabilité, NON FISCALISÉE. Quatre écrans absents de la maquette,
  /// rangés à la suite de l'écran « Assurance du personnel » de la maquette (le suivi des prestations lues au dossier) dont ils reçoivent les droits : le tableau de bord et le suivi, le
  /// répertoire des agents et de leurs ayants droit, la fiche de l'agent et de sa famille, l'émission et le registre des bons. Déroger au plafond relève du geste réservé
  /// `rh_assurance_deroger_plafond`.
  static const String ecranAssuranceTableau = 'm10-assurance-tableau';
  static const String ecranAssuranceRepertoire = 'm10-assurance-repertoire';
  static const String ecranAssuranceFiche = 'm10-assurance-fiche';
  static const String ecranAssuranceBons = 'm10-assurance-bons';
  static const String ecranModeleAssurancePersonnel = 'm10-assurance-personnel';

  /// « Vérifier un bon M10 » (Direction, 06/12/2026) : le poste qui exécute (laboratoire, imagerie, pharmacie) lit le QR interne du bon ou saisit son numéro ; valide, l'exécution s'enregistre ;
  /// annulé ou expiré par le départ de l'agent, elle est refusée en le nommant. Même rangée ; OUVERT EN LECTURE aux détenteurs du geste `rh_assurance_verifier_bon` ([ecransOuvertsParGeste]),
  /// qui ne voient rien d'autre du module RH.
  static const String ecranAssuranceVerifierBon = 'm10-verifier-bon';

  /// « Encaissements & ventilation des paiements assureurs » et « Rejets & contestations (retours assureurs) » (Direction, 08/12/2026) : rangée « Assurances & Créances » du ruban
  /// « Assurance », droits de « Créances » ([ecransAjoutes]).
  static const String ecranEncaissementsAssureurs = 'm9-encaissements';
  static const String ecranRejetsAssureurs = 'm9-rejets';

  /// « Assurance du personnel » AU RUBAN ASSURANCE (Direction, 08/12/2026, remplace le double accès envisagé le même jour) : TOUS les écrans de l'assurance du personnel quittent le
  /// ruban RH pour une rangée secondaire « Assurance du personnel » du ruban « Assurance » ; UNE seule entrée par écran. Module M10, identifiants et droits inchangés (chaque écran garde
  /// ses rôles : un rôle RH qui y accédait voit le ruban « Assurance » par cette rangée). Les écrans ajoutés qui suivent l'écran modèle (répertoire, fiche, bons, vérification) se
  /// rangent d'eux-mêmes dans la rangée de leur modèle ([adapterManifeste]). Étape 11 ter de [adapterManifesteJson].
  static const List<String> ecransAssurancePersonnelMaquette = [ecranModeleAssurancePersonnel];
  static const String libelleRangeeAssurancePersonnel = 'Assurance du personnel';
  static const String iconeRangeeAssurancePersonnel = 'heart-handshake';

  /// LES ÉCRANS FUSIONNÉS (Direction, 08/12/2026) : `ancien identifiant → écran qui le remplace`. « Assurance du personnel : tableau de bord » est fondu dans « Assurance du personnel »
  /// (indicateurs du tableau de bord en tête, puis la liste) : l'ancien identifiant n'a plus d'entrée au ruban, à la recherche ni au plan du site, mais il reste un ALIAS (la coque l'ouvre
  /// sur l'écran fusionné, le registre des écrans aussi) ; ses droits dérivés restent ceux du modèle ([ecransAjoutes]). Retirer l'entrée d'ici rétablit l'écran séparé.
  ///
  /// 08/12/2026 (même jour) : les tableaux de bord « Maternité » (`dash-maternite`, écran de la maquette) et « Responsable Maternité » (`dash-sage-femme`) ne font plus qu'UN,
  /// « Responsable Maternité » ; l'écran de la maquette quitte la navigation ([adapterManifeste]) et ses droits s'AJOUTENT à ceux de l'écran fusionné ([adapterMatrice] : union des
  /// rôles qui voyaient l'un ou l'autre).
  ///
  /// 08/12/2026 au soir : trois fusions EN UN ÉCRAN À ONGLETS ([ecransFusionnesEnOnglets]) s'y ajoutent, sur le même mécanisme (union des droits, ancien identifiant alias).
  static const Map<String, String> ecransFusionnes = {
    ecranAssuranceTableau: ecranModeleAssurancePersonnel,
    'dash-maternite': 'dash-sage-femme',
    ...ecransFusionnesEnOnglets,
  };

  /// LES FUSIONS EN ONGLETS (Direction, 08/12/2026 au soir) : `écran absorbé → écran qui reste`, chacun devenu un onglet de l'écran qui reste (`EcranFusionOnglets`) :
  /// « Avances sur salaire » dans « Prêts et avances » (Paie & Primes), « Papier à en-tête officiel » dans « Identité & papier à en-tête » (Configuration), « Prescriptions » dans
  /// « Ordonnances » (Soins › Consultations & prescriptions). L'écran absorbé quitte la navigation ; son code, son identifiant et ses droits restent ; un lien vers lui ouvre
  /// son onglet (la coque pose l'onglet, `OngletDeLien`). Chaque onglet garde les droits de SON écran d'origine.
  static const Map<String, String> ecransFusionnesEnOnglets = {
    'm11-avances': 'm11-prets-etudes',
    'cfg-entetes': 'cfg-branding',
    'm2-prescriptions': 'm2-ordonnances',
    // Nuit du 08 au 09/12/2026 (Direction) : « Bons de retour et remboursements » devient l'onglet « Bons de retour » de « Remboursements & annulations » (onglet « Avoirs »).
    ecranRemboursementsCaisse: 'm8-remboursements',
  };

  /// L'onglet de l'écran qui RESTE est-il ouvert au rôle ? L'union ([adapterMatrice]) ouvre l'écran fusionné à qui voyait l'écran absorbé seul ; son onglet propre ne doit pas
  /// l'être pour autant (jamais un droit gagné par la fusion). Il est ouvert quand le rôle voit l'écran ET : soit il ne voit pas l'écran absorbé (il voit donc l'écran qui reste
  /// par ses propres droits), soit le manifeste lui ouvre l'écran qui reste (rôles d'origine, `null` = tous). Limite dite : une surcharge à chaud qui ouvrirait l'écran qui reste à
  /// un rôle qui voit déjà l'écran absorbé, hors des rôles du manifeste, n'ouvre pas cet onglet.
  bool ongletPropreOuvert(String role, String reste) {
    if (!matrice.peutVoir(role, reste)) return false;
    final absorbe = ecransFusionnesEnOnglets.entries.where((e) => e.value == reste).map((e) => e.key);
    if (!absorbe.any((a) => matrice.peutVoir(role, a))) return true;
    final roles = manifeste.ecran(reste)?.roles;
    return roles == null || roles.contains(role);
  }

  /// Le libellé de l'écran qui reste quand le sien ne dit plus tout ce qu'il porte (ruban, fil d'Ariane, recherche) ; les deux autres fusions gardent le leur (« Prêts et avances »,
  /// « Identité & papier à en-tête » disent déjà les deux onglets).
  static const Map<String, String> libellesEcransFusionnes = {'m2-ordonnances': 'Ordonnances & prescriptions'};

  /// L'écran réellement ouvert pour [id] : l'écran fusionné qui le remplace, sinon lui-même.
  static String ecranOuvert(String id) => ecransFusionnes[id] ?? id;

  /// Les écrans de la rangée « Affectations et carrière », dans l'ordre du ruban.
  static const List<String> ecransRangeeAffectations = [ecranAffectations, ecranRemunerationsAValider, ecranGrilleSalariale];

  /// « État de caisse par modalité » et « Rapprochement Mobile Money » (Direction, 23/11/2026) : deux écrans de la rangée « Facturation & Caisse » (domaine Finances), absents de la maquette, ajoutés par
  /// [adapterManifeste] juste après « Recettes par période » (dont ils reçoivent les droits de lecture). Écrire un rapprochement relève du geste réservé `rapprocher_mobile_money`.
  static const String ecranEtatCaisseModalite = 'm8-etat-caisse-modalite';

  /// « Factures à un tiers » (Direction, 23/11/2026, BE 1 à BE 12) : l'écran des pièces adressées à un tiers payeur, de ses règlements, lettrages et créances. Absent de la maquette, ajouté à la rangée
  /// « Facturation & Caisse » juste après « Factures » dont il reçoit les droits de lecture ; écrire dessus relève des gestes réservés `emettre_facture_tiers` et `corriger_facture_tiers`.
  static const String ecranFacturesTiers = 'm8-factures-tiers';
  static const String ecranRapprochementMobileMoney = 'm8-rapprochement-mm';

  /// « Prises en charge du personnel » (Direction, 06/12/2026) : les soins du personnel sont gratuits et hors comptabilité, mais traçables. L'état en lecture seule de ce qui a été servi
  /// gratuitement, par période, agent, service et type de prestation, avec la valeur au tarif. Rangée « Facturation & Caisse », après le rapprochement Mobile Money ; droits de lecture de
  /// « Recettes par période ».
  static const String ecranPrisesEnChargePersonnel = 'm8-prises-en-charge-personnel';

  /// « Sessions de caisse » et « Bons de retour et remboursements » (Direction, 23/11/2026, caisse par sessions) : deux écrans de la rangée « Facturation & Caisse », ajoutés juste après « Caisse »
  /// dont ils reçoivent les droits (le caissier les ouvre). Tenir sa caisse, valider une clôture et valider un bon relèvent de gestes réservés (`caisse_session`, `caisse_valider_cloture`,
  /// `caisse_valider_bon_retour`).
  static const String ecranSessionsCaisse = 'm8-sessions-caisse';
  static const String ecranRemboursementsCaisse = 'm8-remboursements-caisse';

  /// « Crédits patients » (réponses de la Direction du 23/11/2026, nuit) : les reliquats DES PATIENTS (trop-perçu, avoir utilisable plus tard), rattachés au dossier du patient, jamais au caissier : solde,
  /// historique, remboursement (bon validé) et imputation sur la prochaine pièce. À ne pas confondre avec « Reliquats » (`m8-reliquats`), le RESTE DÛ d'une facture. Droits de lecture : ceux de « Caisse ».
  static const String ecranCreditsPatients = 'm8-credits-patients';

  /// « Paramètres de caisse » : compte du coffre, fond de caisse fixe, coupures du franc CFA, réserve de liquidité, seuil de remise exceptionnelle. Écran RÉSERVÉ au geste `caisse_parametres`
  /// (administrateur et DAF d'origine ; la fiche de rôle accorde ou retire) : [adapterMatrice] ne l'ouvre qu'à ses détenteurs.
  static const String ecranParametresCaisse = 'm8-parametres-caisse';

  /// Les écrans OUVERTS PAR UN GESTE RÉSERVÉ (écran → geste) : le rôle qui détient le geste lit l'écran même si son profil n'ouvre pas la caisse (le pharmacien qui valide les bons de retour ne touche pas
  /// au reste de la caisse : il n'a que cet écran, en lecture, et le geste de validation). Le détenteur de « Tenir sa caisse » lit aussi « Sessions de caisse » : c'est là qu'il clôture SA session.
  /// « Types de pièces certifiantes » OUVERT EN LECTURE au détenteur du geste `certificat_textes_contresigner` (Direction, 10/12/2026 : le Directeur Médical contresigne les textes des pièces
  /// certifiantes, l'administrateur garde ce droit) : il y consulte le texte en vigueur et le contresigne ; écrire les types reste le droit de l'écran (surcouche, comme la création du dossier
  /// par la sage-femme depuis la maternité ; `rbac.json` n'est pas modifié).
  static const String ecranTypesPieceContresignature = ecranModeleImportTypesPiece;

  static const Map<String, String> ecransOuvertsParGeste = {
    ecranRemboursementsCaisse: gesteCaisseValiderBonRetour,
    ecranSessionsCaisse: gesteCaisseSession,
    ecranAssuranceVerifierBon: gesteRhAssuranceVerifierBon,
    ecranTypesPieceContresignature: gesteCertificatTextesContresigner,
  };

  /// Les écrans RÉSERVÉS à un geste (écran → geste) : seuls ses détenteurs les ouvrent, quel que soit le droit de l'écran modèle.
  static const Map<String, String> ecransReservesAGeste = {ecranParametresCaisse: gesteCaisseParametres, ecranStatsRh: gesteRhStatistiques, ecranImportGrilleSalariale: gesteRhImporterGrille};

  /// « Éléments médicaux » (Direction, 23/11/2026) : l'écran des référentiels d'allergies et d'antécédents, ajouté à la rangée « Patients & Dossier médical » (domaine Soins) juste après
  /// « Antécédents & allergies » dont il reçoit les droits (lecture, écriture, archivage) : un écran voisin du même module, sans entrée dans `rbac.json`.
  static const String ecranElementsMedicaux = 'm1-elements-medicaux';

  /// « Programmation du bloc » et « Dossier opératoire » (Direction, 23/11/2026, modules hospitaliers courants) : la programmation des interventions (salles, créneaux, équipes, occupation, textes de consentement) et le
  /// dossier unifié pré, per et post d'une intervention (consentement électronique signé, CPA, check-listes, comptes rendus). Deux écrans du module M3 (ruban « Hospitalisation »), absents de la maquette, rangés
  /// autour de la consultation pré-anesthésique dont ils reçoivent les droits (lecture, écriture, archivage). Programmer, annuler et faire signer relèvent de gestes réservés (`bloc_programmer`, `bloc_annuler`,
  /// `bloc_signer_consentement`).
  static const String ecranBlocProgrammation = 'm3-bloc-programmation';
  static const String ecranBlocDossier = 'm3-bloc-dossier';

  /// « Tableau de bord — Responsable Bloc Opératoire » (demande de la Direction du 25/11/2026) : l'accueil du rôle `responsable_bloc`, absent de la maquette, rangé juste après le tableau
  /// du chirurgien dont il reçoit les DROITS (dérivés : le Responsable Bloc Opératoire, le chirurgien et les profils qui lisent ce tableau). Lecture seule.
  static const String ecranDashResponsableBloc = 'dash-responsable-bloc';
  static const String ecranModeleDashResponsableBloc = 'dash-chirurgien';

  /// « Mon service » (Direction, 23/11/2026) : le poste de soins infirmiers par service, vue unique des patients du service, de leurs dernières constantes, des soins dus, des ordres à exécuter et des
  /// traitements à administrer. Il LIT la feuille de soins, les administrations, le plan des lits et les ordres existants (aucune donnée dupliquée) ; il reçoit les droits de la feuille de soins.
  static const String ecranPosteSoins = 'm3-poste-soins';

  /// « Synchronisation » (Direction, 23/11/2026, décision U 12) : la santé de la synchronisation au poste, côté MÈRE (rangée de « Supervision » du module MERE, mêmes droits : administrateur et DAF)
  /// et côté FILEUL (rangée « Ce poste » de la configuration clinique, mêmes droits). Absents de la maquette, ajoutés par [adapterManifeste] ; le manifeste engendré n'est pas modifié.
  static const String ecranSynchronisationMere = 'mere-synchronisation';
  static const String ecranSynchronisationFileul = 'cfg-synchronisation';

  /// « Demandes d'accès » (Direction, 24/11/2026 : demande d'accès d'un fileul approuvée à la mère) : rangée « Exploitation de la synchronisation » du ruban Poste mère, juste après
  /// « Appareils et appairage » dont il reçoit les droits ; il ne s'ouvre QU'AUX détenteurs du geste `gerer_appairage` ([ecransReservesAppairage]) : la commande est absente sans lui.
  static const String ecranDemandesAcces = 'mere-demandes-acces';

  /// Les écrans de la console de la mère réservés à un geste (même mécanisme que [ecransReservesAGeste]).
  static const Map<String, String> ecransReservesAppairage = {ecranDemandesAcces: gesteGererAppairage};

  /// Intitulé, icône et écran APRÈS lequel se range chaque écran ajouté ([ecransAjoutes]) ; l'écran ajouté qui n'y figure pas se range juste après son modèle.
  static const Map<String, ({String label, String icone, String? apres})> _fichesAjoutees = {
    ecranBoitierPoste: (label: 'Boîtier de ce poste', icone: 'usb', apres: null),
    ecranOperateursGsm: (label: 'Opérateurs GSM (Mobile Money)', icone: 'smartphone', apres: null),
    ecranSonorisation: (label: 'Sonorisation', icone: 'megaphone', apres: null),
    ecranEtatCaisseModalite: (label: 'État de caisse par modalité', icone: 'calculator', apres: null),
    ecranFacturesTiers: (label: 'Factures à un tiers', icone: 'building-2', apres: null),
    // LIBELLÉ « Rapprochement Paiements » (06/12/2026) : l'écran croise aussi le TPE et les espèces ; l'identifiant technique `m8-rapprochement-mm` ne change pas.
    ecranRapprochementMobileMoney: (label: 'Rapprochement Paiements', icone: 'clipboard-check', apres: ecranEtatCaisseModalite),
    ecranPrisesEnChargePersonnel: (label: 'Prises en charge du personnel', icone: 'heart-handshake', apres: ecranRapprochementMobileMoney),
    // A ter (08/12/2026, nuit) : l'ordre du méga-menu « Encaissements & caisse » (paiements, reliquats, remboursements, bons, crédits, état journalier, sessions, opérations,
    // recettes, modalités, rapprochement, paramètres).
    ecranSessionsCaisse: (label: 'Sessions de caisse', icone: 'clock', apres: 'm8-caisse'),
    ecranRemboursementsCaisse: (label: 'Bons de retour et remboursements', icone: 'hand-coins', apres: 'm8-remboursements'),
    ecranCreditsPatients: (label: 'Crédits patients (avoirs à rendre)', icone: 'wallet', apres: ecranRemboursementsCaisse),
    ecranParametresCaisse: (label: 'Paramètres de caisse', icone: 'settings-2', apres: ecranRapprochementMobileMoney),
    ecranElementsMedicaux: (label: 'Éléments médicaux', icone: 'list-checks', apres: null),
    // 08/12/2026 (nuit) : la programmation ouvre le méga-menu « Bloc opératoire & anesthésie », juste après la consultation pré-anesthésique (son modèle).
    ecranBlocProgrammation: (label: 'Programmation du bloc', icone: 'calendar-clock', apres: null),
    ecranBlocDossier: (label: 'Dossier opératoire', icone: 'folder-open', apres: 'm3-bloc-checklist'),
    ecranDashResponsableBloc: (label: 'Responsable Bloc Opératoire', icone: 'calendar-clock', apres: null),
    ecranPosteSoins: (label: 'Mon service (poste de soins)', icone: 'clipboard-list', apres: 'm3-admissions'),
    ecranSynchronisationMere: (label: 'Synchronisation', icone: 'refresh-cw', apres: null),
    ecranDemandesAcces: (label: 'Demandes d’accès', icone: 'user-plus', apres: null),
    ecranSynchronisationFileul: (label: 'Synchronisation', icone: 'refresh-cw', apres: null),
    'm8-facture-fiche': (label: 'Fiche facture', icone: 'receipt-text', apres: null),
    'm7-facture-fournisseur-fiche': (label: 'Fiche facture fournisseur', icone: 'receipt-text', apres: null),
    'm7-fournisseur-fiche': (label: 'Fiche fournisseur', icone: 'truck', apres: null),
    'm9-compagnie-fiche': (label: 'Fiche compagnie d’assurance', icone: 'building-2', apres: null),
    ecranEncaissementsAssureurs: (label: 'Encaissements & ventilation des paiements assureurs', icone: 'landmark', apres: 'm9-creances'),
    ecranRejetsAssureurs: (label: 'Rejets & contestations (retours assureurs)', icone: 'scale', apres: ecranEncaissementsAssureurs),
    'm6-produit-fiche': (label: 'Fiche médicament / produit', icone: 'pill', apres: null),
    'cfg-acte-fiche': (label: 'Fiche acte / prestation', icone: 'stethoscope', apres: null),
    'm1-piece-fiche': (label: 'Fiche certificat / attestation', icone: 'file-badge', apres: null),
    'm5-resultat-fiche': (label: 'Fiche résultat de laboratoire', icone: 'flask-conical', apres: null),
    'm14-soignant-fiche': (label: 'Fiche prescripteur / exécutant', icone: 'user-round-cog', apres: null),
    'cfg-analyse-fiche': (label: 'Fiche analyse', icone: 'flask-conical', apres: null),
    'm12-compte-fiche': (label: 'Fiche compte comptable', icone: 'book-open', apres: null),
    ecranAffectations: (label: 'Affectation de poste', icone: 'briefcase', apres: null),

    ecranStatsRh: (label: 'Statistiques RH', icone: 'chart-column', apres: null),

    ecranRemunerationsAValider: (label: 'Propositions à valider', icone: 'badge-check', apres: ecranAffectations),
    ecranGrilleSalariale: (label: 'Grille salariale', icone: 'layers', apres: ecranRemunerationsAValider),
    ecranAssuranceTableau: (label: 'Assurance du personnel : tableau de bord', icone: 'shield-check', apres: null),
    // Le tableau de bord est fondu dans « Assurance du personnel » (08/12/2026, [ecransFusionnes]) : le répertoire suit directement l'écran fusionné.
    ecranAssuranceRepertoire: (label: 'Agents et ayants droit', icone: 'users', apres: null),
    ecranAssuranceFiche: (label: 'Fiche agent et famille', icone: 'folder-open', apres: ecranAssuranceRepertoire),
    // « M10 » quitte les libellés visibles (Direction, 08/12/2026) ; les identifiants techniques (`m10-…`, module M10) ne changent pas.
    ecranAssuranceBons: (label: 'Bons de prise en charge', icone: 'ticket', apres: ecranAssuranceFiche),
    ecranAssuranceVerifierBon: (label: 'Vérifier un bon', icone: 'scan-line', apres: ecranAssuranceBons),
    ecranImportGrilleSalariale: (label: 'Importation de la grille salariale', icone: 'file-up', apres: null),
    ecranImportTypesPiece: (label: 'Importation des types de pièces certifiantes', icone: 'file-up', apres: null),
    'imp-ambulances': (label: 'Importation du répertoire des ambulances', icone: 'file-up', apres: null),
    ecranImportPathologies: (label: 'Importation du référentiel des pathologies (CIM-10)', icone: 'file-up', apres: null),
    ecranImportTranchesAge: (label: 'Importation des tranches d’âge du ministère', icone: 'file-up', apres: ecranImportPathologies),
    ecranImportBirads: (label: 'Importation des catégories BI-RADS', icone: 'file-up', apres: null),
    ecranDocumentsComptables: (label: 'Documents comptables numérisés', icone: 'scan-line', apres: null),
    ecranParametresFileul: (label: 'Paramètres de ce poste', icone: 'monitor', apres: null),
    ecranMatEchographie: (label: 'Demande d’imagerie', icone: 'scan-line', apres: 'm4-cpn'),
    ecranMatHospitalisation: (label: 'Hospitalisation maternité (grossesses pathologiques)', icone: 'bed-double', apres: ecranMatEchographie),
    ecranMatSuitesCouches: (label: 'Suites de couches', icone: 'heart-handshake', apres: 'm4-accouchements'),
    ecranMatAvortements: (label: 'Registre des avortements', icone: 'clipboard-list', apres: 'm4-deces'),
    ecranMatSaa: (label: 'Soins après avortement (SAA)', icone: 'stethoscope', apres: ecranMatAvortements),
    ecranDotationsFonds: (label: 'Fonds & donateurs', icone: 'hand-coins', apres: null),
    ecranDonsGratuites: (label: 'Dons & gratuités', icone: 'heart-handshake', apres: ecranDotationsFonds),
    ecranStatsDotations: (label: 'Statistiques des dotations & action sociale', icone: 'chart-column', apres: null),
    ecranActiviteSecteurs: (label: 'Rapport d’activité par secteur', icone: 'chart-column', apres: ecranStatsDotations),
    ecranVenuesJour: (label: 'Venues du jour', icone: 'users', apres: null),
    ecranTriArrivee: (label: 'Tri à l’arrivée', icone: 'siren', apres: ecranVenuesJour),
    ecranTransmissions: (label: 'Transmissions infirmières', icone: 'clipboard-list', apres: null),
    ecranEvaluationsInfirmieres: (label: 'Évaluations infirmières', icone: 'gauge', apres: null),
    ecranBilanHydrique: (label: 'Bilan hydrique & drains', icone: 'droplets', apres: null),
    ecranTransfertsServices: (label: 'Transferts entre services', icone: 'arrow-left-right', apres: null),
    ecranSalleNaissance: (label: 'Tableau de la salle de naissance', icone: 'heart-pulse', apres: null),
    ecranVaccinationNouveauNe: (label: 'Vaccination du nouveau-né', icone: 'syringe', apres: null),
    ecranCautions: (label: 'Cautions & avances', icone: 'wallet', apres: null),
    ecranFileEncaissement: (label: 'File d’encaissement', icone: 'list-ordered', apres: null),
    ecranRecettesCaissiers: (label: 'Recettes par caissier', icone: 'user-round', apres: null),
    ecranUrgences: (label: 'Urgences', icone: 'ambulance', apres: null),
    ecranMaladiesDeclaration: (label: 'Maladies à déclaration obligatoire', icone: 'megaphone', apres: ecranUrgences),
    ecranVaccinations: (label: 'Vaccinations (tous âges)', icone: 'syringe', apres: ecranMaladiesDeclaration),
    ecranMaladiesChroniques: (label: 'Suivi des maladies chroniques', icone: 'heart-pulse', apres: ecranVaccinations),
    ecranControleQualite: (label: 'Contrôle qualité', icone: 'clipboard-check', apres: null),
    ecranSousTraitance: (label: 'Analyses sous-traitées', icone: 'send', apres: null),
    ecranComptesRendusImagerie: (label: 'Comptes rendus d’imagerie', icone: 'file-signature', apres: null),
    ecranRetoursFournisseurs: (label: 'Retours fournisseurs', icone: 'undo-2', apres: null),
    ecranDemandesServices: (label: 'Demandes des services', icone: 'inbox', apres: null),
    ecranKitsUrgence: (label: 'Kits d’urgence', icone: 'life-buoy', apres: null),
    ecranRappelsLots: (label: 'Rappels de lots', icone: 'octagon-alert', apres: null),
    ecranRapprochementMecefCompta: (label: 'Rapprochement MECeF ↔ comptabilité', icone: 'git-compare', apres: null),
    ecranComptesTiers: (label: 'Comptes de tiers & lettrage', icone: 'list-tree', apres: null),
    ecranClotureMensuelle: (label: 'Clôture mensuelle', icone: 'calendar-check', apres: null),
    ecranExportComptable: (label: 'Export comptable', icone: 'file-spreadsheet', apres: null),
    ecranAccordsPrealables: (label: 'Accords préalables', icone: 'stamp', apres: null),
    ecranExtraitCompteAssureur: (label: 'Extrait de compte assureur', icone: 'scroll-text', apres: null),
    ecranStatsAssurances: (label: 'Statistiques des assurances', icone: 'chart-column', apres: null),
    ecranEvenementsIndesirables: (label: 'Événements indésirables', icone: 'shield-alert', apres: null),
    ecranBonsDecaissement: (label: 'Bons de décaissement', icone: 'hand-coins', apres: 'm8-operations'),
    ecranDechetsBiomedicaux: (label: 'Déchets biomédicaux (DASRI)', icone: 'trash-2', apres: null),
  };

  /// Les écrans qui N'EXISTENT PAS dans un build sans jeu ([LivraisonJeu.sansJeu]) : la réinitialisation de production (archiver ou supprimer l'activité de démonstration de la mère).
  static const Set<String> ecransRetiresSansJeu = {'mere-reinit'};

  /// Les écrans RETIRÉS PAR DÉCISION de la Direction, dans tous les builds (retrait RÉVERSIBLE de l'affichage : le code, le registre des écrans et les droits restent ;
  /// retirer l'identifiant de cet ensemble le rétablit). 07/12/2026 : l'« Espace patient » (`dash-patient`) est écarté — ni écran, ni consultation de résultats par le
  /// patient, ni portail futur. L'état « Situation du patient » reste imprimable (`imprimerSituationPatient`, `dash/tbb_patient.dart`).
  static const Set<String> ecransRetiresParDecision = {'dash-patient'};

  /// Le manifeste de la maquette AUGMENTÉ des écrans que le logiciel ajoute ([ecransAjoutes]) : même libellé de domaine, de module et de rangée que leur modèle. Un modèle absent du
  /// manifeste : rien n'est ajouté. Idempotent (un écran déjà connu est conservé).
  static Manifeste adapterManifeste(Manifeste m) {
    // BUILD SANS JEU (Direction, 23/11/2026) : l'écran « Réinitialisation de production » est retiré de la navigation (écart daté de parité : `ecransRetiresSansJeu`).
    var r = LivraisonJeu.sansJeu ? m.sansEcrans(ecransRetiresSansJeu) : m;
    // RETRAIT PAR DÉCISION (Direction, 07/12/2026) : ni ruban, ni carte d'accueil, ni plan du site, ni recherche (écart daté de parité : `ecransRetiresParDecision`).
    r = r.sansEcrans(ecransRetiresParDecision);
    // ÉCRANS FUSIONNÉS (Direction, 08/12/2026) : l'ancien écran n'a plus d'entrée ; son identifiant ouvre l'écran qui le remplace ([ecransFusionnes]).
    r = r.sansEcrans(ecransFusionnes.keys.toSet());
    // Les écrans à droits composés se rangent comme les autres : dans la rangée de leur écran de RANGEMENT (dont ils copient le module et le domaine).
    final aRanger = {...ecransAjoutes, for (final e in ecransAjoutesDroitsComposes.entries) e.key: e.value.rangement};
    for (final e in aRanger.entries) {
      // Un écran FUSIONNÉ dans un autre (08/12/2026) n'a plus d'entrée : la coque ouvre l'écran qui le remplace ([ecransFusionnes]).
      if (ecransFusionnes.containsKey(e.key)) continue;
      final modele = r.ecran(e.value);
      // Lot 1 (08/12/2026) : l'écran est déjà nommé par [planRubans] dans SA rangée (parfois hors de celle de son modèle de droits : « Accueil du jour ») ; il s'y range.
      final rangee = (ecransLot1.contains(e.key) || ecransLot1Suite.contains(e.key) || ecransLot3.contains(e.key) || ecransLot4.contains(e.key) ? r.rangeeDe(e.key) : null) ?? r.rangeeDe(e.value);
      if (modele == null || rangee == null || r.ecran(e.key) != null) continue;
      r = r.avecEcrans(
          ecrans: [
            EcranNav(
                id: e.key,
                label: _fichesAjoutees[e.key]!.label,
                icone: _fichesAjoutees[e.key]!.icone,
                module: modele.module,
                // Le fil d'Ariane suit la RANGÉE où l'écran est rangé (08/12/2026, nuit : un écran peut être rangé hors de la rangée de son modèle de droits).
                moduleLabel: rangee.label,
                domaine: rangee.domaine,
                hub: false,
                standalone: false,
                roles: modele.roles)
          ],
          domaine: rangee.domaine,
          code: rangee.code,
          libelleRangee: rangee.label,
          idsRangee: [e.key],
          apres: _fichesAjoutees[e.key]!.apres ?? e.value);
    }
    return r;
  }

  /// La matrice avec les droits des écrans ajoutés : ceux de leur modèle, rôle par rôle (la matrice reçue est celle EN FORCE, décisions à chaud comprises).
  ///
  /// [gestes] : les gestes réservés EN FORCE (fiches de rôle comprises). Les écrans de [ecransOuvertsParGeste] s'ouvrent en lecture à leurs détenteurs ; ceux de [ecransReservesAGeste] ne s'ouvrent qu'à eux.
  /// Sans [gestes], les droits d'ORIGINE (aucune fiche) : le rôle archivé n'ouvre rien.
  static MatriceDroits adapterMatrice(MatriceDroits m, {DroitsGestes? gestes}) {
    var r = m.avecDroitsDerives(ecransAjoutes);
    // Droits composés : pour chaque rôle, ceux du premier modèle qu'il voit (un rôle qui n'en voit aucun n'a pas l'écran).
    for (final e in ecransAjoutesDroitsComposes.entries) {
      r = r.avecDroitDeriveDeModeles(e.key, e.value.droits);
    }
    for (final e in ecransQuiEcritArchive) {
      r = r.avecAnnulationPourQuiEdite(e);
    }
    // Écrans FUSIONNÉS (08/12/2026) : l'écran qui remplace est ouvert à qui ouvrait l'un OU l'autre (ses propres droits d'abord, puis ceux de l'ancien écran).
    for (final e in ecransFusionnes.entries) {
      r = r.avecDroitDeriveDeModeles(e.value, [e.value, e.key]);
    }
    final g = gestes ?? DroitsGestes(fiches: const [], estArchive: r.estArchive);
    for (final e in ecransOuvertsParGeste.entries) {
      r = r.avecLectureAccordee(e.key, [for (final role in r.roles) if (g.peut(role, e.value)) role]);
    }
    // Un écran absorbé par une fusion et OUVERT PAR UN GESTE (« Bons de retour », nuit du 08 au 09/12/2026) : l'union de l'écran qui reste suit la lecture accordée
    // par le geste (sinon le détenteur du geste, le pharmacien rouvert par exemple, ne joindrait plus son onglet).
    for (final e in ecransFusionnes.entries.where((e) => ecransOuvertsParGeste.containsKey(e.key))) {
      r = r.avecDroitDeriveDeModeles(e.value, [e.value, e.key]);
    }
    for (final e in [...ecransReservesAGeste.entries, ...ecransReservesAppairage.entries]) {
      r = r.avecEcranReserveAuxRoles(e.key, [for (final role in r.roles) if (g.peut(role, e.value)) role]);
    }
    return r;
  }

  /// Rubriques de la recherche globale et actions rapides de la barre supérieure (engendrées depuis `nav.js`).
  final ReferentielBarre barre;
  final Manifeste manifeste;

  /// La matrice EN FORCE : celle de `rbac.json` (engendrée), ou la matrice superposée à chaud par [aChaud].
  final MatriceDroits matrice;

  /// La matrice de `rbac.json` TELLE QU'ENGENDRÉE, avant [adapterMatrice] (`null` : inconnue, [matrice] en tient lieu). C'est la BASE de [aChaud] (défaut du 10/12/2026) : la
  /// matrice chargée est déjà adaptée avec les gestes réservés D'ORIGINE, et [MatriceDroits.avecLectureAccordee] ne fait qu'AJOUTER. Superposer puis adapter à partir d'elle
  /// gardait donc la lecture qu'un geste avait accordée au chargement, même quand la fiche de rôle retirait ce geste (« Types de pièces certifiantes » restait ouvert au
  /// Directeur Médical privé de `certificat_textes_contresigner`) : un écran ouvert par un geste doit disparaître quand le geste est retiré.
  final MatriceDroits? matriceEngendree;
  final Map<String, Map<String, Object?>> _parite;

  /// Titre et description de chaque écran, repris de la déclaration de l'écran dans la maquette (`ecrans-descriptions.json`, engendré) : les cartes
  /// des pages d'accueil de module (hubs) les affichent.
  final Map<String, ({String titre, String description})> _descriptions;

  /// Titre de la déclaration de l'écran (vide si la maquette n'en donne pas : on retombe sur l'intitulé du manifeste).
  String? titreDeclare(String id) {
    final t = _descriptions[id]?.titre;
    return t == null || t.isEmpty ? null : t;
  }

  /// Description de la déclaration de l'écran, `null` si la maquette n'en porte aucune.
  String? descriptionDeclaree(String id) {
    final d = _descriptions[id]?.description;
    return d == null || d.isEmpty ? null : d;
  }

  /// Les fiches que la matrice engendrée a connues au jour de l'extraction : la collection `rbac` du jeu livré, et la configuration des activités avec
  /// laquelle `rbac.json` a été engendré (`modulesActifs.reference.json` : banque de sang et donneurs fermés, MOD01 et MOD02). Elles sont la RÉFÉRENCE de
  /// la superposition : seul ce qui a changé depuis elles remplace la matrice engendrée. `null` = inconnues, aucune superposition.
  ///
  /// La référence des activités N'EST PAS le jeu livré `jeu/modulesActifs.json` : le magasin est semé à partir de ce même fichier, si bien qu'une
  /// fermeture ajoutée au jeu (les modules hors périmètre de la Clinique Baguidi) serait aussi dans la référence, ne différerait de rien et ne fermerait
  /// rien au ruban. Comparée à la configuration de l'extraction, elle devient une différence, donc une fermeture effective.
  final List<Map<String, Object?>>? referenceRbac, referenceModules;

  /// Les identifiants des fiches d'activité que le JEU LIVRÉ ajoute à la configuration de l'extraction : le périmètre de l'établissement (Clinique
  /// Baguidi : M1 à M5, statistiques et tableaux de bord cliniques, MOD03 à MOD09). Vide depuis le 06/11/2026 (nuit) : la Direction a rouvert M1 à M10 avec
  /// tout, banque de sang et donneurs comprises ; le mécanisme demeure pour une fermeture de périmètre future. Rouvrir l'une d'elles depuis cfg-modules la rouvre comme toute autre.
  final Set<String> perimetreLivre;

  /// Le périmètre livré s'applique-t-il ? Toujours au poste. Les bancs d'essai des écrans de modules fermés (M1 à M5, écrits avant le 06/11/2026) le
  /// lèvent dans `flutter_test_config.dart` pour éprouver ces écrans comme si la clinique les rouvrait ; `fermetures_baguidi_test.dart` le rétablit
  /// et mesure le périmètre réel (même principe que `CoquePoste.panneauOuvertAuDemarrage`). Seules les fiches [perimetreLivre] sont concernées : une
  /// fermeture saisie dans cfg-modules s'applique toujours.
  static bool appliquerPerimetreLivre = true;

  /// Les mêmes données de navigation sous une autre matrice (manifeste, parité et références partagés).
  DonneesNavigation avecMatrice(MatriceDroits m) =>
      DonneesNavigation(manifeste: manifeste, matrice: m, parite: _parite, referenceRbac: referenceRbac, referenceModules: referenceModules, matriceEngendree: matriceEngendree, perimetreLivre: perimetreLivre, barre: barre, modulesVoir: _modulesVoir, descriptions: _descriptions);

  /// DROITS À CHAUD (A4) : la matrice engendrée reste la BASE ; les fiches de la collection `rbac` (surcharges par rôle, module et écran, rôles
  /// archivés ou créés) et de `modulesActifs` (activités fermées) du magasin la superposent, comme `N.can()` de la maquette, pour tout ce qui a changé
  /// depuis les fiches de l'extraction (`superposerDroits`). Fiches inchangées, matrice inchangée ; une décision saisie depuis m14-roles ou cfg-modules
  /// (ou rechargée du magasin persisté) est effective aussitôt. Références inconnues ou collections vides : la matrice engendrée reste en force.
  DonneesNavigation aChaud(Magasin m) {
    final rbac = m.collection('rbac').toutes;
    final modules = [
      for (final f in m.collection('modulesActifs').toutes)
        if (appliquerPerimetreLivre || !perimetreLivre.contains('${f['id']}')) f
    ];
    // La BASE est la matrice engendrée AVANT adaptation (sinon une lecture accordée par un geste au chargement survivrait au retrait du geste) ; à défaut, la matrice en force.
    final source = matriceEngendree ?? matrice;
    final surposee = ((referenceRbac == null && referenceModules == null) || (rbac.isEmpty && modules.isEmpty))
        ? this
        : avecMatrice(superposerDroits(source, manifeste,
            rbac: rbac, modulesActifs: modules, referenceRbac: referenceRbac ?? const [], referenceModules: referenceModules ?? const []));
    // LES ÉCRANS AJOUTÉS AU MANIFESTE (opérateurs GSM) suivent leur écran modèle sous la matrice EN FORCE : dérivés APRÈS la superposition, comme les spécialités.
    // Sans superposition, la matrice engendrée est déjà adaptée au chargement : on la rend telle quelle (pas de recalcul).
    final gestesEnForce = DroitsGestes(fiches: m.collection('rbac').actives, estArchive: surposee.matrice.estArchive);
    final base = identical(surposee, this) ? (rbac.isEmpty ? this : avecMatrice(adapterMatrice(source, gestes: gestesEnForce))) : surposee.avecMatrice(adapterMatrice(surposee.matrice, gestes: gestesEnForce));
    // LES SPÉCIALITÉS s'ajoutent APRÈS la superposition : leurs écrans copient les droits que la matrice EN FORCE donne à leur écran modèle, donc une
    // décision saisie dans m14-roles ou cfg-modules les suit sans qu'on les nomme.
    final avecSpec = base.avecSpecialites(m.collection('specialites').actives);
    // Matrice engendrée en force : les droits de « Tarifs de consultation » sont déjà posés au chargement ; une superposition à chaud les dérive de nouveau.
    final resultat = identical(base, this) ? avecSpec : avecSpec.avecTarifsConsultation();
    // LE MODULE OUVERT PAR LA FICHE DE RÔLE (10/12/2026) : une décision sur le module entier ouvre aussi sa page d'accueil (hub), comme ses écrans.
    final decides = (referenceRbac == null || _modulesVoir.isEmpty) ? const <String, Map<String, bool>>{} : modulesDecides(rbac, referenceRbac!);
    return decides.isEmpty ? resultat : resultat._avecModulesVoir(decides);
  }

  /// Les décisions de VOIR un MODULE entier (`droits.<module>.voir` de la fiche de rôle) qui diffèrent de la fiche de référence de l'extraction, par rôle. Une
  /// fiche inchangée ne décide rien (la matrice engendrée reste en force) ; une surcharge d'écran (`droitsEcrans`) n'en est pas une. Aucun nom de rôle ni de module ici.
  static Map<String, Map<String, bool>> modulesDecides(Iterable<Map<String, Object?>> rbac, Iterable<Map<String, Object?>> reference) {
    final maintenant = surchargesParRole(rbac), avant = surchargesParRole(reference);
    bool? voir(Map<String, Map<String, Object?>> sur, String role, String code) {
      final d = sur[role]?['droits'];
      final o = d is Map ? d[code] : null;
      final v = o is Map ? o['voir'] : null;
      return v is bool ? v : null;
    }

    final out = <String, Map<String, bool>>{};
    for (final e in maintenant.entries) {
      final d = e.value['droits'];
      if (d is! Map) continue;
      for (final code in d.keys) {
        final v = voir(maintenant, e.key, '$code');
        if (v == null || v == voir(avant, e.key, '$code')) continue;
        (out[e.key] ??= {})['$code'] = v;
      }
    }
    return out;
  }

  /// Les mêmes données, le droit de voir des modules [decides] posé par-dessus celui de la matrice engendrée.
  DonneesNavigation _avecModulesVoir(Map<String, Map<String, bool>> decides) => DonneesNavigation(
      manifeste: manifeste,
      matrice: matrice,
      parite: _parite,
      referenceRbac: referenceRbac,
      referenceModules: referenceModules,
      matriceEngendree: matriceEngendree,
      perimetreLivre: perimetreLivre,
      barre: barre,
      modulesVoir: {
        ..._modulesVoir,
        for (final e in decides.entries) e.key: {...?_modulesVoir[e.key], ...e.value},
      },
      descriptions: _descriptions);

  /// L'écran « Tarifs de consultation » (Direction, 21/11/2026) : le prix de chaque type de consultation, choisi par « Nouvelle consultation » au lieu d'être saisi. Il n'est pas au manifeste de la
  /// maquette : il entre au ruban à côté de « Consultations » (RDV, Visites & Consultations) et dans la « Configuration Clinique », sans modifier `manifeste.json`. Ses droits de LECTURE sont ceux de
  /// « Consultations » et de « Tarifs et prix » (le profil qui ouvre l'un ou l'autre) ; PROPOSER un prix est le geste réservé « décider un prix », que l'écran relit lui-même.
  DonneesNavigation avecTarifsConsultation() {
    // L'entrée du ruban est ajoutée au chargement par [adapterManifeste] ; ici, seulement les droits.
    if (manifeste.ecran(idEcranTarifsConsultation) == null) return this;
    final tarifs = manifeste.ecran(ecranPrixTarifsConsultation);
    // Les droits : d'abord ceux de « Tarifs et prix », puis ceux de « Consultations » (qui l'emportent pour les profils qui ouvrent les deux).
    var droits = matrice;
    // Union des deux lectures (le premier modèle vu l'emporte) : deux passages successifs de [MatriceDroits.avecDroitsDerives] retireraient au second ce que le premier a accordé.
    droits = droits.avecDroitDeriveDeModeles(idEcranTarifsConsultation, [ecranModeleTarifsConsultation, if (tarifs != null) ecranPrixTarifsConsultation]);
    return DonneesNavigation(
        manifeste: manifeste,
        matrice: droits,
        parite: _parite,
        referenceRbac: referenceRbac,
        referenceModules: referenceModules,
        matriceEngendree: matriceEngendree,
        perimetreLivre: perimetreLivre,
        barre: barre,
        modulesVoir: _modulesVoir,
        descriptions: {
          ..._descriptions,
          idEcranTarifsConsultation: (
            titre: libelleEcranTarifsConsultation,
            description: 'Le prix en vigueur de chaque type de consultation (généraliste, domicile, spécialités), choisi par « Nouvelle consultation » au lieu d’être saisi.'
          )
        });
  }

  /// L'identifiant de l'écran « Tarifs de consultation », son intitulé, l'écran dont il copie la lecture (« Consultations ») et celui du référentiel de prix (« Tarifs et prix »).
  static const idEcranTarifsConsultation = 'm2-tarifs-consultation';
  static const libelleEcranTarifsConsultation = 'Tarifs de consultation';

  /// « Validation Direction » devient « Validation de la paie » (Direction, 21/11/2026) : ruban, fil d'Ariane, recherche, hub et plan du site lisent ce libellé.
  static const idEcranValidationPaie = 'm11-validation';
  static const libelleEcranValidationPaie = 'Validation de la paie';

  /// « Tarifs des certificats & attestations » (Direction, 24/11/2026) : nom commun des certificats. `cfg-certificats` (maquette : « Certificats médicaux ») est l'écran des TARIFS ;
  /// `m1-pieces` garde « Certificats & attestations ». Écart voulu au manifeste engendré, appliqué par [adapterManifesteJson].
  static const idEcranTarifsCertificats = 'cfg-certificats';
  /// 08/12/2026 (Direction, doublon avec « Tarifs et prix ») : l'écran lit le registre des pièces délivrées, il s'appelle « Registre des certificats délivrés » ; l'identifiant ne change pas.
  static const libelleEcranTarifsCertificats = 'Registre des certificats délivrés';

  /// « Baseline 2025 » devient « Exercice de référence » (Direction, 26/11/2026) : l'année n'est plus écrite dans le libellé (elle vient du classeur importé) ; ruban, fil d'Ariane, recherche et plan du site lisent ce libellé.
  static const prefixeIdEcranReferenceFinanciere = 'm12-baseline';
  static const libelleEcranReferenceFinanciere = 'Exercice de référence';
  static const ecranModeleTarifsConsultation = 'm2-consultations';
  static const ecranPrixTarifsConsultation = 'cfg-tarifs';

  /// LES SPÉCIALITÉS (PRD P0-12) : une fiche de la collection `specialites` = une entrée du ruban (« Spécialités », rangée secondaire de M2, domaine Soins)
  /// et trois écrans génériques (consultation, agenda et file, statistiques), SANS une ligne de code par spécialité. Les droits de chaque écran sont ceux de
  /// son écran modèle ([specModelesDroits]) : un rôle qui n'a pas le module n'a pas la spécialité. Aucune fiche : la navigation est rendue telle quelle.
  DonneesNavigation avecSpecialites(Iterable<Map<String, Object?>> fiches) {
    final actives = [for (final f in fiches) if (f['statut'] != 'archive' && '${f['code'] ?? ''}'.isNotEmpty) f];
    if (actives.isEmpty) return this;
    // Le domaine où la rangée « Spécialités » se trouve au manifeste ADAPTÉ (le nouveau ruban depuis le 23/11/2026) ; à défaut, celui de la maquette.
    final domaineSpec = manifeste.rangees.where((r) => r.code == specModule && r.label == specRangeeLibelle).map((r) => r.domaine).firstOrNull ?? specDomaine;
    final ecrans = <EcranNav>[];
    final descriptions = {..._descriptions};
    final modeles = <String, String>{};
    for (final f in actives) {
      final code = '${f['code']}';
      final libelle = '${f['libelle'] ?? code}';
      for (final v in SpecVue.values) {
        final id = specIdEcran(code, v);
        final modele = manifeste.ecran(specModelesDroits[v]!);
        ecrans.add(EcranNav(
            id: id,
            label: v == SpecVue.hub ? libelle : '$libelle — ${v.libelle}',
            icone: v == SpecVue.hub ? '${f['icone'] ?? 'stethoscope'}' : ['clipboard-list', 'calendar-days', 'chart-column'][v.index - 1],
            module: specModule,
            moduleLabel: specRangeeLibelle,
            domaine: domaineSpec,
            hub: false,
            standalone: false,
            roles: modele?.roles));
        modeles[id] = specModelesDroits[v]!;
        descriptions[id] = (
          titre: v == SpecVue.hub ? libelle : '$libelle — ${v.libelle}',
          description: v == SpecVue.hub ? '${f['description'] ?? ''}' : '${v.libelle} de la spécialité ${libelle.toLowerCase()}.'
        );
      }
    }
    return DonneesNavigation(
        manifeste: manifeste.avecEcrans(
            ecrans: ecrans,
            domaine: domaineSpec,
            code: specModule,
            libelleRangee: specRangeeLibelle,
            icone: 'stethoscope',
            idsRangee: [for (final f in actives) specIdEcran('${f['code']}')]),
        matrice: matrice.avecDroitsDerives(modeles),
        parite: _parite,
        referenceRbac: referenceRbac,
        referenceModules: referenceModules,
        matriceEngendree: matriceEngendree,
        perimetreLivre: perimetreLivre,
        barre: barre,
        modulesVoir: _modulesVoir,
        descriptions: descriptions);
  }

  /// ADAPTATIONS DE NAVIGATION décidées par la Direction (20/11/2026), appliquées au manifeste de la maquette SANS le modifier (le manifeste et ses vecteurs
  /// restent ceux de la maquette : la parité continue de se vérifier contre eux) :
  ///  0. l'écran `m11-validation` s'appelle « Validation de la paie » (et non « Validation Direction ») ;
  ///  1. le domaine « Financier » s'appelle « Caisse » au ruban (« Finances » du 20/11 au 08/12/2026 ; étape 11 : « Compta » et « Assurance » en sortent) ;
  ///  2. « Importation de données » (IMP) n'est plus une rangée à vingt-six écrans du domaine Système : c'est UN LIEN du domaine Administration, qui ouvre la page
  ///     d'accueil du module (`hub-imp`) ; les écrans d'import restent atteignables depuis cette page.
  /// Idempotent : un manifeste déjà adapté ressort inchangé.
  static Map<String, Object?> adapterManifesteJson(Map<String, Object?> j, {String nomRubanServicesCliniques = nomRubanServicesCliniquesParDefaut}) {
    // 08/12/2026 : le ruban « Finances » s'appelle « Caisse » et ne garde que la facturation (étape 11 : « Compta » et « Assurance » en sortent).
    const ancien = 'Financier', nouveau = domaineRubanCaisse;
    Object? renomme(Object? v) => v == ancien ? nouveau : v;
    Map<String, Object?> copie(Object? m) => {...(m as Map).cast<String, Object?>()};
    final domaines = [
      for (final d in (j['domaines'] as List)) copie(d)..['nom'] = renomme((d as Map)['nom']),
    ];
    final modules = <Map<String, Object?>>[
      for (final m in (j['modules'] as List)) copie(m)..['domaine'] = renomme((m as Map)['domaine']),
    ];
    final ecrans = [
      for (final e in (j['ecrans'] as List))
        copie(e)
          ..['domaine'] = renomme((e as Map)['domaine'])
          ..['label'] = libellesEcransFusionnes.containsKey(e['id'])
              ? libellesEcransFusionnes[e['id']]
              : e['id'] == idEcranValidationPaie && e['label'] == 'Validation Direction'
              ? libelleEcranValidationPaie
              : e['id'] == idEcranTarifsCertificats && e['label'] == 'Certificats médicaux'
                  ? libelleEcranTarifsCertificats
                  : '${e['id']}'.startsWith(prefixeIdEcranReferenceFinanciere)
                      ? libelleEcranReferenceFinanciere
                      : e['label'],
    ];
    final i = modules.indexWhere((m) => m['code'] == 'IMP' && m['domaine'] == 'Système' && m['auRuban'] != false);
    if (i >= 0 && ecrans.any((e) => e['id'] == 'imp-accueil')) {
      // La rangée de Système RESTE au manifeste (la page d'accueil du module, le plan du site et la recherche la composent) mais n'est plus offerte au ruban.
      final imp = {...modules[i], 'auRuban': false};
      modules[i] = imp;
      final dernier = modules.lastIndexWhere((m) => m['domaine'] == 'Administration');
      final lien = <String, Object?>{
        'domaine': 'Administration',
        'code': 'IMP',
        'label': imp['label'],
        'icone': imp['icone'],
        'alias': true,
        'secondaire': false,
        'roles': imp['roles'],
        // `imp-accueil` (« Jeux d'import et historique des lots ») : l'entrée du module que les rôles autorisés VOIENT (le hub n'a pas de droit propre : il n'ouvrirait jamais le lien).
        'ecrans': ['imp-accueil'],
        'libellesEcrans': {'imp-accueil': 'Importation de données'},
        'libellesRuban': {'imp-accueil': 'Importation de données'},
      };
      modules.insert(dernier >= 0 ? dernier + 1 : modules.length, lien);
    }
    // 3. « Tarifs de consultation » (Direction, 21/11/2026) : un écran de plus à côté de « Consultations » (RDV, Visites & Consultations) et dans la « Configuration Clinique ». Ses droits de lecture
    //    sont dérivés (« Consultations » et « Tarifs et prix »), voir [avecTarifsConsultation]. Idempotent.
    final consult = ecrans.where((e) => e['id'] == ecranModeleTarifsConsultation).firstOrNull;
    if (consult != null && !ecrans.any((e) => e['id'] == idEcranTarifsConsultation)) {
      final prix = ecrans.where((e) => e['id'] == ecranPrixTarifsConsultation).firstOrNull;
      ecrans.add({
        ...consult,
        'id': idEcranTarifsConsultation,
        'label': libelleEcranTarifsConsultation,
        'icone': 'tag',
        'hub': false,
        'standalone': false,
        // Aucun rôle n'« ouvre » l'écran au manifeste : sinon l'union des rôles de « Consultations » et de « Tarifs et prix » ouvrirait AUSSI le module M2 (et CFG) en entier à un profil qui n'a que l'un des deux
        // (la DAF verrait « Registre des visites »). Sa visibilité vient seulement des droits dérivés de la matrice ([avecTarifsConsultation]).
        'roles': <String>[],
      });
      for (final m in modules) {
        final porteConsult = ((m['ecrans'] as List?) ?? const []).contains(ecranModeleTarifsConsultation);
        final portePrix = prix != null && m['domaine'] == prix['domaine'] && m['code'] == prix['module'] && m['label'] == prix['moduleLabel'];
        if (porteConsult || portePrix) m['ecrans'] = [...((m['ecrans'] as List?) ?? const []), idEcranTarifsConsultation];
      }
    }
    // 4. Nouveau ruban (nom : [nomRubanServicesCliniquesParDefaut], Direction, 23/11/2026) : Hospitalisation (M3), Maternité, Naissances & Décès (M4) et Laboratoire (M5) quittent le ruban « Soins » pour un ruban à part. Seul le
    //    RATTACHEMENT change (domaine des rangées et des écrans) : identifiants d'écrans, modules, rôles et collections restent ceux de la maquette, les droits aussi (ils se résolvent par écran).
    //    Idempotent : une fois déplacées, les rangées ne sont plus du domaine « Soins ».
    bool deplace(Object? domaine, Object? code, Object? label, {required bool alias, required bool secondaire}) =>
        domaine == domaineSourceServicesCliniques &&
        !alias &&
        (modulesServicesCliniques.contains(code) || (code == moduleRangeesServicesCliniques && secondaire && rangeesServicesCliniques.contains(label)));
    final deplacees = [
      for (final m in modules)
        if (deplace(m['domaine'], m['code'], m['label'], alias: m['alias'] == true, secondaire: m['secondaire'] == true)) m
    ];
    if (deplacees.isNotEmpty) {
      final libelles = {for (final m in deplacees) '${m['code']}|${m['label']}'};
      for (final m in deplacees) {
        m['domaine'] = nomRubanServicesCliniques;
      }
      for (final e in ecrans) {
        if (e['domaine'] == domaineSourceServicesCliniques && libelles.contains('${e['module']}|${e['moduleLabel']}')) e['domaine'] = nomRubanServicesCliniques;
      }
      if (!domaines.any((d) => d['nom'] == nomRubanServicesCliniques)) {
        final i = domaines.indexWhere((d) => d['nom'] == domaineSourceServicesCliniques);
        domaines.insert(i >= 0 ? i + 1 : domaines.length, {'nom': nomRubanServicesCliniques, 'icone': iconeRubanServicesCliniques});
      }
      // L'ORDRE du méga-menu est celui de la capture de la Direction : Spécialités, Médecine du travail, Hospitalisation, Maternité, Laboratoire.
      final ordre = [for (final m in modules) m['domaine'] == nomRubanServicesCliniques];
      final cibles = [for (final m in modules) if (m['domaine'] == nomRubanServicesCliniques) m];
      int rang(Map<String, Object?> m) {
        final i = [for (final l in rangeesServicesCliniques) l].indexOf('${m['label']}');
        if (m['code'] == moduleRangeesServicesCliniques && i >= 0) return i;
        return rangeesServicesCliniques.length + ['M3', 'M4', 'M5'].indexOf('${m['code']}');
      }
      cibles.sort((a, b) => rang(a).compareTo(rang(b)));
      var k = 0;
      for (var p = 0; p < modules.length; p++) {
        if (ordre[p]) modules[p] = cibles[k++];
      }
    }
    // 5. « Personnel de soins » (Direction, 24/11/2026, image 150) : « Prescripteurs & exécutants de soins » quitte le ruban Système (module M14, « Sécurité & Utilisateurs ») pour le ruban RH, dans une
    //    rangée secondaire du même module M14 (hub, droits et identifiants inchangés ; la fiche `m14-soignant-fiche` suit son écran modèle). Seuls le rattachement et le fil d'Ariane changent. Idempotent.
    final source = modules.indexWhere((m) => m['code'] == moduleSoignants && m['domaine'] != domaineRubanRh && m['alias'] != true && m['secondaire'] != true && ((m['ecrans'] as List?) ?? const []).contains(ecranSoignants));
    final dejaLa = modules.any((m) => m['code'] == moduleSoignants && m['domaine'] == domaineRubanRh && m['label'] == libelleRangeePersonnelSoins);
    if (source >= 0 && !dejaLa && domaines.any((d) => d['nom'] == domaineRubanRh)) {
      final m14 = modules[source];
      modules[source] = {...m14, 'ecrans': [for (final id in (m14['ecrans'] as List)) if (id != ecranSoignants) id]};
      final dernierRh = modules.lastIndexWhere((m) => m['domaine'] == domaineRubanRh && m['code'] == 'M10');
      modules.insert(dernierRh >= 0 ? dernierRh + 1 : modules.length, {
        'domaine': domaineRubanRh,
        'code': moduleSoignants,
        'label': libelleRangeePersonnelSoins,
        'icone': 'user-round-cog',
        'alias': false,
        'secondaire': true,
        'roles': m14['roles'],
        'ecrans': [ecranSoignants],
      });
      for (final e in ecrans) {
        if (e['id'] == ecranSoignants) {
          e['domaine'] = domaineRubanRh;
          e['moduleLabel'] = libelleRangeePersonnelSoins;
        }
      }
    }
    // 6. « Hospitalisés et lits » (Direction, 24/11/2026, images 153 et 154) : « Visites aux hospitalisés », « Sorties d'hospitalisation », « Sortie contre avis médical », « Plan des lits » et « Chambres & lits »
    //    quittent le ruban Hospitalisation (M3) pour le ruban ACCUEIL, dans une rangée secondaire du même module M3 (le hub M3 les garde : il compose le module entier). Seuls le rattachement et le fil
    //    d'Ariane changent : identifiants et droits d'écran restent ceux de la matrice. Un ruban paraît pour un rôle dès qu'une de ses rangées a un écran qu'il ouvre ; chaque lien suit le droit de
    //    SON écran (le rôle qui fait l'hospitalisation voit donc Accueil avec ces liens). Idempotent.
    final sourceM3 = modules.indexWhere((m) =>
        m['code'] == moduleHospitalises && m['domaine'] != domaineRubanAccueil && m['alias'] != true && m['secondaire'] != true && ((m['ecrans'] as List?) ?? const []).contains(ecransHospitalises.first));
    final dejaM3 = modules.any((m) => m['code'] == moduleHospitalises && m['domaine'] == domaineRubanAccueil && m['label'] == libelleRangeeHospitalises);
    if (sourceM3 >= 0 && !dejaM3 && domaines.any((d) => d['nom'] == domaineRubanAccueil)) {
      final m3 = modules[sourceM3];
      final presents = [for (final id in ecransHospitalises) if (((m3['ecrans'] as List?) ?? const []).contains(id)) id];
      modules[sourceM3] = {...m3, 'ecrans': [for (final id in (m3['ecrans'] as List)) if (!presents.contains(id)) id]};
      final dernierAccueil = modules.lastIndexWhere((m) => m['domaine'] == domaineRubanAccueil && m['alias'] != true);
      modules.insert(dernierAccueil >= 0 ? dernierAccueil + 1 : modules.length, {
        'domaine': domaineRubanAccueil,
        'code': moduleHospitalises,
        'label': libelleRangeeHospitalises,
        'icone': 'bed-double',
        'alias': false,
        'secondaire': true,
        'roles': m3['roles'],
        'ecrans': presents,
      });
      for (final e in ecrans) {
        if (presents.contains(e['id'])) {
          e['domaine'] = domaineRubanAccueil;
          e['moduleLabel'] = libelleRangeeHospitalises;
        }
      }
    }
    // 7. « Affectations et carrière » (Direction, 24/11/2026, module RH, lot 3) : une rangée secondaire du module M10 au ruban RH, juste après « Ressources humaines », qui porte « Affectation de
    //    poste ». L'écran copie l'entrée de son modèle (« Personnel ») : mêmes rôles au manifeste, droits dérivés par [ecransAjoutes]. Le hub M10 le compose avec le module. Idempotent.
    //    Module RH, lot 4 (24/11/2026) : la rangée porte aussi « Propositions à valider » et « Grille salariale » ([ecransRangeeAffectations]), chacun copié du même modèle.
    final modeleAff = ecrans.where((e) => e['id'] == ecranModeleAffectations).firstOrNull;
    final dejaAff = ecrans.any((e) => e['id'] == ecranAffectations);
    final m10 = modules.indexWhere((m) => m['code'] == 'M10' && m['domaine'] == domaineRubanRh && m['alias'] != true && m['secondaire'] != true);
    if (modeleAff != null && !dejaAff && m10 >= 0) {
      for (final id in ecransRangeeAffectations) {
        if (ecrans.any((e) => e['id'] == id)) continue;
        ecrans.add({
          ...modeleAff,
          'id': id,
          'label': _fichesAjoutees[id]!.label,
          'icone': _fichesAjoutees[id]!.icone,
          'moduleLabel': libelleRangeeAffectations,
          'hub': false,
          'standalone': false,
        });
      }
      modules.insert(m10 + 1, {
        'domaine': domaineRubanRh,
        'code': 'M10',
        'label': libelleRangeeAffectations,
        'icone': 'briefcase',
        'alias': false,
        'secondaire': true,
        'roles': modules[m10]['roles'],
        'ecrans': ecransRangeeAffectations,
      });
    }
    // 8. « Statistiques RH » au méga-menu « Pilotage & analyse » (Direction, 24/11/2026, module RH, lot 5b ; la rangée secondaire « Pilotage RH » est retirée le 26/11/2026) : l'écran copie l'entrée de son
    //    modèle (« Coût global de l'agent ») et n'est cité que par la rangée principale du module PIL, en dernier ; ses droits sont réservés au geste `rh_statistiques` ([ecransReservesAGeste]). Idempotent.
    final modeleStats = ecrans.where((e) => e['id'] == ecranModeleStatsRh).firstOrNull;
    final dejaStats = ecrans.any((e) => e['id'] == ecranStatsRh);
    final pil = modules.indexWhere((m) => m['code'] == 'PIL' && m['alias'] != true && m['secondaire'] != true);
    if (modeleStats != null && !dejaStats && pil >= 0) {
      ecrans.add({
        ...modeleStats,
        'id': ecranStatsRh,
        'label': _fichesAjoutees[ecranStatsRh]!.label,
        'icone': _fichesAjoutees[ecranStatsRh]!.icone,
        'moduleLabel': modules[pil]['label'],
        'hub': false,
        'standalone': false,
      });
    }
    if (pil >= 0 && ecrans.any((e) => e['id'] == ecranStatsRh)) {
      final l = [for (final x in (modules[pil]['ecrans'] as List? ?? const [])) '$x'];
      if (!l.contains(ecranStatsRh)) modules[pil] = {...modules[pil], 'ecrans': [...l, ecranStatsRh]};
    }
    // 9. « Catalogue de l'imagerie » dans la rangée d'Accueil « Tarification & information patient » (Direction, 01/12/2026), à la suite des tarifs et des certificats. L'écran existe déjà (Système,
    //    Configuration clinique) : la rangée d'Accueil n'en est qu'un LIEN, ses droits restent ceux de l'écran (un profil qui ne le voit pas ne le voit pas non plus ici). Idempotent.
    final tarif = modules.indexWhere((m) => m['domaine'] == domaineRubanAccueil && m['code'] == 'CFG' && m['alias'] == true);
    if (tarif >= 0 && ecrans.any((e) => e['id'] == 'cfg-imagerie-catalogue') && !((modules[tarif]['ecrans'] as List?) ?? const []).contains('cfg-imagerie-catalogue')) {
      final lib = {...(modules[tarif]['libellesEcrans'] as Map? ?? const {}).cast<String, Object?>(), 'cfg-imagerie-catalogue': 'Catalogue de l’imagerie'};
      modules[tarif] = {
        ...modules[tarif],
        'ecrans': [...((modules[tarif]['ecrans'] as List?) ?? const []), 'cfg-imagerie-catalogue'],
        'libellesEcrans': lib,
      };
    }
    // 10. TARIFICATION À L'ACCUEIL (Direction, 08/12/2026) : « Tarifs et prix », « Catalogue tarifaire », « Types de pièces certifiantes », « Tarifs des certificats & attestations », « Natures de
    //     facture » et « Tarifs de consultation » quittent « Configuration Clinique » (et « Tarifs de consultation » la rangée des consultations) pour la seule rangée d'Accueil « Tarification &
    //     information patient » : UNE entrée par écran, jamais deux. La rangée devient une rangée SECONDAIRE du module CFG (elle porte désormais ces écrans, comme « Hospitalisés et lits » porte
    //     ceux de M3) ; les fiches « acte / prestation » et « analyse » suivent « Tarifs et prix » ([adapterManifeste]). Identifiants et droits d'écran inchangés. Idempotent.
    final iTarif = modules.indexWhere((m) => m['domaine'] == domaineRubanAccueil && m['code'] == 'CFG' && m['label'] == libelleRangeeTarification);
    if (iTarif >= 0) {
      final presents = [for (final id in ecransTarificationAccueil) if (ecrans.any((e) => e['id'] == id)) id];
      for (var k = 0; k < modules.length; k++) {
        if (k == iTarif) continue;
        final l = [for (final x in ((modules[k]['ecrans'] as List?) ?? const [])) '$x'];
        if (l.any(presents.contains)) modules[k] = {...modules[k], 'ecrans': [for (final x in l) if (!presents.contains(x)) x]};
      }
      final avant = [for (final x in ((modules[iTarif]['ecrans'] as List?) ?? const [])) '$x'];
      modules[iTarif] = {
        ...modules[iTarif],
        'alias': false,
        'secondaire': true,
        'ecrans': [...presents, for (final x in avant) if (!presents.contains(x)) x],
        // Le libellé que le plan du site donnait à `cfg-certificats` dans cette rangée suit le libellé de l'écran (« Registre des certificats délivrés », 08/12/2026).
        'libellesEcrans': {...((modules[iTarif]['libellesEcrans'] as Map?) ?? const {}).cast<String, Object?>(), idEcranTarifsCertificats: libelleEcranTarifsCertificats},
      };
      for (final e in ecrans) {
        if (presents.contains(e['id'])) {
          e['domaine'] = domaineRubanAccueil;
          e['moduleLabel'] = libelleRangeeTarification;
        }
      }
    }
    // 10 bis. DOUBLONS RETIRÉS DE LA NAVIGATION (Direction, 08/12/2026, accord donné) : « Tarifs de consultation » et « Catalogue tarifaire » faisaient double emploi avec « Tarifs et
    //     prix » ; ils quittent toute rangée (ruban, pages d'accueil de module, plan du site) et la recherche ([ecransHorsNavigation]). Les écrans restent dans le code et au manifeste
    //     (leur adresse s'ouvre encore, droits inchangés) ; aucun lien du logiciel n'y menait. Retirer un identifiant de [ecransHorsNavigation] le remet. Idempotent.
    for (var k = 0; k < modules.length; k++) {
      final l = [for (final x in ((modules[k]['ecrans'] as List?) ?? const [])) '$x'];
      if (l.any(ecransHorsNavigation.contains)) modules[k] = {...modules[k], 'ecrans': [for (final x in l) if (!ecransHorsNavigation.contains(x)) x]};
    }
    // 10 bis bis. RD-N42 (Direction, nuit du 08 au 09/12/2026) : « Mon espace » et « Mon compte » quittent les RUBANS ; ils s'ouvrent par le menu du profil (avatar ou nom en haut
    //     à droite, `menus_barre.dart`). Les écrans restent au manifeste (droits, recherche et adresse inchangés). Retirer un identifiant de [ecransMenuProfil] le remet. Idempotent.
    for (var k = 0; k < modules.length; k++) {
      final l = [for (final x in ((modules[k]['ecrans'] as List?) ?? const [])) '$x'];
      if (l.any(ecransMenuProfil.contains)) modules[k] = {...modules[k], 'ecrans': [for (final x in l) if (!ecransMenuProfil.contains(x)) x]};
    }
    // 10 ter. COURRIERS ET AMBULANCES À L'ACCUEIL SEULEMENT (Direction, 08/12/2026 au soir) : « Courriers (départ / arrivée) » et « Répertoire des ambulances » quittent le méga-menu
    //     « Administration & Ambulance » ; la rangée d'Accueil « Courriers & orientation », qui n'en était qu'un ALIAS, devient une rangée SECONDAIRE du module M13 (comme
    //     « Tarification & information patient » pour CFG) : UNE entrée par écran, la page d'accueil du module les garde. « Interventions ambulance » reste à l'Administration.
    //     Identifiants et droits d'écran inchangés : un rôle de l'administration qui les ouvrait les ouvre par l'Accueil (le ruban suit le droit de chaque écran). Idempotent.
    final iCourriers = modules.indexWhere((m) => m['domaine'] == domaineRubanAccueil && m['code'] == moduleCourriersAccueil && m['label'] == libelleRangeeCourriersAccueil);
    if (iCourriers >= 0) {
      final presents = [for (final id in ecransCourriersAccueil) if (ecrans.any((e) => e['id'] == id)) id];
      for (var k = 0; k < modules.length; k++) {
        if (k == iCourriers) continue;
        final l = [for (final x in ((modules[k]['ecrans'] as List?) ?? const [])) '$x'];
        if (l.any(presents.contains)) modules[k] = {...modules[k], 'ecrans': [for (final x in l) if (!presents.contains(x)) x]};
      }
      final avant = [for (final x in ((modules[iCourriers]['ecrans'] as List?) ?? const [])) '$x'];
      modules[iCourriers] = {
        ...modules[iCourriers],
        'alias': false,
        'secondaire': true,
        'ecrans': [...presents, for (final x in avant) if (!presents.contains(x)) x],
      };
      for (final e in ecrans) {
        if (presents.contains(e['id'])) {
          e['domaine'] = domaineRubanAccueil;
          e['moduleLabel'] = libelleRangeeCourriersAccueil;
        }
      }
    }
    // 11. « Caisse », « Compta » et « Assurance » (Direction, 08/12/2026) : le ruban « Finances » devient « Caisse » (étape 1) et ne garde que « Facturation & Caisse » ; « MECeF — Facture
    //     normalisée » et « Comptabilité SYSCOHADA » passent au ruban « Compta », « Assurances & Créances » au ruban « Assurance ». Seul le RATTACHEMENT change (domaine des rangées et des
    //     écrans) : identifiants, modules, rôles et droits restent ceux de la maquette ; un ruban sans écran ouvert au rôle est absent. Idempotent.
    var precedent = domaineRubanCaisse;
    for (final (nom, icone, codes) in [(domaineRubanCompta, iconeRubanCompta, modulesRubanCompta), (domaineRubanAssurance, iconeRubanAssurance, modulesRubanAssurance)]) {
      var bouge = false;
      for (final m in modules) {
        if (m['domaine'] == domaineRubanCaisse && codes.contains(m['code'])) {
          m['domaine'] = nom;
          bouge = true;
        }
      }
      for (final e in ecrans) {
        if (e['domaine'] == domaineRubanCaisse && codes.contains(e['module'])) e['domaine'] = nom;
      }
      if (bouge && !domaines.any((d) => d['nom'] == nom)) {
        final i = domaines.indexWhere((d) => d['nom'] == precedent);
        domaines.insert(i >= 0 ? i + 1 : domaines.length, {'nom': nom, 'icone': icone});
      }
      if (domaines.any((d) => d['nom'] == nom)) precedent = nom;
    }
    // 11 bis. Ruban « Maternité » (Direction, 08/12/2026) : le méga-menu « Maternité, Naissances & Décès » (module M4, rangée principale et toute rangée du module) quitte le ruban
    //     [nomRubanServicesCliniques] pour un ruban à lui, placé juste après. Seul le RATTACHEMENT change : identifiants, module, rôles et droits inchangés ; un ruban sans écran
    //     ouvert au rôle est absent. Les écrans ajoutés au module (hospitalisation maternité, suites de couches, avortements, SAA, échographie) suivent leur modèle. Idempotent.
    var bougeMat = false;
    for (final m in modules) {
      if (modulesRubanMaternite.contains(m['code']) && m['domaine'] != domaineRubanMaternite && m['alias'] != true) {
        m['domaine'] = domaineRubanMaternite;
        bougeMat = true;
      }
    }
    for (final e in ecrans) {
      if (modulesRubanMaternite.contains(e['module']) && e['domaine'] != domaineRubanMaternite) e['domaine'] = domaineRubanMaternite;
    }
    if (bougeMat && !domaines.any((d) => d['nom'] == domaineRubanMaternite)) {
      final i = domaines.indexWhere((d) => d['nom'] == nomRubanServicesCliniques);
      domaines.insert(i >= 0 ? i + 1 : domaines.length, {'nom': domaineRubanMaternite, 'icone': iconeRubanMaternite});
    }
    // 11 ter. « Assurance du personnel » au ruban « Assurance » (Direction, 08/12/2026) : les écrans de l'assurance du personnel (module M10) quittent la rangée « Ressources humaines »
    //     du ruban RH pour une rangée SECONDAIRE du module M10 au ruban « Assurance », après « Assurances & Créances ». Une seule entrée par écran ; identifiants, module, rôles et
    //     droits inchangés (un ruban paraît pour un rôle dès qu'une de ses rangées a un écran qu'il ouvre). Les écrans ajoutés suivent leur modèle ([adapterManifeste]). Idempotent.
    final dejaAp = modules.any((m) => m['code'] == 'M10' && m['domaine'] == domaineRubanAssurance && m['label'] == libelleRangeeAssurancePersonnel);
    final presentsAp = [for (final id in ecransAssurancePersonnelMaquette) if (ecrans.any((e) => e['id'] == id)) id];
    if (!dejaAp && presentsAp.isNotEmpty) {
      final iM10 = modules.indexWhere((m) => m['code'] == 'M10' && m['alias'] != true && ((m['ecrans'] as List?) ?? const []).any(presentsAp.contains));
      if (iM10 >= 0) {
        final source = modules[iM10];
        modules[iM10] = {...source, 'ecrans': [for (final x in (source['ecrans'] as List)) if (!presentsAp.contains(x)) x]};
        if (!domaines.any((d) => d['nom'] == domaineRubanAssurance)) {
          final i = domaines.indexWhere((d) => d['nom'] == domaineRubanCompta);
          domaines.insert(i >= 0 ? i + 1 : domaines.length, {'nom': domaineRubanAssurance, 'icone': iconeRubanAssurance});
        }
        final dernier = modules.lastIndexWhere((m) => m['domaine'] == domaineRubanAssurance);
        modules.insert(dernier >= 0 ? dernier + 1 : modules.length, {
          'domaine': domaineRubanAssurance,
          'code': 'M10',
          'label': libelleRangeeAssurancePersonnel,
          'icone': iconeRangeeAssurancePersonnel,
          'alias': false,
          'secondaire': true,
          'roles': source['roles'],
          'ecrans': presentsAp,
        });
        for (final e in ecrans) {
          if (presentsAp.contains(e['id'])) {
            e['domaine'] = domaineRubanAssurance;
            e['moduleLabel'] = libelleRangeeAssurancePersonnel;
          }
        }
      }
    }
    // 11 quater. « Dotations & action sociale » (analyse des Dotations, 08/12/2026) : « Fonds & donateurs » et « Dons & gratuités », écrans de la cible sans équivalent à la maquette,
    //     dans une rangée SECONDAIRE du module M8 [libelleRangeeDotations], au ruban [domaineRubanDotations]. Depuis le 08/12/2026 au soir (Direction), ce ruban est « Assurance » :
    //     la rangée y est le TROISIÈME méga-menu, après « Assurances & Créances » et « Assurance du personnel » (11 ter) ; plus de ruban « Dotations ». Les droits sont DÉRIVÉS de
    //     leurs modèles ([ecransAjoutesDroitsComposes]) ; un ruban sans écran ouvert au rôle est absent. Le module M8 fermé les ferme aussi. Idempotent.
    final modeleDot = ecrans.where((e) => e['id'] == 'm8-recettes').firstOrNull;
    if (modeleDot != null && !ecrans.any((e) => ecransRangeeDotations.contains(e['id']))) {
      if (!domaines.any((d) => d['nom'] == domaineRubanDotations)) {
        var i = domaines.indexWhere((d) => d['nom'] == domaineRubanAssurance);
        if (i < 0) i = domaines.indexWhere((d) => d['nom'] == domaineRubanCaisse);
        domaines.insert(i >= 0 ? i + 1 : domaines.length, {'nom': domaineRubanDotations, 'icone': iconeRubanDotations});
      }
      final roles = <String>{
        for (final e in ecrans)
          if (ecransAjoutesDroitsComposes[ecranDotationsFonds]!.droits.contains(e['id']) || ecransAjoutesDroitsComposes[ecranDonsGratuites]!.droits.contains(e['id']))
            for (final r in ((e['roles'] as List?) ?? const [])) '$r'
      }.toList();
      final dernier = modules.lastIndexWhere((m) => m['domaine'] == domaineRubanDotations);
      final apresAssurance = modules.lastIndexWhere((m) => m['domaine'] == domaineRubanAssurance);
      modules.insert(dernier >= 0 ? dernier + 1 : (apresAssurance >= 0 ? apresAssurance + 1 : modules.length), {
        'domaine': domaineRubanDotations,
        'code': 'M8',
        'label': libelleRangeeDotations,
        'icone': iconeRangeeDotations,
        'alias': false,
        'secondaire': true,
        'roles': roles,
        'ecrans': ecransRangeeDotations,
      });
      for (final id in ecransRangeeDotations) {
        ecrans.add({
          ...modeleDot,
          'id': id,
          'label': _fichesAjoutees[id]!.label,
          'icone': _fichesAjoutees[id]!.icone,
          'domaine': domaineRubanDotations,
          'moduleLabel': libelleRangeeDotations,
          'roles': roles,
        });
      }
    }
    // 11 quinquies. « Statistiques des dotations & action sociale » (Direction, 08/12/2026 au soir) : au méga-menu « Pilotage & analyse » du ruban Pilotage, après « Statistiques RH »
    //     (à défaut en dernier). L'entrée copie celle de « Fonds & donateurs » (module M8 : la fermeture du module la ferme aussi) ; droits dérivés de « Fonds & donateurs » ou de
    //     « Dons & gratuités » ([ecransAjoutesDroitsComposes]). Idempotent.
    final modeleStatDot = ecrans.where((e) => e['id'] == ecranDotationsFonds).firstOrNull;
    final iPil = modules.indexWhere((m) => m['code'] == 'PIL' && m['alias'] != true && m['secondaire'] != true);
    if (modeleStatDot != null && iPil >= 0 && !ecrans.any((e) => e['id'] == ecranStatsDotations)) {
      ecrans.add({
        ...modeleStatDot,
        'id': ecranStatsDotations,
        'label': _fichesAjoutees[ecranStatsDotations]!.label,
        'icone': _fichesAjoutees[ecranStatsDotations]!.icone,
        'domaine': modules[iPil]['domaine'],
        'moduleLabel': modules[iPil]['label'],
        'hub': false,
        'standalone': false,
      });
      final l = [for (final x in (modules[iPil]['ecrans'] as List? ?? const [])) '$x'];
      final apres = l.indexOf(ecranStatsRh);
      modules[iPil] = {
        ...modules[iPil],
        'ecrans': apres >= 0 ? [...l.sublist(0, apres + 1), ecranStatsDotations, ...l.sublist(apres + 1)] : [...l, ecranStatsDotations],
      };
    }
    // 11 sexies. RETOUCHES DES RUBANS (Direction, 08/12/2026, nuit) : seul le RATTACHEMENT change (domaine, libellé de rangée, fil d'Ariane) ; identifiants, modules et droits
    //     d'écran inchangés ; un ruban paraît pour un rôle dès qu'un de ses écrans lui est ouvert. Idempotent.
    //     a) le ruban « Relais en ligne » disparaît : son méga-menu passe au ruban « Poste mère », juste après « Liaison avec le relais » (un écran présent dans les deux reste
    //        dans « Liaison avec le relais », [ecransRelaisEnDouble]) ;
    final iLiaison = modules.indexWhere((m) => m['domaine'] == domaineRubanPosteMere && m['label'] == libelleRangeeLiaisonRelais);
    final relais = [for (final m in modules) if (m['domaine'] == domaineRubanRelais) m];
    if (iLiaison >= 0 && relais.isNotEmpty) {
      final liaison = {for (final x in ((modules[iLiaison]['ecrans'] as List?) ?? const [])) '$x'};
      modules.removeWhere((m) => m['domaine'] == domaineRubanRelais);
      final ou = modules.indexWhere((m) => m['domaine'] == domaineRubanPosteMere && m['label'] == libelleRangeeLiaisonRelais);
      modules.insertAll(ou + 1, [
        for (final m in relais)
          {...m, 'domaine': domaineRubanPosteMere, 'ecrans': [for (final x in ((m['ecrans'] as List?) ?? const [])) if (!liaison.contains('$x')) x]}
      ]);
      for (final e in ecrans) {
        if (e['domaine'] == domaineRubanRelais) e['domaine'] = domaineRubanPosteMere;
      }
      domaines.removeWhere((d) => d['nom'] == domaineRubanRelais);
    }
    //     b) le ruban « Hospitalisation » est coupé en deux méga-menus : « Hospitalisation & surveillance » (la rangée principale de M3, renommée) et « Bloc opératoire & anesthésie »
    //        (rangée SECONDAIRE de M3, [ecransBlocAnesthesie] ; la programmation et le dossier opératoire, écrans ajoutés, suivent la consultation pré-anesthésique) ;
    final iM3 = modules.indexWhere((m) => m['code'] == moduleHospitalises && m['domaine'] == nomRubanServicesCliniques && m['alias'] != true && m['secondaire'] != true);
    if (iM3 >= 0 && !modules.any((m) => m['code'] == moduleHospitalises && m['label'] == libelleRangeeBlocAnesthesie)) {
      final ancien = '${modules[iM3]['label']}';
      final l = [for (final x in ((modules[iM3]['ecrans'] as List?) ?? const [])) '$x'];
      final bloc = [for (final x in l) if (ecransBlocAnesthesie.contains(x)) x];
      modules[iM3] = {...modules[iM3], 'label': libelleRangeeHospitalisationSurveillance, 'ecrans': [for (final x in l) if (!bloc.contains(x)) x]};
      modules.insert(iM3 + 1, {
        'domaine': nomRubanServicesCliniques,
        'code': moduleHospitalises,
        'label': libelleRangeeBlocAnesthesie,
        'icone': 'scissors',
        'alias': false,
        'secondaire': true,
        'roles': modules[iM3]['roles'],
        'ecrans': bloc,
      });
      for (final e in ecrans) {
        if (e['module'] != moduleHospitalises || e['moduleLabel'] != ancien) continue;
        e['moduleLabel'] = bloc.contains(e['id']) ? libelleRangeeBlocAnesthesie : libelleRangeeHospitalisationSurveillance;
      }
    }
    //     d) A ter (Direction, 08/12/2026, nuit) : le ruban « Maternité » en deux méga-menus, « Suivi & soins » (rangée principale de M4, renommée) et « Registres & comptes
    //        rendus » (rangée SECONDAIRE de M4) ; le ruban « Caisse » en deux, « Facturation » (rangée principale de M8, renommée) et « Encaissements & caisse » (secondaire).
    //        Les écrans ajoutés se rangent ensuite dans la rangée de leur écran de rangement ([adapterManifeste]).
    for (final (code, domaineCible, principale, secondaire, ecransPrincipale, ecransSecondaire, icone) in [
      (modulesRubanMaternite.first, domaineRubanMaternite, libelleRangeeMatSuivi, libelleRangeeMatRegistres, ecransMatSuivi, ecransMatRegistres, 'book-open'),
      ('M8', domaineRubanCaisse, libelleRangeeCaisseFacturation, libelleRangeeCaisseEncaissements, ecransCaisseFacturation, ecransCaisseEncaissements, 'coins'),
    ]) {
      final i = modules.indexWhere((m) => m['code'] == code && m['domaine'] == domaineCible && m['alias'] != true && m['secondaire'] != true);
      if (i < 0 || modules.any((m) => m['code'] == code && m['label'] == secondaire)) continue;
      final ancien = '${modules[i]['label']}';
      final l = [for (final x in ((modules[i]['ecrans'] as List?) ?? const [])) '$x'];
      final p = [for (final id in ecransPrincipale) if (l.contains(id)) id, for (final x in l) if (!ecransPrincipale.contains(x) && !ecransSecondaire.contains(x)) x];
      final s = [for (final id in ecransSecondaire) if (l.contains(id)) id];
      modules[i] = {...modules[i], 'label': principale, 'ecrans': p};
      modules.insert(i + 1, {'domaine': domaineCible, 'code': code, 'label': secondaire, 'icone': icone, 'alias': false, 'secondaire': true, 'roles': modules[i]['roles'], 'ecrans': s});
      for (final e in ecrans) {
        if (e['module'] != code || e['moduleLabel'] != ancien) continue;
        e['moduleLabel'] = s.contains(e['id']) ? secondaire : principale;
      }
    }
    //     c) nouveau ruban « Examens », juste après « Soins » : « Imagerie médicale » et « Laboratoire » (banque de sang et donneurs compris) quittent « Soins ».
    var bougeExamens = false;
    for (final m in modules) {
      if (m['domaine'] == domaineSourceServicesCliniques && m['alias'] != true && rangeesRubanExamens.contains('${m['code']}|${m['label']}')) {
        m['domaine'] = domaineRubanExamens;
        bougeExamens = true;
      }
    }
    for (final e in ecrans) {
      if (e['domaine'] == domaineSourceServicesCliniques && rangeesRubanExamens.contains('${e['module']}|${e['moduleLabel']}')) e['domaine'] = domaineRubanExamens;
    }
    if (bougeExamens && !domaines.any((d) => d['nom'] == domaineRubanExamens)) {
      final i = domaines.indexWhere((d) => d['nom'] == domaineSourceServicesCliniques);
      domaines.insert(i >= 0 ? i + 1 : domaines.length, {'nom': domaineRubanExamens, 'icone': iconeRubanExamens});
    }
    // 11 septies. LA RÉORGANISATION DES RUBANS PAR PARCOURS (Direction, 08/12/2026, nuit, ARBITRÉE : `docs/prd/PROPOSITION-RUBANS-PARCOURS-2026-12-08.md`, qui fait foi pour la
    //     navigation) : [planRubans] fixe, ruban par ruban, l'ordre des méga-menus et l'ordre des écrans. Elle vient EN DERNIER (les étapes précédentes restent : elles font les
    //     déplacements ; celle-ci fixe l'ordre et coupe ou renomme les rangées). Règles : un écran placé par le plan dans une rangée NON alias quitte toute autre rangée non alias ;
    //     un écran existant que le plan ne place pas reste à la FIN de sa rangée actuelle (jamais retiré) ; un écran du plan qui n'existe pas encore n'y est pas écrit (aucune
    //     entrée fantôme : le plan ne cite que des identifiants réels) ; une rangée vidée par le plan disparaît ; les rangées d'un ruban que le plan ne cite pas restent après.
    //     Identifiants, modules et droits inchangés. Idempotent.
    final placesNonAlias = <String>{};
    for (final (_, rangeesPlan) in planRubans) {
      for (final p in rangeesPlan) {
        final existante = modules.where((m) => m['code'] == p.code && (m['label'] == p.label || (p.ancien != null && m['label'] == p.ancien))).firstOrNull;
        if (existante?['alias'] != true) placesNonAlias.addAll(p.ecrans);
      }
    }
    final toutesPlanifiees = <Map<String, Object?>>{};
    final planifieesParDomaine = <String, List<Map<String, Object?>>>{};
    final canoniques = {for (final m in modules) if (m['alias'] != true && m['secondaire'] != true) '${m['code']}': m['roles']};
    for (final (domainePlan, rangeesPlan) in planRubans) {
      // Le ruban Hospitalisation suit son nom réglé ([nomRubanServicesCliniques]).
      final domaine = domainePlan == nomRubanServicesCliniquesParDefaut ? nomRubanServicesCliniques : domainePlan;
      final planifiees = <Map<String, Object?>>[];
      for (final p in rangeesPlan) {
        final i = modules.indexWhere((m) => m['code'] == p.code && (m['label'] == p.label || (p.ancien != null && m['label'] == p.ancien)));
        final avant = i < 0 ? const <String>[] : [for (final x in ((modules[i]['ecrans'] as List?) ?? const [])) '$x'];
        final alias = i >= 0 && modules[i]['alias'] == true;
        final restes = [for (final x in avant) if (!p.ecrans.contains(x) && (alias || !placesNonAlias.contains(x))) x];
        final r = <String, Object?>{
          if (i >= 0) ...modules[i] else ...{'alias': false, 'secondaire': true, 'icone': p.icone, 'roles': canoniques[p.code]},
          'domaine': domaine,
          'code': p.code,
          'label': p.label,
          'ecrans': [...p.ecrans, ...restes],
        };
        if (i >= 0) modules.removeAt(i);
        planifiees.add(r);
        if (!alias) {
          for (final e in ecrans) {
            if (p.ecrans.contains(e['id'])) {
              e['domaine'] = domaine;
              e['moduleLabel'] = p.label;
            }
          }
        }
      }
      planifieesParDomaine[domaine] = planifiees;
      toutesPlanifiees.addAll(planifiees);
    }
    // Les écrans placés par le plan quittent les autres rangées non alias ; une rangée vidée par le plan disparaît.
    for (var k = modules.length - 1; k >= 0; k--) {
      if (modules[k]['alias'] == true || toutesPlanifiees.contains(modules[k])) continue;
      final l = [for (final x in ((modules[k]['ecrans'] as List?) ?? const [])) '$x'];
      if (!l.any(placesNonAlias.contains)) continue;
      final reste = [for (final x in l) if (!placesNonAlias.contains(x)) x];
      if (reste.isEmpty) {
        modules.removeAt(k);
      } else {
        modules[k] = {...modules[k], 'ecrans': reste};
      }
    }
    // L'ordre final, STABLE (idempotent) : ruban par ruban dans l'ordre des domaines, d'abord les méga-menus du plan, puis les autres rangées du ruban dans leur ordre.
    if (planifieesParDomaine.isNotEmpty) {
      final nomsDomaines = [for (final d in domaines) '${d['nom']}'];
      final ordonnes = <Map<String, Object?>>[
        for (final nom in nomsDomaines) ...[
          ...?planifieesParDomaine[nom],
          for (final m in modules) if (m['domaine'] == nom) m,
        ],
        for (final m in modules) if (!nomsDomaines.contains(m['domaine'])) m,
      ];
      modules
        ..clear()
        ..addAll(ordonnes);
    }
    // 12. Les raccourcis permanents « Patients », « Consultations », « Pharmacie » et « Facturation » quittent le ruban (Direction, 08/12/2026) : chacun ouvrait la page d'accueil d'un module
    //     que le ruban porte déjà (Accueil, Soins, Logistique, Caisse). Retrait de l'AFFICHAGE : le manifeste de la maquette les garde ; retirer un code de [raccourcisRetires] le rétablit.
    final raccourcis = [
      for (final r in ((j['raccourcis'] as List?) ?? const []))
        if (!raccourcisRetires.contains('${(r as Map)['code']}')) r
    ];
    return {...j, 'domaines': domaines, 'modules': modules, 'ecrans': ecrans, 'raccourcis': raccourcis};
  }

  /// Tarification à l'Accueil (Direction, 08/12/2026) : les écrans de la rangée d'Accueil « Tarification & information patient », dans l'ordre du ruban (les fiches acte et analyse se rangent
  /// d'elles-mêmes après « Tarifs et prix »). Un écran cité ici n'a plus d'autre entrée au ruban.
  /// 08/12/2026 au soir (Direction) : « Catalogue de l'imagerie » quitte aussi « Configuration Clinique » (ruban Système) ; il ne reste qu'à l'Accueil, dans cette rangée.
  static const ecransTarificationAccueil = ['cfg-tarifs', 'cfg-types-piece', idEcranTarifsCertificats, 'cfg-natures-facture', ecranCatalogueImagerie];
  static const ecranCatalogueImagerie = 'cfg-imagerie-catalogue';

  /// Les écrans retirés de la NAVIGATION (ruban, pages d'accueil, plan du site, recherche) mais gardés au manifeste et dans le code (Direction, 08/12/2026 : doublons de « Tarifs et prix »).
  static const Set<String> ecransHorsNavigation = {'cfg-catalogue', idEcranTarifsConsultation};

  /// Les écrans ouverts par le MENU DU PROFIL et non par le ruban (RD-N42, Direction, nuit du 08 au 09/12/2026) : « Mon espace », « Mon compte ».
  static const Set<String> ecransMenuProfil = {'m10-mes', 'cfg-compte'};
  static const libelleRangeeTarification = 'Tarification & information patient';

  /// Retouches des rubans (Direction, 08/12/2026, nuit) : un SEUL réglage de noms, lu ici.
  static const domaineRubanPosteMere = 'Poste mère';
  static const domaineRubanRelais = 'Relais en ligne';
  static const libelleRangeeLiaisonRelais = 'Liaison avec le relais';
  static const libelleRangeeHospitalisationSurveillance = 'Hospitalisation & surveillance';
  static const libelleRangeeBlocAnesthesie = 'Bloc opératoire & anesthésie';

  /// Les écrans de la maquette qui forment « Bloc opératoire & anesthésie » (la programmation du bloc et le dossier opératoire s'y rangent d'eux-mêmes, avec la CPA).
  static const ecransBlocAnesthesie = ['m3-cpa', 'm3-bloc-cro', 'm3-cr-anesthesie', 'm3-bloc-checklist'];
  static const domaineRubanExamens = 'Examens';
  static const iconeRubanExamens = 'microscope';

  /// A ter (Direction, 08/12/2026, nuit) : les deux méga-menus de « Maternité » et de « Caisse », écrans de la maquette dans l'ordre du ruban (les écrans ajoutés se rangent
  /// après leur écran de rangement, [_fichesAjoutees]).
  static const libelleRangeeMatSuivi = 'Suivi & soins';
  static const libelleRangeeMatRegistres = 'Registres & comptes rendus';
  static const ecransMatSuivi = [
    'm4-dossier-obstetrical', 'm4-maternite', 'm4-cpn', 'm4-ptme', 'm4-planification', 'm4-partogramme', 'm4-accouchements', 'm4-dossier-bebe', 'm4-cpon', 'm4-soins-curatifs'
  ];
  static const ecransMatRegistres = ['m4-sonu', 'm4-naissances', 'm4-deces', 'm4-comptes-rendus'];
  static const libelleRangeeCaisseFacturation = 'Facturation';
  static const libelleRangeeCaisseEncaissements = 'Encaissements & caisse';
  static const ecransCaisseFacturation = ['m8-dashboard', 'm8-facturation', 'm8-factures', 'm8-proforma', 'm8-facture-avoir'];
  static const ecransCaisseEncaissements = ['m8-paiements', 'm8-reliquats', 'm8-remboursements', 'm8-caisse', 'm8-operations', 'm8-recettes'];

  /// AUCUN « ARCHIVER » SUR LES ÉCRANS DU MÉGA-MENU « ENCAISSEMENTS & CAISSE » du ruban « Caisse » (utilisateur, 11/12/2026) : une pièce de caisse se corrige par un avoir, un
  /// bon de retour ou une contre-passation, jamais en la retirant de la vue. L'ensemble est LU du plan des rubans (une source) ; les onglets fusionnés dans l'un de ses écrans
  /// (« Bons de retour » de « Remboursements & annulations ») en font partie. La commande est ABSENTE, jamais grisée (tableaux, fiches, sélection en lot).
  static final Set<String> ecransSansArchivage = () {
    final ecrans = <String>{
      for (final (_, rangees) in planRubans)
        for (final r in rangees)
          if (r.label == libelleRangeeCaisseEncaissements) ...r.ecrans
    };
    return {...ecrans, for (final e in ecransFusionnesEnOnglets.entries) if (ecrans.contains(e.value)) e.key};
  }();

  /// Vrai si l'écran [ecranId] ne propose jamais « Archiver » ([ecransSansArchivage]).
  static bool archivageFerme(String? ecranId) => ecranId != null && ecransSansArchivage.contains(ecranId);

  /// Le libellé VISIBLE d'un ruban quand il diffère de son nom technique (A ter, 08/12/2026, nuit) : « Poste mère » s'affiche « Réseau & Poste » ; le nom technique (domaines
  /// réservés à la mère, droits, manifeste) ne change pas.
  static const Map<String, String> libellesRubans = {domaineRubanPosteMere: 'Réseau & Poste'};
  static String libelleRuban(String nom) => libellesRubans[nom] ?? nom;

  /// LE PLAN DES RUBANS (Direction, 08/12/2026, nuit, ARBITRÉ) : `docs/prd/PROPOSITION-RUBANS-PARCOURS-2026-12-08.md`, ruban par ruban (nom technique), méga-menu par méga-menu
  /// (module, libellé, ancien libellé quand la rangée est renommée, icône d'une rangée créée), écran par écran (identifiants RÉELS seulement : les écrans (N) et (P) non encore
  /// créés n'y sont pas, leur place reste vide). Appliqué par l'étape 11 septies de [adapterManifesteJson].
  static const List<(String, List<({String code, String label, String? ancien, String icone, List<String> ecrans})>)> planRubans = [
    ('Accueil', [
      // « Accueil du jour » (Direction, 08/12/2026, nuit, arbitré) : en TÊTE du ruban ; il n'existe que par ses deux écrans (lot 1).
      (code: 'M2', label: libelleRangeeAccueilDuJour, ancien: null, icone: 'users', ecrans: [ecranVenuesJour, ecranTriArrivee]),
      (code: 'M1', label: 'Patients & constantes', ancien: null, icone: 'users', ecrans: ['m1-patients', 'm1-externe', 'm1-constantes']),
      (code: 'M2', label: 'RDV, Visites & Consultations', ancien: null, icone: 'calendar', ecrans: [
        'm2-registre-appels', 'm2-agenda', 'm2-rendezvous', 'm2-file-attente', 'm2-affichage', 'm2-file-cabinet', 'm2-agenda-medecin', 'm2-consultations', 'm2-domicile'
      ]),
      (code: 'M3', label: libelleRangeeHospitalises, ancien: null, icone: 'bed-double', ecrans: ['m3-plan-lits', 'm3-chambres', 'm3-visites-patients', 'm3-sorties', 'm3-sortie-avis-medical']),
      (code: 'M13', label: libelleRangeeCourriersAccueil, ancien: null, icone: 'mail', ecrans: ['m13-courriers', 'm13-repertoire-ambulances']),
      (code: 'CFG', label: libelleRangeeTarification, ancien: null, icone: 'tag', ecrans: [
        'cfg-tarifs', 'cfg-acte-fiche', 'cfg-analyse-fiche', 'cfg-imagerie-catalogue', 'cfg-natures-facture', 'cfg-types-piece', 'cfg-certificats'
      ]),
    ]),
    ('Soins', [
      (code: 'M1', label: 'Patients & Dossier médical', ancien: null, icone: 'folder-heart', ecrans: [
        'm1-patients', 'm1-patient-profil', 'm1-externe', 'm1-constantes', 'm1-antecedents', 'm1-elements-medicaux', 'm1-reference', 'm1-contre-reference', 'm1-pieces',
        'm1-piece-fiche', 'm1-documents', 'm1-numerisation'
      ]),
      (code: 'M2', label: 'Consultations & prescriptions', ancien: null, icone: 'stethoscope', ecrans: ['m2-dossiers-consultation', 'm2-consultation-fiche', 'm2-ordonnances', 'm2-salle-soins', 'm2-pathologies']),
      // « Urgences & santé publique » (Direction, 08/12/2026, nuit, arbitré) : il n'existe que par ses quatre écrans (suite du lot 1).
      (code: 'M2', label: libelleRangeeUrgencesSantePublique, ancien: null, icone: 'siren', ecrans: [ecranUrgences, ecranMaladiesDeclaration, ecranVaccinations, ecranMaladiesChroniques]),
      (code: 'M2', label: 'Spécialités', ancien: null, icone: 'stethoscope', ecrans: ['m2-specialites']),
      (code: 'M2', label: 'Médecine du travail', ancien: null, icone: 'hard-hat', ecrans: ['m2-mdt-conventions', 'm2-mdt-entreprises', 'm2-mdt-visites']),
    ]),
    ('Examens', [
      (code: 'M5', label: 'Laboratoire', ancien: null, icone: 'flask-conical', ecrans: [
        'm5-demandes', 'm5-demandes-hospitalisation', 'm5-demandes-maternite', 'm5-prelevement', ecranSousTraitance, ecranControleQualite, 'm5-resultats', 'm5-resultat-fiche',
        'm5-resultats-comparatif',
        'm5-impression-resultats', 'm5-banque-sang', 'm5-donneurs', 'm5-reactifs', 'm5-catalogue', 'm5-unites', 'm5-valeurs-reference', 'm5-stats', 'm5-reactifs-stats'
      ]),
      (code: 'M2', label: 'Imagerie médicale', ancien: null, icone: 'scan-line', ecrans: [
        'm2-imagerie-demandes', 'm2-dashboard-imagerie', 'm2-imagerie', 'm2-imagerie-radiographie', 'm2-imagerie-mammographie', 'm2-imagerie-scanner', 'm2-imagerie-irm',
        ecranComptesRendusImagerie, 'm2-echographie-galerie'
      ]),
    ]),
    ('Hospitalisation', [
      (code: 'M3', label: libelleRangeeHospitalisationSurveillance, ancien: null, icone: 'bed', ecrans: [
        // RD-N42 (Direction, nuit du 08 au 09/12/2026) : « Mon service » en TÊTE, « Mise en observation » juste après les admissions.
        ecranPosteSoins, 'm3-admissions', 'm3-observation', ecranTransmissions, 'm3-feuille-temperature', 'm3-surveillance', ecranEvaluationsInfirmieres, 'm3-glasgow',
        ecranBilanHydrique, 'm3-soins', 'm3-administrations', 'm3-bons-pansements', 'm3-demande-examen', 'm3-transfusion', ecranTransfertsServices, 'm3-rapport'
      ]),
      (code: 'M3', label: libelleRangeeBlocAnesthesie, ancien: null, icone: 'scissors', ecrans: [
        'm3-cpa', ecranBlocProgrammation, 'm3-bloc-checklist', 'm3-cr-anesthesie', 'm3-bloc-cro', ecranBlocDossier
      ]),
    ]),
    ('Maternité', [
      (code: 'M4', label: libelleRangeeMatSuivi, ancien: null, icone: 'baby', ecrans: [
        'm4-dossier-obstetrical', 'm4-maternite', 'm4-cpn', ecranMatEchographie, 'm4-ptme', ecranMatHospitalisation, ecranSalleNaissance, 'm4-partogramme', 'm4-accouchements',
        'm4-dossier-bebe', ecranVaccinationNouveauNe, ecranMatSuitesCouches, 'm4-cpon', 'm4-planification', 'm4-soins-curatifs'
      ]),
      (code: 'M4', label: libelleRangeeMatRegistres, ancien: null, icone: 'book-open', ecrans: ['m4-naissances', 'm4-deces', 'm4-sonu', ecranMatAvortements, ecranMatSaa, 'm4-comptes-rendus']),
    ]),
    ('Logistique', [
      (code: 'M7', label: 'Achats & Fournisseurs', ancien: null, icone: 'truck', ecrans: [
        'm7-besoins', 'm7-commandes', 'm7-livraisons', 'm7-receptions', 'm7-pv-reception-consommables', 'm7-pv-reception-reactifs', 'm7-ecarts', ecranRetoursFournisseurs,
        'm7-factures-fournisseurs', 'm7-facture-fournisseur-fiche', 'm7-fournisseurs', 'm7-fournisseur-fiche'
      ]),
      (code: 'M6', label: 'Pharmacie & Stocks', ancien: null, icone: 'pill', ecrans: [
        'm6-dashboard', 'm6-stock-gros', 'm6-transferts', 'm6-mouvements', 'm6-stock-detail', ecranDemandesServices, 'm6-pharmacie-interne', 'm6-pharmacie-externe',
        'm6-dispensation', ecranKitsUrgence, 'm6-lots', ecranRappelsLots, 'm6-alertes', 'm6-inventaire', 'm6-pertes', 'm6-etiquetage', 'm6-point-ventes', 'm6-point-stock',
        'm6-produits', 'm6-produit-fiche', 'm6-import-grand-stock'
      ]),
      (code: 'M10', label: libelleRangeeHygiene, ancien: null, icone: 'trash-2', ecrans: [ecranDechetsBiomedicaux]),
    ]),
    ('Caisse', [
      (code: 'M8', label: libelleRangeeCaisseFacturation, ancien: null, icone: 'receipt', ecrans: [
        'm8-dashboard', 'm8-facturation', 'm8-factures', 'm8-facture-fiche', 'm8-proforma', ecranFacturesTiers, ecranPrisesEnChargePersonnel, 'm8-facture-avoir'
      ]),
      (code: 'M8', label: libelleRangeeCaisseEncaissements, ancien: null, icone: 'coins', ecrans: [
        // « Bons de retour et remboursements » est un onglet de « Remboursements & annulations » (nuit du 08 au 09/12/2026, [ecransFusionnesEnOnglets]).
        ecranSessionsCaisse, ecranFileEncaissement, 'm8-paiements', 'm8-reliquats', ecranCautions, ecranCreditsPatients, 'm8-remboursements',
        'm8-operations', ecranBonsDecaissement, 'm8-caisse', ecranEtatCaisseModalite, ecranRapprochementMobileMoney, 'm8-recettes', ecranRecettesCaissiers, ecranParametresCaisse
      ]),
    ]),
    ('Compta', [
      (code: 'MECEF', label: 'MECeF — Facture normalisée', ancien: null, icone: 'receipt-text', ecrans: [
        'mecef-dashboard', 'mecef-factures', 'mecef-transmission', 'mecef-avoirs', 'mecef-journal', ecranRapprochementMecefCompta, ecranBoitierPoste, 'mecef-config'
      ]),
      (code: 'M12', label: 'Comptabilité courante', ancien: 'Comptabilité SYSCOHADA', icone: 'book-open-check', ecrans: [
        'm12-dashboard', 'm12-depenses', ecranDocumentsComptables, 'm12-ecritures', 'm12-journaux', ecranComptesTiers, 'm12-banques', 'm12-grand-livre', 'm12-balance',
        'm12-analytique', 'm12-budgets', 'm12-immobilisations', 'm12-aib', 'm12-echeances', 'm12-plan-comptable', 'm12-compte-fiche'
      ]),
      (code: 'M12', label: 'États & clôtures', ancien: null, icone: 'file-check', ecrans: [
        ecranClotureMensuelle, 'm12-compte-resultat', 'm12-flux-tresorerie', 'm12-seuil-rentabilite', 'm12-etats-financiers', ecranExportComptable, 'm12-cloture', 'm12-ouverture',
        'm12-baseline-2025', 'm12-liasse-import'
      ]),
    ]),
    ('Assurance', [
      (code: 'M9', label: 'Assurances & Créances', ancien: null, icone: 'shield-check', ecrans: [
        'm9-dashboard', 'm9-compagnies', 'm9-compagnie-fiche', 'm9-conventions', 'm9-assures', ecranAccordsPrealables, 'm9-prises-en-charge', 'm9-factures-assureur',
        'm9-facture-mere', ecranEncaissementsAssureurs, ecranRejetsAssureurs, 'm9-relances', 'm9-creances', 'm9-historique', ecranExtraitCompteAssureur
      ]),
      (code: 'M10', label: libelleRangeeAssurancePersonnel, ancien: null, icone: 'heart-handshake', ecrans: [
        ecranModeleAssurancePersonnel, ecranAssuranceRepertoire, ecranAssuranceFiche, ecranAssuranceBons, ecranAssuranceVerifierBon
      ]),
      (code: 'M8', label: libelleRangeeDotations, ancien: null, icone: 'heart-handshake', ecrans: [ecranDotationsFonds, ecranDonsGratuites]),
    ]),
    ('RH', [
      (code: 'M10', label: 'Personnel & carrière', ancien: 'Ressources humaines', icone: 'users-round', ecrans: [
        'm10-dashboard', 'm10-fiches-poste', 'm10-personnel', 'm10-employe-profil', 'm10-contrats', ecranAffectations, ecranRemunerationsAValider, ecranGrilleSalariale,
        'm10-evaluations', 'm10-sanctions', 'm10-prestataires'
      ]),
      (code: 'M10', label: 'Temps & présence', ancien: null, icone: 'calendar-clock', ecrans: [
        'm10-planning', 'm10-propositions-planning', 'm10-presences', 'm10-conges', 'm10-missions', 'm10-stats-gardes', 'm10-stats-permanences', 'm10-stats-presence'
      ]),
      (code: 'M10', label: 'Badges & vie au travail', ancien: null, icone: 'id-card', ecrans: [
        'm10-badges', 'm10-badges-impression', 'm10-badges-modeles', 'm10-badges-verification', 'm10-evenements', 'm10-participations', 'm10-securite-entretien'
      ]),
      (code: 'M14', label: libelleRangeePersonnelSoins, ancien: null, icone: 'user-round-cog', ecrans: [ecranSoignants, 'm14-soignant-fiche']),
      (code: 'M11', label: 'Paie & Primes', ancien: null, icone: 'wallet', ecrans: [
        'm11-dashboard', 'm11-heures-sup', 'm10-primes', 'm11-prets-etudes', 'm11-calcul', 'm11-validation', 'm11-bulletins', 'm11-cotisations', 'm11-ortb'
      ]),
    ]),
    ('Administration', [
      (code: 'M13', label: 'Direction & secrétariat', ancien: 'Administration & Ambulance', icone: 'building-2', ecrans: [
        'adm-validations', 'm13-notes-service', 'm13-reunions', 'm13-plan-annuel', 'm13-evenements', ecranEvenementsIndesirables, 'adm-enquetes', 'adm-satisfaction'
      ]),
      (code: 'M13', label: 'Ambulance & parc technique', ancien: null, icone: 'ambulance', ecrans: ['m13-ambulance', 'm13-maintenance']),
      (code: 'GED', label: 'Gestion documentaire', ancien: null, icone: 'folder', ecrans: ['ged-bibliotheque', 'ged-workflow', 'ged-archives']),
      (code: 'RAP', label: 'Rapports & Impression', ancien: null, icone: 'printer', ecrans: ['rapports-bibliotheque', 'rapports-direction', 'rapports-generateur', 'rapports-historique']),
    ]),
    ('Système', [
      (code: 'M14', label: 'Sécurité & Utilisateurs', ancien: null, icone: 'shield', ecrans: [
        'm14-utilisateurs', 'm14-roles', 'm14-securite-utilisateurs', 'm14-sessions', 'm14-audit', 'm14-sauvegardes', 'm14-taches'
      ]),
      (code: 'CFG', label: 'Identité & organisation', ancien: 'Configuration Clinique', icone: 'building', ecrans: [
        'cfg-branding', 'cfg-organisation', 'cfg-fiscalite', 'cfg-centres-couts', ecranOperateursGsm
      ]),
      (code: 'CFG', label: 'Règles & paramètres', ancien: null, icone: 'sliders-horizontal', ecrans: [
        'cfg-regles', 'cfg-comptabilite', 'cfg-validations-aib', 'cfg-systeme', 'cfg-modules', 'cfg-notifications', 'cfg-smtp', 'cfg-rappels', 'cfg-fiches-aide', ecranImportTypesPiece,
        ecranSonorisation
      ]),
    ]),
    // « Ce poste » au ruban « Poste mère » (affiché « Réseau & Poste ») : après les six méga-menus de la mère, dont l'ordre ne change pas. Il reste visible sur un fileul
    // (`modulesMere`, domaine), sous le geste « Administrer le système » comme dans Système.
    (domaineRubanPosteMere, [
      (code: 'MERE', label: 'Exploitation de la synchronisation', ancien: null, icone: 'refresh-cw', ecrans: [
        'mere-supervision', ecranSynchronisationMere, 'mere-appareils', ecranDemandesAcces, 'mere-reprise-poste', 'mere-conflits', 'mere-a-traiter', 'mere-journal-operations',
        'mere-plages-baux', 'mere-lots-tournee'
      ]),
      (code: 'MERE', label: 'Sécurité et continuité', ancien: null, icone: 'shield', ecrans: [
        'mere-journal-technique', 'mere-sauvegardes', 'mere-cle-clinique', 'mere-cle-restauration', 'mere-integrite', 'mere-reinit'
      ]),
      (code: 'MERE', label: libelleRangeeLiaisonRelais, ancien: null, icone: 'cloud', ecrans: ['mere-relais', 'mere-indicateurs', 'mere-sms-passerelle', 'mere-sms-journal']),
      (code: 'RLS', label: 'Relais en ligne (apps/web)', ancien: null, icone: 'cloud', ecrans: [
        'rls-tableau', 'rls-appareils', 'rls-boites', 'rls-codes', 'rls-indicateurs', 'rls-alertes', 'rls-journal', 'rls-superadmin', 'rls-parametres', 'rls-hebergement',
        'rls-sauvegarde', 'rls-opacite'
      ]),
      (code: 'MERE', label: 'Plateforme locale', ancien: null, icone: 'server', ecrans: ['mere-service', 'mere-base', 'mere-reseau', 'mere-planificateur', 'mere-notifications']),
      (code: 'MERE', label: 'Cycle de vie', ancien: null, icone: 'rocket', ecrans: ['mere-mise-en-service', 'mere-mises-a-jour', 'mere-import']),
      (code: 'CFG', label: libelleRangeeCePoste, ancien: null, icone: 'monitor', ecrans: [
        'cfg-poste', ecranParametresFileul, ecranSynchronisationFileul, 'cfg-pair', 'cfg-base-portable'
      ]),
    ]),
    ('Pilotage', [
      (code: 'PIL', label: 'Pilotage & analyse', ancien: null, icone: 'layout-dashboard', ecrans: [
        'dash-direction', 'm12-tableau-decisionnel', 'dash-da', 'dash-croise', 'm2-stats-consultations', 'm3-stats-hospitalisations', 'm3-stats-bloc', 'm4-stats-maternite',
        'm5-stats-examens', 'm2-stats-echographie', 'm12-rentabilite-groupes', 'm10-cout-agent', ecranStatsRh, ecranStatsAssurances, ecranStatsDotations,
        ecranActiviteSecteurs
      ]),
      (code: 'M12', label: 'Gestion & trésorerie', ancien: null, icone: 'landmark', ecrans: ['m12-bfr', 'm12-cout-activite']),
      // Le tableau de bord de l'ADMINISTRATEUR (décision de l'utilisateur du 10/12/2026) quitte « Pilotage & analyse » pour ce méga-menu ; identifiant et droits inchangés.
      (code: 'DASH', label: 'Tableaux de bord par poste', ancien: null, icone: 'layout-grid', ecrans: [
        ecranDashAdministrateur, 'dash-receptionniste', 'dash-caissier', 'dash-infirmier', 'dash-medecin', 'dash-aide-soignant', 'dash-surveillant', 'dash-chirurgien', 'dash-anesthesiste', ecranDashResponsableBloc,
        'dash-sage-femme', 'dash-echographiste', 'dash-responsable-radiologie', 'dash-laborantin', 'dash-pharmacien', 'dash-stock', 'dash-comptable', 'dash-aide-comptable',
        'dash-responsable-assurance', 'dash-rh', 'dash-admin-agent', 'dash-assistant-comptable', 'dash-ambulancier'
      ]),
    ]),
  ];
  static const libelleRangeeCePoste = 'Ce poste';

  /// Le tableau de bord de l'Administrateur : au méga-menu « Tableaux de bord par poste » du ruban Pilotage (décision de l'utilisateur du 10/12/2026), en tête.
  static const ecranDashAdministrateur = 'dash-admin';

  /// Les rangées du ruban « Examens » (« code|libellé »).
  static const rangeesRubanExamens = ['M2|Imagerie médicale', 'M5|Laboratoire'];

  /// Courriers et répertoire des ambulances À L'ACCUEIL SEULEMENT (Direction, 08/12/2026 au soir) : la rangée d'Accueil qui les porte (secondaire du module M13), dans l'ordre du ruban.
  static const ecransCourriersAccueil = ['m13-courriers', 'm13-repertoire-ambulances'];
  static const moduleCourriersAccueil = 'M13';
  static const libelleRangeeCourriersAccueil = 'Courriers & orientation';

  /// Les rubans de la facturation, de la comptabilité et des assurances (Direction, 08/12/2026) : un SEUL réglage de nom et d'icône (Lucide), lu ici.
  static const domaineRubanCaisse = 'Caisse';
  static const domaineRubanCompta = 'Compta';
  static const domaineRubanAssurance = 'Assurance';
  static const iconeRubanCompta = 'book-open-check';
  static const iconeRubanAssurance = 'shield-check';
  static const modulesRubanCompta = ['MECEF', 'M12'];
  static const modulesRubanAssurance = ['M9'];

  /// Le ruban « Maternité » (Direction, 08/12/2026) : un SEUL réglage de nom, d'icône (Lucide, du jeu du kit) et de module, lu ici.
  static const domaineRubanMaternite = 'Maternité';
  static const iconeRubanMaternite = 'baby';
  static const modulesRubanMaternite = ['M4'];

  /// Les raccourcis permanents retirés du ruban (codes de module du manifeste), Direction, 08/12/2026.
  static const raccourcisRetires = {'M1', 'M2', 'M6', 'M8'};

  /// « Hospitalisés et lits » (Direction, 24/11/2026) : la rangée du ruban Accueil qui porte les cinq écrans déplacés du ruban Hospitalisation ; un SEUL réglage, lu ici (ordre des liens = ordre de cette liste).
  /// 08/12/2026 (nuit, réorganisation arbitrée) : l'ordre du document (lits d'abord).
  static const ecransHospitalises = ['m3-plan-lits', 'm3-chambres', 'm3-visites-patients', 'm3-sorties', 'm3-sortie-avis-medical'];
  static const moduleHospitalises = 'M3';
  static const domaineRubanAccueil = 'Accueil';
  static const libelleRangeeHospitalises = 'Hospitalisés et lits';

  /// « Personnel de soins » (Direction, 24/11/2026) : la rangée du ruban RH qui porte « Prescripteurs & exécutants de soins » et sa fiche ; un SEUL réglage de libellé et de ruban, lu ici.
  static const ecranSoignants = 'm14-soignants';
  static const moduleSoignants = 'M14';
  static const domaineRubanRh = 'RH';
  static const libelleRangeePersonnelSoins = 'Personnel de soins';

  /// LE NOM DU NOUVEAU RUBAN (Direction, 23/11/2026) : UN SEUL réglage, lu ICI et nulle part ailleurs (les tests, le plan du site, le fil d'Ariane et la matrice des droits le relisent du manifeste adapté).
  /// Pour renommer le ruban, changer cette valeur : rien d'autre n'écrit le nom. Valeur retenue par la Direction le 23/11/2026 (proposition initiale : « Services cliniques »), modifiable.
  static const nomRubanServicesCliniquesParDefaut = 'Hospitalisation';

  /// Icône du ruban (nom du jeu d'icônes) et domaine d'où les trois modules sont déplacés.
  static const iconeRubanServicesCliniques = 'heart-pulse';
  static const domaineSourceServicesCliniques = 'Soins';

  /// Ce qui passe au nouveau ruban (capture de la Direction du 23/11/2026, dans cet ordre) : les rangées SECONDAIRES de M2 « Spécialités » et « Médecine du travail » ([rangeesServicesCliniques]), puis les
  /// rangées principales des modules M3 (Hospitalisation) et M4 (Maternité, Naissances & Décès). Le Laboratoire (M5) RESTE dans « Soins » (Direction, 23/11/2026) : la section entière, avec banque de sang et donneurs. Identifiants techniques inchangés ; « Soins » garde Patients, Consultations & prescriptions, Imagerie médicale et Laboratoire.
  static const modulesServicesCliniques = {'M3', 'M4'};
  static const moduleRangeesServicesCliniques = 'M2';

  /// 08/12/2026 au soir (Direction) : les méga-menus « Spécialités » et « Médecine du travail » REVIENNENT au ruban Soins ([rangeesRevenuesAuxSoins]) ; plus aucune rangée
  /// secondaire de M2 ne passe au ruban Hospitalisation. Remettre un libellé ici le redéplacerait.
  static const rangeesServicesCliniques = <String>[];
  static const rangeesRevenuesAuxSoins = ['Spécialités', 'Médecine du travail'];

  /// Tranche de portage (1 à 6) d'un écran, ou `null`.
  int? tranche(String id) => (_parite[id]?['tranche'] as num?)?.toInt();
  String statut(String id) => '${_parite[id]?['statut'] ?? 'non commencé'}';

  /// La configuration des activités avec laquelle `rbac.json` a été engendré, RÉFÉRENCE de la superposition (relative au dossier des données).
  /// Les fiches de la collection `rbac` avec lesquelles `rbac.json` a été engendré (copie figée de `jeu/rbac.json` à l'extraction : pharmacien et RH archivés).
  /// Distincte du jeu livré : réactiver un rôle dans `jeu/rbac.json` doit être une DIFFÉRENCE avec l'extraction, donc effective.
  static const fichierReferenceRbac = 'rbac.reference.json';

  static const fichierReferenceModules = 'modulesActifs.reference.json';

  /// Les fiches du jeu livré absentes de la référence de l'extraction.
  static Set<String> _perimetre(List<Map<String, Object?>>? reference, List<Map<String, Object?>>? jeu) {
    if (reference == null || jeu == null) return const {};
    final connues = {for (final f in reference) '${f['id']}'};
    return {for (final f in jeu) if (!connues.contains('${f['id']}')) '${f['id']}'};
  }

  static List<Map<String, Object?>>? _fiches(String? json) =>
      json == null ? null : [for (final f in (jsonDecode(json) as List)) (f as Map).cast<String, Object?>()];

  /// `fichesRbac` / `fichesModules` : RÉFÉRENCE de la superposition à chaud (`jeu/rbac.json`, et `modulesActifs.reference.json`, la configuration des
  /// activités de l'extraction de `rbac.json`).
  static DonneesNavigation depuisJson(
      {required String manifeste,
      required String rbac,
      required String parite,
      String? fichesRbac,
      String? fichesModules,
      String? fichesJeuModules,
      String? rubriques,
      String? descriptions}) {
    final p = <String, Map<String, Object?>>{
      for (final e in ((jsonDecode(parite) as Map)['ecrans'] as List))
        '${(e as Map)['id']}': e.cast<String, Object?>(),
    };
    final engendree = MatriceDroits.depuisJson((jsonDecode(rbac) as Map).cast<String, Object?>());
    final charge = DonneesNavigation(
      manifeste: adapterManifeste(Manifeste.depuisJson(adapterManifesteJson((jsonDecode(manifeste) as Map).cast<String, Object?>()))),
      matrice: adapterMatrice(engendree),
      matriceEngendree: engendree,
      modulesVoir: _modulesVoirDe(rbac),
      parite: p,
      referenceRbac: _fiches(fichesRbac),
      referenceModules: _fiches(fichesModules),
      perimetreLivre: _perimetre(_fiches(fichesModules), _fiches(fichesJeuModules)),
      barre: rubriques == null ? const ReferentielBarre() : ReferentielBarre.depuisJson(rubriques),
      descriptions: {
        if (descriptions != null)
          for (final e in ((jsonDecode(descriptions) as Map)['ecrans'] as Map).entries)
            '${e.key}': (titre: '${(e.value as Map)['titre'] ?? ''}', description: '${(e.value as Map)['description'] ?? ''}'),
        ...descriptionsAjoutees,
      },
    );
    // Les droits de lecture de « Tarifs de consultation » sont dérivés dès le chargement.
    return charge.avecTarifsConsultation();
  }

  static Future<DonneesNavigation> chargerAssets() async => depuisJson(
        manifeste: await rootBundle.loadString('assets/donnees/manifeste.json'),
        rbac: await rootBundle.loadString('assets/donnees/rbac.json'),
        parite: await rootBundle.loadString('assets/donnees/parite.json'),
        fichesRbac: await rootBundle.loadString('assets/donnees/$fichierReferenceRbac'),
        fichesModules: await rootBundle.loadString('assets/donnees/$fichierReferenceModules'),
        fichesJeuModules: await rootBundle.loadString('assets/donnees/jeu/modulesActifs.json'),
        rubriques: await rootBundle.loadString('assets/donnees/rubriques.json'),
        descriptions: await rootBundle.loadString('assets/donnees/ecrans-descriptions.json'),
      );

  /// Pour les tests : lit les mêmes fichiers engendrés sur le disque.
  static DonneesNavigation depuisDossier([String dossier = 'assets/donnees']) =>
      depuisJson(
        manifeste: File('$dossier/manifeste.json').readAsStringSync(),
        rbac: File('$dossier/rbac.json').readAsStringSync(),
        parite: File('$dossier/parite.json').readAsStringSync(),
        fichesRbac: _lireSiPresent('$dossier/$fichierReferenceRbac'),
        fichesModules: _lireSiPresent('$dossier/$fichierReferenceModules'),
        fichesJeuModules: _lireSiPresent('$dossier/jeu/modulesActifs.json'),
        rubriques: _lireSiPresent('$dossier/rubriques.json'),
        descriptions: _lireSiPresent('$dossier/ecrans-descriptions.json'),
      );

  static Map<String, Map<String, bool>> _modulesVoirDe(String rbac) {
    final m = (jsonDecode(rbac) as Map)['matriceModules'];
    if (m is! Map) return const {};
    return {
      for (final r in m.entries)
        '${r.key}': {
          for (final c in (r.value as Map).entries) '${c.key}': (c.value as Map)['voir'] == true || (c.value as Map)['horsMatrice'] == true
        }
    };
  }

  static String? _lireSiPresent(String chemin) => File(chemin).existsSync() ? File(chemin).readAsStringSync() : null;
}
