# Inventaire des rubans, méga-menus et menus du poste

Engendré par `SIGH_INVENTAIRE=1 flutter test tool/inventaire_rubans_test.dart` (poste SIGH-CBG, 29/11/2026). Un **ruban** est un domaine de la barre ; un **méga-menu** est une rangée de ce ruban (un module) ; un **menu** est un écran de la rangée.

- **Réalisé** : l'écran est branché dans le poste (`ecransPortes`) ; une page d'accueil de module (hub) est engendrée.
- **À porter** : l'écran figure au manifeste de navigation mais n'a pas encore de réalisation dans le poste ; il s'affiche « à porter ». C'est la liste de travail pour SIGH-CNT.
- **Ajouté** : écran que le logiciel ajoute au ruban par rapport à la maquette (`DonneesNavigation.ecransAjoutes`) ; il n'a pas d'équivalent dans la maquette de départ.
- Les droits ne sont pas décidés ici : le ruban n'affiche que ce que la matrice des droits (`packages/rbac/data/rbac.json`) ouvre au rôle.

## Synthèse par ruban

| Ruban | Méga-menus | Écrans | Réalisés | À porter |
|---|---:|---:|---:|---:|
| Accueil | 6 | 28 | 28 | 0 |
| Soins | 5 | 25 | 25 | 0 |
| Examens | 2 | 27 | 27 | 0 |
| Hospitalisation | 2 | 22 | 22 | 0 |
| Maternité | 2 | 21 | 21 | 0 |
| Logistique | 2 | 33 | 33 | 0 |
| Caisse | 2 | 22 | 22 | 0 |
| Compta | 3 | 34 | 34 | 0 |
| Assurance | 3 | 22 | 22 | 0 |
| RH | 5 | 37 | 37 | 0 |
| Administration | 5 | 18 | 18 | 0 |
| Système | 4 | 54 | 54 | 0 |
| Poste mère | 7 | 45 | 44 | 1 |
| Pilotage | 3 | 40 | 40 | 0 |
| **Total** | 51 | **428** | **427** | **1** |

## Ruban « Accueil »

### Méga-menu « Accueil du jour » (`M2`)

| Menu (écran) | Identifiant | État | Réalisation dans le poste | Description |
|---|---|---|---|---|
| Venues du jour | `m2-venues-jour` | Réalisé · Ajouté | `EcranVenuesJour` (`lib/modules/m2/acc_jour_ecrans.dart`) |  |
| Tri à l’arrivée | `m2-tri-arrivee` | Réalisé · Ajouté | `EcranTriArrivee` (`lib/modules/m2/acc_jour_ecrans.dart`) |  |

### Méga-menu « Patients & constantes » (`M1`)

| Menu (écran) | Identifiant | État | Réalisation dans le poste | Description |
|---|---|---|---|---|
| Répertoire des patients | `m1-patients` | Réalisé | `EcranPatients` (`lib/modules/m1/patients.dart`) |  |
| Patient externe | `m1-externe` | Réalisé | `EcranExterne` (`lib/modules/m1/externe.dart`) |  |
| Constantes à l’accueil | `m1-constantes` | Réalisé | `EcranConstantes` (`lib/modules/m1/releves.dart`) |  |

### Méga-menu « RDV, Visites & Consultations » (`M2`)

| Menu (écran) | Identifiant | État | Réalisation dans le poste | Description |
|---|---|---|---|---|
| Registre des appels | `m2-registre-appels` | Réalisé | `EcranRegistreAppels` (`lib/modules/m2/ag_registres.dart`) |  |
| Agenda | `m2-agenda` | Réalisé | `EcranAgenda` (`lib/modules/m2/ag_agenda.dart`) |  |
| Rendez-vous & visites | `m2-rendezvous` | Réalisé | `EcranRendezVous` (`lib/modules/m2/ag_rendezvous.dart`) |  |
| File d’attente | `m2-file-attente` | Réalisé | `EcranFileAttente` (`lib/modules/m2/ag_file.dart`) |  |
| Écran d’appel des patients | `m2-affichage` | Réalisé | `EcranAffichage` (`lib/modules/m2/ag_file.dart`) |  |
| File par cabinet | `m2-file-cabinet` | Réalisé | `EcranFileCabinet` (`lib/modules/m2/ag_file.dart`) |  |
| Agenda du médecin | `m2-agenda-medecin` | Réalisé | `EcranAgendaMedecin` (`lib/modules/m2/ag_registres.dart`) |  |
| Consultations | `m2-consultations` | Réalisé | `EcranConsultations` (`lib/modules/m2/cs_consultations.dart`) |  |
| Consultations & soins à domicile | `m2-domicile` | Réalisé | `EcranDomicile` (`lib/modules/m2/ag_registres.dart`) |  |

### Méga-menu « Hospitalisés et lits » (`M3`)

| Menu (écran) | Identifiant | État | Réalisation dans le poste | Description |
|---|---|---|---|---|
| Plan des lits | `m3-plan-lits` | Réalisé | `EcranPlanLits` (`lib/modules/m3/hos_plan_lits.dart`) |  |
| Chambres & lits | `m3-chambres` | Réalisé | `EcranChambres` (`lib/modules/m3/hos_chambres.dart`) |  |
| Visites aux hospitalisés | `m3-visites-patients` | Réalisé | `EcranVisitesPatients` (`lib/modules/m3/surv_visites.dart`) |  |
| Sorties d’hospitalisation | `m3-sorties` | Réalisé | `EcranSorties` (`lib/modules/m3/bloc_sorties.dart`) |  |
| Sortie contre avis médical | `m3-sortie-avis-medical` | Réalisé | `EcranSortieAvisMedical` (`lib/modules/m3/bloc_avis_medical.dart`) |  |

### Méga-menu « Courriers & orientation » (`M13`)

| Menu (écran) | Identifiant | État | Réalisation dans le poste | Description |
|---|---|---|---|---|
| Courriers (départ / arrivée) | `m13-courriers` | Réalisé | `EcranCourriers` (`lib/modules/m13/adm_registres.dart`) |  |
| Répertoire des ambulances | `m13-repertoire-ambulances` | Réalisé | `EcranRepertoireAmbulances` (`lib/modules/m13/adm_vues.dart`) |  |

### Méga-menu « Tarification & information patient » (`CFG`)

| Menu (écran) | Identifiant | État | Réalisation dans le poste | Description |
|---|---|---|---|---|
| Référentiel tarifaire public | `cfg-tarifs` | Réalisé | `EcranTarifsEtPrix` (`lib/modules/cfg/cft_tarifs.dart`) |  |
| Fiche acte / prestation | `cfg-acte-fiche` | Réalisé · Ajouté |  |  |
| Fiche analyse | `cfg-analyse-fiche` | Réalisé · Ajouté |  |  |
| Catalogue de l’imagerie | `cfg-imagerie-catalogue` | Réalisé | `EcranImagerieCatalogue` (`lib/modules/cfg/cfa_imagerie.dart`) |  |
| Natures de facture | `cfg-natures-facture` | Réalisé | `EcranNaturesFacture` (`lib/modules/cfg/cfa_natures.dart`) |  |
| Types de pièces certifiantes | `cfg-types-piece` | Réalisé | `EcranTypesPiece` (`lib/modules/cfg/cfa_pieces.dart`) |  |
| Registre des certificats délivrés | `cfg-certificats` | Réalisé | `EcranCertificats` (`lib/modules/cfg/cfa_pieces.dart`) |  |

## Ruban « Soins »

### Méga-menu « Patients & Dossier médical » (`M1`)

| Menu (écran) | Identifiant | État | Réalisation dans le poste | Description |
|---|---|---|---|---|
| Répertoire des patients | `m1-patients` | Réalisé | `EcranPatients` (`lib/modules/m1/patients.dart`) |  |
| Fiche patient | `m1-patient-profil` | Réalisé | `EcranPatientProfil` (`lib/modules/m1/patients.dart`) |  |
| Patient externe | `m1-externe` | Réalisé | `EcranExterne` (`lib/modules/m1/externe.dart`) |  |
| Constantes à l’accueil | `m1-constantes` | Réalisé | `EcranConstantes` (`lib/modules/m1/releves.dart`) |  |
| Antécédents & allergies | `m1-antecedents` | Réalisé | `EcranAntecedents` (`lib/modules/m1/releves.dart`) |  |
| Éléments médicaux | `m1-elements-medicaux` | Réalisé · Ajouté | `EcranElementsMedicaux` (`lib/modules/m1/elements_medicaux.dart`) |  |
| Fiches de référence | `m1-reference` | Réalisé | `EcranReference` (`lib/modules/m1/releves.dart`) |  |
| Fiches de contre-référence | `m1-contre-reference` | Réalisé | `EcranContreReference` (`lib/modules/m1/releves.dart`) |  |
| Certificats & attestations | `m1-pieces` | Réalisé | `EcranPieces` (`lib/modules/m1/pieces.dart`) |  |
| Fiche certificat / attestation | `m1-piece-fiche` | Réalisé · Ajouté |  |  |
| Documents numérisés | `m1-documents` | Réalisé | `EcranDocuments` (`lib/modules/m1/documents.dart`) |  |
| Plan de numérisation | `m1-numerisation` | Réalisé | `EcranNumerisation` (`lib/modules/m1/documents.dart`) |  |

### Méga-menu « Consultations & prescriptions » (`M2`)

| Menu (écran) | Identifiant | État | Réalisation dans le poste | Description |
|---|---|---|---|---|
| Dossiers de consultation | `m2-dossiers-consultation` | Réalisé | `EcranDossiersConsultation` (`lib/modules/m2/cs_dossiers.dart`) |  |
| Fiche de consultation | `m2-consultation-fiche` | Réalisé | `EcranFicheConsultation` (`lib/modules/m2/cs_fiche.dart`) |  |
| Ordonnances & prescriptions | `m2-ordonnances` | Réalisé | `EcranFusionOnglets` (`lib/shell/ecran_fusion_onglets.dart`) |  |
| Salle de soins | `m2-salle-soins` | Réalisé | `EcranSalleSoins` (`lib/modules/m2/cs_prescriptions.dart`) |  |
| Pathologies & morbidité | `m2-pathologies` | Réalisé | `EcranPathologies` (`lib/modules/m2/cs_pathologies.dart`) |  |

### Méga-menu « Urgences & santé publique » (`M2`)

