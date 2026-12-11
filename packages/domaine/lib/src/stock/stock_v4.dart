/// PHARMACIE & ACHATS, analyse de la spécification de la Direction du 08/12/2026 (29 écrans : Pharmacie & stocks, Achats & fournisseurs) : les règles AJOUTÉES
/// après le relevé `docs/prd/ANALYSE-PHARMACIE-ACHATS-2026-12-08.md`. Rien ici ne remplace une règle existante (`stock_v2.dart`, `stock_v3.dart`, `achats_v2.dart`).
///
/// Ce que ce fichier porte :
///  * l'INTÉGRITÉ du référentiel : un code d'article ne désigne qu'un article (archivés compris) ;
///  * la VALEUR DU STOCK au PAMP, calculée d'UNE seule manière pour le tableau de bord, le référentiel et le point du stock valorisé (recette de la spécification :
///    les chiffres du tableau de bord égalent la somme des lignes du point du stock) ;
///  * le PRIX DE CESSION d'un article vendu : PAMP pour un médicament (RG-02, Direction 06/12/2026), prix validé de la fiche pour les autres articles (Direction,
///    07/12/2026 : consommables, carnets, accessoires, dispositifs, « Autre » gardent le circuit de proposition de prix) ;
///  * les FILTRES AVANCÉS de la spécification : niveau de stock (rupture, bas, normal, surstock), dépôt, conservation (chaîne du froid), écarts d'inventaire,
///    échéance dépassée d'une facture fournisseur ;
///  * le SIGNAL d'un article à conserver au froid rangé hors d'un emplacement froid (recette « Étiquetage & emplacements »).
///
/// Un refus se nomme ([StkRefus] : code, motif, geste). Aucune valeur de clinique n'est écrite ici : les seuils sont ceux de la fiche, les zones celles du référentiel
/// des emplacements. Vecteurs écrits à la main : `test/vecteurs/stock_v4.json` (la maquette n'est pas dans ce dépôt).
library;

import '../achats/achats_v2.dart' show achTotauxFacture;
import '../format/js.dart';
import '../format/recherche.dart' show normaliser;
import '../parametres/enumerations.dart' show enumTypesStock;
import 'stock.dart' show sousSeuil;
import 'stock_v2.dart' show StkFiche, StkRefus, stkPrixAchat;

