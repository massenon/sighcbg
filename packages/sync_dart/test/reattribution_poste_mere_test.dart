// LA RÉATTRIBUTION D'UN POSTE FILEUL (décision de la Direction du 24/11/2026 : « nouveau code d'appairage à usage unique pour le nouvel utilisateur, qui définit son mot de passe à sa première
// connexion »). Une VRAIE mère et un vrai fileul : « Modifier » l'utilisateur attribué rend un code UNE fois ; la mère n'en garde que l'empreinte Argon2id ; le poste la reçoit à son prochain échange,
// ne garde plus le compte de l'ancien utilisateur ; la première connexion du nouveau efface l'empreinte à la mère ; journal et cloche sans secret. Les téléphones appairés avant l'utilisateur attribué
// sont dits « à réappairer » (code PIN). Données fictives.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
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

  Future<void> referentiel(String col, String id, Map<String, Object?> champs) async {
    final r = await chez('POST', '/admin/referentiel', {'collection': col, 'fiche': id, 'champs': champs});
    expect(r['statut'], 'acceptee', reason: '$r');
  }

  String atome(String id, String definiLe) => jsonEncode({'id': id, 'utilisateurId': id, 'hash': 'H-$id-$definiLe', 'sel': 'S', 'algorithme': 'argon2id', 'definiLe': definiLe});
  Set<String> ids(Fileul f, String col) => {for (final r in f.base.select('SELECT id FROM confirme WHERE collection=?', [col])) '${r['id']}'};

  setUp(() async {
    tmp = Directory.systemTemp.createTempSync('sigh-reattribution-');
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
    mere = await Mere.creer(ConfigMere(port: 0, dbChemin: ':memory:', admin: 'adm', dossierSauvegardes: '${tmp.path}/s', relais: 'http://127.0.0.1:${relais.port}'));
    await mere.demarrer();
    base = 'http://127.0.0.1:${mere.portEcoute}';
    for (final (id, nom) in [('USR002', 'Agent Fictif Ancien'), ('USR003', 'Agent Fictif Nouveau')]) {
      await referentiel('utilisateurs', id, {'id': id, 'identifiant': id.toLowerCase(), 'nomComplet': nom, 'role': 'caissier', 'statut': 'actif'});
      await referentiel('identifiants', id, {'atome': atome(id, '2026-11-01T08:00:00.000Z')});
    }
    await referentiel('rbac', 'caissier', {'role': 'caissier'});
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

  test('« Modifier » l’utilisateur d’un poste appairé : code à usage unique rendu une fois, empreinte seule à la mère et au poste, ancien compte retiré, première connexion', () async {
    final c = await chez('POST', '/admin/code', {'etiquette': 'Poste caisse', 'role': 'fileul', 'profil': 'caissier', 'utilisateur': 'USR002', 'utilisateur_libelle': 'Agent Fictif Ancien'});
    final f = Fileul(ConfigFileul(port: 0, mere: base, dbChemin: ':memory:', nom: 'F1'));
    final (st, rep) = await f.commande('POST /appairer', {'code': c['code']}, const {});
    expect(st, 200, reason: '$rep');
    await f.echangerMaintenant(tirerAussi: true);
    expect(f.utilisateurPoste, 'USR002');
    expect(ids(f, 'utilisateurs'), {'USR002'});
    final uuid = '${(await chez('GET', '/admin/etat'))['appareils'] is List ? ((await chez('GET', '/admin/etat'))['appareils'] as List).cast<Map>().firstWhere((a) => a['role'] == 'fileul')['uuid'] : ''}';

    // La réattribution : un code à usage unique, rendu UNE fois.
    final m = await chez('POST', '/admin/appareil/modifier', {'uuid': uuid, 'utilisateur': 'USR003', 'utilisateur_libelle': 'Agent Fictif Nouveau', 'par': 'Administrateur'});
    expect(m['statut'], 200, reason: '$m');
    final code = '${m['code']}';
    expect(code, matches(RegExp(r'^[A-Z0-9]{8}$')));
    // La mère ne garde que l'empreinte : le code n'est nulle part dans sa base.
    final dump = jsonEncode([
      for (final t in ['appareils', 'appairage_journal', 'evenements', 'codes']) await mere.base.select('SELECT * FROM $t')
    ]);
    expect(dump, isNot(contains(code)), reason: 'jamais le code en clair à la mère');
    final journal = ((await chez('GET', '/admin/appairage/journal'))['evenements'] as List).cast<Map>();
    expect(journal.any((e) => e['type'] == appEvtCodeEmis && '${e['motif']}'.contains('réattribution') && e['utilisateur'] == 'USR003'), isTrue, reason: 'journal et cloche');
    final etat = ((await chez('GET', '/admin/etat'))['appareils'] as List).cast<Map>().firstWhere((a) => a['uuid'] == uuid);
    expect(etat['premiere_connexion'], isNull);
    expect(etat['mdp_defini'], 0);

    // Prochain échange du poste : il ne reconnaît plus l'ancien utilisateur, il reçoit l'empreinte du code du nouveau.
    await f.echangerMaintenant(tirerAussi: true);
    expect(f.utilisateurPoste, 'USR003');
    expect(ids(f, 'utilisateurs'), {'USR003'}, reason: 'le compte de l’ancien utilisateur a quitté le poste');
    expect(ids(f, 'identifiants'), {'USR003'});
    final e = f.codePremiereConnexion!;
    expect(e['utilisateurId'], 'USR003');
    expect(jsonEncode(e), isNot(contains(code)));
    // L'empreinte est bien celle du code (le poste la vérifie à la première connexion avec les paramètres qu'elle porte).
    final p = AccParametresHachage.depuisFiche(e);
    final cle = await Argon2id(parallelism: p.parallelisme, memory: p.memoireKio, iterations: p.iterations, hashLength: p.longueur)
        .deriveKeyFromPassword(password: code, nonce: base64.decode('${e['sel']}'));
    expect(base64.encode(await cle.extractBytes()), e['hash']);

    // La première connexion du nouvel utilisateur : son empreinte de mot de passe part à la mère, qui date la connexion et efface l'empreinte du code.
    f.ecrire({'collection': 'identifiants', 'fiche': 'USR003', 'type': 'modifier', 'champs': {'atome': atome('USR003', '2026-11-24T10:00:00.000Z')}});
    await f.echangerMaintenant(pousser: true);
    await f.echangerMaintenant(tirerAussi: true);
    final apres = ((await chez('GET', '/admin/etat'))['appareils'] as List).cast<Map>().firstWhere((a) => a['uuid'] == uuid);
    expect(apres['premiere_connexion'], isNotNull);
    expect(apres['mdp_defini'], 1);
    expect(f.codePremiereConnexion, isNull, reason: 'usage unique : l’empreinte n’est plus diffusée');
  });

  test('un téléphone appairé AVANT son utilisateur attribué est dit « à réappairer » (il garde le code PIN)', () async {
    final c = await chez('POST', '/admin/code', {'etiquette': 'Téléphone', 'role': 'mobile', 'profil': 'soignant', 'fonction': 'infirmier', 'service': 'Aile A — Médecine'});
    final ref = (await mere.base.select('SELECT ref FROM codes WHERE code=?', ['${c['code']}'])).first['ref'];
    await mere.base.exec("INSERT INTO appareils(uuid,etiquette,role,etat,code_ref,utilisateur,utilisateur_libelle) VALUES('T1','Téléphone','mobile','actif',?,'USR002','Agent Fictif Ancien')", [ref]);
    final etat = await chez('GET', '/admin/etat');
    expect((etat['a_reappairer_pin'] as List), contains('T1'));
    expect(appLibelleEtat(appEtatAReappairerPin), contains('réappairer'));
  });
}
