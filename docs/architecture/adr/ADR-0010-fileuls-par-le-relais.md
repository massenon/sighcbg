# ADR-0010 — Les postes fileuls parlent à la mère par le relais ; le réseau local devient un accélérateur optionnel
Statut : proposé le 24/11/2026, en application de la décision de la Direction du 24/11/2026 (« les postes fileuls PASSENT PAR LE RELAIS », `docs/prd/DECISIONS-2026-11-21.md`, section « Décisions du 24/11/2026 (appairage : utilisateur attribué, relais, vecteurs RH) ») ; à accepter par la Direction.
Date : 2026-11-24
Concerne : synchronisation, sécurité, relais, poste fileul
Précise : ADR-0001 (hub en étoile : la mère reste l'unique autorité), ADR-0005 (relais opaque), ADR-0006 (journaux pair : il n'est pas modifié). Ne remplace aucune ADR.

## Contexte

Jusqu'ici un poste fileul ne joint la mère qu'**en réseau local** : `POST /appairage`, puis `GET /sync/pull` et `POST /sync/push` vers `http://<mère>:9000` (`packages/sync_dart/lib/src/fileul.dart`, `docs/modifications/appairage-crud-notifications-24-11.md` §2). Le relais en ligne ne sert que les **téléphones** (dépôts et relèves chiffrés par appareil : `RelaisController::depot`, `releve`, `compteur`), la réplication de la mère, la sauvegarde hors site, les indicateurs agrégés et les SMS.

