# Passe d'intégration du 08/12/2026 : relevé des résultats

Objet : après les chantiers parallèles du 08/12/2026 (appairage sans durée, textes riches, comptes validés 571100 / 521100 / 447000, préparation de la mise à jour d'un fileul, retouches d'écrans, couvertures à « Assurés et cartes » et droits de l'accueil, Importations, rubans Caisse / Compta / Assurance, bornes vitales à deux niveaux, maternité, Spécialités), remettre toutes les suites à zéro échec sans revenir sur une décision, et prouver les contrôles comptables demandés par l'expert-comptable de la Direction.

Le même relevé existe dans le dépôt de l'autre installation (mêmes corrections, à l'identité près).

Toutes les commandes lourdes ont tourné une à une, sous le verrou de la machine, `flutter test -j 1`, sans `SIGH_JEU` dans l'environnement.

## 1. Résultats par suite

| Suite | Avant | Après | Remarque |
|---|---|---|---|
| `packages/domaine` : `dart test` | 9 échecs (7 156 réussis) | 0 échec à 11 h 45 (7 183 réussis, 105 ignorés). En fin de journée : 9 échecs, tous dans des chantiers en cours (7 437 réussis) | Voir § 2.1 ; 18 essais ajoutés (`controles_comptables_test.dart`, réussis). Fin de journée : `ass_recouvrement` (2), `ass_reglement_tresorerie` (2 ; la liste des modes admis ne contient plus « especes »), `ass_ventilation`, `hos_mat_passerelles`, `hos_securite`, `listes_reference` (`listes.dotations.*`), `roles_en_dur_global` (`stock_dashboard`, `gestes_reserves`, `hos_securite`). |
| `packages/sync_dart` : `dart test` | 321 / 321 | 321 / 321 | |
| `packages/rbac` : `node --test` | 25 / 25 | 25 / 25 | |
| `controle-identite.mjs` | 0 | 0 | |
| `inventaire-en-dur.mjs --cliquet` (A, B, C, D, E, G, H) | conforme | conforme | A 0, B 0, C 8, D 22, E 0, G 0, H 2. |
| `panneau-jetons.test.mjs` | 31 / 31 | 31 / 31 | |
| `engendrer-jetons-relais.mjs --verifier` | à jour | à jour | |
| Jeu livré : `tool/generer_jeu_baguidi.dart` puis `test/generer_jeu_baguidi_test.dart` | — | 8 / 8 | Régénéré : un fichier réécrit (`rolesBase.json`), le jeu est déterministe. |
| `apps/poste` : `flutter test -j 1`, suite complète en deux passes (fichiers a → m3, puis m3 → fin et rejeu des fichiers corrigés) | Passe 1 : 14 échecs (2 472 réussis) avant l'arrêt. L'arrêt est voulu : un autre chantier avait cassé la compilation (§ 2.2). | Passe 2 : 45 échecs (2 924 réussis). Après corrections et rejeu ciblé : il reste les échecs des chantiers en cours (§ 5 bis). | Le premier passage a duré environ 100 minutes pour la moitié des fichiers. |
| `apps/mobile` : `flutter test -j 1` | — | 163 réussis, 29 ignorés, 0 échec | |
| `apps/web` : `php artisan test` (SQLite en mémoire) | — | 324 réussis, 7 ignorés, 0 échec | |
| Banc Node (`node --no-warnings banc/run.js`) | — | 779 / 779, 74 scénarios | |
| Banc Dart (`SIGH_MERE=dart SIGH_FILEUL=dart SIGH_MOBILE=dart`) | — | 783 / 783, 74 scénarios | Exécutables reconstruits (`construire.sh`). |
| Classeurs livrés `docs/donnees-livrees` | non à jour | régénérés (29 classeurs, outil `tool/exporter_jeu_xlsx.dart`) | Les modèles d'import ont été alignés le 08/12 ; `controle-identite` reste à 0 après la régénération. |

## 2. Corrections (cause, puis correction)

### 2.1 Domaine

- `cpa_comptabilite_test.dart` (5 échecs) et `cpc_exercice_test.dart` (4 échecs). Cause : changement VOULU. Le jeu de référence porte désormais la caisse 571100 « Caisse siège social » et la banque 521100 « Banques locales » (comptes validés par le comptable le 07/12/2026) ; les vecteurs de la maquette portent encore 571000 « Caisse » et 521000 « Banque ». Correction : les deux essais relisent le numéro, l'intitulé et l'identifiant dérivé du numéro par une table de correspondance déclarée en tête de fichier ; les montants, les mouvements et l'équilibre restent ceux de la maquette. Le tableau de bord lit les racines de trésorerie 571100 / 521100.

