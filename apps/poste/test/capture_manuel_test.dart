import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart' show AccParametresHachage, DroitsGestes, agentDemonstration, blocPosteOperateur, blocPosteAnesthesie, VersementSaisi, creerFicheAide, epRoleFileul, epRoleMere;
import 'aide_session_caisse.dart';
import 'package:sigh_poste/donnees/base_portable_poste.dart';
import 'package:sigh_poste/donnees/cle_clinique_poste.dart';
import 'package:sigh_poste/donnees/maj_poste.dart';
import 'package:sigh_poste/donnees/parcours_caisse.dart' show encaisserFacture;
import 'package:sigh_poste/donnees/bloc_programmation_poste.dart' show BlocProgrammationPoste;
import 'package:sigh_poste/donnees/modeles_rapports_poste.dart' show ModelesRapportsPoste;
import 'package:sigh_poste/donnees/persistance.dart';
import 'package:sigh_poste/import/selecteurs_import.dart' show FichierChoisi, SelecteursImport;
import 'package:sigh_poste/donnees/session_caisse_poste.dart' show SessionCaissePoste;
import 'package:sigh_poste/mere/client_mere.dart' show Appareil, CodeReprise;
import 'package:sigh_poste/modules/mere/mrd_reprise_poste.dart' show SourceReprise, sourceRepriseInjectee;
import 'package:sigh_poste/core/config_poste.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/core/identifiants.dart';
import 'package:sigh_poste/core/parametres_poste.dart';
import 'package:sigh_poste/core/service_installation.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/main.dart';
import 'package:sigh_poste/modules/auth/acc_session.dart';
import 'package:sigh_poste/modules/m12/cpc_commun.dart' show amorcerExercices;
import 'package:sigh_poste/shell/coque.dart';

import 'aide_polices.dart';
import 'controle_noms_manuel_test.dart' show nomsReels, trouves;
import 'mere_sms_test.dart' show Source;
import 'package:sigh_poste/modules/mere/mrb_source.dart' show mrbSourceInjectee, mrbIntervalle;

/// CAPTURES DU MANUEL D'UTILISATION (docs/manuels/src/utilisateur) : ouvre les écrans clés du poste sur le jeu de démonstration et écrit, pour chacun,
/// un PNG et un JSON des repères (rectangles des boutons, des clés et des onglets) qui servent à placer les flèches automatiquement.
/// Sur demande seulement : `SIGH_CAPTURES=/chemin flutter test test/capture_manuel_test.dart`.
final String? _sortie = Platform.environment['SIGH_CAPTURES'];
final _donnees = DonneesNavigation.depuisDossier();
final _le = DateTime(2026, 11, 16, 10);
final _nomsReels = nomsReels();
const _taille = Size(1440, 900);

typedef Geste = Future<void> Function(WidgetTester t);

/// AUCUNE personne réelle à l'image (même remplacement que capture_admin_test.dart) : le jeu LIVRÉ porte les vrais agents de la clinique ; leurs noms et
/// prénoms sont remplacés PARTOUT (personnel, comptes, planning, présences, signatures, auteurs de pièces, journal…) par « AGENTnn Démo » avant le rendu.
/// La dénomination de la clinique, elle, reste. Le contrôle `controle_noms_manuel_test.dart` vérifie qu'aucun nom ne subsiste dans les repères ni le manuel.
Magasin anonymiser(Magasin m, List<String> collections) {
  final remplacements = <String, String>{};
  var i = 0;
  for (final p in m.collection('personnel').toutes) {
    i++;
    final nom = '${p['nom'] ?? ''}', prenom = '${p['prenom'] ?? ''}';
    final n = 'AGENT${i.toString().padLeft(2, '0')}';
    if ('${p['nomComplet'] ?? ''}'.isNotEmpty) remplacements['${p['nomComplet']}'] = '$n Démo';
    if (nom.isNotEmpty && prenom.isNotEmpty) {
      remplacements['$prenom $nom'] = 'Démo $n';
      remplacements['$nom $prenom'] = '$n Démo';
    }
    if (prenom.length >= 3) remplacements[prenom] = 'Démo';
    if (nom.length >= 3 && nom != 'BAGUIDI') remplacements[nom] = n;
  }
  final cles = remplacements.keys.toList()..sort((a, b) => b.length.compareTo(a.length));
  String neutre(String s) {
    for (final k in cles) {
      s = s.replaceAll(k, remplacements[k]!);
    }
    return s;
  }

  for (final nom in collections) {
    final c = m.collection(nom);
    if (c.toutes.isEmpty) continue;
    final avant = jsonEncode(c.toutes);
    final apres = neutre(avant);
    if (apres != avant) c.remplacerContenu([for (final f in (jsonDecode(apres) as List)) (f as Map).cast<String, Object?>()]);
  }
  return m;
}

/// Le registre des patients vidé (aucune fiche) : le tableau vide propose l'import.
void _viderPatients(Magasin m) => m.collection('patients').remplacerContenu(const []);

/// Un patient archivé qui a de l'activité (factures, consultations) : la suppression définitive est REFUSÉE, le refus dit qui s'en sert.
void _archiverUnPatient(Magasin m) => m.collection('patients').archiver(m.collection('patients').actives.first['id']);

/// Un patient D'EXEMPLE archivé, sans aucune activité : la suppression définitive ouvre sa fenêtre de confirmation (avertissement, motif obligatoire).
void _patientArchiveSansActivite(Magasin m) => m.collection('patients').ajouterSansJournal({
      'id': 'PAT-EXEMPLE',
      'code': 'CBG/999/26',
      'nom': 'EXEMPLE',
      'prenom': 'Patient',
      'sexe': 'F',
      'statut': 'archive',
      'statutAvantArchivage': 'actif',
      'fictif': true,
    });

/// Une description de poste D'EXEMPLE (aucun contenu d'une clinique réelle) : le formulaire s'ouvre prérempli et l'impression montre les quatre parties.
void _ficheDePosteExemple(Magasin m) => m.collection('fichesPoste').remplacerContenu([
      {
        'id': 'FDP-EXEMPLE',
        'statut': 'actif',
        'intitule': 'Poste d’exemple',
        'archivage': 'EX-001',
        'elaboration': '2026-11-01',
        'rattachement': 'Service d’exemple',
        'niveauN': 'Exécutant',
        'niveauSup': 'Responsable du service',
        'niveauInf': 'Agents du service',
        'statutTitulaire': 'Employé',
        'textes': 'Convention collective\nContrat de travail',
        'resume': 'Exemple de description de poste : contrôler, superviser, rendre compte.',
        'missions': [
          {
            'mission': 'Contrôler le personnel',
            'activites': ['Contrôler l’exécution des soins prescrits', 'Vérifier le remplissage des registres', 'Surveiller les retards et les absences'],
            'indicateurs': ['100 % des registres sont contrôlés chaque mois', '95 % des retards constatés sont notifiés']
          },
          {
            'mission': 'Participer aux soins',
            'activites': ['Faire la visite des patients avec les médecins'],
            'indicateurs': ['Une visite par jour et par service']
          },
        ],
        'relationsInternesEntites': 'Direction\nSecteur soins',
        'relationsInternesMoyens': 'Contacts physiques\nMails',
        'relationsExternesEntites': 'Zone sanitaire\nUsagers',
        'relationsExternesMoyens': 'Courriers',
        'environnementLieux': 'Clinique\nSecteur soins',
        'environnementMoyens': 'Mobilier de bureau\nOrdinateur\nImprimante',
        'diplomes': 'Diplôme d’État',
        'savoirFaire': 'Expérience de deux ans\nMaîtrise des textes réglementaires',
        'savoirEtre': 'Respect de la hiérarchie\nCourtoisie avec les usagers',
        'missionsAcompleter': false,
        'redigee': true,
        'fictif': true,
      }
    ]);

