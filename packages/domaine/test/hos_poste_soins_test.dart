import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

/// Le POSTE DE SOINS par service (23/11/2026) : la vue lit les fiches existantes, ne montre que les hospitalisés EN COURS, filtre par service (aile), chambre et infirmier assigné,
/// signale sans inventer de seuil clinique.
Map<String, Object?> adm(String id, String lit, String patientId, {String statut = 'en_cours', String infirmier = 'AKONDE Octave'}) =>
    {'id': id, 'statut': statut, 'lit': lit, 'chambre': lit.split(' ').first, 'patientId': patientId, 'patient': 'Patient $patientId', 'infirmier': infirmier};

Map<String, Object?> cst(String id, String patientId, String dateHeure) => {'id': id, 'statut': 'actif', 'patientId': patientId, 'dateHeure': dateHeure, 'temperature': 37.0};
Map<String, Object?> soin(String id, String admissionId, String patientId, String date, String heure, {String etat = 'planifie'}) =>
    {'id': id, 'statut': 'actif', 'admissionId': admissionId, 'patientId': patientId, 'date': date, 'heure': heure, 'etat': etat, 'acte': 'Pansement'};
Map<String, Object?> tache(String id, String patientId, {String statut = 'en_attente', bool urgent = false, String type = 'acte'}) =>
    {'id': id, 'statut': statut, 'type': type, 'patientId': patientId, 'libelle': 'Perfusion', 'detail': 'Perfusion de 500 ml', 'urgent': urgent, 'date': '2026-11-23'};
Map<String, Object?> presc(String id, String patientId, {String paiement = 'payee', String modalite = 'hospitalier'}) => {
      'id': id,
      'statut': 'en_cours',
      'patientId': patientId,
      'modalite': modalite,
      'statutPaiement': paiement,
      'lignes': [
        {'libelle': 'Paracétamol', 'nbAdministrations': 3}
      ]
    };

final maintenant = DateTime(2026, 11, 23, 10, 0);

