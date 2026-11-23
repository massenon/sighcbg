# Rôle « Pharmacien » rouvert (23/11/2026)

Branche `tr-t5`. Décision de la Direction du 23/11/2026 (`DECISIONS-2026-11-21.md`, « Validations du 23/11/2026 (caisse) ») : le rôle `pharmacien` est ROUVERT. Son identifiant ne change pas.

## Ce qui était

La matrice engendrée (`packages/rbac/data/rbac.json`) l'a extrait ARCHIVÉ, comme `rolesBase.json` du jeu (`archive: true`, toutes les cases à zéro). Seule la fiche de rôle `RBAC03` du jeu (06/11/2026, « modules M1 à M10 rouverts avec tout ») le faisait vivre dans la matrice en force, sans borner son périmètre : il ouvrait tout M1 en écriture, M6 et les rapports.

## Ce qui est fait

| Élément | Réalisation |
|---|---|
| Fiche de rôle `RBAC03` (jeu `rbac.json`) | Remplacée, datée du 23/11/2026, `definiPar: Direction`, motif « Rôle rouvert sur décision de la Direction du 23/11/2026 (il avait été rouvert le 06/11/2026…) ». Statut `actif`. Les cases ci-dessous sont des CASES de la fiche, que la clinique règle dans « Rôles et permissions » : aucun code ne nomme le rôle. |
| Pharmacie et stock | M6 : voir, éditer, annuler (dispensation, lots, alertes, inventaire, mouvements…). |
| Dossiers utiles à la dispensation | LECTURE SEULE : patients, profil patient, antécédents et allergies (donc « Éléments médicaux »), ordonnances, prescriptions. Fermés : dossier médical, dossier étendu, documents, numérisation, pièces, constantes, références, certificats externes. Création d'un patient : lecture seule. Rapports (RAP) : lecture seule. |
| Accueil | `dash-pharmacien` (tableau de bord du pharmacien) rouvert. |
| Bons de retour | L'écran « Bons de retour et remboursements » s'ouvre à lui, en lecture seule, par le geste `caisse_valider_bon_retour` (d'origine pharmacien et comptable ; `DonneesNavigation.ecransOuvertsParGeste`, inchangé). Il valide ; il ne propose pas, ne rembourse pas. |
| Ni caisse ni droits fiscaux | Aucun droit sur M8 (caisse, facturation, paiements, recettes, sessions, crédits patients, paramètres de caisse, factures à un tiers, rapprochement Mobile Money), M12, MECeF. Aucun geste de caisse ni fiscal n'est accordé (`caisse_session`, `caisse_valider_cloture`, `caisse_parametres`, retransmission MECeF refusés). |
| `rolesBase.json` (jeu) | Pharmacien : `archive: false`, `modules` = M1 et RAP en lecture, M6 complet, tout le reste à zéro ; `modulesOrigine` (ce que la maquette lui donnait) conservé. |
| Générateur | Le jeu est ENGENDRÉ (`apps/poste/tool/jeu_baguidi/socle.dart`, `_rouvrirLePharmacien`, appelée par `_conserverLesGeneriques`) : `rbac.json` et `rolesBase.json` du jeu se régénèrent par `flutter test tool/generer_jeu_baguidi.dart` (le test de déterminisme garde la parité). Les fixtures `jeu_reference` et `jeu_sobre` ne changent pas : ce sont les jeux de la clinique d'origine, le pharmacien y reste archivé. |
| Mobile | `apps/mobile/assets/droits/rbac.livre.json` est la copie octet pour octet du `rbac.json` du jeu (test du banc `rbac`). |

## Build SANS jeu (`SIGH_JEU=aucun`)

`rbac` figure dans `cfbEssentielles` et `rolesBase` dans `cfbCollectionsTechniques` : `LivraisonJeu.collectionsLivrees()` les garde, `fichiersLivraisonSansJeu` (donc `tool/preparer_jeu_livraison.dart`) les livre sans les modifier ; l'épuration ne touche pas à ces fiches. Le pharmacien y est donc actif avec le même périmètre (test `role_pharmacien_rouvert_test.dart`, groupe « BUILD SANS JEU »). Le vidage du jeu de démonstration ne les efface pas.

## Pourquoi la matrice engendrée n'est pas éditée

`rbac.json` est ENGENDRÉ par la maquette, absente de ce dépôt : on ne l'édite pas à la main. Il garde le pharmacien archivé (c'est l'état de l'extraction) ; la superposition à chaud (`superposerDroits`) compare les fiches du jeu à la référence figée `rbac.reference.json` et rouvre le rôle. Une matrice engendrée sans fiche (aucune collection `rbac`) le garderait archivé : la fiche est donc la source de la réouverture.

## Écarts et choix à valider

- Périmètre de lecture (patients, antécédents et allergies, ordonnances, prescriptions) : choix du logiciel pour « les dossiers utiles à la dispensation », à valider par la Direction. Une case de la fiche l'élargit ou le restreint.
- Le Caissier-Dispensateur (fiche `RBAC04`) garde ses droits sur la pharmacie ; l'écart avec la fiche du 06/11/2026 (« M1 à M10 avec tout » pour le pharmacien) est voulu et daté.

## Tests

`apps/poste/test/role_pharmacien_rouvert_test.dart` (nouveau) : fiche datée et motif ; `rolesBase` actif ; matrice en force (périmètre, lecture seule, ni caisse ni droits fiscaux, gestes) ; build sans jeu ; « le pharmacien ouvre l'écran des bons et valide un bon » et « n'ouvre pas la caisse » (écran réel). Banc `packages/rbac` (copie du mobile). Existants inchangés : `fermetures_baguidi_test`, `m8_caisse_suites_test`, `m8_sessions_caisse_test`, `separation_pharmacie_caisse_test`.
