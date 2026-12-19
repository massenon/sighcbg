/// L'ANCIENNETÉ : UNE SEULE formule, en Dart pur, pour la RH, la paie et les statistiques (Direction du 24/11/2026 : « une formule, sans déduction des interruptions »).
///
/// Elle remplace les deux formules d'avant (mois de 30,44 jours côté RH, années de 365,25 jours côté paie), qui ne donnaient pas la même réponse au même agent.
///
///  * l'ancienneté se CALCULE, ne se saisit ni ne se stocke jamais ; la date de référence est un PARAMÈTRE (jamais l'horloge au calcul : l'appelant décide, aujourd'hui
///    pour l'écran, le premier jour de la période pour la paie) ;
///  * la durée est celle des DATES CIVILES, par anniversaire : années entières, puis mois entiers, puis jours restants. Un anniversaire qui tombe un jour absent du mois
///    (29, 30 ou 31) se pose sur le DERNIER jour du mois (embauche le 29 février : le premier anniversaire est le 28 février) ;
///  * [Anciennete.jours] est le total de jours entre les deux dates ; une date de référence antérieure au début donne zéro (jamais négatif) ;
///  * une date d'embauche PROVISOIRE donne une ancienneté marquée « provisoire » ([Anciennete.provisoire]) ; une date absente donne `null`, jamais zéro.
library;

import 'affectation_poste.dart';

/// Une durée d'ancienneté : années, mois et jours révolus, et le total de jours.
class Anciennete {
  const Anciennete({required this.ans, required this.mois, required this.joursRestants, required this.jours, this.provisoire = false});
  final int ans;
  final int mois;

  /// Les jours après les mois entiers.
  final int joursRestants;

  /// Le total de jours civils entre le début et la date de référence.
  final int jours;
  final bool provisoire;

  /// Le nombre de MOIS entiers (années × 12 + mois).
  int get moisTotal => ans * 12 + mois;

  Anciennete marquee({required bool provisoire}) =>
      Anciennete(ans: ans, mois: mois, joursRestants: joursRestants, jours: jours, provisoire: provisoire);

  @override
  bool operator ==(Object other) =>
      other is Anciennete && other.ans == ans && other.mois == mois && other.joursRestants == joursRestants && other.jours == jours && other.provisoire == provisoire;

  @override
  int get hashCode => Object.hash(ans, mois, joursRestants, jours, provisoire);

  /// « 8 an(s) 4 mois 12 jour(s) » (la forme longue ; l'écran choisit sa forme).
  String get texte => '$ans an(s) $mois mois $joursRestants jour(s)${provisoire ? ' (provisoire)' : ''}';

  @override
  String toString() => texte;
}

/// Le jour calendaire, composantes lues TELLES QUELLES (voir `affectation_poste.dart`) : `toUtc()` faisait reculer d'un jour une date seule lue en heure
/// locale sur un poste en UTC+1.
DateTime _jour(DateTime d) => DateTime.utc(d.year, d.month, d.day);

int _dernierJourDuMois(int annee, int mois) => DateTime.utc(annee, mois + 1, 0).day;

/// La date d'anniversaire [mois] mois après [debut], le jour ramené au dernier jour du mois s'il n'existe pas.
DateTime _apresMois(DateTime debut, int mois) {
  final total = debut.month - 1 + mois;
  final a = debut.year + total ~/ 12;
  final m = total % 12 + 1;
  final j = debut.day > _dernierJourDuMois(a, m) ? _dernierJourDuMois(a, m) : debut.day;
  return DateTime.utc(a, m, j);
}

/// LA FORMULE : la durée entre [debut] et [reference] (dates civiles, UTC). [reference] avant [debut] : zéro.
Anciennete ancienneteEntre(DateTime debut, DateTime reference, {bool provisoire = false}) {
  final d = _jour(debut), r = _jour(reference);
  if (r.isBefore(d)) return Anciennete(ans: 0, mois: 0, joursRestants: 0, jours: 0, provisoire: provisoire);
  var mois = (r.year - d.year) * 12 + (r.month - d.month);
  if (_apresMois(d, mois).isAfter(r)) mois--;
  final jours = r.difference(d).inDays;
  final restants = r.difference(_apresMois(d, mois)).inDays;
  return Anciennete(ans: mois ~/ 12, mois: mois % 12, joursRestants: restants, jours: jours, provisoire: provisoire);
}

