# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Projet

SIGH-CBG : logiciel de gestion hospitalière de la Clinique Baguidi « L'As du Cœur » (Parakou, Bénin). C'est une **réplique de SIGH-CNT** (autre clinique) : même architecture, changement d'identité et de périmètre. Le dépôt `massenon/sighcbg` est **public**.

Le code est sur la branche `claude/eager-archimedes-e8whyx` (arbre de la livraison v33, un seul commit sans l'historique de `baguidi-lot1`, qui reste local car il contient des données de l'autre clinique). Livraisons figées : branches `livraison/baguidi-v19` à `-v33`. Les sources Baguidi (logo, charte, maquette) sont sur `baguidi-sources`.

## Où lire

- `docs/baguidi/REPRISE.md` : pièges et outils. Ses sections 2 et 3 sont **périmées** (état du 09/11/2026).
- `docs/architecture/ECARTS-MAQUETTE.md` et `docs/manuels/` : état réel. `docs/guides/LANCER-EN-LOCAL.md` : commandes de référence.
- `docs/prd/PRD-replique-baguidi.md` (spécification) et `docs/prd/DECISIONS-2026-11-09.md` (décisions D1 à D8 de la Direction, **elles font foi** en cas de conflit).
- `docs/architecture/adr/` (ADR-0001 à 0009) et `docs/architecture/ARCHITECTURE-CIBLE.md`.
- `.claude/skills/` : skills locaux (`sigh-maitre` à charger avant toute tâche sur `apps/` ou `packages/`, puis `sigh-flutter`, `sigh-laravel`, `sigh-sync`).

## Architecture

Monorepo, toutes les règles métier en **Dart**, relais en PHP sans règle métier :

- `packages/domaine` : règles de gestion en Dart pur, partagées par le poste, le mobile et la mère. Les règles chiffrées sont testées par des vecteurs JSON (`test/vecteurs/*.json`).
- `apps/poste` : Flutter desktop (Windows, Linux), un seul code, deux modes (`--dart-define=SIGH_MODE=fileul|mere`). Le fileul est un poste autonome hors ligne (SQLite chiffré) ; la mère est le service (serveur local, PostgreSQL, moteur de synchronisation, pont vers le relais) plus la console. `lib/modules`, `lib/sync`, `lib/mere`, `lib/impression`, `lib/core`. Le générateur du jeu de démonstration est dans `apps/poste/tool/`.
- `apps/mobile` : Flutter Android, passe par le relais ; ne suit pas encore les fermetures de modules.
- `apps/web` : **relais** Laravel 12 + Livewire, opaque : il stocke du chiffré et des agrégats non nominatifs (ADR-0005, 0007), envoie les SMS (ADR-0009), n'a aucune règle métier. Déployable sur cPanel sans SSH (`docs/guides/DEPLOIEMENT-CPANEL.md`).
- `packages/sync` : banc de synchronisation de référence en Node (mère, fileul, mobile, relais simulés ou réels) ; `packages/sync_dart` : moteur Dart du protocole ; `packages/rbac` : matrice de droits ; `packages/referentiels` : navigation et référentiels ; `packages/schema` : SQL PostgreSQL.
- `tools/baguidi` : scripts d'identité, pseudonymisation, inventaire des valeurs en dur, jetons du relais.
- `presentation/`, `docs/rendu/` : captures et rendus ; `docs/manuels/` : manuels PDF engendrés.

Principes à connaître avant de modifier :

1. **Une source, jamais deux.** Les droits (`packages/rbac/data/rbac.json`), la navigation (`packages/referentiels/data/manifeste.json`), les jetons de design (`docs/design/design-tokens.json`, `apps/web/public/css/jetons.css` via `tools/baguidi/engendrer-jetons-relais.mjs`) sont **engendrés** : on régénère, on n'édite pas à la main. Le dossier `prototype_html/` (maquette qui les engendrait) n'est pas dans ce dépôt : les scripts `prototype:*` du `package.json` racine ne fonctionnent pas ici.
2. **Un refus se nomme** (`code`, `motif`, `geste`) ; une commande interdite est absente, pas grisée. RG-01 à RG-14 (RG-03 stock jamais négatif, RG-10 écriture équilibrée, RG-13 cloisonnement, RG-14 aucune suppression physique : « supprimer » = archiver ; seule exception, la « suppression définitive » d'une fiche archivée par l'administrateur, décision du 29/11/2026 : pierre tombale qui voyage par la synchronisation, voir `docs/prd/DECISIONS-2026-11-21.md`).
3. **Fermeture de module réversible** (`modulesActifs`) : on ne supprime jamais le code d'un module fermé. On ne renomme pas un identifiant technique (`sigh_poste`, M1 à M14, rôles, collections).
4. **Paramétrable = en base avec un défaut**, versionné par date, synchronisé du poste vers le relais (chiffré) ; aucune constante métier lue dans le code (graine seulement). Des cliquets (`inventaire-en-dur`, `roles_en_dur_global_test`) échouent si une valeur de clinique réapparaît en dur.
5. Une valeur sans source officielle est marquée « à valider » / « provisoire » et dite à l'écran ; ne rien inventer (tarifs, numéros d'urgence, bornes, taux).
6. AIB (décision du 01/12/2026, `docs/prd/DECISIONS-2026-11-21.md`) : jamais pour un patient (ni AIB ni IFU) ; seulement au paiement des salaires (taux général `aib.tauxSalaires`, modifiable par bulletin), des prestations de service externes (`aib.tauxPrestations`, modifiable par retenue) et au règlement des parts assurées (`aib.tauxAssurances`, proposé à chaque facture : la clinique l'ajoute, ou l'assureur la retient — écrit alors en AIB subi). Taux saisis, décimaux, sans barème ni semence ni validation ; D1 et D8 supprimées ; IFU de l'agent facultatif.

