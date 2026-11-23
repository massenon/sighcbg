# Formulaires patient, GED, visites de médecine du travail, éléments médicaux, certificats (23/11/2026)

Demandes de la Direction du 23/11/2026, cinq chantiers, un commit par chantier.

## 1. Modale « Ajouter un document au dossier » (GED / M1)

- **Type « Autres »** : ajouté au référentiel semé des types de document (`patTypesDocument`, domaine) et toujours proposé EN DERNIER (`patTypesDocumentOrdonnes`, utilisé par la modale et par le filtre « Type de document » : un type ajouté plus tard ne passe jamais après lui). Catégorie sensible du type : `notes_consultation` (comme l'ordonnance), **provisoire, à valider par la Direction** (`docCategoriesDesTypes`).
- **Titre du document** : champ texte « Titre du document », enregistré sur la fiche (`titre`). Obligatoire quand le type est « Autres » (refus nommé `TITRE_DOCUMENT_REQUIS`, motif et geste, posé sur le champ), facultatif sinon. Le kit de formulaire gagne `ChampDef.requisSi` (obligation sous condition, astérisque dynamique) et `ControleurFormulaire.refuser`.
- **Affichage** : nouvelle colonne « Titre » dans la bibliothèque (le titre, sinon le nom du fichier, sinon le type : `patTitreAffiche`), titre du tiroir de détail et de la fiche imprimée, ligne « Titre » et « Type » au détail. **Recherche** : le titre est cherché avec le texte du scan.
- Aucun type n'est supprimé ni renommé ; les documents existants n'ont pas de titre et s'affichent comme avant (nom du fichier).

Fichiers : `packages/domaine/lib/src/patients/pat_patients.dart`, `.../documents/doc_regles.dart`, `apps/poste/lib/kit/formulaire.dart`, `apps/poste/lib/modules/m1/documents.dart`.
Tests : `packages/domaine/test/documents_titre_autres_test.dart`, `apps/poste/test/documents_scans_test.dart` (modale : « Autres » dernier, titre obligatoire, titre affiché à la place du nom de fichier).
