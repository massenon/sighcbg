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
            if (d.reglerGrille)
              Align(
                  alignment: Alignment.centerRight,
                  child: BoutonSigh(
                      key: const Key('grille:nouvelle'),
                      libelle: 'Nouvelle version',
                      icone: LucideIcons.filePlus,
                      taille: TailleBouton.sm,
                      onPressed: () => ouvrirNouvelleVersionGrille(context, c))),
            OngletsSigh(onglets: [
              OngletDef(
                  id: 'feuille',
                  libelle: 'Feuille de calcul',
                  compte: feuille.length,
                  construire: (_) => Padding(
                      padding: const EdgeInsets.only(top: 16),
                      child: MiniTableauSigh(key: const Key('grille:feuille'), colonnes: [
                        ColonneMini('Catégorie', (r) => '${r['categorie']}'),
                        ColonneMini('Intitulé', (r) => '${r['libelle']}'),
                        ColonneMini('Échelon', (r) => '${r['echelon']}', droite: true),
                        ColonneMini('Coefficient', (r) => '${r['coefficient']}', droite: true),
                        ColonneMini('Calcul', (r) => '${r['formule']}'),
                        ColonneMini('Salaire de base', (r) => '${r['montant']}', droite: true),
                      ], lignes: [
                        for (final x in feuille)
                          {
                            'categorie': x['categorie'],
                            'libelle': x['libelleCategorie'],
                            'echelon': x['echelon'],
                            'coefficient': nombre(x['coefficient'], 2),
                            'formule': x['formule'],
                            'montant': !voit ? montantMasque : (x['calculable'] == true ? money(x['montant']) : 'Non calculable'),
                          }
                      ]))),
              OngletDef(
                  id: 'versions',
                  libelle: 'Versions datées',
                  compte: versions.length,
                  construire: (_) => Padding(
                      padding: const EdgeInsets.only(top: 16),
                      child: versions.isEmpty
                          ? const VideSigh('Aucune version enregistrée : la structure affichée est la proposition à valider.', key: Key('grille:sans-version'), icone: LucideIcons.history)
                          : MiniTableauSigh(key: const Key('grille:versions'), colonnes: [
                              ColonneMini('Date d’effet', (r) => '${r['effet']}'),
                              ColonneMini('Valeur de référence', (r) => '${r['valeur']}', droite: true),
                              ColonneMini('Passage', (r) => '${r['passage']}'),
                              ColonneMini('Motif', (r) => '${r['motif']}'),
                              ColonneMini('Auteur', (r) => '${r['auteur']}'),
                            ], lignes: [
                              for (final v in versions)
                                {
                                  'effet': _dateFr('${v['dateEffet'] ?? ''}'),
                                  'valeur': !voit ? montantMasque : (v['valeurReference'] is num ? money(v['valeurReference']) : 'Non saisie'),
                                  'passage': v['dureeEchelonMois'] is num && (v['dureeEchelonMois'] as num) > 0 ? '${v['dureeEchelonMois']} mois' : 'Aucun',
                                  'motif': '${v['motif'] ?? v['source'] ?? '—'}',
                                  'auteur': '${v['auteur'] ?? '—'}',
                                }
                            ]))),
            ]),
          ]);
        });
  }
}

String _dateFr(String? iso) {
  final d = DateTime.tryParse('${iso ?? ''}');
  return d == null ? '—' : dateFR(d);
}

/// « Nouvelle version » : date d'effet, valeur de référence (si la session lit les montants), unité, durée de passage d'échelon, motif. La structure (catégories, échelons, coefficients) est
/// reprise de la version en vigueur ; elle se remplace par l'import du classeur.
void ouvrirNouvelleVersionGrille(BuildContext ctx, ContexteEcran c) {
  final service = RemunerationsPoste(c.magasin);
  final actuelle = service.grilleALaDate(c.aujourdhui).grille;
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
                    aValider: actuelle.aValider,
                    source: actuelle.source,
                  );
                  final refus = service.enregistrerVersionGrille(peut: droitsRemuneration(c).reglerGrille, grille: g, motif: '${v['motif'] ?? ''}', auteur: auteurSession(c));
                  if (refus.isNotEmpty) {
                    toastRefusRh(ctx, refus.first);
                    return;
                  }
                  fermer();
                  ToastsSigh.afficher(ctx, 'Version de la grille enregistrée.', type: TypeToast.succes);
                }),
          ]);
}
