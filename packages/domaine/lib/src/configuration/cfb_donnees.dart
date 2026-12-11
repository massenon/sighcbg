/// ENGENDRÉ par prototype_html/build/gen-cfb-donnees.js depuis packages/domaine/test/vecteurs/cfb.json — NE PAS ÉDITER À LA MAIN.
/// Les référentiels statiques (`D.*` de la maquette) que lisent cfg-regles, cfg-fiscalite, cfg-comptabilite, cfg-notifications, cfg-modules, cfg-systeme.
/// Gardés par `test/cfb_regles_test.dart` (égalité avec les vecteurs).
library;

class CfbSource {
  const CfbSource(this.document, this.devient, this.module, this.ecran, this.statut);
  final String document, devient, module, statut;
  final String? ecran;
}

const cfbSourcesVerite = <CfbSource>[
  CfbSource('Organigramme de la Clinique BAGUIDI', 'Structure organisationnelle + RBAC', 'M14 / CFG', 'cfg-organisation', 'Intégré'),
  CfbSource('NS 131/07/DM/DA/CBG/2026', 'Moteur d’évaluation et de sanctions', 'M10', 'm10-evaluations', 'Intégré'),
  CfbSource('NS 132/07/DM/DA/CBG/2026', 'Moteur des primes', 'M10 / M11', 'm10-primes', 'Intégré'),
  CfbSource('Fiche d’évaluation et de solde (juillet 2026)', 'Modèle d’état imprimable', 'M10 / RAP', 'm10-evaluations', 'Intégré'),
  CfbSource('Tarifs des analyses de laboratoire (48)', 'Catalogue laboratoire', 'M5', 'm5-catalogue', 'Intégré — tarifs à confirmer'),
  CfbSource('Tarifs des médicaments et accessoires (144)', 'Catalogue tarifaire pharmacie', 'M6', 'cfg-tarifs', 'Intégré — tarifs à confirmer'),
  CfbSource('Reprise du stock initial (Grand Stock)', 'Stock initial repris par import d’un fichier', 'M6', 'm6-import-grand-stock', 'Intégré'),
  CfbSource('Facture fournisseur SoBAPS (BL 26LNA00026)', 'Modèle du workflow achat', 'M7', 'm7-receptions', 'Intégré'),
  CfbSource('Bon d’expression de besoins (modèle vierge)', 'Workflow de demande interne', 'M7', 'm7-besoins', 'Intégré'),
  CfbSource('Classeur comptable SYSCOHADA', 'Plan comptable + journaux', 'M12', 'm12-plan-comptable', 'Intégré — partiel'),
  CfbSource('Planning de travail des médecins', 'Moteur de planning (garde 24h)', 'M10', 'm10-planning', 'Intégré'),
  CfbSource('Planning agents d’entretien et sécurité', 'Moteur de planning RH', 'M10', 'm10-securite-entretien', 'Intégré'),
  CfbSource('Liste des 13 compagnies d’assurance', 'Référentiel assureurs', 'M9', 'm9-compagnies', 'Intégré'),
  CfbSource('Photographies du site et entête officielle', 'Brand Configuration Center', 'CFG', 'cfg-branding', 'Intégré'),
];

class CfbRegleGestion {
  const CfbRegleGestion(this.code, this.regle, this.module, this.ecran);
  final String code, regle, module, ecran;
}

const cfbReglesGestion = <CfbRegleGestion>[
  CfbRegleGestion('RG-01', 'Identifiant patient CBG/[n°]/[année] généré automatiquement, unique et non modifiable', 'M1', 'm1-patients'),
  CfbRegleGestion('RG-02', 'Médicaments facturés au prix d’achat, sans marge bénéficiaire', 'M6 / M8', 'm6-produits'),
  CfbRegleGestion('RG-03', 'Toute sortie de stock rattachée à un justificatif ; stock jamais négatif', 'M6', 'm6-mouvements'),
  CfbRegleGestion('RG-04', 'Commande de stock gros validée par la Direction', 'M7', 'm7-commandes'),
  CfbRegleGestion('RG-05', 'Rangement FEFO et alertes de péremption automatiques', 'M6', 'm6-lots'),
  CfbRegleGestion('RG-06', 'Sortie d’hospitalisation conditionnée à l’apurement du solde', 'M3', 'm3-sorties'),
  CfbRegleGestion('RG-07', 'Sortie requérant signature patient, signature infirmier et constat du gardien', 'M3', 'm3-sorties'),
  CfbRegleGestion('RG-08', 'Sortie contre avis médical motivée ; avis du Procureur si nécessaire', 'M3', 'm3-sortie-avis-medical'),
  CfbRegleGestion('RG-09', 'Prise en charge assurance appliquée uniquement si la carte est valide', 'M9', 'm9-assures'),
  CfbRegleGestion('RG-10', 'Toute écriture comptable équilibrée avant validation', 'M12', 'm12-ecritures'),
  CfbRegleGestion('RG-11', 'Primes de garde et de permanence calculées depuis le planning validé', 'M10 / M11', 'm10-primes'),
  CfbRegleGestion('RG-12', 'Journalisation de toute action ; aucune action anonyme', 'M14', 'm14-audit'),
  CfbRegleGestion('RG-13', 'Cloisonnement des données médicales, financières et RH', 'M14', 'm14-roles'),
  CfbRegleGestion('RG-14', 'Suppression logique uniquement, jamais de suppression physique', 'Transverse', 'm14-audit'),
];

/// `D.PARAM_STOCK.options` : (identifiant, libellé, note).
const cfbOptionsValorisation = <(String, String, String)>[
  ('prixVente', 'Prix de vente', 'Valeur de sortie = prix de vente de l’article. Demandé par la Direction ; la marge éventuelle est reconnue dès la sortie de stock.'),
  ('cump', 'Coût unitaire moyen pondéré (CUMP)', 'Valeur de sortie = coût moyen d’acquisition. Méthode comptable classique ; la marge n’apparaît qu’à la facturation.'),
];
const cfbValorisationDefaut = 'prixVente';

/// `D.FAMILLES_ARTICLES` : (identifiant, libellé, groupe).
const cfbFamillesArticles = <(String, String, String)>[
  ('medicament', 'Médicaments', 'pharmacie'),
  ('conso_medical', 'Consommables médicaux', 'pharmacie'),
  ('reactif', 'Réactifs de laboratoire', 'laboratoire'),
  ('conso_labo', 'Consommables de laboratoire', 'laboratoire'),
  ('petit_materiel', 'Petit matériel médical', 'equipement'),
  ('entretien', 'Produits d’entretien', 'logistique'),
  ('fourniture', 'Fournitures de bureau', 'logistique'),
];
/// `D.GROUPES_ARTICLES` : (identifiant, libellé).
const cfbGroupesArticles = <(String, String)>[
  ('pharmacie', 'Pharmacie et consommables de soins'),
  ('laboratoire', 'Laboratoire'),
  ('equipement', 'Équipement et petit matériel'),
  ('logistique', 'Logistique et fonctionnement'),
];

