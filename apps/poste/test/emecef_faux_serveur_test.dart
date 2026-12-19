import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart' as d;
import 'package:sigh_poste/core/service_parametres.dart';
import 'package:sigh_poste/donnees/config_emecef_poste.dart';
import 'package:sigh_poste/donnees/emecef_poste.dart';
import 'package:sigh_poste/donnees/journal_fiscal_poste.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/donnees/normalisation_mecef.dart';
import 'package:sigh_poste/sync/config_pair.dart';

/// L'INTÉGRATION e-MECeF DU POSTE CONTRE UN FAUX SERVEUR LOCAL (10/12/2026) : un vrai serveur HTTP sur 127.0.0.1 qui reproduit les réponses de la « Spécification de l'API pour
/// l'e-MCF » v1.0 de la DGI (chemins, méthodes, en-tête Bearer, corps JSON, erreurs de l'annexe, expiration). AUCUNE requête ne part vers le service réel : l'adresse en
/// service est celle du faux serveur, le jeton et l'IFU sont fictifs. Couvre : test de connexion, cycle complet (ouverture, confirmation, code et QR), annulation, erreur,
/// dépassement du délai de réponse, demande expirée, et la commande « Normaliser » d'une facture pro-forma.
const jeton = 'eyJhbGciOiJIUzI1NiJ9.JETON-FICTIF-DU-FAUX-SERVEUR.sig';
const ifu = '0000000000017';
const nim = 'XX00000017';
final auj = DateTime(2030, 1, 1, 10, 0);

/// Le faux e-MCF : il retient les requêtes reçues ; [erreurOuverture] fait répondre une erreur de l'annexe à l'ouverture ; [totauxFaux] rend des totaux qui ne sont pas ceux
/// de la demande ; [retard] retarde chaque réponse ; [perdreDemandes] fait oublier les demandes ouvertes (comme une expiration côté DGI : erreur « 20 » à la confirmation).
class FauxEmcf {
  late HttpServer _serveur;
  final requetes = <String>[];
  final corps = <Map<String, Object?>>[];
  final _ouvertes = <String, Map<String, Object?>>{};
  var _suite = 0;
  var _compteur = 0;
  String? erreurOuverture;
  bool totauxFaux = false;
  bool perdreDemandes = false;
  Duration retard = Duration.zero;

  String get adresse => 'http://127.0.0.1:${_serveur.port}/sygmef-emcf';

  /// Les demandes en attente sur cet e-MCF (commun à toutes les caisses).
  int get enAttente => _ouvertes.length;

  /// Simule [n] demandes laissées ouvertes par d'autres caisses sur le même e-MCF.
  void occuper(int n) {
    for (var i = 0; i < n; i++) {
      _ouvertes['autre-caisse-$i'] = {'ifu': ifu, 'type': 'FV'};
    }
  }

  /// Ces demandes ont été confirmées ou ont expiré.
  void liberer() => _ouvertes.removeWhere((k, _) => k.startsWith('autre-caisse-'));

  Future<void> demarrer() async {
    _serveur = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _serveur.listen(_traiter);
  }

  Future<void> arreter() => _serveur.close(force: true);

  Future<void> _repondre(HttpRequest r, int statut, Object? j) async {
    if (retard > Duration.zero) await Future<void>.delayed(retard);
    try {
      r.response
        ..statusCode = statut
        ..headers.contentType = ContentType.json
        ..write(j == null ? '' : jsonEncode(j));
      await r.response.close();
    } catch (_) {
      // Le client a abandonné (délai dépassé) : rien à faire.
    }
  }

