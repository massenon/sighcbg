/// LES GESTES RÉSERVÉS : un droit PAR GESTE, porté par la fiche de rôle (lot B, Direction du 13/11/2026).
///
/// Un geste qui engage un professionnel nommé n'est pas une liste de rôles écrite dans un écran : c'est un droit de la fiche `rbac` du rôle
/// (`droitsGestes.<geste>`, vrai ou faux), accordé PAR RÔLE (jamais par agent), que le référentiel ci-dessous ne donne d'origine qu'à la liste `rolesDefaut`.
/// Même mécanisme que les catégories de données sensibles ([DroitsSensibles]) : évalué À CHAQUE appel depuis les fiches, rien n'est mis en cache, une décision
/// prise à l'instant vaut à la lecture suivante, sans redémarrage.
///
///  * UNE SURCHARGE ACCORDE AUTANT QU'ELLE RETIRE : `true` accorde (même à un rôle absent de `rolesDefaut`, l'administrateur système compris), `false` retire
///    (même au rôle d'origine), absent suit l'origine ;
///  * « un rôle sans fiche a tous les droits » vaut pour les ÉCRANS, jamais pour un geste réservé : l'administrateur système, qui n'a pas de fiche, n'a donc PAS
///    ce droit d'origine, et aucune exception de nom de rôle n'est écrite nulle part ;
///  * un rôle archivé n'a aucun geste, un écran ou un module fermé retire le geste à TOUS les rôles ;
///  * le droit n'ouvre PAS l'écran du geste : l'écran se règle à part (« Régler écran par écran »).
library;

import 'a_chaud.dart' show surchargesParRole;

/// Un geste réservé : son identifiant (clé du droit), ce qu'il autorise, l'écran qui le porte et les rôles qui le détiennent d'origine.
class GesteReserve {
  const GesteReserve(
      {required this.id, required this.libelle, required this.module, required this.ecran, required this.rolesDefaut, this.aide = '', this.suitEcran = false});
  final String id;
  final String libelle;
  final String module;

  /// L'écran qui porte le geste ; vide quand il s'exerce sur plusieurs écrans du module (le geste suit alors l'activité du MODULE) ou sur tous ([suitEcran]).
  final String ecran;

  /// Les rôles qui détiennent le geste sans aucune décision. Un rôle créé en exploitation n'y figure pas : il part de zéro.
  final List<String> rolesDefaut;
  final String aide;

  /// Un geste TRANSVERSE, sans écran propre (`ecran` vide) : sans décision, il suit la LECTURE de l'écran où il s'exerce (`DroitsGestes.peutSurEcran`). Une décision de la
  /// clinique l'accorde ou le retire au rôle pour TOUS les écrans.
  final bool suitEcran;
}

/// Valider un seuil de variation brutale du laboratoire : au Biologiste médical d'origine (réponse de la Direction du 13/11/2026).
const String gesteValiderSeuil = 'valider_seuil_labo';

/// Valider un seuil de variation PAR INTÉRIM, avec la fonction de technicien de laboratoire : la fonction est portée par le rôle du Biologiste médical, et non
/// par un rôle propre. Personne ne le détient d'origine (le technicien est exclu par défaut) ; l'accorder au rôle sous lequel le technicien se connecte l'ouvre
/// à ses techniciens. Il s'ajoute à [gesteValiderSeuil] : il ne le remplace pas.
const String gesteValiderSeuilInterim = 'valider_seuil_labo_interim';

/// Décider un changement de prix (Oui ou Non) à « Tarifs et prix » : un geste de la matrice (lot TAR, PRD-TARIFS). Origine : l'administrateur, la DAF et la Direction ;
/// une fiche de rôle accorde ou retire. Proposer reste le droit d'ÉDITER l'écran.
const String gesteDeciderPrix = 'tarif_decider';

/// VALIDER À DISTANCE (décision AD du 23/11/2026, confirmée le soir) : sur un poste rattaché, un « Oui » vaut PROPOSITION (même celui de la Direction) ; ce geste réservé permet en plus de
/// déposer une DÉCISION SIGNÉE (auteur, rôle, date, motif, empreinte) que la MÈRE applique sous le rôle de l'auteur, après avoir contrôlé ce droit chez elle. Origine : la Direction.
const String gesteValiderADistance = 'valider_a_distance';

/// Dater un prix dans le PASSÉ (T6, Direction) : la DAF et la Direction seulement d'origine, avec motif ; refusé dès qu'une pièce a utilisé la prestation depuis la date.
const String gesteDaterPrixPasse = 'tarif_dater_passe';

/// Proposer un changement de PRIX D'ACHAT d'un produit à « Référentiel produits » (bouton « Changer le prix d'achat », Direction du 16/11/2026) : ce n'est plus le simple droit
/// d'éditer l'écran. Le caissier modifie la fiche d'un produit (stock détail) mais n'a aucune raison métier de proposer un prix d'achat. Origine : le gestionnaire de stock, la DAF et
/// l'administrateur. S'ajoute au droit d'éditer l'écran (il ne l'ouvre pas) ; ne touche ni la réception d'achat ni l'importation des prix d'achat, qui ont leur propre droit.
const String gesteProposerPrixAchat = 'tarif_proposer_achat';

/// EXPORTER les lignes d'un tableau en fichier (.xlsx, CSV) (Q39, Direction du 15/11/2026 ; séparé de l'impression le 16/11/2026, section 7) : un droit réglable PAR RÔLE.
/// Sans décision, il suit la lecture de l'écran (les rôles qui LISENT l'écran exportent) ; une décision l'accorde ou le retire au rôle pour tous les écrans. Il s'applique à
/// la SORTIE : le fichier ne porte que ce que l'écran montre.
const String gesteExporter = 'export_tableau';

/// IMPRIMER depuis un tableau (la sélection cochée ou tout le filtre, en un tableau unique ou en pièces complètes, une par page) : un droit DISTINCT de l'export (Direction,
/// 16/11/2026, section 7 : « deux droits séparés »). Même mécanique que [gesteExporter] : sans décision, il suit la lecture de l'écran ; une décision de fiche l'accorde ou le
/// retire au rôle pour tous les écrans. Retirer l'un ne retire pas l'autre.
const String gesteImprimerTableau = 'imprimer_tableau';

/// RÉGLER LA LIMITE de lignes par export (`export.limiteLignes`, Direction, 16/11/2026, section 7) : un geste réservé réglable, et non le seul droit d'éditer l'écran des
/// paramètres. Origine PROPOSÉE (à valider par la Direction) : l'administrateur et la Directrice Administrative ; une fiche de rôle l'accorde ou le retire.
const String gesteReglerLimiteExport = 'export_regler_limite';
/// LE CIRCUIT DE CLÔTURE (Q1 et Q2 de la Direction de Baguidi, 17/11/2026) : démarrer la clôture, clôturer définitivement, reprendre la saisie et rouvrir un exercice sont UN geste réservé de
/// la fiche de rôle, accordé par rôle et réglable. Origine : l'administrateur et la Directrice Administrative. Le droit ne dispense JAMAIS de la séparation des personnes : celui qui a démarré la
/// clôture ne la clôture pas (le moteur compare l'identifiant de l'agent), sauf pour qui détient aussi [gesteClotureSeul], et un rôle sans ce droit ne démarre ni ne clôture.
///
/// DÉCISION AG de la Direction (23/11/2026, reprise du projet d'origine) : le droit va à l'administrateur, à la Directrice Administrative, au COMPTABLE et à la Direction (le comptable n'en
/// était pas exclu, la séparation « jamais celui qui a démarré » ne vaut plus pour lui, voir [gesteClotureSeul]). L'identifiant technique reste `cloture_circuit` (on ne renomme pas un identifiant) ;
/// c'est le droit « régler le circuit de clôture » de la décision.
const String gesteCircuitCloture = 'cloture_circuit';

/// DÉMARRER ET CLÔTURER SEUL (AG, Direction, 23/11/2026) : un comptable PEUT démarrer la clôture d'un exercice et la prononcer lui-même, sans qu'une autre personne signe. Le droit LÈVE la séparation
/// des personnes « jamais celui qui a démarré » pour le rôle qui le détient ; il ne remplace pas [gesteCircuitCloture] (sans lui, on ne démarre ni ne clôture). Sans ce droit, la séparation
/// reste exigée : refus nommé `CLOTURE_MEME_PERSONNE`. Origine : le comptable ; une fiche de rôle l'accorde ou le retire. À valider par la Direction si elle veut le retirer.
const String gesteClotureSeul = 'cloture_seul';

/// MODIFIER UNE SÉRIE DE NUMÉROTATION (lot 2 de l'inventaire des valeurs en dur, 16/11/2026) : préfixe, année, longueur du rang, remise annuelle d'une
/// série de pièces (`seriesNumerotation`). Une modification est une VERSION DATÉE qui ne s'applique qu'aux pièces à venir. Origine PROPOSÉE (à valider par la
/// Direction) : l'administrateur et la Directrice Administrative ; depuis un poste rattaché, la modification est déposée et la mère la rejoue.
const String gesteNumerotationModifier = 'numerotation_modifier';

/// Régler la gestion des FICHIERS NUMÉRISÉS (taille maximale d'un scan, contrôle d'intégrité, sauvegarde du dossier des scans) : un droit PAR RÉGLAGE (Q5), réservé d'origine à l'administrateur
/// et à la Directrice Administrative. Se règle sur la poste mère.
const String gesteReglageFichiers = 'reglage_fichiers';

/// Régler la LECTURE DES SCANS (OCR : activation, moteur, langue, délai) : un droit par réglage (Q5), administrateur et Directrice Administrative d'origine. Se règle sur la poste mère.
const String gesteReglageOcr = 'reglage_ocr';

/// Régler la CONFIGURATION MECeF (mode de certification, boîtier ou e-MECeF) : un droit par réglage (Q5), administrateur et Directrice Administrative d'origine. Se règle sur la poste mère.
const String gesteReglageMecef = 'reglage_mecef';

/// TESTER LE BOÎTIER MECeF DE CE POSTE (Direction, 26/11/2026) : le boîtier est branché au poste de caisse, non à la mère. Ce geste ne règle rien : il permet, sur l'écran « Boîtier de ce poste », de
/// lancer « Tester le boîtier » (liaison, adresse, ports détectés) et d'en lire le résultat. Origine : l'administrateur, la Directrice Administrative et le caissier.
const String gesteTesterBoitierMecef = 'tester_boitier_mecef';

/// Régler l'IMPRIMANTE DE CAISSE (modèle, largeur du papier, interface, imprimante intégrée au boîtier) : un droit PROPRE (décision AX de la Direction, 23/11/2026), distinct de la configuration MECeF
/// (mode, modèle du boîtier). Origine : l'administrateur et la Directrice Administrative. Un réglage prend effet aujourd'hui, jamais dans le passé (des tickets sont déjà imprimés) ; la liaison
/// inconnue se CONSTATE d'abord à l'arrière de l'appareil (USB ou Ethernet), puis se règle. Se règle sur la poste mère.
const String gesteReglageImprimanteCaisse = 'reglage_imprimante_caisse';

/// Régler les PARAMÈTRES DE CLINIQUE que les règles lisent : préavis de péremption, durée des articles immobiles, bornes des tranches de la balance âgée des patients et des assureurs
/// (décision AO de la Direction, 23/11/2026). Origine : l'administrateur, la Directrice Administrative, le COMPTABLE et la Direction. Chaque réglage est une version datée, bornée (préavis 1 à 730 jours ;
/// première tranche 1 à 365, seconde plus grande et au plus 730) ; les états lisent la valeur À LA DATE DU JOUR. Le droit n'ouvre pas l'écran : l'écran se règle à part (« Régler écran par écran »).
const String gesteReglerParametresClinique = 'regler_parametres_clinique';

/// VALIDER LES ACHATS (RG-04, Direction de Baguidi du 16/11/2026, qui remplace le réglage de clinique `achats.rolesValidateurs` de la v20) : arbitrer un bon d'expression de besoins (accorder,
/// rejeter, demander un complément) et valider une commande de stock avant sa transmission au fournisseur. Origine : la Directrice Administrative SEULE (RG-04) ; la Direction l'étend à un autre
/// rôle dans « Rôles et permissions › Gestes réservés », décision tracée. L'administrateur système ne l'a PAS d'origine. Depuis un poste rattaché, le geste se DÉPOSE et la mère le rejoue sous
/// le rôle de son auteur, avec SA matrice. Le POSTE écrit sur la pièce reste le réglage `achats.libelleValidateur` (un libellé, pas un droit).
const String gesteValiderAchats = 'achats_valider';

/// RÉGLER L'ENCAISSEMENT D'UNE FACTURE QUI A UNE LIGNE SANS PRIX (Direction de Baguidi, 16/11/2026, complément §7) : par défaut RIEN d'une facture ne s'encaisse tant qu'une de ses
/// lignes attend son prix ; le réglage de clinique `caisse.encaisserResteLigneSansPrix` rouvre l'encaissement ligne par ligne. Il se pose sous ce geste, depuis N'IMPORTE QUEL poste : sur un
/// poste rattaché, le geste se DÉPOSE et la mère l'applique sous le rôle de son auteur, avec SA matrice (le réglage revient par la synchronisation, famille R). Origine : l'administrateur et la
/// Directrice Administrative (à confirmer par la Direction) ; une fiche de rôle accorde ou retire.
const String gesteReglageEncaissementSansPrix = 'reglage_encaissement_sans_prix';

/// ANNULER UN RÈGLEMENT, c'est-à-dire contre-passer ses versements (Direction de Baguidi, 20/11/2026, §13) : un versement ne se supprime jamais, il se contre-passe, avec un motif, par
/// une écriture inverse. Geste RÉSERVÉ et distinct de la saisie d'un versement (qui suit le droit d'encaisser) : le caissier n'annule pas. Origine : le Comptable et la Directrice
/// Administrative ; une fiche de rôle accorde ou retire.
const String gesteVersementAnnuler = 'versement_annuler';

/// RÉGLER LES TYPES ET LES MODALITÉS DE VERSEMENT (Direction de Baguidi, 20/11/2026, §13) : créer, modifier, archiver et restaurer un type (espèces, Mobile Money, carte…), son compte
/// de trésorerie et l'exigence de référence, et les modalités (opérateurs Mobile Money, banques). Origine : l'administrateur et la Directrice Administrative ; une fiche de rôle accorde ou retire.
const String gesteVersementRegler = 'versement_regler';

/// RAPPROCHER LE MOBILE MONEY PAR RÉFÉRENCE (Direction de Baguidi, 23/11/2026) : confronter les versements Mobile Money saisis au guichet au relevé de l'opérateur (référence ET montant) et les passer à
/// « rapproché » (date, auteur, journal). Geste RÉSERVÉ, distinct de la saisie d'un versement. Origine : le Comptable, la Directrice Administrative et l'administrateur ; une fiche de rôle accorde ou retire.
const String gesteRapprocherMobileMoney = 'rapprocher_mobile_money';

/// TENIR SA CAISSE (Direction de Baguidi, 23/11/2026, caisse par sessions) : ouvrir sa session (fond de caisse par billetage), la clôturer (comptage, écart), rembourser un bon validé et alimenter la caisse depuis
/// le coffre dans SA session. Sans session ouverte, la facturation et l'encaissement sont verrouillés. Origine : le Caissier ; une fiche de rôle accorde ou retire (rien en dur).
const String gesteCaisseSession = 'caisse_session';

/// VALIDER LA CLÔTURE D'UNE SESSION DE CAISSE (EN_ATTENTE_VALIDATION devient CLOTUREE) : après le comptage du caissier et le brouillard. Origine : le Comptable, la Directrice Administrative et l'administrateur.
const String gesteCaisseValiderCloture = 'caisse_valider_cloture';

/// VALIDER UN REMBOURSEMENT (bon de retour ou d'avoir) : sans bon validé, aucun remboursement n'est payé en caisse. C'est LE geste « valider_remboursement » de la Direction (BK 13), un seul : son
/// identifiant technique `caisse_valider_bon_retour` ne change pas. Retour de médicament : le pharmacien ; les autres motifs : la validation financière (DAF, comptable). Origine : le Pharmacien, le
/// Comptable et la Directrice Administrative ; une fiche de rôle accorde ou retire.
const String gesteCaisseValiderBonRetour = 'caisse_valider_bon_retour';

/// APPROVISIONNER LA CAISSE depuis le coffre (BK, Direction, 23/11/2026 : geste `approvisionner_caisse`) : un mouvement interne tracé, signé par son auteur, équilibré (débit caisse, crédit du compte du coffre).
/// Origine : la Directrice Administrative et le Comptable ; une fiche de rôle accorde ou retire (par exemple au gestionnaire de stock ou au caissier).
const String gesteApprovisionnerCaisse = 'approvisionner_caisse';