void main() {
  final admissions = [
    adm('ADM1', 'A1 LIT1', 'P1'),
    adm('ADM2', 'A2 LIT1', 'P2', infirmier: 'AUTRE Agent'),
    adm('ADM3', 'B1 LIT1', 'P3'),
    adm('ADM4', 'A1 LIT2', 'P4', statut: 'sortie'),
    adm('ADM5', 'C1 LIT1', 'P5', statut: 'archive'),
  ];

  List<PatientPosteSoins> poste({String? service, String? chambre, String? infirmier, List<Map<String, Object?>> constantes = const [], List<Map<String, Object?>> soins = const [], List<Map<String, Object?>> taches = const [], List<Map<String, Object?>> prescriptions = const [], List<Map<String, Object?>> administrations = const []}) =>
      hosPosteSoins(admissions: admissions, constantes: constantes, soins: soins, taches: taches, prescriptions: prescriptions, administrations: administrations, maintenant: maintenant, service: service, chambre: chambre, infirmier: infirmier);

  test('seuls les hospitalisés EN COURS apparaissent, triés par lit', () {
    expect(poste().map((p) => p.lit), ['A1 LIT1', 'A2 LIT1', 'B1 LIT1']);
  });

  test('le service est l’aile de la chambre ; filtrer par service, chambre et infirmier assigné', () {
    final svcA = hosServiceDeChambre('A1');
    expect(svcA, isNotEmpty);
    expect(hosServicesDeSoins(), contains(svcA));
    expect(poste(service: svcA).map((p) => p.lit), ['A1 LIT1', 'A2 LIT1']);
    expect(poste(service: svcA, chambre: 'A2').map((p) => p.lit), ['A2 LIT1']);
    expect(poste(infirmier: 'AKONDE Octave').map((p) => p.lit), ['A1 LIT1', 'B1 LIT1']);
    expect(poste(service: 'Aile inconnue'), isEmpty);
    expect(poste().first.service, svcA);
    expect(hosChambreDeAdmission({'lit': 'A3 LIT2'}), 'A3', reason: 'à défaut de chambre, celle du lit');
  });

  test('la dernière constante est la plus récente du patient ; son absence se signale', () {
    final p = poste(constantes: [cst('K1', 'P1', '2026-11-23T06:00'), cst('K2', 'P1', '2026-11-23T09:30'), cst('K3', 'P2', '2026-11-22T09:30')]);
    expect(p[0].derniereConstante!['id'], 'K2');
    expect(p[0].alertes.where((a) => a.code == codePosteConstantesAbsentes), isEmpty);
    expect(p[2].alertes.map((a) => a.code), contains(codePosteConstantesAbsentes));
    expect(p[2].derniereConstante, isNull, reason: 'B1 n’a aucune constante : aucune valeur n’est inventée');
  });

  test('soins planifiés du patient seulement ; un soin passé est signalé en retard ; un soin réalisé n’est pas dû', () {
    final p = poste(soins: [
      soin('S1', 'ADM1', 'P1', '2026-11-23', '08:00'),
      soin('S2', 'ADM1', 'P1', '2026-11-23', '14:00'),
      soin('S3', 'ADM1', 'P1', '2026-11-23', '07:00', etat: 'realise'),
      soin('S4', 'ADM2', 'P2', '2026-11-23', '08:00'),
    ]);
    expect(p[0].soinsPlanifies.map((s) => s['id']), ['S1', 'S2']);
    expect(p[0].alertes.where((a) => a.code == codePosteSoinEnRetard).length, 1);
    expect(p[1].soinsPlanifies.map((s) => s['id']), ['S4']);
  });

  test('les ordres à exécuter sont les tâches « acte » non faites du patient, l’urgent d’abord et signalé', () {
    final p = poste(taches: [
      tache('T1', 'P1'),
      tache('T2', 'P1', urgent: true),
      tache('T3', 'P1', statut: 'fait'),
      tache('T4', 'P1', type: 'prelevement'),
      tache('T5', 'P2'),
    ]);
    expect(p[0].ordres.map((t) => t['id']), ['T2', 'T1']);
    expect(p[0].alertes.map((a) => a.code), contains(codePosteOrdreUrgent));
    expect(p[1].ordres.map((t) => t['id']), ['T5']);
  });

  test('les traitements à administrer suivent la règle du relais : pas la première administration, non réglé = bloqué et signalé', () {
    // Hospitalier : première administration à la salle de soins, la suivante à l’hospitalisation.
    final sans = poste(prescriptions: [presc('R1', 'P1')]);
    expect(sans[0].traitements, isEmpty, reason: 'le rang 1 revient à la salle de soins');
    final adms = [
      {'id': 'AD1', 'statut': 'actif', 'prescriptionId': 'R1', 'ligneIndex': 0}
    ];
    final avec = poste(prescriptions: [presc('R1', 'P1')], administrations: adms);
    expect(avec[0].traitements, hasLength(1));
    expect(avec[0].traitements.single.rang, 2);
    expect(avec[0].alertes.where((a) => a.code == codePosteTraitementBloque), isEmpty);
    final bloque = poste(prescriptions: [presc('R1', 'P1', paiement: 'non_payee')], administrations: adms);
    expect(bloque[0].alertes.map((a) => a.code), contains(codePosteTraitementBloque));
    expect(bloque[1].traitements, isEmpty, reason: 'la prescription d’un autre patient n’est pas reprise');
  });

  test('aucun seuil clinique : une constante extrême n’est jamais déclarée anormale', () {
    final p = poste(constantes: [
      {...cst('K1', 'P1', '2026-11-23T09:30'), 'temperature': 41.5, 'pouls': 180}
    ]);
    expect(p[0].alertes.map((a) => a.code), isNot(contains('CONSTANTE_ANORMALE')));
    expect(p[0].alertes.where((a) => a.code == codePosteConstantesAbsentes), isEmpty);
  });

  test('les totaux du bandeau', () {
    final p = poste(constantes: [cst('K1', 'P1', '2026-11-23T09:30')], soins: [soin('S1', 'ADM1', 'P1', '2026-11-23', '14:00')], taches: [tache('T1', 'P1'), tache('T2', 'P2')]);
    final t = hosPosteSoinsTotaux(p);
    expect(t.patients, 3);
    expect(t.soins, 1);
    expect(t.ordres, 2);
    expect(t.traitements, 0);
    expect(t.alertes, 2, reason: 'P2 et P3 n’ont aucune constante');
  });
  test('(23/11/2026) une DOUBLE ADMINISTRATION du même passage est signalée au soignant, les deux fiches restent', () {
    Map<String, Object?> adm(String id, String par) => {'id': id, 'statut': 'actif', 'prescriptionId': 'PR1', 'ligneIndex': 0, 'rang': 2, 'patientId': 'P1', 'libelle': 'Paracétamol', 'executant': par};
    final p = poste(prescriptions: [presc('PR1', 'P1')], administrations: [adm('A1', 'Awa'), adm('A2', 'Koffi')]).first;
    expect(p.alertes.where((a) => a.code == 'DOUBLE_ADMINISTRATION'), hasLength(1));
    expect(p.alertes.firstWhere((a) => a.code == 'DOUBLE_ADMINISTRATION').motif, contains('Awa et Koffi'));
    final seule = poste(prescriptions: [presc('PR1', 'P1')], administrations: [adm('A1', 'Awa')]).first;
    expect(seule.alertes.where((a) => a.code == 'DOUBLE_ADMINISTRATION'), isEmpty);
  });
}
