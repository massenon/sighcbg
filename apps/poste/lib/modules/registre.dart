import 'package:flutter/material.dart';

import '../core/config_poste.dart';
import '../core/controleur_poste.dart';
import '../mere/client_mere.dart';
import '../mere/console.dart';
import 'auth/registre_auth.dart';
import 'cfg/registre_cfg.dart';
import 'dash/registre_dash.dart';
import 'fiches/registre_fiches.dart';
import 'ged/registre_ged.dart';
import 'm1/registre_m1.dart';
import 'm10/registre_m10.dart';
import 'm11/registre_m11.dart';
import 'm12/registre_m12.dart';
import 'm13/registre_m13.dart';
import 'm14/registre_m14.dart';
import 'imp/registre_imp.dart';
import 'm9/registre_m9.dart';
import 'dot/registre_dot.dart';
import 'mere/mrb_source.dart' show mrbClientMere;
import 'mere/mrc_commun.dart' show Mrc;
import 'mere/registre_mere.dart';
import 'pil/registre_pil.dart';
import 'rls/registre_rls.dart';
import 'rap/registre_rap.dart';
import 'm2/registre_m2.dart';
import 'm3/registre_m3.dart';
import 'm4/registre_m4.dart';
import 'm8/caisse_lot1.dart';
import 'm5/registre_m5.dart';
import 'm6/registre_m6.dart';
import 'm7/registre_m7.dart';
import 'mecef/ecrans.dart';
import 'm8/avoirs.dart';
import 'm8/bons_decaissement.dart';
import 'm8/caisse.dart';
import 'm8/dashboard.dart';
import 'm8/etat_caisse_modalite.dart';
import 'm8/factures_tiers.dart';
import 'm8/rapprochement_mobile_money.dart';
import 'm8/session_ecrans.dart';
import 'm8/credits_patients.dart';
import 'm8/parametres_caisse.dart';
import 'm8/facturation.dart';
import 'm8/factures.dart';
import 'm8/operations.dart';
import 'm8/paiements.dart';
import 'm8/proforma.dart';
import 'm8/prises_en_charge_personnel.dart';
import 'm8/recettes.dart';
import 'm8/remboursements.dart';
import '../shell/ecran_fusion_onglets.dart';
import 'm8/reliquats.dart';
import '../shell/ecran_hub.dart';
import '../sync/etat_sync.dart';
import 'reglages_poste.dart';

typedef ConstruireEcran = Widget Function(
    BuildContext contexte, ConfigPoste config);

// Qui administre la mère (la console « DAF/admin » du 29/10/2026) : le geste réservé `systeme_administrer` (origine : la DAF et l'administrateur), jamais une liste de rôles.

