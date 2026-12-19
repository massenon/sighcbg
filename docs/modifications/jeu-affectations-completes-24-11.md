# Jeu de démonstration : 8 agents sur 8 affectés (24/11/2026)

Branche `tr-t46`. Demande de la Direction : « il faut corriger ces limites » (lots RH 3 et 4 : un seul agent sur huit repris par la migration n° 3, sept sur huit par le générateur).

## Ce qui change

- **Organigramme du jeu** (`apps/poste/tool/jeu_baguidi/socle.dart`) : un poste FICTIF « Assistant de Direction » (sans code ni légende, rattaché au Directeur Général, service Direction, effectif cible 1) est ajouté pour le second agent de la Direction, qui n'avait aucun poste à la fiche FCH_GRH_006. Il est marqué `fictif` et sourcé « à confirmer par la Direction » ; le jeu complet compte 20 postes actifs (19 de la fiche + ce poste), la légende imprimée garde ses 18 abréviations. Un build sans jeu ne le livre pas.
- **Table explicite et documentée** (`packages/domaine/lib/src/rh/reprise_rh.dart`, `correspondancesPosteDossierJeu`) : identifiant de l'agent, intitulé du dossier, poste à l'organigramme (les deux comptables vont à « Responsable Comptable » et « Facturation Caisse », les deux agents RH à « CARH », le médecin à « MG », l'infirmier à « RSI », le Directeur Général à « DG/ MC », le second agent de la Direction à « Assistant de Direction »). Rien n'est deviné à la volée.
- **Une seule source** : le générateur du jeu (`module_rh_paie.dart`) et la migration n° 3 lisent cette même table. Les intitulés du dossier ne sont pas modifiés (dossier intact).
- **Migration n° 3** : la table ne s'applique qu'à un agent marqué `fictif` dont l'identifiant ET l'intitulé du dossier sont ceux de la table. Tout autre magasin (un vrai) garde la règle prudente : poste non reconnu, aucune affectation, cas compté (`postesSansCorrespondance`).
- **Écran de migration** : le rapport (`RapportMigrationMaj.agentsAAffecter`) liste les agents actifs restés sans affectation ; le message de fin dit « N agent(s) à affecter à la main » avec leurs noms et renvoie à l'écran « Affectation de poste ». La liste n'est jamais écrite au journal (comptes seulement).

## Vérifié

Jeu régénéré (`flutter test tool/generer_jeu_baguidi.dart` : 8 affectations, 8 lignes de rémunération ; seuls `postes.json` et `affectations.json` changent). Migration n° 3 sur un magasin v2 tiré du jeu : 8 sur 8, contrôle conforme, un agent non fictif ajouté au poste « Comptable » reste signalé. Tests ciblés : `rh_schema3_affectations`, `rh_affectations_ecran`, `generer_jeu_baguidi`, `livraison_sans_jeu`, `cfg_organigramme_imprime` (comptes 19 vers 20 expliqués), domaine `rh_lot3_reprise` et `organigramme`, cliquets (valeurs en dur, messages supprimés, RG non affichées), `flutter analyze` ciblé (seuls les avertissements de dépréciation existants).

## Limites

- Les fixtures `test/fixtures/jeu_reference` sont une référence indépendante (elles différaient déjà du jeu livré) : non régénérées.
- Le poste « Assistant de Direction » est une proposition fictive à valider ; un vrai magasin de la clinique n'est pas concerné par la table.
- Le contrôle d'identité signale une trace préexistante (`docs/prd/DECISIONS-2026-11-21.md:349`), étrangère à ce lot. Suite complète du poste non lancée.
