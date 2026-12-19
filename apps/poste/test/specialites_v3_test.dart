import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/modules/m2/sp_commun.dart' show praticiensDe, praticienChoisi;

import 'aide_polices.dart';
import 'aide_qualite.dart' show ouvrir, toucher, saisir, choisir, cas;

/// SPÉCIALITÉS, TROISIÈME LOT (Spécification Spécialités, Direction, 08/12/2026) : praticiens RH sans agent sorti ; référentiel de pilotage (quatre cartes, synthèse comparée,
/// statut, groupe de taxe lu sur la prestation) ; socle commun du poste (alerte clinique du dossier, constantes, compte rendu verrouillé après validation) ; pédiatrie
/// sécurisée (aide de posologie bloquée par l'allergie) ; séances sous accord préalable de l'assurance. Données FICTIVES posées ici, valables pour tout établissement.
Map<String, Object?> _patient(int n, {String? allergies}) => {
      'id': 'PAT-T$n',
      'code': 'P-TEST-$n',
      'nom': 'PATIENT-TEST',
      'prenom': 'N$n',
      'sexe': n.isEven ? 'F' : 'M',
      'statut': 'actif',
      if (allergies != null) 'allergies': allergies,
    };

final _personnel = <Map<String, Object?>>[
  {'id': 'PER-T1', 'nomComplet': 'Praticien Test Un', 'fonction': 'medecin', 'poste': 'Médecin', 'statut': 'actif'},
  {'id': 'PER-T2', 'nomComplet': 'Rééducateur Test', 'fonction': 'kinesitherapeute', 'poste': 'Kinésithérapeute', 'statut': 'actif'},
  {'id': 'PER-T5', 'nomComplet': 'Rééducateur Parti', 'fonction': 'kinesitherapeute', 'poste': 'Kinésithérapeute', 'statut': 'actif', 'statutEmploi': 'sorti'},
  {'id': 'PER-T6', 'nomComplet': 'Médecin Parti', 'fonction': 'medecin', 'poste': 'Médecin', 'statut': 'actif', 'dateSortie': '2026-06-30'},
];

Magasin _magasin({List<Map<String, Object?>> consultations = const [], List<Map<String, Object?>> specialites = const []}) => Magasin({
      'audit': const <Fiche>[],
      'specialites': [...specFichesDeBase(), for (final s in specialites) {...s}],
      'patients': [_patient(1, allergies: 'Amoxicilline'), _patient(2), _patient(3)],
      'personnel': [for (final p in _personnel) {...p}],
      'soignants': const <Fiche>[],
      'souscripteurs': const <Fiche>[],
      'couverturesAssurance': const <Fiche>[],
      'garanties': const <Fiche>[],
      'conventionsVisites': const <Fiche>[],
      'consultations': [for (final c in consultations) {...c}],
      'constantes': const <Fiche>[],
      'factures': const <Fiche>[],
      'pieces': const <Fiche>[],
      'ecritures': const <Fiche>[],
      'taches': const <Fiche>[],
      'fileAttente': const <Fiche>[],
      'tiersPayeurs': const <Fiche>[],
      'facturesTiers': const <Fiche>[],
    }, 'POSTE', {...(jsonDecode(File('test/fixtures/jeu_reference/referentiels.json').readAsStringSync()) as Map).cast<String, Object?>()});

Map<String, Object?> _spec(Magasin m, String code) => m.collection('specialites').actives.firstWhere((f) => f['code'] == code);

Map<String, Object?> _consultation(String id, String specialite, String date, {Map<String, Object?> reponses = const {}, String patient = '1'}) => {
      'id': id,
      'statut': 'terminee',
      'reference': 'REF-$id',
      'patientCode': 'P-TEST-$patient',
      'patientId': 'PAT-T$patient',
      'patient': 'PATIENT-TEST N$patient',
      'medecin': 'Praticien Test Un',
      'specialite': specialite,
      'type': specTypeConsultation,
      'date': date,
      'diagnostic': 'Diagnostic de test $id',
      'reponses': reponses,
    };

