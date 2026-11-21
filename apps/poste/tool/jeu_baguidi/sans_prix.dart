// DERNIÈRE ÉTAPE DU GÉNÉRATEUR : le jeu livré ne porte AUCUN prix de référentiel (décision de la Direction, 21/11/2026).
//
// « Aucun prix provisoire ne doit rester en dur : le poste démarre SANS aucun prix, la clinique saisit sa grille, rien d'hérité ne reste dans le code ni dans le jeu. »
//
// Le jeu garde le RÉFÉRENTIEL des prestations (codes, libellés, familles, secteurs, codes de grille, couverture assurable) et RETIRE : les prix (`prix`, `prixNonAssure`,
// `prixAssure`, colonnes de la grille), les marquages d'attente (`tarifProvisoire`, `prixAValider`, `motifPrix`, `marqueLe`), la source « héritée », les arbitrages de
// doublons de l'ancien logiciel, et TOUTES les versions de prix (`versionsTarif` vide). Les écrans disent « à valider » (jamais zéro) ; les prestations se tarifent par
// « Tarifer », « Proposer » ou l'import.
//
// Ce qui N'EST PAS touché : les pièces ÉMISES (factures, consultations, prescriptions, demandes, ventes, créances) gardent leurs montants (un prix ne se réécrit pas :
// l'équilibre comptable RG-10 du jeu est celui des pièces), et les prix d'ACHAT et de vente des produits du stock (autre registre, ni hérité ni provisoire).
import 'package:sigh_poste/donnees/magasin.dart';

import 'contexte.dart';

/// Les champs de PRIX et de marquage d'attente d'une fiche de référentiel.
const Set<String> champsPrixRetires = {
  'prix',
  'prixNonAssure',
  'prixAssure',
  'prixAValider',
  'grilleColonne1',
  'grilleColonne2',
  'inverseDepuisGrille',
  'tarifProvisoire',
  'tarifArreteLe',
  'motifPrix',
  'marqueLe',
  'source',
  'aArbitrer',
  'arbitrage',
  'tarif',
};

/// Une fiche de référentiel sans prix ni marquage d'attente (les variantes de grille sont nettoyées de même).
Fiche sansPrix(Fiche f) {
  final r = <String, Object?>{
    for (final e in f.entries)
      if (!champsPrixRetires.contains(e.key)) e.key: e.value
  };
  final v = r['variantesGrille'];
  if (v is List) r['variantesGrille'] = [for (final x in v) x is Map ? sansPrix(x.cast<String, Object?>()) : x];
  return r;
}

void generer(Contexte ctx) {
  var fiches = 0;
  for (final nom in const ['actes', 'catalogueTarifs', 'analyses']) {
    final toutes = ctx.collection(nom).toutes;
    ctx.remplacer(nom, [for (final f in toutes) sansPrix(f)]);
    fiches += toutes.length;
  }
  // Le référentiel statique des analyses est la même liste que la collection (le poste lit les deux) ; les types de chambre perdent leur tarif journalier.
  ctx.referentiels['analyses'] = [for (final f in (ctx.referentiels['analyses'] as List).cast<Map>()) sansPrix(f.cast<String, Object?>())];
  ctx.referentiels['typesChambre'] = [for (final f in (ctx.referentiels['typesChambre'] as List).cast<Map>()) sansPrix(f.cast<String, Object?>())];
  ctx.remplacer('versionsTarif', const []);
  ctx.remplacer('valorisationsSage', const []);
  ctx.note('sans_prix : $fiches fiches de référentiel (actes, catalogue tarifaire, analyses) et types de chambre sans prix, aucune version de prix');
}
