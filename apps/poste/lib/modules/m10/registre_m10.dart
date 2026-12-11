import 'package:flutter/material.dart';

import '../../core/config_poste.dart';
import '../../core/donnees_navigation.dart' show DonneesNavigation;
import 'rha_affectations.dart';
import 'rha_conges.dart';
import 'rha_contrats.dart';
import 'rha_dashboard.dart';
import 'rha_fiches_poste.dart';
import 'rha_missions.dart';
import 'rha_personnel.dart';
import 'rha_grille_salariale.dart';
import 'rha_prestataires.dart';
import 'rha_profil.dart';
import 'rha_remuneration.dart';
import 'rhb_evaluations.dart';
import 'rhb_planning.dart';
import 'rhb_presences.dart';
import 'rhb_propositions.dart';
import 'rhd_mes.dart';
import 'rhb_primes.dart';
import 'rhb_sanctions.dart';
import 'rhb_stats_gardes.dart';
import 'rhb_stats_permanences.dart';
import 'rhb_stats_presence.dart';
import 'rhc_assurance_m10.dart';
import 'rhc_assurance_personnel.dart';
import 'dechets_biomedicaux.dart';
import 'rhc_badges.dart';
import 'rhc_badges_impression.dart';
import 'rhc_badges_modeles.dart';
import 'rhc_badges_verification.dart';
import 'rhc_evenements.dart';
import 'rhc_participations.dart';
import 'rhc_securite_entretien.dart';

typedef ConstruireEcran = Widget Function(BuildContext contexte, ConfigPoste config);

/// Les écrans portés du module M10 : identifiant d'écran de la maquette → écran Flutter. Ce fichier est le SEUL point d'entrée du module dans
/// `registre.dart` ; on y ajoute une ligne par écran porté.
final Map<String, ConstruireEcran> ecransM10 = {
  'm10-fiches-poste': (c, cfg) => const EcranFichesPoste(),
  'm10-dashboard': (c, cfg) => const EcranDashboardRh(),
  'm10-personnel': (c, cfg) => const EcranPersonnel(),
  'm10-employe-profil': (c, cfg) => const EcranProfilEmploye(),
  'm10-contrats': (c, cfg) => const EcranContrats(),
  'm10-conges': (c, cfg) => const EcranConges(),
  'm10-missions': (c, cfg) => const EcranMissions(),
  'm10-prestataires': (c, cfg) => const EcranPrestataires(),
  'm10-planning': (c, cfg) => const EcranPlanning(),
  'm10-presences': (c, cfg) => const EcranPresences(),
  'm10-propositions-planning': (c, cfg) => const EcranPropositionsPlanning(),
  'm10-mes': (c, cfg) => const EcranMes(),
  'm10-evaluations': (c, cfg) => const EcranEvaluations(),
  'm10-sanctions': (c, cfg) => const EcranSanctions(),
  'm10-primes': (c, cfg) => const EcranPrimes(),
  'm10-stats-gardes': (c, cfg) => const EcranStatsGardes(),
  'm10-stats-permanences': (c, cfg) => const EcranStatsPermanences(),
  'm10-stats-presence': (c, cfg) => const EcranStatsPresence(),
  'm10-badges': (c, cfg) => const EcranBadges(),
  'm10-badges-verification': (c, cfg) => const EcranBadgesVerification(),
  'm10-badges-modeles': (c, cfg) => const EcranBadgesModeles(),
  'm10-badges-impression': (c, cfg) => const EcranBadgesImpression(),
  'm10-evenements': (c, cfg) => const EcranEvenements(),
  'm10-participations': (c, cfg) => const EcranParticipations(),
  'm10-assurance-personnel': (c, cfg) => const EcranAssurancePersonnel(),
  'm10-securite-entretien': (c, cfg) => const EcranSecuriteEntretien(),
  DonneesNavigation.ecranDechetsBiomedicaux: (c, cfg) => const EcranDechetsBiomedicaux(),
  // Module RH, lot 3 (24/11/2026) : « Affectation de poste » (registre, organigramme des postes), rangée « Affectations et carrière » du ruban RH.
  DonneesNavigation.ecranAffectations: (c, cfg) => const EcranAffectations(),
  // Module RH, lot 4 (24/11/2026) : « Propositions à valider » (rémunérations) et « Grille salariale », même rangée.
  DonneesNavigation.ecranRemunerationsAValider: (c, cfg) => const EcranRemunerationsAValider(),
  DonneesNavigation.ecranGrilleSalariale: (c, cfg) => const EcranGrilleSalariale(),
  // Assurance du personnel (M10, Direction, 06/12/2026) : tableau de bord et suivi, répertoire, fiche agent et famille, émission et registre des bons (non fiscalisés).
  // 08/12/2026 : le tableau de bord est FONDU dans « Assurance du personnel » ; son identifiant reste un alias de l'écran fusionné (`DonneesNavigation.ecransFusionnes`).
  DonneesNavigation.ecranAssuranceTableau: (c, cfg) => const EcranAssurancePersonnel(),
  DonneesNavigation.ecranAssuranceRepertoire: (c, cfg) => const EcranAssuranceRepertoire(),
  DonneesNavigation.ecranAssuranceFiche: (c, cfg) => const EcranAssuranceFiche(),
  DonneesNavigation.ecranAssuranceBons: (c, cfg) => const EcranAssuranceBons(),
  DonneesNavigation.ecranAssuranceVerifierBon: (c, cfg) => const EcranVerifierBonM10(),
};
