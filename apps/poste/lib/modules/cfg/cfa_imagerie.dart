import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../donnees/magasin.dart';
import '../../import/droits_import.dart' show DroitsImport;
import '../../kit/kit.dart';
import '../../kit/validation_poste.dart';
import '../../shell/contexte_ecran.dart';
import '../../core/service_installation.dart';
import '../m14/commun_m14.dart' show libelleRole;
import 'cfa_commun.dart';
import 'cfg_groupe_taxe.dart';
import 'cft_tarifs.dart' show ouvrirHistoriquePrix;

/// `cfg-imagerie-catalogue` — « Catalogue de l'imagerie » : les examens et les variables de leurs comptes rendus vivent AU MAGASIN (la doctrine du laboratoire
/// appliquée à l'imagerie), administrables. Une variable se FERME sans se supprimer : les comptes rendus déjà rendus la conservent. La modalité est une
/// propriété de l'EXAMEN (échographie, radiographie, mammographie, scanner, IRM) : c'est le catalogue qui range l'examen dans son tableau, jamais le compte rendu.
/// « Annexes » et « Conclusion » ne se paramètrent pas : texte libre, « à remplir par moi-même », écrit de la main de l'échographiste.
class EcranImagerieCatalogue extends StatelessWidget with EcranMaquette {
  const EcranImagerieCatalogue({super.key});
  @override
  String get titre => 'Catalogue de l’imagerie';
  @override
  String get description => 'Examens d’imagerie et variables de leurs comptes rendus : listes de choix, mesures, rubriques.';
  @override
  String get regle =>
      'Les listes pré-insérées viennent du brouillon manuscrit de l’échographiste et des cinq comptes rendus réels. Une variable se ferme sans se supprimer : les comptes rendus déjà rendus la conservent. « Annexes » et « Conclusion » ne se paramètrent pas : elles restent en texte libre — « à remplir par moi-même », écrit de sa main.';

  @override
  List<Widget> actionsEntete(BuildContext context) => [...actionsImporter(context, 'catalogue-imagerie')];

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final examens = c.magasin.collection('examensImagerie');
    final variables = c.magasin.collection('variablesImagerie');
    return ListenableBuilder(
        listenable: Listenable.merge([examens, variables, c.magasin.collection(valCollectionValidations), c.magasin.collection(colCategoriesBirads)]),
        builder: (ctx, _) {
          final vars = variables.actives;
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            cfaLectureSeule(c),
            cfaKpis(cfaKpisImagerie(
                examens: examens.actives.length,
                variables: vars.length,
                fermees: vars.where((v) => v['actif'] == false).length,
                listes: vars.where((v) => v['type'] == 'liste' || v['type'] == 'binaire').length)),
            const SizedBox(height: 16),
            OngletsSigh(onglets: [
              OngletDef(id: 'examens', libelle: 'Examens', compte: examens.actives.length, construire: (_) => const _OngletExamens()),
              OngletDef(id: 'variables', libelle: 'Variables', compte: vars.length, construire: (_) => const _OngletVariables()),
              // BI-RADS (Configuration v2, 07/12/2026) : les catégories proposées au compte rendu de mammographie et d'échographie mammaire.
              OngletDef(id: 'birads', libelle: 'BI-RADS', compte: c.magasin.collection(colCategoriesBirads).actives.length, construire: (_) => const _OngletBirads()),
            ]),
          ]);
        });
  }
}

