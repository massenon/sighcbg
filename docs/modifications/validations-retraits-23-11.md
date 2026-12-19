# Retraits de validations et amélioration de l'activation de la mère (23/11/2026)

Décisions de la Direction du 23/11/2026. Chaque écart avec la maquette est voulu et daté.

## 1. Jeux d'importation : plus de validation manuelle

« La validation est comme les autres, "Supporté" : on ne va pas faire encore une validation manuelle. »

- Le jeu « catalogue des analyses » (seul jeu en `proposition`) passe en `supporte` (`packages/domaine/lib/src/import/jeux_import.dart`) ; sa limite (seule l'entrée du catalogue est créée) reste dite, sans le préfixe « PROPOSITION À VALIDER ».
- La famille de validation `jeux_import` est retirée du registre (`packages/domaine/lib/src/validation/validation.dart`), donc du centre des validations en attente. Les vecteurs `validation.json` n'en portent plus (14 familles au lieu de 15).
- Écran d'un jeu (`apps/poste/lib/modules/imp/imp_ecrans.dart`) : plus de bouton de validation, de note « Proposition à valider », de badge « Validé (…) » ; l'indicateur « Statut du jeu » dit « Supporté ». Aucun refus ne bloquait l'import d'un jeu non validé (la validation était seulement affichée) : rien d'autre à retirer.
- Inchangé : le journal des lots d'import, les autres validations (AIB, fiscal, tarifs, fiches d'aide, modèles, etc.).
- Anciennes validations déjà écrites (fiches `VRF-imp-analyses`) : conservées en base, simplement plus lues (RG-14).

## 2. Champ « Texte cité » de la confirmation fiscale

- Le champ obligatoire est retiré de la modale (`cfb_confirmations.dart`) ; le motif (obligatoire) suffit.
- Domaine (`confirmations_fiscales.dart`) : le refus `TEXTE_REQUIS` et le paramètre `texteRequis` disparaissent. Le barème de l'ITS reste « à confirmer » tant qu'aucune confirmation n'est enregistrée, et ne l'est plus que par l'absence de confirmation (plus par l'absence de texte).
- Conservé : le champ facultatif « Texte cité (facultatif) » de « Nouvelle version », et l'affichage du texte dans l'historique quand il existe.

## 3. Bandeaux de la « Configuration fiscale (MECeF) »

Retirés comme blocs affichés : le bandeau « AIB : Facture d'un patient… » (clé `mecef:config-aib`), le bandeau orange « Le régime exonéré est celui relevé sur la facture de référence certifiée MECeF… » et l'aide courte du champ « Régime de TVA ». Les règles de calcul et la mention `mecefMentionFacturePatient` (affichée à la caisse, en facturation, sur la facture) sont inchangées.

## 4. Activation de la mère

- Aide du champ « Adresse du relais web » : « C'est le site du RELAIS web (hébergé sur Internet, ou un relais local d'essai), pas l'adresse de cet ordinateur ni de la mère. »
- Refus nommé `relais_adresse_de_la_mere` AVANT toute requête (`apps/poste/lib/mere/activation.dart`) : l'adresse est celle de ce poste (localhost, 127.x, `::1`, ou une adresse réseau de la machine) avec le port du service de la mère (9000, `portMereParDefaut`). Geste : « Saisissez l'adresse du site du relais web ». Un relais local d'essai sur un autre port n'est pas touché.
- Messages sans texte d'exception : `relais_injoignable` (déjà), `relais_refuse` (réponse qui n'est pas du JSON du relais : page HTML d'un autre service, corps illisible ; ne lève plus une `FormatException` brute) et `service_non_demarre` (ne reprend plus `$e`).
- Tests : `activation_test.dart` (refus avant requête, relais d'essai accepté, réponses HTML / JSON non objet / refus nommé / injoignable).

## 5. Deux cadres pédagogiques supprimés

- « Ce que la validation écrit » (inventaire du stock, `apps/poste/lib/modules/m6/mvt_inventaire_feuille.dart`) : trois notes (RG-03, magasin compté, article non compté).
- « Ce que l'ouverture engage » (ouvrir un dossier patient, `apps/poste/lib/modules/m1/patients.dart`) : trois notes (RG-01, RG-09, date de naissance inconnue).
Les règles et les refus nommés restent dans le code. Non supprimés, à la décision de la Direction : « Ce que le cycle finance » (`m12/cpc_bfr.dart`), « Ce que le dossier engage » (`m2/cs_dossiers.dart`), « Ce que le cahier engage » (`m4/mat_dossier.dart`), « Ce que fait la reprise » (`mere/mrd_reprise_poste.dart`), « Ce qui fait foi » (`m12/cpe_liasse_import.dart`).

## Tests touchés (écarts voulus datés)

`validation_test.dart` et `vecteurs/validation.json` (14 familles), `import_test.dart` (statut des analyses), `paie_baremes_dates_test.dart`, `fiscal_confirmer_poste_test.dart`, `validation_ecrans_test.dart`, `mecef_test.dart`, `activation_test.dart`, `parite_ecrans_test.dart` (libellé « valider » du jeu des analyses retiré par décision).
