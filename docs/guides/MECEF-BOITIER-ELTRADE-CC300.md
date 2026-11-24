# Boîtier MECeF ELTRADE CC300 : ce qu'il faut obtenir du fournisseur

La Direction de Baguidi a indiqué le 16/11/2026 que son boîtier MECeF est un **ELTRADE CC300** (`docs/prd/DECISIONS-16-11-ASSISTANT-AI-AK.md`), et le 24/11/2026 qu'il se **connecte en USB** (`docs/prd/DECISIONS-2026-11-21.md`, « Décisions du 24/11/2026 »). Le dépôt ne contient rien d'autre sur ce boîtier : ni manuel, ni fiche technique, ni protocole officiel, ni pilote officiel, ni simulateur. Les recherches du 24/11/2026 (`MECEF-ELTRADE-CC300-RECHERCHES-24-11.md`) n'ont trouvé qu'un pilote **non officiel** (2021) qui expose un boîtier en HTTP local.

## Connexion USB : ce qui est connu, ce que fait le logiciel (24/11/2026)

**Connu** : le boîtier se branche en USB (Direction). **Non connu** (aucune source officielle publique) : les identifiants USB (VID/PID), la classe du périphérique, le pilote Windows du constructeur, la nature de ce que crée ce pilote (port série virtuel COM, service HTTP local, ou autre), le débit et les paramètres série, le jeu de commandes, les trames, les codes de retour. Rien de cela n'est écrit dans le code.

Le logiciel prépare deux **voies** de liaison, au choix de l'installateur (réglage `mecef.boitier.voie`, défaut « Non réglée ») :

| Voie | Hypothèse | Réglages (datés, famille `mecef`, droit `reglage_mecef`) | Ce que fait « Tester le boîtier » |
|---|---|---|---|
| Pilote local | un pilote expose le boîtier USB en HTTP sur le poste | `mecef.boitier.adresseLocale` (semé `http://localhost:38917`, adresse du pilote non officiel, **à valider**) ; `mecef.boitier.cheminTest` (semé `/check`, route du pilote non officiel, **à valider**) | un GET sur la route de contrôle ; 200 = branché, 503 = non branché (comportement du pilote non officiel) ; seule une adresse de boucle locale est acceptée |
| Port série virtuel | le pilote USB du constructeur crée un port COM | `mecef.boitier.portSerie` (semé vide : **à relever**) | vérifie que le port existe (table `SERIALCOMM` du registre sous Windows, `/dev/ttyACM*` et `/dev/ttyUSB*` sous Linux) ; **n'écrit rien sur le port** (aucune commande publiée) |