### 2.2 Poste

Chaque essai ci-dessous a été réaligné sur une décision datée du 08/12/2026. Aucun contrôle n'a été affaibli : les exceptions ajoutées sont nommées et motivées dans les listes que les essais prévoient pour cela.

- **Compilation** (régression) : `lib/modules/m9/rejets_contestations.dart` et `lib/modules/m9/encaissements_assureurs.dart` employaient le type `Fiche` sans importer `donnees/magasin.dart`. Toute la suite cessait de compiler. Correction : import `show Fiche`.
- `aib_validation_statuts_test` : l'AIB retenu est 447000, compte validé le 07/12 (ancienne graine 4478).
- `archivage_couverture_test` : « Archiver la couverture » se fait dossier par dossier, car les lignes d'« Assurés et cartes » sont des dossiers patients. Correction : exception motivée, en source et à l'exécution.
- `barre_vecteurs_test` : l'accueil a l'action rapide « Assurés et cartes ».
- `cfg_organisation_test` : rangées absentes de la maquette, que le réel retire quand la matrice ouvre l'écran au rôle :
  - M9 pour l'accueil ;
  - rangée secondaire M8 « Dotations & action sociale » ;
  - rangée secondaire M10 « Assurance du personnel » au ruban Assurance.
- `cfg_pieces_test` : l'écran s'appelle « Registre des certificats délivrés » ; le titre de page et le titre du tableau portent le même texte.
- `fermetures_baguidi_test` : « Responsable Maternité », écran fusionné, porte l'union des droits ; il est exclu de la comparaison case à case avec la matrice d'origine.
- `classeurs_rechargement_test` et `import_ecrans_references_test` : le catalogue des analyses s'importe dans `analyses`. Les classeurs livrés ont été régénérés par l'outil du dépôt.
- `m9_v2_test` : l'aide sous l'IFU d'une compagnie est retirée.
- `parite_autonomes_test`, `parite_ecrans_test` et `parite_hubs_test` : écarts déclarés :
  - tarification à l'Accueil ;
  - « Catalogue tarifaire » et « Catalogue des prestations » hors navigation ;
  - registre des certificats ;
  - descriptions des jeux d'import allongées ;
  - carte « Rappels de facturation » retirée ;
  - cartes de « Compagnies partenaires ».
- `reglages_poste_test` : avec cinq rubans de plus, la rangée d'onglets est construite à la demande. La fenêtre d'essai est élargie, et le ruban « Finances » s'appelle « Caisse ».
- `textarea_documents_rediges_test` : la valeur des bornes vitales est une zone de texte simple (décision du 08/12), lue telle quelle par le domaine. Elle est ajoutée à la liste fermée.
- `lib/donnees/migration_droits_accueil.dart` : le motif journalisé ne cite plus une décision datée. C'est le cliquet « aucun texte visible ne cite une décision datée ».

## 3. Contrôles comptables (a à g)

Fichier ajouté : `packages/domaine/test/controles_comptables_test.dart` (18 essais). Fonction ajoutée au domaine : `rapprocherMecefComptabilite` (`packages/domaine/lib/src/caisse/rapprochement_mecef_compta.dart`).

