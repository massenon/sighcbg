import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_poste/core/config_poste.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/core/theme.dart';
import 'package:sigh_poste/main.dart';
import 'package:sigh_poste/shell/modal_synchronisation.dart';
import 'package:sigh_poste/sync/etat_sync.dart';
import 'package:sigh_poste/sync/liaison_sync.dart';

import 'aide_polices.dart';

/// L'ICÔNE ET LA FENÊTRE « SYNCHRONISATION » de la barre supérieure (Direction, 24/11/2026).
/// Captures sur demande : `SIGH_CAPTURES=../../docs/modifications/captures-direction-2026-11-24 flutter test test/synchro_barre_test.dart`.
final String? _sortie = Platform.environment['SIGH_CAPTURES'];

class FauxActions implements ActionsSynchro {
  FauxActions({this.fileuls = false});
  final bool fileuls;
  final appels = <String>[];
  Completer<void>? bloque;
  RefusSync? refus;

  Future<void> _geste(String nom) async {
    appels.add(nom);
    if (bloque != null) await bloque!.future;
    if (refus != null) throw refus!;
  }

  @override
  Future<void> actualiser() => _geste('actualiser');
  @override
  Future<void> envoyer() => _geste('envoyer');
  @override
  Future<void> recevoir() => _geste('recevoir');
  @override
  bool get peutDemanderAuxFileuls => fileuls;
  @override
  Future<List<ResultatPosteSync>> demanderAuxFileuls() async {
    await _geste('fileuls');
    return const [
      ResultatPosteSync(poste: 'Caisse', repondu: true),
      ResultatPosteSync(poste: 'Pharmacie', repondu: false, code: 'poste_ne_repond_pas', motif: 'Ce poste n’a pas répondu dans les 4 secondes.', geste: 'Vérifier que le poste est allumé'),
    ];
  }
}

final _t0 = DateTime(2026, 11, 24, 14, 30);

Future<void> _capture(WidgetTester t, String nom) async {
  final dossier = _sortie;
  if (dossier == null || dossier.isEmpty) return;
  await t.pump(const Duration(milliseconds: 400));
  await t.runAsync(() async {
    final RenderRepaintBoundary b = t.renderObject(find.byKey(const Key('cap-synchro')));
    final ui.Image img = await b.toImage(pixelRatio: 1.25);
    final d = await img.toByteData(format: ui.ImageByteFormat.png);
    Directory(dossier).createSync(recursive: true);
    File('$dossier/$nom.png').writeAsBytesSync(d!.buffer.asUint8List());
  });
}

Future<void> _ouvrirModale(WidgetTester t, ValueNotifier<EtatSync> etat, {required ActionsSynchro? actions, required bool droit, bool details = true}) async {
  t.view.physicalSize = const Size(1100, 900);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  await t.pumpWidget(RepaintBoundary(
      key: const Key('cap-synchro'),
      child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: ThemeSigh.clair(),
          home: Scaffold(
              body: Builder(
                  builder: (c) => Center(
                      child: TextButton(
                          key: const Key('ouvrir'),
                          onPressed: () => ouvrirModaleSynchronisation(c,
                              liaison: LiaisonSynchro(etat: etat, actions: actions), peutDeclencher: droit, maintenant: () => _t0.add(const Duration(minutes: 3)), ouvrirDetails: details ? () {} : null),
                          child: const Text('ouvrir'))))))));
  await t.tap(find.byKey(const Key('ouvrir')));
  await t.pump(const Duration(milliseconds: 300));
}

