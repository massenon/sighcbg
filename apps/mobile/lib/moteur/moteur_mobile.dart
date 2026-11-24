import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';

import 'package:flutter/foundation.dart';
import 'package:sigh_domaine/sigh_domaine.dart'
    show
        DecisionMobile,
        DepotServiceLu,
        EtatDecisionMobile,
        GraineDroits,
        RefusMobile,
        decisionMobileLire,
        decisionSigneeDeposerMobile,
        gesteExecuterServiceMobile,
        gesteValiderADistance,
        mobComposerDepotService,
        mobDecoderMonService,
        mobDepotServiceLire,
        mobEcranMonService,
        mobGenresService,
        mobDecoderTableauDirection,
        mobProfilDirection,
        mobRefusPublicationSuspendue,
        mobRefusReappairage,
        mobRoleDroits,
        mobValiderMonService,
        mobValiderTableauDirection,
        valGenreReferentielSigne;
import 'package:sigh_sync/sigh_sync.dart';

import 'droits_mobile.dart';
import 'service_direction.dart';
import 'service_mon_service.dart';
import 'service_soignant.dart';
import 'service_suite.dart';

export 'droits_mobile.dart';
export 'service_direction.dart';
export 'service_mon_service.dart';
export 'service_soignant.dart';
export 'service_suite.dart';

/// Profils du mobile (spec §11). Le profil décide des écrans ET de ce que le serveur accepte : la réception de secours
/// ne couvre pas la caisse (refus nommé côté mère), le soignant ne crée pas de dossier hors tournée.
enum ProfilMobile { soignant, receptionSecours, direction }

class EtatMobile {
  const EtatMobile(
      {this.appaire = false,
      this.horsLigne = true,
      this.suspendu = false,
      this.enAttente = 0,
      this.aTraiter = 0,
      this.lotExpire,
      this.enAttenteClinique = false,
      this.derniereSyncLe,
      this.derniereErreur,
      this.protocole,
      this.suspendueLe,
      this.nouveauRelais,
      this.cleTourneeLe});
  final bool appaire;

  /// MESSAGE DÉDIÉ (24/11/2026) : l'adresse du nouveau relais annoncée par la mère (« à réappairer »), et la date de la dernière rotation de clé suivie par le téléphone.
  final String? nouveauRelais;
  final DateTime? cleTourneeLe;

  /// Appairé au relais, mais la mère n'a pas encore répondu : le profil et la fonction viennent d'elle (code d'appairage), le téléphone ne les devine pas.
  final bool enAttenteClinique;
  final bool horsLigne;
  final bool suspendu;
  final int enAttente;
  final int aTraiter;

  /// Fin de validité du lot de tournée (ms epoch) : passé ce délai, les dossiers de la tournée s'effacent du téléphone.
  final int? lotExpire;

  /// L'écran « Synchronisation » (23/11/2026) : la dernière synchronisation RÉUSSIE (`null` : aucune), la dernière erreur par son code nommé (`null` : aucune), la version du protocole de la clinique et la date
  /// à laquelle la clinique a suspendu la publication (`null` : ouverte).
  final DateTime? derniereSyncLe;
  final String? derniereErreur;
  final int? protocole;
  final DateTime? suspendueLe;
}

/// L'écran « Synchronisation » et le RÉAPPAIRAGE (23/11/2026) : une interface à part pour ne pas changer celle du moteur (les faux des tests de l'interface ne la portent que s'ils la veulent).
abstract class ExtensionsSynchro {
  /// « Synchroniser maintenant » : un tour tout de suite (ou celui qui est déjà en cours) ; le résultat se lit dans [MoteurMobile.etat] (date de la dernière réussite, erreur nommée).
  Future<void> synchroniserMaintenant();

  /// Réappaire ce téléphone avec un NOUVEAU code qui nomme son service. Un code refusé ne change rien (l'ancienne session est gardée) : refus nommé ([RefusMobile], phrase sans jargon).
  Future<void> reappairer({required String code, required String cleClinique, required String agent});
}

/// L'IDENTITÉ ATTRIBUÉE par la mère au téléphone (24/11/2026) : nom, rôle, agent rattaché (dossier du personnel), fonction. Jamais une empreinte.
class UtilisateurAttribueMobile {
  const UtilisateurAttribueMobile({required this.id, required this.nom, this.role, this.agent, this.fonction, this.libelle});
  final String id, nom;
  final String? role, agent, fonction, libelle;

