// LA FACTURE À CRÉDIT PATIENT EST NORMALISÉE DÈS SON ÉMISSION (Direction, 06/12/2026, « Normalisation : crédit patient et annulation avant émission » ; raccord du 07/12/2026) :
// sur le total, la part ENCAISSÉE sous le mode du patient, la part NON encaissée (patient ou assureur) en paiement CREDIT de l'e-MCF. Une pièce JAMAIS normalisée puis annulée
// est « Sans objet » ; « Rejeté » reste réservé à un refus de la DGI. Le code CREDIT est lu dans le référentiel e-MCF semé, qui reste « à valider » (aucun code inventé).
import 'dart:convert';
import 'dart:io';

import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

typedef F = Map<String, Object?>;

List<F> liste(Object? v) => [for (final x in (v ?? const []) as List) (x as Map).cast<String, Object?>()];

/// La graine du référentiel e-MCF livrée au poste (données, jamais une constante du code).
const _graine = '../../apps/poste/assets/donnees/jeu/referentielsEmcf.json';

void main() {
  final graine = liste(jsonDecode(File(_graine).readAsStringSync()));
  final ref = ReferentielEmcf.enVigueur(graine, '2026-12-07')!;
  final codes = ref.codesModesPaiement;

  /// Ce que le poste dit à l'e-MCF (`demandeEmecefDeFacture`) : la part réglée sous le mode du patient, le reste de la base en créance.
  List<F> paiements(int base, int regle, Object? mode) => [
        for (final p in mecefPaiementsFactureEntiere(base: base, partAssureur: base - regle, modePatient: mode, codesDuReferentiel: codes)) p.toJson().cast<String, Object?>()
      ];

  final patient = <String, Object?>{'id': 'P1', 'nom': 'ESSAI', 'prenom': 'Un', 'code': 'ESSAI/1/26'};
  List<F> lignes(num prix) => [ligneSaisie(nature: 'analyse', designation: 'NFS', quantite: 1, prixUnitaire: prix)];
  ResultatEmission emettre({num? reglement, List<F> couvertures = const [], List<F> souscripteurs = const [], List<F> garanties = const [], F? pat}) => emettreFacture(
      patient: pat ?? patient,
      lignes: lignes(10000),
      dateRepartition: '2026-08-10',
      dateFacture: '2026-08-10',
      type: 'externe',
      mode: 'especes',
      rangDebut: 0,
      reglement: reglement,
      couvertures: couvertures,
      souscripteurs: souscripteurs,
      garanties: garanties);

  group('le code CREDIT de l’e-MCF : lu dans le référentiel semé, « à valider »', () {
    test('la graine porte CREDIT, marquée à valider, de source DGI non confirmée', () {
      expect(codes, contains('CREDIT'));
      expect(ref.aValider, isTrue, reason: 'question ouverte : code à confirmer par le comptable avec la DGI');
      expect(ref.source, contains('à valider'));
      expect(mecefModePartAssureurEmcf(codes), 'CREDIT');
    });
    test('un référentiel sans CREDIT retombe sur AUTRE ; sans l’un ni l’autre : refus nommé, aucun code inventé', () {
      expect(mecefModePartAssureurEmcf(const ['ESPECES', 'AUTRE']), 'AUTRE');
      expect(() => mecefPaiementsFactureEntiere(base: 10000, partAssureur: 10000, modePatient: 'especes', codesDuReferentiel: const ['ESPECES']),
          throwsA(isA<ErreurMecef>().having((e) => e.refus.code, 'code', mecefCodeModeAssureurAbsent)));
    });
  });

  group('crédit total : rien n’est encaissé au guichet', () {
    test('la pièce est à normaliser dès l’émission, sur son total', () {
      final p = emettre(reglement: 0).pieces.single;
      expect(p['statutPaiement'], 'impayee');
      expect(p['montantPaye'], 0);
      expect(p['mecef'], isTrue);
      expect(p['baseMecef'], 10000);
      expect(p['statutMecef'], 'en_attente');
      expect(p['numeroMecef'], isNull, reason: 'le numéro fiscal vient de l’appareil, jamais de l’émission');
      final prep = preparerNormalisation(p, facturePatient: true);
      expect(prep.ok, isTrue, reason: '${prep.refus}');
      expect(prep.montants!.base, 10000);
    });
    test('tout le total part en CREDIT', () {
      expect(paiements(10000, 0, 'especes'), [
        {'name': 'CREDIT', 'amount': 10000}
      ]);
    });
  });

  group('crédit partiel : une part encaissée, le reste dû', () {
    test('la pièce partielle est à normaliser dès l’émission, sur son total', () {
      final p = emettre(reglement: 3000).pieces.single;
      expect(p['statutPaiement'], 'partielle');
      expect(p['reliquat'], 7000);
      expect(p['mecef'], isTrue);
      expect(p['baseMecef'], 10000);
      expect(preparerNormalisation(p, facturePatient: true).ok, isTrue);
    });
    test('l’encaissé sous le mode du patient, le reste en CREDIT ; la somme fait la base', () {
      final p = paiements(10000, 3000, 'especes');
      expect(p, [
        {'name': 'ESPECES', 'amount': 3000},
        {'name': 'CREDIT', 'amount': 7000}
      ]);
      expect(paiements(10000, 3000, 'mobile_money').first['name'], 'MOBILEMONEY');
    });
    test('un encaissement ultérieur ne renormalise jamais la pièce : refus nommé', () {
      final normalisee = {...emettre(reglement: 3000).pieces.single, 'statutMecef': 'valide', 'numeroMecef': 'CODE-ESSAI', 'montantPaye': 10000, 'statutPaiement': 'soldee'};
      expect(preparerNormalisation(normalisee, facturePatient: true).refus!.code, 'DEJA_NORMALISEE');
    });
  });

  group('crédit avec un assureur : la part assureur et la part non encaissée du patient en CREDIT', () {
    final doc = jsonDecode(File('test/vecteurs/double_assurance.json').readAsStringSync()) as Map;
    final assure = {...patient, 'assureur': 'AAA', 'souscripteurId': 'S1', 'carteExpiration': '2027-12-31'};
    final couverture = <String, Object?>{'id': 'COU-1', 'patientId': 'P1', 'assureur': 'AAA', 'souscripteurId': 'S1', 'carteExpiration': '2027-12-31', 'debut': null, 'fin': null};
    final souscripteurs = <F>[
      {'id': 'S1', 'nom': 'Souscripteur Un', 'assureur': 'AAA', 'police': 'POL-1'}
    ];
    ResultatEmission emettreAssure(num reglement) =>
        emettre(reglement: reglement, pat: assure, couvertures: [couverture], souscripteurs: souscripteurs, garanties: liste(doc['garanties']));
    test('rien d’encaissé : la facture ENTIÈRE est normalisée, tout le total en CREDIT', () {
      final p = emettreAssure(0).pieces.single;
      final ass = (p['partAssurance'] as num).round(), pat = (p['partPatient'] as num).round();
      expect(ass, greaterThan(0));
      expect(pat, greaterThan(0));
      expect(ass + pat, 10000);
      expect(p['mecef'], isTrue);
      expect(p['baseMecef'], 10000, reason: 'la facture entière, part de l’assureur comprise');
      expect(preparerNormalisation(p, facturePatient: true).ok, isTrue);
      expect(paiements(10000, 0, p['modePaiement']), [
        {'name': 'CREDIT', 'amount': 10000}
      ]);
    });
    test('une partie de la part patient encaissée : elle sous son mode, la part assureur et le reste du patient en CREDIT', () {
      final p0 = emettreAssure(0).pieces.single;
      final pat = (p0['partPatient'] as num).round();
      final verse = pat ~/ 2;
      final p = emettreAssure(verse).pieces.single;
      expect(p['statutPaiement'], 'partielle');
      expect(p['mecef'], isTrue);
      expect(paiements(10000, verse, 'especes'), [
        {'name': 'ESPECES', 'amount': verse},
        {'name': 'CREDIT', 'amount': 10000 - verse}
      ]);
    });
    test('la demande e-MCF qui en résulte est conforme au référentiel (CREDIT connu)', () {
      final d = DemandeFacture(
          ifuEmetteur: '0000000000000',
          type: 'FV',
          lignes: [LigneFacture(nom: 'NFS', prix: 10000, quantite: 1, groupeTaxe: ref.groupesTaxe.first.code)],
          paiements: mecefPaiementsFactureEntiere(base: 10000, partAssureur: 9000, modePatient: 'especes', codesDuReferentiel: codes),
          operateur: 'Essai');
      expect(d.refusLocalSelon(ref), isNull);
    });
  });

  group('annulation AVANT normalisation : « Sans objet », jamais « Rejeté »', () {
    final saisie = <String, Object?>{'factureId': 'F1', 'nature': 'Annulation', 'date': '2026-12-07', 'montant': 10000, 'motif': 'Doublon', 'autorisePar': 'Direction'};
    test('une facture à crédit restée en attente (e-MCF injoignable) puis annulée : sans avoir, statut « sans objet »', () {
      final fac = {...emettre(reglement: 0).pieces.single, 'id': 'F1'};
      final op = enregistrerOperation(saisie: saisie, facture: fac, remboursements: const [], idAvoir: 'AVR1', jour: '2026-12-07', utilisateur: 'Essai');
      expect(op.avoir, isNull, reason: 'rien n’a été normalisé : aucune facture d’avoir à transmettre');
      expect(op.patchFacture!['statutMecef'], 'sans_objet');
      expect(op.patchFacture!['annulee'], isTrue);
      final apres = {...fac, ...op.patchFacture!};
      expect(statutFiscalDeFacture(apres), 'sans_objet');
      expect(statutsFiscauxFacture.map((s) => s.$1), contains('sans_objet'));
      expect(etatMecefDe(apres), isNull, reason: 'hors registre fiscal : ni « Refusée » ni « En attente »');
      expect(porteBlocFiscal(apres), isFalse);
    });
    test('« Rejeté » reste réservé à un refus de la DGI : un rejet garde son état « Refusée »', () {
      expect(etatMecefDe('rejete')!.libelle, 'Refusée');
      expect(etatMecefDe('sans_objet'), isNull);
    });
  });

  group('l’avoir solde D’ABORD le reste dû ; seul le trop-payé devient un crédit patient (07/12/2026)', () {
    num equilibre(List<Map<String, Object?>> e) => e.fold<num>(0, (a, x) => a + (x['debit'] as num) - (x['credit'] as num));
    F actif(AvoirEmis a) => {...a.avoir, 'id': 'AVR1', 'statut': 'actif'};
    AvoirEmis avoir(F fac, num montant, {String remboursement = 'creance', List<F> deja = const []}) => emettreAvoir(
        facture: fac,
        idAvoir: 'AVR1',
        lignes: [
          {'designation': 'Avoir', 'montant': montant}
        ],
        motif: 'Erreur de facturation',
        jour: '2026-12-07',
        utilisateur: 'Essai',
        remboursement: remboursement,
        avoirs: deja,
        compteCreance: '419100');

    test('avoir TOTAL sur une facture impayée : aucune écriture, aucun crédit, le reste dû est soldé', () {
      final fac = {...emettre(reglement: 0).pieces.single, 'id': 'F1', 'statutMecef': 'valide', 'numeroMecef': 'CODE-ESSAI'};
      final a = avoir(fac, 10000);
      expect(a.avoir['statutMecef'], 'en_attente', reason: 'la facture d’avoir est transmise : la vente était normalisée');
      expect([a.avoir['montantResteDu'], a.avoir['montantCompagnie'], a.avoir['montantCredit']], [10000, 0, 0]);
      expect(a.reliquatApres, 0, reason: 'la créance du patient est soldée sur la pièce');
      expect(a.ecritures, isEmpty, reason: 'option A : le reste dû n’a jamais été constaté (ni 411 ni 706) ; RG-10 trivialement tenu');
      final avoirs = [actif(a)];
      expect(montantCreditDeLAvoir(avoirs.single), 0);
      expect(patientsAvecCredit(avoirs), isNot(contains('P1')), reason: 'un patient qui n’a rien payé n’a jamais de crédit');
      expect(historiqueCredit('P1', avoirs: avoirs), isEmpty);
      expect(creditPatientDisponible('P1', avoirs, const []), 0);
    });

    test('avoir sur une facture PARTIELLEMENT payée : le reste dû d’abord, le trop-payé seul en crédit (4191), RG-10', () {
      final fac = {...emettre(reglement: 3000).pieces.single, 'id': 'F1'};
      final a = avoir(fac, 8000);
      // Nouveau total 2 000, versé 3 000 : trop-payé 1 000 ; le reste dû (7 000) est soldé sans écriture.
      expect([a.avoir['montantResteDu'], a.avoir['montantCompagnie'], a.avoir['montantCredit']], [7000, 0, 1000]);
      expect(a.reliquatApres, 0);
      expect(equilibre(a.ecritures), 0, reason: 'RG-10');
      expect([for (final e in a.ecritures) (e['compte'], e['debit'], e['credit'])], [('706000', 1000.0, 0), ('419100', 0, 1000.0)]);
      final avoirs = [actif(a)];
      expect(patientsAvecCredit(avoirs), contains('P1'));
      expect(creditPatientDisponible('P1', avoirs, const []), 1000);
      expect(historiqueCredit('P1', avoirs: avoirs).single.montant, 1000);
      // En espèces : seul le trop-payé sort de la caisse.
      final e = avoir(fac, 8000, remboursement: 'especes');
      expect([for (final x in e.ecritures) (x['debit'], x['credit'])], [(1000.0, 0), (0, 1000.0)]);
      expect(montantCreditDeLAvoir(actif(e)), 0);
    });

    test('un avoir qui ne touche que le reste dû : aucun crédit ; le second avoir qui dépasse le versé devient crédit', () {
      final fac = {...emettre(reglement: 3000).pieces.single, 'id': 'F1'};
      final a1 = avoir(fac, 5000);
      expect([a1.avoir['montantResteDu'], a1.avoir['montantCredit']], [5000, 0]);
      expect(a1.ecritures, isEmpty);
      expect(a1.reliquatApres, 2000);
      final a2 = avoir(fac, 4000, deja: [actif(a1)]);
      expect([a2.avoir['montantResteDu'], a2.avoir['montantCredit']], [2000, 2000]);
      expect(a2.reliquatApres, 0);
      expect(equilibre(a2.ecritures), 0);
    });

    test('avec un assureur : reste dû du patient, puis créance de la compagnie (compte du référentiel, à valider), puis trop-payé ; RG-10', () {
      final fac = <String, Object?>{
        'id': 'F2', 'numero': 'FN-2', 'patientId': 'P1', 'patient': 'ESSAI Un', 'montantTTC': 10000, 'partAssurance': 8000, 'partPatient': 2000, 'montantPaye': 1000, 'assureur': 'AAA',
      };
      final a = avoir(fac, 10000);
      expect([a.avoir['montantResteDu'], a.avoir['montantCompagnie'], a.avoir['montantCredit']], [1000, 8000, 1000]);
      expect(equilibre(a.ecritures), 0, reason: 'RG-10');
      final compagnie = CpaComptesSyscohada.enVigueur().creanceCompagnie;
      expect([for (final e in a.ecritures) (e['compte'], e['debit'], e['credit'])], [('706000', 9000.0, 0), (compagnie, 0, 8000.0), ('419100', 0, 1000.0)]);
      expect(a.ecritures[1]['creanceAssureur'], isTrue);
    });

    test('pièce sans règlement connu (facture à une entreprise, vecteurs) : l’ancienne voie, tout l’avoir au compte passé', () {
      final a = avoir({'id': 'F3', 'numero': 'FN-3', 'montantTTC': 10000}, 4000);
      expect(a.avoir.containsKey('montantCredit'), isFalse);
      expect(a.reliquatApres, isNull);
      expect([for (final e in a.ecritures) (e['compte'], e['debit'], e['credit'])], [('706000', 4000.0, 0), ('419100', 0, 4000.0)]);
    });
  });

  group('avoir FA sur une facture à crédit NORMALISÉE', () {
    final normalisee = <String, Object?>{
      ...emettre(reglement: 3000).pieces.single,
      'id': 'F1',
      'statutMecef': 'valide',
      'numeroMecef': 'CODE-ESSAI',
      'codeMecefDgi': 'CODE-ESSAI',
      'nimMecef': 'NIM-ESSAI',
    };
    test('l’annulation passe par un avoir MECeF du total, en attente de son code ; la facture reste normalisée (immuable)', () {
      final op = enregistrerOperation(
          saisie: {'factureId': 'F1', 'nature': 'Annulation', 'date': '2026-12-07', 'montant': 10000, 'motif': 'Doublon', 'autorisePar': 'Direction'},
          facture: normalisee,
          remboursements: const [],
          idAvoir: 'AVR1',
          jour: '2026-12-07',
          utilisateur: 'Essai');
      expect(op.avoir, isNotNull);
      expect(op.avoir!.avoir['montant'], 10000, reason: 'l’avoir porte la facture entière normalisée, part non encaissée comprise');
      expect(op.avoir!.avoir['statutMecef'], 'en_attente');
      expect(op.patchFacture!.containsKey('statutMecef'), isFalse, reason: 'une pièce émise ne se réécrit jamais');
      final e = op.avoir!.ecritures;
      expect(e.fold<num>(0, (a, x) => a + (x['debit'] as num)), e.fold<num>(0, (a, x) => a + (x['credit'] as num)), reason: 'RG-10');
    });
    test('un avoir partiel : en attente, jamais « valide » avant le code rendu', () {
      final a = avoirMecef(facture: normalisee, saisie: {'factureId': 'F1', 'date': '2026-12-07', 'montant': 2000, 'motif': 'Erreur de facturation'}, avoirs: const []);
      expect(a.fiche['statutMecef'], 'en_attente');
    });
    test('la FA référence le code MECeF de la FV émise à crédit et reçoit son propre code', () async {
      final ad = AdaptateurMecefSimule(referentiel: ref);
      final g = ref.groupesTaxe.first.code;
      final fv = await ad.finaliser((await ad.ouvrirFacture(DemandeFacture(
              ifuEmetteur: '0000000000000',
              type: 'FV',
              lignes: [LigneFacture(nom: 'NFS', prix: 10000, quantite: 1, groupeTaxe: g)],
              paiements: mecefPaiementsFactureEntiere(base: 10000, partAssureur: 7000, modePatient: 'especes', codesDuReferentiel: codes),
              operateur: 'Essai')))
          .uid);
      final fa = await ad.finaliser((await ad.avoir(DemandeFacture(
              ifuEmetteur: '0000000000000',
              type: 'FA',
              lignes: [LigneFacture(nom: 'NFS', prix: 10000, quantite: 1, groupeTaxe: g)],
              paiements: const [PaiementFacture('CREDIT', 10000)],
              operateur: 'Essai',
              reference: fv.codeMecefDgi)))
          .uid);
      expect(fa.codeMecefDgi, isNot(fv.codeMecefDgi));
      expect(fa.simulation, isTrue);
    });
  });
}
