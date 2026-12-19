import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../donnees/magasin.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../m2/cr_commun.dart' show dateHeureDe;
import '../m2/cs_modale.dart' show modaleFormulaire;
import '../pil/filtres_tableau_bord.dart';
import '../pil/liste_filtree.dart';

/// LOGISTIQUE › ACHATS & FOURNISSEURS : « Retours fournisseurs » (lot 2 des écrans, Direction, 08/12/2026 ; RD-L2-01, VD-31). Règles : `logistique_lot3.dart` du domaine.
/// Droits dérivés de « Écarts de livraison ». Préparer → expédier (le mouvement de sortie s'écrit au journal des mouvements, RG-03) → avoir reçu → clos. Archiver, jamais
/// supprimer (RG-14). Un rappel de lot prépare ici son retour (« Retirer du stock », écran « Rappels de lots »).

const String colRetoursFournisseurs = 'retoursFournisseurs';

String _refus(RefusHosMat r) => '${r.code} : ${r.motif} ${r.geste}';
String _m(Object? v) => v is num ? money(v) : (num.tryParse('${v ?? ''}') == null ? '—' : money(num.parse('$v')));

/// Les lots en stock d'un article, proposés au retour : « article — lot — reste ».
List<OptionChamp> optionsLotsRetour(Magasin m, {String? produitId}) => [
      for (final l in m.collection('lots').actives)
        if ((num.tryParse('${l['quantiteRestante'] ?? 0}') ?? 0) > 0 && (produitId == null || '${l['produitId']}' == produitId))
          OptionChamp('${l['id']}', '${l['produit'] ?? l['produitId']} — lot ${l['numeroLot']} — reste ${nombre(l['quantiteRestante'] ?? 0)}')
    ];

/// PRÉPARER un retour (l'écran, ou « Retirer du stock » d'un rappel : [initial] porte le lot, la quantité, le motif ; [apres] reçoit la fiche écrite).
Future<void> preparerRetourFournisseur(BuildContext ctx, ContexteEcran c, {Map<String, Object?> initial = const {}, String? rappelId, void Function(Fiche retour)? apres}) {
  final m = c.magasin;
  final motifs = ListesReference.entrees(cleRtfMotifs);
  return modaleFormulaire(ctx,
      titre: 'Nouveau retour',
      sousTitre: 'Rien ne sort du stock avant « Expédier ». Motifs : proposition à valider par le pharmacien.',
      champs: [
        ChampDef(
            nom: 'fournisseur',
            libelle: 'Fournisseur',
            type: TypeChamp.select,
            requis: true,
            recherche: true,
            sansPreselection: true,
            options: [for (final f in m.collection('fournisseurs').actives) OptionChamp('${f['code'] ?? f['id']}', '${f['nom'] ?? f['code']}')]),
        ChampDef(nom: 'motif', libelle: 'Motif', type: TypeChamp.select, requis: true, sansPreselection: true, options: [for (final e in motifs) OptionChamp(e.code, e.libelle)]),
        ChampDef(nom: 'lotId', libelle: 'Article et lot', type: TypeChamp.select, requis: true, recherche: true, sansPreselection: true, col: ColChamp.plein, options: optionsLotsRetour(m)),
        const ChampDef(nom: 'quantite', libelle: 'Quantité retournée', type: TypeChamp.nombre, requis: true, col: ColChamp.tiers),
        const ChampDef(nom: 'observation', libelle: 'Observation', type: TypeChamp.texteRiche, stockageTexte: true, lignes: 2, col: ColChamp.plein),
      ],
      initial: initial,
      libelleOk: 'Préparer le retour',
      valider: (v) {
        final lot = m.collection('lots').parId(v['lotId']);
        final produit = lot == null ? null : m.collection('produits').parId(lot['produitId']);
        final f = m.collection('fournisseurs').actives.where((x) => '${x['code'] ?? x['id']}' == '${v['fournisseur'] ?? ''}').firstOrNull;
        final refus = rtfRefusSaisie(fournisseur: '${v['fournisseur'] ?? ''}', motif: '${v['motif'] ?? ''}', produit: produit, lot: lot, quantite: v['quantite']);
        if (refus != null) return _refus(refus);
        final q = num.parse('${v['quantite']}'.replaceAll(',', '.'));
        final col = m.collection(colRetoursFournisseurs);
        final ins = col.inserer({
          'numero': numeroSuivant('achats.retours-fournisseurs', date: c.aujourdhui.toIso8601String(), existants: col.toutes),
          'dateHeure': c.aujourdhui.toIso8601String(),
          'fournisseurCode': v['fournisseur'],
          'fournisseur': '${f?['nom'] ?? v['fournisseur']}',
          'motif': v['motif'],
          'motifLibelle': ListesReference.libelleDe(cleRtfMotifs, v['motif']),
          'produitId': produit!['id'],
          'produit': produit['designation'],
          'lotId': lot!['id'],
          'lot': lot['numeroLot'],
          'quantite': q,
          'valeur': q * (num.tryParse('${produit['cump'] ?? 0}') ?? 0),
          if ('${v['observation'] ?? ''}'.trim().isNotEmpty) ...{'observation': '${v['observation']}'.trim(), ...richesDe(v, ['observation'])},
          if (rappelId != null) 'rappelId': rappelId,
          'preparePar': acteur(c).nom,
        }, prefixe: 'RTF');
        apres?.call(ins.fiche);
        return null;
      });
}

