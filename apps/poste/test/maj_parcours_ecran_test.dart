// L'écran « Mise à jour du logiciel » (carte posée sur cfg-base-portable) et l'écran de démarrage de la migration explicite (Direction, 23/11/2026, BG 1 à BG 16) : un seul droit,
// commandes ABSENTES sans lui, refus nommés dits à l'écran, la migration ne se lance que sur confirmation et copie récente.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/donnees/base_portable_poste.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/donnees/maj_parcours_poste.dart';
import 'package:sigh_poste/donnees/maj_poste.dart';
import 'package:sigh_poste/donnees/persistance.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/modules/cfg/cfg_base_portable.dart';
import 'package:sigh_poste/modules/cfg/cfg_parcours_maj.dart';
import 'package:sigh_poste/shell/contexte_ecran.dart';

import 'aide_polices.dart';

final cle = List<int>.generate(32, (i) => (i * 17 + 3) % 256);

void main() {
  setUpAll(chargerPolices);
  late Directory tmp;
  setUp(() => tmp = Directory.systemTemp.createTempSync('sigh-ecran-maj-'));
  tearDown(() {
    try {
      tmp.deleteSync(recursive: true);
    } on FileSystemException {
      // Windows : verrou résiduel.
    }
  });

  Future<Magasin> installer(String role) async {
    final m = Magasin({'patients': [{'id': 'P1', 'statut': 'actif', 'nom': 'NOMSECRET'}]}, 'POSTE');
    await m.brancherPersistance(PersistanceMemoire(), delai: Duration.zero);
    bool peut(String g) => DroitsGestes(fiches: m.collection('rbac').actives).peut(role, g);
    final base = ServiceBasePortable(magasin: m, dossierDonnees: tmp.path, role: () => 'fileul', cleClinique: () async => cle, peut: peut)..installer();
    final prep = ServiceMiseAJour(magasin: m, dossierDonnees: tmp.path, base: base, role: () => 'fileul', peut: peut, versionCourante: '0.1.0')..installer();
    ParcoursMiseAJour(magasin: m, dossierDonnees: tmp.path, base: base, prep: prep, role: () => 'fileul', peut: peut, ageMaxHeures: () => 24, retourArriereMinutes: () => 30, arretMaxMinutes: () => 45)..installer();
    return m;
  }

  Future<void> monter(WidgetTester t, Magasin m, String role) async {
    t.view.physicalSize = const Size(1500, 3200);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    await t.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SingleChildScrollView(
                child: ContexteEcran(
                    ecranId: 'cfg-base-portable',
                    role: role,
                    droit: const Droit(voir: true, editer: true, annuler: true),
                    magasin: m,
                    utilisateur: 'U-ESSAI',
                    aller: (_) {},
                    child: const CarteParcoursMaj())))));
    await t.pump(const Duration(milliseconds: 100));
  }

  Future<void> attendre(WidgetTester t, Finder jusqua) async {
    for (var i = 0; i < 160; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
      await t.pump(const Duration(milliseconds: 20));
      if (jusqua.evaluate().isNotEmpty) return;
    }
  }

  testWidgets('administrateur : les étapes, l’indication de fenêtre, les boutons ; copie puis export : les deux étapes passent à « fait », le journal les liste', (t) async {
    final m = await installer('admin');
    await monter(t, m, 'admin');
    expect(find.byKey(const Key('maj2:fenetre')), findsOneWidget);
    expect(find.byKey(const Key('maj2:arret')), findsOneWidget);
    expect(find.textContaining('Arrêt prévu : au plus 45 minutes ; fenêtre conseillée : la nuit'), findsOneWidget);
    expect(find.textContaining('la nuit'), findsWidgets);
    for (final k in ['maj2:copie', 'maj2:export', 'maj2:retour', 'maj2:cle']) {
      expect(find.byKey(Key(k)), findsOneWidget, reason: k);
    }
    expect(t.widget<Text>(find.byKey(const Key('maj2:etape:copie'))).data, contains('COPIE_ABSENTE'));
    await t.tap(find.byKey(const Key('maj2:copie')));
    await attendre(t, find.byKey(const Key('maj2:ok')));
    await t.tap(find.byKey(const Key('maj2:export')));
    await attendre(t, find.textContaining('Export fait'));
    expect(t.widget<Text>(find.byKey(const Key('maj2:etape:copie'))).data, contains('fait'));
    expect(t.widget<Text>(find.byKey(const Key('maj2:etape:export'))).data, contains('fait'));
    expect(find.byKey(const Key('maj2:journal-vide')), findsNothing);
    expect(find.textContaining('export · fait'), findsOneWidget);
  });

  testWidgets('sans `lancer_mise_a_jour` : l’état se lit, les commandes sont ABSENTES (jamais grisées) et la raison est dite', (t) async {
    final m = await installer('caissier');
    await monter(t, m, 'caissier');
    for (final k in ['maj2:copie', 'maj2:export', 'maj2:retour', 'maj2:cle', 'maj2:basculer']) {
      expect(find.byKey(Key(k)), findsNothing, reason: k);
    }
    expect(find.byKey(const Key('maj2:sans-droit')), findsOneWidget);
    expect(find.byKey(const Key('maj2:formats')), findsOneWidget);
  });

  testWidgets('retour arrière : restaurer dans un dossier neuf ; la bascule exige un motif (refus nommé)', (t) async {
    final m = await installer('admin');
    await monter(t, m, 'admin');
    await t.tap(find.byKey(const Key('maj2:export')));
    await attendre(t, find.textContaining('Export fait'));
    await t.tap(find.byKey(const Key('maj2:retour')));
    await attendre(t, find.byKey(const Key('maj2:retour-fait')));
    expect(find.byKey(const Key('maj2:retour-fait')), findsOneWidget);
    await t.ensureVisible(find.byKey(const Key('maj2:basculer')));
    await t.enterText(find.byKey(const Key('maj2:motif')), 'court');
    await t.tap(find.byKey(const Key('maj2:basculer')));
    await attendre(t, find.byKey(const Key('maj2:erreur')));
    expect(find.textContaining('MOTIF_OBLIGATOIRE'), findsOneWidget);
  });

  group('écran de démarrage : la migration ne se lance jamais seule', () {
    PersistanceMemoire ancienne() => PersistanceMemoire({
          'patients': [
            {'id': 'P1', 'nom': 'X', 'telephone': null}
          ],
        })
          ..meta = {'schema': 1, 'formeConstantes': Magasin.formeConstantes};

    Future<void> ecran(WidgetTester t, MigrationExplicite mig) async {
      t.view.physicalSize = const Size(1200, 1600);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      await t.pumpWidget(EcranMigrationDemarrage(migration: mig, refus: refusMigrationALancer(1, 2), secretAttendu: 'secret-de-test-assez-long', dossierMagasin: '${tmp.path}/magasin'));
      await t.pump(const Duration(milliseconds: 100));
    }

    testWidgets('sans copie : COPIE_ABSENTE dite, le bouton de migration est inerte ; avec le bon secret, la copie se fait, puis la migration', (t) async {
      // Un VRAI dossier de magasin : la copie est faite fichier par fichier puis relue par une persistance neuve.
      final p = PersistanceFichiers('${tmp.path}/magasin');
      await t.runAsync(() async {
        await p.ecrire('patients', [
          {'id': 'P1', 'nom': 'X', 'telephone': null}
        ]);
        await p.ecrireMeta({'schema': 1, 'formeConstantes': Magasin.formeConstantes});
      });
      DateTime maintenant = DateTime(2026, 11, 23, 22);
      final mig = MigrationExplicite(persistance: p, dossierDonnees: tmp.path, ageMaxHeures: () => 24, copieEstExport: false, chaine: chaineAvecM002(), horloge: () => maintenant);
      await ecran(t, mig);
      expect(find.textContaining('MIGRATION_A_LANCER'), findsOneWidget);
      expect(find.byKey(const Key('migration:arret')), findsOneWidget);
      expect(find.textContaining('Arrêt prévu : au plus ${majArretMaxDefaut} minutes ; fenêtre conseillée : la nuit'), findsOneWidget);
      expect(find.byKey(const Key('migration:avant:COPIE_ABSENTE')), findsOneWidget);
      expect(t.widget<ElevatedButton>(find.byKey(const Key('migration:lancer'))).onPressed, isNull);
      expect(t.widget<ElevatedButton>(find.byKey(const Key('migration:copie'))).onPressed, isNull, reason: 'sans le secret, rien ne part');
      await t.enterText(find.byKey(const Key('migration:secret')), 'secret-de-test-assez-long');
      await t.pump();
      PreuvesPoste(tmp.path).poser('export', maintenant, verifiee: true, detail: 'sigh-maj-x.sghx');
      await t.tap(find.byKey(const Key('migration:copie')));
      await attendre(t, find.byKey(const Key('migration:message')));
      expect(PreuvesPoste(tmp.path).preuve('sauvegarde')?.verifiee, isTrue);
      expect((await t.runAsync(p.lireMeta))!['schema'], 1, reason: 'la copie ne migre rien');
      expect(Directory('${tmp.path}/maj/copies').listSync(), hasLength(1));
      maintenant = maintenant.add(const Duration(minutes: 1));
      await t.pumpWidget(const SizedBox());
      await ecran(t, mig);
      await t.enterText(find.byKey(const Key('migration:secret')), 'secret-de-test-assez-long');
      await t.pump();
      expect(find.byKey(const Key('migration:pret')), findsOneWidget);
      await t.tap(find.byKey(const Key('migration:lancer')));
      await attendre(t, find.byKey(const Key('migration:fini')));
      expect(find.byKey(const Key('migration:fini')), findsOneWidget);
      expect((await t.runAsync(p.lireMeta))!['schema'], 2);
    });

    testWidgets('un mauvais secret ne lance rien', (t) async {
      final p = ancienne();
      final mig = MigrationExplicite(persistance: p, dossierDonnees: tmp.path, ageMaxHeures: () => 24, copieEstExport: false, chaine: chaineAvecM002(), horloge: () => DateTime(2026, 11, 23, 22));
      PreuvesPoste(tmp.path)
        ..poser('export', DateTime(2026, 11, 23, 22), verifiee: true)
        ..poser('sauvegarde', DateTime(2026, 11, 23, 22), verifiee: true);
      await ecran(t, mig);
      await t.enterText(find.byKey(const Key('migration:secret')), 'pas-le-bon');
      await t.pump();
      expect(t.widget<ElevatedButton>(find.byKey(const Key('migration:lancer'))).onPressed, isNull);
      expect(p.meta['schema'], 1);
    });
  });
}
