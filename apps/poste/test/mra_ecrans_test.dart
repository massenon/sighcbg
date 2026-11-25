import 'dart:async';
import 'dart:convert';

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sigh_domaine/sigh_domaine.dart' show Droit, appEvtAppareilAppaire, appEvtAppareilRevoque, appEvtCodeEmis, appEvtEchec, appTypeNotification, gesteGererAppairage, gesteReserve, hosServicesDeSoins, mobLibelleFonction, mobLireTexteQr, mobRefusServiceRequis;
import 'package:sigh_poste/core/config_poste.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/core/theme.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/main.dart';
import 'package:sigh_poste/mere/client_mere.dart';
import 'package:sigh_poste/mere/notifications_appairage.dart';
import 'package:sigh_poste/modules/mere/mra_affectation.dart' show phraseRefusAppairage, profilsDePoste;
import 'package:sigh_poste/modules/mere/mra_commun.dart' show dateHeureMra, nonDisponible;
import 'package:sigh_poste/modules/mere/mra_exploitation.dart';
import 'package:sigh_poste/modules/mere/mra_source.dart';
import 'package:sigh_poste/modules/mere/mra_supervision.dart';
import 'package:sigh_poste/shell/contexte_ecran.dart';

import 'aide_polices.dart';

/// Les sept écrans de la console du poste mère (a) : supervision, appareils, conflits, « À traiter », journal des opérations, plages et baux, lots.
/// Les écrans lisent une SOURCE injectable : ici un faux qui répond comme le moteur (mêmes champs, mêmes refus nommés) et enregistre les gestes reçus.

final _t0 = DateTime(2026, 10, 30, 12);

/// Captures sur demande : `SIGH_CAPTURES=../../docs/modifications/captures-direction-2026-11-24 flutter test test/mra_ecrans_test.dart`.
final String? _sortieCaptures = Platform.environment['SIGH_CAPTURES'];

Future<void> _captureMra(WidgetTester t, String nom) async {
  final dossier = _sortieCaptures;
  if (dossier == null || dossier.isEmpty) return;
  await t.pump(const Duration(milliseconds: 400));
  await t.runAsync(() async {
    final RenderRepaintBoundary b = t.renderObject(find.byKey(const Key('cap-mra')));
    final ui.Image img = await b.toImage(pixelRatio: 1);
    final d = await img.toByteData(format: ui.ImageByteFormat.png);
    Directory(dossier).createSync(recursive: true);
    File('$dossier/$nom.png').writeAsBytesSync(d!.buffer.asUint8List());
  });
}

Appareil app(String uuid, String nom, String role,
        {String etat = 'actif', DateTime? contact, int seq = 0, int derive = 0, String? profil, String? fonction}) =>
    Appareil(uuid: uuid, etiquette: nom, role: role, etat: etat, dernierContact: contact, derniereSeq: seq, deriveMs: derive, profil: profil, fonction: fonction);

class SourceFauxMra implements SourceMra {
  final List<String> appels = [];
  String? dernierProfilPoste;
  Object? panne;
  ErreurMere? refus_;
  EtatMere etatMere = EtatMere(
      epoch: 3, seqMax: 120, repSeq: 100, conflitsOuverts: 2, alertes: const [], derives: const ['u-2'], bloques: const [], reinitOuverte: false, restauration: null,
      appareils: [
        app('u-1', 'Caisse', 'fileul', contact: _t0.subtract(const Duration(minutes: 4)), seq: 118),
        app('u-2', 'Dr Yoro', 'mobile', contact: _t0.subtract(const Duration(hours: 3)), seq: 90, derive: 700000),
        app('u-3', 'Ancien', 'fileul', etat: 'revoque', contact: _t0.subtract(const Duration(days: 9)), seq: 3),
        app('u-4', 'Neuf', 'fileul', seq: 0),
      ]);
  Supervision sante = Supervision(etat: 'alerte', depot: 'sqlite', controles: [
    Controle(nom: 'Sauvegarde', etat: 'alerte', detail: 'Aucune sauvegarde'),
    Controle(nom: 'Relais en ligne', etat: 'inconnu', detail: 'Jamais joint'),
    Controle(nom: 'Base de données', etat: 'ok', detail: 'sqlite'),
  ]);
  List<Conflit> conflits = [
    Conflit(id: 7, collection: 'patients', fiche: 'p1', champ: 'telephone', a: '222', b: '333', etat: 'ouvert', appareil: 'u-1'),
    Conflit(id: 8, collection: 'patients', fiche: 'p9', champ: 'doublon_possible', a: 'p1', b: 'p9', etat: 'ouvert'),
    Conflit(id: 9, collection: 'patients', fiche: 'p5', champ: 'nom', a: 'x', b: 'y', etat: 'tranche', decision: 'b'),
  ];
  List<RefusMra>? refusListe;
  List<OperationMra>? ops;
  final List<FiltreOperationsMra> filtresLus = [];
  int limiteFaux = 100;
  PlagesBauxMra? plagesBaux;
  List<LotMra>? lotsListe;
  int retenus = 1;

  void _controle() {
    if (panne != null) throw panne!;
  }

  Future<T> _geste<T>(String nom, T v) async {
    _controle();
    appels.add(nom);
    if (refus_ != null) throw refus_!;
    return v;
  }

  @override
  Future<EtatMere> etat() async {
    _controle();
    return etatMere;
  }

  @override
  Future<Supervision> supervision() async {
    _controle();
    return sante;
  }

  @override
  Future<List<Conflit>> tousLesConflits() async {
    _controle();
    return conflits;
  }

  @override
  Future<void> trancher(int id, String decision) => _geste('trancher $id $decision', null);
  @override
  Future<void> sauvegarderMaintenant() => _geste('sauvegarder', null);
  @override
  Future<String> codeAppareil(String etiquette) => _geste('code-poste $etiquette', 'ABCD2345');
  @override
  Future<({String code, String cle})> codeMobile(String etiquette, {required String profil, String? fonction, String? service}) =>
      _geste('code-mobile $etiquette $profil ${fonction ?? ''}'.trim(), (code: 'MOBI2345', cle: 'CLE-CLINIQUE-XYZ'));

  /// Le service transmis avec le dernier code de mobile (essai du 25/11/2026).
  String? dernierService;

  /// La durée de validité QUE LA MÈRE ANNONCE avec le code (réglage de la mère) ; `null` : elle n'annonce rien.
  int? validiteSecondes = 1200;
  @override
  Map<String, Object?> derniereAttribution = const {};
  final List<(String, Map<String, Object?>)> gestesAppairage = [];
  @override
  Future<Map<String, Object?>> appairage(String methode, String chemin, [Map<String, Object?>? corps]) async {
    _controle();
    if (refus_ != null) throw refus_!;
    gestesAppairage.add((chemin, corps ?? const {}));
    return {'ok': true};
  }

  @override
  Future<CodeEmis> codeAppareilEmis(String etiquette, {String? profil, Map<String, Object?> attribution = const {}}) async {
    dernierProfilPoste = profil;
    derniereAttribution = attribution;
    return CodeEmis(code: await codeAppareil(etiquette), validiteSecondes: validiteSecondes);
  }
  @override
  Future<CodeMobileEmis> codeMobileEmis(String etiquette, {required String profil, String? fonction, String? service, Map<String, Object?> attribution = const {}}) async {
    derniereAttribution = attribution;
    dernierService = service;
    final r = await codeMobile(etiquette, profil: profil, fonction: fonction);
    return CodeMobileEmis(code: r.code, cle: r.cle, validiteSecondes: validiteSecondes);
  }
  @override
  Future<void> revoquer(String uuid) => _geste('revoquer $uuid', null);
  @override
  Future<void> debloquer(String uuid) => _geste('debloquer $uuid', null);
  @override
  Future<void> renvoyerATous() => _geste('resync', null);
  @override
  Future<int> composerLot({required String uuid, required List<({String collection, String id})> fiches, int? dureeMs}) =>
      _geste('lot $uuid ${fiches.map((f) => '${f.collection}:${f.id}').join(',')} ${dureeMs ?? 'defaut'}', retenus);
  @override
  Future<List<RefusMra>?> refus() async => refusListe;
  @override
  Future<PageOperationsMra?> operations({FiltreOperationsMra filtre = const FiltreOperationsMra()}) async {
    filtresLus.add(filtre);
    final o = ops;
    if (o == null) return null;
    // Comme la mère : filtre (appareil), ordre de séquence décroissant, page de [limiteFaux] lignes sous `avant`, total du filtre.
    final filtrees = [for (final x in o) if ((filtre.appareil ?? '').isEmpty || x.appareil == filtre.appareil) x]..sort((a, b) => b.seq.compareTo(a.seq));
    final retenues = [for (final x in filtrees) if (filtre.avant == null || x.seq < filtre.avant!) x];
    final page = retenues.take(limiteFaux).toList();
    return PageOperationsMra(operations: page, total: filtrees.length, suivant: retenues.length > limiteFaux ? page.last.seq : null, collections: {for (final x in o) x.collection}.toList(), familles: const ['A', 'B']);
  }
  @override
  Future<PlagesBauxMra?> plagesEtBaux() async => plagesBaux;
  @override
  Future<List<LotMra>?> lots() async => lotsListe;
}

