import '../parametres/listes_reference.dart' show ListesReference;
import '../organisation/services_clinique.dart' show ServicesClinique;
import '../administration/adm_notes_donnees.dart' show admPrimesNs132;
import '../organisation/fonctions_clinique.dart' show FonctionsClinique;
import '../format/format_fr.dart';
import '../impression/identite.dart' show IdentiteClinique;
import '../format/js.dart' show arrondiJs;
import '../format/recherche.dart' show trierPar;
import '../referentiels/regles.dart' show joursEntre;
import '../droits/gestes_reserves.dart' show DroitsGestes, gestesOrigine, gesteRhConfirmerValeur;
import 'planning_rh.dart' show RefusRh;
import 'anciennete.dart' show ancienneteClinique;
import 'rh_v2_regles.dart' show rh2FemmesHommes;
import 'rhb_regles.dart' show rhbMontantAgent, rhbPrimesALaDate, vacationCompteRh;
import '../numerotation/numerotation.dart';
import '../paie/pai_moteur.dart' show paiPeriodeLibelle;
import '../parametres/enumerations.dart';

/// M10 — RH, premier lot (fiches de poste, tableau de bord, personnel, fiche employé, contrats, congés, ordres de mission, prestataires externes).
/// Tout est CALCULÉ depuis les fiches du magasin, jamais fourni ; chaque règle est rejouée sur les vecteurs de la maquette
/// (`packages/domaine/test/vecteurs/rh.json`, tirés des écrans RÉELS par `prototype_html/build/vecteurs-rh.js`).
/// Rien n'est inventé : barèmes, primes et grilles viennent des notes NS 131 / NS 132 (`adm_notes_donnees.dart`).

typedef RhaFiche = Map<String, Object?>;

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Référentiels de la maquette (`D.SERVICES`, `D.TYPES_PLANNING`, listes des champs des écrans)
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// `D.SERVICES` (un seul intitulé « Direction » : l'ancien « Administration » coupait l'effectif en deux).
List<String> get rhaServices => ServicesClinique.libelles();

/// `D.TYPES_PLANNING` : (identifiant, libellé, ton du badge).
const _tonsPlanning = {
  'garde': 'danger',
  'garde_hospi': 'danger',
  'garde_soins': 'warning',
  'permanence': 'info',
  'soiree': 'navy',
  'entretien_general': 'info',
  'repos24': 'neutral',
  'repos48': 'neutral',
  'conge': 'success',
  'absence': 'warning',
  'remplacement': 'navy',
  'incineration': 'warning',
};
List<(String, String, String)> get rhaTypesPlanning => [for (final (c, l) in enumTypesPlanning.paires) (c, l, _tonsPlanning[c]!)];

String rhaTypePlanningLabel(Object? id) {
  for (final t in rhaTypesPlanning) {
    if (t.$1 == id) return t.$2;
  }
  return '$id';
}

String rhaTypePlanningTon(Object? id) {
  for (final t in rhaTypesPlanning) {
    if (t.$1 == id) return t.$3;
  }
  return 'neutral';
}

/// `fonctionLabel(id)` : le libellé de `D.FONCTIONS`, ou l'identifiant lui-même s'il est inconnu.
String rhaFonctionLabel(Object? id) => FonctionsClinique.libelle(id).isEmpty ? '$id' : FonctionsClinique.libelle(id);

const List<String> rhaSituations = ['Célibataire', 'Marié(e)', 'Divorcé(e)', 'Veuf(ve)'];
List<String> get rhaNaturesContrat => ListesReference.valeurs('listes.m10.naturesContrat');
List<String> get rhaPeriodesEssai => ListesReference.valeurs('listes.m10.periodesEssai');
List<String> get rhaNaturesConge => ListesReference.valeurs('listes.m10.naturesConge');

/// Décisions d'un congé : identifiant → (libellé, ton).
const Map<String, (String, String)> rhaDecisionsConge = {
  'valide': ('Accordé', 'success'),
  'en_attente': ('En attente', 'warning'),
  'refuse': ('Refusé', 'danger'),
};

List<String> get rhaNaturesMission => ListesReference.valeurs('listes.m10.naturesMission');
List<String> get rhaMoyensMission => ListesReference.valeurs('listes.m10.moyensMission');

/// `STATUTS_MISSION` : (identifiant, libellé, ton).
const List<(String, String, String)> rhaStatutsMission = [
  ('projet', 'En projet', 'neutral'),
  ('a_valider', 'En attente de validation', 'warning'),
  ('validee', 'Validée', 'info'),
  ('en_cours', 'En cours', 'info'),
  ('terminee', 'Terminée', 'success'),
  ('reportee', 'Reportée', 'warning'),
  ('annulee', 'Annulée', 'danger'),
  ('refusee', 'Refusée', 'danger'),
];

/// `statutMission(id)` : un identifiant inconnu retombe sur « En projet », comme la maquette.
(String, String, String) rhaStatutMission(Object? id) {
  for (final s in rhaStatutsMission) {
    if (s.$1 == id) return s;
  }
  return rhaStatutsMission.first;
}

List<String> get rhaSpecialitesPrestataire => ListesReference.valeurs('listes.m10.specialitesPrestataire');

