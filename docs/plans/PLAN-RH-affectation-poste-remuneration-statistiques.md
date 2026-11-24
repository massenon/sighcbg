# PLAN : affectation de poste, historique de rémunération et de carrière, statistiques RH

| | |
|---|---|
| **PRD** | `docs/prd/PRD-RH-affectation-poste-remuneration-statistiques.md` (EX-01 à EX-41, INV-01 à INV-12, Q1 à Q16) |
| **Date** | 24/11/2026 |
| **État** | Plan de cadrage. **Aucun lot ne démarre avant les réponses** aux questions qui le bloquent (colonne « Bloqué par ») |
| **Durées** | Non estimées : aucune mesure de vitesse sur ce type de lot n'existe ici. L'ordre et les dépendances seuls sont donnés |

## 0. Règles communes à tous les lots

- Charger `sigh-maitre`, puis `sigh-flutter` (et `sigh-sync` pour le lot 6). Worktree créé à la main : `git worktree add .claude/worktrees/<lot> -b <lot>` ; `model: sonnet`.
- Règle métier en **Dart pur** dans `packages/domaine`, d'abord, avec ses **vecteurs JSON** ; l'écran ne fait qu'appeler le domaine.
- Aucun rôle en dur (`roles_en_dur_global_test`), aucune valeur de clinique en dur (`inventaire-en-dur`), aucun taux ni barème inventé : une valeur sans source est un paramètre daté « à valider ».
- Refus nommés (`code`, `motif`, `geste`) ; commande interdite absente ; aucune suppression physique.
- Manifeste engendré jamais édité : un écran nouveau passe par `DonneesNavigation.ecransAjoutes` (`apps/poste/lib/core/donnees_navigation.dart:52`).
- Vérifications de fin de lot, toujours :
  ```
  cd packages/domaine && dart test
  cd apps/poste && flutter analyze
  node tools/baguidi/controle-identite.mjs                       # doit dire 0
  node tools/baguidi/inventaire-en-dur.mjs --cliquet --famille=A,B,C,D,E,G,H
  ```
  plus les tests ciblés du lot. La suite complète du poste (`flutter test`, longue) une fois à la fusion, seule sur la machine.
- Fin de lot : une ligne au `docs/baguidi/JOURNAL-MODIFICATIONS.md`, une note `docs/modifications/<sujet>-<date>.md` (fait, limites, écarts).

## 1. Découpage en lots

| Lot | Contenu | Dépend de | Bloqué par | Parallélisable avec |
|---|---|---|---|---|
| **1** | Domaine : affectation, historique, vacance, ancienneté, reprise ; les **sept gestes** | — | Q1, Q4, Q14 | 2, 5a |
| **2** | Domaine : rémunération, validation à deux, ligne en vigueur, branchement du moteur de paie, reprise | — | Q5, Q6, Q12 | 1, 5a |
| **3** | Persistance, **migration de schéma n° 3**, écrans d'affectation, hub RH, organigramme | 1, 2 (fonctions de reprise) | Q10, Q15 | 4 (après la migration), 5b |
| **4** | Écrans rémunération et carrière, impression de la carrière | 2, 3 | Q9 | 5b |
| **5a** | Domaine des statistiques RH (fonctions pures sur les données actuelles) et corrections C7, C8, C9 | — | Q13 | 1, 2 |
| **5b** | Écran « Statistiques RH » au Pilotage, export, branchement sur affectations et rémunérations | 5a, 1, 2 | Q16 | 3, 4 |
| **6** | Synchronisation (dépôts, mère qui rejoue), banc, manuels | 3, 4 | Q9 | — |

Zones de collision connues : `gestes_reserves.dart` (lot 1 seul y écrit les sept gestes) ; `schema_donnees.dart` (lot 3 seul) ; `donnees_navigation.dart` (lots 3 et 5b : une ligne chacun dans `ecransAjoutes`, fusion simple) ; `sigh_domaine.dart` (exports : lots 1, 2, 5a, une ligne chacun) ; `rha_fiche_employe.dart` (lots 3 et 4 : onglets distincts).

## 2. Lot 1 : domaine affectation, historique, ancienneté

