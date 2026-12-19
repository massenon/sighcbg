# La demande d'accès d'un poste fileul (24/11/2026)

Décision de la Direction (`docs/prd/DECISIONS-2026-11-21.md`, « Décision du 24/11/2026 (demande d'accès d'un fileul) ») : « DEMANDE D'ACCÈS APPROUVÉE À LA MÈRE : le fileul saisit nom, rôle souhaité (rôles par défaut), identifiant et mot de passe (jamais en clair) ; la demande attend l'approbation de l'administrateur à la mère (qui peut changer le rôle ou refuser) ; à l'approbation le compte est créé, le poste est appairé et reçoit sa configuration ; d'ici là le poste est « en attente de rattachement » ; PAS d'inscription libre. »

## 1. Ce qui change

**Poste fileul.** « Rejoindre une clinique » a deux onglets : « J'ai un code d'appairage » (inchangé) et « Demander l'accès » : nom complet, rôle souhaité (rôles actifs de la matrice en force, jamais une liste écrite), identifiant (format usuel), mot de passe et confirmation (politique de la clinique, `MOT_DE_PASSE_FAIBLE` nommé avec les règles manquantes), adresse de la clinique (mère en réseau local ou relais, saisie comme à l'activation de la mère), empreinte de la clinique (facultative). Le mot de passe est haché **Argon2id sur le poste** (`ServiceIdentifiants.empreinteMotDePasse`) ; la demande ne transporte que l'empreinte. Le poste affiche ensuite **« En attente de rattachement »** : statut (pas encore envoyée, en attente, approuvée, refusée avec motif, expirée, expéditeur bloqué), date d'envoi, rôle souhaité et accordé, échéance, **Renvoyer**, **Annuler la demande** (ou **Nouvelle demande** après une décision). Il ne détient aucune donnée de la clinique tant que la demande n'est pas approuvée. À l'approbation, il se rattache **sans saisie de code** et l'écran mène à la connexion (identifiant et mot de passe choisis).

**Mère.** Nouvel écran **« Demandes d'accès »** (`mere-demandes-acces`), rangée « Exploitation de la synchronisation » du ruban Poste mère, juste après « Appareils et appairage » ; ajouté par `DonneesNavigation` (manifeste engendré non modifié) et **réservé au geste `gerer_appairage`** (la commande est absente sans lui). Liste (nom, rôle souhaité, identifiant, poste, date, état, décision), empreinte de la clinique (Copier), validité réglée. Gestes : **Approuver** (rôle modifiable, agent du personnel, motif facultatif), **Refuser** (motif obligatoire, rendu au poste), **Bloquer l'expéditeur**. Un rôle à **privilèges élevés** n'est proposé qu'à qui détient le nouveau geste réservé `approuver_acces_eleve` (origine proposée, à valider : administrateur, Direction, DAF) et exige une **confirmation renforcée** (ressaisir l'identifiant du demandeur) ; la mère le revérifie. Est « élevé » tout rôle qui détient `approuver_acces_eleve` ou `gerer_appairage` (dérivé de la matrice, `daRoleEleve`).

**À l'approbation** (`DemandesAccesMere.approuver`) : fiche `utilisateurs` (rôle accordé, agent `employeId`, source `demande_acces`) et fiche `identifiants` (atomique, construite par `accFicheIdentifiant` avec l'empreinte reçue : le mot de passe choisi reste valable) écrites au journal par la mère ; un code d'appairage **interne**, attribué à ce compte et **lié au poste demandeur** (`codes.pour_appareil` : saisi par un autre poste, il est « inconnu »), est remis chiffré au poste, qui s'appaire par le chemin existant ; le poste attribué ne reçoit que son compte (instantané de comptes). Le premier administrateur n'est jamais créé par ce canal (`PREMIER_ADMINISTRATEUR_LOCAL` si la clinique n'a aucun compte à privilèges élevés).

**Notifications et audit.** Chaque demande reçue, approuvée, refusée, bloquée, annulée écrit le journal d'appairage de la mère (demandeur et rôle, jamais l'empreinte) ; le poste mère en fait l'audit et une notification à la cloche des gestionnaires de l'appairage (priorité haute pour une demande reçue et un blocage), lien vers « Demandes d'accès » (`NotificationsAppairage`, `appNotification`).