  /// Lit l'identité rangée par le moteur (JSON) ; `null` : téléphone non attribué.
  static UtilisateurAttribueMobile? depuis(String? brut) {
    if (brut == null || brut.isEmpty) return null;
    try {
      final j = (jsonDecode(brut) as Map).cast<String, Object?>();
      final id = '${j['id'] ?? ''}';
      if (id.isEmpty) return null;
      String? v(String k) => j[k] == null || '${j[k]}'.isEmpty ? null : '${j[k]}';
      return UtilisateurAttribueMobile(id: id, nom: v('nom') ?? id, role: v('role'), agent: v('agent'), fonction: v('fonction'), libelle: v('libelle'));
    } catch (_) {
      return null;
    }
  }
}

/// L'UTILISATEUR ATTRIBUÉ SUR LE TÉLÉPHONE (24/11/2026) : une interface à part (les faux des tests de l'interface ne la portent que s'ils la veulent).
abstract class ExtensionsCompte {
  /// L'identité attribuée par la mère ; `null` : téléphone non attribué (il garde son code PIN).
  UtilisateurAttribueMobile? get utilisateurAttribue;

  /// Le code d'appairage attend la première connexion (empreinte gardée, non consommée).
  bool get codePremiereConnexionEnAttente;

  /// Le code d'appairage a déjà servi (CODE_DEJA_UTILISE s'il est ressaisi).
  bool get codePremiereConnexionConsomme;

  /// La saisie est-elle le code d'appairage ? (comparaison à l'empreinte, sans effet.)
  Future<bool> verifierCodeAppairage(String saisie);

  /// Le code a servi à la première connexion (le mot de passe local est défini) : il ne vaut plus, et la mère en est avisée.
  Future<void> consommerCodeAppairage();
}

/// L'EMPREINTE du code d'appairage gardée par le téléphone : PBKDF2-HMAC-SHA256 salé (comme le code PIN), jamais le code. Le code est normalisé comme la mère l'émet (majuscules).
class EmpreinteCode {
  static const int _iterations = 60000;

  static Future<List<int>> _deriver(String code, List<int> sel, int iterations) async {
    final kdf = Pbkdf2(macAlgorithm: Hmac.sha256(), iterations: iterations, bits: 256);
    return (await kdf.deriveKeyFromPassword(password: code.trim().toUpperCase(), nonce: sel)).extractBytes();
  }

  static Future<String> calculer(String code) async {
    final rng = Random.secure();
    final sel = List<int>.generate(16, (_) => rng.nextInt(256));
    return jsonEncode({'sel': base64Encode(sel), 'hache': base64Encode(await _deriver(code, sel, _iterations)), 'iterations': _iterations});
  }

  static Future<bool> verifier(String? empreinte, String saisie) async {
    if (empreinte == null || empreinte.isEmpty) return false;
    final j = jsonDecode(empreinte) as Map;
    final a = await _deriver(saisie, base64Decode('${j['sel']}'), (j['iterations'] as num).toInt());
    final b = base64Decode('${j['hache']}');
    if (a.length != b.length) return false;
    var d = 0;
    for (var i = 0; i < a.length; i++) {
      d |= a[i] ^ b[i];
    }
    return d == 0;
  }
}

/// Ce que l'interface sait du moteur. Rien d'autre : en test c'est un faux, en production `MoteurMobileSync`.
abstract class MoteurMobile {
  ProfilMobile? get profil;

  /// LES DROITS (10/11/2026) : la matrice que la mère diffuse, évaluée par le moteur du poste. L'interface la relit à chaque affichage et à chaque geste.
  SuiviDroits get droits;
  ValueListenable<EtatMobile> get etat;
  /// Appaire le téléphone. Le PROFIL et la FONCTION du soignant ne sont plus déclarés ici (E1600) : ils sont portés par le code d'appairage émis par la
  /// console de la mère, que le téléphone reçoit d'elle (réponse chiffrée) ; ils n'arrivent donc qu'avec la réponse de la mère (`profil` reste `null`
  /// en attendant). L'agent est demandé à tous : aucune action anonyme (RG-12).
  ///
  /// [relais] : l'adresse du relais saisie sur le téléphone (`relais.exemple.bj`, ou `http://10.0.2.2:8100` en essai local) ; vide, celle de la construction.
  Future<void> appairer({required String code, required String cleClinique, String agent = '', String relais = ''});

  /// Le service du profil soignant (agenda, dossier, constantes, notes, prescription) ; `null` pour la réception de secours.
  ServiceSoignant? get soignant;

