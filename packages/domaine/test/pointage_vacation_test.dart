// Pointage rapproché des vacations (23/11/2026) : retard, départ anticipé, absence non justifiée, heures effectuées et supplémentaires, source du pointage,
// point d'entrée d'un lecteur biométrique, export des heures vers la paie (déclarations non validées, sans doublon).
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

const regles = ReglesPointageVacation(toleranceRetardMin: 10, toleranceDepartMin: 10, seuilHeuresSupMin: 30, majorationPct: 25);

JourPlanningRh jour(String date, {String type = 'permanence', String? debut = '08:00', num duree = 10, bool conge = false}) => JourPlanningRh(
      date: date,
      regime: RegimeRhResolu(date: date),
      vacation: type.isEmpty ? null : {'id': 'V$date', 'date': date, 'type': type},
      conge: conge ? {'id': 'C1', 'statutConge': 'valide'} : null,
      horaires: type.isEmpty ? null : (debut: debut, fin: debut, duree: duree, provenance: 'referentiel'),
    );

Map<String, Object?> pres(String date, String arr, String? dep, {String etat = 'present', String validation = 'valide', String? origine, String? motif}) => {
      'id': 'P$date$arr',
      'date': date,
      'employeId': 'E1',
      'etat': etat,
      'heureArrivee': arr,
      if (dep != null) 'heureDepart': dep,
      'validationEtat': validation,
      if (origine != null) 'origine': origine,
      if (motif != null) 'motifCode': motif,
    };

EcartPointage? ecart(JourPlanningRh j, List<Map<String, Object?>> p, {String aujourdhui = '2026-11-30'}) =>
    ecartPointageJour(agentId: 'E1', service: 'Soins', jour: j, presences: p, regles: regles, aujourdhui: aujourdhui);

