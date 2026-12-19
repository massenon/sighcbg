# Raccords restants des règles (07/12/2026)

Quatre raccords posés à l'identique dans les deux installations (mêmes hunks, fins de ligne de chaque fichier conservées). Aucun commit, aucun fichier supprimé, `rbac.json` et `manifeste.json` non touchés. Sources : `docs/prd/DECISIONS-2026-11-21.md` (AIB du 01/12, référentiel SYSCOHADA et visa des chefs de service du 07/12), `docs/prd/PRD-vague2-2026-12-06.md` § 5 bis (6 bis, 6 septies, 6 undecies, 6 septdecies), `docs/modifications/integration-07-12.md` (« Reste »).

## 1. Trésorerie par mode dans les règlements d'assurance

| Fait | Fichiers |
|---|---|
| Le règlement d'une compagnie débite le compte de trésorerie DE SON MODE, lu en base à la date du règlement (`comptabilite.comptesTresorerieParMode` : chèque 513, virement 521, Mobile Money 552, espèces 571 par défaut, à valider par le comptable), et non plus la seule lecture du registre global. | `apps/poste/lib/donnees/facture_compagnie_poste.dart` (`reglerFactureCompagnie`) |
| Qui porte l'AIB (décision du 01/12) : la compagnie la RETIENT (débit de l'AIB subi, 449, trésorerie = montant − AIB) ou la clinique l'AJOUTE (trésorerie = montant + AIB, crédit de l'AIB retenu, 447). Comptes lus aux paramètres de l'AIB à la date du règlement. Refus nommé si le compte manque ou si le sens est inconnu. | `packages/domaine/lib/src/assurances/ass_regles.dart` (`assReglerMere`, `assAibRetenuParCompagnie`, `assAibAjouteParClinique`), `ass_recouvrement.dart` (`assReglerBordereau`) |
| Écran du règlement : choix « Sans AIB / La compagnie retient l'AIB / La clinique ajoute l'AIB », taux saisi. | `apps/poste/lib/modules/m9/facture_mere.dart` |
| RG-10 : chaque écriture équilibrée (contrôle commun `cpaRefusEquilibreAuto` déjà en place avant l'écriture). | — |

Test : `packages/domaine/test/ass_reglement_tresorerie_test.dart` (compte par mode, correspondance modifiée, défaut ; AIB retenue et ajoutée ; refus nommés ; équilibre).

## 2. Produits et actes « exclus » de la couverture

Le marquage existant est celui de la convention du souscripteur (`actesExclus`, `produitsExclus`, écran « Conventions »), déjà lu par la cascade de la caisse (`repartir`) : part assureur 0, le patient paie tout. Il manquait de le porter sur la pièce et de le dire.

| Fait | Fichiers |
|---|---|
| La ligne émise porte `exclu: true` (facture principale et facture de rang 2). | `packages/domaine/lib/src/caisse/emission.dart` |
| La facture A4 dit « — Exclu de la couverture » dans la désignation ; le ticket (deux gabarits) l'imprime sous la ligne (`mentionExcluCouverture`, champ `mention` de `LigneArticle`). | `packages/domaine/lib/src/impression/ticket.dart`, `apps/poste/lib/modules/m8/commun.dart`, `apps/poste/lib/modules/mecef/commun.dart` |

Le statut d'assurance d'un PRODUIT du stock (`assurance: 'exclu'`, fiche produit M6) reste INDICATIF, comme l'écran le dit : la convention de la compagnie décide. Le relier au calcul demanderait que la caisse copie ce champ sur ses lignes : non fait, à décider.

Test : `packages/domaine/test/exclu_couverture_caisse_test.dart`.

## 3. Numérotation hors ligne des bons M10 et des factures à la compagnie

Même mécanisme que les bons de besoins et les commandes : chaque poste rattaché tire dans la PLAGE que la mère lui réserve (`PlagesNumeros`, carnet par série et par année, deux plages ne se chevauchent jamais, refus nommé chez la mère) ; plage épuisée hors ligne, une référence provisoire de la série ; poste autonome, la règle historique.

| Fait | Fichiers |
|---|---|
| Bons de prise en charge du personnel (série `rh.bons-personnel`, carnet `bonsPersonnel`). | `apps/poste/lib/modules/m10/rhc_assurance_service.dart` |
| Factures à la compagnie (série `assurances.factures-meres`, carnet `facturesMere`), à l'émission et à la validation du brouillon (numéro tiré APRÈS la confirmation). | `apps/poste/lib/donnees/facture_compagnie_poste.dart` (`numeroFactureCompagnie`), `apps/poste/lib/modules/m9/facture_mere.dart` |

Test : `apps/poste/test/numerotation_hors_ligne_m10_compagnie_test.dart` (deux postes hors ligne qui émettent en alternance : aucun doublon ; plage épuisée : provisoire ; poste autonome : règle historique).

Limite : un bon M10 refusé par le stock après le tirage laisse un trou dans la série (les deux autres limites sont levées, voir « Compléments »).

## 4. Visa des chefs de service dans les écrans

Règle au domaine (`validation/visa_service.dart`), colle au poste `apps/poste/lib/donnees/visa_service_poste.dart`, commande commune `apps/poste/lib/modules/visa_service_commande.dart`. Paramètre `validations.visaChefService` lu en base à la date, désactivé par défaut : inactif, rien ne change.

| Écran | « Viser » (au seul chef du service, absent sinon) | Validation finale refusée sans visa (`VISA_SERVICE_REQUIS`) | Fichiers |
|---|---|---|---|
| Expressions de besoins (M7) | sur un bon qui attend l'arbitrage | « Valider le besoin » de la Direction (poste mère ou seul, et avant dépôt sur un fileul) | `modules/m7/besoins_expression.dart` |
| Propositions de planning (M10) | sur une proposition à valider | `PlanningRhPoste.trancherProposition` | `modules/m10/rhb_propositions.dart`, `donnees/planning_rh_poste.dart` |
| Congés (M10) | commandes de validation communes | `PlanningRhPoste.trancher` à l'étape finale | `modules/m10/rhb_circuit.dart`, `donnees/planning_rh_poste.dart` |
| Heures supplémentaires (M11) | sur une déclaration non validée | bouton « Valider la déclaration » et case « Déclaration validée » du formulaire | `modules/m11/pai_heures_avances.dart` |
| PV de réception des réactifs (M7) | visa TECHNIQUE du biologiste (inchangé) | visa actif : « Valider le PV (Direction) » refusé sans le visa du biologiste (`VISA_BIOLOGISTE_REQUIS`) | `modules/m7/v2_pv.dart` |

Le chef se lit à « Organisation & organigramme » (désignation datée du service, à défaut poste de chef dont l'agent est titulaire) ; le service d'une pièce est son champ `service`, sinon celui de l'agent concerné. Le visa est journalisé. Le paramètre décrit désormais ce branchement (`definitions.dart`, `appliquePar`).

Test : `apps/poste/test/visa_service_poste_test.dart` (inactif : rien ; actif : refus, commande offerte au seul chef avec le geste, visa posé, refus levé, journal).

Limites : le geste `viser_service` n'est accordé à aucun rôle d'origine (décision : aucun chef désigné dans la livraison) ; la Direction l'accorde à la fiche de rôle et désigne les chefs avant d'activer le paramètre. La mère recontrôle le visa d'un arbitrage déposé (voir « Compléments »). L'écran des congés n'a pas de test d'écran dédié au visa (le moteur et la colle sont testés).

## Fichiers partagés touchés

`packages/domaine/lib/src/parametres/definitions.dart` (texte du paramètre du visa), `ass_regles.dart`, `ass_recouvrement.dart`, `caisse/emission.dart`, `impression/ticket.dart`, `apps/poste/lib/modules/m7/besoins_expression.dart`, `m7/v2_pv.dart`, `m10/rhb_circuit.dart`, `m10/rhb_propositions.dart`, `m10/rhc_assurance_service.dart`, `m8/commun.dart`, `mecef/commun.dart`, `m9/facture_mere.dart`, `m11/pai_heures_avances.dart`, `donnees/facture_compagnie_poste.dart`, `donnees/planning_rh_poste.dart`.

## Compléments du 07/12/2026 (trois limites levées)

| Limite | Fait | Fichiers | Test |
|---|---|---|---|
| Référence provisoire identique sur deux postes | Le suffixe porte l'étiquette du poste, l'instant et un compteur du poste (`PlagesNumeros.suffixeProvisoire`) : `…-PROV-<poste>-<instant>-<n>`. | `apps/poste/lib/core/plages_codes.dart` | `numerotation_hors_ligne_m10_compagnie_test.dart` |
| La mère ne contrôlait pas la plage des bons M10 et des factures à la compagnie | `refusNumeroHorsPlage` (domaine, `plagesCarnetsControles`) appelé par la mère à la création et à la modification : numéro définitif hors des plages du poste → `numero_hors_plage`, déjà porté → `doublon_numero` ; le conflit est consigné (table `conflits`) ; provisoire et mère non contraints. | `packages/domaine/lib/src/numerotation/plages.dart`, `packages/sync_dart/lib/src/mere.dart` | `packages/sync_dart/test/plages_bons_m10_compagnie_test.dart` |
| La mère ne recontrôlait pas le visa d'un arbitrage de besoin déposé | Paramètre actif, bon non visé : le dépôt est refusé (`VISA_SERVICE_REQUIS`), rien n'est écrit. | `apps/poste/lib/sync/service_validations_deposees.dart` | `apps/poste/test/visa_mere_besoin_test.dart` |
