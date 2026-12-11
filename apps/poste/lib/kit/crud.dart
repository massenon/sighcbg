import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../donnees/magasin.dart';
import '../impression/piece.dart';
import 'accord.dart';
import '../shell/contexte_ecran.dart';
import '../shell/gestes_ecran.dart' show gestePeutEcran;
import 'package:sigh_domaine/sigh_domaine.dart' show gesteSystemeAdministrer;
import 'bouton.dart';
import 'carte.dart';
import 'modale.dart';
import 'onglets.dart';
import 'suppression_definitive.dart';
import 'tableau.dart';
import 'toast.dart';
import 'ton.dart';

/// `SIGH.kit.crud()` : l'écran de gestion de la maquette — KPI, onglets « Tous les X » / « Archivés » (avec leur compte), tableau trié/filtré/
/// paginé, sélection multiple, fiche en tiroir, archivage ANNULABLE (RG-14, jamais de suppression). Les commandes d'écriture sont ABSENTES (jamais
/// grisées) sans le droit : « Nouveau » et « Modifier » → `droit.editer` ; « Archiver » et « Restaurer » → `droit.annuler`.
///
/// Écarts assumés avec le K.crud de la maquette, dits : pas de formulaire générique de création/modification (`creerVers` renvoie à l'écran de
/// saisie, comme les écrans de facture) ; pas de journal d'audit tant que le journal d'opérations (plan S4) n'est pas branché.
class CrudSigh extends StatefulWidget {
  const CrudSigh({
    super.key,
    required this.collection,
    required this.entite,
    required this.colonnes,
    this.entiteP,
    this.kpis,
    this.filtres = const [],
    this.creerVers,
    this.detail,
    this.titreDetail,
    this.sousTitreDetail,
    this.etat,
    this.documentLigne,
    this.triInitial,
    this.sensInitial = 'asc',
    this.taillePage = 12,
    this.largeurTiroir = 672,
    this.intro,
    this.synthese,
    this.readonly = false,
    this.filtre,
    this.colonnesMasquees = const [],
    this.actionsLigneSup,
    this.piedDetailSup,
  });

  /// Le FILTRE AVANCÉ de l'écran (bandeau posé au-dessus, Direction 06/12/2026) : seules les fiches qu'il retient entrent au tableau, aux onglets et aux indicateurs ;
  /// la recherche, les filtres rapides, l'export et l'impression du tableau jouent ensuite sur ce qui reste. `null` : tout le registre.
  final bool Function(Fiche)? filtre;

  /// Les colonnes masquées à l'ouverture (l'agent les affiche par le menu « Colonnes » ; l'export écrit les colonnes affichées).
  final List<String> colonnesMasquees;

  /// Des commandes de LIGNE propres à l'écran, posées après « Imprimer l'état » (le ticket d'une facture).
  final List<Widget> Function(BuildContext, Fiche)? actionsLigneSup;

  /// Des commandes propres à l'écran au PIED de la fiche, posées après « Imprimer ».
  final List<Widget> Function(BuildContext, Fiche)? piedDetailSup;

  /// `cfg.readonly` : un registre produit par un moteur (les bulletins de paie) — ni création, ni archivage, ni restauration, et pas de bandeau « lecture
  /// seule » (la lecture seule n'est pas une restriction du profil, c'est la nature de l'écran).
  final bool readonly;

  /// `cfg.intro` : l'encadré d'explication posé APRÈS les indicateurs et avant les onglets (un écran en lecture seule dit pourquoi).
  final Widget Function(BuildContext)? intro;

  /// Les indicateurs au-delà des quatre cartes (Direction, 07/12/2026 : quatre cartes au plus) : une ligne de synthèse sous la grille ([SyntheseSigh]).
  final List<(String, String)> Function(List<Fiche> actives)? synthese;

  final CollectionMagasin collection;
  final String entite;
  final String? entiteP;
  final List<ColonneTableau> colonnes;
  final List<KpiSigh> Function(List<Fiche> actives)? kpis;
  final List<FiltreTableau> filtres;

  /// `app.go(creerVers)` : l'écran de saisie complet (une facture se compose de lignes, de remises et d'une répartition).
  final String? creerVers;
  final Widget Function(Fiche)? detail;
  final String Function(Fiche)? titreDetail;
  final String Function(Fiche)? sousTitreDetail;

  /// Impression de la pièce (`cfg.etat`).
  final void Function(BuildContext, Fiche)? etat;

