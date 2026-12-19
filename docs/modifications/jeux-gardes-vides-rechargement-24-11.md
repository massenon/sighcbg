# Jeux gardés, jeux vidés, rechargement réel des classeurs (24/11/2026)

Branche `tr-t24`. Suite des images 140 à 144 (`docs/prd/DECISIONS-2026-11-21.md`, dernière section).

## 1. Gardés : grille de primes, barème des sanctions, objectifs de pilotage

La Direction : « on les garde, on peut les modifier ». `grillePrimes`, `historiquePrimes`, `baremeNS131`, `historiqueBareme` et `objectifsPilotage` sortent de `cfbCollectionsLivreesVides` : le build sans jeu les livre (11, 4 et 8 fiches).

Chaque écran les affiche ET permet de les modifier (vérifié par `livraison_sans_jeu_test`, build sans jeu, rôle administrateur, puis rôle en lecture seule) :
- « Primes » (`m10-primes`) : « Modifier cette prime » (nouvelle version datée, historique), « Nouvelle prime », « Retirer cette prime » (motif obligatoire, archivage RG-14). Commande ABSENTE en lecture seule.
- Barème NS 131 : critères affichés à l'écran des évaluations (`m10-evaluations`) ; modification (nouveau critère, version datée, portée) sous la « porte du barème » qu'ouvre « Paramètres système › Barème NS 131 ». Aucune édition à ajouter.
- Objectifs de pilotage : « Tableau de bord décisionnel › Objectifs & seuils » (`m12-tableau-decisionnel`) : « Modifier » (le motif est demandé quand le chiffre change), « Arrêter » (geste de validation), « Archiver ». Commande absente en lecture seule.

Les trois classeurs (`primes-grille`, `bareme-sanctions-ns131`, `objectifs-pilotage`) restent EXPORTÉS, comme SAUVEGARDE (sans danger, leur Notice le dit). Aucune édition manquante : rien n'a été ajouté.

## 2. Vidés en plus : catalogue des analyses, parc technique

Mesure sur le magasin du build sans jeu ET sur les écrans réels (test d'ouverture) :
- **Catalogue des analyses** : `analyses`, `examensLabo`, `variablesLabo`, `plagesReactif` et le référentiel `analyses` étaient déjà vides depuis le 24/11 (matin) ; l'écran `m5-catalogue` s'ouvre vide et ne sème rien (`collectionAnalyses` ne retombe plus sur le référentiel, vide). Exporté : `analyses-catalogue` (import), `analyses-variables-resultats`, `analyses-liste-referentiel`.
- **Parc technique et maintenance** (`m13-maintenance`, collection `materiel`) : le jeu ne portait AUCUNE fiche (`materiel.json` = `[]`), mais l'écran SEMAIT à l'ouverture 18 équipements du code (`admAmorcerMateriel`). Il n'y a ni interventions de maintenance ni contrats dans cet écran. Corrigé : l'amorce n'a plus lieu dans un build sans jeu (`LivraisonJeu.avecJeu`) ; `materiel` entre dans la table de vidage ; la semence est exportée (`parc-technique.xlsx`, 18 lignes, date fixe, déterministe).
- **Défaut trouvé au passage** : le répertoire des ambulances (`ambulances`, vidé le matin) se RESSEMAIT à l'ouverture de l'écran (`admAmorcerRepertoire`, 9 fiches fictives) ; même correction. Idem la semence des événements de l'établissement (dépend du personnel : déjà sans effet à vide).
- Le jeu COMPLET (tests, démonstration) garde ses semences (test dédié).
- Écrans vides : « Aucune ambulance répertoriée. » avec « Ajouter une ambulance » ; parc technique : état vide du tableau avec « Ajouter ». Ni l'un ni l'autre n'a d'import : pas de bouton « Importer ».

### Mesure complète du build sans jeu (fichiers livrés, 65)

Collections NON vides (31) : `naturesFacture` 15, `unitesLabo` 23, `grillePrimes` 11, `regimesTravail` 8, `baremeNS131` 4, `pathologies` 55, `ptaAxes` 8, `ptaEtats` 5, `ptaFinancements` 5, `secteurs` 6, `postes` 19, `typesPiece` 15, `modelesMessage` 6, `enquetes` 1, `specialites` 14, `situationsAib` 5, `baremeAib` 5, `parametresAib` 3, `fichesDocumentaires` 1, `comptes` 1 454, `banques` 1, `centresCouts` 7, `rbac` 25, `rolesBase` 25, `modulesManifeste` 33, `modelesBadge` 1, `objectifsPilotage` 8, `identiteLegale` 1, `obligationsFiscales` 21, `typesVersement` 3, `modalitesVersement` 3. Référentiels statiques : `analyses` 0, `typesChambre` 3, `paramFiscal` 11.

Ce qui reste est de la configuration STRUCTURELLE (plan comptable SYSCOHADA, rôles et droits, modules, taxes officielles, modèles, types, natures, organigramme, listes de référence) OU les trois jeux gardés sur décision de la Direction. Le CLIQUET de `livraison_sans_jeu_test` ferme cette liste (les trois jeux gardés y sont nommés).

## 3. Rechargement RÉEL des classeurs (`test/classeurs_rechargement_test.dart`)

Pour chacun des 16 classeurs au format d'import : relu du `.xlsx` livré, traité par le vrai moteur (`analyserFichier`, puis `appliquer`) sur un magasin du build sans jeu. Prix et dates d'effet laissés vides par les classeurs sont posés PAR LE TEST (grille d'essai ; jamais dans le jeu). Résultat :

| Classeur | Lignes | Fiches écrites |
|---|---:|---:|
| `tarifs-*` (8 classeurs) | 206 | 412 (prestation + version de prix par ligne) |
| `analyses-catalogue` | 70 | 70 |
| `imageries-catalogue` | 24 | 24 |
| `assureurs`, `souscripteurs` | 13, 6 | 13, 6 |
| `garanties` | 54 (42 importables) | 42 |
| `emplacements-stock`, `fournisseurs`, `catalogue-produits` | 15, 5, 150 | 15, 5, 150 |

Contrôles : fiches créées = lignes ; second import du même classeur = aucun doublon, rien d'écrit ; classeur volontairement incomplet (code, désignation, prix, date manquants) = refus nommés ligne par ligne (rang du fichier, colonne, code, geste), aucune fiche écrite ; archive relue par l'outil du dépôt (feuilles « Données » et « Notice », en-têtes = colonnes du modèle) ; octets identiques à ceux que l'outil engendre. `openpyxl` n'est pas installé sur cette machine : le test le tente et se replie sur l'outil du dépôt (preuve d'ouverture par Excel / LibreOffice à faire à l'installation d'essai).

**Défauts réels trouvés et corrigés** (le rechargement des tarifs sur un build sans jeu était impossible) :
1. `REFERENTIEL_ABSENT` : le moteur de prix refusait toute proposition quand le référentiel était vide, donc aussi la CRÉATION de la première prestation. Corrigé (`tarProposer`, `tarProposerProduit`) : un référentiel vide permet la création.
2. Secteurs : la liste de l'import des prix se déduisait des tarifs existants (vides) ; « Hospitalisation », « Gynéco-obstétrique », « Médecine du travail » étaient refusés. Ajoutés à `importSecteursActes`.

**Limite nommée** : 12 garanties (catégories « medecine_travail », « fiche_aptitude ») ne figurent pas dans la liste des catégories de l'import : refusées ligne par ligne ; à retirer du fichier et à saisir à l'écran « Conventions & garanties » (dit dans la Notice du classeur). La date d'effet des garanties est vide : à renseigner.

### Reste à essayer dans l'application INSTALLÉE (installation d'essai de la Direction)
- Importer un classeur de tarifs par l'écran « Importation de données » (choisir le fichier réel au sélecteur, saisir prix et date d'effet) ; vérifier « Tarifs et prix » et le catalogue tarifaire ensuite.
- Ouvrir un classeur dans Excel ou LibreOffice (affichage, largeurs, accents).
- Importer dans l'ordre : assureurs, souscripteurs, garanties ; emplacements, fournisseurs, produits ; catalogues d'analyses et d'imagerie.
- Parc technique et répertoire des ambulances : états vides, « Ajouter » ; primes, barème et objectifs : modifier une valeur.
- Un fileul rattaché : l'import des prix passe par la mère (non essayé ici).

