// Comptabilité, compléments du 06/12/2026 : RG-10 obligatoire pour les écritures automatiques, tableau de bord par racine de compte, filtres et totaux,
// exports, grand livre auxiliaire, balances à colonnes, balance âgée des fournisseurs, analytique par service, registre de l'AIB, compte de trésorerie par mode.
// Les cas chiffrés sont dans `test/vecteurs/comptabilite_v2.json` (écrits pour le domaine : la maquette ne porte pas ces règles).
import 'dart:convert';
import 'dart:io';

import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

typedef F = Map<String, Object?>;

void main() {
  final v = (jsonDecode(File('test/vecteurs/comptabilite_v2.json').readAsStringSync()) as Map).cast<String, Object?>();
  List<F> l(Object? x) => [for (final e in (x as List)) (e as Map).cast<String, Object?>()];
  final ecritures = l(v['ecritures']);
  final comptes = l(v['comptes']);
  final att = (v['attendu'] as Map).cast<String, Object?>();

  group('RG-10 : une écriture automatique déséquilibrée est refusée, nommée', () {
    test('un lot équilibré passe ; l\'écart se lit par pièce', () {
      expect(cpaRefusEquilibreAuto(ecritures.where((e) => e['numero'] != 'OD-2026-00009')), isNull);
      expect(cpaEcartsParPiece(ecritures), {'OD-2026-00009': 500.0});
    });
    test('un lot déséquilibré lève le refus avec son code, son motif et son geste', () {
      expect(
          () => cpaExigerEquilibre(ecritures, origine: 'Écriture de caisse'),
          throwsA(isA<CpaRefusEquilibre>()
              .having((r) => r.code, 'code', 'ECRITURE_DESEQUILIBREE')
              .having((r) => r.motif, 'motif', allOf(contains('Écriture de caisse'), contains('OD-2026-00009')))
              // Aucun sigle RG-xx à l'écran (garde-fou du 23/11/2026) : le geste dit la règle en clair.
              .having((r) => r.geste, 'geste', contains('le total des débits doit égaler celui des crédits'))));
    });
    test('l\'équilibre se juge au centime, et un brouillon déséquilibré se signale', () {
      expect(cpaEcartsParPiece([{'numero': 'A', 'debit': 0.1, 'credit': 0}, {'numero': 'A', 'debit': 0.2, 'credit': 0}, {'numero': 'A', 'debit': 0, 'credit': 0.3}]), isEmpty);
      expect(cpaPiecesDesequilibrees(ecritures), {'OD-2026-00009'});
    });
  });

  group('tableau de bord : racines de compte, brouillons exclus, assureurs séparés', () {
    final t = cpaTableauDeBord(ecritures);
    final a = (att['tableauDeBord'] as Map).cast<String, Object?>();
    test('les indicateurs sans les brouillons', () {
      expect(t.tresorerie, a['tresorerie']);
      expect(t.chiffreAffaires, a['chiffreAffaires']);
      expect(t.charges, a['charges']);
      expect(t.clientsPatients, a['clientsPatients']);
      expect(t.clientsAssurances, a['clientsAssurances']);
      expect(t.clients, (a['clientsPatients'] as num) + (a['clientsAssurances'] as num));
      expect(t.fournisseurs, a['fournisseurs']);
      expect(t.nbEcritures, a['nbEcritures']);
      expect(t.brouillons, a['brouillons']);
      expect(t.brouillonsDesequilibres, 1);
      expect(t.equilibre, isTrue, reason: 'le brouillon déséquilibré ne compte pas');
    });
    test('avec les brouillons, le déséquilibre du brouillon paraît', () {
      final b = cpaTableauDeBord(ecritures, avecBrouillons: true);
      expect(b.equilibre, isFalse);
      expect(b.ecart, 500);
      expect(b.nbEcritures, ecritures.length);
    });
  });

  group('écritures : filtres, totaux, exports', () {
    test('fourchette de comptes', () {
      expect(cpaBorneCompte('41', haute: false), '410000');
      expect(cpaBorneCompte('41', haute: true), '419999');
      final sel = ecritures.where((e) => cpaRetientEcriture(e, const CpaFiltreEcritures(compteDe: '40', compteA: '41'))).toList();
      expect(sel.map((e) => e['compte']).toSet(), {'401000', '401110', '411000', '411110'});
    });
    test('montant, pièce ou code MECeF, tiers, lettrage', () {
      int nb(CpaFiltreEcritures f) => ecritures.where((e) => cpaRetientEcriture(e, f, tiersDe: (x) => x['compte'] == '411110' ? 'NSIA' : '', codeMecefDe: (x) => x['pieceNumero'] == 'FN-1' ? 'MECEF-ABC' : '')).length;
      expect(nb(const CpaFiltreEcritures(montantMin: 10000)), att['nbMontantMin10000']);
      expect(nb(const CpaFiltreEcritures(montantMin: 1000, montantMax: 3000)), att['nbMontant1000a3000']);
      expect(nb(const CpaFiltreEcritures(piece: 'mecef-abc')), 2);
      expect(nb(const CpaFiltreEcritures(piece: 'VTE-2026-00001')), 3);
      expect(nb(const CpaFiltreEcritures(tiers: 'nsia')), 1);
      expect(nb(const CpaFiltreEcritures(lettrage: 'lettrees')), 2);
      expect(nb(const CpaFiltreEcritures(lettrage: 'non_lettrees')), ecritures.length - 2);
    });
    test('totaux recalculés sur la sélection', () {
      final t = cpaTotauxEcritures(ecritures.where((e) => e['journal'] == 'OD'));
      expect((t.debit, t.credit, t.ecart), (1500.0, 1000.0, 500.0));
    });
    test('FEC : dix-huit colonnes, dates AAAAMMJJ, montants à virgule, date de validation des seules validées', () {
      final csv = cpaExportFec(ecritures, comptes: comptes).trim().split('\n');
      expect(csv.first.split(';'), cpaColonnesFec);
      expect(cpaColonnesFec, hasLength(18));
      expect(csv, hasLength(ecritures.length + 1));
      expect(csv[1], 'VTE;Journal des ventes;VTE-2026-00001;20260105;411000;Clients — Patients;;;FN-1;20260105;Facture FN-1;2000,00;0,00;A;;20260105;;');
      final brouillon = cpaLignesFec(ecritures).firstWhere((x) => x['EcritureNum'] == 'OD-2026-00009');
      expect(brouillon['ValidDate'], '');
    });
    test('Sage Saari : colonnes proposées, marquées à valider par le comptable', () {
      expect(cpaMentionSageAValider, contains('à valider par le comptable'));
      final x = cpaLignesSageAValider(ecritures).first;
      expect(x.keys, cpaColonnesSageAValider);
      expect(x['Date'], '05/01/2026');
    });
  });

  group('grand livre auxiliaire et balances', () {
    final index = cpaIndexTiers(factures: l(v['factures']), facturesFournisseurs: l(v['facturesFournisseurs']));
    String tiers(F e) => cpaTiersDeLigne(e, index);
    test('le tiers d\'une ligne vient de sa pièce : patient ou assureur selon le compte, fournisseur', () {
      expect(tiers(ecritures[0]), 'DUPONT Awa');
      expect(tiers(ecritures.firstWhere((e) => e['compte'] == '411110')), 'NSIA');
      expect(tiers(ecritures.firstWhere((e) => e['compte'] == '401110')), 'Grossiste A');
      expect(tiers(ecritures.firstWhere((e) => e['compte'] == '706000')), '', reason: 'un compte de produit n\'a pas de tiers');
    });
    test('auxiliaire : un groupe par tiers, solde progressif, non lettrées', () {
      final g = cpaGrandLivreAuxiliaire(ecritures, tiersDe: tiers, compteDe: '40', compteA: '41');
      expect(g.map((x) => x.tiers), att['auxiliaireTiers']);
      final dupont = g.firstWhere((x) => x.tiers == 'DUPONT Awa');
      expect(dupont.solde, 0);
      expect(dupont.lignes.last['soldeProgressif'], 0);
      final nl = cpaGrandLivreAuxiliaire(ecritures, tiersDe: tiers, compteDe: '41', compteA: '41', nonLettrees: true);
      expect(nl.any((x) => x.tiers == 'DUPONT Awa'), isFalse);
    });
    test('fourchette : tri par compte puis date, solde remis à zéro à chaque compte', () {
      final g = cpaGrandLivreFourchette(ecritures, compteDe: '57', compteA: '57');
      expect(g.map((x) => x['soldeProgressif']), att['soldesProgressifs571']);
    });
    test('balance à colonnes : ouverture (à-nouveaux et antérieur), mouvements, cumuls, soldes ; brouillons exclus ; masquer les soldés', () {
      final b = cpaBalanceColonnes(comptes, ecritures);
      final c571 = b.firstWhere((x) => x.num == '571000');
      expect((c571.ouvertureDebit, c571.mouvementDebit, c571.mouvementCredit, c571.cumulDebit, c571.soldeDebiteur), (10000.0, 2000.0, 3000.0, 12000.0, 9000.0));
      expect(b.any((x) => x.num == '658000'), isFalse, reason: 'le compte ne porte qu\'un brouillon');
      expect(b.fold<double>(0, (a, x) => a + x.soldeDebiteur), b.fold<double>(0, (a, x) => a + x.soldeCrediteur));
      expect(cpaBalanceColonnes(comptes, ecritures, masquerSoldes: true).any((x) => x.num == '411000'), isFalse);
      final p = cpaBalanceColonnes(comptes, ecritures, du: '2026-02-01').firstWhere((x) => x.num == '571000');
      expect((p.ouvertureDebit, p.mouvementDebit, p.mouvementCredit), (12000.0, 0.0, 3000.0));
    });
    test('balance âgée des fournisseurs : non échu, retards par tranche, échéance non renseignée ; une facture payée ne compte pas', () {
      final t = cpaBalanceAgeeFournisseurs(l(v['facturesFournisseurs']), DateTime(2026, 3, 1));
      expect([for (final x in t) (x.libelle, x.nb, x.montant)], [
        ('Non échu', 1, 5000.0),
        ('Échu depuis moins de 30 jours', 1, 3000.0),
        ('Échu depuis 30 à 60 jours', 0, 0.0),
        ('Échu depuis 60 à 90 jours', 0, 0.0),
        ('Échu depuis plus de 90 jours', 1, 700.0),
        ('Échéance non renseignée', 1, 900.0),
      ]);
    });
  });

  group('analytique : recettes par service de ligne, clés de répartition, marge', () {
    final recettes = cpaRecettesParService(l(v['factures']), (ligne, f) => '${ligne['service']}', exercice: 2026);
    test('chaque LIGNE va à son service ; proforma et archives écartés', () {
      expect([for (final r in recettes) (r.service, r.recettes, r.lignes)], [('Laboratoire', 3000.0, 2), ('Bloc', 2000.0, 1), ('Kinésithérapie', 400.0, 1)]);
    });
    test('une clé se contrôle : somme à 100, centres d\'exploitation connus', () {
      final centres = l(v['centres']);
      expect(cpaControlerCleRepartition({'labo': 60, 'bloc': 40}, centres), isNull);
      expect(cpaControlerCleRepartition({'labo': 60, 'bloc': 30}, centres), contains('CLE_REPARTITION_INVALIDE'));
      expect(cpaControlerCleRepartition({'labo': 60, 'direction': 40}, centres), contains('CLE_REPARTITION_INVALIDE'));
    });
    test('marge = recettes − charges directes − charges indirectes réparties ; ce qui ne se répartit pas est rendu à part', () {
      final m = cpaMargesParCentre(centres: l(v['centres']), ecritures: l(v['ecrituresAnalytiques']), recettes: recettes);
      expect([for (final c in m.centres) (c.code, c.recettes, c.chargesDirectes, c.chargesIndirectes, c.marge, c.taux)], [
        ('labo', 3000.0, 1000.0, 600.0, 1400.0, 47),
        ('bloc', 2000.0, 500.0, 400.0, 1100.0, 55),
      ]);
      expect(m.supportNonReparti, 250);
      expect(m.chargesSansCentre, 80);
      expect(m.recettesNonRattachees, [(service: 'Kinésithérapie', recettes: 400.0)]);
    });
  });

  group('registre de l\'AIB : taux saisis, à reverser et déductible, tous flux', () {
    final reg = cpaRegistreAib(facturesFournisseurs: l(v['facturesFournisseurs']), facturesTiers: l(v['facturesTiers']), bulletins: l(v['bulletins']));
    test('une ligne par opération ; l\'AIB retenu par un assureur est DÉDUCTIBLE (AIB subi), celui que la clinique ajoute est à reverser', () {
      expect([for (final x in reg) (x['flux'], x['type'], x['montant'], x['taux'])], [
        ('Retenue sur salaire', 'a_reverser', 6250, 2.5),
        ('AIB ajouté à une facture à un tiers payeur', 'a_reverser', 1000, 1),
        ('AIB retenu par un assureur', 'deductible', 3000, 3),
        ('AIB facturé par un fournisseur', 'deductible', 500, 5),
        ('Retenue sur prestation de service', 'a_reverser', 150, 1.5),
      ]);
    });
    test('filtres : mois, type, tiers ou IFU, taux saisi', () {
      expect(cpaFiltrerRegistreAib(reg, mois: '2026-02'), hasLength(3));
      expect(cpaFiltrerRegistreAib(reg, type: cpaAibDeductible), hasLength(2));
      expect(cpaFiltrerRegistreAib(reg, tiers: '3202600000001'), hasLength(2));
      expect(cpaFiltrerRegistreAib(reg, taux: '2,5'), hasLength(1));
    });
    test('état déclaratif mensuel : deux totaux séparés, jamais compensés', () {
      final e = cpaEtatAibMensuel(reg, '2026-02');
      expect((e.totalAReverser, e.totalDeductible), (7250, 3000));
    });
    test('attestation individuelle : les seules retenues opérées sur le tiers', () {
      expect(cpaAttestationRetenueAib(reg, 'grossiste a', exercice: 2026).map((x) => x['montant']), [150]);
    });
    test('paiement comptabilisé : pièce équilibrée en brouillon, journal de la trésorerie, refus nommés', () {
      final p = cpaEcrituresReversementAib(mois: '2026-02', montant: 7250, date: '2026-03-10', compteRetenu: '447200', compteTresorerie: '521100', toutes: ecritures, reference: 'Q-1');
      expect(p, hasLength(2));
      expect(cpaEcartsParPiece(p), isEmpty);
      expect((p[0]['compte'], p[0]['debit'], p[1]['compte'], p[1]['credit'], p[0]['journal'], p[0]['statut']), ('447200', 7250, '521100', 7250, 'BQE', 'brouillon'));
      expect(p[0]['numero'], 'BQE-2026-00001');
      expect(cpaAibDejaReverse(p, '2026-02'), 7250);
      expect(cpaJournalDuReglement('571100'), 'CAI');
      expect(cpaJournalDuReglement('585000'), 'OD');
      expect(() => cpaEcrituresReversementAib(mois: '2026-02', montant: 0, date: '2026-03-10', compteRetenu: '447200', compteTresorerie: '521100', toutes: const []),
          throwsA(isA<CpaRefus>().having((r) => r.message, 'message', contains('AIB_REVERSEMENT_MONTANT'))));
      expect(() => cpaEcrituresReversementAib(mois: '2026-02', montant: 10, date: '2026-03-10', compteRetenu: '', compteTresorerie: '521100', toutes: const []),
          throwsA(isA<CpaRefus>().having((r) => r.message, 'message', contains('AIB_REVERSEMENT_COMPTE'))));
    });
  });

  group('compte de trésorerie par mode de règlement', () {
    test('le défaut suit le référentiel SYSCOHADA du 07/12/2026 (à valider par le comptable) : un compte par mode, « * » pour les autres', () {
      const attendus = {'especes': '571100', 'cheque': '513000', 'tpe': '515000', 'mobile_money': '552000', 'mtn': '552100', 'moov': '552200', 'celtiis': '552300', 'virement': '521100', 'inconnu': '521100'};
      for (final e in attendus.entries) {
        expect(cpaCompteTresorerieDuMode(cpaComptesTresorerieParModeDefaut, e.key), e.value, reason: e.key);
      }
      expect(cpaCompteTresorerieDuMode(null, 'cheque'), '521100', reason: 'sans réglage lisible : le compte des modes sans ligne');
    });
    test('une ligne propre prime, « * » sert aux autres ; le paramètre est défini avec ce défaut', () {
      const reglage = 'especes=571000; Chèque=521100 ; *=521000';
      expect(cpaCompteTresorerieDuMode(reglage, 'especes'), '571000');
      expect(cpaCompteTresorerieDuMode(reglage, 'cheque'), '521100');
      expect(cpaCompteTresorerieDuMode(reglage, 'virement'), '521000');
      final d = definitionsParametres.firstWhere((d) => d.cle == cpaCleComptesTresorerieParMode);
      expect(d.defaut, cpaComptesTresorerieParModeDefaut);
    });
    test('une saisie illisible ou un compte hors classe 5 est refusé en le nommant', () {
      expect(cpaControlerComptesTresorerieParMode('especes=571000; *=521000', comptes: comptes), isNull);
      expect(cpaControlerComptesTresorerieParMode('especes 571000'), contains('COMPTE_TRESORERIE_MODE_INVALIDE'));
      expect(cpaControlerComptesTresorerieParMode('especes=411000'), contains('classe 5'));
      expect(cpaControlerComptesTresorerieParMode('especes=572000', comptes: comptes), contains('plan comptable actif'));
    });
  });
}
