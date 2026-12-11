<?php

return [
    /*
    | Le RELAIS est opaque : il ne détient AUCUNE clé. Ce secret n'authentifie que la mère de la clinique auprès
    | du relais (déposer dans les boîtes, relever les enveloppes des mobiles, révoquer). À poser dans .env.
    */
    'secret_mere' => env('RELAIS_SECRET_MERE', ''),

    // Longueur MINIMALE (caractères) du mot de passe d'un compte superadmin du panneau (commande `relais:superadmin` ET changement au panneau) : le relais est exposé à Internet. E4703.
    'mdp_superadmin_min' => (int) env('RELAIS_MDP_SUPERADMIN_MIN', 12),

    // Crochet du BANC : honoré seulement quand les crochets du banc sont ouverts (RELAIS_BANC). En production, le silence qui lève l'alerte « battement » est le réglage en base « mère silencieuse »
    // (Reglages::seuilBattementMs, 5 minutes par défaut, borné) : jamais cette constante.
    'seuil_battement_ms' => (int) env('RELAIS_SEUIL_BATTEMENT_MS', 300000),

    // Crochet du BANC (alerte de silence par poste, 24/11/2026) : honoré seulement quand les crochets du banc sont ouverts (RELAIS_BANC). En production, les délais sont les
    // réglages DATÉS par type d'appareil (App\Relais\Synchro\Silences, page Alertes du panneau), jamais cette valeur.
    'silence_ms_banc' => (int) env('RELAIS_SILENCE_MS_BANC', 0),

    // Crochets réservés au banc d'essai (altérer / retirer une enveloppe). JAMAIS en production.
    'banc' => (bool) env('RELAIS_BANC', false),

    // Lot BAK (ADR-0008) : le dossier des blocs opaques de la sauvegarde hors site (sur disque, jamais en base). Les limites (quota, etc.) sont EN BASE, réglables au panneau.
    'sauvegardes_dir' => env('RELAIS_SAUVEGARDES_DIR', storage_path('app/sauvegardes')),

    // ADR-0010 (postes fileuls par le relais) : les BOÎTES d'appareil (`vers_mere`, `vers_mobile`) ont une taille maximale d'enveloppe et un quota d'octets en attente (non accusés) ;
    // le nettoyage planifié `relais:nettoyer` retire ce que la mère a ACCUSÉ et qui est plus vieux que la rétention. Le journal de la mère, les journaux pair et les copies ne sont jamais
    // bornés ni nettoyés. Valeurs d'attente, à ajuster à l'hébergement (taille maximale d'une requête : `post_max_size` de PHP).
    'enveloppe_octets_max' => (int) env('RELAIS_ENVELOPPE_OCTETS_MAX', 4194304),
    'quota_boite_octets' => (int) env('RELAIS_QUOTA_BOITE_OCTETS', 67108864),
    'retention_boites_jours' => (int) env('RELAIS_RETENTION_BOITES_JOURS', 7),
    // Demande d'accès par le relais (24/11/2026) : taille maximale (octets) du CORPS d'une requête du canal d'accès, refusée sans être décodée. Les bornes de gestion (validité,
    // plafond des demandes en attente, cadence par adresse, taille du chiffré) sont les réglages datés de la MÈRE, publiés avec sa clé : jamais ici. Rétention après échéance ou
    // clôture : `retention_boites_jours` (nettoyage `relais:nettoyer`).
    'acces_corps_octets_max' => (int) env('RELAIS_ACCES_CORPS_OCTETS_MAX', 16384),
    // Lot I : fenêtre (jours) des échecs de dépôt et des renvois montrés au panneau (Boîtes, Synchronisation).
    'echecs_jours' => (int) env('RELAIS_ECHECS_JOURS', 7),

    // CONSIGNES DE SÉCURITÉ DU RELAIS EN PRODUCTION (Direction, 24/11/2026 ; ADR-0010 ; liste de contrôle dans docs/guides/DEPLOIEMENT-CPANEL.md). Tout se règle dans le .env (sans SSH).
    // (a) Adresses autorisées pour le PANNEAU (IP ou CIDR, séparées par des virgules) ; vide : aucune restriction (essai seulement). Jamais appliqué aux routes des appareils.
    'panneau_adresses' => env('RELAIS_PANNEAU_ADRESSES', ''),
    // (a) suite, 09/12/2026 : proxies de CONFIANCE (IP ou CIDR) quand l'hébergeur place un proxy ou un CDN devant le relais ; leur en-tête X-Forwarded-For donne alors l'adresse
    // réelle du visiteur. Vide (défaut) : aucun proxy cru, l'adresse est celle de la connexion. « * », « ** » et toute plage /0 sont REFUSÉS (jamais de confiance à tous).
    'proxies_confiance' => env('RELAIS_PROXIES_CONFIANCE', ''),
    // Secours sans SSH du cache de configuration : ce fichier, déposé par le gestionnaire de fichiers de cPanel, fait vider le cache par la tâche planifiée
    // `relais:config-recharger --fichier` (chaque minute), qui l'efface ensuite.
    'config_recharger_fichier' => env('RELAIS_CONFIG_RECHARGER_FICHIER', storage_path('app/config-recharger.txt')),
    // (b) HTTPS obligatoire (redirection des pages, refus nommé des appels d'API en HTTP) et durée HSTS (secondes ; 0 : pas d'en-tête).
    'https_obligatoire' => (bool) env('RELAIS_HTTPS_OBLIGATOIRE', false),
    'hsts_secondes' => (int) env('RELAIS_HSTS_SECONDES', 31536000),
    // (c) En-têtes : politique de référent et CSP des pages HTML. Lot K : SANS 'unsafe-eval' ; Livewire sert sa version « CSP » d'Alpine (config/livewire.php, `csp_safe`), qui
    // évalue les expressions par un analyseur au lieu de `new Function`. 'unsafe-inline' reste pour les scripts : deux
    // pages (consultation, satisfaction) ont un bloc de script en ligne (Livewire, lui, ne pose aucun script en ligne) ; le retirer exigerait de sortir ces blocs dans des fichiers. Aucune ressource externe : 'self' seulement.
    'referrer_policy' => env('RELAIS_REFERRER_POLICY', 'same-origin'),
    'csp' => env('RELAIS_CSP', "default-src 'self'; script-src 'self' 'unsafe-inline'; style-src 'self' 'unsafe-inline'; img-src 'self' data:; connect-src 'self'; font-src 'self' data:; form-action 'self'; base-uri 'self'; frame-ancestors 'none'; object-src 'none'"),
    // (d) Limitation des tentatives par minute (blocage temporaire journalisé) : connexion au panneau, codes d'appairage, dépôts et relèves d'un appareil (la mère n'est pas limitée).
    'debit_connexion_par_minute' => (int) env('RELAIS_DEBIT_CONNEXION_PAR_MINUTE', 6),
    'debit_appairage_par_minute' => (int) env('RELAIS_DEBIT_APPAIRAGE_PAR_MINUTE', 10),
    'debit_appareil_par_minute' => (int) env('RELAIS_DEBIT_APPAREIL_PAR_MINUTE', 600),
    // (e) Double authentification TOTP du panneau (lot K) : obligatoire en production (chaque compte l'active à sa première connexion) ; nombre de codes de secours ; fichier de
    // secours (hors de public/) déposé par le gestionnaire de fichiers de cPanel pour réinitialiser un compte qui a perdu son téléphone (tâche planifiée relais:totp-reinitialiser).
    'totp_obligatoire' => (bool) env('RELAIS_TOTP_OBLIGATOIRE', false),
    'totp_codes_secours' => (int) env('RELAIS_TOTP_CODES_SECOURS', 10),
    'totp_fichier_secours' => env('RELAIS_TOTP_FICHIER_SECOURS', storage_path('app/totp-reinitialiser.txt')),
    // (f) Journal d'accès du panneau (qui, quand, adresse, méthode et chemin ; jamais un corps).
    'journal_acces_panneau' => (bool) env('RELAIS_JOURNAL_ACCES_PANNEAU', true),

    // Conservation du journal d'audit (jours). Le journal chiffré de la mère n'est JAMAIS purgé par le relais (seules les boîtes accusées le sont, ADR-0010).
    'retention_audit_jours' => (int) env('RELAIS_RETENTION_AUDIT_JOURS', 365),

    // Conservation MINIMALE de l'audit (jours) : en deçà, la purge refuse (RG-12, un journal trop court ne prouve plus rien). Réglable ; jamais écrite dans la commande.
    'retention_audit_jours_min' => (int) env('RELAIS_RETENTION_AUDIT_JOURS_MIN', 30),

    // Espace disque libre (en %) sous lequel l'alerte « disque » se lève.
    'seuil_disque_pct' => (int) env('RELAIS_SEUIL_DISQUE_PCT', 10),

    // Silence du cron (schedule:run) au-delà duquel l'alerte « cron » se lève.
    'seuil_cron_ms' => (int) env('RELAIS_SEUIL_CRON_MS', 300000),

    // Tableau de bord de la clinique (ADR-0007) : indicateurs agrégés NON nominatifs publiés par la mère, sur interrupteur ouvert côté poste.
    // Nombre d'instantanés conservés (les plus anciens sont purgés à chaque réception).
    'indicateurs_clinique_max' => (int) env('RELAIS_INDICATEURS_CLINIQUE_MAX', 500),
    // Plancher de l'alerte « instantané trop ancien » : l'alerte se lève au-delà du plus grand de ce seuil et de trois fois l'intervalle observé.
    'seuil_indicateurs_clinique_ms' => (int) env('RELAIS_SEUIL_INDICATEURS_CLINIQUE_MS', 3600000),
    // Taille maximale du corps d'un instantané (octets) : un instantané est petit, un corps volumineux est refusé sans être lu.
    'indicateurs_clinique_octets_max' => (int) env('RELAIS_INDICATEURS_CLINIQUE_OCTETS_MAX', 16384),

    // CONTACT DE L'ÉDITEUR (11/12/2026) : la mère dépose une demande (message ou anomalie, pièce jointe facultative) ; le relais l'envoie par SA messagerie à l'adresse
    // RELAIS_CONTACT_EDITEUR, puis n'en garde rien (journal : identifiant, taille, présence d'une pièce). L'adresse ne vit QUE dans le .env du serveur (jamais dans le dépôt,
    // jamais envoyée aux postes). Vide : rien ne part, le refus se nomme (contact_non_configure) et la demande attend sur le poste.
    'contact' => [
        'editeur' => env('RELAIS_CONTACT_EDITEUR', ''),
        // Taille maximale de la pièce jointe (octets) : 2 Mio, la même borne que le domaine (accContactPieceOctetsMax), proposition à valider.
        'piece_octets_max' => (int) env('RELAIS_CONTACT_PIECE_OCTETS_MAX', 2097152),
        // Taille maximale du corps d'une demande (octets), pièce en base64 comprise ; refusé sans être lu au-delà.
        'octets_max' => (int) env('RELAIS_CONTACT_OCTETS_MAX', 3145728),
    ],

    // ADR-0009 : les SMS par le relais. Le relais transporte un SMS déjà composé par la mère (un numéro, un texte), l'envoie par la tâche planifiée
    // `relais:sms-envoyer` (cron `schedule:run`), puis EFFACE le numéro et le texte. Les identifiants du fournisseur ne vivent QUE dans le .env du relais.
    'sms' => [
        // `journal` (défaut) n'envoie rien : pilote de l'essai. `http` : pilote HTTP générique, entièrement réglé par les variables RELAIS_SMS_HTTP_*.
        // `twilio` : API Messages de Twilio (RELAIS_SMS_TWILIO_*). `vonage` : API SMS de Vonage (RELAIS_SMS_VONAGE_*). Un nom inconnu est un échec NOMMÉ (`pilote_inconnu`), jamais un envoi simulé.
        'pilote' => env('RELAIS_SMS_PILOTE', 'journal'),
        // Nombre maximal de SMS envoyés par jour (jour civil d'Africa/Porto-Novo) ; un dépôt qui le dépasserait est refusé (429 plafond_atteint).
        'plafond_jour' => (int) env('RELAIS_SMS_PLAFOND_JOUR', 100),
        // Tentatives avant abandon : cinq au plus (une valeur supérieure est ramenée à cinq).
        'tentatives_max' => (int) env('RELAIS_SMS_TENTATIVES_MAX', 5),
        // Conservation des lignes TERMINÉES (déjà effacées : statut, tentatives, horodatages), en jours.
        'conservation_jours' => (int) env('RELAIS_SMS_CONSERVATION_JOURS', 30),
        // Durée de validité (heures) d'un SMS en attente, comptée depuis son dépôt : au-delà, il est ABANDONNÉ (statut `expire`, numéro et texte effacés) au lieu de partir
        // quand le plafond du jour ou une panne l'aura retenu. Un rappel « demain à 9 h » reçu deux jours plus tard serait faux, et un numéro ne doit pas dormir dans la file.
        'validite_heures' => (int) env('RELAIS_SMS_VALIDITE_HEURES', 24),
        // SMS envoyés au plus par passage du cron.
        'lot' => (int) env('RELAIS_SMS_LOT', 20),
        // Longueur maximale d'un texte (caractères, 320 au plus) et taille maximale d'un corps de dépôt (octets).
        'longueur_max' => (int) env('RELAIS_SMS_LONGUEUR_MAX', 320),
        'octets_max' => (int) env('RELAIS_SMS_OCTETS_MAX', 4096),
        // Pilote HTTP GÉNÉRIQUE : aucune API de fournisseur n'est écrite dans le dépôt ; adresse, clé, en-tête, expéditeur et noms des champs viennent du .env.
        'http' => [
            'url' => env('RELAIS_SMS_HTTP_URL', ''),
            'cle' => env('RELAIS_SMS_HTTP_CLE', ''),
            'entete_cle' => env('RELAIS_SMS_HTTP_ENTETE_CLE', 'Authorization'),
            'prefixe_cle' => env('RELAIS_SMS_HTTP_PREFIXE_CLE', 'Bearer '),
            'expediteur' => env('RELAIS_SMS_EXPEDITEUR', ''),
            'champ_numero' => env('RELAIS_SMS_HTTP_CHAMP_NUMERO', 'to'),
            'champ_texte' => env('RELAIS_SMS_HTTP_CHAMP_TEXTE', 'text'),
            'champ_expediteur' => env('RELAIS_SMS_HTTP_CHAMP_EXPEDITEUR', 'from'),
            'delai_s' => (int) env('RELAIS_SMS_HTTP_DELAI_S', 10),
        ],
        // Pilote Twilio (API Messages 2010-04-01). Identifiants UNIQUEMENT dans le .env : jamais en base, jamais dans le dépôt. L'expéditeur est RELAIS_SMS_EXPEDITEUR
        // (un numéro Twilio) ; à défaut, RELAIS_SMS_TWILIO_SERVICE (identifiant d'un service de messagerie). L'adresse de base ne change que pour un essai local.
        'twilio' => [
            'url_base' => env('RELAIS_SMS_TWILIO_URL_BASE', 'https://api.twilio.com/2010-04-01'),
            'sid' => env('RELAIS_SMS_TWILIO_SID', ''),
            'token' => env('RELAIS_SMS_TWILIO_TOKEN', ''),
            'expediteur' => env('RELAIS_SMS_EXPEDITEUR', ''),
            'service' => env('RELAIS_SMS_TWILIO_SERVICE', ''),
            'delai_s' => (int) env('RELAIS_SMS_HTTP_DELAI_S', 10),
        ],
        // Pilote Vonage : API SMS (`/sms/json`, clé et secret d'API), PAS la Messages API — elle n'exige qu'une clé et un secret, sans application ni clé privée JWT,
        // ce qui convient à un cPanel mutualisé. L'expéditeur (RELAIS_SMS_EXPEDITEUR) est un numéro ou un nom alphanumérique admis par le pays de destination.
        'vonage' => [
            'url' => env('RELAIS_SMS_VONAGE_URL', 'https://rest.nexmo.com/sms/json'),
            'cle' => env('RELAIS_SMS_VONAGE_CLE', ''),
            'secret' => env('RELAIS_SMS_VONAGE_SECRET', ''),
            'expediteur' => env('RELAIS_SMS_EXPEDITEUR', ''),
            'delai_s' => (int) env('RELAIS_SMS_HTTP_DELAI_S', 10),
        ],
    ],

    // Règles d'alerte du relais. Une alerte porte un type, une heure, un détail technique : jamais un contenu métier.
    'alertes' => [
        ['type' => 'battement', 'libelle' => 'Battement manquant', 'canal' => 'Courriel + panneau', 'active' => true],
        ['type' => 'appareil_bloque', 'libelle' => 'Appareil bloqué', 'canal' => 'Courriel + panneau', 'active' => true],
        ['type' => 'disque', 'libelle' => 'Espace disque faible', 'canal' => 'Courriel', 'active' => true],
        ['type' => 'cron', 'libelle' => 'Tâche cron non exécutée', 'canal' => 'Panneau', 'active' => true],
        // Lot RLS-SYNC : seuils réglés en base (écran Paramètres), pas ici.
        ['type' => 'fileul_silencieux', 'libelle' => 'Fileul silencieux', 'canal' => 'Panneau', 'active' => true],
        ['type' => 'fileul_jamais_vu', 'libelle' => 'Fileul appairé jamais vu', 'canal' => 'Panneau', 'active' => true],
        ['type' => 'mobile_silencieux', 'libelle' => 'Mobile silencieux', 'canal' => 'Panneau', 'active' => true],
        ['type' => 'boite_grossit', 'libelle' => 'Boîte aux lettres qui grossit', 'canal' => 'Panneau', 'active' => true],
    ],
];
