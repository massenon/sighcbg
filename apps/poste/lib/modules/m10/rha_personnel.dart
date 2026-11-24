import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import '../../impression/piece.dart';

import '../../core/jetons_shell.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../m4/mat_commun.dart';
import '../m4/mat_crud.dart';
import '../../donnees/affectations_poste.dart' show textePosteAffiche;
import 'rha_commun.dart';
import 'rha_fiche_employe.dart';
import 'rhb_circuit.dart' show rhbPlanningPoste;

/// `m10-personnel` — dossiers des agents (identité, fonction, catégorie, ancienneté, N° CNSS, rémunération de base). Registre `K.crud` ; la fiche du tiroir est
/// `ficheEmploye` (six onglets) ; la fiche individuelle s'imprime. Indicateurs et ancienneté : `rha_regles.dart`, rejoués sur les vecteurs de la maquette.
class EcranPersonnel extends StatelessWidget with EcranMaquette {
  const EcranPersonnel({super.key});
  @override
  String get titre => 'Personnel';

  @override
  List<Widget> actionsEntete(BuildContext context) => [...actionsImporter(context, 'personnel')];
  @override
  String get description => 'Dossiers des agents : identité, fonction, catégorie, ancienneté, numéro CNSS et rémunération de base.';

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final col = c.magasin.collection('personnel');
    // La rémunération (salaire, CNSS) se lit avec le geste `rh_consulter_remuneration` (module RH, lot 4, 24/11/2026 : un seul droit) ; sinon la colonne le DIT.
    final remuneration = voitRemunerationAgent(c);
    // L'ÉQUIPE DU SURVEILLANT (BF, 23/11/2026) : à la portée « équipe » (geste « ouvrir la fiche de son équipe », sans lecture complète), la liste est celle des agents de SES services, sans
    // lui-même (`equipeDeLaSessionRh`), et ni catégorie, ni ancienneté, ni CNSS, ni salaire ne s'y lisent (masquage au domaine). Les autres portées gardent la liste entière.
    final portee = porteePersonnelDe(c);
    final reserve = portee == PorteePersonnel.equipe;
    final equipe = reserve
        ? {for (final a in equipeDeLaSessionRh(portee: portee, personnelActif: col.actives, moi: rhbPlanningPoste(c).moi()).agents) a['id']}
        : const <Object?>{};
    return CrudMat(
      filtreBase: reserve ? (r) => equipe.contains(r['id']) : null,
      collection: col,
      entite: 'agent',
      entiteP: 'agents',
      prefixeId: 'PER',
      triInitial: 'matricule',
      taillePage: 15,
      largeurTiroir: 768,
      source: 'Organigramme de la ${IdentiteClinique.nomCourt}.',
      colonnes: [
        ColonneTableau(cle: 'matricule', libelle: 'Mat.', droite: true, sansCoupure: true, rendu: (_, r) => matRef('${r['matricule']}')),
        ColonneTableau(
            cle: 'nomComplet',
            libelle: 'Agent',
            rendu: (_, r) => Row(mainAxisSize: MainAxisSize.min, children: [
                  Container(
                      width: 28,
                      height: 28,
                      alignment: Alignment.center,
                      decoration: const BoxDecoration(color: JetonsShell.slate100, shape: BoxShape.circle),
                      child: Text(rhaInitiales(r['nomComplet']), style: const TextStyle(color: JetonsShell.slate600, fontSize: 10, fontWeight: FontWeight.w600))),
                  const SizedBox(width: 8),
                  Flexible(child: matCelPatient('${r['nomComplet']}', textePosteAffiche(c.magasin, r, c.aujourdhui), mono: false)),
                ])),
        ColonneTableau(cle: 'fonction', libelle: 'Fonction', texte: (r) => rhaFonctionLabel(r['fonction']), rendu: (_, r) => BadgeSigh(rhaFonctionLabel(r['fonction']), ton: TonSigh.navy)),
        const ColonneTableau(cle: 'service', libelle: 'Service'),
        ColonneTableau(
            cle: 'categorie',
            libelle: 'Cat./Éch.',
            droite: true,
            texte: (r) => reserve ? 'réservé' : '${r['categorie'] ?? ''}${r['categorieProvisoire'] == true ? ' (à renseigner)' : ''}',
            rendu: (_, r) => reserve
                ? const Text('réservé', style: TextStyle(color: JetonsShell.slate400, fontSize: 12, fontStyle: FontStyle.italic))
                : Wrap(alignment: WrapAlignment.end, crossAxisAlignment: WrapCrossAlignment.center, spacing: 6, children: [
                  if (r['categorieProvisoire'] == true) const BadgeSigh('provisoire', ton: TonSigh.attention, icone: LucideIcons.hourglass),
                  Text('${r['categorie'] ?? ''}'),
                ])),
        ColonneTableau(
            cle: 'anciennete',
            libelle: 'Ancienneté',
            droite: true,
            valeur: (r) => reserve ? 0 : rhaJoursEntre(r['dateEmbauche'], c.aujourdhui),
            texte: (r) {
              if (reserve) return 'réservé';
              final a = rhaAnciennete(r['dateEmbauche'], c.aujourdhui);
              return '${a.ans} ans ${a.mois} mois';
            },
            rendu: (_, r) => reserve
                ? const Text('réservé', style: TextStyle(color: JetonsShell.slate400, fontSize: 12, fontStyle: FontStyle.italic))
                : Text(rhaAncienneteCourte(r['dateEmbauche'], c.aujourdhui))),
        ColonneTableau(
            cle: 'cnss',
            libelle: 'N° CNSS',
            sansCoupure: true,
            texte: (r) => remuneration ? '${r['cnss'] ?? ''}${r['cnssProvisoire'] == true ? ' (à renseigner)' : ''}' : 'réservé',
            rendu: (_, r) => remuneration
                ? Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 6, children: [
                    if (r['cnssProvisoire'] == true) const BadgeSigh('à renseigner', ton: TonSigh.attention, icone: LucideIcons.hourglass),
                    Text('${r['cnss'] ?? ''}', style: const TextStyle(fontFamily: matPoliceMono, fontSize: 12, color: JetonsShell.slate500)),
                  ])
                : const Text('réservé', style: TextStyle(color: JetonsShell.slate400, fontSize: 12, fontStyle: FontStyle.italic))),
        ColonneTableau(
            cle: 'salaireBase',
            libelle: 'Salaire de base',
            droite: true,
            texte: (r) => remuneration ? '${moneyOu(r['salaireBase'], 'Non renseigné', false)}${r['salaireProvisoire'] == true ? ' (provisoire)' : ''}' : 'réservé',
            // Le marquage « provisoire » reste VISIBLE tant que la valeur n'est pas arrêtée : l'icône ET le libellé, jamais la couleur seule.
            rendu: (_, r) => !remuneration
                ? const Text('réservé', style: TextStyle(color: JetonsShell.slate400, fontSize: 12, fontStyle: FontStyle.italic))
                : Wrap(alignment: WrapAlignment.end, crossAxisAlignment: WrapCrossAlignment.center, spacing: 6, runSpacing: 2, children: [
                  if (r['salaireProvisoire'] == true) const BadgeSigh('provisoire', ton: TonSigh.attention, icone: LucideIcons.hourglass),
                  Text(moneyOu(r['salaireBase'], 'Non renseigné', false), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: JetonsShell.slate800)),
                ])),
      ],
      champs: (m) => [
        const ChampDef.section('Identité'),
        const ChampDef(nom: 'matricule', libelle: 'Matricule', requis: true),
        const ChampDef(nom: 'nom', libelle: 'Nom', requis: true),
        const ChampDef(nom: 'prenom', libelle: 'Prénom(s)', requis: true),
        const ChampDef(nom: 'sexe', libelle: 'Sexe', type: TypeChamp.select, options: [OptionChamp('M', 'Masculin'), OptionChamp('F', 'Féminin')], aide: 'Facultatif : le logiciel ne présume pas le sexe d’un agent (« Non renseigné » tant qu’il n’est pas saisi).'),
        const ChampDef(nom: 'telephone', libelle: 'Téléphone', type: TypeChamp.tel),
        ChampDef(nom: 'situation', libelle: 'Situation matrimoniale', type: TypeChamp.select, options: rhaOptions(rhaSituations)),
        const ChampDef(nom: 'dateNaissance', libelle: 'Date de naissance', type: TypeChamp.date),
        const ChampDef.section('Affectation'),
        ChampDef(nom: 'fonction', libelle: 'Fonction', type: TypeChamp.select, requis: true, options: rhaOptionsFonctions()),
        // Le poste AFFICHÉ est lu des affectations en cours (module RH, lot 3, 24/11/2026) : ce texte du dossier ne vaut qu'à défaut d'affectation.
        const ChampDef(nom: 'poste', libelle: 'Poste au dossier', col: ColChamp.plein, aide: 'Le poste affiché est celui des affectations en cours ; ce texte ne vaut qu’à défaut.'),
        // Les deux données d'un médecin que les certificats portent (variables « Titre du médecin » et « Numéro d'ordre du médecin ») : facultatives, jamais inventées ; vides, un texte qui les emploie refuse la délivrance (VARIABLE_SANS_VALEUR).
        const ChampDef(nom: 'titreMedical', libelle: 'Titre médical', indicatif: 'ex. Docteur en médecine', aide: 'Facultatif : repris par les certificats qui emploient la variable « Titre du médecin ».'),
        const ChampDef(nom: 'numeroOrdre', libelle: 'Numéro d’ordre', aide: 'Facultatif : le numéro d’inscription à l’ordre professionnel, repris par les certificats qui emploient la variable « Numéro d’ordre du médecin ».'),
        ChampDef(
            nom: 'titreOrganigramme',
            libelle: 'Titre à l’organigramme',
            indicatif: 'ex. SG',
            aide: 'Facultatif, douze caractères au plus : le titre que l’agent porte à l’organigramme quand il diffère de son poste (un infirmier surveillant général).',
            valider: (v, _) => '${v ?? ''}'.trim().length > 12 ? 'Douze caractères au plus.' : null),
        ChampDef(nom: 'service', libelle: 'Service', type: TypeChamp.select, requis: true, options: optionsServices()),
        ChampDef(
            nom: 'servicesEquipe',
            libelle: 'Autres services dont l’agent a la charge',
            type: TypeChamp.multiselect,
            col: ColChamp.plein,
            options: optionsServices(),
            aide: 'Facultatif, pour un surveillant : son équipe réunit les agents de son service et de ceux-ci, sans lui-même.'),
        const ChampDef(nom: 'categorie', libelle: 'Catégorie / échelon', indicatif: 'ex. E3-1', aide: 'Facultatif : laissée vide, la catégorie est marquée « à renseigner » (aucune valeur par défaut).'),
        const ChampDef(nom: 'dateEmbauche', libelle: 'Date d’embauche', type: TypeChamp.date, requis: true),
        const ChampDef.section('Rémunération et couverture sociale'),
        // MODULE RH, lot 4 (24/11/2026) : le salaire n'est saisi ni lu sans le droit de consulter la rémunération (le champ est ABSENT ; la valeur enregistrée est conservée).
        if (remuneration) const ChampDef(nom: 'salaireBase', libelle: 'Salaire de base (FCFA)', type: TypeChamp.nombre, requis: true),
        const ChampDef(nom: 'cnss', libelle: 'Numéro CNSS', aide: 'Facultatif : laissé vide, le numéro est marqué « à renseigner ».'),
        const ChampDef.section('Sortie'),
        const ChampDef(nom: 'dateSortie', libelle: 'Date de sortie', type: TypeChamp.date),
        const ChampDef(nom: 'motifSortie', libelle: 'Motif de sortie', col: ColChamp.plein),
      ],
      valeursInitiales: () => const <String, Object?>{},
      // RIEN EN DUR : à la création, salaire, date d'embauche, catégorie, numéro CNSS (et sexe) sont VIDES. Le salaire et la date sont exigés par le formulaire ;
      // la catégorie et le numéro CNSS peuvent rester vides, et sont alors MARQUÉS « à renseigner » (valeur d'attente) au lieu d'être inventés.
      transformer: (ctx, v) {
        final f = rhaAgentEnregistrable({...v, if (remuneration) 'salaireBase': rhaNum(v['salaireBase'])});
        // Aucun service supplémentaire : le champ n'est pas écrit (la fiche reste celle de la maquette).
        if (((f['servicesEquipe'] as List?) ?? const []).isEmpty) f.remove('servicesEquipe');
        return {...f, ...rhaMarquerVides(f, rhaAttentePersonnel)};
      },
      // MODIFIER une valeur d'attente (salaire, date d'embauche) l'ARRÊTE : le drapeau « provisoire » tombe dans la même écriture, donc au même journal (RG-12 :
      // ancienne et nouvelle valeur, drapeau compris). Une valeur laissée telle quelle garde son marquage.
      transformerExistante: (ctx, v, existante) {
        final f = rhaAgentEnregistrable({...v, 'salaireBase': remuneration ? rhaNum(v['salaireBase']) : existante?['salaireBase']});
        // Retirer tous les services supplémentaires d'un agent qui en avait : la liste vide s'écrit ; sinon le champ reste absent.
        if (((f['servicesEquipe'] as List?) ?? const []).isEmpty && existante?['servicesEquipe'] == null) f.remove('servicesEquipe');
        return {...f, ...rhaValeursArretees(existante, f, rhaAttentePersonnel), ...rhaMarquerVides(f, rhaAttentePersonnel)};
      },
      intro: (ctx) {
        final actifs = col.actives;
        final salaires = actifs.where((a) => a['salaireProvisoire'] == true).length;
        final dates = actifs.where((a) => a['dateEmbaucheProvisoire'] == true).length;
        final categories = actifs.where((a) => a['categorieProvisoire'] == true).length;
        final cnss = actifs.where((a) => a['cnssProvisoire'] == true).length;
        if (!remuneration || salaires + dates + categories + cnss == 0) return const SizedBox.shrink();
        return Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: NoteSigh(
                'Valeurs d’attente : $salaires salaire(s), $dates date(s) d’embauche, $categories catégorie(s) et $cnss numéro(s) CNSS sont PROVISOIRES (marqués « provisoire » ou « à renseigner »). Ils le restent tant que la Direction n’a pas remis la valeur : la saisir depuis la fiche de l’agent l’arrête, et « Confirmer » (motif obligatoire, journalisé) retient une valeur d’attente telle quelle.',
                ton: TonSigh.attention,
                icone: LucideIcons.hourglass));
      },
      filtres: [
        FiltreTableau(nom: 'fonction', libelle: 'Fonction', options: rhaOptionsFonctions()),
        filtreService(),
        const FiltreTableau(nom: 'sexe', libelle: 'Sexe', options: [OptionChamp('M', 'Masculin'), OptionChamp('F', 'Féminin')]),
      ],
      // Masse salariale et salaire moyen sont des données de rémunération : sans le droit, restent l'effectif et la répartition.
      kpis: (ctx, rows) {
        final tous = rhaKpisW(rhaKpisPersonnel(rows), const [LucideIcons.usersRound, LucideIcons.banknote, LucideIcons.calculator, LucideIcons.users]);
        return remuneration ? tous : [tous[0], tous[3]];
      },
      detail: (ctx, f) => FicheEmploye(agent: f, c: ContexteEcran.of(ctx), ctx: ctx),
      etat: reserve ? null : (ctx, e) => matImprimer(ctx,
          titre: 'Fiche individuelle de l’agent',
          sousTitre: '${e['nomComplet']} — matricule ${e['matricule']}',
          cartouche: [
            ('Matricule', '${e['matricule']}'),
            ('Nom et prénoms', '${e['nomComplet']}'),
            ('Fonction', rhaFonctionLabel(e['fonction'])),
            ('Service', '${e['service'] ?? ''}'),
            ('Catégorie / échelon', '${e['categorie'] ?? ''}${e['categorieProvisoire'] == true ? ' (à renseigner)' : ''}'),
            ('Ancienneté', rhaAncienneteLongue(e['dateEmbauche'], c.aujourdhui)),
          ],
          blocs: [
            matBlocRubriques([
              ('Sexe', e['sexe'] == 'F' ? 'Féminin' : (e['sexe'] == 'M' ? 'Masculin' : 'Non renseigné')),
              ('Situation matrimoniale', '${e['situation'] ?? ''}'),
              ('Téléphone', '${e['telephone'] ?? ''}'),
              ('Date d’embauche', rhaDateFR(e['dateEmbauche']) + (e['dateEmbaucheProvisoire'] == true ? ' (provisoire : valeur d’attente)' : '')),
              ('Poste occupé', textePosteAffiche(c.magasin, e, c.aujourdhui)),
              if (remuneration) ('Numéro CNSS', '${e['cnss'] ?? ''}${e['cnssProvisoire'] == true ? ' (à renseigner)' : ''}'),
              if (remuneration) ('Salaire de base', moneyOu(e['salaireBase']) + (e['salaireProvisoire'] == true ? ' (provisoire : valeur d’attente)' : '')),
            ]),
          ],
          signatures: [Signature('L’Agent', nom: '${e['nomComplet']}'), rhaSignDa]),
    );
  }
}