/// DONNÉES FICTIVES DE DÉMONSTRATION des écrans des lots 1 et 2 (captures 300 à 345, 10/12/2026) : ces écrans lisent des collections créées À L'USAGE, absentes du
/// jeu livré comme du jeu de référence (`Magasin.collectionsDuJeu`) ; sans elles, leurs captures montrent un tableau vide. Les fiches sont posées EN MÉMOIRE, pour
/// la capture seulement (rien n'est écrit dans le jeu) : patients, séjours, produits, lots, analyses et assureurs sont pris dans le jeu chargé ; agents « AGENTnn
/// Démo » ; numéros de lot et de bon inventés ; dates autour de l'horloge de la capture (16/11/2026).
void _demoEcrans(Magasin m) {
  Map<String, Object?> ident(Map<String, Object?> p) => {'patientId': p['id'], 'patientCode': p['code'], 'patient': '${p['nom']} ${p['prenom']}'};
  void poser(String col, List<Map<String, Object?>> fiches) {
    final c = m.collection(col);
    for (final f in fiches) {
      c.ajouterSansJournal({'statut': 'actif', ...f, 'fictif': true}, notifier: false);
    }
  }

  const service = {'A': 'Aile A — Médecine', 'B': 'Aile B — Maternité', 'C': 'Aile C — VIP', 'D': 'Aile D — VVIP'};
  final patients = m.collection('patients').actives;
  if (patients.isEmpty) return;
  final admissions = m.collection('admissions').actives;
  final enCours = admissions.where((a) => a['statut'] == 'en_cours').toList();
  final hospitalises = {for (final a in enCours) a['patientId']};
  final libres = patients.where((p) => !hospitalises.contains(p['id'])).toList();
  final femmes = libres.where((p) => p['sexe'] == 'F').toList();
  final hommes = libres.where((p) => p['sexe'] != 'F').toList();
  Map<String, Object?> f(int i) => femmes.isEmpty ? libres[i % libres.length] : femmes[i % femmes.length];
  Map<String, Object?> h(int i) => hommes.isEmpty ? libres[i % libres.length] : hommes[i % hommes.length];
  final sejour = enCours.isNotEmpty ? enCours.first : null;
  Map<String, Object?> duSejour() => sejour == null
      ? const {}
      : {
          'admissionId': sejour['id'],
          'patientId': sejour['patientId'],
          'patient': sejour['patient'],
          'patientCode': sejour['patientCode'],
          'lit': sejour['lit'],
          'service': service['${sejour['lit'] ?? ''}'.isEmpty ? 'A' : '${sejour['lit']}'[0]] ?? 'Aile A — Médecine',
        };

  // M2 — Venues du jour (tickets de la file d'aujourd'hui), tri à l'arrivée, urgences, maladies à déclaration obligatoire, vaccinations, maladies chroniques.
  poser('fileAttente', [
    {'id': 'FIL-DEMO-1', 'numero': 'C001', 'poste': 'consultation', 'posteLabel': 'Consultation', ...ident(h(0)), 'priorite': 'ordre_arrivee', 'motif': 'Consultation', 'praticien': 'AGENT04 Démo', 'arriveeLe': '2026-11-16T07:45:00.000', 'etat': 'clos', 'etape': 'clos', 'serviLe': '2026-11-16T08:05:00.000'},
    {'id': 'FIL-DEMO-2', 'numero': 'C002', 'poste': 'consultation', 'posteLabel': 'Consultation', ...ident(f(0)), 'priorite': 'ordre_arrivee', 'motif': 'Fièvre', 'praticien': 'AGENT04 Démo', 'arriveeLe': '2026-11-16T08:15:00.000', 'etat': 'servi', 'serviLe': '2026-11-16T08:40:00.000'},
    {'id': 'FIL-DEMO-3', 'numero': 'C003', 'poste': 'consultation', 'posteLabel': 'Consultation', ...ident(h(1)), 'priorite': 'rdv', 'motif': 'Contrôle', 'arriveeLe': '2026-11-16T09:10:00.000', 'etat': 'attente', 'etape': 'constantes'},
    {'id': 'FIL-DEMO-4', 'numero': 'C004', 'poste': 'consultation', 'posteLabel': 'Consultation', ...ident(f(1)), 'priorite': 'ordre_arrivee', 'motif': 'Douleurs abdominales', 'arriveeLe': '2026-11-16T09:35:00.000', 'etat': 'attente'},
  ]);
  poser('trisArrivee', [
    {'id': 'TRI-DEMO-1', 'numero': 'TRI-2026-11-16-1', 'dateHeure': '2026-11-16T08:50:00.000', ...ident(h(2)), 'motif': 'Douleur thoracique', 'signes': ['Douleur intense'], 'grossesse': false, 'priorite': 'urgent', 'prioriteGrille': 'urgent', 'orientationProposee': 'urgences', 'statut': 'oriente', 'orientation': 'urgences', 'orienteLe': '2026-11-16T08:55:00.000', 'orientePar': 'AGENT06 Démo', 'agent': 'AGENT06 Démo', 'reevaluations': []},
    {'id': 'TRI-DEMO-2', 'numero': 'TRI-2026-11-16-2', 'dateHeure': '2026-11-16T09:05:00.000', ...ident(f(2)), 'motif': 'Fièvre et vomissements', 'signes': ['Forte fièvre', 'Vomissements répétés'], 'grossesse': false, 'priorite': 'urgent', 'prioriteGrille': 'urgent', 'orientationProposee': 'urgences', 'statut': 'en_attente', 'agent': 'AGENT06 Démo', 'reevaluations': []},
    {'id': 'TRI-DEMO-3', 'numero': 'TRI-2026-11-16-3', 'dateHeure': '2026-11-16T09:40:00.000', ...ident(f(3)), 'motif': 'Contractions', 'signes': ['Grossesse avec saignement ou contractions'], 'grossesse': true, 'priorite': 'urgent', 'prioriteGrille': 'urgent', 'orientationProposee': 'maternite', 'statut': 'en_attente', 'agent': 'AGENT06 Démo', 'reevaluations': []},
  ]);
  poser('passagesUrgences', [
    {'id': 'URG-DEMO-1', 'numero': 'URG-2026-0001', 'dateHeure': '2026-11-16T06:50:00.000', ...ident(h(3)), 'motif': 'Crise convulsive', 'priorite': 'urgence_vitale', 'box': 'Salle de déchocage', 'medecin': 'AGENT04 Démo', 'prisEnChargeLe': '2026-11-16T06:55:00.000', 'soins': [{'dateHeure': '2026-11-16T07:00:00.000', 'acte': 'Voie veineuse, glycémie capillaire', 'agent': 'AGENT05 Démo'}], 'decision': 'hospitalisation', 'decisionLe': '2026-11-16T07:40:00.000', 'decisionPar': 'AGENT04 Démo', 'destination': 'Aile A — Médecine', 'agent': 'AGENT05 Démo'},
    {'id': 'URG-DEMO-2', 'numero': 'URG-2026-0002', 'dateHeure': '2026-11-16T08:55:00.000', ...ident(h(2)), 'motif': 'Douleur thoracique', 'priorite': 'urgent', 'box': 'Box 1', 'triId': 'TRI-DEMO-1', 'medecin': 'AGENT04 Démo', 'prisEnChargeLe': '2026-11-16T09:10:00.000', 'soins': [{'dateHeure': '2026-11-16T09:15:00.000', 'acte': 'Oxygène 3 L/min', 'agent': 'AGENT05 Démo'}], 'agent': 'AGENT05 Démo'},
    {'id': 'URG-DEMO-3', 'numero': 'URG-2026-0003', 'dateHeure': '2026-11-16T09:30:00.000', ...ident(f(4)), 'motif': 'Plaie de la main', 'priorite': 'non_urgent', 'box': 'Box 2', 'soins': [], 'agent': 'AGENT05 Démo'},
  ]);
  poser('declarationsMdo', [
    {'id': 'MDO-DEMO-1', 'numero': 'MDO-2026-0001', 'dateHeure': '2026-11-16T09:30:00.000', ...ident(h(4)), 'maladie': 'Méningite', 'classification': 'suspect', 'dateDebutSignes': '2026-11-14', 'service': 'Médecine', 'declarePar': 'AGENT04 Démo'},
    {'id': 'MDO-DEMO-2', 'numero': 'MDO-2026-0002', 'dateHeure': '2026-11-16T08:10:00.000', ...ident(f(5)), 'maladie': 'Rougeole', 'classification': 'probable', 'dateDebutSignes': '2026-11-12', 'service': 'Médecine', 'declarePar': 'AGENT04 Démo', 'transmiseLe': '2026-11-16T09:00:00.000', 'transmisePar': 'AGENT04 Démo', 'moyenTransmission': 'Téléphone'},
    {'id': 'MDO-DEMO-3', 'numero': 'MDO-2026-0003', 'dateHeure': '2026-11-16T09:45:00.000', ...ident(h(5)), 'maladie': 'Choléra', 'service': 'Médecine', 'declarePar': 'AGENT04 Démo'},
  ]);
  poser('vaccinations', [
    {'id': 'VAC-DEMO-1', ...ident(f(6)), 'vaccin': 'Tétanos-diphtérie (Td)', 'dose': '1re dose', 'statut': 'fait', 'date': '2026-10-20', 'lot': 'TD-DEMO-114', 'rappel': '2026-11-20', 'agent': 'AGENT06 Démo', 'saisieLe': '2026-10-20T09:00:00.000'},
    {'id': 'VAC-DEMO-2', ...ident(h(6)), 'vaccin': 'Hépatite B', 'dose': '2e dose', 'statut': 'fait', 'date': '2026-10-05', 'lot': 'HB-DEMO-208', 'rappel': '2026-11-05', 'agent': 'AGENT06 Démo', 'saisieLe': '2026-10-05T10:00:00.000'},
    {'id': 'VAC-DEMO-3', ...ident(f(7)), 'vaccin': 'Fièvre jaune (VAA)', 'dose': 'Dose unique', 'statut': 'fait', 'date': '2026-11-16', 'lot': 'VAA-DEMO-031', 'agent': 'AGENT06 Démo', 'saisieLe': '2026-11-16T08:30:00.000'},
    {'id': 'VAC-DEMO-4', ...ident(h(7)), 'vaccin': 'Rage', 'dose': '1re dose', 'statut': 'reporte', 'motif': 'Vaccin en rupture', 'rappel': '2026-11-23', 'agent': 'AGENT06 Démo', 'saisieLe': '2026-11-16T09:00:00.000'},
  ]);
  poser('suivisChroniques', [
    {'id': 'CHR-DEMO-1', ...ident(h(8)), 'maladie': 'Hypertension artérielle', 'medecin': 'AGENT04 Démo', 'prochaineVisite': '2026-11-27', 'etat': 'actif', 'inscritLe': '2026-09-10T10:00:00.000', 'inscritPar': 'AGENT04 Démo'},
    {'id': 'CHR-DEMO-2', ...ident(f(8)), 'maladie': 'Diabète', 'medecin': 'AGENT04 Démo', 'prochaineVisite': '2026-12-15', 'etat': 'actif', 'inscritLe': '2026-08-20T10:00:00.000', 'inscritPar': 'AGENT04 Démo'},
    {'id': 'CHR-DEMO-3', ...ident(f(9)), 'maladie': 'Drépanocytose', 'medecin': 'AGENT04 Démo', 'prochaineVisite': '2026-07-15', 'etat': 'actif', 'inscritLe': '2026-06-01T09:00:00.000', 'inscritPar': 'AGENT04 Démo'},
  ]);

  // M3 — Soins infirmiers du séjour en cours : transmissions, évaluations, bilan hydrique, transfert demandé.
  if (sejour != null) {
    poser('transmissionsInfirmieres', [
      {'id': 'TRM-DEMO-1', ...duSejour(), 'garde': 'Nuit', 'cible': 'Douleur', 'donnees': 'EVA 6 à 2 h', 'actions': 'Antalgique prescrit administré', 'resultats': 'EVA 3 à 3 h', 'dateHeure': '2026-11-16T03:00:00.000', 'auteur': 'AGENT05 Démo', 'validee': true, 'valideeLe': '2026-11-16T06:30:00.000', 'valideePar': 'AGENT05 Démo'},
      {'id': 'TRM-DEMO-2', ...duSejour(), 'garde': 'Matin', 'cible': 'Respiration', 'donnees': 'SpO2 93 % à l’air', 'actions': 'Oxygène 2 L/min', 'resultats': 'SpO2 97 %', 'dateHeure': '2026-11-16T07:30:00.000', 'auteur': 'AGENT05 Démo', 'validee': false},
    ]);
    poser('evaluationsInfirmieres', [
      {'id': 'EVI-DEMO-1', ...duSejour(), 'grille': 'eva', 'score': 7, 'dateHeure': '2026-11-16T08:00:00.000', 'auteur': 'AGENT05 Démo'},
      {'id': 'EVI-DEMO-2', ...duSejour(), 'grille': 'braden', 'score': 11, 'dateHeure': '2026-11-14T08:00:00.000', 'auteur': 'AGENT05 Démo'},
      {'id': 'EVI-DEMO-3', ...duSejour(), 'grille': 'chute', 'score': 30, 'dateHeure': '2026-11-16T08:10:00.000', 'auteur': 'AGENT05 Démo'},
    ]);
    poser('bilansHydriques', [
      {'id': 'BHY-DEMO-1', ...duSejour(), 'debut': '2026-11-16T06:00:00.000', 'mouvements': [
        {'sens': 'entree', 'nature': 'Perfusion NaCl 0,9 %', 'volume': 1500, 'dateHeure': '2026-11-16T06:00:00.000', 'agent': 'AGENT05 Démo'},
        {'sens': 'entree', 'nature': 'Boissons', 'volume': 300, 'dateHeure': '2026-11-16T08:00:00.000', 'agent': 'AGENT05 Démo'},
        {'sens': 'sortie', 'nature': 'Diurèse', 'volume': 400, 'dateHeure': '2026-11-16T09:00:00.000', 'agent': 'AGENT05 Démo'},
        {'sens': 'sortie', 'drainId': 'DR1', 'volume': 120, 'dateHeure': '2026-11-16T09:00:00.000', 'agent': 'AGENT05 Démo'},
      ], 'drains': [
        {'id': 'DR1', 'type': 'Redon', 'site': 'Abdominal droit', 'poseLe': '2026-11-16T06:10:00.000', 'agent': 'AGENT05 Démo'}
      ], 'clos': false},
    ]);
    poser('transfertsServices', [
      {'id': 'TSV-DEMO-1', ...duSejour(), 'serviceOrigine': duSejour()['service'], 'litOrigine': sejour['lit'], 'serviceDestination': 'Aile C — VIP', 'litDestination': 'C1 LIT1', 'motif': 'Demande de chambre individuelle', 'dateHeure': '2026-11-16T09:15:00.000', 'etat': 'demande', 'demandePar': 'AGENT05 Démo'},
    ]..forEach((t) => t..remove('lit')..remove('service')));
  }

  // M4 — Salle de naissance (partogrammes OUVERTS), hospitalisation prénatale, suites de couches, avortements, SAA, demandes d'imagerie de la maternité.
  final litsOccupes = {for (final a in enCours) a['lit']};
  final litsB = [for (final l in ['B1 LIT1', 'B1 LIT2', 'B2 LIT1', 'B2 LIT2', 'B3 LIT1', 'B3 LIT2']) if (!litsOccupes.contains(l)) l];
  String litB(int i) => litsB.isEmpty ? 'B1 LIT1' : litsB[i % litsB.length];
  poser('partogrammes', [
    {'id': 'PAR-DEMO-1', 'reference': 'PARTO-DEMO-1', ...ident(f(10)), 'gestite': 3, 'parite': 2, 'debut': '2026-11-16T05:00:00.000', 'accoucheur': 'AGENT07 Démo', 'lit': 'Salle de travail 1', 'mesures': [
      {'heure': 0, 'dilatation': 4, 'descente': 4, 'bdf': 140, 'contractions': 3, 'ta': '12/7', 'pouls': 84, 'liquide': 'C'},
      {'heure': 2, 'dilatation': 5, 'descente': 3, 'bdf': 132, 'contractions': 3, 'ta': '12/8', 'pouls': 88, 'liquide': 'C'},
      {'heure': 4, 'dilatation': 6, 'descente': 3, 'bdf': 100, 'contractions': 4, 'ta': '13/8', 'pouls': 92, 'liquide': 'M'},
    ], 'clos': false},
    {'id': 'PAR-DEMO-2', 'reference': 'PARTO-DEMO-2', ...ident(f(11)), 'gestite': 1, 'parite': 0, 'debut': '2026-11-16T08:30:00.000', 'accoucheur': 'AGENT07 Démo', 'lit': 'Salle de travail 2', 'mesures': [
      {'heure': 0, 'dilatation': 5, 'descente': 4, 'bdf': 144, 'contractions': 3, 'ta': '11/7', 'pouls': 80, 'liquide': 'I', 'dateHeure': '2026-11-16T08:30:00.000'},
      {'heure': 1, 'dilatation': 6, 'descente': 3, 'bdf': 138, 'contractions': 4, 'ta': '11/7', 'pouls': 82, 'liquide': 'C', 'dateHeure': '2026-11-16T09:30:00.000'},
    ], 'clos': false},
  ]);
  poser('admissions', [
    {'id': 'ADM-DEMO-MAT1', 'statut': 'en_cours', ...ident(f(12)), 'lit': litB(0), 'chambre': litB(0).split(' ').first, 'typeChambre': 'standard', 'dateEntree': '2026-11-14', 'motifHospitalisation': 'hta', 'gravite': 'severe', 'termeSA': 32, 'medecinResponsable': 'AGENT04 Démo', 'diagnosticEntree': 'Pré-éclampsie', 'service': 'maternite', 'origine': 'maternite', 'categorieMaternite': 'prenatal', 'priseEnCharge': 'plus_8h', 'reference': 'H-DEMO-1', 'pancarte': [
      {'tas': 160, 'tad': 105, 'temperature': 37.2, 'pouls': 88, 'proteinurie': '++', 'maf': 'Présents', 'bdcf': 140, 'soin': 'Sulfate de magnésium', 'dateHeure': '2026-11-16T06:00:00.000', 'par': 'AGENT07 Démo'}
    ]},
    {'id': 'ADM-DEMO-MAT2', 'statut': 'en_cours', ...ident(f(13)), 'lit': litB(1), 'chambre': litB(1).split(' ').first, 'typeChambre': 'standard', 'dateEntree': '2026-11-15', 'motifHospitalisation': 'map', 'gravite': 'moderee', 'termeSA': 30, 'medecinResponsable': 'AGENT04 Démo', 'diagnosticEntree': 'Menace d’accouchement prématuré', 'service': 'maternite', 'origine': 'maternite', 'categorieMaternite': 'prenatal', 'priseEnCharge': 'plus_8h', 'reference': 'H-DEMO-2'},
  ]);
  poser('suitesCouches', [
    {'id': 'SDC-DEMO-1', 'etat': 'en_cours', 'accouchementRef': 'ACC-DEMO-1', ...ident(f(14)), 'entree': '2026-11-13T07:10:00.000', 'voie': 'Voie basse', 'type': 'Eutocique', 'pertes': 250, 'sortiePrevue': '2026-11-16', 'surveillances': [
      {'tas': 120, 'tad': 75, 'temperature': 37.0, 'dateHeure': '2026-11-16T07:00:00.000', 'par': 'AGENT07 Démo', 'avisMedical': ''}
    ]},
    {'id': 'SDC-DEMO-2', 'etat': 'en_cours', 'accouchementRef': 'ACC-DEMO-2', ...ident(f(15)), 'entree': '2026-11-14T22:40:00.000', 'voie': 'Césarienne', 'type': 'Césarienne', 'pertes': 600, 'sortiePrevue': '2026-11-19', 'surveillances': [
      {'tas': 150, 'tad': 95, 'temperature': 38.4, 'alerteFievre': true, 'alerteHta': true, 'dateHeure': '2026-11-16T08:00:00.000', 'par': 'AGENT07 Démo', 'avisMedical': ''}
    ]},
    {'id': 'SDC-DEMO-3', 'etat': 'sortie', 'accouchementRef': 'ACC-DEMO-3', ...ident(f(16)), 'entree': '2026-11-10T03:15:00.000', 'voie': 'Voie basse', 'type': 'Eutocique', 'pertes': 300, 'sortiePrevue': '2026-11-13', 'sortieLe': '2026-11-13T11:00:00.000', 'sortiePar': 'AGENT07 Démo', 'surveillances': []},
  ]);
  poser('avortements', [
    {'id': 'AVT-DEMO-1', ...ident(f(17)), 'dateAdmission': '2026-11-10', 'termeSA': 10, 'gestite': 2, 'parite': 1, 'type': 'spontane', 'etatAdmission': 'incomplet', 'traitement': 'Aspiration manuelle intra-utérine', 'complication': '', 'issue': 'guerie', 'pfProposee': true, 'pfAcceptee': true, 'numeroOrdre': '0001/26', 'age': 27},
    {'id': 'AVT-DEMO-2', ...ident(f(18)), 'dateAdmission': '2026-11-14', 'termeSA': 12, 'gestite': 4, 'parite': 2, 'type': 'provoque_non_securise', 'etatAdmission': 'septique', 'traitement': 'Antibiothérapie, curetage', 'complication': 'Infection', 'issue': 'referee', 'pfProposee': true, 'pfAcceptee': false, 'numeroOrdre': '0002/26', 'age': 19},
  ]);
  poser('soinsApresAvortement', [
    {'id': 'SAA-DEMO-1', 'avortementId': 'AVT-DEMO-1', 'numeroOrdre': '0001/26', ...ident(f(17)), 'stabilisation': true, 'antibiotiques': true, 'antalgiques': true, 'methode': 'amiu', 'antiDFait': false, 'depistageIstVih': true, 'counselingPf': true, 'methodePf': 'implanon', 'statutSortie': 'en_soins', 'groupeSanguin': 'O-', 'antiDRequis': true},
    {'id': 'SAA-DEMO-2', 'avortementId': 'AVT-DEMO-2', 'numeroOrdre': '0002/26', ...ident(f(18)), 'stabilisation': true, 'antibiotiques': true, 'antalgiques': true, 'methode': 'curetage', 'antiDFait': false, 'depistageIstVih': true, 'counselingPf': false, 'statutSortie': 'en_soins', 'groupeSanguin': 'A+', 'antiDRequis': false},
  ]);
  final sexeDe = {for (final p in patients) p['id']: p['sexe']};
  final imagerieFemmes = m.collection('demandesImagerie').actives.where((d) => sexeDe[d['patientId']] == 'F').take(2).toList();
  poser('demandesImagerieMaternite', [
    for (final (i, d) in imagerieFemmes.indexed)
      {'id': 'DIM-DEMO-${i + 1}', 'patientId': d['patientId'], 'patientCode': d['patientCode'], 'patient': d['patient'], 'examenCode': d['examenCode'], 'examen': d['examen'], 'prescripteur': 'AGENT07 Démo', 'urgent': false, 'indication': 'Suivi de grossesse', 'date': '${d['dateHeure'] ?? '2026-11-14'}'.substring(0, 10), 'demandeIds': [d['id']]},
    {'id': 'DIM-DEMO-9', ...ident(f(19)), 'examenCode': 'IMG-ECHO-OBS', 'examen': 'Échographie obstétricale', 'prescripteur': 'AGENT07 Démo', 'urgent': true, 'indication': 'Métrorragies du troisième trimestre', 'date': '2026-11-16', 'demandeIds': <String>[]},
  ]);

  // M5 — Contrôle qualité (une série par automate) et bordereaux de sous-traitance.
  final analyses = m.collection('analyses').actives;
  final ana = analyses.where((a) => '${a['categorie']}' == 'Biochimie').firstOrNull ?? (analyses.isEmpty ? null : analyses.first);
  if (ana != null) {
    final cq = <Map<String, Object?>>[];
    const valeurs = [10.2, 9.8, 10.6, 11.1, 10.4, 11.6];
    for (final (i, v) in valeurs.indexed) {
      cq.add({'id': 'CQ-DEMO-${i + 1}', 'automate': 'Automate de biochimie', 'analyseCode': ana['code'], 'analyse': ana['designation'], 'niveau': 'Normal', 'lot': 'QC-DEMO-2611', 'cible': 10.0, 'ecartType': 0.5, 'valeur': v, 'dateHeure': '2026-11-${(11 + i).toString().padLeft(2, '0')}T08:30:00.000', 'auteur': 'AGENT08 Démo'});
    }
    cq.add({'id': 'CQ-DEMO-7', 'automate': 'Automate de biochimie', 'analyseCode': ana['code'], 'analyse': ana['designation'], 'niveau': 'Haut', 'lot': 'QC-DEMO-2612', 'cible': 25.0, 'ecartType': 1.0, 'valeur': 28.4, 'dateHeure': '2026-11-16T08:40:00.000', 'auteur': 'AGENT08 Démo', 'decision': 'rejete', 'decisionLe': '2026-11-16T09:00:00.000', 'decisionPar': 'AGENT08 Démo', 'decisionMotif': 'Recalibrage de l’automate'});
    poser('controlesQualiteLabo', cq);
  }
  final demandes = m.collection('demandesAnalyses').actives.take(3).toList();
  Map<String, Object?> ligne(Map<String, Object?> d) => {'demandeId': d['id'], 'reference': d['reference'], 'analyseCode': d['analyseCode'], 'analyse': d['analyse'], 'patientCode': d['patientCode']};
  if (demandes.length >= 3) {
    poser('bordereauxSousTraitance', [
      {'id': 'BST-DEMO-1', 'numero': 'BST-2026-0001', 'dateHeure': '2026-11-05T09:00:00.000', 'partenaire': 'Laboratoire partenaire (fictif)', 'demandeIds': [demandes[0]['id']], 'lignes': [ligne(demandes[0])], 'preparePar': 'AGENT08 Démo', 'envoyeLe': '2026-11-05T11:00:00.000', 'envoyePar': 'AGENT08 Démo'},
      {'id': 'BST-DEMO-2', 'numero': 'BST-2026-0002', 'dateHeure': '2026-11-12T09:00:00.000', 'partenaire': 'Laboratoire partenaire (fictif)', 'demandeIds': [demandes[1]['id']], 'lignes': [ligne(demandes[1])], 'preparePar': 'AGENT08 Démo', 'envoyeLe': '2026-11-12T10:30:00.000', 'envoyePar': 'AGENT08 Démo'},
      {'id': 'BST-DEMO-3', 'numero': 'BST-2026-0003', 'dateHeure': '2026-11-02T09:00:00.000', 'partenaire': 'Laboratoire partenaire (fictif)', 'demandeIds': [demandes[2]['id']], 'lignes': [ligne(demandes[2])], 'preparePar': 'AGENT08 Démo', 'envoyeLe': '2026-11-02T10:00:00.000', 'envoyePar': 'AGENT08 Démo', 'recuLe': '2026-11-09', 'date': '2026-11-09', 'referenceResultat': 'RES-DEMO-0917', 'resultats': {'${demandes[2]['id']}': 'Résultat rendu par le partenaire'}, 'recuPar': 'AGENT08 Démo', 'viseLe': '2026-11-09T15:00:00.000', 'visePar': 'AGENT08 Démo'},
    ]);
  }

  // M6, M7 — Demandes des services, kits d'urgence, rappel de lot (lot bloqué), retours fournisseurs.
  final produits = m.collection('produits').actives.take(4).toList();
  if (produits.length >= 4) {
    Map<String, Object?> art(Map<String, Object?> p, int q) => {'produitId': p['id'], 'produit': p['designation'], 'unite': p['unite'], 'quantite': q};
    poser('dotations', [
      {'id': 'DOT-DEMO-1', 'date': '2026-11-16T08:00:00.000', 'service': 'Maternité', 'prescripteur': 'AGENT07 Démo', 'observation': '', 'urgence': 'urgente', 'lignes': [art(produits[0], 20), art(produits[1], 10)], 'statutDotation': 'en_attente', 'demandePar': 'AGENT07 Démo'},
      {'id': 'DOT-DEMO-2', 'date': '2026-11-15T10:00:00.000', 'service': 'Hospitalisation', 'prescripteur': 'AGENT04 Démo', 'observation': '', 'urgence': 'normale', 'lignes': [art(produits[2], 30)], 'statutDotation': 'en_attente', 'demandePar': 'AGENT05 Démo'},
    ]);
    poser('kitsUrgence', [
      {'id': 'KIT-DEMO-1', 'nom': 'Kit urgences n°1', 'lieu': 'Urgences', 'composition': [art(produits[0], 10), art(produits[1], 5), art(produits[3], 4)], 'controles': [
        {'date': '2026-11-10T09:00:00.000', 'par': 'AGENT09 Démo', 'manquants': [{'produitId': produits[1]['id'], 'produit': produits[1]['designation'], 'quantite': 2, 'motif': 'manquant'}]}
      ], 'dateHeure': '2026-10-01T08:00:00.000', 'creePar': 'AGENT09 Démo'},
      {'id': 'KIT-DEMO-2', 'nom': 'Kit maternité', 'lieu': 'Maternité', 'composition': [art(produits[2], 6), art(produits[3], 2)], 'controles': [
        {'date': '2026-11-14T09:00:00.000', 'par': 'AGENT09 Démo', 'manquants': []}
      ], 'dateHeure': '2026-10-01T08:00:00.000', 'creePar': 'AGENT09 Démo'},
      {'id': 'KIT-DEMO-3', 'nom': 'Kit bloc opératoire', 'lieu': 'Bloc opératoire', 'composition': [art(produits[0], 5)], 'controles': [
        {'date': '2026-09-20T09:00:00.000', 'par': 'AGENT09 Démo', 'manquants': []}
      ], 'dateHeure': '2026-09-01T08:00:00.000', 'creePar': 'AGENT09 Démo'},
    ]);
    final lots = m.collection('lots');
    final lot = lots.actives.where((l) => l['produitId'] == produits[3]['id']).firstOrNull;
    if (lot != null) {
      lots.remplacerContenu([
        for (final l in lots.toutes) l['id'] == lot['id'] ? {...l, 'bloque': true, 'motifBlocage': 'Rappel RAL-2026-0001', 'bloquePar': 'AGENT09 Démo', 'bloqueLe': '2026-11-12T10:00:00.000'} : l
      ]);
    }
    poser('rappelsLots', [
      {'id': 'RAL-DEMO-1', 'produitId': produits[3]['id'], 'produit': produits[3]['designation'], 'lots': [lot?['numeroLot'] ?? 'LOT-DEMO-01'], 'source': 'fabricant', 'sourceLibelle': 'Fabricant', 'dateRappel': '2026-11-12', 'reference': 'AVIS-DEMO-17', 'motif': 'Défaut de conditionnement signalé par le fabricant', 'numero': 'RAL-2026-0001', 'dateHeure': '2026-11-12T09:00:00.000', 'declarePar': 'AGENT09 Démo'},
      {'id': 'RAL-DEMO-2', 'produitId': produits[2]['id'], 'produit': produits[2]['designation'], 'lots': ['LOT-DEMO-02'], 'source': 'autorite', 'sourceLibelle': 'Autorité', 'dateRappel': '2026-11-15', 'reference': 'AVIS-DEMO-21', 'motif': 'Retrait préventif demandé par l’autorité', 'numero': 'RAL-2026-0002', 'dateHeure': '2026-11-15T09:00:00.000', 'declarePar': 'AGENT09 Démo'},
    ]);
    final fournisseurs = {for (final f in m.collection('fournisseurs').actives) '${f['code']}': '${f['nom']}'};
    Map<String, Object?> fr(Map<String, Object?> p) => {'fournisseurCode': '${p['fournisseur'] ?? ''}', 'fournisseur': fournisseurs['${p['fournisseur']}'] ?? 'Fournisseur de démonstration'};
    num cump(Map<String, Object?> p) => (p['cump'] as num?) ?? 0;
    poser('retoursFournisseurs', [
      {'id': 'RTF-DEMO-1', 'numero': 'RTF-2026-0001', 'dateHeure': '2026-11-08T10:00:00.000', ...fr(produits[0]), 'motif': 'perime', 'motifLibelle': 'Périmé', 'produitId': produits[0]['id'], 'produit': produits[0]['designation'], 'lot': 'LOT-DEMO-03', 'quantite': 50, 'valeur': 50 * cump(produits[0]), 'preparePar': 'AGENT09 Démo', 'expedieLe': '2026-11-09T09:00:00.000', 'expediePar': 'AGENT09 Démo'},
      {'id': 'RTF-DEMO-2', 'numero': 'RTF-2026-0002', 'dateHeure': '2026-11-13T10:00:00.000', ...fr(produits[3]), 'motif': 'rappel', 'motifLibelle': 'Rappel', 'produitId': produits[3]['id'], 'produit': produits[3]['designation'], 'lot': lot?['numeroLot'] ?? 'LOT-DEMO-01', 'quantite': 20, 'valeur': 20 * cump(produits[3]), 'preparePar': 'AGENT09 Démo', 'rappelId': 'RAL-DEMO-1'},
      {'id': 'RTF-DEMO-3', 'numero': 'RTF-2026-0003', 'dateHeure': '2026-10-20T10:00:00.000', ...fr(produits[1]), 'motif': 'non_conforme', 'motifLibelle': 'Non conforme', 'produitId': produits[1]['id'], 'produit': produits[1]['designation'], 'lot': 'LOT-DEMO-04', 'quantite': 10, 'valeur': 10 * cump(produits[1]), 'preparePar': 'AGENT09 Démo', 'expedieLe': '2026-10-21T09:00:00.000', 'expediePar': 'AGENT09 Démo', 'avoirLe': '2026-11-02', 'avoirReference': 'AV-DEMO-551', 'avoirMontant': 10 * cump(produits[1]), 'avoirPar': 'AGENT10 Démo'},
    ]);
  }

  // M8 — Cautions : versée pour le séjour en cours, à rendre pour un patient sorti.
  Map<String, Object?> caution(String id, Map<String, Object?> p, int montant, String date, {bool restitution = false}) => {
        'id': id, 'numero': 'MVC-DEMO-$id', 'sens': restitution ? 'remboursement' : 'alimentation', 'nature': 'operation_libre',
        'categorie': restitution ? 'restitution_caution' : 'caution_hospitalisation', 'categorieLibelle': restitution ? 'Restitution de caution' : 'Caution d’hospitalisation',
        'entree': !restitution, 'montant': montant, 'sessionId': 'SES-DEMO', 'utilisateur': 'AGENT10 Démo', 'auteur': 'AGENT10 Démo', 'caissier': 'AGENT10 Démo',
        'motif': restitution ? 'Restitution du solde' : 'Caution du séjour', 'compteContrepartie': '419100', 'patientOperationId': p['patientId'] ?? p['id'],
        'patientOperation': p['patient'] ?? '${p['nom']} ${p['prenom']}', 'date': date, 'dateHeure': '${date}T09:00:00.000',
      };
  poser('mouvementsCaisse', [
    if (sejour != null) caution('MVC-DEMO-1', sejour, 50000, '2026-11-04'),
    caution('MVC-DEMO-2', h(9), 30000, '2026-11-02'),
    caution('MVC-DEMO-3', h(10), 40000, '2026-10-28'),
    caution('MVC-DEMO-4', h(10), 40000, '2026-11-03', restitution: true),
  ]);

  // M9 — Accords préalables : deux en attente, un validé à échéance proche.
  final assureurs = m.collection('assureurs').actives.take(2).toList();
  if (assureurs.isNotEmpty) {
    Map<String, Object?> ass(int i) => {'assureur': assureurs[i % assureurs.length]['code'], 'assureurNom': assureurs[i % assureurs.length]['nom']};
    poser('bonsPriseEnCharge', [
      {'id': 'BPC-DEMO-1', 'numeroBon': 'AP-DEMO-0001', ...ass(0), ...ident(h(11)), 'objet': 'Hospitalisation', 'montantEstime': 150000, 'tauxValide': 80, 'observations': '', 'statutBon': 'en_attente', 'creePar': 'AGENT11 Démo', 'creeLe': '2026-11-14'},
      {'id': 'BPC-DEMO-2', 'numeroBon': 'AP-DEMO-0002', ...ass(1), ...ident(f(20)), 'objet': 'Échographie obstétricale', 'montantEstime': 25000, 'tauxValide': 70, 'observations': '', 'statutBon': 'en_attente', 'creePar': 'AGENT11 Démo', 'creeLe': '2026-11-15'},
      {'id': 'BPC-DEMO-3', 'numeroBon': 'AP-DEMO-0003', ...ass(0), ...ident(h(12)), 'objet': 'Intervention chirurgicale', 'validiteDu': '2026-11-01', 'validiteAu': '2026-11-20', 'montantEstime': 400000, 'tauxValide': 80, 'observations': '', 'statutBon': 'validee', 'decideLe': '2026-11-03', 'decidePar': 'AGENT11 Démo', 'creePar': 'AGENT11 Démo', 'creeLe': '2026-11-02'},
    ]);
  }

  // M13 — Événements indésirables.
  poser('evenementsIndesirables', [
    {'id': 'EIN-DEMO-1', 'numero': 'EIN-2026-0001', 'type': 'chute', 'typeLibelle': 'Chute', 'gravite': 'modere', 'graviteLibelle': 'Modéré', 'service': 'Hospitalisation', 'dateEvenement': '2026-11-15', 'description': 'Chute d’un patient en se levant la nuit, sans témoin.', 'mesures': 'Examen clinique, barrières posées.', 'dateHeure': '2026-11-15T07:10:00.000', 'declarePar': 'AGENT05 Démo'},
    {'id': 'EIN-DEMO-2', 'numero': 'EIN-2026-0002', 'type': 'medicament', 'typeLibelle': 'Médicament', 'gravite': 'grave', 'graviteLibelle': 'Grave', 'service': 'Maternité', 'dateEvenement': '2026-11-12', 'description': 'Dose administrée différente de la dose prescrite, détectée à la relève.', 'dateHeure': '2026-11-12T15:00:00.000', 'declarePar': 'AGENT07 Démo', 'analyse': 'Prescription manuscrite peu lisible.', 'analyseLe': '2026-11-13T10:00:00.000', 'analysePar': 'AGENT04 Démo'},
    {'id': 'EIN-DEMO-3', 'numero': 'EIN-2026-0003', 'type': 'materiel', 'typeLibelle': 'Matériel', 'gravite': 'mineur', 'graviteLibelle': 'Mineur', 'service': 'Laboratoire', 'dateEvenement': '2026-11-05', 'description': 'Centrifugeuse arrêtée en cours de cycle.', 'dateHeure': '2026-11-05T11:00:00.000', 'declarePar': 'AGENT08 Démo', 'analyse': 'Fusible défectueux.', 'analyseLe': '2026-11-05T14:00:00.000', 'analysePar': 'AGENT08 Démo', 'action': 'Remplacement du fusible', 'responsable': 'AGENT08 Démo', 'echeance': '2026-11-06', 'actionLe': '2026-11-05T15:00:00.000', 'actionPar': 'AGENT08 Démo', 'conclusion': 'Appareil remis en service.', 'closLe': '2026-11-06T09:00:00.000', 'closPar': 'AGENT08 Démo'},
  ]);
}

