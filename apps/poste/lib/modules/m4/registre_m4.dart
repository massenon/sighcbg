import 'package:flutter/material.dart';

import '../../core/config_poste.dart';
import 'mat_comptes_rendus.dart';
import 'mat_dossier.dart';
import 'mat_partogramme.dart';
import 'mat_registres.dart';
import 'mat_salle_naissance_ecrans.dart';
import 'mat_specification_ecrans.dart';
import 'mat_suivis.dart';

typedef ConstruireEcran = Widget Function(BuildContext contexte, ConfigPoste config);

/// Les écrans portés du module M4 : identifiant d'écran de la maquette → écran Flutter. Ce fichier est le SEUL point d'entrée du module dans
/// `registre.dart` ; on y ajoute une ligne par écran porté.
final Map<String, ConstruireEcran> ecransM4 = {
  'm4-maternite': (c, cfg) => const EcranSuiviMaternite(),
  'm4-accouchements': (c, cfg) => const EcranAccouchements(),
  'm4-naissances': (c, cfg) => const EcranNaissances(),
  'm4-dossier-bebe': (c, cfg) => const EcranDossierBebe(),
  'm4-partogramme': (c, cfg) => const EcranPartogramme(),
  'm4-dossier-obstetrical': (c, cfg) => const EcranDossierObstetrical(),
  'm4-dossier-obstetrical-nouveau': (c, cfg) => const EcranDossierObstetricalNouveau(),
  'm4-comptes-rendus': (c, cfg) => const EcranComptesRendusMaternite(),
  'm4-deces': (c, cfg) => const EcranDeces(),
  'm4-cpn': (c, cfg) => const EcranCpn(),
  'm4-cpon': (c, cfg) => const EcranCpon(),
  'm4-planification': (c, cfg) => const EcranPlanification(),
  'm4-sonu': (c, cfg) => const EcranSonu(),
  'm4-ptme': (c, cfg) => const EcranPtme(),
  'm4-soins-curatifs': (c, cfg) => const EcranSoinsCuratifs(),
  // Spécification Maternité (Direction, 08/12/2026) : écrans ajoutés (droits dérivés, `DonneesNavigation.ecransAjoutes`).
  'm4-demande-imagerie': (c, cfg) => const EcranDemandeImagerieMaternite(),
  'm4-hospitalisation': (c, cfg) => const EcranHospitalisationMaternite(),
  'm4-suites-couches': (c, cfg) => const EcranSuitesCouches(),
  'm4-avortements': (c, cfg) => const EcranAvortements(),
  'm4-saa': (c, cfg) => const EcranSoinsApresAvortement(),
  // Lot 1 (Direction, 08/12/2026, nuit) : tableau de la salle de naissance (lecture seule) et vaccination du nouveau-né.
  'm4-salle-naissance': (c, cfg) => const EcranSalleNaissance(),
  'm4-vaccination-nouveau-ne': (c, cfg) => const EcranVaccinationNouveauNe(),
};
