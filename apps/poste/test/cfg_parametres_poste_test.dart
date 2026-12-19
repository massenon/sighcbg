// `cfg-parametres-poste` — « Paramètres de ce poste » (Direction, 01/12/2026) : l'écran minimaliste d'un poste FILEUL. Ouvert à tout profil connecté (son compte), les commandes du poste
// suivent leur geste (absentes sans lui), la liaison avec la mère se LIT ; sur la mère, l'écran est retiré de la navigation.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/core/config_poste.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/core/parametres_poste.dart';
import 'package:sigh_poste/core/service_installation.dart';
import 'package:sigh_poste/donnees/base_portable_poste.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/donnees/maj_poste.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/main.dart';

import 'aide_polices.dart';
import 'm14_aide.dart';

const ecran = DonneesNavigation.ecranParametresFileul;

Magasin jeu() => Magasin.depuisDossier(Magasin.collectionsDuJeu);

Future<void> ouvrirEn(WidgetTester t, Magasin m, String id, {required ModePoste mode, String role = 'admin'}) async {
  t.view.physicalSize = const Size(1600, 1500);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  await t.pumpWidget(SighPoste(key: UniqueKey(), donnees: donneesNav, config: ConfigPoste(mode: mode, role: role), ecranInitial: id, magasin: m, horloge: () => aujourdhui));
  for (var i = 0; i < 4; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  setUpAll(chargerPolices);
  tearDown(ToastsSigh.viderPourTests);

  test('rangé dans « Configuration Clinique », juste après « Ce poste » ; ouvert à tout profil (droits de la page « Paramètres système »)', () {
    final nav = donneesNav.aChaud(jeu());
    final r = nav.manifeste.rangeeDe(ecran)!;
    expect(r.ecrans.indexOf(ecran), r.ecrans.indexOf('cfg-poste') + 1);
    for (final role in ['admin', 'da', 'medecin', 'infirmier', 'reception', 'caissier', 'comptable', 'stock', 'aide_soignant']) {
      expect(nav.matrice.peutVoir(role, ecran), isTrue, reason: role);
    }
    expect(nav.titreDeclare(ecran), 'Paramètres de ce poste');
  });

  casM14('fileul, profil clinique : son compte et la lecture du poste ; les commandes réservées (poste de secours, export) sont ABSENTES', (t) async {
    final m = jeu();
    final g = DroitsGestes(fiches: m.collection('rbac').actives);
    expect(g.peut('infirmier', gesteReglageVerrouSecours), isFalse);
    expect(g.peut('infirmier', gesteBaseExporter) || g.peut('infirmier', gesteBaseImporter) || g.peut('infirmier', gesteLancerMiseAJour), isFalse);
    await ouvrirEn(t, m, ecran, mode: ModePoste.fileul, role: 'infirmier');
    expect(find.byKey(const Key('parametres-poste')), findsOneWidget);
    for (final k in ['compte', 'poste', 'liaison', 'impression']) {
      expect(find.byKey(Key('parametres-poste:$k')), findsOneWidget, reason: k);
    }
    expect(find.byKey(const Key('parametres-poste:mot-de-passe')), findsOneWidget, reason: 'tout agent change son mot de passe');
    expect(find.byKey(const Key('parametres-poste:secours')), findsNothing, reason: 'commande absente, pas grisée');
    expect(find.byKey(const Key('parametres-poste:base')), findsNothing, reason: 'export et mise à jour : geste réservé');
    expect(find.textContaining('Poste fileul, non rattaché'), findsOneWidget);
    // « Changer mon mot de passe » ouvre l'écran d'accès existant (aucun écran dupliqué).
    await toucherM14(t, find.byKey(const Key('parametres-poste:mot-de-passe')));
    await t.pump(const Duration(milliseconds: 500));
    expect(find.byKey(const Key('acces:actuel')), findsOneWidget, reason: 'l’écran d’accès du mot de passe (actuel, nouveau, confirmation)');
  });

  casM14('fileul rattaché, administrateur : la liaison se lit, la désignation de poste de secours se règle (donnée locale, journalisée), l’export est offert', (t) async {
    final m = jeu();
    final g = DroitsGestes(fiches: m.collection('rbac').actives);
    expect(g.peut('admin', gesteReglageVerrouSecours), isTrue);
    await t.runAsync(() => ServiceInstallation.de(m).attacher(
        StockageMemoire(), const ParametresPoste(uuidPoste: 'u', rejoint: true, adresseMere: 'http://192.0.2.10:8787', relais: 'https://relais.invalid', nomPoste: 'Caisse 2')));
    await ouvrirEn(t, m, ecran, mode: ModePoste.fileul, role: 'admin');
    expect(find.text('Poste fileul, rattaché à la mère'), findsOneWidget);
    expect(find.text('http://192.0.2.10:8787'), findsOneWidget);
    expect(find.text('https://relais.invalid'), findsOneWidget);
    expect(find.text('Caisse 2'), findsOneWidget);
    expect(find.textContaining('Réglé sur la mère'), findsNothing, reason: 'cet écran règle ce qui est local : il n’est pas en lecture seule sur un fileul rattaché');
    expect(ServiceInstallation.de(m).posteDeSecours, isFalse);
    await toucherM14(t, find.byKey(const Key('parametres-poste:secours')));
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await t.pump(const Duration(milliseconds: 300));
    expect(ServiceInstallation.de(m).posteDeSecours, isTrue);
    expect(ServiceInstallation.de(m).parametres?.posteSecours, isTrue, reason: 'rangé dans les paramètres persistants de CE poste');
    expect(m.collection('audit').toutes.any((a) => a['action'] == 'Poste de secours'), isTrue, reason: 'RG-12');
    if (g.peut('admin', gesteBaseExporter) || g.peut('admin', gesteBaseImporter) || g.peut('admin', gesteLancerMiseAJour)) {
      expect(find.byKey(const Key('parametres-poste:base')), findsOneWidget, reason: 'le panneau « Export, import et mise à jour » existant, réutilisé');
    }
  });

  casM14('fileul attribué, profil sans geste réservé : « Préparer la mise à jour » est ATTEIGNABLE ici, seule (Direction, 08/12/2026) ; export et import restent absents', (t) async {
    final m = jeu();
    final g = DroitsGestes(fiches: m.collection('rbac').actives);
    expect(g.peut('infirmier', gesteBaseExporter) || g.peut('infirmier', gesteBaseImporter) || g.peut('infirmier', gesteLancerMiseAJour), isFalse);
    final tmp = Directory.systemTemp.createTempSync('sigh-param-maj-');
    addTearDown(() => tmp.deleteSync(recursive: true));
    final base = ServiceBasePortable(magasin: m, dossierDonnees: tmp.path, role: () => 'fileul', cleClinique: () async => List<int>.filled(32, 7), peut: (_) => false)..installer();
    ServiceMiseAJour(
            magasin: m, dossierDonnees: tmp.path, base: base, role: () => 'fileul', peut: (_) => false, versionCourante: '0.1.0', compteSession: () => 'U-INF', utilisateurAttribue: () => 'U-INF')
        .installer();
    await ouvrirEn(t, m, ecran, mode: ModePoste.fileul, role: 'infirmier');
    expect(find.byKey(const Key('parametres-poste:base')), findsNothing, reason: 'le panneau d’export et d’import reste réservé');
    expect(find.byKey(const Key('parametres-poste:preparer-maj')), findsOneWidget);
    expect(find.byKey(const Key('maj:preparer')), findsOneWidget);
    for (final k in ['base:exporter', 'base:importer', 'maj:lever']) {
      expect(find.byKey(Key(k)), findsNothing, reason: k);
    }
  });

  casM14('mère : l’écran est retiré de la navigation (absent du hub de la configuration) ; un fileul l’y trouve', (t) async {
    final m = jeu();
    await ouvrirEn(t, m, 'hub-cfg', mode: ModePoste.fileul, role: 'admin');
    expect(find.byKey(const Key('hub-carte:$ecran')), findsOneWidget);
    await ouvrirEn(t, m, 'hub-cfg', mode: ModePoste.mere, role: 'admin');
    expect(find.byKey(const Key('hub-carte:$ecran')), findsNothing);
    expect(find.byKey(const Key('hub-carte:cfg-poste')), findsOneWidget, reason: 'la mère garde l’écran complet');
    await ouvrirEn(t, m, ecran, mode: ModePoste.mere, role: 'admin');
    expect(find.byKey(const Key('parametres-poste')), findsNothing);
  });
}
