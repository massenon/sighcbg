import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:sigh_sync/src/canal_local.dart';
import 'package:sigh_sync/src/fileul.dart';
import 'package:sigh_sync/src/mere.dart';
import 'package:test/test.dart';

/// LE RÉSEAU LOCAL CHIFFRÉ COMME LE RELAIS (décision de l'utilisateur du 10/12/2026). Un mandataire ÉCOUTE tout ce qui passe entre un fileul et la mère (requêtes et réponses) ; on y
/// cherche les textes en clair (nom de patient, secret de configuration, jeton d'appareil, code d'appairage, en-tête `Bearer`). Piège connu (skill `sigh-maitre`) : du base64 contient
/// par hasard toute courte suite de lettres — on DÉCODE donc chaque champ base64 avant de chercher, et l'on MESURE l'entropie des chiffrés (proche de 8 bits par octet).
class Ecoute {
  final trafic = <String>[];
  late HttpServer _s;
  int get port => _s.port;

  Future<void> demarrer(int portMere) async {
    _s = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final c = HttpClient();
    _s.listen((req) async {
      try {
        final corps = await utf8.decoder.bind(req).join();
        trafic.add('${req.method} ${req.uri} ${req.headers}\n$corps');
        final av = await c.openUrl(req.method, Uri.parse('http://127.0.0.1:$portMere${req.uri}'));
        req.headers.forEach((n, v) {
          if (n != 'host' && n != 'content-length') av.headers.set(n, v);
        });
        av.add(utf8.encode(corps));
        final rep = await av.close();
        final texte = await utf8.decoder.bind(rep).join();
        trafic.add('RÉPONSE ${rep.statusCode}\n$texte');
        req.response.statusCode = rep.statusCode;
        req.response.headers.contentType = ContentType.json;
        req.response.write(texte);
        await req.response.close();
      } catch (_) {}
    });
  }

  Future<void> arreter() => _s.close(force: true);
}

double entropie(List<int> o) {
  final n = List<int>.filled(256, 0);
  for (final x in o) {
    n[x]++;
  }
  var h = 0.0;
  for (final c in n) {
    if (c == 0) continue;
    final p = c / o.length;
    h -= p * log(p) / ln2;
  }
  return h;
}

final _reB64 = RegExp(r'^[A-Za-z0-9+/]{16,}={0,2}$');

/// Les valeurs base64 du trafic (champs de premier niveau des corps JSON), décodées.
List<List<int>> chiffres(Iterable<String> trafic) => [
      for (final t in trafic)
        for (final l in t.split('\n'))
          if (l.trim().startsWith('{'))
            for (final v in (() {
              try {
                return (jsonDecode(l) as Map).values;
              } catch (_) {
                return const <Object?>[];
              }
            })())
              if (v is String && _reB64.hasMatch(v)) base64.decode(v)
    ];

