import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../donnees/magasin.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import 'v2_commun.dart';
import 'v4_filtres.dart' show filtreDistinctV4, filtrePeriodeV4;

/// DISPENSATION (Direction, 06/12/2026) : le REGISTRE des ordonnances servies après paiement (pièce de caisse réglée, normalisée MECeF ou non) et des bons du personnel
/// M10 (sortis du stock à leur émission, sans facture DGI), filtrable « à délivrer / partiel / délivré » ; la remise se confirme par le moteur de délivrance existant
/// (sortie FEFO). Le BON DE RETOUR d'une dispensation : `stkBonRetour` (les unités non entamées reviennent au stock de détail) ; pour un CLIENT LIBRE, le bon naît
/// « à valider » et sa validation (`stkValiderRetourClientLibre`, RL-CL-10) réintègre le médicament non ouvert à SON LOT D'ORIGINE. Les bons d'une dispensation sont
/// portés par la dispensation elle-même (`retours`) : aucune collection nouvelle.

/// Le registre des ordonnances servies et des bons M10. [delivrer] : ouvre la délivrance d'une ordonnance (le geste existant de l'écran).
class SectionRegistreDispensation extends StatelessWidget {
  const SectionRegistreDispensation({super.key, required this.delivrer});
  final void Function(BuildContext ecran, Fiche ordonnance) delivrer;

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final m = c.magasin;
    return ListenableBuilder(
        listenable: Listenable.merge([m.collection('ordonnances'), m.collection('factures'), m.collection(colBonsPersonnel)]),
        builder: (context, _) {
          final lignes = stkRegistreDispensation(
              ordonnances: m.collection('ordonnances').actives, factures: m.collection('factures').actives, bonsM10: m.collection(colBonsPersonnel).actives);
          return TableauSigh(
            titre: 'Registre des ordonnances servies',
            lignes: lignes,
            taillePage: 10,
            triInitial: 'date',
            sensInitial: 'desc',
            nomExport: 'registre-dispensation',
            proposerImport: false,
            messageVide: 'Aucune ordonnance réglée à servir.',
            filtres: [
              FiltreTableau(nom: 'etat', libelle: 'État', options: [for (final x in stkEtatsDispensation) OptionChamp(x.$1, x.$2)]),
              const FiltreTableau(nom: 'source', libelle: 'Origine', options: [OptionChamp('ordonnance', 'Ordonnance réglée'), OptionChamp('bon_m10', 'Bon du personnel M10')]),
              // 08/12/2026 : prescripteur et période.
              filtreDistinctV4('_prescripteur', 'Prescripteur', lignes, champ: 'prescripteur'),
              filtrePeriodeV4(c),
            ],
            colonnes: [
              ColonneTableau(cle: 'reference', libelle: 'N°', texte: (r) => '${r['reference'] ?? ''}'),
              ColonneTableau(cle: 'date', libelle: 'Date', texte: (r) => dateV2(r['date'])),
              ColonneTableau(cle: 'patient', libelle: 'Patient', texte: (r) => '${r['patient'] ?? ''}'),
              ColonneTableau(cle: 'piece', libelle: 'Pièce', texte: (r) => '${r['piece'] ?? '—'}${r['mecef'] == null ? '' : ' (MECeF ${r['mecef']})'}'),
              ColonneTableau(cle: 'lignes', libelle: 'Lignes', droite: true, texte: (r) => nombre(r['lignes'])),
              ColonneTableau(
                  cle: 'etat',
                  libelle: 'État',
                  texte: (r) => stkLibelleEtatDispensation(r['etat']),
                  rendu: (_, r) => BadgeSigh(stkLibelleEtatDispensation(r['etat']), ton: r['etat'] == 'total' ? TonSigh.succes : (r['etat'] == 'partiel' ? TonSigh.attention : TonSigh.info))),
            ],
            actionsLigne: (ctx, r) => [
              if (r['source'] == 'ordonnance' && r['etat'] != 'total' && c.droit.editer)
                BoutonSigh(
                    libelle: 'Confirmer la remise',
                    icone: LucideIcons.packageCheck,
                    taille: TailleBouton.sm,
                    onPressed: () {
                      final o = m.collection('ordonnances').parId(r['id']);
                      if (o != null) delivrer(context, o);
                    }),
            ],
          );
        });
  }
}

