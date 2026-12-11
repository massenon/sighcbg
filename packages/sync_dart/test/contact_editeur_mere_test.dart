// Contact de l'éditeur (11/12/2026) : la mère rejoue le contrôle de forme du domaine, dépose la demande SIGNÉE au relais (secret de la mère + HMAC du corps exact),
// transmet le refus du relais tel quel et ne choisit jamais le destinataire. Relais simulé (serveur local) : aucun envoi réel.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_sync/src/commun.dart';
import 'package:sigh_sync/src/contact_editeur_mere.dart';
import 'package:sigh_sync/src/indicateurs_clinique.dart';
import 'package:sigh_sync/src/mere.dart';
import 'package:test/test.dart';

void main() {
  late HttpServer relais;
  late List<(Map<String, String>, List<int>)> recus;
  late int statut;
  late Mere m;
  const secret = 's3cr3t-de-la-mere-contact';

  Map<String, Object?> contact() => accChargeContact(
      id: 'c0001-SUP-2026-0001', reference: 'SUP-2026-0001', type: 'message', objet: 'Question', description: 'Texte', auteur: 'Agent fictif',
      clinique: 'Clinique fictive', logiciel: 'SIGH', version: '0.1.0', poste: 'P1', date: '2026-12-11',
      piece: {'nom': 'capture.png', 'mime': 'image/png', 'b64': base64.encode([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 1])});

  setUp(() async {
    recus = [];
    statut = 200;
    relais = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    unawaited(relais.forEach((req) async {
      final corps = await req.fold<List<int>>([], (a, b) => [...a, ...b]);
      final h = <String, String>{};
      req.headers.forEach((k, v) => h[k] = v.join(','));
      if (req.uri.path == '/mere/contact-editeur') recus.add((h, corps));
      req.response.headers.contentType = ContentType.json;
      req.response.statusCode = req.uri.path == '/mere/contact-editeur' ? statut : 200;
      req.response.write(req.uri.path != '/mere/contact-editeur' || statut == 200
          ? '{"envoye":true,"rejeu":false}'
          : '{"code":"contact_non_configure","motif":"L’adresse de l’éditeur n’est pas renseignée sur le relais."}');
      await req.response.close();
    }));
    m = await Mere.creer(ConfigMere(port: 0, dbChemin: ':memory:', relais: 'http://127.0.0.1:${relais.port}', secretRelais: secret, versionApplication: '2.0.1'));
  });
  tearDown(() async => relais.close(force: true));

  test('une demande conforme part SIGNÉE au relais, telle quelle, sans destinataire', () async {
    final r = await relayerContactEditeur(m, {'contact': contact()});
    expect(r['envoye'], isTrue);
    final (h, corps) = recus.single;
    expect(h['x-mere'], secret);
    expect(h['x-signature'], 'sha256=${PublicationIndicateurs.signer(secret, corps)}');
    final j = jsonDecode(utf8.decode(corps)) as Map;
    expect(j.keys, ['contact']);
    expect((j['contact'] as Map)['piece'], contact()['piece']);
    expect((j['contact'] as Map).containsKey('destinataire'), isFalse);
  });

  test('une demande mal formée est refusée par la mère, rien ne part', () async {
    await expectLater(relayerContactEditeur(m, {'contact': {...contact(), 'destinataire': 'x@exemple.invalid'}}),
        throwsA(isA<Err>().having((e) => e.code, 'code', 'contact_invalide').having((e) => e.statut, 'statut', 422)));
    expect(recus, isEmpty);
  });

  test('le refus du relais est transmis tel quel (statut, code, motif)', () async {
    statut = 409;
    await expectLater(relayerContactEditeur(m, {'contact': contact()}),
        throwsA(isA<Err>().having((e) => e.statut, 'statut', 409).having((e) => e.code, 'code', 'contact_non_configure')));
  });

  test('relais injoignable : refus nommé passager (503)', () async {
    await relais.close(force: true);
    await expectLater(relayerContactEditeur(m, {'contact': contact()}), throwsA(isA<Err>().having((e) => e.statut, 'statut', 503)));
  });
}
