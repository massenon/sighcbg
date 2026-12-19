# Déployer le relais en production (cPanel mutualisé)

Le relais est opaque : il stocke des enveloppes chiffrées et des indicateurs sans nom de patient. Contraintes de l'hébergeur : PHP 8.2+, PostgreSQL, `cron` chaque minute, pas de SSH ni de Redis.

## Sur le poste de développement

```bash
cd apps/web
composer install --no-dev --optimize-autoloader
```

Téléverser le dossier `apps/web` sur l'hébergeur. La racine web du domaine doit pointer sur `public/`.

**Paquet de déploiement et coordonnées de l'éditeur (25/11/2026).** `node tools/baguidi/preparer-paquet-relais.mjs` (option `--zip`) copie `apps/web` dans `livraison/relais/web/` (ignoré par git ; ni `.env`, ni `tests/`, ni base, journal, cache ou session) et y pose la graine `storage/app/editeur.json`, lue du fichier privé de la machine de construction : le pied du panneau affiche alors l'éditeur et la maîtrise d'œuvre. Sans graine, rien ne s'affiche. Téléverser le contenu de ce dossier. Voir `docs/guides/LIVRABLES-PRIVES.md`.

**Adresse du relais préremplie (25/11/2026).** Le relais est déposé sur l'hébergement de la clinique ; son adresse n'est écrite nulle part dans le dépôt. Quand le fichier privé de la machine de construction porte la clé `relais`, le paquet reçoit à sa racine un fichier `.env.modele` (hors git) : le modèle `production.env.exemple` avec `APP_URL` déjà renseignée, tous les secrets vides. **Utiliser ce fichier à l'étape 2 ci-dessous.** Sans lui (clé absente), partir du modèle versionné et saisir `APP_URL`.

**Dépendances du paquet `vendor` (mise à jour du 24/11/2026).** Aucune dépendance n'a été ajoutée par les corrections des limites du relais : le **code QR** de la double authentification est dessiné par le relais lui-même, en PHP pur (`app/Relais/QrCode.php`, SVG en ligne, sans bibliothèque ni service externe), et l'alerte de silence par poste n'utilise que Laravel. Le `vendor` produit par `composer install --no-dev --optimize-autoloader` reste celui de `composer.lock` (Laravel 12, Livewire, Twilio, Vonage) ; le téléverser tel quel.

## Sur le serveur

1. Créer la base PostgreSQL et son utilisateur dans cPanel.
2. Copier le `.env.modele` du paquet (adresse du relais déjà renseignée), à défaut `apps/web/production.env.exemple`, en `.env` à la racine du dossier téléversé (jamais dans le dépôt). Renseigner `APP_KEY`, `DB_*` et `RELAIS_SECRET_MERE` (texte long et aléatoire), et `APP_URL` si le modèle versionné a servi.
3. Migrer la base et créer le compte du panneau (terminal cPanel ou tâche ponctuelle) :
   ```bash
   php artisan migrate --force
   php artisan relais:superadmin direction@clinique.bj --mot-de-passe='douze-caracteres-minimum'
   ```

   **Mettre à jour le relais plus tard** : ne pas lancer `migrate` seul. `php artisan relais:mise-a-jour --oui` exporte la base (marquée « avant migration »), RELIT l'export, compare ses comptes à la base, et seulement alors migre (sans `--oui`, simulation). Retour arrière : `php artisan relais:relire-export <export> --restaurer --base=<fichier-sqlite-neuf>` remet l'export dans une base NEUVE (jamais la base en service) ; sans `--restaurer`, la commande relit seulement la forme et les comptes. Le relais reste opaque : rien n'est déchiffré ni affiché.
