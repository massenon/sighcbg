import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../donnees/magasin.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../../shell/gestes_ecran.dart';
import '../pil/filtres_tableau_bord.dart';
import '../pil/liste_filtree.dart';
import 'cr_commun.dart';
import 'cr_saisie.dart' show modaleEnteteCR;
import 'cs_modale.dart' show modaleFormulaire;

/// EXAMENS › IMAGERIE MÉDICALE › « Comptes rendus d'imagerie » (suite du lot 1, Direction, 08/12/2026 ; RD-L1-13). Le registre de TOUS les comptes rendus
/// (`resultatsImagerie`, les cinq modalités) : aucun second registre. Rédiger reste la page de compte rendu existante ; ce registre ajoute SIGNER (geste réservé du
/// radiologue), l'ADDENDUM d'un compte rendu signé (qui ne se réécrit plus), la REMISE consignée. « Modèles » ouvre le catalogue de l'imagerie, qui porte les
/// rubriques et variables de chaque examen. Règles : `img_comptes_rendus.dart` du domaine.

const String ecranCatalogueImagerie = 'cfg-imagerie-catalogue';

String _refus(RefusHosMat r) => '${r.code} : ${r.motif} ${r.geste}';

class EcranComptesRendusImagerie extends StatelessWidget with EcranMaquette {
  const EcranComptesRendusImagerie({super.key});
  @override
  String get titre => 'Comptes rendus d’imagerie';
  @override
  String get description => 'Tous les comptes rendus d’imagerie : à signer, signés, rendus, remis ; signature du radiologue, addendum, remise.';
  @override
  String get regle =>
      'Signer est le geste du radiologue et exige la conclusion. Un compte rendu signé ne se réécrit plus : seul un addendum daté, à son nom, s’y ajoute. La remise se consigne une fois le compte rendu signé.';

  @override
  List<Widget> actionsEntete(BuildContext context) {
    final c = ContexteEcran.of(context);
    final modeles = c.donnees?.matrice.peutVoir(c.role, ecranCatalogueImagerie) ?? false;
    return [
      if (c.droit.editer) BoutonSigh(key: const Key('crimg:nouveau'), libelle: 'Nouveau compte rendu', icone: LucideIcons.plus, onPressed: () => nouveau(context, c)),
      if (modeles)
        BoutonSigh(
            key: const Key('crimg:modeles'),
            libelle: 'Modèles',
            icone: LucideIcons.layoutTemplate,
            variante: VarianteBouton.secondaire,
            onPressed: () => c.aller(ecranCatalogueImagerie)),
    ];
  }

  @override
  VoidCallback? commandeNouveau(BuildContext context) {
    final c = ContexteEcran.of(context);
    return c.droit.editer ? () => nouveau(context, c) : null;
  }

  /// NOUVEAU COMPTE RENDU : la modalité d'abord, puis l'en-tête de la page de compte rendu existante (la fiche naît à l'enregistrement de la page).
  static Future<void> nouveau(BuildContext ctx, ContexteEcran c) async {
    String? choix;
    await modaleFormulaire(ctx,
        titre: 'Nouveau compte rendu',
        champs: [ChampDef(nom: 'modalite', libelle: 'Modalité', type: TypeChamp.select, requis: true, sansPreselection: true, options: [for (final x in modalitesImagerie) OptionChamp(x.code, x.label)])],
        libelleOk: 'Continuer',
        valider: (v) {
          choix = '${v['modalite'] ?? ''}';
          return choix!.isEmpty ? 'CR_MODALITE_REQUISE : la modalité n’est pas choisie. Choisir la modalité.' : null;
        });
    if (choix == null || choix!.isEmpty || !ctx.mounted) return;
    await modaleEnteteCR(ctx, modaliteOuInconnue(choix!), retour: c.ecranId);
  }

  static List<Fiche> lignes(ContexteEcran c) => [
        for (final r in colCR(c.magasin).actives)
          {
            ...r,
            'modalite': modaliteDe(c.magasin, r['examenCode']),
            'etat': crEtat(r),
            'radiologue': '${r['signePar'] ?? ''}'.isNotEmpty ? '${r['signePar']}' : '${r['realisateur'] ?? ''}',
          }
      ];

