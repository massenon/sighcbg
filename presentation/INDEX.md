# Index des spécimens (engendré par l’outil — ne pas éditer à la main)

Dossier engendré par `apps/poste/tool/specimens/generer_specimens_test.dart` : 241 spécimens.


## CFG — Configuration de la clinique

| Document | Fichier | Écran source | Rôle | Geste |
|---|---|---|---|---|
| Aperçu du papier à en-tête | `cfg-configuration/apercu-du-papier-a-en-tete.pdf` | `cfg-branding` | admin | vue › Prévisualiser un état |
| Axes analytiques | `cfg-configuration/axes-analytiques.pdf` | `cfg-centres-couts` | admin | vue › ligne 1 › Imprimer la sélection |
| Catalogue tarifaire | `cfg-configuration/catalogue-tarifaire.pdf` | `cfg-catalogue` | admin | vue › Imprimer le catalogue |
| Grille tarifaire des actes et prestations | `cfg-configuration/grille-tarifaire-des-actes-et-prestations.pdf` | `cfg-tarifs` | admin | onglet « Actes & hospitalisation » › Imprimer la grille tarifaire |
| Grille tarifaire | `cfg-configuration/grille-tarifaire.pdf` | `cfg-tarifs` | admin | vue › Imprimer la grille |
| Matrice de traçabilité des règles métier | `cfg-configuration/matrice-de-tracabilite-des-regles-metier.pdf` | `cfg-regles` | admin | vue › Imprimer la matrice |
| Matrice « document collecté → rôle dans le logiciel » | `cfg-configuration/matrice-document-collecte-role-dans-le-logiciel.pdf` | `cfg-regles` | admin | vue › ligne 1 › Imprimer la sélection |
| Natures proposées à l’émission | `cfg-configuration/natures-proposees-a-l-emission.pdf` | `cfg-natures-facture` | admin | vue › ligne 1 › Imprimer la sélection |
| Opérateurs GSM | `cfg-configuration/operateurs-gsm.pdf` | `cfg-operateurs-gsm` | admin | vue › ligne 1 › Imprimer la sélection |
| Organigramme de la CLINIQUE BAGUIDI | `cfg-configuration/organigramme-de-la-clinique-baguidi.pdf` | `cfg-organisation` | admin | onglet « Organigramme » › Imprimer l’organigramme |
| Registre des certificats délivrés | `cfg-configuration/registre-des-certificats-delivres.pdf` | `cfg-certificats` | admin | vue › ligne 1 › Imprimer la sélection |
| Répartition des secteurs de la clinique | `cfg-configuration/repartition-des-secteurs-de-la-clinique.pdf` | `cfg-organisation` | admin | vue › Imprimer la répartition |

## GED — Gestion documentaire

| Document | Fichier | Écran source | Rôle | Geste |
|---|---|---|---|---|
| Bordereau d’archivage documentaire | `ged/bordereau-d-archivage-documentaire.pdf` | `ged-archives` | agentadmin | vue › Éditer le bordereau d’archivage |
| Fiche documentaire | `ged/fiche-documentaire.pdf` | `ged-bibliotheque` | agentadmin | vue › Imprimer la fiche |

## M1 — Patients & dossier médical

| Document | Fichier | Écran source | Rôle | Geste |
|---|---|---|---|---|
| Antécédents et allergies par dossier | `m01-patients/antecedents-et-allergies-par-dossier.pdf` | `m1-antecedents` | medecin | vue › ligne 2 › Imprimer la sélection |
| ATTESTATION DE GROSSESSE | `m01-patients/attestation-de-grossesse.pdf` | `m1-piece-fiche` | reception | vue › ligne 1 › Imprimer la pièce |
| CERTIFICAT MÉDICAL D’ACCOUCHEMENT | `m01-patients/certificat-medical-d-accouchement.pdf` | `m1-pieces` | reception | vue › ligne 10 › Imprimer l’état (ligne 10) |
| CERTIFICAT MÉDICAL D’APTITUDE | `m01-patients/certificat-medical-d-aptitude.pdf` | `m1-pieces` | reception | vue › Imprimer l’état |
| Dossier complet du patient | `m01-patients/dossier-complet-du-patient.pdf` | `m1-patients` | reception | fabrique : dossier-patient-complet |
| État d’avancement de la numérisation | `m01-patients/etat-d-avancement-de-la-numerisation.pdf` | `m1-numerisation` | reception | vue › Éditer l’état d’avancement |
| FICHE DE RÉFÉRENCE | `m01-patients/fiche-de-reference.pdf` | `m1-reference` | reception | vue › Imprimer l’état |
| Fiche patient | `m01-patients/fiche-patient.pdf` | `m1-patients` | reception | vue › Imprimer l’état |

## M2 — Rendez-vous, consultations, imagerie, spécialités

| Document | Fichier | Écran source | Rôle | Geste |
|---|---|---|---|---|
| À exécuter — examens réglés | `m02-consultations/a-executer-examens-regles.pdf` | `m2-dashboard-imagerie` | medecin | vue › ligne 1 › Imprimer la sélection |
| Agenda — IDOHOU Abraham | `m02-consultations/agenda-idohou-abraham.pdf` | `m2-agenda-medecin` | medecin | vue › ligne 1 › Imprimer la sélection |

## M2 — Rendez-vous, consultations, imagerie, spécialités

