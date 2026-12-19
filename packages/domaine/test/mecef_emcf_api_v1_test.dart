import 'dart:convert';
import 'dart:io';

import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

/// L'API e-MCF telle que la DOCUMENTE la DGI (spécification v1.0 du 15/01/2021, OpenAPI v1.0) : corps de la demande, contrôle des totaux avant confirmation, éléments de
/// sécurité, référence d'un avoir, statut et informations, erreurs de l'annexe, expiration d'une demande ouverte, test de connexion. Vecteurs : `mecef_emcf_api_v1.json`
/// (forme des exemples de la DGI, données fictives).
ReferentielEmcf _ref() => const ReferentielEmcf(
      dateEffet: '2030-01-01',
      typesFacture: [EntreeEmcf('FV'), EntreeEmcf('FA', avoir: true)],
      groupesTaxe: [EntreeEmcf('A'), EntreeEmcf('B')],
      groupesAib: [EntreeEmcf('A'), EntreeEmcf('B')],
      modesPaiement: [EntreeEmcf('ESPECES'), EntreeEmcf('AUTRE')],
    );

DemandeFacture _demande(Map<String, dynamic> e, {String? type, String? reference}) => DemandeFacture(
      ifuEmetteur: e['ifu'] as String,
      type: type ?? e['type'] as String,
      lignes: [
        for (final l in e['lignes'] as List) LigneFacture(nom: l['nom'] as String, prix: l['prix'] as int, quantite: (l['quantite'] as num).toDouble(), groupeTaxe: l['groupeTaxe'] as String)
      ],
      paiements: [for (final p in e['paiements'] as List) PaiementFacture(p['mode'] as String, p['montant'] as int)],
      operateur: e['operateur'] as String,
      reference: reference,
    );

const _config = ConfigEmecef(ifu: '0000000000017', adresseApi: 'https://emcf.exemple.test', groupeTaxe: 'A', jeton: 'eyJ.JETON-FICTIF.sig');