| Menu (écran) | Identifiant | État | Réalisation dans le poste | Description |
|---|---|---|---|---|
| Urgences | `m2-urgences` | Réalisé · Ajouté | `EcranUrgences` (`lib/modules/m2/urg_sante_publique_ecrans.dart`) |  |
| Maladies à déclaration obligatoire | `m2-maladies-declaration` | Réalisé · Ajouté | `EcranMaladiesDeclaration` (`lib/modules/m2/urg_sante_publique_ecrans.dart`) |  |
| Vaccinations (tous âges) | `m2-vaccinations` | Réalisé · Ajouté | `EcranVaccinations` (`lib/modules/m2/urg_sante_publique_ecrans.dart`) |  |
| Suivi des maladies chroniques | `m2-maladies-chroniques` | Réalisé · Ajouté | `EcranMaladiesChroniques` (`lib/modules/m2/urg_sante_publique_ecrans.dart`) |  |

### Méga-menu « Spécialités » (`M2`)

| Menu (écran) | Identifiant | État | Réalisation dans le poste | Description |
|---|---|---|---|---|
| Spécialités | `m2-specialites` | Réalisé | `EcranSpecialites` (`lib/modules/m2/sp_repertoire.dart`) |  |

### Méga-menu « Médecine du travail » (`M2`)

| Menu (écran) | Identifiant | État | Réalisation dans le poste | Description |
|---|---|---|---|---|
| Conventions de visites | `m2-mdt-conventions` | Réalisé | `EcranMdtConventions` (`lib/modules/m2/sp_travail.dart`) |  |
| Entreprises clientes et salariés | `m2-mdt-entreprises` | Réalisé | `EcranMdtEntreprises` (`lib/modules/m2/sp_travail.dart`) |  |
| Visites de médecine du travail | `m2-mdt-visites` | Réalisé | `EcranMdtVisites` (`lib/modules/m2/sp_travail.dart`) |  |

## Ruban « Examens »

### Méga-menu « Laboratoire » (`M5`)

| Menu (écran) | Identifiant | État | Réalisation dans le poste | Description |
|---|---|---|---|---|
| Demandes d’analyses | `m5-demandes` | Réalisé | `EcranDemandesAnalyses` (`lib/modules/m5/dem_registre.dart`) |  |
| Demandes — hospitalisation | `m5-demandes-hospitalisation` | Réalisé | `EcranDemandesService` (`lib/modules/m5/dem_service.dart`) |  |
| Demandes — maternité | `m5-demandes-maternite` | Réalisé | `EcranDemandesService` (`lib/modules/m5/dem_service.dart`) |  |
| Salle de prélèvement | `m5-prelevement` | Réalisé | `EcranPrelevement` (`lib/modules/m5/dem_prelevement.dart`) |  |
| Analyses sous-traitées | `m5-sous-traitance` | Réalisé · Ajouté | `EcranSousTraitance` (`lib/modules/m5/labo_cq_soustraitance_ecrans.dart`) |  |
| Contrôle qualité | `m5-controle-qualite` | Réalisé · Ajouté | `EcranControleQualite` (`lib/modules/m5/labo_cq_soustraitance_ecrans.dart`) |  |
| Saisie des résultats | `m5-resultats` | Réalisé | `EcranResultats` (`lib/modules/m5/res_resultats.dart`) |  |
| Fiche résultat de laboratoire | `m5-resultat-fiche` | Réalisé · Ajouté |  |  |
| Comparatif des résultats | `m5-resultats-comparatif` | Réalisé | `EcranComparatifResultats` (`lib/modules/m5/res_comparatif.dart`) |  |
| Impression des résultats | `m5-impression-resultats` | Réalisé | `EcranImpressionResultats` (`lib/modules/m5/res_impression.dart`) |  |
| Banque de sang | `m5-banque-sang` | Réalisé | `EcranBanqueSang` (`lib/modules/m5/sang_banque.dart`) |  |
| Donneurs & transfusions | `m5-donneurs` | Réalisé | `EcranDonneurs` (`lib/modules/m5/sang_donneurs.dart`) |  |
| Réactifs & consommables | `m5-reactifs` | Réalisé | `EcranReactifsLabo` (`lib/modules/m5/cat_reactifs.dart`) |  |
| Catalogue des analyses | `m5-catalogue` | Réalisé | `EcranCatalogueAnalyses` (`lib/modules/m5/cat_catalogue.dart`) |  |
| Unités de mesure | `m5-unites` | Réalisé | `EcranUnitesLabo` (`lib/modules/m5/cat_unites.dart`) |  |
| Valeurs de référence | `m5-valeurs-reference` | Réalisé | `EcranValeursReference` (`lib/modules/m5/cat_valeurs.dart`) |  |
| Statistiques du laboratoire | `m5-stats` | Réalisé | `EcranStatsLabo` (`lib/modules/m5/res_stats.dart`) |  |
| Statistiques des réactifs | `m5-reactifs-stats` | Réalisé | `EcranStatsReactifs` (`lib/modules/m5/sang_stats.dart`) |  |

### Méga-menu « Imagerie médicale » (`M2`)

| Menu (écran) | Identifiant | État | Réalisation dans le poste | Description |
|---|---|---|---|---|
| Demandes d’imagerie médicale | `m2-imagerie-demandes` | Réalisé | `EcranDemandesImagerie` (`lib/modules/m2/img_demandes.dart`) |  |
| Poste d’imagerie médicale | `m2-dashboard-imagerie` | Réalisé | `EcranPosteImagerie` (`lib/modules/m2/img_poste.dart`) |  |
| Tableau Échographie | `m2-imagerie` | Réalisé |  |  |
| Tableau Radiographie | `m2-imagerie-radiographie` | Réalisé |  |  |
| Tableau Mammographie | `m2-imagerie-mammographie` | Réalisé |  |  |
| Tableau Scanner | `m2-imagerie-scanner` | Réalisé |  |  |
| Tableau IRM | `m2-imagerie-irm` | Réalisé |  |  |
| Comptes rendus d’imagerie | `m2-comptes-rendus-imagerie` | Réalisé · Ajouté | `EcranComptesRendusImagerie` (`lib/modules/m2/img_comptes_rendus_ecran.dart`) |  |
| Galerie des clichés | `m2-echographie-galerie` | Réalisé | `EcranGalerieClichesImagerie` (`lib/modules/m2/img_galerie.dart`) |  |

## Ruban « Hospitalisation »

### Méga-menu « Hospitalisation & surveillance » (`M3`)

| Menu (écran) | Identifiant | État | Réalisation dans le poste | Description |
|---|---|---|---|---|
| Mon service (poste de soins) | `m3-poste-soins` | Réalisé · Ajouté | `EcranPosteSoins` (`lib/modules/m3/hos_poste_soins.dart`) |  |
| Admissions | `m3-admissions` | Réalisé | `EcranAdmissions` (`lib/modules/m3/hos_admissions.dart`) |  |
| Mise en observation | `m3-observation` | Réalisé | `EcranObservation` (`lib/modules/m3/hos_observation.dart`) |  |
| Transmissions infirmières | `m3-transmissions` | Réalisé · Ajouté | `EcranTransmissions` (`lib/modules/m3/hos_soins_infirmiers_ecrans.dart`) |  |
| Feuille de température | `m3-feuille-temperature` | Réalisé | `EcranFeuilleTemperature` (`lib/modules/m3/hos_temperature.dart`) |  |
| Fiche de surveillance | `m3-surveillance` | Réalisé | `EcranSurveillance` (`lib/modules/m3/surv_surveillance.dart`) |  |
| Évaluations infirmières | `m3-evaluations-infirmieres` | Réalisé · Ajouté | `EcranEvaluationsInfirmieres` (`lib/modules/m3/hos_soins_infirmiers_ecrans.dart`) |  |
| Score de Glasgow | `m3-glasgow` | Réalisé | `EcranGlasgow` (`lib/modules/m3/surv_glasgow.dart`) |  |
| Bilan hydrique & drains | `m3-bilan-hydrique` | Réalisé · Ajouté | `EcranBilanHydrique` (`lib/modules/m3/hos_soins_infirmiers_ecrans.dart`) |  |
| Feuille de soins | `m3-soins` | Réalisé | `EcranSoins` (`lib/modules/m3/hos_soins.dart`) |  |
| Administration des traitements | `m3-administrations` | Réalisé | `EcranAdministrations` (`lib/modules/m3/surv_administrations.dart`) |  |
| Bons de pansement | `m3-bons-pansements` | Réalisé | `EcranBonsPansements` (`lib/modules/m3/bloc_pansements.dart`) |  |
| Demande d’examen | `m3-demande-examen` | Réalisé | `EcranDemandeExamen` (`lib/modules/m3/bloc_demande_examen.dart`) |  |
| Surveillance transfusionnelle | `m3-transfusion` | Réalisé | `EcranTransfusion` (`lib/modules/m3/surv_transfusion.dart`) |  |
| Transferts entre services | `m3-transferts-services` | Réalisé · Ajouté | `EcranTransfertsServices` (`lib/modules/m3/hos_soins_infirmiers_ecrans.dart`) |  |
| Rapport médical | `m3-rapport` | Réalisé | `EcranRapport` (`lib/modules/m3/surv_rapport.dart`) |  |

### Méga-menu « Bloc opératoire & anesthésie » (`M3`)

| Menu (écran) | Identifiant | État | Réalisation dans le poste | Description |
|---|---|---|---|---|
| Consultation pré-anesthésique | `m3-cpa` | Réalisé | `EcranCpa` (`lib/modules/m3/bloc_cpa.dart`) |  |
| Programmation du bloc | `m3-bloc-programmation` | Réalisé · Ajouté | `EcranBlocProgrammation` (`lib/modules/m3/bloc_programmation.dart`) |  |
| Check-listes du bloc | `m3-bloc-checklist` | Réalisé | `EcranChecklistBloc` (`lib/modules/m3/bloc_checklist.dart`) |  |
| Comptes rendus d’anesthésie | `m3-cr-anesthesie` | Réalisé | `EcranCra` (`lib/modules/m3/bloc_cra.dart`) |  |
| Comptes rendus opératoires | `m3-bloc-cro` | Réalisé | `EcranCro` (`lib/modules/m3/bloc_cro.dart`) |  |
| Dossier opératoire | `m3-bloc-dossier` | Réalisé · Ajouté | `EcranBlocDossier` (`lib/modules/m3/bloc_dossier.dart`) |  |

## Ruban « Maternité »

### Méga-menu « Suivi & soins » (`M4`)

