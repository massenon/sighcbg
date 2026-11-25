// ESSAI PILOTÉ DU 25/11/2026 (bloquant) : « Générer le code » émettait bien le code (la ligne « Code émis », le compteur, la cloche), mais la fenêtre qui AFFICHE le code ne
// s'ouvrait jamais. Cause : l'affichage unique était gardé par `if (mounted)` sur l'état de l'écran et ouvert depuis SON contexte ; l'émission d'un code de mobile attend le relais
// (déclaration de l'empreinte), et l'écran rafraîchi pendant ce temps (reconstruit sous une nouvelle clé, comme « Actualiser » de la coque) n'est plus monté : l'affichage était
// sauté EN SILENCE, le code perdu. Ces essais montent la VRAIE console sur la VRAIE mère avec un relais LENT et rafraîchissent l'écran pendant l'émission.
import 'dart:async';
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
import 'package:sigh_poste/modules/mere/mrd_reprise_poste.dart';
import 'package:sigh_poste/shell/contexte_ecran.dart';
import 'package:sigh_sync/sigh_sync.dart' show ConfigMere, Mere;

const _admin = 'secret-admin-essai-pilote-25-11';

/// Le rafraîchissement de l'écran : son sous-arbre est reconstruit sous une NOUVELLE clé (ce que fait « Actualiser » de la coque, `actualisation-N`) ; l'état de l'écran est neuf.
final _actualisations = ValueNotifier<int>(0);

Future<void> _monter(WidgetTester t, Widget Function() ecran) async {
  t.view.physicalSize = const Size(3200, 1600);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  _actualisations.value = 0;
  await t.pumpWidget(MaterialApp(
      theme: ThemeSigh.clair(),
      home: Scaffold(
          body: ValueListenableBuilder<int>(
              valueListenable: _actualisations,
              builder: (_, n, __) => KeyedSubtree(
                  key: ValueKey('actualisation-$n'),
                  child: ContexteEcran(
                      ecranId: 'mere-appareils',
                      role: 'admin',
                      droit: const Droit(voir: true, editer: true, annuler: true),
                      magasin: Magasin(const {}, 'POSTE'),
                      aller: (_) {},
                      child: SingleChildScrollView(child: ecran())))))));
}

/// Laisse les échanges réseau RÉELS aboutir (hors du temps simulé du test), puis redessine.
Future<void> _attendre(WidgetTester t, {int tours = 30}) async {
  for (var i = 0; i < tours; i++) {
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await t.pump(const Duration(milliseconds: 100));
  }
}

Finder _bouton(String libelle) => find.widgetWithText(BoutonSigh, libelle);
Finder _champNom() => find.descendant(of: find.byKey(const Key('kit:champ:etiquette')), matching: find.byType(TextField));

Future<void> _toucher(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.pump();
  await t.tap(f);
  await t.pump();
  await t.pump(const Duration(milliseconds: 300));
}

