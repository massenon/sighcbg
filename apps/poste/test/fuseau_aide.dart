/// Les vecteurs de la maquette ont été engendrés en UTC : son horloge (« le 16/08/2026 à 10h00 ») était l'INSTANT 10:00Z, et elle rendait les
/// instants (« …Z ») à l'heure UTC. Le poste tourne à l'heure locale de la clinique (Parakou : UTC+1) et rend un instant à SON heure locale, à juste
/// titre. Ces deux outils traduisent l'essai : même instant que la maquette, attendu rendu à l'heure locale du banc. Ils sont l'identité quand le
/// banc est en UTC.
library;

/// L'instant de l'horloge de la maquette (heure UTC), exprimé à l'heure locale comme le donne `DateTime.now()` sur le poste.
DateTime instantMaquette(int annee, int mois, int jour, [int heure = 0, int minute = 0]) =>
    DateTime.utc(annee, mois, jour, heure, minute).toLocal();

final _murUtc = RegExp(r'(\d{2})/(\d{2})/(\d{4})(\s*(?:à\s*)?)(\d{2})h(\d{2})');

String _deux(int n) => n.toString().padLeft(2, '0');

/// Traduit chaque « jj/mm/aaaa [à] HHhMM » de [texte], rendu par la maquette à l'heure UTC, vers l'heure locale du même instant.
/// À n'appliquer qu'aux textes qui rendent un INSTANT (« …Z ») ; une heure murale saisie (date + heure séparées) ne se traduit pas.
String murLocal(String texte) => texte.replaceAllMapped(_murUtc, (m) {
      final t = DateTime.utc(int.parse(m[3]!), int.parse(m[2]!), int.parse(m[1]!), int.parse(m[5]!), int.parse(m[6]!)).toLocal();
      return '${_deux(t.day)}/${_deux(t.month)}/${t.year}${m[4]}${_deux(t.hour)}h${_deux(t.minute)}';
    });

/// Une heure SAISIE par l'agent (« 08:30 ») est une heure du mur : la maquette en UTC l'écrivait « …T08:30:00.000Z » ; le poste l'écrit à l'instant
/// où il est 08h30 à son heure locale. Traduit l'écriture ISO de la maquette [iso] vers celle du poste (mêmes chiffres du mur, lus à l'heure locale).
String instantMural(String iso) {
  final u = DateTime.parse(iso).toUtc();
  return DateTime(u.year, u.month, u.day, u.hour, u.minute, u.second, u.millisecond).toUtc().toIso8601String();
}

/// L'heure seule (« HHhMM ») d'un « jj/mm/aaaa [à] HHhMM » rendu par la maquette, traduite à l'heure locale du même instant.
String heureLocaleDe(String dateHeureMaquette) {
  final m = RegExp(r'(\d{2})h(\d{2})\s*$').firstMatch(murLocal(dateHeureMaquette));
  if (m == null) throw ArgumentError('pas d’heure dans « $dateHeureMaquette »');
  return '${m[1]}h${m[2]}';
}

/// Dans [texte] rendu par la maquette, l'heure (« HHhMM », UTC) de l'instant [iso] est remplacée par l'heure locale du même instant.
String heureDeLInstant(String texte, String iso) {
  final u = DateTime.parse(iso).toUtc();
  final l = u.toLocal();
  return texte.replaceAll('${_deux(u.hour)}h${_deux(u.minute)}', '${_deux(l.hour)}h${_deux(l.minute)}');
}

/// Une date-heure SANS fuseau (« 2026-08-16T12:45 », saisie d'un champ date-heure) se lit à l'heure locale. Dans la maquette en UTC, elle tombait au
/// même instant que « …T12:45:00.000Z ». Pour rejouer sur le poste le MÊME monde que la maquette (mêmes instants), on la réécrit à l'heure locale de
/// cet instant ; une date-heure avec fuseau ou une date seule est rendue telle quelle.
Object? murDuMemeInstant(Object? v) {
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2})$').firstMatch('${v ?? ''}');
  if (m == null) return v;
  final l = DateTime.utc(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!), int.parse(m[4]!), int.parse(m[5]!)).toLocal();
  return '${l.year}-${_deux(l.month)}-${_deux(l.day)}T${_deux(l.hour)}:${_deux(l.minute)}';
}
