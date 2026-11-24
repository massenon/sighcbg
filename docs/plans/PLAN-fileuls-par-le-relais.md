# PLAN — Les postes fileuls par le relais (ADR-0010)

Source : décision de la Direction du 24/11/2026 (`docs/prd/DECISIONS-2026-11-21.md`) ; `docs/architecture/adr/ADR-0010-fileuls-par-le-relais.md`.
Principe : **réutiliser le canal chiffré des téléphones** (dépôts `vers_mere`, boîte privée `vers_mobile`, rangs contigus par appareil, jeton d'appareil du relais) en le généralisant au poste fileul ; la mère reste l'autorité ; une seule file au poste ; aucun changement de chemin tant que le lot A n'est pas vert de bout en bout (l'ancien chemin reste le repli).

Commandes de vérification communes (Windows : `dart`/`flutter` sont des `.bat`, `TZ=UTC`) :

```bash
cd packages/domaine && dart test test/parametres_test.dart
cd packages/sync_dart && dart test test/fileul_relais_e2e_test.dart   # vraie mère, relais php -S, fileuls réels, relais lent
cd packages/sync_dart && dart test test/appairage_e2e_relais_test.dart test/appairage_crud_mere_test.dart   # non-régression
cd apps/web && php artisan test --filter=Relais
node tools/baguidi/controle-identite.mjs && node tools/baguidi/inventaire-en-dur.mjs --cliquet --famille=A,B,C,D,E,G,H
cd packages/domaine && dart test test/roles_en_dur_global_test.dart
```

## Lot A — Transport par le relais (mère, fileul) — **fait le 24/11/2026**

