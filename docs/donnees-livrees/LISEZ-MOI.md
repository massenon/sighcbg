# Données livrées en classeurs xlsx

Export du 24/11/2026 des données chiffrées du jeu de la clinique (fictives ou pseudonymisées). Le **build sans jeu** (installateur de production) NE LES CONTIENT PLUS : 
on les recharge ici, par l'écran d'import quand il existe, ou à l'écran de saisie.

Régénération déterministe (mêmes données, mêmes octets), depuis `apps/poste` :

```
TZ=UTC SIGH_EXPORT_SORTIE=../../docs/donnees-livrees flutter test tool/exporter_jeu_xlsx.dart
```

Chaque classeur a une feuille « Données » (en-têtes en ligne 1) et une feuille « Notice » (comment recharger). Les classeurs « import » ont les en-têtes exacts du modèle de
l'écran (« Importation de données »). Les prix ne sont pas dans le jeu : les colonnes de prix des classeurs `tarifs-*` sont vides et se remplissent avant l'import
(prix non assuré, prix assuré, date d'effet : obligatoires à l'import).

| Classeur | Domaine | Lignes | Format | Pour recharger |
|---|---|---:|---|---|
| `tarifs-consultations.xlsx` | Tarifs de consultation | 9 | import imp-actes | Importation de données › « Importation des tarifs et prix » (écran imp-actes) : choisir ce classeur, la feuille « Données » est lue. |
| `tarifs-actes.xlsx` | Prix des actes | 43 | import imp-actes | Importation de données › « Importation des tarifs et prix » (écran imp-actes) : choisir ce classeur, la feuille « Données » est lue. |
| `tarifs-soins-ami.xlsx` | Prix des soins (AMI) | 40 | import imp-actes | Importation de données › « Importation des tarifs et prix » (écran imp-actes) : choisir ce classeur, la feuille « Données » est lue. |
| `tarifs-gynecologie-obstetrique.xlsx` | Prix des actes de gynécologie-obstétrique | 31 | import imp-actes | Importation de données › « Importation des tarifs et prix » (écran imp-actes) : choisir ce classeur, la feuille « Données » est lue. |
| `tarifs-hospitalisation-chambres.xlsx` | Prix de l’hospitalisation (journée par type de chambre) | 3 | import imp-actes | Importation de données › « Importation des tarifs et prix » (écran imp-actes) : choisir ce classeur, la feuille « Données » est lue. |
| `tarifs-certificats.xlsx` | Prix des certificats et attestations | 7 | import imp-actes | Importation de données › « Importation des tarifs et prix » (écran imp-actes) : choisir ce classeur, la feuille « Données » est lue. |
| `tarifs-analyses.xlsx` | Prix des analyses de laboratoire | 50 | import imp-actes | Importation de données › « Importation des tarifs et prix » (écran imp-actes) : choisir ce classeur, la feuille « Données » est lue. |
| `tarifs-imagerie.xlsx` | Prix de l’imagerie | 23 | import imp-actes | Importation de données › « Importation des tarifs et prix » (écran imp-actes) : choisir ce classeur, la feuille « Données » est lue. |
| `tarifs-prestations-complet.xlsx` | Toutes les prestations tarifées, tous champs (codes de grille, d’acte, d’analyse, alias) | 206 | propre | Vue complète sans perte (code de grille, alias, variantes) : pour contrôle. Le rechargement se fait par les classeurs tarifs-* (format d’import). |
| `catalogue-tarifaire.xlsx` | Catalogue tarifaire (codes de grille, famille, assurabilité) | 152 | propre | Écran « Catalogue tarifaire » (cfg-catalogue) : pas d’import, à saisir fiche par fiche. Chaque colonne est un champ de la fiche. |
| `catalogue-actes.xlsx` | Catalogue des actes (projection des prestations) | 78 | propre | Projection de lecture des prix : elle se reconstruit depuis les prestations de « Tarifs et prix » (importer les classeurs tarifs-*). |
| `analyses-catalogue.xlsx` | Catalogue des examens de laboratoire | 70 | import imp-analyses | Importation de données › « Importation du catalogue des analyses » (écran imp-analyses) : choisir ce classeur, la feuille « Données » est lue. |
| `analyses-variables-resultats.xlsx` | Variables de résultat des examens (unités, bornes, décimales) | 163 | propre | Écran « Catalogue des analyses » (variables d’un examen), fiche par fiche, après l’import du catalogue des examens. Colonnes = champs de la fiche. |
| `analyses-liste-referentiel.xlsx` | Liste de 48 désignations d’analyses (référentiel amorçant l’écran des analyses) | 48 | propre | Liste d’amorçage de l’écran « Catalogue des analyses » : se recharge par l’import des examens (classeur analyses-catalogue). |
| `imageries-catalogue.xlsx` | Catalogue des examens d’imagerie | 24 | import imp-catalogue-imagerie | Importation de données › « Importation du catalogue de l’imagerie » (écran imp-catalogue-imagerie) : choisir ce classeur, la feuille « Données » est lue. |
| `imageries-variables-resultats.xlsx` | Variables de compte rendu d’imagerie | 280 | propre | Écran « Catalogue d’imagerie » (rubriques et variables d’un examen), fiche par fiche, après l’import du catalogue. Colonnes = champs de la fiche. |
| `assureurs.xlsx` | Compagnies d’assurance et état des conventions | 13 | import imp-assureurs | Importation de données › « Importation des compagnies d’assurance » (écran imp-assureurs) : choisir ce classeur, la feuille « Données » est lue. |
| `souscripteurs.xlsx` | Souscripteurs (entreprises assurées) | 6 | import imp-souscripteurs | Importation de données › « Importation des souscripteurs » (écran imp-souscripteurs) : choisir ce classeur, la feuille « Données » est lue. |
| `garanties.xlsx` | Garanties (taux et plafonds) par souscripteur | 54 | import imp-garanties | Importation de données › « Importation des garanties des souscripteurs » (écran imp-garanties) : choisir ce classeur, la feuille « Données » est lue. Date d’effet (obligatoire) à renseigner. 12 lignes (catégories « medecine_travail » et « fiche_aptitude ») sont refusées par l’import, ligne par ligne : les retirer du fichier et les saisir à l’écran « Conventions & garanties ». |
| `bareme-garanties-referentiel.xlsx` | Barème de remboursement (référentiel des garanties : 20 lignes) | 20 | propre | Pas d’import : le barème se recharge garantie par garantie par l’import des garanties (classeur garanties) ou à l’écran « Conventions & garanties ». |
| `catalogue-produits.xlsx` | Catalogue des produits (prix d’achat et de vente) | 150 | import imp-produits | Importation de données › « Importation du référentiel produits » (écran imp-produits) : choisir ce classeur, la feuille « Données » est lue. |
| `fournisseurs.xlsx` | Fournisseurs | 5 | import imp-fournisseurs | Importation de données › « Importation des fournisseurs » (écran imp-fournisseurs) : choisir ce classeur, la feuille « Données » est lue. |
| `emplacements-stock.xlsx` | Emplacements de rangement du stock | 15 | import imp-emplacements | Importation de données › « Importation des emplacements » (écran imp-emplacements) : choisir ce classeur, la feuille « Données » est lue. |
| `types-pieces-certifiantes.xlsx` | Types de pièces certifiantes et leurs textes en vigueur | 19 | import imp-types-piece | Importation de données › « Importation des types de pièces certifiantes » (écran imp-types-piece) : choisir ce classeur, la feuille « Données » est lue. |
| `parc-technique.xlsx` | Parc technique et maintenance (équipements proposés, à compléter) | 18 | propre | Écran « Parc technique & maintenance » (m13-maintenance) : pas d’import, à saisir fiche par fiche (« Ajouter » : équipement, catégorie, localisation, état, périodicité). Marque, n° de série et mise en service ne sont pas relevés. |
| `ambulances.xlsx` | Répertoire des ambulances et structures partenaires | 9 | propre | Écran « Répertoire des ambulances » (m13-repertoire-ambulances) : pas d’import, à saisir fiche par fiche. Les numéros du jeu sont fictifs (non composables). |
| `primes-grille.xlsx` | Grille des primes (montants par fonction) et historique | 11 | propre | SAUVEGARDE : la grille est GARDÉE par le build sans jeu (Direction, 24/11/2026). Écran « Primes » (m10-primes) : « Modifier cette prime » (version datée), « Nouvelle prime », « Retirer » avec motif. Pas d’import. |
| `bareme-sanctions-ns131.xlsx` | Barème des points de sanction (note de service 131) et historique | 4 | propre | SAUVEGARDE : le barème est GARDÉ par le build sans jeu (Direction, 24/11/2026). Il se modifie à l’écran des évaluations NS 131 (m10-evaluations : critères, version datée, motif). Pas d’import. |
| `objectifs-pilotage.xlsx` | Objectifs chiffrés du pilotage (cibles et seuils d’alerte, à valider) | 8 | propre | SAUVEGARDE : les objectifs sont GARDÉS par le build sans jeu (Direction, 24/11/2026). Les cibles et seuils se modifient à l’écran des objectifs de pilotage (arrêt par un rôle habilité, motif si le chiffre change). Pas d’import. |

