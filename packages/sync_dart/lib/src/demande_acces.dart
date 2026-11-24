/// LA DEMANDE D'ACCÈS D'UN POSTE FILEUL (décision de la Direction du 24/11/2026 : « demande d'accès approuvée à la mère ; pas d'inscription libre »).
///
/// Un poste NEUF, sans clé de clinique ni jeton, dépose une demande (nom, rôle souhaité, identifiant, EMPREINTE Argon2id du mot de passe) que la mère garde jusqu'à la décision d'un
/// gestionnaire de l'appairage. Le canal, sans aucun secret partagé d'avance :
///
///  * la mère tient une paire X25519 propre à ce canal (table `meta`, jamais diffusée) ; sa clé PUBLIQUE et son empreinte (`kid`, l'« identifiant public de la clinique » à comparer
///    à l'écran) se lisent par `GET /acces/cle` à l'adresse locale de la mère (ou au relais, qui la republie) ;
///  * le poste tire SA paire X25519 par demande ; le secret partagé X25519 → HKDF-SHA256 (sel = clé du poste ‖ clé de la mère, info « sigh-acces-v1 ») → AES-256-GCM, données
///    authentifiées « acces1|kid|id|sens » (le sens empêche de renvoyer à la mère sa propre réponse) ; le clair est bourré par blocs de 512 octets ;
///  * `POST /acces` porte une enveloppe (`id` de la demande, `poste`, `cle_poste`, `iv`, `ct`) dont le clair dit l'opération : `deposer`, `etat`, `annuler`. Pour une demande connue, la
///    mère n'utilise QUE la clé du poste qu'elle a enregistrée au dépôt : seul le poste qui a déposé peut lire la réponse, interroger ou annuler (usurpation impossible sans sa clé
///    privée). La réponse est chiffrée pour lui ; le CODE d'appairage interne émis à l'approbation n'y voyage que chiffré, et il ne sert qu'au poste qui a déposé (`pour_appareil`).
///
/// Menace et limites (écrites dans `docs/modifications/demande-acces-fileul-24-11.md`) : REJEU (id unique : une enveloppe rejouée rend l'état, ne crée rien ; une enveloppe d'une
/// demande close ne la rouvre pas), SPAM (cadence par adresse, taille maximale d'une enveloppe, un seul identifiant en attente par poste, plafond réglé des demandes en attente,
/// blocage de l'expéditeur), USURPATION (la mère ne crée jamais de compte sans décision humaine ; un rôle à privilèges élevés exige le geste réservé et une confirmation renforcée ;
/// l'empreinte de la clinique se compare à l'écran pour ne pas déposer chez une fausse mère).
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart' as c;
import 'package:cryptography/cryptography.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import 'commun.dart';
import 'mere.dart';
import 'reglages_mere.dart';

const String accesVersion = 'acces1';
const String _info = 'sigh-acces-v1';
const int _bloc = 512;

/// La taille maximale du chiffré d'une enveloppe (octets encodés) : une demande tient en moins d'un kilo-octet ; au-delà, refus nommé avant tout déchiffrement.
const int accesTailleMaxChiffre = 8192;

String _b64u(List<int> o) => base64Url.encode(o).replaceAll('=', '');
List<int> _deB64u(String t) => base64Url.decode(base64Url.normalize(t));

/// Une paire X25519 (`privee` : la graine de 32 octets ; ne sort jamais de sa machine).
class PaireAcces {
  PaireAcces(this.privee, this.publique) : kid = accesKid(publique);
  final List<int> privee;
  final List<int> publique;
  final String kid;

  String get publiqueB64 => _b64u(publique);
  Map<String, Object?> versJson() => {'privee': _b64u(privee), 'publique': _b64u(publique)};
  static PaireAcces depuisJson(Map j) => PaireAcces(_deB64u('${j['privee']}'), _deB64u('${j['publique']}'));

  static Future<PaireAcces> nouvelle() async => depuisGraine(List<int>.generate(32, (_) => Random.secure().nextInt(256)));
  static Future<PaireAcces> depuisGraine(List<int> graine) async {
    final kp = await X25519().newKeyPairFromSeed(graine);
    return PaireAcces(await kp.extractPrivateKeyBytes(), (await kp.extractPublicKey()).bytes);
  }
}

/// L'EMPREINTE PUBLIQUE de la clinique pour ce canal : 16 caractères hexadécimaux du SHA-256 de sa clé publique, groupés par quatre à l'écran.
String accesKid(List<int> publique) => c.sha256.convert(publique).toString().substring(0, 16);

/// L'empreinte telle qu'on la lit et la recopie : `ABCD-EF01-2345-6789`.
String accesEmpreinteLisible(String kid) {
  final k = kid.toUpperCase();
  return [for (var i = 0; i < k.length; i += 4) k.substring(i, min(i + 4, k.length))].join('-');
}

/// Normalise une empreinte saisie (tirets, espaces, casse) pour la comparer.
String accesNormaliserEmpreinte(String saisie) => saisie.replaceAll(RegExp(r'[^0-9A-Fa-f]'), '').toLowerCase();

Future<SecretKey> _cle(PaireAcces moi, List<int> autre, {required List<int> clePoste, required List<int> cleMere}) async {
  final s = await X25519().sharedSecretKey(keyPair: await X25519().newKeyPairFromSeed(moi.privee), remotePublicKey: SimplePublicKey(autre, type: KeyPairType.x25519));
  final brut = await s.extractBytes();
  if (brut.every((x) => x == 0)) throw const FormatException('secret partagé nul');
  final k = await Hkdf(hmac: Hmac.sha256(), outputLength: 32).deriveKey(secretKey: SecretKey(brut), nonce: [...clePoste, ...cleMere], info: utf8.encode(_info));
  return SecretKey(await k.extractBytes());
}

List<int> _aad(String kid, String id, String sens) => utf8.encode('$accesVersion|$kid|$id|$sens');

/// Chiffre [clair] de [moi] vers [autre]. [sens] : `p` (poste → mère) ou `m` (mère → poste).
Future<Map<String, Object?>> accesChiffrer(Map<String, Object?> clair,
    {required PaireAcces moi, required List<int> autre, required String kid, required String id, required String sens, required List<int> clePoste, required List<int> cleMere}) async {
  final cle = await _cle(moi, autre, clePoste: clePoste, cleMere: cleMere);
  String corps(String bourrage) => jsonEncode({'v': 1, ...clair, 'bourrage': bourrage});
  final manque = (_bloc - utf8.encode(corps('')).length % _bloc) % _bloc;
  final octets = utf8.encode(corps(' ' * manque));
  final iv = List<int>.generate(12, (_) => Random.secure().nextInt(256));
  final boite = await AesGcm.with256bits().encrypt(octets, secretKey: cle, nonce: iv, aad: _aad(kid, id, sens));
  return {'v': accesVersion, 'kid': kid, 'id': id, 'iv': _b64u(iv), 'ct': _b64u([...boite.cipherText, ...boite.mac.bytes])};
}

/// Déchiffre une enveloppe. Lève [FormatException] nommée : version, forme, authentification.
Future<Map<String, Object?>> accesDechiffrer(Map env,
    {required PaireAcces moi, required List<int> autre, required String kid, required String sens, required List<int> clePoste, required List<int> cleMere}) async {
  if (env['v'] != accesVersion) throw const FormatException('version inconnue');
  if (env['kid'] != kid) throw const FormatException('clé inconnue');
  final List<int> iv, brut;
  try {
    iv = _deB64u('${env['iv']}');
    brut = _deB64u('${env['ct']}');
  } catch (_) {
    throw const FormatException('enveloppe mal formée');
  }
  if (iv.length != 12 || brut.length < 17) throw const FormatException('enveloppe mal formée');
  final cle = await _cle(moi, autre, clePoste: clePoste, cleMere: cleMere);
  final List<int> clair;
  try {
    clair = await AesGcm.with256bits().decrypt(SecretBox(brut.sublist(0, brut.length - 16), nonce: iv, mac: Mac(brut.sublist(brut.length - 16))),
        secretKey: cle, aad: _aad(kid, '${env['id']}', sens));
  } on SecretBoxAuthenticationError {
    throw const FormatException('authentification refusée');
  }
  final j = jsonDecode(utf8.decode(clair));
  if (j is! Map || j['v'] != 1) throw const FormatException('clair inattendu');
  return j.cast<String, Object?>()..remove('bourrage');
}