/// La dispensation est-elle celle d'un CLIENT LIBRE (sa pièce de caisse le dit) ?
bool dispensationClientLibre(Magasin m, Fiche d) {
  final o = m.collection('ordonnances').parId(d['ordonnanceId']);
  if (o == null) return false;
  final f = factureDeLOrdonnance(o, m.collection('factures').toutes);
  return f?['clientLibre'] == true;
}

List<Fiche> _retours(Fiche d) => [for (final r in (d['retours'] as List? ?? const [])) if (r is Map) r.cast<String, Object?>()];

/// Les bons de retour « à valider » (client libre) d'une dispensation.
List<Fiche> retoursAValider(Fiche d) => [for (final r in _retours(d)) if (r['statutRetour'] == 'a_valider') r];

/// LE BON DE RETOUR d'une dispensation : une quantité par ligne délivrée, le motif ; pour un client libre, l'état des boîtes (non ouvertes) et le bon reste « à valider ».
void ouvrirBonRetour(BuildContext ecran, ContexteEcran c, Fiche d) {
  final m = c.magasin;
  final libre = dispensationClientLibre(m, d);
  final lg = [for (final l in (d['lignes'] as List? ?? const [])) if (l is Map) l.cast<String, Object?>()];
  final f = ControleurFormulaire([
    for (final (i, l) in lg.indexed)
      ChampDef(nom: 'q$i', libelle: '${l['produit']} — délivré : ${nombre(l['quantite'])}${'${l['lot'] ?? ''}'.isEmpty ? '' : ' (lot ${l['lot']})'}', type: TypeChamp.nombre, col: ColChamp.plein),
    if (libre)
      const ChampDef(nom: 'nonOuvert', libelle: 'Boîtes rendues', type: TypeChamp.select, requis: true, options: [OptionChamp('oui', 'Non ouvertes'), OptionChamp('non', 'Ouvertes')])
    else
      const ChampDef(nom: 'remise', libelle: 'Remise en stock', type: TypeChamp.select, requis: true, options: [OptionChamp('oui', 'Oui : unités non entamées'), OptionChamp('non', 'Non : produit non réutilisable')]),
    const ChampDef(nom: 'motif', libelle: 'Motif du retour', requis: true, col: ColChamp.plein),
  ], {'remise': 'oui', 'nonOuvert': 'oui'});
  afficherModale<void>(ecran,
      titre: 'Bon de retour — ${d['reference']}',
      sousTitre: libre ? 'Client libre : le bon est « à valider » ; seul un médicament non ouvert réintègre son lot d’origine, à la validation.' : 'Les unités non entamées reviennent au stock de détail.',
      taille: TailleModale.lg,
      corps: FormulaireSigh(controleur: f),
      pied: (fermer) => [
            BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
            BoutonSigh(
                libelle: 'Enregistrer le bon de retour',
                icone: LucideIcons.undo2,
                onPressed: () {
                  final v = f.valider();
                  if (v == null) {
                    ToastsSigh.afficher(ecran, 'Le formulaire comporte des erreurs.', type: TypeToast.erreur);
                    return;
                  }
                  final retour = [
                    for (final (i, l) in lg.indexed)
                      if (nombreOuZero('${v['q$i'] ?? ''}'.replaceAll(',', '.')) > 0)
                        {'produitId': l['produitId'], 'produit': l['produit'], 'quantite': nombreOuZero('${v['q$i']}'.replaceAll(',', '.')), if ('${l['lot'] ?? ''}'.isNotEmpty) 'lot': l['lot'], if (libre) 'nonOuvert': v['nonOuvert'] == 'oui'}
                  ];
                  if (_ecrireRetour(ecran, c, d, retour, '${v['motif'] ?? ''}', libre: libre, remise: v['remise'] != 'non')) fermer();
                }),
          ]).whenComplete(f.dispose);
}

