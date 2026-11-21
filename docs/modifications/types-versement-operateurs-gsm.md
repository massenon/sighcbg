# Types de versement « à confirmer », opérateurs GSM, un seul type Mobile Money (21/11/2026)

Compte rendu repris du rapport de l'agent, complété à la fusion.

## Ce qui a changé
- **Domaine** (`packages/domaine/lib/src/caisse/versements.dart`) : `confirmerParametreVersement` (geste `versement_regler`, motif obligatoire, compte de trésorerie choisi dans le plan comptable, classe 5 de détail ; une confirmation s'ajoute à l'historique `confirmations`, rien n'est écrasé ; refus nommés), `avertissementAConfirmer`, `libelleStatutConfirmation`, `migrerTypesOperateurs`, `codeTypeMobileMoney`. Le jeu d'attente n'a plus que trois types : espèces, tpe, mobile_money.
- **Poste** :
  - `cfa_versements.dart` : colonne Statut, commande « Valider » (absente sans le geste), historique des confirmations au détail.
  - `cfg_operateurs_gsm.dart` (nouveau) : écran « Opérateurs GSM (Mobile Money) », CRUD (création, modification, archivage annulable, restauration), statut à confirmer / confirmé.
  - `saisie_versements.dart` : note « à confirmer » et liste « Opérateur ».
  - `m8/caisse.dart` : note « à confirmer » sur l'arrêté de caisse.
  - `magasin.dart` : à l'ouverture d'un poste déjà installé, les anciens types mtn et moov sont ARCHIVÉS avec un motif nommé (jamais supprimés) ; les opérateurs qu'ils nommaient deviennent des modalités.
- **Navigation** : `DonneesNavigation.adapterManifeste(Manifeste)` ajoute l'écran `cfg-operateurs-gsm` à la rangée « Configuration clinique » du domaine Système (ruban et méga-menu), avec les droits de lecture de `cfg-natures-facture` (`adapterMatrice`). La version sur JSON (Finances, lien Importation, tarifs de consultation) s'appelle `adapterManifesteJson`.
- **Jeu** : `typesVersement.json` régénéré ; les modes de règlement du jeu passent à `mobile_money` (générateur `tool/jeu_baguidi/clinique_soins.dart`, `stock_simulation.dart`).

## Tests
- Domaine : `versements_test.dart` 20/20.
- Poste : `versements_poste_test`, `valeurs_en_dur_d_poste_test` (attente mise à jour : trois types), `adaptations_navigation_test`, `coque_test`, `m8_caisse_test` passent après fusion.

## Limites
- Les tests de l'écran des opérateurs (CRUD, statut, droits, lien dans Système et Configuration clinique) n'ont pas été écrits par l'agent : à écrire.
- Le banc de synchronisation n'a pas été rejoué après cette modification.
- Le compte 521000 reste « à confirmer » tant que personne ne valide : la décision appartient à la Direction.
- Les opérateurs MTN, Moov, Celtiis restent des valeurs d'attente.
