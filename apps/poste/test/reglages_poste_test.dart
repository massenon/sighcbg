import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sigh_poste/core/config_poste.dart';
import 'package:sigh_poste/core/controleur_poste.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/core/parametres_poste.dart';
import 'package:sigh_poste/main.dart';
import 'package:sigh_poste/modules/reglages_poste.dart';
import 'package:sigh_poste/mere/activation.dart';
import 'package:sigh_poste/mere/client_mere.dart';
import 'package:sigh_poste/sync/etat_sync.dart';

import 'activation_test.dart' show FauxService;

/// Relais simulé qui applique la règle du vrai : une seule mère.
/// Comme le vrai (`RelaisController::activerMere`) : le refus nomme l'ancienne mère et dit si elle bat ; un remplacement exige son nom ; une mère vivante ne se remplace pas.
RelaisMere relaisUnique(List<String> journal, {String? dejaActive, bool silencieuse = true}) =>
    RelaisMereHttp(
      base: Uri.parse('https://relais.test'),
      secretMere: 's3cret',
      client: MockClient((req) async {
        journal.add('${req.method} ${req.url.path} ${req.headers['x-mere']}${req.body.contains('"remplacer":true') ? ' ${req.body}' : ''}');
        if (dejaActive != null && req.url.path == '/mere/activer') {
          final corps = jsonDecode(req.body) as Map;
          final plus = '"etiquette_actuelle":"$dejaActive","silencieuse":$silencieuse';
          if (corps['remplacer'] == true && !silencieuse) return http.Response('{"code":"mere_vivante","motif":"La mère « $dejaActive » a battu.",$plus}', 409);
          if (corps['remplacer'] == true && '${corps['confirmation']}'.trim().toLowerCase() == dejaActive.toLowerCase()) return http.Response('{"ok":true}', 200);
          if (corps['remplacer'] == true) return http.Response('{"code":"confirmation_remplacement_invalide","motif":"Le nom saisi n’est pas celui de l’ancienne mère.",$plus}', 422);
          return http.Response(
              '{"code":"mere_deja_active","motif":"Une mère est déjà active : « $dejaActive ».",$plus}',
              409, headers: {'content-type': 'application/json; charset=utf-8'});
        }
        return http.Response('{"ok":true}', 200);
      }),
    );

final donnees = DonneesNavigation.depuisDossier();

ControleurPoste controleur(
    {String? dejaActive, bool silencieuse = true, List<String>? journal, FauxService? service}) {
  final j = journal ?? <String>[];
  final act = ActivationMere(
      stockage: StockageMemoire(),
      service: service ?? FauxService(),
      relaisPour: (_, __) => relaisUnique(j, dejaActive: dejaActive, silencieuse: silencieuse));
  return ControleurPoste(
      activation: act,
      config: const ConfigPoste(mode: ModePoste.fileul, role: 'admin'));
}

// 08/12/2026 : les rubans Caisse, Compta, Assurance, Maternité et Dotations allongent la rangée d'onglets (liste construite à la demande) : la fenêtre d'essai est assez
// large pour que tous les onglets, « Système » et « Poste mère » compris, soient construits.
Future<void> monter(WidgetTester t, ControleurPoste c, {Size taille = const Size(3200, 1400), SourceEtatSync? etat}) async {
  t.view.physicalSize = taille;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  await t.pumpWidget(SighPoste(
      donnees: donnees,
      controleur: c,
      etatSync: etat,
      client: ClientMere(base: Uri.parse('http://x'), secretAdmin: 's')));
  await t.pump();
}

/// « Réseau & Poste » → « Ce poste (mode fileul / mère) » : le geste de l'agent dans le ruban.
/// ADAPTÉ (décision de la Direction du 08/12/2026, nuit, « Rubans par parcours ») : « Ce poste » quitte « Système » pour le ruban « Réseau & Poste » (nom technique
/// `DonneesNavigation.domaineRubanPosteMere`, seul méga-menu visible sur un fileul).
Future<void> ouvrirPoste(WidgetTester t) async {
  const ruban = Key('domaine-${DonneesNavigation.domaineRubanPosteMere}');
  await t.scrollUntilVisible(find.byKey(ruban), 200, scrollable: find.descendant(of: find.byKey(const Key('onglets-domaines')), matching: find.byType(Scrollable)));
  await t.ensureVisible(find.byKey(ruban));
  await t.pump();
  await t.tap(find.byKey(ruban));
  await t.pump();
  // Le panneau du ruban est borné (360 px) et défile : sur la MÈRE, ses rangées repoussent « Ce poste » sous le pli ; l'agent fait défiler jusqu'à la pastille.
  await t.ensureVisible(find.byKey(const Key('pastille-cfg-poste')));
  await t.pump();
  await t.tap(find.byKey(const Key('pastille-cfg-poste')));
  await t.pumpAndSettle();
}