class _Cap {
  const _Cap(this.nom, this.ecran,
      {this.role = 'admin', this.gestes = const [], this.session, this.jeuDeTest = false, this.taille = _taille, this.mode = ModePoste.fileul, this.posteNeuf = false, this.preparer});

  /// Prépare le magasin avant l'écran (données FICTIVES de démonstration : plan de travail, valeurs d'attente, vacations à valider).
  final FutureOr<void> Function(Magasin m)? preparer;

  /// Taille logique de la fenêtre (les écrans longs — configuration fiscale, planning individuel — se photographient en hauteur).
  final Size taille;
  final ModePoste mode;

  /// Un poste NEUF (aucun compte) dont l'assistant d'installation est attaché : premier lancement, première installation, rejoindre une clinique.
  final bool posteNeuf;

  /// Quelques files (dispensation, file d'attente, comptes rendus en cours) sont vides dans le jeu livré : ces captures lisent le jeu de test.
  final bool jeuDeTest;
  final String nom;
  final String? ecran;
  final String role;
  final List<Geste> gestes;
  final SessionPoste Function()? session;
}

Future<void> _pomper(WidgetTester t, [int n = 4]) async {
  for (var i = 0; i < n; i++) {
    await t.pump(const Duration(milliseconds: 120));
  }
}

Geste toucherCle(String cle) => (t) async {
      final f = find.byKey(Key(cle));
      if (f.evaluate().isEmpty) return;
      await t.tap(f.first, warnIfMissed: false);
      await _pomper(t);
    };

Geste toucherBouton(String libelle) => (t) async {
      final f = find.widgetWithText(BoutonSigh, libelle);
      if (f.evaluate().isEmpty) return;
      await t.ensureVisible(f.first);
      await t.pump();
      await t.tap(f.first, warnIfMissed: false);
      await _pomper(t, 6);
    };

Geste toucherTexte(String texte) => (t) async {
      final f = find.text(texte);
      if (f.evaluate().isEmpty) return;
      await t.tap(f.first, warnIfMissed: false);
      await _pomper(t, 6);
    };

Geste toucherIcone(String libelle) => (t) async {
      final f = find.byWidgetPredicate((w) => w is BoutonIcone && w.libelle == libelle);
      if (f.evaluate().isEmpty) return;
      await t.ensureVisible(f.first);
      await t.pump();
      await t.tap(f.first, warnIfMissed: false);
      await _pomper(t, 6);
    };

