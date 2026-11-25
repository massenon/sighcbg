import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

/// Erreur nommée renvoyée par le service de la mère (`code` + `motif`) — affichée telle quelle, jamais reformulée.
class ErreurMere implements Exception {
  ErreurMere(this.statut, this.code, this.motif, [this.geste = '']);
  final int statut;
  final String code;
  final String motif;

  /// Le geste de correction que la mère a nommé avec son refus ; vide quand elle n'en a pas donné.
  final String geste;
  @override
  String toString() => motif.isEmpty ? code : '$code — $motif${geste.isEmpty ? '' : ' ($geste)'}';
}

/// La mère n'a PAS répondu (délai dépassé) ou n'est pas joignable : ce n'est pas un refus de sa part ([ErreurMere]), mais la console le nomme de la même façon (code, motif, geste).
class MereSansReponse implements Exception {
  MereSansReponse(this.code, this.motif, this.geste);
  final String code;
  final String motif;
  final String geste;
  @override
  String toString() => '$code — $motif ($geste)';
}

class Appareil {
  Appareil(
      {required this.uuid,
      required this.etiquette,
      required this.role,
      required this.etat,
      required this.dernierContact,
      required this.derniereSeq,
      required this.deriveMs,
      this.profil,
      this.fonction,
      this.service,
      this.appaireLe,
      this.utilisateur,
      this.utilisateurLibelle,
      this.version,
      this.profilVersion,
      this.revoqueLe,
      this.motifRevocation,
      this.premiereConnexion,
      this.motDePasseDefini = false});
  final String uuid;
  final String etiquette;
  final String role;
  final String etat;
  final DateTime? dernierContact;
  final int derniereSeq;
  final int deriveMs;

  /// Profil (soignant, reception) et fonction du soignant FIXÉS par le code d'appairage de la mère (E1600) ; `null` pour un poste fileul, ou pour un
  /// mobile appairé avant la fixation de la fonction.
  final String? profil;
  final String? fonction;

  /// Service (aile) fixé par le code d'un mobile soignant, et date de l'appairage (24/11/2026 : le tableau montre quand l'appareil est entré).
  final String? service;
  final DateTime? appaireLe;

  /// L'UTILISATEUR SYSTÈME attribué par le code (identifiant et libellé nom et rôle), la version annoncée par l'appareil (format de ses données), la version DATÉE de son profil,
  /// la date et le motif de sa révocation (24/11/2026). `null` : non renseigné.
  final String? utilisateur;
  final String? utilisateurLibelle;
  final String? version;
  final DateTime? profilVersion;
  final DateTime? revoqueLe;
  final String? motifRevocation;

  /// L'UTILISATEUR ATTRIBUÉ (24/11/2026) : la date de sa PREMIÈRE connexion sur l'appareil et « mot de passe défini » (oui/non). Jamais le secret.
  final DateTime? premiereConnexion;
  final bool motDePasseDefini;

  bool get revoque => etat == 'revoque';

  factory Appareil.depuis(Map<String, Object?> j) => Appareil(
        uuid: j['uuid']! as String,
        etiquette: (j['etiquette'] ?? '') as String,
        role: (j['role'] ?? '') as String,
        etat: (j['etat'] ?? '') as String,
        dernierContact: j['dernier_contact'] == null
            ? null
            : DateTime.fromMillisecondsSinceEpoch(
                (j['dernier_contact']! as num).toInt()),
        derniereSeq: ((j['dernier_seq'] ?? 0) as num).toInt(),
        deriveMs: ((j['derive_ms'] ?? 0) as num).toInt(),
        profil: j['profil'] as String?,
        fonction: j['fonction'] as String?,
        service: j['service'] as String?,
        appaireLe: j['appaire_le'] is num ? DateTime.fromMillisecondsSinceEpoch((j['appaire_le']! as num).toInt()) : null,
        utilisateur: j['utilisateur'] as String?,
        utilisateurLibelle: j['utilisateur_libelle'] as String?,
        version: j['version'] as String?,
        profilVersion: _dateOuNulle(j['profil_version']),
        revoqueLe: _dateOuNulle(j['revoque_le']),
        motifRevocation: j['motif_revocation'] as String?,
        premiereConnexion: _dateOuNulle(j['premiere_connexion']),
        motDePasseDefini: j['mdp_defini'] == 1 || j['mdp_defini'] == true,
      );
}

