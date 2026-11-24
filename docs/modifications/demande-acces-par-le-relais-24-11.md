# La demande d'accès par le relais (24/11/2026)

Décision de la Direction (`docs/prd/DECISIONS-2026-11-21.md`, « Décisions du 24/11/2026 (routes de la demande d'accès, build avant la suite complète) ») : « FAUT CRÉER CES ROUTES » : routes opaques du relais pour le dépôt, l'interrogation et l'annulation d'une demande d'accès par un poste qui ne joint jamais la mère en réseau local. Suite de `docs/modifications/demande-acces-fileul-24-11.md` (§5, « Chemin par le relais ») et du lot F d'ADR-0010 (appairage par le relais seul).

## 1. Ce qui change

**Relais (Laravel, `apps/web`).** Contrôleur `DemandeAccesController`, routes `routes/relais-acces.php`, table `relais_demandes_acces` (migration `2026_11_26_100000`).

| Route | Qui | Rôle |
|---|---|---|
| `GET /acces/cle` | poste, sans compte | clé PUBLIQUE du canal et empreinte lisible, telles que la mère les a publiées |
| `POST /acces` | poste, sans compte | déposer une enveloppe chiffrée pour la mère (+ jeton de suivi) |
| `POST /acces/etat` | poste, jeton | relevée ou non, dernière réponse chiffrée pour ce poste, échéance |
| `POST /acces/annuler` | poste, jeton | enveloppe `annuler` chiffrée ; jamais relevée : close au relais, la mère n'en saura rien |
| `POST /mere/acces/cle` | mère (`x-mere`) | publier ou rafraîchir clé, empreinte et réglages datés |
| `GET /mere/acces/releve` | mère (`x-mere`) | requêtes non relevées, bornées (50) |
| `POST /mere/acces/reponse` | mère (`x-mere`) | accuser le rang `n`, publier une réponse chiffrée ou un code de refus, clore |

Le relais ne garde que : identifiant de demande et identifiant de poste (opaques), empreinte SHA-256 du **jeton de suivi** (32 octets dérivés par le poste de sa clé privée et de l'identifiant ; ni un mot de passe ni un secret de la clinique), au plus une requête non relevée et une réponse (chiffrées), rangs, tailles, dates, et `finale` (la mère n'attend plus rien de ce poste ; le relais ne sait pas si c'est une approbation ou un refus : risque accepté et dit).

**Protections.** Canal **fermé** tant que la mère n'a rien publié (`canal_acces_ferme`, 503). Schéma **fermé** (exactement `v`, `kid`, `id`, `poste`, `cle_poste`, `iv`, `ct`, `jeton` ; formes contrôlées). Corps borné par `RELAIS_ACCES_CORPS_OCTETS_MAX` (16 Kio d'attente, refusé sans être décodé) ; chiffré borné par la taille publiée par la mère (8 Kio, `accesTailleMaxChiffre`). Les bornes de gestion sont les **réglages datés de la mère** qu'elle publie avec sa clé : validité (`mere.validiteDemandeAccesHeures`), plafond (`mere.demandesAccesMaxEnAttente`, `TROP_DE_DEMANDES` 429), cadence par adresse (`mere.demandesAccesParMinute`, limiteur `relais-acces`, `trop_de_tentatives` 429 journalisé). Une seule demande en attente par poste (`DEMANDE_DEJA_EN_ATTENTE`). Anti-rejeu : même identifiant et même jeton, rien n'est réécrit ; autre jeton, `identifiant_demande_pris` ; annulation rejouée, sans effet ; la mère reste idempotente par identifiant. **Sans énumération** : identifiant inconnu, jeton faux ou absent reçoivent la même réponse 404 `demande_inconnue` ; aucune liste sans le secret de la mère. Expiration : une demande échue ne compte plus, `etat` le dit ; une demande close vit encore une validité (le poste lit la décision) ; `relais:nettoyer` retire les échues au-delà de `RELAIS_RETENTION_BOITES_JOURS`.

**Mère (`packages/sync_dart`).** `DemandesAccesMere.tourRelais` (tour d'une seconde de `Pont.demarrer`) : publie la clé (à chaque changement et chaque minute), relève, traite chaque enveloppe par le même `traiterEnveloppe` que le réseau local (origine `relais`), publie la réponse chiffrée, puis publie les **décisions** prises depuis à la console (colonne `relais_etat`). À l'approbation d'une demande venue par le relais, la mère tire une **clé d'appairage** pour le code interne (`cle_code:<ref>`, comme « code-relais ») et déclare l'empreinte du code au relais ; code et clé ne partent qu'ensemble, chiffrés pour ce poste. `Pont.helloPoste` refuse désormais un code lié à un autre poste (`pour_appareil`, `code_invalide`), comme le réseau local.

**Poste.** « Demander l'accès » propose le chemin, comme l'appairage : **Réseau de la clinique** ou **Par le relais (Internet)** (adresse du relais). `ClientDemandeAcces` suit le chemin choisi (`DemandeAccesLocale.parRelais`) ; l'écran d'attente dit le chemin et si la clinique a relevé la demande ; l'état se rafraîchit par le relais ; à l'approbation, `ServiceDemandeAcces` rattache le poste **par le relais seul** (`rejoindre` avec la clé reçue, ADR-0010), l'attente de la mère n'étant pas un refus. Un refus au dépôt (identifiant pris…) revient après la relève : la demande passe « Refusée » avec le motif. **Mère** : colonne **Provenance** (« Relais (Internet) » ou « Réseau local ») à l'écran « Demandes d'accès ».

## 2. Preuves

- PHP : `apps/web/tests/Feature/DemandeAccesRelaisTest.php` (12 : canal fermé, publication réservée et schéma fermé, dépôt puis relève puis réponse lue par le seul poste, énumération, rejeu, une par poste, plafond, cadence, tailles et schéma, annulation avant et après relève et après clôture, expiration et purge, opacité). **Mutation** : sans le contrôle du jeton dans `demandeDuPoste`, l'essai d'énumération rougit (« Failed asserting that 200 is identical to 404 »).
- Dart de bout en bout : `packages/sync_dart/test/demande_acces_relais_e2e_test.dart` (vraie mère, vrai relais `php -S`, fileul dont l'adresse de mère est injoignable ; deux chemins coupables séparément) : demande avec relais coupé côté poste puis revenu, mère coupée du relais puis revenue (dépôt gardé, rejeu sans effet), provenance, opacité du stockage du relais (ni nom, ni identifiant, ni rôle, ni empreinte, ni jeton), approbation avec rôle modifié, rattachement par le relais seul ; refus avec motif, refus au dépôt rendu après relève, une demande par poste, annulation avant et après relève ; code et clé volés refusés par la mère. Voir §3 pour le résultat et la mutation.
- Poste : `apps/poste/test/demande_acces_ecrans_test.dart` (chemin relais à l'écran, rattachement par le relais avec la clé, attente sans refus ; provenance à la mère).

## 3. Ce qui n'est pas vérifié

Relais PostgreSQL (tests sur SQLite), hébergement cPanel réel (HTTPS, `post_max_size`), PostgreSQL pour la mère (`relais_etat`), poste et mère Windows réels, suite complète du poste et `banc:cible` (consigne), scénario du banc Node. Les PDF des manuels ne sont pas régénérés (source : `docs/manuels/src/admin/ch-poste-mere.html`).
