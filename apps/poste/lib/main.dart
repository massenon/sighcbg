import 'dart:io';
import 'dart:async';
// La garde d'erreurs de la zone du poste (10/12/2026) : `PlatformDispatcher.instance.onError`.
import 'dart:ui' show PlatformDispatcher;
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:http/http.dart' as http;
import 'dart:convert' show base64;
import 'package:sigh_domaine/sigh_domaine.dart' show DroitsGestes, IdentiteClinique, ListesReference, ElementsReference, colElementsReference, colDocumentsFiscaux, parCollectionParametres, cfbEssentielles, droitsDepuisMatrice, tarCollectionsReferentiel, valCollectionValidations, ErreurSchemaDonnees, parametreDateIso, cleEmpreinte, cleLireTexte, cleMajSauvegardeMaxHeures, cleMajValiditeAutorisationHeures, seuilEntierDe, seuilEntierA, schemaDonneesCourant, cleMajRetourArriereMinutes, cleMajArretMaxMinutes, cleMajAgeMaxCopieHeures, epRoleMere, epRoleFileul, daEtatEnAttente, patSemerBornesVitalesProposees;
import 'core/affichage_poste.dart';
import 'core/profil_poste.dart';
import 'core/secret_admin.dart';
import 'core/service_parametres.dart';
import 'core/graine_editeur_poste.dart';
import 'core/graine_agents_poste.dart';
import 'package:sigh_sync/sigh_sync.dart';
import 'package:window_manager/window_manager.dart';


import 'documents/branchement.dart';
import 'core/journal_disque.dart';
import 'documents/dossier_scans.dart';
import 'documents/ocr_poste.dart';
import 'documents/rendeur_pages_pdf.dart';
import 'sync/alerte_cartes_a_verifier.dart';
import 'kit/champ_sensible.dart' show AccesSensible;
import 'documents/service_fichiers.dart';
import 'donnees/prix_chambre_poste.dart';
import 'donnees/certificats_poste.dart';
import 'donnees/chambres_poste.dart';
import 'donnees/exercices_poste.dart';
import 'donnees/installation_poste.dart';
import 'modules/cfg/cfb_configuration_fiscale.dart' show ConfigurationFiscalePoste;
import 'donnees/horssite_poste.dart';
import 'donnees/base_portable_poste.dart';
import 'donnees/maj_poste.dart';
import 'donnees/maj_parcours_poste.dart';
import 'modules/cfg/cfg_parcours_maj.dart' show EcranMigrationDemarrage;
import 'donnees/cle_clinique_poste.dart';
import 'donnees/fiches_aide_redigees_poste.dart';
import 'donnees/fiches_poste_poste.dart';
import 'donnees/magasin.dart';
import 'donnees/tarifs_poste.dart';
import 'modules/m2/cs_tarifs_consultation.dart' show assurerConsultationsSpecialites, proposerPrixConsultations;
import 'modules/m2/sp_natures_travail.dart' show assurerActesNaturesTravail;
import 'modules/m1/pieces.dart' show reprendreTramesTypesPiece;
import 'sync/pieces_mises_de_cote.dart';
import 'sync/service_demandes_tarif.dart';
import 'sync/service_circuit_achats.dart';
import 'sync/service_instantanes_stock.dart';
import 'sync/service_mon_service_mere.dart';
import 'sync/service_validations_deposees.dart';
import 'sync/alerte_decisions_mere.dart';
import 'donnees/service_droits.dart';
import 'donnees/migration_cnss_vers.dart';
import 'donnees/migration_droits_accueil.dart';
import 'donnees/persistance.dart';
import 'modules/cfg/cfb_livraison.dart' show LivraisonJeu;
import 'modules/cfg/cfb_systeme.dart' show CfbPersistance, cfbPurgerSurSuppressionDeLaMere;
import 'core/config_poste.dart';
import 'core/dossier_donnees.dart';
import 'core/identite_poste.dart';
import 'impression/papier_poste.dart';
import 'core/controleur_poste.dart';
import 'core/donnees_navigation.dart';
import 'core/matrice_vive.dart';
import 'core/identifiants.dart';
import 'core/service_assistant.dart';
import 'core/etat_installation.dart' show PhaseInstallation;
import 'core/service_installation.dart';
import 'core/demande_acces_poste.dart';
import 'core/parametres_poste.dart';
import 'core/theme.dart';
import 'mere/activation.dart';
import 'mere/client_mere.dart';
import 'mere/notifications_appairage.dart';
import 'mere/suivi_demandes_acces.dart';
import 'core/config_clinique.dart';
import 'core/lancement_poste.dart';
import 'core/port_mere.dart';
import 'donnees/migration_droits_defaut.dart';
import 'donnees/secrets_clinique.dart';
import 'donnees/registres_poste.dart';
import 'modules/auth/acc_session.dart';
import 'modules/registre.dart';
import 'kit/suivi_modales.dart';
import 'shell/coque.dart';
import 'shell/fenetre_poste.dart';
import 'sync/etat_sync.dart';
import 'sync/liaison_sync.dart';
import 'sync/source_sync.dart';
import 'sync/synchro_fileul.dart';
import 'sync/configuration_sync.dart';
import 'core/plages_codes.dart';
import 'sync/pont_activite.dart';
import 'sync/service_demandes_import.dart';
import 'sync/config_pair.dart';
import 'sync/config_smtp.dart';
import 'sync/contact_editeur.dart';
import 'donnees/config_emecef_poste.dart';
import 'sync/etat_pair.dart';
import 'sync/moteur_pair.dart';
import 'sync/modale_trancher.dart';
import 'sync/reservation_stock.dart';
import 'sync/moteur_fileul.dart';
import 'sync/transcription_mobile.dart';
import 'core/numerotation_poste.dart';

/// Le MODE du poste n'est plus une option de compilation : il vit dans les réglages du poste (`poste.json`) et se décide à
/// l'exécution, sur le serveur local, par « Ce poste → Activer le mode mère ». `SIGH_MODE` ne sert plus qu'à l'amorçage
/// de développement d'un poste NEUF (aucun réglage encore écrit).
const String modeAmorcage =
    String.fromEnvironment('SIGH_MODE', defaultValue: 'fileul');
/// `SIGH_MERE` : DÉVELOPPEMENT. L'adresse de la mère d'un poste jamais rattaché et de la console locale ; absente, celle du service de CETTE machine sur le port
/// en service (`config-clinique.json`, clé `port`, sinon le défaut 9000 : `PortMerePoste`).
const String adresseMereSurcharge = String.fromEnvironment('SIGH_MERE');
String get adresseMere => adresseMereSurcharge.isNotEmpty ? adresseMereSurcharge : PortMerePoste.adresseLocale;
const String secretAdmin =
    String.fromEnvironment('SIGH_ADMIN', defaultValue: '');
/// UNE SEULE lecture du secret d'administration (repli de développement compris) ; la garde de production est dans `core/secret_admin.dart`.
final String secretAdminMere = secretAdminEffectif(secretAdmin);
const String roleDev =
    String.fromEnvironment('SIGH_ROLE', defaultValue: 'admin');

/// LA CONNEXION EST ACTIVÉE PAR DÉFAUT (Direction, 01/11/2026) : le poste démarre sur l'écran de connexion de la maquette (`index`), puis ouvre le tableau
/// de bord du rôle et le modal de notifications d'ouverture ; le verrou d'inactivité (quinze minutes) joue. `SIGH_CONNEXION=non` rétablit l'ancien mode
/// sans connexion (le poste s'ouvre sous `SIGH_ROLE`) : il ne sert plus qu'aux tests et au développement.
const String connexionExigee =
    String.fromEnvironment('SIGH_CONNEXION', defaultValue: 'oui');

/// `SIGH_PLEIN_ECRAN=oui` : démarrer en vrai plein écran (la barre des tâches disparaît). Par défaut (Direction, 02/11/2026) le poste démarre MAXIMISÉ, barre
/// des tâches visible, comme les logiciels de bureautique ; F11 et la barre supérieure basculent en plein écran à la demande.
const String pleinEcranAuDemarrage =
    String.fromEnvironment('SIGH_PLEIN_ECRAN', defaultValue: 'non');

/// `SIGH_MDP_DEMO=<mot de passe>` : DÉVELOPPEMENT SEULEMENT. Définit ce mot de passe pour tous les comptes actifs du jeu, avec changement obligatoire à la
/// première connexion. Vide (défaut) : seul l'administrateur reçoit un mot de passe provisoire aléatoire, affiché sur l'écran de connexion.
const String motDePasseDemo =
    String.fromEnvironment('SIGH_MDP_DEMO', defaultValue: '');

/// `SIGH_REPARTIR_A_ZERO=oui` : DÉVELOPPEMENT. Met de côté le magasin enregistré du poste (comptes, saisies) et repart du jeu d'origine. Le dossier n'est
/// pas supprimé : il est renommé `magasin.ancien-<date>`.
const String repartirAZero =
    String.fromEnvironment('SIGH_REPARTIR_A_ZERO', defaultValue: 'non');

/// `SIGH_ASSISTANT=non` : DÉVELOPPEMENT. Pas d'assistant de première installation : le poste garde l'ancien chemin (administrateur `admin.systeme` avec un mot
/// de passe provisoire affiché sur l'écran de connexion). Par défaut, un poste sans compte connectable démarre sur l'assistant.
const String assistantInstallation =
    String.fromEnvironment('SIGH_ASSISTANT', defaultValue: 'oui');

