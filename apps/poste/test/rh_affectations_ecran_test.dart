import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/core/config_poste.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/donnees/affectations_poste.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/main.dart';

import 'aide_polices.dart';

/// « Affectation de poste » (module RH, lot 3, Direction, 24/11/2026) : rangée « Affectations et carrière » du ruban RH, droits dérivés du « Personnel », commandes absentes sans les gestes
/// réservés, registre, organigramme des postes, état vide utile, onglet « Affectations » de la fiche du personnel.
/// Captures (sur demande) : `SIGH_CAPTURES=1 flutter test test/rh_affectations_ecran_test.dart` écrit dans docs/modifications/captures-direction-2026-11-24.
final donnees = DonneesNavigation.depuisDossier();
final auj = DateTime(2026, 11, 24, 10);
final bool _captures = Platform.environment['SIGH_CAPTURES'] != null;
const _sortie = '../../docs/modifications/captures-direction-2026-11-24';

/// Le jeu livré (Baguidi), avec les affectations que la migration n° 3 aurait reprises du dossier.
Magasin magasin({bool reprise = true}) {
  final m = Magasin.depuisDossier([...Magasin.collectionsDuJeu], 'assets/donnees/jeu')..horloge = (() => auj);
  // Le jeu livre ses affectations de démonstration depuis le lot 4 (24/11/2026) : on part d'un registre vide, puis la reprise du dossier s'il le faut.
  m.collection(colAffectations).remplacerContenu(const []);
  if (reprise) {
    final r = repriseAffectations(personnel: m.collection('personnel').toutes, postes: m.collection('postes').toutes);
    m.collection(colAffectations).remplacerContenu(r.fiches);
  }
  return m;
}

Future<void> monter(WidgetTester t, Magasin m, {String role = 'da', String ecran = 'm10-affectations'}) async {
  t.view.physicalSize = const Size(1440, 1000);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  await t.pumpWidget(RepaintBoundary(
      key: const Key('cap'),
      child: SighPoste(key: UniqueKey(), donnees: donnees, config: ConfigPoste(mode: ModePoste.fileul, role: role), ecranInitial: ecran, magasin: m, horloge: () => auj)));
  await attendre(t);
}

Future<void> attendre(WidgetTester t) async {
  for (var i = 0; i < 6; i++) {
    await t.pump(const Duration(milliseconds: 150));
  }
}

Future<void> capturer(WidgetTester t, String nom) async {
  if (!_captures) return;
  await t.runAsync(() async {
    final RenderRepaintBoundary b = t.renderObject(find.byKey(const Key('cap')));
    final ui.Image img = await b.toImage(pixelRatio: 1.0);
    final d = await img.toByteData(format: ui.ImageByteFormat.png);
    Directory(_sortie).createSync(recursive: true);
    File('$_sortie/$nom.png').writeAsBytesSync(d!.buffer.asUint8List());
  });
}

Finder onglet(String t) => find.descendant(of: find.byKey(const Key('kit:onglets-barre')), matching: find.textContaining(t));

void cas(String nom, Future<void> Function(WidgetTester) corps) => testWidgets(nom, (t) async {
      await corps(t);
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 10));
    });

