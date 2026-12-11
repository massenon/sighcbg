import 'package:flutter/material.dart';

import '../../core/config_poste.dart';
import 'cpa_dashboard.dart';
import 'cpa_balance.dart';
import 'cpa_depenses.dart';
import 'cpa_ecritures.dart';
import 'cpa_grand_livre.dart';
import 'cpa_journaux.dart';
import 'cpa_plan_comptable.dart';
import 'cpb_analytique.dart';
import 'cpb_banques.dart';
import 'cpb_budgets.dart';
import 'cpb_feuillets.dart';
import 'cpb_immobilisations.dart';
import 'cpb_seuil.dart';
import 'cpc_baseline.dart';
import 'cpc_bfr.dart';
import 'cpc_cloture.dart';
import 'compta_lot3.dart';
import 'cpc_cout_activite.dart';
import 'cpc_etats.dart';
import 'cpc_echeances.dart';
import 'cpc_ouverture.dart';
import 'cpe_liasse_import.dart';
import 'cpf_documents_numerises.dart';
import 'cpd_aib.dart';

typedef ConstruireEcran = Widget Function(BuildContext contexte, ConfigPoste config);

/// Les écrans portés du module M12 : identifiant d'écran de la maquette → écran Flutter. Ce fichier est le SEUL point d'entrée du module dans
/// `registre.dart` ; on y ajoute une ligne par écran porté.
final Map<String, ConstruireEcran> ecransM12 = {
  'm12-dashboard': (c, cfg) => const EcranDashboardCompta(),
  'm12-plan-comptable': (c, cfg) => const EcranPlanComptable(),
  'm12-journaux': (c, cfg) => const EcranJournaux(),
  'm12-ecritures': (c, cfg) => const EcranEcritures(),
  'm12-depenses': (c, cfg) => const EcranDepenses(),
  'm12-grand-livre': (c, cfg) => const EcranGrandLivre(),
  'm12-balance': (c, cfg) => const EcranBalance(),
  'm12-analytique': (c, cfg) => const EcranAnalytique(),
  'm12-budgets': (c, cfg) => const EcranBudgets(),
  'm12-immobilisations': (c, cfg) => const EcranImmobilisations(),
  'm12-banques': (c, cfg) => const EcranBanques(),
  'm12-compte-resultat': (c, cfg) => const EcranCompteResultat(),
  'm12-flux-tresorerie': (c, cfg) => const EcranFluxTresorerie(),
  'm12-seuil-rentabilite': (c, cfg) => const EcranSeuilRentabilite(),
  'm12-cloture': (c, cfg) => const EcranCloture(),
  // Lot 2 des écrans (Direction, 08/12/2026) : rapprochement MECeF ↔ comptabilité (rangé au méga-menu MECeF), comptes de tiers, clôture mensuelle, export comptable.
  'mecef-rapprochement-compta': (c, cfg) => const EcranRapprochementMecefCompta(),
  'm12-comptes-tiers': (c, cfg) => const EcranComptesTiers(),
  'm12-cloture-mensuelle': (c, cfg) => const EcranClotureMensuelle(),
  'm12-export-comptable': (c, cfg) => const EcranExportComptable(),
  'm12-ouverture': (c, cfg) => const EcranOuverture(),
  'm12-echeances': (c, cfg) => const EcranEcheances(),
  'm12-aib': (c, cfg) => EcranAib(estMere: cfg.estMere),
  'm12-baseline-2025': (c, cfg) => const EcranBaseline2025(),
  'm12-bfr': (c, cfg) => const EcranBfr(),
  'm12-etats-financiers': (c, cfg) => const EcranEtatsFinanciers(),
  'm12-cout-activite': (c, cfg) => const EcranCoutActivite(),
  'm12-liasse-import': (c, cfg) => const EcranLiasseImport(),
  // « Documents comptables numérisés » (Direction, 01/12/2026) : écran ajouté au ruban par `DonneesNavigation.adapterManifeste` (droits composés).
  'm12-documents-numerises': (c, cfg) => const EcranDocumentsComptables(),
};