| Document | Fichier | Écran source | Rôle | Geste |
|---|---|---|---|---|
| COMPTE RENDU DE CONSULTATION — CARDIOLOGIE | `m02-consultations/compte-rendu-de-consultation-cardiologie.pdf` | `spec-cardiologie-consultation` | medecin | vue › Voir la consultation › Imprimer |
| COMPTE RENDU DE CONSULTATION — CHIRURGIE | `m02-consultations/compte-rendu-de-consultation-chirurgie.pdf` | `spec-chirurgie-consultation` | medecin | vue › Voir la consultation › Imprimer |
| COMPTE RENDU DE CONSULTATION — ENDOCRINOLOGIE | `m02-consultations/compte-rendu-de-consultation-endocrinologie.pdf` | `spec-endocrinologie-consultation` | medecin | vue › Voir la consultation › Imprimer |
| COMPTE RENDU DE CONSULTATION — GYNÉCOLOGIE | `m02-consultations/compte-rendu-de-consultation-gynecologie.pdf` | `spec-gynecologie-consultation` | medecin | vue › Voir la consultation › Imprimer |
| COMPTE RENDU DE CONSULTATION — KINÉSITHÉRAPIE | `m02-consultations/compte-rendu-de-consultation-kinesitherapie.pdf` | `spec-kinesitherapie-consultation` | medecin | vue › Voir la consultation › Imprimer |
| COMPTE RENDU DE CONSULTATION — MÉDECINE DU TRAVAIL | `m02-consultations/compte-rendu-de-consultation-medecine-du-travail.pdf` | `spec-medecine-travail-consultation` | medecin | vue › Voir la consultation › Imprimer |
| COMPTE RENDU DE CONSULTATION — NEUROLOGIE | `m02-consultations/compte-rendu-de-consultation-neurologie.pdf` | `spec-neurologie-consultation` | medecin | vue › Voir la consultation › Imprimer |
| COMPTE RENDU DE CONSULTATION — OPHTALMOLOGIE | `m02-consultations/compte-rendu-de-consultation-ophtalmologie.pdf` | `spec-ophtalmologie-consultation` | medecin | vue › Voir la consultation › Imprimer |
| COMPTE RENDU DE CONSULTATION — PÉDIATRIE | `m02-consultations/compte-rendu-de-consultation-pediatrie.pdf` | `spec-pediatrie-consultation` | medecin | vue › Voir la consultation › Imprimer |
| COMPTE RENDU DE CONSULTATION — RHUMATOLOGIE | `m02-consultations/compte-rendu-de-consultation-rhumatologie.pdf` | `spec-rhumatologie-consultation` | medecin | vue › Voir la consultation › Imprimer |
| COMPTE RENDU DE CONSULTATION — UROLOGIE | `m02-consultations/compte-rendu-de-consultation-urologie.pdf` | `spec-urologie-consultation` | medecin | vue › Voir la consultation › Imprimer |

## M2 — Rendez-vous, consultations, imagerie, spécialités

| Document | Fichier | Écran source | Rôle | Geste |
|---|---|---|---|---|
| Compte rendu de consultation | `m02-consultations/compte-rendu-de-consultation.pdf` | `m2-rendezvous` | medecin | onglet « Honorés (apurés de l’agenda) » › ligne 1 › Imprimer |
| DOSSIER DE CONSULTATION | `m02-consultations/dossier-de-consultation.pdf` | `m2-dossiers-consultation` | medecin | vue › Imprimer le dossier |
| ÉCHOGRAPHIE ABDOMINALE | `m02-consultations/echographie-abdominale.pdf` | `m2-imagerie` | medecin | vue › Imprimer le compte rendu |
| ÉCHOGRAPHIE ABDOMINO-PELVIENNE | `m02-consultations/echographie-abdomino-pelvienne.pdf` | `m2-imagerie` | medecin | vue › ligne 2 › Imprimer le compte rendu (ligne 2) |
| FICHE D’APTITUDE — MÉDECINE DU TRAVAIL | `m02-consultations/fiche-d-aptitude-medecine-du-travail.pdf` | `m2-mdt-visites` | medecin | vue › Voir la visite › Imprimer la fiche d’aptitude |
| IRM DU RACHIS LOMBAIRE | `m02-consultations/irm-du-rachis-lombaire.pdf` | `m2-imagerie-irm` | medecin | vue › Imprimer le compte rendu |
| Lignes sélectionnées | `m02-consultations/lignes-selectionnees.pdf` | `m2-consultations` | medecin | vue › ligne 1 › Imprimer la sélection |
| MAMMOGRAPHIE DIAGNOSTIQUE | `m02-consultations/mammographie-diagnostique.pdf` | `m2-imagerie-mammographie` | medecin | vue › Imprimer le compte rendu |
| Ordonnance médicale | `m02-consultations/ordonnance-medicale.pdf` | `m2-ordonnances` | medecin | vue › Imprimer |
| RADIOGRAPHIE DU RACHIS | `m02-consultations/radiographie-du-rachis.pdf` | `m2-imagerie-radiographie` | medecin | vue › Imprimer le compte rendu |
| SCANNER ABDOMINO-PELVIEN | `m02-consultations/scanner-abdomino-pelvien.pdf` | `m2-imagerie-scanner` | medecin | vue › ligne 2 › Imprimer le compte rendu (ligne 2) |
| SCANNER CÉRÉBRAL | `m02-consultations/scanner-cerebral.pdf` | `m2-imagerie-scanner` | medecin | vue › Imprimer le compte rendu |
| Tableau de morbidité | `m02-consultations/tableau-de-morbidite.pdf` | `m2-pathologies` | medecin | vue › Imprimer le tableau |
| Types de consultation et prix en vigueur | `m02-consultations/types-de-consultation-et-prix-en-vigueur.pdf` | `m2-tarifs-consultation` | medecin | vue › ligne 1 › Imprimer la sélection |

## M3 — Hospitalisation, soins & bloc

