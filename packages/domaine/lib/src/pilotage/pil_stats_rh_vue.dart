/// LA VUE DES STATISTIQUES RH (lot 5b, Direction du 24/11/2026) : ce que l'écran et l'export lisent du résultat de [statsRhCalculer], par UNE SEULE description.
///
/// Domaine pur, sans horloge ni magasin. Deux garanties tenues ICI, pour l'écran comme pour l'export (un classeur ou un PDF ne montre jamais ce que l'écran cache) :
///  - une cellule masquée (`PETIT_EFFECTIF`) s'écrit « Effectif trop faible », jamais un nombre ; une valeur non calculable s'écrit « Non calculable » et NOMME la donnée manquante, jamais zéro ;
///  - sans le droit de consulter la rémunération, tout bloc ou indicateur de montant est ABSENT (le calcul ne les produit déjà pas ; la vue les écarte aussi, par prudence).
///
/// RG-13 : la vue ne porte ni nom ni identifiant d'agent (le calcul n'en contient pas) ; rien de ce fichier ne part vers le relais ni le mobile.
library;

import '../format/format_fr.dart';
import 'pil_stats_rh.dart';

/// Les deux textes d'une cellule qui n'est pas un nombre (un seul endroit, écran, classeur et PDF).
const String statRhTexteMasque = 'Effectif trop faible';
const String statRhTexteNonCalculable = 'Non calculable';

/// Le texte d'une valeur. [unite] : `%`, `FCFA`, ou le mot de l'unité ; [avecUnite] écrit le mot (« 4,2 ans ») quand la colonne n'en porte pas l'en-tête.
/// [manque] : la donnée manquante, nommée à la suite de « Non calculable ».
String statRhTexteValeur(ValeurStatRh v, String unite, {String manque = '', bool avecUnite = false}) {
  if (v.masquee) return statRhTexteMasque;
  if (!v.calculable) return manque.isEmpty ? statRhTexteNonCalculable : '$statRhTexteNonCalculable ($manque)';
  final n = v.nombre!;
  if (unite == '%') return pourcent(n, 1);
  if (unite == 'FCFA') return money(n);
  final t = nombre(n, n % 1 == 0 ? 0 : 1);
  return avecUnite && (unite == 'ans' || unite == 'mois' || unite == 'jours') ? '$t $unite' : t;
}

/// Une tuile d'indicateur : libellé, valeur écrite (« Non calculable » ou « Effectif trop faible » quand ce n'est pas un nombre), définition (sous la valeur), la donnée
/// manquante nommée quand la valeur n'est pas calculable, et l'état de la valeur (pour le ton et l'étiquette d'accessibilité).
class TuileStatRh {
  const TuileStatRh(this.id, this.libelle, this.texte, this.definition, {this.masquee = false, this.calculable = true, this.manque = ''});
  final String id, libelle, texte, definition, manque;
  final bool masquee, calculable;
}

/// Les identifiants des indicateurs clés, dans l'ordre de l'écran ; la masse salariale du mois ne vient qu'APRÈS, et SEULEMENT avec le droit.
const List<String> statRhIndicateursCles = ['effectif', 'anciennete_moyenne', 'turnover', 'taux_occupation', 'places_vacantes'];

/// Les blocs que le profil a le droit de voir : sans le droit de rémunération, un bloc de montants est écarté.
List<BlocStatRh> statsRhBlocsVisibles(StatsRh s, {required bool droitRemuneration}) => [for (final b in s.blocs) if (droitRemuneration || !b.reserveRemuneration) b];

/// Les cinq indicateurs clés, puis (avec le droit de rémunération) la masse salariale du dernier mois de la période.
List<TuileStatRh> statsRhTuiles(StatsRh s, {required bool droitRemuneration}) {
  final t = <TuileStatRh>[];
  for (final id in statRhIndicateursCles) {
    final i = s.indicateur(id);
    if (i == null) continue;
    t.add(TuileStatRh(i.id, i.libelle, statRhTexteValeur(i.valeur, i.unite, avecUnite: true), i.definition,
        masquee: i.valeur.masquee, calculable: i.valeur.calculable, manque: i.valeur.calculable ? '' : i.manque));
  }
  if (droitRemuneration) {
    final b = s.bloc('masse_salariale');
    if (b != null) {
      final derniere = b.lignes.isEmpty ? null : b.lignes.last;
      final v = derniere == null || derniere.cellules.length < 2 ? const ValeurStatRh.nonCalculable() : derniere.cellules[1];
      final manque = b.calculable ? 'salaire des agents rémunérés' : b.manque;
      t.add(TuileStatRh('masse_salariale_mois', derniere == null ? 'Masse salariale du mois' : 'Masse salariale de ${derniere.etiquette.toLowerCase()}', statRhTexteValeur(v, 'FCFA'),
          'Somme des salaires en vigueur des agents présents le dernier jour du mois.',
          masquee: v.masquee, calculable: v.calculable, manque: v.calculable ? '' : manque));
    }
  }
  return t;
}