Conséquences de ce chemin unique : un poste hors du bâtiment (annexe, domicile d'un médecin, Wi-Fi séparé), un pare-feu Windows qui bloque le port 9000, ou une mère dont l'adresse IP change, et le fileul ne se synchronise plus. La Direction a tranché le 24/11/2026 : les fileuls passent par le relais.

Contraintes qui pèsent :

- **Le relais est opaque** (ADR-0005, 0007) : il ne voit que des enveloppes AES-256-GCM, des rangs, des tailles ; aucune règle métier, schéma fermé ; aucun nom, aucune donnée de santé en clair.
- **Hébergement mutualisé cPanel sans SSH** : ni processus permanent, ni WebSocket, ni file de messages ; requêtes HTTP courtes, tâche planifiée par le cron de cPanel ; espace disque borné (`docs/guides/mesurer-le-quota-du-relais.md`).
- **Local-first** (ADR-0001, CDCT §4.3) : le geste ne dépend jamais d'Internet ; le fileul écrit d'abord chez lui ; la mère attribue le `seq` faisant foi.
- **RG-12, RG-13, RG-14** : aucune action anonyme, cloisonnement (un poste ne reçoit que ce que son profil et son utilisateur attribué autorisent ; la rémunération ne voyage qu'avec le droit de paie), aucune suppression physique.
- Si l'on ne décide pas : la décision de la Direction n'est pas appliquée, et chaque installation reste à la merci du réseau local (adresse de la mère, port 9000 ouvert).

## Options examinées

### A. Ne rien changer : le réseau local seul
Le fileul ne parle qu'à la mère, en HTTP sur le réseau local.
- Avantages : déjà écrit et éprouvé (banc, essais e2e) ; latence de quelques millisecondes ; aucun volume au relais.
- Inconvénients : contraire à la décision de la Direction ; aucun poste hors du réseau local ; pare-feu (port 9000) et adresse de la mère à tenir à jour sur chaque poste ; une mère dont l'IP change coupe tous les fileuls.
- Coût d'exploitation : faible tant que le réseau est stable ; élevé à chaque changement de réseau (intervention poste par poste).

### B. Le relais seul, le réseau local abandonné
Toute la synchronisation du fileul passe par le relais (dépôts et relèves chiffrés, comme un téléphone).
- Avantages : un seul chemin, simple à raisonner ; plus de port 9000 ni d'adresse de mère sur les postes.
- Inconvénients : **dépendance à Internet pour voir le travail des collègues dans le même bâtiment** (le geste reste local, mais l'échange attend Internet) — c'est la première objection du CDCT §4.3 ; latence de quelques secondes (sondage) même quand la mère est à trois mètres ; volume et quota du relais pour tout ; les scans (blocs de fichiers) n'ont pas encore de chemin par le relais.
- Coût d'exploitation : quota du relais à surveiller ; coupure d'Internet = fileuls isolés entre eux (ils continuent à travailler seuls).

### C. Les deux chemins, une seule file, bascule automatique (retenue)
Le relais devient le **chemin du fileul** ; le réseau local reste un **chemin rapide optionnel**, utilisé quand la mère répond. Les deux chemins transportent **la même file d'opérations** et **le même journal de la mère** ; l'idempotence par identité (id d'opération à l'envoi, `seq` de la mère à la réception) interdit toute double application.
- Avantages : applique la décision ; un poste hors du bâtiment fonctionne ; dans le bâtiment, la vitesse du réseau local est gardée quand on la veut ; coupure d'Internet sans effet sur les postes du bâtiment en mode « les deux ».
- Inconvénients : deux transports à maintenir et à éprouver ; règle de bascule à expliquer ; un peu de volume au relais même quand le réseau local suffit (limité : la mère ne publie au relais que ce que le fileul n'a pas déjà tiré en local).
- Coût d'exploitation : une option de clinique à choisir (défaut proposé : relais), rien à régler poste par poste.

### D. Un tunnel générique (requête/réponse HTTP encapsulée au relais)
Encapsuler chaque appel `GET /sync/pull` dans une enveloppe et attendre la réponse.
- Écartée : double la latence (deux sondages par échange), multiplie les enveloppes, et ne profite pas de ce que la mère sait déjà ce que le fileul doit recevoir (publication anticipée, comme pour les téléphones).

## Décision

**Option C.** Écrite au présent.

1. **Chemin par défaut.** L'option de clinique `sync.cheminFileul` (paramètre daté en base, famille `mere`, défaut **`relais`**, à valider) vaut `relais`, `local` ou `les_deux`.
   - `relais` : le fileul se synchronise par le relais seul (dépôt de ses opérations, relève de ce que la mère publie pour lui).
   - `local` : l'ancien chemin seul (`/sync/pull`, `/sync/push`).
   - `les_deux` : le réseau local d'abord quand la mère répond ; sinon le relais, sans geste de l'utilisateur.
   - **Repli** : un fileul qui n'a pas de lettres de créance du relais (appairé avant ce lot, ou mère sans relais configuré) reste sur le réseau local, quelle que soit l'option.
2. **Jamais deux vérités.** Une seule file d'opérations au fileul ; la mère reste la seule autorité (`seq`). Une opération porte son identifiant (UUID v7) : déposée par les deux chemins, la mère la reconnaît (table `resultats`, rejeu) et ne l'applique qu'une fois. À la réception, le fileul n'applique une opération que si son `seq` dépasse son curseur ; une page dont le début dépasse le curseur (trou) n'est pas appliquée et le fileul se réabonne à son curseur.
3. **Réutiliser le canal chiffré des téléphones.** Le fileul obtient un jeton d'appareil au relais (`POST /appairage`, empreinte du code) ; il dépose dans sa boîte `vers_mere` et relève sa boîte privée (sens technique `vers_mobile`, nom conservé : on ne renomme pas un identifiant technique) ; la mère relève `vers_mere` (elle traite déjà les dépôts par appareil) et publie dans la boîte de l'appareil. Messages du fileul : `hello` (appairage par le relais seul), `abonner` (point de départ : son curseur et son époque), `push` (opérations), `plage` (numéros de dossier), `ack_resync`, `recu` (accusé de ce qu'il a relevé). Messages de la mère : `bienvenue`, `pull` (une tranche du journal filtrée pour lui, compressée), `accuse` (résultats d'un `push`), `plage_rep`, `epoch`, `cle` (rotation). Aucune route nouvelle n'est nécessaire au transport ; le relais n'apprend rien de nouveau.
4. **Chiffrement de bout en bout, clé par appareil.** Chaque fileul a sa **clé d'appareil** (256 bits, tirée au hasard par la mère), jamais transmise au relais. Appairé en réseau local, il la reçoit dans la réponse d'appairage ; appairé par le relais seul, il saisit avec le code une **clé d'appairage** affichée une fois par la console (le relais ne connaît que l'empreinte SHA-256 du code, jamais la clé), puis la mère lui remet une clé d'appareil neuve dans la `bienvenue`. AAD inchangé (`id|appareil|dir|n`) : une enveloppe déplacée, rejouée sous un autre rang ou altérée est rejetée et bloque l'appareil (alerte). La clé de clinique ne sert plus au transport du fileul.
5. **Confidentialité.** Le relais voit : l'identifiant d'appareil (UUID), le sens, le rang, la taille, l'heure ; jamais le contenu, le profil réel ni l'utilisateur. Les tranches sont compressées **avant** chiffrement (la taille trahit moins le contenu qu'un texte clair, mais elle reste visible : risque accepté et dit).
6. **Cloisonnement par appareil (RG-13).** Ce que la mère publie à un fileul est **exactement** ce que `GET /sync/pull` lui rendrait : une seule fonction de la mère (`tirerPour`) sert les deux chemins, de sorte que le filtrage par utilisateur attribué et par profil (lot « utilisateur attribué » en cours) et le filtrage de la rémunération (droit de paie relu par la mère, jamais déclaré par le poste) s'appliquent aux deux sans copie. La boîte d'un appareil n'est lisible que par son jeton.
7. **Volumes.** Le premier téléchargement est le journal filtré **par tranches** (`sync.trancheRelaisFileul` opérations au plus, compressées) ; la mère ne publie qu'une **fenêtre** d'avance au-delà du dernier accusé du fileul (paramètre `sync.fenetreRelaisFileul`, défaut à valider) : un fileul éteint ne remplit pas le relais. **Reprise** : les rangs sont contigus et durables ; un fileul coupé au milieu reprend au rang suivant. Le relais applique un **quota** par appareil et une **taille maximale** d'enveloppe (configuration du relais) et **nettoie** les enveloppes déjà relevées et accusées au-delà d'une rétention (tâche planifiée cPanel, sans SSH). Compaction (instantané au lieu du journal) : différée, mesurée d'abord.
8. **Hors ligne et reprise.** Le fileul écrit toujours d'abord chez lui ; relais ou mère coupés, il travaille seul (plages et parts de stock déjà détenues) ; ses dépôts attendent dans une table d'envois à rang réservé, redéposés à l'identique (idempotents par id d'enveloppe). La mère coupée : les dépôts attendent au relais, elle les relève à son retour, dans l'ordre des rangs.
9. **Ordre et idempotence.** Ordre de fusion : le `seq` de la mère, jamais l'arrivée. Rangs contigus par (appareil, sens), accusés applicatifs (`accuse`, `recu`) ; un trou ou une altération bloque l'appareil et alerte, jamais d'application silencieuse.
10. **Conflits.** Les règles de fusion existantes s'appliquent telles quelles (familles A à D et R, `pousser` de la mère) : le chemin ne change rien à la décision.
11. **Révocation.** La révocation à la console coupe l'appareil à la mère (ses dépôts sont ignorés, plus rien ne lui est publié) **et** au relais (`/mere/revoquer` : 401 `appareil_revoque`, le poste se suspend). La clé d'appareil d'un poste volé n'ouvre que sa propre boîte, déjà fermée. **Rotation** : la mère peut remettre une clé d'appareil neuve (message `cle`, chiffré sous l'ancienne, bascule à un rang annoncé) ; la clé de clinique n'est pas tournée par ce lot (procédure à part, elle touche la sauvegarde).
12. **Latence et sondage.** Sans WebSocket : le fileul relève périodiquement (cadence de la boucle, recul exponentiel borné quand le relais ne répond pas) ; « Recevoir » et « Envoyer » de la barre supérieure réveillent un tour immédiat. Latence attendue : quelques secondes ; le réseau local (`les_deux`) reste instantané.
13. **Disponibilité.** Relais coupé : fileuls et mère travaillent hors ligne ; en `les_deux`, les postes du bâtiment continuent par le réseau local ; reprise sans perte (rangs durables des deux côtés).
14. **Sécurité.** Rejeu : id d'enveloppe unique et rang unique au relais, AAD au chiffrement, table `resultats` à la mère. Vol du code d'appairage : usage unique, durée de validité réglée (`mere.validiteCodeAppairageMinutes`), attribué à un utilisateur, et inutile sans la clé d'appairage (appairage par le relais) ou sans accès à la mère (réseau local). Jeton d'appareil du relais : valable jusqu'à révocation (rotation des jetons : plan, lot ultérieur).
15. **Coût et hébergement.** Aucune route nouvelle pour le transport ; une route d'accusé de la mère (`/mere/accuse`) et une commande de nettoyage planifiée ; requêtes courtes ; pas de démon. Le relais de production est un **hébergement mutualisé cPanel** (adresse saisie à l'activation de la mère, champ « Adresse du relais web », par exemple `https://sighcbg.digitonpro.com` ; jamais écrite dans le code) : pas de processus permanent, pas de WebSocket, pas de SSH (`docs/guides/DEPLOIEMENT-CPANEL.md`).
16. **HTTPS obligatoire en production.** Le transport passe en HTTPS avec un certificat valide (le chiffrement de bout en bout protège le contenu ; HTTPS protège le jeton d'appareil et les métadonnées). Un hébergement mutualisé répond lentement au premier appel, borne la durée d'exécution de PHP et la taille d'une requête : le délai d'attente est le réglage `relais.delaiReponseMs`, la taille d'une tranche du téléchargement initial est le réglage `sync.trancheRelaisFileul` (opérations par enveloppe), la fenêtre `sync.fenetreRelaisFileul` ; le relais refuse en le nommant une enveloppe au-delà de sa taille maximale (`RELAIS_ENVELOPPE_OCTETS_MAX`). Le `http://` ne sert qu'aux essais locaux.

17. **Tâches planifiées (« on fera du CRON JOBS », Direction, 24/11/2026).** Aucun processus permanent : la maintenance du relais passe par le cron de cPanel, **une seule ligne** à la minute (`php artisan schedule:run`), qui déclenche les commandes déclarées dans `routes/console.php` : nettoyage des boîtes accusées (`relais:nettoyer`, rétention `RELAIS_RETENTION_BOITES_JOURS`), purge de l'audit (`relais:purger`), surveillance (`relais:surveiller` : silence de la mère ou d'un poste, passage du cron, disque ; les codes échus se refusent déjà à l'usage, leur expiration n'a pas besoin de tâche), relances des envois en échec (`relais:sms-envoyer`), export de la base ; la mesure du quota par boîte est une lecture de la table des enveloppes (page Synchronisation du panneau, lot I du plan). Chaque commande est **idempotente**, celles qui peuvent durer portent un **verrou anti-chevauchement** (`withoutOverlapping`) et tiennent sous la durée d'exécution de PHP ; la périodicité se règle dans `routes/console.php`, les seuils dans le `.env` ou au panneau. Configuration du cron : `docs/guides/DEPLOIEMENT-CPANEL.md`.
18. **Déplacer le relais sans désinstaller aucun poste.** L'adresse de production (`https://sighcbg.digitonpro.com`) est **provisoire** ; le relais doit pouvoir passer sur un autre cPanel ou un VPS. Procédure retenue (Direction, 24/11/2026 : « on change l'adresse à la mère puis on réappaire ») :
    1. installer le nouveau relais : base **vide**, nouveau `RELAIS_SECRET_MERE`, cron ;
    2. à la mère, action **« Changer de relais »** (`POST /admin/relais/changer` : adresse, secret) : le nouveau relais est d'abord éprouvé (battement, activation de la mère) ; refusé, **rien ne change** (refus nommé). Accepté : l'adresse et le secret sont gardés en base (ils survivent au redémarrage), **aucune donnée de la mère n'est touchée**, la **clé de clinique reste la même** (tout le chiffré reste lisible), la réplication repart de zéro (**republication** du journal chiffré au nouveau relais), les curseurs, rangs et clés de session des boîtes de l'ancien relais sont oubliés ;
    3. chaque appareil qui passait par le relais est marqué **« À réappairer »** (visible au tableau de la mère, `GET /admin/etat` → `a_reappairer`, et au poste, état `a_reappairer`) ;
    4. **réappairage par un nouveau code** : un poste qui joint la mère en réseau local le fait **seul** (il reçoit l'ordre de se relier à son prochain échange, la mère lui émet un nouveau code relais à usage unique et une **nouvelle clé de session**) ; un téléphone, ou un poste hors du bâtiment, reçoit un nouveau code saisi par l'utilisateur. Les **données locales** de chaque appareil sont **conservées** (jamais effacées) ; ses opérations non accusées sont **redéposées** ; la mère reconnaît celles qu'elle a déjà reçues (idempotence par identité : aucun doublon, aucune perte) ; l'abonnement neuf repart du curseur du poste ;
    5. l'ancien relais s'éteint quand la mère ne montre plus aucun appareil « À réappairer ».
    La **migration assistée** (redirection signée publiée par l'ancien relais) a été proposée puis **écartée par la Direction le 24/11/2026** : la procédure de base suffit.
19. **Panneau d'administration du relais (opaque).** Les pages existantes (Tableau, Appareils, Codes, Synchronisation, Alertes, Journal…) montrent aujourd'hui surtout les **téléphones**. Elles s'étendent aux **postes fileuls** et à la **mère** : réception et envoi par boîte (rangs déposés, relevés, accusés), profondeur de file et octets en attente, échecs de dépôt nommés (`quota_depasse`, `enveloppe_trop_grosse`), retard par appareil, dernier échange, version annoncée, plancher de nettoyage. Le panneau **lit** les appareils et les codes (état, dates, dernier échange) et peut **couper** un appareil (révocation d'urgence) ; il ne **crée jamais** de code (la mère seule, car elle seule connaît les utilisateurs : décision de la Direction du 24/11/2026) et ne voit **jamais** l'utilisateur, le rôle, un nom ou un contenu : métadonnées seulement (identifiants d'appareil, tailles, dates, compteurs). Lot I du plan, avec ses tests PHP.

