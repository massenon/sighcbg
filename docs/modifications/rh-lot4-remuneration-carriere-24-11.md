# Module RH, lot 4 : écrans de rémunération, grille salariale, carrière, confidentialité du salaire, jeu de démonstration (24/11/2026)

Branche `tr-t40`. Sources : `docs/plans/PLAN-RH-affectation-poste-remuneration-statistiques.md` (lot 4) et `docs/prd/DECISIONS-2026-11-21.md`, section « Module RH : réponses de la Direction du 24/11/2026 » (elle fait foi). Les lots 1, 2, 3 et 5a sont fusionnés dans la branche. Ni synchronisation (lot 6 : un fileul reste refusé en écriture), ni Pilotage (lot 5b).

## Écrans

| Écran | Contenu | Droits |
|---|---|---|
| Fiche du personnel, onglet « Rémunération » | Salaire en vigueur et date, propositions en attente ; historique de toutes les lignes (date d'effet, ancien et nouveau montant, taux, motif, auteur, validateur, statut), la ligne en vigueur en gras avec le badge « En vigueur » ; « Valider » et « Refuser » sur une ligne proposée | Montants : `rh_consulter_remuneration`, sinon « Masqué » (jamais zéro) ; « Proposer une augmentation » : `rh_proposer_remuneration` ET la consultation ; décision : `rh_valider_remuneration`, absente pour l'auteur. Onglet absent à la portée d'équipe |
| Modale « Proposer une augmentation » | Nouveau montant, OU pourcentage (`montantDepuisPourcentage`), OU catégorie et échelon de la grille (`salaireDeGrille`) ; montant actuel et sa source, nouveau montant, évolution affichés avant l'écriture ; date d'effet, motif (ancienneté, promotion, mérite, convention, indexation, autre avec précision), pièce | Refus nommés du domaine en message : `PAIE_DEJA_VALIDEE` (avec la période), `MONTANT_INVALIDE`, `MOTIF_REQUIS`, `DATE_INVALIDE`, `DATE_EFFET_ANTERIEURE_A_EMBAUCHE`, `GESTE_RESERVE` |
| « Propositions à valider » (`m10-remunerations-a-valider`) | Rangée « Affectations et carrière » du ruban RH. Indicateurs (en attente, dont les miennes, rétroactives) ; une ligne par proposition, « Valider » et « Refuser » (motif obligatoire) par ligne | Lecture : celle du « Personnel » (dérivée). Aucune sélection : pas de validation en masse |
| « Grille salariale » (`m10-grille-salariale`) | Version en vigueur (ou « Proposition », à valider), catégories, valeur de référence (« Non saisie »), règle de passage ; feuille de calcul (catégorie, échelon, coefficient, formule, salaire : « Non calculable » sans valeur de référence) ; versions datées (date, valeur, passage, motif, auteur). « Nouvelle version » : date d'effet, valeur de référence, nature, passage, motif ; la structure suit la version en vigueur | Montants masqués sans la consultation ; « Nouvelle version » sous le nouveau geste `rh_regler_grille` (origine proposée : DAF et Direction, à valider) |
| Import de la grille (`imp-grille-salariale`) | `jeuGrilleSalariale` (lot 2) entre dans `jeuxImport` ; écran ajouté à la rangée « Importation » | Réservé aux détenteurs de `rh_regler_grille` (`ecransReservesAGeste`) ; jeu restreint |
| Fiche du personnel, onglet « Carrière » | Frise du domaine (`friseCarriere`) : affectations et fins, rémunérations validées, promotions, évaluations, retenues, missions, du plus récent au plus ancien | Onglet sous `rh_consulter_carriere` ; montants et taux masqués sans la consultation |

Héros : « Propositions à valider » (Personnel, Grille salariale, Affectation de poste) ; « Grille salariale » (Nouvelle version et Importer sous `rh_regler_grille`, Propositions à valider). Recherche et plan du site lisent le manifeste adapté : les deux écrans y figurent sans autre réglage.

## Service du poste

`apps/poste/lib/donnees/remunerations_poste.dart` : proposer, décider, version de grille. La dernière période de paie validée de l'agent est lue aux bulletins (`dernierePeriodePaieValidee`, domaine). Une ligne naît proposée ; seule sa décision s'y inscrit. Cloche : chaque proposition prévient les rôles qui détiennent `rh_valider_remuneration` (`geste:…`), chaque décision le rôle que l'auteur tenait à la proposition. Aucun montant dans le texte.

## Confidentialité (défaut du PRD corrigé)

`voitRemunerationAgent` lit désormais le seul geste `rh_consulter_remuneration`, comme l'a décidé la Direction (« un seul droit, réglable »). Effets :
- « Contrats » : colonne « Salaire » « Masqué », champ absent du formulaire (la valeur enregistrée est conservée), impression du contrat absente (elle porte le salaire) ;
- « Personnel » : colonnes, indicateurs, fiche et formulaire (champ « Salaire de base » absent) ;
- tableau de bord RH (masse salariale, salaire moyen, graphique), « Sécurité et entretien » (masse salariale, colonne, champ).
Écart voulu : l'administrateur, la RH et le comptable ne lisent plus le salaire par défaut (ils le lisaient par le droit d'écrire l'écran ou de voir les primes). La fiche de rôle accorde le geste.

## Paramètres de l'ancienneté

Vérifié : `rh.primeAnciennetePlafondAns`, `rh.congesAnciennete` et `rh.effectifCibleBloquant` (famille « rh ») se règlent au panneau « Paramètres » ; le taux et le seuil (`taux_fiscaux.primeAncienneteTaux`, `…SeuilAns`) par la confirmation fiscale (réglage dédié). Rien n'est ajouté.

## Jeu de démonstration

Le générateur produit `affectations` (7) et `lignesRemuneration` (8), deux fichiers de plus (174 noms ; fixtures `jeu_reference` et `jeu_sobre` : `[]`) :
- correspondance explicite agent → poste de l'organigramme (`_posteOrganigramme`, `module_rh_paie.dart`) : Directeur Général, Responsable Comptable, Facturation Caisse (le comptable qui tient la caisse du jeu), Chargé de l'Administration et des RH (les deux agents RH : sureffectif dit), Médecin Généraliste, Responsable Soin Infirmier. Le second agent de la Direction reste « hors affectation » (aucun poste à l'organigramme) ;
- une ligne validée par agent : le salaire d'attente repris (`repriseRemunerations`), marquée `fictif`, `valeurFictive`, `salaireProvisoire`. Aucune augmentation inventée (pas de décision fictive sur une personne réelle) ;
- la paie du jeu lit ces lignes (bulletins inchangés à l'octet) ; le vidage et la livraison sans jeu retirent ces fiches.

## Tests

- Domaine : `rh_lot4_remuneration_ecrans_test.dart` (période validée, pourcentage, geste, paramètres) ; `gestes_reserves_test` (ordre), `roles_en_dur_global_test` (+2), `import_referentiels_test` (27 jeux), `droit_import_test` (jeu restreint), `pat_certificat_variables_test` (héros).
- Poste : `rh_remuneration_paie_e2e_test.dart` (proposée non payée, l'auteur ne valide pas, validée par un second agent, payée le mois suivant ; refusée non utilisée ; refus nommés ; gardes ; grille) ; `rh_remuneration_ecran_test.dart` (rangée, droits, héros, fiche, modale, masquage, contrats, propositions, grille) ; mis à jour : `generer_jeu_baguidi_test` (174), `vidage_jeu_complet_test`, `rh_affectations_ecran_test` (registre vidé avant reprise), `imp_ecrans_test` (27 jeux, l'administrateur n'en voit que 26), `parite_ecrans_test` (écrans de la cible ; le personnel se mesure avec la DAF).
- Captures : `captures-direction-2026-11-24/rh-lot4-*.png`.

## Limites et non fait

- Les gestes de validation sont accordés à la RH d'origine, qui ne lit pas les montants : elle valide sans les voir. À trancher par la Direction (accorder la consultation, ou retirer la validation).
- `rh.primeAnciennetePlafondAns` compte des années, la prime du domaine borne en % du salaire (`plafondPct`) : non branché à la paie (déclaré « non appliqué »).
- La structure de la grille (catégories, coefficients) ne se modifie pas à l'écran : par le classeur d'import ; la modale règle la valeur de référence, la nature et le passage.
- Pas d'annulation d'une ligne validée à l'écran (la fonction du domaine existe), pas d'impression « Historique de carrière », pas de rappel de salaire.
- Non vérifié : suite complète du poste, mobile, banc, PostgreSQL.
