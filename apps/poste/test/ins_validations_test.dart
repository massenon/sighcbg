import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/core/parametres_poste.dart';
import 'package:sigh_poste/core/service_installation.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/modules/auth/ins_modale.dart';
import 'package:sigh_poste/modules/auth/ins_validations.dart';
import 'package:sigh_poste/modules/m13/qual_validations.dart' show ecranDeFamille;

import 'aide_polices.dart';

/// LA SECTION « VALIDATIONS » de la modale « Configurations à faire avant l'utilisation » (Direction, 08/12/2026) : elle existe, chaque entrée ouvre SON écran, une entrée
/// dont l'écran n'est pas ouvert au profil est absente, et le compteur est lu (jamais inventé).
final auj = DateTime(2026, 12, 8, 9);

Future<Magasin> _poste(WidgetTester t, [Map<String, Iterable<Map<String, Object?>>> jeux = const {}]) async {
  final m = Magasin({'audit': const <Map<String, Object?>>[], ...jeux}, 'POSTE')..horloge = () => auj;
  await t.runAsync(() => ServiceInstallation.de(m).attacher(StockageMemoire(), const ParametresPoste(uuidPoste: 'u')));
  return m;
}

/// Monte un bouton qui ouvre la modale ; rend la liste des écrans demandés à la coque.
Future<List<String>> _monter(WidgetTester t, Magasin m, {bool Function(String)? ouvert}) async {
  t.view.physicalSize = const Size(1600, 1200);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  final allees = <String>[];
  await t.pumpWidget(MaterialApp(
      home: Scaffold(
          body: Builder(
              builder: (ctx) => TextButton(
                  key: const Key('test:ouvrir'),
                  onPressed: () => ouvrirModaleInstallation(ctx, magasin: m, aller: allees.add, estMere: true, ouvert: ouvert ?? (_) => true),
                  child: const Text('ouvrir'))))));
  return allees;
}

