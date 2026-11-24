# Module RH, lot 5b : écran « Statistiques RH » et export (24/11/2026)

Branche `tr-t41`. Sources : `docs/prd/PRD-RH-affectation-poste-remuneration-statistiques.md` (statistiques), `docs/plans/PLAN-RH-affectation-poste-remuneration-statistiques.md` (lot 5b) et les réponses de la Direction du 24/11/2026 (`DECISIONS-2026-11-21.md`), qui font foi. Le domaine du lot 5a (`statsRhCalculer`) et les affectations du lot 3 sont fusionnés.

## Écran

- `pil-stats-rh` « Statistiques RH » : rangée secondaire « RH » du ruban Pilotage, juste après « Pilotage & analyse » (`ecransAjoutes`, étape 8 de `adapterManifesteJson`, idempotente ; le manifeste engendré n'est pas modifié). Modèle de rangement : « Coût global de l'agent ».
- Droit : geste réservé `rh_statistiques` (`ecransReservesAGeste`) : seuls ses détenteurs ouvrent l'écran. À l'origine : Direction, DAF, administrateur ; la RH l'est aussi à l'origine mais ce rôle est archivé dans cette clinique. Réglable par la fiche de rôle.
- Filtres en tête : période (du, au), service, date de référence. Défaut : 1er janvier de l'année au jour, situation au jour.
- Cinq indicateurs : effectif, ancienneté moyenne, turnover, taux d'occupation des postes, places vacantes ; avec le droit `rh_consulter_remuneration` seulement, une sixième tuile : masse salariale du dernier mois.
- Blocs : effectifs par service, fonction, sexe, catégorie (barres triées) ; pyramide des âges (féminin à gauche, masculin à droite) ; tranches d'ancienneté ; mouvements de la période ; postes vacants (par service et postes sans titulaire) ; avec le droit de rémunération, évolution de la masse salariale et salaire moyen par catégorie ; absentéisme, congés et heures supplémentaires par service.
- Règles tenues à l'écran : « Effectif trop faible » pour une cellule masquée (jamais un nombre) ; « Non calculable » avec la donnée manquante nommée (date de naissance, date de sortie, registre des affectations...) ; sans le droit de rémunération, tuile et blocs de montants ABSENTS (pas grisés, aucun FCFA) ; état vide sans agent (avec le chemin vers le Personnel) ; état « aucun agent à cette date ».
- Graphiques simples, dessinés sans bibliothèque (hors ligne) : étiquette et valeur écrite à chaque barre, contrastes des jetons du poste, texte alternatif par graphique (titre, étiquettes, valeurs, « Effectif trop faible » comprise). Le poste n'a qu'un thème.
- Boutons du héros : Personnel, Affectation de poste, Pilotage RH (chacun absent si son écran est fermé au rôle).

## Domaine (`packages/domaine`)

- `pilotage/pil_stats_rh_vue.dart` : UNE description pour l'écran et l'export (`statRhTexteValeur`, `statsRhTuiles`, `statsRhBlocsVisibles`, `statsRhFeuilles`, `statsRhDetailJournal`). Le masquage et l'absence des montants sont tenus ici aussi : l'export ne montre jamais ce que l'écran cache.
- `tableaux/xlsx.dart` : `ecrireClasseurXlsx` (plusieurs feuilles, noms uniques, filtre facultatif) ; `ecrireXlsx` y délègue, octets inchangés.
- Trois réglages en base, versionnés par date (`definitions.dart`) : `rh.statistiques.seuilPetitEffectif` (5, jamais moins), `rh.statistiques.tranchesAge`, `rh.statistiques.tranchesAnciennete` ; valeurs d'attente à valider par la Direction.
- Correction : la définition de l'effectif écrit la date en jj/mm/aaaa.

## Export

« Exporter » (geste d'export de l'écran, absent sans lui) propose :
- Excel : un classeur, « Synthèse » (date, auteur, période, date de référence, filtres, seuil, montants inclus ou non), « Indicateurs », une feuille par bloc visible, « Notes de méthode » ; nombres en vrais nombres.
- PDF : l'aperçu sur le papier à en-tête officiel (en-tête légal, filtres retracés, tableaux), puis « Enregistrer en PDF ».
Les droits sont relus à l'export. Journal (RG-12) : qui, quand, format, période, date de référence, nombre de blocs, nombre de cellules masquées, filtres ; ni valeur ni agent.

## Données lues (`apps/poste/lib/donnees/stats_rh_poste.dart`)

Personnel, affectations (versions courantes), postes (service de la configuration, sinon des affectations en cours), lignes de rémunération validées et non annulées (lues seulement avec le droit), pointages, congés, heures supplémentaires. Aucune affectation enregistrée : registre « absent » (taux d'occupation et vacance non calculables, pas tous les postes vacants). Aucune ligne de rémunération : le salaire de la fiche est repris et dit (estimation).

## Écarts datés et limites

- Écart voulu de parité : `pil-stats-rh` (`parite_ecrans_test.dart`).
- `m10_test` : déjà vert dans cette branche (libellé « Évaluations de ... » repris par les vecteurs RH corrigés) ; rien à aligner.
- Les évaluations ne sont pas une entrée du calcul du lot 5a : pas de bloc d'évaluations.
- Pas de graphique dans le PDF (tableaux seulement). L'export ne passe pas par le relais ni le mobile (RG-13).
- Non vérifié : suite complète du poste, thème sombre (le poste n'en a pas), lecture du classeur dans Excel (relu par le lecteur du poste).

## Vérification

`dart test test/pil_stats_rh_vue_test.dart test/pil_stats_rh_test.dart test/parametres_test.dart` (domaine, TZ=UTC) ; `flutter test test/pil_stats_rh_test.dart` (poste). Captures : `captures-direction-2026-11-24/rh-lot5b-*.png` (avec et sans droit de rémunération, non calculable, vide, aperçu PDF).
