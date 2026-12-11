import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart' show AccParametresHachage;
import 'package:sigh_poste/core/config_poste.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/core/identifiants.dart';
import 'package:sigh_poste/core/parametres_poste.dart';
import 'package:sigh_poste/core/service_installation.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/main.dart';
import 'package:sigh_poste/mere/activation.dart';
import 'package:sigh_poste/mere/client_mere.dart';
import 'package:sigh_poste/modules/auth/acc_session.dart';
import 'package:sigh_poste/modules/mere/mra_exploitation.dart';
import 'package:sigh_poste/modules/mere/mra_source.dart';
import 'package:sigh_poste/core/theme.dart';
import 'package:sigh_poste/shell/contexte_ecran.dart';
import 'package:sigh_poste/modules/mere/mrb_source.dart';
import 'package:sigh_poste/modules/mere/mrc_commun.dart';
import 'package:sigh_poste/modules/mere/mrd_reprise_poste.dart';
import 'package:sigh_poste/modules/mere/mrd_demandes_acces.dart';
import 'package:sigh_poste/shell/coque.dart';
import 'package:sigh_domaine/sigh_domaine.dart' show Droit, DroitsGestes, IdentiteClinique, MrbLigneJournal, cleEmpreinteAffichee, cleLireTexte, daEtatEnAttente, daEtatRefusee;
import 'package:sigh_poste/donnees/cle_clinique_poste.dart';
import 'package:sigh_poste/core/etat_installation.dart' show EtapeEtat;

import 'aide_polices.dart';
import 'capture_manuel_mere_donnees.dart';
import 'capture_manuel_test.dart' show anonymiser;
import 'mere_b_test.dart' as b;
import 'controle_noms_manuel_test.dart' show nomsReels, trouves;

/// CAPTURES DU CHAPITRE « POSTE MÈRE ET INSTALLATION » du manuel administrateur (docs/manuels/src/admin/ch-poste-mere.html).
///
/// Les écrans de l'installation (poste neuf, assistant « Configurations à faire avant l'utilisation », rattachement d'un fileul) et TOUS les écrans du domaine
/// « Poste mère » du manifeste sont dessinés pour de vrai (polices réelles, jeu de démonstration livré, anonymisé) ; chaque capture écrit un PNG et un JSON
/// de repères (rectangles des boutons, des clés, des infobulles) dans docs/manuels/src/admin/captures/, nommés `mere-NN-sujet`. Le champ `ecran` du JSON
/// porte l'identifiant de l'écran couvert : `capture_manuel_mere_couverture_test.dart` vérifie qu'aucun écran de l'inventaire n'est resté sans capture.
///
/// HONNÊTETÉ : ce sont des captures d'un POSTE DE DÉMONSTRATION. La mère n'y tourne pas : ses lectures (état, appareils, santé, sauvegardes, relais, SMS) sont
/// SIMULÉES par des sources de démonstration (données fictives) ; le relais est un faux. Les écrans, eux, sont ceux du logiciel.
/// Sur demande seulement : `SIGH_CAPTURES=/chemin flutter test test/capture_manuel_mere_test.dart` (sans la variable, les tests sont ignorés).
final String? _sortie = Platform.environment['SIGH_CAPTURES'];
final _donnees = DonneesNavigation.depuisDossier();
final _nomsReels = nomsReels();
const _taille = Size(1440, 900);
Size _tailleCourante = _taille;
/// Numéro de départ (une exécution partielle `--name` reprend la numérotation voulue : `SIGH_NUM_DEBUT=94` pour que la capture suivante soit la 95e).
int _numero = int.tryParse(Platform.environment['SIGH_NUM_DEBUT'] ?? '') ?? 0;

Future<void> _pomper(WidgetTester t, [int n = 6]) async {
  for (var i = 0; i < n; i++) {
    await t.pump(const Duration(milliseconds: 120));
  }
}

/// Laisse tourner les calculs asynchrones (hachage du mot de passe, fichiers).
Future<void> _attendre(WidgetTester t, [int n = 8]) async {
  for (var i = 0; i < n; i++) {
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
    await t.pump(const Duration(milliseconds: 50));
  }
  await _pomper(t, 4);
}

Future<void> _taillerFenetre(WidgetTester t, Size s) async {
  _tailleCourante = s;
  t.view.physicalSize = s;
  t.view.devicePixelRatio = 1;
}

Future<void> _toucher(WidgetTester t, Finder f, {int pompes = 6}) async {
  if (f.evaluate().isEmpty) throw TestFailure('introuvable pour le toucher : $f');
  await t.ensureVisible(f.first);
  await t.pump();
  await t.tap(f.first, warnIfMissed: false);
  await _pomper(t, pompes);
}

Finder _cle(String k) => find.byKey(Key(k));
Finder _bouton(String libelle) => find.widgetWithText(BoutonSigh, libelle);

Future<void> _saisir(WidgetTester t, String cle, String texte) async {
  final f = _cle(cle);
  if (f.evaluate().isEmpty) throw TestFailure('champ introuvable : $cle');
  await t.enterText(f, texte);
  await t.pump();
}

/// Un champ du kit (`kit:champ:<nom>`).
Future<void> _champ(WidgetTester t, String nom, String texte) async {
  final f = find.descendant(of: find.byKey(Key('kit:champ:$nom')), matching: find.byType(TextField));
  if (f.evaluate().isEmpty) throw TestFailure('champ du kit introuvable : $nom');
  await t.enterText(f.first, texte);
  await _pomper(t, 2);
}

/// Le champ « Utilisateur système » des fenêtres d'appairage (obligatoire depuis le 24/11/2026) : ouvre la liste et choisit le dernier compte proposé (« nom (rôle) »).
Future<void> _choisirUtilisateur(WidgetTester t) async {
  await _toucher(t, find.descendant(of: find.byKey(const Key('kit:champ:utilisateur')), matching: find.byType(InkWell)).first);
  final comptes = find.byWidgetPredicate((w) => w is Text && RegExp(r'^[^()]+ \([^()]+\)$').hasMatch(w.data ?? '') && !(w.data ?? '').startsWith('Nom '));
  if (comptes.evaluate().isEmpty) throw TestFailure('aucun compte proposé au champ « Utilisateur système »');
  await _toucher(t, comptes.last);
}

Future<void> _fermerModales(WidgetTester t) async {
  for (var i = 0; i < 2; i++) {
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await _pomper(t, 4);
  }
}

List<double> _rect(Rect r) => [r.left, r.top, r.width, r.height].map((v) => (v * 10).roundToDouble() / 10).toList();
bool _visible(Rect r) => r.width > 0 && r.height > 0 && r.right > 0 && r.bottom > 0 && r.left < _tailleCourante.width && r.top < _tailleCourante.height;