void main() {
  setUpAll(chargerPolices);
  tearDown(ToastsSigh.viderPourTests);

  group('praticiens : le personnel RH en poste, jamais un agent sorti', () {
    test('un agent sorti n’est ni proposé par sa fonction, ni rattaché, ni retrouvé', () {
      final m = _magasin();
      final kine = {..._spec(m, 'kinesitherapie'), 'fonctionsPraticiens': ['kinesitherapeute']};
      final ids = [for (final p in praticiensDe(m, kine)) p['id']];
      expect(ids, contains('PER-T2'));
      expect(ids, isNot(contains('PER-T5')), reason: 'statut d’emploi « sorti »');
      expect(ids, isNot(contains('PER-T6')), reason: 'date de sortie écrite');
      final rattache = {..._spec(m, 'kinesitherapie'), 'praticiens': ['PER-T5']};
      expect([for (final p in praticiensDe(m, rattache)) p['id']], isNot(contains('PER-T5')));
      expect(praticienChoisi(m, _spec(m, 'cardiologie'), 'PER-T6').id, isNull);
    });
  });

  group('le référentiel des spécialités : pilotage', () {
    cas('quatre cartes, la ligne de synthèse comparée, le groupe de taxe lu et le statut ; une fiche inactive reste au référentiel', (t) async {
      final m = _magasin(consultations: [_consultation('CON-A', 'cardiologie', '2026-08-10T09:00')]);
      final uro = _spec(m, 'urologie');
      m.collection('specialites').archiver(uro['id']);
      await ouvrir(t, m, 'm2-specialites', role: 'admin');
      expect(find.text('Spécialités actives'), findsOneWidget);
      expect(find.text('Consultations du mois'), findsOneWidget);
      expect(find.byKey(const Key('spec:synthese')), findsOneWidget);
      expect(find.text('Inactive'), findsWidgets);
      expect(find.text('GROUPE DE TAXE'), findsWidgets, reason: 'en-tête de colonne (capitales)');
      expect(find.text('À régler (comptable)'), findsWidgets, reason: 'aucun groupe réglé : dit, jamais supposé');
      expect(find.byKey(const Key('spec:affecter:cardiologie')), findsOneWidget);
      expect(find.byKey(const Key('spec:tarif-centre:cardiologie')), findsOneWidget);
    });

    cas('sans le droit d’écrire, affecter et configurer sont absents', (t) async {
      final m = _magasin();
      await ouvrir(t, m, 'm2-specialites', role: 'infirmier');
      expect(find.byKey(const Key('spec:affecter:cardiologie')), findsNothing);
      expect(find.byKey(const Key('spec:tarif-centre:cardiologie')), findsNothing);
    });
  });

  group('le socle commun du poste', () {
    cas('l’alerte clinique du dossier est en tête ; le compte rendu se valide puis se verrouille', (t) async {
      final m = _magasin(consultations: [_consultation('CON-N1', 'neurologie', '2026-08-10T09:00', reponses: {'glasgow_y': 4, 'glasgow_v': 4, 'glasgow_m': 6})]);
      await ouvrir(t, m, 'spec-neurologie-consultation', role: 'medecin');
      await toucher(t, find.text('Diagnostic de test CON-N1').first);
      expect(find.byKey(const Key('spec:alerte-clinique')), findsOneWidget);
      expect(find.textContaining('ALLERGIES : Amoxicilline'), findsWidgets);
      expect(find.byKey(const Key('spec:constantes')), findsOneWidget);
      expect(find.byKey(const Key('spec:prescrire')), findsOneWidget);
      expect(find.textContaining('14 / 15'), findsOneWidget, reason: 'Glasgow calculé de ses trois axes');
      await toucher(t, find.byKey(const Key('spec:cr-valider')));
      final f = m.collection('consultations').parId('CON-N1')!;
      expect(specCrValide(f), isTrue);
      expect(f['validePar'], isNotEmpty);
      await toucher(t, find.text('Diagnostic de test CON-N1').first);
      expect(find.byKey(const Key('spec:cr-valider')), findsNothing, reason: 'un compte rendu validé est verrouillé');
      expect(find.byKey(const Key('spec:cr-modifier')), findsNothing);
      expect(find.byKey(const Key('spec:statut-cr')), findsOneWidget);
    });
  });

  group('garde-fous médicaux validés par la Direction (08/12/2026)', () {
    for (final (spec, code, valeur) in const [('urologie', 'psa', 5.2), ('endocrinologie', 'hba1c', 8.1), ('ophtalmologie', 'tension_od', 24)]) {
      // Validations du 08/12/2026 (registre VM-02) : la mention dit « adopté par la Direction, à contresigner par le médecin chef ».
      cas('$spec : le seuil est dit, avec la mention « adopté par la Direction, à contresigner par le médecin chef »', (t) async {
        final m = _magasin(consultations: [_consultation('CON-S', spec, '2026-08-10T09:00', reponses: {code: valeur})]);
        await ouvrir(t, m, 'spec-$spec-consultation', role: 'medecin');
        await toucher(t, find.text('Diagnostic de test CON-S').first);
        expect(find.textContaining('adopté par la Direction, à contresigner par le médecin chef'), findsWidgets);
        expect(find.textContaining('au-dessus du seuil'), findsWidgets);
      });
    }

    cas('pédiatrie : courbes de l’OMS et calendrier vaccinal non embarqués, dits « à fournir » (aucune donnée inventée)', (t) async {
      final m = _magasin(consultations: [_consultation('CON-P', 'pediatrie', '2026-08-10T09:00', patient: '2', reponses: {'poids': 12, 'taille': 85})]);
      await ouvrir(t, m, 'spec-pediatrie-consultation', role: 'medecin');
      await toucher(t, find.text('Diagnostic de test CON-P').first);
      expect(find.textContaining('Courbes de croissance de l’OMS : à fournir'), findsOneWidget);
      expect(find.textContaining('Calendrier vaccinal national (PEV) : à fournir'), findsOneWidget);
    });

    cas('pédiatrie : la consultation s’enregistre sans aucune dose proposée par le logiciel ; avec la dose saisie, le produit est exact', (t) async {
      final m = _magasin();
      await ouvrir(t, m, 'spec-pediatrie-consultation', role: 'medecin');
      await toucher(t, find.text('Nouvelle consultation').first);
      await choisir(t, 'patientCode', 'P-TEST-2 — PATIENT-TEST N2');
      await saisir(t, 'q_poids', '12');
      await saisir(t, 'q_poso_produit', 'Paracétamol');
      await saisir(t, 'q_poso_mgkg', '60');
      await saisir(t, 'diagnostic', 'Fièvre');
      await toucher(t, find.text('Enregistrer la consultation').last);
      final c = m.collection('consultations').toutes.single;
      expect((c['reponses'] as Map)['poso_mgkg'], 60, reason: 'la dose est celle saisie');
      await toucher(t, find.text('Fièvre').first);
      expect(find.textContaining('720 mg par jour'), findsOneWidget, reason: '12 kg × 60 mg/kg');
    });
  });

  group('pédiatrie sécurisée', () {
    cas('l’aide de posologie est bloquée par l’allergie du dossier : refus nommé, rien n’est écrit', (t) async {
      final m = _magasin();
      await ouvrir(t, m, 'spec-pediatrie-consultation', role: 'medecin');
      await toucher(t, find.text('Nouvelle consultation').first);
      await choisir(t, 'patientCode', 'P-TEST-1 — PATIENT-TEST N1');
      await saisir(t, 'q_poids', '12');
      await saisir(t, 'q_poso_produit', 'Amoxicilline sirop');
      await saisir(t, 'q_poso_mgkg', '50');
      await saisir(t, 'diagnostic', 'Otite');
      await toucher(t, find.text('Enregistrer la consultation').last);
      expect(find.textContaining('ALLERGIE_PATIENT'), findsWidgets);
      expect(m.collection('consultations').toutes, isEmpty);
    });
  });

  group('séances sous accord préalable de l’assurance', () {
    cas('l’accord épuisé refuse la séance suivante (nommé) ; le compteur se lit au détail', (t) async {
      final m = _magasin(consultations: [
        _consultation('CON-K1', 'kinesitherapie', '2026-08-10T09:00', reponses: {'region': 'Genou', 'seances_prevues': 10, 'seances_accordees': 2, 'accord_reference': 'ACC-T1'}),
        _consultation('CON-K2', 'kinesitherapie', '2026-08-12T09:00', reponses: {'region': 'Genou'}),
      ]);
      await ouvrir(t, m, 'spec-kinesitherapie-consultation', role: 'medecin');
      expect(find.byKey(const Key('spec:pointer')), findsOneWidget);
      await toucher(t, find.text('Nouveau bilan').first);
      await choisir(t, 'patientCode', 'P-TEST-1 — PATIENT-TEST N1');
      await saisir(t, 'q_region', 'Genou');
      await saisir(t, 'diagnostic', 'Rééducation');
      await toucher(t, find.text('Enregistrer la consultation').last);
      expect(find.textContaining('ACCORD_M9_EPUISE'), findsWidgets);
      expect(m.collection('consultations').toutes.length, 2, reason: 'rien n’est écrit');
    });
  });
}
