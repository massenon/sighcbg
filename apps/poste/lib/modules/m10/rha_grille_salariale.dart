import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../donnees/remunerations_poste.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import 'rha_remuneration.dart';

/// `m10-grille-salariale` — « Grille salariale » (module RH, lot 4, Direction, 24/11/2026) : catégories, échelons et coefficients relatifs, valeur de référence SAISIE par la clinique, règle de
/// passage d'échelon, feuille de calcul (non calculable tant que la valeur de référence est vide), versions datées avec leur motif. La structure par défaut est une proposition « à valider »,
/// sans aucun franc ; elle se règle par une nouvelle version datée (geste `rh_regler_grille`) ou se remplace par l'import du classeur (`imp-grille-salariale`). Les montants (valeur de référence,
/// feuille de calcul) sont masqués sans le geste `rh_consulter_remuneration`.
///
/// COLONNE ACTIONS (Direction, 25/11/2026) : chaque ligne de la feuille porte « Modifier » (une NOUVELLE VERSION datée de la grille où cette ligne change, jamais une réécriture ; geste
/// `rh_regler_grille`) ; chaque version PROPOSÉE porte « Valider » et « Rejeter » (motif obligatoire ; geste `rh_valider_remuneration`, jamais pour l'auteur de la version). Une commande sans
/// le droit est ABSENTE, jamais grisée.
class EcranGrilleSalariale extends StatelessWidget with EcranMaquette {
  const EcranGrilleSalariale({super.key});

  @override
  String get titre => 'Grille salariale';

  @override
  String get description => 'Catégories, échelons et coefficients ; valeur de référence saisie par la clinique ; versions datées.';

