// LA VALIDATION DEPUIS LE TÉLÉPHONE DE LA DIRECTION (23/11/2026) : la décision signée est déposée par le canal chiffré, contrôlée à l'arrivée par la mère (rôle fixé à l'appairage, empreinte, geste
// réservé dans sa matrice, publication ouverte) ; refus nommé et rien d'écrit ; et le canal des téléphones SUIT l'interrupteur de publication.
import 'dart:convert';

import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_sync/src/commun.dart';
import 'package:sigh_sync/src/mere.dart';
import 'package:sigh_sync/src/mobile.dart';
import 'package:test/test.dart';

void main() {
  late Mere m;
  var n = 0;

  Future<void> fiche(String col, String id, Map<String, Object?> data) =>
      m.base.exec('INSERT INTO fiches(collection,id,data,fieldseq,archive) VALUES(?,?,?,?,0)', [col, id, jsonEncode(data), '{}']);

  Future<Appareil> telephone(String uuid, String fonction) async {
    await m.base.exec('INSERT INTO appareils(uuid,etiquette,role,etat,profil,fonction) VALUES(?,?,?,?,?,?)', [uuid, 'Téléphone $uuid', 'mobile', 'actif', mobProfilDirection, fonction]);
    await m.base.poserMeta('sortie_seq:$uuid', await m.seqMax());
    return Appareil(uuid, 'mobile', mobProfilDirection, fonction);
  }

  Map<String, Object?> decision({String role = 'direction', String motif = 'Enquête relue.'}) {
    final v = decisionSigneeDeposerMobile(
        famille: 'enquetes', id: 'ENQ1', libelle: 'Satisfaction des patients', auteur: 'Dr Directeur', role: role, maintenant: DateTime.now(), motif: motif, peutADistance: true, nouvelId: 'VDP-MOB-${n++}');
    return {...v.fiche!};
  }

  Future<Map<String, Object?>> deposer(Appareil a, Map<String, Object?> champs, {String collection = 'validationsDeposees', String type = 'creer'}) async {
    final epoch = await m.base.metaInt('epoch');
    final r = await m.pousser(a, {
      'epoch': epoch,
      'horloge': DateTime.now().millisecondsSinceEpoch,
      'ops': [
        {'id': 'op-${n++}', 'collection': collection, 'fiche': '${champs['id']}', 'type': type, 'hlc': DateTime.now().millisecondsSinceEpoch, 'champs': champs}
      ]
    });
    return ((r['resultats'] as List).single as Map).cast<String, Object?>();
  }

  Future<List<Map<String, Object?>>> sorties(String uuid) async =>
      [for (final r in await m.base.select('SELECT charge FROM sortie WHERE appareil=? ORDER BY n', [uuid])) (jsonDecode(r['charge'] as String) as Map).cast<String, Object?>()];

  setUp(() async {
    m = await Mere.creer(ConfigMere(port: 0, dbChemin: ':memory:', versionApplication: '2.0.1'));
    await fiche('enquetes', 'ENQ1', {'id': 'ENQ1', 'libelle': 'Satisfaction des patients', 'aValider': true});
  });

  test('la décision signée de la Direction est acceptée : écrite comme dépôt « déposée », sous le rôle FIXÉ à l\'appairage, et rangée dans la portée du téléphone', () async {
    final a = await telephone('dir', 'direction');
    final d = decision();
    final r = await deposer(a, d);
    expect(r['statut'], 'acceptee', reason: '$r');
    final f = (await m.lire('validationsDeposees', '${d['id']}'))!;
    expect(f.data['etat'], valDepotDeposee);
    expect(f.data['demandeRole'], 'direction');
    expect(f.data['signeeEmpreinte'], d['signeeEmpreinte']);
    expect((await m.base.select("SELECT 1 FROM portee WHERE appareil='dir' AND collection='validationsDeposees' AND fiche=?", [d['id']])), hasLength(1));
  });

  test('un téléphone ne s\'écrit pas de verdict : les champs de résultat sont écartés et l\'état est « déposée »', () async {
    final a = await telephone('dir', 'direction');
    final d = {...decision(), 'etat': valDepotAppliquee, 'resultatCode': 'X', 'traitePar': 'moi', 'appliqueLe': '2026-01-01', 'notifieLe': 'x'};
    expect((await deposer(a, d))['statut'], 'acceptee');
    final f = (await m.lire('validationsDeposees', '${d['id']}'))!;
    expect(f.data['etat'], valDepotDeposee);
    for (final k in ['resultatCode', 'traitePar', 'appliqueLe', 'notifieLe']) {
      expect(f.data.containsKey(k), isFalse, reason: k);
    }
  });

  test('un rôle sans le geste réservé dans la matrice de la mère : VALIDATION_A_DISTANCE_RESERVEE, rien d\'écrit', () async {
    final a = await telephone('daf', 'da');
    final d = decision(role: 'da');
    final r = await deposer(a, d);
    expect(r['statut'], 'refusee');
    expect(r['code'], 'VALIDATION_A_DISTANCE_RESERVEE');
    expect(r['motif'], isNotEmpty);
    expect(r['geste'], isNotEmpty);
    expect(await m.lire('validationsDeposees', '${d['id']}'), isNull);
    // Une décision de la clinique accorde le geste à la DAF : la même décision passe, sans réappairage.
    await fiche('rbac', 'RBAC-da', {'id': 'RBAC-da', 'role': 'da', 'statut': 'actif', 'droitsGestes': {gesteValiderADistance: true}, 'definiLe': '2026-11-23'});
    expect((await deposer(a, decision(role: 'da')))['statut'], 'acceptee');
  });

  test('le geste retiré par la fiche de rôle coupe la validation du téléphone de la Direction', () async {
    final a = await telephone('dir', 'direction');
    await fiche('rbac', 'RBAC-direction', {'id': 'RBAC-direction', 'role': 'direction', 'statut': 'actif', 'droitsGestes': {gesteValiderADistance: false}, 'definiLe': '2026-11-23'});
    final d = decision();
    expect((await deposer(a, d))['code'], 'VALIDATION_A_DISTANCE_RESERVEE');
    expect(await m.lire('validationsDeposees', '${d['id']}'), isNull);
  });

  test('empreinte altérée, objet changé, rôle signé différent du rôle appairé : refus nommés, rien d\'écrit', () async {
    final a = await telephone('dir', 'direction');
    final alteree = {...decision(), 'signeeMotif': 'Motif réécrit après signature'};
    final r1 = await deposer(a, alteree);
    expect(r1['code'], 'EMPREINTE_INVALIDE');
    expect(await m.lire('validationsDeposees', '${alteree['id']}'), isNull);
    final autreCible = {...decision(), 'cible': 'ENQ2'};
    expect((await deposer(a, autreCible))['code'], 'EMPREINTE_INVALIDE');
    final b = await telephone('daf', 'da');
    final usurpe = decision(role: 'direction');
    final r3 = await deposer(b, usurpe);
    expect(r3['code'], 'VALIDATION_A_DISTANCE_RESERVEE');
    expect(await m.lire('validationsDeposees', '${usurpe['id']}'), isNull);
  });

  test('un téléphone de la Direction n\'écrit aucune autre collection, et ne modifie pas un dépôt', () async {
    final a = await telephone('dir', 'direction');
    expect((await deposer(a, {'id': 'P1', 'nom': 'X'}, collection: 'patients'))['code'], 'droit_refuse');
    final d = decision();
    expect((await deposer(a, d))['statut'], 'acceptee');
    expect((await deposer(a, {'id': d['id'], 'etat': 'appliquee'}, type: 'modifier'))['code'], 'droit_refuse');
    expect((await m.lire('validationsDeposees', '${d['id']}'))!.data['etat'], valDepotDeposee);
  });

  test('l\'acquittement de la mère (verdict écrit sur la même fiche) revient au téléphone par sa portée', () async {
    final a = await telephone('dir', 'direction');
    final d = decision();
    expect((await deposer(a, d))['statut'], 'acceptee');
    final rv = await m.traiter({
      'id': 'verdict-1', 'collection': 'validationsDeposees', 'fiche': '${d['id']}', 'type': 'modifier', 'hlc': DateTime.now().millisecondsSinceEpoch + 5,
      'vu': (await m.lire('validationsDeposees', '${d['id']}'))!.fieldseq, 'champs': {'etat': valDepotAppliquee, 'traitePar': 'Poste mère'}
    }, Appareil('mere', 'mere'));
    expect(rv['statut'], 'acceptee', reason: '$rv');
    await m.pont.diffuser();
    final ops = [for (final s in await sorties('dir')) if (s['type'] == 'ops') ...(s['ops'] as List)];
    expect(ops.any((o) => (o as Map)['fiche'] == d['id'] && (o['champs'] as Map)['etat'] == valDepotAppliquee), isTrue);
  });

  group('le canal chiffré SUIT l\'interrupteur de publication', () {
    test('publication coupée : plus de tableau, UNE notice « publication suspendue » par téléphone, plus de validation acceptée ; à la réouverture le tableau repart', () async {
      final a = await telephone('dir', 'direction');
      expect(await m.pont.indicateurs.diffuserTableauDirection(), 1);
      expect((await sorties('dir')).where((s) => s['type'] == 'tableau_direction'), hasLength(1));
      await m.pont.indicateurs.regler({'publier': false});
      expect(await m.pont.indicateurs.diffuserTableauDirection(forcer: true), 1, reason: 'la notice, une fois');
      expect(await m.pont.indicateurs.diffuserTableauDirection(forcer: true), 0, reason: 'pas de seconde notice');
      final apres = await sorties('dir');
      expect(apres.where((s) => s['type'] == 'tableau_direction'), hasLength(1), reason: 'aucun nouveau tableau');
      expect(apres.where((s) => s['type'] == 'publication_suspendue'), hasLength(1));
      final r = await deposer(a, decision());
      expect(r['statut'], 'refusee');
      expect(r['code'], 'PUBLICATION_SUSPENDUE');
      // Le téléphone ne reçoit plus d'opérations tant que c'est coupé (le curseur n'avance pas), tout part à la reprise.
      await fiche('rbac', 'RBAC-x', {'id': 'RBAC-x', 'role': 'direction', 'statut': 'actif'});
      await m.traiter({'id': 'op-rbac', 'collection': 'rbac', 'fiche': 'RBAC-y', 'type': 'creer', 'hlc': 1, 'champs': {'role': 'direction', 'statut': 'actif'}}, Appareil('mere', 'mere'));
      final avantReprise = (await sorties('dir')).length;
      await m.pont.diffuser();
      expect((await sorties('dir')).length, avantReprise);
      await m.pont.indicateurs.regler({'publier': true});
      await m.pont.diffuser();
      expect((await sorties('dir')).length, greaterThan(avantReprise));
      expect(await m.pont.indicateurs.diffuserTableauDirection(), 1);
      expect((await sorties('dir')).where((s) => s['type'] == 'tableau_direction'), hasLength(2));
      expect((await deposer(a, decision()))['statut'], 'acceptee');
    });

    test('un téléphone de soins n\'est pas concerné par l\'interrupteur', () async {
      await m.base.exec('INSERT INTO appareils(uuid,etiquette,role,etat,profil,fonction) VALUES(?,?,?,?,?,?)', ['soin', 'Soignant', 'mobile', 'actif', 'soignant', 'medecin']);
      await m.base.poserMeta('sortie_seq:soin', 0);
      await m.pont.indicateurs.regler({'publier': false});
      await m.traiter({'id': 'op-rbac2', 'collection': 'rbac', 'fiche': 'RBAC-z', 'type': 'creer', 'hlc': 1, 'champs': {'role': 'medecin', 'statut': 'actif'}}, Appareil('mere', 'mere'));
      await m.pont.diffuser();
      expect((await sorties('soin')).isNotEmpty, isTrue);
    });

    test('le téléphone retire ce qu\'il détenait à la notice, la dit, et reprend au tableau suivant ; une notice illisible est signalée', () async {
      final mob = Mobile(ConfigMobile(port: 0, relais: 'http://127.0.0.1:1', dbChemin: ':memory:'));
      final inst = (jsonDecode(r'''{"schema":1,"genere_le":0,"version_application":"1.0.0","etat_jeu":"production","patients":{"actifs":3,"nouveaux_mois":1},
        "activite_mois":{"m2_consultations":4,"m2_visites":null,"m2_rendezvous":0,"m3_admissions":1},
        "facturation_mois":{"factures_emises":2,"montant_facture":1000,"montant_encaisse":500,"reste_du":500},
        "stock":{"articles_sous_seuil":0,"lots_proches_peremption":0,"lots_perimes":0},
        "comptabilite":{"echeances_en_retard":0,"brouillons_non_valides":0,"prochaine_echeance_code":null,"prochaine_echeance_date":null},
        "utilisateurs_actifs":2,"taux_occupation_lits_pct":null,"postes":[]}''') as Map).cast<String, Object?>();
      Map<String, Object?> tableau(int le) => {'schema': 1, 'genere_le': le, 'instantane': inst, 'validations': <Object?>[]};
      mob.recevoir({'type': 'tableau_direction', 'tableau': tableau(2000)});
      mob.recevoir({'type': 'publication_suspendue', 'genere_le': 3000});
      var (_, c) = await mob.commande('GET /tableau', const {}, const {});
      expect((c! as Map)['tableau'], isNull);
      expect((c as Map)['suspendue_le'], 3000);
      mob.recevoir({'type': 'tableau_direction', 'tableau': tableau(2500)});
      (_, c) = await mob.commande('GET /tableau', const {}, const {});
      expect((c! as Map)['tableau'], isNull, reason: 'un tableau antérieur à la notice ne revient pas');
      mob.recevoir({'type': 'tableau_direction', 'tableau': tableau(4000)});
      (_, c) = await mob.commande('GET /tableau', const {}, const {});
      expect((c! as Map)['tableau'], isNotNull);
      expect((c as Map)['suspendue_le'], isNull);
      mob.recevoir({'type': 'publication_suspendue', 'genere_le': 'x'});
      expect(mob.alertes.where((a) => a['type'] == 'publication_suspendue_non_conforme'), hasLength(1));
    });
  });

  test('les ventilations partent dans le message, sans donnée nominative ; les petits effectifs sont masqués', () async {
    await telephone('dir', 'direction');
    final aujourdhui = DateTime.now().toIso8601String().substring(0, 10);
    for (var i = 0; i < 6; i++) {
      await fiche('factures', 'F$i', {
        'date': aujourdhui, 'montantTTC': 1000, 'montantPaye': 1000, 'reliquat': 0, 'modePaiement': 'especes', 'patient': 'ZANTCHEDE Kadidja', 'patientCode': 'CBG/1/26',
        'dernierReglement': {'date': aujourdhui, 'montant': 1000, 'mode': 'especes'}
      });
    }
    await fiche('factures', 'FX', {'date': aujourdhui, 'montantTTC': 7771, 'montantPaye': 7771, 'reliquat': 0, 'modePaiement': 'cheque', 'dernierReglement': {'date': aujourdhui, 'montant': 7771, 'mode': 'cheque'}});
    await m.pont.indicateurs.diffuserTableauDirection();
    final charge = (await sorties('dir')).singleWhere((s) => s['type'] == 'tableau_direction');
    final msg = charge['tableau'] as Map;
    expect(mobValiderTableauDirection(msg), isEmpty);
    final v = mobDecoderTableauDirection(msg.cast<String, Object?>()).ventilations!;
    final modes = ((v['recettes'] as Map)['j7'] as Map)['modes'] as List;
    expect((modes.firstWhere((x) => (x as Map)['code'] == 'especes') as Map)['montant'], 6000);
    expect(modes.any((x) => (x as Map)['code'] == 'cheque'), isFalse, reason: 'un seul chèque : sous le seuil');
    final brut = jsonEncode(charge);
    for (final interdit in ['ZANTCHEDE', 'Kadidja', 'CBG/1/26', '7771']) {
      expect(brut.contains(interdit), isFalse, reason: interdit);
    }
  });
}