/// Un code ÉMIS et pas encore saisi (jamais le code lui-même) : le tableau des appareils le montre « En attente d'appairage » dès l'émission.
class CodeEnAttente {
  CodeEnAttente(
      {required this.etiquette,
      required this.role,
      required this.expire,
      this.profil,
      this.fonction,
      this.service,
      this.ref,
      this.utilisateur,
      this.utilisateurLibelle,
      this.creeLe,
      this.annule = false,
      this.motif});
  final String etiquette;
  final String role;
  final DateTime expire;
  final String? profil;
  final String? fonction;
  final String? service;

  /// La RÉFÉRENCE du code (jamais le code lui-même), l'utilisateur système attribué, la date d'émission ; un code ANNULÉ (motif) reste au registre (RG-14).
  final String? ref;
  final String? utilisateur;
  final String? utilisateurLibelle;
  final DateTime? creeLe;
  final bool annule;
  final String? motif;

  factory CodeEnAttente.depuis(Map<String, Object?> j) => CodeEnAttente(
        etiquette: '${j['etiquette'] ?? ''}',
        role: '${j['role'] ?? ''}',
        expire: DateTime.fromMillisecondsSinceEpoch(((j['expire'] ?? 0) as num).toInt()),
        profil: j['profil'] as String?,
        fonction: j['fonction'] as String?,
        service: j['service'] as String?,
        ref: j['ref'] as String?,
        utilisateur: j['utilisateur'] as String?,
        utilisateurLibelle: j['utilisateur_libelle'] as String?,
        creeLe: _dateOuNulle(j['cree_le']),
        annule: j['annule'] == 1 || j['annule'] == true,
        motif: j['motif'] as String?,
      );
}

class Conflit {
  Conflit(
      {required this.id,
      required this.collection,
      required this.fiche,
      required this.champ,
      required this.a,
      required this.b,
      required this.etat,
      this.appareil,
      this.decision});
  final int id;
  final String collection;
  final String fiche;
  final String champ;
  final Object? a;
  final Object? b;
  final String etat;

  /// Appareil à l'origine de la version B, et décision prise (`a` ou `b`) une fois tranché : lus tels que le moteur les écrit.
  final String? appareil;
  final String? decision;

  /// Un « doublon possible » n'a pas de champ en conflit : c'est une fiche créée qui ressemble à une autre.
  bool get estDoublon => champ == 'doublon_possible';

  factory Conflit.depuis(Map<String, Object?> j) => Conflit(
        id: (j['id']! as num).toInt(),
        collection: j['collection']! as String,
        fiche: j['fiche']! as String,
        champ: j['champ']! as String,
        a: j['a'] == null ? null : jsonDecode(j['a']! as String),
        b: j['b'] == null ? null : jsonDecode(j['b']! as String),
        etat: (j['etat'] ?? 'ouvert') as String,
        appareil: j['appareil'] as String?,
        decision: j['decision'] as String?,
      );
}

class EtatMere {
  EtatMere(
      {required this.epoch,
      required this.seqMax,
      required this.repSeq,
      required this.appareils,
      required this.conflitsOuverts,
      required this.alertes,
      required this.derives,
      required this.bloques,
      required this.reinitOuverte,
      required this.restauration,
      this.marqueResync,
      this.acksResync = const [],
      this.codes = const [],
      this.codesClos = const [],
      this.aReappairerPin = const [],
      this.aReappairer = const {},
      this.relaisAdresse = '',
      this.chemins = const {},
      this.silences = const {}});
  final int epoch;

  /// ALERTE DE SILENCE PAR POSTE (24/11/2026, lot G) : les appareils que le relais dit silencieux au-delà du délai de leur type (uuid → délai en minutes et début), relevés par la
  /// mère ; un appareil revenu en sort de lui-même.
  final Map<String, ({int seuilMin, int? dernierSigne})> silences;

  /// Les téléphones appairés AVANT leur utilisateur attribué (24/11/2026) : ils gardent le code PIN, la console les dit « à réappairer ».
  final List<String> aReappairerPin;
  final int seqMax;
  final int repSeq;
  final List<Appareil> appareils;
  final int conflitsOuverts;
  final List<Map<String, Object?>> alertes;
  final List<String> derives;
  final List<String> bloques;
  final bool reinitOuverte;
  final String? restauration;

