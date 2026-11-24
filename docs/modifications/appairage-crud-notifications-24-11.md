# Appairage des postes et des mobiles : CRUD, utilisateur système attribué, notifications (24/11/2026)

Question de la Direction (images 153 et 154, `docs/prd/DECISIONS-2026-11-21.md`, « Demandes du 24/11/2026 (suite, images 153 et 154) ») : « Est-ce que le CRUD de l'appairage (poste fileul et mobile) marche, s'affiche dans la liste, avec sa notification ? Le modal « Appairer un poste » doit lister un champ « utilisateur système (fileul) » à qui le code est attribué ; une fois connecté, le fileul télécharge ses réglages par la synchronisation (relais web). C'est bien comme ça que ça fonctionne ? »

## 1. Réponse courte

**Avant ce lot : non, pas entièrement.** Le code d'un poste ne portait qu'un nom et un profil ; aucun utilisateur ne lui était attribué ; le tableau ne permettait que de créer un code et de révoquer un appareil (sans motif) ; aucune notification n'existait. Le fileul téléchargeait bien sa configuration, mais **de la mère, en réseau local**, pas par le relais web.

**Après ce lot : oui, à une précision près.**

- Le modal « Appairer un poste » (et « Appairer un mobile ») propose le champ **« Utilisateur système »** : les comptes actifs, avec leur rôle, qui n'ont pas déjà un appairage actif ou un code en attente. Le code est **attribué** à cet utilisateur ; son rôle devient le profil du poste. Un « poste partagé » (aucun utilisateur) reste possible pour un poste d'accueil à plusieurs agents.
- Le poste fileul qui a saisi un code attribué **n'ouvre de session que pour cet utilisateur** (règle tranchée ci-dessous).
- À sa première connexion, le fileul **télécharge sa configuration** (clinique, comptes, rôles, paramètres, référentiels) **par la synchronisation**. La précision : ce téléchargement passe par **la mère, en réseau local** (HTTP `GET /sync/pull`), **pas par le relais web**. Le relais web sert les **téléphones** et la **relève hors site** (réplication chiffrée de la mère, sauvegarde, indicateurs, SMS). C'est l'architecture voulue (ADR-0001 hub en étoile, ADR-0005, ADR-0007) : un poste fileul est dans la clinique et parle à la mère ; un téléphone peut être dehors et ne parle qu'au relais.
- Le tableau « Appairage des postes et des mobiles » est un **CRUD complet** : créer, lire, modifier, régénérer, annuler, révoquer ; rien ne se supprime (RG-14).
- **Chaque événement** écrit une entrée au journal d'appairage de la mère, une entrée au journal d'audit du poste mère, et **une notification à la cloche** des rôles qui gèrent l'appairage (même centre de notifications, même modale), sans jamais le code ni un secret.

## 2. Audit : le fonctionnement réel avant ce lot (commit `3cad42a0`)

