import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../donnees/magasin.dart';
import '../../donnees/planning_rh_poste.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../../shell/gestes_ecran.dart';
import 'rhb_circuit.dart' show rhbPlanningPoste, rhbToastRefus, rhbToastSuite;

/// PLANNING PERSONNALISÉ (AW, Direction, 23/11/2026) : la carte « Planning personnalisé » de l'onglet « Planning individuel » de la fiche du personnel — le modèle de l'agent
/// (une semaine ou un mois type, versions DATÉES), sa définition et son APPLICATION à une période.
///
/// Aucune règle ici : le contrôle est `validerPlanningPersoRh` et `apercuApplicationPersoRh` (domaine), l'écriture est `PlanningRhPoste` (vacations VALIDÉES par celui qui applique, jour
/// occupé ou refusé jamais écrasé, période de 366 jours au plus). Les droits viennent des GESTES RÉSERVÉS et du périmètre d'équipe : une commande interdite est ABSENTE.

/// Peut-on régler le planning personnalisé de [agent] ? (geste « régler le planning personnalisé » ET périmètre d'équipe.) Rend `(droit, refus)` : le refus nommé du périmètre, s'il y en a un.
({bool definir, bool appliquer, RefusRh? perimetre}) droitsPlanningPerso(ContexteEcran c, PlanningRhPoste p, Fiche agent) {
  final peri = p.perimetreEquipe(agent);
  return (
    definir: gestePeutEcran(c, gesteRhPlanningPersonnalise) && peri == null,
    appliquer: gestePeutEcran(c, gesteRhEncadrer) && peri == null,
    perimetre: peri,
  );
}

class CartePlanningPersonnalise extends StatelessWidget {
  const CartePlanningPersonnalise({super.key, required this.agent, required this.c, required this.ctx});
  final Fiche agent;
  final ContexteEcran c;

  /// Le contexte de l'écran (celui qui peut ouvrir une modale de saisie).
  final BuildContext ctx;