  /// Dernier « Renvoyer vers tous » (marque posée par la mère) et les appareils qui l'ont acquitté. `null` : aucun renvoi en cours.
  final String? marqueResync;
  final List<String> acksResync;

  /// Les codes d'appairage émis, pas encore saisis et pas expirés.
  final List<CodeEnAttente> codes;

  /// Les codes jamais utilisés, EXPIRÉS ou ANNULÉS (ils restent au registre, RG-14).
  final List<CodeEnAttente> codesClos;

  /// ADR-0010 : les appareils marqués « À réappairer » après un changement de relais, et l'adresse du relais en vigueur (vide : aucun relais).
  final Set<String> aReappairer;
  final String relaisAdresse;

  /// Le chemin du dernier échange de chaque poste fileul (`local` ou `relais`, décision du 24/11/2026) ; absent : jamais échangé.
  final Map<String, String> chemins;

  /// Opérations de la mère pas encore répliquées (chiffrées) vers le relais.
  int get retardRelais => seqMax - repSeq;

  factory EtatMere.depuis(Map<String, Object?> j) => EtatMere(
        epoch: (j['epoch']! as num).toInt(),
        seqMax: (j['seq_max']! as num).toInt(),
        repSeq: ((j['rep_seq'] ?? 0) as num).toInt(),
        appareils: ((j['appareils'] ?? const []) as List)
            .map((x) => Appareil.depuis((x as Map).cast<String, Object?>()))
            .toList(),
        conflitsOuverts: ((j['conflits_ouverts'] ?? 0) as num).toInt(),
        alertes: ((j['alertes'] ?? const []) as List)
            .map((x) => (x as Map).cast<String, Object?>())
            .toList(),
        derives: ((j['derives'] ?? const []) as List).cast<String>(),
        bloques: ((j['bloques'] ?? const []) as List).cast<String>(),
        reinitOuverte: j['reinit_ouverte'] == true,
        restauration: j['restauration'] as String?,
        marqueResync: ((j['resync'] as Map?)?['marque']) as String?,
        acksResync: (((j['resync'] as Map?)?['acks'] ?? const []) as List)
            .map((x) => '$x')
            .toList(),
        codes: ((j['codes'] ?? const []) as List).map((x) => CodeEnAttente.depuis((x as Map).cast<String, Object?>())).toList(),
        codesClos: ((j['codes_clos'] ?? const []) as List).map((x) => CodeEnAttente.depuis((x as Map).cast<String, Object?>())).toList(),

        aReappairerPin: ((j['a_reappairer_pin'] ?? const []) as List).map((x) => '$x').toList(),

        aReappairer: {for (final x in (j['a_reappairer'] as List? ?? const [])) '$x'},
        relaisAdresse: '${j['relais_adresse'] ?? ''}',
        chemins: {for (final x in ((j['chemins'] as Map?) ?? const {}).entries) '${x.key}': '${x.value}'},
        silences: {
          for (final s in ((j['silences'] as List?) ?? const []))
            if (s is Map) '${s['appareil']}': (seuilMin: ((s['seuil_min'] ?? 0) as num).toInt(), dernierSigne: (s['dernier_signe'] as num?)?.toInt())
        },
      );
}

/// Un contrôle de santé de la mère : `etat` ∈ ok · attention · alerte · inconnu. « inconnu » ne rassure jamais.
class Controle {
  Controle({required this.nom, required this.etat, required this.detail});
  final String nom;
  final String etat;
  final String detail;
  factory Controle.depuis(Map<String, Object?> j) => Controle(
      nom: '${j['nom']}', etat: '${j['etat']}', detail: '${j['detail'] ?? ''}');
}

class Supervision {
  Supervision(
      {required this.etat, required this.controles, required this.depot});
  final String etat;
  final List<Controle> controles;
  final String depot;
}

class EvenementJournal {
  EvenementJournal(
      {required this.quand,
      required this.niveau,
      required this.source,
      required this.message});
  final DateTime quand;
  final String niveau;
  final String source;
  final String message;
  factory EvenementJournal.depuis(Map<String, Object?> j) => EvenementJournal(
        quand:
            DateTime.fromMillisecondsSinceEpoch((j['quand']! as num).toInt()),
        niveau: '${j['niveau']}',
        source: '${j['source']}',
        message: '${j['message']}',
      );
}

