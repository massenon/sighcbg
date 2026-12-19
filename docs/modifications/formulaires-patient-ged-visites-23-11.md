# Formulaires patient, GED, visites de médecine du travail, éléments médicaux, certificats (23/11/2026)

Demandes de la Direction du 23/11/2026, cinq chantiers, un commit par chantier.

## 1. Modale « Ajouter un document au dossier » (GED / M1)

- **Type « Autres »** : ajouté au référentiel semé des types de document (`patTypesDocument`, domaine) et toujours proposé EN DERNIER (`patTypesDocumentOrdonnes`, utilisé par la modale et par le filtre « Type de document » : un type ajouté plus tard ne passe jamais après lui). Catégorie sensible du type : `notes_consultation` (comme l'ordonnance), **provisoire, à valider par la Direction** (`docCategoriesDesTypes`).
- **Titre du document** : champ texte « Titre du document », enregistré sur la fiche (`titre`). Obligatoire quand le type est « Autres » (refus nommé `TITRE_DOCUMENT_REQUIS`, motif et geste, posé sur le champ), facultatif sinon. Le kit de formulaire gagne `ChampDef.requisSi` (obligation sous condition, astérisque dynamique) et `ControleurFormulaire.refuser`.
- **Affichage** : nouvelle colonne « Titre » dans la bibliothèque (le titre, sinon le nom du fichier, sinon le type : `patTitreAffiche`), titre du tiroir de détail et de la fiche imprimée, ligne « Titre » et « Type » au détail. **Recherche** : le titre est cherché avec le texte du scan.
- Aucun type n'est supprimé ni renommé ; les documents existants n'ont pas de titre et s'affichent comme avant (nom du fichier).

Fichiers : `packages/domaine/lib/src/patients/pat_patients.dart`, `.../documents/doc_regles.dart`, `apps/poste/lib/kit/formulaire.dart`, `apps/poste/lib/modules/m1/documents.dart`.
Tests : `packages/domaine/test/documents_titre_autres_test.dart`, `apps/poste/test/documents_scans_test.dart` (modale : « Autres » dernier, titre obligatoire, titre affiché à la place du nom de fichier).

## 2. « Nouvelle visite de médecine du travail » : entreprise et nature hors liste

- **Entreprise cliente** : la liste propose en dernier « Autre entreprise… » ; elle ouvre la saisie du « Nom de l'entreprise ». À l'enregistrement, la fiche ENTREPRISE CLIENTE est créée (souscripteur de catégorie « entreprise », M9 ; compagnie, police et convention restent à compléter en Assurances & créances, la source de la fiche le dit) et proposée aux visites suivantes. Un nom qui est déjà celui d'une entreprise (sans accent ni casse) la retrouve : aucun doublon. Si le registre des souscripteurs refusait l'écriture, le nom resterait libre sur la visite (`entreprise`, `entrepriseId` vide) : l'enregistrement n'est jamais bloqué.
- **Nature de la visite** : la liste propose les trois natures réglementaires, les natures déjà ajoutées, puis « Autre… » qui ouvre la saisie du « Libellé de la nature de la visite ». La nature ajoutée entre au référentiel `elementsReference` (liste `naturesVisiteTravail`, en base, famille A) ; le libellé est aussi gardé sur la visite (`natureLibelle`). Un libellé qui est celui d'une nature réglementaire la désigne. Filtre « Nature », colonne, détail et fiche imprimée lisent `mdtLibelleNature`.
- **Tarif** : une nature ajoutée n'a pas d'acte tarifé et le logiciel n'en invente aucun : la visite s'enregistre SANS pièce de caisse, et le dit (« Nature … sans acte tarifé : aucune pièce de caisse n'est émise. Tarifer l'acte dans « Tarifs et prix » pour la facturer »). La fiche d'aptitude reste tarifée comme pièce certifiante. **À décider par la Direction** : faut-il un acte et un tarif pour les natures ajoutées ?
- **Refus** : seuls un nom manquant refuse, et il se nomme : `ENTREPRISE_NOM_REQUIS`, `ENTREPRISE_REQUISE`, `NATURE_VISITE_REQUISE` (motif et geste). Annuler la visite archive aussi l'entreprise et la nature créées par elle.

Fichiers : `packages/domaine/lib/src/specialites/spec_travail.dart` (`mdtResoudreNature`, `mdtResoudreEntreprise`, `mdtNaturesProposees`, `mdtLibelleNature`), `apps/poste/lib/modules/m2/sp_travail.dart`.
Tests : `packages/domaine/test/spec_travail_autres_test.dart`, `apps/poste/test/specialites_test.dart` (deux cas ajoutés au groupe « la médecine du travail »).

## 3. « Ouvrir un dossier patient » : allergies et antécédents en saisie libre, quartier libre

- **Allergies connues** (et **antécédents**, même mécanisme) : la liste à choix multiples accepte une SAISIE LIBRE (`ChampDef.saisieLibre`) : une ligne « Autre… (saisir, puis Entrée) » au bas du panneau ajoute la valeur à la sélection (libellé canonique, sans doublon sans accent ni casse). Rien ne bloque l'ouverture du dossier. La nouvelle valeur entre au référentiel (`elementsReference`, voir 4) à l'enregistrement du dossier (ouverture, modification, fiche « Antécédents & allergies »).
- **Aide** : la phrase « Toute allergie déclarée bloque la délivrance du produit correspondant (M6) » est retirée du formulaire d'ouverture. La règle de blocage de DÉLIVRANCE (M6) est inchangée ; elle ne touche pas l'ouverture du dossier. (La note de l'écran « Antécédents & allergies », qui parle de la délivrance, est conservée.)
- **Quartier** : champ texte LIBRE (`TypeChamp.texte`), plus de liste. Les quartiers déjà connus au répertoire sont de simples SUGGESTIONS sous le champ (`ChampDef.suggestions`, calculées des dossiers, jamais écrites dans le code). Aucun référentiel des quartiers n'existe : aucune liste n'a été créée.

## 4. Écran « Éléments médicaux » (`m1-elements-medicaux`)

- **Où** : ruban Soins > Patients & Dossier médical, juste après « Antécédents & allergies ». Écran ajouté par `DonneesNavigation.adapterManifeste` (`ecransAjoutes` : modèle `m1-antecedents`) ; le manifeste engendré n'est pas modifié ; les droits (voir, écrire, archiver) sont DÉRIVÉS de « Antécédents & allergies » pour tous les rôles et suivent les décisions à chaud. Écart voulu déclaré dans `parite_ecrans_test.dart` (`ecransDeLaCible`).
- **Donnée** : nouvelle collection `elementsReference` (une fiche par élément : `liste` = `allergies` | `antecedents` | `naturesVisiteTravail`, `libelle`, `graine`, `statut`), famille A de la synchronisation (fiches descriptives, tous les postes), module M1. Identifiant stable `ELR-<liste>-<clé du libellé>` : deux postes qui amorcent ou ajoutent le même élément écrivent la même fiche.
- **Une source** : la liste en vigueur d'une saisie (`patAllergies`, `patAntecedents`) = la liste d'attente du paramètre (`listes.m1.allergies`, `listes.m1.antecedents`, la graine) corrigée par la collection : une fiche archivée masque l'élément, une fiche renommée remplace la valeur d'attente (champ `graine`), les fiches ajoutées complètent. « Aucune allergie connue » / « Aucun antécédent notable » restent en dernier et ne sont pas des éléments. À l'ouverture de l'écran (profil qui peut écrire) la liste d'attente est AMORCÉE en fiches (idempotent), pour qu'un élément d'attente puisse être modifié ou archivé comme les autres.
- **Gestes** : créer, modifier le libellé (les dossiers déjà saisis gardent le leur), archiver avec motif (annulable, jamais de suppression physique, RG-14), restaurer (onglet « Archivés »), rechercher, filtrer par nature. Refus nommés : `ELEMENT_DOUBLON` (même libellé sans accent ni casse, valeur d'attente comprise), `ELEMENT_ARCHIVE_EXISTANT` (oriente vers la restauration), `ELEMENT_SANS_LIBELLE`.
- Les formulaires d'ouverture et de modification du dossier, la fiche « Antécédents & allergies » et ses filtres lisent ces listes. Les nouvelles clés de collection sont déclarées : `magasin.dart`, `pont_activite.dart`, `cfb_donnees.dart`, `sync_dart/mere.dart`, banc `packages/sync/banc/mere.js`.

Fichiers : `packages/domaine/lib/src/parametres/elements_reference.dart` (nouveau), `.../patients/pat_patients.dart`, `apps/poste/lib/modules/m1/elements_medicaux.dart` (nouveau), `patients.dart`, `releves.dart`, `registre_m1.dart`, `core/donnees_navigation.dart`, `kit/formulaire.dart`, `donnees/magasin.dart`, `main.dart`.
Tests : `packages/domaine/test/elements_reference_test.dart`, `apps/poste/test/m1_elements_medicaux_test.dart`, `parite_ecrans_test.dart`.

## 5. Incohérence entre « Certificats médicaux » et « Certificats & attestations »

### Ce que la comparaison a montré

| | « Certificats médicaux » (`cfg-certificats`, ruban Accueil › Tarification & information patient, et Système) | « Certificats & attestations » (`m1-pieces`, ruban Soins › Patients & Dossier médical) |
|---|---|---|
| Types | **8 gabarits écrits dans le code** (`cfaTypesCertificat` : repos, grossesse, accouchement, coups et blessures, initial, guérison, prénuptial, aptitude physique) | **collection `typesPiece`** : 14 types d'origine + la fiche d'aptitude (TPC15) + « Certificat d'aptitude » (TPC16, ajouté ensuite), en base, administrables (« Types de pièces certifiantes ») |
| Registre | collection `certificats` (vide au jeu livré) | collection `pieces` (49 pièces au jeu livré) |
| Numérotation | `CERT-AAAA-NNNN` (une série pour tout) | `SIGLE n°/n°/CBG/direction/année` (une série par sigle) |
| Prix et caisse | **aucun** : ni prix, ni facture, ni pièce de caisse | prix de la grille (`tarifCode`), facture et tâche d'encaissement, couverture SOS |
| Compteurs | « Certificats délivrés » 0, « Types au catalogue » 8, « Délivrés ce mois » comparait le seul numéro du mois (écart E843) | 49 pièces ; « les quatorze pièces » dans la description alors que le référentiel porte quinze types et plus |
| Droits | admin, DA, Direction | tous les rôles qui voient M1 |

Les deux écrans disaient donc deux nombres de types (8 contre 15 à 16), deux nombres de certificats délivrés (0 contre 49), deux numérotations et deux prix (aucun contre la grille) pour la MÊME réalité : « les certificats que la clinique délivre ». Un certificat délivré par l'un n'apparaissait pas dans l'autre ; l'un contournait la caisse. « Aptitude » existait des deux côtés (TPC04, TPC16 d'un côté, « Certificat d'aptitude physique » de l'autre) ; « repos », « initial » et « guérison » n'existaient que dans les gabarits. Le libellé « quatorze » (types) était lui aussi faux depuis l'ajout des types 15 et 16 (retiré de « Types de pièces certifiantes » le même jour ; retiré ici de « Certificats & attestations »).

### Ce qui est fait : une seule source

- **Source retenue** : `typesPiece` (types, sigles, directions, tarifs) et `pieces` (registre, numérotation, caisse), c'est-à-dire « Certificats & attestations ». Les types se gèrent à « Types de pièces certifiantes », les prix à « Tarifs et prix ».
- **« Certificats médicaux » devient une VUE de cette source** : mêmes quatre indicateurs, une carte par type du référentiel unique (nombre de pièces délivrées et prix de la grille, « prix à valider » ou « non tarifé » dits tels quels), registre = les pièces du registre unique, « Rééditer » imprime la pièce du registre. La carte d'un type et le bouton « Délivrer une pièce » ouvrent le registre unique, où la pièce se délivre (absents sans le droit d'écrire). « Délivrés ce mois » compare désormais l'année ET le mois.
- **L'ancien registre n'est pas détruit** (RG-14) : la collection `certificats` reste ; si elle porte des fiches, l'écran les annonce (« Ancien registre ») et les laisse lisibles et rééditables, sans aucune nouvelle délivrance. Au jeu livré elle est vide.
- Les gabarits de texte (trames, champs, vecteurs `cfa_regles_test`) restent dans le domaine, non supprimés.
- Écart de parité déclaré : les sept libellés de cartes de la maquette sont retirés par décision (`cfg_parite_test.dart`, `parite_ecrans_test.dart`), comme la description « quatorze » de `m1-pieces` (`m1_test.dart`, `parite_ecrans_test.dart`).

### À décider par la Direction

- Les gabarits de texte « repos », « initial », « guérison », « coups et blessures involontaires » n'ont pas de type dans le registre unique : faut-il les créer comme types de pièce (avec sigle, direction et tarif), et pré-remplir le corps de la pièce avec la trame correspondante ? Rien n'a été inventé.
- Le réglage « terme maximal d'un certificat de grossesse » (`consultation.termeMaxCertificatSemaines`) n'est plus appliqué par aucun écran (le corps d'une pièce est un texte libre) : conservé, marqué non branché ; à rebrancher si le terme doit être saisi à la délivrance d'une attestation de grossesse.

Fichiers : `apps/poste/lib/modules/cfg/cfa_pieces.dart` (écran), `apps/poste/lib/modules/m1/pieces.dart` (description), `packages/domaine/lib/src/parametres/definitions.dart`.
Tests : `apps/poste/test/cfg_pieces_test.dart` (groupe réécrit : une seule source, compteurs, ancien registre, droits), `cfg_parite_test.dart`, `parite_ecrans_test.dart`, `m1_test.dart`.

## Vérifications et limites

- Lancés : `dart test` du domaine (tout vert sauf `assistant_mesure_test` « moins de 5 ms par reconnaissance », test de durée qui échoue quand la machine est chargée par d'autres suites ; il n'est pas touché par ces chantiers), `TZ=UTC flutter test` des fichiers touchés, `parite_ecrans_test`, `cfg_parite_test`, `adaptations_navigation_test`, `parite_hubs_test`, `coque_droits_test`, cliquets `controle-identite` (0), `inventaire-en-dur --cliquet`, `roles_en_dur_global_test`.
- NON vérifié : suite complète du poste, banc de synchronisation (`npm run banc:*`) pour la nouvelle collection `elementsReference` (famille A déclarée dans `mere.dart` et `mere.js`, non rejouée), schéma PostgreSQL de la mère (aucune table `elements_reference` : la mère Dart stocke les collections de façon générique, à confirmer sur PostgreSQL), essai dans l'application réelle, manuels et captures.
- Les trois chantiers 1 à 4 partagent le kit de formulaire (`requisSi`, `refuser`, `saisieLibre`, `suggestions`) ; les commits sont dans l'ordre 1, 4, 3, 2, 5 (le 4 porte le référentiel que le 3 et le 2 utilisent).