class CfbNoteService {
  const CfbNoteService(this.reference, this.version, this.dateEffet, this.statut, this.objet);
  final String reference, dateEffet, statut, objet;
  final int version;
}

/// `D.NS131` / `D.NS132` (référence, version, date d'effet, statut, objet).
const cfbNs131 = CfbNoteService('NS 131/07/DM/DA/CBG/2026', 1, '2026-07-13', 'ACTIVE', 'Modification de l’évaluation du rendement entrant dans le compte de la rémunération salariale');
const cfbNs132 = CfbNoteService('NS n° 132/07/DM/DA/CBG/2026', 1, '2026-07-13', 'ACTIVE', 'Primes diverses');

class CfbObligation {
  const CfbObligation(this.code, this.libelle, this.periodicite, this.jour, this.mois, this.part, this.declaration, this.note, this.source,
      {this.nonArretee = false, this.motifNonArret});
  final String code, libelle, periodicite, note, source;
  final int jour;

  /// Date NON ARRÊTÉE (décision de la Direction du 09/11/2026 pour le versement CNSS) : l'obligation est présente et suivie, mais son jour reste « à
  /// valider » à l'écran tant que la Direction ne l'a pas arrêté (date et décideur). Faux pour tout le calendrier confirmé les 19-25/08/2026.
  final bool nonArretee;

  /// Pourquoi la date n'est pas arrêtée (affiché avec le marquage) ; `null` quand [nonArretee] est faux.
  final String? motifNonArret;

  /// 0 (janvier) à 11 ; `null` pour une obligation mensuelle.
  final int? mois;

  /// Part réglée (en %) ; `null` : sans objet (déclaration, solde).
  final int? part;
  final String? declaration;
}

/// `D.CALENDRIER_FISCAL`, dans l'ordre de la maquette. Baguidi : CCIB-DECL au jour 31 (« fin du mois » : le dernier jour RÉEL de février, 28 ou 29), là où la maquette
/// écrivait 28 pour contourner le plafond du moteur, corrigé à la racine ([cfbDateReelle]).
const cfbCalendrierFiscal = <CfbObligation>[
  CfbObligation('ITS', 'Impôt sur les traitements salariaux', 'mensuelle', 10, null, 100, 'Déclaration mensuelle avant paiement', 'Le 10 du mois suivant le mois d’exercice. Reporté au jour ouvrable suivant si l’échéance tombe un week-end.', 'Précisions du comptable — réunion du 19/08/2026'),
  CfbObligation('AIB', 'Acompte sur impôt assis sur les bénéfices', 'mensuelle', 10, null, 100, 'Déclaration mensuelle avant paiement', 'Le 10 de chaque mois, après la déclaration préalable.', 'Précisions du comptable — réunion du 19/08/2026'),
  CfbObligation('VPS', 'Versement patronal sur salaires', 'mensuelle', 10, null, 100, 'Déclaration mensuelle avant paiement', 'Le 10 du mois suivant le mois d’exercice.', 'Précisions du comptable — réunion du 19/08/2026'),
  CfbObligation('CNSS', 'Déclaration unique (ITS, VPS, déclaration CNSS)', 'mensuelle', 10, null, null, null,
      'Le 10 du mois suivant le mois d’exercice : une seule déclaration porte l’ITS, la VPS et la déclaration CNSS (DGI). Le versement des cotisations se suit à part, sous le code CNSS-VERS. Reportée au jour ouvrable suivant si l’échéance tombe un week-end.',
      'La CNSS se sépare en deux obligations ; précisions du comptable — réunion du 19/08/2026'),
  CfbObligation('IS-1', 'Impôt sur les sociétés — 1er acompte', 'annuelle', 10, 2, 25, null, 'Premier des quatre acomptes trimestriels, assis sur l’impôt de l’exercice précédent divisé par quatre. Le 10 mars.', 'Précisions du comptable — réunion du 19/08/2026'),
  CfbObligation('IS-2', 'Impôt sur les sociétés — 2e acompte', 'annuelle', 10, 5, 25, null, 'Deuxième acompte trimestriel.', 'Précisions du comptable — réunion du 19/08/2026'),
  CfbObligation('IS-3', 'Impôt sur les sociétés — 3e acompte', 'annuelle', 10, 8, 25, null, 'Troisième acompte trimestriel.', 'Précisions du comptable — réunion du 19/08/2026'),
  CfbObligation('IS-4', 'Impôt sur les sociétés — 4e acompte', 'annuelle', 10, 11, 25, null, 'Quatrième acompte trimestriel.', 'Précisions du comptable — réunion du 19/08/2026'),
  CfbObligation('IS-SOLDE', 'Liquidation du solde de l’impôt sur les sociétés', 'annuelle', 30, 3, null, null, 'Le 30 avril de chaque année, PRÉALABLEMENT au dépôt des états financiers. Ajuste à la hausse ou à la baisse les acomptes versés l’exercice précédent.', 'Précisions du comptable — réunion du 19/08/2026'),
  CfbObligation('ETATS-FIN', 'Dépôt des états financiers', 'annuelle', 30, 3, null, null, 'Le 30 avril de l’année suivant l’exercice clos, après la liquidation du solde.', 'Précisions du comptable — réunion du 19/08/2026'),
  CfbObligation('PATENTE-DECL', 'Patente — déclaration prévisionnelle', 'annuelle', 31, 0, null, null, 'Date limite de la déclaration prévisionnelle de la patente.', 'Précisions du comptable — réunion du 19/08/2026'),
  CfbObligation('PATENTE-1', 'Patente — 1er acompte', 'annuelle', 10, 1, 50, 'Déclaration prévisionnelle au 31 janvier', 'Première moitié. La patente se paie une fois par an, avec possibilité de régler en deux tranches.', 'Précisions du comptable — réunion du 19/08/2026'),
  CfbObligation('PATENTE-2', 'Patente — solde', 'annuelle', 30, 3, 50, null, 'Seconde moitié, au 30 avril.', 'Précisions du comptable — réunion du 19/08/2026'),
  CfbObligation('CCIB-DECL', 'CCIB — déclaration prévisionnelle', 'annuelle', 31, 1, null, null, 'La déclaration prévisionnelle s’effectue à la FIN DU MOIS, avant le premier acompte.', 'Précisions du comptable — réunion du 19/08/2026'),
  CfbObligation('CCIB-1', 'CCIB — 1re tranche', 'annuelle', 10, 2, 50, 'Déclaration prévisionnelle en fin de mois', 'Contribution annuelle de 300 000 FCFA, réglée en deux tranches égales de 150 000 FCFA. Premier acompte le 10 mars (50 %).', 'Précisions du comptable — réunion du 19/08/2026'),
  CfbObligation('CCIB-2', 'CCIB — 2e tranche', 'annuelle', 10, 5, 50, null, 'Seconde tranche de 150 000 FCFA, le 10 juin (50 %).', 'Précisions du comptable — réunion du 19/08/2026'),
  CfbObligation('TVM', 'Taxe sur véhicules à moteur', 'annuelle', 30, 3, 100, null, 'Une fois par an, au plus tard le 30 avril.', 'Précisions du comptable — réunion du 19/08/2026'),
  CfbObligation('ORTB-RADIO', 'Redevance ORTB / Radio', 'annuelle', 30, 2, 100, null, 'Prélevée sur TOUS les salariés sans exception — 1 000 FCFA par agent, au mois de mars.', 'Précisions du comptable — réunion du 19/08/2026'),
  CfbObligation('ORTB-TELE', 'Redevance ORTB / Télé', 'annuelle', 30, 5, 100, null, 'Prélevée en SUS de la radio sur les salaires supérieurs à 60 000 FCFA — 3 000 FCFA par agent, au mois de juin.', 'Précisions du comptable — réunion du 19/08/2026'),
  // Placée en FIN de calendrier : la semence, le jeu et les échéances (ECH0001…) numérotent dans l'ordre du calendrier, et l'insérer plus haut aurait décalé
  // tous les identifiants existants. Le code CNSS reste celui de la DÉCLARATION (identifiant technique historique, paie M11 et alertes) ; le VERSEMENT porte
  // le code nouveau. Les deux partagent la famille « CNSS » (préfixe avant le premier trait d'union).
  CfbObligation('CNSS-VERS', 'CNSS, versement des cotisations', 'mensuelle', 15, null, 100, 'Déclaration unique déposée avant le versement',
      'Le 15 du mois suivant le mois d’exercice. Part patronale 16,4 %, part ouvrière 3,6 %. Reporté au jour ouvrable suivant si l’échéance tombe un week-end.',
      'Guides AfriCarrières et Rivermate — date NON ARRÊTÉE',
      nonArretee: true,
      motifNonArret: 'Le 15 vient de guides commerciaux ; la CNSS écrit « dans les quinze jours qui suivent la période ». À confirmer auprès de la CNSS avant d’arrêter la date.'),
];
/// La GRAINE du paramètre `fiscal.ccibMontant` (Baguidi, 10/11/2026) : aucun écran ne la lit directement, ils lisent la valeur en vigueur aux Paramètres.
const cfbCcibTotal = 300000;