/// ADAPTÉ (décisions de la Direction du 08/12/2026, nuit, et du 09/12/2026 « Fileul ») : un FILEUL voit le ruban « Réseau & Poste » (nom technique « Poste mère »)
/// avec le SEUL méga-menu « Ce poste » ; les modules de la mère (`mere-…`) n'y sont jamais. Le panneau est refermé après la lecture.
Future<void> sansModulesMere(WidgetTester t) async {
  final ruban = find.byKey(const Key('domaine-${DonneesNavigation.domaineRubanPosteMere}'));
  if (ruban.evaluate().isEmpty) return;
  await t.ensureVisible(ruban);
  await t.tap(ruban);
  await t.pump();
  expect(find.byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key as ValueKey<String>).value.startsWith('pastille-mere-')), findsNothing,
      reason: 'aucun module de la mère sur un fileul');
  if (find.byKey(const Key('panneau-ruban')).evaluate().isNotEmpty) {
    await t.tap(ruban);
    await t.pump();
  }
}

Future<void> remplir(WidgetTester t) async {
  await t.enterText(find.byKey(const Key('relais')), 'https://relais.test');
  await t.enterText(find.byKey(const Key('secret')), 's3cret');
  await t.enterText(find.byKey(const Key('cle')), 'CLE-DE-CLINIQUE-0123456789');
}

