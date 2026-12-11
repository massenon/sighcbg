// L2 (Direction, 09/12/2026) : chaque liste réglable se gère dans les Paramètres par UN composant CRUD générique (ajouter, modifier le libellé, réordonner, archiver,
// restaurer), et l'enregistrement écrit UNE nouvelle version datée du réglage. Les règles sont au domaine (`listes_crud_test.dart`, vecteurs `listes_crud.json`).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/kit/kit.dart' show ToastsSigh;
import 'package:sigh_poste/modules/cfg/cfg_parametres.dart';
import 'package:sigh_poste/shell/contexte_ecran.dart';

import 'aide_qualite.dart';

Magasin _magasin() => Magasin({'audit': const <Fiche>[], 'rbac': const <Fiche>[], 'parametres': const <Fiche>[], 'usagesParametres': const <Fiche>[]}, 'POSTE', const {});

Future<void> _panneau(WidgetTester t, Magasin m, String cle, {bool editer = true, bool estMere = true}) async {
  t.view.physicalSize = const Size(1600, 3000);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(
      theme: ThemeData(fontFamily: 'Inter', useMaterial3: true),
      home: ContexteEcran(
          ecranId: 'cfg-systeme',
          role: 'admin',
          droit: Droit(voir: true, editer: editer, annuler: editer),
          magasin: m,
          aller: (_) {},
          utilisateur: 'Agent d’essai',
          horloge: () => DateTime(2026, 12, 9),
          child: Scaffold(body: SingleChildScrollView(child: Builder(builder: (c2) => PanneauParametres(c: ContexteEcran.of(c2), estMere: estMere, seulementCles: {cle})))))));
  await t.pump();
}

/// Laisse s'éteindre les toasts (au plus 10 s) : aucun minuteur ne reste à la fin d'un essai.
Future<void> _fin(WidgetTester t) => t.pump(const Duration(seconds: 11));

void main() {
  tearDown(ToastsSigh.viderPourTests);
  testWidgets('toutes les listes du CRUD offrent « Gérer la liste » (et non un champ texte à points-virgules)', (t) async {
    for (final cle in listesReglablesCrud) {
      await _panneau(t, _magasin(), cle);
      expect(find.byKey(Key('parametre:liste:$cle')), findsOneWidget, reason: cle);
      expect(find.text('Régler à partir d’une date'), findsNothing, reason: cle);
    }
  });

  testWidgets('sans le droit d’écrire, ou sur un fileul : la commande est absente', (t) async {
    await _panneau(t, _magasin(), cleDemUrgences, editer: false);
    expect(find.byKey(const Key('parametre:liste:$cleDemUrgences')), findsNothing);
    await _panneau(t, _magasin(), cleDemUrgences, estMere: false);
    expect(find.byKey(const Key('parametre:liste:$cleDemUrgences')), findsNothing);
  });

  testWidgets('ajouter, réordonner, archiver, puis enregistrer : UNE version datée, l’élément archivé reste dans le réglage', (t) async {
    final m = _magasin();
    await _panneau(t, m, cleDemUrgences);
    await t.tap(find.byKey(const Key('parametre:liste:$cleDemUrgences')));
    await t.pumpAndSettle();
    // Ajouter
    await saisir(t, 'nouveau', 'Urgence vitale');
    await t.tap(find.byKey(const Key('liste:ajouter')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('liste:element:urgence_vitale')), findsOneWidget);
    // Un doublon est refusé en le nommant, rien ne change
    await saisir(t, 'nouveau', 'normale');
    await t.tap(find.byKey(const Key('liste:ajouter')));
    await t.pumpAndSettle();
    expect(find.textContaining('LISTE_DOUBLON'), findsWidgets);
    // Monter le nouvel élément, archiver « urgente »
    await t.tap(find.byKey(const Key('liste:monter:urgence_vitale')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('liste:archiver:urgente')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('liste:restaurer:urgente')), findsOneWidget);
    await t.tap(find.byKey(const Key('liste:enregistrer')));
    await t.pumpAndSettle();
    final versions = [for (final f in m.collection(parCollectionParametres).toutes) if (f['cle'] == cleDemUrgences) f];
    expect(versions, hasLength(1));
    expect(versions.single['valeur'], 'normale=Normale; urgence_vitale=Urgence vitale; ~urgente=Urgente');
    expect(versions.single['dateEffet'], '2026-12-09');
    // Relu par le registre : l'archivé n'est plus proposé, mais une fiche qui le porte le lit toujours.
    ListesReference.brancher(() => m.collection(parCollectionParametres).toutes, horloge: () => DateTime(2026, 12, 9));
    addTearDown(ListesReference.debrancher);
    expect([for (final e in ListesReference.entrees(cleDemUrgences)) e.code], ['normale', 'urgence_vitale']);
    expect(ListesReference.libelleDe(cleDemUrgences, 'urgente'), 'Urgente');
    await _fin(t);
  });

  testWidgets('M (VM-25) : la composition d’un kit se gère dans la même fenêtre, quantité comprise ; UNE version datée', (t) async {
    final m = _magasin();
    await _panneau(t, m, cleKitCompositionBloc);
    await t.tap(find.byKey(const Key('parametre:liste:$cleKitCompositionBloc')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('liste:quantite:dantrolene_20mg')), findsOneWidget);
    await t.tap(find.byKey(const Key('liste:changer-quantite:dantrolene_20mg')));
    await t.pumpAndSettle();
    await saisir(t, 'nouvelleQuantite', '10');
    await t.tap(find.byKey(const Key('liste:quantite:ok')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('liste:archiver:mandrin_intubation')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('liste:enregistrer')));
    await t.pumpAndSettle();
    final v = [for (final f in m.collection(parCollectionParametres).toutes) if (f['cle'] == cleKitCompositionBloc) f].single;
    final l = lireListeReglable(v['valeur']);
    expect(l.firstWhere((e) => e.code == 'dantrolene_20mg').quantite, 10);
    expect(l.firstWhere((e) => e.code == 'mandrin_intubation').archive, isTrue);
    expect(kitCompositionDe(v['valeur']).any((e) => e['code'] == 'mandrin_intubation'), isFalse, reason: 'une ligne archivée ne se contrôle plus');
    await _fin(t);
  });

  testWidgets('archiver le dernier élément actif est refusé en le nommant', (t) async {
    final m = _magasin();
    await _panneau(t, m, cleDemUrgences);
    await t.tap(find.byKey(const Key('parametre:liste:$cleDemUrgences')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('liste:archiver:urgente')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('liste:archiver:normale')));
    await t.pumpAndSettle();
    expect(find.textContaining('LISTE_DERNIER_ELEMENT'), findsWidgets);
    expect(find.byKey(const Key('liste:archiver:normale')), findsOneWidget, reason: 'rien n’a changé');
    await _fin(t);
  });
}
