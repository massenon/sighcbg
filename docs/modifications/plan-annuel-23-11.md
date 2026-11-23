# Plan annuel d'actions : portage de la décision AY (23/11/2026)

## Constat

La mission demandait de PORTER le « plan annuel d'actions » du projet d'origine (numéros PA-AAAA-NNN, axes, états, suivi, adoption, reconduction, alerte de retard, impression signée). La vérification préalable montre que la réplique le porte DÉJÀ, sous le nom de **plan de travail annuel (PTA)**, écran `m13-plan-annuel` (lot PTA du 17/11/2026) : `packages/domaine/lib/src/administration/pta.dart` (1 374 lignes), `apps/poste/lib/modules/m13/pta_vues.dart`, cinq collections synchronisées (`planAnnuel`, `plansTravail`, `ptaAxes`, `ptaEtats`, `ptaFinancements`) déclarées à la mère, au banc (`packages/sync/banc/mere.js`, `scenarios-pta.js`) et au pont. Aucun second module n'a donc été créé (une source, jamais deux). Le travail a consisté à aligner ce module sur la décision AY.

## Décision AY, point par point

| Décision | État dans la réplique |
|---|---|
| Contenu figé à l'adoption, suivi libre | Déjà : `ptaChampsProgramme` (figé) / `ptaChampsSuivi` ; refus `plan_adopte` à la mère ; révision = version datée |
| Reconduire (copie des actions non réalisées, suivi remis à zéro, une fois par action, jamais vers un plan adopté) | Déjà : `ptaReconduire` (lien `reconduiteDe`, refus `PLAN_SUIVANT_FIGE`, `DEJA_RECONDUIT`). Le sens est « de l'exercice affiché vers le suivant » (le résultat est le même qu'une copie depuis un exercice précédent) |
| Quatre trimestres depuis le premier jour de l'exercice | Déjà : découpage `pta.decoupage`, défaut `trimestre`, bornes de la fiche d'exercice |
| Alerte de retard avec tolérance, défaut 0, bornes 0 à 90 | **Fait ici** : `pta.seuilRetardJours` passe de 15 à 0 jour, bornes 0 à 90 (`min`/`max` du registre, relus par `ptaSeuilDe`) |
| Budget prévu saisi (« non renseigné », jamais zéro), réalisé lu en comptabilité | Déjà : `ptaBudgetLie`, `ptaRealiseBudget` (`cpbRealise`) |
| Signataires : défaut DAF et Directeur Médical, titulaire lu à l'impression | **Fait ici** : sans réglage, deux `Signature` à qualité (`PaiQualite.daf`, `directeurMedical`), intitulé lu à l'organigramme, titulaire lu au personnel par `PieceA4.avecSignatures` ; un réglage `pta.signataires` l'emporte |
| Axes et états en base avec écran d'édition | Déjà : carte « Référentiels du plan » sous le geste `pta_regler` |
| Numéro PA-AAAA-NNN attribué par chaque poste | **Fait ici** : défaut du préfixe `pta.prefixeNumero` : `PA` (était `PTA`) ; rang annuel sans doublon local, doublon possible hors ligne |
| Adoption par la Direction et la DAF | Déjà : geste `pta_adopter` (`direction`, `da`), jamais par celui qui a soumis |
| Jeu de démonstration sans action | Déjà : `planAnnuel.json` livré vaut `[]` |
| Synchronisation | Déjà : collections de type `A` à la mère, jamais vers le mobile |

## Écarts datés (à trancher par la Direction)

- **Clé technique** : le projet d'origine nomme la tolérance `plan.graceRetardJours` ; ici elle reste `pta.seuilRetardJours` (on ne renomme pas un identifiant technique).
- **Droit de réglage** : la décision AO (`regler_parametres_clinique`) n'est pas encore portée ; les réglages restent sous `pta_regler` (administrateur, DAF).
- **Axes et états** : le projet d'origine sème 9 axes et 3 états ; la réplique sème 8 axes et 5 états (proposition du 16/11/2026, marquée « à valider », modifiable à l'écran). Non modifié : choix du contenu à confirmer par la Direction.
- **Numéros existants** : un plan déjà créé avec le préfixe `PTA` garde ses numéros ; le rang annuel reste unique quel que soit le préfixe.

## Vérifié

`dart test` (domaine, suite complète) ; `flutter test` des écrans PTA et signatures ; `node --test` du paquet rbac (aucune modification de la matrice) ; cliquet `inventaire-en-dur` ; contrôle d'identité. Non relancé : la suite complète du poste (~25 min) et le banc de synchronisation (aucun changement de protocole ni de collection).