  Future<void> _traiter(HttpRequest r) async {
    final chemin = r.uri.path.replaceFirst('/sygmef-emcf', '');
    requetes.add('${r.method} $chemin');
    final texte = await utf8.decoder.bind(r).join();
    // [API p. 3] : un jeton absent ou faux rend 401.
    if (r.headers.value('authorization') != 'Bearer $jeton') return _repondre(r, 401, null);
    final etat = {'status': true, 'version': '1.0', 'ifu': ifu, 'nim': nim, 'tokenValid': '2030-12-31T00:00:00+01:00', 'serverDateTime': '2030-01-01T10:00:00+01:00'};
    switch ((r.method, chemin)) {
      case ('GET', '/api/info/status'):
        return _repondre(r, 200, {
          ...etat,
          'emcfList': [
            {'nim': nim, 'status': 'Actif', 'shopName': 'POINT DE VENTE FICTIF', 'address1': null, 'address2': null, 'address3': null, 'contact1': null, 'contact2': null, 'contact3': null}
          ]
        });
      case ('GET', '/api/info/taxGroups'):
        return _repondre(r, 200, {'a': 0, 'b': 18, 'c': 0, 'd': 18, 'e': 0, 'f': 0, 'aibA': 1, 'aibB': 5});
      case ('GET', '/api/info/invoiceTypes'):
        return _repondre(r, 200, [
          {'type': 'FV', 'description': 'Facture de vente'},
          {'type': 'FA', 'description': 'Facture d\'avoir'},
          {'type': 'EV', 'description': 'Facture de vente à l\'exportation'},
          {'type': 'EA', 'description': 'Facture d\'avoir à l\'exportation'},
        ]);
      case ('GET', '/api/info/paymentTypes'):
        return _repondre(r, 200, [
          for (final t in ['ESPECES', 'CHEQUES', 'MOBILEMONEY', 'CARTEBANCAIRE', 'VIREMENT', 'CREDIT', 'AUTRE']) {'type': t, 'description': t}
        ]);
      case ('GET', '/api/invoice'):
        return _repondre(r, 200, {
          ...etat,
          'pendingRequestsCount': _ouvertes.length,
          'pendingRequestsList': [for (final u in _ouvertes.keys) {'date': '2030-01-01T10:00:00+01:00', 'uid': u}],
        });
      case ('POST', '/api/invoice'):
        // [API p. 3] : un POST sans corps rend 400.
        if (texte.trim().isEmpty) return _repondre(r, 400, null);
        final j = (jsonDecode(texte) as Map).cast<String, Object?>();
        corps.add(j);
        if (erreurOuverture != null) {
          return _repondre(r, 200, {'uid': null, 'errorCode': erreurOuverture, 'errorDesc': d.mecefErreurEmcf(erreurOuverture)?.description});
        }
        // [API p. 5] : au plus 10 demandes en attente (erreur « 1 »).
        if (_ouvertes.length >= d.mecefMaximumDemandesEnAttenteDocumente) {
          return _repondre(r, 200, {'uid': null, 'errorCode': '1', 'errorDesc': 'Le nombre maximum de factures en attente est dépassé'});
        }
        final parGroupe = <String, num>{};
        for (final i in (j['items'] as List).cast<Map>()) {
          final g = '${i['taxGroup']}'.toLowerCase();
          parGroupe[g] = (parGroupe[g] ?? 0) + (i['price'] as num) * (i['quantity'] as num);
        }
        final total = parGroupe.values.fold<num>(0, (a, b) => a + b).round() + (totauxFaux ? 100 : 0);
        final uid = '00000000-0000-0000-0000-${(++_suite).toString().padLeft(12, '0')}';
        _ouvertes[uid] = j;
        return _repondre(r, 200, {
          'uid': uid,
          'ta': 0, 'tb': 18, 'tc': 0, 'td': 18,
          for (final g in ['a', 'b', 'c', 'd', 'e', 'f']) 'ta$g': (parGroupe[g] ?? 0).round() + (totauxFaux && g == 'a' ? 100 : 0),
          'hab': 0, 'had': 0, 'vab': 0, 'vad': 0,
          'aib': 0, 'ts': 0, 'total': total,
        });
    }
    final m = RegExp(r'^/api/invoice/([^/]+)(?:/(confirm|cancel))?$').firstMatch(chemin);
    if (m == null) return _repondre(r, 404, null);
    final uid = m.group(1)!;
    if (perdreDemandes) _ouvertes.clear();
    final demande = _ouvertes[uid];
    if (demande == null) {
      return _repondre(r, 200, {'errorCode': '20', 'errorDesc': 'La facture n\'existe pas ou elle est déjà finalisée / annulée'});
    }
    if (r.method == 'GET' && m.group(2) == null) return _repondre(r, 200, demande);
    if (r.method != 'PUT') return _repondre(r, 405, null);
    _ouvertes.remove(uid);
    if (m.group(2) == 'cancel') {
      // [API p. 14] : une facture annulée ne porte ni QR ni code MECeF/DGI.
      return _repondre(r, 200, {'dateTime': '01/01/2030 10:00:05', 'qrCode': '', 'codeMECeFDGI': '', 'counters': '', 'nim': nim});
    }
    _compteur++;
    final code = 'TEST${_compteur.toString().padLeft(20, '0')}';
    return _repondre(r, 200, {
      'dateTime': '01/01/2030 10:00:05',
      'qrCode': 'F;$nim;$code;${demande['ifu']};20300101100005',
      'codeMECeFDGI': [for (var i = 0; i < 24; i += 4) code.substring(i, i + 4)].join('-'),
      'counters': '$_compteur/$_compteur ${demande['type']}',
      'nim': nim,
    });
  }
}

