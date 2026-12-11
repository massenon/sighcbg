// LES ÉCRANS DE CAISSE COMPLÉTÉS LE 06/12/2026 : journal des transactions (une ligne par versement), guichet patient sans chèque ni virement, tableau de bord (espèces /
// digital, factures normalisées, recettes par service et par caissier), état de caisse journalier, clôture par modalité (billetage, TPE et Mobile Money déclarés),
// opérations libres (écriture équilibrée, plafond), reliquats (encaissement multi-modes, échéancier), pro-forma convertie, validation par un superviseur, guichets et
// plafonds, recettes ventilées et export d'écritures, rapprochement des paiements (CSV, anomalies des deux sens, bloc espèces).
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/core/config_poste.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/donnees/facture_sortie_poste.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/donnees/session_caisse_poste.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/main.dart';
import 'package:sigh_poste/modules/m8/saisie_versements.dart';

import 'aide_kpis.dart';
import 'aide_polices.dart';
import 'aide_session_caisse.dart';

final donnees = DonneesNavigation.depuisDossier();
final auj = DateTime(2026, 12, 5, 10);
const jour = '2026-12-05';

Map<String, Object?> vers(String id, String facture, num montant, String type, {String? op, String ref = '', String heure = '09:15', String par = 'Agent Caisse Un'}) => {
      'id': id,
      'numero': 'VRS-2026-0000$id',
      'factureId': facture,
      'factureNumero': 'FN-$facture',
      'patient': 'PATIENT-TEST $facture',
      'sens': 'versement',
      'montant': montant,
      'type': type,
      'typeLibelle': type == 'especes' ? 'Espèces' : (type == 'tpe' ? 'TPE' : 'Mobile Money'),
      if (op != null) 'modaliteLibelle': op,
      if (ref.isNotEmpty) 'reference': ref,
      'date': jour,
      'dateHeure': '${jour}T$heure:00.000',
      'sessionId': 'SES-ESSAI',
      'encaissePar': par,
      'statut': 'actif',
    };

Map<String, Object?> facture(String id, num total, num paye, {String service = 'Laboratoire', bool normalisee = false}) => {
      'id': id,
      'numero': 'FN-$id',
      'patient': 'PATIENT-TEST $id',
      'patientCode': 'DOS-$id',
      'patientId': 'P$id',
      'date': jour,
      'type': 'Consultation',
      'montantTTC': total,
      'partAssurance': 0,
      'partPatient': total,
      'montantPaye': paye,
      'reliquat': total - paye,
      'statutPaiement': paye >= total ? 'soldee' : (paye > 0 ? 'partielle' : 'impayee'),
      if (normalisee) 'statutMecef': 'valide',
      'lignes': [
        {'id': 'L$id', 'categorie': 'acte', 'nature': 'acte', 'designation': 'Prestation $id', 'quantite': 1, 'prixUnitaire': total, 'partPatient': total, 'serviceLigne': service, 'statutPaiement': paye >= total ? 'paye' : 'du'},
      ],
    };

Magasin jeu({Map<String, Iterable<Map<String, Object?>>> plus = const {}, bool session = true}) => Magasin({
      'factures': [facture('1', 15000, 15000, normalisee: true), facture('2', 3000, 3000, service: 'Imagerie'), facture('3', 8000, 2000)],
      'versements': [
        vers('1', '1', 9000, 'mobile_money', op: 'MTN', ref: 'MP051201'),
        vers('2', '1', 6000, 'especes'),
        vers('3', '2', 3000, 'tpe', ref: 'TK7781', heure: '10:40', par: 'Agent Caisse Deux'),
        vers('4', '3', 2000, 'especes', heure: '11:00'),
      ],
      'patients': [
        {'id': 'P1', 'code': 'DOS-1', 'nom': 'PATIENT-TEST', 'prenom': 'Un', 'statut': 'actif'},
        {'id': 'P3', 'code': 'DOS-3', 'nom': 'PATIENT-TEST', 'prenom': 'Trois', 'statut': 'actif'},
      ],
      'comptes': [
        {'id': 'C1', 'num': '571000', 'libelle': 'Caisse', 'classe': 5, 'statut': 'actif'},
        {'id': 'C2', 'num': '521000', 'libelle': 'Banque', 'classe': 5, 'statut': 'actif'},
        {'id': 'C3', 'num': '605000', 'libelle': 'Petites fournitures', 'classe': 6, 'statut': 'actif'},
      ],
      if (session)
        'sessionsCaisse': [
          {...sessionEssai(), 'date': jour, 'ouvreLe': '${jour}T07:30:00.000', 'montantOuverture': 20000}
        ],
      ...plus,
    })
      ..horloge = () => auj;