/// QUALIFIER ET VALIDER UN ÉCART DE CAISSE (BK 12, Direction, 23/11/2026) : dire si l'écart d'une session close est un manquant (charge) ou un excédent (produit) et poser l'écriture de régularisation datée
/// et motivée. L'agent de la session ne qualifie jamais son propre écart. Origine : le Comptable ; une fiche de rôle accorde ou retire.
const String gesteCaisseQualifierEcart = 'caisse_qualifier_ecart';

/// RÉGLER LES PARAMÈTRES DE CAISSE (Direction, 23/11/2026 nuit) : le compte du coffre, le fond de caisse fixe, la réserve de liquidité, le seuil de remise exceptionnelle et les coupures du franc CFA.
/// Origine : l'administrateur et la Directrice Administrative d'origine ; une fiche de rôle accorde ou retire.
const String gesteCaisseParametres = 'caisse_parametres';

/// AUTORISER UNE REMISE EXCEPTIONNELLE : une remise qui dépasse le plafond réglé (`caisse.seuilRemisePct` ou `caisse.plafondRemiseMontant`) ne s'émet qu'avec l'autorisation d'un rôle
/// qui détient ce geste (refus nommé sans). Origine : la Direction SEULE (décision du 08/12/2026, qui retire l'administrateur et la Directrice Administrative) ; une fiche de rôle
/// accorde ou retire.
const String gesteCaisseAutoriserRemise = 'caisse_autoriser_remise';

/// ACCORDER UNE REMISE (Direction, 08/12/2026, remplace « aucune remise » du 05/12/2026) : poser une remise sur une prestation ou sur la facture globale, en montant ou en %,
/// avec un motif obligatoire. Sans ce geste, les champs de remise sont ABSENTS de « Nouvelle facture » et le contrôle refuse (`REMISE_RESERVEE`). Origine : l'administrateur et la
/// Direction (validé le 08/12/2026) ; une fiche de rôle accorde ou retire. Au-delà du plafond, la validation d'un rôle qui détient [gesteCaisseAutoriserRemise] est exigée.
const String gesteAccorderRemise = 'accorder_remise';

/// ACCORDER UN RÈGLEMENT DIFFÉRÉ (Direction, 01/12/2026) : laisser un patient identifié régler plus tard le reste dû d'une facture, à l'émission, par un engagement de paiement daté. Sans ce geste, la case n'existe pas
/// à « Nouvelle facture » et le moteur refuse (`DIFFERE_RESERVE`). Origine : l'administrateur, la Directrice Administrative et la Direction, qui décident déjà des engagements de paiement ; une fiche de rôle accorde ou retire.
const String gesteCaisseAccorderDiffere = 'caisse_accorder_differe';

/// LA PHARMACIE ET LA CAISSE NE SONT PAS UN RÔLE (Direction de Baguidi, 16/11/2026) : aujourd'hui la Caissière-Dispensatrice tient les deux et le rôle pharmacien reste ouvert, mais une
/// clinique peut séparer un pharmacien de la caisse. Aucune décision de droit n'y suppose donc « pharmacie = caissier » : encaisser et délivrer sont des droits d'ÉCRAN de la matrice
/// (`m8-caisse`, `m6-dispensation`), et ce qui n'était pas un droit d'écran (le routage des alertes, la retransmission MECeF) est un geste réservé ci-dessous, dont l'origine
/// reprend À L'IDENTIQUE les listes qui vivaient en dur (aucun changement de comportement le jour de la conversion). Séparer, c'est cocher des cases, jamais toucher au code.

/// Recevoir les notifications du POSTE de caisse (tâche ou notification adressée à la « caisse »). Origine : le Caissier (liste reprise de `_postesNotif['caisse']`).
const String gesteAlertesCaisse = 'alertes_caisse';

/// Recevoir les notifications du POSTE stock (besoins accordés, réapprovisionnement, notifications adressées au « stock »). Origine : le gestionnaire de stock, le pharmacien et la DAF.
const String gesteAlertesStock = 'alertes_stock';

/// Recevoir l'alerte « article sous son seuil d'alerte ». Origine : le gestionnaire de stock, le pharmacien, le Caissier-Dispensateur et la DAF.
const String gesteAlertesSeuilStock = 'alertes_seuil_stock';

/// Recevoir l'alerte « lot périmé ou proche de la péremption ». Origine : le gestionnaire de stock, le pharmacien, le Caissier-Dispensateur et le Biologiste médical.
const String gesteAlertesPeremption = 'alertes_peremption';

/// Recevoir l'alerte « facture rejetée par la MECeF ». Origine : le Caissier, le Comptable, la DAF et l'Assistant de Direction.
const String gesteAlertesMecefRejet = 'alertes_mecef_rejet';

/// Retransmettre une pièce à la MECeF UNE fois (PRD section 7, Q7). Origine : le Caissier, la DAF et l'administrateur.
const String gesteMecefRetransmettre = 'mecef_retransmettre';

/// Retransmettre une pièce à la MECeF SANS limite de nombre (après la première retransmission). Origine : la DAF et l'administrateur.
const String gesteMecefRetransmettreSansLimite = 'mecef_retransmettre_sans_limite';

// ---------------------------------------------------------------------------------------------------------------------------------------------
// AUCUNE LISTE DE RÔLES EN DUR (Direction de Baguidi, compléments du 16/11/2026, section 7) : chaque décision de droit qui vivait en dur dans un écran ou un moteur devient
// un geste réservé ci-dessous, UN par décision métier, dont l'origine reprend À L'IDENTIQUE la liste d'avant (aucun changement de comportement le jour de la conversion). Ces
// gestes sont TRANSVERSES de module (`module: '*'`, `ecran: ''`) : ils ne tombent pas avec une activité fermée (les écrans qui les portent tombent, eux) — comme les listes
// qu'ils remplacent. Le cliquet global `roles_en_dur_global_test.dart` garde qu'aucune liste ne revienne.
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Recevoir les notifications du POSTE comptable. Origine : le Comptable, l'Assistant de Direction, l'Assistant Comptable et la DAF (liste reprise de `_postesNotif['comptable']`).
const String gesteAlertesComptable = 'alertes_comptable';

/// Recevoir les notifications du POSTE de la Direction. Origine : la Direction, la DAF et le Directeur Médical.
const String gesteAlertesDirection = 'alertes_direction';

/// Recevoir les notifications du POSTE d'imagerie (demandes d'imagerie). Origine : le technicien d'échographie et le Responsable Radiologie.
const String gesteAlertesImagerie = 'alertes_imagerie';

/// Recevoir les notifications du POSTE de laboratoire et ses alertes (prélèvement à faire, résultat à saisir). Origine : le Biologiste médical.
const String gesteAlertesLaboratoire = 'alertes_laboratoire';

/// Recevoir les notifications du POSTE prescripteur (résultat disponible, rectifié). Origine : le médecin, le chirurgien, l'anesthésiste et le Directeur Médical.
const String gesteAlertesPrescripteur = 'alertes_prescripteur';

/// Recevoir les notifications de la SALLE DE SOINS (prescriptions de soins). Origine : l'infirmier, l'aide-soignante et le surveillant.
const String gesteAlertesSalleSoins = 'alertes_salle_soins';

/// Recevoir les notifications de l'HOSPITALISATION. Origine : l'infirmier, l'aide-soignante, le surveillant et le médecin.
const String gesteAlertesHospitalisation = 'alertes_hospitalisation';

/// Recevoir l'alerte « échéance fiscale dépassée ». Origine : le Comptable, la DAF, l'Assistant de Direction et la Direction.
const String gesteAlertesEcheancesFiscales = 'alertes_echeances_fiscales';

/// Recevoir l'alerte « créance assureur en souffrance ». Origine : la DAF, le Comptable, la Direction, l'Assistant de Direction, l'Assistant Comptable et le Responsable Assurance.
const String gesteAlertesCreances = 'alertes_creances';

/// Recevoir l'alerte « bon de besoins à valider ». Origine : la DAF et la Direction.
const String gesteAlertesBesoinsAValider = 'alertes_besoins_a_valider';

/// Recevoir l'alerte « pièce comptable en brouillon ». Origine : le Comptable, la DAF et l'Assistant Comptable.
const String gesteAlertesEcrituresBrouillon = 'alertes_ecritures_brouillon';

/// Recevoir l'alerte « doublon détecté par la synchronisation » (dossier, facture, encaissement, délivrance, avoir, écriture, lit, stock). Origine : la Direction, le
/// Comptable et l'administrateur.
const String gesteAlertesDoublonsSync = 'alertes_doublons_sync';

/// TRANCHER un conflit (champ écrit sur deux postes, couverture en double) et en recevoir l'alerte. Origine : la DAF, la Direction et l'administrateur (`rolesQuiTranchentPair`).
/// L'appareil de la mère (`mere`, qui n'est pas un rôle) tranche toujours à son retour.
const String gesteConflitsTrancher = 'conflits_trancher';

/// VALIDER ou REJETER un flux échangé entre postes (règle de fusion pair). Origine : la DAF et l'administrateur (`rolesQuiValidentPair`).
const String gesteSyncValiderFlux = 'sync_valider_flux';

/// ADMINISTRER LE SYSTÈME : les écrans du groupe « Poste mère » (exploitation, cycle, plateforme) et l'onglet « Système » du ruban. Origine : l'administrateur et la DAF
/// (`mrcRolesAdmin`, `rolesAdminMere`, `rolesRubanSysteme`).
const String gesteSystemeAdministrer = 'systeme_administrer';

/// Conduire l'ASSISTANT D'INSTALLATION tant qu'il est en cours sur le poste. Origine : l'administrateur.
const String gesteInstallationConduire = 'installation_conduire';

/// Le DOUBLE FACTEUR est IMPOSÉ au rôle (case cochée d'office et non décochable). Origine : le Directeur Médical, la DAF, la Direction et l'administrateur.
const String gesteDoubleFacteurImpose = 'securite_double_facteur';

/// Réinitialiser le mot de passe d'un autre compte. Origine : l'administrateur.
const String gesteComptesReinitialiser = 'comptes_reinitialiser';

/// Régler le VERROU DE SECOURS (délai, poste de secours). Origine : l'administrateur et la DAF.
const String gesteReglageVerrouSecours = 'reglage_verrou_secours';

/// Régler la COPIE HORS SITE des sauvegardes. Origine : l'administrateur et la DAF.
const String gesteReglageHorsSite = 'reglage_horssite';

/// RÉGLER LA PASSERELLE SMS et TESTER L'ENVOI (ADR-0009, Direction de Baguidi, 16/11/2026) : ouvrir ou fermer la passerelle, envoyer un SMS d'essai, composer et
/// déposer un SMS au relais. Origine PROPOSÉE, à valider par la Direction : l'administrateur et la DAF. Se règle sur la poste mère.
const String gesteReglageSms = 'reglage_sms';

/// GÉRER L'APPAIRAGE DES POSTES ET DES MOBILES (Direction, 24/11/2026) : émettre un code attribué à un utilisateur système, modifier un code en attente ou un appareil appairé
/// (nom, utilisateur, profil), annuler ou régénérer un code, révoquer un appareil ; et recevoir à la cloche les notifications d'appairage. Origine PROPOSÉE, à valider : l'administrateur
/// et la Direction. Une fiche de rôle accorde ou retire. Sans ce geste, les boutons sont ABSENTS ; le tableau se lit avec le seul droit de l'écran.
const String gesteGererAppairage = 'gerer_appairage';

/// APPROUVER UNE DEMANDE D'ACCÈS À UN RÔLE À PRIVILÈGES ÉLEVÉS (Direction, 24/11/2026 : demande d'accès d'un fileul approuvée à la mère). Un rôle qui détient ce geste ou
/// [gesteGererAppairage] est lui-même « à privilèges élevés » (`daRoleEleve`) : l'accorder demande ce geste ET une confirmation renforcée. Origine PROPOSÉE, à valider :
/// l'administrateur, la Direction et la DAF.
const String gesteApprouverAccesEleve = 'approuver_acces_eleve';

/// VALIDER LA CONFIGURATION FISCALE (identité légale, obligations, paramètres ORTB datés). Origine : la Direction, la DAF et l'administrateur (`cfbRolesValidation`).
const String gesteFiscalValiderConfiguration = 'fiscal_valider_configuration';

/// TENIR LE BARÈME DE L'AIB et ses réglages (écrire une version, un réglage). Origine : le Comptable, l'administrateur et la DAF (`aibRolesEcriture`) ; la Direction lit.
const String gesteAibTenir = 'aib_tenir';

/// CONFIRMER un taux fiscal (taux de la CNSS, du VPS, barème de l'ITS, TVA…) ET ARRÊTER une version du barème de l'AIB : UN SEUL geste (Direction de Baguidi, 17/11/2026, point 6 : « plus de
/// double porte »). Motif obligatoire, auteur et date tracés, la valeur reste versionnée par date (compléments du 16/11/2026). Arrêter une version du barème n'est plus le simple droit
/// d'ÉCRIRE l'écran « Validations de l'AIB » ou « Acompte sur impôt (AIB) » : l'écran n'offre la commande qu'avec ce geste, et le moteur refuse en le nommant. Origine PROPOSÉE (à valider par la
/// Direction) : le Comptable, la DAF et l'administrateur (élargi le 20/11/2026 : l'administrateur ne pouvait pas confirmer), réglable par la fiche de rôle.
const String gesteFiscalConfirmer = 'fiscal_confirmer';

/// Voir TOUTES les familles au centre des validations (les autres profils voient leur ressort). Origine : la Direction, la DAF et l'administrateur (`valVueComplete`).
const String gesteValidationsVueComplete = 'validations_vue_complete';

/// CONSULTER sur un téléphone le tableau de bord, « Pilotage & analyse » et les validations en attente (Direction, 23/11/2026) : un droit de la fiche de rôle. C'est lui qui dit quels
/// rôles peuvent porter le profil « Direction » d'un téléphone (code d'appairage) et recevoir de la mère les agrégats non nominatifs ; jamais une liste de rôles écrite ailleurs.
/// Origine : la Direction et la DAF. Il ne donne que la LECTURE : valider reste un geste du poste.
const String gesteConsulterTableauMobile = 'consulter_tableau_mobile';

/// Le centre des validations ÉLARGI (les profils qui l'ouvraient avant voient tout ce qu'ils y voyaient). Origine : la DAF, l'administrateur, la Direction, le Directeur Médical,
/// le Comptable, le surveillant et l'agent administratif.
const String gesteValidationsCentreElargi = 'validations_centre_elargi';

/// Valider les référentiels du ressort de la DIRECTION (enquêtes, tarifs des actes et des analyses, valorisation de la reprise de stock, objectifs, badges, jeux d'import, modèles de messages,
/// barème de l'ITS). Origine : la Direction, la DAF et l'administrateur.
const String gesteValiderRefDirection = 'valider_ref_direction';

/// Valider les variables et unités du laboratoire (bornes suppléées). Origine : le Biologiste médical.
const String gesteValiderRefLabo = 'valider_ref_labo';

/// Valider les pathologies (tableau de morbidité). Origine : le Directeur Médical et le médecin.
const String gesteValiderRefPathologies = 'valider_ref_pathologies';

/// Valider le catalogue de l'imagerie (examens et variables). Origine : le technicien d'échographie, le Responsable Radiologie et le Directeur Médical.
const String gesteValiderRefImagerie = 'valider_ref_imagerie';

/// Valider les check-listes du bloc et les échelles ASA et Mallampati. Origine : le Responsable Bloc Opératoire (décision de la Direction du 25/11/2026), le chirurgien et l'anesthésiste.
const String gesteValiderRefBloc = 'valider_ref_bloc';

/// Valider la répartition fixe et variable des charges. Origine : le Comptable, la Direction, la DAF et l'administrateur.
const String gesteValiderRefRepartition = 'valider_ref_repartition';

/// Valider le barème de l'AIB (marquage « à valider » d'une version). Origine : la Direction, l'administrateur et le Comptable.
const String gesteValiderRefBaremeAib = 'valider_ref_bareme_aib';

/// RÉGLER LE PERSONNEL : circuit de validation des présences et « l'agent modifie directement », délai du pointage par badge, copie de la
/// fiche de paie sur le téléphone. Origine : l'administrateur et la DAF.
const String gesteRhRegler = 'rh_regler';