| Document | Fichier | Écran source | Rôle | Geste |
|---|---|---|---|---|
| Bon d’admission | `m03-hospitalisation/bon-d-admission.pdf` | `m3-admissions` | infirmier | vue › Imprimer l’état |
| BON DE PANSEMENT | `m03-hospitalisation/bon-de-pansement.pdf` | `m3-bons-pansements` | infirmier | fabrique : bon-pansement |
| Bon de sortie d’hospitalisation | `m03-hospitalisation/bon-de-sortie-d-hospitalisation.pdf` | `m3-sorties` | infirmier | vue › Préparer la sortie › Éditer le bon de sortie |
| COMPTE RENDU D’ANESTHÉSIE | `m03-hospitalisation/compte-rendu-d-anesthesie.pdf` | `m3-cr-anesthesie` | infirmier | vue › Imprimer le compte rendu |
| COMPTE RENDU OPÉRATOIRE | `m03-hospitalisation/compte-rendu-operatoire.pdf` | `m3-bloc-cro` | infirmier | vue › Imprimer le compte rendu |
| CONSULTATION PRÉ-ANESTHÉSIQUE | `m03-hospitalisation/consultation-pre-anesthesique.pdf` | `m3-cpa` | infirmier | vue › Imprimer la fiche |
| Feuille de mise en observation | `m03-hospitalisation/feuille-de-mise-en-observation.pdf` | `m3-observation` | infirmier | vue › Imprimer la feuille |
| Feuille de soins | `m03-hospitalisation/feuille-de-soins.pdf` | `m3-soins` | infirmier | vue › Imprimer l’état |
| Feuille de température | `m03-hospitalisation/feuille-de-temperature.pdf` | `m3-feuille-temperature` | infirmier | vue › Imprimer la feuille |
| Plan d’occupation des lits | `m03-hospitalisation/plan-d-occupation-des-lits.pdf` | `m3-chambres` | infirmier | vue › Imprimer le plan |
| RAPPORT MÉDICAL | `m03-hospitalisation/rapport-medical.pdf` | `m3-rapport` | infirmier | vue › Imprimer le rapport |
| Référentiel des lits | `m03-hospitalisation/referentiel-des-lits.pdf` | `m3-chambres` | infirmier | vue › ligne 1 › Imprimer la sélection |
| Relevés de constantes | `m03-hospitalisation/releves-de-constantes.pdf` | `m3-feuille-temperature` | infirmier | vue › ligne 1 › Imprimer la sélection |
| Sortie contre avis médical | `m03-hospitalisation/sortie-contre-avis-medical.pdf` | `m3-sortie-avis-medical` | infirmier | fabrique : sortie-avis-medical |

## M4 — Maternité, naissances & décès

| Document | Fichier | Écran source | Rôle | Geste |
|---|---|---|---|---|
| Attestation de naissance | `m04-maternite/attestation-de-naissance.pdf` | `m4-naissances` | infirmier | vue › Imprimer l’état |
| Carte maternelle — suivi CPN | `m04-maternite/carte-maternelle-suivi-cpn.pdf` | `m4-cpn` | infirmier | vue › Imprimer l’état |
| CERTIFICAT DE REPOS | `m04-maternite/certificat-de-repos.pdf` | `m4-accouchements` | infirmier | vue › Consulter › Certificat de repos post-partum |
| Consultation post-natale | `m04-maternite/consultation-post-natale.pdf` | `m4-cpon` | infirmier | vue › Imprimer l’état |
| Déclaration de décès | `m04-maternite/declaration-de-deces.pdf` | `m4-deces` | infirmier | vue › Imprimer l’état |
| Dossier obstétrical | `m04-maternite/dossier-obstetrical.pdf` | `m4-dossier-obstetrical` | infirmier | vue › Imprimer l’état |
| Fiche d’accouchement | `m04-maternite/fiche-d-accouchement.pdf` | `m4-accouchements` | infirmier | vue › Imprimer l’état |
| Fiche de planification familiale | `m04-maternite/fiche-de-planification-familiale.pdf` | `m4-planification` | infirmier | vue › Imprimer l’état |
| Fiche de suivi de grossesse | `m04-maternite/fiche-de-suivi-de-grossesse.pdf` | `m4-maternite` | infirmier | vue › Imprimer l’état |
| PARTOGRAPHIE | `m04-maternite/partographie.pdf` | `m4-partogramme` | infirmier | vue › Imprimer |
| Registre SONUB / SONUC — fiche d’urgence | `m04-maternite/registre-sonub-sonuc-fiche-d-urgence.pdf` | `m4-sonu` | infirmier | vue › Imprimer l’état |
| Volet nouveau-né | `m04-maternite/volet-nouveau-ne.pdf` | `m4-dossier-bebe` | infirmier | vue › Imprimer l’état |

## M5 — Laboratoire & banque de sang

| Document | Fichier | Écran source | Rôle | Geste |
|---|---|---|---|---|
| Activité du laboratoire d’analyses biomédicales | `m05-laboratoire/activite-du-laboratoire-d-analyses-biomedicales.pdf` | `m5-stats` | laborantin | vue › Imprimer l’état |
| Bon de demande de sang | `m05-laboratoire/bon-de-demande-de-sang.pdf` | `m5-banque-sang` | laborantin | vue › Bon de demande de sang |
| Bon de prélèvement | `m05-laboratoire/bon-de-prelevement.pdf` | `m5-demandes` | laborantin | vue › Imprimer l’état |
| Bulletin d’analyses bio-médicales | `m05-laboratoire/bulletin-d-analyses-bio-medicales.pdf` | `m5-prelevement` | laborantin | vue › Imprimer le bon d’analyse |
| Carte de donneur de sang | `m05-laboratoire/carte-de-donneur-de-sang.pdf` | `m5-donneurs` | laborantin | vue › Imprimer l’état |
| Détail des examens — 09/10/2026 au 07/11/2026 | `m05-laboratoire/detail-des-examens-09-10-2026-au-07-11-2026.pdf` | `m5-stats` | laborantin | vue › ligne 1 › Imprimer la sélection |
| Échantillons prélevés, à acheminer | `m05-laboratoire/echantillons-preleves-a-acheminer.pdf` | `m5-prelevement` | laborantin | onglet « À transmettre » › ligne 1 › Imprimer la sélection |
| Échantillons reçus au laboratoire | `m05-laboratoire/echantillons-recus-au-laboratoire.pdf` | `m5-prelevement` | laborantin | onglet « Reçus au laboratoire » › ligne 1 › Imprimer la sélection |
| Patients attendus en salle de prélèvement | `m05-laboratoire/patients-attendus-en-salle-de-prelevement.pdf` | `m5-prelevement` | laborantin | vue › ligne 1 › Imprimer la sélection |
| Poches de sang | `m05-laboratoire/poches-de-sang.pdf` | `m5-banque-sang` | laborantin | vue › ligne 1 › Imprimer la sélection |
| Références de laboratoire — état du stock | `m05-laboratoire/references-de-laboratoire-etat-du-stock.pdf` | `m5-reactifs-stats` | laborantin | vue › ligne 1 › Imprimer la sélection |
| Référentiel des valeurs de référence | `m05-laboratoire/referentiel-des-valeurs-de-reference.pdf` | `m5-valeurs-reference` | laborantin | vue › Imprimer le référentiel |
| Résultat d’analyse de laboratoire | `m05-laboratoire/resultat-d-analyse-de-laboratoire.pdf` | `m5-impression-resultats` | laborantin | vue › Imprimer |
| Stock des réactifs et consommables | `m05-laboratoire/stock-des-reactifs-et-consommables.pdf` | `m5-reactifs` | laborantin | vue › ligne 1 › Imprimer la sélection |
| Tarifs des analyses de laboratoire | `m05-laboratoire/tarifs-des-analyses-de-laboratoire.pdf` | `m5-catalogue` | laborantin | vue › Imprimer le catalogue |
| Variables et valeurs de référence | `m05-laboratoire/variables-et-valeurs-de-reference.pdf` | `m5-valeurs-reference` | laborantin | vue › ligne 1 › Imprimer la sélection |