| Point | Constat | Preuve |
|---|---|---|
| (a) Comment un fileul rejoint la mère | L'écran « Rejoindre une clinique » demande l'**adresse de la mère** (`http://192.168.1.10:9000`) et le **code** ; le moteur se redirige vers la mère puis consomme le code par `POST /appairage` à la mère. Ensuite le fileul tire **toutes** les collections de la mère par `GET /sync/pull` (seul le mobile est filtré) ; l'écran attend que des comptes connectables arrivent. Le relais n'est pas sur ce chemin. | `apps/poste/lib/modules/auth/ins_ecrans.dart:360-458` ; `apps/poste/lib/core/service_installation.dart:114` (`rejoindre`) ; `apps/poste/lib/sync/moteur_fileul.dart:74` (`rattacher`) ; `packages/sync_dart/lib/src/fileul.dart:490` (`POST /appairer`) ; `packages/sync_dart/lib/src/mere.dart:1176-1204` (`POST /appairage`), `:1217-1236` (`GET /sync/pull`, filtre mobile seulement) |
| (b) Comment un mobile s'appaire | La mère émet le code (`POST /admin/code-mobile`), en déclare **l'empreinte** au relais ; le téléphone saisit code, clé et adresse du relais, obtient un jeton du relais, dépose un message `hello` chiffré ; la mère le **relève** au relais et crée l'appareil. | `mere.dart:1835-1855` ; `pont.dart:184` (`declarerCode`), `:337-357` (`hello`) ; `apps/web/app/Http/Controllers/RelaisController.php` |
| (c) Le modal « Appairer un poste / un mobile » | Poste : **nom** et **profil** (rôle de la matrice). Mobile : nom, profil, fonction, service. **Rien n'était attribué à un utilisateur.** | `apps/poste/lib/modules/mere/mra_affectation.dart:46-81`, `:110-172` |
| (d) Le tableau des appareils | Lit `GET /admin/etat` (appareils et codes en attente, jamais le code), actualisé toutes les 5 s et par « Actualiser ». Colonne « Agent » : « non disponible ». | `mra_supervision.dart:280-397` (`:343`, `:359`) ; `mere.dart:1318-1327` |
| (e) Opérations CRUD | Créer (émettre un code) : oui. Lire : oui. **Modifier : non.** Révoquer : oui, **sans motif** (`POST /admin/revoquer`). **Annuler un code : non. Régénérer : non.** Archiver : la révocation garde la ligne (`etat='revoque'`). | `mere.dart:1159-1175`, `:1261-1266` |
| (f) Notification | **Aucune** : une ligne au journal technique de la mère (`evenements`) seulement. | `mere.dart:1190`, `:1264` |

## 3. Le flux réel après ce lot

```
                 RÉSEAU LOCAL DE LA CLINIQUE                                   INTERNET
 ┌──────────────────────────────┐                                    ┌──────────────────────┐
 │ POSTE MÈRE (console)         │  GET /admin/appairage/journal      │ RELAIS WEB (Laravel) │
 │  modal « Appairer un poste » │──► notifications (cloche) + audit  │  opaque : empreintes │
 │  champ Utilisateur système   │                                    │  de code, enveloppes │
 │  tableau CRUD                │                                    │  chiffrées           │
 └──────────────┬───────────────┘                                    └──────────▲───────────┘
                │ /admin/code, /admin/code/modifier|annuler,                     │ empreinte du code mobile,
                │ /admin/appareil/modifier|revoquer                              │ relève (hello, dépôts),
 ┌──────────────▼───────────────┐                                                │ réplication, hors site
 │ SERVICE DE LA MÈRE (Dart)    │◄───────────────────────────────────────────────┘
 │  codes (réf., utilisateur,   │
 │  profil, annulé), appareils, │◄── POST /appairage (code) ── POSTE FILEUL (« Rejoindre une clinique »)
 │  journal d'appairage         │─── GET /sync/pull ──────────►  configuration, comptes, rôles, paramètres,
 └──────────────────────────────┘    (+ attribution en vigueur)  référentiels ; session réservée à l'utilisateur
                                                                  attribué
                                     TÉLÉPHONE ── code + clé + adresse ──► RELAIS ──► la mère relève le hello
```

