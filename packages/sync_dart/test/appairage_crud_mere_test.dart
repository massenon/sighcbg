// LE CRUD DE L'APPAIRAGE À LA MÈRE (Direction, 24/11/2026) : code attribué à un utilisateur système, modifié, annulé (jamais expiré : pas d'expiration, 03/12/2026) ; appareil appairé, modifié (profil daté,
// utilisateur), révoqué (motif obligatoire, jamais supprimé) ; échec nommé ; journal d'appairage sans le code ; le FILEUL télécharge sa configuration et son attribution
// par la synchronisation (HTTP vers la mère, réseau local). Une vraie mère, un vrai fileul ; un relais minimal (le relais n'est pas sur le chemin d'un fileul).
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_sync/src/commun.dart' show delaiReponseRelaisDefautMs;
import 'package:sigh_sync/src/fileul.dart';
import 'package:sigh_sync/src/mere.dart';
import 'package:test/test.dart';

void main() {
  late Directory tmp;
  late HttpServer relais;
  late Mere mere;
  late String base;

  Future<Map<String, Object?>> chez(String m, String p, [Object? corps]) async {
    final c = HttpClient();
    try {
      final r = await c.openUrl(m, Uri.parse('$base$p'));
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

  Future<List<Map<String, Object?>>> journal() async => [for (final e in ((await chez('GET', '/admin/appairage/journal'))['evenements'] as List)) (e as Map).cast<String, Object?>()];
  Future<Map<String, Object?>> etat() => chez('GET', '/admin/etat');
  Fileul fileul() => Fileul(ConfigFileul(port: 0, mere: base, dbChemin: ':memory:'));

  Future<void> demarrer() async {
    mere = await Mere.creer(ConfigMere(port: 0, dbChemin: ':memory:', admin: 'adm', dossierSauvegardes: '${tmp.path}/s', relais: 'http://127.0.0.1:${relais.port}'));
    await mere.demarrer();
    base = 'http://127.0.0.1:${mere.portEcoute}';
  }

  setUp(() async {
    tmp = Directory.systemTemp.createTempSync('sigh-appairage-crud-');
    relais = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    // ARRÊT PROPRE (10/12/2026) : une requête de la mère peut être en vol quand le relais d'essai s'arrête ; sa lecture ou sa réponse échoue alors. L'échec est gardé ICI (il ne remonte
    // plus dans la zone du test, où il faisait échouer un test pourtant juste).
    relais.listen((req) async {
      try {
        await utf8.decoder.bind(req).join();
        req.response.headers.contentType = ContentType.json;
        req.response.write(req.uri.path == '/mere/appareils' ? '{"appareils":[]}' : '{}');
        await req.response.close();
      } catch (_) {/* relais d'essai arrêté pendant la requête */}
    }, onError: (Object _) {});
  });
  tearDown(() async {
    // La mère s'arrête D'ABORD (plus aucune requête nouvelle vers le relais) ; le relais se ferme ensuite en laissant finir ce qui est en vol, de force seulement après 5 s.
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

  test('CRÉER : le code est ATTRIBUÉ à un utilisateur système ; un seul appairage actif par utilisateur ; aucune durée ni échéance ; le journal ne contient jamais le code', () async {
    await demarrer();
    final c = await chez('POST', '/admin/code', {'etiquette': 'Caisse 2', 'role': 'fileul', 'profil': 'caissier', 'utilisateur': 'USR002', 'utilisateur_libelle': 'Awa Caisse (Caissier)', 'par': 'admin'});
    expect(c['statut'], 200, reason: '$c');
    expect(c['ref'], isA<String>());
    expect(c.containsKey('validite_s'), isFalse, reason: 'un code n’a pas de durée de validité');
    expect(c.containsKey('expire'), isFalse, reason: 'ni d’échéance');
    final codes = (await etat())['codes'] as List;
    expect(codes, hasLength(1));
    expect((codes.single as Map)['utilisateur'], 'USR002');
    expect((codes.single as Map)['utilisateur_libelle'], 'Awa Caisse (Caissier)');
    expect((codes.single as Map).containsKey('code'), isFalse);
    final deux = await chez('POST', '/admin/code', {'etiquette': 'Autre', 'role': 'fileul', 'utilisateur': 'USR002'});
    expect(deux['statut'], 409);
    expect(deux['code'], 'utilisateur_deja_appaire');
    final j = await journal();
    expect(j.map((e) => e['type']), [appEvtCodeEmis]);
    expect(jsonEncode(j), isNot(contains('${c['code']}')), reason: 'le code ne figure jamais au journal');
  });

  test('MODIFIER un code en attente, puis le FILEUL l’utilise : appareil appairé avec l’utilisateur, configuration téléchargée par la synchronisation', () async {
    await demarrer();
    // La configuration de la clinique, telle que la mère la tient (comptes, identifiants hachés, rôles, paramètres, référentiel).
    var n = 0;
    for (final (col, id, champs) in [
      ('utilisateurs', 'USR003', {'nomComplet': 'Bio Labo', 'role': 'laborantin', 'statut': 'actif'}),
      ('identifiants', 'USR003', {'hash': 'h', 'sel': 's'}),
      ('rbac', 'laborantin', {'role': 'laborantin'}),
      (parCollectionParametres, 'p1', {'cle': 'x', 'valeur': 1}),
      ('specialites', 'S1', {'nom': 'Biologie'}),
    ]) {
      await mere.journaliser({'id': 'cfg-${n++}', 'collection': col, 'fiche': id, 'type': 'creer', 'hlc': 1}, champs, 'mere');
      // Les comptes voyagent par l'INSTANTANÉ DE COMPTES (24/11/2026), lu dans les fiches de la mère.
      await mere.ecrire(col, id, Fiche(champs, const {}, false));
    }
    final c = await chez('POST', '/admin/code', {'etiquette': 'Labo', 'role': 'fileul', 'utilisateur': 'USR009', 'utilisateur_libelle': 'Erreur'});
    final m = await chez('POST', '/admin/code/modifier', {'ref': c['ref'], 'utilisateur': 'USR003', 'utilisateur_libelle': 'Bio Labo (Laborantin)', 'profil': 'laborantin', 'par': 'admin'});
    expect(m['statut'], 200, reason: '$m');
    final f = fileul();
    final (st, rep) = await f.commande('POST /appairer', {'code': c['code']}, const {});
    expect(st, 200, reason: '$rep');
    expect(f.utilisateurPoste, 'USR003');
    expect(f.profilPoste, 'laborantin');
    final app = ((await etat())['appareils'] as List).cast<Map>().singleWhere((a) => a['uuid'] == f.uuid);
    expect(app['utilisateur'], 'USR003');
    expect(app['utilisateur_libelle'], 'Bio Labo (Laborantin)');
    expect(app['etat'], 'actif');
    await f.echangerMaintenant(tirerAussi: true);
    final recus = {for (final r in f.base.select('SELECT collection FROM confirme')) r['collection']};
    expect(recus, containsAll(['utilisateurs', 'identifiants', 'rbac', parCollectionParametres, 'specialites']),
        reason: 'à sa première connexion le fileul télécharge la configuration par la synchronisation');
    expect(((await etat())['appareils'] as List).cast<Map>().single['version'], startsWith('format '), reason: 'la version annoncée par le poste est tenue');
    expect((await journal()).map((e) => e['type']), [appEvtCodeEmis, appEvtCodeModifie, appEvtAppareilAppaire]);
  });

  test('MODIFIER un appareil appairé : nouveau profil daté et nouvel utilisateur, reçus par le fileul à son prochain échange', () async {
    await demarrer();
    final c = await chez('POST', '/admin/code', {'etiquette': 'Accueil', 'role': 'fileul', 'profil': 'reception', 'utilisateur': 'USR010'});
    final f = fileul();
    await f.commande('POST /appairer', {'code': c['code']}, const {});
    final v0 = ((await etat())['appareils'] as List).cast<Map>().single['profil_version'];
    await Future<void>.delayed(const Duration(milliseconds: 5));
    final m = await chez('POST', '/admin/appareil/modifier', {'uuid': f.uuid, 'etiquette': 'Accueil 1', 'profil': 'caissier', 'utilisateur': 'USR011', 'utilisateur_libelle': 'Eli (Caissier)', 'par': 'admin'});
    expect(m['statut'], 200, reason: '$m');
    expect(m['profil_version'] as int, greaterThan(v0 as int), reason: 'le profil changé reçoit une nouvelle version datée');
    await f.echangerMaintenant(tirerAussi: true);
    expect(f.profilPoste, 'caissier');
    expect(f.utilisateurPoste, 'USR011');
    expect((await journal()).last['type'], appEvtAppareilModifie);
  });

  test('RÉVOQUER : motif obligatoire ; l’appareil est coupé à son prochain échange ; la ligne reste (RG-14)', () async {
    await demarrer();
    final c = await chez('POST', '/admin/code', {'etiquette': 'Compta', 'role': 'fileul', 'utilisateur': 'USR012'});
    final f = fileul();
    await f.commande('POST /appairer', {'code': c['code']}, const {});
    expect((await chez('POST', '/admin/appareil/revoquer', {'uuid': f.uuid}))['code'], 'motif_requis');
    final r = await chez('POST', '/admin/appareil/revoquer', {'uuid': f.uuid, 'motif': 'Poste remplacé', 'par': 'admin'});
    expect(r['statut'], 200, reason: '$r');
    final app = ((await etat())['appareils'] as List).cast<Map>().single;
    expect(app['etat'], 'revoque');
    expect(app['motif_revocation'], 'Poste remplacé');
    expect(app['revoque_le'], isNotNull);
    await f.echangerMaintenant(tirerAussi: true).catchError((Object _) {});
    expect(f.etat.suspendu, isTrue, reason: 'coupé à son prochain échange');
    final j = await journal();
    expect(j.last['type'], appEvtAppareilRevoque);
    expect(j.last['motif'], 'Poste remplacé');
    // L'utilisateur est libre : un nouveau code peut lui être attribué.
    expect((await chez('POST', '/admin/code', {'etiquette': 'Compta 2', 'role': 'fileul', 'utilisateur': 'USR012'}))['statut'], 200);
  });

  test('ANNULER un code (motif), ÉCHEC nommé à l’usage ; code inconnu journalisé ; un code non utilisé et non annulé ne s’éteint JAMAIS', () async {
    await demarrer();
    final c = await chez('POST', '/admin/code', {'etiquette': 'P', 'role': 'fileul', 'utilisateur': 'USR020'});
    expect((await chez('POST', '/admin/code/annuler', {'ref': c['ref']}))['code'], 'motif_requis');
    expect((await chez('POST', '/admin/code/annuler', {'ref': c['ref'], 'motif': 'Erreur de nom'}))['statut'], 200);
    final clos = (await etat())['codes_clos'] as List;
    expect((clos.single as Map)['annule'], 1);
    final f = fileul();
    final (st, rep) = await f.commande('POST /appairer', {'code': c['code']}, const {});
    expect(st, 403);
    expect((rep as Map)['code'], 'code_annule');
    await f.commande('POST /appairer', {'code': 'ZZZZZZZZ'}, const {});
    final d = await chez('POST', '/admin/code', {'etiquette': 'Q', 'role': 'fileul'});
    expect(d['statut'], 200);
    // Une ligne de la base d'avant le 03/12/2026 peut porter une échéance dépassée : elle est IGNORÉE, le code sert encore (lecture tolérante).
    await mere.base.exec('UPDATE codes SET expire=1 WHERE ref=?', [d['ref']]);
    await Future<void>.delayed(const Duration(milliseconds: 400));
    expect(((await etat())['codes'] as List).any((x) => (x as Map)['ref'] == d['ref']), isTrue, reason: 'un code émis reste en attente, quelle que soit l’ancienne échéance');
    final j = await journal();
    expect(j.map((e) => e['type']), [appEvtCodeEmis, appEvtCodeAnnule, appEvtEchec, appEvtEchec, appEvtCodeEmis]);
    expect(j[2]['motif_code'], 'code_annule');
    expect(j[3]['motif_code'], 'code_invalide');
    expect(jsonEncode(j), isNot(contains('ZZZZZZZZ')), reason: 'le code saisi n’est jamais journalisé');
    final (ok, _) = await fileul().commande('POST /appairer', {'code': d['code']}, const {});
    expect(ok, 200, reason: 'le code non utilisé et non annulé sert, sans limite de durée');
  });

  test('le DÉLAI D’ATTENTE du relais est un RÉGLAGE daté (relais.delaiReponseMs) : valeur d’attente de la définition, version en vigueur relue, hors bornes ignorée ; le mobile reçoit la valeur injectée', () async {
    await demarrer();
    final d = definitionDeParametre(cleDelaiReponseRelais)!;
    expect(mere.delaiRelaisMs, seuilSeme(cleDelaiReponseRelais), reason: 'sans version posée : la valeur d’attente de la définition');
    Future<void> regler(Object v, int version) => mere.base.exec('INSERT INTO fiches(collection,id,data,fieldseq,archive) VALUES(?,?,?,?,?)', [
          parCollectionParametres, '$cleDelaiReponseRelais@2000-01-0$version@$version',
          jsonEncode({...Parametre(cle: cleDelaiReponseRelais, famille: d.famille, type: d.type, valeur: v, defaut: d.defaut, dateEffet: '2000-01-0$version', version: version, auteur: 'Test', motif: 'essai', creeLe: '2026-11-24T08:00:00.000').toJson(), 'statut': 'actif'}),
          '{}', 0
        ]);
    await regler(40000, 1);
    await mere.relireDelaiRelais();
    expect(mere.delaiRelaisMs, 40000);
    await regler(10, 2);
    await mere.relireDelaiRelais();
    expect(mere.delaiRelaisMs, seuilSeme(cleDelaiReponseRelais), reason: 'hors bornes : la valeur d’attente, jamais zéro');
    expect(delaiReponseRelaisDefautMs(), d.defaut);
  });

  test('plusieurs codes clos (annulés) du même utilisateur : un seul est listé (plus de doublons à chaque « Régénérer », 26/11/2026)', () async {
    await demarrer();
    for (var k = 0; k < 3; k++) {
      final c = await chez('POST', '/admin/code', {'etiquette': 'P', 'role': 'fileul', 'utilisateur': 'USR030'});
      await chez('POST', '/admin/code/annuler', {'ref': c['ref'], 'motif': 'Régénéré'});
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    final clos = (await etat())['codes_clos'] as List;
    expect(clos.where((c) => (c as Map)['utilisateur'] == 'USR030'), hasLength(1));
  });

  test('RETIRER DE LA LISTE un code clos (annulé, motif obligatoire) : jamais un code encore valable, la ligne quitte le tableau mais reste au journal (26/11/2026)', () async {
    await demarrer();
    final c = await chez('POST', '/admin/code', {'etiquette': 'P', 'role': 'fileul', 'utilisateur': 'USR040'});
    expect((await chez('POST', '/admin/code/retirer', {'ref': c['ref'], 'motif': 'Nettoyage'}))['code'], 'code_ouvert');
    await chez('POST', '/admin/code/annuler', {'ref': c['ref'], 'motif': 'Erreur'});
    expect((await chez('POST', '/admin/code/retirer', {'ref': c['ref']}))['code'], 'motif_requis');
    expect((await chez('POST', '/admin/code/retirer', {'ref': c['ref'], 'motif': 'Nettoyage'}))['statut'], 200);
    expect(((await etat())['codes_clos'] as List).where((x) => (x as Map)['ref'] == c['ref']), isEmpty);
    expect((await journal()).any((e) => e['type'] == appEvtCodeRetire && e['motif'] == 'Nettoyage'), isTrue);
  });
}
