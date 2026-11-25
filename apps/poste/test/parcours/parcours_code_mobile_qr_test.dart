// ESSAI DE PARCOURS (e) : AFFICHAGE DU CODE D'APPAIRAGE D'UN MOBILE, AVEC QR (Direction, 25/11/2026 : défaut 5 de l'essai piloté, « QR code de la clé de la clinique AFFICHÉ à
// l'émission du code d'un mobile »). La VRAIE console « Appareils et appairage » sur la VRAIE mère, avec le VRAI relais Laravel : la fenêtre du code (code, clé, Copier,
// Imprimer, QR), puis l'appairage du téléphone par le moteur mobile réel (`Mobile` de `packages/sync_dart`, celui que `apps/mobile` embarque ; l'essai de l'application
// mobile elle-même est `apps/mobile/test/parcours_appairage_mobile_test.dart`). Le QR est en cours chez `tr-t69` : son essai est IGNORÉ tant que la fenêtre dit encore
// « QR de la clé : non disponible » (lecture du source), et s'exécute de lui-même dès que le QR est livré. Ignoré, avec sa raison, sans PHP ou `apps/web/vendor`.
@Timeout(Duration(minutes: 5))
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
import 'package:sigh_poste/kit/qr_code.dart' show CleLisible;
import 'package:sigh_poste/mere/client_mere.dart';
import 'package:sigh_poste/modules/mere/mra_source.dart';
import 'package:sigh_poste/modules/mere/mra_supervision.dart';
import 'package:sigh_poste/shell/contexte_ecran.dart';
import 'package:sigh_sync/sigh_sync.dart' show ConfigMere, ConfigMobile, Mere, Mobile;

import 'outils_parcours.dart';

const _admin = 'secret-admin-parcours-mobile-25-11';
const _secretMere = 'secret-mere-parcours-mobile-0123456789ab';

