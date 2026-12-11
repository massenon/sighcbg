import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../core/service_installation.dart';
import '../../donnees/magasin.dart' show Fiche;
import '../../donnees/remunerations_poste.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../../shell/gestes_ecran.dart';
import '../../sync/service_validations_deposees.dart';
import 'rha_grille_salariale.dart' show commandesVersionGrille;

/// MODULE RH, lot 4 (Direction, 24/11/2026) : la RÉMUNÉRATION d'un agent (onglet de la fiche du personnel), les PROPOSITIONS À VALIDER (`m10-remunerations-a-valider`) et la modale
/// « Proposer une augmentation ». Aucune règle ici : le domaine contrôle (`remuneration.dart`), le magasin garde (une ligne ne se réécrit jamais, jamais validée par son auteur),
/// `RemunerationsPoste` écrit et prévient à la cloche.
///
/// CONFIDENTIALITÉ : un montant ne s'affiche JAMAIS sans le geste `rh_consulter_remuneration` ; la case dit « Masqué » (jamais zéro) et la ligne de données ne porte pas le montant (l'export
/// du tableau ne le contient pas non plus). Une commande sans son geste est ABSENTE ; « Valider » et « Refuser » sont absents pour l'auteur de la proposition. La validation en masse n'existe
/// pas : chaque augmentation se décide une à une.

/// Ce qui remplace un montant masqué.
const String montantMasque = 'Masqué';

/// La session lit-elle les MONTANTS de rémunération ? Le seul droit est le geste `rh_consulter_remuneration` (réponses de la Direction du 24/11/2026 : un seul droit, réglable). Hors coque
/// (matrice non branchée, écran monté seul), rien n'est masqué.
bool voitMontantsRemuneration(ContexteEcran c) => c.donnees == null || gestePeutEcran(c, gesteRhConsulterRemuneration);

/// Les droits de la session sur la rémunération (gestes réservés, jamais un nom de rôle). Proposer exige aussi de lire les montants (on ne propose pas un montant que l'on ne voit pas).
({bool consulter, bool proposer, bool valider, bool reglerGrille}) droitsRemuneration(ContexteEcran c) {
  final consulter = voitMontantsRemuneration(c);
  return (
    consulter: consulter,
    proposer: consulter && gestePeutEcran(c, gesteRhProposerRemuneration),
    valider: gestePeutEcran(c, gesteRhValiderRemuneration),
    reglerGrille: gestePeutEcran(c, gesteRhReglerGrille),
  );
}

String auteurSession(ContexteEcran c) => acteur(c).nom.isEmpty ? 'Utilisateur non identifié' : acteur(c).nom;

bool _memePersonne(String a, String b) => a.trim().toLowerCase() == b.trim().toLowerCase();

String _dateFr(String? iso) {
  final d = DateTime.tryParse('${iso ?? ''}');
  return d == null ? '—' : dateFR(d);
}

String _montant(num? v, bool voit) => !voit ? montantMasque : (v == null ? '—' : money(v, avecDevise: false));

String _taux(num? t, bool voit) => !voit ? montantMasque : (t == null ? 'Non calculable' : pourcent(t, 2));

TonSigh _tonStatut(String s) => switch (s) {
      statutRemValidee => TonSigh.succes,
      statutRemProposee => TonSigh.attention,
      statutRemRefusee => TonSigh.danger,
      _ => TonSigh.neutre,
    };

String libelleMotifRemuneration(LigneRemuneration l) {
  final m = libellesMotifsRemuneration[l.motif] ?? (l.motif == motifRemReprise ? 'Reprise du dossier' : l.motif);
  return l.precision == null || l.precision!.isEmpty ? m : '$m : ${l.precision}';
}

/// Le service des rémunérations de l'écran (module RH, lot 6) : sur un poste FILEUL rattaché, les gestes sont DÉPOSÉS à la mère (elle seule écrit lignes et grille, après avoir relu le droit
/// paie et le geste de l'auteur) ; ailleurs, écrits ici.
RemunerationsPoste remunerationsDe(ContexteEcran c) => RemunerationsPoste(c.magasin,
    deposer: ServiceInstallation.de(c.magasin).rattache ? ServiceValidationsDeposees.de(c.magasin).deposeurRemuneration(role: c.role, acteur: auteurSession(c)) : null);