## M6 — Pharmacie & stocks

| Document | Fichier | Écran source | Rôle | Geste |
|---|---|---|---|---|
| Bon d’expression de besoins | `m06-pharmacie-stocks/bon-d-expression-de-besoins.pdf` | `m6-alertes` | stock | onglet « Besoins validés — achats & logistique » › Imprimer le bon |
| Bon de sortie de stock — dispensation | `m06-pharmacie-stocks/bon-de-sortie-de-stock-dispensation.pdf` | `m6-dispensation` | stock | fabrique : bon-dispensation |
| Bon de transfert de stock | `m06-pharmacie-stocks/bon-de-transfert-de-stock.pdf` | `m6-transferts` | stock | vue › Imprimer le bon |
| Bordereau de reprise du stock initial | `m06-pharmacie-stocks/bordereau-de-reprise-du-stock-initial.pdf` | `m6-import-grand-stock` | stock | vue › Éditer le bordereau |
| Constat de pertes et casses | `m06-pharmacie-stocks/constat-de-pertes-et-casses.pdf` | `m6-pertes` | stock | vue › Éditer le constat |
| État d’inventaire | `m06-pharmacie-stocks/etat-d-inventaire.pdf` | `m6-inventaire` | stock | vue › Imprimer l’état |
| État des produits périmés | `m06-pharmacie-stocks/etat-des-produits-perimes.pdf` | `m6-lots` | stock | vue › État des produits périmés |
| État détaillé des articles transférés | `m06-pharmacie-stocks/etat-detaille-des-articles-transferes.pdf` | `m6-transferts` | stock | onglet « Vue détaillée par article » › Imprimer l’état détaillé |
| État du stock détail (pharmacie d’urgence) | `m06-pharmacie-stocks/etat-du-stock-detail-pharmacie-d-urgence.pdf` | `m6-stock-detail` | stock | vue › Éditer l’état |
| État du stock gros (magasin central) | `m06-pharmacie-stocks/etat-du-stock-gros-magasin-central.pdf` | `m6-stock-gros` | stock | vue › Éditer l’état |
| Étiquettes produits | `m06-pharmacie-stocks/etiquettes-produits.pdf` | `m6-etiquetage` | stock | vue › Étiquettes |
| Fiche article | `m06-pharmacie-stocks/fiche-article.pdf` | `m6-produits` | stock | vue › Imprimer l’état |
| Fiche de lot | `m06-pharmacie-stocks/fiche-de-lot.pdf` | `m6-lots` | stock | vue › Imprimer l’état |
| Point détaillé des ventes | `m06-pharmacie-stocks/point-detaille-des-ventes.pdf` | `m6-point-ventes` | stock | vue › Point détaillé |
| Point global des ventes | `m06-pharmacie-stocks/point-global-des-ventes.pdf` | `m6-point-ventes` | stock | vue › Point global |
| Référentiel des emplacements | `m06-pharmacie-stocks/referentiel-des-emplacements.pdf` | `m6-etiquetage` | stock | vue › ligne 1 › Imprimer la sélection |
| Registre des pertes et casses | `m06-pharmacie-stocks/registre-des-pertes-et-casses.pdf` | `m6-pertes` | stock | vue › ligne 1 › Imprimer la sélection |
| Registre des transferts gros → détail | `m06-pharmacie-stocks/registre-des-transferts-gros-detail.pdf` | `m6-transferts` | stock | vue › Imprimer le registre détaillé |
| Stock restant à la pharmacie | `m06-pharmacie-stocks/stock-restant-a-la-pharmacie.pdf` | `m6-point-stock` | stock | vue › Imprimer le point |

## M7 — Achats & fournisseurs

| Document | Fichier | Écran source | Rôle | Geste |
|---|---|---|---|---|
| Bon de commande | `m07-achats/bon-de-commande.pdf` | `m7-commandes` | stock | vue › Imprimer |
| Bon de livraison | `m07-achats/bon-de-livraison.pdf` | `m7-livraisons` | stock | vue › Imprimer |
| Commandes en attente de réception | `m07-achats/commandes-en-attente-de-reception.pdf` | `m7-receptions` | stock | vue › ligne 1 › Imprimer la sélection |
| Écarts entre commande et livraison | `m07-achats/ecarts-entre-commande-et-livraison.pdf` | `m7-ecarts` | stock | vue › ligne 1 › Imprimer la sélection |
| État des écarts de livraison | `m07-achats/etat-des-ecarts-de-livraison.pdf` | `m7-ecarts` | stock | vue › Éditer l’état des manquants |
| Fiche fournisseur | `m07-achats/fiche-fournisseur.pdf` | `m7-fournisseurs` | stock | vue › Imprimer l’état |
| Procès-verbal de réception — réactifs | `m07-achats/proces-verbal-de-reception-reactifs.pdf` | `m7-pv-reception-reactifs` | stock | fabrique : pv-reactifs |
| PROCÈS-VERBAL DE RÉCEPTION | `m07-achats/proces-verbal-de-reception.pdf` | `m7-pv-reception-consommables` | stock | vue › Imprimer le PV |

