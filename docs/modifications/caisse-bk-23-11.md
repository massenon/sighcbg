# Caisse : décisions BK, écritures du crédit patient (option A), catégorie « Consommable » (23/11/2026)

Branche `tr-t6`. Décisions de la Direction du 23/11/2026 (« Caisse BK » et « Consommable », section de `DECISIONS-2026-11-21.md`) plus les compléments BK du coordinateur. Complète `caisse-sessions-analyse-23-11.md` et `caisse-suites-23-11.md`.

## 1. Écritures du crédit patient : OPTION A (Direction, 23/11/2026)

Décision de la Direction : dans ce logiciel le produit (706) est constaté à l'ENCAISSEMENT (la facturation n'écrit pas de 411 sur la part du patient) ; l'imputation d'un crédit patient sur une pièce EST donc l'encaissement de cette pièce et constate le 706 (Dr 4191 / Cr 706). Cela remplace la version précédente (Dr 4191 / Cr 411). L'option B (produit constaté à la facturation) est écartée pour l'instant. Désormais (comptes lus de paramètres, graines « à valider » par le comptable, `ComptesCaisse` dans `packages/domaine/lib/src/caisse/comptes_caisse.dart`) :

| Opération | Écriture |
|---|---|
| (a) Trop-perçu conservé (`conserverTropPercu`) | Dr 571 caisse / Cr 4191 `caisse.compteCreditPatient` (graine 419100). Entrée d'espèces de la session ; rattaché au dossier du patient, jamais au caissier |
| (b) Imputation d'un crédit sur une pièce (type de versement `credit_patient`) | Dr 4191 / Cr 706. Le 706 est le compte de produit de l'encaissement en espèces de la même pièce (`comptePrestations`, même ventilation, jamais plus que le montant de la pièce) ; si c'est le premier versement, la créance de l'assureur s'écrit comme pour tout versement. Aucun mouvement d'espèces, jamais 411 |
| (c) Remboursement du crédit (bon `source: credit`, `rembourserBon`) | Dr 4191 / Cr 571 |
| (d) Facture payée remboursée sur avoir ou retour validé | avoir : Dr 706 (ou compte de rabais `caisse.compteProduitAvoir`) / Cr 4191 (le crédit patient, `emettreAvoir(compteCreance:)`), puis remboursement : Dr 4191 / Cr 571. Net : Dr 706 / Cr 571, SANS 411 (aucun 411 n'ayant été écrit à l'encaissement). Un avoir payé en espèces à l'émission reste Dr 706 / Cr 571. Les avoirs de facture à une entreprise gardent le 411 (créance constatée à l'émission) |
| Annulation d'une imputation (`contrepasserReglement`) | Dr 706 / Cr 4191 (le crédit renaît) ; aucun cas particulier : le « compte de trésorerie » du versement est le 4191 |

Compléments : le caissier CHOISIT, de façon tracée, de RENDRE un trop-perçu (`rendreTropPercu`, aucun crédit, aucune écriture) ou de le LAISSER AU CRÉDIT ; un crédit ne périme pas, un état de vieillissement (`vieillissementCredits`, colonne « Âge du plus ancien crédit » de l'écran Crédits patients) sert le comptable ; un crédit solde une facture y compris la sortie d'hospitalisation (seul le solde change, signatures et constat du gardien restent exigés), geste d'imputation journalisé ; refus nommés `CREDIT_INSUFFISANT` (ancien `CREDIT_PATIENT_INSUFFISANT`) et `CREDIT_AUTRE_PATIENT` ; un bon de restitution se rattache au trop-perçu (reçu d'origine, cumul plafonné). L'acompte non affecté (lié à sa pièce) et le crédit patient (fiche au dossier, sans pièce) sont deux concepts : seul le second est implémenté ici.