Magasin magasin() => Magasin.depuisDossier(Magasin.collectionsDuJeu);

void configurer(Magasin m, String adresse, {int? delaiReponse}) {
  final s = serviceParametres(m, auteur: () => 'Administrateur');
  for (final e in {
    d.mecefCleMode: 'emecef',
    d.mecefCleEmecefIfu: ifu,
    d.mecefCleEmecefAdresseApi: adresse,
    d.mecefCleEmecefGroupeTaxe: 'A',
    if (delaiReponse != null) d.mecefCleEmecefDelaiReponse: delaiReponse,
  }.entries) {
    final r = s.regler(e.key, e.value, d.parametreDateIso(auj), motif: 'essai contre le faux serveur');
    expect(r.ok, isTrue, reason: '${e.key} ${r.refus}');
  }
}

Map<String, Object?> vente(Magasin m, {String numero = 'FN-ESSAI-1'}) => m.collection('factures').inserer({
      'numero': numero,
      'date': '2030-01-01',
      'montantTTC': 10000,
      'montantPaye': 10000,
      'statutPaiement': 'soldee',
      'statutMecef': 'en_attente',
      'statut': 'actif',
      'modePaiement': 'especes',
      'lignes': [
        {'id': 'L1', 'designation': 'Consultation', 'quantite': 1, 'prixUnitaire': 10000, 'montant': 10000, 'partAssureur': 0, 'partPatient': 10000, 'statutPaiement': 'paye'}
      ],
    }, prefixe: 'FAC').fiche;

