import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sigh_domaine/sigh_domaine.dart' as d;
import 'package:sigh_poste/core/service_parametres.dart';
import 'package:sigh_poste/donnees/config_emecef_poste.dart';
import 'package:sigh_poste/donnees/emecef_poste.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/donnees/normalisation_mecef.dart';
import 'package:sigh_poste/modules/mecef/commun.dart';
import 'package:sigh_poste/sync/config_pair.dart';

/// Le circuit e-MECeF du poste : réglages, jeton chiffré / masqué / jamais journalisé, test de la configuration, création en deux temps, pièce immuable, ticket.
const jeton = 'eyJhbGciOiJIUzI1NiJ9.JETON-SECRET-A-NE-JAMAIS-VOIR.sig';
final auj = DateTime(2026, 12, 2, 10, 0);

Magasin magasin() => Magasin.depuisDossier(Magasin.collectionsDuJeu);

void configurer(Magasin m, {String groupe = 'A'}) {
  final s = serviceParametres(m, auteur: () => 'Administrateur');
  for (final e in {
    d.mecefCleMode: 'emecef',
    d.mecefCleEmecefIfu: '9999999999999',
    d.mecefCleEmecefAdresseApi: 'https://api.exemple.test',
    d.mecefCleEmecefGroupeTaxe: groupe,
  }.entries) {
    final r = s.regler(e.key, e.value, d.parametreDateIso(auj), motif: 'essai');
    expect(r.ok, isTrue, reason: '${e.key} ${r.refus}');
  }
}

Map<String, Object?> vente(Magasin m) => m.collection('factures').inserer({
      'numero': 'FN-TEST-1',
      'montantTTC': 10000,
      'montantPaye': 10000,
      'statutPaiement': 'soldee',
      'statutMecef': 'en_attente',
      'statut': 'actif',
      'modePaiement': 'especes',
      'lignes': [
        {'id': 'L1', 'designation': 'Consultation', 'quantite': 1, 'prixUnitaire': 10000, 'partAssureur': 0, 'partPatient': 10000, 'statutPaiement': 'paye'}
      ],
    }, prefixe: 'FAC').fiche;

http.Client dgi(List<String> trace, {bool confirmerEnEchec = false, int statutOuverture = 200}) => MockClient((req) async {
      trace.add('${req.method} ${req.url.path} auth=${req.headers['Authorization']}');
      if (req.method == 'POST') {
        if (statutOuverture != 200) return http.Response('', statutOuverture);
        return http.Response(jsonEncode({'uid': 'u-42', 'total': 10000}), 200);
      }
      if (confirmerEnEchec && trace.where((t) => t.startsWith('PUT')).length == 1) return http.Response(jsonEncode({'errorCode': '99', 'errorDesc': 'refus de test'}), 200);
      return http.Response(jsonEncode({'codeMECeFDGI': 'AAAA-BBBB-CCCC-DDDD', 'qrCode': 'F;9999999999999;AAAA', 'nim': 'TC01000001', 'dateTime': '2026-12-02T10:00:03', 'counters': '12/34 FV'}), 200);
    });