  @override
  VoidCallback? commandeNouveau(BuildContext context) {
    final c = ContexteEcran.of(context);
    return droitsRemuneration(c).reglerGrille ? () => ouvrirNouvelleVersionGrille(context, c) : null;
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final m = c.magasin;
    return ListenableBuilder(
        listenable: m.collection(colGrillesSalariales),
        builder: (context, _) {
          final d = droitsRemuneration(c);
          final voit = d.consulter;
          final service = RemunerationsPoste(m);
          final g = service.grilleALaDate(c.aujourdhui);
          final grille = g.grille;
          final feuille = feuilleCalculGrille(grille);
          final versions = [...service.versionsGrille()]..sort((a, b) => '${b['dateEffet'] ?? ''}'.compareTo('${a['dateEffet'] ?? ''}'));
          final valeur = grille.valeurReference;
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            KpiGrilleSigh(kpis: [
              KpiSigh(
                  libelle: 'Version en vigueur',
                  valeur: g.proposition ? 'Proposition' : _dateFr(grille.dateEffet),
                  indice: grille.aValider ? 'À valider par la Direction' : null,
                  icone: LucideIcons.calendarCheck,
                  ton: grille.aValider ? TonSigh.attention : TonSigh.succes),
              KpiSigh(libelle: 'Catégories', valeur: nombre(grille.categories.length), icone: LucideIcons.layers),
              KpiSigh(
                  libelle: libellesUnitesReference[grille.uniteReference] ?? 'Valeur de référence',
                  valeur: !voit ? montantMasque : (valeur == null || valeur <= 0 ? 'Non saisie' : money(valeur)),
                  icone: LucideIcons.banknote,
                  ton: valeur == null ? TonSigh.attention : TonSigh.navy),
              KpiSigh(
                  libelle: 'Passage d’échelon',
                  valeur: grille.dureeEchelonMois == null || grille.dureeEchelonMois == 0 ? 'Aucun passage automatique' : 'Tous les ${grille.dureeEchelonMois} mois',
                  icone: LucideIcons.trendingUp),
            ]),
            const SizedBox(height: 16),
            // CRUD (demande du 12/12/2026, « on ne voit pas le bouton Ajouter ») : « Ajouter une grille salariale » est proposé en en-tête (héros) ET sur la barre de chaque tableau, sous
            // `rh_regler_grille`. Sans ce droit la commande reste ABSENTE, mais la restriction S'ANNONCE : un écran qui se tait fait croire au module incomplet.
            if (!d.reglerGrille) ...[
              const NoteSigh(
                  key: Key('grille:lecture-seule'),
                  'Vous consultez la grille en lecture : ajouter ou modifier une grille salariale est réservé aux profils qui détiennent le droit « Régler la grille salariale » '
                  '(Directrice Administrative et Financière, RH, Direction). Une nouvelle grille se valide ensuite par une autre personne habilitée.'),
              const SizedBox(height: 16),
            ],
            OngletsSigh(onglets: [
              OngletDef(
                  id: 'feuille',
                  libelle: 'Feuille de calcul',
                  compte: feuille.length,
                  construire: (_) => Padding(
                      padding: const EdgeInsets.only(top: 16),
                      child: TableauSigh(
                        key: const Key('grille:feuille'),
                        nomExport: 'grille-salariale',
                        taillePage: 30,
                        messageVide: 'Aucune ligne de grille.',
                        actions: [if (d.reglerGrille) _boutonAjouter(context, c)],
                        colonnes: [
                          const ColonneTableau(cle: 'categorie', libelle: 'Catégorie'),
                          const ColonneTableau(cle: 'libelle', libelle: 'Intitulé'),
                          const ColonneTableau(cle: 'echelon', libelle: 'Échelon', droite: true),
                          const ColonneTableau(cle: 'coefficient', libelle: 'Coefficient', droite: true),
                          const ColonneTableau(cle: 'formule', libelle: 'Calcul'),
                          const ColonneTableau(cle: 'montant', libelle: 'Salaire de base', droite: true),
                        ],
                        lignes: [
                          for (final x in feuille)
                            {
                              'id': '${x['categorie']}-${x['echelon']}',
                              'categorie': '${x['categorie']}',
                              'libelle': '${x['libelleCategorie']}',
                              'echelon': '${x['echelon']}',
                              'coefficient': '${x['coefficient']}'.replaceAll('.', ','),
                              'formule': '${x['formule']}'.replaceAll('.', ','),
                              'montant': !voit ? montantMasque : (x['calculable'] == true ? money(x['montant']) : '_____'),
                              '_rang': x['echelon'],
                            }
                        ],
                        actionsLigne: (ctx, r) => [
                          if (d.reglerGrille)
                            BoutonIcone(
                                key: Key('grille:modifier:${r['id']}'),
                                icone: LucideIcons.pencil,
                                libelle: 'Modifier',
                                onPressed: () => ouvrirModifierLigneGrille(ctx, c, categorie: '${r['categorie']}', rang: (r['_rang'] as num).toInt())),
                        ],
                      ))),
              OngletDef(
                  id: 'versions',
                  libelle: 'Versions datées',
                  compte: versions.length,
                  construire: (_) => Padding(
                      padding: const EdgeInsets.only(top: 16),
                      // L'état vide passe par le TABLEAU (carte, barre d'outils, en-têtes, message centré) comme partout ailleurs (demande du 12/12/2026) : un message posé seul sur le fond
                      // de l'onglet sortait du design system.
                      child: TableauSigh(
                              key: const Key('grille:versions'),
                              nomExport: 'grille-salariale-versions',
                              messageVide: 'Aucune version enregistrée.',
                              indiceVide: 'La structure affichée à la feuille de calcul est la proposition à valider. « Ajouter une grille salariale » enregistre la première version datée.',
                              actions: [if (d.reglerGrille) _boutonAjouter(context, c)],
                              colonnes: [
                                const ColonneTableau(cle: 'effet', libelle: 'Date d’effet', sansCoupure: true),
                                const ColonneTableau(cle: 'valeur', libelle: 'Valeur de référence', droite: true),
                                const ColonneTableau(cle: 'passage', libelle: 'Passage'),
                                const ColonneTableau(cle: 'motif', libelle: 'Motif'),
                                const ColonneTableau(cle: 'auteur', libelle: 'Auteur'),
                                ColonneTableau(
                                    cle: 'decision',
                                    libelle: 'Décision',
                                    rendu: (_, r) => BadgeSigh('${r['decision']}', ton: switch ('${r['_code']}') { 'validee' => TonSigh.succes, 'rejetee' => TonSigh.danger, _ => TonSigh.attention })),
                              ],
                              lignes: [
                                for (final v in versions)
                                  {
                                    'id': '${v['id']}',
                                    'effet': _dateFr('${v['dateEffet'] ?? ''}'),
                                    'valeur': !voit ? montantMasque : (v['valeurReference'] is num ? money(v['valeurReference']) : 'Non saisie'),
                                    'passage': v['dureeEchelonMois'] is num && (v['dureeEchelonMois'] as num) > 0 ? '${v['dureeEchelonMois']} mois' : 'Aucun',
                                    'motif': grilleRejetee(v) && v['motifDecision'] != null ? '${v['motif'] ?? '—'} — rejet : ${v['motifDecision']}' : '${v['motif'] ?? v['source'] ?? '—'}',
                                    'auteur': '${v['auteur'] ?? '—'}',
                                    '_code': grilleEstProposition(v) ? 'proposee' : (grilleRejetee(v) ? 'rejetee' : 'validee'),
                                    'decision': grilleEstProposition(v)
                                        ? 'Proposée'
                                        : grilleRejetee(v)
                                            ? 'Rejetée par ${v['validateur'] ?? '—'}'
                                            : (v['validateur'] == null ? 'Validée' : 'Validée par ${v['validateur']}'),
                                    '_v': v,
                                  }
                              ],
                              actionsLigne: (ctx, r) => [
                                BoutonIcone(
                                    key: Key('grille:consulter:${r['id']}'), icone: LucideIcons.eye, libelle: 'Consulter', onPressed: () => consulterVersionGrille(ctx, c, r['_v'] as Map<String, Object?>)),
                                ...commandesVersionGrille(ctx, c, r['_v'] as Map<String, Object?>),
                              ],
                            ))),
            ]),
          ]);
        });
  }
}