/// Les repères de l'écran : boutons du kit (libellé), icônes d'action, clés textuelles, infobulles, onglets.
Map<String, Object?> _reperes() {
  final boutons = <Map<String, Object?>>[];
  void ajouter(Element e, String libelle, {bool icone = false}) {
    final ro = e.renderObject;
    if (ro is! RenderBox || !ro.hasSize || !ro.attached) return;
    final r = ro.localToGlobal(Offset.zero) & ro.size;
    if (_visible(r)) boutons.add({'libelle': libelle, if (icone) 'icone': true, 'rect': _rect(r)});
  }

  for (final e in find.byType(BoutonSigh).evaluate()) {
    ajouter(e, (e.widget as BoutonSigh).libelle);
  }
  for (final e in find.byType(BoutonIcone).evaluate()) {
    ajouter(e, (e.widget as BoutonIcone).libelle, icone: true);
  }
  final cles = <String, Object?>{};
  for (final e in find.byWidgetPredicate((w) => w.key is ValueKey<String>).evaluate()) {
    final k = (e.widget.key as ValueKey<String>).value;
    if (k.startsWith('[') || cles.containsKey(k)) continue;
    final ro = e.renderObject;
    if (ro is! RenderBox || !ro.hasSize || !ro.attached) continue;
    final r = ro.localToGlobal(Offset.zero) & ro.size;
    if (_visible(r)) cles[k] = _rect(r);
  }
  final infos = <Map<String, Object?>>[];
  for (final e in find.byType(Tooltip).evaluate()) {
    final w = e.widget as Tooltip;
    final ro = e.renderObject;
    if (ro is! RenderBox || !ro.hasSize || !ro.attached || (w.message ?? '').isEmpty) continue;
    final r = ro.localToGlobal(Offset.zero) & ro.size;
    if (_visible(r)) infos.add({'message': w.message, 'rect': _rect(r)});
  }
  final onglets = <Map<String, Object?>>[];
  for (final e in find.byType(Tab).evaluate()) {
    final w = e.widget as Tab;
    final ro = e.renderObject;
    if (ro is! RenderBox || !ro.hasSize || !ro.attached) continue;
    final r = ro.localToGlobal(Offset.zero) & ro.size;
    if (_visible(r)) onglets.add({'libelle': w.text ?? '', 'rect': _rect(r)});
  }
  return {'boutons': boutons, 'cles': cles, 'infobulles': infos, 'onglets': onglets};
}

/// La capture : PNG + JSON de repères. [sujet] : `mere-NN-<sujet>` (NN croît dans l'ordre d'écriture). [ecran] : l'identifiant couvert (voir l'en-tête).
Future<void> _snap(WidgetTester t, String sujet, String ecran, {String role = 'admin'}) async {
  await t.runAsync(() => Future.delayed(const Duration(milliseconds: 200)));
  await _pomper(t, 2);
  // GARDE : aucun texte de l'écran ne porte le nom d'un agent réel.
  final textes = [
    for (final e in find.byWidgetPredicate((w) => w is RichText).evaluate()) (e.widget as RichText).text.toPlainText(),
    for (final e in find.byType(EditableText).evaluate()) (e.widget as EditableText).controller.text,
  ].join('\n');
  final reels = trouves(textes, _nomsReels);
  expect(reels, isEmpty, reason: '$sujet : nom(s) d’agent réel à l’écran : ${reels.join(', ')}');
  _numero++;
  final nom = 'mere-${_numero.toString().padLeft(2, '0')}-$sujet';
  final reperes = _reperes();
  await t.runAsync(() async {
    final RenderRepaintBoundary b = t.renderObject(find.byKey(const Key('cap-mere')));
    final ui.Image img = await b.toImage(pixelRatio: 1.25);
    final d = await img.toByteData(format: ui.ImageByteFormat.png);
    Directory(_sortie!).createSync(recursive: true);
    File('$_sortie/$nom.png').writeAsBytesSync(d!.buffer.asUint8List());
    File('$_sortie/$nom.json').writeAsStringSync(const JsonEncoder.withIndent(' ').convert({
      'nom': nom,
      'ecran': ecran,
      'role': role,
      'taille': [_tailleCourante.width, _tailleCourante.height],
      'echelle': 1.25,
      ...reperes,
    }));
  });
}

/// Monte le poste (mode [mode]) sur le magasin donné.
Future<void> _monter(WidgetTester t, {required String? ecran, required Magasin magasin, ModePoste mode = ModePoste.mere, String role = 'admin', ClientMere? client, SessionPoste? session}) async {
  await t.pumpWidget(RepaintBoundary(
      key: const Key('cap-mere'),
      child: SighPoste(
          key: UniqueKey(),
          donnees: _donnees,
          config: ConfigPoste(mode: mode, role: role, nomPoste: 'Poste principal'),
          client: client,
          ecranInitial: ecran,
          magasin: magasin,
          session: session,
          horloge: () => maintenantDemo)));
  await _pomper(t, 6);
}

Future<void> _fin(WidgetTester t) async {
  mrbSourceInjectee = null;
  sourceRepriseInjectee = null;
  Mrc.fabrique = null;
  FournisseurMra.parDefaut = null;
  await t.pumpWidget(const SizedBox());
  await t.pump(const Duration(seconds: 20));
  ToastsSigh.viderPourTests();
}

/// Le service de synchronisation de la mère, SIMULÉ : il démarre sans rien lancer.
class _ServiceFaux implements ServiceMere {
  bool _marche = false;
  @override
  bool get enMarche => _marche;
  @override
  Future<void> demarrer({String? relais, String? secretRelais}) async => _marche = true;
  @override
  Future<void> arreter() async => _marche = false;
}

/// Le relais, SIMULÉ : joignable sauf si son adresse contient « hors-ligne » ; il n'accepte que le secret de démonstration. Les REFUS sont ceux du vrai client
/// (mêmes mots), et les contrôles de l'adresse, du secret et de la clé de clinique sont ceux de la vraie activation ([ActivationMere]).
class _RelaisFaux implements RelaisMere {
  _RelaisFaux(this.relais, this.secret);
  final String relais, secret;
  @override
  Future<void> activer({required String uuid, required String etiquette, required bool remplacer, String? confirmation}) async {
    if (relais.contains('hors-ligne')) {
      throw ActivationRefusee('relais_injoignable', 'Le relais n’a pas répondu : l’activation exige de le joindre (une seule mère par clinique). SocketException: échec de la connexion');
    }
    if (secret != secretMereDemo) throw ActivationRefusee('secret_invalide', 'Le secret de la mère est refusé par le relais.');
  }

  @override
  Future<void> desactiver(String uuid) async {}
}