## M8 — Facturation & caisse

| Document | Fichier | Écran source | Rôle | Geste |
|---|---|---|---|---|
| Attestation de remboursement | `m08-facturation-caisse/attestation-de-remboursement.pdf` | `m8-remboursements` | caissier | fabrique : remboursement-attestation |
| Avis d’annulation de facture | `m08-facturation-caisse/avis-d-annulation-de-facture.pdf` | `m8-remboursements` | caissier | fabrique : annulation-avis |
| Engagement de paiement | `m08-facturation-caisse/engagement-de-paiement.pdf` | `m8-reliquats` | caissier | fabrique : engagement-paiement |
| État de caisse journalier | `m08-facturation-caisse/etat-de-caisse-journalier.pdf` | `m8-caisse` | caissier | vue › Éditer l’arrêté de caisse |
| État des recettes | `m08-facturation-caisse/etat-des-recettes.pdf` | `m8-recettes` | caissier | vue › Éditer l’état |
| FACTURE D’AVOIR | `m08-facturation-caisse/facture-d-avoir.pdf` | `m8-facture-avoir` | da | vue › Imprimer l’avoir |
| Facture normalisée | `m08-facturation-caisse/facture-normalisee.pdf` | `m8-factures` | caissier | vue › Imprimer l’état |
| Facture pro-forma | `m08-facturation-caisse/facture-pro-forma.pdf` | `m8-proforma` | caissier | fabrique : facture-proforma |
| Pièces passées en caisse | `m08-facturation-caisse/pieces-passees-en-caisse.pdf` | `m8-operations` | caissier | vue › ligne 1 › Imprimer la sélection |
| Recettes — journalière | `m08-facturation-caisse/recettes-journaliere.pdf` | `m8-recettes` | caissier | vue › ligne 1 › Imprimer la sélection |
| Reçu de paiement | `m08-facturation-caisse/recu-de-paiement.pdf` | `m8-paiements` | caissier | fabrique : recu-detaille |
| Ticket de caisse 80 mm | `m08-facturation-caisse/ticket-de-caisse-80-mm.pdf` | `m8-facturation` | caissier | fabrique : ticket-caisse |

## M9 — Assurances & créances

| Document | Fichier | Écran source | Rôle | Geste |
|---|---|---|---|---|
| Attestation de prise en charge | `m09-assurances/attestation-de-prise-en-charge.pdf` | `m9-assures` | da | vue › Attestation de prise en charge |
| Balance âgée des créances par compagnie | `m09-assurances/balance-agee-des-creances-par-compagnie.pdf` | `m9-creances` | da | vue › ligne 1 › Imprimer la sélection |
| Convention de prise en charge | `m09-assurances/convention-de-prise-en-charge.pdf` | `m9-conventions` | da | vue › ligne 1 › Imprimer la convention |
| État des créances — tiers payeurs | `m09-assurances/etat-des-creances-tiers-payeurs.pdf` | `m9-creances` | da | vue › Éditer l’état des créances |
| FACTURE MÈRE — AFRICAINE DES ASSURANCES | `m09-assurances/facture-mere-africaine-des-assurances.pdf` | `m9-facture-mere` | da | vue › Aperçu de la facture mère |
| FACTURE MÈRE — NSIA ASSURANCE | `m09-assurances/facture-mere-nsia-assurance.pdf` | `m9-facture-mere` | da | NSIA › Aperçu de la facture mère |
| Facture — prestations de santé | `m09-assurances/facture-prestations-de-sante.pdf` | `m9-factures-assureur` | da | NSIA, mois en cours › Éditer la facture mensuelle |
| Factures avec prise en charge | `m09-assurances/factures-avec-prise-en-charge.pdf` | `m9-prises-en-charge` | da | vue › ligne 1 › Imprimer la sélection |
| Fiche compagnie d’assurance | `m09-assurances/fiche-compagnie-d-assurance.pdf` | `m9-compagnies` | da | vue › Imprimer l’état |
| Lettre de relance | `m09-assurances/lettre-de-relance.pdf` | `m9-relances` | da | vue › Imprimer la lettre |
| Registre des relances | `m09-assurances/registre-des-relances.pdf` | `m9-relances` | da | vue › ligne 1 › Imprimer la sélection |
| Relevé des prestations de la clinique | `m09-assurances/releve-des-prestations-de-la-clinique.pdf` | `m9-factures-assureur` | da | NSIA, mois en cours › Éditer le relevé |

## M10 — Ressources humaines