4. Ajouter la tâche cron chaque minute : `php /chemin/vers/apps/web/artisan schedule:run`. Les files de tâches (pilote `database`) se vident par `php /chemin/vers/apps/web/artisan queue:work --stop-when-empty`, lancé aussi par cron.

   Une seule ligne cron suffit : `schedule:run` déclenche **toutes** les tâches planifiées du relais (`routes/console.php`). Aucun démon n'est lancé.

   | Tâche planifiée | Fréquence | Rôle |
   |---|---|---|
   | `relais:surveiller` | chaque minute | marque le passage du cron (écran Hébergement), lève ou résout les alertes, purge l'historique des indicateurs ; **ouvre et ferme les silences par poste** (poste fileul, téléphone, mère) selon le délai daté de leur type (voir « Alerte de silence par poste ») |
   | `relais:sms-envoyer` | chaque minute (sans chevauchement) | envoie les SMS déposés par la mère (plafond du jour, cinq tentatives au plus), abandonne les périmés, puis **efface** leur numéro et leur texte ; purge les lignes terminées (ADR-0009) |
   | `relais:exporter` | chaque jour à 03:00 | export de la base du relais |
   | `relais:purger --oui` | chaque jour à 03:10 | purge du journal d'audit au-delà de la conservation (jamais des enveloppes) |
   | `relais:nettoyer --oui` | chaque jour à 03:20 | ADR-0010 : retire des **boîtes d'appareil** (postes fileuls et téléphones) les enveloppes que la mère a **accusées** (`/mere/accuse`) et plus vieilles que `RELAIS_RETENTION_BOITES_JOURS` (7 d'attente) ; note le plancher ; jamais le journal de la mère ni une enveloppe non accusée. Retire aussi les **demandes d'accès** échues (ou closes) depuis plus que cette rétention (`relais_demandes_acces` : enveloppes chiffrées, identifiants opaques, dates) |
   | `relais:totp-reinitialiser --fichier` | chaque minute (sans chevauchement) | lot K : secours de la double authentification ; ne fait rien tant que le fichier `storage/app/totp-reinitialiser.txt` n'existe pas (voir « Double authentification : secours ») |

   **Configuration du cron dans cPanel** (« Tâches Cron », réglage « Une fois par minute » : `* * * * *`). Exemple pour un relais installé dans `/home/<compte>/sighcbg/apps/web` (adresse d'exemple : `https://sighcbg.digitonpro.com`, saisie à l'activation de la mère) :

   ```
   * * * * * /usr/local/bin/php /home/<compte>/sighcbg/apps/web/artisan schedule:run >> /dev/null 2>&1
   * * * * * /usr/local/bin/php /home/<compte>/sighcbg/apps/web/artisan queue:work --stop-when-empty --max-time=50 >> /dev/null 2>&1
   ```

   Le chemin de PHP dépend de l'hébergeur (cPanel l'affiche dans « Sélecteur de version PHP » ; souvent `/usr/local/bin/php` ou `/opt/cpanel/ea-php82/root/usr/bin/php`). Principes du planificateur (aucun processus permanent) : chaque tâche est **idempotente** (la relancer ne fait rien de plus), les tâches longues portent un **verrou anti-chevauchement** (`withoutOverlapping`) et restent **sous une minute** (limite de durée d'exécution de PHP d'un mutualisé) ; une tâche manquée est rattrapée au passage suivant. La périodicité se règle dans `routes/console.php` (jamais dans le cron, qui reste une seule ligne) ; les seuils (rétention, quota, silence d'un poste ou de la mère) sont des réglages du `.env` ou du panneau. La page **Hébergement** du panneau dit quand le cron est passé pour la dernière fois (alerte « cron » au-delà de `RELAIS_SEUIL_CRON_MS`).

   **Postes fileuls : réseau local d'abord, relais en secours (ADR-0010, accepté ; décision de la Direction du 24/11/2026)** : la clinique a un réseau local autour d'un PC central (la mère). Les postes fileuls synchronisent **directement avec la mère** sur ce réseau (port **9000** du PC central, à **garder ouvert** au pare-feu Windows : `netsh advfirewall firewall add rule name="SIGH mère" dir=in action=allow protocol=TCP localport=9000`) ; le relais n'est pour eux qu'un **secours** (poste à distance, panne du réseau local), et reste le chemin des **téléphones** et de la **copie hors site**. Réglage daté `sync.cheminFileul` : `les_deux` (défaut), `relais`, `local`. L'adresse du relais **doit** être en `https://` avec un certificat valide (Let's Encrypt de cPanel). Trois réglages du `.env` bornent les boîtes : `RELAIS_ENVELOPPE_OCTETS_MAX` (4 Mo d'attente, à garder sous le `post_max_size` de PHP), `RELAIS_QUOTA_BOITE_OCTETS` (64 Mo), `RELAIS_RETENTION_BOITES_JOURS` (7).

   **Alerte de silence par poste (lot G, 24/11/2026).** Chaque minute, `relais:surveiller` regarde le dernier signe que le relais a vu de chaque appareil actif (dernier dépôt ou dernière relève d'un poste fileul ou d'un téléphone, battement de la mère). Au-delà du délai réglé pour son **type** (poste fileul 240 min, téléphone 2 880 min, mère 5 min : **propositions à valider** par la Direction), une ligne « silencieux » s'ouvre (page **Alertes**, section « Silences par poste », et journal d'audit `silence_ouvert`) ; elle se **ferme d'elle-même** au retour de l'appareil (`silence_ferme`), ou s'il est révoqué. La mère relève ces lignes (`GET /mere/silences`) : notification « Appareil silencieux » à la cloche des rôles qui gèrent l'appairage, état « Silencieux » au tableau d'appairage ; au retour, « Appareil de retour » et la notification de silence se marque lue. Les délais sont des **réglages datés** posés au panneau (page Alertes, « Enregistrer une nouvelle version » : type, minutes bornées, date d'effet aujourd'hui ou plus tard ; jamais une réécriture du passé ; journalisé `reglage_silence`). `RELAIS_SILENCE_MS_BANC` n'est honoré qu'avec `RELAIS_BANC=true` (essais) : **ne jamais le poser en production**.

   **Déplacer le relais (« Changer de relais »)**, autre hébergement cPanel ou VPS, ADR-0010 §17 :

   1. Installer le nouveau relais (sections ci-dessus) : base **vide**, nouveau `RELAIS_SECRET_MERE`, cron, compte superadmin, double authentification. Laisser l'ancien relais en ligne.
   2. À la console de la mère, « Appareils et appairage », **Changer de relais** (geste réservé `gerer_appairage`) : adresse `https://…` et secret de la mère du nouveau relais. La mère l'éprouve (battement, activation) : s'il refuse, **rien ne change** et le refus est nommé.
   3. La mère republie son journal chiffré au nouveau relais (même clé de clinique), marque chaque appareil passé par le relais **« À réappairer »** (encadré et colonne « État »), inscrit le changement au journal d'appairage et l'annonce à la cloche.
   4. Redémarrer le service de la mère (la sauvegarde hors site relit l'adresse au démarrage).
   5. Les postes qui joignent la mère en réseau local se relient seuls (nouveau code et nouvelle clé d'appareil, saisies non accusées redéposées). Un **téléphone** : révoquer l'ancienne ligne et l'appairer avec un nouveau code. Un **poste hors du bâtiment** : nouveau code et nouvelle clé d'appairage (« Poste hors du bâtiment »), saisis à « Rejoindre une clinique existante », « Par le relais ». Aucun poste n'est désinstallé, **aucune donnée locale n'est effacée**.
   6. Vérifier au panneau du **nouveau** relais (Appareils, Boîtes, Synchronisation) que chaque appareil a échangé, puis éteindre l'ancien relais (exporter sa base d'abord : `relais:exporter`).

   **Restaurer le relais** (base perdue ou corrompue) : le relais ne détient que du chiffré ; la vérité est à la mère. (a) Remettre le dernier export dans une base **neuve** : `php artisan relais:relire-export <export> --restaurer --base=<fichier-sqlite-neuf>` (tâche ponctuelle), puis pointer le `.env` dessus ; ou (b) repartir d'une base vide et faire « Changer de relais » vers la même adresse avec un secret neuf : la mère republie tout et les appareils se réappairent. Une **mère** perdue se restaure, elle, depuis le journal chiffré du relais (`--restaurer`, clé de clinique requise : manuel administrateur).

5. **SMS (facultatif, ADR-0009)** : tant que `RELAIS_SMS_PILOTE=journal` (défaut), **aucun SMS ne part réellement** : le pilote d'essai marque le SMS envoyé et n'appelle aucun fournisseur. Cela ne concerne que les SMS : le reste du relais (synchronisation, indicateurs, alertes par courriel, satisfaction) fonctionne normalement. Pour envoyer pour de bon, renseigner dans le `.env` **du serveur seulement** le fournisseur choisi par la clinique : `RELAIS_SMS_PILOTE=vonage` (`RELAIS_SMS_VONAGE_CLE`, `RELAIS_SMS_VONAGE_SECRET`), `twilio` (`RELAIS_SMS_TWILIO_SID`, `RELAIS_SMS_TWILIO_TOKEN`, puis `RELAIS_SMS_EXPEDITEUR` ou `RELAIS_SMS_TWILIO_SERVICE`) ou `http` (pilote générique : `RELAIS_SMS_HTTP_URL`, `RELAIS_SMS_HTTP_CLE` et, selon le fournisseur, `RELAIS_SMS_HTTP_ENTETE_CLE`, `RELAIS_SMS_HTTP_PREFIXE_CLE`, `RELAIS_SMS_EXPEDITEUR`, `RELAIS_SMS_HTTP_CHAMP_*`), puis le plafond `RELAIS_SMS_PLAFOND_JOUR` et la durée de validité `RELAIS_SMS_VALIDITE_HEURES` (24 par défaut : un SMS en attente depuis plus longtemps, retenu par le plafond du jour ou par une panne, est abandonné au lieu de partir périmé le lendemain). Ces identifiants ne vont jamais dans le dépôt. Un paramètre manquant est nommé (sans sa valeur) au panneau superadmin, section « SMS du relais », et à l'écran « Passerelle SMS » de la mère. Côté poste, la passerelle s'ouvre à l'écran « Passerelle SMS » de la mère (fermée par défaut) ; un SMS ne part que pour un patient qui a accepté les SMS à son dossier. Les envois automatiques (rappel la veille d'un rendez-vous, vœux d'anniversaire) sont des réglages datés de la mère, fermés par défaut.

## Demande d'accès d'un poste par le relais (24/11/2026)

Un poste **non rattaché** qui ne joint jamais la mère en réseau local (« Demander l'accès », chemin « Par le relais (Internet) ») dépose sa demande **au relais** ; la mère la relève, la console décide, la réponse revient chiffrée pour ce poste, qui s'appaire ensuite **par le relais seul** (ADR-0010). Aucun réglage à poser au relais pour l'ouvrir : la mère **publie** elle-même, chaque minute et à chaque changement, la clé **publique** du canal, l'empreinte lisible de la clinique et ses réglages datés (validité d'une demande, plafond des demandes en attente, cadence par adresse, taille du chiffré). Tant que la mère n'a rien publié, le canal est fermé (`canal_acces_ferme`, 503).

| Route | Qui | Rôle |
|---|---|---|
| `GET /acces/cle` | poste, sans compte | clé publique et empreinte publiées par la mère |
| `POST /acces` | poste, sans compte | déposer une enveloppe chiffrée pour la mère (+ jeton de suivi) |
| `POST /acces/etat` | poste, jeton de suivi | relevée ou non, dernière réponse chiffrée pour ce poste, échéance |
| `POST /acces/annuler` | poste, jeton de suivi | annuler (jamais relevée : close au relais, la mère n'en saura rien) |
| `POST /mere/acces/cle` | mère (`x-mere`) | publier ou rafraîchir clé, empreinte, réglages |
| `GET /mere/acces/releve` | mère (`x-mere`) | requêtes non relevées (bornées) |
| `POST /mere/acces/reponse` | mère (`x-mere`) | accuser une requête, publier une réponse chiffrée ou un code de refus, clore |

Le relais ne garde que des enveloppes chiffrées, des identifiants opaques (demande, poste), l'empreinte SHA-256 du jeton de suivi, des rangs, des tailles et des dates ; jamais un nom, un identifiant de connexion, un rôle ni une empreinte de mot de passe. Refus nommés : `enveloppe_trop_grosse` (413), `enveloppe_invalide` (422, schéma fermé), `CLINIQUE_NON_RECONNUE` (409), `DEMANDE_DEJA_EN_ATTENTE` (409, une par poste), `TROP_DE_DEMANDES` (429, plafond), `trop_de_tentatives` (429, cadence par adresse, blocage journalisé), `demande_inconnue` (404, identique pour un identifiant inconnu et un jeton faux : aucune énumération), `DEMANDE_CLOSE` (409). Seul réglage du `.env` : `RELAIS_ACCES_CORPS_OCTETS_MAX` (16 Kio d'attente). Purge : `relais:nettoyer`.

## Sécurité du relais en production (consignes de la Direction du 24/11/2026, ADR-0010 §20)

Tout se règle dans le `.env` du serveur (gestionnaire de fichiers de cPanel, sans SSH) ; aucune valeur n'est écrite dans le code. Modèle : `apps/web/production.env.exemple`.

| Consigne | Réglage | Effet |
|---|---|---|
| (a) Panneau réservé à des adresses | `RELAIS_PANNEAU_ADRESSES=203.0.113.10,198.51.100.0/24` (IP ou CIDR, IPv4 ou IPv6) | le panneau (connexion comprise) et son canal Livewire répondent 403 aux autres adresses ; refus journalisé (`panneau_adresse_refusee`) ; la page du refus montre au visiteur sa propre adresse vue par le relais, jamais la liste. Proxy ou CDN de l'hébergeur : `RELAIS_PROXIES_CONFIANCE` (vide par défaut, jamais `*`). Les routes des postes, des téléphones et de la mère ne sont **pas** concernées (jeton ou secret) |
| (b) HTTPS obligatoire | `RELAIS_HTTPS_OBLIGATOIRE=true`, `RELAIS_HSTS_SECONDES=31536000`, `SESSION_SECURE_COOKIE=true`, `SESSION_HTTP_ONLY=true`, `SESSION_SAME_SITE=strict` | pages redirigées vers HTTPS, appel d'API en HTTP refusé (`https_requis`), HSTS, cookies `Secure`, `HttpOnly`, `SameSite` |
| (c) En-têtes | `RELAIS_CSP`, `RELAIS_REFERRER_POLICY`, `LIVEWIRE_CSP_SAFE` | `X-Frame-Options: DENY`, `X-Content-Type-Options: nosniff`, `Referrer-Policy`, CSP sans ressource externe et **sans `'unsafe-eval'`** : Livewire sert sa version « CSP » d'Alpine (`LIVEWIRE_CSP_SAFE=true`, défaut), qui n'évalue aucune expression par `eval`. `'unsafe-inline'` reste pour les scripts (deux pages ont un bloc de script en ligne : consultation, satisfaction) |
| (d) Limitation des tentatives | `RELAIS_DEBIT_CONNEXION_PAR_MINUTE` (6), `RELAIS_DEBIT_APPAIRAGE_PAR_MINUTE` (10), `RELAIS_DEBIT_APPAREIL_PAR_MINUTE` (600) | au-delà : 429 `trop_de_tentatives`, blocage temporaire journalisé (`tentatives_bloquees`) ; la mère n'est pas limitée |
| (e) Double authentification | `RELAIS_TOTP_OBLIGATOIRE=true`, `RELAIS_TOTP_CODES_SECOURS` (10), `RELAIS_TOTP_FICHIER_SECOURS` | TOTP (RFC 6238) sans service externe : page « Double authentification » du panneau (**code QR** du lien `otpauth://` à scanner, dessiné par le relais en PHP pur, ou clé de configuration à saisir dans l'application du téléphone ; dix codes de secours à usage unique), code demandé après le mot de passe ; obligatoire, un compte sans double authentification n'ouvre que la page d'activation. Secret chiffré par `APP_KEY`, codes de secours par empreinte, code jamais rejoué ; activation, désactivation, refus et secours journalisés |
| (f) Journal d'accès du panneau | `RELAIS_JOURNAL_ACCES_PANNEAU=true` | qui, quand, adresse, méthode et chemin (page Journal du panneau) ; jamais un corps ni une donnée de santé |
| (g) Mode production | `APP_ENV=production`, `APP_DEBUG=false`, `LOG_LEVEL=warning` | aucune page d'erreur détaillée |

**Double authentification : secours (téléphone perdu, plus aucun code de secours).** Sans SSH : cPanel, « Gestionnaire de fichiers », dossier du relais (`apps/web`) → `storage/app/` → créer le fichier `totp-reinitialiser.txt` contenant le courriel du compte (un par ligne). Dans la minute, la tâche planifiée `relais:totp-reinitialiser --fichier` désactive la double authentification de ce compte, **efface le fichier** et l'inscrit au journal (`totp_reinitialise`, acteur « fichier de secours »). Le mot de passe reste exigé ; si la double authentification est obligatoire, la réactiver à la connexion suivante. Le fichier n'est jamais servi par le web (hors de `public/`).

**Procédure de secours (a) : le panneau répond « 403 Adresse non autorisée pour le panneau du relais » (mise à jour du 09/12/2026).** Le relais continue de servir la clinique : les postes, les téléphones et la mère ne passent pas par ce filtre. Le filtre compare l'adresse **vue par le relais** à la liste `RELAIS_PANNEAU_ADRESSES` du `.env` du serveur.

1. **Trouver son adresse.** La page du refus l'affiche : « Votre adresse vue par le relais : X (IPv4 ou IPv6) », avec la plage correspondante. C'est **cette** adresse qu'il faut ajouter (la page n'affiche jamais la liste autorisée). Attention : l'« Adresse IP partagée » de la page d'accueil de cPanel est celle du **serveur**, pas la vôtre. Chaque refus est aussi inscrit au **Journal** du panneau (`panneau_adresse_refusee`, acteur `adresse:X`). Les adresses de ce guide (`203.0.113.…`, `2001:db8:…`) sont des exemples réservés à la documentation : ne pas les recopier.
2. **IPv4 ou IPv6.** Une adresse avec des points (`203.0.113.45`) est une IPv4 ; avec des deux-points (`2001:db8:aa:bb:…`), une IPv6. Un navigateur passe souvent en IPv6 quand le relais et le fournisseur d'accès le permettent : une liste qui ne contient que l'adresse IPv4 du bureau refuse alors la même personne. Mettre l'adresse telle que la page l'affiche, ou les deux familles.
3. **Adresse qui change** (abonnement sans adresse fixe, téléphone, clé 4G) : mettre une **plage CIDR** au lieu de l'adresse. IPv6 : le `/64` affiché par la page (il correspond à la ligne de l'abonné, il change rarement). IPv4 : le `/24` affiché (`203.0.113.0/24`, 256 adresses) ne suffit pas toujours, et il est **partagé avec d'autres abonnés** du fournisseur ; le préférer à une liste vide, jamais à une adresse fixe. Le mieux reste une adresse fixe demandée au fournisseur, ou se connecter depuis le bureau.
4. **Mettre l'adresse dans le `.env`.** cPanel : « Gestionnaire de fichiers » → dossier du relais → « Paramètres » → cocher « Afficher les fichiers cachés » → `.env` → « Modifier ». Ajouter à la ligne existante, **séparé par une virgule et sans espace** (un espace hors guillemets rend tout le `.env` illisible : le relais entier répond alors « 500 ») :
   ```
   RELAIS_PANNEAU_ADRESSES=203.0.113.45,2001:db8:aa:bb::/64
   ```
   Enregistrer, puis recharger la page du panneau. Le changement vaut à la requête suivante.
5. **Si le refus persiste avec la bonne adresse : cache de configuration.** Quand quelqu'un a lancé `php artisan config:cache` (ou `optimize`) sur le serveur, le `.env` n'est plus relu. Le paquet de déploiement n'en apporte jamais (`bootstrap/cache/*.php` exclu). Sans SSH : créer dans le dossier du relais le fichier **vide** `storage/app/config-recharger.txt` ; dans la minute, la tâche planifiée `relais:config-recharger --fichier` vide le cache, **efface le fichier** et l'inscrit au journal (`config_rechargee`). Il faut que le cron `schedule:run` tourne (page Hébergement « OK »). À défaut de cron, ajouter dans « Tâches Cron » une tâche ponctuelle `/usr/local/bin/php /home/<compte>/…/artisan config:clear`, attendre une minute, **puis la supprimer**.
6. **Si la page montre une adresse qui n'est pas la vôtre** (la même pour tous les visiteurs, souvent d'un CDN ou du proxy de l'hébergeur) : l'hébergeur place un proxy devant le relais. Demander à l'hébergeur les adresses de ce proxy et les inscrire, **elles seules**, dans `RELAIS_PROXIES_CONFIANCE` (IP ou CIDR) ; le relais lit alors l'adresse réelle dans l'en-tête `X-Forwarded-For` posé par ce proxy, et ignore cet en-tête venant de n'importe qui d'autre. Vide par défaut (aucun proxy cru) ; `*`, `**` et toute plage `/0` sont refusés (faire confiance à tous permettrait à n'importe qui de se donner une adresse autorisée).
7. **Dernier recours : vider la liste** (`RELAIS_PANNEAU_ADRESSES=`). Cela **ouvre la page de connexion du panneau à tout Internet** : il ne reste que le mot de passe, la double authentification et la limitation des tentatives. La page Hébergement le signale. À ne faire que le temps de se reconnecter, de lire son adresse dans le Journal, puis remettre la liste aussitôt ; noter le geste dans le dossier d'installation.

### Liste de contrôle de mise en production (à cocher)

- [ ] Domaine en `https://` avec un certificat valide (Let's Encrypt de cPanel) ; `APP_URL` en `https://`.
- [ ] La racine web du domaine pointe sur `apps/web/public` ; `.env`, `storage/`, `vendor/` sont **hors** de la racine web (`https://<relais>/.env` doit répondre 404).
- [ ] `APP_ENV=production`, `APP_DEBUG=false`, `APP_KEY` engendrée, `LOG_LEVEL=warning`.
- [ ] `RELAIS_SECRET_MERE` long (32 caractères au moins) et aléatoire, recopié à l'activation de la mère.
- [ ] `RELAIS_PANNEAU_ADRESSES` renseignée ; procédure de secours notée dans le dossier d'installation.
- [ ] `RELAIS_HTTPS_OBLIGATOIRE=true`, `SESSION_SECURE_COOKIE=true`, `SESSION_HTTP_ONLY=true`, `SESSION_SAME_SITE=strict`.
- [ ] `RELAIS_BANC=false` (crochets du banc fermés).
- [ ] Débits de tentatives relus (`RELAIS_DEBIT_*`).
- [ ] Boîtes : `RELAIS_ENVELOPPE_OCTETS_MAX` sous le `post_max_size` de PHP, `RELAIS_QUOTA_BOITE_OCTETS`, `RELAIS_RETENTION_BOITES_JOURS`.
- [ ] Demande d'accès par le relais : `GET https://<relais>/acces/cle` rend l'empreinte affichée à la mère (« Demandes d'accès ») une minute après le démarrage de la mère ; `RELAIS_ACCES_CORPS_OCTETS_MAX` (16 Kio d'attente) au moins égal à la taille du chiffré publiée par la mère (8 Kio).
- [ ] `php artisan migrate --force` passé ; compte superadmin créé (12 caractères au moins).
- [ ] `RELAIS_TOTP_OBLIGATOIRE=true` ; chaque compte superadmin a activé sa double authentification et rangé ses codes de secours hors de l'ordinateur ; procédure du fichier de secours notée.
- [ ] CSP : `RELAIS_CSP` sans `'unsafe-eval'` et `LIVEWIRE_CSP_SAFE=true` ; chaque page du panneau s'ouvre sans erreur dans la console du navigateur (F12).
- [ ] Cron d'une minute (`schedule:run` et `queue:work --stop-when-empty`) ; page Hébergement « OK » au bout de deux minutes.
- [ ] Mère activée avec l'adresse et le secret ; port 9000 ouvert au pare-feu du PC central ; un poste fileul (réseau local) et un téléphone appairés de bout en bout ; la page Appareils les montre ; la fenêtre « Synchronisation » du poste dit « Réseau local ».
- [ ] Secours par le relais éprouvé : réseau local du poste débranché, une saisie part (« Relais »), puis rebranché, retour à « Réseau local ».
- [ ] Pages Boîtes, Synchronisation, Codes, Tableau : les postes et la mère y figurent ; aucun échec de dépôt inexpliqué.
- [ ] Page Journal : la connexion du superadmin y figure avec son adresse.
- [ ] Page Alertes : délais de silence par type relus (ou une version datée posée) ; `RELAIS_SILENCE_MS_BANC` absent du `.env`.

### À essayer à l'installation (exige un vrai cPanel ou un navigateur ; non éprouvé par les essais automatiques)

- [ ] **Code QR de la double authentification** : à l'activation, le QR s'affiche (page « Double authentification ») et l'application du téléphone (Google Authenticator, FreeOTP, Aegis…) le **scanne** ; le code à six chiffres qu'elle affiche est accepté. Les essais ont relu le QR en PHP et l'ont trouvé identique, module pour module, à une bibliothèque de référence ; aucun téléphone ne l'a encore scanné.
- [ ] **CSP dans un vrai navigateur** : chaque page du panneau (dont Alertes et Double authentification) s'ouvre sans erreur dans la console (F12).
- [ ] **Cron réel** : après deux minutes, page Hébergement « OK » ; éteindre un poste fileul de test au-delà de son délai (ou poser une version datée courte, 10 min, puis la remettre) : la ligne « Silences par poste » apparaît, la cloche de la mère le dit, le tableau d'appairage montre « Silencieux » ; rallumer le poste : tout s'efface dans la minute qui suit.
- [ ] **Téléphone** : couper ses données : l'écran « Synchronisation » dit « relais injoignable » avec le geste ; éteindre le PC central au-delà de 5 min : « poste central de la clinique ne donne plus signe » ; « Changer de relais » à la mère : le téléphone dit « à réappairer » et montre l'adresse du nouveau relais.
- [ ] **Scans et baux par le relais** : un poste hors du réseau local (chemin `les_deux`, réseau local débranché) dépose un scan de plusieurs centaines de Ko et le relit ; une demande de part de stock (bail) aboutit. Vérifier que `post_max_size` et `RELAIS_ENVELOPPE_OCTETS_MAX` laissent passer un bloc de scan (192 Ko de données, environ 350 Ko une fois enveloppé).
- [ ] **PostgreSQL** du cPanel : `php artisan migrate --force` passe la migration `relais_silences`.

## Côté poste mère

Écran « Activer la mère » : adresse du relais, secret de la mère (même texte que `RELAIS_SECRET_MERE`) et clé de clinique.

## Mise en production des données

Voir `docs/baguidi/PRODUCTION-VIDER-LE-JEU.md` : le jeu de démonstration s'archive (RG-14) depuis Paramètres système, onglet « Jeux de test », avec la bascule de réinitialisation ouverte puis refermée. Une sauvegarde chiffrée précède toujours le geste.