/// « Ajouter une grille salariale » : la même commande que le héros (une nouvelle version datée, proposée à la validation).
Widget _boutonAjouter(BuildContext context, ContexteEcran c) => BoutonSigh(
    key: const Key('grille:ajouter'), libelle: 'Ajouter une grille salariale', icone: LucideIcons.plus, onPressed: () => ouvrirNouvelleVersionGrille(context, c));

/// « Consulter » une version : sa date d'effet, sa décision et sa feuille de calcul (catégories, échelons, coefficients, salaire de base si la session lit les montants).
void consulterVersionGrille(BuildContext ctx, ContexteEcran c, Map<String, Object?> v) {
  final voit = voitMontantsRemuneration(c);
  final g = GrilleSalariale.depuisFiche(v);
  final feuille = feuilleCalculGrille(g);
  final decision = grilleEstProposition(v) ? 'Proposée, à valider' : (grilleRejetee(v) ? 'Rejetée' : 'Validée');
  afficherModale<void>(ctx,
      titre: 'Grille salariale au ${_dateFr('${v['dateEffet'] ?? ''}')}',
      sousTitre: '$decision · ${v['motif'] ?? v['source'] ?? 'sans motif'}',
      taille: TailleModale.lg,
      corps: Column(key: const Key('grille:detail'), crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        KpiGrilleSigh(kpis: [
          KpiSigh(libelle: 'Date d’effet', valeur: _dateFr('${v['dateEffet'] ?? ''}'), icone: LucideIcons.calendarCheck),
          KpiSigh(libelle: 'Catégories', valeur: nombre(g.categories.length), icone: LucideIcons.layers),
          KpiSigh(
              libelle: 'Valeur de référence',
              valeur: !voit ? montantMasque : (g.valeurReference == null || g.valeurReference! <= 0 ? 'Non saisie' : money(g.valeurReference)),
              icone: LucideIcons.banknote),
          KpiSigh(libelle: 'Décision', valeur: decision, icone: LucideIcons.badgeCheck, ton: grilleEstProposition(v) ? TonSigh.attention : (grilleRejetee(v) ? TonSigh.danger : TonSigh.succes)),
        ]),
        const SizedBox(height: 16),
        MiniTableauSigh(colonnes: [
          ColonneMini('Catégorie', (l) => '${l['categorie']}'),
          ColonneMini('Intitulé', (l) => '${l['libelleCategorie']}'),
          ColonneMini('Échelon', (l) => '${l['echelon']}', droite: true),
          ColonneMini('Coefficient', (l) => '${l['coefficient']}'.replaceAll('.', ','), droite: true),
          ColonneMini('Salaire de base', (l) => !voit ? montantMasque : (l['calculable'] == true ? money(l['montant']) : '_____'), droite: true),
        ], lignes: feuille),
      ]),
      pied: (fermer) => [BoutonSigh(libelle: 'Fermer', variante: VarianteBouton.secondaire, onPressed: fermer)]);
}