List<String> get rhaTypesCouverture => ListesReference.valeurs('listes.m10.typesCouverture');

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Dates et nombres « à la JavaScript »
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// `C.toDate` : une date seule (« AAAA-MM-JJ ») est lue à MINUIT UTC comme `new Date('2018-06-27')` ; une date-heure sans fuseau est locale.
DateTime? rhaDate(Object? v) {
  if (v is DateTime) return v;
  final s = '${v ?? ''}'.trim();
  if (s.isEmpty) return null;
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(s);
  if (m != null) return DateTime.utc(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!));
  return DateTime.tryParse(s);
}

/// `C.dateFR` d'une valeur de fiche (vide si absente).
String rhaDateFR(Object? v) {
  final d = rhaDate(v);
  if (d == null) return '';
  // Une date seule est lue en UTC : on en affiche les composantes UTC (la même date que `C.dateFR` en UTC+0, et celle de la fiche ailleurs).
  final s = '${v ?? ''}'.trim();
  if (RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(s)) return '${s.substring(8, 10)}/${s.substring(5, 7)}/${s.substring(0, 4)}';
  return dateFR(d);
}

/// `C.daysBetween(a, b)` : `Math.round((b − a) / 86 400 000)`.
int rhaJoursEntre(Object? a, Object? b) {
  final x = rhaDate(a), y = rhaDate(b);
  if (x == null || y == null) return 0;
  return joursEntre(x, y);
}

num rhaNum(Object? v) => v is num ? v : (num.tryParse('${v ?? ''}'.trim()) ?? 0);

/// Un nombre JavaScript concaténé à une chaîne : « 5 » et non « 5.0 ».
String rhaNombreJs(num n) => n == n.roundToDouble() ? '${n.toInt()}' : '$n';

num rhaSomme(Iterable<RhaFiche> rows, String champ) => rows.fold<num>(0, (a, r) => a + rhaNum(r[champ]));

bool rhaVrai(Object? v) => v != null && v != false && v != 0 && v != '';

String rhaMois2(int n) => n.toString().padLeft(2, '0');

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Indicateurs
// ---------------------------------------------------------------------------------------------------------------------------------------------

class RhaKpi {
  const RhaKpi(this.libelle, this.valeur, {this.indice, this.ton = 'neutral'});
  final String libelle;
  final String valeur;
  final String? indice;
  final String ton;
}

/// `anciennete(e)` : UNE formule (`ancienneteEntre`, années et mois révolus par anniversaire, 24/11/2026) ; elle remplace les mois de 30,44 jours.
({int ans, int mois}) rhaAnciennete(Object? dateEmbauche, DateTime auj) {
  final a = ancienneteClinique(dateEmbauche, auj);
  return (ans: a?.ans ?? 0, mois: a?.mois ?? 0);
}

/// `anciennete moyenne` du tableau de bord : arrondie à la décimale (`Math.round(x * 10) / 10`), écrite comme un nombre JavaScript.
String rhaAncienneteMoyenne(List<RhaFiche> p, DateTime auj) {
  if (p.isEmpty) return '0 ans';
  final somme = p.fold<int>(0, (a, e) => a + rhaAnciennete(e['dateEmbauche'], auj).ans);
  return '${rhaNombreJs(arrondiJs(somme / p.length * 10) / 10)} ans';
}

/// Salaire moyen des seuls agents dont le salaire est renseigné ; « Non renseigné » si aucun (jeu vidé de ses salaires de démonstration).
String rhaSalaireMoyen(List<RhaFiche> p) => moneyOu(moyenneOuNul(p.map((e) => e['salaireBase'])), 'Non renseigné');

/// Masse salariale de base ; « Non renseignée » tant qu'aucun salaire n'est saisi : un zéro se lirait comme une clinique sans salaires.
String rhaMasseSalariale(Iterable<RhaFiche> p) => moneyOu(sommeOuNul(p.map((e) => e['salaireBase'])), 'Non renseignée');

/// La période d'une évaluation NS 131 à la date donnée : « Novembre 2026 » (le libellé que porte le champ `periode` de la fiche d'évaluation).
String rhaPeriodeEvaluation(DateTime auj) => paiPeriodeLibelle(auj.year, auj.month - 1);

/// Les évaluations ACTIVES de la période (une fiche archivée ne compte pas).
List<RhaFiche> rhaEvaluationsDeLaPeriode(Iterable<RhaFiche> evaluations, DateTime auj) {
  final p = rhaPeriodeEvaluation(auj);
  return [
    for (final e in evaluations)
      if (e['statut'] != 'archive' && e['periode'] == p) e
  ];
}

/// « Agents à évaluer » : les agents de l'effectif SANS fiche d'évaluation pour la période en cours (la maquette affichait l'effectif entier, écart C7). Sans le registre des
/// évaluations (`evaluations` absent), la mesure n'est PAS calculable : on le dit, on n'affiche pas l'effectif à sa place.
RhaKpi rhaKpiAgentsAEvaluer(List<RhaFiche> personnel, Iterable<RhaFiche>? evaluations, DateTime auj) {
  if (evaluations == null) return const RhaKpi('Agents à évaluer', 'Non calculable', indice: 'Registre des évaluations non fourni', ton: 'navy');
  final faites = {for (final e in rhaEvaluationsDeLaPeriode(evaluations, auj)) '${e['employeId']}'};
  final restants = personnel.where((x) => !faites.contains('${x['id']}')).length;
  return RhaKpi('Agents à évaluer', nombre(restants), indice: 'Évaluations de ${rhaPeriodeEvaluation(auj).toLowerCase()}', ton: 'navy');
}