| Contrôle | Prouvé par | État |
|---|---|---|
| a. Aucune écriture déséquilibrée ; écriture validée intangible | `controles_comptables_test.dart` (groupe a) : quatre cas d'encaissement automatique équilibrés et en brouillon ; une liste automatique déséquilibrée est refusée (`ECRITURE_DESEQUILIBREE`) avant toute écriture ; une saisie manuelle validée déséquilibrée est refusée ; un brouillon déséquilibré ne se valide jamais ; une écriture validée ne se modifie ni ne s'archive (`ECRITURE_VALIDEE_INTANGIBLE`). Déjà : `cpa_v2_test.dart`, `cpa_syscohada_test.dart`, `cpa_contrepassation_test.dart`, `encaissement_test.dart`. | Prouvé, avec une réserve : la saisie MANUELLE accepte un brouillon déséquilibré (comportement de la maquette, vecteur `brouillonDesequilibre`). Il n'entre ni dans la balance, ni dans les états, ni dans la clôture (validées seulement), et la pré-clôture bloque tant qu'il reste un brouillon. Voir § 5, question 1. |
| b. Numérotation continue (CAI, BQ, BQE, OD…) | `controles_comptables_test.dart` (groupe b) : CAI une pièce par facture, rangs 1 à n, un second versement garde son numéro ; une série par journal ; une pièce archivée garde son rang. Déjà : `encaissement_test.dart`, `cpa_comptabilite_test.dart`, `numerotation_test.dart`. | Prouvé sur UN poste. NON prouvé entre postes : le rang est tiré sur le poste qui écrit, sans plage réservée aux écritures ; deux fileuls hors ligne peuvent tirer le même rang. Le doublon est marqué à la fusion et annoncé (`pont_regles_test.dart`, alerte `dbl-ecr`), il n'est pas empêché. Aucun scénario du banc ne le couvre. Voir § 5, question 2. |
| c. Caution et rejets | `controles_comptables_test.dart` (groupe c) : imputation à la sortie 419100 au débit, 411110 au crédit ; comptes des trois issues. Déjà : `caisse_ecrans_test.dart` (encaissement de la caution au crédit de 419100), `ass_recouvrement_test.dart` (issues A, B, C équilibrées), `cpa_syscohada_test.dart` (un vecteur par schéma, retour unique 416100 → 411120, `PERTE_HAO_DECISION_REQUISE`). | Prouvé. |
| d. Stock : PAMP des médicaments, pertes | `controles_comptables_test.dart` (groupe d) : PAMP recalculé à chaque entrée (arrondi au franc), valeur = quantité × PAMP ; compte de perte 603x ou 658, jamais 651. Déjà : `stock_v3_test.dart`, `stock_v2_test.dart`, `cpa_syscohada_test.dart` (refus d'un compte 651 au réglage), `apps/poste/test/prix_achat_reception_test.dart` (PAMP pour le seul médicament, autre article au prix proposé puis validé). | Prouvé. Le PAMP se recalcule pour tout article ; seul le prix de cession au PAMP est réservé aux médicaments (côté poste). |
| e. Rapprochement MECeF ↔ comptabilité | `controles_comptables_test.dart` (groupe e) : l'identité tient sur un jeu qui mêle comptant, part assurée, crédit soldé par avoir, bon du personnel, facture non normalisée, assuré à 100 %, caution, règlement partiel et perte ; un encaissement non comptabilisé ou une facture oubliée font un écart nommé ; une écriture archivée ne compte pas. | Fonction écrite et prouvée. Identité : FV − FA − reste à encaisser − pertes constatées = encaissements comptabilisés. Les pertes sont une ligne à part (sans elles une perte validée ferait un écart). L'écran est hors périmètre. Voir § 5, question 3. |
| f. Séparation des tâches | `controles_comptables_test.dart` (groupe f) : le caissier n'a aucun écran M12 et pas le droit « annuler » des remboursements ; il n'a ni `caisse_valider_bon_retour` ni `caisse_valider_cloture` ; `validerBon` le refuse (`BON_GESTE_RESERVE`), le comptable valide ; `LOT_AUTO_VALIDATION` pour le lot de primes ; le comptable n'a pas `valider_ref_direction` (perte au-delà du seuil), la Direction l'a. | Prouvé par le rôle. Réserve : `validerBon` ne compare pas le proposant et le validateur (un comptable qui proposerait validerait son propre bon). Voir § 5, question 4. |
| g. Aucune constante en dur | Cliquet `inventaire-en-dur.mjs` conforme ; `controle-identite.mjs` 0 ; `controles_comptables_test.dart` (groupe g) : un compte réglé en base l'emporte sur la graine. | Prouvé. |

## 4. Fichiers communs aux deux installations

Méthode : les deux dépôts sont comparés sur `apps/poste/lib`, `packages/domaine/lib`, `packages/sync_dart/lib` et `packages/sync/banc`. La comparaison ignore les fins de ligne, les commentaires et l'identité de chaque installation (nom, sigle, ville). Elle porte sur les fichiers modifiés le 08/12.

- **69 fichiers** ont été modifiés le 08/12 dans chaque dépôt, et ce sont **les mêmes 69**.
- Une fois l'identité mise de côté, leur code ne diffère que par :
  - des exemples d'adresse et de ville dans les modèles d'import ;
  - le nom d'hôte d'exemple du relais ;
  - une couleur de la charte (`coeur500` d'un côté, `danger500` de l'autre) ;
  - des fonctions propres à l'autre installation, antérieures au 08/12 : signataires des plannings, organigramme papier, états de planning, prix de départ, fiche du personnel imprimée ;
  - les réglages de ces fonctions dans `definitions.dart`.
- **Un écart reste à trancher** : le thème d'affichage par défaut d'un poste (`parametres_poste.dart`) est `contraste` ici et `clair` dans l'autre installation. Antérieur au 08/12.
- Corrections de la passe : appliquées à l'identique dans les deux dépôts. Le nouveau fichier du domaine et le nouvel essai sont identiques octet pour octet.

## 5 bis. Échecs laissés aux chantiers en cours (à rejouer quand ils auront fini)

Ces essais échouent sur du code que d'autres agents modifiaient pendant la passe. Les écrans, règles ou essais ont été modifiés entre 12 h et 16 h, sans alignement achevé. Ils ne sont pas corrigés ici.

- **Maternité** : `m4_registres_test` (3), `m4_specification_test` (2), `parite_ecrans_test` (les cinq écrans m4 ajoutés ne sont pas déclarés dans `parite-statuts.json` ; « Responsable Maternité » fusionné), `roles_responsables_test` (Responsable Maternité), `ruban_services_cliniques_test` (5, ruban « Maternité »), `textarea_documents_rediges_test` (m4).
- **Hospitalisation & Bloc** : `m3_transfusion_test` (3), `ruban_accueil_hospitalises_test` (1), `textarea_documents_rediges_test` (`hos_erratum`), `messages_supprimes_test` (`hos_securite`).
- **Assurances** : `m9_assurances_test` (cartes de « Compagnies partenaires »), `roles_responsables_test` (Responsable Assurance), `textarea_documents_rediges_test` (`compagnies_statut`).
- **Caisse & remises** : `messages_supprimes_test` (`facturation.dart`, `definitions.dart`), `rg_non_affiche_test` (`remises.dart`).
- **Dotations & dons** : `services_en_dur_test` (`dons_gratuites.dart`), `messages_supprimes_test` (`dotations_poste.dart`, `dot_regles.dart`), `textarea_documents_rediges_test` (`dot/*`).
- **Laboratoire** : `rg_non_affiche_test` et `textarea_documents_rediges_test` (`labo_securite`), `m5_resultats_test` (8, statistiques modifiées à 14 h).
- **Pharmacie** : `m6_points_test` (1). Le point de stock passe au PAMP (décision du 06/12) ; les vecteurs de la maquette lisent le prix de vente.
- **Spécialités** : `textarea_documents_rediges_test` (`sp_ecrans.dart`, « Conduite à tenir »).
- **Instable** : `import_idempotence_direct_sync_test` (CAS 2). Le fileul adopté dépend de l'ordre d'arrivée à la mère ; l'essai est passé au rejeu.

## 5. Questions ouvertes (qui tranche)

1. Brouillon manuel déséquilibré : la maquette l'accepte (le refus vient à la validation). L'expert-comptable demande qu'aucune écriture déséquilibrée ne soit enregistrée, brouillon compris. Changer la règle de saisie : **le comptable, puis la Direction**.
2. Numérotation entre postes : faut-il réserver des plages d'écritures par poste (comme les factures et les bons) ou renuméroter à la mère ? **La Direction, avec le comptable** (décision d'architecture, ADR à écrire).
3. Rapprochement MECeF : confirmer la définition (pertes en ligne à part ; AIB du règlement d'une compagnie compté avec l'encaissement) et l'écran qui l'affichera. **Le comptable**.
4. Remboursement : interdire au proposant de valider son propre bon, quel que soit son rôle ? **La Direction**.
5. Compte de l'AIB subi : la graine du logiciel est 4492 alors que le tableau des comptes validés du 07/12/2026 porte 449200 (le compte de l'AIB retenu, lui, est passé de 4478 à 447000). Même compte en notation courte, ou graine à corriger ? **Le comptable**.
7. Rangée d'onglets du ruban : avec les rubans ajoutés le 08/12 (Caisse, Compta, Assurance, Maternité, Dotations), « Système » et « Poste mère » sortent de l'écran en 1 800 px pour l'administrateur ; il faut faire défiler la rangée. À voir sur poste réel : **la Direction** (regroupement des rubans).
6. Matrice : `matriceModules.caissier.M12` vaut voir / éditer / annuler alors que `parRole.caissier` n'ouvre aucun écran M12 (les droits d'écran viennent de `parRole`, l'écart est sans effet). La matrice est engendrée : à corriger à la source. **Le mainteneur de la maquette**.
