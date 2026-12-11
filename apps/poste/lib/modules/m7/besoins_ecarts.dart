import 'package:flutter/material.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../donnees/magasin.dart';
import '../../impression/piece.dart';
import '../../shell/contexte_ecran.dart';
import 'besoins_commun.dart';
import 'v2_ecarts.dart';

/// L'état des manquants imprimé : le total de la valeur est refait depuis les lignes.
PieceA4 pieceEcarts(List<Fiche> rows,
    {required String utilisateur,
    required DateTime edite,
    required String reference}) {
  return PieceA4(
    titre: 'État des écarts de livraison',
    sousTitre: 'Manquants à reporter sur les prochaines livraisons',
    reference: reference,
    utilisateur: utilisateur,
    edite: edite,
    cartouche: [
      ('Écarts constatés', nombre(rows.length)),
      ('Valeur totale', money(rows.fold<num>(0, (a, r) => a + n(r['valeur'])))),
      ('Date d’édition', dateFR(edite)),
      ('Établi par', utilisateur),
    ],
    blocs: [
      BlocTableau(TableauEtat(colonnes: [
        ColonneEtat(libelle: 'N° BL', valeur: (r) => r['bl']),
        ColonneEtat(libelle: 'Fournisseur', valeur: (r) => r['fournisseur']),
        ColonneEtat(libelle: 'Article', valeur: (r) => r['produit']),
        ColonneEtat(libelle: 'Commandé', valeur: (r) => r['commande_qte'], droite: true),
        ColonneEtat(libelle: 'Livré', valeur: (r) => r['livree'], droite: true),
        ColonneEtat(libelle: 'Écart', valeur: (r) => r['ecart'], droite: true),
        ColonneEtat(
            libelle: 'Valeur',
            valeur: (r) => m(r['valeur']),
            droite: true,
            somme: (r) => n(r['valeur'])),
      ], lignes: rows)),
    ],
    signatures: const [
      Signature('Le Gestionnaire de Stock', qualite: PaiQualite.gestionnaireStock),
      Signature('La Direction', qualite: PaiQualite.daf),
    ],
  );
}

/// `m7-ecarts` — « Écarts de livraison » : ce que la réception n'a pas accepté (manquant, endommagé, péremption trop courte, erreur de référence), ouvert par le
/// pointage et TRAITÉ ici (avoir du fournisseur, relivraison du reliquat, clôture). Depuis le 06/12/2026 l'écran n'est plus en lecture seule : le corps et les
/// gestes sont dans `v2_ecarts.dart`, les règles dans `packages/domaine` (`achats/achats_v2.dart`). Un bon d'avant cette vague y figure par ses lignes en écart.
class EcranEcarts extends StatelessWidget with EcranMaquette {
  const EcranEcarts({super.key});

  @override
  String get titre => 'Écarts de livraison';

  @override
  String get description =>
      'Suivi des manquants entre commande et livraison, avec prise en compte automatique lors de la livraison suivante.';

  @override
  String get regle =>
      'Un écart est ouvert par la réception : manquant, endommagé, péremption trop courte ou erreur de référence. Il se traite par un avoir du fournisseur, une relivraison du reliquat ou une clôture motivée ; tant qu’il est ouvert, la facture n’est payable qu’à hauteur de ce qui est reçu.';

  @override
  Widget build(BuildContext context) => const CorpsEcarts();
}
