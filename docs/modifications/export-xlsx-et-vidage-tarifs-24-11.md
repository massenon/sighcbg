# Export xlsx complet et vidage des tarifs du build sans jeu (24/11/2026)

Branche `tr-t17`. Demande de la Direction : dans le build SANS JEU on voyait encore des données dans « Tarifs et prix » et « Catalogue tarifaire ». La demande du 23/11 (exporter puis vider) n'avait retiré que l'activité et les fiches fictives des référentiels ; les tarifs, catalogues et grilles restaient livrés.

## 1. Mesure (magasin du build sans jeu, avant correction)

Magasin construit comme `livraison_sans_jeu_test` (`fichiersLivraisonSansJeu` puis `Magasin.depuisDossier`). Fiches restantes, par collection :

- **Données chiffrées de clinique** (vidées depuis) : `tarifs` 206, `catalogueTarifs` 152, `actes` 78, `analyses` 48, `examensLabo` 70, `variablesLabo` 163, `examensImagerie` 24, `variablesImagerie` 280, `garanties` 54, `assureurs` 13, `ambulances` 1, `emplacements` 15, `grillePrimes` 11, `baremeNS131` 4, `objectifsPilotage` 8. Plus, dans `referentiels.json` : `analyses` (48 lignes ; c'est elle qui amorçait le catalogue des analyses tant que la collection était vide) et `garanties` (barème de remboursement, 20 garanties).
- **Structure conservée** : voir § 3.

## 2. Export (outil `apps/poste/tool/exporter_jeu_xlsx.dart`)

```
cd apps/poste
TZ=UTC SIGH_EXPORT_SORTIE=../../docs/donnees-livrees flutter test tool/exporter_jeu_xlsx.dart
```

Lit le jeu complet du dépôt (fictif ou pseudonymisé), écrit `docs/donnees-livrees/` : 27 classeurs et `LISEZ-MOI.md` (tableau classeur / lignes / format / écran de rechargement). Déterministe (vérifié : deux passes, mêmes empreintes MD5) : `ecrireClasseur` écrit désormais un horodatage FIXE dans l'archive (sans effet sur la lecture) ; l'ordre des lignes est celui du jeu. Chaque classeur a une feuille « Données » et une feuille « Notice » ; l'outil relit chaque classeur et compare le nombre de lignes au nombre de fiches.

- **Format d'import** (en-têtes exacts du modèle de l'écran `imp-*`, rechargeable tel quel) : `tarifs-consultations`, `tarifs-actes`, `tarifs-soins-ami`, `tarifs-gynecologie-obstetrique`, `tarifs-hospitalisation-chambres`, `tarifs-certificats`, `tarifs-analyses`, `tarifs-imagerie` (écran « Tarifs et prix », `imp-actes`), `analyses-catalogue` (`imp-analyses`), `imageries-catalogue` (`imp-catalogue-imagerie`), `assureurs`, `souscripteurs`, `garanties`, `catalogue-produits` (prix d'achat et de vente), `fournisseurs`, `emplacements-stock`. Les colonnes de prix des `tarifs-*` sont VIDES : le jeu ne porte aucun prix (« sans prix »), rien n'est inventé ; l'import exige prix non assuré, prix assuré et date d'effet.
- **Format propre** (pas d'écran d'import ; une colonne par champ, valeurs imbriquées en JSON, la Notice dit où ressaisir) : `catalogue-tarifaire`, `catalogue-actes`, `tarifs-prestations-complet` (206 lignes, tous champs, sans perte), `analyses-variables-resultats`, `analyses-liste-referentiel`, `imageries-variables-resultats`, `bareme-garanties-referentiel`, `ambulances`, `primes-grille`, `bareme-sanctions-ns131`, `objectifs-pilotage`.

Les packs et les « tarifs de consultation » sont des lignes de la collection `tarifs` (famille CONSULTATION, HOSPITALISATION…) : ils sont dans `tarifs-consultations` et `tarifs-hospitalisation-chambres`. Il n'existe pas de collection « packs » dans le jeu.

## 3. Vidage du build sans jeu

Une table dans le domaine (`cfbCollectionsLivreesVides`, `cfbReferentielsLivresVides`, `cfb_donnees.dart`), lue par `LivraisonJeu.epurer` (collections) et `LivraisonJeu.epurerReferentiels` (fichier `referentiels.json`). Le fichier de chaque collection vidée reste livré, `[]` (le nombre de fichiers ne change pas : le contrôle de `build_windows.bat` tient). `epurerMagasin` (garde-fou au démarrage) vide aussi les référentiels. Le jeu COMPLET (tests, démonstration, captures) est inchangé.

**Vidé** (valeur chiffrée ou contenu de la clinique d'origine ; recharge : classeurs de `docs/donnees-livrees/` par « Importation de données » ou saisie) : `actes`, `analyses`, `tarifs`, `versionsTarif`, `catalogueTarifs`, `examensLabo`, `variablesLabo`, `plagesReactif`, `examensImagerie`, `variablesImagerie`, `assureurs`, `garanties`, `ambulances`, `emplacements`, `grillePrimes`, `historiquePrimes`, `baremeNS131`, `historiqueBareme`, `objectifsPilotage` ; référentiels `analyses`, `garanties`. Déjà vides avant : produits, fournisseurs, souscripteurs, prestataires, comptes, personnel, soignants.

**Gardé** (configuration structurelle, sans valeur chiffrée de clinique) : rôles et droits (`rbac`, `rolesBase`), modules (`modulesManifeste`), plan comptable SYSCOHADA (`comptes`, 1 454 : norme, pas un choix de clinique), taxes et paramètres fiscaux officiels (`baremeAib`, `situationsAib`, `parametresAib`, `obligationsFiscales`, `paramFiscal`), modèles de documents (`modelesBadge`, `modelesMessage`, `fichesDocumentaires`), types de pièces certifiantes (`typesPiece` : libellés et sigles, aucun prix), natures de facture, types et modalités de versement, banques (la caisse), centres de coûts, secteurs, spécialités, organigramme (`postes`), régimes de travail, unités de laboratoire, pathologies, axes/états/financements du plan d'action (`pta*`, propositions à valider), enquêtes, identité légale, `typesChambre` (standard, VIP, VVIP : libellés sans prix), profils sonores et définitions de paramètres (constantes du domaine, pas des collections), coupures de caisse (constantes). Un CLIQUET (`livraison_sans_jeu_test`) ferme la liste : toute autre collection non vide dans un build sans jeu casse le test.

Choix à signaler : `grillePrimes`, `baremeNS131` et `objectifsPilotage` sont vidés (montants et cibles chiffrés de la clinique) ; si la Direction les juge de la structure, il suffit de les retirer de la table du domaine.

## 4. Écrans

Test de rendu du build sans jeu pour 15 écrans (tarifs et prix, catalogue tarifaire, certificats, types de pièces, catalogue d'imagerie, catalogue des analyses, pièces du patient, tarifs de consultation, compagnies, conventions, primes, sanctions, répertoire des ambulances, étiquetage, chambres) : aucun n'échoue sur des collections vides. Deux écrans n'avaient qu'un « Aucun enregistrement » générique ; ils ont maintenant un ÉTAT VIDE qui le dit et mène à l'import :
- « Tarifs et prix » (`cft_tarifs.dart`) : carte « Aucune prestation tarifée », message « Aucun tarif n'est chargé sur ce poste », bouton « Importer » (commande absente sans le droit d'importer ce jeu) dans l'en-tête et dans la carte ;
- « Catalogue tarifaire » (`cfg_catalogue.dart`) : carte « Catalogue vide » avec « Importer » et « Ouvrir Tarifs et prix ».
Le catalogue des analyses et celui de l'imagerie avaient déjà « Importer » et un état vide.

## 5. Tests

`livraison_sans_jeu_test` (29 tests, dont 15 rendus d'écrans, l'état vide de deux écrans, l'état non vide AVEC jeu, le cliquet) : écart voulu daté du 24/11/2026 (les collections vidées ne sont plus comparées au jeu complet ni au vidage). Verts aussi : `vidage_comptes_test`, `role_pharmacien_rouvert_test`, `parite_hubs_test`, `cfg_tarifs_test`, `import_classeur_test`, `tarifs_import_poste_test`, domaine (`roles_en_dur_global_test`, `cfb_vidage_donnees_test`). Identité 0, cliquet des valeurs en dur conforme.

Non vérifié : ouverture des classeurs dans Excel (relus par l'outil seulement) ; rechargement réel d'un classeur par l'écran d'import (les en-têtes sont ceux du modèle, une ligne sans prix est refusée à l'import des tarifs, comme prévu) ; installateur non reconstruit ; suite complète du poste non lancée.