/// L'adresse de la clinique telle qu'on la tape (mère en réseau local ou relais, `https://` ajouté comme à l'activation de la mère) et son contrôle.
String accesNormaliserAdresse(String saisie) => normaliserAdresseRelais(saisie);
bool accesAdresseValide(String adresse) => adresseRelaisValide(adresse);

Err _errRefus(int statut, RefusAppairage r) => Err(statut, r.code, r.motif, {'geste': r.geste});

// =============================================================================================================================================
// CÔTÉ MÈRE
// =============================================================================================================================================

/// Les demandes d'accès à la mère : table `demandes_acces`, expéditeurs bloqués `acces_bloques`, paire du canal dans `meta`.
class DemandesAccesMere {
  DemandesAccesMere(this.mere);
  final Mere mere;

  /// Les rôles de la matrice EN FORCE (`id`, `label`, `archive`), injectés par le poste qui porte la mère ; `null` : la matrice engendrée `rbac.json` (cherchée comme les droits pair).
  List<Map<String, Object?>> Function()? rolesClinique;

  /// La même injection pour TOUTE mère de ce processus (le poste la pose au démarrage, avant que la mère ne soit activée).
  static List<Map<String, Object?>> Function()? rolesDuPoste;

  bool _pret = false;
  PaireAcces? _paire;
  final Map<String, List<int>> _cadence = {};

  Future<void> _initialiser() async {
    if (_pret) return;
    await mere.base.exec('''CREATE TABLE IF NOT EXISTS demandes_acces (id TEXT PRIMARY KEY, poste TEXT, cle_poste TEXT, nom TEXT, identifiant TEXT, role TEXT, empreinte TEXT, poste_nom TEXT,
        etat TEXT, cree_le BIGINT, origine TEXT, role_accorde TEXT, agent TEXT, motif TEXT, decide_par TEXT, decide_le BIGINT, utilisateur TEXT, code TEXT, code_ref TEXT, vu_le BIGINT)''');
    await mere.base.exec('CREATE TABLE IF NOT EXISTS acces_bloques (poste TEXT PRIMARY KEY, cle_poste TEXT, motif TEXT, par TEXT, le BIGINT)');
    try {
      await mere.base.exec('ALTER TABLE codes ADD COLUMN pour_appareil TEXT');
    } catch (_) {/* déjà présente */}
    // Demande d'accès PAR LE RELAIS : le dernier état publié au relais pour ce poste (la mère ne republie que ce qui a changé).
    try {
      await mere.base.exec('ALTER TABLE demandes_acces ADD COLUMN relais_etat TEXT');
    } catch (_) {/* déjà présente */}
    // Relance du poste demandeur (24/11/2026) : la dernière relance, pour le délai réglé entre deux relances.
    try {
      await mere.base.exec('ALTER TABLE demandes_acces ADD COLUMN relance_le BIGINT');
    } catch (_) {/* déjà présente */}
    final brut = await mere.base.meta('acces_paire');
    if (brut == null || brut.isEmpty) {
      _paire = await PaireAcces.nouvelle();
      await mere.base.poserMeta('acces_paire', jsonEncode(_paire!.versJson()));
    } else {
      _paire = PaireAcces.depuisJson(jsonDecode(brut) as Map);
    }
    _pret = true;
  }

  Future<PaireAcces> paire() async {
    await mere.verrou.executer(_initialiser);
    return _paire!;
  }

  Future<int> _validiteMs() async => await seuilMere(mere.base, daCleValiditeHeures, DateTime.fromMillisecondsSinceEpoch(maintenantMs())) * 3600 * 1000;
  Future<int> _delaiRelanceMs() async => await seuilMere(mere.base, daCleRelanceDelaiMinutes, DateTime.fromMillisecondsSinceEpoch(maintenantMs())) * 60000;

  List<Map<String, Object?>>? _rolesFichier;
  List<Map<String, Object?>> _rolesMatrice() {
    final inj = rolesClinique ?? rolesDuPoste;
    if (inj != null) return inj();
    if (_rolesFichier != null) return _rolesFichier!;
    File? f = mere.cfg.matriceChemin.isEmpty ? null : File(mere.cfg.matriceChemin);
    if (f == null) {
      var d = Directory.current.absolute;
      for (var i = 0; i < 8 && f == null; i++) {
        final x = File('${d.path}/packages/rbac/data/rbac.json');
        if (x.existsSync()) f = x;
        d = d.parent;
      }
    }
    if (f == null || !f.existsSync()) return _rolesFichier = const [];
    return _rolesFichier = [for (final r in ((jsonDecode(f.readAsStringSync()) as Map)['roles'] as List? ?? const [])) (r as Map).cast<String, Object?>()];
  }

  Future<List<Map<String, Object?>>> _fichesRbac() async =>
      [for (final r in await mere.base.select("SELECT data FROM fiches WHERE collection='rbac' AND archive=0")) (jsonDecode(r['data'] as String) as Map).cast<String, Object?>()];

  /// Les rôles proposés EN FORCE à la mère : la matrice, moins les rôles qu'une fiche de rôle de la clinique a archivés.
  Future<List<DaRole>> rolesProposes() async {
    final archives = {
      for (final f in await _fichesRbac())
        if (f['archive'] == true || '${f['statut'] ?? ''}'.startsWith('archiv')) '${f['role'] ?? f['id']}'
    };
    return daRolesProposes(_rolesMatrice(), archives: archives);
  }

  /// Les rôles DEMANDABLES depuis un poste (images 159 à 161) : les rôles proposés moins ceux qui gèrent le système (`daRoleReserveSysteme`, dérivé des gestes). Un tel rôle reste
  /// ACCORDABLE à l'approbation (geste réservé et confirmation renforcée), jamais demandable.
  Future<List<DaRole>> rolesDemandables() async {
    final g = await _gestes();
    return [for (final r in await rolesProposes()) if (!daRoleReserveSysteme(r.id, g)) r];
  }

  Future<DroitsGestes> _gestes() async => DroitsGestes(fiches: await _fichesRbac());

  Future<Set<String>> _identifiantsPris({String? sauf}) async => {
        for (final r in await mere.base.select("SELECT data FROM fiches WHERE collection='$uaCollectionComptes'"))
          '${(jsonDecode(r['data'] as String) as Map)['identifiant'] ?? ''}'.trim(),
        for (final r in await mere.base.select("SELECT id,identifiant FROM demandes_acces WHERE etat=?", [daEtatEnAttente]))
          if (r['id'] != sauf) '${r['identifiant']}',
      }..remove('');

  /// Les demandes en attente échues passent à « expirée » (la ligne reste, RG-14).
  Future<void> _noterExpirees() async {
    final v = await _validiteMs();
    await mere.base.exec('UPDATE demandes_acces SET etat=? WHERE etat=? AND cree_le<?', [daEtatExpiree, daEtatEnAttente, maintenantMs() - v]);
  }

