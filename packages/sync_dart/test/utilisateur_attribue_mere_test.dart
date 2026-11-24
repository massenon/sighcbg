// L'UTILISATEUR ATTRIBUÉ SUR SON POSTE (Direction, 24/11/2026) : une VRAIE mère, DEUX fileuls attribués à deux utilisateurs et un poste partagé. Chacun ne détient que ce qu'il
// a le droit de détenir (preuve par inspection de la base du fileul) ; la mère refuse l'empreinte d'un autre compte ou d'un compte révoqué ; la première connexion (empreinte du
// mot de passe défini au poste) est datée, notée « mot de passe défini » et notifiée sans secret ; un changement d'attribution et une modification du compte à la mère arrivent au poste.
import 'dart:convert';
import 'dart:io';

import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_sync/src/fileul.dart';
import 'package:sigh_sync/src/mere.dart';
import 'package:test/test.dart';

/// ÉCHÉANCE LARGE des requêtes du fileul vers la mère (24/11/2026) : en service elle est de 1,5 s ; sur une machine chargée (suite parallèle), une réponse de la VRAIE mère
/// la dépassait et l'échange levait « mere_ne_repond_pas » (cause prouvée en ramenant l'échéance à 5 ms : même refus). L'essai porte sur la logique, pas sur la vitesse.
const delaiEssaiMs = 120000;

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

  Future<void> referentiel(String col, String id, Map<String, Object?> champs) async {
    final r = await chez('POST', '/admin/referentiel', {'collection': col, 'fiche': id, 'champs': champs});
    expect(r['statut'], 'acceptee', reason: '$r');
  }

  String atome(String id, String definiLe) => jsonEncode({'id': id, 'utilisateurId': id, 'hash': 'H-$id-$definiLe', 'sel': 'S', 'algorithme': 'argon2id', 'definiLe': definiLe});

  Set<String> ids(Fileul f, String col) => {for (final r in f.base.select('SELECT id FROM confirme WHERE collection=?', [col])) '${r['id']}'};

  Future<Fileul> appairer(String etiquette, String? utilisateur) async {
    final c = await chez('POST', '/admin/code', {'etiquette': etiquette, 'role': 'fileul', 'profil': 'caissier', 'utilisateur': ?utilisateur, 'utilisateur_libelle': ?(utilisateur == null ? null : '$utilisateur (Caissier)')});
    expect(c['statut'], 200, reason: '$c');
    final f = Fileul(ConfigFileul(port: 0, mere: base, dbChemin: ':memory:', nom: etiquette, delaiMereMs: delaiEssaiMs));
    final (st, rep) = await f.commande('POST /appairer', {'code': c['code']}, const {});
    expect(st, 200, reason: '$rep');
    await f.echangerMaintenant(tirerAussi: true);
    return f;
  }

  Future<List<Map<String, Object?>>> resultats(Fileul f) async {
    final (_, e) = await f.commande('GET /etat', const {}, const {});
    return [for (final r in ((e! as Map)['resultats'] as List)) (r as Map).cast<String, Object?>()];
  }

  setUp(() async {
    tmp = Directory.systemTemp.createTempSync('sigh-utilisateur-attribue-');
    relais = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    // Le faux relais est FERMÉ de force au démontage, parfois pendant qu'un dépôt de la boucle de la mère (`/depot`) arrive encore : la lecture de la requête lève alors
    // « Connection closed while receiving data ». Sans garde, cette erreur sans rapport avec l'essai était imputée à l'essai en cours (échec vu sous la suite parallèle,
    // 24/11/2026, reproduit sous charge : `HttpException … uri = /depot` au `tearDown`). Le démontage d'un faux relais n'est pas l'objet de l'essai : l'erreur est absorbée ici.
    relais.listen((req) async {
      try {
        await utf8.decoder.bind(req).join();
        req.response.headers.contentType = ContentType.json;
        req.response.write(req.uri.path == '/mere/appareils' ? '{"appareils":[]}' : '{}');
        await req.response.close();
      } on IOException catch (_) {
        // relais fermé pendant l'échange
      }
    }, onError: (Object _) {});
    mere = await Mere.creer(ConfigMere(port: 0, dbChemin: ':memory:', admin: 'adm', dossierSauvegardes: '${tmp.path}/s', relais: 'http://127.0.0.1:${relais.port}'));
    await mere.demarrer();
    base = 'http://127.0.0.1:${mere.portEcoute}';
    // Les comptes de la clinique, tels que la mère les tient : fiche et empreinte (jamais un mot de passe).
    for (final (id, nom, statut) in [('USR001', 'Admin Un', 'actif'), ('USR002', 'Awa Caisse', 'actif'), ('USR003', 'Bio Labo', 'actif'), ('USR004', 'Ancien Agent', 'archive')]) {
      await referentiel('utilisateurs', id, {'id': id, 'identifiant': id.toLowerCase(), 'nomComplet': nom, 'role': 'caissier', 'statut': statut});
      await referentiel('identifiants', id, {'atome': atome(id, '2026-11-01T08:00:00.000Z')});
    }
    await referentiel('rbac', 'caissier', {'role': 'caissier'});
  });

  tearDown(() async {
    await mere.arreter();
    await relais.close(force: true);
    try {
      tmp.deleteSync(recursive: true);
    } catch (_) {}
  });

  test('DEUX POSTES ATTRIBUÉS ET UN POSTE PARTAGÉ : chacun ne détient que ses comptes (inspection de la base du fileul)', () async {
    final a = await appairer('Caisse 2', 'USR002');
    final b = await appairer('Labo', 'USR003');
    final p = await appairer('Accueil partagé', null);
    expect(ids(a, 'utilisateurs'), {'USR002'});
    expect(ids(a, 'identifiants'), {'USR002'});
    expect(ids(b, 'utilisateurs'), {'USR003'});
    expect(ids(b, 'identifiants'), {'USR003'});
    // Le poste partagé : tous les comptes, mais aucune empreinte des comptes attribués ailleurs (USR002, USR003) ni du compte archivé (USR004).
    expect(ids(p, 'utilisateurs'), {'USR001', 'USR002', 'USR003', 'USR004'});
    expect(ids(p, 'identifiants'), {'USR001'});
    // Rien de la base d'un poste attribué ne porte l'empreinte d'un autre compte.
    final brut = jsonEncode(a.base.select('SELECT data FROM confirme'));
    for (final autre in ['H-USR001', 'H-USR003', 'H-USR004']) {
      expect(brut, isNot(contains(autre)));
    }
    expect(ids(a, 'rbac'), {'caissier'}, reason: 'la configuration de la clinique arrive comme avant');
    // Un poste d'une version antérieure (sans instantané de comptes) ne reçoit, par le flux, que les fiches de SON utilisateur : le filtre est à la source.
    final ancien = await a.http1('GET', '/sync/pull?depuis=0&limite=500&epoch=${a.base.meta('epoch')}');
    final etrangers = [
      for (final o in (ancien['ops'] as List).cast<Map>())
        if (uaCollectionsComptes.contains(o['collection']) && o['fiche'] != 'USR002') o
    ];
    expect(etrangers, isEmpty);
    expect((ancien['ops'] as List).cast<Map>().where((o) => o['collection'] == 'identifiants' && o['fiche'] == 'USR002'), isNotEmpty);
    expect(a.comptesRefuses, 0);
  });

  test('PREMIÈRE CONNEXION ET CHANGEMENT DE MOT DE PASSE : l’empreinte voyage vers la mère, datée et notifiée ; les refus sont nommés', () async {
    final a = await appairer('Caisse 2', 'USR002');
    final b = await appairer('Labo', 'USR003');
    var app = ((await chez('GET', '/admin/etat'))['appareils'] as List).cast<Map>().singleWhere((x) => x['uuid'] == a.uuid);
    expect(app['premiere_connexion'], isNull);
    expect(app['mdp_defini'], 0);
    // Le poste A définit le mot de passe de SON utilisateur (première connexion) : seule l'empreinte part.
    a.ecrire({'collection': 'identifiants', 'fiche': 'USR002', 'type': 'modifier', 'champs': {'atome': atome('USR002', '2026-11-24T09:00:00.000Z')}});
    // ... et tente d'écrire celle d'un autre compte : refusée, nommée.
    a.ecrire({'collection': 'identifiants', 'fiche': 'USR001', 'type': 'creer', 'champs': {'atome': atome('USR001', '2026-11-24T09:00:00.000Z')}});
    await a.echangerMaintenant(pousser: true);
    final r = await resultats(a);
    expect(r.first['etat'], 'acceptee', reason: '$r');
    expect(r.last['etat'], 'refusee');
    expect(r.last['code'], uaPosteAttribueAUnAutre);
    app = ((await chez('GET', '/admin/etat'))['appareils'] as List).cast<Map>().singleWhere((x) => x['uuid'] == a.uuid);
    expect(app['premiere_connexion'], isA<int>());
    expect(app['mdp_defini'], 1);
    final journal = [for (final e in ((await chez('GET', '/admin/appairage/journal'))['evenements'] as List)) (e as Map).cast<String, Object?>()];
    final pc = journal.where((e) => e['type'] == appEvtPremiereConnexion).toList();
    expect(pc, hasLength(1));
    expect(pc.single['utilisateur'], 'USR002');
    expect(appNotification(pc.single).detail, contains('Première connexion de USR002 (Caissier)'));
    expect(jsonEncode(journal), isNot(contains('H-USR002')), reason: 'aucune empreinte au journal');
    // L'autre poste attribué ne reçoit jamais la nouvelle empreinte d'USR002.
    await b.echangerMaintenant(tirerAussi: true);
    expect(ids(b, 'identifiants'), {'USR003'});
    // Un second changement : la mère garde le plus récent ; pas de seconde « première connexion ».
    await a.echangerMaintenant(tirerAussi: true);
    a.ecrire({'collection': 'identifiants', 'fiche': 'USR002', 'type': 'modifier', 'champs': {'atome': atome('USR002', '2026-11-24T10:00:00.000Z')}});
    await a.echangerMaintenant(pousser: true);
    final f = await mere.lire('identifiants', 'USR002');
    expect('${f!.data['atome']}', contains('2026-11-24T10:00:00.000Z'));
    final journal2 = [for (final e in ((await chez('GET', '/admin/appairage/journal'))['evenements'] as List)) (e as Map)['type']];
    expect(journal2.where((t) => t == appEvtPremiereConnexion), hasLength(1));
    // Le compte est RÉVOQUÉ à la mère : un changement de mot de passe est refusé (COMPTE_REVOQUE) ; l'empreinte quitte le poste, la fiche reste (archivée).
    await referentiel('utilisateurs', 'USR002', {'statut': 'archive'});
    await a.echangerMaintenant(tirerAussi: true);
    a.ecrire({'collection': 'identifiants', 'fiche': 'USR002', 'type': 'modifier', 'champs': {'atome': atome('USR002', '2026-11-24T11:00:00.000Z')}});
    await a.echangerMaintenant(pousser: true);
    expect((await resultats(a)).last['code'], uaCompteRevoque);
    await a.echangerMaintenant(tirerAussi: true);
    expect(ids(a, 'utilisateurs'), {'USR002'});
    expect(ids(a, 'identifiants'), isEmpty);
  });

  test('CHANGEMENT D’ATTRIBUTION ET COMPTE MODIFIÉ À LA MÈRE : le poste suit, l’ancien compte disparaît de sa base', () async {
    final a = await appairer('Caisse 2', 'USR002');
    final b = await appairer('Labo', 'USR003');
    // La mère modifie le compte attribué à B : B le reçoit.
    await referentiel('utilisateurs', 'USR003', {'nomComplet': 'Bio Labo Junior'});
    await b.echangerMaintenant(tirerAussi: true);
    final fiche = b.vue('utilisateurs', 'USR003').data;
    expect(fiche['nomComplet'], 'Bio Labo Junior');
    // La mère crée un compte et l'attribue au poste A (« Modifier ») : A ne détient plus que lui.
    await referentiel('utilisateurs', 'USR005', {'id': 'USR005', 'identifiant': 'usr005', 'nomComplet': 'Nouvel Agent', 'role': 'caissier', 'statut': 'actif'});
    final m = await chez('POST', '/admin/appareil/modifier', {'uuid': a.uuid, 'utilisateur': 'USR005', 'utilisateur_libelle': 'Nouvel Agent (Caissier)', 'par': 'admin'});
    expect(m['statut'], 200, reason: '$m');
    await a.echangerMaintenant(tirerAussi: true);
    expect(a.utilisateurPoste, 'USR005');
    expect(ids(a, 'utilisateurs'), {'USR005'});
    expect(ids(a, 'identifiants'), isEmpty, reason: 'le nouveau compte n’a pas encore de mot de passe : il se connectera avec un code');
    expect(jsonEncode(a.base.select('SELECT data FROM confirme')), isNot(contains('H-USR002')));
  });

  test('REFUS À L’ARRIVÉE : une fiche de compte étrangère dans un instantané n’est jamais rangée', () async {
    final a = await appairer('Caisse 2', 'USR002');
    a.appliquerComptes({
      'v': 'falsifie',
      'fiches': [
        {'collection': 'utilisateurs', 'id': 'USR002', 'data': {'nomComplet': 'Awa'}, 'fieldseq': {}, 'archive': false},
        {'collection': 'identifiants', 'id': 'USR001', 'data': {'atome': atome('USR001', 'x')}, 'fieldseq': {}, 'archive': false},
      ]
    });
    expect(ids(a, 'identifiants'), isEmpty);
    expect(ids(a, 'utilisateurs'), {'USR002'});
    expect(a.comptesRefuses, 1);
  });
}
