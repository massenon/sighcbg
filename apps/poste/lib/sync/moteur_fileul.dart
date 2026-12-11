import 'dart:async';

import 'package:sigh_sync/sigh_sync.dart';

import 'etat_sync.dart';
import 'liaison_sync.dart';
import 'source_pieces_fileul.dart';
import 'synchro_fileul.dart';
import 'source_sync.dart';
import 'transcription_mobile.dart';

/// Le moteur de synchronisation d'un poste FILEUL embarqué dans l'application (même code que le banc d'essai :
/// `packages/sync_dart`). Il lit/écrit sa base locale, parle à la mère en HTTP et rattrape seul après une coupure.
/// L'interface n'en connaît que ces trois gestes : appairer, lire l'état, s'arrêter.
class MoteurFileul {
  MoteurFileul._(this._fileul);
  final Fileul _fileul;

  /// `dbChemin` = fichier SQLite du poste (`:memory:` en test). `mere` = adresse de la mère, ex. `http://192.168.1.10:9000`.
  static MoteurFileul creer(
      {required String dbChemin, required String mere, String nom = 'poste', String cleStockage = ''}) {
    final f =
        Fileul(ConfigFileul(port: 0, mere: mere, dbChemin: dbChemin, nom: nom, cleStockage: cleStockage));
    return MoteurFileul._(f);
  }

  /// Lance la boucle de synchronisation (sans serveur de commande : l'application n'expose aucun port).
  void demarrer() => unawaited(_fileul.boucle());

  String get uuid => _fileul.uuid;

  /// La clé de la clinique remise par la mère dans le canal local chiffré (10/12/2026) : 64 caractères hexadécimaux, `''` tant qu'elle n'est pas reçue.
  String get cleCliniqueRecue => _fileul.cleCliniqueRecue;

  /// Le moteur se sait-il coupé de sa mère EN CE MOMENT (dernier tour en échec) ? Lu sans attendre (numérotation des registres hors ligne, 10/12/2026).
  bool get horsLigneMaintenant => _fileul.etat.horsLigne;

  /// Le FORMAT des données que ce poste déclare à la mère (en-tête `X-Sigh-Schema`, BG 2 et BG 5) : celui de son magasin, explicitement migré. Par défaut, celui du logiciel.
  set schemaDonnees(int Function()? f) => _fileul.schemaDonnees = f;

  /// L'écart de version que la mère a REFUSÉ (erreur 426 nommée : `code`, `motif`, `geste`), ou `null`. La file des saisies est gardée.
  Map<String, Object?>? get ecartVersion => _fileul.etat.ecartVersion;

  /// Appelé quand la mère annonce qu'elle a SUPPRIMÉ PHYSIQUEMENT son jeu de test (changement d'époque dû à cette suppression) : le poste purge alors l'activité de son magasin.
  set surSuppressionPhysique(void Function(int epoch)? f) => _fileul.surSuppressionPhysique = f;

  /// L'état que ce poste est seul à détenir (file des saisies non confirmées, plages, baux, étiquette) : ce qui voyage dans l'export portable d'un fileul.
  Map<String, Object?> etatPortable() => _fileul.etatPortable();

  /// Reprend l'état d'un poste exporté (poste NEUF seulement) : refus nommé sinon.
  Map<String, Object?> reprendreEtat(Map<String, Object?> etat) => _fileul.reprendreEtat(etat);

  /// Le nombre de saisies en attente de la mère, et leur liste (sans contenu : collection, fiche, type, heure) : de quoi LISTER ce qu'un import ne doit pas écraser en silence.
  List<Map<String, Object?>> fileEnAttente() => [
        for (final o in (_fileul.etatPortable()['file'] as List)) {'collection': (o as Map)['collection'], 'fiche': o['fiche'], 'type': o['type'], 'hlc': o['hlc']}
      ];

  /// Vrai quand ce poste est NEUF : rien en file, rien de synchronisé.
  bool get estNeuf => (_fileul.etatPortable()['file'] as List).isEmpty && _fileul.base.select('SELECT COUNT(*) AS n FROM confirme').first['n'] == 0;

  /// L'instant du dernier tirage de la mère (curseur > 0) : `true` si ce poste a déjà synchronisé quelque chose.
  /// L'instant du dernier cycle de synchronisation réussi (`null` : jamais).
  DateTime? get dernierSynchro => _fileul.dernierSynchro == null ? null : DateTime.fromMillisecondsSinceEpoch(_fileul.dernierSynchro!, isUtc: true);

