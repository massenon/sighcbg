import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/core/config_poste.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/donnees/remunerations_poste.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/main.dart';
import 'package:sigh_poste/shell/contexte_ecran.dart';

import 'aide_polices.dart';

/// MODULE RH, lot 4 (Direction, 24/11/2026) : onglet « Rémunération » de la fiche (historique, ligne en vigueur, montants MASQUÉS sans `rh_consulter_remuneration`, modale « Proposer une
/// augmentation »), « Propositions à valider » (Valider et Refuser absents sans le geste et pour l'auteur, pas de validation en masse), « Grille salariale » (non calculable sans valeur de
/// référence, nouvelle version sous `rh_regler_grille`), onglet « Carrière », salaire du contrat masqué sans le droit (défaut du PRD corrigé).
/// Captures (sur demande) : `SIGH_CAPTURES=1 flutter test test/rh_remuneration_ecran_test.dart` écrit dans docs/modifications/captures-direction-2026-11-24.
final donnees = DonneesNavigation.depuisDossier();
final auj = DateTime(2026, 11, 24, 10);
final bool _captures = Platform.environment['SIGH_CAPTURES'] != null;
const _sortie = '../../docs/modifications/captures-direction-2026-11-24';

Magasin magasin() => Magasin.depuisDossier([...Magasin.collectionsDuJeu], 'assets/donnees/jeu')..horloge = (() => auj);

Future<void> monter(WidgetTester t, Magasin m, {String role = 'da', String ecran = 'm10-employe-profil'}) async {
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

Finder onglet(String t) => find.descendant(of: find.byKey(const Key('kit:onglets-barre')), matching: find.text(t));

void cas(String nom, Future<void> Function(WidgetTester) corps) => testWidgets(nom, (t) async {
      await corps(t);
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 10));
    });

/// Un rôle qui LIT le personnel sans le geste de consultation de la rémunération (la RH d'origine).
String roleSansConsultation(Magasin m) {
  final g = DroitsGestes(fiches: m.collection('rbac').actives);
  return donnees.matrice.rolesBruts
      .map((r) => '${r['id']}')
      .firstWhere((r) => donnees.matrice.peutVoir(r, 'm10-personnel') && donnees.matrice.peutVoir(r, 'm10-contrats') && !g.peut(r, gesteRhConsulterRemuneration) && !donnees.matrice.estArchive(r));
}

