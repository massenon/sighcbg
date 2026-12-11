import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:sigh_domaine/sigh_domaine.dart' show cfbActiviteSynchroniseeVague2, cfbActiviteSynchroniseeAjoutSeul, rhCollectionsActivite, hosCollectionsFusion, hosFicheSynchronisable, hosCollectionsIdentiteContenu, hosIdentiteContenu, hosReferencesChamps, hosFusionnerRecu, hosAdministrationsEnDoublon, champRoleAuteur, blocCollectionsAPrefixe, colFichesAide, colVersements, champCauseCompteur, champDepartCompteurs, champEnAttenteMere, assCouverturesEnConflit, champSerieDemande, ficheLocaleAuPoste, collectionsCircuitAchat, fusionnerCircuitAchat, fusionnerPlanTravail, ptaCollectionPlans, planningCollectionsSync, fusionnerPlanningRh, planningAffectationsEnDoublon, facturesTiersCollectionsSync, colAvoirsTiersAncienne, tiersCollectionsAPrefixe, colFacturesTiers, origineFactureTiersLignes, collectionsIdentiteContenu, identiteSyncGestion, commandeIdEstContenu, gestionTraductionsBudget, ptaCollectionActions, syncV3Fiches, syncV3AjoutSeul;
import '../donnees/magasin.dart';
import 'fusion_activite.dart';
import 'reservation_stock.dart';
import 'transcription_mobile.dart' show PieceSync;

