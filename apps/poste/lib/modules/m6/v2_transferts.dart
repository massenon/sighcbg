import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../donnees/magasin.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import 'mvt_commun.dart' show stockLabel;
import 'v2_commun.dart';

/// TRANSFERT À DOUBLE VALIDATION, DÉCONDITIONNEMENT, DEMANDE DE RÉAPPROVISIONNEMENT (Direction, 06/12/2026). Les règles sont au domaine (`stock_v2.dart`) :
/// `stkExpedierTransfert` (le magasin est débité, le bon passe « en transit »), `stkReceptionnerTransfert` (la pharmacie est créditée, par une AUTRE personne),
/// `stkAnnulerTransfert` (un brouillon ne déplace rien, un bon en transit restitue le magasin), `stkDeconditionner`, `stkProposerTransfert`.
///
/// LE TRANSFERT DIRECT EN UN GESTE EST FERMÉ (Direction, 06/12/2026) : double validation seule. Les bons d'avant (émis en un geste) restent au registre, « réceptionnés ».

/// Le filtre « Statut » du registre des bons (un bon d'avant la double validation est « réceptionné »).
final filtreStatutTransfert = FiltreTableau(
    nom: 'statutTransfert', libelle: 'Statut', options: [for (final s in stkStatutsTransfert) OptionChamp(s.$1, s.$2)], correspond: (t, v) => stkStatutTransfert(t) == v);

final colonneStatutTransfert = ColonneTableau(
    cle: 'statutTransfert',
    libelle: 'Statut',
    valeur: (t) => stkStatutTransfert(t),
    texte: (t) => stkLibelleStatutTransfert(stkStatutTransfert(t)),
    rendu: (_, t) => BadgeSigh(stkLibelleStatutTransfert(stkStatutTransfert(t)), ton: tonEtatV2(stkStatutTransfert(t))));

/// La fiche d'un bon en BROUILLON : même forme qu'un bon émis, sans mouvement ni changement de stock.
Fiche bonBrouillon({required String date, required String demandeur, required String motif, required List<Fiche> lignes, required Iterable<Fiche> bons, required String auteur}) => {
      'date': date,
      'demandeur': demandeur,
      'motif': motif,
      'reference': referenceTransfert(bons),
      'lignes': [for (final l in lignes) {...l}],
      'nbLignes': lignes.length,
      'quantiteTotale': totalQuantite(lignes),
      'valeur': totalValeur(lignes),
      'statutTransfert': 'brouillon',
      'creePar': auteur,
      'produit': lignes.length == 1 ? lignes[0]['produit'] : '${lignes.length} articles',
      'unite': lignes.length == 1 ? lignes[0]['unite'] : '',
      'quantite': totalQuantite(lignes),
      'statut': 'actif',
    };

/// La pharmacie réceptionne : celui qui écrit les transferts, ou celui qui tient la dispensation (il reçoit la marchandise sans émettre de bon).
bool peutReceptionner(ContexteEcran c) => c.droit.editer || (c.donnees?.matrice.droit(c.role, 'm6-dispensation').editer ?? false);

/// Les commandes de ligne de la double validation. Une commande interdite ou sans objet est ABSENTE.
List<Widget> actionsDoubleValidation(BuildContext ecran, ContexteEcran c, Fiche t) {
  final statut = stkStatutTransfert(t);
  return [
    if (statut == 'brouillon' && c.droit.editer) BoutonSigh(libelle: 'Expédier', icone: LucideIcons.truck, taille: TailleBouton.sm, onPressed: () => _expedier(ecran, c, t)),
    if (statut == 'en_transit' && peutReceptionner(c)) BoutonSigh(libelle: 'Réceptionner', icone: LucideIcons.packageCheck, taille: TailleBouton.sm, onPressed: () => _receptionner(ecran, c, t)),
    if ((statut == 'brouillon' || statut == 'en_transit') && c.droit.annuler) BoutonIcone(icone: LucideIcons.ban, libelle: 'Annuler le bon', onPressed: () => _annuler(ecran, c, t)),
  ];
}

void _ecrire(BuildContext ecran, ContexteEcran c, Fiche bon, StkEtapeTransfert e, String message, String annulation) {
  final m = c.magasin;
  final avant = {for (final k in e.bonPatch.keys) k: bon[k]};
  final annulerProduits = ecrireCorrectifs(m.collection('produits'), e.produits);
  final annulerMouvements = ecrireMouvements(m, e.mouvements);
  m.collection('transferts').mettreAJour(bon['id'], e.bonPatch);
  m.journaliser('Transfert : ${stkLibelleStatutTransfert(e.bonPatch['statutTransfert'])}', 'M6', 'transferts', '${bon['reference']}', {'statutTransfert': bon['statutTransfert']}, e.bonPatch);
  ToastsSigh.afficher(ecran, message, type: TypeToast.succes, detail: '${bon['reference']} — ${bon['demandeur'] ?? ''}', messageAnnulation: annulation, annuler: () {
    annulerProduits();
    annulerMouvements();
    m.collection('transferts').mettreAJour(bon['id'], avant);
  });
}

