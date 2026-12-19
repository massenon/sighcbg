# Demande d'accès simplifiée et relance (24/11/2026)

Source qui fait foi : `docs/prd/DECISIONS-2026-11-21.md`, « Demandes du 24/11/2026 (demande d'accès : formulaire, relance, notes retirées ; images 159 à 161) ». Branche `tr-t51`. Suite de `demande-acces-fileul-24-11.md`.

## 1. Ce qui change

**Notes retirées (images 159 et 160).** Les deux notes de « Rejoindre une clinique » (code seul ; code et clé par le relais) sont supprimées de l'écran et du manuel utilisateur ; elles entrent au cliquet `messages_supprimes_test` (avec les aides des deux champs retirés). Texte seul : les règles du code restent.

**Formulaire « Demander l'accès » (image 161).** Les champs « Adresse de la clinique » et « Empreinte de la clinique (facultatif) » et leurs aides sont retirés. L'adresse vient de la **configuration de la clinique** (`apps/poste/lib/core/config_clinique.dart`), fichier `config-clinique.json` lu au démarrage : dossier des données du poste d'abord, puis dossier de l'exécutable. Contenu : `relais` (adresse du relais web), facultativement `mere` (adresse de la mère en réseau local, utilisée à défaut de relais) et `empreinte` (empreinte publique de la clinique). Écrit par :

- l'**installateur** (`apps/poste/installer/sigh_poste.iss`) : page « Adresse du relais web de la clinique » (vide par défaut, contrôle `https://…`), ou `/RELAIS=https://…` en silencieux, dans `{app}\config-clinique.json` ; vide, un fichier existant est gardé ;
- l'**activation de la mère** : l'adresse du relais saisie ;
- le **rattachement** d'un poste : la mère publie son relais et son empreinte (`GET /acces/cle` rend désormais `relais`), le poste les range dans son dossier de données.

Configuration absente : aucun champ, le message « Ce poste n'a pas encore l'adresse de la clinique : demandez-la à l'administrateur ou utilisez un code d'appairage » et un lien replié « Saisir l'adresse manuellement ». Sans adresse, refus nommé `ADRESSE_CLINIQUE_ABSENTE`. L'empreinte connue est vérifiée en silence (`CLINIQUE_NON_RECONNUE`).

**Rôles proposés.** Aucun rôle qui détient `gerer_appairage` ou `systeme_administrer` (`daRoleReserveSysteme`, matrice en force, jamais un nom écrit) n'est proposé à la demande ; la mère le revérifie au dépôt (`rolesDemandables`, `ROLE_NON_PROPOSE`). Ces rôles restent **accordables** à l'approbation (geste `approuver_acces_eleve` et confirmation renforcée, inchangés). Conséquence avec les droits d'origine : l'administrateur système, la Direction (qui gère l'appairage) et la DAF (qui administre le système) ne se demandent plus ; ils s'accordent à la mère. Une fiche de rôle qui retire ces gestes rend le rôle demandable.

**Parcours de bout en bout.** Poste neuf → demande → approbation à la mère → rattachement sans code → première synchronisation (son compte, empreinte du mot de passe choisi) : éprouvé par `demande_acces_e2e_test.dart` (vraie mère, vrai fileul). Seul ajout nécessaire : la configuration de la clinique apprise au rattachement.

**Relance.**
- *Poste demandeur* : « Relancer l'administrateur » (écran « En attente de rattachement », demande en attente), au plus une fois par délai réglé, contrôlé au poste puis à la mère (`RELANCE_TROP_RAPPROCHEE`, « prochaine relance possible dans N min ») ; « Dernière relance » affichée ; état en attente, approuvée, refusée avec motif. La mère écrit `demande_acces_relancee` au journal d'appairage, qui devient une notification haute à la cloche des gestionnaires de l'appairage.
- *Mère* : bouton de la barre supérieure (icône, pastille du nombre de demandes en attente) qui ouvre « Demandes d'accès », absent sans `gerer_appairage` ou sans demande ; alerte modale du kit (`afficherModale`) « N demandes d'accès attendent votre décision », « Voir les demandes » / « Plus tard », à l'ouverture de session (après la modale d'arrivée) puis à intervalle réglé, jamais bloquante (`SuiviDemandesAcces`, `apps/poste/lib/mere/suivi_demandes_acces.dart`).

**Réglages datés** (famille « mere », valeurs proposées, à valider) : `mere.relanceDemandeAccesMinutes` (30, 5 à 1440), `mere.rappelDemandesAccesMinutes` (60, 5 à 1440), `mere.rappelDemandesAccesReportMinutes` (120, 5 à 1440).

## 2. Preuves

- Domaine : `demande_acces_test.dart` (+3 : rôles demandables dérivés et réglables, relance limitée, rappel), `roles_en_dur_global_test`, `gestes_reserves_test`, `appairage_crud_test`, `parametres_test`, `seuils_clinique_test` verts.
- Bout en bout : `packages/sync_dart/test/demande_acces_e2e_test.dart` (4) : rôle système refusé au dépôt puis accordé à l'approbation ; RELANCE (trop tôt refusée sans notification, puis notifiée, puis de nouveau refusée ; demande tranchée : `DEMANDE_CLOSE`, motif lu) ; la mère publie son relais, empreinte erronée refusée. Mutation : contrôle du délai retiré à la mère, l'essai rougit.
- Poste : `demande_acces_relance_test.dart` (8 : rôles sans rôle système, configuration lue et écrite, formulaire sans les deux champs, configuration absente, relance, pastille et rappel, « Plus tard », absence sans demande ou sans geste) ; `demande_acces_ecrans_test.dart` mis à jour ; non-régression ciblée (messages supprimés, modaux, RG non affiché, cartes uniformes, coque, installation, console de la mère, synchronisation, modale de notification, parité).
- Installateur : compilé par ISCC 6 avec un exécutable factice (aucune exécution).
- Cliquets : `controle-identite` 0, `inventaire-en-dur` conforme (plafonds inchangés).
- Captures : `captures-direction-2026-11-24/161-demande-acces-formulaire-simplifie.png`, `161-demande-acces-sans-configuration.png`, `161-demande-acces-relance.png`, `161-mere-rappel-demandes-acces.png`.
- Manuels sources : `utilisateur/manuel.html`, `admin/ch-poste-mere.html`, `admin/ch-installation-logiciel.html` (PDF non régénérés).

## 3. Ce qui n'est pas vérifié

Installateur exécuté sur un vrai Windows (page, `/RELAIS=`, droits d'écriture de `{app}`) ; dépôt et relance **par le relais** (routes Laravel en cours, `tr-t50`) : une configuration qui ne contient que le relais attend ces routes ; suite complète du poste ; `banc:cible` ; PostgreSQL (colonne `relance_le`).
