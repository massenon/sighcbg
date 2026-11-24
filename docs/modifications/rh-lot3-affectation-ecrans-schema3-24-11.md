# Module RH, lot 3 : persistance, schéma des données n° 3, écran « Affectation de poste » (24/11/2026)

Branche `tr-t36`. Sources : `docs/plans/PLAN-RH-affectation-poste-remuneration-statistiques.md` (lot 3) et `docs/prd/DECISIONS-2026-11-21.md`, section « Module RH : réponses de la Direction du 24/11/2026 » (elle fait foi). Les lots 1, 2 et 5a sont fusionnés dans la branche.

## Magasin

- Trois collections : `affectations` (une fiche par VERSION de lignée), `lignesRemuneration`, `grillesSalariales` (versions datées). Module M10, identifiants préfixés par l'étiquette du poste (`F1-AFP00003`).
- Gardes tenues au magasin (`reprise_rh.dart`, appelées par `magasin.dart`) : une affectation ne se modifie ni ne s'archive sur place (`AFFECTATION_IMMUABLE`) ; une insertion repasse le contrôle du domaine (`affecter` : agent, poste, dates, motif, chevauchement, effectif cible s'il bloque) ; une version n exige la n-1 de sa lignée. Une ligne de rémunération naît proposée, seule sa décision s'inscrit (jamais par son auteur), elle ne s'archive pas. Une version de grille est figée.
- Service `apps/poste/lib/donnees/affectations_poste.dart` : affecter, intérim, clôturer, muter, promouvoir, archiver. Le domaine décide, le service écrit et journalise l'ancienne et la nouvelle valeur. Sans le geste : `GESTE_RESERVE`, rien n'est écrit. Le réglage daté `rh.effectifCibleBloquant` (défaut : non) est lu au magasin.
- Dossier du personnel : `dateNaissance`, `dateSortie`, `motifSortie` facultatifs (formulaire et fiche). `titreMedical` et `numeroOrdre` existaient déjà.
- La paie lit les lignes de rémunération du magasin (`entreesPaie`). Les tests de parité de la paie sont verts : sans ligne, le résultat ne change pas.

## Schéma des données 2 vers 3 (migration n° 3)

- `schemaDonneesCourant = 3`. Migration `reprise-rh-affectations-remunerations`. Pour chaque agent actif :
  - le poste du dossier devient une première affectation principale : début à la date d'embauche, motif « reprise du dossier », auteur « reprise » ;
  - le salaire du dossier devient une première ligne validée : motif et valideur « reprise », date d'effet à l'embauche. Aucun montant n'est inventé.
- La migration n'efface rien et peut se rejouer : identifiants déterministes (`AFP-reprise-<agent>`, `REM-reprise-<agent>`), agent déjà affecté ou déjà doté d'une ligne sauté. Le journal ne porte que des comptes.
- Rien n'est deviné. Pas de date d'embauche, poste absent de l'organigramme, ou plusieurs postes candidats : aucune affectation, et le journal compte ces cas. La reconnaissance du poste se fait dans cet ordre : intitulé identique (sans casse ni accents), puis titulaire nommé à l'organigramme, puis le seul intitulé qui commence par celui du dossier. Pas de salaire au dossier : aucune ligne.
- Organigramme resté celui du jeu (jamais écrit sur le disque) : la migration le lit au jeu livré, sans l'écrire (`Magasin.referenceMigration`).
- Le démarrage ne migre pas seul : l'écran de migration explicite (secret d'administration, reprise après coupure, journal) passe par la chaîne. Le contrôle d'après migration accepte une HAUSSE du nombre de fiches dans les collections que la migration déclare (`collectionsAjoutees`). Ailleurs, et pour toute baisse, c'est un écart.
- Retour arrière : la forme d'avant est rangée (`migrations/avant-3/`), et un export au schéma 2 se restaure sans migrer. Un export au schéma 2 importé avec migration écrit désormais les collections créées par la chaîne (correctif de `base_portable_poste.dart`).
- Un poste neuf naît au schéma 3, sans migration. La mère (`maj_mere`, `gardeSchemaDepot`) et le banc (`SCHEMA_DONNEES`, lu à la source) suivent la constante.

