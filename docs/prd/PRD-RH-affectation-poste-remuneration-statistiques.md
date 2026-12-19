# PRD : affectation de poste, historique de rémunération et de carrière, statistiques RH

| | |
|---|---|
| **Statut** | CADRAGE (phase 1 : mesure de l'existant, exigences, questions). Rien n'est codé. Les lots s'ouvrent après les arbitrages de la section 10 |
| **Date** | 24/11/2026 |
| **Demande** | Direction, 24/11/2026 : `docs/prd/DECISIONS-2026-11-21.md`, section « Demande du 24/11/2026 (affectation de poste, rémunération, statistiques RH) » (3 lignes) |
| **Plan** | `docs/plans/PLAN-RH-affectation-poste-remuneration-statistiques.md` |
| **Branche de cadrage** | `tr-t28` |

## 1. Objet et lecteurs

**Objet.** Donner à la clinique un registre daté des **affectations** d'un agent à un poste de l'organigramme, un historique daté et validé de sa **rémunération**, une **carrière** lisible (postes, salaires, ancienneté, évaluations, sanctions) et un écran **Statistiques RH** au ruban Pilotage.

**Lecteurs.**
- La **Direction** : elle tranche les questions de la section 10 (périmètre, validation, rétroactivité, qui voit quoi).
- La **DAF** et le **comptable** : ils signent ce qui touche la paie et les comptes de charges (Q8). La Direction ne signe pas à leur place.
- Les **agents de développement** des lots 1 à 6 : ils construisent à partir de ce document et du plan.

## 2. Sources

| Source | Nature | Autorité | Lue |
|---|---|---|---|
| `DECISIONS-2026-11-21.md`, demande du 24/11/2026 (lignes 265-271) | consigne écrite de la Direction | **fait foi** (ligne 2 du document) | oui |
| La consigne transmise à la session (24/11/2026) : « affecter un employé à un poste donné ; garder l'historique et une trace ; augmenter son salaire avec trace et historique du salaire, de son ancienneté, des postes occupés et de son évolution ; statistiques RH dans le ruban Pilotage ; rédiger le PRD et le plan avec l'existant » | consigne de la Direction relayée par le pilote de la session | même portée que la ligne du registre, dont elle est le texte développé | oui |
| `DECISIONS-2026-11-21.md` : BF 1 à 7, AW, « RH » (lignes 60-62, 72-75, 110-112, 178) | décisions datées | font foi | oui |
| `DECISIONS-2026-11-09.md` (D1 à D8) | décisions | font foi en cas de conflit | parcourues : rien sur la RH |
| `PRD-replique-baguidi.md` (§ principes 4, Q23, Q25) | spécification | contractuelle pour la réplique | oui (passages RH) |
| `ARCHITECTURE-CIBLE.md`, ADR-0001 à 0009 (dont ADR-0007 : agrégats non nominatifs au relais) | architecture | fait foi pour la forme | parcourus |
| `docs/modifications/personnel-voyage-import-produits-23-11.md`, `planning-equipe-surveillant-23-11.md`, `pointage-satisfaction-23-11.md` | notes de livraison | état du code au 23/11 | oui |
| Le code de la branche `tr-t28` | existant | **mesuré** (section 3) | oui, aux lignes citées |

Aucune source écrite ne donne : grille salariale, échelons, règle d'ancienneté propre à la clinique, convention collective applicable, seuil de rétroactivité, comptes de charges de personnel. Ces valeurs restent **à valider** (section 10). Aucune n'est inventée ici.

## 3. Existant mesuré

### 3.1 Ce qui existe

| Sujet | Ce que le code fait | Preuve |
|---|---|---|
| **Postes de l'organigramme** (collection `postes`, configuration) | Un poste porte un intitulé, un rattachement (`parentId`), un **effectif** (nombre, requis), **un seul** titulaire (`personnelId`, nom recopié dans `titulaire`), un rôle RBAC, un drapeau « chef de service », et ses coordonnées de dessin. Sans titulaire, il s'affiche « Poste vacant ». Aucun service, aucune date, aucun historique de titulaire | `apps/poste/lib/modules/cfg/cfa_organisation.dart:329-348`, `:259`, `:320` ; `cfa_commun.dart:117` |
| **Archivage d'un poste** | Archivé, ses sous-postes sont réaffectés au parent, la réaffectation est notée sur la fiche | `cfa_organisation.dart:456-465` ; `packages/domaine/lib/src/configuration/cfa_regles.dart:158` |
| **Fiches de poste** (`fichesPoste`, écran `m10-fiches-poste`) | Description rédigée (intitulé, rattachement, niveaux N, N+1, N-1, missions, indicateurs, diplômes, savoir-faire). **Aucun lien par identifiant** vers `postes` ni vers `personnel` | `apps/poste/lib/modules/m10/rha_fiches_poste.dart:28-52` ; `rha_regles.dart:686-703` |
| **Dossier de l'agent** (`personnel`, écran `m10-personnel`) | Section « Affectation » : `fonction` (liste), `poste` (**texte libre** « Poste occupé »), `service` (liste), `servicesEquipe`, `titreOrganigramme` ; `categorie` (texte libre « Catégorie / échelon », ex. E3-1), `dateEmbauche` (requise), `salaireBase` (requis, **un seul nombre**, écrasé à chaque modification), `cnss`, `sexe` (facultatif) | `rha_personnel.dart:116-147` |
| **Valeurs d'attente** | Salaire, date d'embauche, catégorie, CNSS peuvent être « provisoires » ou « à renseigner » ; « Confirmer » exige un motif et est tracé dans `confirmationsValeurs` (geste `rh_confirmer_valeur`) | `packages/domaine/lib/src/rh/rha_regles.dart:238-343` ; `gestes_reserves.dart:342-344` |
| **Fiche employé** (`m10-employe-profil`) | Onglets : Informations, Planning du mois, Planning individuel, Primes, Présences et congés, Évaluations et sanctions, Assurances. **Aucun onglet** Affectations, Rémunération ni Carrière | `rha_fiche_employe.dart:64-73` |
| **Ancienneté** | **Calculée**, jamais saisie, depuis la seule `dateEmbauche`, sans interruption. **Deux formules** : RH = ⌊jours / 30,44⌋ mois ; paie = ⌊jours / 365,25⌋ ans | `rha_regles.dart:156-160` ; `pai_moteur.dart:226-228` |
| **Contrats** (`contrats`, `m10-contrats`) | Agent, nature, dates de début et de fin, période d'essai, **`salaire` mensuel requis** ; à l'enregistrement, poste et fonction de l'agent sont recopiés | `rha_contrats.dart:59-64` ; `rha_regles.dart:485-496` |
| **Paie** (`m11-*`, `pai_moteur.dart`) | Le bulletin lit `employe['salaireBase']` **tel qu'il est au moment du calcul**. Les taux sont lus à la date de la période. L'ancienneté (prime d'ancienneté) est calculée à **`aujourdhui`** (horloge du poste), pas à la date de la période | `pai_moteur.dart:718-722` ; `apps/poste/lib/modules/m11/pai_commun.dart:75` |
| **Prime d'ancienneté** | Paramètre daté, semence 2 % du salaire de base par année dès 2 ans, venue de la maquette (`m11-paie.js`), sans source de Baguidi | `pai_baremes.dart:47-50`, `:163-165` |
| **Historiques datés existants** (modèle à réutiliser) | La grille des primes NS 132 (`grillePrimes` + `historiquePrimes`) et le barème NS 131 (`historiqueBareme`) se lisent **à la date** du bulletin ou de l'évaluation | `pai_moteur.dart:342-364` ; `rhb_sanctions.dart:26-28` |
| **Évaluations, sanctions** | Évaluations NS 131 par période (`evaluations`) ; une sanction est **calculée** depuis l'évaluation, non saisie | `rhb_sanctions.dart:13-14` |
| **Heures supplémentaires, avances, prêts** | Registres `heuresSup`, `avances`, `pretsEtudes` ; les heures validées entrent au brut | `pai_moteur.dart:725-728` |
| **Missions, congés** | Registres `missions` (numéro `rh.ordres-mission`), `conges` | `rha_regles.dart:518-640` |
| **Formations** | **Aucun registre** de formations suivies (seuls `evenements` et `participations`, frais de participation) | `rhc_participations.dart:1-3` |
| **Droit de lire la rémunération (écrans)** | `voitRemunerationAgent` : droit d'éditer l'écran courant **ou** de voir `m10-primes` | `apps/poste/lib/modules/m10/rha_commun.dart:19` |
| **Droit paie (import, P 4)** | `aLeDroitPaie` : voir **et** éditer `m11-calcul` | `packages/domaine/lib/src/import/profil_import.dart:18`, `:60-64` |
| **Portée « équipe » du Surveillant** | Liste blanche des champs ; salaire, catégorie, date d'embauche, CNSS, primes masqués côté domaine | `packages/domaine/lib/src/rh/fiche_equipe.dart:29-110` |
| **Gestes RH existants** | `rh_regler`, `rh_planning_individuel`, `rh_encadrer`, `rh_etape_surveillant`, `rh_etape_daf`, `rh_pointer_badge`, `rh_exporter_pointage_paie`, `rh_confirmer_valeur`, `ouvrir_fiche_personnel_equipe`, `rh_planning_personnalise` | `packages/domaine/lib/src/droits/gestes_reserves.dart:313-352` |
| **Journal RG-12** | Toute écriture du magasin passe par `journal(action, module, entité, référence, avant, après)` ; une modification journalise l'ancienne et la nouvelle valeur des champs touchés | `apps/poste/lib/donnees/magasin.dart:59-61`, `:200-215` |
| **Archivage RG-14** | `archiver` pose `statut: archive`, journalisé, restaurable ; aucune suppression physique | `magasin.dart:231-240`, `:271-278` |
| **Identifiants préfixés** | Un identifiant créé porte l'étiquette du poste (`<poste>-<préfixe><n>`) | `magasin.dart:52-53`, `:105-113` |
| **Synchronisation du personnel** | `personnel` et `postes` sont de la **configuration** : la mère écrit et diffuse, un fileul reçoit et ne peut pas écrire (`CONFIGURATION_DE_LA_MERE`). Un fileul ne modifie le personnel que par une **demande d'import** (P 4), avec le droit paie de l'auteur relu par la mère (`DROIT_PAIE_REQUIS`) | `packages/domaine/lib/src/configuration/cfb_donnees.dart:190`, `:204-205` ; `apps/poste/lib/sync/configuration_sync.dart:30-31` ; `demande_import.dart:109-118` |
| **Jamais vers le mobile ni en clair au relais** | « La rémunération du personnel n'est publiée à personne » ; la configuration part chiffrée de bout en bout vers le relais | `packages/sync_dart/lib/src/mere.dart:165` ; `configuration_sync.dart:27-29` |
| **Schéma des données** | `schemaDonneesCourant = 2`, chaîne de migrations ordonnée, non destructive, idempotente, journalisée | `packages/domaine/lib/src/sauvegarde/schema_donnees.dart:1-20` |
| **Petits effectifs** | `RG13_PETIT_EFFECTIF` : jamais un effectif inférieur à 5 publié (ventilations vers le relais) ; `PETIT_EFFECTIF` (rapports de satisfaction, réglage jamais inférieur à 5) | `packages/domaine/lib/src/mere/ventilations_clinique.dart:11-22` ; `qualite/qual_rapports.dart:16`, `:455` |
| **Pilotage** | Ruban Pilotage : `dash-direction`, `dash-da`, `dash-croise`, `dash-admin`, six écrans de statistiques médicales, `m10-cout-agent` (module PIL, rôles da, direction, admin, comptable), `m12-*` | `apps/poste/lib/modules/pil/registre_pil.dart:13-25` ; manifeste, écran `m10-cout-agent` |
| **Statistiques RH déjà là** | Tableau de bord RH `m10-dashboard` (effectif, masse, salaire moyen, ancienneté moyenne, garde, permanence, repos) ; `dash-rh` ; `m10-stats-gardes`, `m10-stats-permanences`, `m10-stats-presence` (présence par service) ; le cube d'analyse du Pilotage a une source « Personnel » (axes service, fonction, sexe, catégorie ; mesures effectif, masse de base) | `rha_regles.dart:175-230` ; `tba_regles.dart:636-655` ; `pil_tableaux.dart:769-779` |
| **Ajout d'un écran au ruban** | Le manifeste engendré ne s'édite pas : un écran ajouté se déclare dans `DonneesNavigation.ecransAjoutes` (écran → modèle) et reçoit les droits de lecture de son modèle | `apps/poste/lib/core/donnees_navigation.dart:49-78` |

### 3.2 Ce qui manque

1. Aucun registre d'**affectation** : ni dates, ni type, ni motif, ni décision, ni historique des postes occupés. Le titulaire d'un poste s'écrase ; `personnel.poste` est un texte libre sans lien avec `postes`.
2. Aucun **historique de rémunération** : `salaireBase` est un nombre unique, écrasé. Seule trace : l'ancienne et la nouvelle valeur au journal d'audit (illisible comme historique métier). Aucune validation par un second rôle.
3. Aucune **date de sortie** ni **motif de départ** au dossier : un départ n'est qu'un archivage. Turnover et départs par période ne se calculent pas.
4. Aucune **date de naissance** au dossier (absente du formulaire et du générateur `apps/poste/tool/jeu_baguidi/personnes.dart`) : tranche d'âge et pyramide des âges ne se calculent pas.
5. Aucune **interruption** de carrière (suspension, disponibilité) : l'ancienneté ne peut pas les déduire.
6. Aucun registre des **formations** suivies : la frise de carrière ne peut pas les montrer.
7. Aucune **grille salariale** ni échelon structuré : `categorie` est un texte libre.
8. Aucun écran **Statistiques RH** au ruban Pilotage (mouvements, vacance, ancienneté, pyramide).

### 3.3 Ce qui se contredit (conservé, non corrigé ici)

| N° | Écart | Preuves | Qui tranche |
|---|---|---|---|
| C1 | **Deux formules d'ancienneté** (mois de 30,44 j pour la RH, années de 365,25 j pour la paie) | `rha_regles.dart:156-160` ; `pai_moteur.dart:226-228` | proposition EX-14 ; Direction (Q4) |
| C2 | La prime d'ancienneté est calculée à **l'horloge** (`aujourdhui`), pas à la date de la période : recalculer un bulletin ancien change son ancienneté | `pai_moteur.dart:720` ; `pai_commun.dart:75` | correction proposée (EX-24), sans décision nécessaire : c'est la règle des taux déjà appliquée à la ligne 718 |
| C3 | **Deux définitions du « droit paie »** : écran (éditer l'écran ou voir `m10-primes`) et import (voir et éditer `m11-calcul`) | `rha_commun.dart:19` ; `profil_import.dart:18`, `:61` | Direction (Q9) |
| C4 | **Deux salaires** : `personnel.salaireBase` et `contrats.salaire`, sans lien. Le salaire du contrat s'affiche **sans contrôle** du droit de lire la rémunération | `rha_personnel.dart:146` ; `rha_contrats.dart:56`, `:64` | Direction (Q12) |
| C5 | Un poste a un **effectif** (≥ 1) mais **un seul** titulaire : un poste à effectif 3 occupé par 3 agents s'affiche avec un nom, ou « Poste vacant » | `cfa_organisation.dart:339-346` | Direction (Q14) |
| C6 | Le rôle `rh` est **archivé** dans `rbac.json` (« Le compte RH a été fermé », décision du 24/08/2026 citée au code), alors que la Direction demande le 24/11/2026 un manuel et un appairage pour le profil RH | `apps/poste/assets/donnees/rbac.json:115` ; `tba_regles.dart:640-642` ; `DECISIONS-2026-11-21.md:232`, `:235` | Direction (Q10) |
| C7 | « Agents à évaluer » et « Évaluations du mois » affichent **l'effectif**, pas un compte d'évaluations | `rha_regles.dart:186` ; `tba_regles.dart:649` | correction proposée (lot 5) |
| C8 | Indicateur écrit en dur : « Organigramme : 44 agents » | `tba_regles.dart:646` | correction proposée (lot 5) |
| C9 | Axe « Sexe » du cube : un agent sans sexe renseigné est compté **Masculin**, alors que le dossier « ne présume pas le sexe » | `pil_tableaux.dart:760`, `:776` ; `rha_personnel.dart:120` | correction proposée (lot 5) |
| C10 | Le mot « affectation » désigne déjà l'**affectation d'une vacation** du planning (`planningAffectationsEnDoublon`, « Affectation de vacation ») et l'affectation d'un téléphone (`mra_affectation.dart`) | `packages/domaine/lib/src/rh/planning_synchro.dart:286` ; `rhb_planning.dart:469-483` | nommage proposé : collection `affectationsPoste`, écran « Affectation de poste » |

## 4. Glossaire

| Terme | Sens dans ce document |
|---|---|
| **Poste** | Une case de l'organigramme (`postes`) : intitulé, rattachement, effectif cible, rôle RBAC. Distinct de la **fonction** (métier : infirmier, comptable) et de la **fiche de poste** (description rédigée) |
| **Affectation** | Le fait, daté, qu'un agent occupe un poste dans un service, d'une date de début à une date de fin (vide = en cours), pour un type et un motif, sur décision d'un auteur |
| **Affectation principale** | L'affectation qui porte le poste « officiel » de l'agent. Une seule à une date donnée (INV-02) |
| **Intérim** | Affectation temporaire à un second poste, en plus de la principale, avec une date de fin prévue |
| **Mutation** | Changement de service ou de poste au même niveau : clôture de l'affectation principale et ouverture d'une nouvelle, de type mutation |
| **Promotion** | Changement vers un poste ou une catégorie supérieurs : même mécanique, type promotion ; s'accompagne en général d'une ligne de rémunération |
| **Détachement** | Affectation hors du poste d'origine (autre structure) pendant une période |
| **Ancienneté** | Durée **calculée** : dans la clinique (depuis la date d'embauche, interruptions déduites si la Direction le décide, Q4), dans le poste (depuis le début de l'affectation en cours), dans la catégorie |
| **Catégorie / échelon** | Classement de l'agent. Aujourd'hui texte libre. Une grille n'existe pas dans le logiciel (Q2) |
| **Avenant** | Pièce qui modifie un contrat (poste, salaire) ; elle est la **pièce justificative** d'une affectation ou d'une ligne de rémunération |
| **Historique de rémunération** | La suite datée des lignes de rémunération d'un agent ; chaque ligne a une date d'effet et n'est jamais réécrite |
| **Ligne en vigueur** | Pour une date D, la ligne de rémunération **validée** dont la date d'effet est la plus récente parmi celles qui sont ≤ D |

## 5. Périmètre et hors périmètre

**Dans le périmètre** : registre des affectations ; vacance calculée des postes ; historique de rémunération avec proposition et validation ; ancienneté calculée ; carrière en frise ; lecture de la paie à la ligne en vigueur ; écran Statistiques RH au Pilotage ; droits, synchronisation, journal, manuels.

**Hors périmètre (écarté)** :
- Calcul de **rappels de salaire** (arriérés) sur bulletin pour une augmentation rétroactive : signalé, pas calculé, tant que Q6 et Q7 ne sont pas tranchées (plus tard).
- **Grille salariale** structurée et avancement automatique d'échelon : rien ne la décrit (Q2). Plus tard, si la grille est remise.
- **Écriture comptable** d'une augmentation : la paie écrit déjà ses charges au bulletin ; une augmentation n'écrit rien de plus (Q8).
- **Registre des formations** : manque constaté (3.2-6), à décider comme lot séparé ; la frise montre « aucune formation enregistrée ».
- Statistiques RH **au mobile** et au **relais** : aucune donnée nominative ne quitte la mère ; une ventilation non nominative supplémentaire au relais serait un lot à part (ADR-0007).
- Gestion prévisionnelle des emplois, entretiens annuels, plan de succession : non demandés.

## 6. Invariants

Ces règles valent pour toutes les exigences. Elles s'ajoutent à RG-12 (journal), RG-13 (cloisonnement), RG-14 (aucune suppression physique).

| N° | Invariant | Statut |
|---|---|---|
| INV-01 | Une affectation **ne se supprime jamais**. Elle se **clôture** : date de fin, motif de clôture, auteur. Une affectation saisie par erreur s'**archive** avec motif (RG-14), elle reste lisible | PROPOSÉ (déclinaison de RG-14, DOCUMENTÉE) |
| INV-02 | Deux affectations **principales** d'un même agent ne se **chevauchent** jamais (bornes incluses). Refus nommé `AFFECTATION_CHEVAUCHE` | PROPOSÉ |
| INV-03 | Une affectation = agent + poste + service + date de début + date de fin (vide = en cours) + type (`principale`, `interim`, `mutation`, `promotion`, `detachement`) + motif + auteur + décision ou pièce (référence) | PROPOSÉ |
| INV-04 | Un poste a un **effectif cible** et zéro, un ou plusieurs titulaires. Les titulaires d'un poste à la date D = les affectations en cours à D sur ce poste. Places vacantes = effectif cible − titulaires (jamais négatif : un sureffectif se dit) | PROPOSÉ (C5) |
| INV-05 | L'ancienneté se **calcule**, ne se saisit jamais. Une seule formule (EX-14) partout | PROPOSÉ (C1) |
| INV-06 | Une augmentation est une **nouvelle ligne** de rémunération datée, jamais l'écrasement d'une ligne. Une ligne porte : agent, ancien montant, nouveau montant, taux (calculé), motif (`anciennete`, `promotion`, `merite`, `convention`, `indexation`, `reprise`, `autre`), date d'effet, auteur, pièce | PROPOSÉ |
| INV-07 | Une ligne de rémunération n'entre en vigueur qu'après **validation par un second rôle** : jamais l'auteur lui-même (`VALIDATION_PAR_AUTEUR`) | PROPOSÉ, sur le modèle de E5 et BK 10 (DOCUMENTÉS) |
| INV-08 | Un salaire n'est **lisible qu'avec le droit de lire la rémunération** ; sans lui, la mention « Information réservée » s'affiche (`rha_commun.dart:32`) | DOCUMENTÉ (décision du 17/11/2026 citée à `rha_personnel.dart:31`) |
| INV-09 | La paie lit le salaire de la **ligne en vigueur à la date de la période**, jamais à l'horloge du poste ; l'ancienneté est calculée à la même date | PROPOSÉ (C2) |
| INV-10 | Toute écriture d'affectation ou de rémunération est **journalisée** avec l'ancienne et la nouvelle valeur (RG-12) | DOCUMENTÉ (RG-12) |
| INV-11 | Aucune donnée nominative RH, aucun salaire ne part vers un téléphone ni en clair vers le relais | DOCUMENTÉ (RG-13 ; `mere.dart:165`) |
| INV-12 | Une statistique qui pourrait identifier une personne n'est pas affichée sous un effectif de 5 (`RG13_PETIT_EFFECTIF`) | DOCUMENTÉ pour les ventilations ; PROPOSÉ pour l'écran du poste (Q13) |

## 7. Exigences

### 7.1 Affectations

| N° | Exigence | Source | Statut |
|---|---|---|---|
| EX-01 | Affecter un employé à un poste de l'organigramme (écran « Affectation de poste » et onglet « Affectations » de la fiche employé) | Demande du 24/11/2026 | DOCUMENTÉ |
| EX-02 | Garder l'**historique** et une **trace** de chaque affectation (création, clôture, archivage : auteur, date, ancienne et nouvelle valeur) | Demande du 24/11/2026 ; RG-12 | DOCUMENTÉ |
| EX-03 | Une affectation porte les champs d'INV-03 ; le service est proposé depuis le service de l'agent, modifiable | INV-03 | PROPOSÉ |
| EX-04 | Ouvrir une affectation principale **clôture d'office** la précédente à la veille de la nouvelle date de début, après confirmation, en le disant ; une date de début antérieure à une affectation déjà close est refusée (`AFFECTATION_CHEVAUCHE`) | INV-02 | PROPOSÉ |
| EX-05 | Mutation, promotion, intérim, détachement sont des **types** d'affectation, pas des écrans distincts | Glossaire | PROPOSÉ |
| EX-06 | Un intérim exige une date de fin prévue ; à son échéance, il est signalé « intérim échu » au centre de notifications, jamais clos sans geste | PROPOSÉ | PROPOSÉ |
| EX-07 | Le **titulaire** affiché d'un poste (organigramme, signataires des pièces, `paiIntituleSignataire`) se lit des affectations en cours ; `postes.personnelId` et `personnel.poste` deviennent des **projections** tenues par la mère, gardées pour la compatibilité | INV-04 ; C5 | PROPOSÉ (Q14, Q15) |
| EX-08 | **Vacance** calculée par poste et à une date : effectif cible, titulaires, places vacantes, sureffectif | INV-04 | PROPOSÉ |
| EX-09 | Une **reprise** initiale crée, pour chaque agent actif, une affectation principale « reprise » depuis sa date d'embauche, sur le poste dont il est titulaire (`postes.personnelId`) ou, à défaut, « poste non rattaché » avec l'intitulé libre de `personnel.poste` ; rien n'est inventé, un poste introuvable reste « à rattacher » | 3.2-1 | PROPOSÉ |
| EX-10 | Archiver un agent (départ) exige la **date de sortie** et le **motif de départ** (liste en base) et clôture ses affectations en cours à cette date | 3.2-3 | PROPOSÉ (Q11) |
| EX-11 | Archiver un poste qui a des affectations en cours est refusé en le nommant (`POSTE_OCCUPE`), avec le geste : clôturer ou muter d'abord | INV-01 | PROPOSÉ |

### 7.2 Ancienneté

| N° | Exigence | Source | Statut |
|---|---|---|---|
| EX-12 | Montrer l'ancienneté de l'agent : dans la clinique, dans le poste en cours, dans la catégorie | Demande du 24/11/2026 (« historique de son ancienneté ») | DOCUMENTÉ (le besoin) ; PROPOSÉ (les trois mesures) |
| EX-13 | L'ancienneté est calculée à une **date** (aujourd'hui pour l'écran, date de la période pour la paie), jamais stockée | INV-05, INV-09 | PROPOSÉ |
| EX-14 | **Une seule formule** pour la RH et la paie : années et mois révolus entre deux dates civiles (anniversaire de date), déduction des interruptions seulement si la Direction le décide | C1 | PROPOSÉ (Q4) |
| EX-15 | Une date d'embauche **provisoire** donne une ancienneté marquée « provisoire » partout où elle s'affiche | `rha_regles.dart:238-249` | PROPOSÉ |

### 7.3 Rémunération

| N° | Exigence | Source | Statut |
|---|---|---|---|
| EX-16 | **Augmenter** le salaire d'un agent, avec trace et historique | Demande du 24/11/2026 | DOCUMENTÉ |
| EX-17 | Une augmentation crée une ligne d'INV-06, à l'état **proposée** ; le taux est calculé ((nouveau − ancien) / ancien, arrondi pour l'affichage) ; l'ancien montant est celui de la ligne en vigueur à la date d'effet, jamais saisi | INV-06 | PROPOSÉ |
| EX-18 | Une ligne proposée est **validée** ou **rejetée** (motif obligatoire) par un rôle qui détient `rh_valider_remuneration`, jamais par son auteur ; une ligne validée ne se modifie plus ; une erreur se corrige par une **nouvelle ligne** qui annule (motif « correction ») | INV-07 | PROPOSÉ (Q5) |
| EX-19 | Une **baisse** est permise seulement avec le motif « correction » ou « autre » et un texte de motif ; elle est signalée à la validation | PROPOSÉ | PROPOSÉ |
| EX-20 | Une date d'effet antérieure à la **dernière paie validée** est refusée (`EFFET_SUR_PAIE_VALIDEE`) tant que la Direction n'a pas fixé la rétroactivité (Q6) ; une date d'effet passée mais postérieure est permise, avec motif | INV-09 ; Q6 | PROPOSÉ |
| EX-21 | La **reprise** initiale crée, pour chaque agent qui a un `salaireBase`, une ligne validée « reprise » (date d'effet = date d'embauche, auteur = migration, provisoire si `salaireProvisoire`) ; un agent sans salaire n'en reçoit aucune | 3.2-2 ; `rha_regles.dart:242-243` | PROPOSÉ |
| EX-22 | `personnel.salaireBase` reste lu par les écrans existants (`pai_tableau_bord.dart:41-42`, `pil_stats.dart:434-448`, `tba_regles.dart:647`) comme **projection** de la ligne en vigueur aujourd'hui, réécrite par la mère à la validation ; la saisir directement au dossier n'est plus possible une fois une ligne présente | C4 | PROPOSÉ |
| EX-23 | Une ligne peut s'accompagner d'un changement de **catégorie** (ancienne et nouvelle) ; la catégorie reste texte libre tant qu'aucune grille n'est remise | Q2 | PROPOSÉ |
| EX-24 | Le moteur de paie lit le salaire de la **ligne en vigueur au premier jour de la période** (même règle que les taux, `pai_moteur.dart:718-719`) et l'ancienneté **à cette date** ; un agent sans ligne garde la lecture actuelle de `salaireBase` | INV-09 ; C2 | PROPOSÉ |
| EX-25 | Une ligne proposée et non validée n'entre **jamais** en paie ; le bulletin le dit (« augmentation en attente de validation »), comme il dit déjà les vacations en attente (`pai_moteur.dart:711-716`) | INV-07 | PROPOSÉ |

### 7.4 Carrière

| N° | Exigence | Source | Statut |
|---|---|---|---|
| EX-26 | Onglet **Carrière** de la fiche employé : frise chronologique des affectations (postes, services, types), des lignes de rémunération (si droit), des changements de catégorie, des évaluations et sanctions, des contrats ; formations : « aucun registre » tant qu'il n'existe pas | Demande du 24/11/2026 (« postes occupés et évolution ») | DOCUMENTÉ (le besoin) ; PROPOSÉ (la forme) |
| EX-27 | Sans droit de lire la rémunération, la frise montre les affectations et masque montants, catégories, évaluations (comme l'onglet actuel, `rha_fiche_employe.dart:71`) | INV-08 | PROPOSÉ |
| EX-28 | La carrière s'imprime (fiche « Historique de carrière ») avec l'en-tête de la clinique ; les montants n'y figurent qu'avec le droit | PROPOSÉ | PROPOSÉ |

### 7.5 Statistiques RH (ruban Pilotage)

| N° | Exigence | Source | Statut |
|---|---|---|---|
| EX-29 | Ajouter un écran **Statistiques RH** au ruban Pilotage | Demande du 24/11/2026 | DOCUMENTÉ |
| EX-30 | **Effectifs** à une date, par service, fonction, sexe (« non renseigné » compté à part, C9), catégorie, tranche d'ancienneté ; par tranche d'âge **seulement si** la date de naissance existe (sinon « non calculable », 3.2-4) | PROPOSÉ | PROPOSÉ |
| EX-31 | **Pyramide** des âges (si date de naissance) et des anciennetés, par sexe | PROPOSÉ | PROPOSÉ |
| EX-32 | **Mouvements** sur une période : arrivées (date d'embauche), départs (date de sortie, EX-10), mutations, promotions, intérims ouverts (affectations par type) | PROPOSÉ | PROPOSÉ |
| EX-33 | **Turnover** de la période = départs / effectif moyen (définition affichée à l'écran) ; durée moyenne dans le poste | PROPOSÉ | PROPOSÉ |
| EX-34 | **Postes vacants** et taux d'occupation (titulaires / effectif cible) | EX-08 | PROPOSÉ |
| EX-35 | **Masse salariale** mois par mois et **salaire moyen par catégorie**, lus des lignes en vigueur à chaque date : **réservés au droit de lire la rémunération** | INV-08 | PROPOSÉ |
| EX-36 | **Ancienneté moyenne** (formule EX-14) | PROPOSÉ | PROPOSÉ |
| EX-37 | **Absentéisme** et **heures supplémentaires** par service, depuis `presences`, `conges` et `heuresSup` validées ; une source vide se dit « pas de données », jamais zéro | `m10-stats-presence`, `heuresSup` | PROPOSÉ |
| EX-38 | Filtres : période, service ; **export** xlsx et impression, avec la règle des petits effectifs appliquée à l'export | Demande du 24/11/2026 (export xlsx généralisé, ligne 219) | PROPOSÉ |
| EX-39 | **Petits effectifs** : toute cellule croisée (service × sexe, catégorie × salaire moyen…) dont l'effectif est inférieur au seuil (`ventSeuilPetitEffectif`, 5) est regroupée ou masquée, avec la mention « petit effectif masqué » ; un salaire moyen n'est jamais affiché pour moins de 5 agents | INV-12 | PROPOSÉ (Q13) |
| EX-40 | Aucune donnée nominative vers le relais ; aucune publication nouvelle au relais dans ce lot | INV-11 ; ADR-0007 | DOCUMENTÉ |
| EX-41 | Corriger au passage C7, C8, C9 (indicateurs faux ou en dur du tableau de bord RH) | 3.3 | PROPOSÉ |

## 8. Rôles et habilitations (proposés)

Aucun rôle n'est écrit en dur dans le code (« RH / BF 3 », `DECISIONS-2026-11-21.md:110`). Les gestes ci-dessous sont des **gestes réservés** réglables à la fiche de droits (`gestes_reserves.dart:1-13`). Les origines sont **PROPOSÉES**, à valider par la Direction (Q5, Q9, Q10).

| Geste | Autorise | Origine proposée |
|---|---|---|
| `rh_affecter_poste` | Ouvrir une affectation (tous types) | DAF, administrateur, Direction ; `rh` si rouvert |
| `rh_cloturer_affectation` | Clôturer ou archiver une affectation | DAF, administrateur, Direction ; `rh` si rouvert |
| `rh_proposer_remuneration` | Proposer une ligne de rémunération | DAF, administrateur ; `rh` si rouvert |
| `rh_valider_remuneration` | Valider ou rejeter une ligne (jamais la sienne) | Direction, DAF |
| `rh_consulter_remuneration` | Lire les montants (historique, carrière, statistiques de masse) | Direction, DAF, administrateur, comptable |
| `rh_consulter_carriere` | Lire la frise de carrière (sans montants) | Direction, DAF, administrateur, surveillant (pour son équipe, BF 1-2) |
| `rh_statistiques` | Ouvrir l'écran Statistiques RH | Direction, DAF, administrateur |

Points liés :
- `rh_consulter_remuneration` devient la **seule** définition du droit de lire la rémunération, en remplacement des deux définitions actuelles (C3), si la Direction l'accepte (Q9). D'ici là, les écrans existants gardent `voitRemunerationAgent` et l'import garde `aLeDroitPaie`.
- Le Surveillant (portée « équipe ») lit les affectations de son équipe, jamais les montants (BF 1, BF 6).
- Une commande interdite est **absente**, pas grisée.

## 9. Synchronisation (proposée)

| Donnée | Qui écrit | Famille | Voyage |
|---|---|---|---|
| `affectationsPoste` | La **mère** fait foi. Un fileul habilité **dépose** une demande (même voie que `validationsDeposees`, `propositionsTarif`) ; la mère rejoue les contrôles (INV-02, droit de l'auteur relu chez elle) et écrit le verdict | D (la mère rejoue et vérifie le non-chevauchement) | mère ↔ fileuls ; **jamais** vers un téléphone |
| `remunerations` (lignes) | Proposition déposée par un poste ; **validation** déposée et appliquée par la mère sous le rôle de l'auteur ; droit de lire la rémunération exigé de l'auteur, relu par la mère (comme P 4, `DROIT_PAIE_REQUIS`) | B (ajout seul : une proposition, une décision = deux fiches) | mère ↔ fileuls, chiffré de bout en bout au relais ; **jamais** vers un téléphone |
| Projections (`postes.personnelId`, `personnel.poste`, `personnel.salaireBase`) | La mère seule, à l'application | configuration (déjà) | inchangé |

Identité : une affectation déposée sur deux postes pour le même agent, poste, type et date de début est **la même** (identité par le contenu, comme `collectionsIdentiteContenu`) ; une ligne de rémunération garde l'identité préfixée de son poste.

## 10. Questions ouvertes

| N° | Question | Destinataire | Recommandation par défaut |
|---|---|---|---|
| Q1 | Un agent peut-il occuper **deux postes** en même temps ? | Direction | Une seule affectation principale ; intérims et détachements datés en plus |
| Q2 | Existe-t-il une **grille salariale** (catégories, échelons, montants) ? Si oui, laquelle remettre ? | Direction, DAF | Pas de grille dans ce lot ; catégorie en texte libre ; écran de grille seulement sur remise du document |
| Q3 | La **prime d'ancienneté** de la paie (2 %/an dès 2 ans, semence de la maquette) est-elle la règle de Baguidi ? Des **congés** liés à l'ancienneté existent-ils ? | DAF (signature) | Garder le paramètre daté marqué « à valider » ; aucun congé d'ancienneté calculé |
| Q4 | L'ancienneté **déduit-elle les interruptions** (suspension, disponibilité) ? Une seule formule (années et mois révolus) pour RH et paie ? | Direction | Formule unique ; pas de déduction tant qu'aucune interruption n'est enregistrée |
| Q5 | **Validation à deux** : qui propose, qui valide une augmentation ? | Direction | Propose : DAF ou administrateur ; valide : Direction ou DAF, jamais l'auteur |
| Q6 | **Rétroactivité** maximale d'une augmentation ? | Direction, DAF | Aucune sur une paie déjà validée ; date d'effet passée permise jusque-là |
| Q7 | Les **rappels de salaire** (arriérés) se calculent-ils au bulletin ? | DAF | Plus tard ; signalés, non calculés |
| Q8 | Une augmentation a-t-elle une **écriture comptable** propre (comptes de charges de personnel) ? | Comptable (signature) | Non : le bulletin écrit déjà les charges |
| Q9 | Un **seul droit** « lire la rémunération » (`rh_consulter_remuneration`) pour écrans, import et statistiques ? | Direction | Oui, il remplace les deux définitions actuelles |
| Q10 | **Rouvrir le rôle `rh`** (archivé) puisque un manuel et un appairage RH sont demandés ? | Direction | Oui, comme le pharmacien rouvert le 23/11 |
| Q11 | Ajouter au dossier **date de naissance**, **date de sortie** et **motif de départ** (liste en base) ? | Direction | Oui, facultatifs ; sans eux, âge et turnover restent « non calculables » |
| Q12 | Quel salaire fait foi : **contrat** ou **ligne de rémunération** ? | Direction, DAF | La ligne validée ; le contrat signé crée une proposition et sert de pièce |
| Q13 | Seuil de **petit effectif** de l'écran du poste : 5, comme les ventilations ? | Direction | Oui (5, jamais moins), sauf l'effectif total |
| Q14 | Un poste à effectif cible > 1 a-t-il **plusieurs titulaires** ? | Direction | Oui : titulaires = affectations en cours |
| Q15 | `personnel.poste` (texte libre) devient-il la **lecture** de l'affectation en cours ? | Direction | Oui, projection tenue par la mère |
| Q16 | Qui voit l'écran **Statistiques RH** ? (le comptable voit `m10-cout-agent`) | Direction | Direction, DAF, administrateur ; masse salariale avec le droit de lire la rémunération |

Mesures à faire par les lots, et non questions : volume du personnel réel (nombre d'agents, de postes) pour le seuil de petit effectif ; écart de version de schéma toléré pendant le déploiement (BG 2 : une version, deux pendant un déploiement).

## 11. Critères de recette (parcours)

| N° | Parcours | Résultat attendu |
|---|---|---|
| R1 | Créer un agent → l'affecter au poste « Comptable » (principale) → l'organigramme le montre titulaire → le poste n'est plus vacant | Affectation en cours ; journal : création avec auteur ; statistiques : taux d'occupation monté |
| R2 | Muter cet agent au service X au 01/12 → l'affectation précédente est close au 30/11 avec motif → la frise montre les deux | Aucun chevauchement ; deux entrées au journal (clôture, création) |
| R3 | Tenter une seconde affectation principale qui chevauche | Refus `AFFECTATION_CHEVAUCHE` (code, motif, geste) ; rien n'est écrit |
| R4 | DAF propose +10 % au 01/12 → la DAF tente de valider sa propre ligne → refus `VALIDATION_PAR_AUTEUR` → la Direction valide | Ligne validée ; ancien et nouveau montant, taux, motif, auteur, validateur, pièce |
| R5 | Calculer la paie de novembre puis de décembre | Novembre au montant d'avant, décembre au nouveau montant ; ancienneté calculée au 1er de chaque période ; recalculer novembre plus tard ne change rien |
| R6 | Une ligne proposée non validée au moment de la paie | Le bulletin garde l'ancien montant et dit « augmentation en attente de validation » |
| R7 | Un fileul propose une augmentation par un rôle sans le droit | Refus nommé au fileul ; demande forgée refusée par la mère ; rien n'est écrit |
| R8 | Un surveillant ouvre la carrière d'un agent de son équipe | Affectations visibles ; aucun montant, aucune catégorie |
| R9 | Statistiques RH, service de 3 agents, croisement par sexe | Cellule masquée « petit effectif » ; export xlsx identique (masqué) |
| R10 | Archiver un agent (départ) avec date et motif | Affectations closes à la date ; départ compté dans les mouvements de la période ; turnover recalculé |
| R11 | Téléphone appairé, relais | Aucune affectation, aucune ligne de rémunération reçue (banc) |
| R12 | Migration du schéma sur un magasin peuplé | Une affectation « reprise » et une ligne « reprise » par agent concerné ; forme d'avant copiée ; rejouer ne change rien |

## 12. Journal des arbitrages

| Date | Décision | Auteur |
|---|---|---|
| 24/11/2026 | Implémenter l'affectation de poste avec historique et trace ; augmentation de salaire avec historique du salaire, de l'ancienneté, des postes et de la carrière ; Statistiques RH au ruban Pilotage ; PRD et plan avec l'existant | Direction (`DECISIONS-2026-11-21.md:265-271`) |
| — | Questions Q1 à Q16 | en attente |
