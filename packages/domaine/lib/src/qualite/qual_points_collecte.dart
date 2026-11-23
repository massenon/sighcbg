/// LES POINTS DE COLLECTE DE LA SATISFACTION (décision AV de la Direction, 23/11/2026) : sept points d'où un patient peut être invité à répondre, RÉGLÉS EN BASE (paramètre
/// `qualite.pointsCollecteSatisfaction`, versionné par date) et jamais écrits dans un écran. Le réglage est une liste « identifiant:libellé » séparée par des points-virgules,
/// avec en option un troisième champ « identifiant:libellé:service » (le service que le point rattache ; sans lui, le point est son propre service) ; un identifiant stable ne se
/// renomme pas, le libellé s'affiche.
///
/// L'écran de collecte LIT ces points : la question « Où avez-vous été reçu ? » ([qualCodePoint]) est ajoutée au questionnaire de satisfaction des patients au moment de bâtir le
/// formulaire (guichet, page publique, lien en ligne), ses choix sont les libellés des points en vigueur. Les rapports de la Direction regroupent les réponses par point et par service.
library;

import '../format/recherche.dart' show normaliser;
import '../parametres/parametres_clinique.dart' show reglageTexteA;

/// La clé du paramètre dans le registre.
const String qualClePointsCollecte = 'qualite.pointsCollecteSatisfaction';

/// La semence : les sept points de la décision. Valeur de graine seulement (le paramètre en base fait foi).
const String qualPointsCollecteSemence =
    'accueil:Accueil;consultation:Consultation;laboratoire:Laboratoire;pharmacie:Pharmacie;maternite:Maternité;hospitalisation:Hospitalisation;sortie:Sortie';

/// Le code de la question « point de collecte » que le formulaire ajoute au questionnaire de satisfaction des patients.
const String qualCodePoint = 'Q_POINT';
const String qualLibellePoint = 'Où avez-vous été reçu ?';

/// Le point « non précisé » des rapports (réponse sans point, ou point retiré du réglage depuis).
const String qualPointNonPrecise = 'non_precise';

class QualPointCollecte {
  const QualPointCollecte(this.id, this.libelle, [this.service]);
  final String id;
  final String libelle;

  /// Le service rattaché ; `null` : le point est son propre service.
  final String? service;
  String get serviceLu => service == null || service!.isEmpty ? libelle : service!;
}

/// Les points EN VIGUEUR d'après la valeur lue en base : sans doublon d'identifiant, dans l'ordre ; une valeur illisible ou vide retombe sur la semence (jamais sur zéro point).
List<QualPointCollecte> qualPointsCollecte(Object? valeur) {
  List<QualPointCollecte> lire(String texte) {
    final out = <QualPointCollecte>[];
    for (final morceau in texte.split(';')) {
      final parts = morceau.split(':');
      final id = parts.first.trim();
      final libelle = parts.length > 1 ? parts[1].trim() : '';
      final service = parts.length > 2 ? parts.sublist(2).join(':').trim() : '';
      if (id.isEmpty || !RegExp(r'^[a-z0-9_]+$').hasMatch(id) || out.any((p) => p.id == id)) continue;
      out.add(QualPointCollecte(id, libelle.isEmpty ? id : libelle, service.isEmpty ? null : service));
    }
    return out;
  }

  final lus = valeur is String ? lire(valeur) : const <QualPointCollecte>[];
  return lus.isEmpty ? lire(qualPointsCollecteSemence) : lus;
}

/// Les points en vigueur à [date] d'après les versions datées du paramètre (collection `parametres`).
List<QualPointCollecte> qualPointsCollecteA(Iterable<Map<String, Object?>> fichesParametres, String date) =>
    qualPointsCollecte(reglageTexteA(fichesParametres, qualClePointsCollecte, date));

/// Le point d'une réponse d'après la valeur de la question [qualCodePoint] (le libellé affiché, ou l'identifiant) ; `null` : non précisé.
QualPointCollecte? qualPointDeReponse(Object? valeur, List<QualPointCollecte> points) {
  final v = normaliser('${valeur ?? ''}').trim();
  if (v.isEmpty) return null;
  for (final p in points) {
    if (normaliser(p.libelle).trim() == v || p.id == v) return p;
  }
  return null;
}

/// La PORTÉE d'une enquête : `patients` (la satisfaction), `personnel` (l'appréciation du personnel), `autre`. Le champ `portee` de la fiche ; à défaut, le modèle
/// d'origine `ENQ-SAT` est celui des patients.
String qualPorteeEnquete(Map<String, Object?>? enquete) {
  if (enquete == null) return 'autre';
  final p = '${enquete['portee'] ?? ''}';
  if (p == 'patients' || p == 'personnel') return p;
  return enquete['reference'] == 'ENQ-SAT' ? 'patients' : 'autre';
}

/// Les questions d'une enquête de satisfaction des patients AVEC la question du point de collecte (en tête). Les autres enquêtes restent telles quelles. Si le modèle porte déjà
/// la question [qualCodePoint], seuls ses choix sont remplacés par les points en vigueur. La question n'est ajoutée qu'au formulaire : elle ne s'écrit pas dans le modèle.
List<Map<String, Object?>> qualQuestionsAvecPoints(Map<String, Object?> enquete, List<QualPointCollecte> points) {
  final brut = [for (final q in (enquete['questions'] as List? ?? const [])) (q as Map).cast<String, Object?>()];
  if (qualPorteeEnquete(enquete) != 'patients' || points.isEmpty) return brut;
  final options = [for (final p in points) p.libelle];
  if (brut.any((q) => q['code'] == qualCodePoint)) {
    return [for (final q in brut) q['code'] == qualCodePoint ? {...q, 'type': 'choix', 'requis': false, 'options': options} : q];
  }
  return [
    {'code': qualCodePoint, 'libelle': qualLibellePoint, 'type': 'choix', 'requis': false, 'options': options},
    ...brut,
  ];
}

/// L'enquête telle que le formulaire la voit : le même modèle, ses questions complétées du point de collecte.
Map<String, Object?> qualEnqueteAvecPoints(Map<String, Object?> enquete, List<QualPointCollecte> points) => {...enquete, 'questions': qualQuestionsAvecPoints(enquete, points)};