  /// La cadence maximale par adresse d'origine et par minute : le réglage daté `mere.demandesAccesParMinute` (protection contre l'envoi en masse).
  Future<void> _controlerCadence(String origine) async {
    final max = await mere.verrou.executer(() => seuilMere(mere.base, daCleCadenceParMinute, DateTime.fromMillisecondsSinceEpoch(maintenantMs())));
    final t = maintenantMs();
    final l = (_cadence[origine] ??= <int>[])..removeWhere((x) => t - x > 60000);
    if (l.length >= max) {
      throw Err(429, 'cadence_depassee', 'Trop de demandes depuis cette adresse : patienter une minute.', {'geste': 'Réessayer dans une minute'});
    }
    l.add(t);
  }

  /// LES ROUTES : publiques (`GET /acces/cle`, `POST /acces`) et de la console (`/admin/acces/*`, secret d'administration).
  Future<Object?> route(String cle, HttpRequest req, Map<String, Object?> b, Map<String, String> q) async {
    final origine = req.connectionInfo?.remoteAddress.address ?? 'inconnue';
    switch (cle) {
      case 'GET /acces/cle':
        final p = await paire();
        // La mère PUBLIE aussi l'adresse de son relais (si elle en a un) : un poste appairé la range dans sa configuration de clinique (`config-clinique.json`).
        final relais = mere.pont.actif ? mere.adresseRelais : '';
        return {'v': accesVersion, 'kid': p.kid, 'cle': p.publiqueB64, 'empreinte': accesEmpreinteLisible(p.kid), if (relais.isNotEmpty) 'relais': relais};
      case 'POST /acces':
        await _controlerCadence(origine);
        return traiterEnveloppe(b, origine: 'local');
      case 'GET /admin/acces/demandes':
        mere.adminOk(req);
        return mere.verrou.executer(() async {
          await _initialiser();
          await _noterExpirees();
          final p = _paire!;
          return {
            'empreinte': accesEmpreinteLisible(p.kid),
            'validite_s': (await _validiteMs()) ~/ 1000,
            'roles': [for (final r in await rolesProposes()) {'id': r.id, 'libelle': r.libelle}],
            'demandes': [
              for (final r in await mere.base.select(
                  'SELECT id,poste,poste_nom,nom,identifiant,role,etat,cree_le,origine,role_accorde,agent,motif,decide_par,decide_le,utilisateur FROM demandes_acces ORDER BY cree_le DESC LIMIT 200'))
                {...r, 'bloque': (await mere.base.select('SELECT 1 FROM acces_bloques WHERE poste=?', [r['poste']])).isNotEmpty},
            ],
          };
        });
      case 'POST /admin/acces/approuver':
        mere.adminOk(req);
        return mere.verrou.executer(() => approuver(b));
      case 'POST /admin/acces/refuser':
        mere.adminOk(req);
        return mere.verrou.executer(() => refuser(b, bloquer: false));
      case 'POST /admin/acces/bloquer':
        mere.adminOk(req);
        return mere.verrou.executer(() => refuser(b, bloquer: true));
    }
    throw Err(404, 'route_inconnue', 'Route inconnue.');
  }

  /// UNE ENVELOPPE DE POSTE (arrivée en réseau local ou relevée au relais) : déchiffrée, traitée, et la RÉPONSE chiffrée pour ce poste. Une enveloppe illisible est refusée (403)
  /// et comptée au journal technique, sans contenu.
  Future<Map<String, Object?>> traiterEnveloppe(Map<String, Object?> env, {required String origine}) async => (await _traiter(env, origine: origine)).$2;

  /// La réponse EN CLAIR (pour la mère : état, clôture) et CHIFFRÉE (pour le poste).
  Future<(Map<String, Object?>, Map<String, Object?>)> _traiter(Map<String, Object?> env, {required String origine}) async {
    final p = await paire();
    final id = '${env['id'] ?? ''}';
    final poste = '${env['poste'] ?? ''}';
    if (!RegExp(r'^[0-9a-fA-F-]{8,64}$').hasMatch(id) || !RegExp(r'^[0-9a-zA-Z-]{8,64}$').hasMatch(poste)) {
      throw Err(422, 'enveloppe_invalide', 'Enveloppe de demande d’accès mal formée.', {'geste': 'Mettre le poste à jour'});
    }
    if ('${env['ct'] ?? ''}'.length > accesTailleMaxChiffre) throw Err(413, 'enveloppe_trop_grosse', 'Enveloppe de demande d’accès trop grosse.', {'geste': 'Mettre le poste à jour'});
    if (env['kid'] != p.kid) {
      throw _errRefus(409, daRefus(daCliniqueNonReconnue));
    }
    final connue = await mere.verrou.executer(() async {
      await _initialiser();
      final r = await mere.base.select('SELECT poste,cle_poste FROM demandes_acces WHERE id=?', [id]);
      return r.isEmpty ? null : r.first;
    });
    final List<int> clePoste;
    try {
      clePoste = _deB64u('${connue?['cle_poste'] ?? env['cle_poste'] ?? ''}');
      if (clePoste.length != 32) throw const FormatException('clé du poste');
    } catch (_) {
      throw Err(422, 'enveloppe_invalide', 'Clé du poste absente ou mal formée.', {'geste': 'Mettre le poste à jour'});
    }
    if (connue != null && connue['poste'] != poste) throw Err(403, 'enveloppe_invalide', 'Cette demande appartient à un autre poste.', {'geste': 'Déposer sa propre demande'});
    Map<String, Object?> clair;
    try {
      clair = await accesDechiffrer(env, moi: p, autre: clePoste, kid: p.kid, sens: 'p', clePoste: clePoste, cleMere: p.publique);
    } on FormatException catch (e) {
      mere.evenementAsync('alerte', 'acces', 'Enveloppe de demande d’accès illisible (${e.message}) : demande $id, poste $poste');
      throw Err(403, 'enveloppe_invalide', 'Enveloppe de demande d’accès illisible.', {'geste': 'Renvoyer la demande depuis le poste'});
    }
    final reponse = await mere.verrou.executer(() => _operer(id, poste, clePoste, clair, origine: origine));
    return (reponse, await accesChiffrer(reponse, moi: p, autre: clePoste, kid: p.kid, id: id, sens: 'm', clePoste: clePoste, cleMere: p.publique));
  }

  Future<Map<String, Object?>> _etatPour(String id, {bool vu = true}) async {
    final r = (await mere.base.select('SELECT * FROM demandes_acces WHERE id=?', [id])).first;
    final v = await _validiteMs();
    final etat = daEtat(etat: '${r['etat']}', creeLeMs: r['cree_le'] as int, validiteMs: v, maintenantMs: maintenantMs());
    if (etat != r['etat']) await mere.base.exec('UPDATE demandes_acces SET etat=? WHERE id=?', [etat, id]);
    if (vu) await mere.base.exec('UPDATE demandes_acces SET vu_le=? WHERE id=?', [maintenantMs(), id]);
    // PAR LE RELAIS : le poste ne joint jamais la mère en réseau local ; le code ne lui sert qu'avec la CLÉ D'APPAIRAGE (appairage par le relais seul, ADR-0010). Tant que la clé
    // n'est pas émise et le code déclaré au relais, le code ne part pas (le poste ne tenterait pas un appairage local voué à l'échec).
    final parRelais = r['origine'] == accesOrigineRelais;
    final cleAppairage = parRelais && etat == daEtatApprouvee ? await mere.base.meta('cle_code:${r['code_ref']}') : null;
    final codePret = !parRelais || ((cleAppairage ?? '').isNotEmpty && await mere.base.meta('acces_code_declare:${r['code_ref']}') == '1');
    return {
      if (parRelais) 'par_relais': true,
      if (etat == daEtatApprouvee && parRelais && codePret) 'cle': cleAppairage,
      'etat': etat,
      'cree_le': r['cree_le'],
      'relance_le': ?r['relance_le'],
      'relance_delai_s': (await _delaiRelanceMs()) ~/ 1000,
      'expire_le': (r['cree_le'] as int) + v,
      'identifiant': r['identifiant'],
      'role': r['role_accorde'] ?? r['role'],
      if (r['motif'] != null && etat != daEtatApprouvee) 'motif': r['motif'],
      if (etat == daEtatApprouvee) ...{if (codePret) 'code': r['code'], 'utilisateur': r['utilisateur'], 'decide_le': r['decide_le']},
      if (etat == daEtatRefusee || etat == daEtatBloquee) 'decide_le': r['decide_le'],
    };
  }

