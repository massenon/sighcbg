import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

/// La PROGRAMMATION DU BLOC (23/11/2026) : conflits nommés de salle et de personne, créneaux, taux d'occupation (non calculable n'est pas zéro), transitions, consentement signé et son empreinte,
/// dossier opératoire, gardes d'écriture.
Map<String, Object?> salle({String id = 'S1', String? debut = '08:00', String? fin = '16:00', List<int>? jours}) =>
    {'id': id, 'statut': 'actif', 'libelle': 'Salle $id', if (debut != null) 'ouvertureDebut': debut, if (fin != null) 'ouvertureFin': fin, if (jours != null) 'joursOuverts': jours};

Map<String, Object?> interv(String id, {String salleId = 'S1', String date = '2026-11-23', String heure = '09:00', int duree = 60, String etat = blocEtatProgrammee, List<String> equipe = const ['P1'], bool urgence = false}) => {
      'id': id,
      'reference': 'INT-$id',
      'statut': 'actif',
      'etat': etat,
      'patientId': 'PAT1',
      'patientCode': 'CBG/1/26',
      'patient': 'TIAMOU Bodje',
      'acte': 'Hernie',
      'salleId': salleId,
      'date': date,
      'heure': heure,
      'dureeMinutes': duree,
      'urgence': urgence,
      'equipe': [
        for (final (i, p) in equipe.indexed) {'personnelId': p, 'nom': 'Agent $p', 'poste': i == 0 ? blocPosteOperateur : blocPosteAnesthesie}
      ],
    };

Map<String, Object?> saisie({String salleId = 'S1', String heure = '09:00', int duree = 60, List<String> equipe = const ['P1'], bool urgence = false}) =>
    interv('NEW', salleId: salleId, heure: heure, duree: duree, equipe: equipe, urgence: urgence)..remove('id');

List<String> codes(Iterable<RefusProgrammationBloc> l) => [for (final r in l) r.code];