  @override
  Widget build(BuildContext context) {
    final p = rhbPlanningPoste(c);
    final d = droitsPlanningPerso(c, p, agent);
    final versions = [...p.versionsPlanningPerso(agent['id'])]..sort((a, b) => '${a['dateEffet']}'.compareTo('${b['dateEffet']}'));
    final aujourdhui = iso(c.aujourdhui);
    final enVigueur = planningPersoRhALaDate(versions, aujourdhui);
    final voitCommande = d.definir || d.appliquer;
    return CarteSigh(
      key: const Key('ppe:carte'),
      titre: 'Planning personnalisé',
      actions: [
        if (versions.isNotEmpty)
          BoutonSigh(
              libelle: 'Versions (${versions.length})',
              icone: LucideIcons.history,
              taille: TailleBouton.sm,
              variante: VarianteBouton.secondaire,
              onPressed: () => _historique(ctx, versions)),
        if (d.definir) ...[
          BoutonSigh(
              key: const Key('ppe:definir:hebdomadaire'),
              libelle: 'Modèle de la semaine',
              icone: LucideIcons.calendarRange,
              taille: TailleBouton.sm,
              onPressed: () => ouvrirDefinitionModele(ctx, c, p, agent, 'hebdomadaire')),
          BoutonSigh(
              key: const Key('ppe:definir:mensuel'),
              libelle: 'Modèle du mois',
              icone: LucideIcons.calendarDays,
              taille: TailleBouton.sm,
              variante: VarianteBouton.secondaire,
              onPressed: () => ouvrirDefinitionModele(ctx, c, p, agent, 'mensuel')),
        ],
        if (d.appliquer && versions.isNotEmpty)
          BoutonSigh(
              key: const Key('ppe:appliquer'),
              libelle: 'Appliquer à une période',
              icone: LucideIcons.calendarCheck,
              taille: TailleBouton.sm,
              variante: VarianteBouton.secondaire,
              onPressed: () => ouvrirApplicationModele(ctx, c, p, agent)),
      ],
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (d.perimetre != null)
          NoteSigh(d.perimetre!.motif, key: const Key('ppe:perimetre'), ton: TonSigh.attention, icone: LucideIcons.lock)
        else if (versions.isEmpty)
          const VideSigh('Aucun planning personnalisé.', indice: 'Le planning de l’agent suit son régime ; un modèle (semaine ou mois type) peut lui être défini.', icone: LucideIcons.calendarRange)
        else
          DescListeSigh([
            ('Modèle en vigueur', enVigueur == null ? 'Aucun à ce jour (le premier prend effet le ${dateFR(DateTime.parse('${versions.first['dateEffet']}'))})' : _resume(enVigueur)),
            ('Version', enVigueur == null ? '—' : 'n° ${enVigueur['version']} à compter du ${dateFR(DateTime.parse('${enVigueur['dateEffet']}'))}'),
            ('Motif', enVigueur == null ? '—' : '${enVigueur['motif'] ?? ''}'),
          ]),
        if (!voitCommande && d.perimetre == null) ...[
          const SizedBox(height: 8),
          const NoteSigh('Régler le planning personnalisé demande le droit « Régler le planning personnalisé d’un agent » ; l’appliquer, celui d’encadrer le planning.',
              icone: LucideIcons.lock),
        ],
        const SizedBox(height: 8),
        const NoteSigh(
            'Un modèle prend effet aujourd’hui ou à venir, jamais rétroactivement. L’application écrit des vacations VALIDÉES par celui qui l’applique ; un jour déjà occupé, ou refusé par la grille '
            '(repos, jours du régime), n’est jamais écrasé : il est dit et nommé, sans bloquer les autres jours. Au plus 366 jours à la fois.'),
      ]),
    );
  }

  static String _resume(Fiche v) {
    final per = periodicitePersoRh(v['periodicite']);
    final jours = [
      for (final j in (v['jours'] as List? ?? const []))
        '${per?.id == 'hebdomadaire' ? joursSemaineRh[((j as Map)['jour'] as num).toInt() - 1].libelle : 'le ${(j as Map)['jour']}'} : ${rhbTypePlanningLabel((j)['type'])}'
    ];
    return '${per?.libelle ?? '—'} — ${jours.join(' ; ')}';
  }

  void _historique(BuildContext ctx, List<Fiche> versions) {
    afficherModale<void>(ctx,
        titre: 'Versions du planning personnalisé',
        sousTitre: '${agent['nomComplet']} — une version est datée et ne se réécrit pas.',
        taille: TailleModale.lg,
        corps: MiniTableauSigh(colonnes: [
          ColonneMini('N°', (x) => '${x['version']}'),
          ColonneMini('Effet', (x) => dateFR(DateTime.parse('${x['dateEffet']}'))),
          ColonneMini('Modèle', (x) => _resume(x['f'] as Fiche)),
          ColonneMini('Motif', (x) => '${x['motif'] ?? ''}'),
          ColonneMini('Posée par', (x) => '${x['creePar'] ?? '—'}'),
        ], lignes: [
          for (final v in versions) {...v, 'f': v}
        ]),
        pied: (fermer) => [BoutonSigh(libelle: 'Fermer', variante: VarianteBouton.secondaire, onPressed: fermer)]);
  }
}

