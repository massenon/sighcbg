# Réseau : port de la mère réglable, règle de pare-feu, démarrage automatique (25/11/2026, `tr-t76`)

Source : `docs/prd/DECISIONS-2026-11-21.md`, section « Décisions du 25/11/2026 (réseau : port réglable, pare-feu, démarrage automatique) » (elle fait foi). Constats de départ : `docs/modifications/reseau-local-tableaux-de-bord-25-11.md` (port 9000 en dur dans `main.dart`, aucune règle de pare-feu posée, pas de démarrage automatique).

## 1. Port de la mère réglable

| Point | Ce qui est fait | Où |
|---|---|---|
| Lecture | Le port se lit de `config-clinique.json`, clé `port` (lecture sûre comme `relais`, `mere`, `empreinte` : entier ou chiffres de 1024 à 65535, sinon ignoré), sinon `portMereParDefaut` (9000). Le dossier des données est lu avant celui du programme, mais le port n’est **jamais recopié** au dossier des données : l’installation en reste la seule source (une réinstallation qui change le port est suivie). | `apps/poste/lib/core/port_mere.dart`, `core/config_clinique.dart` |
| En service | `PortMerePoste` (résolu par `ConfigCliniquePoste.charger`) alimente `ConfigMere.port`, l’activation, et toutes les adresses locales de `main.dart` (console, transports, hors site, scans, mise à jour) ; `SIGH_MERE` reste une surcharge de développement. Plus aucun `9000` dans le code de `main.dart`. | `apps/poste/lib/main.dart` |
| Port invalide | Valeur ignorée, défaut appliqué, refus nommé `PORT_INVALIDE` (code, motif, geste) à l’écran « Réseau local » et au journal technique (niveau avertissement, source `reseau`) une fois le service en marche. | `port_mere.dart`, `mere/activation.dart` (`demarrerServiceMereNomme`) |
| Port occupé | Au démarrage d’une mère activée : refus nommé `PORT_OCCUPE` **rendu, jamais levé** (le poste reste utilisable en autonome), écrit au journal technique (niveau erreur, source `reseau`), dit à l’écran ; le service est **relancé chaque minute** jusqu’au succès (`relancerServiceMere`), le refus se lève alors. À l’activation : `service_non_demarre` dont le motif nomme `PORT_OCCUPE`, avec le geste. | `mere/activation.dart` (`ServiceMereLocal.demarrer`), `main.dart` |
| Écran « Réseau local » | Indicateur **Port** : le port réellement utilisé, avec sa source en indice (« réglé par l’installation » ou « par défaut, à valider ») ; le refus du port en note rouge (`reseau:refus-port`) ; la commande de pare-feu porte le nom de la règle posée par l’installateur. L’écran « Service et démarrage » montre aussi la source. | `modules/mere/mrc_plateforme.dart`, `mrc_sources.dart` |
| Fileuls | Rien à régler : l’adresse de la mère contient le port (`http://ip:port`) ; `config-clinique.json` accepte `mere` avec port (test). Messages d’adresse invalide : « avec le port de la mère (9000 par défaut) ». | `core/service_installation.dart`, `core/demande_acces_poste.dart` |
| Inventaire en dur | Le défaut 9000 et les bornes 1024/65535 sont une **graine déclarée** : deux entrées `ECARTES` (familles C et B, `core/port_mere.dart`, motif daté) ; le fichier des plafonds n’est pas touché. | `tools/baguidi/inventaire-en-dur.mjs` |

## 2. Installateur (Inno Setup)

- Page **Rôle de ce poste** (poste mère / poste fileul ; `/MERE=1` en silencieux, fileul par défaut, réponse reprise à la mise à jour par `GetPreviousData`).
- Page **Port du service de la mère** (poste mère seulement) : défaut 9000, refus `PORT_INVALIDE` hors de 1024 à 65535 ; `/PORT=N` ; en silencieux un port invalide arrête l’installation en le nommant. Le port est écrit dans `{app}\config-clinique.json` à côté du relais (`{"relais": …, "port": N}`).
- Case **Autoriser les autres postes de la clinique à joindre cette mère** (cochée, poste mère seulement ; `/PAREFEU=0`) : `netsh advfirewall firewall add rule name="SIGH-CBG, poste mère (port N)" dir=in action=allow protocol=TCP localport=N profile=private`, précédée du retrait d’une règle du même nom et de celle de l’ancien port. Posée par `Exec` dans `[Code]` (et non `[Run]`) pour lire le code de retour.
- Case **Démarrer la mère automatiquement à l’ouverture de session** (cochée, poste mère seulement ; `/DEMARRAGE=0`) : tâche planifiée **« SIGH-CBG, poste mère »** posée par `Register-ScheduledTask` (PowerShell) : déclencheur à l’ouverture de session du compte qui installe, action `sigh_poste.exe --reduit`, relance 3 fois toutes les minutes, sans limite de durée, `RunLevel Limited`, une seule instance.
- Un échec de pose (règle ou tâche) **n’arrête pas** l’installation : message en fin d’installation (`ssDone`) et ligne au journal de l’installateur.
- `[UninstallRun]` : `netsh … delete rule name="SIGH-CBG, poste mère (port N)"` (port substitué à l’installation) et `schtasks /Delete /TN "SIGH-CBG, poste mère" /F`.
- Le script reste en ASCII pour les chaînes nouvelles (l’accent de « mère » est écrit `#$00E8`) et en CRLF. **Compilé** par `ISCC` (Inno Setup 6) dans un dossier jetable avec un exécutable factice : compilation réussie ; avertissement assumé sur l’absence de `RunOnceId` (chaque installation enregistre la suppression de sa propre règle). L’installateur produit n’a **pas** été exécuté.
- `build_windows.bat` inchangé (rien à transmettre au moment de la construction).

