/// BI-RADS (Configuration v2, 07/12/2026) : la classification des comptes rendus de MAMMOGRAPHIE et d'ÉCHOGRAPHIE MAMMAIRE.
///
/// Les catégories se tiennent dans la collection [colCategoriesBirads] (une fiche par modalité et par catégorie : code, libellé, conduite à tenir), remplie par
/// l'import du fichier de la clinique (jeu `birads`) ou par la graine ACR ci-dessous. La GRAINE ne porte que les catégories 0 à 6 de la norme publique de l'ACR
/// (American College of Radiology), sans conduite à tenir : elle est « à valider par le radiologue » et le dit à l'écran. Aucune sous-catégorie (4A, 4B, 4C) ni
/// recommandation n'est inventée : elles viennent du fichier importé. Fonctions PURES.
library;

import '../format/recherche.dart' show normaliser;
import '../parametres/parametres.dart' show adopteALInstallation;

/// La collection des catégories BI-RADS (configuration, famille R : la mère écrit). NOUVELLE collection : à déclarer dans la synchronisation.
const String colCategoriesBirads = 'categoriesBirads';

/// Les deux modalités qui portent une catégorie BI-RADS : identifiant → libellé.
const String biradsMammographie = 'mammographie';
const String biradsEchographieMammaire = 'echographie-mammaire';
const Map<String, String> biradsModalites = {
  biradsMammographie: 'Mammographie',
  biradsEchographieMammaire: 'Échographie mammaire',
};

/// La mention portée par toute catégorie semée par la graine, tant que le radiologue ne l'a pas relue. Validations du 08/12/2026 (registre VM-16) : la graine ACR est
/// ADOPTÉE par la Direction ; la relecture du radiologue (contresignature) reste à recueillir, catégorie par catégorie.
const String biradsMotifAValider = 'Adopté par la Direction, à contresigner par le radiologue';

/// La source affichée de la graine.
const String biradsSourceGraine = 'Catégories 0 à 6 de la classification BI-RADS de l’ACR (norme publique), semées sans conduite à tenir : adoptées par la Direction, à contresigner par le radiologue';

/// La MARQUE d'adoption de la graine (RD-N77) : aucune date écrite ; l'écran lit la date d'INSTALLATION (décision de l'utilisateur du 10/12/2026) et la passe à la mention
/// ([mentionAvecDateAdoption]).
const String biradsAdopteLe = adopteALInstallation;

/// LA GRAINE ACR : catégorie → libellé (norme publique, 5e édition). Aucune conduite à tenir : elle se saisit ou s'importe.
const List<(String, String)> biradsGraineAcr = [
  ('0', 'Évaluation incomplète : examen complémentaire nécessaire'),
  ('1', 'Négatif'),
  ('2', 'Bénin'),
  ('3', 'Probablement bénin'),
  ('4', 'Suspect'),
  ('5', 'Hautement évocateur de malignité'),
  ('6', 'Malignité prouvée par biopsie'),
];

/// Les fiches de la graine pour une modalité (à écrire dans [colCategoriesBirads] par le geste « Semer les catégories ACR »).
List<Map<String, Object?>> biradsFichesGraine(String modalite) => [
      for (final (code, libelle) in biradsGraineAcr)
        {'modalite': modalite, 'categorie': code, 'libelle': libelle, 'aValider': true, 'motifAValider': biradsMotifAValider, 'source': biradsSourceGraine},
    ];

/// La modalité BI-RADS d'un compte rendu : la mammographie, ou une échographie dont l'examen vise le sein (code ou libellé : « sein », « mammaire »). `null` : pas de BI-RADS.
String? biradsModaliteDe(String? modaliteImagerie, Map<String, Object?>? examen) {
  if (modaliteImagerie == 'mammographie') return biradsMammographie;
  if (modaliteImagerie != 'echographie' || examen == null) return null;
  final t = normaliser('${examen['code'] ?? ''} ${examen['label'] ?? ''} ${examen['libelle'] ?? ''}');
  return RegExp(r'sein|mammaire|mamm').hasMatch(t) ? biradsEchographieMammaire : null;
}

/// Une catégorie proposée au compte rendu.
class CategorieBirads {
  const CategorieBirads(this.code, this.libelle, {this.conduite = '', this.aValider = false});
  final String code;
  final String libelle;
  final String conduite;
  final bool aValider;

  /// Le libellé de la liste : « BI-RADS 4 — Suspect », suivi de « (à valider par le radiologue) » tant que la catégorie n'est pas relue.
  String get affichage => 'BI-RADS $code — $libelle${aValider ? ' (${biradsMotifAValider[0].toLowerCase()}${biradsMotifAValider.substring(1)})' : ''}';
}

/// L'ordre d'une catégorie : 0, 1, 2, 3, 4, 4A, 4B, 4C, 5, 6.
int _ordre(String code) {
  final m = RegExp(r'^(\d+)([A-Za-z]?)').firstMatch(code.trim());
  if (m == null) return 999;
  return int.parse(m[1]!) * 10 + (m[2]!.isEmpty ? 0 : m[2]!.toUpperCase().codeUnitAt(0) - 64);
}

/// LES CATÉGORIES PROPOSÉES au compte rendu de [modalite] : celles de la collection (actives), triées ; collection vide pour cette modalité : la GRAINE ACR, marquée « à valider ».
List<CategorieBirads> biradsCategories(Iterable<Map<String, Object?>> fiches, String modalite) {
  final tenues = [
    for (final f in fiches)
      if (f['modalite'] == modalite && f['statut'] != 'archive' && '${f['categorie'] ?? ''}'.trim().isNotEmpty)
        CategorieBirads('${f['categorie']}'.trim(), '${f['libelle'] ?? ''}'.trim(), conduite: '${f['conduite'] ?? ''}'.trim(), aValider: f['aValider'] == true)
  ]..sort((a, b) => _ordre(a.code).compareTo(_ordre(b.code)));
  if (tenues.isNotEmpty) return tenues;
  return [for (final (code, libelle) in biradsGraineAcr) CategorieBirads(code, libelle, aValider: true)];
}

/// Le code de catégorie est-il lisible : un chiffre de 0 à 6, suivi au plus d'une lettre (4A, 4B, 4C).
bool biradsCodeValide(Object? code) => RegExp(r'^[0-6][A-Ca-c]?$').hasMatch('${code ?? ''}'.trim());
