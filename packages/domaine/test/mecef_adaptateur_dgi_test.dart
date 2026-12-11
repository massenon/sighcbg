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

/// La GRAINE du référentiel e-MCF : une donnée livrée (jeu de la clinique), jamais une constante du code.
const _graine = '../../apps/poste/assets/donnees/jeu/referentielsEmcf.json';

List<Map<String, Object?>> _fichesGraine() => [for (final f in jsonDecode(File(_graine).readAsStringSync()) as List) Map<String, Object?>.from(f as Map)];

void main() {
  final v = jsonDecode(File('test/vecteurs/mecef_emcf_swagger.json').readAsStringSync()) as Map<String, dynamic>;
  final ref = ReferentielEmcf.enVigueur(_fichesGraine(), '2026-11-24')!;
  final entree = (v['demande'] as Map)['entree'] as Map<String, dynamic>;

  AdaptateurMecefEmcfRest rest(ReponseHttpMecef r, {List<List<Object?>>? journal}) => AdaptateurMecefEmcfRest(
      actif: true,
      referentiel: ref,
      transport: (m, c, b) async {
        journal?.add([m, c, b]);
        return r;
      });

  test('le corps de POST /api/invoice suit la spécification', () {
    expect(jsonDecode(jsonEncode(_depuis(entree).toJson())), (v['demande'] as Map)['corps']);
  });

  test('refus locaux nommés', () {
    for (final c in v['refusLocaux'] as List) {
      final refus = _depuis(entree, modif: Map<String, dynamic>.from(c['modif'] as Map)).refusLocalSelon(ref);
      expect(refus?.code, c['code'], reason: '${c['modif']}');
    }
    expect(_depuis(entree).refusLocalSelon(ref), isNull);
  });

  group('référentiel e-MCF en base (rien en dur)', () {
    test('la graine est une donnée datée, « à valider », qui porte les quatre énumérations', () {
      final f = _fichesGraine().single;
      expect(f['source'], contains('API e-MCF de la DGI'));
      expect(f['source'], contains('à valider'));
      expect(f['aValider'], isTrue);
      expect(ref.codesTypesFacture, isNotEmpty);
      expect(ref.codesGroupesTaxe, isNotEmpty);
      expect(ref.codesGroupesAib, isNotEmpty);
      expect(ref.codesModesPaiement, isNotEmpty);
      expect(ref.estAvoir('FA'), isTrue);
      expect(ref.estAvoir('FV'), isFalse);
    });

    test('la version en vigueur est choisie à la date ; une fiche archivée ou illisible est ignorée ; aucune version : null', () {
      final f1 = _fichesGraine().single;
      final f2 = {...f1, 'id': 'EMCF02', 'dateEffet': '2027-01-01', 'modesPaiement': [{'code': 'ESPECES'}]};
      final archive = {...f1, 'id': 'EMCF03', 'dateEffet': '2026-12-01', 'statut': 'archive'};
      final illisible = {'id': 'X', 'dateEffet': '2026-12-02', 'typesFacture': <Object>[]};
      final fiches = [f1, f2, archive, illisible];
      expect(ReferentielEmcf.enVigueur(fiches, '2026-12-15')!.id, 'EMCF01');
      expect(ReferentielEmcf.enVigueur(fiches, '2027-01-01')!.codesModesPaiement, ['ESPECES']);
      expect(ReferentielEmcf.enVigueur(fiches, '2026-01-01'), isNull, reason: 'pas de repli sur une constante');
      expect(ReferentielEmcf.enVigueur(const [], '2026-12-15'), isNull);
    });

    test('une valeur hors référentiel est refusée, nommée, et le référentiel injecté décide', () async {
      for (final c in {
        'type': mecefCodeTypeInconnu,
        'groupeAib': mecefCodeGroupeAibInconnu,
        'groupeTaxe0': mecefCodeGroupeTaxeInconnu,
      }.entries) {
        expect(_depuis(entree, modif: {c.key: 'ZZ'}).refusLocalSelon(ref)?.code, c.value);
      }
      expect(_depuis(entree, modif: {'paiements': [{'mode': 'TROC', 'montant': 1}]}).refusLocalSelon(ref)?.code, mecefCodeModeInconnu);
      expect(mecefCodeTypeInconnu, 'TYPE_FACTURE_INCONNU');
      expect(mecefCodeGroupeTaxeInconnu, 'GROUPE_TAXE_INCONNU');
      expect(mecefCodeModeInconnu, 'MODE_PAIEMENT_INCONNU');
      // un référentiel réduit : ESPECES seul, la demande d'origine paie en ESPECES, un autre mode est refusé
      final reduit = ReferentielEmcf(
          dateEffet: '2026-11-24',
          typesFacture: ref.typesFacture,
          groupesTaxe: ref.groupesTaxe,
          groupesAib: ref.groupesAib,
          modesPaiement: const [EntreeEmcf('ESPECES')]);
      expect(_depuis(entree).refusLocalSelon(reduit), isNull);
      expect(_depuis(entree, modif: {'paiements': [{'mode': 'VIREMENT', 'montant': 1}]}).refusLocalSelon(reduit)?.code, mecefCodeModeInconnu);
      await expectLater(AdaptateurMecefSimule(referentiel: reduit).ouvrirFacture(_depuis(entree, modif: {'type': 'XX'})),
          throwsA(isA<ErreurMecef>().having((e) => e.refus.code, 'code', mecefCodeTypeInconnu)));
    });

    test('mise à jour depuis l\u2019API : taxGroups, invoiceTypes, paymentTypes (formes tolérées, libellés et avoirs conservés)', () {
      final r = ReferentielEmcf.depuisReponsesApi(
          taxGroups: {'a': 0, 'b': 18, 'c': 0, 'aibA': 1, 'aibB': 5},
          invoiceTypes: ['FV', 'FA', 'ZZ'],
          paymentTypes: [
            {'type': 'ESPECES', 'description': 'Espèces'},
            {'type': 'NOUVEAU'},
          ],
          dateEffet: '2027-02-01',
          base: ref)!;
      expect(r.codesGroupesTaxe, ['A', 'B', 'C']);
      expect(r.codesGroupesAib, ['A', 'B']);
      expect(r.codesTypesFacture, ['FV', 'FA', 'ZZ']);
      expect(r.estAvoir('FA'), isTrue, reason: 'l\u2019indicateur « avoir » connu est conservé');
      expect(r.estAvoir('ZZ'), isFalse);
      expect(r.codesModesPaiement, ['ESPECES', 'NOUVEAU']);
      expect(r.dateEffet, '2027-02-01');
      expect(r.aValider, isTrue);
      expect(r.source, contains('API e-MCF de la DGI'));
      expect(ReferentielEmcf.depuisFiche(r.toFiche(id: 'EMCF02'))!.codesGroupesTaxe, ['A', 'B', 'C'], reason: 'aller-retour de la fiche');
      expect(ReferentielEmcf.depuisReponsesApi(taxGroups: <String, Object>{}, invoiceTypes: ['FV'], paymentTypes: ['ESPECES'], dateEffet: '2027-02-01'), isNull);
      expect(ReferentielEmcf.depuisReponsesApi(taxGroups: {'a': 0}, invoiceTypes: 'x', paymentTypes: ['ESPECES'], dateEffet: '2027-02-01'), isNull);
    });

    test('lireReferentiel : désactivé = refus nommé sans appel ; actif = les trois points d\u2019accès, illisible = refus', () async {
      var appels = 0;
      final off = AdaptateurMecefEmcfRest(referentiel: ref, transport: (m, c, b) async {
        appels++;
        return const ReponseHttpMecef(200, {});
      });
      await expectLater(off.lireReferentiel(dateEffet: '2027-02-01'), throwsA(isA<ErreurMecef>().having((e) => e.refus.code, 'code', mecefCodeDesactive)));
      expect(appels, 0);

      final chemins = <String>[];
      final on = AdaptateurMecefEmcfRest(
          actif: true,
          referentiel: ref,
          transport: (m, c, b) async {
            chemins.add('$m $c');
            return switch (c) {
              '/api/info/taxGroups' => const ReponseHttpMecef(200, {'a': 0, 'b': 18, 'aibA': 1}),
              '/api/info/invoiceTypes' => const ReponseHttpMecef(200, ['FV', 'FA']),
              _ => const ReponseHttpMecef(200, ['ESPECES']),
            };
          });
      final r = await on.lireReferentiel(dateEffet: '2027-02-01');
      expect(chemins, ['GET /api/info/taxGroups', 'GET /api/info/invoiceTypes', 'GET /api/info/paymentTypes']);
      expect(r.codesTypesFacture, ['FV', 'FA']);
      expect(r.codesGroupesAib, ['A']);

      final vide = AdaptateurMecefEmcfRest(actif: true, referentiel: ref, transport: (m, c, b) async => const ReponseHttpMecef(200, <String, Object>{}));
      await expectLater(vide.lireReferentiel(dateEffet: '2027-02-01'), throwsA(isA<ErreurMecef>().having((e) => e.refus.code, 'code', mecefCodeReponse)));
    });
  });

  test('désactivé par défaut : refus nommé, aucun appel au transport', () async {
    var appels = 0;
    final a = AdaptateurMecefEmcfRest(referentiel: ref, transport: (m, c, b) async {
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
    // La référence est un code MECeF/DGI (24 caractères sans tirets, spécification v1.0 p. 9 ; tranché le 10/12/2026) : valeur fictive.
    final av = _depuis(entree, modif: {'type': 'FA', 'reference': 'ABCD-EFGH-IJKL-MNOP-QRST-UVWX'});
    expect((await a.avoir(av)).uid, 'x');
    await expectLater(a.ouvrirFacture(av), throwsA(isA<ErreurMecef>()));
    await expectLater(a.avoir(_depuis(entree)), throwsA(isA<ErreurMecef>()));
  });

  test('simulé : tout est marqué simulation, cycle ouverture-finalisation-avoir', () async {
    final a = AdaptateurMecefSimule(referentiel: ref);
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