## 3. Démarrage automatique de la mère

- Argument `--reduit` (ou `--minimise`, casse indifférente) : `main(List<String> arguments)` ; la fenêtre est maximisée puis réduite (restaurée, elle revient maximisée) ; ni les droits ni la session ne changent (la connexion reste exigée). Le runner Windows transmet déjà la ligne de commande (`set_dart_entrypoint_arguments`). `core/lancement_poste.dart`.
- Une mère **déjà activée** démarre son service au lancement **sans l’assistant** (test : relais relu de sa base, aucun appel au relais) ; après une coupure, la tâche relance le logiciel, et le logiciel relance le service si le port est encore tenu.
- L’écran « Service et démarrage » dit « À l’ouverture de session (lancé réduit) » quand le logiciel a été lancé par la tâche ; sinon « non disponible » avec le motif (l’écran n’interroge pas la tâche : aucune commande système lancée par un écran).
- **Le vrai service Windows reste un chantier de réserve.** Périmètre : la mère en mode `SIGH_MODE=mere` **sans fenêtre** (processus de service, démarré avant toute ouverture de session), **sans écran de connexion**, journal technique écrit **dans un fichier** (en plus de la base), arrêt propre sur ordre du gestionnaire de services, compte de service dédié ; la console d’administration resterait le logiciel avec fenêtre, sur la même machine ou un autre poste. Non fait, non chiffré.

## 4. Manuels (sources ; PDF non régénérés)

- `admin/ch-reseau-local.html` : 2.2 (session et démarrage automatique), 2.4 (rôle, page du port, cases, paramètres silencieux, encadré « Le port de la mère se règle à l’installation »), 2.5 (port et source), 2.6 réécrit (règle posée par l’installateur, `Get-NetFirewallRule`, pose à la main), 2.8, 2.11 (`PORT_OCCUPE`, `PORT_INVALIDE`), nouveau **2.13 Démarrer la mère seule** (tâche, netplwiz avec la réserve de sécurité : compte de service sans droits d’administration, local fermé à clé ; onduleur et reprise au retour du courant ; heures d’activité de Windows Update ; test par redémarrage du serveur ; encadré du chantier de réserve).
- `admin/ch-installation-logiciel.html` (1.4, 1.6, 1.7, 1.9), `admin/ch-poste-mere.html`, `admin/ch-annexes.html`, `admin/manuel.html`, `utilisateur/manuel.html`, `admin/references.json` : « 9000 » devient « le port de la mère (9000 par défaut) » ; l’aide du paramètre `sync.cheminFileul` (domaine) aussi.
- **Avant la prochaine génération des PDF** : refaire la capture `mere-111-reseau` (indice de source du port, nouveau nom de la règle de pare-feu).

## 5. Tests

- `apps/poste/test/port_mere_test.dart` : lecture sûre, port de l’installation, valeur invalide nommée, `mere` avec port, deux fichiers ; port occupé par un **faux serveur** (`ServerSocket`) : `PORT_OCCUPE` rendu, journal technique, relance une fois le port libéré ; activation sur port pris ; `PORT_INVALIDE` au journal ; mère activée qui démarre sans assistant ; `--reduit` ; plus aucun 9000 dans `main.dart`.
- `apps/poste/test/installateur_reseau_test.dart` : analyse du `.iss` (défaut et bornes identiques au logiciel, page et validation, `config-clinique.json`, rôle, règle sur le port saisi au profil Privé, nom identique à l’écran, suppression à la désinstallation, tâche à l’ouverture de session avec relance et `--reduit`, CRLF).
- `apps/poste/test/mere_c_test.dart` : écran « Réseau local » (source du port, refus nommé, nom de la règle).
- Cliquets relancés : `controle-identite` (0), `inventaire-en-dur --cliquet` (conforme, plafonds inchangés) et ses tests, `rg_non_affiche`, `messages_supprimes`, `modaux_design`, `parite_*` ; `activation_test`, `service_mere_test`.

## 6. Ce qui n’est pas vérifié

- L’installateur n’a pas été **exécuté** : pose réelle de la règle (`netsh`) et de la tâche (`Register-ScheduledTask`), suppression à la désinstallation, reprise des réponses à la mise à jour, affichage des pages : à éprouver sur une machine d’essai.
- La tâche est liée au **compte qui installe** (`DOMAINE\compte` lu par l’installateur) : installer depuis la session du compte de service du serveur. Un administrateur différent (élévation par un autre compte) lierait la tâche à son propre compte.
- Démarrage réduit, connexion automatique de la session, onduleur, redémarrage du serveur avec un fileul sur une seconde machine : non éprouvés ici.
- Deux fenêtres du logiciel sur la même session (lancement manuel en plus de la tâche) : la seconde reçoit `PORT_OCCUPE` pour le service ; le partage du même dossier de données par deux instances n’est pas traité par ce lot.
