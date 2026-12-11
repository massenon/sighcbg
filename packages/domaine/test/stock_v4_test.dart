// PHARMACIE & ACHATS, spécification de la Direction du 08/12/2026 (29 écrans) : les règles ajoutées après l'analyse `docs/prd/ANALYSE-PHARMACIE-ACHATS-2026-12-08.md`.
// Un essai par critère de recette appliqué : code d'article unique (archivés compris), tableau de bord = point du stock valorisé, niveau de stock, chaîne du froid,
// prix de cession par catégorie (RG-02 pour le médicament, prix validé pour les autres articles), import rejetant une péremption dépassée et une quantité négative,
// écarts d'inventaire, échéance dépassée d'une facture fournisseur. Données fictives.
import 'dart:convert';
import 'dart:io';

import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

typedef F = Map<String, Object?>;

void main() {
  final v = jsonDecode(File('test/vecteurs/stock_v4.json').readAsStringSync()) as Map<String, Object?>;
  final produits = [for (final p in v['produits'] as List) (p as Map).cast<String, Object?>()];
  final emplacements = [for (final e in v['emplacements'] as List) (e as Map).cast<String, Object?>()];
  final att = (v['attendu'] as Map).cast<String, Object?>();
  F par(String id) => produits.firstWhere((p) => p['id'] == id);

  group('intégrité du référentiel', () {
    test('un code ne désigne qu’un article, archivés compris ; l’article corrigé garde son code', () {
      for (final c in att['codesRefuses'] as List) {
        final r = stkRefusCodeProduit(c[0], produits, idCourant: c[1]);
        expect(r?.code, c[2], reason: 'code ${c[0]}');
        if (r != null) {
          expect(r.motif, isNotEmpty);
          expect(r.geste, isNotEmpty, reason: 'un refus se nomme : code, motif, geste');
        }
      }
    });
  });

  group('valeur du stock : un seul calcul', () {
    test('valeur au PAMP (coût moyen, à défaut prix d’achat), articles archivés exclus, « à valoriser » compté à part', () {
      expect(stkValeurStockPamp(produits), att['valeurStock']);
      expect(stkValeurStockPamp(produits, 'stockGros'), att['valeurGros']);
      expect(stkValeurStockPamp(produits, 'stockDetail'), att['valeurDetail']);
      expect(stkNombreAValoriser(produits), att['aValoriser']);
    });

    test('recette : le tableau de bord égale la somme des lignes du point du stock valorisé à la date du jour (PAMP), par dépôt et au total', () {
      double somme(String depot) => stkPointStockALaDate(produits, const [], '2026-12-08', depot: depot).fold<double>(0, (a, l) => a + ((l['valeur'] as num?) ?? 0));
      expect(stkValeurStockPamp(produits), somme(''));
      expect(stkValeurStockPamp(produits, 'stockGros'), somme('gros'));
      expect(stkValeurStockPamp(produits, 'stockDetail'), somme('detail'));
    });
  });

  group('prix de cession', () {
    test('médicament au PAMP (RG-02), autre article au prix validé de la fiche (07/12/2026), « à valoriser » jamais zéro', () {
      final pc = (att['prixCession'] as Map).cast<String, Object?>();
      for (final e in pc.entries) {
        expect(stkPrixCession(par(e.key)), e.value, reason: e.key);
      }
    });

    test('le total d’une vente au comptoir et la pièce d’un client libre suivent le prix de cession', () {
      expect(stkTotalVente({'lignes': [{'produitId': 'P2', 'quantite': 2}]}, produits), 600);
      final l = stkLignesClientLibre({'lignes': [{'produitId': 'P2', 'quantite': 2}]}, produits);
      expect(l.single['prixUnitaire'], 300);
      expect(l.single['montant'], 600);
    });
  });

  group('filtres avancés', () {
    test('niveau de stock : rupture, bas, normal, surstock (seuils de la fiche)', () {
      final n = (att['niveaux'] as Map).cast<String, Object?>();
      final d = (att['niveauxDetail'] as Map).cast<String, Object?>();
      for (final id in n.keys) {
        expect(stkNiveauStock(par(id)), n[id], reason: id);
        expect(stkNiveauStock(par(id), stkChampDepot('detail')), d[id], reason: '$id détail');
      }
      expect(stkEnAlerteAuDepot(par('P3'), 'detail'), isTrue);
      expect(stkEnAlerteAuDepot(par('P3'), 'gros'), isFalse);
    });

    test('chaîne du froid : article à conserver au froid hors d’un emplacement froid → signalé', () {
      final h = (att['horsFroid'] as Map).cast<String, Object?>();
      for (final e in h.entries) {
        expect(stkHorsChaineDuFroid(par(e.key), emplacements), e.value, reason: e.key);
      }
      expect(stkHorsChaineDuFroid({'conservation': 'froid', 'emplacement': 'INCONNU'}, emplacements), isTrue, reason: 'sans emplacement connu : signalé');
    });

    test('écarts d’inventaire : négatifs, positifs, aucun', () {
      final inv = {'lignes': [{'ecart': 0}, {'ecart': -3}, {'ecart': 2}]};
      expect(stkInventaireAEcart(inv, 'negatif'), isTrue);
      expect(stkInventaireAEcart(inv, 'positif'), isTrue);
      expect(stkInventaireAEcart(inv, 'aucun'), isFalse);
      expect(stkInventaireAEcart({'lignes': [{'ecart': 0}]}, 'aucun'), isTrue);
    });

    test('facture fournisseur à échéance dépassée : échéance passée ET reste à payer', () {
      const jour = '2026-12-08';
      expect(achEcheanceDepassee({'echeance': '2026-12-01', 'montantFacture': 1000}, jour), isTrue);
      expect(achEcheanceDepassee({'echeance': '2026-12-01', 'montantFacture': 1000, 'reglements': [{'montant': 1000}]}, jour), isFalse);
      expect(achEcheanceDepassee({'echeance': '2026-12-20', 'montantFacture': 1000}, jour), isFalse);
      expect(achEcheanceDepassee({'montantFacture': 1000}, jour), isFalse, reason: 'sans échéance : rien ne se devine');
    });
  });

  group('importation Grand Stock (recette)', () {
    List<Map<String, Object?>> verifier(List<Object?> ligne) {
      final entetes = [for (final c in jeuGrandStock.colonnes) c.label];
      final r = analyserFichier(jeuGrandStock, [entetes, ligne], 'grand-stock.xlsx', PortImportMemoire({}, jourFixe: '2026-12-08'));
      return [for (final p in r.problemes) {'code': p.code, 'niveau': p.niveau}];
    }

    test('péremption antérieure au jour de l’import → ligne REJETÉE ; quantité négative → REJETÉE', () {
      final perime = verifier(['MEDX', 'ARTICLE X', 'Médicaments', '', 10, 'L1', '2026-12-07', 100, '', '', '']);
      expect(perime.where((p) => p['code'] == 'PEREMPTION_PASSEE').single['niveau'], importRefus);
      final negatif = verifier(['MEDY', 'ARTICLE Y', 'Médicaments', '', -1, 'L2', '2028-01-01', 100, '', '', '']);
      expect(negatif.any((p) => p['code'] == 'RG03_STOCK_NEGATIF' && p['niveau'] == importRefus), isTrue);
      final valide = verifier(['MEDZ', 'ARTICLE Z', 'Médicaments', '', 10, 'L3', '2026-12-08', 100, '', '', '']);
      expect(valide.where((p) => p['niveau'] == importRefus), isEmpty, reason: 'le jour même n’est pas antérieur');
    });
  });
}