  Future<void> _signer(BuildContext ctx, ContexteEcran c, Fiche r) async {
    final col = colCR(c.magasin);
    final refus = crRefusSigner(col.parId(r['id']) ?? r);
    if (refus != null) return direRefus(ctx, refus.code, refus.motif, refus.geste);
    final ok = await confirmerSigh(ctx,
        titre: 'Signer le compte rendu ?',
        message: '${r['reference']} — ${r['examen']}. Signé, il ne se réécrit plus : seul un addendum pourra s’y ajouter. La signature porte votre nom et l’heure.',
        libelleOk: 'Signer');
    if (!ok || !ctx.mounted) return;
    final regularisation = crRenduSansSignature(col.parId(r['id']) ?? r);
    col.mettreAJour(r['id'], crPatchSigner(par: acteur(c).nom, parId: c.agent.personnelId, le: c.aujourdhui));
    // RG-12 : la signature est journalisée ; celle d'un ancien compte rendu RENDU sans signature est dite régularisation (09/12/2026).
    c.magasin.journaliser(regularisation ? 'Signature d’un compte rendu rendu sans signature (régularisation)' : 'Signature d’un compte rendu d’imagerie', 'M2',
        'CompteRenduImagerie', '${r['reference']}', {'signe': false}, {'signe': true, 'regularisation': regularisation});
    // E8 : le poste du prescripteur est avisé par le NOMBRE seul ; le toast de l'auteur garde la référence.
    notifierSansNom(c,
        type: 'imagerie_signee',
        poste: 'geste:$gesteAlertesPrescripteur',
        singulier: 'compte rendu d’imagerie signé',
        pluriel: 'comptes rendus d’imagerie signés',
        detail: 'Compte rendu ${r['reference']}.',
        reference: '${r['reference']}',
        ecran: 'm2-comptes-rendus-imagerie',
        fiche: r);
    ToastsSigh.afficher(ctx, 'Compte rendu signé.', type: TypeToast.succes, detail: '${r['reference']}');
  }

  Future<void> _addendum(BuildContext ctx, ContexteEcran c, Fiche r) => modaleFormulaire(ctx,
      titre: 'Ajouter un addendum',
      sousTitre: '${r['reference']} — signé le ${dateHeureDe(r['signeLe'])}',
      champs: const [ChampDef(nom: 'texte', libelle: 'Addendum', type: TypeChamp.texteRiche, stockageTexte: true, lignes: 4, requis: true, col: ColChamp.plein)],
      libelleOk: 'Ajouter l’addendum',
      valider: (v) {
        final col = colCR(c.magasin);
        final x = col.parId(r['id'])!;
        final refus = crRefusAddendum(x, '${v['texte'] ?? ''}');
        if (refus != null) return _refus(refus);
        col.mettreAJour(r['id'], crPatchAddendum(x, texte: '${v['texte']}', par: acteur(c).nom, le: c.aujourdhui, texteRiche: '${v['texteRiche'] ?? ''}'));
        return null;
      });

