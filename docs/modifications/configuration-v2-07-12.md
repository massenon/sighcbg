# Configuration v2 (07/12/2026)

Relevé des 32 écrans de la spécification du module Configuration : aucun écran absent, 29 incomplets. Ce lot complète les chantiers 0 à 8 et une partie du 9. Le même code est porté dans l'autre installation (seule l'identité diffère).

## Ce qui change

| Chantier | Écran(s) | Changement | Fichiers principaux |
|---|---|---|---|
| 0 Nomenclatures | Pathologies & morbidité, Catalogue de l'imagerie, compte rendu d'imagerie | Trois jeux d'import du moteur commun : CIM-10 (`pathologies-cim10`, chaque code « à valider »), BI-RADS (`birads`), tranches d'âge du ministère (`tranches-age`, une nouvelle version datée de `consultation.tranchesAgeMorbidite`). Écrans `imp-pathologies`, `imp-birads`, `imp-tranches-age` ajoutés par `ecransAjoutes` (droits de `m2-pathologies` et `cfg-imagerie-catalogue`). Onglet « BI-RADS » : graine ACR 0 à 6 sans conduite à tenir, « à valider par le radiologue », semable. Carte « Classification BI-RADS » au compte rendu de mammographie et d'échographie mammaire (relevée sous `birads`). Aucune nomenclature livrée, aucune tranche inventée. | `domaine/.../import/jeux_import_nomenclatures.dart`, `imagerie/img_birads.dart`, `m2/cs_pathologies.dart`, `m2/cr_saisie.dart`, `cfg/cfa_imagerie.dart`, `core/donnees_navigation.dart` |
| 1 Groupe de taxe DGI | Tarifs et prix, fiche acte, fiche analyse, catalogue d'imagerie, types de certificats, tarifs de consultation | Champ `groupeTaxe` sur la fiche tarifée (une seule source), VIDE par défaut (« À régler (comptable) »), choisi dans le référentiel e-MCF en vigueur. À la caisse : groupe déjà figé > groupe de la prestation > table par catégorie > groupe global. | `mecef/emecef_config.dart`, `caisse/emission.dart`, `cfg/cfg_groupe_taxe.dart`, `m8/facturation.dart`, `donnees/tarifs_poste.dart` |
| 2 Identité légale | Identité & papier à en-tête, Papier à en-tête officiel | Mention d'activité (`activite`), BP, numéro d'employeur CNSS (gardé dans le paramètre daté `paie.numeroEmployeurCnss`, une seule source pour les bulletins), bouton « Aperçu du ticket 80 mm » (le même que la configuration MECeF). | `cfg/cfa_identite.dart`, `m11/pai_commun.dart` |
| 3 Natures fiscales | Natures de facture (onglet « Natures fiscales »), Numérotation des pièces | Avec MECeF : facture de vente (FV), avoir (FA), facture à un tiers (FV) ; pro-forma non normalisée. Sans MECeF, « Non fiscalisé » : relevé récapitulatif d'assurance, bon M10. Préfixe, compteur et prochain numéro lus au référentiel de numérotation. Règles de normalisation inchangées. | `configuration/cfa_natures_fiscales.dart`, `cfg/cfa_natures.dart`, `cfg/cfb_numerotation.dart` |
| 4 Rappels | Rappels & messages (onglet « Déclencheurs ») | Rendez-vous J-n (n = 1 par défaut), patiente perdue de vue en CPN (délai de la maternité, à valider par la sage-femme), relance assurance niveaux 1 à 3 (délais vides). Canal interne, SMS ou courriel ; l'écran dit ce qui n'est pas branché (SMS hors rendez-vous, courriel). | `configuration/cfg_rappels.dart`, `cfg/cfa_rappels.dart` |
| 5 Règles versionnées | Règles métier versionnées, Paramètres | Statut « Validé » / « À valider » de chaque paramètre (validation = fiche ajoutée visant UNE version), date d'effet, auteur, historique. Le tableau figé des deux notes de service est remplacé par les paramètres réels. Nouveaux paramètres : plafond des avances (`paie.plafondAvanceMoisSalaire`, 3 par défaut, lu par le contrôle des avances), cotisation des événements (`rh.cotisationEvenements`, vide, à valider). Seuil de perte sur créance et validité des badges y figurent. | `configuration/cfg_regles_versionnees.dart`, `paie/pai_moteur.dart`, `cfg/cfg_regles_versionnees.dart`, `cfg/cfb_regles.dart`, `cfg/cfg_parametres.dart`, `m11/pai_heures_avances.dart` |
| 6 Tarifs et prix | Tarifs et prix | Filtres code, service, catégorie, groupe de taxe, état ; colonnes centre de coût et remboursable (M9) ; rattachement au centre de coût ; révision par lot (pourcentage ou montant, aperçu avant / après, une proposition datée par ligne, jamais de réécriture ; médicaments exclus). | `tarifs/tarifs_revision_lot.dart`, `cfg/cft_tarifs.dart` |
| 7 Organisation | Organisation & organigramme | Pôle, type d'unité (clinique, technique, administratif), centre de coût, statut ; filtres pôle, type, statut. Chef de service désigné à une date (liste datée, jamais réécrite). Fonction du domaine `chefDuService(serviceId, date, services:)`. Le geste `viser_service` existe déjà (`validation/visa_service.dart`) : non dupliqué. | `organisation/org_unites.dart`, `cfg/cfa_organisation.dart` |
| 8 Papier à en-tête | Papier à en-tête officiel | Marges, en-tête, pied et filigrane pour A4 portrait, A4 paysage, A5, ticket 80 mm (paramètres datés `impression.papier.<format>`, graine = valeurs du moteur, à valider). Lus par l'impression (A4 et ticket) ; test d'impression PDF par format. | `impression/papier_formats.dart`, `impression/papier_poste.dart`, `impression/pdf.dart`, `cfg/cfa_identite.dart` |
| 9 Finitions (partiel) | Opérateurs GSM, types de pièces, centres de coûts, imagerie | Code marchand, sous-compte 552x « à valider par le comptable », colonnes du relevé CSV ; module cible et caractère obligatoire des pièces ; services et prestations liés à chaque centre ; région et préparation des examens d'imagerie. | `cfg/cfg_operateurs_gsm.dart`, `cfg/cfa_pieces.dart`, `cfg/cfb_centres.dart`, `cfg/cfa_imagerie.dart` |