Fiche _relu(ContexteEcran c, Fiche t) => c.magasin.collection('transferts').parId(t['id']) ?? t;

Future<void> _expedier(BuildContext ecran, ContexteEcran c, Fiche t) async {
  final ok = await confirmerSigh(ecran,
      titre: 'Expédier le bon ${t['reference']} ?',
      message: 'Première validation : le magasin est débité et le bon passe « en transit ». La pharmacie ne sera créditée qu’à la réception, par une autre personne.',
      libelleOk: 'Expédier');
  if (!ok || !ecran.mounted) return;
  final m = c.magasin;
  try {
    final bon = _relu(c, t);
    final e = stkExpedierTransfert(
        bon: bon,
        produits: m.collection('produits').actives,
        mouvementsExistants: m.collection('mouvements').toutes,
        instant: c.aujourdhui.toIso8601String(),
        utilisateur: acteur(c).nom,
        utilisateurId: acteur(c).utilisateurId);
    _ecrire(ecran, c, bon, e, 'Bon expédié — en transit vers la pharmacie.', 'Expédition annulée — le magasin est restitué.');
  } on StkRefus catch (e) {
    direRefus(ecran, e);
  }
}

Future<void> _receptionner(BuildContext ecran, ContexteEcran c, Fiche t) async {
  final ok = await confirmerSigh(ecran,
      titre: 'Réceptionner le bon ${t['reference']} ?', message: 'Seconde validation : la pharmacie est créditée des quantités du bon. Compter la marchandise avant de valider.', libelleOk: 'Réceptionner');
  if (!ok || !ecran.mounted) return;
  final m = c.magasin;
  try {
    final bon = _relu(c, t);
    final e = stkReceptionnerTransfert(
        bon: bon,
        produits: m.collection('produits').actives,
        mouvementsExistants: m.collection('mouvements').toutes,
        instant: c.aujourdhui.toIso8601String(),
        utilisateur: acteur(c).nom,
        utilisateurId: acteur(c).utilisateurId);
    _ecrire(ecran, c, bon, e, 'Bon réceptionné — la pharmacie est créditée.', 'Réception annulée — le bon est de nouveau en transit.');
  } on StkRefus catch (e) {
    direRefus(ecran, e);
  }
}

Future<void> _annuler(BuildContext ecran, ContexteEcran c, Fiche t) async {
  final enTransit = stkStatutTransfert(t) == 'en_transit';
  final motif = await demanderMotif(ecran,
      titre: 'Annuler le bon ${t['reference']} ?',
      message: enTransit ? 'Le bon est en transit : son annulation RESTITUE le magasin (un mouvement de retour par ligne).' : 'Le brouillon n’a rien déplacé : il est marqué « annulé » et reste lisible.',
      libelleOk: 'Annuler le bon',
      dangereux: true);
  if (motif == null || !ecran.mounted) return;
  final m = c.magasin;
  try {
    final bon = _relu(c, t);
    final e = stkAnnulerTransfert(
        bon: bon, produits: m.collection('produits').actives, mouvementsExistants: m.collection('mouvements').toutes, motif: motif, instant: c.aujourdhui.toIso8601String(), utilisateur: acteur(c).nom);
    _ecrire(ecran, c, bon, e, enTransit ? 'Bon annulé — le magasin est restitué.' : 'Brouillon annulé.', 'Annulation défaite.');
  } on StkRefus catch (e) {
    direRefus(ecran, e);
  }
}

/// LE DÉCONDITIONNEMENT : des boîtes du magasin deviennent des unités à la pharmacie. Seuls les articles dont la fiche dit « Unités par boîte » sont proposés.
void ouvrirDeconditionnement(BuildContext ecran, ContexteEcran c) {
  final m = c.magasin;
  final candidats = trierPar([
    for (final p in m.collection('produits').actives)
      if (nombreOuZero(p['unitesParBoite']) > 1 && nombreOuZero(p['stockGros']) > 0) p
  ], (p) => p['designation']);
  if (candidats.isEmpty) {
    ToastsSigh.afficher(ecran, 'CONDITIONNEMENT_ABSENT : aucun article du magasin ne porte « Unités par boîte ».',
        type: TypeToast.attention, detail: 'Renseigner « Unités par boîte » à la fiche du produit (Référentiel produits), puis recommencer.', duree: const Duration(seconds: 10));
    return;
  }
  final f = ControleurFormulaire([
    ChampDef(nom: 'produitId', libelle: 'Article', type: TypeChamp.select, requis: true, sansPreselection: true, recherche: true, col: ColChamp.plein, options: [
      for (final p in candidats) OptionChamp('${p['id']}', '${p['designation']} — ${nombre(p['stockGros'])} boîte(s) au magasin, ${nombre(p['unitesParBoite'])} unité(s) par boîte')
    ]),
    const ChampDef(nom: 'boites', libelle: 'Nombre de boîtes à ouvrir', type: TypeChamp.nombre, requis: true),
  ]);
  afficherModale<void>(ecran,
      titre: 'Déconditionner des boîtes',
      sousTitre: 'Les boîtes sortent du magasin ; leurs unités entrent à la pharmacie. La valeur du stock ne change pas.',
      taille: TailleModale.md,
      corps: FormulaireSigh(controleur: f),
      pied: (fermer) => [
            BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
            BoutonSigh(
                libelle: 'Déconditionner',
                icone: LucideIcons.packageOpen,
                onPressed: () {
                  final v = f.valider();
                  if (v == null) {
                    ToastsSigh.afficher(ecran, 'Le formulaire comporte des erreurs.', type: TypeToast.erreur);
                    return;
                  }
                  final p = m.collection('produits').parId(v['produitId']);
                  if (p == null) return;
                  try {
                    final r = stkDeconditionner(
                        produit: p, boites: nombreOuZero('${v['boites']}'.replaceAll(',', '.')), mouvementsExistants: m.collection('mouvements').toutes, instant: c.aujourdhui.toIso8601String(), utilisateur: acteur(c).nom);
                    final annulerProduit = ecrireCorrectifs(m.collection('produits'), [(id: p['id'], patch: r.patch, avant: r.avant)]);
                    final annulerMouvements = ecrireMouvements(m, r.mouvements);
                    fermer();
                    ToastsSigh.afficher(ecran, 'Déconditionnement enregistré — ${nombre(r.unites)} unité(s) à la pharmacie.',
                        type: TypeToast.succes, detail: '${p['designation']}', messageAnnulation: 'Déconditionnement annulé — les boîtes reviennent au magasin.', annuler: () {
                      annulerProduit();
                      annulerMouvements();
                    });
                  } on StkRefus catch (e) {
                    direRefus(ecran, e);
                  }
                }),
          ]).whenComplete(f.dispose);
}