/// LE PONT ENTRE LE MAGASIN DU POSTE ET LE JOURNAL D'OPÉRATIONS (PLAN de synchronisation S2 à S4 ; E2130 à E2134).
///
/// Jusqu'ici seule la CONFIGURATION voyageait (mère vers fileuls). Le pont fait voyager, dans les DEUX sens et sans geste de l'agent, l'activité qui peut le faire
/// sans danger, et les mots de passe hachés (un mot de passe changé sur un fileul remonte à la mère, qui le rediffuse). Un geste local arme une minuterie ; une
/// interrogation périodique relit le journal. Rien n'est supprimé en route (RG-14) : un archivage est un champ `statut` qui voyage comme les autres.
///
/// CE QUE LE PONT PORTE AVEC DES RÈGLES PROPRES (commentaire corrigé le 10/12/2026 : il disait encore que factures, stock et admissions ne voyageaient pas) : factures, avoirs et
/// écritures (numéros en doublon MARQUÉS, règlements additionnés : `fusion_activite.dart`), stock des produits et des lots (jamais comme un champ : par ses VARIATIONS,
/// `deltasCompteurs`, et la RÉSERVE de chaque poste, RG-03), admissions (un lit pris deux fois est MARQUÉ `litEnConflit`). Les registres numérotés reçoivent leur rang définitif de la
/// mère (`tout_synchroniser.dart` du domaine). Ce qui reste propre au poste est nommé, avec son motif, dans `syncV3LocalesAuPoste`.
const Set<String> collectionsActivite = {
  'patients',
  'rendezvous',
  'constantes',
  'releves',
  'observations',
  'visites',
  'appels',
  'consultations',
  'dossiersConsultation',
  'antecedents',
  // T13 : la couverture d'assurance datée de l'assuré suit les fiches patient (famille A de la mère), jamais vers un téléphone. La GARANTIE n'est pas ici : c'est de la configuration, la mère seule l'écrit.
  'couverturesAssurance',
  // LA GRILLE PROPRE D'UN ASSURÉ (11/12/2026) : une ligne par version, rattachée à la couverture, jamais réécrite (une correction AJOUTE une version) : journal en ajout seul (famille B de la
  // mère), identité préfixée par le poste. Jamais vers un téléphone. La marque « grille à vérifier » voyage avec la couverture.
  'garantiesAssure',
  // Les fiches des SCANS (métadonnées : empreinte, nom normalisé, version) et leur registre par empreinte : un fileul voit le courrier ou le document déposé sur un autre
  // poste. Le fichier lui-même reste chez la mère (`/sync/fichier/*`).
  'courriers',
  'documentsPatient',
  // Les DOCUMENTS COMPTABLES NUMÉRISÉS (Direction, 01/12/2026) : mêmes fiches de scan (métadonnées), le fichier chez la mère. Jamais vers un téléphone (donnée financière).
  'documentsComptables',
  'fichiers',
  // Lot OCR-C : les LECTURES du texte des scans (versions lues par machine, corrections signées d'une personne) : une fiche par version, identité commune (`OCR-…` / `COR-…`, déterministe),
  // AJOUT SEUL, jamais vers un téléphone (RG-13). La FILE de lecture (`fileOcr`) reste locale au poste ; le RÉGLAGE descend de la mère avec la configuration.
  'lecturesOcr',
  // Les DÉCISIONS DE DROITS (10/11/2026) : un fileul habilité y dépose sa demande à la mère, qui la juge, l'applique à `rbac` et marque l'issue sur la même fiche.
  'decisionsDroits',
  // CONTINUITÉ DES VALIDATIONS (Direction, 15/11/2026) : la validation d'un référentiel déposée par un fileul (le validateur valide depuis N'IMPORTE QUEL poste). La MÈRE l'applique sous le rôle de
  // l'auteur, tous les contrôles refaits, et écrit le verdict sur la même fiche, qui revient au fileul par ce chemin. Jamais vers un téléphone.
  'validationsDeposees',
  // Lot IMP-C : les DEMANDES D'IMPORT d'un fileul (décision de la Direction du 12/11/2026, « option c »). Le fileul écrit chez lui ET dépose une demande vérifiée ; la MÈRE rejoue l'analyse
  // sous le rôle de l'auteur, applique ou refuse en nommant, et écrit le verdict sur la même fiche, qui revient au fileul par ce chemin. Les lignes du fichier sont effacées dès le verdict.
  // Jamais vers un téléphone (RG-13) : le protocole de la mère l'exclut de sa lecture.
  'demandesImport',
  // Lot L8 : les présences. Un pointage par badge s'écrit au poste (hors ligne comprise) et voyage comme les autres : une fiche par pointage, le départ et la validation
  // sont des correctifs de champs, que la fusion champ à champ garde tous. Deux postes hors ligne peuvent chacun enregistrer une arrivée : les deux lignes restent
  // visibles au registre, le surveillant régularise ou archive (RG-14), rien n'est corrigé en silence.
  'presences',
  // Lot L0 : les USAGES des paramètres par les pièces (une ligne par pièce et par clé, ajout seul). Un fileul note ici qu'une pièce a utilisé une valeur ; la mère,
  // qui seule écrit les versions, refuse ensuite de réécrire ce que cette pièce a utilisé.
  'usagesParametres',
  // Lot T6 : les DEMANDES de prix d'un fileul (proposition, décision, retrait), une fiche par demande. Le fileul la dépose ; la MÈRE l'applique après avoir refait les mêmes
  // contrôles sous le rôle de son auteur, puis écrit le verdict (`etat`, `resultatCode`, `resultatMotif`) sur la même fiche, qui revient au fileul par le même chemin.
  'propositionsTarif',
  // Les pièces et les compteurs, avec leurs règles de fusion propres (`fusion_activite.dart`).
  'factures',
  'avoirs',
  'ecritures',
  // LES VERSEMENTS (20/11/2026) : lignes de journal (famille B de la mère, ajout seul), jamais vers un téléphone.
  'versements',
  // LE RAPPROCHEMENT MOBILE MONEY (23/11/2026) : une ligne de journal par versement rapproché (famille B, ajout seul), avec les versements ; jamais vers un téléphone.
  'rapprochementsVersement',
  // L'INSTANTANÉ DATÉ DU STOCK (23/11/2026) : une fiche par jour figée par la MÈRE (famille B, ajout seul), reçue par les fileuls ; jamais vers un téléphone.
  'instantanesStock',
  // LA CAISSE PAR SESSIONS (23/11/2026) : sessions et bons de retour (famille A), mouvements de caisse (famille B, ajout seul) ; jamais vers un téléphone.
  'sessionsCaisse',
  'bonsRetour',
  'mouvementsCaisse',
  // LA PROGRAMMATION DU BLOC (23/11/2026) : salles, textes de consentement, interventions et consentements signés (famille A de la mère) ; jamais vers un téléphone.
  'sallesBloc',
  'interventionsBloc',
  'consentementsBloc',
  'textesConsentementBloc',
  // LES MODÈLES DE RAPPORTS (23/11/2026) : versions immuables et datées (famille B de la mère) ; jamais vers un téléphone.
  'modelesRapports',
  // LES ÉLÉMENTS DE RÉFÉRENCE (23/11/2026) : allergies, antécédents, natures de visite ajoutés par saisie libre ou par l'écran « Éléments médicaux » (famille A, fiches descriptives).
  'elementsReference',
  // L'HOSPITALISATION QUI VOYAGE DES FILEULS (Direction, 23/11/2026) : la feuille de soins, les ordres médicaux (`taches` de type `acte` seulement), les prescriptions des postes et les administrations de
  // traitements. Identité par le contenu pour un même soin, ordre ou prescription saisi sur deux postes ; une administration garde l'identité de son poste (deux passages = deux fiches, aucune perdue).
  // La MÈRE applique les règles du domaine (`hosDecider`) ; ici le pont fusionne ce qu'il reçoit (`hosFusionnerRecu`) et traduit les références (patient, prescription, admission, facture) en identités de
  // synchronisation. Jamais vers un téléphone brut : la vue « Mon service » est établie par la mère.
  'soins',
  'taches',
  'prescriptions',
  'administrations',
  'mouvements',
  'lots',
  'produits',
  'admissions',
  // CIRCUITS D'ACHAT (Direction, 16/11/2026) : le bon d'expression de besoins et la commande traversent les postes (fusion champ à champ ; l'ÉTAT ne régresse jamais, l'arbitrage et la
  // validation DA se DÉPOSENT et la mère les applique : `refusCircuitAchat`, `fusionnerCircuitAchat` du domaine). Jamais vers un téléphone (prix d'achat des lignes).
  'besoins',
  'commandes',
  // Q26 (Direction, 16/11/2026) : le prévisionnel (budgets) et le patrimoine (immobilisations) voyagent comme les fiches descriptives (famille A), jamais vers un téléphone : un import fait chez un
  // fileul ne reste plus local au poste.
  'budgets',
  'immobilisations',
  // SATISFACTION EN LIGNE (Direction, 16/11/2026) : les LIENS de partage d'une enquête (un poste ouvre un lien « en ligne », la mère le publie au relais et écrit l'issue sur la même
  // fiche) et les RÉPONSES (recueillies au guichet d'un poste, ou relevées du relais et déchiffrées par la mère) : les statistiques de satisfaction comptent partout les mêmes réponses.
  // Jamais vers un téléphone (exclusion posée par la mère, `collectionsPosteSeulement`).
  'jetonsEnquete',
  'reponsesEnquetes',
  // PLANNING INDIVIDUEL (Direction, 16/11/2026, §8) : la version de régime individuel posée sur un poste (immuable, datée : famille B de la mère) rejoint la mère et les autres postes,
  // qui calculent primes et paie sur le régime EFFECTIF de l'agent. Jamais vers un téléphone (elle porte l'honoraire de l'agent).
  'regimesIndividuels',
  // PLANNING PERSONNALISÉ (AW, Direction, 23/11/2026) : la version du modèle posée sur un poste (immuable, datée : famille B de la mère) rejoint la mère et les autres postes. Jamais vers un
  // téléphone.
  'planningsPersonnalises',
  // LE PLAN DE TRAVAIL ANNUEL (lot PTA, Direction de Baguidi, 17/11/2026) : les actions, les en-têtes de plan (par exercice et version) et les trois référentiels administrables (axes, états,
  // sources de financement) voyagent comme des fiches descriptives (famille A de la mère). L'ADOPTION et la CLÔTURE se DÉPOSENT et la mère les applique ; l'état d'un plan ne régresse pas par une
  // fusion tardive (`fusionnerPlanTravail` du domaine). Jamais vers un téléphone (une action porte un budget).
  'planAnnuel',
  'plansTravail',
  'ptaAxes',
  'ptaEtats',
  'ptaFinancements',
  // LE PLANNING À TRAVERS LES POSTES (Direction de Baguidi, 17/11/2026, décision 12) : les vacations, leurs propositions, les congés, les ordres de mission et les présences (une fiche par pointage)
  // voyagent comme des fiches descriptives (famille A de la mère). `presences` partait déjà mais la mère la refusait (`collection_inconnue`). La VALIDATION ne s'écrit pas par un poste : elle se DÉPOSE
  // (`validationsDeposees`, genre `planning_rh`) et la mère l'applique sous le rôle de l'auteur ; une validation que le journal porte n'est jamais défaite par une fusion (`fusionnerPlanningRh`). Les
  // identifiants sont préfixés par poste dès la création (`<étiquette>-PLN00005`) : deux postes hors ligne ne forment jamais deux fiches du même identifiant, et une proposition qui désigne une vacation la
  // désigne de la même façon partout. Jamais vers un téléphone (honoraires, motifs d'absence : exclusion posée par la mère).
  'planning',
  'propositionsPlanning',
  'conges',
  'missions',
  // `presences` est déjà plus haut (lot L8).
  // LA FACTURE À UNE ENTREPRISE (Direction de Baguidi, 17/11/2026, point 2) : la pièce émise par la mère et son avoir sont LUS partout (famille A de la mère) ; seule la MÈRE les écrit : un fileul n'en
  // envoie rien (`collectionsDeLaMereSeule`) et dépose une demande (`validationsDeposees`, genre `facture_tiers`). Jamais vers un téléphone (IFU et nom d'entreprise, souscripteur : RG-13).
  ...facturesTiersCollectionsSync,
  // LES FICHES D'AIDE DE L'ASSISTANT (Direction de Baguidi, 17/11/2026) : une fiche écrite sur un poste (proposée) rejoint la mère et les autres postes (famille A de la mère, champ à champ).
  // La VALIDATION ne s'écrit que par la mère : le poste rattaché DÉPOSE la demande (`validationsDeposees`, genre `fiche_aide_valider`, 18/11/2026) et la mère l'applique (`refusEcritureFicheAide` refuse sinon) ; une fiche validée ne se réécrit pas. Jamais vers un
  // téléphone (`collectionsDocumentsJamaisMobile`).
  colFichesAide,
  // LE MODULE RH À TRAVERS LES POSTES (lot 6, Direction, 24/11/2026) : les AFFECTATIONS (une fiche par version de lignée, jamais réécrite) suivent le dossier du personnel vers la mère. Identité
  // COMMUNE : la première version porte l'identité de son contenu (agent + poste + début + type), les suivantes `<lignée>#v<n>` ; la même affectation saisie sur deux postes est UNE fiche. Le rôle de
  // l'auteur est DÉCLARÉ : la mère relit le geste dans sa matrice, puis applique `rhAffectationDecider` (clôture jamais défaite, version la plus récente, chevauchement nommé). Jamais vers un téléphone.
  ...rhCollectionsActivite,
  // LA PASSE D'INTÉGRATION DE LA VAGUE 2 (07/12/2026) : les collections d'activité des chantiers du 06/12 et du 07/12 (créneaux bloqués de l'agenda, notes de service, réclamations, réglages
  // des états et requêtes sauvegardées, bons de prise en charge, dotations et ventes au comptoir, assurance du personnel, demandes de remboursement, compléments RH). Une seule liste, au
  // domaine : la mère les connaît (famille A) et ne les envoie jamais vers un téléphone.
  ...cfbActiviteSynchroniseeVague2,
  ...cfbActiviteSynchroniseeAjoutSeul,
  // TOUT SYNCHRONISER (décision de l'utilisateur du 10/12/2026) : les collections que le poste écrivait sans qu'aucune table les déclare (maternité, soins et urgences, laboratoire, banque de
  // sang, bloc, pharmacie et achats, comptabilité, paie…) : fiches descriptives (famille A de la mère, fusion champ à champ, conflit consigné), et le journal fiscal en ajout seul. Les
  // référentiels de configuration de la même passe (spécialités, fonctions, rappels, chambres) descendent de la mère avec la configuration (`collectionsConfiguration`). Jamais vers
  // un téléphone. Une seule liste, au domaine (`tout_synchroniser.dart`).
  ...syncV3Fiches,
  ...syncV3AjoutSeul,
};

