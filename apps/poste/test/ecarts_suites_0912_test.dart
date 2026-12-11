// ÉCARTS RELEVÉS PAR LES MANUELS, corrigés le 09/12/2026 (demande de l'utilisateur, hors lot initial) : appel du patient depuis la file d'encaissement ; décision
// « Hospitalisation » des urgences qui crée l'admission (en attente de lit sans lit, VD-24) ; « Orienter » vers la file qui crée le ticket ; « Transfert » qui établit le
// courrier ; PDF du partenaire joint et visa qui recopie le résultat dans la saisie ; rapprochement de la facture de sous-traitance qui passe l'écriture (comptes VD-37).
// Règles : `urg_suites.dart`, `cai_appel.dart`, `labo_st_suites.dart` (domaine, vecteurs `ecarts_suites_0912.json`).
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/core/config_poste.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/documents/panneau_scan.dart';
import 'package:sigh_poste/documents/service_fichiers.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/donnees/session_caisse_poste.dart';
import 'package:sigh_poste/impression/apercu.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/main.dart';
import 'package:sigh_poste/modules/pil/filtres_tableau_bord.dart';
import 'package:sigh_poste/modules/pil/pil_commun.dart' show PilChamp;
import 'package:sigh_sync/sigh_sync.dart';

import 'aide_polices.dart';

