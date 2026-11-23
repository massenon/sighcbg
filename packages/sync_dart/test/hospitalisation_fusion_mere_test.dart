// L'HOSPITALISATION QUI VOYAGE DES FILEULS (23/11/2026) côté MÈRE : la mère applique les règles du domaine à chaque écriture d'un poste. Deux fileuls hors ligne : même soin saisi deux fois, fait contre dû,
// deux « fait », double administration, ordre modifié des deux côtés, annulation contre exécution, droit relu dans la matrice ; rejeu idempotent ; rien de brut vers un téléphone.
import 'dart:convert';

import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_sync/src/mere.dart';
import 'package:test/test.dart';

typedef M = Map<String, Object?>;

void main() {
  late Mere m;
  var n = 0;
  final f1 = Appareil('F1', 'fileul'), f2 = Appareil('F2', 'fileul'), mere = Appareil('MERE', 'mere');

  Future<M> ecrire(Appareil a, String col, String fiche, String type, M champs, {String? role, String? opId}) async {
    final epoch = await m.base.metaInt('epoch');
    final r = await m.pousser(a, {
      'epoch': epoch,
      'horloge': DateTime.now().millisecondsSinceEpoch,
      'ops': [
        {'id': opId ?? 'op-${n++}', 'collection': col, 'fiche': fiche, 'type': type, 'hlc': DateTime.now().millisecondsSinceEpoch, 'champs': {...champs, if (role != null) champRoleAuteur: role}}
      ]
    });
    return ((r['resultats'] as List).single as Map).cast<String, Object?>();
  }

  Future<M?> fiche(String col, String id) async => (await m.lire(col, id))?.data;

  setUp(() async {
    m = await Mere.creer(ConfigMere(port: 0, dbChemin: ':memory:', versionApplication: '2.0.1'));
  });

  final soin = {'patientCode': 'CBG/12/26', 'acte': 'Pansement', 'date': '2026-11-23', 'heure': '10:00', 'etat': 'planifie', 'patient': 'Patient'};
  final cle = hosIdentiteContenu('soins', soin)!;

  test('(a) le même soin saisi sur deux postes hors ligne est UNE fiche ; le rejeu d\'une opération est sans effet', () async {
    final a = await ecrire(f1, 'soins', cle, 'creer', {...soin, 'idSync': cle}, role: 'infirmier', opId: 'op-fixe');
    expect(a['statut'], 'acceptee');
    final b = await ecrire(f2, 'soins', cle, 'creer', {...soin, 'idSync': cle}, role: 'infirmier');
    expect(b['statut'], 'acceptee');
    final c = await m.base.select("SELECT COUNT(*) AS n FROM fiches WHERE collection='soins'");
    expect(c.first['n'], 1);
    final rejeu = await ecrire(f1, 'soins', cle, 'creer', {...soin, 'idSync': cle}, role: 'infirmier', opId: 'op-fixe');
    expect(rejeu['rejeu'], true);
  });

  test('(b) fait l\'emporte sur dû ; le premier fait est gardé, le second est un conflit nommé ; un fait ne se défait pas ni ne s\'archive', () async {
    await ecrire(f1, 'soins', cle, 'creer', {...soin, 'idSync': cle}, role: 'infirmier');
    await ecrire(f2, 'soins', cle, 'modifier', {'etat': 'realise', 'realiseLe': '2026-11-23T10:00:00Z', 'soignant': 'Awa'}, role: 'infirmier');
    expect((await fiche('soins', cle))!['etat'], 'realise');
    // un poste resté en retard renvoie « planifié » : sans effet
    final retard = await ecrire(f1, 'soins', cle, 'modifier', {'etat': 'planifie'}, role: 'infirmier');
    expect(retard['statut'], 'acceptee');
    expect((await fiche('soins', cle))!['etat'], 'realise');
    // un second « fait » par un autre agent
    await ecrire(f1, 'soins', cle, 'modifier', {'etat': 'realise', 'realiseLe': '2026-11-23T10:05:00Z', 'soignant': 'Koffi'}, role: 'infirmier');
    final x = (await fiche('soins', cle))!;
    expect(x['soignant'], 'Awa');
    expect((x['executionsEnConflit'] as List).single, {'par': 'Koffi', 'le': '2026-11-23T10:05:00Z', 'retenu': 'Awa'});
    expect(((x['alertesHospitalisation'] as List).first as Map)['code'], 'EXECUTION_EN_DOUBLE');
    final arch = await ecrire(f1, 'soins', cle, 'archiver', {}, role: 'infirmier');
    expect(arch['code'], 'ACTE_IRREVERSIBLE');
    expect((await m.lire('soins', cle))!.archive, isFalse);
    // le journal technique ne porte aucune donnée de santé
    final ev = await m.base.select("SELECT message FROM evenements WHERE source='hospitalisation'");
    expect(ev, isNotEmpty);
    for (final e in ev) {
      expect('${e['message']}', isNot(contains('Koffi')));
      expect('${e['message']}', isNot(contains('Pansement')));
    }
  });

  test('(c) double administration : les deux fiches sont gardées, le conflit est nommé et marqué', () async {
    await ecrire(f1, 'prescriptions', 'PRE.1', 'creer', {'patientCode': 'CBG/12/26', 'statut': 'en_cours', 'modalite': 'hospitalier', 'date': '2026-11-23', 'lignes': [{'libelle': 'Amoxicilline', 'nbAdministrations': 3}]}, role: 'medecin');
    final adm = {'prescriptionId': 'PRE.1', 'ligneIndex': 0, 'rang': 2, 'libelle': 'Amoxicilline', 'patientCode': 'CBG/12/26'};
    final a = await ecrire(f1, 'administrations', 'F1-ADM1', 'creer', {...adm, 'executant': 'Awa'}, role: 'infirmier');
    final b = await ecrire(f2, 'administrations', 'F2-ADM1', 'creer', {...adm, 'executant': 'Koffi'}, role: 'infirmier');
    expect(a['statut'], 'acceptee');
    expect(b['statut'], 'acceptee', reason: 'aucune des deux n\'est perdue (RG-14)');
    expect((await fiche('administrations', 'F1-ADM1')), isNotNull);
    final seconde = (await fiche('administrations', 'F2-ADM1'))!;
    expect(seconde['doubleAdministration'], true);
    expect(((seconde['alertesHospitalisation'] as List).first as Map)['code'], 'DOUBLE_ADMINISTRATION');
    expect(seconde['versionExecutee'], 1);
    // une administration ne s'archive pas
    expect((await ecrire(f1, 'administrations', 'F1-ADM1', 'archiver', {}, role: 'infirmier'))['code'], 'ACTE_IRREVERSIBLE');
  });

  test('(d) un ordre modifié des deux côtés : la version la plus récente de la mère gagne, l\'autre reste en historique ; refus nommé une fois exécuté', () async {
    final ordre = {'type': 'acte', 'patientCode': 'CBG/12/26', 'detail': 'Pansement', 'date': '2026-11-23', 'statut': 'en_attente', 'urgent': false};
    final id = hosIdentiteContenu('taches', ordre)!;
    await ecrire(f1, 'taches', id, 'creer', {...ordre, 'idSync': id}, role: 'medecin');
    expect((await fiche('taches', id))!['version'], 1);
    await ecrire(f1, 'taches', id, 'modifier', {'detail': 'Pansement et suture'}, role: 'medecin');
    await ecrire(f2, 'taches', id, 'modifier', {'detail': 'Pansement et bétadine'}, role: 'medecin');
    final x = (await fiche('taches', id))!;
    expect(x['detail'], 'Pansement et bétadine', reason: 'la dernière écriture reçue par la mère est la plus récente');
    expect(x['version'], 3);
    expect((x['historique'] as List).length, 2);
    // exécuté (par une infirmière), puis modifié : refus nommé, version refusée gardée
    await ecrire(f1, 'taches', id, 'modifier', {'statut': 'fait', 'faitLe': '2026-11-23T11:00:00Z', 'faitPar': 'Awa'}, role: 'infirmier');
    final y = (await fiche('taches', id))!;
    expect(y['statut'], 'fait');
    expect(y['versionExecutee'], 3);
    final r = await ecrire(f2, 'taches', id, 'modifier', {'detail': 'Autre chose'}, role: 'medecin');
    expect(r['code'], 'ORDRE_DEJA_EXECUTE');
    final z = (await fiche('taches', id))!;
    expect(z['detail'], 'Pansement et bétadine');
    expect((z['versionsRefusees'] as List).single['champs'], {'detail': 'Autre chose'});
  });

  test('(e) l\'annulation d\'un ordre l\'emporte sur une exécution postérieure, avec alerte ; l\'exécution est gardée', () async {
    final ordre = {'type': 'acte', 'patientCode': 'CBG/12/26', 'detail': 'Perfusion', 'date': '2026-11-23', 'statut': 'en_attente'};
    final id = hosIdentiteContenu('taches', ordre)!;
    await ecrire(f1, 'taches', id, 'creer', {...ordre, 'idSync': id}, role: 'medecin');
    expect((await ecrire(f1, 'taches', id, 'modifier', {'statut': 'archive', 'statutAvantArchivage': 'en_attente'}, role: 'medecin'))['statut'], 'acceptee');
    final r = await ecrire(f2, 'taches', id, 'modifier', {'statut': 'fait', 'faitLe': '2026-11-23T12:00:00Z', 'faitPar': 'Awa'}, role: 'infirmier');
    expect(r['statut'], 'acceptee');
    final x = (await fiche('taches', id))!;
    expect(x['statut'], 'archive');
    expect(x['faitPar'], 'Awa');
    expect(x['executionApresAnnulation'], true);
    expect(((x['alertesHospitalisation'] as List).first as Map)['code'], 'EXECUTION_APRES_ANNULATION');
  });

  test('(f) la mère relit le droit dans sa matrice : un rôle sans le geste est refusé, un rôle accordé par fiche passe, la mère elle-même n\'est pas contrôlée', () async {
    final r = await ecrire(f1, 'soins', 'S-X', 'creer', {...soin, 'idSync': 'S-X'}, role: 'caissier');
    expect(r['code'], 'DROIT_HOSPITALISATION_REQUIS');
    expect(await fiche('soins', 'S-X'), isNull, reason: 'rien n\'est écrit');
    expect((await ecrire(f1, 'soins', 'S-Y', 'creer', {...soin, 'idSync': 'S-Y'}))['code'], 'ROLE_AUTEUR_ABSENT');
    await m.base.exec('INSERT INTO fiches(collection,id,data,fieldseq,archive) VALUES(?,?,?,?,0)',
        ['rbac', 'R1', jsonEncode({'id': 'R1', 'role': 'caissier', 'statut': 'actif', 'droitsGestes': {gesteHosDeposerSoins: true}}), '{}']);
    expect((await ecrire(f1, 'soins', 'S-X', 'creer', {...soin, 'idSync': 'S-X'}, role: 'caissier'))['statut'], 'acceptee');
    expect((await ecrire(mere, 'soins', 'S-Z', 'creer', {...soin, 'idSync': 'S-Z'}))['statut'], 'acceptee');
  });

  test('un ordre est une tâche de type acte : les autres tâches suivent le chemin ordinaire ; la prescription d\'un téléphone n\'est pas celle d\'un poste', () async {
    final t = await ecrire(f1, 'taches', 'TCH-1', 'creer', {'type': 'encaissement', 'statut': 'en_attente'});
    expect(t['statut'], 'acceptee');
    expect((await fiche('taches', 'TCH-1'))!.containsKey('version'), isFalse);
  });

  test('rien de brut vers un téléphone : soins, ordres et administrations sont exclus ; les prescriptions des postes aussi', () async {
    expect(collectionsHospitalisationJamaisMobile, {'soins', 'taches', 'administrations'});
    await ecrire(f1, 'prescriptions', 'PRE.1', 'creer', {'patientCode': 'CBG/12/26', 'statut': 'en_cours', 'lignes': [{'libelle': 'X'}], 'date': '2026-11-23', 'modalite': 'hospitalier'}, role: 'medecin');
    final mob = Appareil('T1', 'mobile', 'soignant', 'infirmier');
    await m.base.exec('INSERT INTO appareils(uuid,etiquette,role,etat,profil,fonction) VALUES(?,?,?,?,?,?)', ['T1', 'Téléphone', 'mobile', 'actif', 'soignant', 'infirmier']);
    final epoch = await m.base.metaInt('epoch');
    await m.pousser(mob, {'epoch': epoch, 'horloge': DateTime.now().millisecondsSinceEpoch, 'ops': [
      {'id': 'op-mob', 'collection': 'prescriptions', 'fiche': 'PRE.MOB', 'type': 'creer', 'hlc': 1, 'champs': {'origine': 'mobile', 'patientId': 'x', 'nature': 'x', 'lignes': []}}
    ]});
    final vus = [for (final r in await m.base.select("SELECT fiche FROM operations WHERE seq>?$sqlPrescriptionsDesMobilesSeules AND collection='prescriptions'", [0])) r['fiche']];
    expect(vus, isNot(contains('PRE.1')), reason: 'la prescription d\'un poste ne part pas vers un téléphone');
  });
}