/// Ouvre la modale. Le bloc « Validations » est TOUJOURS replié par défaut (décision de l'utilisateur du 11/12/2026) : [deplier] le déplie d'un geste, comme l'agent
/// (s'il ne l'est pas déjà par le choix mémorisé sur le poste).
Future<void> _ouvrir(WidgetTester t, {bool deplier = true}) async {
  await t.tap(find.byKey(const Key('test:ouvrir')));
  for (var i = 0; i < 4; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
  final entete = find.byKey(const Key('ins:validations-entete'));
  if (deplier && entete.evaluate().isNotEmpty && find.descendant(of: entete, matching: find.text('Déplier')).evaluate().isNotEmpty) {
    await t.ensureVisible(entete);
    await t.pump();
    await t.tap(entete);
    for (var i = 0; i < 3; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }
}

Future<void> _fin(WidgetTester t) async {
  await t.pumpWidget(const SizedBox());
  await t.pump(const Duration(seconds: 3));
  ToastsSigh.viderPourTests();
}

void main() {
  setUpAll(chargerPolices);
  tearDown(ToastsSigh.viderPourTests);

  test('toute famille du moteur des validations a son écran dans la section, sans doublon', () {
    final ecrans = [for (final e in entreesValidations) e.ecran];
    expect(ecrans.toSet().length, ecrans.length);
    for (final f in valFamilles) {
      expect(ecrans, contains(ecranDeFamille(f.ecran)), reason: f.id);
    }
  });

  testWidgets('la section « Validations » existe dans la modale, avec une entrée par écran ouvert', (t) async {
    final m = await _poste(t);
    await _monter(t, m);
    await _ouvrir(t);
    expect(find.text('Configurations à faire avant l’utilisation'), findsOneWidget);
    expect(find.byKey(const Key('ins:validations')), findsOneWidget);
    // Direction, 09/12/2026 : le bloc « Validations » est rangé DANS l'étape « 2. Configurer la clinique », plus une section à part.
    expect(find.descendant(of: find.byKey(const Key('ins:etape-configurations')), matching: find.byKey(const Key('ins:validations'))), findsOneWidget);
    for (final id in ['mere', 'comptes', 'appairages']) {
      expect(find.descendant(of: find.byKey(Key('ins:etape-$id')), matching: find.byKey(const Key('ins:validations'))), findsNothing, reason: id);
    }
    for (final e in entreesValidations) {
      expect(find.byKey(Key('ins:validation-${e.ecran}')), findsOneWidget, reason: e.ecran);
    }
    await _fin(t);
  });

  testWidgets('chaque entrée ouvre SON écran, par la navigation de la coque, et ferme la modale', (t) async {
    final m = await _poste(t);
    final allees = await _monter(t, m);
    for (final e in entreesValidations) {
      await _ouvrir(t);
      final b = find.byKey(Key('ins:valider-ouvrir-${e.ecran}'));
      await t.ensureVisible(b);
      await t.pump();
      await t.tap(b);
      for (var i = 0; i < 3; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      expect(allees.last, e.ecran);
      expect(find.byKey(const Key('ins:validations')), findsNothing, reason: 'la modale se ferme');
    }
    expect(allees.length, entreesValidations.length);
    await _fin(t);
  });

  testWidgets('une entrée dont l’écran n’est pas ouvert au profil est ABSENTE (pas grisée) ; aucune ouverte, aucune section', (t) async {
    final m = await _poste(t);
    await _monter(t, m, ouvert: (e) => e != 'cfg-regles' && e != 'm5-valeurs-reference');
    await _ouvrir(t);
    expect(find.byKey(const Key('ins:validation-cfg-regles')), findsNothing);
    expect(find.byKey(const Key('ins:valider-ouvrir-cfg-regles')), findsNothing);
    expect(find.byKey(const Key('ins:validation-m5-valeurs-reference')), findsNothing);
    expect(find.byKey(const Key('ins:validation-cfg-validations-aib')), findsOneWidget);
    await _fin(t);

    final m2 = await _poste(t);
    await _monter(t, m2, ouvert: (e) => !entreesValidations.any((x) => x.ecran == e));
    await _ouvrir(t);
    expect(find.byKey(const Key('ins:validations')), findsNothing);
    await _fin(t);
  });

  testWidgets('le compteur est LU : AIB sans décision, BI-RADS de la graine, famille non amorcée sans compteur, écran sans état sans compteur', (t) async {
    final m = await _poste(t);
    await _monter(t, m);
    await _ouvrir(t);
    // Aucune version de l'AIB : les deux validations (comptes, base) attendent.
    expect(find.text('2 à valider'), findsWidgets);
    expect(find.byKey(const Key('ins:validation-attente-cfg-validations-aib')), findsOneWidget);
    // Aucune catégorie BI-RADS tenue : la graine ACR (7 catégories) s'applique aux deux modalités, à contresigner par le radiologue.
    expect(
        (t.widget(find.byKey(const Key('ins:validation-contresigner-cfg-imagerie-catalogue'))) as BadgeSigh).libelle, '${nombre(2 * biradsGraineAcr.length)} à contresigner');
    // Pathologies non amorcées sur ce poste : pas de compteur.
    for (final k in ['attente', 'contresigner', 'ajour']) {
      expect(find.byKey(Key('ins:validation-$k-m2-pathologies')), findsNothing, reason: k);
      expect(find.byKey(Key('ins:validation-$k-m7-factures-fournisseurs')), findsNothing, reason: k);
    }
    await _fin(t);

    // Les deux rubriques de l'AIB validées (décideur, date) : plus rien n'attend.
    final m2 = await _poste(t, {
      cpaCollection: [
        for (final (i, r) in [cpaRubriqueComptes, cpaRubriqueBase].indexed)
          {'id': 'PAA-$i', 'statut': 'actif', 'rubrique': r, 'version': 1, 'dateEffet': '2026-01-01', 'decideur': 'La Direction', 'dateDecision': '2026-01-01', 'motif': 'essai'},
      ],
    });
    await _monter(t, m2);
    await _ouvrir(t);
    expect(find.byKey(const Key('ins:validation-attente-cfg-validations-aib')), findsNothing);
    expect(find.byKey(const Key('ins:validation-ajour-cfg-validations-aib')), findsOneWidget);
    await _fin(t);
  });

  // REPLIABLE (décision de l'utilisateur du 10/12/2026).
  testWidgets('le bloc est REPLIÉ par défaut quand rien n’est à contresigner ; son titre garde les compteurs ; il se déplie, et le choix est mémorisé sur le poste', (t) async {
    // Les catégories BI-RADS tenues (aucune à contresigner) : il ne reste rien à contresigner, le bloc est replié.
    final m = await _poste(t, {
      colCategoriesBirads: [
        for (final mod in biradsModalites.keys)
          for (final (i, c) in biradsGraineAcr.indexed) {'id': 'BR-$mod-$i', 'statut': 'actif', 'modalite': mod, 'categorie': c.$1, 'aValider': false},
      ],
    });
    await _monter(t, m, ouvert: (e) => e == 'cfg-validations-aib' || e == 'cfg-imagerie-catalogue');
    await _ouvrir(t, deplier: false);
    expect(find.byKey(const Key('ins:validations')), findsOneWidget);
    expect(find.byKey(const Key('ins:validation-cfg-validations-aib')), findsNothing, reason: 'replié par défaut');
    expect((t.widget(find.byKey(const Key('ins:validations-titre'))) as Text).data, 'Validations : 2 à valider');
    await t.tap(find.byKey(const Key('ins:validations-entete')));
    for (var i = 0; i < 3; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.byKey(const Key('ins:validation-cfg-validations-aib')), findsOneWidget, reason: 'déplié d’un geste');
    expect(ServiceInstallation.de(m).etat.validationsDepliees, isTrue, reason: 'le choix est mémorisé sur le poste');
    await _fin(t);
    // Rouvert : le choix mémorisé l'emporte.
    await _monter(t, m, ouvert: (e) => e == 'cfg-validations-aib' || e == 'cfg-imagerie-catalogue');
    await _ouvrir(t);
    expect(find.byKey(const Key('ins:validation-cfg-validations-aib')), findsOneWidget);
    await _fin(t);
  });

  // TOUJOURS REPLIÉ par défaut (décision de l'utilisateur du 11/12/2026) : il ne s'ouvre plus de lui-même quand il reste quelque chose à contresigner.
  testWidgets('il reste REPLIÉ même s’il reste quelque chose à contresigner (aucun choix mémorisé) ; le titre le dit', (t) async {
    final m = await _poste(t);
    await _monter(t, m, ouvert: (e) => e == 'cfg-imagerie-catalogue');
    await _ouvrir(t, deplier: false);
    expect(find.byKey(const Key('ins:validation-cfg-imagerie-catalogue')), findsNothing, reason: 'replié par défaut, même avec des contreseings en attente');
    expect((t.widget(find.byKey(const Key('ins:validations-entete'))) as InkWell).onTap, isNotNull);
    expect((t.widget(find.byKey(const Key('ins:validations-titre'))) as Text).data, 'Validations : ${nombre(2 * biradsGraineAcr.length)} à contresigner');
    await _fin(t);
  });

  test('le titre : compteurs additionnés, « rien en attente », ou le seul mot quand rien n’est calculable', () {
    expect(titreValidations(const [CompteValidations(attente: 2), CompteValidations(attente: 1, contresigner: 3), null]), 'Validations : 3 à valider · 3 à contresigner');
    expect(titreValidations(const [CompteValidations(attente: 0)]), 'Validations : rien en attente');
    expect(titreValidations(const [null, null]), 'Validations');
  });
}
