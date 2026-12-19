# Spécialités et médecine du travail, deuxième lot (07/12/2026)

Spécification de référence : `UPDATED_SCREEN.txt`, lignes 1 à 90 (Spécialités, 15 écrans ; Médecine du travail, 3 écrans ; circuit et recette). Les mêmes changements sont faits dans les deux dépôts, à l'identique.

## Identité

- `spec_donnees.dart` n'écrit plus de nom de clinique. La provenance posée sur chaque fiche (`specSource`) est maintenant neutre : « Modèle de consultation livré — tenu par la Direction depuis l'écran « Spécialités » ». Le jeu livré `specialites.json` a été mis à jour sur cette provenance et sur les modèles enrichis.

## Domaine : `packages/domaine/lib/src/specialites/spec_calculs.dart` (nouveau)

- Outils déclarés par la fiche (`outils`, une donnée) : réfraction, posologie, IPSS, DAS28, suivi métabolique, ECG, séances, vaccination, bilan du travail (`specCodesOutils`, `specOutilsDe`).
- Formules publiques uniquement :
  - IPSS : somme des 7 items cotés de 0 à 5, avec les bandes 0-7, 8-19 et 20-35 ;
  - DAS28 : formules officielles VS et CRP, seuils 2,6, 3,2 et 5,1.
  
  Un score incomplet est « non calculable », jamais égal à zéro.
- Posologie au poids : c'est une aide de calcul seulement. La dose par kilo est saisie par le praticien, le plafond est dit à l'écran, et rien n'est écrit sur une ordonnance.
- Réfraction : sphère, cylindre et axe pour chaque œil, plus l'addition, avec leurs bornes et un pas de 0,25. L'axe est exigé dès que le cylindre n'est pas nul. La formule imprimée suit le modèle « +1,25 (−0,50 à 90°) ».
- Séances (kinésithérapie, orthophonie) :
  - la série en cours s'ouvre à la dernière consultation qui porte des séances prévues ;
  - les séances sont numérotées d'office ;
  - l'alerte suit le paramètre de la fiche `seancesAlerteAvant`, vide par défaut (alerte à l'épuisement) ;
  - au-delà de la prescription, la séance est refusée (`SEANCES_EPUISEES`) jusqu'au renouvellement.
- Rappel de vaccination : le délai « proche » vient du paramètre de la fiche `rappelAlerteJours`. Vide, aucun délai n'est inventé.
- Filtres avancés (`specFiltrer`) : période, patient, praticien (par `medecinId`, ou par le nom pour les fiches anciennes) et statut de facturation.
- Médecine du travail :
  - statut de la visite : Planifiée, Réalisée ou Facturée à l'entreprise ;
  - campagne (`mdtPlanCampagne`) : un rendez-vous par salarié, jamais deux ;
  - lignes de la facture groupée (`mdtLignesFactureGroupee`), qui s'appuient sur `tiersLignesFacturables`. Une visite déjà portée sur une facture n'est jamais refacturée ;
  - lecture d'un CSV de salariés (`mdtLireCsvSalaries`).

## Modèles (`spec_donnees.dart`)

| Spécialité | Ajouts au modèle |
|---|---|
| Médecine du travail | Bilan biométrique : vision, audiogramme, spirométrie |
| Santé publique | Lot, dose et date de rappel du vaccin |
| Urologie | IPSS |
| Rhumatologie | DAS28 |
| Ophtalmologie | Réfraction et type de correction |
| Pédiatrie | Champs de l'aide de posologie |

Les fiches d'endocrinologie, de cardiologie, de kinésithérapie et d'orthophonie déclarent leurs outils.

## Poste

### Praticiens (`sp_commun.dart`, `sp_repertoire.dart`)

- Le filtre `fonction == 'medecin'` disparaît. Les praticiens viennent de la liste partagée `praticiens()` (RH et soignants, sans doublon).
- Sans rattachement, la liste propose les prescripteurs, selon la capacité lue. Une fiche peut aussi admettre des fonctions (`fonctionsPraticiens`) ou rattacher n'importe quel agent, par exemple un kinésithérapeute ou un orthophoniste.
- La liste « Praticien » a pour valeur l'identifiant du praticien. La consultation et le rendez-vous mémorisent `medecinId` en plus du nom.

### Écrans génériques (`sp_ecrans.dart`)

- Filtres : période, praticien et statut. L'export suit les filtres.
- Le détail montre :
  - en tête, les constantes de l'accueil ;
  - les aides de calcul (scores, posologie, réfraction, séances, rappel, évolution de l'HbA1c et du poids) ;
  - un bloc « Prescrire » qui ouvre les écrans existants (ordonnance, laboratoire, imagerie, soins), puis revient à la consultation.
- Pièces à imprimer : ordonnance de lunettes et certificat de vaccination. Le compte rendu reprend les constantes et les aides de calcul ; l'aperçu permet « Enregistrer sous ».

### Référentiel (`sp_repertoire.dart`)

- Nouveaux champs : chef de service ou médecin référent (personnel RH), section analytique (centres de coûts), seuil d'alerte des séances, outils.
- Le tarif est lu au référentiel tarifaire ; sans prix en vigueur, il s'affiche « à valider ».
- Nouvelles colonnes « Ce mois » et filtres « Médecin référent » et « Tarif ».

### Médecine du travail (`sp_travail.dart`)

- Les visites planifiées entrent au registre. Une visite réalisée depuis un rendez-vous de campagne devient cette visite, sans en créer une seconde.
- Nouveaux filtres : entreprise, statut et médecin.
- Commande « Planifier une campagne ».
- Commande « Facturer l'entreprise » (INT-FIN-02), présente seulement avec le geste `emettre_facture_tiers`. Elle produit une facture à un tiers groupée en brouillon :
  - le tiers est lié au souscripteur M9 (`souscripteurId`), avec un nom et un IFU lus, jamais ressaisis ;
  - l'AIB, l'émission, la normalisation et le règlement par virement ou chèque suivent dans « Factures à un tiers » ;
  - les visites reçoivent `factureTiersId`.
- La fiche d'aptitude imprimée dit qu'elle ne mentionne que l'aptitude (secret médical).

## Tests

- `packages/domaine/test/spec_calculs_test.dart`
- `apps/poste/test/specialites_v2_test.dart`

## Reste à faire

- Import CSV dans l'écran : la lecture existe dans le domaine, mais la création des dossiers patients relève de M1.
- Convention : forfaits, actes inclus, groupe de taxe et PDF.
- Export des aptitudes par entreprise.
- Pièce jointe ECG sur la consultation : aujourd'hui, l'écran renvoie aux documents du patient.
- Présélection du patient dans l'ordonnance (hunk à faire dans `cs_*`).
- Les postes déjà installés gardent leurs fiches d'avant (sans `outils` ni nouvelles questions). La Direction peut les compléter par « Modifier la fiche », sinon il faut une migration.