  /// Les opérations refusées par la mère : code, motif, geste (jamais rejouées telles quelles).
  Future<List<RefusAffiche>> aTraiter();

  /// Dossiers du lot de la tournée (profil soignant).
  Future<List<FichePatient>> tournee();

  /// Dossiers créés depuis ce téléphone (réception de secours) — y compris ceux pas encore partis.
  Future<List<FichePatient>> dossiersCrees();

  /// Écrit hors ligne : la saisie est visible AUSSITÔT et part à la première occasion.
  Future<String> creerPatient(Map<String, Object?> champs);
}

/// Un refus rendu par la mère, tel que l'écran « À traiter » l'affiche.
class RefusAffiche {
  const RefusAffiche({required this.operation, required this.code, required this.motif, required this.geste});
  final String operation, code, motif, geste;
}

/// La source du service soignant branchée sur le vrai moteur `Mobile` (même code que le banc d'essai à plusieurs processus).
class SourceSync implements SourceMobile {
  SourceSync(this._m);
  final Mobile _m;

  @override
  Future<List<LigneLot>> liste(String collection) async {
    final (_, c) = await _m.commande('GET /liste', const {}, {'collection': collection});
    return [
      for (final x in (c! as List))
        LigneLot('${(x as Map)['id']}', ((x['data'] ?? const {}) as Map).cast<String, Object?>(), archive: x['archive'] == true)
    ];
  }

  @override
  Future<String> creer(String collection, Map<String, Object?> champs) async {
    final (statut, c) = await _m.commande('POST /ecrire', {'type': 'creer', 'collection': collection, 'champs': champs}, const {});
    if (statut >= 400) {
      // La configuration est réglée sur la mère : le moteur du téléphone refuse en nommant (code, motif, geste), rien n'est mis en file.
      final r = c is Map ? c : const {};
      throw RefusMobile('${r['code'] ?? 'ECRITURE_REFUSEE'}', '${r['motif'] ?? 'Écriture refusée.'}', '${r['geste'] ?? 'Contacter la clinique'}');
    }
    return '${(c! as Map)['fiche']}';
  }

  @override
  Future<int?> lotExpire() async {
    final (_, c) = await _m.commande('GET /etat', const {}, const {});
    return ((c! as Map)['lot_expire'] as num?)?.toInt();
  }
}

/// Moteur réel : `packages/sync_dart` (même code que le banc d'essai à plusieurs processus).
class MoteurMobileSync implements MoteurMobile, ExtensionsMobile, ExtensionsDirection, ExtensionsService, ExtensionsSynchro, ExtensionsCompte {
  MoteurMobileSync._(this._m, GraineDroits graine) : _droits = SuiviDroits(graine) {
    _minuterie = Timer.periodic(const Duration(seconds: 2), (_) => actualiser());
    // Un téléphone déjà appairé retrouve son profil, son agent et sa fonction au redémarrage (ils vivent dans la base locale, pas en mémoire). Le profil
    // et la fonction sont ceux que la mère a fixés (E1600) ; sans réponse de la mère ils restent vides et la boucle attend.
    if ((_m.base.meta('jeton') ?? '').isNotEmpty) {
      _adopterReponseMere();
      unawaited(_m.boucle());
    }
  }

  final Mobile _m;
  final SuiviDroits _droits;

  /// La date de réception des droits déjà lue (ms) : on ne relit les fiches de la mère que quand elle avance.
  int _droitsLusLe = -1;
  ServiceSoignant? _soignant;
  String? _utilisateurLu;
  Timer? _minuterie;
  final ValueNotifier<EtatMobile> _etat = ValueNotifier(const EtatMobile());
  final ValueNotifier<TableauRecu?> _tableau = ValueNotifier(null);

  /// La date de réception du tableau déjà lue (ms) : on ne relit le message que quand elle avance.
  int _tableauLuLe = -1;

  @override
  ValueListenable<TableauRecu?> get tableauDirection => _tableau;

  final ValueNotifier<VueServiceRecue?> _service = ValueNotifier(null);
  final ValueNotifier<Map<String, DepotServiceLu>> _depotsService = ValueNotifier(const {});

  /// La date de réception de la vue « Mon service » déjà lue (ms) : on ne relit le message que quand elle avance.
  int _serviceLuLe = -1;

  @override
  ValueListenable<VueServiceRecue?> get monService => _service;

  @override
  ValueListenable<Map<String, DepotServiceLu>> get depotsService => _depotsService;

  @override
  String get serviceAffecte => _m.base.meta('service') ?? '';

