# Dossier opératoire repris (24/11/2026, image 155)

L'écran « Dossier opératoire » n'affichait que deux bandeaux. Il est repris avec son design et son contenu, sans bandeau explicatif.

## Sans intervention choisie
- Sélecteur du kit (`FicheSansSelectionSigh`) : recherche par patient, acte, salle ou référence ; filtres Date (aujourd'hui, à venir, passées), Salle, Statut ; tri par date décroissante.
- Colonnes : patient (et code), intervention, date et heure, salle, équipe, statut, complétude du dossier (« 4/13 », avec le nombre d'étapes manquantes). Trois indicateurs : programmées, en cours, dossiers à compléter.
- Aucune intervention : état vide utile et bouton « Programmer » vers « Programmation du bloc », absent sans le geste de programmer.

## Avec une intervention
- Ouverte depuis la liste de l'écran, ou depuis le tiroir de « Programmation du bloc » (même vue `DossierOperatoireVue`).
- En-tête : patient, code, âge, allergies en alerte (pastilles), intervention, salle, date, équipe, état, urgence, barre de complétude et pastille « n manquantes ». Commandes : « Changer d'intervention », « Démarrer » et « Terminer » (absentes sans droit d'édition). Démarrer sans consentement garde le refus nommé `CONSENTEMENT_REQUIS`, sauf urgence.
- Trois onglets, une carte par étape (état À faire, En cours, Fait, Manquant ; Sans objet si l'intervention est annulée), bouton qui ouvre l'écran propriétaire (absent sans le droit d'écran) :
  - Pré-opératoire : consentement (texte validé en vigueur en éditeur riche lecture seule, signature, révocation), consultation pré-anesthésique, bilan, consigne de jeûne.
  - Per-opératoire : check-liste d'entrée, compte rendu opératoire, compte rendu d'anesthésie, check-liste de sortie, équipe affectée.
  - Post-opératoire : surveillance et constantes, salle de réveil, prescriptions, décision de sortie de salle.
- Le dossier LIT les fiches existantes : la lecture n'écrit rien (testé : fiches et journal inchangés).

## Règle des états (domaine, `bloc_parcours.dart`)
Fiche trouvée : Fait. Absente : Manquant si la phase est passée (intervention en cours pour le pré-opératoire ; terminée pour les deux premières phases), En cours pour la phase du moment (intervention en cours ou terminée), À faire sinon. Une étape manquante est signalée, jamais bloquante.

## Limites
- Le matériel n'a aucune fiche source dans le poste : il n'est pas une étape (rien d'inventé).
- Rattachement des fiches : par `interventionId`, à défaut par patient et jour (comme avant) ; bilan et prescriptions par patient, à la date de l'intervention ou après.
- Boutons du héros : Admissions, Mon service, Programmation du bloc (table `boutons_heros.dart`).
- Test existant en échec sans rapport : « Mon service » tablette (débordement de `barre_superieure.dart`), présent aussi sur la branche principale.

## Fichiers
`packages/domaine/lib/src/hospitalisation/bloc_parcours.dart` (+ `test/bloc_parcours_test.dart`), `apps/poste/lib/modules/m3/bloc_dossier.dart`, `apps/poste/test/m3_bloc_dossier_test.dart`. Captures : `docs/modifications/captures-direction-2026-11-24/155-apres-*.png`.