/// Les collections en AJOUT SEUL (famille B de la mère) : une fiche écrite ne se modifie jamais, ni ici ni là-bas. Quand le journal porte déjà la fiche, le pont n'y renvoie RIEN : la copie
/// de ce poste, de contenu différent (même version lue à une autre seconde), ne devient pas une « modification » que la mère refuserait.
const Set<String> collectionsAjoutSeul = {'lecturesOcr', 'garantiesAssure', ...cfbActiviteSynchroniseeAjoutSeul, ...syncV3AjoutSeul};

/// Les référentiels d'ACTIVITÉ que la mère seule écrit (famille R de la mère) : un fileul les reçoit, il ne les envoie pas.
const Set<String> collectionsDeLaMereSeule = {'produits', 'instantanesStock', colAvoirsTiersAncienne};
/// Le registre des VARIATIONS de compteur dans le journal (stock des produits, quantité restante des lots).
const String collectionDeltas = 'deltasCompteurs';

/// Les marqueurs que chaque poste DÉDUIT lui-même des mêmes données : ils ne voyagent pas (un marqueur synchronisé ferait des allers-retours sans fin).
const Set<String> marqueursLocaux = {'codeEnDoublon', 'numeroEnDoublon', 'litEnConflit', 'stockNegatifDetecte', 'encaissementEnDoublon', 'couvertureEnConflit', 'delivranceEnDoublon', 'affectationEnDoublon', champCauseCompteur};

/// Les fiches qui voyagent EN UN BLOC : un haché et son sel ne se mélangent jamais champ à champ entre deux postes.
const Set<String> collectionsAtomiques = {'identifiants'};

/// Les champs d'un haché qui restent PROPRES au poste : le compteur d'échecs et le verrou changent à chaque tentative ratée, ils ne voyagent pas (sinon chaque
/// mauvaise frappe réécrirait le haché partout et le ferait entrer en conflit avec un vrai changement de mot de passe).
const Set<String> champsLocauxDuHache = {'echecs', 'verrouJusqua', 'dernierEchecLe', 'dernierSuccesLe'};

/// Ce que le pont lit et écrit du côté du journal : le moteur du fileul, ou le service de la mère.
abstract class TransportPont {
  Future<List<PieceSync>> liste(String collection);
  Future<void> ecrire(String collection, String fiche, {required bool existe, required Map<String, Object?> champs});

  /// RESTAURE une fiche que la MÈRE a archivée (opération `restaurer` du journal, RG-14). Un archivage par la mère est un drapeau du journal, non un champ : le
  /// remettre en activité n'est donc pas une modification de champ. Un transport qui ne sait pas le faire le dit (refus nommé, `StateError`).
  Future<void> restaurer(String collection, String fiche);
}

/// Le transport du FILEUL : sa base de synchronisation locale.
class TransportFileul implements TransportPont {
  TransportFileul({required this.lire, required this.ecrireFiche, this.restaurerFiche});
  final Future<List<PieceSync>> Function(String) lire;
  final void Function(String collection, String fiche)? restaurerFiche;
  final void Function(String collection, String fiche, {required bool existe, required Map<String, Object?> champs}) ecrireFiche;
  @override
  Future<List<PieceSync>> liste(String collection) => lire(collection);
  @override
  Future<void> ecrire(String collection, String fiche, {required bool existe, required Map<String, Object?> champs}) async =>
      ecrireFiche(collection, fiche, existe: existe, champs: champs);
  @override
  Future<void> restaurer(String collection, String fiche) async {
    final f = restaurerFiche;
    if (f == null) throw StateError('ce transport ne porte pas la restauration d’une fiche archivée par la mère');
    f(collection, fiche);
  }
}

/// Le transport de la MÈRE : le service de son propre processus (`GET /admin/liste`, `POST /admin/referentiel`).
class TransportMereLocale implements TransportPont {
  TransportMereLocale({required this.port, required this.admin, http.Client? client}) : _c = client ?? http.Client();
  final int port;
  final String admin;
  final http.Client _c;

  @override
  Future<List<PieceSync>> liste(String collection) async {
    final r = await _c
        .get(Uri.parse('http://127.0.0.1:$port/admin/liste?collection=${Uri.encodeQueryComponent(collection)}'), headers: {'x-admin': admin})
        .timeout(const Duration(seconds: 8));
    if (r.statusCode != 200) throw StateError('la mère a répondu ${r.statusCode}');
    return [
      for (final x in (jsonDecode(r.body) as List))
        PieceSync('${(x as Map)['id']}', (x['data'] as Map).cast<String, Object?>(), archive: x['archive'] == true)
    ];
  }

  /// Une plage de numéros de dossier pour la mère elle-même (`POST /admin/plage`) : le même carnet que celui des fileuls. Une plage de DOSSIERS est demandée
  /// pour une année ([annee], celle des dossiers à coder : séries annuelles, E3830).
  Future<(int, int)> plage(int taille, int minimum, {String nom = 'patients', int? annee}) async {
    final r = await _c
        .post(Uri.parse('http://127.0.0.1:$port/admin/plage'),
            headers: {'content-type': 'application/json', 'x-admin': admin},
            body: jsonEncode({'nom': nom, 'taille': taille, 'minimum': minimum, if (annee != null) 'annee': annee}))
        .timeout(const Duration(seconds: 8));
    if (r.statusCode != 200) throw StateError('la mère a répondu ${r.statusCode}');
    final c = jsonDecode(r.body) as Map;
    return ((c['debut'] as num).toInt(), (c['fin'] as num).toInt());
  }

  @override
  Future<void> ecrire(String collection, String fiche, {required bool existe, required Map<String, Object?> champs}) async {
    final r = await _c
        .post(Uri.parse('http://127.0.0.1:$port/admin/referentiel'),
            headers: {'content-type': 'application/json', 'x-admin': admin}, body: jsonEncode({'collection': collection, 'fiche': fiche, 'champs': champs}))
        .timeout(const Duration(seconds: 8));
    if (r.statusCode != 200) throw StateError('la mère a répondu ${r.statusCode} : ${r.body}');
    final corps = jsonDecode(r.body);
    if (corps is Map && corps['statut'] == 'refusee') throw StateError('${corps['motif'] ?? corps['code']}');
  }

  @override
  Future<void> restaurer(String collection, String fiche) async {
    final r = await _c
        .post(Uri.parse('http://127.0.0.1:$port/admin/referentiel'),
            headers: {'content-type': 'application/json', 'x-admin': admin}, body: jsonEncode({'collection': collection, 'fiche': fiche, 'type': 'restaurer', 'champs': <String, Object?>{}}))
        .timeout(const Duration(seconds: 8));
    if (r.statusCode != 200) throw StateError('la mère a répondu ${r.statusCode} : ${r.body}');
    final corps = jsonDecode(r.body);
    if (corps is Map && corps['statut'] == 'refusee') throw StateError('${corps['motif'] ?? corps['code']}');
  }
}

String _j(Object? o) => jsonEncode(o);

class PontActivite {
  PontActivite(this.magasin, this.transport,
      {required this.etiquette,
      this.roleAuteur,
      Set<String>? collections,
      this.enLectureSeule = const {},
      this.liaison,
      this.surveillerLesAutres = false,
      this.reservesAuMere = false,
      this.gardeEntrante,
      this.delai = const Duration(seconds: 1)})
      : collections = collections ?? {...collectionsActivite, ...collectionsAtomiques} {
    // L'étiquette de ce poste préfixe les identifiants des fiches du planning dès leur création (voir `CollectionMagasin.prefixePoste`).
    magasin.etiquettePoste = etiquette;
  }
  final Magasin magasin;
  final TransportPont transport;

  /// Le préfixe propre à ce poste : un identifiant local `ID00042` qui existe sur deux postes à la fois devient `<étiquette>-ID00042`, unique dans la clinique.
  final String etiquette;
  final Set<String> collections;