String _dateFr(String? iso) {
  final d = DateTime.tryParse('${iso ?? ''}');
  return d == null ? '—' : dateFR(d);
}

bool _memePersonne(Object? a, String b) => '${a ?? ''}'.trim().toLowerCase() == b.trim().toLowerCase();

/// Les commandes d'une version de la grille (colonne Actions) : « Modifier » (une nouvelle version datée reprise de celle-ci) sous `rh_regler_grille` ; « Valider » et « Rejeter » pour une
/// version PROPOSÉE, sous `rh_valider_remuneration`, absentes pour son auteur (le validateur n'est jamais l'auteur).
List<Widget> commandesVersionGrille(BuildContext ctx, ContexteEcran c, Map<String, Object?> v) {
  final d = droitsRemuneration(c);
  final id = '${v['id']}';
  final decider = grilleEstProposition(v) && d.valider && !_memePersonne(v['auteur'], auteurSession(c));
  return [
    if (d.reglerGrille && !grilleRejetee(v))
      BoutonIcone(key: Key('grille:modifier-version:$id'), icone: LucideIcons.pencil, libelle: 'Modifier', onPressed: () => ouvrirNouvelleVersionGrille(ctx, c, base: GrilleSalariale.depuisFiche(v))),
    if (decider) ...[
      BoutonIcone(key: Key('grille:valider:$id'), icone: LucideIcons.check, libelle: 'Valider', onPressed: () => deciderVersionGrille(ctx, c, id, valider: true)),
      BoutonIcone(key: Key('grille:rejeter:$id'), icone: LucideIcons.x, libelle: 'Rejeter', onPressed: () => deciderVersionGrille(ctx, c, id, valider: false)),
    ],
  ];
}

/// « Valider » (confirmation, motif facultatif) ou « Rejeter » (motif obligatoire) une version proposée de la grille.
Future<void> deciderVersionGrille(BuildContext ctx, ContexteEcran c, String id, {required bool valider}) async {
  final motif = await confirmerAvecMotif(ctx,
      titre: valider ? 'Valider cette version de la grille ?' : 'Rejeter cette version de la grille ?',
      message: valider
          ? 'La version n’est plus « à valider » : elle s’applique à sa date d’effet. La validation est journalisée.'
          : 'La version reste dans l’historique, rejetée : elle ne s’applique jamais. Le motif est communiqué à son auteur.',
      libelleOk: valider ? 'Valider' : 'Rejeter',
      motifObligatoire: !valider,
      dangereux: !valider);
  if (motif == null || !ctx.mounted) return;
  final service = remunerationsDe(c);
  final refus = service.deciderVersionGrille(peut: droitsRemuneration(c).valider, ficheId: id, valider: valider, valideur: auteurSession(c), aujourdhui: c.aujourdhui, motif: motif);
  if (refus.isNotEmpty) {
    toastRefusRh(ctx, refus.first);
    return;
  }
  if (service.deposer != null) return toastDeposeRh(ctx);
  ToastsSigh.afficher(ctx, valider ? 'Version de la grille validée.' : 'Version de la grille rejetée.', type: TypeToast.succes);
}

