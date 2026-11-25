// OUTILS DES ESSAIS DE PARCOURS (25/11/2026, `docs/guides/ESSAIS-DE-PARCOURS.md`) : le VRAI relais Laravel (`php -S` sur un port libre, base SQLite jetable, migrations),
// un mandataire HTTP qu'on coupe (réseau local ou Internet tombé), l'appel HTTP brut, l'attente d'un ÉTAT (jamais un délai fixe) et la recherche d'un secret en clair dans un
// journal. Ce fichier n'est pas un essai (pas de suffixe `_test`) : les essais `parcours_*_test.dart` l'importent.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// L'appel HTTP brut (JSON) : rend le statut sous `statut` et le corps décodé à côté.
Future<Map<String, Object?>> appelerHttp(String methode, String url, {Map<String, String> entetes = const {}, Object? corps}) async {
  // Le banc de widgets remplace le client HTTP par un faux (réponses 400) dès qu'un `testWidgets` est au fichier : ces essais parlent aux VRAIS services.
  HttpOverrides.global = null;
  final c = HttpClient()..connectionTimeout = const Duration(seconds: 3);
  try {
    final req = await c.openUrl(methode, Uri.parse(url));
    req.headers.contentType = ContentType.json;
    entetes.forEach(req.headers.set);
    if (corps != null) req.add(utf8.encode(jsonEncode(corps)));
    final rep = await req.close();
    final t = await utf8.decoder.bind(rep).join();
    final j = t.isEmpty || !t.trimLeft().startsWith('{') ? <String, Object?>{} : (jsonDecode(t) as Map).cast<String, Object?>();
    return {'statut': rep.statusCode, ...j};
  } finally {
    c.close(force: true);
  }
}

/// Attend qu'une CONDITION devienne vraie (état observé), avec une échéance large ; [tour] est rejoué à chaque passage (un cycle de fileul, par exemple).
Future<void> attendreEtat(FutureOr<bool> Function() ok, String pourquoi, {int secondes = 60, Future<void> Function()? tour}) async {
  final fin = DateTime.now().add(Duration(seconds: secondes));
  while (!await ok()) {
    if (DateTime.now().isAfter(fin)) fail('délai dépassé : $pourquoi');
    if (tour != null) await tour();
    await Future<void>.delayed(const Duration(milliseconds: 120));
  }
}

/// Aucun des [secrets] n'apparaît EN CLAIR dans [texte] (journal d'un serveur, journal technique, audit). Un secret vide ne prouve rien : il est écarté.
void sansSecretEnClair(String texte, Iterable<String> secrets, String ou) {
  for (final s in secrets) {
    if (s.length < 6) continue;
    expect(texte.contains(s), isFalse, reason: 'secret en clair dans $ou');
  }
}

/// Le VRAI relais (même lancement que `mere_activee_a_chaud_relais_e2e_test.dart` et `packages/sync_dart/test/appairage_e2e_relais_test.dart`).
class RelaisPhp {
  RelaisPhp._(this.port, this._proc, this.dossier, this.journal, this.secretMere);
  final int port;
  final Process _proc;
  final Directory dossier;
  final StringBuffer journal;
  final String secretMere;
  String get url => 'http://127.0.0.1:$port';
  String get base => '${dossier.path}${Platform.pathSeparator}relais.sqlite';

  /// Raison d'ignorer les essais (PHP absent, `apps/web/vendor` absent), ou `null`.
  static String? indisponible() {
    if (!File('../web/vendor/autoload.php').existsSync()) return 'apps/web/vendor absent (composer install, ou copie du dépôt principal)';
    try {
      return Process.runSync('php', ['-v'], runInShell: true).exitCode == 0 ? null : 'php introuvable';
    } catch (_) {
      return 'php introuvable';
    }
  }

  /// Chemin d'un cache propre à l'instance, RELATIF à `apps/web` (Laravel ne tient pour absolu qu'un chemin commençant par « / »).
  static String _cache(Directory web, Directory dossier, String nom) {
    final abs = '${dossier.path}${Platform.pathSeparator}caches${Platform.pathSeparator}$nom'.replaceAll('\\', '/');
    final w = web.resolveSymbolicLinksSync().replaceAll('\\', '/').replaceAll(RegExp(r'/+$'), '');
    final a = abs.split('/'), b = w.split('/');
    if (a.first.toLowerCase() != b.first.toLowerCase()) return abs;
    var i = 0;
    while (i < a.length && i < b.length && a[i].toLowerCase() == b[i].toLowerCase()) {
      i++;
    }
    return [for (var k = i; k < b.length; k++) '..', ...a.sublist(i)].join('/');
  }