  /// Les collections que ce poste REÇOIT sans jamais les envoyer : les référentiels que la mère seule écrit (le catalogue des produits, famille R). Un fileul
  /// qui en enverrait une fiche s'attirerait un refus sans objet à chaque tour.
  final Set<String> enLectureSeule;

  /// Ce poste atteint-il VRAIMENT sa mère ? Le transport d'un fileul est sa base locale : il répond toujours, même mère injoignable. Cette fonction dit la
  /// vérité (`MoteurFileul.instantane`). Absente : le tour réussi suffit (la mère, qui parle à son propre service).
  final Future<bool> Function()? liaison;

  /// La MÈRE ne se sait pas coupée d'un fileul : elle le déduit de son battement. Vrai : elle n'est « en liaison » que si TOUS les postes connus ont battu récemment.
  final bool surveillerLesAutres;

  /// Ce poste est un FILEUL : il ne pose jamais lui-même un arbitrage (circuits d'achat) ; ce qu'il en lit vient du journal de la mère (voir `fusionnerCircuitAchat`).
  final bool reservesAuMere;

  /// Q1 (17/11/2026) : une garde posée à la RÉCEPTION d'une fiche nouvelle venue d'un autre poste. Rend `true` quand la fiche est écartée (mise de côté par l'appelant, qui le dit) : elle n'est pas
  /// écrite ici, le poste émetteur n'est jamais bloqué. Utilisée par la mère pour les pièces d'un exercice clos ou en clôture.
  final bool Function(String collection, Map<String, Object?> fiche)? gardeEntrante;
  final Duration delai;

  /// Le RÔLE de l'agent connecté, déclaré sur chaque écriture d'hospitalisation (la mère le relit dans SA matrice : `DROIT_HOSPITALISATION_REQUIS`). Par défaut : le rôle de l'acteur de la session du magasin.
  final String Function()? roleAuteur;

  /// La dernière version SYNCHRONISÉE de chaque fiche (clé `collection/idSync`) : sert de base à la fusion champ à champ.
  final Map<String, Map<String, Object?>> _base = {};
  final Map<String, VoidCallback> _ecouteurs = {};
  Timer? _minuterie, _periode;
  bool _enCours = false;

  final ValueNotifier<String?> erreur = ValueNotifier<String?>(null);
  /// Les fiches que la mère a REFUSÉES (clé `collection/identifiant` → motif) : jamais perdues en silence, comptées ici et lisibles.
  final Map<String, String> motifsRefus = {};
  final Map<String, String> _refusees = {};
  final ValueNotifier<int> refus = ValueNotifier<int>(0);
  final ValueNotifier<int> envoyees = ValueNotifier<int>(0);
  final ValueNotifier<int> recues = ValueNotifier<int>(0);

  /// Les patients dont le code CBG existe en double (RG-01) : jamais corrigés en silence, comptés et marqués `codeEnDoublon`.
  final ValueNotifier<int> doublonsDeCode = ValueNotifier<int>(0);

  void demarrer({Duration intervalle = const Duration(seconds: 3)}) {
    for (final n in collections) {
      if (_ecouteurs.containsKey(n)) continue;
      void ecoute() => _armer();
      _ecouteurs[n] = ecoute;
      magasin.collection(n).addListener(ecoute);
    }
    _periode?.cancel();
    _periode = Timer.periodic(intervalle, (_) => unawaited(cycle()));
    unawaited(cycle());
  }

  void arreter() {
    _minuterie?.cancel();
    _periode?.cancel();
    _minuterie = _periode = null;
    _ecouteurs.forEach((n, e) => magasin.collection(n).removeListener(e));
    _ecouteurs.clear();
  }

  void _armer() => _minuterie ??= Timer(delai, () {
        _minuterie = null;
        unawaited(cycle());
      });

  /// Un tour complet : d'abord ce que l'agent a fait (envoi), puis ce que les autres postes ont fait (réception).
  Future<void> cycle() async {
    if (_enCours) return;
    _enCours = true;
    try {
      await pousser();
      await _pousserCompteurs();
      await tirer();
      await _tirerCompteurs();
      _deduireMarqueurs();
      await _battement();
      var joint = liaison == null ? true : await liaison!();
      if (joint && surveillerLesAutres) joint = _tousFrais;
      if (joint) ReservationStock.de(magasin).synchronise(magasin, collections, postes: _nbPostes);
      erreur.value = null;
    } catch (e) {
      erreur.value = 'Synchronisation de l’activité impossible : $e';
    } finally {
      _enCours = false;
    }
  }

  static bool _atomique(String c) => collectionsAtomiques.contains(c);

  /// La forme d'une fiche dans le journal. Une fiche atomique devient un champ unique.
  Map<String, Object?> _versJournal(String c, Fiche f) {
    if (_atomique(c)) return {'atome': _j({...f}..removeWhere((k, _) => champsLocauxDuHache.contains(k)))};
    final champs = {...f}..remove('id');
    for (final k in marqueursLocaux) {
      champs.remove(k);
    }
    // Un compteur ne voyage JAMAIS comme un champ : il voyage par ses variations (une sortie de stock d'un poste ne remplace pas celle d'un autre).
    for (final k in champsCompteurs[c] ?? const <String>{}) {
      champs.remove(k);
    }
    return hosCollectionsFusion.contains(c) ? _referencesVersJournal(c, champs) : champs;
  }

  /// Un identifiant LOCAL (patient, prescription, admission, facture) ne dit rien sur un autre poste : la fiche d'hospitalisation voyage avec l'IDENTITÉ DE SYNCHRONISATION de la fiche désignée.
  Map<String, Object?> _referencesVersJournal(String c, Map<String, Object?> champs) {
    final refs = hosReferencesChamps[c];
    if (refs == null) return champs;
    for (final e in refs.entries) {
      final v = champs[e.key];
      if (v is! String || v.isEmpty) continue;
      final sync = magasin.collection(e.value).parId(v)?['idSync'];
      if (sync is String && sync.isNotEmpty) champs[e.key] = sync;
    }
    return champs;
  }

  /// À la réception (et à chaque tour, car la fiche désignée peut arriver après) : l'identité de synchronisation d'une référence redevient l'identifiant LOCAL de la fiche désignée. Idempotent.
  int _referencesVersLocal() {
    var n = 0;
    for (final c in hosCollectionsFusion) {
      if (!collections.contains(c)) continue;
      final refs = hosReferencesChamps[c];
      if (refs == null) continue;
      final col = magasin.collection(c);
      for (final f in List<Fiche>.of(col.toutes)) {
        var change = false;
        final nouvelle = <String, Object?>{...f};
        for (final e in refs.entries) {
          final v = f[e.key];
          if (v is! String || v.isEmpty) continue;
          final cible = magasin.collection(e.value);
          if (cible.parId(v) != null) continue;
          final local = _parSync(cible, v);
          if (local != null && '${local['id']}' != v) {
            nouvelle[e.key] = local['id'];
            change = true;
          }
        }
        if (change) {
          col.appliquerDistante(nouvelle);
          n++;
        }
      }
    }
    return n;
  }

  Map<String, Object?> _sansLocaux(String c, Map<String, Object?> d) => d;

  String _cleSync(String c, Fiche f) => _atomique(c) ? '${f['id']}' : '${f['idSync']}';

