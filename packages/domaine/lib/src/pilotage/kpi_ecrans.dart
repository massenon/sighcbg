/// LES INDICATEURS AJOUTÉS AUX ÉCRANS (demande de l'utilisateur du 11/12/2026). Une règle, ici, pour tous les écrans : l'écran passe les lignes QU'IL AFFICHE (déjà
/// filtrées : l'indicateur suit les filtres) et nomme les champs ; le calcul vit au domaine, rejoué sur les vecteurs `test/vecteurs/kpi_ecrans.json`.
///
///  * « non calculable » n'est pas zéro : sans AUCUNE ligne (rien à compter, ou filtres qui ne retiennent rien), l'indicateur rend `null` et l'écran affiche « — » ;
///    avec des lignes, un compte nul est un vrai zéro ;
///  * une date se lit sur ses dix premiers caractères (`AAAA-MM-JJ`, la partie heure est ignorée) ; une date illisible n'entre dans aucune période ;
///  * une ligne archivée (`statut` = `archive` ou `archive` = vrai) n'est jamais comptée.
library;

import '../caisse/versements.dart' show sensContrepassation, versementsDeFacture;
import '../format/format_fr.dart' show money, nombre;
import '../rh/affectation_poste.dart' show Affectation;
import '../rh/reprise_rh.dart' show posteAfficheAgent;
import '../rh/rh_v2_regles.dart' show rh2ContratsAEcheance;

typedef FicheKpi = Map<String, Object?>;

String _t(Object? v) => '${v ?? ''}'.trim();
String _jour(Object? v) {
  final s = _t(v);
  return s.length >= 10 ? s.substring(0, 10) : s;
}

bool _archivee(FicheKpi f) => f['statut'] == 'archive' || f['archive'] == true;
num? _num(Object? v) => v is num ? v : num.tryParse(_t(v).replaceAll(' ', '').replaceAll(' ', '').replaceAll(',', '.'));
String _p(int x) => x.toString().padLeft(2, '0');
String _iso(DateTime d) => '${d.year}-${_p(d.month)}-${_p(d.day)}';

/// Une période de jours, bornes incluses (`AAAA-MM-JJ`).
typedef PeriodeKpi = ({String du, String au});

/// Le jour de [d].
PeriodeKpi kpiJour(DateTime d) => (du: _iso(d), au: _iso(d));

/// Le mois civil de [d].
PeriodeKpi kpiMois(DateTime d) => (du: _iso(DateTime(d.year, d.month, 1)), au: _iso(DateTime(d.year, d.month + 1, 0)));

/// La semaine de [d], du lundi au dimanche.
PeriodeKpi kpiSemaine(DateTime d) {
  final lundi = DateTime(d.year, d.month, d.day - (d.weekday - 1));
  return (du: _iso(lundi), au: _iso(DateTime(lundi.year, lundi.month, lundi.day + 6)));
}

/// L'année civile de [d].
PeriodeKpi kpiAnnee(DateTime d) => (du: '${d.year}-01-01', au: '${d.year}-12-31');

/// LA VALEUR LA PLUS FRÉQUENTE de [champ] parmi les lignes non archivées (valeur vide ignorée ; à égalité, la première dans l'ordre du texte) et son nombre ; `null` s'il n'y en a pas.
({String valeur, int nombre})? kpiPlusFrequent(Iterable<FicheKpi> lignes, {required String champ}) {
  final n = <String, int>{};
  for (final f in lignes) {
    if (_archivee(f)) continue;
    final v = _t(f[champ]);
    if (v.isNotEmpty) n[v] = (n[v] ?? 0) + 1;
  }
  if (n.isEmpty) return null;
  final e = (n.entries.toList()..sort((a, b) => b.value != a.value ? b.value.compareTo(a.value) : a.key.compareTo(b.key))).first;
  return (valeur: e.key, nombre: e.value);
}