**Refus nommés** (code, motif, geste ; `daRefus`) : `DEMANDE_DEJA_EN_ATTENTE`, `IDENTIFIANT_DEJA_PRIS`, `ROLE_NON_PROPOSE`, `DEMANDE_REFUSEE`, `CLINIQUE_INJOIGNABLE`, `MOT_DE_PASSE_FAIBLE`, `DEMANDE_EXPIREE`, et `EXPEDITEUR_BLOQUE`, `TROP_DE_DEMANDES`, `CONFIRMATION_RENFORCEE_REQUISE`, `APPROBATION_ELEVEE_RESERVEE`, `PREMIER_ADMINISTRATEUR_LOCAL`, `DEMANDE_CLOSE`, `CLINIQUE_NON_RECONNUE`.

**Réglages datés** (famille « mere », valeurs proposées, à valider) : `mere.validiteDemandeAccesHeures` (72, 1 à 720), `mere.demandesAccesMaxEnAttente` (20, 1 à 500), `mere.demandesAccesParMinute` (30, 5 à 600).

## 2. Le canal de dépôt, sans clé de clinique

Un poste non appairé n'a ni jeton, ni clé de clinique, ni clé d'appareil. Le canal (`packages/sync_dart/lib/src/demande_acces.dart`) :

- La mère tient une **paire X25519 propre à ce canal** (table `meta`, jamais diffusée). `GET /acces/cle` rend la clé publique et son **empreinte** (`kid`, 16 hexadécimaux, lue `XXXX-XXXX-XXXX-XXXX`) : c'est « l'identifiant public de la clinique », affiché sur la mère et saisissable sur le poste.
- Le poste tire **sa propre paire par demande**. Secret X25519 → HKDF-SHA256 (sel = clé du poste ‖ clé de la mère, info `sigh-acces-v1`) → AES-256-GCM, données authentifiées `acces1|kid|id|sens` (le sens `p`/`m` empêche de renvoyer une réponse comme une requête) ; clair bourré par blocs de 512 octets.
- `POST /acces` : enveloppe (`id` de la demande en UUID v7, `poste`, `cle_poste`, `iv`, `ct`) ; le clair dit l'opération `deposer`, `etat` ou `annuler`. Pour une demande connue, la mère n'utilise **que la clé du poste enregistrée au dépôt** : seul le poste qui a déposé peut interroger, annuler ou lire la réponse. La réponse est chiffrée pour ce poste ; le code d'appairage interne n'y voyage que chiffré.
- **Chemin** : la même paire de routes à l'adresse saisie. En réseau local, la mère répond tout de suite. Par le relais : le client accepte une réponse `{transmis: true}` (l'enveloppe est gardée par le relais pour la relève de la mère) ; **les routes du relais ne sont pas écrites dans ce lot** (voir §5).

**Menace et limites.**

| Menace | Parade |
|---|---|
| Rejeu d'une enveloppe | l'`id` est unique : une enveloppe rejouée rend l'état, ne crée rien ; une demande close ne se rouvre pas ; l'AAD lie l'enveloppe à son `id` et à son sens |
| Usurpation d'un poste (lire, annuler la demande d'un autre) | la mère déchiffre avec la clé du poste enregistrée au dépôt : sans sa clé privée, refus 403 `enveloppe_invalide` (journal technique, sans contenu) |
| Code d'appairage intercepté | il ne voyage que chiffré ; il est lié au poste demandeur (`pour_appareil`), à usage unique, borné par la validité réglée |
| Fausse mère (dépôt chez un tiers) | empreinte de la clinique comparée (`CLINIQUE_NON_RECONNUE`) ; sans elle, un tiers ne reçoit qu'une empreinte Argon2id, jamais le mot de passe |
| Envoi en masse (spam) | cadence par adresse (réglage), taille maximale du chiffré (8 Kio), un seul identifiant en attente par poste, plafond réglé des demandes en attente, blocage de l'expéditeur (poste et clé) |
| Inscription libre, élévation de privilèges | aucun compte sans décision humaine ; rôle élevé : geste réservé + confirmation renforcée, revérifiés par la mère ; premier administrateur jamais par ce canal |

