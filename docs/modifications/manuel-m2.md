# Manuel administrateur M2 : chapitre « Système ▸ Configuration clinique »

Livraison de la mission M2 (21/11/2026). Le chapitre est un fragment autonome, à inclure dans le manuel par `<!-- INCLURE ch-configuration-clinique.html -->`.

## Ce qui est livré

- `docs/manuels/src/admin/ch-configuration-clinique.html` : le chapitre (environ 160 pages A4 à l'essai), 179 figures annotées numérotées « Figure CFG-n », une légende de flèches par figure, un encadré « Si cela ne marche pas » par procédure.
- `docs/manuels/src/admin/captures/cfg-NN-sujet.png` et `.json` : 179 captures et leurs repères (rectangles des boutons, clés et onglets, coordonnées logiques de l'écran).
- `apps/poste/test/capture_manuel_config_test.dart` : le test qui les engendre. `SIGH_CAPTURES=1 flutter test test/capture_manuel_config_test.dart` (dossier de sortie par défaut `docs/manuels/src/admin/captures`). `SIGH_NETTOYER=1` supprime d'abord les anciens `cfg-*`. `SIGH_LOT=de-a` découpe en lots (un processus de plus de 5 minutes n'est pas tenu par l'environnement de l'agent : trois lots de 60 suffisent). Le numéro NN est le rang dans la liste du test.
- `docs/modifications/manuel-m2-inventaire.md` : l'inventaire (75 écrans du domaine Système, avec ce que couvre le manuel actuel et les captures).
- Test de couverture (dernier test du fichier) : lit l'inventaire, vérifie que chaque écran du domaine « Système » du manifeste adapté y figure et qu'il a au moins un PNG + JSON ; il échoue sinon. Il passe (75 écrans, 0 sans capture).

## Écrans couverts

- Configuration Clinique : 26 écrans, tous avec captures de chaque étape (liste, « Nouveau » vide / refusé / rempli / créé, archivage avec motif, onglets).
- Tarifs et prix : sans prix, « Tarifer » (vide, refus, rempli), proposition en attente, Oui, prix provisoires, « Valider le prix provisoire » (vide, rempli, validé), « Valider les prix provisoires » en lot (modale, coché, refus de motif, refus de secteur, récapitulatif), après lot, onglets, détail.
- Types de pièces : « Tarifer » (collision de sigles calculée). Types de versement : confirmation (vide, refus, remplie, confirmée). Opérateurs GSM. Tarifs de consultation. Catalogue tarifaire (quatre composantes). Identité, en-tête, imagerie, rappels, certificats, natures, centres, règles.
- Fiscalité : identité légale (validation), numérotation (modification, refus), taux fiscaux (confirmer, refus, nouvelle version). AIB : synthèse, les quatre étapes (barème, base, IFU, comptes) avec refus nommé puis validation, échéance, vue Direction (lecture).
- Paramètres système : les huit onglets, bascule d'autorisation, archivage du jeu (confirmation, refus, fait), suppression physique (formulaire, refus nommé, rempli), onglet Paramètres et « Régler à partir d'une date » (en mode mère).
- Services uniformes (liste de « Service » d'un nouveau compte, avec un secteur créé), notifications, fiches d'aide, mon compte, modules (fermeture avec motif), ce poste, échanges entre postes, messagerie, export / import.
- Hors rangée CFG mais du domaine Système : les 8 écrans M14 (un chapitre court), les 26 écrans IMP (procédure commune + tableau + une capture chacun), les 11 écrans d'accès et d'aide, les pages de cartes (`hub-cfg`, `hub-m14`, `hub-imp`, `parametres-hub`).
- Ruban Système et méga-menu : `cfg-01-ruban-systeme` (le panneau ouvert tient en entier, sans défilement : aucune capture « suite »).

## Ce qui n'a pas pu être capturé, et pourquoi

- La validation d'une fiche d'aide (quatre yeux) : la fabrique des fiches proposées est privée dans un autre test ; la rédaction et la liste sont capturées, la validation est décrite sans capture.
- L'envoi réel de SMS, de courriel de test, l'appairage au relais : aucun service réel dans un test d'écran (le chapitre le dit). L'export portable est capturé sur un dossier d'exemple.
- Les écrans réservés à la mère (console) relèvent du chapitre « Poste mère » d'un autre agent ; seul l'onglet Paramètres est capturé en mode mère.
- Les captures d'import n'ont pas de parcours « fichier téléversé » : l'écran attend un fichier du disque ; la procédure est décrite, chaque écran est capturé à l'état initial.
- Données de démonstration : prix posés par `aide_prix.dart` (5 prestations) ; noms du personnel neutralisés « AGENTnn Démo » ; aucun nom réel, `controle-identite` à 0.

## Constats d'écran à signaler

- « Types de pièces certifiantes » affiche « 0 FCFA » pour un type dont la prestation existe sans version de prix : contradictoire avec « jamais zéro ». Le manuel le dit comme règle (« pas de prix posé ») ; à corriger dans l'écran.
- Le texte de l'écran dit « Les quatorze certificats… » pour 15 types.
- Les captures de « Paramètres fiscaux » et « Activité des modules » montrent encore le champ « Régime » en texte libre et les deux bandeaux que la Direction retire (modification du code faite par le coordinateur) : à recapturer après sa modification (`SIGH_LOT=` sur les rangs de `fiscalite-*` et `modules-*`). Le chapitre les décrit tels qu'ils seront.

## Limites

- Les captures sont des rendus de test (polices réelles, jeu de démonstration), pas des écrans de l'application installée.
- Le manuel actuel (`manuel.html`) n'est pas modifié : l'assembleur reprend le chapitre ; la numérotation des titres (C., C+., C++.) est provisoire.
- Le PDF d'essai (162 pages, 33 Mo) a été produit hors dépôt avec Playwright 1.50 (le Chromium installé est le 1155) ; aucune cible introuvable. Les numéros de page de la table des matières manquent à l'essai (`pdftotext` n'est pas dans le PATH de Node).
- Le chapitre s'appuie sur la CSS du manuel administrateur (`manuel.css`) ; les encadrés n'ont pas leurs icônes avec le générateur commun (elles sont ajoutées par le générateur propre à `src/admin`).
