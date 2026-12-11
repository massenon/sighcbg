// LE RÉFÉRENTIEL COMPTABLE SYSCOHADA (Direction, 07/12/2026, non signé par le comptable) : un vecteur par schéma d'écriture (test/vecteurs/syscohada_ecritures.json), avec les
// comptes PAR DÉFAUT (graines des paramètres, à valider par le comptable) ; la paramétrisation, l'intangibilité d'une écriture validée, les journaux, le gabarit Sage Saari.
import 'dart:convert';
import 'dart:io';

import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

typedef F = Map<String, Object?>;
F _m(Object? v) => (v! as Map).cast<String, Object?>();
List<F> _l(Object? v) => [for (final x in (v as List? ?? const [])) _m(x)];

List<F> _plates(Iterable<F> e) => [for (final x in e) {'compte': x['compte'], 'debit': (x['debit'] as num).toDouble(), 'credit': (x['credit'] as num).toDouble()}];
List<F> _attendues(Object? v) => [for (final x in _l(v)) {'compte': x['compte'], 'debit': (x['debit'] as num).toDouble(), 'credit': (x['credit'] as num).toDouble()}];

/// Une facture à la compagnie validée, lettrée, dont la ligne FN-1 porte un rejet de [rejete] (sans issue).
F _mereRejetee(num rejete, {List<F> reprises = const []}) => {
      'id': 'M1',
      'numero': 'FM-2026-0001',
      'compagnie': 'ASSUR',
      'compagnieCode': 'ASSUR',
      'etat': 'transmise',
      'montantReclame': 20000,
      if (reprises.isNotEmpty) 'reprises': reprises,
      'lettrage': {
        'lignes': [
          {'cle': 'FN-1', 'factureId': 'F1', 'factureNumero': 'FN-2026-00001', 'patientId': 'P1', 'patientNom': 'PATIENT-TEST', 'date': '2026-11-20', 'net': 20000, 'accorde': 20000 - rejete, 'rejete': rejete, 'motifCode': 'bon_absent', 'motifLibelle': 'Bon absent'}
        ],
        'totalAccorde': 20000 - rejete,
        'totalRejete': rejete,
      },
    };

