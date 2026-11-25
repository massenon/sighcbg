// « MON SERVICE » SUR LE TÉLÉPHONE DU SOIGNANT (23/11/2026) : la mère livre, par le canal chiffré, la seule vue du SERVICE du soignant (RG-13), sous le geste réservé ; « Fait » et « Administrer »
// sont des dépôts signés contrôlés à l'arrivée ; le canal SUIT l'interrupteur de publication ; le téléphone range le message (schéma fermé) et le rend avec sa date.
import 'dart:convert';

import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_sync/src/commun.dart';
import 'package:sigh_sync/src/mere.dart';
import 'package:sigh_sync/src/mobile.dart';
import 'package:test/test.dart';

void main() {
  late Mere m;
  var n = 0;
  final services = hosServicesDeSoins();
  final svcA = services[0], svcB = services[1];

  Future<void> fiche(String col, String id, Map<String, Object?> data) =>
      m.base.exec('INSERT INTO fiches(collection,id,data,fieldseq,archive) VALUES(?,?,?,?,0)', [col, id, jsonEncode(data), '{}']);

  Future<Appareil> telephone(String uuid, String fonction, String? service, {String profil = 'soignant'}) async {
    await m.base.exec('INSERT INTO appareils(uuid,etiquette,role,etat,profil,fonction,service) VALUES(?,?,?,?,?,?,?)', [uuid, 'Téléphone $uuid', 'mobile', 'actif', profil, fonction, service]);
    await m.base.poserMeta('sortie_seq:$uuid', await m.seqMax());
    return Appareil(uuid, 'mobile', profil, fonction, service);
  }

  Map<String, Object?> vue(String service, {String nom = 'Patient P1'}) => mobConstruireMonService(
      service: service,
      patients: hosPosteSoins(
          admissions: [
            {'id': 'ADM1', 'statut': 'en_cours', 'lit': '${hosChambres.firstWhere((c) => c.aile == service).code} LIT1', 'chambre': hosChambres.firstWhere((c) => c.aile == service).code, 'patientId': 'P1', 'patient': nom, 'patientCode': 'CBG/1/26'}
          ],
          maintenant: DateTime.now()),
      maintenant: DateTime.now(),
      constantePerimeeHeures: 4);

  Future<List<Map<String, Object?>>> sorties(String uuid) async =>
      [for (final r in await m.base.select('SELECT charge FROM sortie WHERE appareil=? ORDER BY n', [uuid])) (jsonDecode(r['charge'] as String) as Map).cast<String, Object?>()];

  Map<String, Object?> depot({String role = 'infirmier', String genre = mobGenreServiceFait, String cible = 'T1'}) =>
      mobComposerDepotService(genre: genre, cible: cible, libelle: 'Perfusion', patientCode: 'CBG/1/26', auteur: 'Awa K.', role: role, maintenant: DateTime.now(), peutExecuter: true, nouvelId: 'VDP-MOB-${n++}').fiche!;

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

  setUp(() async {
    m = await Mere.creer(ConfigMere(port: 0, dbChemin: ':memory:', versionApplication: '2.0.1'));
  });

  group('la livraison : le service du soignant, sous le geste réservé, rien d\'un autre service', () {
    test('chaque téléphone ne reçoit que la vue de SON service ; un autre service, un rôle sans geste, un téléphone sans service : rien', () async {
      await telephone('a', 'infirmier', svcA);
      await telephone('b', 'infirmier', svcB);
      await telephone('sans', 'infirmier', null);
      await telephone('medecin', 'medecin', svcA);
      final env = {svcA: vue(svcA, nom: 'Patient A'), svcB: vue(svcB, nom: 'Patient B')};
      expect(await m.pont.indicateurs.diffuserMonService(env), 2);
      final a = (await sorties('a')).where((s) => s['type'] == 'mon_service').single;
      final b = (await sorties('b')).where((s) => s['type'] == 'mon_service').single;
      expect(jsonEncode(a), contains('Patient A'));
      expect(jsonEncode(a), isNot(contains('Patient B')), reason: 'RG-13');
      expect(jsonEncode(b), contains('Patient B'));
      expect(jsonEncode(b), isNot(contains('Patient A')), reason: 'RG-13');
      expect((await sorties('sans')).where((s) => s['type'] == 'mon_service'), isEmpty);
      expect((await sorties('medecin')).where((s) => s['type'] == 'mon_service'), isEmpty, reason: 'le médecin ne détient pas le geste de consultation');
    });
    test('un message dont le service n\'est pas celui du téléphone ne part jamais (étiquette contre périmètre)', () async {
      await telephone('a', 'infirmier', svcA);
      expect(await m.pont.indicateurs.diffuserMonService({svcA: vue(svcB)}), 0);
      expect(await sorties('a'), isEmpty);
    });
    test('un message non conforme ne part pas', () async {
      await telephone('a', 'infirmier', svcA);
      expect(await m.pont.indicateurs.diffuserMonService({svcA: {...vue(svcA), 'diagnostic': 'x'}}), 0);
      expect((await sorties('a')).where((s) => s['type'] == 'mon_service'), isEmpty);
    });
    test('le geste retiré par la fiche de rôle de la mère coupe la livraison, sans réappairage', () async {
      await telephone('a', 'infirmier', svcA);
      await fiche('rbac', 'RBAC-i', {'id': 'RBAC-i', 'role': 'infirmier', 'statut': 'actif', 'droitsGestes': {gesteConsulterServiceMobile: false}});
      expect(await m.pont.indicateurs.diffuserMonService({svcA: vue(svcA)}), 0);
    });
    test('l\'intervalle est respecté, « forcer » le passe', () async {
      await telephone('a', 'infirmier', svcA);
      expect(await m.pont.indicateurs.diffuserMonService({svcA: vue(svcA)}), 1);
      expect(await m.pont.indicateurs.diffuserMonService({svcA: vue(svcA)}), 0);
      expect(await m.pont.indicateurs.diffuserMonService({svcA: vue(svcA)}, forcer: true), 1);
    });
    test('publication coupée : UNE notice par téléphone, plus de vue ; à la réouverture la vue repart', () async {
      await telephone('a', 'infirmier', svcA);
      expect(await m.pont.indicateurs.diffuserMonService({svcA: vue(svcA)}), 1);
      await m.pont.indicateurs.regler({'publier': false});
      expect(await m.pont.indicateurs.diffuserMonService({svcA: vue(svcA)}, forcer: true), 1, reason: 'la notice, une fois');
      expect(await m.pont.indicateurs.diffuserMonService({svcA: vue(svcA)}, forcer: true), 0);
      final s = await sorties('a');
      expect(s.where((x) => x['type'] == 'mon_service'), hasLength(1));
      expect(s.where((x) => x['type'] == 'publication_suspendue'), hasLength(1));
      await m.pont.indicateurs.regler({'publier': true});
      expect(await m.pont.indicateurs.diffuserMonService({svcA: vue(svcA)}, forcer: true), 1);
      expect((await sorties('a')).where((x) => x['type'] == 'mon_service'), hasLength(2));
    });
  });

  group('les dépôts « Fait » et « Administrer » : contrôlés à l\'arrivée', () {
    test('un dépôt intact est accepté, écrit sous le rôle et le service FIXÉS à l\'appairage, sans champ de verdict', () async {
      final a = await telephone('a', 'infirmier', svcA);
      final d = {...depot(), 'etat': valDepotAppliquee, 'resultatCode': 'X', 'serviceAppareil': 'Aile truquée'};
      // L'empreinte ne couvre pas les champs de verdict : le dépôt reste intègre, la mère les écarte.
      final r = await deposer(a, d);
      expect(r['statut'], 'acceptee', reason: '$r');
      final f = (await m.lire('validationsDeposees', '${d['id']}'))!;
      expect(f.data['etat'], valDepotDeposee);
      expect(f.data.containsKey('resultatCode'), isFalse);
      expect(f.data['serviceAppareil'], svcA, reason: 'le service est celui fixé par la mère, jamais celui du téléphone');
      expect(f.data['demandeRole'], 'infirmier');
      expect(await m.base.select("SELECT 1 FROM portee WHERE appareil='a' AND collection='validationsDeposees' AND fiche=?", [d['id']]), hasLength(1));
    });
    test('refus nommés, rien d\'écrit : empreinte altérée, rôle usurpé, sans geste, fonction qui n\'exécute pas, téléphone sans service, genre étranger', () async {
      final a = await telephone('a', 'infirmier', svcA);
      final altere = {...depot(), 'observation': 'ajouté'};
      expect((await deposer(a, altere))['code'], 'EMPREINTE_INVALIDE');
      expect(await m.lire('validationsDeposees', '${altere['id']}'), isNull);
      expect((await deposer(a, depot(role: 'sage_femme')))['code'], 'EMPREINTE_INVALIDE');
      await fiche('rbac', 'RBAC-i', {'id': 'RBAC-i', 'role': 'infirmier', 'statut': 'actif', 'droitsGestes': {gesteExecuterServiceMobile: false}});
      final sans = await deposer(a, depot());
      expect(sans['code'], 'EXECUTION_RESERVEE');
      expect(sans['geste'], isNotEmpty);
      expect(sans['motif'], isNotEmpty);
      final as_ = await telephone('as', 'aide_soignant', svcA);
      expect((await deposer(as_, depot(role: 'aide_soignant')))['code'], 'EXECUTION_RESERVEE', reason: 'l\'aide-soignante n\'a pas le geste d\'origine');
      final nu = await telephone('nu', 'sage_femme', null);
      expect((await deposer(nu, depot(role: 'sage_femme')))['code'], 'SERVICE_NON_AFFECTE');
      expect((await deposer(a, {...depot(), 'genre': 'referentiel_signe'}))['statut'], 'refusee');
      expect((await deposer(a, depot(), type: 'modifier'))['code'], 'droit_refuse');
    });
    test('le médecin prescrit, il n\'exécute pas : SOIN_NON_HABILITE même avec le geste accordé par une fiche', () async {
      final med = await telephone('med', 'medecin', svcA);
      await fiche('rbac', 'RBAC-m', {'id': 'RBAC-m', 'role': 'medecin', 'statut': 'actif', 'droitsGestes': {gesteExecuterServiceMobile: true}});
      expect((await deposer(med, depot(role: 'medecin')))['code'], 'SOIN_NON_HABILITE');
    });
    test('publication coupée : le dépôt est refusé (PUBLICATION_SUSPENDUE), le canal suit l\'interrupteur', () async {
      final a = await telephone('a', 'infirmier', svcA);
      await m.pont.indicateurs.regler({'publier': false});
      final r = await deposer(a, depot());
      expect((r['statut'], r['code']), ('refusee', 'PUBLICATION_SUSPENDUE'));
    });
    test('un téléphone de soin ne dépose pas autre chose dans cette collection', () async {
      final a = await telephone('a', 'infirmier', svcA);
      final r = await deposer(a, {'id': 'X1', 'genre': 'circuit_achat', 'cible': 'B1'});
      expect(r['statut'], 'refusee');
    });
  });

  group('le téléphone range le message, schéma fermé, et le rend avec sa date', () {
    Future<(Mobile, Map<String, Object?>)> mobile() async {
      final t = Mobile(ConfigMobile(port: 0, relais: 'http://127.0.0.1:1', dbChemin: ':memory:'));
      return (t, vue(svcA));
    }

    test('GET /mon-service : la vue reçue, sa date de réception ; un message non conforme n\'est jamais rangé ; la notice de suspension la retire', () async {
      final (t, v) = await mobile();
      t.recevoir({'type': 'mon_service', 'vue': v});
      var (_, c) = await t.commande('GET /mon-service', const {}, const {});
      expect(((c! as Map)['vue'] as Map)['service'], svcA);
      expect(((c as Map)['recu_le'] as num) > 0, isTrue);
      t.recevoir({'type': 'mon_service', 'vue': {...v, 'adresse': 'x'}});
      expect(t.alertes.any((a) => a['type'] == 'mon_service_non_conforme'), isTrue);
      t.recevoir({'type': 'publication_suspendue', 'genere_le': (v['genere_le'] as int) + 1000});
      (_, c) = await t.commande('GET /mon-service', const {}, const {});
      expect((c! as Map)['vue'], isNull);
      expect((c as Map)['suspendue_le'], isNotNull);
      // Une vue antérieure à la notice ne revient pas ; la reprise est une vue postérieure.
      t.recevoir({'type': 'mon_service', 'vue': v});
      (_, c) = await t.commande('GET /mon-service', const {}, const {});
      expect((c! as Map)['vue'], isNull);
      t.recevoir({'type': 'mon_service', 'vue': {...v, 'genere_le': (v['genere_le'] as int) + 5000}});
      (_, c) = await t.commande('GET /mon-service', const {}, const {});
      expect((c! as Map)['vue'], isNotNull);
    });
  });

  test('l\'affectation du code : le service est refusé s\'il est inconnu du plan, enregistré sinon', () async {
    expect(() => m.affectationMobile({'profil': 'soignant', 'fonction': 'infirmier', 'service': 'Aile inconnue'}), throwsA(isA<Err>()));
    expect(m.affectationMobile({'profil': 'soignant', 'fonction': 'infirmier', 'service': svcA}).service, svcA);
    // Essai piloté du 25/11/2026 : un soignant dont la fonction ouvre « Mon service » ne s'appaire plus sans service (refus nommé SERVICE_REQUIS, 422) ; le médecin, si.
    expect(() => m.affectationMobile({'profil': 'soignant', 'fonction': 'infirmier'}), throwsA(isA<Err>().having((e) => e.code, 'code', 'SERVICE_REQUIS').having((e) => e.statut, 'statut', 422).having((e) => '${e.corps['geste']}', 'geste', contains('service'))));
    expect(m.affectationMobile({'profil': 'soignant', 'fonction': 'medecin'}).service, isNull);
  });
}