Total : 29 classeurs, 1559 lignes.

## Ce que le build sans jeu VIDE (`cfbCollectionsLivreesVides`)

`actes`, `analyses`, `tarifs`, `versionsTarif`, `catalogueTarifs`, `examensLabo`, `variablesLabo`, `plagesReactif`, `examensImagerie`, `variablesImagerie`, `assureurs`, `garanties`, `ambulances`, `materiel`, `emplacements`, `typesPiece` ; et, dans `referentiels.json`, `analyses`, `garanties`.

## Ce qu'il GARDE (configuration structurelle sans valeur chiffrée de clinique)

Rôles et droits (`rbac`, `rolesBase`), modules (`modulesManifeste`, `modulesActifs`), plan comptable SYSCOHADA (`comptes`), taxes et paramètres fiscaux officiels (`paramFiscal`, `baremeAib`, `situationsAib`, `parametresAib`, `obligationsFiscales`), 
modèles de documents (`modelesBadge`, `modelesMessage`, `modelesCertificat`, `fichesDocumentaires`), natures de facture, types et modalités de versement, 
coupures, banques et caisse, centres de coûts, secteurs, spécialités, postes de l'organigramme, régimes de travail, unités de laboratoire, pathologies, axes et états du plan d'action (`pta*`), 
enquêtes, identité légale, types de chambre (libellés sans prix), et, GARDÉS sur décision de la Direction du 24/11/2026 (modifiables à leur écran), la grille des primes (`grillePrimes`), le barème des sanctions NS 131 (`baremeNS131`) et les objectifs de pilotage (`objectifsPilotage`) : leurs classeurs servent de sauvegarde. 

Le détail, les raisons et la mesure du build sans jeu : `docs/modifications/export-xlsx-et-vidage-tarifs-24-11.md` et `docs/modifications/jeux-gardes-vides-rechargement-24-11.md`.