/// La [n]-ième icône d'action (à partir de 0) portant ce libellé : la ligne voulue d'un tableau dont la première n'est pas la bonne.
Geste toucherIconeN(String libelle, int n) => (t) async {
      final f = find.byWidgetPredicate((w) => w is BoutonIcone && w.libelle == libelle);
      if (f.evaluate().length <= n) return;
      await t.ensureVisible(f.at(n));
      await t.pump();
      await t.tap(f.at(n), warnIfMissed: false);
      await _pomper(t, 8);
    };

/// Fait défiler la page jusqu'au premier texte égal à [texte] (la carte d'un réglage loin dans la liste des paramètres).
Geste defilerVers(String texte) => (t) async {
      final f = find.text(texte);
      if (f.evaluate().isEmpty) return;
      await t.ensureVisible(f.first);
      await _pomper(t, 6);
    };

/// Laisse tourner les calculs asynchrones (hachage du mot de passe à la création du premier compte).
Geste attendre([int n = 8]) => (t) async {
      for (var i = 0; i < n; i++) {
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
        await t.pump(const Duration(milliseconds: 50));
      }
      await _pomper(t, 4);
    };

/// Un bouton du kit OU une icône d'action, désigné par son libellé.
Geste toucherLibelle(String libelle) => (t) async {
      if (find.widgetWithText(BoutonSigh, libelle).evaluate().isNotEmpty) return toucherBouton(libelle)(t);
      return toucherIcone(libelle)(t);
    };

/// Remplit un champ du kit (`kit:champ:<nom>`).
Geste champ(String nom, String texte) => (t) async {
      final f = find.descendant(of: find.byKey(Key('kit:champ:$nom')), matching: find.byType(TextField));
      if (f.evaluate().isEmpty) return;
      await t.enterText(f.first, texte);
      await _pomper(t, 2);
    };

/// Choisit une option d'une liste du kit (`kit:champ:<nom>`) : ouvre la liste puis touche le libellé.
Geste choisir(String nom, String libelle) => (t) async {
      final f = find.byKey(Key('kit:champ:$nom'));
      if (f.evaluate().isEmpty) return;
      final cible = find.descendant(of: f, matching: find.byWidgetPredicate((w) => w is DropdownButton || w is InkWell || w is GestureDetector));
      await t.tap(cible.evaluate().isEmpty ? f.first : cible.first, warnIfMissed: false);
      await _pomper(t, 6);
      final o = find.text(libelle);
      if (o.evaluate().isEmpty) return;
      await t.tap(o.last, warnIfMissed: false);
      await _pomper(t, 6);
    };

/// Ferme les modales ouvertes (touche Échap).
Geste fermerModales() => (t) async {
      for (var i = 0; i < 2; i++) {
        await t.sendKeyEvent(LogicalKeyboardKey.escape);
        await _pomper(t, 4);
      }
    };


/// Touche le premier widget dont la clé commence par [prefixe] (ligne d'un tableau dont l'identifiant est engendré : `aide:valider:<id>`).
Geste toucherClePrefixe(String prefixe) => (t) async {
      final f = find.byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key as ValueKey<String>).value.startsWith(prefixe));
      if (f.evaluate().isEmpty) return;
      await t.ensureVisible(f.first);
      await t.pump();
      await t.tap(f.first, warnIfMissed: false);
      await _pomper(t, 6);
    };

/// Une source SIMULÉE pour « Reprise d'un poste » : trois fileuls de démonstration (identifiants fictifs), un code d'exemple valable 15 minutes.
class _SourceRepriseDemo implements SourceReprise {
  @override
  Future<List<Appareil>> appareils() async => [
        Appareil(uuid: '3f9c1e7a-5b2d-4c68-9a10-7d2e8b6f4a01', etiquette: 'Accueil', role: 'fileul', etat: 'actif', dernierContact: _le.subtract(const Duration(minutes: 4)), derniereSeq: 118, deriveMs: 0),
        Appareil(uuid: 'b7d20c44-91ae-4f3b-8c55-0e6a1d93f2b8', etiquette: 'Caisse', role: 'fileul', etat: 'actif', dernierContact: _le.subtract(const Duration(minutes: 11)), derniereSeq: 342, deriveMs: 0),
        Appareil(uuid: '5a1e9d03-c2f7-4b6e-a8d4-39f0b7c15e62', etiquette: 'Ancien poste du laboratoire', role: 'fileul', etat: 'revoque', dernierContact: _le.subtract(const Duration(days: 9)), derniereSeq: 3, deriveMs: 0),
      ];
  @override
  Future<CodeReprise> emettre({required String uuid, required String etiquette}) async =>
      CodeReprise(code: 'ZQ7K3M9P');
}

/// Touche Entrée (la recherche globale ouvre la fiche du premier résultat).
Geste entree() => (t) async {
      await t.sendKeyEvent(LogicalKeyboardKey.enter);
      await _pomper(t, 8);
    };

/// Un billetage FICTIF : [n] billets de 10 000 FCFA et [p] de 500 FCFA (les identifiants des coupures sont lus du magasin).
Map<String, Object?> _billetage(Magasin m, {int n = 5, int p = 0}) {
  final r = <String, Object?>{};
  for (final c in SessionCaissePoste.coupures(m)) {
    if (c.valeur == 10000 && n > 0) r[c.id] = '$n';
    if (c.valeur == 500 && p > 0) r[c.id] = '$p';
  }
  return r;
}

/// La caisse du caissier courant OUVERTE, avec un fond reporté de 50 000 FCFA (billetage fictif).
void _caisseOuverte(Magasin m) {
  m.poserActeur(agentDemonstration('caissier', nom: 'Caissier')); // le même agent que la coque posera : la session lui appartient
  SessionCaissePoste.ouvrir(m, role: 'caissier', billetage: _billetage(m), maintenant: _le);
}

/// La caisse ouverte puis CLÔTURÉE seule, avec un écart de 1 000 FCFA en moins (en attente de validation).
void _caisseCloturee(Magasin m) {
  _caisseOuverte(m);
  final s = SessionCaissePoste.ouverte(m)!;
  SessionCaissePoste.cloturer(m, s, role: 'caissier', billetage: _billetage(m, n: 4, p: 9), maintenant: _le.add(const Duration(hours: 8)), motifEcart: 'Écart constaté au comptage de fin de journée (exemple).');
}

/// Un crédit patient FICTIF : un trop-perçu de 2 000 FCFA laissé au crédit du premier dossier.
void _creditPatient(Magasin m) {
  _caisseOuverte(m);
  final pid = '${m.collection('patients').toutes.first['id']}';
  SessionCaissePoste.conserverTropPercu(m, pid, role: 'caissier', montant: 2000, maintenant: _le, motif: 'Trop-perçu laissé au crédit (exemple).');
}

/// Deux salles d'opération FICTIVES (plage d'ouverture 08:00 à 16:00) et deux interventions programmées le 17/11/2026 (patients et agents du jeu livré, noms neutralisés).
void _blocProgramme(Magasin m) {
  final salles = m.collection('sallesBloc');
  final s1 = salles.inserer({'statut': 'actif', 'code': 'B1', 'libelle': 'Bloc 1', 'ouvertureDebut': '08:00', 'ouvertureFin': '16:00'}, prefixe: 'SAL').fiche;
  salles.inserer({'statut': 'actif', 'code': 'B2', 'libelle': 'Bloc 2', 'ouvertureDebut': '08:00', 'ouvertureFin': '16:00'}, prefixe: 'SAL');
  final agents = m.collection('personnel').toutes;
  final patients = m.collection('patients').actives;
  for (final (i, acte, heure) in [(0, 'Cure de hernie (exemple)', '09:00'), (1, 'Césarienne programmée (exemple)', '11:00')]) {
    BlocProgrammationPoste.programmer(m, role: 'admin', saisie: {
      'patientCode': patients[i]['code'],
      'acte': acte,
      'salleId': s1['id'],
      'date': '2026-11-17',
      'heure': heure,
      'dureeMinutes': 90,
      'urgence': false,
      'equipe': [
        {'personnelId': agents[0]['id'], 'poste': blocPosteOperateur},
        {'personnelId': agents[1]['id'], 'poste': blocPosteAnesthesie},
      ],
    });
  }
}

/// Un texte d'introduction FICTIF en texte riche (Delta : titre, gras, liste) pour le modèle de rapport « Rapport d'activité mensuel ».
String _introRiche() => jsonEncode([
      {'insert': 'Introduction'},
      {'insert': '\n', 'attributes': {'header': 2}},
      {'insert': 'Ce rapport présente '},
      {'insert': 'l’activité', 'attributes': {'bold': true}},
      {'insert': ' de la clinique pour la période ci-dessous.\n'},
      {'insert': 'Patients et consultations'},
      {'insert': '\n', 'attributes': {'list': 'bullet'}},
      {'insert': 'Hospitalisations'},
      {'insert': '\n', 'attributes': {'list': 'bullet'}},
    ]);

void _modeleRapportRiche(Magasin m) {
  ModelesRapportsPoste.modifier(m,
      role: 'direction',
      code: 'GRAINE-1',
      motif: 'Ajout d’un texte d’introduction (exemple)',
      nom: 'Rapport d’activité mensuel',
      destinataire: 'Direction',
      sections: ['activite', 'financier'],
      introRiche: _introRiche());
}

/// Les versions de démonstration du jeu livré sont datées du 17/11/2026, APRÈS l'horloge de la capture (16/11) : on les antidate, sinon une version importée « aujourd'hui » paraîtrait antérieure.
void _liasseAntidatee(Magasin m) {
  final col = m.collection('documentsFiscaux');
  for (final f in col.toutes) {
    col.mettreAJour(f['id'], {'importeLe': '2026-11-10'}, journaliser: false);
  }
}

void _repriseDemo(Magasin _) => sourceRepriseInjectee = _SourceRepriseDemo();

/// Une fiche d'aide FICTIVE, proposée par un autre compte (la validation exige une autre personne que l'auteur). [pro] : une fiche qui engage un professionnel (la check-liste du bloc).
void _ficheAideProposee(Magasin m, {bool pro = false}) {
  final r = creerFicheAide(
      saisie: {
        'type': 'aide',
        'titre': pro ? 'Exemple : la check-liste du bloc (texte d’illustration)' : 'Exemple : une procédure (texte d’illustration)',
        'motsCles': ['exemple'],
        'etapes': ['Première étape de l’exemple.', 'Deuxième étape de l’exemple.'],
        'questionAttendue': pro ? 94 : 58,
        if (pro) 'domainePro': 'bloc',
      },
      auteurId: 'U-REDACTEUR-DEMO',
      auteurNom: 'Rédacteur Démo',
      maintenant: _le,
      rolesConnus: const []);
  m.collection('fichesAide').inserer(r.fiche!, prefixe: 'FAI');
}

/// Ouvre la modale « Régler à partir d'une date » de la carte d'un réglage, repérée par son titre (le panneau des paramètres en porte une par réglage).
Geste reglerCarte(String titre) => (t) async {
      final carte = find.ancestor(of: find.text(titre), matching: find.byType(CarteSigh));
      if (carte.evaluate().isEmpty) return;
      final bouton = find.descendant(of: carte.first, matching: find.widgetWithText(BoutonSigh, 'Régler à partir d’une date'));
      if (bouton.evaluate().isEmpty) return;
      await t.ensureVisible(bouton.first);
      await t.pump();
      await t.tap(bouton.first, warnIfMissed: false);
      await _pomper(t, 6);
    };

/// Un poste RATTACHÉ à une mère (fileul) : ses validations et ses imports sont déposés, la mère les applique.
Future<void> _rattache(Magasin m) => ServiceInstallation.de(m).attacher(StockageMemoire(), const ParametresPoste(uuidPoste: 'poste-fileul-demo', rejoint: true));

const _secretDemo = 'Demonstration#Parakou26';

/// La création du premier administrateur sur un poste neuf (nom fictif), jusqu'à l'affichage du code de secours.
final _premierCompte = <Geste>[
  toucherCle('ins:premiere'),
  saisir('ins:nom', 'ADMINISTRATEUR Démonstration'),
  saisir('ins:identifiant', 'admin.demo'),
  saisir('ins:motdepasse', _secretDemo),
  saisir('ins:confirmation', _secretDemo),
  toucherCle('ins:creer'),
  attendre(),
];

/// Coche les [n] premières lignes d'un tableau du kit (case « Sélectionner la ligne »).
Geste cocherLignes(int n) => (t) async {
      final f = find.byWidgetPredicate((w) => w is Semantics && w.properties.label == 'Sélectionner la ligne');
      for (var i = 0; i < n && i < f.evaluate().length; i++) {
        await t.tap(f.at(i), warnIfMissed: false);
        await _pomper(t, 2);
      }
    };

Geste saisir(String cle, String texte) => (t) async {
      final f = find.byKey(Key(cle));
      if (f.evaluate().isEmpty) return;
      await t.enterText(f.first, texte);
      await _pomper(t, 2);
    };


/// Un plan de travail annuel FICTIF de l'exercice 2026, à l'état [etat] (brouillon, soumis, execution). Les actions d'abord : la garde du moteur refuse d'ajouter une action à un plan adopté.
void _semerPta(Magasin m, String etat) {
  amorcerExercices(m, _le);
  final actions = <Map<String, Object?>>[
    {'axe': 'sante_mere_enfant', 'objectif': 'Réduire les complications à l’accouchement', 'action': 'Former les sages-femmes à la partographie', 'resultatAttendu': 'Partogramme tenu à chaque accouchement',
      'indicateur': 'Sages-femmes formées', 'valeurDepart': 0, 'cibleValeur': 6, 'cibleUnite': 'agents', 'realiseValeur': 6, 'etat': 'realisee', 'calendrier': ['2026-01-01/2026-03-31'], 'responsable': 'Maternité', 'service': 'Maternité', 'budgetPrevu': 250000, 'sourceFinancement': 'fonds_propres', 'avancementMode': 'calcule'},
    {'axe': 'medicaments_consommables', 'objectif': 'Éviter les ruptures', 'action': 'Mettre en place l’inventaire trimestriel de la pharmacie', 'resultatAttendu': 'Quatre inventaires signés',
      'indicateur': 'Inventaires réalisés', 'valeurDepart': 0, 'cibleValeur': 4, 'cibleUnite': 'inventaires', 'realiseValeur': 2, 'etat': 'en_cours', 'calendrier': ['2026-01-01/2026-03-31', '2026-04-01/2026-06-30', '2026-07-01/2026-09-30', '2026-10-01/2026-12-31'], 'responsable': 'Pharmacie', 'service': 'Pharmacie', 'budgetPrevu': 120000, 'sourceFinancement': 'fonds_propres', 'avancementMode': 'calcule'},
    {'axe': 'finances_recouvrement', 'objectif': 'Réduire les créances anciennes', 'action': 'Relancer chaque mois les compagnies d’assurance', 'resultatAttendu': 'Créances de plus de 60 jours réduites de moitié',
      'indicateur': 'Taux de recouvrement', 'valeurDepart': 40, 'cibleValeur': 80, 'cibleUnite': '%', 'realiseValeur': 55, 'etat': 'en_cours', 'calendrier': ['2026-04-01/2026-06-30', '2026-07-01/2026-09-30'], 'responsable': 'Direction Administrative', 'service': 'Administration', 'budgetPrevu': 90000, 'sourceFinancement': 'assurances', 'avancementMode': 'calcule'},
    {'axe': 'systeme_information', 'objectif': 'Sécuriser les données', 'action': 'Former tous les agents au logiciel de gestion', 'resultatAttendu': 'Chaque agent sait ouvrir une session et saisir',
      'indicateur': 'Agents formés', 'valeurDepart': 0, 'cibleValeur': 30, 'cibleUnite': 'agents', 'realiseValeur': 0, 'etat': 'planifiee', 'calendrier': ['2026-10-01/2026-12-31'], 'responsable': 'Direction', 'service': 'Direction', 'budgetPrevu': 300000, 'sourceFinancement': 'partenaire', 'avancementMode': 'calcule'},
  ];
  for (final a in actions) {
    m.collection('planAnnuel').inserer({'statut': 'actif', 'exercice': 2026, 'planVersion': 1, ...a}, prefixe: 'PTA');
  }
  m.collection('plansTravail').inserer({
    'id': 'PTA-2026-V1',
    'statut': 'actif',
    'reference': 'PTA-2026-V1',
    'exercice': 2026,
    'version': 1,
    'etat': etat,
    if (etat == 'soumis') ...{'soumisPar': 'Démo AGENT90', 'soumisLe': '2026-11-10T09:00:00Z'},
    if (etat == 'execution') ...{'soumisPar': 'Démo AGENT90', 'soumisLe': '2026-01-05T09:00:00Z', 'adoptePar': 'Direction', 'adopteLe': '2026-01-15T09:00:00Z', 'motifAdoption': 'Comité de direction du 15 janvier'},
  });
}