/// LA DEMANDE DE RÉAPPROVISIONNEMENT de la pharmacie : les articles dont le stock de détail est au seuil ou dessous, et la quantité proposée (bornée par ce que le
/// magasin détient). « Créer le brouillon » en fait un bon de transfert EN BROUILLON : il reste à l'expédier, puis à le réceptionner.
void ouvrirDemandeReappro(BuildContext ecran, ContexteEcran c) {
  final m = c.magasin;
  final props = stkProposerTransfert(m.collection('produits').actives);
  afficherModale<void>(ecran,
      titre: 'Réapprovisionner la pharmacie',
      sousTitre: 'Articles de la pharmacie au seuil minimum ou dessous, que le magasin détient.',
      taille: TailleModale.xl,
      corps: props.isEmpty
          ? const VideSigh('Aucun article de la pharmacie n’est au seuil : rien à réapprovisionner.', icone: LucideIcons.circleCheck)
          : MiniTableauSigh(colonnes: [
              ColonneMini('Article', (r) => '${r['designation']}'),
              ColonneMini('Pharmacie', (r) => nombre(r['stock']), droite: true),
              ColonneMini('Seuil minimum', (r) => nombre(r['minimum']), droite: true),
              ColonneMini('Seuil maximum', (r) => r['maximum'] == null ? 'Non fixé' : nombre(r['maximum']), droite: true),
              ColonneMini('Magasin', (r) => nombre(r['gros']), droite: true),
              ColonneMini('À transférer', (r) => nombre(r['quantite']), droite: true),
              ColonneMini('Base', (r) => '${r['base']}'),
            ], lignes: [
              for (final p in props)
                {'designation': p.produit['designation'], 'stock': p.stock, 'minimum': p.minimum, 'maximum': p.maximum, 'gros': p.produit['stockGros'], 'quantite': p.quantite, 'base': p.base}
            ]),
      pied: (fermer) => [
            BoutonSigh(libelle: 'Fermer', variante: VarianteBouton.secondaire, onPressed: fermer),
            if (props.isNotEmpty && c.droit.editer)
              BoutonSigh(
                  libelle: 'Créer le brouillon de transfert',
                  icone: LucideIcons.filePlus,
                  onPressed: () {
                    var lignes = <Fiche>[];
                    try {
                      for (final p in props) {
                        lignes = ajouterLigneTransfert(lignes: lignes, produitId: '${p.produit['id']}', quantite: p.quantite, produits: m.collection('produits').actives, lots: m.collection('lots').actives);
                      }
                    } on RefusStock catch (e) {
                      ToastsSigh.afficher(ecran, e.motif, type: TypeToast.erreur, detail: e.detail);
                      return;
                    }
                    final col = m.collection('transferts');
                    final ins = col.inserer(
                        bonBrouillon(date: iso(c.aujourdhui), demandeur: stockLabel('detail'), motif: 'Réapprovisionnement sur seuil', lignes: lignes, bons: col.toutes, auteur: acteur(c).nom),
                        prefixe: 'TRF');
                    fermer();
                    ToastsSigh.afficher(ecran, 'Brouillon de transfert ${ins.fiche['reference']} créé — ${nombre(lignes.length)} article(s).',
                        type: TypeToast.succes, detail: 'À expédier par le magasin, puis à réceptionner par la pharmacie.', annuler: ins.annuler, messageAnnulation: 'Brouillon retiré (archivé).');
                  }),
          ]);
}
