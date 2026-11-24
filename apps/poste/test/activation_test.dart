import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sigh_poste/core/config_poste.dart';
import 'package:sigh_poste/core/parametres_poste.dart';
import 'package:sigh_poste/mere/activation.dart';

class FauxRelais implements RelaisMere {
  final List<String> appels = [];
  ActivationRefusee? refus;
  ActivationRefusee? refusDesactivation;
  @override
  Future<void> activer(
      {required String uuid,
      required String etiquette,
      required bool remplacer,
      String? confirmation}) async {
    appels.add('activer $uuid $etiquette remplacer=$remplacer${confirmation == null ? '' : ' confirmation=$confirmation'}');
    if (refus != null) throw refus!;
  }

  @override
  Future<void> desactiver(String uuid) async {
    appels.add('desactiver $uuid');
    if (refusDesactivation != null) throw refusDesactivation!;
  }
}

class FauxService implements ServiceMere {
  bool marche = false;
  Object? echec;
  @override
  bool get enMarche => marche;
  String? relaisRecu;
  String? secretRecu;
  @override
  Future<void> demarrer({String? relais, String? secretRelais}) async {
    if (echec != null) throw echec!;
    relaisRecu = relais;
    secretRecu = secretRelais;
    marche = true;
  }

  @override
  Future<void> arreter() async => marche = false;
}