void main() {
  group('conflits', () {
    final existantes = [interv('A', heure: '09:00', duree: 60, equipe: ['P1', 'P2'])];
    test('la salle occupée se nomme, avec l’intervention en cause', () {
      final r = blocControlerProgrammation(saisie(heure: '09:30', equipe: ['P9']), salle: salle(), existantes: existantes);
      expect(codes(r.refus), [codeBlocSalleOccupee]);
      expect(r.refus.single.motif, contains('INT-A'));
      expect(r.refus.single.geste, isNotEmpty);
    });
    test('la personne occupée se nomme même dans une autre salle', () {
      final r = blocControlerProgrammation(saisie(salleId: 'S2', heure: '09:30', equipe: ['P2']), salle: salle(id: 'S2'), existantes: existantes, nomPersonne: (p) => 'Dr $p');
      expect(codes(r.refus), [codeBlocPersonneOccupee]);
      expect(r.refus.single.motif, contains('Dr P2'));
    });
    test('deux interventions qui se suivent sans se recouvrir sont permises', () {
      final r = blocControlerProgrammation(saisie(heure: '10:00', equipe: ['P1']), salle: salle(), existantes: existantes);
      expect(r.refus, isEmpty);
      expect(blocControlerProgrammation(saisie(heure: '08:00', duree: 60, equipe: ['P1']), salle: salle(), existantes: existantes).refus, isEmpty);
    });
    test('une intervention annulée ne tient plus la salle ni l’équipe', () {
      final r = blocControlerProgrammation(saisie(), salle: salle(), existantes: [interv('A', etat: blocEtatAnnulee)]);
      expect(r.refus, isEmpty);
    });
    test('en modifiant, l’intervention ne se heurte pas à elle-même', () {
      final r = blocControlerProgrammation(interv('A', heure: '09:15'), salle: salle(), existantes: existantes, ignorerId: 'A');
      expect(r.refus, isEmpty);
    });
    test('la même personne deux fois, une équipe sans chirurgien, une durée nulle', () {
      final v = saisie(duree: 0);
      v['equipe'] = [
        {'personnelId': 'P1', 'poste': blocPosteAnesthesie},
        {'personnelId': 'P1', 'poste': blocPosteSoinsBloc},
      ];
      final r = blocControlerProgrammation(v, salle: salle(), existantes: const []);
      expect(codes(r.refus), containsAll([codeBlocDureeInvalide, codeBlocPersonneEnDouble, codeBlocEquipeSansOperateur]));
    });
    test('patient, acte et salle sont requis', () {
      final r = blocControlerProgrammation({'dureeMinutes': 30, 'date': '2026-11-23', 'heure': '09:00', 'equipe': []}, salle: null, existantes: const []);
      expect(codes(r.refus), containsAll([codeBlocPatientRequis, codeBlocActeRequis, codeBlocSalleRequise]));
    });
    test('après synchronisation, deux postes hors ligne laissent un chevauchement qui se SIGNALE', () {
      final l = blocConflitsExistants([interv('A', equipe: ['P1']), interv('B', heure: '09:30', equipe: ['P1'])]);
      expect(l.map((x) => x.cause), [codeBlocSalleOccupee, codeBlocPersonneOccupee]);
    });
  });

  group('créneau d’ouverture', () {
    test('hors plage : refus nommé ; urgence : signalement, jamais refus', () {
      final hors = blocControlerProgrammation(saisie(heure: '15:30', duree: 60), salle: salle(), existantes: const []);
      expect(codes(hors.refus), [codeBlocHorsCreneau]);
      final urg = blocControlerProgrammation(saisie(heure: '15:30', duree: 60, urgence: true), salle: salle(), existantes: const []);
      expect(urg.refus, isEmpty);
      expect(codes(urg.alertes), [codeBlocHorsCreneau]);
    });
    test('un jour fermé refuse ; sans plage, rien n’est refusé (pas de valeur devinée)', () {
      // 2026-11-23 est un lundi (1).
      expect(codes(blocControlerProgrammation(saisie(), salle: salle(jours: [2, 3]), existantes: const []).refus), [codeBlocHorsCreneau]);
      expect(blocControlerProgrammation(saisie(heure: '23:00'), salle: salle(debut: null, fin: null), existantes: const []).refus, isEmpty);
    });
  });

  group('taux d’occupation', () {
    test('minutes occupées sur minutes ouvertes ; annulée comptée pour rien', () {
      final o = blocOccupation(salle(), [interv('A', duree: 120), interv('B', heure: '12:00', duree: 60), interv('C', heure: '14:00', etat: blocEtatAnnulee)], du: '2026-11-23', au: '2026-11-23');
      expect(o.ouvertes, 480);
      expect(o.occupees, 180);
      expect(o.taux, closeTo(37.5, 1e-9));
      expect(o.interventions, 2);
    });
    test('l’intervention est ramenée à la plage ; les jours fermés ne comptent pas', () {
      final o = blocOccupation(salle(jours: [1, 2, 3, 4, 5]), [interv('A', heure: '15:00', duree: 120)], du: '2026-11-23', au: '2026-11-29');
      expect(o.ouvertes, 5 * 480);
      expect(o.occupees, 60);
    });
    test('sans plage d’ouverture : non calculable (null), pas zéro', () {
      final o = blocOccupation(salle(debut: null, fin: null), [interv('A')], du: '2026-11-23', au: '2026-11-23');
      expect(o.taux, isNull);
    });
  });

  group('états', () {
    test('démarrer sans consentement signé est refusé, sauf urgence', () {
      final i = interv('A');
      expect(blocRefusTransition(i, blocEtatEnCours)!.code, codeBlocSansConsentement);
      expect(blocRefusTransition(i, blocEtatEnCours, consentementSigne: true), isNull);
      expect(blocRefusTransition(interv('U', urgence: true), blocEtatEnCours), isNull);
    });
    test('l’annulation se motive ; terminer exige d’avoir démarré ; terminée et annulée sont figées', () {
      expect(blocRefusTransition(interv('A'), blocEtatAnnulee)!.code, codeBlocMotifAnnulation);
      expect(blocRefusTransition(interv('A'), blocEtatAnnulee, motif: 'Patient fébrile'), isNull);
      expect(blocRefusTransition(interv('A'), blocEtatTerminee)!.code, codeBlocTransitionInterdite);
      expect(blocRefusTransition(interv('A', etat: blocEtatEnCours), blocEtatTerminee), isNull);
      expect(blocRefusTransition(interv('A', etat: blocEtatTerminee), blocEtatAnnulee, motif: 'x')!.code, codeBlocFigee);
      expect(blocRefusTransition(interv('A', etat: blocEtatAnnulee), blocEtatEnCours)!.code, codeBlocFigee);
    });
    test('la garde d’écriture fige une intervention terminée ou annulée', () {
      final avant = interv('A', etat: blocEtatTerminee);
      expect(blocGardeIntervention('modifier', {...avant, 'heure': '10:00'}, avant), contains(codeBlocFigee));
      expect(blocGardeIntervention('modifier', {...avant, 'remarques': 'ok'}, avant), isNull);
      expect(blocGardeIntervention('modifier', {...interv('A'), 'heure': '10:00'}, interv('A')), isNull);
    });
  });

  group('consentement électronique', () {
    final texte = {'id': 'T1', 'code': 'CONS-GEN', 'version': 2, 'dateEffet': '2026-11-01', 'texte': 'Je déclare avoir compris…', 'statut': 'actif', 'validation': 'valide'};
    final i = interv('A');
    test('le texte en vigueur : le plus récent atteint ; celui de l’acte l’emporte ; aucun texte = null', () {
      final textes = [
        {...texte, 'id': 'T0', 'version': 1, 'dateEffet': '2026-01-01', 'texte': 'ancien'},
        texte,
        {...texte, 'id': 'T3', 'dateEffet': '2026-12-01', 'texte': 'futur'},
        {...texte, 'id': 'T4', 'acte': 'Hernie', 'texte': 'propre à l’acte'},
      ];
      expect(blocTexteConsentement(textes, date: '2026-11-23')!['id'], 'T1');
      expect(blocTexteConsentement(textes, date: '2026-11-23', acte: 'hernie')!['id'], 'T4');
      expect(blocTexteConsentement(textes, date: '2026-06-01')!['id'], 'T0');
      expect(blocTexteConsentement(const [], date: '2026-11-23'), isNull);
    });
    test('refus nommés de la signature', () {
      RefusProgrammationBloc? r(String nom, String q, {String lien = '', bool deja = false, Map<String, Object?>? t, Map<String, Object?>? inter}) =>
          blocRefusSignature(intervention: inter ?? i, texte: t, signataire: nom, qualite: q, lien: lien, dejaSigne: deja);
      expect(r('Y', blocQualitePatient)!.code, codeConsentementTexteAbsent);
      expect(r('', blocQualitePatient, t: texte)!.code, codeConsentementSignataire);
      expect(r('Y', 'tiers', t: texte)!.code, codeConsentementQualite);
      expect(r('Y', blocQualiteRepresentant, t: texte)!.code, codeConsentementRepresentant);
      expect(r('Y', blocQualitePatient, t: texte, deja: true)!.code, codeConsentementDejaSigne);
      expect(r('Y', blocQualitePatient, t: texte, inter: interv('A', etat: blocEtatTerminee))!.code, codeConsentementInterventionClose);
      expect(r('Y', blocQualiteRepresentant, lien: 'mère', t: texte), isNull);
    });
    test('l’empreinte se recalcule : une pièce modifiée n’est plus intègre ; la révocation se motive', () {
      final c = blocFicheConsentement(intervention: i, texte: texte, signataire: 'Awa Y.', qualite: blocQualitePatient, signeLe: '2026-11-23T09:00:00', par: 'U1');
      expect(c['empreinte'], hasLength(64));
      expect(c['typeDocument'], blocTypeDocumentConsentement);
      expect(blocTypeConsentementDansGed(), isTrue);
      expect(blocConsentementIntegre(c), isTrue);
      expect(blocConsentementIntegre({...c, 'texte': 'autre texte'}), isFalse);
      expect(blocConsentementValable('A', [c]), isNotNull);
      expect(blocConsentementValable('A', [{...c, 'signataire': 'Autre'}]), isNull, reason: 'pièce altérée');
      expect(blocConsentementValable('A', [{...c, 'etat': 'revoque'}]), isNull);
      expect(blocRefusRevocation(c, '  ')!.code, codeConsentementMotifRevocation);
      expect(blocRefusRevocation(c, 'Le patient retire son accord'), isNull);
      expect(blocRefusRevocation({...c, 'etat': 'revoque'}, 'x')!.code, codeConsentementNonSigne);
    });
    test('la garde fige le texte lu et la signature ; la révocation exige son motif', () {
      final c = blocFicheConsentement(intervention: i, texte: texte, signataire: 'Awa Y.', qualite: blocQualitePatient, signeLe: '2026-11-23T09:00:00', par: 'U1');
      expect(blocGardeConsentement('modifier', {...c, 'texte': 'x'}, c), startsWith('CONSENTEMENT_FIGE'));
      expect(blocGardeConsentement('modifier', {...c, 'etat': 'revoque'}, c), startsWith(codeConsentementMotifRevocation));
      expect(blocGardeConsentement('modifier', {...c, 'etat': 'revoque', 'motifRevocation': 'retrait'}, c), isNull);
      expect(blocGardeConsentement('modifier', {...c, 'etat': 'signe'}, {...c, 'etat': 'revoque'}), startsWith('CONSENTEMENT_FIGE'));
    });
  });

  group('dossier opératoire', () {
    test('réunit pré, per et post depuis les fiches existantes ; une étape manquante se signale', () {
      final i = interv('A');
      final c = blocFicheConsentement(
          intervention: i, texte: {'id': 'T1', 'code': 'C', 'version': 1, 'texte': 'texte'}, signataire: 'Awa Y.', qualite: blocQualitePatient, signeLe: '2026-11-23T08:00:00', par: 'U1');
      final etapes = blocDossierOperatoire(i, consentements: [
        c
      ], cpa: [
        {'id': 'CPA1', 'statut': 'actif', 'patientId': 'PAT1', 'date': '2026-11-20'},
        {'id': 'CPA2', 'statut': 'actif', 'patientId': 'PAT1', 'date': '2026-11-22'},
        {'id': 'CPA3', 'statut': 'actif', 'patientId': 'PAT1', 'date': '2026-11-30'}
      ], checklists: [
        {'id': 'K1', 'statut': 'actif', 'patientId': 'PAT1', 'moment': 'entree', 'dateHeure': '2026-11-23T08:50:00Z'},
        {'id': 'K2', 'statut': 'actif', 'patientId': 'PAT2', 'moment': 'sortie', 'dateHeure': '2026-11-23T10:00:00Z'},
        {'id': 'K3', 'statut': 'actif', 'patientId': 'PAT9', 'interventionId': 'A', 'moment': 'sortie', 'dateHeure': '2026-11-23T10:30:00Z'},
      ], cro: [
        {'id': 'R1', 'statut': 'actif', 'patientId': 'PAT1', 'dateOperation': '2026-11-23'}
      ]);
      final par = {for (final e in etapes) e.id: e};
      expect(par['consentement']!.faite, isTrue);
      expect(par['cpa']!.fiche!['id'], 'CPA2', reason: 'la plus récente à la date de l’intervention ou avant');
      expect(par['checklist_entree']!.fiche!['id'], 'K1');
      expect(par['checklist_sortie']!.fiche!['id'], 'K3', reason: 'le lien explicite l’emporte, la fiche d’un autre patient n’est pas reprise');
      expect(par['cra']!.faite, isFalse);
      expect(par['cro']!.faite, isTrue);
      expect([for (final e in etapes) e.phase], ['pre', 'pre', 'per', 'per', 'per', 'post']);
      expect(blocEtapesManquantes(etapes).map((e) => e.id), ['cra']);
    });
  });

  test('les gestes réservés du bloc existent, sont distincts et ne donnent aucun droit à un rôle absent', () {
    for (final g in [gesteBlocProgrammer, gesteBlocAnnuler, gesteBlocSignerConsentement]) {
      expect(gesteReserve(g), isNotNull);
    }
    final d = DroitsGestes(fiches: const []);
    expect(d.peut('caissier', gesteBlocProgrammer), isFalse);
    // Un rôle sans fiche n'a PAS de geste réservé d'origine : l'administrateur système reçoit celui-ci d'origine parce que la liste d'origine le nomme.
    final sans = DroitsGestes(fiches: [
      {'id': 'R1', 'role': 'chirurgien', 'statut': 'actif', 'droitsGestes': {gesteBlocProgrammer: false}}
    ]);
    expect(sans.peut('chirurgien', gesteBlocProgrammer), isFalse, reason: 'une décision retire même au rôle d’origine');
  });
}