  /// Donne à chaque fiche son identité de synchronisation (y compris dans les collections que ce poste ne fait que recevoir : sans elle, la fiche reçue
  /// remplacerait la fiche locale au lieu de la rejoindre). Une fiche du jeu d'ORIGINE existe à l'identique sur tous les postes : son identité est son
  /// identifiant ; toute autre fiche porte l'étiquette de son poste.
  void _identifier() {
    for (final c in collections) {
      if (_atomique(c)) continue;
      for (final f in magasin.collection(c).toutes) {
        if ('${f['id'] ?? ''}'.isEmpty || '${f['idSync'] ?? ''}'.isNotEmpty) continue;
        // LOT IMP-E : une fiche née d'une DEMANDE D'IMPORT porte la même identité sur tous les postes (son identifiant, déterministe : `<COL>-<demande>-<rang>`), comme une fiche du jeu
        // d'origine. Préfixée de l'étiquette du poste, la fiche du fileul et celle que la mère réécrit seraient DEUX fiches (mesuré : lots, mouvements et articles comptés deux fois).
        // Même règle pour un référentiel d'activité que la mère seule écrit (le catalogue des produits) : la configuration le publie sous son identifiant, le pont sous son identité de synchronisation ;
        // préfixée, elle faisait de chaque article créé après le jeu d'origine DEUX fiches chez un fileul (mesuré avec un import de la mère).
        final identiteCommune = ((planningCollectionsSync.contains(c) || c == colFichesAide || c == colVersements || tiersCollectionsAPrefixe.contains(c) || blocCollectionsAPrefixe.contains(c) || c == 'sessionsCaisse' || c == 'mouvementsCaisse' || c == 'bonsRetour') && '${f['id']}'.startsWith('$etiquette-')) || magasin.idsOrigine(c).contains('${f['id']}') || '${f[champSerieDemande] ?? ''}'.isNotEmpty || collectionsDeLaMereSeule.contains(c) || collectionsAjoutSeul.contains(c)
            // BB 1-2 : l'identifiant d'une commande est déduit de son contenu (fournisseur, jour, lignes) : le même sur tous les postes, jamais préfixé.
            || (c == 'commandes' && commandeIdEstContenu(f['id']))
            // Lot 6 du module RH : l'identifiant d'une affectation est déjà commun (contenu, reprise déterministe, ou préfixé du poste) : jamais préfixé une seconde fois.
            || rhCollectionsActivite.contains(c);
        // AN (23/11/2026) : budget, bien et couverture prennent une identité COMMUNE tirée de leur contenu (jamais préfixée du poste) : la même fiche saisie sur deux postes, ou importée deux fois mère
        // coupée, n'est qu'UNE fiche partout. La clé incomplète laisse l'identité propre au poste.
        final parContenu = identiteCommune
            ? null
            : hosCollectionsIdentiteContenu.contains(c)
                ? (hosFicheSynchronisable(c, f) ? hosIdentiteContenu(c, f) : null)
                : !collectionsIdentiteContenu.contains(c)
                    ? null
                    : identiteSyncGestion(c, f, patientSync: '${magasin.collection('patients').parId(f['patientId'])?['idSync'] ?? ''}');
        f['idSync'] = identiteCommune ? '${f['id']}' : (parContenu ?? '$etiquette-${f['id']}');
      }
    }
  }

  Future<int> pousser() async {
    _identifier();
    var n = 0;
    for (final c in collections) {
      if (enLectureSeule.contains(c)) continue;
      final col = magasin.collection(c);
      List<PieceSync>? distant;
      for (final f in List<Fiche>.of(col.toutesAvecSupprimees)) {
        if ('${f['id'] ?? ''}'.isEmpty) continue;
        // LOT IMP-E : une fiche que la mère n'a pas confirmée (ou a refusée) est PROPRE À CE POSTE, et un mouvement qui s'appuie sur un article propre à ce poste aussi : aucun autre poste
        // ne voit un stock que la mère n'a pas accepté.
        // BE 8 (23/11/2026) : un poste n'ENVOIE que les pièces nées des lignes (il les a émises) ; la pièce née du relevé de M9 est celle de la mère : un fileul la reçoit, il ne la renvoie jamais (refus nommé sinon).
        if (reservesAuMere && c == colFacturesTiers && f['origine'] != origineFactureTiersLignes) continue;
        if (_proprePoste(c, f)) continue;

        final cle = _cleSync(c, f);
        final champs = _versJournal(c, f);
        var base = _base['$c/$cle'];
        if (base != null && _j(base) == _j(champs)) continue;
        if (base == null) {
          // Une fiche que le journal porte déjà À L'IDENTIQUE n'est pas réécrite : un écho inutile entrerait en conflit avec le vrai changement qui suit.
          distant ??= await transport.liste(c);
          final deja = distant.where((p) => p.id == cle).firstOrNull;
          if (deja != null && _j(_sansLocaux(c, deja.data)) == _j(champs)) {
            _base['$c/$cle'] = champs;
            continue;
          }
        }
        // Seuls les champs qui ont changé partent : deux postes qui touchent des champs différents ne s'écrasent pas.
        final diff = <String, Object?>{
          if (base == null || _atomique(c)) ...champs else for (final e in champs.entries) if (_j(base[e.key]) != _j(e.value)) e.key: e.value
        };
        distant ??= await transport.liste(c);
        final cible = distant.where((p) => p.id == cle).firstOrNull;
        final existe = cible != null;
        // Une écriture d'hospitalisation DÉCLARE le rôle de son auteur : la mère relit le droit dans sa matrice (ce champ n'est jamais gardé sur la fiche).
        final roleDeclare = hosCollectionsFusion.contains(c) || rhCollectionsActivite.contains(c) ? (roleAuteur ?? () => magasin.acteur?.role ?? '')() : null;
        if (roleDeclare != null && roleDeclare.isNotEmpty) diff[champRoleAuteur] = roleDeclare;
        // Ajout seul : la fiche est déjà au journal, sous la même identité commune : rien à envoyer, jamais une modification.
        if (existe && collectionsAjoutSeul.contains(c)) {
          _base['$c/$cle'] = champs;
          continue;
        }
        // UN ARCHIVAGE N'EST PAS ÉCRASÉ PAR UN POSTE QUI NE L'A PAS VU (RG-14, D6) : si le journal porte cette fiche archivée (par la mère ou par un autre poste) et que ce
        // poste n'a jamais vu l'archivage, son changement de statut est une modification concurrente — elle ne remplace pas `archive`. Le reste de ses champs part.
        if (cible != null && !_atomique(c) && diff.containsKey('statut') && diff['statut'] != 'archive') {
          final archiveeLa = cible.archive || cible.data['statut'] == 'archive';
          final vuIci = base != null && base['statut'] == 'archive';
          if (archiveeLa && !vuIci) {
            diff.remove('statut');
            diff.remove('statutAvantArchivage');
            if (diff.isEmpty) {
              _base['$c/$cle'] = champs;
              continue;
            }
          }
        }
        if (_atomique(c) && existe) {
          // Un haché plus ANCIEN que celui du journal ne l'écrase jamais (poste resté en retard) : il sera remplacé à la réception.
          final brut = distant.firstWhere((p) => p.id == cle).data['atome'];
          final d = brut is String ? DateTime.tryParse('${(jsonDecode(brut) as Map)['definiLe'] ?? ''}') : null;
          final i = DateTime.tryParse('${f['definiLe'] ?? ''}');
          if (d != null && (i == null || d.isAfter(i))) continue;
        }
        // La RESTAURATION d'une fiche archivée par la MÈRE (drapeau `archive` du journal, vue ici : la base porte `statut: archive`) est une opération `restaurer`, non une
        // modification de champ : sans elle, la fiche resterait archivée à la mère et chez les autres postes. Les marques d'archivage sont effacées avec elle.
        if (cible != null && !_atomique(c) && cible.archive && base != null && base['statut'] == 'archive' && champs['statut'] != 'archive') {
          try {
            await transport.restaurer(c, cle);
          } on StateError catch (e) {
            final emp = _j(champs);
            _refusees['$c/$cle'] = emp;
            motifsRefus['$c/$cle'] = '$e';
            refus.value = motifsRefus.length;
            continue;
          }
          diff.remove('statut');
          diff.remove('statutAvantArchivage');
          for (final k in const ['_archiveLe', '_archivePar', '_motifArchivage']) {
            if (base.containsKey(k) && !champs.containsKey(k)) diff[k] = null;
          }
          n++;
          if (diff.isEmpty) {
            _base['$c/$cle'] = champs;
            continue;
          }
        }
        final empreinteRefus = _j(champs);
        if (_refusees['$c/$cle'] == empreinteRefus) continue;
        try {
          await transport.ecrire(c, cle, existe: existe, champs: diff);
        } on StateError catch (e) {
          // Un refus NOMMÉ de la mère ne bloque pas le reste : la fiche est mise de côté, dite, et réessayée dès qu'elle change.
          _refusees['$c/$cle'] = empreinteRefus;
          motifsRefus['$c/$cle'] = '$e';
          refus.value = motifsRefus.length;
          continue;
        }
        _refusees.remove('$c/$cle');
        motifsRefus.remove('$c/$cle');
        refus.value = motifsRefus.length;
        _base['$c/$cle'] = champs;
        n++;
      }
    }
    envoyees.value += n;
    return n;
  }

