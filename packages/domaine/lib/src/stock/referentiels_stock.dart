/// Référentiels STATIQUES du stock (`D.CATEGORIES_PRODUIT`, `D.TYPES_STOCK`, `D.TYPES_MOUVEMENT` de `data.js`) : ce ne sont pas des collections du
/// magasin, le jeu du poste ne les porte pas. Ils sont recopiés ici et GARDÉS par `test/stock_test.dart`, qui les compare à ceux que la maquette
/// a exportés dans `test/vecteurs/stock.json`.
library;

import '../parametres/enumerations.dart';

// Pharmacie & stocks du 06/12/2026 : les règles ajoutées (dotation interne, comptoir, double validation, quarantaine…) sont exportées d'ici, avec les
// référentiels du stock : le fichier d'entrée du paquet n'est pas touché.
export 'stock_v2.dart';
export 'stock_v3.dart';
// Pharmacie & Achats du 08/12/2026 : intégrité du code, valeur du stock unique au PAMP, prix de cession par catégorie, filtres avancés.
export 'stock_v4.dart';

class CategorieProduit {
  const CategorieProduit(this.id, this.label);
  final String id;
  final String label;
}

List<CategorieProduit> get categoriesProduit => [for (final (c, l) in enumCategoriesProduit.paires) CategorieProduit(c, l)];

class TypeMouvement {
  const TypeMouvement(this.id, this.label, this.badge);
  final String id;
  final String label;

  /// Teinte du badge : `success`, `navy`, `info`, `danger`, `warning`, `neutral`.
  final String badge;
}

const typesMouvement = [
  TypeMouvement('entree', 'Entrée', 'success'),
  TypeMouvement('sortie', 'Sortie', 'navy'),
  TypeMouvement('transfert', 'Transfert', 'info'),
  TypeMouvement('perte', 'Perte', 'danger'),
  TypeMouvement('casse', 'Casse / bris', 'danger'),
  TypeMouvement('peremption', 'Péremption', 'warning'),
  TypeMouvement('inventaire', 'Régularisation inventaire', 'neutral'),
];

class TypeStock {
  const TypeStock(this.id, this.label);
  final String id;
  final String label;
}

List<TypeStock> get typesStock => [for (final (c, l) in enumTypesStock.paires) TypeStock(c, l)];
