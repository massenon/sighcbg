import 'package:flutter/material.dart';

import '../../core/config_poste.dart';
import 'ecran_fiche.dart';
import 'fiche_prescripteur.dart';
import 'fiches.dart';

typedef ConstruireEcran = Widget Function(BuildContext contexte, ConfigPoste config);

/// LES FICHES OUVERTES PAR LA RECHERCHE GLOBALE (Direction, 23/11/2026) : une entrée par écran de fiche ajouté (`DonneesNavigation.ecransAjoutes`).
final Map<String, ConstruireEcran> ecransFICHES = {
  for (final e in defsFiches.entries) e.key: (c, cfg) => e.key == defPrescripteurFiche.ecran ? EcranFichePrescripteur(e.value) : EcranFicheParId(e.value),
};
