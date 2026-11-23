import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart' as d;
import 'package:sigh_poste/core/config_poste.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/donnees/bloc_programmation_poste.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/main.dart';

import 'aide_polices.dart';

/// LA PROGRAMMATION DU BLOC et LE POSTE DE SOINS (23/11/2026) : ce que le poste écrit, refuse (refus nommés, gestes réservés), fige, et ce que chaque rôle voit. Les règles chiffrées sont au domaine
/// (`bloc_programmation_test.dart`, `hos_poste_soins_test.dart`) ; ici, l'orchestration sur le magasin, les gardes d'écriture et les ÉCRANS.
final donnees = DonneesNavigation.depuisDossier();
final aujourdhui = DateTime(2026, 11, 23, 10);

Magasin magasin([Map<String, List<Fiche>> plus = const {}]) {
  final m = Magasin({
    'patients': [
      {'id': 'PAT1', 'statut': 'actif', 'code': 'CBG/1/26', 'nom': 'TIAMOU', 'prenom': 'Bodje'},
      {'id': 'PAT2', 'statut': 'actif', 'code': 'CBG/2/26', 'nom': 'BIALI', 'prenom': 'Buke'},
    ],
    'personnel': [
      {'id': 'm-010', 'statut': 'actif', 'nomComplet': 'Dr SURGEON Un', 'poste': 'Chirurgien'},
      {'id': 'm-011', 'statut': 'actif', 'nomComplet': 'Dr ANESTH Deux', 'poste': 'Anesthésiste'},
      {'id': 'm-012', 'statut': 'actif', 'nomComplet': 'INFIRM Trois', 'poste': 'Infirmier'},
    ],
    'sallesBloc': [
      {'id': 'SAL1', 'statut': 'actif', 'code': 'B1', 'libelle': 'Bloc 1', 'ouvertureDebut': '08:00', 'ouvertureFin': '16:00'},
      {'id': 'SAL2', 'statut': 'actif', 'code': 'B2', 'libelle': 'Bloc 2'},
    ],
    'audit': const <Fiche>[],
    for (final e in plus.entries) e.key: [for (final f in e.value) {...f}],
  }, 'POSTE', {...(jsonDecode(File('test/fixtures/jeu_reference/referentiels.json').readAsStringSync()) as Map).cast<String, Object?>()});
  m.horloge = () => aujourdhui;
  return m;
}

Map<String, Object?> saisie({String salleId = 'SAL1', String heure = '09:00', int duree = 60, List<String> equipe = const ['m-010'], bool urgence = false, String date = '2026-11-23'}) => {
      'patientCode': 'CBG/1/26',
      'acte': 'Cure de hernie',
      'salleId': salleId,
      'date': date,
      'heure': heure,
      'dureeMinutes': duree,
      'urgence': urgence,
      'equipe': [
        for (final (i, p) in equipe.indexed) {'personnelId': p, 'poste': i == 0 ? d.blocPosteOperateur : d.blocPosteAnesthesie}
      ],
    };

Fiche programmer(Magasin m, [Map<String, Object?>? s, String role = 'admin']) {
  final r = BlocProgrammationPoste.programmer(m, role: role, saisie: s ?? saisie());
  expect(r.refus, isEmpty, reason: '${r.refus}');
  return r.fiche!;
}