/// Le message d'un geste DÉPOSÉ à la mère : il n'est pas encore appliqué ; jamais « validé » avant la confirmation.
void toastDeposeRh(BuildContext ctx) => ToastsSigh.afficher(ctx, 'Transmis à la mère, en attente.', type: TypeToast.info,
    detail: 'Ce poste est rattaché : la mère applique le geste après avoir relu vos droits. Le résultat vous est notifié.');

void toastRefusRh(BuildContext ctx, RefusRh r) => ToastsSigh.afficher(ctx, 'Geste refusé.', type: TypeToast.erreur, detail: '${r.code} : ${r.motif} ${r.geste}');

/// Les trois façons de calculer le nouveau montant (code lu par la logique de la modale → libellé).
const Map<String, String> codesCalculMontant = {
  'montant': 'Saisir le nouveau montant',
  'pourcentage': 'Appliquer un pourcentage',
  'grille': 'Catégorie et échelon de la grille',
};

/// Les motifs proposés à la saisie (l'embauche et la reprise sont posées par le contrat et la migration).
const List<String> motifsProposables = [motifRemAnciennete, motifRemPromotion, motifRemMerite, motifRemConvention, motifRemIndexation, motifRemAutre];

/// « Proposer une augmentation » : nouveau montant, OU pourcentage, OU catégorie et échelon de la grille (le calcul est affiché), date d'effet, motif, pièce. Les refus du domaine sont nommés.
void ouvrirProposerAugmentation(BuildContext ctx, ContexteEcran c, String agentId) {
  final m = c.magasin;
  final service = remunerationsDe(c);
  final grille = service.grilleALaDate(c.aujourdhui).grille;
  final agent = m.collection('personnel').parId(agentId);
  final champs = <ChampDef>[
    ChampDef(nom: 'mode', libelle: 'Calcul du nouveau montant', type: TypeChamp.select, requis: true, col: ColChamp.plein, options: [
      for (final e in codesCalculMontant.entries) OptionChamp(e.key, e.value),
    ]),
    ChampDef(nom: 'montant', libelle: 'Nouveau salaire de base (FCFA)', type: TypeChamp.nombre, condition: (controle: 'mode', quand: const ['montant']), requisSi: (v) => v['mode'] == 'montant'),
    ChampDef(nom: 'pourcentage', libelle: 'Pourcentage d’évolution (%)', type: TypeChamp.nombre, condition: (controle: 'mode', quand: const ['pourcentage']), requisSi: (v) => v['mode'] == 'pourcentage'),
    ChampDef(
        nom: 'categorie',
        libelle: 'Catégorie',
        type: TypeChamp.select,
        sansPreselection: true,
        options: [for (final k in grille.categories) OptionChamp(k.code, '${k.code} — ${k.libelle}')],
        condition: (controle: 'mode', quand: const ['grille']),
        requisSi: (v) => v['mode'] == 'grille'),
    ChampDef(
        nom: 'echelon',
        libelle: 'Échelon',
        type: TypeChamp.select,
        sansPreselection: true,
        options: [for (var r = 1; r <= grille.categories.fold<int>(0, (a, k) => k.echelons.length > a ? k.echelons.length : a); r++) OptionChamp('$r')],
        condition: (controle: 'mode', quand: const ['grille']),
        requisSi: (v) => v['mode'] == 'grille'),
    const ChampDef(nom: 'dateEffet', libelle: 'Date d’effet', type: TypeChamp.date, requis: true),
    ChampDef(
        nom: 'motif',
        libelle: 'Motif',
        type: TypeChamp.select,
        requis: true,
        sansPreselection: true,
        options: [for (final x in motifsProposables) OptionChamp(x, libellesMotifsRemuneration[x]!)]),
    ChampDef(nom: 'precision', libelle: 'Précision du motif', type: TypeChamp.textarea, lignes: 2, col: ColChamp.plein, requisSi: (v) => v['motif'] == motifRemAutre),
    const ChampDef(nom: 'piece', libelle: 'Pièce ou décision', col: ColChamp.plein),
  ];
  final ctl = ControleurFormulaire(champs, {'mode': 'montant', 'dateEffet': iso(c.aujourdhui)});

  ({num? ancien, String source}) ancien(String dateEffet) {
    final l = ligneEnVigueur(lignesRemunerationDuMagasin(m), agentId, dateEffet);
    if (l != null) return (ancien: l.nouveauMontant, source: 'ligne validée du ${_dateFr(l.dateEffet)}');
    final d = salaireDossier(m, agentId);
    return (ancien: d, source: d == null ? 'aucun salaire connu' : 'salaire du dossier (non validé)');
  }

  ({int? montant, String? motif}) calcul() {
    final effet = '${ctl['dateEffet'] ?? ''}';
    switch ('${ctl['mode']}') {
      case 'pourcentage':
        final p = num.tryParse('${ctl['pourcentage'] ?? ''}'.replaceAll(',', '.'));
        final r = montantDepuisPourcentage(ancien(effet).ancien, p);
        return (montant: r, motif: r == null ? 'Non calculable : ancien montant ou pourcentage absent.' : null);
      case 'grille':
        final e = int.tryParse('${ctl['echelon'] ?? ''}');
        final k = '${ctl['categorie'] ?? ''}';
        if (k.isEmpty || e == null) return (montant: null, motif: 'Choisir la catégorie et l’échelon.');
        final s = salaireDeGrille(grille, k, e);
        return (montant: s.montant, motif: s.motif);
      default:
        final v = num.tryParse('${ctl['montant'] ?? ''}'.replaceAll(',', '.'));
        return (montant: v?.round(), motif: null);
    }
  }

  afficherModale<void>(ctx,
      titre: 'Proposer une augmentation',
      sousTitre: '${agent?['nomComplet'] ?? agentId}',
      taille: TailleModale.md,
      corps: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        FormulaireSigh(controleur: ctl),
        const SizedBox(height: 12),
        ListenableBuilder(
            listenable: ctl,
            builder: (_, __) {
              final a = ancien('${ctl['dateEffet'] ?? ''}');
              final k = calcul();
              final t = k.montant == null ? null : tauxEvolution(a.ancien, k.montant!);
              return DescListeSigh(key: const Key('rem:calcul'), [
                ('Montant actuel', '${a.ancien == null ? 'Non renseigné' : money(a.ancien)} (${a.source})'),
                ('Nouveau montant', k.montant == null ? (k.motif ?? 'Non calculable') : money(k.montant)),
                ('Évolution', t == null ? 'Non calculable' : pourcent(t, 2)),
              ]);
            }),
      ]),
      pied: (fermer) => [
            BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
            BoutonSigh(
                key: const Key('rem:proposer-ok'),
                libelle: 'Proposer',
                icone: LucideIcons.send,
                onPressed: () {
                  final v = ctl.valider();
                  if (v == null) return;
                  final k = calcul();
                  final r = service.proposer(
                    peut: droitsRemuneration(c).proposer,
                    agentId: agentId,
                    nouveauMontant: k.montant,
                    motif: '${v['motif'] ?? ''}',
                    dateEffet: '${v['dateEffet'] ?? ''}',
                    auteur: auteurSession(c),
                    roleAuteur: c.role,
                    aujourdhui: c.aujourdhui,
                    precision: '${v['precision'] ?? ''}',
                    categorie: v['mode'] == 'grille' ? '${v['categorie']}' : null,
                    echelon: v['mode'] == 'grille' ? int.tryParse('${v['echelon']}') : null,
                    piece: '${v['piece'] ?? ''}',
                  );
                  if (!r.ok) {
                    toastRefusRh(ctx, r.refus!);
                    return;
                  }
                  fermer();
                  if (r.depose) return toastDeposeRh(ctx);
                  ToastsSigh.afficher(ctx, 'Augmentation proposée.', type: TypeToast.succes, detail: 'Elle entre en vigueur après validation par une autre personne habilitée.');
                }),
          ]);
}