/// Numérotation des documents (littéral de l'écran) : type, préfixe, format, séquence.
const cfbNumerotation = <(String, String, String, String)>[
  ('Facture normalisée', 'FN-2026-', 'FN-AAAA-NNNNN', 'Strictement séquentielle'),
  ('Facture pro-forma', 'PRO-2026-', 'PRO-AAAA-NNNNN', 'Indépendante'),
  ('Avoir', 'AV-2026-', 'AV-AAAA-NNNN', 'Strictement séquentielle'),
  ('Dossier patient', 'CBG', 'CBG/[n°]/[AA]', 'Par année civile'),
  ('Bon de commande', 'BC-2026-', 'BC-AAAA-NNNN', 'Par exercice'),
  ('Bon d’expression de besoins', 'BEB-2026-', 'BEB-AAAA-NNNN', 'Par exercice'),
  ('Bulletin de paie', 'BP-', 'BP-NNNNN', 'Par période de paie'),
  ('Écriture comptable', '[JOURNAL]-2026-', 'JJJ-AAAA-NNNNN', 'Par journal'),
];
const cfbEcranMecefConfig = 'mecef-config';

class CfbNotification {
  const CfbNotification(this.id, this.libelle, this.detail, this.destinataires, this.app, this.sms, this.mail);
  final String id, libelle, detail, destinataires;
  final bool app, sms, mail;
}

/// `NOTIFS` de cfg-notifications : un événement, ses destinataires et ses canaux par défaut.
const cfbNotifications = <CfbNotification>[
  CfbNotification('admission', 'Nouvelle admission', 'Alerte à l’admission d’un patient', 'Infirmiers, Direction médicale', true, false, false),
  CfbNotification('sortie', 'Sortie d’hospitalisation', 'Alerte à la caisse pour vérification du solde', 'Caisse, Infirmiers', true, false, false),
  CfbNotification('rupture', 'Rupture de stock', 'Produit passant sous le seuil d’alerte', 'Gestionnaire de stock, Pharmacie', true, true, false),
  CfbNotification('peremption', 'Péremption proche', 'Lot arrivant à échéance sous 90 jours', 'Pharmacie, Gestionnaire de stock', true, false, false),
  CfbNotification('resultat', 'Résultat de laboratoire disponible', 'Notification au médecin prescripteur', 'Médecins', true, true, false),
  CfbNotification('facture', 'Facture générée', 'Notification à la caisse et à la comptabilité', 'Caisse, Comptabilité', true, false, false),
  CfbNotification('commande', 'Commande à valider', 'Demande de validation', 'La Direction', true, false, true),
  CfbNotification('paie', 'Paie à valider', 'Soumission des bulletins à la Direction', 'Direction', true, false, true),
  CfbNotification('carte', 'Carte d’assurance expirée', 'Alerte à la facturation', 'Caisse', true, false, false),
  CfbNotification('mecef', 'Facture MECeF rejetée', 'Anomalie fiscale à corriger', 'Caisse, Comptabilité', true, false, true),
  CfbNotification('securite', 'Tentative de connexion infructueuse', 'Alerte de sécurité', 'Administrateur système', true, false, true),
  CfbNotification('sauvegarde', 'Échec de sauvegarde', 'Alerte technique', 'Administrateur système', true, true, true),
];

/// `NT.PROFILS_AUDIO` : (identifiant, libellé, volume, répétition, note).
const cfbProfilsAudio = <(String, String, double, int, String)>[
  ('silencieux', 'Silencieux', 0.0, 0, 'Aucun son. La cloche, le badge et les toasts continuent de fonctionner.'),
  ('discret', 'Discret', 0.4, 0, 'Un son court, jamais répété. Pour les postes en salle.'),
  ('standard', 'Standard', 1.0, 0, 'Son court pour l’information, son renforcé pour l’urgent.'),
  ('critique', 'Critique seulement', 1.0, 1, 'Seules les alertes graves sonnent, et elles se répètent une fois.'),
];
/// `NT.DEFAUTS`.
const cfbParamsNotifDefaut = <String, Object>{'visuel': true, 'son': true, 'profil': 'standard', 'volume': 0.8, 'temporisation': 30};