/// ÉCRIRE LE PLANNING INDIVIDUEL d'un agent (Direction de Baguidi, 17/11/2026) : poser une version de son régime individuel (dérogation champ par champ, remplacement, retour à la
/// catégorie) depuis l'onglet « Planning individuel » de la fiche du personnel. Geste DÉDIÉ : il ne donne AUCUN autre droit RH (ni le circuit de validation, ni le délai du badge, ni la copie
/// de la fiche de paie — `rh_regler` —, ni aucune lecture de rémunération). Origine : le surveillant, la DAF et l'administrateur (DAF et administrateur l'écrivaient déjà par `rh_regler`).
/// Le planning posé par ce geste reste dans le circuit de validation : une vacation naît « à valider », y compris chez un fileul.
const String gesteRhPlanningIndividuel = 'rh_planning_individuel';

/// ENCADRER LE PLANNING DU PERSONNEL : poser et retirer le planning, voir et valider les propositions, régulariser un pointage, consigner l'avis du chef de service sur un
/// ordre de mission. Origine : le surveillant, la DAF et l'administrateur.
const String gesteRhEncadrer = 'rh_encadrer';

/// Valider l'étape « surveillant » du circuit RH (présences, absences, missions). Origine : le surveillant, le compte RH (24/11/2026) et l'administrateur.
const String gesteRhEtapeSurveillant = 'rh_etape_surveillant';

/// Valider l'étape « directrice administrative » du circuit RH. Origine : la DAF, le compte RH (24/11/2026) et l'administrateur.
const String gesteRhEtapeDaf = 'rh_etape_daf';

/// POINTER UN BADGE à l'écran de vérification. Origine : le surveillant, la DAF, l'administrateur, la Direction et le compte RH.
const String gesteRhPointerBadge = 'rh_pointer_badge';

/// PROPOSER À LA PAIE LES HEURES DU POINTAGE RAPPROCHÉ des vacations (heures supplémentaires d'un mois) : les déclarations naissent NON VALIDÉES, la validation reste celle de la paie. Origine : le surveillant, la RH, la DAF et l'administrateur (23/11/2026, à valider).
const String gesteRhExporterPointagePaie = 'rh_exporter_pointage_paie';

/// MODÉRER LES COMMENTAIRES LIBRES de la satisfaction (publier, masquer avec motif) : seul un commentaire publié entre dans un rapport. Origine PROPOSÉE (priorité 1 de la Direction, 23/11/2026) : la Direction, la DAF et l'administrateur ; réglable par la fiche de rôle.
const String gesteQualiteModerer = 'qualite_moderer_commentaires';

/// CONFIRMER UNE VALEUR D'ATTENTE du dossier d'un agent (salaire, catégorie, date d'embauche, numéro CNSS) : lever son marquage « provisoire » sur motif, journalisé
/// (RG-12). Saisir la valeur remise l'arrête déjà ; ce geste confirme une valeur d'attente TELLE QUELLE. Origine : la DAF et l'administrateur seulement (BF 3, 23/11/2026).
const String gesteRhConfirmerValeur = 'rh_confirmer_valeur';

/// OUVRIR LA FICHE DU PERSONNEL DE SON ÉQUIPE (BF 1 à 3, Direction, 23/11/2026) : la fiche COMPLÈTE d'un agent des services du Surveillant, sans les champs de paie. Le droit
/// ne vaut que pour l'équipe ([PorteePersonnel.equipe]) ; un rôle qui lit déjà tout le personnel n'a aucun périmètre d'équipe. Origine : le surveillant.
const String gesteFicheEquipePersonnel = 'ouvrir_fiche_personnel_equipe';

/// RÉGLER LE PLANNING PERSONNALISÉ d'un agent (modèle hebdomadaire ou mensuel, application à une période). Origine : le surveillant (pour son équipe), la DAF et l'administrateur.
/// Le régime individuel reste au geste [gesteRhPlanningIndividuel], les vacations au geste [gesteRhEncadrer].
const String gesteRhPlanningPersonnalise = 'rh_planning_personnalise';

/// RÉSOUDRE LES COLLISIONS DE SIGLES (Direction, 23/11/2026, geste DISTINCT du droit d'écrire sur l'écran) : ré-attribuer en une fois le sigle suivant libre (CMA-1…) aux éléments
/// non utilisés qui partagent un sigle. Origine : la Direction et l'administrateur ; réattribuable à la fiche de droits du rôle. Sans lui, le bouton est ABSENT.
const String gesteSiglesResoudreCollisions = 'sigles_resoudre_collisions';

/// PROGRAMMER UNE INTERVENTION AU BLOC (Direction, 23/11/2026) : choisir salle, horaire et équipe, et les modifier tant que l'intervention n'est ni terminée ni annulée. Origine PROPOSÉE (à valider par la
/// Direction) : le chirurgien, le surveillant et l'administrateur, et le Responsable Bloc Opératoire (décision du 25/11/2026) ; une fiche de rôle accorde ou retire. Sans lui, la commande est ABSENTE.
const String gesteBlocProgrammer = 'bloc_programmer';

/// ANNULER UNE INTERVENTION PROGRAMMÉE (motif obligatoire, la fiche est gardée : RG-14) : un geste DISTINCT de programmer. Origine PROPOSÉE (à valider) : le chirurgien, le surveillant, la Direction et l'administrateur, et le Responsable Bloc Opératoire (25/11/2026).
const String gesteBlocAnnuler = 'bloc_annuler';

/// FAIRE SIGNER LE CONSENTEMENT ÉCLAIRÉ d'une intervention (signature du patient ou de son représentant, empreinte) et le révoquer. Origine PROPOSÉE (à valider) : le chirurgien, l'anesthésiste, le médecin et l'infirmier, et le Responsable Bloc Opératoire (25/11/2026).
const String gesteBlocSignerConsentement = 'bloc_signer_consentement';

/// VALIDER UN TEXTE DE CONSENTEMENT ÉCLAIRÉ (Direction, 23/11/2026) : les textes sont rédigés et validés par le MÉDECIN RESPONSABLE ; un texte non validé ne peut pas être signé par un patient. Origine : le Directeur
/// Médical (médecin responsable de la clinique) et le chirurgien, et le Responsable Bloc Opératoire (décision du 25/11/2026 : il valide les textes de consentement) ; la fiche de rôle accorde ou retire. Sans lui, la commande « Valider » est ABSENTE. Distinct de [gesteBlocSignerConsentement].
const String gesteBlocValiderTexteConsentement = 'bloc_valider_texte_consentement';

/// CONSULTER « MON SERVICE » SUR LE TÉLÉPHONE (Direction, 23/11/2026) : recevoir de la mère, par le canal chiffré, les seules données du SERVICE (aile) du soignant : constantes récentes, soins dus, traitements à
/// administrer, alertes. Origine : l'infirmier, la sage-femme et l'aide-soignante ; la fiche de rôle accorde ou retire. Sans lui, la mère ne diffuse rien à ce téléphone.
const String gesteConsulterServiceMobile = 'consulter_service_mobile';

/// EXÉCUTER LES SOINS DU SERVICE DEPUIS LE TÉLÉPHONE (« Fait », « Administrer ») : un dépôt signé que la mère applique par les gestes existants (feuille de soins, administrations), avec leurs refus nommés. Origine :
/// l'infirmier et la sage-femme (les rôles qui exécutent les soins) ; sans lui, les commandes sont ABSENTES du téléphone.
const String gesteExecuterServiceMobile = 'executer_service_mobile';

/// ÉDITER LES MODÈLES DE RAPPORTS (Direction, 23/11/2026) : créer, modifier (nouvelle version datée avec motif), dupliquer, archiver et importer un modèle de rapport (nom, destinataire, sections, texte d'introduction
/// et de conclusion). Origine : la Direction et la DAF ; la fiche de rôle accorde ou retire. Sans lui, la commande « Modifier » est ABSENTE et le texte s'affiche en lecture seule.
const String gesteRapportsModelesEditer = 'rapports_modeles_editer';

/// DÉPOSER DES SOINS ET DES ADMINISTRATIONS depuis un poste rattaché (Direction, 23/11/2026) : la feuille de soins, les soins faits et les administrations de traitements d'un fileul remontent à la mère, qui RELIT ce
/// geste dans sa matrice pour le rôle de l'auteur (`DROIT_HOSPITALISATION_REQUIS`). Origine PROPOSÉE (à valider) : les rôles qui exécutent les soins et le surveillant.
const String gesteHosDeposerSoins = 'hos_deposer_soins';

/// DÉPOSER DES ORDRES MÉDICAUX ET DES PRESCRIPTIONS d'hospitalisation depuis un poste rattaché (création, modification, annulation). Origine PROPOSÉE (à valider) : les médecins prescripteurs.
const String gesteHosDeposerOrdres = 'hos_deposer_ordres';

/// DÉPOSER LE RÈGLEMENT d'un ordre ou d'une prescription (passage de « bloqué » à « en attente », statut de paiement) depuis un poste rattaché. Origine PROPOSÉE (à valider) : la caisse.
const String gesteHosDeposerReglement = 'hos_deposer_reglement';

/// EXÉCUTER L'IMAGERIE sans la prescrire : lire tous les comptes rendus, ouvrir celui d'un examen payé, ne jamais créer de demande. Origine : le technicien d'échographie et le
/// Responsable Radiologie (`rolesExecutantsImagerie`).
const String gesteImagerieExecuter = 'imagerie_executer';

/// ÉCRIRE LES RUBRIQUES CHIRURGICALES du dossier de consultation (elles se lisent par tous). Origine : le chirurgien. La fonction de chirurgien portée par l'agent ouvre aussi
/// ces rubriques (axe Fonction, `csPeutEcrireRubrique`).
const String gesteRubriquesChirurgicales = 'rubriques_chirurgicales';

/// Voir les besoins validés et le registre complet des achats (achat et logistique). Origine : le Comptable, le gestionnaire de stock, la DAF, la Direction, l'administrateur et
/// l'Assistant Comptable (`rolesAchat`).
const String gesteAchatsRegistre = 'achats_registre';

/// LE PLAN DE TRAVAIL ANNUEL (lot PTA, Direction de Baguidi, 17/11/2026 : « RIEN NE DOIT ÊTRE EN DUR ») : ADOPTER le plan (et le renvoyer en brouillon, et le CLÔTURER
/// avec son bilan) est un geste de la fiche de rôle, pas le droit d'écrire l'écran. Origine PROPOSÉE (à valider par la Direction) : la Direction et la DAF. Depuis un poste
/// rattaché, le geste se DÉPOSE et la mère l'applique sous le rôle de son auteur, avec SA matrice. Celui qui a soumis le plan ne l'adopte pas.
const String gestePtaAdopter = 'pta_adopter';

/// Régler les RÉFÉRENTIELS du plan de travail annuel : axes, états d'avancement (collections), découpage en périodes et seuil d'alerte de retard (paramètres de clinique
/// versionnés par date). Origine PROPOSÉE (à valider par la Direction) : l'administrateur et la DAF.
const String gestePtaRegler = 'pta_regler';

/// Recevoir l'alerte « action du plan de travail annuel en retard » (une ligne par action, routée vers les responsables du suivi). Origine PROPOSÉE (à valider par la
/// Direction) : la Direction et la DAF.
const String gesteAlertesPtaRetard = 'alertes_pta_retard';

/// PASSER DES ÉCRITURES D'INVENTAIRE PENDANT LA CLÔTURE (Direction de Baguidi, 17/11/2026, point 7 : une CASE de la fiche de rôle, qui REMPLACE le réglage de clinique `cloture.rolesInventaire`,
/// une liste de rôles). Pendant qu'un exercice est EN CLÔTURE, les modules n'y écrivent plus ; seul un rôle qui détient ce geste y passe ses écritures d'inventaire, en saisie manuelle. Lu par
/// la garde de la collection des écritures, par la saisie des dépenses et par la mise de côté des pièces d'un fileul (la mère refait le contrôle avec SA matrice). Origine PROPOSÉE (à valider
/// par la Direction) : le Comptable et la DAF ; une fiche de rôle l'accorde ou le retire. Le droit ne dispense pas du circuit de clôture ni de la séparation des personnes.
const String gesteClotureInventaire = 'cloture_inventaire';

/// ÉMETTRE UNE FACTURE À UNE ENTREPRISE QUI PREND EN CHARGE UN PATIENT (Direction de Baguidi, 17/11/2026, point 2) : une vente normalisée distincte de la facture du patient, avec l'IFU et le
/// nom de l'acheteur, la situation d'AIB CHOISIE par le comptable (jamais présumée). Le geste est le plus proche de la comptabilité : il s'exerce sur le relevé de M9 et décide de l'AIB, ce que ne
/// fait pas la caisse (qui encaisse la facture du patient, sans acheteur ni AIB). Origine PROPOSÉE (à valider par la Direction) : le Comptable et la DAF ; une fiche de rôle l'accorde ou le retire.
const String gesteEmettreFactureTiers = 'emettre_facture_tiers';

/// L'ancien nom Dart du même geste (la facture à une entreprise née du relevé de M9 et celle née des lignes d'un patient n'ont plus qu'UN geste d'émission, BE 1 du 23/11/2026).
const String gesteFactureTiersEmettre = gesteEmettreFactureTiers;

/// CORRIGER UNE FACTURE À UN TIERS (avoir, lettrage, délettrage) : BE 1 du 23/11/2026, administrateur, comptable et Directrice Administrative. Le caissier émet, il ne corrige pas.
const String gesteCorrigerFactureTiers = 'corriger_facture_tiers';

/// CONFIRMER LA GRILLE PROPRE D'UN ASSURÉ saisie à la caisse (décision de l'utilisateur du 11/12/2026, Q8 du PRD-M8-M9-grilles-par-patient) : la marque « grille à vérifier par
/// l'Assurance » tombe ; celui qui a saisi la grille ne confirme pas sa propre saisie (refus nommé du domaine). Origine PROPOSÉE : l'administrateur, la Directrice Administrative et le
/// Responsable Assurance ; une fiche de rôle l'accorde ou le retire.
const String gesteConfirmerGrilleAssure = 'confirmer_grille_assure';

/// EXPORTER LA BASE COMPLÈTE en un fichier portable chiffré par la clé de la clinique (Direction de Baguidi, 17/11/2026, décision 12 : mise à jour du logiciel et changement de machine).
/// Sur la MÈRE comme sur un FILEUL. Origine : l'administrateur et la Directrice Administrative ; une fiche de rôle l'accorde ou le retire. Le droit n'ouvre pas l'écran (« Régler écran par écran »).
const String gesteBaseExporter = 'base_exporter';

/// IMPORTER UNE BASE depuis un export portable, dans un magasin NEUF (jamais sur la base en service sans mise en service explicite). Sur la mère comme sur un fileul (qui, rattaché, remplace son
/// magasin local après copie préalable vérifiée et reste soumis à la mère). Origine : l'administrateur et la Directrice Administrative ; une fiche de rôle l'accorde ou le retire.
const String gesteBaseImporter = 'base_importer';

/// LEVER LE BLOCAGE D'UNE MISE À JOUR sans sauvegarde vérifiée de moins de N heures (cas de FORCE MAJEURE : motif écrit, auteur et date journalisés). Origine : l'administrateur et la Directrice Administrative.
const String gesteMajLeverBlocage = 'maj_lever_blocage';

/// LANCER LA MISE À JOUR DU LOGICIEL (Direction de Baguidi, 23/11/2026, BG 3) : UN SEUL droit pour tout le parcours guidé (copie vérifiée, export portable, migration de format, contrôle,
/// retour arrière, restauration de la clé). Origine : l'administrateur et la Directrice Administrative ; réattribuable à la fiche de droits du rôle. Sans lui, les boutons du parcours sont ABSENTS.
const String gesteLancerMiseAJour = 'lancer_mise_a_jour';

/// ÉMETTRE UN CODE DE REPRISE D'UN POSTE FILEUL (Direction de Baguidi, 17/11/2026, décision 12 : changement de machine d'un fileul). Le code remet à un poste NEUF les plages de numéros et les baux d'un
/// ancien poste et RÉVOQUE ce dernier : c'est un geste qui engage l'identité d'un poste, plus lourd qu'un appairage ordinaire (réglé par `systeme_administrer`). Origine : l'administrateur et la Directrice
/// Administrative ; une fiche de rôle l'accorde ou le retire. Le code s'affiche UNE fois et n'est jamais écrit au journal.
const String gesteRepriseEmettre = 'reprise_poste_emettre';

/// IMPORTER LA LIASSE FISCALE DÉPOSÉE ET LE CLASSEUR DE BASELINE (Direction de Baguidi, 16/11/2026, section 9 : « import daté — source, date de dépôt, auteur » ; écran `m12-liasse-import`) :
/// poser une NOUVELLE version d'un document déposé (jamais écraser) ou en archiver une, avec motif. Un document déposé n'est pas un réglage : c'est ce que la clinique a remis à l'administration,
/// et c'est lui que lisent les états financiers. Origine PROPOSÉE (à valider par la Direction, réglable dans la fiche de rôle) : le Comptable et la DAF. Le droit n'ouvre pas l'écran
/// (« Régler écran par écran ») et ne s'exerce que sur la MÈRE : la collection est un référentiel de famille R, un fileul la reçoit.
const String gesteDocumentsFiscauxImporter = 'documents_fiscaux_importer';