void main() {
  late FauxRelais relais;
  late FauxService service;
  late StockageMemoire stockage;
  late ActivationMere activation;
  const cle = 'CLE-DE-CLINIQUE-0123456789';

  setUp(() {
    relais = FauxRelais();
    service = FauxService();
    stockage = StockageMemoire();
    activation = ActivationMere(
        stockage: stockage,
        service: service,
        relaisPour: (_, __) => relais,
        adressesLocales: () async => ['192.168.8.101']);
  });

  // Écart voulu du 23/11/2026 : l'adresse de LA MÈRE saisie comme adresse du relais est refusée AVANT toute requête, par un refus nommé.
  for (final a in ['http://192.168.8.101:9000', 'http://127.0.0.1:9000', 'http://localhost:9000', 'localhost:9000']) {
    test('adresse de la mère saisie comme relais ($a) : refus nommé relais_adresse_de_la_mere, aucune requête', () async {
      await expectLater(
          activation.activer(relais: a, secretMere: 's', cleClinique: cle),
          throwsA(isA<ActivationRefusee>()
              .having((e) => e.code, 'code', 'relais_adresse_de_la_mere')
              .having((e) => e.motif, 'motif', allOf(contains('adresse du site du relais web'), isNot(contains('Exception'))))));
      expect(relais.appels, isEmpty, reason: 'rien n’est envoyé au relais');
      expect((await activation.parametres()).mode, ModePoste.fileul);
    });
  }

  test('un relais local d’essai (autre port) ou une autre machine ne sont pas pris pour la mère', () async {
    await activation.activer(relais: 'http://127.0.0.1:8000', secretMere: 's', cleClinique: cle);
    expect(relais.appels, isNotEmpty);
    expect(refusAdresseDeLaMere(Uri.parse('http://192.168.8.77:9000'), const ['192.168.8.101']), isNull);
    expect(refusAdresseDeLaMere(Uri.parse('https://relais.exemple.bj'), const ['192.168.8.101']), isNull);
  });

  group('messages du relais : français courant, jamais de texte d’exception', () {
    Future<ActivationRefusee> refus(http.Response Function() reponse) async {
      final r = RelaisMereHttp(base: Uri.parse('https://r.bj'), secretMere: 's', client: MockClient((_) async => reponse()));
      try {
        await r.activer(uuid: 'u', etiquette: 'e', remplacer: false);
      } on ActivationRefusee catch (e) {
        return e;
      }
      throw StateError('aucun refus');
    }

    test('réponse HTML (autre service) : relais_refuse', () async {
      final e = await refus(() => http.Response('<html>Not Found</html>', 404));
      expect(e.code, 'relais_refuse');
      expect(e.motif, allOf(contains('relais web'), isNot(contains('FormatException')), isNot(contains('type '))));
    });

    test('corps JSON non objet : relais_refuse', () async {
      final e = await refus(() => http.Response('[1,2]', 500));
      expect(e.code, 'relais_refuse');
    });

    test('refus nommé du relais : code et motif repris', () async {
      final e = await refus(() => http.Response('{"code":"mere_deja_active","motif":"Une mère est déjà active."}', 409));
      expect([e.code, e.motif], ['mere_deja_active', 'Une mère est déjà active.']);
    });

    test('injoignable : relais_injoignable, sans exception technique', () async {
      final r = RelaisMereHttp(base: Uri.parse('https://r.bj'), secretMere: 's', client: MockClient((_) async => throw const SocketException('Connection refused, errno = 111')));
      await expectLater(r.activer(uuid: 'u', etiquette: 'e', remplacer: false),
          throwsA(isA<ActivationRefusee>().having((e) => e.code, 'code', 'relais_injoignable').having((e) => e.motif, 'motif', allOf(isNot(contains('errno')), isNot(contains('Socket'))))));
    });
  });

  test('premier démarrage : poste fileul, identifiant créé et conservé',
      () async {
    final p = await activation.parametres();
    expect(p.mode, ModePoste.fileul);
    expect(p.uuidPoste, isNotEmpty);
    expect((await activation.parametres()).uuidPoste, p.uuidPoste);
  });

  test(
      'activation réussie : relais déclaré, service démarré, mode mère PERSISTÉ',
      () async {
    final p = await activation.activer(
        relais: 'https://relais.exemple.bj',
        secretMere: 's3cret',
        cleClinique: cle,
        nomPoste: 'Serveur DAF');
    expect(p.mode, ModePoste.mere);
    expect(service.enMarche, isTrue);
    expect((await stockage.lire())!.mode, ModePoste.mere);
    expect(relais.appels.single,
        contains('activer ${p.uuidPoste} Serveur DAF remplacer=false'));
    expect(p.activeDepuis, isNotNull);
  });

  test(
      'UNE SEULE MÈRE : le refus du relais est relayé tel quel et rien ne démarre ni ne s\'écrit',
      () async {
    relais.refus = ActivationRefusee(
        'mere_deja_active', 'Une mère est déjà active : « Serveur DAF ».');
    await expectLater(
        activation.activer(
            relais: 'https://r.bj', secretMere: 's', cleClinique: cle),
        throwsA(isA<ActivationRefusee>()
            .having((e) => e.code, 'code', 'mere_deja_active')
            .having((e) => e.motif, 'motif', contains('Serveur DAF'))));
    expect(service.enMarche, isFalse);
    expect((await activation.parametres()).mode, ModePoste.fileul);
  });

  test('reprise explicite : « remplacer » est transmis avec le nom de l’ancienne mère ; sans ce nom, refus nommé et aucun appel au relais', () async {
    await expectLater(
        activation.activer(relais: 'https://r.bj', secretMere: 's', cleClinique: cle, remplacer: true),
        throwsA(isA<ActivationRefusee>().having((e) => e.code, 'code', 'confirmation_remplacement_requise').having((e) => e.geste, 'geste', isNotEmpty)));
    expect(relais.appels, isEmpty);
    await activation.activer(
        relais: 'https://r.bj',
        secretMere: 's',
        cleClinique: cle,
        remplacer: true,
        confirmation: ' Serveur DAF ');
    expect(relais.appels.single, contains('remplacer=true confirmation=Serveur DAF'));
  });

  test('l’adresse et le secret ACCEPTÉS par le relais partent au service de la mère (sans eux, son pont restait inactif : essai piloté du 24/11/2026)', () async {
    await activation.activer(relais: 'relais.exemple.bj', secretMere: ' secret-m ', cleClinique: cle);
    expect(service.relaisRecu, 'https://relais.exemple.bj');
    expect(service.secretRecu, 'secret-m');
  });

  test('le refus mere_deja_active du relais réel porte le nom de l’ancienne mère et son silence : le remplacement n’est proposé que si elle ne bat plus', () async {
    final client = MockClient((req) async => http.Response(
        '{"code":"mere_deja_active","motif":"Une mère est déjà active : « Serveur DAF ».","etiquette_actuelle":"Serveur DAF","silencieuse":true,"geste":"La remplacer"}', 409,
        headers: {'content-type': 'application/json; charset=utf-8'}));
    final r = RelaisMereHttp(base: Uri.parse('https://r.bj'), secretMere: 's', client: client);
    await expectLater(
        r.activer(uuid: 'u', etiquette: 'e', remplacer: false),
        throwsA(isA<ActivationRefusee>()
            .having((e) => e.etiquetteActuelle, 'ancienne', 'Serveur DAF')
            .having((e) => e.remplacementPossible, 'remplaçable', isTrue)
            .having((e) => e.geste, 'geste', 'La remplacer')));
    expect(ActivationRefusee('mere_deja_active', 'x', etiquetteActuelle: 'Serveur DAF', silencieuse: false).remplacementPossible, isFalse,
        reason: 'une mère vivante ne se remplace pas : le bouton n’est pas offert');
  });

  test('l’adresse du relais se tape sans https:// : le poste l’ajoute ; une adresse complète est gardée telle quelle', () {
    expect(normaliserAdresseRelais('relais.exemple.bj'), 'https://relais.exemple.bj');
    expect(normaliserAdresseRelais('  relais.exemple.bj/  '), 'https://relais.exemple.bj');
    expect(normaliserAdresseRelais('https://relais.exemple.bj'), 'https://relais.exemple.bj');
    expect(normaliserAdresseRelais('http://192.168.1.20:8000'), 'http://192.168.1.20:8000');
    expect(normaliserAdresseRelais('   '), '');
  });

  test('champs obligatoires refusés EN LES NOMMANT, avant tout appel au relais',
      () async {
    for (final c in [
      (relais: '', secret: 's', cle: cle, code: 'relais_invalide'),
      (
        relais: 'pas-une-adresse',
        secret: 's',
        cle: cle,
        code: 'relais_invalide'
      ),
      (relais: 'https://r.bj', secret: '  ', cle: cle, code: 'secret_requis'),
      (
        relais: 'https://r.bj',
        secret: 's',
        cle: 'courte',
        code: 'cle_invalide'
      ),
    ]) {
      await expectLater(
          activation.activer(
              relais: c.relais, secretMere: c.secret, cleClinique: c.cle),
          throwsA(
              isA<ActivationRefusee>().having((e) => e.code, 'code', c.code)));
    }
    expect(relais.appels, isEmpty);
    expect(service.enMarche, isFalse);
  });

  test(
      'ATOMIQUE : si le service ne démarre pas, la déclaration au relais est retirée et le poste reste fileul',
      () async {
    service.echec = StateError('port 9000 occupé');
    await expectLater(
        activation.activer(
            relais: 'https://r.bj', secretMere: 's', cleClinique: cle),
        throwsA(isA<ActivationRefusee>()
            .having((e) => e.code, 'code', 'service_non_demarre')
            .having((e) => e.motif, 'motif', isNot(contains('StateError')))));
    expect(relais.appels.length, 2);
    expect(relais.appels.last, startsWith('desactiver'));
    expect((await activation.parametres()).mode, ModePoste.fileul);
  });

  test('désactivation : service arrêté, place libérée, poste fileul', () async {
    await activation.activer(
        relais: 'https://r.bj', secretMere: 's', cleClinique: cle);
    final r = await activation.desactiver(secretMere: 's');
    expect(r.parametres.mode, ModePoste.fileul);
    expect(r.avertissement, isNull);
    expect(service.enMarche, isFalse);
    expect(relais.appels.last, startsWith('desactiver'));
    expect(r.parametres.activeDepuis, isNull);
  });

  test(
      'désactivation avec relais injoignable : le poste redevient fileul QUAND MÊME et l\'AVERTISSEMENT le dit',
      () async {
    await activation.activer(
        relais: 'https://r.bj', secretMere: 's', cleClinique: cle);
    relais.refusDesactivation =
        ActivationRefusee('relais_injoignable', 'Le relais n’a pas répondu.');
    final r = await activation.desactiver(secretMere: 's');
    expect(r.parametres.mode, ModePoste.fileul);
    expect(r.avertissement, contains('n’a pas été libérée'));
    expect((await stockage.lire())!.mode, ModePoste.fileul);
  });

  test('un fichier de réglages illisible ne rend JAMAIS un poste mère',
      () async {
    final f = StockageFichier('${await _tmp()}/poste.json');
    await f
        .ecrire(const ParametresPoste(uuidPoste: 'u1', mode: ModePoste.mere));
    expect((await f.lire())!.mode, ModePoste.mere);
    await _corrompre(f.chemin);
    expect(await f.lire(), isNull);
  });
}

Future<String> _tmp() async =>
    (await Directory.systemTemp.createTemp('sigh-poste-')).path;
Future<void> _corrompre(String chemin) =>
    File(chemin).writeAsString('{ pas du json');
