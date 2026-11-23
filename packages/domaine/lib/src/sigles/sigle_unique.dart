/// Règle UNIQUE « sigle unique » (demande de la Direction du 23/11/2026) : à l'enregistrement d'un élément qui porte un sigle ou un code court
/// (types de pièces, secteurs, natures, centres, compagnies, fournisseurs…), on compare à l'existant ACTIF ET ARCHIVÉ — un sigle ne se réutilise
/// jamais, la série du registre papier lui appartient (RG-14 : archiver n'efface pas).
///
///  * même sigle ET même libellé ET même sens (direction, secteur, type… quand l'écran en a un) → [VerdictSigle.doublon] : refus nommé
///    `SIGLE_DOUBLON` (c'est le même élément : on modifie la fiche existante ou on l'archive) ;
///  * même sigle mais élément DIFFÉRENT → [VerdictSigle.collision] : l'enregistrement ne bloque pas, l'utilisateur est INFORMÉ et le sigle
///    suivant libre `SIGLE-n` est attribué (n = 1, 2, 3… premier libre, archivés compris) ;
///  * sinon → [VerdictSigle.libre].
///
/// Aucune écran ne réécrit cette règle : tous appellent [sigleUnique] (enregistrement) et [sigleResoudre] (collisions déjà présentes).
library;

/// Le verdict de la comparaison d'un sigle à l'existant.
enum VerdictSigle { libre, doublon, collision }

/// Le code du refus d'un doublon.
const sigleCodeDoublon = 'SIGLE_DOUBLON';

/// Le sigle comparé : sans casse, sans accents, sans espaces (« cma » = « CMA » = « C M A »).
String sigleNormalise(Object? s) => _sansAccents('${s ?? ''}').toUpperCase().replaceAll(RegExp(r'\s+'), '');

/// Le libellé comparé : sans casse, sans accents, ponctuation et apostrophes ramenées à un espace, espaces fusionnés.
String sigleLibelleNormalise(Object? s) =>
    _sansAccents('${s ?? ''}').toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();

const _accents = {
  'à': 'a', 'â': 'a', 'ä': 'a', 'á': 'a', 'ã': 'a', 'å': 'a', 'ç': 'c', 'è': 'e', 'é': 'e', 'ê': 'e', 'ë': 'e', 'ì': 'i', 'í': 'i', 'î': 'i', 'ï': 'i',
  'ñ': 'n', 'ò': 'o', 'ó': 'o', 'ô': 'o', 'ö': 'o', 'õ': 'o', 'ù': 'u', 'ú': 'u', 'û': 'u', 'ü': 'u', 'ý': 'y', 'ÿ': 'y', 'œ': 'oe', 'æ': 'ae',
  'À': 'A', 'Â': 'A', 'Ä': 'A', 'Á': 'A', 'Ã': 'A', 'Å': 'A', 'Ç': 'C', 'È': 'E', 'É': 'E', 'Ê': 'E', 'Ë': 'E', 'Ì': 'I', 'Í': 'I', 'Î': 'I', 'Ï': 'I',
  'Ñ': 'N', 'Ò': 'O', 'Ó': 'O', 'Ô': 'O', 'Ö': 'O', 'Õ': 'O', 'Ù': 'U', 'Ú': 'U', 'Û': 'U', 'Ü': 'U', 'Ý': 'Y', 'Œ': 'OE', 'Æ': 'AE',
};

String _sansAccents(String s) {
  final b = StringBuffer();
  for (final r in s.runes) {
    final c = String.fromCharCode(r);
    b.write(_accents[c] ?? c);
  }
  return b.toString();
}

/// Le résultat de [sigleUnique].
class ResultatSigle {
  const ResultatSigle._(this.verdict, this.sigle, this.conflits, {this.code, this.motif, this.geste, this.information});

  final VerdictSigle verdict;

  /// Le sigle À ENREGISTRER : celui de la saisie (libre, doublon) ou le suivant libre `SIGLE-n` (collision).
  final String sigle;

  /// Les éléments existants (actifs ou archivés) qui portent déjà le sigle saisi.
  final List<Map<String, Object?>> conflits;

  /// Le refus nommé d'un doublon : `code`, `motif`, `geste`.
  final String? code, motif, geste;

  /// L'information à donner à l'utilisateur en cas de collision.
  final String? information;

  bool get refuse => verdict == VerdictSigle.doublon;
  bool get collision => verdict == VerdictSigle.collision;
}

String _intitule(Map<String, Object?> f, String champLibelle, String champSigle) {
  final l = '${f[champLibelle] ?? ''}'.trim();
  return l.isEmpty ? '${f[champSigle] ?? ''}'.trim() : l;
}

String _sens(Map<String, Object?> f, List<String> champsSens) => [for (final c in champsSens) sigleLibelleNormalise(f[c])].join('|');

