/// LES PRODUITS À RISQUE DU POINT DE STOCK VALORISÉ (décision de l'utilisateur du 10/12/2026) : la valeur du stock qui PÉRIME dans chaque horizon (jours, cumulés : « dans 30 jours »
/// compte les lots dont la péremption tombe d'aujourd'hui au trentième jour), et la valeur des articles SOUS LE SEUIL de réapprovisionnement.
///
///  * un lot se valorise au CUMP de son article (quantité restante × CUMP) ; un lot dont l'article n'a pas de CUMP n'est pas valorisé : il est COMPTÉ à part, jamais pour zéro ;
///  * un horizon sans aucun lot valorisable dit « non calculable » (`valeur` nulle) ; sans lot du tout, « aucune donnée » (`lots` = 0, `valeur` nulle) — jamais un zéro trompeur ;
///  * un lot déjà périmé (date passée) n'est pas « à risque de péremption » : il est déjà périmé (écran des lots) ;
///  * les horizons viennent du réglage daté `stock.horizonsRisquePeremptionJours` (graine « à valider ») : aucune durée écrite ici.
///
/// Dart pur, aucune horloge : la date du jour est fournie par l'appelant.
library;

import '../format/js.dart' show nombreOuZero;
import '../parametres/parametres_clinique.dart' show reglageTexteA;
import 'stock.dart' show joursAvantPeremption, sousSeuil;

/// La clé du réglage des horizons (jours) des produits à risque.
const String cleHorizonsRisquePeremption = 'stock.horizonsRisquePeremptionJours';

/// Les horizons lus d'une valeur de réglage (« 30 ; 60 ; 90 ») : entiers de 1 à 730, triés, sans doublon ; une valeur illisible donne une liste vide (l'appelant le dit).
List<int> horizonsRisqueDe(Object? valeur) {
  final out = <int>{};
  for (final m in RegExp(r'\d+').allMatches('${valeur ?? ''}')) {
    final n = int.parse(m.group(0)!);
    if (n >= 1 && n <= 730) out.add(n);
  }
  return out.toList()..sort();
}

/// Les horizons EN VIGUEUR à [date] (AAAA-MM-JJ), d'après les versions du réglage.
List<int> horizonsRisqueA(Iterable<Map<String, Object?>> fichesParametres, String date) => horizonsRisqueDe(reglageTexteA(fichesParametres, cleHorizonsRisquePeremption, date));

class HorizonRisque {
  const HorizonRisque(this.jours, this.lots, this.lotsNonValorises, this.valeur);
  final int jours;

  /// Les lots (en stock) dont la péremption tombe dans l'horizon.
  final int lots;

  /// Parmi eux, ceux dont l'article n'a pas de CUMP : comptés, jamais valorisés.
  final int lotsNonValorises;

  /// La valeur au CUMP ; `null` : non calculable (aucun lot valorisable) ou aucune donnée (aucun lot).
  final double? valeur;
  Map<String, Object?> toJson() => {'jours': jours, 'lots': lots, 'lotsNonValorises': lotsNonValorises, 'valeur': valeur};
}

class StockARisque {
  const StockARisque(this.horizons, this.articlesSousSeuil, this.valeurSousSeuil, this.sansCump);
  final List<HorizonRisque> horizons;

  /// Les articles sous le seuil (rupture comprise) ; `valeurSousSeuil` nulle quand aucun n'a de CUMP.
  final int articlesSousSeuil;
  final double? valeurSousSeuil;

  /// Les articles sous le seuil sans CUMP : comptés, non valorisés.
  final int sansCump;
  Map<String, Object?> toJson() =>
      {'horizons': [for (final h in horizons) h.toJson()], 'articlesSousSeuil': articlesSousSeuil, 'valeurSousSeuil': valeurSousSeuil, 'sansCump': sansCump};
}

bool _aCump(Object? v) => v != null && '$v'.trim().isNotEmpty && nombreOuZero(v) > 0;

/// Le calcul : [produits] (fiches actives : id, stock, seuilAlerte, cump), [lots] (produitId, quantiteRestante, datePeremption), [horizons] en jours, [auj] la date du jour.
StockARisque stockARisque({
  required Iterable<Map<String, Object?>> produits,
  required Iterable<Map<String, Object?>> lots,
  required List<int> horizons,
  required DateTime auj,
  String champ = 'stock',
}) {
  final parId = {for (final p in produits) '${p['id']}': p};
  final enStock = [
    for (final l in lots)
      if (l['statut'] != 'archive' && nombreOuZero(l['quantiteRestante']) > 0) l
  ];
  final res = <HorizonRisque>[];
  for (final h in horizons) {
    var n = 0, nv = 0;
    double? v;
    for (final l in enStock) {
      final j = joursAvantPeremption(auj, l['datePeremption']);
      if (j == null || j < 0 || j > h) continue;
      n++;
      final p = parId['${l['produitId']}'];
      if (p == null || !_aCump(p['cump'])) {
        nv++;
        continue;
      }
      v = (v ?? 0) + nombreOuZero(l['quantiteRestante']) * nombreOuZero(p['cump']);
    }
    res.add(HorizonRisque(h, n, nv, v));
  }
  var sous = 0, sans = 0;
  double? vs;
  for (final p in produits) {
    if (p['statut'] == 'archive' || !sousSeuil(p[champ], p['seuilAlerte'])) continue;
    sous++;
    if (!_aCump(p['cump'])) {
      sans++;
      continue;
    }
    vs = (vs ?? 0) + nombreOuZero(p[champ]) * nombreOuZero(p['cump']);
  }
  return StockARisque(res, sous, vs, sans);
}
