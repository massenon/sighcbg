import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart' as d;
import 'package:sigh_poste/core/service_installation.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/modules/m3/bloc_sorties.dart';
import 'package:sigh_sync/sigh_sync.dart';
// ignore: implementation_imports
import 'package:sigh_sync/src/mere.dart' show Appareil;

import 'aide_nettoyage.dart';
import 'tiers_poste_test.dart' as base;

/// SUITES DES FACTURES À UN TIERS (Direction, 23/11/2026, réponses de la nuit) : numéro à QUATRE chiffres, fileul jamais rattaché (rang provisoire seulement), sortie d'hospitalisation avec une part
/// de tiers (RG-06 intacte), tiers facturé après l'encaissement refusé, avoir partiel qui ne rétablit rien, défaut du montant dû, D4, et la MÈRE qui numérote les commandes par le service (BB 1-3).
void main() {
  void decider(Magasin m, Object? id) => base.tp(m, 'comptable').deciderAib(id, {'appliquer': true, 'taux': '5'});

  group('numéro de pièce à quatre chiffres', () {
    test('un poste seul émet FT-AAAA-nnnn (4 chiffres) ; un numéro déjà émis à cinq chiffres garde son rang et n\'est jamais réécrit', () {
      final m = base.monde();
      final code = base.tiers(m);
      final p = base.proposer(m, code);
      decider(m, p['id']);
      final e = base.tp(m, 'caissier').emettre(p['id']);
      expect(e['numero'], 'FT-2026-0001');
      expect(RegExp(r'^FT-\d{4}-\d{4}$').hasMatch('${e['numero']}'), isTrue);
      // Un numéro émis sous l'ancienne largeur (5 chiffres) reste tel quel ; la suite continue après son rang.
      expect(d.tiersNumeroFactureDefinitif(date: '2026-11-20', pieces: const [{'numero': 'FT-2026-00012'}]), 'FT-2026-0013');
      expect(base.tp(m, 'caissier').colFactures.parId(p['id'])!['numero'], 'FT-2026-0001');
    });
  });

  group('fileul jamais rattaché : rang provisoire seulement', () {
    test('un fileul PAS ENCORE rattaché n\'attribue jamais de numéro définitif ; la mère et le poste autonome, si', () {
      final f = base.monde();
      ServiceInstallation.de(f).modeFileul = true;
      expect(base.tp(f, 'caissier').rattache, isFalse);
      expect(base.tp(f, 'caissier').rangProvisoireSeulement, isTrue);
      final code = base.tiers(f);
      final p = base.proposer(f, code);
      decider(f, p['id']);
      final e = base.tp(f, 'caissier').emettre(p['id']);
      expect(e['numero'], 'FT-2026-PROV-PF1-0001');
      expect(e['provisoire'], isTrue);
      final a = base.monde();
      expect(base.tp(a, 'caissier').rangProvisoireSeulement, isFalse, reason: 'poste autonome ou mère');
    });
  });

  group('tiers après encaissement, avoir partiel, défaut du montant dû, D4', () {
    test('une ligne déjà encaissée par le patient ne se facture plus à un tiers : refus nommé, rien d\'écrit', () {
      final m = base.monde();
      m.collection('factures').mettreAJour('FAC-T1', {
        'lignes': [
          {'id': 'L1', 'designation': 'Consultation', 'montant': 10000, 'partAssureur': 0, 'statutPaiement': 'paye', 'montantRegle': 10000},
        ],
      });
      final code = base.tiers(m);
      final r = base.tp(m, 'caissier').proposer({
        'tiersCode': code,
        'lignes': [
          {'factureId': 'FAC-T1', 'ligneId': 'L1', 'montant': 10000}
        ],
      });
      expect(r['ok'], isFalse);
      expect(r['code'], 'FACTURE_TIERS_APRES_ENCAISSEMENT');
      expect('${r['geste']}', isNotEmpty);
      expect(m.collection(d.colFacturesTiers).toutes, isEmpty);
    });

    test('un avoir PARTIEL ne rétablit pas la part du patient ; seul l\'avoir TOTAL le fait', () {
      final m = base.monde();
      m.collection('factures').mettreAJour('FAC-T1', {
        'partPatient': 10000,
        'lignes': [
          {'id': 'L1', 'designation': 'Consultation', 'montant': 10000, 'partAssureur': 0, 'partPatient': 10000, 'statutPaiement': 'a_payer'},
        ],
      });
      final code = base.tiers(m);
      final p = base.tp(m, 'caissier').proposer({
        'tiersCode': code,
        'lignes': [
          {'factureId': 'FAC-T1', 'ligneId': 'L1', 'montant': 10000}
        ],
      });
      base.tp(m, 'comptable').deciderAib(p['id'], {'appliquer': false, 'motif': 'Exonéré'});
      expect(base.tp(m, 'caissier').emettre(p['id'])['ok'], isTrue);
      expect(m.collection('factures').parId('FAC-T1')!['partPatient'], 0);
      final partiel = base.emettreAvoirTiersPourTest(m, 'comptable', p['id'], 4000);
      expect(partiel.ok, isTrue, reason: '${partiel.refus?.motif}');
      final apres = m.collection('factures').parId('FAC-T1')!;
      expect(apres['partPatient'], 0, reason: 'avoir partiel : la part du patient n\'est pas rétablie');
      expect(apres['partTiers'], 10000);
      final reste = base.emettreAvoirTiersPourTest(m, 'comptable', p['id'], 6000);
      expect(reste.ok, isTrue, reason: '${reste.refus?.motif}');
      final fin = m.collection('factures').parId('FAC-T1')!;
      expect(fin['partPatient'], 10000, reason: 'les avoirs cumulés couvrent toute la pièce : la part est rétablie');
      expect(fin['partTiers'], 0);
    });

    test('défaut du montant dû : base + AIB ; en mode « AIB soustrait » l\'écriture est passée avec l\'AIB subi (01/12/2026)', () {
      final m = base.monde();
      expect(base.tp(m, 'comptable').modeMontantDu(), d.tiersModeBasePlusAib);
      final s = base.monde(mode: d.tiersModeAibSoustrait);
      final code = base.tiers(s);
      final p = base.proposer(s, code);
      decider(s, p['id']);
      final avant = s.collection('ecritures').toutes.length;
      final e = base.tp(s, 'caissier').emettre(p['id']);
      expect(e['ecritureStatut'], 'passee');
      expect(s.collection('ecritures').toutes.length, greaterThan(avant));
    });
  });

  group('sortie d\'hospitalisation avec une part de tiers (RG-06 intacte)', () {
    Map<String, Object?> facture({num reliquat = 0, num partTiers = 0, List<String> pieces = const []}) => {
          'id': 'F', 'numero': 'FN-9', 'patientId': 'P1', 'statut': 'actif', 'reliquat': reliquat, 'partTiers': partTiers, 'piecesTiers': pieces,
        };

    test('la part du tiers, pourvue de sa pièce, ne bloque pas la sortie : elle est versée en créance ; le reste à charge du patient seul conditionne RG-06', () {
      final fac = [facture(reliquat: 0, partTiers: 10000, pieces: ['FT-2026-0001'])];
      expect(d.blocSoldePatient(fac, 'P1'), 0);
      expect(d.blocRefusSortie({'sigPatient': true, 'sigInfirmier': true, 'constatGardien': true}, 0), isNull);
      expect(d.blocRefusSortiePartTiers(fac, 'P1', piecesEmises: {'FT-2026-0001'}), isNull);
      expect(d.blocPartTiersPatient(fac, 'P1', piecesEmises: {'FT-2026-0001'}).creanceTiers, 10000);
      // RG-06 n'est pas contournée : un reliquat du patient exige toujours l'apurement ou la dérogation.
      final reste = [facture(reliquat: 5000, partTiers: 10000, pieces: ['FT-2026-0001'])];
      expect(d.blocRefusSortie({'sigPatient': true, 'sigInfirmier': true, 'constatGardien': true}, d.blocSoldePatient(reste, 'P1')), isNotNull);
    });

    test('une part de tiers annoncée SANS pièce de tiers émise est refusée par un refus nommé', () {
      final sans = [facture(partTiers: 8000)];
      final r = d.blocRefusSortiePartTiers(sans, 'P1')!;
      expect(r.code, 'SORTIE_PART_TIERS_SANS_PIECE');
      expect(r.motif, contains('FN-9'));
      expect(r.geste, isNotEmpty);
      final fausse = [facture(partTiers: 8000, pieces: ['FT-2026-0099'])];
      expect(d.blocRefusSortiePartTiers(fausse, 'P1', piecesEmises: {'FT-2026-0001'})!.code, 'SORTIE_PART_TIERS_SANS_PIECE', reason: 'le numéro ne désigne aucune pièce émise');
      expect(d.blocRefusSortiePartTiers(fausse, 'AUTRE'), isNull, reason: 'les factures d\'un autre patient ne comptent pas');
    });

    test('au poste : la pièce émise verse la part en créance (aucun refus) ; la part rétablie par un avoir total revient au patient', () {
      final m = base.monde();
      m.collection('factures').mettreAJour('FAC-T1', {
        'partPatient': 10000,
        'reliquat': 10000,
        'lignes': [
          {'id': 'L1', 'designation': 'Consultation', 'montant': 10000, 'partAssureur': 0, 'partPatient': 10000, 'statutPaiement': 'a_payer'},
        ],
      });
      final code = base.tiers(m);
      final p = base.tp(m, 'caissier').proposer({
        'tiersCode': code,
        'lignes': [
          {'factureId': 'FAC-T1', 'ligneId': 'L1', 'montant': 10000}
        ],
      });
      base.tp(m, 'comptable').deciderAib(p['id'], {'appliquer': false, 'motif': 'Exonéré'});
      final e = base.tp(m, 'caissier').emettre(p['id']);
      expect(e['ok'], isTrue);
      final fac = m.collection('factures').actives;
      expect(d.blocSoldePatient(fac, 'PAT-T1'), 0, reason: 'le tiers n\'est plus dans le solde du patient');
      final pieces = EcranSorties.piecesTiersEmises(m);
      expect(pieces, contains(e['numero']));
      expect(d.blocRefusSortiePartTiers(fac, 'PAT-T1', piecesEmises: pieces), isNull);
      // La pièce du tiers retirée (hors du registre des pièces émises) : la part annoncée n'a plus de pièce.
      expect(d.blocRefusSortiePartTiers(fac, 'PAT-T1', piecesEmises: const {})!.code, 'SORTIE_PART_TIERS_SANS_PIECE');
    });
  });

  group('BB 1-3 : la mère numérote aussi les commandes par le service', () {
    test('la référence provisoire reçoit un rang DÉFINITIF unique de la mère ; une référence définitive ne se réécrit pas', () async {
      final tmp = Directory.systemTemp.createTempSync('cmd-mere');
      addTearDown(() => supprimerTemp(tmp));
      final mere = await Mere.creer(ConfigMere(port: 19597, dbChemin: '${tmp.path}/mere.db', admin: 'secret-test', dossierSauvegardes: '${tmp.path}/sauvegardes'));
      var n = 0;
      Future<Map<String, Object?>> op(Appareil a, String fiche, Map<String, Object?> champs) =>
          mere.traiter({'id': 'op${n++}', 'type': 'creer', 'collection': 'commandes', 'fiche': fiche, 'champs': champs, 'hlc': 1000 + n, 'vu': <String, Object?>{}}, a);
      final cmd = {'statutCommande': 'attente_validation', 'fournisseur': 'FRN', 'date': '2026-11-20'};
      final a = await op(Appareil('F1', 'fileul'), 'F1-C1', {...cmd, 'reference': 'BC-2026-0007'});
      expect(a['statut'], 'acceptee');
      expect(a['numero'], isNull, reason: 'une référence définitive (rang de sa plage) ne se réécrit jamais');
      final b = await op(Appareil('F1', 'fileul'), 'F1-C2', {...cmd, 'reference': 'BC-2026-PROV-K3F9'});
      expect([b['numero'], b['champNumero']], ['BC-2026-0008', 'reference'], reason: 'au-dessus du plus grand rang écrit');
      final c = await op(Appareil('F2', 'fileul'), 'F2-C1', {...cmd, 'reference': 'BC-2026-PROV-K3FA'});
      expect(c['numero'], 'BC-2026-0009', reason: 'deux postes hors ligne ne forment jamais la même référence');
      expect((await mere.lire('commandes', 'F1-C2'))!.data['reference'], 'BC-2026-0008');
      final an2 = await op(Appareil('F1', 'fileul'), 'F1-C3', {...cmd, 'date': '2027-01-04', 'reference': 'BC-2027-PROV-ZZ'});
      expect(an2['numero'], 'BC-2027-0001', reason: 'la série repart à 1 chaque année');
    });

    test('BB 1-2 : la référence provisoire du fileul BC-AAAA-P<poste>-nnnn reçoit son rang définitif ; la même commande (même empreinte) écrite par deux postes fait UNE fiche', () async {
      final tmp = Directory.systemTemp.createTempSync('cmd-mere2');
      addTearDown(() => supprimerTemp(tmp));
      final mere = await Mere.creer(ConfigMere(port: 19598, dbChemin: '${tmp.path}/mere.db', admin: 'secret-test', dossierSauvegardes: '${tmp.path}/sauvegardes'));
      var n = 0;
      Future<Map<String, Object?>> op(Appareil a, String fiche, Map<String, Object?> champs) =>
          mere.traiter({'id': 'op${n++}', 'type': 'creer', 'collection': 'commandes', 'fiche': fiche, 'champs': champs, 'hlc': 1000 + n, 'vu': <String, Object?>{}}, a);
      final lignes = [{'produitId': 'P1', 'quantite': 10, 'prixUnitaire': 500}];
      final emp = d.commandeEmpreinte(fournisseur: 'FRN', jour: '2026-11-23', lignes: lignes);
      final id = d.commandeIdContenu(emp);
      final cmd = {'statutCommande': 'brouillon', 'fournisseur': 'FRN', 'date': '2026-11-23', 'empreinte': emp, 'lignes': lignes};
      final a = await op(Appareil('F1', 'fileul'), id, {...cmd, 'reference': 'BC-2026-PF1-0001'});
      expect([a['numero'], a['champNumero']], ['BC-2026-0001', 'reference'], reason: 'le rang définitif est celui de la mère');
      // Le second fileul, hors ligne, a écrit la MÊME commande sous sa propre référence provisoire : fusion, il adopte la référence de la mère.
      final b = await op(Appareil('F2', 'fileul'), id, {...cmd, 'reference': 'BC-2026-PF2-0001'});
      expect(b['statut'], 'acceptee');
      expect(b['fusion'], isTrue);
      expect([b['numero'], b['champNumero']], ['BC-2026-0001', 'reference']);
      // Une commande d'un autre contenu reçoit le rang suivant.
      final emp2 = d.commandeEmpreinte(fournisseur: 'FRN', jour: '2026-11-23', lignes: [{'produitId': 'P1', 'quantite': 11, 'prixUnitaire': 500}]);
      final c = await op(Appareil('F2', 'fileul'), d.commandeIdContenu(emp2), {...cmd, 'empreinte': emp2, 'reference': 'BC-2026-PF2-0002'});
      expect(c['numero'], 'BC-2026-0002');
      // Un autre contenu sous le même identifiant reste refusé.
      final e = await op(Appareil('F2', 'fileul'), id, {...cmd, 'empreinte': 'autre', 'reference': 'BC-2026-PF2-0003'});
      expect(e['statut'], isNot('acceptee'));
    });
  });
}