/// Un poste NEUF (aucun compte, assistant attaché) : premier lancement. Rend le magasin, le stockage des réglages et l'activation (service et relais simulés).
Future<(Magasin, StockageMemoire, ActivationMere)> _posteNeuf(WidgetTester t) async {
  const noms = ['audit', 'utilisateurs', 'rbac', 'tentativesConnexion', 'personnel', 'soignants', 'rolesBase', 'support'];
  final m = anonymiser(Magasin.depuisDossier(noms, 'assets/donnees/jeu'), noms);
  const parametres = ParametresPoste(uuidPoste: '0192f4a7-6b3e-7c10-9d58-2a4e1b7f8c03');
  final stockage = StockageMemoire(parametres);
  await t.runAsync(() => ServiceInstallation.de(m).attacher(stockage, parametres));
  final activation = ActivationMere(stockage: stockage, service: _ServiceFaux(), relaisPour: (relais, secret) => _RelaisFaux(relais, secret));
  return (m, stockage, activation);
}

/// Un écran du domaine « Poste mère » sur le poste mère de démonstration : les lectures du service sont simulées (client HTTP simulé pour la console du lot a,
/// sources de démonstration pour les lots b et c). [source] : une source de la console (lot a) qui porte les lectures que le moteur n'expose pas encore.
Future<void> _monterMere(WidgetTester t, String ecran, {Size taille = _taille, String role = 'admin', Magasin? magasin, MereDemoB? b, SourceMraSimulee? source}) async {
  await _taillerFenetre(t, taille);
  mrbSourceInjectee = b ?? MereDemoB();
  mrbIntervalle = const Duration(hours: 1);
  Mrc.fabrique = (_) => MereDemoC();
  sourceRepriseInjectee = RepriseDemo();
  FournisseurMra.parDefaut = source;
  await _monter(t, ecran: ecran, magasin: magasin ?? await jeuDemo(t), client: source == null ? clientDemo() : null, role: role);
}

/// Un écran de la console (lot a) dessiné SEUL, sur une source de démonstration (sans coque ni ruban).
Future<void> _monterBrut(WidgetTester t, String ecranId, Widget ecran, {required Size taille, required Magasin magasin}) async {
  await _taillerFenetre(t, taille);
  await t.pumpWidget(RepaintBoundary(
      key: const Key('cap-mere'),
      child: MaterialApp(
          theme: ThemeSigh.clair(),
          debugShowCheckedModeBanner: false,
          home: Scaffold(
              backgroundColor: const Color(0xFFF8FAFC),
              body: ContexteEcran(
                  ecranId: ecranId,
                  role: 'admin',
                  droit: const Droit(voir: true, editer: true, annuler: true),
                  magasin: magasin,
                  utilisateur: 'Administrateur système',
                  aller: (_) {},
                  horloge: () => maintenantDemo,
                  child: SingleChildScrollView(padding: const EdgeInsets.all(20), child: ecran))))));
  await _pomper(t, 8);
}

