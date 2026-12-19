# Schéma de données en version 2, arrêt maximal, copie horaire des scans, pharmacien à la caisse de la pharmacie (23/11/2026, nuit)

Branche `tr-t7`. Source : `DECISIONS-2026-11-21.md`, « Validations une à une du 23/11/2026 (nuit) ». Complète `mise-a-jour-logiciel-23-11.md`, `role-pharmacien-rouvert-23-11.md` et `caisse-suites-23-11.md`.

## 1. Schéma de données en VERSION 2

| Élément | Réalisation |
|---|---|
| Chaîne de production | La migration M002 (« champs nuls retirés, noms archivés », non destructive, idempotente, noms seulement au journal) est la migration n° 2 de `migrationsDonnees` ; son code vit dans `schema_donnees.dart`. `schemaDonneesCourant` = 2. `migration_m002.dart` ne garde que les noms d'usage (`migrationM002`, `chaineAvecM002()` rendent désormais la chaîne de production, sans doublon). |
| Poste en version 1 | Migre EXPLICITEMENT : `brancherPersistance(migrer: false)` refuse (`MIGRATION_A_LANCER`, rien n'écrit), l'écran « Mise à jour du format des données » demande le secret d'administration, exige copie et export récents, migre pas à pas (reprise après interruption au dernier pas), contrôle les comptes par collection (archivées comprises), journalise (`maj/journal.jsonl`). Un poste d'avant la chaîne (schéma 0) passe 0 → 1 → 2. |
| Poste neuf | Naît au schéma 2, sans migration ni entrée de journal (testé). |
| Mère, banc, export portable | Aucune valeur recopiée : la mère (`meta.schema`), l'export (`manifeste.schema`) et le banc Node (`mere.js` lit la constante dans `schema_donnees.dart`) suivent la constante. Le format du FICHIER d'export (`epFormat` = 1) est un autre numéro (celui du conteneur) et ne bouge pas. Relais : le champ `schema` des instantanés (`IndicateursClinique::VERSION_SCHEMA`) est la version du format d'instantané, sans lien : inchangé. |
| Écart de version | Un fileul resté au format 1 face à une mère au format 2 reste dans la tolérance (`maj.ecartVersionTolere` = 1). |

## 2. Arrêt maximal toléré (`maj.arretMaxMinutes`)

Réglage de clinique, famille « Mise à jour du logiciel » : 60 par défaut, bornes 5 à 480, libellé « à valider ». Dit AVANT de lancer, sur l'écran « Mise à jour du logiciel » (`maj2:arret`) et sur l'écran de migration au démarrage (`migration:arret`) : « Arrêt prévu : au plus N minutes ; fenêtre conseillée : la nuit ». La durée MESURÉE de la migration (rapport, message final, journal `migration/duree` ou `duree_trop_longue`) et celle du retour arrière sont comparées : dépassement = alerte nommée `ARRET_TROP_LONG`, NON bloquante. Le texte de `majIndicationFenetre` ne dit plus que l'arrêt « reste à donner par la Direction ». La valeur 60 reste provisoire.

## 3. Copie locale des scans de la mère, toutes les heures

Réglage `fichiers.periodeSauvegardeMinutes` (famille « Fichiers numérisés », 60 par défaut, bornes 15 à 1440, « Décision du 23/11/2026 »). La mère regarde chaque minute si la période est écoulée (`copierScansSiDu`) et lance la copie INCRÉMENTALE et VÉRIFIÉE du dossier des scans (`StockFichiers.sauvegarder` : fichier relu et comparé à son empreinte, source altérée jamais propagée, rien de supprimé). Si le dossier de sauvegarde disparaît (disque débranché : le dossier parent ne peut plus être créé), alerte `DESTINATION_SCANS_ABSENTE` une fois, copie suspendue, puis `DESTINATION_SCANS_RETROUVEE`. La copie qui accompagne la sauvegarde chiffrée quotidienne de la base est conservée (incrémentale, presque gratuite). Le contrôle d'intégrité de nuit et la copie hors site (planificateur `horssite_mere.dart`) gardent leurs réglages.

## 4. Pharmacien à la caisse de la pharmacie

Il encaisse AUSSI les ventes de la pharmacie. Tout est de la CONFIGURATION (fiche `RBAC03` du jeu, `socle.dart`, `_rouvrirLePharmacien`) : écrans `m8-facturation` et `m8-paiements` (lecture et écriture), geste `caisse_session` accordé par `droitsGestes` de la fiche (jamais un nom de rôle dans le code). La session de caisse est requise (BK 4) : sans elle, `SESSION_CAISSE_REQUISE` et « Ouvrir ma caisse » est la seule commande. `ecransOuvertsParGeste` ouvre « Sessions de caisse » à tout détenteur de « Tenir sa caisse » (c'est là qu'on clôture SA session) ; les commandes de validation y restent au geste `caisse_valider_cloture`. Restent refusés : état de caisse général (`m8-caisse`), recettes, registre des factures (donc factures à un tiers), crédits patients, paramètres de caisse, rapprochement Mobile Money, comptabilité, MECeF, validation de clôture, retransmission. La copie mobile `rbac.livre.json` est recopiée du jeu. La fiche de base `rolesBase` du pharmacien porte désormais ses `ecrans` (elle était vide, ce qui faisait échouer la parité de `assistant_ecran_droits_test`). Build sans jeu : `rbac` et `rolesBase` sont des essentielles, le périmètre est conservé.

## À valider / limites

* Arrêt maximal 60 minutes : provisoire. Durée réelle de migration sur le matériel de la clinique : non mesurée.
* Pharmacien : aucune restriction de NATURE de facture (un pharmacien qui facture une consultation n'est pas arrêté par le logiciel ; une règle « lignes de pharmacie seulement » demande une décision). Il lit la liste de toutes les sessions de caisse (écran des sessions) sans pouvoir les valider.
* Copie des scans : la détection de « destination disparue » ne couvre qu'un disque entier absent ; un dossier effacé sur un disque présent est recréé et recopié en entier. Non essayé sur un disque amovible réel.
* Parcours non rejoué dans l'application Windows réelle ni sur PostgreSQL.

## Tests

Domaine : `schema_donnees_test`, `maj_parcours_regles_test`. Poste : `maj_parcours_test`, `maj_parcours_ecran_test`, `role_pharmacien_rouvert_test` (session, encaissement, refus sans session, pas d'accès fiscal, guichet à l'écran). Sync_dart : `fichiers_test` (copie à la période, incrémentale).
