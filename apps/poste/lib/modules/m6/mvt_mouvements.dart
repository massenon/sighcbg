import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_domaine/src/stock/mouvements_stock.dart' as mv show typesStock, categoriesProduit, typesMouvement;

import '../../core/jetons_shell.dart';
import '../../donnees/magasin.dart';
import '../../impression/apercu.dart';
import '../../impression/piece.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../pil/filtres_tableau_bord.dart' show tbFiltrePeriode;
import 'mvt_commun.dart';
import 'v4_filtres.dart' show filtreDistinctV4;
import 'v2_commun.dart' show optionsDistinctes, direRefus, ecrireCorrectifs, demanderMotif;

/// `m6-mouvements` — « Mouvements de stock » : le registre chronologique de tous les mouvements (entrées, sorties, transferts, pertes, casses,
/// péremptions, régularisations). C'est le `K.crud` de la maquette : KPI, onglets « Tous les mouvements » / « Archivés », tableau trié/filtré,
/// création et modification en modale, archivage ANNULABLE (RG-14), fiche en tiroir.
///
/// RG-03 : une sortie (sens négatif) ne dépasse jamais le stock concerné, à la création comme à la modification — le refus dit le disponible.
/// Les règles sont dans `packages/domaine` (`controleMouvement`, `preparerMouvement`), rejouées sur des vecteurs de l'écran réel.
///
/// JOURNAL INALTÉRABLE (Direction, 06/12/2026) : un mouvement ne se modifie ni ne s'archive (garde au moteur du magasin, `stkGardeMouvement`) ; « Corriger » écrit le
/// mouvement inverse tracé (`stkCorrigerMouvement`). Les commandes « Modifier » et « Archiver » sont absentes.
///
/// Écart assumé, signalé (docs/architecture/ECARTS-MAQUETTE.md, E20) : un mouvement SAISI ici s'écrit au registre mais ne modifie PAS le stock du
/// produit, comme dans la maquette — le stock bouge aux écrans de transfert, de dispensation, de pertes et d'inventaire, qui écrivent leurs mouvements.
class EcranMouvements extends StatelessWidget with EcranMaquette {
  const EcranMouvements({super.key});

  @override
  String get titre => 'Mouvements de stock';

  @override
  String get description =>
      'Registre chronologique de tous les mouvements : entrées, sorties, transferts, pertes, casses, péremptions et régularisations.';

