// LA CAISSE PAR SESSIONS (BK, Direction, 23/11/2026) — RESTRICTIONS RETIRÉES (Direction, 30/11/2026 : « enlever les restrictions ») : la mère ACCEPTE au rejeu un encaissement daté
// après la clôture de sa session, comme celui daté avant ; rien ne bloque l'exploitation. VRAIE mère, VRAI fileul.
import 'dart:convert';
import 'dart:io';

import 'package:sigh_sync/sigh_sync.dart';
import 'package:test/test.dart';

void main() {
  late Directory tmp;
  setUp(() => tmp = Directory.systemTemp.createTempSync('sigh-rejeu-session-'));
  tearDown(() {
    try {
      tmp.deleteSync(recursive: true);
    } on FileSystemException {
      // Windows : un verrou de base résiduel ; le dossier est dans le répertoire temporaire.
    }
  });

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

  Map<String, Object?> creer(String collection, String id, Map<String, Object?> champs) => {'type': 'creer', 'collection': collection, 'fiche': id, 'champs': champs};

  test('un versement daté après la clôture de sa session est ACCEPTÉ par la mère (30/11/2026), comme celui daté avant', () async {
    final mere = await Mere.creer(ConfigMere(port: 0, dbChemin: '${tmp.path}/m.db', admin: 'adm', dossierSauvegardes: '${tmp.path}/sauv'));
    await mere.demarrer();
    addTearDown(mere.arreter);
    final base = 'http://127.0.0.1:${mere.portEcoute}';
    final code = (await http(base, 'POST', '/admin/code', {'role': 'fileul', 'etiquette': 'P'}))['code'];
    final f = Fileul(ConfigFileul(port: 0, mere: base, dbChemin: ':memory:'));
    expect((await f.commande('POST /appairer', {'code': code}, const {})).$1, 200);
    await f.commande('POST /plage', {'taille': 20}, const {});

    f.ecrire(creer('sessionsCaisse', 'S1', {'numero': 'SC-2026-0001', 'utilisateur': 'u1', 'statut': 'CLOTUREE', 'fermeLe': '2026-11-23T18:00:00', 'montantOuverture': 1000}));
    f.ecrire(creer('versements', 'V-AVANT', {'sessionId': 'S1', 'sens': 'versement', 'montant': 500, 'dateHeure': '2026-11-23T17:00:00'}));
    await f.cycle();
    f.ecrire(creer('versements', 'V-APRES', {'sessionId': 'S1', 'sens': 'versement', 'montant': 700, 'dateHeure': '2026-11-23T19:00:00'}));
    f.ecrire(creer('mouvementsCaisse', 'M-REGUL', {'sessionId': 'S1', 'sens': 'regularisation_ecart', 'montant': 100, 'dateHeure': '2026-11-24T09:00:00'}));
    await f.cycle();

    Future<int> n(String collection, String id) async => (await mere.base.select('SELECT COUNT(*) AS n FROM fiches WHERE collection=? AND id=?', [collection, id])).first['n'] as int;
    expect(await n('sessionsCaisse', 'S1'), 1);
    expect(await n('versements', 'V-AVANT'), 1, reason: 'daté avant la clôture');
    expect(await n('versements', 'V-APRES'), 1, reason: 'daté après la clôture : accepté (plus de refus, Direction, 30/11/2026)');
    expect(await n('mouvementsCaisse', 'M-REGUL'), 1, reason: 'la régularisation d’écart du comptable n’est pas un encaissement');
  });
}
