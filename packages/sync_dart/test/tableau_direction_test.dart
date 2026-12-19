// LE TÉLÉPHONE DE LA DIRECTION (23/11/2026) : la mère diffuse le tableau de bord (agrégats non nominatifs) et les éléments à valider par le canal chiffré des téléphones, aux seuls
// appareils de profil `direction` ; rien n'est nominatif ; un téléphone de la Direction n'écrit aucune collection ; le téléphone range le message après l'avoir revérifié.
import 'dart:convert';

import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_sync/src/commun.dart';
import 'package:sigh_sync/src/mere.dart';
import 'package:sigh_sync/src/mobile.dart';
import 'package:test/test.dart';

void main() {
  late Mere m;

  Future<void> fiche(String col, String id, Map<String, Object?> data) =>
      m.base.exec('INSERT INTO fiches(collection,id,data,fieldseq,archive) VALUES(?,?,?,?,0)', [col, id, jsonEncode(data), '{}']);

  Future<void> appareil(String uuid, String profil, String? fonction, {String etat = 'actif'}) =>
      m.base.exec('INSERT INTO appareils(uuid,etiquette,role,etat,profil,fonction) VALUES(?,?,?,?,?,?)', [uuid, 'Appareil $uuid', 'mobile', etat, profil, fonction]);

  Future<List<Map<String, Object?>>> sorties(String uuid) async =>
      [for (final r in await m.base.select('SELECT charge FROM sortie WHERE appareil=? ORDER BY n', [uuid])) (jsonDecode(r['charge'] as String) as Map).cast<String, Object?>()];

  setUp(() async {
    m = await Mere.creer(ConfigMere(port: 0, dbChemin: ':memory:', versionApplication: '2.0.1'));
    await fiche('patients', 'P1', {'statut': 'actif', 'nom': 'ZANTCHEDE', 'prenom': 'Kadidja', 'code': 'CBG/1/26', 'telephone': '00 00 00 00 02', 'fictif': true});
    await fiche('factures', 'F1', {'date': DateTime.now().toIso8601String().substring(0, 10), 'montantTTC': 12000, 'montantPaye': 5000, 'reliquat': 7000, 'patient': 'ZANTCHEDE Kadidja'});
    await fiche('actes', 'ACT1', {'id': 'ACT1', 'libelle': 'Consultation spécialisée', 'tarifProvisoire': true, 'prix': 7777});
    await fiche('enquetes', 'ENQ1', {'id': 'ENQ1', 'libelle': 'Satisfaction des patients', 'aValider': true});
  });

  test('un téléphone de la Direction reçoit le tableau ; un soignant, une réception, un appareil révoqué ou de fonction inconnue n\'en reçoivent pas', () async {
    await appareil('dir', mobProfilDirection, 'direction');
    await appareil('soin', 'soignant', 'medecin');
    await appareil('rec', 'reception', null);
    await appareil('revo', mobProfilDirection, 'direction', etat: 'revoque');
    await appareil('autre', mobProfilDirection, 'medecin');
    expect(await m.pont.indicateurs.diffuserTableauDirection(), 1);
    expect(await sorties('dir'), hasLength(1));
    for (final u in ['soin', 'rec', 'revo', 'autre']) {
      expect(await sorties(u), isEmpty, reason: u);
    }
  });

  test('le message est conforme, porte les éléments à valider par leur seul libellé, et ne contient AUCUNE donnée de patient', () async {
    await appareil('dir', mobProfilDirection, 'direction');
    await m.pont.indicateurs.diffuserTableauDirection();
    final charge = (await sorties('dir')).single;
    expect(charge['type'], 'tableau_direction');
    final msg = charge['tableau'];
    expect(mobValiderTableauDirection(msg), isEmpty);
    final t = mobDecoderTableauDirection((msg as Map).cast<String, Object?>());
    final actes = t.validations.firstWhere((f) => f.famille == 'actes');
    expect(actes.elements.single.libelle, 'Consultation spécialisée');
    expect(t.validations.any((f) => f.famille == 'enquetes'), isTrue);
    final brut = jsonEncode(charge);
    for (final interdit in ['ZANTCHEDE', 'Kadidja', 'CBG/1/26', '00 00 00 00 02', 'Pharma']) {
      expect(brut.contains(interdit), isFalse, reason: interdit);
    }
    // Les prix des actes ne partent pas : seul le libellé de l'élément voyage.
    expect(brut.contains('7777'), isFalse);
    expect(mobLireIndicateur(t.instantane, 'patients.actifs'), 1);
  });

  test('l\'intervalle est respecté, et la diffusion forcée repart', () async {
    await appareil('dir', mobProfilDirection, 'da');
    expect(await m.pont.indicateurs.diffuserTableauDirection(), 1);
    expect(await m.pont.indicateurs.diffuserTableauDirection(), 0, reason: 'intervalle non écoulé');
    expect(await m.pont.indicateurs.diffuserTableauDirection(forcer: true), 1);
    expect(await sorties('dir'), hasLength(2));
  });

  test('les familles à valider suivent la MATRICE : une décision qui retire le geste retire la famille de ce téléphone', () async {
    await appareil('dir', mobProfilDirection, 'direction');
    await appareil('daf', mobProfilDirection, 'da');
    await fiche('rbac', 'RBAC-da', {
      'id': 'RBAC-da',
      'role': 'da',
      'statut': 'actif',
      'droitsGestes': {gesteValidationsVueComplete: false, gesteValiderRefDirection: false},
      'definiLe': '2026-11-23'
    });
    await m.pont.indicateurs.diffuserTableauDirection();
    List<String> familles(Map<String, Object?> c) => [for (final f in (c['tableau'] as Map)['validations'] as List) '${(f as Map)['famille']}'];
    final dir = familles((await sorties('dir')).single);
    final daf = familles((await sorties('daf')).single);
    expect(dir, containsAll(['actes', 'enquetes']));
    expect(daf, isNot(contains('actes')));
    expect(daf, isNot(contains('enquetes')));
  });

  test('un rôle à qui la clinique retire le geste de consultation cesse de recevoir le tableau, sans réappairage', () async {
    await appareil('daf', mobProfilDirection, 'da');
    await fiche('rbac', 'RBAC-da', {'id': 'RBAC-da', 'role': 'da', 'statut': 'actif', 'droitsGestes': {gesteConsulterTableauMobile: false}, 'definiLe': '2026-11-23'});
    expect(await m.pont.indicateurs.diffuserTableauDirection(forcer: true), 0);
    expect(await sorties('daf'), isEmpty);
  });

  test('un téléphone de la Direction n\'écrit aucune collection : la mère refuse en nommant', () {
    expect(autorise[mobProfilDirection], {'validationsDeposees'});
    expect(autorise.containsKey(mobProfilDirection), isTrue);
  });

  test('le téléphone range un message conforme, garde le précédent pour la comparaison, ignore un message plus ancien, refuse un message non conforme', () {
    final mob = Mobile(ConfigMobile(port: 0, relais: 'http://127.0.0.1:1', dbChemin: ':memory:'));
    Map<String, Object?> message(int le) {
      final inst = (jsonDecode(r'''{"schema":1,"genere_le":0,"version_application":"1.0.0","etat_jeu":"production","patients":{"actifs":3,"nouveaux_mois":1},
        "activite_mois":{"m2_consultations":4,"m2_visites":null,"m2_rendezvous":0,"m3_admissions":1},
        "facturation_mois":{"factures_emises":2,"montant_facture":1000,"montant_encaisse":500,"reste_du":500},
        "stock":{"articles_sous_seuil":0,"lots_proches_peremption":0,"lots_perimes":0},
        "comptabilite":{"echeances_en_retard":0,"brouillons_non_valides":0,"prochaine_echeance_code":null,"prochaine_echeance_date":null},
        "utilisateurs_actifs":2,"taux_occupation_lits_pct":null,"postes":[]}''') as Map).cast<String, Object?>();
      return {'schema': 1, 'genere_le': le, 'instantane': inst, 'validations': <Object?>[]};
    }

    mob.recevoir({'type': 'tableau_direction', 'tableau': message(2000)});
    mob.recevoir({'type': 'tableau_direction', 'tableau': message(3000)});
    mob.recevoir({'type': 'tableau_direction', 'tableau': message(1000)});
    mob.recevoir({'type': 'tableau_direction', 'tableau': {...message(4000), 'patient': 'X'}});
    expect(jsonDecode(mob.base.meta('tableau_direction')!)['genere_le'], 3000);
    expect(jsonDecode(mob.base.meta('tableau_direction_avant')!)['genere_le'], 2000);
    expect(mob.alertes.where((a) => a['type'] == 'tableau_non_conforme'), hasLength(1));
  });
}
