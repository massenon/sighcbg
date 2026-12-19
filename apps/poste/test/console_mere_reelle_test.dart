// ESSAI PILOTÉ DU 24/11/2026 : la console « Appareils et appairage » disait « non disponible » à tous ses compteurs alors que le service de la mère écoutait sur le port 9000.
// Ces essais montent le VRAI écran sur la VRAIE source (`SourceMraClient` + `ClientMere`) branchée sur la VRAIE mère (`packages/sync_dart`), après la remise périodique de
// « Mon service » que le poste mère fait toutes les 10 secondes (cette remise prenait le verrou de la mère sous lui-même : la mère ne répondait plus à rien).
// Un refus du service, ou son silence, se NOMME (code, motif, geste) au lieu d'un « non disponible » muet.
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:sigh_domaine/sigh_domaine.dart' show Droit;
import 'package:sigh_poste/core/theme.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/mere/client_mere.dart';
import 'package:sigh_poste/modules/mere/mra_source.dart';
import 'package:sigh_poste/modules/mere/mra_supervision.dart';
import 'package:sigh_poste/shell/contexte_ecran.dart';
import 'package:sigh_poste/sync/service_mon_service_mere.dart' show envoyerVersMereLocale;
import 'package:sigh_sync/sigh_sync.dart' show ConfigMere, Mere;

const _admin = 'secret-admin-essai-pilote-24-11';

Future<void> _monter(WidgetTester t, Widget ecran) async {
  t.view.physicalSize = const Size(3200, 1600);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  await t.pumpWidget(MaterialApp(
      theme: ThemeSigh.clair(),
      home: Scaffold(
          body: ContexteEcran(
              ecranId: 'mere-appareils',
              role: 'admin',
              droit: const Droit(voir: true, editer: true, annuler: false),
              magasin: Magasin(const {}, 'POSTE'),
              aller: (_) {},
              child: SingleChildScrollView(child: ecran)))));
}

/// Laisse les échanges réseau RÉELS aboutir (hors du temps simulé du test), puis redessine.
Future<void> _attendre(WidgetTester t, {int tours = 30}) async {
  for (var i = 0; i < tours; i++) {
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await t.pump(const Duration(milliseconds: 100));
  }
}

String _kpi(WidgetTester t, String libelle) => t.widget<KpiSigh>(find.byWidgetPredicate((w) => w is KpiSigh && w.libelle == libelle)).valeur;

void main() {
  late Mere mere;
  late HttpServer relais;

  // Le banc de widgets remplace le client HTTP par un faux (réponses 400) : ces essais parlent au VRAI service.
  setUp(() => HttpOverrides.global = null);

  Future<void> demarrer(WidgetTester t) async {
    await t.runAsync(() async {
      relais = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      unawaited(relais.forEach((req) async {
        await req.drain<void>();
        req.response.headers.contentType = ContentType.json;
        req.response.write('{"ok":true}');
        await req.response.close();
      }));
      mere = await Mere.creer(ConfigMere(port: 0, dbChemin: ':memory:', admin: _admin, relais: 'http://127.0.0.1:${relais.port}', secretRelais: 'secret-relais'));
      await mere.demarrer();
      // La remise de « Mon service » du poste mère (toutes les 10 s en production) : AVANT le correctif, elle pendait le verrou de la mère pour toujours.
      try {
        await envoyerVersMereLocale(port: mere.portEcoute, admin: _admin)({});
      } catch (_) {/* sans réponse avant le correctif : la suite le montre */}
    });
    addTearDown(() => t.runAsync(() async {
          await mere.arreter();
          await relais.close(force: true);
        }));
  }

  testWidgets('la VRAIE console lit l’état de la VRAIE mère après la remise de « Mon service », et émet un code de poste et de mobile', (t) async {
    await demarrer(t);
    final h = http.Client();
    final client = ClientMere(base: Uri.parse('http://127.0.0.1:${mere.portEcoute}'), secretAdmin: _admin, delaiReponse: const Duration(seconds: 3), client: h);
    final source = SourceMraClient(client);
    await _monter(t, EcranMraAppareils(source: source, intervalle: const Duration(hours: 1)));
    await _attendre(t);
    expect(_kpi(t, 'Appareils actifs'), '0', reason: 'la mère répond : zéro appareil, pas « non disponible »');
    expect(_kpi(t, 'Postes fileuls'), '0');
    expect(_kpi(t, 'Mobiles'), '0');
    expect(_kpi(t, 'Codes en attente'), '0');
    expect(find.byWidgetPredicate((w) => w is KpiSigh && w.libelle == 'Horloge à vérifier'), findsNothing, reason: 'compteur retiré (Direction, 24/11/2026)');
    expect(find.textContaining('Le service de la mère ne répond pas'), findsNothing);

    // Émission d'un code de poste puis de mobile par la même sorte de source que l'écran (un client neuf : celui de l'écran vit dans le temps simulé du banc).
    await t.runAsync(() async {
      final emission = SourceMraClient(ClientMere(base: client.base, secretAdmin: _admin, delaiReponse: const Duration(seconds: 5), delaiEcriture: const Duration(seconds: 5)));
      final p = await emission.codeAppareilEmis('Poste accueil');
      expect(p.code, hasLength(8));
      final m = await emission.codeMobileEmis('Téléphone accueil', profil: 'reception');
      expect(m.code, hasLength(8));
      expect(m.cle, isNotEmpty);
    });
    await t.tap(find.widgetWithText(BoutonSigh, 'Actualiser'));
    await _attendre(t);
    expect(_kpi(t, 'Codes en attente'), '2');
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 20)); // le délai d'inactivité des connexions HTTP court dans le temps simulé
    h.close();
  });

  testWidgets('un secret d’administration refusé se NOMME (code, motif, geste) au lieu d’un « non disponible » muet', (t) async {
    await demarrer(t);
    final client = ClientMere(base: Uri.parse('http://127.0.0.1:${mere.portEcoute}'), secretAdmin: 'mauvais-secret', delaiReponse: const Duration(seconds: 3));
    await _monter(t, EcranMraAppareils(source: SourceMraClient(client), intervalle: const Duration(hours: 1)));
    await _attendre(t);
    expect(_kpi(t, 'Appareils actifs'), 'non disponible');
    expect(find.textContaining('admin_requis'), findsWidgets);
    expect(find.textContaining('SIGH_ADMIN'), findsWidgets, reason: 'le geste de correction est dit');
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 20)); // le délai d'inactivité des connexions HTTP court dans le temps simulé
  });

  testWidgets('une mère qui accepte la connexion sans répondre se NOMME « mere_sans_reponse » (délai borné)', (t) async {
    late ServerSocket muet;
    final ouvertes = <Socket>[];
    await t.runAsync(() async {
      muet = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      muet.listen(ouvertes.add);
    });
    addTearDown(() => t.runAsync(() async {
          for (final s in ouvertes) {
            s.destroy();
          }
          await muet.close();
        }));
    final client = ClientMere(base: Uri.parse('http://127.0.0.1:${muet.port}'), secretAdmin: _admin, delaiReponse: const Duration(seconds: 1));
    await _monter(t, EcranMraAppareils(source: SourceMraClient(client), intervalle: const Duration(hours: 1)));
    await _attendre(t, tours: 25);
    expect(_kpi(t, 'Appareils actifs'), 'non disponible');
    expect(find.textContaining('mere_sans_reponse'), findsWidgets);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 20)); // le délai d'inactivité des connexions HTTP court dans le temps simulé
  });
}