  Future<void> _remettre(BuildContext ctx, ContexteEcran c, Fiche r) => modaleFormulaire(ctx,
      titre: 'Remettre le compte rendu',
      sousTitre: '${r['reference']} — ${r['examen']}',
      champs: [
        ChampDef(nom: 'destinataire', libelle: 'Remis à', type: TypeChamp.select, requis: true, sansPreselection: true, options: optionsCodes(crDestinatairesRemise)),
        const ChampDef(nom: 'remisA', libelle: 'Nom de la personne qui le reçoit (tiers)', condition: (controle: 'destinataire', quand: ['tiers'])),
      ],
      libelleOk: 'Consigner la remise',
      valider: (v) {
        final col = colCR(c.magasin);
        final refus = crRefusRemettre(col.parId(r['id'])!, '${v['destinataire'] ?? ''}');
        if (refus != null) return _refus(refus);
        col.mettreAJour(r['id'], {
          'remisLe': c.aujourdhui.toIso8601String(),
          'remisPar': acteur(c).nom,
          'remiseDestinataire': v['destinataire'],
          if ('${v['remisA'] ?? ''}'.trim().isNotEmpty) 'remisA': '${v['remisA']}'.trim(),
        });
        return null;
      });

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final m = c.magasin;
    final col = colCR(m);
    final signer = gestePeutEcran(c, gesteImagerieCrSigner);
    final jour = iso(c.aujourdhui);
    return ListeFiltreeSigh(
      nom: 'comptes-rendus-imagerie',
      // L'archivage de la SÉLECTION (RG-14) comme celui de la ligne : le tableau du kit le câble sur la collection du registre (passe d'intégration du 09/12/2026).
      collectionArchivage: col,
      titre: 'Comptes rendus d’imagerie',
      ecoute: Listenable.merge([col, m.collection('examensImagerie')]),
      lignes: lignes,
      champDate: 'date',
      axes: (c) => [
        tbChoix('modalite', 'Modalité', 'Toutes les modalités', [for (final x in modalitesImagerie) x.code], etiquette: (v) => modaliteOuInconnue(v).label),
        tbChoix('etat', 'Statut', 'Tous les statuts', [for (final e in crEtats) e.code], etiquette: crLibelleEtat),
        tbChoix('radiologue', 'Radiologue', 'Tous', [for (final r in lignes(c)) '${r['radiologue']}']),
      ],
      champsAxes: const ['modalite', 'etat', 'radiologue'],
      resume: (r) => '${r['reference']} — ${r['examen']} — ${crLibelleEtat('${r['etat']}')}',
      kpis: (rows) => [
        KpiSigh(libelle: 'À signer', valeur: nombre(crNombreASigner(rows)), icone: LucideIcons.fileSignature, ton: TonSigh.attention),
        KpiSigh(libelle: 'Signés du jour', valeur: nombre(crNombreSignesDuJour(rows, jour)), icone: LucideIcons.badgeCheck, ton: TonSigh.succes),
      ],
      avant: (ctx, _) => const MentionAValider('Rubriques et variables des examens (« Modèles ») : catalogue de l’imagerie, proposition à valider par le radiologue / Responsable Radiologie.'),
      messageVide: 'Aucun compte rendu d’imagerie.',
      triInitial: 'date',
      colonnes: [
        ColonneTableau(cle: 'date', libelle: 'Date', texte: (r) => dateHeureDe(r['date'])),
        ColonneTableau(cle: 'reference', libelle: 'Référence'),
        ColonneTableau(cle: 'modalite', libelle: 'Modalité', texte: (r) => modaliteOuInconnue('${r['modalite']}').label),
        ColonneTableau(cle: 'examen', libelle: 'Examen'),
        ColonneTableau(cle: 'patient', libelle: 'Patient', texte: (r) => '${r['patient'] ?? ''}'),
        ColonneTableau(cle: 'radiologue', libelle: 'Radiologue', texte: (r) => '${r['radiologue']}'.isEmpty ? '—' : '${r['radiologue']}'),
        ColonneTableau(
            cle: 'etat',
            libelle: 'Statut',
            texte: (r) => crLibelleEtat('${r['etat']}'),
            rendu: (_, r) => BadgeSigh(crLibelleEtat('${r['etat']}'),
                ton: r['etat'] == crASigner ? TonSigh.attention : (r['etat'] == crEnRedaction ? TonSigh.neutre : TonSigh.succes))),
      ],
      actionsLigne: (ctx, r) {
        final fiche = col.parId(r['id']) ?? r;
        return [
          BoutonIcone(key: Key('crimg:voir:${r['id']}'), icone: LucideIcons.eye, libelle: 'Consulter', onPressed: () => consulterCR(ctx, fiche)),
          if (c.droit.editer && !crVerrouille(fiche))
            BoutonIcone(key: Key('crimg:saisir:${r['id']}'), icone: LucideIcons.pencil, libelle: 'Poursuivre la saisie', onPressed: () => saisirCR(c, fiche, retour: c.ecranId)),
          if (signer && r['etat'] == crASigner)
            BoutonIcone(key: Key('crimg:signer:${r['id']}'), icone: LucideIcons.fileSignature, libelle: 'Signer (radiologue)', onPressed: () => _signer(ctx, c, r)),
          // Relecture des manuels (09/12/2026) : un ANCIEN compte rendu rendu sans signature se signe après coup (régularisation journalisée).
          if (signer && crRenduSansSignature(fiche))
            BoutonIcone(key: Key('crimg:signer:${r['id']}'), icone: LucideIcons.fileSignature, libelle: 'Signer (rendu sans signature)', onPressed: () => _signer(ctx, c, r)),
          if (signer && crEstSigne(fiche))
            BoutonIcone(key: Key('crimg:addendum:${r['id']}'), icone: LucideIcons.filePlus, libelle: 'Ajouter un addendum', onPressed: () => _addendum(ctx, c, r)),
          if (c.droit.editer && crEstSigne(fiche) && r['etat'] != crRemis)
            BoutonIcone(key: Key('crimg:remettre:${r['id']}'), icone: LucideIcons.handHelping, libelle: 'Remettre', onPressed: () => _remettre(ctx, c, r)),
          BoutonIcone(key: Key('crimg:imprimer:${r['id']}'), icone: LucideIcons.printer, libelle: 'Imprimer', onPressed: () => imprimerCR(ctx, fiche)),
          BoutonIcone(key: Key('crimg:pdf:${r['id']}'), icone: LucideIcons.fileDown, libelle: 'Télécharger le compte rendu (PDF)', onPressed: () => telechargerCR(ctx, fiche)),
          if (c.droit.annuler) BoutonIcone(key: Key('crimg:archiver:${r['id']}'), icone: LucideIcons.archive, libelle: 'Archiver', onPressed: () => archiverCR(ctx, fiche)),
        ];
      },
    );
  }
}