void main() {
  late Directory dos;
  late FauxEmcf dgi;
  setUp(() async {
    dos = Directory.systemTemp.createTempSync('emecef_faux_');
    EtatEmecefPoste.dossier = dos.path;
    ConfigPairPoste.cleLocale = List<int>.generate(32, (i) => i + 7);
    ConfigEmecefPoste.ecrireJeton(dos.path, jeton);
    dgi = FauxEmcf();
    await dgi.demarrer();
  });
  tearDown(() async {
    await dgi.arreter();
    EtatEmecefPoste.dossier = null;
    ConfigPairPoste.cleLocale = null;
    dos.deleteSync(recursive: true);
  });

  test('l’adresse d’essai semée est celle de la spécification (p. 6), « à valider » ; l’adresse en service reste vide', () {
    final def = d.definitionDeParametre('mecef.emecef.adresseApiEssai')!;
    expect(def.defaut, 'https://developper.impots.bj/sygmef-emcf');
    expect(def.source, contains('à valider'));
    expect(d.definitionDeParametre('mecef.emecef.adresseApiProduction')!.defaut, 'https://sygmef.impots.bj/emcf');
    expect(d.definitionDeParametre(d.mecefCleEmecefAdresseApi)!.defaut, '', reason: 'rien n’est transmis tant qu’un environnement n’est pas activé');
    expect(d.definitionDeParametre(d.mecefCleEmecefDelaiConfirmation)!.defaut, 120);
  });

  test('Tester la connexion : statut puis informations, en-tête Bearer, message clair ; aucune facture envoyée', () async {
    final m = magasin();
    configurer(m, dgi.adresse);
    final r = await testerConnexionEmecefDuPoste(m, auj);
    expect(r.ok, isTrue, reason: '${r.refus}');
    expect(dgi.requetes, ['GET /api/info/status', 'GET /api/info/taxGroups', 'GET /api/info/invoiceTypes', 'GET /api/info/paymentTypes']);
    expect(r.compteRendu, allOf(contains(nim), contains('Actif'), contains('B 18 %'), contains('aucune facture envoyée')));
    expect(r.compteRendu, isNot(contains('JETON-FICTIF')));
    expect(ConfigEmecefPoste.lireBrut(dos.path)['testeOk'], isTrue);
    // Mauvais jeton : échec nommé, sans le jeton dans le message.
    ConfigEmecefPoste.ecrireJeton(dos.path, 'eyJ.AUTRE-JETON-FICTIF.sig');
    final e = await testerConnexionEmecefDuPoste(m, auj);
    expect(e.refus!.code, d.mecefCodeJeton);
    expect('${e.refus!.motif}${e.refus!.geste}', isNot(contains('AUTRE-JETON')));
    expect(dgi.corps, isEmpty);
  });

  test('cycle complet : POST /api/invoice, contrôle des totaux, PUT confirm ; la pièce porte le code MECeF/DGI, le QR, le NIM et les compteurs rendus', () async {
    final m = magasin()..utilisateur = 'Caissier';
    configurer(m, dgi.adresse);
    final f = vente(m);
    final r = await transmettreEmecef(m, '${f['id']}', maintenant: auj);
    expect(r.ok, isTrue, reason: '${r.refus}');
    expect(dgi.requetes, ['POST /api/invoice', 'PUT /api/invoice/00000000-0000-0000-0000-000000000001/confirm']);
    final envoye = dgi.corps.single;
    expect(envoye['ifu'], ifu);
    expect(envoye['type'], 'FV');
    expect((envoye['operator'] as Map)['name'], 'Caissier');
    expect(envoye.containsKey('aib'), isFalse, reason: 'jamais d’AIB pour un patient');
    expect(envoye.containsKey('client'), isFalse, reason: 'client facultatif, omis');
    final p = m.collection('factures').parId(f['id'])!;
    expect(p['statutMecef'], 'valide');
    expect(p['codeMecefDgi'], 'TEST-0000-0000-0000-0000-0001');
    expect('${p['codeMecefDgi']}'.length, 29);
    expect(p['qrCode'], 'F;$nim;TEST00000000000000000001;$ifu;20300101100005');
    expect(p['nimMecef'], nim);
    expect(p['compteursMecef'], '1/1 FV');
    expect(p['heureMecef'], '01/01/2030 10:00:05');
    expect(jsonEncode(p), isNot(contains('JETON-FICTIF')));
  });

  test('annulation : des totaux rendus faux font ANNULER la demande (PUT cancel), jamais la confirmer ; la pièce reste pro-forma', () async {
    final m = magasin();
    configurer(m, dgi.adresse);
    dgi.totauxFaux = true;
    final f = vente(m);
    final r = await transmettreEmecef(m, '${f['id']}', maintenant: auj);
    expect(r.refus!.code, d.mecefCodeTotauxDivergents);
    expect(dgi.requetes, ['POST /api/invoice', 'PUT /api/invoice/00000000-0000-0000-0000-000000000001/cancel']);
    final p = m.collection('factures').parId(f['id'])!;
    expect(p['statutMecef'], 'rejete');
    expect(p['numeroMecef'], isNull);
    expect(p['etapeMecef'], 'annulee');
    // Corrigé chez la DGI : la retransmission ouvre une NOUVELLE demande et la confirme.
    dgi.totauxFaux = false;
    expect((await transmettreEmecef(m, '${f['id']}', maintenant: auj)).ok, isTrue);
    expect(dgi.requetes.where((x) => x.startsWith('POST')), hasLength(2));
  });

  test('erreur de l’annexe à l’ouverture (9 : groupe de taxation non valide) : refus nommé MECEF_REFUS_DGI, motif de la DGI, rien de confirmé', () async {
    final m = magasin();
    configurer(m, dgi.adresse);
    dgi.erreurOuverture = '9';
    final f = vente(m);
    final r = await transmettreEmecef(m, '${f['id']}', maintenant: auj);
    expect(r.refus!.code, d.mecefCodeRefusDgi);
    expect(r.refus!.motif, contains('groupe de taxation'));
    expect(dgi.requetes, ['POST /api/invoice']);
    final p = m.collection('factures').parId(f['id'])!;
    expect(p['statutMecef'], 'rejete');
    expect(p['numeroMecef'], isNull);
  });

  test('dépassement du délai de réponse : la vente reste en attente (MECEF_NON_JOIGNABLE), le motif le dit', () async {
    final m = magasin();
    configurer(m, dgi.adresse, delaiReponse: 1);
    dgi.retard = const Duration(seconds: 3);
    final f = vente(m);
    final r = await transmettreEmecef(m, '${f['id']}', maintenant: auj);
    expect(r.refus!.code, d.mecefCodeJoignable);
    expect(r.refus!.motif, contains('délai de réponse dépassé'));
    final p = m.collection('factures').parId(f['id'])!;
    expect(p['statutMecef'], 'en_attente');
    expect(p['numeroMecef'], isNull);
  });

  test('demande expirée : après le délai réglé, la reprise OUVRE une nouvelle demande ; une demande perdue (erreur 20) aussi', () async {
    final m = magasin();
    configurer(m, dgi.adresse);
    final f = vente(m);
    // Une demande ouverte à 10:00 puis restée sans confirmation (coupure) : à 10:05, elle a expiré (graine : 120 s).
    m.collection('factures').mettreAJour(f['id'], {'uidMecef': 'uid-ancien', 'etapeMecef': 'ouverte', 'ouverteLeMecef': auj.toIso8601String()});
    final r = await transmettreEmecef(m, '${f['id']}', maintenant: auj.add(const Duration(minutes: 5)));
    expect(r.ok, isTrue, reason: '${r.refus}');
    expect(dgi.requetes.first, 'POST /api/invoice', reason: 'jamais de confirmation de l’uid expiré');
    expect(dgi.requetes.any((x) => x.contains('uid-ancien')), isFalse);
    // Erreur « 20 » à la confirmation (la DGI ne connaît plus la demande) : la pièce le retient, la reprise rouvre.
    final g = vente(m, numero: 'FN-ESSAI-2');
    dgi.perdreDemandes = true;
    final r1 = await transmettreEmecef(m, '${g['id']}', maintenant: auj);
    expect(r1.refus!.code, d.mecefCodeRefusDgi);
    expect(m.collection('factures').parId(g['id'])!['etapeMecef'], 'perdue');
    dgi.perdreDemandes = false;
    expect((await transmettreEmecef(m, '${g['id']}', maintenant: auj)).ok, isTrue);
  });

  test('un seul jeton pour la clinique : saisi à la mère dans la configuration `secretsEmecef` (sans journal), il sert à la transmission ; jamais dans l’audit ni le journal fiscal', () async {
    final m = magasin()..utilisateur = 'Administrateur';
    configurer(m, dgi.adresse);
    ConfigEmecefPoste.effacerJeton(dos.path); // aucun jeton local : seul le jeton commun compte
    expect(jetonCliniqueRecu(m), isFalse);
    expect(ecrireJetonClinique(m, jeton, maintenant: auj), isNull);
    expect(jetonCliniqueRecu(m), isTrue);
    expect(d.cfbConfigurationMereVague2, contains(d.mecefColSecrets), reason: 'diffusé par le canal de configuration de la mère, jamais vers un téléphone');
    final f = vente(m);
    expect((await transmettreEmecef(m, '${f['id']}', maintenant: auj)).ok, isTrue);
    expect(dgi.requetes, ['POST /api/invoice', 'PUT /api/invoice/00000000-0000-0000-0000-000000000001/confirm'], reason: 'le faux serveur exige « Bearer <jeton> »');
    expect(jsonEncode(m.collection('audit').toutes), isNot(contains('JETON-FICTIF')));
    expect(m.collection('audit').toutes.any((a) => a['action'] == 'Jeton e-MECeF de la clinique saisi'), isTrue, reason: 'RG-12 : le geste est tracé, jamais la valeur');
    expect(jsonEncode(journalFiscal(m).toutes), isNot(contains('JETON-FICTIF')));
    expect(jsonEncode(m.collection('factures').toutes), isNot(contains('JETON-FICTIF')));
    // Retiré à la mère : plus de transmission, la pièce suivante reste pro-forma avec le refus nommé.
    ecrireJetonClinique(m, '', maintenant: auj);
    final g = vente(m, numero: 'FN-ESSAI-2');
    final r = await transmettreEmecef(m, '${g['id']}', maintenant: auj);
    expect(r.refus!.code, d.mecefCodeJetonPosteAbsent);
    expect(r.refus!.geste, contains('Saisir le jeton à la mère'));
    expect(dgi.requetes, hasLength(2), reason: 'aucune requête sans jeton');
    expect(m.collection('factures').parId(g['id'])!['statutMecef'], 'en_attente');
  });

  test('une demande ouverte par une AUTRE caisse (même e-MCF) n’est jamais confirmée ici : refus nommé avant son expiration, nouvelle demande après ; même numéro, poste et NIM écrits', () async {
    final m = magasin()..etiquettePoste = 'Caisse 2';
    configurer(m, dgi.adresse);
    final f = vente(m, numero: 'FN-ESSAI-7');
    m.collection('factures').mettreAJour(f['id'], {'uidMecef': 'uid-caisse-1', 'etapeMecef': 'ouverte', 'ouverteLeMecef': auj.toIso8601String(), 'posteDemandeMecef': 'POSTE-CAISSE-1'});
    final avant = await transmettreEmecef(m, '${f['id']}', maintenant: auj.add(const Duration(seconds: 30)));
    expect(avant.refus!.code, d.mecefCodeDemandeAutrePosteEnCours);
    expect(dgi.requetes, isEmpty, reason: 'ni confirmation de l’uid de l’autre caisse, ni seconde demande');
    final r = await transmettreEmecef(m, '${f['id']}', maintenant: auj.add(const Duration(minutes: 3)));
    expect(r.ok, isTrue, reason: '${r.refus}');
    expect(dgi.requetes, ['POST /api/invoice', 'PUT /api/invoice/00000000-0000-0000-0000-000000000001/confirm']);
    final p = m.collection('factures').parId(f['id'])!;
    expect(p['numero'], 'FN-ESSAI-7', reason: 'la numérotation de la pièce ne change pas');
    expect(p['posteMecef'], m.poste);
    expect(p['posteMecefLibelle'], 'Caisse 2');
    expect(p['nimMecef'], nim);
    expect(p['compteursMecef'], '1/1 FV', reason: 'les compteurs sont ceux du service, rendus à la confirmation');
    expect((await transmettreEmecef(m, '${f['id']}', maintenant: auj)).refus!.code, 'DEJA_NORMALISEE');
    expect(dgi.requetes, hasLength(2), reason: 'aucun second compteur consommé');
  });

  test('plusieurs caisses sur le même e-MCF : file des 10 demandes pleine (erreur 1) — la pièce reste en attente, puis se normalise à la reprise', () async {
    final m = magasin();
    configurer(m, dgi.adresse);
    dgi.occuper(d.mecefMaximumDemandesEnAttenteDocumente);
    final f = vente(m);
    final r = await transmettreEmecef(m, '${f['id']}', maintenant: auj);
    expect(r.refus!.code, d.mecefCodeRefusDgi);
    expect(r.refus!.motif, contains('maximum de factures en attente'));
    expect(m.collection('factures').parId(f['id'])!['statutMecef'], 'en_attente', reason: 'file pleine : en attente, pas rejetée');
    dgi.liberer();
    expect((await transmettreEmecef(m, '${f['id']}', maintenant: auj)).ok, isTrue);
    // Le cycle de chaque caisse confirme aussitôt : 12 ventes de suite n'occupent jamais la file.
    for (var i = 0; i < 12; i++) {
      expect((await transmettreEmecef(m, '${vente(m, numero: 'FN-SUITE-$i')['id']}', maintenant: auj)).ok, isTrue);
    }
    expect(dgi.enAttente, 0);
  });

  test('« Normaliser » une facture pro-forma : la commande part au faux e-MCF et la pièce devient la facture normalisée, sous le même numéro', () async {
    final m = magasin()..utilisateur = 'Caissier';
    configurer(m, dgi.adresse);
    final f = vente(m, numero: 'FN-ESSAI-9');
    final r = normaliserFactureProForma(m, '${f['id']}', role: 'admin', gestes: d.DroitsGestes(fiches: const []), maintenant: auj);
    expect(r.code, 'MECEF_TRANSMISSION_EN_COURS', reason: '${r.code} ${r.motif}');
    // La transmission est asynchrone : on attend la confirmation du faux serveur.
    for (var i = 0; i < 100 && m.collection('factures').parId(f['id'])!['statutMecef'] != 'valide'; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    final p = m.collection('factures').parId(f['id'])!;
    expect(p['statutMecef'], 'valide', reason: '${p['codeRetour']} ${p['motifRefusMecef']}');
    expect(p['numero'], 'FN-ESSAI-9');
    expect('${p['codeMecefDgi']}', isNotEmpty);
    expect('${p['qrCode']}', startsWith('F;$nim;'));
    expect(dgi.requetes, ['POST /api/invoice', 'PUT /api/invoice/00000000-0000-0000-0000-000000000001/confirm']);
    expect(m.collection('audit').toutes.any((a) => a['action'] == 'Normaliser une facture pro-forma'), isTrue, reason: 'RG-12');
  });
}