## 4. Textes retirés (images 140 à 144)

Retirés des écrans (poste ; mobile : aucun de ces textes) : « Seuils de variation brutale. Aucun seuil n'est proposé… » (`cat_seuils.dart`) ; « Les bornes dépendent du réactif et de l'automate… » (`cat_valeurs.dart`, règle de l'écran) ; « Les familles viennent du document… » (`cfb_regles.dart`) ; « Ce prototype fonctionne intégralement hors ligne… » (`cfb_systeme.dart`, et `docs/architecture/ecrans/cfg-systeme.json`) ; aide du réglage « Imprimante de caisse intégrée au boîtier » (`definitions.dart`, aide vidée) et sa source. L'annexe du manuel administrateur (`references.json`) est ENGENDRÉE de nouveau (`extraire_references.dart`). Les règles, elles, restent appliquées. Garde-fou : `messages_supprimes_test` (liste datée du 24/11/2026, suite).

## 5. Citations de décisions et de chemins affichées

Retirées des textes affichés (conservées dans le code, en commentaire ou dans la donnée) :
- l'affichage « Source : Décision de la Direction de Baguidi du … (docs/prd/….md, §…) » des 39 réglages concernés (écran « Paramètres de la clinique », annexe du manuel) : `DefinitionParametre.sourceAffichee` ne montre que le propos après « : » (ex. « 24 heures, bornes 1 à 168 »), jamais la citation ni le chemin ; la donnée `source` du domaine est inchangée ;
- « Défauts : décisions de la Direction du 09/11/2026 (DECISIONS-A-VALIDER, section D). » en pied des paramètres (reste : « Rien n'est codé dans l'écran : valeurs et versions sont en base. »).
Non touchés : les valeurs de données « Décision de la Direction » sans date ni chemin (origine d'une fiche) et la mention du barème AIB (`cpd_aib.dart`, sans date ni chemin).

## 6. Vérifié / non vérifié

Verts : `dart test` du domaine (suite complète), `livraison_sans_jeu_test` (35), `classeurs_rechargement_test` (6), `messages_supprimes`, `cartes_uniformes`, `modaux_design`, `rg_non_affiche`, `mecef_boitier_poste`, `tarifs_import_poste`, `import_classeur`, `vidage_configuration`, `vidage_suites`, `cfg_tarifs`, `parite_hubs`. Non lancés : suite complète du poste, installateur, mobile. Contrôle d'identité : une trace, `docs/prd/DECISIONS-2026-11-21.md:231` (nom de l'éditeur, ajoutée avec la décision du 24/11 avant ce lot) ; cliquet `inventaire-en-dur` : deux traces dans `mecef/adaptateur_dgi.dart` (fichier non touché par ce lot).