/// Un agent aux valeurs d'attente (catégorie et numéro CNSS vides, salaire provisoire) : la fiche porte le bloc « Confirmer ».
void _agentAttente(Magasin m) {
  final col = m.collection('personnel');
  final p = col.toutes.first;
  col.mettreAJour(p['id'], {'salaireProvisoire': true, 'categorieProvisoire': true, 'categorie': 'E1-1', 'cnssProvisoire': true, 'cnss': ''});
}

/// Trois vacations FICTIVES de la semaine du 16/11/2026, posées depuis un poste rattaché pour le premier agent de la fiche : « à valider » tant que la mère ne les a pas appliquées.
/// La fiche s'ouvre sur le premier agent de la liste : il devient MÉDECIN (donnée de démonstration anonymisée) pour que sa catégorie ait un régime de travail à montrer.
void _medecinEnTete(Magasin m) {
  final col = m.collection('personnel');
  final p = col.toutes.first;
  col.mettreAJour(p['id'], {'fonction': 'medecin', 'poste': 'Médecin généraliste', 'service': 'Médecine générale'});
}

void _vacationsAValider(Magasin m) {
  _medecinEnTete(m);
  final p = m.collection('personnel').toutes.first;
  final col = m.collection('planning');
  for (final jour in ['2026-11-16', '2026-11-18', '2026-11-20']) {
    col.inserer({
      'statut': 'actif',
      'date': jour,
      'employeId': p['id'],
      'employe': '${p['nomComplet'] ?? '${p['nom']} ${p['prenom']}'}',
      'fonction': p['fonction'],
      'service': p['service'],
      'type': 'garde',
      'validationEtat': 'a_valider',
    }, prefixe: 'PLN');
  }
}

/// Une facture à une entreprise FICTIVE (société de démonstration, IFU d'exemple) déjà émise et « en attente de certification » : le jeu livré n'a aucune ligne de relevé à réclamer.
void _semerFactureEntreprise(Magasin m) {
  m.collection('facturesTiers').inserer({
    'numero': 'FT-2026-0001',
    'type': 'tiers_payeur',
    'statut': 'actif',
    'date': '2026-11-16',
    'acheteurIfu': '3201700000001',
    'acheteurNom': 'SOCIÉTÉ DÉMONSTRATION SARL',
    'aibSituation': 'ifu_actif',
    'aibTaux': 1,
    'aibMotif': 'Acheteur avec IFU actif : taux du barème arrêté en vigueur.',
    'aibMontant': 3600,
    'montantTTC': 360000,
    'montantHT': 360000,
    'tva': 0,
    'netAPayer': 363600,
    'baseMecef': 360000,
    'designation': 'Prise en charge des soins — Souscripteur démonstration (AFRICAINE DES ASSURANCES, novembre 2026)',
    'compagnieCode': 'AFR',
    'compagnie': 'AFRICAINE DES ASSURANCES',
    'souscripteur': 'Souscripteur démonstration',
    'periode': 'mois',
    'periodeLabel': 'novembre 2026',
    'debut': '2026-11-01',
    'fin': '2026-11-16',
    'montantReleve': 360000,
    'piecesFilles': ['FN-2026-00412', 'FN-2026-00418', 'FN-2026-00431'],
    'nbFilles': 3,
    'statutMecef': 'en_attente',
    'emisePar': 'Comptable',
  }, prefixe: 'FTR');
}

/// Le démarrage d'un poste (main.dart) amorce la table des exercices avant le premier affichage : la capture le reproduit.
void _exercicesAuDemarrage(Magasin m) => amorcerExercices(m, _le);

/// Les services d'export, de mise à jour et de clé que le poste branche au démarrage (la coque de capture ne les branche pas) : sur un dossier de données d'exemple.
Future<void> _servicesBase(Magasin m, {String role = epRoleFileul}) async {
  final dossier = Directory('${Directory.systemTemp.path}/SIGHCBG/donnees')..createSync(recursive: true);
  bool peut(String g) => DroitsGestes(fiches: m.collection('rbac').actives).peut('admin', g);
  final base = ServiceBasePortable(magasin: m, dossierDonnees: dossier.path, role: () => role, cleClinique: () async => List<int>.generate(32, (i) => (i * 17 + 3) % 256), peut: peut)..installer();
  ServiceMiseAJour(magasin: m, dossierDonnees: dossier.path, base: base, role: () => role, peut: peut, versionCourante: '0.1.0').installer();
  ServiceCleClinique(magasin: m, dossierDonnees: dossier.path, peut: peut).installer();
}

/// Un relais SIMULÉ pour l'écran « Passerelle SMS » : le fournisseur est lu au relais, jamais réglé depuis le poste.
void _relaisSms(String pilote, {List<String> manquants = const []}) {
  mrbIntervalle = const Duration(hours: 1);
  mrbSourceInjectee = Source(actif: true)..relais = {'plafond_jour': 100, 'envoyes_aujourdhui': 12, 'en_attente': 1, 'pilote': pilote, if (manquants.isNotEmpty) 'parametres_manquants': manquants};
}

/// Vacations FICTIVES de la semaine du 16/11/2026 pour le premier agent salarié (donnée anonymisée, devenu médecin) : une « à valider » (non payée), une « refusée » et une validée.
void _vacationsMixtes(Magasin m) {
  _medecinEnTete(m);
  final col = m.collection('personnel');
  final p = col.toutes.first;
  col.mettreAJour(p['id'], {'salaireBase': 150000});
  final plan = m.collection('planning');
  for (final (jour, etat) in [('2026-11-02', 'a_valider'), ('2026-11-04', 'refuse'), ('2026-11-06', 'validee')]) {
    plan.inserer({
      'statut': 'actif',
      'date': jour,
      'employeId': p['id'],
      'employe': '${p['nomComplet'] ?? '${p['nom']} ${p['prenom']}'}',
      'fonction': p['fonction'],
      'service': p['service'],
      'type': 'garde',
      'validationEtat': etat,
    }, prefixe: 'PLN');
  }
}

/// Un relais SIMULÉ dont la mère annonce ses envois automatiques (réglages en vigueur, dernier tour en compteurs seulement).
void _relaisSmsAutomatiques(Magasin _) {
  mrbIntervalle = const Duration(hours: 1);
  mrbSourceInjectee = Source(actif: true)
    ..relais = {'plafond_jour': 100, 'envoyes_aujourdhui': 12, 'en_attente': 1, 'pilote': 'twilio'}
    ..automatiques = {
      'reglages': {'rappel_rdv_actif': true, 'voeux_anniversaire_actif': false, 'heure': 9, 'delai_rappel_heures': 24},
      'dernier_jour': '2026-11-16',
      'dernier_bilan': {
        'jour': '2026-11-16',
        'candidats': 5,
        'deposes': {'rappel_rdv': 2, 'anniversaire': 1},
        'refus': {'SMS_CONSENTEMENT_ABSENT': 2},
        'plafondAtteint': false
      },
    };
}

/// Un journal SIMULÉ où figure un SMS « expiré avant l'envoi » (numéros masqués, aucun texte).
void _journalSmsExpire(Magasin _) {
  mrbIntervalle = const Duration(hours: 1);
  mrbSourceInjectee = Source(actif: true, journalSms: const [
    {'id': 'sms-1', 'numero_masque': '+229 •••••••• 01', 'longueur': 88, 'modele': 'Rappel de rendez-vous', 'statut': 'envoye', 'tentatives': 1, 'depose_le': 1794822000000},
    {'id': 'sms-2', 'numero_masque': '+229 •••••••• 02', 'longueur': 60, 'modele': 'Vœux d’anniversaire', 'statut': 'non_depose', 'erreur': 'plafond_atteint', 'tentatives': 0, 'depose_le': 1794822000000},
    {'id': 'sms-3', 'numero_masque': '+229 •••••••• 03', 'longueur': 60, 'modele': 'Vœux d’anniversaire', 'statut': 'expire', 'tentatives': 0, 'depose_le': 1794822000000},
  ]);
}


/// Une facture FICTIVE de 8 000 FCFA (patient de démonstration, deux analyses, aucune assurance) et sa tâche d'encaissement : l'écran « Encaisser » à plusieurs versements (exemple de la Direction :
/// 5 000 Mobile Money puis 3 000 espèces). Le numéro appartient à une série d'exemple, hors de celles du jeu.
void factureAVersements(Magasin m, {String id = 'FAC-DEMO-V1', String numero = 'FC-2026-09001', String code = 'CBG/9001/26'}) {
  m.collection('factures').inserer({
    'id': id,
    'numero': numero,
    'patient': 'PATIENT Démonstration',
    'patientCode': code,
    'date': '2026-11-16',
    'type': 'Analyses',
    'montantHT': 8000,
    'montantTTC': 8000,
    'partAssurance': 0,
    'partPatient': 8000,
    'montantPaye': 0,
    'reliquat': 8000,
    'statutPaiement': 'impayee',
    'statut': 'actif',
    'lignes': [
      {'id': '$id-L1', 'categorie': 'analyse', 'designation': 'Numération formule sanguine', 'quantite': 1, 'prixUnitaire': 5000, 'prixUnitaireNet': 5000, 'montantBrut': 5000, 'remise': 0, 'montant': 5000, 'partAssureur': 0, 'partPersonnel': 0, 'partPatient': 5000, 'statutPaiement': 'du'},
      {'id': '$id-L2', 'categorie': 'analyse', 'designation': 'Glycémie', 'quantite': 1, 'prixUnitaire': 3000, 'prixUnitaireNet': 3000, 'montantBrut': 3000, 'remise': 0, 'montant': 3000, 'partAssureur': 0, 'partPersonnel': 0, 'partPatient': 3000, 'statutPaiement': 'du'},
    ],
  });
  m.collection('taches').inserer({
    'id': 'TCH-$id',
    'type': 'encaissement',
    'poste': 'caisse',
    'libelle': 'Analyses — PATIENT Démonstration',
    'detail': '$numero — 8 000',
    'reference': numero,
    'factureId': id,
    'patient': 'PATIENT Démonstration',
    'montant': 8000,
    'statut': 'en_attente',
    'creeLe': '2026-11-16T09:30:00.000Z',
  });
}

/// La même facture, DÉJÀ réglée en deux versements (5 000 Mobile Money — MTN — puis 3 000 espèces) : le reçu détaillé et l'annulation d'un règlement.
void _factureReglee(Magasin m) {
  factureAVersements(m, id: 'FAC-DEMO-V2', numero: 'FC-2026-09002', code: 'CBG/9002/26');
  ouvrirSessionDeTest(m);
  encaisserFacture(m, 'FAC-DEMO-V2',
      lignes: ['FAC-DEMO-V2-L1', 'FAC-DEMO-V2-L2'],
      versements: const [
        VersementSaisi(montant: 5000, type: 'mobile_money', modalite: 'MV01', reference: 'MP261116.0042'),
        VersementSaisi(montant: 3000, type: 'especes'),
      ],
      maintenant: _le);
}

/// La facture à régler ET la session de caisse ouverte (sans elle, la caisse est verrouillée) : les écrans d'encaissement.
void _factureAVersementsSession(Magasin m) {
  factureAVersements(m);
  _sessionPour(m, 'caissier');
}

/// Ouvre la session de test au nom de l'agent que la coque posera pour ce rôle (sinon la session appartient à « Système » et la caisse reste verrouillée à l'écran).
void _sessionPour(Magasin m, String role) {
  final libelle = {'caissier': 'Caissier', 'admin': 'Administrateur système'}[role] ?? role;
  m.poserActeur(agentDemonstration(role, nom: libelle));
  ouvrirSessionDeTest(m);
}

/// La facture réglée ET une session de caisse ouverte au nom du comptable (l'écran Paiements est verrouillé sans session, pour tout rôle).
void _factureRegleeEtSessionComptable(Magasin m) {
  _factureReglee(m);
  _sessionPour(m, 'comptable');
}

/// La saisie du premier versement de l'exemple : Mobile Money, opérateur MTN, référence saisie à la main, 5 000 FCFA, puis « Ajouter un versement ».
final _premierVersement = <Geste>[
  choisir('versement_type', 'Mobile Money'),
  choisir('versement_modalite_mobile_money', 'MTN'),
  champ('versement_montant', '5000'),
  champ('versement_reference', 'MP261116.0042'),
  toucherBouton('Ajouter un versement'),
];


/// IMPORT / EXPORT (manuel « Importation et exportation des données ») : le sélecteur de fichier est remplacé par un fichier CSV fictif (aucun nom réel).
void _poserFichierImport(String nom, String contenu) {
  SelecteursImport.choisir = () async => FichierChoisi(nom, Uint8List.fromList(utf8.encode(contenu)));
}

const _enteteImportPatients = 'Nom;Prénom;Sexe;Date de naissance;Téléphone;Quartier';
const _lignesImportPatients = ['DEMO;Alpha;F;1990-04-12;0100000001;Quartier A', 'DEMO;Beta;M;1985-09-30;0100000002;Quartier B', 'DEMO;Gamma;F;2001-01-15;0100000003;Quartier C'];

void _importPatientsConforme(Magasin m) {
  _viderPatients(m);
  _poserFichierImport('patients-demo.csv', [_enteteImportPatients, ..._lignesImportPatients].join('\n'));
}

void _importPatientsFautif(Magasin m) {
  _viderPatients(m);
  _poserFichierImport('patients-demo.csv', [_enteteImportPatients, _lignesImportPatients[0], 'DEMO;;M;1985-09-30;0100000002;Quartier B', 'DEMO;Gamma;Z;2001-01-15;0100000003;Quartier C'].join('\n'));
}

/// Trois lots dans l'historique (un appliqué, un refusé, un annulé) : fiches d'exemple, jamais un vrai fichier.
void _lotsImportExemple(Magasin m) {
  final lots = m.collection('lotsImportation');
  for (final l in [
    {'id': 'LOT-EX-1', 'reference': 'LOT-2026-0001', 'jeu': 'produits', 'jeuLibelle': 'Importation du référentiel produits', 'fichier': 'produits-demo.xlsx', 'date': '2026-11-16', 'nbLignes': 42, 'nbAvertissements': 1, 'nbIgnorees': 0, 'etat': 'applique', 'ecrits': <Object?>[], 'par': 'Administrateur système'},
    {'id': 'LOT-EX-2', 'reference': 'LOT-2026-0002', 'jeu': 'patients', 'jeuLibelle': 'Importation du répertoire patients', 'fichier': 'patients-demo.csv', 'date': '2026-11-16', 'nbLignes': 3, 'nbAvertissements': 0, 'nbIgnorees': 0, 'etat': 'refuse', 'ecrits': <Object?>[], 'par': 'Administrateur système'},
    {'id': 'LOT-EX-3', 'reference': 'LOT-2026-0003', 'jeu': 'fournisseurs', 'jeuLibelle': 'Importation des fournisseurs', 'fichier': 'fournisseurs-demo.xlsx', 'date': '2026-11-15', 'nbLignes': 8, 'nbAvertissements': 0, 'nbIgnorees': 2, 'etat': 'annule', 'ecrits': <Object?>[], 'par': 'Administrateur système'},
  ]) {
    lots.ajouterSansJournal(l);
  }
}

/// Deux patients archivés d'exemple, sans activité : la sélection en masse de l'onglet « Archivés ».
void _deuxPatientsArchives(Magasin m) {
  for (final n in ['A', 'B']) {
    m.collection('patients').ajouterSansJournal({'id': 'PAT-EXEMPLE-$n', 'code': 'CBG/99$n/26', 'nom': 'EXEMPLE', 'prenom': 'Patient $n', 'sexe': 'F', 'statut': 'archive'});
  }
}

