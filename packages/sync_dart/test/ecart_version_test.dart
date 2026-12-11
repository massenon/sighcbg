// L'ÉCART DE VERSION mère / fileul (Direction, 23/11/2026, BG 2 et BG 5) : un fileul d'un format plus ancien ou plus récent de plus que la tolérance reçoit l'erreur 426 nommée et GARDE SA FILE ;
// pendant un déploiement (état explicite), deux versions sont tolérées ; le démarrage ne migre jamais seul. VRAIE mère, VRAI fileul.
import 'dart:convert';
import 'dart:io';

import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_sync/sigh_sync.dart';
import 'package:test/test.dart';

void main() {
  late Directory tmp;
  late Mere mere;
  late String base;
  setUp(() async {
    tmp = Directory.systemTemp.createTempSync('sigh-ecart-');
    mere = await Mere.creer(ConfigMere(port: 0, dbChemin: '${tmp.path}/m.db', admin: 'adm', dossierSauvegardes: '${tmp.path}/sauv'));
    await mere.demarrer();
    base = 'http://127.0.0.1:${mere.portEcoute}';
  });
  tearDown(() async {
    await mere.arreter();
    try {
      tmp.deleteSync(recursive: true);
    } on FileSystemException {
      // Windows : verrou résiduel dans le répertoire temporaire.
    }
  });

  Future<Map<String, Object?>> http(String m, String p, {Object? corps, Map<String, String> entetes = const {'x-admin': 'adm'}}) async {
    final c = HttpClient();
    final r = await c.openUrl(m, Uri.parse('$base$p'));
    r.headers.contentType = ContentType.json;
    entetes.forEach(r.headers.set);
    if (corps != null) r.add(utf8.encode(jsonEncode(corps)));
    final rep = await r.close();
    final txt = await utf8.decoder.bind(rep).join();
    c.close();
    final j = txt.isEmpty ? <String, Object?>{} : jsonDecode(txt);
    return {'statut': rep.statusCode, if (j is Map) ...j.cast<String, Object?>()};
  }

  /// Un fileul appairé qui déclare le format [schema].
  Future<Fileul> poste(int schema) async {
    final code = (await http('POST', '/admin/code', corps: {'role': 'fileul', 'etiquette': 'P$schema'}))['code'];
    final f = Fileul(ConfigFileul(port: 0, mere: base, dbChemin: ':memory:'))..schemaDonnees = () => schema;
    expect((await f.commande('POST /appairer', {'code': code}, const {})).$1, 200);
    return f;
  }

  Future<void> mereAuFormat(int n) => mere.base.poserMeta(schemaCleMeta, n);

  test('le fileul à un format d\'écart est accepté ; au-delà : 426 nommé, la file est gardée, et rien n\'est perdu au retour', () async {
    final f = await poste(schemaDonneesCourant);
    await f.commande('POST /plage', {'taille': 20}, const {});
    await mereAuFormat(schemaDonneesCourant + 2);
    f.ecrire({'type': 'creer', 'collection': 'patients', 'fiche': 'fiche-1', 'champs': {'nom': 'PATIENT1', 'dateCreation': '2026-11-23'}});
    await f.cycle();
    expect(f.etat.derniereErreur, 'ECART_VERSION_FILEUL_ANCIEN');
    expect(f.etat.ecartVersion?['statut'], 426);
    expect(f.etat.ecartVersion?['code'], 'ECART_VERSION_FILEUL_ANCIEN');
    expect(f.etat.ecartVersion?['geste'], contains('Mettre ce poste à jour'));
    expect(f.etat.ecartVersion?['sens'], 'fileul_ancien');
    expect((await mere.base.select("SELECT COUNT(*) AS n FROM fiches WHERE collection='patients'")).first['n'], 0, reason: 'rien n\'a été reçu');
    expect(f.etatPortable()['file'], hasLength(1), reason: 'la saisie reste dans la file du fileul');
    // La mère revient à un écart toléré : la file part, l'état de refus s'efface.
    await mereAuFormat(schemaDonneesCourant + 1);
    await f.cycle();
    expect(f.etat.ecartVersion, isNull);
    expect((await mere.base.select("SELECT COUNT(*) AS n FROM fiches WHERE collection='patients'")).first['n'], 1);
    expect(f.etatPortable()['file'], isEmpty);
  });

  test('le code HTTP est 426 et le corps nomme le refus ; un fileul qui ne déclare rien n\'est pas refusé', () async {
    final code = (await http('POST', '/admin/code', corps: {'role': 'fileul', 'etiquette': 'X'}))['code'];
    // Le canal local chiffré (10/12/2026) : un appairage EN CLAIR est refusé en nommant (`enveloppe_requise`) ; le format des données voyage DANS l'enveloppe.
    final clair = await http('POST', '/appairage', corps: {'code': code, 'uuid': 'u-neuf'}, entetes: {'x-sigh-schema': '$schemaDonneesCourant'});
    expect(clair['statut'], 426);
    expect(clair['code'], 'enveloppe_requise');
    expect(clair['geste'], contains('Mettre à jour ce poste'));
    final adresse = 'http://127.0.0.1:${mere.portEcoute}';
    Future<Map<String, Object?>> canal(String methode, String chemin, {Map<String, Object?>? corps, String? jeton, String? code, String? schema}) async {
      final (st, j) = await appelCanalLocal(adresse, 'u-neuf', methode, chemin, corps: corps, jeton: jeton, code: code, schema: schema);
      return {'statut': st, ...j};
    }

    final r = await canal('POST', '/appairage', corps: {'code': code, 'uuid': 'u-neuf'}, code: '$code', schema: '9');
    expect(r['statut'], 426);
    expect(r['code'], 'ECART_VERSION_FILEUL_RECENT');
    expect(r['motif'], contains('mère se met à jour d’abord'));
    // Le code n'a pas été consommé : le même fileul, mis au bon format, s'appaire.
    final ok = await canal('POST', '/appairage', corps: {'code': code, 'uuid': 'u-neuf'}, code: '$code', schema: '$schemaDonneesCourant');
    expect(ok['statut'], 200);
    final jeton = '${ok['jeton']}';
    final sans = await canal('GET', '/sync/pull?depuis=0&epoch=1', jeton: jeton);
    expect(sans['statut'], isNot(426), reason: 'sans en-tête, on ne devine pas le format');
  });

  test('pendant un DÉPLOIEMENT déclaré, deux versions sont tolérées ; terminé, une seule ; un fileul plus récent reste refusé', () async {
    await mereAuFormat(schemaDonneesCourant + 3);
    final f2 = await poste(schemaDonneesCourant + 1);
    await f2.cycle();
    expect(f2.etat.derniereErreur, 'ECART_VERSION_FILEUL_ANCIEN', reason: 'écart 2 sans déploiement');
    var etat = await http('POST', '/admin/maj/deploiement', corps: {'actif': true});
    expect(etat['deploiement'], isTrue);
    expect(etat['texte'], contains('Déploiement en cours'));
    await f2.cycle();
    expect(f2.etat.ecartVersion, isNull, reason: 'écart 2 toléré pendant le déploiement');
    final f3 = await poste(schemaDonneesCourant);
    await f3.cycle();
    expect(f3.etat.derniereErreur, 'ECART_VERSION_FILEUL_ANCIEN', reason: 'écart 3 : refusé même en déploiement');
    etat = await http('POST', '/admin/maj/deploiement', corps: {'actif': false});
    expect(etat['deploiement'], isFalse);
    await f2.cycle();
    expect(f2.etat.derniereErreur, 'ECART_VERSION_FILEUL_ANCIEN');
  });

  test('la tolérance est le RÉGLAGE daté de la mère (borné) : 3 versions tolérées si la clinique le règle', () async {
    await mereAuFormat(schemaDonneesCourant + 3);
    final d = definitionDeParametre(cleMajEcartVersionTolere)!;
    final v = Parametre(cle: cleMajEcartVersionTolere, famille: d.famille, type: d.type, valeur: 3, defaut: d.defaut, dateEffet: '2000-01-01', version: 1, auteur: 'Test', motif: 'essai', creeLe: '2026-11-23T08:00:00.000Z').toJson();
    await mere.base.exec('INSERT INTO fiches(collection,id,data,fieldseq,archive) VALUES(?,?,?,?,0)', [parCollectionParametres, '$cleMajEcartVersionTolere@2000-01-01@1', jsonEncode({...v, 'statut': 'actif'}), '{}']);
    final f = await poste(schemaDonneesCourant);
    await f.cycle();
    expect(f.etat.ecartVersion, isNull);
  });

  test('l\'état de l\'écran : format de la mère, du logiciel, de chaque fileul ; le format se pose EXPLICITEMENT et ne dépasse jamais le logiciel', () async {
    final f = await poste(schemaDonneesCourant);
    await f.cycle();
    final e = await http('GET', '/admin/maj/etat');
    expect(e['schemaMere'], schemaDonneesCourant);
    expect(e['logiciel'], schemaDonneesCourant);
    expect(e['deploiement'], isFalse);
    final fileuls = (e['fileuls'] as List).cast<Map>();
    expect(fileuls.single['schema'], schemaDonneesCourant);
    expect(fileuls.single['verdict'], 'identique');
    final trop = await http('POST', '/admin/maj/schema', corps: {'schema': schemaDonneesCourant + 1});
    expect(trop['statut'], 409);
    expect(trop['code'], 'SCHEMA_PLUS_RECENT');
    final bas = await http('POST', '/admin/maj/schema', corps: {'schema': 0});
    expect(bas['code'], 'SCHEMA_PLUS_ANCIEN', reason: 'on ne rabaisse pas par erreur');
    expect((await http('POST', '/admin/maj/schema', corps: {'schema': 0, 'retourArriere': true}))['schemaMere'], 0, reason: 'un retour arrière déclaré le permet');
  });

  test('l\'administrateur de la mère est exigé pour l\'état et le déploiement', () async {
    expect((await http('GET', '/admin/maj/etat', entetes: {}))['statut'], 403);
    expect((await http('POST', '/admin/maj/deploiement', corps: {'actif': true}, entetes: {}))['statut'], 403);
  });
}
