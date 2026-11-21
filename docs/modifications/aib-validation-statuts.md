# Validation de l'AIB : « on n'arrive pas à changer le statut »

Date : 21/11/2026. Écrans : « Validations de l'AIB » (Paramètres) et « Acompte sur impôt (AIB) » (Comptabilité).

## 1. Ce qui a été constaté

Essai écran sur le jeu livré (`assets/donnees/jeu`), connecté en administrateur système, poste non rattaché : **les commandes de validation existaient déjà** (formulaire de chaque onglet et bouton « Enregistrer la validation »), et `fiscal_confirmer` est bien détenu par l'administrateur depuis le 20/11/2026. Ce que l'administrateur obtenait, onglet par onglet, avant la correction :

| Écran / onglet | Ce que l'écran offrait | Droit exigé | Administrateur |
|---|---|---|---|
| Barème AIB | tableau des versions, formulaire « Validation du barème AIB » tout en bas | droit d'éditer l'écran (pour voir la page) ET geste `fiscal_confirmer`, poste non rattaché, au moins une version non arrêtée | oui, mais aucun bouton sur la ligne du taux |
| Base des factures fournisseurs | note + formulaire | droit d'éditer l'écran, poste non rattaché | oui |
| Branchement IFU | tableau « situation → taux » + formulaire en dessous | idem | oui |
| Comptes de l'AIB | notes « à confirmer » + formulaire | idem | oui |
| Échéance de l'AIB | bouton « Modifier l'échéance » | idem | oui |
| Acompte sur impôt (AIB) | liste, bouton « Nouveau », « Confirmer » seulement dans le tiroir de détail d'une ligne | geste `fiscal_confirmer` pour « Confirmer » et pour le statut « Arrêté » | oui, mais caché dans le tiroir, sans message ni pointeur |
| Direction (même jeu) | barème en lecture (geste `fiscal_confirmer` non détenu d'origine) ; base, IFU, comptes offerts | | message « aib:arret:reserve » déjà présent |

## 2. Causes identifiées

1. **Aucun bouton à l'endroit où l'on regarde.** Le tableau des versions du barème, le tableau « situation → taux » et le tableau des comptes (« v1 Graine, à valider ») n'avaient aucune commande ; le formulaire se trouvait sous le tableau (plus bas que l'écran), avec un bouton générique « Enregistrer la validation ». Sur « Acompte sur impôt (AIB) », « Confirmer » n'apparaissait qu'après avoir ouvert le tiroir d'une ligne.
2. **Aucune vue d'ensemble** du statut : rien ne disait quelles validations restaient à faire, ni dans quel ordre.
3. **Absence de commande sans explication** sur « Acompte sur impôt (AIB) » (aucun message), et messages d'absence trop généraux ailleurs (ils nommaient des rôles en dur dans le texte, sans dire d'où venait le refus).
4. **Poste fileul rattaché** : toute la configuration de l'AIB est tenue par la mère (règle existante, voulue). Un administrateur connecté sur un fileul rattaché ne peut rien valider ; la note existait mais ne renvoyait pas clairement au poste principal.
5. **Décision de la clinique** : une fiche de rôle peut retirer le geste à l'administrateur (jamais lu par l'écran comme cause distincte).

