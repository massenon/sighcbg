import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/donnees/planning_rh_poste.dart';

/// PLANNING PERSONNALISÉ ET ÉQUIPE DU SURVEILLANT au poste (AW et BF, 23/11/2026) : le branchement au magasin des fonctions pures de `planning_perso.dart` et `fiche_equipe.dart`.
/// Le modèle d'un agent s'écrit comme une version immuable ; l'application écrit des vacations VALIDÉES par celui qui applique, ne bouscule jamais un jour occupé ; le
/// Surveillant ne règle que son équipe (plusieurs services, sans lui-même). Données fictives.
typedef M = Map<String, Object?>;

Magasin _magasin() => Magasin({
      'utilisateurs': <M>[],
      'audit': <M>[],
      'personnel': <M>[
        {'id': 'S', 'statut': 'actif', 'nomComplet': 'SURVEILLANT Fictif', 'matricule': 'M0', 'fonction': 'infirmier', 'service': 'Soins infirmiers', 'servicesEquipe': ['Maternité']},
        {'id': 'X', 'statut': 'actif', 'nomComplet': 'AGENT Maternité', 'matricule': 'M1', 'fonction': 'infirmier', 'service': 'Maternité'},
        {'id': 'Y', 'statut': 'actif', 'nomComplet': 'AGENT Comptabilité', 'matricule': 'M2', 'fonction': 'infirmier', 'service': 'Comptabilité'},
      ],
      'regimesTravail': <M>[
        {'id': 'R1', 'statut': 'actif', 'libelle': 'Infirmiers', 'fonctions': ['infirmier'], 'vacations': ['garde_soins', 'garde_hospi'], 'repos': 'repos24'},
      ],
      'regimesIndividuels': <M>[],
      'planningsPersonnalises': <M>[],
      'planning': <M>[],
      'rbac': <M>[],
    });

PlanningRhPoste _p(Magasin m, {String role = 'surveillant', String nom = 'SURVEILLANT Fictif', PorteePersonnel portee = PorteePersonnel.equipe}) =>
    PlanningRhPoste(m, auteur: () => nom, role: role, horloge: () => DateTime.parse('2026-11-23'), porteeEnForce: () => portee);

final _jours = [
  {'jour': 1, 'type': 'garde_soins'},
  {'jour': 3, 'type': 'garde_soins'},
];

Map<String, Object?> _definir(PlanningRhPoste p, {String agent = 'X', String date = '2026-11-30'}) =>
    p.definirPlanningPerso(employeId: agent, periodicite: 'hebdomadaire', dateEffet: date, jours: _jours, motif: 'Horaire adapté');