  final ValueNotifier<DateTime?> _suspendue = ValueNotifier(null);
  final ValueNotifier<Map<String, DecisionMobile>> _decisions = ValueNotifier(const {});

  @override
  ValueListenable<DateTime?> get publicationSuspendue => _suspendue;

  @override
  ValueListenable<Map<String, DecisionMobile>> get decisions => _decisions;
  ProfilMobile? _profil;

  /// [graine] : les droits d'origine du logiciel (hors ligne, avant la première synchronisation) ; ceux de la mère les remplacent dès qu'ils arrivent.
  static MoteurMobileSync creer({required String dbChemin, required String relais, required GraineDroits graine}) =>
      MoteurMobileSync._(Mobile(ConfigMobile(port: 0, relais: relais, dbChemin: dbChemin)), graine);

  @override
  SuiviDroits get droits => _droits;

  @override
  ProfilMobile? get profil => _profil;

  @override
  ServiceSoignant? get soignant => _soignant;

  /// Lit le profil et la fonction que la mère a fixés (bienvenue chiffrée, rangée dans la base locale) ; `true` quand ils sont connus.
  bool _adopterReponseMere() {
    final profil = _m.base.meta('profil') ?? '';
    if (profil.isEmpty) return false;
    _profil = profil == 'reception' ? ProfilMobile.receptionSecours : (profil == mobProfilDirection ? ProfilMobile.direction : ProfilMobile.soignant);
    _bati();
    return true;
  }

  void _bati() {
    final fonction = _m.base.meta('fonction') ?? '';
    // Le rôle des droits est celui de la fonction que la MÈRE a fixée (code d'appairage) : jamais une valeur que le téléphone pourrait choisir.
    _droits.definirRole(mobRoleDroits(reception: _profil == ProfilMobile.receptionSecours, fonction: fonction));
    _soignant = _profil == ProfilMobile.soignant && fonction.isNotEmpty
        ? ServiceSoignant(SourceSync(_m), session: SessionSoignant(agent: agent, fonction: fonction), droits: _droits)
        : null;
  }

  @override
  ValueListenable<EtatMobile> get etat => _etat;