/// VALIDER UNE FICHE D'AIDE DE L'ASSISTANT (écran `cfg-fiches-aide`) : rendre une procédure ou une définition citable. Geste DISTINCT de la rédaction (qui est le droit d'écrire l'écran) : celui qui
/// écrit une fiche ne la valide pas (le moteur compare l'identifiant du compte). L'assistant ne cite QU'une fiche validée, avec son validateur nommé et sa date. Une fiche qui engage un
/// professionnel (la check-liste du bloc) exige en plus le geste du professionnel concerné (`valider_ref_bloc`) et son nom et sa date. Origine PROPOSÉE (à valider par la Direction) : la Direction, la DAF et l'administrateur (élargi le 21/11/2026) ; jamais l'auteur de la fiche.
const String gesteFichesAideValider = 'fiches_aide_valider';

/// RÉDIGER OU CORRIGER LE TEXTE D'UN CERTIFICAT MÉDICAL (Direction, 23/11/2026) : le texte est un renseignement médical, geste DISTINCT du droit d'écrire sur l'écran « Certificats & attestations ». Sans lui, les champs de texte et la
/// commande « Corriger » sont ABSENTS ; un certificat à trame ne peut pas être délivré (refus `CERTIFICAT_TEXTE_RESERVE`). Origine PROPOSÉE (à valider par la Direction) : le Directeur Médical, le médecin et le chirurgien.
const String gesteCertificatRediger = 'certificat_rediger_texte';

/// RÉGLER LES MODÈLES DE TEXTE DES CERTIFICATS (Direction, 23/11/2026) : poser une nouvelle version datée (motif, auteur) du texte type d'un certificat à « Types de pièces certifiantes ». Une version ne se réécrit pas et ne change
/// jamais un certificat déjà délivré. Origine : le Directeur Médical, la Direction et l’administrateur système (décision du 02/12/2026 : l’administrateur règle aussi le texte des certificats).
const String gesteCertificatModelesRegler = 'certificat_modeles_regler';

/// CONTRESIGNER LE TEXTE EN VIGUEUR D'UNE PIÈCE CERTIFIANTE (Direction, 10/12/2026) : lever la mention « Modèle proposé, à valider par … » d'un texte adopté par défaut (modèles proposés du
/// 10/12/2026), tracé « Validé par … ». Origine : le Directeur Médical ; l'administrateur garde ce droit (règle commune des mentions). Réglable par la fiche de rôle ; jamais sur un poste rattaché.
const String gesteCertificatTextesContresigner = 'certificat_textes_contresigner';


/// DÉCLENCHER LA SYNCHRONISATION à la main depuis l'icône de la barre supérieure (Direction, 24/11/2026) : « Envoyer », « Recevoir » et, à la mère seule, « Envoi sur tous les postes fileuls ». Sans ce geste,
/// les boutons sont ABSENTS de la modale (l'état et « Actualiser » restent lisibles). Origine PROPOSÉE (à valider par la Direction) : l'administrateur, la DAF et la Direction.
const String gesteSyncDeclencher = 'sync_declencher';


/// RÉGLER LES COORDONNÉES DE L’ÉDITEUR du logiciel (nom, fonction, adresses, téléphone, horaires ; Direction, 24/11/2026) : lues par « Contactez l’éditeur » ET « Aide & À propos » (une source). Chaque modification est une version datée, synchronisée du poste vers le relais. Origine : l’administrateur seul.
const String gesteReglageEditeur = 'reglage_editeur';

/// MODULE RH, affectation de poste, rémunération, carrière et statistiques (réponses de la Direction du 24/11/2026) : sept gestes réservés, réglables par rôle, jamais écrits en
/// dur dans un écran. Les origines ci-dessous sont des PROPOSITIONS à valider par la Direction.
///
/// AFFECTER un agent à un poste (tous types : principale, intérim, mutation, promotion, détachement). Origine : RH, DAF et Direction.
const String gesteRhAffecterPoste = 'rh_affecter_poste';

/// CLÔTURER (ou archiver, avec motif) une affectation : une affectation ne se supprime jamais. Origine : RH, DAF et Direction.
const String gesteRhCloturerAffectation = 'rh_cloturer_affectation';

/// PROPOSER une ligne de rémunération (augmentation) : exige aussi le droit de consulter la rémunération. Origine : RH, DAF et Direction (Direction, 24/11/2026 : la RH propose,
/// valide et consulte ; tous les droits du domaine RH au rôle RH).
const String gesteRhProposerRemuneration = 'rh_proposer_remuneration';

/// VALIDER ou rejeter une ligne de rémunération : JAMAIS son auteur (séparation des personnes, comparée sur l'identifiant de l'agent, aucun droit ne la lève). Origine : RH, DAF et Direction.
const String gesteRhValiderRemuneration = 'rh_valider_remuneration';

/// CONSULTER la rémunération : UN SEUL droit, réglable, pour les écrans, l'import et les statistiques de masse. Origine : RH, DAF et Direction (Direction, 24/11/2026).
const String gesteRhConsulterRemuneration = 'rh_consulter_remuneration';

/// CONSULTER la carrière d'un agent (frise des affectations, sans montants ; ouvre aussi l'onglet « Sanctions disciplinaires »). Origine : RH, DAF, Direction et administrateur (11/12/2026).
const String gesteRhConsulterCarriere = 'rh_consulter_carriere';

/// OUVRIR l'écran des statistiques RH (masse salariale et salaire moyen exigent en plus la consultation de la rémunération). Origine : Direction, DAF, RH et administrateur.
const String gesteRhStatistiques = 'rh_statistiques';

/// RÉGLER LA GRILLE SALARIALE (module RH, lot 4, 24/11/2026) : poser une nouvelle version datée de la grille (catégories, échelons, coefficients, valeur de référence, règle de passage, motif) ou
/// l'importer par classeur. Une version ne se réécrit jamais. Origine : la RH, la DAF et la Direction (Direction, 24/11/2026 : tous les
/// droits du domaine RH au rôle RH).
const String gesteRhReglerGrille = 'rh_regler_grille';

/// IMPORTER LA GRILLE SALARIALE par classeur (écran `imp-grille-salariale`, jeu de la grille), ELLE SEULE : ni le personnel ni les autres jeux (validation de la Direction du 25/11/2026 :
/// « le rôle RH reçoit le droit d'importer la grille salariale » ; la DAF le garde, décision du 25/11/2026). La validation d'une rémunération reste à la Direction (`rh_valider_remuneration`, inchangé). Origine : la RH, la DAF et l'administrateur ;
/// réglable par la fiche de rôle. Sans ce geste, personne n'importe la grille, pas même le détenteur de `rh_regler_grille`.
const String gesteRhImporterGrille = 'rh_importer_grille';

/// DÉROGER AU PLAFOND de l'assurance du personnel (M10-PLF-03, Direction, 06/12/2026) : émettre un bon de prise en charge au-delà du plafond annuel, dérogation horodatée, signée et
/// motivée. Sans ce geste, le dépassement est refusé et l'excédent se facture en caisse normale. Origine : RH, Direction administrative et Direction ; réglable par la fiche de rôle.
const String gesteRhAssuranceDerogerPlafond = 'rh_assurance_deroger_plafond';

/// VÉRIFIER UN BON M10 et ENREGISTRER SON EXÉCUTION (Direction, 06/12/2026) : lire le QR interne ou saisir le numéro du bon ; valide, l'exécution s'enregistre (journalisée) ; annulé ou expiré par le
/// départ de l'agent, elle est refusée en le nommant. Ouvre l'écran « Vérifier un bon M10 » aux postes qui exécutent. Origine : laboratoire, imagerie et pharmacie (le pharmacien et le caissier du
/// dispensaire, qui tient le comptoir de la pharmacie) ; réglable par la fiche de rôle.
const String gesteRhAssuranceVerifierBon = 'rh_assurance_verifier_bon';

/// VISER AU TITRE DU SERVICE (Direction, 07/12/2026) : le visa intermédiaire du chef de service, avant la validation finale (Direction ou RH), quand le paramètre l'active. Lié au service de
/// l'agent (`visaRefusViser` : refus nommé s'il n'est pas le chef de ce service à l'organigramme). Accordé à personne d'origine : la clinique l'accorde par la fiche de rôle.
const String gesteViserService = 'viser_service';

/// DOTATIONS & ACTION SOCIALE (Direction, 08/12/2026, `docs/prd/ANALYSE-DOTATIONS-2026-12-08.md`) : trois gestes portés par la fiche de rôle (aucune migration : un geste nouveau sans
/// décision suit son origine). GÉRER : enregistrer un don entrant, valider une enveloppe, la rendre disponible en caisse, la clôturer.
const String gesteDotationGerer = 'dotation_gerer';

/// ACCORDER une prise en charge sociale au-delà du seuil (validation électronique de la Direction), clôturer une campagne gratuite.
const String gesteDotationAccorder = 'dotation_accorder';

/// INTÉGRER un don en nature au stock de la pharmacie (lots « don ») et REMETTRE gratuitement un médicament donné à un bénéficiaire.
const String gesteDotationStock = 'dotation_stock';

/// SUITE DU LOT 1 DES ÉCRANS (Direction, 08/12/2026 : `docs/suivi/LOTS-ECRANS-2026-12-08.md`) : quatre gestes qui ENGAGENT un professionnel, portés par la fiche de rôle.
/// Origines PROPOSÉES (à valider par la Direction, réglables dans la fiche de rôle).
///
/// MARQUER « TRANSMISE » une déclaration de maladie à déclaration obligatoire (écran « Maladies à déclaration obligatoire ») : la déclaration devient intangible.
const String gesteMdoTransmettre = 'mdo_transmettre';

/// ACCEPTER OU REJETER un contrôle qualité du laboratoire (le statut calculé par les règles n'est qu'une proposition). Origine : le Biologiste médical.
const String gesteLaboCqDecider = 'labo_cq_decider';

/// VISER le résultat d'une analyse sous-traitée reçu d'un laboratoire partenaire. Origine : le Biologiste médical.
const String gesteLaboSousTraitanceViser = 'labo_soustraitance_viser';

/// SIGNER un compte rendu d'imagerie (il ne se réécrit plus ensuite) et y ajouter un addendum. Origine : le Responsable Radiologie.
const String gesteImagerieCrSigner = 'imagerie_cr_signer';

/// LOT 2 DES ÉCRANS (Direction, 08/12/2026 : `docs/suivi/LOTS-ECRANS-2026-12-08.md`, RD-L2-01 à 12) : les gestes qui ENGAGENT. Origines PROPOSÉES (à valider par la
/// Direction, réglables dans la fiche de rôle) ; l'administrateur les détient d'origine (décision I du 09/12/2026). Viser une demande des services réutilise
/// [gesteViserService] (aucun second geste de visa).
///
/// LETTRER ou DÉ-LETTRER les lignes d'un compte de tiers (écran « Comptes de tiers & lettrage »).
const String gesteComptaLettrer = 'compta_lettrer';

/// CLÔTURER UN MOIS comptable (ses écritures ne se saisissent plus).
const String gesteComptaMoisCloturer = 'compta_mois_cloturer';

/// ROUVRIR UN MOIS clos (motif obligatoire).
const String gesteComptaMoisRouvrir = 'compta_mois_rouvrir';

/// ACCORDER OU REFUSER un accord préalable (enregistrer la réponse de la compagnie). Origine : le Responsable Assurance (VD-05).
const String gesteAccordPrealableDecider = 'accord_prealable_decider';

/// BLOQUER les lots d'un rappel (quarantaine) et les retirer du stock.
const String gesteRappelLotBloquer = 'rappel_lot_bloquer';

/// LIRE LA LISTE DES BÉNÉFICIAIRES d'un lot rappelé (accès réservé : elle nomme des patients).
const String gesteRappelLotBeneficiaires = 'rappel_lot_beneficiaires';

/// CLORE un événement indésirable.
const String gesteEiClore = 'ei_clore';

/// VISER un bon de décaissement (premier visa, Direction administrative et financière).
const String gesteBdViserDaf = 'bd_viser_daf';

/// APPROUVER un bon de décaissement (second visa, Direction générale).
const String gesteBdApprouverDg = 'bd_approuver_dg';

/// DÉCAISSER un bon de décaissement approuvé (la sortie de trésorerie elle-même).
const String gesteBdDecaisser = 'bd_decaisser';

/// TRAITER un bordereau de déchets biomédicaux (incinération ou enlèvement constaté).
const String gesteDasriTraiter = 'dasri_traiter';

