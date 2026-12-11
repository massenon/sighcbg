/// LA RÉVISION DES PRIX PAR LOT (Configuration v2, 07/12/2026, écran « Tarifs et prix ») : une hausse ou une baisse en POURCENTAGE ou en MONTANT appliquée à une
/// sélection de prestations, avec l'APERÇU avant / après. Elle ne réécrit JAMAIS un prix passé : chaque ligne retenue devient une PROPOSITION de nouvelle version datée,
/// décidée ensuite par le circuit ordinaire (Oui / Non) ; les pièces déjà émises gardent leur prix. Les médicaments n'y entrent pas (RG-02 : prix d'achat, aucune marge).
/// Fonctions PURES : l'appelant dépose les propositions.
library;

/// Les deux modes de révision.
const String tarRevisionPourcentage = 'pct';
const String tarRevisionMontant = 'montant';

/// Une ligne de l'aperçu : le prix en vigueur et le prix proposé (non assuré, et assuré quand la colonne assurée porte un montant), ou le refus nommé qui l'écarte.
class LigneRevisionPrix {
  const LigneRevisionPrix({required this.code, required this.libelle, this.avantNa, this.apresNa, this.avantPa, this.apresPa, this.etatAssure, this.refus});
  final String code;
  final String libelle;
  final num? avantNa;
  final num? apresNa;
  final num? avantPa;
  final num? apresPa;
  final String? etatAssure;

  /// `null` : la ligne est retenue ; sinon le code du refus (`SANS_PRIX_EN_VIGUEUR`, `PRIX_NEGATIF`, `SANS_CHANGEMENT`).
  final String? refus;
  bool get retenue => refus == null;
}

/// Les motifs lisibles des refus de ligne.
const Map<String, String> tarMotifsRevision = {
  'SANS_PRIX_EN_VIGUEUR': 'Aucun prix en vigueur : la prestation se tarife d’abord, ligne par ligne.',
  'PRIX_NEGATIF': 'Le prix révisé serait négatif.',
  'SANS_CHANGEMENT': 'Le prix révisé est égal au prix en vigueur.',
};

num _reviser(num prix, String mode, num valeur) => mode == tarRevisionPourcentage ? (prix * (100 + valeur) / 100).round() : prix + valeur;

/// L'APERÇU d'une révision : [lignes] (code, libellé, prix non assuré `na`, prix assuré `pa`, état de la colonne assurée), [mode] et [valeur] (pourcentage signé, ou montant
/// signé en FCFA). Un prix arrondi au franc. Une ligne sans prix en vigueur, ou dont le résultat serait négatif ou inchangé, est ÉCARTÉE et le dit.
List<LigneRevisionPrix> tarApercuRevision(Iterable<({String code, String libelle, num? na, num? pa, String? etatAssure})> lignes, {required String mode, required num valeur}) => [
      for (final l in lignes)
        () {
          if (l.na == null) return LigneRevisionPrix(code: l.code, libelle: l.libelle, avantNa: null, etatAssure: l.etatAssure, refus: 'SANS_PRIX_EN_VIGUEUR');
          final na = _reviser(l.na!, mode, valeur);
          final revisePa = l.etatAssure == 'montant' && l.pa != null;
          final pa = revisePa ? _reviser(l.pa!, mode, valeur) : l.pa;
          String? refus;
          if (na < 0 || (pa != null && pa < 0)) {
            refus = 'PRIX_NEGATIF';
          } else if (na == l.na && pa == l.pa) {
            refus = 'SANS_CHANGEMENT';
          }
          return LigneRevisionPrix(code: l.code, libelle: l.libelle, avantNa: l.na, apresNa: na, avantPa: l.pa, apresPa: pa, etatAssure: l.etatAssure, refus: refus);
        }()
    ];

/// Le refus GLOBAL d'une révision (texte), `null` si elle peut s'appliquer : mode inconnu, valeur nulle, pourcentage qui annulerait les prix, date d'effet absente.
String? tarRefusRevision({required String mode, required num? valeur, required String? dateEffet, required String aujourdhui}) {
  if (mode != tarRevisionPourcentage && mode != tarRevisionMontant) return 'Choisir une révision en pourcentage ou en montant.';
  if (valeur == null || valeur == 0) return 'Saisir une hausse ou une baisse non nulle.';
  if (mode == tarRevisionPourcentage && valeur <= -100) return 'Une baisse de 100 % ou plus annulerait les prix.';
  if (dateEffet == null || dateEffet.length != 10) return 'Saisir la date d’effet de la nouvelle version.';
  if (dateEffet.compareTo(aujourdhui) < 0) return 'La date d’effet d’une révision par lot ne peut pas être passée : les pièces déjà émises gardent leur prix.';
  return null;
}