/// `SIGH_CHIFFREMENT=non` : DÉVELOPPEMENT. Garde le magasin du poste en JSON clair. Par défaut, les fichiers sont chiffrés.
const String chiffrementActif =
    String.fromEnvironment('SIGH_CHIFFREMENT', defaultValue: 'oui');

/// `SIGH_DONNEES` : DÉVELOPPEMENT et tests. Fixe le dossier des données tel quel. Absent, le dossier est celui du système (`%LOCALAPPDATA%\SIGHCBG\donnees`).
const String donneesSurcharge = String.fromEnvironment('SIGH_DONNEES');

/// Dossier des données du poste, résolu AU DÉMARRAGE par [preparerDossierDonnees] (jamais dans le dossier d'installation).
String dossierDonnees = 'donnees-poste';

/// La session du démarrage : la connexion est EXIGÉE sauf `SIGH_CONNEXION=non` (tests et développement). [connexion] surcharge la constante de compilation
/// pour les tests.
SessionPoste? sessionDemarrage({String connexion = connexionExigee, DateTime Function()? horloge}) =>
    connexion != 'non' ? SessionPoste(exigeConnexion: true, horloge: horloge) : null;

Future<void> main(List<String> arguments) async {
  WidgetsFlutterBinding.ensureInitialized();
  // LA GARDE D'ERREURS DE LA ZONE (10/12/2026) : la mère embarquée sert les fileuls dans ce processus ; une erreur asynchrone non rattrapée (client coupé pendant une requête) est dite et
  // gardée, elle ne tue ni l'écran ni le service (`garderErreurNonRattrapee`).
  PlatformDispatcher.instance.onError = garderErreurNonRattrapee;
  // `--reduit` (tâche planifiée « SIGH-CBG, poste mère », à l'ouverture de session) : la fenêtre démarre réduite ; ni les droits ni la session ne changent.
  LancementPoste.reduit = demarrageReduit(arguments);
  try {
    dossierDonnees = await preparerDossierDonnees(
        resoudreDossierDonnees(surcharge: donneesSurcharge, env: Platform.environment, windows: Platform.isWindows));
  } on DossierDonneesInutilisable catch (e) {
    // Un refus NOMMÉ à l'écran : le poste ne démarre pas sur une base qu'il ne saura pas ouvrir.
    runApp(MaterialApp(
        debugShowCheckedModeBanner: false,
        home: Scaffold(body: Center(child: Padding(padding: const EdgeInsets.all(24), child: SelectableText('${IdentiteClinique.logiciel} ne peut pas démarrer.\n\n${e.motif}'))))));
    return;
  }
  // LE JOURNAL SUR DISQUE (11/12/2026) : `<données>/journaux/poste-AAAA-MM-JJ.log`, messages, erreurs et blocages du fil de l'interface (`journal_disque.dart`).
  JournalDisque.installer(dossierDonnees).ecrire('Démarrage de ${IdentiteClinique.logiciel} (${Platform.operatingSystemVersion}).');
  // MISE EN SERVICE D'UNE BASE IMPORTÉE (décision 12, 17/11/2026) : si l'administrateur l'a programmée, l'échange des dossiers se fait ICI, avant que le magasin et la base de la mère ne
  // soient ouverts. L'ancien magasin est RENOMMÉ (jamais supprimé) ; un échec laisse le poste sur sa base d'avant et l'écrit au journal.
  ServiceBasePortable.appliquerMiseEnServiceEnAttente(dossierDonnees);
  // LA CONFIGURATION DE LA CLINIQUE posée à l'installation (adresse du relais, facultativement de la mère et empreinte) : le dossier des données, puis celui de l'exécutable.
  ConfigCliniquePoste.charger(dossierDonnees: dossierDonnees, dossierExecutable: File(Platform.resolvedExecutable).parent.path);
  // La fenêtre pilotable : un poste sans fenêtre native n'empêche pas le démarrage. Le poste se lance MAXIMISÉ (Direction, 02/11/2026 ; le plein écran du 01/11 reste à la demande) ; si la
  // plateforme refuse, le repli est nommé et la coque le dit au premier affichage. F11 et la barre supérieure basculent ensuite.
  FenetreSysteme? fenetre;
  Future<void> Function()? pleinEcranApresPremiereImage;
  try {
    await windowManager.ensureInitialized();
    fenetre = FenetreSysteme();
    if (pleinEcranAuDemarrage != 'non' && !LancementPoste.reduit) {
      // Le plein écran n'est demandé qu'APRÈS la première image dessinée (voir `demarrerPleinEcran`).
      pleinEcranApresPremiereImage = fenetre.demarrerPleinEcran;
    } else {
      await windowManager.waitUntilReadyToShow(WindowOptions(title: IdentiteClinique.logiciel), () async {
        await windowManager.maximize();
        await windowManager.show();
        // RÉDUITE dans la barre des tâches (`--reduit`) : la mère démarre sans prendre l'écran ; restaurée, la fenêtre revient maximisée.
        if (LancementPoste.reduit) {
          await windowManager.minimize();
        } else {
          await windowManager.focus();
        }
      });
    }
  } catch (_) {}
  // LA CLÉ DU POSTE, d'abord : elle chiffre les fichiers du magasin ET les bases SQLite de la synchronisation (la mère et le journal de ce poste), qui portent
  // tout autant les dossiers des patients. Sans chiffrement (`SIGH_CHIFFREMENT=non`), tout reste en clair, pour le développement seulement.
  final cle = chiffrementActif != 'non' ? await CleLocale('$dossierDonnees/cle-poste.bin').obtenir() : null;
  final cleSqlite = cle == null ? '' : cle.map((o) => o.toRadixString(16).padLeft(2, '0')).join();
  final stockage = StockageFichier('$dossierDonnees/poste.json', cle: cle);
  // UNE MÈRE NEUVE ADOPTE LA CLÉ RESTAURÉE (décision 12, 17/11/2026) : sur un poste qui n'a pas encore de base de mère, la clé de la clinique rangée par « Restaurer la clé de la clinique » devient celle de la
  // mère (sans elle, elle en tirerait une au hasard et ne relirait ni ses sauvegardes ni ses exports). Une base de mère EXISTANTE garde sa clé : jamais de remplacement silencieux.
  if (cle != null) ConfigPairPoste.cleLocale = cle;
  var cleMereRestauree = '';
  if (!File('$dossierDonnees/mere.db').existsSync()) {
    try {
      final b = cleLireTexte('${ConfigPairPoste.lireBrut(dossierDonnees)['cle'] ?? ''}');
      if (b != null) cleMereRestauree = base64.encode(b);
    } catch (_) {/* clé illisible : la mère en tirera une, l'écran de restauration le dira */}
  }
  // LE DOSSIER DES SCANS (11/12/2026) : « Documents\SIGH-<clinique>\scans » par défaut ; un poste dont l'ancien dossier tient encore des scans démarre dessus et les
  // recopie (copie vérifiée) une fois la mère en service, plus bas. « Documents » inutilisable ou synchronisé en ligne : l'ancien dossier reste.
  final choixScans = DossierScans.choisir('$dossierDonnees/scans');
  // La mère démarre avant le magasin du poste : ses droits d'échange entre pairs sont posés plus bas (`configMere.droitsPair`), adossés à la matrice EN FORCE.
  final configMere = ConfigMere(
      // LE PORT DU SERVICE (25/11/2026) : lu de config-clinique.json (clé `port`, posée par l'installateur), sinon le défaut 9000 ; jamais écrit en dur.
      port: PortMerePoste.port,
      dbChemin: '$dossierDonnees/mere.db',
      admin: secretAdminMere,
      cleStockage: cleSqlite,
      cleBase64: cleMereRestauree,
      dossierSauvegardes: '$dossierDonnees/sauvegardes',
      // LE DOSSIER DES SCANS (courriers, dossier patient) : sur la mère seule, sous « Documents » par défaut (`DossierScans`) ; réglable dans « Paramètres système ».
      dossierFichiers: choixScans.demarrage,
      // L'ÉCOUTE : le poste mère répond sur le réseau local, pour que les fileuls des AUTRES machines le joignent (`SIGH_ECOUTE=local` la restreint à cette machine).
      ecouteReseau: const String.fromEnvironment('SIGH_ECOUTE', defaultValue: 'reseau') != 'local',
      versionApplication: const String.fromEnvironment('SIGH_VERSION', defaultValue: '0.1.0'));
  final activation = ActivationMere(
    stockage: stockage,
    portMere: PortMerePoste.port,
    service: ServiceMereLocal(configMere, garde: () => verifierSecretAdmin(secretAdmin)),
    relaisPour: (relais, secret) => RelaisMereHttp(
        base: Uri.parse(relais), secretMere: secret, client: http.Client()),
  );
  var params = await activation.parametres();
  if (params.mode == ModePoste.fileul &&
      modeAmorcage == 'mere' &&
      params.activeDepuis == null) {
    params = params.avec(mode: ModePoste.mere);
  }
  final controleur = ControleurPoste(
      activation: activation,
      config: ConfigPoste(
          mode: params.mode, role: roleDev, nomPoste: params.nomPoste));
  if (params.mode == ModePoste.mere) {
    // Redémarrage d'une mère DÉJÀ ACTIVÉE : le service repart SANS l'assistant (la place au relais est déjà la sienne ; relais et secret sont relus de sa base).
    // Un port invalide ou déjà pris est un refus NOMMÉ (`PORT_INVALIDE`, `PORT_OCCUPE`) dit à l'écran « Réseau local » et au journal technique, jamais un échec muet :
    // le poste reste utilisable en autonome et le service est RELANCÉ chaque minute (instance précédente qui se ferme, coupure).
    try {
      final refusPort = await demarrerServiceMereNomme(activation.service);
      if (refusPort != null) {
        debugPrint(refusPort.texte);
        relancerServiceMere(() => activation.service.demarrer(), surSucces: PortMerePoste.serviceDemarre);
      }
    } on SecretAdminRefuse catch (e) {
      // Version de production sans secret d'administration solide : refus nommé, la mère ne démarre pas.
      runApp(MaterialApp(
          debugShowCheckedModeBanner: false,
          home: Scaffold(body: Center(child: Padding(padding: const EdgeInsets.all(24), child: SelectableText('${IdentiteClinique.logiciel} ne peut pas démarrer en mode mère.\n\n${e.code} : ${e.motif}\n\n${e.geste}'))))));
      return;
    } on ErreurSchemaDonnees catch (e) {
      // Une base de mère écrite par une version PLUS RÉCENTE : refus nommé, rien n'est modifié.
      runApp(MaterialApp(
          debugShowCheckedModeBanner: false,
          home: Scaffold(body: Center(child: Padding(padding: const EdgeInsets.all(24), child: SelectableText('${IdentiteClinique.logiciel} ne peut pas démarrer.\n\n${e.refus.code} : ${e.refus.motif}\n\n${e.refus.geste}'))))));
      return;
    }
  }
  // Un poste RATTACHÉ à une clinique parle à SA mère (adresse enregistrée), pas à l'adresse de compilation.
  final moteur = MoteurFileul.creer(
      dbChemin: '$dossierDonnees/poste.db',
      cleStockage: cleSqlite,
      mere: params.rejoint && params.adresseMere.isNotEmpty ? params.adresseMere : adresseMere)
    ..demarrer();
  // Build « sans jeu » (SIGH_JEU=aucun, défaut d'un build release) : seule la configuration est chargée, jamais une fiche de démonstration (Direction, 23/11/2026).
  final magasin = await Magasin.depuisAssets(LivraisonJeu.collectionsAChargerAuDemarrage());
  if (LivraisonJeu.sansJeu) LivraisonJeu.epurerMagasin(magasin);
  // La mère a SUPPRIMÉ PHYSIQUEMENT son jeu de test (Direction, 21/11/2026) : ce poste rattaché purge à son tour l'activité de son magasin.
  moteur.surSuppressionPhysique = (epoque) => cfbPurgerSurSuppressionDeLaMere(magasin, epoque);
  // LES SECRETS DE LA CLINIQUE (10/12/2026) : rangés chiffrés par la clé de la clinique ; la mère la tient de son service, un fileul de sa configuration « Rejoindre une clinique ».
  SecretsClinique.cleClinique = () {
    try {
      final s = activation.service;
      final m = s is ServiceMereLocal ? s.mere : null;
      if (m != null) return base64.decode(m.pont.cleBase64);
    } catch (_) {/* service pas encore démarré */}
    // Un fileul appairé par le réseau local la reçoit de la mère, chiffrée, à son appairage (enveloppe du canal local) ; à défaut, celle de « Rejoindre une clinique ».
    final recue = moteur.cleCliniqueRecue;
    if (recue.length == 64) return [for (var i = 0; i < 64; i += 2) int.parse(recue.substring(i, i + 2), radix: 16)];
    try {
      return cleLireTexte('${ConfigPairPoste.lireBrut(dossierDonnees)['cle'] ?? ''}');
    } catch (_) {
      return null;
    }
  };
  // L'écran « Synchronisation » d'un FILEUL lit les compteurs de son moteur (décision U 12) ; un poste autonome ou la mère n'ont pas ce moteur de liaison.
  lireSynchroFileul = params.rejoint && params.mode != ModePoste.mere ? moteur.synchro : null;
  // Le magasin se range sur disque : comptes, mots de passe (hachés), saisies et journal survivent à la fermeture du poste. Sans cela, tout repartait du
  // jeu d'origine à chaque lancement. Les fichiers sont en clair (le chiffrement SQLCipher est l'étape suivante du plan).
  // Les fichiers sont CHIFFRÉS (AES-256-GCM, clé liée à la session Windows par DPAPI) ; `SIGH_CHIFFREMENT=non` les garde en clair (développement).
  if (chiffrementActif != 'non') {
    CleLocale.courante = CleLocale('$dossierDonnees/cle-poste.bin');
    // La même clé locale protège la clé de la clinique dans `pair.json` (jamais en clair sur le disque).
    ConfigPairPoste.cleLocale = await CleLocale.courante!.obtenir();
  }
  // L'assistant : ses conversations sont propres à ce poste, chiffrées par la même clé locale, hors du magasin (donc jamais synchronisées).
  ServiceAssistant.stockageDuPoste = StockageFichierAssistant('$dossierDonnees/assistant', cle: ConfigPairPoste.cleLocale);
  final persistance = PersistanceFichiers('$dossierDonnees/magasin', cle: cle);
  if (repartirAZero == 'oui') await persistance.mettreDeCote();
  // Un jeu d'origine qui change (nouvelle version) n'écrase rien : ses fiches de référentiel manquantes sont ajoutées au magasin enregistré.
  // (la purge des conversations de l'assistant qui ont dépassé la durée de conservation suit, plus bas, une fois le magasin lu)
  try {
    // LE DÉMARRAGE NE MIGRE JAMAIS SEUL (BG 4, 23/11/2026) : `migrer: false` ; un magasin d'un format plus ancien est refusé en le nommant et l'écran de migration explicite prend le relais.
    await magasin.brancherPersistance(persistance, migrer: false, fusionnables: {...cfbEssentielles, valCollectionValidations, colDocumentsFiscaux, ...tarCollectionsReferentiel}.difference({'utilisateurs', 'identifiants'}));
  } on ErreurSchemaDonnees catch (e) {
    if (e.code == 'MIGRATION_A_LANCER') {
      // Le réglage `maj.ageMaxCopieHeures` se lit à la base AVANT l'ouverture du magasin (collection des paramètres) ; sans version datée, la valeur d'attente de la définition.
      final fichesParam = (await persistance.lireTout())[parCollectionParametres] ?? const [];
      final migration = MigrationExplicite(
          persistance: persistance,
          dossierDonnees: dossierDonnees,
          ageMaxHeures: () => seuilEntierA(fichesParam, cleMajAgeMaxCopieHeures, parametreDateIso(DateTime.now())),
          arretMaxMinutes: () => seuilEntierA(fichesParam, cleMajArretMaxMinutes, parametreDateIso(DateTime.now())),
          copieEstExport: params.mode != ModePoste.mere,
          reference: magasin.referenceMigration());
      // Tant que la migration n'est pas faite, ce poste déclare à la mère le format de SON magasin (celui d'avant), pas celui du logiciel.
      final formeLue = e.refus.plus['schemaLu'];
      if (formeLue is int) moteur.schemaDonnees = () => formeLue;
      final clientMaj = ClientMere(base: Uri.parse(PortMerePoste.adresseLocale), secretAdmin: secretAdminMere);
      runApp(EcranMigrationDemarrage(
          migration: migration,
          refus: e.refus,
          secretAttendu: secretAdminMere,
          dossierMagasin: '$dossierDonnees/magasin',
          cleStockage: cle,
          surMere: params.mode == ModePoste.mere ? (s) async => await clientMaj.brut('POST', '/admin/maj/schema', {'schema': s}) : null));
      return;
    }
    // Le magasin a été écrit par une version PLUS RÉCENTE du logiciel : on ne l'ouvre pas, on ne l'écrase pas, on nomme le refus (décision 12, 17/11/2026).
    runApp(MaterialApp(
        debugShowCheckedModeBanner: false,
        home: Scaffold(body: Center(child: Padding(padding: const EdgeInsets.all(24), child: SelectableText('${IdentiteClinique.logiciel} ne peut pas démarrer.\n\n${e.refus.code} : ${e.refus.motif}\n\n${e.refus.geste}'))))));
    return;
  }
  ServiceBasePortable.journaliserMiseEnServiceEffectuee(magasin, dossierDonnees);
  moteur.schemaDonnees = () => magasin.schemaDesDonnees ?? schemaDonneesCourant;
  // Le journal de la mise à jour (`maj/journal.jsonl`), écrit pendant que le magasin n'était pas ouvert, est VERSÉ au journal d'audit au démarrage suivant (BG 11).
  JournalMaj(dossierDonnees).verser(magasin);
  CfbPersistance.disponible = () => true;
  // L'assistant : les conversations qui ont dépassé la durée de conservation (réglage en base, 30 jours par défaut, bornée) sont retirées au démarrage du poste.
  final maintenantAssistant = DateTime.now();
  unawaited(ServiceAssistant.stockageDuPoste?.purgerPerimes(maintenantAssistant, ServiceAssistant.retentionDepuis(magasin, maintenantAssistant)) ?? Future<int>.value(0));
  // LA REPRISE DES PRIX (lot T6) : un poste qui avait enregistré ses actes avant le référentiel de prix le garde, le prix facturé hier devient la version 1. Seule la MÈRE
  // (ou un poste autonome) reconstruit les collections de lecture ; un fileul les reçoit avec la configuration.
  TarifsPoste.reprendre(magasin, fileul: params.rejoint && params.mode != ModePoste.mere);
  ServiceInstallation.de(magasin).modeFileul = params.mode == ModePoste.fileul;
  // LES NEUF FICHES D'AIDE RÉDIGÉES (Direction, 24/11/2026) : toutes chargées « validées » par la Direction (25/11/2026, tracées au journal), Q94 comprise ; un poste déjà chargé les voit
  // passer à « validées » (migration non destructive). La mère et chaque fileul posent les mêmes (identifiant fixe, date fixe).
  chargerFichesAideRedigees(magasin);
  // LE PRIX D'ACHAT DES PRODUITS (circuit des produits) : chaque article actif reçoit sa version 1 (« reprise », sans date inventée) ; la fiche suit ensuite la version en vigueur. La mère seule écrit.
  if (!(params.rejoint && params.mode != ModePoste.mere)) {
    TarifsPoste.assurerProduits(magasin);
    TarifsPoste.projeterProduits(magasin, DateTime.now());
    // Une analyse créée au catalogue sans identité de prix l'obtient (« sans prix, à valider ») et la DAF en est prévenue.
    TarifsPoste.assurerAnalyses(magasin);
    // Chaque type de chambre obtient sa prestation « journée d'hospitalisation », « sans prix, à valider » s'il n'en a pas (onglet « Séjours et forfaits » du catalogue ; Direction, 02/12/2026).
    PrixChambrePoste.assurerJournees(magasin);
    // Une spécialité sans prestation de consultation obtient la sienne, « sans prix, à valider » (écran « Tarifs de consultation »).
    assurerConsultationsSpecialites(magasin);
    // Chaque type de consultation encore sans prix reçoit un prix PROPOSÉ et modifiable (Direction, 01/12/2026) ; ceux qui ont déjà une version ne sont pas touchés.
    proposerPrixConsultations(magasin);
    // Une nature de visite de médecine du travail ajoutée sur un poste rattaché obtient son acte, « sans prix, à valider » (Direction, 23/11/2026).
    assurerActesNaturesTravail(magasin);
    // AJ (note de la Direction du 16/11/2026) : CERT-APT-2 (5 000, SOS seule), amorcé une fois, sans rien écraser. AUCUN type de pièce n'est plus amorcé (Direction, 25/11/2026 : le jeu des
    // types est vidé, ils se rechargent par l'import du classeur) ; un poste déjà chargé porte en base la trame qu'une table du code lui donnait (reprise non destructive).
    TarifsPoste.amorcerDecisionsDirection(magasin);
    // Les treize certificats et attestations de la Direction (01/12/2026), avec un prix proposé et modifiable : semés une fois, seulement sur une liste de types vide.
    CertificatsPoste.amorcer(magasin);
    CertificatsPoste.validerPropositionsProvisoires(magasin);
    reprendreTramesTypesPiece(magasin);
  }
  // Les chambres et les lits sont des données : plan d'origine semé au premier démarrage, plan en vigueur posé au domaine et tenu à jour (tous les modes).
  ChambresPoste.assurer(magasin);
  // LA MATRICE EN FORCE, lue à chaque évaluation : la graine engendrée plus les décisions de droits du magasin. Ni l'échange entre pairs ni le jugement des décisions
  // par la mère ne capturent une matrice au démarrage (une capture serait figée au jour du lancement).
  final navigation = await DonneesNavigation.chargerAssets();
  final matriceVive = MatriceVive(navigation, magasin);
  // Trancher un conflit, valider un flux : des gestes réservés (`conflits_trancher`, `sync_valider_flux`), lus aux fiches `rbac` EN FORCE à chaque opération.
  bool gestePair(String role, String geste) =>
      DroitsGestes(fiches: magasin.collection('rbac').actives, estArchive: matriceVive.matrice.estArchive, ecranActif: matriceVive.matrice.ecranActif).peut(role, geste);
  configMere.droitsPair = droitsDepuisMatrice(peutEditer: matriceVive.peutEditer, peutAnnuler: matriceVive.peutAnnuler, peutGeste: gestePair);
  // D2 (Direction, 09/11/2026) : un poste déjà installé reçoit le versement CNSS du 15 (non arrêté) et ses échéances, sans rien écraser.
  if (migrerCnssVers(magasin).aFaitQuelqueChose) await magasin.ecrireMaintenant();
  // LES EXERCICES, AU SOCLE (défaut PTA du 17/11/2026) : la collection est lue par plusieurs écrans et par le sélecteur de la barre supérieure ; un poste neuf (jeu livré : table vide) n'avait
  // d'exercice qu'après l'ouverture de la clôture, des états financiers ou du plan de travail. Locale au poste (les fiches `EXO-AAAA` sont déterministes), amorcée avant le premier affichage.
  amorcerExercices(magasin, DateTime.now());
  // LA DATE D'INSTALLATION (Direction, 21/11/2026) : enregistrée UNE fois au premier démarrage (jamais réécrite), puis les échéances de l'exercice courant et du suivant sont engendrées
  // depuis les règles de périodicité en base, sans les périodes antérieures à l'installation. Un fileul lit la date de la mère et n'écrit rien.
  final fileulInstallation = params.rejoint && params.mode != ModePoste.mere;
  if (!fileulInstallation) {
    ConfigurationFiscalePoste.amorcer(magasin);
    enregistrerInstallationPoste(magasin, DateTime.now());
    amorcerEcheancesPoste(magasin, DateTime.now());
    // UNE FICHE DE POSTE PAR POSTE DE L'ORGANIGRAMME (Direction, 29/11/2026) : au démarrage, puis à chaque poste ajouté à l'organigramme (la fiche suit le poste).
    if (amorcerFichesPoste(magasin) > 0) await magasin.ecrireMaintenant();
    magasin.collection('postes').addListener(() => amorcerFichesPoste(magasin));
    // « ASSURÉS ET CARTES » À L'ACCUEIL (Direction, 08/12/2026) : un poste déjà installé reçoit la surcharge d'écran une seule fois, par une décision de droits (la mère la diffuse).
    if (migrerDroitsAccueilAssures(magasin) == 'posee') await magasin.ecrireMaintenant();
    // LES DROITS PAR DÉFAUT AJOUTÉS DEPUIS L'INSTALLATION (10/12/2026) : liste versionnée du domaine (`migrationsDroits`), appliquée UNE fois, tracée, jamais sur une fiche réglée par
    // l'administrateur ; la fiche migrée part ensuite vers les fileuls par la configuration diffusée.
    if (migrerDroitsParDefaut(magasin).any((r) => r.issue == 'posee')) await magasin.ecrireMaintenant();
    // LES SECRETS EN CLAIR D'AVANT LE 10/12/2026 (jeton e-MECeF, clé des badges) : rechiffrés UNE fois par la clé de la clinique, sans journal de la valeur ; la fiche réécrite part chiffrée.
    if (SecretsClinique.migrerSecretsEnClair(magasin) > 0) await magasin.ecrireMaintenant();
  }
  // LES PLAGES DE DOSSIERS D'AVANT LES SÉRIES ANNUELLES (reliquat de numérotation) : rattachées à l'année de leurs codes déjà attribués, jamais devinée, aucun code réécrit (RG-01).
  PlagesCodes.de(magasin).rattacherAnciennes();
  // L'IDENTITÉ ENREGISTRÉE (cfg-branding) s'applique avant le premier affichage, puis à chaque écriture de la collection : toutes les pièces la reprennent.
  brancherIdentite(magasin);
  // LE PAPIER À EN-TÊTE PAR FORMAT (Configuration v2, 07/12/2026) : marges, en-tête, pied et filigrane lus par l'impression au paramètre daté.
  brancherPapier(magasin);
  // LE RÉFÉRENTIEL DE NUMÉROTATION (lot 2) : les versions de séries du magasin s'appliquent à toutes les pièces, puis suivent chaque écriture de la collection.
  brancherNumerotation(magasin);
  // LES LISTES DE RÉFÉRENCE (lot « listes ») : les listes de libellés métier se lisent au registre des paramètres (versions datées, famille R), jamais d'une constante ;
  // sans fiche (poste jamais semé), la liste d'attente de la définition.
  ListesReference.brancher(() => magasin.collection(parCollectionParametres).toutes, horloge: () => magasin.horloge());
  // Les éléments de référence enrichissables (allergies, antécédents, natures de visite) : la collection complète la liste d'attente des paramètres.
  ElementsReference.brancher(() => magasin.collection(colElementsReference).toutes);
  for (final probleme in persistance.problemes) {
    debugPrint(probleme);
  }
  AppLifecycleListener(onStateChange: (e) {
    if (e != AppLifecycleState.resumed) magasin.ecrireMaintenant();
  });
  // E1559 : les prescriptions que les téléphones des soignants envoient par la mère sont TRANSCRITES ici (ordonnance, facture de la caisse, files
  // d'aval) par le moteur de la fiche de consultation ; une pièce non transcriptible est refusée en le disant.
  if (connexionExigee != 'non' && assistantInstallation != 'non' && motDePasseDemo.isEmpty) {
    // Poste neuf : l'assistant propose « Première installation » ou « Rejoindre une clinique ». L'état d'installation vit dans les paramètres du poste.
    final installation = ServiceInstallation.de(magasin);
    await installation.attacher(stockage, await activation.parametres());
    // MÈRE : ses configurations et ses comptes partent vers le relais et les fileuls par le journal. FILEUL RATTACHÉ : il les reprend.
    PublicateurConfiguration? publicateur;
    NotificationsAppairage? notificationsAppairage;
    // LES AGENTS DE L'INSTALLATION (03/12/2026) : semés par la mère ACTIVÉE (demarrerPublication) ET par le poste INSTALLÉ COMME MÈRE (port du service écrit par l'installateur) qui n'est pas encore
    // activé ni rattaché : jusqu'ici la graine n'attendait que l'activation par le relais, un poste neuf, activation reportée, restait sans agents ni comptes. Un fileul rattaché ne sème jamais.
    void semerAgentsInstallation({bool mere = false}) {
      final n = GraineAgentsPoste.auDemarrage(magasin,
          dossierExecutable: File(Platform.resolvedExecutable).parent.path,
          mere: mere || params.mode == ModePoste.mere,
          rattache: params.rejoint && params.mode != ModePoste.mere,
          installeCommeMere: ConfigCliniquePoste.valeur.value.installeCommeMere);
      if (n > 0) unawaited(magasin.ecrireMaintenant());
    }
    // L'ASSISTANT D'ABORD (05/12/2026) : un poste neuf qui n'a pas encore fait sa « Première installation » ne reçoit PAS les agents, sans quoi ses comptes l'empêcheraient de proposer
    // « Première installation » et « Rejoindre une clinique ». La graine est posée dès que le premier compte existe (l'assistant est alors en cours), une seule fois.
    if (params.mode != ModePoste.mere) {
      var agentsSemes = false;
      void semerApresPremiereInstallation() {
        if (agentsSemes || installation.etat.phase == PhaseInstallation.nonInstalle) return;
        agentsSemes = true;
        semerAgentsInstallation();
      }

      semerApresPremiereInstallation();
      installation.addListener(semerApresPremiereInstallation);
    }
    void demarrerPublication() {
      // Lot L0 : la MÈRE sème le défaut (version 0) de chaque paramètre déclaré, une seule fois ; les fileuls reçoivent ces fiches par le journal. Le semis part
      // ensuite avec le reste de la configuration, chiffré vers le relais.
      final parametresMere = serviceParametres(magasin, auteur: () => 'Poste mère')..semerDefauts();
      // GRAINE DATÉE DES BORNES VITALES (Direction, 08/12/2026) : une base semée VIDE reçoit les valeurs proposées (version du 08/12/2026, à valider par le médecin chef) ;
      // une valeur déjà réglée par la clinique n'est jamais réécrite.
      patSemerBornesVitalesProposees(parametresMere);
      // LES CERTIFICATS ADOPTÉS D'OFFICE (décision du 10/12/2026) : au premier démarrage de la mère, puis à chaque démarrage tant qu'un type de pièce n'a pas de texte, les modèles
      // proposés sont adoptés pour les types sans texte (« à valider par le Directeur Médical ») ; les fileuls les reçoivent par la synchronisation, sans doublon.
      CertificatsPoste.adopterModelesProposes(magasin);
      // GRAINE DE L'INSTALLATION (25/11/2026, image 184) : les coordonnées de l'éditeur posées par l'installateur (`donnees-editeur.json`, à côté de l'exécutable) deviennent des
      // réglages datés, modifiables ; une clé déjà réglée n'est jamais réécrite. Sans le fichier, rien : l'écran dit « À saisir ».
      GraineEditeurPoste.appliquer(magasin, dossierExecutable: File(Platform.resolvedExecutable).parent.path);
      // LES AGENTS posés par l'installateur (`donnees-agents.json`, fichier privé hors dépôt) : écrits une seule fois, comme des agents et des comptes créés à l'écran.
      semerAgentsInstallation(mere: true);
      // Les décisions de droits que les fileuls habilités ont envoyées : la mère les juge sur SA matrice en force, les applique, les journalise, et la fiche `rbac` repart
      // vers tous les postes avec le reste de la configuration.
      ServiceDroits.de(magasin).demarrerMere(peutEditerEnForce: matriceVive.peutEditer);
      // Lot IMP-C : les DEMANDES D'IMPORT que les fileuls ont déposées. La mère reste la seule autorité : elle rejoue l'analyse sous le rôle de l'auteur avec SA matrice en force,
      // applique ou refuse en nommant, journalise (RG-12) et écrit le verdict sur la même fiche, qui revient au fileul par le pont d'activité.
      ServiceDemandesImport.de(magasin)
        ..etiquette = 'M'
        ..demarrerMere(matrice: () => matriceVive.matrice);
      // Lot TAR : les DEMANDES DE PRIX que les fileuls ont déposées (proposition, décision, retrait). La mère les applique sous le rôle de leur auteur avec SA matrice en force
      // (gestes réservés compris) et écrit le verdict sur la même fiche, qui revient au fileul par le pont d'activité. BRANCHÉ ici : un test le prouve contre la vraie mère.
      ApplicateurDemandesTarif.de(magasin)
        ..etiquette = 'M'
        ..matrice = matriceVive
        ..demarrer();
      // CONTINUITÉ DES VALIDATIONS (15/11/2026) : les validations de référentiels que les validateurs ont DÉPOSÉES depuis un fileul. La mère les applique sous le rôle et le nom de leur auteur,
      // tous les contrôles refaits avec SES données ; personne n'a à s'asseoir devant elle. Le verdict revient au fileul par le pont d'activité.
      ServiceValidationsDeposees.de(magasin)
        ..etiquette = 'M'
        // Un dépôt de circuit d'achat se rejoue sous le rôle de son auteur avec SA matrice en force (geste réservé « Valider les achats »).
        ..matrice = (() => matriceVive.matrice)
        ..demarrerMere();
      // CIRCUITS D'ACHAT (16/11/2026) : les tâches du comptable et du gestionnaire de stock, et le verdict à l'auteur, naissent de l'ÉTAT du bon que ce poste détient.
      ServiceCircuitAchats.de(magasin).demarrer();
      // LES CARTES À VÉRIFIER PAR L'ASSURANCE (10/12/2026) : la marque voyage avec la couverture ; ce poste écrit sa propre notification (sans nom), une seule, rejouable.
      AlerteCartesAVerifier.de(magasin).demarrer();
      // « MON SERVICE » SUR LES TÉLÉPHONES DES SOIGNANTS (23/11/2026) : la vue de chaque service est établie ici et remise au service de la mère, qui la livre au seul téléphone de ce service (RG-13), sous le
      // geste réservé, en suivant l'interrupteur de publication.
      ServiceMonServiceMere(magasin: magasin, envoyer: envoyerVersMereLocale(port: PortMerePoste.port, admin: secretAdminMere)).demarrer();
      // INSTANTANÉ DATÉ DU STOCK (AC, 23/11/2026) : le lot du soir de la mère fige le stock par article et par lot ; les fileuls reçoivent l'instantané, aucun ne le lance.
      ServiceInstantanesStock.de(magasin).demarrer();
      // AI (16/11/2026) : une décision reçue et non appliquée au-delà du délai réglé s'alerte (validateur concerné et administrateur), sans rien bloquer.
      AlerteDecisionsMere.de(magasin)
        ..matrice = (() => matriceVive.matrice)
        ..demarrer();
      // APPAIRAGE (24/11/2026) : chaque événement du journal d'appairage de la mère devient une entrée d'audit et une notification à la cloche des rôles qui gèrent l'appairage.
      final consoleAppairage = ClientMere(base: Uri.parse(PortMerePoste.adresseLocale), secretAdmin: secretAdminMere);
      notificationsAppairage ??= NotificationsAppairage(
          magasin: magasin,
          lireJournal: (depuis) async => [
                for (final e in ((await consoleAppairage.brut('GET', '/admin/appairage/journal?depuis=$depuis'))['evenements'] as List? ?? const [])) (e as Map).cast<String, Object?>()
              ],
          estArchive: (r) => matriceVive.matrice.estArchive(r),
          libelleProfil: (p) => matriceVive.matrice.libelle(p) ?? p)
        ..demarrer();
      // DEMANDES D'ACCÈS EN ATTENTE (24/11/2026) : le nombre nourrit le bouton de la barre et l'alerte de rappel (réservés au geste « Gérer l'appairage »).
      SuiviDemandesAcces.de(magasin)
        ..compter = (() async => [
              for (final d in ((await consoleAppairage.brut('GET', '/admin/acces/demandes'))['demandes'] as List? ?? const []))
                if ((d as Map)['etat'] == daEtatEnAttente) d
            ].length)
        ..demarrer();
      publicateur ??= PublicateurConfiguration(
          magasin, publierVersMereLocale(port: PortMerePoste.port, admin: secretAdminMere))
        ..demarrer();
    }
    // L'ACTIVITÉ et les mots de passe voyagent dans les deux sens (pont magasin / journal, E2130 à E2134).
    PontActivite? pontMere, pontFileul;
    void demarrerPontMere() {
      final transport = TransportMereLocale(port: PortMerePoste.port, admin: secretAdminMere);
      // La mère prend ses numéros de dossier dans le même carnet que les fileuls (RG-01).
      PlagesCodes.de(magasin).obtenir = (taille, minimum, annee) => transport.plage(taille, minimum, annee: annee);
      PlagesNumeros.de(magasin).obtenir = (nom, taille, minimum, {annee}) => transport.plage(taille, minimum, nom: nom, annee: annee);
      ReservationStock.de(magasin)
        ..actif = true
        ..installer(magasin);
      unawaited(PlagesCodes.de(magasin).recharger());
      pontMere ??= PontActivite(magasin, transport, etiquette: 'M', surveillerLesAutres: true, gardeEntrante: (c, f) => miseDeCotePieceFileul(magasin, c, f))..demarrer();
    }
    PontActivite creerPontFileul() => PontActivite(
        magasin,
        TransportFileul(
            lire: moteur.liste,
            ecrireFiche: (c, f, {required existe, required champs}) => moteur.ecrire(c, f, existe: existe, champs: champs),
            restaurerFiche: moteur.restaurer),
        enLectureSeule: collectionsDeLaMereSeule,
        reservesAuMere: true,
        liaison: () async {
          final i = await moteur.instantane();
          return !i.horsLigne && !i.suspendu;
        },
        etiquette: moteur.uuid.replaceAll('-', '').substring(0, 6))
      ..demarrer();
    void demarrerPontFileul() {
      PlagesCodes.de(magasin).obtenir = (taille, minimum, annee) => moteur.demanderPlage(taille: taille, minimum: minimum, annee: annee);
      PlagesNumeros.de(magasin).obtenir = (nom, taille, minimum, {annee}) => moteur.demanderPlage(taille: taille, minimum: minimum, nom: nom, annee: annee);
      // LES REGISTRES HORS LIGNE (10/12/2026) : le moteur dit si la mère est jointe ; les plages de secours des registres se rechargent tant qu'elle l'est.
      RegistresPoste.enLigne = () => !moteur.horsLigneMaintenant;
      unawaited(RegistresPoste.rechargerSecours(magasin, DateTime.now()));
      Timer.periodic(const Duration(minutes: 1), (_) => unawaited(RegistresPoste.rechargerSecours(magasin, DateTime.now())));
      // Lot IMP-C : le verdict de la mère sur une demande d'import revient ici ; l'écriture locale du fileul est alors réglée (archivée si retenue, marquée « non retenue » sinon).
      ServiceDemandesImport.de(magasin)
        ..etiquette = moteur.uuid.replaceAll('-', '').substring(0, 6)
        ..demarrerFileul();
      // AI (16/11/2026) : une décision déposée ici et que la mère n'a pas appliquée au-delà du délai réglé (4 h semées) s'alerte au validateur et à l'administrateur, sans rien bloquer.
      AlerteDecisionsMere.de(magasin)
        ..matrice = (() => matriceVive.matrice)
        ..demarrer();
      // Le verdict de la mère sur une validation déposée revient ici : une notification dit à l'auteur ce qui a été appliqué, sans effet ou refusé.
      ServiceValidationsDeposees.de(magasin)
        ..etiquette = moteur.uuid.replaceAll('-', '').substring(0, 6)
        ..matrice = (() => matriceVive.matrice)
        ..demarrerFileul();
      ServiceCircuitAchats.de(magasin).demarrer();
      // LES CARTES À VÉRIFIER PAR L'ASSURANCE (10/12/2026) : chaque fileul écrit sa notification à partir des couvertures synchronisées.
      AlerteCartesAVerifier.de(magasin).demarrer();
      ReservationStock.de(magasin)
        ..actif = true
        ..installer(magasin);
      unawaited(PlagesCodes.de(magasin).recharger());
      pontFileul ??= creerPontFileul();
    }
    ApplicateurConfiguration? applicateur;
    void demarrerApplication() => applicateur ??= ApplicateurConfiguration(magasin, moteur.liste)..demarrer();
    void demarrerApplicationEtPont() {
      demarrerApplication();
      demarrerPontFileul();
    }
    installation.activerMere = ({required relais, required secretMere, required cleClinique, nomPoste, remplacer = false, confirmation}) async {
      await controleur.activer(relais: relais, secretMere: secretMere, cleClinique: cleClinique, nomPoste: nomPoste, remplacer: remplacer, confirmation: confirmation);
      demarrerPublication();
      demarrerPontMere();
      // L'adresse du relais saisie à l'activation de la mère devient celle de la configuration de la clinique : la mère la publie aux postes qu'elle appaire.
      await ConfigCliniquePoste.completer(ConfigClinique.depuisJson({'relais': relais}));
    };
    // La détection de l'étape « appairages » : combien d'appareils la mère connaît (sa console, sur le port local de son service).
    final consoleMere = ClientMere(base: Uri.parse(PortMerePoste.adresseLocale), secretAdmin: secretAdminMere);
    // Seuls les appareils réellement appairés (code saisi, non révoqués) comptent ; un code émis et pas encore saisi n'est pas un appareil : il se compte à part.
    installation.compterAppareils = () async => (await consoleMere.etat()).appareils.where((a) => !a.revoque).length;
    installation.compterCodesEnAttente = () async => (await consoleMere.etat()).codes.where((c) => !c.annule).length;
    installation.rattacherMoteur = ({required adresse, required code}) => moteur.rattacher(adresse, code);

    // Lot F (ADR-0010) : un poste hors du bâtiment rejoint la clinique par le relais seul (adresse du relais, code et clé d'appairage).
    installation.rattacherParRelaisMoteur = ({required adresse, required code, required cle}) => moteur.rattacherParRelais(adresse, code, cle);

    // LA DEMANDE D'ACCÈS (Direction, 24/11/2026) : un poste non rattaché peut demander l'accès ; sa demande (jamais un mot de passe) vit dans son dossier de données jusqu'au rattachement.
    ServiceDemandeAcces.de(magasin)
      ..stockage = StockageDemandeFichier('$dossierDonnees/demande-acces.json')
      ..uuidPoste = (() => moteur.uuid)
      ..nomPoste = Platform.localHostname;
    await ServiceDemandeAcces.de(magasin).charger();
    // À la mère : les rôles proposés aux demandes sont ceux de la matrice EN FORCE (archivages compris), jamais une liste écrite.
    DemandesAccesMere.rolesDuPoste = () => [
          for (final r in matriceVive.matrice.rolesBruts) {...r, if (matriceVive.matrice.estArchive('${r['id']}')) 'archive': true}
        ];
    installation.lireProfilPoste = () => moteur.profilPoste;
    installation.lireUtilisateurPoste = () => moteur.utilisateurPoste;
    installation.lireCodePremiereConnexion = () => moteur.codePremiereConnexion;
    // Le profil du poste (rôle fixé par le code d'appairage de la mère) borne les écrans ouverts ; l'utilisateur attribué est le seul à ouvrir une session : relus à chaque démarrage.
    ProfilPosteCourant.valeur.value = params.rejoint && params.profilPoste.isNotEmpty ? params.profilPoste : null;
    UtilisateurPosteCourant.valeur.value = params.rejoint && params.utilisateurPoste.isNotEmpty ? params.utilisateurPoste : null;
    // Un poste ATTRIBUÉ ne garde que le compte de son utilisateur (Direction, 24/11/2026) : un poste mis à jour retire, dès le démarrage, les comptes d'autres utilisateurs qu'il détenait.
    ServiceIdentifiants.de(magasin).retirerComptesEtrangers(UtilisateurPosteCourant.valeur.value);
    // L'ATTRIBUTION modifiée à la console de la mère (profil daté, utilisateur) arrive par la synchronisation : relue toutes les 10 secondes dans le moteur, appliquée si elle change.
    if (params.mode != ModePoste.mere) {
      Timer.periodic(const Duration(seconds: 10), (_) {
        if (!installation.rattache || !moteur.appaire) return;
        unawaited(installation.appliquerAttribution(profil: moteur.profilPoste ?? '', utilisateur: moteur.utilisateurPoste ?? ''));
        ServiceIdentifiants.de(magasin).retirerComptesEtrangers(UtilisateurPosteCourant.valeur.value);
        // RÉATTRIBUTION (24/11/2026) : l'empreinte du code de première connexion du nouvel utilisateur, reçue de la mère.
        installation.appliquerCodePremiereConnexion();
      });
    }
    installation.surRattache = (adresse) {
      demarrerApplicationEtPont();
      // La mère publie l'adresse de son relais et son empreinte : le poste rattaché les range dans sa configuration de clinique (par le relais seul, l'adresse est celle du relais).
      unawaited(ConfigCliniquePoste.apprendreDe(adresse, parRelais: installation.parametres?.adresseMere != adresse));
    };
    if (params.mode == ModePoste.mere) {
      demarrerPublication();
      demarrerPontMere();
    }
    if (installation.rattache) demarrerApplicationEtPont();
  } else if (connexionExigee != 'non') {
    final ident = ServiceIdentifiants.de(magasin);
    final maintenant = DateTime.now();
    if (motDePasseDemo.isEmpty) {
      ServiceIdentifiants.provisoireAffiche =
          await ident.amorcerAdministrateur(maintenant: maintenant);
    } else {
      for (final u in magasin.collection('utilisateurs').toutes) {
        if ('${u['statut'] ?? 'actif'}' != 'actif') continue;
        await ident.definir('${u['id'] ?? u['identifiant']}', motDePasseDemo,
            par: 'Mise en service (démonstration)',
            doitChanger: true,
            maintenant: maintenant);
      }
    }
  }
  ServiceTranscriptionMobile(magasin: magasin, source: moteur.pieces).demarrer();
  // LES SCANS : la mère range les fichiers (taille maximale lue au réglage de la clinique), un fileul les dépose et les lit chez elle par le canal scellé.
  configMere.tailleMaxFichier = () => ServiceFichiers.de(magasin).tailleMax();
  final consoleScans = ClientMere(base: Uri.parse(PortMerePoste.adresseLocale), secretAdmin: secretAdminMere);
  brancherFichiers(
      magasin: magasin,
      estMere: () => controleur.config.estMere,
      clientMere: consoleScans,
      clientFileul: (famille) {
        String cle = '';
        try {
          cle = ConfigPairPoste.lire(dossierDonnees)?.cleHex ?? '';
        } on FormatException {/* clé illisible : refus nommé CLE_ABSENTE à l'usage */}
        return moteur.clientFichiers(famille, cleClinique: cle);
      });
  // Lot BAK (ADR-0008) : la copie chiffrée hors site (relais web ou dossier distant). Le réglage est un paramètre de clinique en base (désactivée par défaut) ; l'état et les gestes passent par le
  // service de la mère de cette machine (un fileul n'en a pas : il lit le réglage, sans commande).
  HorsSitePoste(magasin,
          estFileul: () => params.rejoint && params.mode != ModePoste.mere,
          estMere: () => controleur.config.estMere,
          source: SourceHorsSiteHttp(base: Uri.parse(PortMerePoste.adresseLocale), admin: secretAdminMere))
      .installer();
  // S (23/11/2026) : la mère surveille l'état de la copie ; une destination qui disparaît s'alerte au centre de notifications (administrateur et DAF), sans attendre l'ouverture de l'écran.
  HorsSitePoste.de(magasin)?.demarrerSurveillance();
  // L'EXPORT COMPLET PORTABLE, SON RÉIMPORT, LA PRÉPARATION D'UNE MISE À JOUR ET LA RESTAURATION DE LA CLÉ (décision 12, 17/11/2026). Les droits sont des gestes réservés de la fiche de rôle,
  // lus À CHAQUE appel ; la clé de la clinique est celle de la mère en marche, sinon celle du `pair.json` du poste ; elle ne sort jamais de ces services.
  Mere? mereEnMarche() => activation.service is ServiceMereLocal ? (activation.service as ServiceMereLocal).mere : null;
  String roleDuPoste() => controleur.config.estMere ? epRoleMere : epRoleFileul;
  bool peutGeste(String geste) {
    final role = magasin.acteur?.role ?? '';
    return role.isNotEmpty &&
        DroitsGestes(fiches: magasin.collection('rbac').actives, estArchive: matriceVive.matrice.estArchive, ecranActif: matriceVive.matrice.ecranActif).peut(role, geste);
  }

  Future<List<int>?> cleCliniqueDuPoste() async {
    final m = mereEnMarche();
    if (m != null) return base64.decode(m.pont.cleBase64);
    try {
      return cleLireTexte('${ConfigPairPoste.lireBrut(dossierDonnees)['cle'] ?? ''}');
    } catch (_) {
      return null;
    }
  }

  int maxHeuresMaj() {
    final v = serviceParametres(magasin, auteur: () => magasin.utilisateur, horloge: () => magasin.horloge()).valeur(cleMajSauvegardeMaxHeures, parametreDateIso(magasin.horloge()));
    return seuilEntierDe(cleMajSauvegardeMaxHeures, v);
  }

  int validiteMaj() {
    final v = serviceParametres(magasin, auteur: () => magasin.utilisateur, horloge: () => magasin.horloge()).valeur(cleMajValiditeAutorisationHeures, parametreDateIso(magasin.horloge()));
    return seuilEntierDe(cleMajValiditeAutorisationHeures, v);
  }

  const versionLogiciel = String.fromEnvironment('SIGH_VERSION', defaultValue: '0.1.0');
  final basePortable = ServiceBasePortable(
      magasin: magasin,
      dossierDonnees: dossierDonnees,
      role: roleDuPoste,
      cleClinique: cleCliniqueDuPoste,
      peut: peutGeste,
      rattache: () => !controleur.config.estMere && params.rejoint,
      moteur: moteur,
      mere: mereEnMarche,
      cleStockage: cle,
      configMere: (db, b64) => ConfigMere(
          port: 0, dbChemin: db, admin: secretAdminMere, cleStockage: cleSqlite, cleBase64: b64, dossierSauvegardes: '$dossierDonnees/sauvegardes', versionApplication: versionLogiciel),
      maxHeures: maxHeuresMaj,
      version: versionLogiciel)
    ..installer();
  final miseAJour = ServiceMiseAJour(
      magasin: magasin, dossierDonnees: dossierDonnees, base: basePortable, role: roleDuPoste, peut: peutGeste, versionCourante: versionLogiciel, mere: mereEnMarche, maxHeures: maxHeuresMaj, validiteHeures: validiteMaj)
    ..installer();
  // LE PARCOURS GUIDÉ « Mise à jour du logiciel » (BG 1 à 16) : un seul droit, `lancer_mise_a_jour`.
  int retourArriereMinutes() {
    final v = serviceParametres(magasin, auteur: () => magasin.utilisateur, horloge: () => magasin.horloge()).valeur(cleMajRetourArriereMinutes, parametreDateIso(magasin.horloge()));
    return seuilEntierDe(cleMajRetourArriereMinutes, v);
  }

  int arretMaxMinutes() {
    final v = serviceParametres(magasin, auteur: () => magasin.utilisateur, horloge: () => magasin.horloge()).valeur(cleMajArretMaxMinutes, parametreDateIso(magasin.horloge()));
    return seuilEntierDe(cleMajArretMaxMinutes, v);
  }

  ParcoursMiseAJour(
      magasin: magasin,
      dossierDonnees: dossierDonnees,
      base: basePortable,
      prep: miseAJour,
      role: roleDuPoste,
      peut: peutGeste,
      ageMaxHeures: maxHeuresMaj,
      retourArriereMinutes: retourArriereMinutes,
      arretMaxMinutes: arretMaxMinutes)
    .installer();
  ServiceCleClinique(
      magasin: magasin,
      dossierDonnees: dossierDonnees,
      peut: peutGeste,
      empreinteEnService: () async {
        final m = mereEnMarche();
        return m == null ? null : cleEmpreinte(base64.decode(m.pont.cleBase64));
      })
    .installer();
  // LA LECTURE OCR DES SCANS (lots OCR-prep et OCR-C) : AUCUN moteur n'est branché ici (aucun n'est choisi : décision de la Direction après un essai sur trois vrais scans). Le service dit
  // « aucun moteur d'OCR installé sur ce poste » ; le réglage se décide à la mère et descend aux fileuls ; la file reste locale. Un moteur s'enregistre par `ocr.enregistrer(...)`.
  // Le RENDU DES PAGES D'UN PDF SCANNÉ (10/12/2026) : PDFium, embarqué (paquet `printing`), hors ligne ; sans lui, un PDF scanné était refusé (`RENDU_PAGES_ABSENT`).
  final ocr = OcrPoste(magasin, estMere: () => controleur.config.estMere, rendeur: RendeurPagesPdfium())
    ..accesCourant = () {
      final role = magasin.acteur?.role ?? '';
      return role.isEmpty ? null : AccesSensible.depuis(role: role, magasin: magasin, donnees: matriceVive.matrice).peut;
    }
    ..installer();
  // Moteur LOCAL : TESSERACT, embarqué par l'installateur sous `{app}\ocr\` (décision T du 23/11/2026). Détecté sans bloquer le démarrage ; présent, la lecture est active d'office.
  unawaited(ocr.detecterTesseract());
  if (ocr.pret) {
    ocr.reprendre();
    ocr.balayer();
    ocr.demarrer();
  }
  if (params.mode == ModePoste.mere) {
    unawaited(() async {
      final probleme = await appliquerDossierRegle(magasin, consoleScans);
      if (probleme != null) debugPrint(probleme);
      final versDocuments = choixScans.aMigrerVers;
      if (versDocuments != null) {
        final echec = await migrerScansVersDocuments(magasin, consoleScans, ancien: choixScans.demarrage, nouveau: versDocuments);
        if (echec != null) debugPrint(echec);
      }
      // Les documents patient encore en base64 sont rangés chez la mère, l'empreinte relue AVANT retrait (idempotent).
      try {
        final svc = ServiceFichiers.de(magasin);
        if (svc.enBase64() > 0) await svc.migrerBase64();
      } catch (e) {
        debugPrint('migration des scans : $e');
      }
    }());
  }
  final session = sessionDemarrage();
  // RÉATTRIBUTION DU POSTE (Direction, 24/11/2026) : la session ouverte par l'ANCIEN utilisateur se ferme au changement d'attribution, avec un message clair à l'écran de connexion.
  ServiceInstallation.de(magasin).surReattribution = (ancien, nouveau) {
    final s = session;
    final compte = s?.compte;
    if (s == null || compte == null) return;
    final login = '${magasin.collection('utilisateurs').parId(nouveau)?['identifiant'] ?? ''}';
    if (compte.identifiant != login) s.fermerParReattribution();
  };
  // MODE PAIR (ADR-0006) : seulement si `pair.json` l'active. Les écritures du poste passent par le moteur pair, le relais ne voit que des enveloppes chiffrées.
  MoteurPair? moteurPair;
  EtatPairPoste.dossier = dossierDonnees;
  EtatSmtpPoste.dossier = dossierDonnees;
  EtatEmecefPoste.dossier = dossierDonnees;
  EtatSmtpPoste.file?.demarrer(); // file d'envoi des courriels : reprise des messages interrompus, puis un essai toutes les 30 s
  // CONTACT DE L'ÉDITEUR PAR LE RELAIS (11/12/2026) : la mère reçoit la demande (le poste de la mère par son secret d'administration, un fileul par son moteur) et la remet au relais.
  EtatContactEditeur.dossier = dossierDonnees;
  EtatContactEditeur.transport = (contact) async {
    if (controleur.config.estMere) {
      try {
        return (200, await consoleScans.brut('POST', '/admin/contact-editeur', {'contact': contact}));
      } on ErreurMere catch (e) {
        return (e.statut, <String, Object?>{'code': e.code, 'motif': e.motif, 'geste': e.geste});
      } catch (e) {
        return (503, <String, Object?>{'code': 'mere_injoignable', 'motif': 'Le service de la mère ne répond pas : $e.'});
      }
    }
    return moteur.envoyerContactEditeur(contact);
  };
  EtatContactEditeur.file?.demarrer(); // file des demandes à l'éditeur : reprise, puis un essai toutes les 30 s (hors ligne, elles attendent)
  try {
    final cp = ConfigPairPoste.lire(dossierDonnees);
    if (cp != null) {
      // Les droits de l'échange viennent de la MATRICE RBAC engendrée (la même que celle de la navigation), plus de la table du banc.
      moteurPair = MoteurPair.creer(
          magasin: magasin,
          dbChemin: '$dossierDonnees/pair.db',
          relais: cp.relais,
          cleHex: cp.cleHex,
          nom: cp.nom,
          droits: droitsDepuisMatrice(peutEditer: matriceVive.peutEditer, peutAnnuler: matriceVive.peutAnnuler, peutGeste: gestePair));
      if (!moteurPair.appaire && cp.code != null) {
        try {
          await moteurPair.appairer(cp.code!);
          // Le code est à usage unique : consommé, il ne reste pas sur le disque.
          ConfigPairPoste.ecrire(dossierDonnees, code: '');
        } catch (e) {
          debugPrint('mode pair : $e');
        }
      }
      moteurPair
        ..demarrer()
        ..pont(role: () => session?.role ?? roleDev).demarrer();
      final etatPair = ValueNotifier<InstantanePair>(InstantanePair.depuis(moteurPair.etat()));
      EtatPairPoste.source = etatPair;
      EtatPairPoste.jeton = () => moteurPair?.jeton;
      final suivi = moteurPair;
      Timer.periodic(const Duration(seconds: 2), (_) => etatPair.value = InstantanePair.depuis(suivi.etat()));
    }
  } on FormatException catch (e) {
    debugPrint('mode pair non démarré : ${e.message}');
  }
  final apresPremiereImage = pleinEcranApresPremiereImage;
  if (apresPremiereImage != null) unawaited(WidgetsBinding.instance.waitUntilFirstFrameRasterized.then((_) => apresPremiereImage()));
  runApp(SighPoste(
      controleur: controleur,
      donnees: navigation,
      magasin: magasin,
      session: session,
      ouvrirTrancher: moteurPair == null
          ? null
          : (context) => ouvrirModaleTrancher(context, magasin: magasin, moteur: moteurPair!, role: session?.role ?? roleDev),
      fenetre: fenetre,
      liaisonSync: liaisonSyncDuPoste(moteur)));
}