double _n(Object? v) => nombreOuZero(v);
String _t(Object? v) => v == null ? '' : '$v'.trim();
bool _archive(StkFiche f) => f['statut'] == 'archive';

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Intégrité du référentiel
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// UN CODE, UN ARTICLE (recette « Référentiel produits ») : le code saisi ne doit être porté par aucun AUTRE article, archivé compris (un article archivé se restaure,
/// il ne se recrée pas sous le même code). Comparaison sans casse ni accents ni espaces de bord. [idCourant] : l'article corrigé, qui garde son propre code.
StkRefus? stkRefusCodeProduit(Object? code, Iterable<StkFiche> produits, {Object? idCourant}) {
  final k = normaliser(_t(code));
  if (k.isEmpty) return null;
  for (final p in produits) {
    if (idCourant != null && p['id'] == idCourant) continue;
    if (normaliser(_t(p['code'])) != k) continue;
    final archive = _archive(p);
    return StkRefus(
        'CODE_PRODUIT_EXISTANT',
        'Le code « ${_t(code)} » désigne déjà l’article « ${_t(p['designation'])} »${archive ? ' (archivé)' : ''} : un code ne désigne qu’un seul article.',
        archive ? 'Restaurer l’article depuis l’onglet « Archivés », ou choisir un autre code.' : 'Choisir un autre code, ou corriger l’article existant.');
  }
  return null;
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Valeur du stock : une seule manière, partout
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// LA VALEUR UNITAIRE d'un article au PAMP : le coût moyen pondéré EXACT, à défaut le prix d'achat (même règle que le « Point du stock valorisé à une date (PAMP) »,
/// `stkPointStockALaDate`). Zéro pour un article « à valoriser » : il ne compte pas dans la valeur, et l'écran le dit à part. Les vues de la maquette du point du stock
/// arrondissent ce prix au franc AVANT de multiplier (`valeurUnitaire`) : l'écart (moins d'un franc par unité d'un PAMP non entier) est une question au comptable.
num stkValeurUnitairePamp(StkFiche p) => stkPrixAchat(p) ?? 0;

/// LA VALEUR DU STOCK au PAMP d'une liste d'articles, sur le stock visé ([champ] : `stock`, `stockGros` ou `stockDetail`). Les articles archivés n'entrent pas.
/// C'est la valeur du tableau de bord ET du point du stock valorisé à une date (PAMP) : un seul calcul, donc les mêmes chiffres (recette de la spécification).
double stkValeurStockPamp(Iterable<StkFiche> produits, [String champ = 'stock']) {
  var v = 0.0;
  for (final p in produits) {
    if (_archive(p)) continue;
    v += _n(p[champ]) * stkValeurUnitairePamp(p);
  }
  return v;
}

/// Les articles « à valoriser » (ni coût moyen ni prix d'achat) qui ont pourtant du stock : la valeur du stock ne les compte pas, l'écran doit le dire.
int stkNombreAValoriser(Iterable<StkFiche> produits, [String champ = 'stock']) =>
    produits.where((p) => !_archive(p) && _n(p[champ]) > 0 && stkValeurUnitairePamp(p) == 0).length;

/// LE PRIX DE CESSION d'un article VENDU (comptoir, client libre) : un MÉDICAMENT se cède au PAMP de la dernière réception validée, sans marge (RG-02, Direction
/// 06/12/2026) ; tout autre article (consommable, carnet, accessoire, dispositif, « Autre ») au prix VALIDÉ de sa fiche, qui peut différer du prix d'achat (Direction,
/// 07/12/2026), à défaut au PAMP. Une fiche sans catégorie est traitée comme un médicament (la règle la plus stricte). `null` : « à valoriser », jamais zéro.
num? stkPrixCession(StkFiche? produit) {
  if (produit == null) return null;
  final cat = _t(produit['categorie']);
  if (cat.isNotEmpty && cat != 'medicament') {
    final pv = produit['prixVente'];
    if (pv is num && pv > 0) return pv;
  }
  return stkPrixAchat(produit);
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Filtres avancés
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Les niveaux de stock d'un article (filtre « Niveau de stock » du stock gros, du stock détail et du référentiel).
const stkNiveauxStock = [('rupture', 'Rupture'), ('bas', 'Bas (au seuil d’alerte ou dessous)'), ('normal', 'Normal'), ('surstock', 'Surstock (au-dessus du maximum)')];

/// LE NIVEAU DE STOCK d'un article sur le stock visé : `rupture` (rien), `bas` (au seuil d'alerte de la fiche ou dessous), `surstock` (au-dessus du seuil maximum de la
/// fiche, quand il est fixé), sinon `normal`. Les seuils sont ceux de la fiche, jamais une constante.
String stkNiveauStock(StkFiche p, [String champ = 'stock']) {
  final q = _n(p[champ]);
  if (q <= 0) return 'rupture';
  if (sousSeuil(q, p['seuilAlerte'])) return 'bas';
  final max = p['seuilMax'];
  if (max is num && max > 0 && q > max) return 'surstock';
  return 'normal';
}

/// Les dépôts du stock (gros = magasin, détail = pharmacie), lus au réglage des types de stock.
List<(String, String)> get stkDepotsStock => enumTypesStock.paires;

/// Le champ de la fiche produit qui porte le stock d'un dépôt ; dépôt vide : le stock total.
String stkChampDepot(Object? depot) => switch (_t(depot)) { 'gros' => 'stockGros', 'detail' => 'stockDetail', _ => 'stock' };

/// L'article est-il EN ALERTE (rupture ou au seuil d'alerte) au dépôt visé ? (filtre « Dépôt » des alertes)
bool stkEnAlerteAuDepot(StkFiche p, Object? depot) {
  final n = stkNiveauStock(p, stkChampDepot(depot));
  return n == 'rupture' || n == 'bas';
}

/// Les modes de conservation d'un article (champ facultatif `conservation` de la fiche).
const stkConservations = [('ambiante', 'Ambiante'), ('froid', 'Chaîne du froid')];

String stkLibelleConservation(Object? code) => _t(code) == 'froid' ? 'Chaîne du froid' : (_t(code) == 'ambiante' ? 'Ambiante' : 'Non renseignée');

/// Un emplacement est-il FROID ? Sa zone le dit (« … froid »), ou sa température de conservation n'est pas « ambiante » (2 à 8 °C, − 20 °C). Les zones et les
/// températures sont celles du référentiel des emplacements, rien n'est inventé ici.
bool stkEmplacementFroid(StkFiche? e) {
  if (e == null) return false;
  if (normaliser(_t(e['zone'])).contains('froid')) return true;
  final t = normaliser(_t(e['temperature']));
  return t.isNotEmpty && !t.contains('ambiante');
}

/// LE SIGNAL DE LA CHAÎNE DU FROID (recette « Étiquetage & emplacements ») : l'article est à conserver au froid et son emplacement (le CODE du casier porté par la fiche)
/// n'est pas un emplacement froid, ou il n'a pas d'emplacement connu. Un article sans mode de conservation renseigné n'est pas signalé (rien ne se devine).
bool stkHorsChaineDuFroid(StkFiche produit, Iterable<StkFiche> emplacements) {
  if (_t(produit['conservation']) != 'froid') return false;
  final code = normaliser(_t(produit['emplacement']));
  final e = emplacements.where((x) => !_archive(x) && normaliser(_t(x['code'])) == code).firstOrNull;
  return !stkEmplacementFroid(e);
}

/// Les écarts d'un inventaire (filtre « Écarts ») : `negatif` (au moins un manquant), `positif` (au moins un excédent), `aucun`. Un inventaire peut être les deux :
/// [stkInventaireAEcart] répond pour chaque sens.
const stkSensEcartsInventaire = [('negatif', 'Écarts négatifs (manquants)'), ('positif', 'Écarts positifs (excédents)'), ('aucun', 'Sans écart')];

bool stkInventaireAEcart(StkFiche inventaire, String sens) {
  final ecarts = [
    for (final l in (inventaire['lignes'] is List ? inventaire['lignes'] as List : const []))
      if (l is Map && l['ecart'] is num) l['ecart'] as num
  ];
  return switch (sens) {
    'negatif' => ecarts.any((e) => e < 0),
    'positif' => ecarts.any((e) => e > 0),
    'aucun' => ecarts.every((e) => e == 0),
    _ => true,
  };
}

/// Une facture fournisseur est-elle À ÉCHÉANCE DÉPASSÉE au [jour] (AAAA-MM-JJ) ? Son échéance est passée ET il reste à payer. Sans échéance : non (rien ne se devine).
bool achEcheanceDepassee(StkFiche facture, String jour) {
  final e = _t(facture['echeance']);
  if (e.length < 10 || _archive(facture)) return false;
  return e.substring(0, 10).compareTo(jour.length >= 10 ? jour.substring(0, 10) : jour) < 0 && achTotauxFacture(facture).reste > 0;
}