void main() {
  setUpAll(() async {
    await chargerPolices();
    // La famille « monospace » (code d'appairage, empreintes, chemins) n'existe pas dans le banc d'essai : sans police, elle se dessine en carrés pleins.
    for (final famille in ['monospace', 'Consolas']) {
      final monospace = FontLoader(famille);
      for (final f in ['Regular', 'Bold']) {
        monospace.addFont(Future.value(ByteData.view(File('assets/polices/pdf/LiberationMono-$f.ttf').readAsBytesSync().buffer)));
      }
      await monospace.load();
    }
    ServiceIdentifiants.parametres = AccParametresHachage.tests;
  });
  setUp(() => CoquePoste.panneauOuvertAuDemarrage = false);
  tearDown(ToastsSigh.viderPourTests);

  void scenario(String nom, Future<void> Function(WidgetTester t) corps) {
    testWidgets('capture mère : $nom', skip: _sortie == null, (t) async {
      addTearDown(t.view.resetPhysicalSize);
      await _taillerFenetre(t, _taille);
      await corps(t);
      await _fin(t);
    });
  }

  // =========================================================================================================================================================
  // 1. INSTALLATION : poste neuf, premier administrateur, code de secours, assistant « Configurations à faire avant l'utilisation », activation de la mère.
  // =========================================================================================================================================================
  scenario('installation : poste neuf, administrateur, code de secours, assistant, activation de la mère', (t) async {
    final (m, _, act) = await _posteNeuf(t);
    final service = ServiceInstallation.de(m);
    service.activerMere = ({required relais, required secretMere, required cleClinique, nomPoste, remplacer = false, confirmation}) async {
      await act.activer(relais: relais, secretMere: secretMere, cleClinique: cleClinique, nomPoste: nomPoste);
    };
    final session = SessionPoste(exigeConnexion: true, horloge: () => maintenantDemo);
    await _taillerFenetre(t, const Size(1440, 900));
    await _monter(t, ecran: null, magasin: m, mode: ModePoste.fileul, session: session);
    await _snap(t, 'installation-accueil', 'ins-accueil');

    await _toucher(t, _cle('ins:premiere'));
    await _snap(t, 'premiere-vide', 'ins-premiere');
    await _saisir(t, 'ins:nom', 'ZINSOU Estelle');
    await _saisir(t, 'ins:identifiant', 'e.zinsou');
    await _saisir(t, 'ins:motdepasse', 'Clinique#Parakou26');
    await _saisir(t, 'ins:confirmation', 'Autre#Chose2026');
    await _taillerFenetre(t, const Size(1440, 1000));
    await _snap(t, 'premiere-remplie', 'ins-premiere');
    await _toucher(t, _cle('ins:creer'));
    await _attendre(t);
    await _snap(t, 'premiere-refus-confirmation', 'ins-premiere');
    await _saisir(t, 'ins:motdepasse', 'court');
    await _saisir(t, 'ins:confirmation', 'court');
    await _toucher(t, _cle('ins:creer'));
    await _attendre(t);
    await _snap(t, 'premiere-refus-mot-de-passe', 'ins-premiere');
    await _saisir(t, 'ins:motdepasse', 'Clinique#Parakou26');
    await _saisir(t, 'ins:confirmation', 'Clinique#Parakou26');
    await _toucher(t, _cle('ins:creer'));
    await _attendre(t);
    await _snap(t, 'code-secours', 'ins-code-secours');
    await _toucher(t, _cle('ins:range'));
    await _snap(t, 'code-secours-range', 'ins-code-secours');
    await _toucher(t, _cle('ins:suite'));
    for (var i = 0; i < 4; i++) {
      await t.pump(const Duration(milliseconds: 200));
    }

    // L'assistant s'ouvre tout seul sur le tableau de bord de l'administrateur.
    await _taillerFenetre(t, const Size(1440, 1100));
    await _snap(t, 'assistant-vide', 'ins-assistant');
    await _toucher(t, _cle('ins:activer'));
    await _snap(t, 'activation-vide', 'ins-activation');
    await _champ(t, 'relais', adresseRelaisDemo);
    await _champ(t, 'secret', secretMereDemo);
    await _champ(t, 'cle', 'Cle-de-la-clinique-2026');
    await _champ(t, 'nom', 'Poste principal, bureau de la Direction');
    await _snap(t, 'activation-remplie', 'ins-activation');
    // Relais injoignable : le refus est nommé et le report est proposé.
    await _champ(t, 'relais', 'relais-hors-ligne.exemple.bj');
    await _toucher(t, _cle('ins:activer-valider'));
    await _attendre(t, 4);
    await _snap(t, 'activation-relais-injoignable', 'ins-activation');
    // Secret refusé par le relais.
    await _champ(t, 'relais', adresseRelaisDemo);
    await _champ(t, 'secret', 'un-autre-secret-qui-nest-pas-le-bon-0123');
    await _toucher(t, _cle('ins:activer-valider'));
    await _attendre(t, 4);
    await _snap(t, 'activation-secret-refuse', 'ins-activation');
    // Clé de clinique trop courte.
    await _champ(t, 'secret', secretMereDemo);
    await _champ(t, 'cle', 'trop-court');
    await _toucher(t, _cle('ins:activer-valider'));
    await _attendre(t, 4);
    await _snap(t, 'activation-cle-trop-courte', 'ins-activation');
    // Adresse qui n'en est pas une.
    await _champ(t, 'cle', 'Cle-de-la-clinique-2026');
    await _champ(t, 'relais', 'pas-une-adresse');
    await _toucher(t, _cle('ins:activer-valider'));
    await _attendre(t, 4);
    await _snap(t, 'activation-adresse-invalide', 'ins-activation');
    // Relais injoignable de nouveau : on REPORTE.
    await _champ(t, 'relais', 'relais-hors-ligne.exemple.bj');
    await _toucher(t, _cle('ins:activer-valider'));
    await _attendre(t, 4);
    await _toucher(t, _cle('ins:reporter'));
    await _attendre(t, 4);
    await _snap(t, 'assistant-mere-reportee', 'ins-assistant');
    // Le relais est de nouveau joignable : « Activer maintenant ».
    await _toucher(t, _cle('ins:activer'));
    await _champ(t, 'relais', adresseRelaisDemo);
    await _champ(t, 'secret', secretMereDemo);
    await _champ(t, 'cle', 'Cle-de-la-clinique-2026');
    await _toucher(t, _cle('ins:activer-valider'));
    await _attendre(t, 6);
    await _snap(t, 'assistant-mere-faite', 'ins-assistant');
  });

  // =========================================================================================================================================================
  // 2. L'ASSISTANT SUR LE POSTE MÈRE : configurer la clinique, créer les comptes, appairer, clore.
  // =========================================================================================================================================================
  scenario('assistant sur le poste mère : configurations, comptes, appairages, clôture', (t) async {
    final (m, _, _) = await _posteNeuf(t);
    final service = ServiceInstallation.de(m);
    await t.runAsync(() async {
      await service.creerPremierAdministrateur(
          identifiant: 'e.zinsou', nom: 'ZINSOU Estelle', motDePasse: 'Clinique#Parakou26', confirmation: 'Clinique#Parakou26', maintenant: maintenantDemo.subtract(const Duration(days: 2)));
      await service.marquer('mere', EtapeEtat.faite);
    });
    // Comme sur la mère réelle (main.dart), la console sait compter les appareils appairés : aucun, pour l'instant.
    var appaires = 0;
    service.compterAppareils = () async => appaires;
    await _taillerFenetre(t, const Size(1440, 1100));
    mrbSourceInjectee = MereDemoB();
    await _monter(t, ecran: 'hub-mere', magasin: m, client: clientDemo());
    await _toucher(t, _cle('barre-installation'));
    await _snap(t, 'assistant-etape-2', 'ins-assistant');
    // Quelques écrans de configuration regardés sans rien y changer.
    await t.runAsync(() async {
      for (final id in ['cfg-entetes', 'cfg-modules', 'cfg-natures-facture']) {
        await service.verifierConfiguration(id);
      }
    });
    await _pomper(t, 8);
    await _snap(t, 'assistant-configurations-en-cours', 'ins-assistant');
    // Les deux écrans qui se VALIDENT, puis les autres : l'étape 2 se termine toute seule.
    for (final nom in ['identiteLegale', 'obligationsFiscales']) {
      if (m.collection(nom).actives.isEmpty) m.collection(nom).inserer({'valideLe': '2026-11-06', 'validePar': 'Direction'}, prefixe: nom == 'identiteLegale' ? 'IDL' : 'OBF');
      for (final f in m.collection(nom).actives) {
        m.collection(nom).mettreAJour(f['id'], {'valideLe': '2026-11-06', 'validePar': 'Direction'}, journaliser: false);
      }
    }
    await t.runAsync(() async {
      for (final id in ['cfg-tarifs', 'mecef-config', 'm14-roles']) {
        await service.verifierConfiguration(id);
      }
    });
    await _pomper(t, 8);
    await _snap(t, 'assistant-configurations-faites', 'ins-assistant');
    // Un second administrateur, puis un appareil appairé : il ne reste que la clôture. La fenêtre est fermée pendant que les comptes changent, puis rouverte.
    await _toucher(t, _cle('ins:modale-fermer'));
    m.collection('utilisateurs').inserer({'id': 'USR900', 'statut': 'actif', 'identifiant': 's.admin2', 'nomComplet': 'Second Administrateur Démo', 'role': 'admin'});
    await t.runAsync(() => ServiceIdentifiants.de(m).definir('USR900', 'Clinique#Parakou27', par: 'e.zinsou', doitChanger: false, maintenant: maintenantDemo));
    appaires = 4;
    await t.runAsync(() => service.detecter());
    await _pomper(t, 8);
    await _toucher(t, _cle('barre-installation'));
    // Le bloc « Validation » de l'étape 2 allonge la fenêtre : les étapes 3 et 4 et « Clore l'assistant » sont amenées à l'écran avant la capture.
    if (find.byKey(const Key('ins:cloturer')).evaluate().isNotEmpty) {
      await t.ensureVisible(find.byKey(const Key('ins:cloturer')));
      await _pomper(t, 4);
    }
    await _snap(t, 'assistant-pret-a-clore', 'ins-assistant');
    await _toucher(t, _cle('ins:cloturer'));
    await _pomper(t, 8);
    await _snap(t, 'assistant-clos', 'ins-assistant');
    await _fermerModales(t);
  });

  // Les huit écrans de l'étape « Configurer la clinique » (le détail de chacun est au chapitre de la configuration clinique) et la gestion des comptes.
  scenario('écrans de l’assistant : configuration de la clinique et comptes', (t) async {
    final cfg = <(String, String, double)>[
      ('cfg-entetes', 'config-entete', 1300),
      ('cfg-fiscalite', 'config-fiscalite', 1700),
      ('cfg-modules', 'config-modules', 1200),
      ('cfg-tarifs', 'config-tarifs', 1100),
      ('cfg-natures-facture', 'config-natures-facture', 1000),
      ('cfg-comptabilite', 'config-comptabilite', 1700),
      ('mecef-config', 'config-mecef', 1800),
      ('m14-roles', 'config-roles', 1100),
      ('m14-utilisateurs', 'comptes-liste', 1000),
    ];
    for (final (ecran, sujet, hauteur) in cfg) {
      await _monterMere(t, ecran, taille: Size(1440, hauteur));
      await _snap(t, sujet, ecran);
      if (ecran == 'm14-utilisateurs') {
        await _toucher(t, _bouton('Nouveau'));
        await _snap(t, 'comptes-nouveau', ecran);
      }
    }
  });

  // =========================================================================================================================================================
  // 3. REJOINDRE UNE CLINIQUE (poste fileul neuf) : adresse et code, refus nommés, reprise d'un poste, attente de la configuration.
  // =========================================================================================================================================================
  scenario('rejoindre une clinique : code d’appairage, refus nommés, reprise, attente', (t) async {
    final (m, _, _) = await _posteNeuf(t);
    final service = ServiceInstallation.de(m);
    service.rattacherMoteur = ({required adresse, required code}) async {
      if (code == 'EXPIRE23') throw StateError('code_expire — Ce code a expiré.');
      if (code == 'DEJAUTI2') throw StateError('code_utilise');
      if (code == 'INCONNU1') throw StateError('code_inconnu');
      if (code == 'INTROUV1') throw StateError('appareil_inconnu — Le poste à reprendre est inconnu de la mère (ou n’est pas un fileul).');
      if (code == 'DEJAREP1') throw StateError('deja_repris — Ce poste a déjà été repris par un autre poste.');
      if (adresse.contains('eteinte')) throw const SocketException('connexion refusée');
      if (code == 'REPRISE1') return {'de': '5a1e9d03-c2f7-4b6e-a8d4-39f0b7c15e62', 'plages': 2, 'baux': 1};
      return null;
    };
    final session = SessionPoste(exigeConnexion: true, horloge: () => maintenantDemo);
    await _taillerFenetre(t, const Size(1440, 900));
    await _monter(t, ecran: 'index', magasin: m, mode: ModePoste.fileul, session: session);
    await _toucher(t, _cle('ins:rejoindre'));
    await _snap(t, 'rejoindre-vide', 'ins-rejoindre');
    await _saisir(t, 'rej:adresse', 'http://192.168.1.10:9000');
    await _saisir(t, 'rej:code', 'K7M2Q9XP');
    await _snap(t, 'rejoindre-rempli', 'ins-rejoindre');
    Future<void> essayer(String sujet, String adresse, String code) async {
      await _saisir(t, 'rej:adresse', adresse);
      await _saisir(t, 'rej:code', code);
      await _toucher(t, _cle('rej:valider'));
      await _attendre(t, 4);
      await _snap(t, sujet, 'ins-rejoindre');
    }

    await essayer('rejoindre-refus-adresse', 'ma-clinique', 'K7M2Q9XP');
    await essayer('rejoindre-refus-code-expire', 'http://192.168.1.10:9000', 'expire23');
    await essayer('rejoindre-refus-code-deja-servi', 'http://192.168.1.10:9000', 'DEJAUTI2');
    await essayer('rejoindre-refus-code-inconnu', 'http://192.168.1.10:9000', 'INCONNU1');
    await essayer('rejoindre-refus-mere-eteinte', 'http://eteinte:9000', 'K7M2Q9XP');
    await essayer('rejoindre-refus-reprise-inconnue', 'http://192.168.1.10:9000', 'INTROUV1');
    await essayer('rejoindre-refus-reprise-deja-faite', 'http://192.168.1.10:9000', 'DEJAREP1');
    await essayer('rejoindre-code-reprise', 'http://192.168.1.10:9000', 'REPRISE1');
    // Rattaché : l'écran attend la configuration de la mère (puis le dit après une vingtaine de demi-secondes).
    await _snap(t, 'rejoindre-attente-reprise-faite', 'ins-reception');
    for (var i = 0; i < 24; i++) {
      await t.pump(const Duration(milliseconds: 500));
    }
    await _snap(t, 'rejoindre-attente-longue', 'ins-reception');
    // La mère diffuse ses comptes : « Poste rattaché ».
    await t.runAsync(() => ServiceIdentifiants.de(m).definir('USR001', 'Clinique#Parakou26', par: 'mère', doitChanger: false, maintenant: maintenantDemo));
    await t.pump(const Duration(milliseconds: 600));
    await t.pump(const Duration(milliseconds: 600));
    await _snap(t, 'rejoindre-poste-rattache', 'ins-reception');
    await _toucher(t, _cle('ins:vers-connexion'));
    await _snap(t, 'connexion-apres-rattachement', 'index');
  });

  // Rejoindre sans reprise : l'écran d'attente d'un rattachement ordinaire.
  scenario('rejoindre : rattachement ordinaire', (t) async {
    final (m, _, _) = await _posteNeuf(t);
    final service = ServiceInstallation.de(m);
    service.rattacherMoteur = ({required adresse, required code}) async => null;
    final session = SessionPoste(exigeConnexion: true, horloge: () => maintenantDemo);
    await _taillerFenetre(t, const Size(1440, 900));
    await _monter(t, ecran: 'index', magasin: m, mode: ModePoste.fileul, session: session);
    await _toucher(t, _cle('ins:rejoindre'));
    await _saisir(t, 'rej:adresse', 'http://192.168.1.10:9000');
    await _saisir(t, 'rej:code', 'K7M2Q9XP');
    await _toucher(t, _cle('rej:valider'));
    await _attendre(t, 4);
    await _snap(t, 'rejoindre-attente-ordinaire', 'ins-reception');
  });

  // =========================================================================================================================================================
  // 4. CONNEXION, MOT DE PASSE ADMINISTRATEUR PERDU, ÉCRAN VERROUILLÉ.
  // =========================================================================================================================================================
  scenario('connexion, code de secours', (t) async {
    final (m, _, _) = await _posteNeuf(t);
    final service = ServiceInstallation.de(m);
    late String code;
    await t.runAsync(() async {
      final r = await service.creerPremierAdministrateur(
          identifiant: 'e.zinsou', nom: 'ZINSOU Estelle', motDePasse: 'Clinique#Parakou26', confirmation: 'Clinique#Parakou26', maintenant: maintenantDemo.subtract(const Duration(days: 2)));
      code = r.codeSecours!;
    });
    final session = SessionPoste(exigeConnexion: true, horloge: () => maintenantDemo);
    await _taillerFenetre(t, const Size(1440, 900));
    await _monter(t, ecran: 'index', magasin: m, mode: ModePoste.fileul, session: session);
    await _snap(t, 'connexion', 'index');
    await _saisir(t, 'acces:identifiant', 'e.zinsou');
    await _saisir(t, 'acces:motdepasse', 'pas-le-bon-mot-de-passe');
    await _toucher(t, _bouton('Se connecter'));
    await _attendre(t);
    await _snap(t, 'connexion-refus', 'index');
    await _toucher(t, find.text('J’ai perdu mon mot de passe administrateur'));
    await _snap(t, 'secours-vide', 'auth-secours');
    await _taillerFenetre(t, const Size(1440, 1000));
    await _saisir(t, 'sec:identifiant', 'e.zinsou');
    await _saisir(t, 'sec:code', 'AAAAA-BBBBB-CCCCC-DDDDD-EEEEE');
    await _saisir(t, 'sec:motdepasse', 'Nouveau#Mot2Passe9');
    await _saisir(t, 'sec:confirmation', 'Nouveau#Mot2Passe9');
    await _toucher(t, _cle('sec:valider'));
    await _attendre(t);
    await _snap(t, 'secours-refus-code', 'auth-secours');
    await _saisir(t, 'sec:code', code);
    await _toucher(t, _cle('sec:valider'));
    await _attendre(t);
    await _snap(t, 'secours-nouveau-code', 'auth-secours');
  });

  scenario('écran verrouillé', (t) async {
    await _taillerFenetre(t, const Size(1440, 900));
    await _monter(t, ecran: 'auth-lock', magasin: await jeuDemo(t), mode: ModePoste.fileul, session: SessionPoste(exigeConnexion: true, horloge: () => maintenantDemo));
    await _snap(t, 'ecran-verrouille', 'auth-lock');
  });

  // =========================================================================================================================================================
  // 5. LE DOMAINE « POSTE MÈRE » : le ruban, puis chaque écran, rangée par rangée.
  // =========================================================================================================================================================
  scenario('ruban et page d’accueil du domaine Poste mère', (t) async {
    await _monterMere(t, 'hub-mere');
    await _snap(t, 'hub-exploitation', 'hub-mere');
    await _toucher(t, _cle('domaine-Poste mère'));
    await _snap(t, 'ruban-poste-mere', 'ruban-poste-mere');
  });

  // --- Rangée « Exploitation de la synchronisation ».
  scenario('supervision', (t) async {
    await _monterMere(t, 'mere-supervision', taille: const Size(1440, 1000));
    await _snap(t, 'supervision', 'mere-supervision');
    await _toucher(t, _bouton('Sauvegarder maintenant'));
    await _snap(t, 'supervision-sauvegarde-faite', 'mere-supervision');
  });

  scenario('appareils et appairage', (t) async {
    await _monterMere(t, 'mere-appareils', taille: const Size(1440, 1000));
    await _snap(t, 'appareils', 'mere-appareils');
    await _toucher(t, _bouton('Appairer un poste'));
    await _snap(t, 'appairer-poste-vide', 'mere-appareils');
    await _champ(t, 'etiquette', 'Salle de soins');
    await _choisirUtilisateur(t);
    await _snap(t, 'appairer-poste-rempli', 'mere-appareils');
    await _toucher(t, _bouton('Générer le code'));
    await _attendre(t, 4);
    await _snap(t, 'appairer-poste-code', 'mere-appareils');
    await _fermerModales(t);
    await _toucher(t, _bouton('Appairer un mobile'));
    await _snap(t, 'appairer-mobile-vide', 'mere-appareils');
    await _champ(t, 'etiquette', 'Téléphone du bloc');
    await _choisirUtilisateur(t);
    await _snap(t, 'appairer-mobile-rempli', 'mere-appareils');
    await _toucher(t, _bouton('Générer le code'));
    await _attendre(t, 4);
    await _snap(t, 'appairer-mobile-code', 'mere-appareils');
    await _fermerModales(t);
    await _toucher(t, _bouton('Révoquer'));
    await _snap(t, 'revoquer-confirmer', 'mere-appareils');
    await _fermerModales(t);
    await _toucher(t, _bouton('Renvoyer vers tous'));
    await _snap(t, 'renvoyer-confirmer', 'mere-appareils');
  });

  scenario('reprise d’un poste', (t) async {
    await _monterMere(t, 'mere-reprise-poste', taille: const Size(1440, 1150));
    await _snap(t, 'reprise-liste', 'mere-reprise-poste');
    await _toucher(t, _bouton('Générer un code de reprise'));
    await _snap(t, 'reprise-nom-du-poste-neuf', 'mere-reprise-poste');
    await _toucher(t, _cle('rep:confirmer'));
    await _attendre(t, 4);
    await _snap(t, 'reprise-code', 'mere-reprise-poste');
    await _toucher(t, _cle('rep:fermer'));
    await _attendre(t, 4);
    await _snap(t, 'reprise-emis', 'mere-reprise-poste');
  });

  scenario('conflits et doublons', (t) async {
    await _monterMere(t, 'mere-conflits', taille: const Size(1440, 1000));
    await _snap(t, 'conflits', 'mere-conflits');
  });

  // Les quatre lectures que le moteur n'expose pas encore : la capture « réelle » dit « non disponible » ; la capture « exemple » (SOURCE SIMULÉE) montre la
  // mise en page des lignes quand la mère les fournira. L'écran est alors dessiné seul, sur une source de démonstration.
  for (final (ecran, sujet, hauteur, construire) in <(String, String, double, Widget Function(SourceMra))>[
    ('mere-a-traiter', 'a-traiter', 1000.0, (s) => EcranMraATraiter(source: s)),
    ('mere-journal-operations', 'journal-operations', 1000.0, (s) => EcranMraJournalOperations(source: s)),
    ('mere-plages-baux', 'plages-baux', 1100.0, (s) => EcranMraPlagesBaux(source: s)),
    ('mere-lots-tournee', 'lots-tournee', 1000.0, (s) => EcranMraLotsTournee(source: s)),
  ]) {
    scenario(sujet, (t) async {
      await _monterMere(t, ecran, taille: Size(1440, hauteur));
      await _snap(t, '$sujet-non-disponible', ecran);
      await _monterBrut(t, ecran, construire(SourceMraSimulee()), taille: Size(1440, hauteur), magasin: await jeuDemo(t));
      await _snap(t, '$sujet-exemple-source-simulee', ecran);
      if (ecran == 'mere-lots-tournee') {
        await _toucher(t, _bouton('Composer un lot'));
        await _snap(t, 'lots-tournee-composer', ecran);
      }
    });
  }

  // --- Rangée « Sécurité et continuité ».
  scenario('journal technique', (t) async {
    await _monterMere(t, 'mere-journal-technique', taille: const Size(1440, 1000));
    await _snap(t, 'journal-technique', 'mere-journal-technique');
  });

  scenario('sauvegardes et restauration', (t) async {
    await _monterMere(t, 'mere-sauvegardes', taille: const Size(1440, 1100));
    await _snap(t, 'sauvegardes', 'mere-sauvegardes');
    await _toucher(t, _bouton('Sauvegarder maintenant'));
    await _snap(t, 'sauvegardes-faite', 'mere-sauvegardes');
    await _toucher(t, _bouton('Vérifier la dernière'));
    await _snap(t, 'sauvegardes-verifiee', 'mere-sauvegardes');
    await _toucher(t, find.text('Restaurer'));
    await _snap(t, 'sauvegardes-restaurer', 'mere-sauvegardes');
    await _toucher(t, find.text('Remplacer la mère'));
    await _snap(t, 'sauvegardes-remplacer-la-mere', 'mere-sauvegardes');
  });

  scenario('clé de la clinique', (t) async {
    await _monterMere(t, 'mere-cle-clinique', taille: const Size(1440, 1100));
    await _snap(t, 'cle-clinique', 'mere-cle-clinique');
    await _toucher(t, _bouton('Faire tourner la clé'));
    await _snap(t, 'cle-faire-tourner-confirmer', 'mere-cle-clinique');
    await _fermerModales(t);
    await _toucher(t, _bouton('Afficher le QR d’appairage mobile'));
    await _snap(t, 'cle-qr-mobile-affectation', 'mere-cle-clinique');
    await _champ(t, 'etiquette', 'Téléphone du bloc');
    await _toucher(t, _bouton('Générer le QR'));
    await _attendre(t, 4);
    await _snap(t, 'cle-qr-mobile', 'mere-cle-clinique');
  });

  scenario('restaurer la clé de la clinique', (t) async {
    final dossier = Directory('${Directory.systemTemp.path}/sigh-cap-cle')..createSync(recursive: true);
    addTearDown(() {
      if (dossier.existsSync()) dossier.deleteSync(recursive: true);
    });
    final m = await jeuDemo(t);
    ServiceCleClinique(magasin: m, dossierDonnees: dossier.path, peut: (g) => DroitsGestes(fiches: m.collection('rbac').actives).peut('admin', g)).installer();
    await _monterMere(t, 'mere-cle-restauration', taille: const Size(1440, 1100), magasin: m);
    await _snap(t, 'cle-restauration', 'mere-cle-restauration');
    // Une clé d'exemple (64 caractères hexadécimaux) et l'empreinte notée sur le scellé.
    final cle = List.generate(32, (i) => ((i * 29 + 7) % 256).toRadixString(16).padLeft(2, '0')).join();
    final empreinte = cleEmpreinteAffichee(cleLireTexte(cle)!);
    await _saisir(t, 'cle:texte', cle);
    await _saisir(t, 'cle:empreinte', 'deadbeef');
    await _snap(t, 'cle-restauration-remplie', 'mere-cle-restauration');
    await _toucher(t, _cle('cle:restaurer'));
    await _attendre(t, 6);
    await _snap(t, 'cle-restauration-refus-empreinte', 'mere-cle-restauration');
    await _saisir(t, 'cle:empreinte', empreinte);
    await _toucher(t, _cle('cle:restaurer'));
    await _attendre(t, 6);
    await _snap(t, 'cle-restauration-acceptee', 'mere-cle-restauration');
  });

  scenario('intégrité et altérations', (t) async {
    final faux = MereDemoB();
    faux.etatV = b.unEtat(bloques: ['7c41d9e2-08fb-4a35-b6c7-52e1a09d3f74'], appareils: faux.etatV.appareils);
    faux.journalV = [
      MrbLigneJournal(quand: maintenantDemo.subtract(const Duration(hours: 4)).millisecondsSinceEpoch, niveau: 'alerte', source: 'integrite', message: 'Poste « Laboratoire » bloqué : la chaîne de ses opérations ne se raccorde pas (rang 1190).'),
      ...faux.journalV,
    ];
    await _monterMere(t, 'mere-integrite', taille: const Size(1440, 1000), b: faux);
    await _snap(t, 'integrite', 'mere-integrite');
  });

  scenario('réinitialisation de production', (t) async {
    await _monterMere(t, 'mere-reinit', taille: const Size(1440, 1100));
    await _snap(t, 'reinit', 'mere-reinit');
    await _toucher(t, find.byWidgetPredicate((w) => w is BoutonSigh && w.libelle.startsWith('Ouvrir la fenêtre')));
    await _attendre(t, 4);
    await _taillerFenetre(t, const Size(1440, 1500));
    await _snap(t, 'reinit-fenetre-ouverte', 'mere-reinit');
    await _saisir(t, 'mrb:confirmation', IdentiteClinique.confirmationReinit);
    await _saisir(t, 'mrb:second-profil', 'Direction');
    await _saisir(t, 'mrb:motif', 'Mise en production de la clinique');
    await _snap(t, 'reinit-remplie', 'mere-reinit');
    await _toucher(t, _bouton('Archiver le jeu de démonstration'));
    await _snap(t, 'reinit-confirmer', 'mere-reinit');
  });

  // --- Rangée « Liaison avec le relais ».
  scenario('relais en ligne', (t) async {
    await _monterMere(t, 'mere-relais', taille: const Size(1440, 1000));
    await _snap(t, 'relais', 'mere-relais');
    await _toucher(t, _bouton('Tester la liaison'));
    await _snap(t, 'relais-test', 'mere-relais');
    await _toucher(t, _bouton('Faire tourner le secret de la mère'));
    await _snap(t, 'relais-secret-confirmer', 'mere-relais');
  });

  scenario('indicateurs publiés', (t) async {
    await _monterMere(t, 'mere-indicateurs', taille: const Size(1440, 1300));
    await _snap(t, 'indicateurs', 'mere-indicateurs');
  });

  scenario('passerelle SMS', (t) async {
    await _monterMere(t, 'mere-sms-passerelle', taille: const Size(1440, 1750));
    await _snap(t, 'sms-passerelle', 'mere-sms-passerelle');
  });

  scenario('journal des envois SMS', (t) async {
    await _monterMere(t, 'mere-sms-journal', taille: const Size(1440, 1000));
    await _snap(t, 'sms-journal', 'mere-sms-journal');
    await _toucher(t, _cle('sms:composer'));
    await _snap(t, 'sms-composer', 'mere-sms-journal');
  });

  // --- Rangée « Plateforme locale ».
  scenario('service et démarrage', (t) async {
    await _monterMere(t, 'mere-service', taille: const Size(1440, 1000));
    await _snap(t, 'service', 'mere-service');
    await _toucher(t, _bouton('Arrêter proprement'));
    await _snap(t, 'service-arreter-confirmer', 'mere-service');
    await _toucher(t, _bouton('Arrêter proprement').last);
    await _attendre(t, 4);
    await _snap(t, 'service-arrete', 'mere-service');
    await _toucher(t, _bouton('Désactiver le mode mère'));
    await _snap(t, 'service-desactiver', 'mere-service');
  });

  scenario('base de données locale', (t) async {
    await _monterMere(t, 'mere-base', taille: const Size(1440, 1000));
    await _snap(t, 'base', 'mere-base');
  });

  scenario('réseau local', (t) async {
    await _monterMere(t, 'mere-reseau', taille: const Size(1440, 1300));
    await _snap(t, 'reseau', 'mere-reseau');
    await _toucher(t, _bouton('Tester depuis cette machine'));
    await _snap(t, 'reseau-test', 'mere-reseau');
  });

  scenario('planificateur', (t) async {
    await _monterMere(t, 'mere-planificateur', taille: const Size(1440, 1300));
    await _snap(t, 'planificateur', 'mere-planificateur');
  });

  scenario('notifications serveur', (t) async {
    await _monterMere(t, 'mere-notifications', taille: const Size(1440, 1000));
    await _snap(t, 'notifications', 'mere-notifications');
  });

  // --- Rangée « Cycle de vie ».
  scenario('assistant de première mise en service', (t) async {
    await _monterMere(t, 'mere-mise-en-service', taille: const Size(1440, 1100));
    await _snap(t, 'mise-en-service', 'mere-mise-en-service');
    await _toucher(t, _bouton('Ouvrir').first);
    await _snap(t, 'mise-en-service-etape', 'mere-mise-en-service');
  });

  scenario('mises à jour et compatibilité', (t) async {
    await _monterMere(t, 'mere-mises-a-jour', taille: const Size(1440, 1300));
    await _snap(t, 'mises-a-jour', 'mere-mises-a-jour');
  });

  scenario('import de migration', (t) async {
    await _monterMere(t, 'mere-import', taille: const Size(1440, 1000));
    await _snap(t, 'import', 'mere-import');
    await _toucher(t, _bouton('Importer un fichier'));
    await _snap(t, 'import-fichier', 'mere-import');
  });

  scenario('synchronisation (santé de la synchronisation, mère)', (t) async {
    await _monterMere(t, 'mere-synchronisation', taille: const Size(1440, 1300));
    await _snap(t, 'synchronisation', 'mere-synchronisation');
  });

  // =========================================================================================================================================================
  // 6. AJOUTS DU 25/11/2026 (numérotés après les précédents : les noms existants ne bougent pas).
  // =========================================================================================================================================================
  // Demandes d'accès : une demande arrivée par le relais, une par le réseau local, une déjà refusée (source de démonstration, noms fictifs).
  scenario('demandes d’accès', (t) async {
    await _monterBrut(t, 'mere-demandes-acces', EcranDemandesAcces(source: _SourceDemandesDemo()), taille: const Size(1440, 1000), magasin: await jeuDemo(t));
    await _snap(t, 'demandes-acces', 'mere-demandes-acces');
    await _toucher(t, _cle('dac-approuver-d-1'));
    await _snap(t, 'demandes-acces-approuver', 'mere-demandes-acces');
  });

  // Remplacer la mère : le relais connaît une mère qui ne bat plus ; la confirmation exige de recopier son nom.
  scenario('remplacer la mère silencieuse', (t) async {
    final (m, _, _) = await _posteNeuf(t);
    final service = ServiceInstallation.de(m);
    await t.runAsync(() => service.creerPremierAdministrateur(
        identifiant: 'e.zinsou', nom: 'ZINSOU Estelle', motDePasse: 'Clinique#Parakou26', confirmation: 'Clinique#Parakou26', maintenant: maintenantDemo.subtract(const Duration(days: 2))));
    service.activerMere = ({required relais, required secretMere, required cleClinique, nomPoste, remplacer = false, confirmation}) async {
      if (!remplacer) {
        throw ActivationRefusee('mere_deja_active', 'Une mère est déjà active pour cette clinique : « Ancien poste principal ».',
            geste: 'Elle ne bat plus : la remplacer, en recopiant son nom', etiquetteActuelle: 'Ancien poste principal', silencieuse: true);
      }
    };
    await _taillerFenetre(t, const Size(1440, 1100));
    mrbSourceInjectee = MereDemoB();
    await _monter(t, ecran: 'hub-mere', magasin: m, client: clientDemo());
    await _toucher(t, _cle('barre-installation'));
    await _toucher(t, _cle('ins:activer'));
    await _champ(t, 'relais', adresseRelaisDemo);
    await _champ(t, 'secret', secretMereDemo);
    await _champ(t, 'cle', 'Cle-de-la-clinique-2026');
    await _champ(t, 'nom', 'Poste principal, bureau de la Direction');
    await _toucher(t, _cle('ins:activer-valider'));
    await _attendre(t, 4);
    await _snap(t, 'activation-mere-silencieuse', 'ins-activation');
    await _toucher(t, _cle('ins:remplacer-mere'));
    await _attendre(t, 2);
    await _snap(t, 'remplacer-la-mere-confirmation', 'ins-activation');
    await _saisir(t, 'ins:remplacer-confirmation', 'Ancien poste principal');
    await _snap(t, 'remplacer-la-mere-nom-recopie', 'ins-activation');
    await _fermerModales(t);
  });
}