Commun : `mecef.boitier.delaiReponseSecondes` (semé 10 s, borné par le registre, **valeur d'attente à valider**).

États nommés du test (code, motif, geste ; chaque essai est gardé au journal, entité `BoitierMecef`) : `BOITIER_BRANCHE`, `BOITIER_DEBRANCHE`, `BOITIER_PORT_INTROUVABLE`, `BOITIER_SANS_REPONSE`, `BOITIER_REPONSE_INATTENDUE`, `BOITIER_PROTOCOLE_NON_DOCUMENTE` (port présent, boîtier non interrogé), et pour un réglage absent ou invalide `BOITIER_LIAISON_NON_REGLEE` / `BOITIER_REGLAGE_INVALIDE`.

**L'émission n'est pas branchée.** Quelle que soit la voie et l'état du boîtier, une vente encaissée reste « en attente de certification » (`MECEF_NON_CONFIGURE`, le motif nomme la liaison réglée) et ne reçoit aucun numéro ; elle se retransmettra quand l'adaptateur sera livré. Code : `packages/domaine/lib/src/mecef/boitier_usb.dart` (réglages, test, `AdaptateurBoitierUsb`), `apps/poste/lib/donnees/boitier_usb_poste.dart` (sonde `dart:io`, journal), carte « Liaison USB du boîtier » de « Configuration fiscale ». Essais sur un faux boîtier : `packages/domaine/test/mecef_boitier_usb_test.dart`, `apps/poste/test/mecef_boitier_usb_poste_test.dart`.

Limite : les réglages sont de **clinique** (un seul boîtier supposé). Si plusieurs postes de caisse ont chacun leur boîtier, il faudra un réglage par poste.

## À demander au distributeur / à relever sur place

À demander au **distributeur agréé** (ou à ELTRADE) :

1. Le **pilote Windows officiel** du CC300 et ce qu'il crée : port série virtuel (COM), service HTTP local (adresse, port, routes), ou bibliothèque (DLL).
2. Le **manuel d'intégration éditeur** : jeu de commandes (ouvrir, ajouter une ligne, totaliser, clôturer une facture ; avoir ; duplicata ; état ; compteurs), format des trames, paramètres série (débit, parité, bits, contrôle de flux) si port série, codes de retour et d'erreur.
3. Un **boîtier de test ou un simulateur**, pour éprouver l'adaptateur sans émettre de vraies factures normalisées.
4. L'**agrément DGI** du CC300 (unité de facturation « UF » ou module « MCF » ?), la **procédure d'homologation** du logiciel de caisse qui le pilote, et la liste des mentions obligatoires sur le ticket (code MECeF, compteurs, NIM, QR).
5. La conduite en cas de **coupure** (USB débranché ou courant coupé pendant une émission) : reprise sans doublon fiscal, mémoire pleine, réglage de l'horloge.
6. Le contact de **support** et les conditions (nombre de boîtiers, postes rattachés).

À **relever sur place**, boîtier branché au poste de caisse :

1. Les identifiants matériels **VID/PID** (Gestionnaire de périphériques › propriétés › Détails › « ID du matériel »), le nom du périphérique et la version du pilote.
2. Le **port COM** créé, s'il y en a un (rubrique « Ports (COM et LPT) ») — ou l'**adresse locale** du service du pilote, s'il y en a un.
3. Le résultat de **« Tester le boîtier »** pour la voie retenue (l'essai est au journal), et le délai de réponse observé.
4. Le numéro de série du boîtier, son **NIM**, et la version de son micrologiciel, tels que le boîtier ou son pilote les affichent.

## Ce que fait le logiciel aujourd'hui

- Le **modèle** est un réglage de clinique : la clé `mecef.modeleBoitier` (famille `mecef`) du registre des paramètres. Il est semé à « ELTRADE CC300 », il est versionné par date, et seule la mère l'écrit (famille R, jamais envoyé vers un téléphone). Le droit « configuration MECeF » (`reglage_mecef`) permet de le changer depuis « Configuration fiscale » ou depuis les Paramètres.
- Le modèle est affiché sur l'écran de configuration MECeF. Il est porté sur la pièce (`modeleBoitierMecef`) et au journal MECeF, aux mêmes endroits que le mode (`modeMecef`), à chaque tentative faite en mode « Boîtier physique ».
- **L'adaptateur reste non configuré.** L'écran le dit : « adaptateur ELTRADE CC300 : intégration à fournir par l'éditeur du boîtier ». Une vente est encaissée, puis reste en attente de certification avec le refus `MECEF_NON_CONFIGURE`. Le poste ne fabrique aucun numéro fiscal et n'envoie aucune requête réseau.
- Le point d'extension existe déjà : l'interface `AdaptateurMecef` (`packages/domaine/lib/src/mecef/mode.dart`). L'adaptateur réel du boîtier l'implémentera (lot M3).
- L'écran « Configuration fiscale » (section « Mode de certification ») dit, pour chacun des deux modes, ce qui est **prêt** au poste et ce qui **manque** (écart E3760) ; le mode retenu est marqué et les deux restent « Non configuré ».
- L'**imprimante de caisse** est un réglage de clinique distinct (modèle, largeur du papier, interface ; famille `mecef`, même droit `reglage_mecef`). Aucun modèle n'est fourni pour Baguidi : modèle et interface s'affichent « à renseigner », à valider ; la largeur est semée à 80 mm et sert l'aperçu et le PDF du ticket de caisse. Aucun pilote d'impression n'est branché (écarts E3761, E3762). **Depuis le 17/11/2026 (E4005), le boîtier ELTRADE CC300 est à la fois le MECeF et l'imprimante de caisse (ticket 80 mm)** : le réglage « intégrée au boîtier » (oui par défaut) fait lire à l'imprimante le modèle du boîtier, sans ressaisie ; décoché, la clinique décrit une imprimante distincte.
- La **facture d'un patient** est normalisée sans acheteur ni AIB (décision du 16/11/2026, écarts E3770 à E3776) : la demande de certification d'une facture patient ne portera ni IFU ni nom d'acheteur, et un AIB nul.

## Ce qu'il faut obtenir du fournisseur (ou de l'éditeur) du boîtier

Rien de ce qui suit n'est affirmé ici. Ce sont les questions à poser, reprises de l'ADR-0003 (« Le boîtier MECeF : ce qu'il change ») et appliquées au CC300.

1. **Le manuel d'intégration du CC300** : la documentation destinée aux éditeurs de logiciels de caisse, et non le manuel de l'utilisateur final.
2. **L'interface physique et le pilote** : série, USB (avec ou sans port série virtuel) ou réseau ; paramètres de liaison ; pilote à installer sous Windows.
3. **Le protocole** : format des trames ou des commandes ; jeu de commandes pour ouvrir une facture, y ajouter une ligne, la totaliser, la clôturer, émettre un avoir et réimprimer un duplicata ; codes de retour et codes d'erreur.
4. **Un kit de développement et un simulateur** (logiciel ou boîtier de test), pour éprouver l'adaptateur sans émettre de vraies factures normalisées.
5. **Le certificat, ou l'agrément DGI, du modèle et de son intégration** : la liste des mentions obligatoires sur la facture normalisée (code MECeF, compteurs, signature, QR code éventuel) et leur format d'impression.
6. **Le comportement hors ligne** : capacité de la mémoire (nombre de factures, nombre de jours), qui transmet à la DGI, quand, et ce qui se passe quand la mémoire est pleine.
7. **Les incidents** : coupure de courant ou de liaison pendant une émission, panne de papier, reprise sans doublon fiscal, réglage de l'horloge.
8. **L'organisation** : nombre de boîtiers prévus et postes de caisse rattachés à chacun ; contact technique et conditions de support.

## Ce qui ne change pas tant que ces pièces manquent

- Aucun numéro n'est simulé comme fiscal. La retransmission d'une vente en attente ne consomme pas l'unique essai du caissier.
- Le mode « e-MECeF » reste « non configuré : dossier d'interface DGI requis ».
- Brancher l'adaptateur réel rendra l'émission asynchrone : `normaliserVente` devra le devenir (lot M3, déjà signalé dans le code).