/// La ligne est-elle retenue ? Pas archivée ; si [champDate] et [periode] sont donnés, sa date tombe dans la période ; si [champ] est donné, sa valeur est dans [valeurs]
/// (quand [valeurs] est donné), hors de [sauf], et non vide (quand [nonVide]).
bool kpiRetenue(FicheKpi f, {String? champDate, PeriodeKpi? periode, String? champ, List<String>? valeurs, List<String> sauf = const [], bool nonVide = false}) {
  if (_archivee(f)) return false;
  if (champDate != null && periode != null) {
    final j = _jour(f[champDate]);
    if (DateTime.tryParse(j) == null || j.compareTo(periode.du) < 0 || j.compareTo(periode.au) > 0) return false;
  }
  if (champ != null) {
    final v = _t(f[champ]);
    if (valeurs != null && !valeurs.contains(v)) return false;
    if (sauf.contains(v)) return false;
    if (nonVide && v.isEmpty) return false;
  }
  return true;
}

/// LE NOMBRE de lignes retenues ([kpiRetenue]) ; `null` sans aucune ligne.
int? kpiNombre(Iterable<FicheKpi> lignes, {String? champDate, PeriodeKpi? periode, String? champ, List<String>? valeurs, List<String> sauf = const [], bool nonVide = false}) {
  final l = [for (final f in lignes) if (!_archivee(f)) f];
  if (l.isEmpty) return null;
  return l.where((f) => kpiRetenue(f, champDate: champDate, periode: periode, champ: champ, valeurs: valeurs, sauf: sauf, nonVide: nonVide)).length;
}

/// LE NOMBRE DE PERSONNES (ou de choses) DISTINCTES parmi les lignes retenues : la clé est la première valeur non vide de [champsCle] ; une ligne sans clé n'est pas comptée.
/// `null` sans aucune ligne.
int? kpiDistincts(Iterable<FicheKpi> lignes,
    {required List<String> champsCle, String? champDate, PeriodeKpi? periode, String? champ, List<String>? valeurs, List<String> sauf = const []}) {
  final l = [for (final f in lignes) if (!_archivee(f)) f];
  if (l.isEmpty) return null;
  final cles = <String>{};
  for (final f in l) {
    if (!kpiRetenue(f, champDate: champDate, periode: periode, champ: champ, valeurs: valeurs, sauf: sauf)) continue;
    final k = champsCle.map((c) => _t(f[c])).firstWhere((x) => x.isNotEmpty, orElse: () => '');
    if (k.isNotEmpty) cles.add(k);
  }
  return cles.length;
}

/// LA SOMME de [champMontant] sur les lignes retenues (un montant illisible compte pour rien) ; `null` sans aucune ligne retenue qui porte un montant lisible : une somme
/// sans pièce est « — », pas « 0 FCFA ».
num? kpiSomme(Iterable<FicheKpi> lignes,
    {required String champMontant, String? champDate, PeriodeKpi? periode, String? champ, List<String>? valeurs, List<String> sauf = const [], bool nonVide = false}) {
  num? s;
  for (final f in lignes) {
    if (!kpiRetenue(f, champDate: champDate, periode: periode, champ: champ, valeurs: valeurs, sauf: sauf, nonVide: nonVide)) continue;
    final n = _num(f[champMontant]);
    if (n == null) continue;
    s = (s ?? 0) + n;
  }
  return s;
}

/// LA PLUS GRANDE valeur (ordre du texte : un mois `AAAA-MM`, une date ISO) de [champ] parmi les lignes retenues ; `null` s'il n'y en a pas.
String? kpiDernier(Iterable<FicheKpi> lignes, {required String champ, String? champFiltre, List<String>? valeurs}) {
  String? r;
  for (final f in lignes) {
    if (!kpiRetenue(f, champ: champFiltre, valeurs: valeurs)) continue;
    final v = _t(f[champ]);
    if (v.isEmpty) continue;
    if (r == null || v.compareTo(r) > 0) r = v;
  }
  return r;
}