1. **Créer.** La console émet `POST /admin/code` (poste) ou `/admin/code-mobile` avec `utilisateur`, `utilisateur_libelle`, `validite_min` (facultatif, borné par la définition du réglage `mere.validiteCodeAppairageMinutes`) et `par`. La mère refuse un second appairage actif du même utilisateur (`409 utilisateur_deja_appaire`), garde une **référence** du code, rend le code **une seule fois** (affichage avec Copier et Imprimer). `packages/sync_dart/lib/src/mere.dart` (`POST /admin/code`, `codeMobile`).
2. **Appairer.** Le fileul saisit adresse et code ; la mère crée l'appareil avec l'utilisateur, le profil (version datée), la référence du code, la version annoncée (`X-Sigh-Schema`) ; elle rend `profil` et `utilisateur` au fileul. Un code inconnu, annulé, utilisé ou expiré est refusé en le nommant **et journalisé** (`appairage_echec`, sans le code saisi). Mobile : même chose à la relève du `hello` (`pont.dart`).
3. **Télécharger.** Le fileul tire de la mère (`GET /sync/pull`) ; chaque réponse porte aussi `poste` : profil, utilisateur et version du profil **en vigueur** ; le poste les range (`Fileul.utilisateurPoste`, `profilPoste`), et l'application les applique toutes les 10 s (`ServiceInstallation.appliquerAttribution`, `main.dart`).
4. **Ouvrir une session.** `ServiceIdentifiants.verifier` refuse tout autre compte que l'utilisateur attribué (`poste_attribue`, motif et geste, tentative écrite).
5. **Notifier.** Le poste mère relit le journal (`NotificationsAppairage`, `apps/poste/lib/mere/notifications_appairage.dart`) et écrit l'audit et une notification par rôle détenteur du geste.

## 4. Règle de session tranchée

Un poste dont le code a été attribué à un utilisateur système **n'ouvre de session que pour ce compte**. Un poste appairé sans utilisateur (« poste partagé ») ouvre la session de tout compte actif, ses écrans bornés au profil du poste. Pour qu'un autre agent travaille sur un poste attribué, la console de la mère **change l'utilisateur attribué** (« Modifier ») : le poste le reçoit à son prochain échange, sans nouvel appairage. Règle du domaine : `appRefusSessionPoste` (`packages/domaine/lib/src/mere/appairage_crud.dart`).

Limite dite : le poste attribué reçoit encore les **empreintes** des mots de passe de tous les comptes (la configuration complète) ; elles sont inutilisables pour une session (refus nommé), mais le filtrage des identifiants par poste n'est pas fait (il demanderait un renvoi complet à chaque changement d'attribution).

## 5. Le CRUD du tableau « Appairage des postes et des mobiles »

| Geste | Effet | Route de la mère |
|---|---|---|
| Créer | code attribué (utilisateur + profil), durée choisie ou réglée, affiché une fois, Copier, Imprimer | `POST /admin/code`, `POST /admin/code-mobile` |
| Lire | colonnes : appareil, type, **utilisateur système**, profil et fonction (avec version datée), **état** (Code émis, Code expiré, Code annulé, Appairé, Bloqué, Révoqué), code émis le, appairé le, échéance ou motif, **dernier échange**, retard, horloge, **version** | `GET /admin/etat` (`codes`, `codes_clos`, `appareils`) |
| Modifier | code en attente : nom, utilisateur, profil ; appareil appairé : nom, utilisateur, profil (nouvelle version datée, reçue au prochain échange) | `POST /admin/code/modifier`, `POST /admin/appareil/modifier` |
| Régénérer | l'ancien code (s'il servait encore) est annulé, un nouveau est émis avec la même attribution | `/admin/code/annuler` puis `/admin/code` |
| Annuler un code | motif obligatoire ; la ligne reste (« Code annulé ») | `POST /admin/code/annuler` |
| Révoquer | motif obligatoire ; l'appareil est coupé à son prochain échange (`401 appareil_revoque`, le poste se suspend) ; la ligne reste avec date et motif | `POST /admin/appareil/revoquer` |