void main() {
  setUpAll(chargerPolices);
  tearDown(ToastsSigh.viderPourTests);

  test('écart voulu (24/11/2026) : « Affectation de poste » dans une rangée « Affectations et carrière » du ruban RH, droits de lecture du « Personnel »', () {
    final e = donnees.manifeste.ecran(DonneesNavigation.ecranAffectations)!;
    expect(e.domaine, DonneesNavigation.domaineRubanRh);
    expect(e.module, 'M10');
    // ADAPTÉ (décision de la Direction du 08/12/2026, nuit, « RH en 5 », `planRubans`) : l'écran est rangé au méga-menu « Personnel & carrière ».
    const megaMenu = 'Personnel & carrière';
    expect(e.moduleLabel, megaMenu);
    expect(e.label, 'Affectation de poste');
    expect(donnees.manifeste.rangeeDe(e.id)!.label, megaMenu);
    final roles = donnees.matrice.rolesBruts.map((r) => '${r['id']}');
    for (final r in roles) {
      expect(donnees.matrice.peutVoir(r, e.id), donnees.matrice.peutVoir(r, 'm10-personnel'), reason: r);
      final rh = donnees.manifeste.ruban(donnees.matrice, r, estMere: false).where((d) => d.nom == 'RH').expand((d) => d.rangees).where((g) => g.label == megaMenu && g.ecrans.any((x) => x.id == e.id));
      expect(rh.isNotEmpty, donnees.matrice.peutVoir(r, 'm10-personnel'), reason: 'ruban RH, rôle $r');
    }
    // Idempotent : le manifeste adapté une seconde fois ne double pas la rangée.
    final j = DonneesNavigation.adapterManifesteJson(DonneesNavigation.adapterManifesteJson(
        {...(jsonDecodeFichier('assets/donnees/manifeste.json'))}));
    expect((j['ecrans'] as List).where((x) => (x as Map)['id'] == e.id), hasLength(1));
    expect((j['modules'] as List).where((x) => (x as Map)['label'] == megaMenu), hasLength(1));
  });

  test('héros : « Affecter à un poste » (geste réservé), « Personnel », « Organigramme »', () {
    final l = boutonsHerosEcran(DonneesNavigation.ecranAffectations);
    expect(l.first.type, TypeBoutonHero.nouveau);
    expect(l.first.geste, gesteRhAffecterPoste);
    expect(l.skip(1).map((b) => b.cible), ['m10-personnel', 'cfg-organisation']);
  });

  cas('registre : affectations reprises du dossier, indicateurs, commandes du détenteur des gestes ; organigramme par service', (t) async {
    await monter(t, magasin());
    expect(find.byKey(const Key('aff:registre')), findsOneWidget);
    expect(find.text('Affectations en cours'), findsOneWidget);
    expect(find.text('Taux d’occupation'), findsOneWidget);
    expect(find.byKey(const Key('aff:affecter')), findsOneWidget);
    expect(find.byKey(const Key('aff:interim')), findsOneWidget);
    expect(find.text('BAGUIDI Rafiou'), findsWidgets);
    expect(find.byTooltip('Clôturer'), findsWidgets);
    await capturer(t, 'rh-lot3-affectations-registre');
    await t.tap(onglet('Organigramme des postes'));
    await attendre(t);
    expect(find.byKey(const Key('orga:services')), findsOneWidget);
    expect(find.textContaining('vacante'), findsWidgets);
    await capturer(t, 'rh-lot3-organigramme-postes');
    await t.tap(onglet('Registre'));
    await attendre(t);
    await t.tap(find.byKey(const Key('aff:affecter')));
    await attendre(t);
    expect(find.text('Affecter à un poste'), findsWidgets);
    expect(find.byKey(const Key('aff:enregistrer')), findsOneWidget);
    expect(find.textContaining('Date de début'), findsWidgets);
    await capturer(t, 'rh-lot3-modal-affecter');
  });

  cas('sans les gestes réservés : l’écran se lit, les commandes sont ABSENTES (jamais grisées)', (t) async {
    final m = magasin();
    final role = donnees.matrice.rolesBruts.map((r) => '${r['id']}').firstWhere((r) =>
        donnees.matrice.peutVoir(r, 'm10-personnel') && !DroitsGestes(fiches: m.collection('rbac').actives).peut(r, gesteRhAffecterPoste) && !DroitsGestes(fiches: m.collection('rbac').actives).peut(r, gesteRhCloturerAffectation));
    await monter(t, m, role: role);
    expect(find.byKey(const Key('aff:registre')), findsOneWidget);
    expect(find.byKey(const Key('aff:affecter')), findsNothing);
    expect(find.byKey(const Key('aff:interim')), findsNothing);
    expect(find.byTooltip('Clôturer'), findsNothing);
    expect(find.byTooltip('Muter'), findsNothing);
    expect(find.byTooltip('Archiver'), findsNothing);
  });

  cas('aucune affectation : état vide, avec les commandes du rôle', (t) async {
    await monter(t, magasin(reprise: false));
    expect(find.byKey(const Key('aff:vide')), findsOneWidget);
    expect(find.byKey(const Key('aff:affecter')), findsOneWidget);
    await capturer(t, 'rh-lot3-affectations-vide');
  });

  cas('fiche du personnel : le poste est lu de l’affectation ; onglet « Affectations » (frise, ancienneté dans la clinique et dans le poste)', (t) async {
    final m = magasin();
    final s = AffectationsPoste(m);
    final a = s.courantes().firstWhere((x) => x.agentId == 'm-001');
    s.cloturer(peut: true, lignee: a.lignee, fin: DateTime(2026, 10, 31), motif: 'réorganisation', auteur: 'Test');
    s.affecter(peut: true, agentId: 'm-001', posteId: m.collection('postes').actives.firstWhere((p) => p['id'] != a.posteId)['id'] as String, type: TypeAffectation.principale, debut: DateTime(2026, 11, 1), motif: 'nouveau poste', auteur: 'Test');
    await monter(t, m, ecran: 'm10-employe-profil');
    expect(find.byKey(const Key('fiche:poste')), findsOneWidget);
    await t.tap(onglet('Affectations'));
    await attendre(t);
    expect(find.byKey(const Key('fiche-aff:frise')), findsOneWidget);
    expect(find.text('Ancienneté dans la clinique'), findsOneWidget);
    expect(find.text('Ancienneté dans le poste'), findsOneWidget);
    expect(find.text('Clôturée'), findsOneWidget);
    await capturer(t, 'rh-lot3-fiche-onglet-affectations');
  });
}

Map<String, Object?> jsonDecodeFichier(String chemin) => (jsonDecode(File(chemin).readAsStringSync()) as Map).cast<String, Object?>();
