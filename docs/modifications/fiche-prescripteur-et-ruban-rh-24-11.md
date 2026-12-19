# Fiche prescripteur / exécutant et ruban RH (24/11/2026, image 150)

## Déplacement
- `m14-soignants` (« Prescripteurs & exécutants de soins ») et `m14-soignant-fiche` quittent le ruban Système pour le ruban RH, dans une rangée secondaire du module M14 nommée « Personnel de soins », placée après « Ressources humaines ».
- Le reste de « Sécurité & Utilisateurs » (utilisateurs, rôles, sessions, audit, sauvegardes, tâches) ne bouge pas.
- Mise en oeuvre : `DonneesNavigation.adapterManifesteJson` (étape 5, idempotente) ; le manifeste engendré n'est pas modifié. La fiche suit son écran modèle (`ecransAjoutes`).
- Droits RBAC inchangés (administrateur, direction, DAF) : le rôle RH ne voit pas l'écran. Fil d'Ariane, recherche globale, plan du site et hub M14 lisent le manifeste adapté.
- Boutons du héros (`boutons_heros.dart`) : Personnel, Utilisateurs, Habilitations (chacun absent sans le droit).
- Manuel utilisateur (catalogue) : chemin corrigé.

## Fiche
- Sans sélection : trois indicateurs et un tableau de choix (recherche par nom, matricule, fonction, secteur ; filtres fonction, secteur, statut ; avatar, matricule, fonction, rôle de soin, secteurs, statut). Aucun soignant : état vide qui dit d'où ils viennent, avec « Ouvrir le personnel », « Déclarer un soignant » et « Importer » selon les droits.
- Avec sélection : en-tête (avatar, nom, fonction, matricule, statut, commandes), indicateurs (ordonnances, analyses prescrites, dernière activité), onglets Habilitations, Secteurs, Ordonnances, Analyses prescrites, Journal (absent sans le droit du journal), états vides par onglet. Lecture seule ; l'archivage reste RG-14 dans la liste.
- Code : `apps/poste/lib/modules/fiches/fiche_prescripteur.dart`. Tests : `apps/poste/test/fiche_prescripteur_test.dart`.

## Captures
`docs/modifications/captures-direction-2026-11-24/` : `image-150.png` (avant), `150-apres-sans-selection-vide.png`, `150-apres-sans-selection-soignants.png`, `150-apres-fiche-selectionnee.png`.

## Toutes les fiches sans sélection (image 151)
- Composant du kit `FicheSansSelectionSigh` (`apps/poste/lib/kit/fiche_sans_selection.dart`) : sélecteur (recherche, filtres, tri, indicateurs) ou état vide utile (ce que c'est, d'où viennent les éléments, commandes vers la liste et l'import, absentes sans le droit).
- Utilisé par `EcranFicheParId` (facture, facture fournisseur, fournisseur, compagnie, produit, acte, certificat / attestation, résultat, analyse, compte) et par la fiche prescripteur. `DefFiche` gagne `colonnes`, `jeuImport`, `videIndice`.
- Une fiche ouverte AVEC un identifiant (liste, recherche, bouton) s'ouvre comme avant ; sans identifiant, elle ne choisit plus le premier élément d'office.
- Captures : `image-151.png` (avant), `151-apres-fiche-certificat-sans-selection.png`, `151-apres-fiche-certificat-vide.png`.
- Non repris : fiche patient (`m1-patient-profil`) et fiche employé (`m10-employe-profil`), écrans propres qui ne passent pas par `EcranFicheParId`.
