import 'dart:convert';

/// COORDONNÉES DE L'ÉDITEUR ET DE LA MAÎTRISE D'ŒUVRE (décision de la Direction du 25/11/2026 : dans l'application mobile, jamais dans git).
///
/// Aucune valeur n'est écrite dans le code : la construction de l'APK passe la graine (même format que celle du poste : clés `editeur`, `editeurAdditionnel`,
/// `maitriseOeuvre`) en `--dart-define-from-file=livraison/mobile/editeur-define.json`, fichier écrit HORS du dépôt par
/// `tools/baguidi/construire-livrables-prives.mjs` depuis le fichier privé de la machine de construction. Sans graine : « Non renseigné ».
const graineEditeurBuild = String.fromEnvironment('SIGH_EDITEUR');

/// Libellé affiché quand le build ne porte aucune graine (ou une graine illisible).
const nonRenseigne = 'Non renseigné';

/// Un bloc de la page « Paramètres » : son titre (« ÉDITEUR », « MAÎTRISE D'ŒUVRE ») et ses lignes, dans l'ordre d'affichage.
class BlocEditeur {
  const BlocEditeur(this.titre, this.lignes);
  final String titre;
  final List<String> lignes;
}

/// Les blocs à afficher, lus d'une graine JSON. Vide (aucun bloc) quand la graine est absente, illisible ou sans nom.
List<BlocEditeur> blocsEditeur([String graine = graineEditeurBuild]) {
  if (graine.trim().isEmpty) return const [];
  final Object? d;
  try {
    d = jsonDecode(graine);
  } on FormatException {
    return const [];
  }
  if (d is! Map) return const [];
  String t(Object? v) => v is String ? v.trim() : '';
  List<String> l(Object? v) => v is List ? [for (final x in v) if (t(x).isNotEmpty) t(x)] : const [];
  Map m(Object? v) => v is Map ? v : const {};
  final blocs = <BlocEditeur>[];
  final e = m(d['editeur']), a = m(d['editeurAdditionnel']), o = m(d['maitriseOeuvre']);
  if (t(e['nom']).isNotEmpty) {
    blocs.add(BlocEditeur(t(e['titre']).isEmpty ? 'ÉDITEUR' : t(e['titre']), [
      t(e['nom']),
      if (t(e['fonction']).isNotEmpty) t(e['fonction']),
      ...l(e['telephones']),
      ...l(e['courriels']),
    ]));
  }
  if (t(a['nom']).isNotEmpty) blocs.add(BlocEditeur(t(a['titre']).isEmpty ? 'ÉDITEUR' : t(a['titre']), [t(a['nom'])]));
  if (t(o['nom']).isNotEmpty) {
    blocs.add(BlocEditeur(t(o['titre']).isEmpty ? 'MAÎTRISE D’ŒUVRE' : t(o['titre']), [
      t(o['nom']),
      if (t(o['description']).isNotEmpty) t(o['description']),
      if (t(o['projet']).isNotEmpty) t(o['projet']),
    ]));
  }
  return blocs;
}
