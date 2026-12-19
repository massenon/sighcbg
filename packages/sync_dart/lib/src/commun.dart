/// Outils communs au moteur de synchronisation : arguments, JSON, hachage, identifiants, base locale.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart' as c;
import 'package:sigh_domaine/sigh_domaine.dart' show seuilSeme, cleDelaiReponseRelais;
import 'package:sqlite3/sqlite3.dart';

/// `--nom=valeur` → valeur (ou le défaut).
String arg(List<String> args, String nom, String defaut) {
  for (final a in args) {
    if (a.startsWith('--$nom=')) return a.substring(nom.length + 3);
  }
  return defaut;
}

String sha256hex(String s) => c.sha256.convert(utf8.encode(s)).toString();

/// Le NUMÉRO DE VERSION du protocole de synchronisation (entier de 1 à 9999, décision U 9 du 23/11/2026). C'est LA source : la mère le PUBLIE dans ses indicateurs de battement
/// (`protocole`), le relais l'accepte et l'affiche, rien d'autre ne l'écrit. À augmenter quand le format des enveloppes, du journal ou des rangs change d'une façon qui ne se lit pas
/// à l'ancienne ; ne jamais le recopier ailleurs.
const int versionProtocole = 1;

final Random _alea = Random.secure();
String hexAlea(int octets) => List.generate(octets, (_) => _alea.nextInt(256).toRadixString(16).padLeft(2, '0')).join();

/// UUID v7 : horodatage en millisecondes (48 bits) puis hasard — l'ordre alphabétique suit l'ordre de création.
String uuid7() {
  final b = List<int>.generate(16, (_) => _alea.nextInt(256));
  final t = DateTime.now().millisecondsSinceEpoch;
  for (var i = 0; i < 6; i++) {
    b[i] = (t >> (8 * (5 - i))) & 0xff;
  }
  b[6] = (b[6] & 0x0f) | 0x70;
  b[8] = (b[8] & 0x3f) | 0x80;
  final h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
}

int maintenantMs() => DateTime.now().millisecondsSinceEpoch;

/// Normalise pour comparer comme JavaScript : un double entier vaut l'entier (`1.0` s'écrit `1`).
Object? norm(Object? v) {
  if (v is double && v.isFinite && v == v.truncateToDouble() && v.abs() < 9e15) return v.toInt();
  if (v is Map) return v.map((k, x) => MapEntry(k, norm(x)));
  if (v is List) return v.map(norm).toList();
  return v;
}

/// `JSON.stringify` à la JavaScript.
String enJson(Object? v) => jsonEncode(norm(v));

/// `+x` : conversion numérique JavaScript (« » et null donnent 0, le reste non numérique NaN → 0 ici).
num nb(Object? v) {
  if (v is num) return v;
  if (v is String) return num.tryParse(v.trim()) ?? 0;
  return 0;
}

/// Erreur nommée du protocole : statut HTTP + corps `{code, motif, …}`.
class Err implements Exception {
  Err(this.statut, this.code, [this.motif = '', Map<String, Object?>? extra])
      : corps = {'code': code, 'motif': motif, ...?extra};
  final int statut;
  final String code;
  final String motif;
  final Map<String, Object?> corps;
  @override
  String toString() => 'Err($statut, $code, $motif)';
}

/// Ouvre une base SQLite, CHIFFRÉE quand [cle] (hexadécimal, 256 bits) est fournie (SQLite3 Multiple Ciphers, ChaCha20-Poly1305 : le moteur est celui du hook
/// `sqlite3: source: sqlite3mc` du `pubspec.yaml`). Une base EN CLAIR d'avant (poste mis à jour) est chiffrée SUR PLACE à la première ouverture. Une clé fausse
/// est un refus nommé, jamais une base lue de travers. Sans clé (`''`) : SQLite ordinaire (bancs d'essai, développement).
Database ouvrirSqlite(String chemin, [String cle = '']) {
  if (chemin == ':memory:') return sqlite3.openInMemory();
  final f = File(chemin);
  var clair = false;
  if (f.existsSync() && f.lengthSync() >= 16) {
    final tete = f.openSync()..setPositionSync(0);
    final b = tete.readSync(16);
    tete.closeSync();
    clair = String.fromCharCodes(b.sublist(0, 15)) == 'SQLite format 3';
  }
  final db = sqlite3.open(chemin);
  if (cle.isEmpty) return db;
  try {
    if (clair) {
      db.execute("PRAGMA hexrekey = '$cle'");
    } else {
      db.execute("PRAGMA hexkey = '$cle'");
    }
    db.select('SELECT count(*) FROM sqlite_master');
  } catch (e) {
    db.dispose();
    throw StateError('Base chiffrée illisible ($chemin) : clé incorrecte ou base altérée.');
  }
  return db;
}