/// LA LIAISON QUE LA BARRE SUPÉRIEURE JUGE (24/11/2026), choisie selon ce que le poste EST :
///  - la MÈRE : sa liaison au relais, lue à son propre service local (pas de moteur de fileul : elle n'est appairée à personne, il disait « Hors ligne » à tort) ;
///  - un FILEUL appairé : sa liaison à la mère ; un poste jamais appairé : « Autonome ».
/// Chaque liaison naît à la demande (une seule fois) : un poste mère ne sonde pas un moteur de fileul, et inversement.
LiaisonSynchro Function(bool estMere) liaisonSyncDuPoste(MoteurFileul moteur) {
  LiaisonSynchro? fileul, mere;
  return (estMere) {
    if (estMere) {
      if (mere != null) return mere!;
      final client = ClientMere(base: Uri.parse(adresseMere), secretAdmin: secretAdminMere);
      final source = SourceSyncPeriodique(lire: () => lireLiaisonMere(client), intervalle: const Duration(seconds: 3));
      return mere = LiaisonSynchro(etat: source, actions: ActionsSynchroMere(client, source));
    }
    if (fileul != null) return fileul!;
    final source = moteur.source();
    return fileul = LiaisonSynchro(etat: source, actions: moteur.actions(source));
  };
}

class SighPoste extends StatelessWidget {
  const SighPoste(
      {super.key,
      required this.donnees,
      this.config,
      this.controleur,
      this.client,
      this.etatSync,
      this.liaisonSync,
      this.ouvrirTrancher,
      this.magasin,
      this.horloge,
      this.ecranInitial,
      this.session,
      this.fenetre,
      this.parametres = const {}});