| Menu (écran) | Identifiant | État | Réalisation dans le poste | Description |
|---|---|---|---|---|
| Dossier obstétrical | `m4-dossier-obstetrical` | Réalisé | `EcranDossierObstetrical` (`lib/modules/m4/mat_dossier.dart`) |  |
| Suivi maternité | `m4-maternite` | Réalisé | `EcranSuiviMaternite` (`lib/modules/m4/mat_registres.dart`) |  |
| CPN & carte maternelle | `m4-cpn` | Réalisé | `EcranCpn` (`lib/modules/m4/mat_suivis.dart`) |  |
| Demande d’imagerie | `m4-demande-imagerie` | Réalisé · Ajouté | `EcranDemandeImagerieMaternite` (`lib/modules/m4/mat_specification_ecrans.dart`) |  |
| Registre PTME | `m4-ptme` | Réalisé | `EcranPtme` (`lib/modules/m4/mat_suivis.dart`) |  |
| Hospitalisation maternité (grossesses pathologiques) | `m4-hospitalisation` | Réalisé · Ajouté | `EcranHospitalisationMaternite` (`lib/modules/m4/mat_specification_ecrans.dart`) |  |
| Tableau de la salle de naissance | `m4-salle-naissance` | Réalisé · Ajouté | `EcranSalleNaissance` (`lib/modules/m4/mat_salle_naissance_ecrans.dart`) |  |
| Partogramme | `m4-partogramme` | Réalisé | `EcranPartogramme` (`lib/modules/m4/mat_partogramme.dart`) |  |
| Accouchements | `m4-accouchements` | Réalisé | `EcranAccouchements` (`lib/modules/m4/mat_registres.dart`) |  |
| Dossier bébé & soins du nouveau-né | `m4-dossier-bebe` | Réalisé | `EcranDossierBebe` (`lib/modules/m4/mat_registres.dart`) |  |
| Vaccination du nouveau-né | `m4-vaccination-nouveau-ne` | Réalisé · Ajouté | `EcranVaccinationNouveauNe` (`lib/modules/m4/mat_salle_naissance_ecrans.dart`) |  |
| Suites de couches | `m4-suites-couches` | Réalisé · Ajouté | `EcranSuitesCouches` (`lib/modules/m4/mat_specification_ecrans.dart`) |  |
| Consultations post-natales (CPoN) | `m4-cpon` | Réalisé | `EcranCpon` (`lib/modules/m4/mat_suivis.dart`) |  |
| Planification familiale | `m4-planification` | Réalisé | `EcranPlanification` (`lib/modules/m4/mat_suivis.dart`) |  |
| Soins curatifs & urgences maternité | `m4-soins-curatifs` | Réalisé | `EcranSoinsCuratifs` (`lib/modules/m4/mat_suivis.dart`) |  |

### Méga-menu « Registres & comptes rendus » (`M4`)

| Menu (écran) | Identifiant | État | Réalisation dans le poste | Description |
|---|---|---|---|---|
| Registre des naissances | `m4-naissances` | Réalisé | `EcranNaissances` (`lib/modules/m4/mat_registres.dart`) |  |
| Registre des décès | `m4-deces` | Réalisé | `EcranDeces` (`lib/modules/m4/mat_registres.dart`) |  |
| Registre SONUB / SONUC | `m4-sonu` | Réalisé | `EcranSonu` (`lib/modules/m4/mat_suivis.dart`) |  |
| Registre des avortements | `m4-avortements` | Réalisé | `EcranAvortements` (`lib/modules/m4/mat_specification_ecrans.dart`) |  |
| Soins après avortement (SAA) | `m4-saa` | Réalisé | `EcranSoinsApresAvortement` (`lib/modules/m4/mat_specification_ecrans.dart`) |  |
| Comptes rendus de maternité | `m4-comptes-rendus` | Réalisé | `EcranComptesRendusMaternite` (`lib/modules/m4/mat_comptes_rendus.dart`) |  |

## Ruban « Logistique »

### Méga-menu « Achats & Fournisseurs » (`M7`)

| Menu (écran) | Identifiant | État | Réalisation dans le poste | Description |
|---|---|---|---|---|
| Bons d’expression de besoins | `m7-besoins` | Réalisé | `EcranBesoins` (`lib/modules/m7/besoins_expression.dart`) |  |
| Bons de commande | `m7-commandes` | Réalisé | `EcranCommandes` (`lib/modules/m7/besoins_commandes.dart`) |  |
| Bons de livraison | `m7-livraisons` | Réalisé | `EcranLivraisons` (`lib/modules/m7/besoins_livraisons.dart`) |  |
| Réceptions & contrôles | `m7-receptions` | Réalisé | `EcranReceptions` (`lib/modules/m7/besoins_receptions.dart`) |  |
| PV de réception — consommables | `m7-pv-reception-consommables` | Réalisé | `EcranPvReception` (`lib/modules/m7/pv_reception.dart`) |  |
| PV de réception — réactifs | `m7-pv-reception-reactifs` | Réalisé | `EcranPvReception` (`lib/modules/m7/pv_reception.dart`) |  |
| Écarts de livraison | `m7-ecarts` | Réalisé | `EcranEcarts` (`lib/modules/m7/besoins_ecarts.dart`) |  |
| Retours fournisseurs | `m7-retours-fournisseurs` | Réalisé · Ajouté | `EcranRetoursFournisseurs` (`lib/modules/m7/retours_fournisseurs.dart`) |  |
| Factures fournisseurs | `m7-factures-fournisseurs` | Réalisé | `EcranFacturesFournisseurs` (`lib/modules/m7/pv_factures_fournisseurs.dart`) |  |
| Fiche facture fournisseur | `m7-facture-fournisseur-fiche` | Réalisé · Ajouté |  |  |
| Fournisseurs | `m7-fournisseurs` | Réalisé | `EcranFournisseurs` (`lib/modules/m7/pv_fournisseurs.dart`) |  |
| Fiche fournisseur | `m7-fournisseur-fiche` | Réalisé · Ajouté |  |  |

### Méga-menu « Pharmacie & Stocks » (`M6`)

| Menu (écran) | Identifiant | État | Réalisation dans le poste | Description |
|---|---|---|---|---|
| Tableau de bord stock | `m6-dashboard` | Réalisé | `EcranDashboardStock` (`lib/modules/m6/stock_dashboard.dart`) |  |
| Stock gros (magasin) | `m6-stock-gros` | Réalisé | `EcranNiveauStock` (`lib/modules/m6/stock_niveaux.dart`) |  |
| Transferts gros → détail | `m6-transferts` | Réalisé | `EcranTransferts` (`lib/modules/m6/mvt_transferts.dart`) |  |
| Mouvements de stock | `m6-mouvements` | Réalisé | `EcranMouvements` (`lib/modules/m6/mvt_mouvements.dart`) |  |
| Stock détail (pharmacie) | `m6-stock-detail` | Réalisé | `EcranNiveauStock` (`lib/modules/m6/stock_niveaux.dart`) |  |
| Demandes des services | `m6-demandes-services` | Réalisé | `EcranDemandesServices` (`lib/modules/m6/stock_lot3.dart`) |  |
| Pharmacie interne — urgences | `m6-pharmacie-interne` | Réalisé | `EcranPharmacieInterne` (`lib/modules/m6/flux_pharmacie.dart`) |  |
| Pharmacie externe — voie orale | `m6-pharmacie-externe` | Réalisé | `EcranPharmacieExterne` (`lib/modules/m6/flux_pharmacie.dart`) |  |
| Dispensation | `m6-dispensation` | Réalisé | `EcranDispensation` (`lib/modules/m6/flux_dispensation.dart`) |  |
| Kits d’urgence | `m6-kits-urgence` | Réalisé | `EcranKitsUrgence` (`lib/modules/m6/stock_lot3.dart`) |  |
| Lots & péremptions (FEFO) | `m6-lots` | Réalisé | `EcranLotsStock` (`lib/modules/m6/stock_lots.dart`) |  |
| Rappels de lots | `m6-rappels-lots` | Réalisé · Ajouté | `EcranRappelsLots` (`lib/modules/m6/stock_lot3.dart`) |  |
| Alertes & seuils | `m6-alertes` | Réalisé | `EcranAlertesStock` (`lib/modules/m6/stock_alertes.dart`) |  |
| Inventaires | `m6-inventaire` | Réalisé | `EcranInventaires` (`lib/modules/m6/mvt_inventaire.dart`) |  |
| Pertes, casses & rebuts | `m6-pertes` | Réalisé | `EcranPertes` (`lib/modules/m6/mvt_pertes.dart`) |  |
| Étiquetage & emplacements | `m6-etiquetage` | Réalisé | `EcranEtiquetage` (`lib/modules/m6/flux_etiquetage.dart`) |  |
| Suivi des ventes | `m6-point-ventes` | Réalisé | `EcranPointVentes` (`lib/modules/m6/points_ventes.dart`) |  |
| Point du stock valorisé | `m6-point-stock` | Réalisé | `EcranPointStock` (`lib/modules/m6/points_stock.dart`) |  |
| Référentiel produits | `m6-produits` | Réalisé | `EcranProduitsStock` (`lib/modules/m6/stock_produits.dart`) |  |
| Fiche médicament / produit | `m6-produit-fiche` | Réalisé · Ajouté |  |  |
| Importation Grand Stock | `m6-import-grand-stock` | Réalisé |  |  |

## Ruban « Caisse »

### Méga-menu « Facturation » (`M8`)

| Menu (écran) | Identifiant | État | Réalisation dans le poste | Description |
|---|---|---|---|---|
| Tableau de bord facturation | `m8-dashboard` | Réalisé | `EcranDashboardFacturation` (`lib/modules/m8/dashboard.dart`) |  |
| Nouvelle facture | `m8-facturation` | Réalisé | `EcranFacturation` (`lib/modules/m8/facturation.dart`) |  |
| Factures | `m8-factures` | Réalisé | `EcranFactures` (`lib/modules/m8/factures.dart`) |  |
| Fiche facture | `m8-facture-fiche` | Réalisé · Ajouté |  |  |
| Factures pro-forma | `m8-proforma` | Réalisé | `EcranProforma` (`lib/modules/m8/proforma.dart`) |  |
| Factures à un tiers | `m8-factures-tiers` | Réalisé · Ajouté | `EcranFacturesTiers` (`lib/modules/m8/factures_tiers.dart`) |  |
| Prises en charge du personnel | `m8-prises-en-charge-personnel` | Réalisé | `EcranPrisesEnChargePersonnel` (`lib/modules/m8/prises_en_charge_personnel.dart`) |  |
| Factures d’avoir | `m8-facture-avoir` | Réalisé | `EcranFactureAvoir` (`lib/modules/m8/avoirs.dart`) |  |

