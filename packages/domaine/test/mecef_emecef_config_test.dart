import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

const jeton = 'eyJhbGciOiJIUzI1NiJ9.SECRET-PAYLOAD.signature-xyz';
const complete = ConfigEmecef(ifu: '9999999999999', adresseApi: 'https://api.exemple.test', groupeTaxe: 'A', jeton: jeton);

ReferentielEmcf referentiel() => const ReferentielEmcf(
      dateEffet: '2026-11-24',
      typesFacture: [EntreeEmcf('FV'), EntreeEmcf('FA', avoir: true)],
      groupesTaxe: [EntreeEmcf('A')],
      groupesAib: [EntreeEmcf('A')],
      modesPaiement: [EntreeEmcf('ESPECES'), EntreeEmcf('AUTRE')],
    );

void main() {
  test('IFU : 13 chiffres exactement ; adresse : https (ou http local), sans identifiant ni requête', () {
    expect(mecefIfuValide('9999999999999'), isTrue);
    expect(mecefIfuValide('999999994821'), isFalse);
    expect(mecefIfuValide('99999999482AB'), isFalse);
    expect(mecefAdresseApiValide('https://api.exemple.test'), isTrue);
    expect(mecefAdresseApiValide('http://localhost:8080'), isTrue);
    expect(mecefAdresseApiValide('http://api.exemple.test'), isFalse);
    expect(mecefAdresseApiValide('https://u:p@api.exemple.test'), isFalse);
    expect(mecefAdresseApiValide('https://api.exemple.test/?token=$jeton'), isFalse);
    expect(mecefAdresseApiValide(''), isFalse);
  });

  test('le jeton est masqué : ni le masque ni le texte de la configuration ne le portent', () {
    expect(masqueJeton(jeton), isNot(contains('eyJ')));
    expect(masqueJeton(''), 'non défini');
    expect(complete.toString(), isNot(contains('SECRET')));
    expect(complete.toString(), isNot(contains(jeton)));
  });

  test('epurerJeton retire le jeton et tout en-tête Bearer d\'un texte', () {
    expect(epurerJeton('Erreur avec $jeton dans le message', jeton), isNot(contains('SECRET')));
    expect(epurerJeton('Authorization: Bearer abc.def.ghi refusé', null), isNot(contains('abc.def.ghi')));
  });

  test('configuration incomplète : refus nommé qui dit ce qui manque, sans rien supposer', () {
    final r = const ConfigEmecef().refus!;
    expect(r.code, mecefCodeConfigIncomplete);
    for (final m in ['IFU', 'adresse', 'jeton', 'groupe de taxe']) {
      expect(r.motif, contains(m));
    }
    expect(complete.complete, isTrue);
    expect(complete.refus, isNull);
  });

  test('Tester la configuration : incomplète, aucun appel ; complète, GET /api/info/status ; erreur du transport épurée du jeton', () async {
    var appels = 0;
    final ok = AdaptateurMecefEmcfRest(
        referentiel: referentiel(),
        actif: true,
        transport: (m, c, b) async {
          appels++;
          expect(m, 'GET');
          expect(c, '/api/info/status');
          return const ReponseHttpMecef(200, {'status': true, 'ifu': '9999999999999', 'nim': 'TC01', 'tokenValid': '2027-01-01'});
        });
    expect((await mecefTesterConfiguration(const ConfigEmecef(), ok)).refus!.code, mecefCodeConfigIncomplete);
    expect(appels, 0);
    final r = await mecefTesterConfiguration(complete, ok);
    expect(r.ok, isTrue);
    expect(r.statut!.nim, 'TC01');
    final fuite = AdaptateurMecefEmcfRest(referentiel: referentiel(), actif: true, transport: (m, c, b) async => throw Exception('connexion refusée avec Bearer $jeton'));
    final e = await mecefTesterConfiguration(complete, fuite);
    expect(e.refus!.code, mecefCodeJoignable);
    expect('${e.refus!.motif}${e.refus!.geste}', isNot(contains('SECRET')));
    final autre = AdaptateurMecefEmcfRest(referentiel: referentiel(), actif: true, transport: (m, c, b) async => const ReponseHttpMecef(200, {'status': true, 'ifu': '1111111111111'}));
    expect((await mecefTesterConfiguration(complete, autre)).refus!.code, mecefCodeIfuInvalide);
    final refuse = AdaptateurMecefEmcfRest(referentiel: referentiel(), actif: true, transport: (m, c, b) async => const ReponseHttpMecef(401, null));
    expect((await mecefTesterConfiguration(complete, refuse)).refus!.code, mecefCodeJeton);
  });

  test('deux temps : POST /api/invoice puis PUT confirm ; la confirmation écrit NIM, code, QR et compteurs RENDUS PAR LA DGI sur la pièce, rien d\'inventé', () async {
    final trace = <String>[];
    final a = AdaptateurMecefEmcfRest(
        referentiel: referentiel(),
        actif: true,
        transport: (m, c, b) async {
          trace.add('$m $c');
          if (m == 'POST') return const ReponseHttpMecef(200, {'uid': 'u-1', 'total': 5000});
          return const ReponseHttpMecef(200, {'codeMECeFDGI': 'AAAA-BBBB-CCCC', 'qrCode': 'F;9999999999999;AAAA', 'nim': 'TC01000001', 'dateTime': '2026-12-02T10:00:00', 'counters': '12/34 FV'});
        });
    final ouverte = await a.ouvrirFacture(const DemandeFacture(
        ifuEmetteur: '9999999999999', type: 'FV', lignes: [LigneFacture(nom: 'Consultation', prix: 5000, quantite: 1, groupeTaxe: 'A')], paiements: [PaiementFacture('ESPECES', 5000)], operateur: 'Caissier'));
    final e = await a.finaliser(ouverte.uid);
    expect(trace, ['POST /api/invoice', 'PUT /api/invoice/u-1/confirm']);
    final champs = mecefChampsApresConfirmation(e, uid: ouverte.uid, maintenantIso: '2026-12-02T10:00:05');
    expect(champs['nimMecef'], 'TC01000001');
    expect(champs['codeMecefDgi'], 'AAAA-BBBB-CCCC');
    expect(champs['compteursMecef'], '12/34 FV');
    expect(champs['statutMecef'], 'valide');
    final fiche = <String, Object?>{'numero': 'F1', 'montantTTC': 5000, ...champs};
    final bloc = mecefBlocTicketDeFiche(fiche)!;
    expect((bloc.nim, bloc.code, bloc.compteurs), ('TC01000001', 'AAAA-BBBB-CCCC', '12/34 FV'));
    expect(porteBlocFiscal(fiche), isTrue);
    expect(mecefBlocTicketDeFiche({'statutMecef': 'en_attente'}), isNull);
  });

  test('mode de paiement e-MCF : le code du référentiel, sinon AUTRE', () {
    final codes = referentiel().codesModesPaiement;
    expect(mecefModePaiementEmcf('especes', codes), 'ESPECES');
    expect(mecefModePaiementEmcf('espece', codes), 'ESPECES');
    expect(mecefModePaiementEmcf('troc', codes), 'AUTRE');
  });
}