/// « Valider » : une confirmation, puis la décision (jamais par l'auteur).
Future<void> validerLigne(BuildContext ctx, ContexteEcran c, LigneRemuneration l) async {
  final motif = await confirmerAvecMotif(ctx,
      titre: 'Valider la rémunération ?',
      message: 'La ligne entre en vigueur à sa date d’effet ; la paie la lit à partir de la période qui suit. La validation est journalisée.',
      libelleOk: 'Valider',
      motifObligatoire: false);
  if (motif == null || !ctx.mounted) return;
  final r = remunerationsDe(c).decider(peut: droitsRemuneration(c).valider, ligneId: l.id, valider: true, valideur: auteurSession(c), aujourdhui: c.aujourdhui, motif: motif);
  if (!r.ok) {
    toastRefusRh(ctx, r.refus!);
    return;
  }
  if (r.depose) return toastDeposeRh(ctx);
  ToastsSigh.afficher(ctx, 'Rémunération validée.', type: TypeToast.succes);
}

/// « Refuser » : motif obligatoire.
Future<void> refuserLigne(BuildContext ctx, ContexteEcran c, LigneRemuneration l) async {
  final motif = await confirmerAvecMotif(ctx,
      titre: 'Refuser la rémunération ?', message: 'La ligne reste dans l’historique, refusée. Le motif est communiqué à l’auteur.', libelleOk: 'Refuser', dangereux: true);
  if (motif == null || !ctx.mounted) return;
  final r = remunerationsDe(c).decider(peut: droitsRemuneration(c).valider, ligneId: l.id, valider: false, valideur: auteurSession(c), aujourdhui: c.aujourdhui, motif: motif);
  if (!r.ok) {
    toastRefusRh(ctx, r.refus!);
    return;
  }
  if (r.depose) return toastDeposeRh(ctx);
  ToastsSigh.afficher(ctx, 'Rémunération refusée.', type: TypeToast.succes);
}