void main() {
  group('rapprochement d\'un jour', () {
    test('conforme dans les tolérances ; heures effectuées du pointage d\'arrivée au départ', () {
      final e = ecart(jour('2026-11-10'), [pres('2026-11-10', '08:07', '18:05')])!;
      expect(e.code, ptEcartConforme);
      expect(e.minutesEffectuees, 10 * 60 - 2);
      expect(e.minutesRetard, 0);
      expect(e.minutesSup, 0, reason: '5 minutes après la fin : sous le seuil de 30');
      expect(e.compte, isTrue);
    });

    test('retard, départ anticipé, les deux', () {
      expect(ecart(jour('2026-11-10'), [pres('2026-11-10', '08:25', '18:00')])!.code, ptEcartRetard);
      expect(ecart(jour('2026-11-10'), [pres('2026-11-10', '08:25', '18:00')])!.minutesRetard, 25);
      expect(ecart(jour('2026-11-10'), [pres('2026-11-10', '08:00', '17:30')])!.code, ptEcartDepartAnticipe);
      final deux = ecart(jour('2026-11-10'), [pres('2026-11-10', '08:30', '17:30')])!;
      expect(deux.code, ptEcartRetardEtDepart);
      expect([deux.minutesRetard, deux.minutesDepartAnticipe], [30, 30]);
    });

    test('heures supplémentaires : le temps APRÈS la fin prévue, au-delà du seuil ; l\'arrivée en avance n\'en crée pas', () {
      expect(ecart(jour('2026-11-10'), [pres('2026-11-10', '08:00', '19:00')])!.minutesSup, 60);
      expect(ecart(jour('2026-11-10'), [pres('2026-11-10', '07:00', '18:00')])!.minutesSup, 0);
      expect(ecart(jour('2026-11-10'), [pres('2026-11-10', '08:00', '18:30')])!.minutesSup, 30, reason: 'pile au seuil : compte');
    });

    test('une garde de 24 heures finit le lendemain : le départ à 08:15 n\'est ni anticipé ni une heure supplémentaire', () {
      final e = ecart(jour('2026-11-10', type: 'garde', duree: 24), [pres('2026-11-10', '08:00', '08:15')])!;
      expect(e.minutesEffectuees, 24 * 60 + 15);
      expect(e.code, ptEcartConforme);
      expect(e.minutesSup, 0);
      expect(e.prevuFin, '08:00');
    });

    test('absence non justifiée : jour écoulé, rien pointé ; un jour non écoulé est « à venir » ; un congé validé ou un motif codé justifient', () {
      expect(ecart(jour('2026-11-10'), [])!.code, ptEcartAbsenceNonJustifiee);
      expect(ecart(jour('2026-11-30'), [], aujourdhui: '2026-11-30')!.code, ptEcartAVenir);
      expect(ecart(jour('2026-12-02'), [])!.code, ptEcartAVenir);
      expect(ecart(jour('2026-11-10', conge: true), [])!.code, ptEcartAbsenceJustifiee);
      expect(ecart(jour('2026-11-10'), [pres('2026-11-10', '', null, etat: 'absent', motif: 'maladie')])!.code, ptEcartAbsenceJustifiee);
      expect(ecart(jour('2026-11-10'), [pres('2026-11-10', '', null, etat: 'absent')])!.code, ptEcartAbsenceNonJustifiee);
    });

    test('une présence non validée est visible mais ne compte pas (RG-11) ; une arrivée sans départ est incomplète, jamais d\'heures inventées', () {
      final a = ecart(jour('2026-11-10'), [pres('2026-11-10', '08:00', '20:00', validation: 'a_valider')])!;
      expect(a.code, ptEcartAValider);
      expect(a.compte, isFalse);
      expect(a.minutesSup, 0);
      final i = ecart(jour('2026-11-10'), [pres('2026-11-10', '08:00', null)])!;
      expect(i.code, ptEcartIncomplet);
      expect(i.minutesEffectuees, 0);
    });

    test('présence sans vacation : à signaler, jamais en heures supplémentaires ; rien de prévu, rien de pointé : aucune ligne', () {
      final e = ecart(jour('2026-11-10', type: ''), [pres('2026-11-10', '09:00', '17:00')])!;
      expect(e.code, ptEcartHorsVacation);
      expect(e.minutesSup, 0);
      expect(ecart(jour('2026-11-11', type: ''), []), isNull);
      expect(ecart(jour('2026-11-11', type: 'repos24', debut: null, duree: 0), []), isNull);
    });

    test('la source : badge via `origine`, biometrie via `source`, tout autre : manuel', () {
      expect(sourcePointageDe({'origine': 'badge'}), 'badge');
      expect(sourcePointageDe({'source': 'biometrie', 'origine': 'badge'}), 'biometrie');
      expect(sourcePointageDe({'origine': 'inconnue'}), 'manuel');
      expect(ecart(jour('2026-11-10'), [pres('2026-11-10', '08:00', '18:00', origine: 'badge')])!.source, 'badge');
    });
  });

  group('synthèse et vue par service', () {
    test('seules les lignes qui comptent s\'additionnent', () {
      final lignes = ecartsPointageAgent(agentId: 'E1', service: 'Soins', regles: regles, aujourdhui: '2026-11-30', jours: [
        jour('2026-11-10'),
        jour('2026-11-11'),
        jour('2026-11-12'),
        jour('2026-11-13'),
      ], presencesAgent: [
        pres('2026-11-10', '08:00', '19:00'), // 60 sup
        pres('2026-11-11', '08:30', '18:00'), // retard
        pres('2026-11-12', '08:00', '20:00', validation: 'a_valider'),
      ]);
      final s = synthesePointageAgent('E1', lignes);
      expect(s.joursPrevus, 4);
      expect(s.retards, 1);
      expect(s.absencesNonJustifiees, 1);
      expect(s.aValider, 1);
      expect(s.minutesSup, 60);
      expect(s.minutesEffectuees, 11 * 60 + 9 * 60 + 30);
      final v = vueEcartsService(lignes, service: 'Soins');
      expect(v.aSurveiller.map((e) => e.code), [ptEcartRetard, ptEcartAValider, ptEcartAbsenceNonJustifiee]);
      expect(v.parCode[ptEcartAbsenceNonJustifiee], 1);
      expect(v.aSurveiller.map((e) => e.date), ['2026-11-11', '2026-11-12', '2026-11-13']);
      expect(vueEcartsService(lignes, service: 'Autre').aSurveiller, isEmpty);
    });
  });

  group('point d\'entrée d\'un lecteur biométrique', () {
    final agent = {'id': 'E1', 'nomComplet': 'Agent Un', 'matricule': 'M1', 'service': 'Soins'};
    Map<String, Object?> ligne({String source = 'biometrie', String date = '2026-11-10', Object? arr = '08:02', Object? dep}) => {'source': source, 'date': date, 'heureArrivee': arr, 'heureDepart': dep};
    test('une ligne valide naît « à valider » et porte sa source', () {
      final r = lignePointageDeLecteur(ligne: ligne(dep: '18:00'), agent: agent, aujourdhui: '2026-11-12', acteur: 'lecteur');
      expect(r.refus, isNull);
      expect(r.presence!['validationEtat'], 'a_valider');
      expect(r.presence!['origine'], 'biometrie');
      expect(r.presence!['source'], 'biometrie');
      expect(r.presence!['heureDepart'], '18:00');
      expect(sourcePointageDe(r.presence!), 'biometrie');
    });
    test('refus nommés', () {
      String? code(Map<String, Object?> l, {Map<String, Object?>? a}) => lignePointageDeLecteur(ligne: l, agent: a ?? agent, aujourdhui: '2026-11-12', acteur: 'x').refus?.code;
      expect(code(ligne(source: 'iris')), 'SOURCE_POINTAGE_INCONNUE');
      expect(code(ligne(source: 'manuel')), 'SOURCE_POINTAGE_MANUELLE');
      expect(code(ligne(), a: {'id': 'E9', 'statut': 'archive'}), 'AGENT_INTROUVABLE');
      expect(lignePointageDeLecteur(ligne: ligne(), agent: null, aujourdhui: '2026-11-12', acteur: 'x').refus?.code, 'AGENT_INTROUVABLE');
      expect(code(ligne(date: '10/11/2026')), 'DATE_POINTAGE_INVALIDE');
      expect(code(ligne(date: '2026-11-20')), 'POINTAGE_FUTUR');
      expect(code(ligne(arr: '25:00')), 'HEURE_POINTAGE_INVALIDE');
      expect(code(ligne(dep: 'abc')), 'HEURE_POINTAGE_INVALIDE');
    });
  });

  group('export des heures vers la paie', () {
    final personnel = [
      {'id': 'E1', 'nomComplet': 'Agent Un', 'matricule': 'M1', 'service': 'Soins', 'salaireBase': 173330},
      {'id': 'E2', 'nomComplet': 'Agent Deux', 'matricule': 'M2', 'service': 'Soins'},
    ];
    const periode = 'Novembre 2026';
    int n = 0;
    String ref() => 'HEU-${++n}';
    List<SynthesePointageAgent> syn() => [
          const SynthesePointageAgent(agentId: 'E1', minutesSup: 100),
          const SynthesePointageAgent(agentId: 'E2', minutesSup: 60),
          const SynthesePointageAgent(agentId: 'E3', minutesSup: 0),
        ];

    test('une déclaration NON VALIDÉE par agent payé, au quart d\'heure inférieur, taux et montant par le moteur de paie ; l\'agent sans salaire est nommé', () {
      final r = exporterHeuresVersPaie(role: 'surveillant', syntheses: syn(), periode: periode, personnel: personnel, existantes: const [], regles: regles, reference: ref);
      expect(r.refus, isNull);
      expect(r.creations.length, 1);
      final c = r.creations.single;
      expect(c['valide'], isFalse);
      expect(c['heures'], 1.5, reason: '100 minutes : 1 h 30 (quart d\'heure inférieur)');
      expect(c['majoration'], 25);
      expect(c['tauxHoraire'], paiTauxHoraire(173330, 25));
      expect(c['montant'], 1.5 * paiTauxHoraire(173330, 25));
      expect(c['origine'], 'pointage');
      expect(c['pointageCle'], clePointagePaie('E1', periode));
      expect(r.ignores.single.code, 'SALAIRE_NON_RENSEIGNE');
    });

    test('pas de doublon : non validée, la déclaration existante est mise à jour ; validée, elle ne bouge plus (refus nommé) ; inchangée, rien', () {
      final cree = exporterHeuresVersPaie(role: 'rh', syntheses: syn(), periode: periode, personnel: personnel, existantes: const [], regles: regles, reference: ref).creations.single;
      final existante = {...cree, 'id': 'H1', 'statut': 'actif'};
      expect(exporterHeuresVersPaie(role: 'rh', syntheses: syn(), periode: periode, personnel: personnel, existantes: [existante], regles: regles, reference: ref).creations, isEmpty);
      final plus = [const SynthesePointageAgent(agentId: 'E1', minutesSup: 150)];
      final maj = exporterHeuresVersPaie(role: 'rh', syntheses: plus, periode: periode, personnel: personnel, existantes: [existante], regles: regles, reference: ref);
      expect(maj.creations, isEmpty);
      expect(maj.mises.single.id, 'H1');
      expect(maj.mises.single.champs['heures'], 2.5);
      final validee = exporterHeuresVersPaie(role: 'rh', syntheses: plus, periode: periode, personnel: personnel, existantes: [{...existante, 'valide': true}], regles: regles, reference: ref);
      expect(validee.mises, isEmpty);
      expect(validee.ignores.single.code, 'HEURES_DEJA_VALIDEES');
    });

    test('le geste réservé : un rôle sans le droit est refusé en le nommant (sans nommer de rôle)', () {
      final r = exporterHeuresVersPaie(role: 'caissier', syntheses: syn(), periode: periode, personnel: personnel, existantes: const [], regles: regles, reference: ref);
      expect(r.refus?.code, 'EXPORT_PAIE_RESERVE');
      expect(r.refus!.motif, contains('Exporter le pointage vers la paie'));
      expect(r.creations, isEmpty);
    });
  });

  test('les quatre réglages sont déclarés en base, bornés strictement, avec un défaut marqué « à valider »', () {
    for (final cle in [clePointageToleranceRetard, clePointageToleranceDepart, clePointageSeuilHeuresSup, clePointageMajoration]) {
      final d = definitionDeParametre(cle)!;
      expect(d.famille, 'planning');
      expect(d.bornesStrictes, isTrue, reason: cle);
      expect(d.source, contains('valider'), reason: cle);
      expect(d.defaut, isA<int>());
    }
  });
}