void main() {
  testWidgets(
      'un poste FILEUL activé devient MÈRE sans recompiler : les modules « Poste mère » apparaissent',
      (t) async {
    final c = controleur();
    await monter(t, c);
    await sansModulesMere(t);
    await ouvrirPoste(t);
    expect(find.text('Ce poste est un poste fileul'), findsOneWidget);
    await remplir(t);
    await t.tap(find.byKey(const Key('activer')));
    await t.pumpAndSettle();
    expect(find.text('SIGH — poste mère'), findsOneWidget);
    expect(find.byKey(const Key('domaine-Poste mère')), findsOneWidget);
    expect(find.byKey(const Key('domaine-Soins')), findsOneWidget,
        reason: 'la mère garde les domaines du fileul');
  });

  testWidgets(
      'une mère déjà active : le refus du relais s\'affiche TEL QUEL, le poste reste fileul',
      (t) async {
    final c = controleur(dejaActive: 'Serveur DAF');
    await monter(t, c);
    await ouvrirPoste(t);
    await remplir(t);
    await t.tap(find.byKey(const Key('activer')));
    await t.pumpAndSettle();
    expect(find.textContaining('Serveur DAF'), findsOneWidget);
    expect(find.text('SIGH — Gestion hospitalière'), findsOneWidget);
    await sansModulesMere(t);
    expect(find.byKey(const Key('remplacer')), findsOneWidget,
        reason: 'la reprise explicite n\'est proposée qu\'après ce refus');
  });

  testWidgets('REMPLACEMENT DE LA MÈRE : confirmation renforcée (nom de l’ancienne mère) ; un nom faux ne part pas ; le bon nom remplace et le poste devient mère', (t) async {
    final journal = <String>[];
    final c = controleur(dejaActive: 'Serveur DAF', journal: journal);
    await monter(t, c);
    await ouvrirPoste(t);
    await remplir(t);
    await t.tap(find.byKey(const Key('activer')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('remplacer')));
    await t.pumpAndSettle();
    expect(find.textContaining('ne bat plus'), findsOneWidget);
    await t.enterText(find.byKey(const Key('ins:remplacer-confirmation')), 'Autre poste');
    await t.tap(find.byKey(const Key('ins:remplacer-valider')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('ins:remplacer-erreur')), findsOneWidget, reason: 'un nom faux est refusé à l’écran, rien ne part au relais');
    expect(journal.where((l) => l.contains('"remplacer":true')), isEmpty);
    await t.enterText(find.byKey(const Key('ins:remplacer-confirmation')), ' serveur daf ');
    await t.tap(find.byKey(const Key('ins:remplacer-valider')));
    await t.pumpAndSettle();
    expect(journal.last, contains('"confirmation":"serveur daf"'));
    expect(find.byKey(const Key('domaine-Poste mère')), findsOneWidget, reason: 'le poste a remplacé la mère silencieuse');
  });

  testWidgets('une mère VIVANTE : le refus est nommé (code, motif, geste) et le remplacement n’est PAS proposé', (t) async {
    final c = controleur(dejaActive: 'Serveur DAF', silencieuse: false);
    await monter(t, c);
    await ouvrirPoste(t);
    await remplir(t);
    await t.tap(find.byKey(const Key('activer')));
    await t.pumpAndSettle();
    expect(find.textContaining('mere_deja_active'), findsOneWidget);
    expect(find.byKey(const Key('remplacer')), findsNothing);
  });

  testWidgets('réglages : le secret de la mère et la clé de clinique ont leur œil, masqués par défaut', (t) async {
    await monter(t, controleur());
    await ouvrirPoste(t);
    for (final c in ['secret', 'cle']) {
      expect(t.widget<TextField>(find.byKey(Key(c))).obscureText, isTrue);
      await t.tap(find.byKey(Key('$c:oeil')));
      await t.pump();
      expect(t.widget<TextField>(find.byKey(Key(c))).obscureText, isFalse);
      await t.tap(find.byKey(Key('$c:oeil')));
      await t.pump();
      expect(t.widget<TextField>(find.byKey(Key(c))).obscureText, isTrue);
    }
  });

  testWidgets('la reprise explicite n\'est PAS proposée d\'emblée', (t) async {
    await monter(t, controleur());
    await ouvrirPoste(t);
    expect(find.byKey(const Key('remplacer')), findsNothing);
  });

  testWidgets(
      'une clé de clinique trop courte est refusée en la nommant, sans appeler le relais',
      (t) async {
    final journal = <String>[];
    await monter(t, controleur(journal: journal));
    await ouvrirPoste(t);
    await t.enterText(find.byKey(const Key('relais')), 'https://relais.test');
    await t.enterText(find.byKey(const Key('secret')), 's3cret');
    await t.enterText(find.byKey(const Key('cle')), 'courte');
    await t.tap(find.byKey(const Key('activer')));
    await t.pumpAndSettle();
    expect(
        find.textContaining('clé de clinique est obligatoire'), findsOneWidget);
    expect(journal, isEmpty);
  });

  testWidgets(
      'désactivation : le poste redevient fileul et les modules de la mère disparaissent',
      (t) async {
    final c = controleur();
    await monter(t, c);
    await ouvrirPoste(t);
    await remplir(t);
    await t.tap(find.byKey(const Key('activer')));
    await t.pumpAndSettle();
    await ouvrirPoste(t);
    await t.enterText(find.byKey(const Key('secret')), 's3cret');
    await t.tap(find.byKey(const Key('desactiver')));
    await t.pumpAndSettle();
    expect(find.text('SIGH — Gestion hospitalière'), findsOneWidget);
    await sansModulesMere(t);
  });

  testWidgets(
      'un agent sans droit d\'administrer (caissier) ne voit pas « Ce poste »',
      (t) async {
    final act = ActivationMere(
        stockage: StockageMemoire(),
        service: FauxService(),
        relaisPour: (_, __) => relaisUnique([]));
    final c = ControleurPoste(
        activation: act,
        config: const ConfigPoste(mode: ModePoste.fileul, role: 'caissier'));
    await monter(t, c);
    expect(find.byKey(const Key('domaine-Système')), findsNothing,
        reason: 'le caissier n\'a pas « Ce poste »');
    // Le ruban « Finances » s'appelle « Caisse » (Direction, 08/12/2026).
    expect(find.byKey(const Key('domaine-Caisse')), findsOneWidget);
  });

  /// L'écran seul (sans la coque) à une largeur donnée.
  Future<void> monterSeul(WidgetTester t, double largeur, {SourceEtatSync? etat}) async {
    t.view.physicalSize = Size(largeur, 1800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    await t.pumpWidget(MaterialApp(home: Scaffold(body: ReglagesPoste(controleur: controleur(), etatSync: etat))));
    await t.pump();
  }

  testWidgets('mise en page : deux blocs côte à côte sur 1200 px, formulaire à gauche, santé de la synchronisation à droite', (t) async {
    final etat = ValueNotifier(EtatSync(niveau: NiveauSync.horsLigne, enAttente: 3, depuis: DateTime.now().subtract(const Duration(minutes: 5))));
    await monterSeul(t, 1200, etat: etat);
    final g = t.getRect(find.byKey(const Key('reglages:bloc-formulaire')));
    final d = t.getRect(find.byKey(const Key('reglages:bloc-sante')));
    expect(g.right, lessThanOrEqualTo(d.left));
    expect((g.top - d.top).abs(), lessThan(1));
    expect(find.descendant(of: find.byKey(const Key('reglages:bloc-formulaire')), matching: find.byKey(const Key('activer'))), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('reglages:bloc-sante')), matching: find.text('État de santé de la synchronisation')), findsOneWidget);
    expect(find.text('Hors ligne'), findsOneWidget);
    expect(find.text('3 opération(s) en attente'), findsOneWidget);
    expect(find.text('Pas sur ce poste'), findsOneWidget);
    etat.dispose();
  });

  testWidgets('mise en page : les deux blocs s’empilent sur 700 px, formulaire d’abord', (t) async {
    await monterSeul(t, 700, etat: ValueNotifier(const EtatSync(niveau: NiveauSync.synchronise)));
    final g = t.getRect(find.byKey(const Key('reglages:bloc-formulaire')));
    final d = t.getRect(find.byKey(const Key('reglages:bloc-sante')));
    expect(g.bottom, lessThanOrEqualTo(d.top));
    expect(find.text('Synchronisé'), findsOneWidget);
    expect(find.text('Vide'), findsOneWidget);
  });

  testWidgets('sans source d’état, le bloc de santé le dit au lieu d’inventer une valeur', (t) async {
    await monterSeul(t, 1200);
    expect(find.byKey(const Key('sante:lien')), findsNothing);
    expect(find.textContaining('n’est pas disponible'), findsOneWidget);
  });
}