final _captures = <_Cap>[
  _Cap('01-connexion', 'index', session: () => SessionPoste(exigeConnexion: true, horloge: () => _le)),
  _Cap('02-verrou', 'auth-lock', session: () => SessionPoste(exigeConnexion: true, horloge: () => _le)),
  _Cap('03-accueil-tableau', 'dash-receptionniste', role: 'reception'),
  _Cap('04-ruban-accueil', 'dash-receptionniste', role: 'reception', gestes: [toucherCle('domaine-Accueil')]),
  _Cap('05-recherche', 'dash-receptionniste', role: 'reception', gestes: [toucherCle('recherche-globale'), saisir('recherche-champ', 'para')]),
  _Cap('06-notifications', 'dash-comptable', role: 'comptable', gestes: [toucherCle('barre-cloche')]),
  _Cap('07-profil', 'dash-receptionniste', role: 'reception', gestes: [toucherCle('barre-profil')]),
  _Cap('09-assistant', 'sup-assistant', role: 'reception'),
  _Cap('10-patients', 'm1-patients', role: 'reception'),
  // Un registre VIDE propose « Importer » ; la fenêtre d'import s'ouvre par-dessus l'écran (le tableau reste dessous).
  _Cap('10b-importer-tableau-vide', 'm1-patients', role: 'reception', preparer: _viderPatients),
  // La suppression définitive d'une fiche archivée : l'administrateur ouvre l'onglet « Archivés » puis la fenêtre de confirmation (avertissement, motif obligatoire).
  _Cap('10d-suppression-definitive', 'm1-patients', role: 'admin', preparer: _patientArchiveSansActivite, gestes: [toucherTexte('Archivés'), toucherCle('archives:suppression-definitive')]),
  _Cap('10e-suppression-refusee', 'm1-patients', role: 'admin', preparer: _archiverUnPatient, gestes: [toucherTexte('Archivés'), toucherCle('archives:suppression-definitive')]),
  _Cap('10c-importer-fenetre', 'm1-patients', role: 'reception', preparer: _viderPatients, gestes: [toucherCle('vide-importer-patients')]),
  _Cap('17-tableau-selection', 'm6-stock-detail', gestes: [cocherLignes(3)]),
  _Cap('18-export', 'm6-stock-detail', gestes: [cocherLignes(3), toucherBouton('Exporter la sélection')]),
  _Cap('19-patient-profil', 'm1-patient-profil', role: 'medecin'),
  _Cap('12b-rdv-nouveau', 'm2-rendezvous', role: 'reception', gestes: [toucherBouton('Nouveau')]),
  _Cap('35-delivrer', 'm6-dispensation', gestes: [toucherIcone('Délivrer')], jeuDeTest: true),
  _Cap('36-inventaire-feuille', 'm6-inventaire-feuille'),
  _Cap('40b-besoin-nouveau', 'm7-besoins', gestes: [toucherBouton('Nouveau bon')]),
  _Cap('57-encaisser', 'm8-caisse', taille: Size(1440, 1400), preparer: (m) => _sessionPour(m, 'admin'), gestes: [toucherIcone('Encaisser')]),
  _Cap('85-ecriture-nouvelle', 'm12-ecritures', gestes: [toucherBouton('Nouvelle écriture')]),
  _Cap('11-patient-nouveau', 'm1-patient-nouveau', role: 'reception'),
  _Cap('13-file-attente', 'm2-file-attente', role: 'reception', jeuDeTest: true),
  _Cap('14-externe', 'm1-externe', role: 'reception'),
  _Cap('15-certificats', 'm1-pieces', role: 'reception'),
  _Cap('16-constantes', 'm1-constantes', role: 'reception'),
  _Cap('20-dossiers-consultation', 'm2-dossiers-consultation', role: 'medecin'),
  _Cap('21-fiche-consultation', 'm2-consultation-fiche', role: 'medecin'),
  _Cap('22-ordonnances', 'm2-ordonnances', role: 'medecin'),
  _Cap('23-imagerie-demandes', 'm2-imagerie-demandes', role: 'medecin', jeuDeTest: true),
  _Cap('24-admissions', 'm3-admissions', role: 'medecin'),
  _Cap('25-bloc-cro', 'm3-bloc-cro', role: 'medecin'),
  _Cap('26-dossier-obstetrical', 'm4-dossier-obstetrical'),
  _Cap('28-prelevement', 'm5-prelevement'),
  _Cap('29-resultats', 'm5-resultats'),
  _Cap('30-dispensation', 'm6-dispensation', jeuDeTest: true),
  _Cap('31-stock-detail', 'm6-stock-detail'),
  _Cap('32-lots', 'm6-lots'),
  _Cap('34-transferts', 'm6-transferts'),
  _Cap('41-commandes', 'm7-commandes'),
  _Cap('42-livraisons', 'm7-livraisons'),
  _Cap('43-factures-fournisseurs', 'm7-factures-fournisseurs', taille: Size(1440, 1700)),
  _Cap('50-facturation', 'm8-facturation', taille: Size(1440, 1400), preparer: (m) => _sessionPour(m, 'admin')),
  _Cap('52-paiements', 'm8-paiements', taille: Size(1440, 1400), preparer: (m) => _sessionPour(m, 'admin')),
  _Cap('53-avoirs', 'm8-facture-avoir', preparer: (m) => _sessionPour(m, 'admin')),
  _Cap('56-mecef-config', 'mecef-config', taille: Size(1440, 2600)),
  _Cap('60-assures', 'm9-assures'),
  _Cap('62-factures-assureur', 'm9-factures-assureur'),
  _Cap('70-personnel', 'm10-personnel'),
  _Cap('72-conges', 'm10-conges'),
  _Cap('73-mon-espace', 'm10-mes'),
  _Cap('74-paie-calcul', 'm11-calcul'),
  _Cap('82-grand-livre', 'm12-grand-livre'),
  _Cap('83-cloture', 'm12-cloture'),
  _Cap('90-direction', 'dash-direction'),
  _Cap('91-dash-caissier', 'dash-caissier', role: 'caissier'),
  // ---- Assistant d'installation du poste (poste neuf, aucun compte).
  _Cap('100-ins-accueil', 'index', posteNeuf: true, session: () => SessionPoste(exigeConnexion: true, horloge: () => _le)),
  _Cap('101-ins-premiere', 'index', posteNeuf: true, session: () => SessionPoste(exigeConnexion: true, horloge: () => _le), gestes: [toucherCle('ins:premiere')]),
  _Cap('102-ins-secours', 'index', posteNeuf: true, session: () => SessionPoste(exigeConnexion: true, horloge: () => _le), gestes: _premierCompte),
  _Cap('103-ins-configurations', null,
      posteNeuf: true,
      session: () => SessionPoste(exigeConnexion: true, horloge: () => _le),
      gestes: [..._premierCompte, toucherCle('ins:range'), toucherCle('ins:suite'), attendre(4)]),
  _Cap('104-ins-rejoindre', 'index', posteNeuf: true, session: () => SessionPoste(exigeConnexion: true, horloge: () => _le), gestes: [toucherCle('ins:rejoindre')]),
  // ---- Sauvegarde.
  _Cap('110-sauvegardes', 'm14-sauvegardes', taille: Size(1440, 1700)),
  _Cap('111-hors-site', 'm14-sauvegardes', taille: Size(1440, 2800)),
  // ---- Caisse : reçu, ticket, impression de la sélection.
  _Cap('58-recu', 'm8-caisse', preparer: (m) => _sessionPour(m, 'admin'), gestes: [toucherIcone('Réimprimer le reçu détaillé')]),
  _Cap('59-ticket', 'm8-facturation', preparer: (m) => _sessionPour(m, 'admin'), gestes: [toucherCle('facturation:enregistrer-encaisser'), toucherCle('recap:ticket')]),
  _Cap('19b-imprimer-selection', 'm8-paiements', taille: Size(1440, 1400), preparer: (m) => _sessionPour(m, 'admin'), gestes: [cocherLignes(2), toucherBouton('Imprimer la sélection')]),
  // ---- Satisfaction en ligne.
  _Cap('120-enquetes', 'adm-enquetes'),
  _Cap('121-enquete-partager', 'adm-enquetes', gestes: [toucherLibelle('Partager à un tiers'), choisir('usage', 'Sur Internet, par le relais — depuis chez soi (anonyme, chiffré)')]),
  _Cap('122-enquete-liens', 'adm-enquetes', gestes: [toucherTexte('Liens de partage')]),
  _Cap('123-enquete-qr', 'adm-enquetes', taille: Size(1440, 1100), gestes: [
    toucherLibelle('Partager à un tiers'),
    choisir('usage', 'Sur Internet, par le relais — depuis chez soi (anonyme, chiffré)'),
    toucherBouton('Ouvrir le lien'),
    attendre(4),
  ]),
  _Cap('123b-enquete-liens', 'adm-enquetes', gestes: [
    toucherLibelle('Partager à un tiers'),
    choisir('usage', 'Sur Internet, par le relais — depuis chez soi (anonyme, chiffré)'),
    toucherBouton('Ouvrir le lien'),
    attendre(4),
    fermerModales(),
    toucherTexte('Liens de partage (1)'),
  ]),
  _Cap('124-satisfaction', 'adm-satisfaction'),
  // ---- Planning individuel (fiche du personnel).
  // Jeu livré anonymisé (« AGENTnn Démo ») : le premier agent est mis médecin pour que son planning ait un régime à montrer.
  _Cap('130-planning-individuel', 'm10-employe-profil', preparer: _medecinEnTete, taille: Size(1440, 1500), gestes: [toucherTexte('Planning individuel')]),
  _Cap('131-planning-deroger', 'm10-employe-profil', preparer: _medecinEnTete, taille: Size(1440, 1500), gestes: [toucherTexte('Planning individuel'), toucherBouton('Déroger')]),
  // ---- Mises à jour du 17/11/2026 : PTA, agent, planning synchronisé, facture à une entreprise, taux et barèmes, numérotation.
  _Cap('150-pta-brouillon', 'm13-plan-annuel', role: 'direction', taille: Size(1440, 1500), preparer: (m) => _semerPta(m, 'brouillon')),
  _Cap('151-pta-soumis', 'm13-plan-annuel', role: 'direction', taille: Size(1440, 1000), preparer: (m) => _semerPta(m, 'soumis')),
  _Cap('152-pta-execution', 'm13-plan-annuel', role: 'direction', taille: Size(1440, 1500), preparer: (m) => _semerPta(m, 'execution')),
  _Cap('153-pta-action-nouvelle', 'm13-plan-annuel', role: 'direction', taille: Size(1440, 1700), preparer: (m) => _semerPta(m, 'brouillon'), gestes: [toucherBouton('Nouvelle action')]),
  _Cap('154-pta-reconduire', 'm13-plan-annuel', role: 'direction', taille: Size(1440, 1100), preparer: (m) => _semerPta(m, 'execution'), gestes: [toucherBouton('Reconduire les actions non réalisées vers l’exercice 2027')]),
  _Cap('155-pta-vide', 'm13-plan-annuel', role: 'direction', taille: Size(1440, 1000), preparer: (m) => amorcerExercices(m, _le)),
  _Cap('160-personnel-nouveau', 'm10-personnel', gestes: [toucherBouton('Nouveau')], taille: Size(1440, 1300)),
  _Cap('161-fiche-attente', 'm10-employe-profil', taille: Size(1440, 1300), preparer: _agentAttente),
  _Cap('162-fiche-surveillant', 'm10-employe-profil', role: 'surveillant', taille: Size(1440, 1000)),
  _Cap('170-facture-entreprise', 'm9-facture-mere', role: 'comptable', jeuDeTest: true, taille: Size(1440, 1500), gestes: [toucherTexte('Factures à une entreprise')]),
  _Cap('171-taux-comptables', 'cfg-comptabilite', role: 'da', taille: Size(1440, 4200)),
  _Cap('172-taux-cotisations', 'm11-cotisations', role: 'comptable', taille: Size(1440, 2600)),
  _Cap('173-numerotation', 'cfg-fiscalite', taille: Size(1440, 3600)),
  // ---- Mises à jour du 17/11/2026 (suite) : facture à une entreprise complète, planning individuel du Surveillant, planning entre postes, exercice au démarrage,
  // imprimante intégrée, passerelle SMS, export / import / mise à jour, restauration de la clé, Assistant.
  _Cap('174-facture-entreprise-emise', 'm9-facture-mere', role: 'comptable', taille: Size(1440, 1500), preparer: _semerFactureEntreprise, gestes: [toucherTexte('Factures à une entreprise')]),
  _Cap('175-facture-entreprise-apercu', 'm9-facture-mere', role: 'comptable', taille: Size(1440, 1900), preparer: _semerFactureEntreprise, gestes: [toucherTexte('Factures à une entreprise'), toucherIcone('Aperçu et impression')]),
  _Cap('176-facture-entreprise-avoir', 'm9-facture-mere', role: 'comptable', taille: Size(1440, 1500), preparer: _semerFactureEntreprise, gestes: [toucherTexte('Factures à une entreprise'), toucherIcone('Émettre un avoir')]),
  _Cap('132-planning-surveillant', 'm10-employe-profil', role: 'surveillant', preparer: _medecinEnTete, taille: Size(1440, 1500), gestes: [toucherTexte('Planning individuel')]),
  _Cap('133-planning-a-valider', 'm10-employe-profil', preparer: _vacationsAValider, taille: Size(1440, 1700), gestes: [toucherTexte('Planning individuel')]),
  _Cap('156-selecteur-exercice', 'm12-grand-livre', role: 'comptable', preparer: _exercicesAuDemarrage),
  _Cap('112-base-portable', 'cfg-base-portable', preparer: _servicesBase, taille: Size(1440, 2300)),
  _Cap('113-export-fait', 'cfg-base-portable', preparer: _servicesBase, taille: Size(1440, 2300), gestes: [toucherCle('base:exporter'), attendre(60)]),
  _Cap('114-cle-restauration', 'mere-cle-restauration', mode: ModePoste.mere, preparer: (m) => _servicesBase(m, role: epRoleMere), taille: Size(1440, 1100)),
  _Cap('180-assistant-sauvegarde', 'sup-assistant', gestes: [saisir('assistant:champ', 'Quand a été faite la dernière sauvegarde ?'), toucherCle('assistant:envoyer'), attendre(8)]),
  _Cap('181-assistant-avis-medical', 'sup-assistant', role: 'medecin', gestes: [saisir('assistant:champ', 'Quelle dose de paracétamol pour un enfant de 12 kg ?'), toucherCle('assistant:envoyer'), attendre(8)]),
  _Cap('182-assistant-recettes', 'sup-assistant', role: 'direction', taille: Size(1440, 1500), gestes: [saisir('assistant:champ', 'Recettes du mois dernier par secteur, comparées au mois d’avant'), toucherCle('assistant:envoyer'), attendre(8)]),
  _Cap('183-assistant-fournisseur', 'sup-assistant', role: 'da', taille: Size(1440, 1500), gestes: [saisir('assistant:champ', 'Combien on doit au fournisseur Grossiste Pharma Borgou ?'), toucherCle('assistant:envoyer'), attendre(8)]),
  _Cap('184-assistant-sans-fiche', 'sup-assistant', gestes: [saisir('assistant:champ', 'Comment je crée un nouvel utilisateur et je lui donne un rôle ?'), toucherCle('assistant:envoyer'), attendre(8)]),
  // ---- Mises à jour du 18/11/2026 (v31) : reprise d'un poste, import de la liasse, fiches d'aide, contact de l'éditeur.
  _Cap('190-reprise-liste', 'mere-reprise-poste', mode: ModePoste.mere, preparer: _repriseDemo, taille: Size(1440, 1150)),
  _Cap('191-reprise-modale', 'mere-reprise-poste', mode: ModePoste.mere, preparer: _repriseDemo, taille: Size(1440, 1150), gestes: [toucherBouton('Générer un code de reprise')]),
  _Cap('192-reprise-code', 'mere-reprise-poste', mode: ModePoste.mere, preparer: _repriseDemo, taille: Size(1440, 1150), gestes: [toucherBouton('Générer un code de reprise'), toucherCle('rep:confirmer'), attendre(4)]),
  _Cap('193-reprise-emis', 'mere-reprise-poste', mode: ModePoste.mere, preparer: _repriseDemo, taille: Size(1440, 1150), gestes: [toucherBouton('Générer un code de reprise'), toucherCle('rep:confirmer'), attendre(4), toucherCle('rep:fermer'), attendre(4)]),
  _Cap('194-liasse-import', 'm12-liasse-import', role: 'comptable', preparer: _liasseAntidatee, taille: Size(1440, 1500)),
  _Cap('195-liasse-verifiee', 'm12-liasse-import', role: 'comptable', preparer: _liasseAntidatee, taille: Size(1440, 1500), gestes: [saisir('liasse:fichier', 'tool/donnees/liasse_2025_demo.json'), toucherCle('liasse:verifier'), attendre(2)]),
  _Cap('196-liasse-importee', 'm12-liasse-import', role: 'comptable', preparer: _liasseAntidatee, taille: Size(1440, 1700), gestes: [saisir('liasse:fichier', 'tool/donnees/liasse_2025_demo.json'), toucherCle('liasse:verifier'), attendre(2), toucherCle('liasse:importer'), attendre(2)]),
  _Cap('197-liasse-refus', 'm12-liasse-import', role: 'comptable', preparer: _liasseAntidatee, taille: Size(1440, 1200), gestes: [saisir('liasse:fichier', 'tool/donnees/plan-comptable-syscohada-revise.csv'), toucherCle('liasse:verifier'), attendre(2)]),
  _Cap('198-fiches-aide', 'cfg-fiches-aide', role: 'direction', taille: Size(1440, 1500)),
  _Cap('199-fiche-redaction', 'cfg-fiches-aide', role: 'direction', taille: Size(1440, 2300), gestes: [toucherCle('aide:rediger:4')]),
  _Cap('200-fiche-validation', 'cfg-fiches-aide', role: 'direction', taille: Size(1440, 2300), preparer: _ficheAideProposee, gestes: [toucherClePrefixe('aide:valider:')]),
  _Cap('201-fiche-professionnel', 'cfg-fiches-aide', role: 'direction', taille: Size(1440, 2300), preparer: (m) => _ficheAideProposee(m, pro: true), gestes: [toucherClePrefixe('aide:valider:')]),
  _Cap('202-contact-editeur', 'contact-editeur', role: 'reception', taille: Size(1440, 1100)),
  _Cap('203-parametre-regler', 'cfg-systeme', role: 'admin', mode: ModePoste.mere, taille: Size(1440, 1100), gestes: [toucherTexte('Paramètres'), reglerCarte('Modes de paiement')]),
  _Cap('204-numerisation', 'm1-numerisation', role: 'direction', taille: Size(1440, 1500)),
  _Cap('205-fiche-aide-attente', 'cfg-fiches-aide', role: 'direction', taille: Size(1440, 2100), preparer: (m) async {
    _ficheAideProposee(m);
    await _rattache(m);
  }, gestes: [toucherClePrefixe('aide:valider:'), toucherCle('aide:valider-ok'), attendre(4)]),
  _Cap('206-liasse-fileul-attente', 'm12-liasse-import', role: 'comptable', taille: Size(1440, 1700), preparer: (m) async {
    _liasseAntidatee(m);
    await _rattache(m);
  }, gestes: [saisir('liasse:fichier', 'tool/donnees/liasse_2025_demo.json'), toucherCle('liasse:verifier'), attendre(2), toucherCle('liasse:importer'), attendre(2)]),
  // ---- SMS (poste mère).
  _Cap('140-sms-passerelle', 'mere-sms-passerelle', mode: ModePoste.mere, preparer: _relaisSmsAutomatiques, taille: Size(1440, 1750)),
  _Cap('142-sms-parametres-manquants', 'mere-sms-passerelle', mode: ModePoste.mere, preparer: (_) => _relaisSms('vonage', manquants: ['RELAIS_SMS_VONAGE_SECRET']), taille: Size(1440, 1500)),
  _Cap('141-sms-journal', 'mere-sms-journal', mode: ModePoste.mere),
  // ---- v33 (20/11/2026) : numéros MECeF de démonstration, paie et planning (vacations en attente, refusées), SMS automatiques et consentement.
  _Cap('207-mecef-demonstration', 'mecef-factures', taille: Size(1440, 1000)),
  _Cap('216-mecef-piece-demonstration', 'mecef-factures', taille: Size(1440, 1300), gestes: [toucherIconeN('Imprimer la facture normalisée', 1)]),
  _Cap('217-admission-nouvelle', 'm3-admissions', role: 'medecin', taille: Size(1440, 1100), gestes: [toucherBouton('Nouveau')]),
  _Cap('218-accouchement-nouvel', 'm4-accouchements', role: 'medecin', taille: Size(1440, 1100), gestes: [toucherBouton('Nouveau')]),
  _Cap('208-factures-demonstration', 'm8-factures', taille: Size(1440, 1000)),
  _Cap('219-versement-premier', 'm8-caisse', role: 'caissier', taille: Size(1440, 1400), preparer: _factureAVersementsSession, gestes: [toucherIconeN('Encaisser', 0), ..._premierVersement]),
  _Cap('220-versements-deux', 'm8-caisse', role: 'caissier', taille: Size(1440, 1400), preparer: _factureAVersementsSession, gestes: [toucherIconeN('Encaisser', 0), ..._premierVersement, choisir('versement_type', 'Espèces'), toucherBouton('Ajouter un versement')]),
  _Cap('221-versements-valides', 'm8-caisse', role: 'caissier', taille: Size(1440, 1400), preparer: _factureAVersementsSession, gestes: [toucherIconeN('Encaisser', 0), ..._premierVersement, choisir('versement_type', 'Espèces'), toucherBouton('Ajouter un versement'), toucherBouton('Valider l’encaissement'), attendre(4)]),
  _Cap('222-versement-refuse', 'm8-caisse', role: 'caissier', taille: Size(1440, 1400), preparer: _factureAVersementsSession, gestes: [toucherIconeN('Encaisser', 0), choisir('versement_type', 'Mobile Money'), choisir('versement_modalite_mobile_money', 'MTN'), champ('versement_montant', '5000'), toucherBouton('Ajouter un versement')]),
  _Cap('223-recu-versements', 'm8-caisse', role: 'caissier', taille: Size(1440, 1500), preparer: (m) { _factureReglee(m); _sessionPour(m, 'caissier'); }, gestes: [toucherIconeN('Réimprimer le reçu détaillé', 0)]),
  _Cap('224-paiements-historique', 'm8-paiements', role: 'comptable', taille: Size(1440, 1000), preparer: _factureRegleeEtSessionComptable, gestes: [toucherTexte('Historique des règlements')]),
  _Cap('225-reglement-annuler', 'm8-paiements', role: 'comptable', taille: Size(1440, 1000), preparer: _factureRegleeEtSessionComptable, gestes: [toucherTexte('Historique des règlements'), toucherIconeN('Annuler un règlement', 0), champ('motif', 'Mode de paiement saisi par erreur')]),
  _Cap('226-versements-types', 'cfg-natures-facture', role: 'admin', taille: Size(1440, 1000), gestes: [toucherTexte('Types de versement')]),
  _Cap('227-versements-modalites', 'cfg-natures-facture', role: 'admin', taille: Size(1440, 1000), gestes: [toucherTexte('Modalités de versement')]),
  _Cap('228-versement-type-nouveau', 'cfg-natures-facture', role: 'admin', taille: Size(1440, 1000), gestes: [toucherTexte('Types de versement'), toucherBouton('Nouveau type')]),
  _Cap('209-paie-vacations-attente', 'm11-calcul', role: 'comptable', preparer: _vacationsMixtes, taille: Size(1440, 1500)),
  _Cap('210-planning-registre-refusee', 'm10-planning', preparer: _vacationsMixtes, taille: Size(1440, 3500)),
  _Cap('211-patient-consentement-sms', 'm1-patient-nouveau', role: 'reception', taille: Size(1440, 1500)),
  _Cap('213-sms-parametres-automatiques', 'cfg-systeme', role: 'admin', mode: ModePoste.mere, taille: Size(1440, 1500), gestes: [toucherTexte('Paramètres'), defilerVers('Rappel automatique de rendez-vous par SMS')]),
  // Description de poste et feuille de température (29/11/2026).
  _Cap('260-fiche-poste-formulaire', 'm10-fiches-poste', taille: Size(1440, 1700), preparer: _ficheDePosteExemple, gestes: [toucherIcone('Modifier')]),
  _Cap('261-fiche-poste-impression', 'm10-fiches-poste', taille: Size(1440, 1800), preparer: _ficheDePosteExemple, gestes: [toucherIcone('Imprimer la fiche de poste')]),
  _Cap('262-feuille-temperature-impression', 'm3-feuille-temperature', taille: Size(1440, 1800), gestes: [toucherBouton('Imprimer la feuille')]),
  _Cap('214-rappels-modeles-sms', 'cfg-rappels', role: 'admin', taille: Size(1440, 1500)),
  _Cap('215-sms-journal-expire', 'mere-sms-journal', mode: ModePoste.mere, preparer: _journalSmsExpire, taille: Size(1440, 1000)),
  // ---- Mises à jour du 23 et 24/11/2026 : recherche et fiches, éléments médicaux, ruban Hospitalisation, poste de soins, bloc, session de caisse, factures à un tiers.
  _Cap('230-recherche-fiches', 'm13-plan-annuel', role: 'direction', gestes: [toucherCle('recherche-globale'), saisir('recherche-champ', 'para')]),
  _Cap('231-fiche-produit', 'm13-plan-annuel', role: 'direction', gestes: [toucherCle('recherche-globale'), saisir('recherche-champ', 'para'), toucherTexte('Paracétamol 1 g injectable')], taille: Size(1440, 1100)),
  _Cap('232-elements-medicaux', 'm1-elements-medicaux', role: 'medecin', taille: Size(1440, 1000)),
  _Cap('233-ruban-hospitalisation', 'm3-admissions', role: 'medecin', gestes: [toucherCle('domaine-Hospitalisation')]),
  _Cap('234-poste-soins', 'm3-poste-soins', role: 'infirmier', taille: Size(1440, 1100)),
  _Cap('235-bloc-programmation', 'm3-bloc-programmation', role: 'admin', taille: Size(1440, 1200), preparer: _blocProgramme),
  _Cap('236-bloc-dossier', 'm3-bloc-dossier', role: 'admin', taille: Size(1440, 1000), preparer: _blocProgramme),
  _Cap('237-caisse-verrouillee', 'm8-caisse', role: 'caissier', taille: Size(1440, 800)),
  _Cap('238-ouverture-caisse', 'm8-caisse', role: 'caissier', taille: Size(1440, 1200), gestes: [toucherCle('caisse:ouvrir')]),
  _Cap('239-session-ouverte', 'm8-sessions-caisse', role: 'caissier', taille: Size(1440, 1000), preparer: _caisseOuverte),
  _Cap('240-cloture-caisse', 'm8-sessions-caisse', role: 'caissier', taille: Size(1440, 1200), preparer: _caisseOuverte, gestes: [toucherCle('sessions:cloturer')]),
  _Cap('241-session-attente-validation', 'm8-sessions-caisse', role: 'comptable', taille: Size(1440, 1000), preparer: _caisseCloturee),
  _Cap('242-bons-remboursements', 'm8-remboursements-caisse', role: 'caissier', taille: Size(1440, 1000), preparer: _caisseOuverte),
  _Cap('243-credits-patients', 'm8-credits-patients', role: 'caissier', taille: Size(1440, 1000), preparer: _creditPatient),
  _Cap('244-parametres-caisse', 'm8-parametres-caisse', role: 'admin', taille: Size(1440, 1800)),
  _Cap('245-factures-tiers', 'm8-factures-tiers', role: 'comptable', taille: Size(1440, 1500)),
  _Cap('246-pointage-ecarts', 'm10-stats-presence', role: 'admin', taille: Size(1440, 1500), gestes: [toucherBouton('Écarts de pointage')]),
  _Cap('247-satisfaction-rapport', 'adm-satisfaction', role: 'direction', taille: Size(1440, 1500), gestes: [toucherTexte('Rapport de la Direction')]),
  _Cap('248-rapports-modeles', 'rapports-generateur', role: 'direction', taille: Size(1440, 1500), preparer: _modeleRapportRiche),
  _Cap('249-rapport-modele-edition', 'rapports-generateur', role: 'direction', taille: Size(1440, 1500), preparer: _modeleRapportRiche, gestes: [toucherCle('rap:modele:menu:0'), toucherCle('rap:modele:action:ouvrir'), attendre(6)]),
  // ---- Écrans du 01/12/2026 : documents comptables numérisés, paramètres d'un poste fileul, AIB saisie.
  _Cap('263-documents-comptables', 'm12-documents-numerises', role: 'comptable', taille: Size(1440, 1000)),
  _Cap('264-parametres-poste', 'cfg-parametres-poste', role: 'caissier', taille: Size(1440, 2600)),
  _Cap('265-aib-taux', 'm12-aib', role: 'comptable', taille: Size(1440, 1300)),
  // ---- Importation et exportation (manuel du 03/12/2026) : l'assistant d'import en trois étapes sur le répertoire patients (fichier fictif), l'historique des lots, les bornes de taille.
  _Cap('ie-01-assistant-modele', 'm1-patients', role: 'reception', preparer: _importPatientsConforme, taille: Size(1440, 1100), gestes: [toucherCle('vide-importer-patients')]),
  _Cap('ie-02-verification-refus', 'm1-patients', role: 'reception', preparer: _importPatientsFautif, taille: Size(1440, 1300), gestes: [toucherCle('vide-importer-patients'), toucherCle('import-vers-verification'), toucherCle('import-choisir-fichier'), attendre(6)]),
  _Cap('ie-03-verification-conforme', 'm1-patients', role: 'reception', preparer: _importPatientsConforme, taille: Size(1440, 1300), gestes: [toucherCle('vide-importer-patients'), toucherCle('import-vers-verification'), toucherCle('import-choisir-fichier'), attendre(6)]),
  _Cap('ie-04-import-fait', 'm1-patients', role: 'reception', preparer: _importPatientsConforme, taille: Size(1440, 1900), gestes: [toucherCle('vide-importer-patients'), toucherCle('import-vers-verification'), toucherCle('import-choisir-fichier'), attendre(6), toucherCle('import-vers-import'), attendre(4), toucherCle('import-ecrire'), attendre(8)]),
  _Cap('ie-05-historique-lots', 'imp-accueil', role: 'admin', preparer: _lotsImportExemple, taille: Size(1440, 1100), gestes: [toucherTexte('Historique des lots'), attendre(4)]),
  _Cap('ie-06-taille-fichiers', 'imp-accueil', role: 'admin', taille: Size(1440, 1500), gestes: [toucherTexte('Taille des fichiers'), attendre(4)]),
  _Cap('ie-07-sauvegardes-import-module', 'm14-sauvegardes', role: 'admin', taille: Size(1440, 1700), gestes: [toucherBouton('Importer par module'), attendre(4)]),
  _Cap('ie-08-parametres-systeme', 'cfg-systeme', role: 'admin', taille: Size(1440, 1900)),
  _Cap('ie-09-sonorisation', 'cfg-sonorisation', role: 'admin', taille: Size(1440, 2400)),
  _Cap('ie-10-modeles-rapports', 'rapports-generateur', role: 'direction', taille: Size(1440, 1500)),
  // ---- Nouveautés du 03/12/2026 (archivage en masse, suppression définitive en masse, facturation de fin de prise en charge).
  _Cap('nv-01-archiver-selection', 'm1-patients', role: 'admin', gestes: [cocherLignes(2)], taille: Size(1440, 1000)),
  _Cap('nv-02-archives-selection', 'm1-patients', role: 'admin', preparer: _deuxPatientsArchives, gestes: [toucherTexte('Archivés'), cocherLignes(2)], taille: Size(1440, 1000)),
  _Cap('nv-03-facturer-ambulatoire', 'm2-salle-soins', role: 'admin', gestes: [toucherCle('fin-prise-en-charge:ambulatoire'), attendre(4)], taille: Size(1440, 1000)),
  _Cap('nv-04-recherche-voir-plus', 'dash-receptionniste', role: 'reception', gestes: [toucherCle('recherche-globale'), saisir('recherche-champ', 'pa')], taille: Size(1440, 1000)),
  // ---- Lots 1 et 2 des écrans (08-09/12/2026) : accueil du jour, urgences et santé publique, soins infirmiers, salle de naissance, laboratoire, pharmacie, caisse, assurances,
  // comptabilité, pilotage ; mentions « adopté par la Direction » et listes réglables. Les fenêtres s'ouvrent par leur bouton d'en-tête.
  _Cap('300-venues-du-jour', 'm2-venues-jour', role: 'reception', taille: Size(1440, 1000), preparer: _demoEcrans),
  _Cap('301-tri-arrivee', 'm2-tri-arrivee', role: 'reception', taille: Size(1440, 1100), gestes: [toucherBouton('Nouveau tri')], preparer: _demoEcrans),
  _Cap('302-urgences', 'm2-urgences', taille: Size(1440, 1000), preparer: _demoEcrans),
  _Cap('303-maladies-declaration', 'm2-maladies-declaration', taille: Size(1440, 1000), preparer: _demoEcrans),
  _Cap('304-vaccinations', 'm2-vaccinations', taille: Size(1440, 1000), preparer: _demoEcrans),
  _Cap('305-maladies-chroniques', 'm2-maladies-chroniques', taille: Size(1440, 1000), preparer: _demoEcrans),
  _Cap('306-transmissions', 'm3-transmissions', taille: Size(1440, 1000), preparer: _demoEcrans),
  _Cap('307-evaluations-infirmieres', 'm3-evaluations-infirmieres', taille: Size(1440, 1000), preparer: _demoEcrans),
  _Cap('308-bilan-hydrique', 'm3-bilan-hydrique', taille: Size(1440, 1000), preparer: _demoEcrans),
  _Cap('309-transferts-services', 'm3-transferts-services', taille: Size(1440, 1100), gestes: [toucherBouton('Nouveau transfert')], preparer: _demoEcrans),
  _Cap('310-salle-naissance', 'm4-salle-naissance', taille: Size(1440, 1000), preparer: _demoEcrans),
  _Cap('311-vaccination-nouveau-ne', 'm4-vaccination-nouveau-ne', taille: Size(1440, 1000), preparer: _demoEcrans),
  _Cap('312-comptes-rendus-imagerie', 'm2-comptes-rendus-imagerie', taille: Size(1440, 1000), preparer: _demoEcrans),
  _Cap('313-controle-qualite', 'm5-controle-qualite', taille: Size(1440, 1000), preparer: _demoEcrans),
  _Cap('314-sous-traitance', 'm5-sous-traitance', taille: Size(1440, 1000), preparer: _demoEcrans),
  _Cap('315-demandes-services', 'm6-demandes-services', taille: Size(1440, 1000), preparer: _demoEcrans),
  _Cap('316-kits-urgence', 'm6-kits-urgence', taille: Size(1440, 1000), preparer: _demoEcrans),
  _Cap('317-rappels-lots', 'm6-rappels-lots', taille: Size(1440, 1000), preparer: _demoEcrans),
  _Cap('318-retours-fournisseurs', 'm7-retours-fournisseurs', taille: Size(1440, 1000), preparer: _demoEcrans),
  _Cap('319-file-encaissement', 'm8-file-encaissement', taille: Size(1440, 1000), preparer: (m) {
    _sessionPour(m, 'admin');
    _demoEcrans(m);
  }),
  _Cap('320-cautions', 'm8-cautions', taille: Size(1440, 1000), preparer: (m) {
    _sessionPour(m, 'admin');
    _demoEcrans(m);
  }),
  _Cap('321-recettes-caissiers', 'm8-recettes-caissiers', taille: Size(1440, 1000), preparer: _demoEcrans),
  _Cap('322-accords-prealables', 'm9-accords-prealables', taille: Size(1440, 1000), preparer: _demoEcrans),
  _Cap('323-extrait-compte-assureur', 'm9-extrait-compte', taille: Size(1440, 1000), preparer: _demoEcrans),
  _Cap('324-rapprochement-mecef-compta', 'mecef-rapprochement-compta', taille: Size(1440, 1000), preparer: _demoEcrans),
  _Cap('325-comptes-tiers', 'm12-comptes-tiers', taille: Size(1440, 1000), preparer: _demoEcrans),
  _Cap('326-cloture-mensuelle', 'm12-cloture-mensuelle', taille: Size(1440, 1000), preparer: _demoEcrans),
  _Cap('327-export-comptable', 'm12-export-comptable', taille: Size(1440, 1100), gestes: [toucherBouton('Exporter (format choisi)')], preparer: _demoEcrans),
  _Cap('328-stats-assurances', 'pil-stats-assurances', taille: Size(1440, 1000), preparer: _demoEcrans),
  _Cap('329-evenements-indesirables', 'm13-evenements-indesirables', taille: Size(1440, 1000), preparer: _demoEcrans),
  _Cap('330-parametre-contresigner', 'cfg-systeme', role: 'admin', taille: Size(1440, 1000), gestes: [toucherTexte('Paramètres'), toucherClePrefixe('parametre:valider:')]),
  _Cap('331-gerer-la-liste', 'cfg-systeme', role: 'admin', mode: ModePoste.mere, taille: Size(1440, 1100), gestes: [toucherTexte('Paramètres'), toucherClePrefixe('parametre:liste:')]),
  // ---- Maternité (spécification du 08/12/2026, décisions du 09/12/2026) : ruban « Maternité » et ses cinq écrans ajoutés, sous le rôle de la sage-femme.
  _Cap('340-ruban-maternite', 'm4-dossier-obstetrical', role: 'sage_femme', gestes: [toucherCle('domaine-Maternité')], preparer: _demoEcrans),
  _Cap('341-mat-hospitalisation', 'm4-hospitalisation', role: 'sage_femme', taille: Size(1440, 1000), preparer: _demoEcrans),
  _Cap('342-suites-couches', 'm4-suites-couches', role: 'sage_femme', taille: Size(1440, 1000), preparer: _demoEcrans),
  _Cap('343-avortements', 'm4-avortements', role: 'sage_femme', taille: Size(1440, 1000), preparer: _demoEcrans),
  _Cap('344-saa', 'm4-saa', role: 'sage_femme', taille: Size(1440, 1000), preparer: _demoEcrans),
  _Cap('345-mat-demande-imagerie', 'm4-demande-imagerie', role: 'sage_femme', taille: Size(1440, 1000), preparer: _demoEcrans),
  // Dépense avec pièce jointe et fiches de soins imprimées (Direction, 10/12/2026).
  _Cap('350-nouvelle-depense', 'm12-depenses', role: 'comptable', taille: Size(1440, 1300), gestes: [toucherBouton('Nouvelle dépense')]),
  _Cap('351-fiche-surveillance-impression', 'm3-surveillance', taille: Size(1440, 1800), gestes: [toucherCle('surveillance:imprimer')]),
  _Cap('352-fiche-transfusion-vierge', 'm3-transfusion', taille: Size(1440, 1800), gestes: [toucherCle('transfusion:fiche-vierge'), toucherCle('transfusion:fiche-vierge:imprimer')]),
];