/// RAPPEL DE LOTS — « Retirer du stock » sur PLUSIEURS lots sélectionnés (relecture des manuels, 09/12/2026) : un retour préparé par lot choisi (toute la quantité restante,
/// motif « rappel »), chacun journalisé. Rien ne sort du stock avant « Expédier » (RG-03 au mouvement). Rend le premier refus (aucun retour écrit), ou les retours écrits.
({RefusHosMat? refus, List<Fiche> retours}) preparerRetoursRappel(ContexteEcran c, {required String rappelId, required String fournisseur, required List<String> lotIds, String observation = ''}) {
  final m = c.magasin;
  if (lotIds.isEmpty) return (refus: const RefusHosMat('RAL_AUCUN_LOT', 'Aucun lot n’est sélectionné.', 'Cocher au moins un lot à retirer.'), retours: const []);
  final f = m.collection('fournisseurs').actives.where((x) => '${x['code'] ?? x['id']}' == fournisseur).firstOrNull;
  final prets = <({Fiche lot, Fiche produit, num q})>[];
  for (final id in lotIds) {
    final lot = m.collection('lots').parId(id);
    final produit = lot == null ? null : m.collection('produits').parId(lot['produitId']);
    final q = num.tryParse('${lot?['quantiteRestante'] ?? ''}') ?? 0;
    final refus = rtfRefusSaisie(fournisseur: fournisseur, motif: 'rappel', produit: produit, lot: lot, quantite: q);
    if (refus != null) return (refus: refus, retours: const []);
    prets.add((lot: lot!, produit: produit!, q: q));
  }
  final col = m.collection(colRetoursFournisseurs);
  final ecrits = <Fiche>[];
  for (final p in prets) {
    final ins = col.inserer({
      'numero': numeroSuivant('achats.retours-fournisseurs', date: c.aujourdhui.toIso8601String(), existants: col.toutes),
      'dateHeure': c.aujourdhui.toIso8601String(),
      'fournisseurCode': fournisseur,
      'fournisseur': '${f?['nom'] ?? fournisseur}',
      'motif': 'rappel',
      'motifLibelle': ListesReference.libelleDe(cleRtfMotifs, 'rappel'),
      'produitId': p.produit['id'],
      'produit': p.produit['designation'],
      'lotId': p.lot['id'],
      'lot': p.lot['numeroLot'],
      'quantite': p.q,
      'valeur': p.q * (num.tryParse('${p.produit['cump'] ?? 0}') ?? 0),
      if (observation.trim().isNotEmpty) 'observation': observation.trim(),
      'rappelId': rappelId,
      'preparePar': acteur(c).nom,
    }, prefixe: 'RTF');
    m.journaliser('Retrait d’un lot rappelé (retour préparé)', 'M6', 'RetourFournisseur', '${ins.fiche['numero']}', null,
        {'rappel': rappelId, 'lot': p.lot['numeroLot'], 'quantite': p.q, 'fournisseur': fournisseur});
    ecrits.add(ins.fiche);
  }
  return (refus: null, retours: ecrits);
}

