// PAS D'EXPIRATION POUR L'APPAIRAGE (Direction, décision du 03/12/2026) : un code d'appairage (poste ordinaire, mobile, reprise d'un poste) est à usage unique, mais SANS durée de validité.
// La mère n'annonce ni durée (`validite_s`) ni échéance (`expire`), ne déclare aucune échéance au relais (`expire_le`) et ne refuse jamais un code parce qu'il serait « trop ancien ».
// Une ancienne ligne de la base (échéance dépassée) et l'ancien réglage `mere.validiteCodeAppairageMinutes` sont IGNORÉS : lecture tolérante, rien n'est supprimé.
import 'dart:convert';
import 'dart:io';

import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_sync/sigh_sync.dart';
import 'package:test/test.dart';

void main() {
  late Directory tmp;
  setUp(() => tmp = Directory.systemTemp.createTempSync('sigh-sans-expiration-'));
  tearDown(() => tmp.deleteSync(recursive: true));

  Future<Map<String, Object?>> http(String base, String m, String p, [Object? corps]) async {
    final c = HttpClient();
    final r = await c.openUrl(m, Uri.parse('$base$p'));
    r.headers.contentType = ContentType.json;
    r.headers.set('x-admin', 'adm');
    if (corps != null) r.add(utf8.encode(jsonEncode(corps)));
    final rep = await r.close();
    final txt = await utf8.decoder.bind(rep).join();
    c.close();
    final j = txt.isEmpty ? <String, Object?>{} : jsonDecode(txt);
    return {'statut': rep.statusCode, if (j is Map) ...j.cast<String, Object?>()};
  }

  // Un relais minimal : il accepte tout et garde ce que la mère lui déclare.
  final declares = <Map<String, Object?>>[];
  late HttpServer relais;
  setUp(() async {
    declares.clear();
    relais = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    relais.listen((req) async {
      final texte = await utf8.decoder.bind(req).join();
      if (req.uri.path == '/mere/code') declares.add((jsonDecode(texte) as Map).cast<String, Object?>());
      req.response.headers.contentType = ContentType.json;
      req.response.write('{}');
      await req.response.close();
    });
  });
  tearDown(() => relais.close(force: true));

  Future<(Mere, String)> mere() async {
    final m = await Mere.creer(ConfigMere(port: 0, dbChemin: ':memory:', admin: 'adm', dossierSauvegardes: '${tmp.path}/sauv', relais: 'http://127.0.0.1:${relais.port}'));
    await m.demarrer();
    return (m, 'http://127.0.0.1:${m.portEcoute}');
  }

  test('un code de poste, de reprise et de mobile ne porte ni durée ni échéance ; le relais ne reçoit aucune échéance', () async {
    final (m, base) = await mere();
    final poste = await http(base, 'POST', '/admin/code', {'role': 'fileul', 'etiquette': 'P'});
    expect(poste['statut'], 200);
    expect(poste.keys.toSet().intersection({'expire', 'validite_s'}), isEmpty);
    final mobile = await http(base, 'POST', '/admin/code-mobile', {'etiquette': 'T', 'profil': 'reception'});
    expect(mobile['statut'], 200);
    expect(mobile.keys.toSet().intersection({'expire', 'validite_s'}), isEmpty);
    expect(mobile['cle'], isA<String>());
    expect(declares, hasLength(1));
    expect(declares.single.containsKey('expire_le'), isFalse, reason: 'le relais ne reçoit aucune échéance de code');
    await m.arreter();
  });

  test('l’ancien réglage de durée (fiche déjà écrite) et une ancienne échéance dépassée sont ignorés : le code sert encore, une seule fois', () async {
    final (m, base) = await mere();
    // Une fiche écrite sous l'ancien régime : 1 minute, en vigueur depuis l'an 2000.
    await m.base.exec('INSERT INTO fiches(collection,id,data,fieldseq,archive) VALUES(?,?,?,?,?)', [
      parCollectionParametres,
      'mere.validiteCodeAppairageMinutes@2000-01-01@1',
      jsonEncode({'cle': 'mere.validiteCodeAppairageMinutes', 'valeur': 1, 'dateEffet': '2000-01-01', 'version': 1, 'statut': 'actif'}),
      '{}',
      0
    ]);
    final c = await http(base, 'POST', '/admin/code', {'role': 'fileul', 'etiquette': 'P'});
    expect(c.keys.toSet().intersection({'expire', 'validite_s'}), isEmpty);
    // Une ancienne ligne portait une échéance : elle est dépassée depuis longtemps.
    await m.base.exec('UPDATE codes SET expire=1 WHERE ref=?', [c['ref']]);
    final etat = await http(base, 'GET', '/admin/etat');
    expect((etat['codes'] as List).map((x) => (x as Map)['ref']), contains(c['ref']), reason: 'un code non utilisé et non annulé reste « Code émis »');
    final f = Fileul(ConfigFileul(port: 0, mere: base, dbChemin: ':memory:'));
    expect((await f.commande('POST /appairer', {'code': c['code']}, const {})).$1, 200, reason: 'le code sert, sans limite de durée');
    final g = Fileul(ConfigFileul(port: 0, mere: base, dbChemin: ':memory:'));
    final (st, j) = await g.commande('POST /appairer', {'code': c['code']}, const {});
    expect(st, 403);
    expect((j as Map)['code'], 'code_utilise', reason: 'usage unique conservé');
    await m.arreter();
  });
}
