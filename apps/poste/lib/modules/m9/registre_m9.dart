import 'package:flutter/material.dart';

import '../../core/config_poste.dart';
import 'assurance_lot3.dart';
import 'assures.dart';
import 'compagnies.dart';
import 'conventions.dart';
import 'creances.dart';
import 'encaissements_assureurs.dart';
import 'rejets_contestations.dart';
import 'facture_mere.dart';
import 'historique.dart';
import 'prises_en_charge.dart';
import 'releve.dart';
import 'relances.dart';
import 'tableau_bord.dart';

typedef ConstruireEcran = Widget Function(BuildContext contexte, ConfigPoste config);

/// Les écrans portés du module M9 : identifiant d'écran de la maquette → écran Flutter. Ce fichier est le SEUL point d'entrée du module dans
/// `registre.dart` ; on y ajoute une ligne par écran porté.
final Map<String, ConstruireEcran> ecransM9 = {
  'm9-dashboard': (c, cfg) => const EcranDashboardAssurances(),
  'm9-compagnies': (c, cfg) => const EcranCompagnies(),
  'm9-assures': (c, cfg) => const EcranAssures(),
  'm9-conventions': (c, cfg) => const EcranConventions(),
  'm9-prises-en-charge': (c, cfg) => const EcranPrisesEnCharge(),
  'm9-historique': (c, cfg) => const EcranHistoriqueAssureur(),
  // Lot 2 des écrans (Direction, 08/12/2026) : accords préalables (le registre des bons, lu), extrait de compte assureur, statistiques des assurances (rangées au Pilotage).
  'm9-accords-prealables': (c, cfg) => const EcranAccordsPrealables(),
  'm9-extrait-compte': (c, cfg) => const EcranExtraitCompteAssureur(),
  'pil-stats-assurances': (c, cfg) => const EcranStatsAssurances(),
  'm9-creances': (c, cfg) => const EcranCreances(),
  'm9-relances': (c, cfg) => const EcranRelances(),
  'm9-factures-assureur': (c, cfg) => const EcranReleveAssureur(),
  'm9-facture-mere': (c, cfg) => const EcranFactureMere(),
  // Direction, 08/12/2026 : écrans ajoutés au manifeste par le poste (`DonneesNavigation.ecransAjoutes`, droits dérivés de « Créances »).
  'm9-rejets': (c, cfg) => const EcranRejetsContestations(),
  'm9-encaissements': (c, cfg) => const EcranEncaissementsAssureurs(),
};
