/// NUMÉROTATION des dossiers d'agents (retour de la Direction, 02/12/2026) : le matricule et le numéro d'ordre sont PROPOSÉS à la création, d'après les numéros déjà
/// attribués (les agents ARCHIVÉS compris : on ne réutilise jamais un numéro, RG-14), et restent modifiables. Un doublon est refusé, avec un refus nommé.
/// Fonctions PURES : elles reçoivent les numéros existants et rendent la proposition ou le refus.
library;

final RegExp _suffixeNumerique = RegExp(r'^(.*?)(\d+)$');

/// Le PROCHAIN numéro libre d'après [existants] : le plus grand numéro final (partie numérique en fin de chaîne), plus un ; le préfixe et le nombre de chiffres
/// (zéros de tête) de ce plus grand numéro sont conservés (`EMP07` -> `EMP08`, `45` -> `46`). Aucun numéro exploitable : `1`.
String prochainNumeroAgent(Iterable<Object?> existants) {
  BigInt? meilleur;
  var prefixe = '';
  var largeur = 0;
  for (final e in existants) {
    final m = _suffixeNumerique.firstMatch('${e ?? ''}'.trim());
    if (m == null) continue;
    final n = BigInt.parse(m.group(2)!);
    if (meilleur == null || n > meilleur) {
      meilleur = n;
      prefixe = m.group(1)!;
      largeur = m.group(2)!.length;
    }
  }
  final suivant = (meilleur ?? BigInt.zero) + BigInt.one;
  return '$prefixe${suivant.toString().padLeft(largeur, '0')}';
}

/// Le MATRICULE PROPOSÉ du personnel (Direction, 03/12/2026) : `<SIGLE>/PERS/NNNN` (quatre chiffres), le sigle étant celui de l'identité de la clinique (jamais écrit en dur). Le suivant
/// est le plus grand rang déjà attribué dans CE format (archivés compris) plus un ; les matricules d'un autre format (anciens numéros) ne sont ni renumérotés ni refusés : sans
/// aucun rang dans le format, la proposition est `0001`. Un sigle vide donne `PERS/NNNN`.
String prochainMatriculePersonnel(Iterable<Object?> existants, {required String sigle}) {
  final s = sigle.trim();
  final motif = RegExp('^${RegExp.escape(s.isEmpty ? '' : '$s/')}PERS/([0-9]+)\$', caseSensitive: false);
  var plusGrand = 0;
  for (final e in existants) {
    final m = motif.firstMatch('${e ?? ''}'.trim());
    if (m == null) continue;
    final n = int.parse(m.group(1)!);
    if (n > plusGrand) plusGrand = n;
  }
  return '${s.isEmpty ? '' : '$s/'}PERS/${(plusGrand + 1).toString().padLeft(4, '0')}';
}

String _cle(Object? v) => '$v'.trim().toLowerCase();

/// Le refus d'un numéro DÉJÀ attribué (`null` si libre). [existants] : les fiches (archivées comprises) ; [idCourant] : la fiche en cours de modification, qui ne se
/// compare pas à elle-même. Un numéro vide n'est jamais un doublon (le contrôle du champ obligatoire est un autre refus).
({String code, String motif, String geste})? refusNumeroAgentDoublon(
  Iterable<Map<String, Object?>> existants, {
  required String champ,
  required Object? valeur,
  Object? idCourant,
}) {
  final v = _cle(valeur);
  if (v.isEmpty) return null;
  final matricule = champ == 'matricule';
  for (final f in existants) {
    if (idCourant != null && '${f['id']}' == '$idCourant') continue;
    if (_cle(f[champ]) != v) continue;
    final qui = '${f['nomComplet'] ?? '${f['prenom'] ?? ''} ${f['nom'] ?? ''}'}'.trim();
    final archive = '${f['statut']}' == 'archive' || '${f['statut']}' == 'archivé';
    return (
      code: matricule ? 'MATRICULE_DEJA_ATTRIBUE' : 'NUMERO_ORDRE_DEJA_ATTRIBUE',
      motif: '${matricule ? 'Le matricule' : 'Le numéro d’ordre'} ${valeur ?? ''} est déjà attribué${qui.isEmpty ? '' : ' à $qui'}${archive ? ' (dossier archivé)' : ''}.',
      geste: 'Saisir un autre ${matricule ? 'matricule' : 'numéro d’ordre'}, ou reprendre celui qui est proposé.',
    );
  }
  return null;
}
