import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import '../../impression/piece.dart';

import '../../core/jetons_shell.dart';
import '../../donnees/magasin.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../../shell/gestes_ecran.dart';
import '../m4/mat_commun.dart';

/// Briques communes aux écrans RH du premier lot (M10) : mise en page seulement — les règles chiffrées vivent dans
/// `packages/domaine/lib/src/rh/rha_regles.dart`.

/// LA RÉMUNÉRATION D'UN AGENT (décision de la Direction du 17/11/2026, point 1) : salaire, numéro CNSS, primes, retenues d'évaluation, couvertures et honoraires de régime ne se lisent
/// qu'avec le droit d'ÉCRIRE l'écran ou de VOIR l'écran des primes (`m10-primes`). Le critère est la MATRICE, jamais un nom de rôle : le Surveillant ouvre la fiche du personnel en
/// lecture seule (surcharge d'écran de sa fiche) sans que rien de ce qui se paie ni de ce qui se soigne ne s'affiche. Hors coque (matrice non branchée), rien n'est masqué.
///
/// MODULE RH, lot 4 (réponses de la Direction du 24/11/2026 : « UN SEUL droit de consultation, réglable ») : le critère est désormais le geste réservé `rh_consulter_remuneration` (DAF et
/// Direction d'origine, la fiche de rôle accorde ou retire), et lui seul. Écrire l'écran ne donne plus la lecture du salaire (défaut corrigé : le salaire du contrat s'affichait sans contrôle).
bool voitRemunerationAgent(ContexteEcran c) => c.donnees == null || gestePeutEcran(c, gesteRhConsulterRemuneration);

/// LA PORTÉE DE LA SESSION SUR LE PERSONNEL (BF 1 à 7, Direction, 23/11/2026), tirée des DROITS, jamais d'un nom de rôle : « complète » quand la session lit tout le personnel, rémunération
/// comprise (administrateur, DAF, Direction : aucun périmètre d'équipe) ; « équipe » quand elle détient le geste « ouvrir la fiche du personnel de son équipe » sans lire tout ; « aucune »
/// sinon (un droit de planning sans l'un ni l'autre est refusé `FICHE_EQUIPE_RESERVEE`). Hors coque (matrice non branchée) : complète, rien n'est limité.
PorteePersonnel porteePersonnelDe(ContexteEcran c) {
  final mat = c.donnees?.matrice;
  if (mat == null) return PorteePersonnel.complete;
  final lecture = mat.peutVoir(c.role, 'm10-personnel') && (mat.peutEditer(c.role, 'm10-personnel') || mat.peutVoir(c.role, 'm10-primes'));
  return porteePersonnelRh(lectureComplete: lecture, geste: gestePeutEcran(c, gesteFicheEquipePersonnel));
}

/// Ce qui remplace une valeur masquée : il le DIT (un champ vide se lirait comme une donnée absente).
const String remunerationReservee = 'Information restreinte';

/// La mention d'une rubrique masquée de la fiche d'un agent.
class MentionRemunerationReservee extends StatelessWidget {
  const MentionRemunerationReservee({super.key});

  @override
  Widget build(BuildContext context) => const Padding(
      padding: EdgeInsets.only(top: 16),
      child: Row(mainAxisSize: MainAxisSize.min, key: Key('rha:remuneration-reservee'), children: [
        Icon(LucideIcons.lock, size: 13, color: JetonsShell.slate400),
        SizedBox(width: 6),
        Flexible(child: Text(remunerationReservee, style: TextStyle(color: JetonsShell.slate500, fontSize: 12, height: 16 / 12, fontStyle: FontStyle.italic))),
      ]));
}

const Signature rhaSignDa = Signature('La Direction', qualite: PaiQualite.daf);

/// Un indicateur du domaine devient une carte (`U.kpiGrid`) ; les icônes viennent de la déclaration de l'écran, dans l'ordre des indicateurs.
List<KpiSigh> rhaKpisW(List<RhaKpi> kpis, List<IconData> icones) => [
      for (final (i, k) in kpis.indexed)
        KpiSigh(libelle: k.libelle, valeur: k.valeur, indice: k.indice, icone: icones[i], ton: matTon(k.ton)),
    ];

/// Les agents ACTIFS, triés par nom complet (`C.sortBy(personnel(), 'nomComplet')`).
List<Fiche> rhaAgents(Magasin m) => trierPar(m.collection('personnel').actives, (e) => e['nomComplet']);

