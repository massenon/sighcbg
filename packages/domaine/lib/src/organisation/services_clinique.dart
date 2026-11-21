/// LES SERVICES DE LA CLINIQUE : UNE SEULE source de vérité et UNE seule fonction pour tous les champs « Service » (24/11/2026 : la Direction voyait, à « Nouvelle action du plan »,
/// « DIRECTION » ET « Direction », « Comptabilité » ET « COMPTABILITÉ » ; les autres écrans ne proposaient pas les mêmes valeurs).
///
/// SOURCE : la collection d'organisation `secteurs` (écran « Organisation » de la configuration clinique, administrable) ET les spécialités ACTIVES (`specialites`) : créer une spécialité la
/// fait paraître comme service, l'archiver la retire des choix, sans rien écrire ni dupliquer. Aucune liste de services n'est écrite dans le code (cliquet : `services_en_dur_test.dart`).
///
/// RÈGLES : comparaison insensible à la casse, aux accents et aux espaces multiples (« MÉDECINE GÉNÉRALE » = « Médecine générale ») ; un seul libellé par service, en casse normale (une
/// variante déjà en casse normale l'emporte sur la variante en capitales, sinon les capitales sont rabattues) ; tri français. Une fiche déjà saisie avec une ancienne valeur reste lisible :
/// [ServicesClinique.avecValeurs] ajoute les valeurs existantes qu'aucun service ne reconnaît. Rien n'est supprimé (RG-14).
library;

import '../format/recherche.dart';

/// La clé de comparaison d'un service : sans casse, sans accents, sans ponctuation de séparation ni espaces multiples.
String cleDeService(Object? libelle) => normaliser(libelle).replaceAll(RegExp(r'[\s\-_/]+'), ' ').trim();

/// Vrai quand le libellé est écrit tout en capitales (au moins deux lettres, aucune minuscule).
bool _toutEnCapitales(String s) {
  final lettres = s.runes.map(String.fromCharCode).where((c) => c.toLowerCase() != c.toUpperCase()).toList();
  return lettres.length >= 2 && lettres.every((c) => c == c.toUpperCase());
}

/// Le libellé affiché d'un service : tel quel en casse normale ; tout en capitales, il est rabattu (« MÉDECINE GÉNÉRALE » → « Médecine générale »). Un sigle d'un seul mot de quatre lettres
/// au plus (« RH », « DAF ») reste en capitales.
String libelleDeService(Object? brut) {
  final s = '$brut'.trim().replaceAll(RegExp(r'\s+'), ' ');
  if (s.isEmpty || !_toutEnCapitales(s)) return s;
  if (!s.contains(' ') && s.runes.length <= 4) return s;
  final bas = s.toLowerCase();
  return bas.substring(0, 1).toUpperCase() + bas.substring(1);
}

/// LA fonction partagée : les libellés de service sans doublon, en casse normale, triés, tirés de [secteurs] (l'organisation) et de [specialites] (celles qui ne sont pas archivées).
/// [supplementaires] : des valeurs déjà portées par des fiches (elles restent lisibles) ; elles ne créent jamais de doublon.
List<String> servicesDeLaClinique({
  Iterable<Map<String, Object?>> secteurs = const [],
  Iterable<Map<String, Object?>> specialites = const [],
  Iterable<Object?> supplementaires = const [],
}) {
  final groupes = <String, List<String>>{};
  void ajouter(Object? brut) {
    final s = '${brut ?? ''}'.trim().replaceAll(RegExp(r'\s+'), ' ');
    final k = cleDeService(s);
    if (k.isEmpty) return;
    (groupes[k] ??= []).add(s);
  }

  for (final f in secteurs) {
    if (f['statut'] == 'archive') continue;
    ajouter(f['libelle']);
  }
  for (final f in specialites) {
    if (f['statut'] == 'archive') continue;
    ajouter(f['libelle']);
  }
  for (final v in supplementaires) {
    ajouter(v);
  }
  final out = <String>[
    for (final variantes in groupes.values)
      libelleDeService(variantes.firstWhere((v) => !_toutEnCapitales(v), orElse: () => variantes.first)),
  ];
  out.sort(comparerNaturel);
  return out;
}

/// Le registre de processus (comme `ListesReference`) : le poste branche les deux collections à la création du magasin ; sans branchement (domaine seul), aucun service.
class ServicesClinique {
  ServicesClinique._();

  static Iterable<Map<String, Object?>> Function()? _secteurs;
  static Iterable<Map<String, Object?>> Function()? _specialites;

  static void brancher(Iterable<Map<String, Object?>> Function() secteurs, Iterable<Map<String, Object?>> Function() specialites) {
    _secteurs = secteurs;
    _specialites = specialites;
  }

  static void debrancher() {
    _secteurs = null;
    _specialites = null;
  }

  /// Les services en vigueur (sans doublon, casse normale, triés).
  static List<String> libelles() => servicesDeLaClinique(secteurs: _secteurs?.call() ?? const [], specialites: _specialites?.call() ?? const []);

  /// Les services en vigueur ET les valeurs déjà portées par des fiches ([existantes]) : une ancienne valeur n'est jamais perdue de la sélection.
  static List<String> avecValeurs(Iterable<Object?> existantes) =>
      servicesDeLaClinique(secteurs: _secteurs?.call() ?? const [], specialites: _specialites?.call() ?? const [], supplementaires: existantes);

  /// Le libellé affiché d'une valeur de service enregistrée (casse normale) ; le service reconnu garde son libellé en vigueur.
  static String libelleAffiche(Object? valeur) {
    final k = cleDeService(valeur);
    if (k.isEmpty) return '${valeur ?? ''}';
    for (final s in libelles()) {
      if (cleDeService(s) == k) return s;
    }
    return libelleDeService(valeur);
  }

  /// Vrai quand [valeur] désigne le même service que [autre] (casse, accents et espaces ignorés) : pour les filtres sur des fiches anciennes.
  static bool memeService(Object? valeur, Object? autre) => cleDeService(valeur) == cleDeService(autre);
}
