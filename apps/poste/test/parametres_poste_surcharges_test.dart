// LES VALEURS PROPRES D'UN POSTE FILEUL (Direction, 01/12/2026) : le délai de verrou d'un poste ordinaire, celui d'un poste de secours et l'imprimante de caisse se règlent pour la CLINIQUE
// sur la mère ; un fileul peut poser, pour LUI SEUL, une valeur propre qui prime, rangée dans ses paramètres persistants (jamais dans le magasin, jamais synchronisée). Posée, lue partout
// (verrou de session, écran des sessions, ticket de caisse), retirée ; absente sur la mère ; refus nommés ; journalisée.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/core/config_poste.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/core/parametres_poste.dart';
import 'package:sigh_poste/core/service_installation.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/donnees/mecef_poste.dart';
import 'package:sigh_poste/donnees/surcharges_poste.dart';
import 'package:sigh_poste/donnees/verrou_secours_poste.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/main.dart';

import 'aide_polices.dart';
import 'm14_aide.dart';

const ecran = DonneesNavigation.ecranParametresFileul;

Magasin jeu() => Magasin.depuisDossier(Magasin.collectionsDuJeu);

/// Une empreinte des versions de paramètres de la CLINIQUE : une valeur propre ne doit jamais y laisser de trace.
String empreinteClinique(Magasin m) => jsonEncode(m.collection(parCollectionParametres).toutesAvecSupprimees);

