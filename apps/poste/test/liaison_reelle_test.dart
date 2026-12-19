import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_poste/mere/client_mere.dart';
import 'package:sigh_poste/sync/etat_sync.dart';
import 'package:sigh_poste/sync/liaison_sync.dart';
import 'package:sigh_poste/sync/moteur_fileul.dart';
import 'package:sigh_poste/sync/source_sync.dart';
import 'package:sigh_sync/sigh_sync.dart';

/// LA PASTILLE DIT LA VÉRITÉ (24/11/2026). Constat du pilotage : la mère était activée, le relais répondait, et la pastille affichait « Hors ligne · depuis 50 min » — elle lisait le moteur de FILEUL du
/// poste, qui n'est appairé à personne sur une mère. Ici : une VRAIE mère, un faux relais qu'on éteint, un vrai fileul ; on lit ce que la barre lirait.
void main() {
  const port = 19437;
  late HttpServer relais;
  var relaisRepond = true;
  late Mere mere;
  late ClientMere console;

  Future<void> attendre(bool Function() condition, String quoi) async {
    final fin = DateTime.now().add(const Duration(seconds: 25));
    while (!condition()) {
      if (DateTime.now().isAfter(fin)) fail('délai dépassé : $quoi');
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
  }

  setUp(() async {
    relaisRepond = true;
    relais = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    // ARRÊT PROPRE (10/12/2026) : une requête de la mère peut être en vol quand le relais d'essai s'arrête ; sa lecture ou sa réponse échoue alors. L'échec est gardé ICI, requête par
    // requête (`forEach` s'arrêtait à la première erreur et la laissait remonter dans la zone du test).
    relais.listen((req) async {
      try {
        await req.drain<void>();
        req.response.headers.contentType = ContentType.json;
        if (!relaisRepond) {
          req.response.statusCode = 503;
          req.response.write('{"code":"relais_indisponible","motif":"Le relais est en maintenance."}');
        } else if (req.uri.path == '/mere/appareils') {
          req.response.write('{"appareils":[]}');
        } else {
          req.response.write('{"ok":true}');
        }
        await req.response.close();
      } catch (_) {/* relais d'essai arrêté pendant la requête */}
    }, onError: (Object _) {});
    mere = await Mere.creer(ConfigMere(
        port: port, dbChemin: ':memory:', admin: 'secret-test', relais: 'http://127.0.0.1:${relais.port}', secretRelais: 's3cr3t', dossierSauvegardes: '/tmp/sigh-test-sauvegardes'));
    await mere.demarrer();
    console = ClientMere(base: Uri.parse('http://127.0.0.1:$port'), secretAdmin: 'secret-test');
  });

  tearDown(() async {
    // La mère s'arrête D'ABORD (plus aucune requête nouvelle vers le relais) ; le relais se ferme ensuite en laissant finir ce qui est en vol, de force seulement après 5 s.
    try {
      await mere.arreter();
    } catch (_) {/* déjà arrêtée */}
    try {
      await relais.close().timeout(const Duration(seconds: 5));
    } on TimeoutException {
      await relais.close(force: true);
    }
  });

  test('MÈRE activée, relais qui répond : la pastille dit « Synchronisé », datée ; jamais « Hors ligne »', () async {
    final source = SourceSyncPeriodique(lire: () => lireLiaisonMere(console), intervalle: const Duration(milliseconds: 200));
    addTearDown(source.dispose);
    await attendre(() => source.value.niveau == NiveauSync.synchronise, 'pastille synchronisée');
    expect(source.value.liaison, LiaisonPoste.mere);
    expect(source.value.dernierSucces, isNotNull, reason: 'le dernier échange réussi avec le relais est daté');
    expect(source.value.echecs, isEmpty);
    expect(voyantDe(source.value), VoyantSync.aJour);
  }, timeout: const Timeout(Duration(seconds: 90)));

  test('le relais cesse de répondre : l\'échec est nommé en français ; « Envoyer » est REFUSÉ avec code et geste ; la dernière réussite reste datée', () async {
    final source = SourceSyncPeriodique(lire: () => lireLiaisonMere(console), intervalle: const Duration(milliseconds: 200));
    addTearDown(source.dispose);
    final actions = ActionsSynchroMere(console, source);
    await attendre(() => source.value.niveau == NiveauSync.synchronise && source.value.dernierSucces != null, 'liaison établie');
    final avant = source.value.dernierSucces!;
    relaisRepond = false;
    await attendre(() => source.value.echecs.isNotEmpty, 'échec nommé');
    expect(source.value.echecs.first.code, 'relais_indisponible');
    expect(source.value.echecs.first.motif, contains('maintenance'));
    expect(source.value.dernierSucces!.millisecondsSinceEpoch, greaterThanOrEqualTo(avant.millisecondsSinceEpoch));
    expect(voyantDe(source.value), anyOf(VoyantSync.echec, VoyantSync.horsLigne));
    try {
      await actions.envoyer();
      fail('le relais refuse : un refus nommé était attendu');
    } on RefusSync catch (e) {
      expect(e.code, 'relais_indisponible');
      expect(e.motif, isNotEmpty);
    }
    relaisRepond = true;
    await actions.envoyer();
    await actions.recevoir();
  }, timeout: const Timeout(Duration(seconds: 90)));

  test('MÈRE non activée (son service est arrêté) : « Hors ligne », avec le code mere_non_activee', () async {
    await mere.arreter();
    final i = await lireLiaisonMere(console);
    final e = lireEtat(i);
    expect(e.niveau, NiveauSync.horsLigne);
    expect(e.echecs.single.code, 'mere_non_activee');
  }, timeout: const Timeout(Duration(seconds: 90)));

  test('MÈRE sans relais configuré : « Autonome » (ce n\'est pas une panne)', () async {
    await mere.arreter();
    const p2 = 19438;
    final seule = await Mere.creer(ConfigMere(port: p2, dbChemin: ':memory:', admin: 'secret-test', dossierSauvegardes: '/tmp/sigh-test-sauvegardes'));
    await seule.demarrer();
    try {
      final i = await lireLiaisonMere(ClientMere(base: Uri.parse('http://127.0.0.1:$p2'), secretAdmin: 'secret-test'));
      expect(lireEtat(i).niveau, NiveauSync.autonome);
    } finally {
      await seule.arreter();
    }
  }, timeout: const Timeout(Duration(seconds: 90)));

  test('FILEUL : autonome tant qu\'il n\'est pas appairé ; appairé, il juge sa liaison à la MÈRE ; « Envoi sur tous les postes fileuls » nomme la réponse de chaque poste', () async {
    final moteur = MoteurFileul.creer(dbChemin: ':memory:', mere: 'http://127.0.0.1:$port', nom: 'Caisse');
    final source = moteur.source(intervalle: const Duration(milliseconds: 200));
    addTearDown(source.dispose);
    await attendre(() => source.value.niveau == NiveauSync.autonome, 'poste autonome (jamais appairé)');
    expect(source.value.liaison, LiaisonPoste.autonome);
    expect(voyantDe(source.value), VoyantSync.autonome);

    await moteur.appairer(await console.codeAppareil('Caisse'));
    // Décision du 24/11/2026 : appairé mais sans aucun échange réussi, il ne dit PAS « Synchronisé » : « En attente du premier échange ».
    final avant = lireEtat(await moteur.instantane());
    expect(avant.niveau, NiveauSync.premierEchange);
    expect(avant.libelle, 'En attente du premier échange');
    expect(avant.dernierSucces, isNull);
    expect(avant.detail, contains('Aucun échange réussi avec la mère depuis l’appairage'));
    expect(voyantDe(avant), VoyantSync.premierEchange);
    await attendre(() => source.value.niveau == NiveauSync.premierEchange, 'pastille en attente du premier échange');
    expect(source.value.liaison, LiaisonPoste.fileul);
    moteur.demarrer();
    // Le premier échange réussi, DATÉ (le poste appairé n'a pas encore échangé tant que `dernierSucces` est vide) : la pastille passe alors à « Synchronisé ».
    await attendre(() => source.value.niveau == NiveauSync.synchronise && source.value.dernierSucces != null, 'liaison à la mère');
    expect(voyantDe(source.value), VoyantSync.aJour);
    expect(source.value.liaison, LiaisonPoste.fileul);
    expect(source.value.dernierSucces, isNotNull);

    final fileul = moteur.actions(source);
    expect(fileul.peutDemanderAuxFileuls, isFalse);
    await fileul.envoyer();
    await fileul.recevoir();
    await expectLater(fileul.demanderAuxFileuls(), throwsA(isA<RefusSync>().having((e) => e.code, 'code', 'geste_de_la_mere')));

    // La mère demande à tous les fileuls : le poste appairé se manifeste, le résultat est donné par poste.
    final deLaMere = ActionsSynchroMere(console, SourceSyncPeriodique(lire: () => lireLiaisonMere(console), intervalle: const Duration(seconds: 30)));
    expect(deLaMere.peutDemanderAuxFileuls, isTrue);
    final r = await deLaMere.demanderAuxFileuls();
    expect(r.map((p) => p.poste), contains('Caisse'));
    expect(r.firstWhere((p) => p.poste == 'Caisse').repondu, isTrue);

    // La mère s'éteint : « Envoyer » est refusé, nommé, en français courant.
    await mere.arreter();
    try {
      await fileul.envoyer();
      fail('la mère est éteinte : un refus nommé était attendu');
    } on RefusSync catch (e) {
      expect(e.code, anyOf('mere_injoignable', 'mere_ne_repond_pas'));
      expect(e.motif, isNot(contains('Exception')));
      expect(e.geste, isNotEmpty);
    }
    await attendre(() => source.value.niveau == NiveauSync.horsLigne, 'fileul hors ligne');
    expect(source.value.echecs.first.code, 'mere_injoignable');
  }, timeout: const Timeout(Duration(seconds: 120)));
}