void main() {
  setUpAll(chargerPolices);

  group('les états de la fenêtre', () {
    testWidgets('À JOUR : dernière synchronisation datée, rien en attente, aucun échec, tous les boutons pour qui a le droit', (t) async {
      final etat = ValueNotifier(EtatSync(niveau: NiveauSync.synchronise, liaison: LiaisonPoste.mere, dernierSucces: _t0, detail: 'La mère bat vers le relais : la liaison fonctionne.'));
      await _ouvrirModale(t, etat, actions: FauxActions(fileuls: true), droit: true);
      expect(find.text('À jour'), findsOneWidget);
      expect(find.textContaining('24/11/2026 14:30'), findsOneWidget);
      expect(find.textContaining('il y a 3 min'), findsOneWidget);
      expect(find.text('Rien n’attend'), findsOneWidget);
      expect(find.byKey(const Key('synchro-aucun-echec')), findsOneWidget);
      for (final k in ['synchro-actualiser', 'synchro-envoyer', 'synchro-recevoir', 'synchro-fileuls', 'synchro-details']) {
        expect(find.byKey(Key(k)), findsOneWidget, reason: k);
      }
      await _capture(t, '134-synchro-modale-a-jour');
    });

    testWidgets('EN ATTENTE DU PREMIER ÉCHANGE (décision du 24/11/2026) : un fileul appairé sans échange réussi ne dit pas « À jour » ; la fenêtre dit qu’aucun échange n’a réussi depuis l’appairage', (t) async {
      final etat = ValueNotifier(const EtatSync(
          niveau: NiveauSync.premierEchange,
          liaison: LiaisonPoste.fileul,
          detail: 'Aucun échange réussi avec la mère depuis l’appairage : ce poste attend son premier échange. Les saisies restent ici et partiront à ce moment-là.'));
      await _ouvrirModale(t, etat, actions: FauxActions(), droit: true);
      expect(find.text('En attente du premier échange'), findsOneWidget);
      expect(find.text('À jour'), findsNothing);
      expect(find.text('Aucun échange réussi depuis l’appairage.'), findsOneWidget);
      expect(find.textContaining('ce poste attend son premier échange'), findsOneWidget);
      // Les gestes restent offerts : « Envoyer » peut justement déclencher ce premier échange.
      expect(find.byKey(const Key('synchro-envoyer')), findsOneWidget);
      // Le premier échange daté : « À jour ».
      etat.value = EtatSync(niveau: NiveauSync.synchronise, liaison: LiaisonPoste.fileul, dernierSucces: _t0);
      await t.pump();
      expect(find.text('À jour'), findsOneWidget);
      expect(find.text('En attente du premier échange'), findsNothing);
    });

    testWidgets('ENVOI EN COURS : la fenêtre le dit, les éléments en attente sont comptés', (t) async {
      final etat = ValueNotifier(EtatSync(niveau: NiveauSync.enCours, enAttente: 4, liaison: LiaisonPoste.fileul, dernierSucces: _t0));
      await _ouvrirModale(t, etat, actions: FauxActions(), droit: true);
      expect(find.text('Envoi en cours'), findsOneWidget);
      expect(find.text('4 éléments'), findsOneWidget);
      await _capture(t, '135-synchro-modale-envoi');
    });

    testWidgets('ÉCHEC : le code nommé et le geste en français courant, jamais un message technique', (t) async {
      final etat = ValueNotifier(EtatSync(
          niveau: NiveauSync.synchronise,
          liaison: LiaisonPoste.fileul,
          dernierSucces: _t0,
          enAttente: 2,
          echecs: [echecDepuisErreurFileul('jeton_invalide'), const EchecSync(code: 'CONSULTATION_REFUSEE', motif: 'Cette consultation n’a pas pu être acceptée par la mère.', geste: 'Ouvrir « Détails » puis corriger la saisie')]));
      await _ouvrirModale(t, etat, actions: FauxActions(), droit: true);
      expect(find.text('Échec'), findsOneWidget);
      expect(find.byKey(const Key('synchro-echec-jeton_invalide')), findsOneWidget);
      expect(find.textContaining('code : jeton_invalide'), findsOneWidget);
      expect(find.textContaining('La mère ne reconnaît plus ce poste.'), findsOneWidget);
      expect(find.textContaining('SocketException'), findsNothing);
      await _capture(t, '136-synchro-modale-echec');
    });

    testWidgets('HORS LIGNE : la coupure est dite, la dernière synchronisation reste datée', (t) async {
      final etat = ValueNotifier(EtatSync(niveau: NiveauSync.horsLigne, liaison: LiaisonPoste.mere, dernierSucces: _t0, detail: 'Aucun battement depuis 12 min : la mère est silencieuse.'));
      await _ouvrirModale(t, etat, actions: FauxActions(fileuls: true), droit: true);
      expect(find.text('Hors ligne'), findsOneWidget);
      expect(find.textContaining('24/11/2026 14:30'), findsOneWidget);
    });

    testWidgets('AUTONOME : ni « Hors ligne » ni échec ; aucun geste d\'envoi (rien à envoyer)', (t) async {
      final etat = ValueNotifier(const EtatSync(niveau: NiveauSync.autonome, liaison: LiaisonPoste.autonome));
      await _ouvrirModale(t, etat, actions: FauxActions(), droit: true);
      expect(find.text('Autonome'), findsOneWidget);
      expect(find.text('Hors ligne'), findsNothing);
      expect(find.byKey(const Key('synchro-envoyer')), findsNothing);
      expect(find.textContaining('Ce n’est pas une panne'), findsOneWidget);
    });
  });

  group('les droits et le rôle du poste', () {
    testWidgets('SANS le geste de synchronisation : « Envoyer », « Recevoir » et l\'envoi aux fileuls sont ABSENTS (pas grisés) ; l\'état et « Actualiser » restent', (t) async {
      final etat = ValueNotifier(EtatSync(niveau: NiveauSync.synchronise, dernierSucces: _t0));
      await _ouvrirModale(t, etat, actions: FauxActions(fileuls: true), droit: false);
      expect(find.byKey(const Key('synchro-envoyer')), findsNothing);
      expect(find.byKey(const Key('synchro-recevoir')), findsNothing);
      expect(find.byKey(const Key('synchro-fileuls')), findsNothing);
      expect(find.byKey(const Key('synchro-actualiser')), findsOneWidget);
      expect(find.text('À jour'), findsOneWidget);
    });

    testWidgets('sur un FILEUL, « Envoi sur tous les postes fileuls » est absent même avec le droit', (t) async {
      final etat = ValueNotifier(EtatSync(niveau: NiveauSync.synchronise, dernierSucces: _t0));
      await _ouvrirModale(t, etat, actions: FauxActions(fileuls: false), droit: true);
      expect(find.byKey(const Key('synchro-envoyer')), findsOneWidget);
      expect(find.byKey(const Key('synchro-fileuls')), findsNothing);
    });
  });

  group('les gestes ne bloquent jamais l\'écran', () {
    testWidgets('« Envoyer » : état « en cours » pendant le geste, l\'écran reste vivant, puis le succès', (t) async {
      final etat = ValueNotifier(EtatSync(niveau: NiveauSync.synchronise, dernierSucces: _t0));
      final a = FauxActions()..bloque = Completer<void>();
      await _ouvrirModale(t, etat, actions: a, droit: true);
      await t.tap(find.byKey(const Key('synchro-envoyer')));
      await t.pump();
      expect(find.byKey(const Key('synchro-en-cours')), findsOneWidget);
      expect(find.text('Envoi en cours'), findsOneWidget);
      // L'écran répond encore : on peut actualiser l'état affiché et fermer la fenêtre pendant l'envoi.
      etat.value = EtatSync(niveau: NiveauSync.synchronise, dernierSucces: _t0, enAttente: 1);
      await t.pump();
      expect(find.text('1 élément'), findsOneWidget);
      a.bloque!.complete();
      await t.pump();
      await t.pump();
      expect(find.byKey(const Key('synchro-en-cours')), findsNothing);
      expect(find.textContaining('Envoi terminé'), findsOneWidget);
      expect(a.appels, ['envoyer']);
    });

    testWidgets('un REFUS est affiché NOMMÉ (code, motif, geste) et la fenêtre reste ouverte', (t) async {
      final etat = ValueNotifier(EtatSync(niveau: NiveauSync.synchronise, dernierSucces: _t0));
      final a = FauxActions()..refus = const RefusSync(code: 'relais_injoignable', motif: 'Le relais est injoignable depuis ce poste.', geste: 'Vérifier la connexion et l’adresse du relais');
      await _ouvrirModale(t, etat, actions: a, droit: true);
      await t.tap(find.byKey(const Key('synchro-recevoir')));
      await t.pump();
      await t.pump();
      expect(find.textContaining('Le relais est injoignable depuis ce poste.'), findsOneWidget);
      expect(find.textContaining('code : relais_injoignable'), findsOneWidget);
      expect(find.textContaining('Vérifier la connexion'), findsOneWidget);
      expect(find.text('Synchronisation'), findsOneWidget);
    });

    testWidgets('« Envoi sur tous les postes fileuls » : résultat poste par poste, un poste muet est nommé', (t) async {
      final etat = ValueNotifier(EtatSync(niveau: NiveauSync.synchronise, dernierSucces: _t0));
      await _ouvrirModale(t, etat, actions: FauxActions(fileuls: true), droit: true);
      await t.tap(find.byKey(const Key('synchro-fileuls')));
      await t.pump();
      await t.pump();
      expect(find.byKey(const Key('synchro-fileul-Caisse')), findsOneWidget);
      expect(find.textContaining('Caisse : a répondu'), findsOneWidget);
      expect(find.textContaining('Pharmacie : Ce poste n’a pas répondu'), findsOneWidget);
      expect(find.textContaining('code : poste_ne_repond_pas'), findsOneWidget);
    });

    testWidgets('accessibilité clavier : Tab atteint les boutons, Entrée déclenche « Actualiser »', (t) async {
      final etat = ValueNotifier(EtatSync(niveau: NiveauSync.synchronise, dernierSucces: _t0));
      final a = FauxActions();
      await _ouvrirModale(t, etat, actions: a, droit: true);
      // Le premier Tab entre dans la fenêtre, le second atteint « Actualiser » : le clavier seul suffit.
      for (var i = 0; i < 2; i++) {
        await t.sendKeyEvent(LogicalKeyboardKey.tab);
        await t.pump();
      }
      await t.sendKeyEvent(LogicalKeyboardKey.enter);
      await t.pump();
      await t.pump();
      expect(a.appels, isNotEmpty, reason: 'le premier bouton atteint au clavier a agi');
    });
  });

  group('dans la coque', () {
    final donnees = DonneesNavigation.depuisDossier();
    Future<void> monter(WidgetTester t, {required String role, required ModePoste mode, required ValueNotifier<EtatSync> etat, FauxActions? actions}) async {
      t.view.physicalSize = const Size(1600, 1000);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      await t.pumpWidget(SighPoste(
          donnees: donnees,
          config: ConfigPoste(mode: mode, role: role),
          liaisonSync: (_) => LiaisonSynchro(etat: etat, actions: actions)));
      await t.pump();
    }

    testWidgets('l\'icône est dans la barre, à côté de la cloche, et sa couleur suit l\'état ; un clic ouvre la fenêtre', (t) async {
      final etat = ValueNotifier(EtatSync(niveau: NiveauSync.synchronise, dernierSucces: DateTime.now(), liaison: LiaisonPoste.fileul));
      final a = FauxActions();
      await monter(t, role: 'admin', mode: ModePoste.fileul, etat: etat, actions: a);
      expect(find.byKey(const Key('barre-synchro')), findsOneWidget);
      expect(find.byKey(const Key('barre-cloche')), findsOneWidget);
      expect(find.byKey(const Key('synchro-point-aJour')), findsOneWidget);
      etat.value = const EtatSync(niveau: NiveauSync.horsLigne, liaison: LiaisonPoste.fileul);
      await t.pump();
      expect(find.byKey(const Key('synchro-point-horsLigne')), findsOneWidget);
      etat.value = const EtatSync(niveau: NiveauSync.premierEchange, liaison: LiaisonPoste.fileul);
      await t.pump();
      expect(find.byKey(const Key('synchro-point-premierEchange')), findsOneWidget);
      expect(find.byTooltip('Synchronisation : En attente du premier échange'), findsOneWidget);
      etat.value = EtatSync(niveau: NiveauSync.synchronise, echecs: [echecDepuisErreurFileul('suspendu')]);
      await t.pump();
      expect(find.byKey(const Key('synchro-point-echec')), findsOneWidget);
      await t.tap(find.byKey(const Key('barre-synchro')));
      await t.pump(const Duration(milliseconds: 300));
      expect(find.text('Synchronisation'), findsWidgets);
      expect(find.byKey(const Key('synchro-envoyer')), findsOneWidget, reason: 'l\'administrateur a le geste d\'origine');
      expect(find.byKey(const Key('synchro-fileuls')), findsNothing, reason: 'un fileul n\'a pas l\'envoi sur tous les postes');
    });

    testWidgets('un rôle sans le geste réservé ne voit ni « Envoyer » ni « Recevoir »', (t) async {
      final etat = ValueNotifier(EtatSync(niveau: NiveauSync.synchronise, dernierSucces: DateTime.now()));
      await monter(t, role: 'caissier', mode: ModePoste.fileul, etat: etat, actions: FauxActions());
      await t.tap(find.byKey(const Key('barre-synchro')));
      await t.pump(const Duration(milliseconds: 300));
      expect(find.byKey(const Key('synchro-actualiser')), findsOneWidget);
      expect(find.byKey(const Key('synchro-envoyer')), findsNothing);
      expect(find.byKey(const Key('synchro-recevoir')), findsNothing);
    });
  });

  group('lecture de l\'état', () {
    test('le voyant : autonome > hors ligne > envoi > échec > retard > à jour', () {
      expect(voyantDe(const EtatSync(niveau: NiveauSync.autonome)), VoyantSync.autonome);
      expect(voyantDe(const EtatSync(niveau: NiveauSync.horsLigne, echecs: [EchecSync(code: 'x', motif: 'y')])), VoyantSync.horsLigne);
      expect(voyantDe(const EtatSync(niveau: NiveauSync.synchronise), enAction: true), VoyantSync.envoi);
      expect(voyantDe(const EtatSync(niveau: NiveauSync.enCours)), VoyantSync.envoi);
      expect(voyantDe(const EtatSync(niveau: NiveauSync.synchronise, aTraiter: 1)), VoyantSync.echec);
      expect(voyantDe(const EtatSync(niveau: NiveauSync.suspendu)), VoyantSync.echec);
      expect(voyantDe(const EtatSync(niveau: NiveauSync.enRetard)), VoyantSync.retard);
      expect(voyantDe(const EtatSync(niveau: NiveauSync.premierEchange)), VoyantSync.premierEchange);
      // Un refus nommé passe avant l'attente du premier échange (il faut agir).
      expect(voyantDe(const EtatSync(niveau: NiveauSync.premierEchange, echecs: [EchecSync(code: 'x', motif: 'y')])), VoyantSync.echec);
      expect(voyantDe(const EtatSync(niveau: NiveauSync.synchronise)), VoyantSync.aJour);
    });

    test('une erreur du moteur se dit en français courant sous un code stable', () {
      expect(echecDepuisErreurFileul('suspendu').code, 'poste_suspendu');
      expect(echecDepuisErreurFileul('epoque').code, 'epoque_inconnue');
      expect(echecDepuisErreurFileul('jeton_expire').motif, 'La mère ne reconnaît plus ce poste.');
      final reseau = echecDepuisErreurFileul('SocketException: Connection refused (OS Error: ..., errno = 1225)');
      expect(reseau.code, 'mere_injoignable');
      expect(reseau.motif, isNot(contains('Socket')));
      expect(reseau.geste, isNotEmpty);
    });
  });
}