  @override
  Future<void> appairer({required String code, required String cleClinique, String agent = '', String relais = ''}) async {
    if (agent.trim().isEmpty) throw StateError('agent_requis');
    final (statut, corps) = await _m.commande('POST /appairer', {'code': code, 'cle': cleClinique, if (relais.trim().isNotEmpty) 'relais': relais.trim()}, const {});
    if (statut >= 400) {
      final c = corps is Map ? corps : const {};
      // Refus NOMMÉ : `code|motif|geste` (l'écran le dit en français ; le code seul reste lisible pour les essais).
      throw StateError('${c['code'] ?? 'appairage_refuse'}|${c['motif'] ?? ''}|${c['geste'] ?? ''}');
    }
    _m.base.poserMeta('agent', agent.trim());
    // Le CODE D'APPAIRAGE devient le premier secret du téléphone s'il est attribué à un utilisateur : seule son EMPREINTE est gardée (PBKDF2, sel), jamais le code.
    _m.base.poserMeta('code_premiere', await EmpreinteCode.calculer(code));
    _m.base.poserMeta('code_premiere_consomme', 0);
    unawaited(_m.boucle());
    // La mère répond à la première relève (quelques secondes si elle est joignable) : on l'attend un moment, puis `actualiser` la guette.
    for (var i = 0; i < 40 && !_adopterReponseMere(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 250));
    }
    await actualiser();
  }

  @override
  Future<void> actualiser() async {
    try {
      if (_profil == null && (_m.base.meta('jeton') ?? '').isNotEmpty) _adopterReponseMere();
      // L'utilisateur attribué a changé à la console de la mère : le téléphone signe désormais en son nom.
      final u = _m.base.meta('utilisateur') ?? '';
      if (_profil != null && u != _utilisateurLu) {
        _utilisateurLu = u;
        _bati();
      }
      final (_, c) = await _m.commande('GET /etat', const {}, const {});
      final j = (c! as Map).cast<String, Object?>();
      await _lireDroits((j['droits_maj_le'] as num?)?.toInt() ?? 0);
      if (_profil == ProfilMobile.direction) {
        await _lireTableau();
        await _lireDecisions((j['resultats'] as List?) ?? const []);
      }
      if (_profil == ProfilMobile.soignant) {
        await _lireMonService();
        await _lireDepotsService((j['resultats'] as List?) ?? const []);
      }
      _etat.value = EtatMobile(
        appaire: _profil != null,
        enAttenteClinique: _profil == null && (_m.base.meta('jeton') ?? '').isNotEmpty,
        horsLigne: j['hors_ligne'] == true,
        suspendu: j['suspendu'] == true,
        enAttente: ((j['en_attente'] ?? 0) as num).toInt(),
        aTraiter: ((j['a_traiter'] ?? const []) as List).length,
        lotExpire: (j['lot_expire'] as num?)?.toInt(),
        derniereSyncLe: (j['derniere_sync_le'] as num?) == null ? null : DateTime.fromMillisecondsSinceEpoch((j['derniere_sync_le'] as num).toInt()),
        derniereErreur: j['derniere_erreur'] as String?,
        protocole: (j['protocole'] as num?)?.toInt(),
        suspendueLe: (j['suspendue_le'] as num?) == null ? null : DateTime.fromMillisecondsSinceEpoch((j['suspendue_le'] as num).toInt()),
        nouveauRelais: j['nouveau_relais'] as String?,
        cleTourneeLe: (j['cle_tournee_le'] as num?) == null ? null : DateTime.fromMillisecondsSinceEpoch((j['cle_tournee_le'] as num).toInt()),
      );
    } catch (_) {
      _etat.value = EtatMobile(appaire: _profil != null, horsLigne: true, enAttenteClinique: _profil == null && (_m.base.meta('jeton') ?? '').isNotEmpty);
    }
  }

  @override
  Future<void> synchroniserMaintenant() async {
    await _m.commande('POST /synchroniser', const {}, const {});
    await actualiser();
  }

  @override
  Future<void> reappairer({required String code, required String cleClinique, required String agent}) async {
    if (agent.trim().isEmpty) throw mobRefusReappairage('agent_requis');
    final (statut, corps) = await _m.commande('POST /reappairer', {'code': code, 'cle': cleClinique}, const {});
    if (statut >= 400) {
      final c = corps is Map ? corps : const {};
      throw mobRefusReappairage('${c['code'] ?? 'REAPPAIRAGE_REFUSE'}');
    }
    // La session précédente est abandonnée : le profil, la fonction et le service reviennent par la bienvenue de la mère (le nouveau code les nomme) ; les vues déjà reçues sont retirées.
    _m.base.poserMeta('agent', agent.trim());
    _m.base.poserMeta('code_premiere', await EmpreinteCode.calculer(code));
    _m.base.poserMeta('code_premiere_consomme', 0);
    _profil = null;
    _soignant = null;
    _service.value = null;
    _tableau.value = null;
    _droitsLusLe = -1;
    _serviceLuLe = -1;
    _tableauLuLe = -1;
    for (var i = 0; i < 40 && !_adopterReponseMere(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 250));
    }
    await actualiser();
  }

  /// Relit les fiches de droits de la mère (`rbac`, `modulesActifs`, gardées dans la base chiffrée du téléphone) quand sa date de réception avance.
  Future<void> _lireDroits(int majLe) async {
    if (majLe == _droitsLusLe) return;
    Future<List<Map<String, Object?>>> fiches(String collection) async {
      final (_, c) = await _m.commande('GET /liste', const {}, {'collection': collection});
      return [
        for (final x in (c! as List))
          {...(((x as Map)['data'] ?? const {}) as Map).cast<String, Object?>(), 'id': ((x['data'] ?? const {}) as Map)['id'] ?? x['id'], if (x['archive'] == true) 'statut': 'archive'}
      ];
    }

    _droits.appliquer(
        rbac: await fiches('rbac'), modulesActifs: await fiches('modulesActifs'), majLe: majLe > 0 ? DateTime.fromMillisecondsSinceEpoch(majLe) : null);
    _droitsLusLe = majLe;
  }

  /// Relit le tableau de la Direction rangé par le moteur quand sa date de réception avance. Le message est REVÉRIFIÉ (schéma fermé) : un message non conforme n'est jamais affiché.
  Future<void> _lireTableau() async {
    final (_, c) = await _m.commande('GET /tableau', const {}, const {});
    final j = (c! as Map).cast<String, Object?>();
    final suspendue = (j['suspendue_le'] as num?)?.toInt();
    final dateSuspension = suspendue == null ? null : DateTime.fromMillisecondsSinceEpoch(suspendue);
    if (_suspendue.value != dateSuspension) _suspendue.value = dateSuspension;
    final recu = (j['recu_le'] as num?)?.toInt() ?? 0;
    if (recu == _tableauLuLe) return;
    _tableauLuLe = recu;
    final t = j['tableau'];
    if (t is! Map || mobValiderTableauDirection(t).isNotEmpty) {
      _tableau.value = null;
      return;
    }
    final a = j['avant'];
    _tableau.value = TableauRecu(
      tableau: mobDecoderTableauDirection(t.cast<String, Object?>()),
      avant: a is Map && mobValiderTableauDirection(a).isEmpty ? mobDecoderTableauDirection(a.cast<String, Object?>()) : null,
      recuLe: DateTime.fromMillisecondsSinceEpoch(recu),
    );
  }

  /// Les décisions signées de CE téléphone : les dépôts que la mère a rangés ou renvoyés (état « déposée » tant qu'elle n'a rien écrit, puis son verdict), et les dépôts qu'elle a REFUSÉS à l'arrivée
  /// (refus nommé du résultat de l'opération : rien n'est écrit chez elle, donc aucune fiche ne revient). Le plus récent de chaque élément fait foi.
  Future<void> _lireDecisions(List resultats) async {
    final (_, c) = await _m.commande('GET /liste', const {}, {'collection': 'validationsDeposees'});
    final parCle = <String, ({int le, DecisionMobile d})>{};
    for (final x in (c! as List)) {
      final data = (((x as Map)['data'] ?? const {}) as Map).cast<String, Object?>();
      if (data['genre'] != valGenreReferentielSigne) continue;
      final cle = '${data['famille']}|${data['cible']}';
      final le = DateTime.tryParse('${data['demandeLe'] ?? ''}')?.millisecondsSinceEpoch ?? 0;
      if (parCle[cle] == null || parCle[cle]!.le <= le) parCle[cle] = (le: le, d: decisionMobileLire(data));
    }
    for (final r in resultats) {
      final res = (r as Map);
      if (res['etat'] != 'refusee') continue;
      final lien = (_m.base.meta('decision_op:${res['id']}') ?? '').split('|');
      if (lien.length < 3) continue;
      final cle = '${lien[0]}|${lien[1]}';
      final le = int.tryParse(lien[2]) ?? 0;
      if (parCle[cle] == null || parCle[cle]!.le <= le) {
        parCle[cle] = (
          le: le,
          d: DecisionMobile(etat: EtatDecisionMobile.refusee, code: '${res['code'] ?? ''}', geste: '${res['geste'] ?? ''}', texte: 'Refusée par la mère (${res['code'] ?? 'refus'}) : ${res['motif'] ?? ''}')
        );
      }
    }
    final nouvelles = {for (final e in parCle.entries) e.key: e.value.d};
    final anciennes = _decisions.value;
    final identiques = anciennes.length == nouvelles.length && nouvelles.entries.every((e) => anciennes[e.key]?.texte == e.value.texte && anciennes[e.key]?.etat == e.value.etat);
    if (!identiques) _decisions.value = nouvelles;
  }

  /// Relit la vue « Mon service » rangée par le moteur quand sa date de réception avance. Le message est REVÉRIFIÉ (schéma fermé) : un message non conforme n'est jamais affiché.
  Future<void> _lireMonService() async {
    final (_, c) = await _m.commande('GET /mon-service', const {}, const {});
    final j = (c! as Map).cast<String, Object?>();
    final suspendue = (j['suspendue_le'] as num?)?.toInt();
    final dateSuspension = suspendue == null ? null : DateTime.fromMillisecondsSinceEpoch(suspendue);
    if (_suspendue.value != dateSuspension) _suspendue.value = dateSuspension;
    final recu = (j['recu_le'] as num?)?.toInt() ?? 0;
    if (recu == _serviceLuLe) return;
    _serviceLuLe = recu;
    final v = j['vue'];
    if (v is! Map || mobValiderMonService(v).isNotEmpty) {
      _service.value = null;
      return;
    }
    _service.value = VueServiceRecue(vue: mobDecoderMonService(v.cast<String, Object?>()), recuLe: DateTime.fromMillisecondsSinceEpoch(recu));
  }

  /// Les dépôts « Fait » / « Administrer » de CE téléphone : les fiches que la mère a rangées ou renvoyées (« déposée » tant qu'elle n'a rien écrit, puis son verdict), et les dépôts qu'elle a REFUSÉS à
  /// l'arrivée (refus nommé du résultat de l'opération : rien n'est écrit chez elle, donc aucune fiche ne revient). Le plus récent de chaque cible fait foi.
  Future<void> _lireDepotsService(List resultats) async {
    final (_, c) = await _m.commande('GET /liste', const {}, {'collection': 'validationsDeposees'});
    final parCible = <String, ({int le, DepotServiceLu d})>{};
    for (final x in (c! as List)) {
      final data = (((x as Map)['data'] ?? const {}) as Map).cast<String, Object?>();
      if (!mobGenresService.contains(data['genre'])) continue;
      final cle = '${data['cible']}';
      final le = DateTime.tryParse('${data['demandeLe'] ?? ''}')?.millisecondsSinceEpoch ?? 0;
      if (parCible[cle] == null || parCible[cle]!.le <= le) parCible[cle] = (le: le, d: mobDepotServiceLire(data));
    }
    for (final r in resultats) {
      final res = (r as Map);
      if (res['etat'] != 'refusee') continue;
      final lien = (_m.base.meta('service_op:${res['id']}') ?? '').split('#');
      if (lien.length < 2) continue;
      final cle = lien.sublist(0, lien.length - 1).join('#');
      final le = int.tryParse(lien.last) ?? 0;
      if (parCible[cle] == null || parCible[cle]!.le <= le) {
        parCible[cle] = (le: le, d: mobDepotServiceLire({'etat': 'refusee', 'resultatCode': res['code'], 'resultatMotif': res['motif'], 'resultatGeste': res['geste']}));
      }
    }
    final nouvelles = {for (final e in parCible.entries) e.key: e.value.d};
    final anciennes = _depotsService.value;
    final identiques = anciennes.length == nouvelles.length && nouvelles.entries.every((e) => anciennes[e.key]?.texte == e.value.texte && anciennes[e.key]?.etat == e.value.etat);
    if (!identiques) _depotsService.value = nouvelles;
  }

  @override
  Future<void> deposerService({required String genre, required String cible, required String libelle, required String patientCode, String observation = ''}) async {
    if (_suspendue.value != null) throw mobRefusPublicationSuspendue;
    // Le droit d'écrire l'écran ET le geste réservé sont refaits AU GESTE, sur la matrice en force : une commande retirée depuis l'affichage est refusée ; la mère le refait chez elle.
    _droits.exiger(mobEcranMonService);
    final maintenant = DateTime.now().toUtc();
    final depot = mobComposerDepotService(
      genre: genre,
      cible: cible,
      libelle: libelle,
      patientCode: patientCode,
      auteur: agent,
      role: _droits.role ?? '',
      maintenant: maintenant,
      peutExecuter: _droits.peutGeste(gesteExecuterServiceMobile),
      nouvelId: 'VDP-SVC-${(_m.uuid).replaceAll('-', '').substring(0, 6)}-${maintenant.millisecondsSinceEpoch.toRadixString(36)}',
      observation: observation,
    );
    if (depot.refus != null) throw depot.refus!;
    final fiche = depot.fiche!;
    final (statut, corps) = await _m.commande('POST /ecrire', {'type': 'creer', 'collection': 'validationsDeposees', 'fiche': fiche['id'], 'champs': fiche}, const {});
    final c = corps is Map ? corps : const {};
    if (statut >= 400) throw RefusMobile('${c['code'] ?? 'depot_refuse'}', '${c['motif'] ?? 'Le dépôt a été refusé.'}', '${c['geste'] ?? ''}');
    _m.base.poserMeta('service_op:${c['id']}', '$cible#${maintenant.millisecondsSinceEpoch}');
    _depotsService.value = {..._depotsService.value, cible: mobDepotServiceLire(fiche)};
    await actualiser();
  }

  @override
  Future<void> valider({required String famille, required String id, required String libelle, required String motif}) async {
    if (_suspendue.value != null) throw mobRefusPublicationSuspendue;
    final role = _droits.role;
    final maintenant = DateTime.now().toUtc();
    final depot = decisionSigneeDeposerMobile(
      famille: famille,
      id: id,
      libelle: libelle,
      auteur: agent,
      role: role ?? '',
      maintenant: maintenant,
      motif: motif,
      // Le droit est refait AU GESTE, sur la matrice en force : une commande retirée depuis l'affichage est refusée ; la mère le refait chez elle.
      peutADistance: _droits.peutGeste(gesteValiderADistance),
      nouvelId: 'VDP-MOB-${(_m.uuid).replaceAll('-', '').substring(0, 6)}-${maintenant.millisecondsSinceEpoch.toRadixString(36)}',
    );
    if (!depot.ok) throw RefusMobile(depot.refus!.code, depot.refus!.motif, depot.refus!.geste ?? '');
    final fiche = depot.fiche!;
    final (statut, corps) = await _m.commande('POST /ecrire', {'type': 'creer', 'collection': 'validationsDeposees', 'fiche': fiche['id'], 'champs': fiche}, const {});
    final c = corps is Map ? corps : const {};
    if (statut >= 400) throw RefusMobile('${c['code'] ?? 'depot_refuse'}', '${c['motif'] ?? 'Le dépôt de la décision a été refusé.'}', '${c['geste'] ?? ''}');
    _m.base.poserMeta('decision_op:${c['id']}', '$famille|$id|${maintenant.millisecondsSinceEpoch}');
    await actualiser();
  }

  Future<List<FichePatient>> _liste() async {
    final (_, c) = await _m.commande('GET /liste', const {}, {'collection': 'patients'});
    return [for (final x in (c! as List)) FichePatient(id: '${(x as Map)['id']}', champs: ((x['data'] ?? const {}) as Map).cast<String, Object?>())];
  }

  @override
  Future<List<FichePatient>> tournee() => _liste();

  @override
  Future<List<FichePatient>> dossiersCrees() => _liste();

  @override
  Future<String> creerPatient(Map<String, Object?> champs) async {
    // Le droit est refait au GESTE : une commande absente de l'écran ne protège rien, et le droit a pu être retiré depuis l'affichage.
    _droits.exiger('nouveau-dossier');
    final (_, c) = await _m.commande('POST /ecrire', {'type': 'creer', 'collection': 'patients', 'champs': champs}, const {});
    await actualiser();
    return '${(c! as Map)['fiche']}';
  }

  @override
  Future<List<RefusAffiche>> aTraiter() async {
    final (_, c) = await _m.commande('GET /etat', const {}, const {});
    final j = (c! as Map).cast<String, Object?>();
    return [
      for (final r in ((j['a_traiter'] ?? const []) as List))
        RefusAffiche(
            operation: '${(r as Map)['id']}', code: '${r['code'] ?? ''}', motif: '${r['motif'] ?? ''}', geste: '${r['geste'] ?? ''}')
    ];
  }

  // --- ExtensionsMobile (suite du mobile : lot, réglages, orientation) ---------------------------------------------------------------------

  @override
  SourceMobile get source => SourceSync(_m);

  /// L'agent au nom duquel le téléphone signe : l'UTILISATEUR ATTRIBUÉ par la mère quand il y en a un (24/11/2026), sinon le nom saisi à l'appairage.
  @override
  String get agent => utilisateurAttribue?.nom ?? (_m.base.meta('agent') ?? '');

  // --- L'UTILISATEUR ATTRIBUÉ (Direction, 24/11/2026) ---------------------------------------------------------------------------------------------------------------------

  @override
  UtilisateurAttribueMobile? get utilisateurAttribue => UtilisateurAttribueMobile.depuis(_m.base.meta('utilisateur'));

  @override
  bool get codePremiereConnexionEnAttente => (_m.base.meta('code_premiere') ?? '').isNotEmpty && _m.base.meta('code_premiere_consomme') != '1';

  @override
  bool get codePremiereConnexionConsomme => _m.base.meta('code_premiere_consomme') == '1';

  @override
  Future<bool> verifierCodeAppairage(String saisie) => EmpreinteCode.verifier(_m.base.meta('code_premiere'), saisie);

  @override
  Future<void> consommerCodeAppairage() async {
    _m.base.poserMeta('code_premiere_consomme', 1);
    // La mère date la première connexion et la notifie : un message chiffré qui ne porte que sa date (jamais le code ni le mot de passe).
    await _m.commande('POST /premiere-connexion', const {}, const {});
  }

  @override
  Future<String?> appareil() async {
    try {
      final (_, c) = await _m.commande('GET /etat', const {}, const {});
      final u = (c! as Map)['uuid'];
      return u == null ? null : '$u';
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> reinitialiserAppairage() async {
    _m.base.poserMeta('jeton', '');
    _m.base.poserMeta('profil', '');
    _profil = null;
    _soignant = null;
    _droits.definirRole(null);
    _tableau.value = null;
    _suspendue.value = null;
    _decisions.value = const {};
    _tableauLuLe = -1;
    _service.value = null;
    _depotsService.value = const {};
    _serviceLuLe = -1;
    _etat.value = const EtatMobile();
  }

  void arreter() => _minuterie?.cancel();
}