| Document | Fichier | Écran source | Rôle | Geste |
|---|---|---|---|---|
| Agents sans badge en cours | `m10-ressources-humaines/agents-sans-badge-en-cours.pdf` | `m10-badges` | da | onglet « Agents sans badge (8) » › ligne 1 › Imprimer la sélection |
| Badge du personnel — carte CR80 | `m10-ressources-humaines/badge-du-personnel-carte-cr80.pdf` | `m10-badges` | da | vue › Imprimer la carte |
| Badges en cours de validité | `m10-ressources-humaines/badges-en-cours-de-validite.pdf` | `m10-badges` | da | vue › ligne 1 › Imprimer la sélection |
| Badges imprimables | `m10-ressources-humaines/badges-imprimables.pdf` | `m10-badges-impression` | da | vue › ligne 1 › Imprimer la sélection |
| Barème d’évaluation | `m10-ressources-humaines/bareme-d-evaluation.pdf` | `m10-evaluations` | da | vue › ligne 1 › Imprimer la sélection |
| Contrat de travail | `m10-ressources-humaines/contrat-de-travail.pdf` | `m10-contrats` | da | vue › Imprimer l’état |
| Décision de congé | `m10-ressources-humaines/decision-de-conge.pdf` | `m10-conges` | da | vue › Imprimer l’état |
| DESCRIPTION DE POSTE | `m10-ressources-humaines/description-de-poste.pdf` | `m10-fiches-poste` | da | vue › Imprimer la fiche de poste |
| État de la prise en charge du personnel | `m10-ressources-humaines/etat-de-la-prise-en-charge-du-personnel.pdf` | `m10-assurance-personnel` | da | vue › Imprimer l’état |
| État de rémunération — prestataire externe | `m10-ressources-humaines/etat-de-remuneration-prestataire-externe.pdf` | `m10-prestataires` | da | vue › Imprimer l’état |
| État des gardes effectuées | `m10-ressources-humaines/etat-des-gardes-effectuees.pdf` | `m10-stats-gardes` | da | vue › Imprimer l’état |
| État des participations du personnel | `m10-ressources-humaines/etat-des-participations-du-personnel.pdf` | `m10-participations` | da | vue › Imprimer l’état |
| État des présences et absences | `m10-ressources-humaines/etat-des-presences-et-absences.pdf` | `m10-presences` | da | vue › Imprimer l’état |
| État des primes diverses | `m10-ressources-humaines/etat-des-primes-diverses.pdf` | `m10-primes` | da | vue › Éditer l’état des primes |
| Fiche individuelle de l’agent | `m10-ressources-humaines/fiche-individuelle-de-l-agent.pdf` | `m10-personnel` | da | vue › Imprimer l’état |
| Gardes par agent — du 09/10/2026 au 07/11/2026 | `m10-ressources-humaines/gardes-par-agent-du-09-10-2026-au-07-11-2026.pdf` | `m10-stats-gardes` | da | vue › ligne 1 › Imprimer la sélection |
| Note de service — primes diverses | `m10-ressources-humaines/note-de-service-primes-diverses.pdf` | `m10-primes` | da | vue › Imprimer la note |
| Note de service | `m10-ressources-humaines/note-de-service.pdf` | `m10-evaluations` | da | vue › Imprimer la note |
| Ordre de mission | `m10-ressources-humaines/ordre-de-mission.pdf` | `m10-missions` | da | vue › Imprimer l’ordre |
| Planche de badges (A4) | `m10-ressources-humaines/planche-de-badges-a4.pdf` | `m10-badges-impression` | da | vue › Imprimer la carte seule |
| Planning de garde et de permanence | `m10-ressources-humaines/planning-de-garde-et-de-permanence.pdf` | `m10-planning` | da | vue › Imprimer le planning |
| Planning des agents de sécurité et d’entretien | `m10-ressources-humaines/planning-des-agents-de-securite-et-d-entretien.pdf` | `m10-securite-entretien` | da | vue › Imprimer le planning |
| Primes acquises — novembre 2026 | `m10-ressources-humaines/primes-acquises-novembre-2026.pdf` | `m10-primes` | da | vue › ligne 2 › Imprimer la sélection |
| Reçu de participation | `m10-ressources-humaines/recu-de-participation.pdf` | `m10-participations` | da | vue › Imprimer le reçu |
| Registre des participations | `m10-ressources-humaines/registre-des-participations.pdf` | `m10-participations` | da | vue › ligne 1 › Imprimer la sélection |
| Registre des présences — 08/10/2026 au 07/11/2026 | `m10-ressources-humaines/registre-des-presences-08-10-2026-au-07-11-2026.pdf` | `m10-presences` | da | vue › ligne 1 › Imprimer la sélection |
| Registre des vacations | `m10-ressources-humaines/registre-des-vacations.pdf` | `m10-planning` | da | vue › Imprimer l’état |
| Statistiques des permanences | `m10-ressources-humaines/statistiques-des-permanences.pdf` | `m10-stats-permanences` | da | vue › Imprimer l’état |
| Taux de présence par service | `m10-ressources-humaines/taux-de-presence-par-service.pdf` | `m10-stats-presence` | da | vue › Imprimer l’état |

## M11 — Paie & primes

| Document | Fichier | Écran source | Rôle | Geste |
|---|---|---|---|---|
| Bulletin de paie | `m11-paie/bulletin-de-paie.pdf` | `m11-calcul` | da | vue › Bulletin de paie |
| Demande d’avance sur salaire | `m11-paie/demande-d-avance-sur-salaire.pdf` | `m11-avances` | da | vue › Imprimer l’état |
| Détail des cotisations — novembre 2026 | `m11-paie/detail-des-cotisations-novembre-2026.pdf` | `m11-cotisations` | da | vue › ligne 1 › Imprimer la sélection |
| État de l’impôt sur les traitements et salaires | `m11-paie/etat-de-l-impot-sur-les-traitements-et-salaires.pdf` | `m11-cotisations` | da | vue › État ITS |
| État des cotisations CNSS | `m11-paie/etat-des-cotisations-cnss.pdf` | `m11-cotisations` | da | vue › État CNSS |
| État des redevances ORTB | `m11-paie/etat-des-redevances-ortb.pdf` | `m11-cotisations` | da | vue › État ORTB |
| État du versement patronal de solidarité | `m11-paie/etat-du-versement-patronal-de-solidarite.pdf` | `m11-cotisations` | da | vue › État VPS |
| Journal de paie | `m11-paie/journal-de-paie.pdf` | `m11-calcul` | da | vue › Éditer le journal de paie |
| Lots de paie par période | `m11-paie/lots-de-paie-par-periode.pdf` | `m11-validation` | da | vue › ligne 1 › Imprimer la sélection |
| Redevances par agent — novembre 2026 | `m11-paie/redevances-par-agent-novembre-2026.pdf` | `m11-ortb` | da | vue › ligne 1 › Imprimer la sélection |

## M12 — Comptabilité & gestion

