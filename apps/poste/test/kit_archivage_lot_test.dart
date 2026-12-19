// L'ARCHIVAGE EN LOT du tableau commun (Direction, constat du 03/12/2026 : « le bouton rouge Archiver ne s'affiche pas dans toutes les tables quand on
// sélectionne une ligne »). Le composant : une sélection fait paraître la commande rouge « Archiver » ; sans sélection, la barre est masquée ; sans le droit,
// la commande est ABSENTE ; un lot où une ligne est refusée dit combien de lignes sont archivées et lesquelles sont refusées (code, motif, geste) ; RG-14 :
// archivage logique, annulable, aucune suppression physique.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/core/jetons_shell.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/shell/contexte_ecran.dart';

import 'aide_polices.dart';

Magasin magasin() => Magasin({
      'audit': const <Fiche>[],
      'rbac': const <Fiche>[],
      'parametres': const <Fiche>[],
      'usagesParametres': const <Fiche>[],
      'objets': [
        for (var i = 1; i <= 4; i++) {'id': 'o$i', 'nom': 'Objet $i', 'statut': 'actif'}
      ],
    }, 'POSTE', const {});

const colonnes = [ColonneTableau(cle: 'nom', libelle: 'Nom')];

Future<void> monter(WidgetTester t, Magasin m, {Droit droit = const Droit(voir: true, editer: true, annuler: true), RefusArchivage? Function(Fiche)? refuser}) async {
  t.view.physicalSize = const Size(1800, 1200);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final col = m.collection('objets');
  await t.pumpWidget(MaterialApp(
      theme: ThemeData(fontFamily: 'Inter', useMaterial3: true),
      home: ContexteEcran(
          ecranId: 'm6-transferts',
          role: 'medecin',
          droit: droit,
          magasin: m,
          aller: (_) {},
          utilisateur: 'Agent de test',
          horloge: () => DateTime(2026, 12, 3, 10),
          child: Scaffold(
              backgroundColor: JetonsShell.navy50,
              body: SingleChildScrollView(
                  child: ListenableBuilder(
                      listenable: col,
                      builder: (_, __) => TableauSigh(
                          titre: 'Objets',
                          nomExport: 'objets',
                          colonnes: colonnes,
                          lignes: col.actives,
                          archivage: ArchivageLot(collection: col, droit: droit.annuler, refuser: refuser, entite: 'objet'))))))));
}