  /// La PIÈCE COMPLÈTE d'une fiche (la même que [etat] imprime) : transmise au tableau, « Imprimer la sélection » propose alors une pièce par ligne, chacune sur sa page.
  final PieceA4 Function(BuildContext, Fiche)? documentLigne;
  final String? triInitial;
  final String sensInitial;
  final int taillePage;
  final double largeurTiroir;

  @override
  State<CrudSigh> createState() => _CrudSighState();
}

class _CrudSighState extends State<CrudSigh> {
  String get _p => widget.entiteP ?? '${widget.entite}s';

  @override
  void initState() {
    super.initState();
    widget.collection.addListener(_maj);
  }

  @override
  void dispose() {
    widget.collection.removeListener(_maj);
    super.dispose();
  }

  void _maj() => setState(() {});

  void _archiver(BuildContext ctx, List<Fiche> fiches) async {
    final n = fiches.length;
    final ok = await confirmerSigh(ctx,
        titre: n == 1
            ? 'Archiver cet enregistrement ?'
            : 'Archiver $n enregistrement(s) ?',
        message:
            'Archivage logique : les données restent consultables dans l’onglet « Archivés » et l’opération est annulable. À savoir : un administrateur peut ensuite supprimer définitivement une fiche archivée depuis cet onglet ; cette suppression-là est irréversible.',
        libelleOk: 'Archiver',
        dangereux: true);
    if (!ok || !ctx.mounted) return;
    final annulations = [
      for (final f in fiches) widget.collection.archiver(f['id'])
    ];
    ToastsSigh.afficher(ctx,
        n == 1 ? 'Enregistrement archivé.' : '$n enregistrement(s) archivé(s).',
        type: TypeToast.succes, annuler: () {
      for (final u in annulations) {
        u();
      }
    });
  }

  void _ouvrirDetail(BuildContext ctx, Fiche f) {
    final c = ContexteEcran.of(ctx);
    afficherTiroir<void>(ctx,
        titre: widget.titreDetail?.call(f) ??
            '${f['numero'] ?? f['code'] ?? f['id']}',
        sousTitre: widget.sousTitreDetail?.call(f),
        largeurMax: widget.largeurTiroir,
        corps: widget.detail?.call(f) ?? const SizedBox(),
        pied: (fermer) => [
              if (widget.etat != null)
                BoutonSigh(
                    libelle: 'Imprimer',
                    icone: LucideIcons.printer,
                    variante: VarianteBouton.secondaire,
                    onPressed: () => widget.etat!(ctx, f)),
              ...?widget.piedDetailSup?.call(ctx, f),
              // « Archiver » est AUSSI au pied de la fiche (Bug 10 des Instructions) ; absent sans le droit.
              if (c.droit.annuler && !widget.readonly && !c.archivageFerme)
                BoutonSigh(
                    libelle: 'Archiver',
                    icone: LucideIcons.archive,
                    variante: VarianteBouton.danger,
                    onPressed: () {
                      fermer();
                      _archiver(ctx, [f]);
                    }),
            ]);
  }

  /// La suppression définitive d'une fiche archivée : l'administrateur seul (la commande est ABSENTE sans le droit, jamais grisée), sur un registre en écriture.
  bool _peutSupprimer(ContexteEcran c) => !widget.readonly && c.droit.annuler && gestePeutEcran(c, gesteSystemeAdministrer);

