# SAGE retiré, reprise du Grand Stock vidée, mentions « Direction + date » ôtées (24/11/2026)

Demande de la Direction (images 145 à 149) : plus aucun texte visible ne cite une décision de la Direction datée ni le logiciel tiers de l'inventaire d'origine ; les données de test de la reprise du Grand Stock sont vidées dans la livraison sans jeu. On retire le texte affiché, jamais la règle : elle reste dans le code et en commentaire.

## 1. Mentions « Direction » avec une date

Retirées de tous les littéraux de `apps/poste/lib`, `packages/domaine/lib` et `apps/mobile/lib` : « décision de la Direction du JJ/MM/AAAA », « Direction de Baguidi du … », « la Direction le … », « (décidée par la Direction le …) », « Direction (note du …) ». Sources des paramètres (`definitions.dart`) : le préfixe daté est ôté, le reste de la phrase est gardé (« 24 heures, bornes 1 à 168 ») ; quand il ne restait rien, la source dit « Décision de la Direction » sans date.

Même retrait dans `docs/manuels/src` (manuel d'administration, `references.json`) et dans `docs/architecture/ecrans/*.json`. Les PDF des manuels ne sont pas régénérés.

## 2. Reprise du Grand Stock (écran `m6-import-grand-stock`)

- Bandeaux supprimés : « Source : Inventaire … » (pied de l'écran), « 32 article(s) figurent à l'inventaire … sans prix de revient » (onglet Points à traiter), « Les familles viennent du document… » (groupes et familles), « le document … d'origine ne renseigne pas… » (réactifs).
- Carte « Lot de migration » (système d'origine, document source, date d'arrêté, date de tirage) supprimée. Elle est remplacée par une carte « Validation de la reprise » (référence du lot, total du fichier, contrôle de cohérence, validation par le Gestionnaire de Stock, boutons « Valider la reprise » et « Éditer le bordereau »), affichée seulement quand des articles sont repris.
- Colonne « Référence SAGE » devenue « Référence » ; fichier d'export `reprise-stock`.
- **Build sans jeu : trois onglets vides** (Articles repris, Points à traiter, Rapprochement au catalogue tarifaire). L'écran lit `ReferentielReprise.vide` quand `LivraisonJeu.avecJeu` est faux ; l'état vide renvoie au formulaire d'import situé au-dessus sur le même écran (modèle, vérification de tout le fichier avant écriture, import). Le jeu de démonstration (build avec jeu, tests) garde ses 184 articles, sous un lot neutre `IMPORT-DEMO-20260715`.
- Les collections associées (`valorisationsSage`, `lotsImport`, `produits` avec `lotImport`) ne sont pas dans les collections conservées par la livraison : elles naissent vides (le fichier `valorisationsSage.json` du jeu livré est déjà `[]`). `cfbCollectionsLivreesVides` n'a donc pas changé.

## 3. Le mécanisme de reprise reste, sous des noms neutres

Importer un fichier d'inventaire pour poser le stock initial (analyse du fichier en entier avant écriture, lot d'import, « validé par », valorisation des références sans prix à part, en surcouche signée) est indispensable à une vraie clinique : il est conservé. Renommages sûrs : `ReferentielSage`, `ArticleSage`, `donneesSageJson`, `mrcProfilSage`, `mrcCategoriesSage` deviennent `ReferentielReprise`, `ArticleReprise`, `donneesRepriseJson`, `mrcProfilInventaire`, `mrcCategoriesInventaire` ; fichiers `reprise_stock.dart`, `donnees_reprise.dart`, `reprise_stock_test.dart`. Le profil d'import de la mère devient `reprise-stock` (libellé « Inventaire de stock (Grand Stock) », source « Reprise de stock (fichier importé) ») : les références de lot sont désormais `IMPORT-REPRISE-AAAAMMJJ`.

Si la Direction voulait supprimer l'écran de reprise lui-même (et non seulement tout ce qui parle de SAGE), il faudrait le dire : il porte la validation par le Gestionnaire de Stock et la valorisation des références sans prix. Il n'a pas été supprimé.

## 4. Ce qui reste nommé SAGE, en technique seulement (jamais à l'écran)

| Élément | Pourquoi |
|---|---|
| Collection `valorisationsSage` (poste, mère, `packages/schema/postgres/0001_modules.sql`, banc `packages/sync`) | identifiant de collection synchronisé : le renommer casse la synchronisation et les bases existantes |
| Geste/famille de validation `valorisation_sage`, champ `valoriseSage` des produits | identifiants de droits et de données (matrice des droits, jeux livrés) |
| Vecteurs `packages/domaine/test/vecteurs/*.json` et `apps/poste/test/fixtures` (collection `valorisationsSage.json`) | données de test engendrées par la maquette, absente du dépôt ; non affichées |
| `tools/baguidi/inventaire-en-dur.mjs`, `pseudonymiser.mjs`, tests de non-régression | noms des identifiants techniques et motifs de garde |
| Fichiers `docs/` d'historique (PRD, décisions, audits, journaux) | historique des demandes |

Le garde-fou `messages_supprimes_test` interdit désormais, dans les littéraux de `lib/`, du domaine et du mobile, le mot SAGE (« sage-femme » reste permis) et toute formule « Direction … date ».