void main() {
  late Directory tmp;
  late HttpServer relais;
  late Mere mere;
  late Ecoute ecoute;

  Future<Map<String, Object?>> admin(String methode, String chemin, [Object? corps]) async {
    final c = HttpClient();
    try {
      final r = await c.openUrl(methode, Uri.parse('http://127.0.0.1:${mere.portEcoute}$chemin'));
      r.headers.contentType = ContentType.json;
      r.headers.set('x-admin', 'adm');
      if (corps != null) r.add(utf8.encode(jsonEncode(corps)));
      final rep = await r.close();
      final t = await utf8.decoder.bind(rep).join();
      return {'statut': rep.statusCode, ...(t.isEmpty ? <String, Object?>{} : (jsonDecode(t) as Map).cast<String, Object?>())};
    } finally {
      c.close(force: true);
    }
  }

  setUp(() async {
    tmp = Directory.systemTemp.createTempSync('sigh-canal-');
    relais = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    relais.listen((req) async {
      try {
        await utf8.decoder.bind(req).join();
        req.response.write(req.uri.path == '/mere/appareils' ? '{"appareils":[]}' : '{}');
        await req.response.close();
      } catch (_) {}
    }, onError: (Object _) {});
    mere = await Mere.creer(ConfigMere(port: 0, dbChemin: ':memory:', admin: 'adm', dossierSauvegardes: '${tmp.path}/s', relais: 'http://127.0.0.1:${relais.port}'));
    await mere.demarrer();
    ecoute = Ecoute();
    await ecoute.demarrer(mere.portEcoute);
  });
  tearDown(() async {
    await ecoute.arreter();
    await mere.arreter();
    try {
      await relais.close().timeout(const Duration(seconds: 5));
    } on TimeoutException {
      await relais.close(force: true);
    }
    try {
      tmp.deleteSync(recursive: true);
    } catch (_) {}
  });

  test('tout l’échange d’un fileul (appairage, envoi, tirage, configuration secrète, scans) ne montre AUCUN texte en clair sur le réseau local', () async {
    final code = '${(await admin('POST', '/admin/code', {'etiquette': 'Caisse', 'role': 'fileul', 'par': 'admin'}))['code']}';
    final f = Fileul(ConfigFileul(port: 0, mere: 'http://127.0.0.1:${ecoute.port}', dbChemin: ':memory:', nom: 'Caisse'));
    final (st, rep) = await f.commande('POST /appairer', {'code': code}, const {});
    expect(st, 200, reason: '$rep');
    expect(f.cleCliniqueRecue, hasLength(64), reason: 'la clé de la clinique arrive, chiffrée, avec l’appairage');
    // Un secret de configuration écrit par la mère, et un dossier écrit par le poste.
    await mere.traiter({'id': 'op-sec', 'collection': 'secretsEmecef', 'fiche': 'JETON-EMECEF', 'type': 'creer', 'hlc': 1, 'champs': {'valeurChiffree': 'xx', 'temoin': 'SECRET-DE-CONFIGURATION-TEMOIN'}, 'vu': <String, Object?>{}},
        Appareil('MERE', 'mere'));
    f.ecrire({'type': 'creer', 'collection': 'patients', 'champs': {'nom': 'PATIENTE-TEMOIN-CANAL', 'dateCreation': '2026-12-10'}});
    await f.echangerMaintenant(pousser: true, tirerAussi: true);
    await f.echangerMaintenant(tirerAussi: true);
    expect((await mere.base.select("SELECT COUNT(*) AS n FROM fiches WHERE collection='patients'")).first['n'], 1, reason: 'le dossier est arrivé');
    expect(f.base.select("SELECT id FROM confirme WHERE collection='secretsEmecef'"), hasLength(1), reason: 'la configuration est descendue');

    final jeton = f.base.meta('jeton')!;
    final secretJeton = jeton.substring(jeton.indexOf('.') + 1);
    final trafic = ecoute.trafic;
    expect(trafic, isNotEmpty);
    final tout = trafic.join('\n');
    for (final clair in ['PATIENTE-TEMOIN-CANAL', 'SECRET-DE-CONFIGURATION-TEMOIN', secretJeton, 'Bearer', code, '"ops"', '"renouvellement"', '"epoch"', f.cleCliniqueRecue]) {
      expect(tout.contains(clair), isFalse, reason: 'le réseau local montre « $clair » en clair');
    }
    // Chaque requête passe par la route unique du canal ; aucune route de poste en clair.
    expect(trafic.where((t) => !t.startsWith('RÉPONSE')).every((t) => t.startsWith('POST $cheminCanalLocal')), isTrue, reason: trafic.where((t) => !t.startsWith('RÉPONSE') && !t.startsWith('POST /sync/local')).join('\n'));
    // Décodés, les chiffrés ne contiennent rien de lisible, et ceux d'une certaine taille ont l'entropie d'un chiffré.
    final c = chiffres(trafic);
    expect(c, isNotEmpty);
    for (final o in c) {
      final l = latin1.decode(o, allowInvalid: true);
      for (final clair in ['PATIENTE-TEMOIN-CANAL', 'SECRET-DE-CONFIGURATION-TEMOIN', secretJeton]) {
        expect(l.contains(clair), isFalse);
      }
      if (o.length >= 1024) expect(entropie(o), greaterThan(7.5), reason: 'un chiffré de ${o.length} octets');
    }
  });

  test('un poste qui parle EN CLAIR est refusé en nommant (`enveloppe_requise`, geste « mettre à jour ce poste ») ; une enveloppe forgée ou un mauvais code ne passent pas', () async {
    for (final chemin in ['/sync/pull?depuis=0&epoch=1', '/sync/push', '/appairage', '/renouveler', '/sync/fichier/info']) {
      final cl = HttpClient();
      final req = await cl.openUrl(chemin == '/sync/pull?depuis=0&epoch=1' || chemin == '/sync/fichier/info' ? 'GET' : 'POST', Uri.parse('http://127.0.0.1:${mere.portEcoute}$chemin'));
      req.headers.set('Authorization', 'Bearer x.y');
      final rep = await req.close();
      final j = jsonDecode(await utf8.decoder.bind(rep).join()) as Map;
      cl.close(force: true);
      expect(rep.statusCode, 426, reason: chemin);
      expect(j['code'], codeEnveloppeRequise, reason: chemin);
      expect('${j['geste']}', contains('Mettre à jour ce poste'));
    }
    final code = '${(await admin('POST', '/admin/code', {'etiquette': 'X', 'role': 'fileul'}))['code']}';
    final (stMauvais, jm) = await appelCanalLocal('http://127.0.0.1:${mere.portEcoute}', 'u-1', 'POST', '/appairage', corps: {'code': 'FAUXCODE', 'uuid': 'u-1'}, code: 'FAUXCODE');
    expect(stMauvais, 403);
    expect(jm['code'], 'code_invalide');
    final (stBon, jb) = await appelCanalLocal('http://127.0.0.1:${mere.portEcoute}', 'u-1', 'POST', '/appairage', corps: {'code': code, 'uuid': 'u-1'}, code: code);
    expect(stBon, 200, reason: '$jb');
    // Le jeton d'un AUTRE appareil n'ouvre pas le canal de celui-ci.
    final (stAutre, ja) = await appelCanalLocal('http://127.0.0.1:${mere.portEcoute}', 'u-1', 'GET', '/sync/pull?depuis=0&epoch=1', jeton: 'u-1.faux');
    expect(stAutre, 401);
    expect(ja['code'], 'enveloppe_illisible');
    final (stOk, _) = await appelCanalLocal('http://127.0.0.1:${mere.portEcoute}', 'u-1', 'GET', '/sync/pull?depuis=0&epoch=1', jeton: '${jb['jeton']}');
    expect(stOk, 200);
  });
}
