// ESSAI DE PARCOURS (a) : APPAIRAGE D'UN POSTE FILEUL DE BOUT EN BOUT (Direction, 25/11/2026, « Éprouver par des essais automatisés »). Chaîne réelle : la VRAIE mère
// (`packages/sync_dart`), le VRAI relais Laravel (`php -S`, base SQLite jetable, migrations), la VRAIE console « Appareils et appairage » et le VRAI moteur du poste fileul
// (`MoteurFileul`). Parcours : code émis à la console (fenêtre du code affichée), saisi sur le fileul (réseau local, PUIS par le relais seul), compte attribué, première connexion,
// première synchronisation, pastille « En attente du premier échange » puis « Synchronisé », ligne du tableau d'appairage. Refus nommés ; aucun secret en clair aux journaux.
// Ignoré, avec sa raison, quand PHP ou `apps/web/vendor` manquent.
@Timeout(Duration(minutes: 6))
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http_;
import 'package:sigh_domaine/sigh_domaine.dart' show Droit;
import 'package:sigh_poste/core/theme.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/mere/client_mere.dart';
import 'package:sigh_poste/modules/mere/mra_source.dart';
import 'package:sigh_poste/modules/mere/mra_supervision.dart';
import 'package:sigh_poste/shell/contexte_ecran.dart';
import 'package:sigh_poste/sync/etat_sync.dart';
import 'package:sigh_poste/sync/moteur_fileul.dart';
import 'package:sigh_poste/sync/source_sync.dart';
import 'package:sigh_sync/sigh_sync.dart' show ConfigMere, Mere;

import 'outils_parcours.dart';

const _admin = 'secret-admin-parcours-appairage-25-11';
const _secretMere = 'secret-mere-parcours-appairage-0123456789';

/// Une adresse où personne n'écoute : un poste « hors du bâtiment » ne joint jamais la mère en réseau local.
const _mereInjoignable = 'http://127.0.0.1:9';

Future<void> _monter(WidgetTester t, Widget ecran) async {
  t.view.physicalSize = const Size(3200, 1800);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  await t.pumpWidget(MaterialApp(
      theme: ThemeSigh.clair(),
      home: Scaffold(
          body: ContexteEcran(
              ecranId: 'mere-appareils',
              role: 'admin',
              droit: const Droit(voir: true, editer: true, annuler: true),
              magasin: Magasin(const {}, 'POSTE'),
              aller: (_) {},
              child: SingleChildScrollView(child: ecran)))));
}