/// La SAISIE d'une version du modèle : une semaine type (un type de vacation par jour de la semaine) ou un mois type (un par jour du mois). Un jour laissé vide est libre.
void ouvrirDefinitionModele(BuildContext ctx, ContexteEcran c, PlanningRhPoste p, Fiche agent, String periodicite) {
  final per = periodicitePersoRh(periodicite)!;
  final aujourdhui = iso(c.aujourdhui);
  // Les types que le régime de l'agent permet AUJOURD'HUI : le domaine refuse en le disant ceux que le régime à la date d'effet ne permet pas.
  final permis = p.typesAutorises(agent, aujourdhui);
  final options = [
    const OptionChamp('', 'Jour libre'),
    for (final t in rhbTypesPlanning)
      if (permis.contains(t.id)) OptionChamp(t.id, t.label),
  ];
  final champs = <ChampDef>[
    const ChampDef(nom: 'dateEffet', libelle: 'Date d’effet', type: TypeChamp.date, requis: true),
    ChampDef.section(periodicite == 'hebdomadaire' ? 'La semaine type (lue en boucle : le dimanche précède le lundi)' : 'Le mois type (le 31 ne reboucle pas sur le 1er)'),
    for (var n = 1; n <= per.jours; n++)
      ChampDef(
          nom: 'j$n',
          libelle: periodicite == 'hebdomadaire' ? joursSemaineRh[n - 1].libelle : 'Le $n',
          type: TypeChamp.select,
          col: periodicite == 'hebdomadaire' ? ColChamp.demi : ColChamp.tiers,
          options: options),
    const ChampDef(nom: 'motif', libelle: 'Motif', type: TypeChamp.textarea, lignes: 2, requis: true, col: ColChamp.plein),
  ];
  final ctl = ControleurFormulaire(champs, {
    'dateEffet': aujourdhui,
    for (var n = 1; n <= per.jours; n++) 'j$n': '',
  });
  afficherModale<void>(ctx,
      titre: periodicite == 'hebdomadaire' ? 'Modèle de la semaine' : 'Modèle du mois',
      sousTitre: '${agent['nomComplet']} — une version datée : elle ne se réécrit pas.',
      taille: TailleModale.lg,
      corps: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        const NoteSigh('Seuls les types que le régime de l’agent permet sont offerts. Deux gardes ne se suivent pas sans le repos du régime.'),
        const SizedBox(height: 12),
        FormulaireSigh(controleur: ctl),
      ]),
      pied: (fermer) => [
            BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
            BoutonSigh(
                key: const Key('ppe:enregistrer-modele'),
                libelle: 'Enregistrer la version',
                icone: LucideIcons.save,
                onPressed: () {
                  final v = ctl.valider();
                  if (v == null) return;
                  final r = p.definirPlanningPerso(
                    employeId: agent['id'],
                    periodicite: periodicite,
                    dateEffet: v['dateEffet'] as String?,
                    motif: v['motif'] as String?,
                    jours: [
                      for (var n = 1; n <= per.jours; n++)
                        if ('${v['j$n'] ?? ''}'.isNotEmpty) {'jour': n, 'type': v['j$n']}
                    ],
                  );
                  if (r['ok'] != true) {
                    rhbToastRefus(ctx, r);
                    return;
                  }
                  fermer();
                  ToastsSigh.afficher(ctx, 'Planning personnalisé enregistré.',
                      type: TypeToast.succes, detail: 'Version ${r['version']} à compter du ${dateFR(DateTime.parse('${v['dateEffet']}'))}');
                }),
          ]);
}

String _libelleEtat(String etat) => switch (etat) {
      'a_poser' => 'À poser',
      'occupe' => 'Déjà occupé : conservé',
      'refuse' => 'Refusé par la grille',
      'libre' => 'Jour libre',
      'sans_modele' => 'Avant le modèle',
      _ => etat,
    };

