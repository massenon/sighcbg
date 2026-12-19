import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/plages_codes.dart';
import '../../core/service_installation.dart';
import '../../donnees/magasin.dart';
import '../../donnees/reglages_clinique_poste.dart';
import '../../donnees/service_droits.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../../shell/gestes_ecran.dart';
import 'besoins_commun.dart';
import 'v2_commun.dart';

/// BONS DE COMMANDE, DEUXIÈME VAGUE (Direction, 06/12/2026) : conversion d'un besoin approuvé, envoi au fournisseur, génération de la réception, duplication,
/// annulation, commande née des alertes de stock. Les règles sont dans `packages/domaine` (`achats/achats_v2.dart`, `achats/commandes.dart`).

/// CRÉE une commande : identité par le contenu (même fournisseur, même jour, mêmes lignes = UNE commande), référence définitive ou provisoire selon le poste,
/// refus nommés. Rend la fiche créée et de quoi l'annuler ; `null` quand rien n'a été écrit (le refus ou la fusion a été DIT).
({Fiche fiche, VoidCallback annuler})? creerCommande(BuildContext ecran, ContexteEcran c, Fiche saisie, List<Fiche> lignes) {
  final col = c.magasin.collection('commandes');
  final jour = iso(c.aujourdhui);
  final emp = commandeEmpreinte(fournisseur: saisie['fournisseur'], jour: saisie['date'] ?? jour, lignes: lignes);
  final identique = commandeDeMemeContenu(col.toutes, emp);
  if (identique != null) {
    dire(ecran,
        'Cette commande existe déjà (${commandeReferenceAffichee(identique['reference'])}) : même fournisseur, même jour, mêmes lignes. Elle est fusionnée avec la première, aucune seconde commande n’est créée.',
        type: TypeToast.info, duree: const Duration(seconds: 8));
    return null;
  }
  final idContenu = commandeIdContenu(emp);
  if (col.parId(idContenu) != null) {
    dire(ecran, 'Une commande identique (${commandeReferenceAffichee(col.parId(idContenu)!['reference'])}) est archivée : la restaurer plutôt que d’en créer une autre.', type: TypeToast.erreur);
    return null;
  }
  final Fiche res;
  try {
    res = commandeEnregistree(
        saisie: saisie,
        lignes: lignes,
        fournisseurs: c.magasin.collection('fournisseurs').actives,
        commandes: col.toutes,
        jour: jour,
        validateur: ReglagesClinique.libelleValidateurAchats(c.magasin, c.aujourdhui),
        peutValider: estArbitre(c.role, droitsGestesEcran(c)),
        // Un FILEUL (rattaché ou non) n'attribue que des références PROVISOIRES `BC-<année>-P<poste>-nnnn` : le rang définitif vient de la mère.
        referenceSuivante: () => ServiceInstallation.de(c.magasin).modeFileul || ServiceDroits.de(c.magasin).estFileul
            ? commandeReferenceProvisoirePoste(date: saisie['date'] ?? jour, poste: c.magasin.etiquettePoste, commandes: col.toutes)
            : PlagesNumeros.de(c.magasin).reference('commandes', 'achats.commandes', col.toutes, date: c.aujourdhui));
  } on RefusAchat catch (e) {
    dire(ecran, e.motif, type: TypeToast.erreur);
    return null;
  }
  final ins = col.inserer({...res, 'id': idContenu, 'creePar': acteur(c).nom, 'statut': 'actif'}, prefixe: 'COM');
  return (fiche: ins.fiche, annuler: ins.annuler);
}

