// DOTATIONS, DONS & GRATUITÉS (Direction, 08/12/2026) : ruban « Dotations » et droits dérivés ; circuit complet au poste (donateur → don → validation → modalité de caisse →
// prise en charge approuvée → règlement en caisse par la dotation, écriture 477000 / 706000, solde décrémenté puis refus au-delà) ; don en nature entré au stock (lot « don »,
// coût nul), vente au comptoir refusée, remise gratuite ; écrans : filtres et commandes présentes ou absentes selon les gestes. Données FICTIVES.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/core/config_poste.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/donnees/dotations_poste.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/donnees/parcours_caisse.dart';
import 'package:sigh_poste/donnees/session_caisse_poste.dart';
import 'package:sigh_poste/main.dart';

import 'aide_polices.dart';

final donnees = DonneesNavigation.depuisDossier();
final auj = DateTime(2026, 12, 8, 10);

Map<String, Object?> ligne(String id, String categorie, String designation, int montant, {String? secteur}) => {
      'id': id,
      'categorie': categorie,
      if (secteur != null) 'secteur': secteur,
      'designation': designation,
      'quantite': 1,
      'prixUnitaire': montant,
      'montant': montant,
      'partAssureur': 0,
      'partPatient': montant,
      'statutPaiement': 'du',
    };

Map<String, Object?> facture(String id, List<Map<String, Object?>> lignes) {
  final t = lignes.fold<int>(0, (a, l) => a + (l['montant'] as int));
  return {
    'id': id,
    'numero': 'FAC-ESSAI-$id',
    'date': '2026-12-08T09:00:00.000',
    'type': 'Prescription',
    'patientId': 'PAT-E1',
    'patient': 'PATIENTE FICTIVE Une',
    'patientCode': 'E/1/26',
    'lignes': lignes,
    'montantHT': t,
    'montantTTC': t,
    'partAssurance': 0,
    'partPatient': t,
    'montantPaye': 0,
    'reliquat': t,
    'statutPaiement': 'en_attente',
    'statut': 'actif',
  };
}

Magasin jeu() => Magasin({
      'patients': [
        {'id': 'PAT-E1', 'code': 'E/1/26', 'nom': 'PATIENTE FICTIVE', 'prenom': 'Une', 'statut': 'actif'},
      ],
      'factures': [
        facture('F1', [ligne('L1', 'acte', 'Accouchement (fictif)', 70000, secteur: 'Maternité')]),
        facture('F2', [ligne('L1', 'acte', 'Hospitalisation maternité (fictive)', 40000, secteur: 'Maternité')]),
        facture('F3', [ligne('L1', 'analyse', 'Analyse (fictive)', 5000)]),
      ],
      'produits': [
        {'id': 'PRD-E1', 'designation': 'Antibiotique fictif 500 mg', 'categorie': 'medicament', 'stockDetail': 100, 'stockGros': 0, 'stock': 100, 'cump': 40, 'prixAchat': 40, 'statut': 'actif'},
      ],
      'lots': [
        {'id': 'LOT-E1', 'produitId': 'PRD-E1', 'numeroLot': 'COM-1', 'datePeremption': '2027-06-30', 'quantiteRestante': 100, 'statut': 'actif'},
      ],
    });