/// `S.COLLECTIONS_ESSENTIELLES` : ce que le vidage des jeux de test CONSERVE toujours.
const cfbEssentielles = <String>[
  'actes',
  'analyses',
  'produits',
  'assureurs',
  'fournisseurs',
  'comptes',
  'banques',
  'naturesFacture',
  'typesVersement',
  'modalitesVersement',
  'coupuresCaisse',
  'centresCouts',
  'secteurs',
  'postes',
  'personnel',
  // MODULE RH, lot 3 (Direction, 24/11/2026) : les affectations suivent le dossier du personnel ; les lignes de rémunération et les versions de la grille salariale sont écrites par la mère
  // seule (famille R), jamais vers un téléphone, chiffrées vers le relais. Les fiches reprises d'un agent fictif du jeu sont fictives (vidées avec lui).
  'affectations',
  'lignesRemuneration',
  'grillesSalariales',
  'soignants',
  'ressources',
  'souscripteurs',
  'garanties',
  'certificats',
  'typesPiece',
  'modelesCertificat',
  'catalogueTarifs',
  'objectifsPilotage',
  'valorisationsSage',
  'ambulances',
  'materiel',
  'prestataires',
  'comptesResultat',
  'utilisateurs',
  'rbac',
  'modulesActifs',
  'politiqueSecurite',
  'regimesTravail',
  'grillePrimes',
  'historiquePrimes',
  'baremeNS131',
  'historiqueBareme',
  'beneficiairesPrimes',
  'identiteLegale',
  'obligationsFiscales',
  'historiqueObligations',
  // La date d'installation du logiciel (Direction, 21/11/2026) : enregistrée une fois, versionnée, diffusée par la mère, conservée au vidage du jeu.
  'installationClinique',
  'situationsAib',
  'baremeAib',
  'parametresAib',
  // Le référentiel e-MCF de la DGI (24/11/2026) : versions datées, graine livrée en données, écrit par la mère, diffusé aux fileuls et au relais, conservé au vidage du jeu.
  'referentielsEmcf',
  // Les confirmations des taux fiscaux (CNSS, barème de l'AIB), compléments du 16/11/2026 : du paramétrage, diffusé par la mère, conservé au vidage du jeu.
  'confirmationsFiscales',
  'fichesDocumentaires',
  'examensLabo',
  'unitesLabo',
  'variablesLabo',
  'plagesReactif',
  'examensImagerie',
  'variablesImagerie',
  'pathologies',
  'modelesBadge',
  'modelesMessage',
  'enquetes',
  'emplacements',
  'audit',
];

/// L'ORGANISATION DE LA CLINIQUE que le vidage du jeu de démonstration ne touche JAMAIS (Direction, 23/11/2026) : les spécialités (et, avec elles, le méga-menu « Spécialités » et les services proposés
/// partout), les chambres et les lits sont de la CONFIGURATION de l'établissement, pas du jeu. Classées « activité » jusqu'au 23/11/2026, elles étaient archivées ou effacées avec lui : la Direction voyait
/// le menu se vider. (`secteurs`, `naturesFacture`, les paramètres, les modules actifs et les droits sont déjà dans [cfbEssentielles].) Liste À PART, et non ajoutée aux essentielles : celles-ci
/// définissent aussi ce que la mère DIFFUSE (famille R, « la mère seule écrit ») ; changer la propagation des spécialités n'est pas l'objet de cette correction. Une spécialité n'a pas de fiche fictive.
/// Poste : `cfbCollectionsConservees`. Mère : elle ne détient pas `specialites` (collection inconnue du moteur) et garde déjà `chambres` (essentielles du moteur).
// 23/11/2026 : les salles d'opération et les textes de consentement du bloc sont, eux aussi, de l'organisation de l'établissement (jamais vidés avec le jeu de démonstration).
// 23/11/2026 : les modèles de rapports éditables sont de la configuration de l'établissement (versions datées, jamais vidées avec le jeu de démonstration).
const cfbConfigurationOrganisation = <String>['specialites', 'chambres', 'lits', 'sallesBloc', 'textesConsentementBloc', 'modelesRapports', ...cfbConfigurationMereVague2];

/// Les collections CONSERVÉES (essentielles) dont certaines FICHES sont du jeu de démonstration : collection -> champ qui vaut `true` sur une fiche fictive.
/// Les prestataires externes voyagent comme de la configuration (décision du 14/11/2026), mais les douze vacataires « fictifs de démonstration » du jeu livré
/// n'ont rien à faire dans une clinique en service (Direction, 21/11/2026) : l'archivage du jeu les ARCHIVE (RG-14), la suppression physique les EFFACE.
/// Un prestataire réel (importé ou saisi, sans ce marquage) n'est JAMAIS touché. Donnée du dictionnaire : ajouter une collection ici suffit, aucun écran n'en tient la liste.
const cfbFichesDuJeuConservees = <String, String>{
  'prestataires': 'fictif',
  // Étendu le 21/11/2026 (Direction) : le jeu livré marque `fictif: true` toutes les fiches de ces référentiels (150 produits, 5 fournisseurs, 6 souscripteurs, 8 des 9 ambulances ; la neuvième, sans marquage, est réelle).
  'produits': 'fictif',
  'fournisseurs': 'fictif',
  'souscripteurs': 'fictif',
  'ambulances': 'fictif',
  // Étendu le 23/11/2026 (Direction : « vider les comptes utilisateurs système avec le jeu de démonstration ») : les 9 comptes du jeu, leurs agents rattachés (`personnel`) et les soignants dérivés.
  // Le poste ne retire JAMAIS le compte connecté ni un compte créé par l'installation (`cfbComptesARetirer`), et refuse de laisser la clinique sans administrateur actif.
  'utilisateurs': 'fictif',
  'personnel': 'fictif',
  'soignants': 'fictif',
  // Lot 3 du module RH (24/11/2026) : l'affectation et la ligne de rémunération reprises d'un agent fictif portent le même marquage.
  'affectations': 'fictif',
  'lignesRemuneration': 'fictif',
  // Jeu d'affectations complet (24/11/2026) : le poste « Assistant de Direction » ajouté à l'organigramme du jeu est marqué fictif (absent de la fiche de la clinique) ; il ne part
  // ni dans un build sans jeu ni dans une clinique en service. Les postes réels de l'organigramme (sans marquage) ne sont jamais touchés.
  'postes': 'fictif',
};