/// CONVERTIR EN BON DE COMMANDE, en un clic : le fournisseur est celui que nomment le plus d'articles du besoin ; s'il ne se lit nulle part, il se choisit.
/// La commande naît « en attente de validation Direction » (RG-04) ; le besoin passe en préparation et PORTE la référence de sa commande.
Future<void> convertirBesoinEnCommande(BuildContext ecran, Fiche bon) async {
  final c = ContexteEcran.of(ecran);
  final suspendus = {
    for (final f in c.magasin.collection('fournisseurs').actives)
      if (achStatutFournisseur(f) == 'suspendu') '${f['code']}'
  };
  var fournisseur = achFournisseurHabituel(lignesDeBonAchat(bon), c.magasin.collection('produits').actives);
  if (fournisseur != null && (suspendus.contains(fournisseur) || !optionsFournisseurs(c.magasin).any((o) => o.valeur == fournisseur))) fournisseur = null;
  if (fournisseur == null) {
    final options = [for (final o in optionsFournisseurs(c.magasin)) if (!suspendus.contains(o.valeur)) o];
    final f = ControleurFormulaire([
      ChampDef(nom: 'fournisseur', libelle: 'Fournisseur de la commande', type: TypeChamp.select, requis: true, col: ColChamp.plein, recherche: true, options: options),
    ]);
    fournisseur = await afficherModale<String>(ecran,
        titre: 'Convertir le besoin ${bon['reference']} en bon de commande',
        sousTitre: 'Aucun fournisseur habituel ne se lit sur les articles du besoin : choisir celui de la commande.',
        taille: TailleModale.sm,
        corps: FormulaireSigh(controleur: f),
        pied: (fermer) => [
              BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
              BoutonSigh(
                  libelle: 'Créer le bon de commande',
                  icone: LucideIcons.shoppingCart,
                  onPressed: () {
                    final v = f.valider();
                    if (v != null) Navigator.of(ecran, rootNavigator: true).pop('${v['fournisseur']}');
                  }),
            ]);
    if (fournisseur == null || !ecran.mounted) return;
  }
  final ({Fiche saisie, List<Fiche> lignes}) conv;
  try {
    conv = achConvertirBesoin(bon: bon, fournisseur: fournisseur, jour: iso(c.aujourdhui));
  } on AchRefus catch (e) {
    refuserAch(ecran, e);
    return;
  }
  final cree = creerCommande(ecran, c, conv.saisie, conv.lignes);
  if (cree == null) return;
  final annulerBon = c.magasin.collection('besoins').mettreAJour(bon['id'], {
    ...versCommandeBesoin(utilisateur: acteur(c).nom, maintenant: c.aujourdhui.toIso8601String()),
    'commandeRef': cree.fiche['reference'],
  });
  c.magasin.journaliser('Conversion d’un besoin en bon de commande', 'M7', 'Besoin', '${bon['reference']}', null, {'commande': cree.fiche['reference'], 'fournisseur': fournisseur});
  dire(ecran, 'Besoin ${bon['reference']} converti en bon de commande ${commandeReferenceAffichee(cree.fiche['reference'])}.',
      type: TypeToast.succes,
      detail: '${cree.fiche['fournisseurNom']} — ${money(cree.fiche['montant'])}. La commande attend la validation de la Direction avant son envoi au fournisseur.',
      duree: const Duration(seconds: 8),
      annuler: () {
        annulerBon();
        cree.annuler();
      });
}

/// ENVOYER au fournisseur une commande validée.
void envoyerCommande(BuildContext ecran, Fiche cm) {
  final c = ContexteEcran.of(ecran);
  final Fiche patch;
  try {
    patch = achEnvoyerCommande(cm, jour: iso(c.aujourdhui), par: acteur(c).nom);
  } on AchRefus catch (e) {
    refuserAch(ecran, e);
    return;
  }
  final annuler = c.magasin.collection('commandes').mettreAJour(cm['id'], patch);
  dire(ecran, 'Commande ${commandeReferenceAffichee(cm['reference'])} envoyée à ${cm['fournisseurNom']}.', type: TypeToast.succes, annuler: annuler);
}

/// ANNULER une commande : motif obligatoire, refusée dès qu'un bon de livraison lui est rattaché.
Future<void> annulerCommande(BuildContext ecran, Fiche cm) async {
  final c = ContexteEcran.of(ecran);
  final motif = await confirmerAvecMotif(ecran,
      titre: 'Annuler la commande ${cm['reference']} ?',
      message: 'La commande est conservée (rien n’est supprimé) et porte son motif d’annulation. Une commande déjà livrée, même en partie, ne s’annule pas.',
      libelleOk: 'Annuler la commande',
      dangereux: true);
  if (motif == null || !ecran.mounted) return;
  final Fiche patch;
  try {
    patch = achAnnulerCommande(cm, livraisons: c.magasin.collection('livraisons').actives, motif: motif, par: acteur(c).nom, le: c.aujourdhui.toIso8601String());
  } on AchRefus catch (e) {
    refuserAch(ecran, e);
    return;
  }
  final annuler = c.magasin.collection('commandes').mettreAJour(cm['id'], patch);
  dire(ecran, 'Commande ${commandeReferenceAffichee(cm['reference'])} annulée.', type: TypeToast.succes, annuler: annuler);
}

