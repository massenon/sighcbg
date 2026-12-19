# Écran « Synchronisation » au poste, version du protocole, fileul « jamais vu », instantané du stock, horodatage des factures (23/11/2026)

Décisions de la Direction du 23/11/2026 : section « reprises du projet d'origine » (U 1 à U 12, AC, AD) et « Confirmations du 23/11/2026 (soir) » de `docs/prd/DECISIONS-2026-11-21.md`. Cinq points, un commit par point. Le relais reste OPAQUE (ADR-0005, 0007) : il ne reçoit que des compteurs et des horodatages, jamais un nom ni une valeur métier.

## 1. Écran « Synchronisation » (U 1 à U 6, U 12), côté mère et côté fileul

**Ce qui existait déjà** (lot RLS-SYNC du 13/11/2026) : le panneau du relais (écran « Synchronisation », réglages `reglage.synchro.*` en base), la liste blanche des indicateurs (`fileuls`, `protocole`), les compteurs de la mère (appareils, dernier contact, curseur de journal, conflits, battement, rang de réplication) et les seuils de supervision d'un fileul (30 min, 240 min, 500 opérations). Rien n'est refait : le poste réutilise ces compteurs.

**Ajouté**

- Domaine `packages/domaine/lib/src/mere/synchro_sante.dart` : les règles de jugement, une seule fois, sans horloge (`synchroJugerFileul`, `synchroJugerMobile`, `synchroJugerMere`, `synchroJugerBoite`, `synchroJugerLiaisonFileul`, `synchroPireNiveau`, `synchroLibelleEtat`) et les seuils (`seuilsSynchroA`). Un état non mesuré se dit (`non_publie`, `jamais_vu`, niveau `inconnu`) : jamais zéro, jamais vert.
- Réglages en base avec défaut, famille `mere`, versionnés par date, bornés (`definitions.dart`) :

| Réglage | Défaut | Bornes |
|---|---|---|
| `mere.synchroHistoriqueJours` (U 1) | 90 | 30 à 365 |
| `mere.synchroIntervalleReleveMinutes` (U 2) | 10 | 1 à 60 |
| fileul en retard / silencieux / retard de journal (U 3) | 30 min / 240 min / 500 | réglages de supervision existants `mere.supervisionPosteSilence*`, `mere.supervisionPosteRetardOperations` (une seule source) |
| `mere.synchroMereEnRetardMinutes` / `…SilencieuseMinutes` (U 4) | 2 / 5 | 1 à 120 / 2 à 1440, paire ordonnée |
| `mere.synchroMobileEnRetardHeures` / `…SilencieuxHeures` (U 5) | 12 / 48 | 1 à 168 / 2 à 720, paire ordonnée |
| `mere.synchroBoiteEnveloppesMax` (U 6) | 200 | 10 à 100 000 |
| `mere.synchroFileulJamaisVuJours` (U 11) | 1 | 1 à 30 |

  Une paire « en retard < silencieux » renversée retombe sur ses valeurs d'attente ensemble.
- Moteur `packages/sync_dart/lib/src/synchro_sante.dart` : `etatSynchronisationMere` rassemble l'état (route `GET /admin/synchronisation`, droit d'administration) : fileuls et téléphones appairés avec leur jugement, dernier contact, retard de journal, conflits, boîte du relais par appareil (enveloppes déposées moins enveloppes relevées, demandée au relais ; `null` = « non mesurée » si le relais ne répond pas), dernier battement, retard de réplication, publication (nombre de fileuls publiés, version du protocole). `releverSynchronisation` (tour du pont, un relevé par intervalle réglé) inscrit chaque CHANGEMENT d'état au journal technique (source `synchro`) et purge au-delà de la durée de conservation réglée : l'historique est la suite des changements, pas un tableau de mesures. Un dépôt d'un téléphone note désormais son dernier contact.
- Poste, côté mère : `apps/poste/lib/modules/mere/mrb_synchronisation.dart`, écran `mere-synchronisation` (module MERE, droits de « Supervision » : administrateur et DAF). Côté fileul : `apps/poste/lib/modules/mere/synchro_fileul_ecran.dart`, écran `cfg-synchronisation` (droits de « Ce poste ») : lien avec la mère, dernier échange, file d'attente, refus à traiter avec code, motif et geste. Compteurs du moteur lus par `MoteurFileul.synchro()` (`apps/poste/lib/sync/synchro_fileul.dart`) ; un poste sans mère le dit (ce n'est pas une panne).
- Navigation : écrans ajoutés par `DonneesNavigation.ecransAjoutes` (le manifeste engendré n'est pas modifié) ; écart daté dans `apps/poste/test/parite_ecrans_test.dart` (`ecransDeLaCible`).
- Relais : l'alerte de battement LIT le réglage en base « mère silencieuse » (`Reglages::seuilBattementMs()`, 5 minutes par défaut) au lieu de la constante d'environnement ; `RELAIS_SEUIL_BATTEMENT_MS` ne reste qu'un crochet du banc (honoré quand `RELAIS_BANC=true`).

**Limites dites** : historique et boîtes ne sont pas vérifiés contre un relais réel en ligne (la boîte est testée « non mesurée » ; le calcul sur un relais répondant est celui de la relève existante) ; l'écran n'a pas été regardé dans l'application lancée (tests d'écran seulement).