class _OngletExamens extends StatelessWidget {
  const _OngletExamens();

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final variables = c.magasin.collection('variablesImagerie');
    return CfaTableau(
      collection: 'examensImagerie',
      validation: const ValidationCrud('imagerie'),
      entite: 'Examen',
      libelleNouveau: 'Nouvel examen',
      titreCreation: 'Examen d’imagerie',
      prefixeId: 'EXI',
      taillePage: 10,
      messageVide: 'Aucun examen au catalogue.',
      nomExport: 'imagerie-examens',
      // L'HISTORIQUE des prix de l'examen : son code tarifaire (le code de l'examen, ou le code tarifaire qu'il déclare).
      actionsLigneSup: (ctx, x) => [
        BoutonIcone(
            key: Key('imagerie:historique-prix:${x['code']}'),
            icone: LucideIcons.history,
            libelle: 'Historique des prix',
            onPressed: () => ouvrirHistoriquePrix(ctx, c, code: '${cfaVrai(x['tarifCode']) ? x['tarifCode'] : x['code']}', titre: 'Historique du prix : ${x['label']}')),
        ...commandeGroupeTaxe(ctx, c, cfaVrai(x['tarifCode']) ? x['tarifCode'] : x['code'], titre: 'Groupe de taxe — ${x['label']}'),
      ],
      colonnes: [
        ColonneTableau(cle: 'code', libelle: 'Code', texte: (x) => '${x['code'] ?? ''}', rendu: (_, x) => cfaCode(x['code'])),
        const ColonneTableau(cle: 'label', libelle: 'Intitulé'),
        ColonneTableau(cle: 'modalite', libelle: 'Modalité', valeur: (x) => _modalite(x), texte: (x) => _modalite(x)),
        ColonneTableau(
            cle: 'aValider',
            libelle: 'Origine',
            valeur: (x) => cfaVrai(x['aValider']) ? 'Proposition à valider' : 'Documentée',
            texte: (x) => cfaVrai(x['aValider']) || cfaVrai(x['valideLe']) ? ValidationPoste(c).texteBadge('imagerie', x['id']) : 'Documentée',
            rendu: (_, x) => cfaVrai(x['aValider']) || cfaVrai(x['valideLe'])
                ? (ValidationPoste(c).badge('imagerie', x['id']) ?? const BadgeSigh('À valider', ton: TonSigh.attention))
                : const BadgeSigh('Documentée', ton: TonSigh.succes)),
        ColonneTableau(cle: 'voie', libelle: 'Voie d’abord', texte: (x) => cfaOuTiret(x['voie'])),
        ColonneTableau(cle: 'region', libelle: 'Région', texte: (x) => cfaOuTiret(x['region'])),
        // Le groupe de taxe DGI de la prestation de l'examen (Configuration v2, 07/12/2026) : lu sur sa fiche tarifée (code tarifaire, sinon code de l'examen).
        ColonneTableau(
            cle: 'groupeTaxe',
            libelle: 'Groupe de taxe',
            texte: (x) => texteGroupeTaxe(groupeTaxeDuCode(c.magasin, cfaVrai(x['tarifCode']) ? x['tarifCode'] : x['code'])),
            rendu: (_, x) => celluleGroupeTaxe(groupeTaxeDuCode(c.magasin, cfaVrai(x['tarifCode']) ? x['tarifCode'] : x['code']))),
        ColonneTableau(
            cle: 'variables',
            libelle: 'Variables',
            droite: true,
            valeur: (x) => variables.actives.where((v) => v['examen'] == x['code']).length,
            texte: (x) => '${variables.actives.where((v) => v['examen'] == x['code']).length}'),
      ],
      champs: (e) => [
        const ChampDef(nom: 'code', libelle: 'Code', requis: true, aide: 'Aligné sur le code du référentiel tarifaire : un examen est un acte facturable.'),
        const ChampDef(nom: 'label', libelle: 'Intitulé', requis: true, col: ColChamp.plein),
        // La modalité range l'examen dans SON tableau : c'est le catalogue qui en décide, jamais le compte rendu.
        ChampDef(nom: 'modalite', libelle: 'Modalité', type: TypeChamp.select, requis: true, options: [for (final m in modalitesImagerie) OptionChamp(m.code, m.label)]),
        const ChampDef(nom: 'voie', libelle: 'Voie d’abord', aide: 'sus-pubienne, transpariétale…'),
        const ChampDef(nom: 'tarifCode', libelle: 'Code tarifaire (si différent)', aide: 'L’obstétricale du 1er trimestre se facture comme l’obstétricale.'),
        // Région anatomique et préparation du patient (Configuration v2, 07/12/2026) : saisies par le praticien de la modalité, aucune consigne n'est livrée.
        const ChampDef(nom: 'region', libelle: 'Région anatomique', aide: 'Thorax, abdomen, pelvis, sein… (sert au tri et aux statistiques).'),
        const ChampDef(
            nom: 'preparation',
            libelle: 'Préparation du patient',
            type: TypeChamp.textarea,
            lignes: 2,
            col: ColChamp.plein,
            aide: 'Consigne remise au patient avant l’examen (jeûne, vessie pleine…). Vide : aucune préparation. Rédigée par le praticien, jamais proposée par le logiciel.'),
      ],
      fiche: (s, e) => {...s},
      titreDetail: (x) => '${x['label']}',
    );
  }

  static String _modalite(Fiche x) => modaliteOuInconnue(modaliteDeExamen(x)).label;
}