class EcranRetoursFournisseurs extends StatelessWidget with EcranMaquette {
  const EcranRetoursFournisseurs({super.key});
  @override
  String get titre => 'Retours fournisseurs';
  @override
  String get description => 'Les retours aux fournisseurs (périmés, non conformes, rappels) : préparation, expédition (sortie de stock), avoir reçu, clôture.';
  @override
  String get regle =>
      'Un retour ne sort du stock qu’à l’expédition, par un mouvement du journal (le stock ne devient jamais négatif : le refus nomme l’article). La valeur à recouvrer est celle des retours expédiés dont l’avoir n’est pas reçu.';

  @override
  List<Widget> actionsEntete(BuildContext context) {
    final c = ContexteEcran.of(context);
    return [if (c.droit.editer) BoutonSigh(key: const Key('rtf:nouveau'), libelle: 'Nouveau retour', icone: LucideIcons.plus, onPressed: () => preparerRetourFournisseur(context, c))];
  }

  @override
  VoidCallback? commandeNouveau(BuildContext context) {
    final c = ContexteEcran.of(context);
    return c.droit.editer ? () => preparerRetourFournisseur(context, c) : null;
  }

  static List<Fiche> lignes(ContexteEcran c) => [for (final r in c.magasin.collection(colRetoursFournisseurs).actives) {...r, 'etat': rtfEtat(r)}];

  Future<void> _expedier(BuildContext ctx, ContexteEcran c, Fiche r) async {
    final ok = await confirmerSigh(ctx,
        titre: 'Expédier le retour ${r['numero']} ?', message: '${nombre(r['quantite'])} × ${r['produit']} (lot ${r['lot']}) sortent du stock du magasin.', libelleOk: 'Expédier');
    if (!ok || !ctx.mounted) return;
    final m = c.magasin;
    final courant = m.collection(colRetoursFournisseurs).parId(r['id'])!;
    final produit = m.collection('produits').parId(courant['produitId']);
    final lot = m.collection('lots').parId(courant['lotId']);
    final x = rtfSortieStock(courant,
        produit: produit,
        lot: lot,
        date: c.aujourdhui.toIso8601String(),
        utilisateur: acteur(c).nom,
        reference: numeroSuivant('stock.mouvements', date: c.aujourdhui.toIso8601String(), existants: m.collection('mouvements').toutes));
    if (x.refus != null) {
      direRefus(ctx, x.refus!.code, x.refus!.motif, x.refus!.geste);
      return;
    }
    final a1 = m.collection('produits').mettreAJour(produit!['id'], x.produitPatch);
    final a2 = m.collection('lots').mettreAJour(lot!['id'], x.lotPatch);
    final a3 = m.collection('mouvements').inserer(x.mouvement, prefixe: 'MVT').annuler;
    final a4 = m.collection(colRetoursFournisseurs).mettreAJour(r['id'], {'expedieLe': c.aujourdhui.toIso8601String(), 'expediePar': acteur(c).nom, 'mouvement': x.mouvement['reference']});
    ToastsSigh.afficher(ctx, 'Retour expédié : sortie de stock ${x.mouvement['reference']}.', type: TypeToast.succes, annuler: () {
      a4();
      a3();
      a2();
      a1();
    });
  }

