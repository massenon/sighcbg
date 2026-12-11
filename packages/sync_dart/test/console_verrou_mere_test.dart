// ESSAI PILOTÉ DU 24/11/2026 : la console de la mère affichait « non disponible » à tous ses compteurs, le service écoutait sur le port 9000 mais ne répondait plus à rien.
// CAUSE : des routes d'administration servies SOUS le verrou de la base (`verrou.executer(() => route(...))`) appelaient des fonctions qui reprennent ce même verrou
// (`POST /admin/mon-service` → `diffuserMonService`, `GET /admin/synchronisation` → `etatSynchronisationMere`, indicateurs…). Le verrou n'étant pas réentrant, la
// première de ces requêtes attendait sa propre fin : verrou tenu à jamais, toutes les requêtes suivantes (dont `GET /admin/etat` de la console) pendues.
// Le poste mère remet « Mon service » toutes les 10 secondes : dix secondes après l'activation, la console était muette.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:sigh_sync/src/depot.dart';
import 'package:sigh_sync/src/mere.dart';
import 'package:test/test.dart';

void main() {
  late HttpServer relais;
  late Mere m;
  const admin = 'secret-admin-essai-pilote';
  final client = HttpClient();

  setUp(() async {
    relais = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    // ARRÊT PROPRE (10/12/2026, même course que `appairage_crud_mere`) : une requête de la mère en vol quand le relais d'essai s'arrête est gardée ICI, requête par requête.
    relais.listen((req) async {
      try {
        await req.drain<void>();
        req.response.headers.contentType = ContentType.json;
        req.response.write('{"ok":true}');
        await req.response.close();
      } catch (_) {/* relais d'essai arrêté pendant la requête */}
    }, onError: (Object _) {});
    m = await Mere.creer(ConfigMere(port: 0, dbChemin: ':memory:', admin: admin, relais: 'http://127.0.0.1:${relais.port}', secretRelais: 's3cr3t'));
    await m.demarrer();
  });
  tearDown(() async {
    await m.arreter();
    try {
      await relais.close().timeout(const Duration(seconds: 5));
    } on TimeoutException {
      await relais.close(force: true);
    }
  });

  Future<int> appel(String methode, String chemin, [Map<String, Object?>? corps]) async {
    final req = await client.openUrl(methode, Uri.parse('http://127.0.0.1:${m.portEcoute}$chemin'));
    req.headers.set('x-admin', admin);
    req.headers.contentType = ContentType.json;
    if (corps != null) req.write(jsonEncode(corps));
    final rep = await req.close();
    await rep.drain<void>();
    return rep.statusCode;
  }

  // Chaque route d'administration servie sous le verrou doit RÉPONDRE, puis la console doit encore lire l'état de la mère.
  for (final (methode, chemin, corps) in <(String, String, Map<String, Object?>?)>[
    ('POST', '/admin/mon-service', {'services': <String, Object?>{}}),
    ('GET', '/admin/synchronisation', null),
    ('GET', '/admin/indicateurs-clinique', null),
    ('GET', '/admin/indicateurs-clinique/apercu', null),
    ('POST', '/admin/indicateurs-clinique/reglages', {'publier': true}),
    ('POST', '/admin/indicateurs-clinique/publier', <String, Object?>{}),
    ('GET', '/admin/sms', null),
    ('GET', '/admin/pair/etat', null),
    ('GET', '/admin/supervision', null),
    ('GET', '/admin/journal?limite=5', null),
  ]) {
    test('$methode $chemin répond, et la console lit encore GET /admin/etat ensuite', () async {
      final s = await appel(methode, chemin, corps).timeout(const Duration(seconds: 5), onTimeout: () => fail('$methode $chemin ne répond pas : verrou de la mère repris sous lui-même'));
      expect(s, lessThan(500));
      expect(await appel('GET', '/admin/etat').timeout(const Duration(seconds: 5), onTimeout: () => fail('la console ne lit plus l’état après $methode $chemin')), 200);
      // L'émission d'un code d'appairage de poste fonctionne encore.
      expect(await appel('POST', '/admin/code', {'etiquette': 'Poste essai', 'role': 'fileul'}).timeout(const Duration(seconds: 5)), 200);
    });
  }

  test('le verrou est réentrant pour son détenteur, et exclusif pour les autres', () async {
    final v = Verrou();
    final ordre = <String>[];
    final a = v.executer(() async {
      ordre.add('a-debut');
      // Reprise par le détenteur : pas d'attente de soi-même.
      await v.executer(() async => ordre.add('a-imbrique')).timeout(const Duration(seconds: 2));
      await Future<void>.delayed(const Duration(milliseconds: 20));
      ordre.add('a-fin');
    });
    final b = v.executer(() async => ordre.add('b'));
    await Future.wait([a, b]);
    expect(ordre, ['a-debut', 'a-imbrique', 'a-fin', 'b']);
  });

  test('un rappel lancé sous le verrou et exécuté APRÈS sa libération attend son tour (pas de passe-droit hérité)', () async {
    final v = Verrou();
    final ordre = <String>[];
    late Future<void> tardif;
    await v.executer(() async {
      tardif = Future<void>.delayed(const Duration(milliseconds: 30), () => v.executer(() async => ordre.add('tardif')));
    });
    final occupe = v.executer(() async {
      ordre.add('occupe-debut');
      await Future<void>.delayed(const Duration(milliseconds: 80));
      ordre.add('occupe-fin');
    });
    await Future.wait([tardif, occupe]);
    expect(ordre, ['occupe-debut', 'occupe-fin', 'tardif']);
  });
}