/// PERSONNEL — les agents (non sortis à [aujourdhui]) dont un contrat NON résilié prend fin dans les [jours] jours (réglage daté `rh.contratEcheanceJours` ; la règle est
/// [rh2ContratsAEcheance]). `null` si aucun de ces agents n'a de contrat enregistré (on ne sait pas).
int? kpiAgentsContratAEcheance(Iterable<FicheKpi> agents, Iterable<FicheKpi> contrats, {required String aujourdhui, required int jours}) {
  final ids = {for (final a in agents) if (!_archivee(a) && !_sorti(a, aujourdhui)) _t(a['id'])};
  final siens = [for (final k in contrats) if (!_archivee(k) && ids.contains(_t(k['employeId']))) k];
  if (siens.isEmpty) return null;
  return {for (final k in rh2ContratsAEcheance(siens, aujourdhui: aujourdhui, jours: jours)) _t(k['employeId'])}.length;
}

/// PERSONNEL — les agents (non sortis à [date]) sans AUCUNE affectation de poste en cours (la règle est [posteAfficheAgent]). `null` sans agent, ou si aucune affectation
/// n'est enregistrée du tout (le module d'affectation n'est pas encore tenu : le compte ne dirait rien).
int? kpiAgentsSansAffectation(Iterable<FicheKpi> agents, Iterable<Affectation> affectations, DateTime date) {
  final j = _iso(date);
  final actifs = [for (final a in agents) if (!_archivee(a) && !_sorti(a, j)) a];
  final affs = affectations.toList();
  if (actifs.isEmpty || affs.isEmpty) return null;
  return actifs.where((a) => posteAfficheAgent(affs, _t(a['id']), date).horsAffectation).length;
}

/// CAISSE — les VERSEMENTS VIVANTS : non archivés, qui ne sont pas une contre-passation et qu'aucune contre-passation n'annule (même lecture que [versementsDeFacture]).
/// La date d'un versement est sa `dateHeure`, à défaut sa `date` ; elle est recopiée dans `jourKpi` pour les filtres de période.
List<FicheKpi> kpiVersementsVivants(Iterable<FicheKpi> versements) {
  final l = [for (final v in versements) if (!_archivee(v)) v];
  final annules = {for (final v in l) if (v['sens'] == sensContrepassation) _t(v['annule'])};
  return [
    for (final v in l)
      if (v['sens'] != sensContrepassation && !annules.contains(_t(v['id']))) {...v, 'jourKpi': _jour(_t(v['dateHeure']).isEmpty ? v['date'] : v['dateHeure'])}
  ];
}

/// CAISSE — l'ENCAISSÉ : la somme des versements vivants ([kpiVersementsVivants]) de la [periode], des [sessions] (identifiants ; `null` = toutes) et des [types] de
/// versement (`null` = tous) ; `null` sans versement retenu.
num? kpiEncaisse(Iterable<FicheKpi> versements, {PeriodeKpi? periode, Set<String>? sessions, List<String>? types}) => kpiSomme([
      for (final v in kpiVersementsVivants(versements))
        if ((sessions == null || sessions.contains(_t(v['sessionId']))) && (types == null || types.contains(_t(v['type'])))) v
    ], champMontant: 'montant', champDate: periode == null ? null : 'jourKpi', periode: periode);

bool _sorti(FicheKpi a, String jour) {
  final s = _jour(a['dateSortie']);
  return DateTime.tryParse(s) != null && s.compareTo(jour) <= 0;
}

/// L'affichage d'un compte : « — » s'il n'est pas calculable.
String kpiTexteNombre(int? n) => n == null ? '—' : nombre(n);

/// L'affichage d'un montant : « — » s'il n'est pas calculable.
String kpiTexteMontant(num? n) => n == null ? '—' : money(n);
