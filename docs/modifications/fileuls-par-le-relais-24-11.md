# Les postes fileuls par le relais (24/11/2026)

Décision de la Direction du 24/11/2026 (`docs/prd/DECISIONS-2026-11-21.md`, « Décisions du 24/11/2026 (appairage : utilisateur attribué, relais, vecteurs RH) ») : « les postes fileuls PASSENT PAR LE RELAIS ». Précisions du même jour : relais de production `https://sighcbg.digitonpro.com` (provisoire, saisi à l'activation de la mère, jamais écrit dans le code) ; tâches planifiées cPanel ; déplacement du relais par réappairage (pas de migration assistée) ; panneau du relais étendu aux postes ; consignes de sécurité de production.

Décision d'architecture : `docs/architecture/adr/ADR-0010-fileuls-par-le-relais.md`. Plan : `docs/plans/PLAN-fileuls-par-le-relais.md`.

## 1. Ce qui change pour la clinique

> **Mis à jour le 24/11/2026 (ADR-0010 acceptée)** : le chemin PAR DÉFAUT est devenu `les_deux` (réseau local d'abord, relais en secours) ; le port 9000 du PC central reste ouvert. Suite : `docs/modifications/relais-suite-lots-24-11.md`.

- Un poste fileul se synchronise **par le relais** (défaut) : il dépose ses saisies chiffrées au relais et y relève ce que la mère publie pour lui. Le relais ne voit que du chiffré, des rangs et des tailles ; chaque poste a sa **clé d'appareil**, que le relais ne connaît pas.
- Le chemin se règle pour toute la clinique : paramètre daté **`sync.cheminFileul`** (`relais` par défaut, `local`, `les_deux`), famille « mere ». Deux réglages bornent le volume : `sync.fenetreRelaisFileul` (20 enveloppes d'avance) et `sync.trancheRelaisFileul` (300 opérations par tranche). Valeurs proposées, à valider.
- **Repli** : un poste sans lettres de créance du relais (mère sans relais, ou relais injoignable à l'appairage) reste sur le réseau local ; il redemande ses lettres chaque minute quand il joint la mère.
- Pare-feu : le port 9000 de la mère n'est plus nécessaire **une fois le poste appairé** en chemin `relais` ; il le reste pour l'appairage (écran « Rejoindre une clinique »), pour `local`/`les_deux` et pour les scans.
- **Changer de relais** : `POST /admin/relais/changer` à la mère (adresse et secret du nouveau relais) ; le nouveau relais est éprouvé d'abord ; les appareils sont marqués « À réappairer » ; un poste qui joint la mère se relie seul (nouveau code, nouvelle clé), en gardant toutes ses données et en redéposant ce qui n'était pas accusé.

## 2. Ce qui est implémenté et prouvé

| Lot | Contenu | Preuve |
|---|---|---|
| A transport | `/sync/relais` (lettres de créance), clés par appareil, `abonner`/`pull`/`recu`/`plage`/`ack_resync`, tranches compressées de `Mere.tirerPour` (même filtrage que `/sync/pull`), fenêtre, accusés | `packages/sync_dart/test/fileul_relais_e2e_test.dart` « TRANSPORT » : vraie mère, relais Laravel `php -S`, réseau local coupé, 651 opérations en plusieurs tranches, opacité mesurée sur le contenu décodé, saisie acceptée, plage |
| B deux chemins | `les_deux` : local d'abord, relais sinon | « LES DEUX CHEMINS » : une saisie déposée par les deux chemins, une seule ligne `operations` |
| C révocation, rotation | `/admin/appareil/tourner-cle`, révocation à la mère et au relais | « ROTATION … RÉVOCATION » |
| FILEUL-RELAIS | deux fileuls, relais lent (150 ms par requête), relais coupé puis revenu, mère arrêtée puis relancée | zéro perte, zéro doublon, convergence |
| D relais | taille maximale, quota par boîte, `/mere/accuse`, `relais:nettoyer` planifié, `plancher_n` | `apps/web/tests/Feature/RelaisFileulTest.php` (6 essais) |
| H déplacement | « Changer de relais », état « À réappairer » (mère et poste), relink automatique | « DÉPLACEMENT DU RELAIS » : deux relais `php -S`, ancien relais laissé en ligne, mauvais secret refusé sans effet, saisie faite pendant la bascule acceptée une fois, journal republié, adresse gardée au redémarrage |
| I panneau (début) | page Appareils : poste fileul, rang relevé, rang accusé, octets en attente, révocation d'urgence | `RelaisFileulTest` (panneau) |
| K sécurité | adresses du panneau, HTTPS et HSTS, en-têtes, limitation journalisée, journal d'accès, liste de contrôle | `apps/web/tests/Feature/RelaisSecuriteProductionTest.php` (8 essais) |

Non-régression : `packages/sync_dart` entier (268 essais, un essai `export_portable_test` instable en parallèle, vert seul) ; `apps/web` entier (`php artisan test`, `APP_KEY` fournie) ; poste : `bout_en_bout_test`, `configuration_sync_test`, `base_portable_poste_test` ; cliquets `controle-identite` (0), `inventaire-en-dur` (plafonds inchangés), `roles_en_dur_global_test`.

Le test e2e existant « APPAIRAGE ATTRIBUÉ » (`appairage_e2e_relais_test.dart`) éprouve le chemin local : il passe maintenant `chemin: 'local'`.

## 3. Ce qui reste (détail dans le plan)

- Lot E : scénario `FILEUL-RELAIS` dans le banc Node (`packages/sync/banc`) et rejeu sur les trois implémentations.
- Lot F : appairage par le relais seul (poste qui ne joint jamais la mère) : route de la clé d'appairage, `hello` des postes, écrans de la console et de « Rejoindre une clinique ».
- Lot H : bouton « Changer de relais » à la console ; réappairage des téléphones relié à l'état « À réappairer » ; le service hors site relit l'adresse au redémarrage.
- Lot I : pages Boîtes, Synchronisation, Codes, Tableau du panneau étendues aux postes et à la mère.
- Lot K : double authentification TOTP (faisable sans service externe, non livrée) ; CSP sans `'unsafe-eval'`.
- Lot G : alerte de silence par poste fileul, mesure du quota.
- Scans et baux de stock par le relais ; bouton « Tourner la clé » à la console.

## 4. Ce qui n'est pas vérifié

Hébergement cPanel réel (HTTPS, délais, `post_max_size`), PostgreSQL pour la mère et le relais (SQLite seulement), plusieurs machines physiques, suite complète du poste, `banc:cible` (consigne). Conflit de fusion probable avec le lot « utilisateur attribué » sur `Mere.tirerPour` (le corps de `GET /sync/pull` y a été déplacé, sans changement de logique).