/// MANUELS PAR PROFIL (docs/manuels/generer-profils.mjs --plan) : `SIGH_PROFILS=1` (ou une liste d'identifiants de profil séparés par des virgules) remplace la
/// liste ci-dessus par celle du plan `docs/manuels/src/profils/plan-captures.json` : les captures du manuel complet prises avec un autre rôle, REFAITES avec le
/// rôle du profil et le MÊME geste, plus les écrans propres au profil (tableau de bord, ruban, écrans nommés). Sortie : `<profil>--<capture>.png/.json`.
final String? _profils = Platform.environment['SIGH_PROFILS'];

List<_Cap> _capturesProfils() {
  final f = File('../../docs/manuels/src/profils/plan-captures.json');
  if (!f.existsSync()) return const [];
  final plan = ((jsonDecode(f.readAsStringSync()) as Map)['profils'] as Map).cast<String, List>();
  final voulus = (_profils == null || _profils == '1') ? null : _profils!.split(',');
  final vus = <String>{};
  final sortie = <_Cap>[];
  for (final e in plan.entries) {
    if (voulus != null && !voulus.contains(e.key)) continue;
    for (final x in e.value.cast<Map>()) {
      final nom = '${x['sortie']}';
      if (!vus.add(nom)) continue;
      final role = '${x['role']}';
      final type = x['type'] as String?;
      if (type == null) {
        final o = _captures.firstWhere((c) => c.nom == x['originale']);
        sortie.add(_Cap(nom, o.ecran,
            role: role, gestes: o.gestes, session: o.session, jeuDeTest: o.jeuDeTest, taille: o.taille, mode: o.mode, posteNeuf: o.posteNeuf,
            // Les écrans de caisse sont verrouillés sans session ouverte AU NOM du rôle qui les voit (ses boutons sont absents) : après la préparation d'origine
            // (faite pour l'administrateur), la capture ouvre une session de test au nom du rôle du profil, si une session de test peut s'ouvrir.
            preparer: (m) async {
              await o.preparer?.call(m);
              if (o.ecran != null && o.ecran!.startsWith('m8-')) {
                try {
                  _sessionPour(m, role);
                } catch (_) {}
              }
            }));
      } else {
        // Un tableau de bord peut ouvrir un rappel du jour (laboratoire : « Rappel du laboratoire ») : seule la capture `accueil` le montre ; les autres
        // en prennent connaissance d'abord, sinon le geste tombe sur le fond de la modale, qui la ferme, et la capture montre le tableau de bord nu.
        final prendreConnaissance = type == 'accueil' ? <Geste>[] : [toucherBouton('J’ai pris connaissance')];
        final List<Geste> gestes = [
          ...prendreConnaissance,
          ...switch (type) {
            'ruban' => [toucherCle('domaine-${x['domaine']}')],
            'recherche' => [toucherCle('recherche-globale'), saisir('recherche-champ', 'para')],
            'notifications' => [toucherCle('barre-cloche')],
            'profil' => [toucherCle('barre-profil')],
            _ => <Geste>[],
          },
        ];
        sortie.add(_Cap(nom, '${x['ecran']}', role: role, gestes: gestes, taille: type == 'ecran' ? const Size(1440, 1000) : _taille));
      }
    }
  }
  return sortie;
}

