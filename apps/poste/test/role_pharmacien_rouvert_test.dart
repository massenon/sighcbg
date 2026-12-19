// LE RÔLE PHARMACIEN ROUVERT (décision de la Direction du 23/11/2026) : actif dans la matrice en force et dans les rôles de base, avec le périmètre pharmacie et stock (M6), la lecture des dossiers
// utiles à la dispensation, l'écran des bons de retour et le geste de validation ; il ENCAISSE aussi les ventes de la pharmacie (facturation et paiements, dans SA session de caisse), SANS la caisse générale ni les droits fiscaux. La réouverture est de la CONFIGURATION (fiche de rôle RBAC03 et fiche de base
// `rolesBase`, collections essentielles) : elle tient aussi dans un build SANS jeu (`SIGH_JEU=aucun`).
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/core/config_poste.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/donnees/parcours_caisse.dart';
import 'package:sigh_poste/donnees/session_caisse_poste.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/main.dart';
import 'package:sigh_poste/modules/cfg/cfb_livraison.dart';

import '../tool/preparer_jeu_livraison.dart' show fichiersLivraisonSansJeu;
import 'aide_nettoyage.dart';
import 'aide_polices.dart';

final donnees = DonneesNavigation.depuisDossier();
final auj = DateTime(2026, 11, 23, 10);
const jeuDossier = 'assets/donnees/jeu';

List<Map<String, Object?>> lire(String chemin) =>
    [for (final f in (jsonDecode(File(chemin).readAsStringSync()) as List)) (f as Map).cast<String, Object?>()];

Map<String, Object?> bon() => {
      'id': 'B1',
      'numero': 'BRT-2026-00001',
      'avoirId': 'AV1',
      'avoirReference': 'AV-2026-0001',
      'factureId': 'F1',
      'factureNumero': 'FN-2026-00001',
      'patientId': 'P1',
      'patient': 'PATIENT-TEST A.',
      'montant': 1500,
      'motif': 'Retour de médicament',
      'motifCode': 'retour_medicament',
      'statut': 'PROPOSE',
      'propositionLe': '2026-11-23T09:00:00',
    };

Magasin magasin(List<Map<String, Object?>> rbac) => Magasin({
      'rbac': rbac,
      'factures': [
        {
          'id': 'F1',
          'numero': 'FN-2026-00001',
          'patient': 'PATIENT-TEST A.',
          'patientId': 'P1',
          'date': '2026-11-23',
          'type': 'Consultation',
          'montantTTC': 2000,
          'partPatient': 2000,
          'montantPaye': 0,
          'reliquat': 2000,
          'statutPaiement': 'impayee',
          'lignes': <Object?>[],
        },
      ],
      'avoirs': [
        {'id': 'AV1', 'reference': 'AV-2026-0001', 'factureId': 'F1', 'factureNumero': 'FN-2026-00001', 'patientId': 'P1', 'patient': 'PATIENT-TEST A.', 'montant': 1500, 'remboursement': 'creance', 'statut': 'actif'},
      ],
      'bonsRetour': [bon()],
    })..horloge = () => auj;

