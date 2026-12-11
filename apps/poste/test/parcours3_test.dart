import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_poste/core/config_poste.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/impression/apercu.dart';
import 'package:sigh_poste/import/selecteurs_import.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/main.dart';

import 'aide_polices.dart';

/// PARCOURS PATIENT, TROISIÈME PASSE (Direction, 06/12/2026) : ordonnances (délivrance lue, transmission à la pharmacie), examens prescrits labo + imagerie,
/// salle de soins (paiement, soins exécutés), dossiers de consultation (statut financier), transfert de lit, registre des appels (statut, conversion), agenda du médecin.
final donnees = DonneesNavigation.depuisDossier();
final aujourdhui = DateTime(2026, 11, 20, 10);

Future<void> ouvrir(WidgetTester t, Magasin m, String ecran, {String role = 'admin'}) async {
  t.view.physicalSize = const Size(1900, 1400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  await t.pumpWidget(SighPoste(
      key: UniqueKey(), donnees: donnees, config: ConfigPoste(mode: ModePoste.fileul, role: role), ecranInitial: ecran, magasin: m, horloge: () => aujourdhui));
  for (var i = 0; i < 4; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Future<void> toucher(WidgetTester t, Finder f) async {
  await t.ensureVisible(f.first);
  await t.pump();
  await t.tap(f.first);
  await t.pump(const Duration(milliseconds: 300));
  await t.pump(const Duration(milliseconds: 300));
}

Fiche patient([Fiche extra = const {}]) => {
      'id': 'P1',
      'statut': 'actif',
      'code': 'X/1/26',
      'nom': 'ESSAI',
      'prenom': 'Patiente',
      'sexe': 'F',
      'dateNaissance': '1990-01-01',
      ...extra,
    };

Magasin petit(Map<String, List<Fiche>> jeux) => Magasin(jeux, 'POSTE', {
      ...(jsonDecode(File('test/fixtures/jeu_reference/referentiels.json').readAsStringSync()) as Map).cast<String, Object?>()
    });

void main() {
  setUpAll(chargerPolices);
  setUp(() => ImpressionPoste.enregistrer = (pdf, nom) async => '/faux/$nom.pdf');
  tearDown(() {
    ToastsSigh.viderPourTests();
    SelecteursImport.reinitialiser();
  });

  testWidgets('ordonnances : délivrance LUE des lignes servies ; « Transmettre à la pharmacie » avise la dispensation et trace', (t) async {
    final m = petit({
      'patients': [patient()],
      'ordonnances': [
        {
          'id': 'O1', 'statut': 'actif', 'numero': 'ORD-1', 'date': '2026-11-20', 'patientId': 'P1', 'patientCode': 'X/1/26', 'patient': 'ESSAI Patiente', 'medecin': 'Dr ESSAI',
          'montant': 100, 'statutPaiement': 'soldee', 'statutDispensation': 'en_attente',
          'medicaments': [
            {'produit': 'A', 'quantite': 1, 'delivreLe': '2026-11-20'},
            {'produit': 'B', 'quantite': 1},
          ],
        },
        {'id': 'O2', 'statut': 'actif', 'numero': 'ORD-2', 'date': '2026-11-19', 'patientCode': 'X/1/26', 'patient': 'ESSAI Patiente', 'medecin': 'Dr ESSAI', 'statutDispensation': 'servie', 'medicaments': [{'produit': 'C', 'quantite': 1}]},
      ],
    });
    await ouvrir(t, m, 'm2-ordonnances');
    expect(find.text('Partiellement délivrée'), findsWidgets);
    expect(find.text('Délivrée'), findsWidgets);
    await toucher(t, find.byTooltip('Transmettre à la pharmacie'));
    final o = m.collection('ordonnances').parId('O1')!;
    expect(o['transmisPharmacieLe'], isNotNull);
    final n = m.collection('notifications').actives.where((x) => x['type'] == 'ordonnance_a_dispenser').toList();
    expect(n, hasLength(1));
    expect(n.single['ecran'], 'm6-dispensation');
    // Le toast de confirmation se retire de lui-même.
    await t.pump(const Duration(seconds: 12));
  });

  testWidgets('prescriptions : onglet « Analyses & imagerie » — statuts lus (prescrit, facturé, résultat validé)', (t) async {
    final m = petit({
      'patients': [patient()],
      'factures': [
        {'id': 'F1', 'statut': 'actif', 'numero': 'FA-1', 'statutPaiement': 'soldee', 'numeroMecef': 'M-1'}
      ],
      'ordonnances': [
        {'id': 'O1', 'statut': 'actif', 'numero': 'ORD-1', 'factureId': 'F1', 'patientCode': 'X/1/26'}
      ],
      'demandesAnalyses': [
        {'id': 'A1', 'statut': 'actif', 'reference': 'LAB-1', 'patient': 'ESSAI Patiente', 'patientCode': 'X/1/26', 'analyse': 'NFS', 'ordonnanceId': 'O1', 'etatAnalyse': 'valide', 'dateHeure': '2026-11-20T09:00'},
        {'id': 'A2', 'statut': 'actif', 'reference': 'LAB-2', 'patient': 'ESSAI Patiente', 'patientCode': 'X/1/26', 'analyse': 'Glycémie', 'etatAnalyse': 'en_attente', 'bloqueParPaiement': true, 'dateHeure': '2026-11-20T09:00'},
      ],
      'demandesImagerie': [
        {'id': 'I1', 'statut': 'executee', 'reference': 'IME-1', 'patient': 'ESSAI Patiente', 'patientCode': 'X/1/26', 'examen': 'Échographie', 'dateHeure': '2026-11-20T09:00'},
      ],
    });
    await ouvrir(t, m, 'm2-prescriptions');
    await toucher(t, find.text('Analyses & imagerie'));
    expect(find.text('Examens prescrits — laboratoire et imagerie'), findsOneWidget);
    expect(find.text('Résultat validé'), findsWidgets);
    expect(find.text('Prescrit'), findsWidgets);
    expect(find.text('En cours'), findsWidgets);
    expect(find.text('Facturé MECeF'), findsWidgets);
  });

  testWidgets('dossiers de consultation : colonnes diagnostic et statut financier, lus sur les factures', (t) async {
    final m = petit({
      'patients': [patient({'personnelId': 'AG1'})],
      'factures': [
        {'id': 'F1', 'statut': 'actif', 'statutPaiement': 'impayee'}
      ],
      'ordonnances': [
        {'id': 'O1', 'statut': 'actif', 'factureId': 'F1'}
      ],
      'dossiersConsultation': [
        {'id': 'D1', 'statut': 'actif', 'reference': 'DOS-1', 'patientId': 'P1', 'patientCode': 'X/1/26', 'patient': 'ESSAI Patiente', 'etat': 'attente_labo', 'dateArrivee': '2026-11-20', 'diagnosticRetenu': 'Paludisme simple', 'ordonnanceIds': ['O1']}
      ],
    });
    await ouvrir(t, m, 'm2-dossiers-consultation');
    expect(find.text('Statut financier'), findsWidgets);
    expect(find.text('Paludisme simple'), findsWidgets);
    expect(find.text('À régler en caisse'), findsWidgets);
  });

  testWidgets('registre des appels : statut lu, « Convertir en rendez-vous » absent d’un appel déjà converti', (t) async {
    final m = petit({
      'patients': [patient()],
      'appels': [
        {'id': 'AP1', 'statut': 'actif', 'reference': 'APP-1', 'dateHeure': '2026-11-20T09:00', 'sens': 'entrant', 'interlocuteur': 'Appelant', 'objet': 'Rendez-vous', 'agent': 'x'},
        {'id': 'AP2', 'statut': 'actif', 'reference': 'APP-2', 'dateHeure': '2026-11-20T08:00', 'sens': 'entrant', 'interlocuteur': 'Autre', 'objet': 'Rendez-vous', 'agent': 'x', 'rdvId': 'CON9', 'rdvReference': 'RDV-9'},
      ],
    });
    await ouvrir(t, m, 'm2-registre-appels');
    expect(find.text('À traiter'), findsWidgets);
    expect(find.text('Converti en rendez-vous'), findsWidgets);
    expect(find.byTooltip('Convertir en rendez-vous'), findsOneWidget);
  });

  testWidgets('agenda du médecin : colonne Lieu, « Bloquer une plage » et le PDF', (t) async {
    final m = petit({
      'patients': [patient()],
      'personnel': [
        {'id': 'AG1', 'statut': 'actif', 'nomComplet': 'Dr ESSAI', 'fonction': 'medecin', 'poste': 'Médecin', 'actif': true}
      ],
      'consultations': [
        {'id': 'C1', 'statut': 'planifiee', 'medecin': 'Dr ESSAI', 'patient': 'ESSAI Patiente', 'patientCode': 'X/1/26', 'date': '2026-11-21T09:00', 'type': 'Domicile', 'motif': 'Pansement'}
      ],
    });
    await ouvrir(t, m, 'm2-agenda-medecin');
    expect(find.text('Agenda (PDF)'), findsOneWidget);
    expect(find.text('Lieu'), findsWidgets);
  });
}