  Future<int> tirer() async {
    var n = 0;
    for (final c in collections) {
      final col = magasin.collection(c);
      for (final p in await transport.liste(c)) {
        final cle = p.id;
        final distant = p.data;
        if (hosCollectionsFusion.contains(c) && !hosFicheSynchronisable(c, distant)) continue;
        if (_atomique(c)) {
          final brut = distant['atome'];
          if (brut is! String) continue;
          final f = (jsonDecode(brut) as Map).cast<String, Object?>();
          final local = col.parId(f['id']);
          if (local != null) {
            // Le plus RÉCENT gagne, jamais l'inverse : un mot de passe changé ici ne revient pas à l'ancien.
            final d = DateTime.tryParse('${f['definiLe'] ?? ''}');
            final i = DateTime.tryParse('${local['definiLe'] ?? ''}');
            if (d == null || (i != null && !d.isAfter(i))) {
              if (i != null && d != null && i.isAfter(d)) continue;
              _base['$c/$cle'] = distant;
              continue;
            }
          }
          if (local != null) {
            for (final k in champsLocauxDuHache) {
              if (local.containsKey(k)) f[k] = local[k];
            }
          }
          if (col.appliquerDistante(f)) n++;
          _base['$c/$cle'] = distant;
          continue;
        }
        final local = _parSync(col, cle);
        final recu = <String, Object?>{
          ...distant,
          'idSync': cle,
          if (p.archive) ...{
            // Une fiche archivée à la mère garde, pour sa restauration, le statut qu'elle portait : sans lui, « restaurer » retirerait le statut (RG-14).
            if (distant['statut'] != null && distant['statut'] != 'archive' && !distant.containsKey('statutAvantArchivage')) 'statutAvantArchivage': distant['statut'],
            'statut': 'archive',
          },
        };
        if (local == null) {
          // LOT IMP-E : une fiche née d'une demande d'import arrive avec sa valeur de DÉPART : c'est son compteur tant qu'aucune variation n'est venue s'y ajouter.
          final nouvelle = <String, Object?>{...recu, 'id': cle};
          if (gardeEntrante != null && gardeEntrante!(c, nouvelle)) {
            _base['$c/$cle'] = recu;
            continue;
          }
          for (final k in champsCompteurs[c] ?? const <String>{}) {
            // La valeur d'un compteur publiée par un autre poste n'est jamais adoptée : son départ (demande d'import), sinon rien (les variations qu'il a publiées s'y additionnent à partir de zéro).
            final d = _depart(recu, k);
            if (d != null) {
              nouvelle[k] = d;
            } else {
              nouvelle.remove(k);
            }
          }
          if (col.appliquerDistante(nouvelle)) n++;
          _base['$c/$cle'] = recu;
          continue;
        }
        final base = _base['$c/$cle'];
        final fusion = <String, Object?>{};
        final compteursDeC = champsCompteurs[c] ?? const <String>{};
        for (final k in {...recu.keys, ...local.keys}) {
          if (k == 'id') continue;
          // LOT IMP-E : un compteur ne se remplace JAMAIS par la valeur d'un autre poste (la fiche de configuration que la mère publie porte le stock du jour, comme avant, pour les
          // téléphones) : il bouge par ses variations. Ce poste garde le sien ; remplacer sa valeur effacerait ses sorties que la mère n'a pas encore reçues.
          if (compteursDeC.contains(k)) {
            if (local.containsKey(k)) {
              fusion[k] = local[k];
            } else {
              final d = _depart(recu, k);
              if (d != null) fusion[k] = d;
            }
            continue;
          }
          // Fusion à trois voies : ce que l'agent a changé ici est gardé, le reste suit le journal.
          final changeIci = base != null && _j(local[k]) != _j(base[k]);
          final v = changeIci ? local[k] : (recu.containsKey(k) ? recu[k] : local[k]);
          if (v != null) fusion[k] = v;
        }
        fusion['id'] = local['id'];
        // LOT IMP-E : la fiche de la MÈRE est arrivée : c'est la confirmation du stock que ce poste tenait « en attente ». Le marquage tombe, la fiche suit désormais le chemin ordinaire.
        if ('${local[champEnAttenteMere] ?? ''}'.isNotEmpty) fusion.remove(champEnAttenteMere);
        // UN ARCHIVAGE N'EST PAS ÉCRASÉ par une modification concurrente (RG-14, D6 : la mise en production archive le jeu) : si l'une des deux versions est archivée,
        // la fusion l'est.
        fusionnerArchivage(fusion, local, recu, base: base);
        // Les règles propres à la famille : un règlement ne se perd pas.
        if (c == 'factures') {
          final regle = fusionnerFacture(fusion, local, recu);
          fusion
            ..clear()
            ..addAll(regle);
        }
        // Une ligne délivrée ne redevient jamais à délivrer : les marques de délivrance se fusionnent ligne par ligne (16/11/2026).
        if (c == 'ordonnances') {
          final regle = fusionnerOrdonnance(fusion, local, recu);
          fusion
            ..clear()
            ..addAll(regle);
        }
        // CIRCUITS D'ACHAT : l'ÉTAT d'un bon ne régresse jamais par une fusion tardive (un bon accordé ne repasse pas soumis) ; une écriture que la mère a refusée ne l'emporte pas.
        if (collectionsCircuitAchat.contains(c)) {
          fusionnerCircuitAchat(c, fusion, local, recu, refusLocal: motifsRefus.containsKey('$c/$cle'), posteFileul: reservesAuMere);
        }
        // HOSPITALISATION : un acte fait ne se défait jamais, le premier fait est gardé, la version la plus récente d'un ordre l'emporte avec son historique (`hosFusionnerRecu`).
        if (hosCollectionsFusion.contains(c)) {
          hosFusionnerRecu(c, fusion, local, recu);
        }
        // PLAN DE TRAVAIL ANNUEL : une adoption, une clôture ou un remplacement que le journal porte n'est jamais défait ; un état réservé que le journal ne porte pas cède.
        if (c == ptaCollectionPlans) {
          fusionnerPlanTravail(fusion, local, recu, refusLocal: motifsRefus.containsKey('$c/$cle'), posteFileul: reservesAuMere);
        }
        // LE PLANNING : une validation que le journal porte n'est jamais défaite (pièce, proposition, vacation) ; une validation inventée ici (écriture refusée par la mère) cède au journal.
        if (planningCollectionsSync.contains(c)) {
          fusionnerPlanningRh(c, fusion, local, recu, refusLocal: motifsRefus.containsKey('$c/$cle'), posteFileul: reservesAuMere);
        }
        if (_j(fusion) != _j(local)) {
          col.appliquerDistante(fusion);
          n++;
        }
        _base['$c/$cle'] = recu;
      }
    }
    n += _traduireReferencesBudget();
    n += _referencesVersLocal();
    recues.value += n;
    return n;
  }

  /// AN (23/11/2026) : LA TRADUCTION AU PASSAGE DU PONT. Quand la mère a numéroté un budget (sa référence provisoire a laissé la place à la définitive, la provisoire est gardée sur la fiche), les actions du
  /// plan de travail de CE poste qui le désignent par l'ancienne référence désignent la nouvelle. Idempotent : sans correspondance, rien ne change.
  int _traduireReferencesBudget() {
    final actions = magasin.collection(ptaCollectionActions);
    var n = 0;
    for (final t in gestionTraductionsBudget(magasin.collection('budgets').toutes, actions.toutes)) {
      if (actions.parId(t.id) == null) continue;
      actions.mettreAJour(t.id, {'budgetReference': t.reference}, journaliser: false);
      n++;
    }
    return n;
  }