/// Laisse les échanges réseau RÉELS aboutir (hors du temps simulé), puis redessine.
Future<void> _attendre(WidgetTester t, {int tours = 30}) async {
  for (var i = 0; i < tours; i++) {
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await t.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _toucher(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.pump();
  await t.tap(f);
  await t.pump();
  await t.pump(const Duration(milliseconds: 300));
}

String _kpi(WidgetTester t, String libelle) => t.widget<KpiSigh>(find.byWidgetPredicate((w) => w is KpiSigh && w.libelle == libelle)).valeur;

void main() {
  final raison = RelaisPhp.indisponible();
  RelaisPhp? relais;
  final dossiers = <Directory>[];
  setUp(() => HttpOverrides.global = null);

  setUpAll(() async {
    if (raison != null) return;
    relais = await RelaisPhp.lancer(secretMere: _secretMere);
  });
  tearDownAll(() async {
    await relais?.arreter();
    for (final d in dossiers) {
      try {
        d.deleteSync(recursive: true);
      } catch (_) {}
    }
  });

  Future<Mere> lancerMere() async {
    final d = Directory.systemTemp.createTempSync('parcours-appairage-');
    dossiers.add(d);
    final m = await Mere.creer(ConfigMere(
        port: 0,
        dbChemin: '${d.path}${Platform.pathSeparator}mere.db',
        admin: _admin,
        relais: relais!.url,
        secretRelais: _secretMere,
        dossierSauvegardes: '${d.path}${Platform.pathSeparator}sauvegardes'));
    await m.demarrer();
    return m;
  }

  Future<Map<String, Object?>> chez(Mere m, String methode, String chemin, [Object? corps]) =>
      appelerHttp(methode, 'http://127.0.0.1:${m.portEcoute}$chemin', entetes: {'x-admin': _admin}, corps: corps);

  /// Ce que la pastille de la barre supérieure lirait sur le poste fileul.
  Future<EtatSync> pastille(MoteurFileul f) async => lireEtat(await f.instantane());

  group('relais réel', skip: raison, () {
    testWidgets('RÉSEAU LOCAL : la console émet le code (fenêtre affichée), le fileul réel le saisit, « En attente du premier échange » puis « Synchronisé », la ligne du tableau apparaît ; le code ne resert pas', (t) async {
      HttpOverrides.global = null; // le banc de widgets remplace le client HTTP : ces essais parlent au VRAI service
      late Mere mere;
      await t.runAsync(() async => mere = await lancerMere());
      addTearDown(() => t.runAsync(mere.arreter));
      final h = http_.Client();
      final client = ClientMere(
          base: Uri.parse('http://127.0.0.1:${mere.portEcoute}'), secretAdmin: _admin, delaiReponse: const Duration(seconds: 5), delaiEcriture: const Duration(seconds: 10), client: h);
      await _monter(t, EcranMraAppareils(source: SourceMraClient(client), intervalle: const Duration(hours: 1)));
      await _attendre(t, tours: 10);
      expect(_kpi(t, 'Postes fileuls'), '0');

      // 1. « Appairer un poste » > nom > « Générer le code » : la fenêtre du code s'affiche (essai piloté du 25/11/2026).
      await _toucher(t, find.widgetWithText(BoutonSigh, 'Appairer un poste'));
      await t.enterText(find.descendant(of: find.byKey(const Key('kit:champ:etiquette')), matching: find.byType(TextField)), 'Poste caisse parcours');
      await _toucher(t, find.widgetWithText(BoutonSigh, 'Générer le code'));
      await _attendre(t, tours: 20);
      expect(find.byKey(const Key('mra-code')), findsOneWidget, reason: 'la fenêtre du code est affichée');
      expect(find.byKey(const Key('mra-validite')), findsOneWidget, reason: 'la durée de validité annoncée par la mère');
      expect(find.byKey(const Key('mra-hors-batiment')), findsOneWidget, reason: 'relais configuré : la clé d’un poste hors du bâtiment est offerte');
      final code = t.widget<SelectableText>(find.byKey(const Key('mra-code'))).data!;
      expect(code, hasLength(8));
      await _toucher(t, find.widgetWithText(BoutonSigh, 'Fermer'));

      // 2. Le poste fileul RÉEL : « Rejoindre une clinique », adresse de la mère en réseau local et code.
      late MoteurFileul fileul;
      late EtatSync avant, apres;
      Object? reemploi;
      await t.runAsync(() async {
        fileul = MoteurFileul.creer(dbChemin: ':memory:', mere: _mereInjoignable, nom: 'Poste caisse parcours');
        expect((await pastille(fileul)).niveau, NiveauSync.autonome, reason: 'jamais appairé : autonome, pas une panne');
        expect(await fileul.rattacher('http://127.0.0.1:${mere.portEcoute}', code), isNull, reason: 'appairage ordinaire, pas une reprise');
        avant = await pastille(fileul);
        await fileul.echangerMaintenant(pousser: true, tirer: true);
        apres = await pastille(fileul);
        // Un second poste qui tente le même code : refus NOMMÉ (usage unique).
        try {
          await MoteurFileul.creer(dbChemin: ':memory:', mere: _mereInjoignable, nom: 'Intrus').rattacher('http://127.0.0.1:${mere.portEcoute}', code);
        } catch (e) {
          reemploi = e;
        }
      });
      expect(avant.niveau, NiveauSync.premierEchange, reason: 'appairé sans échange réussi : jamais « Synchronisé »');
      expect(avant.libelle, 'En attente du premier échange');
      expect(voyantDe(avant), VoyantSync.premierEchange);
      expect(apres.niveau, NiveauSync.synchronise, reason: 'premier échange réussi (échecs=${apres.echecs.map((e) => e.code)})');
      expect(apres.libelle, 'Synchronisé');
      expect(apres.dernierSucces, isNotNull, reason: 'le premier échange est daté');
      expect('$reemploi', contains('code_utilise'), reason: 'un code d’appairage ne sert qu’une fois : $reemploi');

      // 3. La console relit la mère : la ligne du poste (chemin « Réseau local »), le compteur.
      await _toucher(t, find.widgetWithText(BoutonSigh, 'Actualiser'));
      await _attendre(t, tours: 20);
      expect(_kpi(t, 'Postes fileuls'), '1');
      expect(find.text('Poste caisse parcours'), findsWidgets, reason: 'la ligne du tableau d’appairage');
      // La colonne « Chemin » est secondaire (masquée par défaut) : sa source, l'état de la mère, dit « local ».
      final chemins = await t.runAsync(() async => (await chez(mere, 'GET', '/admin/etat'))['chemins'] as Map?);
      expect(chemins?[fileul.uuid], 'local', reason: 'le chemin du dernier échange : réseau local');

      // 4. Aucun secret en clair : ni le code au journal d'appairage de la mère, ni le secret de la mère au journal du relais.
      await t.runAsync(() async {
        final journal = jsonEncode(await chez(mere, 'GET', '/admin/appairage/journal'));
        sansSecretEnClair(journal, [code, _secretMere, _admin], 'journal d’appairage de la mère');
        sansSecretEnClair(jsonEncode(await chez(mere, 'GET', '/admin/journal?limite=500')), [code, _secretMere, _admin], 'journal technique de la mère');
      });
      sansSecretEnClair('${relais!.journal}', [_secretMere, _admin], 'journal du relais');
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 20)); // délai d'inactivité des connexions HTTP (temps simulé)
      h.close();
    });

    test('PAR LE RELAIS SEUL : code + clé d’appairage de la console, le poste hors du bâtiment s’appaire au relais, la mère valide à sa relève, premier échange par le relais ; chemin « relais » au tableau', () async {
      final mere = await lancerMere();
      addTearDown(mere.arreter);
      final console = ClientMere(base: Uri.parse('http://127.0.0.1:${mere.portEcoute}'), secretAdmin: _admin, delaiReponse: const Duration(seconds: 10), delaiEcriture: const Duration(seconds: 20));
      await mere.journaliser({'id': 'cfg-parcours-1', 'collection': 'specialites', 'fiche': 'S-PARC', 'type': 'creer', 'hlc': 1}, {'nom': 'Médecine générale'}, 'mere');
      final emis = await console.emettreCodeAppareil('Poste à domicile', profil: 'caissier');
      // « Poste hors du bâtiment » de la fenêtre du code : la clé d'appairage et l'adresse du relais.
      final cr = await console.brut('POST', '/admin/code-relais', {'ref': emis.ref, 'par': 'admin'});
      expect(cr['adresse'], relais!.url);
      final cle = '${cr['cle']}';
      expect(cle, isNotEmpty);

      final f = MoteurFileul.creer(dbChemin: ':memory:', mere: _mereInjoignable, nom: 'Poste à domicile');
      // Refus nommés d'abord : mauvaise clé, code inconnu du relais.
      await expectLater(f.rattacherParRelais(relais!.url, emis.code, 'AAAA'), throwsA(predicate((e) => '$e'.contains('cle_appairage_invalide'))));
      await expectLater(f.rattacherParRelais(relais!.url, 'INCONNU1', cle), throwsA(predicate((e) => '$e'.contains('code_invalide'))));
      expect(await f.rattacherParRelais(relais!.url, emis.code, cle), isTrue, reason: 'la mère a validé l’appairage à sa relève du relais');
      expect(f.profilPoste, 'caissier', reason: 'le profil fixé par le code arrive avec la bienvenue');
      expect((await pastille(f)).niveau, NiveauSync.premierEchange);
      // Premier échange PAR LE RELAIS (la mère n'est jamais jointe en réseau local).
      await attendreEtat(() async => (await pastille(f)).niveau == NiveauSync.synchronise, 'premier échange par le relais', secondes: 90, tour: () async {
        try {
          await f.echangerMaintenant(pousser: true, tirer: true);
        } catch (_) {/* la mère n'a pas encore relevé : on rejoue */}
      });
      await attendreEtat(() async => (await f.liste('specialites')).isNotEmpty, 'la configuration de la clinique descend par le relais', secondes: 90, tour: () async {
        try {
          await f.echangerMaintenant(tirer: true);
        } catch (_) {}
      });
      final etat = await chez(mere, 'GET', '/admin/etat');
      expect([for (final a in etat['appareils'] as List) (a as Map)['uuid']], contains(f.uuid), reason: 'la ligne du tableau d’appairage');
      expect((etat['chemins'] as Map?)?[f.uuid], 'relais', reason: 'chemin du dernier échange : relais');
      // La clé d'appairage est consommée : ni réémise, ni resservie.
      expect((await chez(mere, 'POST', '/admin/code-relais', {'ref': emis.ref}))['code'], 'code_utilise');
      // Le relais ne garde que du chiffré : la clé d'appairage et le secret n'apparaissent jamais en clair dans ses journaux ni dans sa base.
      sansSecretEnClair('${relais!.journal}', [cle, _secretMere], 'journal du relais');
      sansSecretEnClair(relais!.lireBase('SELECT * FROM relais_audit'), [cle, _secretMere, emis.code], 'audit du relais');
    });

    test('COMPTE ATTRIBUÉ ET PREMIÈRE CONNEXION : le poste ne reçoit que le compte de son utilisateur ; la première connexion (mot de passe défini) est datée à la mère et notifiée, sans secret', () async {
      final mere = await lancerMere();
      addTearDown(mere.arreter);
      Future<void> referentiel(String col, String id, Map<String, Object?> champs) async {
        final r = await chez(mere, 'POST', '/admin/referentiel', {'collection': col, 'fiche': id, 'champs': champs});
        expect(r['statut'], 'acceptee', reason: '$r');
      }

      String atome(String id, String le) => jsonEncode({'id': id, 'utilisateurId': id, 'hash': 'H-$id-$le', 'sel': 'S', 'algorithme': 'argon2id', 'definiLe': le});
      for (final id in ['USR-PARC1', 'USR-PARC2']) {
        await referentiel('utilisateurs', id, {'id': id, 'identifiant': id.toLowerCase(), 'nomComplet': 'Agent $id', 'role': 'caissier', 'statut': 'actif'});
        await referentiel('identifiants', id, {'atome': atome(id, '2026-11-20T08:00:00.000Z')});
      }
      final console = ClientMere(base: Uri.parse('http://127.0.0.1:${mere.portEcoute}'), secretAdmin: _admin, delaiReponse: const Duration(seconds: 10), delaiEcriture: const Duration(seconds: 20));
      final emis = await console.emettreCodeAppareil('Caisse attribuée', profil: 'caissier', attribution: {'utilisateur': 'USR-PARC1', 'utilisateur_libelle': 'Agent USR-PARC1 (Caissier)'});
      final f = MoteurFileul.creer(dbChemin: ':memory:', mere: _mereInjoignable, nom: 'Caisse attribuée');
      await f.rattacher('http://127.0.0.1:${mere.portEcoute}', emis.code);
      await f.echangerMaintenant(pousser: true, tirer: true);
      expect(f.utilisateurPoste, 'USR-PARC1', reason: 'le compte attribué est connu du poste');
      expect([for (final p in await f.liste('utilisateurs')) p.id], ['USR-PARC1'], reason: 'aucune fiche d’un autre compte');
      var app = ((await chez(mere, 'GET', '/admin/etat'))['appareils'] as List).cast<Map>().singleWhere((a) => a['uuid'] == f.uuid);
      expect(app['utilisateur'], 'USR-PARC1');
      expect(app['premiere_connexion'], isNull, reason: 'colonne « Première connexion » : pas encore');
      // Première connexion sur le poste : le mot de passe défini voyage en EMPREINTE (jamais le mot de passe).
      f.ecrire('identifiants', 'USR-PARC1', existe: true, champs: {'atome': atome('USR-PARC1', '2026-11-25T09:00:00.000Z')});
      // Écrire l'empreinte d'un AUTRE compte : refus nommé de la mère.
      f.ecrire('identifiants', 'USR-PARC2', existe: true, champs: {'atome': atome('USR-PARC2', '2026-11-25T09:00:00.000Z')});
      await f.echangerMaintenant(pousser: true, tirer: true);
      app = ((await chez(mere, 'GET', '/admin/etat'))['appareils'] as List).cast<Map>().singleWhere((a) => a['uuid'] == f.uuid);
      expect(app['premiere_connexion'], isA<int>(), reason: 'première connexion datée');
      expect(app['mdp_defini'], 1);
      final refus = await f.refusees();
      expect(refus.map((r) => r['code']), contains('POSTE_ATTRIBUE_A_UN_AUTRE'), reason: '$refus');
      expect(refus.firstWhere((r) => r['code'] == 'POSTE_ATTRIBUE_A_UN_AUTRE')['motif'], isNotNull);
      final journal = jsonEncode(await chez(mere, 'GET', '/admin/appairage/journal'));
      expect(journal, contains('premiere_connexion'));
      sansSecretEnClair(journal, ['H-USR-PARC1-2026-11-25', emis.code, _admin], 'journal d’appairage');
    });
  });
}