**Fichiers créés**
- `packages/domaine/lib/src/rh/affectation_poste.dart` : modèle (INV-03), types, refus nommés (`AFFECTATION_CHEVAUCHE`, `AFFECTATION_DATES_INVALIDES`, `INTERIM_SANS_FIN`, `POSTE_INCONNU`, `AGENT_ARCHIVE`, `POSTE_OCCUPE`, `MOTIF_OBLIGATOIRE`, `GESTE_RESERVE`), fonctions pures :
  - `controlerAffectation(nouvelle, existantes, {gestes, role})` → refus ou patchs (clôture d'office de la principale précédente, EX-04) ;
  - `cloturerAffectation(aff, dateFin, motif, auteur)` ; `affectationsALaDate(agentId, date)` ; `titulairesDuPoste(posteId, date)` ; `vacanceDuPoste(poste, affectations, date)` (EX-08) ;
  - `repriseAffectations(personnel, postes)` (EX-09) : fonction pure, appelée par la migration du lot 3.
- `packages/domaine/lib/src/rh/anciennete.dart` : `ancienneteEntre(debut, fin, {interruptions})` (années, mois, jours révolus ; EX-14), `ancienneteClinique`, `anciennetePoste`, `ancienneteCategorie`.
- `packages/domaine/test/vecteurs/affectation_poste.json`, `packages/domaine/test/vecteurs/anciennete.json` ; tests `affectation_poste_test.dart`, `anciennete_test.dart`.

**Fichiers modifiés**
- `packages/domaine/lib/src/droits/gestes_reserves.dart` : `rh_affecter_poste`, `rh_cloturer_affectation`, `rh_proposer_remuneration`, `rh_valider_remuneration`, `rh_consulter_remuneration`, `rh_consulter_carriere`, `rh_statistiques`, avec origines PROPOSÉES (PRD § 8) ou celles arrêtées par la Direction.
- `packages/domaine/lib/sigh_domaine.dart` (exports).
- `rha_regles.dart:156-167` et `pai_moteur.dart:226-228` : **ne pas toucher** dans ce lot. L'unification (C1) se fait au lot 2 pour la paie et au lot 3 pour l'affichage, une fois la formule arrêtée (Q4), pour ne pas casser `rh.json` et les tests de parité de paie en même temps.

**Vérification**
```
cd packages/domaine && dart test test/affectation_poste_test.dart test/anciennete_test.dart test/gestes_reserves_test.dart
```
Vecteurs obligatoires : chevauchement aux bornes ; clôture d'office ; intérim sans fin refusé ; deux intérims simultanés permis (si Q1 = défaut) ; poste à effectif 3 avec 2 titulaires (1 place vacante) et avec 4 (sureffectif dit) ; 29 février ; embauche provisoire.

## 3. Lot 2 : domaine rémunération, validation, traçabilité

**Fichiers créés**
- `packages/domaine/lib/src/rh/remuneration.dart` : ligne (INV-06), états `proposee`, `validee`, `rejetee`, `annulee` ; refus `VALIDATION_PAR_AUTEUR`, `EFFET_SUR_PAIE_VALIDEE`, `MONTANT_INVALIDE`, `BAISSE_SANS_MOTIF`, `LIGNE_DEJA_DECIDEE`, `MOTIF_OBLIGATOIRE`, `GESTE_RESERVE` ; fonctions pures :
  - `proposerRemuneration(agent, lignes, {montant, motif, dateEffet, piece, auteur, role, gestes, dernierePaieValidee})` ;
  - `deciderRemuneration(ligne, {decision, motif, valideur, role, gestes})` → fiche de décision distincte (famille B, PRD § 9) ;
  - `ligneEnVigueur(lignes, decisions, date)` ; `historiqueRemuneration(agentId, …)` ; `projectionSalaireBase(…)` (EX-22) ;
  - `repriseRemunerations(personnel)` (EX-21), appelée par la migration du lot 3.
- `packages/domaine/test/vecteurs/remuneration.json` ; `remuneration_test.dart`.

**Fichiers modifiés**
- `packages/domaine/lib/src/paie/pai_moteur.dart:718-722` : `PaiEntrees` reçoit les lignes et décisions ; `salaireBase` = ligne en vigueur au premier jour de la période, sinon `employe['salaireBase']` (EX-24) ; ancienneté calculée à la date de la période (C2) ; avertissement « augmentation en attente » (EX-25), sur le modèle de `vacationsEnAttente` (`:711-716`).
- `apps/poste/lib/modules/m11/pai_commun.dart:75` (passer les nouvelles entrées) : modification minimale, sans écran.

**Vérification**
```
cd packages/domaine && dart test test/remuneration_test.dart
cd apps/poste && flutter test test/m11_calcul_test.dart test/m11_parite_test.dart test/m11_vacations_attente_test.dart
```
Contrôle de non-régression : sans aucune ligne de rémunération, les bulletins du jeu de référence sont identiques à l'octet (parité `m11_parite_test.dart`). Le changement d'ancienneté à la date de la période peut modifier des bulletins de référence : le mesurer, le dire dans la note du lot, ne pas réécrire les références sans le motif.

## 4. Lot 3 : persistance, migration, écrans d'affectation

**Persistance et migration**
- `packages/domaine/lib/src/sauvegarde/schema_donnees.dart:20` : `schemaDonneesCourant` 2 → **3** ; migration n° 3 « reprise RH » en fin de `migrationsDonnees` : appelle `repriseAffectations` et `repriseRemunerations`, écrit `affectationsPoste` et `remunerations`, compte dans le détail du journal (jamais de fiche ni de montant), non destructive, idempotente.
- `packages/domaine/lib/src/configuration/cfb_donnees.dart` : libellés des deux collections (carte de la ligne 384 et suivantes) ; décider avec le lot 6 si elles entrent au vidage des jeux de test (activité) : oui par défaut.
- Préfixes d'identifiant : `AFP` (affectation), `REM` (ligne), `RED` (décision), via `inserer(..., prefixe:)` (`magasin.dart:105-113`).
- Tests : `packages/domaine/test/schema_donnees_test.dart` (migration 3 sur magasin peuplé, vide, déjà migré) ; `apps/poste/test/schema_magasin_test.dart`.

**Écrans** (`apps/poste/lib/modules/m10/`)
- `rha_affectations.dart` : écran « Affectation de poste » (`m10-affectations`, modèle `m10-personnel` dans `ecransAjoutes`) : registre filtrable (agent, poste, service, type, en cours / closes), créer (geste `rh_affecter_poste`), clôturer et archiver (geste `rh_cloturer_affectation`), vacance des postes en tête.
- `rha_fiche_employe.dart:64-73` : onglet « Affectations ».
- `cfa_organisation.dart` : titulaire(s) lus des affectations (EX-07) ; le champ `personnelId` du formulaire de poste renvoie vers « Affecter » ; refus `POSTE_OCCUPE` à l'archivage (EX-11).
- `rha_personnel.dart:123-125` : `poste` en lecture (projection, Q15) ; archivage d'un agent avec date et motif de sortie (EX-10, si Q11).
- Affichage de l'ancienneté : `rha_regles.dart:156-167`, `:355-363` basculent sur `anciennete.dart` (C1), avec mise à jour motivée de `test/vecteurs/rh.json`.
- Hub RH (`hub-m10`), héros (trois boutons, `boutons_heros.dart`), registre `registre_m10.dart`.
- Tests : `apps/poste/test/m10_affectations_test.dart`, `adaptations_navigation_test.dart`.

**Vérification**
```
cd packages/domaine && dart test test/schema_donnees_test.dart
cd apps/poste && flutter test test/m10_affectations_test.dart test/schema_magasin_test.dart test/adaptations_navigation_test.dart test/m10_test.dart test/cfg_organigramme_modifiable_test.dart test/cfg_organigramme_imprime_test.dart
```

## 5. Lot 4 : écrans rémunération et carrière

- `apps/poste/lib/modules/m10/rha_remuneration.dart` : onglet « Rémunération » de la fiche (historique, proposer, valider ou rejeter ; absent sans geste ; « Information réservée » sans droit de lecture) et file « Augmentations à valider » (notification au centre pour les valideurs).
- `apps/poste/lib/modules/m10/rha_carriere.dart` : onglet « Carrière » (frise, EX-26, EX-27) ; impression « Historique de carrière » (`apps/poste/lib/impression/`, EX-28).
- `rha_personnel.dart:146` : `salaireBase` en lecture dès qu'une ligne existe (EX-22).
- `rha_contrats.dart:56` : masquer le salaire du contrat sans droit de lire la rémunération (C4) ; selon Q12, un contrat créé propose une ligne.
- Si Q9 est acceptée : `voitRemunerationAgent` (`rha_commun.dart:19`) et `aLeDroitPaie` (`profil_import.dart:61`) lisent `rh_consulter_remuneration` ; sinon rien ne change.
- Tests : `apps/poste/test/m10_remuneration_test.dart`, `m10_carriere_test.dart`, `m10_valeurs_attente_test.dart` (non-régression).

**Vérification**
```
cd apps/poste && flutter test test/m10_remuneration_test.dart test/m10_carriere_test.dart test/m10_valeurs_attente_test.dart test/m11_calcul_test.dart
```

## 6. Lot 5 : statistiques RH

**5a, domaine (sans attendre les lots 1 et 2)**
- `packages/domaine/lib/src/pilotage/pil_stats_rh.dart` : effectifs par axe, pyramides, mouvements, turnover, durée moyenne dans le poste, vacance, masse et salaire moyen par catégorie et par mois, ancienneté moyenne, absentéisme et heures supplémentaires ; règle de petits effectifs réutilisant `ventSeuilPetitEffectif` (`ventilations_clinique.dart:19`), jamais une seconde constante ; « non calculable » quand la donnée source manque (date de naissance, date de sortie).
- Corrections : C7 (`rha_regles.dart:186`, `tba_regles.dart:649`), C8 (`tba_regles.dart:646`), C9 (`pil_tableaux.dart:760`, `:776`).
- `packages/domaine/test/vecteurs/stats_rh.json` ; `pil_stats_rh_test.dart`.

**5b, écran**
- `apps/poste/lib/modules/pil/pil_stats_rh.dart` : écran « Statistiques RH » (`pil-stats-rh`), rangé au ruban Pilotage par `ecransAjoutes` avec le modèle `m10-cout-agent` (module PIL), commande absente sans `rh_statistiques` ; masse salariale masquée sans droit de lecture ; filtres période et service ; export xlsx et impression avec masquage identique.
- `registre_pil.dart:13-25` : entrée de l'écran.
- Tests : `apps/poste/test/pil_stats_rh_test.dart`, `dash_rh_test.dart`, `m10_stats_test.dart`.

**Vérification**
```
cd packages/domaine && dart test test/pil_stats_rh_test.dart test/rha_regles_test.dart
cd apps/poste && flutter test test/pil_stats_rh_test.dart test/dash_rh_test.dart test/m10_stats_test.dart
```

## 7. Lot 6 : synchronisation, banc, manuels

- `apps/poste/lib/sync/pont_activite.dart:20` : `affectationsPoste` (dépôt, la mère rejoue INV-02), `remunerations` et décisions (ajout seul) ; exclusion du téléphone ; identité par le contenu de l'affectation (`collectionsIdentiteContenu`).
- Côté mère : application des dépôts sous le rôle de l'auteur, droit de lire la rémunération relu chez elle (sur le modèle de `refusDroitPaieDemande`, `demande_import.dart:112`), écriture des projections (`personnel.salaireBase`, `personnel.poste`, `postes.personnelId`).
- `packages/sync/banc/scenarios-rh-affectation.js` (nouveau) : dépôt d'un fileul, chevauchement refusé par la mère, validation par l'auteur refusée, demande forgée sans droit refusée, téléphone qui ne reçoit rien, relais qui ne lit rien en clair.
- Manuels : `docs/manuels/src/utilisateur/manuel.html` (et manuel RH par profil, demande du 24/11/2026), captures ; régénération par `docs/manuels/generer.mjs`.

**Vérification**
```
cd packages/sync_dart && dart pub get && dart test
npm run banc:sync
npm run banc:dart
npm run banc:cible
cd apps/poste && flutter test test/personnel_demande_fileul_sync_test.dart test/planning_rh_poste_test.dart
```

## 8. Risques

| Risque | Effet | Parade |
|---|---|---|
| Migration n° 3 sur une installation en service | Fileul au schéma 2 face à une mère au schéma 3 (erreur 426) | Écart toléré de deux versions pendant le déploiement (BG 2, BG 5) ; migration explicite (BG 4) ; essai sur copie avant |
| Ancienneté à la date de la période (C2) | Des bulletins de référence changent | Mesurer avant, dire l'écart, ne jamais réécrire un bulletin **validé** (pièce émise, famille C) |
| Projections `salaireBase`, `poste`, `personnelId` | Deux vérités si un écran écrit encore le champ | Lecture seule au dossier dès qu'une ligne existe ; test qui échoue si un écran écrit `salaireBase` hors de la mère |
| Petits effectifs | Un salaire moyen identifie une personne | Seuil commun `ventSeuilPetitEffectif`, appliqué aussi à l'export ; vecteurs avec services de 1 à 4 agents |
| Rôle `rh` archivé (C6) | Gestes accordés à un rôle sans compte | Attendre Q10 ; origines sans `rh` d'ici là |
| Jeu de démonstration | Le générateur (`apps/poste/tool/generer_jeu_baguidi.dart`) doit produire affectations et lignes « reprise », déterministe à l'octet | Lot 3 : régénérer, relancer `generer_jeu_rh_paie_test.dart` et le banc |
| Collisions entre agents parallèles | Conflits sur les fichiers partagés (§ 1) | Propriétaire unique par fichier sensible ; fusion dans l'ordre 1, 2, 5a, 3, 4, 5b, 6 |
