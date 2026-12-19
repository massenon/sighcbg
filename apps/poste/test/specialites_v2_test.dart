import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/modules/m2/sp_commun.dart' show praticiensDe, optionsPraticiens, praticienChoisi;
import 'package:sigh_poste/modules/m2/sp_travail.dart' show entreprisesClientes;

import 'aide_polices.dart';
import 'aide_qualite.dart' show ouvrir, toucher, saisir, choisir, cas, aujourdhui;

/// SPÉCIALITÉS ET MÉDECINE DU TRAVAIL, DEUXIÈME LOT (07/12/2026) : les praticiens viennent de la liste partagée (RH, sans filtre de fonction écrit en dur) et se mémorisent
/// par leur identifiant ; les aides de calcul naissent des OUTILS de la fiche ; les séances épuisées se renouvellent ; la facture groupée à l'entreprise passe par le circuit des
/// factures à un tiers, jamais deux fois. Les données sont FICTIVES et posées ici (aucun nom propre, aucun jeu de clinique) : le test vaut pour tout établissement.
Map<String, Object?> _patient(int n) =>
    {'id': 'PAT-T$n', 'code': 'P-TEST-$n', 'nom': 'PATIENT-TEST', 'prenom': 'N$n', 'sexe': n.isEven ? 'F' : 'M', 'statut': 'actif', 'souscripteurId': 'ENT-T1'};

final _personnel = <Map<String, Object?>>[
  {'id': 'PER-T1', 'nomComplet': 'Praticien Test Un', 'fonction': 'medecin', 'poste': 'Médecin', 'statut': 'actif'},
  {'id': 'PER-T2', 'nomComplet': 'Rééducateur Test', 'fonction': 'kinesitherapeute', 'poste': 'Kinésithérapeute', 'statut': 'actif'},
  {'id': 'PER-T3', 'nomComplet': 'Gestionnaire Test', 'fonction': 'rh', 'poste': 'Ressources humaines', 'statut': 'actif'},
  {'id': 'PER-T4', 'nomComplet': 'Soignant Test', 'fonction': 'infirmier', 'poste': 'Infirmier', 'statut': 'actif'},
];

Magasin _magasin({List<Map<String, Object?>> consultations = const [], List<Map<String, Object?>> factures = const []}) => Magasin({
      'audit': const <Fiche>[],
      'specialites': specFichesDeBase(),
      'patients': [for (var i = 1; i <= 3; i++) _patient(i)],
      'personnel': [for (final p in _personnel) {...p}],
      'soignants': const <Fiche>[],
      'souscripteurs': [
        {'id': 'ENT-T1', 'statut': 'actif', 'nom': 'ENTREPRISE-TEST', 'categorie': 'entreprise', 'actesExclus': <Object?>[], 'produitsExclus': <Object?>[], 'accordPrealable': <Object?>[]}
      ],
      'couverturesAssurance': const <Fiche>[],
      'garanties': const <Fiche>[],
      'conventionsVisites': const <Fiche>[],
      'consultations': [for (final c in consultations) {...c}],
      'constantes': [
        {'id': 'CST-T1', 'statut': 'actif', 'patientCode': 'P-TEST-1', 'patientId': 'PAT-T1', 'dateHeure': '2026-08-16T08:30', 'temperature': 37.2, 'pouls': 78, 'poids': 70}
      ],
      'factures': [for (final f in factures) {...f}],
      'pieces': const <Fiche>[],
      'ecritures': const <Fiche>[],
      'taches': const <Fiche>[],
      'fileAttente': const <Fiche>[],
      'tiersPayeurs': const <Fiche>[],
      'facturesTiers': const <Fiche>[],
    }, 'POSTE', {...(jsonDecode(File('test/fixtures/jeu_reference/referentiels.json').readAsStringSync()) as Map).cast<String, Object?>()});

Map<String, Object?> _spec(Magasin m, String code) => m.collection('specialites').actives.firstWhere((f) => f['code'] == code);

