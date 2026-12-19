// ESSAI DE PARCOURS (g) : ÉCRAN « PLAGES DE NUMÉROS ET BAUX DE STOCK » (Direction, 25/11/2026). Deux postes fileuls RÉELS (`packages/sync_dart`) s'appairent à la VRAIE mère,
// demandent chacun une plage de numéros de dossier et un bail de stock ; l'écran `mere-plages-baux`, sur la VRAIE source de la mère, montre ces données réelles par poste.
// RG-03 (stock jamais négatif) reste intact : la mère n'accorde jamais plus que le disponible hors baux, un poste ne vend jamais plus que son quota local (refus nommé).
// DÉFAUT CORRIGÉ au passage : le refus `bail_insuffisant` du poste n'avait pas de geste. Sans relais ni PHP.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http_;
import 'package:sigh_domaine/sigh_domaine.dart' show Droit;
import 'package:sigh_poste/core/theme.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/mere/client_mere.dart';
import 'package:sigh_poste/modules/mere/mra_exploitation.dart';
import 'package:sigh_poste/modules/mere/mra_source.dart';
import 'package:sigh_poste/shell/contexte_ecran.dart';
import 'package:sigh_sync/sigh_sync.dart' show ConfigFileul, ConfigMere, Fileul, Mere;

import 'outils_parcours.dart';

const _admin = 'secret-admin-parcours-plages-25-11';

Future<void> _attendre(WidgetTester t, {int tours = 30}) async {
  for (var i = 0; i < tours; i++) {
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await t.pump(const Duration(milliseconds: 100));
  }
}

String _kpi(WidgetTester t, String libelle) => t.widget<KpiSigh>(find.byWidgetPredicate((w) => w is KpiSigh && w.libelle == libelle)).valeur;