/// Base locale SQLite : méta-données, transactions (la plus extérieure décide).
class Base {
  Base(String chemin, [String cle = '']) : db = ouvrirSqlite(chemin, cle) {
    try {
      db.execute('PRAGMA journal_mode = WAL');
      db.execute('PRAGMA busy_timeout = 5000');
      db.execute('CREATE TABLE IF NOT EXISTS meta (k TEXT PRIMARY KEY, v TEXT)');
    } catch (_) {
      // Une ouverture refusée (ex. base chiffrée ouverte sans clé) ne laisse pas la connexion ouverte : sous Windows elle verrouillerait le fichier.
      db.dispose();
      rethrow;
    }
  }

  final Database db;
  int _profondeur = 0;

  String? meta(String k, [String? defaut]) {
    final r = db.select('SELECT v FROM meta WHERE k=?', [k]);
    return r.isEmpty ? defaut : r.first['v'] as String?;
  }

  int metaInt(String k, [int defaut = 0]) => int.tryParse(meta(k) ?? '') ?? defaut;

  void poserMeta(String k, Object? v) =>
      db.execute('INSERT INTO meta(k,v) VALUES(?,?) ON CONFLICT(k) DO UPDATE SET v=excluded.v', [k, '$v']);

  T tx<T>(T Function() f) {
    if (_profondeur > 0) return f();
    _profondeur++;
    db.execute('BEGIN IMMEDIATE');
    try {
      final r = f();
      db.execute('COMMIT');
      return r;
    } catch (e) {
      db.execute('ROLLBACK');
      rethrow;
    } finally {
      _profondeur--;
    }
  }

  ResultSet select(String sql, [List<Object?> p = const []]) => db.select(sql, p);
  void exec(String sql, [List<Object?> p = const []]) => db.execute(sql, p);
  int get dernierId => db.lastInsertRowId;
}

/// Lit un corps JSON de requête HTTP (vide → `{}`).
///
/// ROBUSTESSE (10/12/2026) : un client qui coupe PENDANT l'envoi du corps fait échouer la lecture (`HttpException: Connection closed while receiving data`). Cette erreur devient un
/// refus nommé (`Err(400, 'corps_interrompu')`) : l'appelant la lit DANS son `try` et répond proprement (ou constate que le client est parti) ; elle ne remonte jamais jusqu'à la zone
/// du serveur, où elle tuait le processus — la mère comprise.
Future<Map<String, Object?>> corpsJson(HttpRequest req) async {
  final String texte;
  try {
    texte = await utf8.decoder.bind(req).join();
  } catch (e) {
    throw Err(400, 'corps_interrompu', 'Le corps de la requête n’a pas pu être lu en entier (client parti pendant l’envoi ?) : $e', {'geste': 'Renvoyer la requête'});
  }
  if (texte.trim().isEmpty) return {};
  try {
    final j = jsonDecode(texte);
    return j is Map ? j.cast<String, Object?>() : {};
  } catch (_) {
    return {};
  }
}

Future<void> repondre(HttpRequest req, int statut, Object? corps) async {
  final octets = utf8.encode(enJson(corps));
  req.response
    ..statusCode = statut
    ..headers.contentType = ContentType.json
    ..headers.contentLength = octets.length
    ..add(octets);
  await req.response.close();
}

/// DÉLAI D'UNE RÉPONSE du relais (millisecondes). 1,5 s ne laissait aucune marge à un relais d'essai (serveur intégré de PHP : une requête à la fois, ~0,7 s chacune) ni à un
/// hébergement mutualisé au premier appel : le téléphone et la mère concluaient « réseau » alors que le relais répondait. La connexion garde son délai court (relais éteint : refus immédiat).
/// Depuis le 24/11/2026 (« rien en dur ») : c'est le RÉGLAGE de la clinique `relais.delaiReponseMs` (définition du domaine, défaut et bornes). Ici, sa valeur d'attente, lue de la
/// définition ; la mère relit la version en vigueur dans sa base ([Mere.delaiRelaisMs]), le téléphone reçoit la valeur injectée ([ConfigMobile.delaiReponseRelaisMs]).
int delaiReponseRelaisDefautMs() => seuilSeme(cleDelaiReponseRelais);

/// L'adresse du relais telle qu'on la tape : « relais.exemple.bj » suffit (https:// ajouté) ; `http://hôte:port` est gardée telle quelle (essai en réseau local). Vide : vide.
String normaliserAdresseRelais(String saisie) {
  final s = saisie.trim().replaceAll(RegExp(r'/+$'), '');
  if (s.isEmpty) return '';
  return RegExp(r'^[a-zA-Z][a-zA-Z0-9+.-]*://').hasMatch(s) ? s : 'https://$s';
}

/// L'adresse d'un relais est-elle utilisable (http ou https, un hôte) ?
bool adresseRelaisValide(String adresse) => RegExp(r'^https?://[^\s/:]+(:\d{1,5})?(/[^\s]*)?$').hasMatch(adresse);

/// Annonce au processus parent (le banc) que le serveur écoute : une ligne `PRET <port>` sur la sortie standard.
void annoncerPret(int port) {
  stdout.writeln('PRET $port');
}