  @override
  String get regle =>
      'Chaque mouvement de sortie est rattaché à un justificatif (facture, bon de transfert, constat de perte ou retour de péremption).';

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final col = c.magasin.collection('mouvements');
    return ListenableBuilder(
      listenable: col,
      builder: (context, _) {
        final actives = col.actives;
        num somme(bool Function(Fiche) f) => actives.where(f).fold<num>(0, (a, r) => a + n(r['quantite']));
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (!c.droit.editer && c.droit.voir)
            Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: NoteSigh(
                    'Lecture seule : le profil « ${c.role} » consulte cet écran sans pouvoir y écrire. Les droits se règlent dans la matrice des rôles.',
                    ton: TonSigh.attention)),
          KpiGrilleSigh(kpis: [
            KpiSigh(libelle: 'Mouvements enregistrés', valeur: nombre(actives.length), icone: LucideIcons.arrowLeftRight),
            KpiSigh(libelle: 'Entrées', valeur: nombre(somme((r) => r['type'] == 'entree')), icone: LucideIcons.arrowDownLeft, ton: TonSigh.succes),
            KpiSigh(libelle: 'Sorties', valeur: nombre(somme((r) => r['type'] == 'sortie')), icone: LucideIcons.arrowUpRight, ton: TonSigh.info),
            KpiSigh(
                libelle: 'Pertes et casses',
                valeur: nombre(somme((r) => const ['perte', 'casse', 'peremption'].contains(r['type']))),
                icone: LucideIcons.trash2,
                ton: TonSigh.danger),
          ]),
          const SizedBox(height: 16),
          OngletsSigh(onglets: [
            OngletDef(id: 'liste', libelle: 'Tous les mouvements', compte: actives.length, construire: (ctx) => _tableau(ctx, c, archive: false)),
            OngletDef(id: 'archives', libelle: 'Archivés', compte: col.archivees.length, construire: (ctx) => _tableau(ctx, c, archive: true)),
          ]),
        ]);
      },
    );
  }

  List<ColonneTableau> _colonnes() => [
        ColonneTableau(cle: 'reference', libelle: 'N°', sansCoupure: true, texte: (r) => '${r['reference']}', rendu: (_, r) => reference(r['reference'])),
        ColonneTableau(cle: 'date', libelle: 'Date', sansCoupure: true, texte: (r) => dateDe(r['date']), valeurExport: (r) => valeurExportDate(r['date'])),
        const ColonneTableau(cle: 'produit', libelle: 'Produit'),
        ColonneTableau(
            cle: 'type',
            libelle: 'Type',
            texte: (r) => _libelleType(r),
            rendu: (_, r) => BadgeSigh(_libelleType(r), ton: tonDe(typeMouvement(r['type'])?.ton))),
        ColonneTableau(
            cle: 'quantite',
            libelle: 'Quantité',
            droite: true,
            texte: (r) => '${_signe(r)}${nombre(r['quantite'])}',
            // Un VRAI nombre signé (une sortie est négative) : le texte affiché porte un signe moins typographique qu'un tableur ne relit pas.
            valeurExport: (r) {
              final q = valeurExportNombre(r['quantite']);
              return q == null ? null : ((typeMouvement(r['type'])?.sens ?? 0) < 0 ? -q : q);
            },
            rendu: (_, r) {
              final s = typeMouvement(r['type'])?.sens ?? 0;
              return Text('${_signe(r)}${nombre(r['quantite'])}',
                  style: TextStyle(
                      color: s > 0 ? JetonsShell.success600 : (s < 0 ? JetonsShell.danger600 : JetonsShell.slate600),
                      fontSize: 14,
                      fontWeight: s != 0 ? FontWeight.w600 : null));
            }),
        ColonneTableau(
            cle: 'stockType',
            libelle: 'Stock',
            texte: (r) => stockLabel(r['stockType']),
            rendu: (_, r) => BadgeSigh(stockLabel(r['stockType']).split(' (').first)),
        const ColonneTableau(cle: 'justificatif', libelle: 'Justificatif'),
        const ColonneTableau(cle: 'utilisateur', libelle: 'Opérateur'),
        // 06/12/2026 : la NATURE du mouvement (achat, transfert, vente externe, dotation interne, retour patient, inventaire, perte), LUE par le domaine, et le lot.
        ColonneTableau(cle: 'nature', libelle: 'Nature', valeur: (r) => stkNatureMouvement(r), texte: (r) => stkLibelleNature(stkNatureMouvement(r))),
        ColonneTableau(cle: 'lot', libelle: 'Lot', texte: (r) => '${r['lot'] ?? ''}'),
      ];

  static String _libelleType(Fiche r) => '${r['typeLabel'] ?? typeMouvement(r['type'])?.libelle ?? r['type']}';
  static String _signe(Fiche r) {
    final s = typeMouvement(r['type'])?.sens ?? 0;
    return s > 0 ? '+' : (s < 0 ? '−' : '');
  }

  Widget _tableau(BuildContext ctx, ContexteEcran c, {required bool archive}) {
    final col = c.magasin.collection('mouvements');
    return TableauSigh(
      colonnes: _colonnes(),
      lignes: archive ? col.archivees : col.actives,
      taillePage: 15,
      triInitial: 'date',
      sensInitial: 'desc',
      selectionnable: !archive,
      nomExport: 'mouvements',
      libelleRecherche: 'Rechercher un mouvement…',
      messageVide: archive ? 'Aucun enregistrement archivé.' : 'Aucun mouvement enregistré.',
      indiceVide: archive ? null : 'Utiliser le bouton « Nouveau » pour créer le premier enregistrement.',
      filtres: [
        FiltreTableau(nom: 'type', libelle: 'Type', options: [for (final t in mv.typesMouvement) OptionChamp(t.id, t.libelle)]),
        FiltreTableau(nom: 'stockType', libelle: 'Stock', options: [for (final s in mv.typesStock) OptionChamp(s.$1, s.$2)]),
        // Filtres du journal (06/12/2026) : nature, produit, opérateur, période. Le lot se cherche dans la barre de recherche (colonne « Lot »).
        FiltreTableau(nom: 'nature', libelle: 'Nature', options: [for (final x in stkCircuitsMouvement) OptionChamp(x.$1, x.$2)], correspond: (r, v) => stkNatureMouvement(r) == v),
        FiltreTableau(nom: 'produit', libelle: 'Produit', options: optionsDistinctes(archive ? col.archivees : col.actives, 'produit')),
        FiltreTableau(nom: 'utilisateur', libelle: 'Opérateur', options: optionsDistinctes(archive ? col.archivees : col.actives, 'utilisateur')),
        tbFiltrePeriode('date', () => c.aujourdhui),
        // 08/12/2026 : « Filtrer par numéro de lot » (spécification) : les lots portés par les mouvements.
        filtreDistinctV4('_lot', 'Lot', archive ? col.archivees : col.actives, champ: 'lot'),
      ],
      alClicLigne: (r) => _detail(ctx, c, r),
      actions: [
        if (!archive && c.droit.editer)
          BoutonSigh(libelle: 'Nouveau', icone: LucideIcons.plus, taille: TailleBouton.sm, onPressed: () => _formulaire(ctx, c, null)),
      ],
      // « Imprimer la sélection » : celle du tableau commun (geste réservé, journal) ; la pièce de sélection propre à l'écran est conservée (E3503).
      imprimerSelectionTableau: (_, sel) => afficherApercu(ctx, _pieceSelection(c, sel)),
      // JOURNAL INALTÉRABLE (Direction, 06/12/2026) : ni archivage en lot, ni suppression définitive d'un mouvement. Les commandes sont absentes.
      actionsLigne: (context, r) => archive
          ? [
              if (c.droit.annuler)
                BoutonIcone(
                    icone: LucideIcons.archiveRestore,
                    libelle: 'Restaurer',
                    onPressed: () {
                      col.restaurer(r['id']);
                      annonce(ctx, 'Enregistrement restauré.');
                    }),
            ]
          : [
              BoutonIcone(icone: LucideIcons.eye, libelle: 'Consulter', onPressed: () => _detail(ctx, c, r)),
              if (c.droit.editer && _corrigeable(r)) BoutonIcone(icone: LucideIcons.undo2, libelle: 'Corriger (mouvement inverse)', onPressed: () => _corriger(ctx, c, r)),
            ],
    );
  }

  PieceA4 _pieceSelection(ContexteEcran c, List<Fiche> sel) => PieceA4(
        titre: 'Sélection — mouvements',
        sousTitre: '${sel.length} enregistrement(s)',
        reference: PieceA4.reference_(c.aujourdhui, ImpressionPoste.prochainNumero()),
        utilisateur: acteur(c).nom,
        edite: c.aujourdhui,
        tableaux: [
          TableauEtat(colonnes: [
            for (final col in _colonnes())
              ColonneEtat(libelle: col.libelle, valeur: (r) => col.enTexte(r), droite: col.droite),
          ], lignes: sel)
        ],
      );

  /// Un mouvement se corrige s'il n'est ni déjà corrigé, ni lui-même une correction, ni un transfert ou une régularisation (ils se reprennent par leur bon, par un inventaire).
  static bool _corrigeable(Fiche r) =>
      '${r['corrigePar'] ?? ''}'.isEmpty && '${r['corrige'] ?? ''}'.isEmpty && const ['entree', 'sortie', 'perte', 'casse', 'peremption'].contains(r['type']);

  /// LA CORRECTION D'UN MOUVEMENT (journal inaltérable, Direction du 06/12/2026) : le mouvement inverse, motivé et tracé ; le mouvement d'origine reste au journal, annoté
  /// « corrigé par ». Un mouvement saisi au registre (écart E20, sans effet sur le stock) se corrige sans effet sur le stock ; tout autre restitue le stock de son dépôt (RG-03).
  Future<void> _corriger(BuildContext ctx, ContexteEcran c, Fiche r) async {
    final motif = await demanderMotif(ctx,
        titre: 'Corriger le mouvement ${r['reference']} ?',
        message: 'Le journal des mouvements est inaltérable : ce mouvement reste tel quel. Un mouvement INVERSE (même article, même quantité, sens contraire) est écrit, avec votre motif.',
        libelleOk: 'Écrire le mouvement inverse');
    if (motif == null || !ctx.mounted) return;
    final m = c.magasin;
    final mvts = m.collection('mouvements'), produits = m.collection('produits');
    try {
      final corr = stkCorrigerMouvement(
          mouvement: mvts.parId(r['id']) ?? r,
          produit: produits.parId(r['produitId']),
          mouvementsExistants: mvts.toutes,
          motif: motif,
          instant: c.aujourdhui.toIso8601String(),
          utilisateur: acteur(c).nom,
          avecStock: r['saisieRegistre'] != true && r['sansEffetStock'] != true);
      final defaireStock = corr.produit == null ? () {} : ecrireCorrectifs(produits, [corr.produit!]);
      final ins = mvts.inserer(corr.mouvement, prefixe: 'MVT');
      final defaireMarque = mvts.mettreAJour(r['id'], corr.marque);
      annonce(ctx, 'Mouvement ${r['reference']} corrigé par ${corr.mouvement['reference']}.', detail: '${corr.mouvement['justificatif']}', annuler: () {
        defaireMarque();
        ins.annuler();
        defaireStock();
      });
    } on StkRefus catch (e) {
      direRefus(ctx, e);
    } on EcritureRefusee catch (e) {
      ToastsSigh.afficher(ctx, e.motif, type: TypeToast.erreur);
    }
  }

  void _detail(BuildContext ctx, ContexteEcran c, Fiche r) {
    final p = c.magasin.collection('produits').actives.where((x) => x['id'] == r['produitId']).firstOrNull;
    afficherTiroir<void>(ctx,
        titre: '${r['reference']}',
        sousTitre: '${r['reference']}',
        largeurMax: 672,
        corps: DescListeSigh([
          ('N°', reference(r['reference'])),
          ('Date', dateDe(r['date'])),
          ('Produit', r['produit']),
          ('Type', BadgeSigh(_libelleType(r), ton: tonDe(typeMouvement(r['type'])?.ton))),
          ('Quantité', '${_signe(r)}${nombre(r['quantite'])}'),
          ('Stock', BadgeSigh(stockLabel(r['stockType']).split(' (').first)),
          ('Justificatif', r['justificatif']),
          ('Opérateur', r['utilisateur']),
          if (p != null) ('Produit', '${p['designation']} (stock : ${p['stock']})'),
        ]),
        pied: (fermer) => [
              if (c.droit.editer && _corrigeable(r) && !CollectionMagasin.estArchivee(r))
                BoutonSigh(
                    libelle: 'Corriger (mouvement inverse)',
                    icone: LucideIcons.undo2,
                    onPressed: () {
                      fermer();
                      _corriger(ctx, c, r);
                    }),
            ]);
  }

  // --------------------------------------------------------------------------
  // Création / modification
  // --------------------------------------------------------------------------
  void _formulaire(BuildContext ctx, ContexteEcran c, Fiche? existant) {
    final col = c.magasin.collection('mouvements');
    final produits = trierPar(c.magasin.collection('produits').actives, (p) => p['designation']);
    final f = ControleurFormulaire([
      ChampDef(
          nom: 'produitId',
          libelle: 'Produit',
          type: TypeChamp.select,
          requis: true,
          col: ColChamp.plein,
          options: [for (final p in produits) OptionChamp('${p['id']}', '${p['designation']} (stock : ${p['stock']})')]),
      ChampDef(nom: 'type', libelle: 'Type de mouvement', type: TypeChamp.select, requis: true, options: [for (final t in mv.typesMouvement) OptionChamp(t.id, t.libelle)]),
      ChampDef(nom: 'quantite', libelle: 'Quantité', type: TypeChamp.nombre, requis: true, valider: (v, _) => n(v) < 1 ? 'La valeur minimale est 1.' : null),
      const ChampDef(nom: 'date', libelle: 'Date', type: TypeChamp.date, requis: true),
      ChampDef(nom: 'stockType', libelle: 'Stock concerné', type: TypeChamp.select, requis: true, options: [for (final s in mv.typesStock) OptionChamp(s.$1, s.$2)]),
      const ChampDef(nom: 'justificatif', libelle: 'Justificatif', requis: true, col: ColChamp.plein, aide: 'Obligatoire pour toute sortie de stock.'),
    ], {
      if (existant == null)
        ...{'date': iso(c.aujourdhui), 'type': 'entree', 'stockType': 'gros'}
      else
        for (final k in ['produitId', 'type', 'date', 'stockType', 'justificatif']) k: existant[k],
      if (existant != null) 'quantite': '${existant['quantite'] is num && (existant['quantite'] as num) == (existant['quantite'] as num).truncate() ? (existant['quantite'] as num).toInt() : existant['quantite']}',
    });
    afficherModale<void>(ctx,
        titre: existant != null ? 'Modifier l’enregistrement' : 'Nouveau mouvement',
        sousTitre: existant != null ? '${existant['reference']}' : 'Les champs marqués d’un astérisque sont obligatoires.',
        taille: TailleModale.lg,
        corps: FormulaireSigh(controleur: f),
        pied: (fermer) => [
              BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
              BoutonSigh(
                  libelle: existant != null ? 'Enregistrer' : 'Créer',
                  icone: existant != null ? LucideIcons.save : LucideIcons.plus,
                  onPressed: () {
                    final saisie = f.valider();
                    if (saisie == null) {
                      ToastsSigh.afficher(ctx, 'Le formulaire comporte des erreurs.', type: TypeToast.erreur);
                      return;
                    }
                    final valeurs = {...saisie, 'quantite': n(saisie['quantite'])};
                    final produit = c.magasin.collection('produits').actives.where((p) => p['id'] == valeurs['produitId']).firstOrNull;
                    // RG-03 à l'enregistrement : une sortie ne dépasse pas le stock CONCERNÉ.
                    final refus = controleMouvement(produit: produit, type: valeurs['type'], stockType: valeurs['stockType'], quantite: valeurs['quantite']);
                    if (refus != null) {
                      ToastsSigh.afficher(ctx, refus, type: TypeToast.erreur);
                      return;
                    }
                    final prepare = preparerMouvement(valeurs,
                        existant: existant, produits: c.magasin.collection('produits').actives, mouvements: col.toutes, utilisateur: acteur(c).nom);
                    fermer();
                    if (existant != null) {
                      final undo = col.mettreAJour(existant['id'], prepare);
                      annonce(ctx, 'Modifications enregistrées.', detail: '${existant['reference']}', annuler: undo);
                    } else {
                      // Un mouvement SAISI au registre ne bouge pas le stock (écart E20) : il le dit, sa correction éventuelle n'en bougera pas non plus.
                      final r = col.inserer({...prepare, 'saisieRegistre': true}, prefixe: 'MVT');
                      annonce(ctx, 'Nouveau mouvement créé.', detail: '${r.fiche['reference']}', annuler: r.annuler);
                    }
                  }),
            ]);
  }
}
