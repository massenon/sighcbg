// LOT F (ADR-0010) : APPAIRAGE D'UN POSTE PAR LE RELAIS SEUL. Un poste hors du bâtiment ne joint JAMAIS la mère en réseau local : il reçoit de la console le code, la clé
// d'appairage et l'adresse du relais ; il s'appaire au relais, dépose un `hello` chiffré, et la mère VALIDE l'appairage en relevant le relais. Chaîne réelle : vraie mère, vrai relais
// Laravel (`php -S`), vrai fileul. Ignoré, avec sa raison, quand PHP ou `apps/web/vendor` manquent.
@Timeout(Duration(minutes: 6))
library;

import 'dart:convert';
import 'dart:io';

import 'package:sigh_sync/src/canal_local.dart' show appelCanalLocal;
import 'package:sigh_sync/src/fileul.dart';
import 'package:sigh_sync/src/mere.dart';
import 'package:test/test.dart';

import 'appairage_e2e_relais_test.dart' show RelaisPhp, appeler, secretMere;
import 'fileul_relais_e2e_test.dart' show Mandataire;

void main() {
  final raison = RelaisPhp.indisponible();
  RelaisPhp? relais;
  late Mandataire versRelais;
  late Mere mere;
  late Directory dossier;
  late String dbMere;
  final cle = base64.encode(List.filled(32, 9));
  // Le poste ne connaît la mère qu'à une adresse où personne n'écoute : jamais de réseau local.
  const mereInjoignable = 'http://127.0.0.1:9';

  Future<Mere> lancerMere() async {
    final m = await Mere.creer(ConfigMere(port: 0, dbChemin: dbMere, admin: 'adm-essai', relais: versRelais.url, secretRelais: secretMere, cleBase64: cle));
    await m.demarrer();
    return m;
  }

  Future<Map<String, Object?>> chez(String methode, String chemin, [Object? corps]) =>
      appeler(methode, 'http://127.0.0.1:${mere.portEcoute}$chemin', entetes: {'x-admin': 'adm-essai'}, corps: corps);

  Future<void> attendre(bool Function() ok, List<Fileul> postes, String pourquoi, {int secondes = 90}) async {
    final fin = DateTime.now().add(Duration(seconds: secondes));
    while (!ok()) {
      if (DateTime.now().isAfter(fin)) fail('délai dépassé : $pourquoi');
      for (final f in postes) {
        await f.cycle();
      }
      await Future<void>.delayed(const Duration(milliseconds: 120));
    }
  }

  /// Un code de poste ET sa clé d'appairage, comme la console les montre.
  Future<Map<String, Object?>> codeEtCle(String etiquette) async {
    final code = await chez('POST', '/admin/code', {'etiquette': etiquette, 'role': 'fileul', 'profil': 'caissier'});
    expect(code['statut'], 200, reason: '$code');
    final cr = await chez('POST', '/admin/code-relais', {'ref': code['ref']});
    expect(cr['statut'], 200, reason: '$cr');
    expect(cr['adresse'], versRelais.url);
    return {'code': code['code'], 'ref': code['ref'], 'cle': cr['cle'], 'adresse': cr['adresse']};
  }

  Fileul posteHorsBatiment(String nom) => Fileul(ConfigFileul(port: 0, mere: mereInjoignable, dbChemin: ':memory:', nom: nom, intervalleMs: 150));

  setUpAll(() async {
    if (raison != null) return;
    relais = await RelaisPhp.lancer();
  });
  tearDownAll(() async => relais?.arreter());

  setUp(() async {
    if (raison != null) return;
    dossier = Directory.systemTemp.createTempSync('appairage-relais-seul-');
    dbMere = '${dossier.path}${Platform.pathSeparator}mere.db';
    versRelais = await Mandataire.lancer(relais!.url);
    mere = await lancerMere();
  });
  tearDown(() async {
    if (raison != null) return;
    await mere.arreter();
    await versRelais.arreter();
    try {
      dossier.deleteSync(recursive: true);
    } catch (_) {/* fichier tenu par Windows */}
  });

  group('relais réel', skip: raison, () {
    test('APPAIRAGE PAR LE RELAIS SEUL : code + clé d’appairage, la mère valide à sa relève, le poste synchronise et sa saisie est acceptée, sans jamais joindre la mère', () async {
      await mere.journaliser({'id': 'cfg-1', 'collection': 'specialites', 'fiche': 'S1', 'type': 'creer', 'hlc': 1}, {'nom': 'Cardiologie'}, 'mere');
      final c = await codeEtCle('Poste à domicile');
      final f = posteHorsBatiment('Poste à domicile');
      final (st, j) = await f.commande('POST /appairer-relais', {'adresse': c['adresse'], 'code': c['code'], 'cle': c['cle']}, const {});
      expect(st, 200, reason: '$j (alertes=${mere.pont.alertes})');
      expect((j as Map)['par'], 'relais');
      expect(j['profil'], 'caissier', reason: 'le profil fixé par le code arrive avec la bienvenue');
      expect(f.base.meta('jeton'), isNotEmpty, reason: 'les jetons de la mère arrivent aussi : le réseau local servira s’il devient joignable');
      expect(f.base.meta('relais_cle'), isNot(c['cle']), reason: 'une clé d’appareil NEUVE remplace la clé d’appairage');
      final app = await mere.base.select('SELECT role, etat, code_ref FROM appareils WHERE uuid=?', [f.uuid]);
      expect(app.single['role'], 'fileul');
      expect(app.single['code_ref'], c['ref']);
      expect(await mere.base.meta('cle_code:${c['ref']}'), isNull, reason: 'la clé d’appairage est oubliée par la mère');
      // Le poste synchronise par le relais seul.
      await attendre(() => f.base.select("SELECT 1 FROM confirme WHERE collection='specialites'").isNotEmpty, [f], 'la configuration descend (erreur=${f.etat.derniereErreur})');
      final w = f.ecrire({'type': 'creer', 'collection': 'patients', 'fiche': 'p-domicile', 'champs': {'nom': 'DOMICILE', 'dateCreation': '2026-11-24'}});
      await attendre(() => '${f.base.select('SELECT etat FROM file WHERE id=?', [w['id']]).first['etat']}' == 'acceptee', [f], 'saisie acceptée par le relais');
      expect(await mere.lire('patients', 'p-domicile'), isNotNull);
      // Le code a servi : ni une nouvelle clé, ni un appairage local.
      final encore = await chez('POST', '/admin/code-relais', {'ref': c['ref']});
      expect(encore['code'], 'code_utilise');
      // Un appairage local EN CLAIR est refusé (canal local chiffré, 10/12/2026) ; dans le canal, le code consommé est nommé.
      final clair = await chez('POST', '/appairage', {'code': c['code'], 'uuid': 'autre-poste'});
      expect(clair['code'], 'enveloppe_requise');
      final (_, local) = await appelCanalLocal('http://127.0.0.1:${mere.portEcoute}', 'autre-poste', 'POST', '/appairage', corps: {'code': c['code'], 'uuid': 'autre-poste'}, code: '${c['code']}');
      expect(local['code'], 'code_utilise');
    });

    test('MÈRE ÉTEINTE à l’appairage : 202 nommé, le poste attend ; la mère revient et l’appairage se termine seul', () async {
      final c = await codeEtCle('Poste du soir');
      await mere.arreter();
      final f = posteHorsBatiment('Poste du soir');
      final (st, j) = await f.commande('POST /appairer-relais', {'adresse': c['adresse'], 'code': c['code'], 'cle': c['cle'], 'tours': 3}, const {});
      expect(st, 202, reason: '$j');
      expect((j as Map)['code'], 'appairage_en_attente');
      expect(f.attenteBienvenue, isTrue);
      mere = await lancerMere();
      // L'écran « Rejoindre » redemande : le code n'est pas représenté au relais (il est consommé), le poste attend de nouveau la bienvenue.
      final (st3, j3) = await f.commande('POST /appairer-relais', {'adresse': c['adresse'], 'code': c['code'], 'cle': c['cle'], 'tours': 400}, const {});
      expect(st3, 200, reason: '$j3 (alertes=${mere.pont.alertes})');
      expect(f.attenteBienvenue, isFalse);
      expect(f.base.meta('jeton'), isNotEmpty);
      expect((await mere.base.select('SELECT 1 FROM appareils WHERE uuid=?', [f.uuid])), isNotEmpty);
    });

    test('REFUS NOMMÉS : relais_non_configure absent ici ; mauvaise adresse, clé incomplète, code inconnu du relais, code annulé à la mère après l’émission de la clé', () async {
      final f = posteHorsBatiment('Poste refus');
      var (st, j) = await f.commande('POST /appairer-relais', {'adresse': 'pas une adresse', 'code': 'X', 'cle': cle}, const {});
      expect((st, (j as Map)['code']), (422, 'adresse_relais_invalide'));
      (st, j) = await f.commande('POST /appairer-relais', {'adresse': versRelais.url, 'code': 'X', 'cle': 'AAAA'}, const {});
      expect((st, (j as Map)['code']), (422, 'cle_appairage_invalide'));
      (st, j) = await f.commande('POST /appairer-relais', {'adresse': versRelais.url, 'code': 'INCONNU', 'cle': cle}, const {});
      expect((st, (j as Map)['code']), (403, 'code_invalide'));
      expect((j)['geste'], isNotEmpty);
      // Code annulé à la mère après l'émission de la clé : le relais accepte encore le code, la MÈRE refuse à sa relève, nommément.
      final c = await codeEtCle('Poste annulé');
      final an = await chez('POST', '/admin/code/annuler', {'ref': c['ref'], 'motif': 'poste remis à plus tard', 'par': 'admin'});
      expect(an['statut'], 200, reason: '$an');
      final g = posteHorsBatiment('Poste annulé');
      final (st2, j2) = await g.commande('POST /appairer-relais', {'adresse': c['adresse'], 'code': c['code'], 'cle': c['cle']}, const {});
      expect(st2, 403, reason: '$j2');
      expect((j2 as Map)['code'], 'code_annule');
      expect(g.base.meta('jeton') ?? '', isEmpty);
      expect((await mere.base.select('SELECT 1 FROM appareils WHERE uuid=?', [g.uuid])), isEmpty);
      // Une clé d'appairage ne s'émet pas pour un code de téléphone.
      final tel = await chez('POST', '/admin/code', {'etiquette': 'Tél', 'role': 'mobile', 'profil': 'reception'});
      final crTel = await chez('POST', '/admin/code-relais', {'ref': tel['ref']});
      expect(crTel['code'], 'code_pas_poste');
    });
  });
}