  /// [seuilBattementMs] : au-delà, une mère qui ne bat plus est « silencieuse » (crochet du banc, `RELAIS_BANC`).
  static Future<RelaisPhp> lancer({required String secretMere, int seuilBattementMs = 6000}) async {
    HttpOverrides.global = null;
    final web = Directory('../web').absolute;
    final dossier = Directory.systemTemp.createTempSync('relais-parcours-');
    final base = '${dossier.path}${Platform.pathSeparator}relais.sqlite';
    File(base).createSync();
    final caches = '${dossier.path}${Platform.pathSeparator}caches';
    Directory('$caches${Platform.pathSeparator}vues').createSync(recursive: true);
    final env = <String, String>{
      ...Platform.environment,
      'APP_KEY': 'base64:${base64.encode(List.generate(32, (i) => i + 11))}',
      'APP_ENV': 'local',
      'APP_DEBUG': 'false',
      'DB_CONNECTION': 'sqlite',
      'DB_DATABASE': base,
      'SESSION_DRIVER': 'array',
      'CACHE_STORE': 'array',
      'QUEUE_CONNECTION': 'sync',
      'LOG_CHANNEL': 'stderr',
      'RELAIS_SECRET_MERE': secretMere,
      'RELAIS_BANC': '1',
      'RELAIS_SEUIL_BATTEMENT_MS': '$seuilBattementMs',
      'RELAIS_SAUVEGARDES_DIR': '${dossier.path}${Platform.pathSeparator}sauvegardes',
      'RELAIS_TOTP_FICHIER_SECOURS': '${dossier.path}${Platform.pathSeparator}totp.txt',
      'APP_PACKAGES_CACHE': _cache(web, dossier, 'packages.php'),
      'APP_SERVICES_CACHE': _cache(web, dossier, 'services.php'),
      'APP_CONFIG_CACHE': _cache(web, dossier, 'config.php'),
      'APP_ROUTES_CACHE': _cache(web, dossier, 'routes.php'),
      'APP_EVENTS_CACHE': _cache(web, dossier, 'events.php'),
      'VIEW_COMPILED_PATH': '$caches${Platform.pathSeparator}vues',
    };
    final m = await Process.run('php', ['artisan', 'migrate', '--force', '--no-interaction'], workingDirectory: web.path, environment: env, runInShell: true);
    if (m.exitCode != 0) throw StateError('migration du relais impossible : ${m.stderr}${m.stdout}');
    final journal = StringBuffer();
    for (var tentative = 0; tentative < 8; tentative++) {
      final s = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final port = s.port;
      await s.close();
      final proc = await Process.start('php', ['-S', '127.0.0.1:$port', '-t', '.', '${web.path}/vendor/laravel/framework/src/Illuminate/Foundation/resources/server.php'],
          workingDirectory: '${web.path}/public', environment: env);
      var mort = false;
      unawaited(proc.exitCode.then((_) => mort = true));
      proc.stdout.transform(utf8.decoder).listen(journal.write);
      proc.stderr.transform(utf8.decoder).listen(journal.write);
      final r = RelaisPhp._(port, proc, dossier, journal, secretMere);
      for (var i = 0; i < 100 && !mort; i++) {
        try {
          if ((await appelerHttp('GET', '${r.url}/up'))['statut'] == 200) {
            await Future<void>.delayed(const Duration(milliseconds: 100));
            if (!mort) return r;
            break;
          }
        } catch (_) {/* pas encore */}
        await Future<void>.delayed(const Duration(milliseconds: 150));
      }
      if (!mort) {
        proc.kill();
        break;
      }
    }
    throw StateError('le relais PHP ne démarre pas : $journal');
  }

  /// Les chemins `/mere/...` reçus par le relais (journal du routeur de `php -S`).
  List<String> cheminsMere() => [for (final m in RegExp(r'\[(?:GET|POST)\] URI: (/mere/[a-z/_-]+)').allMatches('$journal')) m.group(1)!];

  /// Une requête SQL en lecture sur la base SQLite du relais (par PHP : PDO), une ligne par enregistrement, colonnes séparées par « | ».
  String lireBase(String sql) {
    final lecteur = File('${dossier.path}${Platform.pathSeparator}lire.php')
      ..writeAsStringSync(r'<?php $p=new PDO("sqlite:".$argv[1]); foreach($p->query($argv[2]) as $l) { $v=[]; foreach($l as $k=>$x) if(!is_int($k)) $v[]=$x; echo implode(" | ",$v),"\n"; }');
    final r = Process.runSync('php', [lecteur.path, base, sql], stdoutEncoding: utf8, stderrEncoding: utf8);
    if (r.exitCode != 0) throw StateError('lecture de la base du relais impossible : ${r.stderr}');
    return '${r.stdout}';
  }

  Future<void> arreter() async {
    _proc.kill();
    await Future<void>.delayed(const Duration(milliseconds: 200));
    try {
      dossier.deleteSync(recursive: true);
    } catch (_) {/* fichier tenu par Windows */}
  }
}

/// Un mandataire HTTP vers [cible] qu'on COUPE (réseau local ou Internet tombé) : connexion acceptée puis fermée net, comme un câble débranché.
class Mandataire {
  Mandataire._(this._serveur, this.cible);
  final HttpServer _serveur;
  /// Mutable : une mère redémarrée écoute sur un autre port, le poste garde la même adresse (celle du mandataire).
  String cible;
  bool coupe = false;
  int requetes = 0;
  final HttpClient _c = HttpClient();
  String get url => 'http://127.0.0.1:${_serveur.port}';
  int get port => _serveur.port;

  static Future<Mandataire> lancer(String cible) async {
    final s = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final m = Mandataire._(s, cible);
    s.listen(m._servir);
    return m;
  }

  Future<void> _servir(HttpRequest req) async {
    requetes++;
    if (coupe) {
      try {
        (await req.response.detachSocket()).destroy();
      } catch (_) {}
      return;
    }
    try {
      final corps = await req.fold<List<int>>(<int>[], (a, b) => a..addAll(b));
      final r = await _c.openUrl(req.method, Uri.parse('$cible${req.uri}'));
      req.headers.forEach((nom, valeurs) {
        if (const {'host', 'content-length', 'connection', 'transfer-encoding'}.contains(nom)) return;
        for (final v in valeurs) {
          r.headers.add(nom, v);
        }
      });
      r.add(corps);
      final rep = await r.close();
      req.response.statusCode = rep.statusCode;
      req.response.headers.contentType = rep.headers.contentType ?? ContentType.json;
      await req.response.addStream(rep);
      await req.response.close();
    } catch (_) {
      try {
        (await req.response.detachSocket()).destroy();
      } catch (_) {}
    }
  }

  Future<void> arreter() async {
    await _serveur.close(force: true);
    _c.close(force: true);
  }
}