  Future<Map<String, Object?>> _operer(String id, String poste, List<int> clePoste, Map<String, Object?> clair, {required String origine}) async {
    final op = '${clair['op'] ?? ''}';
    final existe = (await mere.base.select('SELECT etat FROM demandes_acces WHERE id=?', [id])).isNotEmpty;
    switch (op) {
      case 'deposer':
        // REJEU : une demande déjà connue (renvoi du poste, enveloppe rejouée) rend son état ; rien n'est recréé.
        if (existe) return _etatPour(id);
        await _noterExpirees();
        final bloque = (await mere.base.select('SELECT 1 FROM acces_bloques WHERE poste=? OR cle_poste=?', [poste, _b64u(clePoste)])).isNotEmpty;
        final attente = (await mere.base.select('SELECT COUNT(*) AS n FROM demandes_acces WHERE etat=?', [daEtatEnAttente])).first['n'] as int;
        final duPoste = (await mere.base.select('SELECT 1 FROM demandes_acces WHERE etat=? AND poste=?', [daEtatEnAttente, poste])).isNotEmpty;
        final empreinte = clair['empreinte'] is Map ? (clair['empreinte'] as Map).cast<String, Object?>() : null;
        final refus = daControlerDepot(
            nom: '${clair['nom'] ?? ''}',
            identifiant: '${clair['identifiant'] ?? ''}',
            role: '${clair['role'] ?? ''}',
            roles: await rolesDemandables(),
            identifiantsPris: await _identifiantsPris(),
            dejaEnAttentePourCePoste: duPoste,
            enAttente: attente,
            maxEnAttente: await seuilMere(mere.base, daCleMaxEnAttente, DateTime.fromMillisecondsSinceEpoch(maintenantMs())),
            bloque: bloque,
            empreinte: empreinte);
        if (refus != null) {
          await mere.evenement('info', 'acces', 'Demande d’accès refusée au dépôt : ${refus.code} (poste $poste)');
          return {'etat': 'refus_depot', 'code': refus.code, 'motif': refus.motif, 'geste': refus.geste};
        }
        final nom = '${clair['nom']}'.trim();
        final nomPoste = '${clair['poste_nom'] ?? ''}'.trim();
        await mere.base.exec(
            'INSERT INTO demandes_acces(id,poste,cle_poste,nom,identifiant,role,empreinte,poste_nom,etat,cree_le,origine) VALUES(?,?,?,?,?,?,?,?,?,?,?)',
            [id, poste, _b64u(clePoste), nom.length > 120 ? nom.substring(0, 120) : nom, '${clair['identifiant']}'.trim(), '${clair['role']}'.trim(), jsonEncode(empreinte),
              nomPoste.length > 80 ? nomPoste.substring(0, 80) : nomPoste, daEtatEnAttente, maintenantMs(), origine]);
        // RG-12 : le journal d'appairage nomme le demandeur et le rôle souhaité, jamais l'empreinte ; il devient la notification des gestionnaires de l'appairage.
        await mere.journalAppairage(daEvtRecue, ref: id, appareil: poste, etiquette: nomPoste.isEmpty ? null : nomPoste, role: 'fileul', utilisateurLibelle: nom, profil: '${clair['role']}');
        return _etatPour(id);
      case 'etat':
        if (!existe) throw Err(404, 'demande_inconnue', 'Demande d’accès inconnue de la clinique.', {'geste': 'Déposer la demande'});
        return _etatPour(id);
      case 'relancer':
        // RELANCE (« Relancer l'administrateur ») : au plus une par délai réglé, comptée depuis la précédente relance ou le dépôt ; la relance devient une notification à la cloche.
        if (!existe) throw Err(404, 'demande_inconnue', 'Demande d’accès inconnue de la clinique.', {'geste': 'Déposer la demande'});
        final e = await _etatPour(id);
        final r = (await mere.base.select('SELECT nom,role,poste_nom,cree_le,relance_le FROM demandes_acces WHERE id=?', [id])).first;
        final refus = daControlerRelance(
            etat: '${e['etat']}', derniereMs: (r['relance_le'] ?? r['cree_le']) as int?, maintenantMs: maintenantMs(), delaiMs: await _delaiRelanceMs());
        if (refus != null) return {...e, 'refus': {'code': refus.code, 'motif': refus.motif, 'geste': refus.geste}};
        await mere.base.exec('UPDATE demandes_acces SET relance_le=? WHERE id=?', [maintenantMs(), id]);
        await mere.journalAppairage(daEvtRelancee, ref: id, appareil: poste, etiquette: r['poste_nom'], role: 'fileul', utilisateurLibelle: r['nom'], profil: r['role']);
        return _etatPour(id);
      case 'annuler':
        if (!existe) throw Err(404, 'demande_inconnue', 'Demande d’accès inconnue de la clinique.', {'geste': 'Déposer la demande'});
        final e = await _etatPour(id);
        if (e['etat'] == daEtatEnAttente) {
          await mere.base.exec('UPDATE demandes_acces SET etat=?, decide_le=? WHERE id=?', [daEtatAnnulee, maintenantMs(), id]);
          final r = (await mere.base.select('SELECT nom,role,poste_nom FROM demandes_acces WHERE id=?', [id])).first;
          await mere.journalAppairage(daEvtAnnulee, ref: id, appareil: poste, etiquette: r['poste_nom'], role: 'fileul', utilisateurLibelle: r['nom'], profil: r['role']);
        }
        return _etatPour(id);
    }
    throw Err(422, 'operation_inconnue', 'Opération de demande d’accès inconnue.', {'geste': 'Mettre le poste à jour'});
  }

  Future<Map<String, Object?>> _ligne(Map<String, Object?> b) async {
    await _initialiser();
    final r = await mere.base.select('SELECT * FROM demandes_acces WHERE id=?', ['${b['id'] ?? ''}']);
    if (r.isEmpty) throw Err(404, 'demande_inconnue', 'Demande d’accès inconnue.', {'geste': 'Actualiser la liste'});
    return r.first;
  }

