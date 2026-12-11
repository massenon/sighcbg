import 'package:flutter/material.dart';

import '../../core/config_poste.dart';
import 'dons_gratuites.dart';
import 'fonds_donateurs.dart';
import 'stats_dotations.dart';

typedef ConstruireEcran = Widget Function(BuildContext contexte, ConfigPoste config);

/// Les écrans des Dotations & action sociale (Direction, 08/12/2026) : identifiant d'écran → écran Flutter. Module technique M8 (rangée secondaire du ruban « Assurance » depuis
/// le 08/12/2026 au soir) ; ce fichier est le SEUL point d'entrée de ces écrans dans `registre.dart`.
final Map<String, ConstruireEcran> ecransDot = {
  'm8-dotations-fonds': (c, cfg) => const EcranFondsDonateurs(),
  'm8-dons-gratuites': (c, cfg) => const EcranDonsGratuites(),
  // Statistiques des dotations & action sociale (08/12/2026 au soir) : ruban Pilotage, lecture seule.
  'pil-stats-dotations': (c, cfg) => const EcranStatsDotations(),
};
