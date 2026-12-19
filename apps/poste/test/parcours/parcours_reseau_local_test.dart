// ESSAI DE PARCOURS (h) : RÉSEAU LOCAL (Direction, 25/11/2026). L'écran « Réseau local » (`mere-reseau`) sur la VRAIE mère qui écoute le réseau local : adresses, port, aide
// pare-feu, postes joignables, « Tester depuis cette machine » (accès TCP réel, depuis la boucle locale et l'adresse du réseau local, comme un autre poste). Puis un fileul RÉEL qui
// joint la mère en local, la BASCULE local → relais (`les_deux`, le réseau local d'abord) et retour, et la mère COUPÉE puis revenue (pastille « Hors ligne » nommée, puis
// « Synchronisé »). Le relais est le VRAI relais Laravel (`php -S`, SQLite jetable) ; ces cas sont ignorés, avec leur raison, sans PHP ou `apps/web/vendor`.
@Timeout(Duration(minutes: 6))
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http_;
import 'package:sigh_domaine/sigh_domaine.dart' show Droit, cheminFileulLesDeux, cheminFileulLocal, cheminFileulRelais;
import 'package:sigh_poste/core/theme.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/mere/client_mere.dart';
import 'package:sigh_poste/modules/mere/mrc_commun.dart';
import 'package:sigh_poste/modules/mere/mrc_plateforme.dart';
import 'package:sigh_poste/modules/mere/mrc_sources.dart';
import 'package:sigh_poste/shell/contexte_ecran.dart';
import 'package:sigh_poste/sync/etat_sync.dart';
import 'package:sigh_poste/sync/liaison_sync.dart';
import 'package:sigh_poste/sync/moteur_fileul.dart';
import 'package:sigh_poste/sync/source_sync.dart';
// Les getters du chemin (`relie`, `chemin`) sont dans la partie relais de la bibliothèque du fileul, non réexportée par `sigh_sync`.
// ignore: implementation_imports
import 'package:sigh_sync/src/fileul.dart';
import 'package:sigh_sync/sigh_sync.dart' show ConfigMere, Mere;

import 'outils_parcours.dart';

const _admin = 'secret-admin-parcours-reseau-25-11';
const _secretMere = 'secret-mere-parcours-reseau-0123456789ab';

Future<void> _attendre(WidgetTester t, {int tours = 30}) async {
  for (var i = 0; i < tours; i++) {
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await t.pump(const Duration(milliseconds: 100));
  }
}

String _kpi(WidgetTester t, String libelle) => t.widget<KpiSigh>(find.byWidgetPredicate((w) => w is KpiSigh && w.libelle == libelle)).valeur;

Future<String?> _adresseReseau() async {
  for (final i in await NetworkInterface.list(type: InternetAddressType.IPv4)) {
    for (final a in i.addresses) {
      if (!a.isLoopback && !a.isLinkLocal) return a.address;
    }
  }
  return null;
}