Future<void> ouvrirEcran(WidgetTester t, Magasin m, String ecran) async {
  t.view.physicalSize = const Size(1600, 1600);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  await t.pumpWidget(SighPoste(key: UniqueKey(), donnees: donnees, config: const ConfigPoste(mode: ModePoste.fileul, role: 'pharmacien'), ecranInitial: ecran, magasin: m, horloge: () => auj));
  for (var i = 0; i < 4; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

void verifierPerimetre(DonneesNavigation dn, DroitsGestes g) {
  final mat = dn.matrice;
  expect(mat.estArchive('pharmacien'), isFalse, reason: 'rôle ACTIF');
  expect(mat.roles, contains('pharmacien'));
  // Pharmacie et stock : tout (M6), dont la dispensation et les lots.
  for (final e in ['m6-dashboard', 'm6-stock-detail', 'm6-dispensation', 'm6-lots', 'm6-alertes', 'm6-inventaire']) {
    expect(mat.peutVoir('pharmacien', e), isTrue, reason: e);
    expect(mat.peutEditer('pharmacien', e), isTrue, reason: '$e (écriture)');
  }
  // Les dossiers utiles à la dispensation : en LECTURE SEULE.
  // ADAPTÉ (décision de la Direction du 08/12/2026 au soir) : « Prescriptions » est un ONGLET d'« Ordonnances & prescriptions » (`ecransFusionnesEnOnglets`), mesuré par l'écran qui reste.
  for (final e in ['m1-patients', 'm1-patient-profil', 'm1-antecedents', 'm2-ordonnances']) {
    expect(mat.peutVoir('pharmacien', e), isTrue, reason: e);
    expect(mat.peutEditer('pharmacien', e), isFalse, reason: '$e en lecture seule');
  }
  // Pas le dossier médical ; la création d'un patient (page de saisie du registre des patients) reste en lecture seule.
  expect(mat.peutEditer('pharmacien', 'm1-patient-nouveau'), isFalse);
  for (final e in ['m1-dossier-medical', 'm1-dossier-etendu', 'm1-documents']) {
    expect(mat.peutVoir('pharmacien', e), isFalse, reason: e);
  }
  // La caisse de la pharmacie (23/11/2026, nuit) : facturation et paiements ouverts, et « Sessions de caisse » (ouvert par le geste « Tenir sa caisse ») pour clôturer SA session.
  for (final e in ['m8-facturation', 'm8-paiements']) {
    expect(mat.peutVoir('pharmacien', e), isTrue, reason: e);
    expect(mat.peutEditer('pharmacien', e), isTrue, reason: '$e (écriture)');
  }
  expect(mat.peutVoir('pharmacien', 'm8-factures'), isFalse, reason: 'le registre des factures (dont les factures à un tiers) reste fermé');
  expect(mat.peutVoir('pharmacien', DonneesNavigation.ecranSessionsCaisse), isTrue);
  // L'écran des bons de retour (ouvert par le geste), en lecture ; jamais la caisse générale ni le reste de la finance.
  expect(mat.peutVoir('pharmacien', DonneesNavigation.ecranRemboursementsCaisse), isTrue);
  expect(mat.peutEditer('pharmacien', DonneesNavigation.ecranRemboursementsCaisse), isFalse);
  for (final e in [
    'm8-caisse',
    'm8-recettes',
    DonneesNavigation.ecranCreditsPatients,
    DonneesNavigation.ecranParametresCaisse,
    DonneesNavigation.ecranFacturesTiers,
    DonneesNavigation.ecranRapprochementMobileMoney,
    'm12-plan-comptable',
  ]) {
    expect(mat.peutVoir('pharmacien', e), isFalse, reason: '$e : ni la caisse générale ni les droits fiscaux');
  }
  expect(mat.peutVoir('pharmacien', 'dash-pharmacien'), isTrue, reason: 'son accueil');
  // Les gestes : il valide un bon de retour et tient SA caisse ; ni valider une clôture, ni régler la caisse, ni geste fiscal.
  expect(g.peut('pharmacien', gesteCaisseValiderBonRetour), isTrue);
  expect(g.peut('pharmacien', gesteCaisseSession), isTrue, reason: 'décision de la fiche, pas du code');
  for (final geste in [gesteCaisseValiderCloture, gesteCaisseParametres, gesteMecefRetransmettre]) {
    expect(g.peut('pharmacien', geste), isFalse, reason: geste);
  }
}

void main() {
  setUpAll(chargerPolices);
  tearDown(() {
    LivraisonJeu.sansJeu = false;
    ToastsSigh.viderPourTests();
  });

  group('le jeu livré : fiche de réouverture datée et fiche de base', () {
    test('RBAC03 : actif, daté du 23/11/2026, motif « décision de la Direction du 23/11/2026 » ; rolesBase : plus archivé', () {
      final f = lire('$jeuDossier/rbac.json').firstWhere((x) => x['role'] == 'pharmacien');
      expect(f['id'], 'RBAC03');
      expect(f['statut'], 'actif');
      expect(f['definiLe'], '2026-11-23');
      expect(f['definiPar'], 'Direction');
      expect('${f['motif']}', contains('décision de la Direction du 23/11/2026'));
      final base = lire('$jeuDossier/rolesBase.json').firstWhere((x) => x['id'] == 'pharmacien');
      expect(base['archive'], isFalse);
      expect(base['modules'], containsPair('M6', [1, 1, 1]));
      expect(base['modules'], containsPair('M12', [0, 0, 0]));
      expect(base['modules'], containsPair('MECEF', [0, 0, 0]));
      expect(base['modulesOrigine'], isNotNull, reason: 'l\'origine reste lisible');
    });

    test('la matrice en force (jeu) : périmètre pharmacie, lecture des dossiers, bons de retour, ni caisse ni droits fiscaux', () {
      final fiches = lire('$jeuDossier/rbac.json');
      final dn = donnees.aChaud(magasin(fiches));
      verifierPerimetre(dn, DroitsGestes(fiches: fiches, estArchive: dn.matrice.estArchive, ecranActif: dn.matrice.ecranActif));
      // La matrice engendrée, elle, n'est pas touchée : seul le jeu rouvre.
      expect(donnees.matrice.estArchive('pharmacien'), isTrue);
    });

    test('le pharmacien valide un bon (le caissier non)', () {
      final m = magasin(lire('$jeuDossier/rbac.json'));
      expect(SessionCaissePoste.validerBon(m, bon(), role: 'caissier', maintenant: auj).refus!.code, 'BON_GESTE_RESERVE');
      final r = SessionCaissePoste.validerBon(m, m.collection('bonsRetour').parId('B1')!, role: 'pharmacien', maintenant: auj);
      expect(r.ok, isTrue, reason: '${r.refus}');
      expect(m.collection('bonsRetour').parId('B1')!['statut'], 'VALIDE');
    });

    test('CAISSE PHARMACIE : le pharmacien ouvre sa session, encaisse une vente de pharmacie ; sans session, refus nommé ; aucun accès fiscal', () {
      final m = magasin(lire('$jeuDossier/rbac.json'));
      m.collection('factures').ajouterSansJournal({
        'id': 'F2',
        'numero': 'FN-2026-00002',
        'patient': 'PATIENT-TEST B.',
        'patientId': 'P2',
        'date': '2026-11-23',
        'type': 'Pharmacie',
        'montantTTC': 3000,
        'partAssurance': 0,
        'partPatient': 3000,
        'montantPaye': 0,
        'reliquat': 3000,
        'statutPaiement': 'impayee',
        'lignes': [
          {'id': 'L1', 'categorie': 'medicament', 'nature': 'medicament', 'designation': 'Paracétamol 500 mg', 'quantite': 3, 'prixUnitaire': 1000, 'partPatient': 3000, 'statutPaiement': 'du'},
        ],
      });
      // Sans session : l'encaissement est refusé en nommant SESSION_CAISSE_REQUISE, rien n'est écrit (BK 4).
      expect(() => encaisserFacture(m, 'F2', lignes: ['L1'], versements: [const VersementSaisi(montant: 3000, type: 'especes')], maintenant: auj),
          throwsA(isA<RefusCaisse>().having((e) => e.code, 'code', codeSessionRequise)));
      expect(m.collection(colVersements).toutes, isEmpty);
      // Il ouvre SA session (geste de sa fiche), puis encaisse : le versement porte sa session.
      final coupures = coupuresEnService(const []);
      final o = SessionCaissePoste.ouvrir(m, role: 'pharmacien', billetage: {coupures.firstWhere((c) => c.valeur == 10000).id: 2}, maintenant: auj);
      expect(o.ok, isTrue, reason: '${o.refus}');
      final r = encaisserFacture(m, 'F2', lignes: ['L1'], versements: [const VersementSaisi(montant: 3000, type: 'especes')], maintenant: auj);
      expect(r.versements.single['sessionId'], o.fiche!['id']);
      expect(m.collection('factures').parId('F2')!['montantPaye'], 3000);
      // Aucun accès fiscal : il ne valide pas une clôture et ne retransmet rien.
      final g = DroitsGestes(fiches: m.collection('rbac').actives);
      expect(g.peut('pharmacien', gesteCaisseValiderCloture), isFalse);
      expect(g.peut('pharmacien', gesteMecefRetransmettre), isFalse);
      expect(g.peut('pharmacien', gesteCaisseParametres), isFalse);
    });
  });

  group('le BUILD SANS JEU (SIGH_JEU=aucun) : la réouverture est de la configuration conservée', () {
    late Directory sortie;
    setUpAll(() {
      final fichiers = fichiersLivraisonSansJeu(jeuDossier);
      sortie = Directory.systemTemp.createTempSync('sigh-pharma-');
      fichiers.forEach((nom, contenu) => File('${sortie.path}/$nom').writeAsStringSync(contenu));
    });
    tearDownAll(() => supprimerTemp(sortie));

    test('rolesBase et rbac sont livrés ; le pharmacien y est actif avec le même périmètre', () {
      expect(LivraisonJeu.collectionsLivrees(), containsAll(['rolesBase', 'rbac']));
      LivraisonJeu.sansJeu = true;
      final m = Magasin.depuisDossier(LivraisonJeu.collectionsLivrees(), sortie.path);
      final base = m.collection('rolesBase').toutes.firstWhere((x) => x['id'] == 'pharmacien');
      expect(base['archive'], isFalse);
      final fiche = m.collection('rbac').actives.firstWhere((x) => x['role'] == 'pharmacien');
      expect(fiche['statut'], 'actif');
      expect(fiche['definiLe'], '2026-11-23');
      final dn = donnees.aChaud(m);
      verifierPerimetre(dn, DroitsGestes(fiches: m.collection('rbac').actives, estArchive: dn.matrice.estArchive, ecranActif: dn.matrice.ecranActif));
    });
  });

  group('à l\'écran', () {
    testWidgets('le pharmacien ouvre l\'écran des bons de retour et valide un bon', (t) async {
      final m = magasin(lire('$jeuDossier/rbac.json'));
      await ouvrirEcran(t, m, DonneesNavigation.ecranRemboursementsCaisse);
      expect(find.byKey(const Key('bons:valider:B1')), findsOneWidget, reason: 'la commande « Valider » est offerte au pharmacien');
      await t.tap(find.byKey(const Key('bons:valider:B1')));
      await t.pump(const Duration(milliseconds: 300));
      expect(m.collection('bonsRetour').parId('B1')!['statut'], 'VALIDE');
      await t.pump(const Duration(seconds: 10));
    });

    testWidgets('le pharmacien n\'a pas la caisse générale (état de caisse journalier)', (t) async {
      final m = magasin(lire('$jeuDossier/rbac.json'));
      expect(donnees.aChaud(m).matrice.peutVoir('pharmacien', 'm8-caisse'), isFalse);
      await ouvrirEcran(t, m, 'm8-caisse');
      expect(find.byKey(const Key('bons:valider:B1')), findsNothing);
      expect(find.textContaining('Encaisser'), findsNothing);
      await t.pump(const Duration(seconds: 10));
    });

    testWidgets('au guichet de la pharmacie : sans session, le message nommé et « Ouvrir ma caisse » ; aucune commande d\'encaissement', (t) async {
      final m = magasin(lire('$jeuDossier/rbac.json'));
      await ouvrirEcran(t, m, 'm8-paiements');
      expect(find.byKey(const Key('caisse:verrouillee')), findsOneWidget);
      expect(find.textContaining('SESSION_CAISSE_REQUISE'), findsOneWidget);
      expect(find.byKey(const Key('caisse:ouvrir')), findsOneWidget, reason: 'il détient le geste « Tenir sa caisse » par sa fiche');
      await t.pump(const Duration(seconds: 10));
    });
  });
}