  /// LOT IMP-E : cette fiche ne part pas au journal (voir [ficheLocaleAuPoste]). Un mouvement ou un lot qui s'appuie sur un article propre à ce poste l'est aussi.
  bool _proprePoste(String c, Fiche f) {
    if (ficheLocaleAuPoste(f)) return true;
    // Hospitalisation : seuls les ordres (`taches` de type `acte`) et les prescriptions des postes voyagent ; une tâche d'encaissement ou une pièce du téléphone reste où elle est.
    if (hosCollectionsFusion.contains(c) && !hosFicheSynchronisable(c, f)) return true;
    if ((c == 'mouvements' || c == 'lots') && '${f['produitId'] ?? ''}'.isNotEmpty) {
      final p = magasin.collection('produits').parId(f['produitId']);
      if (p != null && ficheLocaleAuPoste(p)) return true;
    }
    return false;
  }

  /// LOT IMP-E : le point de départ d'un compteur d'une fiche née d'une demande d'import (la valeur d'écriture, commune à tous les postes), ou `null`.
  static num? _depart(Map<String, Object?> f, String champ) {
    final d = f[champDepartCompteurs];
    final v = d is Map ? d[champ] : null;
    return v is num ? v : null;
  }

  Fiche? _parSync(CollectionMagasin col, String cle) {
    for (final f in col.toutesAvecSupprimees) {
      if (f['idSync'] == cle) return f;
    }
    return null;
  }

  // ---------------------------------------------------------------------------------------------------------------------------------------------
  // LE BATTEMENT : combien de postes dans la clinique ?
  // ---------------------------------------------------------------------------------------------------------------------------------------------

  DateTime? _dernierBattement;
  int? _nbPostes;
  static const String collectionBattements = 'postesClinique';

  /// Chaque poste publie un battement (au plus un toutes les 10 secondes) ; les postes qui ont battu dans les sept derniers jours forment la clinique. Le nombre sert à
  /// partager le stock entre postes quand l'un d'eux est hors ligne (`ReservationStock`).
  Future<void> _battement() async {
    final now = DateTime.now();
    final liste = await transport.liste(collectionBattements);
    if (_dernierBattement == null || now.difference(_dernierBattement!) > const Duration(seconds: 10)) {
      final existe = liste.any((p) => p.id == etiquette);
      try {
        await transport.ecrire(collectionBattements, etiquette, existe: existe, champs: {'vuLe': now.toIso8601String()});
        _dernierBattement = now;
      } on StateError {
        // refus : on garde ce qu'on sait
      }
    }
    final actifs = {
      etiquette,
      for (final p in liste)
        if ((DateTime.tryParse('${p.data['vuLe'] ?? ''}') ?? DateTime(2000)).isAfter(now.subtract(const Duration(days: 7)))) p.id,
    };
    _nbPostes = actifs.length;
    // Les AUTRES postes ont-ils battu il y a moins de 30 s ? (la mère n'a pas d'autre moyen de savoir qu'un fileul est coupé)
    _tousFrais = [
      for (final p in liste)
        if (p.id != etiquette) DateTime.tryParse('${p.data['vuLe'] ?? ''}') ?? DateTime(2000)
    ].every((d) => now.difference(d) <= const Duration(seconds: 30));
  }

  bool _tousFrais = true;

  // ---------------------------------------------------------------------------------------------------------------------------------------------
  // LES COMPTEURS (stock des produits, quantité restante des lots)
  // ---------------------------------------------------------------------------------------------------------------------------------------------

  /// Le total que le journal porte, tel que CE poste le connaît (clé `collection/idSync/champ`), et les variations déjà prises en compte. Ils vivent au magasin
  /// (collection locale `pontEtat`) : un redémarrage ne doit pas faire compter une variation deux fois.
  final Map<String, num> _totaux = {};
  final Set<String> _appliques = {};
  bool _etatCharge = false;
  int _serie = 0;

  /// Le nombre de produits ou de lots dont le compteur est NÉGATIF après fusion (RG-03) : détecté, marqué `stockNegatifDetecte`, jamais corrigé en silence.
  final ValueNotifier<int> stocksNegatifs = ValueNotifier<int>(0);

  static num _n(Object? v) => v is num ? v : (num.tryParse('${v ?? ''}') ?? 0);

  void _chargerEtat() {
    if (_etatCharge) return;
    _etatCharge = true;
    final f = magasin.collection('pontEtat').parId('compteurs');
    if (f == null) return;
    for (final e in ((f['totaux'] as Map?) ?? const {}).entries) {
      _totaux['${e.key}'] = _n(e.value);
    }
    _appliques.addAll([for (final i in (f['appliques'] as List? ?? const [])) '$i']);
  }

  void _sauverEtat() {
    final col = magasin.collection('pontEtat');
    final fiche = <String, Object?>{'id': 'compteurs', 'totaux': {..._totaux}, 'appliques': [..._appliques]};
    if (col.parId('compteurs') == null) {
      col.ajouterSansJournal(fiche);
    } else {
      col.appliquerDistante(fiche);
    }
  }

  static ({String collection, String cle, String champ})? _decouper(String cleC) {
    final i = cleC.indexOf('/'), j = cleC.lastIndexOf('/');
    if (i < 0 || j <= i) return null;
    return (collection: cleC.substring(0, i), cle: cleC.substring(i + 1, j), champ: cleC.substring(j + 1));
  }

  /// Envoie les variations de ce poste. Le POINT DE DÉPART d'un compteur est le même partout : la valeur du jeu d'origine pour une fiche livrée avec le poste,
  /// zéro pour une fiche créée depuis. Tout ce qui s'en écarte localement part comme une variation, et rien d'autre : un poste qui rejoint la clinique avec ses
  /// propres sorties les publie, et reçoit celles des autres.
  Future<int> _pousserCompteurs() async {
    _chargerEtat();
    var n = 0, change = false;
    for (final e in champsCompteurs.entries) {
      if (!collections.contains(e.key)) continue;
      final col = magasin.collection(e.key);
      for (final f in List<Fiche>.of(col.toutes)) {
        final idSync = '${f['idSync'] ?? ''}';
        if (idSync.isEmpty) continue;
        // LOT IMP-E : un compteur propre à ce poste (stock non confirmé) ne publie rien : ses variations partiront, comptées depuis son départ, quand la mère aura confirmé.
        if (_proprePoste(e.key, f)) continue;
        final origine = idSync == '${f['id']}' ? magasin.ficheOrigine(e.key, idSync) : null;
        for (final k in e.value) {
          final cleC = '${e.key}/$idSync/$k';
          if (!_totaux.containsKey(cleC)) {
            // Le point de départ commun : la valeur du jeu d'origine, ou celle d'écriture d'une demande d'import (lot IMP-E), sinon zéro.
            _totaux[cleC] = origine != null && origine.containsKey(k) ? _n(origine[k]) : (_depart(f, k) ?? 0);
            change = true;
          }
          if (!f.containsKey(k)) continue;
          final diff = _n(f[k]) - _totaux[cleC]!;
          // Décision AB / R 1 du 23/11/2026 : la variation d'un STOCK INITIAL porte la CAUSE de son lot (série tirée du contenu). Déjà comptée (un autre poste a publié le même lot), elle ne
          // repart pas : aucun double comptage au rejeu du journal.
          final cause = _causeDe(f, k);
          if (cause != null) _retirerCause(col, f, k);
          if (diff == 0) continue;
          if (cause != null && _appliques.contains('cause:$cause|$cleC')) {
            _totaux[cleC] = _totaux[cleC]! + diff;
            change = true;
            continue;
          }
          final id = '$etiquette~${DateTime.now().microsecondsSinceEpoch}~${_serie++}';
          try {
            await transport.ecrire(collectionDeltas, id, existe: false, champs: {'cle': cleC, 'delta': diff, 'poste': etiquette, if (cause != null) 'cause': cause});
          } on StateError {
            continue;
          }
          _totaux[cleC] = _totaux[cleC]! + diff;
          _appliques.add(id);
          if (cause != null) _appliques.add('cause:$cause|$cleC');
          change = true;
          n++;
        }
      }
    }
    if (change) _sauverEtat();
    return n;
  }