/// « Modifier » une ligne de la feuille : la modale d'ÉDITION d'une NOUVELLE VERSION datée de la grille en vigueur, où seule cette ligne change (intitulé de la catégorie, coefficient de
/// l'échelon). La version naît PROPOSÉE (à valider par une autre personne habilitée) ; rien n'est réécrit.
void ouvrirModifierLigneGrille(BuildContext ctx, ContexteEcran c, {required String categorie, required int rang}) {
  final service = remunerationsDe(c);
  final actuelle = service.grilleALaDate(c.aujourdhui).grille;
  final cat = actuelle.categorie(categorie);
  final ech = cat?.echelon(rang);
  if (cat == null || ech == null) {
    toastRefusRh(ctx, const RefusRh('LIGNE_INTROUVABLE', 'Cette ligne n’existe plus dans la grille en vigueur.', 'Recharger l’écran.'));
    return;
  }
  final champs = <ChampDef>[
    const ChampDef(nom: 'dateEffet', libelle: 'Date d’effet de la nouvelle version', type: TypeChamp.date, requis: true),
    const ChampDef(nom: 'libelle', libelle: 'Intitulé de la catégorie', requis: true, col: ColChamp.plein),
    const ChampDef(nom: 'coefficient', libelle: 'Coefficient de l’échelon', type: TypeChamp.nombre, requis: true),
    const ChampDef(nom: 'motif', libelle: 'Motif de la version', type: TypeChamp.textarea, lignes: 2, requis: true, col: ColChamp.plein),
  ];
  final ctl = ControleurFormulaire(champs, {
    'dateEffet': iso(c.aujourdhui),
    'libelle': cat.libelle,
    'coefficient': '${ech.coefficient}'.replaceAll('.', ','),
    'motif': '',
  });
  afficherModale<void>(ctx,
      titre: 'Modifier la ligne $categorie, échelon $rang',
      sousTitre: 'Une nouvelle version datée de la grille, proposée à la validation : la version en vigueur ne se réécrit pas.',
      taille: TailleModale.md,
      corps: FormulaireSigh(controleur: ctl),
      pied: (fermer) => [
            BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
            BoutonSigh(
                key: const Key('grille:enregistrer-ligne'),
                libelle: 'Enregistrer la version',
                icone: LucideIcons.save,
                onPressed: () {
                  final v = ctl.valider();
                  if (v == null) return;
                  final coef = num.tryParse('${v['coefficient'] ?? ''}'.trim().replaceAll(',', '.'));
                  if (coef == null || coef <= 0) {
                    toastRefusRh(ctx, const RefusRh('COEFFICIENT_INVALIDE', 'Le coefficient est un nombre positif.', 'Saisir le coefficient de l’échelon.'));
                    return;
                  }
                  final date = '${v['dateEffet']}'.length >= 10 ? '${v['dateEffet']}'.substring(0, 10) : '${v['dateEffet']}';
                  final g = grilleAvecLigne(actuelle, categorie: categorie, rang: rang, coefficient: coef, libelle: '${v['libelle'] ?? ''}', dateEffet: date);
                  final refus = service.enregistrerVersionGrille(peut: droitsRemuneration(c).reglerGrille, grille: g, motif: '${v['motif'] ?? ''}', auteur: auteurSession(c));
                  if (refus.isNotEmpty) {
                    toastRefusRh(ctx, refus.first);
                    return;
                  }
                  fermer();
                  if (service.deposer != null) return toastDeposeRh(ctx);
                  ToastsSigh.afficher(ctx, 'Nouvelle version de la grille proposée à la validation.', type: TypeToast.succes);
                }),
          ]);
}