void main() {
  final v = jsonDecode(File('test/vecteurs/syscohada_ecritures.json').readAsStringSync()) as Map;

  group('un vecteur par schéma d’écriture (comptes par défaut, à valider par le comptable)', () {
    for (final c in _l(v['cas'])) {
      test('${c['nom']}', () {
        final e = _m(c['entree']);
        final List<F> lignes;
        switch (c['schema']) {
          case 'encaissement':
            lignes = ecritureEncaissementSur(_m(e['facture']), (e['montant'] as num).toDouble(), '2026-12-07', const [],
                compteTresorerie: cpaCompteTresorerieExplicite(cpaComptesTresorerieParModeDefaut, e['mode']) ?? compteCaisse);
          case 'versement':
            final f = {'id': 'FV', 'numero': 'FN-2026-00010', 'patient': 'PATIENT-TEST', 'montantTTC': e['montant'], 'partPatient': e['montant'], 'partAssurance': 0, 'montantPaye': 0, 'reliquat': e['montant'], 'statutPaiement': 'impayee',
              'lignes': [{'id': 'L1', 'designation': 'Consultation', 'categorie': 'consultation', 'quantite': 1, 'prixUnitaire': e['montant'], 'partPatient': e['montant'], 'partAssureur': 0, 'statutPaiement': 'du'}]};
            final r = reglerParVersements(f, [VersementSaisi(montant: e['montant'] as num, type: '${e['type']}', modalite: e['modalite'] as String?, reference: '${e['reference']}')],
                lignes: ['L1'], aujourdhui: '2026-12-07', maintenant: '2026-12-07T09:00:00.000', comptesParMode: cpaComptesTresorerieParModeDefaut);
            expect(r.refus, isNull);
            lignes = r.ecritures;
          case 'reglementCompagnie':
            final mere = {'id': 'M1', 'numero': 'FM-2026-0001', 'compagnie': 'ASSUR', 'compagnieCode': 'ASSUR', 'etat': 'transmise', 'montantReclame': e['montant']};
            final r = assReglerBordereau(mere, date: '2026-12-07', montant: e['montant'] as num, mode: e['mode'], reference: 'REF-1', comptesParMode: cpaComptesTresorerieParModeDefaut);
            expect(r.refus, isNull);
            lignes = r.reglement!.ecritures;
          case 'reportPatient':
            final r = assIssueReporterSurPatient(_mereRejetee(e['rejete'] as num), 'FN-1', role: 'comptable', date: '2026-12-07', auteur: 'C', factures: const [], ecritures: const []);
            expect(r.refus, isNull);
            expect(r.facture!['creanceTransferee'], isTrue, reason: 'la facture de régularisation n’est pas une vente : son encaissement solde la créance du patient');
            lignes = r.ecritures;
          case 'recours':
            final r = assIssuePrendreRecours(_mereRejetee(e['rejete'] as num), 'FN-1', role: 'comptable', date: '2026-12-07', auteur: 'C', pieceJointe: 'Bon retrouvé');
            expect(r.refus, isNull);
            lignes = r.ecritures;
          case 'perte':
            final r = assIssuePasserEnPerte(_mereRejetee(e['rejete'] as num), 'FN-1',
                role: 'comptable', date: '2026-12-07', auteur: 'C', ecritures: const [], hao: e['hao'] == true, decideurDirection: e['hao'] == true, decisionHao: '${e['decision'] ?? ''}',
                // Décision du 07/12/2026 : sans seuil réglé, la perte passe par la Direction (son geste, ici accordé).
                autoriseAuDela: true);
            expect(r.refus, isNull);
            if (e['hao'] == true) expect(r.ecritures.every((x) => x['perteHao'] == true && x['decisionHao'] == e['decision']), isTrue, reason: 'la décision est tracée sur l’écriture');
            lignes = r.ecritures;
          case 'stock':
            final ref = e['comptePerteStock'] == null ? null : CpaComptesSyscohada(perteStock: '${e['comptePerteStock']}');
            final cs = stkComptesStock(origine: '${e['origine']}', comptes: ref)!;
            final impact = StkImpactComptable(origine: '${e['origine']}', piece: 'P-1', date: '2026-12-07', libelle: 'Essai', montant: e['montant'] as num, sens: '${e['sens']}');
            expect(cs.charge, isNot(startsWith('651')), reason: 'une perte de stock n’est jamais une perte sur créance');
            lignes = ref == null
                ? stkEcrituresImpact(impact: impact, comptes: const [], ecritures: const [])
                : [
                    {'compte': impact.sens == 'charge' ? cs.charge : cs.stock, 'debit': impact.montant, 'credit': 0},
                    {'compte': impact.sens == 'charge' ? cs.stock : cs.charge, 'debit': 0, 'credit': impact.montant},
                  ];
          case 'remise':
            lignes = cpaEcrituresRemiseEnBanque(mode: '${e['mode']}', montant: e['montant'] as num, commission: e['commission'] as num, date: '2026-12-07', toutes: const [], comptesParMode: cpaComptesTresorerieParModeDefaut);
          case 'avoir':
            final f = {'id': 'FA', 'numero': 'FN-2026-00020', 'patient': 'PATIENT-TEST', 'montantTTC': 5000, 'lignes': [{'id': 'L1', 'montant': 5000}]};
            lignes = emettreAvoir(facture: f, idAvoir: 'AVR-1', lignes: [{'id': 'L1', 'montant': e['montant']}], motif: 'Erreur', remboursement: 'especes', jour: '2026-12-07', utilisateur: 'C',
                    comptesParMode: cpaComptesTresorerieParModeDefaut)
                .ecritures;
          case 'reclassement':
            lignes = cpaEcrituresReclassementCreancesAnciennes(montant: e['montant'] as num, date: '2026-12-07', toutes: const []);
          default:
            fail('schéma inconnu : ${c['schema']}');
        }
        expect(_plates(lignes), _attendues(c['attendu']));
        expect(cpaEcartsParPiece([for (final x in lignes) {...x, 'numero': x['numero'] ?? 'P'}]), isEmpty, reason: 'RG-10 : la pièce est équilibrée');
      });
    }
  });

  group('les comptes sont des paramètres datés, avec une graine « à valider par le comptable »', () {
    test('chaque rôle est déclaré au registre des paramètres (famille comptabilite), son défaut est la graine, sa source dit « à valider par le comptable »', () {
      for (final r in cpaRolesSyscohada) {
        final d = definitionsParametres.where((x) => x.cle == r.cle).single;
        expect(d.famille, 'comptabilite');
        expect(d.defaut, r.graine);
        // Comptes validés par le comptable (07/12/2026) : leur source le dit (statut « Validé ») ; les autres sont ADOPTÉS par la Direction le 08/12/2026, à contresigner
        // par le comptable (registre VC-01, VC-07, VC-08).
        expect(d.source, cpaRolesValides.contains(r.cle) ? cpaSourceComptesValides : (cpaRolesAdoptes.contains(r.cle) ? cpaSourceAdopteDirection : contains('à valider par le comptable')),
            reason: r.cle);
        expect(cpaRolesValides.contains(r.cle) || cpaRolesAdoptes.contains(r.cle), isTrue, reason: '${r.cle} : chaque rôle est validé ou adopté');
        expect(cpaControlerCompteDuRole(r.cle, r.graine), isNull, reason: '${r.cle} : la graine convient à son rôle');
      }
      expect(definitionsParametres.where((x) => x.cle == cpaCleComptesTresorerieParMode).single.source, cpaSourceComptesValides);
      // Codes de journal : adoptés par la Direction le 08/12/2026 (VC-02) ; gabarit Sage Saari : reste à valider (VC-10, modèle à fournir par le comptable).
      expect(definitionsParametres.where((x) => x.cle == cpaCleCorrespondanceJournaux).single.source, cpaSourceAdopteDirection);
      expect(definitionsParametres.where((x) => x.cle == cpaCleGabaritSage).single.source, contains('à valider par le comptable'));
    });
    test('un rôle, un compte : créance patient 411110, créance compagnie 411120 (distincts)', () {
      const c = CpaComptesSyscohada();
      expect(c.creancePatient, '411110');
      expect(c.creanceCompagnie, '411120');
      expect(c.creancePatient, isNot(c.creanceCompagnie));
    });
    test('une valeur réglée remplace la graine, une valeur vide la ramène', () {
      final c = CpaComptesSyscohada.depuis((cle) => {cpaCleCompteCreanceCompagnie: '411200', cpaCleComptePerteStock: '658800', cpaCleCompteCreanceLitigieuse: ''}[cle]);
      expect(c.creanceCompagnie, '411200');
      expect(c.perteStock, '658800');
      expect(c.creanceLitigieuse, cpaCompteCreanceLitigieuseGraine);
      expect(c.creancePatient, cpaCompteCreancePatientGraine);
    });
    test('le contrôle d’un compte saisi refuse en nommant : six chiffres, classe du rôle, 603 ou 658 pour la perte de stock', () {
      expect(cpaControlerCompteDuRole(cpaCleCompteCreanceCompagnie, '4111'), contains('COMPTE_REFERENTIEL_INVALIDE'));
      expect(cpaControlerCompteDuRole(cpaCleComptePerteStock, '651100'), contains('6031… ou 6032… ou 658…'));
      expect(cpaControlerCompteDuRole(cpaCleComptePerteStock, '658800'), isNull);
      // Arbitrage de clôture (07/12/2026) : 6031 / 6032 contre 31 / 32, ou 658 ; jamais 651100 ; défaut dans la variation des stocks.
      expect(cpaComptePerteStockGraine, startsWith('603'));
      expect(cpaComptePerteStockGraine, isNot('651100'));
      expect(cpaControlerCompteDuRole(cpaCleComptePerteStock, '603300'), isNotNull, reason: '6033 n’est pas une variation de stock de biens revendus ou consommés ici');
      expect(cpaComptePerteStockPour('603201', '311000', {'603101'}), '603101', reason: 'stock 31 → 6031');
      expect(cpaComptePerteStockPour('603101', '321000', {'603201'}), '603201', reason: 'stock 32 → 6032');
      expect(cpaComptePerteStockPour('603201', '311000', const {}), '603201', reason: 'jumeau absent du plan : gardé, rien n’est créé');
      expect(cpaComptePerteStockPour('658800', '311000', {'603101'}), '658800', reason: '658 au choix du comptable');
      expect(cpaControlerCompteDuRole(cpaCleCompteCreanceLitigieuse, '706000'), contains('ne convient pas'));
    });
    test('la correspondance mode → compte : un opérateur prime sur son mode ; un mode sans ligne expresse n’en a pas (la caisse s’applique)', () {
      expect(cpaCompteTresorerieExplicite(cpaComptesTresorerieParModeDefaut, 'mobile_money', modalite: 'Celtiis'), '552300');
      expect(cpaCompteTresorerieExplicite(cpaComptesTresorerieParModeDefaut, 'mobile_money', modalite: 'Inconnu'), '552000');
      expect(cpaCompteTresorerieExplicite('*=521000', 'especes'), isNull, reason: 'poste installé avant le référentiel : rien ne change tant que le comptable n’a pas réglé');
    });
    test('un décaissement (AIB reversé par chèque) sort de la banque, jamais des chèques à encaisser', () {
      expect(cpaCompteTresorerieDecaissement(cpaComptesTresorerieParModeDefaut, 'Chèque', comptes: const CpaComptesSyscohada()), '521100');
      expect(cpaCompteTresorerieDecaissement(cpaComptesTresorerieParModeDefaut, 'Espèces', comptes: const CpaComptesSyscohada()), '571100');
    });
    test('le type de versement : la fiche qui porte un compte prime ; sinon la correspondance', () {
      expect(compteDuType({'code': 'tpe', 'compteTresorerie': '521100'}, comptesParMode: cpaComptesTresorerieParModeDefaut), '521100');
      expect(compteDuType({'code': 'tpe'}, comptesParMode: cpaComptesTresorerieParModeDefaut), '515000');
      expect(compteDuType({'code': 'bon_maison'}, comptesParMode: cpaComptesTresorerieParModeDefaut), compteCaisse);
    });
    test('les comptes du référentiel absents du plan sont PROPOSÉS à la création (jamais créés en silence), avec leur parent', () {
      final plan = [
        {'num': '411', 'statut': 'actif'}, {'num': '4111', 'statut': 'actif'}, {'num': '411110', 'statut': 'actif'}, {'num': '416', 'statut': 'actif'}, {'num': '4161', 'statut': 'actif'},
        {'num': '571100', 'statut': 'actif'}, {'num': '521100', 'statut': 'actif'}, {'num': '513', 'statut': 'actif'},
      ];
      final a = cpaComptesAbsentsDuPlan(plan, comptes: const CpaComptesSyscohada(), comptesParMode: cpaComptesTresorerieParModeDefaut);
      final par = {for (final x in a) '${x['num']}': x};
      expect(par.keys, containsAll(['411120', '416100', '513000', '515000', '552100', '831000']));
      expect(par.keys, isNot(contains('411110')), reason: 'déjà au plan');
      expect(par['416100']!['parent'], '4161');
      expect(par['513000']!['parent'], '513');
      expect(par['411120']!['classe'], 4);
      expect(a.every((x) => '${x['source']}'.contains('à valider')), isTrue);
    });
  });

  group('rejets : refus nommés', () {
    test('perte HAO sans décision tracée de la Direction : refus PERTE_HAO_DECISION_REQUISE', () {
      final m = _mereRejetee(8000);
      expect(assIssuePasserEnPerte(m, 'FN-1', role: 'comptable', date: '2026-12-07', auteur: 'C', ecritures: const [], hao: true, decisionHao: 'Note 12', autoriseAuDela: true).refus!.code, 'PERTE_HAO_DECISION_REQUISE');
      expect(assIssuePasserEnPerte(m, 'FN-1', role: 'comptable', date: '2026-12-07', auteur: 'C', ecritures: const [], hao: true, decideurDirection: true, autoriseAuDela: true).refus!.code, 'PERTE_HAO_DECISION_REQUISE');
    });
    test('une issue solde la créance là où elle a été constatée (ancien compte de la part assurée) : aucune réécriture', () {
      final ancienne = [{'pieceId': 'F1', 'compte': compteClientsAssurance, 'debit': 8000, 'credit': 0, 'statut': 'validee'}];
      final r = assIssuePasserEnPerte(_mereRejetee(8000), 'FN-1', role: 'comptable', date: '2026-12-07', auteur: 'C', ecritures: ancienne, autoriseAuDela: true);
      expect(r.ecritures.firstWhere((x) => (x['credit'] as num) > 0)['compte'], compteClientsAssurance);
    });
    test('recours puis créance re-soumise : au premier règlement du bordereau qui la reprend, la créance litigieuse revient à la compagnie (une fois)', () {
      final rec = assIssuePrendreRecours(_mereRejetee(8000), 'FN-1', role: 'comptable', date: '2026-12-07', auteur: 'C', pieceJointe: 'Bon retrouvé');
      final suivant = {
        'id': 'M2', 'numero': 'FM-2026-0002', 'compagnie': 'ASSUR', 'compagnieCode': 'ASSUR', 'etat': 'transmise', 'montantReclame': 8000,
        'reprises': [{'cle': 'R:FM-2026-0001:FN-1', 'origineMereId': 'M1', 'origineNumero': 'FM-2026-0001', 'origineCle': 'FN-1', 'net': 8000}],
      };
      final r = assReglerBordereau(suivant, date: '2026-12-20', montant: 8000, mode: 'virement', reference: 'V-2', ecritures: rec.ecritures, comptesParMode: cpaComptesTresorerieParModeDefaut);
      expect(r.refus, isNull);
      final retour = r.reglement!.ecritures.where((x) => x['origine'] == assOrigineRetourLitige).toList();
      expect(_plates(retour), [
        {'compte': '411120', 'debit': 8000.0, 'credit': 0.0},
        {'compte': '416100', 'debit': 0.0, 'credit': 8000.0},
      ]);
      final encore = assReglerBordereau({...suivant, 'montantReclame': 16000}, date: '2026-12-21', montant: 1000, mode: 'virement', reference: 'V-3', ecritures: [...rec.ecritures, ...r.reglement!.ecritures]);
      expect(encore.reglement!.ecritures.where((x) => x['origine'] == assOrigineRetourLitige), isEmpty, reason: 'une seule fois');
    });
    test('remise en banque refusée en nommant : poste installé avant le référentiel (pas de compte « à encaisser »), montant, commission', () {
      String code(void Function() f) {
        try {
          f();
        } on CpaRefus catch (e) {
          return e.message.split(' ').first;
        }
        return '';
      }

      expect(code(() => cpaEcrituresRemiseEnBanque(mode: 'cheque', montant: 1000, date: '2026-12-07', toutes: const [], comptesParMode: '*=521000')), 'REMISE_COMPTE');
      expect(code(() => cpaEcrituresRemiseEnBanque(mode: 'cheque', montant: 0, date: '2026-12-07', toutes: const [])), 'REMISE_MONTANT');
      expect(code(() => cpaEcrituresRemiseEnBanque(mode: 'tpe', montant: 1000, commission: 1000, date: '2026-12-07', toutes: const [])), 'REMISE_COMMISSION');
    });
  });

  group('écriture validée : intangible (AUDCIF, articles 19 et 20)', () {
    final validee = {'id': 'E1', 'numero': 'OD-2026-00001', 'date': '2026-12-01', 'journal': 'OD', 'compte': '601100', 'debit': 1000, 'credit': 0, 'libelle': 'Achat', 'statut': 'validee'};
    test('elle ne s’archive pas et ne change ni compte, ni montant, ni date, ni statut : refus nommé qui donne le geste (contre-passer)', () {
      expect(cpaGardeEcritureValidee('archiver', validee, validee), allOf(contains(cpaCodeEcritureIntangible), contains('contre-passer')));
      expect(cpaGardeEcritureValidee('modifier', {...validee, 'compte': '601200'}, validee), contains('« compte »'));
      expect(cpaGardeEcritureValidee('modifier', {...validee, 'debit': 1500}, validee), contains('« debit »'));
      expect(cpaGardeEcritureValidee('modifier', {...validee, 'statut': 'brouillon'}, validee), contains('statut'));
    });
    test('le lettrage, un document rattaché, le marquage de la contre-passation restent permis ; un brouillon se corrige', () {
      expect(cpaGardeEcritureValidee('modifier', {...validee, 'lettrage': 'AA', 'debit': 1000.0}, validee), isNull);
      expect(cpaGardeEcritureValidee('modifier', {...validee, 'contrePasseePar': 'OD-2026-00002'}, validee), isNull);
      final brouillon = {...validee, 'statut': 'brouillon'};
      expect(cpaGardeEcritureValidee('modifier', {...brouillon, 'compte': '601200'}, brouillon), isNull);
      expect(cpaGardeEcritureValidee('archiver', brouillon, brouillon), isNull);
      expect(cpaGardeEcritureValidee('inserer', validee, null), isNull);
    });
  });

  group('journaux et export Sage Saari', () {
    test('les codes techniques sont gardés et mis en correspondance avec les codes documentés VE, AC, CA, BQ, OD, AN', () {
      expect({for (final c in ['ACH', 'VTE', 'CAI', 'BQ', 'BQE', 'SAL', 'IMM', 'OD', 'AN', 'CL']) c: cpaCodeJournalDocumente(c, valeur: cpaCorrespondanceJournauxDefaut)},
          {'ACH': 'AC', 'VTE': 'VE', 'CAI': 'CA', 'BQ': 'BQ', 'BQE': 'BQ', 'SAL': 'OD', 'IMM': 'OD', 'OD': 'OD', 'AN': 'AN', 'CL': 'OD'});
      expect(cpaJournauxDocumentes.keys, ['VE', 'AC', 'CA', 'BQ', 'OD', 'AN']);
      expect(cpaCodeJournalDocumente('XYZ', valeur: cpaCorrespondanceJournauxDefaut), 'XYZ', reason: 'un code sans ligne reste tel quel');
      expect(cpaControlerCorrespondanceJournaux('ACH=AC ; ACH=VE'), contains('deux fois'));
      expect(cpaControlerCorrespondanceJournaux(cpaCorrespondanceJournauxDefaut), isNull);
    });
    final ecr = [
      {'numero': 'CAI-2026-00001', 'date': '2026-12-07', 'journal': 'CAI', 'compte': '571100', 'libelle': 'Encaissement; facture', 'debit': 3000, 'credit': 0, 'pieceNumero': 'FN-2026-00001'},
      {'numero': 'CAI-2026-00001', 'date': '2026-12-07', 'journal': 'CAI', 'compte': '706000', 'libelle': 'Encaissement', 'debit': 0, 'credit': 3000.5, 'tiersCode': 'P001'},
    ];
    test('le gabarit par défaut : Code journal, Date, N° pièce, N° compte, N° tiers, Libellé, Débit, Crédit ; tabulation ; date JJMMAA', () {
      final t = cpaExportSage(ecr, gabarit: cpaLireGabaritSage(cpaGabaritSageDefaut), correspondanceJournaux: cpaCorrespondanceJournauxDefaut).trim().split('\n');
      expect(t.first.split('\t'), ['Code journal', 'Date', 'N° pièce', 'N° compte', 'N° tiers', 'Libellé', 'Débit', 'Crédit']);
      expect(t[1].split('\t'), ['CA', '071226', 'FN-2026-00001', '571100', '', 'Encaissement; facture', '3000', '']);
      expect(t[2].split('\t'), ['CA', '071226', 'CAI-2026-00001', '706000', 'P001', 'Encaissement', '', '3000,50']);
    });
    test('ordre, séparateur, date, décimale et en-tête se règlent ; un gabarit illisible est refusé en le nommant', () {
      final g = cpaLireGabaritSage('colonnes=date,compte,debit ; separateur=point-virgule ; date=JJ/MM/AAAA ; decimale=point ; entete=non');
      final t = cpaExportSage(ecr, gabarit: g).trim().split('\n');
      expect(t, ['07/12/2026;571100;3000', '07/12/2026;706000;']);
      expect(cpaExportSage([ecr.first], gabarit: g).contains('"'), isFalse);
      final g2 = cpaLireGabaritSage('colonnes=libelle ; separateur=point-virgule ; entete=non');
      expect(cpaExportSage([ecr.first], gabarit: g2).trim(), '"Encaissement; facture"', reason: 'un champ qui contient le séparateur est entre guillemets');
      expect(cpaControlerGabaritSage('colonnes=journal,montant'), contains('GABARIT_SAGE_INVALIDE'));
      expect(cpaControlerGabaritSage('colonnes=journal ; date=AAAAMMJJ'), contains('format de date'));
      expect(cpaControlerGabaritSage(cpaGabaritSageDefaut), isNull);
    });
  });

  group('concordance des créances d’assurance écrites avant le référentiel', () {
    test('le solde ancien (part assurée au compte devenu celui des patients) se lit ; le reclassement le solde ; rien n’est réécrit', () {
      final anciennes = [
        {'compte': '411110', 'debit': 7000, 'credit': 0, 'origine': 'Automatique — Caisse', 'statut': 'validee'},
        {'compte': '411110', 'debit': 0, 'credit': 2000, 'origine': 'Règlement de facture mère', 'statut': 'validee'},
        {'compte': '411110', 'debit': 5000, 'credit': 0, 'origine': 'Automatique — Caisse', 'creancePatient': true, 'statut': 'brouillon'},
        {'compte': '411120', 'debit': 4000, 'credit': 0, 'origine': 'Automatique — Caisse', 'creanceAssureur': true, 'statut': 'brouillon'},
      ];
      final c = cpaConcordanceCreancesCompagnie(anciennes, comptes: const CpaComptesSyscohada());
      expect(c.soldeAncien, 5000);
      expect(c.soldeCompagnie, 4000);
      expect(c.lignesAnciennes, 2);
      final r = cpaEcrituresReclassementCreancesAnciennes(montant: c.soldeAncien, date: '2026-12-07', toutes: const [], comptes: const CpaComptesSyscohada());
      final apres = cpaConcordanceCreancesCompagnie([...anciennes, ...r], comptes: const CpaComptesSyscohada());
      expect(apres.soldeAncien, 0);
      expect(apres.soldeCompagnie, 9000);
    });
    test('les racines du tableau de bord suivent le référentiel : trésorerie 513, 515, 55 ; créance des compagnies au compte en vigueur', () {
      final r = cpaRacinesDuReferentiel(const CpaComptesSyscohada());
      expect(r.estTresorerie('513000') && r.estTresorerie('515000') && r.estTresorerie('552100') && r.estTresorerie('571100'), isTrue);
      expect(r.estClientAssurance('411120'), isTrue);
      expect(r.estClientAssurance('411110'), isFalse, reason: '411110 est désormais la créance des patients');
    });
  });
}