### Méga-menu « Encaissements & caisse » (`M8`)

| Menu (écran) | Identifiant | État | Réalisation dans le poste | Description |
|---|---|---|---|---|
| Sessions de caisse | `m8-sessions-caisse` | Réalisé · Ajouté | `EcranSessionsCaisse` (`lib/modules/m8/session_ecrans.dart`) |  |
| File d’encaissement | `m8-file-encaissement` | Réalisé · Ajouté | `EcranFileEncaissement` (`lib/modules/m8/caisse_lot1.dart`) |  |
| Paiements | `m8-paiements` | Réalisé | `EcranPaiements` (`lib/modules/m8/paiements.dart`) |  |
| Reliquats | `m8-reliquats` | Réalisé | `EcranReliquats` (`lib/modules/m8/reliquats.dart`) |  |
| Cautions & avances | `m8-cautions` | Réalisé · Ajouté | `EcranCautions` (`lib/modules/m8/caisse_lot1.dart`) |  |
| Crédits patients (avoirs à rendre) | `m8-credits-patients` | Réalisé · Ajouté | `EcranCreditsPatients` (`lib/modules/m8/credits_patients.dart`) |  |
| Remboursements & annulations | `m8-remboursements` | Réalisé | `EcranFusionOnglets` (`lib/shell/ecran_fusion_onglets.dart`) |  |
| Opérations de caisse | `m8-operations` | Réalisé | `EcranOperations` (`lib/modules/m8/operations.dart`) |  |
| État de caisse journalier | `m8-caisse` | Réalisé | `EcranCaisse` (`lib/modules/m8/caisse.dart`) |  |
| État de caisse par modalité | `m8-etat-caisse-modalite` | Réalisé · Ajouté | `EcranEtatCaisseModalite` (`lib/modules/m8/etat_caisse_modalite.dart`) |  |
| Rapprochement Paiements | `m8-rapprochement-mm` | Réalisé · Ajouté | `EcranRapprochementMobileMoney` (`lib/modules/m8/rapprochement_mobile_money.dart`) |  |
| Recettes par période | `m8-recettes` | Réalisé | `EcranRecettes` (`lib/modules/m8/recettes.dart`) |  |
| Recettes par caissier | `m8-recettes-caissiers` | Réalisé · Ajouté | `EcranRecettesCaissiers` (`lib/modules/m8/caisse_lot1.dart`) |  |
| Paramètres de caisse | `m8-parametres-caisse` | Réalisé · Ajouté | `EcranParametresCaisse` (`lib/modules/m8/parametres_caisse.dart`) |  |

## Ruban « Compta »

### Méga-menu « MECeF — Facture normalisée » (`MECEF`)

| Menu (écran) | Identifiant | État | Réalisation dans le poste | Description |
|---|---|---|---|---|
| Tableau de bord fiscal | `mecef-dashboard` | Réalisé | `EcranMecefTableauDeBord` (`lib/modules/mecef/ecrans.dart`) |  |
| Factures normalisées | `mecef-factures` | Réalisé | `EcranMecefFactures` (`lib/modules/mecef/ecrans.dart`) |  |
| Transmission & réponses | `mecef-transmission` | Réalisé | `EcranMecefTransmission` (`lib/modules/mecef/ecrans.dart`) |  |
| Avoirs & annulations | `mecef-avoirs` | Réalisé | `EcranMecefAvoirs` (`lib/modules/mecef/ecrans.dart`) |  |
| Journal des transactions | `mecef-journal` | Réalisé | `EcranMecefJournal` (`lib/modules/mecef/ecrans.dart`) |  |
| Rapprochement MECeF ↔ comptabilité | `mecef-rapprochement-compta` | Réalisé · Ajouté | `EcranRapprochementMecefCompta` (`lib/modules/m12/compta_lot3.dart`) |  |
| Boîtier de ce poste | `mecef-boitier` | Réalisé · Ajouté | `EcranMecefConfig` (`lib/modules/mecef/ecrans.dart`) |  |
| Configuration fiscale | `mecef-config` | Réalisé | `EcranMecefConfig` (`lib/modules/mecef/ecrans.dart`) |  |

### Méga-menu « Comptabilité courante » (`M12`)

| Menu (écran) | Identifiant | État | Réalisation dans le poste | Description |
|---|---|---|---|---|
| Tableau de bord comptable | `m12-dashboard` | Réalisé | `EcranDashboardCompta` (`lib/modules/m12/cpa_dashboard.dart`) |  |
| Dépenses journalières | `m12-depenses` | Réalisé | `EcranDepenses` (`lib/modules/m12/cpa_depenses.dart`) |  |
| Documents comptables numérisés | `m12-documents-numerises` | Réalisé | `EcranDocumentsComptables` (`lib/modules/m12/cpf_documents_numerises.dart`) |  |
| Écritures comptables | `m12-ecritures` | Réalisé | `EcranEcritures` (`lib/modules/m12/cpa_ecritures.dart`) |  |
| Journaux comptables | `m12-journaux` | Réalisé | `EcranJournaux` (`lib/modules/m12/cpa_journaux.dart`) |  |
| Comptes de tiers & lettrage | `m12-comptes-tiers` | Réalisé · Ajouté | `EcranComptesTiers` (`lib/modules/m12/compta_lot3.dart`) |  |
| Banques & rapprochements | `m12-banques` | Réalisé | `EcranBanques` (`lib/modules/m12/cpb_banques.dart`) |  |
| Grand livre | `m12-grand-livre` | Réalisé | `EcranGrandLivre` (`lib/modules/m12/cpa_grand_livre.dart`) |  |
| Balance générale & âgée | `m12-balance` | Réalisé | `EcranBalance` (`lib/modules/m12/cpa_balance.dart`) |  |
| Comptabilité analytique | `m12-analytique` | Réalisé | `EcranAnalytique` (`lib/modules/m12/cpb_analytique.dart`) |  |
| Budgets | `m12-budgets` | Réalisé | `EcranBudgets` (`lib/modules/m12/cpb_budgets.dart`) |  |
| Immobilisations & amortissements | `m12-immobilisations` | Réalisé | `EcranImmobilisations` (`lib/modules/m12/cpb_immobilisations.dart`) |  |
| Acompte sur impôt (AIB) | `m12-aib` | Réalisé | `EcranAib` (`lib/modules/m12/cpd_aib.dart`) |  |
| Échéances fiscales & paiements | `m12-echeances` | Réalisé | `EcranEcheances` (`lib/modules/m12/cpc_echeances.dart`) |  |
| Plan comptable OHADA | `m12-plan-comptable` | Réalisé | `EcranPlanComptable` (`lib/modules/m12/cpa_plan_comptable.dart`) |  |
| Fiche compte comptable | `m12-compte-fiche` | Réalisé · Ajouté |  |  |

### Méga-menu « États & clôtures » (`M12`)

| Menu (écran) | Identifiant | État | Réalisation dans le poste | Description |
|---|---|---|---|---|
| Clôture mensuelle | `m12-cloture-mensuelle` | Réalisé · Ajouté | `EcranClotureMensuelle` (`lib/modules/m12/compta_lot3.dart`) |  |
| Compte de résultat | `m12-compte-resultat` | Réalisé | `EcranCompteResultat` (`lib/modules/m12/cpb_feuillets.dart`) |  |
| Tableau des flux de trésorerie | `m12-flux-tresorerie` | Réalisé | `EcranFluxTresorerie` (`lib/modules/m12/cpb_feuillets.dart`) |  |
| Seuil de rentabilité | `m12-seuil-rentabilite` | Réalisé | `EcranSeuilRentabilite` (`lib/modules/m12/cpb_seuil.dart`) |  |
| États financiers | `m12-etats-financiers` | Réalisé | `EcranEtatsFinanciers` (`lib/modules/m12/cpc_etats.dart`) |  |
| Export comptable | `m12-export-comptable` | Réalisé · Ajouté | `EcranExportComptable` (`lib/modules/m12/compta_lot3.dart`) |  |
| Exercices & clôtures | `m12-cloture` | Réalisé | `EcranCloture` (`lib/modules/m12/cpc_cloture.dart`) |  |
| Bilan d’ouverture & à-nouveaux | `m12-ouverture` | Réalisé | `EcranOuverture` (`lib/modules/m12/cpc_ouverture.dart`) |  |
| Exercice de référence | `m12-baseline-2025` | Réalisé | `EcranBaseline2025` (`lib/modules/m12/cpc_baseline.dart`) |  |
| Import de la liasse fiscale | `m12-liasse-import` | Réalisé | `EcranLiasseImport` (`lib/modules/m12/cpe_liasse_import.dart`) |  |

## Ruban « Assurance »

### Méga-menu « Assurances & Créances » (`M9`)

| Menu (écran) | Identifiant | État | Réalisation dans le poste | Description |
|---|---|---|---|---|
| Tableau de bord assurances | `m9-dashboard` | Réalisé | `EcranDashboardAssurances` (`lib/modules/m9/tableau_bord.dart`) |  |
| Compagnies partenaires | `m9-compagnies` | Réalisé | `EcranCompagnies` (`lib/modules/m9/compagnies.dart`) |  |
| Fiche compagnie d’assurance | `m9-compagnie-fiche` | Réalisé · Ajouté |  |  |
| Conventions & garanties | `m9-conventions` | Réalisé | `EcranConventions` (`lib/modules/m9/conventions.dart`) |  |
| Assurés & cartes | `m9-assures` | Réalisé | `EcranAssures` (`lib/modules/m9/assures.dart`) |  |
| Accords préalables | `m9-accords-prealables` | Réalisé · Ajouté | `EcranAccordsPrealables` (`lib/modules/m9/assurance_lot3.dart`) |  |
| Prises en charge | `m9-prises-en-charge` | Réalisé | `EcranPrisesEnCharge` (`lib/modules/m9/prises_en_charge.dart`) |  |
| Factures mensuelles assureur | `m9-factures-assureur` | Réalisé | `EcranReleveAssureur` (`lib/modules/m9/releve.dart`) |  |
| Facture mère assurance | `m9-facture-mere` | Réalisé | `EcranFactureMere` (`lib/modules/m9/facture_mere.dart`) |  |
| Encaissements & ventilation des paiements assureurs | `m9-encaissements` | Réalisé · Ajouté | `EcranEncaissementsAssureurs` (`lib/modules/m9/encaissements_assureurs.dart`) |  |
| Rejets & contestations (retours assureurs) | `m9-rejets` | Réalisé · Ajouté | `EcranRejetsContestations` (`lib/modules/m9/rejets_contestations.dart`) |  |
| Relances | `m9-relances` | Réalisé | `EcranRelances` (`lib/modules/m9/relances.dart`) |  |
| Créances | `m9-creances` | Réalisé | `EcranCreances` (`lib/modules/m9/creances.dart`) |  |
| Historique par assureur | `m9-historique` | Réalisé | `EcranHistoriqueAssureur` (`lib/modules/m9/historique.dart`) |  |
| Extrait de compte assureur | `m9-extrait-compte` | Réalisé · Ajouté | `EcranExtraitCompteAssureur` (`lib/modules/m9/assurance_lot3.dart`) |  |