void main() {
  final v = jsonDecode(File('test/vecteurs/mecef_emcf_api_v1.json').readAsStringSync()) as Map<String, dynamic>;
  final entree = (v['demande'] as Map)['entree'] as Map<String, dynamic>;

  AdaptateurMecefEmcfRest rest(List<String> trace, ReponseHttpMecef Function(String m, String c, Object? b) repondre) => AdaptateurMecefEmcfRest(
      referentiel: _ref(),
      actif: true,
      transport: (m, c, b) async {
        trace.add('$m $c');
        return repondre(m, c, b);
      });

  test('POST /api/invoice : le corps suit InvoiceRequestDataDto ; « client » facultatif est omis quand il est vide', () async {
    Object? corps;
    final a = rest([], (m, c, b) {
      corps = b;
      return const ReponseHttpMecef(200, {'uid': 'u-fictif', 'total': 4000});
    });
    await a.ouvrirFacture(_demande(entree));
    expect(jsonDecode(jsonEncode(corps)), (v['demande'] as Map)['corps']);
  });

  test('contrôle des totaux rendus avant la confirmation (API p. 5)', () {
    for (final c in (v['controleTotaux'] as Map)['cas'] as List) {
      final j = Map<String, Object?>.from(c['reponse'] as Map);
      final ouverte = FactureOuverte(
          uid: '${j['uid']}',
          total: (j['total'] as num?)?.toInt() ?? 0,
          simulation: false,
          totalRendu: j['total'] is num,
          totauxBruts: {for (final e in j.entries) if (e.value is num && e.key != 'total') e.key: (e.value as num).toInt()});
      expect(mecefControlerTotaux(_demande(entree), ouverte)?.code, c['refus'], reason: '${c['nom']}');
    }
  });

  test('PUT /api/invoice/{uid}/confirm : les éléments de sécurité rendus sont repris tels quels ; la référence d’avoir en est tirée', () async {
    final s = v['securite'] as Map<String, dynamic>;
    final trace = <String>[];
    final a = rest(trace, (m, c, b) => ReponseHttpMecef(200, s['corps']));
    final e = await a.finaliser('00000000-0000-0000-0000-00000000f1c7');
    expect(trace, ['PUT /api/invoice/00000000-0000-0000-0000-00000000f1c7/confirm']);
    final att = s['attendu'] as Map;
    expect([e.codeMecefDgi, e.nim, e.compteursBruts, e.dateHeure], [att['codeMecefDgi'], att['nim'], att['compteursBruts'], att['dateHeure']]);
    expect(e.qrCode, (s['corps'] as Map)['qrCode']);
    expect(mecefReferenceAvoirEmcf(e.codeMecefDgi), s['referenceAvoir']);
  });

  test('PUT /api/invoice/{uid}/cancel : la réponse d’une annulation porte un code et un QR VIDES (API p. 14) : acceptée, jamais une facture normalisée', () async {
    final trace = <String>[];
    final a = rest(trace, (m, c, b) => const ReponseHttpMecef(200, {'dateTime': '01/01/2030 10:00:05', 'qrCode': '', 'codeMECeFDGI': '', 'counters': '', 'nim': 'XX00000017'}));
    final e = await a.annuler('u-fictif');
    expect(trace, ['PUT /api/invoice/u-fictif/cancel']);
    expect([e.codeMecefDgi, e.qrCode], ['', '']);
    final perdue = rest([], (m, c, b) => const ReponseHttpMecef(200, {'errorCode': '20', 'errorDesc': 'La facture n\'existe pas ou elle est déjà finalisée / annulée'}));
    await expectLater(perdue.annuler('u-fictif'), throwsA(isA<ErreurMecef>().having((e) => mecefErreurEmcf(e.codeDgi)?.demandePerdue, 'demandePerdue', isTrue)));
  });

  test('référence d’un avoir : 24 caractères du code MECeF/DGI (API p. 9) ; l’avoir REST l’envoie sans tirets', () async {
    for (final c in (v['referencesAvoir'] as Map)['cas'] as List) {
      expect(mecefReferenceAvoirEmcf(c['code']), c['reference'], reason: '${c['code']}');
    }
    Object? corps;
    final a = rest([], (m, c, b) {
      corps = b;
      return const ReponseHttpMecef(200, {'uid': 'u-avoir', 'total': 4000});
    });
    await a.avoir(_demande(entree, type: 'FA', reference: 'ABCD-EFGH-IJKL-MNOP-QRST-UVWX'));
    expect((corps as Map)['reference'], 'ABCDEFGHIJKLMNOPQRSTUVWX');
  });

  test('GET /api/info/status : NIM (« nim » ou « nime »), état de l’e-MCF, validité du jeton, demandes en attente', () async {
    for (final c in (v['statut'] as Map)['cas'] as List) {
      final s = await rest([], (m, ch, b) => ReponseHttpMecef(200, c['corps'])).statut();
      final att = c['attendu'] as Map;
      expect(s.actif, att['actif']);
      expect(s.nim, att['nim']);
      expect(s.etatEmcf, att['etatEmcf']);
      if (att.containsKey('jetonValideJusqu')) expect(s.jetonValideJusqu, att['jetonValideJusqu']);
      if (att.containsKey('demandesEnAttente')) expect(s.demandesEnAttente, att['demandesEnAttente']);
    }
  });

  test('informations : taxGroups, invoiceTypes, paymentTypes lus tels que rendus (aucun taux dans le code)', () async {
    final i = v['informations'] as Map<String, dynamic>;
    final trace = <String>[];
    final a = rest(trace, (m, c, b) => ReponseHttpMecef(200, switch (c) {
          '/api/info/taxGroups' => i['taxGroups'],
          '/api/info/invoiceTypes' => i['invoiceTypes'],
          _ => i['paymentTypes'],
        }));
    final r = await a.lireInformations();
    expect(trace, ['GET /api/info/taxGroups', 'GET /api/info/invoiceTypes', 'GET /api/info/paymentTypes']);
    final att = i['attendu'] as Map;
    expect(r.groupes, att['groupes']);
    expect(r.groupesAib, att['groupesAib']);
    expect(r.typesFacture, att['typesFacture']);
    expect(r.typesPaiement, att['typesPaiement']);
    expect(InformationsEmcf.lire(taxGroups: const {}, invoiceTypes: i['invoiceTypes'], paymentTypes: i['paymentTypes']), isNull, reason: 'rien n’est deviné');
  });

  test('erreurs de l’annexe (API p. 24) : refus nommé MECEF_REFUS_DGI, conduite documentée ; un code non listé n’est pas interprété', () async {
    for (final c in (v['erreurs'] as Map)['cas'] as List) {
      final e = mecefErreurEmcf(c['code']);
      if (c['documente'] == false) {
        expect(e, isNull);
        continue;
      }
      expect([e!.reessayable, e.demandePerdue], [c['reessayable'], c['demandePerdue']], reason: '${c['code']}');
    }
    final a = rest([], (m, c, b) => const ReponseHttpMecef(200, {'uid': null, 'errorCode': '1', 'errorDesc': null}));
    await expectLater(
        a.ouvrirFacture(_demande(entree)),
        throwsA(isA<ErreurMecef>()
            .having((e) => e.refus.code, 'code', mecefCodeRefusDgi)
            .having((e) => e.codeDgi, 'codeDgi', '1')
            .having((e) => e.refus.motif, 'motif', contains('maximum de factures en attente'))));
  });

  test('une demande ouverte par une autre caisse ne se confirme pas ici ; seul le jeton manquant se nomme à part', () {
    final a = v['autrePoste'] as Map<String, dynamic>;
    for (final c in a['cas'] as List) {
      expect(mecefDemandeOuverteDUnAutrePoste(Map<String, Object?>.from(c['fiche'] as Map), a['poste'] as String), c['autre'], reason: '${c['fiche']}');
    }
    const sansJeton = ConfigEmecef(ifu: '0000000000017', adresseApi: 'https://emcf.exemple.test', groupeTaxe: 'A');
    expect(sansJeton.refus!.code, mecefCodeJetonPosteAbsent);
    expect(sansJeton.refus!.geste, contains('Saisir le jeton à la mère'));
    expect(const ConfigEmecef().refus!.code, mecefCodeConfigIncomplete, reason: 'plusieurs manques : la configuration est dite incomplète');
    final champs = mecefChampsApresConfirmation(
        const ElementsSecurite(codeMecefDgi: 'C', qrCode: 'Q', nim: 'XX00000017', dateHeure: 'D', compteursBruts: '1/1 FV', simulation: false),
        uid: 'u', maintenantIso: '2030-01-01T10:00:00', poste: 'POSTE-B', posteLibelle: 'Caisse B');
    expect([champs['posteMecef'], champs['posteMecefLibelle'], champs['nimMecef']], ['POSTE-B', 'Caisse B', 'XX00000017']);
  });

  test('un seul jeton pour la clinique : lu de la configuration `secretsEmecef` ; IFU de 14 chiffres refusé ; référence d’avoir stricte ; originalPrice lu décimal, envoyé entier ; file pleine', () async {
    expect(cfbConfigurationMereVague2, contains(mecefColSecrets), reason: 'diffusé par la mère (famille R), jamais vers un téléphone');
    expect(mecefJetonClinique([
      {'id': mecefIdJetonClinique, 'statut': 'actif', 'jeton': ' eyJ.FICTIF.sig '}
    ]), 'eyJ.FICTIF.sig');
    expect(mecefJetonClinique([
      {'id': mecefIdJetonClinique, 'statut': 'archive', 'jeton': 'x'}
    ]), '');
    expect(mecefJetonClinique(const []), '');
    // IFU : 13 chiffres selon la définition (API p. 9) ; 14 chiffres (exemples p. 8 et 10) refusés, nommés.
    expect(mecefIfuValide('00000000000170'), isFalse);
    expect(const ConfigEmecef(ifu: '00000000000170', adresseApi: 'https://emcf.exemple.test', groupeTaxe: 'A', jeton: 'j').refus!.motif, contains('IFU illisible'));
    // Référence d'avoir : 24 caractères sans tirets ; toute autre forme est refusée AVANT l'envoi.
    final trace = <String>[];
    final a = rest(trace, (m, c, b) => const ReponseHttpMecef(200, {'uid': 'u', 'total': 4000}));
    await expectLater(a.avoir(_demande(entree, type: 'FA', reference: 'TE01000123-433')),
        throwsA(isA<ErreurMecef>().having((e) => e.refus.code, 'code', mecefCodeReferenceAvoirInvalide)));
    expect(trace, isEmpty);
    // originalPrice : décimal accepté en lecture, entier envoyé.
    final lue = LigneFacture.depuisJson({'name': 'Article', 'price': 1500, 'quantity': 2, 'taxGroup': 'B', 'originalPrice': 3000.0, 'priceModification': 'Remise 50%'});
    expect([lue.prixOrigine, lue.modificationPrix], [3000, 'Remise 50%']);
    expect(lue.toJson()['originalPrice'], isA<int>());
    expect(LigneFacture.depuisJson({'name': 'A', 'price': 10, 'quantity': 1.5, 'taxGroup': 'A', 'originalPrice': 12.6}).prixOrigine, 13);
    // File des demandes en attente pleine (erreur 1, e-MCF commun à plusieurs caisses) : la pièce reste en attente.
    expect(mecefErreurEmcf('1')!.fileSaturee, isTrue);
    expect(mecefErreurEmcf('99')!.fileSaturee, isFalse);
  });

  test('expiration d’une demande ouverte (API p. 5, délai réglable)', () {
    for (final c in (v['expiration'] as Map)['cas'] as List) {
      expect(mecefDemandeOuverteExpiree(ouverteLe: c['ouverteLe'], maintenant: DateTime.parse(c['maintenant'] as String), delaiSecondes: c['delai'] as int), c['expiree'],
          reason: '${c['ouverteLe']} → ${c['maintenant']}');
    }
  });

  test('tester la connexion : statut puis informations, aucune facture envoyée ; e-MCF inactif et API indisponible se nomment ; jamais le jeton', () async {
    final i = v['informations'] as Map<String, dynamic>;
    final statut = ((v['statut'] as Map)['cas'] as List).first['corps'] as Map;
    final trace = <String>[];
    ReponseHttpMecef info(String c, Map st) => ReponseHttpMecef(200, switch (c) {
          '/api/info/status' => st,
          '/api/info/taxGroups' => i['taxGroups'],
          '/api/info/invoiceTypes' => i['invoiceTypes'],
          _ => i['paymentTypes'],
        });
    final r = await mecefTesterConnexion(_config, rest(trace, (m, c, b) => info(c, statut)));
    expect(r.ok, isTrue, reason: '${r.refus}');
    expect(trace.every((t) => t.startsWith('GET /api/info/')), isTrue, reason: 'aucun POST ni PUT : aucune facture');
    expect(r.compteRendu, allOf(contains('XX00000017'), contains('Actif'), contains('aucune facture envoyée'), contains('B 10 %')));
    expect(r.compteRendu, isNot(contains('JETON-FICTIF')));
    final inactif = {...statut, 'emcfList': [{'nim': 'XX00000017', 'status': 'Désactivé'}]};
    expect((await mecefTesterConnexion(_config, rest([], (m, c, b) => info(c, inactif)))).refus!.code, mecefCodeEmcfInactif);
    expect((await mecefTesterConnexion(_config, rest([], (m, c, b) => info(c, {...statut, 'status': false})))).refus!.code, mecefCodeApiIndisponible);
    final sansInfos = await mecefTesterConnexion(_config, rest([], (m, c, b) => c == '/api/info/status' ? ReponseHttpMecef(200, statut) : const ReponseHttpMecef(404, null)));
    expect(sansInfos.refus!.code, mecefCodeReponse);
  });
}
