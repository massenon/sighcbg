# Caisse : suites de la caisse par sessions (23/11/2026, nuit)

Branche `tr-t2`. Réponses de la Direction du 23/11/2026 (nuit), lignes « Caisse » de `DECISIONS-2026-11-21.md`. Complète `caisse-sessions-analyse-23-11.md` (section C, « ce qui reste »).

## Ce qui est fait

| Réponse de la Direction | Réalisation |
|---|---|
| Paramètres de caisse (compte du coffre, fond fixe, coupures, réserve de liquidité, seuil de remise) | Écran `m8-parametres-caisse` (« Paramètres de caisse »), réservé au geste `caisse_parametres` (administrateur et DAF d'origine ; la fiche de rôle accorde ou retire : l'écran n'est ouvert qu'à ses détenteurs, `DonneesNavigation.adapterMatrice`). Les quatre montants sont des paramètres datés (`caisse.compteCoffre`, `caisse.fondDeCaisseFixe`, `caisse.reserveLiquidite`, `caisse.seuilRemisePct`) posés sous le geste, depuis n'importe quel poste (la mère écrit, un fileul dépose : `reglagesSousGeste`). Le compte du coffre se choisit parmi les comptes de trésorerie du plan, jamais la caisse (`COFFRE_COMPTE_EST_LA_CAISSE`, `COFFRE_COMPTE_INCONNU`). Les coupures du franc CFA sont un référentiel éditable (créer, modifier, archiver, restaurer ; refus nommés `COUPURE_VALEUR_INVALIDE`, `COUPURE_NATURE_INCONNUE`, `COUPURE_DOUBLON`, `COUPURE_DERNIERE_EN_SERVICE`) ; les valeurs d'attente sont enregistrées avant la première modification. |
| Seuil de remise exceptionnelle | Paramètre daté `caisse.seuilRemisePct` : PROPOSITION de 10 % du brut de la pièce, libellée « proposition à valider », dite à l'écran, jamais présentée comme arrêtée. Appliquée à l'émission (`facturation.dart`) : au-delà, refus nommé `REMISE_AU_DELA_DU_SEUIL` sauf si le rôle détient le geste `caisse_autoriser_remise` (administrateur et DAF, origine proposée à valider) ou si un responsable qui le détient autorise (modale, nom tracé sur la pièce : `remiseAutorisePar` ; `REMISE_AUTORISATION_INVALIDE` si son rôle ne le détient pas). |
| Crédit patient | Écran `m8-credits-patients` (« Crédits patients (avoirs à rendre) ») : par patient, solde, historique (avoir, bon, remboursement, imputation), proposition de remboursement (bon, validé puis payé comme avant), IMPUTATION sur une pièce. L'imputation est un versement du type intégré `credit_patient` (`reglerParVersements`, paramètre `creditPatient`) : aucun mouvement d'espèces, écriture équilibrée débit 411 (le crédit est consommé) contre crédit 706 (recette de la pièce), plafonnée au solde (`CREDIT_PATIENT_INSUFFISANT`, `CREDIT_PATIENT_INDISPONIBLE`). Le solde (`soldeCredit`) = avoirs non remboursés en espèces − remboursements − bons promis − imputations (contre-passations déduites) ; un bon qui le dépasse est refusé (`BON_DEPASSE_CREDIT`). À l'encaissement, « Crédit patient » s'offre comme type de versement quand le patient a un solde. |
| Deux sens du mot « reliquat » | `m8-reliquats` garde son sens (reste dû d'une facture) et se titre « Reliquats de factures (restes dus) » ; le nouvel écran se nomme « Crédits patients (avoirs à rendre) ». Le libellé de ruban « Reliquats » (manifeste engendré) n'est pas modifié. |
| Pharmacien et bons de retour | `DonneesNavigation.ecransOuvertsParGeste` : tout rôle qui détient `caisse_valider_bon_retour` lit l'écran des bons (lecture seule) même si son profil n'ouvre pas la caisse ; il valide par le geste, ne propose ni ne rembourse, et n'obtient pas « Caisse ». Dérivé des gestes en force (fiche de rôle comprise), pas écrit pour un rôle. |
| Nature « Consommable » | Nature de ligne `consommable` (facturation : « Consommable », articles = produits du stock de catégorie `conso_medical` ou `petit_materiel`, `categoriesProduitConsommable`) ; « Médicament » ne les propose plus. Graine de la nature de FACTURE « Consommables » (code CSMB, « à valider », identifiant fixe `NATCSMB`) ajoutée en base à la création de la collection `naturesFacture`. Le brouillard ventile médicaments / consommables / actes. |
| Alimentation de caisse depuis le coffre | Parcours vérifié et testé de bout en bout : compte du coffre réglé par le geste (version datée) → écran « Alimenter » → mouvement interne (`mouvementsCaisse`), écriture débit 571 contre le compte du coffre paramétré (RG-10), espèces de la session augmentées sans recette, alerte de liquidité qui tombe ; refus nommé tant que le coffre n'est pas réglé. |
| Contre-passation par le comptable | Déjà sans verrou de session (le geste est `versement_annuler`) et rattachée à sa session s'il en a une (`rattacher`) : désormais testée dans les deux cas ; l'annulation d'une imputation rend le crédit au patient. |

## Écarts et choix à valider

- Le geste `caisse_autoriser_remise` a pour origine PROPOSÉE l'administrateur et la DAF (aucune réponse ne nomme le rôle autorisé). Le seuil est une proposition de 10 %.
- Le consommable garde la catégorie de garantie « médicament » (`categorieLigne`) : la ventilation du brouillard change, pas la prise en charge de l'assurance. À valider.
- L'écriture d'imputation du crédit est débit 411 / crédit 706 (cohérente avec l'avoir qui crédite le 411) ; à valider par le comptable.
- Le rôle « pharmacien » d'origine est archivé dans la matrice engendrée : l'écran des bons lui est ouvert dès que la clinique le rouvre (fiche de rôle du 06/11/2026), pas avant. Les droits que cette fiche lui donne par ailleurs (« modules M1 à M10 rouverts avec tout ») restent une décision de la Direction : le restreindre à la seule validation des bons passe par la fiche de rôle.
- L'autorisation d'une remise nomme un responsable (liste des utilisateurs dont le rôle détient le geste) ; elle ne demande pas son mot de passe : la trace est nominative, pas une double authentification.
- Le type « Crédit patient » apparaît dans l'état de caisse par modalité et le brouillard comme un mode (il n'est pas de l'espèce : la session ne le compte pas dans le théorique).

## Fichiers

Domaine : `packages/domaine/lib/src/caisse/parametres_caisse.dart` (nouveau), `.../caisse/versements.dart`, `.../caisse/session_caisse.dart`, `.../caisse/emission.dart`, `.../droits/gestes_reserves.dart`, `.../droits/matrice.dart`, `.../parametres/definitions.dart`, `.../validation/reglage_depose.dart`.
Poste : `apps/poste/lib/modules/m8/parametres_caisse.dart`, `.../m8/credits_patients.dart` (nouveaux), `m8/facturation.dart`, `m8/saisie_versements.dart`, `m8/caisse.dart`, `m8/paiements.dart`, `m8/reliquats.dart`, `donnees/session_caisse_poste.dart`, `donnees/parcours_caisse.dart`, `donnees/magasin.dart`, `core/donnees_navigation.dart`, `modules/registre.dart`.

## Tests

Domaine : `parametres_caisse_test.dart` (nouveau) ; `gestes_reserves_test.dart` et `roles_en_dur_global_test.dart` (227 -> 231 sites : origines des deux nouveaux gestes). Poste : `m8_caisse_suites_test.dart` et `m8_remise_consommable_test.dart` (nouveaux). Cliquets : identité 0, inventaire en dur conforme.

## Limites

- Écrans non essayés dans l'application réelle, pas de capture ni de manuel.
- Banc de synchronisation non rejoué (aucune collection nouvelle ; les paramètres voyagent par la collection `parametres` existante).
- Pas de saisie du mot de passe du responsable qui autorise une remise.
- Un client libre (sans dossier) n'a pas de crédit patient.