/// Les commandes de décision d'une ligne PROPOSÉE : absentes sans le geste de validation, absentes pour l'auteur de la proposition.
List<Widget> commandesDecision(BuildContext ctx, ContexteEcran c, LigneRemuneration l) {
  if (l.statut != statutRemProposee || !droitsRemuneration(c).valider || _memePersonne(l.auteur, auteurSession(c))) return const [];
  return [
    BoutonIcone(key: Key('rem:valider:${l.id}'), icone: LucideIcons.check, libelle: 'Valider', onPressed: () => validerLigne(ctx, c, l)),
    BoutonIcone(key: Key('rem:refuser:${l.id}'), icone: LucideIcons.x, libelle: 'Refuser', onPressed: () => refuserLigne(ctx, c, l)),
  ];
}

/// L'onglet « Rémunération » de la fiche du personnel : la ligne en vigueur, puis l'historique (toutes les lignes, la ligne en vigueur mise en évidence).
class OngletRemunerationAgent extends StatelessWidget {
  const OngletRemunerationAgent({super.key, required this.agent, required this.c, required this.ctx});
  final Fiche agent;
  final ContexteEcran c;
  final BuildContext ctx;

  @override
  Widget build(BuildContext context) {
    final m = c.magasin;
    return ListenableBuilder(
        listenable: Listenable.merge([m.collection(colLignesRemuneration), m.collection('personnel')]),
        builder: (context, _) {
          final id = '${agent['id']}';
          final d = droitsRemuneration(c);
          final voit = d.consulter;
          final toutes = lignesRemunerationDuMagasin(m);
          final histo = historiqueRemunerationAgent(toutes, id);
          final enVigueur = ligneEnVigueur(toutes, id, iso(c.aujourdhui));
          final enAttente = histo.where((l) => l.statut == statutRemProposee).length;
          return Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              DescListeSigh(key: const Key('rem:resume'), [
                ('Salaire de base en vigueur', enVigueur == null ? (voit ? '${moneyOu(salaireDossier(m, id))} (dossier, non validé)' : montantMasque) : _montant(enVigueur.nouveauMontant, voit)),
                ('Depuis le', enVigueur == null ? '—' : _dateFr(enVigueur.dateEffet)),
                ('Propositions en attente', nombre(enAttente)),
              ]),
              const SizedBox(height: 12),
              if (d.proposer)
                Align(
                    alignment: Alignment.centerRight,
                    child: BoutonSigh(
                        key: const Key('rem:proposer'),
                        libelle: 'Proposer une augmentation',
                        icone: LucideIcons.trendingUp,
                        taille: TailleBouton.sm,
                        onPressed: () => ouvrirProposerAugmentation(ctx, c, id))),
              const SizedBox(height: 8),
              if (histo.isEmpty)
                const VideSigh('Aucune ligne de rémunération.', key: Key('rem:vide'), icone: LucideIcons.banknote)
              else
                MiniTableauSigh(key: const Key('rem:historique'), colonnes: [
                  ColonneMini('Date d’effet', (r) => '${r['effet']}'),
                  ColonneMini('Ancien montant', (r) => '${r['ancien']}', droite: true),
                  ColonneMini('Nouveau montant', (r) => '${r['nouveau']}',
                      droite: true,
                      rendu: (r) => Text('${r['nouveau']}',
                          style: TextStyle(fontSize: 14, color: JetonsShell.slate800, fontWeight: r['vigueur'] == true ? FontWeight.w700 : FontWeight.w400))),
                  ColonneMini('Taux', (r) => '${r['taux']}', droite: true),
                  ColonneMini('Motif', (r) => '${r['motif']}'),
                  ColonneMini('Proposée par', (r) => '${r['auteur']}'),
                  ColonneMini('Validateur', (r) => '${r['validateur']}'),
                  ColonneMini('Statut', (r) => '${r['statut']}',
                      rendu: (r) => Wrap(spacing: 4, children: [
                            BadgeSigh('${r['statut']}', ton: _tonStatut('${r['code']}')),
                            if (r['vigueur'] == true) const BadgeSigh('En vigueur', key: Key('rem:en-vigueur'), ton: TonSigh.navy),
                            ...commandesDecision(ctx, c, r['_l'] as LigneRemuneration),
                          ])),
                ], lignes: [
                  for (final l in histo)
                    {
                      'effet': _dateFr(l.dateEffet),
                      'ancien': _montant(l.ancienMontant, voit),
                      'nouveau': _montant(l.nouveauMontant, voit),
                      'taux': _taux(l.taux, voit),
                      'motif': l.estAnnulation ? 'Annulation : ${l.precision ?? ''}' : libelleMotifRemuneration(l),
                      'auteur': l.auteur,
                      'validateur': l.validateur ?? '—',
                      'code': statutEffectifRemuneration(l, toutes),
                      'statut': libellesStatutsRemuneration[statutEffectifRemuneration(l, toutes)] ?? l.statut,
                      'vigueur': enVigueur?.id == l.id,
                      '_l': l,
                    }
                ]),
            ]),
          );
        });
  }
}

