import 'package:flutter/material.dart';

import '../../core/config_poste.dart';
import 'stock_alertes.dart';
import 'stock_dashboard.dart';
import 'stock_lots.dart';
import 'stock_lot3.dart';
import 'stock_niveaux.dart';
import 'stock_produits.dart';
import 'mvt_inventaire.dart';
import 'mvt_inventaire_feuille.dart';
import 'mvt_mouvements.dart';
import 'mvt_pertes.dart';
import 'mvt_transferts.dart';
import 'points_stock.dart';
import 'points_ventes.dart';
import 'flux_dispensation.dart';
import 'flux_etiquetage.dart';
import 'flux_pharmacie.dart';

typedef ConstruireEcran = Widget Function(BuildContext contexte, ConfigPoste config);

/// Les écrans portés du module M6 : identifiant d'écran de la maquette → écran Flutter. Ce fichier est le SEUL point d'entrée du module dans
/// `registre.dart` ; on y ajoute une ligne par écran porté.
final Map<String, ConstruireEcran> ecransM6 = {
  'm6-dashboard': (c, cfg) => const EcranDashboardStock(),
  'm6-produits': (c, cfg) => const EcranProduitsStock(),
  'm6-stock-gros': (c, cfg) => const EcranNiveauStock.gros(),
  'm6-stock-detail': (c, cfg) => const EcranNiveauStock.detail(),
  'm6-lots': (c, cfg) => const EcranLotsStock(),
  // Lot 2 des écrans (Direction, 08/12/2026) : demandes des services (les dotations, lues), kits d'urgence, rappels de lots.
  'm6-demandes-services': (c, cfg) => const EcranDemandesServices(),
  'm6-kits-urgence': (c, cfg) => const EcranKitsUrgence(),
  'm6-rappels-lots': (c, cfg) => const EcranRappelsLots(),
  'm6-alertes': (c, cfg) => const EcranAlertesStock(),
  // Mouvements de stock : transferts multi-lignes, mouvements, inventaires et leur feuille, pertes (fichiers `mvt_*`).
  'm6-transferts': (c, cfg) => const EcranTransferts(),
  'm6-mouvements': (c, cfg) => const EcranMouvements(),
  'm6-inventaire': (c, cfg) => const EcranInventaires(),
  'm6-inventaire-feuille': (c, cfg) => const EcranInventaireFeuille(),
  'm6-pertes': (c, cfg) => const EcranPertes(),
  'm6-point-ventes': (_, __) => const EcranPointVentes(),
  'm6-point-stock': (_, __) => const EcranPointStock(),
  'm6-pharmacie-interne': (c, cfg) => const EcranPharmacieInterne(),
  'm6-pharmacie-externe': (c, cfg) => const EcranPharmacieExterne(),
  'm6-dispensation': (c, cfg) => const EcranDispensation(),
  'm6-etiquetage': (c, cfg) => const EcranEtiquetage(),
};