/// Le référentiel des gestes réservés. Une donnée du domaine : le code l'interroge, il ne recopie jamais ses identifiants ni ses rôles d'origine.
const List<GesteReserve> gestesReserves = [
  GesteReserve(
      id: gesteValiderSeuil,
      libelle: 'Valider un seuil de variation brutale du laboratoire',
      module: 'M5',
      ecran: 'm5-valeurs-reference',
      rolesDefaut: ['laborantin'],
      aide: 'Rend un seuil opposable : sans lui, un seuil enregistré reste sans effet.'),
  GesteReserve(
      id: gesteValiderSeuilInterim,
      libelle: 'Valider un seuil de variation brutale avec la fonction de technicien de laboratoire',
      module: 'M5',
      ecran: 'm5-valeurs-reference',
      rolesDefaut: [],
      aide: 'Le technicien de laboratoire est exclu par défaut. Accordé à un rôle, ses agents de fonction technicien peuvent valider un seuil (en plus du droit précédent).'),
  GesteReserve(
      id: gesteDeciderPrix,
      libelle: 'Décider un changement de prix (Oui ou Non)',
      module: 'CFG',
      ecran: 'cfg-tarifs',
      rolesDefaut: ['admin', 'da', 'direction'],
      aide: 'Une proposition de prix ne change rien avant le Oui. Proposer est le droit d’éditer l’écran « Tarifs et prix » ; décider est celui-ci.'),
  GesteReserve(
      id: gesteValiderADistance,
      libelle: 'Valider à distance par une décision signée',
      module: 'CFG',
      ecran: 'cfg-tarifs',
      rolesDefaut: ['direction'],
      aide: 'Depuis un poste rattaché, un Oui vaut proposition ; ce droit permet en plus de déposer une décision signée (auteur, rôle, date, motif, empreinte) que la mère applique sous votre rôle, après avoir contrôlé ce droit chez elle. Il vaut aussi depuis le téléphone de la Direction (tableau « Validations en attente »).'),
  GesteReserve(
      id: gesteDaterPrixPasse,
      libelle: 'Dater un prix dans le passé',
      module: 'CFG',
      ecran: 'cfg-tarifs',
      rolesDefaut: ['da', 'direction'],
      aide: 'Une date d’effet antérieure à aujourd’hui, avec motif, tant qu’aucune pièce n’a utilisé la prestation depuis cette date.'),
  GesteReserve(
      id: gesteProposerPrixAchat,
      libelle: 'Proposer un changement de prix d’achat d’un produit',
      module: 'M6',
      ecran: 'm6-produits',
      rolesDefaut: ['admin', 'da', 'stock'],
      aide: 'La commande « Changer le prix d’achat » du Référentiel produits. Modifier la fiche d’un produit ne suffit plus.'),
  GesteReserve(
      id: gesteExporter,
      libelle: 'Exporter les lignes d’un tableau (Excel, CSV)',
      module: '*',
      ecran: '',
      rolesDefaut: [],
      suitEcran: true,
      aide: 'Excel (.xlsx) et CSV. Sans décision, le droit suit la lecture de l’écran : qui lit le tableau peut l’exporter. Accordé ou retiré à un rôle, il vaut pour tous les écrans. Le fichier ne porte que les colonnes et les lignes que l’écran montre, champs sensibles masqués comme à l’écran. L’impression depuis un tableau est un droit distinct.'),
  GesteReserve(
      id: gesteImprimerTableau,
      libelle: 'Imprimer depuis un tableau',
      module: '*',
      ecran: '',
      rolesDefaut: [],
      suitEcran: true,
      aide: 'La sélection cochée ou tout le filtre, en un tableau unique ou en pièces complètes (une par page). Sans décision, le droit suit la lecture de l’écran. Accordé ou retiré à un rôle, il vaut pour tous les écrans ; il est distinct du droit d’exporter.'),
  GesteReserve(
      id: gesteReglerLimiteExport,
      libelle: 'Régler la limite de lignes par export',
      module: 'CFG',
      ecran: 'cfg-systeme',
      rolesDefaut: ['admin', 'da'],
      aide: 'Le réglage « Nombre maximal de lignes par export » (Paramètres système › Paramètres). Le droit d’éditer l’écran ne suffit pas.'),
  GesteReserve(
      id: gesteCircuitCloture,
      libelle: 'Circuit de clôture : démarrer, clôturer, rouvrir un exercice',
      module: 'M12',
      ecran: 'm12-cloture',
      rolesDefaut: ['admin', 'da', 'comptable', 'direction'],
      aide: 'Démarrer la clôture, la prononcer, reprendre la saisie et rouvrir un exercice clos. Sans le droit « Démarrer et clôturer seul », celui qui a démarré ne clôture jamais.'),
  GesteReserve(
      id: gesteClotureSeul,
      libelle: 'Démarrer et clôturer un exercice seul (sans seconde personne)',
      module: 'M12',
      ecran: 'm12-cloture',
      rolesDefaut: ['comptable'],
      aide: 'Lève la séparation des personnes « jamais celui qui a démarré la clôture » pour le rôle qui détient ce droit (décision AG du 23/11/2026 : le comptable peut démarrer et clôturer seul). Il ne remplace pas le droit du circuit de clôture.'),
  GesteReserve(
      id: gesteValiderAchats,
      libelle: 'Valider les achats : arbitrer un besoin, valider une commande de stock',
      module: 'M7',
      ecran: '',
      rolesDefaut: ['da'],
      aide: 'Écrans « Expression des besoins » (vue d’arbitrage) et « Commandes ». Accorder, rejeter ou renvoyer en complément un bon d’expression de besoins, et valider une commande de stock avant sa transmission au fournisseur. Depuis un poste rattaché, le geste est transmis à la mère, qui le rejoue sous le rôle de son auteur.'),
  GesteReserve(
      id: gesteNumerotationModifier,
      libelle: 'Modifier une série de numérotation des pièces',
      module: 'CFG',
      ecran: 'cfg-fiscalite',
      rolesDefaut: ['admin', 'da'],
      aide: 'Préfixe, année, séparateur, longueur du rang et remise à 1 annuelle d’une série (Fiscalité & identité légale › Numérotation des pièces). Une modification est une version datée qui ne s’applique qu’aux pièces à venir. Depuis un poste rattaché, elle est transmise à la mère, qui l’applique.'),
  GesteReserve(
      id: gesteReglageFichiers,
      libelle: 'Régler la gestion des fichiers numérisés',
      module: 'CFG',
      ecran: 'cfg-systeme',
      rolesDefaut: ['admin', 'da'],
      aide: 'Taille maximale d’un scan, contrôle d’intégrité du dossier des scans. Se règle sur le poste mère.'),
  GesteReserve(
      id: gesteReglageOcr,
      libelle: 'Régler la lecture des scans (OCR)',
      module: 'CFG',
      ecran: 'cfg-systeme',
      rolesDefaut: ['admin', 'da'],
      aide: 'Activer ou désactiver la lecture des scans, choisir le moteur, la langue et le délai. Se règle sur le poste mère.'),
  GesteReserve(
      id: gesteTesterBoitierMecef,
      libelle: 'Tester le boîtier MECeF de ce poste',
      module: 'MECEF',
      ecran: 'mecef-boitier',
      rolesDefaut: ['admin', 'da', 'caissier'],
      aide: 'Sur le poste de caisse où le boîtier est branché : lancer « Tester le boîtier » et lire son état. Ne règle rien (le mode et la liaison se règlent sur la mère).'),
  GesteReserve(
      id: gesteReglageMecef,
      libelle: 'Régler la configuration MECeF',
      module: 'MECEF',
      ecran: 'mecef-config',
      rolesDefaut: ['admin', 'da'],
      aide: 'Le mode de certification des factures (boîtier ou e-MECeF), le modèle du boîtier et l’imprimante de caisse (modèle, largeur du papier, interface). Se règle sur le poste mère.'),
  GesteReserve(
      id: gesteReglageImprimanteCaisse,
      libelle: 'Régler l’imprimante de caisse',
      module: 'MECEF',
      ecran: 'mecef-config',
      rolesDefaut: ['admin', 'da'],
      aide: 'Modèle, largeur du papier, interface et « imprimante intégrée au boîtier » (écran « Configuration fiscale »). Droit propre, distinct de la configuration MECeF (décision AX du 23/11/2026). Un réglage prend effet aujourd’hui, jamais dans le passé. Se règle sur le poste mère.'),
  GesteReserve(
      id: gesteReglerParametresClinique,
      libelle: 'Régler les paramètres de clinique (préavis de péremption, tranches des balances âgées)',
      module: 'CFG',
      ecran: 'cfg-systeme',
      rolesDefaut: ['admin', 'da', 'comptable', 'direction'],
      aide: 'Préavis de péremption (1 à 730 jours), durée des articles immobiles, bornes des balances âgées des patients et des assureurs (première tranche 1 à 365, seconde plus grande et au plus 730). Chaque réglage est une version datée ; les états lisent la valeur à la date du jour.'),
  GesteReserve(
      id: gesteReglageEncaissementSansPrix,
      libelle: 'Régler l’encaissement d’une facture qui a une ligne sans prix',
      module: 'CFG',
      ecran: 'cfg-systeme',
      rolesDefaut: ['admin', 'da'],
      aide: 'Le réglage « Encaisser le reste d’une facture qui a une ligne sans prix » (Non par défaut : rien de la facture ne s’encaisse tant qu’une ligne attend son prix). Se règle depuis n’importe quel poste : sur un poste rattaché, la demande est transmise à la mère, qui l’applique.'),
  GesteReserve(
      id: gesteVersementAnnuler,
      libelle: 'Annuler un règlement (contre-passer ses versements)',
      module: 'M8',
      ecran: 'm8-paiements',
      rolesDefaut: ['comptable', 'da'],
      aide: 'Un versement ne se supprime jamais : l’annulation d’un règlement écrit une CONTRE-PASSATION par versement (motif obligatoire, écriture comptable inverse en brouillon) et remet les prestations en attente de règlement. Refusée sur une facture normalisée (passer par une facture d’avoir).'),
  GesteReserve(
      id: gesteVersementRegler,
      libelle: 'Régler les types et les modalités de versement',
      module: 'CFG',
      ecran: 'cfg-natures-facture',
      rolesDefaut: ['admin', 'da'],
      aide: 'Les types de versement (espèces, carte, Mobile Money, chèque, virement…) avec leur compte de trésorerie et l’exigence de référence, et leurs modalités (opérateurs Mobile Money, banques) : création, modification, archivage annulable, et CONFIRMATION d’une valeur d’attente (« à confirmer » devient « confirmé », avec motif, auteur et date ; le compte de trésorerie se choisit parmi ceux du plan comptable). Porte l’écran « Opérateurs GSM (Mobile Money) » comme celui des natures de facture.'),
  GesteReserve(
      id: gesteRapprocherMobileMoney,
      libelle: 'Rapprocher le Mobile Money',
      module: 'M8',
      ecran: 'm8-rapprochement-mm',
      rolesDefaut: ['comptable', 'da', 'admin'],
      aide: 'Confronter les versements Mobile Money saisis à la caisse au relevé de l’opérateur : la référence ET le montant doivent concorder, le versement passe alors à « rapproché » (date, auteur, journal). Un écart (référence inconnue, montant différent, doublon) est refusé en nommant et n’écrit rien.'),
  GesteReserve(
      id: gesteCaisseSession,
      libelle: 'Tenir sa caisse (ouvrir, clôturer, rembourser, alimenter)',
      module: 'M8',
      ecran: 'm8-caisse',
      rolesDefaut: ['caissier'],
      aide: 'Ouvrir sa session de caisse en déclarant le fond en espèces par billetage (comparé à la clôture précédente ou au fond fixe réglé), la clôturer par un comptage (écart, brouillard par mode et par catégorie), payer un remboursement sur bon validé et alimenter la caisse depuis le coffre. Une seule session ouverte par caissier et par poste ; sans session, la facturation et l’encaissement sont verrouillés.'),
  GesteReserve(
      id: gesteCaisseValiderCloture,
      libelle: 'Valider la clôture d’une session de caisse',
      module: 'M8',
      ecran: 'm8-sessions-caisse',
      rolesDefaut: ['comptable', 'da', 'admin'],
      aide: 'Passer une session clôturée par le caissier (EN_ATTENTE_VALIDATION) à CLOTUREE, après lecture du comptage, de l’écart et du brouillard de caisse.'),
  GesteReserve(
      id: gesteCaisseValiderBonRetour,
      libelle: 'Valider un remboursement (bon de retour ou d’avoir)',
      module: 'M8',
      ecran: 'm8-remboursements-caisse',
      rolesDefaut: ['pharmacien', 'comptable', 'da'],
      aide: 'Valider (ou refuser, avec motif) le bon qui autorise un remboursement en espèces. Retour de médicament : le pharmacien suffit ; erreur de facturation, prise en charge tardive, restitution de crédit : la validation financière (Direction, comptable) est aussi requise. Sans bon validé, la caisse ne rembourse pas.'),
  GesteReserve(
      id: gesteApprovisionnerCaisse,
      libelle: 'Approvisionner la caisse depuis le coffre',
      module: 'M8',
      ecran: 'm8-remboursements-caisse',
      rolesDefaut: ['da', 'comptable'],
      aide: 'Verser des espèces du coffre dans la session ouverte d’un caissier : mouvement interne (aucune recette), tracé, signé par son auteur, écriture équilibrée (débit de la caisse, crédit du compte du coffre réglé aux paramètres). L’alerte de liquidité se lève sous le seuil de clinique (vide par défaut).'),
  GesteReserve(
      id: gesteCaisseQualifierEcart,
      libelle: 'Qualifier et valider un écart de caisse',
      module: 'M8',
      ecran: 'm8-sessions-caisse',
      rolesDefaut: ['comptable'],
      aide: 'Dire si l’écart d’une session clôturée est un manquant (charge) ou un excédent (produit) et poser l’écriture de régularisation datée et motivée, qui solde le compte d’attente. L’agent de la session ne qualifie jamais son propre écart ; la session close n’est jamais réécrite.'),
  GesteReserve(
      id: gesteCaisseParametres,
      libelle: 'Régler les paramètres de caisse',
      module: 'M8',
      ecran: 'm8-parametres-caisse',
      rolesDefaut: ['admin', 'da'],
      aide: 'Le compte du coffre (alimentation de caisse), le fond de caisse fixe, la réserve de liquidité, le seuil de remise exceptionnelle et les coupures du franc CFA (créer, modifier, archiver). Les montants se règlent par une version datée.'),
  GesteReserve(
      id: gesteCaisseAutoriserRemise,
      libelle: 'Autoriser une remise exceptionnelle (au-delà du seuil)',
      module: 'M8',
      ecran: 'm8-facturation',
      // Décision de la Direction du 08/12/2026 : au-delà du plafond (10 % OU 10 000 FCFA), SEULE la Direction accorde la remise.
      rolesDefaut: ['direction'],
      aide: 'Une remise qui dépasse le plafond réglé aux paramètres de caisse (10 % du montant remisé OU 10 000 FCFA par facture, décision de la Direction, modifiables) n’est accordée que par la Direction ; sans ce geste, la facturation refuse en le disant.'),
  GesteReserve(
      id: gesteAccorderRemise,
      libelle: 'Accorder une remise',
      module: 'M8',
      ecran: 'm8-facturation',
      rolesDefaut: ['admin', 'direction'],
      aide: 'Poser une remise sur une prestation ou sur la facture entière, en montant ou en pourcentage, avec un motif obligatoire (auteur et date tracés). Sans ce geste, les champs de remise sont absents de « Nouvelle facture ». Au-delà du plafond (10 % OU 10 000 FCFA), seule la Direction accorde la remise. Jamais sur un bon du personnel ; jamais après l’émission (avoir).'),
  GesteReserve(
      id: gesteCaisseAccorderDiffere,
      libelle: 'Accorder un règlement différé',
      module: 'M8',
      ecran: 'm8-facturation',
      rolesDefaut: ['admin', 'da', 'direction'],
      aide: 'Laisser un patient identifié régler plus tard le reste dû d’une facture : la facture reste partielle ou impayée, un engagement de paiement daté est posé à l’émission (une tranche ou un échéancier). La durée maximale et le plafond se règlent aux paramètres de caisse ; les prestations non réglées restent bloquées. Sans ce geste, la case « Règlement différé » est absente de « Nouvelle facture ».'),
  GesteReserve(
      id: gesteAlertesCaisse,
      libelle: 'Recevoir les notifications du poste de caisse',
      module: 'M8',
      ecran: '',
      rolesDefaut: ['caissier'],
      aide: 'Les notifications adressées à la caisse. Séparer la caisse de la pharmacie : accorder ce droit au rôle qui encaisse, le retirer à celui qui délivre.'),
  GesteReserve(
      id: gesteAlertesStock,
      libelle: 'Recevoir les notifications du poste stock',
      module: 'M6',
      ecran: '',
      rolesDefaut: ['stock', 'pharmacien', 'da'],
      aide: 'Besoins accordés, réapprovisionnement et notifications adressées au stock.'),
  GesteReserve(
      id: gesteAlertesSeuilStock,
      libelle: 'Recevoir l’alerte « article sous son seuil »',
      module: 'M6',
      ecran: '',
      rolesDefaut: ['stock', 'pharmacien', 'caissier', 'da'],
      aide: 'L’alerte d’un article sous son seuil d’alerte (encore filtrée par la lecture de l’écran des alertes).'),
  GesteReserve(
      id: gesteAlertesPeremption,
      libelle: 'Recevoir l’alerte « lot périmé ou proche de la péremption »',
      module: 'M6',
      ecran: '',
      rolesDefaut: ['stock', 'pharmacien', 'caissier', 'laborantin'],
      aide: 'L’alerte de péremption d’un lot (encore filtrée par la lecture de l’écran des lots).'),
  GesteReserve(
      id: gesteAlertesMecefRejet,
      libelle: 'Recevoir l’alerte « facture rejetée par la MECeF »',
      module: 'MECEF',
      ecran: '',
      rolesDefaut: ['caissier', 'comptable', 'da', 'assistant_comptable'],
      aide: 'Une facture rejetée par l’administration fiscale, à corriger puis retransmettre.'),
  GesteReserve(
      id: gesteMecefRetransmettre,
      libelle: 'Retransmettre une pièce à la MECeF (une fois)',
      module: 'MECEF',
      ecran: 'mecef-transmission',
      rolesDefaut: ['caissier', 'da', 'admin'],
      aide: 'Corriger et retransmettre une pièce refusée, expirée ou en attente : une seule fois sans le droit suivant. Jamais une vente normalisée.'),
  GesteReserve(
      id: gesteMecefRetransmettreSansLimite,
      libelle: 'Retransmettre une pièce à la MECeF sans limite',
      module: 'MECEF',
      ecran: 'mecef-transmission',
      rolesDefaut: ['da', 'admin'],
      aide: 'Retransmettre une pièce déjà retransmise une fois (s’ajoute au droit précédent).'),
  // --- Aucune liste de rôles en dur (compléments du 16/11/2026) : gestes transverses, origine = la liste d'avant. ---
  GesteReserve(
      id: gesteAlertesComptable,
      libelle: 'Recevoir les notifications du poste comptable',
      module: '*',
      ecran: '',
      rolesDefaut: ['comptable', 'assistant_comptable', 'aide_comptable', 'da'],
      aide: 'Les notifications adressées au poste comptable (besoin accordé, engagement).'),
  GesteReserve(
      id: gesteAlertesDirection,
      libelle: 'Recevoir les notifications du poste de la Direction',
      module: '*',
      ecran: '',
      rolesDefaut: ['direction', 'da', 'dm'],
      aide: 'Les notifications adressées à la Direction.'),
  GesteReserve(
      id: gesteAlertesImagerie,
      libelle: 'Recevoir les notifications du poste d’imagerie',
      module: '*',
      ecran: '',
      rolesDefaut: ['echographiste', 'responsable_radiologie'],
      aide: 'Les demandes d’imagerie adressées au poste d’imagerie.'),
  GesteReserve(
      id: gesteAlertesLaboratoire,
      libelle: 'Recevoir les notifications et alertes du laboratoire',
      module: '*',
      ecran: '',
      rolesDefaut: ['laborantin'],
      aide: 'Notifications adressées au laboratoire, analyses réglées à prélever, échantillons reçus à saisir.'),
  GesteReserve(
      id: gesteAlertesPrescripteur,
      libelle: 'Recevoir les notifications du prescripteur',
      module: '*',
      ecran: '',
      rolesDefaut: ['medecin', 'chirurgien', 'anesthesiste', 'dm'],
      aide: 'Résultat disponible ou rectifié.'),
  GesteReserve(
      id: gesteAlertesSalleSoins,
      libelle: 'Recevoir les notifications de la salle de soins',
      module: '*',
      ecran: '',
      rolesDefaut: ['infirmier', 'aide_soignant', 'surveillant'],
      aide: 'Prescriptions de soins adressées à la salle de soins.'),
  GesteReserve(
      id: gesteAlertesHospitalisation,
      libelle: 'Recevoir les notifications de l’hospitalisation',
      module: '*',
      ecran: '',
      rolesDefaut: ['infirmier', 'aide_soignant', 'surveillant', 'medecin'],
      aide: 'Notifications adressées à l’hospitalisation.'),
  GesteReserve(
      id: gesteAlertesEcheancesFiscales,
      libelle: 'Recevoir l’alerte « échéance fiscale dépassée »',
      module: '*',
      ecran: '',
      rolesDefaut: ['comptable', 'da', 'assistant_comptable', 'direction'],
      aide: 'Une échéance du calendrier fiscal dépassée et non payée.'),
  GesteReserve(
      id: gesteAlertesCreances,
      libelle: 'Recevoir l’alerte « créance assureur en souffrance »',
      module: '*',
      ecran: '',
      rolesDefaut: ['da', 'comptable', 'direction', 'assistant_comptable', 'aide_comptable', 'responsable_assurance'],
      aide: 'Les créances assureur au-delà du seuil des objectifs de pilotage.'),
  GesteReserve(
      id: gesteAlertesBesoinsAValider,
      libelle: 'Recevoir l’alerte « bon de besoins à valider »',
      module: '*',
      ecran: '',
      rolesDefaut: ['da', 'direction'],
      aide: 'Un bon d’expression de besoins soumis. Arbitrer reste le geste « Valider les achats ».'),
  GesteReserve(
      id: gesteAlertesEcrituresBrouillon,
      libelle: 'Recevoir l’alerte « pièce comptable en brouillon »',
      module: '*',
      ecran: '',
      rolesDefaut: ['comptable', 'da', 'aide_comptable'],
      aide: 'Une pièce comptable en brouillon à contrôler.'),
  GesteReserve(
      id: gesteAlertesDoublonsSync,
      libelle: 'Recevoir l’alerte « doublon détecté par la synchronisation »',
      module: '*',
      ecran: '',
      rolesDefaut: ['direction', 'da', 'comptable', 'admin'],
      aide: 'Dossier, facture, encaissement, délivrance, avoir ou écriture en double, lit en conflit, stock négatif.'),
  GesteReserve(
      id: gesteConflitsTrancher,
      libelle: 'Trancher un conflit entre postes',
      module: '*',
      ecran: '',
      rolesDefaut: ['da', 'direction', 'admin'],
      aide: 'Trancher un champ écrit sur deux postes, arbitrer deux couvertures ouvertes, et en recevoir l’alerte. L’appareil de la mère tranche toujours à son retour.'),
  GesteReserve(
      id: gesteSyncValiderFlux,
      libelle: 'Valider ou rejeter un flux échangé entre postes',
      module: '*',
      ecran: '',
      rolesDefaut: ['da', 'admin'],
      aide: 'La validation institutionnelle d’un flux de la règle de fusion pair.'),
  GesteReserve(
      id: gesteSystemeAdministrer,
      libelle: 'Administrer le système : poste mère et onglet « Système »',
      module: '*',
      ecran: '',
      rolesDefaut: ['admin', 'da'],
      aide: 'Les écrans du groupe « Poste mère » (exploitation, cycle, plateforme) et l’onglet « Système » du ruban. Il n’ouvre pas les écrans : la matrice les règle à part.'),
  GesteReserve(
      id: gesteInstallationConduire,
      libelle: 'Conduire l’assistant d’installation',
      module: '*',
      ecran: '',
      rolesDefaut: ['admin'],
      aide: 'L’assistant d’installation proposé tant qu’il est en cours sur ce poste.'),
  GesteReserve(
      id: gesteDoubleFacteurImpose,
      libelle: 'Double facteur imposé au rôle',
      module: '*',
      ecran: '',
      rolesDefaut: ['dm', 'da', 'direction', 'admin'],
      aide: 'Le double facteur est coché d’office et imposé aux comptes du rôle, que la case soit cochée ou non.'),
  GesteReserve(
      id: gesteComptesReinitialiser,
      libelle: 'Réinitialiser le mot de passe d’un autre compte',
      module: '*',
      ecran: '',
      rolesDefaut: ['admin'],
      aide: 'Jamais son propre compte.'),
  GesteReserve(
      id: gesteReglageVerrouSecours,
      // Libellé élargi (Direction, 01/12/2026) : le geste règle aussi le délai d'un poste ORDINAIRE (valeur propre d'un fileul). L'identifiant technique ne change pas.
      libelle: 'Régler le verrou de session des postes',
      module: '*',
      ecran: '',
      rolesDefaut: ['admin', 'da'],
      aide: 'Les délais de verrouillage d’un poste ordinaire et d’un poste de secours (valeurs de la clinique, et valeurs propres d’un poste fileul), et la désignation du poste de secours.'),
  GesteReserve(
      id: gesteReglageHorsSite,
      libelle: 'Régler la copie hors site des sauvegardes',
      module: '*',
      ecran: '',
      rolesDefaut: ['admin', 'da'],
      aide: 'Destination, chiffrement et contrôle de la copie hors site.'),
  GesteReserve(
      id: gesteGererAppairage,
      libelle: 'Gérer l’appairage des postes et des mobiles',
      module: 'MERE',
      ecran: 'mere-appareils',
      rolesDefaut: ['admin', 'direction'],
      aide: 'Émettre un code d’appairage attribué à un utilisateur système, modifier un code en attente ou un appareil appairé, annuler ou régénérer un code, révoquer un appareil (motif obligatoire, jamais de suppression) ; reçoit les notifications d’appairage.'),
  GesteReserve(
      id: gesteApprouverAccesEleve,
      libelle: 'Approuver une demande d’accès à un rôle à privilèges élevés',
      module: 'MERE',
      ecran: 'mere-appareils',
      rolesDefaut: ['admin', 'direction', 'da'],
      aide: 'Écran « Demandes d’accès » de la console de la mère : accorder à un poste fileul qui l’a demandé un rôle à privilèges élevés (un rôle qui détient ce geste ou celui de la gestion de l’appairage), après une confirmation renforcée (l’identifiant du demandeur ressaisi).'),
  GesteReserve(
      id: gesteReglageSms,
      libelle: 'Régler la passerelle SMS et tester l’envoi',
      module: 'MERE',
      ecran: 'mere-sms-passerelle',
      rolesDefaut: ['admin', 'da'],
      aide: 'Ouvrir ou fermer la passerelle SMS (fermée par défaut), envoyer un SMS d’essai, composer et déposer un SMS au relais depuis un modèle de message. Le journal des envois se lit avec le seul droit de l’écran.'),
  GesteReserve(
      id: gesteFiscalValiderConfiguration,
      libelle: 'Valider la configuration fiscale',
      module: '*',
      ecran: '',
      rolesDefaut: ['direction', 'da', 'admin'],
      aide: 'Identité légale, obligations fiscales et paramètres ORTB datés.'),
  GesteReserve(
      id: gesteAibTenir,
      libelle: 'Tenir le barème de l’AIB et ses réglages',
      module: '*',
      ecran: '',
      rolesDefaut: ['comptable', 'admin', 'da'],
      aide: 'Écrire une version du barème ou d’un réglage de l’AIB. La Direction lit sans écrire.'),
  GesteReserve(
      id: gesteFiscalConfirmer,
      libelle: 'Confirmer un taux fiscal et saisir le taux de l’AIB',
      module: '*',
      ecran: '',
      rolesDefaut: ['comptable', 'da', 'admin'],
      aide: 'Le bouton « Confirmer » des taux fiscaux (CNSS, VPS, barème de l’ITS, TVA…) ET l’arrêt d’une version du barème de l’AIB (écrans « Validations de l’AIB » et « Acompte sur impôt (AIB) ») : un seul droit, plus de double porte. Motif obligatoire, auteur et date tracés ; rien n’est écrasé, la confirmation s’ajoute à une date d’effet.'),
  GesteReserve(
      id: gesteEmettreFactureTiers,
      libelle: 'Émettre une facture à un tiers payeur',
      module: 'M9',
      ecran: '',
      rolesDefaut: ['admin', 'caissier', 'da', 'comptable', 'responsable_assurance'],
      aide: 'Tenir la fiche d’un tiers payeur, proposer et émettre sa facture (une ou plusieurs prestations, un ou plusieurs patients, jamais une prestation pour deux tiers), enregistrer un règlement reçu. Le caissier propose et émet : il ne décide jamais de l’AIB (geste « aib_tenir »). Par défaut : administrateur, caissier, Directrice Administrative, comptable et Responsable Assurance.'),
  GesteReserve(
      id: gesteConfirmerGrilleAssure,
      libelle: 'Confirmer la grille propre d’un assuré',
      module: 'M9',
      ecran: '',
      rolesDefaut: ['admin', 'da', 'responsable_assurance'],
      aide: 'Faire tomber la marque « grille à vérifier par l’Assurance » posée quand la caisse saisit la grille propre d’un assuré (« Assurés et cartes », caisse). Celui qui a saisi la grille ne confirme pas sa propre saisie. Par défaut : administrateur, Directrice Administrative et Responsable Assurance.'),
  GesteReserve(
      id: gesteCorrigerFactureTiers,
      libelle: 'Corriger une facture à un tiers payeur (avoir, lettrage)',
      module: 'M9',
      ecran: '',
      rolesDefaut: ['admin', 'comptable', 'da'],
      aide: 'Émettre l’avoir d’une facture à un tiers payeur, lettrer un règlement sur ses factures, défaire un lettrage (motif obligatoire). Par défaut : administrateur, comptable et Directrice Administrative.'),
  GesteReserve(
      id: gesteClotureInventaire,
      libelle: 'Passer des écritures d’inventaire pendant la clôture',
      module: '*',
      ecran: '',
      rolesDefaut: ['comptable', 'da'],
      aide: 'Pendant qu’un exercice est EN CLÔTURE, les modules n’y écrivent plus ; seuls les rôles qui détiennent ce droit y passent leurs écritures d’inventaire, en saisie manuelle (la saisie des dépenses, la garde des écritures et la mise de côté des pièces d’un fileul le lisent). Remplace le réglage « liste de rôles » : une case de la fiche de rôle.'),
  GesteReserve(
      id: gesteValidationsVueComplete,
      libelle: 'Voir toutes les familles au centre des validations',
      module: '*',
      ecran: '',
      rolesDefaut: ['direction', 'da', 'admin'],
      aide: 'Sans ce droit, un profil ne voit que les familles qu’il valide.'),
  GesteReserve(
      id: gesteConsulterTableauMobile,
      libelle: 'Consulter le tableau de bord et les validations sur un téléphone',
      module: '*',
      ecran: '',
      rolesDefaut: ['direction', 'da', 'dm', 'comptable'],
      aide: 'Le téléphone reçoit de la mère, par le canal chiffré, des indicateurs agrégés et des ventilations sans aucun nom de patient (jamais un effectif inférieur à 5) et la liste des éléments à valider : il les consulte ; valider depuis le téléphone est le droit « Valider à distance ».'),
  GesteReserve(
      id: gesteValidationsCentreElargi,
      libelle: 'Centre des validations élargi',
      module: '*',
      ecran: '',
      rolesDefaut: ['da', 'admin', 'direction', 'dm', 'comptable', 'surveillant', 'agentadmin'],
      aide: 'Les profils qui ouvraient le centre des validations y gardent toutes les rubriques ; les autres n’y voient que les familles de leur rôle.'),
  GesteReserve(
      id: gesteValiderRefDirection,
      libelle: 'Valider les référentiels du ressort de la Direction',
      module: '*',
      ecran: '',
      rolesDefaut: ['direction', 'da', 'admin'],
      aide: 'Modèles d’enquête, tarifs des actes et des analyses, valorisation de la reprise de stock, objectifs de pilotage, modèles de badge, jeux d’import, modèles de messages, barème de l’ITS.'),
  GesteReserve(
      id: gesteValiderRefLabo,
      libelle: 'Valider les variables et unités du laboratoire',
      module: '*',
      ecran: '',
      rolesDefaut: ['laborantin'],
      aide: 'Les bornes suppléées du laboratoire.'),
  GesteReserve(
      id: gesteValiderRefPathologies,
      libelle: 'Valider les pathologies',
      module: '*',
      ecran: '',
      rolesDefaut: ['dm', 'medecin'],
      aide: 'Le tableau de morbidité.'),
  GesteReserve(
      id: gesteValiderRefImagerie,
      libelle: 'Valider le catalogue de l’imagerie',
      module: '*',
      ecran: '',
      rolesDefaut: ['echographiste', 'responsable_radiologie', 'dm'],
      aide: 'Examens et variables de l’imagerie.'),
  GesteReserve(
      id: gesteValiderRefBloc,
      libelle: 'Valider les check-listes du bloc',
      module: '*',
      ecran: '',
      rolesDefaut: ['responsable_bloc', 'chirurgien', 'anesthesiste'],
      aide: 'Check-listes d’entrée et de sortie, échelles ASA et Mallampati.'),
  GesteReserve(
      id: gesteValiderRefRepartition,
      libelle: 'Valider la répartition fixe et variable des charges',
      module: '*',
      ecran: '',
      rolesDefaut: ['comptable', 'direction', 'da', 'admin'],
      aide: 'La répartition proposée des comptes de charge (seuil de rentabilité).'),
  GesteReserve(
      id: gesteValiderRefBaremeAib,
      libelle: 'Valider le barème de l’AIB (marquage « à valider »)',
      module: '*',
      ecran: '',
      rolesDefaut: ['direction', 'da', 'admin', 'comptable'],
      aide: 'Le marquage « à valider » d’une version du barème au centre des validations.'),
  GesteReserve(
      id: gesteRhRegler,
      libelle: 'Régler le personnel',
      module: '*',
      ecran: '',
      rolesDefaut: ['admin', 'da'],
      aide: 'Circuit de validation des présences, « l’agent modifie directement », délai du pointage par badge, copie de la fiche de paie sur le téléphone.'),
  GesteReserve(
      id: gesteRhPlanningIndividuel,
      libelle: 'Écrire le planning individuel d’un agent',
      module: '*',
      ecran: '',
      rolesDefaut: ['surveillant', 'da', 'admin'],
      aide: 'Poser le régime individuel d’un agent (dérogation, remplacement, retour à la catégorie) à l’onglet « Planning individuel » de la fiche du personnel. Ne donne aucun autre droit RH ni aucune lecture de rémunération.'),
  GesteReserve(
      id: gesteRhEncadrer,
      libelle: 'Encadrer le planning du personnel',
      module: '*',
      ecran: '',
      rolesDefaut: ['surveillant', 'da', 'admin'],
      aide: 'Poser et retirer le planning, voir et valider les propositions des agents, régulariser un pointage, consigner l’avis du chef de service sur un ordre de mission.'),
  GesteReserve(
      id: gesteRhEtapeSurveillant,
      libelle: 'Valider l’étape « surveillant » du circuit RH',
      module: '*',
      ecran: '',
      rolesDefaut: ['surveillant', 'rh', 'admin'],
      aide: 'Présences, absences et missions à l’étape du surveillant.'),
  GesteReserve(
      id: gesteRhEtapeDaf,
      libelle: 'Valider l’étape « directrice administrative » du circuit RH',
      module: '*',
      ecran: '',
      rolesDefaut: ['da', 'rh', 'admin'],
      aide: 'Présences, absences et missions à l’étape de la directrice administrative.'),
  GesteReserve(
      id: gesteRhPointerBadge,
      libelle: 'Pointer un badge',
      module: '*',
      ecran: '',
      rolesDefaut: ['surveillant', 'da', 'admin', 'direction', 'rh'],
      aide: 'Le pointage par badge à l’écran de vérification, quand le réglage est actif.'),
  GesteReserve(
      id: gesteRhExporterPointagePaie,
      libelle: 'Exporter le pointage vers la paie',
      module: '*',
      ecran: '',
      rolesDefaut: ['surveillant', 'rh', 'da', 'admin'],
      aide: 'Proposer à la paie les heures supplémentaires d’un mois issues du pointage rapproché des vacations : les déclarations naissent non validées, la paie les valide.'),
  GesteReserve(
      id: gesteQualiteModerer,
      libelle: 'Modérer les commentaires de satisfaction',
      module: '*',
      ecran: '',
      rolesDefaut: ['direction', 'da', 'admin'],
      aide: 'Publier ou masquer (avec motif) les commentaires libres reçus des patients : seul un commentaire publié paraît dans un rapport ou une impression.'),
  GesteReserve(
      id: gesteRhConfirmerValeur,
      libelle: 'Confirmer une valeur d’attente du dossier d’un agent',
      module: '*',
      ecran: '',
      rolesDefaut: ['da', 'admin'],
      aide: 'Lever le marquage « provisoire » du salaire, de la catégorie, de la date d’embauche ou du numéro CNSS d’un agent, sur motif journalisé.'),
  GesteReserve(
      id: gesteFicheEquipePersonnel,
      libelle: 'Ouvrir la fiche du personnel de son équipe',
      module: '*',
      ecran: '',
      rolesDefaut: ['surveillant'],
      aide: 'Ouvrir la fiche COMPLÈTE d’un agent des services dont on a la charge, sans les champs de paie (salaire, CNSS, assurance, primes), masqués par le domaine.'),
  GesteReserve(
      id: gesteRhPlanningPersonnalise,
      libelle: 'Régler le planning personnalisé d’un agent',
      module: '*',
      ecran: '',
      rolesDefaut: ['surveillant', 'da', 'admin'],
      aide: 'Définir le modèle (hebdomadaire ou mensuel) d’un agent et l’appliquer à une période : vacations écrites validées par celui qui applique. Le surveillant le règle pour SON équipe seulement.'),
  GesteReserve(
      id: gesteBlocProgrammer,
      libelle: 'Programmer une intervention au bloc',
      module: 'M3',
      ecran: 'm3-bloc-programmation',
      rolesDefaut: ['chirurgien', 'surveillant', 'admin', 'responsable_bloc'],
      aide: 'Choisir la salle, l’horaire et l’équipe d’une intervention, et les modifier tant qu’elle n’est ni terminée ni annulée ; une salle ou une personne ne peut pas être sur deux interventions qui se chevauchent.'),
  GesteReserve(
      id: gesteBlocAnnuler,
      libelle: 'Annuler une intervention programmée',
      module: 'M3',
      ecran: 'm3-bloc-programmation',
      rolesDefaut: ['chirurgien', 'surveillant', 'direction', 'admin', 'responsable_bloc'],
      aide: 'Annuler une intervention programmée ou en cours en disant pourquoi ; la fiche est gardée avec son motif et libère la salle et l’équipe.'),
  GesteReserve(
      id: gesteBlocSignerConsentement,
      libelle: 'Faire signer le consentement éclairé d’une intervention',
      module: 'M3',
      ecran: 'm3-bloc-dossier',
      rolesDefaut: ['chirurgien', 'anesthesiste', 'medecin', 'infirmier', 'responsable_bloc'],
      aide: 'Enregistrer la signature du patient ou de son représentant (nom, date, empreinte du texte lu) au dossier opératoire, ou la révoquer avec un motif.'),
  GesteReserve(
      id: gesteBlocValiderTexteConsentement,
      libelle: 'Valider un texte de consentement éclairé',
      module: 'M3',
      ecran: 'm3-bloc-programmation',
      rolesDefaut: ['dm', 'chirurgien', 'responsable_bloc'],
      aide: 'Valider (avec la date et le nom du validateur) un texte de consentement rédigé en brouillon : sans cela, aucun patient ne peut le signer. Une version validée ne se réécrit pas, on en ajoute une nouvelle.'),
  GesteReserve(
      id: gesteConsulterServiceMobile,
      libelle: 'Consulter « Mon service » sur un téléphone',
      module: 'M3',
      ecran: 'm3-poste-soins',
      rolesDefaut: ['infirmier', 'sage_femme', 'aide_soignant'],
      aide: 'Recevoir sur le téléphone, de la mère et par le canal chiffré, les patients du service du soignant (aile fixée à l’appairage) : constantes récentes, soins dus, traitements à administrer, alertes, avec la date de la donnée. Rien d’un autre service ne part.'),
  GesteReserve(
      id: gesteExecuterServiceMobile,
      libelle: 'Exécuter les soins du service depuis un téléphone',
      module: 'M3',
      ecran: 'm3-poste-soins',
      rolesDefaut: ['infirmier', 'sage_femme'],
      aide: 'Marquer un soin « Fait » ou « Administrer » un traitement depuis le téléphone : le dépôt est signé et la mère l’applique par les gestes existants, avec leurs refus nommés ; sans ce droit les commandes sont absentes du téléphone.'),
  GesteReserve(
      id: gesteRapportsModelesEditer,
      libelle: 'Éditer les modèles de rapports',
      module: 'RAP',
      ecran: 'rapports-generateur',
      rolesDefaut: ['direction', 'da'],
      aide: 'Créer, modifier (nouvelle version datée, avec le motif), dupliquer, archiver ou importer un modèle de rapport : nom, destinataire, sections, texte d’introduction et de conclusion. Les quatre modèles d’origine ne sont jamais écrasés ; un rapport déjà généré garde le texte du modèle tel qu’il était.'),
  GesteReserve(
      id: gesteHosDeposerSoins,
      libelle: 'Déposer des soins et des administrations depuis un poste',
      module: 'M3',
      ecran: 'm3-poste-soins',
      rolesDefaut: ['infirmier', 'sage_femme', 'surveillant'],
      aide: 'Les soins faits et les administrations saisis sur un poste rattaché remontent à la mère ; elle relit ce droit pour le rôle de l’auteur.'),
  GesteReserve(
      id: gesteHosDeposerOrdres,
      libelle: 'Déposer des ordres médicaux et des prescriptions depuis un poste',
      module: 'M3',
      ecran: 'm3-poste-soins',
      rolesDefaut: ['medecin', 'chirurgien', 'anesthesiste', 'dm'],
      aide: 'Les ordres et prescriptions d’hospitalisation saisis (ou modifiés, ou annulés) sur un poste rattaché remontent à la mère ; elle relit ce droit pour le rôle de l’auteur.'),
  GesteReserve(
      id: gesteHosDeposerReglement,
      libelle: 'Déposer le règlement d’un ordre ou d’une prescription depuis un poste',
      module: 'M3',
      ecran: 'm3-poste-soins',
      rolesDefaut: ['caissier', 'pharmacien'],
      aide: 'Le passage d’un ordre de « bloqué » à « en attente » et le statut de paiement d’une prescription, écrits par la caisse d’un poste rattaché, remontent à la mère.'),
  GesteReserve(
      id: gesteSiglesResoudreCollisions,
      libelle: 'Résoudre les collisions de sigles',
      module: '*',
      ecran: '',
      rolesDefaut: ['direction', 'admin'],
      aide: 'Ré-attribuer d’un coup le sigle suivant libre aux éléments non utilisés qui partagent un sigle (jamais une pièce déjà délivrée).'),
  GesteReserve(
      id: gesteImagerieExecuter,
      libelle: 'Exécuter l’imagerie sans la prescrire',
      module: '*',
      ecran: '',
      rolesDefaut: ['echographiste', 'responsable_radiologie'],
      aide: 'Lire tous les comptes rendus d’imagerie, ouvrir celui d’un examen payé, ne jamais créer de demande (prescrire n’est pas exécuter).'),
  GesteReserve(
      id: gesteRubriquesChirurgicales,
      libelle: 'Écrire les rubriques chirurgicales du dossier de consultation',
      module: '*',
      ecran: '',
      rolesDefaut: ['chirurgien'],
      aide: 'Les rubriques chirurgicales s’écrivent par le chirurgien et se lisent par tous.'),
  GesteReserve(
      id: gesteAchatsRegistre,
      libelle: 'Voir les besoins validés et le registre complet des achats',
      module: '*',
      ecran: '',
      rolesDefaut: ['comptable', 'stock', 'da', 'direction', 'admin', 'aide_comptable'],
      aide: 'Les vues « Besoins validés » et « Tous les bons » de l’expression des besoins.'),
  GesteReserve(
      id: gestePtaAdopter,
      libelle: 'Adopter, renvoyer ou clôturer le plan de travail annuel',
      module: 'M13',
      ecran: 'm13-plan-annuel',
      rolesDefaut: ['direction', 'da'],
      aide: 'Adopter un plan soumis (motif et date, jamais par celui qui l’a soumis), le renvoyer en brouillon, le clôturer avec son bilan. Depuis un poste rattaché, le geste est transmis à la mère, qui l’applique.'),
  GesteReserve(
      id: gestePtaRegler,
      libelle: 'Régler les référentiels du plan de travail annuel',
      module: 'M13',
      ecran: 'm13-plan-annuel',
      rolesDefaut: ['admin', 'da'],
      aide: 'Axes, états d’avancement et sources de financement du plan (écran du plan, carte « Référentiels du plan »), périodicité, seuil d’alerte de retard et préfixe de numérotation (Paramètres, famille « Plan de travail annuel »).'),
  GesteReserve(
      id: gesteAlertesPtaRetard,
      libelle: 'Recevoir l’alerte « action du plan de travail annuel en retard »',
      module: '*',
      ecran: '',
      rolesDefaut: ['direction', 'da'],
      aide: 'Une ligne par action non terminée dont la période est échue depuis plus que le seuil réglé.'),
  GesteReserve(
      id: gesteBaseExporter,
      libelle: 'Exporter la base complète (fichier portable chiffré)',
      module: '*',
      ecran: '',
      rolesDefaut: ['admin', 'da'],
      aide: 'Un fichier unique : manifeste lisible (version du logiciel et du schéma, date, clinique, compteurs, empreinte) et contenu compressé chiffré par la clé de la clinique. Aucune clé, aucun haché de mot de passe dans le fichier. Sur un fileul, la file des saisies non confirmées voyage avec.'),
  GesteReserve(
      id: gesteBaseImporter,
      libelle: 'Importer une base depuis un export portable',
      module: '*',
      ecran: '',
      rolesDefaut: ['admin', 'da'],
      aide: 'Contrôle l’empreinte, le déchiffrement, la clinique et la version du format, applique la chaîne de migrations, écrit dans un magasin NEUF ; la mise en service est un second geste explicite, tracé. Un fileul rattaché remplace son magasin après une copie préalable vérifiée et reste soumis à la mère.'),
  GesteReserve(
      id: gesteMajLeverBlocage,
      libelle: 'Lever le blocage d’une mise à jour (force majeure)',
      module: '*',
      ecran: '',
      rolesDefaut: ['admin', 'da'],
      aide: 'Autorise l’installation sans sauvegarde vérifiée de moins de N heures. Le motif est obligatoire ; l’auteur, la date et le motif sont journalisés.'),
  GesteReserve(
      id: gesteLancerMiseAJour,
      libelle: 'Lancer la mise à jour du logiciel (parcours guidé)',
      module: '*',
      ecran: '',
      rolesDefaut: ['admin', 'da'],
      aide: 'Un seul droit pour tout le parcours : copie vérifiée récente, export portable chiffré, migration de format explicite, contrôle, retour arrière, restauration de la clé de la clinique.'),
  GesteReserve(
      id: gesteRepriseEmettre,
      libelle: 'Émettre un code de reprise d’un poste fileul',
      module: 'MERE',
      ecran: 'mere-reprise-poste',
      rolesDefaut: ['admin', 'da'],
      aide: 'Écran « Reprise d’un poste » de la console de la mère. Le code remet à un poste neuf les plages de numéros et les baux d’un ancien poste fileul et révoque ce dernier ; il s’affiche une seule fois, vaut le temps que la mère annonce, et n’est jamais écrit au journal (seuls le poste repris et l’échéance le sont).'),
  GesteReserve(
      id: gesteDocumentsFiscauxImporter,
      libelle: 'Importer ou archiver la liasse fiscale déposée et le classeur de baseline',
      module: 'M12',
      ecran: 'm12-liasse-import',
      // L'administrateur système le reçoit aussi d'origine (demande de l'utilisateur du 11/12/2026 ; migration `RD-1112-ADMIN-LIASSE` pour les postes installés).
      rolesDefaut: ['comptable', 'da', 'admin'],
      aide: 'Poser une nouvelle version datée (source, date de dépôt, auteur) d’une liasse ou d’un classeur, ou en archiver une avec motif : rien n’est supprimé, la plus récente fait foi, les états financiers la lisent. Depuis un poste rattaché, la demande d’import est transmise à la mère, qui la rejoue sous votre rôle ; l’archivage d’une version se fait sur la mère.'),
  GesteReserve(
      id: gesteFichesAideValider,
      libelle: 'Valider une fiche d’aide de l’assistant',
      module: 'CFG',
      ecran: 'cfg-fiches-aide',
      rolesDefaut: ['direction', 'da', 'admin'],
      aide: 'Rendre une procédure ou une définition citable par l’assistant : validateur nommé et date, jamais par l’auteur de la fiche. Une fiche qui engage un professionnel (check-liste du bloc) exige en plus le geste de ce professionnel, son nom et la date. Depuis un poste rattaché, la validation est transmise à la mère, qui la rejoue sous votre rôle.'),
  GesteReserve(
      id: gesteCertificatRediger,
      libelle: 'Rédiger ou corriger le texte d’un certificat médical',
      module: 'M1',
      ecran: 'm1-pieces',
      rolesDefaut: ['dm', 'medecin', 'chirurgien'],
      aide: 'Saisir le texte (mentions de la trame, texte libre) d’un certificat médical à la délivrance, ou le corriger par un NOUVEAU certificat qui référence l’ancien (archivé avec son motif). Un certificat délivré ne se réécrit jamais.'),
  GesteReserve(
      id: gesteCertificatModelesRegler,
      libelle: 'Régler les modèles de texte des certificats',
      module: 'CFG',
      ecran: 'cfg-types-piece',
      rolesDefaut: ['admin', 'dm', 'direction'],
      aide: 'Poser une nouvelle version datée (motif, auteur) du texte type d’un certificat. Une version ne se réécrit pas ; elle ne change jamais un certificat déjà délivré.'),
  GesteReserve(
      id: gesteCertificatTextesContresigner,
      libelle: 'Contresigner le texte en vigueur d’une pièce certifiante',
      module: 'CFG',
      ecran: 'cfg-types-piece',
      rolesDefaut: ['dm', 'admin'],
      aide: 'Lever la mention « Modèle proposé, à valider par … » d’un texte de certificat adopté par défaut ; la contresignature est tracée (nom, rôle, date). Le texte, lui, ne change pas.'),
  GesteReserve(

      id: gesteSyncDeclencher,
      libelle: 'Déclencher la synchronisation à la main',
      module: '*',
      ecran: '',
      rolesDefaut: ['admin', 'da', 'direction'],
      aide: 'Les boutons « Envoyer », « Recevoir » et « Envoi sur tous les postes fileuls » de la fenêtre « Synchronisation » de la barre supérieure. Sans lui, ils sont absents ; l’état reste lisible.'),
  GesteReserve(

      id: gesteReglageEditeur,
      libelle: 'Régler les coordonnées de l’éditeur',
      module: 'CFG',
      ecran: 'cfg-systeme',
      rolesDefaut: ['admin'],
      aide: 'Nom, fonction, adresses e-mail, téléphone et horaires de l’éditeur du logiciel, affichés par « Contactez l’éditeur » et « Aide & À propos ». Chaque modification est une version datée. Les horaires vides ne sont pas affichés.'),
  GesteReserve(
      id: gesteRhAffecterPoste,
      libelle: 'Affecter un agent à un poste',
      module: 'M10',
      ecran: '',
      rolesDefaut: ['rh', 'da', 'direction'],
      aide: 'Ouvrir une affectation (principale, intérim, mutation, promotion, détachement) : un agent peut occuper plusieurs postes, un poste porte plusieurs titulaires jusqu’à son effectif cible. Une affectation ne se supprime jamais.'),
  GesteReserve(
      id: gesteRhCloturerAffectation,
      libelle: 'Clôturer ou archiver une affectation',
      module: 'M10',
      ecran: '',
      rolesDefaut: ['rh', 'da', 'direction'],
      aide: 'Poser la date de fin et le motif d’une affectation, ou l’archiver avec motif : elle reste lisible dans l’historique, rien n’est supprimé.'),
  GesteReserve(
      id: gesteRhProposerRemuneration,
      libelle: 'Proposer une augmentation de rémunération',
      module: 'M10',
      ecran: '',
      rolesDefaut: ['rh', 'da', 'direction'],
      aide: 'Proposer une ligne de rémunération datée (ancien et nouveau montant, motif) ; elle n’entre en vigueur qu’après validation par une autre personne.'),
  GesteReserve(
      id: gesteRhValiderRemuneration,
      libelle: 'Valider ou rejeter une ligne de rémunération',
      module: 'M10',
      ecran: '',
      rolesDefaut: ['rh', 'da', 'direction'],
      aide: 'Valider ou rejeter une ligne proposée, jamais celle dont on est l’auteur : aucun droit ne lève cette séparation.'),
  GesteReserve(
      id: gesteRhConsulterRemuneration,
      libelle: 'Consulter la rémunération du personnel',
      module: 'M10',
      ecran: '',
      rolesDefaut: ['rh', 'da', 'direction'],
      aide: 'Le SEUL droit de lire les montants (fiche, carrière, import, masse salariale et salaire moyen des statistiques). Sans lui, la mention « Information restreinte » s’affiche.'),
  GesteReserve(
      id: gesteRhConsulterCarriere,
      libelle: 'Consulter la carrière d’un agent',
      module: 'M10',
      ecran: '',
      // L'administrateur système le reçoit aussi d'origine (demande de l'utilisateur du 11/12/2026 ; migration `RD-1112-ADMIN-CARRIERE` pour les postes installés).
      rolesDefaut: ['rh', 'da', 'direction', 'admin'],
      aide: 'Lire la frise chronologique des affectations d’un agent (postes, services, types, dates), sans aucun montant.'),
  GesteReserve(
      id: gesteRhStatistiques,
      libelle: 'Ouvrir les statistiques RH',
      module: 'PIL',
      ecran: '',
      rolesDefaut: ['direction', 'da', 'rh', 'admin'],
      aide: 'Ouvrir l’écran des statistiques RH du ruban Pilotage ; la masse salariale et le salaire moyen exigent en plus le droit de consulter la rémunération ; sous cinq agents, une cellule est masquée.'),
  GesteReserve(
      id: gesteRhReglerGrille,
      libelle: 'Régler la grille salariale',
      module: 'M10',
      ecran: '',
      // L'administrateur système le reçoit aussi d'origine (demande de l'utilisateur du 13/12/2026 ; migration `RD-1312-ADMIN-GRILLE` pour les postes installés).
      rolesDefaut: ['rh', 'da', 'direction', 'admin'],
      aide: 'Poser une nouvelle version datée de la grille salariale (catégories, échelons, coefficients, valeur de référence, règle de passage d’échelon, motif). Une version ne se réécrit jamais ; l’import par classeur relève du geste « Importer la grille salariale ».'),
  GesteReserve(
      id: gesteRhImporterGrille,
      libelle: 'Importer la grille salariale',
      module: 'M10',
      // L'écran d'import est AJOUTÉ par le poste (absent du manifeste de base) : le geste suit son module, comme les autres gestes RH.
      ecran: '',
      rolesDefaut: ['rh', 'da', 'admin'],
      aide: 'Importer le classeur de la grille salariale (écran « Importation de la grille salariale »), elle seule : ni le personnel ni les autres jeux. La validation d’une rémunération reste à la Direction.'),
  GesteReserve(
      id: gesteRhAssuranceDerogerPlafond,
      libelle: 'Déroger au plafond de l’assurance du personnel',
      module: 'M10',
      ecran: '',
      rolesDefaut: ['rh', 'da', 'direction'],
      aide: 'Émettre un bon de prise en charge du personnel au-delà du plafond annuel : la dérogation est horodatée, signée et motivée. Sans ce droit, le dépassement est refusé et l’excédent se facture en caisse normale.'),
  GesteReserve(
      id: gesteRhAssuranceVerifierBon,
      libelle: 'Vérifier un bon M10 et enregistrer son exécution',
      module: 'M10',
      ecran: '',
      rolesDefaut: ['laborantin', 'responsable_radiologie', 'echographiste', 'pharmacien', 'caissier'],
      aide: 'Lire le QR interne d’un bon de prise en charge du personnel (ou saisir son numéro) au laboratoire, à l’imagerie ou à la pharmacie : un bon valide s’exécute et l’exécution est journalisée ; un bon annulé ou expiré par le départ de l’agent est refusé.'),
  GesteReserve(
      id: gesteViserService,
      libelle: 'Viser au titre du service',
      module: '*',
      ecran: '',
      rolesDefaut: [],
      aide: 'Viser, comme chef de service, une expression de besoins, une proposition de planning, des heures supplémentaires ou un congé avant la validation finale (Direction ou RH), quand le paramètre « visa du chef de service » est activé. Refusé à qui n’est pas le chef du service de la pièce à l’organigramme.'),
  GesteReserve(
      id: gesteDotationGerer,
      libelle: 'Gérer les dotations : enregistrer un don, valider et clôturer une enveloppe',
      module: 'M8',
      ecran: 'm8-dotations-fonds',
      rolesDefaut: ['admin', 'da', 'direction', 'comptable'],
      aide: 'Écran « Fonds & donateurs » : enregistrer un donateur et un don entrant (financier, en nature, équipement), valider l’enveloppe (sans validation elle ne règle rien), la rendre disponible en caisse (versement « Dotation / Fonds social »), la clôturer. Les écritures naissent en brouillon, comptes proposés à valider par le comptable.'),
  GesteReserve(
      id: gesteDotationAccorder,
      libelle: 'Accorder une prise en charge sociale (validation de la Direction)',
      module: 'M8',
      ecran: 'm8-dons-gratuites',
      rolesDefaut: ['da', 'direction'],
      aide: 'Écran « Dons & gratuités » : approuver une prise en charge sociale dont le montant dépasse le seuil réglé (validation électronique de la Direction), clôturer une campagne gratuite. En deçà du seuil, une autre personne habilitée à l’écran approuve (jamais le demandeur lui-même).'),
  GesteReserve(
      id: gesteDotationStock,
      libelle: 'Intégrer un don en stock et remettre un médicament donné',
      module: 'M8',
      ecran: 'm8-dotations-fonds',
      rolesDefaut: ['pharmacien', 'stock', 'admin', 'da'],
      aide: 'Entrer les lots d’un don en nature au stock de la pharmacie (origine « don », coût d’achat zéro, FEFO) et remettre gratuitement un médicament donné à un bénéficiaire (prise en charge approuvée ou campagne ouverte). Un lot donné ne se vend jamais au comptoir.'),
  // Suite du lot 1 des écrans (Direction, 08/12/2026) : origines PROPOSÉES, à valider par la Direction.
  GesteReserve(
      id: gesteMdoTransmettre,
      libelle: 'Marquer « transmise » une déclaration de maladie à déclaration obligatoire',
      module: 'M2',
      ecran: 'm2-maladies-declaration',
      // K3 (Direction, 09/12/2026) : TRANCHÉ — le directeur médical ET les médecins (origine confirmée telle quelle).
      rolesDefaut: ['dm', 'medecin'],
      aide: 'La déclaration transmise aux autorités sanitaires (moyen et référence consignés) ne se modifie plus. Sans ce geste, la commande est absente.'),
  GesteReserve(
      id: gesteLaboCqDecider,
      libelle: 'Accepter ou rejeter un contrôle qualité du laboratoire',
      module: 'M5',
      ecran: 'm5-controle-qualite',
      rolesDefaut: ['laborantin'],
      aide: 'Le statut proposé par les règles de contrôle n’est qu’une proposition ; accepter un contrôle qui viole une règle de rejet exige un motif.'),
  GesteReserve(
      id: gesteLaboSousTraitanceViser,
      libelle: 'Viser le résultat d’une analyse sous-traitée',
      module: 'M5',
      ecran: 'm5-sous-traitance',
      rolesDefaut: ['laborantin'],
      aide: 'Le biologiste vise le résultat reçu du laboratoire partenaire avant sa remise.'),
  GesteReserve(
      id: gesteImagerieCrSigner,
      libelle: 'Signer un compte rendu d’imagerie (et y ajouter un addendum)',
      module: 'M2',
      ecran: 'm2-comptes-rendus-imagerie',
      rolesDefaut: ['responsable_radiologie'],
      aide: 'Un compte rendu signé ne se réécrit plus : seul un addendum daté, au nom du signataire, s’y ajoute.'),
  // Lot 2 des écrans (Direction, 08/12/2026) : origines PROPOSÉES, à valider par la Direction.
  GesteReserve(
      id: gesteComptaLettrer,
      libelle: 'Lettrer ou dé-lettrer un compte de tiers',
      module: 'M12',
      ecran: 'm12-comptes-tiers',
      rolesDefaut: ['comptable', 'admin'],
      aide: 'Le lettrage rapproche des lignes d’un même compte de tiers dont le total s’annule ; le dé-lettrage exige un motif. Sans ce geste, la commande est absente.'),
  GesteReserve(
      id: gesteComptaMoisCloturer,
      libelle: 'Clôturer un mois comptable',
      module: 'M12',
      ecran: 'm12-cloture-mensuelle',
      rolesDefaut: ['comptable', 'admin'],
      aide: 'Un mois clos ferme la saisie de ses écritures (le lettrage reste ouvert). La clôture est refusée tant qu’un contrôle est en échec.'),
  GesteReserve(
      id: gesteComptaMoisRouvrir,
      libelle: 'Rouvrir un mois comptable clos',
      module: 'M12',
      ecran: 'm12-cloture-mensuelle',
      // K6 (Direction, 09/12/2026) : Direction, administrateur ET comptable (le motif reste obligatoire).
      rolesDefaut: ['direction', 'admin', 'comptable'],
      aide: 'La réouverture porte son motif ; elle est gardée dans l’historique du mois.'),
  GesteReserve(
      id: gesteAccordPrealableDecider,
      libelle: 'Accorder ou refuser un accord préalable',
      module: 'M9',
      ecran: 'm9-accords-prealables',
      // K8 (Direction, 09/12/2026) : Responsable Assurance, administrateur, Direction ET comptable ; ni le caissier ni l'aide-comptable d'origine (la fiche de rôle peut l'accorder).
      rolesDefaut: ['responsable_assurance', 'admin', 'direction', 'comptable'],
      aide: 'Enregistre la réponse de la compagnie (accord, avec son taux ; refus, avec son motif). Une décision ne se prend qu’une fois.'),
  GesteReserve(
      id: gesteRappelLotBloquer,
      libelle: 'Bloquer et retirer du stock les lots d’un rappel',
      module: 'M6',
      ecran: 'm6-rappels-lots',
      rolesDefaut: ['pharmacien', 'stock', 'admin'],
      aide: 'Met en quarantaine les lots rappelés présents au stock (ils ne sortent plus), puis prépare leur retour au fournisseur.'),
  GesteReserve(
      id: gesteRappelLotBeneficiaires,
      libelle: 'Lire les bénéficiaires d’un lot rappelé',
      module: 'M6',
      ecran: 'm6-rappels-lots',
      rolesDefaut: ['pharmacien', 'admin'],
      aide: 'La liste des patients qui ont reçu le lot (dispensations) : accès réservé, jamais écrit dans une notification.'),
  GesteReserve(
      id: gesteEiClore,
      libelle: 'Clore un événement indésirable',
      module: 'M13',
      ecran: 'm13-evenements-indesirables',
      rolesDefaut: ['direction', 'dm', 'admin'],
      aide: 'La clôture suit l’action corrective et porte sa conclusion ; l’événement clos ne se modifie plus.'),
  GesteReserve(
      id: gesteBdViserDaf,
      libelle: 'Viser un bon de décaissement (DAF)',
      module: 'M8',
      ecran: 'm8-bons-decaissement',
      rolesDefaut: ['da', 'admin'],
      aide: 'Premier visa : la DAF contrôle le motif, le bénéficiaire et l’imputation. Rôles par défaut : proposition à valider.'),
  GesteReserve(
      id: gesteBdApprouverDg,
      libelle: 'Approuver un bon de décaissement (DG)',
      module: 'M8',
      ecran: 'm8-bons-decaissement',
      rolesDefaut: ['direction'],
      aide: 'Second visa : la Direction générale autorise la sortie de fonds. Rôles par défaut : proposition à valider.'),
  GesteReserve(
      id: gesteBdDecaisser,
      libelle: 'Décaisser un bon approuvé',
      module: 'M8',
      ecran: 'm8-bons-decaissement',
      rolesDefaut: ['caissier'],
      aide: 'La sortie de trésorerie : écrit le mouvement et l’écriture en brouillon. Rôles par défaut : proposition à valider.'),
  GesteReserve(
      id: gesteDasriTraiter,
      libelle: 'Traiter un bordereau de déchets biomédicaux',
      module: 'M10',
      ecran: 'm10-dechets-biomedicaux',
      rolesDefaut: ['surveillant', 'da', 'admin'],
      aide: 'Constate l’incinération ou l’enlèvement par le prestataire ; le bordereau traité ne se modifie plus. Rôles par défaut : proposition à valider.'),
];

