import 'package:sigh_poste/donnees/magasin.dart';

/// ÉCART VOULU (Direction, 06/12/2026 : les soins du personnel sont gratuits et hors comptabilité). La maquette comptait la part prise en charge du personnel
/// (`partPersonnel`) dans le chiffre d'affaires ; le logiciel ne la compte plus. Les écrans rejoués sur les vecteurs de la maquette le sont sur des pièces dont cette part est
/// RETIRÉE (le total de la pièce ne change pas) : ils continuent ainsi de vérifier tout le reste. La règle nouvelle a ses propres essais
/// (`m8_prises_en_charge_personnel_test.dart`, et `prise_en_charge_personnel_test.dart` au domaine).
Magasin commeLaMaquette(Magasin m) {
  final c = m.collection('factures');
  c.remplacerContenu([
    for (final f in c.toutes)
      {
        ...f,
        if (f.containsKey('partPersonnel')) 'partPersonnel': 0,
        if (f['lignes'] is List)
          'lignes': [
            for (final l in f['lignes'] as List)
              if (l is Map && l['partPersonnel'] is num) {...l, 'partPersonnel': 0} else l
          ],
      }
  ]);
  return m;
}
