# PLAN — Les postes fileuls par le relais (ADR-0010)

Source : décision de la Direction du 24/11/2026 (`docs/prd/DECISIONS-2026-11-21.md`) et ses précisions du même jour (relais de production `https://sighcbg.digitonpro.com`, provisoire, saisi à l'activation de la mère ; tâches planifiées cPanel ; déplacement du relais par réappairage ; panneau du relais) ; `docs/architecture/adr/ADR-0010-fileuls-par-le-relais.md`.
**Décision de la Direction du 24/11/2026 (ADR-0010 acceptée)** : la clinique a un réseau local autour d'un PC central (la mère) ; le chemin PAR DÉFAUT des fileuls est `les_deux` : **le réseau local d'abord, le relais en secours**, retour au local sans intervention, une seule file idempotente ; le chemin utilisé s'affiche (poste et mère) ; le relais reste le chemin des téléphones et de la copie hors site. FAIT (`docs/modifications/relais-suite-lots-24-11.md`).

Principe : **réutiliser le canal chiffré des téléphones** (dépôts `vers_mere`, boîte privée `vers_mobile`, rangs contigus par appareil, jeton d'appareil du relais) en le généralisant au poste fileul ; la mère reste l'autorité ; une seule file au poste ; l'ancien chemin reste le repli.

Commandes de vérification (Windows : `dart`/`flutter` sont des `.bat`, `TZ=UTC` ; `apps/web/vendor` copié du dépôt principal pour l'essai, jamais commité ; `APP_KEY` à fournir si `apps/web/.env` manque) :

```bash
cd packages/domaine && dart test test/parametres_test.dart test/parametres_service_test.dart
cd packages/sync_dart && dart test test/fileul_relais_e2e_test.dart          # 5 essais, vraie mère, relais php -S (deux pour le déplacement), relais lent
cd packages/sync_dart && dart test                                          # non-régression du paquet
cd apps/web && APP_KEY=base64:... php artisan test --filter="Relais|Panneau"
node tools/baguidi/controle-identite.mjs && node tools/baguidi/inventaire-en-dur.mjs --cliquet --famille=A,B,C,D,E,G,H
cd packages/domaine && dart test test/roles_en_dur_global_test.dart
```

## Lot A — Transport par le relais (mère, fileul) — FAIT

1. Mère : le corps de `GET /sync/pull` devient `Mere.tirerPour(app, depuis, limite)` ; la route et le relais l'appellent (un seul filtrage : RG-13, utilisateur attribué, rémunération).
2. Mère : `POST /sync/relais` (jeton de la mère, hors verrou) : clé d'appareil (256 bits) + code relais à usage unique dont l'empreinte est déclarée au relais ; rend `{adresse, code, cle}`. Le fileul l'appelle juste après l'appairage, puis chaque minute tant qu'il n'est pas relié (postes appairés avant ce lot).
3. Mère (`pont.dart`) : clés par appareil (`cle_relais`, `cle_relais_prec`, `cle_bascule_n`) ; messages `abonner`, `plage`, `ack_resync`, `recu` ; `push` par `Mere.pousser` (rejeu par id).
4. Mère : `diffuserFileuls()` : tranches `pull` compressées (gzip avant chiffrement) de `sync.trancheRelaisFileul` opérations, depuis `max(curseur relais, dernier tirage local)`, dans la fenêtre `sync.fenetreRelaisFileul` au-delà du dernier `recu`.
5. Fileul (`fileul_relais.dart`) : jeton, `relais_envois` (rang réservé avant dépôt), `relais_ops`, relève (trou ou altération : refus nommé), application idempotente (`seq > curseur`, abonnement numéroté, réabonnement sur trou), époque, resync, plage.
6. Chemin par `sync.cheminFileul` (défaut `relais`), surcharge de lancement `ConfigFileul.chemin` ; repli local sans lettres de créance.
7. Preuve : `fileul_relais_e2e_test.dart` « TRANSPORT » : 651 opérations téléchargées en plusieurs tranches, réseau local coupé ; opacité mesurée sur le contenu décodé ; saisie acceptée ; plage par le relais.

## Lot B — Le réseau local comme accélérateur — FAIT

`les_deux` : tour local d'abord, relais sinon, relais toujours relevé. Preuve : essai « LES DEUX CHEMINS » (une même saisie déposée par les deux chemins : une seule ligne `operations`).

## Lot C — Révocation et rotation — FAIT (clé d'appareil, bouton de la console)

`POST /admin/appareil/tourner-cle` ; révocation coupée à la mère et au relais (le poste se suspend). Preuve : essai « ROTATION … RÉVOCATION ». FAIT (24/11/2026) : bouton « Tourner la clé » à la console (`mra_supervision.dart`, geste `gerer_appairage`, journal et cloche). **Reste** : rotation du jeton d'appareil du relais ; rotation de la clé de clinique (procédure à part, ADR-0008).

## Lot D — Relais Laravel — FAIT

Taille maximale (`RELAIS_ENVELOPPE_OCTETS_MAX`, `413 enveloppe_trop_grosse`), quota par boîte (`RELAIS_QUOTA_BOITE_OCTETS`, `413 quota_depasse`), `POST /mere/accuse` (schéma fermé), table `relais_accuses`, `relais:nettoyer` planifié (rétention `RELAIS_RETENTION_BOITES_JOURS`, jamais `journal`/`pair`/`copie`), `plancher_n` rendu par la relève et lu par la mère. Preuve : `tests/Feature/RelaisFileulTest.php` (6 essais).

## Lot E — Banc `FILEUL-RELAIS` — FAIT en partie

FAIT : scénario `FILEUL-RELAIS` (`packages/sync/banc/scenarios-fileul-relais.js`) : deux fileuls au chemin par défaut `les_deux`, réseau local coupé (relais), mère coupée puis revenue, relais coupé puis revenu, retour au local ; aucune perte, aucun doublon, convergence ; il lance TOUJOURS la mère et les postes Dart (exécutables de `construire.sh`) avec le relais du banc (Node : `/mere/accuse` et `plancher_n` ajoutés) ou Laravel ; sans exécutables il le dit et ne compte rien. **Reste** : porter le protocole des postes en Node (`mere.js`, `fileul.js`) pour un banc entièrement Node, déplacement du relais dans le banc, rejeu `banc:dart` / `banc:cible`.

Plan d'origine : porter le protocole dans `packages/sync/banc/mere.js` et `fileul.js` (messages `abonner`, `pull`, `recu`, `plage`, clé par appareil), scénario `FILEUL-RELAIS` dans `run.js` (deux fileuls hors ligne, mère coupée puis revenue, relais coupé puis revenu), mutation qui doit rougir, rejeu sur `banc`, `banc:dart`, `banc:cible`. En attendant, le scénario est éprouvé en Dart contre le **vrai** relais (essai « FILEUL-RELAIS » : relais lent de 150 ms par requête, deux fileuls, zéro perte, zéro doublon, convergence).

## Lot F — Appairage par le relais seul (poste hors du bâtiment) — FAIT

1. Mère : route hors verrou `POST /admin/code-relais {ref}` : empreinte du code d'un poste déclarée au relais + **clé d'appairage** (`meta cle_code:<ref>`, déjà lue par `Pont.envEntree`) rendue une fois ; `hello` d'un poste dans `Pont.traiterEnveloppe` (aujourd'hui réservé au rôle `mobile`) : appareil créé, `bienvenue` avec clé d'appareil neuve (bascule au rang de la bienvenue).
2. Fileul : commande `POST /appairer-relais {adresse, code, cle}`.
3. Console : afficher la clé d'appairage avec le code et dans l'impression (`mra_affectation.dart`) ; écran « Rejoindre une clinique » : choix « par le relais » (`ins_ecrans.dart`).
4. Essai e2e : un poste qui ne joint jamais la mère en réseau local.

FAIT (24/11/2026) : 1 (`codeRelaisPoste`, `Pont.helloPoste` : validation à la relève, bienvenue chiffrée par la clé d'appairage avec clé neuve et jetons, refus publiés nommés), 2 (`POST /appairer-relais`, idempotent en attente, 202 `appairage_en_attente`), 3 (« Poste hors du bâtiment » dans la fenêtre du code et « Clé hors du bâtiment » au tableau, copie et impression ; écran « Rejoindre une clinique » : « Réseau de la clinique » ou « Par le relais (Internet) »), 4 (`appairage_relais_seul_e2e_test.dart`, 3 essais).

## Lot G — Tâches planifiées (cron cPanel) — FAIT pour le nettoyage

Une seule ligne de cron (`schedule:run`), commandes dans `routes/console.php`, idempotentes, `withoutOverlapping` pour les longues ; configuration dans `docs/guides/DEPLOIEMENT-CPANEL.md`. Ajouté : `relais:nettoyer --oui` (03:20). Déjà là : `relais:surveiller` (silence de la mère, passage du cron, disque), `relais:sms-envoyer` (relances), `relais:purger`, `relais:exporter`. FAIT (24/11/2026) : alerte de silence **par poste** (fileul, téléphone, mère) dans `relais:surveiller`, délais datés par type, cloche et tableau de la mère (`docs/modifications/relais-limites-corrigees-24-11.md`). **Reste** : mesure du quota consommé (page Hébergement) ; tests `CommandesTest.php`.

## Lot H — Déplacement du relais (« Changer de relais ») — FAIT (procédure de base)

1. Mère : `POST /admin/relais/changer {adresse, secret, uuid, etiquette}` (hors verrou) : nouveau relais éprouvé (battement, activation) ; refus nommé, rien ne change ; sinon adresse et secret en base (`meta relais_adresse`, `relais_secret`, relus au démarrage), réplication repartie de zéro (republication du journal chiffré, même clé de clinique), file de sortie et curseurs de l'ancien relais oubliés, appareils marqués `a_reappairer` (`GET /admin/etat` → `a_reappairer`, `relais_adresse`).
2. Fileul : la mère annonce `relais: {adresse, a_relier}` dans `/sync/pull` ; un poste en chemin `relais` sonde la mère en réseau local (au plus chaque minute, tout de suite si le relais échoue) ; il **oublie** ses lettres de créance de l'ancien relais (jamais ses données), se relie au nouveau (nouveau code, nouvelle clé de session), redépose ce qui n'était pas accusé. État `a_reappairer` au poste (moteur et écran « Synchronisation » : refus nommé `a_reappairer`).
3. Preuve : essai « DÉPLACEMENT DU RELAIS » (deux relais `php -S`, ancien relais laissé en ligne, refus d'un mauvais secret, poste relié seul, saisie faite pendant la bascule acceptée une fois, journal republié, adresse gardée au redémarrage).
4. FAIT (24/11/2026) : bouton « Changer de relais » (« Appareils et appairage », `gerer_appairage`, journal d'appairage et cloche), état « À réappairer » au tableau, message du poste « Ce poste doit être réappairé : demandez un nouveau code », poste hors du bâtiment (lot F). FAIT (24/11/2026) : message dédié sur le **téléphone** (annonce « à réappairer » déposée à l'ancien relais, relais injoignable, mère coupée, clé tournée, révoqué). Ancien reste : message dédié sur le **téléphone** (il rencontre `jeton_invalide` au nouveau relais et se réappaire par son flux existant) ; le service hors site (`HorsSiteMere`) lit l'adresse au démarrage : redémarrer la mère après le changement (dit à l'écran et au guide).
5. La migration assistée (redirection signée) est **écartée** par la Direction (24/11/2026).

## Lot I — Panneau du relais étendu aux postes fileuls et à la mère — FAIT

Audit : Tableau, Appareils, Boîtes, Codes, Synchronisation, Alertes, Journal, Hébergement montrent les **téléphones** (Appareils : « Mobile … », profil et fonction du code ; Boîtes : enveloppes par sens) ; la mère n'y apparaît que par son battement et ses indicateurs.
1. FAIT : page **Appareils** : type « Poste fileul » (étiquette du code), dernière relève, rang relevé, rang accusé par la mère, octets en attente ; révocation d'urgence (`RelaisFileulTest::test_relais_le_panneau_…`).
2. FAIT (24/11/2026, `PanneauFileulsRelaisTest.php`, `App\Relais\Synchro\Boites`, table `relais_echecs_depot`, coupure d'un code `code_coupe`) ; plan d'origine : **Boîtes** : par appareil et par sens, rangs déposé/relevé/accusé, plancher de nettoyage, échecs de dépôt nommés (`quota_depasse`, `enveloppe_trop_grosse`, compteur par jour, sans contenu) ; **Synchronisation** : retard par fileul (rang publié − rang accusé), état de la mère (dernier battement, rangs du journal) ; **Codes** : codes de poste et de mobile (état, dates ; jamais l'utilisateur ni le rôle : décision du 24/11/2026, la création reste à la mère) ; **Tableau** : nombre de postes reliés, en retard, à réappairer (compteurs). Tests PHP : un par page (présence des colonnes, absence de contenu, opacité : aucune clé `utilisateur`/`role` en base du relais).

## Lot K — Sécurité du relais en production (consignes du 24/11/2026) — FAIT

FAIT (`tests/Feature/RelaisSecuriteProductionTest.php`, 8 essais) : (a) `RestreindreAdressesPanneau` (`RELAIS_PANNEAU_ADRESSES`, IP et CIDR, panneau et canal Livewire, refus journalisé, routes des appareils exclues) ; (b) `EntetesSecurite` : HTTPS obligatoire (redirection des pages, `https_requis` pour l'API), HSTS, cookies `Secure`/`HttpOnly`/`SameSite=strict` (`production.env.exemple`) ; (c) `X-Frame-Options`, `X-Content-Type-Options`, `Referrer-Policy`, CSP réglable ; (d) limiteurs `panneau-connexion`, `relais-appairage`, `relais-appareil` (mère exceptée), blocage journalisé ; (f) journal d'accès du panneau ; (g)(h) liste de contrôle et procédure de secours dans `docs/guides/DEPLOIEMENT-CPANEL.md`.
FAIT (24/11/2026, `DoubleAuthentificationTest.php`) : (e) TOTP RFC 6238 en PHP pur (secret chiffré, dix codes de secours par empreinte, pas jamais rejoué, obligation `RELAIS_TOTP_OBLIGATOIRE`, secours par fichier `relais:totp-reinitialiser --fichier` planifié, tout journalisé ; aucun QR dessiné : clé de configuration) ; CSP sans `'unsafe-eval'` (Livewire `csp_safe`, expressions de « Consultation » ramenées à des méthodes ; `'unsafe-inline'` reste pour deux blocs de script en ligne). Non éprouvé dans un vrai navigateur. Plan d'origine : (e) double authentification TOTP du panneau (RFC 6238 en PHP pur, secret chiffré par `APP_KEY`, codes de secours, page d'inscription et de saisie, tests) ; CSP sans `'unsafe-eval'` (version CSP d'Alpine pour Livewire, à éprouver page par page) ; réglage de la liste d'adresses au panneau (aujourd'hui `.env` seul, plus sûr : un panneau qui se verrouille lui-même ne se rouvre que par le `.env`).

## Lot J — Reste à faire (hors des lots ci-dessus)

- Scans (blocs de fichiers) par le relais : FAIT (24/11/2026, `docs/modifications/relais-limites-corrigees-24-11.md`, message `fichier`, blocs, reprise).
- Baux de stock (`/sync/bail`) par le relais (message `bail`) : FAIT (24/11/2026).
- Écran « Synchronisation » du fileul : chemin du dernier échange FAIT (« Réseau local », « Relais », « Hors ligne », et colonne « Chemin » à la mère) ; profondeur de la boîte : reste.
- Supervision de la mère : retard relais par fileul.
- Compaction (instantané de la configuration au lieu du journal complet) si le volume mesuré l'exige.
- Suite complète du poste, `banc:cible`, PostgreSQL pour la mère : non relancés (consigne).

## Risques

| Risque | Parade |
|---|---|
| Double application (deux chemins, redépôt après déplacement) | id d'opération (`resultats`) à la mère ; `seq > curseur` au fileul ; essais dédiés |
| Trou dans une boîte (perte, nettoyage) | rangs contigus, refus nommé ; `plancher_n` |
| Relais plein (poste éteint longtemps) | fenêtre d'avance, quota nommé, nettoyage planifié |
| Fuite d'une clé d'appareil | n'ouvre que sa boîte ; révocation ; rotation |
| Hébergement mutualisé lent ou borné | `relais.delaiReponseMs`, `sync.trancheRelaisFileul`, `RELAIS_ENVELOPPE_OCTETS_MAX` ; essai avec relais lent |
| Poste qui dépose dans l'ancien relais après un déplacement | sondage de la mère en réseau local ; reste : poste hors du bâtiment (lot F, nouveau code) |
| Conflit avec le lot « utilisateur attribué » | `tirerPour` est la seule fonction de tirage : le filtrage des comptes s'y place une fois |
