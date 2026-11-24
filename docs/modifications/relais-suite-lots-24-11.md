# Relais : suite des lots « fileuls par le relais » (24/11/2026)

Suite de `docs/modifications/fileuls-par-le-relais-24-11.md`. Sources : ADR-0010 (désormais **acceptée**), `docs/plans/PLAN-fileuls-par-le-relais.md`, décisions de la Direction du 24/11/2026 (`docs/prd/DECISIONS-2026-11-21.md` : codes créés à la mère, le relais lit et coupe ; sécurité de production ; déplacement par réappairage ; hébergement mutualisé avec cron) et précision du même jour transmise par la coordination : **réseau local d'abord, relais en secours**.

## 1. Ce qui change pour la clinique

- **Chemin par défaut des postes fileuls : `les_deux`** (réglage daté `sync.cheminFileul`, valeurs `les_deux`, `relais`, `local`). Le poste synchronise directement avec la mère quand elle répond sur le réseau de la clinique (instantané, sans Internet) ; sinon il passe par le relais ; il revient au réseau local dès qu'il le peut, sans intervention. Une seule file d'opérations : aucune saisie perdue ni doublée au basculement. Le port 9000 du PC central reste à ouvrir au pare-feu. Le relais reste le chemin des téléphones et de la copie hors site.
- Le chemin du dernier échange s'affiche dans la fenêtre « Synchronisation » du poste (« Réseau local », « Relais », « Hors ligne ») et au tableau des appareils de la mère (colonne « Chemin »).
- **Poste hors du bâtiment** : il s'appaire par le relais seul. La console de la mère donne, avec le code d'un poste, une **clé d'appairage** et l'adresse du relais (« Poste hors du bâtiment », ou « Clé hors du bâtiment » sur un code en attente) ; le poste les saisit à « Rejoindre une clinique existante », « Par le relais (Internet) » ; la mère valide l'appairage en relevant le relais (mère éteinte : l'écran le dit, « Vérifier de nouveau »).
- **Console de la mère** (geste réservé `gerer_appairage`, réglable par la fiche de rôle ; aucun nouveau geste) : « Tourner la clé » d'un poste, « Changer de relais » (adresse, secret, nouveau relais éprouvé d'abord, appareils « À réappairer », données locales gardées), tous deux inscrits au journal d'appairage et annoncés à la cloche. Un poste à réappairer affiche : « Ce poste doit être réappairé : demandez un nouveau code à l'administrateur ».
- **Panneau du relais** : Boîtes, Synchronisation, Codes et Tableau montrent les postes fileuls et la mère (rangs publiés, relevés, déposés, accusés, plancher, file, retard, renvois, échecs de dépôt nommés par jour, dernier échange, journal chiffré de la mère) ; les codes se lisent, se filtrent et se **coupent** d'urgence, jamais ne se créent. Métadonnées seulement.
- **Double authentification du panneau** (TOTP, sans service externe) : page « Double authentification » (clé de configuration, dix codes de secours), code demandé après le mot de passe, obligatoire en production (`RELAIS_TOTP_OBLIGATOIRE`), secours par fichier lu par le cron ; tout est journalisé. **CSP sans `'unsafe-eval'`** : Livewire en version CSP.

## 2. Ce qui est implémenté et prouvé

| Lot | Contenu | Preuve |
|---|---|---|
| Défaut `les_deux` | `definitions.dart`, `fileul_relais.dart` ; `les_deux` : local d'abord, relais en secours (panne du relais sans effet si le local répond), « Envoyer » par le même tour ; chemin noté à la mère (`chemin:<uuid>`, `GET /admin/etat` → `chemins`) | `fileul_relais_e2e_test.dart` « BASCULE » (local, local coupé → relais, saisie au relais puis local rétabli au milieu de l'échange → local ; une ligne `operations` par saisie, aucune perte) ; « APPAIRAGE ATTRIBUÉ » sans surcharge `local` |
| E banc | scénario `FILEUL-RELAIS` (`packages/sync/banc/scenarios-fileul-relais.js`) : deux fileuls, local puis local coupé (relais), mère coupée puis revenue, relais coupé puis revenu, retour au local ; relais Node : `/mere/accuse`, `plancher_n` | `node banc/run.js FILEUL-RELAIS` : 15 vérifications vertes (mère et postes Dart, relais Node) |
| F appairage par le relais seul | `POST /admin/code-relais` (mère), `Pont.helloPoste` (validation à la relève, bienvenue chiffrée par la clé d'appairage, clé neuve, refus nommés publiés), `POST /appairer-relais` (fileul, idempotent en attente), écrans | `appairage_relais_seul_e2e_test.dart` (3 essais : appairage et synchronisation sans réseau local ; mère éteinte puis revenue ; refus nommés) ; `installation_ecrans_test.dart` (lot F) |
| Console | « Poste hors du bâtiment », « Clé hors du bâtiment », « Tourner la clé », « Changer de relais », « À réappairer », colonne « Chemin » | `mra_ecrans_test.dart` (ADR-0010) ; `source_sync_test.dart` (libellé du chemin) |
| I panneau | `App\Relais\Synchro\Boites`, table `relais_echecs_depot`, coupure `relais_codes.coupe_le` (`code_coupe`) | `PanneauFileulsRelaisTest.php` (6 essais) ; mutation (compteur retiré) rougit |
| K sécurité | `App\Relais\Totp`, `ExigerDoubleAuthentification` (persistant pour Livewire), `DoubleAuthController`, page Livewire, `relais:totp-reinitialiser`, `config/livewire.php` (`csp_safe`) | `DoubleAuthentificationTest.php` (7 essais, vecteurs RFC 6238) |

Non-régression : `apps/web` entier (`php artisan test`, `APP_KEY` fournie : vert) ; domaine (`parametres_test`, `parametres_service_test`, `roles_en_dur_global_test`) ; poste ciblé (`mra_ecrans_test`, `installation_ecrans_test`, `source_sync_test`, `synchro_barre_test`).

## 3. Ce qui reste

- Lot E : le protocole des postes par le relais n'est **pas porté en Node** ; le scénario lance toujours la mère et les postes Dart (`packages/sync_dart/construire.sh mere fileul`) et ne compte rien sans eux ; le déplacement du relais reste éprouvé en Dart (« DÉPLACEMENT DU RELAIS ») et non dans le banc ; `banc:dart`, `banc:cible` non relancés.
- Scans (blocs de fichiers) et baux de stock par le relais : non faits (réseau local seul ; refus nommé `mere_injoignable`).
- Téléphones : l'état « À réappairer » est dit à la console ; le téléphone, lui, rencontre un refus du nouveau relais (`jeton_invalide`) et se réappaire par son flux existant (nouveau code) : pas de message dédié sur le téléphone.
- QR de la clé TOTP : non dessiné (aucune bibliothèque, aucun service externe) ; la clé se saisit à la main.
- `'unsafe-inline'` reste dans la CSP des scripts (blocs en ligne de « Consultation » et de la page de satisfaction).
- Alerte de silence par poste fileul dans `relais:surveiller` et mesure du quota (lot G).

## 4. Ce qui n'est pas vérifié

CSP et double authentification dans un **vrai navigateur** (tests PHP seulement : la version CSP de Livewire est servie et les expressions des vues sont simples, mais aucune page n'a été ouverte) ; hébergement cPanel réel ; PostgreSQL ; plusieurs machines physiques ; suite complète du poste ; `banc:cible`.