/// Le QR n'est pas encore livré (agent `tr-t69`) tant que la fenêtre du code porte ce texte : l'essai du QR s'ignore en le disant, et revit seul quand le texte disparaît.
final String? _qrEnCours = File('lib/modules/mere/mra_supervision.dart').readAsStringSync().contains(r'QR de la clé : $nonDisponible') ? 'QR en cours (tr-t69) : la fenêtre dit encore « QR de la clé : non disponible »' : null;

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

  late Mere mere;
  late http_.Client h;

  /// La vraie mère, la vraie console montée ; « Appairer un mobile » > nom > « Générer le code ».
  Future<void> emettre(WidgetTester t, String nom) async {
    HttpOverrides.global = null;
    await t.runAsync(() async {
      final d = Directory.systemTemp.createTempSync('parcours-mobile-');
      dossiers.add(d);
      mere = await Mere.creer(ConfigMere(
          port: 0, dbChemin: '${d.path}${Platform.pathSeparator}mere.db', admin: _admin, relais: relais!.url, secretRelais: _secretMere, dossierSauvegardes: '${d.path}${Platform.pathSeparator}s'));
      await mere.demarrer();
    });
    addTearDown(() => t.runAsync(mere.arreter));
    h = http_.Client();
    final client = ClientMere(base: Uri.parse('http://127.0.0.1:${mere.portEcoute}'), secretAdmin: _admin, delaiReponse: const Duration(seconds: 8), delaiEcriture: const Duration(seconds: 15), client: h);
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
                child: SingleChildScrollView(child: EcranMraAppareils(source: SourceMraClient(client), intervalle: const Duration(hours: 1)))))));
    await _attendre(t, tours: 10);
    await _toucher(t, find.widgetWithText(BoutonSigh, 'Appairer un mobile'));
    await t.enterText(find.descendant(of: find.byKey(const Key('kit:champ:etiquette')), matching: find.byType(TextField)), nom);
    await _toucher(t, find.widgetWithText(BoutonSigh, 'Générer le code'));
    for (var i = 0; i < 100 && find.byKey(const Key('mra-code')).evaluate().isEmpty; i++) {
      await _attendre(t, tours: 1);
    }
  }

  Future<void> finir(WidgetTester t) async {
    ToastsSigh.viderPourTests();
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 20));
    h.close();
  }

  group('relais réel', skip: raison, () {
    testWidgets('la fenêtre du code d’un mobile montre le code, la clé de la clinique, Copier et Imprimer ; le téléphone (moteur mobile réel) s’appaire par le relais ; la ligne « Mobiles » suit ; refus nommés', (t) async {
      await emettre(t, 'Téléphone accueil parcours');
      expect(find.byKey(const Key('mra-code')), findsOneWidget, reason: 'la fenêtre du code est affichée');
      expect(find.byKey(const Key('mra-cle')), findsOneWidget);
      expect(find.byKey(const Key('mra-copier')), findsOneWidget);
      expect(find.byKey(const Key('mra-imprimer')), findsOneWidget);
      expect(find.byKey(const Key('mra-hors-batiment')), findsNothing, reason: 'la clé d’un poste hors du bâtiment ne concerne pas un téléphone');
      final code = t.widget<SelectableText>(find.byKey(const Key('mra-code'))).data!;
      final cle = t.widget<CleLisible>(find.byKey(const Key('mra-cle'))).cle;
      expect(code, hasLength(8));
      expect(base64.decode(cle), hasLength(32), reason: 'la clé de la clinique (256 bits) à saisir sur le téléphone');
      await _toucher(t, find.widgetWithText(BoutonSigh, 'Fermer'));

      late Mobile tel;
      late (int, Object?) mauvaiseCle, reemploi;
      await t.runAsync(() async {
        // Une clé mal recopiée : refus NOMMÉ, le code n'est pas consommé.
        final distrait = Mobile(ConfigMobile(port: 0, relais: relais!.url, dbChemin: ':memory:'));
        final faux = base64.encode(List<int>.filled(32, 7));
        mauvaiseCle = await distrait.commande('POST /appairer', {'code': 'ZZZZ9999', 'cle': faux}, const {});
        tel = Mobile(ConfigMobile(port: 0, relais: relais!.url, dbChemin: ':memory:'));
        final (st, j) = await tel.commande('POST /appairer', {'code': code, 'cle': cle}, const {});
        expect(st, 200, reason: '$j');
        await attendreEtat(() async {
          final etat = await appelerHttp('GET', 'http://127.0.0.1:${mere.portEcoute}/admin/etat', entetes: {'x-admin': _admin});
          return (etat['appareils'] as List).any((a) => (a as Map)['uuid'] == tel.uuid);
        }, 'la mère relève le téléphone par le relais', tour: tel.cycle);
        reemploi = await Mobile(ConfigMobile(port: 0, relais: relais!.url, dbChemin: ':memory:')).commande('POST /appairer', {'code': code, 'cle': cle}, const {});
      });
      expect(mauvaiseCle.$1, greaterThanOrEqualTo(400));
      expect((mauvaiseCle.$2 as Map)['code'], isNotNull, reason: 'refus nommé : ${mauvaiseCle.$2}');
      expect(reemploi.$1, greaterThanOrEqualTo(400), reason: 'un code ne sert qu’une fois');
      expect((reemploi.$2 as Map)['code'], isNotNull);

      await _toucher(t, find.widgetWithText(BoutonSigh, 'Actualiser'));
      await _attendre(t, tours: 20);
      expect(_kpi(t, 'Mobiles'), '1');
      expect(find.text('Téléphone accueil parcours'), findsWidgets, reason: 'la ligne du tableau d’appairage');
      sansSecretEnClair('${relais!.journal}', [cle, code, _secretMere], 'journal du relais');
      final journal = await t.runAsync(() => appelerHttp('GET', 'http://127.0.0.1:${mere.portEcoute}/admin/appairage/journal', entetes: {'x-admin': _admin}));
      sansSecretEnClair(jsonEncode(journal), [cle, code], 'journal d’appairage de la mère');
      await finir(t);
    });

    testWidgets('le QR de la clé de la clinique est AFFICHÉ à l’émission du code d’un mobile (défaut 5 de l’essai piloté), à côté du code et de la clé en texte', (t) async {
      await emettre(t, 'Téléphone QR parcours');
      expect(find.byKey(const Key('mra-code')), findsOneWidget);
      expect(find.textContaining('QR de la clé : non disponible'), findsNothing, reason: 'le QR est livré : la mention « non disponible » a disparu');
      final qr = find.byWidgetPredicate((w) => w.runtimeType.toString().toLowerCase().contains('qr'));
      expect(qr, findsWidgets, reason: 'un widget de QR est dessiné dans la fenêtre du code');
      expect(find.byKey(const Key('mra-cle')), findsOneWidget, reason: 'la clé reste lisible en texte (saisie à la main)');
      await _toucher(t, find.widgetWithText(BoutonSigh, 'Fermer'));
      await finir(t);
    }, skip: _qrEnCours != null);
  });
}
