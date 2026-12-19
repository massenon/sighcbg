# Console de la mère, bandeaux, compte créé : correctifs du 24/11/2026 (essai piloté, image 167)

Source qui fait foi : `docs/prd/DECISIONS-2026-11-21.md`, section « Corrections demandées le 24/11/2026 (essai piloté : console de la mère, bandeaux, compte créé ; image 167) ». Capture : `docs/modifications/captures-direction-2026-11-24/image-167-kpi-horloge.png`.

## 1. Console de la mère muette (« non disponible » partout) : cause racine

**Constat sur l'installation d'essai** (lecture seule) : le processus `sigh_poste` écoutait sur `0.0.0.0:9000` avec environ 950 connexions locales ouvertes en attente ; `curl -H 'x-admin: x' http://127.0.0.1:9000/admin/etat` restait sans réponse (même pas le refus `admin_requis`) : le service acceptait les connexions mais ne répondait plus à rien.

**Cause** : le service de la mère (`packages/sync_dart/lib/src/mere.dart`) sert la plupart des routes d'administration SOUS son verrou de base (`verrou.executer(() => route(...))`). Plusieurs de ces routes appellent des fonctions qui reprennent CE MÊME verrou : `POST /admin/mon-service` (`diffuserMonService`), `GET /admin/synchronisation` (`etatSynchronisationMere`), `GET /admin/indicateurs-clinique/apercu`, `POST /admin/indicateurs-clinique/reglages` et `/publier`. Le verrou (`Verrou`, `depot.dart`) n'était pas réentrant : la requête attendait sa propre fin, le verrou restait tenu à jamais, et toutes les requêtes suivantes (dont `GET /admin/etat` de la console) attendaient derrière. Le poste mère remet « Mon service » à son service toutes les 10 secondes (`ServiceMonServiceMere`, démarré à l'activation) : dix secondes après l'activation, la mère était bloquée. Le secret `SIGH_ADMIN`, l'adresse 127.0.0.1 et l'écoute 0.0.0.0 n'étaient pas en cause.

**Pourquoi « non disponible » sans explication** : le client de la console (`ClientMere`) n'avait aucun délai ; une requête sans réponse ne levait jamais d'erreur, donc la bannière de panne ne s'affichait pas et « Actualiser » ne disait rien.

**Correctifs**

- `packages/sync_dart/lib/src/depot.dart` : le verrou est **réentrant pour son détenteur** (jeton de zone valable seulement tant qu'il tient le verrou ; un rappel exécuté après la libération attend son tour).
- `apps/poste/lib/mere/client_mere.dart` : délai de réponse borné (15 s en lecture, 3 min en écriture) ; le silence et l'injoignabilité se nomment (`mere_sans_reponse`, `mere_injoignable`, motif, geste) ; un refus `admin_requis` porte le geste « reconstruire l'installateur avec le même SIGH_ADMIN ».
- « Actualiser » (Appareils et appairage) dit le refus au lieu de « Tableau des appareils actualisé ».

**Preuves**

- `packages/sync_dart/test/console_verrou_mere_test.dart` : chaque route d'administration servie sous le verrou répond, puis `GET /admin/etat` et `POST /admin/code` répondent. Sans le correctif : 5 routes pendues (mon-service, synchronisation, aperçu, réglages et publication des indicateurs).
- `apps/poste/test/console_mere_reelle_test.dart` : le VRAI écran « Appareils et appairage » sur la VRAIE source (`SourceMraClient` + `ClientMere`) et la VRAIE mère, après la remise de « Mon service » : compteurs à 0, émission d'un code de poste et de mobile, « Codes en attente » à 2. Mutation de preuve : avec l'ancien `Verrou`, l'essai échoue (« non disponible »). Deux autres essais : secret refusé nommé (`admin_requis` + geste), mère muette nommée (`mere_sans_reponse`).

**Autres écrans de la console** : Supervision, Conflits, À traiter, Demandes d'accès passent par la même source (`SourceMraClient`) ; Journal technique, Synchronisation, Relais, Sauvegardes par le même client (`mrbClientMere`) : tous étaient bloqués par le même verrou et répondent à nouveau (l'essai couvre `/admin/supervision`, `/admin/journal`, `/admin/synchronisation`, `/admin/sms`, `/admin/pair/etat`). « Plages de numéros et baux de stock », « Journal des opérations » et « Lots de tournée » restent « non disponible » PAR CONCEPTION : le moteur n'expose aucune route pour ces lectures (`mra_source.dart`) ; c'est un manque du moteur, pas une panne.

## 2. Compteur « Horloge à vérifier » retiré

Retiré de « Appareils et appairage » (`mra_supervision.dart`). La colonne « Horloge » et la note qui nomme les appareils en dérive restent. La Supervision garde son contrôle de santé « horloges ».

## 3. Bandeaux explicatifs retirés

- « Aucun compte partagé : chaque agent dispose d'un identifiant individuel… » (Utilisateurs, M14).
- « Ce module n'existe que sur le poste mère (serveur local)… » : c'était la note commune de tous les écrans `EcranMra` (Supervision, Appareils et appairage, Conflits, À traiter, Journal des opérations, Plages et baux) ; retirée de la base commune (`mra_commun.dart`).

Les deux textes sont ajoutés à `apps/poste/test/messages_supprimes_test.dart`. Les règles restent (commentaires du code).

**Autres bandeaux de même nature, signalés et NON retirés** (note « règle » explicative de la console de la mère) : Lots de tournée (`mra_exploitation.dart`), Clé de la clinique (`mrb_cle.dart`), Indicateurs publiés (`mrb_indicateurs.dart`), Intégrité (`mrb_integrite.dart`), Journal technique (`mrb_journal.dart`), Réinitialisation (`mrb_reinit.dart`), Relais en ligne (`mrb_relais.dart`), Sauvegardes (`mrb_sauvegardes.dart`), Passerelle SMS et Journal SMS (`mrb_sms.dart`), Synchronisation mère et fileul (`mrb_synchronisation.dart`, `synchro_fileul_ecran.dart`), Clé de restauration (`mrd_cle_restauration.dart`), Demandes d'accès (`mrd_demandes_acces.dart`), Reprise d'un poste (`mrd_reprise_poste.dart`). À trancher par la Direction (la règle générale « aucun bandeau explicatif » les viserait).

## 4. Compte créé : double facteur et dernier accès

- Cause : `secTransformerCompte` (`packages/domaine/lib/src/securite/sec_comptes.dart`, hérité de la maquette) cochait `mfa` pour tout rôle qui porte le geste « Double facteur imposé au rôle » et posait `dernierAcces` = jour de création ; l'écart de jours était l'arrondi d'une différence en heures (`nbJoursEntre`), d'où « il y a 1 j » le soir même.
- Correctif : le double facteur n'est jamais déclaré activé par la création ni par un changement de rôle (le rôle qui l'exige se lit « À activer », sinon « Non requis ») ; un compte neuf n'a pas de dernier accès : « Jamais connecté » (tableau, fiche, impression) ; `nbJoursEntre` compte des jours calendaires (« il y a 0 j » pour un accès du jour). Le dernier accès réel reste posé à la connexion (`identifiants.dart`).
- Écarts voulus à la maquette documentés dans `packages/domaine/test/securite_test.dart` (vecteurs de création et de changement de rôle).
- Hors périmètre, non modifié : « Mon compte » (`cfb_compte.dart`) propose toujours la case du double facteur cochée par défaut pour un rôle qui l'exige.

## Limites

Non vérifié : la suite complète du poste (non lancée, consigne), l'installateur reconstruit, PostgreSQL. Deux essais de `packages/sync_dart` (`export_portable_test`, `utilisateur_attribue_mere_test`) ont échoué une fois sous la suite parallèle (`-j 4`) et passent seuls, avec et sans le correctif.