class _OngletVariables extends StatelessWidget {
  const _OngletVariables();

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final examens = c.magasin.collection('examensImagerie');
    final col = c.magasin.collection('variablesImagerie');
    String libelleType(Object? code) => cfaTypesVariableImagerie.where((t) => t.$1 == code).map((t) => t.$2).firstOrNull ?? '$code';
    return CfaTableau(
      collection: 'variablesImagerie',
      validation: const ValidationCrud('imagerie'),
      entite: 'Variable',
      libelleNouveau: 'Nouvelle variable',
      titreCreation: 'Variable de compte rendu',
      prefixeId: 'VIM',
      taillePage: 15,
      messageVide: 'Aucune variable paramétrée.',
      nomExport: 'imagerie-variables',
      colonnes: [
        ColonneTableau(
            cle: 'examen',
            libelle: 'Examen',
            texte: (v) => '${examens.actives.where((x) => x['code'] == v['examen']).map((x) => x['label']).firstOrNull ?? v['examen']} ${v['rubrique'] ?? ''}',
            rendu: (_, v) => Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Text('${examens.actives.where((x) => x['code'] == v['examen']).map((x) => x['label']).firstOrNull ?? v['examen']}',
                      overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, height: 20 / 14, color: JetonsShell.slate700)),
                  Text('${v['rubrique'] ?? ''}', style: const TextStyle(fontSize: 12, height: 16 / 12, color: JetonsShell.slate400)),
                ])),
        const ColonneTableau(cle: 'libelle', libelle: 'Variable'),
        ColonneTableau(cle: 'type', libelle: 'Type', texte: (v) => libelleType(v['type']), rendu: (_, v) => BadgeSigh(libelleType(v['type']), ton: TonSigh.info)),
        ColonneTableau(
            cle: 'options',
            libelle: 'Choix / unité',
            texte: (v) => v['options'] is List && (v['options'] as List).isNotEmpty ? (v['options'] as List).join(' · ') : cfaOuTiret(v['unite']),
            rendu: (_, v) => v['options'] is List && (v['options'] as List).isNotEmpty
                ? Text((v['options'] as List).join(' · '), style: const TextStyle(fontSize: 12, height: 16 / 12, color: JetonsShell.slate600))
                : Text(cfaOuTiret(v['unite']), style: const TextStyle(fontFamily: 'LiberationMono', fontSize: 12, height: 16 / 12, color: JetonsShell.slate500))),
        ColonneTableau(
            cle: 'actif',
            libelle: 'État',
            droite: true,
            texte: (v) => v['actif'] == false ? 'Fermée' : 'Active',
            rendu: (_, v) => v['actif'] == false ? const BadgeSigh('Fermée') : const BadgeSigh('Active', ton: TonSigh.succes)),
        ColonneTableau(
            cle: 'aValider',
            libelle: 'Validation',
            droite: true,
            valeur: (v) => cfaVrai(v['aValider']) ? 'à valider' : (cfaVrai(v['valideLe']) ? 'validée' : ''),
            texte: (v) => cfaVrai(v['aValider']) || cfaVrai(v['valideLe']) ? ValidationPoste(c).texteBadge('imagerie', v['id']) : 'sans objet',
            rendu: (_, v) => cfaVrai(v['aValider']) || cfaVrai(v['valideLe'])
                ? (ValidationPoste(c).badge('imagerie', v['id']) ?? const BadgeSigh('À valider', ton: TonSigh.attention))
                : Text('sans objet', style: TextStyle(fontSize: 12, height: 16 / 12, color: JetonsShell.slate300))),
      ],
      champs: (e) => [
        ChampDef(
            nom: 'examen',
            libelle: 'Examen',
            type: TypeChamp.select,
            requis: true,
            col: ColChamp.plein,
            options: [for (final x in examens.actives) OptionChamp('${x['code']}', '${x['label']}')]),
        const ChampDef(nom: 'code', libelle: 'Code de la variable', requis: true),
        const ChampDef(nom: 'libelle', libelle: 'Intitulé', requis: true, col: ColChamp.plein),
        ChampDef(nom: 'type', libelle: 'Type', type: TypeChamp.select, requis: true, options: [for (final t in cfaTypesVariableImagerie) OptionChamp(t.$1, t.$2)]),
        const ChampDef(nom: 'optionsTexte', libelle: 'Choix proposés (séparés par |)', col: ColChamp.plein, aide: 'Pour une liste ou un binaire — par exemple « homogène|hétérogène ».'),
        const ChampDef(nom: 'unite', libelle: 'Unité', aide: 'mm, g, ml… pour une mesure.'),
        const ChampDef(nom: 'rubrique', libelle: 'Rubrique du compte rendu', requis: true),
        const ChampDef(nom: 'normal', libelle: 'Valeur normale attendue', aide: 'Ce qui s’en écarte est mis en gras sur la pièce.'),
        const ChampDef(nom: 'ordre', libelle: 'Rang de rendu', type: TypeChamp.nombre, requis: true),
      ],
      // À l'édition, les choix se relisent dans le champ texte : le formulaire est prérempli depuis la fiche.
      preparer: (v) => {...v, 'optionsTexte': cfaOptionsTexte(v)},
      fiche: (s, e) => cfaTransformVariableImagerie(s),
      taille: TailleModale.lg,
      titreDetail: (v) => '${v['libelle']}',
      // Fermer une variable la retire des comptes rendus à venir sans toucher à ceux déjà rendus : c'est un geste d'écriture, ABSENT sans le droit.
      actionsLigneApres: (ctx, v) => [
        if (c.droit.editer)
          BoutonIcone(
              icone: v['actif'] == false ? LucideIcons.eye : LucideIcons.eyeOff,
              libelle: v['actif'] == false ? 'Rouvrir la variable' : 'Fermer la variable',
              onPressed: () {
                // L'état se lit AVANT l'écriture (écart E845).
                final etaitFermee = v['actif'] == false;
                col.mettreAJour(v['id'], {'actif': etaitFermee});
                final m = cfaMessageBascule(etaitFermee: etaitFermee);
                ToastsSigh.afficher(ctx, m.message, type: TypeToast.succes, detail: m.detail);
              }),
      ],
    );
  }
}


