import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/core/config_poste.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/import/classeur_xlsx.dart' as xlsx;
import 'package:sigh_poste/kit/export_tableau.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/main.dart';

import 'aide_polices.dart';

/// « Statistiques RH » (module RH, lot 5b, Direction, 24/11/2026) : rangée « RH » du ruban Pilotage, ouverture sous le geste réservé, filtres, indicateurs, graphiques accessibles, masquage des petits
/// effectifs (écran ET export), blocs de montants ABSENTS sans le droit de rémunération, « Non calculable » nommant la donnée manquante, export xlsx relu, journal sans valeur.
/// Captures (sur demande) : `SIGH_CAPTURES=1 flutter test test/pil_stats_rh_test.dart` écrit dans docs/modifications/captures-direction-2026-11-24. AGENTS FICTIFS.
final donnees = DonneesNavigation.depuisDossier();
final auj = DateTime(2026, 11, 24, 10);
final bool _captures = Platform.environment['SIGH_CAPTURES'] != null;
const _sortie = '../../docs/modifications/captures-direction-2026-11-24';

/// Quatorze agents fictifs : « Soins » (9, visible), « Direction » (2) et « Administration » (3) (masqués : petit effectif, et leur somme atteint le seuil). Un poste de soins sans titulaire.
Magasin magasin({bool dates = true, bool vide = false}) {
  final m = Magasin.depuisDossier([...Magasin.collectionsDuJeu], 'assets/donnees/jeu')..horloge = (() => auj);
  if (vide) {
    m.collection('personnel').remplacerContenu([]);
    return m;
  }
  final agents = <Map<String, Object?>>[];
  final affectations = <Map<String, Object?>>[];
  final lignes = <Map<String, Object?>>[];
  void agent(String id, String service, String fonction, String cat, String sexe, int salaire, String poste, String embauche) {
    agents.add({
      'id': id,
      'matricule': id,
      'nomComplet': 'AGENT $id',
      'nom': 'AGENT',
      'prenom': id,
      'sexe': sexe,
      'fonction': fonction,
      'poste': poste,
      'service': service,
      'categorie': cat,
      'salaireBase': salaire,
      'dateEmbauche': embauche,
      if (dates) 'dateNaissance': '19${70 + agents.length}-04-12',
      'statut': 'actif',
    });
    affectations.add({'id': 'AFP-$id', 'lignee': 'AFP-$id', 'version': 1, 'agentId': id, 'posteId': 'PST-$service', 'serviceId': service, 'debut': embauche, 'fin': null, 'type': 'principale', 'motif': 'test', 'auteur': 'test', 'statut': 'actif'});
    lignes.add({'id': 'REM-$id', 'agentId': id, 'type': 'remuneration', 'dateEffet': embauche, 'nouveauMontant': salaire, 'motif': 'test', 'auteur': 'test', 'statut': 'validee', 'validateur': 'autre', 'retroactive': false});
  }

  for (var i = 1; i <= 9; i++) {
    agent('S$i', 'Soins', i <= 6 ? 'infirmier' : 'aide_soignant', i <= 6 ? 'B' : 'C', i.isEven ? 'F' : 'M', 180000 + i * 3000, 'Infirmier', '202${i % 5}-0${(i % 8) + 1}-15');
  }
  for (var i = 1; i <= 2; i++) {
    agent('D$i', 'Direction', 'direction', 'A', 'F', 987000 + i, 'Directeur', '2019-01-10');
  }
  for (var i = 1; i <= 3; i++) {
    agent('M$i', 'Administration', 'administratif', 'D', 'M', 345000 + i, 'Comptable', '2018-02-10');
  }
  m.collection('personnel').remplacerContenu(agents);
  m.collection('postes').remplacerContenu([
    {'id': 'PST-Soins', 'poste': 'Infirmier', 'effectif': 10, 'service': 'Soins', 'statut': 'actif'},
    {'id': 'PST-Direction', 'poste': 'Directeur', 'effectif': 2, 'service': 'Direction', 'statut': 'actif'},
    {'id': 'PST-Administration', 'poste': 'Comptable', 'effectif': 3, 'service': 'Administration', 'statut': 'actif'},
    {'id': 'PST-Pharmacie', 'poste': 'Pharmacien', 'effectif': 2, 'service': 'Soins', 'statut': 'actif'},
  ]);
  m.collection(colAffectations).remplacerContenu(affectations);
  m.collection(colLignesRemuneration).remplacerContenu(lignes);
  return m;
}