void main() {
  setUpAll(chargerPolices);
  tearDown(ToastsSigh.viderPourTests);

  group('les praticiens de la spécialité : la liste partagée, par identifiant', () {
    test('sans rattachement : les prescripteurs (capacité lue), jamais l’agent administratif ni un filtre de fonction écrit en dur', () {
      final m = _magasin();
      final ids = [for (final p in praticiensDe(m, _spec(m, 'cardiologie'))) p['id']];
      expect(ids, contains('PER-T1'));
      expect(ids, isNot(contains('PER-T3')));
      expect(ids, isNot(contains('PER-T4')), reason: 'l’infirmier ne prescrit pas');
      expect([for (final o in optionsPraticiens(m, _spec(m, 'cardiologie'))) o.valeur], contains('PER-T1'), reason: 'la valeur de la liste est l’identifiant');
    });

    test('la fiche admet une fonction (donnée) ou rattache un agent : le kinésithérapeute paraît', () {
      final m = _magasin();
      final kine = {..._spec(m, 'kinesitherapie'), 'fonctionsPraticiens': ['kinesitherapeute']};
      expect([for (final p in praticiensDe(m, kine)) p['id']], containsAll(['PER-T1', 'PER-T2']));
      final rattache = {..._spec(m, 'kinesitherapie'), 'praticiens': ['PER-T2']};
      expect([for (final p in praticiensDe(m, rattache)) p['id']], ['PER-T2']);
    });

    test('le choix se lit par l’identifiant, et par le nom pour une fiche écrite avant', () {
      final m = _magasin();
      final s = _spec(m, 'cardiologie');
      expect(praticienChoisi(m, s, 'PER-T1'), (nom: 'Praticien Test Un', id: 'PER-T1'));
      expect(praticienChoisi(m, s, 'Praticien Test Un'), (nom: 'Praticien Test Un', id: 'PER-T1'));
    });
  });

  group('la consultation de spécialité', () {
    cas('urologie : le score IPSS naît de l’outil de la fiche, les constantes de l’accueil sont en tête, le praticien est mémorisé par son identifiant', (t) async {
      final m = _magasin();
      await ouvrir(t, m, 'spec-urologie-consultation', role: 'medecin');
      await toucher(t, find.text('Nouvelle consultation').first);
      await choisir(t, 'patientCode', 'P-TEST-1 — PATIENT-TEST N1');
      for (final c in specItemsIpss) {
        await saisir(t, 'q_$c', '2');
      }
      await saisir(t, 'diagnostic', 'Troubles mictionnels');
      await toucher(t, find.text('Enregistrer la consultation').last);
      final c = m.collection('consultations').toutes.single;
      expect(c['medecinId'], 'PER-T1');
      expect(c['medecin'], 'Praticien Test Un');
      await toucher(t, find.text('Troubles mictionnels').first);
      expect(find.byKey(const Key('spec:constantes')), findsOneWidget);
      expect(find.textContaining('37.2 °C'), findsWidgets);
      expect(find.textContaining('14 / 35 — Symptômes modérés'), findsOneWidget);
      expect(find.byKey(const Key('spec:prescrire')), findsOneWidget);
    });

    cas('kinésithérapie : les séances prescrites épuisées, la séance suivante est refusée et nommée ; le renouvellement ouvre une série', (t) async {
      Map<String, Object?> seance(String id, String date, {int? prevues}) => {
            'id': id,
            'statut': 'terminee',
            'patientCode': 'P-TEST-1',
            'patientId': 'PAT-T1',
            'patient': 'PATIENT-TEST N1',
            'specialite': 'kinesitherapie',
            'type': specTypeConsultation,
            'date': date,
            'diagnostic': 'Rééducation',
            'reponses': {'region': 'Genou', if (prevues != null) 'seances_prevues': prevues},
          };
      final m = _magasin(consultations: [seance('CON-T1', '2026-08-10T09:00', prevues: 2), seance('CON-T2', '2026-08-12T09:00')]);
      await ouvrir(t, m, 'spec-kinesitherapie-consultation', role: 'medecin');
      // « Nouveau bilan » pour une spécialité à séances (Spécification Spécialités, 08/12/2026).
      await toucher(t, find.text('Nouveau bilan').first);
      await choisir(t, 'patientCode', 'P-TEST-1 — PATIENT-TEST N1');
      await saisir(t, 'q_region', 'Genou');
      await saisir(t, 'diagnostic', 'Rééducation');
      await toucher(t, find.text('Enregistrer la consultation').last);
      expect(find.textContaining('SEANCES_EPUISEES'), findsWidgets);
      expect(m.collection('consultations').toutes.length, 2, reason: 'rien n’est écrit');
      await saisir(t, 'q_seances_prevues', '4');
      await toucher(t, find.text('Enregistrer la consultation').last);
      final nouvelle = m.collection('consultations').toutes.firstWhere((x) => !'${x['id']}'.startsWith('CON-T'));
      expect((nouvelle['reponses'] as Map)['seance'], 1, reason: 'la nouvelle série commence à la séance 1');
    });
  });

  group('la facture groupée à l’entreprise (INT-FIN-02)', () {
    Map<String, Object?> visite(String id, String facture) => {
          'id': id,
          'statut': 'terminee',
          'patientCode': 'P-TEST-1',
          'patientId': 'PAT-T1',
          'patient': 'PATIENT-TEST N1',
          'specialite': 'medecine-travail',
          'type': specTypeMedecineTravail,
          'entrepriseId': 'ENT-T1',
          'entreprise': 'ENTREPRISE-TEST',
          'date': '2026-08-15T09:00',
          'aptitude': 'Apte',
          'diagnostic': 'Apte',
          'factureId': facture,
        };
    Map<String, Object?> facture(String id, String numero) => {
          'id': id,
          'numero': numero,
          'statut': 'actif',
          'type': specTypeMedecineTravail,
          'patientId': 'PAT-T1',
          'patient': 'PATIENT-TEST N1',
          'patientCode': 'P-TEST-1',
          'montantTTC': 15000,
          'lignes': [
            {'id': 'L1', 'designation': 'Visite médicale périodique', 'montant': 15000, 'quantite': 1, 'prixUnitaire': 15000}
          ],
        };

    cas('les visites réalisées partent sur UNE facture à un tiers, à la fiche de tiers liée à l’entreprise ; une seconde demande ne refacture rien', (t) async {
      final m = _magasin(consultations: [visite('CON-V1', 'FAC-T1'), visite('CON-V2', 'FAC-T2')], factures: [facture('FAC-T1', 'F-T-1'), facture('FAC-T2', 'F-T-2')]);
      await ouvrir(t, m, 'm2-mdt-visites', role: 'admin');
      await toucher(t, find.text('Facturer l’entreprise').first);
      await choisir(t, 'entrepriseId', '${entreprisesClientes(m).single['nom']}');
      await toucher(t, find.text('Proposer la facture groupée').last);
      final ft = m.collection('facturesTiers').actives.single;
      expect(ft['statut'], 'brouillon');
      expect((ft['lignes'] as List).length, 2);
      expect(ft['base'], 30000);
      final tiers = m.collection('tiersPayeurs').actives.single;
      expect([tiers['type'], tiers['souscripteurId'], tiers['nom']], ['entreprise', 'ENT-T1', 'ENTREPRISE-TEST']);
      for (final id in ['CON-V1', 'CON-V2']) {
        expect(m.collection('consultations').parId(id)!['factureTiersId'], ft['id']);
      }
      ToastsSigh.viderPourTests();
      await toucher(t, find.text('Facturer l’entreprise').first);
      await choisir(t, 'entrepriseId', '${entreprisesClientes(m).single['nom']}');
      await toucher(t, find.text('Proposer la facture groupée').last);
      expect(find.textContaining('MDT_RIEN_A_FACTURER'), findsWidgets);
      expect(m.collection('facturesTiers').actives.length, 1, reason: 'jamais facturer deux fois une visite');
    });

    cas('sans le geste réservé, la commande est absente', (t) async {
      final m = _magasin(consultations: [visite('CON-V1', 'FAC-T1')], factures: [facture('FAC-T1', 'F-T-1')]);
      await ouvrir(t, m, 'm2-mdt-visites', role: 'medecin');
      expect(find.text('Facturer l’entreprise'), findsNothing);
      expect(aujourdhui.year, 2026);
    });
  });
}