## Écrans

- « Affectation de poste » (`m10-affectations`) se trouve dans la rangée secondaire « Affectations et carrière » du ruban RH (`adapterManifesteJson`, étape 7, idempotente). Il prend les droits de lecture du « Personnel » (`ecransAjoutes`). Le manifeste engendré n'est pas modifié.
- L'écran montre quatre indicateurs : affectations en cours, postes vacants, taux d'occupation (« Non calculable » sans effectif cible), agents sans affectation.
- Onglet « Registre » : agent, poste, service, type, début, fin, statut, durée ; filtres service, poste, type et statut.
- Onglet « Organigramme des postes » : vue par service, avec titulaires lus des affectations, effectif cible, places vacantes, taux d'occupation et sureffectif.
- Commandes : « Affecter à un poste », « Intérim », « Clôturer » (date de fin, motif obligatoire), « Muter », « Promouvoir », « Archiver » (motif). Elles sont absentes sans `rh_affecter_poste` ou sans `rh_cloturer_affectation`. L'effectif cible atteint est signalé, sans bloquer, sauf si le réglage le demande. L'état vide affiche les commandes permises au rôle.
- Fiche du personnel : le champ « Poste » est lu des affectations en cours, le poste principal d'abord (« Infirmier (+ Comptable) »). Sans affectation, la fiche affiche le texte du dossier, suivi de « (hors affectation) ».
- Nouvel onglet « Affectations » dans la fiche : frise des postes, ancienneté dans la clinique (masquée à la portée d'équipe) et dans le poste.
- Boutons du héros : « Affecter à un poste » (geste), « Personnel », « Organigramme ».
- Captures : `captures-direction-2026-11-24/rh-lot3-*.png` (registre, organigramme, modale, état vide, onglet de la fiche).

## Synchronisation (classement seulement)

- Les trois collections entrent dans `cfbEssentielles`. Elles relèvent donc de la configuration : famille R côté mère, la mère seule écrit, les fileuls reçoivent avec la garde « réglé sur la mère », chiffrement vers le relais. Banc : `FAMILLES` et `MOBILE_JAMAIS`.
- Jamais vers un téléphone : nouvel ensemble `collectionsCarriereRhJamaisMobile` (`mere.dart`).
- Fiches reprises d'un agent fictif : marquées `fictif` (`cfbFichesDuJeuConservees`), elles sont vidées avec le jeu de démonstration.
- Build sans jeu : aucun fichier livré, les collections naissent vides, sans graine.

## Écarts datés et limites

- Jeu livré (Baguidi) : un seul des huit agents a un poste reconnu à l'organigramme (« Comptable » n'est pas « Responsable Comptable »). Les sept autres restent « hors affectation » tant que la RH ne les affecte pas. Le générateur du jeu ne produit pas d'affectations : un poste neuf n'en a aucune.
- Un fileul ne peut pas encore écrire une affectation : la garde « réglé sur la mère » le refuse. Le dépôt à la mère, avec le droit relu par elle, reste au lot 6.
- Pas d'écran de rémunération ni de grille (lot 4). La ligne reprise d'un salaire d'attente reste validée mais marquée `salaireProvisoire`.
- L'assistant (`_i29`) ne passe pas encore les lignes à la paie. Le banc complet et ses scénarios dédiés restent au lot 6 ; seuls R1 et R4 ont été rejoués.
- Corrections de cliquets antérieures au lot : sigle de règle dans deux messages de `remuneration.dart` ; écrans ajoutés par le poste dans `pat_certificat_variables_test`.
- Échecs constatés et non causés par ce lot :
  - `m10_test` (tableau de bord RH, libellé « Évaluations de … » de la correction C7 du lot 5a) ;
  - cliquet « valeurs en dur » sur `sync_dart/lib/src/commun.dart:175`, présent avant le lot.
- Non vérifié : suite complète du poste, PostgreSQL, mobile.