/// Les collections d'ACTIVITÉ que le poste crée À L'USAGE, absentes de `Magasin.collectionsDuJeu` (aucun fichier de jeu à livrer) : sans cette liste, ni l'archivage
/// ni le vidage ne les voyaient (une clôture d'exercice, une facture à une entreprise, un comptage d'inventaire survivaient à la mise en production).
/// Ni essentielles ni techniques : elles suivent le sort de l'activité.
const cfbActiviteHorsJeu = <String>[
  'archivesExercice',
  'clotures',
  'comptagesInventaire',
  'facturesTiers',
  'avoirsTiers',
  'lotsImport',
  'demandesImport',
  'piecesMisesDeCote',
  'piecesMobile',
  'propositionsPlanning',
  // Le rapprochement Mobile Money (23/11/2026) : naît vide, aucun fichier de jeu ; le vidage et l'archivage du jeu de démonstration le voient.
  'rapprochementsVersement',
  // Les instantanés datés du stock (23/11/2026) : naissent du lot du soir de la mère, aucun fichier de jeu ; le vidage et l'archivage du jeu de démonstration les voient.
  'instantanesStock',
  // La caisse par sessions (23/11/2026) : sessions, mouvements (remboursements, alimentations) et bons de retour naissent vides, sans fichier de jeu.
  'sessionsCaisse',
  'mouvementsCaisse',
  'bonsRetour',
  // La programmation du bloc (23/11/2026) : les interventions et les consentements signés sont de l'ACTIVITÉ ; ils naissent vides, aucun fichier de jeu ; le vidage et l'archivage du jeu de démonstration les voient.
  // Les salles d'opération et les textes de consentement sont de la configuration de l'établissement : voir [cfbConfigurationOrganisation].
  'interventionsBloc',
  'consentementsBloc',
  // Les éléments de référence (23/11/2026) : allergies, antécédents, natures de visite ; naissent de l'amorçage de l'écran « Éléments médicaux » ou d'une saisie libre, aucun fichier de jeu.
  'elementsReference',
  'sortiesAvisMedical',
  // Les documents comptables numérisés (01/12/2026) : naissent à l'usage (factures, chèques, reçus scannés), aucun fichier de jeu ; le vidage et l'archivage du jeu les voient.
  'documentsComptables',
  // Pharmacie & stocks (Direction, 06/12/2026) : les dotations internes et les ventes au comptoir naissent à l'usage, aucun fichier de jeu.
  'dotations',
  'ventesComptoir',
  // Passe d'intégration de la vague 2 (07/12/2026) : les collections d'activité nées à l'usage des chantiers du 06/12 et du 07/12 (aucun fichier de jeu) suivent le sort de l'activité.
  'plagesBloquees',
  'notesService',
  'reclamations',
  'favorisEtats',
  'reglagesEtats',
  'modelesRequetes',
  'bonsPriseEnCharge',
  'droitsAssurancePersonnel',
  'ayantsDroitPersonnel',
  'bonsPersonnel',
  'demandesRemboursement',
  'sanctionsDisciplinaires',
  'evenementsCarriere',
  'formationsPersonnel',
  'operationsHygiene',
  'avenantsContrat',
  'campagnesEvaluation',
  'vacationsPrestataires',
  'publicationsPlanning',
  'lotsPrimes',
  'primesVariables',
  'lotsBadges',
  'piecesPersonnel',
];

/// LES COLLECTIONS D'ACTIVITÉ DE LA VAGUE 2 QUI VOYAGENT ENTRE POSTES (passe d'intégration, 07/12/2026) : fiches descriptives (famille A de la mère, fusion champ à champ), jamais vers un
/// téléphone (donnée médicale, financière ou du personnel). Une seule liste, lue par le pont du poste (`collectionsActivite`), par la table des familles de la mère et par son exclusion
/// des téléphones. Restent PROPRES au poste, par décision motivée : les favoris des états (`favorisEtats`, choix de l'agent) ; les notifications (`notifications` : chaque poste les DÉDUIT
/// des mêmes données, les synchroniser les doublerait) ; le lot de primes (`lotsPrimes` : sa validation doit être écrite par la mère seule, genre de dépôt à créer). Les publications du
/// planning, versions immuables, voyagent en AJOUT SEUL ([cfbActiviteSynchroniseeAjoutSeul]).
const cfbActiviteSynchroniseeVague2 = <String>[
  'plagesBloquees',
  'notesService',
  'reclamations',
  'reglagesEtats',
  'modelesRequetes',
  'bonsPriseEnCharge',
  'dotations',
  'ventesComptoir',
  'droitsAssurancePersonnel',
  'ayantsDroitPersonnel',
  'bonsPersonnel',
  'demandesRemboursement',
  'sanctionsDisciplinaires',
  'evenementsCarriere',
  'formationsPersonnel',
  'operationsHygiene',
  'avenantsContrat',
  'campagnesEvaluation',
  'vacationsPrestataires',
  'primesVariables',
  'lotsBadges',
  'piecesPersonnel',
  // Relevé du module Configuration (07/12/2026) : collections écrites par les modules et déclarées nulle part. Caisse (remboursements, guichets et plafonds de décaissement, et ce que le
  // parcours de caisse écrit : ordonnances, demandes d'analyses et d'imagerie), assurances (factures à la compagnie, relances), RH (contrats, évaluations, événements, participations, fiches de
  // poste, badges, types de vacation), agenda et administration (file d'attente, réunions). Limite connue : deux postes hors ligne peuvent tirer le même numéro de facture à la compagnie
  // (aucune plage de numéros par poste pour cette série) ; rien n'est renuméroté en silence.
  'remboursements',
  'guichetsCaisse',
  'plafondsDecaissementCaisse',
  'ordonnances',
  'demandesAnalyses',
  'demandesImagerie',
  'facturesMere',
  'relances',
  'contrats',
  'evaluations',
  'evenements',
  'participations',
  'fichesPoste',
  'badges',
  'typesVacation',
  'fileAttente',
  'reunions',
];

/// Les collections d'activité en AJOUT SEUL (famille B de la mère) : une version écrite ne se modifie jamais ; republier = ajouter la version suivante. Jamais vers un téléphone.
const cfbActiviteSynchroniseeAjoutSeul = <String>['publicationsPlanning'];

/// LA CONFIGURATION AJOUTÉE LE 07/12/2026 (Configuration v2), écrite par la MÈRE seule (famille R) et diffusée aux postes : les catégories BI-RADS de l'imagerie et les validations
/// des paramètres versionnés (ajout seul : une validation porte sur UNE version, elle ne se réécrit pas). Jamais vers un téléphone. Conservées au vidage du jeu de démonstration.
/// Finitions du 07/12/2026 : les caractéristiques versionnées des fiches acte et analyse (`caracteristiquesCatalogue`, ajout seul : une modification est une nouvelle version datée).
/// LE JETON e-MECeF DE LA CLINIQUE (décision de l'utilisateur, 10/12/2026 : un seul e-MCF et un seul jeton pour toute la clinique) : `secretsEmecef` (= `mecefColSecrets`), saisi UNE
/// fois à la mère, diffusé aux postes desktop par ce canal de configuration (famille R, enveloppe chiffrée de la clinique), jamais vers un téléphone, jamais journalisé.
const cfbConfigurationMereVague2 = <String>['categoriesBirads', 'validationsParametres', 'caracteristiquesCatalogue', 'secretsEmecef'];

