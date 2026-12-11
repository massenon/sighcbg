import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../donnees/magasin.dart';
import '../../impression/apercu.dart';
import '../../impression/piece.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';

/// INVENTAIRES — la feuille de comptage À L'AVEUGLE et l'impact comptable (Direction, 06/12/2026).

/// LA FEUILLE DE COMPTAGE : l'article, son emplacement, son unité, une case vide. NI stock théorique NI prix : celui qui compte ne sait pas ce que le système attend.
PieceA4 pieceFeuilleComptage(ContexteEcran c) {
  final lignes = stkFeuilleComptage(c.magasin.collection('produits').actives);
  return PieceA4(
    titre: 'Feuille de comptage d’inventaire',
    sousTitre: 'Comptage à l’aveugle — ${nombre(lignes.length)} article(s)',
    reference: PieceA4.reference_(c.aujourdhui, ImpressionPoste.prochainNumero()),
    utilisateur: acteur(c).nom,
    edite: c.aujourdhui,
    cartouche: const [('Magasin compté', '……………………………………'), ('Date du comptage', '……………………'), ('Compté par', '……………………………………')],
    tableaux: [
      TableauEtat(colonnes: [
        ColonneEtat(libelle: 'Emplacement', valeur: (x) => x['emplacement']),
        ColonneEtat(libelle: 'Code', valeur: (x) => x['code'] ?? ''),
        ColonneEtat(libelle: 'Désignation', valeur: (x) => x['designation']),
        ColonneEtat(libelle: 'Unité', valeur: (x) => x['unite'] ?? ''),
        ColonneEtat(libelle: 'Quantité comptée', valeur: (x) => ''),
        ColonneEtat(libelle: 'Observation', valeur: (x) => ''),
      ], lignes: lignes),
    ],
    signatures: const [Signature('Le Compteur', mention: 'Compté'), Signature('Le Gestionnaire de Stock', mention: 'Contrôlé', qualite: PaiQualite.gestionnaireStock)],
  );
}

/// L'IMPACT COMPTABLE d'un inventaire validé (`stkImpactInventaire`) : une charge pour les manquants, un produit pour les excédents. Depuis le 06/12/2026 (Direction), la
/// validation de la feuille PASSE l'écriture équilibrée (`stkEcrituresImpact`, comptes lus à l'automatisation du plan) ; cette vue rappelle l'impact et la mention à valider.
void voirImpactInventaire(BuildContext ecran, Fiche inventaire) {
  final impacts = stkImpactInventaire(inventaire);
  afficherModale<void>(ecran,
      titre: 'Impact comptable — ${inventaire['reference'] ?? ''}',
      sousTitre: 'Ce que la régularisation a écrit au journal (brouillon, pièce équilibrée).',
      taille: TailleModale.md,
      corps: impacts.isEmpty
          ? const VideSigh('Aucun écart valorisé : la régularisation n’a pas d’impact comptable.', icone: LucideIcons.circleCheck)
          : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              MiniTableauSigh(colonnes: [
                ColonneMini('Libellé', (r) => '${r['libelle']}'),
                ColonneMini('Sens', (r) => r['sens'] == 'charge' ? 'Charge (le stock baisse)' : 'Produit (le stock monte)'),
                ColonneMini('Montant', (r) => money(r['montant']), droite: true),
              ], lignes: [for (final i in impacts) i.toMap()]),
              const SizedBox(height: 12),
              const NoteSigh(stkEcritureAValider, ton: TonSigh.info),
            ]),
      pied: (fermer) => [BoutonSigh(libelle: 'Fermer', variante: VarianteBouton.secondaire, onPressed: fermer)]);
}
