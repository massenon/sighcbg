import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

/// Le PARCOURS OPÉRATOIRE (24/11/2026) : états des étapes lus des fiches existantes, complétude, urgence, aucune écriture par la lecture.
Map<String, Object?> interv({String etat = blocEtatProgrammee, bool urgence = false, List<String> postes = const [blocPosteOperateur, blocPosteAnesthesie]}) => {
      'id': 'I1',
      'statut': 'actif',
      'etat': etat,
      'patientId': 'PAT1',
      'patientCode': 'CBG/1/26',
      'date': '2026-11-23',
      'urgence': urgence,
      'equipe': [for (final (i, p) in postes.indexed) {'personnelId': 'P$i', 'nom': 'Agent $i', 'poste': p}],
    };

EtapeParcoursBloc de(List<EtapeParcoursBloc> l, String id) => l.firstWhere((e) => e.id == id);

void main() {
  test('programmée sans aucune fiche : le pré-opératoire est « à faire », rien n’est manquant', () {
    final l = blocParcoursOperatoire(interv());
    expect(l.map((e) => e.phase).toSet(), {'pre', 'per', 'post'});
    expect(de(l, 'consentement').etat, blocEtapeAFaire);
    expect(de(l, 'cro').etat, blocEtapeAFaire);
    expect(blocCompletudeParcours(l).manquantes, 0);
    // L'équipe affectée est lue de l'intervention elle-même.
    expect(de(l, 'equipe').etat, blocEtapeFaite);
  });

  test('en cours : le pré-opératoire absent est manquant, le per-opératoire est en cours', () {
    final l = blocParcoursOperatoire(interv(etat: blocEtatEnCours));
    expect(de(l, 'cpa').etat, blocEtapeManquante);
    expect(de(l, 'checklist_entree').etat, blocEtapeEnCours);
    expect(de(l, 'surveillance').etat, blocEtapeAFaire);
  });

  test('terminée : les deux premières phases absentes sont manquantes, la dernière est en cours', () {
    final l = blocParcoursOperatoire(interv(etat: blocEtatTerminee));
    expect(de(l, 'consentement').etat, blocEtapeManquante);
    expect(de(l, 'cro').etat, blocEtapeManquante);
    expect(de(l, 'sortie').etat, blocEtapeEnCours);
  });

  test('annulée : tout est sans objet et la complétude ne compte rien', () {
    final l = blocParcoursOperatoire(interv(etat: blocEtatAnnulee));
    expect(l.every((e) => e.etat == blocEtapeSansObjet || e.faite), isTrue);
    expect(blocCompletudeParcours(l).manquantes, 0);
  });

  test('urgence : le consentement absent est signalé sans bloquer, avec sa précision', () {
    final l = blocParcoursOperatoire(interv(etat: blocEtatEnCours, urgence: true));
    expect(de(l, 'consentement').etat, blocEtapeManquante);
    expect(de(l, 'consentement').detail, contains('Urgence'));
  });

  test('les fiches existantes font les étapes : CPA avec jeûne, bilan, CRA (réveil et sortie), ordonnance, relevé', () {
    final l = blocParcoursOperatoire(
      interv(etat: blocEtatTerminee),
      consentements: [
        {'id': 'C1', 'statut': 'actif', 'interventionId': 'I1', 'etat': 'signe'}
      ],
      cpa: [
        {'id': 'A1', 'statut': 'actif', 'patientId': 'PAT1', 'date': '2026-11-20', 'jeuneConsigne': true}
      ],
      demandesAnalyses: [
        {'id': 'D1', 'statut': 'actif', 'patientId': 'PAT1', 'dateHeure': '2026-11-21T08:00:00'}
      ],
      cra: [
        {'id': 'R1', 'statut': 'actif', 'patientId': 'PAT1', 'dateOperation': '2026-11-23', 'etatReveil': 'Réveillé', 'decisionSortie': 'Retour au service'}
      ],
      ordonnances: [
        {'id': 'O1', 'statut': 'actif', 'patientCode': 'CBG/1/26', 'date': '2026-11-24'}
      ],
      constantes: [
        {'id': 'K1', 'statut': 'actif', 'patientId': 'PAT1', 'dateHeure': '2026-11-23T18:00:00', 'pouls': 80}
      ],
    );
    for (final id in ['cpa', 'jeune', 'bilan', 'reveil', 'sortie', 'prescriptions', 'surveillance', 'equipe']) {
      expect(de(l, id).faite, isTrue, reason: id);
    }
    final k = blocCompletudeParcours(l);
    expect(k.faites, lessThan(k.total));
    expect(k.pourcent, inInclusiveRange(1, 99));
  });

  test('un CPA sans consigne de jeûne : le jeûne n’est pas fait et la précision le dit ; une fiche archivée ne compte pas', () {
    final l = blocParcoursOperatoire(
      interv(etat: blocEtatEnCours),
      cpa: [
        {'id': 'A1', 'statut': 'actif', 'patientId': 'PAT1', 'date': '2026-11-20', 'jeuneConsigne': false}
      ],
      demandesAnalyses: [
        {'id': 'D1', 'statut': 'archive', 'patientId': 'PAT1', 'dateHeure': '2026-11-21T08:00:00'}
      ],
    );
    expect(de(l, 'cpa').faite, isTrue);
    expect(de(l, 'jeune').faite, isFalse);
    expect(de(l, 'jeune').detail, isNotNull);
    expect(de(l, 'bilan').faite, isFalse);
  });

  test('équipe incomplète : l’anesthésie manquante est dite', () {
    final l = blocParcoursOperatoire(interv(postes: const [blocPosteOperateur]));
    expect(de(l, 'equipe').faite, isFalse);
    expect(de(l, 'equipe').detail, 'Anesthésie non affectée.');
  });

  test('la lecture n’écrit rien : les entrées sont inchangées', () {
    final i = interv();
    final avant = i.toString();
    final cpa = [<String, Object?>{'id': 'A1', 'statut': 'actif', 'patientId': 'PAT1', 'date': '2026-11-20'}];
    final avantCpa = cpa.toString();
    blocParcoursOperatoire(i, cpa: cpa);
    expect(i.toString(), avant);
    expect(cpa.toString(), avantCpa);
  });
}