Future<void> monter(WidgetTester t, Magasin m, {String role = 'da', String ecran = 'pil-stats-rh', double hauteur = 1400}) async {
  t.view.physicalSize = Size(1440, hauteur);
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

void cas(String nom, Future<void> Function(WidgetTester) corps) => testWidgets(nom, (t) async {
      await corps(t);
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 10));
    });

/// Tout le texte affiché à l'écran (les `Text` et les `Text.rich`).
String texteEcran(WidgetTester t) => [
      for (final w in t.widgetList<Text>(find.byType(Text))) w.data ?? w.textSpan?.toPlainText() ?? '',
    ].join('\n');

bool aLeGeste(Magasin m, String role, String geste) => DroitsGestes(fiches: m.collection('rbac').actives, estArchive: donnees.matrice.estArchive).peut(role, geste);

late Future<String> Function(List<int>, String) _avant;
final List<(List<int>, String)> _ecrits = [];

void main() {
  setUpAll(chargerPolices);
  setUp(() {
    _avant = ExportPoste.enregistrer;
    _ecrits.clear();
    ExportPoste.enregistrer = (o, n) async {
      _ecrits.add((o, n));
      return '/export/$n';
    };
  });
  tearDown(() {
    ExportPoste.enregistrer = _avant;
    ToastsSigh.viderPourTests();
  });

  test('écart voulu (24/11/2026) : « Statistiques RH » au méga-menu « Pilotage & analyse », réservé au geste rh_statistiques', () {
    final e = donnees.manifeste.ecran(DonneesNavigation.ecranStatsRh)!;
    expect(e.label, 'Statistiques RH');
    expect(e.domaine, 'Pilotage');
    expect(e.moduleLabel, 'Pilotage & analyse');
    expect(donnees.manifeste.rangeeDe(e.id)!.label, 'Pilotage & analyse');
    final m = magasin();
    for (final r in donnees.matrice.rolesBruts.map((r) => '${r['id']}')) {
      expect(donnees.matrice.peutVoir(r, e.id), aLeGeste(m, r, gesteRhStatistiques), reason: 'rôle $r : l’écran suit le geste, rien d’autre');
    }
    // La RH est un rôle ARCHIVÉ dans cette clinique (rbac.json) : un rôle archivé ne détient rien ; la fonction se lit chez la Direction, la DAF et l’administrateur.
    final avec = ['direction', 'da', 'admin'];
    for (final r in avec) {
      expect(donnees.matrice.peutVoir(r, e.id), isTrue, reason: r);
    }
    expect(donnees.matrice.peutVoir('caissier', e.id), isFalse);
    // Idempotent.
    final j = DonneesNavigation.adapterManifesteJson(DonneesNavigation.adapterManifesteJson((jsonDecodeFichier('assets/donnees/manifeste.json'))));
    expect((j['ecrans'] as List).where((x) => (x as Map)['id'] == e.id), hasLength(1));
    expect((j['modules'] as List).where((x) => (x as Map)['label'] == 'Pilotage RH'), isEmpty, reason: 'la rangée « Pilotage RH » est retirée (26/11/2026)');
  });

  test('26/11/2026 : « Statistiques RH » n’est cité que par la rangée principale « Pilotage & analyse » (la rangée « Pilotage RH » est retirée)', () {
    final pil = donnees.manifeste.rangees.firstWhere((r) => r.code == 'PIL' && !r.alias && !r.secondaire);
    expect(pil.label, 'Pilotage & analyse');
    // ADAPTÉ (décision de la Direction du 08/12/2026, nuit, « rubans par parcours », `planRubans`) : l'ordre du méga-menu « Pilotage & analyse » est celui du plan
    // (statistiques RH, des assurances, des dotations, puis le tableau de bord de l'administrateur) ; l'écran y est une seule fois.
    expect(pil.ecrans, contains(DonneesNavigation.ecranStatsRh));
    expect(pil.ecrans.where((x) => x == DonneesNavigation.ecranStatsRh), hasLength(1));
    expect(donnees.manifeste.rangees.where((r) => r.label == 'Pilotage RH'), isEmpty);
    expect(donnees.manifeste.rangeeDe(DonneesNavigation.ecranStatsRh)!.label, 'Pilotage & analyse');
    // Le même droit dans les deux rangées : un seul écran, réservé au geste rh_statistiques.
    expect(donnees.matrice.peutVoir('caissier', DonneesNavigation.ecranStatsRh), isFalse);
    expect(donnees.matrice.peutVoir('direction', DonneesNavigation.ecranStatsRh), isTrue);
    final j = DonneesNavigation.adapterManifesteJson(DonneesNavigation.adapterManifesteJson((jsonDecodeFichier('assets/donnees/manifeste.json'))));
    final p = (j['modules'] as List).cast<Map>().firstWhere((m) => m['code'] == 'PIL' && m['alias'] != true && m['secondaire'] != true);
    expect((p['ecrans'] as List).where((x) => x == DonneesNavigation.ecranStatsRh), hasLength(1), reason: 'idempotent');
  });

  test('26/11/2026 : « Baseline 2025 » devient « Exercice de référence » au ruban et au fil d’Ariane (aucune année dans le libellé)', () {
    final e = donnees.manifeste.ecran('m12-baseline-2025')!;
    expect(e.label, DonneesNavigation.libelleEcranReferenceFinanciere);
    expect(e.label, isNot(contains('2025')));
  });

  test('héros : le personnel, les affectations, le pilotage RH (chacun absent si son écran est fermé au rôle)', () {
    final l = boutonsHerosEcran(DonneesNavigation.ecranStatsRh);
    expect(l.map((b) => b.cible), ['m10-personnel', 'm10-affectations', 'dash-rh']);
    expect(l.last.libelle, 'Pilotage RH');
  });

  cas('la direction financière (droit de rémunération) : indicateurs dont la masse salariale, blocs d’effectifs, de mouvements, de vacance et de montants', (t) async {
    await monter(t, magasin(), role: 'da');
    expect(find.text('Statistiques RH'), findsWidgets);
    // Direction, 01/12/2026 : quatre cartes ; l'ancienneté moyenne et la masse salariale du mois ne sont plus des cartes.
    for (final l in ['Effectif à la date de référence', 'Turnover de la période', 'Taux d’occupation des postes', 'Places vacantes']) {
      expect(find.text(l), findsOneWidget, reason: l);
    }
    expect(find.textContaining('Masse salariale de novembre 2026'), findsNothing); // Direction, 01/12/2026 : plus une carte KPI ; le bloc « Évolution de la masse salariale » la porte.
    expect(find.byKey(const Key('stat:barres:effectif_service')), findsOneWidget);
    expect(find.byKey(const Key('stat:pyramide:pyramide_age')), findsOneWidget);
    expect(find.byKey(const Key('stat:barres:masse_salariale')), findsOneWidget);
    expect(find.byKey(const Key('stat:barres:salaire_categorie')), findsOneWidget);
    expect(find.text('Évolution de la masse salariale'), findsOneWidget);
    expect(find.text('Salaire moyen par catégorie'), findsOneWidget);
    expect(find.byKey(const Key('stat:exporter')), findsOneWidget);
    // Un petit service est masqué, jamais écrit comme nombre ; la catégorie « A » (2 agents) ne livre pas son salaire.
    expect(find.text('Effectif trop faible'), findsWidgets);
    expect(texteEcran(t).contains('987'), isFalse, reason: 'le salaire d’une catégorie de petit effectif ne s’affiche pas');
    await capturer(t, 'rh-lot5b-statistiques-avec-remuneration');
  });

  cas('sans le droit de rémunération (l’administrateur) : l’écran s’ouvre, aucune tuile ni bloc de montant, aucun FCFA', (t) async {
    final m = magasin();
    expect(aLeGeste(m, 'admin', gesteRhStatistiques), isTrue);
    expect(aLeGeste(m, 'admin', gesteRhConsulterRemuneration), isFalse);
    await monter(t, m, role: 'admin');
    expect(find.text('Effectif à la date de référence'), findsOneWidget);
    expect(find.textContaining('Masse salariale'), findsNothing);
    expect(find.text('Évolution de la masse salariale'), findsNothing);
    expect(find.text('Salaire moyen par catégorie'), findsNothing);
    expect(find.byKey(const Key('stat:barres:masse_salariale')), findsNothing);
    expect(find.byKey(const Key('stat:barres:salaire_categorie')), findsNothing);
    expect(texteEcran(t).contains('FCFA'), isFalse);
    expect(find.byKey(const Key('stat:exporter')), findsOneWidget);
    await capturer(t, 'rh-lot5b-statistiques-sans-remuneration');
  });

  cas('graphiques accessibles : le texte alternatif de chaque graphique dit les étiquettes et les valeurs, « Effectif trop faible » comprise', (t) async {
    final h = t.ensureSemantics();
    await monter(t, magasin(), role: 'da');
    expect(find.bySemanticsLabel(RegExp(r'^Graphique en barres, Effectif par service\..*Soins : 9.*Direction : Effectif trop faible')), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp(r'^Graphique en barres, Pyramide des âges\.')), findsOneWidget);
    h.dispose();
  });

  cas('données manquantes : « Non calculable » nomme la donnée (date de naissance), jamais zéro', (t) async {
    await monter(t, magasin(dates: false), role: 'da', hauteur: 3400);
    expect(find.byKey(const Key('stat:non-calculable')), findsWidgets);
    expect(find.textContaining('Donnée manquante : date de naissance'), findsWidgets);
    expect(find.textContaining('Donnée manquante : date de sortie'), findsWidgets, reason: 'le turnover nomme aussi ce qui manque');
    await capturer(t, 'rh-lot5b-statistiques-non-calculable');
  });

  cas('aucun agent : état vide utile, avec le chemin vers le personnel', (t) async {
    await monter(t, magasin(vide: true), role: 'da');
    expect(find.textContaining('Aucun agent enregistré'), findsOneWidget);
    expect(find.byKey(const Key('stat:vers-personnel')), findsOneWidget);
    await capturer(t, 'rh-lot5b-statistiques-vide');
  });

  cas('aucun agent à la date de référence : le dit et propose de changer le filtre', (t) async {
    final m = magasin();
    m.collection('personnel').remplacerContenu([for (final p in m.collection('personnel').toutes) {...p, 'dateEmbauche': '2027-01-01'}]);
    await monter(t, m, role: 'da');
    expect(find.textContaining('Aucun agent à cette date'), findsOneWidget);
    expect(find.textContaining('Changer la date de référence ou le service'), findsOneWidget);
  });

  cas('export xlsx : une feuille par bloc, synthèse (filtres, période, date), notes de méthode ; petit effectif masqué ; montants avec le droit', (t) async {
    final m = magasin();
    await monter(t, m, role: 'da');
    await t.tap(find.byKey(const Key('stat:exporter')));
    await attendre(t);
    await t.tap(find.byKey(const Key('stat:export-xlsx')));
    await attendre(t);
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await attendre(t);
    expect(_ecrits, hasLength(1));
    expect(_ecrits.single.$2, 'statistiques-rh-20261124.xlsx');
    final feuilles = xlsx.lireClasseur(_ecrits.single.$1);
    final noms = [for (final f in feuilles) f.nom];
    expect(noms.first, 'Synthèse');
    expect(noms, containsAll(['Indicateurs', 'Effectif par service', 'Pyramide des âges', 'Masse salariale par mois', 'Salaire moyen par catégorie', 'Notes de méthode']));
    String txt(String nom) => feuilles.firstWhere((f) => f.nom == nom).lignes.map((l) => l.join(' | ')).join('\n');
    expect(txt('Synthèse'), contains('24/11/2026'));
    expect(txt('Synthèse'), contains('Tous les services'));
    expect(txt('Synthèse'), contains('du 01/01/2026 au 24/11/2026'));
    expect(txt('Notes de méthode'), contains('Une cellule de moins de 5 agents est masquée'));
    final service = feuilles.firstWhere((f) => f.nom == 'Effectif par service').lignes;
    expect(service.firstWhere((l) => l.first == 'Direction')[1], 'Effectif trop faible');
    expect(service.firstWhere((l) => l.first == 'Soins')[1], 9);
    expect(txt('Masse salariale par mois'), contains('Novembre 2026'));
    // La catégorie « A » (2 agents) : le salaire n'est écrit nulle part.
    expect(_ecrits.single.$1.length, greaterThan(1000));
    for (final f in feuilles) {
      expect(f.lignes.map((l) => l.join('|')).join().contains('987001'), isFalse, reason: 'feuille ${f.nom}');
    }
    // Journal : qui, quand (la ligne), filtres ; ni valeur ni agent.
    final j = m.collection('audit').toutes.where((x) => '${x['action']}' == actionJournalExport && '${x['reference']}' == 'statistiques-rh').toList();
    expect(j, hasLength(1));
    final detail = '${j.single}';
    expect(detail.contains('xlsx'), isTrue);
    expect(detail.contains('AGENT'), isFalse);
    expect(detail.contains('987001'), isFalse);
  });

  cas('export sans le droit de rémunération : aucun montant, aucune feuille de montants', (t) async {
    await monter(t, magasin(), role: 'admin');
    await t.tap(find.byKey(const Key('stat:exporter')));
    await attendre(t);
    await t.tap(find.byKey(const Key('stat:export-xlsx')));
    await attendre(t);
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await attendre(t);
    expect(_ecrits, hasLength(1));
    final feuilles = xlsx.lireClasseur(_ecrits.single.$1);
    final noms = [for (final f in feuilles) f.nom];
    expect(noms.any((n) => n.contains('Masse') || n.contains('Salaire')), isFalse);
    final tout = [for (final f in feuilles) ...f.lignes.map((l) => l.join('|'))].join('\n');
    expect(tout.contains('FCFA'), isFalse);
    expect(tout.contains('987'), isFalse);
    expect(tout, contains('Non inclus'));
    final service = feuilles.firstWhere((f) => f.nom == 'Effectif par service').lignes;
    expect(service.firstWhere((l) => l.first == 'Administration')[1], 'Effectif trop faible');
  });

  cas('export PDF : l’aperçu sur le papier à en-tête, mêmes droits (l’administrateur n’y trouve aucun montant) ; journalisé', (t) async {
    final m = magasin();
    await monter(t, m, role: 'admin');
    await t.tap(find.byKey(const Key('stat:exporter')));
    await attendre(t);
    await t.tap(find.byKey(const Key('stat:export-pdf')));
    await attendre(t);
    expect(find.text('Statistiques RH'), findsWidgets);
    expect(find.textContaining('Du 01/01/2026 au 24/11/2026'), findsWidgets);
    expect(find.text('Enregistrer en PDF'), findsOneWidget);
    expect(texteEcran(t).contains('FCFA'), isFalse);
    expect(texteEcran(t), contains('Effectif trop faible'));
    final j = m.collection('audit').toutes.where((x) => '${x['action']}' == actionJournalExport && '${x['reference']}' == 'statistiques-rh').toList();
    expect(j, hasLength(1));
    expect('${j.single}'.contains('pdf'), isTrue);
    await capturer(t, 'rh-lot5b-statistiques-export-pdf');
  });

  cas('un rôle sans le geste : l’écran n’est pas ouvert (aucune tuile, aucune commande d’export)', (t) async {
    final m = magasin();
    await monter(t, m, role: 'caissier');
    expect(find.byKey(const Key('stat:exporter')), findsNothing);
    expect(find.text('Effectif à la date de référence'), findsNothing);
  });
}

Map<String, Object?> jsonDecodeFichier(String chemin) => (jsonDecode(File(chemin).readAsStringSync()) as Map).cast<String, Object?>();
