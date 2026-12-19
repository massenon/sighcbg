# « Modifier » ouvre la modale d'édition ; l'éditeur riche revient à la modification (25/11/2026)

Source : `docs/prd/DECISIONS-2026-11-21.md`, section « Demandes du 25/11/2026 », lignes « Tarifs de consultation, types de pièces certifiantes » et « Types de pièces certifiantes ». Branche `tr-t64`.

## 1. Les constats et leur cause

| Constat | Cause | Correctif |
|---|---|---|
| (B) « Types de pièces certifiantes » : « Modifier le prix » ouvre « Nouvelle prestation » | Un type de pièce est rattaché au prix par un code de **grille** (`tarifCode` = `MT-FAP` dans le jeu livré), alors que `ouvrirPrixPrestation` (`cfg/cft_tarifs.dart`) ne cherchait que le **code de prestation** (`parCode`, ici `MT04`). Code introuvable : la fonction tombait en silence sur la création. | Le code se résout dans les quatre espaces du référentiel (code et alias, acte, grille, analyse : `prestationDuCode`). Un code qui ne se résout pas est un refus nommé (`PRESTATION_INTROUVABLE`), jamais une création. Le rattachement garde le code d'origine. La colonne « Tarif » lit aussi une prestation créée par « Tarifer » (sans ligne de grille). |
| (A) « Tarifs de consultation » : « Proposer / Modifier le prix » ouvre « Nouvelle prestation » | Pour un type sans prestation rattachée (une spécialité sans prix, notamment sur un poste rattaché où l'ouverture automatique attend la mère), l'action appelait volontairement la création, sous le titre « Nouvelle prestation », code à saisir. | Une création demandée depuis un autre écran s'ouvre sous « **Fixer le prix** » et le nom du type ; le code `CONS-<CODE>` est prérempli (même règle que l'ouverture automatique), famille, libellé et spécialité aussi. Un type tarifé ouvre toujours « Proposer un changement de prix ». « Nouvelle prestation » reste le titre du bouton de « Tarifs et prix ». |
| (C) Modale de modification d'un type de pièce : l'éditeur riche a disparu | Le champ « Texte en vigueur » était déclaré `if (e == null)` : réservé à la création (le texte se modifiait par l'action « Texte en vigueur »). | Le champ est rendu en création **et** en modification, prérempli du texte en vigueur (une ancienne version en texte simple est convertie sans perte). Le changer pose une **nouvelle version datée du jour** (motif exigé, mêmes refus que « Texte en vigueur » : geste réservé relu, `VARIABLE_INCONNUE`, texte vide) ; l'ancienne est conservée, rien n'est écrit sur le type. Sans le geste `certificat_modeles_regler`, le texte se lit sans se modifier. Nouveau crochet commun `apresModification` (`cfaSaisir`, `CfaTableau`). |
| (D) Les autres écrans | Cliquet paramétré `modifier_ouvre_edition_test.dart` : pour chaque écran du ruban (rôles `admin` puis `direction`), « Modifier… » ouvre une modale dont le titre n'est ni un titre de création ni celui de la commande de création de l'écran, préremplie par la ligne ; un champ riche de la création est aussi dans l'édition ; aucun champ riche n'est réservé à la création dans le code source. Chaque commande « Modifier… » distincte est essayée. Premier passage (340 écrans) : deux échecs, `cfg-types-piece` (le défaut C) et `m1-patients` : la modale de modification d'un patient **levait une erreur de type** quand une fiche ancienne portait ses allergies ou antécédents en texte au lieu d'une liste. | Aucun autre écran n'ouvre la création par « Modifier ». Le kit (`ControleurFormulaire`) convertit un texte reçu par une liste à choix multiples en liste de ses éléments (rien n'est perdu). |

## 2. Le kit

- `EditeurTexteRiche` ouvre un contenu qui n'est pas un document Delta (ancien texte brut) **tel quel**, au lieu de l'afficher vide.
- `ChampDef.stockageTexte` : champ riche rétro-compatible (texte brut sous le nom du champ, Delta sous `<nom>Riche`) ; `blocTexteOuRiche` pour l'impression. Détail et liste des champs passés : `audit-textarea-editeur-riche-25-11.md`.
- `CfaTableau` : clé `cfa:modifier:<id>` sur la commande « Modifier » ; `tarifs-consultation:prix:<id>` sur l'action de « Tarifs de consultation ».

## 3. Preuves

- `modales_edition_editeur_riche_test.dart` (7 cas) : écrits d'abord, les six cas d'écran **échouaient** sur le code d'avant (« Nouvelle prestation » au lieu de « Fixer le prix » / « Proposer un changement de prix », éditeur absent de la modification) ; verts après correctif.
- `modifier_ouvre_edition_test.dart` : cliquet paramétré (§ 1, D).
- Tests ajustés à la décision : `cfg_types_piece_prix_test`, `m2_tarifs_consultation_test` (« Fixer le prix »), `editeur_texte_riche_test` (texte brut affiché).
- Verts : `types_piece_texte_riche_test`, `cfg_types_piece_prix_test`, `m2_tarifs_consultation_test`, `editeur_texte_riche_test` ; écrans passés à l'éditeur riche : `m3_bloc_test`, `m3_rapport_test`, `m3_observation_test`, `m2_consultation_test`, `m2_imagerie_test`, `m4_comptes_rendus_test`, `m1_test` (aide de saisie des tests : `aide_texte_riche.dart`).
- Cliquets : `controle-identite` (0), `inventaire-en-dur` A à H conformes (le préfixe `CONS-` d'une spécialité vient d'une seule fonction, `codePrestationDeSpecialite`), `roles_en_dur_global_test`, `gestes_reserves_test` (domaine), `messages_supprimes_test`, `rg_non_affiche_test`, `modaux_design_test`, `cartes_uniformes_test`, `parite_hubs_test`, `parite_autonomes_test`, `parite_ecrans_test`.
- Manuel administrateur (source seulement, PDF non régénéré) : `ch-configuration-clinique.html` (« Fixer le prix », « Modifier le prix » d'un type rattaché par sa ligne de grille, texte en vigueur dans la modale de modification, « Proposer / Modifier le prix » de « Tarifs de consultation »). Les captures `cfg-53` et `cfg-76` sont à refaire avec les PDF.

## 4. Limites

Suite complète du poste non lancée (un fichier à la fois) ; build Windows non refait ; manuels PDF non régénérés ; mobile non concerné.