/// LA LIVRAISON SANS JEU VIDE AUSSI LES DONNÉES CHIFFRÉES DE CLINIQUE (Direction, 24/11/2026) : tarifs, catalogues, grilles, barèmes, plages, assureurs et garanties, emplacements.
/// Ces collections sont de la configuration, mais leur CONTENU est celui de la clinique d'origine (prestations, analyses, imageries, garanties, parc technique) :
/// une clinique en service le recharge par l'écran d'import (ou le saisit). Le jeu complet les porte toujours (tests, démonstration) et `docs/donnees-livrees/` les garde en classeurs xlsx
/// (`apps/poste/tool/exporter_jeu_xlsx.dart`). Une seule table : `LivraisonJeu.epurer` (poste) la lit ; la structure (plan comptable, rôles, modules, taxes, modèles, types, natures, coupures)
/// reste livrée. Les référentiels statiques `analyses` et `garanties` (fichier `referentiels.json`) suivent ([cfbReferentielsLivresVides]).
const cfbCollectionsLivreesVides = <String>[
  'actes',
  'analyses',
  'tarifs',
  'versionsTarif',
  'catalogueTarifs',
  // RETIRÉS DE CETTE TABLE (Direction, 06/12/2026 : la liste « Analyse demandée » du laboratoire s'affichait vide) : `examensLabo`, `variablesLabo` et `plagesReactif` sont LIVRÉS,
  // tels que le jeu les porte (rien d'inventé ; une valeur de référence ou une plage marquée « à valider » le reste). La grille `analyses` était déjà gardée (02/12/2026).
  // RETIRÉS DE CETTE TABLE (Direction, 06/12/2026 : la liste des examens d'imagerie s'affichait vide) : `examensImagerie` et `variablesImagerie` sont LIVRÉS.
  // Sur un poste installé, la liste « Examen » de « Nouveau compte rendu » (échographie, radiographie, mammographie, scanner, IRM) était muette, alors que l'exception du
  // 02/12/2026 ([cfbFamillesTarifLivrees] : IMAGERIE) livrait déjà leurs TARIFS : un prix sans l'examen qu'il tarifie. Le catalogue et ses variables se modifient à
  // « Configuration > Imagerie » et se rechargent par l'import « catalogue-imagerie ».
  'assureurs',
  'garanties',
  'ambulances',
  'materiel',
  'emplacements',
  // 25/11/2026 (Direction : « exporter les types de pièces et leurs textes, puis VIDER le jeu livré ») : un poste neuf n'a AUCUN type de pièce certifiante ; ils se rechargent par l'import
  // « types-piece » (classeur `docs/donnees-livrees/types-pieces-certifiantes.xlsx`). Le jeu complet du dépôt n'en porte plus non plus.
  'typesPiece',
  // GARDÉS (Direction, 24/11/2026, « on les garde, on peut les modifier ») : `grillePrimes` et `historiquePrimes`, `baremeNS131` et `historiqueBareme`, `objectifsPilotage`
  // restent livrés ; ils se modifient à leur écran (versionné daté, motif, geste réservé). Ils ne sont plus dans cette table.
];

/// EXCEPTION À LA TABLE CI-DESSUS (Direction, 02/12/2026 : « les onglets Séjours et forfaits et Examens médico-techniques du catalogue tarifaire sont vides ») : ces trois collections sont
/// listées vides, mais la livraison sans jeu en GARDE une part, celle des familles de [cfbFamillesTarifLivrees] : la journée d'hospitalisation par type de chambre (`HO01` à `HO03`),
/// les analyses de la grille de la clinique et leurs prix (provisoires ou proposés, tels que le jeu les porte, jamais inventés), l'imagerie tarifée. Les autres familles (consultations, actes,
/// AMI, gynéco, certificats) restent vidées. `analyses` garde toutes ses fiches ; `versionsTarif` ne garde que les versions des prestations gardées.
const cfbCollectionsLivreesFiltrees = <String>['tarifs', 'versionsTarif', 'analyses'];

/// Les familles de prestations dont la livraison sans jeu garde les lignes tarifées (voir [cfbCollectionsLivreesFiltrees]).
const cfbFamillesTarifLivrees = <String>['HOSPITALISATION', 'LABO', 'IMAGERIE'];

/// Les référentiels statiques de `referentiels.json` que la livraison sans jeu vide : `analyses` (liste). `typesChambre` (standard, VIP, VVIP : libellés sans prix) et `paramFiscal` restent.
/// Le barème de remboursement (`garanties`, « Conditions d’utilisation de la prise en charge », Cotonou, 18/06/2026) est LIVRÉ depuis le 11/12/2026 (demande de l’utilisateur, document fourni) :
/// il sert de MODÈLE à la saisie d’une convention (« Saisir la grille depuis le barème de référence »), il ne pose aucune garantie à lui seul.
const cfbReferentielsLivresVides = <String>['analyses'];

/// `true` si la fiche est une fiche FICTIVE du jeu d'une collection conservée ([cfbFichesDuJeuConservees]).
bool cfbEstFicheDuJeuConservee(String collection, Map<String, Object?> fiche) {
  final champ = cfbFichesDuJeuConservees[collection];
  return champ != null && fiche[champ] == true;
}

/// `S.CHAMPS_DE_TEST_CONSERVES` : les valeurs de démonstration que le vidage retire des collections CONSERVÉES (la rémunération du personnel).
const cfbChampsDeTestConserves = <String, List<String>>{
  'personnel': ['salaireBase', 'categorie', 'cnss'],
};