void main() {
  late Directory dos;
  setUp(() {
    dos = Directory.systemTemp.createTempSync('emecef_');
    EtatEmecefPoste.dossier = dos.path;
    ConfigPairPoste.cleLocale = List<int>.generate(32, (i) => i + 1);
  });
  tearDown(() {
    EtatEmecefPoste.dossier = null;
    ConfigPairPoste.cleLocale = null;
    dos.deleteSync(recursive: true);
  });

  group('le jeton : chiffré, masqué, jamais relu', () {
    test('rangé chiffré : le fichier ne porte pas le jeton en clair, l\'écran ne voit que « défini »', () {
      ConfigEmecefPoste.ecrireJeton(dos.path, jeton);
      final brut = File('${dos.path}/emecef.json').readAsStringSync();
      expect(brut, isNot(contains('JETON-SECRET')));
      expect(brut, isNot(contains(jeton)));
      final vue = ConfigEmecefPoste.lireBrut(dos.path);
      expect(vue['jetonDefini'], isTrue);
      expect(jsonEncode(vue), isNot(contains('JETON-SECRET')));
      expect(ConfigEmecefPoste.jeton(dos.path), jeton, reason: 'relu en mémoire pour la requête seulement');
    });

    test('un jeton vide ne change rien ; sans clé locale, refus nommé et RIEN n\'est écrit en clair', () {
      ConfigEmecefPoste.ecrireJeton(dos.path, jeton);
      ConfigEmecefPoste.ecrireJeton(dos.path, '  ');
      expect(ConfigEmecefPoste.jeton(dos.path), jeton);
      ConfigPairPoste.cleLocale = null;
      final autre = Directory.systemTemp.createTempSync('emecef2_');
      addTearDown(() => autre.deleteSync(recursive: true));
      expect(() => ConfigEmecefPoste.ecrireJeton(autre.path, jeton), throwsA(isA<FormatException>()));
      expect(File('${autre.path}/emecef.json').existsSync(), isFalse);
    });

    test('un fichier chiffré par une AUTRE clé est illisible : jamais deviné', () {
      ConfigEmecefPoste.ecrireJeton(dos.path, jeton);
      ConfigPairPoste.cleLocale = List<int>.filled(32, 9);
      expect(ConfigEmecefPoste.jeton(dos.path), '');
      expect(ConfigEmecefPoste.lireBrut(dos.path)['jetonIllisible'], isTrue);
    });
  });

  group('Tester la configuration', () {
    test('incomplète : refus nommé qui dit ce qui manque, aucun appel réseau', () async {
      final m = magasin();
      final trace = <String>[];
      final r = await testerEmecefDuPoste(m, auj, client: dgi(trace));
      expect(r.ok, isFalse);
      expect(r.refus!.code, d.mecefCodeConfigIncomplete);
      expect(trace, isEmpty);
    });

    test('complète : GET /api/info/status avec l\'en-tête Bearer ; le résultat retenu ne porte pas le jeton', () async {
      final m = magasin();
      configurer(m);
      ConfigEmecefPoste.ecrireJeton(dos.path, jeton);
      final trace = <String>[];
      final client = MockClient((req) async {
        trace.add('${req.method} ${req.url} ${req.headers['Authorization']}');
        return http.Response(jsonEncode({'status': true, 'ifu': '9999999999999', 'nim': 'TC01000001', 'tokenValid': '2027-01-01'}), 200);
      });
      final r = await testerEmecefDuPoste(m, auj, client: client);
      expect(r.ok, isTrue, reason: '${r.refus}');
      expect(trace.single, 'GET https://api.exemple.test/api/info/status Bearer $jeton');
      expect(File('${dos.path}/emecef.json').readAsStringSync(), isNot(contains('JETON-SECRET')));
      expect(ConfigEmecefPoste.lireBrut(dos.path)['testeOk'], isTrue);
    });

    test('jeton refusé (401) : refus nommé, sans jeton dans le message', () async {
      final m = magasin();
      configurer(m);
      ConfigEmecefPoste.ecrireJeton(dos.path, jeton);
      final r = await testerEmecefDuPoste(m, auj, client: MockClient((_) async => http.Response('', 401)));
      expect(r.refus!.code, d.mecefCodeJeton);
      expect('${r.refus!.motif}${r.refus!.geste}', isNot(contains('JETON-SECRET')));
    });
  });

  group('création en deux temps', () {
    test('POST /api/invoice puis PUT confirm : la pièce porte NIM, code, QR et compteurs RENDUS par la DGI, devient immuable, le journal ne porte jamais le jeton', () async {
      final m = magasin();
      configurer(m);
      ConfigEmecefPoste.ecrireJeton(dos.path, jeton);
      final f = vente(m);
      final trace = <String>[];
      final r = await transmettreEmecef(m, '${f['id']}', maintenant: auj, client: dgi(trace));
      expect(r.ok, isTrue, reason: '${r.refus}');
      expect(trace.map((t) => t.split(' auth')[0]), ['POST /api/invoice', 'PUT /api/invoice/u-42/confirm']);
      expect(trace.every((t) => t.endsWith('auth=Bearer $jeton')), isTrue);
      final p = m.collection('factures').parId(f['id'])!;
      expect([p['statutMecef'], p['nimMecef'], p['codeMecefDgi'], p['compteursMecef'], p['qrCode']], ['valide', 'TC01000001', 'AAAA-BBBB-CCCC-DDDD', '12/34 FV', 'F;9999999999999;AAAA']);
      // Immuable : une facture normalisée ne se retransmet jamais.
      final encore = await transmettreEmecef(m, '${f['id']}', maintenant: auj, client: dgi(trace));
      expect(encore.refus!.code, 'DEJA_NORMALISEE');
      // Aucune trace du jeton : ni dans le magasin, ni dans l'audit, ni dans le fichier.
      expect(jsonEncode(m.collection('factures').toutes), isNot(contains('JETON-SECRET')));
      expect(jsonEncode(m.collection('audit').toutes), isNot(contains('JETON-SECRET')));
      // Le ticket 80 mm reprend le bloc fiscal de la confirmation, QR compris.
      final t = entreeTicketDeFacture(p, operateur: 'Caissier');
      final lignes = d.lignesTicketCaisse(t).map((l) => l.gauche).toList();
      expect(lignes, containsAllInOrder(['F;9999999999999;AAAA', 'MECeF NIM : TC01000001', 'MECeF Compteurs : 12/34 FV', 'CODE MECeF/DGI', 'AAAA-BBBB-CCCC-DDDD']));
    });

    test('échec à la confirmation : « en attente » / « rejetée » avec le motif ; la retransmission REPREND à la confirmation (aucune seconde ouverture)', () async {
      final m = magasin();
      configurer(m);
      ConfigEmecefPoste.ecrireJeton(dos.path, jeton);
      final f = vente(m);
      final trace = <String>[];
      final client = dgi(trace, confirmerEnEchec: true);
      final r1 = await transmettreEmecef(m, '${f['id']}', maintenant: auj, client: client);
      expect(r1.refus!.code, d.mecefCodeRefusDgi);
      var p = m.collection('factures').parId(f['id'])!;
      expect(p['statutMecef'], 'rejete');
      expect('${p['motifRefusMecef']}', contains('refus de test'));
      expect(p['numeroMecef'], isNull, reason: 'aucun numéro fabriqué');
      final r2 = await transmettreEmecef(m, '${f['id']}', maintenant: auj, client: client);
      expect(r2.ok, isTrue, reason: '${r2.refus}');
      expect(trace.where((t) => t.startsWith('POST')).length, 1, reason: 'la demande ouverte n\'est pas rouverte');
      p = m.collection('factures').parId(f['id'])!;
      expect(p['statutMecef'], 'valide');
    });

    test('API injoignable ou jeton refusé : la vente reste en attente, motif écrit sans le jeton', () async {
      final m = magasin();
      configurer(m);
      ConfigEmecefPoste.ecrireJeton(dos.path, jeton);
      final f = vente(m);
      final r = await transmettreEmecef(m, '${f['id']}', maintenant: auj, client: MockClient((_) async => throw Exception('hors ligne avec Bearer $jeton')));
      expect(r.refus!.code, d.mecefCodeJoignable);
      final p = m.collection('factures').parId(f['id'])!;
      expect(p['statutMecef'], 'en_attente');
      expect(jsonEncode(p), isNot(contains('JETON-SECRET')));
      expect(jsonEncode(m.collection('audit').toutes), isNot(contains('JETON-SECRET')));
    });

    test('configuration incomplète : la vente reste en attente, le refus dit ce qui manque', () async {
      final m = magasin();
      serviceParametres(m, auteur: () => 'Administrateur').regler(d.mecefCleMode, 'emecef', d.parametreDateIso(auj), motif: 'essai');
      final f = vente(m);
      final n = normaliserVente(m, '${f['id']}', maintenant: auj);
      expect(n.code, d.mecefCodeConfigIncomplete);
      expect(m.collection('factures').parId(f['id'])!['statutMecef'], 'en_attente');
    });

    test('FACTURE SIMPLE : jamais transmise, jamais normalisée', () async {
      final m = magasin();
      configurer(m);
      ConfigEmecefPoste.ecrireJeton(dos.path, jeton);
      final f = m.collection('factures').inserer({...vente(m), 'id': null, 'numero': 'FS-1', 'factureSimple': true, 'statutMecef': 'sans_objet'}, prefixe: 'FAC').fiche;
      final trace = <String>[];
      expect((await transmettreEmecef(m, '${f['id']}', maintenant: auj, client: dgi(trace))).ignore, isTrue);
      expect(normaliserVente(m, '${f['id']}', maintenant: auj).ignore, isTrue);
      expect(trace, isEmpty);
      expect(m.collection('factures').parId(f['id'])!['statutMecef'], 'sans_objet');
    });
  });

  test('aucune fuite : aucun code du poste n\'écrit le jeton dans un journal (print, debugPrint, journaliser)', () {
    for (final f in [File('lib/donnees/emecef_poste.dart'), File('lib/donnees/config_emecef_poste.dart')]) {
      final src = f.readAsStringSync();
      expect(RegExp(r'(print|debugPrint|log)\([^)]*jeton', caseSensitive: false).hasMatch(src), isFalse, reason: f.path);
    }
  });
}
