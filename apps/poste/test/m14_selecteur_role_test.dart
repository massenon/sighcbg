import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/core/config_poste.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/donnees/service_droits.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/main.dart';

import 'aide_polices.dart';

/// BOGUE DU 10/12/2026 (utilisateur) : dans « Rôles & permissions », les cartes « Données sensibles du patient », « Gestes réservés » et « Droit d'import des données » portent en
/// tête une liste de RÔLE ; le rôle choisi revenait aussitôt sur « Administrateur système ». Pour chaque carte : le rôle choisi RESTE sélectionné, les lignes et les commandes visent
/// CE rôle, la décision s'écrit pour lui, et la sélection tient après une écriture au magasin.
final donnees = DonneesNavigation.depuisDossier();

Magasin jeu() {
  final m = Magasin.depuisDossier(Magasin.collectionsDuJeu);
  m.utilisateur = 'Direction';
  ServiceDroits.de(m).fileulRattache = () => false;
  return m;
}

Future<void> ouvrir(WidgetTester t, Magasin m, String onglet) async {
  t.view.physicalSize = const Size(1600, 1400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  await t.pumpWidget(SighPoste(
      key: UniqueKey(), donnees: donnees, config: const ConfigPoste(mode: ModePoste.fileul, role: 'admin'), ecranInitial: 'm14-roles', magasin: m, horloge: () => DateTime(2026, 12, 10, 10)));
  for (var i = 0; i < 4; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
  await t.tap(find.text(onglet));
  await t.pump(const Duration(milliseconds: 300));
}

String valeurDe(WidgetTester t, String cle) => t.widget<SelecteurSigh>(find.byKey(Key(cle))).valeur;

/// Choisit [libelle] dans la liste de rôle [cle].
Future<void> choisirRole(WidgetTester t, String cle, String libelle) async {
  final champ = find.descendant(of: find.byKey(Key(cle)), matching: find.byType(InkWell)).first;
  await t.ensureVisible(champ);
  await t.pump();
  await t.tap(champ);
  await t.pump(const Duration(milliseconds: 400));
  if (find.descendant(of: find.byType(InkWell), matching: find.text(libelle)).evaluate().isEmpty) {
    await t.enterText(find.byType(TextField).last, libelle);
    await t.pump(const Duration(milliseconds: 600));
  }
  await t.tap(find.descendant(of: find.byType(InkWell), matching: find.text(libelle)).last);
  for (var i = 0; i < 4; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Future<void> decider(WidgetTester t, Key bouton, String libelleOk) async {
  await t.ensureVisible(find.byKey(bouton));
  await t.pump();
  await t.tap(find.byKey(bouton));
  await t.pump(const Duration(milliseconds: 300));
  await t.enterText(find.byType(TextField).last, 'Revue des habilitations');
  await t.pump();
  await t.tap(find.widgetWithText(BoutonSigh, libelleOk).last);
  await t.pump(const Duration(milliseconds: 400));
}

Map<String, Object?> ficheDe(Magasin m, String role) => m.collection('rbac').actives.where((f) => f['role'] == role).firstOrNull ?? const {};

void main() {
  setUpAll(chargerPolices);
  tearDown(ToastsSigh.viderPourTests);
  final libelle = donnees.matrice.libelle('caissier')!;

  testWidgets('« Données sensibles du patient » : le rôle choisi reste sélectionné ; « Masquer » s’applique à CE rôle ; la sélection tient après l’écriture', (t) async {
    final m = jeu();
    await ouvrir(t, m, 'Données sensibles');
    expect(valeurDe(t, 'm14:sensibles:role'), isNot('caissier'));
    await choisirRole(t, 'm14:sensibles:role', libelle);
    expect(valeurDe(t, 'm14:sensibles:role'), 'caissier', reason: 'le rôle choisi reste sélectionné');
    final code = categoriesSensibles.first.code;
    final cle = Key('m14:sensibles:basculer:$code');
    expect(find.byKey(cle), findsOneWidget, reason: 'la ligne lit les droits du caissier');
    final visible = t.widget<BadgeSigh>(find.byKey(Key('m14:sensibles:etat:$code'))).libelle == 'Visible';
    await decider(t, cle, visible ? 'Masquer' : 'Autoriser');
    expect((ficheDe(m, 'caissier')['donneesSensibles'] as Map?)?[code], !visible, reason: 'la décision vise le caissier');
    expect((ficheDe(m, 'admin')['donneesSensibles'] as Map?)?[code], isNull, reason: 'l’administrateur n’est pas touché');
    expect(valeurDe(t, 'm14:sensibles:role'), 'caissier', reason: 'la sélection tient après l’écriture au magasin');
    await t.pump(const Duration(seconds: 10));
  });

  testWidgets('« Gestes réservés » : le rôle choisi reste sélectionné ; « Accorder » ou « Retirer » s’applique à CE rôle ; la sélection tient après l’écriture', (t) async {
    final m = jeu();
    await ouvrir(t, m, 'Gestes réservés');
    await choisirRole(t, 'm14:gestes:role', libelle);
    expect(valeurDe(t, 'm14:gestes:role'), 'caissier');
    final g = gestesReserves.first;
    final bouton = Key('m14:gestes:basculer:${g.id}');
    expect(find.byKey(bouton), findsOneWidget);
    final libelleBouton = t.widget<BoutonSigh>(find.byKey(bouton)).libelle;
    final admin = (ficheDe(m, 'admin')['droitsGestes'] as Map?)?[g.id];
    await decider(t, bouton, libelleBouton);
    expect((ficheDe(m, 'caissier')['droitsGestes'] as Map?)?[g.id], libelleBouton == 'Accorder', reason: 'la décision vise le caissier');
    expect((ficheDe(m, 'admin')['droitsGestes'] as Map?)?[g.id], admin, reason: 'l’administrateur n’est pas touché');
    expect(valeurDe(t, 'm14:gestes:role'), 'caissier', reason: 'la sélection tient après l’écriture au magasin');
    await t.pump(const Duration(seconds: 10));
  });

  testWidgets('« Droit d’import des données » : le rôle choisi reste sélectionné ; la bascule s’applique à CE rôle ; la sélection tient après l’écriture', (t) async {
    final m = jeu();
    await ouvrir(t, m, 'Droit d’import');
    await choisirRole(t, 'm14:import:role', libelle);
    expect(valeurDe(t, 'm14:import:role'), 'caissier');
    final avant = donnees.aChaud(m).matrice.droit('caissier', jeuFournisseurs.ecran).editer;
    await decider(t, const Key('m14:import:basculer:fournisseurs'), avant ? 'Retirer l’import' : 'Autoriser l’import');
    expect(donnees.aChaud(m).matrice.droit('caissier', jeuFournisseurs.ecran).editer, !avant, reason: 'la décision vise le caissier');
    expect(ficheDe(m, 'caissier')['droitsEcrans'], isNotNull);
    expect(valeurDe(t, 'm14:import:role'), 'caissier', reason: 'la sélection tient après l’écriture au magasin');
    await t.pump(const Duration(seconds: 10));
  });
}