/// L'APPLICATION du modèle à une période : l'aperçu d'abord (aucune écriture), puis l'écriture des seuls jours à poser, et le bilan DIT ce qui n'a pas été posé.
void ouvrirApplicationModele(BuildContext ctx, ContexteEcran c, PlanningRhPoste p, Fiche agent) {
  final champs = <ChampDef>[
    const ChampDef(nom: 'du', libelle: 'Du', type: TypeChamp.date, requis: true, col: ColChamp.demi),
    const ChampDef(nom: 'au', libelle: 'Au', type: TypeChamp.date, requis: true, col: ColChamp.demi),
  ];
  final ctl = ControleurFormulaire(champs, {'du': iso(c.aujourdhui), 'au': iso(DateTime(c.aujourdhui.year, c.aujourdhui.month + 1, 0))});
  final lignes = ValueNotifier<List<LigneApplicationRh>?>(null);
  final applique = ValueNotifier<bool>(false);
  afficherModale<void>(ctx,
      titre: 'Appliquer le planning personnalisé',
      sousTitre: '${agent['nomComplet']} — au plus $periodeMaxJoursRh jours ; les vacations sont validées par vous.',
      taille: TailleModale.lg,
      corps: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        FormulaireSigh(controleur: ctl),
        const SizedBox(height: 12),
        ValueListenableBuilder<List<LigneApplicationRh>?>(
            valueListenable: lignes,
            builder: (context, l, _) {
              if (l == null) return const NoteSigh('« Aperçu » montre jour par jour ce qui serait posé, sans rien écrire.');
              final utiles = [for (final x in l) if (x.etat == 'a_poser' || x.etat == 'occupe' || x.etat == 'refuse') x];
              if (utiles.isEmpty) return const VideSigh('Aucun jour du modèle dans cette période.', icone: LucideIcons.calendarX);
              return MiniTableauSigh(key: const Key('ppe:apercu'), colonnes: [
                ColonneMini('Jour', (x) => dateJour(DateTime.parse('${x['date']}'))),
                ColonneMini('Type', (x) => rhbTypePlanningLabel(x['type'])),
                ColonneMini('État', (x) => _libelleEtat('${x['etat']}'), rendu: (x) {
                  final e = '${x['etat']}';
                  return BadgeSigh(_libelleEtat(e), ton: e == 'a_poser' ? TonSigh.succes : (e == 'occupe' ? TonSigh.attention : TonSigh.danger));
                }),
                ColonneMini('Motif', (x) => '${x['motif'] ?? ''}'),
              ], lignes: [
                for (final x in utiles) {'date': x.date, 'type': x.type, 'etat': x.etat, 'motif': x.motif ?? ''}
              ]);
            }),
      ]),
      pied: (fermer) => [
            BoutonSigh(libelle: 'Fermer', variante: VarianteBouton.secondaire, onPressed: fermer),
            BoutonSigh(
                key: const Key('ppe:apercu-bouton'),
                libelle: 'Aperçu',
                icone: LucideIcons.eye,
                variante: VarianteBouton.secondaire,
                onPressed: () {
                  final v = ctl.valider();
                  if (v == null) return;
                  final a = p.apercuPlanningPerso(employeId: agent['id'], du: v['du'] as String?, au: v['au'] as String?);
                  if (a.refus != null) {
                    rhbToastRefus(ctx, a.refus!.toJson());
                    return;
                  }
                  lignes.value = a.lignes;
                  applique.value = false;
                }),
            BoutonSigh(
                key: const Key('ppe:appliquer-bouton'),
                libelle: 'Appliquer',
                icone: LucideIcons.calendarCheck,
                onPressed: () {
                  final v = ctl.valider();
                  if (v == null) return;
                  final r = p.appliquerPlanningPerso(employeId: agent['id'], du: v['du'] as String?, au: v['au'] as String?);
                  if (r['ok'] != true) {
                    rhbToastRefus(ctx, r);
                    return;
                  }
                  fermer();
                  final occ = (r['occupes'] as List).length, ref = (r['refuses'] as List).length;
                  final dits = [
                    for (final x in [...(r['occupes'] as List), ...(r['refuses'] as List)]) '${dateFR(DateTime.parse('${(x as Map)['date']}'))} (${x['code']})'
                  ];
                  rhbToastSuite(ctx, r, '${r['posees']} vacation(s) validée(s).',
                      detail: occ + ref == 0 ? null : 'Non posés, jamais écrasés : ${dits.join(', ')}.',
                      annuler: r['annuler'] as VoidCallback?);
                }),
          ]);
}
