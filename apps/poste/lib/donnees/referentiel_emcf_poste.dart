import 'package:flutter/foundation.dart' show VoidCallback;
import 'package:sigh_domaine/sigh_domaine.dart' as d;

import 'magasin.dart';

/// ENREGISTRER UNE NOUVELLE VERSION DU RÉFÉRENTIEL e-MCF (décision de l'utilisateur, 10/12/2026 : la carte devient modifiable). La version est une NOUVELLE fiche datée de la
/// collection `referentielsEmcf` (configuration de la clinique, diffusée par la mère) : une version écrite ne se réécrit jamais. Une version ACTIVE déjà datée du même jour d'effet est
/// ARCHIVÉE (RG-14 : jamais supprimée), pour qu'une seule version s'applique à une date. Chaque enregistrement est journalisé (RG-12) avec son motif et son auteur.
/// Rend la fonction qui défait l'enregistrement (la nouvelle version archivée, l'ancienne restaurée).
VoidCallback enregistrerReferentielEmcf(Magasin m, d.ReferentielEmcf version, {required String motif, required String auteur, required DateTime maintenant}) {
  final col = m.collection(d.mecefCollectionReferentiel);
  final annulations = <VoidCallback>[];
  for (final f in col.actives.toList()) {
    if ('${f['dateEffet'] ?? ''}' == version.dateEffet) annulations.add(col.archiver(f['id']));
  }
  // L'identifiant est attribué par la collection (`inserer`), jamais fabriqué ici.
  final fiche = {
    ...version.toFiche(id: '', origine: 'saisie')..remove('id'),
    'motif': motif.trim(),
    'saisiPar': auteur,
    'saisiLe': maintenant.toIso8601String(),
  };
  final r = col.inserer(fiche);
  annulations.add(r.annuler);
  m.journaliser('Référentiel e-MCF : nouvelle version', 'MECEF', 'Référentiel e-MCF', version.dateEffet, null, {
    'dateEffet': version.dateEffet,
    'source': version.source,
    if (motif.trim().isNotEmpty) 'motif': motif.trim(),
    for (final k in d.mecefListesReferentiel.keys) k: version.liste(k).map((e) => e.code).join(', '),
  });
  return () {
    for (final u in annulations.reversed) {
      u();
    }
  };
}
