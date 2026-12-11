# Banc de synchronisation à plusieurs processus

Éprouve **le protocole** de `docs/specs/SPEC-protocole-synchronisation.md` avec une **mère** et des **fileuls** qui sont de vrais processus, chacun sur sa base, reliés par un **commutateur TCP** qui coupe le réseau en cours de route.

```bash
cd packages/sync
npm run banc              # tout (≈ 20 s) — Node ≥ 22.13, aucune dépendance à installer
node --no-warnings banc/run.js R3 R4     # seulement ces scénarios
```

## Ce que le banc fait

| Élément | Rôle |
|---|---|
| `mere.js` | Poste mère de **référence** : appairage, journal d'opérations à `seq` sans trou, quatre familles de fusion, conflits nommés, bail de stock, plages de numéros, époque, réinitialisation encadrée, console d'administration (HTTP) |
| `fileul.js` | Poste fileul de **référence** : base locale, file persistée, curseur, « on reçoit avant d'envoyer », suspension à la révocation, export avant purge d'époque |
| `proxy.js` | Commutateur : `ouvert` · `ferme` (câble arraché) · `perd_reponse` (le lot est traité mais la réponse n'arrive jamais) |
| `relais.js` | Relais en ligne de **référence** (contrat de `apps/web`) : **opaque** — il n'importe ni `crypto.js` ni aucune clé ; stocke des enveloppes (appareil, sens, rang, taille), des indicateurs en clair sans nom, le battement de cœur de la mère ; ne contacte jamais la mère |
| `crypto.js` | Enveloppes AES-256-GCM, clé de clinique ; métadonnées authentifiées (id, appareil, sens, rang) ; **utilisé par la mère et le mobile seulement** |
| `mobile.js` | Mobile de **référence** (profils `soignant` et `reception`) : ne connaît **que** le relais, lot expirant, file persistante à rang contigu, effacement + export à la révocation |
| `run.js` | Orchestrateur : lance, tue (SIGKILL) et relance mère, relais, fileuls et mobiles ; 27 scénarios, ≈ 138 vérifications (≈ 75 s) |

La mère de référence contient désormais le **pont** : réplication chiffrée de son journal vers le relais, relève des enveloppes des mobiles (contiguïté des rangs, authentification), boîtes aux lettres par appareil, lots de tournée, profils de droits des mobiles, détection de doublon possible, restauration depuis le relais, battement de cœur et indicateurs.

## Scénarios (référence : spec §16)

R1 mère arrêtée, deux dossiers · R1b plage épuisée, numéro provisoire · R2 réponse perdue, rejeu sans doublon · R3 dernier lot sans bail · R3b dernier lot avec bail · R4 conflit nommé et décision · R5 champs différents · R7 révocation hors ligne · R8 réinitialisation en production (fenêtre, second profil, sauvegarde, époque, export) · R12 horloge décalée · R14 « renvoyer vers tous » · R18 appairage (usage unique, expiration, renouvellement rejoué) · R19 file persistante après SIGKILL · R20 archivage, pièce émise, journal, référentiel · R21 un dossier qu'on vient de créer ne disparaît pas de l'écran.

**Demande d'import (lot IMP-C) :** IMP1 le fileul écrit chez lui ET dépose une demande vérifiée · la mère rejoue sous le rôle de l'auteur (applique, refus nommé, rôle sans droit, jeu restreint jamais demandé, lignes démesurées) · l'écriture locale est réglée au verdict (archivée, ou « non retenue par la mère ») · fileul falsifié sans effet · relais opaque · téléphone exclu. Les postes y sont joués par `packages/domaine/tool/import_banc.dart` (règle du domaine, matrice de production). `SIGH_MERE=dart SIGH_FILEUL=dart SIGH_MOBILE=dart` : mêmes 30 vérifications.

**Relais chiffré et mobile :** R6 Internet coupé, la mère rattrape seule · R6b battement de cœur et indicateurs sans nom · R10 mobile à domicile (lot, saisie hors ligne, relais, distribution, **aucun contact direct avec la mère**, **aucune fuite hors de la tournée**) · R10b expiration du lot · R10c mobile perdu : révocation, effacement, export · R13 relais opaque (octets décodés + entropie) · R13b enveloppe altérée / retirée · R15 coupure de courant : réception de secours sur mobile, doublon signalé, droits du profil · R23 cloisonnement des boîtes · R25 mobile soignant (lot avec agenda et dossier, note, prescription selon droits, refus nommé de la mère, pièce émise immuable) · R8r mère détruite, restauration depuis le relais (empreinte identique) · R8s restauration après réinitialisation, et mauvaise clé.

**Sauvegarde chiffrée hors site (lot BAK, ADR-0008) :** SAUVHS1 dépôt par blocs, dédoublonnage, rejeu idempotent, deux types indépendants, la clé ne part jamais, le relais ne voit rien, un téléphone est refusé (403) · SAUVHS2 dépôt coupé puis repris (mère tuée, réseau coupé, relais redémarré) · SAUVHS3 limites, quota, rotation (archive, plancher, plafond), purge sans toucher une copie courante · SAUVHS4 restauration complète octet par octet, bloc altéré nommé, mauvaise clé, cible existante, copie purgée · **BAK1** la mère de bout en bout (référence Node ou `SIGH_MERE=dart`, relais de référence ou `SIGH_RELAIS=laravel`) : désactivée par défaut, deux destinations (relais pour le magasin, dossier distant pour les scans), opacité décodée, bloc non chiffré refusé, mère tuée puis reprise, bloc altéré refusé, restauration complète à empreintes identiques, purge au plancher, vecteurs partagés. Fichiers : `sauvegarde-regles.js` (règles pures), `sauvegarde-hs.js` (client), `sauvegarde-dossier.js` (destination dossier), `relais-sauvegarde.js` (relais), `horssite-mere.js` (routes `/admin/horssite/*` de la mère de référence), `vecteurs-sauvegarde.js` (engendre les vecteurs que Dart et PHP rejouent). `node banc/run.js SAUVHS1 SAUVHS2 SAUVHS3 SAUVHS4 BAK1`.

**Satisfaction en ligne (décision du 16/11/2026) :** **SAT1** au contrat du relais (référence ou `SIGH_RELAIS=laravel`) : publication réservée à la mère et signée (HMAC du corps), page publique rendue depuis le modèle publié (une question ajoutée y paraît), réponse neutre UNIQUE pour un jeton inconnu, mal formé, expiré ou révoqué (page, modèle ; au dépôt, un lien révoqué suit la décision AV du 23/11/2026 : accepté le jour même, `lien_revoque` 410 à compter du lendemain), chiffrement dans le navigateur par le script même du relais (`apps/web/public/js/satisfaction.js`, voies Web Crypto X25519 et repli BigInt), opacité (ni commentaire ni jeton en clair, entropie d'un chiffré), relève et déchiffrement par la clé de la clinique seule, enveloppe déplacée vers un autre lien refusée, acquittement qui efface, révocation, débit par adresse (10 dépôts par fenêtre de 10 minutes, décision AV ; sous Laravel, le banc donne au relais un cache en base pour que la limite compte). Fichiers : `relais-satisfaction.js` (relais), `satisfaction-cle.js` (côté mère de référence : paire X25519, déchiffrement ; jamais chargé par le relais). Le moteur Dart de la mère est éprouvé contre ce relais par `packages/sync_dart/test/satisfaction_en_ligne_test.dart`. `node banc/run.js SAT1`.
**Export portable d'un fileul (décision 12, 17/11/2026) :** **BASEPORT1** un fileul coupé du réseau saisit trois dossiers ; son état portable (file non confirmée, plages, étiquette, aucun jeton) est repris sur un poste NEUF (`POSTE_NON_NEUF` sinon) ; un code de REPRISE (`appareil_inconnu` si le poste n'existe pas) fait passer les plages et révoque l'ancien : les trois dossiers arrivent UNE fois, sans doublon (même un second import du même état) ; sans reprise, les mêmes saisies sont refusées en nommant (`numero_hors_plage`). Mère et fileul Node ou Dart. `node banc/run.js BASEPORT1`.

**SMS par le relais (ADR-0009) :** **SMS1** le contrat des routes `/mere/sms`, `/mere/sms/statuts`, `/mere/sms/etat` (relais de référence `relais-sms.js`, ou `SIGH_RELAIS=laravel`) : sans secret 403, signature fausse 401, schéma fermé 422 sans répéter la valeur reçue, dépôt idempotent, envoi par le crochet `POST /banc/sms/tourner` (le cron), numéro et texte EFFACÉS après envoi, cinq tentatives au plus puis échec effacé, plafond du jour (429 `plafond_atteint`), durée de validité (un SMS retenu par le plafond est abandonné le lendemain : statut `expire`, numéro et texte effacés, E5204), journal technique sans numéro ni texte. `node banc/run.js SMS1`.

## Ce que ce banc PROUVE

- l'idempotence du rejeu, l'ordre par la séquence de la mère (jamais par l'horloge), les conflits nommés, l'absence de stock négatif avec et sans bail, l'absence de suppression physique, la réinitialisation qui ne ressuscite rien, la persistance de la file à l'arrêt brutal ;
- que le banc **détecte** les défauts : on a retiré tour à tour l'idempotence, le contrôle de stock, la détection de conflit, la garde de suppression, le contrôle d'époque à l'envoi, le maintien d'un dossier accepté à l'écran, **le chiffrement des enveloppes, le cloisonnement des boîtes du relais, la détection des trous de rang, les droits du profil mobile et la portée du lot** — chaque retrait fait échouer le ou les scénarios concernés.

## Ce que le banc a déjà trouvé (et corrigé)

1. **Un dossier créé disparaissait de l'écran** entre l'accusé de la mère et le tirage suivant (la file l'oubliait avant que le flux ne le rende). Corrigé dans `fileul.js` (`enVol()`), verrouillé par R21.
2. **Le contrôle d'époque à l'envoi n'était testé par rien** : le poste de référence tire avant d'envoyer, donc le tirage le protégeait et masquait l'absence de garde côté mère. Un test d'envoi direct d'une ancienne époque a été ajouté (R8).
3. **Le test d'opacité du relais était trop faible** : une enveloppe « cachée » par un simple base64 passait. Il décode désormais chaque enveloppe, cherche les secrets dans les octets et mesure l'entropie (un chiffrement authentifié ressemble à du hasard).
4. **Le test de portée du mobile ne pouvait pas échouer** : les dossiers « hors tournée » existaient avant l'appairage, donc rien ne descendait de toute façon. Le scénario modifie et crée désormais des dossiers APRÈS l'appairage.
5. Plusieurs courses **dans les tests eux-mêmes** (lire avant convergence) : corrigées en attendant la convergence, jamais en allongeant une pause.

## Ce qu'il NE prouve PAS (à faire avant d'accepter ADR-0005)

| Non couvert | Pourquoi ça compte |
|---|---|
| **Dart / Flutter** | le banc est en Node : il valide la **conception**, pas le code Dart ; le même banc doit ensuite piloter le vrai service Dart (mêmes routes, mêmes scénarios) |
| **PostgreSQL** | la mère de référence utilise SQLite ; la tenue des transactions et des verrous sous PostgreSQL reste à mesurer |
| **SQLCipher, service Windows/Linux, onduleur, coupure de courant réelle** | critères 6 et 7 du banc d'ADR-0003 |
| **Le vrai relais Laravel** | `relais.js` est le contrat ; `apps/web` doit passer **les mêmes scénarios** (R6, R6b, R13, R23 visent le relais) |
| **Gestion de la clé de clinique** | ici la clé est dans la base de la mère et passée en argument : le coffre du système, le séquestre papier et la **rotation** de clé ne sont pas éprouvés |
| **Algorithme et revue de sécurité** | AES-256-GCM via `node:crypto` : une revue indépendante reste à faire (spec Q4) ; aucune protection contre l'analyse du trafic (tailles, rythme) |
| **Restauration d'une mère avec appareils** | après restauration, les appareils doivent se **réappairer** (leurs jetons ne sont pas restaurés) ; les baux de stock sont perdus |
| **Réinitialisation entre deux réplications** | une activité non encore répliquée au moment de la réinitialisation est supprimée localement — sans conséquence ici (elle est de toute façon vidée) |
| **Relais saturé ou lent, grandes tailles** | enveloppes de quelques Ko seulement ; aucune mesure de débit ni de limite d'exécution cPanel |
| **Charge** | 15 postes + mobiles, 20 000 lignes : aucune mesure ici |
| **Dépendance entre opérations** | une opération refusée ne bloque pas encore celles qui en dépendent sur la même fiche (spec §5.6) |
| **Fusion de deux mères / bascule d'autorité** | non écrite |

Un résultat vert ici **ne dit pas** que le produit est prêt : il dit que le protocole décrit tient sur ce qu'on lui a demandé.

## Le même banc, trois implémentations (29–30/10/2026)

Le banc pilote **n'importe quelle combinaison** de processus par variables d'environnement :

| Variable | Valeur | Exécutable lancé |
|---|---|---|
| `SIGH_MERE` / `SIGH_FILEUL` / `SIGH_MOBILE` | `dart` | `packages/sync_dart/build/<x>_bundle/bundle/bin/<x>` (à construire : `packages/sync_dart/construire.sh`) ; sinon le `.js` de référence |
| `SIGH_RELAIS` | `laravel` | le **vrai relais** `apps/web` (serveur intégré de PHP, SQLite jetable, migrations rejouées) ; sinon `relais.js` |

| Passage | Résultat |
|---|---|
| Tout en Node (référence) | 26 scénarios, 127 vérifications |
| Mère + fileuls Dart (scénarios sans relais) | 15 scénarios, 72 vérifications |
| Relais Laravel seul (mère, postes et mobiles Node) | 11 scénarios relais verts après correction de l'ordre autorisation → validation |
| **Tout en Dart + relais Laravel** (`npm run banc:cible`) | **26 scénarios, 127 vérifications, 74 s** |

| **Mère sur PostgreSQL** (`npm run banc:pg`, `SIGH_PG_URL=postgres://utilisateur:motdepasse@hôte:port`) | **26 scénarios, 128 vérifications, 85 s** — une base PostgreSQL jetable par scénario, supprimée à la fin |

Ce que cela prouve en plus : le service Dart de la mère, le client Dart du poste et du mobile (SQLite embarqué, enveloppes AES-256-GCM via `package:cryptography`) et le relais Laravel parlent **le même protocole**, octet pour octet — une enveloppe chiffrée par Dart est lue par Node et réciproquement. Ce que cela ne prouve toujours pas : SQLCipher, le service Windows, la charge (aucun volume), la tenue aux pannes de PostgreSQL lui-même (arrêt brutal en pleine transaction), une revue de sécurité.

## Mode pair (ADR-0006, accepté le 05/11/2026)

`banc/pair.js` est la **règle de fusion entre fileuls** quand la mère est éteinte : l'état est une fonction pure de l'ensemble des opérations (`plier(trier(sans doublon(ops)))`, ordre total `(hlc, appareil, id)`), donc deux appareils qui ont reçu les mêmes opérations convergent, quel que soit l'ordre d'arrivée. Familles : A fiche (fusion par champ, conflit marqué), B journal, C pièce émise (immuable), D stock (sorties dans la PART de l'appareil, jamais négatif), W flux de travail (validation par le rôle habilité). Les droits (RBAC) se vérifient à la réception.

```bash
cd packages/sync && npm run test:pair     # 13 tests : 5040 permutations, doublons, stock, RBAC, flux, relais, scénario « mère éteinte puis de retour »
```

Vérifié par mutation : sans le tri, sans le contrôle de part de stock, sans le contrôle des droits, sans la déduplication, la suite rougit. Non fait : les processus réels (relais HTTP, fileuls qui s'échangent), le port Dart, le branchement au poste.

### Fileuls réels en mode pair (scénarios P1 à P3)

`banc/pair-fileul.js` est un fileul qui n'a pas besoin de la mère : processus réel, base SQLite persistée (opérations, file de publication à rang contigu, curseurs), enveloppes AES-256-GCM, relève des journaux des autres par le relais. Le relais de référence accepte désormais le sens `pair` : un appareil dépose dans SON journal et lit celui des autres appareils appairés (`GET /pair/appareils` pour les découvrir), sans jamais voir un clair.

- **P1** mère éteinte, trois fileuls : la demande du gestionnaire de stock est validée par la DA sur un autre poste et revient au demandeur ; un rôle sans droit est refusé à l'émission ; une sortie hors de la part de stock est écartée partout ; état identique sur les trois ; le relais ne voit aucun clair.
- **P2** un poste hors réseau puis tué (SIGKILL) : sa file persistée repart, rien ne se perd, rien ne se duplique, rangs contigus au relais.
- **P3** deux postes isolés modifient le même champ : le conflit est marqué avec les deux valeurs, la valeur est la même partout, la fiche reste provisoire.

Vérifié par mutation (sans relève, sans droits à l'émission, sans persistance de la file, sans ordre total : le banc rougit). P1 à P3 passent aussi contre le VRAI relais Laravel (`SIGH_RELAIS=laravel`, 21/21). Port Dart de la règle : `packages/domaine/lib/src/sync/pair.dart` (vecteurs engendrés par `banc/vecteurs-pair.js`). Non fait : le retour de la mère (relève des journaux pair, rejeu, attribution du `seq`), le branchement au poste.

### Le retour de la mère en mode pair (scénario P4)

À son retour, la mère de référence (`mere.js`) **relève** les journaux pair des fileuls (le relais l'autorise à les lire, et à déposer dans SON journal pair, appareil « mere », rien d'autre), les rejoue par la même règle de fusion (`pair.js`), attribue à chaque opération un `seq` qui **fait foi** dans l'ordre total de la fusion, et le publie (enveloppe `foi`) : les fileuls le relèvent comme celui d'un pair et le statut provisoire tombe. **Les conflits restent marqués** : la mère ne tranche jamais seule. La console (`POST /admin/pair/trancher`, réservée à la personne habilitée) publie une décision `trancher` (opération de la mère, avec son `seq`) que tous reçoivent : valeur fixée, conflit levé, décision tracée. Un conflit né après la décision reste marqué ; trancher un champ sans conflit, une pièce émise ou une fiche archivée est refusé en le nommant.

P4 (15 vérifications) : mère éteinte puis de retour, `seq` sans trou, même état que les fileuls, conflit marqué puis tranché, SIGKILL de la mère sans rien relire ni republier, opération faite après le retour qui reçoit aussi son `seq`, relais sans aucun clair, rangs contigus. Vérifié par quatre mutations (mère qui ne publie pas le `seq`, qui tranche sans conflit, dont la décision ne lève pas le conflit, qui tranche d'office). Passe aussi contre le VRAI relais Laravel. Banc complet : 199/199, 33 scénarios.

## Paramètres versionnés par date (lot L0, 09/11/2026)

`banc/parametres.js` est la règle de référence des paramètres : une VERSION est une fiche immuable de la collection `parametres` (famille R), la valeur en vigueur à une date se résout parmi les versions avec défaut, une valeur déjà utilisée par une pièce ne se réécrit jamais, un téléphone ne reçoit que la liste blanche (RG-13). La mère de référence (`mere.js`) refait le contrôle à la réception et filtre ce qu'elle publie aux mobiles ; le relais n'a rien de nouveau (les versions voyagent dans les enveloppes `journal`, chiffrées).

```bash
cd packages/sync
node --no-warnings --test banc/parametres.test.js      # 8 tests de la règle
node --no-warnings banc/run.js L0                      # scénario à processus réels : 24 vérifications
SIGH_RELAIS=laravel node --no-warnings banc/run.js L0  # même scénario contre le vrai relais
SIGH_RELAIS=laravel SIGH_MERE=dart SIGH_FILEUL=dart SIGH_MOBILE=dart node --no-warnings banc/run.js L0   # tout en Dart (construire.sh d'abord)
node banc/vecteurs-parametres.js                       # régénère packages/domaine/test/vecteurs/parametres.json (62 cas)
```

**L0** : la mère règle (valeur secrète sentinelle), le relais ne détient que du chiffré (octets décodés, entropie mesurée, contre-épreuve avec la clé de clinique), un fileul applique la valeur à la date d'effet (avant : le défaut semé), la mère refuse de réécrire une valeur déjà utilisée par la pièce d'un fileul (refus nommé avec le geste) et accepte une date postérieure, une version ne se modifie pas, une version plus récente arrivée avant la précédente est acceptée, un fileul ne règle rien (`droit_refuse`), un paramètre de famille réservée ne peut pas être déclaré `mobile` (refus à l'émission et à la réception), et le téléphone ne reçoit que la liste blanche (fiches créées APRÈS l'appairage). Vérifié par mutation : sans le contrôle d'usage, avec la liste blanche ouverte, sans le contrôle de la mère, et avec un « chiffrement » réduit à du base64, le scénario rougit. Non couvert : le mode pair ne porte pas la configuration ; SQLCipher et la revue de sécurité (voir plus haut).