/// `S.libelleCollection` pour les collections du jeu du poste : (module, entité) — « — » / nom technique si la table de la maquette n'en porte pas.
const cfbLibellesCollections = <String, (String, String)>{
  // Passe d'intégration (07/12/2026) : les collections nées des chantiers du 06/12 et du 07/12.
  'plagesBloquees': ('M2', 'Créneaux bloqués de l’agenda'),
  'categoriesBirads': ('M2', 'Catégories BI-RADS'),
  'caracteristiquesCatalogue': ('CFG', 'Caractéristiques des actes et analyses'),
  'notesService': ('M13', 'Notes de service'),
  'reclamations': ('M13', 'Réclamations'),
  'reglagesEtats': ('RAP', 'Réglages des états'),
  'modelesRequetes': ('RAP', 'Requêtes sauvegardées'),
  'favorisEtats': ('RAP', 'États favoris'),
  'bonsPriseEnCharge': ('M9', 'Bons de prise en charge'),
  'demandesRemboursement': ('M8', 'Demandes de remboursement'),
  'guichetsCaisse': ('M8', 'Guichets de caisse'),
  'plafondsDecaissementCaisse': ('M8', 'Plafonds de décaissement'),
  'droitsAssurancePersonnel': ('M10', 'Droits à l’assurance du personnel'),
  'ayantsDroitPersonnel': ('M10', 'Ayants droit du personnel'),
  'bonsPersonnel': ('M10', 'Bons du personnel'),
  'publicationsPlanning': ('M10', 'Publications du planning'),
  'lotsPrimes': ('M10', 'Lots de primes'),
  'primesVariables': ('M10', 'Primes variables'),
  'lotsBadges': ('M10', 'Lots de badges'),
  'piecesPersonnel': ('M10', 'Pièces du personnel'),
  'sanctionsDisciplinaires': ('M10', 'Sanctions disciplinaires'),
  'evenementsCarriere': ('M10', 'Événements de carrière'),
  'formationsPersonnel': ('M10', 'Formations et congrès'),
  'operationsHygiene': ('M10', 'Opérations d’hygiène'),
  'avenantsContrat': ('M10', 'Avenants aux contrats'),
  'campagnesEvaluation': ('M10', 'Campagnes d’évaluation'),
  'vacationsPrestataires': ('M10', 'Vacations des prestataires'),
  'validationsParametres': ('CFG', 'Validations des paramètres'),
  'accouchements': ('M4', 'Accouchements'),
  'actes': ('CFG', 'Catalogue des actes'),
  'administrations': ('M3', 'Administrations de traitement'),
  'admissions': ('M3', 'Admissions'),
  'ambulance': ('M13', 'Ambulance'),
  'ambulances': ('M13', 'Répertoire des ambulances'),
  'analyses': ('M5', 'Catalogue des analyses'),
  'antecedents': ('—', 'antecedents'),
  'appels': ('—', 'appels'),
  'assurancesPersonnel': ('M10', 'Assurances du personnel'),
  'assureurs': ('M9', 'Compagnies d’assurance'),
  'audit': ('M14', 'Journal d’audit'),
  'avances': ('M11', 'Avances'),
  'avoirs': ('M8', 'Avoirs'),
  'badges': ('M10', 'Badges du personnel'),
  'banques': ('M12', 'Comptes de trésorerie'),
  'specialites': ('M2', 'Spécialités de la clinique'),
  'conventionsVisites': ('M2', 'Conventions de visites de médecine du travail'),
  'baremeAib': ('M12', 'Barème de l’AIB (versions)'),
  'parametresAib': ('CFG', 'Paramètres de l’AIB (base, branchement IFU, validations)'),
  'referentielsEmcf': ('CFG', 'Référentiel e-MCF de la DGI (types de facture, groupes de taxe, modes de paiement)'),
  'fichesDocumentaires': ('CFG', 'Fiches documentaires (cartouche et grille de l’organigramme)'),
  'fichesAide': ('CFG', 'Fiches d’aide de l’assistant'),
  'documentsFiscaux': ('M12', 'Documents fiscaux déposés (liasse, classeur)'),
  'situationsAib': ('M12', 'Situations de l’acheteur (AIB)'),
  'confirmationsFiscales': ('CFG', 'Confirmations des taux fiscaux (CNSS, VPS, barèmes de l’ITS et de l’AIB)'),
  'baremeNS131': ('M10', 'Barème d’évaluation'),
  'besoins': ('M7', 'Bons de besoins'),
  'budgets': ('M12', 'Budgets'),
  'bulletins': ('M11', 'Bulletins de paie'),
  'catalogueTarifs': ('CFG', 'Catalogue tarifaire'),
  'centresCouts': ('M12', 'Centres de coûts'),
  'certificats': ('CFG', 'Certificats médicaux'),
  'chambres': ('—', 'chambres'),
  'checklistsBloc': ('M3', 'Check-listes du bloc'),
  'sallesBloc': ('M3', 'Salles d’opération'),
  'interventionsBloc': ('M3', 'Interventions programmées au bloc'),
  'consentementsBloc': ('M3', 'Consentements éclairés du bloc'),
  'textesConsentementBloc': ('M3', 'Textes de consentement du bloc'),
  'modelesRapports': ('RAP', 'Modèles de rapports'),
  'clichesImagerie': ('M2', 'Clichés d’échographie'),
  'commandes': ('M7', 'Commandes'),
  'comptagesInventaire': ('M6', 'Comptages d’inventaire importés'),
  'comptes': ('M12', 'Plan comptable'),
  'conges': ('M10', 'Congés'),
  'constantes': ('—', 'constantes'),
  'consultations': ('M2', 'Consultations et rendez-vous'),
  'contrats': ('M10', 'Contrats'),
  'contreReferences': ('M1', 'Fiches de contre-référence'),
  'courriers': ('M13', 'Courriers'),
  'couverturesAssurance': ('M9', 'Couvertures d’assurance (historique)'),
  'cpa': ('M3', 'Consultations pré-anesthésiques'),
  'cpon': ('M4', 'Consultations post-natales'),
  'crAnesthesie': ('M3', 'Comptes rendus d’anesthésie'),
  'crMaternite': ('M4', 'Comptes rendus de maternité'),
  'crOperatoires': ('M3', 'Comptes rendus opératoires'),
  'deces': ('M4', 'Décès'),
  'demandesAnalyses': ('M5', 'Demandes d’analyses'),
  'demandesImagerie': ('M2', 'Demandes d’imagerie'),
  'depenses': ('M12', 'Dépenses de trésorerie'),
  'dispensations': ('M6', 'Dispensations'),
  'dotations': ('M6', 'Dotations internes de la pharmacie'),
  'ventesComptoir': ('M6', 'Ventes au comptoir de la pharmacie'),
  'documents': ('GED', 'Bibliothèque documentaire'),
  'documentsPatient': ('M1', 'Documents numérisés du patient'),
  'donneurs': ('M5', 'Donneurs'),
  'dossiersConsultation': ('M1', 'Dossiers de consultation'),
  'dossiersObstetricaux': ('M4', 'Dossiers obstétricaux'),
  'echeancesFiscales': ('M12', 'Échéances fiscales'),
  'ecritures': ('M12', 'Écritures'),
  'emplacements': ('M6', 'Emplacements de rangement'),
  'enquetes': ('M13', 'Modèles d’enquête'),
  'evaluations': ('M10', 'Évaluations'),
  'evenements': ('M10', 'Événements du personnel'),
  'evenementsEtablissement': ('M13', 'Événements de l’établissement'),
  'examensImagerie': ('CFG', 'Catalogue des examens d’imagerie'),
  'examensLabo': ('M5', 'Catalogue des examens'),
  'executionsTaches': ('—', 'executionsTaches'),
  'exercices': ('—', 'exercices'),
  'factures': ('M8', 'Factures'),
  'facturesFournisseurs': ('M7', 'Factures fournisseurs'),
  'facturesMere': ('M9', 'Factures mères d’assurance'),
  'fichesPoste': ('M10', 'Fiches de poste'),
  'fichesReference': ('M1', 'Fiches de référence'),
  'fichiersSauvegarde': ('—', 'fichiersSauvegarde'),
  'fileAttente': ('M2', 'File d’attente'),
  'fournisseurs': ('M7', 'Fournisseurs'),
  'garanties': ('M9', 'Garanties de prise en charge'),
  'grillePrimes': ('M10', 'Grille des primes'),
  'grossesses': ('M4', 'Suivi CPN & carte maternelle'),
  'heuresSup': ('M11', 'Heures supplémentaires'),
  'historiqueBareme': ('M10', 'Versions antérieures du barème'),
  'historiquePrimes': ('M10', 'Versions antérieures de la grille des primes'),
  'immobilisations': ('M12', 'Immobilisations'),
  'inventaires': ('M6', 'Inventaires'),
  'jetonsEnquete': ('M13', 'Liens de partage des enquêtes'),
  'lits': ('—', 'lits'),
  'livraisons': ('M7', 'Livraisons'),
  'lots': ('M6', 'Lots'),
  'materiel': ('M13', 'Parc technique'),
  'missions': ('M10', 'Ordres de mission'),
  'modelesBadge': ('M10', 'Modèles de badge'),
  'modelesMessage': ('CFG', 'Modèles de message'),
  'modulesActifs': ('CFG', 'Activité des modules'),
  'modulesManifeste': ('—', 'modulesManifeste'),
  'mouvements': ('M6', 'Mouvements de stock'),
  'naissances': ('M4', 'Naissances'),
  'naturesFacture': ('CFG', 'Natures de facture'),
  'typesVersement': ('CFG', 'Types de versement'),
  'modalitesVersement': ('CFG', 'Modalités de versement'),
  'versements': ('M8', 'Versements'),
  'rapprochementsVersement': ('M8', 'Rapprochements Mobile Money'),
  'instantanesStock': ('M6', 'Instantanés datés du stock'),
  'sessionsCaisse': ('M8', 'Sessions de caisse'),
  'mouvementsCaisse': ('M8', 'Mouvements de caisse'),
  'bonsRetour': ('M8', 'Bons de retour'),
  'coupuresCaisse': ('CFG', 'Coupures de caisse'),
  'elementsReference': ('M1', 'Éléments de référence (allergies, antécédents, natures de visite)'),
  'notifications': ('M14', 'Notifications'),
  'objectifsPilotage': ('M12', 'Objectifs et seuils du pilotage'),
  'observations': ('M3', 'Mises en observation'),
  'ordonnances': ('M2', 'Ordonnances'),
  'participations': ('M10', 'Participations aux événements'),
  'partogrammes': ('M4', 'Partogrammes'),
  'pathologies': ('M2', 'Référentiel des pathologies'),
  'patients': ('M1', 'Patients'),
  'personnel': ('M10', 'Personnel'),
  'affectations': ('M10', 'Affectations de poste (versions)'),
  'lignesRemuneration': ('M10', 'Lignes de rémunération'),
  'grillesSalariales': ('M10', 'Grille salariale (versions datées)'),
  'pieces': ('M1', 'Pièces certifiantes délivrées'),
  'plagesReactif': ('M5', 'Plages de référence par lot de réactif'),
  'planAnnuel': ('M13', 'Plan de travail annuel — actions'),
  'plansTravail': ('M13', 'Plan de travail annuel — versions du plan'),
  'ptaAxes': ('M13', 'Plan de travail annuel — axes'),
  'ptaEtats': ('M13', 'Plan de travail annuel — états d’avancement'),
  'ptaFinancements': ('M13', 'Plan de travail annuel — sources de financement'),
  'planificationFamiliale': ('M4', 'Planification familiale'),
  'planning': ('M10', 'Planning'),
  'poches': ('M5', 'Banque de sang'),
  'postes': ('CFG', 'Postes de l’organigramme'),
  'prescriptions': ('M2', 'Prescriptions'),
  'presences': ('M10', 'Présences'),
  'prestataires': ('M10', 'Prestataires'),
  'pretsEtudes': ('M11', 'Prêts et avances'),
  'produits': ('M6', 'Produits et médicaments'),
  'ptme': ('M4', 'Registre PTME'),
  'pvReceptions': ('M7', 'PV de réception'),
  'rappels': ('CFG', 'Rappels'),
  'rapportsMedicaux': ('M3', 'Rapports médicaux'),
  'rapprochements': ('M12', 'Rapprochements bancaires'),
  'rbac': ('M14', 'Rôles et permissions'),
  'decisionsDroits': ('M14', 'Décisions de droits'),
  'validationsDeposees': ('M13', 'Validations déposées par un fileul'),
  'regimesTravail': ('M10', 'Régimes de travail par catégorie'),
  'registreSONU': ('M4', 'Registre SONUB / SONUC'),
  'relances': ('M9', 'Relances'),
  'releves': ('M3', 'Relevés de constantes au lit du patient'),
  'remboursements': ('M8', 'Remboursements'),
  'rendezvous': ('—', 'rendezvous'),
  'reponsesEnquetes': ('M13', 'Réponses d’enquête'),
  'ressources': ('CFG', 'Ressources graphiques'),
  'resultatsImagerie': ('M2', 'Comptes rendus d’imagerie'),
  'reunions': ('M13', 'Réunions'),
  'rolesBase': ('—', 'rolesBase'),
  'scoresGlasgow': ('M3', 'Scores de Glasgow'),
  'fonctions': ('CFG', 'Fonctions des agents'),
  'secteurs': ('CFG', 'Secteurs de la clinique'),
  'soignants': ('M14', 'Prescripteurs et exécutants de soins'),
  'soins': ('M3', 'Soins'),
  'soinsCuratifsMaternite': ('M4', 'Soins curatifs & urgences maternité'),
  'souscripteurs': ('M9', 'Souscripteurs'),
  'suiviMaternite': ('M4', 'Suivi maternité'),
  'support': ('M2', 'Registre des appels'),
  'surveillancesTransfusion': ('M3', 'Surveillances transfusionnelles'),
  'taches': ('CFG', 'Files d’attente'),
  'tachesPlanifiees': ('—', 'tachesPlanifiees'),
  'tentativesConnexion': ('M14', 'Tentatives de connexion refusées'),
  'transferts': ('M6', 'Transferts'),
  'tarifs': ('CFG', 'Prestations tarifées'),
  'typesPiece': ('CFG', 'Types de pièces certifiantes'),
  'modelesCertificat': ('CFG', 'Modèles de texte des certificats (versions datées)'),
  'unitesLabo': ('M5', 'Unités de mesure'),
  'utilisateurs': ('M14', 'Utilisateurs'),
  'valorisationsSage': ('M6', 'Valorisations de la reprise de stock'),
  'variablesImagerie': ('CFG', 'Variables des comptes rendus d’imagerie'),
  'variablesLabo': ('M5', 'Variables et valeurs de référence'),
  'visites': ('—', 'visites'),
  'versionsTarif': ('CFG', 'Versions de prix'),
  'visitesHospi': ('—', 'visitesHospi'),
};

/// `NOYAU` de cfg-modules : les modules qui ne se ferment pas, et pourquoi.
const cfbNoyau = <String, String>{
  'CFG': 'porte cet interrupteur — un interrupteur qui se coupe lui-même ne se rallume plus',
  'DASH': 'porte la page d’accueil de chaque rôle — la fermer laisserait la connexion sans destination',
};