Tests : `packages/domaine/test/synchro_sante_test.dart`, `packages/sync_dart/test/synchro_sante_test.dart`, `apps/poste/test/synchronisation_ecran_test.dart`, `apps/web/tests/Feature/Synchro/SynchronisationTest.php` et `RelaisTest.php`.

## 2. Version du protocole publiée par la mère (U 9)

- `versionProtocole` (`packages/sync_dart/lib/src/commun.dart`) est la seule source (entier de 1 à 9999). La mère la publie dans `indicateursBattement()` (clé `protocole`) ; le relais acceptait déjà la clé (liste blanche) et l'affiche. Valeur : 1 (premier numéro publié ; à augmenter quand le format des enveloppes ou du journal change de façon incompatible).
- La liste fermée des champs publiés (`mrbChampsPublies`) passe à quatre ; le test d'opacité lit désormais `indicateursBattement`.
- Non fait : la mère de référence en Node du banc ne publie pas encore la clé (elle n'a pas accès à la constante Dart) ; le relais, lui, la lit quand elle existe.

## 3. Alerte d'un fileul « jamais vu » après UN jour (U 11)

- Mère : la date d'appairage est inscrite (`appareils.appaire_le`, colonne ajoutée par migration) ; la supervision passe un poste jamais vu en ALERTE après le délai réglé (1 jour), « à surveiller » avant ; sans date connue, la première lecture fait foi (jamais une date inventée).
- Relais : réglage `fileul_jamais_vu_jours` (défaut 1, bornes 1 à 30, semé par la migration `2026_11_23_000000_relais_fileul_jamais_vu.php`) et alerte `fileul_jamais_vu` ; le relais ne connaît pas la date d'appairage, il compte à partir de son premier relevé du poste.

## 4. Instantané daté du stock (AC)

- Domaine `packages/domaine/lib/src/stock/instantane_stock.dart` : construction (une ligne par article actif `[id, total, gros, détail]` et par lot), choix du plus proche ANTÉRIEUR OU ÉGAL, lecture d'un article, « quand figer ».
- Lot du soir de la mère : `apps/poste/lib/sync/service_instantanes_stock.dart` (démarré par la mère seule). Heure réglée `mere.instantaneStockHeure` (23 h par défaut, 0 à 23), démarrage tardif pris en compte, UN instantané par jour (identifiée par son jour `AAAA-MM-JJ`), jamais réécrit (garde `INSTANTANE_FIGE` ; l'archivage reste permis, RG-14).
- Collection `instantanesStock` : famille B (ajout seul), reçue par les fileuls (`collectionsActivite`), écrite par la mère seule (`collectionsDeLaMereSeule`), jamais vers un téléphone (`collectionsInstantanesJamaisMobile`), vidée avec le jeu de démonstration (`cfbActiviteHorsJeu`). Miroir dans le banc (`packages/sync/banc/mere.js`).
- Assistant (`ast_executeurs.dart`, `_i07ALaDate`) : lit l'instantané le plus proche antérieur ou égal et dit sa date RÉELLE. Écart : la reconstitution depuis les mouvements (décision du 16/11/2026) est conservée comme recours pour une date qui précède le premier instantané ; « non calculable » (avec la date du premier instantané, ou « aucun instantané figé ») quand elle ne tient pas non plus. La valeur au CUMP à une date (intention I10) reste « non calculable » : l'instantané ne porte que des quantités.

## 5. Horodatage de création des factures (AD)

- `CollectionMagasin.horlogeCreation` : chaque facture insérée reçoit `_creeLe` (UTC, ISO 8601) lu à l'horloge du poste ; écrit une fois, la garde `HORODATAGE_FIGE` refuse de le modifier ou de le retirer (seule une facture d'avant la décision, sans horodatage, peut en recevoir un, une fois). Il voyage avec la fiche (synchronisé). L'import (`port_magasin.dart`) ne le réécrit plus.
- Domaine `factureCreeeApresLot` (`jeux_import_assurance.dart`) : l'annulation d'un lot de couvertures compare l'horodatage de création de la facture à l'instant du lot ; seule une facture sans horodatage retombe sur la comparaison prudente des jours.

Tests : `packages/domaine/test/import_assurance_test.dart`, `apps/poste/test/horodatage_creation_facture_test.dart`, `packages/domaine/test/instantane_stock_test.dart`, `apps/poste/test/instantane_stock_service_test.dart`.
