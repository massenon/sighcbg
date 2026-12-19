import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sigh_domaine/sigh_domaine.dart' as d;
import 'package:sigh_poste/core/service_parametres.dart';
import 'package:sigh_poste/donnees/config_emecef_poste.dart';
import 'package:sigh_poste/donnees/emecef_poste.dart';
import 'package:sigh_poste/donnees/journal_fiscal_poste.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/donnees/normalisation_mecef.dart';
import 'package:sigh_poste/sync/config_pair.dart';

/// LA FACTURE ENTIÈRE EST NORMALISÉE (Direction, 06/12/2026) au poste : la demande e-MCF (lignes et groupes de taxe, paiements patient + créance de l'assureur), la double
/// assurance (la n°2 porte le code de la n°1), l'avoir réellement transmis (FA, référence = code de la FV) et le journal fiscal inaltérable. Valeurs d'ESSAI (aucun code réel).
const jeton = 'eyJhbGciOiJIUzI1NiJ9.JETON-SECRET-A-NE-JAMAIS-VOIR.sig';
final auj = DateTime(2026, 12, 6, 10, 0, 7);

Magasin magasin() => Magasin.depuisDossier(Magasin.collectionsDuJeu);

void configurer(Magasin m, {String groupe = 'A', String parCategorie = ''}) {
  final s = serviceParametres(m, auteur: () => 'Administrateur');
  for (final e in {
    d.mecefCleMode: 'emecef',
    d.mecefCleEmecefIfu: '9999999999999',
    d.mecefCleEmecefAdresseApi: 'https://api.exemple.test',
    d.mecefCleEmecefGroupeTaxe: groupe,
    if (parCategorie.isNotEmpty) d.mecefCleEmecefGroupesTaxeParCategorie: parCategorie,
  }.entries) {
    final r = s.regler(e.key, e.value, d.parametreDateIso(auj), motif: 'essai');
    expect(r.ok, isTrue, reason: '${e.key} ${r.refus}');
  }
  ConfigEmecefPoste.ecrireJeton(EtatEmecefPoste.dossier!, jeton);
}

Map<String, Object?> piece(Magasin m, Map<String, Object?> f) => m.collection('factures').inserer({'statut': 'actif', 'statutMecef': 'en_attente', 'modePaiement': 'especes', ...f}, prefixe: 'FAC').fiche;

/// La facture d'un assuré à 80 % : 10 000 dont 8 000 à la charge de l'assureur, deux lignes de catégories différentes.
Map<String, Object?> assuree(Magasin m, {String numero = 'FN-ESSAI-1'}) => piece(m, {
      'numero': numero,
      'montantTTC': 10000,
      'partAssurance': 8000,
      'partPatient': 2000,
      'montantPaye': 2000,
      'statutPaiement': 'soldee',
      'lignes': [
        {'id': 'L1', 'categorie': 'analyse', 'designation': 'Analyse', 'quantite': 1, 'prixUnitaire': 6000, 'montant': 6000, 'partAssureur': 4800, 'partPatient': 1200, 'statutPaiement': 'paye'},
        {'id': 'L2', 'categorie': 'consultation', 'designation': 'Consultation', 'quantite': 2, 'prixUnitaire': 2000, 'montant': 4000, 'partAssureur': 3200, 'partPatient': 800, 'statutPaiement': 'paye'},
      ],
    });

/// Le code MECeF/DGI d'essai n° [n], à la forme de la spécification (29 caractères, six groupes de quatre ; la référence d'un avoir en retire les tirets : 24 caractères).
String codeEssai(int n) => 'ESSA-I000-0000-0000-0000-${n.toString().padLeft(4, '0')}';

/// La DGI d'essai : retient les corps reçus ; chaque confirmation rend un code distinct. [nim] : le NIM rendu ; [refuser] : la confirmation refuse (errorCode).
http.Client dgi(List<Map<String, Object?>> corps, {String Function()? nim, bool Function()? refuser}) {
  var n = 0;
  return MockClient((req) async {
    if (req.method == 'POST') {
      corps.add((jsonDecode(req.body) as Map).cast<String, Object?>());
      // Le total que la DGI calcule (somme prix × quantité) : le poste le CONTRÔLE avant de confirmer (spécification de l'API v1.0, p. 5).
      final total = [for (final i in corps.last['items'] as List) (i['price'] as num) * (i['quantity'] as num)].fold<num>(0, (a, b) => a + b).round();
      return http.Response(jsonEncode({'uid': 'u-${corps.length}', 'total': total}), 200);
    }
    if (refuser?.call() ?? false) return http.Response(jsonEncode({'errorCode': '99', 'errorDesc': 'refus de test'}), 200);
    n++;
    return http.Response(jsonEncode({'codeMECeFDGI': codeEssai(n), 'qrCode': 'QR-ESSAI-$n', 'nim': nim?.call() ?? 'NIM-ESSAI-1', 'dateTime': '2026-12-06T10:00:09', 'counters': 'brut-$n'}), 200);
  });
}