/// L'onglet « BI-RADS » (Configuration v2, 07/12/2026) : les catégories que le compte rendu de mammographie et d'échographie mammaire propose. Elles s'IMPORTENT du fichier du
/// radiologue (jeu `birads`) ou se saisissent ; tant qu'une modalité n'en a aucune, le compte rendu propose la GRAINE ACR 0 à 6, « à valider par le radiologue », et l'écran le dit.
/// « Semer la graine ACR » l'écrit dans la base (toujours « à valider ») pour qu'elle se relise et se complète.
class _OngletBirads extends StatelessWidget {
  const _OngletBirads();

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final col = c.magasin.collection(colCategoriesBirads);
    return ListenableBuilder(listenable: col, builder: (ctx, _) => _corps(context, c, col));
  }

  Widget _corps(BuildContext context, ContexteEcran c, CollectionMagasin col) {
    final sansCategorie = [for (final m in biradsModalites.keys) if (!col.actives.any((x) => x['modalite'] == m)) m];
    final peutImporter = DroitsImport(c).peutImporter(jeuBirads);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (sansCategorie.isNotEmpty) ...[
        NoteSigh(
            key: const Key('birads:graine'),
            'Aucune catégorie tenue pour ${[for (final m in sansCategorie) biradsModalites[m]].join(' et ')} : le compte rendu propose la graine ACR (catégories 0 à 6, sans conduite à tenir), ${biradsMotifAValider[0].toLowerCase()}${biradsMotifAValider.substring(1)}. Importez le fichier du radiologue ou semez la graine pour la relire.',
            ton: TonSigh.attention,
            icone: LucideIcons.info),
        const SizedBox(height: 12),
      ],
      CfaTableau(
        collection: colCategoriesBirads,
        validation: const ValidationCrud('imagerie'),
        entite: 'Catégorie BI-RADS',
        libelleNouveau: 'Nouvelle catégorie',
        titreCreation: 'Catégorie BI-RADS',
        prefixeId: 'BIR',
        nomExport: 'imagerie-birads',
        messageVide: 'Aucune catégorie BI-RADS tenue : la graine ACR s’applique, adoptée par la Direction, à contresigner par le radiologue.',
        actions: [
          if (peutImporter)
            BoutonSigh(
                key: const Key('birads:importer'),
                libelle: 'Importer',
                icone: LucideIcons.fileUp,
                variante: VarianteBouton.secondaire,
                onPressed: () => ouvrirImport(context, jeuBirads)),
          if (c.droit.editer && sansCategorie.isNotEmpty)
            BoutonSigh(
                key: const Key('birads:semer'),
                libelle: 'Semer la graine ACR (à valider)',
                icone: LucideIcons.plus,
                variante: VarianteBouton.secondaire,
                onPressed: () {
                  for (final m in sansCategorie) {
                    for (final f in biradsFichesGraine(m)) {
                      col.inserer({'statut': 'actif', ...f}, prefixe: 'BIR');
                    }
                  }
                  ToastsSigh.afficher(context, 'Graine ACR semée, adoptée par la Direction, à contresigner par le radiologue.', type: TypeToast.succes);
                }),
        ],
        colonnes: [
          ColonneTableau(cle: 'modalite', libelle: 'Modalité', texte: (x) => biradsModalites['${x['modalite']}'] ?? '${x['modalite'] ?? ''}'),
          ColonneTableau(cle: 'categorie', libelle: 'Catégorie', texte: (x) => 'BI-RADS ${x['categorie'] ?? ''}'),
          const ColonneTableau(cle: 'libelle', libelle: 'Libellé'),
          ColonneTableau(cle: 'conduite', libelle: 'Conduite à tenir', texte: (x) => cfaOuTiret(x['conduite'])),
          ColonneTableau(
              cle: 'aValider',
              libelle: 'Statut',
              valeur: (x) => cfaVrai(x['aValider']) ? biradsMotifAValider : (cfaVrai(x['valideLe']) ? mentionValidation(x) : 'Validée'),
              rendu: (_, x) => cfaVrai(x['aValider'])
                  ? const BadgeSigh(biradsMotifAValider, ton: TonSigh.attention)
                  : BadgeSigh(cfaVrai(x['valideLe']) ? mentionValidation(x) : 'Validée', ton: TonSigh.succes)),
        ],
        // J3 (Direction, 09/12/2026) : « Contresigner » une catégorie, par le radiologue (Responsable Radiologie) OU l'administrateur ; tracé (rôle, date, motif facultatif),
        // la mention devient « Validé par <nom> (<rôle>) le JJ/MM/AAAA » (K4, 09/12/2026) ; ABSENT sur un poste rattaché et pour tout autre rôle (`refusValidationMention`).
        actionsLigneSup: (ctx, x) => [
          if (cfaVrai(x['aValider']) &&
              refusValidationMention(
                      posteRattache: ServiceInstallation.de(c.magasin).rattache,
                      role: c.role,
                      libelleRole: libelleRole(c.magasin, c.role),
                      professionnels: const ['radiologue', 'responsable radiologie']) ==
                  null)
            BoutonIcone(
                key: Key('birads:contresigner:${x['id']}'),
                icone: LucideIcons.badgeCheck,
                libelle: 'Contresigner',
                onPressed: () async {
                  final motif = await confirmerAvecMotif(ctx,
                      titre: 'Contresigner la catégorie BI-RADS ${x['categorie']} ?',
                      message: 'La contresignature est tracée (nom, rôle et date) ; la mention devient « Validé par ${acteur(c).nom} (${libelleRole(c.magasin, c.role)}) le … ». Motif facultatif.',
                      libelleOk: 'Contresigner',
                      motifObligatoire: false,
                      motifFacultatif: true);
                  if (motif == null || !ctx.mounted) return;
                  final annuler = col.mettreAJour(x['id'], {
                    'aValider': false,
                    'valideLe': c.aujourdhui.toUtc().toIso8601String(),
                    'validePar': acteur(c).nom,
                    'valideRole': c.role,
                    'valideRoleLibelle': libelleRole(c.magasin, c.role),
                    if (motif.trim().isNotEmpty) 'motifValidation': motif.trim(),
                  });
                  ToastsSigh.afficher(ctx, 'Catégorie contresignée.', type: TypeToast.succes, annuler: annuler);
                }),
        ],
        champs: (e) => [
          ChampDef(nom: 'modalite', libelle: 'Modalité', type: TypeChamp.select, requis: true, options: [for (final m in biradsModalites.entries) OptionChamp(m.key, m.value)]),
          ChampDef(
              nom: 'categorie',
              libelle: 'Catégorie',
              requis: true,
              aide: 'Un chiffre de 0 à 6, suivi au plus d’une lettre (4A, 4B, 4C).',
              valider: (v, _) => biradsCodeValide(v) ? null : 'Un chiffre de 0 à 6, suivi au plus d’une lettre A, B ou C.'),
          const ChampDef(nom: 'libelle', libelle: 'Libellé', requis: true, col: ColChamp.plein),
          const ChampDef(nom: 'conduite', libelle: 'Conduite à tenir', type: TypeChamp.textarea, lignes: 2, col: ColChamp.plein),
          const ChampDef(nom: 'aValider', libelle: 'À valider par le radiologue', type: TypeChamp.case_),
        ],
        fiche: (s, e) => {...s, 'categorie': '${s['categorie'] ?? ''}'.trim().toUpperCase()},
        titreDetail: (x) => 'BI-RADS ${x['categorie']} — ${biradsModalites['${x['modalite']}'] ?? ''}',
      ),
    ]);
  }
}
