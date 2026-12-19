/// M10, LOT 2 du module RH (Direction, 24/11/2026) : la PRIME D'ANCIENNETÉ et les CONGÉS D'ANCIENNETÉ, PARAMÈTRES RÉGLABLES.
///
/// « Prime d'ancienneté, seuil, congés éventuels, primes : tout paramétrable et réglable ; ancienneté : une formule, sans déduction des interruptions. »
///
/// Les paramètres sont une VERSION DATÉE (jamais écrasée) : taux par année (%), seuil en années, plafond (% du salaire de base, ou aucun), paliers de congés d'ancienneté. La seule graine
/// est celle de la maquette, déjà portée par le moteur de paie (`paiAncienneteTauxSemence`, `paiAncienneteSeuilAnsSemence` : 2 % par année dès 2 ans, sans plafond), marquée « à valider ».
/// Les congés d'ancienneté n'ont AUCUNE graine : sans palier saisi, le droit est « non paramétré » (jamais zéro, jamais inventé). Les autres primes restent celles de la grille des primes
/// (`grillePrimes`, déjà réglable) ; ce module n'y touche pas.
///
/// L'ANCIENNETÉ (en années entières) n'est PAS calculée ici : la formule UNIQUE est celle du lot 1 (`anciennete.dart`). Les fonctions reçoivent les années en paramètre
/// ([primeAnciennete]) ou la formule en fonction injectée ([primeAncienneteALaDate]). POINT DE JONCTION : à la fusion, brancher `ancienneteEnAnnees` du lot 1 à la place du paramètre.
library;

import '../paie/pai_baremes.dart' show paiAncienneteSeuilAnsSemence, paiAncienneteTauxSemence;

/// Un palier de congés d'ancienneté : à partir de [ans] années, [jours] jours ouvrables de congé en plus par an.
class PalierCongeAnciennete {
  const PalierCongeAnciennete(this.ans, this.jours);
  final int ans;
  final num jours;
  Map<String, Object?> toFiche() => {'ans': ans, 'jours': jours};
}

class ParametresPrimeAnciennete {
  const ParametresPrimeAnciennete({this.dateEffet, this.tauxParAnPct, this.seuilAns, this.plafondPct, this.paliersConges = const [], this.aValider = true, this.source});

  /// Date d'effet ISO ; `null` : la graine.
  final String? dateEffet;

  /// Taux en % du salaire de base PAR ANNÉE d'ancienneté ; `null` : non paramétré (la prime est non calculable).
  final num? tauxParAnPct;

  /// Seuil en années entières : la prime commence à ce seuil (comprise). `null` : non paramétré.
  final int? seuilAns;

  /// Plafond en % du salaire de base (total de la prime) ; `null` : aucun plafond.
  final num? plafondPct;
  final List<PalierCongeAnciennete> paliersConges;
  final bool aValider;
  final String? source;

  /// La graine de la maquette (2 % par an dès 2 ans, sans plafond, aucun palier de congé), « à valider ».
  static const ParametresPrimeAnciennete graine = ParametresPrimeAnciennete(
      tauxParAnPct: paiAncienneteTauxSemence, seuilAns: paiAncienneteSeuilAnsSemence, aValider: true, source: 'Graine de la maquette, à valider par la Direction.');

  Map<String, Object?> toFiche() => {
        'dateEffet': dateEffet,
        'tauxParAnPct': tauxParAnPct,
        'seuilAns': seuilAns,
        'plafondPct': plafondPct,
        'paliersConges': [for (final p in paliersConges) p.toFiche()],
        'aValider': aValider,
        if (source != null) 'source': source,
      };

  static ParametresPrimeAnciennete depuisFiche(Map<String, Object?> f) => ParametresPrimeAnciennete(
        dateEffet: (f['dateEffet'] == null || '${f['dateEffet']}'.isEmpty) ? null : '${f['dateEffet']}'.substring(0, 10),
        tauxParAnPct: f['tauxParAnPct'] as num?,
        seuilAns: (f['seuilAns'] as num?)?.toInt(),
        plafondPct: f['plafondPct'] as num?,
        paliersConges: [
          for (final p in (f['paliersConges'] as List? ?? const []).whereType<Map>())
            if (p['ans'] is num && p['jours'] is num) PalierCongeAnciennete((p['ans'] as num).toInt(), p['jours'] as num)
        ],
        aValider: f['aValider'] != false,
        source: f['source'] as String?,
      );
}

