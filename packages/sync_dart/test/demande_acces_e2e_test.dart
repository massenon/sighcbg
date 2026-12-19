// LA DEMANDE D'ACCÈS D'UN POSTE FILEUL (décision de la Direction du 24/11/2026), de bout en bout : une VRAIE mère (serveur HTTP réel) et un VRAI fileul (moteur de synchronisation).
// La demande part AVANT que la mère existe (refus nommé, la demande reste sur le poste), puis la mère démarre et l'approuve ; le poste s'appaire sans saisie de code et reçoit son
// compte avec l'empreinte choisie. Refus avec motif, rôle modifié, rejeu, une seule demande en attente par poste, identifiant pris, rôle élevé, blocage, expiration.
import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_sync/src/commun.dart' show uuid7;
import 'package:sigh_sync/src/demande_acces.dart';
import 'package:sigh_sync/src/fileul.dart';
import 'package:sigh_sync/src/mere.dart';
import 'package:test/test.dart';

const _mdp = 'Clinique#2026!';
const _p = AccParametresHachage.tests;

Future<Map<String, Object?>> _empreinte(String mdp) async {
  final sel = List<int>.generate(accLongueurSel, (i) => (i * 37 + 11) % 256);
  final k = await Argon2id(parallelism: _p.parallelisme, memory: _p.memoireKio, iterations: _p.iterations, hashLength: _p.longueur).deriveKeyFromPassword(password: mdp, nonce: sel);
  return {..._p.toJson(), 'hash': base64.encode(await k.extractBytes()), 'sel': base64.encode(sel)};
}

Future<bool> _verifie(Map<String, Object?> fiche, String mdp) async {
  final p = AccParametresHachage.depuisFiche(fiche);
  final k = await Argon2id(parallelism: p.parallelisme, memory: p.memoireKio, iterations: p.iterations, hashLength: p.longueur)
      .deriveKeyFromPassword(password: mdp, nonce: base64.decode('${fiche['sel']}'));
  return base64.encode(await k.extractBytes()) == fiche['hash'];
}