/// Compare le sigle de [fiche] à [existants] (TOUTES les fiches de la collection, archivées comprises).
///
/// [idExistant] : la fiche en cours de modification (exclue de la comparaison). [nouveau] : seulement pour la tournure de l'information.
/// [champsSens] : les champs qui font qu'un même libellé n'est PAS le même élément (direction d'une pièce, secteur d'une nature…).
ResultatSigle sigleUnique({
  required Map<String, Object?> fiche,
  required Iterable<Map<String, Object?>> existants,
  String champSigle = 'sigle',
  String champLibelle = 'libelle',
  List<String> champsSens = const [],
  Object? idExistant,
  bool nouveau = true,
}) {
  final saisi = '${fiche[champSigle] ?? ''}'.trim();
  final base = sigleNormalise(saisi);
  if (base.isEmpty) return ResultatSigle._(VerdictSigle.libre, saisi, const []);
  final autres = [for (final e in existants) if (idExistant == null || e['id'] != idExistant) e];
  final famille = RegExp('^${RegExp.escape(base)}(-\\d+)?\$');
  final libelle = sigleLibelleNormalise(fiche[champLibelle]);
  final sens = _sens(fiche, champsSens);

  // 1. Le MÊME élément : même nom, même sens, et un sigle de la même famille (CMA ou CMA-1…).
  if (libelle.isNotEmpty) {
    for (final e in autres) {
      if (famille.hasMatch(sigleNormalise(e[champSigle])) && sigleLibelleNormalise(e[champLibelle]) == libelle && _sens(e, champsSens) == sens) {
        return ResultatSigle._(VerdictSigle.doublon, saisi, [e],
            code: sigleCodeDoublon,
            motif: 'Cet élément existe déjà : « ${_intitule(e, champLibelle, champSigle)} » porte le sigle ${e[champSigle]}'
                '${'${e['statut'] ?? ''}' == 'archive' || e['archive'] == true ? ' (fiche archivée)' : ''}, avec le même nom et le même sens.',
            geste: 'Modifiez la fiche existante ou archivez-la.');
      }
    }
  }

  // 2. Même sigle, élément différent : COLLISION.
  final conflits = [for (final e in autres) if (sigleNormalise(e[champSigle]) == base) e];
  if (conflits.isEmpty) return ResultatSigle._(VerdictSigle.libre, saisi, const []);
  final pris = {for (final e in autres) sigleNormalise(e[champSigle])};
  var n = 1;
  while (pris.contains('$base-$n')) {
    n++;
  }
  final attribue = '$saisi-$n';
  final par = conflits.map((e) => '« ${_intitule(e, champLibelle, champSigle)} »').join(', ');
  return ResultatSigle._(VerdictSigle.collision, attribue, conflits,
      information: 'Le sigle $saisi est déjà utilisé par $par ; ${nouveau ? 'ce nouvel élément recevra' : 'cet élément recevra'} le sigle $attribue.');
}

/// Le prochain sigle libre `BASE-n` (n = 1, 2, 3…, premier libre, archivés compris) parmi [pris] (sigles déjà normalisés ou non).
String sigleSuivantLibre(String base, Iterable<String> pris) {
  final b = sigleNormalise(base);
  final p = {for (final s in pris) sigleNormalise(s)};
  var n = 1;
  while (p.contains('$b-$n')) {
    n++;
  }
  return '${base.trim()}-$n';
}

/// Un sigle ré-attribué par [sigleResoudre].
class SigleChangement {
  const SigleChangement(this.id, this.libelle, this.ancien, this.nouveau);
  final Object? id;
  final String libelle;
  final String ancien, nouveau;
}

/// Le plan de résolution des collisions déjà présentes.
class SigleResolution {
  const SigleResolution(this.changements, this.conserves);

  /// Les sigles à ré-attribuer (éléments NON utilisés).
  final List<SigleChangement> changements;

  /// Les éléments déjà utilisés dont le sigle est conservé alors qu'il reste partagé : on INFORME, on ne touche pas (une pièce déjà délivrée ne se renumérote jamais).
  final List<({Object? id, String libelle, String sigle})> conserves;

  bool get vide => changements.isEmpty && conserves.isEmpty;
}

/// Calcule la résolution des collisions parmi [actifs] ; [tous] (archivés compris) fournit les sigles déjà pris. Dans un groupe de même sigle : les éléments
/// UTILISÉS ([estUtilise]) gardent le leur ; s'il n'y en a aucun, le premier le garde ; les autres reçoivent le suivant libre `SIGLE-n`.
SigleResolution sigleResoudre({
  required Iterable<Map<String, Object?>> actifs,
  required Iterable<Map<String, Object?>> tous,
  required bool Function(Map<String, Object?>) estUtilise,
  String champSigle = 'sigle',
  String champLibelle = 'libelle',
}) {
  final groupes = <String, List<Map<String, Object?>>>{};
  for (final f in actifs) {
    final s = sigleNormalise(f[champSigle]);
    if (s.isNotEmpty) groupes.putIfAbsent(s, () => []).add(f);
  }
  final pris = {for (final f in tous) sigleNormalise(f[champSigle])};
  final changements = <SigleChangement>[];
  final conserves = <({Object? id, String libelle, String sigle})>[];
  for (final g in groupes.values) {
    if (g.length < 2) continue;
    final utilises = [for (final f in g) if (estUtilise(f)) f];
    final garde = utilises.isNotEmpty ? utilises : [g.first];
    if (utilises.length > 1) {
      for (final f in utilises) {
        conserves.add((id: f['id'], libelle: _intitule(f, champLibelle, champSigle), sigle: '${f[champSigle]}'.trim()));
      }
    }
    for (final f in g) {
      if (garde.contains(f)) continue;
      final ancien = '${f[champSigle]}'.trim();
      final nouveau = sigleSuivantLibre(ancien, pris);
      pris.add(sigleNormalise(nouveau));
      changements.add(SigleChangement(f['id'], _intitule(f, champLibelle, champSigle), ancien, nouveau));
    }
  }
  return SigleResolution(changements, conserves);
}
