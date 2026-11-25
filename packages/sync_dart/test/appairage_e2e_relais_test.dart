// APPAIRAGE DE BOUT EN BOUT (24/11/2026) : la Direction constate « on n'arrive pas à appairer un poste ni le mobile ; rien ne s'enregistre dans le tableau ».
// Ce test rejoue la chaîne RÉELLE : une vraie mère (ce paquet), le VRAI relais Laravel (`php -S`, base SQLite jetable), un vrai fileul et le moteur du mobile.
// Il est ignoré (avec la raison) quand PHP ou `apps/web/vendor` manquent ; la mère seule est éprouvée plus bas sans relais.
@Timeout(Duration(minutes: 3))
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:sigh_domaine/sigh_domaine.dart' show hosServicesDeSoins;
import 'package:sigh_sync/src/fileul.dart';
import 'package:sigh_sync/src/mere.dart';
import 'package:sigh_sync/src/mobile.dart';
import 'package:test/test.dart';

const secretMere = 'secret-essai-appairage';

Future<Map<String, Object?>> appeler(String methode, String url, {Map<String, String> entetes = const {}, Object? corps}) async {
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

/// Le VRAI relais : migré, servi par le serveur intégré de PHP depuis `public/` (comme `php artisan serve`, mais en lisant les variables d'environnement).
class RelaisPhp {
  RelaisPhp(this.port, this._proc, this.dossier, [this._env = const {}, this._web = '']);
  final int port;
  final Process _proc;
  final Directory dossier;
  final Map<String, String> _env;
  final String _web;
  String get url => 'http://127.0.0.1:$port';

  /// Une commande artisan de CE relais (même base, mêmes variables) : la tâche planifiée du cron, jouée à la main par l'essai.
  Future<ProcessResult> artisan(List<String> args) => Process.run('php', ['artisan', ...args], workingDirectory: _web, environment: _env, runInShell: true);

  static String? indisponible() {
    final web = Directory('../../apps/web');
    if (!File('${web.path}/vendor/autoload.php').existsSync()) return 'apps/web/vendor absent (composer install)';
    final r = Process.runSync('php', ['-v'], runInShell: true);
    return r.exitCode == 0 ? null : 'php introuvable';
  }

  /// OPcache chargé pour le serveur de PHP s'il est livré (une requête passe de ~250 ms à ~30 ms sous Windows) ; sinon rien.
  static List<String>? _opcache;
  static List<String> opcache() => _opcache ??= Process.runSync(
              'php', ['-d', 'zend_extension=opcache', '-d', 'opcache.enable_cli=1', '-r', 'exit(function_exists("opcache_get_status") ? 0 : 1);'],
              runInShell: true)
          .exitCode ==
      0
      ? const ['-d', 'zend_extension=opcache', '-d', 'opcache.enable_cli=1']
      : const [];

  /// Chemin d'un cache PROPRE à l'instance, relatif à `apps/web` (Laravel ne tient pour absolu qu'un chemin commençant par « / »).
  static String _cache(Directory web, Directory dossier, String nom) {
    final abs = '${dossier.path}${Platform.pathSeparator}caches${Platform.pathSeparator}$nom'.replaceAll('\\', '/');
    final w = web.resolveSymbolicLinksSync().replaceAll('\\', '/').replaceAll(RegExp(r'/+$'), '');
    final a = abs.split('/'), b = w.split('/');
    if (a.isEmpty || b.isEmpty || a.first.toLowerCase() != b.first.toLowerCase()) return abs; // autre lecteur : absolu
    var i = 0;
    while (i < a.length && i < b.length && a[i].toLowerCase() == b[i].toLowerCase()) {
      i++;
    }
    return [for (var k = i; k < b.length; k++) '..', ...a.sublist(i)].join('/');
  }

  /// STABILITÉ EN PARALLÈLE (24/11/2026) : aucun état partagé entre deux relais d'essai (caches de Laravel, vues
  /// compilées, fichier de secours TOTP dans le dossier jetable de l'instance : jamais `apps/web/bootstrap/cache`, dont
  /// les `rename()` simultanés échouaient sous Windows) ; port tiré du système au dernier moment, et un autre si PHP
  /// meurt (port pris entre-temps) ; le port rendu est celui où CE serveur, toujours vivant, répond.
  static Future<RelaisPhp> lancer({Map<String, String> plus = const {}}) async {
    final web = Directory('../../apps/web').absolute;
    final dossier = Directory.systemTemp.createTempSync('relais-appairage-');
    final base = '${dossier.path}${Platform.pathSeparator}relais.sqlite';
    File(base).createSync();
    Directory('${dossier.path}${Platform.pathSeparator}caches${Platform.pathSeparator}vues').createSync(recursive: true);
    final env = <String, String>{
      ...Platform.environment,
      'APP_KEY': 'base64:${base64.encode(List.generate(32, (i) => i + 1))}',
      'APP_ENV': 'local',
      'APP_DEBUG': 'false',
      'DB_CONNECTION': 'sqlite',
      'DB_DATABASE': base,
      'SESSION_DRIVER': 'array',
      'CACHE_STORE': 'array',
      'QUEUE_CONNECTION': 'sync',
      'LOG_CHANNEL': 'stderr',
      'RELAIS_SECRET_MERE': secretMere,
      'RELAIS_SAUVEGARDES_DIR': '${dossier.path}${Platform.pathSeparator}sauvegardes',
      'RELAIS_TOTP_FICHIER_SECOURS': '${dossier.path}${Platform.pathSeparator}totp-reinitialiser.txt',
      'APP_PACKAGES_CACHE': _cache(web, dossier, 'packages.php'),
      'APP_SERVICES_CACHE': _cache(web, dossier, 'services.php'),
      'APP_CONFIG_CACHE': _cache(web, dossier, 'config.php'),
      'APP_ROUTES_CACHE': _cache(web, dossier, 'routes.php'),
      'APP_EVENTS_CACHE': _cache(web, dossier, 'events.php'),
      'VIEW_COMPILED_PATH': '${dossier.path}${Platform.pathSeparator}caches${Platform.pathSeparator}vues',
      ...plus,
    };
    final m = await Process.run('php', ['artisan', 'migrate', '--force', '--no-interaction'], workingDirectory: web.path, environment: env, runInShell: true);
    if (m.exitCode != 0) throw StateError('migration du relais impossible : ${m.stderr}${m.stdout}');
    final journal = StringBuffer();
    for (var tentative = 0; tentative < 8; tentative++) {
      final s = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final port = s.port;
      await s.close();
      final proc = await Process.start(
          'php', [...opcache(), '-S', '127.0.0.1:$port', '-t', '.', '${web.path}/vendor/laravel/framework/src/Illuminate/Foundation/resources/server.php'],
          workingDirectory: '${web.path}/public', environment: env, runInShell: false);
      var mort = false;
      unawaited(proc.exitCode.then((_) => mort = true));
      proc.stdout.transform(utf8.decoder).listen(journal.write);
      proc.stderr.transform(utf8.decoder).listen(journal.write);
      final r = RelaisPhp(port, proc, dossier, env, web.path);
      for (var i = 0; i < 100 && !mort; i++) {
        try {
          if ((await appeler('GET', '${r.url}/up'))['statut'] == 200) {
            await Future<void>.delayed(const Duration(milliseconds: 100));
            if (!mort) return r; // répondu ET vivant : c'est bien CE serveur qui tient le port
            break;
          }
        } catch (_) {/* pas encore */}
        await Future<void>.delayed(const Duration(milliseconds: 150));
      }
      if (!mort) {
        proc.kill();
        break; // vivant mais muet : inutile d'essayer un autre port
      }
      // PHP est sorti (port pris entre le tirage et le lancement) : on tire un autre port.
    }
    throw StateError('le relais PHP ne démarre pas : $journal');
  }

  Future<void> arreter() async {
    _proc.kill();
    await Future<void>.delayed(const Duration(milliseconds: 200));
    try {
      dossier.deleteSync(recursive: true);
    } catch (_) {/* fichier tenu par Windows */}
  }
}

void main() {
  final raison = RelaisPhp.indisponible();
  RelaisPhp? relais;
  late Mere mere;
  late String admin;
  final cle = base64.encode(List.filled(32, 9));

  Future<Map<String, Object?>> chez(String methode, String chemin, [Object? corps]) =>
      appeler(methode, 'http://127.0.0.1:${mere.portEcoute}$chemin', entetes: {'x-admin': 'adm-essai'}, corps: corps);

  Future<Map<String, Object?>?> appareilDe(String uuid) async {
    final e = await chez('GET', '/admin/etat');
    for (final a in (e['appareils'] as List)) {
      if ((a as Map)['uuid'] == uuid) return a.cast<String, Object?>();
    }
    return null;
  }

  setUpAll(() async {
    if (raison != null) return;
    relais = await RelaisPhp.lancer();
  });
  tearDownAll(() async => relais?.arreter());

  setUp(() async {
    if (raison != null) return;
    admin = 'adm-essai';
    mere = await Mere.creer(ConfigMere(port: 0, dbChemin: ':memory:', admin: admin, relais: relais!.url, secretRelais: secretMere, cleBase64: cle));
    await mere.demarrer();
  });
  tearDown(() async {
    if (raison != null) return;
    await mere.arreter();
  });

  group('mobile : adresse du relais et refus nommés (sans PHP)', () {
    test('une adresse http://… saisie sur le téléphone est acceptée, rangée et utilisée ; une adresse invalide ou un relais éteint sont refusés en le disant', () async {
      final faux = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => faux.close(force: true));
      faux.listen((req) async {
        req.response.headers.contentType = ContentType.json;
        req.response.write(req.uri.path == '/appairage' ? '{"jeton":"u.s"}' : '{}');
        await req.response.close();
      });
      final m = Mobile(ConfigMobile(port: 0, relais: 'https://relais.exemple.bj', dbChemin: ':memory:'));
      final (st, j) = await m.commande('POST /appairer', {'code': 'ABCD2345', 'cle': cle, 'relais': 'http://127.0.0.1:${faux.port}/'}, const {});
      expect(st, 200, reason: '$j');
      expect(m.base.meta('relais'), 'http://127.0.0.1:${faux.port}', reason: 'l\'adresse saisie est rangée sans « / » final et sert ensuite à tous les appels');
      expect(m.adresseRelais, 'http://127.0.0.1:${faux.port}');
      final invalide = Mobile(ConfigMobile(port: 0, relais: 'https://relais.exemple.bj', dbChemin: ':memory:'));
      final (st2, j2) = await invalide.commande('POST /appairer', {'code': 'ABCD2345', 'cle': cle, 'relais': 'ftp://x'}, const {});
      expect(st2, 422);
      expect((j2 as Map)['code'], 'adresse_relais_invalide');
      final eteint = Mobile(ConfigMobile(port: 0, relais: 'http://127.0.0.1:1', dbChemin: ':memory:'));
      final (st3, j3) = await eteint.commande('POST /appairer', {'code': 'ABCD2345', 'cle': cle}, const {});
      expect(st3, 503);
      expect((j3 as Map)['code'], 'relais_injoignable');
      expect(j3['geste'], isNotEmpty);
      expect(eteint.base.meta('jeton') ?? '', isEmpty, reason: 'un appairage refusé ne laisse aucun jeton');
    });
  });

  group('relais réel', skip: raison, () {
    test('POST /mere/code sans empreinte est REFUSÉ (le relais ne répond plus {ok:true} sans rien enregistrer)', () async {
      final r = await appeler('POST', '${relais!.url}/mere/code', entetes: {'x-mere': secretMere}, corps: <String, Object?>{});
      expect(r['statut'], 422, reason: 'un code sans empreinte ne peut pas être appairé : le dire, pas répondre ok');
      expect(r['code'], 'hash_invalide');
    });

    test('un MOBILE : code émis à la mère, saisi sur le téléphone, la ligne apparaît dans le tableau de la mère avec son profil', () async {
      final code = await chez('POST', '/admin/code-mobile', {'etiquette': 'Tel Infirmier', 'profil': 'soignant', 'fonction': 'infirmier', 'service': hosServicesDeSoins().first});
      expect(code['code'], isA<String>(), reason: '$code');
      final m = Mobile(ConfigMobile(port: 0, relais: relais!.url, dbChemin: ':memory:'));
      final (st, j) = await m.commande('POST /appairer', {'code': code['code'], 'cle': code['cle']}, const {});
      expect(st, 200, reason: '$j');
      Map<String, Object?>? ligne;
      for (var i = 0; i < 20 && ligne == null; i++) {
        await m.cycle();
        ligne = await appareilDe(m.uuid);
        if (ligne == null) await Future<void>.delayed(const Duration(milliseconds: 250));
      }
      expect(ligne, isNotNull,
          reason: 'l\'appareil appairé au relais doit figurer au tableau des appareils de la mère (mobile : erreur=${m.derniereErreur} horsLigne=${m.horsLigne} '
              'envois=${m.base.select('SELECT n,depose FROM envois').toList()} ; alertes mère=${mere.pont.alertes})');
      expect(ligne!['role'], 'mobile');
      expect(ligne['profil'], 'soignant');
      expect(ligne['fonction'], 'infirmier');
      expect(ligne['etat'], 'actif');
      expect(ligne['appaire_le'], isNotNull);
      for (var i = 0; i < 25 && m.base.meta('profil') == null; i++) {
        await m.cycle();
        await Future<void>.delayed(const Duration(milliseconds: 150));
      }
      expect(m.base.meta('profil'), 'soignant', reason: 'le téléphone reçoit son profil de la mère à sa première connexion (erreur=${m.derniereErreur} curseur=${m.base.meta('curseur_n')} alertes=${m.alertes} mère=${mere.pont.alertes})');
      expect(m.base.meta('fonction'), 'infirmier');
    });

    test('un MOBILE : le code sert UNE fois ; un code inconnu est refusé en le nommant', () async {
      final code = await chez('POST', '/admin/code-mobile', {'etiquette': 'Tel A', 'profil': 'reception'});
      final a = Mobile(ConfigMobile(port: 0, relais: relais!.url, dbChemin: ':memory:'));
      expect((await a.commande('POST /appairer', {'code': code['code'], 'cle': cle}, const {})).$1, 200);
      final b = Mobile(ConfigMobile(port: 0, relais: relais!.url, dbChemin: ':memory:'));
      final (st, j) = await b.commande('POST /appairer', {'code': code['code'], 'cle': cle}, const {});
      expect(st, 403);
      expect((j as Map)['code'], 'code_utilise');
      final (st2, j2) = await b.commande('POST /appairer', {'code': 'ZZZZZZZZ', 'cle': cle}, const {});
      expect(st2, 403);
      expect((j2 as Map)['code'], 'code_invalide');
    });

    test('un POSTE fileul : code émis, saisi sur le fileul, la ligne apparaît dans le tableau avec son profil', () async {
      final code = await chez('POST', '/admin/code', {'etiquette': 'Poste Caisse', 'role': 'fileul', 'profil': 'caisse_pharmacie'});
      expect(code['code'], isA<String>(), reason: '$code');
      final f = Fileul(ConfigFileul(port: 0, mere: 'http://127.0.0.1:${mere.portEcoute}', dbChemin: ':memory:'));
      final (st, j) = await f.commande('POST /appairer', {'code': code['code']}, const {});
      expect(st, 200, reason: '$j');
      final ligne = await appareilDe(f.uuid);
      expect(ligne, isNotNull, reason: 'le poste appairé doit figurer au tableau de la mère');
      expect(ligne!['role'], 'fileul');
      expect(ligne['etat'], 'actif');
      expect(ligne['profil'], 'caisse_pharmacie', reason: 'le profil du code est enregistré avec le poste');
    });

    test('un POSTE : code expiré, code déjà utilisé, code inconnu : refus nommés ; la liste du tableau garde les codes en attente', () async {
      final code = await chez('POST', '/admin/code', {'etiquette': 'Poste B', 'role': 'fileul', 'profil': 'comptable'});
      final etat = await chez('GET', '/admin/etat');
      final attente = (etat['codes'] as List?) ?? const [];
      expect(attente, hasLength(1), reason: 'un code émis et pas encore saisi figure au tableau « En attente d\'appairage »');
      expect((attente.first as Map)['profil'], 'comptable');
      expect((attente.first as Map).containsKey('code'), isFalse, reason: 'le code lui-même ne se relit jamais');
      final f = Fileul(ConfigFileul(port: 0, mere: 'http://127.0.0.1:${mere.portEcoute}', dbChemin: ':memory:'));
      expect((await f.commande('POST /appairer', {'code': code['code']}, const {})).$1, 200);
      final g = Fileul(ConfigFileul(port: 0, mere: 'http://127.0.0.1:${mere.portEcoute}', dbChemin: ':memory:'));
      final (st, j) = await g.commande('POST /appairer', {'code': code['code']}, const {});
      expect(st, 403);
      expect((j as Map)['code'], 'code_utilise');
      expect(((await chez('GET', '/admin/etat'))['codes'] as List), isEmpty, reason: 'un code utilisé n\'est plus en attente');
    });

    // LA QUESTION DE LA DIRECTION (24/11/2026) : « la mère configure le personnel et les utilisateurs système, émet un code attribué à un utilisateur ; une fois le fileul connecté,
    // il télécharge ses réglages par la synchronisation ». Chaîne réelle : vraie mère, VRAI relais Laravel (`php -S`), vrai fileul, moteur du mobile.
    test('APPAIRAGE ATTRIBUÉ de bout en bout : code poste attribué à un utilisateur, le fileul télécharge configuration, comptes, rôles, paramètres et référentiels ; mobile attribué via le relais ; journal et refus', () async {
      // La configuration de la clinique, posée à la mère (comme la publie le poste mère) : comptes, identifiants hachés, rôles, paramètres, référentiel, identité.
      var n = 0;
      for (final (col, id, champs) in [
        ('utilisateurs', 'USR002', {'nomComplet': 'Awa Caisse', 'role': 'caissier', 'statut': 'actif'}),
        ('utilisateurs', 'USR007', {'nomComplet': 'Ines Soins', 'role': 'infirmier', 'statut': 'actif', 'employeId': 'PER7'}),
        ('identifiants', 'USR002', {'hash': 'h', 'sel': 's'}),
        ('rbac', 'caissier', {'role': 'caissier', 'droitsGestes': <String, Object?>{}}),
        ('parametres', 'caisse.x@2026-01-01@1', {'cle': 'caisse.x', 'valeur': 1}),
        ('specialites', 'S1', {'nom': 'Pharmacie'}),
        ('installationClinique', 'identite', {'nom': 'Clinique d’essai'}),
      ]) {
        await mere.journaliser({'id': 'cfg-e2e-${n++}', 'collection': col, 'fiche': id, 'type': 'creer', 'hlc': 1}, champs, 'mere');
        // Les comptes voyagent par l'INSTANTANÉ DE COMPTES (24/11/2026), lu dans les fiches de la mère.
        await mere.ecrire(col, id, Fiche(champs, const {}, false));
      }
      final code = await chez('POST', '/admin/code', {'etiquette': 'Caisse 2', 'role': 'fileul', 'profil': 'caissier', 'utilisateur': 'USR002', 'utilisateur_libelle': 'Awa Caisse (Caissier)', 'par': 'admin'});
      expect(code['statut'], 200, reason: '$code');
      // Le chemin PAR DÉFAUT (`les_deux`, décision du 24/11/2026) : la mère répond en réseau local, c'est lui qui sert ; le relais en secours est éprouvé par `fileul_relais_e2e_test.dart`.
      final f = Fileul(ConfigFileul(port: 0, mere: 'http://127.0.0.1:${mere.portEcoute}', dbChemin: ':memory:'));
      final (st, j) = await f.commande('POST /appairer', {'code': code['code']}, const {});
      expect(st, 200, reason: '$j');
      expect(f.utilisateurPoste, 'USR002', reason: 'le poste reçoit l’utilisateur système attribué : il n’ouvrira de session que pour lui');
      expect(f.profilPoste, 'caissier');
      // PREMIÈRE CONNEXION : le fileul tire de la MÈRE (HTTP en réseau local, `GET /sync/pull`) ; le relais n'est pas sur ce chemin.
      await f.echangerMaintenant(tirerAussi: true);
      final recus = {for (final r in f.base.select('SELECT collection FROM confirme')) r['collection']};
      expect(recus, containsAll(['utilisateurs', 'identifiants', 'rbac', 'parametres', 'specialites', 'installationClinique']));
      final ligne = await appareilDe(f.uuid);
      expect(ligne!['utilisateur_libelle'], 'Awa Caisse (Caissier)');
      // Un mobile : code attribué, déclaré au relais (empreinte seule), saisi sur le téléphone ; la mère le relève PAR LE RELAIS.
      final cm = await chez('POST', '/admin/code-mobile', {'etiquette': 'Tel Inf', 'profil': 'soignant', 'fonction': 'infirmier', 'service': hosServicesDeSoins().first, 'utilisateur': 'USR007', 'utilisateur_libelle': 'Ines Soins (Infirmier)'});
      expect(cm['statut'], 200, reason: '$cm');
      final m = Mobile(ConfigMobile(port: 0, relais: relais!.url, dbChemin: ':memory:'));
      expect((await m.commande('POST /appairer', {'code': cm['code'], 'cle': cm['cle']}, const {})).$1, 200);
      Map<String, Object?>? lm;
      for (var i = 0; i < 20 && lm == null; i++) {
        await m.cycle();
        lm = await appareilDe(m.uuid);
        if (lm == null) await Future<void>.delayed(const Duration(milliseconds: 250));
      }
      expect(lm, isNotNull, reason: 'le mobile appairé figure au tableau (alertes mère=${mere.pont.alertes})');
      expect(lm!['utilisateur_libelle'], 'Ines Soins (Infirmier)');
      // L'UTILISATEUR ATTRIBUÉ AU TÉLÉPHONE (24/11/2026) : la bienvenue porte son identité (nom, rôle, agent ; jamais une empreinte) ; le poste attribué ne détient que SON compte.
      Map? ident0;
      for (var i = 0; i < 20 && ident0 == null; i++) {
        await m.cycle();
        final (_, em) = await m.commande('GET /etat', const {}, const {});
        ident0 = (em! as Map)['utilisateur'] as Map?;
        if (ident0 == null) await Future<void>.delayed(const Duration(milliseconds: 250));
      }
      final ident = ident0!.cast<String, Object?>();
      expect((ident['id'], ident['nom'], ident['role'], ident['agent']), ('USR007', 'Ines Soins', 'infirmier', 'PER7'));
      expect({for (final r in f.base.select("SELECT id FROM confirme WHERE collection='utilisateurs'")) r['id']}, {'USR002'}, reason: 'le poste attribué ne reçoit pas le compte du téléphone');
      // La PREMIÈRE CONNEXION sur le téléphone (code consommé, mot de passe local défini) : un message chiffré PAR LE RELAIS, sans secret ; la mère la date et la notifie.
      expect((await m.commande('POST /premiere-connexion', const {}, const {})).$1, 200);
      Map<String, Object?>? pc;
      for (var i = 0; i < 20; i++) {
        await m.cycle();
        pc = await appareilDe(m.uuid);
        if (pc?['premiere_connexion'] != null) break;
        await Future<void>.delayed(const Duration(milliseconds: 250));
      }
      expect(pc!['premiere_connexion'], isA<int>(), reason: 'la mère a relevé la première connexion du téléphone');
      expect(pc['mdp_defini'], 1);
      // Un second fileul qui rejoue le code : refus nommé ET journalisé.
      final g = Fileul(ConfigFileul(port: 0, mere: 'http://127.0.0.1:${mere.portEcoute}', dbChemin: ':memory:'));
      expect((await g.commande('POST /appairer', {'code': code['code']}, const {})).$1, 403);
      final journal = [for (final e in ((await chez('GET', '/admin/appairage/journal'))['evenements'] as List)) (e as Map)['type']];
      expect(journal, containsAllInOrder(['code_emis', 'appareil_appaire', 'code_emis', 'appareil_appaire', 'premiere_connexion', 'appairage_echec']));
      expect(jsonEncode(await chez('GET', '/admin/appairage/journal')), isNot(contains('${code['code']}')));
    });
  });
}