Future<void> ouvrirEcran(WidgetTester t, Magasin m, String ecran, String role) async {
  t.view.physicalSize = const Size(1800, 2400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  await t.pumpWidget(SighPoste(key: UniqueKey(), donnees: donnees, config: ConfigPoste(mode: ModePoste.fileul, role: role), ecranInitial: ecran, magasin: m, horloge: () => auj));
  for (var i = 0; i < 4; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

/// Le circuit entrant : un donateur, une enveloppe financière de 100 000 (périmètre Maternité), validée.
({Magasin m, Fiche env}) enveloppeValidee() {
  final m = jeu();
  m.utilisateur = 'Comptable d’essai';
  final don = enregistrerDonateur(m, nom: 'Fondation d’essai', categorie: 'fondation', role: 'comptable');
  expect(don.ok, isTrue, reason: '${don.refus}');
  final e = enregistrerDon(m,
      type: dotTypeFinanciere,
      donateurId: '${don.fiche!['id']}',
      libelle: 'Soins de maternité aux indigentes',
      montant: 100000,
      dateReception: '2026-12-01',
      dateExpiration: '2027-06-30',
      perimetre: const ['maternite'],
      role: 'comptable',
      maintenant: auj);
  expect(e.ok, isTrue, reason: '${e.refus}');
  final v = validerEnveloppe(m, '${e.fiche!['id']}', role: 'comptable', maintenant: auj);
  expect(v.ok, isTrue, reason: '${v.refus}');
  return (m: m, env: v.fiche!);
}

Fiche pecApprouvee(Magasin m, Fiche env, {num montant = 150000}) {
  m.utilisateur = 'Agent social d’essai';
  final d = demanderPriseEnCharge(
      m, {'patientId': 'PAT-E1', 'motif': dotMotifIndigence, 'enquete': {'justificatif': 'Enquête fictive n° 1'}, 'taux': 100, 'montantEstime': montant, 'enveloppeId': env['id']},
      maintenant: auj);
  expect(d.ok, isTrue, reason: '${d.refus}');
  m.utilisateur = 'Direction d’essai';
  final a = deciderPriseEnCharge(m, '${d.fiche!['id']}', approuver: true, role: 'direction', maintenant: auj);
  expect(a.ok, isTrue, reason: '${a.refus}');
  return a.fiche!;
}

void main() {
  setUpAll(() async {
    SessionCaissePoste.desactiveEnEssai = true;
    await chargerPolices();
  });

  group('navigation : « Dotations & action sociale » au ruban « Assurance »', () {
    test('une rangée secondaire du module M8 porte les deux écrans : TROISIÈME méga-menu du ruban « Assurance » ; plus de ruban « Dotations » (Direction, 08/12/2026 au soir)', () {
      for (final id in DonneesNavigation.ecransRangeeDotations) {
        final e = donnees.manifeste.ecran(id)!;
        expect(e.domaine, 'Assurance', reason: id);
        expect(e.module, 'M8', reason: id);
        expect(donnees.manifeste.rangeeDe(id)!.label, DonneesNavigation.libelleRangeeDotations, reason: id);
      }
      final admin = donnees.manifeste.ruban(donnees.matrice, 'admin', estMere: false);
      final noms = [for (final r in admin) r.nom];
      expect(noms, isNot(contains('Dotations')));
      expect([for (final r in admin.firstWhere((x) => x.nom == 'Assurance').rangees) r.label],
          ['Assurances & Créances', DonneesNavigation.libelleRangeeAssurancePersonnel, DonneesNavigation.libelleRangeeDotations]);
      final ids = [
        for (final r in admin.firstWhere((x) => x.nom == 'Assurance').rangees.where((r) => r.label == DonneesNavigation.libelleRangeeDotations))
          for (final e in r.ecrans) e.id
      ];
      expect(ids, DonneesNavigation.ecransRangeeDotations);
      expect([for (final r in admin.firstWhere((x) => x.nom == 'Caisse').rangees) for (final e in r.ecrans) e.id].where((e) => !e.startsWith('m8-')), isEmpty);
    });

    test('droits DÉRIVÉS (aucune entrée dans rbac.json) : chaque rôle voit l’écran s’il voit l’un de ses modèles ; un ruban sans écran ouvert est absent', () {
      for (final role in donnees.matrice.roles) {
        expect(donnees.matrice.peutVoir(role, DonneesNavigation.ecranDotationsFonds), donnees.matrice.peutVoir(role, 'm12-ecritures') || donnees.matrice.peutVoir(role, 'm6-lots'), reason: role);
        expect(donnees.matrice.peutVoir(role, DonneesNavigation.ecranDonsGratuites), donnees.matrice.peutVoir(role, 'm8-recettes') || donnees.matrice.peutVoir(role, 'm6-lots'), reason: role);
        final ruban = donnees.manifeste.ruban(donnees.matrice, role, estMere: false);
        expect(ruban.where((x) => x.nom == 'Dotations'), isEmpty, reason: role);
        for (final d in ruban.where((x) => x.nom == 'Assurance')) {
          for (final r in d.rangees) {
            expect(r.ecrans, isNotEmpty, reason: '$role / ${r.label}');
          }
        }
      }
    });
  });

  group('circuit au poste', () {
    test('valider une enveloppe : écriture de réception 521100 / 477000 (brouillon), type et modalité de caisse créés, les types d’attente conservés', () {
      final r = enveloppeValidee();
      final m = r.m;
      final ecr = m.collection('ecritures').toutes.where((e) => e['dotationId'] == r.env['id']).toList();
      expect([for (final e in ecr) e['compte']], unorderedEquals(['521100', '477000']));
      expect(ecr.every((e) => e['statut'] == 'brouillon'), isTrue);
      final types = m.collection(colTypesVersement).toutes;
      expect(types.any((t) => t['code'] == dotCodeTypeVersement), isTrue);
      expect(types.any((t) => t['code'] == 'especes'), isTrue, reason: 'la collection vide retombait sur les valeurs d’attente : elles restent');
      final mod = m.collection(colModalitesVersement).parId(r.env['modaliteId'])!;
      expect(mod['compteTresorerie'], '477000');
      expect(mod['type'], dotCodeTypeVersement);
    });

    test('un geste réservé : sans « Gérer les dotations », la validation est refusée et rien n’est écrit', () {
      final m = jeu();
      final don = enregistrerDonateur(m, nom: 'X', categorie: 'ong', role: 'caissier');
      expect(don.refus!.code, 'DOT_GESTE_RESERVE');
      expect(m.collection(dotColDonateurs).toutes, isEmpty);
    });

    test('UC 2 et recette, test 2 : 70 000 réglés par la dotation (477000 / 706000), puis 40 000 refusés au-delà du solde ; 30 000 passent, 10 000 restent au patient', () {
      final r = enveloppeValidee();
      final m = r.m;
      pecApprouvee(m, r.env);
      final mod = '${r.env['modaliteId']}';
      encaisserFacture(m, 'F1', versements: [VersementSaisi(montant: 70000, type: dotCodeTypeVersement, modalite: mod)], maintenant: auj);
      final f1 = m.collection('factures').parId('F1')!;
      expect(f1['statutPaiement'], 'soldee');
      final ecr = m.collection('ecritures').toutes.where((e) => e['pieceId'] == 'F1').toList();
      expect(ecr.where((e) => e['compte'] == '477000').fold<num>(0, (a, e) => a + (e['debit'] as num)), 70000);
      // ADAPTÉ (décision du 10/12/2026, sous-comptes de la maternité sous le 7061) : l'accouchement est imputé au sous-compte 706110 de la graine, non plus au 706000.
      expect(ecr.where((e) => e['compte'] == '706110').fold<num>(0, (a, e) => a + (e['credit'] as num)), 70000, reason: 'la prestation est un produit : la dotation est un payeur, pas une remise');
      expect(ecr.any((e) => e['remiseAccordee'] == true), isFalse);
      final env = m.collection(dotColEnveloppes).parId(r.env['id'])!;
      expect(dotSolde(env, m.collection(colVersements).toutes), 30000);
      expect(() => encaisserFacture(m, 'F2', versements: [VersementSaisi(montant: 40000, type: dotCodeTypeVersement, modalite: mod)], maintenant: auj),
          throwsA(isA<RefusCaisse>().having((e) => e.code, 'code', 'DOT_SOLDE_INSUFFISANT').having((e) => e.motif, 'motif', contains('30'))));
      expect(m.collection('factures').parId('F2')!['statutPaiement'], 'en_attente', reason: 'un refus n’écrit rien');
      // Une prestation ne se règle qu'entière (règle des versements) : le reliquat de l'enveloppe (30 000) et la part laissée au patient (10 000) se versent dans le MÊME geste.
      encaisserFacture(m, 'F2',
          versements: [VersementSaisi(montant: 30000, type: dotCodeTypeVersement, modalite: mod), const VersementSaisi(montant: 10000, type: 'especes')], maintenant: auj);
      final f2 = m.collection('factures').parId('F2')!;
      expect(f2['statutPaiement'], 'soldee');
      final ecr2 = m.collection('ecritures').toutes.where((e) => e['pieceId'] == 'F2').toList();
      expect(ecr2.where((e) => e['compte'] == '477000').fold<num>(0, (a, e) => a + (e['debit'] as num)), 30000);
      expect(dotSolde(env, m.collection(colVersements).toutes), 0);
      expect(dotStatutEnveloppe(env, versements: m.collection(colVersements).toutes, jour: '2026-12-08'), dotEnvEpuisee);
    });

    test('hors périmètre et sans prise en charge : refus nommés à la caisse', () {
      final r = enveloppeValidee();
      final m = r.m;
      final mod = '${r.env['modaliteId']}';
      expect(() => encaisserFacture(m, 'F1', versements: [VersementSaisi(montant: 1000, type: dotCodeTypeVersement, modalite: mod)], maintenant: auj),
          throwsA(isA<RefusCaisse>().having((e) => e.code, 'code', 'DOT_PEC_ABSENTE')));
      pecApprouvee(m, r.env);
      expect(() => encaisserFacture(m, 'F3', versements: [VersementSaisi(montant: 5000, type: dotCodeTypeVersement, modalite: mod)], maintenant: auj),
          throwsA(isA<RefusCaisse>().having((e) => e.code, 'code', 'DOT_HORS_PERIMETRE')));
    });

    test('recette : au-delà du seuil (50 000 par défaut), l’approbation exige la Direction ; le motif « personnel » est refusé', () {
      final r = enveloppeValidee();
      final m = r.m;
      m.utilisateur = 'Agent social d’essai';
      final d = demanderPriseEnCharge(
          m, {'patientId': 'PAT-E1', 'motif': dotMotifIndigence, 'enquete': {'justificatif': 'Enquête fictive'}, 'taux': 100, 'montantEstime': 60000, 'enveloppeId': r.env['id']},
          maintenant: auj);
      m.utilisateur = 'Comptable d’essai';
      expect(deciderPriseEnCharge(m, '${d.fiche!['id']}', approuver: true, role: 'comptable', maintenant: auj).refus!.code, 'DOT_VALIDATION_DIRECTION');
      expect(m.collection(dotColPrisesEnCharge).parId(d.fiche!['id'])!['statutPec'], dotPecDemandee);
      expect(demanderPriseEnCharge(m, {'patientId': 'PAT-E1', 'motif': 'personnel', 'taux': 100, 'montantEstime': 1000, 'enveloppeId': r.env['id']}, maintenant: auj).refus!.code, 'DOT_MOTIF_PERSONNEL');
    });

    test('UC 1 et recette, test 1 : don en nature entré au stock (lot « don », coût nul), vente refusée, remise gratuite FEFO', () {
      final m = jeu();
      m.utilisateur = 'Comptable d’essai';
      final don = enregistrerDonateur(m, nom: 'ONG d’essai', categorie: 'ong', role: 'admin');
      final e = enregistrerDon(m, type: dotTypeNature, donateurId: '${don.fiche!['id']}', libelle: 'Antibiotiques', valeurEstimee: 750000, dateReception: '2026-12-08', role: 'admin', maintenant: auj);
      expect(validerEnveloppe(m, '${e.fiche!['id']}', role: 'admin', maintenant: auj).ok, isTrue);
      expect(m.collection('ecritures').toutes.where((x) => x['dotationId'] == e.fiche!['id']), isEmpty, reason: 'valorisation à zéro : aucune écriture');
      m.utilisateur = 'Pharmacien d’essai';
      final i = integrerDonEnStock(m, '${e.fiche!['id']}',
          lignes: [{'produitId': 'PRD-E1', 'quantite': 500, 'numeroLot': 'LOT-DON-2026', 'datePeremption': '2026-12-31', 'valeurUnitaireEstimee': 1500}], role: 'pharmacien', maintenant: auj);
      expect(i.ok, isTrue, reason: '${i.refus}');
      final lot = m.collection('lots').actives.firstWhere((l) => l['numeroLot'] == 'LOT-DON-2026');
      expect(lot['origineStock'], dotOrigineStockDon);
      expect(lot['prixAchat'], 0);
      final p = m.collection('produits').parId('PRD-E1')!;
      expect(p['stockDetail'], 600);
      expect(p['cump'], 40, reason: 'le coût moyen des achats payants n’est pas faussé');
      final refus = dotRefusVenteStockDon(lignes: [{'produitId': 'PRD-E1', 'quantite': 150}], produits: m.collection('produits').actives, lots: m.collection('lots').actives);
      expect(refus!.code, 'DOT_VENTE_STOCK_DON');
      expect(refus.motif, startsWith('Produit issu d’un don — vente interdite'));
      // Sans bénéficiaire, rien ne sort ; avec une prise en charge approuvée (enveloppe en nature), la sortie ne prend que le lot donné.
      expect(remettreDon(m, produitId: 'PRD-E1', quantite: 5, role: 'pharmacien', maintenant: auj).refus!.code, 'DOT_BENEFICIAIRE_NON_ELIGIBLE');
      final pec = pecApprouvee(m, m.collection(dotColEnveloppes).parId(e.fiche!['id'])!, montant: 10000);
      m.utilisateur = 'Pharmacien d’essai';
      final s = remettreDon(m, pecId: '${pec['id']}', produitId: 'PRD-E1', quantite: 5, role: 'pharmacien', maintenant: auj);
      expect(s.ok, isTrue, reason: '${s.refus}');
      expect(m.collection('lots').parId('LOT-E1')!['quantiteRestante'], 100, reason: 'le lot commercial ne bouge pas');
      expect(m.collection('lots').parId(lot['id'])!['quantiteRestante'], 495);
      final env = m.collection(dotColEnveloppes).parId(e.fiche!['id'])!;
      final rapport = dotRapportDonateur(env, mouvements: m.collection('mouvements').toutes);
      expect(rapport.single['dossier'], 'E/1/26');
      expect(rapport.single['validateur'], 'Pharmacien d’essai');
    });

    test('UC 3 : l’équipement reçu devient une immobilisation « Don de … — inaliénable », écriture 241000 / 141800', () {
      final m = jeu();
      final don = enregistrerDonateur(m, nom: 'Mécène d’essai', categorie: 'mecene', role: 'admin');
      final e = enregistrerDon(m,
          type: dotTypeEquipement, donateurId: '${don.fiche!['id']}', libelle: 'Échographe', valeurEstimee: 2500000, dateReception: '2026-12-08', equipement: const {'designation': 'Échographe (fictif)', 'service': 'Maternité'}, role: 'admin', maintenant: auj);
      final v = validerEnveloppe(m, '${e.fiche!['id']}', role: 'admin', maintenant: auj);
      final imm = m.collection('immobilisations').parId(v.fiche!['immobilisationId'])!;
      expect(imm['mention'], 'Don de Mécène d’essai — inaliénable');
      expect([for (final x in m.collection('ecritures').toutes.where((x) => x['dotationId'] == e.fiche!['id'])) x['compte']], unorderedEquals(['241000', '141800']));
    });
  });

  group('écrans', () {
    testWidgets('« Fonds & donateurs » : KPI, filtres avancés, commandes réservées au geste', (t) async {
      final r = enveloppeValidee();
      await ouvrirEcran(t, r.m, DonneesNavigation.ecranDotationsFonds, 'comptable');
      expect(find.byKey(const Key('dot:tableau:enveloppes')), findsOneWidget);
      expect(find.byKey(const Key('dot:don:nouveau')), findsOneWidget);
      expect(find.byKey(const Key('dot:comptes-proposes')), findsOneWidget);
      for (final f in ['Type de dotation', 'Donateur', 'Statut', 'Affectation clinique']) {
        expect(find.text(f), findsWidgets, reason: f);
      }
      expect(find.text(money(30000 + 70000)), findsWidgets, reason: 'solde disponible : rien n’est encore consommé');
      expect(find.byKey(Key('dot:env:rapport:${r.env['id']}')), findsOneWidget);
      expect(find.byKey(Key('dot:env:cloturer:${r.env['id']}')), findsOneWidget);
    });

    testWidgets('« Fonds & donateurs » au caissier ou au pharmacien : aucune commande de gestion (absente, pas grisée)', (t) async {
      final r = enveloppeValidee();
      await ouvrirEcran(t, r.m, DonneesNavigation.ecranDotationsFonds, 'pharmacien');
      expect(find.byKey(const Key('dot:don:nouveau')), findsNothing);
      expect(find.byKey(Key('dot:env:cloturer:${r.env['id']}')), findsNothing);
    });

    testWidgets('« Dons & gratuités » : filtres avancés, approbation, journal', (t) async {
      final r = enveloppeValidee();
      pecApprouvee(r.m, r.env);
      await ouvrirEcran(t, r.m, DonneesNavigation.ecranDonsGratuites, 'admin');
      expect(find.byKey(const Key('dot:tableau:pec')), findsOneWidget);
      for (final f in ['Motif', 'Fonds imputé', 'Service', 'Validateur', 'Période']) {
        expect(find.text(f), findsWidgets, reason: f);
      }
      expect(find.byKey(const Key('dot:pec:nouvelle')), findsOneWidget);
      expect(find.byKey(const Key('dot:bilan')), findsOneWidget);
      expect(find.text('Prise en charge sociale'), findsWidgets, reason: 'badge du dossier bénéficiaire');
    });
  });
}