| Document | Fichier | Écran source | Rôle | Geste |
|---|---|---|---|---|
| 401000 — FOURNISSEURS, DETTES EN COMPTE (sous-compte SIGH) | `m12-comptabilite/401000-fournisseurs-dettes-en-compte-sous-compte-sigh.pdf` | `m12-grand-livre` | comptable | vue › ligne 1 › Imprimer la sélection |
| Balance analytique | `m12-comptabilite/balance-analytique.pdf` | `m12-analytique` | comptable | vue › Imprimer la balance analytique |
| Balance générale des comptes | `m12-comptabilite/balance-generale-des-comptes.pdf` | `m12-balance` | comptable | vue › Imprimer la balance |
| Barème de l’AIB — Acheteur avec IFU actif | `m12-comptabilite/bareme-de-l-aib-acheteur-avec-ifu-actif.pdf` | `m12-aib` | comptable | vue › Imprimer l’état |
| Barème de l’AIB — Acheteur sans IFU actif | `m12-comptabilite/bareme-de-l-aib-acheteur-sans-ifu-actif.pdf` | `m12-aib` | comptable | vue › ligne 2 › Imprimer l’état (ligne 2) |
| Besoin en fonds de roulement | `m12-comptabilite/besoin-en-fonds-de-roulement.pdf` | `m12-bfr` | comptable | vue › Imprimer l’état du BFR |
| Bilan d’ouverture — à-nouveaux | `m12-comptabilite/bilan-d-ouverture-a-nouveaux.pdf` | `m12-ouverture` | comptable | vue › Imprimer le bilan d’ouverture |
| Bilan | `m12-comptabilite/bilan.pdf` | `m12-immobilisations` | comptable | onglet « Report au bilan » › Ouvrir les états financiers › Imprimer le bilan |
| Compte de résultat — exercice 2025 | `m12-comptabilite/compte-de-resultat-exercice-2025.pdf` | `m12-baseline-2025` | comptable | vue › Imprimer le compte de résultat 2025 |
| Compte de résultat | `m12-comptabilite/compte-de-resultat.pdf` | `m12-compte-resultat` | comptable | vue › Imprimer le compte de résultat |
| Comptes bancaires de la clinique | `m12-comptabilite/comptes-bancaires-de-la-clinique.pdf` | `m12-banques` | comptable | vue › ligne 1 › Imprimer la sélection |
| Comptes du résultat net | `m12-comptabilite/comptes-du-resultat-net.pdf` | `m12-cloture` | comptable | onglet « Comptes de résultat » › ligne 1 › Imprimer la sélection |
| Coût à l’activité — marge sur consommables | `m12-comptabilite/cout-a-l-activite-marge-sur-consommables.pdf` | `m12-cout-activite` | comptable | vue › Imprimer l’analyse |
| État des dépenses de trésorerie | `m12-comptabilite/etat-des-depenses-de-tresorerie.pdf` | `m12-depenses` | comptable | vue › État des dépenses |
| Exercices comptables | `m12-comptabilite/exercices-comptables.pdf` | `m12-cloture` | comptable | vue › ligne 1 › Imprimer la sélection |
| Fiche de synthèse des principaux indicateurs financiers | `m12-comptabilite/fiche-de-synthese-des-principaux-indicateurs-financiers.pdf` | `m12-etats-financiers` | comptable | vue › Fiche de synthèse |
| Grand livre | `m12-comptabilite/grand-livre.pdf` | `m12-grand-livre` | comptable | vue › Imprimer le grand livre |
| Journal comptable | `m12-comptabilite/journal-comptable.pdf` | `m12-journaux` | comptable | vue › Imprimer |
| Journaux comptables | `m12-comptabilite/journaux-comptables.pdf` | `m12-journaux` | comptable | vue › ligne 2 › Imprimer la sélection |
| Justificatif de paiement — obligation fiscale | `m12-comptabilite/justificatif-de-paiement-obligation-fiscale.pdf` | `m12-echeances` | comptable | vue › Éditer la quittance |
| Lignes du compte 401000 | `m12-comptabilite/lignes-du-compte-401000.pdf` | `m12-cloture` | comptable | onglet « Lettrage des tiers » › ligne 1 › Imprimer la sélection |
| Marge sur consommables par groupe de prestation | `m12-comptabilite/marge-sur-consommables-par-groupe-de-prestation.pdf` | `m12-cout-activite` | comptable | vue › ligne 1 › Imprimer la sélection |
| Nature des charges — proposition corrigeable | `m12-comptabilite/nature-des-charges-proposition-corrigeable.pdf` | `m12-seuil-rentabilite` | comptable | vue › ligne 1 › Imprimer la sélection |
| Périodes comptables — exercice 2026 | `m12-comptabilite/periodes-comptables-exercice-2026.pdf` | `m12-cloture` | comptable | onglet « Périodes de l’exercice » › ligne 1 › Imprimer la sélection |
| Pièce de dépense | `m12-comptabilite/piece-de-depense.pdf` | `m12-depenses` | comptable | vue › Imprimer la pièce |
| Plan comptable SYSCOHADA | `m12-comptabilite/plan-comptable-syscohada.pdf` | `m12-plan-comptable` | comptable | vue › Imprimer le plan comptable |
| Report des immobilisations à l’actif du bilan | `m12-comptabilite/report-des-immobilisations-a-l-actif-du-bilan.pdf` | `m12-immobilisations` | comptable | onglet « Report au bilan » › Imprimer le report |
| Résultat par centre de coûts | `m12-comptabilite/resultat-par-centre-de-couts.pdf` | `m12-analytique` | comptable | vue › ligne 1 › Imprimer la sélection |
| Seuil de rentabilité | `m12-comptabilite/seuil-de-rentabilite.pdf` | `m12-seuil-rentabilite` | comptable | vue › Imprimer l’analyse |
| Tableau des flux de trésorerie | `m12-comptabilite/tableau-des-flux-de-tresorerie.pdf` | `m12-flux-tresorerie` | comptable | vue › Imprimer le tableau des flux |

