# Page de garde des manuels (24/11/2026)

> **Remplacé en partie le 25/11/2026** (décision de la Direction : coordonnées dans tous les manuels, jamais dans git). La page de garde réelle n'est plus écrite que dans un PDF ignoré par git ou hors du dépôt (`--livraison`) ; une sortie dans `docs/manuels/` reçoit la page de garde neutre. Voir `docs/guides/LIVRABLES-PRIVES.md`.

Demande de la Direction (24/11/2026) : la PREMIÈRE PAGE de chaque manuel porte l'éditeur, l'éditeur additionnel, la maîtrise d'œuvre et la version (« Version 1.0.0 — Novembre 2026 »), en deux blocs côte à côte aux couleurs de la charte.

## Où est le fichier de couverture

Le fichier de couverture RÉELLE est **hors du dépôt** (le contrôle d'identité parcourt le disque) : `C:\Users\<utilisateur>\.sigh-cbg\couverture.json`, c'est-à-dire `~/.sigh-cbg/couverture.json`. Sa structure est celle de `docs/manuels/couverture.exemple.json` (modèle versionné, valeurs fictives) : `editeur {titre, nom, fonction, telephones[], courriels[]}`, `editeurAdditionnel {titre, nom}`, `maitriseOeuvre {titre, nom, description, projet}`, `version`.

Ordre de recherche : (1) variable d'environnement `SIGH_COUVERTURE` (chemin du fichier), (2) `~/.sigh-cbg/couverture.json`, (3) rien : la couverture NEUTRE (« Éditeur : voir l'écran Contactez l'éditeur du logiciel », ligne de version, aucune donnée personnelle), et la console le dit (jamais d'échec). Un fichier incomplet (éditeur, fonction, maîtrise d'œuvre, version) arrête le script en nommant le champ manquant.

## Commandes

| Besoin | Commande |
|---|---|
| Les 14 manuels (administrateur, utilisateur, 11 profils, guide général) | `node docs/manuels/generer-tous.mjs` |
| Les mêmes avec la couverture neutre | `node docs/manuels/generer-tous.mjs --neutre` |
| Les mêmes dans `livraison/manuels/` (dossier ignoré par git) | `node docs/manuels/generer-tous.mjs --livraison` |
| Un manuel | `node docs/manuels/generer.mjs [--neutre] <dossier-source> <pdf>` |
| Les profils | `node docs/manuels/generer-profils.mjs [--neutre] [--livraison] [profil…]` |

`--livraison` ne change que le dossier de sortie (`livraison/manuels/`, profils dans `livraison/manuels/profils/`) ; il n'est plus exigé.

## Garde-fous retirés (décision de la Direction)

Le garde-fou qui refusait d'écrire une couverture réelle dans un dossier versionné est retiré, ainsi que le contrôle par extraction de texte des PDF versionnés : la couverture réelle est celle de tous les manuels. Le dépôt étant public, un PDF versionné généré avec le fichier de couverture porte donc les coordonnées de l'éditeur ; pour des PDF sans donnée personnelle, générer avec `--neutre`. Le contrôle d'identité (`tools/baguidi/controle-identite.mjs`) ne lit pas les PDF (binaires) : il ne change pas.

## Fichiers

`docs/manuels/couverture.mjs` (lecture, HTML de la garde), `docs/manuels/generer.mjs` (insertion dans la section `.couverture` de tout manuel), `docs/manuels/generer-profils.mjs`, `docs/manuels/generer-tous.mjs`, feuille `docs/manuels/src/commun/manuel.css` (deux blocs côte à côte, rouge cœur et bleu santé).

## Prérequis

Node avec Playwright 1.50.x et son Chromium, `pdftotext` (Poppler) dans le `PATH`.

## Autres changements du même lot

- Écrans RH (Affectation de poste, Propositions à valider, Grille salariale, Statistiques RH) : scénarios ajoutés aux manuels RH et Direction (`docs/manuels/src/profils/rh` et `direction`, `profil.html`). Le générateur lit désormais les droits de ces écrans dérivés (`ecransAjoutes` résolu par constantes, écrans réservés à un geste lus de `references.json`, régénéré par `extraire_references.dart`).
- Catalogue des écrans régénéré : les écrans déplacés vers l'Accueil figurent dans « Domaine Accueil ».
- Écran d'importation de la grille salariale ajouté à l'inventaire et au manuel administrateur (capture `cfg-204`).