/// Un code de reprise tel que la mère l'émet : le code (à usage unique), l'instant où il expire et sa durée de validité, que la mère annonce (jamais supposée par la console).
/// Le code ne figure dans AUCUNE représentation texte : un journal ou un message d'erreur qui afficherait cet objet ne le divulguerait pas.
class CodeReprise {
  const CodeReprise({required this.code, this.expireMs, this.validiteSecondes, this.ref});
  final String code;

  /// La référence du code (jamais le code) : elle sert à l'annuler s'il n'a pas été lu à son affichage (25/11/2026).
  final String? ref;
  final int? expireMs;
  final int? validiteSecondes;
  @override
  String toString() => 'CodeReprise(valide jusqu’à $expireMs)';
}

/// Un code d'appairage (poste ordinaire) tel que la mère l'émet : le code, l'instant où il expire et la durée de validité QU'ELLE annonce. Un écran n'écrit jamais cette durée : si la mère
/// n'annonce rien (`null`), il le dit. Le code ne figure dans aucune représentation texte.
class CodeEmis {
  const CodeEmis({required this.code, this.expireMs, this.validiteSecondes, this.ref});
  final String code;

  /// La référence du code (jamais le code) : elle sert à demander la clé d'appairage d'un poste hors du bâtiment (lot F).
  final String? ref;
  final int? expireMs;
  final int? validiteSecondes;
  @override
  String toString() => 'CodeEmis(valide jusqu’à $expireMs)';
}

/// Un code d'appairage de MOBILE tel que la mère l'émet : le code, la clé de la clinique (réservée au QR et à la saisie sur le téléphone) et la durée de validité annoncée par la mère.
class CodeMobileEmis {
  const CodeMobileEmis({required this.code, required this.cle, this.expireMs, this.validiteSecondes, this.ref});
  final String code;

  /// La référence du code (jamais le code) : elle sert à l'annuler s'il n'a pas été lu à son affichage (25/11/2026).
  final String? ref;
  final String cle;
  final int? expireMs;
  final int? validiteSecondes;
  @override
  String toString() => 'CodeMobileEmis(valide jusqu’à $expireMs)';
}

int? _entierOuNul(Object? v) => v is num ? v.toInt() : null;
DateTime? _dateOuNulle(Object? v) => v is num ? DateTime.fromMillisecondsSinceEpoch(v.toInt()) : null;

/// Client du service local de la mère (API d'administration). La console ne contient AUCUNE règle : elle appelle ce que
/// la mère décide — un refus s'affiche avec la cause que la mère a nommée.
class ClientMere {
  ClientMere(
      {required this.base, required this.secretAdmin, http.Client? client, this.delaiReponse = const Duration(seconds: 15), this.delaiEcriture = const Duration(minutes: 3)})
      : _http = client ?? http.Client();
  final Uri base;
  final String secretAdmin;

  /// Au-delà, la console dit « le service de la mère n'a pas répondu » ([MereSansReponse]) au lieu d'attendre sans fin.
  final Duration delaiReponse;

  /// Une écriture (sauvegarde, réinitialisation, dépôt) peut durer : son délai est plus long, jamais infini.
  final Duration delaiEcriture;
  final http.Client _http;

  Map<String, String> get _entetes =>
      {'content-type': 'application/json', 'x-admin': secretAdmin};

