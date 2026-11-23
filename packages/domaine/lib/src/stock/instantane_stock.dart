/// L'INSTANTANÉ DATÉ DU STOCK (décision AC du 23/11/2026) : la mère FIGE périodiquement (en fin de journée, à l'heure réglée) le stock de chaque article, lot et magasin dans une fiche datée
/// qui ne se réécrit jamais et que tous les postes reçoivent. « Le stock à une date » se LIT alors à l'instantané le plus proche ANTÉRIEUR ou égal à cette date, et la réponse dit la date RÉELLE
/// de l'instantané — jamais celle de la question. Avant le premier instantané, il n'y a rien à lire : « non calculable » (la reconstitution depuis les mouvements, `ast_stock_date.dart`, reste
/// l'ultime recours quand elle tient).
///
/// Dart pur, aucune horloge, aucune écriture : le service du poste mère écrit la fiche, le domaine la construit et la lit.
library;

import '../format/js.dart' show nombreOuZero;

/// La collection des instantanés (une fiche par jour, identifiée par son jour `AAAA-MM-JJ`) : écrite par la mère seule, reçue par les fileuls, jamais vers un téléphone.
const String collectionInstantanesStock = 'instantanesStock';

/// Le réglage de l'heure du figement (0 à 23, 23 par défaut : la fin de la journée), versionné par date.
const String cleInstantaneStockHeure = 'mere.instantaneStockHeure';

/// L'identifiant déterministe de l'instantané d'un jour : le jour lui-même (`AAAA-MM-JJ`), unique dans la collection ; deux postes qui le calculeraient écrivent la MÊME fiche, jamais deux. Ce n'est pas une
/// référence de pièce numérotée : aucune série, aucun préfixe.
String idInstantaneStock(String jour) => jour;

/// Une fiche d'instantané : `articles` = lignes `[produitId, total, gros, détail]`, `lots` = lignes `[lotId, produitId, numeroLot, quantiteRestante]`. Des tableaux, pas des cartes :
/// un an d'instantanés reste léger. Aucun nom de patient, aucun prix : des quantités.
Map<String, Object?> construireInstantaneStock({
  required Iterable<Map<String, Object?>> produits,
  required Iterable<Map<String, Object?>> lots,
  required String jour,
  required DateTime figeLe,
}) {
  final articles = <List<Object?>>[];
  for (final p in produits) {
    if (p['statut'] == 'archive') continue;
    final id = p['id'];
    if (id == null || '$id'.isEmpty) continue;
    final total = p['stock'] == null ? null : nombreOuZero(p['stock']);
    final gros = p['stockGros'] == null ? null : nombreOuZero(p['stockGros']);
    final detail = p['stockDetail'] == null ? null : nombreOuZero(p['stockDetail']);
    articles.add(['$id', total, gros, detail]);
  }
  final lignesLots = <List<Object?>>[];
  for (final l in lots) {
    if (l['statut'] == 'archive') continue;
    final id = l['id'];
    if (id == null || '$id'.isEmpty) continue;
    lignesLots.add(['$id', '${l['produitId'] ?? ''}', '${l['numeroLot'] ?? ''}', l['quantiteRestante'] == null ? null : nombreOuZero(l['quantiteRestante'])]);
  }
  return {
    'id': idInstantaneStock(jour),
    'date': jour,
    'figeLe': figeLe.toUtc().toIso8601String(),
    'nbArticles': articles.length,
    'nbLots': lignesLots.length,
    'articles': articles,
    'lots': lignesLots,
    'statut': 'actif',
  };
}

/// Les colonnes des lignes d'un instantané (la première est toujours l'identifiant) : `articles` = [id, total, gros, détail], `lots` = [lotId, produitId, numeroLot, quantité].
const int _colTotal = 1, _colGros = _colTotal + 1, _colDetail = _colGros + 1;
const int _colLotProduit = 1, _colLotNumero = _colLotProduit + 1, _colLotQuantite = _colLotNumero + 1;

