import 'package:flutter/material.dart';

import '../../core/config_poste.dart';
import 'cfa_natures.dart';
import 'cfa_identite.dart';
import 'cfa_imagerie.dart';
import 'cfa_organisation.dart';
import 'cfa_pieces.dart';
import 'cfa_rappels.dart';
import 'cfg_catalogue.dart';
import 'cft_tarifs.dart';
import 'cfb_centres.dart';
import 'cfb_compte.dart';
import 'cfb_fiscal.dart';
import 'cfb_modules.dart';
import 'cfb_notifications.dart';
import 'cfb_regles.dart';
import 'cfb_systeme.dart';
import 'cfg_base_portable.dart';
import 'cfg_fiches_aide.dart';
import 'cfg_operateurs_gsm.dart';
import 'cfg_pair.dart';
import 'cfg_validations_aib.dart';
import 'cfg_smtp.dart';

typedef ConstruireEcran = Widget Function(BuildContext contexte, ConfigPoste config);

/// Les écrans portés du module CFG (configuration de la clinique) : identifiant d'écran de la maquette → écran Flutter. Ce fichier est le SEUL point
/// d'entrée du module dans `registre.dart` ; on y ajoute une ligne par écran porté.
final Map<String, ConstruireEcran> ecransCFG = {
  'cfg-organisation': (c, cfg) => const EcranOrganisation(),
  'cfg-tarifs': (c, cfg) => const EcranTarifsEtPrix(),
  'cfg-catalogue': (c, cfg) => const EcranCatalogueTarifaire(),
  'cfg-branding': (c, cfg) => const EcranBranding(),
  'cfg-entetes': (c, cfg) => const EcranEntetes(),
  'cfg-types-piece': (c, cfg) => const EcranTypesPiece(),
  'cfg-certificats': (c, cfg) => const EcranCertificats(),
  'cfg-rappels': (c, cfg) => const EcranRappels(),
  'cfg-imagerie-catalogue': (c, cfg) => const EcranImagerieCatalogue(),
  'cfg-natures-facture': (c, cfg) => const EcranNaturesFacture(),
  // CFG (B)
  'cfg-centres-couts': (c, cfg) => const EcranCentresCouts(),
  'cfg-regles': (c, cfg) => const EcranRegles(),
  'cfg-fiscalite': (c, cfg) => const EcranFiscalite(),
  'cfg-comptabilite': (c, cfg) => const EcranComptabilite(),
  'cfg-notifications': (c, cfg) => const EcranNotifications(),
  'cfg-compte': (c, cfg) => const EcranCompte(),
  'cfg-modules': (c, cfg) => const EcranModules(),
  'cfg-systeme': (c, cfg) => EcranSysteme(estMere: cfg.estMere),
  'cfg-pair': (c, cfg) => const EcranPair(),
  'cfg-smtp': (c, cfg) => const EcranSmtp(),
  'cfg-base-portable': (c, cfg) => const EcranBasePortable(),
  'cfg-validations-aib': (c, cfg) => const EcranValidationsAib(),
  'cfg-fiches-aide': (c, cfg) => const EcranFichesAide(),
  // Les opérateurs GSM du Mobile Money (Direction, 21/11/2026) : écran ajouté au ruban par `DonneesNavigation.adapterManifeste`.
  'cfg-operateurs-gsm': (c, cfg) => const EcranOperateursGsm(),
};