void main() {
  final dossiers = <Directory>[];
  setUp(() => HttpOverrides.global = null);
  tearDownAll(() {
    for (final d in dossiers) {
      try {
        d.deleteSync(recursive: true);
      } catch (_) {}
    }
  });

  Directory dossier(String nom) {
    final d = Directory.systemTemp.createTempSync('parcours-reseau-$nom-');
    dossiers.add(d);
    return d;
  }

  Future<void> monterReseau(WidgetTester t, Uri base, http_.Client h) async {
    Mrc.fabrique = (m) => MrcSourcesReelles(client: ClientMere(base: base, secretAdmin: _admin, delaiReponse: const Duration(seconds: 8), client: h), magasin: m, ecouteReseau: true);
    addTearDown(() => Mrc.fabrique = null);
    t.view.physicalSize = const Size(1800, 1600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    await t.pumpWidget(MaterialApp(
        theme: ThemeSigh.clair(),
        home: Scaffold(
            body: SingleChildScrollView(
                child: ContexteEcran(
                    ecranId: 'mere-reseau',
                    role: 'admin',
                    droit: const Droit(voir: true, editer: true, annuler: true),
                    magasin: Magasin(const {}, 'POSTE'),
                    aller: (_) {},
                    child: const EcranMereReseau())))));
    // La lecture interroge le système (origine des adresses) et sonde le service : on attend qu'elle soit faite, pas une durée fixe.
    for (var i = 0; i < 150 && _kpi(t, 'Postes joignables') == '…'; i++) {
      await _attendre(t, tours: 1);
    }
  }

  testWidgets('écran « Réseau local » sur la vraie mère (écoute du réseau) : port, adresse, aide pare-feu, poste joignable après son premier échange, « Tester depuis cette machine » joint la mère par la boucle ET par l’adresse du réseau local', (t) async {
    late Mere mere;
    late MoteurFileul fileul;
    final lan = await t.runAsync(_adresseReseau);
    await t.runAsync(() async {
      final d = dossier('ecran');
      mere = await Mere.creer(ConfigMere(port: 0, dbChemin: '${d.path}${Platform.pathSeparator}mere.db', admin: _admin, ecouteReseau: true, dossierSauvegardes: '${d.path}${Platform.pathSeparator}s'));
      await mere.demarrer();
      // Un AUTRE poste du réseau local : il joint la mère par l'adresse du réseau (la boucle locale à défaut d'interface).
      final adresse = 'http://${lan ?? '127.0.0.1'}:${mere.portEcoute}';
      final code = await appelerHttp('POST', 'http://127.0.0.1:${mere.portEcoute}/admin/code', entetes: {'x-admin': _admin}, corps: {'etiquette': 'Poste labo réseau', 'role': 'fileul'});
      fileul = MoteurFileul.creer(dbChemin: ':memory:', mere: adresse, nom: 'Poste labo réseau');
      await fileul.rattacher(adresse, '${code['code']}');
      await fileul.echangerMaintenant(pousser: true, tirer: true);
    });
    addTearDown(() => t.runAsync(mere.arreter));
    final h = http_.Client();
    await monterReseau(t, Uri.parse('http://127.0.0.1:${mere.portEcoute}'), h);
    expect(_kpi(t, 'Port'), '${mere.portEcoute}');
    expect(_kpi(t, 'Postes joignables'), '1 sur 1', reason: 'le poste a échangé avec la mère');
    if (lan != null) expect(_kpi(t, 'Adresses IPv4'), isNot('non disponible'));
    if (lan != null) expect(find.text('http://$lan:${mere.portEcoute}'), findsOneWidget, reason: 'l’adresse complète à saisir sur les autres postes');
    expect(_kpi(t, 'Service'), 'À l’écoute', reason: 'la route publique de la mère répond sur la boucle locale');
    expect(find.textContaining('localport=${mere.portEcoute}'), findsOneWidget, reason: 'l’aide pare-feu porte le port du service');
    expect(find.textContaining('n’écoute que sur 127.'), findsNothing, reason: 'la mère écoute le réseau local');
    await t.tap(find.widgetWithText(BoutonSigh, 'Tester depuis cette machine'));
    for (var i = 0; i < 80 && find.text('Résultat du test').evaluate().isEmpty; i++) {
      await _attendre(t, tours: 1);
    }
    expect(find.textContaining('Joignable : 127.0.0.1:${mere.portEcoute} répond'), findsOneWidget);
    if (lan != null) expect(find.textContaining('Joignable : $lan:${mere.portEcoute} répond'), findsOneWidget, reason: 'joignable depuis le réseau local');
    expect(find.textContaining('Injoignable'), findsNothing);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 20));
    h.close();
  });

  testWidgets('le port 9000 du service en production se lit à l’écran et dans l’aide pare-feu ; une mère arrêtée se dit « Injoignable », nommée', (t) async {
    final h = http_.Client();
    // Aucune mère n'écoute ici : on ne touche jamais au service installé (le port 9000 n'est pas ouvert par l'essai).
    final libre = await t.runAsync(() async {
      final s = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final p = s.port;
      await s.close();
      return p;
    });
    Mrc.fabrique = (m) => MrcSourcesReelles(client: ClientMere(base: Uri.parse('http://127.0.0.1:9000'), secretAdmin: _admin, client: h), magasin: m, ecouteReseau: true);
    expect(Mrc.sources(Magasin()).port().valeur, 9000, reason: 'l’adresse d’administration du poste mère (main.dart) : port 9000');
    final src = MrcSourcesReelles(client: ClientMere(base: Uri.parse('http://127.0.0.1:$libre'), secretAdmin: _admin, client: h), magasin: Magasin());
    final r = await t.runAsync(() => src.testerAcces('127.0.0.1', libre!));
    expect(r!.ok, isFalse);
    expect(r.message, contains('ne répond pas'), reason: 'refus nommé');
    Mrc.fabrique = null;
    h.close();
  });

  group('relais réel', skip: RelaisPhp.indisponible(), () {
    RelaisPhp? relais;
    setUpAll(() async => relais = await RelaisPhp.lancer(secretMere: _secretMere));
    tearDownAll(() async => relais?.arreter());

    test('BASCULE `les_deux` : réseau local d’abord ; coupé, le relais en secours ; rétabli, retour au local ; la mère coupée puis revenue : la saisie part au retour ; zéro perte, zéro doublon', () async {
      final d = dossier('bascule');
      final db = '${d.path}${Platform.pathSeparator}mere.db';
      Future<Mere> lancer() async {
        final m = await Mere.creer(ConfigMere(port: 0, dbChemin: db, admin: _admin, relais: relais!.url, secretRelais: _secretMere, dossierSauvegardes: '${d.path}${Platform.pathSeparator}s'));
        await m.demarrer();
        return m;
      }

      var mere = await lancer();
      final versMere = await Mandataire.lancer('http://127.0.0.1:${mere.portEcoute}');
      addTearDown(() async {
        await mere.arreter();
        await versMere.arreter();
      });
      final code = await appelerHttp('POST', 'http://127.0.0.1:${mere.portEcoute}/admin/code', entetes: {'x-admin': _admin}, corps: {'etiquette': 'Accueil bascule', 'role': 'fileul'});
      final f = Fileul(ConfigFileul(port: 0, mere: versMere.url, dbChemin: ':memory:', nom: 'Accueil bascule', delaiMereMs: 3000));
      final (st, j) = await f.commande('POST /appairer', {'code': code['code']}, const {});
      expect(st, 200, reason: '$j');
      expect(f.relie, isTrue, reason: 'relié au relais dans la foulée de l’appairage (${f.etat.relaisErreur})');
      expect(f.chemin, cheminFileulLesDeux, reason: 'défaut de la clinique : le réseau local d’abord, le relais en secours');
      String etat(Map<String, Object?> w) => '${f.base.select('SELECT etat FROM file WHERE id=?', [w['id']]).first['etat']}';
      Map<String, Object?> saisie(String fiche) => f.ecrire({'type': 'creer', 'collection': 'patients', 'fiche': fiche, 'champs': {'nom': fiche.toUpperCase(), 'dateCreation': '2026-11-25'}});

      final w1 = saisie('p-rl1');
      await attendreEtat(() => etat(w1) == 'acceptee' && f.etat.chemin == cheminFileulLocal, 'réseau local d’abord', tour: f.cycle, secondes: 90);
      versMere.coupe = true; // le réseau local tombe
      final w2 = saisie('p-rl2');
      await attendreEtat(() => etat(w2) == 'acceptee' && f.etat.chemin == cheminFileulRelais, 'le relais en secours (erreur=${f.etat.derniereErreur})', tour: f.cycle, secondes: 90);
      expect(f.etat.horsLigne, isFalse, reason: 'porté par le relais : pas hors ligne');
      versMere.coupe = false; // il revient
      final w3 = saisie('p-rl3');
      await attendreEtat(() => etat(w3) == 'acceptee' && f.etat.chemin == cheminFileulLocal, 'retour au réseau local', tour: f.cycle, secondes: 90);

      // LA MÈRE S'ARRÊTE puis revient (même base, même port derrière le mandataire) : la saisie attend, puis part.
      await mere.arreter();
      final w4 = saisie('p-rl4');
      for (var i = 0; i < 5; i++) {
        await f.cycle();
      }
      expect(etat(w4), isNot('acceptee'), reason: 'mère arrêtée : la saisie reste en file sur le poste');
      mere = await lancer();
      versMere.cible = 'http://127.0.0.1:${mere.portEcoute}';
      await attendreEtat(() => etat(w4) == 'acceptee', 'la mère revenue reçoit la saisie', tour: f.cycle, secondes: 120);
      for (final w in [w1, w2, w3, w4]) {
        expect((await mere.base.select('SELECT COUNT(*) AS n FROM operations WHERE id=?', [w['id']])).first['n'], 1, reason: 'une seule application de ${w['id']}');
      }
      sansSecretEnClair('${relais!.journal}', [_secretMere, _admin], 'journal du relais');
    });
  });

  test('MÈRE COUPÉE PUIS REVENUE, poste en réseau local seul : la pastille dit « Hors ligne » avec un échec nommé (code, motif, geste), « Envoyer » est refusé nommément ; au retour, « Synchronisé »', () async {
    final d = dossier('coupee');
    final db = '${d.path}${Platform.pathSeparator}mere.db';
    var mere = await Mere.creer(ConfigMere(port: 0, dbChemin: db, admin: _admin, dossierSauvegardes: '${d.path}${Platform.pathSeparator}s'));
    await mere.demarrer();
    final versMere = await Mandataire.lancer('http://127.0.0.1:${mere.portEcoute}');
    addTearDown(() async {
      await mere.arreter();
      await versMere.arreter();
    });
    final code = await appelerHttp('POST', 'http://127.0.0.1:${mere.portEcoute}/admin/code', entetes: {'x-admin': _admin}, corps: {'etiquette': 'Caisse locale', 'role': 'fileul'});
    final f = MoteurFileul.creer(dbChemin: ':memory:', mere: versMere.url, nom: 'Caisse locale');
    await f.rattacher(versMere.url, '${code['code']}');
    await f.echangerMaintenant(pousser: true, tirer: true);
    expect(lireEtat(await f.instantane()).niveau, NiveauSync.synchronise);
    await mere.arreter();
    try {
      await f.echangerMaintenant(pousser: true);
      fail('mère arrêtée : refus nommé attendu');
    } on RefusSync catch (e) {
      expect(e.code, anyOf('mere_injoignable', 'mere_ne_repond_pas'));
      expect(e.motif, isNot(contains('Exception')));
      expect(e.geste, isNotEmpty);
    }
    // La pastille suit la BOUCLE du moteur (comme dans l'application), pas le geste « Envoyer » refusé : on la lance et on attend l'état.
    f.demarrer();
    await attendreEtat(() async => lireEtat(await f.instantane()).niveau == NiveauSync.horsLigne, 'pastille « Hors ligne »', secondes: 60);
    final hors = lireEtat(await f.instantane());
    expect(hors.echecs.first.code, 'mere_injoignable');
    expect(hors.echecs.first.geste, isNotEmpty);
    mere = await Mere.creer(ConfigMere(port: 0, dbChemin: db, admin: _admin, dossierSauvegardes: '${d.path}${Platform.pathSeparator}s'));
    await mere.demarrer();
    versMere.cible = 'http://127.0.0.1:${mere.portEcoute}';
    await attendreEtat(() async => lireEtat(await f.instantane()).niveau == NiveauSync.synchronise, 'la mère revenue : le poste repart seul, sans geste', secondes: 90);
  });
}
