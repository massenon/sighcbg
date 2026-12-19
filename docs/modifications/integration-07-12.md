# Passe d'intégration de la vague 2 (07/12/2026)

Agent seul au travail, après les chantiers du 06/12 et du 07/12, puis les compléments demandés le 07/12 (trois décisions de la Direction ; relevé du module Configuration). Chaque changement de code est posé à l'identique dans les deux installations (mêmes hunks, fins de ligne de chaque fichier conservées) ; aucune donnée d'une installation dans l'autre. Aucun commit, aucun fichier supprimé. Sources : `docs/prd/PRD-vague2-2026-12-06.md` (§ 5 bis), `docs/prd/DECISIONS-2026-11-21.md` (dont « Certificats, droits du comptable, visa des chefs de service »), notes `docs/modifications/*-06-12.md` et `*-07-12.md`.

## Phase 1 — assainir

- `dart analyze` (domaine, synchronisation) et `flutter analyze` (poste) : zéro erreur dans les deux installations (dans l'autre installation, une erreur de compilation de la palette de l'agenda, jeton de couleur absent de son thème, corrigée par un jeton de son propre thème).
- 511 fichiers Dart modifiés depuis le 06/12 comparés entre les deux installations : les écarts sont d'identité ou des fonctions propres à une installation antérieures au 06/12 ; aucun oubli de report trouvé.
- `definitions.dart` : aucune clé en double ; la famille « ged » reçoit son libellé.
- `node tools/baguidi/controle-identite.mjs` : 0.

## Phase 2 — raccorder

### Caisse, assurances, comptabilité

| Point | Fait | Fichiers |
|---|---|---|
| INT-FIN-01 : couverture SUSPENDUE | ignorée par la caisse à partir du jour de la suspension ; le motif de la ligne le dit ; la liste des assurés la dit « Suspendue » (jamais « Expirée ») | `caisse/prise_en_charge.dart`, `m9/assures.dart` |
| INT-FIN-01 : BON contrôlé | refusé, en attente ou hors validité : refus nommé à l'émission (principale et complémentaire) ; un bon papier non enregistré passe | `caisse/emission.dart`, `m8/facturation.dart` |
| INT-FIN-01 : plafond PAR SÉJOUR | cumulé sur les pièces déjà émises de l'admission et entre les lignes d'une pièce | `caisse/emission.dart`, `caisse/prise_en_charge.dart` |
| Caution d'hospitalisation | déduite du règlement de la facture de sortie, versement `caution_hospitalisation` par le moteur d'encaissement ; sans ce type de versement aux paramètres, refus nommé | `m8/facturation.dart` |
| Équilibre (RG-10) avant toute écriture automatique | encaissement, contre-passation, clôture et opérations de caisse, facture et avoir à un tiers, règlement et issues du recouvrement | `donnees/parcours_caisse.dart`, `session_caisse_poste.dart`, `tiers_poste.dart`, `facture_tiers_poste.dart`, `facture_compagnie_poste.dart` |
| Avoir FA depuis « Remboursements » | service unique `transmettreAvoirEmecef` | `m8/remboursements.dart` |
| Pièce 100 % personnel | « Pris en charge (100 %) », jamais « Impayée » | `caisse/axes_facture.dart` |
| Pièce jamais normalisée puis annulée | « Sans objet » | `caisse/remboursement.dart` |
| Taux d'AIB figé (« AIB 1 % ») | retiré : l'AIB ne s'imprime et ne se compte que s'il est SAISI sur la pièce | `caisse/mecef.dart` |
| Pertes sur créances (décision du 07/12) | le comptable solde sous le seuil paramétré ; sans seuil réglé (défaut, « à valider »), au-delà, ou en HAO, la Direction valide ; refus nommé `PERTE_SEUIL_NON_REGLE` | `assurances/ass_recouvrement.dart`, `parametres/definitions.dart` |

### Décisions de la Direction du 07/12

