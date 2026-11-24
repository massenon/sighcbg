// LE RÉAPPAIRAGE ET L'ÉTAT DE SYNCHRONISATION DU TÉLÉPHONE (23/11/2026) : un téléphone déjà appairé sans service reprend un nouveau code ; un code refusé ne lui ôte RIEN ; l'état dit la dernière
// erreur nommée et la version du protocole ; « Synchroniser maintenant » rejoint le tour en cours.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:sigh_sync/src/commun.dart';
import 'package:sigh_sync/src/mobile.dart';
import 'package:test/test.dart';

void main() {
  late HttpServer relais;
  late Mobile m;
  final cle = base64.encode(List.filled(32, 7));

  setUp(() async {
    relais = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    relais.listen((req) async {
      final corps = jsonDecode(await utf8.decoder.bind(req).join().then((s) => s.isEmpty ? '{}' : s)) as Map;
      req.response.headers.contentType = ContentType.json;
      if (req.uri.path == '/appairage') {
        if (corps['code'] == 'BONCODE1') {
          req.response.write(jsonEncode({'jeton': '${corps['uuid']}.secret'}));
        } else {
          req.response.statusCode = 403;
          req.response.write(jsonEncode({'code': 'code_invalide', 'motif': 'Code inconnu.'}));
        }
      } else {
        req.response.statusCode = 404;
        req.response.write('{}');
      }
      await req.response.close();
    });
    m = Mobile(ConfigMobile(port: 0, relais: 'http://127.0.0.1:${relais.port}', dbChemin: ':memory:'));
    m.base
      ..poserMeta('uuid', 'ancien-uuid')
      ..poserMeta('cle', cle)
      ..poserMeta('jeton', 'ancien-uuid.vieux')
      ..poserMeta('epoch', 1)
      ..poserMeta('profil', 'soignant')
      ..poserMeta('fonction', 'infirmier')
      ..poserMeta('service', '')
      ..poserMeta('bienvenu', 1)
      ..poserMeta('sortie_n', 4)
      ..poserMeta('curseur_n', 9)
      ..exec("INSERT INTO file(id,op,etat) VALUES('op-1','{}','envoyee')")
      ..exec("INSERT INTO envois(n,enveloppe,depose,ops) VALUES(4,'{}',1,'[\"op-1\"]')");
  });

  tearDown(() async => relais.close(force: true));

  test('un nouveau code REFUSÉ ne change rien : l\'ancienne session est rendue telle quelle', () async {
    final r = await m.reappairer({'code': 'MAUVAIS1', 'cle': cle});
    expect(r.$1, 403);
    expect(m.base.meta('uuid'), 'ancien-uuid');
    expect(m.base.meta('jeton'), 'ancien-uuid.vieux');
    expect(m.base.meta('profil'), 'soignant');
    expect(m.base.meta('sortie_n'), '4');
    expect(m.base.select('SELECT n FROM envois').single['n'], 4, reason: 'l\'envoi en cours est rendu');
    expect(m.base.select("SELECT etat FROM file WHERE id='op-1'").single['etat'], 'envoyee');
  });

  test('un code valable donne une NOUVELLE identité ; la session précédente est abandonnée, les saisies non acquittées repartent', () async {
    final r = await m.reappairer({'code': 'BONCODE1', 'cle': cle});
    expect(r.$1, 200);
    expect(m.uuid, isNot('ancien-uuid'));
    expect(m.base.meta('jeton'), '${m.uuid}.secret');
    expect(m.base.meta('profil'), isNull, reason: 'le profil, la fonction et le service reviennent par la bienvenue de la mère (le nouveau code les nomme)');
    expect(m.base.meta('service'), isNull);
    expect(m.base.meta('curseur_n'), isNull);
    expect(m.base.select("SELECT etat FROM file WHERE id='op-1'").single['etat'], 'en_attente', reason: 'la saisie non acquittée repart sous la nouvelle identité');
    expect(m.base.select('SELECT n FROM envois').single['n'], 1, reason: 'la bienvenue de la nouvelle identité');
  });

  test('l\'état dit le protocole, la dernière erreur NOMMÉE et (après un tour réussi) la date ; « Synchroniser maintenant » rejoint le tour en cours', () async {
    await relais.close(force: true);
    final etat = (await m.commande('POST /synchroniser', const {}, const {})).$2 as Map;
    expect(etat['hors_ligne'], true);
    expect(etat['derniere_erreur'], 'relais_injoignable', reason: 'message dédié (24/11/2026), plus « reseau »');
    final e = (await m.commande('GET /etat', const {}, const {})).$2 as Map;
    expect(e['protocole'], versionProtocole);
    expect(e['derniere_erreur'], 'relais_injoignable');
    expect(e['derniere_sync_le'], isNull, reason: 'aucun tour réussi');
    // deux appels simultanés rejoignent UN seul tour
    final a = m.cycle(), b = m.cycle();
    expect(identical(a, b), isTrue);
    await Future.wait([a, b]);
  });
}