  /// APPROUVER : le compte est créé avec l'empreinte reçue (le mot de passe choisi reste valable), le rôle ACCORDÉ (peut différer du rôle souhaité), l'agent rattaché ; un code
  /// d'appairage INTERNE, attribué à ce compte et lié à CE poste, est émis : le poste le reçoit chiffré à sa prochaine interrogation et s'appaire sans saisie.
  Future<Map<String, Object?>> approuver(Map<String, Object?> b) async {
    final d = await _ligne(b);
    final v = await _validiteMs();
    final etat = daEtat(etat: '${d['etat']}', creeLeMs: d['cree_le'] as int, validiteMs: v, maintenantMs: maintenantMs());
    final roleAccorde = '${b['role'] ?? d['role']}'.trim();
    final gestes = await _gestes();
    final comptes = [
      for (final r in await mere.base.select("SELECT data,archive FROM fiches WHERE collection='$uaCollectionComptes'"))
        if ((r['archive'] as int) == 0) (jsonDecode(r['data'] as String) as Map).cast<String, Object?>()
    ];
    final admins = comptes.where((u) => '${u['statut'] ?? 'actif'}' == 'actif' && u['actif'] != false && daRoleEleve('${u['role'] ?? ''}', gestes)).length;
    final roles = await rolesProposes();
    final refus = daControlerApprobation(
        etat: etat,
        roleAccorde: roleAccorde,
        roles: roles,
        eleve: daRoleEleve(roleAccorde, gestes),
        approbateurPeutEleve: gestes.peut('${b['role_approbateur'] ?? ''}', gesteApprouverAccesEleve),
        confirmation: b['confirmation'] as String?,
        identifiant: '${d['identifiant']}',
        identifiantsPris: await _identifiantsPris(sauf: '${d['id']}'),
        administrateursActifs: admins);
    if (refus != null) throw _errRefus(409, refus);
    var rang = 0;
    for (final r in await mere.base.select("SELECT id FROM fiches WHERE collection='$uaCollectionComptes'")) {
      final n = int.tryParse('${r['id']}'.replaceFirst('USR', ''));
      if (n != null && n > rang) rang = n;
    }
    final uid = 'USR${(rang + 1).toString().padLeft(3, '0')}';
    final maintenant = DateTime.fromMillisecondsSinceEpoch(maintenantMs(), isUtc: true);
    final par = '${b['par'] ?? ''}'.trim();
    final emp = (jsonDecode('${d['empreinte']}') as Map).cast<String, Object?>();
    final libRole = roles.firstWhere((r) => r.id == roleAccorde).libelle;
    final mereApp = Appareil('mere', 'mere');
    return mere.base.tx(() async {
      final compte = daFicheCompte(id: uid, nom: '${d['nom']}', identifiant: '${d['identifiant']}', role: roleAccorde, agent: b['agent'] as String?, jour: iso(maintenant).substring(0, 10), par: par);
      final r1 = await mere.traiter({'id': 'acces-${uuid7()}', 'collection': uaCollectionComptes, 'fiche': uid, 'type': 'creer', 'champs': compte, 'hlc': maintenantMs()}, mereApp);
      if (r1['statut'] != 'acceptee') throw Err(409, '${r1['code']}', '${r1['motif']}', {'geste': r1['geste']});
      final ident = accFicheIdentifiant(
          utilisateurId: uid,
          hash: '${emp['hash']}',
          sel: '${emp['sel']}',
          parametres: AccParametresHachage.depuisFiche(emp),
          maintenant: maintenant,
          definiPar: 'Demande d’accès approuvée',
          doitChanger: false,
          renouvellementJours: await seuilMere(mere.base, cleRenouvellementMotDePasse, maintenant));
      // La fiche `identifiants` voyage ATOMIQUE (un seul champ `atome`, comme le pont d'activité l'écrit), sans les compteurs propres au poste.
      final atome = jsonEncode({...ident}..removeWhere((k, _) => const {'echecs', 'verrouJusqua', 'dernierEchecLe', 'dernierSuccesLe'}.contains(k)));
      final r2 = await mere.traiter({'id': 'acces-${uuid7()}', 'collection': uaCollectionEmpreintes, 'fiche': uid, 'type': 'creer', 'champs': {'atome': atome}, 'hlc': maintenantMs()}, mereApp);
      if (r2['statut'] != 'acceptee') throw Err(409, '${r2['code']}', '${r2['motif']}', {'geste': r2['geste']});
      final code = mere.codeAppairage();
      final ref = uuid7();
      final libelle = '${d['nom']} ($libRole)';
      final etiquette = '${d['poste_nom'] ?? ''}'.trim().isEmpty ? 'Poste de ${d['nom']}' : '${d['poste_nom']}';
      await mere.base.exec(
          'INSERT INTO codes(code,etiquette,role,expire,profil,ref,utilisateur,utilisateur_libelle,cree_le,par,pour_appareil) VALUES(?,?,?,?,?,?,?,?,?,?,?)',
          [code, etiquette, 'fileul', maintenantMs() + v, roleAccorde, ref, uid, libelle, maintenantMs(), par.isEmpty ? null : par, d['poste']]);
      final motif = '${b['motif'] ?? ''}'.trim();
      await mere.base.exec('UPDATE demandes_acces SET etat=?, role_accorde=?, agent=?, motif=?, decide_par=?, decide_le=?, utilisateur=?, code=?, code_ref=? WHERE id=?', [
        daEtatApprouvee, roleAccorde, (b['agent'] as String?)?.trim(), motif.isEmpty ? null : motif, par, maintenantMs(), uid, code, ref, d['id']
      ]);
      await mere.journalAppairage(daEvtApprouvee,
          ref: '${d['id']}', appareil: '${d['poste']}', etiquette: etiquette, role: 'fileul', utilisateur: uid, utilisateurLibelle: '${d['nom']}', profil: roleAccorde, par: par, motif: motif);
      return {'ok': true, 'utilisateur': uid, 'role': roleAccorde, 'role_modifie': roleAccorde != d['role']};
    });
  }

  /// REFUSER (motif obligatoire, rendu au poste) ou BLOQUER l'expéditeur (ses demandes suivantes sont refusées, `EXPEDITEUR_BLOQUE`).
  Future<Map<String, Object?>> refuser(Map<String, Object?> b, {required bool bloquer}) async {
    final rm = daControlerRefus(b['motif'] as String?);
    if (rm != null) throw _errRefus(422, rm);
    final d = await _ligne(b);
    final v = await _validiteMs();
    final etat = daEtat(etat: '${d['etat']}', creeLeMs: d['cree_le'] as int, validiteMs: v, maintenantMs: maintenantMs());
    final par = '${b['par'] ?? ''}'.trim();
    final motif = '${b['motif']}'.trim();
    if (!bloquer && etat != daEtatEnAttente) throw _errRefus(409, daRefus(etat == daEtatExpiree ? daDemandeExpiree : daDemandeClose));
    if (etat == daEtatEnAttente) {
      await mere.base.exec('UPDATE demandes_acces SET etat=?, motif=?, decide_par=?, decide_le=? WHERE id=?', [bloquer ? daEtatBloquee : daEtatRefusee, motif, par, maintenantMs(), d['id']]);
    }
    if (bloquer) {
      await mere.base.exec('INSERT INTO acces_bloques(poste,cle_poste,motif,par,le) VALUES(?,?,?,?,?) ON CONFLICT(poste) DO UPDATE SET motif=excluded.motif, par=excluded.par, le=excluded.le',
          [d['poste'], d['cle_poste'], motif, par, maintenantMs()]);
    }
    await mere.journalAppairage(bloquer ? daEvtBloquee : daEvtRefusee,
        ref: '${d['id']}', appareil: '${d['poste']}', etiquette: d['poste_nom'], role: 'fileul', utilisateurLibelle: d['nom'], profil: d['role'], par: par, motif: motif);
    return {'ok': true};
  }

  // -------------------------------------------------------------------------------------------------------------------------------------------
  // PAR LE RELAIS (Direction, 24/11/2026 : « FAUT CRÉER CES ROUTES ») : un poste qui ne joint jamais la mère en réseau local dépose au relais ; la mère publie sa clé, relève, répond.
  // -------------------------------------------------------------------------------------------------------------------------------------------

  /// Ce que la mère publie au relais : la clé PUBLIQUE du canal, l'empreinte lisible, et les RÉGLAGES DATÉS en vigueur qui bornent le relais (validité, plafond des demandes en
  /// attente, cadence par adresse) avec la taille maximale du chiffré. Jamais la clé privée, jamais une demande.
  Future<Map<String, Object?>> publicationRelais() async {
    final p = await paire();
    final jour = DateTime.fromMillisecondsSinceEpoch(maintenantMs());
    return mere.verrou.executer(() async => {
          'v': accesVersion,
          'kid': p.kid,
          'cle': p.publiqueB64,
          'empreinte': accesEmpreinteLisible(p.kid),
          'reglages': {
            'validite_heures': await seuilMere(mere.base, daCleValiditeHeures, jour),
            'max_en_attente': await seuilMere(mere.base, daCleMaxEnAttente, jour),
            'par_minute': await seuilMere(mere.base, daCleCadenceParMinute, jour),
            'taille_max_chiffre': accesTailleMaxChiffre,
          },
        });
  }