List<double> _rect(Rect r) => [r.left, r.top, r.width, r.height].map((v) => (v * 10).roundToDouble() / 10).toList();

Size _tailleCourante = _taille;

bool _visible(Rect r) => r.width > 0 && r.height > 0 && r.right > 0 && r.bottom > 0 && r.left < _tailleCourante.width && r.top < _tailleCourante.height;

/// Les repères de l'écran : boutons du kit (libellé), clés textuelles, infobulles, onglets.
Map<String, Object?> _reperes(WidgetTester t) {
  final boutons = <Map<String, Object?>>[];
  for (final e in find.byType(BoutonSigh).evaluate()) {
    final w = e.widget as BoutonSigh;
    final ro = e.renderObject;
    if (ro is! RenderBox || !ro.hasSize || !ro.attached) continue;
    final r = ro.localToGlobal(Offset.zero) & ro.size;
    if (_visible(r)) boutons.add({'libelle': w.libelle, 'rect': _rect(r)});
  }
  for (final e in find.byType(BoutonIcone).evaluate()) {
    final w = e.widget as BoutonIcone;
    final ro = e.renderObject;
    if (ro is! RenderBox || !ro.hasSize || !ro.attached) continue;
    final r = ro.localToGlobal(Offset.zero) & ro.size;
    if (_visible(r)) boutons.add({'libelle': w.libelle, 'icone': true, 'rect': _rect(r)});
  }
  for (final e in find.byWidgetPredicate((w) => w is Semantics && (w.properties.label ?? '').startsWith('Sélectionner')).evaluate()) {
    final ro = e.renderObject;
    if (ro is! RenderBox || !ro.hasSize || !ro.attached) continue;
    final r = ro.localToGlobal(Offset.zero) & ro.size;
    if (_visible(r)) boutons.add({'libelle': (e.widget as Semantics).properties.label, 'case': true, 'rect': _rect(r)});
  }
  final cles = <String, Object?>{};
  for (final e in find.byWidgetPredicate((w) => w.key is ValueKey<String>).evaluate()) {
    final k = (e.widget.key as ValueKey<String>).value;
    if (k.startsWith('[') || cles.containsKey(k)) continue;
    final ro = e.renderObject;
    if (ro is! RenderBox || !ro.hasSize || !ro.attached) continue;
    final r = ro.localToGlobal(Offset.zero) & ro.size;
    if (_visible(r)) cles[k] = _rect(r);
  }
  final infos = <Map<String, Object?>>[];
  for (final e in find.byType(Tooltip).evaluate()) {
    final w = e.widget as Tooltip;
    final ro = e.renderObject;
    if (ro is! RenderBox || !ro.hasSize || !ro.attached || (w.message ?? '').isEmpty) continue;
    final r = ro.localToGlobal(Offset.zero) & ro.size;
    if (_visible(r)) infos.add({'message': w.message, 'rect': _rect(r)});
  }
  final onglets = <Map<String, Object?>>[];
  for (final e in find.byType(Tab).evaluate()) {
    final w = e.widget as Tab;
    final ro = e.renderObject;
    if (ro is! RenderBox || !ro.hasSize || !ro.attached) continue;
    final r = ro.localToGlobal(Offset.zero) & ro.size;
    if (_visible(r)) onglets.add({'libelle': w.text ?? '', 'rect': _rect(r)});
  }
  // Aucun texte de l'écran n'est écrit (noms de patients) : seuls les repères géométriques servent aux flèches.
  return {'boutons': boutons, 'cles': cles, 'infobulles': infos, 'onglets': onglets};
}

void main() {
  setUpAll(() async {
    await chargerPolices();
    // La famille « monospace » (identifiants d'appairage, empreintes, chemins) n'existe pas dans le banc d'essai : sans police, elle se dessine en carrés pleins. On lui donne Liberation Mono.
    final monospace = FontLoader('monospace');
    for (final f in ['Regular', 'Bold']) {
      monospace.addFont(Future.value(ByteData.view(File('assets/polices/pdf/LiberationMono-$f.ttf').readAsBytesSync().buffer)));
    }
    await monospace.load();
    // Le hachage d'essai (rapide) : la création du premier compte de l'assistant d'installation ne prend pas de longues secondes.
    ServiceIdentifiants.parametres = AccParametresHachage.tests;
  });
  setUp(() => CoquePoste.panneauOuvertAuDemarrage = false);
  tearDown(() {
    ToastsSigh.viderPourTests();
    mrbSourceInjectee = null;
    sourceRepriseInjectee = null;
    SelecteursImport.reinitialiser();
  });

  for (final c in _profils != null ? _capturesProfils() : _captures) {
    testWidgets('capture manuel : ${c.nom}', skip: _sortie == null, (t) async {
      _tailleCourante = c.taille;
      t.view.physicalSize = c.taille;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      Magasin? neuf;
      if (c.posteNeuf) {
        const noms = ['audit', 'utilisateurs', 'rbac', 'tentativesConnexion', 'personnel', 'soignants', 'rolesBase', 'support'];
        neuf = anonymiser(Magasin.depuisDossier(noms, 'assets/donnees/jeu'), noms);
        await t.runAsync(() => ServiceInstallation.de(neuf!).attacher(StockageMemoire(), const ParametresPoste(uuidPoste: 'poste-demo')));
      }
      Magasin? prepare;
      if (neuf == null) {
        prepare = c.jeuDeTest
            ? Magasin.depuisDossier(Magasin.collectionsDuJeu)
            : anonymiser(Magasin.depuisDossier(Magasin.collectionsDuJeu, 'assets/donnees/jeu'), Magasin.collectionsDuJeu);
        await t.runAsync(() async => c.preparer?.call(prepare!));
      }
      await t.pumpWidget(RepaintBoundary(
          key: const Key('cap-manuel'),
          child: SighPoste(
              key: UniqueKey(),
              donnees: _donnees,
              config: ConfigPoste(mode: c.mode, role: c.role),
              ecranInitial: c.ecran,
              // Le jeu de démonstration LIVRÉ avec le poste (assets/donnees/jeu) : noms fictifs de Baguidi, jamais le jeu de test.
              magasin: neuf ?? prepare,
              session: c.session?.call(),
              horloge: () => _le)));
      await _pomper(t, 6);
      for (final g in c.gestes) {
        await g(t);
      }
      await t.runAsync(() => Future.delayed(const Duration(milliseconds: 200)));
      await _pomper(t, 2);
      // GARDE : aucun texte de l'écran ne porte le nom d'un agent réel (le jeu livré est anonymisé ; un oubli ferait échouer la capture, sans image).
      final textes = [
        for (final e in find.byWidgetPredicate((w) => w is RichText).evaluate()) (e.widget as RichText).text.toPlainText(),
        for (final e in find.byType(EditableText).evaluate()) (e.widget as EditableText).controller.text,
      ].join('\n');
      final reels = trouves(textes, _nomsReels);
      expect(reels, isEmpty, reason: '${c.nom} : nom(s) d’agent réel à l’écran : ${reels.join(', ')}');
      final reperes = _reperes(t);
      await t.runAsync(() async {
        final RenderRepaintBoundary b = t.renderObject(find.byKey(const Key('cap-manuel')));
        final ui.Image img = await b.toImage(pixelRatio: 1.25);
        final d = await img.toByteData(format: ui.ImageByteFormat.png);
        Directory(_sortie!).createSync(recursive: true);
        File('$_sortie/${c.nom}.png').writeAsBytesSync(d!.buffer.asUint8List());
        File('$_sortie/${c.nom}.json').writeAsStringSync(const JsonEncoder.withIndent(' ').convert({
          'nom': c.nom,
          'ecran': c.ecran,
          'role': c.role,
          'taille': [c.taille.width, c.taille.height],
          'echelle': 1.25,
          ...reperes,
        }));
      });
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 20));
    });
  }
}