Les boutons sont **absents** sans le geste réservé **`gerer_appairage`** (« Gérer l'appairage des postes et des mobiles »), origine **proposée, à valider** : l'administrateur et la Direction ; une fiche de rôle l'accorde ou le retire (`packages/domaine/lib/src/droits/gestes_reserves.dart`). Le tableau se lit avec le seul droit de l'écran. Le code d'un mobile annulé reste connu du relais (empreinte) : la mère refuse son `hello` (échec journalisé, téléphone bloqué) ; le relais n'a pas de route d'annulation.

## 6. Notifications

Événements : code émis, modifié, annulé, expiré (noté une fois, à la lecture du journal) ; appareil appairé, modifié, révoqué ; échec d'appairage nommé (code inconnu, annulé, utilisé, expiré). Chacun écrit : une ligne `appairage_journal` à la mère (RG-12 : type, appareil, utilisateur, profil, auteur, motif ; jamais le code) ; une entrée `audit` au poste mère ; une notification `type: appairage` par rôle détenteur du geste (priorité haute pour une révocation ou un échec), lien vers « Appareils et appairage ». Texte : `appNotification` (domaine), testé sans code ni clé ni jeton.

## 7. Délai d'attente du relais

Le délai de réponse du relais (15 s, introduit le matin pour l'appairage du mobile) n'est plus une constante : réglage daté `relais.delaiReponseMs` (famille `mere`, défaut 15 000, bornes 1 500 à 120 000, à valider), relu par la mère chaque minute (`Mere.delaiRelaisMs`), injectable dans le moteur mobile (`ConfigMobile.delaiReponseRelaisMs`, défaut : la valeur d'attente de la définition). Le cliquet `inventaire-en-dur` passe sans toucher aux plafonds.

## 8. Preuves

- Domaine : `packages/domaine/test/appairage_crud_test.dart` (session attribuée, utilisateurs proposés, bornes de durée, motif, état, textes sans secret, geste) ; `roles_en_dur_global_test.dart` (+2 sites tolérés : origine du geste).
- Mère : `packages/sync_dart/test/appairage_crud_mere_test.dart` (6 essais : créer attribué et unicité, modifier un code puis appairer et **télécharger la configuration** par la synchronisation, modifier un appareil reçu au prochain échange, révoquer avec motif et coupure, annuler, échecs et expiration journalisés, délai du relais réglable).
- **Bout en bout réel** : `packages/sync_dart/test/appairage_e2e_relais_test.dart`, essai « APPAIRAGE ATTRIBUÉ » : vraie mère, **vrai relais Laravel** (`php -S`, SQLite jetable, port libre), vrai fileul et moteur mobile : le fileul reçoit l'utilisateur attribué, télécharge `utilisateurs`, `identifiants`, `rbac`, `parametres`, `specialites`, `installationClinique` ; le mobile attribué apparaît au tableau via le relais ; le rejeu du code est refusé et journalisé ; le journal ne contient pas le code. Le fichier entier : 7 essais verts (~1 min 30).
- Poste : `apps/poste/test/mra_ecrans_test.dart` (54 verts, dont 5 du CRUD : lecture du tableau, modal « Utilisateur système », modifier, annuler, régénérer, commandes absentes sans le geste, notifications rejouables) ; `apps/poste/test/session_poste_attribue_test.dart`.
- Captures : `docs/modifications/captures-direction-2026-11-24/153-appairage-modal-utilisateur-systeme.png`, `153-appairage-tableau-crud.png`, `153-appairage-code-affiche-une-fois.png`.

## 9. Ce qui n'est pas vérifié

- Le poste fileul réel sous Windows (installateur) et un téléphone réel n'ont pas été relancés pour ce lot ; la suite complète du poste et le banc `banc:cible` non plus (consigne : pas de suite complète).
- PostgreSQL pour la mère (colonnes ajoutées par `ALTER TABLE`, éprouvées sur SQLite seulement).
- Tests préexistants rouges, sans lien avec ce lot (rouges aussi sur `3cad42a0`) : `cfb_regles_test`, `mecef_imprimante_modes_test`, `pat_certificat_variables_test` (domaine), `parite_ecrans_test` (« m6-import-grand-stock : lot de migration »).
- L'application mobile n'applique pas l'utilisateur attribué (elle n'a pas de comptes : session par code PIN) ; l'attribution d'un mobile est tenue, affichée et notifiée à la mère.