## Commandes

Prérequis : Flutter (le doc cite 3.47.9), Node ≥ 22, PHP ≥ 8.2 + Composer, PostgreSQL 15+ pour le relais réel. Vérification avant de lancer (`docs/guides/LANCER-EN-LOCAL.md` §2) :

```bash
cd packages/domaine && dart pub get && dart test
cd packages/sync_dart && dart pub get && dart test
cd packages/rbac && node --test
node tools/baguidi/controle-identite.mjs                 # doit dire 0
node tools/baguidi/inventaire-en-dur.mjs --cliquet --famille=A,B,C,D,E,G,H
node --test apps/web/tests/js/panneau-jetons.test.mjs
node tools/baguidi/engendrer-jetons-relais.mjs --verifier
```

Un seul test : `dart test test/<fichier>_test.dart` (domaine), `flutter test test/<chemin>_test.dart` (poste, mobile), `php artisan test --filter=<Nom>` (relais, dans `apps/web`, SQLite en mémoire), `node --no-warnings --test banc/<fichier>.test.js` (dans `packages/sync`).

Suites complètes : `cd apps/poste && flutter test` (~20-25 min, seule sur la machine, une fois par fusion) ; `cd apps/mobile && flutter test` ; `cd apps/web && php artisan test` ; banc depuis la racine : `npm run banc:sync`, `banc:dart`, `banc:cible` (relais Laravel + moteurs Dart), `banc:pg`. Relancer le banc après toute pseudonymisation ou tout remplacement global. Lint : `flutter analyze` (poste, mobile), Pint (relais).

Lancer : `cd apps/poste && flutter run -d windows --dart-define=SIGH_MODE=fileul` (ou `mere`). Le relais : `cd apps/web && composer install && cp .env.example .env && php artisan key:generate && php artisan migrate && php artisan serve`. Le jeu livré (`apps/poste/assets/donnees/jeu`) se régénère par `flutter test tool/generer_jeu_baguidi.dart` (déterministe à l'octet) ; les tests de parité lisent `apps/poste/test/fixtures/jeu_reference`.

Production : `apps/poste/build_windows.bat` exige `SIGH_ADMIN` (≥ 16 caractères, jamais `admin-local`) et Inno Setup 6 ; un build release de la mère refuse de démarrer sans (`SECRET_ADMIN_FAIBLE`). Le build Android release exige la clé de signature (`docs/guides/SIGNATURE-ANDROID.md`). Ne jamais committer `.env`, `vendor/`, `node_modules/`, `*.sqlite`, secrets.

## Garde-fous de confidentialité

- Le dépôt étant public : le contrôle d'identité (`controle-identite.mjs`) doit dire 0 avant tout commit ; aucun nom, donnée ou tarif de l'autre clinique (on écrit « la clinique d'origine »). L'ancien commit `5525d1fa` porte encore 17 mentions dans son historique ; le réécrire demande un envoi forcé, **à ne faire qu'avec l'accord de la Direction**.
- Les noms réels des agents de Baguidi ne passent jamais par la pseudonymisation ; les données du jeu sont fictives (numéros non composables). Livraison finale : un seul commit sans historique, après accord explicite (D6).
- Agents parallèles : worktrees créés à la main (`git worktree add .claude/worktrees/<nom> -b <nom>`), `model: sonnet` imposé.

## Conventions

Documentation et commits en français (`docs: …`). Les décisions de la Direction se consignent dans `docs/prd/` en tableau daté ; une question tranchée se barre dans le PRD, elle ne se réécrit pas.