List<Map<String, Object?>> journal(Magasin m) => journalFiscal(m).toutes.reversed.toList();

void main() {
  late Directory dos;
  setUp(() {
    dos = Directory.systemTemp.createTempSync('emecef_fe_');
    EtatEmecefPoste.dossier = dos.path;
    ConfigPairPoste.cleLocale = List<int>.generate(32, (i) => i + 1);
  });
  tearDown(() {
    EtatEmecefPoste.dossier = null;
    ConfigPairPoste.cleLocale = null;
    dos.deleteSync(recursive: true);
  });

  test('facture d’un assuré : la base est le total ; lignes avec LEUR groupe de taxe ; paiements patient + créance de l’assureur', () async {
    final m = magasin()..utilisateur = 'Caissier';
    configurer(m, parCategorie: 'analyse=B');
    final f = assuree(m);
    final corps = <Map<String, Object?>>[];
    final r = await transmettreEmecef(m, '${f['id']}', maintenant: auj, client: dgi(corps));
    expect(r.ok, isTrue, reason: '${r.refus}');
    final c = corps.single;
    expect(c['type'], 'FV');
    final items = (c['items'] as List).cast<Map>();
    expect([for (final i in items) '${i['name']}|${i['price']}|${i['quantity']}|${i['taxGroup']}'], ['Analyse|6000|1.0|B', 'Consultation|2000|2.0|A']);
    expect(c['payment'], [
      {'name': 'ESPECES', 'amount': 2000},
      {'name': 'CREDIT', 'amount': 8000},
    ]);
    final apres = m.collection('factures').parId(f['id'])!;
    expect(apres['statutMecef'], 'valide');
    expect(apres['baseMecef'], 10000);
    expect(apres['codeMecefDgi'], codeEssai(1));
    // Le groupe ENVOYÉ est figé sur chaque ligne (le ticket lit `ligne['groupeTaxe']`).
    expect([for (final l in (apres['lignes'] as List)) (l as Map)['groupeTaxe']], ['B', 'A']);
  });

  test('facture 100 % à la charge de l’assureur : normalisée sans encaissement, un seul paiement en créance', () async {
    final m = magasin()..utilisateur = 'Caissier';
    configurer(m);
    final f = piece(m, {
      'numero': 'FN-ESSAI-2', 'montantTTC': 4000, 'partAssurance': 4000, 'partPatient': 0, 'montantPaye': 0, 'statutPaiement': 'soldee',
      'lignes': [
        {'id': 'L1', 'categorie': 'analyse', 'designation': 'Analyse', 'quantite': 1, 'prixUnitaire': 4000, 'montant': 4000, 'partAssureur': 4000, 'partPatient': 0}
      ],
    });
    final corps = <Map<String, Object?>>[];
    final r = await transmettreEmecef(m, '${f['id']}', maintenant: auj, client: dgi(corps));
    expect(r.ok, isTrue, reason: '${r.refus}');
    expect(corps.single['payment'], [
      {'name': 'CREDIT', 'amount': 4000}
    ]);
    expect(m.collection('factures').parId(f['id'])!['baseMecef'], 4000);
  });

  test('FACTURE À CRÉDIT PATIENT (Direction, 06/12/2026) : normalisée dès l’émission sur le total ; la part non encaissée part en CREDIT ; un encaissement ultérieur ne la renormalise pas', () async {
    final m = magasin()..utilisateur = 'Caissier';
    configurer(m);
    final f = piece(m, {
      'numero': 'FN-ESSAI-3', 'montantTTC': 5000, 'partAssurance': 0, 'partPatient': 5000, 'montantPaye': 1500, 'reliquat': 3500, 'statutPaiement': 'partielle', 'modePaiement': 'especes',
      'lignes': [
        {'id': 'L1', 'categorie': 'analyse', 'designation': 'Analyse', 'quantite': 1, 'prixUnitaire': 5000, 'montant': 5000, 'partAssureur': 0, 'partPatient': 5000}
      ],
    });
    final corps = <Map<String, Object?>>[];
    final r = await transmettreEmecef(m, '${f['id']}', maintenant: auj, client: dgi(corps));
    expect(r.ok, isTrue, reason: '${r.refus}');
    expect(corps.single['payment'], [
      {'name': 'ESPECES', 'amount': 1500},
      {'name': 'CREDIT', 'amount': 3500},
    ]);
    final apres = m.collection('factures').parId(f['id'])!;
    expect([apres['statutMecef'], apres['baseMecef']], ['valide', 5000]);
    // Le solde encaissé plus tard ne touche pas l'état fiscal.
    final e = d.encaisser(apres, montant: 3500, mode: 'especes', utilisateur: 'Caissier', aujourdhui: '2026-12-08', maintenant: '2026-12-08T10:00:00');
    expect(e.facture['statutMecef'], 'valide');
    expect(e.facture['numeroMecef'], apres['numeroMecef']);
  });

  test('part du personnel : hors base ; la ligne part pour son montant net de cette part', () {
    final m = magasin();
    configurer(m);
    final config = configEmecefDuPoste(m, auj);
    final ref = d.ReferentielEmcf.enVigueur(m.collection('referentielsEmcf').actives, d.parametreDateIso(auj))!;
    final fac = <String, Object?>{
      'numero': 'FN-ESSAI-3', 'montantTTC': 8000, 'montantPaye': 2000, 'modePaiement': 'especes',
      'lignes': [
        {'designation': 'Soin', 'quantite': 2, 'prixUnitaire': 3000, 'montant': 6000, 'partPersonnel': 6000},
        {'designation': 'Carnet', 'quantite': 1, 'prixUnitaire': 2000, 'montant': 2000},
      ],
    };
    final prep = d.preparerNormalisation(fac, facturePatient: true);
    expect(prep.montants!.base, 2000);
    final dem = demandeEmecefDeFacture(fac, prep.montants!, config, ref, 'Caissier');
    expect([for (final l in dem.lignes) '${l.nom}|${l.prix}|${l.quantite}'], ['Carnet|2000|1.0']);
    expect([for (final p in dem.paiements) p.toJson()], [
      {'name': 'ESPECES', 'amount': 2000}
    ]);
  });

  test('double assurance : la n°1 est normalisée sur le brut, la n°2 n’est jamais transmise et porte le numéro et le code de la n°1', () async {
    final m = magasin()..utilisateur = 'Caissier';
    configurer(m);
    final f1 = piece(m, {
      'numero': 'FN-ESSAI-10', 'rangAssurance': 1, 'montantTTC': 10000, 'partAssurance': 7000, 'partPatient': 0, 'partComplementaire': 3000, 'ticketModerateur': 3000, 'montantPaye': 0,
      'statutPaiement': 'soldee', 'factureComplementaireNumero': 'FN-ESSAI-11',
      'lignes': [
        {'id': 'L1', 'categorie': 'analyse', 'designation': 'Analyse', 'quantite': 1, 'prixUnitaire': 10000, 'montant': 10000, 'partAssureur': 7000, 'partPatient': 0, 'ticketModerateur': 3000}
      ],
    });
    final f2 = piece(m, {
      'numero': 'FN-ESSAI-11', 'rangAssurance': 2, 'factureParenteNumero': 'FN-ESSAI-10', 'factureParenteId': f1['id'], 'statutMecef': 'sans_objet', 'normaliseeParFactureParente': true,
      'montantTTC': 3000, 'partAssurance': 2400, 'partPatient': 600, 'montantPaye': 600, 'statutPaiement': 'soldee', 'baseMecef': 0,
      'lignes': [
        {'id': 'L1', 'categorie': 'analyse', 'designation': 'Analyse', 'quantite': 1, 'prixUnitaire': 3000, 'montant': 3000, 'partAssureur': 2400, 'partPatient': 600}
      ],
    });
    final corps = <Map<String, Object?>>[];
    final client = dgi(corps);
    expect((await transmettreEmecef(m, '${f2['id']}', maintenant: auj, client: client)).ignore, isTrue);
    expect(normaliserVente(m, '${f2['id']}', maintenant: auj).ignore, isTrue);
    expect(corps, isEmpty, reason: 'la n°2 n’est jamais envoyée');
    final r = await transmettreEmecef(m, '${f1['id']}', maintenant: auj, client: client);
    expect(r.ok, isTrue, reason: '${r.refus}');
    // La n°1 : le brut ; le patient ne règle que 600 (sur la n°2), le reste est à la charge des compagnies.
    expect(((corps.single['items'] as List).single as Map)['price'], 10000);
    expect(corps.single['payment'], [
      {'name': 'ESPECES', 'amount': 600},
      {'name': 'CREDIT', 'amount': 9400},
    ]);
    final n2 = m.collection('factures').parId(f2['id'])!;
    expect(n2['statutMecef'], 'sans_objet');
    expect(n2['numeroMecef'], isNull, reason: 'la n°2 n’a pas de numéro propre');
    expect(n2['mecefParenteNumero'], 'FN-ESSAI-10');
    expect(n2['numeroMecefParente'], codeEssai(1));
    expect(n2['codeMecefDgiParente'], codeEssai(1));
    // ARBITRAGE DE CLÔTURE (Direction, 07/12/2026) : la n°2 n'est JAMAIS normalisée à nouveau ; elle reprend le numéro, le code MECeF ET le NIM de la n°1.
    final n1 = m.collection('factures').parId(f1['id'])!;
    expect(n1['nimMecef'], isNotNull);
    expect(n2['nimMecefParente'], n1['nimMecef']);
    expect(n2['nimMecef'], isNull, reason: 'la n°2 n’a pas de NIM propre');
    expect(n2['baseMecef'], 0);
    // Une seconde tentative sur la n°2 reste sans effet : rien n'est envoyé.
    expect((await transmettreEmecef(m, '${f2['id']}', maintenant: auj, client: client)).ignore, isTrue);
    expect(corps, hasLength(1));
  });

  test('avoir d’une facture normalisée : transmis comme FA, référence = code MECeF de la FV, il reçoit SON code', () async {
    final m = magasin()..utilisateur = 'Caissier';
    configurer(m);
    final f = assuree(m);
    final corps = <Map<String, Object?>>[];
    final client = dgi(corps);
    await transmettreEmecef(m, '${f['id']}', maintenant: auj, client: client);
    final fac = m.collection('factures').parId(f['id'])!;
    final e = d.emettreAvoir(
        facture: fac, idAvoir: 'AVR-ESSAI', lignes: [
          {'designation': 'Analyse', 'montant': 6000}
        ], motif: 'Erreur de facturation', jour: '2026-12-06', utilisateur: 'Caissier', avoirs: const []);
    expect(e.avoir['statutMecef'], 'en_attente', reason: 'jamais « transmis » avant le code rendu');
    m.collection('avoirs').inserer({...e.avoir, 'id': 'AVR-ESSAI', 'statut': 'actif'});
    final r = await transmettreAvoirEmecef(m, 'AVR-ESSAI', maintenant: auj, client: client);
    expect(r.ok, isTrue, reason: '${r.refus}');
    final c = corps.last;
    expect(c['type'], 'FA');
    expect(c['reference'], codeEssai(1).replaceAll('-', ''), reason: 'spécification v1.0 p. 9 : 24 caractères sans tirets');
    expect(((c['items'] as List).single as Map)['price'], 6000);
    final a = m.collection('avoirs').parId('AVR-ESSAI')!;
    expect(a['statutMecef'], 'valide');
    expect(a['codeMecefDgi'], codeEssai(2));
    expect(a['referenceMecefOrigine'], codeEssai(1));
    expect(journal(m).where((j) => j['type'] == jfAvoir).map((j) => j['resultat']), ['demandé', 'validé']);
    // Un avoir déjà certifié ne se retransmet pas.
    expect((await transmettreAvoirEmecef(m, 'AVR-ESSAI', maintenant: auj, client: client)).ignore, isTrue);
  });

  test('avoir d’une facture sans code MECeF : refus nommé, l’avoir reste en attente', () async {
    final m = magasin()..utilisateur = 'Caissier';
    configurer(m);
    final f = assuree(m);
    m.collection('avoirs').inserer({'id': 'AVR-X', 'reference': 'AV-ESSAI', 'factureId': f['id'], 'factureNumero': f['numero'], 'montant': 100, 'statutMecef': 'en_attente', 'statut': 'actif', 'lignesAnnulees': [
      {'designation': 'Analyse', 'montant': 100}
    ]});
    final r = await transmettreAvoirEmecef(m, 'AVR-X', maintenant: auj, client: dgi([]));
    expect(r.refus!.code, 'AVOIR_SANS_REFERENCE_MECEF');
    expect(m.collection('avoirs').parId('AVR-X')!['statutMecef'], 'en_attente');
  });

  group('journal fiscal', () {
    test('demande puis validation ; horodatage à la seconde, utilisateur, poste ; jamais le jeton', () async {
      final m = magasin()..utilisateur = 'Caissier';
      configurer(m);
      final f = assuree(m);
      await transmettreEmecef(m, '${f['id']}', maintenant: auj, client: dgi([]));
      final j = journal(m);
      expect([for (final x in j) x['type']], [jfDemandeSignature, jfValidationDgi]);
      expect(j.last['codeMecef'], codeEssai(1));
      expect(j.last['nim'], 'NIM-ESSAI-1');
      expect(j.last['facture'], 'FN-ESSAI-1');
      for (final x in j) {
        expect(x['dateHeure'], '2026-12-06T10:00:07');
        expect(x['utilisateur'], 'Caissier');
        expect(x['poste'], m.poste);
      }
      expect(jsonEncode(journalFiscal(m).toutes), isNot(contains('JETON-SECRET')));
    });
    test('rejet de la DGI, puis retransmission, puis changement de NIM', () async {
      final m = magasin()..utilisateur = 'Caissier';
      configurer(m);
      final f = assuree(m);
      var refuser = true;
      var nim = 'NIM-ESSAI-1';
      final client = dgi([], nim: () => nim, refuser: () => refuser);
      final r1 = await transmettreEmecef(m, '${f['id']}', maintenant: auj, client: client);
      expect(r1.refus!.code, d.mecefCodeRefusDgi);
      expect(m.collection('factures').parId(f['id'])!['statutMecef'], 'rejete');
      refuser = false;
      expect((await transmettreEmecef(m, '${f['id']}', maintenant: auj, client: client)).ok, isTrue);
      expect([for (final x in journal(m)) x['type']], [jfDemandeSignature, jfRejet, jfRetransmission, jfValidationDgi]);
      // Une autre facture, un autre NIM rendu : le changement est noté AVANT la validation.
      nim = 'NIM-ESSAI-2';
      final g = assuree(m, numero: 'FN-ESSAI-4');
      expect((await transmettreEmecef(m, '${g['id']}', maintenant: auj, client: client)).ok, isTrue);
      final j = journal(m);
      final chg = j.singleWhere((x) => x['type'] == jfChangementNim);
      expect(chg['nim'], 'NIM-ESSAI-2');
      expect(chg['detail'], contains('NIM-ESSAI-1'));
      expect(j.indexOf(chg), lessThan(j.lastIndexWhere((x) => x['type'] == jfValidationDgi)));
    });
    test('inaltérable : ni modification ni archivage ; le jeton et tout en-tête Bearer sont retirés ; un type inconnu est refusé', () {
      final m = magasin()..utilisateur = 'Caissier';
      journaliserEvenementFiscal(m, type: jfRejet, facture: 'FN-1', resultat: 'échec $jeton', detail: 'Authorization: Bearer abc.def.ghi', jeton: jeton, maintenant: auj);
      final l = journalFiscal(m).toutes.single;
      expect('${l['resultat']}${l['detail']}', isNot(contains('JETON-SECRET')));
      expect('${l['detail']}', isNot(contains('abc.def.ghi')));
      expect(() => journalFiscal(m).mettreAJour(l['id'], {'resultat': 'autre'}), throwsA(isA<EcritureRefusee>()));
      expect(() => journalFiscal(m).archiver(l['id']), throwsA(isA<EcritureRefusee>()));
      expect(journalFiscal(m).toutes.single['resultat'], l['resultat']);
      expect(() => journaliserEvenementFiscal(m, type: 'inconnu', resultat: 'x'), throwsArgumentError);
    });
    test('mode boîtier sans appareil : la vente reste en attente, le journal le dit, aucun code n’est fabriqué', () {
      final m = magasin()..utilisateur = 'Caissier';
      final f = assuree(m);
      final r = normaliserVente(m, '${f['id']}', maintenant: auj);
      expect(r.ok, isFalse);
      final l = journal(m).single;
      expect(l['type'], jfDemandeSignature);
      expect(l['resultat'], startsWith('en attente'));
      expect(l.containsKey('codeMecef'), isFalse);
      expect(l.containsKey('nim'), isFalse);
    });
  });
}