/// Les paramètres EN VIGUEUR à [date] : la version la plus récente dont la date d'effet est ≤ [date] ; sans version, la graine.
ParametresPrimeAnciennete parametresPrimeAncienneteALaDate(Iterable<Map<String, Object?>> versions, String date) {
  final d = date.length > 10 ? date.substring(0, 10) : date;
  final c = [
    for (final v in versions)
      if (v['statut'] != 'archive' && ((v['dateEffet'] == null || '${v['dateEffet']}'.isEmpty) || '${v['dateEffet']}'.substring(0, 10).compareTo(d) <= 0)) v
  ]..sort((a, b) => ('${a['dateEffet'] ?? ''}').compareTo('${b['dateEffet'] ?? ''}'));
  return c.isEmpty ? ParametresPrimeAnciennete.graine : ParametresPrimeAnciennete.depuisFiche(c.last);
}

/// Le résultat de la prime : [montant] nul = NON CALCULABLE ([motif]). [plafonnee] : le plafond a borné la prime.
class ResultatPrimeAnciennete {
  const ResultatPrimeAnciennete({this.montant, this.tauxAppliquePct, this.plafonnee = false, this.motif, this.aValider = true});
  final int? montant;
  final num? tauxAppliquePct;
  final bool plafonnee, aValider;
  final String? motif;
  bool get calculable => montant != null;
}

/// La prime d'ancienneté : taux par année × années × salaire de base, arrondie au franc, due dès le seuil, bornée par le plafond (en % du salaire de base). En dessous du seuil : 0
/// (c'est un vrai zéro, la prime n'est pas due). Taux ou seuil non paramétrés, ou salaire de base absent : non calculable.
///
/// Sans plafond, elle est identique à `paiPrimeAnciennete` du moteur de paie (vecteur `rh_prime_anciennete.json`).
ResultatPrimeAnciennete primeAnciennete(num? salaireBase, int annees, ParametresPrimeAnciennete p) {
  if (salaireBase == null || salaireBase <= 0) return ResultatPrimeAnciennete(motif: 'Salaire de base absent : la prime n’est pas calculable.', aValider: p.aValider);
  final taux = p.tauxParAnPct, seuil = p.seuilAns;
  if (taux == null || seuil == null) return ResultatPrimeAnciennete(motif: 'Taux ou seuil non paramétré : la prime n’est pas calculable.', aValider: p.aValider);
  if (annees < seuil) return ResultatPrimeAnciennete(montant: 0, tauxAppliquePct: 0, aValider: p.aValider);
  var pct = taux * annees;
  var plafonnee = false;
  final plafond = p.plafondPct;
  if (plafond != null && pct > plafond) {
    pct = plafond;
    plafonnee = true;
  }
  return ResultatPrimeAnciennete(montant: (salaireBase * (pct / 100)).round(), tauxAppliquePct: pct, plafonnee: plafonnee, aValider: p.aValider);
}

/// La prime à une date de référence : [anciennete] est la formule UNIQUE du lot 1, injectée `(dateEmbauche, dateRef) → années entières` (point de jonction).
ResultatPrimeAnciennete primeAncienneteALaDate({
  required num? salaireBase,
  required String dateEmbauche,
  required String dateRef,
  required ParametresPrimeAnciennete parametres,
  required int Function(String dateEmbauche, String dateRef) anciennete,
}) =>
    primeAnciennete(salaireBase, anciennete(dateEmbauche, dateRef), parametres);

/// Les jours de congé d'ancienneté dus à [annees] années : le palier le plus élevé atteint. `null` : AUCUN palier paramétré (droit non paramétré, jamais zéro) ; 0 : paliers saisis,
/// aucun atteint.
num? congesAnciennete(int annees, ParametresPrimeAnciennete p) {
  if (p.paliersConges.isEmpty) return null;
  final atteints = p.paliersConges.where((x) => annees >= x.ans).toList()..sort((a, b) => a.ans.compareTo(b.ans));
  return atteints.isEmpty ? 0 : atteints.last.jours;
}