void main() {
  group('définir le modèle', () {
    test('le Surveillant règle le modèle d’un agent de l’un de SES services : une version immuable et datée', () {
      final m = _magasin();
      final r = _definir(_p(m));
      expect(r['ok'], isTrue, reason: '$r');
      final v = m.collection('planningsPersonnalises').toutes.single;
      expect([v['employeId'], v['periodicite'], v['dateEffet'], v['version'], v['creePar']], ['X', 'hebdomadaire', '2026-11-30', 1, 'SURVEILLANT Fictif']);
      expect(() => m.collection('planningsPersonnalises').mettreAJour(v['id'], {'motif': 'Réécrit'}), throwsA(isA<EcritureRefusee>()));
      expect(() => m.collection('planningsPersonnalises').archiver(v['id']), throwsA(isA<EcritureRefusee>()));
    });

    test('refus nommés : hors équipe, soi-même, portée aucune, rôle sans le geste, date passée', () {
      final m = _magasin();
      expect(_definir(_p(m), agent: 'Y')['code'], 'AGENT_HORS_EQUIPE');
      expect(_definir(_p(m), agent: 'S')['code'], 'AGENT_HORS_EQUIPE');
      expect(_definir(_p(m, portee: PorteePersonnel.aucune))['code'], 'FICHE_EQUIPE_RESERVEE');
      expect(_definir(_p(m, role: 'caissier'))['code'], 'PLANNING_PERSO_RESERVE');
      expect(_definir(_p(m), date: '2026-11-20')['code'], 'DATE_PASSEE');
      expect(m.collection('planningsPersonnalises').toutes, isEmpty);
    });

    test('un rôle qui lit tout le personnel (portée complète) règle n’importe quel agent, sans périmètre', () {
      final m = _magasin();
      expect(_definir(_p(m, role: 'admin', nom: 'Administrateur', portee: PorteePersonnel.complete), agent: 'Y')['ok'], isTrue);
    });

    test('le régime individuel suit le même périmètre : un agent hors équipe est refusé, un agent de l’équipe passe', () {
      final m = _magasin();
      Map<String, Object?> poser(PlanningRhPoste p, String agent) =>
          p.poserRegime(employeId: agent, dateEffet: '2026-11-24', mode: 'derogation', champs: {'repos': 'repos24'}, motif: 'Aménagement');
      expect(poser(_p(m), 'Y')['code'], 'AGENT_HORS_EQUIPE');
      expect(poser(_p(m), 'X')['ok'], isTrue);
    });
  });

  group('appliquer le modèle', () {
    // Le modèle (lundi et mercredi) prend effet le 30/11/2026, un lundi.
    PlanningRhPoste prete(Magasin m) {
      final p = _p(m);
      expect(_definir(p)['ok'], isTrue);
      return p;
    }

    test('les vacations sont écrites VALIDÉES par celui qui applique, avec le régime sous lequel elles le sont', () {
      final m = _magasin();
      final p = prete(m);
      final r = p.appliquerPlanningPerso(employeId: 'X', du: '2026-11-30', au: '2026-12-06');
      expect(r['ok'], isTrue, reason: '$r');
      expect(r['posees'], 2);
      final l = m.collection('planning').toutes;
      expect(l.map((v) => v['date']).toList()..sort((a, b) => '$a'.compareTo('$b')), ['2026-11-30', '2026-12-02']);
      for (final v in l) {
        expect([v['statut'], v['validationEtat'], v['validePar'], v['employeId']], ['validee', 'validee', 'SURVEILLANT Fictif', 'X']);
      }
    });

    test('un jour déjà occupé n’est jamais écrasé : dit et nommé, les autres jours sont posés', () {
      final m = _magasin();
      final p = prete(m);
      m.collection('planning').inserer({'employeId': 'X', 'date': '2026-11-30', 'type': 'permanence', 'statut': 'validee', 'validationEtat': 'validee'}, prefixe: 'PLN');
      final r = p.appliquerPlanningPerso(employeId: 'X', du: '2026-11-30', au: '2026-12-06');
      expect(r['ok'], isTrue);
      expect(r['posees'], 1);
      final occ = (r['occupes'] as List).single as Map;
      expect([occ['date'], occ['code']], ['2026-11-30', 'JOUR_OCCUPE']);
      expect(m.collection('planning').toutes.where((v) => v['date'] == '2026-11-30').single['type'], 'permanence', reason: 'la vacation existante est intacte');
    });

    test('l’aperçu n’écrit rien ; l’annulation du bilan retire ce qui a été posé', () {
      final m = _magasin();
      final p = prete(m);
      final ap = p.apercuPlanningPerso(employeId: 'X', du: '2026-11-30', au: '2026-12-06');
      expect(ap.refus, isNull);
      expect(ap.lignes.where((l) => l.etat == 'a_poser'), hasLength(2));
      expect(m.collection('planning').toutes, isEmpty);
      final r = p.appliquerPlanningPerso(employeId: 'X', du: '2026-11-30', au: '2026-12-06');
      expect(m.collection('planning').actives, hasLength(2));
      (r['annuler'] as void Function())();
      expect(m.collection('planning').actives, isEmpty);
    });

    test('refus nommés : période de plus de 366 jours, hors équipe, sans modèle, rôle qui ne pose pas le planning', () {
      final m = _magasin();
      final p = prete(m);
      expect(p.appliquerPlanningPerso(employeId: 'X', du: '2026-11-30', au: '2027-12-01')['code'], 'PERIODE_TROP_LONGUE');
      expect(p.appliquerPlanningPerso(employeId: 'Y', du: '2026-11-30', au: '2026-12-06')['code'], 'AGENT_HORS_EQUIPE');
      expect(_p(m, role: 'caissier').appliquerPlanningPerso(employeId: 'X', du: '2026-11-30', au: '2026-12-06')['code'], 'PLANNING_RESERVE');
      expect(_p(_magasin()).appliquerPlanningPerso(employeId: 'X', du: '2026-11-30', au: '2026-12-06')['code'], 'AUCUN_MODELE');
      expect(m.collection('planning').toutes, isEmpty);
    });
  });
}