Future<void> pomper(WidgetTester t) async {
  for (var i = 0; i < 6; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Finder get cases => find.bySemanticsLabel('Sélectionner la ligne');
Finder get boutonArchiver => find.byKey(const Key('kit:tableau-archiver-selection'));

Future<void> confirmer(WidgetTester t, String motif) async {
  await t.enterText(find.byType(TextField).last, motif);
  await t.pump();
  await t.tap(find.widgetWithText(BoutonSigh, 'Archiver').last);
  await pomper(t);
}

void main() {
  setUpAll(chargerPolices);

  testWidgets('aucune sélection : la barre (et sa commande rouge) est masquée ; une ligne cochée : « Archiver » paraît', (t) async {
    await monter(t, magasin());
    expect(find.byKey(const Key('kit:tableau-selection')), findsNothing);
    expect(boutonArchiver, findsNothing);
    expect(cases, findsWidgets, reason: 'un tableau dont les fiches s’archivent porte ses cases');
    await t.tap(cases.first);
    await t.pump();
    expect(find.byKey(const Key('kit:tableau-selection')), findsOneWidget);
    expect(boutonArchiver, findsOneWidget);
    expect(find.descendant(of: boutonArchiver, matching: find.text('Archiver')), findsOneWidget);
    await t.tap(find.text('Tout désélectionner'));
    await t.pump();
    expect(boutonArchiver, findsNothing);
    await t.pump(const Duration(seconds: 10));
  });

  testWidgets('rôle en lecture seule (pas de droit d’annuler) : la commande est ABSENTE, jamais grisée', (t) async {
    await monter(t, magasin(), droit: const Droit(voir: true, editer: false, annuler: false));
    await t.tap(cases.first);
    await t.pump();
    expect(find.byKey(const Key('kit:tableau-selection')), findsOneWidget, reason: 'la barre existe (export, impression) mais sans commande d’archivage');
    expect(boutonArchiver, findsNothing);
    expect(find.text('Archiver'), findsNothing);
    await t.pump(const Duration(seconds: 10));
  });

  testWidgets('deux lignes cochées : une confirmation avec motif, puis « 2 archivés », archivage logique annulable', (t) async {
    final m = magasin();
    await monter(t, m);
    await t.tap(cases.at(0));
    await t.tap(cases.at(1));
    await t.pump();
    await t.tap(boutonArchiver);
    await pomper(t);
    expect(find.text('Archiver 2 enregistrements ?'), findsOneWidget);
    // Le motif est obligatoire : sans lui, rien n'est archivé.
    await t.tap(find.widgetWithText(BoutonSigh, 'Archiver').last);
    await pomper(t);
    expect(m.collection('objets').archivees, isEmpty);
    await confirmer(t, 'Saisie en double');
    final col = m.collection('objets');
    expect(col.archivees.map((f) => f['id']), ['o1', 'o2']);
    expect(col.actives.length, 2);
    expect(col.toutes.length, 4, reason: 'RG-14 : rien n’est supprimé');
    expect(col.archivees.first['statut'], 'archive');
    expect(find.text('2 enregistrement(s) archivé(s).'), findsOneWidget);
    expect(find.byKey(const Key('kit:tableau-selection')), findsNothing, reason: 'les lignes archivées sortent de la sélection');
    // Annulable depuis le message.
    await t.tap(find.text('Annuler').last);
    await pomper(t);
    expect(col.archivees, isEmpty);
    await t.pump(const Duration(seconds: 10));
  });

  testWidgets('un lot avec un refus : les autres sont archivées, le message dit combien et laquelle est refusée (code, motif, geste)', (t) async {
    final m = magasin();
    await monter(t, m,
        refuser: (f) => f['id'] == 'o2'
            ? const RefusArchivage(code: 'OBJET_OCCUPE', motif: 'L’objet est occupé.', geste: 'Libérer l’objet puis recommencer.')
            : null);
    for (var i = 0; i < 3; i++) {
      await t.tap(cases.at(i));
    }
    await t.pump();
    await t.tap(boutonArchiver);
    await pomper(t);
    await confirmer(t, 'Nettoyage');
    final col = m.collection('objets');
    expect(col.archivees.map((f) => f['id']), ['o1', 'o3']);
    expect(col.parId('o2')!['statut'], 'actif', reason: 'la ligne refusée n’est pas touchée');
    expect(find.text('2 enregistrement(s) archivé(s).'), findsOneWidget);
    expect(find.text('1 ligne n’a pas été archivée.'), findsOneWidget);
    expect(find.textContaining('OBJET_OCCUPE'), findsOneWidget);
    expect(find.textContaining('Libérer l’objet'), findsOneWidget);
    expect(find.textContaining('Objet 2'), findsWidgets);
    await t.pump(const Duration(seconds: 10));
  });

  testWidgets('tout est refusé : aucune confirmation, aucune écriture, un refus nommé', (t) async {
    final m = magasin();
    await monter(t, m, refuser: (f) => const RefusArchivage(code: 'TOUT_REFUSE', motif: 'Rien ne s’archive ici.', geste: 'Voir l’administrateur.'));
    await t.tap(cases.at(0));
    await t.pump();
    await t.tap(boutonArchiver);
    await pomper(t);
    expect(find.textContaining('Archivage logique'), findsNothing, reason: 'pas de modale de confirmation quand rien ne peut être archivé');
    expect(find.text('Archivage refusé.'), findsOneWidget);
    expect(find.textContaining('TOUT_REFUSE'), findsOneWidget);
    expect(m.collection('objets').archivees, isEmpty);
    await t.pump(const Duration(seconds: 10));
  });

  testWidgets('une garde de la collection (écriture refusée) est dite comme un refus nommé, sans rien écrire pour cette ligne', (t) async {
    final m = magasin();
    m.collection('objets').garder((op, f) => op == 'archiver' && f['id'] == 'o1' ? 'Exercice clos.' : null);
    await monter(t, m);
    await t.tap(cases.at(0));
    await t.tap(cases.at(1));
    await t.pump();
    await t.tap(boutonArchiver);
    await pomper(t);
    await confirmer(t, 'Essai');
    expect(m.collection('objets').archivees.map((f) => f['id']), ['o2']);
    expect(find.textContaining('ECRITURE_REFUSEE'), findsOneWidget);
    await t.pump(const Duration(seconds: 10));
  });

  testWidgets('annuler la confirmation : rien n’est archivé et la sélection reste', (t) async {
    final m = magasin();
    await monter(t, m);
    await t.tap(cases.at(0));
    await t.pump();
    await t.tap(boutonArchiver);
    await pomper(t);
    await t.tap(find.widgetWithText(BoutonSigh, 'Annuler').last);
    await pomper(t);
    expect(m.collection('objets').archivees, isEmpty);
    expect(find.byKey(const Key('kit:tableau-selection')), findsOneWidget);
    await t.pump(const Duration(seconds: 10));
  });
}
