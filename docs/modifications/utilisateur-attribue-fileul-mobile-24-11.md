# L'utilisateur attribué sur le poste fileul et sur le mobile (24/11/2026)

Décision de la Direction (`docs/prd/DECISIONS-2026-11-21.md`, « Décisions du 24/11/2026 (appairage : utilisateur attribué, relais, vecteurs RH) ») : « L'application mobile et le poste fileul DOIVENT TENIR COMPTE DE L'UTILISATEUR ATTRIBUÉ ; un poste fileul ne doit PLUS recevoir les empreintes des mots de passe des autres comptes ; le poste fileul attribué se connecte avec le CODE D'APPAIRAGE puis peut CHANGER son mot de passe (sauvegardé au poste), dès lors que le poste mère crée son compte, qui se synchronise. »

Ce lot porte sur ce qui est ENVOYÉ à un appareil attribué et sur sa CONNEXION. Le TRANSPORT (fileuls par le relais, ADR) est instruit par un autre lot : rien ici ne change le chemin (le fileul tire toujours la mère par `GET /sync/pull`, le téléphone passe par le relais).

## 1. Ce que reçoit un poste fileul

Les comptes (`utilisateurs`) et les empreintes de mot de passe (`identifiants`) ne passent PLUS par le flux d'opérations vers un fileul. Ils arrivent par un **instantané de comptes**, filtré pour le poste par la mère, à chaque tirage où il a changé (version = empreinte SHA-256 du contenu, renvoyée par le poste).

| Poste | Fiches de compte | Empreintes de mot de passe |
|---|---|---|
| **Attribué** à l'utilisateur U | la seule fiche de U (identifiant, nom, rôle, agent rattaché, état) | celle de U, si son compte est actif |
| **Partagé** (aucun utilisateur) | tous les comptes (règle existante : il ouvre la session de tout compte actif, ses écrans bornés au profil) | celles des comptes actifs **sauf** les comptes archivés et ceux attribués à un **autre** poste fileul (tranché : un utilisateur attribué travaille sur son poste) |

