# Recherche → fiche : le résultat ouvre la fiche de l'élément (Direction, 23/11/2026)

Demande : retrouver un patient, un fournisseur, un agent, une compagnie d'assurance, une facture, un médicament, un acte, un certificat ou une attestation, un résultat de laboratoire, et **tomber sur sa fiche** (identité, historiques, actions), pas sur une liste. Les fiches qui manquent sont créées.

## 1. Étude (état avant)

La recherche globale (Ctrl K, `apps/poste/lib/shell/recherche_globale.dart`, fonction `rechercheGlobale`) indexait les écrans, les rubriques et sept familles d'éléments, plafonnées à quatre ou cinq lignes. Chaque famille menait à l'**écran de liste** de son module (sauf deux onglets de `cfg-tarifs`). Aucune ouverture par identifiant. Les droits étaient ceux de la liste.

| Type | (a) Indexé avant ? | (b) Le clic menait à | (c) Fiche représentative avant ? |
|---|---|---|---|
| Patient | oui (nom, prénom, code) | `m1-patients` (liste) | **oui** : `FichePatient` (onglets : administratif, médical, soins, hospitalisation, maternité, laboratoire, imagerie, ordonnances, financier…), écran `m1-patient-profil` (sélecteur) |
| Personnel (agent) | oui (nom, matricule, poste) | `m10-personnel` (liste) | **oui** : `FicheEmploye` (7 onglets), écran `m10-employe-profil` (sélecteur) |
| Fournisseur | oui (nom, code), depuis 24/11 | `m7-fournisseurs` (liste) | partielle : tiroir `detailFournisseur` de la liste (identité, KPI, commandes), pas d'écran |
| Compagnie d'assurance | oui (nom, sigle) | `m9-compagnies` (liste) | partielle : tiroir `_detail` (coordonnées, assurés, factures), pas d'écran |
| Facture (patient) | **non** | — | partielle : tiroir `detailFacture` du registre `m8-factures` |
| Facture (fournisseur) | **non** | — | non : ligne du registre `m7-factures-fournisseurs` |
| Médicament / produit | oui (désignation, code) | `m6-produits` (liste) | partielle : tiroir `detailProduit` (fiche, lots FEFO, mouvements) |
| Acte / prestation | oui (libellé, secteur, code) | `cfg-tarifs`, onglet « actes » | non : lignes du catalogue tarifaire, versions dans un autre écran |
| Certificat / attestation | **non** | — | partielle : tiroir du registre `m1-pieces` |
| Résultat de laboratoire | **non** (les « Analyses » indexées sont le catalogue tarifaire) | — | partielle : tiroir `detailDemande` de `m5-resultats` |

## 2. Ce qui est fait

### Mécanisme
- **Domaine** (`packages/domaine/lib/src/recherche/recherche_fiches.dart`, Dart pur) : `TypeFiche` (les neuf types, pastille, pluriel, préfixe de filtre), `EntreeRecherche`, `RechercheFiches` : `analyser` (« Patients : dupont » → type + terme), `rangDe` (0 identique, 1 commence par, 2 début de mot, 3 contient ; pluriel, casse et accents indifférents ; plusieurs mots répartis sur les champs), `chercher` (filtre par DROIT : le prédicat `autorise(écran de la fiche)` est reçu, une entrée dont la fiche n'est pas ouverte au rôle n'est jamais proposée ; groupes classés par meilleur rang). `correspondRecherche` du poste délègue maintenant à `RechercheFiches.correspondTolerant` (une seule règle).
- **Index** (`apps/poste/lib/shell/entrees_recherche.dart`) : une entrée par élément pour les neuf types, avec l'écran de SA fiche. Champs : nom, code, numéro, référence, sigle, matricule, patient. Le résultat de laboratoire n'est indexé que pour un rôle qui lit `resultats_analyses`.
- **Ouverture par identifiant** (`apps/poste/lib/kit/cible_fiche.dart`) : la recherche dépose une `CibleFiche(type, id, écran)`, la coque ouvre l'écran de la fiche (seulement s'il est ouvert au rôle), l'écran la **prend** à son ouverture ou la reçoit s'il est déjà ouvert. Aucune liste filtrée.
- **Modal** : résultats groupés par type, pastille du type, libellé, sous-titre utile (facture : patient · montant · règlement ; produit : code · stock ; acte : secteur · tarif en vigueur ; résultat : examen · patient · date · état), puces de filtre (« Patients : … »), **Entrée ouvre le premier résultat**. Les six familles de liste remplacées ne s'affichent plus ; « Analyses » (catalogue), « Plan comptable », « Prescripteurs » restent.
- La fonction `rechercheGlobale` garde son comportement historique quand `fiches: false` (forme des vecteurs de parité de la maquette, `barre_vecteurs_test.dart` inchangé) ; le modal appelle `fiches: true`.

### Fiches
- Patient et agent : fiches existantes, **réutilisées** (`m1-patient-profil`, `m10-employe-profil` s'ouvrent maintenant sur l'identifiant demandé).
- Nouvelles, `apps/poste/lib/modules/fiches/` (un écran-sélecteur générique `EcranFicheParId` + un corps par type), ajoutées au manifeste par `DonneesNavigation.adapterManifeste`, **droits dérivés** de l'écran de liste voisin du même module (aucune entrée dans `rbac.json`) :