  String _publie = '';
  int _publieLe = 0;

  /// Intervalle de rafraîchissement de la publication (un relais remis à neuf ou changé la retrouve) : technique, pas une règle de gestion.
  static const int _rafraichirMs = 60000;

  static const Set<String> _etatsClos = {daEtatApprouvee, daEtatRefusee, daEtatBloquee, daEtatExpiree, daEtatAnnulee, 'refus_depot'};

  /// UN TOUR DU CANAL PAR LE RELAIS (appelé par [Pont.demarrer]) : publier la clé si elle a changé (ou périodiquement), relever les requêtes déposées et y répondre, puis publier
  /// les décisions prises depuis à la console. Le réseau hors du verrou ; une panne du relais laisse tout en place pour le tour suivant (rejeu sans effet).
  Future<void> tourRelais() async {
    try {
      await _tourRelais();
      derniereErreurRelais = null;
    } catch (e) {
      derniereErreurRelais = '$e';
      rethrow;
    }
  }

  /// La dernière erreur d'un tour du canal par le relais (diagnostic ; `null` : le dernier tour a abouti).
  String? derniereErreurRelais;

  Future<void> _tourRelais() async {
    final pont = mere.pont;
    if (!pont.actif) return;
    final pub = await publicationRelais();
    final empreinte = '${mere.adresseRelais}|${enJson(pub)}';
    if (empreinte != _publie || maintenantMs() - _publieLe > _rafraichirMs) {
      await pont.rel('POST', '/mere/acces/cle', pub);
      _publie = empreinte;
      _publieLe = maintenantMs();
    }
    final rel = await pont.rel('GET', '/mere/acces/releve?limite=20');
    for (final x in (rel['demandes'] as List? ?? const [])) {
      final m = (x as Map).cast<String, Object?>();
      final id = '${m['id']}';
      final n = (m['n'] as num).toInt();
      Map<String, Object?> corps;
      try {
        final (clair, chiffre) = await _traiter((m['enveloppe'] as Map).cast<String, Object?>(), origine: accesOrigineRelais);
        final etat = '${clair['etat']}';
        corps = {'id': id, 'n': n, 'reponse': chiffre, 'finale': _etatsClos.contains(etat) && !(etat == daEtatApprouvee && clair['code'] == null)};
        // Une approbation dont le code n'est pas encore prêt (clé d'appairage, déclaration au relais) est publiée par l'étape suivante.
        if (etat != 'refus_depot' && !(etat == daEtatApprouvee && clair['code'] == null)) {
          await mere.verrou.executer(() => mere.base.exec('UPDATE demandes_acces SET relais_etat=? WHERE id=?', [etat, id]));
        }
      } on Err catch (e) {
        // Enveloppe illisible, clé périmée, demande inconnue : le CODE seul part (rien de secret), la demande est close au relais.
        corps = {'id': id, 'n': n, 'erreur': e.code, 'finale': true};
      }
      await pont.rel('POST', '/mere/acces/reponse', corps);
    }
    await _publierDecisions();
  }

  /// Les demandes venues par le relais dont l'état a changé depuis la dernière publication (approuvée, refusée, bloquée, expirée) : la réponse chiffrée pour le poste part au relais.
  /// À l'approbation, la mère tire d'abord une CLÉ D'APPAIRAGE pour le code interne (rangée sous `cle_code:<ref>`, comme « code-relais ») et déclare l'empreinte du code au relais :
  /// le poste s'appairera PAR LE RELAIS SEUL (ADR-0010, `Pont.helloPoste`), sans jamais joindre la mère en réseau local.
  Future<void> _publierDecisions() async {
    final pont = mere.pont;
    final lignes = await mere.verrou.executer(() async {
      await _initialiser();
      await _noterExpirees();
      return mere.base.select("SELECT id, etat, relais_etat, code, code_ref FROM demandes_acces WHERE origine=? AND (relais_etat IS NULL OR relais_etat<>etat)", [accesOrigineRelais]);
    });
    for (final l in lignes) {
      final id = '${l['id']}';
      if (l['etat'] == daEtatApprouvee) {
        final ref = '${l['code_ref']}';
        final code = await mere.verrou.executer(() async {
          final c = await mere.base.select('SELECT code, utilise, expire FROM codes WHERE ref=?', [ref]);
          if (c.isEmpty || (c.first['utilise'] as int) != 0) return null;
          if ((await mere.base.meta('cle_code:$ref') ?? '').isEmpty) {
            await mere.base.poserMeta('cle_code:$ref', base64.encode(List<int>.generate(32, (_) => Random.secure().nextInt(256))));
          }
          return c.first;
        });
        if (code != null && await mere.verrou.executer(() => mere.base.meta('acces_code_declare:$ref')) != '1') {
          await pont.declarerCode(sha256hex('${code['code']}'), profil: 'poste', expireLe: code['expire'] as int);
          await mere.verrou.executer(() => mere.base.poserMeta('acces_code_declare:$ref', '1'));
        }
      }
      final p = await paire();
      final (etat, chiffre) = await mere.verrou.executer(() async {
        final r = (await mere.base.select('SELECT cle_poste FROM demandes_acces WHERE id=?', [id])).first;
        final clair = await _etatPour(id, vu: false);
        final clePoste = _deB64u('${r['cle_poste']}');
        return ('${clair['etat']}', await accesChiffrer(clair, moi: p, autre: clePoste, kid: p.kid, id: id, sens: 'm', clePoste: clePoste, cleMere: p.publique));
      });
      try {
        await pont.rel('POST', '/mere/acces/reponse', {'id': id, 'n': 0, 'reponse': chiffre, 'finale': _etatsClos.contains(etat)});
      } on Err catch (e) {
        // Le relais a nettoyé la demande (échue depuis la rétention) : il n'y a plus personne à prévenir.
        if (e.statut != 404) rethrow;
      }
      await mere.verrou.executer(() => mere.base.exec('UPDATE demandes_acces SET relais_etat=? WHERE id=?', [etat, id]));
    }
  }
}

/// La provenance d'une demande venue par le relais (colonne `origine` de `demandes_acces` ; `local` : réseau local).
const String accesOrigineRelais = 'relais';

// =============================================================================================================================================
// CÔTÉ POSTE
// =============================================================================================================================================

/// LA DEMANDE TELLE QUE LE POSTE LA GARDE (fichier local du poste) : de quoi la renvoyer, l'interroger, l'annuler. L'empreinte du mot de passe n'y reste que tant que la demande n'a pas
/// atteint la clinique ; le CODE d'appairage reçu n'y reste que jusqu'au rattachement.
class DemandeAccesLocale {
  DemandeAccesLocale({
    required this.id,
    required this.poste,
    required this.adresse,
    required this.nom,
    required this.identifiant,
    required this.role,
    required this.paire,
    required this.creeLe,
    this.empreinte,
    this.posteNom = '',
    this.empreinteAttendue = '',
    this.kid,
    this.cleMere,
    this.envoyeeLe,
    this.etat = daEtatNonEnvoyee,
    this.motif = '',
    this.code,
    this.utilisateur,
    this.roleAccorde,
    this.decideLe,
    this.expireLe,
    this.derniereErreur,
    this.parRelais = false,
    this.cleAppairage,
    this.relevee = false,
    this.relanceLe,
    this.relanceDelaiS,
  });

  final String id, poste, adresse, nom, identifiant, role, posteNom, empreinteAttendue;

