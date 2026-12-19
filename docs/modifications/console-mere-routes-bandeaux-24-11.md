# Console de la mère : routes d'exploitation, bandeaux, deux textes, tests fragiles (24/11/2026)

Source qui fait foi : `docs/prd/DECISIONS-2026-11-21.md`, section « Décisions du 24/11/2026 (routes de la console, bandeaux, deux textes, tests ; images 168 et 169) ». Suite de `console-mere-correctifs-24-11.md`.

## 1. Trois routes de la mère, trois écrans branchés

Nouveau module `packages/sync_dart/lib/src/console_exploitation.dart`, appelé par `Mere.route` (donc sous le verrou de la route, sans le reprendre) après `adminOk` (refus `admin_requis` sinon). Aucune route n'écrit ; aucune ne rend le contenu d'une opération (`champs`) ni d'un lot (`fiches`).

| Route | Tables lues | Réponse |
|---|---|---|
| `GET /admin/plages-baux` | `plages`, `fiches` (codes de dossier), `baux`, `fiches` (stock) | plages : appareil, série, bornes, année, taille, **codes reçus** (série des dossiers seulement) ; baux : reste, stock de l'article à la mère, réserve de tous les baux de l'article, disponible hors baux |
| `GET /admin/operations` | `operations` | page par séquence décroissante ; filtres `appareil`, `collection`, `famille`, `du`/`au` (horloge de l'appareil, `hlc`), pagination `avant` + `limite` (100 par défaut, 500 au plus, comme `GET /admin/journal`) ; `total`, `suivant`, collections et familles présentes |
| `GET /admin/lots` | `sortie` (messages `lot` des mobiles), `operations` | lot : mobile, rang, dépôt (`le`), expiration, dossiers, catalogue, remise au relais, **saisies remontées** depuis le dépôt |

Seule modification d'un moteur : la charge d'un lot (`Pont.lot`) porte désormais `le` (date du dépôt) et `seq` (séquence du journal au dépôt). Le téléphone les ignore. Un lot déposé avant cette date se lit sans date ni retour (« non disponible »).

**Ce que la mère ne tient pas, et qui n'est pas inventé** (dit « non disponible » à l'écran) : le prochain numéro d'un poste (les restants d'une plage s'écrivent « au plus » : taille moins les codes reçus) ; le compte d'une série autre que les dossiers (bons, commandes) ; les numéros PROV- en attente (la mère les réconcilie à la réception, ceux d'un poste restent sur le poste) ; l'alloué et le consommé d'un bail (la mère ne garde que le reste) ; la tournée et les saisies non parties d'un téléphone. Aucune fonction d'attribution n'est ajoutée : une plage s'alloue et un bail s'accorde à la demande de l'appareil, jamais depuis la console (carte « Gestes »). Une boîte vidée au changement de relais (ADR-0010) n'a plus ses lots.

**Console** (`apps/poste/lib/modules/mere/mra_source.dart`, `mra_exploitation.dart`) : `SourceMraClient` lit les trois routes ; un refus remonte en `ErreurMere` (code, motif, geste) dans la bannière. Écrans : compteurs (plages actives avec indice des séries non comptées, baux ouverts ; opérations au journal ou du filtre ; lots actifs, dossiers sur le terrain, saisies remontées), colonnes ajoutées (Série, Codes reçus, Stock de la mère, Disponible hors baux, État ; Famille ; Remis au relais, Saisies remontées), filtres du journal (Appareil, Collection, Famille, Période) appliqués par la mère, « Opérations plus anciennes », états vides francs (« Aucune plage allouée. », « Aucune opération pour ces filtres. », « Aucun lot déposé. »). Les colonnes et compteurs de la maquette restent (parité). Droits : commandes d'écriture (Renvoyer vers tous, Composer un lot) selon le droit d'écriture de l'écran lu de la matrice, absentes sinon. La famille s'affiche par sa lettre (aucun libellé écrit dans l'écran). « À traiter » (refus consolidés) reste « non disponible » : hors périmètre.

**Preuves** : `packages/sync_dart/test/console_exploitation_mere_test.dart` (vraie mère : refus `admin_requis`, base vide, plages et baux avec RG-03, journal filtré et paginé sans contenu, lot et retour) ; `apps/poste/test/console_mere_exploitation_reelle_test.dart` (vrais écrans, vraie source, vraie mère remplie par ses propres moteurs) — **mutation** : l'ancienne source (`null`) fait échouer les trois essais d'écran ; `mra_ecrans_test.dart` (59 essais, filtres, pagination, lecture seule, panne).

## 2. Bandeaux explicatifs retirés

Notes « règle » (texte sous l'en-tête) retirées de : Lots de tournée, Clé de la clinique, Indicateurs publiés, Intégrité, Journal technique, Réinitialisation, Relais en ligne, Sauvegardes, Passerelle SMS, Journal SMS, Synchronisation (mère), Synchronisation (fileul), Clé de restauration, Demandes d'accès, Reprise d'un poste. Notes d'explication de même nature retirées : indicateurs agrégés (« Le relais en ligne ne lit aucun dossier… »), intégrité (« Débloquer remet l'appareil… »), passerelle SMS (« La mère compose le SMS… »). La règle reste en commentaire. Textes ajoutés à `messages_supprimes_test.dart` (`_supprimesLe24112026Mere`). Parité : sans appareil bloqué, les noms « Débloquer » et « Révoquer » (commandes de ligne, toujours présentes) ne sont plus à l'écran Intégrité ; écart voulu noté dans `parite_ecrans_test.dart`.

**Gardés (messages d'état, pas des bandeaux)** : bannière de panne (code, motif, geste), accusés de renvoi, « à réappairer », silence au relais, horloge à vérifier, relais non configuré, passerelle fermée, paramètres manquants, refus SMS, réglages non lus, « non disponible » des refus consolidés (« À traiter »).

**Signalés, non retirés (à trancher)** : la carte « Gestes » des écrans Plages et baux et Lots (elle nomme les commandes absentes : « Allouer une plage », « Accorder un bail », exigées par la parité) ; l'avertissement de la fenêtre « Changer de relais » (`mra_supervision.dart`, conséquences avant un geste risqué) ; les procédures de restauration et de remplacement de la mère (`mrb_sauvegardes.dart`) ; « Ce que l'assistant ne vérifie pas » et le format du fichier d'inventaire (`mrc_cycle.dart`) ; « Le nom du patient n'est jamais envoyé » (`mrb_sms.dart`, affiché quand le modèle contient la variable).

## 3. Deux textes de « Rejoindre une clinique » (images 168 et 169)

Retirés : le sous-titre « Avec le code d'appairage affiché sur la console de la mère… » (`ins_ecrans.dart`) et le texte de l'onglet « Demander l'accès » (`ins_demande_acces.dart`). Absents des manuels sources. Ajoutés à `messages_supprimes_test.dart`. `demande_acces_ecrans_test`, `demande_acces_relance_test`, `installation_ecrans_test` : verts.

## 4. Deux essais fragiles sous charge

Causes **prouvées** :

1. `utilisateur_attribue_mere_test` : sous charge (un essai lourd à côté), 2 échecs sur 10, `HttpException: Connection closed while receiving data, uri = /depot` au `tearDown` : le faux relais était fermé de force pendant un dépôt de la boucle de la mère ; l'erreur, non gardée, était imputée à l'essai. Correction : le faux relais absorbe sa propre fermeture.
2. Les deux essais : l'échéance FIXE de 1,5 s des requêtes du fileul vers la mère (`fileul.dart`). Ramenée à 5 ms (réponse lente simulée), les deux essais échouent par `mere_ne_repond_pas`. Correction : échéance réglable (`ConfigFileul.delaiMereMs`, 1,5 s en service, inchangé) ; les essais posent 120 s.
3. `export_portable_test` (« vérifier ne fait que lire ») comptait les entrées du dossier temporaire du SYSTÈME, partagé avec les essais parallèles. Correction : dossier temporaire isolé (`IOOverrides`) ; effacement des dossiers d'essai avec échéance (Windows relâche tard ses fichiers).

Après correction, sous charge parallèle : `utilisateur_attribue_mere_test` 10 fois vert, `export_portable_test` 5 fois vert (plus 5 et 5 avant la dernière correction).

## 5. Manuels

`docs/manuels/src/admin/ch-poste-mere.html` : Journal des opérations, Plages et baux, Lots de tournée décrits tels qu'ils sont ; légendes des captures « non disponible » marquées « à régénérer » ; rappel « Avant de débloquer… » retiré de l'Intégrité. PDF non régénérés.

## Limites

Non vérifié : la suite complète du poste (non lancée, consigne), PostgreSQL (le SQL des routes est dans le sous-ensemble commun, non essayé sur PostgreSQL), les captures des manuels (non régénérées), l'installateur.
