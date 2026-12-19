// Ressources humaines, second lot de compléments (Direction, 06/12/2026) : agent sorti, planning dupliqué et publié, lot des primes et export vers la paie, demande de
// congé, campagnes, vacations des prestataires, lot de badges, contrat en cours. Données fictives, aucun nom de personne.
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

typedef F = Map<String, Object?>;

void main() {
  final agents = <F>[
    {'id': 'A1', 'nomComplet': 'Agent Un', 'service': 'S1', 'fonction': 'infirmier'},
    {'id': 'A2', 'nomComplet': 'Agent Deux', 'service': 'S1', 'fonction': 'infirmier', 'dateSortie': '2026-12-03', 'statutEmploi': 'sorti', 'departClotureLe': '2026-12-03T10:00:00'},
    {'id': 'A3', 'nomComplet': 'Agent Trois', 'service': 'S2', 'fonction': 'medecin', 'statut': 'archive'},
  ];

  group('agent sorti : filtre partagé', () {
    test('le jour de la sortie est le dernier jour en poste', () {
      expect(rh2AgentSorti(agents[1], date: '2026-12-03'), isFalse);
      expect(rh2AgentSorti(agents[1], date: '2026-12-04'), isTrue);
      expect(rh2AgentSorti({'departClotureLe': '2026-12-01'}, date: '2026-01-01'), isTrue, reason: 'départ clos sans date : sorti');
    });
    test('ni archivé ni sorti', () {
      expect([for (final a in rh2AgentsProposables(agents, date: '2026-12-06')) a['id']], ['A1']);
      expect(rh2RefusAgentSorti(agents[1], date: '2026-12-06')!.code, 'AGENT_SORTI');
      expect(rh2RefusAgentSorti(agents[0], date: '2026-12-06'), isNull);
    });
    test('le moteur du planning refuse une vacation d’un agent sorti ou sur un congé validé', () {
      final r = controlerVacationRh(agent: agents[1], planningActif: const [], regime: null, date: '2026-12-10', type: 'garde');
      expect(r!.code, 'AGENT_SORTI');
      final c = controlerVacationRh(agent: agents[0], planningActif: const [], regime: null, date: '2026-12-10', type: 'garde', conges: const [
        {'id': 'C1', 'employeId': 'A1', 'statutConge': 'valide', 'dateDebut': '2026-12-08', 'dateFin': '2026-12-12'}
      ]);
      expect(c!.code, 'PLANNING_CONGE_VALIDE');
    });
  });

  group('planning : dupliquer et publier', () {
    final planning = <F>[
      {'id': 'P1', 'employeId': 'A1', 'employe': 'Agent Un', 'date': '2026-11-30', 'type': 'garde', 'validationEtat': 'validee'},
      {'id': 'P2', 'employeId': 'A2', 'employe': 'Agent Deux', 'date': '2026-12-01', 'type': 'permanence'},
      {'id': 'P3', 'employeId': 'A1', 'employe': 'Agent Un', 'date': '2026-12-02', 'type': 'permanence', 'validationEtat': 'a_valider'},
      {'id': 'P4', 'employeId': 'A1', 'employe': 'Agent Un', 'date': '2026-12-09', 'type': 'repos'},
    ];
    test('lundi et jours de la semaine', () {
      expect(rh2LundiDe('2026-12-06'), '2026-11-30');
      expect(rh2JoursSemaine('2026-11-30').last, '2026-12-06');
    });
    test('la duplication écarte en nommant (agent sorti, jour occupé, congé) et ne recopie que le validé', () {
      final r = rh2DupliquerSemaine(
          lundiSource: '2026-11-30', lundiCible: '2026-12-07', planning: planning, personnel: agents, conges: const [], deTravail: (t) => t != 'repos');
      expect(r.refus, isNull);
      expect([for (final l in r.aPoser) '${l.employeId}|${l.date}'], ['A1|2026-12-07']);
      expect([for (final l in r.ecartees) l.code], ['AGENT_SORTI']);
      final conge = rh2DupliquerSemaine(lundiSource: '2026-11-30', lundiCible: '2026-12-07', planning: planning, personnel: agents, deTravail: (t) => true, conges: const [
        {'employeId': 'A1', 'statutConge': 'valide', 'dateDebut': '2026-12-07', 'dateFin': '2026-12-07'}
      ]);
      expect(conge.aPoser, isEmpty);
      expect(conge.ecartees.first.code, 'PLANNING_CONGE_VALIDE');
    });
    test('refus nommés de la duplication', () {
      expect(rh2DupliquerSemaine(lundiSource: '2026-11-30', lundiCible: '2026-12-01', planning: planning, personnel: agents, conges: const [], deTravail: (_) => true).refus!.code,
          'DUPLICATION_MEME_SEMAINE');
      expect(rh2DupliquerSemaine(lundiSource: '2026-12-21', lundiCible: '2026-12-28', planning: planning, personnel: agents, conges: const [], deTravail: (_) => true).refus!.code,
          'DUPLICATION_SOURCE_VIDE');
    });
    test('publier : à valider refusé, puis publié, inchangé refusé, modifié republié en version 2', () {
      expect(rh2PublierSemaine(lundi: '2026-11-30', planning: planning, publications: const [], auteur: 'RH', instant: 'i').refus!.code, 'PUBLICATION_VACATIONS_A_VALIDER');
      final ok = [for (final v in planning) if (v['id'] != 'P3') v];
      final p1 = rh2PublierSemaine(lundi: '2026-12-02', planning: ok, publications: const [], auteur: 'RH', instant: 'i');
      expect(p1.refus, isNull);
      expect([p1.publication!['semaine'], p1.publication!['version'], p1.publication!['vacations']], ['2026-11-30', 1, 2]);
      final pubs = [{...p1.publication!, 'id': 'PUB1', 'statut': 'actif'}];
      expect(rh2EtatPublication('2026-11-30', ok, pubs), 'publiee');
      expect(rh2PublierSemaine(lundi: '2026-11-30', planning: ok, publications: pubs, auteur: 'RH', instant: 'i').refus!.code, 'PUBLICATION_INCHANGEE');
      final modifie = [...ok, {'id': 'P5', 'employeId': 'A1', 'date': '2026-12-05', 'type': 'garde'}];
      expect(rh2EtatPublication('2026-11-30', modifie, pubs), 'modifiee');
      expect(rh2PublierSemaine(lundi: '2026-11-30', planning: modifie, publications: pubs, auteur: 'RH', instant: 'i').publication!['version'], 2);
      expect(rh2DupliquerSemaine(lundiSource: '2026-12-07', lundiCible: '2026-11-30', planning: modifie, personnel: agents, conges: const [], deTravail: (_) => true, publications: pubs).refus!.code,
          'DUPLICATION_SEMAINE_PUBLIEE');
    });
    test('une semaine vide ne se publie pas', () {
      expect(rh2PublierSemaine(lundi: '2027-01-04', planning: planning, publications: const [], auteur: 'RH', instant: 'i').refus!.code, 'PUBLICATION_SEMAINE_VIDE');
    });
  });

  group('primes : lot mensuel et export vers la paie', () {
    final acquises = <F>[
      {'employeId': 'A1', 'employe': 'Agent Un', 'gardes': 2, 'primeGarde': 2000, 'permanences': 1, 'primePermanence': 500, 'primesFixes': 0, 'honoraireRegime': 0},
      {'employeId': 'A4', 'employe': 'Agent Quatre', 'gardes': 0, 'primeGarde': 0, 'permanences': 0, 'primePermanence': 0, 'primesFixes': 0, 'honoraireRegime': 0},
    ];
    test('l’import ne garde que les agents primés et nomme son auteur', () {
      final r = rh2ImporterPrimesGardes(mois: '2026-12', acquises: acquises, lots: const [], auteur: 'Préparateur', instant: 'i');
      expect(r.refus, isNull);
      expect((r.patch!['lignesGardes'] as List).length, 1);
      expect(r.patch!['preparePar'], 'Préparateur');
      expect(rh2ImporterPrimesGardes(mois: '2026-12', acquises: [acquises[1]], lots: const [], auteur: 'P', instant: 'i').refus!.code, 'LOT_IMPORT_VIDE');
    });
    test('une prime saisie : montant exigé, aucun montant proposé ; lot validé verrouillé', () {
      final p = <String, Object?>{'employeId': 'A1', 'mois': '2026-12', 'type': 'rendement', 'libelle': 'Prime de rendement', 'montant': '', 'motif': 'Décision'};
      expect(rh2ControlerPrimeVariable(p)!.code, 'PRIME_MONTANT_REQUIS');
      expect(rh2ControlerPrimeVariable({...p, 'montant': 1500}), isNull);
      expect(rh2ControlerPrimeVariable({...p, 'montant': 1500}, lots: const [{'mois': '2026-12', 'etat': 'valide', 'validePar': 'V'}])!.code, 'PRIME_LOT_VERROUILLE');
    });
    test('validation : jamais par le préparateur ; fige et exporte ; la paie ne lit jamais un brouillon', () {
      final lot = <String, Object?>{'id': 'L1', 'reference': 'PRIMES-2026-12', 'mois': '2026-12', 'etat': 'brouillon', 'preparePar': 'Préparateur', 'lignesGardes': [
          {'employeId': 'A1', 'primeGarde': 2000, 'primePermanence': 500, 'primesFixes': 0, 'honoraireRegime': 0}
        ]};
      final variables = <F>[{'id': 'V1', 'employeId': 'A1', 'mois': '2026-12', 'type': 'indemnite', 'libelle': 'Indemnité', 'montant': 1000}];
      expect(rh2PrimesPourPaie([lot], mois: '2026-12').valide, isFalse);
      expect(rh2ValiderLotPrimes(lot, variables: variables, auteur: 'Préparateur', instant: 'i').refus!.code, 'LOT_AUTO_VALIDATION');
      final v = rh2ValiderLotPrimes(lot, variables: variables, auteur: 'Validateur', instant: 'i');
      expect(v.refus, isNull);
      expect(v.patch!['total'], 3500);
      final valide = {...lot, ...v.patch!};
      final paie = rh2PrimesPourPaie([valide], mois: '2026-12', employeId: 'A1');
      expect(paie.valide, isTrue);
      expect([for (final l in paie.lignes) '${l.type}:${l.montant}'], ['primeGarde:2000', 'primePermanence:500', 'indemnite:1000']);
      expect(rh2ValiderLotPrimes(valide, variables: variables, auteur: 'Autre', instant: 'i').refus!.code, 'LOT_DEJA_VALIDE');
    });
  });

  group('demande de congé, campagnes, vacations, badges, contrats', () {
    test('demande de congé : dates, chevauchement', () {
      final conges = <F>[{'employeId': 'A1', 'reference': 'CG1', 'statutConge': 'en_attente', 'dateDebut': '2026-12-20', 'dateFin': '2026-12-24'}];
      final d = <String, Object?>{'nature': 'Congé annuel', 'dateDebut': '2026-12-22', 'dateFin': '2026-12-26'};
      expect(rh2ControlerDemandeConge(d, employeId: 'A1', conges: conges)!.code, 'CONGE_CHEVAUCHEMENT');
      expect(rh2ControlerDemandeConge({...d, 'dateDebut': '2026-12-27', 'dateFin': '2026-12-26'}, employeId: 'A1', conges: conges)!.code, 'CONGE_FIN_AVANT_DEBUT');
      expect(rh2ControlerDemandeConge({...d, 'dateDebut': '2026-12-25'}, employeId: 'A1', conges: conges), isNull);
      expect(rh2ControlerDemandeConge(d, employeId: null, conges: conges)!.code, 'CONGE_AGENT_NON_IDENTIFIE');
    });
    test('campagne : contrôle et avancement sur la population en poste', () {
      final k = <String, Object?>{'id': 'K1', 'libelle': 'Campagne annuelle', 'debut': '2026-01-01', 'fin': '2026-12-31', 'service': 'S1'};
      expect(rh2ControlerCampagne(k), isNull);
      expect(rh2ControlerCampagne({...k, 'fin': '2025-12-31'})!.code, 'CAMPAGNE_FIN_AVANT_DEBUT');
      final a = rh2AvancementCampagne(k, const [{'employeId': 'A1', 'campagneId': 'K1'}], agents);
      expect([a.faites, a.attendues], [1, 1], reason: 'l’agent sorti avant la fin de la période n’est pas attendu');
    });
    test('vacation de prestataire : entier positif, actes du mois', () {
      expect(rh2ControlerVacationPrestataire({'prestataireId': 'X', 'date': '2026-12-01', 'actes': 1.5, 'objet': 'o'})!.code, 'VACATION_ACTES_REQUIS');
      final l = <F>[
        {'prestataireId': 'X', 'date': '2026-12-01', 'actes': 2},
        {'prestataireId': 'X', 'date': '2026-11-30', 'actes': 5},
      ];
      expect(rh2ActesDuMois(l, 'X', '2026-12'), 2);
    });
    test('badges : lot imprimé et perte déclarée', () {
      bool actif(Object? e) => rhcEtatBadge(e).actif;
      expect(rh2ControlerLotBadges(const [], actif: actif)!.code, 'LOT_BADGES_VIDE');
      expect(rh2ControlerLotBadges(const [{'numero': 'B1', 'etat': 'perdu'}], actif: actif)!.code, 'LOT_BADGE_NON_VALIDE');
      final p = rh2DeclarerBadgePerdu({'numero': 'B1', 'etat': 'remis'}, date: '2026-12-06', circonstances: '', auteur: 'RH');
      expect([p.patch!['etat'], rhcEtatBadge(p.patch!['etat']).actif], ['perdu', false]);
      expect(rh2DeclarerBadgePerdu({'numero': 'B1', 'etat': 'perdu'}, date: '2026-12-06', circonstances: '', auteur: 'RH').refus!.code, 'BADGE_DEJA_PERDU');
    });
    test('contrat en cours et type de contrat', () {
      final contrats = <F>[
        {'employeId': 'A1', 'nature': 'CDD', 'dateDebut': '2025-01-01', 'dateFin': '2025-12-31'},
        {'employeId': 'A1', 'nature': 'CDI', 'dateDebut': '2026-01-01'},
        {'employeId': 'A2', 'nature': 'CDD', 'dateDebut': '2026-01-01', 'statutContrat': 'resilie'},
      ];
      expect(rh2TypeContratEnCours('A1', contrats, date: '2026-12-06'), 'CDI');
      expect(rh2TypeContratEnCours('A2', contrats, date: '2026-12-06'), rh2SansContrat);
    });
  });
}
