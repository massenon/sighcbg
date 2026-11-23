# Messages supprimés (demande de la Direction, 23/11/2026)

On supprime le texte affiché, jamais la règle de gestion : les contrôles, refus nommés et calculs restent en place. Un écran dont le texte portait le seul `regle` perd sa bande bleue en tête de page (le getter `regle` de l'écran est retiré, le défaut du mixin `EcranMaquette` est `null`). Garde-fou : `apps/poste/test/messages_supprimes_test.dart` (liste datée du 23/11/2026, lit les littéraux de `lib/` et du domaine).

## A. Les cinq messages de la liste

| # | Message | Fichier modifié |
|---|---|---|
| 1 | Aide « Préfixe des codes et des numéros de pièces… » (champ Sigle) | `apps/poste/lib/modules/cfg/cfa_identite.dart` (aide retirée, champ gardé) |
| 2 | Bandeau « NS 145/08/DA/CBG/2026 — Répartition des secteurs… » (onglet Secteurs) | `apps/poste/lib/modules/cfg/cfa_organisation.dart` (`NoteSigh` retirée) |
| 3 | Bandeau « Deux référentiels administrables… » (en tête de l'écran Organisation) | `cfa_organisation.dart` (getter `regle` retiré) |
| 4 | Aide « Texte tel qu'il s'écrit sur le papier : « 26 novembre 2010 »… » (champ date de l'IFU) | `cfa_identite.dart` (aide retirée, champ gardé) |
| 5 | Bandeau « Le catalogue tarifaire est le référentiel central… » | `apps/poste/lib/modules/cfg/cfg_catalogue.dart` (`NoteSigh` et son espacement retirés) |

## B. Les 16 captures

Toutes les captures montrent des bandeaux d'information (bleus). Aucune ne montre de refus nommé ni de message d'erreur de validation. Toutes les chaînes ont été trouvées. Les captures 1 et 15 portent deux bandeaux chacune (18 bandeaux pour 16 images ; le bandeau de la capture 2 est aussi le n° 5 de la liste A : 22 messages distincts au total).

| Image (Screenshot 2026-11-23 …) | Écran | Texte (début) | Fichier modifié |
|---|---|---|---|
| 121548, bandeau 1 | Modale « Enregistrer un passage sans rendez-vous » | « L'heure d'arrivée est tracée : c'est elle qui mesure l'attente… » | `modules/m2/ag_commun.dart` |
| 121548, bandeau 2 | idem | « Deux voies, et une seule à la fois : sélectionner un patient du répertoire… » (la capture porte encore « RG-01 », déjà retiré avant) | `modules/m2/ag_commun.dart` |
| 121640 | Catalogue tarifaire | « Le catalogue tarifaire est le référentiel central… » | `modules/cfg/cfg_catalogue.dart` |
| 121958 | États financiers, compte de résultat (feuillet 7/51) | « L'écran reproduit le formulaire de la liasse de démonstration… » | `modules/m12/cpb_feuillets.dart` |
| 122007 | États financiers, flux de trésorerie (feuillet 8/51) | « L'écran reproduit le formulaire déposé (feuillet 8/51)… » | `modules/m12/cpb_feuillets.dart` |
| 122022 | Seuil de rentabilité | « Le seuil repose sur une distinction et une seule… » | `modules/m12/cpb_seuil.dart` |
| 122029 | États financiers de synthèse | « L'écran reproduit les cinq feuillets de la liasse de démonstration (code DEMO)… » | `modules/m12/cpc_etats.dart` |
| 122037 | Compte de résultat de référence 2025 | « Le compte de résultat 2025 n'est pas un simple archivage… » | `modules/m12/cpc_baseline.dart` |
| 122058 | Import de la liasse fiscale | « Rien n'est inventé ni recalculé : le document est cité tel que déposé… » (la capture porte « RG-14 », déjà retiré avant) | `modules/m12/cpe_liasse_import.dart` |
| 122109 | Barème de l'AIB | « L'AIB est un acompte prélevé à la source… » | `modules/m12/cpd_aib.dart` |
| 122422 | Calendrier des échéances | « Chaque obligation du calendrier est déroulée sur l'exercice… » (« RG-12 » déjà retiré avant) | `modules/m12/cpc_echeances.dart` |
| 122435 | Clôture d'exercice | « Trois états : ouvert, en clôture, clôturé… » | `modules/m12/cpc_cloture.dart` |
| 122444 | Ouverture d'exercice (à-nouveaux) | « Seules les classes 1 à 5 se reportent… » (« RG-10 » déjà retiré avant) | `modules/m12/cpc_ouverture.dart` |
| 122655 | Modèles de badge | « Le badge ne porte aucune couleur en dur… » | `modules/m10/rhc_badges_modeles.dart` |
| 122703 | Badges du personnel | « Un badge se RETIRE, il ne se supprime jamais… » | `modules/m10/rhc_badges.dart` |
| 122743, bandeau 1 | Planche d'impression des badges | « Deux voies, selon le matériel… » | `modules/m10/rhc_badges_impression.dart` |
| 122743, bandeau 2 | idem | « La planche pose dix badges par feuille (2 × 5 au format CR80)… » | `modules/m10/rhc_badges_impression.dart` |
| 123111 | Évaluations mensuelles (NS 131) | « Barème de la note NS 131/07/DM/DA/CBG/2026, en vigueur depuis le 13/07/2026… » | `modules/m10/rhb_evaluations.dart` |

## Règles qui restent en vigueur (le texte seul a disparu)

Ces messages décrivaient des règles que le code applique toujours : un badge se retire sans se supprimer (RG-14), un badge retiré n'est jamais proposé à l'impression, l'AIB retenu/subi et la version arrêtée, le report des seules classes 1 à 5 et l'à-nouveau équilibré (RG-10), le circuit de clôture et son droit réglable, les versions de la liasse (la plus récente fait foi, archivage motivé), la date de la pièce dans l'exercice. Les refus nommés correspondants gardent leur `code`, `motif` et `geste`.

## À décider (Direction)

D'autres textes proches, non listés, restent affichés : notes de bas de tableau « Le formulaire déposé ne se recoupe pas partout… » (`cpb_feuillets.dart`, `cpc_etats.dart`), notes internes de `cpc_ouverture.dart` (« Seules les classes 1 à 5 sont reportées… ») et note de grille des primes (`rhb_primes.dart`, « Grille de la note NS 132… », jumelle du bandeau NS 131 supprimé). Non touchés faute d'instruction.

## Tests

Nouveau : `apps/poste/test/messages_supprimes_test.dart`. Aucun test existant n'attendait ces textes (aucune adaptation de parité nécessaire).