  Future<void> _avoir(BuildContext ctx, ContexteEcran c, Fiche r) => modaleFormulaire(ctx,
      titre: 'Avoir reçu du fournisseur',
      sousTitre: '${r['numero']} — ${r['fournisseur']} — valeur ${_m(r['valeur'])}',
      champs: const [
        ChampDef(nom: 'reference', libelle: 'N° de l’avoir', requis: true),
        ChampDef(nom: 'montant', libelle: 'Montant de l’avoir (FCFA)', type: TypeChamp.nombre, requis: true),
      ],
      libelleOk: 'Enregistrer l’avoir',
      valider: (v) {
        final col = c.magasin.collection(colRetoursFournisseurs);
        final refus = rtfRefusAvoir(col.parId(r['id'])!, reference: '${v['reference'] ?? ''}', montant: '${v['montant'] ?? ''}'.replaceAll(',', '.'));
        if (refus != null) return _refus(refus);
        col.mettreAJour(r['id'], {
          'avoirLe': c.aujourdhui.toIso8601String(),
          'avoirReference': '${v['reference']}'.trim(),
          'avoirMontant': num.parse('${v['montant']}'.replaceAll(',', '.')),
          'avoirPar': acteur(c).nom,
        });
        return null;
      });

  static List<(String, Object?)> _detail(Fiche r) => [
        ('Préparé le', dateHeureDe(r['dateHeure'])),
        ('Fournisseur', r['fournisseur']),
        ('Motif', r['motifLibelle'] ?? r['motif']),
        ('Article', r['produit']),
        ('Lot', r['lot']),
        ('Quantité', nombre(r['quantite'] ?? 0)),
        ('Valeur (coût moyen)', _m(r['valeur'])),
        ('Statut', rtfLibelleStatut(rtfEtat(r))),
        ('Expédié le', '${r['expedieLe'] ?? ''}'.isEmpty ? null : dateHeureDe(r['expedieLe'])),
        ('Mouvement de sortie', r['mouvement']),
        ('Avoir', '${r['avoirReference'] ?? ''}'.isEmpty ? null : '${r['avoirReference']} — ${_m(r['avoirMontant'])}'),
        ('Clos le', '${r['closLe'] ?? ''}'.isEmpty ? null : dateHeureDe(r['closLe'])),
        ('Observation', r['observation']),
      ];

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final m = c.magasin;
    final col = m.collection(colRetoursFournisseurs);
    return ListeFiltreeSigh(
      nom: 'retours-fournisseurs',
      collectionArchivage: col,
      titre: 'Retours fournisseurs',
      ecoute: Listenable.merge([col, m.collection('lots'), m.collection(parCollectionParametres)]),
      lignes: lignes,
      champDate: 'dateHeure',
      axes: (c) => [
        tbChoix('fournisseur', 'Fournisseur', 'Tous les fournisseurs', tbDistincts(col.actives, 'fournisseur')),
        tbChoix('motif', 'Motif', 'Tous les motifs', [for (final e in ListesReference.entrees(cleRtfMotifs)) e.code, ...tbDistincts(col.actives, 'motif')],
            etiquette: (x) => ListesReference.libelleDe(cleRtfMotifs, x)),
        tbChoix('etat', 'Statut', 'Tous les statuts', [for (final s in rtfStatuts) s.code], etiquette: rtfLibelleStatut),
      ],
      champsAxes: const ['fournisseur', 'motif', 'etat'],
      resume: (r) => '${r['numero']} — ${r['fournisseur']} — ${r['produit']} — ${rtfLibelleStatut('${r['etat']}')}',
      kpis: (rows) => [
        KpiSigh(
            libelle: 'En cours',
            valeur: nombre(rows.where((r) => r['etat'] == rtfPrepare || r['etat'] == rtfExpedie).length),
            icone: LucideIcons.undo2,
            ton: TonSigh.info,
            indice: 'préparés ou expédiés'),
        KpiSigh(libelle: 'Valeur à recouvrer', valeur: money(rtfValeurARecouvrer(rows)), icone: LucideIcons.handCoins, ton: TonSigh.attention, indice: 'expédiés sans avoir'),
        // Indicateur du 11/12/2026 (`kpi_ecrans.dart` du domaine) : le montant des avoirs reçus des retours retenus par les filtres ; « — » sans avoir reçu.
        KpiSigh(
            libelle: 'Avoirs reçus',
            valeur: kpiTexteMontant(kpiSomme(rows, champMontant: 'avoirMontant', champ: 'avoirReference', nonVide: true)),
            icone: LucideIcons.receipt,
            ton: TonSigh.succes),
      ],
      // Le bandeau « Motifs de retour : adopté par la Direction, à contresigner… » n'est plus affiché (demande du 11/12/2026) ; l'état de validation reste aux paramètres.
      messageVide: 'Aucun retour fournisseur.',
      triInitial: 'dateHeure',
      colonnes: [
        ColonneTableau(cle: 'dateHeure', libelle: 'Date', texte: (r) => dateHeureDe(r['dateHeure'])),
        ColonneTableau(cle: 'numero', libelle: 'Retour'),
        ColonneTableau(cle: 'fournisseur', libelle: 'Fournisseur'),
        ColonneTableau(cle: 'motif', libelle: 'Motif', texte: (r) => '${r['motifLibelle'] ?? r['motif']}'),
        ColonneTableau(cle: 'produit', libelle: 'Article'),
        ColonneTableau(cle: 'lot', libelle: 'Lot'),
        ColonneTableau(cle: 'quantite', libelle: 'Quantité', droite: true, texte: (r) => nombre(r['quantite'] ?? 0)),
        ColonneTableau(cle: 'valeur', libelle: 'Valeur', droite: true, texte: (r) => _m(r['valeur'])),
        ColonneTableau(
            cle: 'etat',
            libelle: 'Statut',
            texte: (r) => rtfLibelleStatut('${r['etat']}'),
            rendu: (_, r) => BadgeSigh(rtfLibelleStatut('${r['etat']}'),
                ton: switch ('${r['etat']}') { rtfClos => TonSigh.succes, rtfAvoir => TonSigh.succes, rtfExpedie => TonSigh.attention, _ => TonSigh.info })),
      ],
      actionsLigne: (ctx, r) => [
        BoutonIcone(
            key: Key('rtf:voir:${r['id']}'),
            icone: LucideIcons.eye,
            libelle: 'Voir',
            onPressed: () => afficherTiroir<void>(ctx, titre: '${r['numero']}', corps: DescListeSigh(_detail(r)))),
        if (c.droit.editer && r['etat'] == rtfPrepare)
          BoutonIcone(key: Key('rtf:expedier:${r['id']}'), icone: LucideIcons.truck, libelle: 'Expédier (sortie de stock)', onPressed: () => _expedier(ctx, c, r)),
        if (c.droit.editer && r['etat'] == rtfExpedie) BoutonIcone(key: Key('rtf:avoir:${r['id']}'), icone: LucideIcons.receipt, libelle: 'Avoir reçu', onPressed: () => _avoir(ctx, c, r)),
        if (c.droit.editer && r['etat'] == rtfAvoir)
          BoutonIcone(
              key: Key('rtf:clore:${r['id']}'),
              icone: LucideIcons.circleCheck,
              libelle: 'Clore',
              onPressed: () {
                final refus = rtfRefusClore(col.parId(r['id'])!);
                if (refus != null) return direRefus(ctx, refus.code, refus.motif, refus.geste);
                final annuler = col.mettreAJour(r['id'], {'closLe': c.aujourdhui.toIso8601String(), 'closPar': acteur(c).nom});
                ToastsSigh.afficher(ctx, 'Retour clos.', type: TypeToast.succes, annuler: annuler);
              }),
        if (peutImprimerTableau(c))
          BoutonIcone(
              key: Key('rtf:imprimer:${r['id']}'),
              icone: LucideIcons.printer,
              libelle: 'Imprimer le bon de retour',
              onPressed: () => imprimerFicheSigh(ctx,
                  titre: 'Bon de retour fournisseur', sousTitre: '${r['numero']} — ${r['fournisseur']}', rubriques: _detail(r),
                  riches: {'Observation': r['observationRiche']},
                  qualite: 'Préparé par', signataire: '${r['preparePar'] ?? ''}')),
        ...boutonArchiverSigh(ctx, c, col, r, cle: 'rtf'),
      ],
    );
  }
}
