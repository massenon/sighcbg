# Boîtier MECeF en USB : liaison réglable, « Tester le boîtier », journal des essais (24/11/2026)

Source : `docs/prd/DECISIONS-2026-11-21.md`, « Décisions du 24/11/2026 (boîtier en USB, pastille, tests, installateur avec OCR) » : le boîtier ELTRADE CC300 se branche en USB ; l'adaptateur passe par un port série virtuel ou un pilote local ; l'adresse ou le port se règlent à l'installation, jamais en dur. Règle suivie : aucune spécification officielle du CC300 n'est publique ; rien n'est inventé (ni VID/PID, ni débit, ni commande, ni trame).

## 1. État de l'adaptateur avant ce lot

- **Boîtier physique** (`mecef.mode = boitier`, défaut) : `AdaptateurNonConfigure` ; la vente est encaissée puis reste « en attente de certification » (`MECEF_NON_CONFIGURE`), le modèle réglé (`mecef.modeleBoitier`, « ELTRADE CC300 ») est porté sur la pièce et au journal. Aucun réglage de liaison, aucune requête.
- **e-MECeF** (service en ligne de la DGI par jeton) : contrat `AdaptateurMecefDgi` et squelette `AdaptateurMecefEmcfRest` (transport injecté, désactivé par défaut, jamais éprouvé contre la DGI) ; l'orchestration du poste utilise encore `AdaptateurNonConfigure` (« dossier d'interface DGI requis »).
- **Simulateur** : `AdaptateurMecefSimule` (valeurs préfixées `SIMULATION-`), réservé aux essais.
- **Pilote HTTP non officiel** (`http://localhost:38917`) : documenté par les recherches du 24/11/2026, jamais codé.

## 2. Ce qui change

- Domaine, `packages/domaine/lib/src/mecef/boitier_usb.dart` : réglages `ReglagesBoitierUsb` (voie `non_reglee` | `pilote_local` | `port_serie`, adresse locale, route de contrôle, port série, délai), refus nommés de réglage (`BOITIER_LIAISON_NON_REGLEE`, `BOITIER_REGLAGE_INVALIDE` : adresse absente, illisible ou non locale, route invalide, port absent ou illisible) ; `testerBoitier` (sonde injectée) rend un état nommé : `BOITIER_BRANCHE`, `BOITIER_DEBRANCHE`, `BOITIER_PORT_INTROUVABLE`, `BOITIER_SANS_REPONSE`, `BOITIER_REPONSE_INATTENDUE`, `BOITIER_PROTOCOLE_NON_DOCUMENTE` ; `AdaptateurBoitierUsb` (hérite de l'adaptateur non configuré : jamais de numéro ; synchrone il refuse `MECEF_NON_CONFIGURE` en nommant la liaison ; `emettre` interroge d'abord le boîtier et rend l'état nommé s'il ne répond pas) ; `adaptateurPourModeEtLiaison`.
- Registre (`definitions.dart`) : cinq réglages de clinique, famille `mecef`, datés, sources « à valider » : `mecef.boitier.voie` (défaut « Non réglée »), `mecef.boitier.adresseLocale` (semé à l'adresse du pilote non officiel), `mecef.boitier.cheminTest` (semé à sa route), `mecef.boitier.portSerie` (vide), `mecef.boitier.delaiReponseSecondes` (10 s, valeur d'attente ; bornes strictes du registre).
- Poste, `apps/poste/lib/donnees/boitier_usb_poste.dart` : lecture des réglages, sonde `dart:io` (GET local ; connexion refusée = introuvable, délai = pas de réponse ; ports série lus dans la table `SERIALCOMM` du registre Windows ou `/dev/ttyACM*`, `/dev/ttyUSB*` sous Linux, sans rien écrire sur un port), `essayerBoitier` (l'essai est journalisé : action « Test du boîtier », entité `BoitierMecef`, code, voie, cible, durée, détail tronqué), `essaisBoitier`. `adaptateurDuPoste` prend l'adaptateur USB quand une liaison est réglée ; sans liaison, rien ne change.
- Écran « Configuration fiscale », carte « Liaison USB du boîtier » : voie, adresse, route, port, délai ; « Détecter les ports » et « Choisir COMn » ; « Enregistrer la liaison » (mère, droit `reglage_mecef`) ; « Tester le boîtier » (même droit, aussi sur le poste de caisse rattaché : le test ne règle rien) ; dernier essai et nombre d'essais au journal. Sans le droit, les commandes sont absentes. Aucun nom de rôle écrit.
- Aucune facture bloquée : la normalisation reste synchrone ; avec ou sans boîtier qui répond, la vente encaissée reste « en attente de certification », sans numéro, et se retransmet sans doublon.

## 3. Vérifications

- `packages/domaine` : `dart test test/mecef_boitier_usb_test.dart` (15 cas sur une fausse sonde : réglages, branché, débranché, introuvable, pas de réponse, réponse invalide, série présente ou absente, adaptateur et reprise) ; cibles `valeurs_en_dur_cliquet`, `gestes_reserves`, `roles_en_dur_global`, `parametres*`, `mecef_boitier`, `mecef_mode` : vertes ; suite complète du domaine : verte hormis le cliquet G, corrigé ensuite.
- `apps/poste` : `flutter test test/mecef_boitier_usb_poste_test.dart` (8 cas : faux pilote HTTP local réel sur la boucle locale — branché, débranché, pas de réponse, réponse invalide, rien n'écoute, reprise —, débranché en cours de facture, adresse non locale refusée, faux port série injecté, détection Windows, écran avec et sans le droit) ; plus `mecef_boitier_poste`, `mecef`, `mecef_acheteur`, `m8_mecef_bascule`, `messages_supprimes`, `rg_non_affiche`, `parametres_poste`, `export_tableau_poste`, `fiscal_confirmer_poste`, `m13`, `m8_avoirs`, `barre_gestes` : verts. Suite complète du poste NON lancée (consigne).
- Mutations de preuve : 503 traité comme « prêt » et numéro rendu par l'adaptateur quand le boîtier répond → 2 échecs au domaine ; essai non journalisé en cas d'échec → 2 échecs au poste.
- Cliquets : `controle-identite` 0 ; `inventaire-en-dur --cliquet --famille=A,B,C,D,E,G,H` conforme, fichier des plafonds inchangé.

## 4. Limites

- Non éprouvé sur un vrai CC300 ni sur son pilote officiel : la voie réelle (COM, HTTP local ou autre) reste à relever ; la voie série ne fait que constater la présence du port.
- Sous Windows, une connexion refusée sur la boucle locale n'est dite qu'après environ deux secondes : avec un délai réglé plus court, l'état rendu est « pas de réponse ».
- Réglages de clinique : un seul boîtier supposé ; plusieurs postes de caisse avec chacun leur boîtier demanderaient un réglage par poste.
- Manuel administrateur : source mise à jour (`docs/manuels/src/admin/ch-installation-logiciel.html`, § 1.8), PDF non régénérés.
- À relever et à demander : `docs/guides/MECEF-BOITIER-ELTRADE-CC300.md`, « À demander au distributeur / à relever sur place ».