/// La lecture « Demandes d'accès » de démonstration (noms et identifiants fictifs ; l'empreinte est un exemple).
class _SourceDemandesDemo extends SourceMraSimulee {
  @override
  Future<Map<String, Object?>> appairage(String methode, String chemin, [Map<String, Object?>? corps]) async {
    if (methode == 'GET' && chemin == '/admin/acces/demandes') {
      final auj = maintenantDemo.millisecondsSinceEpoch;
      return {
        'empreinte': '0123-4567-89AB-CDEF',
        'validite_s': 72 * 3600,
        'roles': const [
          {'id': 'caissier', 'libelle': 'Caissier(ère)'},
          {'id': 'reception', 'libelle': 'Réception'},
          {'id': 'infirmier', 'libelle': 'Infirmier(ère)'},
        ],
        'demandes': [
          {'id': 'd-1', 'poste': 'u-1', 'poste_nom': 'CAISSE-2', 'nom': 'DÉMO Caisse', 'identifiant': 'demo.caisse', 'role': 'caissier', 'etat': daEtatEnAttente, 'cree_le': auj - 3600000, 'origine': 'relais'},
          {'id': 'd-2', 'poste': 'u-2', 'poste_nom': 'ACCUEIL-2', 'nom': 'DÉMO Accueil', 'identifiant': 'demo.accueil', 'role': 'reception', 'etat': daEtatEnAttente, 'cree_le': auj - 7200000},
          {'id': 'd-3', 'poste': 'u-3', 'nom': 'DÉMO Inconnu', 'identifiant': 'demo.inconnu', 'role': 'infirmier', 'etat': daEtatRefusee, 'motif': 'Inconnu du service', 'decide_par': 'Administrateur système', 'cree_le': auj - 86400000},
        ],
      };
    }
    return super.appairage(methode, chemin, corps);
  }
}