void main() {
  late Directory tmp;
  late HttpServer relais;
  Mere? mere;
  late String base;
  late int port;
  final client = ClientDemandeAcces(delai: const Duration(seconds: 3));
  final roles = daRolesProposes([
    for (final r in ((jsonDecode(File('../rbac/data/rbac.json').readAsStringSync()) as Map)['roles'] as List)) (r as Map).cast<String, Object?>()
  ]);
  final eleve = roles.firstWhere((r) => daRoleEleve(r.id, gestesOrigine())).id;
  final ordinaires = roles.where((r) => !daRoleEleve(r.id, gestesOrigine())).map((r) => r.id).toList();

  Future<Map<String, Object?>> admin(String m, String chemin, [Object? corps]) async {
    final c = HttpClient();
    try {
      final r = await c.openUrl(m, Uri.parse('$base$chemin'));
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

  Future<void> demarrerMere() async {
    mere = await Mere.creer(ConfigMere(port: port, dbChemin: ':memory:', admin: 'adm', dossierSauvegardes: '${tmp.path}/s', relais: 'http://127.0.0.1:${relais.port}'));
    await mere!.demarrer();
    base = 'http://127.0.0.1:${mere!.portEcoute}';
    // Le premier administrateur existe à la mère (créé à son installation) : il n'est jamais créé par ce canal.
    final r = await admin('POST', '/admin/referentiel',
        {'collection': 'utilisateurs', 'fiche': 'USR001', 'champs': {'id': 'USR001', 'identifiant': 'admin.local', 'nomComplet': 'Admin Local', 'role': eleve, 'statut': 'actif'}});
    expect(r['statut'], 'acceptee', reason: '$r');
  }

  Future<DemandeAccesLocale> nouvelle(String poste, {String identifiant = 'awa.caisse', String? role, String nom = 'ESSAI Caisse'}) async => DemandeAccesLocale(
      id: uuid7(),
      poste: poste,
      adresse: 'http://127.0.0.1:$port',
      nom: nom,
      identifiant: identifiant,
      role: role ?? ordinaires.first,
      paire: await PaireAcces.nouvelle(),
      creeLe: DateTime.now().millisecondsSinceEpoch,
      empreinte: await _empreinte(_mdp),
      posteNom: 'Caisse 2');

  Future<List<Map<String, Object?>>> journal() async => [for (final e in ((await admin('GET', '/admin/appairage/journal'))['evenements'] as List)) (e as Map).cast<String, Object?>()];

  setUp(() async {
    tmp = Directory.systemTemp.createTempSync('sigh-demande-acces-');
    relais = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    relais.listen((req) async {
      // Un relais muet d'essai : la mère peut y être encore en train d'écrire quand l'essai se termine (connexion coupée, sans effet).
      try {
        await utf8.decoder.bind(req).join();
        req.response.headers.contentType = ContentType.json;
        req.response.write(req.uri.path == '/mere/appareils' ? '{"appareils":[]}' : '{}');
        await req.response.close();
      } catch (_) {}
    });
    final libre = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    port = libre.port;
    await libre.close();
  });

  tearDown(() async {
    await mere?.arreter();
    mere = null;
    await relais.close(force: true);
    try {
      tmp.deleteSync(recursive: true);
    } catch (_) {}
  });

  test('DEMANDE AVANT LA MÈRE : CLINIQUE_INJOIGNABLE, puis la mère démarre, reçoit, notifie, APPROUVE avec un rôle MODIFIÉ ; le poste s’appaire sans code et reçoit SON compte', () async {
    final f = Fileul(ConfigFileul(port: 0, mere: 'http://127.0.0.1:$port', dbChemin: ':memory:', nom: 'Caisse 2'));
    final d = await nouvelle(f.uuid);
    await expectLater(client.operer(d, 'deposer'), throwsA(isA<RefusDemandeAcces>().having((e) => e.refus.code, 'code', daCliniqueInjoignable)));
    expect(d.etat, daEtatNonEnvoyee, reason: 'la demande reste sur le poste');
    expect(d.empreinte, isNotNull);

    await demarrerMere();
    await client.operer(d, 'deposer');
    expect(d.etat, daEtatEnAttente);
    expect(d.empreinte, isNull, reason: 'arrivée à la clinique, l’empreinte quitte le poste');
    expect(accesEmpreinteLisible(d.kid!), matches(RegExp(r'^[0-9A-F]{4}(-[0-9A-F]{4}){3}$')));

    // Notification (journal d'appairage) : le demandeur et le rôle, jamais l'empreinte.
    final recue = (await journal()).where((e) => e['type'] == daEvtRecue).toList();
    expect(recue, hasLength(1));
    expect(recue.first['utilisateur_libelle'], 'ESSAI Caisse');
    expect(jsonEncode(await journal()), isNot(contains((await _empreinte(_mdp))['hash'] as String)));

    final liste = await admin('GET', '/admin/acces/demandes');
    final ligne = (liste['demandes'] as List).cast<Map>().single;
    expect(ligne['etat'], daEtatEnAttente);
    expect(ligne.containsKey('empreinte'), isFalse, reason: 'la console ne lit jamais l’empreinte');
    expect(liste['empreinte'], accesEmpreinteLisible(d.kid!), reason: 'l’empreinte publique de la clinique, à comparer sur le poste');

    // Le code ne s'obtient qu'APRÈS l'approbation, et seulement par le poste qui a déposé.
    await client.operer(d, 'etat');
    expect(d.code, isNull);
    final change = ordinaires[1];
    final ap = await admin('POST', '/admin/acces/approuver', {'id': d.id, 'role': change, 'par': 'Admin Local', 'motif': 'Poste de caisse', 'agent': 'PER007'});
    expect(ap['statut'], 200, reason: '$ap');
    expect(ap['role_modifie'], isTrue);
    await client.operer(d, 'etat');
    expect(d.etat, daEtatApprouvee);
    expect(d.roleAccorde, change);
    expect(d.code, isNotNull);

    // Un AUTRE poste qui volerait le code ne s'appaire pas : le code est lié au poste demandeur.
    final intrus = Fileul(ConfigFileul(port: 0, mere: base, dbChemin: ':memory:', nom: 'Intrus'));
    final (si, ri) = await intrus.commande('POST /appairer', {'code': d.code}, const {});
    expect(si, 403, reason: '$ri');

    final (st, rep) = await f.commande('POST /appairer', {'code': d.code}, const {});
    expect(st, 200, reason: '$rep');
    expect(f.utilisateurPoste, d.utilisateur);
    expect(f.profilPoste, change);
    await f.echangerMaintenant(tirerAussi: true);
    final comptes = {for (final r in f.base.select("SELECT id,data FROM confirme WHERE collection='utilisateurs'")) '${r['id']}': jsonDecode(r['data'] as String) as Map};
    expect(comptes.keys, {d.utilisateur}, reason: 'le poste attribué ne reçoit que SON compte');
    expect(comptes[d.utilisateur]!['identifiant'], 'awa.caisse');
    expect(comptes[d.utilisateur]!['role'], change);
    expect(comptes[d.utilisateur]!['employeId'], 'PER007');
    final ident = f.base.select("SELECT data FROM confirme WHERE collection='identifiants'").single;
    final atome = (jsonDecode('${(jsonDecode(ident['data'] as String) as Map)['atome']}') as Map).cast<String, Object?>();
    expect(await _verifie(atome, _mdp), isTrue, reason: 'le mot de passe choisi au poste reste valable');
    expect(await _verifie(atome, 'Autre#2026!'), isFalse);
    expect(jsonEncode(f.base.select('SELECT data FROM confirme')), isNot(contains(_mdp)), reason: 'jamais de mot de passe en clair');
    final types = [for (final e in await journal()) e['type']];
    expect(types, containsAll([daEvtRecue, daEvtApprouvee, appEvtAppareilAppaire]));
  });

  test('REFUS avec motif obligatoire, REJEU sans effet, UNE seule demande en attente par poste, IDENTIFIANT_DEJA_PRIS, enveloppe altérée ou usurpée refusée', () async {
    await demarrerMere();
    final d = await nouvelle('poste-a-0001');
    await client.operer(d, 'deposer');
    // Rejeu : le même dépôt renvoyé ne crée rien.
    final empreinteSauvee = await _empreinte(_mdp);
    d.empreinte = empreinteSauvee;
    await client.operer(d, 'deposer');
    expect(((await admin('GET', '/admin/acces/demandes'))['demandes'] as List), hasLength(1));
    // Une seconde demande du même poste pendant que la première attend.
    final d2 = await nouvelle('poste-a-0001', identifiant: 'awa.bis');
    await expectLater(client.operer(d2, 'deposer'), throwsA(isA<RefusDemandeAcces>().having((e) => e.refus.code, 'code', daDemandeDejaEnAttente)));
    // Le même identifiant depuis un autre poste.
    final d3 = await nouvelle('poste-b-0002');
    await expectLater(client.operer(d3, 'deposer'), throwsA(isA<RefusDemandeAcces>().having((e) => e.refus.code, 'code', daIdentifiantDejaPris)));
    // Rôle qui n'existe pas.
    final d4 = await nouvelle('poste-c-0003', identifiant: 'paul.x', role: 'role_imaginaire');
    await expectLater(client.operer(d4, 'deposer'), throwsA(isA<RefusDemandeAcces>().having((e) => e.refus.code, 'code', daRoleNonPropose)));

    // Usurpation : un autre poste (autre clé) qui interroge la demande de d ne peut ni la lire ni l'annuler.
    final usurpe = DemandeAccesLocale(
        id: d.id, poste: d.poste, adresse: d.adresse, nom: d.nom, identifiant: d.identifiant, role: d.role, paire: await PaireAcces.nouvelle(), creeLe: d.creeLe, kid: d.kid, cleMere: d.cleMere);
    await expectLater(client.operer(usurpe, 'annuler'), throwsA(isA<RefusDemandeAcces>().having((e) => e.refus.code, 'code', 'enveloppe_invalide')));
    await client.operer(d, 'etat');
    expect(d.etat, daEtatEnAttente, reason: 'la tentative d’usurpation n’a rien changé');

    // Refus : sans motif, refusé ; avec motif, rendu au poste.
    final sans = await admin('POST', '/admin/acces/refuser', {'id': d.id, 'motif': ' ', 'par': 'Admin Local'});
    expect(sans['statut'], 422);
    expect(sans['code'], 'motif_requis');
    expect((await admin('POST', '/admin/acces/refuser', {'id': d.id, 'motif': 'Inconnu du service', 'par': 'Admin Local'}))['statut'], 200);
    await client.operer(d, 'etat');
    expect(d.etat, daEtatRefusee);
    expect(d.motif, 'Inconnu du service');
    expect(daPhraseEtatPoste(d.etat, motif: d.motif), contains('Inconnu du service'));
    // Rejeu du dépôt APRÈS le refus : la demande ne se rouvre pas.
    d.empreinte = empreinteSauvee;
    await client.operer(d, 'deposer');
    expect(d.etat, daEtatRefusee);
    // Une approbation après le refus est refusée en le nommant.
    final tard = await admin('POST', '/admin/acces/approuver', {'id': d.id, 'par': 'Admin Local'});
    expect(tard['code'], daDemandeClose);
    expect((await journal()).where((e) => e['type'] == daEvtRefusee).single['motif'], 'Inconnu du service');
  });

  test('RÔLE ÉLEVÉ : geste réservé et confirmation renforcée ; BLOCAGE de l’expéditeur ; EXPIRATION ; ANNULATION par le poste', () async {
    await demarrerMere();
    // Image 161 : un rôle qui gère le système (appairage, administration) n'est jamais DEMANDABLE ; il reste ACCORDABLE à l'approbation (geste réservé, confirmation renforcée).
    final systeme = await nouvelle('poste-e-0004', identifiant: 'dir.systeme', role: eleve, nom: 'DIR Systeme');
    expect(daRoleReserveSysteme(eleve, gestesOrigine()), isTrue);
    await expectLater(client.operer(systeme, 'deposer'), throwsA(isA<RefusDemandeAcces>().having((e) => e.refus.code, 'code', daRoleNonPropose)));
    final d = await nouvelle('poste-e-0005', identifiant: 'dir.adjoint', nom: 'DIR Adjoint');
    await client.operer(d, 'deposer');
    final ordinaire = ordinaires.first;
    var r = await admin('POST', '/admin/acces/approuver', {'id': d.id, 'role': eleve, 'par': 'Admin Local', 'role_approbateur': ordinaire, 'confirmation': 'dir.adjoint'});
    expect(r['code'], daApprobationEleveeReservee);
    r = await admin('POST', '/admin/acces/approuver', {'id': d.id, 'role': eleve, 'par': 'Admin Local', 'role_approbateur': eleve});
    expect(r['code'], daConfirmationRenforcee);
    r = await admin('POST', '/admin/acces/approuver', {'id': d.id, 'role': eleve, 'par': 'Admin Local', 'role_approbateur': eleve, 'confirmation': 'dir.adjoint'});
    expect(r['statut'], 200, reason: '$r');

    // Blocage : la demande est close et les suivantes de ce poste sont refusées.
    final b = await nouvelle('poste-f-0006', identifiant: 'spam.un');
    await client.operer(b, 'deposer');
    expect((await admin('POST', '/admin/acces/bloquer', {'id': b.id, 'motif': 'Envoi en masse', 'par': 'Admin Local'}))['statut'], 200);
    await client.operer(b, 'etat');
    expect(b.etat, daEtatBloquee);
    final b2 = await nouvelle('poste-f-0006', identifiant: 'spam.deux');
    await expectLater(client.operer(b2, 'deposer'), throwsA(isA<RefusDemandeAcces>().having((e) => e.refus.code, 'code', daExpediteurBloque)));

    // Sans expiration par défaut (Direction, 29/11/2026) : une demande vieillie de dix ans attend toujours la décision.
    final s = await nouvelle('poste-i-0009', identifiant: 'sans.limite');
    await client.operer(s, 'deposer');
    await mere!.base.exec('UPDATE demandes_acces SET cree_le=cree_le-? WHERE id=?', [10 * 365 * 24 * 3600 * 1000, s.id]);
    await client.operer(s, 'etat');
    expect(s.etat, daEtatEnAttente, reason: 'la durée de validité par défaut est 0 : sans expiration');

    // La Direction règle une durée de 72 heures (version datée du réglage, comme la mère la reçoit).
    final def = definitionDeParametre(daCleValiditeHeures)!;
    final reglage = Parametre(cle: daCleValiditeHeures, famille: def.famille, type: def.type, valeur: 72, defaut: def.defaut, dateEffet: '2000-01-01', version: 1, auteur: 'Test', motif: 'essai', creeLe: '2026-11-17T08:00:00.000')
        .toJson();
    await mere!.base.exec('INSERT INTO fiches(collection,id,data,fieldseq,archive) VALUES(?,?,?,?,?)',
        [parCollectionParametres, '$daCleValiditeHeures@2000-01-01@1', jsonEncode({...reglage, 'statut': 'actif'}), '{}', 0]);

    // Expiration (durée réglée) : la demande vieillie est expirée, au poste comme à la console.
    final x = await nouvelle('poste-g-0007', identifiant: 'lent.x');
    await client.operer(x, 'deposer');
    await mere!.base.exec('UPDATE demandes_acces SET cree_le=cree_le-? WHERE id=?', [73 * 3600 * 1000, x.id]);
    await client.operer(x, 'etat');
    expect(x.etat, daEtatExpiree);
    expect((await admin('POST', '/admin/acces/approuver', {'id': x.id, 'par': 'Admin Local'}))['code'], daDemandeExpiree);

    // Annulation par le poste.
    final a = await nouvelle('poste-h-0008', identifiant: 'change.avis');
    await client.operer(a, 'deposer');
    await client.operer(a, 'annuler');
    expect(a.etat, daEtatAnnulee);
    expect([for (final e in await journal()) e['type']], containsAll([daEvtBloquee, daEvtAnnulee, daEvtApprouvee]));
    // Une enveloppe altérée est refusée (403), sans rien écrire.
    final env = await accesChiffrer({'op': 'etat'}, moi: a.paire, autre: base64Url.decode(base64Url.normalize(a.cleMere!)), kid: a.kid!, id: a.id, sens: 'p',
        clePoste: a.paire.publique, cleMere: base64Url.decode(base64Url.normalize(a.cleMere!)));
    final ct = '${env['ct']}';
    env['ct'] = '${ct.substring(0, 10)}${ct[10] == 'A' ? 'B' : 'A'}${ct.substring(11)}';
    final c = HttpClient();
    final rq = await c.postUrl(Uri.parse('$base/acces'));
    rq.headers.contentType = ContentType.json;
    rq.write(jsonEncode({...env, 'poste': a.poste, 'cle_poste': a.paire.publiqueB64}));
    final rep = await rq.close();
    expect(rep.statusCode, 403);
    c.close(force: true);
  });

  test('RELANCE : le poste relance l’administrateur au plus une fois par délai réglé (RELANCE_TROP_RAPPROCHEE) ; la relance est notifiée ; la mère publie son empreinte et son relais', () async {
    await demarrerMere();
    // La mère publie son empreinte et l'adresse de son relais : le poste appairé les range dans sa configuration de clinique.
    final k = await client.cle(base);
    expect(k.relais, 'http://127.0.0.1:${relais.port}');
    await expectLater(client.cle(base, empreinteAttendue: '0000-0000-0000-0000'), throwsA(isA<RefusDemandeAcces>().having((e) => e.refus.code, 'code', daCliniqueNonReconnue)));
    final d = await nouvelle('poste-r-0009', identifiant: 'relance.un');
    d.empreinte = await _empreinte(_mdp);
    await client.operer(d, 'deposer');
    expect(d.relanceDelaiS, 30 * 60, reason: 'le délai réglé (défaut proposé) est rendu au poste');
    // Trop tôt après le dépôt : refus nommé, rien n'est notifié.
    await expectLater(client.operer(d, 'relancer'), throwsA(isA<RefusDemandeAcces>().having((e) => e.refus.code, 'code', daRelanceTropRapprochee)));
    expect((await journal()).where((e) => e['type'] == daEvtRelancee), isEmpty);
    // Le délai passé : la relance part et devient une notification (demandeur, rôle) ; une seconde relance immédiate est refusée.
    await mere!.base.exec('UPDATE demandes_acces SET cree_le=cree_le-? WHERE id=?', [31 * 60000, d.id]);
    await client.operer(d, 'relancer');
    expect(d.etat, daEtatEnAttente);
    expect(d.relanceLe, isNotNull);
    final rel = (await journal()).where((e) => e['type'] == daEvtRelancee).toList();
    expect(rel, hasLength(1));
    expect(rel.single['utilisateur_libelle'], 'ESSAI Caisse');
    expect(appNotification(rel.single).titre, contains('relancée'));
    await expectLater(client.operer(d, 'relancer'), throwsA(isA<RefusDemandeAcces>().having((e) => e.refus.code, 'code', daRelanceTropRapprochee)));
    // Une demande tranchée ne se relance plus.
    expect((await admin('POST', '/admin/acces/refuser', {'id': d.id, 'motif': 'Doublon', 'par': 'Admin Local'}))['statut'], 200);
    await mere!.base.exec('UPDATE demandes_acces SET relance_le=relance_le-? WHERE id=?', [31 * 60000, d.id]);
    await expectLater(client.operer(d, 'relancer'), throwsA(isA<RefusDemandeAcces>().having((e) => e.refus.code, 'code', daDemandeClose)));
    expect(d.etat, daEtatRefusee, reason: 'le poste lit l’état et le motif, même quand la relance est refusée');
    expect(d.motif, 'Doublon');
  });
}