void main() {
  late Mere mere;
  late HttpServer relais;
  late http_.Client h;
  // Le relais LENT : il répond après ce délai (la mère attend la déclaration de l'empreinte du code d'un mobile avant de le rendre).
  var lenteur = Duration.zero;

  setUp(() => HttpOverrides.global = null);

  Future<ClientMere> demarrer(WidgetTester t) async {
    await t.runAsync(() async {
      relais = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      // Chaque requête est servie à part (le pont de la mère interroge aussi le relais pendant l'émission) ; seule la déclaration du code est lente.
      relais.listen((req) async {
        await req.drain<void>();
        if (req.uri.path.endsWith('/mere/code')) await Future<void>.delayed(lenteur);
        req.response.headers.contentType = ContentType.json;
        req.response.write('{"ok":true}');
        await req.response.close();
      });
      mere = await Mere.creer(ConfigMere(port: 0, dbChemin: ':memory:', admin: _admin, relais: 'http://127.0.0.1:${relais.port}', secretRelais: 'secret-relais'));
      await mere.demarrer();
    });
    h = http_.Client();
    addTearDown(() => t.runAsync(() async {
          await mere.arreter();
          await relais.close(force: true);
        }));
    return ClientMere(base: Uri.parse('http://127.0.0.1:${mere.portEcoute}'), secretAdmin: _admin, delaiReponse: const Duration(seconds: 5), delaiEcriture: const Duration(seconds: 10), client: h);
  }

  Future<void> finir(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 20)); // le délai d'inactivité des connexions HTTP court dans le temps simulé
    h.close();
  }

  /// Émet par la console, et RAFRAÎCHIT l'écran pendant que la mère attend le relais.
  Future<void> emettreEnRafraichissant(WidgetTester t, String bouton, String nom) async {
    await _toucher(t, _bouton(bouton));
    await t.enterText(_champNom(), nom);
    await _toucher(t, _bouton('Générer le code'));
    _actualisations.value++;
    await t.pump();
    await _attendre(t, tours: 40);
  }

  testWidgets('MOBILE : l’écran rafraîchi pendant l’émission (relais lent), le code, la clé et Copier / Imprimer s’affichent quand même, jusqu’à « Fermer »', (t) async {
    lenteur = const Duration(milliseconds: 1500);
    final client = await demarrer(t);
    await _monter(t, () => EcranMraAppareils(source: SourceMraClient(client), intervalle: const Duration(hours: 1)));
    await _attendre(t, tours: 10);
    await emettreEnRafraichissant(t, 'Appairer un mobile', 'Téléphone accueil');
    expect(find.byKey(const Key('mra-code')), findsOneWidget, reason: 'le code émis par la mère est AFFICHÉ, même si l’écran a été rafraîchi pendant l’émission');
    expect(find.byKey(const Key('mra-cle')), findsOneWidget);
    expect(_bouton('Copier'), findsOneWidget);
    expect(_bouton('Imprimer'), findsOneWidget);
    await _attendre(t, tours: 5);
    expect(find.byKey(const Key('mra-code')), findsOneWidget, reason: 'le code reste visible tant que l’utilisateur ne l’a pas fermé');
    await _toucher(t, _bouton('Fermer'));
    expect(find.byKey(const Key('mra-code')), findsNothing);
    expect(find.byKey(const Key('mra-code-non-lu')), findsNothing, reason: 'fermé par l’utilisateur : lu');
    await finir(t);
  });

  testWidgets('POSTE : l’écran rafraîchi pendant l’émission, le code ordinaire s’affiche quand même', (t) async {
    lenteur = Duration.zero;
    final client = await demarrer(t);
    await _monter(t, () => EcranMraAppareils(source: SourceMraClient(client), intervalle: const Duration(hours: 1)));
    await _attendre(t, tours: 10);
    await emettreEnRafraichissant(t, 'Appairer un poste', 'Poste caisse');
    expect(find.byKey(const Key('mra-code')), findsOneWidget);
    expect(find.byKey(const Key('mra-cle')), findsNothing);
    await _toucher(t, _bouton('Fermer'));
    await finir(t);
  });

  testWidgets('fenêtre fermée SANS avoir été lue (fermée par autre chose que l’utilisateur) : l’écran propose de RÉÉMETTRE un code, jamais de réafficher l’ancien', (t) async {
    lenteur = Duration.zero;
    final client = await demarrer(t);
    await _monter(t, () => EcranMraAppareils(source: SourceMraClient(client), intervalle: const Duration(hours: 1)));
    await _attendre(t, tours: 10);
    await emettreEnRafraichissant(t, 'Appairer un poste', 'Poste labo');
    final premier = t.widget<SelectableText>(find.byKey(const Key('mra-code'))).data;
    // La fenêtre est retirée sans geste de l'utilisateur (comme une modale qui en ferme une autre) : le code n'a pas été lu.
    Navigator.of(t.element(find.byKey(const Key('mra-code'))), rootNavigator: true).pop();
    await t.pump();
    await t.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('mra-code-non-lu')), findsOneWidget, reason: 'le code non lu ne se réaffiche pas : l’écran propose d’en réémettre un');
    expect(find.text(premier!), findsNothing, reason: 'jamais l’ancien code');
    await _toucher(t, _bouton('Réémettre un code'));
    await _attendre(t, tours: 20);
    final second = t.widget<SelectableText>(find.byKey(const Key('mra-code'))).data;
    expect(second, isNot(premier), reason: 'un NOUVEAU code');
    await _toucher(t, _bouton('Fermer'));
    await _attendre(t, tours: 5);
    final etat = await t.runAsync(() => ClientMere(base: client.base, secretAdmin: _admin).etat());
    expect(etat!.codes.where((c) => c.etiquette == 'Poste labo' && !c.annule), hasLength(1), reason: 'l’ancien code est annulé (il reste au registre), un seul sert');
    await finir(t);
  });

  testWidgets('REPRISE d’un poste : l’écran rafraîchi pendant l’émission (mère lente), le code de reprise s’affiche quand même', (t) async {
    final emission = Completer<CodeReprise>();
    final source = _RepriseLente(emission);
    await _monter(t, () => EcranReprisePoste(source: source));
    await t.pump(const Duration(milliseconds: 300));
    await _toucher(t, find.byKey(const Key('rep:generer:poste-ancien')));
    await _toucher(t, find.byKey(const Key('rep:confirmer')));
    _actualisations.value++;
    await t.pump();
    emission.complete(const CodeReprise(code: 'REPR2345', validiteSecondes: 900));
    await t.pump();
    await t.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('rep:code')), findsOneWidget, reason: 'le code de reprise est affiché même si l’écran a été rafraîchi pendant l’émission');
    await _toucher(t, find.byKey(const Key('rep:fermer')));
    expect(find.byKey(const Key('rep:code')), findsNothing);
  });
}

class _RepriseLente implements SourceReprise {
  _RepriseLente(this.emission);
  final Completer<CodeReprise> emission;
  @override
  Future<List<Appareil>> appareils() async => [Appareil(uuid: 'poste-ancien', etiquette: 'Ancien poste', role: 'fileul', etat: 'actif', dernierContact: null, derniereSeq: 0, deriveMs: 0)];
  @override
  Future<CodeReprise> emettre({required String uuid, required String etiquette}) => emission.future;
}