/// Indicateurs du tableau de bord RH (`m10-dashboard`). `evaluations` : le registre des évaluations (collection `evaluations`), pour « Agents à évaluer ».
List<RhaKpi> rhaKpisDashboard(List<RhaFiche> personnel, List<RhaFiche> planningDuJour, DateTime auj, {Iterable<RhaFiche>? evaluations}) {
  int de(bool Function(RhaFiche) t) => planningDuJour.where(vacationCompteRh).where(t).length;
  return [
    RhaKpi('Effectif total', nombre(personnel.length), indice: 'Organigramme de l’établissement', ton: 'navy'),
    RhaKpi('Masse salariale (base)', rhaMasseSalariale(personnel), ton: 'info'),
    RhaKpi('Salaire moyen', rhaSalaireMoyen(personnel)),
    RhaKpi('Ancienneté moyenne', rhaAncienneteMoyenne(personnel, auj), ton: 'success'),
    RhaKpi('De garde aujourd’hui', nombre(de((x) => x['type'] == 'garde')), ton: 'danger'),
    RhaKpi('En permanence', nombre(de((x) => x['type'] == 'permanence')), ton: 'warning'),
    RhaKpi('En repos', nombre(de((x) => '${x['type']}'.startsWith('repos'))), ton: 'info'),
    rhaKpiAgentsAEvaluer(personnel, evaluations, auj),
  ];
}

/// Les vacations d'un jour : `planning().filter(x => x.date === C.iso(AUJ))`.
List<RhaFiche> rhaPlanningDuJour(Iterable<RhaFiche> planning, DateTime auj) => [
      for (final x in planning)
        if (x['date'] == iso(auj)) x
    ];

/// `C.groupBy` : les groupes dans l'ORDRE DE PREMIÈRE APPARITION (les clés non numériques d'un objet JavaScript gardent leur ordre d'insertion).
Map<String, List<RhaFiche>> rhaGrouper(Iterable<RhaFiche> rows, String Function(RhaFiche) cle) {
  final g = <String, List<RhaFiche>>{};
  for (final r in rows) {
    g.putIfAbsent(cle(r), () => []).add(r);
  }
  return g;
}

/// « Effectif par fonction » : `K.ranking` trié par valeur décroissante (tri JavaScript stable : les ex æquo gardent l'ordre d'apparition).
List<({String libelle, int valeur})> rhaEffectifParFonction(List<RhaFiche> personnel) {
  final g = rhaGrouper(personnel, (e) => '${e['fonction']}');
  final l = [for (final e in g.entries) (libelle: rhaFonctionLabel(e.key), valeur: e.value.length)];
  return trierPar(l, (x) => x.valeur, descendant: true);
}

/// « Répartition par service » et « Masse salariale par service » : (service, effectif, masse de base).
List<({String service, int effectif, num masse})> rhaParService(List<RhaFiche> personnel) {
  final g = rhaGrouper(personnel, (e) => '${e['service']}');
  return [for (final e in g.entries) (service: e.key, effectif: e.value.length, masse: rhaSomme(e.value, 'salaireBase'))];
}

/// « Planning du jour » : (libellé du type, nombre) dans l'ordre d'apparition.
List<({String libelle, int nombre})> rhaRepartitionPlanning(List<RhaFiche> duJour) {
  final g = rhaGrouper(duJour, (x) => '${x['type']}');
  return [for (final e in g.entries) (libelle: rhaTypePlanningLabel(e.key), nombre: e.value.length)];
}

/// Indicateurs de `m10-personnel` (sur les fiches ACTIVES).
List<RhaKpi> rhaKpisPersonnel(List<RhaFiche> rows) => [
      RhaKpi('Effectif', nombre(rows.length), ton: 'navy'),
      RhaKpi('Masse salariale', rhaMasseSalariale(rows), ton: 'info'),
      RhaKpi('Salaire moyen', rhaSalaireMoyen(rows)),
      // Les fiches SANS sexe se disent (constat du 06/12/2026 : « 0 / 0 » pour 30 agents semés sans sexe) : « 0 / 0 · 30 non renseignés ». Le sexe ne se déduit jamais d'un prénom.
      RhaKpi('Femmes / Hommes', rh2FemmesHommes(rows), ton: 'success'),
    ];

/// `transform` de `m10-personnel` : le nom complet suit « NOM Prénom ».
RhaFiche rhaAgentEnregistrable(RhaFiche v) {
  v['nomComplet'] = '${v['nom']} ${v['prenom']}';
  return v;
}

/// LES VALEURS D'ATTENTE : une valeur que la clinique n'a pas encore reçue (salaire, date d'embauche, tarif d'un vacataire) est posée à titre PROVISOIRE et
/// MARQUÉE (`salaireProvisoire`, `dateEmbaucheProvisoire`, `tarifAFournir`). Le marquage reste VISIBLE tant que la valeur n'est pas arrêtée ; il TOMBE quand la
/// valeur est modifiée (la saisie de la valeur remise par la Direction l'arrête). Paires (champ, drapeau) par registre.
///
/// À la CRÉATION d'un agent, le logiciel n'invente RIEN : salaire et date d'embauche sont saisis (le formulaire les exige), la catégorie et le numéro CNSS peuvent
/// rester vides — une valeur vide est alors marquée « à renseigner » ([rhaMarquerVides]), jamais remplacée par une valeur par défaut.
const List<(String, String)> rhaAttentePersonnel = [
  ('salaireBase', 'salaireProvisoire'),
  ('dateEmbauche', 'dateEmbaucheProvisoire'),
  ('categorie', 'categorieProvisoire'),
  ('cnss', 'cnssProvisoire')
];

