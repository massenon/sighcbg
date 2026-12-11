/// ÉCART VOULU (Direction, 06/12/2026 : les soins du personnel sont gratuits et hors comptabilité). La maquette comptait la part prise en charge du personnel
/// (`partPersonnel`) dans le chiffre d'affaires ; le logiciel ne la compte plus ([montantImputeDeLaPiece]). Les vecteurs exportés de la maquette restent rejoués, sur des pièces
/// dont cette part est RETIRÉE (le total de la pièce ne change pas) : ils continuent ainsi de vérifier tout le reste du calcul. La règle nouvelle a ses propres vecteurs
/// (`test/vecteurs/prise_en_charge_personnel.json`).
library;

List<Map<String, Object?>> piecesCommeLaMaquette(Iterable<Map<String, Object?>> pieces) => [
      for (final f in pieces)
        {
          ...f,
          if (f.containsKey('partPersonnel')) 'partPersonnel': 0,
          if (f['lignes'] is List)
            'lignes': [
              for (final l in f['lignes'] as List)
                if (l is Map && l['partPersonnel'] is num) {...l, 'partPersonnel': 0} else l
            ],
        }
    ];
