import 'dart:convert';
import 'dart:io';

import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

DemandeFacture _depuis(Map<String, dynamic> e, {Map<String, dynamic> modif = const {}}) {
  final m = {...e, ...modif}..remove('groupeTaxe0');
  final lignes = [
    for (var i = 0; i < (m['lignes'] as List).length; i++)
      LigneFacture(
        nom: m['lignes'][i]['nom'] as String,
        prix: m['lignes'][i]['prix'] as int,
        quantite: (m['lignes'][i]['quantite'] as num).toDouble(),
        groupeTaxe: i == 0 && modif.containsKey('groupeTaxe0') ? modif['groupeTaxe0'] as String : m['lignes'][i]['groupeTaxe'] as String,
        code: m['lignes'][i]['code'] as String?,
      )
  ];
  return DemandeFacture(
    ifuEmetteur: m['ifu'] as String,
    type: m['type'] as String,
    lignes: lignes,
    paiements: [for (final p in m['paiements'] as List) PaiementFacture(p['mode'] as String, p['montant'] as int)],
    operateur: m['operateur'] as String,
    operateurId: m['operateurId'] as String?,
    groupeAib: m['groupeAib'] as String?,
    ifuClient: m['ifuClient'] as String?,
    nomClient: m['nomClient'] as String?,
    reference: m['reference'] as String?,
  );
}

void main() {
  final v = jsonDecode(File('test/vecteurs/mecef_emcf_swagger.json').readAsStringSync()) as Map<String, dynamic>;
  final entree = (v['demande'] as Map)['entree'] as Map<String, dynamic>;

  AdaptateurMecefEmcfRest rest(ReponseHttpMecef r, {List<List<Object?>>? journal}) => AdaptateurMecefEmcfRest(
      actif: true,
      transport: (m, c, b) async {
        journal?.add([m, c, b]);
        return r;
      });

  test('le corps de POST /api/invoice suit la spécification', () {
    expect(jsonDecode(jsonEncode(_depuis(entree).toJson())), (v['demande'] as Map)['corps']);
  });

  test('refus locaux nommés', () {
    for (final c in v['refusLocaux'] as List) {
      final refus = _depuis(entree, modif: Map<String, dynamic>.from(c['modif'] as Map)).refusLocal;
      expect(refus?.code, c['code'], reason: '${c['modif']}');
    }
    expect(_depuis(entree).refusLocal, isNull);
  });

  test('désactivé par défaut : refus nommé, aucun appel au transport', () async {
    var appels = 0;
    final a = AdaptateurMecefEmcfRest(transport: (m, c, b) async {
      appels++;
      return const ReponseHttpMecef(200, {});
    });
    expect(a.actif, isFalse);
    await expectLater(a.statut(), throwsA(isA<ErreurMecef>().having((e) => e.refus.code, 'code', mecefCodeDesactive)));
    await expectLater(a.ouvrirFacture(_depuis(entree)), throwsA(isA<ErreurMecef>()));
    expect(appels, 0);
  });

  test('ouverture, refus de la DGI, jeton, serveur', () async {
    final rep = v['reponses'] as Map<String, dynamic>;
    final ok = rep['ouverture'] as Map<String, dynamic>;
    final f = await rest(ReponseHttpMecef(ok['http'] as int, ok['corps'])).ouvrirFacture(_depuis(entree));
    expect(f.uid, ok['attendu']['uid']);
    expect(f.total, ok['attendu']['total']);
    expect(f.simulation, isFalse);
    expect(f.totauxBruts['tb'], 3450);

    for (final k in ['ouvertureRefusee', 'jeton', 'serveur']) {
      final c = rep[k] as Map<String, dynamic>;
      await expectLater(
          rest(ReponseHttpMecef(c['http'] as int, c['corps'])).ouvrirFacture(_depuis(entree)),
          throwsA(isA<ErreurMecef>().having((e) => e.refus.code, 'code', c['attendu']['code']).having((e) => e.codeDgi, 'codeDgi', c['attendu']['codeDgi'])),
          reason: k);
    }
  });

  test('éléments de sécurité : complets ou refusés', () async {
    final rep = v['reponses'] as Map<String, dynamic>;
    final ok = rep['securite'] as Map<String, dynamic>;
    final e = await rest(ReponseHttpMecef(200, ok['corps'])).finaliser('u1');
    expect(e.codeMecefDgi, ok['attendu']['codeMecefDgi']);
    expect(e.qrCode, ok['attendu']['qrCode']);
    expect(e.nim, ok['attendu']['nim']);
    expect(e.compteursBruts, ok['attendu']['compteursBruts']);
    final inc = rep['securiteIncomplete'] as Map<String, dynamic>;
    await expectLater(rest(ReponseHttpMecef(200, inc['corps'])).finaliser('u1'), throwsA(isA<ErreurMecef>().having((x) => x.refus.code, 'code', mecefCodeReponse)));
  });

  test('statut et chemins appelés', () async {
    final s = (v['reponses'] as Map)['statut'] as Map<String, dynamic>;
    final st = await rest(ReponseHttpMecef(200, s['corps'])).statut();
    expect(st.actif, isTrue);
    expect(st.nim, s['attendu']['nim']);
    expect(st.demandesEnAttente, 2);
    for (final c in v['appels'] as List) {
      final j = <List<Object?>>[];
      final a = rest(ReponseHttpMecef(200, {...((v['reponses'] as Map)['securite'] as Map)['corps'] as Map, 'status': true}), journal: j);
      switch (c['op']) {
        case 'statut':
          await a.statut();
        case 'finaliser':
          await a.finaliser(c['uid'] as String);
        case 'annuler':
          await a.annuler(c['uid'] as String);
        case 'compteurs':
          await a.lireCompteurs();
      }
      expect([j.single[0], j.single[1]], [c['methode'], c['chemin']], reason: '${c['op']}');
    }
  });

  test('un avoir exige sa référence et passe par avoir()', () async {
    final a = rest(const ReponseHttpMecef(200, {'uid': 'x'}));
    final av = _depuis(entree, modif: {'type': 'FA', 'reference': 'uid-origine'});
    expect((await a.avoir(av)).uid, 'x');
    await expectLater(a.ouvrirFacture(av), throwsA(isA<ErreurMecef>()));
    await expectLater(a.avoir(_depuis(entree)), throwsA(isA<ErreurMecef>()));
  });

  test('simulé : tout est marqué simulation, cycle ouverture-finalisation-avoir', () async {
    final a = AdaptateurMecefSimule();
    expect(a.simulation, isTrue);
    final f = await a.ouvrirFacture(_depuis(entree));
    expect(f.uid, startsWith(mecefPrefixeSimulation));
    expect(f.simulation, isTrue);
    expect((await a.statut()).demandesEnAttente, 1);
    final av0 = _depuis(entree, modif: {'type': 'FA', 'reference': f.uid});
    await expectLater(a.avoir(av0), throwsA(isA<ErreurMecef>()), reason: 'origine non finalisée');
    final e = await a.finaliser(f.uid);
    expect(e.simulation, isTrue);
    expect(e.codeMecefDgi, startsWith(mecefPrefixeSimulation));
    expect(e.qrCode, startsWith(mecefPrefixeSimulation));
    await expectLater(a.finaliser(f.uid), throwsA(isA<ErreurMecef>()), reason: 'jamais deux fois');
    final av = await a.avoir(av0);
    await a.annuler(av.uid);
    expect((await a.lireCompteurs()).simulation, isTrue);
    expect((await a.lireCompteurs()).demandesEnAttente, 0);
  });
}
