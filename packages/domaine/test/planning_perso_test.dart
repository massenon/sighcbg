// LE PLANNING PERSONNALISÉ (AW, 23/11/2026) : définir une version datée du modèle, l'appliquer à une période (vacations validées, jour occupé ou refusé jamais écrasé,
// 366 jours au plus, semaine en boucle et mois non). Données fictives.
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

typedef F = Map<String, Object?>;

void main() {
  final regimes = <F>[
    {'libelle': 'Infirmiers', 'fonctions': ['infirmier'], 'vacations': ['garde_soins', 'garde_hospi'], 'repos': 'repos24', 'cycle': 3},
  ];
  final surveillant = <String, Object?>{'id': 'm-050', 'nomComplet': 'SURVEILLANT Fictif', 'service': 'Soins infirmiers', 'servicesEquipe': ['Maternité']};
  final agent = <String, Object?>{'id': 'm-051', 'nomComplet': 'AGENT Un', 'fonction': 'infirmier', 'service': 'Maternité'};
  RegimeRhResolu regime(String date, {List<F> versions = const []}) => regimeRhALaDate(regimesActifs: regimes, versions: versions, fonction: 'infirmier', date: date);

  ({RefusRh? refus, List<Map<String, Object?>>? jours}) definir(
          {String role = 'surveillant',
          Map<String, Object?>? ag,
          PorteePersonnel portee = PorteePersonnel.equipe,
          String? periodicite = 'hebdomadaire',
          String? date = '2026-12-01',
          String? motif = 'Horaire adapté',
          Object? jours = const [
            {'jour': 1, 'type': 'garde_hospi'},
            {'jour': 3, 'type': 'garde_hospi'}
          ],
          List<F> versions = const [],
          RegimeRhResolu? r}) =>
      validerPlanningPersoRh(
          role: role, agent: ag ?? agent, portee: portee, moi: surveillant, periodicite: periodicite, dateEffet: date, motif: motif, jours: jours, regime: r ?? regime('2026-12-01'),
          versions: versions, aujourdhui: '2026-11-23');

  group('définir une version du modèle', () {
    test('un modèle valide est normalisé (jours triés)', () {
      final r = definir(jours: [{'jour': 5, 'type': 'repos24'}, {'jour': 1, 'type': 'garde_soins'}]);
      expect(r.refus, isNull);
      expect(r.jours, [{'jour': 1, 'type': 'garde_soins'}, {'jour': 5, 'type': 'repos24'}]);
    });

    test('refus nommés : droit, agent, portée, périodicité, date, motif, modèle vide, jour, doublon, type', () {
      expect(definir(role: 'caissier').refus!.code, 'PLANNING_PERSO_RESERVE');
      expect(definir(ag: <String, Object?>{'id': 'x'}).refus, isNotNull);
      expect(validerPlanningPersoRh(role: 'surveillant', agent: null, portee: PorteePersonnel.equipe, moi: surveillant, periodicite: 'mensuel', dateEffet: '2026-12-01', motif: 'm', jours: const [], regime: regime('2026-12-01'), versions: const [], aujourdhui: '2026-11-23').refus!.code, 'AGENT_INTROUVABLE');
      expect(definir(portee: PorteePersonnel.aucune).refus!.code, 'FICHE_EQUIPE_RESERVEE');
      expect(definir(ag: {...agent, 'service': 'Comptabilité'}).refus!.code, 'AGENT_HORS_EQUIPE');
      expect(definir(periodicite: 'annuel').refus!.code, 'PERIODICITE_INCONNUE');
      expect(definir(date: 'demain').refus!.code, 'DATE_INVALIDE');
      expect(definir(motif: ' ').refus!.code, 'MOTIF_OBLIGATOIRE');
      expect(definir(jours: const []).refus!.code, 'MODELE_VIDE');
      expect(definir(jours: [{'jour': 8, 'type': 'garde_soins'}]).refus!.code, 'JOUR_INVALIDE');
      expect(definir(jours: [{'jour': 1, 'type': 'garde_soins'}, {'jour': 1, 'type': 'repos24'}]).refus!.code, 'JOUR_EN_DOUBLE');
      expect(definir(jours: [{'jour': 1, 'type': 'inconnu'}]).refus!.code, 'TYPE_INCONNU');
    });

    test('la date d’effet n’est JAMAIS passée ; une version ne se réécrit pas et ne s’insère pas avant la dernière', () {
      expect(definir(date: '2026-11-22').refus!.code, 'DATE_PASSEE');
      expect(definir(date: '2026-11-23').refus, isNull, reason: 'aujourd’hui est permis');
      final v = [{'id': 'PP-1', 'employeId': 'm-051', 'dateEffet': '2026-12-10'}];
      expect(definir(date: '2026-12-10', versions: v).refus!.code, 'DATE_EXISTANTE');
      expect(definir(date: '2026-12-05', versions: v).refus!.code, 'VERSION_ANTERIEURE');
    });

    test('LA SEMAINE SE LIT EN BOUCLE : garde le dimanche puis garde le lundi est refusée ; le MOIS NON : garde le 31 puis garde le 1er passe', () {
      final boucle = definir(jours: [{'jour': 7, 'type': 'garde_hospi'}, {'jour': 1, 'type': 'garde_hospi'}]);
      expect(boucle.refus!.code, 'INCOMPATIBILITE_REPOS');
      expect(boucle.refus!.motif, contains('en boucle'));
      final mois = definir(periodicite: 'mensuel', jours: [{'jour': 31, 'type': 'garde_hospi'}, {'jour': 1, 'type': 'garde_hospi'}]);
      expect(mois.refus, isNull, reason: 'le mois ne reboucle pas');
      expect(definir(periodicite: 'mensuel', jours: [{'jour': 30, 'type': 'garde_hospi'}, {'jour': 31, 'type': 'garde_hospi'}]).refus!.code, 'INCOMPATIBILITE_REPOS');
    });
  });

  group('appliquer le modèle à une période', () {
    // Modèle hebdomadaire : lundi garde, mercredi jour. Date d'effet 2026-12-01 (un mardi).
    final versions = <F>[
      {'id': 'PP-1', 'employeId': 'm-051', 'dateEffet': '2026-12-01', 'periodicite': 'hebdomadaire', 'jours': [{'jour': 1, 'type': 'garde_hospi'}, {'jour': 3, 'type': 'garde_soins'}]},
    ];
    ({RefusRh? refus, List<LigneApplicationRh> lignes}) apercu({String role = 'surveillant', String du = '2026-12-01', String au = '2026-12-14', List<F> planning = const [], PorteePersonnel portee = PorteePersonnel.equipe, List<F>? v}) =>
        apercuApplicationPersoRh(
            role: role, agent: agent, portee: portee, moi: surveillant, du: du, au: au, versions: v ?? versions, planningActif: planning, regimeALaDate: (d) => regime(d));

    test('les jours du modèle sont à poser, les autres libres', () {
      final r = apercu();
      expect(r.refus, isNull);
      expect(r.lignes, hasLength(14));
      final poser = r.lignes.where((l) => l.etat == 'a_poser').map((l) => '${l.date}:${l.type}').toList();
      expect(poser, ['2026-12-02:garde_soins', '2026-12-07:garde_hospi', '2026-12-09:garde_soins', '2026-12-14:garde_hospi']);
      expect(r.lignes.where((l) => l.etat == 'libre'), hasLength(10));
    });

    test('un jour DÉJÀ OCCUPÉ n’est jamais écrasé : dit et nommé, les autres jours passent', () {
      final r = apercu(planning: [{'id': 'PLN-1', 'employeId': 'm-051', 'date': '2026-12-07', 'type': 'garde_soins'}]);
      final occ = r.lignes.firstWhere((l) => l.date == '2026-12-07');
      expect([occ.etat, occ.code], ['occupe', 'JOUR_OCCUPE']);
      expect(occ.motif, contains('07/12/2026'));
      expect(r.lignes.where((l) => l.etat == 'a_poser'), hasLength(3), reason: 'rien n’est bloqué');
    });

    test('un jour REFUSÉ par la grille (repos après une garde) est nommé sans bloquer les autres', () {
      // Garde posée le dimanche 06/12 : la garde du lundi 07/12 viole le repos de 24 h.
      final r = apercu(planning: [{'id': 'PLN-2', 'employeId': 'm-051', 'date': '2026-12-06', 'type': 'garde_hospi'}]);
      final l = r.lignes.firstWhere((x) => x.date == '2026-12-07');
      expect([l.etat, l.code], ['refuse', 'INCOMPATIBILITE_REPOS']);
      expect(r.lignes.where((x) => x.etat == 'a_poser'), hasLength(3));
    });

    test('la période dure au plus 366 jours (PERIODE_TROP_LONGUE) ; 366 passe', () {
      expect(apercu(du: '2026-12-01', au: '2027-12-02').refus!.code, 'PERIODE_TROP_LONGUE', reason: '367 jours');
      expect(apercu(du: '2026-12-01', au: '2027-12-01').refus, isNull, reason: '366 jours');
      final ok = apercu(du: '2026-12-01', au: '2027-11-30');
      expect(ok.refus, isNull);
      expect(ok.lignes, hasLength(365));
      expect(apercu(du: '2027-01-01', au: '2028-01-02').refus!.code, 'PERIODE_TROP_LONGUE', reason: '367 jours');
      expect(apercu(du: '2027-01-01', au: '2027-12-31').refus, isNull, reason: '365 jours');
      expect(apercu(du: '2028-01-01', au: '2028-12-31').refus, isNull, reason: '366 jours (année bissextile)');
    });

    test('refus nommés : droit de poser, portée, période illisible ou inversée, aucun modèle', () {
      expect(apercu(role: 'caissier').refus!.code, 'PLANNING_RESERVE');
      expect(apercu(portee: PorteePersonnel.aucune).refus!.code, 'FICHE_EQUIPE_RESERVEE');
      expect(apercu(du: 'x').refus!.code, 'DATE_INVALIDE');
      expect(apercu(du: '2026-12-10', au: '2026-12-01').refus!.code, 'PERIODE_INVERSEE');
      expect(apercu(v: const []).refus!.code, 'AUCUN_MODELE');
    });

    test('la semaine d’une période : le modèle de la version EN VIGUEUR à chaque jour (avant la date d’effet : sans modèle)', () {
      final r = apercu(du: '2026-11-28', au: '2026-12-02');
      expect(r.lignes.where((l) => l.etat == 'sans_modele').map((l) => l.date), ['2026-11-28', '2026-11-29', '2026-11-30']);
    });
  });
}
