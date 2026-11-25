# Livrables avec les coordonnées réelles de l'éditeur

Décision de la Direction du 25/11/2026 (`docs/prd/DECISIONS-2026-11-21.md`, section « Validations et décisions du 25/11/2026 ») : les coordonnées de l'éditeur, de l'éditeur additionnel et de la maîtrise d'œuvre figurent dans le **logiciel poste**, le **relais web**, l'**application mobile** et **tous les manuels**, mais **jamais dans git**. Le dépôt `massenon/sighcbg` est public. Aucune clé « maîtrise d'ouvrage » séparée : le texte de la maîtrise d'œuvre porte lui-même la mention du projet.

Ce guide ne contient aucune valeur. Les valeurs ne vivent que dans un fichier privé, sur la machine qui construit les livrables.

## Le fichier privé

- Emplacement : `%USERPROFILE%\.sigh-cbg\couverture.json` (`~/.sigh-cbg/couverture.json`), ou le fichier désigné par la variable d'environnement `SIGH_COUVERTURE`.
- Structure : celle du modèle versionné `docs/manuels/couverture.exemple.json` (valeurs fictives) :
  - `editeur` : `titre`, `nom`, `fonction`, `telephones[]`, `courriels[]` ;
  - `editeurAdditionnel` : `titre`, `nom` ;
  - `maitriseOeuvre` : `titre`, `nom`, `description`, `projet` ;
  - `version` : la ligne de version des manuels ;
  - `relais` (25/11/2026) : l'adresse https complète du relais de la clinique (`https://hôte`, sans chemin). Décision de la Direction du 25/11/2026 : le relais est déposé sur l'hébergement de la clinique, son adresse n'est écrite NULLE PART dans git. Absente : ignorée, avec un message (l'adresse se saisit alors à l'activation de la mère) ; autre chose qu'une adresse https : la construction s'arrête en le nommant, sans afficher la valeur.
- Il ne se copie jamais dans le dépôt, ni dans un message de commit, une capture, un test ou une fixture.

## Construire tous les livrables

Depuis la racine du dépôt :

```bash
node tools/baguidi/construire-livrables-prives.mjs                  # tout
node tools/baguidi/construire-livrables-prives.mjs --paquet-relais  # tout, plus le paquet cPanel du relais
node tools/baguidi/construire-livrables-prives.mjs --sans-manuels   # sans régénérer les manuels (la génération est longue)
node tools/baguidi/construire-livrables-prives.mjs --controle       # le seul contrôle de fuite
```

Prérequis des manuels : Playwright 1.50.x et son Chromium (`NODE_PATH` vers ses `node_modules` au besoin, `CHROMIUM_EXE` pour désigner un Chromium), `pdftotext` (Poppler) dans le `PATH`.

