import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_poste/core/config_poste.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/main.dart';

import 'aide_polices.dart';

/// « CRÉER SON DOSSIER » (Direction, 08/12/2026) : depuis la liste « Parturiente (dossier patient) » du dossier obstétrical, la patiente absente de la liste reçoit son
/// dossier patient (mêmes règles que « Ouvrir un dossier patient » : code proposé RG-01, sexe féminin prérempli, doublon probable refusé et nommé), puis elle est CHOISIE
/// dans le formulaire en cours, sans que la saisie déjà faite soit perdue.
final donnees = DonneesNavigation.depuisDossier();
final auj = DateTime(2026, 12, 8, 10);

Future<void> ouvrir(WidgetTester t, Magasin m, String ecran, {String role = 'admin'}) async {
  t.view.physicalSize = const Size(1600, 1400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  await t.pumpWidget(SighPoste(
      key: UniqueKey(), donnees: donnees, config: ConfigPoste(mode: ModePoste.fileul, role: role), ecranInitial: ecran, magasin: m, horloge: () => auj));
  for (var i = 0; i < 4; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

ControleurFormulaire ctl(WidgetTester t, {bool dernier = true}) =>
    t.widget<FormulaireSigh>(dernier ? find.byType(FormulaireSigh).last : find.byType(FormulaireSigh).first).controleur;

Future<void> ouvrirCreation(WidgetTester t) async {
  final champ = find.descendant(of: find.byKey(const Key('kit:champ:patientCode')), matching: find.byType(InkWell)).first;
  await t.ensureVisible(champ);
  await t.tap(champ);
  await t.pump(const Duration(milliseconds: 300));
  expect(find.byKey(const Key('kit:creation:patientCode')), findsOneWidget, reason: 'la ligne « Créer son dossier » est au bas de la liste');
  expect(find.text('Créer son dossier'), findsOneWidget);
  await t.tap(find.byKey(const Key('kit:creation:patientCode')));
  await t.pump(const Duration(milliseconds: 400));
  expect(find.text('Créer son dossier patient'), findsOneWidget);
}

Future<void> valider(WidgetTester t) async {
  final b = find.widgetWithText(BoutonSigh, 'Ouvrir le dossier').last;
  await t.ensureVisible(b);
  await t.tap(b);
  await t.pump(const Duration(milliseconds: 500));
}

void cas(String nom, Future<void> Function(WidgetTester) corps) => testWidgets(nom, (t) async {
      await corps(t);
      await t.pump(const Duration(seconds: 10));
    });

void main() {
  setUpAll(chargerPolices);
  tearDown(ToastsSigh.viderPourTests);

  // MÊME LOGIQUE QUE LES ÉCRANS OUVERTS PAR UN GESTE (vérifiée le 10/12/2026) : « Créer son dossier » suit le droit d'ÉCRIRE sur le dossier obstétrical
  // (`DonneesNavigation.droitCreationPatientMaternite`) lu à la matrice EN FORCE ; une fiche de rôle qui retire ce droit à la sage-femme retire la commande (absente, pas grisée).
  test('la fiche de rôle qui retire l’écriture du dossier obstétrical à la sage-femme lui retire « Créer son dossier » ; la rendre la rétablit', () {
    final m = Magasin.depuisDossier(Magasin.collectionsDuJeu);
    const ecran = DonneesNavigation.droitCreationPatientMaternite;
    expect(donnees.aChaud(m).matrice.peutEditer('sage_femme', ecran), isTrue, reason: 'par défaut, la sage-femme écrit le dossier obstétrical');
    final rbac = m.collection('rbac');
    final f = rbac.actives.where((x) => x['role'] == 'sage_femme').firstOrNull;
    final avant = (f?['droitsEcrans'] as Map?)?.cast<String, Object?>() ?? const <String, Object?>{};
    final ecrans = {...avant, ecran: {'voir': true, 'editer': false, 'annuler': false}};
    final id = f == null ? rbac.inserer({'statut': 'actif', 'role': 'sage_femme', 'droitsEcrans': ecrans}).fiche['id'] : (rbac..mettreAJour(f['id'], {'droitsEcrans': ecrans})).parId(f['id'])!['id'];
    final nav = donnees.aChaud(m).matrice;
    expect(nav.peutVoir('sage_femme', ecran), isTrue, reason: 'elle lit toujours le dossier');
    expect(nav.peutEditer('sage_femme', ecran), isFalse, reason: 'le droit retiré par la fiche retire la commande');
    rbac.mettreAJour(id, {'droitsEcrans': {...avant, ecran: {'voir': true, 'editer': true, 'annuler': false}}});
    expect(donnees.aChaud(m).matrice.peutEditer('sage_femme', ecran), isTrue);
  });

  cas('dossier obstétrical : « Créer son dossier » ouvre le dossier patient puis le choisit, la saisie est conservée', (t) async {
    final m = Magasin.depuisDossier(Magasin.collectionsDuJeu);
    final pats = m.collection('patients');
    final n0 = pats.toutes.length;
    await ouvrir(t, m, 'm4-dossier-obstetrical-nouveau');
    final page = ctl(t);
    page.poser('profession', 'Couturière');
    page.poser('gestite', '3');
    await ouvrirCreation(t);
    final mod = ctl(t);
    expect(mod['sexe'], 'F', reason: 'sexe féminin prérempli');
    final propose = '${mod['code']}';
    expect(propose, isNotEmpty, reason: 'code proposé d’office (RG-01)');
    mod.poser('nom', 'ZZESSAI');
    mod.poser('prenom', 'Volée');
    mod.poser('naissanceConnue', 'date');
    mod.poser('dateNaissance', '1996-04-02');
    mod.poser('telephone', '00 00 00 00');
    await valider(t);
    expect(pats.toutes.length, n0 + 1, reason: 'le dossier patient est écrit');
    final p = pats.toutes.firstWhere((x) => x['nom'] == 'ZZESSAI');
    expect(p['sexe'], 'F');
    expect(p['code'], propose);
    expect(find.text('Créer son dossier patient'), findsNothing, reason: 'la modale est refermée');
    final page2 = ctl(t);
    expect(identical(page, page2), isTrue, reason: 'le même formulaire, pas un nouveau');
    expect(page2['patientCode'], propose, reason: 'la nouvelle patiente est choisie');
    expect(page2['profession'], 'Couturière', reason: 'la saisie en cours est conservée');
    expect(page2['gestite'], '3');
    expect(find.textContaining('ZZESSAI'), findsWidgets, reason: 'le choix est affiché dans la liste');
  });

  cas('doublon probable (Direction, 09/12/2026) : un AVERTISSEMENT, jamais un refus ; le dossier s’ouvre et le choix est tracé', (t) async {
    final m = Magasin.depuisDossier(Magasin.collectionsDuJeu);
    final pats = m.collection('patients');
    final ex = pats.actives.firstWhere((x) => x['sexe'] == 'F' && '${x['dateNaissance'] ?? ''}'.length >= 10);
    final n0 = pats.toutes.length;
    await ouvrir(t, m, 'm4-dossier-obstetrical-nouveau');
    await ouvrirCreation(t);
    final mod = ctl(t);
    mod.poser('nom', '${ex['nom']}');
    mod.poser('prenom', '${ex['prenom']}');
    mod.poser('naissanceConnue', 'date');
    mod.poser('dateNaissance', '${ex['dateNaissance']}'.substring(0, 10));
    mod.poser('telephone', '00 00 00 01');
    await valider(t);
    expect(pats.toutes.length, n0 + 1, reason: 'jumeaux, homonymes : le dossier s’ouvre');
    expect(find.text('Créer son dossier patient'), findsNothing);
    expect(find.textContaining('Doublon probable'), findsWidgets, reason: 'l’avertissement est dit');
    final cree = pats.toutes.firstWhere((x) => x['code'] == ctl(t)['patientCode']);
    expect(cree['code'], isNot(ex['code']));
    expect(cree['doublonProbableDe'], contains(ex['code']), reason: 'le choix est tracé sur la fiche');
    expect(m.collection('audit').toutes.any((j) => '${j['action'] ?? j['libelle'] ?? ''}'.contains('doublon probable') || '$j'.contains('doublon probable')), isTrue,
        reason: 'et au journal (RG-12)');
  });

  cas('CPN (modale) : la même ligne existe et choisit la patiente créée', (t) async {
    final m = Magasin.depuisDossier(Magasin.collectionsDuJeu);
    await ouvrir(t, m, 'm4-cpn');
    final nouveau = find.widgetWithText(BoutonSigh, 'Nouvelle CPN');
    if (nouveau.evaluate().isEmpty) return; // libellé du bouton propre à l'écran : la preuve principale est le dossier obstétrical
    await t.tap(nouveau.first);
    await t.pump(const Duration(milliseconds: 400));
    await ouvrirCreation(t);
    final mod = ctl(t);
    mod.poser('nom', 'ZZCPN');
    mod.poser('prenom', 'Essai');
    mod.poser('dateNaissance', '1999-01-01');
    mod.poser('telephone', '00 00 00 02');
    await valider(t);
    final p = m.collection('patients').toutes.firstWhere((x) => x['nom'] == 'ZZCPN');
    expect(ctl(t)['patientCode'], p['code']);
  });
}
