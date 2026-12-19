// LE PONT DE LA MÈRE APRÈS UNE ACTIVATION À CHAUD (essai piloté du 24/11/2026, installateur release neuf). La séquence RÉELLE : le poste active la mère par
// l'assistant (`ActivationMere` + `ServiceMereLocal`, comme `main.dart`), avec le VRAI relais Laravel (`php -S`, base SQLite jetable) ; PUIS la console génère un code de
// téléphone. Constat : l'activation arrivait au relais, puis plus rien (ni relève, ni battement, ni déclaration du code) et la ligne du code finissait « Code annulé ».
// CAUSE : l'adresse et le secret saisis à l'activation n'allaient qu'au client d'activation ; la mère démarrait avec `ConfigMere(relais: '')`, pont inactif.
// Ignoré (avec la raison) quand PHP ou `apps/web/vendor` manquent.
@Timeout(Duration(minutes: 4))
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:sigh_domaine/sigh_domaine.dart' show hosServicesDeSoins;
import 'package:sigh_poste/core/parametres_poste.dart';
import 'package:sigh_poste/mere/activation.dart';
import 'package:sigh_sync/sigh_sync.dart';

const _secretMere = 'secret-essai-activation-a-chaud';
const _cleClinique = 'CLE-DE-CLINIQUE-0123456789';