bool _ecrireRetour(BuildContext ecran, ContexteEcran c, Fiche d, List<Fiche> lignes, String motif, {required bool libre, required bool remise}) {
  final m = c.magasin;
  final col = m.collection('dispensations');
  final vivante = col.parId(d['id']) ?? d;
  final existants = _retours(vivante);
  final ref = '${vivante['reference']}-R${existants.length + 1}';
  final instant = c.aujourdhui.toIso8601String();
  try {
    // Le contrôle commun (motif, quantité non nulle, jamais plus que délivré moins déjà rendu) vaut pour les deux circuits.
    final r = stkBonRetour(
        dispensation: vivante,
        lignesRetour: lignes,
        produits: m.collection('produits').actives,
        retoursExistants: [for (final x in existants) if (x['statutRetour'] != 'refuse') {...x, 'dispensationId': vivante['id']}],
        mouvementsExistants: m.collection('mouvements').toutes,
        motif: motif,
        instant: instant,
        utilisateur: acteur(c).nom,
        remiseEnStock: !libre && remise);
    if (libre) {
      final bon = {...r.bon, 'id': ref, 'reference': ref, 'statutRetour': 'a_valider', 'clientLibre': true, 'lignes': lignes};
      final undo = col.mettreAJour(vivante['id'], {'retours': [...existants, bon]});
      ToastsSigh.afficher(ecran, 'Bon de retour $ref enregistré — à valider.', type: TypeToast.succes, detail: 'Le stock ne bouge qu’à la validation (RL-CL-10).', annuler: undo);
      return true;
    }
    final defaireStock = ecrireCorrectifs(m.collection('produits'), r.produits);
    final defaireMvts = ecrireMouvements(m, r.mouvements);
    final undo = col.mettreAJour(vivante['id'], {
      'retours': [...existants, {...r.bon, 'id': ref, 'reference': ref, 'statutRetour': 'valide'}]
    });
    ToastsSigh.afficher(ecran, 'Bon de retour $ref enregistré.',
        type: TypeToast.succes, detail: remise ? '${r.mouvements.length} entrée(s) au stock de détail.' : 'Produit non réutilisable : le déclarer aux pertes.', annuler: () {
      undo();
      defaireMvts();
      defaireStock();
    });
    return true;
  } on StkRefus catch (e) {
    direRefus(ecran, e);
    return false;
  }
}

/// LA VALIDATION d'un bon de retour d'un client libre (RL-CL-10) : le médicament non ouvert réintègre son lot d'origine au stock de détail, un mouvement horodaté par ligne.
void validerRetourClientLibre(BuildContext ecran, ContexteEcran c, Fiche d, Fiche bon) {
  final m = c.magasin;
  final col = m.collection('dispensations');
  final vivante = col.parId(d['id']) ?? d;
  try {
    final r = stkValiderRetourClientLibre(
        bon: bon,
        produits: m.collection('produits').actives,
        lots: m.collection('lots').actives,
        mouvementsExistants: m.collection('mouvements').toutes,
        instant: c.aujourdhui.toIso8601String(),
        utilisateur: acteur(c).nom);
    final defaireProduits = ecrireCorrectifs(m.collection('produits'), r.produits);
    final defaireLots = ecrireCorrectifs(m.collection('lots'), r.lots);
    final defaireMvts = ecrireMouvements(m, r.mouvements);
    final undo = col.mettreAJour(vivante['id'], {
      'retours': [for (final x in _retours(vivante)) x['id'] == bon['id'] ? {...x, ...r.bonPatch} : x]
    });
    ToastsSigh.afficher(ecran, 'Retour ${bon['reference']} validé — ${r.mouvements.length} réintégration(s) au lot d’origine.', type: TypeToast.succes, annuler: () {
      undo();
      defaireMvts();
      defaireLots();
      defaireProduits();
    });
  } on StkRefus catch (e) {
    direRefus(ecran, e);
  }
}