void main() {
  testWidgets('deux postes appairés : plages disjointes et baux par poste, lus par l’écran sur la vraie mère ; RG-03 intact (accordé ≤ disponible, quota local jamais dépassé, refus nommé)', (t) async {
    HttpOverrides.global = null;
    late Mere mere;
    late Directory dossier;
    late Fileul accueil, pharmacie;
    late (int, int) plageA, plageP;
    late Map<String, Object?> bailP, bailA, bailA2, venteTrop;
    await t.runAsync(() async {
      dossier = Directory.systemTemp.createTempSync('parcours-plages-');
      mere = await Mere.creer(ConfigMere(port: 0, dbChemin: '${dossier.path}${Platform.pathSeparator}mere.db', admin: _admin, dossierSauvegardes: '${dossier.path}${Platform.pathSeparator}s'));
      await mere.demarrer();
      final base = 'http://127.0.0.1:${mere.portEcoute}';
      Future<Map<String, Object?>> chez(String m, String p, [Object? c]) => appelerHttp(m, '$base$p', entetes: {'x-admin': _admin}, corps: c);
      expect((await chez('POST', '/admin/stock', {'article': 'ART-PARA', 'qte': 40}))['statut'], 'acceptee');
      Future<Fileul> appairer(String nom) async {
        final c = await chez('POST', '/admin/code', {'etiquette': nom, 'role': 'fileul'});
        final f = Fileul(ConfigFileul(port: 0, mere: base, dbChemin: ':memory:', nom: nom, delaiMereMs: 8000));
        final (st, j) = await f.commande('POST /appairer', {'code': c['code']}, const {});
        expect(st, 200, reason: '$j');
        return f;
      }

      accueil = await appairer('Accueil parcours');
      pharmacie = await appairer('Pharmacie parcours');
      (int, int) plage(Object? j) => (((j as Map)['debut'] as num).toInt(), (j['fin'] as num).toInt());
      plageA = plage((await accueil.commande('POST /plage', {'nom': 'patients', 'taille': 50, 'annee': 2026}, const {})).$2);
      plageP = plage((await pharmacie.commande('POST /plage', {'nom': 'patients', 'taille': 30, 'annee': 2026}, const {})).$2);
      bailP = ((await pharmacie.commande('POST /bail', {'article': 'ART-PARA', 'qte': 15}, const {})).$2! as Map).cast<String, Object?>();
      bailA = ((await accueil.commande('POST /bail', {'article': 'ART-PARA', 'qte': 100}, const {})).$2! as Map).cast<String, Object?>();
      bailA2 = ((await accueil.commande('POST /bail', {'article': 'ART-PARA', 'qte': 5}, const {})).$2! as Map).cast<String, Object?>();
      venteTrop = pharmacie.ecrire({'type': 'sortie', 'collection': 'stock', 'fiche': 'ART-PARA', 'champs': {'qte': 16}, 'bail': true});
    });
    addTearDown(() => t.runAsync(() async {
          await mere.arreter();
          try {
            dossier.deleteSync(recursive: true);
          } catch (_) {}
        }));
    // Plages disjointes, numéros jamais réutilisés.
    expect(plageA.$2 - plageA.$1 + 1, 50);
    expect(plageP.$2 - plageP.$1 + 1, 30);
    expect(plageA.$2 < plageP.$1 || plageP.$2 < plageA.$1, isTrue, reason: 'plages disjointes : $plageA / $plageP');
    // RG-03 : jamais plus que le disponible (40 - 15 = 25), puis plus rien.
    expect(bailP['accorde'], 15);
    expect(bailA['accorde'], 25, reason: 'RG-03 : jamais plus que le disponible hors baux');
    expect(bailA2['accorde'] ?? 0, 0, reason: 'plus rien à accorder : $bailA2');
    expect(venteTrop['refus'], 'bail_insuffisant', reason: 'le poste ne vend jamais plus que son quota local');
    expect(venteTrop['motif'], isNotNull);
    expect(venteTrop['geste'], isNotNull, reason: 'un refus nomme son geste');

    final h = http_.Client();
    final client = ClientMere(base: Uri.parse('http://127.0.0.1:${mere.portEcoute}'), secretAdmin: _admin, delaiReponse: const Duration(seconds: 8), client: h);
    t.view.physicalSize = const Size(3000, 2000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    await t.pumpWidget(MaterialApp(
        theme: ThemeSigh.clair(),
        home: Scaffold(
            body: ContexteEcran(
                ecranId: 'mere-plages-baux',
                role: 'admin',
                droit: const Droit(voir: true, editer: true, annuler: true),
                magasin: Magasin(const {}, 'POSTE'),
                aller: (_) {},
                child: SingleChildScrollView(child: EcranMraPlagesBaux(source: SourceMraClient(client), intervalle: const Duration(hours: 1)))))));
    await _attendre(t, tours: 20);
    expect(_kpi(t, 'Plages actives'), '2');
    expect(_kpi(t, 'Baux ouverts'), '2');
    expect(find.text('Accueil parcours'), findsWidgets);
    expect(find.text('Pharmacie parcours'), findsWidgets);
    expect(find.text('${plageA.$1} à ${plageA.$2} (50 numéros), 2026'), findsOneWidget, reason: 'la plage réelle de l’accueil');
    expect(find.text('${plageP.$1} à ${plageP.$2} (30 numéros), 2026'), findsOneWidget);
    expect(find.text('Dossiers patients'), findsNWidgets(2));
    expect(find.text('ART-PARA'), findsNWidgets(2), reason: 'un bail par poste');
    // « Disponible hors baux » : 40 en stock, 40 réservés, jamais négatif.
    final pb = await t.runAsync(() => SourceMraClient(ClientMere(base: client.base, secretAdmin: _admin)).plagesEtBaux());
    for (final b in pb!.baux) {
      expect(b.stock, 40);
      expect(b.disponible, 0, reason: 'RG-03 : stock hors baux jamais négatif');
    }
    expect(pb.baux.fold<num>(0, (s, b) => s + b.restant), 40, reason: 'aucun double comptage');
    expect(find.textContaining('Allouer une plage'), findsOneWidget, reason: 'geste absent de la console, dit');
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 20));
    h.close();
  });
}