| Décision | Fait | Reste |
|---|---|---|
| Certificats : « /DIR/ » au lieu de « /DA/ » pour les numéros FUTURS | `patSegmentDirection` dans la numérotation (pièce émise jamais réécrite), graine des types en DIR, libellé « Direction » à l'écran ; test `certificat_segment_dir_test.dart` | — |
| Rôle comptable | fiche de rôle `RBAC22` dans le générateur du jeu (`tool/jeu_baguidi/socle.dart`) : comptabilité, rapprochement des paiements, lettrage et rejets, factures fournisseurs, validation de la paie, remboursements en écriture ; MECeF, stock (PAMP) et dossiers patients en lecture ; `dash-da`, `dash-croise`, `m10-cout-agent`, `m12-rentabilite-groupes` retirés. `rbac.json` n'est pas édité à la main : la matrice est reportée par `tools/baguidi/reporter-role-rouvert.mjs --role=comptable` (dans l'autre installation, dont le jeu livré est vidé, le report lit un jeu engendré à part, sans toucher au jeu livré) | désigner les chefs de pôle |
| Visa des chefs de service | paramètre `validations.visaChefService` (désactivé par défaut), geste réservé `viser_service` (accordé à personne d'origine), règle au domaine `validation/visa_service.dart` : chef du service lu à l'organigramme (poste « chef » dont l'agent est titulaire, fiche du personnel rattachée au service), refus nommés ; test `visa_service_test.dart`. Le visa technique du PV des réactifs reste celui du biologiste (`achViserPvReactifs`) | brancher le visa aux écrans des besoins, des propositions de planning, des heures supplémentaires et des congés (la validation finale doit appeler `visaRefusValidationFinale`) |

### Synchronisation

- Une liste unique au domaine (`cfbActiviteSynchroniseeVague2`, famille A ; `cfbActiviteSynchroniseeAjoutSeul`, famille B), lue par le pont du poste, la table des familles de la mère et son exclusion des téléphones : créneaux bloqués, notes de service, réclamations, réglages des états, requêtes, bons de prise en charge, dotations, ventes au comptoir, assurance du personnel, demandes de remboursement, compléments RH (sanctions, carrière, formations, hygiène, avenants, campagnes, vacations, primes variables, lots de badges, pièces du personnel), et, après le relevé du module Configuration : remboursements, guichets et plafonds de décaissement, ordonnances, demandes d'analyses et d'imagerie, factures à la compagnie, relances, contrats, évaluations, événements, participations, fiches de poste, badges, types de vacation, file d'attente, réunions ; publications du planning en ajout seul.
- Restent locales, motivées : `notifications` (déduites par chaque poste), `favorisEtats` (choix de l'agent), `lotsPrimes` (validation à écrire par la mère seule).
- Clé des badges (`secretsRh`) : configuration de la mère (famille R), diffusée aux postes desktop, jamais à un téléphone ; un poste rattaché ne tire jamais de seconde clé (refus `BADGE_CLE_ABSENTE`) ; test `packages/sync_dart/test/cle_badges_diffusion_test.dart`.
- Banc d'achats aligné sur le domaine (`packages/sync/banc/mere.js`).

### Raccords divers

Écran d'import des ambulances (`imp-ambulances`, capture du manuel n° 209) ; bouton « Situation du patient » sur la fiche M1 ; agents sortis jamais proposés (`praticiens()`) ; patient présélectionné à l'ordonnance (`CsNav.patientCode`) ; catalogue `analyses` lu en surveillance et à l'assurance du personnel ; tarif de 3 000 retiré, « Tarif de consultation non configuré » dit à l'écran ; archivage en lot sur les registres RH, des intervenants et des bons ; sélecteurs du kit au lieu de menus natifs (courbe des constantes, morbidité, type d'écart à la réception) ; « Directrice Administrative » et « DA » remplacés par « la Direction » dans les textes visibles (les références de notes de service « NS …/DA/… » restent : citations de documents réels) ; dates de décisions et sigles RG-xx retirés des textes visibles ; nom d'expéditeur SMTP lu de l'identité ; mention « Jeu de démonstration » neutre dans le jeu et le générateur de l'autre installation ; descriptions et titres de la maquette rétablis (historique par assureur, registre des relances) ; « Venues du jour » rétabli et déclaré.

## Phase 3 — prouver

Jeu de démonstration régénéré (`flutter test tool/generer_jeu_baguidi.dart`) : déterministe (deux générations identiques à l'octet). Jeu de l'autre installation : son générateur existe mais son jeu livré est vidé (livraison sans démonstration) ; il n'est PAS régénéré.

Résultats INTERMÉDIAIRES (suites lancées pendant la passe ; une partie des échecs a été corrigée après, la preuve finale reste à relancer quand le code ne bouge plus) :

| Suite | Cette installation | L'autre installation |
|---|---|---|
| domaine (`dart test`) | 6 968 réussis, 105 sautés, 1 échec (copie mobile de la matrice, corrigée) ; puis 29 échecs après les décisions du 07/12 (tests alignés depuis) | 6 971 réussis, 105 sautés, 6 échecs (tests alignés depuis) |
| synchronisation (`sync_dart`) | 314 réussis, 2 échecs de bout en bout instables ; relance : 319 réussis, 0 échec | 316 réussis, 3 échecs de bout en bout avec relais réel (minuterie, base64 contenant « dm ») |
| droits (`packages/rbac`) | 24 / 24 | 24 / 24 |
| poste (`flutter test -j 1`, complet) | 5 205 réussis, 960 sautés, 41 échecs ; relance de 60 fichiers : 740 réussis, 25 échecs (corrections posées depuis) | 5 081 réussis, 1 111 sautés, 26 échecs |
| mobile | 163 réussis, 29 sautés, 0 échec | 163 réussis, 29 sautés, 0 échec |
| cliquets (valeurs en dur, jetons, panneau) | conformes | conformes |
| contrôle d'identité | 0 | sans objet (l'outil cherche l'identité de l'autre installation) |

Échecs restants connus (cause) : voir « Reste ». La preuve finale (régénération, report de la matrice en trois passes, suites des deux installations) est prête : `final.sh` de la passe, à lancer après l'agent « Configuration ».

## Arbitrages de clôture de la Direction (07/12/2026) — raccords

| Point | Fait | Où | Preuve |
|---|---|---|---|
| A. Facture de rang 2 | Comportement vérifié : jamais normalisée à nouveau, jamais transmise ; elle reprend le numéro, le code MECeF et le NIM de la n° 1. Question barrée au PRD. | `caisse/emission.dart`, `mecef/normalisation.dart`, `emecef_poste.dart` ; `docs/prd/PRD-vague2-2026-12-06.md` | `mecef_facture_entiere_poste_test` (NIM ajouté, seconde tentative sans envoi) |
| B. Caution | Rôle `comptabilite.compteCaution` (419100, à valider par le comptable) au référentiel `CpaComptesSyscohada` ; encaissement : trésorerie au débit, 4191 au crédit (le compte n'est plus choisi à la main) ; à la sortie (versement `caution_hospitalisation`) : débit 411110 / crédit 706 puis débit 4191 / crédit 411110, quatre lignes équilibrées. | `cpa_syscohada.dart` (`cpaLignesCautionSortie`), `operations_caisse.dart`, `encaissement.dart`, `versements.dart` | `caisse_ecrans_test` (RG-10) |
| C. Pertes de stock | Contrôle : 6031 / 6032 ou 658, jamais 651100 ; la perte suit la famille du stock (6031 contre 31, 6032 contre 32) quand le plan porte le compte jumeau ; défaut inchangé dans la variation des stocks, « à valider ». | `cpa_syscohada.dart` (`cpaComptePerteStockPour`), `stock_v3.dart` | `cpa_syscohada_test` |
| D. Cotisation des événements | Un seul paramètre : la clé gardée est `rh.participationStandardParAgent` (lue par les événements) ; `cleCotisationEvenements` la désigne ; l'ancienne clé `rh.cotisationEvenements` n'a plus de définition, ses versions restent en base et se lisent en repli. Défaut vide, « à valider » ; l'écran dit « Montant non fixé » et refuse un montant vide ou nul (`COTISATION_NON_FIXEE`). | `rhc_regles.dart`, `parametres_clinique.dart`, `definitions.dart`, `cfg_regles_versionnees.dart`, `rhc_evenements.dart` | `paie_baremes_dates_test`, `configuration_v2_test`, `m10_rhc2_test` (écarts voulus nommés) |
| E1. PAMP à la réception | Déjà raccordé (zéro décalage du 06/12) ; test d'écran ajouté. | `tarifs_poste.dart` | `prix_achat_reception_test` |
| E2. Réactifs non visés | Déjà raccordé (refus `VISA_BIOLOGISTE_REQUIS` à la saisie et à la validation). | `res_commun.dart`, `res_resultats.dart`, `labo/res_reactifs.dart` | `m2_imagerie_parcours_test`, `m7_v2_test` |
| E3. Facture à crédit patient | Normalisée dès l'émission sur le total ; la part non encaissée part en CREDIT ; un encaissement ultérieur ne touche plus l'état fiscal ni ne renormalise. | `emission.dart`, `normalisation.dart`, `encaissement.dart`, `parcours_caisse.dart`, `emecef_poste.dart` | `mecef_facture_entiere_poste_test`, `mecef_facture_entiere_test`, `mecef_facture_patient_test` |
| E4. « Directrice Administrative » | Remplacé par « la Direction » dans les quatre fichiers désignés. | `horssite_poste.dart`, `besoins_commandes.dart`, `maj_parcours_poste.dart`, `rha_missions.dart` | `m7_achats_test` |
| E5. Filtre « Période » des relances | La file des relances (premier tableau de l'écran) porte aussi le filtre, sur l'échéance du relevé. | `m9/suivi.dart` | `tableaux_bord_filtres_export_test` : 12 / 12 |

## Quatre cartes au plus par écran et raccords de fin de passe (07/12/2026)

- Règle portée par le kit (`kit/carte.dart`) : une grille dessine au plus quatre cartes ; les suivantes passent dans la ligne de synthèse (`SyntheseSigh`, libellé, valeur et indice). Les secondes grilles d'un écran (sections v2/v3, BFR, tiers-payant, totaux) sont des lignes de synthèse (`SyntheseKpisSigh`, `pilSynthese`). Calculs et exports inchangés. Le test `kpi_quatre_cartes_test` compte les cartes RENDUES sur chaque écran porté (jeu de référence, administrateur) ; `dash-patient`, retiré par décision, n'est pas mesuré.
- Droits des imports de nomenclatures (accepté par le coordinateur) : `imp-birads` tire ses droits de `imp-catalogue-imagerie` ; les imports CIM-10 et tranches d'âge, de `imp-actes` (rangée « Importation ») — la règle « l'administrateur et la Direction importent tout » (15/11/2026) prime sur « qui tient le référentiel l'importe ».
- Fixtures `jeu_reference` / `jeu_sobre` : la fiche RBAC du comptable recopiée du jeu engendré (lecture seule MECeF, validation de la paie : décision du 07/12/2026).
- Écarts de parité déclarés : `mecef-avoirs` (TVA régularisée recalculée), `m7-commandes` (« la Direction »), `mecef-config` (trois réglages que nul code ne lisait, liste de contrôles figée remplacée par l'état réel), `cfg-regles` (tableau figé des notes de service).
- `m8/facturation.dart` : la catégorie de la cascade d'un acte lit le code de la prestation (`codePrestation` de `TarifsPoste.actes`), plus de préfixe `ACT-` retiré à la main.

## Reste

- Décisions attendues : chefs de pôle ; comptes SYSCOHADA (7 confirmations du comptable, compte des pertes de stock, compte du type de versement « caution ») ; normalisation de la facture de rang 2 ; montant du seuil de perte.
- Non faits : PAMP comme prix de cession immédiat (circuit des propositions de prix, `prix_achat_reception_test` en échec) ; réactifs non visés bloqués au laboratoire ; facture à crédit normalisée dès l'émission ; trésorerie par mode dans `ass_regles.dart` ; produit « exclu » de la prise en charge ; numérotation des bons M10 et des factures à la compagnie sans doublon hors ligne ; branchement du visa aux écrans ; grilles de plus de quatre indicateurs (8 écrans, règle du 01/12 contre les spécifications du 06/12) et espacement des rangées (`dash-direction`, `m12-tableau-decisionnel`) ; tests de l'AIB subi et de la retenue (`m7_aib_subi_test`, `m7_retenue_aib_test`) à aligner sur l'écran AIB de M12 ; galerie d'imagerie (`m2_imagerie_parcours_test`, `m2_imagerie_postes_test`) ; `m8_differe_test` ; `textarea_documents_rediges_test`, `tableaux_bord_filtres_export_test`, `services_en_dur_test`, `validation_ecrans_test` (commandes « Colonnes » et « Exporter » au centre des validations).
- Identité de repli : les défauts d'identité, la confirmation de réinitialisation et la mention de l'organigramme sont ceux de l'installation elle-même (jamais de l'autre dépôt) et la fiche en base les remplace ; la confirmation de réinitialisation reste fixe par construction (mère et poste dans deux processus).
- Non vérifié : PostgreSQL de la mère, synchronisation entre postes réels, fenêtre « Enregistrer sous » réelle, API e-MCF réelle, diffusion effective de la clé des badges entre deux postes réels.
