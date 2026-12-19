// « Tout valider (N) » des paramètres (demande de l'utilisateur, 11/12/2026) : le geste unitaire répété, une fiche de validation par paramètre (même lot, motif porté),
// la validation une par une gardée, les valeurs qui attendent un professionnel nommé ou une contresignature JAMAIS emportées, « Annuler » qui archive le lot.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/modules/cfg/cfg_parametres.dart';
import 'package:sigh_poste/shell/contexte_ecran.dart';

import 'aide_polices.dart';
import 'm14_aide.dart';

void main() {
  setUpAll(chargerPolices);
  tearDown(ToastsSigh.viderPourTests);

  casM14('Règles métier versionnées : « Tout valider (N) » valide en un lot, garde le bouton unitaire de ce qui reste, et s’annule', (t) async {
    final m = magasinM14();
    await ouvrirM14(t, m, 'cfg-regles');
    final bouton = find.byKey(const Key('regle:tout-valider'));
    expect(bouton, findsOneWidget);
    final libelle = t.widget<BoutonSigh>(bouton).libelle;
    final n = int.parse(RegExp(r'\((\d+)\)').firstMatch(libelle)!.group(1)!);
    expect(n, greaterThan(0));
    await toucherM14(t, bouton);
    expect(find.text('Tout valider ($n)'), findsWidgets);
    await motifM14(t, 'Tout valider', 'Revue des paramètres d’installation');
    final lot = m.collection(colValidationsParametres).actives.toList();
    expect(lot, hasLength(n), reason: 'une fiche de validation PAR paramètre');
    expect(lot.map((f) => f['lot']).toSet(), hasLength(1), reason: 'toutes du même lot');
    expect(lot.every((f) => '${f['motif']}'.contains('Revue des paramètres')), isTrue, reason: 'le motif est porté sur chaque validation');
    expect(lot.every((f) => '${f['valideRole']}' == 'admin'), isTrue);
    expect(m.collection('audit').toutes.any((a) => a['action'] == 'Validation globale des paramètres'), isTrue, reason: 'RG-12 : une ligne de synthèse');
    expect(find.byKey(const Key('regle:tout-valider')), findsNothing, reason: 'plus rien à valider en bloc : le bouton disparaît');
    // « Annuler » : les fiches du lot sont archivées (RG-14), les paramètres redeviennent « À valider ».
    await toucherM14(t, find.text('Annuler').last);
    expect(m.collection(colValidationsParametres).actives, isEmpty);
    expect(m.collection(colValidationsParametres).toutes, hasLength(n), reason: 'archivées, jamais supprimées');
  });

  test('la sélection écarte ce qui attend un professionnel nommé ou une contresignature (gardé au geste unitaire)', () {
    final defs = [
      const DefinitionParametre(cle: 'x.libre', famille: 'x', type: TypeParametre.entier, defaut: 1, libelle: 'Libre', source: 'Valeur d’attente : à confirmer'),
      const DefinitionParametre(cle: 'x.bio', famille: 'x', type: TypeParametre.entier, defaut: 1, libelle: 'Borne', source: 'Proposition à valider par le biologiste'),
      const DefinitionParametre(cle: 'x.adopte', famille: 'x', type: TypeParametre.entier, defaut: 1, libelle: 'Adopté', source: 'Adopté par la Direction, à contresigner par le médecin chef'),
      const DefinitionParametre(cle: 'x.doc', famille: 'x', type: TypeParametre.entier, defaut: 1, libelle: 'Documenté', source: 'Note de service NS 131'),
    ];
    final s = selectionValidationGlobale(
        definitions: defs, versions: (_) => const [], validations: const [], date: '2026-12-11', libelleRole: 'Administrateur', peutValider: (_) => true);
    expect(s.aValider, ['x.libre']);
    expect(s.professionnel, ['x.bio']);
    expect(s.contresigner, ['x.adopte']);
    final bio = selectionValidationGlobale(
        definitions: defs, versions: (_) => const [], validations: const [], date: '2026-12-11', libelleRole: 'Biologiste médical', peutValider: (_) => true);
    expect(bio.aValider, containsAll(['x.libre', 'x.bio']), reason: 'le professionnel nommé emporte ce qui lui revient');
    final sansDroit = selectionValidationGlobale(
        definitions: defs, versions: (_) => const [], validations: const [], date: '2026-12-11', libelleRole: 'Caissier', peutValider: (_) => false);
    expect(sansDroit.aValider, isEmpty);
    expect(sansDroit.sansDroit, ['x.libre']);
  });

  testWidgets('Paramètres système > Paramètres : « Tout valider (N) » sur la mère, ABSENT sur un poste qui ne règle pas (fileul : estMere faux)', (t) async {
    t.view.physicalSize = const Size(1600, 6000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    Future<void> panneau(bool estMere) async {
      await t.pumpWidget(MaterialApp(
          home: ContexteEcran(
              ecranId: 'cfg-systeme',
              role: 'admin',
              droit: const Droit(voir: true, editer: true, annuler: true),
              magasin: magasinM14(),
              aller: (_) {},
              utilisateur: 'Agent',
              horloge: () => DateTime(2026, 12, 11),
              child: Scaffold(body: SingleChildScrollView(child: Builder(builder: (c2) => PanneauParametres(c: ContexteEcran.of(c2), estMere: estMere)))))));
      await t.pump();
    }

    await panneau(true);
    expect(find.byKey(const Key('param:tout-valider')), findsOneWidget);
    expect(find.textContaining(RegExp(r'^Tout valider \(\d+\)$')), findsOneWidget);
    await panneau(false);
    expect(find.byKey(const Key('param:tout-valider')), findsNothing);
  });
}