| Écran | Dérive de | Contenu |
|---|---|---|
| `m8-facture-fiche` | `m8-factures` | en-tête, lignes, versements, avoirs, pièces liées, journal ; imprimer |
| `m7-facture-fournisseur-fiche` | `m7-factures-fournisseurs` | en-tête, lignes de la commande, écritures, journal |
| `m7-fournisseur-fiche` | `m7-fournisseurs` | tiroir existant (identité, coordonnées, conditions, commandes) + factures et paiements + journal |
| `m9-compagnie-fiche` | `m9-compagnies` | tiroir existant (coordonnées, assurés, factures, créance) + souscripteurs, taux de couverture, factures mères, journal |
| `m6-produit-fiche` | `m6-produits` | tiroir existant (référentiel, lots et péremptions, mouvements) + prix + commandes + journal |
| `cfg-acte-fiche` | `cfg-tarifs` | identité, tarif en vigueur (« à valider » si absent), versions datées, factures qui l'utilisent, journal |
| `m1-piece-fiche` | `m1-pieces` | pièce, mentions (sous droit), autres pièces du patient, impression, journal |
| `m5-resultat-fiche` | `m5-resultats` | résultat (sous droit `resultats_analyses`), validation, comparatif des antériorités, impression, journal |

Le journal d'audit filtré sur l'élément n'est montré qu'au rôle qui voit `m14-audit` ; chaque bouton d'action n'existe que si le rôle voit l'écran visé (commande absente, pas grisée). Écart voulu daté déclaré dans `parite_ecrans_test.dart` (`ecransDeLaCible`).

## 3. Limites corrigées (23/11/2026, suite)

| Limite annoncée | Correction |
|---|---|
| Produit : « allergies liées » | Champ `allergenes` (liste, « Substances / allergènes concernés ») sur la fiche produit, alimenté par le référentiel des allergies (`elementsReference`, saisie libre qui l'enrichit) ; éditable au formulaire du référentiel et depuis la fiche (commande ABSENTE sans le droit de modifier `m6-produits`). Domaine : `allergenesEnConflit(produit, patient)` ; `delivrerLignes(patient:)` refuse la délivrance par `RefusDelivrance` nommé **`ALLERGIE_PATIENT`** (motif + geste) quand le patient porte l'une des allergies : même mécanisme de refus que la règle de blocage existante (ligne non réglée, RG-03), rien n'est écrit. Pose `patient:` dans `ecrireDelivrance` (les deux pharmacies et la file de dispensation). |
| Fournisseur : « documents » | Carte « Documents » sur `m7-fournisseur-fiche` : documents de la bibliothèque (`documents`, GED) rattachés (nature « Fournisseur », code), ouverture de la fiche du document, « Rattacher un document » (met à jour le document existant, jamais de copie) sous le droit de modifier la fiche ; la carte n'existe que pour un rôle qui voit `ged-bibliotheque`. |
| Prescripteurs, Analyses (catalogue), Plan comptable | Trois types de fiche de plus (douze au total) : `m14-soignant-fiche` (dérive de `m14-soignants` : habilitations, secteurs, ordonnances, analyses prescrites, journal), `cfg-analyse-fiche` (dérive de `cfg-tarifs` : tarif en vigueur, versions, demandes, journal), `m12-compte-fiche` (dérive de `m12-plan-comptable` : intitulé, classe, solde, mouvements de l'exercice, journal). Indexés, pastille, filtres `Prescripteurs :`, `Analyses :`, `Comptes :` ; les anciennes familles de liste du modal sont remplacées. |
| Fiches patient et agent : journal d'audit | `journalFiche` ajouté sous `FichePatient` (références : code, id) et sous `FicheEmploye` (matricule, id, nom), visible du seul rôle qui voit `m14-audit`. |
| Certificat : annulation motivée | Bouton « Annuler la pièce (motif obligatoire) » sur `m1-piece-fiche` : même geste que le registre (`confirmerAvecMotif`, archivage logique annulable, `_motifArchivage`), ABSENT sans le droit d'annuler de l'écran ; une pièce annulée affiche son motif (RG-14). |
| Boutons « Fiche du patient » | Ouvrent maintenant la fiche de CE patient (cible déposée), plus un écran sans identifiant. |

Tests : `packages/domaine/test/allergie_delivrance_test.dart`, `recherche_fiches_test.dart` ; `apps/poste/test/fiches_complements_test.dart`.

## 4. Limites restantes
- Non vérifié à l'écran ; suite complète du poste non rejouée.
- Le refus `ALLERGIE_PATIENT` n'a pas de dérogation motivée : la correction passe par le prescripteur (ordonnance) ou par le dossier du patient. À arbitrer par la Direction si une dérogation est voulue.
- Le lien repose sur le libellé de l'allergie (comparaison sans casse ni accents) : une substance saisie sous un autre nom n'est pas rapprochée.
- Le rattachement d'un document est lu sur la nature « Fournisseur » et le code du fournisseur ; le dépôt de nouveaux documents reste au workflow de la GED.
- Fiche compagnie : « conventions » = convention et garanties lues telles quelles.
- Mobile et mère : l'index est du poste ; la logique de rang est dans le domaine, partageable.