### Méga-menu « Assurance du personnel » (`M10`)

| Menu (écran) | Identifiant | État | Réalisation dans le poste | Description |
|---|---|---|---|---|
| Assurance du personnel | `m10-assurance-personnel` | Réalisé | `EcranAssurancePersonnel` (`lib/modules/m10/rhc_assurance_personnel.dart`) |  |
| Agents et ayants droit | `m10-assurance-repertoire` | Réalisé · Ajouté |  |  |
| Fiche agent et famille | `m10-assurance-fiche` | Réalisé · Ajouté |  |  |
| Bons de prise en charge | `m10-assurance-bons` | Réalisé · Ajouté |  |  |
| Vérifier un bon | `m10-verifier-bon` | Réalisé · Ajouté |  |  |

### Méga-menu « Dotations & action sociale » (`M8`)

| Menu (écran) | Identifiant | État | Réalisation dans le poste | Description |
|---|---|---|---|---|
| Fonds & donateurs | `m8-dotations-fonds` | Réalisé | `EcranFondsDonateurs` (`lib/modules/dot/fonds_donateurs.dart`) |  |
| Dons & gratuités | `m8-dons-gratuites` | Réalisé | `EcranDonsGratuites` (`lib/modules/dot/dons_gratuites.dart`) |  |

## Ruban « RH »

### Méga-menu « Personnel & carrière » (`M10`)

| Menu (écran) | Identifiant | État | Réalisation dans le poste | Description |
|---|---|---|---|---|
| Tableau de bord RH | `m10-dashboard` | Réalisé | `EcranDashboardRh` (`lib/modules/m10/rha_dashboard.dart`) |  |
| Fiches de poste | `m10-fiches-poste` | Réalisé | `EcranFichesPoste` (`lib/modules/m10/rha_fiches_poste.dart`) |  |
| Personnel | `m10-personnel` | Réalisé | `EcranPersonnel` (`lib/modules/m10/rha_personnel.dart`) |  |
| Fiche employé | `m10-employe-profil` | Réalisé | `EcranProfilEmploye` (`lib/modules/m10/rha_profil.dart`) |  |
| Contrats | `m10-contrats` | Réalisé | `EcranContrats` (`lib/modules/m10/rha_contrats.dart`) |  |
| Affectation de poste | `m10-affectations` | Réalisé · Ajouté |  |  |
| Propositions à valider | `m10-remunerations-a-valider` | Réalisé · Ajouté |  |  |
| Grille salariale | `m10-grille-salariale` | Réalisé · Ajouté |  |  |
| Évaluations | `m10-evaluations` | Réalisé | `EcranEvaluations` (`lib/modules/m10/rhb_evaluations.dart`) |  |
| Sanctions | `m10-sanctions` | Réalisé | `EcranSanctions` (`lib/modules/m10/rhb_sanctions.dart`) |  |
| Prestataires externes | `m10-prestataires` | Réalisé | `EcranPrestataires` (`lib/modules/m10/rha_prestataires.dart`) |  |

### Méga-menu « Temps & présence » (`M10`)

| Menu (écran) | Identifiant | État | Réalisation dans le poste | Description |
|---|---|---|---|---|
| Planning & gardes | `m10-planning` | Réalisé | `EcranPlanning` (`lib/modules/m10/rhb_planning.dart`) |  |
| Propositions de planning | `m10-propositions-planning` | Réalisé | `EcranPropositionsPlanning` (`lib/modules/m10/rhb_propositions.dart`) |  |
| Présences & absences | `m10-presences` | Réalisé | `EcranPresences` (`lib/modules/m10/rhb_presences.dart`) |  |
| Congés | `m10-conges` | Réalisé | `EcranConges` (`lib/modules/m10/rha_conges.dart`) |  |
| Ordres de mission | `m10-missions` | Réalisé | `EcranMissions` (`lib/modules/m10/rha_missions.dart`) |  |
| Statistiques de garde | `m10-stats-gardes` | Réalisé | `EcranStatsGardes` (`lib/modules/m10/rhb_stats_gardes.dart`) |  |
| Statistiques des permanences | `m10-stats-permanences` | Réalisé | `EcranStatsPermanences` (`lib/modules/m10/rhb_stats_permanences.dart`) |  |
| Taux de présence par service | `m10-stats-presence` | Réalisé | `EcranStatsPresence` (`lib/modules/m10/rhb_stats_presence.dart`) |  |

### Méga-menu « Badges & vie au travail » (`M10`)

| Menu (écran) | Identifiant | État | Réalisation dans le poste | Description |
|---|---|---|---|---|
| Badges du personnel | `m10-badges` | Réalisé | `EcranBadges` (`lib/modules/m10/rhc_badges.dart`) |  |
| Planche d’impression des badges | `m10-badges-impression` | Réalisé | `EcranBadgesImpression` (`lib/modules/m10/rhc_badges_impression.dart`) |  |
| Modèles de badge | `m10-badges-modeles` | Réalisé | `EcranBadgesModeles` (`lib/modules/m10/rhc_badges_modeles.dart`) |  |
| Vérifier un badge | `m10-badges-verification` | Réalisé | `EcranBadgesVerification` (`lib/modules/m10/rhc_badges_verification.dart`) |  |
| Événements du personnel | `m10-evenements` | Réalisé | `EcranEvenements` (`lib/modules/m10/rhc_evenements.dart`) |  |
| Frais de participation | `m10-participations` | Réalisé | `EcranParticipations` (`lib/modules/m10/rhc_participations.dart`) |  |
| Sécurité & entretien | `m10-securite-entretien` | Réalisé | `EcranSecuriteEntretien` (`lib/modules/m10/rhc_securite_entretien.dart`) |  |

### Méga-menu « Personnel de soins » (`M14`)

| Menu (écran) | Identifiant | État | Réalisation dans le poste | Description |
|---|---|---|---|---|
| Prescripteurs & exécutants de soins | `m14-soignants` | Réalisé | `EcranSoignants` (`lib/modules/m14/soignants.dart`) |  |
| Fiche prescripteur / exécutant | `m14-soignant-fiche` | Réalisé · Ajouté |  |  |

### Méga-menu « Paie & Primes » (`M11`)

| Menu (écran) | Identifiant | État | Réalisation dans le poste | Description |
|---|---|---|---|---|
| Tableau de bord paie | `m11-dashboard` | Réalisé | `EcranDashboardPaie` (`lib/modules/m11/pai_tableau_bord.dart`) |  |
| Heures supplémentaires | `m11-heures-sup` | Réalisé | `EcranHeuresSup` (`lib/modules/m11/pai_heures_avances.dart`) |  |
| Primes | `m10-primes` | Réalisé | `EcranPrimes` (`lib/modules/m10/rhb_primes.dart`) |  |
| Prêts et avances | `m11-prets-etudes` | Réalisé | `EcranFusionOnglets` (`lib/shell/ecran_fusion_onglets.dart`) |  |
| Calcul de la paie | `m11-calcul` | Réalisé | `EcranCalculPaie` (`lib/modules/m11/pai_calcul.dart`) |  |
| Validation de la paie | `m11-validation` | Réalisé | `EcranValidationPaie` (`lib/modules/m11/pai_validation.dart`) |  |
| Bulletins de paie | `m11-bulletins` | Réalisé | `EcranBulletins` (`lib/modules/m11/pai_bulletins.dart`) |  |
| Cotisations CNSS / ITS / VPS | `m11-cotisations` | Réalisé | `EcranCotisations` (`lib/modules/m11/pai_cotisations.dart`) |  |
| Redevance ORTB | `m11-ortb` | Réalisé | `EcranOrtb` (`lib/modules/m11/pai_ortb.dart`) |  |

## Ruban « Administration »

### Méga-menu « Direction & secrétariat » (`M13`)

| Menu (écran) | Identifiant | État | Réalisation dans le poste | Description |
|---|---|---|---|---|
| Validations en attente | `adm-validations` | Réalisé | `EcranValidations` (`lib/modules/m13/qual_validations.dart`) |  |
| Notes de service | `m13-notes-service` | Réalisé | `EcranNotesService` (`lib/modules/m13/adm_vues.dart`) |  |
| Réunions | `m13-reunions` | Réalisé | `EcranReunions` (`lib/modules/m13/adm_registres.dart`) |  |
| Plan de travail annuel (PTA) | `m13-plan-annuel` | Réalisé | `EcranPlanAnnuel` (`lib/modules/m13/pta_vues.dart`) |  |
| Événements & notifications | `m13-evenements` | Réalisé | `EcranEvenements` (`lib/modules/m10/rhc_evenements.dart`) |  |
| Événements indésirables | `m13-evenements-indesirables` | Réalisé | `EcranEvenementsIndesirables` (`lib/modules/m13/evenements_indesirables.dart`) |  |
| Enquêtes & questionnaires | `adm-enquetes` | Réalisé | `EcranEnquetes` (`lib/modules/m13/qual_enquetes.dart`) |  |
| Satisfaction des patients | `adm-satisfaction` | Réalisé | `EcranSatisfaction` (`lib/modules/m13/qual_satisfaction.dart`) |  |

### Méga-menu « Ambulance & parc technique » (`M13`)

| Menu (écran) | Identifiant | État | Réalisation dans le poste | Description |
|---|---|---|---|---|
| Interventions ambulance | `m13-ambulance` | Réalisé | `EcranAmbulance` (`lib/modules/m13/adm_registres.dart`) |  |
| Parc technique & maintenance | `m13-maintenance` | Réalisé | `EcranMaintenance` (`lib/modules/m13/adm_registres.dart`) |  |

### Méga-menu « Gestion documentaire » (`GED`)

| Menu (écran) | Identifiant | État | Réalisation dans le poste | Description |
|---|---|---|---|---|
| Bibliothèque documentaire | `ged-bibliotheque` | Réalisé | `EcranBibliothequeGed` (`lib/modules/ged/ged_bibliotheque.dart`) |  |
| Workflow de validation | `ged-workflow` | Réalisé | `EcranWorkflowGed` (`lib/modules/ged/ged_workflow.dart`) |  |
| Archivage & conservation | `ged-archives` | Réalisé | `EcranArchivesGed` (`lib/modules/ged/ged_archives.dart`) |  |

