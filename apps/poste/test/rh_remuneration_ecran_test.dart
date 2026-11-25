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
    final rangee = donnees.manifeste.rangeeDe(DonneesNavigation.ecranAffectations)!;
    expect(rangee.label, DonneesNavigation.libelleRangeeAffectations);
    for (final id in [DonneesNavigation.ecranRemunerationsAValider, DonneesNavigation.ecranGrilleSalariale]) {
      final e = donnees.manifeste.ecran(id)!;
      expect(e.domaine, DonneesNavigation.domaineRubanRh);
      expect(donnees.manifeste.rangeeDe(id)!.label, DonneesNavigation.libelleRangeeAffectations);
      for (final r in donnees.matrice.rolesBruts.map((r) => '${r['id']}')) {
        expect(donnees.matrice.peutVoir(r, id), donnees.matrice.peutVoir(r, 'm10-personnel'), reason: '$id, $r');
      }
    }
    final g = DroitsGestes(fiches: const []);
    for (final r in donnees.matrice.rolesBruts.map((r) => '${r['id']}')) {
      final d = donnees.matrice.droit(r, DonneesNavigation.ecranImportGrilleSalariale);
      // Validation de la Direction du 25/11/2026 : l'import de la grille relève du geste « Importer la grille salariale » (la RH et l'administrateur d'origine), pas de « Régler la grille ».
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
    expect(find.textContaining('Information réservée'), findsWidgets);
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
    expect(find.text('Non calculable'), findsWidgets);
    expect(find.byKey(const Key('heros:m10-grille-salariale:nouveau')), findsOneWidget);
    await capturer(t, 'rh-lot4-grille-salariale');
    await t.tap(find.byKey(const Key('heros:m10-grille-salariale:nouveau')));
    await attendre(t);
    expect(find.byKey(const Key('grille:enregistrer')), findsOneWidget);
    await capturer(t, 'rh-lot4-modal-grille');
  });

  cas('grille salariale : sans le geste, pas de « Nouvelle version » ; sans la consultation, la valeur de référence est masquée', (t) async {
    final m = magasin();
    final role = roleSansConsultation(m);
    await monter(t, m, role: role, ecran: DonneesNavigation.ecranGrilleSalariale);
    expect(find.byKey(const Key('heros:m10-grille-salariale:nouveau')), findsNothing);
    expect(find.text('Masqué'), findsWidgets);
  });
}

/// Le nom de l'agent de la session, lu au contexte de l'écran (celui que l'écran inscrit comme auteur).
String acteurDe(WidgetTester t) => acteur(ContexteEcran.of(t.element(find.byKey(const Key('rem:a-valider'))))).nom;