## M13 — Administration & ambulance

| Document | Fichier | Écran source | Rôle | Geste |
|---|---|---|---|---|
| Bilan du plan de travail annuel | `m13-administration/bilan-du-plan-de-travail-annuel.pdf` | `m13-plan-annuel` | agentadmin | vue › Ouvrir le plan de l’exercice 2026 › Imprimer le bilan |
| Compte rendu de réunion | `m13-administration/compte-rendu-de-reunion.pdf` | `m13-reunions` | agentadmin | vue › Imprimer l’état |
| Fiche d’équipement | `m13-administration/fiche-d-equipement.pdf` | `m13-maintenance` | agentadmin | vue › Imprimer l’état |
| Fiche d’intervention — ambulance | `m13-administration/fiche-d-intervention-ambulance.pdf` | `m13-ambulance` | agentadmin | vue › Imprimer l’état |
| Fiche de courrier | `m13-administration/fiche-de-courrier.pdf` | `m13-courriers` | agentadmin | vue › Imprimer l’état |
| Modèles | `m13-administration/modeles.pdf` | `adm-enquetes` | agentadmin | vue › ligne 1 › Imprimer la sélection |
| Par point de collecte | `m13-administration/par-point-de-collecte.pdf` | `adm-satisfaction` | agentadmin | onglet « Rapport de la Direction » › ligne 1 › Imprimer la sélection |
| Plan de travail annuel (PTA) | `m13-administration/plan-annuel-de-travail.pdf` | `m13-plan-annuel` | agentadmin | vue › Imprimer le plan |
| Rapport de satisfaction des patients | `m13-administration/rapport-de-satisfaction-des-patients.pdf` | `adm-satisfaction` | agentadmin | onglet « Rapport de la Direction » › Imprimer le rapport |
| Registre du courrier | `m13-administration/registre-du-courrier.pdf` | `m13-courriers` | agentadmin | vue › Imprimer le registre |
| Tous les événements | `m13-administration/tous-les-evenements.pdf` | `m13-evenements` | agentadmin | vue › ligne 1 › Imprimer la sélection |

## M14 — Sécurité & utilisateurs

| Document | Fichier | Écran source | Rôle | Geste |
|---|---|---|---|---|
| Fiche de compte utilisateur | `m14-securite/fiche-de-compte-utilisateur.pdf` | `m14-utilisateurs` | admin | vue › Imprimer l’état |
| Fichiers de sauvegarde disponibles | `m14-securite/fichiers-de-sauvegarde-disponibles.pdf` | `m14-sauvegardes` | admin | vue › ligne 1 › Imprimer la sélection |
| Journal d’audit | `m14-securite/journal-d-audit.pdf` | `m14-audit` | admin | vue › Imprimer le journal |
| Matrice des droits d’accès (RBAC) | `m14-securite/matrice-des-droits-d-acces-rbac.pdf` | `m14-roles` | admin | vue › Imprimer la matrice |
| Politique de sécurité des comptes | `m14-securite/politique-de-securite-des-comptes.pdf` | `m14-securite-utilisateurs` | admin | vue › ligne 1 › Imprimer la sélection |
| Sessions | `m14-securite/sessions.pdf` | `m14-sessions` | admin | vue › ligne 1 › Imprimer la sélection |

## MECeF — Facture normalisée

| Document | Fichier | Écran source | Rôle | Geste |
|---|---|---|---|---|
| Avoir sur facture normalisée | `mecef/avoir-sur-facture-normalisee.pdf` | `mecef-avoirs` | da | vue › Imprimer l’avoir |
| Facture de vente — normalisée | `mecef/facture-de-vente-normalisee.pdf` | `mecef-factures` | da | vue › Imprimer la facture normalisée |
| Journal fiscal | `mecef/journal-fiscal.pdf` | `mecef-journal` | da | vue › ligne 1 › Imprimer la sélection |
| Registre des avoirs | `mecef/registre-des-avoirs.pdf` | `mecef-avoirs` | da | vue › ligne 1 › Imprimer la sélection |

## PIL — Pilotage & statistiques

| Document | Fichier | Écran source | Rôle | Geste |
|---|---|---|---|---|
| Compagnies au-delà du seuil d’ancienneté | `pil-pilotage/compagnies-au-dela-du-seuil-d-anciennete.pdf` | `m12-tableau-decisionnel` | direction | vue › ligne 1 › Imprimer la sélection |
| Détail par examen | `pil-pilotage/detail-par-examen.pdf` | `m5-stats-examens` | direction | vue › ligne 1 › Imprimer la sélection |
| Rapport d’activité — Direction | `pil-pilotage/rapport-d-activite-direction.pdf` | `dash-direction` | direction | vue › Éditer le rapport de direction |
| Statistiques des hospitalisations | `pil-pilotage/statistiques-des-hospitalisations.pdf` | `m3-stats-hospitalisations` | direction | vue › Éditer l’état |
| Tableau de bord décisionnel | `pil-pilotage/tableau-de-bord-decisionnel.pdf` | `m12-tableau-decisionnel` | direction | vue › Imprimer la grille |

## RAP — Rapports & états officiels

| Document | Fichier | Écran source | Rôle | Geste |
|---|---|---|---|---|
| Journal des éditions | `rap-etats/journal-des-editions.pdf` | `rapports-historique` | da | vue › ligne 1 › Imprimer la sélection |
| Point mensuel — par client | `rap-etats/point-mensuel-par-client.pdf` | `rapports-direction` | da | vue › Éditer l’état |
| Rapport d’activité | `rap-etats/rapport-d-activite.pdf` | `rapports-generateur` | da | vue › Prévisualiser et imprimer |

## Transverse — gabarit commun des listes filtrées

| Document | Fichier | Écran source | Rôle | Geste |
|---|---|---|---|---|
| Sélection — liste filtrée d’un registre | `transverse/selection-liste-filtree-d-un-registre.pdf` | `m4-dossier-obstetrical` | infirmier | vue › ligne 1 › Imprimer la sélection |