/// Les libellés lus à la fiche, au registre et sur les pièces.
const Map<String, String> rhaLibellesAttente = {
  'salaireBase': 'salaire de base',
  'dateEmbauche': 'date d’embauche',
  'categorie': 'catégorie / échelon',
  'cnss': 'numéro CNSS',
  'tarifActe': 'tarif de l’acte',
};

bool _videAttente(Object? v) => '${v ?? ''}'.trim().isEmpty;

/// Les champs de [f] laissés VIDES parmi [paires] : leur drapeau passe à `true` (« à renseigner »). Rend le patch à fusionner (vide si tout est renseigné).
Map<String, Object?> rhaMarquerVides(RhaFiche f, List<(String, String)> paires) => {
      for (final (champ, drapeau) in paires)
        if (_videAttente(f[champ])) drapeau: true
    };
const List<(String, String)> rhaAttentePrestataire = [('tarifActe', 'tarifAFournir')];

bool _egalAttente(Object? a, Object? b) {
  final x = num.tryParse('${a ?? ''}'.trim()), y = num.tryParse('${b ?? ''}'.trim());
  if (x != null && y != null) return x == y;
  String jour(Object? v) => '${v ?? ''}'.trim().length > 10 ? '${v}'.trim().substring(0, 10) : '${v ?? ''}'.trim();
  return jour(a) == jour(b);
}

/// Les champs de [f] dont le marquage « provisoire » est posé : la valeur est d'attente, elle n'est pas arrêtée.
List<String> rhaValeursEnAttente(RhaFiche f, List<(String, String)> paires) => [for (final (champ, drapeau) in paires) if (f[drapeau] == true) champ];

/// Ce qu'une modification ARRÊTE : pour chaque champ marqué provisoire sur la fiche [avant] dont la valeur CHANGE dans [apres], le drapeau passe à `false`.
/// Rend le patch à fusionner (vide si rien n'est arrêté). Un champ resté tel quel garde son marquage : modifier le téléphone n'arrête pas le salaire.
Map<String, Object?> rhaValeursArretees(RhaFiche? avant, RhaFiche apres, List<(String, String)> paires) => {
      if (avant != null)
        for (final (champ, drapeau) in paires)
          if (avant[drapeau] == true && !_egalAttente(avant[champ], apres[champ])) drapeau: false
    };

/// CONFIRMER une valeur d'attente telle quelle (Direction, 16/11/2026) : le marquage « provisoire » du [champ] tombe, sur MOTIF obligatoire, par le geste réservé
/// `rh_confirmer_valeur`. Rend `{ok: true, patch}` (à fusionner dans la fiche : le journal RG-12 garde l'ancienne et la nouvelle valeur, drapeau compris, et la
/// confirmation — champ, motif, auteur, jour — est portée par `confirmationsValeurs`), ou le refus nommé (code, motif, geste). Rien ne se confirme sans valeur :
/// une valeur vide se SAISIT.
Map<String, Object?> rhaConfirmerValeur({
  required RhaFiche agent,
  required String champ,
  required String motif,
  required String role,
  required String auteur,
  required String jour,
  DroitsGestes? gestes,
  List<(String, String)> paires = rhaAttentePersonnel,
}) {
  final paire = paires.where((p) => p.$1 == champ).firstOrNull;
  if (paire == null) {
    return RefusRh('CHAMP_SANS_ATTENTE', 'Le champ « $champ » ne porte pas de valeur d’attente.', 'Choisir le salaire, la catégorie, la date d’embauche ou le numéro CNSS.').toJson();
  }
  if (!(gestes ?? gestesOrigine()).peut(role, gesteRhConfirmerValeur)) {
    return RefusRh('GESTE_RESERVE', 'Confirmer une valeur d’attente est réservé aux rôles qui détiennent ce droit (fiche de droits du rôle).', gesteRhConfirmerValeur).toJson();
  }
  final libelle = rhaLibellesAttente[champ] ?? champ;
  if (agent[paire.$2] != true) {
    return RefusRh('DEJA_ARRETEE', 'Le $libelle de cet agent n’est pas une valeur d’attente : rien à confirmer.', 'Modifier la valeur depuis la fiche si elle change.').toJson();
  }
  if (_videAttente(agent[champ])) {
    return RefusRh('VALEUR_VIDE', 'Le $libelle est vide : une valeur absente se saisit, elle ne se confirme pas.', 'Saisir la valeur remise depuis la fiche de l’agent (elle arrête l’attente).').toJson();
  }
  if (motif.trim().isEmpty) {
    return RefusRh('MOTIF_OBLIGATOIRE', 'Le motif de la confirmation du $libelle est obligatoire.', 'Écrire pourquoi la valeur d’attente est retenue telle quelle.').toJson();
  }
  final avant = [for (final x in (agent['confirmationsValeurs'] as List? ?? const [])) x];
  return {
    'ok': true,
    'patch': {
      paire.$2: false,
      'confirmationsValeurs': [
        ...avant,
        {'champ': champ, 'motif': motif.trim(), 'par': auteur, 'le': jour}
      ],
    }
  };
}