final nav = DonneesNavigation.depuisDossier();
final maintenant = DateTime(2026, 12, 9, 10);
final png = Uint8List.fromList(base64.decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg=='));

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

Future<void> attendre(WidgetTester t) async {
  for (var i = 0; i < 4; i++) {
    await t.pump(const Duration(milliseconds: 150));
  }
}

ControleurFormulaire formulaire(WidgetTester t) => t.widget<FormulaireSigh>(find.byType(FormulaireSigh).last).controleur;

Magasin jeu() => Magasin.depuisDossier(Magasin.collectionsDuJeu);

const patientEssai = {'id': 'PESSAI', 'code': 'CBG/901/26', 'nom': 'ESSAI', 'prenom': 'Suites', 'statut': 'actif'};

void main() {
  setUpAll(() => SessionCaissePoste.desactiveEnEssai = true);
  setUpAll(chargerPolices);
  setUp(() => ImpressionPoste.enregistrer = (pdf, nom) async => '/faux/$nom.pdf');
  tearDown(ToastsSigh.viderPourTests);

  testWidgets('file d’encaissement : « Appeler le patient » appelle son ticket de caisse (créé s’il n’existe pas), numéro seul', (t) async {
    final m = jeu();
    m.collection('patients').inserer({...patientEssai});
    m.collection('factures').inserer({'id': 'FESSAI', 'numero': 'FAC-ESSAI-1', 'patientId': 'PESSAI', 'patientCode': 'CBG/901/26', 'patient': 'ESSAI Suites', 'reliquat': 5000});
    m.collection('taches').inserer({
      'id': 'TESSAI', 'type': 'encaissement', 'statut': 'a_faire', 'factureId': 'FESSAI', 'reference': 'FAC-ESSAI-1', 'patientId': 'PESSAI', 'patientCode': 'CBG/901/26',
      'patient': 'ESSAI Suites', 'creeLe': '2026-12-09T09:00:00'
    });
    await ouvrir(t, m, DonneesNavigation.ecranFileEncaissement, 'caissier');
    // Le jeu livré porte déjà des tâches en attente : le filtre « patient » ne garde que la pièce de l'essai.
    final filtre = t.widget<PilChamp>(find.descendant(of: find.byType(FiltresTableauBord), matching: find.byType(PilChamp)).first);
    filtre.maitre.poser('patient', 'ESSAI Suites');
    await t.pump(const Duration(milliseconds: 300));
    final appeler = find.byKey(const Key('file:appeler:TESSAI'));
    expect(appeler, findsOneWidget);
    await t.tap(appeler);
    await attendre(t);
    final tickets = [for (final x in m.collection('fileAttente').toutes) if (x['patientCode'] == 'CBG/901/26' && x['poste'] == 'caisse') x];
    expect(tickets, hasLength(1));
    expect(tickets.single['etat'], 'servi');
    expect('${tickets.single['numero']}', startsWith('C'));
    // Second appel : aucun nouveau ticket en attente n'existe, un autre ticket est créé et appelé (le premier reste servi, rien n'est réécrit).
    await t.tap(appeler);
    await attendre(t);
    expect([for (final x in m.collection('fileAttente').toutes) if (x['patientCode'] == 'CBG/901/26' && x['poste'] == 'caisse') x], hasLength(2));
    await t.pump(const Duration(seconds: 10));
  });

  testWidgets('urgences : « Hospitalisation » sans lit crée l’admission EN ATTENTE DE LIT ; « Transfert » établit le courrier (imprimable, journalisé)', (t) async {
    final m = jeu();
    m.collection('patients').inserer({...patientEssai});
    final col = m.collection('passagesUrgences');
    col.inserer({'id': 'UH', 'numero': 'URG-ESSAI-1', 'dateHeure': '2026-12-09T08:00:00', 'patientId': 'PESSAI', 'patientCode': 'CBG/901/26', 'patient': 'ESSAI Suites', 'motif': 'Malaise', 'priorite': 'urgent', 'medecin': 'Dr Essai'});
    col.inserer({'id': 'UT', 'numero': 'URG-ESSAI-2', 'dateHeure': '2026-12-09T08:30:00', 'patientId': 'PESSAI', 'patientCode': 'CBG/901/26', 'patient': 'ESSAI Suites', 'motif': 'Trauma', 'priorite': 'urgent', 'medecin': 'Dr Essai'});
    await ouvrir(t, m, DonneesNavigation.ecranUrgences, 'medecin');
    await t.tap(find.byKey(const Key('urgences:decider:UH')));
    await attendre(t);
    final f = formulaire(t);
    f.poser('decision', urgHospitalisation);
    f.poser('medecin', 'Dr Essai');
    f.poser('lit', '');
    await attendre(t);
    await t.tap(find.text('Enregistrer la décision').last);
    await attendre(t);
    final p = col.parId('UH')!;
    expect(p['decision'], urgHospitalisation);
    final a = m.collection('admissions').parId(p['admissionId'])!;
    expect(a['statut'], hosStatutAttenteLit);
    expect(a['patientCode'], 'CBG/901/26');
    expect(a['passageUrgenceId'], 'UH');
    expect(a.containsKey('lit'), isFalse);

    await t.tap(find.byKey(const Key('urgences:decider:UT')));
    await attendre(t);
    final g = formulaire(t);
    g.poser('decision', urgTransfert);
    g.poser('medecin', 'Dr Essai');
    await attendre(t);
    g.poser('destination', 'Hôpital d’essai');
    await attendre(t);
    await t.tap(find.text('Enregistrer la décision').last);
    await attendre(t);
    expect(col.parId('UT')!['courrierTransfertLe'], isNotNull);
    await t.tap(find.byKey(const Key('urgences:courrier:UT')));
    await attendre(t);
    // Le journal est plafonné (400 lignes) : on y cherche l'impression, pas un compte.
    expect(m.collection('audit').toutes.any((x) => x['action'] == 'Impression du courrier de transfert' && x['reference'] == 'URG-ESSAI-2'), isTrue,
        reason: 'l’impression du courrier est journalisée (RG-12)');
    expect(find.byKey(const Key('urgences:courrier:UH')), findsNothing, reason: 'pas de courrier sans transfert');
    await t.pump(const Duration(seconds: 10));
  });

  testWidgets('admissions : une admission en attente de lit qui reçoit un lit passe « en cours » (journées à partir de l’attribution)', (t) async {
    final a = {'id': 'AESSAI', 'statut': hosStatutAttenteLit, 'patientCode': 'CBG/901/26'};
    expect(hosPatchAttributionLit(a, lit: 'L-1', jour: '2026-12-09'), {'statut': 'en_cours', 'litAttribueLe': '2026-12-09'});
    expect(hosPatchAttributionLit(a, lit: '', jour: '2026-12-09'), isEmpty);
  });

  testWidgets('tri : « Orienter » vers la file crée le ticket au poste choisi ; sans dossier, refus nommé', (t) async {
    final m = jeu();
    m.collection('patients').inserer({...patientEssai});
    final tris = m.collection('trisArrivee');
    tris.inserer({'id': 'TRA', 'numero': 'TRI-ESSAI-1', 'dateHeure': '2026-12-09T09:00:00', 'patientId': 'PESSAI', 'patientCode': 'CBG/901/26', 'patient': 'ESSAI Suites', 'motif': 'Fièvre', 'priorite': 'urgent', 'statut': 'en_attente'});
    await ouvrir(t, m, DonneesNavigation.ecranTriArrivee, 'reception');
    await t.tap(find.byKey(const Key('tri:orienter:TRA')));
    await attendre(t);
    final f = formulaire(t);
    f.poser('orientation', accOrientationFile);
    await attendre(t);
    f.poser('poste', 'consultation');
    await t.tap(find.text('Orienter').last);
    await attendre(t);
    final tri = tris.parId('TRA')!;
    expect(tri['statut'], 'oriente');
    final ticket = m.collection('fileAttente').parId(tri['ticketId'])!;
    expect(ticket['poste'], 'consultation');
    expect(ticket['priorite'], 'urgence');
    expect(ticket['triId'], 'TRA');
    expect(ticket['etat'], 'attente');
    await t.pump(const Duration(seconds: 10));
  });

  group('analyses sous-traitées', () {
    late Directory tmp;
    late StockFichiers stock;
    setUp(() {
      tmp = Directory.systemTemp.createTempSync('sigh-st-');
      stock = StockFichiers('${tmp.path}/scans');
      SelecteursScan.reinitialiser();
    });
    tearDown(() {
      SelecteursScan.reinitialiser();
      tmp.deleteSync(recursive: true);
    });

    Magasin donnees() {
      final m = jeu();
      m.collection('demandesAnalyses').inserer({'id': 'DSA', 'reference': 'DA-ESSAI-1', 'analyseCode': 'ESS', 'analyse': 'Analyse essai', 'patientCode': 'CBG/901/26', 'preleveLe': '2026-12-01', 'etatAnalyse': 'en_cours'});
      m.collection('demandesAnalyses').inserer({'id': 'DSB', 'reference': 'DA-ESSAI-2', 'analyseCode': 'ESS', 'analyse': 'Analyse essai', 'patientCode': 'CBG/901/26', 'preleveLe': '2026-12-01', 'etatAnalyse': 'valide', 'resultat': 'déjà rendu'});
      m.collection('bordereauxSousTraitance').inserer({
        'id': 'BSA', 'numero': 'BST-ESSAI-9', 'partenaire': 'Partenaire Essai', 'demandeIds': ['DSA', 'DSB'], 'envoyeLe': '2026-12-02T08:00:00', 'recuLe': '2026-12-05', 'date': '2026-12-05',
        'referenceResultat': 'CR-ESSAI', 'dateHeure': '2026-12-02T07:00:00', 'resultats': {'DSA': 'Sérologie négative', 'DSB': 'Positif'}
      });
      final s = ServiceFichiers.de(m);
      s.stockagePour = (_) => stock;
      s.lireInfo = () async => {'dossier': stock.dossier, 'fichiers': stock.nombre};
      return m;
    }

    testWidgets('viser sans le PDF : refus nommé ; PDF joint (nom normalisé chez la mère), puis le visa recopie le résultat dans la saisie, sans réécrire un résultat rendu', (t) async {
      final m = donnees();
      await ouvrir(t, m, DonneesNavigation.ecranSousTraitance, 'laborantin');
      await t.tap(find.byKey(const Key('st:viser:BSA')));
      await attendre(t);
      expect(m.collection('bordereauxSousTraitance').parId('BSA')!['viseLe'], isNull, reason: 'ST_PDF_MANQUANT');
      SelecteursScan.choisir = (_) async => ScanChoisi('compte-rendu.png', png);
      await t.runAsync(() async {
        await t.tap(find.byKey(const Key('st:joindre:BSA')));
        await Future<void>.delayed(const Duration(milliseconds: 300));
      });
      await attendre(t);
      final b = m.collection('bordereauxSousTraitance').parId('BSA')!;
      expect(stPieceJointe(b), isTrue);
      expect('${(b['scan'] as Map)['nomNormalise']}', contains('LABO'));
      expect(stock.nombre, 1);
      await t.tap(find.byKey(const Key('st:viser:BSA')));
      await attendre(t);
      expect(m.collection('bordereauxSousTraitance').parId('BSA')!['viseLe'], isNotNull);
      final a = m.collection('demandesAnalyses').parId('DSA')!;
      expect(a['etatAnalyse'], 'saisi');
      expect(a['resultat'], 'Sérologie négative');
      expect(m.collection('demandesAnalyses').parId('DSB')!['resultat'], 'déjà rendu', reason: 'un résultat rendu n’est jamais réécrit');
      await t.pump(const Duration(seconds: 10));
    });

    testWidgets('rapprocher la facture : sans comptes réglés, refus nommé (rien d’écrit) ; avec eux, l’écriture équilibrée passe (achats, brouillon)', (t) async {
      final m = donnees();
      await ouvrir(t, m, DonneesNavigation.ecranSousTraitance, 'laborantin');
      Future<void> rapprocher() async {
        await t.tap(find.byKey(const Key('st:facture:BSA')));
        await attendre(t);
        final f = formulaire(t);
        f.poser('reference', 'FP-ESSAI');
        f.poser('montant', '45000');
        await t.tap(find.text('Rapprocher').last);
        await attendre(t);
      }

      // ADAPTÉ (validations du 10/12/2026) : la graine porte désormais les comptes validés (605800, 401100) ; le refus nommé demeure quand la clinique les VIDE (version datée).
      final p = m.collection(parCollectionParametres);
      p.ajouterSansJournal({'id': 'STC0', 'cle': cleStCompteCharge, 'valeur': '', 'dateEffet': '2026-11-01', 'statut': 'actif', 'version': 1});
      p.ajouterSansJournal({'id': 'STF0', 'cle': cleStCompteFournisseur, 'valeur': '', 'dateEffet': '2026-11-01', 'statut': 'actif', 'version': 1});
      final avant = m.collection('ecritures').toutes.length;
      await rapprocher();
      expect(find.textContaining('ST_COMPTES_A_RENSEIGNER'), findsWidgets);
      expect(m.collection('ecritures').toutes.length, avant);
      expect(m.collection('bordereauxSousTraitance').parId('BSA')!['factureReference'], isNull);
      await t.tap(find.text('Annuler').last);
      await attendre(t);

      p.ajouterSansJournal({'id': 'STC1', 'cle': cleStCompteCharge, 'valeur': '605000', 'dateEffet': '2026-12-01', 'statut': 'actif', 'version': 2});
      p.ajouterSansJournal({'id': 'STF1', 'cle': cleStCompteFournisseur, 'valeur': '401100', 'dateEffet': '2026-12-01', 'statut': 'actif', 'version': 2});
      await rapprocher();
      final b = m.collection('bordereauxSousTraitance').parId('BSA')!;
      expect(b['factureReference'], 'FP-ESSAI');
      final lignes = [for (final e in m.collection('ecritures').toutes) if (e['numero'] == b['ecritureNumero']) e];
      expect(lignes, hasLength(2));
      expect({for (final e in lignes) e['compte']}, {'605000', '401100'});
      expect(cpaRefusEquilibreAuto(lignes), isNull);
      expect(lignes.every((e) => e['journal'] == 'ACH' && e['statut'] == 'brouillon'), isTrue);
      await t.pump(const Duration(seconds: 10));
    });
  });
}
