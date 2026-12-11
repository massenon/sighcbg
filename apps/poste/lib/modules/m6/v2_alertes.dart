import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../donnees/magasin.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import 'v2_commun.dart';
import 'v2_transferts.dart';

/// ALERTES & SEUILS — les propositions et le paramétrage (Direction, 06/12/2026). L'alerte SIGNALE et PROPOSE ; elle ne commande pas : la proposition de commande
/// s'imprime et s'exporte pour le bon de besoins (circuit des achats, validé par la Direction), la proposition de transfert devient un brouillon de bon.
List<OngletDef> ongletsPropositions(ContexteEcran c, List<Fiche> produits) {
  final commande = stkProposerCommande(produits);
  final transfert = stkProposerTransfert(produits);
  List<Fiche> lignes(List<StkProposition> l, String champStock) => [
        for (final p in l)
          {
            'id': p.produit['id'],
            'code': p.produit['code'],
            'designation': p.produit['designation'],
            'fournisseur': p.produit['fournisseur'] ?? '',
            'stock': p.stock,
            'minimum': p.minimum,
            'maximum': p.maximum,
            'gros': p.produit['stockGros'],
            'quantite': p.quantite,
            'base': p.base,
            // RG-02 : la commande est estimée au prix d'achat ; sans prix d'achat, « à valoriser ».
            'montant': stkValeurVente(p.produit, p.quantite),
          }
      ];
  List<ColonneTableau> colonnes({required bool commande}) => [
        const ColonneTableau(cle: 'code', libelle: 'Code'),
        const ColonneTableau(cle: 'designation', libelle: 'Désignation'),
        if (commande) const ColonneTableau(cle: 'fournisseur', libelle: 'Fournisseur habituel'),
        ColonneTableau(cle: 'stock', libelle: commande ? 'Stock total' : 'Pharmacie', droite: true, texte: (r) => nombre(r['stock'])),
        ColonneTableau(cle: 'minimum', libelle: 'Seuil minimum', droite: true, texte: (r) => nombre(r['minimum'])),
        ColonneTableau(cle: 'maximum', libelle: 'Seuil maximum', droite: true, texte: (r) => r['maximum'] == null ? 'Non fixé' : nombre(r['maximum'])),
        if (!commande) ColonneTableau(cle: 'gros', libelle: 'Magasin', droite: true, texte: (r) => nombre(r['gros'])),
        ColonneTableau(cle: 'quantite', libelle: commande ? 'À commander' : 'À transférer', droite: true, texte: (r) => nombre(r['quantite'])),
        const ColonneTableau(cle: 'base', libelle: 'Base de la proposition'),
        if (commande) ColonneTableau(cle: 'montant', libelle: 'Estimation (prix d’achat)', droite: true, valeur: (r) => r['montant'], texte: (r) => montantV2(r['montant'])),
      ];
  List<Widget> actionsSeuils(BuildContext ctx, Fiche r) => [
        if (c.donnees?.matrice.droit(c.role, 'm6-produits').editer ?? false)
          BoutonIcone(icone: LucideIcons.slidersHorizontal, libelle: 'Paramétrer les seuils', onPressed: () => parametrerSeuils(ctx, c, c.magasin.collection('produits').parId(r['id']))),
      ];
  return [
    OngletDef(
        id: 'commande',
        libelle: 'Proposition de commande',
        compte: commande.length,
        construire: (ctx) => TableauSigh(
              titre: 'Proposition de commande fournisseur',
              lignes: lignes(commande, 'stock'),
              colonnes: colonnes(commande: true),
              nomExport: 'proposition-commande',
              proposerImport: false,
              messageVide: 'Aucun article au seuil minimum : rien à commander.',
              filtres: [FiltreTableau(nom: 'fournisseur', libelle: 'Fournisseur', options: optionsDistinctes(lignes(commande, 'stock'), 'fournisseur'))],
              actions: [BoutonSigh(libelle: 'Exprimer le besoin (achats)', icone: LucideIcons.clipboardList, taille: TailleBouton.sm, variante: VarianteBouton.secondaire, onPressed: () => c.aller('m7-besoins'))],
              actionsLigne: actionsSeuils,
            )),
    OngletDef(
        id: 'transfert',
        libelle: 'Transfert gros → détail',
        compte: transfert.length,
        construire: (ctx) => TableauSigh(
              titre: 'Proposition de transfert vers la pharmacie',
              lignes: lignes(transfert, 'stockDetail'),
              colonnes: colonnes(commande: false),
              nomExport: 'proposition-transfert',
              proposerImport: false,
              messageVide: 'Aucun article de la pharmacie n’est au seuil : rien à transférer.',
              actions: [
                if (transfert.isNotEmpty && (c.donnees?.matrice.droit(c.role, 'm6-transferts').editer ?? false))
                  BoutonSigh(libelle: 'Préparer le transfert', icone: LucideIcons.arrowLeftRight, taille: TailleBouton.sm, onPressed: () => ouvrirDemandeReappro(ctx, c)),
              ],
              actionsLigne: actionsSeuils,
            )),
  ];
}

/// LE PARAMÉTRAGE DES SEUILS d'un article : minimum (le seuil d'alerte) et maximum. Un seuil vide n'est pas un seuil de zéro ; un maximum sous le minimum est refusé
/// en le nommant. La fiche est corrigée (annulable), le geste journalisé par la collection.
void parametrerSeuils(BuildContext ecran, ContexteEcran c, Fiche? p) {
  if (p == null) return;
  String txt(Object? v) => v is num ? (v == v.truncate() ? '${v.truncate()}' : '$v') : '';
  final f = ControleurFormulaire(const [
    ChampDef(nom: 'seuilAlerte', libelle: 'Seuil minimum (alerte)', aide: 'Au seuil ou dessous, l’article est proposé à la commande.'),
    ChampDef(nom: 'seuilMax', libelle: 'Seuil maximum', aide: 'La proposition remonte le stock jusqu’à ce seuil. Vide : elle remonte au minimum.'),
  ], {
    'seuilAlerte': txt(p['seuilAlerte']),
    'seuilMax': txt(p['seuilMax']),
  });
  afficherModale<void>(ecran,
      titre: 'Seuils — ${p['designation']}',
      sousTitre: '${p['code'] ?? ''}',
      taille: TailleModale.md,
      corps: FormulaireSigh(controleur: f),
      pied: (fermer) => [
            BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
            BoutonSigh(
                libelle: 'Enregistrer les seuils',
                icone: LucideIcons.save,
                onPressed: () {
                  final r = stkRefuserSeuils(f['seuilAlerte'], f['seuilMax'], designation: '${p['designation']}');
                  if (r != null) {
                    direRefus(ecran, r);
                    return;
                  }
                  num? n(Object? v) => num.tryParse('${v ?? ''}'.trim().replaceAll(',', '.'));
                  final undo = c.magasin.collection('produits').mettreAJour(p['id'], {'seuilAlerte': n(f['seuilAlerte']), 'seuilMax': n(f['seuilMax']), 'seuilAValider': false});
                  fermer();
                  ToastsSigh.afficher(ecran, 'Seuils enregistrés.', type: TypeToast.succes, detail: '${p['designation']}', annuler: undo);
                }),
          ]).whenComplete(f.dispose);
}