  /// La cause (série du lot de stock initial) en attente de publication sur ce compteur, ou `null`.
  static String? _causeDe(Fiche f, String champ) {
    final c = f[champCauseCompteur];
    final v = c is Map ? c[champ] : null;
    return v is String && v.isNotEmpty ? v : null;
  }

  /// Retire la cause d'un compteur une fois traitée (marqueur LOCAL : il ne voyage jamais, voir [marqueursLocaux]).
  void _retirerCause(CollectionMagasin col, Fiche f, String champ) {
    final c = f[champCauseCompteur];
    if (c is! Map) return;
    final reste = {...c}..remove(champ);
    final nouveau = {...f};
    if (reste.isEmpty) {
      nouveau.remove(champCauseCompteur);
    } else {
      nouveau[champCauseCompteur] = reste;
    }
    col.appliquerDistante(nouveau);
    f
      ..clear()
      ..addAll(nouveau);
  }

  /// Additionne les variations des AUTRES postes aux compteurs locaux (celles que ce poste a lui-même publiées sont déjà comptées).
  Future<int> _tirerCompteurs() async {
    _chargerEtat();
    final deltas = await transport.liste(collectionDeltas);
    var n = 0, change = false;
    for (final d in deltas) {
      if (_appliques.contains(d.id)) continue;
      final cleC = '${d.data['cle']}';
      final cible = _decouper(cleC);
      if (cible == null || !collections.contains(cible.collection)) continue;
      final col = magasin.collection(cible.collection);
      final f = _parSync(col, cible.cle);
      if (f == null) continue;
      if (!_totaux.containsKey(cleC)) {
        final origine = cible.cle == '${f['id']}' ? magasin.ficheOrigine(cible.collection, cible.cle) : null;
        _totaux[cleC] = origine != null && origine.containsKey(cible.champ) ? _n(origine[cible.champ]) : (_depart(f, cible.champ) ?? 0);
      }
      final delta = _n(d.data['delta']);
      final cause = d.data['cause'] is String ? d.data['cause'] as String : null;
      if (cause != null) {
        // Le même stock initial (même série) est déjà compté ici : par un autre poste (cause connue), ou par CE poste qui l'a importé et ne l'a pas encore publié (cause en attente sur la fiche).
        final dejaCompte = _appliques.contains('cause:$cause|$cleC') || _causeDe(f, cible.champ) == cause;
        if (dejaCompte) {
          _appliques.add('cause:$cause|$cleC');
          _appliques.add(d.id);
          change = true;
          continue;
        }
        _appliques.add('cause:$cause|$cleC');
      }
      f[cible.champ] = _n(f[cible.champ]) + delta;
      col.appliquerDistante({...f});
      _totaux[cleC] = _totaux[cleC]! + delta;
      _appliques.add(d.id);
      change = true;
      n++;
    }
    if (change) _sauverEtat();
    recues.value += n;
    return n;
  }

  // ---------------------------------------------------------------------------------------------------------------------------------------------
  // LES MARQUEURS QUE CHAQUE POSTE DÉDUIT DES MÊMES DONNÉES
  // ---------------------------------------------------------------------------------------------------------------------------------------------

  /// Les pièces au même numéro (par collection) : le nombre de fiches concernées.
  final Map<String, int> doublonsDeNumero = {};

  void _marquer(CollectionMagasin col, Iterable<Fiche> toutes, Set<Fiche> concernees, String marqueur) {
    for (final f in toutes) {
      final doit = concernees.any((x) => identical(x, f));
      if ((f[marqueur] == true) != doit) {
        if (doit) {
          f[marqueur] = true;
        } else {
          f.remove(marqueur);
        }
        col.appliquerDistante({...f});
      }
    }
  }

  String _identitePiece(String c, Fiche f) {
    if (c == 'ecritures') return '${f['pieceId'] ?? '${f['_creePar']}|${f['date']}|${f['libelle']}'}';
    return '${f['idSync'] ?? f['id']}';
  }

  void _deduireMarqueurs() {
    for (final e in champsNumero.entries) {
      if (!collections.contains(e.key)) continue;
      final col = magasin.collection(e.key);
      final groupes = numerosEnDoublon(col.toutes, e.value.champ, (f) => _identitePiece(e.key, f));
      final concernees = {for (final g in groupes) ...g};
      _marquer(col, col.toutes, concernees, e.value.marqueur);
      if (e.key == 'patients') {
        doublonsDeCode.value = concernees.length;
      } else {
        doublonsDeNumero[e.key] = concernees.length;
      }
    }
    // PLANNING : deux vacations du même agent le même jour (deux postes hors ligne) ne restent plus en silence : marqueur LOCAL, déduit, qui retombe quand l'une est retirée. Il ne bloque personne.
    if (collections.contains('planning')) {
      final col = magasin.collection('planning');
      final groupes = {for (final g in planningAffectationsEnDoublon(col.toutes)) ...g};
      _marquer(col, col.toutes, groupes, 'affectationEnDoublon');
      affectationsEnDoublonCompte.value = groupes.length;
    }
    if (collections.contains('admissions')) {
      final col = magasin.collection('admissions');
      final conflits = {for (final g in litsEnConflit(col.toutes)) ...g};
      _marquer(col, col.toutes, conflits, 'litEnConflit');
      litsEnConflitCompte.value = conflits.length;
    }
    // CONFLIT DE COUVERTURE (décision du 16/11/2026) : deux couvertures ouvertes pour un même patient (deux fileuls hors ligne) ne restent plus en silence. Marqueur LOCAL, déduit à chaque
    // application d'opérations ; il retombe tout seul quand l'arbitrage clôt l'une des deux. Il ne bloque personne : la prise en charge lit la couverture au début le plus récent.
    if (collections.contains('couverturesAssurance')) {
      final col = magasin.collection('couverturesAssurance');
      final conflits = {for (final g in assCouverturesEnConflit(col.toutes)) ...g};
      _marquer(col, col.toutes, conflits, 'couvertureEnConflit');
      couverturesEnConflitCompte.value = conflits.length;
    }
    // DOUBLE ADMINISTRATION (23/11/2026) : deux postes ont administré le même passage ; les deux fiches restent, le conflit est compté ici et nommé au soignant par « Mon service ».
    if (collections.contains('administrations')) {
      doublesAdministrationsCompte.value = hosAdministrationsEnDoublon(magasin.collection('administrations').actives).length;
    }
    var neg = 0;
    for (final e in champsCompteurs.entries) {
      if (!collections.contains(e.key)) continue;
      final col = magasin.collection(e.key);
      final negatives = <Fiche>{
        for (final f in col.toutes)
          if (e.value.any((k) => f[k] is num && (f[k] as num) < 0)) f
      };
      neg += negatives.length;
      _marquer(col, col.toutes, negatives, 'stockNegatifDetecte');
    }
    stocksNegatifs.value = neg;
    if (collections.contains('factures')) {
      final col = magasin.collection('factures');
      for (final f in List<Fiche>.of(col.toutes)) {
        final voulu = statutPaiementDepuis(f);
        if (voulu != null) col.appliquerDistante({...f, 'statutPaiement': voulu});
      }
    }
  }

  /// Les couvertures ouvertes en conflit (plusieurs pour un même patient) : à arbitrer par la DAF.
  final ValueNotifier<int> couverturesEnConflitCompte = ValueNotifier<int>(0);

  /// Les vacations qui partagent un agent et un jour avec une autre vacation active (deux postes hors ligne ont posé le même jour).
  final ValueNotifier<int> affectationsEnDoublonCompte = ValueNotifier<int>(0);

  /// Les passages d'administration faits deux fois (même prescription, même ligne, même rang) par deux postes : à constater par l'infirmier responsable (aucune administration n'est perdue).
  final ValueNotifier<int> doublesAdministrationsCompte = ValueNotifier<int>(0);

  /// Les admissions actives dont le lit est aussi pris par une autre admission active (un lit, une admission active).
  final ValueNotifier<int> litsEnConflitCompte = ValueNotifier<int>(0);
}