GesteReserve? gesteReserve(String id) {
  for (final g in gestesReserves) {
    if (g.id == id) return g;
  }
  return null;
}

/// La clé du droit dans une décision (`geste.<id>`) ; dans la fiche : `droitsGestes.<id>`.
String drCleGeste(String id) => 'geste.$id';

/// Les droits sur les gestes réservés, évalués À CHAQUE appel depuis les fiches `rbac` et la matrice EN FORCE.
class DroitsGestes {
  /// [fiches] : la collection `rbac`. [estArchive] : le rôle est-il archivé (matrice en force) ? [ecranActif] : `(écran, module) → bool`, l'activité est-elle
  /// ouverte ? `null` = non branché (réputé ouvert : un test nu).
  DroitsGestes({required Iterable<Map<String, Object?>> fiches, bool Function(String role)? estArchive, bool Function(String ecran, String module)? ecranActif})
      : _sur = surchargesParRole(fiches),
        _archive = estArchive,
        _actif = ecranActif;

  final Map<String, Map<String, Object?>> _sur;
  final bool Function(String role)? _archive;
  final bool Function(String ecran, String module)? _actif;

  /// La décision EXPLICITE de la clinique pour ce rôle et ce geste (`null` : aucune, l'origine s'applique).
  bool? decision(String role, String geste) {
    final m = _sur[role]?['droitsGestes'];
    if (m is! Map) return null;
    final v = m[geste];
    return v is bool ? v : null;
  }

