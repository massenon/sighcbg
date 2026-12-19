import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/core/config_poste.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/main.dart';

import 'aide_polices.dart';

/// Retouches d'écrans RH demandées le 12/12/2026 (six captures) : « Nouvel agent » (Fonction et Poste au dossier sur une rangée), « Propositions à valider » (4 indicateurs),
/// « Grille salariale » (commande « Ajouter une grille salariale » visible, restriction annoncée, onglet « Versions datées » rendu par le tableau du design system, « Consulter » une version),
/// « Fiche de poste » (éditeur riche du résumé pleine largeur), « Propositions de planning » (4 indicateurs, pas de bouton d'en-tête en double).
final donnees = DonneesNavigation.depuisDossier();
final auj = DateTime(2026, 12, 12, 10);

Magasin magasin() => Magasin.depuisDossier([...Magasin.collectionsDuJeu], 'assets/donnees/jeu')..horloge = (() => auj);

Future<void> monter(WidgetTester t, Magasin m, {required String ecran, String role = 'da'}) async {
  t.view.physicalSize = const Size(1600, 1100);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  await t.pumpWidget(SighPoste(key: UniqueKey(), donnees: donnees, config: ConfigPoste(mode: ModePoste.fileul, role: role), ecranInitial: ecran, magasin: m, horloge: () => auj));
  await attendre(t);
}

Future<void> attendre(WidgetTester t) async {
  for (var i = 0; i < 6; i++) {
    await t.pump(const Duration(milliseconds: 150));
  }
}

void cas(String nom, Future<void> Function(WidgetTester) corps) => testWidgets(nom, (t) async {
      await corps(t);
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 10));
    });

int kpis(WidgetTester t) => find.descendant(of: find.byType(KpiGrilleSigh).first, matching: find.byType(KpiSigh)).evaluate().length;

Finder onglet(String x) => find.descendant(of: find.byKey(const Key('kit:onglets-barre')), matching: find.text(x));

Rect champ(WidgetTester t, String nom) => t.getRect(find.byKey(Key('kit:champ:$nom')).last);

void main() {
  setUpAll(chargerPolices);
  tearDown(ToastsSigh.viderPourTests);

  cas('Nouvel agent : « Fonction » et « Poste au dossier » sur la même rangée de la section Affectation', (t) async {
    await monter(t, magasin(), ecran: 'm10-personnel');
    await t.tap(find.widgetWithText(BoutonSigh, 'Nouveau').first);
    await attendre(t);
    final f = champ(t, 'fonction'), p = champ(t, 'poste');
    expect(f.top, closeTo(p.top, 0.5), reason: 'même rangée');
    expect(p.left, greaterThan(f.right), reason: 'Poste à droite de Fonction');
  });

  cas('Propositions à valider : quatre indicateurs', (t) async {
    await monter(t, magasin(), ecran: DonneesNavigation.ecranRemunerationsAValider);
    expect(kpis(t), 4);
  });

  cas('Propositions de planning : quatre indicateurs, dont « Retirées », et aucun bouton d’en-tête en double', (t) async {
    await monter(t, magasin(), ecran: 'm10-propositions-planning', role: 'admin');
    expect(kpis(t), 4);
    expect(find.descendant(of: find.byType(KpiGrilleSigh).first, matching: find.text('Retirées')), findsOneWidget);
    final libelles = [for (final b in t.widgetList<BoutonSigh>(find.byType(BoutonSigh))) b.libelle];
    expect(libelles.where((l) => l == 'Assurance du personnel').length, lessThanOrEqualTo(1), reason: '$libelles');
  });

  cas('Fiche de poste : l’éditeur riche du « Résumé succinct du poste » occupe toute la largeur', (t) async {
    await monter(t, magasin(), ecran: 'm10-fiches-poste');
    await t.tap(find.widgetWithText(BoutonSigh, 'Nouvelle fiche de poste').first);
    await attendre(t);
    final r = champ(t, 'resume'), plein = champ(t, 'textes');
    expect(r.width, closeTo(plein.width, 1), reason: 'résumé ${r.width} vs pleine largeur ${plein.width}');
  });

  cas('Grille salariale (DAF, règle la grille) : « Ajouter une grille salariale » en en-tête et sur la barre du tableau ; versions vides dans le tableau ; « Consulter »', (t) async {
    final m = magasin();
    await monter(t, m, ecran: DonneesNavigation.ecranGrilleSalariale);
    expect(kpis(t), 4);
    final heros = t.widget<BoutonSigh>(find.byKey(const Key('heros:m10-grille-salariale:nouveau')));
    expect(heros.libelle, 'Ajouter une grille salariale');
    expect(find.byKey(const Key('grille:ajouter')), findsOneWidget);
    expect(find.byKey(const Key('grille:lecture-seule')), findsNothing);
    await t.tap(onglet('Versions datées'));
    await attendre(t);
    expect(find.byKey(const Key('grille:sans-version')), findsNothing);
    expect(find.descendant(of: find.byKey(const Key('grille:versions')), matching: find.byKey(const Key('kit:vide'))), findsOneWidget, reason: 'état vide rendu par le tableau');
    await t.tap(find.byKey(const Key('grille:ajouter')));
    await attendre(t);
    expect(find.byKey(const Key('grille:enregistrer')), findsOneWidget);
    final ctl = t.widget<FormulaireSigh>(find.byType(FormulaireSigh).last).controleur;
    ctl.poser('motif', 'Première grille datée');
    await t.tap(find.byKey(const Key('grille:enregistrer')));
    await attendre(t);
    final v = m.collection('grillesSalariales').actives;
    expect(v, isNotEmpty);
    await t.tap(find.byKey(Key('grille:consulter:${v.first['id']}')));
    await attendre(t);
    expect(find.byKey(const Key('grille:detail')), findsOneWidget);
  });

  cas('Grille salariale (administrateur, droit de régler accordé le 13/12/2026) : « Ajouter une grille salariale » visible, aucune restriction annoncée', (t) async {
    await monter(t, magasin(), ecran: DonneesNavigation.ecranGrilleSalariale, role: 'admin');
    expect(find.byKey(const Key('heros:m10-grille-salariale:nouveau')), findsOneWidget);
    expect(find.byKey(const Key('grille:ajouter')), findsWidgets);
    expect(find.byKey(const Key('grille:lecture-seule')), findsNothing);
  });

  cas('Grille salariale (un rôle qui la voit sans le droit de régler) : la commande est absente et la restriction s’annonce', (t) async {
    final m = magasin();
    // La fiche de rôle RETIRE le droit d'origine (13/12/2026) : le cas ne dépend pas de la présence, dans le jeu, d'un rôle qui voit la grille sans la régler.
    m.collection('rbac').inserer({'id': 'RBAC-T-GRILLE', 'role': 'admin', 'statut': 'actif', 'droitsGestes': {gesteRhReglerGrille: false}});
    final g = DroitsGestes(fiches: m.collection('rbac').actives);
    final mx = donnees.aChaud(m).matrice;
    final role = donnees.matrice.rolesBruts
        .map((r) => '${r['id']}')
        .firstWhere((r) => mx.peutVoir(r, DonneesNavigation.ecranGrilleSalariale) && !g.peut(r, gesteRhReglerGrille) && !mx.estArchive(r));
    await monter(t, m, ecran: DonneesNavigation.ecranGrilleSalariale, role: role);
    expect(find.byKey(const Key('heros:m10-grille-salariale:nouveau')), findsNothing, reason: role);
    expect(find.byKey(const Key('grille:ajouter')), findsNothing);
    expect(find.byKey(const Key('grille:lecture-seule')), findsOneWidget);
  });
}
