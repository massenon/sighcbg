// ESSAI DE PARCOURS (d) : TEST DU RELAIS WEB (Direction, 25/11/2026). L'écran « Relais en ligne » (`mere-relais`) et son bouton « Tester la liaison », branchés sur la VRAIE
// mère (`packages/sync_dart`) et le VRAI relais Laravel (`php -S`, base SQLite jetable), derrière un mandataire qu'on coupe (Internet tombé). Cas : relais joignable, injoignable,
// secret faux, alerte de silence ; puis l'activation de la mère : mère déjà active, remplacement de la mère. Chaque refus est nommé (code, motif, geste) ; aucun secret en clair.
// DÉFAUT TROUVÉ ET CORRIGÉ par cet essai : « Tester la liaison » répondait toujours « Le test de liaison n'est pas proposé par le service de la mère » (la source réelle ne le
// branchait pas), « Dernier battement » restait « non disponible », et un secret refusé par le relais remontait « mere_requise » sans motif ni geste.
// Ignoré, avec sa raison, quand PHP ou `apps/web/vendor` manquent.
@Timeout(Duration(minutes: 6))
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http_;
import 'package:sigh_domaine/sigh_domaine.dart' show Droit;
import 'package:sigh_poste/core/parametres_poste.dart';
import 'package:sigh_poste/core/theme.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/mere/activation.dart';
import 'package:sigh_poste/mere/client_mere.dart';
import 'package:sigh_poste/modules/mere/mrb_relais.dart';
import 'package:sigh_poste/modules/mere/mrb_source.dart';
import 'package:sigh_poste/shell/contexte_ecran.dart';
import 'package:sigh_sync/sigh_sync.dart' show ConfigMere, Mere;

import 'outils_parcours.dart';

const _admin = 'secret-admin-parcours-relais-25-11';
const _secretMere = 'secret-mere-parcours-relais-0123456789ab';
const _cleClinique = 'CLE-DE-CLINIQUE-PARCOURS-RELAIS-0123';

Future<void> _attendre(WidgetTester t, {int tours = 30}) async {
  for (var i = 0; i < tours; i++) {
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await t.pump(const Duration(milliseconds: 100));
  }
}

String _kpi(WidgetTester t, String libelle) => t.widget<KpiSigh>(find.byWidgetPredicate((w) => w is KpiSigh && w.libelle == libelle)).valeur;
String? _indice(WidgetTester t, String libelle) => t.widget<KpiSigh>(find.byWidgetPredicate((w) => w is KpiSigh && w.libelle == libelle)).indice;

