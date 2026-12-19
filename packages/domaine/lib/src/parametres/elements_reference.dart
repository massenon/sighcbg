import '../format/recherche.dart';
import 'listes_reference.dart';

/// LES ÉLÉMENTS DE RÉFÉRENCE ENRICHISSABLES (Direction, 23/11/2026) : allergies, antécédents et natures de visite de médecine du travail. Une liste de choix est ici
/// la GRAINE du paramètre (`listes.m1.allergies`, `listes.m1.antecedents`…) COMPLÉTÉE par la collection `elementsReference` : une fiche par élément, avec sa liste,
/// son libellé et son statut. Une saisie libre qui n'est pas dans la liste y ajoute une fiche : la liste s'enrichit pour les saisies suivantes.
///
/// Règles : une fiche ARCHIVÉE masque l'élément (RG-14 : on archive, on ne supprime jamais) ; une fiche qui porte `graine` GOUVERNE la valeur d'attente correspondante
/// (renommée ou archivée, la valeur d'attente ne revient pas) ; les valeurs d'attente que nulle fiche ne gouverne restent proposées telles quelles. Les fiches déjà saisies
/// sur les patients gardent leur libellé (jamais réécrites).
const colElementsReference = 'elementsReference';

const refListeAllergies = 'allergies';
const refListeAntecedents = 'antecedents';
const refListeNaturesVisiteTravail = 'naturesVisiteTravail';

/// Les listes gérées par l'écran « Éléments médicaux » (la troisième, les natures de visite, s'enrichit depuis la saisie de la visite).
const refListesElementsMedicaux = [refListeAllergies, refListeAntecedents];

/// La clé de comparaison d'un libellé : sans accent, sans casse, espaces réduits (« Pénicilline » = « penicilline  »).
String refCle(Object? libelle) => normaliser(libelle).trim().replaceAll(RegExp(r'\s+'), ' ');

class ElementsReference {
  ElementsReference._();

  static Iterable<Map<String, Object?>> Function()? _fiches;

  /// Branche le registre sur les fiches de `elementsReference` (le poste : `collection('elementsReference').toutes`). Le dernier branchement l'emporte.
  static void brancher(Iterable<Map<String, Object?>> Function() fiches) => _fiches = fiches;

  /// Débranche (test).
  static void debrancher() => _fiches = null;

  static Iterable<Map<String, Object?>> _de(String liste, Iterable<Map<String, Object?>>? fiches) =>
      [for (final f in fiches ?? _fiches?.call() ?? const <Map<String, Object?>>[]) if (f['liste'] == liste) f];

  /// La liste EN VIGUEUR de [liste] : la [graine] (valeur d'attente) corrigée par les fiches, puis les fiches actives que la graine ne porte pas. Les entrées de [enFin]
  /// (« Aucune allergie connue ») passent en dernier. Sans fiche : la graine telle quelle. [fiches] : pour un calcul hors du registre branché (test).
  static List<String> valeurs(String liste, List<String> graine, {List<String> enFin = const [], Iterable<Map<String, Object?>>? fiches}) {
    final rangs = _de(liste, fiches).toList();
    final parGraine = <String, Map<String, Object?>>{};
    final parLibelle = <String, Map<String, Object?>>{};
    for (final f in rangs) {
      final g = refCle(f['graine']);
      if (g.isNotEmpty) parGraine[g] = f;
      parLibelle[refCle(f['libelle'])] = f;
    }
    final sortie = <String>[];
    final vus = <String>{};
    void ajouter(String l) {
      final k = refCle(l);
      if (k.isNotEmpty && vus.add(k)) sortie.add(l);
    }

    for (final g in graine) {
      final f = parGraine[refCle(g)] ?? parLibelle[refCle(g)];
      if (f == null) {
        ajouter(g);
      } else if (f['statut'] != 'archive') {
        ajouter('${f['libelle']}'.trim());
      }
    }
    for (final f in rangs) {
      if (f['statut'] != 'archive') ajouter('${f['libelle']}'.trim());
    }
    final fin = {for (final e in enFin) refCle(e)};
    return [...sortie.where((x) => !fin.contains(refCle(x))), ...sortie.where((x) => fin.contains(refCle(x)))];
  }

  /// Les valeurs de [liste] au registre branché.
  static List<String> valeursDe(String liste, List<String> graine, {List<String> enFin = const []}) => valeurs(liste, graine, enFin: enFin);
}

