import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:sigh_domaine/sigh_domaine.dart'
    show syncV3Fiches, syncV3AjoutSeul, syncV3ConfigurationMere, syncV3JamaisMobile, syncV3Sensibles, registresNumerotes, registreNumeroProvisoireDe, champFormatNumeroOrdre;
import 'package:sigh_sync/src/fileul.dart';
import 'package:sigh_sync/src/mere.dart';
import 'package:test/test.dart';

/// TOUT SYNCHRONISER (décision de l'utilisateur du 10/12/2026) : les collections qui ne voyageaient pas ont une famille à la mère ; deux postes hors ligne qui saisissent dans la même
/// collection puis se reconnectent : aucune perte, aucun doublon de numéro de registre, tout conflit consigné ; rien de tout cela ne part vers un téléphone.
void main() {
  var n = 0;
  Map<String, Object?> op(String collection, String fiche, Map<String, Object?> champs, {String type = 'creer', Map<String, Object?>? vu}) => {
        'id': 'op-${n++}',
        'collection': collection,
        'fiche': fiche,
        'type': type,
        'hlc': DateTime(2026, 12, 10, 9).millisecondsSinceEpoch,
        'champs': champs,
        'vu': vu ?? <String, Object?>{},
      };
  final f1 = Appareil('F1', 'fileul'), f2 = Appareil('F2', 'fileul');

  group('la table des familles', () {
    test('chaque collection de la passe a UNE famille à la mère, celle que dit le domaine', () {
      for (final c in syncV3Fiches) {
        expect(familles[c], 'A', reason: c);
      }
      for (final c in syncV3AjoutSeul) {
        expect(familles[c], 'B', reason: c);
      }
      for (final c in syncV3ConfigurationMere) {
        expect(familles[c], 'R', reason: c);
      }
      expect(familles['journalFiscal'], 'B', reason: 'le journal fiscal est inaltérable : ajout seul');
    });

    test('les données sensibles (PTME, paie…) sont dans la passe et ne partent JAMAIS vers un téléphone', () {
      for (final c in syncV3Sensibles) {
        expect(syncV3JamaisMobile, contains(c), reason: c);
      }
      expect(syncV3JamaisMobile, isNot(contains('chambres')), reason: 'règle existante : « Mon service » du téléphone lit le plan des chambres');
    });
  });

  group('mère : deux fileuls hors ligne saisissent dans le même registre', () {
    late Mere m;
    setUp(() async => m = await Mere.creer(ConfigMere(port: 0, dbChemin: ':memory:')));

    Future<List<Map<String, Object?>>> fiches(String c) async =>
        [for (final r in await m.base.select('SELECT data FROM fiches WHERE collection=?', [c])) (jsonDecode(r['data'] as String) as Map).cast<String, Object?>()];

    test('naissances : deux numéros PROVISOIRES deviennent deux rangs DÉFINITIFS distincts et consécutifs ; rien n’est perdu ; rendus au poste', () async {
      final base = {'dateHeure': '2026-12-09T10:00', champFormatNumeroOrdre: 'N/{n}/{aaaa}', 'statut': 'actif'};
      final r1 = await m.traiter(op('naissances', 'F1-NAI1', {...base, 'reference': 'N/PROV-F1-A-1/26', 'numeroOrdre': registreNumeroProvisoireDe('F1-A-1'), 'enfant': 'A'}), f1);
      final r2 = await m.traiter(op('naissances', 'F2-NAI1', {...base, 'reference': 'N/PROV-F2-B-1/26', 'numeroOrdre': registreNumeroProvisoireDe('F2-B-1'), 'enfant': 'B'}), f2);
      expect(r1['statut'], 'acceptee', reason: '$r1');
      expect(r2['statut'], 'acceptee', reason: '$r2');
      final l = await fiches('naissances');
      expect(l, hasLength(2), reason: 'aucune perte');
      final ordres = l.map((f) => f['numeroOrdre']).toSet();
      expect(ordres, {'N/1/2026', 'N/2/2026'}, reason: 'séquentiel, sans trou, sans doublon');
      expect(l.map((f) => f['reference']).toSet(), hasLength(2), reason: 'deux références distinctes');
      expect(l.every((f) => !'${f['reference']}'.contains('PROV-') && !'${f['numeroOrdre']}'.contains('PROV-')), isTrue);
      expect(l.map((f) => f['rangOrdre']).toSet(), {1, 2});
      expect((r1['numeros'] as Map)['numeroOrdre'], 'N/1/2026', reason: 'le poste reçoit TOUS ses numéros définitifs dans l’accusé');
      expect((r2['numeros'] as Map).keys, containsAll(['reference', 'numeroOrdre', 'rangOrdre', 'anneeOrdre']));
    });

    test('avortements et SONU : même règle ; un numéro ne se réattribue jamais, même après archivage', () async {
      await m.traiter(op('avortements', 'F1-AV1', {'dateAdmission': '2026-12-01', 'numeroOrdre': registreNumeroProvisoireDe('F1-x-1')}), f1);
      await m.traiter(op('avortements', 'F1-AV1', {}, type: 'archiver'), f1);
      await m.traiter(op('avortements', 'F2-AV1', {'dateAdmission': '2026-12-02', 'numeroOrdre': registreNumeroProvisoireDe('F2-y-1')}), f2);
      final av = await fiches('avortements');
      expect(av.map((f) => f['numeroOrdre']).toSet(), {'0001/26', '0002/26'}, reason: 'la fiche archivée garde son rang ; il n’est jamais réattribué');
      final s1 = await m.traiter(op('registreSONU', 'F1-SON1', {'dateHeure': '2026-12-03T08:00', 'reference': 'SONU-PROV-F1-1'}), f1);
      final s2 = await m.traiter(op('registreSONU', 'F2-SON1', {'dateHeure': '2026-12-03T08:05', 'reference': 'SONU-PROV-F2-1'}), f2);
      expect(s1['numero'], isNot(s2['numero']));
      expect([s1['numero'], s2['numero']].every((x) => !'$x'.contains('PROV-')), isTrue);
    });

    test('un numéro DÉFINITIF en double (poste d’une version antérieure) : la fiche est gardée, jamais renumérotée en silence, le doublon est CONSIGNÉ', () async {
      await m.traiter(op('deces', 'F1-DEC1', {'dateHeure': '2026-12-04T08:00', 'reference': 'DEC-PROV-F1-1'}), f1);
      final numero = (await fiches('deces')).single['reference'];
      final r = await m.traiter(op('deces', 'F2-DEC1', {'dateHeure': '2026-12-04T09:00', 'reference': numero}), f2);
      expect(r['statut'], 'acceptee', reason: 'la fiche n’est pas perdue');
      expect(await fiches('deces'), hasLength(2));
      final c = await m.base.select("SELECT * FROM conflits WHERE collection='deces'");
      expect(c, hasLength(1));
      expect(c.single['champ'], 'doublon_numero');
    });

    test('fiche A modifiée des deux côtés hors ligne : la première valeur reçue est gardée, la seconde est un CONFLIT consigné ; les champs différents s’ajoutent', () async {
      final cr = await m.traiter(op('ptme', 'F1-PTME1', {'patient': 'P1', 'statutVih': 'inconnu', 'arv': 'non'}), f1);
      final seq = cr['seq'];
      // Les deux postes ont vu la même version (seq), puis travaillent hors ligne.
      final a = await m.traiter(op('ptme', 'F1-PTME1', {'statutVih': 'positif'}, type: 'modifier', vu: {'statutVih': seq}), f1);
      final b = await m.traiter(op('ptme', 'F1-PTME1', {'statutVih': 'negatif', 'arv': 'oui'}, type: 'modifier', vu: {'statutVih': seq, 'arv': seq}), f2);
      expect(a['statut'], 'acceptee');
      expect(b['statut'], 'fusionnee', reason: '$b');
      final f = (await fiches('ptme')).single;
      expect(f['statutVih'], 'positif', reason: 'jamais écrasé en silence');
      expect(f['arv'], 'oui', reason: 'le champ que l’autre poste n’a pas touché est pris');
      final c = await m.base.select("SELECT * FROM conflits WHERE collection='ptme'");
      expect(c.single['champ'], 'statutVih');
    });

    test('journal fiscal (B) : une ligne écrite ne se modifie pas ; deux caisses ajoutent chacune la leur', () async {
      expect((await m.traiter(op('journalFiscal', 'F1-JF000001', {'type': 'demande_signature', 'poste': 'Caisse 1'}), f1))['statut'], 'acceptee');
      expect((await m.traiter(op('journalFiscal', 'F2-JF000001', {'type': 'demande_signature', 'poste': 'Caisse 2'}), f2))['statut'], 'acceptee');
      final r = await m.traiter(op('journalFiscal', 'F1-JF000001', {'resultat': 'autre'}, type: 'modifier'), f1);
      expect(r['code'], 'journal_immuable');
      expect(await fiches('journalFiscal'), hasLength(2));
    });

    test('un référentiel de la passe (R) : un fileul ne l’écrit pas', () async {
      final r = await m.traiter(op('specialites', 'SP-X', {'code': 'X'}), f1);
      expect(r['statut'], 'refusee');
    });

    test('RIEN de la passe ne descend à un téléphone, même écrit avant son appairage', () async {
      for (final c in syncV3Fiches.take(80)) {
        if (registresNumerotes.containsKey(c)) continue;
        await m.traiter(op(c, 'F1-$c', {'statut': 'actif', 'x': 1}), f1);
      }
      await m.traiter(op('journalFiscal', 'F1-JF9', {'type': 'avoir'}), f1);
      final pourPoste = (await m.tirerPour(Appareil('M0', 'mere'), 0, 5000))['ops'] as List;
      expect({for (final o in pourPoste) (o as Map)['collection']}, contains('journalFiscal'), reason: 'un poste les reçoit');
      final pourTel = (await m.tirerPour(Appareil('T1', 'mobile', 'soignant'), 0, 5000))['ops'] as List;
      final vus = {for (final o in pourTel) (o as Map)['collection']};
      expect(vus.intersection(syncV3JamaisMobile), isEmpty, reason: 'jamais vers un téléphone : $vus');
    });
  });

  group('de bout en bout : deux fileuls réels, coupés de la mère, puis reconnectés', () {
    late Directory tmp;
    late HttpServer relais;
    late Mere mere;
    late String base;

    Future<Map<String, Object?>> chez(String methode, String chemin, [Object? corps]) async {
      final c = HttpClient();
      try {
        final r = await c.openUrl(methode, Uri.parse('$base$chemin'));
        r.headers.contentType = ContentType.json;
        r.headers.set('x-admin', 'adm');
        if (corps != null) r.add(utf8.encode(jsonEncode(corps)));
        final rep = await r.close();
        final txt = await utf8.decoder.bind(rep).join();
        final j = txt.isEmpty ? <String, Object?>{} : jsonDecode(txt);
        return {'statut': rep.statusCode, if (j is Map) ...j.cast<String, Object?>()};
      } finally {
        c.close(force: true);
      }
    }

    setUp(() async {
      tmp = Directory.systemTemp.createTempSync('sigh-tout-sync-');
      relais = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      relais.listen((req) async {
        try {
          await utf8.decoder.bind(req).join();
          req.response.headers.contentType = ContentType.json;
          req.response.write(req.uri.path == '/mere/appareils' ? '{"appareils":[]}' : '{}');
          await req.response.close();
        } catch (_) {/* relais d'essai arrêté pendant la requête */}
      }, onError: (Object _) {});
      mere = await Mere.creer(ConfigMere(port: 0, dbChemin: ':memory:', admin: 'adm', dossierSauvegardes: '${tmp.path}/s', relais: 'http://127.0.0.1:${relais.port}'));
      await mere.demarrer();
      base = 'http://127.0.0.1:${mere.portEcoute}';
    });
    tearDown(() async {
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

    Future<Fileul> poste(String nom) async {
      final c = await chez('POST', '/admin/code', {'etiquette': nom, 'role': 'fileul', 'par': 'admin'});
      expect(c['statut'], 200, reason: '$c');
      final f = Fileul(ConfigFileul(port: 0, mere: base, dbChemin: ':memory:', nom: nom));
      final (st, rep) = await f.commande('POST /appairer', {'code': c['code']}, const {});
      expect(st, 200, reason: '$rep');
      return f;
    }

    Map<String, Map<String, Object?>> confirme(Fileul f, String c) => {
          for (final r in f.base.select('SELECT id, data FROM confirme WHERE collection=?', [c])) '${r['id']}': (jsonDecode(r['data'] as String) as Map).cast<String, Object?>()
        };

    test('chacun saisit une naissance et modifie la même grossesse hors ligne ; à la reconnexion : tout est là partout, numéros distincts, conflit consigné', () async {
      final a = await poste('Maternité 1'), b = await poste('Maternité 2');
      // Une grossesse connue des deux postes avant la coupure.
      a.ecrire({'type': 'creer', 'collection': 'grossesses', 'fiche': 'GRO-1', 'champs': {'patiente': 'P1', 'terme': 30, 'statut': 'actif'}});
      await a.echangerMaintenant(pousser: true, tirerAussi: true);
      // « Envoyer et recevoir » tire AVANT d'envoyer : un second tirage rapporte au poste sa propre création (sinon il la modifierait sans l'avoir vue).
      await a.echangerMaintenant(tirerAussi: true);
      await b.echangerMaintenant(tirerAussi: true);
      expect(confirme(a, 'grossesses').keys, contains('GRO-1'));
      expect(confirme(b, 'grossesses').keys, contains('GRO-1'));

      // COUPURE : aucun échange. Chacun saisit de son côté.
      final fmt = {champFormatNumeroOrdre: 'N/{n}/{aaaa}', 'dateHeure': '2026-12-10T08:00', 'statut': 'actif'};
      a.ecrire({'type': 'creer', 'collection': 'naissances', 'fiche': 'A-NAI1', 'champs': {...fmt, 'reference': 'N/PROV-A-1/26', 'numeroOrdre': 'PROV-A-1'}});
      b.ecrire({'type': 'creer', 'collection': 'naissances', 'fiche': 'B-NAI1', 'champs': {...fmt, 'reference': 'N/PROV-B-1/26', 'numeroOrdre': 'PROV-B-1'}});
      a.ecrire({'type': 'modifier', 'collection': 'grossesses', 'fiche': 'GRO-1', 'champs': {'terme': 31}});
      b.ecrire({'type': 'modifier', 'collection': 'grossesses', 'fiche': 'GRO-1', 'champs': {'terme': 32, 'risque': 'eleve'}});

      // RECONNEXION.
      for (var i = 0; i < 2; i++) {
        await a.echangerMaintenant(pousser: true, tirerAussi: true);
        await b.echangerMaintenant(pousser: true, tirerAussi: true);
      }
      for (final f in [a, b]) {
        final nai = confirme(f, 'naissances');
        expect(nai.keys.toSet(), {'A-NAI1', 'B-NAI1'}, reason: 'aucune perte, chez chacun');
        expect(nai.values.map((x) => x['numeroOrdre']).toSet(), {'N/1/2026', 'N/2/2026'}, reason: 'aucun doublon de numéro, aucun provisoire restant');
        final g = confirme(f, 'grossesses')['GRO-1']!;
        expect(g['terme'], 31, reason: 'la première modification reçue est gardée');
        expect(g['risque'], 'eleve', reason: 'le champ que seul l’autre a touché est pris');
      }
      final conflits = (await mere.base.select("SELECT champ FROM conflits WHERE collection='grossesses'")).map((r) => r['champ']).toList();
      expect(conflits, ['terme'], reason: 'le conflit est consigné à la mère, nommé par son champ');
    });
  });
}