Le script lit le fichier privé (sans lui, il s'arrête : code 2), vérifie que chaque destination est ignorée par git avant d'y écrire, puis :

| Étape | Produit (hors git) | Lu par |
|---|---|---|
| 1. Manuels | `livraison/manuels/` : les 16 manuels (administrateur, utilisateur, 13 profils dont Responsable Radiologie et Responsable Assurance, guide général), page de garde réelle (blocs ÉDITEUR et MAÎTRISE D'ŒUVRE) et éditeur au pied de page | `node docs/manuels/generer-tous.mjs --livraison` (contrôle final des 16 PDF compris) |
| 2. Poste | `apps/poste/installer/donnees-editeur.json` (avec la clé `relais` s'il y en a une) | l'installateur du poste ; `apps/poste/build_windows.bat` la réécrit lui-même depuis le fichier privé à la construction. La clé `relais` devient la valeur PAR DÉFAUT du champ « Adresse du relais web » de « Activer la mère » (voir plus bas) |
| 3. Relais | `livraison/relais/editeur.json` et, avec la clé `relais`, `livraison/relais/.env.modele` ; avec `--paquet-relais`, le paquet `livraison/relais/web/`, sa graine `storage/app/editeur.json` et son `.env.modele` | `App\Relais\GraineEditeur` (pied de la barre latérale du panneau, « Éditeur et maîtrise d'œuvre ») ; le `.env.modele` se copie en `.env` sur le serveur (`APP_URL` déjà renseignée, secrets vides) |
| 4. Mobile | `livraison/mobile/editeur-define.json` (constantes `SIGH_EDITEUR` et, avec la clé `relais`, `SIGH_RELAIS`) | la page « Paramètres », carte « Éditeur du logiciel » ; l'écran d'appairage (relais par défaut) |
| 5. Contrôle | rien | voir plus bas |

Les trois graines de coordonnées ont le même format : les clés `editeur`, `editeurAdditionnel`, `maitriseOeuvre` du fichier privé. La graine du poste porte en plus `relais`.

### L'adresse du relais préremplie

- **Poste** : au premier démarrage, si le poste n'a encore AUCUNE adresse de relais réglée (ni `config-clinique.json`, ni activation), l'assistant « Activer la mère » propose l'adresse de la graine dans le champ « Adresse du relais web » (nom d'hôte, sans « https:// »). Le champ reste modifiable ; rien n'est écrit avant « Activer ». Une adresse déjà réglée n'est jamais remplacée. Lecteur : `GraineEditeurPoste.relaisParDefaut` (`apps/poste/lib/core/graine_editeur_poste.dart`), règle `accRelaisDepuisGraine` (domaine).
- **Limite connue** : `apps/poste/build_windows.bat` réécrit la graine en ne recopiant que `editeur`, `editeurAdditionnel` et `maitriseOeuvre`. Tant qu'il n'ajoute pas `relais` à sa liste de clés, un installateur construit par ce script ne préremplit pas l'adresse (la saisie reste possible). Le changement est d'un mot, dans un fichier tenu par un autre lot.
- **Relais** : `.env.modele` (voir le tableau), à utiliser à l'étape 2 de `docs/guides/DEPLOIEMENT-CPANEL.md`.
- **Mobile** : `SIGH_RELAIS` dans `editeur-define.json` : le champ « Adresse du relais » de l'appairage laissé vide appaire sur le relais de la clinique, affiché en indication du champ.

### Le relais seul

```bash
cd apps/web && composer install --no-dev --optimize-autoloader && cd ../..
node tools/baguidi/preparer-paquet-relais.mjs          # copie apps/web dans livraison/relais/web/ et y pose la graine
node tools/baguidi/preparer-paquet-relais.mjs --zip    # produit aussi livraison/relais/relais-web.zip
```

Le paquet n'emporte ni `.env`, ni `tests/`, ni base SQLite, ni journal, cache ou session. Téléverser le contenu de `livraison/relais/web/` comme le décrit `docs/guides/DEPLOIEMENT-CPANEL.md`. Sur un relais déjà en ligne, il suffit de déposer `livraison/relais/editeur.json` dans `storage/app/editeur.json` (ou à l'emplacement donné par `RELAIS_GRAINE_EDITEUR` dans le `.env`). Sans ce fichier, le panneau n'affiche aucune coordonnée.

### Le mobile seul

```bash
cd apps/mobile
flutter build apk --release --dart-define-from-file=../../livraison/mobile/editeur-define.json --dart-define=SIGH_VERSION=<version>
```

Sans clé `relais` dans le fichier privé, ajouter `--dart-define=SIGH_RELAIS=<adresse du relais>`.

La signature de l'APK suit `docs/guides/SIGNATURE-ANDROID.md`. Un APK construit sans ce fichier affiche « Non renseigné ».

## Ce qui est dans git, ce qui n'y est pas

| Dans git (aucune valeur) | Hors git |
|---|---|
| le code qui lit les graines (`App\Relais\GraineEditeur`, `apps/mobile/lib/core/editeur.dart`, graine du poste) | le fichier privé `~/.sigh-cbg/couverture.json` |
| les scripts `tools/baguidi/construire-livrables-prives.mjs`, `preparer-paquet-relais.mjs`, `graine-editeur.mjs` | `livraison/` (manuels réels, paquet du relais, graines du relais et du mobile) |
| le modèle `docs/manuels/couverture.exemple.json` (valeurs fictives) | `apps/poste/installer/donnees-editeur.json`, `apps/web/storage/app/editeur.json` |
| les manuels **neutres** de `docs/manuels/` (« Éditeur : voir l'écran Contactez l'éditeur du logiciel ») | |
| les tests, avec des graines **fictives** | |

Les PDF écrits dans un dossier suivi par git reçoivent toujours la page de garde neutre : `docs/manuels/couverture.mjs` n'écrit la page de garde réelle que dans un fichier ignoré par git ou hors du dépôt, et le dit à la console. Cette règle remplace, sur ce point, celle du 24/11/2026 (`docs/modifications/manuels-couverture-livraison-24-11.md`).

## Le contrôle de fuite

`tools/baguidi/graine-editeur.mjs` cherche chaque valeur du fichier privé (hors titres génériques et textes de moins de 5 caractères), ainsi que l'adresse du relais (entière, et son nom d'hôte seul), dans :

- les fichiers suivis par git et les fichiers non suivis que git n'ignore pas (un `git add -A` les prendrait) ; pour les PDF, le texte des deux premières pages (`pdftotext`) ;
- les messages de commit de la branche.

Les comparaisons ignorent la casse, les écarts d'apostrophe et d'espaces ; un numéro de téléphone est cherché chiffre à chiffre, quels que soient les séparateurs. Une trouvaille est nommée par fichier et par clé (par exemple « editeur.courriels[0] »), jamais par sa valeur.

Le contrôle tourne à la fin de `construire-livrables-prives.mjs` et dans `node tools/baguidi/controle-identite.mjs`, qui doit dire 0 avant tout commit. Sur une machine sans fichier privé, cette famille est signalée « non contrôlée » et ne fait pas échouer le contrôle.

Limite : le contrôle ne lit que l'arbre de travail et les messages de la branche courante. L'historique déjà publié n'est pas réécrit. Le réécrire demande un envoi forcé, à ne faire qu'avec l'accord de la Direction.
