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
      this.perimetreLivre = const {},
      this.barre = const ReferentielBarre(),
      Map<String, Map<String, bool>> modulesVoir = const {},
      Map<String, ({String titre, String description})> descriptions = const {}})
      : _parite = parite,
        _modulesVoir = modulesVoir,
        _descriptions = descriptions;

  /// Droit de VOIR un module, par rôle, tel que la matrice engendrée le porte (`matriceModules` de `rbac.json`). Sert à décider si la page d'accueil d'un module
  /// (hub) est ouverte au rôle ; une décision prise à chaud sur un module n'y est pas relue (les écrans, eux, suivent la matrice à chaud).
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

  /// Les écrans que le LOGICIEL ajoute au manifeste de la maquette (le manifeste engendré n'est jamais modifié à la main) : `écran ajouté → écran modèle`. L'écran ajouté est rangé DANS LA
  /// RANGÉE de son modèle (domaine « Système », rangée « Configuration clinique » pour les opérateurs : ruban et méga-menu), juste après lui, et reçoit les DROITS DE LECTURE de son modèle
  /// (aucune entrée dans `rbac.json` : ses droits sont dérivés, comme ceux des spécialités, et suivent les décisions à chaud). Écrire dessus relève du geste réservé `versement_regler`.
  static const Map<String, String> ecransAjoutes = {
    ecranOperateursGsm: 'cfg-natures-facture',
    ecranEtatCaisseModalite: 'm8-recettes',
    ecranFacturesTiers: 'm8-factures',
    ecranRapprochementMobileMoney: 'm8-recettes',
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

    ecranRemunerationsAValider: ecranModeleAffectations,
    ecranGrilleSalariale: ecranModeleAffectations,
    ecranImportGrilleSalariale: 'imp-personnel',
    ecranImportTypesPiece: ecranModeleImportTypesPiece,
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


  /// « Statistiques RH » (module RH, lot 5b, Direction, 24/11/2026) : l'écran du ruban Pilotage, dans une rangée secondaire « RH » juste après « Pilotage & analyse » ([adapterManifesteJson], étape 8).
  /// Il s'ouvre SEULEMENT sous le geste réservé `rh_statistiques` ([ecransReservesAGeste]) : Direction, DAF, RH et administrateur à l'origine, réglable par la fiche de rôle. Masse salariale et
  /// salaire moyen exigent en plus `rh_consulter_remuneration` (l'écran les retire sans lui). Modèle de rangement : « Coût global de l'agent ».
  static const String ecranStatsRh = 'pil-stats-rh';
  static const String ecranModeleStatsRh = 'm10-cout-agent';
  static const String libelleRangeeStatsRh = 'Pilotage RH';

  /// « Propositions à valider » et « Grille salariale » (module RH, lot 4, Direction, 24/11/2026) : deux écrans de la rangée « Affectations et carrière », droits de lecture du « Personnel »
  /// (dérivés) ; décider relève du geste `rh_valider_remuneration`, régler la grille de `rh_regler_grille`, lire un montant de `rh_consulter_remuneration`. L'import du classeur de la grille
  /// (`imp-grille-salariale`) se range à la rangée « Importation » et n'est ouvert qu'aux détenteurs de `rh_importer_grille` ([ecransReservesAGeste] ; validation de la Direction du 25/11/2026 :
  /// la RH importe la grille, elle seule ; le geste de régler la grille ne suffit pas).
  static const String ecranRemunerationsAValider = rem.ecranRemunerationsAValider;
  static const String ecranGrilleSalariale = rem.ecranGrilleSalariale;
  static const String ecranImportGrilleSalariale = 'imp-grille-salariale';

  /// Les écrans de la rangée « Affectations et carrière », dans l'ordre du ruban.
  static const List<String> ecransRangeeAffectations = [ecranAffectations, ecranRemunerationsAValider, ecranGrilleSalariale];

  /// « État de caisse par modalité » et « Rapprochement Mobile Money » (Direction, 23/11/2026) : deux écrans de la rangée « Facturation & Caisse » (domaine Finances), absents de la maquette, ajoutés par
  /// [adapterManifeste] juste après « Recettes par période » (dont ils reçoivent les droits de lecture). Écrire un rapprochement relève du geste réservé `rapprocher_mobile_money`.
  static const String ecranEtatCaisseModalite = 'm8-etat-caisse-modalite';

  /// « Factures à un tiers » (Direction, 23/11/2026, BE 1 à BE 12) : l'écran des pièces adressées à un tiers payeur, de ses règlements, lettrages et créances. Absent de la maquette, ajouté à la rangée
  /// « Facturation & Caisse » juste après « Factures » dont il reçoit les droits de lecture ; écrire dessus relève des gestes réservés `emettre_facture_tiers` et `corriger_facture_tiers`.
  static const String ecranFacturesTiers = 'm8-factures-tiers';
  static const String ecranRapprochementMobileMoney = 'm8-rapprochement-mm';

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
  static const Map<String, String> ecransOuvertsParGeste = {ecranRemboursementsCaisse: gesteCaisseValiderBonRetour, ecranSessionsCaisse: gesteCaisseSession};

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
    ecranOperateursGsm: (label: 'Opérateurs GSM (Mobile Money)', icone: 'smartphone', apres: null),
    ecranEtatCaisseModalite: (label: 'État de caisse par modalité', icone: 'calculator', apres: null),
    ecranFacturesTiers: (label: 'Factures à un tiers', icone: 'building-2', apres: null),
    ecranRapprochementMobileMoney: (label: 'Rapprochement Mobile Money', icone: 'clipboard-check', apres: ecranEtatCaisseModalite),
    ecranSessionsCaisse: (label: 'Sessions de caisse', icone: 'clock', apres: 'm8-caisse'),
    ecranRemboursementsCaisse: (label: 'Bons de retour et remboursements', icone: 'hand-coins', apres: ecranSessionsCaisse),
    ecranCreditsPatients: (label: 'Crédits patients (avoirs à rendre)', icone: 'wallet', apres: ecranRemboursementsCaisse),
    ecranParametresCaisse: (label: 'Paramètres de caisse', icone: 'settings-2', apres: ecranCreditsPatients),
    ecranElementsMedicaux: (label: 'Éléments médicaux', icone: 'list-checks', apres: null),
    ecranBlocProgrammation: (label: 'Programmation du bloc', icone: 'calendar-clock', apres: 'm3-administrations'),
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
    ecranImportGrilleSalariale: (label: 'Importation de la grille salariale', icone: 'file-up', apres: null),
    ecranImportTypesPiece: (label: 'Importation des types de pièces certifiantes', icone: 'file-up', apres: null),
  };

  /// Les écrans qui N'EXISTENT PAS dans un build sans jeu ([LivraisonJeu.sansJeu]) : la réinitialisation de production (archiver ou supprimer l'activité de démonstration de la mère).
  static const Set<String> ecransRetiresSansJeu = {'mere-reinit'};

  /// Le manifeste de la maquette AUGMENTÉ des écrans que le logiciel ajoute ([ecransAjoutes]) : même libellé de domaine, de module et de rangée que leur modèle. Un modèle absent du
  /// manifeste : rien n'est ajouté. Idempotent (un écran déjà connu est conservé).
  static Manifeste adapterManifeste(Manifeste m) {
    // BUILD SANS JEU (Direction, 23/11/2026) : l'écran « Réinitialisation de production » est retiré de la navigation (écart daté de parité : `ecransRetiresSansJeu`).
    var r = LivraisonJeu.sansJeu ? m.sansEcrans(ecransRetiresSansJeu) : m;
    for (final e in ecransAjoutes.entries) {
      final modele = r.ecran(e.value);
      final rangee = r.rangeeDe(e.value);
      if (modele == null || rangee == null || r.ecran(e.key) != null) continue;
      r = r.avecEcrans(
          ecrans: [
            EcranNav(
                id: e.key,
                label: _fichesAjoutees[e.key]!.label,
                icone: _fichesAjoutees[e.key]!.icone,
                module: modele.module,
                moduleLabel: modele.moduleLabel,
                domaine: modele.domaine,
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
    final g = gestes ?? DroitsGestes(fiches: const [], estArchive: r.estArchive);
    for (final e in ecransOuvertsParGeste.entries) {
      r = r.avecLectureAccordee(e.key, [for (final role in r.roles) if (g.peut(role, e.value)) role]);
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
      DonneesNavigation(manifeste: manifeste, matrice: m, parite: _parite, referenceRbac: referenceRbac, referenceModules: referenceModules, perimetreLivre: perimetreLivre, barre: barre, modulesVoir: _modulesVoir, descriptions: _descriptions);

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
    final surposee = ((referenceRbac == null && referenceModules == null) || (rbac.isEmpty && modules.isEmpty))
        ? this
        : avecMatrice(superposerDroits(matrice, manifeste,
            rbac: rbac, modulesActifs: modules, referenceRbac: referenceRbac ?? const [], referenceModules: referenceModules ?? const []));
    // LES ÉCRANS AJOUTÉS AU MANIFESTE (opérateurs GSM) suivent leur écran modèle sous la matrice EN FORCE : dérivés APRÈS la superposition, comme les spécialités.
    // Sans superposition, la matrice engendrée est déjà adaptée au chargement : on la rend telle quelle (pas de recalcul).
    final gestesEnForce = DroitsGestes(fiches: m.collection('rbac').actives, estArchive: surposee.matrice.estArchive);
    final base = identical(surposee, this) ? (rbac.isEmpty ? this : avecMatrice(adapterMatrice(matrice, gestes: gestesEnForce))) : surposee.avecMatrice(adapterMatrice(surposee.matrice, gestes: gestesEnForce));
    // LES SPÉCIALITÉS s'ajoutent APRÈS la superposition : leurs écrans copient les droits que la matrice EN FORCE donne à leur écran modèle, donc une
    // décision saisie dans m14-roles ou cfg-modules les suit sans qu'on les nomme.
    final avecSpec = base.avecSpecialites(m.collection('specialites').actives);
    // Matrice engendrée en force : les droits de « Tarifs de consultation » sont déjà posés au chargement ; une superposition à chaud les dérive de nouveau.
    return identical(base, this) ? avecSpec : avecSpec.avecTarifsConsultation();
  }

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
  static const libelleEcranTarifsCertificats = 'Tarifs des certificats & attestations';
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
        perimetreLivre: perimetreLivre,
        barre: barre,
        modulesVoir: _modulesVoir,
        descriptions: descriptions);
  }

  /// ADAPTATIONS DE NAVIGATION décidées par la Direction (20/11/2026), appliquées au manifeste de la maquette SANS le modifier (le manifeste et ses vecteurs
  /// restent ceux de la maquette : la parité continue de se vérifier contre eux) :
  ///  0. l'écran `m11-validation` s'appelle « Validation de la paie » (et non « Validation Direction ») ;
  ///  1. le domaine « Financier » s'appelle « Finances » au ruban ;
  ///  2. « Importation de données » (IMP) n'est plus une rangée à vingt-six écrans du domaine Système : c'est UN LIEN du domaine Administration, qui ouvre la page
  ///     d'accueil du module (`hub-imp`) ; les écrans d'import restent atteignables depuis cette page.
  /// Idempotent : un manifeste déjà adapté ressort inchangé.
  static Map<String, Object?> adapterManifesteJson(Map<String, Object?> j, {String nomRubanServicesCliniques = nomRubanServicesCliniquesParDefaut}) {
    const ancien = 'Financier', nouveau = 'Finances';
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
          ..['label'] = e['id'] == idEcranValidationPaie && e['label'] == 'Validation Direction'
              ? libelleEcranValidationPaie
              : e['id'] == idEcranTarifsCertificats && e['label'] == 'Certificats médicaux'
                  ? libelleEcranTarifsCertificats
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
    // 8. « RH » au ruban Pilotage (Direction, 24/11/2026, module RH, lot 5b) : une rangée secondaire du module PIL, juste après « Pilotage & analyse », qui porte « Statistiques RH ». L'écran copie l'entrée de son
    //    modèle (« Coût global de l'agent ») ; ses droits sont réservés au geste `rh_statistiques` ([ecransReservesAGeste]). Idempotent.
    final modeleStats = ecrans.where((e) => e['id'] == ecranModeleStatsRh).firstOrNull;
    final dejaStats = ecrans.any((e) => e['id'] == ecranStatsRh);
    final pil = modules.indexWhere((m) => m['code'] == 'PIL' && m['alias'] != true && m['secondaire'] != true);
    if (modeleStats != null && !dejaStats && pil >= 0) {
      ecrans.add({
        ...modeleStats,
        'id': ecranStatsRh,
        'label': _fichesAjoutees[ecranStatsRh]!.label,
        'icone': _fichesAjoutees[ecranStatsRh]!.icone,
        'moduleLabel': libelleRangeeStatsRh,
        'hub': false,
        'standalone': false,
      });
      modules.insert(pil + 1, {
        'domaine': modules[pil]['domaine'],
        'code': 'PIL',
        'label': libelleRangeeStatsRh,
        'icone': 'users',
        'alias': false,
        'secondaire': true,
        'roles': modules[pil]['roles'],
        'ecrans': [ecranStatsRh],
      });
    }
    // 9. « Statistiques RH » AUSSI au méga-menu « Pilotage & analyse » (Direction, 25/11/2026, image 185), en plus de sa rangée « Pilotage RH » : le même écran (mêmes droits, geste
    //    `rh_statistiques`), cité par la rangée principale du module PIL, en dernier. Idempotent.
    final pilPrincipal = modules.indexWhere((m) => m['code'] == 'PIL' && m['alias'] != true && m['secondaire'] != true);
    if (pilPrincipal >= 0 && ecrans.any((e) => e['id'] == ecranStatsRh)) {
      final l = [for (final x in (modules[pilPrincipal]['ecrans'] as List? ?? const [])) '$x'];
      if (!l.contains(ecranStatsRh)) modules[pilPrincipal] = {...modules[pilPrincipal], 'ecrans': [...l, ecranStatsRh]};
    }
    return {...j, 'domaines': domaines, 'modules': modules, 'ecrans': ecrans};
  }

  /// « Hospitalisés et lits » (Direction, 24/11/2026) : la rangée du ruban Accueil qui porte les cinq écrans déplacés du ruban Hospitalisation ; un SEUL réglage, lu ici (ordre des liens = ordre de cette liste).
  static const ecransHospitalises = ['m3-visites-patients', 'm3-sorties', 'm3-sortie-avis-medical', 'm3-plan-lits', 'm3-chambres'];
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
  static const rangeesServicesCliniques = ['Spécialités', 'Médecine du travail'];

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
    final charge = DonneesNavigation(
      manifeste: adapterManifeste(Manifeste.depuisJson(adapterManifesteJson((jsonDecode(manifeste) as Map).cast<String, Object?>()))),
      matrice: adapterMatrice(MatriceDroits.depuisJson((jsonDecode(rbac) as Map).cast<String, Object?>())),
      modulesVoir: _modulesVoirDe(rbac),
      parite: p,
      referenceRbac: _fiches(fichesRbac),
      referenceModules: _fiches(fichesModules),
      perimetreLivre: _perimetre(_fiches(fichesModules), _fiches(fichesJeuModules)),
      barre: rubriques == null ? const ReferentielBarre() : ReferentielBarre.depuisJson(rubriques),
      descriptions: descriptions == null
          ? const {}
          : {
              for (final e in ((jsonDecode(descriptions) as Map)['ecrans'] as Map).entries)
                '${e.key}': (titre: '${(e.value as Map)['titre'] ?? ''}', description: '${(e.value as Map)['description'] ?? ''}')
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