  /// L'origine : le rôle est-il dans la liste d'origine du geste ? Geste inconnu : refusé.
  bool defaut(String role, String geste) => gesteReserve(geste)?.rolesDefaut.contains(role) ?? false;

  /// Le rôle détient-il ce geste ? Rôle vide, geste inconnu, rôle archivé, écran ou module fermé : non.
  bool peut(String role, String geste) {
    final g = gesteReserve(geste);
    if (g == null || role.isEmpty) return false;
    if (_archive?.call(role) ?? false) return false;
    // Un geste porté par PLUSIEURS écrans d'un module (`ecran` vide, module nommé : valider les achats) tombe avec son MODULE fermé.
    if ((g.ecran.isNotEmpty || g.module != '*') && !(_actif?.call(g.ecran, g.module) ?? true)) return false;
    // Un geste transverse sans décision ne se juge pas sans écran : voir [peutSurEcran].
    if (g.suitEcran) return decision(role, geste) ?? false;
    return decision(role, geste) ?? defaut(role, geste);
  }

  /// Le rôle détient-il le geste TRANSVERSE [geste] sur l'écran [ecran] ? La décision de la clinique l'emporte dans les deux sens ; sans décision, le rôle doit LIRE
  /// l'écran ([peutVoirEcran], la matrice en force ; `null` = matrice non branchée, un test nu : écran réputé ouvert). Rôle vide, geste inconnu ou non transverse,
  /// rôle archivé : non.
  bool peutSurEcran(String role, String geste, String ecran, {bool Function(String role, String ecran)? peutVoirEcran}) {
    final g = gesteReserve(geste);
    if (g == null || !g.suitEcran || role.isEmpty) return false;
    if (_archive?.call(role) ?? false) return false;
    return decision(role, geste) ?? (peutVoirEcran?.call(role, ecran) ?? true);
  }

  /// `origine` ou `decide` : d'où vient le droit (écran d'administration).
  String origine(String role, String geste) => decision(role, geste) == null ? 'origine' : 'decide';

  /// Les rôles de [roles] qui détiennent le geste (liste DÉRIVÉE du droit, jamais recopiée).
  List<String> rolesAvec(String geste, Iterable<String> roles) => [
        for (final r in roles)
          if (peut(r, geste)) r
      ];
}

/// Les droits d'ORIGINE, sans aucune fiche : ce que valaient les listes de rôles écrites en dur avant leur conversion en gestes. Le repli des moteurs quand l'appelant ne
/// passe pas la matrice en force (un test nu, un vecteur) — jamais une décision de la clinique.
DroitsGestes gestesOrigine() => DroitsGestes(fiches: const []);