/// `m10-remunerations-a-valider` — « Propositions à valider » : les lignes PROPOSÉES, chacune avec « Valider » et « Refuser » (motif obligatoire au refus), sous le geste de validation, jamais
/// pour leur auteur. Pas de validation en masse : chaque augmentation se décide une à une.
class EcranRemunerationsAValider extends StatelessWidget with EcranMaquette {
  const EcranRemunerationsAValider({super.key});

  @override
  String get titre => 'Propositions à valider';

  @override
  String get description => 'Les augmentations proposées, en attente de validation par une autre personne habilitée.';

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final m = c.magasin;
    return ListenableBuilder(
        listenable: Listenable.merge([m.collection(colLignesRemuneration), m.collection('personnel'), m.collection(colGrillesSalariales)]),
        builder: (context, _) {
          final voit = voitMontantsRemuneration(c);
          final lignes = lignesAValider(m);
          // Les versions PROPOSÉES de la grille salariale (25/11/2026) : décidées ici aussi, avec les mêmes commandes que l'écran de la grille.
          final grilles = [for (final v in RemunerationsPoste(m).versionsGrille()) if (grilleEstProposition(v)) v]
            ..sort((a, b) => '${a['dateEffet'] ?? ''}'.compareTo('${b['dateEffet'] ?? ''}'));
          final moi = auteurSession(c);
          final retro = lignes.where((l) => l.retroactive).length;
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            KpiGrilleSigh(kpis: [
              KpiSigh(libelle: 'En attente', valeur: nombre(lignes.length), icone: LucideIcons.hourglass, ton: TonSigh.attention),
              KpiSigh(libelle: 'Dont les miennes', valeur: nombre(lignes.where((l) => _memePersonne(l.auteur, moi)).length), icone: LucideIcons.userPen, ton: TonSigh.neutre),
              KpiSigh(libelle: 'Rétroactives', valeur: nombre(retro), icone: LucideIcons.history, ton: TonSigh.info),
              // Indicateur du 11/12/2026 (`kpi_ecrans.dart` du domaine) : les lignes VALIDÉES ce mois-ci (date de validation) ; « — » sans aucune ligne de rémunération.
              KpiSigh(
                  libelle: 'Validées ce mois',
                  valeur: kpiTexteNombre(kpiNombre(m.collection(colLignesRemuneration).toutes,
                      champDate: 'dateValidation', periode: kpiMois(c.aujourdhui), champ: 'statut', valeurs: const [statutRemValidee])),
                  icone: LucideIcons.circleCheck,
                  ton: TonSigh.succes),
            ]),
            const SizedBox(height: 16),
            TableauSigh(
              key: const Key('rem:a-valider'),
              nomExport: 'propositions-remuneration',
              messageVide: 'Aucune proposition en attente.',
              // « Voir » d'une notification (VD-17, 08/12/2026) : la notification ne nomme personne, ce filtre réduit la liste à la proposition qu'elle annonce.
              filtres: [
                FiltreTableau(
                    nom: filtrePropositionRemuneration,
                    libelle: 'Proposition',
                    options: [
                      for (final l in lignes) OptionChamp(l.id, '${m.collection('personnel').parId(l.agentId)?['nomComplet'] ?? l.agentId} — effet au ${_dateFr(l.dateEffet)}')
                    ],
                    correspond: (r, v) => r['id'] == v),
              ],
              colonnes: [
                const ColonneTableau(cle: 'agent', libelle: 'Agent'),
                const ColonneTableau(cle: 'effet', libelle: 'Date d’effet', sansCoupure: true),
                ColonneTableau(cle: 'ancien', libelle: 'Ancien montant', droite: true, texte: (r) => '${r['ancien']}'),
                ColonneTableau(cle: 'nouveau', libelle: 'Nouveau montant', droite: true, texte: (r) => '${r['nouveau']}'),
                ColonneTableau(cle: 'taux', libelle: 'Taux', droite: true, texte: (r) => '${r['taux']}'),
                const ColonneTableau(cle: 'motif', libelle: 'Motif'),
                const ColonneTableau(cle: 'auteur', libelle: 'Proposée par'),
                const ColonneTableau(cle: 'proposition', libelle: 'Proposée le', sansCoupure: true),
              ],
              lignes: [
                for (final l in lignes)
                  {
                    'id': l.id,
                    'agent': '${m.collection('personnel').parId(l.agentId)?['nomComplet'] ?? l.agentId}',
                    'effet': '${_dateFr(l.dateEffet)}${l.retroactive ? ' (rétroactive)' : ''}',
                    'ancien': _montant(l.ancienMontant, voit),
                    'nouveau': _montant(l.nouveauMontant, voit),
                    'taux': _taux(l.taux, voit),
                    'motif': libelleMotifRemuneration(l),
                    'auteur': l.auteur,
                    'proposition': _dateFr(l.dateProposition),
                    '_l': l,
                  }
              ],
              actionsLigne: (ctx, r) => commandesDecision(context, c, r['_l'] as LigneRemuneration),
            ),
            if (grilles.isNotEmpty) ...[
              const SizedBox(height: 16),
              TableauSigh(
                key: const Key('rem:grilles-a-valider'),
                titre: 'Versions de la grille salariale à valider',
                nomExport: 'grille-salariale-a-valider',
                recherche: false,
                colonnes: const [
                  ColonneTableau(cle: 'effet', libelle: 'Date d’effet', sansCoupure: true),
                  ColonneTableau(cle: 'motif', libelle: 'Motif'),
                  ColonneTableau(cle: 'auteur', libelle: 'Proposée par'),
                ],
                lignes: [
                  for (final v in grilles) {'id': '${v['id']}', 'effet': _dateFr('${v['dateEffet'] ?? ''}'), 'motif': '${v['motif'] ?? '—'}', 'auteur': '${v['auteur'] ?? '—'}', '_v': v}
                ],
                actionsLigne: (ctx, r) => commandesVersionGrille(context, c, r['_v'] as Map<String, Object?>),
              ),
            ],
          ]);
        });
  }
}