  Future<Map<String, Object?>> _appel(String methode, String chemin,
      [Map<String, Object?>? corps]) async {
    final uri = base.resolve(chemin);
    final http.Response rep;
    try {
      rep = await (methode == 'GET'
              ? _http.get(uri, headers: _entetes)
              : _http.post(uri, headers: _entetes, body: jsonEncode(corps ?? {})))
          .timeout(methode == 'GET' ? delaiReponse : delaiEcriture);
    } on TimeoutException {
      // Essai piloté du 24/11/2026 : une mère qui accepte la connexion sans jamais répondre laissait la console muette (« non disponible » sans cause). Le silence se NOMME.
      throw MereSansReponse('mere_sans_reponse', 'Le service de la mère n’a pas répondu en ${(methode == 'GET' ? delaiReponse : delaiEcriture).inSeconds} s ($methode ${uri.path}).',
          'Actualiser ; si le silence persiste, redémarrer le poste mère et transmettre le journal technique au support');
    } on Exception catch (e) {
      throw MereSansReponse('mere_injoignable', 'Le service de la mère est injoignable à ${base.host}:${base.port} ($e).',
          'Vérifier que le mode mère est activé sur ce poste (Ce poste), puis actualiser');
    }
    final decode =
        rep.body.isEmpty ? <String, Object?>{} : jsonDecode(rep.body);
    if (rep.statusCode >= 400) {
      final m = decode is Map ? decode : const {};
      final code = '${m['code'] ?? 'http_${rep.statusCode}'}';
      // Le refus du secret d'administration n'a pas de geste côté mère : la console le donne (un poste construit avec un autre SIGH_ADMIN que celui de son service).
      final geste = '${m['geste'] ?? ''}'.isEmpty && code == 'admin_requis'
          ? 'Ce poste n’a pas le secret d’administration de la mère : reconstruire l’installateur avec le même SIGH_ADMIN'
          : '${m['geste'] ?? ''}';
      throw ErreurMere(rep.statusCode, code, '${m['motif'] ?? ''}', geste);
    }
    return decode is Map ? decode.cast<String, Object?>() : {'liste': decode};
  }

  /// Appel d'une route d'administration dont la réponse n'a pas (encore) de type ici : les écrans du lot (b) lisent les champs que le moteur
  /// annonce réellement (`rep_n`, `depot`, `nb_operations`…) sans dupliquer le client. Un tableau JSON revient sous la clé `liste`.
  Future<Map<String, Object?>> brut(String methode, String chemin,
          [Map<String, Object?>? corps]) =>
      _appel(methode, chemin, corps);

  Future<EtatMere> etat() async =>
      EtatMere.depuis(await _appel('GET', '/admin/etat'));

  Future<List<Conflit>> conflits() async {
    final r = await _appel('GET', '/admin/conflits');
    return ((r['liste'] ?? const []) as List)
        .map((x) => Conflit.depuis((x as Map).cast<String, Object?>()))
        .where((c) => c.etat == 'ouvert')
        .toList();
  }

  /// Tous les conflits, tranchés compris (l'historique des décisions).
  Future<List<Conflit>> tousLesConflits() async {
    final r = await _appel('GET', '/admin/conflits');
    return ((r['liste'] ?? const []) as List)
        .map((x) => Conflit.depuis((x as Map).cast<String, Object?>()))
        .toList();
  }

  Future<void> trancher(int id, String decision) =>
      _appel('POST', '/admin/trancher', {'id': id, 'decision': decision});

  /// Le code d'un poste ordinaire AVEC la durée de validité que la mère annonce (réglage de la mère, daté et borné).
  Future<CodeEmis> emettreCodeAppareil(String etiquette, {String? profil, Map<String, Object?> attribution = const {}}) async {
    final r = await _appel('POST', '/admin/code', {'etiquette': etiquette, 'role': 'fileul', if (profil != null && profil.isNotEmpty) 'profil': profil, ...attribution});
    return CodeEmis(code: '${r['code']}', expireMs: _entierOuNul(r['expire']), validiteSecondes: _entierOuNul(r['validite_s']), ref: r['ref'] == null ? null : '${r['ref']}');
  }

  Future<String> codeAppareil(String etiquette) async => (await emettreCodeAppareil(etiquette)).code;

  /// Code de REPRISE d'un poste fileul : appairer un poste NEUF qui remplace [uuid] (la mère lui passe les plages et les baux, révoque l'ancien : E4608). Le refus de la mère
  /// (`appareil_inconnu`, `deja_repris`…) remonte tel quel en [ErreurMere]. La durée de validité est celle que la mère annonce.
  Future<CodeReprise> codeReprise(String uuid, String etiquette) async {
    final r = await _appel('POST', '/admin/code', {'etiquette': etiquette, 'role': 'fileul', 'reprise': uuid});
    return CodeReprise(
        code: '${r['code']}',
        expireMs: r['expire'] is num ? (r['expire'] as num).toInt() : null,
        validiteSecondes: r['validite_s'] is num ? (r['validite_s'] as num).toInt() : null,
        ref: r['ref'] == null ? null : '${r['ref']}');
  }