DÉCISION DU 23/11/2026 (remplace le point d'attention du comptable) : option A, voir ci-dessus. Vérifié : écriture équilibrée (RG-10) ; une annulation ne se rejoue pas (`VERSEMENT_DEJA_ANNULE`) ; le produit imputé est plafonné au crédit et au dû de la pièce (les versements ne dépassent jamais le dû). Un avoir ou un crédit antérieur à cette décision, crédité au 411, se reclasse à la main (4191). Les comptes 4191, 471, 658, 758 ne sont pas au plan semé du jeu : le comptable les crée ou remplace les paramètres.

## 2. Décisions BK

| Réf. | Réalisation |
|---|---|
| BK 3 | Une session par agent et par guichet par défaut. Réglage `caisse.plusieursSessionsParGuichet` (défaut non) : plusieurs sessions par guichet SEULEMENT si chacune porte son tiroir (champ « Tiroir » à l'ouverture, unique parmi les sessions ouvertes) ; refus nommés `SESSION_POSTE_DEJA_OUVERT` (qui nomme le réglage), `SESSION_TIROIR_REQUIS`, `SESSION_TIROIR_DEJA_UTILISE`. Le fond attendu se compare à la clôture du même tiroir |
| BK 10 | Le caissier clôture SEUL (EN_ATTENTE_VALIDATION) ; la validation (`caisse_valider_cloture` : DAF, comptable, réglable RBAC) vient après et n'est jamais le fait de l'agent de la session, comptable compris (`CLOTURE_VALIDEE_PAR_SON_AGENT`). Une session en attente n'empêche pas d'en ouvrir une autre ; son fond attendu est « à confirmer » (`attenduAConfirmer`, alerte `FOND_ATTENDU_A_CONFIRMER`) |
| BK 12 | Écart non nul : écriture équilibrée au compte d'ATTENTE `caisse.compteAttenteEcart` (471). Le comptable (geste `caisse_qualifier_ecart`, origine comptable, réglable) qualifie : manquant (Dr 658 `caisse.compteEcartManquant` / Cr 471) ou excédent (Dr 471 / Cr 758 `caisse.compteEcartExcedent`) par un mouvement de RÉGULARISATION daté et motivé ; la session close n'est jamais réécrite ; l'agent de la session ne qualifie jamais son écart ; refus nommés `ECART_*` |
| BK 5 | Coupures par défaut : billets 10 000, 5 000, 2 000, 1 000, 500 ; pièces 500, 250, 100, 50, 25, 10, 5 (graine « à valider » ; la pièce de 200 de la première livraison est retirée) |
| BK 1 | Vocabulaire à l'écran : « fond de caisse reporté » (ouverture, session, brouillard), « crédit patient », « reliquat » = reste dû d'une facture |
| BK 4 | Le verrou couvre la caisse ET la vente de la pharmacie : la pharmacie ne vend ni n'encaisse jamais seule, la délivrance exige une ligne réglée, et toutes les portes d'encaissement passent par `encaisserFacture` (verrou `SESSION_CAISSE_REQUISE`) ; test avec une pièce de pharmacie. OUVERTURE RAPIDE (fond 0, motif obligatoire `OUVERTURE_RAPIDE_MOTIF_REQUIS`, journalisée) : bouton « Ouverture rapide (urgence) » à côté de « Ouvrir ma caisse » |
| BK 13 | UN geste de validation d'un remboursement : `caisse_valider_bon_retour` (identifiant technique inchangé, libellé « Valider un remboursement »), origine pharmacien, comptable, DAF. Retour de médicament : ce geste suffit ; autres motifs : il faut aussi le geste de validation financière (`caisse_valider_cloture`) : `BON_VALIDATION_MOTIF_FINANCIER`, aucun rôle écrit en dur ; la commande est absente pour qui ne la détient pas. Le gestionnaire de stock valide par le seul RBAC (fiche de rôle). La file « Remboursements à effectuer » s'affiche à l'ouverture (existait, vérifiée) |
| Approvisionnement | Geste `approvisionner_caisse` (DAF, comptable par défaut, RBAC) : le mouvement porte l'auteur (`approuvePar`) et le caissier ; session ouverte choisie à l'écran ; équilibré (Dr 571 / Cr coffre) ; seuil de liquidité `caisse.reserveLiquidite` vide (0) par défaut |
| Synchronisation | Session sur UN poste, famille A, jamais vers un téléphone (déjà), numéro `SC-AAAA-nnnn` (provisoire au poste, rang de la mère) ; la mère refuse au rejeu un versement ou mouvement daté après la clôture de sa session (`SESSION_CLOTUREE_REJEU`, `refusRejeuSessionCloturee`, la régularisation d'écart passe) |
| Remboursements & annulations | Écran existant ÉTENDU, collection `remboursements` gardée (RG-14) : chaque opération porte désormais `sessionId`. Le versement d'origine et les statuts à valider / validé / payé de CET écran ne sont PAS faits (les bons de retour portent déjà ces statuts dans leur écran) |

## 3. Catégorie « Consommable » distincte

- Catégorie de garantie `consommable` (« Consommables et petit matériel », `libelles.m9.categoriesGarantie`, 17 catégories) : `categorieLigne('consommable')` la rend ; le taux de couverture se règle par assureur et par catégorie dans la grille des garanties de la convention (en base). Sans garantie saisie, la ligne n'est pas couverte et le dit (« Aucune garantie pour la catégorie »). Aucun taux inventé : les assureurs existants n'ont pas de ligne « consommable » tant que la clinique ne l'a pas saisie (avant, ces lignes suivaient la garantie « médicament »).
- Pas de contrôle d'allergie à la délivrance pour les produits de catégorie `conso_medical` et `petit_materiel` (`allergenesEnConflit`). À signaler à la Direction : un consommable à base de latex n'est plus contrôlé.
- Péremption suivie seulement s'il existe une date (déjà le cas de `lotFefo` : un lot sans date reste délivrable ; test ajouté).
- Le brouillard par catégorie reprend `consommables` ; vérifié pour la vente de pharmacie et la caisse manuelle.

## 4. Paramètres ajoutés (écran « Paramètres de caisse », geste `caisse_parametres`, déposables depuis un fileul)

`caisse.compteCreditPatient` (419100), `caisse.compteAttenteEcart` (471000), `caisse.compteEcartManquant` (658000), `caisse.compteEcartExcedent` (758000), `caisse.compteProduitAvoir` (706000), `caisse.plusieursSessionsParGuichet` (non). Tous avec défaut, versionnés par date, « à valider ».

## 5. Fichiers

Domaine : `caisse/comptes_caisse.dart` (nouveau), `caisse/session_caisse.dart`, `caisse/versements.dart`, `caisse/parametres_caisse.dart`, `caisse/avoir.dart`, `caisse/emission.dart`, `droits/gestes_reserves.dart`, `parametres/definitions.dart`, `validation/reglage_depose.dart`, `numerotation/semences_numerotation.dart`, `stock/delivrance_lignes.dart`. Sync : `packages/sync_dart/lib/src/mere.dart`. Poste : `donnees/session_caisse_poste.dart`, `donnees/parcours_caisse.dart`, `modules/m8/session_ecrans.dart`, `credits_patients.dart`, `parametres_caisse.dart`, `avoirs.dart`, `remboursements.dart`.

## 6. Tests

Domaine : `session_caisse_bk_test.dart` (nouveau, 28 cas), `parametres_caisse_test.dart`, `session_caisse_test.dart`, `allergie_delivrance_test.dart`, `ass_m9_test.dart`, `gestes_reserves_test.dart`, `roles_en_dur_global_test.dart` (255 -> 259 sites : origines des gestes `caisse_qualifier_ecart`, `approvisionner_caisse` et DAF sur la validation d'un remboursement), `numerotation_test.dart`. Poste : `m8_caisse_bk_test.dart` (nouveau), `m8_sessions_caisse_test.dart`, `m8_caisse_suites_test.dart`, `m8_remise_consommable_test.dart`. Sync : `rejeu_session_cloturee_test.dart` (vraie mère). Cliquets : identité 0, inventaire en dur conforme, rbac 22/22.

## 7. Limites

- Écrans non essayés dans l'application réelle ; pas de capture ni de manuel régénéré (`docs/manuels/src/admin/references.json` n'est pas mis à jour).
- Option A (23/11/2026) : l'avoir d'une pièce JAMAIS encaissée (aucun 706 créé) débite tout de même le 706 ; non traité ici.
- Écran « Remboursements & annulations » : seul `sessionId` est ajouté.
- Banc de synchronisation Node non rejoué ; suite complète du poste non lancée (20-25 minutes) ; PostgreSQL non vérifié.
- Hors de ma portée et déjà en échec : `assistant_ecran_droits_test` (domaine, copies embarquées de `rolesBase.json`, rôle pharmacien rouvert par un lot antérieur).
