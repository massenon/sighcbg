# Aucun prix provisoire dans le jeu livré, et « Valider les prix provisoires » (21/11/2026)

Décision de la Direction : `docs/prd/DECISIONS-2026-11-21-VALIDATION-EN-LOT.md`.

## 1. Inventaire des prix provisoires ou hérités (avant la modification)

Jeu livré (`apps/poste/assets/donnees/jeu`) :

| Fichier | Contenu hérité |
|---|---|
| `actes.json` (78) | `prix`, `prixNonAssure`, `prixAssure`, `tarifProvisoire`, `motifPrix`, `source` « Hérité du logiciel d'origine… », `marqueLe`, `variantesGrille` (prix par variante) |
| `analyses.json` (48) | `prix`, `tarifProvisoire`, `motifPrix`, `source`, `marqueLe` |
| `catalogueTarifs.json` (152) | `prixNonAssure`, `prixAssure`, colonnes de la grille, `prixAValider`, `tarifProvisoire`, `motifPrix`, `source` |
| `versionsTarif.json` (206) | une version 1 par prestation, origine `migration`, `provisoire: true` |
| `referentiels.json` | `analyses` (48 prix provisoires) et `typesChambre` (`tarif`, `tarifProvisoire`, `motifPrix`) |
| `tarifs.json` (206) | référentiel sans prix (inchangé) |
| `valorisationsSage.json` | vide |

Pièces ÉMISES, conservées telles quelles (un prix ne se réécrit pas) : `factures` (lignes `prixUnitaire`), `consultations` (`tarif`), `prescriptions` (`prix`, `prixAValider`), `demandesAnalyses`, `demandesImagerie`, `ordonnances`. Autre registre, non touché : prix d'achat et de vente des produits du stock (`produits`, `besoins`, `commandes`, `livraisons`).

Générateur (`apps/poste/tool/jeu_baguidi/socle.dart`) : constantes `motifTarifHerite`, `sourceTarifHerite`, `dateMarquage` et fonction `_provisoire` (supprimées) ; les cinq actes de médecine du travail avec leurs montants de démonstration (gardés dans le générateur pour fabriquer les pièces, jamais livrés).

Code Dart de l'application : aucune constante de prix provisoire ; une seule prestation à prix fixé, `tarPrestationsDecidees` (`packages/domaine/lib/src/tarifs/tarifs_decisions.dart` : `CERT-APT-2`, 5 000, note de la Direction du 16/11/2026, « à confirmer »), amorcée au démarrage par `TarifsPoste.amorcerDecisionsDirection` : NON modifiée, à trancher par la Direction (voir « Non vérifié »).

Fixtures de test : `apps/poste/test/fixtures/jeu_reference` (ancien jeu pseudonymisé, avec ses prix, lu par le générateur pour fabriquer les pièces et par les tests de parité) : inchangé.

## 2. Retrait

- Nouvelle dernière étape du générateur `tool/jeu_baguidi/sans_prix.dart` (branchée dans `tool/generer_jeu_baguidi.dart`) : retire les champs de prix et de marquage d'attente des fiches de référentiel et vide `versionsTarif`. Le jeu est régénéré (déterministe), seuls 5 fichiers changent : `actes`, `analyses`, `catalogueTarifs`, `referentiels`, `versionsTarif`.
- `apps/poste/lib/donnees/magasin.dart` : la garde des fiches de lecture (`tarGardeLecture`) tient le référentiel pour présent dès que les prestations existent (et non plus seulement quand une version existe) : un poste sans aucun prix ne laisse pas écrire un prix à la main dans `actes` ou `analyses`.
- Les écrans disaient déjà « à valider » / « Sans prix en vigueur » : aucun changement d'affichage nécessaire.

## 3. Validation en lot

- Domaine (`packages/domaine/lib/src/tarifs/tarifs.dart`) : `PrixProvisoire`, `tarPrixProvisoires` (les prix en vigueur marqués provisoires, sans proposition en attente ni changement à venir), `tarValiderProvisoiresEnLot` (geste, motif, sélection, secteur par ligne, refus nommé par ligne), `LotProvisoires`.
- Poste (`apps/poste/lib/donnees/tarifs_poste.dart`) : `TarifsPoste.validerProvisoiresEnLot` : une boucle sur `proposer(... valider, confirmerProvisoire)` (la décision unitaire), une ligne de journal par prix et une pour le lot. Correction au passage : une confirmation déposée par un fileul perdait `confirmerProvisoire` (la mère aurait refusé `PRIX_INCHANGE`) ; il est désormais déposé et relu.
- Écran (`apps/poste/lib/modules/cfg/cft_tarifs.dart`) : commande « Valider les prix provisoires (n) » sous les indicateurs de « Tarifs et prix » (clé `cft:valider-lot`), absente sans le geste `tarif_decider` et absente quand rien n'est provisoire ; modale : tableau code, prestation, non assuré, assuré, secteur, cases, « Tout cocher » / « Tout décocher », secteur (si une ligne cochée n'en a pas), motif ; récapitulatif (`cft:lot:recap`) avec les refus nommés.

## 4. Tests

Créés : `packages/domaine/test/tarifs_sans_prix_livre_test.dart` (cliquet du jeu livré + lot), `apps/poste/test/cfg_tarifs_lot_test.dart` (écran sans prix, lot, droits), `apps/poste/test/aide_prix.dart` (aides : `semerPrix`, `semerGrilleDeReference`, `jeuLivreAvecGrille`, `versionsDeTestMedecineTravail`).

Adaptés (ils lisaient les prix du jeu livré et posent maintenant leur grille) : `arbitrages_centre_test`, `arbitrages_prix_poste_test` (le doublon CERT-APT est posé par le test), `cfg_tarifs_provisoire_test`, `generer_jeu_baguidi_test` (le jeu n'a aucun prix), `m1_test`, `m3_chambres_test`, `m3_plan_lits_test`, `prix_achat_sync_test`, `prix_assure_a_definir_poste_test`, `specialites_test`, `tarifs_capture_poste_test`, `tarifs_import_poste_test`, `tarifs_jour_fileul_test`, `tarifs_poste_test`, `tarifs_sync_test`, `validations_fileul_depot_test`.
