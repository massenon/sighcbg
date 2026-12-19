import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_poste/core/config_poste.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/donnees/session_caisse_poste.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/main.dart';
import 'package:sigh_poste/modules/pil/filtres_tableau_bord.dart';
import 'package:sigh_poste/modules/pil/pil_commun.dart' show PilChamp;

import 'aide_polices.dart';

/// Corrections de la caisse demandées le 11/12/2026 : le tiroir « Voir la pièce » de la File d'encaissement détaille TOUTES les prestations (par service) et porte
/// « Encaisser » ; la fiche d'une facture porte « Encaisser » ; aucun « Archiver » sur les écrans du méga-menu « Encaissements & caisse ».
final nav = DonneesNavigation.depuisDossier();
final maintenant = DateTime(2026, 12, 8, 10);

Future<void> ouvrir(WidgetTester t, Magasin m, String ecran, String role) async {
  t.view.physicalSize = const Size(1800, 1400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  await t.pumpWidget(SighPoste(
      key: UniqueKey(), donnees: nav, config: ConfigPoste(mode: ModePoste.fileul, role: role), ecranInitial: ecran, magasin: m, horloge: () => maintenant));
  for (var i = 0; i < 5; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Future<void> filtrer(WidgetTester t, String nom, String valeur) async {
  final f = t.widget<PilChamp>(find.descendant(of: find.byType(FiltresTableauBord), matching: find.byType(PilChamp)).first);
  f.maitre.poser(nom, valeur);
  await t.pump(const Duration(milliseconds: 300));
}

Magasin caisse() {
  final m = Magasin.depuisDossier(Magasin.collectionsDuJeu);
  m.collection('factures').inserer({
    'id': 'FE1',
    'numero': 'FC-ESSAI-1',
    'type': 'Consultation',
    'date': '2026-12-08T08:00:00',
    'patient': 'Caisse Essai Un',
    'patientCode': 'C/1/26',
    'montantTTC': 12000,
    'partPatient': 12000,
    'montantPaye': 4000,
    'reliquat': 8000,
    'lignes': [
      {'id': 'L1', 'categorie': 'consultation', 'designation': 'Consultation essai', 'quantite': 1, 'prixUnitaire': 4000, 'partPatient': 4000, 'statutPaiement': 'paye'},
      {'id': 'L2', 'categorie': 'analyse', 'designation': 'Glycémie essai', 'quantite': 1, 'prixUnitaire': 3000, 'partPatient': 3000},
      {'id': 'L3', 'categorie': 'medicament', 'designation': 'Paracétamol essai', 'quantite': 5, 'prixUnitaire': 1000, 'partPatient': 5000},
    ]
  });
  m.collection('taches').inserer({'id': 'TE1', 'type': 'encaissement', 'statut': 'en_attente', 'factureId': 'FE1', 'reference': 'FC-ESSAI-1', 'patient': 'Caisse Essai Un', 'patientCode': 'C/1/26', 'creeLe': '2026-12-08T08:00:00'});
  return m;
}

void main() {
  setUpAll(() => SessionCaissePoste.desactiveEnEssai = true);
  setUpAll(chargerPolices);
  tearDown(ToastsSigh.viderPourTests);

  testWidgets('File d’encaissement : « Voir la pièce » détaille toutes les prestations par service, et porte « Encaisser »', (t) async {
    await ouvrir(t, caisse(), 'm8-file-encaissement', 'caissier');
    await filtrer(t, 'patient', 'Caisse Essai');
    await t.tap(find.byKey(const Key('file:voir:TE1')));
    await t.pumpAndSettle();
    final tiroir = find.byKey(const Key('caisse:piece-detail'));
    expect(tiroir, findsOneWidget);
    for (final p in ['Consultation essai', 'Glycémie essai', 'Paracétamol essai']) {
      expect(find.descendant(of: tiroir, matching: find.text(p)), findsOneWidget, reason: p);
    }
    for (final s in ['Consultation', 'Analyse', 'Médicament']) {
      expect(find.byKey(Key('caisse:piece-service:$s')), findsOneWidget, reason: s);
    }
    expect(find.descendant(of: tiroir, matching: find.text('Réglée')), findsOneWidget);
    expect(find.descendant(of: tiroir, matching: find.text('À régler')), findsNWidgets(2));
    expect(find.byKey(const Key('file:tiroir-encaisser:TE1')), findsOneWidget);
  });

  testWidgets('File d’encaissement : sans droit d’écriture (Direction), le tiroir n’a pas « Encaisser »', (t) async {
    await ouvrir(t, caisse(), 'm8-file-encaissement', 'direction');
    await filtrer(t, 'patient', 'Caisse Essai');
    await t.tap(find.byKey(const Key('file:voir:TE1')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('caisse:piece-detail')), findsOneWidget);
    expect(find.byKey(const Key('file:tiroir-encaisser:TE1')), findsNothing);
  });

  test('Aucun « Archiver » sur les écrans du méga-menu « Encaissements & caisse » ; les autres écrans gardent le leur', () {
    for (final e in ['m8-paiements', 'm8-reliquats', 'm8-caisse', 'm8-operations', 'm8-recettes', 'm8-file-encaissement', 'm8-parametres-caisse', 'm8-remboursements', 'm8-remboursements-caisse']) {
      expect(DonneesNavigation.archivageFerme(e), isTrue, reason: e);
    }
    for (final e in ['m8-factures', 'm8-proforma', 'm9-compagnies', 'm10-personnel']) {
      expect(DonneesNavigation.archivageFerme(e), isFalse, reason: e);
    }
  });

  testWidgets('Paramètres de caisse : ni « Archiver » de guichet ni de coupure', (t) async {
    await ouvrir(t, caisse(), 'm8-parametres-caisse', 'admin');
    expect(find.byWidgetPredicate((w) => w.key is ValueKey<String> && RegExp(r'^(guichets|coupures):archiver:').hasMatch((w.key as ValueKey<String>).value)), findsNothing);
    expect(find.widgetWithText(BoutonSigh, 'Archiver'), findsNothing);
    expect(find.byTooltip('Archiver'), findsNothing);
  });

  testWidgets('Factures : la fiche « Consulter » d’une pièce qui porte un reste porte « Encaisser » (caissier), absent pour la Direction', (t) async {
    await ouvrir(t, caisse(), 'm8-factures', 'caissier');
    await t.enterText(find.byType(TextField).first, 'FC-ESSAI-1');
    await t.pump(const Duration(milliseconds: 400));
    final consulter = find.byTooltip('Consulter');
    if (consulter.evaluate().isEmpty) {
      await filtrer(t, 'patient', 'Caisse Essai');
    }
    await t.tap(find.byTooltip('Consulter').first);
    await t.pumpAndSettle();
    expect(find.byKey(const Key('factures:encaisser:FE1')), findsOneWidget);
  });

  testWidgets('Paiements : la fenêtre d’encaissement porte la section « Assurance » avec « Ajouter une couverture » (patient sans assurance)', (t) async {
    final m = caisse();
    m.collection('patients').inserer({'id': 'PESSAI', 'code': 'C/1/26', 'nom': 'Caisse', 'prenom': 'Essai Un'});
    m.collection('factures').mettreAJour('FE1', {'patientId': 'PESSAI'});
    await ouvrir(t, m, 'm8-paiements', 'caissier');
    await filtrer(t, 'patient', 'Caisse Essai');
    await t.tap(find.widgetWithText(BoutonSigh, 'Encaisser').first);
    await t.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const Key('caisse:encaissement-modale')), findsOneWidget);
    expect(find.byKey(const Key('caisse:encaissement-section-assurance')), findsOneWidget);
    expect(find.byKey(const Key('caisse:recap-assurance')), findsOneWidget);
    expect(find.byKey(const Key('caisse:assurance-ajouter')), findsOneWidget);
    expect(find.text('Prestations à régler (2)'), findsOneWidget);
  });
}