  /// La dernière relance acceptée par la mère et le délai réglé entre deux relances (rendus avec l'état).
  int? relanceLe, relanceDelaiS;
  final PaireAcces paire;
  final int creeLe;
  Map<String, Object?>? empreinte;
  String? kid, cleMere;
  int? envoyeeLe, decideLe, expireLe;
  String etat, motif;
  String? code, utilisateur, roleAccorde, derniereErreur;

  /// Le CHEMIN choisi à l'écran (comme pour l'appairage) : `false` l'adresse est celle de la mère en réseau local (réponse immédiate) ; `true` celle du RELAIS (la mère relève, la
  /// réponse vient plus tard ; à l'approbation le poste s'appaire par le relais seul, avec la [cleAppairage] reçue chiffrée).
  final bool parRelais;
  String? cleAppairage;

  /// Par le relais : la mère a-t-elle relevé la demande ?
  bool relevee;

  Map<String, Object?> versJson() => {
        'id': id, 'poste': poste, 'adresse': adresse, 'nom': nom, 'identifiant': identifiant, 'role': role, 'poste_nom': posteNom, 'empreinte_attendue': empreinteAttendue,
        'paire': paire.versJson(), 'cree_le': creeLe, 'empreinte': ?empreinte, 'kid': ?kid, 'cle_mere': ?cleMere, 'envoyee_le': ?envoyeeLe, 'etat': etat, 'motif': motif,
        'code': ?code, 'utilisateur': ?utilisateur, 'role_accorde': ?roleAccorde, 'decide_le': ?decideLe, 'expire_le': ?expireLe, 'derniere_erreur': ?derniereErreur,
        if (parRelais) 'par_relais': true, 'cle_appairage': ?cleAppairage, if (relevee) 'relevee': true,
        'relance_le': ?relanceLe, 'relance_delai_s': ?relanceDelaiS,
      };

  static DemandeAccesLocale depuisJson(Map j) => DemandeAccesLocale(
        id: '${j['id']}',
        poste: '${j['poste']}',
        adresse: '${j['adresse']}',
        nom: '${j['nom']}',
        identifiant: '${j['identifiant']}',
        role: '${j['role']}',
        posteNom: '${j['poste_nom'] ?? ''}',
        empreinteAttendue: '${j['empreinte_attendue'] ?? ''}',
        paire: PaireAcces.depuisJson(j['paire'] as Map),
        creeLe: (j['cree_le'] as num).toInt(),
        empreinte: (j['empreinte'] as Map?)?.cast<String, Object?>(),
        kid: j['kid'] as String?,
        cleMere: j['cle_mere'] as String?,
        envoyeeLe: (j['envoyee_le'] as num?)?.toInt(),
        etat: '${j['etat'] ?? daEtatNonEnvoyee}',
        motif: '${j['motif'] ?? ''}',
        code: j['code'] as String?,
        utilisateur: j['utilisateur'] as String?,
        roleAccorde: j['role_accorde'] as String?,
        decideLe: (j['decide_le'] as num?)?.toInt(),
        expireLe: (j['expire_le'] as num?)?.toInt(),
        derniereErreur: j['derniere_erreur'] as String?,
        parRelais: j['par_relais'] == true,
        cleAppairage: j['cle_appairage'] as String?,
        relevee: j['relevee'] == true,
        relanceLe: (j['relance_le'] as num?)?.toInt(),
        relanceDelaiS: (j['relance_delai_s'] as num?)?.toInt(),
      );
}

/// Le JETON DE SUIVI d'une demande déposée au relais : dérivé de la clé privée du poste et de l'identifiant (rien de plus à garder) ; le relais n'en garde que l'empreinte SHA-256
/// et l'exige pour lire l'état, la réponse, ou annuler (pas d'énumération).
String accesJetonSuivi(DemandeAccesLocale d) => _b64u(c.Hmac(c.sha256, d.paire.privee).convert(utf8.encode('sigh-acces-relais|${d.id}')).bytes);

/// Un refus du canal côté poste : nommé (code, motif, geste).
class RefusDemandeAcces implements Exception {
  RefusDemandeAcces(this.refus);
  final RefusAppairage refus;
  @override
  String toString() => refus.toString();
}

/// LE CLIENT DU POSTE : parle à l'adresse saisie (mère en réseau local, ou relais) par `GET /acces/cle` et `POST /acces`. Sans état propre : il met à jour la [DemandeAccesLocale]
/// que l'appelant range.
class ClientDemandeAcces {
  ClientDemandeAcces({this.delai = const Duration(seconds: 8)});
  final Duration delai;

  Future<(int, Map<String, Object?>)> _http(String methode, String url, [Map<String, Object?>? corps]) async {
    final client = HttpClient()..connectionTimeout = delai;
    try {
      final req = await client.openUrl(methode, Uri.parse(url)).timeout(delai);
      if (corps != null) {
        req.headers.contentType = ContentType.json;
        req.write(jsonEncode(corps));
      }
      final rep = await req.close().timeout(delai);
      final texte = await utf8.decoder.bind(rep).join().timeout(delai);
      Object? j;
      try {
        j = texte.isEmpty ? const {} : jsonDecode(texte);
      } catch (_) {
        j = const {};
      }
      return (rep.statusCode, j is Map ? j.cast<String, Object?>() : <String, Object?>{});
    } finally {
      client.close(force: true);
    }
  }

  /// La clé publique et l'empreinte de la clinique à [adresse]. Refus nommé `CLINIQUE_INJOIGNABLE` (réseau) ou `CLINIQUE_NON_RECONNUE` (empreinte saisie différente).
  Future<({String kid, String cle, String relais})> cle(String adresse, {String empreinteAttendue = ''}) async {
    int s;
    Map<String, Object?> j;
    try {
      (s, j) = await _http('GET', '$adresse/acces/cle');
    } catch (e) {
      throw RefusDemandeAcces(daRefus(daCliniqueInjoignable, detail: e.runtimeType.toString()));
    }
    if (s != 200 || j['v'] != accesVersion || j['kid'] is! String || j['cle'] is! String) {
      throw RefusDemandeAcces(daRefus(daCliniqueInjoignable, detail: 'réponse $s'));
    }
    final attendue = accesNormaliserEmpreinte(empreinteAttendue);
    if (attendue.isNotEmpty && attendue != '${j['kid']}'.toLowerCase()) throw RefusDemandeAcces(daRefus(daCliniqueNonReconnue));
    return (kid: '${j['kid']}', cle: '${j['cle']}', relais: '${j['relais'] ?? ''}');
  }