  /// Code d'appairage d'un MOBILE : rend aussi la clé de clinique (QR à scanner sur le téléphone).
  ///
  /// Le PROFIL (`soignant` ou `reception`) et la FONCTION du soignant (`medecin`, `sage_femme`, `infirmier`, `aide_soignant`) sont portés par le code :
  /// le téléphone les reçoit de la mère et ne peut plus les déclarer (E1600).
  Future<({String code, String cle})> codeMobile(String etiquette,
      {required String profil, String? fonction, String? service}) async {
    final r = await codeMobileEmis(etiquette, profil: profil, fonction: fonction, service: service);
    return (code: r.code, cle: r.cle);
  }

  /// Le code d'un mobile AVEC la durée de validité que la mère annonce.
  Future<CodeMobileEmis> codeMobileEmis(String etiquette, {required String profil, String? fonction, String? service, Map<String, Object?> attribution = const {}}) async {
    final r = await _appel('POST', '/admin/code-mobile', {
      ...attribution,
      'etiquette': etiquette,
      'profil': profil,
      if (fonction != null && fonction.isNotEmpty) 'fonction': fonction,
      // Le SERVICE (aile) d'un soignant, fixé par le code (23/11/2026) : le périmètre de « Mon service » sur son téléphone.
      if (service != null && service.isNotEmpty) 'service': service
    });
    return CodeMobileEmis(
        code: '${r['code']}', cle: '${r['cle']}', expireMs: _entierOuNul(r['expire']), validiteSecondes: _entierOuNul(r['validite_s']), ref: r['ref'] == null ? null : '${r['ref']}');
  }

  Future<void> revoquer(String uuid) =>
      _appel('POST', '/admin/revoquer', {'uuid': uuid});

  Future<void> renvoyerATous() => _appel('POST', '/admin/resync');

  Future<void> debloquer(String uuid) =>
      _appel('POST', '/admin/debloquer', {'uuid': uuid});

  Future<void> ouvrirFenetreReinit(bool ouvrir) =>
      _appel('POST', '/admin/reinit-fenetre', {'ouvrir': ouvrir});

  /// La mise en production de la mère. Le défaut ARCHIVE (D6, 09/11/2026, RG-14) et exige un [motif] ; [supprimer] est le vidage destructif, qui exige en plus
  /// la confirmation explicite de la suppression physique.
  Future<String> reinitialiser(
          {required String confirmation, required String second, String motif = '', bool supprimer = false}) async =>
      '${(await _appel('POST', '/admin/reinitialiser', {
            'confirmation': confirmation,
            'second': second,
            'mode': supprimer ? 'supprimer' : 'archiver',
            if (motif.isNotEmpty) 'motif': motif,
            if (supprimer) 'suppression_physique': true,
          }))['sauvegarde']}';

  Future<Supervision> supervision() async {
    final r = await _appel('GET', '/admin/supervision');
    return Supervision(
      etat: '${r['etat']}',
      depot: '${r['depot'] ?? ''}',
      controles: ((r['controles'] ?? const []) as List)
          .map((x) => Controle.depuis((x as Map).cast<String, Object?>()))
          .toList(),
    );
  }

  Future<List<EvenementJournal>> journal({int limite = 100}) async {
    final r = await _appel('GET', '/admin/journal?limite=$limite');
    return ((r['liste'] ?? const []) as List)
        .map((x) => EvenementJournal.depuis((x as Map).cast<String, Object?>()))
        .toList();
  }

  /// Dépose un lot de tournée pour un mobile (`POST /admin/lot`) : la mère chiffre la charge pour l'appareil. Rend le nombre de
  /// fiches réellement retenues (une fiche inconnue de la mère est écartée par le moteur, sans erreur).
  Future<int> composerLot(
      {required String uuid,
      required List<({String collection, String id})> fiches,
      int? dureeMs}) async {
    final r = await _appel('POST', '/admin/lot', {
      'uuid': uuid,
      'fiches': [
        for (final f in fiches) {'collection': f.collection, 'id': f.id}
      ],
      if (dureeMs != null) 'ttl_ms': dureeMs,
    });
    return ((r['fiches'] ?? 0) as num).toInt();
  }

  Future<void> sauvegarderMaintenant() => _appel('POST', '/admin/sauvegarder');
}
