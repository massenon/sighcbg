import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart' show colGarantiesAssure, provenanceGrilleAssure;
import 'package:sigh_poste/core/config_poste.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/donnees/session_caisse_poste.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/main.dart';
import 'package:sigh_poste/modules/pil/filtres_tableau_bord.dart';
import 'package:sigh_poste/modules/pil/pil_commun.dart' show PilChamp;

import 'aide_polices.dart';

/// LA GRILLE PAR PATIENT À LA CAISSE (décisions de l'utilisateur du 11/12/2026, `docs/prd/PRD-M8-M9-grilles-par-patient.md`) : la fenêtre d'encaissement montre la grille
/// applicable (provenance, lignes), « Saisir la grille » n'existe que quand aucune convention ni grille de la compagnie n'est saisie, la grille saisie s'applique aussitôt et
/// porte la marque « à vérifier », la confirmation est un geste réservé que la caisse ne détient pas d'origine.
final nav = DonneesNavigation.depuisDossier();
final maintenant = DateTime(2026, 12, 11, 10);

Future<void> ouvrir(WidgetTester t, Magasin m, String role) async {
  t.view.physicalSize = const Size(1800, 1600);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  await t.pumpWidget(SighPoste(
      key: UniqueKey(), donnees: nav, config: ConfigPoste(mode: ModePoste.fileul, role: role), ecranInitial: 'm8-paiements', magasin: m, horloge: () => maintenant));
  for (var i = 0; i < 5; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
  final f = t.widget<PilChamp>(find.descendant(of: find.byType(FiltresTableauBord), matching: find.byType(PilChamp)).first);
  f.maitre.poser('patient', 'Grille Essai');
  await t.pump(const Duration(milliseconds: 300));
  await t.tap(find.widgetWithText(BoutonSigh, 'Encaisser').first);
  await t.pump(const Duration(milliseconds: 400));
}

Future<void> toucher(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.pump();
  await t.tap(f);
  await t.pump(const Duration(milliseconds: 400));
}

/// Un assuré de la compagnie ASS01, carte valide, sans souscripteur (ou rattaché à [souscripteurId]), et une facture à encaisser.
Magasin magasin({String? souscripteurId, bool convention = false}) {
  final m = Magasin.depuisDossier(Magasin.collectionsDuJeu);
  final cie = '${m.collection('assureurs').actives.first['code']}';
  if (souscripteurId != null) {
    m.collection('souscripteurs').inserer({'id': souscripteurId, 'nom': 'Employeur essai', 'assureur': cie});
    if (convention) {
      m.collection('garanties').inserer({'id': 'GESSAI', 'souscripteurId': souscripteurId, 'assureur': cie, 'categorie': 'consultation', 'libelle': 'Consultation', 'taux': 80, 'version': 1});
    }
  }
  m.collection('patients').inserer({
    'id': 'PGRI',
    'code': 'G/1/26',
    'nom': 'Grille',
    'prenom': 'Essai',
    'assureur': cie,
    'carteExpiration': '2027-12-31',
    'tauxPriseEnCharge': 0,
    if (souscripteurId != null) 'souscripteurId': souscripteurId,
  });
  m.collection('couverturesAssurance').inserer({
    'id': 'COUGRI',
    'patientId': 'PGRI',
    'assureur': cie,
    'rang': 1,
    'debut': '2026-01-01',
    'carteExpiration': '2027-12-31',
    'numeroPolice': 'POL-ESSAI',
    if (souscripteurId != null) 'souscripteurId': souscripteurId,
  });
  m.collection('factures').inserer({
    'id': 'FGRI',
    'numero': 'FC-GRILLE-1',
    'type': 'Consultation',
    'date': '2026-12-11T08:00:00',
    'patientId': 'PGRI',
    'patient': 'Grille Essai',
    'patientCode': 'G/1/26',
    'montantTTC': 5000,
    'partPatient': 5000,
    'montantPaye': 0,
    'reliquat': 5000,
    'lignes': [
      {'id': 'L1', 'categorie': 'consultation', 'designation': 'Consultation essai', 'quantite': 1, 'prixUnitaire': 5000, 'partPatient': 5000},
    ]
  });
  return m;
}

void main() {
  setUpAll(() => SessionCaissePoste.desactiveEnEssai = true);
  setUpAll(chargerPolices);
  tearDown(ToastsSigh.viderPourTests);

  testWidgets('sans grille : le bloc « Grille applicable » le dit et propose « Saisir la grille » ; la caisse ne confirme pas', (t) async {
    await ouvrir(t, magasin(), 'caissier');
    expect(find.byKey(const Key('caisse:grille-applicable')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('caisse:grille-provenance')), matching: find.text('Aucune grille')), findsOneWidget);
    expect(find.byKey(const Key('caisse:grille-saisir')), findsOneWidget);
    expect(find.byKey(const Key('caisse:grille-version')), findsNothing);
    expect(find.byKey(const Key('caisse:grille-confirmer')), findsNothing);
  });

  testWidgets('la caisse saisit la grille : elle s’applique aussitôt, porte la marque « à vérifier », et ne se réécrit pas', (t) async {
    final m = magasin();
    await ouvrir(t, m, 'caissier');
    await toucher(t, find.byKey(const Key('caisse:grille-saisir')));
    expect(find.byKey(const Key('grille-assure:modale')), findsOneWidget);
    await t.enterText(find.descendant(of: find.byKey(const Key('kit:champ:fam_taux_consultation')), matching: find.byType(TextField)), '70');
    await t.pump();
    await toucher(t, find.byKey(const Key('grille-assure:enregistrer')));
    await t.pumpAndSettle();
    final lignes = m.collection(colGarantiesAssure).actives;
    expect(lignes.length, 1);
    expect(lignes.single['couvertureId'], 'COUGRI');
    expect(lignes.single['taux'], 70);
    expect(lignes.single['source'], 'Saisie à la caisse');
    final cou = m.collection('couverturesAssurance').parId('COUGRI')!;
    expect(cou['grilleAVerifier'], isTrue);
    expect('${cou['grilleAVerifierPar'] ?? ''}', isNotEmpty);
    expect(find.descendant(of: find.byKey(const Key('caisse:grille-provenance')), matching: find.text('Grille propre de l’assuré')), findsOneWidget);
    expect(find.byKey(const Key('caisse:grille-a-verifier')), findsOneWidget);
    expect(find.byKey(const Key('caisse:grille-saisir')), findsNothing);
    expect(find.byKey(const Key('caisse:grille-version')), findsOneWidget);
    expect(find.byKey(const Key('caisse:grille-confirmer')), findsNothing, reason: 'le geste confirmer_grille_assure n’est pas d’origine à la caisse');
    await t.pump(const Duration(seconds: 6));
    // Le MOTEUR refuse la réécriture d'une ligne posée (masquer un bouton ne protège rien).
    expect(() => m.collection(colGarantiesAssure).mettreAJour(lignes.single['id'], {'taux': 90}), throwsA(anything));
    expect(m.collection(colGarantiesAssure).parId(lignes.single['id'])!['taux'], 70);
  });

  testWidgets('une convention saisie l’emporte : pas de « Saisir la grille », la grille propre existante est dite écartée', (t) async {
    final m = magasin(souscripteurId: 'SOUGRI', convention: true);
    m.collection(colGarantiesAssure).inserer(
        {'id': 'GAGRI', 'couvertureId': 'COUGRI', 'patientId': 'PGRI', 'assureur': m.collection('couverturesAssurance').parId('COUGRI')!['assureur'], 'categorie': 'consultation', 'libelle': 'Consultation', 'taux': 50, 'version': 1});
    await ouvrir(t, m, 'caissier');
    expect(find.descendant(of: find.byKey(const Key('caisse:grille-provenance')), matching: find.text('Convention de Employeur essai')), findsOneWidget);
    expect(find.byKey(const Key('caisse:grille-saisir')), findsNothing);
    expect(find.byKey(const Key('caisse:grille-version')), findsNothing);
    expect(find.byKey(const Key('caisse:grille-ecartee')), findsOneWidget);
  });

  testWidgets('l’administrateur (origine du geste) voit « Confirmer la grille » sur une grille à vérifier', (t) async {
    final m = magasin();
    m.collection(colGarantiesAssure).inserer(
        {'id': 'GAGRI', 'couvertureId': 'COUGRI', 'patientId': 'PGRI', 'assureur': m.collection('couverturesAssurance').parId('COUGRI')!['assureur'], 'categorie': 'consultation', 'libelle': 'Consultation', 'taux': 60, 'version': 1});
    m.collection('couverturesAssurance').mettreAJour('COUGRI', {'grilleAVerifier': true, 'grilleAVerifierPar': 'Agent de caisse essai'});
    await ouvrir(t, m, 'admin');
    expect(find.byKey(const Key('caisse:grille-a-verifier')), findsOneWidget);
    expect(find.byKey(const Key('caisse:grille-confirmer')), findsOneWidget);
  });

  testWidgets('la synthèse de l’encaissement dit la grille de la pièce (grille propre de l’assuré)', (t) async {
    final m = magasin();
    m.collection('factures').mettreAJour('FGRI', {'partAssurance': 3500, 'partPatient': 1500, 'reliquat': 1500, 'grilleAppliquee': provenanceGrilleAssure});
    await ouvrir(t, m, 'caissier');
    expect(t.widget<Text>(find.byKey(const Key('caisse:encaissement-grille'))).data, 'Prise en charge calculée sur la grille propre de l’assuré.');
  });
}