void main() {
  setUpAll(chargerPolices);
  tearDown(ToastsSigh.viderPourTests);

  test('écart voulu (24/11/2026) : « Propositions à valider » et « Grille salariale » dans la rangée « Affectations et carrière », droits de lecture du « Personnel » ; l’import de la grille réservé au geste', () {
    // 08/12/2026 (nuit, réorganisation arbitrée, écart voulu daté) : « Affectations et carrière » est intégré dans « Personnel & carrière ».
    final rangee = donnees.manifeste.rangeeDe(DonneesNavigation.ecranAffectations)!;
    expect(rangee.label, 'Personnel & carrière');
    for (final id in [DonneesNavigation.ecranRemunerationsAValider, DonneesNavigation.ecranGrilleSalariale]) {
      final e = donnees.manifeste.ecran(id)!;
      expect(e.domaine, DonneesNavigation.domaineRubanRh);
      expect(donnees.manifeste.rangeeDe(id)!.label, 'Personnel & carrière');
      for (final r in donnees.matrice.rolesBruts.map((r) => '${r['id']}')) {
        expect(donnees.matrice.peutVoir(r, id), donnees.matrice.peutVoir(r, 'm10-personnel'), reason: '$id, $r');
      }
    }
    final g = DroitsGestes(fiches: const []);
    for (final r in donnees.matrice.rolesBruts.map((r) => '${r['id']}')) {
      final d = donnees.matrice.droit(r, DonneesNavigation.ecranImportGrilleSalariale);
      // Validation de la Direction du 25/11/2026 : l'import de la grille relève du geste « Importer la grille salariale » (la RH, la DAF et l'administrateur d'origine), pas de « Régler la grille ».
      expect(d.voir && d.editer, g.peut(r, gesteRhImporterGrille) && !donnees.matrice.estArchive(r), reason: 'import de la grille, $r');
    }
    expect(jeuImportParEcran(DonneesNavigation.ecranImportGrilleSalariale)?.id, 'grille-salariale');
  });

  test('héros : la grille propose sa nouvelle version et l’import (geste réservé), les propositions renvoient au personnel', () {
    final g = boutonsHerosEcran(DonneesNavigation.ecranGrilleSalariale);
    expect(g.map((b) => b.type), [TypeBoutonHero.nouveau, TypeBoutonHero.importer, TypeBoutonHero.ecran]);
    expect(g.take(2).map((b) => b.geste), [gesteRhReglerGrille, gesteRhImporterGrille]);
    expect(boutonsHerosEcran(DonneesNavigation.ecranRemunerationsAValider).first.cible, 'm10-personnel');
  });

  cas('fiche (DAF : consulte, propose, valide) : historique, ligne en vigueur, modale avec le calcul ; onglet Carrière', (t) async {
    final m = magasin();
    RemunerationsPoste(m).proposer(
        peut: true, agentId: 'm-001', nouveauMontant: 262500, motif: motifRemMerite, dateEffet: '2026-12-01', auteur: 'Autre Personne', roleAuteur: 'rh', aujourdhui: auj);
    await monter(t, m);
    await t.tap(onglet('Rémunération'));
    await attendre(t);
    expect(find.byKey(const Key('rem:historique')), findsOneWidget);
    expect(find.byKey(const Key('rem:en-vigueur')), findsOneWidget);
    expect(find.text('Masqué'), findsNothing);
    expect(find.text('Proposée'), findsOneWidget);
    expect(find.byTooltip('Valider'), findsOneWidget, reason: 'la DAF n’est pas l’auteur');
    expect(find.byTooltip('Refuser'), findsOneWidget);
    expect(find.byKey(const Key('rem:proposer')), findsOneWidget);
    await capturer(t, 'rh-lot4-fiche-remuneration');
    await t.ensureVisible(find.byKey(const Key('rem:proposer')));
    await attendre(t);
    await t.tap(find.byKey(const Key('rem:proposer')));
    await attendre(t);
    expect(find.byKey(const Key('rem:proposer-ok')), findsOneWidget);
    expect(find.byKey(const Key('rem:calcul')), findsOneWidget);
    expect(find.text('Montant actuel'), findsOneWidget);
    expect(find.textContaining('Calcul du nouveau montant'), findsOneWidget);
    await capturer(t, 'rh-lot4-modal-proposer');
    await t.tap(find.widgetWithText(BoutonSigh, 'Annuler').last);
    await attendre(t);
    expect(find.byKey(const Key('rem:proposer-ok')), findsNothing);
    await t.ensureVisible(onglet('Carrière'));
    await attendre(t);
    await t.tap(onglet('Carrière'));
    await attendre(t);
    expect(find.byKey(const Key('carriere:frise')), findsOneWidget);
    expect(find.textContaining('Affectation :'), findsWidgets);
    await capturer(t, 'rh-lot4-fiche-carriere');
  });

  cas('sans le droit de consulter la rémunération : montants « Masqué » (jamais zéro), pas de « Proposer », salaire du contrat masqué', (t) async {
    final m = magasin();
    final role = roleSansConsultation(m);
    await monter(t, m, role: role);
    await t.tap(onglet('Rémunération'));
    await attendre(t);
    expect(find.byKey(const Key('rem:historique')), findsOneWidget);
    expect(find.text('Masqué'), findsWidgets);
    expect(find.text('250 000'), findsNothing);
    expect(find.byKey(const Key('rem:proposer')), findsNothing);
    await capturer(t, 'rh-lot4-fiche-remuneration-masquee');
    await t.tap(onglet('Informations'));
    await attendre(t);
    expect(find.textContaining('Information restreinte'), findsWidgets);
    await monter(t, m, role: role, ecran: 'm10-contrats');
    expect(find.text('Masqué'), findsWidgets, reason: 'défaut du PRD corrigé : le salaire du contrat ne s’affiche plus sans le droit');
    expect(find.text('250 000'), findsNothing);
    await capturer(t, 'rh-lot4-contrats-salaire-masque');
  });

  cas('avec le droit, le salaire du contrat se lit', (t) async {
    await monter(t, magasin(), ecran: 'm10-contrats');
    expect(find.text('250 000'), findsWidgets);
    expect(find.text('Masqué'), findsNothing);
  });

  cas('propositions à valider : Valider et Refuser par ligne, ABSENTS pour l’auteur ; aucune sélection en masse', (t) async {
    final m = magasin();
    final s = RemunerationsPoste(m);
    s.proposer(peut: true, agentId: 'm-004', nouveauMontant: 231000, motif: motifRemMerite, dateEffet: '2026-12-01', auteur: 'Autre Personne', roleAuteur: 'rh', aujourdhui: auj);
    await monter(t, m, ecran: DonneesNavigation.ecranRemunerationsAValider);
    expect(find.byKey(const Key('rem:a-valider')), findsOneWidget);
    expect(find.byTooltip('Valider'), findsOneWidget);
    expect(find.byTooltip('Refuser'), findsOneWidget);
    expect(find.byType(Checkbox), findsNothing, reason: 'pas de validation en masse');
    await capturer(t, 'rh-lot4-propositions-a-valider');
    // Une proposition dont la session est l'AUTEUR : ni Valider ni Refuser.
    final moi = acteurDe(t);
    s.proposer(peut: true, agentId: 'm-005', nouveauMontant: 95000, motif: motifRemMerite, dateEffet: '2026-12-01', auteur: moi, roleAuteur: 'da', aujourdhui: auj);
    await attendre(t);
    expect(find.byTooltip('Valider'), findsOneWidget, reason: 'la ligne de l’auteur n’a pas de commande');
    expect(lignesAValider(m), hasLength(2));
  });

  cas('propositions à valider : sans le geste de validation, aucune commande', (t) async {
    final m = magasin();
    RemunerationsPoste(m).proposer(peut: true, agentId: 'm-004', nouveauMontant: 231000, motif: motifRemMerite, dateEffet: '2026-12-01', auteur: 'Autre Personne', roleAuteur: 'rh', aujourdhui: auj);
    final g = DroitsGestes(fiches: m.collection('rbac').actives);
    final role = donnees.matrice.rolesBruts.map((r) => '${r['id']}').firstWhere((r) => donnees.matrice.peutVoir(r, 'm10-personnel') && !g.peut(r, gesteRhValiderRemuneration));
    await monter(t, m, role: role, ecran: DonneesNavigation.ecranRemunerationsAValider);
    expect(find.byKey(const Key('rem:a-valider')), findsOneWidget);
    expect(find.byTooltip('Valider'), findsNothing);
    expect(find.byTooltip('Refuser'), findsNothing);
  });

  cas('grille salariale : proposition « à valider », non calculable sans valeur de référence ; « Nouvelle version » sous le geste', (t) async {
    await monter(t, magasin(), ecran: DonneesNavigation.ecranGrilleSalariale);
    expect(find.text('Proposition'), findsOneWidget);
    expect(find.text('Non saisie'), findsOneWidget);
    expect(find.text('_____'), findsWidgets);
    expect(find.byKey(const Key('heros:m10-grille-salariale:nouveau')), findsOneWidget);
    await capturer(t, 'rh-lot4-grille-salariale');
    await t.tap(find.byKey(const Key('heros:m10-grille-salariale:nouveau')));
    await attendre(t);
    expect(find.byKey(const Key('grille:enregistrer')), findsOneWidget);
    await capturer(t, 'rh-lot4-modal-grille');
  });

  cas('grille salariale : sans le geste, pas de « Nouvelle version » ; sans la consultation, la valeur de référence est masquée', (t) async {
    final m = magasin();
    // 13/12/2026 : l'administrateur règle la grille sans consulter les montants ; le cas vise un rôle qui n'a NI l'un NI l'autre.
    // La fiche de rôle RETIRE le droit d'origine (13/12/2026) : le cas ne dépend pas de la présence, dans le jeu, d'un rôle qui voit la grille sans la régler.
    m.collection('rbac').inserer({'id': 'RBAC-T-GRILLE', 'role': 'admin', 'statut': 'actif', 'droitsGestes': {gesteRhReglerGrille: false}});
    final g = DroitsGestes(fiches: m.collection('rbac').actives);
    final mx = donnees.aChaud(m).matrice;
    final role = donnees.matrice.rolesBruts
        .map((r) => '${r['id']}')
        .firstWhere((r) => mx.peutVoir(r, DonneesNavigation.ecranGrilleSalariale) && !g.peut(r, gesteRhConsulterRemuneration) && !g.peut(r, gesteRhReglerGrille) && !mx.estArchive(r));
    await monter(t, m, role: role, ecran: DonneesNavigation.ecranGrilleSalariale);
    expect(find.byKey(const Key('heros:m10-grille-salariale:nouveau')), findsNothing);
    expect(find.text('Masqué'), findsWidgets);
  });

  // ---- 25/11/2026 : la colonne Actions de la grille (Modifier = nouvelle version datée ; Valider, Rejeter avec motif ; jamais par l'auteur ; absentes sans droit) ----
  Map<String, Object?> proposer(Magasin m, {String auteur = 'Autre Personne', String date = '2026-12-01'}) {
    final s = RemunerationsPoste(m);
    final g = grilleAvecLigne(s.grilleALaDate(auj).grille, categorie: 'C1', rang: 5, coefficient: 115, dateEffet: date);
    expect(s.enregistrerVersionGrille(peut: true, grille: g, motif: 'Revalorisation C1', auteur: auteur), isEmpty);
    return s.versionsGrille().firstWhere((v) => v['dateEffet'] == date);
  }

  String roleGrille(Magasin m, {required bool regler, required bool valider}) {
    final g = DroitsGestes(fiches: m.collection('rbac').actives);
    final mx = donnees.aChaud(m).matrice; // la matrice EN FORCE (fiches de rôle comprises), comme le poste l'applique
    return donnees.matrice.rolesBruts.map((r) => '${r['id']}').firstWhere((r) =>
        !mx.estArchive(r) &&
        mx.peutVoir(r, DonneesNavigation.ecranGrilleSalariale) &&
        g.peut(r, gesteRhReglerGrille) == regler &&
        g.peut(r, gesteRhValiderRemuneration) == valider);
  }

  cas('grille (rôle RH : règle la grille) : « Modifier » à chaque ligne ouvre l’ÉDITION d’une NOUVELLE VERSION datée ; la version naît proposée, son auteur n’a ni Valider ni Rejeter', (t) async {
    final m = magasin();
    // Le rôle RH (actif dans cette clinique) : règle la grille et valide les rémunérations.
    const role = 'rh';
    expect(roleGrille(m, regler: true, valider: true), isNotEmpty);
    await monter(t, m, role: role, ecran: DonneesNavigation.ecranGrilleSalariale);
    expect(find.text('ACTIONS'), findsWidgets);
    expect(find.byKey(const Key('grille:modifier:C1-5')), findsOneWidget);
    await t.ensureVisible(find.byKey(const Key('grille:modifier:C1-5')));
    await attendre(t);
    await t.tap(find.byKey(const Key('grille:modifier:C1-5')));
    await attendre(t);
    expect(find.byKey(const Key('grille:enregistrer-ligne')), findsOneWidget);
    expect(find.text('Modifier la ligne C1, échelon 5'), findsOneWidget);
    // Date d'effet : celle du jour, proposée par la modale.
    await t.enterText(find.descendant(of: find.byKey(const Key('kit:champ:coefficient')), matching: find.byType(TextField)), '118');
    await t.enterText(find.descendant(of: find.byKey(const Key('kit:champ:motif')), matching: find.byType(TextField)), 'Revalorisation de la catégorie C1');
    await t.pump();
    await t.tap(find.byKey(const Key('grille:enregistrer-ligne')));
    await attendre(t);
    final versions = RemunerationsPoste(m).versionsGrille();
    expect(versions, hasLength(1), reason: 'une NOUVELLE version, jamais une réécriture');
    final v = versions.single;
    expect(v['aValider'], isTrue);
    expect(GrilleSalariale.depuisFiche(v).categorie('C1')!.echelon(5)!.coefficient, 118);
    expect(GrilleSalariale.depuisFiche(v).categorie('C1')!.echelon(4)!.coefficient, grilleParDefaut().categorie('C1')!.echelon(4)!.coefficient);
    await t.ensureVisible(onglet('Versions datées'));
    await attendre(t);
    await t.tap(onglet('Versions datées'));
    await attendre(t);
    expect(find.text('Proposée'), findsOneWidget);
    expect(find.byKey(Key('grille:modifier-version:${v['id']}')), findsOneWidget);
    expect(find.byKey(Key('grille:valider:${v['id']}')), findsNothing, reason: 'le validateur n’est jamais l’auteur');
    expect(find.byKey(Key('grille:rejeter:${v['id']}')), findsNothing);
  });

  cas('grille (Direction) : Valider et Rejeter (motif) une version proposée par un autre ; la version rejetée sort de la vigueur ; « Propositions à valider » la porte aussi', (t) async {
    final m = magasin();
    final v = proposer(m, date: '2026-11-01');
    await monter(t, m, role: 'direction', ecran: DonneesNavigation.ecranRemunerationsAValider);
    expect(find.byKey(const Key('rem:grilles-a-valider')), findsOneWidget);
    expect(find.byKey(Key('grille:valider:${v['id']}')), findsOneWidget);
    await monter(t, m, role: 'direction', ecran: DonneesNavigation.ecranGrilleSalariale);
    await t.tap(onglet('Versions datées'));
    await attendre(t);
    expect(find.byKey(Key('grille:valider:${v['id']}')), findsOneWidget);
    await t.tap(find.byKey(Key('grille:rejeter:${v['id']}')));
    await attendre(t);
    await t.enterText(find.byType(TextField).last, 'Coefficient non conforme');
    await t.pump();
    await t.tap(find.widgetWithText(BoutonSigh, 'Rejeter').last);
    await attendre(t);
    final f = m.collection(colGrillesSalariales).parId(v['id'])!;
    expect(f['decision'], decisionGrilleRejetee);
    expect(f['motifDecision'], 'Coefficient non conforme');
    expect(RemunerationsPoste(m).grilleALaDate(auj).proposition, isTrue, reason: 'la version rejetée n’est jamais en vigueur');
    expect(find.byKey(Key('grille:valider:${v['id']}')), findsNothing, reason: 'une version décidée ne se redécide pas');
    // Une seconde proposition, validée.
    final w = proposer(m, date: '2026-11-15');
    await attendre(t);
    await t.tap(find.byKey(Key('grille:valider:${w['id']}')));
    await attendre(t);
    await t.tap(find.widgetWithText(BoutonSigh, 'Valider').last);
    await attendre(t);
    expect(m.collection(colGrillesSalariales).parId(w['id'])!['decision'], decisionGrilleValidee);
    expect(RemunerationsPoste(m).grilleALaDate(auj).grille.aValider, isFalse);
  });

  cas('grille (rôle sans droit) : aucune commande dans la colonne Actions, ni Modifier ni Valider ni Rejeter (absentes, jamais grisées)', (t) async {
    final m = magasin();
    final v = proposer(m);
    // La fiche de rôle RETIRE le droit d'origine (13/12/2026) : le cas ne dépend pas de la présence, dans le jeu, d'un rôle qui voit la grille sans la régler.
    m.collection('rbac').inserer({'id': 'RBAC-T-GRILLE', 'role': 'admin', 'statut': 'actif', 'droitsGestes': {gesteRhReglerGrille: false}});
    final role = roleGrille(m, regler: false, valider: false);
    await monter(t, m, role: role, ecran: DonneesNavigation.ecranGrilleSalariale);
    expect(find.byKey(const Key('grille:modifier:C1-5')), findsNothing);
    await t.tap(onglet('Versions datées'));
    await attendre(t);
    expect(find.byKey(Key('grille:modifier-version:${v['id']}')), findsNothing);
    expect(find.byKey(Key('grille:valider:${v['id']}')), findsNothing);
    expect(find.byKey(Key('grille:rejeter:${v['id']}')), findsNothing);
  });
}

/// Le nom de l'agent de la session, lu au contexte de l'écran (celui que l'écran inscrit comme auteur).
String acteurDe(WidgetTester t) => acteur(ContexteEcran.of(t.element(find.byKey(const Key('rem:a-valider'))))).nom;