/// Les libellés des valeurs d'attente d'un agent, lisibles : « salaire de base, numéro CNSS ». Vide si l'agent n'en porte aucune.
List<String> rhaLibellesEnAttente(RhaFiche f, [List<(String, String)> paires = rhaAttentePersonnel]) =>
    [for (final c in rhaValeursEnAttente(f, paires)) rhaLibellesAttente[c] ?? c];

/// LES CHOSES À RENSEIGNER (Direction, 23/11/2026, BF) : pour chaque agent ACTIF, les valeurs d'attente (catégorie, numéro CNSS, date d'embauche, salaire) qui MANQUENT
/// (champ vide, quel que soit le drapeau) : un agent sans catégorie ni CNSS reste « à renseigner » ET il est listé ici, pour la notification du centre. Une valeur
/// présente mais encore provisoire n'y figure pas (elle se CONFIRME, ce n'est pas une saisie manquante). Fonction pure : rend `[(agent, [libellés])]`, dans l'ordre des fiches ;
/// l'agent qui n'a rien à renseigner n'y est pas. Archivé : exclu (RG-14, il n'est plus au personnel).
List<({RhaFiche agent, List<String> manques})> rhaChosesARenseigner(Iterable<RhaFiche> agents, [List<(String, String)> paires = rhaAttentePersonnel]) => [
      for (final a in agents)
        if (a['statut'] != 'archive' && a['statutArchive'] != true)
          if ([for (final (champ, _) in paires) if (_videAttente(a[champ])) rhaLibellesAttente[champ] ?? champ] case final m when m.isNotEmpty) (agent: a, manques: m),
    ];

/// Le portrait de l'agent : les deux premières initiales (`C.initials`).
String rhaInitiales(Object? s) => '$s'
    .trim()
    .split(RegExp(r'\s+'))
    .take(2)
    .map((w) => w.isEmpty ? '' : String.fromCharCode(w.runes.first))
    .join()
    .toUpperCase();

/// « Ancienneté » en table : « 8 a. 4 m. », en fiche : « 8 an(s) 4 mois ».
String rhaAncienneteCourte(Object? embauche, DateTime auj) {
  final a = rhaAnciennete(embauche, auj);
  return '${a.ans} a. ${a.mois} m.';
}