### Méga-menu « Rapports & Impression » (`RAP`)

| Menu (écran) | Identifiant | État | Réalisation dans le poste | Description |
|---|---|---|---|---|
| Bibliothèque des états | `rapports-bibliotheque` | Réalisé | `EcranRapBibliotheque` (`lib/modules/rap/rap_bibliotheque.dart`) |  |
| États de la Direction | `rapports-direction` | Réalisé | `EcranRapDirection` (`lib/modules/rap/rap_direction.dart`) |  |
| Générateur de rapports | `rapports-generateur` | Réalisé | `EcranRapGenerateur` (`lib/modules/rap/rap_generateur.dart`) |  |
| Historique des éditions | `rapports-historique` | Réalisé | `EcranRapHistorique` (`lib/modules/rap/rap_historique.dart`) |  |

### Méga-menu « Importation de données » (`IMP`)

| Menu (écran) | Identifiant | État | Réalisation dans le poste | Description |
|---|---|---|---|---|
| Importation de données | `imp-accueil` | Réalisé | `EcranImportAccueil` (`lib/modules/imp/imp_ecrans.dart`) |  |

## Ruban « Système »

### Méga-menu « Sécurité & Utilisateurs » (`M14`)

| Menu (écran) | Identifiant | État | Réalisation dans le poste | Description |
|---|---|---|---|---|
| Utilisateurs | `m14-utilisateurs` | Réalisé | `EcranUtilisateurs` (`lib/modules/m14/utilisateurs.dart`) |  |
| Rôles & permissions (RBAC) | `m14-roles` | Réalisé | `EcranRoles` (`lib/modules/m14/roles.dart`) |  |
| Sécurité des utilisateurs | `m14-securite-utilisateurs` | Réalisé | `EcranSecuriteUtilisateurs` (`lib/modules/m14/securite_utilisateurs.dart`) |  |
| Sessions actives | `m14-sessions` | Réalisé | `EcranSessions` (`lib/modules/m14/sessions.dart`) |  |
| Journal d’audit | `m14-audit` | Réalisé | `EcranAudit` (`lib/modules/m14/audit.dart`) |  |
| Sauvegardes & restauration | `m14-sauvegardes` | Réalisé | `EcranSauvegardes` (`lib/modules/m14/sauvegardes.dart`) |  |
| Tâches planifiées | `m14-taches` | Réalisé | `EcranTaches` (`lib/modules/m14/taches.dart`) |  |

### Méga-menu « Identité & organisation » (`CFG`)

| Menu (écran) | Identifiant | État | Réalisation dans le poste | Description |
|---|---|---|---|---|
| Identité & papier à en-tête | `cfg-branding` | Réalisé | `EcranFusionOnglets` (`lib/shell/ecran_fusion_onglets.dart`) |  |
| Organisation & organigramme | `cfg-organisation` | Réalisé | `EcranOrganisation` (`lib/modules/cfg/cfa_organisation.dart`) |  |
| Paramètres fiscaux (IFU / RCCM) | `cfg-fiscalite` | Réalisé | `EcranFiscalite` (`lib/modules/cfg/cfb_fiscal.dart`) |  |
| Centres de coûts | `cfg-centres-couts` | Réalisé | `EcranCentresCouts` (`lib/modules/cfg/cfb_centres.dart`) |  |
| Opérateurs GSM (Mobile Money) | `cfg-operateurs-gsm` | Réalisé | `EcranOperateursGsm` (`lib/modules/cfg/cfg_operateurs_gsm.dart`) |  |

### Méga-menu « Règles & paramètres » (`CFG`)

| Menu (écran) | Identifiant | État | Réalisation dans le poste | Description |
|---|---|---|---|---|
| Règles métier versionnées | `cfg-regles` | Réalisé | `EcranRegles` (`lib/modules/cfg/cfb_regles.dart`) |  |
| Paramètres comptables & obligations | `cfg-comptabilite` | Réalisé | `EcranComptabilite` (`lib/modules/cfg/cfb_fiscal.dart`) |  |
| Validations de l’AIB | `cfg-validations-aib` | Réalisé | `EcranValidationsAib` (`lib/modules/cfg/cfg_validations_aib.dart`) |  |
| Paramètres système | `cfg-systeme` | Réalisé | `EcranSysteme` (`lib/modules/cfg/cfb_systeme.dart`) |  |
| Activité des modules | `cfg-modules` | Réalisé | `EcranModules` (`lib/modules/cfg/cfb_modules.dart`) |  |
| Notifications | `cfg-notifications` | Réalisé | `EcranNotifications` (`lib/modules/cfg/cfb_notifications.dart`) |  |
| Messagerie (SMTP) | `cfg-smtp` | Réalisé | `EcranSmtp` (`lib/modules/cfg/cfg_smtp.dart`) |  |
| Rappels & messages | `cfg-rappels` | Réalisé | `EcranRappels` (`lib/modules/cfg/cfa_rappels.dart`) |  |
| Fiches d’aide de l’assistant | `cfg-fiches-aide` | Réalisé | `EcranFichesAide` (`lib/modules/cfg/cfg_fiches_aide.dart`) |  |
| Importation des types de pièces certifiantes | `imp-types-piece` | Réalisé |  |  |
| Sonorisation | `cfg-sonorisation` | Réalisé · Ajouté | `EcranSonorisation` (`lib/modules/cfg/cfg_sonorisation.dart`) |  |

### Méga-menu « Importation de données » (`IMP`, non dessiné au ruban)

| Menu (écran) | Identifiant | État | Réalisation dans le poste | Description |
|---|---|---|---|---|
| Jeux d’import et historique des lots | `imp-accueil` | Réalisé | `EcranImportAccueil` (`lib/modules/imp/imp_ecrans.dart`) |  |
| Importation du répertoire patients | `imp-patients` | Réalisé |  |  |
| Importation du personnel | `imp-personnel` | Réalisé |  |  |
| Importation de la grille salariale | `imp-grille-salariale` | Réalisé · Ajouté |  |  |
| Importation du catalogue des actes | `imp-actes` | Réalisé |  |  |
| Importation du référentiel des pathologies (CIM-10) | `imp-pathologies` | Réalisé · Ajouté |  |  |
| Importation des tranches d’âge du ministère | `imp-tranches-age` | Réalisé · Ajouté |  |  |
| Importation du catalogue des analyses | `imp-analyses` | Réalisé |  |  |
| Importation des fournisseurs | `imp-fournisseurs` | Réalisé |  |  |
| Importation des compagnies d’assurance | `imp-assureurs` | Réalisé |  |  |
| Importation des souscripteurs | `imp-souscripteurs` | Réalisé |  |  |
| Importation du plan comptable | `imp-plan-comptable` | Réalisé |  |  |
| Importation des soldes d’ouverture | `imp-soldes-ouverture` | Réalisé |  |  |
| Importation du référentiel produits | `imp-produits` | Réalisé |  |  |
| Importation du stock détail initial | `imp-stock-detail` | Réalisé |  |  |
| Importation d’un transfert gros → détail | `imp-transferts` | Réalisé |  |  |
| Importation d’un comptage d’inventaire | `imp-inventaire` | Réalisé |  |  |
| Importation des emplacements | `imp-emplacements` | Réalisé |  |  |
| Importation du registre des courriers | `imp-courriers` | Réalisé |  |  |
| Importation du répertoire des ambulances | `imp-ambulances` | Réalisé · Ajouté |  |  |
| Importation des natures de facture | `imp-natures-facture` | Réalisé |  |  |
| Importation des centres de coûts | `imp-centres-couts` | Réalisé |  |  |
| Importation des unités de mesure | `imp-unites-labo` | Réalisé |  |  |
| Importation du catalogue de l’imagerie | `imp-catalogue-imagerie` | Réalisé |  |  |
| Importation des catégories BI-RADS | `imp-birads` | Réalisé · Ajouté |  |  |
| Importation des prestataires externes | `imp-prestataires` | Réalisé |  |  |
| Importation des immobilisations | `imp-immobilisations` | Réalisé |  |  |
| Importation des budgets | `imp-budgets` | Réalisé |  |  |
| Importation des garanties des souscripteurs | `imp-garanties` | Réalisé |  |  |
| Importation des couvertures d’assurance | `imp-couvertures-assurance` | Réalisé |  |  |
| Importation des prix d’achat | `imp-tarifs-produits` | Réalisé |  |  |

## Ruban « Poste mère »

### Méga-menu « Exploitation de la synchronisation » (`MERE`)

| Menu (écran) | Identifiant | État | Réalisation dans le poste | Description |
|---|---|---|---|---|
| Supervision | `mere-supervision` | Réalisé | `EcranMraSupervision` (`lib/modules/mere/mra_supervision.dart`) |  |
| Synchronisation | `mere-synchronisation` | Réalisé · Ajouté | `EcranMrbSynchronisation` (`lib/modules/mere/mrb_synchronisation.dart`) |  |
| Appareils et appairage | `mere-appareils` | Réalisé | `EcranMraAppareils` (`lib/modules/mere/mra_supervision.dart`) |  |
| Demandes d’accès | `mere-demandes-acces` | Réalisé · Ajouté | `EcranDemandesAcces` (`lib/modules/mere/mrd_demandes_acces.dart`) |  |
| Reprise d’un poste | `mere-reprise-poste` | Réalisé | `EcranReprisePoste` (`lib/modules/mere/mrd_reprise_poste.dart`) |  |
| Conflits et doublons | `mere-conflits` | Réalisé | `EcranMraConflits` (`lib/modules/mere/mra_supervision.dart`) |  |
| « À traiter » consolidé | `mere-a-traiter` | Réalisé | `EcranMraATraiter` (`lib/modules/mere/mra_exploitation.dart`) |  |
| Journal des opérations | `mere-journal-operations` | Réalisé | `EcranMraJournalOperations` (`lib/modules/mere/mra_exploitation.dart`) |  |
| Plages de numéros et baux de stock | `mere-plages-baux` | Réalisé | `EcranMraPlagesBaux` (`lib/modules/mere/mra_exploitation.dart`) |  |
| Lots de tournée (mobiles) | `mere-lots-tournee` | Réalisé | `EcranMraLotsTournee` (`lib/modules/mere/mra_exploitation.dart`) |  |

### Méga-menu « Sécurité et continuité » (`MERE`)

