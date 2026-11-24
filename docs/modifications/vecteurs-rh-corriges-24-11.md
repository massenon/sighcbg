# Vecteurs RH corrigés (24/11/2026)

Décision de la Direction : la maquette « ne doit plus garder l'ancienne valeur ». Le lot 5a (`rh-lot5a-statistiques-domaine-24-11.md`) avait corrigé le code mais laissé les vecteurs de la maquette avec l'ancienne valeur, en déclarant un écart dans les tests. Les vecteurs portent maintenant les valeurs justes, et les tests les comparent sans aucune exclusion (les paramètres `ecarts` et la fonction `corrigeDeLaMaquette` sont supprimés).

## Changements de vecteurs

| Vecteur | Indicateur | Ancienne valeur | Nouvelle valeur | Raison |
|---|---|---|---|---|
| `rh.json` `dashboard` (30/10/2026) | Agents à évaluer, indice | « Barème NS 131 » | « Évaluations de octobre 2026 · barème NS 131 » | l'indice dit la période mesurée. Valeur inchangée à 44 : le jeu ne porte aucune évaluation de octobre 2026 (seules celles de septembre existent), donc les 44 agents restent à évaluer. C'est maintenant un calcul, plus l'effectif recopié |
| `rh.json` `dashboardAout` (20/08/2026) | Agents à évaluer, indice | « Barème NS 131 » | « Évaluations de août 2026 · barème NS 131 » | idem, période d'août, valeur 44 |
| `tba_dash.json` `dash-rh` | Évaluations du mois, valeur et indice | « 44 » ; « Barème NS 131 » | « 0 » ; « Août 2026 · barème NS 131 » | la maquette affichait l'effectif. Le registre ne porte aucune évaluation de la période : 0 |
| `tba_dash.json` `dash-rh` | Effectif total, indice | « Organigramme : 44 agents » | « Organigramme de la clinique » | le nombre n'est plus écrit en dur dans l'indice |
| `rh.json` (deux relevés) | Effectif total, indice | déjà « Organigramme de la clinique » | inchangé | vérifié |

Sexe non renseigné (cube du Pilotage, source Personnel) : le jeu de la maquette n'a aucun agent sans sexe (26 F, 18 M), les vecteurs du cube ne changent donc pas. Un vecteur dédié, `vecteurs/pilotage_sexe.json`, couvre le cas : ancienne valeur Masculin 3 et Féminin 1, valeur correcte Masculin 1, Féminin 1, Non renseigné 2 (effectif et masse de base). Il est rejoué par `pilotage_test.dart` (groupe « sexe non renseigné »).

## Tests

- `rha_regles_test.dart` et `tba_regles_test.dart` passent le registre `evaluations` du jeu et comparent tous les indicateurs, valeur et indice.
- `dash_rh_test.dart` (poste) compare l'écran au vecteur tel quel.

## Non touché

Les vecteurs `rhc.json` (« sur 44 agents », autre écran, calcul sans lien avec C8) restent tels quels.
