# Pont de la mère vers le relais : correctif (essai piloté du 24/11/2026, `tr-t62`)

Constat (section « Constats de l'essai piloté du 24/11/2026 (soir) » de `docs/prd/DECISIONS-2026-11-21.md`) : installateur release neuf, mère activée par l'assistant avec un relais local (`http://127.0.0.1:8000`, `php -S`). L'activation `POST /mere/activer` arrive au relais, puis plus aucune requête de la mère ; « Générer le code » d'un téléphone laisse une ligne « Code annulé », motif « relais injoignable : code jamais émis », sans code montré.

## Cause racine

L'adresse et le secret du relais saisis dans « Activer la mère » n'allaient qu'au **client d'activation** (`RelaisMereHttp`, `apps/poste/lib/mere/activation.dart`). Le service de la mère (`ServiceMereLocal`) démarrait avec la `ConfigMere` de `main.dart`, qui ne porte **aucun relais** (`relais: ''` par défaut). Conséquences :

- `Pont.actif` faux : `Pont.demarrer()` sort tout de suite, aucun tour (relève, battement, clé de la demande d'accès, silences) ;
- `Pont.declarerCode` appelle `Uri.parse('/mere/code')` sans hôte : exception, rattrapée par `Mere.codeMobile` qui annule le code « relais injoignable ».

Ce n'est pas une régression de la file sérialisée `rel()` (`tr-t48`, `tr-t50`) ni du verrou réentrant (`tr-t60`) : aucun interblocage, aucune adresse `https://http://`. Le défaut existait depuis que l'activation passe par le poste. Les essais existants passaient parce qu'ils construisent la mère avec `ConfigMere(relais: …)` directement, sans passer par l'activation. Les appels `/mere/appareils` vus lors d'un essai plus ancien ne s'expliquent pas par le code actuel ; non vérifié (installation ou relais configurés autrement).

## Correctif

- `Mere.creer(cfg, relaisActive:, secretActive:)` (`packages/sync_dart/lib/src/mere.dart`) : l'adresse (normalisée) et le secret sont posés dans la base de la mère (`relais_adresse`, `relais_secret`, comme « Changer de relais ») et relus aux démarrages suivants.
- `ServiceMere.demarrer({relais, secretRelais})` ; `ActivationMere.activer` lui passe l'adresse et le secret **acceptés** par le relais.
- Une installation déjà activée sans ce correctif : « Changer de relais » (écran Relais) avec la même adresse et le secret pose les deux valeurs ; ou désactiver puis réactiver la mère.

## Refus nommé à l'émission d'un code de téléphone

- Mère sans relais : `409 relais_non_configure` + geste, **aucune ligne créée** (plus de « Code annulé » fantôme).
- Déclaration refusée ou relais injoignable : la ligne reste annulée (RG-14), avec un motif qui nomme le refus et le geste (`relais_injoignable : code jamais émis. Vérifier…`).
- Console (`mra_supervision.dart`) : le refus s'affiche dans une fenêtre qui reste ouverte (`afficherRefusEmissionCode` : motif, geste, code du refus), puis le tableau est relu.

## Remplacement de la mère (reprise après réinstallation)

- Relais (`RelaisController::activerMere`) : le refus `mere_deja_active` porte `etiquette_actuelle`, `silencieuse` et `geste` ; `remplacer: true` exige `confirmation` = nom de l'ancienne mère (casse et espaces ignorés), sinon `422 confirmation_remplacement_invalide` ; `mere_vivante` et la confirmation fausse sont inscrits à `relais_audit` (`mere_remplacement_refuse`) ; le remplacement (`mere_remplacee`) remet le battement à l'instant (la nouvelle mère ne passe pas pour silencieuse).
- Poste : « Remplacer la mère » n'est offert (assistant « Activer la mère » et écran « Ce poste ») que si le relais dit l'ancienne mère silencieuse ; confirmation renforcée `confirmerRemplacementMere` (recopier le nom) ; refus `confirmation_remplacement_requise` sans appel au relais si le nom manque.

## Preuves

- `apps/poste/test/mere_activee_a_chaud_relais_e2e_test.dart` (vrai relais `php -S`, base SQLite jetable, `ActivationMere` + `ServiceMereLocal` comme `main.dart`) : après l'activation à chaud, le relais reçoit `/mere/battement`, `/mere/appareils`, `/mere/acces/cle` (`tr-t50`), `/mere/silences` (`tr-t48`), `/mere/code` ; le téléphone s'appaire et figure au tableau ; l'adresse survit au redémarrage ; mère sans relais : `relais_non_configure`, aucune ligne ; remplacement : `mere_vivante` tant que l'ancienne bat, puis remplacement avec le nom, audit lu dans la base du relais. **Mutation de preuve** : `service.demarrer()` sans l'adresse (le code d'avant) : l'essai échoue (`adresseRelais` vide).
- PHP : `MereUniqueTest` (7 tests). Écrans : `reglages_poste_test`, `installation_ecrans_test`, `mra_ecrans_test`, `activation_test`.
- Non régression, un fichier à la fois : `appairage_e2e_relais_test`, `demande_acces_relais_e2e_test`, `silence_par_poste_e2e_test`, `fileul_relais_e2e_test`, `console_mere_reelle_test` ; cliquets `controle-identite` (0), `inventaire-en-dur`, `roles_en_dur_global_test`, `gestes_reserves_test`, `messages_supprimes_test`, `rg_non_affiche_test`.

## Non vérifié

Application installée (release Windows) rejouée après correctif ; base SQLCipher de la mère de l'essai non lue (chiffrée) ; manuels PDF non régénérés (sources seules) ; suite complète du poste non lancée.