| Menu (écran) | Identifiant | État | Réalisation dans le poste | Description |
|---|---|---|---|---|
| Journal technique | `mere-journal-technique` | Réalisé | `EcranJournalTechnique` (`lib/modules/mere/mrb_journal.dart`) |  |
| Sauvegardes et restauration | `mere-sauvegardes` | Réalisé | `EcranSauvegardesMere` (`lib/modules/mere/mrb_sauvegardes.dart`) |  |
| Clé de clinique | `mere-cle-clinique` | Réalisé | `EcranCleClinique` (`lib/modules/mere/mrb_cle.dart`) |  |
| Restaurer la clé de la clinique | `mere-cle-restauration` | Réalisé | `EcranCleRestauration` (`lib/modules/mere/mrd_cle_restauration.dart`) |  |
| Intégrité et altérations | `mere-integrite` | Réalisé | `EcranIntegrite` (`lib/modules/mere/mrb_integrite.dart`) |  |
| Réinitialisation de production | `mere-reinit` | Réalisé | `EcranReinitialisation` (`lib/modules/auth/acc_ecrans.dart`) |  |

### Méga-menu « Liaison avec le relais » (`MERE`)

| Menu (écran) | Identifiant | État | Réalisation dans le poste | Description |
|---|---|---|---|---|
| Relais en ligne | `mere-relais` | Réalisé | `EcranRelais` (`lib/modules/mere/mrb_relais.dart`) |  |
| Indicateurs publiés | `mere-indicateurs` | Réalisé | `EcranIndicateursPublies` (`lib/modules/mere/mrb_indicateurs.dart`) |  |
| Passerelle SMS | `mere-sms-passerelle` | Réalisé | `EcranSmsPasserelle` (`lib/modules/mere/mrb_sms.dart`) |  |
| Journal des envois SMS | `mere-sms-journal` | Réalisé | `EcranSmsJournal` (`lib/modules/mere/mrb_sms.dart`) |  |

### Méga-menu « Relais en ligne (apps/web) » (`RLS`)

| Menu (écran) | Identifiant | État | Réalisation dans le poste | Description |
|---|---|---|---|---|
| Tableau de bord du relais | `rls-tableau` | Réalisé | `EcranRlsTableau` (`lib/modules/rls/rls_ecrans_a.dart`) |  |
| Appareils | `rls-appareils` | Réalisé | `EcranRlsAppareils` (`lib/modules/rls/rls_ecrans_a.dart`) |  |
| Boîtes aux lettres | `rls-boites` | Réalisé | `EcranRlsBoites` (`lib/modules/rls/rls_ecrans_a.dart`) |  |
| Codes d’appairage | `rls-codes` | Réalisé | `EcranRlsCodes` (`lib/modules/rls/rls_ecrans_a.dart`) |  |
| Indicateurs reçus | `rls-indicateurs` | Réalisé | `EcranRlsIndicateurs` (`lib/modules/rls/rls_ecrans_a.dart`) |  |
| Alertes et notifications | `rls-alertes` | Réalisé | `EcranRlsAlertes` (`lib/modules/rls/rls_ecrans_a.dart`) |  |
| Journal d’audit du relais | `rls-journal` | Réalisé | `EcranRlsJournal` (`lib/modules/rls/rls_ecrans_b.dart`) |  |
| Comptes superadmin | `rls-superadmin` | Réalisé | `EcranRlsSuperadmin` (`lib/modules/rls/rls_ecrans_b.dart`) |  |
| Paramètres du relais | `rls-parametres` | Réalisé | `EcranRlsParametres` (`lib/modules/rls/rls_ecrans_b.dart`) |  |
| Hébergement | `rls-hebergement` | Réalisé | `EcranRlsHebergement` (`lib/modules/rls/rls_ecrans_b.dart`) |  |
| Sauvegarde du relais | `rls-sauvegarde` | Réalisé | `EcranRlsSauvegarde` (`lib/modules/rls/rls_ecrans_b.dart`) |  |
| Preuve d’opacité | `rls-opacite` | Réalisé | `EcranRlsOpacite` (`lib/modules/rls/rls_ecrans_b.dart`) |  |

### Méga-menu « Plateforme locale » (`MERE`)

| Menu (écran) | Identifiant | État | Réalisation dans le poste | Description |
|---|---|---|---|---|
| Service et démarrage | `mere-service` | Réalisé | `EcranMereService` (`lib/modules/mere/mrc_plateforme.dart`) |  |
| Base de données locale | `mere-base` | Réalisé | `EcranMereBase` (`lib/modules/mere/mrc_plateforme.dart`) |  |
| Réseau local | `mere-reseau` | Réalisé | `EcranMereReseau` (`lib/modules/mere/mrc_plateforme.dart`) |  |
| Planificateur | `mere-planificateur` | Réalisé | `EcranMerePlanificateur` (`lib/modules/mere/mrc_exploitation.dart`) |  |
| Notifications serveur | `mere-notifications` | Réalisé | `EcranMereNotifications` (`lib/modules/mere/mrc_exploitation.dart`) |  |

### Méga-menu « Cycle de vie » (`MERE`)

| Menu (écran) | Identifiant | État | Réalisation dans le poste | Description |
|---|---|---|---|---|
| Assistant de première mise en service | `mere-mise-en-service` | Réalisé | `EcranMereMiseEnService` (`lib/modules/mere/mrc_cycle.dart`) |  |
| Mises à jour et compatibilité | `mere-mises-a-jour` | Réalisé | `EcranMereMisesAJour` (`lib/modules/mere/mrc_cycle.dart`) |  |
| Import de migration | `mere-import` | Réalisé | `EcranMereImport` (`lib/modules/mere/mrc_cycle.dart`) |  |

### Méga-menu « Ce poste » (`CFG`)

| Menu (écran) | Identifiant | État | Réalisation dans le poste | Description |
|---|---|---|---|---|
| Ce poste (mode fileul / mère) | `cfg-poste` | À porter | `ReglagesPoste` (`lib/modules/reglages_poste.dart`) |  |
| Paramètres de ce poste | `cfg-parametres-poste` | Réalisé | `EcranParametresPosteFileul` (`lib/modules/cfg/cfg_parametres_poste.dart`) |  |
| Synchronisation | `cfg-synchronisation` | Réalisé · Ajouté | `EcranSynchronisationFileul` (`lib/modules/mere/synchro_fileul_ecran.dart`) |  |
| Échanges entre postes (mode pair) | `cfg-pair` | Réalisé | `EcranPair` (`lib/modules/cfg/cfg_pair.dart`) |  |
| Export, import et mise à jour | `cfg-base-portable` | Réalisé | `EcranBasePortable` (`lib/modules/cfg/cfg_base_portable.dart`) |  |

## Ruban « Pilotage »

### Méga-menu « Pilotage & analyse » (`PIL`)

| Menu (écran) | Identifiant | État | Réalisation dans le poste | Description |
|---|---|---|---|---|
| Direction | `dash-direction` | Réalisé | `EcranDirection` (`lib/modules/pil/pil_direction.dart`) |  |
| Tableau de bord décisionnel | `m12-tableau-decisionnel` | Réalisé | `EcranTableauDecisionnel` (`lib/modules/pil/pil_gestion.dart`) |  |
| Statistiques de la Direction | `dash-da` | Réalisé | `EcranDa` (`lib/modules/pil/pil_direction.dart`) |  |
| Tableau de bord dynamique croisé | `dash-croise` | Réalisé | `EcranCroise` (`lib/modules/pil/pil_direction.dart`) |  |
| Statistiques des consultations | `m2-stats-consultations` | Réalisé | `EcranStatsConsultations` (`lib/modules/pil/pil_clinique.dart`) |  |
| Statistiques des hospitalisations | `m3-stats-hospitalisations` | Réalisé | `EcranStatsHospitalisations` (`lib/modules/pil/pil_clinique.dart`) |  |
| Statistiques du bloc & anesthésie | `m3-stats-bloc` | Réalisé | `EcranStatsBloc` (`lib/modules/pil/pil_clinique.dart`) |  |
| Statistiques maternité & naissances | `m4-stats-maternite` | Réalisé | `EcranStatsMaternite` (`lib/modules/pil/pil_clinique.dart`) |  |
| Statistiques des examens | `m5-stats-examens` | Réalisé | `EcranStatsExamens` (`lib/modules/pil/pil_clinique.dart`) |  |
| Statistiques de l’imagerie médicale | `m2-stats-echographie` | Réalisé | `EcranStatsImagerie` (`lib/modules/pil/pil_clinique.dart`) |  |
| Recettes & charges par groupe | `m12-rentabilite-groupes` | Réalisé | `EcranRentabiliteGroupes` (`lib/modules/pil/pil_gestion.dart`) |  |
| Coût global de l’agent | `m10-cout-agent` | Réalisé | `EcranCoutAgent` (`lib/modules/pil/pil_gestion.dart`) |  |
| Statistiques RH | `pil-stats-rh` | Réalisé · Ajouté | `EcranStatsRh` (`lib/modules/pil/pil_stats_rh.dart`) |  |
| Statistiques des assurances | `pil-stats-assurances` | Réalisé · Ajouté | `EcranStatsAssurances` (`lib/modules/m9/assurance_lot3.dart`) |  |
| Statistiques des dotations & action sociale | `pil-stats-dotations` | Réalisé | `EcranStatsDotations` (`lib/modules/dot/stats_dotations.dart`) |  |
| Administrateur | `dash-admin` | Réalisé | `EcranAdmin` (`lib/modules/pil/pil_direction.dart`) |  |

### Méga-menu « Gestion & trésorerie » (`M12`)

| Menu (écran) | Identifiant | État | Réalisation dans le poste | Description |
|---|---|---|---|---|
| Besoin en fonds de roulement | `m12-bfr` | Réalisé | `EcranBfr` (`lib/modules/m12/cpc_bfr.dart`) |  |
| Coût à l’activité | `m12-cout-activite` | Réalisé | `EcranCoutActivite` (`lib/modules/m12/cpc_cout_activite.dart`) |  |

### Méga-menu « Tableaux de bord par poste » (`DASH`)

