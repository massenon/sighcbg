import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../core/service_parametres.dart';
import '../../donnees/magasin.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../pil/filtres_tableau_bord.dart';

/// TABLEAU DE BORD DU STOCK — ce que la spécification du 06/12/2026 ajoute aux indicateurs existants : références en rupture et sous le seuil, lots qui périment aux
/// trois horizons de la clinique (30, 60 et 90 jours avec les délais semés), volume cédé du jour et du mois valorisé au PAMP (pas un chiffre d'affaires avec marge), les dix articles les plus
/// consommés, entrées contre sorties, et la répartition des sorties entre vente externe, dotation interne et pertes.
///
/// Tout est CALCULÉ par le domaine (`stock_v2.dart`) sur les registres que l'écran a déjà filtrés ; chaque chiffre est noté dans la sortie [x] : « Exporter » et
/// « Imprimer » le reprennent. RG-02 : les valeurs sont au prix d'achat — il n'y a ni marge ni « valeur de vente potentielle » distincte de la valeur du stock.
List<Widget> complementTableauBordStock(ContexteEcran c, SortieTb x, {required List<Fiche> produits, required List<Fiche> lots, required List<Fiche> mouvements, required int preavis}) {
  final auj = c.aujourdhui;
  final urgent = seuilClinique(c.magasin, 'stock.delaiEcheanceUrgenteJours', auj);
  final horizons = stkHorizonsEcheance(urgent: urgent, preavis: preavis);
  final ruptures = produits.where((p) => nombreOuZero(p['stock']) == 0).length;
  final sousSeuilNb = produits.where((p) => sousSeuilHorsRupture(p['stock'], p['seuilAlerte'])).length;

  final jour = iso(auj), mois = jour.substring(0, 7);
  final retenus = {for (final p in produits) p['id']};
  // LE VOLUME CÉDÉ, VALORISÉ AU PAMP (spécification consolidée) : ce n'est pas un chiffre d'affaires avec marge. Lu sur les SORTIES du jour et du mois de TOUS les
  // mouvements des articles retenus (le filtre de période du bandeau ne borne pas ces deux indicateurs datés).
  List<Fiche> sortiesDu(String prefixe) => [
        for (final m in c.magasin.collection('mouvements').actives)
          if ('${m['date'] ?? ''}'.startsWith(prefixe) && retenus.contains(m['produitId'])) m
      ];
  final caJour = stkVolumeCede(sortiesDu(jour), produits);
  final caMois = stkVolumeCede(sortiesDu(mois), produits);

  final top = stkTopConsommes(mouvements, limite: _nombreTop);
  final es = stkEntreesSorties(mouvements);
  final rep = stkRepartitionSorties(mouvements, produits);

  for (final t in top) {
    x.ligne('Articles les plus consommés', t.produit, t.quantite);
  }
  x.serie('Entrées contre sorties', const ['Entrées', 'Sorties'], 'Quantité', [es.entrees, es.sorties]);
  x.serie('Répartition des sorties (prix d’achat)', const ['Vente externe', 'Dotation interne', 'Pertes'], 'Valeur (FCFA)', [rep.venteExterne, rep.dotationInterne, rep.pertes]);

  Widget deux(Widget a, Widget b) => LayoutBuilder(builder: (_, k) {
        final lg = k.maxWidth >= 1024 ? (k.maxWidth - 16) / 2 : k.maxWidth;
        return Wrap(spacing: 16, runSpacing: 16, children: [SizedBox(width: lg, child: a), SizedBox(width: lg, child: b)]);
      });

  return [
    SyntheseKpisSigh(
        kpis: x.kpis([
      KpiSigh(libelle: 'Références en rupture', valeur: nombre(ruptures), icone: LucideIcons.circleX, ton: ruptures > 0 ? TonSigh.danger : TonSigh.succes),
      KpiSigh(libelle: 'Références sous le seuil (hors rupture)', valeur: nombre(sousSeuilNb), icone: LucideIcons.trendingDown, ton: sousSeuilNb > 0 ? TonSigh.attention : TonSigh.succes),
      for (final h in horizons)
        KpiSigh(libelle: 'Lots périmant sous $h j', valeur: nombre(stkLotsPerimantSous(lots, auj, h).length), icone: LucideIcons.calendarClock, ton: h == horizons.first ? TonSigh.danger : TonSigh.attention),
      KpiSigh(
          libelle: 'Volume cédé du jour (PAMP)',
          valeur: money(caJour.valeur),
          icone: LucideIcons.banknote,
          ton: TonSigh.info,
          indice: caJour.aValoriser > 0 ? '${nombre(caJour.aValoriser)} sortie(s) à valoriser, hors total' : '${nombre(caJour.quantite)} unité(s) cédée(s)'),
      KpiSigh(
          libelle: 'Volume cédé du mois (PAMP)',
          valeur: money(caMois.valeur),
          icone: LucideIcons.banknote,
          ton: TonSigh.info,
          indice: caMois.aValoriser > 0 ? '${nombre(caMois.aValoriser)} sortie(s) à valoriser, hors total' : 'Au prix de revient, sans marge'),
    ])),
    const SizedBox(height: 20),
    deux(
      SectionSigh(
          titre: 'Les $_nombreTop articles les plus consommés',
          child: top.isEmpty
              ? const VideSigh('Aucune sortie sur les mouvements retenus.', icone: LucideIcons.packageOpen)
              : MiniTableauSigh(colonnes: [
                  ColonneMini('Rang', (r) => '${r['rang']}', droite: true),
                  ColonneMini('Article', (r) => '${r['produit']}'),
                  ColonneMini('Quantité sortie', (r) => nombre(r['quantite']), droite: true),
                ], lignes: [
                  for (final (i, t) in top.indexed) {'rang': i + 1, 'produit': t.produit, 'quantite': t.quantite}
                ])),
      CarteSigh(
          titre: 'Répartition des sorties (au prix d’achat)',
          child: GraphiqueAnneau(
              etiquettes: const ['Vente externe', 'Dotation interne', 'Pertes'],
              valeurs: [rep.venteExterne, rep.dotationInterne, rep.pertes],
              couleurs: const [JetonsShell.navy900, JetonsShell.success500, JetonsShell.danger500])),
    ),
    const SizedBox(height: 16),
    CarteSigh(
        titre: 'Entrées contre sorties (quantités)',
        child: GraphiqueBarres(horizontal: true, hauteur: 140, etiquettes: const ['Entrées', 'Sorties'], series: [
          SerieGraphique('Quantité', [es.entrees, es.sorties])
        ])),
  ];
}

/// Le nombre d'articles du classement (spécification : « top 10 »).
const _nombreTop = 10;
