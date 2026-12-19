/// LE CANAL LOCAL CHIFFRÉ ENTRE LA MÈRE ET UN POSTE FILEUL (décision de l'utilisateur du 10/12/2026, V-SEC-1012-RESEAU-LOCAL).
///
/// Jusqu'ici le trajet direct sur le réseau de la clinique était en HTTP CLAIR : opérations, champs (secrets compris), configuration et jeton `Bearer` se lisaient sur le réseau.
/// Désormais TOUT échange fileul → mère passe par une seule route, `POST /sync/local`, dans la MÊME enveloppe que celle du relais (`Enveloppes` : AES-256-GCM, nonce de 12 octets,
/// données authentifiées `id|appareil|dir|n`) ; aucun certificat, aucun second chiffrement. Le clair de l'enveloppe porte la requête entière : méthode, chemin (avec sa requête),
/// corps, jeton d'appareil, format des données (`x-sigh-schema`). La réponse revient dans une enveloppe de même `id`, sens `local_vers_poste` (une enveloppe ne se renvoie pas
/// à son expéditeur, ni d'une requête à une autre).
///
/// LA CLÉ :
///  * appareil APPAIRÉ (mode `jeton`) : dérivée de l'empreinte de son jeton, que la mère garde déjà (`appareils.jeton_hash`) et que le poste calcule de son jeton —
///    `SHA-256("sigh-local-v1|" ‖ empreinte)` : propre à l'appareil, changée à chaque renouvellement du jeton, jamais transmise ;
///  * APPAIRAGE (mode `code`) : dérivée du code d'appairage à usage unique, par Argon2id (4 Mio, 3 passes : une écoute du réseau ne permet pas d'essayer les codes à bas coût),
///    sel = `SHA-256("sigh-appairage-local|" ‖ uuid du poste)` tronqué à 16 octets. La mère essaie les seuls codes de poste ouverts.
/// L'enveloppe d'appairage rapporte au poste, chiffrés, son jeton ET la clé de la clinique (celle qui chiffre les secrets de configuration et les scans).
///
/// Un poste d'une version antérieure, qui parle en clair, est REFUSÉ en nommant (`enveloppe_requise`, 426) avec le geste « mettre à jour ce poste » : la mère n'accepte plus le clair.
library;

import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart' as cr;
import 'package:cryptography/cryptography.dart' show Argon2id;

import 'commun.dart' show sha256hex, uuid7, enJson;
import 'pont.dart' show Enveloppes;

/// La route unique du canal local chiffré.
const String cheminCanalLocal = '/sync/local';

/// Les sens de l'enveloppe locale (données authentifiées).
const String dirLocalVersMere = 'local_vers_mere';
const String dirLocalVersPoste = 'local_vers_poste';

/// Le refus d'une requête de poste en clair.
const String codeEnveloppeRequise = 'enveloppe_requise';

/// Les routes d'un poste fileul : elles n'existent plus qu'à l'intérieur du canal chiffré.
const Set<String> cheminsDuCanalLocal = {'/appairage', '/renouveler', '/sync/push', '/sync/pull', '/sync/plage', '/sync/bail', '/sync/ack-resync', '/sync/relais', '/sync/cle-clinique', '/sync/contact-editeur'};

/// La route [chemin] est-elle une route de poste, à n'accepter que chiffrée ?
bool cheminExigeEnveloppe(String chemin) => cheminsDuCanalLocal.contains(chemin) || chemin.startsWith('/sync/fichier/');

/// La clé du canal d'un appareil appairé, d'après l'EMPREINTE de son jeton (celle que la mère garde).
List<int> cleCanalDuJetonHash(String jetonHash) => cr.sha256.convert(utf8.encode('sigh-local-v1|$jetonHash')).bytes;

/// L'empreinte du jeton `uuid.secret` (même calcul que la mère : SHA-256 hexadécimal du secret).
String empreinteJeton(String jeton) {
  final i = jeton.indexOf('.');
  return sha256hex(i < 0 ? jeton : jeton.substring(i + 1));
}

/// La clé du canal pendant l'APPAIRAGE, dérivée du code (Argon2id).
Future<List<int>> cleCanalDuCode(String code, String uuid) async {
  final sel = cr.sha256.convert(utf8.encode('sigh-appairage-local|$uuid')).bytes.sublist(0, 16);
  final k = await Argon2id(parallelism: 1, memory: 4096, iterations: 3, hashLength: 32).deriveKeyFromPassword(password: code, nonce: sel);
  return k.extractBytes();
}

/// La clé de la clinique en hexadécimal (64 caractères), depuis sa forme base64 (celle du service de la mère).
String cleCliniqueHex(String base64Cle) => [for (final o in base64.decode(base64Cle)) o.toRadixString(16).padLeft(2, '0')].join();

/// UN APPEL DANS LE CANAL LOCAL, hors du moteur du fileul (outils et essais : un appareil « brut » qui parle au protocole) : même enveloppe, même règle de clé que `Fileul.canalLocal`.
/// [base] : l'adresse de la mère ; [uuid] : l'appareil ; [code] (appairage) ou [jeton] (appareil appairé). Rend `(statut, corps)` ; [brut] reçoit, s'il est donné, chaque corps HTTP
/// tel qu'il a circulé (pour prouver qu'il ne porte aucun clair).
Future<(int, Map<String, Object?>)> appelCanalLocal(String base, String uuid, String methode, String chemin,
    {Map<String, Object?>? corps, String? jeton, String? code, String? schema, void Function(String)? brut}) async {
  final id = uuid7();
  final env = Enveloppes(code != null ? await cleCanalDuCode(code, uuid) : cleCanalDuJetonHash(empreinteJeton(jeton ?? '')));
  final charge = <String, Object?>{'m': methode, 'c': chemin, if (corps != null) 'b': corps, if (jeton != null && jeton.isNotEmpty) 'j': jeton, if (schema != null) 's': schema};
  final texteEnvoye = enJson({...await env.chiffrer(charge, id: id, appareil: uuid, dir: dirLocalVersMere, n: 0), 'mode': code != null ? 'code' : 'jeton'});
  brut?.call(texteEnvoye);
  final c = HttpClient();
  try {
    final req = await c.postUrl(Uri.parse('$base$cheminCanalLocal'));
    req.headers.contentType = ContentType.json;
    req.add(utf8.encode(texteEnvoye));
    final rep = await req.close();
    final texte = await utf8.decoder.bind(rep).join();
    brut?.call(texte);
    final j = texte.trim().startsWith('{') ? (jsonDecode(texte) as Map).cast<String, Object?>() : <String, Object?>{};
    if (rep.statusCode != 200 || j['ct'] == null) return (rep.statusCode, j);
    final r = await env.dechiffrer(j);
    final corpsR = r['corps'];
    return ((r['statut'] as num?)?.toInt() ?? 500, corpsR is Map ? corpsR.cast<String, Object?>() : <String, Object?>{});
  } finally {
    c.close(force: true);
  }
}