| Menu (écran) | Identifiant | État | Réalisation dans le poste | Description |
|---|---|---|---|---|
| Accueil | `dash-receptionniste` | Réalisé | `EcranDashReception` (`lib/modules/dash/tba_reception.dart`) |  |
| Caisse | `dash-caissier` | Réalisé | `EcranDashCaissier` (`lib/modules/dash/tba_caissier.dart`) |  |
| Infirmier / Sage-femme | `dash-infirmier` | Réalisé | `EcranDashInfirmier` (`lib/modules/dash/tba_infirmier.dart`) |  |
| Médecin | `dash-medecin` | Réalisé | `EcranDashMedecin` (`lib/modules/dash/tba_medecin.dart`) |  |
| Aide-soignante | `dash-aide-soignant` | Réalisé | `EcranDashAideSoignant` (`lib/modules/dash/tbb_postes.dart`) |  |
| Surveillant | `dash-surveillant` | Réalisé | `EcranDashSurveillant` (`lib/modules/dash/tbb_postes.dart`) |  |
| Chirurgien | `dash-chirurgien` | Réalisé | `EcranDashChirurgien` (`lib/modules/dash/tbb_bloc.dart`) |  |
| Anesthésiste | `dash-anesthesiste` | Réalisé | `EcranDashAnesthesiste` (`lib/modules/dash/tbb_bloc.dart`) |  |
| Responsable Bloc Opératoire | `dash-responsable-bloc` | Réalisé · Ajouté | `EcranDashResponsableBloc` (`lib/modules/dash/tbb_responsable_bloc.dart`) |  |
| Responsable Maternité | `dash-sage-femme` | Réalisé | `EcranDashMaternite` (`lib/modules/dash/tbb_maternite.dart`) |  |
| Échographie | `dash-echographiste` | Réalisé | `EcranDashEchographiste` (`lib/modules/dash/tbb_postes.dart`) |  |
| Responsable Radiologie | `dash-responsable-radiologie` | Réalisé | `EcranDashResponsableRadiologie` (`lib/modules/dash/tbb_radiologie.dart`) |  |
| Biologiste médical | `dash-laborantin` | Réalisé | `EcranDashLaborantin` (`lib/modules/dash/tba_laborantin.dart`) |  |
| Pharmacie | `dash-pharmacien` | Réalisé | `EcranDashPharmacien` (`lib/modules/dash/tba_pharmacien.dart`) |  |
| Gestionnaire de stock | `dash-stock` | Réalisé | `EcranDashStock` (`lib/modules/dash/tba_stock.dart`) |  |
| Comptabilité | `dash-comptable` | Réalisé | `EcranDashComptable` (`lib/modules/dash/tba_comptable.dart`) |  |
| Assistant Comptable | `dash-aide-comptable` | Réalisé | `EcranDashAideComptable` (`lib/modules/dash/tbb_bloc.dart`) |  |
| Responsable Assurance | `dash-responsable-assurance` | Réalisé | `EcranDashResponsableAssurance` (`lib/modules/dash/tbb_assurance.dart`) |  |
| Ressources humaines | `dash-rh` | Réalisé | `EcranDashRh` (`lib/modules/dash/tba_rh.dart`) |  |
| Agent administratif | `dash-admin-agent` | Réalisé | `EcranDashAgentAdmin` (`lib/modules/dash/tba_agent_admin.dart`) |  |
| Assistant de Direction | `dash-assistant-comptable` | Réalisé | `EcranDashAssistantDirection` (`lib/modules/dash/tbb_assistant_comptable.dart`) |  |
| Ambulance | `dash-ambulancier` | Réalisé | `EcranDashAmbulancier` (`lib/modules/dash/tbb_postes.dart`) |  |

## Écrans à porter (liste de travail pour SIGH-CNT)

**Poste mère** (1)
- Ce poste › Ce poste (mode fileul / mère) (`cfg-poste`)

## Écrans ajoutés au ruban (hors maquette)

- `mecef-boitier` : Boîtier de ce poste (Compta › MECeF — Facture normalisée)
- `cfg-sonorisation` : Sonorisation (Système › Règles & paramètres)
- `m8-etat-caisse-modalite` : État de caisse par modalité (Caisse › Encaissements & caisse)
- `m8-factures-tiers` : Factures à un tiers (Caisse › Facturation)
- `m8-rapprochement-mm` : Rapprochement Paiements (Caisse › Encaissements & caisse)
- `m8-sessions-caisse` : Sessions de caisse (Caisse › Encaissements & caisse)
- `m8-remboursements-caisse`
- `m8-credits-patients` : Crédits patients (avoirs à rendre) (Caisse › Encaissements & caisse)
- `m8-parametres-caisse` : Paramètres de caisse (Caisse › Encaissements & caisse)
- `m1-elements-medicaux` : Éléments médicaux (Soins › Patients & Dossier médical)
- `m3-bloc-programmation` : Programmation du bloc (Hospitalisation › Bloc opératoire & anesthésie)
- `m3-bloc-dossier` : Dossier opératoire (Hospitalisation › Bloc opératoire & anesthésie)
- `dash-responsable-bloc` : Responsable Bloc Opératoire (Pilotage › Tableaux de bord par poste)
- `m3-poste-soins` : Mon service (poste de soins) (Hospitalisation › Hospitalisation & surveillance)
- `m8-facture-fiche` : Fiche facture (Caisse › Facturation)
- `m7-facture-fournisseur-fiche` : Fiche facture fournisseur (Logistique › Achats & Fournisseurs)
- `m7-fournisseur-fiche` : Fiche fournisseur (Logistique › Achats & Fournisseurs)
- `m9-compagnie-fiche` : Fiche compagnie d’assurance (Assurance › Assurances & Créances)
- `m9-encaissements` : Encaissements & ventilation des paiements assureurs (Assurance › Assurances & Créances)
- `m9-rejets` : Rejets & contestations (retours assureurs) (Assurance › Assurances & Créances)
- `m6-produit-fiche` : Fiche médicament / produit (Logistique › Pharmacie & Stocks)
- `cfg-acte-fiche` : Fiche acte / prestation (Accueil › Tarification & information patient)
- `m1-piece-fiche` : Fiche certificat / attestation (Soins › Patients & Dossier médical)
- `m5-resultat-fiche` : Fiche résultat de laboratoire (Examens › Laboratoire)
- `m14-soignant-fiche` : Fiche prescripteur / exécutant (RH › Personnel de soins)
- `cfg-analyse-fiche` : Fiche analyse (Accueil › Tarification & information patient)
- `m12-compte-fiche` : Fiche compte comptable (Compta › Comptabilité courante)
- `mere-synchronisation` : Synchronisation (Poste mère › Exploitation de la synchronisation)
- `cfg-synchronisation` : Synchronisation (Poste mère › Ce poste)
- `mere-demandes-acces` : Demandes d’accès (Poste mère › Exploitation de la synchronisation)
- `m10-affectations` : Affectation de poste (RH › Personnel & carrière)
- `pil-stats-rh` : Statistiques RH (Pilotage › Pilotage & analyse)
- `m10-remunerations-a-valider` : Propositions à valider (RH › Personnel & carrière)
- `m10-grille-salariale` : Grille salariale (RH › Personnel & carrière)
- `m10-assurance-tableau`
- `m10-assurance-repertoire` : Agents et ayants droit (Assurance › Assurance du personnel)
- `m10-assurance-fiche` : Fiche agent et famille (Assurance › Assurance du personnel)
- `m10-assurance-bons` : Bons de prise en charge (Assurance › Assurance du personnel)
- `m10-verifier-bon` : Vérifier un bon (Assurance › Assurance du personnel)
- `imp-grille-salariale` : Importation de la grille salariale (Système › Importation de données)
- `imp-ambulances` : Importation du répertoire des ambulances (Système › Importation de données)
- `imp-pathologies` : Importation du référentiel des pathologies (CIM-10) (Système › Importation de données)
- `imp-tranches-age` : Importation des tranches d’âge du ministère (Système › Importation de données)
- `imp-birads` : Importation des catégories BI-RADS (Système › Importation de données)
- `m4-demande-imagerie` : Demande d’imagerie (Maternité › Suivi & soins)
- `m4-hospitalisation` : Hospitalisation maternité (grossesses pathologiques) (Maternité › Suivi & soins)
- `m4-suites-couches` : Suites de couches (Maternité › Suivi & soins)
- `m2-venues-jour` : Venues du jour (Accueil › Accueil du jour)
- `m2-tri-arrivee` : Tri à l’arrivée (Accueil › Accueil du jour)
- `m3-transmissions` : Transmissions infirmières (Hospitalisation › Hospitalisation & surveillance)
- `m3-evaluations-infirmieres` : Évaluations infirmières (Hospitalisation › Hospitalisation & surveillance)
- `m3-bilan-hydrique` : Bilan hydrique & drains (Hospitalisation › Hospitalisation & surveillance)
- `m3-transferts-services` : Transferts entre services (Hospitalisation › Hospitalisation & surveillance)
- `m4-salle-naissance` : Tableau de la salle de naissance (Maternité › Suivi & soins)
- `m4-vaccination-nouveau-ne` : Vaccination du nouveau-né (Maternité › Suivi & soins)
- `m8-cautions` : Cautions & avances (Caisse › Encaissements & caisse)
- `m8-file-encaissement` : File d’encaissement (Caisse › Encaissements & caisse)
- `m8-recettes-caissiers` : Recettes par caissier (Caisse › Encaissements & caisse)
- `m2-urgences` : Urgences (Soins › Urgences & santé publique)
- `m2-maladies-declaration` : Maladies à déclaration obligatoire (Soins › Urgences & santé publique)
- `m2-vaccinations` : Vaccinations (tous âges) (Soins › Urgences & santé publique)
- `m2-maladies-chroniques` : Suivi des maladies chroniques (Soins › Urgences & santé publique)
- `m5-controle-qualite` : Contrôle qualité (Examens › Laboratoire)
- `m5-sous-traitance` : Analyses sous-traitées (Examens › Laboratoire)
- `m2-comptes-rendus-imagerie` : Comptes rendus d’imagerie (Examens › Imagerie médicale)
- `m7-retours-fournisseurs` : Retours fournisseurs (Logistique › Achats & Fournisseurs)
- `m6-rappels-lots` : Rappels de lots (Logistique › Pharmacie & Stocks)
- `mecef-rapprochement-compta` : Rapprochement MECeF ↔ comptabilité (Compta › MECeF — Facture normalisée)
- `m12-comptes-tiers` : Comptes de tiers & lettrage (Compta › Comptabilité courante)
- `m12-cloture-mensuelle` : Clôture mensuelle (Compta › États & clôtures)
- `m12-export-comptable` : Export comptable (Compta › États & clôtures)
- `m9-accords-prealables` : Accords préalables (Assurance › Assurances & Créances)
- `m9-extrait-compte` : Extrait de compte assureur (Assurance › Assurances & Créances)
- `pil-stats-assurances` : Statistiques des assurances (Pilotage › Pilotage & analyse)