  bool get aDejaSynchronise => _fileul.base.metaInt('curseur') > 0;

  /// Rejoue l'état de la mère depuis le début sans toucher à la file ni aux plages (après le remplacement du magasin local) : l'état CONFIRMÉ est vidé, le curseur revient à zéro.
  void resynchroniser() => _fileul.demanderResynchronisation();

  /// Le client des scans de ce poste (dépôt et lecture chez la mère, blocs scellés par la clé de clinique). `cleClinique` : la clé en hexadécimal (64 caractères) ; vide, le
  /// client refuse en le disant (`CLE_ABSENTE`).
  ClientFichiers clientFichiers(String famille, {String? cleClinique}) => _fileul.clientFichiers(famille: famille, cleClinique: cleClinique);

  /// Remet une demande de contact de l'éditeur à la mère (11/12/2026), par le chemin du poste : canal local chiffré, ou boîte chiffrée du relais. Rend (statut, corps) ;
  /// un refus est nommé, jamais levé.
  Future<(int, Map<String, Object?>)> envoyerContactEditeur(Map<String, Object?> contact) =>
      _fileul.envoyerContactEditeur(contact);

  /// La base de synchronisation du poste, vue par la transcription des prescriptions du mobile (E1559).
  SourcePiecesMobile get pieces => SourcePiecesFileul(_fileul);

  /// Rattache ce poste à la mère d'une clinique : redirige le moteur vers [adresse], puis consomme le code d'appairage. Refus nommé (`StateError`) si la mère
  /// refuse (code expiré, déjà utilisé…) ou ne répond pas.
  /// Rend ce que la mère rapporte d'une REPRISE d'identité (`{de, plages, baux}` : le poste remplacé, ce qu'elle a passé au nouveau), ou `null` pour un appairage ordinaire.
  Future<Map<String, Object?>?> rattacher(String adresse, String code) async {
    _fileul.rediriger(adresse);
    return appairer(code);
  }

  /// LOT F (ADR-0010) : rattache ce poste à une clinique PAR LE RELAIS SEUL (poste hors du bâtiment) : adresse du relais, code d'appairage et clé d'appairage montrés par la
  /// console de la mère. Rend `true` si la mère a validé l'appairage, `false` s'il est EN ATTENTE (mère éteinte : il se terminera seul ; un nouvel appel attend de nouveau).
  /// Refus nommé (`StateError` « code — motif ») sinon.
  Future<bool> rattacherParRelais(String adresse, String code, String cle) async {
    final (statut, corps) = await _fileul.commande('POST /appairer-relais', {'adresse': adresse, 'code': code, 'cle': cle}, const {});
    if (statut == 202) return false;
    if (statut >= 400) {
      final c = corps is Map ? corps : const {};
      throw StateError('${c['code'] ?? 'appairage_refuse'}${c['motif'] != null ? ' — ${c['motif']}' : ''}');
    }
    return true;
  }

  /// Les fiches d'une collection telles que la mère les a diffusées (état confirmé du fileul).
  Future<List<PieceSync>> liste(String collection) => pieces.liste(collection);

  /// Écrit une fiche dans le journal du poste (`creer` si la fiche est nouvelle, `modifier` sinon) ; un refus nommé de la file locale lève `StateError`.
  Map<String, Object?> ecrire(String collection, String fiche, {required bool existe, required Map<String, Object?> champs}) {
    final r = _fileul.ecrire({'collection': collection, 'fiche': fiche, 'type': existe ? 'modifier' : 'creer', 'champs': champs});
    if (r['refus'] != null) throw StateError('${r['motif'] ?? r['refus']}');
    return r;
  }

  /// Écrit une opération `restaurer` : remet en activité une fiche que la mère a archivée (RG-14).
  void restaurer(String collection, String fiche) {
    final r = _fileul.ecrire({'collection': collection, 'fiche': fiche, 'type': 'restaurer', 'champs': <String, Object?>{}});
    if (r['refus'] != null) throw StateError('${r['motif'] ?? r['refus']}');
  }