Future<void> ouvrirEn(WidgetTester t, Magasin m, String id, {required ModePoste mode, String role = 'admin'}) async {
  t.view.physicalSize = const Size(1600, 2400);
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

  test('le délai ordinaire semé vaut 15 minutes, celui de secours 5 (valeurs de la clinique, inchangées)', () {
    expect(definitionDeParametre(cleDelaiVerrouOrdinaire)?.defaut, 15);
    expect(delaiVerrouOrdinaireDefautMin, 15);
    expect(delaiVerrouSecoursDefautMin, 5);
    final m = jeu();
    final vs = VerrouSecoursPoste(m, auteur: () => 'Essai', role: 'admin', horloge: () => aujourdhui);
    expect(vs.delaiOrdinaireClinique(), 15);
    expect(vs.delaiOrdinaire(), 15, reason: 'sans valeur propre, le poste suit la clinique');
  });

  test('posée, lue partout, retirée : délais et imprimante ; la clinique et le magasin restent intacts ; journalisé', () async {
    final m = jeu();
    final stockage = StockageMemoire();
    await ServiceInstallation.de(m).attacher(stockage, const ParametresPoste(uuidPoste: 'u', rejoint: true));
    final avantClinique = empreinteClinique(m);
    final sp = SurchargesPoste(m, role: 'admin');
    final vs = VerrouSecoursPoste(m, auteur: () => 'Essai', role: 'admin', horloge: () => aujourdhui);

    expect((await sp.poser(cleDelaiVerrouOrdinaire, 30))['ok'], isTrue);
    expect((await sp.poser(cleDelaiVerrouSecours, '9'))['ok'], isTrue);
    expect((await sp.poser(cleImprimanteLargeurPapier, 58))['ok'], isTrue);
    expect((await sp.poser(cleImprimanteIntegree, false))['ok'], isTrue);
    expect((await sp.poser(cleImprimanteModele, '  Imprimante d’essai  '))['ok'], isTrue);

    // Lue partout : le verrou (ordinaire et secours), le ticket.
    expect(vs.delaiOrdinaire(), 30);
    expect(vs.delaiOrdinaireClinique(), 15);
    expect(vs.delaiPoste(), 30);
    expect(vs.delaiSecours(), 9);
    expect(vs.delaiSecoursClinique(), 5);
    // Le verrou de la session ouverte : la politique annonce 15 min, le poste applique sa valeur propre ; poste de secours : son délai propre.
    expect(vs.delaiApplique(const Duration(minutes: 15)), const Duration(minutes: 30));
    await ServiceInstallation.de(m).designerPosteDeSecours(true);
    expect(vs.delaiApplique(const Duration(minutes: 15)), const Duration(minutes: 9));
    expect(vs.delaiPoste(), 9);
    await ServiceInstallation.de(m).designerPosteDeSecours(false);
    final imp = imprimanteCaisseDuPoste(m, aujourdhui);
    expect(imp.largeurMm, 58);
    expect(imp.integree, isFalse);
    expect(imp.modele, 'Imprimante d’essai');
    expect(imprimanteCaisseDeLaClinique(m, aujourdhui).largeurMm, imprimanteLargeurDefautMm, reason: 'la clinique garde sa valeur');

    // Jamais synchronisée : rien dans les versions de la clinique ; la valeur vit dans les paramètres persistants du poste.
    expect(empreinteClinique(m), avantClinique);
    final lu = (await stockage.lire())!;
    expect(lu.surcharges[cleDelaiVerrouOrdinaire], 30);
    expect(lu.surcharges[cleDelaiVerrouSecours], 9);
    for (final nom in m.nomsCollections.toList()) {
      if (nom == 'audit') continue;
      expect(jsonEncode(m.collection(nom).toutesAvecSupprimees).contains('Imprimante d’essai'), isFalse, reason: 'la valeur propre n’entre dans aucune collection synchronisée ($nom)');
    }
    // RG-12.
    expect(m.collection('audit').toutes.where((a) => a['action'] == 'Réglage propre à ce poste'), hasLength(5));

    // Retirée : le poste suit de nouveau la clinique.
    expect((await sp.retirer(cleDelaiVerrouOrdinaire))['ok'], isTrue);
    expect((await sp.retirer(cleImprimanteLargeurPapier))['ok'], isTrue);
    expect(vs.delaiOrdinaire(), 15);
    expect(vs.delaiApplique(const Duration(minutes: 15)), const Duration(minutes: 15));
    expect(imprimanteCaisseDuPoste(m, aujourdhui).largeurMm, imprimanteLargeurDefautMm);
    expect((await stockage.lire())!.surcharges.containsKey(cleDelaiVerrouOrdinaire), isFalse);
    expect(m.collection('audit').toutes.where((a) => a['action'] == 'Réglage propre à ce poste retiré'), hasLength(2));
  });

  test('sur la MÈRE : une valeur propre ne s’applique pas et ne se pose pas (refus nommé)', () async {
    final m = jeu();
    final s = ServiceInstallation.de(m);
    await s.poserSurchargePoste(cleDelaiVerrouSecours, 9);
    s.posteMere = true;
    final vs = VerrouSecoursPoste(m, auteur: () => 'Essai', role: 'admin', horloge: () => aujourdhui);
    expect(SurchargesPoste.valeur(m, cleDelaiVerrouSecours), isNull);
    expect(vs.delaiSecours(), 5);
    final sp = SurchargesPoste(m, role: 'admin');
    expect(sp.peut(cleDelaiVerrouSecours), isFalse);
    final r = await sp.poser(cleDelaiVerrouOrdinaire, 20);
    expect((r['ok'], r['code']), (false, 'SURCHARGE_SUR_MERE'));
    expect(r['motif'], isNotEmpty);
    expect(r['geste'], isNotEmpty);
  });

  test('refus nommés : profil sans le geste, valeur hors bornes, réglage hors liste', () async {
    final m = jeu();
    final g = DroitsGestes(fiches: m.collection('rbac').actives);
    expect(g.peut('infirmier', gesteReglageVerrouSecours) || g.peut('infirmier', gesteSystemeAdministrer), isFalse);
    final r1 = await SurchargesPoste(m, role: 'infirmier').poser(cleDelaiVerrouSecours, 9);
    expect(r1['code'], 'SURCHARGE_RESERVEE');
    final sp = SurchargesPoste(m, role: 'admin');
    expect((await sp.poser(cleDelaiVerrouSecours, 0))['code'], 'SURCHARGE_INVALIDE');
    expect((await sp.poser(cleImprimanteLargeurPapier, 300))['code'], 'SURCHARGE_INVALIDE');
    expect((await sp.poser(cleImprimanteModele, '   '))['code'], 'SURCHARGE_INVALIDE');
    expect((await sp.poser('fiscal.ccibMontant', 1))['code'], 'SURCHARGE_CLE_INCONNUE');
    expect(ServiceInstallation.de(m).surchargesPoste, isEmpty);
  });

  test('le fichier des paramètres du poste garde les valeurs propres et l’affichage (aller-retour JSON, fichier chiffré)', () async {
    final dossier = Directory.systemTemp.createTempSync('sigh-surcharges-');
    addTearDown(() => dossier.deleteSync(recursive: true));
    final f = StockageFichier('${dossier.path}/poste.json', cle: List<int>.generate(32, (i) => i));
    await f.ecrire(const ParametresPoste(uuidPoste: 'u', surcharges: {cleDelaiVerrouSecours: 7, cleImprimanteIntegree: false}, zoom: 1.25, theme: 'contraste'));
    final lu = (await f.lire())!;
    expect(lu.surcharges, {cleDelaiVerrouSecours: 7, cleImprimanteIntegree: false});
    expect((lu.zoom, lu.theme), (1.25, 'contraste'));
    // Un fichier d'avant (sans ces champs) se lit : aucune valeur propre, 90 % (taille par défaut, Direction, 08/12/2026), contraste renforcé (le thème d’un poste neuf).
    final ancien = ParametresPoste.depuisJson({'uuid_poste': 'u', 'mode': 'fileul'});
    expect((ancien.surcharges, ancien.zoom, ancien.theme), (const <String, Object?>{}, 0.9, 'contraste'));
  });

  group('écran « Paramètres de ce poste »', () {
    casM14('administrateur d’un fileul : la valeur de la clinique se lit, la valeur propre se pose puis se retire ; l’écran des sessions dit le délai effectif', (t) async {
      final m = jeu();
      await t.runAsync(() => ServiceInstallation.de(m).attacher(StockageMemoire(), const ParametresPoste(uuidPoste: 'u', rejoint: true, adresseMere: 'http://192.0.2.10:8787')));
      await ouvrirEn(t, m, ecran, mode: ModePoste.fileul);
      expect(find.byKey(const Key('parametres-poste:propres')), findsOneWidget);
      expect(find.text('Clinique : 5 min'), findsOneWidget);
      expect(find.text('Clinique : 15 min'), findsOneWidget);
      expect(find.byKey(const Key('propre:$cleDelaiVerrouOrdinaire:retirer')), findsNothing, reason: 'rien à retirer');
      await toucherM14(t, find.byKey(const Key('propre:$cleDelaiVerrouOrdinaire:poser')));
      await saisir(t, 'valeur', '25');
      await t.tap(find.byKey(const Key('propre:enregistrer')));
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await t.pump(const Duration(milliseconds: 400));
      expect(SurchargesPoste.valeur(m, cleDelaiVerrouOrdinaire), 25);
      expect(find.text('Ce poste : 25 min (valeur propre)'), findsOneWidget);
      expect(find.textContaining('verrou de la session à 25 min'), findsOneWidget, reason: 'la carte « Ce poste » lit la valeur effective');

      // Une valeur hors bornes : refus NOMMÉ, rien n'est posé.
      await toucherM14(t, find.byKey(const Key('propre:$cleDelaiVerrouSecours:poser')));
      await saisir(t, 'valeur', '500');
      await t.tap(find.byKey(const Key('propre:enregistrer')));
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await t.pump(const Duration(milliseconds: 400));
      expect(SurchargesPoste.valeur(m, cleDelaiVerrouSecours), isNull);
      expect(find.textContaining('SURCHARGE_INVALIDE'), findsWidgets);
      await t.tap(find.widgetWithText(BoutonSigh, 'Annuler').last);
      await t.pump(const Duration(milliseconds: 400));

      // L'écran des sessions : la clinique dans la vignette, le délai effectif pour « Ce poste ».
      await ouvrirEn(t, m, 'm14-sessions', mode: ModePoste.fileul);
      // L'indicateur « Délai de verrouillage » a quitté les Sessions (Direction, 01/12/2026) : la valeur propre du poste se lit à « Paramètres de ce poste ».
      expect(find.textContaining('ce poste : 25 min (valeur propre)'), findsNothing);
      expect(find.textContaining('Poste ordinaire : verrou à 25 min (valeur propre à ce poste)'), findsOneWidget);

      // Retirée.
      await ouvrirEn(t, m, ecran, mode: ModePoste.fileul);
      await toucherM14(t, find.byKey(const Key('propre:$cleDelaiVerrouOrdinaire:retirer')));
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await t.pump(const Duration(milliseconds: 400));
      expect(SurchargesPoste.valeur(m, cleDelaiVerrouOrdinaire), isNull);
      expect(find.text('Ce poste : suit la clinique'), findsNWidgets(SurchargesPoste.reglages.length));
      expect(m.collection('audit').toutes.where((a) => '${a['action']}'.startsWith('Réglage propre à ce poste')), hasLength(2));
    });

    casM14('profil sans le geste : les valeurs se lisent, les commandes sont ABSENTES', (t) async {
      final m = jeu();
      await ouvrirEn(t, m, ecran, mode: ModePoste.fileul, role: 'infirmier');
      expect(find.byKey(const Key('parametres-poste:propres')), findsOneWidget);
      for (final r in SurchargesPoste.reglages) {
        expect(find.byKey(Key('propre:${r.cle}:clinique')), findsOneWidget);
        expect(find.byKey(Key('propre:${r.cle}:poser')), findsNothing, reason: r.cle);
      }
    });

    casM14('nom du poste et adresse de la mère restent EN LECTURE sur un fileul (aucun champ de saisie)', (t) async {
      final m = jeu();
      await t.runAsync(() => ServiceInstallation.de(m).attacher(
          StockageMemoire(), const ParametresPoste(uuidPoste: 'u', rejoint: true, adresseMere: 'http://192.0.2.10:8787', nomPoste: 'Caisse 2')));
      await ouvrirEn(t, m, ecran, mode: ModePoste.fileul);
      for (final k in ['poste', 'liaison']) {
        expect(find.descendant(of: find.byKey(Key('parametres-poste:$k')), matching: find.byType(EditableText)), findsNothing, reason: k);
      }
      expect(find.text('Caisse 2'), findsOneWidget);
      expect(find.text('http://192.0.2.10:8787'), findsOneWidget);
    });
  });
}