Future<void> monter(WidgetTester t, Widget ecran,
    {Droit droit = const Droit(voir: true, editer: true, annuler: false), Magasin? magasin, DonneesNavigation? donnees, String role = 'admin', Size taille = const Size(1600, 1200)}) async {
  t.view.physicalSize = taille;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  final naviguees = <String>[];
  addTearDown(() => naviguees.clear());
  await t.pumpWidget(RepaintBoundary(
      key: const Key('cap-mra'),
      child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeSigh.clair(),
      home: Scaffold(
          body: ContexteEcran(
              ecranId: 'mere',
              role: role,
              droit: droit,
              magasin: magasin ?? Magasin(const {}, 'POSTE'),
              donnees: donnees,
              aller: naviguees.add,
              child: SingleChildScrollView(child: ecran))))));
  for (var i = 0; i < 4; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Future<void> fin(WidgetTester t) async {
  await t.pumpWidget(const SizedBox());
  await t.pump(const Duration(seconds: 10));
}

Finder bouton(String libelle) => find.widgetWithText(BoutonSigh, libelle);

/// Rend des colonnes masquées par le menu « Colonnes » du tableau (Direction, 25/11/2026 : les colonnes secondaires d'« Appareils et appairage » sont masquées à l'ouverture).
Future<void> afficherColonnes(WidgetTester t, List<String> libelles) async {
  await t.tap(bouton('Colonnes'));
  await t.pump(const Duration(milliseconds: 400));
  for (final l in libelles) {
    await t.tap(find.text(l).last);
    await t.pump();
  }
  await t.tap(bouton('Fermer').last);
  await t.pump(const Duration(milliseconds: 400));
}

/// Lot F et ADR-0010 : la mère rend la clé d'appairage et l'adresse du relais (`/admin/code-relais`), le nombre d'appareils à réappairer (`/admin/relais/changer`).
class SourceRelaisMra extends SourceFauxMra {
  @override
  Future<Map<String, Object?>> appairage(String methode, String chemin, [Map<String, Object?>? corps]) async {
    await super.appairage(methode, chemin, corps);
    if (chemin == '/admin/code-relais') return {'ref': corps?['ref'], 'cle': 'CLE-APPAIRAGE-ESSAI', 'adresse': 'https://relais.exemple.bj'};
    if (chemin == '/admin/relais/changer') return {'ok': true, 'a_reappairer': 2};
    return {'ok': true};
  }
}

/// Le champ « Nom » d'un formulaire d'appairage (le dernier champ texte est désormais la durée de validité).
Finder champNom() => find.descendant(of: find.byKey(const Key('kit:champ:etiquette')), matching: find.byType(TextField));

String kpi(WidgetTester t, String libelle) => t.widget<KpiSigh>(find.byWidgetPredicate((w) => w is KpiSigh && w.libelle == libelle)).valeur;

Future<void> toucher(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.pump();
  await t.tap(f);
  await t.pump();
  await t.pump(const Duration(milliseconds: 300));
}

void main() {
  setUpAll(chargerPolices);
  tearDown(ToastsSigh.viderPourTests);
  late SourceFauxMra src;
  setUp(() => src = SourceFauxMra());

  // ============================================================================================================================ CRUD DE L'APPAIRAGE (24/11/2026)
  group('CRUD de l’appairage', () {
    Magasin magasinComptes() {
      final m = Magasin(const {}, 'POSTE');
      for (final (id, nom, role) in [('USR002', 'Awa Caisse', 'caissier'), ('USR003', 'Bio Labo', 'laborantin'), ('USR004', 'Déjà Appairé', 'comptable')]) {
        m.collection('utilisateurs').inserer({'id': id, 'nomComplet': nom, 'role': role, 'statut': 'actif'});
      }
      return m;
    }

    EtatMere etatCrud() => EtatMere(
        epoch: 1, seqMax: 9, repSeq: 9, conflitsOuverts: 0, alertes: const [], derives: const [], bloques: const [], reinitOuverte: false, restauration: null,
        codes: [
          CodeEnAttente(ref: 'r-1', etiquette: 'Labo 1', role: 'fileul', profil: 'laborantin', utilisateur: 'USR009', utilisateurLibelle: 'Ama Labo (Laborantin)', creeLe: _t0, expire: _t0.add(const Duration(minutes: 15))),
        ],
        codesClos: [
          CodeEnAttente(ref: 'r-2', etiquette: 'Accueil 2', role: 'fileul', profil: 'reception', expire: _t0.subtract(const Duration(hours: 2)), creeLe: _t0.subtract(const Duration(hours: 3))),
          CodeEnAttente(ref: 'r-3', etiquette: 'Tel Garde', role: 'mobile', profil: 'soignant', fonction: 'infirmier', annule: true, motif: 'Erreur de nom', expire: _t0.subtract(const Duration(hours: 1))),
        ],
        appareils: [
          Appareil(uuid: 'u-1', etiquette: 'Compta', role: 'fileul', etat: 'actif', dernierContact: _t0.subtract(const Duration(minutes: 2)), derniereSeq: 9, deriveMs: 0, profil: 'comptable',
              utilisateur: 'USR004', utilisateurLibelle: 'Déjà Appairé (Comptable)', version: 'format 7', profilVersion: _t0.subtract(const Duration(days: 1)), appaireLe: _t0.subtract(const Duration(days: 1))),
          Appareil(uuid: 'u-2', etiquette: 'Ancien poste', role: 'fileul', etat: 'revoque', dernierContact: null, derniereSeq: 0, deriveMs: 0, revoqueLe: _t0.subtract(const Duration(hours: 5)), motifRevocation: 'Poste remplacé'),
        ]);

    testWidgets('LIRE : le tableau montre utilisateur système, profil, état (code émis, expiré, annulé, appairé, révoqué), dates, dernier échange, version', (t) async {
      final s = SourceFauxMra()..etatMere = etatCrud();
      await monter(t, EcranMraAppareils(source: s, maintenant: () => _t0), donnees: DonneesNavigation.depuisDossier(), magasin: magasinComptes(), taille: const Size(1900, 1100));
      expect(find.text('Appairage des postes et des mobiles'), findsOneWidget);
      expect(find.text('Ama Labo (Laborantin)'), findsOneWidget);
      expect(find.text('Déjà Appairé (Comptable)'), findsOneWidget);
      expect(find.textContaining('Code émis (expire'), findsOneWidget);
      expect(find.text('Code expiré'), findsOneWidget);
      expect(find.text('Code annulé'), findsOneWidget);
      expect(find.text('Appairé'), findsOneWidget);
      expect(find.text('Révoqué'), findsOneWidget);
      expect(find.textContaining('Poste remplacé'), findsOneWidget, reason: 'le motif de révocation reste lisible (ligne archivée, jamais supprimée)');
      expect(find.text('format 7'), findsNothing, reason: 'la version est une colonne secondaire, masquée à l’ouverture (25/11/2026)');
      await afficherColonnes(t, ['Version']);
      expect(find.text('format 7'), findsOneWidget, reason: 'la version annoncée par le poste');
      expect(find.textContaining('version du'), findsOneWidget, reason: 'la version datée du profil');
      expect(find.widgetWithText(BoutonSigh, 'Modifier'), findsNWidgets(2), reason: 'le code en attente et l’appareil appairé');
      expect(find.widgetWithText(BoutonSigh, 'Régénérer'), findsNWidgets(3), reason: 'code en attente, expiré, annulé');
      expect(find.widgetWithText(BoutonSigh, 'Annuler le code'), findsOneWidget);
      expect(find.widgetWithText(BoutonSigh, 'Révoquer'), findsOneWidget, reason: 'un appareil révoqué n’a plus la commande');
      await _captureMra(t, '153-appairage-tableau-crud');
      await fin(t);
    });

    testWidgets('ADR-0010 : « Tourner la clé », « Clé hors du bâtiment », « Changer de relais » et l’état « À réappairer » ; chaque geste part à la mère, jamais le code', (t) async {
      final b = etatCrud();
      final s = SourceRelaisMra()
        ..etatMere = EtatMere(
            epoch: 1, seqMax: 9, repSeq: 9, conflitsOuverts: 0, alertes: const [], derives: const [], bloques: const [], reinitOuverte: false, restauration: null,
            codes: b.codes, codesClos: b.codesClos, appareils: b.appareils, aReappairer: const {'u-1'}, relaisAdresse: 'https://relais.exemple.bj');
      await monter(t, EcranMraAppareils(source: s, maintenant: () => _t0), donnees: DonneesNavigation.depuisDossier(), magasin: magasinComptes(), taille: const Size(1900, 1100));
      expect(find.text('À réappairer'), findsOneWidget, reason: 'l’appareil marqué après le changement de relais');
      expect(find.byKey(const Key('mra-a-reappairer')), findsOneWidget);
      // TOURNER LA CLÉ : confirmation, puis la route de la mère.
      t.widget<BoutonSigh>(bouton('Tourner la clé')).onPressed!();
      await t.pump(const Duration(milliseconds: 400));
      expect(find.text('Tourner la clé de ce poste ?'), findsOneWidget);
      expect(s.gestesAppairage, isEmpty, reason: 'rien ne part avant la confirmation');
      await toucher(t, bouton('Tourner la clé').last);
      expect(s.gestesAppairage.last.$1, '/admin/appareil/tourner-cle');
      expect(s.gestesAppairage.last.$2['uuid'], 'u-1');
      // CLÉ HORS DU BÂTIMENT pour le code de poste en attente : par sa référence ; la clé et l'adresse du relais s'affichent une fois.
      t.widget<BoutonSigh>(bouton('Clé hors du bâtiment')).onPressed!();
      await t.pump(const Duration(milliseconds: 400));
      expect(s.gestesAppairage.last.$1, '/admin/code-relais');
      expect(s.gestesAppairage.last.$2['ref'], 'r-1');
      expect(find.text('CLE-APPAIRAGE-ESSAI'), findsOneWidget);
      expect(find.textContaining('https://relais.exemple.bj'), findsWidgets);
      expect(find.byKey(const Key('mra-cle-unique')), findsOneWidget);
      await toucher(t, bouton('Fermer'));
      // CHANGER DE RELAIS : adresse et secret du nouveau relais.
      await toucher(t, find.byKey(const Key('mra-changer-relais')));
      await t.enterText(find.byKey(const Key('mra-relais-nouveau')), 'https://nouveau.exemple.bj');
      await t.enterText(find.byKey(const Key('mra-relais-secret')), 'secret-du-nouveau-relais');
      await toucher(t, find.byKey(const Key('mra-relais-confirmer')));
      expect(s.gestesAppairage.last.$1, '/admin/relais/changer');
      expect(s.gestesAppairage.last.$2['adresse'], 'https://nouveau.exemple.bj');
      expect(s.gestesAppairage.last.$2['secret'], 'secret-du-nouveau-relais');
      await fin(t);
    });

    testWidgets('CRÉER : le modal « Appairer un poste » propose l’« Utilisateur système » (comptes actifs avec leur rôle, sans appairage actif) ; le code lui est ATTRIBUÉ et son rôle est le profil', (t) async {
      final s = SourceFauxMra()..etatMere = etatCrud();
      await monter(t, EcranMraAppareils(source: s, maintenant: () => _t0), donnees: DonneesNavigation.depuisDossier(), magasin: magasinComptes());
      await toucher(t, bouton('Appairer un poste'));
      expect(find.textContaining('Utilisateur système'), findsWidgets);
      await toucher(t, find.descendant(of: find.byKey(const Key('kit:champ:utilisateur')), matching: find.byType(InkWell)).first);
      // Libellé : « nom (rôle de la matrice) ».
      expect(find.textContaining('Awa Caisse ('), findsWidgets);
      expect(find.textContaining('Bio Labo ('), findsWidgets);
      expect(find.textContaining('Déjà Appairé'), findsOneWidget, reason: 'seulement au tableau : un compte déjà appairé n’est pas proposé');
      expect(find.text('Poste partagé : aucun utilisateur attribué'), findsWidgets);
      await _captureMra(t, '153-appairage-modal-utilisateur-systeme');
      await toucher(t, find.textContaining('Awa Caisse (').last);
      await t.enterText(champNom(), 'Caisse 2');
      await toucher(t, bouton('Générer le code'));
      expect(s.dernierProfilPoste, 'caissier', reason: 'le profil du poste est le rôle de l’utilisateur attribué');
      expect(s.derniereAttribution['utilisateur'], 'USR002');
      expect('${s.derniereAttribution['utilisateur_libelle']}', startsWith('Awa Caisse ('));
      expect(find.textContaining('Attribué à : Awa Caisse ('), findsOneWidget);
      expect(find.byKey(const Key('mra-affichage-unique')), findsOneWidget);
      expect(find.byKey(const Key('mra-copier')), findsOneWidget);
      expect(find.byKey(const Key('mra-imprimer')), findsOneWidget);
      await _captureMra(t, '153-appairage-code-affiche-une-fois');
      await toucher(t, bouton('Fermer'));
      await fin(t);
    });

    testWidgets('MODIFIER un code en attente, ANNULER (motif), RÉGÉNÉRER : chaque geste part à la mère avec sa référence, jamais le code', (t) async {
      final s = SourceFauxMra()..etatMere = etatCrud();
      await monter(t, EcranMraAppareils(source: s, maintenant: () => _t0), donnees: DonneesNavigation.depuisDossier(), magasin: magasinComptes(), taille: const Size(1900, 1100));
      t.widget<BoutonSigh>(find.widgetWithText(BoutonSigh, 'Modifier').last).onPressed!();
      await t.pump(const Duration(milliseconds: 400));
      await t.enterText(champNom(), 'Labo principal');
      await toucher(t, find.byKey(const Key('mra-enregistrer')));
      expect(s.gestesAppairage.last.$1, '/admin/code/modifier');
      expect(s.gestesAppairage.last.$2['ref'], 'r-1');
      expect(s.gestesAppairage.last.$2['etiquette'], 'Labo principal');
      t.widget<BoutonSigh>(find.widgetWithText(BoutonSigh, 'Annuler le code')).onPressed!();
      await t.pump(const Duration(milliseconds: 400));
      await t.enterText(find.descendant(of: find.byKey(const Key('kit:champ:motif')), matching: find.byType(TextField)), 'Agent parti');
      await toucher(t, find.byKey(const Key('mra-motif-ok')));
      expect(s.gestesAppairage.last.$1, '/admin/code/annuler');
      expect(s.gestesAppairage.last.$2['motif'], 'Agent parti');
      t.widget<BoutonSigh>(find.widgetWithText(BoutonSigh, 'Régénérer').first).onPressed!();
      await t.pump(const Duration(milliseconds: 400));
      expect(s.appels.last, 'code-poste Accueil 2', reason: 'le code expiré est régénéré avec la même attribution');
      expect(find.byKey(const Key('mra-code')), findsOneWidget);
      await toucher(t, bouton('Fermer'));
      expect(jsonEncode([for (final g in s.gestesAppairage) g.$2]), isNot(contains('ABCD2345')));
      await fin(t);
    });

    testWidgets('sans le geste réservé « gérer l’appairage », les commandes sont ABSENTES ; le tableau reste lisible', (t) async {
      final s = SourceFauxMra()..etatMere = etatCrud();
      final m = magasinComptes()..collection('rbac').inserer({'id': 'admin', 'role': 'admin', 'droitsGestes': {gesteGererAppairage: false}});
      await monter(t, EcranMraAppareils(source: s, maintenant: () => _t0), magasin: m);
      expect(bouton('Appairer un poste'), findsNothing);
      expect(bouton('Appairer un mobile'), findsNothing);
      expect(find.widgetWithText(BoutonSigh, 'Modifier'), findsNothing);
      expect(find.widgetWithText(BoutonSigh, 'Régénérer'), findsNothing);
      expect(find.widgetWithText(BoutonSigh, 'Révoquer'), findsNothing);
      expect(find.text('Ama Labo (Laborantin)'), findsOneWidget);
      await fin(t);
    });

    test('NOTIFICATIONS : chaque événement du journal devient une entrée d’audit et une notification aux rôles qui détiennent le geste, sans le code ; rejouable', () async {
      final m = Magasin(const {}, 'POSTE');
      final journal = [
        {'id': 1, 'type': appEvtCodeEmis, 'etiquette': 'Caisse 2', 'role': 'fileul', 'utilisateur_libelle': 'Awa Caisse (Caissier)', 'profil': 'caissier', 'par': 'admin'},
        {'id': 2, 'type': appEvtAppareilAppaire, 'etiquette': 'Caisse 2', 'role': 'fileul', 'utilisateur_libelle': 'Awa Caisse (Caissier)'},
        {'id': 3, 'type': appEvtEchec, 'role': 'fileul', 'motif_code': 'code_expire'},
        {'id': 4, 'type': appEvtAppareilRevoque, 'etiquette': 'Caisse 2', 'role': 'fileul', 'motif': 'Poste volé', 'par': 'admin'},
      ];
      final svc = NotificationsAppairage(magasin: m, lireJournal: (depuis) async => [for (final e in journal) if ((e['id'] as int) > depuis) e]);
      final roles = svc.destinataires();
      expect(roles, isNotEmpty);
      expect(roles, containsAll(gesteReserve(gesteGererAppairage)!.rolesDefaut), reason: 'les rôles d’origine du geste, sans liste écrite dans le service');
      final auditAvant = m.collection('audit').toutes.length;
      final n = await svc.relever();
      expect(n, journal.length * roles.length);
      final notifs = m.collection('notifications').toutes.where((x) => x['type'] == appTypeNotification).toList();
      expect(notifs.map((x) => x['libelle']).toSet(), hasLength(4));
      expect(notifs.firstWhere((x) => x['reference'] == 'appairage:4')['priorite'], 'haute');
      expect(notifs.firstWhere((x) => x['reference'] == 'appairage:3')['detail'], contains('code expiré'));
      expect(m.collection('audit').toutes.length - auditAvant, greaterThanOrEqualTo(journal.length), reason: 'une entrée d’audit par événement (RG-12)');
      expect(await svc.relever(), 0, reason: 'rejouable : rien n’est écrit deux fois');
      // Une décision de la clinique qui retire le geste à un rôle le retire des destinataires.
      m.collection('rbac').inserer({'id': roles.first, 'role': roles.first, 'droitsGestes': {gesteGererAppairage: false}});
      expect(svc.destinataires(), isNot(contains(roles.first)));
    });
  });


  // ============================================================================================================================ SUPERVISION
  group('mere-supervision', () {
    testWidgets('les KPI viennent de l\'état de la mère ; un état inconnu ne rassure pas et se dit', (t) async {
      await monter(t, EcranMraSupervision(source: src, maintenant: () => _t0));
      expect(kpi(t, 'Santé de la mère'), 'ALERTE');
      expect(kpi(t, 'Époque'), '3');
      expect(kpi(t, 'Opérations'), '120');
      expect(kpi(t, 'Retard vers le relais'), '20');
      expect(find.text('Aucune sauvegarde'), findsOneWidget);
      expect(find.text('Jamais joint'), findsOneWidget);
      expect(find.text('Inconnu'), findsOneWidget, reason: 'le contrôle inconnu garde sa pastille neutre');
      expect(find.textContaining('Horloge à vérifier'), findsWidgets);
      await fin(t);
    });

    testWidgets('service muet : « non disponible » et bannière, JAMAIS un zéro', (t) async {
      src.panne = ErreurMere(503, 'indisponible', 'La base ne répond pas.');
      await monter(t, EcranMraSupervision(source: src));
      for (final k in ['Santé de la mère', 'Époque', 'Opérations', 'Retard vers le relais']) {
        expect(kpi(t, k), 'non disponible', reason: k);
      }
      expect(find.textContaining('indisponible'), findsWidgets);
      expect(find.textContaining('Le service de la mère ne répond pas'), findsWidgets);
      await fin(t);
    });

    testWidgets('sans source branchée l\'écran se dessine et dit « non disponible »', (t) async {
      await monter(t, const EcranMraSupervision());
      expect(kpi(t, 'Époque'), 'non disponible');
      expect(find.textContaining('source du moteur non branchée'), findsOneWidget);
      expect(kpi(t, 'Santé de la mère'), 'non disponible');
      await fin(t);
    });

    testWidgets('Sauvegarder maintenant appelle la mère ; un refus s\'affiche avec la cause nommée', (t) async {
      await monter(t, EcranMraSupervision(source: src));
      await toucher(t, bouton('Sauvegarder maintenant'));
      expect(src.appels, ['sauvegarder']);
      expect(find.text('Sauvegarde chiffrée effectuée.'), findsOneWidget);
      src.refus_ = ErreurMere(422, 'disque_plein', 'Plus de place pour la sauvegarde.');
      await toucher(t, bouton('Sauvegarder maintenant'));
      expect(find.textContaining('Plus de place pour la sauvegarde.'), findsOneWidget);
      await fin(t);
    });

    testWidgets('lecture seule : la commande d\'écriture est ABSENTE (pas grisée), les indicateurs restent', (t) async {
      await monter(t, EcranMraSupervision(source: src), droit: const Droit(voir: true, editer: false, annuler: false));
      expect(bouton('Sauvegarder maintenant'), findsNothing);
      expect(bouton('Actualiser'), findsOneWidget);
      expect(kpi(t, 'Époque'), '3');
      await fin(t);
    });

    testWidgets('un appareil bloqué se débloque depuis la supervision', (t) async {
      src.etatMere = EtatMere(
          epoch: 1, seqMax: 1, repSeq: 1, conflitsOuverts: 0, alertes: const [], derives: const [], bloques: const ['u-1'], reinitOuverte: false, restauration: null,
          appareils: [app('u-1', 'Caisse', 'fileul')]);
      await monter(t, EcranMraSupervision(source: src));
      await toucher(t, bouton('Débloquer'));
      expect(src.appels, ['debloquer u-1']);
      await fin(t);
    });
  });

  // ============================================================================================================================ APPAREILS
  group('mere-appareils', () {
    testWidgets('comptes, retard, horloge : une horloge jamais mesurée n\'est PAS déclarée conforme', (t) async {
      await monter(t, EcranMraAppareils(source: src, maintenant: () => _t0));
      expect(kpi(t, 'Appareils actifs'), '3');
      expect(kpi(t, 'Postes fileuls'), '2');
      expect(kpi(t, 'Mobiles'), '1');
      // Le compteur « Horloge à vérifier » est RETIRÉ de cet écran (Direction, 24/11/2026, image 167) ; la colonne Horloge reste.
      expect(find.byWidgetPredicate((w) => w is KpiSigh && w.libelle == 'Horloge à vérifier'), findsNothing);
      expect(find.text('il y a 4 min'), findsOneWidget);
      await afficherColonnes(t, ['Horloge', 'Version']);
      expect(find.text('À vérifier (écart 12 min)'), findsOneWidget);
      expect(find.text('Conforme'), findsNWidgets(2), reason: 'Caisse et Ancien ont été mesurés (écart sous 2 min)');
      expect(find.text('inconnue'), findsOneWidget, reason: 'Neuf n\'a jamais contacté la mère');
      expect(find.text('jamais'), findsOneWidget);
      expect(find.text('Révoqué'), findsOneWidget);
      expect(find.text('non disponible'), findsWidgets, reason: 'agent et version ne sont pas tenus par la mère');
      await fin(t);
    });

    testWidgets('E1600 : la colonne « Fonction » dit ce que la mère a fixé ; un mobile d\'avant la fixation est « Non fixée » (la mère refusera ses pièces)', (t) async {
      final s = SourceFauxMra()
        ..etatMere = EtatMere(
            epoch: 3, seqMax: 120, repSeq: 100, conflitsOuverts: 0, alertes: const [], derives: const [], bloques: const [], reinitOuverte: false, restauration: null,
            appareils: [
              app('u-1', 'Caisse', 'fileul', seq: 5),
              app('u-2', 'Sage-femme de garde', 'mobile', seq: 5, profil: 'soignant', fonction: 'sage_femme'),
              app('u-3', 'Accueil de secours', 'mobile', seq: 5, profil: 'reception'),
              app('u-4', 'Ancien mobile', 'mobile', seq: 5),
            ]);
      await monter(t, EcranMraAppareils(source: s, maintenant: () => _t0));
      expect(find.text('Sage-femme'), findsOneWidget);
      expect(find.text('Non fixée'), findsOneWidget);
      expect(find.text('Aucune'), findsNWidgets(2), reason: 'le poste fileul et la réception de secours n\'ont pas de fonction de soignant');
      await fin(t);
    });

    testWidgets('E1600 : un code de mobile exige un profil ; la réception de secours n\'a pas de fonction, un soignant a la sienne, fixée par le code', (t) async {
      await monter(t, EcranMraAppareils(source: src, maintenant: () => _t0));
      await toucher(t, bouton('Appairer un mobile'));
      expect(find.byKey(const Key('kit:champ:fonction')), findsOneWidget, reason: 'profil soignant par défaut : la fonction se choisit ICI');
      expect(find.textContaining('La fonction est fixée par ce code'), findsNothing, reason: 'texte d’aide retiré (Direction, 25/11/2026, image 174)');
      // Profil « Réception de secours » : la fonction disparaît de la saisie.
      await toucher(t, find.descendant(of: find.byKey(const Key('kit:champ:profil')), matching: find.byType(InkWell)).first);
      await toucher(t, find.text('Réception de secours').last);
      expect(find.byKey(const Key('kit:champ:fonction')), findsNothing);
      await t.enterText(champNom(), 'Accueil de secours');
      await toucher(t, bouton('Générer le code'));
      expect(src.appels.last, 'code-mobile Accueil de secours reception');
      expect(find.textContaining('Ce code appaire : Réception de secours.'), findsOneWidget);
      await fin(t);
    });

    testWidgets('24/11/2026 : un code émis figure AU TABLEAU dès l\'émission (« En attente d\'appairage », sans le code) ; un appareil appairé est « Appairé » avec sa date et son profil ; Actualiser relit la mère', (t) async {
      final s = SourceFauxMra()
        ..etatMere = EtatMere(
            epoch: 1, seqMax: 5, repSeq: 5, conflitsOuverts: 0, alertes: const [], derives: const [], bloques: const [], reinitOuverte: false, restauration: null,
            codes: [CodeEnAttente(etiquette: 'Caisse 2', role: 'fileul', profil: 'caissier', expire: _t0.add(const Duration(minutes: 20)))],
            appareils: [
              Appareil(uuid: 'u-1', etiquette: 'Compta', role: 'fileul', etat: 'actif', dernierContact: null, derniereSeq: 0, deriveMs: 0, profil: 'comptable', appaireLe: _t0.subtract(const Duration(hours: 1))),
            ]);
      await monter(t, EcranMraAppareils(source: s, maintenant: () => _t0), donnees: DonneesNavigation.depuisDossier());
      expect(find.text('Caisse 2'), findsOneWidget, reason: 'la ligne du code émis existe avant tout appairage');
      expect(find.textContaining('Code émis (expire'), findsOneWidget);
      expect(find.text('ABCD2345'), findsNothing);
      expect(find.text('Appairé'), findsOneWidget);
      expect(find.text('Comptable'), findsOneWidget, reason: 'le profil du poste est le libellé du rôle de la matrice');
      expect(find.textContaining('Caissier'), findsWidgets, reason: 'le profil du code en attente aussi');
      await afficherColonnes(t, ['Appairé le']);
      expect(find.text(dateHeureMra(_t0.subtract(const Duration(hours: 1)))), findsOneWidget, reason: 'la date d\'appairage est dans la ligne de l\'appareil');
      s.etatMere = EtatMere(
          epoch: 1, seqMax: 5, repSeq: 5, conflitsOuverts: 0, alertes: const [], derives: const [], bloques: const [], reinitOuverte: false, restauration: null, codes: const [],
          appareils: [app('u-1', 'Compta', 'fileul'), app('u-9', 'Caisse 2', 'fileul', profil: 'caissier')]);
      await toucher(t, find.byKey(const Key('mra-actualiser')));
      expect(find.textContaining('Code émis (expire'), findsNothing, reason: 'le code saisi n\'est plus en attente');
      expect(find.text('Appairé'), findsNWidgets(2));
      await fin(t);
    });

    testWidgets('25/11/2026 (image 171) : colonnes essentielles par défaut, les autres au menu « Colonnes » ; le choix survit à l\'actualisation ; le motif d\'un code annulé reste lisible', (t) async {
      final s = SourceFauxMra()
        ..etatMere = EtatMere(
            epoch: 1, seqMax: 5, repSeq: 5, conflitsOuverts: 0, alertes: const [], derives: const [], bloques: const [], reinitOuverte: false, restauration: null,
            codesClos: [CodeEnAttente(ref: 'r-3', etiquette: 'Telephone essai', role: 'mobile', profil: 'soignant', fonction: 'medecin', annule: true, motif: 'relais injoignable : code jamais émis', expire: _t0)],
            appareils: [app('u-1', 'Compta', 'fileul')]);
      await monter(t, EcranMraAppareils(source: s, maintenant: () => _t0), donnees: DonneesNavigation.depuisDossier(), taille: const Size(1900, 1100));
      String entete(String l) => l.toUpperCase();
      for (final l in ['Appareil', 'Type', 'Utilisateur système', 'Profil et fonction', 'État', 'Dernier échange', 'Retard']) {
        expect(find.text(entete(l)), findsOneWidget, reason: 'colonne essentielle « $l » affichée par défaut');
      }
      for (final l in ['Code émis le', 'Appairé le', 'Première connexion', 'Mot de passe défini', 'Échéance ou motif', 'Chemin', 'Horloge', 'Version']) {
        expect(find.text(entete(l)), findsNothing, reason: 'colonne secondaire « $l » masquée par défaut');
      }
      expect(find.text('Motif : relais injoignable : code jamais émis'), findsOneWidget, reason: 'un code annulé est un refus nommé : son motif se lit sous l’état');
      await afficherColonnes(t, ['Chemin', 'Version']);
      expect(find.text(entete('Chemin')), findsOneWidget);
      expect(find.text(entete('Version')), findsOneWidget);
      await toucher(t, find.byKey(const Key('mra-actualiser')));
      expect(find.text(entete('Chemin')), findsOneWidget, reason: 'le choix du menu « Colonnes » survit à l’actualisation');
      expect(find.text(entete('Version')), findsOneWidget);
      expect(find.text(entete('Horloge')), findsNothing);
      await fin(t);
    });

    testWidgets('24/11/2026 : « Appairer un poste » propose les rôles de la matrice (les dix profils demandés), jamais une liste écrite ; le profil choisi part avec le code', (t) async {
      await monter(t, EcranMraAppareils(source: src, maintenant: () => _t0), donnees: DonneesNavigation.depuisDossier());
      await toucher(t, bouton('Appairer un poste'));
      // La liste proposée = les rôles de la matrice en force (les dix profils demandés y sont) : lue de la matrice, jamais écrite dans l'écran.
      final proposes = {for (final p in profilsDePoste(DonneesNavigation.depuisDossier().matrice)) p.id: p.libelle};
      for (final id in ['comptable', 'stock', 'rh', 'direction', 'reception', 'caissier', 'laborantin', 'medecin', 'sage_femme', 'infirmier']) {
        expect(proposes.containsKey(id), isTrue, reason: 'profil « $id » absent de la liste proposée à l\'appairage');
      }
      await toucher(t, find.descendant(of: find.byKey(const Key('kit:champ:profil')), matching: find.byType(InkWell)).first);
      await toucher(t, find.text('Médecin').last);
      await t.enterText(champNom(), 'Cabinet 3');
      await toucher(t, bouton('Générer le code'));
      expect(src.dernierProfilPoste, 'medecin');
      expect(find.textContaining('Ce code appaire un poste au profil : Médecin'), findsOneWidget);
      await fin(t);
    });

    testWidgets('24/11/2026 : les refus de l\'appairage sont DITS en français (code déjà utilisé, relais injoignable) avec le geste, à la mère', (t) async {
      await monter(t, EcranMraAppareils(source: src, maintenant: () => _t0));
      src.refus_ = ErreurMere(503, 'relais_injoignable', 'Le relais ne répond pas : le code n’a pas été émis.', 'Vérifier l’adresse du relais');
      await toucher(t, bouton('Appairer un mobile'));
      await t.enterText(champNom(), 'Tel 1');
      await toucher(t, bouton('Générer le code'));
      expect(find.textContaining('Le relais ne répond pas : le code n’a pas été émis. Vérifier l’adresse du relais.'), findsOneWidget);
      expect(phraseRefusAppairage(ErreurMere(403, 'code_expire', 'Ce code a expiré.')), contains('a expiré'));
      expect(phraseRefusAppairage(ErreurMere(403, 'code_utilise', '')), contains('déjà servi'));
      expect(phraseRefusAppairage(ErreurMere(409, 'appareil_deja_appaire', '')), contains('déjà appairé'));
      expect(phraseRefusAppairage(TimeoutException('x')), contains('ne répond pas'));
      await t.pump(const Duration(seconds: 10));
      // Essai piloté du 24/11/2026 : le refus d'émission RESTE à l'écran (fenêtre, pas un message éphémère) avec son code, et dit que la ligne « Code annulé » porte ce motif.
      expect(find.byKey(const Key('mra:refus-code')), findsOneWidget);
      expect(find.text('Code du refus : relais_injoignable'), findsOneWidget);
      expect(find.textContaining('« Code annulé »'), findsOneWidget);
      src.refus_ = null;
      await toucher(t, find.byKey(const Key('mra:refus-code-fermer')));
      expect(find.byKey(const Key('mra:refus-code')), findsNothing);
      await fin(t);
    });

    testWidgets('Révoquer demande confirmation puis appelle la mère ; un appareil révoqué n\'a plus la commande', (t) async {
      await monter(t, EcranMraAppareils(source: src, maintenant: () => _t0));
      expect(find.widgetWithText(BoutonSigh, 'Révoquer'), findsNWidgets(3), reason: '3 appareils non révoqués');
      // Le tableau est large (colonnes du CRUD) : le bouton est déclenché directement.
      t.widget<BoutonSigh>(find.widgetWithText(BoutonSigh, 'Révoquer').first).onPressed!();
      await t.pump(const Duration(milliseconds: 400));
      expect(find.text('Révoquer cet appareil ?'), findsOneWidget);
      expect(src.appels, isEmpty, reason: 'rien n\'est parti avant la confirmation');
      // 24/11/2026 : le MOTIF est obligatoire (journal d'appairage) ; sans motif, rien ne part.
      await toucher(t, find.byKey(const Key('mra-motif-ok')));
      expect(src.gestesAppairage, isEmpty, reason: 'pas de révocation sans motif');
      await t.enterText(find.descendant(of: find.byKey(const Key('kit:champ:motif')), matching: find.byType(TextField)), 'Poste remplacé');
      await toucher(t, find.byKey(const Key('mra-motif-ok')));
      expect(src.gestesAppairage.single.$1, '/admin/appareil/revoquer');
      expect(src.gestesAppairage.single.$2['uuid'], startsWith('u-'));
      expect(src.gestesAppairage.single.$2['motif'], 'Poste remplacé');
      await fin(t);
    });

    testWidgets('Appairer un poste : le code à usage unique s\'affiche ; un mobile reçoit aussi la clé', (t) async {
      await monter(t, EcranMraAppareils(source: src, maintenant: () => _t0));
      await toucher(t, bouton('Appairer un poste'));
      await t.enterText(champNom(), 'Réception');
      await toucher(t, bouton('Générer le code'));
      expect(src.appels, ['code-poste Réception']);
      expect(find.byKey(const Key('mra-code')), findsOneWidget);
      expect(find.text('ABCD2345'), findsOneWidget);
      expect(find.byKey(const Key('mra-cle')), findsNothing);
      await toucher(t, bouton('Fermer'));

      await toucher(t, bouton('Appairer un mobile'));
      await t.enterText(champNom(), 'Dr Yoro 2');
      await toucher(t, bouton('Générer le code'));
      // E1600 : le code porte l'affectation (profil, fonction), présélectionnée sur le premier choix.
      expect(src.appels.last, 'code-mobile Dr Yoro 2 soignant medecin');
      expect(find.byKey(const Key('mra-affectation')), findsOneWidget);
      expect(find.textContaining('Ce code appaire : Soignant, Médecin.'), findsOneWidget);
      // Défaut 5 (25/11/2026) : la clé s'affiche par groupes de 4 (police à chasse fixe) et en QR ; la copie porte la clé EXACTE.
      expect(find.byKey(const Key('mra-cle')), findsOneWidget);
      expect(find.byKey(const Key('mra-qr-cle')), findsOneWidget);
      expect(find.text('CLE-'), findsOneWidget);
      expect(find.textContaining(nonDisponible), findsNothing, reason: 'plus de « QR de la clé : non disponible »');
      final lu = mobLireTexteQr(t.widget<QrCodeSigh>(find.byKey(const Key('mra-qr-cle'))).texte)!;
      expect((lu.code, lu.cle), ('MOBI2345', 'CLE-CLINIQUE-XYZ'), reason: 'le QR porte ce que le téléphone saisit');
      String? copie;
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') copie = (call.arguments as Map)['text'] as String?;
        return null;
      });
      addTearDown(() => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
      await toucher(t, find.byKey(const Key('mra-copier-cle')));
      expect(copie, 'CLE-CLINIQUE-XYZ', reason: '« Copier la clé » copie la clé EXACTE, sans les espaces des groupes');
      await toucher(t, bouton('Fermer'));
      await fin(t);
    });

    testWidgets('ESSAI DU 25/11/2026 : le service d’un soignant qui ouvre « Mon service » est OBLIGATOIRE ; refus nommé SERVICE_REQUIS, rien ne part sans lui', (t) async {
      await monter(t, EcranMraAppareils(source: src, maintenant: () => _t0));
      await toucher(t, bouton('Appairer un mobile'));
      await t.enterText(champNom(), 'Tel infirmier');
      // Médecin (premier choix) : pas de « Mon service », le service n'est pas exigé.
      expect(find.text('Service du soignant (aile) pour « Mon service » *'), findsNothing);
      await toucher(t, find.descendant(of: find.byKey(const Key('kit:champ:fonction')), matching: find.byType(InkWell)).first);
      await toucher(t, find.text(mobLibelleFonction('infirmier')).last);
      expect(find.text('Service du soignant (aile) pour « Mon service » *'), findsOneWidget, reason: 'le champ est marqué obligatoire');
      await toucher(t, find.byKey(const Key('mra-generer-mobile')));
      expect(src.appels, isEmpty, reason: 'aucun code émis sans service');
      expect(find.textContaining('(SERVICE_REQUIS)'), findsOneWidget);
      expect(find.textContaining(mobRefusServiceRequis.geste), findsOneWidget);
      await toucher(t, find.descendant(of: find.byKey(const Key('kit:champ:service')), matching: find.byType(InkWell)).first);
      await toucher(t, find.text(hosServicesDeSoins().first).last);
      await toucher(t, find.byKey(const Key('mra-generer-mobile')));
      expect(src.appels.last, 'code-mobile Tel infirmier soignant infirmier');
      expect(src.dernierService, hosServicesDeSoins().first);
      await toucher(t, bouton('Fermer'));
      await fin(t);
    });

    testWidgets('la durée de validité du code est CELLE QUE LA MÈRE ANNONCE (poste ET mobile), jamais un nombre écrit : si la mère n\'annonce rien, l\'écran le dit', (t) async {
      await monter(t, EcranMraAppareils(source: src, maintenant: () => _t0));
      await toucher(t, bouton('Appairer un poste'));
      await t.enterText(champNom(), 'Réception');
      await toucher(t, bouton('Générer le code'));
      expect(t.widget<Text>(find.byKey(const Key('mra-validite'))).data, 'À usage unique, valable 20 minutes.', reason: '1200 s annoncées par la mère');
      expect(find.textContaining('15 minutes'), findsNothing);
      await toucher(t, bouton('Fermer'));

      await toucher(t, bouton('Appairer un mobile'));
      await t.enterText(champNom(), 'Dr Yoro 3');
      src.validiteSecondes = 5400;
      await toucher(t, bouton('Générer le code'));
      expect(t.widget<Text>(find.byKey(const Key('mra-validite'))).data, 'À usage unique, valable 90 minutes.', reason: 'la valeur change avec le réglage de la mère');
      await toucher(t, bouton('Fermer'));

      src.validiteSecondes = null;
      await toucher(t, bouton('Appairer un poste'));
      await t.enterText(champNom(), 'Pharmacie');
      await toucher(t, bouton('Générer le code'));
      final dit = t.widget<Text>(find.byKey(const Key('mra-validite'))).data!;
      expect(dit, contains('n’est pas communiquée par la mère'));
      expect(dit, isNot(contains('minutes')), reason: 'aucun nombre supposé');
      await toucher(t, bouton('Fermer'));
      await fin(t);
    });

    testWidgets('le nom de l\'appareil est obligatoire : aucun code sans nom', (t) async {
      await monter(t, EcranMraAppareils(source: src));
      await toucher(t, bouton('Appairer un poste'));
      await toucher(t, bouton('Générer le code'));
      expect(src.appels, isEmpty);
      expect(find.text('Ce champ est obligatoire.'), findsOneWidget);
      await t.pump(const Duration(seconds: 1));
      await t.tapAt(const Offset(5, 5));
      await t.pump(const Duration(milliseconds: 400));
      await fin(t);
    });

    testWidgets('Renvoyer vers tous : confirmation, appel, accusés par poste', (t) async {
      src.etatMere = EtatMere(
          epoch: 1, seqMax: 5, repSeq: 5, conflitsOuverts: 0, alertes: const [], derives: const [], bloques: const [], reinitOuverte: false, restauration: null,
          marqueResync: '1730000000000', acksResync: const ['u-1', 'u-9'],
          appareils: [app('u-1', 'Caisse', 'fileul', seq: 5), app('u-2', 'Labo', 'fileul', seq: 5), app('u-3', 'Ancien', 'fileul', etat: 'revoque')]);
      await monter(t, EcranMraAppareils(source: src, maintenant: () => _t0));
      expect(find.textContaining('1 accusé(s) sur 2'), findsOneWidget, reason: 'u-9 inconnu et u-3 révoqué ne comptent pas');
      expect(find.textContaining('en attente : Labo'), findsOneWidget);
      await toucher(t, bouton('Renvoyer vers tous'));
      expect(src.appels, isEmpty);
      await toucher(t, find.descendant(of: find.byKey(const Key('kit:modale-panneau')), matching: find.widgetWithText(BoutonSigh, 'Renvoyer')));
      expect(src.appels, ['resync']);
      await fin(t);
    });

    testWidgets('lecture seule : ni appairage, ni renvoi, ni révocation', (t) async {
      await monter(t, EcranMraAppareils(source: src), droit: const Droit(voir: true, editer: false, annuler: false));
      for (final l in ['Appairer un poste', 'Appairer un mobile', 'Renvoyer vers tous', 'Révoquer']) {
        expect(bouton(l), findsNothing, reason: l);
      }
      expect(kpi(t, 'Appareils actifs'), '3');
      await fin(t);
    });
  });

  // ============================================================================================================================ CONFLITS
  group('mere-conflits', () {
    testWidgets('ouverts, doublons ; « tranchés 30 j » non disponible (la mère ne date pas la décision)', (t) async {
      await monter(t, EcranMraConflits(source: src));
      expect(kpi(t, 'Ouverts'), '2');
      expect(kpi(t, 'Doublons possibles'), '1');
      expect(kpi(t, 'Tranchés (30 j)'), 'non disponible');
      expect(find.textContaining('1 tranché(s) au total'), findsOneWidget);
      expect(find.text('222'), findsOneWidget);
      expect(find.text('333'), findsOneWidget);
      expect(find.text('Caisse'), findsOneWidget, reason: 'origine nommée par l\'appareil');
      expect(find.text('non disponible'), findsWidgets, reason: 'origine du doublon non portée par la mère');
      expect(find.textContaining('Version B retenue'), findsOneWidget);
      await fin(t);
    });

    testWidgets('Garder B pose la décision b ; le doublon se classe par « Ce n\'est pas un doublon » (a)', (t) async {
      await monter(t, EcranMraConflits(source: src));
      expect(find.widgetWithText(BoutonSigh, 'Garder A'), findsOneWidget);
      await toucher(t, find.widgetWithText(BoutonSigh, 'Garder B'));
      await toucher(t, find.widgetWithText(BoutonSigh, 'Ce n’est pas un doublon'));
      expect(src.appels, ['trancher 7 b', 'trancher 8 a']);
      await fin(t);
    });

    testWidgets('un refus de la mère (conflit déjà tranché) s\'affiche avec sa cause nommée', (t) async {
      src.refus_ = ErreurMere(422, 'conflit_inconnu', 'Conflit inexistant ou déjà tranché.');
      await monter(t, EcranMraConflits(source: src));
      await toucher(t, find.widgetWithText(BoutonSigh, 'Garder A'));
      expect(find.textContaining('Conflit inexistant ou déjà tranché.'), findsOneWidget);
      await fin(t);
    });

    testWidgets('« Fusionner à la main » n\'est pas une commande : l\'écran dit pourquoi', (t) async {
      await monter(t, EcranMraConflits(source: src));
      expect(bouton('Fusionner à la main'), findsNothing);
      expect(find.textContaining('Fusionner à la main'), findsOneWidget);
      await fin(t);
    });

    testWidgets('lecture seule : aucune commande d\'arbitrage', (t) async {
      await monter(t, EcranMraConflits(source: src), droit: const Droit(voir: true, editer: false, annuler: false));
      expect(bouton('Garder A'), findsNothing);
      expect(bouton('Garder B'), findsNothing);
      expect(find.text('À arbitrer'), findsWidgets);
      await fin(t);
    });
  });

  // ============================================================================================================================ À TRAITER
  group('mere-a-traiter', () {
    testWidgets('la mère n\'expose pas les refus : « non disponible », aucun zéro', (t) async {
      await monter(t, EcranMraATraiter(source: src));
      for (final k in ['Refus ouverts', 'Appareils concernés', 'Plus ancien']) {
        expect(kpi(t, k), 'non disponible', reason: k);
      }
      expect(find.textContaining('aucune route pour la lire'), findsOneWidget);
      for (final h in ['APPAREIL', 'OPÉRATION', 'CODE', 'MOTIF', 'GESTE DE CORRECTION', 'ÂGE']) {
        expect(find.text(h), findsOneWidget, reason: 'en-tête $h même sans donnée');
      }
      await fin(t);
    });

    testWidgets('avec des refus : cause nommée, geste de correction, âge ; pas de commande Relancer', (t) async {
      src.refusListe = [
        RefusMra(appareil: 'u-1', operation: 'op-1', code: 'numero_hors_plage', motif: 'Le code CBG/1/26 n\'appartient pas à la plage de ce poste.', geste: 'Demander une nouvelle plage', quand: _t0.subtract(const Duration(hours: 2))),
        RefusMra(appareil: 'u-2', operation: 'op-2', code: 'invariant_viole', motif: 'Stock insuffisant pour A1.', geste: 'Corriger la quantité', quand: _t0.subtract(const Duration(minutes: 5))),
        RefusMra(appareil: 'u-1', operation: 'op-3', code: 'droit_refuse', motif: 'Un référentiel ne se modifie qu\'à la console de la mère.', geste: 'Demander la modification', quand: _t0.subtract(const Duration(minutes: 1))),
      ];
      await monter(t, EcranMraATraiter(source: src, maintenant: () => _t0));
      expect(kpi(t, 'Refus ouverts'), '3');
      expect(kpi(t, 'Appareils concernés'), '2');
      expect(kpi(t, 'Plus ancien'), 'il y a 2 h');
      expect(find.text('numero_hors_plage'), findsOneWidget);
      expect(find.text('Demander une nouvelle plage'), findsOneWidget);
      expect(find.text('Caisse'), findsWidgets);
      expect(bouton('Relancer'), findsNothing, reason: 'la mère ne rejoue pas un refus : pas de commande trompeuse');
      expect(find.textContaining('Relancer'), findsOneWidget);
      await fin(t);
    });

    testWidgets('aucun refus : « rien à corriger » et KPI à zéro (la mère l\'a dit)', (t) async {
      src.refusListe = const [];
      await monter(t, EcranMraATraiter(source: src));
      expect(kpi(t, 'Refus ouverts'), '0');
      expect(kpi(t, 'Plus ancien'), 'aucun');
      expect(find.text('Aucune opération refusée.'), findsOneWidget);
      await fin(t);
    });
  });

  // ============================================================================================================================ JOURNAL
  group('mere-journal-operations', () {
    OperationMra op(int s, String a, {DateTime? q, String famille = 'A'}) => OperationMra(seq: s, appareil: a, type: 'modifier', collection: 'patients', famille: famille, fiche: 'p$s', quand: q);

    testWidgets('séquence, époque, appareils à jour et curseurs viennent de l\'état ; un journal vide se dit « Aucune opération au journal. »', (t) async {
      src.ops = const [];
      await monter(t, EcranMraJournalOperations(source: src));
      expect(kpi(t, 'Séquence courante'), '120');
      expect(kpi(t, 'Époque'), '3');
      expect(kpi(t, 'Appareils à jour'), '0 / 3', reason: '3 appareils non révoqués, aucun n\'a le curseur 120');
      expect(kpi(t, 'Opérations au journal'), '0');
      expect(find.text('Aucune opération au journal.'), findsOneWidget);
      expect(find.textContaining('aucune route pour la lire'), findsNothing, reason: 'la mère expose le journal depuis le 24/11/2026');
      expect(find.text('118'), findsOneWidget, reason: 'curseur de la Caisse');
      expect(find.text('Ancien (révoqué)'), findsOneWidget);
      await fin(t);
    });

    testWidgets('opérations : ordre de séquence décroissant, famille nommée, date de l\'appareil ou « non disponible »', (t) async {
      src.ops = [op(1, 'u-1'), op(3, 'u-2', q: DateTime(2026, 10, 30, 9, 5), famille: 'D'), op(2, 'u-1')];
      await monter(t, EcranMraJournalOperations(source: src));
      final seqs = t.widgetList<Text>(find.descendant(of: find.byType(TableauSigh), matching: find.byType(Text))).map((w) => w.data).toList();
      expect(seqs.indexOf('3') < seqs.indexOf('2') && seqs.indexOf('2') < seqs.indexOf('1'), isTrue, reason: '$seqs');
      expect(find.text('30/10/2026 09:05'), findsOneWidget);
      expect(find.text('D'), findsOneWidget, reason: 'la famille telle que la mère la nomme');
      expect(find.text('non disponible'), findsNWidgets(2), reason: 'deux opérations sans horloge');
      expect(kpi(t, 'Opérations au journal'), '3');
      await fin(t);
    });

    testWidgets('filtre par appareil : la mère reçoit le filtre, la page et le total suivent ; aucune opération : état vide franc', (t) async {
      src.ops = [op(1, 'u-1'), op(2, 'u-2'), op(3, 'u-1')];
      await monter(t, EcranMraJournalOperations(source: src));
      for (final cle in ['appareil', 'collection', 'famille', 'periode']) {
        expect(find.byKey(Key('mra-filtre-$cle')), findsOneWidget, reason: 'filtre $cle');
      }
      await toucher(t, find.descendant(of: find.byKey(const Key('mra-filtre-appareil')), matching: find.byType(InkWell)).first);
      await toucher(t, find.text('Dr Yoro').last);
      await t.pump(const Duration(milliseconds: 200));
      expect(src.filtresLus.last.appareil, 'u-2');
      expect(kpi(t, 'Opérations (filtre)'), '1');
      src.ops = [op(1, 'u-1')];
      await t.pump(const Duration(seconds: 6));
      expect(find.text('Aucune opération pour ces filtres.'), findsOneWidget);
      await fin(t);
    });

    testWidgets('période : le filtre part avec une date de début (horloge de l\'appareil)', (t) async {
      src.ops = [op(1, 'u-1')];
      await monter(t, EcranMraJournalOperations(source: src, maintenant: () => _t0));
      await toucher(t, find.descendant(of: find.byKey(const Key('mra-filtre-periode')), matching: find.byType(InkWell)).first);
      await toucher(t, find.text('7 derniers jours').last);
      await t.pump(const Duration(milliseconds: 200));
      expect(src.filtresLus.last.du, _t0.subtract(const Duration(days: 7)));
      await fin(t);
    });

    testWidgets('pagination : « Opérations plus anciennes » demande la page sous la dernière séquence, sans doublon', (t) async {
      src.limiteFaux = 2;
      src.ops = [for (var i = 1; i <= 5; i++) op(i, 'u-1')];
      await monter(t, EcranMraJournalOperations(source: src));
      expect(find.text('2 opération(s) affichée(s) sur 5.'), findsOneWidget);
      await toucher(t, find.byKey(const Key('mra-journal-plus')));
      expect(src.filtresLus.last.avant, 4);
      expect(find.text('4 opération(s) affichée(s) sur 5.'), findsOneWidget);
      await toucher(t, find.byKey(const Key('mra-journal-plus')));
      expect(find.text('5 opération(s) affichée(s) sur 5.'), findsOneWidget);
      expect(find.byKey(const Key('mra-journal-plus')), findsNothing, reason: 'fin du journal');
      await fin(t);
    });

    testWidgets('appareils à jour : tous au curseur courant', (t) async {
      src.etatMere = EtatMere(
          epoch: 1, seqMax: 5, repSeq: 5, conflitsOuverts: 0, alertes: const [], derives: const [], bloques: const [], reinitOuverte: false, restauration: null,
          appareils: [app('u-1', 'Caisse', 'fileul', seq: 5), app('u-2', 'Labo', 'fileul', seq: 5)]);
      await monter(t, EcranMraJournalOperations(source: src));
      expect(kpi(t, 'Appareils à jour'), '2 / 2');
      await fin(t);
    });

    testWidgets('Renvoyer vers tous : confirmation puis appel ; absent en lecture seule', (t) async {
      await monter(t, EcranMraJournalOperations(source: src));
      await toucher(t, bouton('Renvoyer vers tous'));
      expect(src.appels, isEmpty);
      await toucher(t, find.descendant(of: find.byKey(const Key('kit:modale-panneau')), matching: find.widgetWithText(BoutonSigh, 'Renvoyer')));
      expect(src.appels, ['resync']);
      await monter(t, EcranMraJournalOperations(source: src), droit: const Droit(voir: true, editer: false, annuler: false));
      expect(bouton('Renvoyer vers tous'), findsNothing);
      await fin(t);
    });

    testWidgets('un refus de la mère se dit dans la bannière (code et motif), jamais un zéro', (t) async {
      src.panne = ErreurMere(403, 'admin_requis', 'Accès administrateur requis.', 'Reconstruire l’installateur avec le même SIGH_ADMIN');
      await monter(t, EcranMraJournalOperations(source: src));
      expect(kpi(t, 'Opérations au journal'), 'non disponible');
      expect(find.textContaining('Accès administrateur requis.'), findsWidgets);
      await fin(t);
    });
  });

  // ============================================================================================================================ PLAGES ET BAUX
  group('mere-plages-baux', () {
    testWidgets('sans plage ni bail : états vides francs ; les gestes absents restent nommés, sans commande', (t) async {
      src.plagesBaux = const PlagesBauxMra(plages: [], baux: []);
      await monter(t, EcranMraPlagesBaux(source: src));
      expect(kpi(t, 'Plages actives'), '0');
      expect(kpi(t, 'Baux ouverts'), '0');
      expect(kpi(t, 'Numéros PROV- à réconcilier'), 'non disponible', reason: 'la mère ne garde aucun numéro provisoire en attente');
      expect(find.text('Aucune plage allouée.'), findsOneWidget);
      expect(find.text('Aucun bail de stock.'), findsOneWidget);
      expect(bouton('Allouer une plage'), findsNothing);
      expect(bouton('Accorder un bail'), findsNothing);
      expect(find.textContaining('Allouer une plage'), findsOneWidget);
      expect(find.textContaining('Accorder un bail'), findsOneWidget);
      expect(find.textContaining('aucune route pour la lire'), findsNothing);
      await fin(t);
    });

    testWidgets('plages par poste : codes reçus, restants « au plus », états ; une autre série n\'est pas comptée et le dit', (t) async {
      src.plagesBaux = const PlagesBauxMra(plages: [
        PlageMra(appareil: 'u-1', debut: 101, fin: 150, annee: 2026, utilises: 38),
        PlageMra(appareil: 'u-1', debut: 151, fin: 160, annee: 2026, utilises: 10),
        PlageMra(appareil: 'u-4', debut: 161, fin: 170, annee: 2026, utilises: 0),
        PlageMra(appareil: 'u-2', nom: 'commandes', debut: 1, fin: 50, annee: 2026),
      ], baux: [
        BailMra(appareil: 'u-1', article: 'ART-1', restant: 4, stock: 20, reserve: 4, disponible: 16),
        BailMra(appareil: 'u-2', article: 'ART-2', restant: 0, stock: 3, reserve: 0, disponible: 3),
      ]);
      await monter(t, EcranMraPlagesBaux(source: src));
      expect(kpi(t, 'Plages actives'), '2', reason: 'la plage épuisée et celle d\'une autre série ne comptent pas');
      expect(find.textContaining('1 plage(s) d’une autre série'), findsOneWidget);
      expect(kpi(t, 'Baux ouverts'), '1');
      expect(find.text('101 à 150 (50 numéros), 2026'), findsOneWidget);
      expect(find.text('au plus 12'), findsOneWidget);
      expect(find.text('Active'), findsOneWidget);
      expect(find.text('Épuisée'), findsOneWidget);
      expect(find.text('Non entamée'), findsOneWidget);
      expect(find.text('Dossiers patients'), findsNWidgets(3));
      expect(find.text('commandes'), findsOneWidget);
      expect(find.text('Caisse'), findsWidgets, reason: 'appareil nommé par son étiquette');
      expect(find.text('16'), findsOneWidget, reason: 'disponible hors baux');
      expect(find.text('Ouvert'), findsOneWidget);
      expect(find.text('Épuisé'), findsOneWidget);
      await fin(t);
    });

    testWidgets('service muet : « non disponible » et bannière, jamais un zéro', (t) async {
      src.panne = ErreurMere(503, 'mere_sans_reponse', 'Le service de la mère n’a pas répondu.');
      await monter(t, EcranMraPlagesBaux(source: src));
      for (final k in ['Plages actives', 'Baux ouverts']) {
        expect(kpi(t, k), 'non disponible', reason: k);
      }
      expect(find.textContaining('Le service de la mère ne répond pas'), findsWidgets);
      await fin(t);
    });
  });

  // ============================================================================================================================ LOTS
  group('mere-lots-tournee', () {
    LotMra lot(String a, int n, DateTime expire, {int? retour, bool? remis = true}) =>
        LotMra(appareil: a, dossiers: n, depose: _t0.subtract(const Duration(hours: 6)), expire: expire, remis: remis, saisiesRemontees: retour);

    testWidgets('aucun lot : état vide franc ; « Saisies à remonter » reste non disponible (le téléphone les garde)', (t) async {
      src.lotsListe = const [];
      await monter(t, EcranMraLotsTournee(source: src));
      expect(kpi(t, 'Lots actifs'), '0');
      expect(kpi(t, 'Dossiers sur le terrain'), '0');
      expect(kpi(t, 'Saisies à remonter'), 'non disponible');
      expect(find.text('Aucun lot déposé.'), findsOneWidget);
      expect(find.textContaining('remonte par le relais'), findsNothing, reason: 'bandeau explicatif retiré (Direction, 24/11/2026)');
      await fin(t);
    });

    testWidgets('lots actifs et expirés, remise au relais et RETOUR ; un retour inconnu rend le total « non calculable »', (t) async {
      src.lotsListe = [
        lot('u-2', 8, _t0.add(const Duration(hours: 20)), retour: 2),
        lot('u-2', 5, _t0.subtract(const Duration(hours: 1)), retour: 1),
        lot('u-2', 4, _t0.add(const Duration(hours: 5)), retour: 3, remis: false),
      ];
      await monter(t, EcranMraLotsTournee(source: src, maintenant: () => _t0));
      expect(kpi(t, 'Lots actifs'), '2');
      expect(kpi(t, 'Dossiers sur le terrain'), '12', reason: 'le lot expiré ne compte pas');
      expect(kpi(t, 'Saisies remontées'), '5');
      expect(find.text('Expiré'), findsOneWidget);
      expect(find.text('En attente'), findsOneWidget);
      expect(find.text('Oui'), findsNWidgets(2));
      expect(find.text('Dr Yoro'), findsWidgets);
      src.lotsListe = [lot('u-2', 8, _t0.add(const Duration(hours: 20)))];
      await t.pump(const Duration(seconds: 6));
      expect(kpi(t, 'Saisies remontées'), 'non calculable');
      await fin(t);
    });

    testWidgets('Composer un lot : sans mobile appairé, refus nommé et rien n\'est envoyé', (t) async {
      src.etatMere = EtatMere(
          epoch: 1, seqMax: 1, repSeq: 1, conflitsOuverts: 0, alertes: const [], derives: const [], bloques: const [], reinitOuverte: false, restauration: null,
          appareils: [app('u-1', 'Caisse', 'fileul')]);
      await monter(t, EcranMraLotsTournee(source: src));
      await toucher(t, bouton('Composer un lot'));
      expect(find.textContaining('Aucun mobile appairé'), findsOneWidget);
      expect(src.appels, isEmpty);
      await fin(t);
    });

    testWidgets('Composer un lot : mobile, durée, dossiers choisis ; la mère dit combien elle en retient', (t) async {
      src.retenus = 1;
      final m = Magasin({
        'audit': const <Fiche>[],
        'patients': [
          {'id': 'p1', 'statut': 'actif', 'code': 'CBG/1/26', 'nom': 'AMITU', 'prenom': 'Roulin'},
          {'id': 'p2', 'statut': 'actif', 'code': 'CBG/2/26', 'nom': 'BIO', 'prenom': 'Pouchul'},
        ],
      }, 'POSTE');
      await monter(t, EcranMraLotsTournee(source: src), magasin: m);
      await toucher(t, bouton('Composer un lot'));
      expect(find.textContaining('Dossiers du jour'), findsOneWidget);
      await toucher(t, find.descendant(of: find.byKey(const Key('kit:champ:dossiers')), matching: find.byType(InkWell)).first);
      await toucher(t, find.textContaining('AMITU').last);
      await toucher(t, find.textContaining('BIO').last);
      await t.tapAt(const Offset(5, 5));
      await t.pump(const Duration(milliseconds: 400));
      await t.enterText(find.descendant(of: find.byKey(const Key('kit:champ:heures')), matching: find.byType(TextField)), '24');
      await toucher(t, bouton('Déposer le lot'));
      expect(src.appels, hasLength(1), reason: '${src.appels}');
      expect(src.appels.single, 'lot u-2 patients:p1,patients:p2 86400000');
      expect(find.textContaining('1 dossier(s) retenu(s) sur 2'), findsOneWidget, reason: 'l\'écart est nommé');
      await fin(t);
    });

    testWidgets('lecture seule : la commande Composer un lot est absente', (t) async {
      await monter(t, EcranMraLotsTournee(source: src), droit: const Droit(voir: true, editer: false, annuler: false));
      expect(bouton('Composer un lot'), findsNothing);
      await fin(t);
    });
  });

  // ============================================================================================================================ COQUE ET ADAPTATEUR
  group('adaptateur du service et coque', () {
    final donnees = DonneesNavigation.depuisDossier();
    final appels = <String>[];

    ClientMere client() => ClientMere(
        base: Uri.parse('http://mere.test'),
        secretAdmin: 's',
        client: MockClient((req) async {
          appels.add('${req.method} ${req.url.path}');
          switch (req.url.path) {
            case '/admin/etat':
              return http.Response(
                  jsonEncode({
                    'epoch': 2,
                    'seq_max': 40,
                    'rep_seq': 38,
                    'conflits_ouverts': 1,
                    'alertes': [],
                    'derives': [],
                    'bloques': [],
                    'resync': {'marque': null, 'acks': []},
                    'appareils': [
                      {'uuid': 'u-1', 'etiquette': 'Caisse', 'role': 'fileul', 'etat': 'actif', 'dernier_contact': 1, 'dernier_seq': 40, 'derive_ms': 0}
                    ],
                  }),
                  200);
            case '/admin/supervision':
              return http.Response(jsonEncode({'etat': 'ok', 'depot': 'sqlite', 'controles': []}), 200);
            case '/admin/conflits':
              return http.Response(jsonEncode([]), 200);
            case '/admin/lot':
              return http.Response(jsonEncode({'fiches': 2}), 200);
            case '/admin/operations':
              appels.removeLast();
              appels.add('GET /admin/operations?${req.url.query}');
              return http.Response(jsonEncode({'operations': [{'seq': 8, 'appareil': 'u-1', 'type': 'creer', 'collection': 'patients', 'famille': 'A', 'fiche': 'p8', 'quand': null}], 'total': 1, 'suivant': null, 'collections': ['patients'], 'familles': ['A']}), 200);
            case '/admin/plages-baux':
              return http.Response(jsonEncode({'plages': [{'appareil': 'u-1', 'nom': 'patients', 'debut': 1, 'fin': 10, 'annee': 2026, 'taille': 10, 'utilises': 3}], 'baux': [{'appareil': 'u-1', 'article': 'A1', 'reste': 4, 'stock': 20, 'reserve': 4, 'disponible': 16}]}), 200);
            case '/admin/lots':
              return http.Response(jsonEncode({'lots': [{'appareil': 'u-2', 'n': 1, 'le': 1, 'expire': 2, 'dossiers': 3, 'catalogue': 0, 'remis': true, 'saisies_remontees': 2}]}), 200);
          }
          return http.Response('{}', 404);
        }));

    Future<void> ouvrirEcran(WidgetTester t, String id, {String role = 'admin'}) async {
      t.view.physicalSize = const Size(1600, 1000);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      await t.pumpWidget(SighPoste(
          key: UniqueKey(), donnees: donnees, config: ConfigPoste(mode: ModePoste.mere, role: role), client: client(), ecranInitial: id));
      for (var i = 0; i < 5; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
    }

    for (final id in ['mere-supervision', 'mere-appareils', 'mere-conflits', 'mere-a-traiter', 'mere-journal-operations', 'mere-plages-baux', 'mere-lots-tournee']) {
      testWidgets('la coque sert $id (mode mère) avec le service branché', (t) async {
        await ouvrirEcran(t, id);
        expect(find.byKey(const Key('titre-page')), findsOneWidget);
        expect(find.byKey(const Key('ecran-a-porter')), findsNothing, reason: '$id est porté');
        await fin(t);
      });
    }

    testWidgets('la lecture de l\'état passe par /admin/etat : époque et retard vraiment lus du service', (t) async {
      appels.clear();
      await ouvrirEcran(t, 'mere-supervision');
      expect(appels, contains('GET /admin/etat'));
      expect(kpi(t, 'Époque'), '2');
      expect(kpi(t, 'Retard vers le relais'), '2');
      expect(kpi(t, 'Santé de la mère'), 'OK');
      await fin(t);
    });

    testWidgets('un rôle sans accès au poste mère n\'ouvre pas ces écrans', (t) async {
      await ouvrirEcran(t, 'mere-lots-tournee', role: 'caissier');
      expect(find.text('Lots de tournée (mobiles)'), findsNothing);
      expect(find.text('Lots actifs'), findsNothing);
      await fin(t);
    });

    test('l\'adaptateur rend null (« non disponible ») pour les refus, que le moteur n\'expose pas ; journal, plages et baux, lots passent par leurs routes', () async {
      appels.clear();
      final s = SourceMraClient(client());
      expect(await s.refus(), isNull);
      final p = await s.operations(filtre: const FiltreOperationsMra(appareil: 'u-1', collection: 'patients', avant: 9));
      expect(p!.operations.single.seq, 8);
      expect(p.operations.single.famille, 'A');
      expect(p.total, 1);
      expect(appels, contains('GET /admin/operations?appareil=u-1&collection=patients&avant=9'));
      final pb = await s.plagesEtBaux();
      expect(pb!.plages.single.restants, 7);
      expect(pb.baux.single.disponible, 16);
      final l = await s.lots();
      expect(l!.single.saisiesRemontees, 2);
      expect(l.single.depose, isNotNull);
    });

    test('le dépôt d\'un lot appelle POST /admin/lot et rend le nombre de fiches retenues', () async {
      appels.clear();
      final n = await SourceMraClient(client()).composerLot(uuid: 'u-2', fiches: [(collection: 'patients', id: 'p1'), (collection: 'patients', id: 'p2')]);
      expect(n, 2);
      expect(appels, ['POST /admin/lot']);
    });
  });
}