  /// Demande à la mère une PLAGE de numéros de dossier (RG-01) ; rend `(début, fin)`. Refus nommé (`StateError`) si la mère ne répond pas ou refuse. Une plage de
  /// DOSSIERS appartient à une année ([annee] : celle des dossiers à coder, séries annuelles E3830).
  Future<(int, int)> demanderPlage({int taille = 50, int minimum = 0, String nom = 'patients', int? annee}) async {
    final (statut, corps) = await _fileul.commande('POST /plage', {'nom': nom, 'taille': taille, 'minimum': minimum, if (annee != null) 'annee': annee}, const {});
    if (statut >= 400 || corps is! Map) throw StateError('la mère n’a pas alloué de plage (réponse $statut)');
    return ((corps['debut'] as num).toInt(), (corps['fin'] as num).toInt());
  }

  /// Le profil du poste que la mère a fixé par le code d'appairage (identifiant d'un rôle de la matrice) ; `null` : aucun.
  String? get profilPoste => _fileul.profilPoste;

  /// L'utilisateur système que la mère a attribué à ce poste (identifiant de compte), relu à chaque tirage ; `null` : poste partagé.
  String? get utilisateurPoste => _fileul.utilisateurPoste;

  /// L'empreinte du code de première connexion d'une RÉATTRIBUTION du poste (24/11/2026), reçue de la mère ; `null` : aucune.
  Map<String, Object?>? get codePremiereConnexion => _fileul.codePremiereConnexion;

  Future<Map<String, Object?>?> appairer(String code) async {
    final (statut, corps) =
        await _fileul.commande('POST /appairer', {'code': code}, const {});
    if (statut >= 400) {
      final c = corps is Map ? corps : const {};
      throw StateError(
          '${c['code'] ?? 'appairage_refuse'}${c['motif'] != null ? ' — ${c['motif']}' : ''}');
    }
    // Un code de REPRISE est un code d'appairage comme un autre pour le poste : c'est la mère qui sait ce qu'il désigne, et qui le rapporte.
    final r = corps is Map ? corps['reprise'] : null;
    return r is Map ? r.cast<String, Object?>() : null;
  }

  /// Les opérations que la mère a REFUSÉES (code, motif, geste), pour les dire : un refus ne se perd pas en silence.
  Future<List<Map<String, Object?>>> refusees() async {
    final (_, corps) = await _fileul.commande('GET /etat', const {}, const {});
    return [for (final r in ((corps! as Map)['a_traiter'] as List? ?? const [])) (r as Map).cast<String, Object?>()];
  }

  /// Ce que l'écran « Synchronisation » d'un fileul lit (décision U 12) : les compteurs du moteur, rien de calculé.
  Future<InstantaneSynchroFileul> synchro() async {
    final (_, corps) = await _fileul.commande('GET /etat', const {}, const {});
    final j = (corps! as Map).cast<String, Object?>();
    return InstantaneSynchroFileul(
      horsLigne: j['hors_ligne'] == true,
      suspendu: j['suspendu'] == true,
      enAttente: ((j['en_attente'] ?? 0) as num).toInt(),
      refus: [for (final r in (j['a_traiter'] as List? ?? const [])) RefusDeLaMere.depuis((r as Map).cast<String, Object?>())],
      dernierEchange: dernierSynchro,
      tentatives: ((j['tentatives'] ?? 0) as num).toInt(),
      derniereErreur: j['derniere_erreur'] as String?,
      curseur: (j['curseur'] as num?)?.toInt(),
    );
  }