- Règle du domaine : `uaComptesDuPoste` (`packages/domaine/lib/src/mere/utilisateur_attribue.dart`). Mère : `Mere.comptesDuPoste`, `GET /sync/pull` (`packages/sync_dart/lib/src/mere.dart`).
- **Filtre à la source** : le flux d'opérations d'un fileul exclut ces deux collections ; un poste d'une version antérieure (qui ne demande pas l'instantané) ne reçoit, par le flux, que les fiches de SON utilisateur (filtre SQL, jamais côté client).
- **Refus à l'arrivée** : le fileul ne range jamais une fiche de compte étrangère (`uaFicheEtrangere`, `Fileul.appliquerComptes`, compteur `comptes_refuses`). Un compte retiré de l'instantané (changement d'attribution, révocation) disparaît de la base de synchronisation du poste. Le poste retire aussi de son magasin les comptes, empreintes et codes d'un autre utilisateur (`ServiceIdentifiants.retirerComptesEtrangers`, au rattachement, au démarrage, à chaque changement d'attribution) : retrait local, la mère garde tout.
- **Journal de connexion** (`tentativesConnexion`, `sessionsUtilisateur`) : ces collections ne se synchronisent pas (aucune famille à la mère) ; rien à filtrer, constaté.
- Un **compte créé ou modifié par la mère** se synchronise vers son poste : l'instantané change, et le poste remplace désormais la fiche locale par celle de la mère en gardant ses compteurs propres (échecs, dernier accès, demande de réinitialisation : `champsLocauxDuCompte`, `apps/poste/lib/sync/configuration_sync.dart`). Avant ce lot, un compte n'était jamais réécrit au poste.

## 2. Connexion d'un poste fileul attribué

```
MÈRE (console)                          POSTE FILEUL ATTRIBUÉ À U
 code attribué à U  ─────────────────►  « Rejoindre une clinique » : adresse + code
                                         • empreinte Argon2id du code gardée (collection locale codesAppairage), jamais le code
                                         • comptes d'autres utilisateurs retirés
 instantané : fiche de U (+ empreinte) ►  écran de connexion : identifiant de U proposé, « Code d'appairage (première connexion) »
                                         • saisie = code valable → « Première connexion : définir votre mot de passe »
                                           (politique de la clinique, MOT_DE_PASSE_FAIBLE nommé) → haché Argon2id, SAUVÉ AU POSTE
                                           → code consommé (CODE_DEJA_UTILISE ensuite) → session ouverte
 empreinte de U (opération) ◄──────────  synchronisation (pont d'activité, fiche atomique `identifiants`)
 • refuse un autre compte (POSTE_ATTRIBUE_A_UN_AUTRE) ou un compte révoqué (COMPTE_REVOQUE)
 • garde la plus récente (ordre de son journal), date la PREMIÈRE CONNEXION, « mot de passe défini : Oui »
 • journal d'appairage `premiere_connexion` → notification « Première connexion de X » (sans secret)
                                         Profil ▸ « Changer mon mot de passe » (identifiant, mot de passe actuel, nouveau)
                                         → enregistré au poste, empreinte synchronisée vers la mère
```

- Code : `ServiceIdentifiants.poserCodeAppairage`, `_premiereConnexion` (dans `verifier`), `consommerCodeAppairage` (`apps/poste/lib/core/identifiants.dart`) ; règle `uaIssueCode` (domaine) ; écran `EcranConnexion` (`apps/poste/lib/modules/auth/acc_ecrans.dart`) ; rattachement `ServiceInstallation.rejoindre` ; un poste attribué est « connectable » dès que la fiche de U est arrivée et que le code attend (`comptesConnectables`).
- Refus nommés (code, motif, geste ; tentative écrite, RG-12) : `CODE_APPAIRAGE_INVALIDE` (autre saisie sans mot de passe défini, trois échecs puis verrou, comme un mot de passe), `CODE_DEJA_UTILISE`, `MOT_DE_PASSE_FAIBLE`, `COMPTE_REVOQUE`, `POSTE_ATTRIBUE_A_UN_AUTRE` (règle `uaRefus`). Le code est valable UNE fois : il est consommé quand le mot de passe est défini (un mot de passe refusé ne le consomme pas).
- « **Changer mon mot de passe** » : lien ajouté au menu du profil (barre supérieure) vers l'écran d'accès de changement (identifiant, mot de passe actuel vérifié, politique) ; titre « Changer mon mot de passe » quand une session est ouverte, retour à l'accueil du rôle. « Mon compte » n'est ouvert qu'à l'administrateur, la DA et la Direction (matrice engendrée, non modifiée) : le lien sert tous les profils.
- La clé locale du poste (DPAPI) chiffre la base où vivent l'empreinte du mot de passe et celle du code ; rien n'est écrit en clair, ni au journal d'audit, ni aux tentatives, ni aux notifications.

## 3. Le mobile attribué

- La **bienvenue** chiffrée de la mère porte l'identité attribuée (id, nom, rôle, agent rattaché, fonction, libellé ; jamais une empreinte) ; un changement d'attribution à la console envoie un message `attribution` (`packages/sync_dart/lib/src/pont.dart`, `mere.dart`, `mobile.dart`).
- Au pairage, le téléphone garde l'**empreinte PBKDF2** du code (`EmpreinteCode`, `apps/mobile/lib/moteur/moteur_mobile.dart`). Téléphone attribué : la première ouverture demande le **code d'appairage**, puis la définition du **mot de passe local** (politique de la clinique) qui **remplace le code PIN** (`CoffreMotDePasseSecurise`, coffre du système, trois essais puis 30 s de blocage) ; les ouvertures suivantes demandent ce mot de passe. Téléphone non attribué : le code PIN, inchangé. Écrans : `apps/mobile/lib/ui/premiere_connexion.dart`, garde `GardeVerrou` (`ui/pin.dart`).
- La première connexion part à la mère par un message chiffré `premiere_connexion` (sa date seule) : la mère la date, met « mot de passe défini » à Oui et notifie. Le mot de passe du téléphone ne quitte jamais le téléphone.
- Les gestes du téléphone (soins faits, administrations, demandes) sont signés **au nom de l'utilisateur attribué** (`agent`). La mère fixe le compte attribué sur le dépôt (`utilisateurAppareil`, `mobDepotServiceNormaliser`) : l'**exécutant** d'une administration est le soignant rattaché à ce compte (dossier du personnel, sinon son nom), plus le nom saisi à l'appairage ; sans rattachement, refus `AGENT_NON_RATTACHE`. `EXECUTANT_INCONNU` reste pour un téléphone non attribué (`apps/poste/lib/donnees/execution_service_poste.dart`).

## 4. Tableau de la mère

Colonnes « Première connexion » (date, ou « pas encore ») et « Mot de passe défini » (Oui / Non) pour un appareil attribué ; « — » pour un poste partagé (`GET /admin/etat` : `premiere_connexion`, `mdp_defini` ; `mra_supervision.dart`). Notification « Première connexion : « appareil » » / « Première connexion de X… » (`appEvtPremiereConnexion`, `appNotification`).

## 5. Preuves

- Domaine : `packages/domaine/test/utilisateur_attribue_test.dart` (9), `appairage_crud_test.dart`, `roles_en_dur_global_test.dart`, `gestes_reserves_test.dart` : verts.
- **Bout en bout, vraie mère et deux fileuls attribués** : `packages/sync_dart/test/utilisateur_attribue_mere_test.dart` (4) : inspection de la base de chaque fileul (A ne détient que USR002, B que USR003, le poste partagé tous les comptes mais la seule empreinte d'USR001) ; flux d'un poste ancien filtré à la source ; empreinte d'un autre compte refusée, première connexion datée et notifiée une fois, plus récente gardée, compte révoqué refusé et retiré ; changement d'attribution et compte modifié à la mère ; refus à l'arrivée d'une fiche étrangère.
- **Relais Laravel réel** (`php -S`, port libre) : `appairage_e2e_relais_test.dart` « APPAIRAGE ATTRIBUÉ » : le téléphone reçoit son identité attribuée, sa première connexion est relevée par la mère PAR LE RELAIS, le poste attribué ne reçoit pas le compte du téléphone.
- Suite `packages/sync_dart` (hors e2e relais) : 259 verts, un échec aléatoire préexistant (`export_portable_test`, vert seul).
- Poste : `premiere_connexion_poste_test.dart` (4, dont l'écran complet), `mon_service_mere_test.dart` (exécutant attribué), `acces_test`, `barre_gestes_test`, `configuration_sync_test`, `mra_ecrans_test`, `session_poste_attribue_test`, `installation_ecrans_test`, `fileul_miroir_vide_test`, `bout_en_bout_test`, `messages_supprimes_test` : 182 verts ; `rg_non_affiche_test` rouge sur `packages/domaine/lib/src/rh/remuneration.dart` (autre lot, sans lien).
- Mobile : `utilisateur_attribue_mobile_test.dart` (3) ; suite complète du mobile : 150 verts, `mobile_test` « appairage refusé par la mère » rouge (attend le code brut `code_invalide`, alors que l'écran dit la phrase en français depuis le lot de l'appairage ; sans lien).
- Cliquets : `controle-identite` 0, `inventaire-en-dur` conforme aux plafonds (non modifiés).
- Captures : `docs/modifications/captures-direction-2026-11-24/156-premiere-connexion-definir-mot-de-passe.png`, `156-changer-mon-mot-de-passe.png`, `156-mobile-premiere-connexion.png` (icône Material non chargée dans le rendu de test).

## 6. Limites (non vérifié ou tranché à valider)

- Non relancé : installateur Windows réel, poste fileul réel, téléphone réel (APK), PostgreSQL de la mère (colonnes `premiere_connexion`, `mdp_defini` ajoutées par `ALTER TABLE`, éprouvées sur SQLite), suite complète du poste, banc `banc:cible`.
- **Changement d'attribution** : le nouvel utilisateur d'un poste n'a pas de code (le code était celui du précédent) ; il se connecte avec un mot de passe défini à la mère (provisoire, à changer), ou le poste est réappairé avec un nouveau code. À trancher si la Direction veut un « code de première connexion » réémis sans réappairage.
- Poste partagé : l'exclusion des empreintes des comptes attribués à un autre poste est **tranchée ici** (proposition à valider) ; elle ne porte pas sur les comptes attribués à un téléphone.
- Un téléphone appairé AVANT ce lot n'a pas l'empreinte de son code : il garde le code PIN jusqu'à un réappairage.
- La « plus récente » des empreintes est celle que la mère reçoit en dernier (ordre de son journal, horodatage de la mère) : deux changements hors ligne sur deux appareils du même compte ne sont pas arbitrés autrement.