/// Une date lue d'une fiche (`YYYY-MM-DD` ou date-heure) ; `null` si absente ou illisible.
DateTime? ancienneteDate(Object? v) {
  if (v is DateTime) return _jour(v);
  final t = '${v ?? ''}'.trim();
  if (t.isEmpty) return null;
  final d = DateTime.tryParse(t);
  return d == null ? null : _jour(d);
}

/// L'ancienneté DANS LA CLINIQUE : de la date d'embauche à [reference]. `null` sans date d'embauche lisible (« non calculable », jamais zéro).
Anciennete? ancienneteClinique(Object? dateEmbauche, DateTime reference, {bool dateProvisoire = false}) {
  final d = ancienneteDate(dateEmbauche);
  if (d == null) return null;
  return ancienneteEntre(d, reference, provisoire: dateProvisoire);
}

/// L'ancienneté DANS LE POSTE : depuis le début de la plus ancienne affectation de l'agent à ce poste EN COURS à [reference] (une affectation clôturée avant
/// [reference] ne compte pas ; une autre affectation au même poste, antérieure et jointive, n'est pas ajoutée). `null` si l'agent n'occupe pas le poste.
Anciennete? anciennetePoste(Iterable<Affectation> affectations, String agentId, String posteId, DateTime reference) {
  final r = _jour(reference);
  DateTime? debut;
  for (final a in versionsCourantes(affectations)) {
    if (a.agentId != agentId || a.posteId != posteId || !a.enCoursA(r)) continue;
    if (debut == null || a.debut.isBefore(debut)) debut = a.debut;
  }
  return debut == null ? null : ancienneteEntre(debut, r);
}

/// L'ancienneté DANS LA FONCTION : [fonctionDuPoste] donne la fonction d'un poste (`null` : inconnue). On part d'une affectation en cours à [reference] sur un poste de
/// cette fonction et on remonte les affectations jointives (au plus un jour d'écart) sur des postes de la MÊME fonction : une mutation ou une promotion dans la même
/// fonction ne remet pas le compteur à zéro. `null` si l'agent n'exerce pas cette fonction à [reference].
Anciennete? ancienneteFonction(Iterable<Affectation> affectations, String agentId, String fonction, DateTime reference, String? Function(String posteId) fonctionDuPoste) {
  final r = _jour(reference);
  final siennes = [
    for (final a in versionsCourantes(affectations))
      if (a.agentId == agentId && fonctionDuPoste(a.posteId) == fonction && !a.debut.isAfter(r)) a
  ]..sort((x, y) => x.debut.compareTo(y.debut));
  DateTime? debut;
  for (final a in siennes.reversed) {
    if (debut == null) {
      if (!a.enCoursA(r)) continue;
      debut = a.debut;
    } else {
      final fin = a.fin;
      final jointive = fin == null || !fin.isBefore(debut.subtract(const Duration(days: 1)));
      if (jointive && a.debut.isBefore(debut)) debut = a.debut;
    }
  }
  return debut == null ? null : ancienneteEntre(debut, r);
}

/// Les ANNÉES ENTIÈRES d'ancienneté à [reference] (la prime d'ancienneté de la paie les lit) ; 0 sans date d'embauche, comme avant.
int ancienneteAnnees(Object? dateEmbauche, DateTime reference) => ancienneteClinique(dateEmbauche, reference)?.ans ?? 0;

/// Les JOURS DE CONGÉ D'ANCIENNETÉ à [ans] années entières : [paliers] est le réglage `rh.congesAnciennete` (paires « années:jours » séparées par des virgules, le plus haut
/// palier atteint fait foi). Vide par défaut : 0, aucun congé n'est calculé tant que la Direction n'en a pas arrêté. Une paire illisible est ignorée.
int congesAncienneteJours(String? paliers, int ans) {
  var jours = 0, seuilRetenu = -1;
  for (final p in (paliers ?? '').split(',')) {
    final m = RegExp(r'^\s*(\d+)\s*:\s*(\d+)\s*$').firstMatch(p);
    if (m == null) continue;
    final seuil = int.parse(m.group(1)!), j = int.parse(m.group(2)!);
    if (seuil <= ans && seuil > seuilRetenu) {
      seuilRetenu = seuil;
      jours = j;
    }
  }
  return jours;
}
