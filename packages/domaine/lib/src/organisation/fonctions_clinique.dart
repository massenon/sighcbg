/// LES FONCTIONS DES AGENTS : UNE SEULE source de vérité pour le champ « Fonction » du dossier du personnel et pour les libellés qui en dérivent (Direction, 25/11/2026 :
/// « les postes RH, Assurance, Radiologie manquent, on a des difficultés d'enregistrer les agents ; on peut avoir un CRUD pour créer les postes et fonctions »).
///
/// SOURCE : la SEMENCE ci-dessous (les fonctions que la clinique a au départ ; elle ne se lit qu'à défaut), COMPLÉTÉE, RENOMMÉE ou ARCHIVÉE par la collection `fonctions` de
/// l'écran « Organisation » (onglet « Fonctions »). Une fiche de la collection dont le code est celui d'une fonction de la semence la remplace (nouveau libellé) ou la retire
/// (statut archivé : RG-14, rien n'est supprimé) ; une fiche d'un code nouveau ajoute une fonction. Un agent déjà enregistré avec une fonction archivée reste lisible : son libellé
/// se retrouve toujours ([FonctionsClinique.libelle]).
library;

import '../administration/adm_notes_donnees.dart' show admFonctions;
import '../format/recherche.dart';

/// Les fonctions de départ : celles dont les primes de la note de service ont une colonne (`admFonctions`) et celles des postes de l'organigramme que la liste ne portait pas
/// (ressources humaines, assurance, radiologie, bloc opératoire, échographie, soins infirmiers, informatique, recouvrement).
const Map<String, String> fonctionsSemence = {
  ...admFonctions,
  'rh': 'Chargé(e) de l’administration et des ressources humaines',
  'responsable_assurance': 'Responsable assurance',
  'responsable_radiologie': 'Responsable radiologie',
  'responsable_bloc': 'Responsable bloc opératoire',
  'echographiste': 'Responsable échographie',
  'surveillant': 'Responsable des soins infirmiers',
  'informaticien': 'Responsable informatique',
  'recouvrement': 'Agent de recouvrement',
};

/// Le code d'une fonction : minuscules sans accents, mots reliés par « _ » (« Responsable Radiologie » → `responsable_radiologie`).
String codeDeFonction(Object? libelle) => normaliser(libelle).replaceAll(RegExp(r'[^a-z0-9]+'), '_').replaceAll(RegExp(r'^_+|_+$'), '');

class FonctionsClinique {
  FonctionsClinique._();

  static Iterable<Map<String, Object?>> Function()? _fiches;

  /// Branche la collection `fonctions` du magasin (TOUTES les fiches, archivées comprises : une archivée retire la fonction de la semence).
  static void brancher(Iterable<Map<String, Object?>> Function() fiches) => _fiches = fiches;

  static void debrancher() => _fiches = null;

  static String _code(Map<String, Object?> f) {
    final c = '${f['code'] ?? ''}'.trim();
    return c.isNotEmpty ? c : codeDeFonction(f['libelle']);
  }

  /// Les fonctions en vigueur, code → libellé, triées par libellé (tri français) : la semence, puis la collection (ajout, remplacement, archivage).
  static List<MapEntry<String, String>> en() {
    final m = <String, String>{...fonctionsSemence};
    for (final f in _fiches?.call() ?? const <Map<String, Object?>>[]) {
      final code = _code(f);
      if (code.isEmpty) continue;
      if (f['statut'] == 'archive') {
        m.remove(code);
      } else if ('${f['libelle'] ?? ''}'.trim().isNotEmpty) {
        m[code] = '${f['libelle']}'.trim();
      }
    }
    final l = m.entries.toList()..sort((a, b) => comparerNaturel(a.value, b.value));
    return l;
  }

  /// Les fonctions en vigueur ET celles déjà portées par des fiches ([existantes], codes) : une fonction archivée depuis reste dans la sélection d'un agent qui la porte.
  static List<MapEntry<String, String>> avecValeurs(Iterable<Object?> existantes) {
    final l = en();
    final connus = {for (final e in l) e.key};
    for (final v in existantes) {
      final c = '${v ?? ''}'.trim();
      if (c.isEmpty || connus.contains(c)) continue;
      connus.add(c);
      l.add(MapEntry(c, libelle(c)));
    }
    return l;
  }

  /// Le libellé d'une fonction par son code : la collection (archivée comprise), sinon la semence, sinon le code lui-même.
  static String libelle(Object? code) {
    final c = '${code ?? ''}'.trim();
    if (c.isEmpty) return '';
    for (final f in _fiches?.call() ?? const <Map<String, Object?>>[]) {
      if (_code(f) == c && '${f['libelle'] ?? ''}'.trim().isNotEmpty) return '${f['libelle']}'.trim();
    }
    return fonctionsSemence[c] ?? c;
  }
}