## Nouvelles collections (à déclarer dans la synchronisation)

- `categoriesBirads` (configuration, la mère écrit).
- `validationsParametres` (configuration, la mère écrit, ajout seul).

## Reste du chantier 9

Notifications (module, niveau, rôle destinataire), « Mon compte » (historique des connexions), échanges entre postes (postes détectés, test de liaison, journal), paramètres du poste (douchette, imprimante A4), fiche acte modifiable (durée, « Dupliquer », catégorie de la cascade), fiche analyse modifiable (paillasse, réactif, valeurs de référence par sexe et âge), statistiques d'usage des modules, sonorisation (mélodie, format d'annonce).

## Valeurs à valider

| Valeur | Qui tranche |
|---|---|
| Groupe de taxe de chaque prestation (vide) | Comptable |
| Sous-compte 552x de chaque opérateur | Comptable |
| Délais de relance assurance niveaux 1 à 3 (vides) | Comptable et Direction |
| Cotisation des événements (vide) | Direction |
| Marges, en-tête, pied, filigrane par format (graine du moteur ; A5 = A4) | Direction |
| Catégories BI-RADS semées (ACR 0 à 6) et conduites à tenir | Radiologue |
| Délai « perdue de vue » en CPN (30 jours, réglage existant) | Sage-femme |
| CIM-10 importée (chaque code) | Directeur Médical |
| Tranches d'âge (fichier du ministère) | Direction |
| Seuil de perte sur créance (vide, existant) | Direction |