/// GÉNÉRER LA RÉCEPTION : annoncer un bon de livraison sur la commande (numéro du bon du fournisseur, date, dépôt de destination). Le bon naît « en attente de
/// contrôle » avec ce qui reste à livrer ; il se pointe à l'écran des réceptions. Plusieurs bons par commande : une livraison partielle se complète.
void genererReception(BuildContext ecran, Fiche cm, {void Function(Fiche bl)? apres}) {
  final c = ContexteEcran.of(ecran);
  final livraisons = c.magasin.collection('livraisons');
  final reste = [for (final l in achResteALivrer(cm, livraisons.actives)) if (n(l['reste']) > 0) l];
  final f = ControleurFormulaire([
    const ChampDef(nom: 'numeroBLFournisseur', libelle: 'N° du bon de livraison du fournisseur', requis: true, indicatif: 'Numéro porté par le bon signé'),
    const ChampDef(nom: 'date', libelle: 'Date de livraison', type: TypeChamp.date, requis: true),
    ChampDef(nom: 'depot', libelle: 'Dépôt de destination', type: TypeChamp.select, requis: true, options: optionsDepots()),
    const ChampDef(nom: 'observations', libelle: 'Observations', type: TypeChamp.textarea, lignes: 2, col: ColChamp.plein),
  ], {
    'date': iso(c.aujourdhui),
    'depot': achDepotDe(null)
  });
  afficherModale<void>(ecran,
      titre: 'Générer la réception — commande ${cm['reference']}',
      sousTitre: '${cm['fournisseurNom']} : ${reste.length} article(s) restent à livrer',
      taille: TailleModale.lg,
      corps: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        FormulaireSigh(controleur: f),
        const SizedBox(height: 12),
        MiniTableauSigh(colonnes: [
          ColonneMini('Article', (l) => '${l['produit']}'),
          ColonneMini('Commandé', (l) => qte(l['commandee']), droite: true),
          ColonneMini('Déjà reçu', (l) => qte(l['recue']), droite: true),
          ColonneMini('Reste à livrer', (l) => qte(l['reste']), droite: true),
        ], lignes: reste),
      ]),
      pied: (fermer) => [
            BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
            BoutonSigh(
                libelle: 'Annoncer le bon de livraison',
                icone: LucideIcons.packagePlus,
                onPressed: () {
                  final v = f.valider();
                  if (v == null) {
                    dire(ecran, 'Le formulaire comporte des erreurs.', type: TypeToast.erreur);
                    return;
                  }
                  final Fiche bl;
                  try {
                    bl = achPreparerLivraison(commande: cm, livraisons: livraisons.toutes, saisie: v);
                  } on AchRefus catch (e) {
                    refuserAch(ecran, e);
                    return;
                  }
                  final ins = livraisons.inserer({...bl, 'statut': 'actif'}, prefixe: 'LIV');
                  fermer();
                  if (apres != null) {
                    apres(ins.fiche);
                    return;
                  }
                  dire(ecran, 'Bon de livraison ${bl['reference']} annoncé — en attente de contrôle.',
                      type: TypeToast.succes, detail: 'Il se pointe à l’écran « Réceptions & contrôles ».', annuler: ins.annuler);
                }),
          ]);
}

/// Les fournisseurs que les ALERTES de stock désignent (propositions du stock par fournisseur habituel), avec leurs lignes proposées.
Map<String, List<Fiche>> lignesParFournisseurDepuisAlertes(Magasin m) {
  final propositions = [for (final p in stkProposerCommande(m.collection('produits').actives)) (produit: p.produit, quantite: p.quantite)];
  final out = <String, List<Fiche>>{};
  for (final o in optionsFournisseurs(m)) {
    final l = achLignesDepuisAlertes(propositions, o.valeur);
    if (l.isNotEmpty) out[o.valeur] = l;
  }
  return out;
}