Future<Map<String, Object?>> _appeler(String methode, String url, {Map<String, String> entetes = const {}, Object? corps}) async {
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

/// Le VRAI relais (même lancement que `packages/sync_dart/test/appairage_e2e_relais_test.dart`), avec le compteur des requêtes reçues de la mère (journal de `php -S`).
class _Relais {
  _Relais(this.port, this._proc, this.dossier, this.journal);
  final int port;
  final Process _proc;
  final Directory dossier;
  final StringBuffer journal;
  String get url => 'http://127.0.0.1:$port';

  static String? indisponible() {
    if (!File('../web/vendor/autoload.php').existsSync()) return 'apps/web/vendor absent (composer install)';
    return Process.runSync('php', ['-v'], runInShell: true).exitCode == 0 ? null : 'php introuvable';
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

  static Future<_Relais> lancer() async {
    final web = Directory('../web').absolute;
    final dossier = Directory.systemTemp.createTempSync('relais-activation-');
    final base = '${dossier.path}${Platform.pathSeparator}relais.sqlite';
    File(base).createSync();
    final caches = '${dossier.path}${Platform.pathSeparator}caches';
    Directory('$caches${Platform.pathSeparator}vues').createSync(recursive: true);
    final env = <String, String>{
      ...Platform.environment,
      'APP_KEY': 'base64:${base64.encode(List.generate(32, (i) => i + 3))}',
      'APP_ENV': 'local',
      'APP_DEBUG': 'false',
      'DB_CONNECTION': 'sqlite',
      'DB_DATABASE': base,
      'SESSION_DRIVER': 'array',
      'CACHE_STORE': 'array',
      'QUEUE_CONNECTION': 'sync',
      'LOG_CHANNEL': 'stderr',
      'RELAIS_SECRET_MERE': _secretMere,
      // Crochet du banc : une mère qui ne bat plus depuis 6 s est « silencieuse » (remplacement éprouvé sans attendre le réglage de production).
      'RELAIS_BANC': '1',
      'RELAIS_SEUIL_BATTEMENT_MS': '6000',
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
      final r = _Relais(port, proc, dossier, journal);
      for (var i = 0; i < 100 && !mort; i++) {
        try {
          if ((await _appeler('GET', '${r.url}/up'))['statut'] == 200) {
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

  /// Les chemins `/mere/...` reçus par le relais (journal du routeur de `php -S` : « [POST] URI: /mere/battement »).
  List<String> cheminsMere() => [for (final m in RegExp(r'\[(?:GET|POST)\] URI: (/mere/[a-z/_-]+)').allMatches('$journal')) m.group(1)!];

  Future<void> arreter() async {
    _proc.kill();
    await Future<void>.delayed(const Duration(milliseconds: 200));
    try {
      dossier.deleteSync(recursive: true);
    } catch (_) {/* fichier tenu par Windows */}
  }
}

void main() {
  final raison = _Relais.indisponible();
  _Relais? relais;
  final dossiers = <Directory>[];

  setUpAll(() async {
    if (raison != null) return;
    relais = await _Relais.lancer();
  });
  tearDownAll(() async {
    await relais?.arreter();
    for (final d in dossiers) {
      try {
        d.deleteSync(recursive: true);
      } catch (_) {}
    }
  });

  /// Un poste NEUF tel que `main.dart` le monte : `ConfigMere` SANS relais (l'application installée n'en connaît aucun au lancement), activation par l'assistant.
  (ActivationMere, ServiceMereLocal) poste(String nom) {
    final d = Directory.systemTemp.createTempSync('poste-$nom-');
    dossiers.add(d);
    final service = ServiceMereLocal(ConfigMere(port: 0, dbChemin: '${d.path}${Platform.pathSeparator}mere.db', admin: 'adm-essai', dossierSauvegardes: '${d.path}${Platform.pathSeparator}sauvegardes'));
    final activation = ActivationMere(
        stockage: StockageMemoire(),
        service: service,
        relaisPour: (r, s) => RelaisMereHttp(base: Uri.parse(r), secretMere: s, client: http.Client()),
        adressesLocales: () async => const []);
    return (activation, service);
  }

  Future<Object?> refusDe(Future<Object?> f) async {
    try {
      await f;
      return null;
    } catch (e) {
      return e;
    }
  }

  Future<Map<String, Object?>> chez(Mere m, String methode, String chemin, [Object? corps]) =>
      _appeler(methode, 'http://127.0.0.1:${m.portEcoute}$chemin', entetes: {'x-admin': 'adm-essai'}, corps: corps);

  group('relais réel', skip: raison, () {
    test('ACTIVÉE À CHAUD par l’assistant, la mère joint son relais : battement et relève arrivent, le code du téléphone est déclaré, le téléphone s’appaire ; l’adresse survit au redémarrage', () async {
      final (activation, service) = poste('a');
      addTearDown(service.arreter);
      await activation.activer(relais: relais!.url, secretMere: _secretMere, cleClinique: _cleClinique, nomPoste: 'Serveur essai');
      final mere = service.mere!;
      expect(mere.adresseRelais, relais!.url, reason: 'l’adresse saisie à l’activation est celle du pont de la mère');
      // Le pont parle au relais SANS redémarrage : battement (300 ms) et relève (250 ms).
      // Et les tours ajoutés le 24/11/2026 : publication de la clé de la demande d'accès (tr-t50, 1 s) et relève des silences par poste (tr-t48, 5 s).
      const attendus = ['/mere/activer', '/mere/battement', '/mere/appareils', '/mere/acces/cle', '/mere/silences'];
      for (var i = 0; i < 60 && !relais!.cheminsMere().toSet().containsAll(attendus); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 200));
      }
      expect(relais!.cheminsMere(), containsAll(attendus),
          reason: 'après /mere/activer, la mère doit relever et battre (journal du relais : ${relais!.cheminsMere().toSet()} ; échec=${mere.pont.dernierEchecRelais})');
      // « Appairer un mobile » > « Générer le code » à la console.
      final code = await chez(mere, 'POST', '/admin/code-mobile', {'etiquette': 'Tel essai', 'profil': 'soignant', 'fonction': 'infirmier', 'service': hosServicesDeSoins().first});
      expect(code['statut'], 200, reason: 'le code doit être déclaré au relais, pas annulé « relais injoignable » : $code');
      expect(relais!.cheminsMere(), contains('/mere/code'));
      final etat = await chez(mere, 'GET', '/admin/etat');
      expect([for (final c in (etat['codes'] as List? ?? const [])) (c as Map)['annule']].where((a) => a == 1), isEmpty, reason: 'aucune ligne « Code annulé » fantôme');
      final tel = Mobile(ConfigMobile(port: 0, relais: relais!.url, dbChemin: ':memory:'));
      final (st, j) = await tel.commande('POST /appairer', {'code': code['code'], 'cle': code['cle']}, const {});
      expect(st, 200, reason: '$j');
      Map? ligne;
      for (var i = 0; i < 30 && ligne == null; i++) {
        await tel.cycle();
        for (final a in ((await chez(mere, 'GET', '/admin/etat'))['appareils'] as List)) {
          if ((a as Map)['uuid'] == tel.uuid) ligne = a;
        }
        if (ligne == null) await Future<void>.delayed(const Duration(milliseconds: 250));
      }
      expect(ligne, isNotNull, reason: 'la mère a relevé le téléphone par le relais (alertes=${mere.pont.alertes})');
      // Redémarrage de l'application : la mère relit SON relais (rangé dans sa base), sans rien ressaisir.
      await service.arreter();
      await service.demarrer();
      expect(service.mere!.adresseRelais, relais!.url);
      expect(service.mere!.secretRelais, _secretMere);
      // La place est libérée au relais pour l'essai suivant.
      expect((await activation.desactiver(secretMere: _secretMere)).avertissement, isNull);
    });

    test('une mère SANS relais : générer un code de téléphone est refusé en le nommant (relais_non_configure, geste) et AUCUNE ligne « Code annulé » n’est créée', () async {
      final d = Directory.systemTemp.createTempSync('poste-sans-relais-');
      dossiers.add(d);
      final m = await Mere.creer(ConfigMere(port: 0, dbChemin: '${d.path}${Platform.pathSeparator}mere.db', admin: 'adm-essai', dossierSauvegardes: '${d.path}${Platform.pathSeparator}s'));
      await m.demarrer();
      addTearDown(m.arreter);
      final r = await chez(m, 'POST', '/admin/code-mobile', {'etiquette': 'Tel', 'profil': 'reception'});
      expect((r['statut'], r['code']), (409, 'relais_non_configure'));
      expect('${r['geste']}', isNotEmpty);
      expect((await chez(m, 'GET', '/admin/etat'))['codes'] as List? ?? const [], isEmpty);
    });

    test('REMPLACEMENT DE LA MÈRE (reprise après réinstallation) : refus nommé tant que l’ancienne bat (mere_vivante) ; silencieuse, remplacement avec le nom saisi, audit au relais, le nouveau pont parle', () async {
      final (a, sa) = poste('ancienne');
      addTearDown(sa.arreter);
      await a.activer(relais: relais!.url, secretMere: _secretMere, cleClinique: _cleClinique, nomPoste: 'Ancien serveur');
      final (b, sb) = poste('nouvelle');
      addTearDown(sb.arreter);
      // L'ancienne a battu : attente sur l'ÉTAT (un échange réussi avec le relais), jamais un délai fixe qui dépend de la charge de la machine.
      final limite = DateTime.now().add(const Duration(seconds: 60));
      while (sa.mere!.pont.dernierEchangeRelaisMs == 0 && DateTime.now().isBefore(limite)) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      expect(sa.mere!.pont.dernierEchangeRelaisMs, greaterThan(0), reason: 'l’ancienne mère a échangé avec le relais');
      // Le relais voit l'ancienne mère VIVANTE : on attend cet état (jamais un instant supposé), avec une échéance large.
      Object? refus;
      for (var i = 0; i < 120; i++) {
        refus = await refusDe(b.activer(relais: relais!.url, secretMere: _secretMere, cleClinique: _cleClinique, nomPoste: 'Nouveau serveur'));
        if (refus is ActivationRefusee && !refus.remplacementPossible) break;
        await Future<void>.delayed(const Duration(milliseconds: 250));
      }
      expect(refus, isA<ActivationRefusee>().having((e) => e.code, 'code', 'mere_deja_active').having((e) => e.etiquetteActuelle, 'ancienne', 'Ancien serveur'));
      expect((refus as ActivationRefusee).remplacementPossible, isFalse, reason: 'l’ancienne mère bat encore : pas de remplacement offert');
      final vivante = await refusDe(b.activer(relais: relais!.url, secretMere: _secretMere, cleClinique: _cleClinique, nomPoste: 'Nouveau serveur', remplacer: true, confirmation: 'Ancien serveur')
          );
      expect(vivante, isA<ActivationRefusee>().having((e) => e.code, 'code', 'mere_vivante'));
      expect(sb.enMarche, isFalse);
      // L'ancienne s'arrête (poste réinstallé) : après le délai de silence, le remplacement est offert, avec le nom exact.
      await sa.arreter();
      ActivationRefusee? offert;
      for (var i = 0; i < 80; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 250));
        try {
          await b.activer(relais: relais!.url, secretMere: _secretMere, cleClinique: _cleClinique, nomPoste: 'Nouveau serveur');
          fail('le relais ne doit jamais accepter une seconde mère sans remplacement explicite');
        } on ActivationRefusee catch (e) {
          if (e.remplacementPossible) {
            offert = e;
            break;
          }
        }
      }
      expect(offert, isNotNull, reason: 'silencieuse, l’ancienne mère est remplaçable');
      await expectLater(b.activer(relais: relais!.url, secretMere: _secretMere, cleClinique: _cleClinique, nomPoste: 'Nouveau serveur', remplacer: true, confirmation: 'Autre nom'),
          throwsA(isA<ActivationRefusee>().having((e) => e.code, 'code', 'confirmation_remplacement_invalide')));
      await b.activer(relais: relais!.url, secretMere: _secretMere, cleClinique: _cleClinique, nomPoste: 'Nouveau serveur', remplacer: true, confirmation: offert!.etiquetteActuelle);
      expect(sb.enMarche, isTrue);
      final code = await chez(sb.mere!, 'POST', '/admin/code-mobile', {'etiquette': 'Tel', 'profil': 'reception'});
      expect(code['statut'], 200, reason: 'le pont de la mère de remplacement parle au relais : $code');
      // L'audit du relais (base SQLite de l'essai) : le remplacement et les refus sont inscrits.
      final lecteur = File('${relais!.dossier.path}${Platform.pathSeparator}audit.php')
        ..writeAsStringSync(r'<?php $p=new PDO("sqlite:".$argv[1]); foreach($p->query("SELECT action, detail FROM relais_audit ORDER BY id") as $l) echo $l[0]," | ",$l[1],"\n";');
      final audit = Process.runSync('php', [lecteur.path, '${relais!.dossier.path}${Platform.pathSeparator}relais.sqlite'], stdoutEncoding: utf8);
      expect('${audit.stdout}', allOf(contains('mere_remplacement_refuse | mere_vivante : Ancien serveur'), contains('mere_remplacement_refuse | confirmation_invalide'), contains('mere_remplacee | Ancien serveur → Nouveau serveur')),
          reason: '${audit.stdout}${audit.stderr}');
    });
  });
}
