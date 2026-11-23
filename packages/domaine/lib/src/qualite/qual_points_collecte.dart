/// LES POINTS DE COLLECTE DE LA SATISFACTION (décision AV de la Direction, 23/11/2026) : sept points d'où un patient peut être invité à répondre, RÉGLÉS EN BASE (paramètre
/// `qualite.pointsCollecteSatisfaction`, versionné par date) et jamais écrits dans un écran. Le réglage est une liste « identifiant:libellé » séparée par des points-virgules ;
/// un identifiant stable ne se renomme pas, le libellé s'affiche. L'appréciation du personnel par catégorie reste à porter (non faite ici).
library;

/// La clé du paramètre dans le registre.
const String qualClePointsCollecte = 'qualite.pointsCollecteSatisfaction';

/// La semence : les sept points de la décision. Valeur de graine seulement (le paramètre en base fait foi).
const String qualPointsCollecteSemence =
    'accueil:Accueil;consultation:Consultation;laboratoire:Laboratoire;pharmacie:Pharmacie;maternite:Maternité;hospitalisation:Hospitalisation;sortie:Sortie';

class QualPointCollecte {
  const QualPointCollecte(this.id, this.libelle);
  final String id;
  final String libelle;
}

/// Les points EN VIGUEUR d'après la valeur lue en base : sans doublon d'identifiant, dans l'ordre ; une valeur illisible ou vide retombe sur la semence (jamais sur zéro point).
List<QualPointCollecte> qualPointsCollecte(Object? valeur) {
  List<QualPointCollecte> lire(String texte) {
    final out = <QualPointCollecte>[];
    for (final morceau in texte.split(';')) {
      final i = morceau.indexOf(':');
      final id = (i < 0 ? morceau : morceau.substring(0, i)).trim();
      final libelle = (i < 0 ? '' : morceau.substring(i + 1)).trim();
      if (id.isEmpty || !RegExp(r'^[a-z0-9_]+$').hasMatch(id) || out.any((p) => p.id == id)) continue;
      out.add(QualPointCollecte(id, libelle.isEmpty ? id : libelle));
    }
    return out;
  }

  final lus = valeur is String ? lire(valeur) : const <QualPointCollecte>[];
  return lus.isEmpty ? lire(qualPointsCollecteSemence) : lus;
}