Étapes vérifiables :
1. Mère : le corps de `GET /sync/pull` devient `Mere.tirerPour(app, depuis, limite)` ; la route l'appelle (un seul filtrage pour les deux chemins : RG-13, utilisateur attribué, rémunération). Vérif. : `appairage_crud_mere_test.dart` vert.
2. Mère : à l'appairage en réseau local d'un fileul, si un relais est configuré, la mère tire une **clé d'appareil** (256 bits) et un **code relais** (usage unique), déclare l'empreinte du code au relais (`/mere/code`) et rend `relais: {adresse, code, cle}` au fileul. Échec du relais : appairage local seul (repli), rien n'est perdu.
3. Mère (`pont.dart`) : clés par appareil (`meta cle_relais:<uuid>`, clé précédente et rang de bascule) pour chiffrer la boîte et déchiffrer les dépôts ; messages `abonner`, `plage`, `ack_resync`, `recu` traités dans `traiterEnveloppe` ; `push` réutilise `Mere.pousser` (rejeu par id).
4. Mère : `diffuserFileuls()` publie aux fileuls abonnés des tranches `pull` (`sync.trancheRelaisFileul` opérations au plus, compressées gzip avant chiffrement ; dimensionnées pour un hébergement mutualisé : taille de requête, durée PHP) depuis `max(curseur relais, dernier tirage local)`, dans une **fenêtre** d'avance au-delà du dernier `recu` (`sync.fenetreRelaisFileul`). L'attribution (`poste`) part avec chaque tranche et seule quand elle change.
5. Fileul (`fileul_relais.dart`, nouveau) : jeton du relais, table `relais_envois` (rang réservé avant le dépôt, redéposé à l'identique), relève de sa boîte (trou ou altération : blocage nommé), application idempotente (`seq > curseur`, réabonnement si trou), accusés (`recu`), `plage` par le relais, époque et resync.
6. Fileul : choix du chemin par `sync.cheminFileul` lu dans ses paramètres confirmés (défaut `relais`) ; repli local sans lettres de créance.
7. Essai e2e : appairage, téléchargement de la configuration **par le relais** (mère injoignable en local), saisie remontée, accusé, plage.

Fichiers : `packages/sync_dart/lib/src/{mere,pont,fileul}.dart`, `packages/sync_dart/lib/src/fileul_relais.dart`, `packages/sync_dart/test/fileul_relais_e2e_test.dart`, `packages/domaine/lib/src/parametres/definitions.dart`, `packages/domaine/lib/src/mere/reprise_poste_regles.dart` (clés).

## Lot B — Le réseau local comme accélérateur — **fait le 24/11/2026**

1. `les_deux` : un tour local d'abord (délai court) ; échec → tour relais dans le même cycle. Le relais est toujours relevé (accusés, plages) même quand le local a réussi.
2. La mère ne publie au relais que ce que le fileul n'a pas déjà tiré en local (`dernier_seq`).
3. Essai : même opération déposée par les deux chemins → une seule application (une ligne `operations`), accusés concordants.

## Lot C — Révocation et rotation — **fait le 24/11/2026 (rotation de la clé d'appareil)**

1. Révocation : la mère ignore les dépôts, ne publie plus ; `/mere/revoquer` au relais ; le fileul reçoit `401 appareil_revoque` et se suspend. Essai e2e.
2. Rotation : `POST /admin/appareil/tourner-cle` (admin) : message `cle` (chiffré sous l'ancienne clé), bascule à un rang annoncé ; la mère accepte les dépôts sous l'ancienne clé jusqu'au premier dépôt sous la nouvelle. Essai e2e.
3. **Reste** : rotation du jeton d'appareil du relais (route `/appareil/renouveler-jeton`, à écrire) ; rotation de la clé de clinique (procédure à part, touche la sauvegarde ADR-0008).

## Lot D — Relais Laravel — **fait le 24/11/2026**

1. Taille maximale d'une enveloppe (`RELAIS_ENVELOPPE_OCTETS_MAX`) : `413 enveloppe_trop_grosse`.
2. Quota par boîte (`RELAIS_QUOTA_BOITE_OCTETS`, octets en attente non accusés) : `413 quota_depasse`, nommé, rien d'écrit.
3. `POST /mere/accuse {appareil, dir, n}` (mère seule, sens `vers_mere` ou `vers_mobile`) : table `relais_accuses`.
4. `relais:nettoyer` (planifiée chaque nuit) : supprime les enveloppes `vers_mere`/`vers_mobile` accusées et plus vieilles que `RELAIS_RETENTION_BOITES_JOURS` ; **jamais** `journal`, `pair`, `copie`. La relève rend `plancher_n` (rang purgé) pour qu'un lecteur ne confonde pas nettoyage et trou.
5. Tests : `tests/Feature/RelaisFileulTest.php` (`--filter=Relais`).

## Lot E — Banc Node `FILEUL-RELAIS` — **reste à faire**

- Porter le protocole dans `packages/sync/banc/mere.js` et `fileul.js` (messages `abonner`, `pull`, `recu`, `plage`, clé par appareil), puis le scénario `FILEUL-RELAIS` dans `run.js` : deux fileuls hors ligne, mère coupée puis revenue, relais coupé puis revenu ; convergence, zéro perte, zéro double application ; mutation (retirer le filtre `seq > curseur` du fileul : le scénario doit rougir) ; rejouer sur les trois implémentations (`banc`, `banc:dart`, `banc:cible`).
- En attendant, le même scénario est éprouvé en Dart contre le **vrai** relais (`fileul_relais_e2e_test.dart`, essai « FILEUL-RELAIS »).

## Lot F — Appairage par le relais seul (sans réseau local) — **moteur fait, console reste**

1. Mère : `POST /admin/code` d'un poste, relais configuré : empreinte du code déclarée au relais + **clé d'appairage** rendue une fois avec le code. `hello` d'un poste traité par la mère (clé d'appairage essayée), `bienvenue` avec une clé d'appareil neuve (rotation immédiate). Essai e2e moteur.
2. **Reste** : console (`apps/poste/lib/modules/mere/mra_affectation.dart`) : afficher la clé d'appairage avec le code (et la mettre dans l'impression) ; écran « Rejoindre une clinique » (`apps/poste/lib/modules/auth/ins_ecrans.dart`) : choix « par le relais » (adresse du relais, code, clé d'appairage) appelant `Fileul` commande `POST /appairer-relais`.

## Lot G — Reste à faire (hors des lots livrés)

- Scans (blocs de fichiers) par le relais : aujourd'hui réseau local seul, refus nommé `mere_injoignable` hors de lui.
- Baux de stock (`/sync/bail`) par le relais (message `bail`).
- Écran « Synchronisation » du fileul : afficher le chemin en vigueur (relais, local) et la profondeur de la boîte.
- Supervision de la mère : retard relais par fileul (rang publié, rang accusé).
- Compaction : instantané de la configuration au lieu du journal complet, si le volume mesuré du premier téléchargement l'exige (`docs/guides/mesurer-le-quota-du-relais.md`).
- Suite complète du poste, `banc:cible`, PostgreSQL pour la mère : non relancés (consigne).

## Risques

| Risque | Parade |
|---|---|
| Double application d'une opération (deux chemins) | id d'opération (`resultats`) à la mère ; `seq > curseur` au fileul ; essai dédié |
| Trou dans la boîte (enveloppe perdue, nettoyage) | rangs contigus, blocage nommé ; `plancher_n` rendu par la relève |
| Relais plein (fileul éteint longtemps) | fenêtre d'avance, quota nommé, nettoyage planifié |
| Fuite d'une clé d'appareil | n'ouvre que la boîte de cet appareil ; révocation + rotation |
| Lenteur d'un hébergement mutualisé | délai `relais.delaiReponseMs` réglable ; essai avec relais lent (mandataire qui retarde) |
| Conflit de fusion avec le lot « utilisateur attribué » | `tirerPour` est la seule fonction de tirage : le filtrage des comptes s'y place une fois pour les deux chemins |