On ne fait **pas** :
- de migration assistée du relais par redirection signée (écartée par la Direction le 24/11/2026) ;
- de tunnel HTTP générique (option D) ;
- de chemin par le relais pour les **scans** (blocs de fichiers) dans ce lot : ils restent sur le réseau local, refus nommé hors de lui ;
- de rotation de la clé de clinique ;
- de modification d'ADR-0006 (journaux pair entre fileuls, mère éteinte) : il reste un chantier distinct.

## Conséquences

- **Positives** : décision appliquée ; postes hors du bâtiment ; plus de port 9000 à ouvrir pour le chemin relais ; adresse de la mère inutile en mode `relais` ; clé par appareil (un poste volé n'expose que sa boîte).
- **Négatives et compensations** : latence de sondage (compensée par `les_deux` dans le bâtiment) ; volume au relais (fenêtre, compression, quota, nettoyage) ; deux transports (une seule fonction de tirage à la mère, une seule file au poste, un essai de bout en bout pour chaque chemin) ; dérive d'horloge moins bien mesurée par le relais (l'heure du dépôt n'est pas celle du traitement : la mère ne la juge pas sur un dépôt relevé).
- **Imposé aux autres composants** :
  - mère : `tirerPour` partagé ; diffusion par tranches aux fileuls abonnés ; clés par appareil ; `hello` des postes ;
  - fileul : canal relais (table d'envois, relève, application idempotente) ; choix du chemin lu dans ses paramètres ;
  - relais : quota, taille maximale, accusé de la mère, nettoyage planifié ; tests PHP ;
  - console : afficher la clé d'appairage avec le code d'un poste (appairage par le relais seul) ;
  - banc Node : scénario `FILEUL-RELAIS` ; manuels : chapitre synchronisation et appairage.

## Comment on vérifiera que c'était la bonne décision

- Essai de bout en bout (vraie mère, vrai relais Laravel `php -S`, vrais fileuls, relais lent d'essai) : deux fileuls hors ligne, mère coupée puis revenue, relais coupé puis revenu, zéro opération perdue ou appliquée deux fois, convergence.
- Mesures à l'installation : volume du premier téléchargement (octets au relais), latence médiane d'une saisie vue par un autre poste, quota consommé par semaine.
- Revue après un mois d'exploitation au pilote : choix du défaut (`relais` ou `les_deux`) confirmé ou changé par une nouvelle version datée du paramètre.
