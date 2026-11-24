# RH, lot 5a : statistiques RH en domaine pur (24/11/2026)

Source : `docs/prd/PRD-RH-affectation-poste-remuneration-statistiques.md` (EX-30 à EX-41, C7 à C9) et les réponses de la Direction du 24/11/2026 (`DECISIONS-2026-11-21.md`).

## Ce qui est livré

`packages/domaine/lib/src/pilotage/pil_stats_rh.dart` : `statsRhCalculer(EntreeStatsRh)` renvoie des indicateurs, des blocs (lignes, colonnes, unités, notes de méthode) et des avertissements, prêts pour l'écran du lot 5b. Les données arrivent par des listes de fiches (personnel, affectations, postes, rémunérations, pointages, congés, heures supplémentaires) : le lot ne dépend pas des lots 1 et 2. Les clés attendues sont décrites sur `EntreeStatsRh`, à aligner à l'intégration.

- Effectifs par service, fonction, sexe, catégorie, tranche d'âge, tranche d'ancienneté ; pyramides des âges et des anciennetés par sexe.
- Mouvements de la période (arrivées, départs, mutations, promotions, intérims débutés et en cours), effectif moyen, turnover, durée moyenne dans le poste, ancienneté moyenne, places vacantes et taux d'occupation (par service), postes sans titulaire, absentéisme, congés, heures supplémentaires validées.
- Masse salariale par mois et salaire moyen par catégorie : présents SEULEMENT avec `droitRemuneration`. Sans lui, les blocs sont absents du résultat.
- Sans `droitStatistiques` : refus nommé `DROIT_STATISTIQUES_REQUIS` (le geste `rh_statistiques` est déclaré par le lot 1, ici un booléen).

## Règles

- Donnée manquante : cellule `NON_CALCULABLE`, avec la donnée nommée (`date de naissance`, `date de sortie`, `registre des affectations de poste`...). Jamais zéro.
- Petit effectif : seuil `rh.statistiques.seuilPetitEffectif`, graine et plancher 5 (`ventSeuilPetitEffectif`, aucune seconde constante). Une cellule de 1 à 4 est masquée (`PETIT_EFFECTIF`). Contre la différence : si les cellules masquées d'une ligne (ou colonne d'un croisé) totalisent moins que le seuil, la plus petite voisine visible est masquée aussi (`statRhMasquer`). Arrivées, départs, effectif moyen et turnover se masquent ensemble.
- Tranches d'âge et d'ancienneté : réglages `rh.statistiques.tranchesAge` et `rh.statistiques.tranchesAnciennete`, graines à valider par la Direction.
- Ancienneté : années révolues à la date anniversaire (EX-14), interruptions non déduites. Date de sortie = dernier jour de présence. Un agent archivé sans date de sortie n'est dans aucun effectif (dit en avertissement, sans nom).
- Sans historique de rémunération, la masse reprend le salaire de la fiche (estimation, dite).
- RG-13 : le résultat ne contient ni nom ni identifiant d'agent ; rien ne part vers le relais ni le mobile.

## Corrections

| Écart | Avant | Après |
|---|---|---|
| C7 | « Agents à évaluer » (RH) et « Évaluations du mois » (tableau de bord) affichaient l'effectif | agents sans évaluation du mois ; évaluations de la période ; « Non calculable » sans registre (`rhaKpiAgentsAEvaluer`, `tbaRh(evaluations:)`, `rhaKpisDashboard(evaluations:)`) ; l'écran des évaluations lit la même règle |
| C8 | indice « Organigramme : 44 agents » écrit en dur | « Organigramme de la clinique » |
| C9 | agent sans sexe compté Masculin dans le cube du Pilotage (source Personnel) | compté « Non renseigné » |

Les vecteurs de la maquette (`rh.json`, `tba_dash.json`) gardent l'ancienne valeur ; les tests ne la comparent plus pour ces trois indicateurs (écarts déclarés dans les tests).

## Vérification

`dart test test/pil_stats_rh_test.dart test/rha_regles_test.dart test/tba_regles_test.dart test/pilotage_test.dart` (domaine, TZ=UTC) ; vecteurs `test/vecteurs/rh_statistiques.json` (12 cas fictifs) ; `flutter test test/dash_rh_test.dart test/m10_stats_test.dart` (poste) ; cliquets `inventaire-en-dur`, `roles_en_dur_*`, `messages_supprimes`, `rg_non_affiche`.

Non fait : l'écran `pil-stats-rh`, l'export, les geste/droits (lots 1 et 5b), les données réelles d'affectation et de rémunération.
