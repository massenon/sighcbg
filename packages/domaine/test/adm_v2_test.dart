import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

/// Vague 2 de l'administration, de la GED et des rapports (Direction, 06/12/2026) : règles pures de `adm_v2.dart`.
void main() {
  final le = DateTime(2026, 12, 6, 10);

  group('Courriers', () {
    test('le statut se dérive de l’ancien traitement et suit le circuit', () {
      expect(admStatutCourrierCode({'traitement': 'en_attente'}), 'recu');
      expect(admStatutCourrierCode({'traitement': 'traite'}), 'traite');
      expect(admStatutCourrierCode({'statutCourrier': 'archive', 'traitement': 'traite'}), 'archive');
      expect(admRefusStatutCourrier({'statutCourrier': 'recu'}, 'archive')?.code, 'COURRIER_TRANSITION_INTERDITE');
      expect(admRefusStatutCourrier({'statutCourrier': 'archive'}, 'en_cours')?.code, 'COURRIER_ARCHIVE');
      expect(admRefusStatutCourrier({'statutCourrier': 'traite'}, 'archive'), isNull);
      final p = admChangerStatutCourrier({'statutCourrier': 'traite'}, 'archive', par: 'Agent', le: le);
      expect(p['traitement'], 'traite');
      expect((p['historique'] as List).length, 1);
    });

    test('imputer : service obligatoire, un courrier reçu passe en cours', () {
      expect(admRefusImputation({}, service: ' ')?.code, 'IMPUTATION_SANS_SERVICE');
      final p = admImputer({'traitement': 'en_attente'}, service: 'Direction', agent: 'Agent A', consigne: 'Répondre', par: 'Secrétariat', le: le);
      expect(p['statutCourrier'], 'en_cours');
      expect(p['affecteA'], 'Direction');
      expect((p['imputations'] as List).single, containsPair('consigne', 'Répondre'));
    });

    test('courrier médical : lien au patient, confidentialité, lettre d’orientation', () {
      expect(admCourrierMedical({'patientCode': 'X/1/26'}), isTrue);
      expect(admCourrierLisible({'confidentialite': 'medical'}, peutLireConfidentiel: false), isFalse);
      expect(admCourrierLisible({'confidentialite': 'ordinaire'}, peutLireConfidentiel: false), isTrue);
      expect(admRefusLettreOrientation({})?.code, 'COURRIER_SANS_PATIENT');
      expect(admRefusLettreOrientation({'patientCode': 'X/1/26'}), isNull);
    });
  });

  group('Notes de service', () {
    final note = {'objet': 'Objet', 'texte': 'Texte', 'statutNote': 'brouillon'};
    test('circuit : soumettre, publier réservé à la Direction, renvoi motivé', () {
      expect(admRefusTransitionNote({'statutNote': 'brouillon'}, 'soumise', direction: false)?.code, 'NOTE_INCOMPLETE');
      expect(admRefusTransitionNote(note, 'soumise', direction: false), isNull);
      final soumise = {...note, 'statutNote': 'soumise'};
      expect(admRefusTransitionNote(soumise, 'publiee', direction: false)?.code, 'NOTE_RESERVEE_DIRECTION');
      expect(admRefusTransitionNote(soumise, 'brouillon', direction: true)?.code, 'NOTE_RENVOI_SANS_MOTIF');
      expect(admRefusTransitionNote(soumise, 'publiee', direction: true), isNull);
      expect(admRefusTransitionNote(note, 'publiee', direction: true)?.code, 'NOTE_TRANSITION_INTERDITE');
      final p = admTransitionNote(soumise, 'publiee', par: 'La Direction', le: le);
      expect(p['signePar'], 'La Direction');
      expect(admRefusModifierNote({...soumise, ...p})?.code, 'NOTE_FIGEE');
    });

    test('accusé de lecture nominatif, une fois', () {
      final publiee = {...note, 'statutNote': 'publiee'};
      expect(admRefusAccuse(note, 'Agent A')?.code, 'NOTE_NON_PUBLIEE');
      expect(admRefusAccuse(publiee, '')?.code, 'ACCUSE_ANONYME');
      final lu = {...publiee, ...admAccuserLecture(publiee, nom: 'Agent A', role: 'infirmier', le: le)};
      expect(admRefusAccuse(lu, 'Agent A')?.code, 'ACCUSE_DEJA');
      expect(admNonLecteurs(lu, ['Agent A', 'Agent B']), ['Agent B']);
    });
  });

  group('Missions d’ambulance', () {
    test('compteurs, véhicule, tarif, facturation', () {
      expect(admKmParcourus({'kmDepart': 1000, 'kmRetour': 1042}), 42);
      expect(admKmParcourus({'kilometrage': 12}), 12);
      expect(admRefusCompteurs(100, 90)?.code, 'KM_RETOUR_INFERIEUR');
      expect(admRefusCompteurs(100, null, cloture: true)?.code, 'KM_MANQUANTS');
      final v = {'id': 'V1', 'libelle': 'Véhicule 1', 'disponibilite': 'disponible'};
      expect(admRefusVehicule({...v, 'disponibilite': 'maintenance'}, const [])?.code, 'VEHICULE_INDISPONIBLE');
      expect(admRefusVehicule(v, [{'id': 'M1', 'etat': 'en_cours', 'vehiculeId': 'V1'}], missionId: 'M2')?.code, 'VEHICULE_EN_INTERVENTION');
      expect(admRefusVehicule(v, [{'id': 'M1', 'etat': 'en_cours', 'vehiculeId': 'V1'}], missionId: 'M1'), isNull);
      expect(admDisponibiliteParMission('en_cours'), 'en_course');
      expect(admTarifMission(10, forfait: 100, parKm: 7).total, 170);
      expect(admRefusFacturationMission({'etat': 'en_cours'})?.code, 'MISSION_NON_CLOTUREE');
      expect(admRefusFacturationMission({'etat': 'terminee', 'imputation': 'personnel'})?.code, 'MISSION_DEJA_FACTUREE');
      expect(admRefusFacturationMission({'etat': 'terminee', 'patientCode': 'P', 'kmDepart': 1, 'kmRetour': 3}), isNull);
      expect(admDisponibilite('maintenance').libelle, 'En maintenance');
    });

    test('échéances du répertoire', () {
      final a = admAlertesEcheances({'echeanceAssurance': '2026-12-01', 'echeanceVisite': '2026-12-20', 'autre': 1}, le, joursAlerte: 30);
      expect(a.length, 2);
      expect(a.first, startsWith('Assurance échue'));
      expect(admAlertesEcheances({'echeanceVisite': '2027-06-20'}, le, joursAlerte: 30), isEmpty);
    });
  });

  test('carnet d’entretien : ticket de panne, résolution, coût', () {
    expect(admRefusEntreeCarnet({'type': 'panne', 'date': '2026-12-01', 'description': 'x', 'cout': -1})?.code, 'CARNET_COUT_NEGATIF');
    var m = <String, Object?>{'etat': 'service'};
    m = {...m, ...admAjouterAuCarnet(m, {'type': 'panne', 'date': '2026-12-01', 'description': 'Écran', 'cout': 1000}, par: 'T', le: le)};
    expect(m['etat'], 'panne');
    m = {...m, ...admAjouterAuCarnet(m, {'type': 'preventive', 'date': '2026-12-02', 'description': 'Révision'}, par: 'T', le: le)};
    expect(m['dernierEntretien'], '2026-12-02');
    final ticket = admCarnet(m).first['id'] as String;
    m = {...m, ...admStatutTicket(m, ticket, 'resolu', par: 'T', le: le)};
    expect(m['etat'], 'service');
    expect(admCoutCarnet(m).total, 1000);
    expect(admCoutCarnet(m).sansCout, 1);
  });

  test('réclamations et avis par service', () {
    expect(admRefusStatutReclamation({}, 'cloturee')?.code, 'RECLAMATION_SANS_ACTION');
    expect(admRefusStatutReclamation({}, 'cloturee', actionCorrective: 'Rappel'), isNull);
    expect(admRefusStatutReclamation({'statutReclamation': 'cloturee'}, 'ouverte')?.code, 'RECLAMATION_CLOTUREE');
    final avis = admAvisParService([
      {'service': 'Maternité'},
      {'service': 'Maternité', 'statutReclamation': 'cloturee'},
    ], [
      {'service': 'Maternité', 'n': 4},
      {'service': 'Maternité', 'n': 5},
    ], note: (r) => (r['n'] as num).toDouble());
    expect(avis.single.reclamations, 2);
    expect(avis.single.ouvertes, 1);
    expect(avis.single.noteMoyenne, 4.5);
  });

  test('GED : durées en paramètre (aucune semée), verrouillage du versement', () {
    expect(gedDureesConservation(''), isEmpty);
    final d = gedDureesConservation('contrat=10; courrier=5; x=abc');
    expect(d, {'contrat': 10, 'courrier': 5});
    expect(gedEtatConservation({'categorie': 'bulletin', 'date': '2000-01-01'}, d, le), 'a_valider');
    expect(gedEtatConservation({'categorie': 'courrier', 'date': '2000-01-01'}, d, le), 'echue');
    expect(gedEtatConservation({'categorie': 'contrat', 'date': '2026-01-01'}, d, le), 'en_cours');
    expect(gedRefusVerser({'etatValidation': 'en_attente'})?.code, 'GED_NON_VALIDE');
    final v = {'etatValidation': 'valide', ...gedVerser({'etatValidation': 'valide'}, par: 'A', le: le)};
    expect(gedRefusModifier(v)?.code, 'GED_ARCHIVE_VERROUILLE');
    expect(gedRefusVerser(v)?.code, 'GED_DEJA_VERSE');
  });

  test('états de la Direction : N / N-1, non calculable n’est pas zéro', () {
    expect(const AdmComparaison('CA', 120, 100).variation, 20);
    expect(const AdmComparaison('CA', 120, 0).variationTexte, 'non calculable');
    expect(const AdmComparaison('CA', null, 10).formater(null), 'non calculable');
    expect(admRatio(1, 0), isNull);
    final s = admValeurStock([
      {'stock': 10, 'cump': 25},
      {'stock': 2, 'prixAchat': 100},
      {'stock': 3},
    ]);
    expect(s.valeur, 450);
    expect(s.sansCout, 1);
  });

  test('synthèse de gestion : N comparé à N-1, non calculable dit', () {
    int ms(String d) => DateTime.parse('${d}T00:00:00Z').millisecondsSinceEpoch;
    final s = admSyntheseDirection(
      factures: [
        {'date': '2026-11-10', 'montantTTC': 1000, 'montantPaye': 800},
        {'date': '2025-11-10', 'montantTTC': 500, 'montantPaye': 500},
      ],
      facturesMere: const [],
      bulletins: [
        {'annee': 2026, 'mois': 10, 'brut': 300},
      ],
      consultations: [
        {'date': '2026-11-11T10:00:00Z', 'specialiteLibelle': 'Pédiatrie'},
        {'date': '2025-11-11T10:00:00Z', 'specialiteLibelle': 'Pédiatrie'},
      ],
      produits: [
        {'stock': 2, 'cump': 10}
      ],
      reponses: [
        {'date': '2026-11-12', 'reponses': {'Q1': 4, 'Q2': 5, 'Q3': 'Oui'}}
      ],
      n: (debut: ms('2026-11-01'), fin: ms('2026-11-30')),
      n1: (debut: ms('2025-11-01'), fin: ms('2025-11-30')),
    );
    final ca = s.lignes.first;
    expect(ca.n, 1000);
    expect(ca.n1, 500);
    expect(ca.variation, 100);
    expect(s.lignes.firstWhere((l) => l.libelle.startsWith('Taux de rejet')).n, isNull);
    expect(s.lignes.firstWhere((l) => l.libelle.startsWith('Masse salariale (')).n, 300);
    expect(s.lignes.firstWhere((l) => l.libelle.startsWith('Masse salariale /')).n, 30);
    expect(s.lignes.firstWhere((l) => l.libelle.startsWith('Valeur du stock')).n, 20);
    expect(s.lignes.firstWhere((l) => l.libelle.startsWith('Satisfaction')).n, 4.5);
    expect(s.frequentation.single.n, 1);
    expect(s.frequentation.single.n1, 1);
  });
}