/// Les fiches à créer pour que la collection porte TOUTE la liste d'attente (amorçage de l'écran « Éléments médicaux », idempotent) : une fiche par valeur de [graine] qu'aucune
/// fiche ne porte encore, hors [exclure] (« Aucune allergie connue » n'est pas un élément : c'est l'absence d'élément).
List<Map<String, Object?>> refAAmorcer(String liste, List<String> graine, Iterable<Map<String, Object?>> existantes, {List<String> exclure = const []}) {
  final connus = <String>{};
  for (final f in existantes) {
    if (f['liste'] != liste) continue;
    connus.add(refCle(f['libelle']));
    final g = refCle(f['graine']);
    if (g.isNotEmpty) connus.add(g);
  }
  final ecarte = {for (final e in exclure) refCle(e)};
  final sortie = <Map<String, Object?>>[];
  for (final g in graine) {
    final k = refCle(g);
    if (k.isEmpty || ecarte.contains(k) || connus.contains(k)) continue;
    connus.add(k);
    sortie.add({'id': refIdElement(liste, g), 'liste': liste, 'libelle': g, 'graine': g, 'statut': 'actif'});
  }
  return sortie;
}

/// Un refus nommé d'un élément : code, motif lisible et geste de correction.
class RefusElementReference implements Exception {
  const RefusElementReference(this.code, this.motif, this.geste);
  final String code;
  final String motif;
  final String geste;
  @override
  String toString() => '$code — $motif $geste';
}

/// Le contrôle d'un libellé à créer ou à renommer : refus nommé, ou `null`. [existantes] : les fiches de la liste (actives ET archivées) ; [graine] : la liste d'attente (une valeur
/// d'attente que nulle fiche ne gouverne compte aussi comme présente). [sauf] : l'identifiant de la fiche en cours de modification.
RefusElementReference? refRefuser(String liste, Object? libelle, Iterable<Map<String, Object?>> existantes, {List<String> graine = const [], Object? sauf}) {
  final k = refCle(libelle);
  if (k.isEmpty) return const RefusElementReference('ELEMENT_SANS_LIBELLE', 'Le libellé de l’élément est vide.', 'Saisir le libellé.');
  final memes = [for (final f in existantes) if (f['liste'] == liste && f['id'] != sauf) f];
  for (final f in memes) {
    if (refCle(f['libelle']) != k) continue;
    return f['statut'] == 'archive'
        ? RefusElementReference('ELEMENT_ARCHIVE_EXISTANT', '« ${f['libelle']} » existe déjà : il est archivé.', 'Le restaurer depuis la liste (filtre « Archivés ») plutôt que de le recréer.')
        : RefusElementReference('ELEMENT_DOUBLON', '« ${f['libelle']} » existe déjà dans cette liste.', 'Le choisir dans la liste, ou saisir un autre libellé.');
  }
  final gouvernees = {for (final f in memes) refCle(f['graine'])};
  for (final g in graine) {
    if (refCle(g) == k && !gouvernees.contains(k)) {
      return RefusElementReference('ELEMENT_DOUBLON', '« $g » existe déjà dans cette liste.', 'Le choisir dans la liste, ou saisir un autre libellé.');
    }
  }
  return null;
}

/// Le libellé « canonique » d'une saisie libre : espaces réduits, première lettre en majuscule (le reste est laissé tel quel : « VIH », « Hépatite B »).
String refLibelleSaisi(Object? saisie) {
  final t = '${saisie ?? ''}'.trim().replaceAll(RegExp(r'\s+'), ' ');
  return t.isEmpty ? '' : t[0].toUpperCase() + t.substring(1);
}

/// Les valeurs saisies à retenir : celles qui ne figurent pas encore dans [connues] (comparaison sans accent ni casse), sans doublon entre elles, au libellé canonique.
/// Sert l'enrichissement des listes par une saisie libre (allergies, antécédents).
List<String> refNouvelles(Iterable<String> saisies, Iterable<String> connues) {
  final k = {for (final c in connues) refCle(c)};
  final sortie = <String>[];
  for (final s in saisies) {
    final l = refLibelleSaisi(s);
    if (l.isNotEmpty && k.add(refCle(l))) sortie.add(l);
  }
  return sortie;
}

/// Les natures de visite de médecine du travail AJOUTÉES (libellés libres) : un code stable dérivé du libellé (`autre-…`), car la nature saisie n'a pas d'acte tarifé.
String refCodeNature(Object? libelle) {
  final s = refCle(libelle).replaceAll(RegExp(r'[^a-z0-9]+'), '-').replaceAll(RegExp(r'^-+|-+$'), '');
  return 'autre-${s.isEmpty ? 'nature' : s}';
}

/// L'identifiant STABLE d'un élément : liste et clé du libellé (`ELR-allergies-penicilline`). Deux postes qui ajoutent ou amorcent le même élément écrivent la même fiche (jamais un doublon).
String refIdElement(String liste, Object? libelle) => 'ELR-$liste-${refCle(libelle).replaceAll(RegExp(r'[^a-z0-9]+'), '-').replaceAll(RegExp(r'^-+|-+$'), '')}';

/// La liste d'attente du paramètre [cle] (pour l'amorçage).
List<String> refGraine(String cle) => ListesReference.valeursA(cle, const [], '1970-01-01');