/// Une feuille du classeur d'export : un nom, un en-tête et des lignes de texte ou de nombre.
class FeuilleStatRh {
  const FeuilleStatRh(this.nom, this.entetes, this.lignes);
  final String nom;
  final List<String> entetes;

  /// Chaque cellule : un `num` (valeur calculée) ou un `String`.
  final List<List<Object>> lignes;
}

/// L'en-tête d'une colonne : l'unité y figure quand elle n'est pas déjà dite par le libellé (« % », « FCFA », « ans », « mois ») ; « personnes », « places » et « jours » se lisent dans le libellé.
String statRhEnteteColonne(ColonneStatRh c) => c.unite.isEmpty || c.libelle.contains(c.unite) || const {'personnes', 'places', 'jours'}.contains(c.unite) ? c.libelle : '${c.libelle} (${c.unite})';

Object _cellule(ValeurStatRh v, String unite, {String manque = ''}) => v.nombre != null ? v.nombre! : statRhTexteValeur(v, unite, manque: manque);

/// Les feuilles de l'export : « Synthèse » (filtres appliqués, dates, seuil), « Indicateurs », une feuille PAR BLOC visible, « Notes de méthode ». Mêmes droits et même masquage que l'écran.
///
/// [filtres] : (libellé, valeur) des filtres tels que l'écran les montre ; [edite] : la date d'édition (déjà formatée) ; [auteur] : qui exporte (le nom de l'utilisateur, jamais un agent de la statistique).
List<FeuilleStatRh> statsRhFeuilles(StatsRh s, {required bool droitRemuneration, List<(String, String)> filtres = const [], String edite = '', String auteur = ''}) {
  final blocs = statsRhBlocsVisibles(s, droitRemuneration: droitRemuneration);
  final feuilles = <FeuilleStatRh>[
    FeuilleStatRh('Synthèse', const ['Rubrique', 'Valeur'], [
      ['Statistiques RH', ''],
      if (edite.isNotEmpty) ['Date d’édition', edite],
      if (auteur.isNotEmpty) ['Édité par', auteur],
      ['Période', 'du ${_dateFr(s.du)} au ${_dateFr(s.au)}'],
      ['Date de référence', _dateFr(s.dateReference)],
      for (final f in filtres) [f.$1, f.$2],
      ['Seuil de petit effectif', 'Une cellule de moins de ${s.seuil} agents est masquée (« $statRhTexteMasque »)'],
      ['Montants', droitRemuneration ? 'Inclus (droit de consulter la rémunération)' : 'Non inclus (droit de consulter la rémunération absent)'],
    ]),
    FeuilleStatRh('Indicateurs', const ['Indicateur', 'Valeur', 'Unité', 'Définition'], [
      for (final i in s.indicateurs)
        [i.libelle, _cellule(i.valeur, i.unite, manque: i.manque), i.unite, i.definition],
    ]),
  ];
  for (final b in blocs) {
    if (!b.calculable) {
      feuilles.add(FeuilleStatRh(b.titre, const ['Libellé', 'Valeur'], [
        ['$statRhTexteNonCalculable : donnée manquante', b.manque]
      ]));
      continue;
    }
    feuilles.add(FeuilleStatRh(b.titre, ['Libellé', for (final c in b.colonnes) statRhEnteteColonne(c)], [
      for (final l in b.lignes) [l.etiquette, for (var j = 0; j < l.cellules.length; j++) _cellule(l.cellules[j], j < b.colonnes.length ? b.colonnes[j].unite : '')],
    ]));
  }
  feuilles.add(FeuilleStatRh('Notes de méthode', const ['Élément', 'Note'], [
    for (final i in s.indicateurs) [i.libelle, i.definition],
    for (final b in blocs) [b.titre, b.note],
    for (final n in s.notes) ['Note', n],
    for (final a in s.avertissements) ['Avertissement', a],
  ]));
  return feuilles;
}

/// Le détail du journal d'un export (RG-12) : les comptes et les filtres, JAMAIS une valeur ni un agent.
Map<String, Object?> statsRhDetailJournal(StatsRh s, {required bool droitRemuneration, required String format, List<(String, String)> filtres = const []}) {
  final blocs = statsRhBlocsVisibles(s, droitRemuneration: droitRemuneration);
  return {
    'format': format,
    'periode': '${s.du}/${s.au}',
    'dateReference': s.dateReference,
    'blocs': blocs.length,
    'cellulesMasquees': blocs.fold<int>(0, (a, b) => a + b.nbMasquees),
    'montants': droitRemuneration,
    for (final f in filtres) 'filtre.${f.$1}': f.$2,
  };
}

String _dateFr(String iso) {
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(iso);
  return m == null ? iso : '${m[3]}/${m[2]}/${m[1]}';
}