Limite assumée : un expéditeur déterminé peut changer d'identifiant de poste et de clé ; il reste borné par la cadence et le plafond, et rien n'est créé sans approbation.

## 3. Preuves

- Domaine : `packages/domaine/test/demande_acces_test.dart` (8 : rôles proposés tirés de la matrice, rôles élevés dérivés et réglables, saisie, dépôt, état et expiration, approbation, fiche et notifications sans secret, les sept refus) ; `gestes_reserves_test`, `appairage_crud_test`, `roles_en_dur_global_test` (+3 sites tolérés : origine du geste), `seuils_clinique_test` verts. Suite complète du domaine : un seul rouge, `cfb_regles_test` (préexistant, déjà signalé).
- **Bout en bout, vraie mère et vrai fileul** : `packages/sync_dart/test/demande_acces_e2e_test.dart` (3) : demande déposée **avant que la mère existe** (`CLINIQUE_INJOIGNABLE`, la demande reste sur le poste), la mère démarre, reçoit, notifie, **approuve avec un rôle modifié** et un agent ; un autre poste qui vole le code est refusé ; le fileul s'appaire sans saisie et ne reçoit que son compte, l'empreinte vérifie le mot de passe choisi ; refus avec motif obligatoire, **rejeu sans effet**, **une seule demande en attente** par poste, identifiant pris, rôle inexistant, **usurpation refusée** ; rôle élevé (geste et confirmation), blocage, expiration, annulation, enveloppe altérée refusée. **Mutation** : sans le lien du code au poste, l'essai rougit (« Expected 403, Actual 200 »). Non-régression : `appairage_crud_mere_test`, `utilisateur_attribue_mere_test`.
- Poste : `apps/poste/test/demande_acces_ecrans_test.dart` (6 : onglets, mot de passe faible, empreinte seule déposée et gardée, attente, refus avec motif, injoignable puis approuvée et rattachée sans code ; mère : liste, approuver avec rôle présélectionné, confirmation renforcée, refuser, bloquer, commandes absentes sans `gerer_appairage`, rôles élevés absents sans `approuver_acces_eleve`, commande de ruban réservée) ; `installation_ecrans_test`, `mra_ecrans_test`, `adaptations_navigation_test`, `coque_test`, `premiere_connexion_poste_test`, `session_poste_attribue_test`, `parite_ecrans_test`, `modaux_design_test`, `messages_supprimes_test`, `rg_non_affiche_test` verts.
- Cliquets : `controle-identite` 0, `inventaire-en-dur` conforme (plafonds non modifiés : la cadence est un réglage daté).
- Captures : `docs/modifications/captures-direction-2026-11-24/157-demande-acces-formulaire.png`, `157-demande-acces-en-attente.png`, `157-demande-acces-refusee.png`, `157-mere-demandes-acces.png`, `157-mere-approuver-demande.png`.
- Manuels sources (PDF non régénérés) : `docs/manuels/src/utilisateur/manuel.html` (« Demander l'accès à la clinique »), `docs/manuels/src/admin/ch-poste-mere.html` (« Installer un poste fileul avant la mère : la demande d'accès »).

## 4. Ce qui n'est pas vérifié

Poste fileul et mère réels sous Windows (installateur), PostgreSQL pour la mère (tables `demandes_acces`, `acces_bloques`, colonne `codes.pour_appareil`, éprouvées sur SQLite), suite complète du poste et `banc:cible` (consigne), le scénario dans le banc Node.

## 5. Ce qui reste

- **Chemin par le relais** : ~~à écrire~~ fait le 24/11/2026 (`docs/modifications/demande-acces-par-le-relais-24-11.md`). Constat d'origine : le client et la mère sont prêts (même enveloppe, même traitement `traiterEnveloppe`), mais le relais Laravel n'a pas encore les routes `GET /acces/cle` (clé publiée par la mère), `POST /acces` (dépôt anonyme borné), relève et réponse de la mère ; et un poste qui ne joint **jamais** la mère en réseau local ne peut pas encore s'appairer par le relais seul (lot F d'ADR-0010). D'ici là, la demande passe par l'adresse de la mère en réseau local.
- Fermeture d'un compte créé par erreur : par l'écran des utilisateurs (archivage, RG-14), comme tout compte.