  /// La fenêtre du poste (plein écran) ; absente = la fenêtre réelle.
  final FenetrePoste? fenetre;

  /// Session du poste (connexion, verrou d'inactivité) ; absente = l'agent est réputé connecté sous le rôle de la configuration.
  final SessionPoste? session;

  /// Paramètres de l'adresse d'un écran autonome (`jeton` de la page publique d'enquête).
  final Map<String, String> parametres;

  /// Données de navigation engendrées (manifeste, droits, parité).
  final DonneesNavigation donnees;

  /// Injectables pour les tests. `controleur` : mode vivant (production). `config` : mode figé (tests de la coque).
  final ConfigPoste? config;
  final ControleurPoste? controleur;
  final ClientMere? client;
  final SourceEtatSync? etatSync;

  /// La liaison du poste (état et gestes de la barre supérieure) selon son rôle : mère (relais), fileul (mère) ou autonome. `etatSync` (essais) l'emporte quand il est donné.
  final LiaisonSynchro Function(bool estMere)? liaisonSync;

  /// Ouvre la modale « Conflits à trancher » (présente seulement si le mode pair est actif).
  final Future<void> Function(BuildContext)? ouvrirTrancher;
  final String? ecranInitial;

  /// Données des écrans portés (jeu de démonstration ; la base locale viendra derrière la même interface).
  final Magasin? magasin;
  final DateTime Function()? horloge;