/// LES ÉCRANS PORTÉS : identifiant d'écran de la maquette → écran Flutter. Tout écran du manifeste qui n'est pas ici
/// s'affiche comme « à porter » avec sa tranche — la navigation est complète dès le premier jour, et la parité se MESURE
/// (nombre d'identifiants présents ici / nombre d'écrans du manifeste).
///
/// Les droits ne sont PAS décidés ici : le ruban n'affiche que ce que la matrice RBAC ouvre au rôle.
Map<String, ConstruireEcran> ecransPortes(
    {ControleurPoste? controleur, ClientMere? client, SourceEtatSync? etatSync}) {
  // Le lot (b) de la console mère lit le service par ce client (voir mere/mrb_source.dart).
  mrbClientMere = client;
  Widget console(SectionMere s) => ConsoleMere(client: client!, section: s);
  Mrc.brancher(client: client, controleur: controleur);
  return {
    // Tranche 1 — Caisse, MECeF, impression.
    'm8-dashboard': (c, cfg) => const EcranDashboardFacturation(),
    'm8-facturation': (c, cfg) => const EcranFacturation(),
    'm8-caisse': (c, cfg) => const EcranCaisse(),
    // Les pages d'accueil de module (hubs) : une carte par écran du module, filtrée par les droits.
    for (final h in hubsDuManifeste) h: (c, cfg) => EcranHub.depuis(c, h, estMere: cfg.estMere),
    // Tranche 2 — chaque module déclare ses écrans dans SON registre (un fichier par module : pas de conflit d'édition).
    ...ecransAUTH,
    ...ecransDASH,
    ...ecransGED,
    ...ecransFICHES,
    ...ecransM13,
    ...ecransPIL,
    ...ecransRAP,
    ...ecransM14,
    // Module d'importation (IMP) : l'accueil et un écran par jeu d'import, dont m6-import-grand-stock (« Importation Grand Stock »).
    ...ecransIMP,
    ...ecransCFG,
    ...ecransM9,
    // Dotations & action sociale (Direction, 08/12/2026) : « Fonds & donateurs », « Dons & gratuités ».
    ...ecransDot,
    ...ecransM1,
    ...ecransM10,
    ...ecransM11,
    ...ecransM12,
    ...ecransM2,
    ...ecransM3,
    ...ecransM4,
    ...ecransM5,
    ...ecransM6,
    ...ecransM7,
    ...ecransMERE,
    ...ecransRLS,
    'mecef-dashboard': (c, cfg) => const EcranMecefTableauDeBord(),
    'mecef-factures': (c, cfg) => const EcranMecefFactures(),
    'mecef-transmission': (c, cfg) => const EcranMecefTransmission(),
    'mecef-avoirs': (c, cfg) => const EcranMecefAvoirs(),
    'mecef-journal': (c, cfg) => const EcranMecefJournal(),
    'mecef-config': (c, cfg) => const EcranMecefConfig(),
    'mecef-boitier': (c, cfg) => const EcranMecefConfig(restreint: true),
    'm8-facture-avoir': (c, cfg) => const EcranFactureAvoir(),
    // Nuit du 08 au 09/12/2026 (Direction) : « Bons de retour et remboursements » devient un ONGLET de « Remboursements & annulations »
    // (`DonneesNavigation.ecransFusionnesEnOnglets`) ; chaque onglet garde son écran et ses droits ; `m8-remboursements-caisse` reste au registre (son code ne se supprime pas).
    'm8-remboursements': (c, cfg) => EcranFusionOnglets(
        id: 'm8-remboursements',
        titreFusion: 'Remboursements & annulations',
        descriptionFusion: 'Les deux portes du remboursement : l’avoir sur une pièce émise, et le bon de retour validé puis payé en caisse.',
        onglets: [
          OngletFusionne('m8-remboursements', 'Avoirs', () => const EcranRemboursements()),
          OngletFusionne('m8-remboursements-caisse', 'Bons de retour', () => const EcranRemboursementsCaisse()),
        ]),
    'm8-factures': (c, cfg) => const EcranFactures(),
    'm8-paiements': (c, cfg) => const EcranPaiements(),
    'm8-proforma': (c, cfg) => const EcranProforma(),
    'm8-reliquats': (c, cfg) => const EcranReliquats(),
    'm8-recettes': (c, cfg) => const EcranRecettes(),
    // Ajoutés au ruban par `DonneesNavigation.adapterManifeste` (Direction, 23/11/2026) : absents de la maquette.
    'm8-etat-caisse-modalite': (c, cfg) => const EcranEtatCaisseModalite(),
    // « Factures à un tiers » (Direction, 23/11/2026, BE 1 à BE 12) : écran ajouté au ruban par `DonneesNavigation.adapterManifeste`.
    'm8-factures-tiers': (c, cfg) => const EcranFacturesTiers(),
    'm8-rapprochement-mm': (c, cfg) => const EcranRapprochementMobileMoney(),
    // « Prises en charge du personnel » (Direction, 06/12/2026) : état en lecture seule, ajouté au ruban par `DonneesNavigation.adapterManifeste`.
    'm8-prises-en-charge-personnel': (c, cfg) => const EcranPrisesEnChargePersonnel(),
    'm8-sessions-caisse': (c, cfg) => const EcranSessionsCaisse(),
    'm8-remboursements-caisse': (c, cfg) => const EcranRemboursementsCaisse(),
    'm8-credits-patients': (c, cfg) => const EcranCreditsPatients(),
    'm8-parametres-caisse': (c, cfg) => const EcranParametresCaisse(),
    'm8-operations': (c, cfg) => const EcranOperations(),
    'm8-bons-decaissement': (c, cfg) => const EcranBonsDecaissement(),
    // Lot 1 (Direction, 08/12/2026, nuit, A quater) : file d'encaissement, cautions & avances, recettes par caissier.
    'm8-file-encaissement': (c, cfg) => const EcranFileEncaissement(),
    'm8-cautions': (c, cfg) => const EcranCautions(),
    'm8-recettes-caissiers': (c, cfg) => const EcranRecettesCaissiers(),
    if (controleur != null)
      'cfg-poste': (c, cfg) => ReglagesPoste(controleur: controleur, etatSync: etatSync),
    // Modules complémentaires de la MÈRE (le domaine « Poste mère » n'existe que sur la mère, voir Manifeste.ruban).
    if (client != null) ...{
      ...ecransMEREPour(client),
    },
  };
}
