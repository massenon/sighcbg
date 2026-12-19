# Livraison Windows sans jeu de démonstration, et sauvegarde du jeu en Excel (23/11/2026)

Branche `tr-jeu`. Demande de la Direction, deux temps, dans cet ordre.

## Temps 1. Sauvegarde du jeu en Excel (avant toute purge)

Outil : `tools/baguidi/exporter-jeu-xlsx.mjs` (Node, aucune dépendance : le classeur est écrit en OOXML minimal, zip écrit avec `zlib`). Il lit `apps/poste/assets/donnees/jeu` et la liste `Magasin.collectionsDuJeu` (lue dans le source Dart, pas recopiée), et écrit dans `C:\Projects\sighcbg-exports-jeu\` (HORS dépôt ; le jeu est fictif mais les classeurs ne se commitent pas).

```
node tools/baguidi/exporter-jeu-xlsx.mjs [--sortie=<dossier>] [--jeu=<dossier du jeu>]
```

- Un classeur `<collection>.xlsx` par collection : feuille « Données » (en-têtes = noms de champs, une ligne par fiche, valeurs imbriquées en JSON lisible, volet figé ; une valeur de plus de 32 000 caractères déborderait sur des colonnes « champ (suite n) », rien n'est tronqué) et feuille « Lisez-moi » (collection, module, nombre de fiches, date, origine).
- `00-index.xlsx` (collection, module, nombre de fiches, fichier) et `referentiels.xlsx` (le fichier `referentiels.json` du jeu : une feuille par liste).
- Contrôle automatique : l'outil relit chaque classeur écrit et compare le nombre de lignes au nombre de fiches ; il compare le nombre de classeurs au nombre de collections et refuse (code de sortie 1) au moindre écart. Les 172 fichiers ont aussi été relus comme XML bien formé (.NET).

Récapitulatif de l'export du 23/11/2026 : 170 collections, 170 classeurs (+ index + référentiels), 7 765 fiches, 4 listes de référentiels (53 lignes), 60 collections vides, 1,1 Mo. Contrôle : OK.

Non vérifié : l'ouverture dans Excel lui-même (poste sans Excel) ; la relecture a été faite par l'outil et en XML.

## Temps 2. La livraison ne contient plus le jeu

### Un seul réglage : `SIGH_JEU`

`apps/poste/lib/modules/cfg/cfb_livraison.dart` (`LivraisonJeu`) :
- `aucun` : seules la configuration et les référentiels sont chargés ; l'onglet « Jeux de test » et tout ce qui y mène disparaissent ;
- `complet` : le jeu entier (tests, développement, captures de manuel).
- Défaut : `complet` en debug et en test ; **`aucun` en build release** (un `flutter build windows --release` sans réglage ne livre donc jamais le jeu). `build_windows.bat` pose `SIGH_JEU=aucun` par défaut, le transmet (`--dart-define=SIGH_JEU=...`), refuse toute autre valeur que `aucun` ou `complet`. `SIGH_JEU=complet` fabrique un installateur de démonstration, en le disant.
- Pour un test : `LivraisonJeu.sansJeu` est modifiable.

### Ce qui est livré, et le vidage PHYSIQUE

Ce qui reste est exactement ce que le vidage du jeu conserve (`cfbCollectionsConservees()` : essentielles, organisation, techniques), épuré comme le vidage l'épure (`LivraisonJeu.epurer`, une seule règle) : fiches fictives de `produits`, `fournisseurs`, `souscripteurs`, `prestataires`, `ambulances`, valeurs de démonstration (`cfbChampsDeTestConserves`), paiements fictifs des échéances, journal d'audit, comptes sans mot de passe. Services, spécialités, tarifs (sans prix, comme le jeu), plan comptable, rôles et droits restent. 65 fichiers JSON sur 171 sont livrés (846 Ko).

- `main.dart` charge `LivraisonJeu.collectionsAChargerAuDemarrage()` puis, en sans jeu, `epurerMagasin` (garde-fou idempotent : si un build embarquait trop, rien n'est montré).
- Physiquement : `apps/poste/tool/preparer_jeu_livraison.dart` (`flutter test tool/preparer_jeu_livraison.dart` avec `SIGH_JEU_SORTIE=<dossier>`) écrit les fichiers épurés ; l'étape [6b/9] de `build_windows.bat`, après `flutter build windows --release`, remplace `data\flutter_assets\assets\donnees\jeu` du build par ce dossier, puis contrôle (même nombre de fichiers, aucun fichier d'activité) et s'arrête en cas d'écart. L'installateur (étape 9) est construit à partir de ce dossier. Le jeu complet reste dans le dépôt : les tests et les captures de manuel ne changent pas.
- Choix du mécanisme : retrait dans le dossier construit plutôt que modification du `pubspec.yaml` ou déplacement de fichiers du dépôt (aucun risque de laisser l'arbre de travail modifié ni de gêner un autre processus).

### Commandes ABSENTES en sans jeu (jamais grisées)

- `cfg-systeme` : onglet « Jeux de test » (régénérer, archiver, suppression physique, bascule d'autorisation) et bouton « Réinitialiser le jeu de données » de « Installation et données » (il menait à l'archivage du jeu).
- Console de la mère (`lib/mere/console.dart`) : carte « Archiver le jeu de démonstration ».
- Mise en service de la mère (assistant) : l'étape 3 « Jeu de départ » est constatée faite d'office (`MrcSourcesReelles.constats`), sans bouton ni lien vers la réinitialisation ; elle reste dans la liste (cinq étapes, vecteurs du domaine inchangés).
- Navigation : aucun écran ne disparaît (le jeu de test n'a pas d'écran propre, c'est un onglet), donc aucun écart de parité à dater. L'assistant d'installation du poste (`ins_*`, `ast_ecran`) ne parle pas du jeu : rien à changer.

Non touché, à décider : l'écran `mere-reinit` (« Réinitialisation de production », archiver ou supprimer physiquement l'activité de la mère). Ce n'est pas l'onglet « Jeux de test » et il sert aussi à repartir de zéro après des essais réels ; il reste. Les amorçages faits par le code des écrans (sessions de démonstration, modèle de badge proposé…) ne viennent pas des assets : hors périmètre de cette livraison.

## Ajout (Direction, 23/11/2026) : les comptes utilisateurs du jeu partent avec lui

**(a) Build sans jeu.** Les 9 comptes du jeu (`utilisateurs` : USR000 « Administrateur système » et 8 comptes d'agents), leurs agents rattachés (`personnel`, 8 fiches) et les soignants dérivés (`soignants`, 2 fiches) sont absents des assets livrés : ces fiches portent maintenant `fictif: true` dans le jeu (générateur `tool/jeu_baguidi/personnes.dart`, fichiers du jeu mis à jour ; le test « jeu livré à jour » passe) et les trois collections rejoignent `cfbFichesDuJeuConservees` (domaine). Le poste sans jeu démarre sans aucun compte : le premier est celui de l'assistant d'installation. Les collections liées (`identifiants`, `sessionsUtilisateur`, `codesSecours`, `decisionsDroits`, `tentativesConnexion`) ne sont pas dans les assets livrés (elles naissent à l'usage ; `tentativesConnexion` n'est pas conservée).

**(b) Geste de vidage et d'archivage du jeu** (`cfb_systeme.dart`). Une seule table fait foi (`cfbFichesDuJeuConservees`) : archivage (comptes archivés, restaurables depuis la Corbeille), suppression physique (effacés), purge d'un fileul, mère (`Mere.reinitialiser` lit la même table). Règles propres aux comptes (`cfbComptesARetirer`) :
- JAMAIS retirés : le compte connecté (`Magasin.acteur`) et tout compte créé par l'assistant d'installation (`source: installation`). Un administrateur créé ensuite par la clinique n'est jamais marqué fictif ; en suppression physique, la règle du 03/11/2026 (un compte sans mot de passe ni origine « installation » part) reste, donc il doit avoir son mot de passe.
- Retirés avec eux : leurs fiches liées (identifiants hachés, sessions, codes de secours, droits individuels, tentatives de connexion : `cfbRetirerLiensComptes`).
- **Refus nommé `sans_administrateur`** (`cfbRefusSansAdministrateur`, motif, geste « créer d'abord un administrateur réel ») avant toute écriture, en archivage comme en suppression physique, si l'opération ne laisserait aucun compte administrateur actif. Le « second administrateur » reste une règle de clôture de l'assistant : non touchée.
- Conséquence assumée : sur un poste de démonstration dont le seul administrateur est celui du jeu, il faut d'abord créer un administrateur réel (les tests qui vidaient le jeu ajoutent un administrateur d'installation : `test/aide_admin.dart`).

**(c) Export Excel.** `utilisateurs.xlsx`, `personnel.xlsx`, `soignants.xlsx`, `tentativesConnexion.xlsx` sont dans l'export (relancé : 170 collections, 7 765 fiches, contrôle OK). L'outil exclut tout champ de secret (haché, sel, empreinte) et le dit au récapitulatif (0 : le jeu n'en contient aucun).

Tests : `apps/poste/test/vidage_comptes_test.dart` (marquage, build sans jeu sans compte, refus nommé, vidage qui garde l'administrateur d'installation et retire les fiches liées, compte connecté et administrateur à mot de passe jamais retirés, archivage). Adaptés : `archivage_jeu`, `vidage_configuration`, `vidage_jeu_complet`, `vidage_suites`, `cfg_systeme` (administrateur d'installation ajouté ; décompte des fiches fictives).

Limites : sur la mère (`Mere.reinitialiser`), la table s'applique mais sans notion de « compte connecté » ; elle ne retire que des fiches marquées fictives, jamais un compte d'installation. Les agents RH rattachés sont, d'après la consigne, traités comme fictifs : le jeu les décrivait comme « personnel réel » (noms de la clinique) ; ils ne sont plus livrés.

## Tests

`apps/poste/test/livraison_sans_jeu_test.dart` (8 tests) : réglage et défaut ; fichiers livrés (aucune collection d'activité, référentiels fictifs vides, journal et comptes vides) ; un magasin sans jeu a zéro patient, facture, lot, mouvement, consultation, admission, et la configuration (secteurs, 14 spécialités, tarifs, plan comptable de plus de 1 000 comptes, rôles, droits) identique au jeu complet ; PARITÉ avec `cfbViderActivite` du jeu complet ; idempotence de l'épuration ; onglet et bouton absents en sans jeu, présents avec jeu ; étape « Jeu de départ ».

Limites : `build_windows.bat` n'a pas été lancé (un autre processus s'en charge) ; l'étape [6b/9] est vérifiée par lecture et par l'exécution de l'outil qu'elle appelle, pas de bout en bout. Pas de vérification à l'écran du poste réellement construit.
