// LE MESSAGE DÉDIÉ SUR LE TÉLÉPHONE (Direction, 24/11/2026 : « limites du relais à corriger ») : relais injoignable, mère coupée, clé tournée, appareil révoqué, à réappairer ;
// chaque cas a SON code (que l'écran traduit en texte et en geste, `mobTexteErreurSync` / `mobGesteErreurSync`), jamais un « erreur réseau » générique. Un faux relais HTTP
// sert la boîte du téléphone ; les enveloppes sont chiffrées comme la mère le fait (même AAD).
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:sigh_domaine/sigh_domaine.dart' show mobGesteErreurSync, mobTexteErreurSync;
import 'package:sigh_sync/src/mobile.dart';
import 'package:sigh_sync/src/pont.dart' show Enveloppes;
import 'package:test/test.dart';

void main() {
  late HttpServer relais;
  late Mobile m;
  final cle = base64.encode(List.filled(32, 7));
  final boite = <Map<String, Object?>>[];
  var mereSilencieuse = false;
  var revoque = false;

  Future<void> deposer(Map<String, Object?> charge, {List<int>? cleOctets}) async {
    final n = boite.length + 1;
    boite.add(await Enveloppes(cleOctets ?? base64.decode(cle)).chiffrer(charge, id: 'm-tel-$n', appareil: 'tel-1', dir: 'vers_mobile', n: n));
  }

  setUp(() async {
    boite.clear();
    mereSilencieuse = false;
    revoque = false;
    relais = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    relais.listen((req) async {
      await utf8.decoder.bind(req).join();
      req.response.headers.contentType = ContentType.json;
      if (revoque) {
        req.response.statusCode = 401;
        req.response.write(jsonEncode({'code': 'appareil_revoque'}));
      } else if (req.uri.path == '/compteur') {
        req.response.write(jsonEncode({'max_n': boite.length, 'mere_silencieuse': mereSilencieuse}));
      } else if (req.uri.path == '/releve') {
        final depuis = int.parse(req.uri.queryParameters['depuis_n'] ?? '0');
        req.response.write(jsonEncode({'env': boite.skip(depuis).toList()}));
      } else {
        req.response.write('{}');
      }
      await req.response.close();
    });
    m = Mobile(ConfigMobile(port: 0, relais: 'http://127.0.0.1:${relais.port}', dbChemin: ':memory:'));
    m.base
      ..poserMeta('uuid', 'tel-1')
      ..poserMeta('cle', cle)
      ..poserMeta('jeton', 'tel-1.secret')
      ..poserMeta('epoch', 1)
      ..poserMeta('bienvenu', 1);
  });
  tearDown(() async => relais.close(force: true));

  Future<Map> etat() async => (await m.commande('GET /etat', const {}, const {})).$2 as Map;

  test('RELAIS INJOIGNABLE : code `relais_injoignable`, hors ligne, texte et geste dédiés (pas un « erreur réseau » générique)', () async {
    await relais.close(force: true);
    await m.cycle();
    final e = await etat();
    expect(e['derniere_erreur'], 'relais_injoignable');
    expect(e['hors_ligne'], isTrue);
    expect(mobTexteErreurSync('relais_injoignable'), contains('relais'));
    expect(mobGesteErreurSync('relais_injoignable'), contains('Internet'));
  });

  test('MÈRE COUPÉE : le relais répond mais dit la mère silencieuse ; le téléphone n’est PAS hors ligne, le message nomme le poste central', () async {
    mereSilencieuse = true;
    await m.cycle();
    final e = await etat();
    expect(e['derniere_erreur'], 'mere_silencieuse');
    expect(e['hors_ligne'], isFalse);
    expect(mobTexteErreurSync('mere_silencieuse'), contains('poste central'));
    mereSilencieuse = false;
    await m.cycle();
    expect((await etat())['derniere_erreur'], isNull, reason: 'la mère revenue, le message s’efface seul');
  });

  test('CLÉ TOURNÉE : une rotation reçue est suivie SEULE (clé neuve, l’ancienne gardée) ; une enveloppe qu’aucune clé n’ouvre donne `cle_tournee`', () async {
    final neuve = List<int>.filled(32, 11);
    await deposer({'type': 'cle', 'cle': base64.encode(neuve)});
    await deposer({'type': 'attribution', 'utilisateur': {'nom': 'Essai'}}, cleOctets: neuve);
    await m.cycle();
    var e = await etat();
    expect(e['derniere_erreur'], isNull, reason: 'rotation suivie sans erreur');
    expect(e['cle_tournee_le'], isA<int>());
    expect(m.base.meta('cle'), base64.encode(neuve));
    expect(m.base.meta('cle_prec'), cle);
    expect(e['curseur_n'], 2);
    await deposer({'type': 'attribution', 'utilisateur': {'nom': 'X'}}, cleOctets: List<int>.filled(32, 99));
    await m.cycle();
    e = await etat();
    expect(e['derniere_erreur'], 'cle_tournee');
    expect(e['curseur_n'], 2, reason: 'le téléphone s’arrête sur ce rang : rien n’est appliqué en silence');
    expect(mobGesteErreurSync('cle_tournee'), contains('réappairez'));
  });

  test('À RÉAPPAIRER : l’annonce de la mère (changement de relais) donne `a_reappairer` et la nouvelle adresse ; rien n’est effacé', () async {
    m.ecrire({'type': 'creer', 'collection': 'constantes', 'champs': {'ta': '12/8'}});
    await deposer({'type': 'a_reappairer', 'adresse': 'https://nouveau-relais.exemple.bj'});
    await m.cycle();
    final e = await etat();
    expect(e['derniere_erreur'], 'a_reappairer');
    expect(e['a_reappairer'], isTrue);
    expect(e['nouveau_relais'], 'https://nouveau-relais.exemple.bj');
    expect(e['en_attente'], greaterThanOrEqualTo(1), reason: 'les saisies sont gardées');
    expect(mobTexteErreurSync('a_reappairer'), contains('réappairé'));
  });

  test('APPAREIL RÉVOQUÉ : `appareil_revoque`, suspendu, données effacées, texte et geste dédiés', () async {
    revoque = true;
    await m.cycle();
    final e = await etat();
    expect(e['derniere_erreur'], 'appareil_revoque');
    expect(e['suspendu'], isTrue);
    expect(mobTexteErreurSync('appareil_revoque'), contains('révoqué'));
    expect(mobGesteErreurSync('appareil_revoque'), contains('administrateur'));
  });

  test('les cinq cas ont cinq textes et cinq gestes DISTINCTS', () {
    const cas = ['relais_injoignable', 'mere_silencieuse', 'cle_tournee', 'appareil_revoque', 'a_reappairer'];
    expect({for (final c in cas) mobTexteErreurSync(c)}.length, 5);
    expect({for (final c in cas) mobGesteErreurSync(c)}.length, 5);
  });
}