/// « Nouvelle version » : date d'effet, valeur de référence (si la session lit les montants), unité, durée de passage d'échelon, motif. La structure (catégories, échelons, coefficients) est
/// reprise de [base] (« Modifier » une version) ou de la version en vigueur ; elle se remplace par l'import du classeur. La version naît PROPOSÉE (à valider, 25/11/2026).
void ouvrirNouvelleVersionGrille(BuildContext ctx, ContexteEcran c, {GrilleSalariale? base}) {
  final service = remunerationsDe(c);
  final actuelle = base ?? service.grilleALaDate(c.aujourdhui).grille;
  final voit = voitMontantsRemuneration(c);
  final champs = <ChampDef>[
    const ChampDef(nom: 'dateEffet', libelle: 'Date d’effet', type: TypeChamp.date, requis: true),
    if (voit) const ChampDef(nom: 'valeurReference', libelle: 'Valeur de référence (FCFA)', type: TypeChamp.nombre, aide: 'Vide : la grille reste non calculable.'),
    ChampDef(
        nom: 'uniteReference',
        libelle: 'Nature de la valeur de référence',
        type: TypeChamp.select,
        requis: true,
        col: ColChamp.plein,
        options: [for (final e in libellesUnitesReference.entries) OptionChamp(e.key, e.value)]),
    const ChampDef(nom: 'dureeEchelonMois', libelle: 'Passage d’échelon (mois)', type: TypeChamp.nombre, aide: 'Vide ou 0 : aucun passage automatique.'),
    const ChampDef(nom: 'motif', libelle: 'Motif de la version', type: TypeChamp.textarea, lignes: 2, requis: true, col: ColChamp.plein),
  ];
  final ctl = ControleurFormulaire(champs, {
    'dateEffet': iso(c.aujourdhui),
    'valeurReference': actuelle.valeurReference == null ? '' : '${actuelle.valeurReference}',
    'uniteReference': actuelle.uniteReference,
    'dureeEchelonMois': actuelle.dureeEchelonMois == null ? '' : '${actuelle.dureeEchelonMois}',
    'motif': '',
  });
  afficherModale<void>(ctx,
      titre: 'Nouvelle version de la grille',
      taille: TailleModale.md,
      corps: FormulaireSigh(controleur: ctl),
      pied: (fermer) => [
            BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
            BoutonSigh(
                key: const Key('grille:enregistrer'),
                libelle: 'Enregistrer la version',
                icone: LucideIcons.save,
                onPressed: () {
                  final v = ctl.valider();
                  if (v == null) return;
                  num? lire(Object? x) => num.tryParse('${x ?? ''}'.trim().replaceAll(',', '.'));
                  final g = GrilleSalariale(
                    dateEffet: '${v['dateEffet']}'.length >= 10 ? '${v['dateEffet']}'.substring(0, 10) : '${v['dateEffet']}',
                    categories: actuelle.categories,
                    valeurReference: voit ? lire(v['valeurReference']) : actuelle.valeurReference,
                    uniteReference: '${v['uniteReference']}',
                    dureeEchelonMois: lire(v['dureeEchelonMois'])?.toInt(),
                    aValider: true,
                    source: actuelle.source,
                  );
                  final refus = service.enregistrerVersionGrille(peut: droitsRemuneration(c).reglerGrille, grille: g, motif: '${v['motif'] ?? ''}', auteur: auteurSession(c));
                  if (refus.isNotEmpty) {
                    toastRefusRh(ctx, refus.first);
                    return;
                  }
                  fermer();
                  if (service.deposer != null) return toastDeposeRh(ctx);
                  ToastsSigh.afficher(ctx, 'Version de la grille enregistrée.', type: TypeToast.succes);
                }),
          ]);
}
