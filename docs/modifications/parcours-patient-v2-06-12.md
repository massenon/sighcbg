# Parcours patient v2 — 06/12/2026

Demande de la Direction du 06/12/2026 : spécification des 24 écrans « RDV / consultations, hospitalisés et lits, patients et constantes, courriers et ambulances, tarification », puis des 12 écrans « Patients & dossier médical ». Cette note dit ce qui est fait, ce qui est prouvé, et ce qui reste. Rien n'y est inventé : ce qui n'a pas de source est marqué.

## 1. Priorité 1 — listes de praticiens vides sur un poste neuf : FAIT

Cause : sur un poste installé la collection `soignants` est livrée vide ; les listes qui ne lisaient qu'elle n'offraient personne, alors que le médecin et l'infirmier étaient saisis en RH.

| Où | Avant | Après |
|---|---|---|
| `m2/praticiens_commun.dart` (NEUF) | — | Une lecture : soignants habilités ∪ personnel actif (RH), sans doublon (la fiche de soignant l'emporte, par `personnelId` puis par nom). Les capacités « prescrit », « exécute », « médecin » sont LUES de la table des capacités par fonction (`secHabilitationsMetier`, `mobPeutPrescrire`), les fonctions paramédicales de `tbbFonctionsParamedicales`. Aucune fonction écrite dans le fichier. |
| `m2/ag_file.dart` « Praticien attendu » | `soignants` seuls | soignants ∪ RH qui prescrivent |
| `m2/cs_prescriptions.dart` prescripteur, exécutant, salle de soins | `soignants` seuls | soignants ∪ RH ; le NOM accompagne l'identifiant (un agent RH n'a pas de fiche de soignant où le moteur le relirait) |
| `m3/surv_commun.dart` (administrations, transfusion, Glasgow, rapport) | `soignants` seuls | soignants ∪ RH (le moteur de l'administration reçoit la même liste) |
| `m3/bloc_commun.dart` (CRO, check-list), `m3/bloc_pansements.dart` | `soignants` seuls | soignants ∪ RH |
| `m3/bloc_demande_examen.dart` prescripteur | `soignants` seuls | `praticiensPrescripteurs` de `m5/dem_commun.dart` (fonction partagée, non modifiée) |
| `m2/cs_commun.dart`, `m3/hos_commun.dart`, `m2/ag_commun.dart`, `m3/bloc_cro.dart`, `m3/surv_rapport.dart` | `'medecin'`, `['medecin','sage_femme','chirurgien']`, `['infirmier','sage_femme','aide_soignant']` en dur | lecture de `praticiens_commun.dart` |
| Domicile (`m2/ag_registres.dart`) | « Praticien » = médecins | « Intervenant » = médecin, infirmier, sage-femme |

Cliquet `roles_en_dur_global_test.dart` : 11 sites RETIRÉS (5 fichiers), aucun ajouté ; il passe.

Preuve : `apps/poste/test/parcours_praticiens_livraison_test.dart` construit le magasin d'un poste installé (`LivraisonJeu.collectionsLivrees()` + épuration), y crée un médecin, un infirmier, une sage-femme, un aide-soignant et un comptable en RH, et vérifie chaque liste (9 cas).

## 2. Priorité 2 — circuit du patient : FAIT pour l'essentiel

Règles : `packages/domaine/lib/src/consultation/ag_circuit.dart` (NEUF). Écran : `m2/ag_circuit_vue.dart` (NEUF).

- **« Enregistrer l'arrivée »** (détail d'un rendez-vous, agenda et « Rendez-vous & visites ») : le patient entre en file de consultation à l'étape « en attente des constantes », rattaché à son rendez-vous et à son praticien ; le rendez-vous passe en cours. Refus nommés : `RDV_DEJA_HONORE`, `RDV_NON_HONORE`, `DOSSIER_REQUIS`, `ARRIVEE_DEJA_ENREGISTREE`. « Envoyer aux constantes » : le même geste pour une venue déjà en cours (passage sans rendez-vous).
- **Étapes** : en attente des constantes → prêt pour le médecin → en consultation → clôturé. Deux étapes se DÉDUISENT, sans double saisie : un relevé de constantes postérieur à l'arrivée rend le patient prêt ; la consultation terminée du rendez-vous clôt le ticket. Un ticket d'avant le circuit reste hors circuit et se comporte comme avant.
- **Appel** : refusé (`CONSTANTES_ATTENDUES`, avec son geste) tant que les constantes manquent, sauf urgence.
- **Réaffecter à un autre médecin** (file d'attente) : motif obligatoire, l'ancien praticien reste écrit (`reaffectations`). Refus : `MOTIF_REQUIS`, `MEME_PRATICIEN`, `CIRCUIT_CLOS`.
- **Statut de facturation** des rendez-vous (colonne et filtre) : à facturer / envoyé en caisse / facturé MECeF / pris en charge M10 — LU sur les factures, jamais saisi ; « — » tant que la personne n'est pas venue. **« Envoyer en caisse »** ouvre la facture de fin de prise en charge EXISTANTE (`blocFactureFinPriseEnCharge`, prix du référentiel) : aucun second circuit.
- **Écran d'appel** : box par praticien (praticien, ticket en cours, suivants), « Suivant », « Répéter », « Plein écran » (sans la coque ni commande). Le ticket est anonyme (numéro seul) ; le motif n'y figure jamais.
- **Alerte d'anomalie vitale** dans la file du médecin : les constantes hors bornes du relevé pris depuis l'arrivée, par la règle existante `patAnormale` (aucune borne écrite).

Reste (priorité 2) :

1. **Ticket nominatif** : le mode existe (`agLibelleAppel(nominatif: true)`) et l'écran lit le réglage `accueil.appelNominatif`, mais ce réglage N'EST PAS DÉCLARÉ au registre des paramètres (`packages/domaine/lib/src/parametres/definitions.dart`, hors zone, fichier partagé). Tant qu'il ne l'est pas, l'écran reste anonyme. Hunk à poser : une `DefinitionParametre(cle: 'accueil.appelNominatif', type: TypeParametre.booleen, defaut: false, branche: true, …)`.
2. « Constantes saisies » à la main (relevé papier) : la règle existe (`agPatchPret`), pas la commande à l'écran.
3. La clôture explicite du ticket à l'envoi en caisse n'est pas écrite (elle se déduit de la consultation terminée).

## 3. Priorité 3 — manques

FAIT :

- **Tarif du rendez-vous, du passage et du domicile** : il ne se SAISIT plus, il se CHOISIT parmi les types de consultation du référentiel tarifaire (`m2/ag_tarif.dart`, NEUF ; `typesConsultation` / `prixDuType`). Les valeurs proposées d'office (3 000, 10 000, 5 000) sont RETIRÉES. Sans type choisi : « à valider », jamais zéro.
- **Lits** (`hos_etat_lits.dart` au domaine, `m3/hos_etat_lits_vue.dart`, NEUFS) : états « à nettoyer » et « hors service » au plan des lits ; la sortie (ordinaire et contre avis médical) rend le lit À NETTOYER ; « Fin de bionettoyage », « Mettre hors service » (motif obligatoire, refusé sur un lit occupé), « Remettre en service » ; une admission sur un lit non disponible est refusée (`LIT_A_NETTOYER`, `LIT_HORS_SERVICE`).
- **Répertoire des patients** : filtres « Prise en charge » (assurance M9 / personnel M10 / particulier), « Situation » (à jour / débiteur), « Tranche d'âge » (tranches RÉGLÉES de la clinique), « Groupe sanguin » ; pastille « Débiteur » dans la liste (règle existante `assDettePatient`).
- **Allergies** : fonction de contrôle exposée, `patControleAllergie(patient, produit)` et `patLeverAlerteAllergie(…)` (`pat_allergies.dart`, NEUF) — voir §5.
- **Catalogues livrés vides** : types de pièce et ambulances disent comment se remplir.

RESTE (non fait, par écran) : agenda vues jour / semaine / mois, couleur par service ou médecin, planning du jour imprimé ; agenda du médecin (cabinet / hospitalisation / domicile, bloquer une plage, PDF) ; domicile (zone, compte rendu et constantes à domicile, feuille de route, facturation) ; appels (convertir en rendez-vous, déclencher une ambulance, statut) ; consultation (diagnostic CIM-10 avec import d'un fichier de référence — aucune nomenclature n'a été fabriquée —, certificat ou arrêt depuis la consultation) ; tarifs de consultation jour / garde-nuit / férié ; visites aux hospitalisés (observations, constantes, prescriptions vers la pharmacie interne, proposer la sortie) ; sortie (ordonnance de sortie, compte rendu d'hospitalisation PDF) ; contre avis médical (facture des soins réalisés) ; plan des lits (assureur, transfert de lit) ; chambres (maintenance au niveau de la chambre) ; constantes (glycémie, EVA, courbe, alerte au médecin par notification) ; patient externe (soins, statuts, client libre) ; courriers (lien patient, lettre d'orientation PDF) ; ambulances (facturation du transport au prix du référentiel ; le montant reste saisi) ; tarification (service d'imputation, « remboursable assurance » au catalogue) ; frais de déplacement à domicile (toujours saisis : aucune prestation du référentiel ne les porte).

## 4. Les 12 écrans « Patients & dossier médical » — MESURE

| # | Écran | État | Ce qui existe | Ce qui manque |
|---|---|---|---|---|
| 1 | Répertoire | PARTIEL | recherche, filtres sexe, couverture, quartier ; export ; depuis ce lot : prise en charge M9 / M10 / particulier, situation, tranche d'âge, groupe sanguin, pastille Débiteur | filtre période d'inscription ; « Fusionner les doublons » (absent) |
| 2 | Fiche patient | PARTIEL | identité, personne à prévenir, profession, couverture, factures et reliquats, alerte débiteur, impression | photo ; titulaire / ayant droit ; bandeau rouge permanent ; historique filtrable par type d'épisode ; carte patient. `m1/fiche.dart` est hors zone |
| 3 | Patient externe | PARTIEL | demandes d'analyses et d'imagerie, envoi en caisse, bulletin imprimé | rattachement obligatoire si assurance ou crédit ; client libre ; statuts |
| 4 | Antécédents & allergies | PARTIEL | listes d'antécédents et d'allergies, saisie libre, traitement en cours | catégories, sévérité, statut actif / résolu, alerte critique ; l'alerte bloquante à la prescription est EXPOSÉE mais pas branchée (§5) |
| 5 | Éléments médicaux | PARTIEL | référentiels d'allergies et d'antécédents, groupe sanguin | rhésus séparé, électrophorèse, courbes de croissance, suivi CPN, notes d'évolution, courbe |
| 6-7 | Certificats et fiche | PARTIEL | registre, types, médecin signataire, montant et règlement, texte modifiable, correction par nouveau certificat | statut brouillon / validé et « Valider et verrouiller » ; ITT ; statut de paiement en trois valeurs |
| 8 | Constantes | PARTIEL | poids, taille, IMC calculé, tension, pouls, FR, SpO₂, température, anomalies ; alerte dans la file du médecin (ce lot) | périmètres crânien et brachial ; glycémie, EVA |
| 9-10 | Référence et contre-référence | PARTIEL | fiche, centre destinataire, agent référent, moyen de transport, contre-référence liée, indicateurs | statuts émise / transféré ; constantes de départ ; liaison visible dans l'historique de la fiche ; compte rendu externe joint |
| 11 | Documents numérisés | PARTIEL | dépôt, type, rattachement au dossier, prévisualisation | « Supprimer » = archiver : AUCUNE commande d'archivage n'existe à l'écran |
| 12 | Plan de numérisation | PARTIEL | lots de reprise, avancement, état imprimé | statuts scanné / indexé / rejeté par document |

Deux points de la recette à ARBITRER par la Direction (rien n'a été modifié) :

- **IMC** : la règle portée de la maquette arrondit à UNE décimale (75 kg / 175 cm → 24,5), et ses vecteurs le fixent ; la recette demande 24,49. Passer à deux décimales modifie une règle vérifiée par vecteurs.
- **Tension 160/95 → alerte** : aucune borne de tension n'existe au référentiel (`patAnormale` ne porte que température, pouls, fréquence respiratoire, SpO₂). En écrire une serait l'inventer. La température de 39,2 °C, elle, alerte bien.

## 4 bis. Les 6 écrans « Consultations & prescriptions » — MESURE

| # | Écran | État | Ce qui existe | Ce qui manque |
|---|---|---|---|---|
| 1 | Dossiers de consultation | PARTIEL | registre, états (en attente, en consultation, en attente labo / imagerie, clôturés), impression, export | colonnes spécialité et diagnostic CIM-10, statut financier ; filtres médecin, spécialité, diagnostic, couverture M9 / M10 / particulier |
| 2 | Fiche de consultation | PARTIEL | motif, anamnèse, examen, hypothèses, ordonnance, analyses, imagerie, rapport médical imprimé ; note d'allergie médicamenteuse du dossier | bandeau rouge permanent avec les dernières constantes ; diagnostic CIM-10 ; onglets soins infirmiers et certificat / arrêt ; proposer une hospitalisation ; historique des consultations |
| 3 | Pathologies & morbidité | PARTIEL | référentiel (code, chapitre, déclaration obligatoire), tableau de morbidité, cas à déclaration obligatoire, impression, export | import d'un fichier CIM-10 (aucune nomenclature n'a été fabriquée) ; ventilation par tranche d'âge et sexe ; rapport mensuel. Les tranches demandées (< 1 an, 1-4, 5-14, 15-49, ≥ 50) ne sont PAS semées : le réglage existant des tranches (`listes.m5.tranchesAgeStatistiques`) porte d'autres bornes, et un second réglage relève du registre des paramètres (hors zone) |
| 4 | Ordonnances | PARTIEL | prescription par le moteur, facture en caisse, pharmacie informée, impression ; **contrôle d'allergie BLOQUANT posé dans ce lot** (levée par le prescripteur seul, motif écrit sur l'ordonnance, `allergiesLevees`) | statut de délivrance en trois valeurs ; « Transmettre à la pharmacie » (fonction de la pharmacie, hors zone) ; bon M10 ; PDF « Enregistrer sous » |
| 5 | Prescriptions (labo + imagerie) | PARTIEL | registre des prescriptions d'ordonnance et de soins, règlement, archivage | vue transversale labo + imagerie, filtres type / urgence / statut, envoi en caisse ou M10, résultat, bulletin PDF |
| 6 | Salle de soins | PARTIEL | administrations dues, exécutant (soignants habilités ET personnel RH depuis ce lot), blocage tant que la prescription n'est pas réglée, horodatage | statut de paiement en trois valeurs, consommables tracés, fiche de soins imprimée |

Recette demandée : « consultation avec un médecin créé en RH » et « pansement exécuté par un infirmier RH » sont couverts par la priorité 1 (listes et moteur) ; « diagnostic CIM-10 → morbidité » ne l'est pas (CIM-10 absent).

## 5. Hunks hors zone

Posés (deux dépôts) :

- `packages/domaine/lib/sigh_domaine.dart` : deux lignes d'export (`pat_allergies.dart`, `hos_etat_lits.dart`).
- `packages/domaine/test/roles_en_dur_global_test.dart` : cinq tolérances retirées, une ligne de motif.

À poser par leurs propriétaires :

- **Dispensation en pharmacie (hors zone)** — le contrôle est déjà posé à l'ordonnance (`m2/cs_ordonnances.dart`) ; à la dispensation : appeler `patControleAllergie(patient, produit)` ; si elle rend une alerte, REFUSER en affichant `alerte.message`, et n'accepter la ligne qu'après `patLeverAlerteAllergie(alerte, prescripteur:, auteur:, motif:, maintenant:)`, dont le résultat s'écrit sur la ligne et au journal. La correspondance lit `dci`, `classe` / `classeTherapeutique` puis `designation` du produit : le référentiel des produits ne porte aujourd'hui NI DCI NI classe, la correspondance ne se fait donc que par la désignation tant que ces champs ne sont pas importés.
- **Registre des paramètres** : `accueil.appelNominatif` (§2).
- **`m1/fiche.dart`** : bandeau rouge, historique filtrable, lien des références (non écrits).

## 6. Vérifications

| Contrôle | Résultat |
|---|---|
| `dart test` : `ag_circuit_test`, `pat_allergies_test`, `hos_etat_lits_test`, `roles_en_dur_global_test` | 22 tests, tous passent |
| `flutter analyze` : `lib/modules/m1`, `m2`, `m3`, `m13/adm_vues.dart`, `cfg/cfa_pieces.dart` et les tests du lot | 74 remarques, toutes `deprecated_member_use` préexistantes ; aucune erreur, aucun avertissement |
| `node tools/baguidi/controle-identite.mjs` | 0 |
| `inventaire-en-dur.mjs --cliquet` | 4 écarts, tous dans des fichiers d'autres chantiers (`rh/assurance_personnel.dart`, `rh/rh_v2_regles.dart`, `m10/rhe_hybrides.dart`) ; aucun dans ce lot |
| Tests widget du lot : `parcours_praticiens_livraison_test`, `parcours_circuit_test`, `parcours_lits_test` ; relance de `m2_accueil_test`, `m3_plan_lits_test`, `m3_admissions_test`, `m3_bloc_test` | 117 tests, tous passent |
| Relance de `m2_consultation_test`, `m1_test`, `m13_test`, `cfg_pieces_test`, `m3_administrations_test`, `m3_rapport_test`, `m3_glasgow_test`, `m3_transfusion_test`, `m3_chambres_test` | tous passent (135 avec les écrans de la parité déjà parcourus) |
| `parite_ecrans_test` | ÉCHEC hors de ce lot : « m9-relances est déclaré porté mais il manque : registre des relances » (écran des assurances, autre chantier). Le test s'arrête à ce premier écart : les écrans qu'il aurait vérifiés ensuite ne le sont pas |

Un seul test existant a été adapté : `m2_accueil_test`, écran d'appel (le numéro appelé se lit désormais aussi dans le box de la consultation : `findsWidgets` au lieu de `findsOneWidget`).

Le contrôle d'allergie de l'ordonnance est analysé et couvert au domaine (`pat_allergies_test`) ; son parcours à l'écran (modale de levée) n'a PAS de test widget.

Non vérifié : aucune suite complète n'a été lancée ; le mobile ne suit pas le circuit ; la synchronisation des nouveaux champs (`etape`, `rdvId`, `etat` du lit) passe par les collections existantes et n'a pas été rejouée au banc.

## 7. Deuxième passe (agent « parcours 2 », 06/12/2026) — ce qui restait

Rien n'y est inventé : aucune borne, aucun prix, aucune nomenclature. Ce qui n'a pas de source est semé vide ou « à valider » et l'écran le dit.

### 7.1 Fiche patient (`m1/fiche.dart`) — FAIT pour l'essentiel

- **Bandeau rouge permanent** en tête de la fiche, quel que soit l'onglet : allergies, groupe sanguin et rhésus, maladies chroniques (`patBandeau`, domaine `pat_synthese.dart`). Un dossier sans rien à signaler le DIT ; une catégorie refusée au profil affiche la mention réservée. Il remplace l'ancienne note jaune « Allergie(s) déclarée(s) » (seul test adapté : `m1_test`, une ligne).
- **Identité & contacts** (rubrique « Administratif », libellé gardé : le test de parité lit le menu de la maquette) : profession, téléphone de la personne à prévenir, photographie. La photo est un document numérisé du nouveau type « Photo du patient » (`patTypeDocumentPhoto`, catégorie `identite_detaillee`) : même dépôt, même empreinte, même archivage ; l'avatar l'affiche (`m1/fiche_photo.dart`, NEUF), sinon les initiales. Champs ajoutés au formulaire du dossier : `profession`, `telephonePersonneAPrevenir`, `maladiesChroniques` (texte séparé par « ; »).
- **Couverture** (rubrique « Assurance ») : qualité titulaire / ayant droit (adhérent, lien de parenté) de la couverture en cours ; prise en charge du PERSONNEL (M10) lue en lecture seule (agent titulaire ou ayant droit, nombre de bons). Factures et reliquats : rubrique « Financier » existante.
- **Synthèse médicale** (NEUVE) : dernières constantes, dernier diagnostic (code CIM-10 compris), hospitalisation en cours, traitement, antécédents, maladies chroniques.
- **Historique filtrable** (NEUF) : consultations, hospitalisations, laboratoire, imagerie, certificats, références et contre-références en une chronologie (`patHistorique`), filtres par type ; un type hors périmètre du profil n'est ni listé ni proposé, et c'est annoncé. **Référence ↔ contre-référence** liées dans les deux sens par le numéro de la fiche de référence.
- **Imprimer la carte patient** (NEUF, `imprimerCartePatient`) et **le dossier complet** (existant), depuis la fiche. Limite : la carte est une pièce A4 à découper, sans QR.

### 7.2 Consultations — PARTIEL

FAIT :
- **Diagnostic CIM-10** : le référentiel des pathologies (code, libellé, chapitre, déclaration obligatoire) s'IMPORTE depuis un fichier CSV ou Excel (« Pathologies & morbidité » > Référentiel > « Importer un référentiel ») ; règle `csLireReferentielPathologies` (domaine `cs_morbidite.dart`) : en-têtes « code » et « libellé » obligatoires, doublons, codes déjà présents et lignes incomplètes REFUSÉS ET NOMMÉS ; chaque ligne naît « à valider » (arrêtée par le Directeur Médical, circuit de validation existant). En attendant, la fiche de consultation accepte un **code et un libellé saisis** (`diagnosticCode`, `diagnosticLibelle`) : le moteur (`csEnregistrerFiche`) les retient comme pathologie « hors référentiel » ; les vecteurs de la maquette sont inchangés.
- **Morbidité ventilée** : onglet « Par âge et sexe — rapport mensuel » : par pathologie, tranche d'âge (âge à la date de la consultation) et sexe ; colonne « âge inconnu » ; déclaration obligatoire signalée ; **rapport mensuel** imprimé. Tranches : réglage daté `consultation.tranchesAgeMorbidite` (« 1; 5; 15; 50 » = < 1 an, 1-4, 5-14, 15-49, ≥ 50 ans, valeur demandée, À VALIDER).
- **Fiche de consultation** : bandeau d'allergie permanent (avec les constantes hors bornes du dernier relevé) ; carte « Suites et historique » : certificat / arrêt (renvoi au registre `m1-pieces`), proposer une hospitalisation (renvoi à `m3-admissions` ; l'orientation « hospitalisation » notifie déjà l'admission), compte rendu PDF (`imprimerRapportMedicalConsultation` existant), historique des consultations du patient.
- **Tarif de la consultation** : il se CHOISIT au référentiel des types de consultation (jour, garde-nuit, férié tels que « Tarifs de consultation » les porte, `champTarifAg`) ; le 3 000 proposé d'office est RETIRÉ de l'écran. Sans type choisi, la fiche transmet 0 (pas facturée) : le moteur, figé par les vecteurs de la maquette, mettrait 3 000 à un tarif vide (`cs_moteur.dart`, `'tarif': v['tarif'] ?? 3000`) — **à trancher par la Direction** si ce défaut doit disparaître du moteur (il faut alors réécrire le vecteur « sans prescription, contrôle sans date »).

RESTE : colonnes et filtres des dossiers de consultation (couverture, « en attente de résultats ») ; ordonnances (statut de délivrance en trois valeurs, « Transmettre à la pharmacie » — fonction de la pharmacie, hors zone —, bon M10, PDF « Enregistrer sous ») ; prescriptions labo + imagerie (statuts, résultat, bulletin PDF) ; salle de soins (statut de paiement, consommables, fiche imprimée) ; onglet « soins » de la fiche de consultation ; pré-sélection du patient au certificat depuis la fiche.

### 7.3 Accueil — PARTIEL

FAIT : `accueil.appelNominatif` **DÉCLARÉ** au registre des paramètres (booléen, défaut NON = anonyme, à décider par la Direction) : l'écran d'appel, qui le lisait déjà, affiche le nom quand il est réglé à Oui.
RESTE : clôture explicite du ticket ; agenda jour / semaine / mois, couleurs, filtres, planning imprimé ; agenda du médecin ; domicile ; appels.

### 7.4 Hospitalisation — NON FAIT

Visites aux hospitalisés (observations, constantes, prescriptions vers la pharmacie interne, proposer la sortie), ordonnance de sortie et compte rendu d'hospitalisation PDF, transfert de lit, maintenance de chambre, facture des soins réalisés à la sortie contre avis médical.

### 7.5 Constantes — FAIT pour l'essentiel

- Champs : glycémie (g/L), douleur EVA (échelle 0 à 10), périmètres crânien et brachial ; colonnes glycémie et EVA ; détail complet.
- **Bornes** : la règle existante (`patAnormale`) garde température, pouls, FR, SpO₂. Pour la tension, la glycémie, l'EVA et les périmètres, AUCUNE borne n'avait de source : nouveau réglage daté `constantes.bornesVitales`, **semé VIDE, « à valider par le médecin chef »** (format `tas=90-140; tad=60-90; glycemie=…`) ; règle `patAnomaliesReleve` (domaine `pat_bornes_vitales.dart`). Tant qu'il est vide, l'écran le DIT (note « Bornes … NON RÉGLÉES ») et la tension 160/95 ne lève aucune alerte (recette : elle alertera dès que le médecin chef aura réglé la borne).
- Filtre « Contrôle » (hors bornes / normales) ; **courbe** (température, pouls, SpO₂) par patient ; **« Alerter le médecin »** : une notification à la cloche des rôles qui détiennent le geste `alertes_prescripteur` (matrice, aucun nom de rôle écrit). L'alerte vitale de la file du médecin lit aussi les bornes réglées.

### 7.6 Le reste — PARTIEL

FAIT : catalogue de tarification (`cfg/cfg_catalogue.dart`) : colonnes « Service d'imputation » (secteur de la ligne du moteur des prix) et « Remboursable assurance » (lue de la prise en charge), LUES, jamais saisies. Certificats : une pièce délivrée est déjà figée (« Modifier » absent, correction par nouveau certificat) : délivrer = valider = verrouiller.
RESTE : patient externe (soins, statuts, client libre) ; statuts paiement / signature des certificats et leur PDF ; « Supprimer » = archiver aux documents numérisés (le registre propose déjà « Archiver » par `RegistreM1`, à vérifier en recette) ; plan de numérisation (statuts par document) ; fusion des doublons ; tarifs jour / garde-nuit / férié à semer au référentiel (aucun prix inventé : les types existent si la clinique les saisit). Courriers et ambulances : retirés de cette mission (agent « Administration », 06/12/2026).

### 7.7 Non tranché (laissé en l'état)

- **Arrondi de l'IMC** : la règle arrondit à une décimale (24,5), la recette attend 24,49 — question posée à la Direction ; rien n'a été modifié.
- Défaut de 3 000 du moteur de la consultation (§7.2).

### 7.8 Vérifications de cette passe (sous verrou, fichiers ciblés)

| Contrôle | Résultat |
|---|---|
| `dart test` : `pat_synthese_test` (NEUF), `pat_bornes_morbidite_test` (NEUF), `consultation_test`, `parametres_test`, `doc_regles_test`, `documents_titre_autres_test`, `pat_allergies_test`, `roles_en_dur_global_test` | 183 tests, tous passent |
| `flutter analyze` des fichiers touchés (m1 fiche, photo, impression, patients, relevés ; m2 cs_fiche, cs_pathologies, ag_circuit_vue ; cfg_catalogue ; tests) | aucune erreur, aucun avertissement ; seules des remarques `deprecated_member_use` préexistantes |
| `flutter test` : `parcours2_dossier_test` (NEUF, 4 cas) | 4 passent |
| `flutter test` : `m1_test`, `m2_consultation_test`, `parcours_circuit_test`, `capture_catalogue_test` | passent (une première passe a fait échouer la parité de `m2-consultation-fiche` sur deux libellés : ils ont été rendus à l'identique de la maquette) |
| `node tools/baguidi/inventaire-en-dur.mjs --cliquet --famille=A,B,C,D,E,G,H` | conforme (A = 0, B = 0, C = 8, D = 23, E = 0, G = 0, H = 2) ; aucun écart dans ce lot |
| `node tools/baguidi/controle-identite.mjs` (CBG) | 0 |

Non vérifié : aucune suite complète ; `parite_ecrans_test` non relancé ; le mobile ne lit ni le bandeau ni les nouveaux champs ; la synchronisation des nouveaux champs (`maladiesChroniques`, `profession`, `glycemie`, `eva`, `diagnosticCode`…) passe par les collections existantes et n'a pas été rejouée au banc ; l'affichage réel de la photo (lecture du fichier chez la mère) n'a pas de test widget.

Hunks hors zone posés (deux dépôts) : `packages/domaine/lib/sigh_domaine.dart` (trois lignes d'export) ; `packages/domaine/lib/src/documents/doc_regles.dart` (une entrée « Photo du patient » → `identite_detaillee`).

## 8. Troisième passe (agent « parcours 3 », 06/12/2026) — ce qui restait du §7

Rien n'y est inventé : aucun prix, aucune borne. Tout statut affiché est LU (factures, demandes, comptes rendus, lignes servies), jamais saisi en double. Mêmes hunks dans les deux dépôts.

### 8.1 Consultations & prescriptions — FAIT pour l'essentiel

- **N° d'Ordre** sous la signature du prescripteur (ordonnance, bulletin d'analyses : `mentionSignatureOrdre`, `m2/cs_commun.dart` ; certificats : `m1/pieces.dart`), lu par `numeroOrdreDe` sur la fiche de SOIGNANT ; aucun numéro supposé. **Bogue corrigé** : `pat_certificat_variables.dart` prenait le `numeroOrdre` de la fiche d'AGENT (numéro au registre du personnel) pour `{{medecin_numero_ordre}}` ; il prend désormais le paramètre `numeroOrdre` (lu par `numeroOrdreDe`).
- **Dossiers de consultation** : colonnes « Diagnostic » et « Statut financier » ; filtres « Couverture » (M9 / M10 / particulier), « Statut financier », « Résultats » (en attente / disponibles). Règles : `cs_suivi.dart` (NEUF, domaine) — `csStatutFinancierDossier`, `csCouverturePatient`, `csResultatsEnAttente`.
- **Ordonnances** : statut de délivrance « Non délivrée / Partiellement délivrée / Délivrée » LU des lignes servies (`etatDispensation`, règle de la dispensation) ; **« Transmettre à la pharmacie »** : avise les éditeurs de `m6-dispensation` (notification) et écrit qui/quand sur l'ordonnance — la délivrance reste le geste de la pharmacie (refus nommés : `ORDONNANCE_DELIVREE`, `ORDONNANCE_SANS_MEDICAMENT`) ; **PDF « Enregistrer sous »** (`telechargerPdf`) ; **« Bon M10 (personnel) »** : renvoi vers `m10-assurance-bons` quand le patient est agent ou ayant droit (le bon s'émet à l'écran M10, aucune émission dupliquée).
- **Prescriptions labo + imagerie** : onglet « Analyses & imagerie » (`m2/cs_examens_prescrits.dart`, NEUF), une ligne par demande ; statuts prescrit / facturé (MECeF ou M10) / en cours / résultat validé (`csExamensPrescrits`) ; filtres type, statut, urgence ; résultat consultable (pièce du laboratoire, compte rendu d'imagerie) ; bulletin d'analyses et compte rendu en PDF.
- **Salle de soins** : colonne « Paiement » (non réglée / partiellement réglée / réglée / M10, `csStatutPaiementSoin`) ; consommables TRACÉS à l'administration (texte ; la sortie de stock reste à la pharmacie) ; tableau « Soins exécutés » (heure posée par le moteur, exécutant soignant ou RH) ; **fiche de soins** imprimée (ligne et sélection).
- **Fiche de consultation** : carte « Soins infirmiers » (prescriptions de soins du patient, paiement, administrations exécutées ; « Prescrire des soins »).

### 8.2 Hospitalisation — FAIT pour l'essentiel

- **Visites aux hospitalisés** : constantes au lit (TA, pouls, T°, SpO₂ → registre des constantes, origine « visite ») ; **« Proposer la sortie »** (notification aux éditeurs de `m3-sorties`) ; **« Prescrire à la pharmacie interne »** : une DOTATION au nom du séjour contrôlée par `stkControlerDotation` (règle de la pharmacie), « en attente » jusqu'à ce que la pharmacie la serve ; **« Ordonnance »** (saisie d'ordonnance existante, retour à l'écran).
- **Sortie** : « Ordonnance de sortie » (même saisie) ; **« Compte rendu (PDF) »** d'hospitalisation (séjour, diagnostic masqué sans le droit, visites et constantes, soins administrés, état et consignes).
- **Transfert de lit** (plan des lits, lit occupé) : lits libres ET disponibles seuls proposés ; `hosPatchTransfertLit` (refus `SEJOUR_CLOS`, `MEME_LIT`, `LIT_OCCUPE`, `LIT_A_NETTOYER`, `LIT_HORS_SERVICE`, `MOTIF_REQUIS`) ; historique `transferts` ajouté ; lit quitté à nettoyer ; annulable ; journalisé.
- **Maintenance de chambre** (Chambres & lits) : tous les lits hors service d'un geste (refus `CHAMBRE_OCCUPEE`, `MOTIF_REQUIS`), fin de maintenance (lits à nettoyer) — `hosPatchsChambreHorsService`, `hosPatchsChambreRemiseEnService`.
- **Contre avis médical** : « Facturer les soins réalisés » = le circuit EXISTANT de la facture de sortie (`FactureSortiePoste`), refus nommés, jamais en double.

### 8.3 Accueil — FAIT pour l'essentiel

- **Clôture du ticket** (« Clôturer le ticket », détail du rendez-vous et file de consultation) : `agPatchCloture`, annulable.
- **Agenda** : vues Jour / Semaine (lundi → dimanche) / Mois (`agPeriodeVue`) ; filtres praticien et service (service lu au personnel) ; couleur par praticien ou par service (jetons du thème, `agIndiceCouleur`) ; **planning du jour** imprimé.
- **Agenda du médecin** : colonne et filtre « Lieu » (cabinet / hospitalisation / domicile, `agLieuIntervention`) ; **« Bloquer une plage »** (`agBloquerPlage` : refus `PLAGE_INVERSEE`, `PLAGE_CHEVAUCHE`, `MOTIF_REQUIS`…), rendez-vous dans une plage bloquée SIGNALÉ ; débloquer = archiver ; **« Agenda (PDF) »**.
- **Domicile** : zone ; frais de déplacement CHOISIS au référentiel (lignes de la grille dont le libellé porte « déplacement » ; aucune : le champ le dit, aucun montant saisi) ; **compte rendu + constantes à domicile** (constantes au registre, origine « domicile ») ; **feuille de route du jour** (par intervenant, zone puis heure) ; « Facturer en caisse » renvoie au circuit de caisse.
- **Registre des appels** : statut (à traiter / traité / converti, `agStatutAppel`) en colonne et filtre ; **« Convertir en rendez-vous »** (`agNouveauRendezVous`, l'appel garde `rdvId`, refus `APPEL_DEJA_CONVERTI`, commande absente ensuite) ; **« Déclencher une ambulance »** = lien vers `m13-ambulance` (absent si l'écran est fermé au profil).
- `EcranCrudAg` reçoit `actionsSupp` (gestes propres à l'écran, ligne et tiroir).

### 8.4 Le reste — PARTIEL

FAIT :
- **Patient externe** : colonne « Statut » enregistré / facturé / résultat remis (`patStatutExterne`) ; **« Remettre le résultat au patient »** (refus `RESULTAT_NON_VALIDE`, `RESULTAT_DEJA_REMIS`) ; **bon d'examen** imprimé ; **client libre** : renvoi vers « Nouvelle facture » de la caisse, qui porte déjà le client libre (comptant intégral).
- **Certificats** : colonne « Signature » (sans signataire / à signer / signée, `patStatutSignature`) ; « Constater la signature » (qui, quand ; aucun champ figé touché, la garde `patGardePiece` passe) ; **PDF « Enregistrer sous »**. Le statut de paiement en trois valeurs existait (« Règlement »).
- **Documents numérisés** : « Retirer du dossier » est déjà l'ARCHIVAGE motivé et restaurable (RG-14) ; le libellé n'a pas été changé (le test `m1_test` le lit).
- **Plan de numérisation** : tableau « Indexation des documents scannés » — statut scanné / indexé / rejeté par document (`patStatutNumerisation`), **indexation sur un dossier du répertoire** (`patIndexerDocument`), rejet motivé (`patRejeterDocument`) ; les lots et l'avancement existaient.
- **Répertoire — fusion des doublons** : « Fusionner un doublon dans ce dossier », réservé à l'administrateur (même geste que la suppression définitive), doublons probables en tête (`patDoublonsProbables`), `patFusionnerDoublons` : le dossier absorbé est ARCHIVÉ avec renvoi (`fusionneDans`, motif, auteur, instant), le dossier gardé garde son code (RG-01) et la trace ; journalisé.
- **Tarifs jour / garde-nuit / férié** : « Ajouter « Consultation de jour / de garde (nuit) / jour férié » » à « Tarifs de consultation » pour chaque période ABSENTE ; la prestation naît par la modale de prix existante, le prix saisi par qui décide (aucun proposé).

RESTE : soins infirmiers d'un patient externe (circuit à préciser) ; ré-attribution des pièces d'un dossier absorbé vers le dossier gardé (les pièces restent au nom de l'absorbé, lisibles par le renvoi) ; facturation du transfert de lit au prorata des catégories de chambre (la facture de sortie compte le séjour au type de chambre ÉCRIT sur l'admission, donc celui d'arrivée) ; pré-sélection du patient au certificat et à l'ordonnance depuis une autre fiche.

### 8.5 Non tranché (laissé en l'état)

- Arrondi de l'IMC (une décimale, recette 24,49).
- Défaut de 3 000 du moteur de la consultation quand le tarif est vide (`cs_moteur.dart`, vecteur de la maquette).

### 8.6 Hunks hors zone (à poser par leurs propriétaires)

- **Magasin / synchronisation** : déclarer la collection `plagesBloquees` (module M2) dans `apps/poste/lib/donnees/magasin.dart` (table des modules, à côté de `'dotations': 'M6'`) et au protocole de synchronisation ; elle est créée à l'usage en attendant.
- Aucun fichier d'un autre chantier (`m2/cr_*`, `img_*`, `m5/*`, `m6/*`, `stock/*`, `m10/*`, `m13/*`, `ged/*`, `rap/*`) n'a été modifié : ils sont LUS (`imprimerResultat`, `colCR`/`imprimerCR`/`telechargerCR`, `praticiensPrescripteurs`, `optionsServices`, `stkControlerDotation`, `etatDispensation`).

### 8.7 Vérifications de cette passe (sous verrou, fichiers ciblés)

| Contrôle | Résultat |
|---|---|
| `dart test` : `cs_suivi_test` (NEUF), `ag_suivi_test` (NEUF), `pat_fusion_signature_test` (NEUF), `hos_etat_lits_test` (+2 cas), `pat_certificat_variables_test` (+1 cas), `consultation_test`, `roles_en_dur_global_test`, `ag_circuit_test` | 126 tests, tous passent |
| `flutter analyze` : `lib/modules/m1`, `lib/modules/m3`, les fichiers m2 touchés, `test/parcours3_test.dart` | 53 remarques, toutes `deprecated_member_use` ; aucune erreur, aucun avertissement |
| `flutter test` : `parcours3_test` (NEUF, 5 cas) + `m1_test` | 48 tests, tous passent |
| `flutter test` (relance) : `m2_accueil_test`, `m2_consultation_test`, `m2_tarifs_consultation_test`, `m3_bloc_test`, `m3_chambres_test`, `m3_plan_lits_test`, `m3_visites_test`, `parcours2_dossier_test`, `parcours_circuit_test`, `parcours_lits_test` (+ `m1_test`) | 181 passent, 1 échec dans `m1_test` (libellé « Retirer du dossier » changé) : libellé RENDU, `m1_test` repasse (48/48 ci-dessus) |
| `parite_ecrans_test` | ÉCHEC hors de ce lot : « m6-inventaire-feuille est déclaré porté mais il manque : articles inventoriés, écarts… » (pharmacie). Au rapport, `m2-dossiers-consultation` perd le KPI « Venues du jour » : il était déjà retiré dans l'arbre de travail AVANT cette passe (écart avec HEAD, non écrit par cette passe) — à rétablir ou à déclarer écart voulu par son auteur |
| `inventaire-en-dur.mjs --cliquet --famille=A,B,C,D,E,G,H` | conforme (A = 0, B = 0, C = 8, D = 23, E = 0, G = 0, H = 2) |
| `controle-identite.mjs` (CBG) | 0 |

Non vérifié : aucune suite complète ; synchronisation des nouveaux champs (`transmisPharmacieLe`, `transferts`, `statutAppel`, `rdvId`, `signeeLe`, `remisLe`, `fusionneDans`, `statutNumerisation`, `consommables`…) et de la collection `plagesBloquees` non rejouée au banc ; mobile non suivi ; les écrans de la passe n'ont pas tous un test widget (transfert de lit, maintenance de chambre, sorties, visites, fusion, indexation, certificats, externe, tarifs : couverts au domaine seulement).
