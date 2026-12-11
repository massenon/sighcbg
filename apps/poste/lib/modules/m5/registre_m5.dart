import 'package:flutter/material.dart';

import '../../core/config_poste.dart';
import 'cat_catalogue.dart';
import 'cat_reactifs.dart';
import 'cat_unites.dart';
import 'cat_valeurs.dart';
import 'dem_prelevement.dart';
import 'dem_registre.dart';
import 'dem_service.dart';
import 'labo_cq_soustraitance_ecrans.dart';
import 'res_comparatif.dart';
import 'res_impression.dart';
import 'res_resultats.dart';
import 'res_stats.dart';
import 'sang_banque.dart';
import 'sang_donneurs.dart';
import 'sang_stats.dart';

typedef ConstruireEcran = Widget Function(BuildContext contexte, ConfigPoste config);

/// Les écrans portés du module M5 : identifiant d'écran de la maquette → écran Flutter. Ce fichier est le SEUL point d'entrée du module dans
/// `registre.dart` ; on y ajoute une ligne par écran porté.
final Map<String, ConstruireEcran> ecransM5 = {
  // Demandes d'analyses (fichiers `dem_*`) : registre, vues par service, salle de prélèvement.
  'm5-demandes': (c, cfg) => const EcranDemandesAnalyses(),
  'm5-demandes-maternite': (c, cfg) => const EcranDemandesService.maternite(),
  'm5-demandes-hospitalisation': (c, cfg) => const EcranDemandesService.hospitalisation(),
  'm5-prelevement': (c, cfg) => const EcranPrelevement(),
  // Suite du lot 1 (Direction, 08/12/2026) : analyses sous-traitées et contrôle qualité.
  'm5-sous-traitance': (c, cfg) => const EcranSousTraitance(),
  'm5-controle-qualite': (c, cfg) => const EcranControleQualite(),
  // Le résultat d'analyse (fichiers `res_*`) : les deux verrous, l'impression filtrée par le règlement, le comparatif des antériorités, les statistiques.
  'm5-resultats': (c, cfg) => const EcranResultats(),
  'm5-impression-resultats': (c, cfg) => const EcranImpressionResultats(),
  'm5-resultats-comparatif': (c, cfg) => const EcranComparatifResultats(),
  'm5-stats': (c, cfg) => const EcranStatsLabo(),
  // Banque de sang et statistiques de réactifs (fichiers `sang_*`) : activité fermée à la clinique dans la maquette, écrans portés tels quels.
  'm5-reactifs-stats': (c, cfg) => const EcranStatsReactifs(),
  'm5-banque-sang': (c, cfg) => const EcranBanqueSang(),
  'm5-donneurs': (c, cfg) => const EcranDonneurs(),
  // Paramétrage du laboratoire (fichiers `cat_*`) : catalogue des analyses, unités, valeurs de référence, réactifs.
  'm5-catalogue': (c, cfg) => const EcranCatalogueAnalyses(),
  'm5-unites': (c, cfg) => const EcranUnitesLabo(),
  'm5-valeurs-reference': (c, cfg) => const EcranValeursReference(),
  'm5-reactifs': (c, cfg) => const EcranReactifsLabo(),
};