void main() {
  final raison = RelaisPhp.indisponible();
  RelaisPhp? relais;
  final dossiers = <Directory>[];
  setUp(() => HttpOverrides.global = null);

  setUpAll(() async {
    if (raison != null) return;
    relais = await RelaisPhp.lancer(secretMere: _secretMere, seuilBattementMs: 4000);
  });
  tearDownAll(() async {
    await relais?.arreter();
    for (final d in dossiers) {
      try {
        d.deleteSync(recursive: true);
      } catch (_) {}
    }
  });

  Directory dossier(String nom) {
    final d = Directory.systemTemp.createTempSync('parcours-relais-$nom-');
    dossiers.add(d);
    return d;
  }

  Future<Mere> lancerMere(String versRelais, {String secret = _secretMere}) async {
    final d = dossier('mere');
    final m = await Mere.creer(ConfigMere(
        port: 0, dbChemin: '${d.path}${Platform.pathSeparator}mere.db', admin: _admin, relais: versRelais, secretRelais: secret, dossierSauvegardes: '${d.path}${Platform.pathSeparator}s'));
    await m.demarrer();
    return m;
  }

  /// L'écran « Relais en ligne » seul, sur la VRAIE source de la mère (celle que `ecransPortes` pose sur un poste mère).
  Future<http_.Client> monter(WidgetTester t, Mere m) async {
    final h = http_.Client();
    mrbSourceInjectee = MrbSourceClient(ClientMere(
        base: Uri.parse('http://127.0.0.1:${m.portEcoute}'), secretAdmin: _admin, delaiReponse: const Duration(seconds: 8), delaiEcriture: const Duration(seconds: 15), client: h));
    mrbIntervalle = const Duration(hours: 1);
    addTearDown(() => mrbSourceInjectee = null);
    t.view.physicalSize = const Size(1600, 1400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    await t.pumpWidget(MaterialApp(
        theme: ThemeSigh.clair(),
        home: Scaffold(
            body: SingleChildScrollView(
                child: ContexteEcran(
                    ecranId: 'mere-relais',
                    role: 'admin',
                    droit: const Droit(voir: true, editer: true, annuler: true),
                    magasin: Magasin(const {}, 'POSTE'),
                    aller: (_) {},
                    child: const EcranRelais())))));
    await _attendre(t, tours: 30);
    return h;
  }

  Future<void> finir(WidgetTester t, http_.Client h) async {
    ToastsSigh.viderPourTests();
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 20));
    h.close();
  }

  Future<void> tester(WidgetTester t) async {
    ToastsSigh.viderPourTests();
    await t.tap(find.widgetWithText(BoutonSigh, 'Tester la liaison'));
    await t.pump();
    // Jusqu'au toast du résultat (réussite ou refus), sans laisser filer le temps simulé au-delà de sa durée d'affichage.
    bool resultat() =>
        find.text('La liaison avec le relais fonctionne.').evaluate().isNotEmpty || find.textContaining('Refusé : ').evaluate().isNotEmpty || find.textContaining('Non disponible : ').evaluate().isNotEmpty;
    for (var i = 0; i < 300 && !resultat(); i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await t.pump(const Duration(milliseconds: 10));
    }
  }

  group('relais réel', skip: raison, () {
    testWidgets('JOIGNABLE puis INJOIGNABLE puis SILENCE : « Tester la liaison » réussit, puis se refuse nommément (relais_injoignable, geste) ; l’alerte de silence est dite ; le retour du relais se voit', (t) async {
      HttpOverrides.global = null;
      late Mandataire internet;
      late Mere mere;
      await t.runAsync(() async {
        internet = await Mandataire.lancer(relais!.url);
        mere = await lancerMere(internet.url);
        // Le pont bat et relève : on attend un échange réussi (un état, jamais un délai supposé).
        await attendreEtat(() => mere.pont.dernierEchangeRelaisMs > 0, 'premier échange de la mère avec le relais');
      });
      addTearDown(() => t.runAsync(() async {
            await mere.arreter();
            await internet.arreter();
          }));
      final h = await monter(t, mere);
      expect(_kpi(t, 'Liaison'), 'OK', reason: [for (final w in t.widgetList<Text>(find.byType(Text))) w.data].join(' | '));
      expect(_kpi(t, 'Dernier battement'), isNot('non disponible'), reason: 'la mère publie son dernier échange réussi');
      await tester(t);
      expect(find.text('La liaison avec le relais fonctionne.'), findsOneWidget);
      expect(find.textContaining('n’est pas proposé'), findsNothing, reason: 'le test est branché sur le service réel');

      // Internet tombe : le test se refuse en le NOMMANT.
      internet.coupe = true;
      await tester(t);
      expect(find.textContaining('relais_injoignable'), findsOneWidget);
      expect(find.textContaining('Geste : Vérifier la connexion et l’adresse du relais'), findsOneWidget, reason: 'le geste de correction est dit');

      // SILENCE : la liaison que lit la barre supérieure nomme l'échec en cours (code, motif) et garde la dernière réussite datée. L'ALERTE « Aucun échange réussi depuis N min »
      // (au-delà de 5 min) n'est pas reproduite ici : la mère n'a pas d'horloge injectable et son battement réécrit la date du dernier échange toutes les 300 ms (limite dite au guide).
      // L'alerte de silence côté relais (mère silencieuse) est éprouvée par le remplacement de la mère ci-dessous.
      final liaison = await t.runAsync(() async {
        Map<String, Object?> l = const {};
        await attendreEtat(() async {
          l = await appelerHttp('GET', 'http://127.0.0.1:${mere.portEcoute}/admin/synchro/liaison', entetes: {'x-admin': _admin});
          return l['echec'] is Map;
        }, 'l’échec du relais nommé à la liaison');
        return l;
      });
      expect((liaison!['echec'] as Map)['code'], anyOf('relais_injoignable', 'relais_ne_repond_pas'));
      expect((liaison['echec'] as Map)['motif'], isNotEmpty);
      expect(liaison['dernierEchange'], isA<int>(), reason: 'la dernière réussite reste datée');

      // Le relais revient : le test réussit de nouveau.
      internet.coupe = false;
      await tester(t);
      expect(find.text('La liaison avec le relais fonctionne.'), findsOneWidget);
      sansSecretEnClair('${relais!.journal}', [_secretMere, _admin], 'journal du relais');
      await finir(t, h);
    });

    testWidgets('SECRET FAUX : la mère porte un secret que le relais refuse ; « Tester la liaison » le NOMME (secret_invalide, motif, geste RELAIS_SECRET_MERE), sans afficher le secret', (t) async {
      HttpOverrides.global = null;
      late Mere mere;
      const faux = 'secret-faux-parcours-relais-zzzzzzzzzz';
      await t.runAsync(() async => mere = await lancerMere(relais!.url, secret: faux));
      addTearDown(() => t.runAsync(mere.arreter));
      final h = await monter(t, mere);
      await tester(t);
      expect(find.textContaining('secret_invalide'), findsOneWidget);
      expect(find.textContaining('Le relais refuse le secret de la mère'), findsOneWidget);
      expect(find.textContaining('RELAIS_SECRET_MERE'), findsOneWidget, reason: 'le geste');
      expect(find.textContaining(faux), findsNothing, reason: 'le secret ne s’affiche jamais');
      await finir(t, h);
    });

    test('ACTIVATION : secret faux et relais injoignable nommés ; MÈRE DÉJÀ ACTIVE refusée (nom de la mère active) ; silencieuse, REMPLACEMENT avec le nom exact ; audit au relais', () async {
      (ActivationMere, ServiceMereLocal) poste(String nom) {
        final d = dossier(nom);
        final service = ServiceMereLocal(ConfigMere(port: 0, dbChemin: '${d.path}${Platform.pathSeparator}mere.db', admin: _admin, dossierSauvegardes: '${d.path}${Platform.pathSeparator}s'));
        return (
          ActivationMere(
              stockage: StockageMemoire(),
              service: service,
              relaisPour: (r, s) => RelaisMereHttp(base: Uri.parse(r), secretMere: s, client: http_.Client()),
              adressesLocales: () async => const []),
          service
        );
      }

      Future<ActivationRefusee> refus(Future<void> f) async {
        try {
          await f;
        } on ActivationRefusee catch (e) {
          return e;
        }
        fail('un refus nommé était attendu');
      }

      final (a, sa) = poste('a');
      addTearDown(sa.arreter);
      final faux = await refus(a.activer(relais: relais!.url, secretMere: 'secret-faux-de-la-mere-0000000000', cleClinique: _cleClinique, nomPoste: 'Serveur A'));
      expect((faux.code, faux.motif.isNotEmpty), ('secret_invalide', true));
      expect(faux.toString(), isNot(contains('secret-faux')), reason: 'le secret ne paraît jamais dans le refus');
      final muet = await refus(a.activer(relais: 'http://127.0.0.1:9', secretMere: _secretMere, cleClinique: _cleClinique, nomPoste: 'Serveur A'));
      expect(muet.code, 'relais_injoignable', reason: 'la modale propose alors de reporter l’activation');
      expect(sa.enMarche, isFalse);
      await a.activer(relais: relais!.url, secretMere: _secretMere, cleClinique: _cleClinique, nomPoste: 'Serveur A');
      expect(sa.enMarche, isTrue);
      await attendreEtat(() => sa.mere!.pont.dernierEchangeRelaisMs > 0, 'la mère A bat');

      final (b, sb) = poste('b');
      addTearDown(sb.arreter);
      ActivationRefusee? deja;
      await attendreEtat(() async {
        deja = await refus(b.activer(relais: relais!.url, secretMere: _secretMere, cleClinique: _cleClinique, nomPoste: 'Serveur B'));
        return deja!.code == 'mere_deja_active' && !deja!.remplacementPossible;
      }, 'le relais voit la mère A vivante');
      expect(deja!.etiquetteActuelle, 'Serveur A');
      expect(deja!.motif, isNotEmpty);
      // A s'arrête (poste réinstallé) : après le délai de silence, le remplacement est offert, avec le nom exact.
      await sa.arreter();
      await attendreEtat(() async => (await refus(b.activer(relais: relais!.url, secretMere: _secretMere, cleClinique: _cleClinique, nomPoste: 'Serveur B'))).remplacementPossible,
          'la mère A est silencieuse : remplaçable', secondes: 90);
      final mauvais = await refus(b.activer(relais: relais!.url, secretMere: _secretMere, cleClinique: _cleClinique, nomPoste: 'Serveur B', remplacer: true, confirmation: 'Autre nom'));
      expect(mauvais.code, 'confirmation_remplacement_invalide');
      await b.activer(relais: relais!.url, secretMere: _secretMere, cleClinique: _cleClinique, nomPoste: 'Serveur B', remplacer: true, confirmation: 'Serveur A');
      expect(sb.enMarche, isTrue);
      // Le pont de la mère de remplacement parle au relais : le test de liaison réussit.
      await attendreEtat(() => sb.mere!.pont.dernierEchangeRelaisMs > 0, 'la mère B bat');
      final test = MrbSourceClient(ClientMere(base: Uri.parse('http://127.0.0.1:${sb.mere!.portEcoute}'), secretAdmin: _admin, delaiEcriture: const Duration(seconds: 15)));
      await test.testerLiaison();
      final audit = relais!.lireBase('SELECT action, detail FROM relais_audit ORDER BY id');
      expect(audit, contains('mere_remplacee | Serveur A → Serveur B'));
      expect(audit, contains('mere_remplacement_refuse | confirmation_invalide'));
      sansSecretEnClair(audit, [_secretMere, _cleClinique, _admin], 'audit du relais');
      sansSecretEnClair('${relais!.journal}', [_secretMere, _cleClinique], 'journal du relais');
      await b.desactiver(secretMere: _secretMere);
    });
  });
}
