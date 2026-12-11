# Analyse de la rubrique Spécialités (08/12/2026)

Source analysée : **Spécification Spécialités, Direction, 08/12/2026** (texte remis en séance : 1 référentiel + 14 postes cliniques, règles transversales, cas, recette). Elle est mesurée contre l'existant du dépôt (écrans `apps/poste/lib/modules/m2/sp_*.dart`, règles `packages/domaine/lib/src/specialites/`, manifeste, droits, tests) et contre les décisions datées de `docs/prd/DECISIONS-2026-11-21.md`, qui l'emportent en cas de conflit.

Statuts employés : **DOCUMENTÉ** (porté par la spécification du 08/12/2026), **ARBITRÉ** (une décision datée antérieure le tranche, citée), **PROPOSÉ** (ajout de l'équipe, à valider par la personne nommée). État de l'existant : **existant**, **partiel**, **absent** ; « fait le 08/12 » = corrigé dans ce lot.

## 1. Mesure de l'existant (avant le lot)

- Une spécialité est une FICHE de la collection `specialites` (14 fiches semées, `spec_donnees.dart`), pas un module. Chaque fiche engendre quatre écrans génériques `spec-<code>`, `-consultation`, `-agenda`, `-stats` (`sp_ecrans.dart`) ; ils ne figurent pas au manifeste engendré (`manifeste.json` ne porte que `m2-specialites` et les trois écrans de médecine du travail) : ils naissent de la donnée, leurs droits sont ceux des écrans modèles (`specModelesDroits`). **Aucune modification du manifeste ni de `rbac.json` n'est nécessaire pour ce lot.**
- Gynécologie, chirurgie et imagerie RENVOIENT vers leurs écrans existants (Maternité M4, bloc M3, imagerie M2) : contenu arrêté par la Direction le 09/11/2026 (en-tête de `spec_donnees.dart`).
- Lot du 07/12/2026 (`docs/modifications/specialites-mdt-v2-07-12.md`) : outils déclarés par la fiche (IPSS, DAS28, réfraction, posologie, séances, vaccination, suivi métabolique, ECG, bilan du travail), praticiens lus de la liste partagée par identifiant, filtres période / praticien / statut, constantes de l'accueil au détail, bloc « Prescrire », facture groupée à l'entreprise.

## 2. Règles transversales

| Exigence | Statut | Avant | Après le lot |
|---|---|---|---|
| Praticiens lus au personnel RH, sans doublon | DOCUMENTÉ ; ARBITRÉ (Direction, 06/12/2026 et 07/12/2026) | existant (`praticiens()`) | inchangé |
| … sans agent sorti | DOCUMENTÉ ; ARBITRÉ (Direction, 07/12/2026) | **partiel** : `praticiens()` écartait les sortis, mais les agents ajoutés par la fiche (fonctions admises, rattachés), la liste du référent et la relecture d'un choix lisaient tout le personnel actif | **fait** : lecture partagée `agentSortiPraticien` / `agentsEnPoste` (`praticiens_commun.dart`) appliquée à `praticiensDe`, `praticienChoisi` et aux listes du référentiel |
| Zéro nom de clinique ou d'exemple codé en dur | DOCUMENTÉ | existant (provenance neutre du 07/12) | aucun nom ajouté ; contrôle d'identité à 0 |
| Liaison Ordonnances / Labo / Imagerie / Soins | DOCUMENTÉ | existant (bloc « Prescrire ») | **fait** : devient un composant partagé `prescrireSpec` (`sp_socle.dart`), aussi au poste de médecine du travail |
| Caisse M8 / MECeF avec le centre de coût de la spécialité | DOCUMENTÉ | **partiel** : la consultation passait par la caisse, sans centre de coût ni groupe de taxe de la prestation | **fait** : la ligne et la pièce portent le centre de coût de la fiche (`sectionAnalytique`, à défaut celui de la prestation) ; la ligne porte le groupe de taxe de la prestation tarifée (`groupeTaxePrestation`, une source) |
| Assurances M9 / M10 | DOCUMENTÉ | existant : répartition par le moteur unique d'émission (RG-09) | inchangé ; accord préalable des séances ajouté (§ 4) |
| Pas de double facturation avec le bloc | DOCUMENTÉ ; ARBITRÉ (Direction, 07/12/2026 : forfait opératoire au panier du séjour, `bloc_dossier.dart`) | existant de fait : la fiche Chirurgie ne facture que la consultation ; le forfait est facturé au bloc seul | inchangé ; « Programmer au bloc » renvoie au bloc, aucun forfait n'est facturé depuis le poste |
| PDF à l'en-tête de la clinique connectée, « Enregistrer sous » dans Téléchargements | DOCUMENTÉ ; ARBITRÉ (Direction, 06/12/2026) | existant (`PieceA4`, `afficherApercu`) | toutes les nouvelles pièces passent par la même voie |
| Compte rendu verrouillé après validation | DOCUMENTÉ | **absent** pour les consultations de spécialité (le CRO du bloc l'avait) | **fait** : « Valider le compte rendu » ; validé = verrouillé, lu par la règle commune `hosDocumentVerrouille` (mêmes champs que le CRO) ; refus nommé `CR_VERROUILLE` ; « Modifier le compte rendu » absent après validation ; la pièce dit « validé » ou « PROVISOIRE » |
| Alerte allergies et antécédents (alerte clinique existante de la fiche patient, pas un nouveau bandeau) | DOCUMENTÉ | **absent** du poste de spécialité | **fait** : `alerteCliniqueSpec` lit `patBandeau` (la lecture du bandeau de la fiche patient) sous les droits des données sensibles |
| Isolation stricte entre les deux installations | DOCUMENTÉ | existant (cloisonnement, RG-13) | inchangé ; aucun nom de l'autre installation |
| Pas d'Espace patient ni de consultation de résultats par le patient | ARBITRÉ (Direction, 07/12/2026) | conforme | rien d'ajouté |

## 3. Écran 1 — Spécialités (référentiel et pilotage)

| Exigence | Statut | Avant | Après |
|---|---|---|---|
| Code, Libellé | DOCUMENTÉ | existant | — |
| Chef de service / référent RH | DOCUMENTÉ | existant (07/12) | liste sans agent sorti |
| Tarif de consultation associé | DOCUMENTÉ | existant (lu, « à valider » sans prix) | — |
| Centre de coût analytique | DOCUMENTÉ | existant (section analytique) | désormais porté à la caisse |
| Groupe de taxe DGI [A]/[B]/[E] | DOCUMENTÉ ; ARBITRÉ (Configuration v2, 07/12/2026 : le groupe de taxe est porté par la PRESTATION tarifée, une seule source, réglé par le comptable) | absent | **fait** : colonne lue sur la prestation de consultation ; réglage par la modale commune du groupe de taxe. Les lettres ne sont pas écrites en dur : elles viennent du référentiel e-MCF en vigueur. **Écart conservé** : la spécification place le groupe sur la spécialité, la décision du 07/12 sur la prestation ; la décision datée l'emporte |
| Statut Actif / Inactif | DOCUMENTÉ | partiel (archivage seul, fiches archivées invisibles) | **fait** : Inactive = archivée (RG-14), visible au référentiel avec « Réactiver » |
| 4 cartes KPI + ligne de synthèse d'activité comparée | DOCUMENTÉ ; ARBITRÉ (07/12/2026 : quatre cartes au plus) | partiel (4 cartes de comptage, pas de comparaison) | **fait** : Spécialités actives, Consultations du mois (écart avec la période précédente de même longueur), Facturé du mois, Tarif-taxe-centre à régler ; ligne de synthèse texte (`specSyntheseComparee`, vecteurs) |
| Filtres Période, Spécialité, Praticien référent, Statut | DOCUMENTÉ | partiel (référent, tarif ; spécialité par la recherche) | **fait** : Période (activité sur la période) et Statut ajoutés |
| Actions : Nouvelle spécialité, Affecter praticiens RH, Configurer tarif et centre de coût, Exporter synthèse Excel/PDF | DOCUMENTÉ | partiel (création, modification, export du tableau) | **fait** : « Affecter les praticiens », « Tarif, groupe de taxe et centre de coût » (absents sans le droit d'écrire), « Synthèse (PDF) » ; l'Excel est l'export du tableau |

Limite : les cartes comparent le mois en cours (au jour) à la période précédente de même longueur ; le filtre « Période » du tableau ne change pas les cartes.

## 4. Socle commun des 14 postes

| Exigence | Statut | Avant | Après |
|---|---|---|---|
| Alerte Allergies et Antécédents | DOCUMENTÉ | absent | **fait** (`sp_socle.dart`) |
| Rappel des constantes | DOCUMENTÉ | existant (07/12) | intégré au socle |
| Onglets Ordonnance, Laboratoire, Imagerie, Soins | DOCUMENTÉ | existant (renvois aux écrans de prescription) | intégré au socle ; ce sont des renvois aux écrans existants, pas des onglets embarqués |
| Compte rendu PDF verrouillé après validation | DOCUMENTÉ | absent | **fait** |
| Un composant partagé | DOCUMENTÉ (consigne de la Direction pour ce lot) | — | `socleCliniqueSpec`, utilisé par la consultation générique (toutes les fiches) et par la visite de médecine du travail |

## 5. Postes 2 à 15

Légende des colonnes « Avant / Après » : E existant, P partiel, A absent, F fait le 08/12.

| Poste | Champs cliniques | Filtres | Actions | Écarts restants |
|---|---|---|---|---|
| 2 Médecine du travail | E (biométrie, audiogramme, spirométrie, aptitude) | P → F : Période ajoutée ; Entreprise, Type de visite, Médecin, Aptitude existants ; salarié par la recherche | E : Saisir visite, fiche d'aptitude SANS diagnostic (vérifié : la pièce ne porte que l'avis), Facturer l'entreprise (factures à un tiers, M8) ; F : socle et validation du compte rendu | « Exposition aux risques » : un seul risque principal (choix) ; filtre « Médecin du travail » lu des visites (noms), non du personnel |
| 3 Santé publique | E (vaccin, lot, rappel, dépistage) | E période, praticien, statut ; A : programme, tranche d'âge Ministère, statut de rappel | E certificat de vaccination ; A rapport sanitaire, déclarations CIM-10 | Tranches d'âge du Ministère et programme : sans source dans le dépôt (à fournir) |
| 4 Gynécologie | P → F : outil « grossesse » (CPN numéro, hauteur utérine, BCF ; terme calculé ; date prévue = DDR + durée de référence réglée à la fiche, vide par défaut, **à valider par le médecin**) | E | A certificat de grossesse, prescription d'échographie obstétricale (par l'onglet Imagerie) | **Écart conservé** : la fiche (Direction, 09/11/2026) renvoie le suivi de grossesse à la Maternité M4 ; la spécification le demande au poste. Les deux coexistent ; à trancher |
| 5 Chirurgie | P → F : outil « asa » (classe ASA de l'échelle du bloc, urgence, consentement, intervention, étape) | E ; A chirurgien RH dédié, intervention, urgence, statut pré-op/opéré/suivi en filtres | F « Programmer au bloc » (renvoi) ; CRO : existant au bloc (validé = verrouillé) ; forfait au bloc seul | Filtres Intervention / Urgence / Étape non posés |
| 6 Urologie | E (IPSS calculé, PSA) | E | A prescription PSA / écho (par les onglets Labo / Imagerie) | F : seuil PSA proposé (4 ng/ml) avec la mention « proposé, à valider par le médecin » |
| 7 Rhumatologie | E (DAS28, EVA) | E | E compte rendu | Schéma articulaire, infiltrations, densitométrie : absents |
| 8 Ophtalmologie | E réfraction ; F : outil « acuite » (vision de près, écart pupillaire) | E | E ordonnance de lunettes ; F certificat d'acuité visuelle | F : seuil de PIO proposé (21 mmHg) avec la mention |
| 9 Orthophonie | E séances numérotées ; F : accord préalable (référence, séances accordées, fin de série) | F : filtre « Série de séances » (Bilan initial, En rééducation, À renouveler, Clôturé) | F « Nouveau bilan », « Pointer une séance », « Pointer la séance suivante », « Demander le renouvellement de la prise en charge » | Facturation unitaire ou au forfait : unitaire seulement (acte de consultation) ; type de trouble = motif |
| 10 Endocrinologie | E (HbA1c, glycémie, TSH, poids, évolution) | E | A courbe graphique, schéma thérapeutique PDF | T3/T4, glycémie post-prandiale, schémas d'insuline : absents ; F : seuil HbA1c proposé (7 %) avec la mention |
| 11 Pédiatrie | E croissance, posologie au poids (dose mg/kg SAISIE, dose maximale saisie) ; F : blocage par l'allergie du dossier (`ALLERGIE_PATIENT`, contrôle de la prescription) ; F : outil « croissance » | E | A courbes PDF, vérification vaccinale | **Tables OMS absentes du dépôt** : structure prête, « courbes de référence de l'OMS à fournir » dit à côté de la valeur ; calendrier PEV national : à fournir |
| 12 Neurologie | P → F : outil « glasgow » (trois axes, score calculé de l'échelle du module Hospitalisation), outil « force » (MRC 0 à 5 par membre, réflexes, sensibilité, paires crâniennes) | E | A prescription scanner/IRM (par l'onglet Imagerie) | Suivi épilepsie / AVC : absent |
| 13 Cardiologie | E (TA, FC, ECG réalisé et résultat) | E | F « Joindre le tracé ECG » (ouvre les documents du patient, PDF ou image) | Le tracé n'est pas rattaché à la consultation elle-même (pièce au dossier) ; écho-Doppler, Holter, risque cardiovasculaire : absents (aucune grille de risque inventée) |
| 14 Kinésithérapie | E séances, EVA avant/après ; F : accord préalable | F : filtre « Série de séances » | F comme Orthophonie | Zone anatomique = « Région traitée » (texte) |
| 15 Imagerie (raccourci) | E : la fiche renvoie au poste d'imagerie (demandes, galerie, BI-RADS, comptes rendus validés) | E (ceux du module Imagerie) | E | — |

## 6. Séances sous accord préalable (cas « rééducation par séances »)

DOCUMENTÉ. Fait le 08/12 (`specSuiviSeances`, vecteurs) : la série s'ouvre au bilan (séances prévues) ; l'accord de l'assurance (séances accordées, référence) fixe un quota ; le compteur décroît à chaque séance pointée ; l'alerte « À renouveler » se lève au seuil de la fiche (`seancesAlerteAvant`, vide = à l'épuisement) sous la prescription ou sous l'accord ; la séance au-delà de l'accord est refusée (`ACCORD_M9_EPUISE`), comme au-delà de la série clôturée (`SERIE_CLOTUREE`) ; la demande de renouvellement s'écrit une fois sur la série (`renouvellementM9`, refus `DEMANDE_DEJA_FAITE`). Limite : la demande n'est pas encore transmise à un écran du module Assurances (pas de file des demandes au M9).

## 6 bis. Garde-fous médicaux (validés par la Direction le 08/12/2026, critères de recette)

| Garde-fou | Statut | Preuve |
|---|---|---|
| Scores IPSS, DAS28, Glasgow, ASA, EVA conformes aux définitions publiées, résultat ET interprétation | ARBITRÉ (Direction, 08/12/2026) — fait | vecteurs `spec_socle.json`, `spec_socle_test.dart` |
| Calculateur pédiatrique : aucune dose par défaut, dose mg/kg saisie × poids, blocage si allergie | ARBITRÉ — fait | vecteurs « posologie », tests poste (produit exact, blocage `ALLERGIE_PATIENT`) |
| Calendrier vaccinal et courbes OMS : table officielle embarquée, sinon « à fournir » | ARBITRÉ — fait (« à fournir » : aucune table embarquée) | `specTablesReference`, test poste pédiatrie |
| Seuils PSA, HbA1c, PIO : « proposé, à valider par le médecin » à côté de chaque seuil | ARBITRÉ — fait (seuils proposés semés, réglables à la fiche) | test poste sur Urologie, Endocrinologie, Ophtalmologie |

## 7. Contradictions avec des décisions datées (la décision l'emporte)

1. Groupe de taxe : sur la prestation (Configuration v2, 07/12/2026), non sur la spécialité. Appliqué ainsi.
2. Quatre cartes au plus (07/12/2026) : respecté ; le reste en ligne de synthèse.
3. Suivi de grossesse au poste de gynécologie : la fiche du 09/11/2026 le renvoie à la Maternité. Ajout léger (outil) sans retirer le renvoi ; à trancher.
4. Forfait opératoire : facturé au bloc (07/12/2026) ; le poste de chirurgie ne le facture pas.

## 8. Reste à faire (non traité dans ce lot)

- Santé publique : programmes, tranches d'âge du Ministère, statut de rappel en filtre, rapport sanitaire, déclarations CIM-10.
- Gynécologie : certificat de grossesse PDF. Chirurgie : filtres intervention, urgence, étape. Rhumatologie : schéma articulaire, infiltrations. Endocrinologie : courbes graphiques, schéma thérapeutique PDF, T3/T4, insuline. Pédiatrie : courbes PDF, vérification du calendrier vaccinal (tables à fournir). Neurologie : suivi épilepsie/AVC. Cardiologie : tracé rattaché à la consultation, écho-Doppler, Holter, risque cardiovasculaire.
- Facturation au forfait des séances ; transmission de la demande de renouvellement à un écran du M9.
- Filtre « Période » du référentiel appliqué aux cartes.
- Postes déjà installés : leurs fiches n'ont pas les nouveaux outils ; la Direction les coche par « Modifier la fiche » (les questions viennent de l'outil, le modèle n'est pas à retoucher).

## 9. Questions ouvertes

| Question | Qui tranche |
|---|---|
| Date prévue d'accouchement : 280 jours (Naegele) ou 287 jours (41 SA) ? À régler à la fiche (vide aujourd'hui) | Médecin chef (gynécologue) |
| Suivi de grossesse : au poste de gynécologie, à la Maternité, ou les deux ? | Direction, avec la sage-femme |
| Seuils proposés semés (PSA 4 ng/ml, HbA1c 7 %, PIO 21 mmHg) : à confirmer ou à régler à la fiche | Médecin chef |
| Tables de croissance OMS et calendrier PEV national : quelle version, sous quelle licence, fournie par qui ? | Direction (source) puis médecin chef (pédiatre) |
| Groupe de taxe des consultations de spécialité (A, B ou E) | Comptable |
| Centre de coût de chaque spécialité | Comptable |
| Facturation des séances au forfait (montant, acte) | Direction et comptable |
| Qui reçoit la demande de renouvellement de l'accord préalable (écran du M9, courrier) ? | Direction |