String rhaAncienneteLongue(Object? embauche, DateTime auj) {
  final a = rhaAnciennete(embauche, auj);
  return '${a.ans} an(s) ${a.mois} mois';
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Fiche employé : planning du mois, primes NS 132, évaluations
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// `vacations(employeId, annee, mois)` : le planning de l'agent sur un mois civil, trié par date (`mois` de 1 à 12, la date lue comme `new Date(p.date)`).
List<RhaFiche> rhaVacations(Iterable<RhaFiche> planning, Object? employeId, int annee, int mois) {
  final l = [
    for (final p in planning)
      if (p['employeId'] == employeId && _dansMois(p['date'], annee, mois)) p
  ];
  return l;
}

bool _dansMois(Object? date, int annee, int mois) {
  final d = rhaDate(date);
  if (d == null) return false;
  return d.year == annee && d.month == mois;
}

/// Gardes et permanences d'un mois : seules les vacations VALIDÉES comptent (RG-11, `vacationCompteRh`).
int rhaCompter(List<RhaFiche> vacations, String type) => vacations.where((p) => p['type'] == type && vacationCompteRh(p)).length;

/// Montant d'une prime pour une fonction : la ligne COURANTE de la grille datée (`grillePrimes`) ; à défaut, le barème d'origine de la NS 132.
/// Pas de date : la grille du jour s'applique (la fiche employé n'en passe pas).
num rhaMontantPrime(Iterable<RhaFiche> grille, String primeId, Object? fonctionId) {
  for (final g in grille) {
    if (g['primeId'] == primeId) {
      final montants = g['montants'];
      return montants is Map ? rhaNum(montants[fonctionId]) : 0;
    }
  }
  for (final p in admPrimesNs132) {
    if (p.id == primeId) return p.montants['$fonctionId'] ?? 0;
  }
  return 0;
}

class RhaLignePrime {
  const RhaLignePrime(this.prime, this.mode, this.montant, this.nb, this.total);
  final String prime;
  final String mode;
  final num montant;
  final int nb;
  final num total;
}

/// L'onglet « Primes » : une ligne par prime prévue pour la fonction ; forfait mensuel × 1, garde et permanence × leur nombre du mois, les
/// autres × 0 (elles se comptent à l'acte, au bulletin).
///
/// Les primes sont celles du barème d'origine PLUS les primes créées à l'écran (E651), une prime retirée n'étant plus lue après sa date de fin, et un
/// forfait désigné ne revenant qu'à ses bénéficiaires (E654) : [historique] (`historiquePrimes`), [designations] (`beneficiairesPrimes`), [agentId] et [date].
///
/// [primesNs132] (lu dans `modulesActifs` par `paiActivites`, PRD P0-5) : fermée, aucune prime de la note, comme au bulletin.
List<RhaLignePrime> rhaPrimesAgent(Iterable<RhaFiche> grille, Object? fonction, int gardes, int permanences,
    {Iterable<RhaFiche> historique = const [], Iterable<RhaFiche> designations = const [], Object? agentId, String? date, bool primesNs132 = true}) {
  final l = <RhaLignePrime>[];
  if (!primesNs132) return l;
  final g = grille.toList(), h = historique.toList(), d = designations.toList();
  for (final p in rhbPrimesALaDate(g, h)) {
    final montant = rhbMontantAgent(g, h, d, p.id, agentId, '$fonction', date);
    if (montant == 0) continue;
    final nb = p.mode == 'fixe' ? 1 : (p.id == 'garde' ? gardes : (p.id == 'permanence' ? permanences : 0));
    l.add(RhaLignePrime(p.label, p.mode == 'fixe' ? 'Forfait mensuel' : 'Par occurrence', montant, nb, montant * nb));
  }
  return l;
}

/// Libellé des décisions de l'onglet « Présences & congés » : `U.statut(code)` (code inconnu : le code lui-même).
const Map<String, (String, String)> rhaStatutsBadge = {
  'actif': ('Actif', 'success'),
  'archive': ('Archivé', 'neutral'),
  'valide': ('Validé', 'success'),
  'validee': ('Validée', 'success'),
  'en_attente': ('En attente', 'warning'),
  'rejete': ('Rejeté', 'danger'),
  'brouillon': ('Brouillon', 'neutral'),
  'en_cours': ('En cours', 'info'),
  'terminee': ('Terminée', 'success'),
};

(String, String) rhaStatutBadge(Object? code) {
  final s = rhaStatutsBadge['$code'];
  if (s != null) return s;
  final t = '${code ?? ''}'.isEmpty ? '—' : '$code';
  return (t, 'neutral');
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Contrats
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Jours restants avant l'échéance d'un contrat (`C.daysBetween(AUJ, c.dateFin)`).
int rhaJoursAvantEcheance(Object? dateFin, DateTime auj) => rhaJoursEntre(auj, dateFin);

/// Cellule « Échéance » d'un contrat : (texte, ton). Indéterminée sans date de fin ; « Échu » une fois dépassée ; « Dans N j » jusqu'à 90 jours.
({String texte, String? ton}) rhaEcheanceContrat(RhaFiche c, DateTime auj) {
  if (!rhaVrai(c['dateFin'])) return (texte: 'Indéterminée', ton: null);
  final j = rhaJoursAvantEcheance(c['dateFin'], auj);
  if (j < 0) return (texte: 'Échu', ton: 'danger');
  if (j <= 90) return (texte: 'Dans $j j', ton: 'warning');
  return (texte: rhaDateFR(c['dateFin']), ton: null);
}

/// Indicateurs de `m10-contrats`.
List<RhaKpi> rhaKpisContrats(List<RhaFiche> rows, DateTime auj) {
  final echeance = rows.where((c) {
    if (!rhaVrai(c['dateFin'])) return false;
    final j = rhaJoursAvantEcheance(c['dateFin'], auj);
    return j >= 0 && j <= 90;
  });
  return [
    RhaKpi('Contrats en vigueur', nombre(rows.length), ton: 'navy'),
    RhaKpi('CDI', nombre(rows.where((c) => c['nature'] == 'CDI').length), ton: 'success'),
    RhaKpi('CDD', nombre(rows.where((c) => c['nature'] == 'CDD').length), ton: 'warning'),
    RhaKpi('Échéances sous 90 jours', nombre(echeance.length), ton: echeance.isNotEmpty ? 'danger' : 'neutral'),
  ];
}

/// `transform` des contrats : l'agent désigné donne nom, matricule, poste et fonction ; la RÉFÉRENCE est celle de la fiche corrigée, sinon la
/// suivante de la série lue sur les contrats existants (archivés compris) — jamais un compteur de page (E620).
RhaFiche rhaContratEnregistrable(RhaFiche v, RhaFiche? agent, {required String reference}) {
  if (agent != null) {
    v['employe'] = agent['nomComplet'];
    v['matricule'] = agent['matricule'];
    v['poste'] = agent['poste'];
    v['fonction'] = agent['fonction'];
  }
  v['reference'] = reference;
  v['statutContrat'] = 'en_vigueur';
  return v;
}

/// Le texte des six articles du contrat imprimé.
List<(String, String)> rhaArticlesContrat(RhaFiche c) => [
      ('Article 1 — Objet', 'Engagement au poste de ${c['poste']}.'),
      (
        'Article 2 — Nature',
        'Contrat à durée ${c['nature'] == 'CDI' ? 'indéterminée' : 'déterminée'}${rhaVrai(c['dateFin']) ? ', prenant fin le ${rhaDateFR(c['dateFin'])}' : ''}.'
      ),
      ('Article 3 — Prise d’effet', 'Le présent contrat prend effet le ${rhaDateFR(c['dateDebut'])}.'),
      ('Article 4 — Période d’essai', '${rhaVrai(c['essai']) ? c['essai'] : '3 mois'}, renouvelable une fois.'),
      (
        'Article 5 — Rémunération',
        'Salaire mensuel de base de ${money(c['salaire'])}, auquel s’ajoutent les primes prévues par la note de service en vigueur.'
      ),
      ('Article 6 — Obligations', 'L’Employé(e) est soumis(e) au règlement intérieur et au barème d’évaluation en vigueur.'),
    ];

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Congés
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// `Math.max(1, C.daysBetween(début, fin))`.
int rhaDureeConge(Object? debut, Object? fin) {
  final j = rhaJoursEntre(debut, fin);
  return j < 1 ? 1 : j;
}

/// `beforeSave` : motif du refus, ou `null`.
String? rhaRefuserConge(Object? debut, Object? fin) {
  final d = rhaDate(debut), f = rhaDate(fin);
  if (d != null && f != null && f.isBefore(d)) return 'La date de fin doit être postérieure à la date de début.';
  return null;
}

RhaFiche rhaCongeEnregistrable(RhaFiche v, RhaFiche? agent, {required String reference}) {
  if (agent != null) {
    v['employe'] = agent['nomComplet'];
    v['matricule'] = agent['matricule'];
    v['service'] = agent['service'];
  }
  v['duree'] = rhaDureeConge(v['dateDebut'], v['dateFin']);
  v['reference'] = reference;
  return v;
}

/// Un congé accordé est « en cours » quand le début est passé et que la fin n'est pas échue — la fin est lue à MINUIT et comparée à l'instant (un congé
/// qui se termine aujourd'hui n'est plus compté, comme à la maquette).
bool rhaCongeEnCours(RhaFiche c, DateTime auj) {
  if (c['statutConge'] != 'valide') return false;
  final d = rhaDate(c['dateDebut']), f = rhaDate(c['dateFin']);
  if (d == null || f == null) return false;
  return !d.isAfter(auj) && !f.isBefore(auj);
}

List<RhaKpi> rhaKpisConges(List<RhaFiche> rows, DateTime auj) {
  final accordes = rows.where((c) => c['statutConge'] == 'valide');
  return [
    RhaKpi('Demandes enregistrées', nombre(rows.length), ton: 'navy'),
    RhaKpi('En congé aujourd’hui', nombre(rows.where((c) => rhaCongeEnCours(c, auj)).length), ton: 'info'),
    RhaKpi('En attente de décision', nombre(rows.where((c) => c['statutConge'] == 'en_attente').length), ton: 'warning'),
    RhaKpi('Jours accordés', nombre(rhaSomme(accordes, 'duree')), ton: 'success'),
  ];
}

class RhaStatsConges {
  const RhaStatsConges(this.parService, this.parNature, this.parDecision, this.moisLibelles, this.moisJours);
  final List<(String, int)> parService;
  final List<(String, int)> parNature;

  /// Libellés « Accordés / En attente / Refusés » dans l'ordre d'apparition des décisions.
  final List<(String, int)> parDecision;
  final List<String> moisLibelles;

  /// Jours ACCORDÉS par mois de début, dans l'ordre chronologique.
  final List<num> moisJours;
}

/// La lecture graphique des congés (sur les fiches actives) : par service, par nature, par décision, jours accordés par mois (au moins DEUX mois, sinon la
/// courbe est omise : `moisLibelles` vide).
RhaStatsConges rhaStatsConges(List<RhaFiche> rows) {
  List<(String, int)> compter(String Function(RhaFiche) cle) => [for (final e in rhaGrouper(rows, cle).entries) (e.key, e.value.length)];
  const decisions = {'valide': 'Accordés', 'en_attente': 'En attente', 'refuse': 'Refusés'};
  final parMois = rhaGrouper(rows, (c) => '${c['dateDebut']}'.padRight(7).substring(0, 7).trimRight());
  final mois = parMois.keys.toList()..sort();
  return RhaStatsConges(
    compter((c) => rhaVrai(c['service']) ? '${c['service']}' : 'Non renseigné'),
    compter((c) => '${c['nature']}'),
    [for (final e in rhaGrouper(rows, (c) => '${c['statutConge']}').entries) (decisions[e.key] ?? e.key, e.value.length)],
    mois.length > 1 ? [for (final m in mois) moisAnnee(rhaDate('$m-01')!)] : const [],
    mois.length > 1 ? [for (final m in mois) rhaSomme(parMois[m]!.where((c) => c['statutConge'] == 'valide'), 'duree')] : const [],
  );
}

/// Le texte de la décision imprimée.
List<String> rhaTexteDecisionConge(RhaFiche c) {
  final nature = '${c['nature']}'.toLowerCase();
  final periode = 'du ${rhaDateFR(c['dateDebut'])} au ${rhaDateFR(c['dateFin'])}';
  final l = <String>['La Direction de la ${IdentiteClinique.nom},'];
  if (c['statutConge'] == 'valide') {
    l.add('Accorde à ${c['employe']}, matricule ${c['matricule']}, un $nature de ${c['duree']} jour(s), $periode inclus.');
  } else if (c['statutConge'] == 'refuse') {
    l.add('Rejette la demande de $nature formulée par ${c['employe']} pour la période $periode.');
  } else {
    l.add('Accuse réception de la demande de $nature formulée par ${c['employe']}, en cours d’instruction.');
  }
  if (rhaVrai(c['remplacant'])) l.add('Pendant cette période, l’intéressé(e) est remplacé(e) par ${c['remplacant']}.');
  if (rhaVrai(c['motif'])) l.add('Motif : ${c['motif']}');
  return l;
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Ordres de mission
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// La référence d'un ordre : `'OM-2026-' + pad(effectif TOTAL + 1, 4)` (archivés compris ; le millésime est celui de la maquette — écart E624).
String rhaReferenceMission(Object? dateDepart, Iterable<RhaFiche> toutes) => numeroSuivant('rh.ordres-mission', date: dateDepart, existants: toutes);

List<RhaKpi> rhaKpisMissions(List<RhaFiche> rows) {
  final aValider = rows.where((m) => m['statutMission'] == 'a_valider').length;
  final enCours = rows.where((m) => m['statutMission'] == 'en_cours' || m['statutMission'] == 'validee').length;
  return [
    RhaKpi('Ordres de mission', nombre(rows.length), ton: 'navy'),
    RhaKpi('En attente de validation', nombre(aValider), indice: aValider > 0 ? 'Validation attendue (circuit réglé au poste)' : 'Rien en attente', ton: aValider > 0 ? 'warning' : 'success'),
    RhaKpi('Missions en cours', nombre(enCours), ton: 'info'),
    RhaKpi('Terminées', nombre(rows.where((m) => m['statutMission'] == 'terminee').length), ton: 'success'),
  ];
}

/// `transform` de la création d'un ordre : l'agent désigné donne son nom et son poste ; la référence suit l'effectif.
RhaFiche rhaMissionEnregistrable(RhaFiche v, RhaFiche? agent, {required Iterable<RhaFiche> toutes}) {
  v['reference'] = rhaReferenceMission(v['dateDepart'], toutes);
  v['agent'] = agent != null ? agent['nomComplet'] : '—';
  v['fonction'] = agent != null ? (agent['poste'] ?? '') : '';
  return v;
}

/// Les trois gestes de la ligne d'un ordre, selon son état : (valider, terminer/reporter).
({bool valider, bool terminerReporter}) rhaGestesMission(Object? statut) =>
    (valider: statut == 'a_valider', terminerReporter: statut == 'validee' || statut == 'en_cours');

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Prestataires externes
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Montant dû = tarif par acte × actes réalisés (le mois en cours).
num rhaMontantDuPrestataire(RhaFiche p) => rhaNum(p['tarifActe']) * rhaNum(p['actesRealises']);

List<RhaKpi> rhaKpisPrestataires(List<RhaFiche> rows) => [
      RhaKpi('Prestataires référencés', nombre(rows.length), ton: 'navy'),
      RhaKpi('Actes du mois', nombre(rhaSomme(rows, 'actesRealises')), ton: 'info'),
      RhaKpi('Montant à régler', money(rows.fold<num>(0, (a, p) => a + rhaMontantDuPrestataire(p))), ton: 'warning'),
      RhaKpi('Sans facture normalisée', nombre(rows.where((p) => !rhaVrai(p['factureNormalisee'])).length), ton: 'danger'),
    ];

RhaFiche rhaPrestataireEnregistrable(RhaFiche v, {required String reference}) {
  v['reference'] = reference;
  return v;
}

class RhaStatsPrestataires {
  const RhaStatsPrestataires(this.specialites, this.montants, this.actes, this.facturesFournies, this.facturesManquantes, this.classement);
  final List<String> specialites;
  final List<num> montants;
  final List<num> actes;
  final int facturesFournies;
  final int facturesManquantes;

  /// Les huit mieux rémunérés : `sortBy(montant).reverse().slice(0, 8)` — le tri croissant STABLE puis inversé (les ex æquo sortent en ordre inverse).
  final List<({String libelle, num valeur, bool sansFacture})> classement;
}

RhaStatsPrestataires rhaStatsPrestataires(List<RhaFiche> rows) {
  final g = rhaGrouper(rows, (p) => '${p['specialite']}');
  final tri = trierPar(rows, rhaMontantDuPrestataire).reversed.take(8);
  return RhaStatsPrestataires(
    g.keys.toList(),
    [for (final e in g.entries) e.value.fold<num>(0, (a, p) => a + rhaMontantDuPrestataire(p))],
    [for (final e in g.entries) rhaSomme(e.value, 'actesRealises')],
    rows.where((x) => rhaVrai(x['factureNormalisee'])).length,
    rows.where((x) => !rhaVrai(x['factureNormalisee'])).length,
    [
      for (final x in tri) (libelle: '${x['nom']} — ${x['specialite']}', valeur: rhaMontantDuPrestataire(x), sansFacture: !rhaVrai(x['factureNormalisee']))
    ],
  );
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Fiches de poste
// ---------------------------------------------------------------------------------------------------------------------------------------------

List<RhaFiche> rhaMissionsDeFiche(RhaFiche f) => [
      for (final m in (f['missions'] as List? ?? const [])) (m as Map).cast<String, Object?>()
    ];

int rhaNbIndicateurs(RhaFiche f) => rhaMissionsDeFiche(f).fold<int>(0, (a, m) => a + ((m['indicateurs'] as List?)?.length ?? 0));

List<RhaKpi> rhaKpisFichesPoste(List<RhaFiche> rows) {
  final redigees = rows.where((r) => rhaVrai(r['redigee'])).length;
  return [
    RhaKpi('Postes recensés', nombre(rows.length), ton: 'navy'),
    RhaKpi('Fiches rédigées', nombre(redigees), indice: '${nombre(rows.length - redigees)} à rédiger', ton: redigees == rows.length ? 'success' : 'warning'),
    RhaKpi('Missions décrites', nombre(rows.fold<int>(0, (a, r) => a + rhaMissionsDeFiche(r).length)), ton: 'info'),
    RhaKpi('Indicateurs de performance', nombre(rows.fold<int>(0, (a, r) => a + rhaNbIndicateurs(r))), indice: 'ils rendent l’évaluation mesurable', ton: 'success'),
  ];
}

/// `transform` d'une fiche créée à l'écran : sans mission, « rédigée », sa source dite. Les valeurs saisies l'emportent (dont le « statut du titulaire »).
RhaFiche rhaFicheDePosteEnregistrable(RhaFiche v) => {'missions': <Object?>[], 'redigee': true, 'source': 'Rédigée dans l’application', ...v};
