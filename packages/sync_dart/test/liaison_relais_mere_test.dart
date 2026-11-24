// L'icône de synchronisation de la barre supérieure (24/11/2026) : sur la MÈRE, la pastille reflète la liaison RÉELLE au relais (dernier échange réussi, daté), jamais l'état d'un moteur de fileul
// qui n'existe pas chez elle. Une vraie mère, un faux relais (un serveur HTTP local qu'on peut éteindre).
import 'dart:async';
import 'dart:io';

import 'package:sigh_sync/src/commun.dart';
import 'package:sigh_sync/src/mere.dart';
import 'package:sigh_sync/src/synchro_sante.dart';
import 'package:test/test.dart';

void main() {
  HttpServer? relais;
  var repond = true;
  late Mere m;

  Future<HttpServer> demarrerRelais({int port = 0}) async {
    final s = await HttpServer.bind(InternetAddress.loopbackIPv4, port);
    unawaited(s.forEach((req) async {
      await req.drain<void>();
      req.response.headers.contentType = ContentType.json;
      if (!repond) {
        req.response.statusCode = 503;
        req.response.write('{"code":"relais_indisponible","motif":"Le relais est en maintenance."}');
      } else if (req.uri.path == '/mere/appareils') {
        req.response.write('{"appareils":[]}');
      } else {
        req.response.write('{"ok":true}');
      }
      await req.response.close();
    }));
    return s;
  }

  setUp(() async {
    repond = true;
    relais = await demarrerRelais();
    m = await Mere.creer(ConfigMere(port: 0, dbChemin: ':memory:', relais: 'http://127.0.0.1:${relais!.port}', secretRelais: 's3cr3t'));
  });
  tearDown(() async => relais?.close(force: true));

  test('un battement réussi : liaison « à jour », datée, sans échec', () async {
    await m.pont.rel('POST', '/mere/battement', {});
    final l = await liaisonRelaisMere(m);
    expect(l['actif'], isTrue);
    expect(l['etat'], 'a_jour');
    expect(l['niveau'], 'ok');
    expect(l['dernierEchange'], isA<int>());
    expect(l['echec'], isNull);
  });

  test('avant tout battement la mère ne dit pas « à jour » : « non publié », jamais un voyant vert par défaut', () async {
    final l = await liaisonRelaisMere(m);
    expect(l['etat'], 'non_publie');
    expect(l['dernierEchange'], isNull);
  });

  test('le relais se tait : l\'échec est NOMMÉ en français, le dernier échange réussi garde sa date, puis la mère se dit silencieuse', () async {
    await m.pont.rel('POST', '/mere/battement', {});
    final avant = (await liaisonRelaisMere(m))['dernierEchange'] as int;
    await relais!.close(force: true);
    await expectLater(m.pont.rel('POST', '/mere/battement', {}), throwsA(anything));
    var l = await liaisonRelaisMere(m);
    expect((l['echec'] as Map)['code'], anyOf('relais_injoignable', 'relais_ne_repond_pas'));
    expect('${(l['echec'] as Map)['motif']}', contains('relais'));
    expect(l['dernierEchange'], avant, reason: 'un échec ne date pas un succès');
    l = await liaisonRelaisMere(m, maintenant: avant + 10 * 60 * 1000);
    expect(l['etat'], 'silencieux', reason: 'dix minutes sans échange réussi : la liaison est dite coupée');
  });

  test('le relais refuse (503) : le code du relais est repris tel quel', () async {
    repond = false;
    await expectLater(m.pont.rel('POST', '/mere/battement', {}), throwsA(isA<Err>()));
    expect(((await liaisonRelaisMere(m))['echec'] as Map)['code'], 'relais_indisponible');
    repond = true;
    await m.pont.rel('POST', '/mere/battement', {});
    expect((await liaisonRelaisMere(m))['echec'], isNull, reason: 'un échange réussi efface l\'échec');
  });

  test('sans relais configuré la mère travaille seule : actif=false, non publié (ce n\'est pas une panne)', () async {
    final seule = await Mere.creer(ConfigMere(port: 0, dbChemin: ':memory:'));
    final l = await liaisonRelaisMere(seule);
    expect(l['actif'], isFalse);
    expect(l['etat'], 'non_publie');
    await expectLater(seule.pont.envoyerMaintenant(), throwsA(isA<Err>().having((e) => e.code, 'code', 'relais_non_configure')));
  });

  test('« Envoyer » et « Recevoir » : réussis quand le relais répond, refus nommés (code, motif, geste) quand il ne répond pas', () async {
    expect((await m.pont.envoyerMaintenant())['ok'], isTrue);
    expect((await m.pont.recevoirMaintenant())['ok'], isTrue);
    await relais!.close(force: true);
    try {
      await m.pont.envoyerMaintenant();
      fail('le relais est éteint : un refus nommé était attendu');
    } on Err catch (e) {
      expect(e.code, anyOf('relais_injoignable', 'relais_ne_repond_pas'));
      expect(e.motif, isNotEmpty);
      expect(e.corps['geste'], isNotNull);
    }
  });

  test('« Envoi sur tous les postes fileuls » : le résultat est donné poste par poste, un poste muet est nommé', () async {
    Future<void> poste(String uuid, String etiquette) => m.base.exec(
        "INSERT INTO appareils(uuid,etiquette,role,etat,dernier_contact,dernier_seq,appaire_le) VALUES(?,?,'fileul','actif',?,0,?)", [uuid, etiquette, maintenantMs() - 3600000, maintenantMs() - 86400000]);
    await poste('f-ok', 'Caisse');
    await poste('f-muet', 'Pharmacie');
    // Le poste « Caisse » se manifeste 200 ms après la demande ; « Pharmacie » ne dit rien.
    unawaited(Future<void>.delayed(const Duration(milliseconds: 200), () => m.base.exec("UPDATE appareils SET dernier_contact=? WHERE uuid='f-ok'", [maintenantMs()])));
    final r = await demanderSynchroFileuls(m, attenteMs: 900);
    final postes = (r['postes'] as List).cast<Map>();
    final ok = postes.firstWhere((p) => p['uuid'] == 'f-ok');
    final muet = postes.firstWhere((p) => p['uuid'] == 'f-muet');
    expect(ok['repondu'], isTrue);
    expect(muet['repondu'], isFalse);
    expect(muet['code'], 'poste_ne_repond_pas');
    expect(muet['geste'], isNotNull);
    expect(r['tousRepondus'], isFalse);
  });
}