String _jour10(Object? v) {
  final t = '${v ?? ''}';
  return t.length >= 10 && RegExp(r'^\d{4}-\d{2}-\d{2}').hasMatch(t) ? t.substring(0, 10) : '';
}

/// L'instantané à lire pour répondre à la date [date] (AAAA-MM-JJ) : le plus récent dont la date est ANTÉRIEURE OU ÉGALE ; `null` si aucun (la date précède le premier instantané, ou il n'y en a pas).
/// Les fiches archivées et celles dont la date est illisible sont ignorées.
Map<String, Object?>? instantaneStockLePlusProche(Iterable<Map<String, Object?>> instantanes, String date) {
  Map<String, Object?>? meilleur;
  var meilleurJour = '';
  for (final i in instantanes) {
    if (i['statut'] == 'archive') continue;
    final j = _jour10(i['date']);
    if (j.isEmpty || j.compareTo(date) > 0) continue;
    if (j.compareTo(meilleurJour) > 0) {
      meilleur = i;
      meilleurJour = j;
    }
  }
  return meilleur;
}

/// Le premier instantané figé (le plus ancien), `null` s'il n'y en a aucun : « non calculable » ne vaut qu'avant lui.
String? instantaneStockPremierJour(Iterable<Map<String, Object?>> instantanes) {
  String? premier;
  for (final i in instantanes) {
    if (i['statut'] == 'archive') continue;
    final j = _jour10(i['date']);
    if (j.isEmpty) continue;
    if (premier == null || j.compareTo(premier) < 0) premier = j;
  }
  return premier;
}

/// Ce qu'un instantané dit d'UN article : total, gros, détail (chacun `null` quand la fiche de l'article ne le portait pas) et ses lots. `null` : l'article ne figurait pas à l'instantané.
class StockInstantane {
  const StockInstantane({required this.produitId, required this.jour, required this.figeLe, this.total, this.gros, this.detail, this.lots = const []});
  final String produitId;

  /// La date RÉELLE de l'instantané.
  final String jour;
  final String figeLe;
  final num? total, gros, detail;

  /// Chaque lot : `{lotId, numeroLot, quantite}`.
  final List<Map<String, Object?>> lots;
}

StockInstantane? stockDansInstantane(Map<String, Object?> instantane, String produitId) {
  final articles = instantane['articles'];
  if (articles is! List) return null;
  for (final a in articles) {
    if (a is List && a.isNotEmpty && '${a[0]}' == produitId) {
      num? n(int i) => a.length > i && a[i] is num ? a[i] as num : null;
      final lots = <Map<String, Object?>>[];
      for (final l in (instantane['lots'] as List? ?? const [])) {
        if (l is List && l.length > _colLotQuantite && '${l[_colLotProduit]}' == produitId) {
          lots.add({'lotId': '${l[0]}', 'numeroLot': '${l[_colLotNumero]}', 'quantite': l[_colLotQuantite] is num ? l[_colLotQuantite] : null});
        }
      }
      return StockInstantane(produitId: produitId, jour: _jour10(instantane['date']), figeLe: '${instantane['figeLe'] ?? ''}', total: n(_colTotal), gros: n(_colGros), detail: n(_colDetail), lots: lots);
    }
  }
  return null;
}

/// Faut-il figer le stock MAINTENANT ? Oui quand l'heure réglée [heure] du jour [maintenant] est atteinte (ou dépassée : la mère éteinte à l'heure dite le fait à son démarrage) et que
/// l'instantané de CE jour n'existe pas. Jamais un second instantané pour le même jour, jamais une réécriture.
bool instantaneStockDu(Iterable<Map<String, Object?>> instantanes, DateTime maintenant, int heure) {
  if (maintenant.hour < heure) return false;
  final jour = '${maintenant.year.toString().padLeft(4, '0')}-${maintenant.month.toString().padLeft(2, '0')}-${maintenant.day.toString().padLeft(2, '0')}';
  return !instantanes.any((i) => _jour10(i['date']) == jour);
}