Future<void> ouvrir(WidgetTester t, Magasin m, String ecran, String role) async {
  t.view.physicalSize = const Size(1700, 2600);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  await t.pumpWidget(SighPoste(key: UniqueKey(), donnees: donnees, config: ConfigPoste(mode: ModePoste.fileul, role: role), ecranInitial: ecran, magasin: m, horloge: () => auj));
  for (var i = 0; i < 4; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
  // La session d'essai appartient à l'agent que la coque vient de connecter (sa clé et son poste ne sont connus qu'après l'ouverture).
  final s = m.collection(colSessionsCaisse).parId('SES-ESSAI');
  if (s != null && s['statut'] == statutSessionOuverte && ('${s['utilisateur']}' != m.cleActeur || '${s['poste']}' != m.poste)) {
    m.collection(colSessionsCaisse).mettreAJour('SES-ESSAI', {'utilisateur': m.cleActeur, 'poste': m.poste});
    await t.pump(const Duration(milliseconds: 200));
  }
}

Future<void> toucher(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.pump();
  await t.tap(f);
  await t.pump(const Duration(milliseconds: 400));
}

Future<void> saisir(WidgetTester t, String champ, String texte) async {
  await t.enterText(find.descendant(of: find.byKey(Key('kit:champ:$champ')), matching: find.byType(TextField)), texte);
  await t.pump(const Duration(milliseconds: 100));
}

Finder dans(String cle, String texte) => find.descendant(of: find.byKey(Key(cle)), matching: find.text(texte));

void main() {
  setUpAll(chargerPolices);

  testWidgets('1. Paiements › Transactions : une ligne par versement (reçu, facture, mode, référence, encaissé par) ; une facture en deux modes = deux lignes', (t) async {
    final m = jeu();
    await ouvrir(t, m, 'm8-paiements', 'caissier');
    await toucher(t, find.byKey(const Key('kit:onglet:transactions')));
    expect(find.byKey(const Key('transactions:tableau')), findsOneWidget);
    expect(find.textContaining('4 transaction(s)'), findsOneWidget);
    expect(find.textContaining(money(20000)), findsWidgets, reason: 'net encaissé : 9 000 + 6 000 + 3 000 + 2 000');
    for (final x in ['VRS-2026-00001', 'VRS-2026-00002', 'VRS-2026-00003', 'MP051201', 'TK7781', 'Mobile Money — MTN', 'Agent Caisse Deux']) {
      expect(dans('transactions:tableau', x), findsWidgets, reason: x);
    }
    expect(dans('transactions:tableau', 'FN-1'), findsNWidgets(2), reason: 'la facture 1 est payée en deux modes : deux lignes');
    expect(dans('transactions:tableau', '05/12/2026 09:15'), findsWidgets, reason: 'date ET heure');
    await t.pump(const Duration(seconds: 12));
  });

  test('2. Guichet patient : chèque et virement ABSENTS des types offerts ; ils restent offerts hors guichet', () {
    final m = jeu(plus: {
      'typesVersement': [
        ...typesVersementSemence(),
        {'id': 'TVC', 'code': 'cheque', 'libelle': 'Chèque', 'compteTresorerie': '521000', 'referenceExigee': true, 'statut': 'actif'},
        {'id': 'TVV', 'code': 'virement', 'libelle': 'Virement bancaire', 'compteTresorerie': '521000', 'referenceExigee': true, 'statut': 'actif'},
      ]
    });
    final guichet = [for (final x in SaisieVersements(magasin: m, aRepartir: () => 1000, guichetPatient: true).types) x.code];
    final tiers = [for (final x in SaisieVersements(magasin: m, aRepartir: () => 1000).types) x.code];
    expect(guichet, isNot(contains('cheque')));
    expect(guichet, isNot(contains('virement')));
    expect(guichet, containsAll(['especes', 'tpe', 'mobile_money']));
    expect(tiers, containsAll(['cheque', 'virement']));
    // RL-CL-05 : le crédit patient est offert au titulaire d'un crédit, ABSENT pour un client libre.
    expect([for (final x in SaisieVersements(magasin: m, aRepartir: () => 1000, creditPatient: 5000, guichetPatient: true).types) x.code], contains(codeTypeCreditPatient));
    expect([for (final x in SaisieVersements(magasin: m, aRepartir: () => 1000, creditPatient: 5000, guichetPatient: true, clientLibre: true).types) x.code], isNot(contains(codeTypeCreditPatient)));
    // RL-CL-07 : une caution exige un patient enregistré.
    expect(SessionCaissePoste.operationLibre(m, role: 'caissier', categorie: 'caution_hospitalisation', montant: 5000, motif: 'Caution', compteContrepartie: '521000', maintenant: auj).refus?.code, codeOperationPatient);
  });

  testWidgets('3. Tableau de bord : espèces / digital, factures normalisées, recettes par service et par caissier', (t) async {
    final m = jeu();
    await ouvrir(t, m, 'm8-dashboard', 'comptable');
    // Quatre cartes au plus par écran (Direction, 07/12/2026) : ces indicateurs se lisent dans la ligne de synthèse (carte ou synthèse, même valeur).
    expect(valeurIndicateur(t, 'Factures normalisées'), '1');
    expect(valeurIndicateur(t, 'Encaissé en espèces'), money(8000));
    expect(valeurIndicateur(t, 'Encaissé en digital (Mobile Money, TPE)'), money(12000));
    expect(dans('tb:recettes-service', 'Laboratoire'), findsOneWidget);
    expect(dans('tb:recettes-service', 'Imagerie'), findsOneWidget);
    expect(dans('tb:recettes-caissier', 'Agent Caisse Un'), findsOneWidget);
    expect(dans('tb:recettes-caissier', 'Agent Caisse Deux'), findsOneWidget);
    await t.pump(const Duration(seconds: 2));
  });

  testWidgets('4. État de caisse journalier : ouverture, encaissements, décaissements, solde théorique ; ventilation par caissier, service, modalité', (t) async {
    final m = jeu(plus: {
      'mouvementsCaisse': [
        {'id': 'M1', 'numero': 'MVC-1', 'sens': 'remboursement', 'nature': 'operation_libre', 'categorie': 'petite_depense', 'entree': false, 'montant': 1500, 'sessionId': 'SES-ESSAI', 'date': jour, 'statut': 'actif'},
      ]
    });
    await ouvrir(t, m, 'm8-caisse', 'caissier');
    expect(find.byKey(const Key('caisse:etat-journalier')), findsOneWidget);
    // 20 000 d'ouverture + 8 000 d'espèces − 1 500 de décaissement = 26 500.
    expect(dans('caisse:etat-journalier', 'SOLDE THÉORIQUE DES ESPÈCES'), findsOneWidget);
    for (final v in [20000, 8000, 12000, 1500, 26500]) {
      expect(dans('caisse:etat-journalier', money(v, avecDevise: false)), findsWidgets, reason: '$v');
    }
    expect(dans('caisse:ventilation:caissier', 'Agent Caisse Un'), findsOneWidget);
    expect(dans('caisse:ventilation:service', 'Laboratoire'), findsOneWidget);
    expect(dans('caisse:ventilation:modalite', 'Mobile Money — MTN'), findsOneWidget);
    await t.pump(const Duration(seconds: 2));
  });

  group('5. Sessions de caisse : clôture par modalité', () {
    testWidgets('la modale offre le billetage (coupures des paramètres) et les totaux déclarés hors espèces', (t) async {
      final m = jeu();
      await ouvrir(t, m, 'm8-sessions-caisse', 'caissier');
      await toucher(t, find.byKey(const Key('sessions:cloturer')));
      expect(find.byKey(const Key('cloture:billetage')), findsOneWidget);
      expect(find.byKey(const Key('cloture:declares')), findsOneWidget);
      expect(find.byKey(const Key('cloture:ecarts')), findsOneWidget);
      for (final c in SessionCaissePoste.coupures(m)) {
        expect(find.byKey(Key('kit:champ:${c.id}')), findsOneWidget, reason: c.libelle);
      }
      expect(dans('cloture:ecarts', 'Non déclaré'), findsWidgets, reason: 'un mode non déclaré n’est ni zéro ni un écart');
      await t.pump(const Duration(seconds: 2));
    });

    test('un écart sur le TPE ou le Mobile Money se motive ; motivé, la session garde l’écart par modalité et se verrouille', () {
      final m = jeu();
      final s = SessionCaissePoste.ouverte(m)!;
      // Tiroir : 20 000 + 8 000 = 28 000. Journal : Mobile Money 9 000, TPE 3 000.
      final refus = SessionCaissePoste.cloturer(m, s, role: 'caissier', billetage: const {}, maintenant: auj, totalDeclare: 28000, declares: {'mobile_money': 8500, 'tpe': 3000});
      expect(refus.refus?.code, codeClotureMotifEcartModalite);
      expect(SessionCaissePoste.ouverte(m), isNotNull, reason: 'rien n’est écrit sur un refus');
      final coupure = SessionCaissePoste.coupures(m).firstWhere((c) => c.valeur == 2000);
      final ok = SessionCaissePoste.cloturer(m, s,
          role: 'caissier', billetage: {coupure.id: 14}, maintenant: auj, motifEcart: 'Transaction MTN en attente de confirmation', declares: {'mobile_money': 8500, 'tpe': 3000});
      expect(ok.ok, isTrue, reason: '${ok.refus}');
      final close = m.collection(colSessionsCaisse).parId(s['id'])!;
      expect(close['statut'], statutSessionEnAttente);
      expect(close['montantReel'], 28000);
      expect((close['billetageCloture'] as List).single, containsPair('nombre', 14));
      final ecarts = {for (final e in (close['ecartsModalites'] as List)) '${(e as Map)['type']}': e['ecart']};
      expect(ecarts, {'especes': 0, 'mobile_money': -500, 'tpe': 0});
      expect(SessionCaissePoste.verrou(m)?.code, codeSessionRequise, reason: 'la session close est verrouillée : plus d’encaissement');
    });
  });

  group('6. Opérations de caisse : entrées et sorties libres', () {
    test('une sortie écrit un mouvement, une écriture ÉQUILIBRÉE et réduit le tiroir ; le plafond du caissier la refuse en le nommant', () {
      final m = jeu();
      final r = SessionCaissePoste.operationLibre(m, role: 'caissier', categorie: 'petite_depense', montant: 2500, motif: 'Achat de registres', compteContrepartie: '605000', maintenant: auj, piece: 'recu-registres.pdf');
      expect(r.ok, isTrue, reason: '${r.refus}');
      final ecr = m.collection('ecritures').toutes;
      expect(ecr.length, 2);
      expect(ecr.fold<num>(0, (a, e) => a + (e['debit'] as num)), ecr.fold<num>(0, (a, e) => a + (e['credit'] as num)));
      expect({for (final e in ecr) e['compte']}, {'605000', compteCaisse});
      expect(ecr.every((e) => e['pieceId'] == r.mouvement!['id'] && e['statut'] == 'brouillon'), isTrue);
      expect(r.mouvement!['pieceJustificative'], 'recu-registres.pdf');
      expect(r.mouvement!['auteur'], m.utilisateur);
      expect(SessionCaissePoste.liquidite(m, auj).especes, 28000 - 2500);
      expect(m.collection('audit').toutes.any((a) => a['action'] == 'Opération de caisse'), isTrue);
      // Plafond daté : 2 000 à partir du 01/12, réglé par qui détient le geste des paramètres de caisse.
      expect(SessionCaissePoste.poserPlafond(m, role: 'caissier', caissier: m.cleActeur, nomCaissier: 'Agent', montant: 2000, depuis: '2026-12-01')?.code, codeParametresCaisseGesteEcrans);
      expect(SessionCaissePoste.poserPlafond(m, role: 'admin', caissier: m.cleActeur, nomCaissier: 'Agent', montant: 2000, depuis: '2026-12-01'), isNull);
      expect(SessionCaissePoste.plafondDecaissement(m, auj), 2000);
      final refus = SessionCaissePoste.operationLibre(m, role: 'caissier', categorie: 'remise_banque', montant: 5000, motif: 'Bordereau 12', compteContrepartie: '521000', maintenant: auj);
      expect(refus.refus?.code, codeOperationPlafond);
      expect(m.collection('ecritures').toutes.length, 2, reason: 'un refus n’écrit rien');
    });

    testWidgets('la commande est offerte au caissier dont la session est ouverte, ABSENTE sans le geste « Tenir sa caisse »', (t) async {
      final m = jeu();
      SessionCaissePoste.operationLibre(m, role: 'caissier', categorie: 'remise_banque', montant: 3000, motif: 'Bordereau 12', compteContrepartie: '521000', maintenant: auj);
      await ouvrir(t, m, 'm8-operations', 'caissier');
      expect(find.byKey(const Key('operations:libres')), findsOneWidget);
      expect(find.byKey(const Key('operations:nouvelle')), findsOneWidget);
      expect(dans('operations:libres', 'Remise en banque'), findsWidgets);
      expect(find.byKey(const Key('operations:libres:total')), findsOneWidget);
      await toucher(t, find.byKey(const Key('operations:nouvelle')));
      expect(find.byKey(const Key('operations:plafond')), findsOneWidget);
      expect(find.byKey(const Key('kit:champ:compte')), findsOneWidget);
      await t.pump(const Duration(seconds: 2));
      await ouvrir(t, m, 'm8-operations', 'comptable');
      expect(find.byKey(const Key('operations:libres')), findsOneWidget);
      expect(find.byKey(const Key('operations:nouvelle')), findsNothing);
      await t.pump(const Duration(seconds: 2));
    });
  });

  testWidgets('7. Reliquats : « Encaisser » ouvre la porte multi-modes ; l’échéancier saisi se lit dans la colonne ; l’alerte de l’accueil se calcule', (t) async {
    final m = jeu();
    m.collection('factures').mettreAJour('3', {
      'engagement': {
        'date': '2026-11-20',
        'modalite': 'echeancier',
        'tranches': 2,
        'montant': 6000,
        'echeances': [
          {'date': '2026-11-20', 'montant': 3000},
          {'date': '2027-01-20', 'montant': 3000}
        ]
      }
    });
    final alerte = alerteReliquatPatient(m.collection('factures').actives, 'P3', aujourdhui: jour)!;
    expect([alerte.factures, alerte.total, alerte.echeancesEnRetard], [1, 6000, 1]);
    await ouvrir(t, m, 'm8-reliquats', 'caissier');
    expect(find.textContaining('2 échéance(s)'), findsOneWidget);
    expect(find.textContaining('1 en retard'), findsOneWidget);
    await toucher(t, find.byKey(const Key('reliquats:encaisser:3')));
    expect(find.text('Encaissement'), findsOneWidget);
    expect(find.text('VERSEMENTS'), findsOneWidget);
    expect(find.text('Ajouter un versement'), findsOneWidget);
    await t.pump(const Duration(seconds: 2));
  });

  testWidgets('8. Pro-forma : « Convertir en facture » dépose le patient et les lignes pour « Nouvelle facture » ; absente pour un client libre', (t) async {
    FactureSortiePoste.enAttente.value = null;
    final m = jeu(session: false, plus: {
      'factures': [
        {...facture('1', 15000, 0), 'id': 'PF1', 'numero': 'PF-1', 'proforma': true},
        {...facture('9', 4000, 0), 'id': 'PF2', 'numero': 'PF-2', 'proforma': true, 'patientId': null},
      ]
    });
    await ouvrir(t, m, 'm8-proforma', 'caissier');
    expect(find.byKey(const Key('proforma:convertir:PF1')), findsOneWidget);
    expect(find.byKey(const Key('proforma:convertir:PF2')), findsNothing, reason: 'un client libre se ressaisit');
    await toucher(t, find.byKey(const Key('proforma:convertir:PF1')));
    expect(m.collection('audit').toutes.any((a) => '${a['action']}'.contains('Conversion d’une pro-forma')), isTrue);
    // Sans session ouverte, « Nouvelle facture » est verrouillée : le dépôt attend, intact.
    final depot = FactureSortiePoste.enAttente.value;
    expect(depot?['proformaId'], 'PF1');
    expect(depot?['patientId'], 'P1');
    expect(((depot?['lignes'] as List).single as Map).containsKey('statutPaiement'), isFalse);
    expect(m.collection('factures').parId('PF1')!['proforma'], isTrue, reason: 'la pro-forma n’est pas réécrite');
    FactureSortiePoste.enAttente.value = null;
    await t.pump(const Duration(seconds: 2));
    await ouvrir(t, m, 'm8-proforma', 'direction');
    expect(find.byKey(const Key('proforma:convertir:PF1')), findsNothing, reason: 'sans le droit d’écrire, la commande est absente');
  });

  testWidgets('9. Remboursements & annulations : le caissier PROPOSE, le superviseur valide ; rien n’est exécuté avant', (t) async {
    final m = jeu();
    await ouvrir(t, m, 'm8-remboursements', 'caissier');
    await toucher(t, find.text('Nouvelle opération'));
    expect(find.byKey(const Key('remboursements:proposition')), findsOneWidget);
    expect(find.widgetWithText(BoutonSigh, 'Proposer au superviseur'), findsOneWidget);
    expect(find.widgetWithText(BoutonSigh, 'Enregistrer'), findsNothing);
    expect(find.byKey(const Key('kit:champ:autorisePar')), findsNothing);
    // La demande : écrite par le domaine, la saisie gardée.
    final d = proposerDemandeRemboursement(
        saisie: {'factureId': '2', 'nature': 'Annulation', 'date': jour, 'montant': 3000, 'motif': 'Prestation non réalisée'}, facture: m.collection('factures').parId('2'), demandeur: 'Agent Caisse Un', maintenant: auj.toIso8601String());
    m.collection(colDemandesRemboursement).inserer(d.fiche!, prefixe: 'DRB');
    await t.pump(const Duration(seconds: 12));
    await ouvrir(t, m, 'm8-remboursements', 'caissier');
    final id = m.collection(colDemandesRemboursement).toutes.single['id'];
    expect(find.byKey(const Key('remboursements:demandes')), findsOneWidget);
    expect(find.byKey(Key('remboursements:valider:$id')), findsNothing, reason: 'décider est réservé au superviseur');
    expect(m.collection('remboursements').actives, isEmpty);
    await ouvrir(t, m, 'm8-remboursements', 'comptable');
    await toucher(t, find.byKey(Key('remboursements:valider:$id')));
    expect(m.collection(colDemandesRemboursement).parId(id)!['etat'], statutDemandeValidee);
    final op = m.collection('remboursements').actives.single;
    expect([op['nature'], op['motif'], op['factureNumero']], ['Annulation', 'Prestation non réalisée', 'FN-2']);
    expect('${op['autorisePar']}', isNotEmpty);
    expect(m.collection('factures').parId('2')!['annulee'], isTrue);
    expect(find.byKey(Key('remboursements:valider:$id')), findsNothing, reason: 'une décision ne se rejoue pas');
    await t.pump(const Duration(seconds: 12));
  });

  testWidgets('10. Paramètres de caisse : guichets et rattachement, plafond de décaissement par caissier, aucune valeur proposée d’office', (t) async {
    final m = jeu(plus: {
      'utilisateurs': [
        {'id': 'U1', 'identifiant': 'agent.un', 'nomComplet': 'Agent Caisse Un', 'role': 'caissier', 'actif': true, 'statut': 'actif'},
      ]
    });
    await ouvrir(t, m, 'm8-parametres-caisse', 'admin');
    expect(find.text('Aucun guichet saisi.'), findsOneWidget);
    expect(find.text('Aucun plafond réglé.'), findsOneWidget);
    expect(find.byKey(const Key('plafonds:sans')), findsOneWidget);
    expect(find.textContaining('Agent Caisse Un'), findsWidgets);
    await toucher(t, find.byKey(const Key('guichets:nouveau')));
    await saisir(t, 'libelle', 'Caisse centrale');
    await saisir(t, 'postes', 'POSTE-ESSAI');
    await toucher(t, find.byKey(const Key('guichets:enregistrer')));
    final g = m.collection(colGuichetsCaisse).toutes.single;
    expect([g['libelle'], g['postes']], [
      'Caisse centrale',
      ['POSTE-ESSAI']
    ]);
    expect(guichetDuPoste(m.collection(colGuichetsCaisse).toutes, 'POSTE-ESSAI')?['libelle'], 'Caisse centrale');
    // Doublon refusé en le nommant ; le plafond est une fiche datée.
    expect(SessionCaissePoste.enregistrerGuichet(m, role: 'admin', libelle: 'caisse centrale', maintenant: auj)?.code, codeGuichetDoublon);
    expect(SessionCaissePoste.poserPlafond(m, role: 'admin', caissier: 'U1', nomCaissier: 'Agent Caisse Un', montant: 50000, depuis: '2026-12-01'), isNull);
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('Chaque caissier a un plafond en vigueur.'), findsOneWidget);
    await t.pump(const Duration(seconds: 12));
  });

  testWidgets('11. Recettes par période : ventilation par service, type de vente et caissier ; export d’écritures générique marqué « à valider par le comptable »', (t) async {
    final m = jeu();
    SessionCaissePoste.operationLibre(m, role: 'caissier', categorie: 'remise_banque', montant: 3000, motif: 'Bordereau 12', compteContrepartie: '521000', maintenant: auj);
    final ecrits = <String, List<int>>{};
    final avant = ExportPoste.enregistrer;
    ExportPoste.enregistrer = (octets, nom) async {
      ecrits[nom] = octets;
      return nom;
    };
    addTearDown(() => ExportPoste.enregistrer = avant);
    await ouvrir(t, m, 'm8-recettes', 'comptable');
    expect(dans('recettes:ventilation:service', 'Laboratoire'), findsOneWidget);
    expect(dans('recettes:ventilation:vente', 'Comptant'), findsOneWidget);
    expect(dans('recettes:ventilation:caissier', 'Agent Caisse Deux'), findsOneWidget);
    await toucher(t, find.byKey(const Key('recettes:export-ecritures')));
    expect(find.byKey(const Key('recettes:export:mention')), findsOneWidget);
    expect(find.textContaining(mentionFormatSageSaari), findsWidgets);
    await toucher(t, find.byKey(const Key('recettes:export:valider')));
    await t.pump(const Duration(milliseconds: 400));
    expect(ecrits.keys.single, 'ecritures-$jour-$jour.csv');
    final csv = utf8.decode(ecrits.values.single.skip(3).toList());
    expect(csv.split('\r\n').first, 'Journal;Date;N° de pièce;Compte;Libellé;Débit;Crédit');
    expect(csv, contains('CAI;05/12/2026;'));
    expect(csv, contains(';521000;'));
    expect(m.collection('audit').toutes.any((a) => '${a['action']}'.contains('Export d’écritures')), isTrue);
    await t.pump(const Duration(seconds: 12));
  });

  testWidgets('12. Rapprochement Paiements : libellé, import CSV aux colonnes choisies, anomalies dans les deux sens, bloc espèces', (t) async {
    expect(donnees.manifeste.ecran('m8-rapprochement-mm')!.label, 'Rapprochement Paiements', reason: 'le libellé change, l’identifiant technique non');
    final m = jeu();
    SessionCaissePoste.operationLibre(m, role: 'caissier', categorie: 'remise_banque', montant: 3000, motif: 'Bordereau 12', compteContrepartie: '521000', maintenant: auj);
    await ouvrir(t, m, 'm8-rapprochement-mm', 'comptable');
    expect(find.text('Rapprochement Paiements'), findsWidgets);
    expect(find.byKey(const Key('rapprochement:import')), findsOneWidget);
    expect(find.byKey(const Key('rapprochement:especes')), findsOneWidget);
    expect(find.byKey(const Key('rapprochement:pv')), findsOneWidget);
    await saisir(t, 'csv', 'Date;Identifiant;Client;Montant\n05/12/2026;MP051201;22900000000;9 000,00\n05/12/2026;ZZ999;;1000');
    await saisir(t, 'colReference', '2');
    await saisir(t, 'colMontant', '4');
    await saisir(t, 'colDate', '1');
    expect(find.textContaining('2 = Identifiant'), findsOneWidget, reason: 'les intitulés du relevé se lisent pour choisir les colonnes');
    await toucher(t, find.byKey(const Key('rapprochement:croiser')));
    expect(find.byKey(const Key('rapprochement:croisement')), findsOneWidget);
    expect(find.byKey(const Key('rapprochement:anomalie-releve:0')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('rapprochement:croisement')), matching: find.textContaining(anomalieReferenceInconnue)), findsOneWidget, reason: 'au relevé, pas au journal');
    expect(find.descendant(of: find.byKey(const Key('rapprochement:croisement')), matching: find.textContaining(anomalieVersementAbsent)), findsOneWidget, reason: 'au journal (TPE TK7781), pas au relevé');
    // Le croisement n'écrit rien sur les versements ; il est tracé.
    expect(m.collection(colRapprochementsVersement).toutes, isEmpty);
    expect(m.collection('audit').toutes.any((a) => '${a['action']}'.contains('croisement d’un relevé')), isTrue);
    await toucher(t, find.byKey(const Key('rapprochement:marquer')));
    expect(m.collection(colRapprochementsVersement).toutes.single['versementId'], '1');
    await t.pump(const Duration(seconds: 12));
    // Sans le geste réservé : lecture seule, l'import est ABSENT ; le bloc espèces reste lisible.
    await ouvrir(t, m, 'm8-rapprochement-mm', 'caissier');
    expect(find.byKey(const Key('rapprochement:import')), findsNothing);
    expect(find.byKey(const Key('rapprochement:especes')), findsOneWidget);
  });
}