/// LE FILTRE PARTAGÉ DES LISTES DE SAISIE (Direction, 06/12/2026) : un agent SORTI (départ clôturé, date de sortie passée) n'est plus proposé ; son dossier reste consultable
/// (RG-14). La règle est au domaine (`rh2AgentsProposables`) ; [date] : le jour de la saisie (l'horloge du magasin à défaut).
List<Fiche> rhaAgentsProposables(Magasin m, {DateTime? date}) =>
    trierPar(rh2AgentsProposables(m.collection('personnel').actives, date: rh2Jour(date ?? m.horloge())), (e) => e['nomComplet']);

/// `optionsEmployes()` : « matricule — nom (poste) », agents SORTIS exclus (filtre partagé).
List<OptionChamp> rhaOptionsEmployes(Magasin m) => [
      for (final e in rhaAgentsProposables(m)) OptionChamp('${e['id']}', '${e['matricule']} — ${e['nomComplet']} (${e['poste']})'),
    ];

List<OptionChamp> rhaOptionsFonctions({Iterable<Object?> existantes = const []}) => [for (final e in FonctionsClinique.avecValeurs(existantes)) OptionChamp(e.key, e.value)];

List<OptionChamp> rhaOptions(Iterable<String> l) => [for (final x in l) OptionChamp(x)];

Fiche? rhaAgentPar(Magasin m, Object? id) {
  for (final e in m.collection('personnel').actives) {
    if (e['id'] == id) return e;
  }
  return null;
}

/// Deux cartes côte à côte au-delà de 1024 px (`K.charts`), trois au-delà de 1024 px quand la maquette en met trois (`lg:grid-cols-3`).
Widget rhaCartes(List<Widget> cartes, {int colonnes = 2}) => LayoutBuilder(builder: (_, k) {
      final n = k.maxWidth >= 1024 ? colonnes : 1;
      final l = (k.maxWidth - 16 * (n - 1)) / n;
      return Wrap(spacing: 16, runSpacing: 16, children: [for (final c in cartes) SizedBox(width: l, child: c)]);
    });

/// `K.ranking` : barres horizontales, libellé et valeur en chiffres groupés ; `rouge` colore la barre (prestataire sans facture normalisée).
class RhaClassement extends StatelessWidget {
  const RhaClassement(this.lignes, {super.key, this.vide = 'Aucune donnée.', this.argent = false});
  final List<({String libelle, num valeur, bool rouge})> lignes;
  final String vide;

  /// Valeurs en FCFA (`format: C.money(v, false)`) plutôt qu'en nombres entiers.
  final bool argent;

  @override
  Widget build(BuildContext context) {
    if (lignes.isEmpty) return VideSigh(vide);
    final max = lignes.fold<num>(0, (a, l) => l.valeur > a ? l.valeur : a);
    return Column(children: [
      for (final l in lignes)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(
                  child: Text(l.libelle,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: JetonsShell.slate700, fontSize: 14, height: 20 / 14))),
              Text(argent ? money(l.valeur, avecDevise: false) : nombre(l.valeur),
                  style: const TextStyle(
                      color: JetonsShell.slate700, fontSize: 14, height: 20 / 14, fontWeight: FontWeight.w600, fontFeatures: [FontFeature.tabularFigures()])),
            ]),
            const SizedBox(height: 4),
            ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                    value: max == 0 ? 0 : (l.valeur / max).toDouble(),
                    minHeight: 8,
                    backgroundColor: JetonsShell.slate100,
                    valueColor: AlwaysStoppedAnimation(l.rouge ? JetonsShell.danger600 : JetonsShell.navy600))),
          ]),
        ),
    ]);
  }
}

Widget rhaTexteMuet(String t) => Text(t, style: const TextStyle(color: JetonsShell.slate400, fontSize: 12, height: 16 / 12));

/// Les nombres saisis arrivent en texte : « 150000 » → 150000 ; vide → 0.
num rhaNombreSaisi(Object? v) => rhaNum(v);

/// Un état A4 « Rubrique / valeur » à deux colonnes.
BlocPiece rhaBlocRubriques(List<(String, String)> l, {String col2 = 'Information', bool droiteValeur = false}) => BlocTableau(TableauEtat(colonnes: [
      ColonneEtat(libelle: 'Rubrique', valeur: (x) => x['k']),
      ColonneEtat(libelle: col2, valeur: (x) => x['v'], droite: droiteValeur),
    ], lignes: [
      for (final x in l) {'k': x.$1, 'v': x.$2}
    ]));

/// Le badge d'un code (`U.statut`) : libellé et ton du référentiel de la maquette.
Widget rhaBadgeStatut(Object? code) {
  final s = rhaStatutBadge(code);
  return BadgeSigh(s.$1, ton: matTon(s.$2));
}