  TableauSigh _tableau(BuildContext ctx, ContexteEcran c,
      {required bool archive}) {
    final lignes = _retenues(archive ? widget.collection.archivees : widget.collection.actives);
    return TableauSigh(
      colonnes: widget.colonnes,
      colonnesMasquees: widget.colonnesMasquees,
      lignes: lignes,
      filtres: widget.filtres,
      taillePage: widget.taillePage,
      // Cases : toujours là où l'écran ARCHIVE en groupe (droit d'annuler) ; ailleurs elles suivent les deux gestes réservés (exporter, imprimer depuis un tableau).
      selectionnable: archive ? (_peutSupprimer(c) ? true : false) : (c.droit.annuler && !widget.readonly && !c.archivageFerme ? true : null),
      documentLigne: widget.documentLigne,
      nomExport: widget.collection.nom,
      triInitial: widget.triInitial,
      sensInitial: widget.sensInitial,
      libelleRecherche: rechercherEntite(widget.entite),
      messageVide: archive
          ? 'Aucun enregistrement archivé.'
          : aucuneEntiteEnregistree(widget.entite),
      indiceVide: archive
          ? null
          : 'Utiliser le bouton « Nouveau » pour créer le premier enregistrement.',
      alClicLigne: (f) => _ouvrirDetail(ctx, f),
      actions: [
        if (!archive && c.droit.editer && !widget.readonly && widget.creerVers != null)
          BoutonSigh(
              libelle: 'Nouveau',
              icone: LucideIcons.plus,
              taille: TailleBouton.sm,
              onPressed: () => c.aller(widget.creerVers!)),
      ],
      actionsGroupe: archive
          ? (_peutSupprimer(c)
              ? (context, sel, effacer) => [
                    BoutonSigh(
                        key: const Key('archives:suppression-definitive-groupe'),
                        libelle: 'Supprimer définitivement',
                        icone: LucideIcons.trash2,
                        taille: TailleBouton.sm,
                        variante: VarianteBouton.danger,
                        onPressed: () async {
                          final n = await supprimerDefinitivement(ctx, widget.collection, sel);
                          if (n > 0) effacer();
                        }),
                  ]
              : null)
          // « Imprimer la sélection » est celle du tableau commun (geste réservé, journal) : le doublon inerte qui vivait ici est retiré (E3503).
          : (context, sel, effacer) => [
                if (c.droit.annuler && !widget.readonly && !c.archivageFerme)
                  BoutonSigh(
                      libelle: 'Archiver',
                      icone: LucideIcons.archive,
                      taille: TailleBouton.sm,
                      variante: VarianteBouton.danger,
                      onPressed: () {
                        _archiver(ctx, sel);
                        effacer();
                      }),
              ],
      actionsLigne: (context, f) => archive
          ? [
              if (c.droit.annuler && !widget.readonly)
                BoutonIcone(
                    icone: LucideIcons.archiveRestore,
                    libelle: 'Restaurer',
                    onPressed: () {
                      widget.collection.restaurer(f['id']);
                      ToastsSigh.afficher(ctx, 'Enregistrement restauré.',
                          type: TypeToast.succes);
                    }),
              if (_peutSupprimer(c))
                BoutonIcone(
                    key: const Key('archives:suppression-definitive'),
                    icone: LucideIcons.trash2,
                    libelle: 'Suppression définitive',
                    onPressed: () => supprimerDefinitivement(ctx, widget.collection, [f])),
            ]
          : [
              BoutonIcone(
                  icone: LucideIcons.eye,
                  libelle: 'Consulter',
                  onPressed: () => _ouvrirDetail(ctx, f)),
              if (widget.etat != null)
                BoutonIcone(
                    icone: LucideIcons.printer,
                    libelle: 'Imprimer l’état',
                    onPressed: () => widget.etat!(ctx, f)),
              ...?widget.actionsLigneSup?.call(context, f),
              if (c.droit.annuler && !widget.readonly && !c.archivageFerme)
                BoutonIcone(
                    icone: LucideIcons.archive,
                    libelle: 'Archiver',
                    onPressed: () => _archiver(ctx, [f])),
            ],
    );
  }

  /// Les fiches que le filtre avancé de l'écran retient (toutes, sans filtre).
  List<Fiche> _retenues(List<Fiche> fiches) => widget.filtre == null ? fiches : [for (final f in fiches) if (widget.filtre!(f)) f];

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final actives = _retenues(widget.collection.actives);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (!widget.readonly && !c.droit.editer && c.droit.voir)
        Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: NoteSigh(
                'Lecture seule : le profil « ${c.role} » consulte cet écran sans pouvoir y écrire. Les droits se règlent dans la matrice des rôles.',
                ton: TonSigh.attention)),
      if (widget.kpis != null)
        Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              KpiGrilleSigh(kpis: widget.kpis!(actives)),
              if (widget.synthese != null) SyntheseSigh(elements: widget.synthese!(actives)),
            ])),
      if (widget.intro != null)
        Padding(padding: const EdgeInsets.only(bottom: 16), child: widget.intro!(context)),
      OngletsSigh(onglets: [
        OngletDef(
            id: 'liste',
            libelle: tousLesEntites(widget.entite, _p),
            compte: actives.length,
            construire: (ctx) => _tableau(ctx, c, archive: false)),
        OngletDef(
            id: 'archives',
            libelle: 'Archivés',
            compte: _retenues(widget.collection.archivees).length,
            construire: (ctx) => _tableau(ctx, c, archive: true)),
      ]),
    ]);
  }
}