  /// Une opération (`deposer`, `etat`, `annuler`) : la demande [d] est mise à jour (état, motif, code, erreur). Un refus nommé de la clinique au dépôt lève [RefusDemandeAcces] ;
  /// la clinique injoignable aussi (`CLINIQUE_INJOIGNABLE`), la demande restant sur le poste pour un renvoi.
  Future<void> operer(DemandeAccesLocale d, String op, {DateTime? maintenant}) async {
    final t = (maintenant ?? DateTime.now()).millisecondsSinceEpoch;
    try {
      if (d.kid == null || d.cleMere == null) {
        final k = await cle(d.adresse, empreinteAttendue: d.empreinteAttendue);
        d.kid = k.kid;
        d.cleMere = k.cle;
      }
      final cleMere = _deB64u(d.cleMere!);
      final clair = <String, Object?>{
        'op': op,
        't': t,
        if (op == 'deposer') ...{'nom': d.nom, 'identifiant': d.identifiant, 'role': d.role, 'empreinte': d.empreinte, 'poste_nom': d.posteNom},
      };
      if (d.parRelais) return await _parRelais(d, op, t, clair, cleMere, maintenant);
      final env = await accesChiffrer(clair, moi: d.paire, autre: cleMere, kid: d.kid!, id: d.id, sens: 'p', clePoste: d.paire.publique, cleMere: cleMere);
      int s;
      Map<String, Object?> j;
      try {
        (s, j) = await _http('POST', '${d.adresse}/acces', {...env, 'poste': d.poste, 'cle_poste': d.paire.publiqueB64});
      } catch (e) {
        throw RefusDemandeAcces(daRefus(daCliniqueInjoignable, detail: e.runtimeType.toString()));
      }
      if (s == 200 && j['transmis'] == true) {
        // Le RELAIS a gardé l'enveloppe : la mère la relèvera ; aucune réponse n'est encore là.
        if (op == 'deposer' && d.etat == daEtatNonEnvoyee) d.envoyeeLe = t;
        d.derniereErreur = null;
        return;
      }
      if (s != 200) {
        final code = '${j['code'] ?? 'erreur'}';
        if (code == daCliniqueNonReconnue) {
          // La clé de la clinique a changé (réinstallation de la mère) : la demande repartira avec la nouvelle clé.
          d.kid = null;
          d.cleMere = null;
        }
        if (s == 404 && code == 'demande_inconnue' && op != 'deposer' && d.empreinte != null) {
          // La mère ne connaît pas (ou plus) cette demande : elle est redéposée telle quelle (même identifiant : un rejeu ne crée rien).
          return await operer(d, 'deposer', maintenant: maintenant);
        }
        throw RefusDemandeAcces(daRefus(code, detail: '${j['motif'] ?? ''}'));
      }
      final r = await accesDechiffrer(j, moi: d.paire, autre: cleMere, kid: d.kid!, sens: 'm', clePoste: d.paire.publique, cleMere: cleMere);
      if (r['etat'] == 'refus_depot') {
        throw RefusDemandeAcces(RefusAppairage('${r['code']}', '${r['motif']}', '${r['geste']}'));
      }
      _appliquer(d, r, t);
    } on RefusDemandeAcces catch (e) {
      d.derniereErreur = e.refus.code;
      rethrow;
    } on FormatException catch (e) {
      d.derniereErreur = daCliniqueNonReconnue;
      throw RefusDemandeAcces(daRefus(daCliniqueNonReconnue, detail: e.message));
    }
  }

  /// Une réponse DÉCHIFFRÉE de la mère appliquée à la demande (réseau local ou relais).
  void _appliquer(DemandeAccesLocale d, Map<String, Object?> r, int t) {
    d.derniereErreur = null;
    d.envoyeeLe ??= t;
    d.etat = '${r['etat'] ?? d.etat}';
    d.motif = '${r['motif'] ?? ''}';
    d.expireLe = (r['expire_le'] as num?)?.toInt() ?? d.expireLe;
    d.decideLe = (r['decide_le'] as num?)?.toInt() ?? d.decideLe;
    d.roleAccorde = r['role'] as String? ?? d.roleAccorde;
    d.relanceLe = (r['relance_le'] as num?)?.toInt() ?? d.relanceLe;
    d.relanceDelaiS = (r['relance_delai_s'] as num?)?.toInt() ?? d.relanceDelaiS;
    if (r['refus'] is Map) {
      final x = (r['refus'] as Map).cast<String, Object?>();
      throw RefusDemandeAcces(RefusAppairage('${x['code']}', '${x['motif']}', '${x['geste']}'));
    }
    if (d.etat == daEtatApprouvee) {
      d.code = r['code'] as String?;
      d.utilisateur = r['utilisateur'] as String?;
      if (r['cle'] is String) d.cleAppairage = r['cle'] as String;
    }
    // La demande est à la clinique : l'empreinte n'a plus à rester sur le poste.
    if (d.etat != daEtatNonEnvoyee) d.empreinte = null;
  }

  /// LE CHEMIN PAR LE RELAIS (le poste ne joint jamais la mère en réseau local) : `POST /acces` (dépôt), `POST /acces/etat` (état et dernière réponse chiffrée pour ce poste),
  /// `POST /acces/annuler`. Chaque appel porte le JETON DE SUIVI ([accesJetonSuivi]). La mère relève et répond à son rythme : un dépôt accepté laisse la demande « en attente » ;
  /// une réponse arrivée est déchiffrée comme en réseau local. L'empreinte du mot de passe reste sur le poste jusqu'à la première réponse de la mère (un relais remis à neuf
  /// reçoit alors le même dépôt, même identifiant : rejeu sans effet à la mère).
  Future<void> _parRelais(DemandeAccesLocale d, String op, int t, Map<String, Object?> clair, List<int> cleMere, DateTime? maintenant) async {
    final jeton = accesJetonSuivi(d);
    Future<(int, Map<String, Object?>)> appel(String chemin, Map<String, Object?> corps) async {
      try {
        return await _http('POST', '${d.adresse}$chemin', corps);
      } catch (e) {
        throw RefusDemandeAcces(daRefus(daCliniqueInjoignable, detail: e.runtimeType.toString()));
      }
    }

    RefusDemandeAcces refus(int s, Map<String, Object?> j) {
      final code = '${j['code'] ?? 'erreur'}';
      if (code == daCliniqueNonReconnue) {
        d.kid = null;
        d.cleMere = null;
      }
      return RefusDemandeAcces(daRefus(code, detail: '${j['motif'] ?? 'réponse $s'}'));
    }

    if (op == 'etat') {
      final (s, j) = await appel('/acces/etat', {'id': d.id, 'jeton': jeton});
      if (s == 404 && j['code'] == 'demande_inconnue' && d.empreinte != null) return _parRelais(d, 'deposer', t, {...clair, 'op': 'deposer', 'nom': d.nom, 'identifiant': d.identifiant, 'role': d.role, 'empreinte': d.empreinte, 'poste_nom': d.posteNom}, cleMere, maintenant);
      if (s != 200) throw refus(s, j);
      d.derniereErreur = null;
      d.relevee = j['relevee'] == true;
      if (j['reponse'] is Map) {
        final r = await accesDechiffrer(j['reponse'] as Map, moi: d.paire, autre: cleMere, kid: d.kid!, sens: 'm', clePoste: d.paire.publique, cleMere: cleMere);
        if (r['etat'] == 'refus_depot') {
          // Refus au dépôt, rendu par la mère après sa relève : la demande est close, le motif s'affiche (« Nouvelle demande »).
          d.etat = daEtatRefusee;
          d.motif = '${r['motif'] ?? ''} ${r['geste'] ?? ''}'.trim();
          d.decideLe = t;
          d.empreinte = null;
          return;
        }
        _appliquer(d, r, t);
      } else if (j['erreur'] is String) {
        final e = daRefus('${j['erreur']}');
        if (j['erreur'] == daCliniqueNonReconnue) {
          d.kid = null;
          d.cleMere = null;
        }
        d.etat = daEtatRefusee;
        d.motif = '${e.motif} ${e.geste}'.trim();
        d.decideLe = t;
      } else if (j['expiree'] == true) {
        d.etat = daEtatExpiree;
      } else {
        d.expireLe = (j['expire_le'] as num?)?.toInt() ?? d.expireLe;
      }
      return;
    }
    final env = await accesChiffrer(clair, moi: d.paire, autre: cleMere, kid: d.kid!, id: d.id, sens: 'p', clePoste: d.paire.publique, cleMere: cleMere);
    final corps = {...env, 'poste': d.poste, 'cle_poste': d.paire.publiqueB64, 'jeton': jeton};
    final (s, j) = await appel(op == 'annuler' ? '/acces/annuler' : '/acces', corps);
    if (s != 200) throw refus(s, j);
    d.derniereErreur = null;
    if (op == 'deposer') {
      // Le RELAIS garde l'enveloppe : la mère la relèvera ; d'ici là la demande est « en attente » (sa réponse arrivera par `etat`).
      d.envoyeeLe ??= t;
      if (d.etat == daEtatNonEnvoyee) d.etat = daEtatEnAttente;
    } else if (op == 'annuler') {
      d.etat = daEtatAnnulee;
    }
  }
}