  Future<InstantaneSync> instantane() async {
    final (_, corps) = await _fileul.commande('GET /etat', const {}, const {});
    final j = (corps! as Map).cast<String, Object?>();
    final base = InstantaneSync.depuisEtat(j);
    // Un poste jamais appairé à une mère n'a aucune liaison à juger : « Autonome » (ce n'est pas une panne). La mère elle-même passe ici sans être appairée à quiconque : elle se juge
    // sur sa liaison au relais, par `lireLiaisonMere`, jamais par ce moteur de fileul.
    if (!appaire) return const InstantaneSync(autonome: true, liaison: LiaisonPoste.autonome, detail: 'Ce poste n’est rattaché à aucune mère : il travaille seul. Ce n’est pas une panne.');
    final refus = [for (final r in (j['a_traiter'] as List? ?? const [])) RefusDeLaMere.depuis((r as Map).cast<String, Object?>())];
    final erreur = base.derniereErreur;
    return InstantaneSync(
        horsLigne: base.horsLigne,
        suspendu: base.suspendu,
        enAttente: base.enAttente,
        aTraiter: base.aTraiter,
        tentatives: base.tentatives,
        derniereErreur: erreur,
        liaison: LiaisonPoste.fileul,
        dernierSucces: dernierSynchro,
        chemin: j['chemin'] as String?,
        echecs: [
          if (erreur != null && erreur.isNotEmpty) echecDepuisErreurFileul(erreur),
          // ADR-0010 : le relais de la clinique a changé ; les données de ce poste sont gardées.
          if (j['a_reappairer'] == true)
            const EchecSync(
                code: 'a_reappairer',
                motif: 'Ce poste doit être réappairé : le relais de la clinique a changé. Ses données sont gardées et ses saisies repartiront.',
                geste: 'Demandez un nouveau code à l’administrateur (il se relie aussi seul s’il joint la mère en réseau local)'),
          for (final r in refus) EchecSync(code: r.code, motif: r.motif.isEmpty ? 'La mère a refusé cette saisie.' : r.motif, geste: r.geste),
        ],
        detail: base.suspendu
            ? 'Ce poste est suspendu par la mère : aucune saisie ne part.'
            : base.horsLigne
                ? 'La liaison avec la mère est coupée ; les saisies restent ici et partiront au retour.'
                : dernierSynchro == null
                    // Décision du 24/11/2026 : tant qu'aucun échange n'a réussi, on le dit (jamais « fonctionne » sur une liaison jamais éprouvée).
                    ? 'Aucun échange réussi avec la mère depuis l’appairage : ce poste attend son premier échange. Les saisies restent ici et partiront à ce moment-là.'
                    : 'La liaison avec la mère fonctionne.');
  }

  /// Ce poste a-t-il déjà été appairé à une mère ? (Un jeton existe, même révoqué depuis : la liaison existe donc, elle est seulement coupée.)
  bool get appaire => (_fileul.base.meta('jeton') ?? '').isNotEmpty;

  /// « Envoyer » / « Recevoir » de la barre supérieure : un échange MAINTENANT. Refus nommé ([RefusSync]) : poste suspendu, mère injoignable, mère qui refuse.
  Future<void> echangerMaintenant({bool pousser = false, bool tirer = false}) async {
    if (!appaire) {
      throw const RefusSync(code: 'poste_non_appaire', motif: 'Ce poste n’est rattaché à aucune mère : il n’a rien à envoyer ni à recevoir.', geste: 'Rejoindre une clinique avec l’assistant d’installation');
    }
    try {
      await _fileul.echangerMaintenant(pousser: pousser, tirerAussi: tirer);
    } on Err catch (e) {
      throw RefusSync(code: e.code, motif: e.motif, geste: '${e.corps['geste'] ?? ''}');
    }
  }

  SourceSyncPeriodique source(
          {Duration intervalle = const Duration(seconds: 2)}) =>
      SourceSyncPeriodique(lire: instantane, intervalle: intervalle);

  /// Les gestes de la fenêtre « Synchronisation » d'un fileul (aucun « envoi sur tous les postes » : c'est le geste de la mère).
  ActionsSynchro actions(SourceSyncPeriodique source) => ActionsSynchroFileul(this, source);
}

class ActionsSynchroFileul implements ActionsSynchro {
  ActionsSynchroFileul(this._moteur, this._source);
  final MoteurFileul _moteur;
  final SourceSyncPeriodique _source;

  @override
  bool get peutDemanderAuxFileuls => false;

  @override
  Future<void> actualiser() => _source.actualiser();

  @override
  Future<void> envoyer() async {
    try {
      await _moteur.echangerMaintenant(pousser: true);
    } finally {
      unawaited(_source.actualiser());
    }
  }

  @override
  Future<void> recevoir() async {
    try {
      await _moteur.echangerMaintenant(tirer: true);
    } finally {
      unawaited(_source.actualiser());
    }
  }

  @override
  Future<List<ResultatPosteSync>> demanderAuxFileuls() async => throw const RefusSync(
      code: 'geste_de_la_mere', motif: 'Seule la mère peut demander l’envoi à tous les postes fileuls.', geste: 'Le demander depuis le poste mère');
}
