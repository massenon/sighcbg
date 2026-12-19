// PHARMACIE & STOCKS, décisions de la Direction du 06/12/2026 : journal des mouvements inaltérable, correction par mouvement inverse, écriture comptable équilibrée
// d'une perte et d'un écart d'inventaire (RG-10), PAMP = prix de cession immédiat, registre de la dispensation, client libre, filtres du suivi des ventes.
// Recette de la Direction : reçu à 1 200 → cédé à 1 200 ; lots 03/2027 et 11/2027 → 03/2027 sort ; mouvement non modifiable ; casse → sortie + écriture équilibrée.
import 'dart:convert';
import 'dart:io';

import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

typedef F = Map<String, Object?>;

const _instant = '2026-12-06T09:00:00.000';

String? codeRefus(void Function() f) {
  try {
    f();
    return null;
  } on StkRefus catch (e) {
    expect(e.motif, isNotEmpty);
    expect(e.geste, isNotEmpty, reason: 'un refus se nomme : code, motif ET geste (${e.code})');
    return e.code;
  }
}

void main() {
  final produit = <String, Object?>{'id': 'P1', 'code': 'AMOX500', 'designation': 'Amoxicilline 500 mg', 'stockGros': 40, 'stockDetail': 10, 'stock': 50, 'cump': 1200, 'prixAchat': 1100};
  final mvt = <String, Object?>{
    'id': 'MVT1', 'reference': 'M000010', 'date': '2026-12-05', 'produitId': 'P1', 'produit': 'Amoxicilline 500 mg', 'type': 'entree', 'quantite': 6, 'stockType': 'gros', //
    'justificatif': 'BL-12', 'utilisateur': 'Magasinier',
  };
  // Référentiel SYSCOHADA (07/12/2026, à valider par le comptable) : perte de stock en 603 (ou 658), jamais en perte sur créance ; le plan porte les comptes en vigueur.
  final plan = [
    {'num': stkComptesStock()!.charge, 'statut': 'actif'},
    {'num': stkComptesStock(origine: 'ecart_inventaire')!.charge, 'statut': 'actif'},
    {'num': stkComptesStock()!.stock, 'statut': 'actif'},
  ];

  group('zéro décalage : le PAMP est le prix de cession', () {
    test('reçu à 1 200 → cédé à 1 200, et la version de prix d’achat posée vaut 1 200', () {
      final apres = {...produit, 'stock': 0, 'cump': 0};
      final pamp = stkPampApresEntree(apres, 10, 1200);
      expect(pamp, 1200);
      final recu = {...produit, 'cump': pamp};
      expect(stkPrixAchat(recu), 1200);
      expect(stkValeurVente(recu, 3), 3600);
      expect(stkPampVersion(recu), 1200, reason: 'la pièce de caisse lit la version au PAMP');
      expect(stkPampVersion({...produit, 'cump': 1199.6}), 1200, reason: 'francs entiers');
      expect(stkPampVersion({...produit, 'cump': null}), isNull, reason: 'sans PAMP, rien n’est posé (jamais un zéro)');
      expect(stkMotifVersionPamp('BL-1'), contains('BL-1'));
    });

    test('FEFO : lots 03/2027 et 11/2027 → 03/2027 sort en premier', () {
      final lots = [
        {'id': 'L2', 'produitId': 'P1', 'numeroLot': 'B', 'datePeremption': '2027-11-30', 'quantiteRestante': 10},
        {'id': 'L1', 'produitId': 'P1', 'numeroLot': 'A', 'datePeremption': '2027-03-31', 'quantiteRestante': 10},
      ];
      final parts = stkAllouerFefo('P1', 4, lots, '2026-12-06');
      expect(parts.first.lot!['numeroLot'], 'A');
      expect(parts.first.quantite, 4);
    });
  });

  test('transfert de 10 boîtes : gros −10 à l’expédition, détail +10 à la réception (par une autre personne)', () {
    final bon = {
      'id': 'TRF1', 'reference': 'TR-00001', 'statutTransfert': 'brouillon', 'creePar': 'Magasinier', //
      'lignes': [{'produitId': 'P1', 'produit': 'Amoxicilline 500 mg', 'quantite': 10, 'unite': 'Boîte'}],
    };
    final e = stkExpedierTransfert(bon: bon, produits: [produit], mouvementsExistants: const [], instant: _instant, utilisateur: 'Magasinier', utilisateurId: 'U1');
    final p1 = {...produit, for (final x in e.produits) if (x.id == 'P1') ...x.patch};
    expect(p1['stockGros'], 30);
    expect(p1['stockDetail'], 10, reason: 'le détail ne monte qu’à la réception');
    final b1 = {...bon, ...e.bonPatch};
    expect(codeRefus(() => stkReceptionnerTransfert(bon: b1, produits: [p1], mouvementsExistants: e.mouvements, instant: _instant, utilisateur: 'Magasinier', utilisateurId: 'U1')),
        'DOUBLE_VALIDATION');
    final r = stkReceptionnerTransfert(bon: b1, produits: [p1], mouvementsExistants: e.mouvements, instant: _instant, utilisateur: 'Pharmacien', utilisateurId: 'U2');
    final p2 = {...p1, for (final x in r.produits) if (x.id == 'P1') ...x.patch};
    expect(p2['stockGros'], 30);
    expect(p2['stockDetail'], 20);
  });

  group('journal des mouvements inaltérable', () {
    test('une modification du contenu est refusée en nommant ; une annotation passe', () {
      final refus = stkGardeMouvement('modifier', {...mvt, 'quantite': 7}, mvt);
      expect(refus, startsWith(stkCodeMouvementInalterable));
      expect(refus, contains('quantite'));
      expect(stkGardeMouvement('modifier', {...mvt, 'justificatif': 'autre'}, mvt), isNotNull);
      expect(stkGardeMouvement('modifier', {...mvt, 'statutPerte': 'validee', 'validePar': 'X'}, mvt), isNull, reason: 'la validation d’une perte est une annotation');
      expect(stkGardeMouvement('modifier', {...mvt, 'quantite': 6.0}, mvt), isNull, reason: '6 et 6.0 sont la même quantité');
    });

    test('un archivage est refusé, sauf l’annulation du geste qui vient de l’écrire ; une insertion passe', () {
      expect(stkGardeMouvement('archiver', mvt, mvt), startsWith(stkCodeMouvementInalterable));
      expect(stkGardeMouvement('archiver', mvt, mvt, annulationDuGeste: true), isNull);
      expect(stkGardeMouvement('inserer', mvt, null), isNull);
    });

    test('la correction écrit le mouvement inverse tracé et restitue le stock du dépôt', () {
      final c = stkCorrigerMouvement(mouvement: mvt, produit: produit, mouvementsExistants: [mvt], motif: 'Quantité saisie deux fois', instant: _instant, utilisateur: 'Pharmacien');
      expect(c.mouvement['type'], 'sortie');
      expect(c.mouvement['quantite'], 6);
      expect(c.mouvement['stockType'], 'gros');
      expect(c.mouvement['corrige'], 'M000010');
      expect('${c.mouvement['justificatif']}', contains('Correction de M000010'));
      expect(c.mouvement['reference'], isNot('M000010'));
      expect(c.marque['corrigePar'], c.mouvement['reference']);
      expect(c.produit!.patch, {'stockGros': 34, 'stock': 44});
      expect(c.produit!.avant, {'stockGros': 40, 'stock': 50});
      expect(stkGardeMouvement('modifier', {...mvt, ...c.marque}, mvt), isNull, reason: 'la marque de correction est une annotation');
    });

    test('refus nommés de la correction', () {
      String? essai(F m, {F? p, Object? motif = 'motif'}) =>
          codeRefus(() => stkCorrigerMouvement(mouvement: m, produit: p ?? produit, mouvementsExistants: const [], motif: motif, instant: _instant, utilisateur: 'X'));
      expect(essai(mvt, motif: ''), 'MOTIF_CORRECTION_ABSENT');
      expect(essai({...mvt, 'corrigePar': 'M000011'}), 'MOUVEMENT_DEJA_CORRIGE');
      expect(essai({...mvt, 'corrige': 'M000009'}), 'CORRECTION_NON_PERMISE');
      expect(essai({...mvt, 'type': 'transfert'}), 'CORRECTION_NON_PERMISE');
      expect(essai({...mvt, 'type': 'inventaire'}), 'CORRECTION_NON_PERMISE');
      expect(essai({...mvt, 'quantite': 41}), 'STOCK_INSUFFISANT', reason: 'RG-03 : l’inverse d’une entrée ne rend pas le stock négatif');
      final sortie = stkCorrigerMouvement(
          mouvement: {...mvt, 'type': 'casse', 'stockType': 'detail', 'quantite': 2}, produit: produit, mouvementsExistants: const [], motif: 'm', instant: _instant, utilisateur: 'X');
      expect(sortie.mouvement['type'], 'entree');
      expect(sortie.produit!.patch, {'stockDetail': 12, 'stock': 52});
      final e20 = stkCorrigerMouvement(mouvement: mvt, produit: produit, mouvementsExistants: const [], motif: 'm', instant: _instant, utilisateur: 'X', avecStock: false);
      expect(e20.produit, isNull, reason: 'un mouvement saisi au registre (E20) n’a pas bougé le stock : sa correction non plus');
    });
  });

  group('écriture comptable équilibrée (RG-10)', () {
    final casse = <String, Object?>{
      'id': 'MVT9', 'reference': 'M000020', 'date': '2026-12-06', 'produitId': 'P1', 'produit': 'Amoxicilline 500 mg', 'type': 'casse', 'quantite': 2, 'stockType': 'detail', //
      'motifPerte': 'casse', 'statutPerte': 'validee',
    };

    test('casse validée → une charge de 2 × PAMP, écrite en pièce équilibrée sur les comptes de l’automatisation', () {
      final impact = stkImpactPerte(casse, [produit])!;
      expect(impact.montant, 2400);
      expect(impact.sens, 'charge');
      final c = stkComptesStock()!;
      final ecr = stkEcrituresImpact(impact: impact, comptes: plan, ecritures: const [], pieceId: 'MVT9', saisiPar: 'Pharmacien');
      expect(ecr.length, 2);
      expect(cpaEcartsParPiece(ecr), isEmpty, reason: 'débit = crédit');
      final debit = ecr.firstWhere((l) => (l['debit'] as num) > 0), credit = ecr.firstWhere((l) => (l['credit'] as num) > 0);
      expect(debit['compte'], c.charge);
      expect(credit['compte'], c.stock);
      expect(ecr.every((l) => l['journal'] == c.journal && l['pieceNumero'] == 'M000020' && l['statut'] == 'brouillon'), isTrue);
      expect(codeRefus(() => stkEcrituresImpact(impact: impact, comptes: plan, ecritures: ecr)), 'ECRITURE_DEJA_PASSEE', reason: 'idempotente par pièce');
      expect(codeRefus(() => stkEcrituresImpact(impact: impact, comptes: const [{'num': '411000'}], ecritures: const [])), 'COMPTE_ABSENT_DU_PLAN');
    });

    test('inventaire : manquants au débit de la charge, excédents à l’inverse ; chaque pièce équilibrée', () {
      final inv = {
        'reference': 'INV-0002', 'date': '2026-12-06', 'magasin': 'detail',
        'lignes': [
          {'ecart': -2, 'cump': 1200, 'valeur': -2400},
          {'ecart': 1, 'cump': 500, 'valeur': 500},
        ],
      };
      final impacts = stkImpactInventaire(inv);
      expect(impacts.length, 2);
      var tout = <F>[];
      for (final i in impacts) {
        tout = [...tout, ...stkEcrituresImpact(impact: i, comptes: plan, ecritures: tout)];
      }
      expect(cpaEcartsParPiece(tout), isEmpty);
      final c = stkComptesStock()!;
      final excedent = tout.where((l) => l['sensStock'] == 'produit').toList();
      expect(excedent.firstWhere((l) => (l['debit'] as num) > 0)['compte'], c.stock);
      expect(excedent.firstWhere((l) => (l['credit'] as num) > 0)['compte'], c.charge);
      expect({for (final l in tout) l['numero']}.length, 2, reason: 'deux pièces numérotées à la suite');
    });
  });

  group('dispensation', () {
    test('le registre : à délivrer, partiel, délivré ; une ordonnance non réglée n’y paraît pas ; un bon M10 est délivré', () {
      final ords = [
        {'id': 'O1', 'numero': 'ORD-1', 'date': '2026-12-01', 'statutPaiement': 'soldee', 'medicaments': [{'produitId': 'P1'}]},
        {'id': 'O2', 'numero': 'ORD-2', 'date': '2026-12-02', 'statutPaiement': 'soldee', 'medicaments': [{'produitId': 'P1', 'delivreLe': 'x'}, {'produitId': 'P2'}]},
        {'id': 'O3', 'numero': 'ORD-3', 'date': '2026-12-03', 'statutPaiement': 'soldee', 'statutDispensation': 'servie', 'medicaments': [{'produitId': 'P1', 'delivreLe': 'x'}]},
        {'id': 'O4', 'numero': 'ORD-4', 'date': '2026-12-04', 'statutPaiement': 'en_attente', 'medicaments': [{'produitId': 'P1'}]},
      ];
      final bons = [
        {'id': 'B1', 'numero': 'BPP-1', 'date': '2026-12-05', 'beneficiaire': 'Agent', 'lignes': [{'nature': 'produit', 'refId': 'P1'}]},
        {'id': 'B2', 'numero': 'BPP-2', 'date': '2026-12-05', 'beneficiaire': 'Agent', 'lignes': [{'nature': 'acte'}]},
      ];
      final r = stkRegistreDispensation(ordonnances: ords, factures: [{'ordonnanceId': 'O1', 'numero': 'FAC-1', 'statutPaiement': 'soldee', 'numeroMecef': 'MECEF-1'}], bonsM10: bons);
      final etats = {for (final x in r) x['reference']: x['etat']};
      expect(etats, {'ORD-1': 'a_delivrer', 'ORD-2': 'partiel', 'ORD-3': 'total', 'BPP-1': 'total'});
      expect(r.firstWhere((x) => x['reference'] == 'ORD-1')['mecef'], 'MECEF-1');
      expect(stkLibelleEtatDispensation('total'), 'Délivré');
    });
  });

  group('client libre', () {
    test('les lignes de la pièce sont au PAMP ; refus nommés', () {
      final l = stkLignesClientLibre({'lignes': [{'produitId': 'P1', 'quantite': 2}]}, [produit]);
      expect(l.single['prixUnitaire'], 1200);
      expect(l.single['montant'], 2400);
      expect(codeRefus(() => stkLignesClientLibre({'lignes': []}, [produit])), 'VENTE_VIDE');
      expect(codeRefus(() => stkLignesClientLibre({'lignes': [{'produitId': 'X', 'quantite': 1}]}, [produit])), 'PRODUIT_INCONNU');
      expect(codeRefus(() => stkLignesClientLibre({'lignes': [{'produitId': 'P1', 'quantite': 1}]}, [{...produit, 'cump': null, 'prixAchat': null}])), 'PRIX_A_VALORISER');
      expect(codeRefus(() => stkLignesClientLibre({'lignes': [{'produitId': 'P1', 'quantite': 11}]}, [produit])), 'STOCK_INSUFFISANT');
    });
  });

  group('suivi des ventes', () {
    test('filtres : circuit, compagnie, produit, dispensateur, période', () {
      final lignes = [
        {'produitId': 'P1', '_circuit': 'client_libre', '_compagnie': 'Particulier', '_dispensateur': 'A', '_date': '2026-12-01'},
        {'produitId': 'P2', '_circuit': 'assure_m9', '_compagnie': 'Assureur X', '_dispensateur': 'B', '_date': '2026-12-05'},
      ];
      expect(stkFiltrerLignesVentes(lignes, circuit: 'client_libre').length, 1);
      expect(stkFiltrerLignesVentes(lignes, compagnie: 'assureur x').single['produitId'], 'P2');
      expect(stkFiltrerLignesVentes(lignes, produit: 'P1').length, 1);
      expect(stkFiltrerLignesVentes(lignes, dispensateur: 'B').length, 1);
      expect(stkFiltrerLignesVentes(lignes, du: '2026-12-02').single['produitId'], 'P2');
      expect(stkFiltrerLignesVentes(lignes, au: '2026-12-02').single['produitId'], 'P1');
    });
  });

  group('annulation d’une dotation du personnel M10 (vecteur stock_v3_dotation.json)', () {
    final v = (jsonDecode(File('test/vecteurs/stock_v3_dotation.json').readAsStringSync()) as Map).cast<String, Object?>();
    List<F> l(Object? o) => [for (final x in o! as List) (x as Map).cast<String, Object?>()];
    final instant = '${v['instant']}';
    final att = (v['attendu']! as Map).cast<String, Object?>();
    List<F> appl(List<F> fiches, Iterable<({Object? id, F patch, F avant})> c) => [for (final f in fiches) {...f, for (final x in c) if (x.id == f['id']) ...x.patch}];

    test('sortie FEFO puis annulation : chaque lot d’origine retrouve sa quantité, mouvement inverse horodaté, mouvement initial seulement annoté', () {
      var produits = l(v['produits']), lots = l(v['lots']);
      final s = stkSortieDotationPersonnel(
          lignes: l(v['dotation']), produits: produits, lots: lots, mouvementsExistants: const [], beneficiaire: 'Agent', justificatif: 'Bon M10 BPP-1', instant: instant, utilisateur: 'Pharmacien');
      produits = appl(produits, s.produits);
      lots = appl(lots, s.lots);
      final a1 = (att['apresSortie']! as Map).cast<String, Object?>();
      expect(produits.single['stockDetail'], a1['stockDetail']);
      expect({for (final x in lots) x['id']: x['quantiteRestante']}, a1['lots']);
      final sorties = [for (final (i, m) in s.mouvements.indexed) {...m, 'id': 'MV$i'}];
      final a = stkAnnulerDotationPersonnel(
          sorties: sorties, produits: produits, lots: lots, mouvementsExistants: sorties, motif: 'Bon annulé', instant: instant, utilisateur: 'Pharmacien');
      produits = appl(produits, a.produits);
      lots = appl(lots, a.lots);
      final a2 = (att['apresAnnulation']! as Map).cast<String, Object?>();
      expect(produits.single['stockDetail'], a2['stockDetail']);
      expect({for (final x in lots) x['id']: x['quantiteRestante']}, a2['lots']);
      expect(a.mouvements.length, a2['mouvements']);
      expect(a.mouvements.every((m) => m['typeLabel'] == a2['typeLabel'] && m['type'] == 'entree' && m['horodatage'] == instant), isTrue);
      expect(a.valeur, a2['valeur']);
      for (final mk in a.marques) {
        final avant = sorties.firstWhere((x) => x['id'] == mk.id);
        expect(stkGardeMouvement('modifier', {...avant, ...mk.patch}, avant), isNull, reason: 'l’annotation ne touche pas le contenu');
      }
      final annotees = [for (final m in sorties) {...m, ...a.marques.firstWhere((x) => x.id == m['id']).patch}];
      expect(codeRefus(() => stkAnnulerDotationPersonnel(sorties: annotees, produits: produits, lots: lots, mouvementsExistants: annotees, motif: 'x', instant: instant, utilisateur: 'X')),
          'DOTATION_DEJA_ANNULEE');
      expect(codeRefus(() => stkAnnulerDotationPersonnel(sorties: sorties, produits: produits, lots: lots, mouvementsExistants: sorties, motif: '', instant: instant, utilisateur: 'X')),
          'MOTIF_ANNULATION_ABSENT');
      expect(codeRefus(() => stkAnnulerDotationPersonnel(sorties: const [], produits: produits, lots: lots, mouvementsExistants: const [], motif: 'x', instant: instant, utilisateur: 'X')),
          'DOTATION_VIDE');
      expect(codeRefus(() => stkAnnulerDotationPersonnel(sorties: sorties, produits: produits, lots: const [], mouvementsExistants: sorties, motif: 'x', instant: instant, utilisateur: 'X')),
          'LOT_ORIGINE_INCONNU');
    });
  });
}