Je n'ai pas pu reproduire une absence totale de commande pour l'administrateur sur un poste non rattaché avec le jeu livré. Si la Direction constate encore l'absence après cette correction, la cause est l'un des points 4 ou 5 (poste fileul rattaché, ou geste retiré à l'administrateur par une décision de fiche de rôle) : l'écran le dit maintenant en toutes lettres.

## 3. Ce qui a changé (pour l'utilisateur)

* En haut de « Validations de l'AIB » : un cadre **« Où en est la validation de l'AIB »** avec les quatre étapes (comptes, base, branchement de l'IFU, barème) et leur statut (« À valider (graine) », « Validés : Direction le 30/10/2026 », « 1 arrêtée sur 5 »). Il change aussitôt après chaque validation.
* Sous ce cadre, une phrase dit **ce que votre profil peut faire** ; si un droit manque, elle nomme le droit (`fiscal_confirmer` : « Confirmer un taux fiscal et arrêter un barème de l'AIB », ou le droit d'éditer l'écran), dit si c'est une décision de la clinique qui l'a retiré ou s'il n'est pas accordé d'origine, et comment l'obtenir (Administration, Rôles et permissions, Gestes réservés).
* Barème : un bouton **« Arrêter ce taux »** sur chaque version non arrêtée ; il choisit la version, pose la décision « arrêter » et amène au formulaire.
* Base, branchement de l'IFU, comptes : un bouton **« Valider cette version »** (tant que la version en vigueur est la graine) qui amène au formulaire.
* « Acompte sur impôt (AIB) » : un pointeur « Pour arrêter un taux » et un bouton « Valider le barème aux Paramètres » ; sans le droit, un message dans la page et dans le tiroir de la ligne.
* Poste fileul rattaché : message « Réglé sur la mère », aucune commande.

## 4. Processus de validation de l'AIB, pas à pas (pour l'utilisateur)

**Qui peut valider quoi.** Selon la matrice des droits (modifiable par l'administrateur, motif obligatoire) :

* comptes, base, branchement de l'IFU : tout profil qui peut **éditer** l'écran « Validations de l'AIB » : administrateur système, DAF, comptable, Direction ;
* arrêter un taux du barème : tout profil qui détient le geste **« Confirmer un taux fiscal et arrêter un barème de l'AIB »** : administrateur système, DAF, comptable d'origine. **La Direction ne le détient pas d'origine** : l'administrateur peut le lui accorder à la fiche de rôle (décision à prendre par la Direction ; je n'ai pas modifié les origines du geste) ;
* l'aide-comptable et l'assistant de direction lisent seulement ;
* un poste **fileul rattaché** ne valide rien : on le fait sur le poste principal (la mère), la configuration est reprise ensuite.

**Dans quel ordre.**

1. *Comptes de l'AIB.* Onglet « Comptes de l'AIB » : on lit les quatre comptes proposés (4492, 4478, 891, 401000), marqués « à confirmer par l'expert-comptable ». Quand l'expert-comptable a répondu, cliquer sur « Valider cette version » (ou modifier les comptes), saisir la date d'effet, le décideur, la date de la décision et le motif (par exemple : « avis de l'expert-comptable du … »), puis « Enregistrer la validation ». Le tableau passe de « v1 Graine, à valider » à « v2 En vigueur, Validée » ; les pièces déjà passées gardent leurs comptes.
2. *Base de l'AIB des factures fournisseurs.* Onglet « Base des factures fournisseurs » : choisir hors taxes ou montant facturé, mêmes champs de décision, enregistrer.
3. *Branchement de l'IFU.* Onglet « Branchement IFU » : vérifier la longueur de l'IFU, les deux situations présumées et le **taux de repli** (jamais inventé : à fournir par la Direction), enregistrer. Ce branchement **lit** le taux au barème : il n'en arrête aucun.
4. *Barème.* Onglet « Barème AIB » ou écran « Acompte sur impôt (AIB) » : pour chaque version non arrêtée, « Arrêter ce taux », date d'effet, décideur, date de décision, motif (texte réglementaire reçu), enregistrer. **L'application n'arrête jamais un taux d'elle-même** : le 5 % est arrêté (07/09/2026) ; **1 % et 3 % restent « non arrêtés, à valider »** tant que la Direction ne décide pas.

Tant que 1 % et 3 % ne sont pas arrêtés, le tableau « situation → taux » affiche « aucun taux arrêté : repli à 0 % (au barème, non arrêté : 1 %) » pour les trois situations concernées : c'est normal, ce n'est pas une panne.

**Chaque validation** : motif obligatoire (refus nommé sinon : `PARAM_MOTIF_ABSENT`, `AIB_MOTIF_ABSENT`), décideur et date de décision obligatoires, auteur et rôle tracés (`saisiPar`, journal RG-12), une **version datée de plus** (rien n'est écrasé : la graine reste), statut affiché changé aussitôt (badge de l'étape, tableau des versions, note « à confirmer » levée).

**Ce qui reste à faire par l'expert-comptable** (sources à citer au motif) : confirmer les comptes 4492 (AIB subi), 4478 (AIB retenu), 891 (imputation) et 401000 (fournisseur) au plan SYSCOHADA de la clinique (aucune source consultée ne confirme 4492 pour l'AIB subi) ; confirmer la base (hors taxes ou facturé) ; produire le texte réglementaire des taux de 1 % et de 3 % et de leur champ d'application (loi de finances, communiqué de la DGI) pour que la Direction les arrête. Rien de cela n'a été inventé dans le code.

## 5. Fichiers modifiés

* `apps/poste/lib/modules/cfg/cfg_validations_aib.dart` : cadre de synthèse (`_Synthese`), messages d'absence par onglet (`_messageSansEcriture`, `_enteteValidation`), colonne « Arrêter ce taux », boutons « Valider cette version », formulaires atteignables par défilement.
* `apps/poste/lib/modules/cfg/cfb_confirmations.dart` : `messageSansDroitConfirmer` dit le droit (code), la cause (retiré par la clinique ou non accordé) et comment l'obtenir ; aucun nom de rôle.
* `apps/poste/lib/modules/m12/cpd_aib.dart` : pointeur de validation, message sans droit, message dans le tiroir de la ligne.
* `apps/poste/test/aib_validation_statuts_test.dart` (nouveau, 13 tests) ; `test/cfg_validations_aib_test.dart` et `test/m12_aib_test.dart` ajustés (voir ci-dessous).
* Aucun changement de `packages/domaine` ni de `gestes_reserves.dart` (aucun littéral de rôle ajouté).

## 6. Tests

* Nouveau `aib_validation_statuts_test.dart`, sur le jeu livré, rôle `admin` : état des lieux des cinq onglets ; comptes, base, branchement de l'IFU et barème validés avec version datée, auteur, journal, statut changé aussitôt ; le 3 % reste non arrêté quand le 1 % est arrêté ; refus nommés (motif absent), geste retiré (message « RETIRÉ » et code du geste), Direction sans le geste, lecture seule (message par onglet), poste fileul rattaché, écran « Acompte sur impôt (AIB) » sans le geste.
* Non-régression : `cfg_validations_aib_test`, `cfg_fiscal_validee_test`, `cfg_fiscal_test`, `m12_aib_test`, `fiscal_confirmer_poste_test`, `echeances_installation_test` (modification de l'échéance par l'administrateur), `m7_aib_subi_test`, `m7_retenue_aib_test`. Domaine : `cpd_aib_subi`, `cpd_bareme_aib`, `cpd_parametres_aib`, `cpd_retenue_aib`, `aib_parametres`, `aib`, `fiscal_confirmations`, `gestes_reserves`, `roles_en_dur_global`.
* Deux tests existants ajustés : « Lecture seule » apparaît désormais dans la note de tête et dans chaque onglet (`findsWidgets`) ; `m12_aib_test` attendait encore que l'administrateur soit refusé à l'arrêt, ce qui n'est plus vrai depuis le 20/11/2026.

## 7. Limites

* L'absence totale de commande chez l'administrateur sur un poste non rattaché n'a pas été reproduite : si elle persiste sur le poste de la Direction, vérifier d'abord s'il s'agit d'un fileul rattaché, puis si le geste a été retiré à l'administrateur (l'écran le dit désormais).
* Le droit d'arrêter un taux n'est pas accordé à la Direction d'origine : décision à prendre par elle (origine proposée du geste : comptable, DAF, administrateur).
* Aucun essai visuel (captures) ni sur poste réel avec mère et fileul ; le défilement vers le formulaire n'est pas vérifié à l'écran.
* Le cliquet des valeurs en dur signale `cfb_notifications.dart` (1 valeur, « 125 ») : écart déjà présent dans cette copie, hors périmètre.