void main() {
  setUpAll(chargerPolices);
  tearDown(ToastsSigh.viderPourTests);

  group('programmation sur le magasin', () {
    test('programmer écrit la fiche (références du patient, noms de l’équipe, numéro de série), journalise, et refuse sans le geste réservé', () {
      final m = magasin();
      final i = programmer(m);
      expect(i['etat'], d.blocEtatProgrammee);
      expect(i['reference'], matches(RegExp(r'^INT-2026-\d{4}$')));
      expect(i['patient'], 'TIAMOU Bodje');
      expect(i['salle'], 'Bloc 1');
      expect((i['equipe'] as List).single['nom'], 'Dr SURGEON Un');
      expect(m.collection('audit').toutes.any((a) => '${a['action']}'.contains('programmée')), isTrue, reason: 'RG-12 : journalisé');
      final r = BlocProgrammationPoste.programmer(m, role: 'caissier', saisie: saisie(heure: '14:00'));
      expect(r.fiche, isNull);
      expect(r.refus.single.code, d.codeBlocGesteReserve);
      expect(m.collection(d.colInterventionsBloc).toutes, hasLength(1));
    });

    test('le geste se règle : accordé à un rôle sans origine, retiré à un rôle d’origine, sans toucher au code', () {
      final m = magasin({
        'rbac': [
          {'id': 'R1', 'role': 'caissier', 'statut': 'actif', 'droitsGestes': {d.gesteBlocProgrammer: true}},
          {'id': 'R2', 'role': 'chirurgien', 'statut': 'actif', 'droitsGestes': {d.gesteBlocProgrammer: false}},
        ]
      });
      expect(BlocProgrammationPoste.programmer(m, role: 'caissier', saisie: saisie()).refus, isEmpty);
      expect(BlocProgrammationPoste.programmer(m, role: 'chirurgien', saisie: saisie(heure: '12:00')).refus.single.code, d.codeBlocGesteReserve);
    });

    test('la salle et la personne occupées se NOMMENT ; rien n’est écrit ; deux interventions qui se suivent passent', () {
      final m = magasin();
      programmer(m, saisie(equipe: ['m-010', 'm-011']));
      final salle = BlocProgrammationPoste.programmer(m, role: 'admin', saisie: saisie(heure: '09:30', equipe: ['m-012']));
      expect(salle.refus.map((r) => r.code), [d.codeBlocSalleOccupee]);
      final perso = BlocProgrammationPoste.programmer(m, role: 'admin', saisie: saisie(salleId: 'SAL2', heure: '09:30', equipe: ['m-011']));
      expect(perso.refus.map((r) => r.code), [d.codeBlocPersonneOccupee]);
      expect(perso.refus.single.motif, contains('Dr ANESTH Deux'));
      expect(m.collection(d.colInterventionsBloc).toutes, hasLength(1));
      expect(BlocProgrammationPoste.programmer(m, role: 'admin', saisie: saisie(heure: '10:00', equipe: ['m-010'])).refus, isEmpty);
    });

    test('hors créneau : refusé ; urgent : programmé avec signalement', () {
      final m = magasin();
      expect(BlocProgrammationPoste.programmer(m, role: 'admin', saisie: saisie(heure: '18:00')).refus.single.code, d.codeBlocHorsCreneau);
      final u = BlocProgrammationPoste.programmer(m, role: 'admin', saisie: saisie(heure: '18:00', urgence: true));
      expect(u.refus, isEmpty);
      expect(u.alertes.single.code, d.codeBlocHorsCreneau);
    });

    test('modifier : l’intervention ne se heurte pas à elle-même ; terminée, elle est figée (refus et garde d’écriture)', () {
      final m = magasin();
      final i = programmer(m);
      final r = BlocProgrammationPoste.programmer(m, role: 'admin', saisie: saisie(heure: '09:15'), modifierId: '${i['id']}');
      expect(r.refus, isEmpty);
      expect(r.fiche!['heure'], '09:15');
      // Démarrer sans consentement : refusé ; urgent : permis.
      expect(BlocProgrammationPoste.changerEtat(m, r.fiche!, d.blocEtatEnCours, role: 'admin')!.code, d.codeBlocSansConsentement);
      m.collection(d.colInterventionsBloc).mettreAJour(i['id'], {'urgence': true});
      expect(BlocProgrammationPoste.changerEtat(m, m.collection(d.colInterventionsBloc).parId(i['id'])!, d.blocEtatEnCours, role: 'admin'), isNull);
      expect(BlocProgrammationPoste.changerEtat(m, m.collection(d.colInterventionsBloc).parId(i['id'])!, d.blocEtatTerminee, role: 'admin'), isNull);
      final figee = BlocProgrammationPoste.programmer(m, role: 'admin', saisie: saisie(heure: '10:30'), modifierId: '${i['id']}');
      expect(figee.refus.single.code, d.codeBlocFigee);
      expect(() => m.collection(d.colInterventionsBloc).mettreAJour(i['id'], {'heure': '11:00'}), throwsA(isA<EcritureRefusee>()), reason: 'la garde est refaite à l’écriture, d’où qu’elle vienne');
    });

    test('annuler : geste réservé distinct, motif obligatoire, fiche gardée, salle et équipe libérées', () {
      final m = magasin();
      final i = programmer(m);
      expect(BlocProgrammationPoste.changerEtat(m, i, d.blocEtatAnnulee, role: 'infirmier', motif: 'x')!.code, d.codeBlocGesteReserve);
      expect(BlocProgrammationPoste.changerEtat(m, i, d.blocEtatAnnulee, role: 'admin', motif: '  ')!.code, d.codeBlocMotifAnnulation);
      expect(BlocProgrammationPoste.changerEtat(m, i, d.blocEtatAnnulee, role: 'admin', motif: 'Patient fébrile'), isNull);
      final f = m.collection(d.colInterventionsBloc).parId(i['id'])!;
      expect(f['etat'], d.blocEtatAnnulee);
      expect(f['motifAnnulation'], 'Patient fébrile');
      expect(f['statut'], 'actif', reason: 'RG-14 : rien n’est supprimé');
      expect(BlocProgrammationPoste.programmer(m, role: 'admin', saisie: saisie()).refus, isEmpty, reason: 'la salle est libre à nouveau');
    });
  });

  group('consentement électronique sur le magasin', () {
    Magasin avecTexte() => magasin({
          d.colTextesConsentementBloc: [
            {'id': 'TCB1', 'statut': 'actif', 'code': 'CONS-GEN', 'version': 1, 'dateEffet': '2026-11-01', 'texte': 'Texte de consentement d’essai.', 'validation': 'valide'}
          ]
        });

    test('sans texte en base : refus nommé ; avec texte : signé avec nom, date, empreinte ; le geste réservé est exigé', () {
      final sans = magasin();
      final i0 = programmer(sans);
      expect(BlocProgrammationPoste.signer(sans, i0, role: 'chirurgien', signataire: 'Awa', qualite: d.blocQualitePatient).refus!.code, d.codeConsentementTexteAbsent);

      final m = avecTexte();
      final i = programmer(m);
      expect(BlocProgrammationPoste.signer(m, i, role: 'caissier', signataire: 'Awa', qualite: d.blocQualitePatient).refus!.code, d.codeBlocGesteReserve);
      final r = BlocProgrammationPoste.signer(m, i, role: 'chirurgien', signataire: 'Awa TIAMOU', qualite: d.blocQualitePatient);
      expect(r.refus, isNull);
      final c = r.fiche!;
      expect(c['reference'], matches(RegExp(r'^CSE-2026-\d{4}$')));
      expect(c['typeDocument'], d.blocTypeDocumentConsentement);
      expect(c['texte'], 'Texte de consentement d’essai.');
      expect(c['texteVersion'], 'CONS-GEN/v1');
      expect('${c['empreinte']}', hasLength(64));
      expect(d.blocConsentementIntegre(c), isTrue);
      expect(BlocProgrammationPoste.consentementValable(m, i['id']), isNotNull);
      // Une seconde signature est refusée tant que la première est valable.
      expect(BlocProgrammationPoste.signer(m, i, role: 'chirurgien', signataire: 'Awa', qualite: d.blocQualitePatient).refus!.code, d.codeConsentementDejaSigne);
    });

    test('démarrer l’intervention exige le consentement signé ; le représentant dit son lien', () {
      final m = avecTexte();
      final i = programmer(m);
      expect(BlocProgrammationPoste.signer(m, i, role: 'chirurgien', signataire: 'Mère', qualite: d.blocQualiteRepresentant).refus!.code, d.codeConsentementRepresentant);
      expect(BlocProgrammationPoste.changerEtat(m, i, d.blocEtatEnCours, role: 'admin')!.code, d.codeBlocSansConsentement);
      expect(BlocProgrammationPoste.signer(m, i, role: 'chirurgien', signataire: 'Mère', qualite: d.blocQualiteRepresentant, lien: 'mère').refus, isNull);
      expect(BlocProgrammationPoste.changerEtat(m, i, d.blocEtatEnCours, role: 'admin'), isNull);
    });

    test('la pièce signée est figée (garde d’écriture) ; la révocation se motive, garde la pièce et autorise une nouvelle signature', () {
      final m = avecTexte();
      final i = programmer(m);
      final c = BlocProgrammationPoste.signer(m, i, role: 'chirurgien', signataire: 'Awa', qualite: d.blocQualitePatient).fiche!;
      expect(() => m.collection(d.colConsentementsBloc).mettreAJour(c['id'], {'texte': 'autre'}), throwsA(isA<EcritureRefusee>()));
      expect(() => m.collection(d.colConsentementsBloc).mettreAJour(c['id'], {'signataire': 'Autre'}), throwsA(isA<EcritureRefusee>()));
      expect(BlocProgrammationPoste.revoquer(m, c, role: 'caissier', motif: 'x')!.code, d.codeBlocGesteReserve);
      expect(BlocProgrammationPoste.revoquer(m, c, role: 'chirurgien', motif: ' ')!.code, d.codeConsentementMotifRevocation);
      expect(BlocProgrammationPoste.revoquer(m, c, role: 'chirurgien', motif: 'Le patient retire son accord'), isNull);
      expect(m.collection(d.colConsentementsBloc).parId(c['id'])!['etat'], 'revoque');
      expect(BlocProgrammationPoste.consentementValable(m, i['id']), isNull);
      expect(BlocProgrammationPoste.signer(m, i, role: 'chirurgien', signataire: 'Awa', qualite: d.blocQualitePatient).refus, isNull);
    });
  });

  group('écran « Programmation du bloc »', () {
    Future<void> ouvrir(WidgetTester t, Magasin m, String ecran, {String role = 'admin'}) async {
      t.view.physicalSize = const Size(1600, 1100);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      await t.pumpWidget(SighPoste(key: UniqueKey(), donnees: donnees, config: ConfigPoste(mode: ModePoste.fileul, role: role), ecranInitial: ecran, magasin: m, horloge: () => aujourdhui));
      for (var i = 0; i < 4; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
    }

    String kpi(WidgetTester t, String libelle) => t.widget<KpiSigh>(find.byWidgetPredicate((w) => w is KpiSigh && w.libelle == libelle)).valeur;

    testWidgets('la navigation range les trois écrans dans la rangée Hospitalisation (M3), avec les droits de leur modèle', (t) async {
      final e = donnees.manifeste.ecran('m3-bloc-programmation')!;
      expect(e.module, 'M3');
      expect(donnees.manifeste.rangeeDe('m3-bloc-programmation')!.code, donnees.manifeste.rangeeDe('m3-cpa')!.code);
      expect(donnees.manifeste.rangeeDe('m3-bloc-dossier')!.code, donnees.manifeste.rangeeDe('m3-cpa')!.code);
      expect(donnees.manifeste.rangeeDe('m3-poste-soins')!.code, donnees.manifeste.rangeeDe('m3-soins')!.code);
      expect(e.domaine, donnees.manifeste.ecran('m3-cpa')!.domaine);
      for (final r in ['admin', 'chirurgien', 'infirmier', 'caissier']) {
        expect(donnees.matrice.peutVoir(r, 'm3-bloc-programmation'), donnees.matrice.peutVoir(r, 'm3-cpa'), reason: r);
        expect(donnees.matrice.peutVoir(r, 'm3-poste-soins'), donnees.matrice.peutVoir(r, 'm3-soins'), reason: r);
      }
    });

    testWidgets('le programme liste l’intervention, dit le consentement et le conflit après synchronisation ; les commandes d’écriture suivent le geste', (t) async {
      final m = magasin();
      programmer(m);
      // Deux postes hors ligne ont programmé la même salle : le chevauchement se SIGNALE à l’écran.
      m.collection(d.colInterventionsBloc).inserer({
        'statut': 'actif', 'etat': d.blocEtatProgrammee, 'reference': 'INT-2026-0099', 'patientId': 'PAT2', 'patientCode': 'CBG/2/26', 'patient': 'BIALI Buke', 'acte': 'Appendicectomie',
        'salleId': 'SAL1', 'salle': 'Bloc 1', 'date': '2026-11-23', 'heure': '09:30', 'dureeMinutes': 60, 'equipe': [{'personnelId': 'm-011', 'nom': 'Dr ANESTH Deux', 'poste': d.blocPosteOperateur}],
      }, prefixe: 'INT');
      await ouvrir(t, m, 'm3-bloc-programmation');
      expect(kpi(t, 'Programmées'), '2');
      expect(kpi(t, 'Aujourd’hui'), '2');
      expect(kpi(t, 'Conflits à régler'), '1');
      expect(find.byKey(const Key('bloc:conflits')), findsOneWidget);
      expect(find.text('INT-2026-0099'), findsOneWidget);
      expect(find.text('Non signé'), findsWidgets);
      expect(find.byKey(const Key('programme:nouvelle')), findsOneWidget, reason: 'l’administrateur détient « programmer » d’origine');
      expect(find.byTooltip('Annuler l’intervention'), findsWidgets);
    });

    testWidgets('sans le geste « programmer », la commande est ABSENTE (pas grisée) ; sans le geste « annuler », l’annulation aussi', (t) async {
      final m = magasin({
        'rbac': [
          {'id': 'R1', 'role': 'admin', 'statut': 'actif', 'droitsGestes': {d.gesteBlocProgrammer: false, d.gesteBlocAnnuler: false}},
        ]
      });
      programmer(m, null, 'chirurgien');
      await ouvrir(t, m, 'm3-bloc-programmation');
      expect(find.byKey(const Key('programme:nouvelle')), findsNothing);
      expect(find.byTooltip('Annuler l’intervention'), findsNothing);
      expect(find.byTooltip('Modifier'), findsNothing);
      expect(find.byTooltip('Dossier opératoire'), findsWidgets, reason: 'lire reste permis');
    });

    testWidgets('l’onglet Occupation calcule le taux ; une salle sans plage est « non calculable »', (t) async {
      final m = magasin();
      programmer(m, saisie(duree: 120));
      await ouvrir(t, m, 'm3-bloc-programmation');
      await t.tap(find.text('Occupation des salles'));
      await t.pump(const Duration(milliseconds: 300));
      await t.tap(find.text('Aujourd’hui').last);
      await t.pump(const Duration(milliseconds: 300));
      expect(find.text('25,0 %'), findsOneWidget, reason: '120 min sur 480');
      expect(find.text('non calculable'), findsOneWidget, reason: 'Bloc 2 n’a pas de plage d’ouverture');
    });

    testWidgets('le dossier opératoire réunit pré, per et post ; sans texte, il le dit ; avec texte et geste, il offre la signature', (t) async {
      final m = magasin();
      final i = programmer(m);
      await ouvrir(t, m, 'm3-bloc-dossier', role: 'chirurgien');
      expect(find.text('Consentement éclairé signé'), findsOneWidget);
      expect(find.text('Consultation pré-anesthésique'), findsWidgets);
      expect(find.text('Compte rendu opératoire'), findsWidgets);
      expect(find.byKey(const Key('dossier:ouvrir:cpa')), findsOneWidget);
      expect(find.byKey(const Key('dossier:ouvrir:cro')), findsOneWidget);
      expect(find.byKey(const Key('dossier:manquantes')), findsOneWidget);
      expect(find.byKey(const Key('consentement:sans-texte')), findsOneWidget);
      expect(find.byKey(const Key('consentement:signer')), findsNothing);

      m.collection(d.colTextesConsentementBloc).inserer({'statut': 'actif', 'code': 'CONS-GEN', 'version': 1, 'dateEffet': '2026-11-01', 'texte': 'Texte d’essai.', 'validation': 'valide'}, prefixe: 'TCB');
      await t.pump(const Duration(milliseconds: 300));
      expect(find.byKey(const Key('consentement:signer')), findsOneWidget);
      // Le consentement signé apparaît au dossier, et la révocation est offerte.
      BlocProgrammationPoste.signer(m, i, role: 'chirurgien', signataire: 'Awa TIAMOU', qualite: d.blocQualitePatient);
      await t.pump(const Duration(milliseconds: 300));
      expect(find.byKey(const Key('consentement:signer')), findsNothing);
      expect(find.byKey(const Key('consentement:revoquer')), findsOneWidget);
      expect(find.text('Awa TIAMOU (le patient)'), findsOneWidget);
    });

    testWidgets('sans le geste « faire signer », le dossier le dit au lieu d’offrir la commande', (t) async {
      final m = magasin({
        d.colTextesConsentementBloc: [
          {'id': 'TCB1', 'statut': 'actif', 'code': 'C', 'version': 1, 'dateEffet': '2026-11-01', 'texte': 'Texte.', 'validation': 'valide'}
        ]
      });
      programmer(m);
      await ouvrir(t, m, 'm3-bloc-dossier', role: 'infirmier');
      // L'infirmier détient le geste d'origine : la commande est là.
      expect(find.byKey(const Key('consentement:signer')), findsOneWidget);
      final m2 = magasin({
        d.colTextesConsentementBloc: [
          {'id': 'TCB1', 'statut': 'actif', 'code': 'C', 'version': 1, 'dateEffet': '2026-11-01', 'texte': 'Texte.', 'validation': 'valide'}
        ],
        'rbac': [
          {'id': 'R9', 'role': 'infirmier', 'statut': 'actif', 'droitsGestes': {d.gesteBlocSignerConsentement: false}},
        ]
      });
      programmer(m2);
      await ouvrir(t, m2, 'm3-bloc-dossier', role: 'infirmier');
      expect(find.byKey(const Key('consentement:signer')), findsNothing);
      expect(find.byKey(const Key('consentement:sans-droit')), findsOneWidget);
    });
  });

  group('écran « Mon service » (poste de soins)', () {
    Future<void> ouvrirTablette(WidgetTester t, Magasin m, {String role = 'infirmier', Size taille = const Size(1280, 900)}) async {
      t.view.physicalSize = taille;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      await t.pumpWidget(SighPoste(key: UniqueKey(), donnees: donnees, config: ConfigPoste(mode: ModePoste.fileul, role: role), ecranInitial: 'm3-poste-soins', magasin: m, horloge: () => aujourdhui));
      for (var i = 0; i < 4; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
    }

    Magasin service() => magasin({
          'admissions': [
            {'id': 'ADM1', 'statut': 'en_cours', 'lit': 'A1 LIT1', 'chambre': 'A1', 'patientId': 'PAT1', 'patient': 'TIAMOU Bodje', 'patientCode': 'CBG/1/26', 'infirmier': 'AKONDE Octave'},
            {'id': 'ADM2', 'statut': 'en_cours', 'lit': 'B1 LIT1', 'chambre': 'B1', 'patientId': 'PAT2', 'patient': 'BIALI Buke', 'patientCode': 'CBG/2/26', 'infirmier': 'AKONDE Octave'},
          ],
          'constantes': [
            {'id': 'K1', 'statut': 'actif', 'patientId': 'PAT1', 'dateHeure': '2026-11-23T08:00', 'temperature': 38.2, 'tension': '12/8', 'pouls': 90, 'fr': 20, 'spo2': 97},
          ],
          'soins': [
            {'id': 'S1', 'statut': 'actif', 'admissionId': 'ADM1', 'patientId': 'PAT1', 'date': '2026-11-23', 'heure': '08:00', 'acte': 'Pansement', 'etat': 'planifie'},
          ],
          'taches': [
            {'id': 'T1', 'statut': 'en_attente', 'type': 'acte', 'patientId': 'PAT1', 'libelle': 'Perfusion', 'detail': 'Perfusion de 500 ml', 'reference': 'ORD-1', 'date': '2026-11-23'},
          ],
        });

    testWidgets('une vue unique : constantes, soins, ordres, alertes ; filtrer par service retire les autres patients', (t) async {
      await ouvrirTablette(t, service());
      expect(find.byKey(const Key('poste:patient:ADM1')), findsOneWidget);
      expect(find.byKey(const Key('poste:patient:ADM2')), findsOneWidget);
      expect(find.textContaining('38.2 °C'), findsOneWidget);
      expect(find.textContaining('Perfusion de 500 ml'), findsOneWidget);
      expect(find.textContaining('Pansement'), findsWidgets);
      expect(find.textContaining('CONSTANTES_ABSENTES'), findsOneWidget, reason: 'B1 n’a aucune constante');
      expect(find.textContaining('SOIN_EN_RETARD'), findsOneWidget);
      expect(find.textContaining('CONSTANTE_ANORMALE'), findsNothing, reason: 'aucune borne clinique n’est arrêtée');
      expect(t.widget<KpiSigh>(find.byWidgetPredicate((w) => w is KpiSigh && w.libelle == 'Patients du service')).valeur, '2');
      // Service : l'aile de la chambre.
      final aileA = d.hosServiceDeChambre('A1');
      await t.tap(find.byKey(const Key('poste:service')));
      await t.pump(const Duration(milliseconds: 300));
      await t.tap(find.text(aileA).last);
      await t.pump(const Duration(milliseconds: 300));
      expect(find.byKey(const Key('poste:patient:ADM1')), findsOneWidget);
      expect(find.byKey(const Key('poste:patient:ADM2')), findsNothing);
    });

    testWidgets('« Fait » passe par le geste de la feuille de soins : la tâche est close, l’agent nommé', (t) async {
      final m = service();
      await ouvrirTablette(t, m);
      await t.ensureVisible(find.byKey(const Key('poste:ordre:T1')));
      await t.pump();
      await t.tap(find.byKey(const Key('poste:ordre:T1')));
      await t.pump(const Duration(milliseconds: 400));
      await t.tap(find.text('Soin fait').last);
      await t.pump(const Duration(milliseconds: 500));
      expect(m.collection('taches').parId('T1')!['statut'], 'fait');
      await t.pump(const Duration(seconds: 10));
    });

    testWidgets('tablette : cibles tactiles d’au moins 48 px ; les cartes s’empilent en une colonne à la largeur d’un téléphone et se mettent en colonnes sur une tablette large', (t) async {
      await ouvrirTablette(t, service(), taille: const Size(1280, 900));
      final bouton = t.getSize(find.byKey(const Key('poste:ordre:T1')));
      expect(bouton.height, greaterThanOrEqualTo(48));
      expect(bouton.width, greaterThanOrEqualTo(48));
      expect(t.getSize(find.byKey(const Key('poste:mes-patients'))).height, greaterThanOrEqualTo(48));
      final large = t.getTopLeft(find.byKey(const Key('poste:patient:ADM1'))).dy == t.getTopLeft(find.byKey(const Key('poste:patient:ADM2'))).dy;
      expect(large, isTrue, reason: 'plusieurs colonnes à 1280 px');
      await ouvrirTablette(t, service(), taille: const Size(820, 1200));
      expect(t.getTopLeft(find.byKey(const Key('poste:patient:ADM1'))).dy, lessThan(t.getTopLeft(find.byKey(const Key('poste:patient:ADM2'))).dy), reason: 'une colonne : les cartes s’empilent');
    });

    testWidgets('en lecture seule, les commandes d’exécution sont ABSENTES', (t) async {
      await ouvrirTablette(t, service(), role: 'reception');
      expect(find.byKey(const Key('poste:patient:ADM1')), findsOneWidget);
      expect(find.byKey(const Key('poste:ordre:T1')), findsNothing);
    });
  });
}