  @override
  Widget build(BuildContext context) {
    final ecoute = controleur;
    return MaterialApp(
      title: IdentiteClinique.logiciel,
      debugShowCheckedModeBanner: false,
      theme: ThemeSigh.clair(),
      // Le verrouillage retire aussi les menus et calendriers ouverts : l'observateur tient la pile des routes (voir `SuiviModales`).
      navigatorObservers: SuiviModales.observateurs,
      // Français : sélecteurs de date et d'heure (« Choisir une date », saisie jj/mm/aaaa). Aucun format de nombre de l'application n'en dépend (pas d'intl dans lib/).
      locale: const Locale('fr', 'FR'),
      supportedLocales: const [Locale('fr', 'FR')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      // L'AFFICHAGE DE CE POSTE (zoom, contraste renforcé ; Direction, 01/12/2026) : appliqué à toute l'application, modales comprises.
      builder: (context, child) => AffichageApplique(affichage: AffichagePoste.de(magasin), child: child ?? const SizedBox.shrink()),
      home: ecoute == null
          ? _coque(
              config ??
                  ConfigPoste(
                      mode: client != null
                          ? ModePoste.mere
                          : ConfigPoste.modeDepuis(modeAmorcage)),
              null)
          : ListenableBuilder(
              listenable: ecoute,
              builder: (_, __) => _coque(ecoute.config, ecoute)),
    );
  }

  Widget _coque(ConfigPoste cfg, ControleurPoste? ctl) {
    final cl = cfg.estMere
        ? (client ??
            ClientMere(base: Uri.parse(adresseMere), secretAdmin: secretAdminMere))
        : null;
    final liaison = etatSync == null ? liaisonSync?.call(cfg.estMere) : null;
    final SourceEtatSync source = etatSync ?? liaison?.etat ?? ValueNotifier(const EtatSync(niveau: NiveauSync.horsLigne));
    return CoquePoste(
      key: ValueKey(cfg.mode),
      config: cfg,
      donnees: donnees,
      ecranInitial: ecranInitial,
      session: session,
      fenetre: fenetre,
      parametres: parametres,
      ouvrirTrancher: ouvrirTrancher,
      ecrans: ecransPortes(controleur: ctl, client: cl, etatSync: source),
      magasin: magasin,
      horloge: horloge,
      etatSync: source,
      actionsSync: liaison?.actions,
    );
  }
}
