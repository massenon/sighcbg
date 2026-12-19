// La suppression physique se lance DEPUIS LA MÈRE (Direction, 21/11/2026) : elle diffuse aux fileuls son changement d'époque ET dit qu'il vient d'une suppression physique ; un fileul qui
// l'apprend avertit son application (qui purge l'activité de son magasin). Un changement d'époque dû à autre chose (restauration de la mère) n'avertit personne. VRAIE mère, VRAIS fileuls.
import 'dart:convert';
import 'dart:io';

import 'package:sigh_domaine/sigh_domaine.dart' show IdentiteClinique;
import 'package:sigh_sync/sigh_sync.dart';
import 'package:test/test.dart';

void main() {
  late Directory tmp;
  setUp(() => tmp = Directory.systemTemp.createTempSync('sigh-suppr-fileul-'));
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

  Future<Fileul> poste(String base) async {
    final code = (await http(base, 'POST', '/admin/code', {'role': 'fileul', 'etiquette': 'P'}))['code'];
    final f = Fileul(ConfigFileul(port: 0, mere: base, dbChemin: ':memory:'));
    expect((await f.commande('POST /appairer', {'code': code}, const {})).$1, 200);
    return f;
  }

  Map<String, Object?> patient(String n) => {'type': 'creer', 'collection': 'patients', 'fiche': 'fiche-$n', 'champs': {'nom': 'PATIENT$n', 'dateCreation': '2026-11-21'}};

  test('la suppression physique de la mère est annoncée aux fileuls (une seule fois) ; une restauration de la mère ne l\'est pas', () async {
    final mere = await Mere.creer(ConfigMere(port: 0, dbChemin: '${tmp.path}/m.db', admin: 'adm', dossierSauvegardes: '${tmp.path}/sauv'));
    await mere.demarrer();
    addTearDown(mere.arreter);
    final base = 'http://127.0.0.1:${mere.portEcoute}';
    final f1 = await poste(base), f2 = await poste(base);
    final recu1 = <int>[], recu2 = <int>[];
    f1.surSuppressionPhysique = recu1.add;
    f2.surSuppressionPhysique = recu2.add;
    await f1.commande('POST /plage', {'taille': 20}, const {});
    f1.ecrire(patient('1'));
    await f1.cycle();
    await f2.cycle();
    expect((await mere.base.select('SELECT COUNT(*) AS n FROM fiches WHERE collection=?', ['patients'])).first['n'], 1);
    expect(recu1, isEmpty);

    // La mère supprime physiquement (toutes les gardes de la mère tenues).
    expect((await http(base, 'POST', '/admin/reinit-fenetre', {'ouvrir': true}))['statut'], 200);
    final fait = await http(base, 'POST', '/admin/reinitialiser',
        {'confirmation': IdentiteClinique.confirmationReinit, 'second': 'Dr Direction', 'mode': 'supprimer', 'suppression_physique': true});
    expect(fait['statut'], 200, reason: '$fait');
    expect(fait['epoch'], 2);
    expect((await mere.base.select('SELECT COUNT(*) AS n FROM fiches WHERE collection=?', ['patients'])).first['n'], 0);

    // Les fileuls la reçoivent à leur prochain contact : ils changent d'époque ET sont avertis, une fois.
    await f1.cycle();
    await f2.cycle();
    await f1.cycle();
    expect(recu1, [2], reason: 'F1 est averti une fois, avec l\'époque de la suppression');
    expect(recu2, [2]);

    // Un changement d'époque dû à une RESTAURATION de la mère (pas à une suppression) n'avertit personne : les fileuls n'effacent rien.
    await mere.base.poserMeta('epoch', 3);
    await f1.cycle();
    await f1.cycle();
    expect(recu1, [2], reason: 'époque 3 sans suppression : pas de purge');
    expect(f1.base.metaInt('epoch'), 3);
  });

  test('un fileul qui découvre l\'époque d\'une suppression physique en retard (deux changements d\'époque) est averti aussi', () async {
    final mere = await Mere.creer(ConfigMere(port: 0, dbChemin: '${tmp.path}/m2.db', admin: 'adm', dossierSauvegardes: '${tmp.path}/sauv2'));
    await mere.demarrer();
    addTearDown(mere.arreter);
    final base = 'http://127.0.0.1:${mere.portEcoute}';
    final f = await poste(base);
    final recu = <int>[];
    f.surSuppressionPhysique = recu.add;
    await f.cycle();
    await http(base, 'POST', '/admin/reinit-fenetre', {'ouvrir': true});
    await http(base, 'POST', '/admin/reinitialiser',
        {'confirmation': IdentiteClinique.confirmationReinit, 'second': 'Dr Direction', 'mode': 'supprimer', 'suppression_physique': true});
    await mere.base.poserMeta('epoch', 3);
    await f.cycle();
    expect(recu, [2], reason: 'la suppression (époque 2) précède la restauration (époque 3) : le fileul, resté à l\'époque 1, doit purger');
  });
}
