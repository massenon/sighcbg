# Formulaires patient, GED, visites de médecine du travail, éléments médicaux, certificats (23/11/2026)

Demandes de la Direction du 23/11/2026, cinq chantiers, un commit par chantier.

## 1. Modale « Ajouter un document au dossier » (GED / M1)

- **Type « Autres »** : ajouté au référentiel semé des types de document (`patTypesDocument`, domaine) et toujours proposé EN DERNIER (`patTypesDocumentOrdonnes`, utilisé par la modale et par le filtre « Type de document » : un type ajouté plus tard ne passe jamais après lui). Catégorie sensible du type : `notes_consultation` (comme l'ordonnance), **provisoire, à valider par la Direction** (`docCategoriesDesTypes`).
- **Titre du document** : champ texte « Titre du document », enregistré sur la fiche (`titre`). Obligatoire quand le type est « Autres » (refus nommé `TITRE_DOCUMENT_REQUIS`, motif et geste, posé sur le champ), facultatif sinon. Le kit de formulaire gagne `ChampDef.requisSi` (obligation sous condition, astérisque dynamique) et `ControleurFormulaire.refuser`.
- **Affichage** : nouvelle colonne « Titre » dans la bibliothèque (le titre, sinon le nom du fichier, sinon le type : `patTitreAffiche`), titre du tiroir de détail et de la fiche imprimée, ligne « Titre » et « Type » au détail. **Recherche** : le titre est cherché avec le texte du scan.
- Aucun type n'est supprimé ni renommé ; les documents existants n'ont pas de titre et s'affichent comme avant (nom du fichier).

Fichiers : `packages/domaine/lib/src/patients/pat_patients.dart`, `.../documents/doc_regles.dart`, `apps/poste/lib/kit/formulaire.dart`, `apps/poste/lib/modules/m1/documents.dart`.
Tests : `packages/domaine/test/documents_titre_autres_test.dart`, `apps/poste/test/documents_scans_test.dart` (modale : « Autres » dernier, titre obligatoire, titre affiché à la place du nom de fichier).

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
