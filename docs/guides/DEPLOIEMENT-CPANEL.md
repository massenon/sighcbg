# Déployer le relais en production (cPanel mutualisé)

Le relais est opaque : il stocke des enveloppes chiffrées et des indicateurs sans nom de patient. Contraintes de l'hébergeur : PHP 8.2+, PostgreSQL, `cron` chaque minute, pas de SSH ni de Redis.

## Sur le poste de développement

```bash
cd apps/web
composer install --no-dev --optimize-autoloader
```

Téléverser le dossier `apps/web` sur l'hébergeur. La racine web du domaine doit pointer sur `public/`.

## Sur le serveur

1. Créer la base PostgreSQL et son utilisateur dans cPanel.
2. Copier `apps/web/production.env.exemple` en `.env` à la racine du dossier téléversé (jamais dans le dépôt). Renseigner `APP_URL`, `APP_KEY`, `DB_*` et `RELAIS_SECRET_MERE` (texte long et aléatoire).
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
   | `relais:surveiller` | chaque minute | marque le passage du cron (écran Hébergement), lève ou résout les alertes, purge l'historique des indicateurs |
   | `relais:sms-envoyer` | chaque minute (sans chevauchement) | envoie les SMS déposés par la mère (plafond du jour, cinq tentatives au plus), abandonne les périmés, puis **efface** leur numéro et leur texte ; purge les lignes terminées (ADR-0009) |
   | `relais:exporter` | chaque jour à 03:00 | export de la base du relais |
   | `relais:purger --oui` | chaque jour à 03:10 | purge du journal d'audit au-delà de la conservation (jamais des enveloppes) |
   | `relais:nettoyer --oui` | chaque jour à 03:20 | ADR-0010 : retire des **boîtes d'appareil** (postes fileuls et téléphones) les enveloppes que la mère a **accusées** (`/mere/accuse`) et plus vieilles que `RELAIS_RETENTION_BOITES_JOURS` (7 d'attente) ; note le plancher ; jamais le journal de la mère ni une enveloppe non accusée |

   **Configuration du cron dans cPanel** (« Tâches Cron », réglage « Une fois par minute » : `* * * * *`). Exemple pour un relais installé dans `/home/<compte>/sighcbg/apps/web` (adresse d'exemple : `https://sighcbg.digitonpro.com`, saisie à l'activation de la mère) :

   ```
   * * * * * /usr/local/bin/php /home/<compte>/sighcbg/apps/web/artisan schedule:run >> /dev/null 2>&1
   * * * * * /usr/local/bin/php /home/<compte>/sighcbg/apps/web/artisan queue:work --stop-when-empty --max-time=50 >> /dev/null 2>&1
   ```

   Le chemin de PHP dépend de l'hébergeur (cPanel l'affiche dans « Sélecteur de version PHP » ; souvent `/usr/local/bin/php` ou `/opt/cpanel/ea-php82/root/usr/bin/php`). Principes du planificateur (aucun processus permanent) : chaque tâche est **idempotente** (la relancer ne fait rien de plus), les tâches longues portent un **verrou anti-chevauchement** (`withoutOverlapping`) et restent **sous une minute** (limite de durée d'exécution de PHP d'un mutualisé) ; une tâche manquée est rattrapée au passage suivant. La périodicité se règle dans `routes/console.php` (jamais dans le cron, qui reste une seule ligne) ; les seuils (rétention, quota, silence d'un poste ou de la mère) sont des réglages du `.env` ou du panneau. La page **Hébergement** du panneau dit quand le cron est passé pour la dernière fois (alerte « cron » au-delà de `RELAIS_SEUIL_CRON_MS`).

   **Postes fileuls par le relais (ADR-0010)** : l'adresse du relais **doit** être en `https://` avec un certificat valide (Let's Encrypt de cPanel). Trois réglages du `.env` bornent les boîtes : `RELAIS_ENVELOPPE_OCTETS_MAX` (4 Mo d'attente, à garder sous le `post_max_size` de PHP), `RELAIS_QUOTA_BOITE_OCTETS` (64 Mo), `RELAIS_RETENTION_BOITES_JOURS` (7).

   **Déplacer le relais** (autre hébergement cPanel ou VPS, ADR-0010 §17) : installer le nouveau relais (base **vide**, nouveau `RELAIS_SECRET_MERE`), puis à la mère « Changer de relais » (adresse et secret du nouveau relais ; la clé de clinique ne change pas). La mère republie son journal chiffré, marque chaque appareil « À réappairer » ; les postes qui joignent la mère se relient seuls (nouveau code et nouvelle clé d'appareil), les téléphones et les postes hors du bâtiment reçoivent un nouveau code. Aucun poste n'est désinstallé, aucune donnée locale n'est effacée. L'ancien relais s'éteint ensuite.

5. **SMS (facultatif, ADR-0009)** : tant que `RELAIS_SMS_PILOTE=journal` (défaut), **aucun SMS ne part réellement** : le pilote d'essai marque le SMS envoyé et n'appelle aucun fournisseur. Cela ne concerne que les SMS : le reste du relais (synchronisation, indicateurs, alertes par courriel, satisfaction) fonctionne normalement. Pour envoyer pour de bon, renseigner dans le `.env` **du serveur seulement** le fournisseur choisi par la clinique : `RELAIS_SMS_PILOTE=vonage` (`RELAIS_SMS_VONAGE_CLE`, `RELAIS_SMS_VONAGE_SECRET`), `twilio` (`RELAIS_SMS_TWILIO_SID`, `RELAIS_SMS_TWILIO_TOKEN`, puis `RELAIS_SMS_EXPEDITEUR` ou `RELAIS_SMS_TWILIO_SERVICE`) ou `http` (pilote générique : `RELAIS_SMS_HTTP_URL`, `RELAIS_SMS_HTTP_CLE` et, selon le fournisseur, `RELAIS_SMS_HTTP_ENTETE_CLE`, `RELAIS_SMS_HTTP_PREFIXE_CLE`, `RELAIS_SMS_EXPEDITEUR`, `RELAIS_SMS_HTTP_CHAMP_*`), puis le plafond `RELAIS_SMS_PLAFOND_JOUR` et la durée de validité `RELAIS_SMS_VALIDITE_HEURES` (24 par défaut : un SMS en attente depuis plus longtemps, retenu par le plafond du jour ou par une panne, est abandonné au lieu de partir périmé le lendemain). Ces identifiants ne vont jamais dans le dépôt. Un paramètre manquant est nommé (sans sa valeur) au panneau superadmin, section « SMS du relais », et à l'écran « Passerelle SMS » de la mère. Côté poste, la passerelle s'ouvre à l'écran « Passerelle SMS » de la mère (fermée par défaut) ; un SMS ne part que pour un patient qui a accepté les SMS à son dossier. Les envois automatiques (rappel la veille d'un rendez-vous, vœux d'anniversaire) sont des réglages datés de la mère, fermés par défaut.

## Sécurité du relais en production (consignes de la Direction du 24/11/2026, ADR-0010 §20)

Tout se règle dans le `.env` du serveur (gestionnaire de fichiers de cPanel, sans SSH) ; aucune valeur n'est écrite dans le code. Modèle : `apps/web/production.env.exemple`.

| Consigne | Réglage | Effet |
|---|---|---|
| (a) Panneau réservé à des adresses | `RELAIS_PANNEAU_ADRESSES=203.0.113.10,198.51.100.0/24` (IP ou CIDR, IPv4 ou IPv6) | le panneau (connexion comprise) et son canal Livewire répondent 403 aux autres adresses ; refus journalisé (`panneau_adresse_refusee`). Les routes des postes, des téléphones et de la mère ne sont **pas** concernées (jeton ou secret) |
| (b) HTTPS obligatoire | `RELAIS_HTTPS_OBLIGATOIRE=true`, `RELAIS_HSTS_SECONDES=31536000`, `SESSION_SECURE_COOKIE=true`, `SESSION_HTTP_ONLY=true`, `SESSION_SAME_SITE=strict` | pages redirigées vers HTTPS, appel d'API en HTTP refusé (`https_requis`), HSTS, cookies `Secure`, `HttpOnly`, `SameSite` |
| (c) En-têtes | `RELAIS_CSP`, `RELAIS_REFERRER_POLICY` | `X-Frame-Options: DENY`, `X-Content-Type-Options: nosniff`, `Referrer-Policy`, CSP sans ressource externe (Livewire et Alpine standard exigent encore `'unsafe-inline'` et `'unsafe-eval'` pour les scripts : durcissement prévu, plan lot K) |
| (d) Limitation des tentatives | `RELAIS_DEBIT_CONNEXION_PAR_MINUTE` (6), `RELAIS_DEBIT_APPAIRAGE_PAR_MINUTE` (10), `RELAIS_DEBIT_APPAREIL_PAR_MINUTE` (600) | au-delà : 429 `trop_de_tentatives`, blocage temporaire journalisé (`tentatives_bloquees`) ; la mère n'est pas limitée |
| (e) Double authentification | (à venir, plan lot K) | TOTP faisable sans service externe (RFC 6238, application d'authentification du téléphone) ; non livré dans ce lot |
| (f) Journal d'accès du panneau | `RELAIS_JOURNAL_ACCES_PANNEAU=true` | qui, quand, adresse, méthode et chemin (page Journal du panneau) ; jamais un corps ni une donnée de santé |
| (g) Mode production | `APP_ENV=production`, `APP_DEBUG=false`, `LOG_LEVEL=warning` | aucune page d'erreur détaillée |

**Procédure de secours (a) : votre adresse a changé et le panneau répond « 403 ».** Le relais continue de servir la clinique (les postes et les téléphones ne sont pas concernés). Dans cPanel : « Gestionnaire de fichiers » → dossier du relais (`apps/web`) → afficher les fichiers cachés → `.env` → « Modifier » → ajouter la nouvelle adresse à `RELAIS_PANNEAU_ADRESSES` (votre adresse publique s'affiche sur la page d'accueil de cPanel) → enregistrer → si la configuration est mise en cache, lancer une fois par « Tâches Cron » `php artisan config:clear`. Ne jamais vider la liste en production.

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
- [ ] `php artisan migrate --force` passé ; compte superadmin créé (12 caractères au moins).
- [ ] Cron d'une minute (`schedule:run` et `queue:work --stop-when-empty`) ; page Hébergement « OK » au bout de deux minutes.
- [ ] Mère activée avec l'adresse et le secret ; un poste fileul et un téléphone appairés de bout en bout ; la page Appareils les montre.
- [ ] Page Journal : la connexion du superadmin y figure avec son adresse.

## Côté poste mère

Écran « Activer la mère » : adresse du relais, secret de la mère (même texte que `RELAIS_SECRET_MERE`) et clé de clinique.

## Mise en production des données

Voir `docs/baguidi/PRODUCTION-VIDER-LE-JEU.md` : le jeu de démonstration s'archive (RG-14) depuis Paramètres système, onglet « Jeux de test », avec la bascule de réinitialisation ouverte puis refermée. Une sauvegarde chiffrée précède toujours le geste.
