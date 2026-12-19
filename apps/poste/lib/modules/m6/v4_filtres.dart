import 'package:sigh_domaine/sigh_domaine.dart';

import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../pil/filtres_tableau_bord.dart' show tbFiltrePeriode;
import 'stock_commun.dart' show optionsCategories;
import 'v2_commun.dart' show optionsDistinctes;

/// FILTRES AVANCÉS DE LA SPÉCIFICATION PHARMACIE & ACHATS (Direction, 08/12/2026) : les filtres qui manquaient aux écrans de M6, tous bâtis sur le composant de filtres
/// du kit (`FiltreTableau` de `TableauSigh`) et sur des règles du domaine (`stock_v4.dart`). Aucune liste de valeurs n'est écrite ici : les options viennent des
/// fiches (valeurs distinctes), des référentiels (catégories, dépôts) ou du domaine. Relevé écran par écran : `docs/prd/ANALYSE-PHARMACIE-ACHATS-2026-12-08.md`.

/// La période sur la date [champ] de la ligne (périodes prédéfinies du tableau de bord).
FiltreTableau filtrePeriodeV4(ContexteEcran c, [String champ = 'date']) => tbFiltrePeriode(champ, () => c.aujourdhui);

/// Les valeurs DISTINCTES d'un champ des fiches (rien d'inventé : une valeur absente des fiches n'est pas proposée).
FiltreTableau filtreDistinctV4(String nom, String libelle, Iterable<Map<String, Object?>> fiches, {String? champ}) => FiltreTableau(
    nom: nom, libelle: libelle, options: optionsDistinctes(fiches, champ ?? nom), correspond: (r, v) => '${r[champ ?? nom] ?? ''}'.trim() == v);

/// La catégorie d'article (référentiel des catégories de produit, « Autre » compris).
FiltreTableau filtreCategorieV4([String champ = 'categorie']) =>
    FiltreTableau(nom: '_categorie', libelle: 'Catégorie', options: optionsCategories(), correspond: (r, v) => '${r[champ] ?? ''}' == v);

/// Le dépôt où l'article est EN ALERTE (rupture ou au seuil) : magasin (gros) ou pharmacie (détail).
FiltreTableau filtreDepotAlerteV4() => FiltreTableau(
    nom: '_depotAlerte', libelle: 'Dépôt en alerte', options: [for (final d in stkDepotsStock) OptionChamp(d.$1, d.$2)], correspond: (r, v) => stkEnAlerteAuDepot(r, v));

/// Le dépôt d'un MOUVEMENT ou d'un inventaire (gros, détail) lu dans le champ [champ].
FiltreTableau filtreDepotV4(String champ, {String libelle = 'Dépôt'}) =>
    FiltreTableau(nom: '_depot_$champ', libelle: libelle, options: [for (final d in stkDepotsStock) OptionChamp(d.$1, d.$2)], correspond: (r, v) => '${r[champ] ?? ''}' == v);

/// INVENTAIRES : statut de la campagne (brouillon = en cours de comptage, validé = clôturé), dépôt, écarts (négatifs, positifs, aucun), période.
List<FiltreTableau> filtresInventaireV4(ContexteEcran c) => [
      const FiltreTableau(
          nom: '_statutInv', libelle: 'Statut', options: [OptionChamp('brouillon', 'En cours (brouillon)'), OptionChamp('valide', 'Validé (clôturé)')], correspond: _statutInventaire),
      filtreDepotV4('magasin'),
      FiltreTableau(nom: '_ecarts', libelle: 'Écarts', options: [for (final x in stkSensEcartsInventaire) OptionChamp(x.$1, x.$2)], correspond: (r, v) => stkInventaireAEcart(r, v)),
      filtrePeriodeV4(c),
    ];

bool _statutInventaire(Map<String, Object?> r, String v) => (r['statutInv'] == 'valide' ? 'valide' : 'brouillon') == v;

/// ÉTIQUETAGE, articles : sans emplacement, conservation, hors chaîne du froid (article à conserver au froid rangé hors d'un emplacement froid).
List<FiltreTableau> filtresArticlesEtiquetageV4(Iterable<Map<String, Object?>> emplacements) => [
      FiltreTableau(
          nom: '_sansEmplacement',
          libelle: 'Emplacement',
          options: const [OptionChamp('sans', 'Sans emplacement'), OptionChamp('avec', 'Avec emplacement')],
          correspond: (r, v) => '${r['emplacement'] ?? ''}'.trim().isEmpty == (v == 'sans')),
      FiltreTableau(
          nom: '_conservation', libelle: 'Conservation', options: [for (final x in stkConservations) OptionChamp(x.$1, x.$2)], correspond: (r, v) => '${r['conservation'] ?? ''}' == v),
      FiltreTableau(
          nom: '_horsFroid',
          libelle: 'Chaîne du froid',
          options: const [OptionChamp('hors', 'Hors emplacement froid (à corriger)')],
          correspond: (r, v) => stkHorsChaineDuFroid(r, emplacements)),
    ];

/// ÉTIQUETAGE, emplacements : la zone thermique (froid ou ambiant), lue à la zone et à la température du casier.
FiltreTableau filtreZoneThermiqueV4() => FiltreTableau(
    nom: '_thermique',
    libelle: 'Zone thermique',
    options: const [OptionChamp('froid', 'Chaîne du froid'), OptionChamp('ambiant', 'Ambiant')],
    correspond: (r, v) => stkEmplacementFroid(r) == (v == 'froid'));
