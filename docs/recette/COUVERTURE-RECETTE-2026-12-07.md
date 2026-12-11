# Couverture de la recette de la vague 2 par les tests automatiques (passe d'intégration, 07/12/2026)

Source : `docs/recette/RECETTE-VAGUE2-2026-12-06.md`. Pour chaque scénario : le test automatique qui le prouve (fichier : intitulé du test), ou « MANUEL » quand seul un pilotage sur poste installé le prouve (fenêtre système, boîtier, réseau, appareil réel, rendu imprimé). Un test automatique ne remplace pas le constat sur le poste installé : il dit que la règle tient dans le code livré.

Commandes : `cd packages/domaine && dart test <fichier>` ; `cd apps/poste && flutter test -j 1 <fichier>` (sous le verrou de la machine).

## 0. Transverse

| Scénario | Preuve | Statut |
|---|---|---|
| Étanchéité : aucune donnée de l'autre clinique (écrans, tickets, exports) | `node tools/baguidi/controle-identite.mjs` (doit dire 0) ; `apps/poste/test/cfg_fiscal_validee_test.dart` : « aucune lecture en dur de l'IFU ou du RCCM dans lib/ » ; `apps/poste/test/base_portable_poste_test.dart` : « les refus se disent AVANT toute écriture : autre clinique… » | AUTO (code) + MANUEL (tickets PDF et exports réels) |
| Aucune valeur fictive (taux d'AIB figé, NIM de test, démonstration résiduelle) | `packages/domaine/test/mecef_acheteur_aib_test.dart` : « plus de liste fermée 0, 1, 5… un taux saisi » ; `apps/poste/test/livraison_sans_jeu_test.dart` ; cliquet `node tools/baguidi/inventaire-en-dur.mjs --cliquet` | AUTO + MANUEL (poste vierge) |
| Paramètres réglables exposés (seuil de perte, dépôt obligatoire, régularisation, comptes de trésorerie par mode) | `packages/domaine/test/parametres_service_test.dart` (familles avec libellé) ; `apps/poste/test/m9_recouvrement_test.dart` | AUTO (registre) + MANUEL (modification à l'écran « Paramètres ») |

## 1. MECeF

| Scénario | Preuve | Statut |
|---|---|---|
| 29 700 à 80 % : 29 700 transmis (pas 5 940) | `apps/poste/test/mecef_facture_entiere_poste_test.dart` : « facture d'un assuré : la base est le total ; lignes avec LEUR groupe de taxe… » ; `apps/poste/test/m8_factures_filtres_ticket_test.dart` : « le ticket d'une facture ASSURANCE (23 760 / 5 940 sur 29 700)… » | AUTO (adaptateur simulé) + MANUEL (API e-MCF réelle) |
| Groupe de taxe par ligne ; récapitulatif du ticket = lignes | `apps/poste/test/mecef_ecrans_v2_test.dart` : « la base par groupe de taxe… » | AUTO |
| Annulation d'une facture normalisée : avoir FA avec le code d'origine | `apps/poste/test/mecef_facture_entiere_poste_test.dart` : « avoir d'une facture normalisée : transmis comme FA, référence = code MECeF de la FV… » ; `packages/domaine/test/mecef_facture_entiere_test.dart` ; depuis « Remboursements », le même service `transmettreAvoirEmecef` (passe d'intégration) | AUTO + MANUEL (DGI réelle) |
| Pièce jamais normalisée puis annulée : « Sans objet » (décision du 06/12) | `packages/domaine/test/mecef_facture_entiere_test.dart` : « une pièce jamais normalisée : aucun avoir MECeF… » ; `packages/domaine/test/mecef_bascule_test.dart` | AUTO |
| Inspecteur JSON : jeton jamais affiché | `apps/poste/test/emecef_poste_test.dart` ; `apps/poste/test/mecef_ecrans_v2_test.dart` | AUTO |
| Journal des transactions horodaté, ni suppression ni édition | `apps/poste/test/mecef_ecrans_v2_test.dart` : « le journal des transactions lit le journal fiscal et les éditions de ticket, jamais les factures » | AUTO |
| Ticket 80 mm : « Enregistrer sous » sur Téléchargements ; lettres ; encadré des parts | `apps/poste/test/impression_test.dart` : « aperçu A4 : « Enregistrer en PDF » passe par « Enregistrer sous » (Téléchargements)… » ; `apps/poste/test/m8_facturation_test.dart` : « ticket de caisse : aperçu du rouleau 80 mm… » | AUTO (substitution de la fenêtre) + MANUEL (fenêtre Windows réelle, imprimante) |

## 2. Caisse M8

| Scénario | Preuve | Statut |
|---|---|---|
| Nouvelle facture patient : ni chèque, ni virement, ni remise | `apps/poste/test/m8_caisse_v2_test.dart` : « 2. Guichet patient : chèque et virement ABSENTS des types offerts… » | AUTO |
| Paiement en deux modes : deux lignes, facture soldée | `apps/poste/test/m8_caisse_v2_test.dart` : « 1. Paiements › Transactions… une facture en deux modes = deux lignes » ; `apps/poste/test/m8_cascade_caisse_test.dart` : « paiement en plusieurs modes… » | AUTO |
| Alerte « Débiteur » dès la sélection du patient | `apps/poste/test/m9_recouvrement_test.dart` : « la fiche du patient débiteur le dit : pastille « Débiteur » et alerte… » | AUTO (fiche patient) + MANUEL (écran « Nouvelle facture ») |
| Anciens paiements sans caissier : « Non renseigné » | `packages/domaine/test/caisse_ecrans_test.dart` : « …un ancien paiement sans caissier reste « non renseigné » » | AUTO |
| Pro-forma convertie en un clic ; clôture : écart billetage / théorique | `apps/poste/test/m8_caisse_v2_test.dart` : « 8. Pro-forma : « Convertir en facture »… » et « la modale offre le billetage… » ; `packages/domaine/test/caisse_ecrans_test.dart` : « bloc espèces : billetage des clôtures… » | AUTO |
| Rapprochement Paiements : import CSV, pointage, écarts | `apps/poste/test/m8_caisse_v2_test.dart` ; `packages/domaine/test/caisse_ecrans_test.dart` : « le relevé d'un opérateur ne se confronte qu'aux versements de cet opérateur… » | AUTO (fichier simulé) + MANUEL (relevés réels MTN, Moov, Celtis, TPE) |
| Caution d'hospitalisation déduite au règlement de la facture de sortie | `packages/domaine/test/hos_mat_passerelles_test.dart` : « déduite de la facture de sortie : reste dû ou caution restante » | AUTO (règle) + MANUEL (versement « caution » : type de versement et compte à déclarer, à valider par le comptable) |

## 3. Assurances M9

| Scénario | Preuve | Statut |
|---|---|---|
| Fiche compagnie : IFU et RCCM enregistrés et réaffichés | `apps/poste/test/m9_v2_test.dart` | AUTO + MANUEL |
| Changement d'assurance : ancien contrat clos, factures inchangées | `apps/poste/test/m9_changer_assurance_test.dart` : « « Changer d'assurance » : l'ancienne couverture est close… » ; `apps/poste/test/m9_assurances_test.dart` | AUTO |
| Double assurance : deux factures, la seconde sur le ticket modérateur | `apps/poste/test/m8_cascade_caisse_test.dart` : « double assurance : deux factures CHAÎNÉES… » ; `apps/poste/test/mecef_facture_entiere_poste_test.dart` : « double assurance : la n°1 est normalisée sur le brut, la n°2 n'est jamais transmise… » | AUTO |
| Facture mère : relevé non normalisé avec le code MECeF de chaque facture | `packages/domaine/test/ass_facture_compagnie_test.dart` : « la facture à la compagnie ne se normalise plus (Direction, 06/12/2026)… » | AUTO + MANUEL (impression du relevé) |
| Lettrage bloqué ; recours avec fichier ; report patient + « Débiteur » ; perte | `apps/poste/test/m9_recouvrement_test.dart` : « le parcours : facture à la compagnie → dépôt → règlement partiel → lettrage → issues… » ; `apps/poste/test/m9_v2_test.dart` : « recours : la pièce est un FICHIER… » ; `packages/domaine/test/ass_recouvrement_test.dart` : « issue B… » | AUTO (le compte de perte suit le référentiel SYSCOHADA du 07/12, à valider par le comptable) |
| Reste dû déduit des rejets clos ; balance âgée sur les lignes non lettrées | `packages/domaine/test/ass_suivi_test.dart` : « reste dû réel : réclamé − encaissé − rejets clôturés… » ; `apps/poste/test/m9_suivi_test.dart` : « KPI et balance âgée sur les lignes ouvertes… » | AUTO |
| INT-FIN-01 : couverture suspendue, bon contrôlé, plafond par séjour à la caisse | `packages/domaine/test/int_fin_caisse_test.dart` (suspension datée, bon refusé / en attente / hors validité, plafond cumulé sur l'admission) ; `apps/poste/test/m8_cascade_caisse_test.dart` : « bon de prise en charge EXIGÉ par la convention… » | AUTO |

## 4. Comptabilité

| Scénario | Preuve | Statut |
|---|---|---|
| Écriture déséquilibrée impossible à valider | `packages/domaine/test/cpa_v2_test.dart` ; `apps/poste/test/imp_ecrans_test.dart` : « RG-10 : une écriture non équilibrée est refusée avec les deux totaux » ; `apps/poste/test/m11_registres_test.dart` : « …un lot déséquilibré est refusé avant toute écriture… » ; contrôle commun avant les écritures automatiques de la caisse, de la session, du tiers et du recouvrement (passe d'intégration) | AUTO |
| Écritures automatiques sur les comptes par défaut | `packages/domaine/test/cpa_syscohada_test.dart` ; `apps/poste/test/compta_syscohada_test.dart` | AUTO (comptes « à valider » par le comptable) |
| AIB : taux saisi, aucun barème | `packages/domaine/test/mecef_acheteur_aib_test.dart` ; `packages/domaine/test/cpa_v2_test.dart` : « filtres : mois, type, tiers ou IFU, taux saisi » | AUTO |
| Écritures : totaux recalculés selon le filtre | `packages/domaine/test/cpa_v2_test.dart` | AUTO |
| Analytique : recettes ventilées par service | `apps/poste/test/m8_caisse_v2_test.dart` : « 3. Tableau de bord… recettes par service et par caissier » ; `apps/poste/test/m11_paie_v2_test.dart` (paie ventilée) | AUTO |

## 5. Pharmacie & stocks (RG-02)

| Scénario | Preuve | Statut |
|---|---|---|
| Aucune marge ni prix majoré (fiche produit, suivi des ventes, stock au PAMP) | `packages/domaine/test/stock_v2_test.dart` : « les totaux du suivi des ventes : volume brut (PAMP)… » ; `apps/poste/test/generer_jeu_stock_finance_test.dart` | AUTO |
| Transfert gros → détail : magasin à l'expédition, pharmacie à la réception | `apps/poste/test/m6_mouvements_test.dart` : « DOUBLE VALIDATION SEULE (06/12/2026)… » ; `apps/poste/test/m6_v2_test.dart` : « « Expédier » débite le magasin et met le bon en transit… » | AUTO |
| Vente externe et dotation urgences : déstockage FEFO | `apps/poste/test/m6_stock_test.dart` : « m6-lots : KPI, échéances à la date du jour, et ordre de sortie FEFO » ; `apps/poste/test/generer_jeu_stock_finance_test.dart` : « FEFO rejoué… » | AUTO |
| Bon de retour : lot d'origine et avoir FA | `apps/poste/test/m6_v3_test.dart` : « le bon de retour d'une dispensation : les unités reviennent au stock de détail… » | AUTO (stock) + MANUEL (avoir FA transmis à la DGI) |

## Restent manuels quoi qu'il arrive

Fenêtre « Enregistrer sous » réelle de Windows ; impression thermique 80 mm ; API e-MCF de la DGI (essai puis production) ; relevés Mobile Money et TPE réels ; synchronisation de bout en bout entre postes réels (mère PostgreSQL) ; installation sur une machine propre.
