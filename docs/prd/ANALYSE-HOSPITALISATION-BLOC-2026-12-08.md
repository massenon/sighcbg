# Analyse du module Hospitalisation & Bloc opératoire (08/12/2026)

Source analysée : **« Spécification Hospitalisation & Bloc, Direction, 08/12/2026 »** (texte remis en séance : circuit, 17 écrans, contenu, filtres, actions, critère de recette par écran). Elle est mesurée, en **lecture seule** (aucun code modifié, aucun test lancé), contre :

- l'existant du dépôt : écrans `apps/poste/lib/modules/m3/*.dart` (30 fichiers, environ 9 500 lignes), registre `registre_m3.dart` ; règles `packages/domaine/lib/src/hospitalisation/*.dart` (13 fichiers, environ 4 100 lignes), `patients/pat_releves.dart`, `patients/pat_bornes_vitales.dart`, `maternite/mat_passerelles.dart` (paramètres de la salle de réveil) ; paramètres `parametres/definitions.dart` ; manifeste `packages/referentiels/data/manifeste.json` et son adaptation `apps/poste/lib/core/donnees_navigation.dart` ; droits `packages/rbac/data/rbac.json` ; tests `apps/poste/test/m3_*_test.dart`, `hos_*`, `packages/domaine/test/hos_*`, `bloc_*` ;
- les décisions datées, qui **l'emportent** en cas de conflit : `docs/prd/DECISIONS-2026-11-21.md` (notamment 25/11, 07/12, 08/12), `docs/prd/DECISIONS-16-11-ASSISTANT-AI-AK.md` §13 ; les relevés `docs/prd/ANALYSES-ECARTS-2026-12-06.md` §6, `docs/prd/ANALYSE-SPECIALITES-2026-12-08.md` ; le lot du 07/12 `docs/modifications/hospitalisation-maternite-v2-07-12.md` et la spécification précédente `docs/prd/SPEC-specialites-hospitalisation-maternite-pilotage-2026-12-07.txt` (18 écrans).

Statuts : **DOCUMENTÉ** (porté par la spécification du 08/12/2026), **ARBITRÉ** (une décision datée le tranche, citée), **PROPOSÉ** (ajout de l'analyse, à valider par la personne nommée), **CONTRADICTION** (la spécification s'oppose à une décision datée : la décision l'emporte), **NON APPLICABLE** (exigence étrangère au contexte, motif dit). État de l'existant : **existe**, **partiel**, **absent**.

Limites de la mesure : les écrans n'ont pas été ouverts (lecture du code seulement) ; la présence d'une commande est déduite du code, son rendu n'est pas vérifié. Un agent travaille en parallèle sur la Maternité (suites de couches posées sur les lits de l'Hospitalisation) : cette analyse ne tient compte que de l'arbre lu le 08/12/2026.

---

## 0. Synthèse

- La spécification annonce 17 écrans et en décrit **18** (le Rapport médical compris). **Les 18 sont présents au registre** (`registre_m3.dart`) : 15 viennent du manifeste engendré, 3 sont ajoutés par l'adaptation (`m3-poste-soins`, `m3-bloc-programmation`, `m3-bloc-dossier`, droits reçus de `m3-soins` et `m3-cpa`).
- Mesure : **0 conforme en entier, 18 partiels, 0 absent**. Six sont proches de la cible (Programmation du bloc, Comptes rendus opératoires, Comptes rendus d'anesthésie, Mise en observation, Administration des traitements, Rapport médical) ; quatre en sont loin (Feuille de température, Surveillance transfusionnelle, Fiche de surveillance, Check-listes du bloc).
- Manque transversal : **les filtres**. Douze écrans sur dix-huit n'ont aucun filtre déclaré (`FiltreTableau`) au-delà de la recherche ; seuls Admissions, Feuille de soins (type d'acte, état), Programmation, Dossier opératoire, Mise en observation (unité) et Glasgow (niveau) en portent.
- Manque transversal : **les impressions** de la check-liste, de la surveillance, de la transfusion, du Glasgow et des administrations (déjà notées « reste à faire » le 07/12).
- **Règles de sécurité** : 4 sur 8 existent (lit non attribuable, chevauchement salle et personne, alerte d'allergie bloquante, Aldrete pour la sortie de salle de réveil), 2 sont partielles (verrouillage du CRO sans erratum, check-liste sans blocage), 2 sont absentes (lot des implants, compatibilité ABO).
- **Valeurs chiffrées** : seul le seuil d'Aldrete est un paramètre en base. La durée d'observation (24 h), les bornes de température et de SpO₂ (36–38 °C, < 94 %), les seuils de Glasgow sont **écrits en dur** dans le domaine, contre le principe 4 du dépôt ; la baisse de 2 points du Glasgow et la validité de la consultation pré-anesthésique ne sont pas portées.

---

## 1. Tableau par écran

Légende des colonnes : C = contenu, F = filtres, A = actions, R = critère de recette.

| # | Écran (identifiant) | État | Fichiers | Ce qui existe | Ce qui manque |
|---|---|---|---|---|---|
| 1 | Admissions (`m3-admissions`) | partiel | `hos_admissions.dart` ; `hos_regles.dart` (`hosRefusAdmission`, `hosConstruireAdmission`) ; `hos_etat_lits.dart` ; `hos_passerelles.dart` (couverture, caution) | C : patient, service, médecin responsable (agents sortis exclus), infirmier référent, chambre et lit, type de chambre, diagnostic d'entrée, symptômes, couverture à la date (RG-09 : assurance, personnel, particulier), caution versée à la caisse. F : statut (en cours, sorti), type de chambre, prise en charge, service, médecin, couverture. A : nouvelle admission, bon d'admission imprimable. R : numéro de séjour automatique (`numeroSuivant('hospitalisation.admissions')`) ; lit occupé refusé ; lit à nettoyer ou hors service refusé (`LIT_A_NETTOYER`, `LIT_HORS_SERVICE`) | C : **mode d'entrée** (urgences, consultation externe, transfert, programmée), **motif** distinct du diagnostic. F : type, statut **« en attente de lit »**, assurance (par compagnie), **période**. A : **« Attribuer un lit »** à une admission en attente, **« Imprimer bracelet / étiquettes »**, **« Annuler l'admission »** nommée et motivée (archivage RG-14 ; non vérifiée à l'écran). Le statut « en attente de lit » suppose une admission SANS lit, que la règle actuelle n'admet pas |
| 2 | Mon service (`m3-poste-soins`) | partiel | `hos_poste_soins.dart` ; domaine `hos_poste_soins.dart` | C : cartes par patient du service (tablette, cibles de 48 px), dernières constantes et leur âge (`soins.constantePerimeeHeures`, paramètre), soins planifiés, ordres à exécuter, traitements à administrer ; alertes nommées (`CONSTANTES_ABSENTES`, `CONSTANTE_PERIMEE`, `SOIN_EN_RETARD`, `TRAITEMENT_NON_REGLE`, `ORDRE_URGENT`, double administration) ; relève des consignes (transmettre, acquitter par un autre agent). A : fait, administrer, ouvrir la feuille de soins | C : **plan synoptique** chambres et lits (il est à l'écran « Plan des lits », séparé), alertes **résultat critique**, **régime**, **isolement**, constante **hors bornes** (le poste dit « aucun seuil clinique n'est appliqué »). F : unité (le service est un choix), **statut du lit** (libre, occupé, réservé, à nettoyer), **médecin référent**, **alerte active**. A : **muter / changer de lit** et **transférer** (existent au Plan des lits, `hosPatchTransfertLit`, pas depuis Mon service), **ouvrir la pancarte**, **préparer la sortie**. R : badge « Nouveau résultat » absent ; mise à jour à la mutation non vérifiable ici ; « à nettoyer » à la sortie existe (`marquerLitANettoyer`) |
| 3 | Mise en observation (`m3-observation`) | partiel | `hos_observation.dart` ; `hos_regles.dart` (`hosDepasse`, `hosAdmissionDepuisObservation`) | C : unité d'observation, place, date et heure d'entrée, motif, relevés horodatés (température, pouls, tension, SpO₂), prescriptions ciblées, décision d'orientation (domicile, hospitalisation complète, transfert, bloc), facturation des prestations. A : mettre en observation, relever, décider, convertir en hospitalisation (ouvre une admission), sortie. R : alerte « Au-delà de 24 h » | F : **durée (> 6, > 12, > 24 h)**, **urgence**, **statut (en cours, converti, sorti)** ; seule l'unité est filtrable (les onglets actifs / clos tiennent lieu de statut). R : l'alerte porte sur la durée seule, pas sur « **sans décision** ». Le seuil de 24 h et les places des unités sont **en dur** (§ 3) |
| 4 | Feuille de température (`m3-feuille-temperature`) | partiel | `hos_temperature.dart`, `hos_temperature_imprimee.dart` ; domaine `feuille_temperature.dart` | C : tension, FC, SpO₂, FR, diurèse, poids, taille, traitement ; courbe de température (35–41 °C), courbe cardiaque et saturation ; feuille papier de la clinique (sept jours, trois moments) imprimable. A : nouveau relevé, imprimer la feuille, imprimer le tableau | C : **bilan entrées / sorties**, **glycémie**, **EVA** (elles existent aux constantes de l'accueil, pas ici). F : **plage (24 h, 7 j, séjour)**, **constante**, **hors normes**. A : **alerte**. R : **alerte rouge T° ≥ 38,5 °C ou SpO₂ < 92 %** : absente de l'écran ; la règle existante (`patAnormale`) n'y est pas appelée et porte d'autres valeurs, en dur (§ 3) |
| 5 | Feuille de soins (`m3-soins`) | partiel | `hos_soins.dart` | C : file des actes prescrits, registre des actes réalisés (date, heure, produit, quantité, soignant, admission) ; seuls infirmiers et sages-femmes exécutent (refus nommé) ; heure d'exécution face à l'heure de prescription. F : type d'acte, état. A : marquer fait, imprimer (signatures : le soignant, le Directeur Médical) | C : **consignes**. F : statut **en retard**, **annulé** ; **tranche horaire** ; **catégorie** (le type d'acte en tient lieu). A : **prescrire** depuis l'écran, **reporter / motiver** un soin. R : traçabilité nominative : existe (RG-12) |
| 6 | Administration des traitements (`m3-administrations`) | partiel | `surv_administrations.dart` ; `hos_regles.dart` (`hosSoinsDuSecteur`, `hosAdministrer`) ; `patControleAllergie` | C : administrations dues au service à partir du 2e passage (relais salle de soins → hospitalisation), produit, rang, exécutant. A : administrer. R : **alerte d'allergie BLOQUANTE**, levée seulement par le prescripteur, motivée, tracée sur l'administration et au journal (INT-SOI-03, 07/12) | C : **DCI**, **débit**, **stock de service**, pancarte thérapeutique sur le séjour. F : **voie**, **statut de prise (planifié, administré, refusé, oublié)**, **médicaments à risque** : aucun filtre. A : **refus du patient / oubli** nommés, **effet indésirable**, **suspendre**, **commander à la pharmacie** (la dotation interne existe en Pharmacie, pas reliée) |
| 7 | Demande d'examen (`m3-demande-examen`) | partiel | `bloc_demande_examen.dart` ; `bloc_regles.dart` (`blocRefusDemandeExamen`) | C : fiche complète (identité, indication, urgence par examen ou bilan entier, service demandeur, prescripteur, case « hospitalisé ») ; rattachement au séjour en cours (`admissionId`) ; chaîne unique `PR.ouvrirDemandeExterne` : facture à lignes payables, prélèvement bloqué jusqu'au règlement | C : **anapath**, **statut** et **accès au résultat** depuis la demande. F : type, statut, urgence. A : **imprimer bons / étiquettes**, **consulter le résultat PDF**. R : **badge « Nouveau résultat » sur Mon service pour un résultat critique** : absent ; la notion de **valeur critique** de laboratoire n'existe pas au référentiel des analyses (seul le stock des réactifs a un « seuil critique »). Écart de facturation : § 2, C-4 |
| 8 | Bons de pansement (`m3-bons-pansements`) | partiel | `bloc_pansements.dart` ; `bloc_regles.dart` (`blocBonsPansement`) | C : prescripteur, type (actes du catalogue), nombre de séances, indication. A : nouveau bon, imprimer le bon. R : patient hospitalisé → une ligne de feuille de soins **par séance**, au panier du séjour (Direction, 07/12/2026) | C : **localisation**, **aspect**, **protocole**, **fréquence** (le nombre de séances n'est pas une fréquence datée). F : type, **échéance**, **évolution**. A : **valider la réfection** (passe par la feuille de soins), **joindre une photo**. R : génération « selon la fréquence » : les séances naissent toutes au même instant, sans échéance |
| 9 | Programmation du bloc (`m3-bloc-programmation`) | partiel (proche) | `bloc_programmation.dart` (écran et domaine) ; `hos_passerelles.dart` (`blocFiltrerProgrammation`) | C : salles en base (plage d'ouverture, jours ouverts), patient, acte, anesthésie tarifée, date, heure, durée, équipe (chirurgien, anesthésiste, instrumentiste, infirmier de bloc), urgence, taux d'occupation, textes de consentement versionnés. F : période (jour, semaine), salle, chirurgien, anesthésiste, type, statut. A : programmer (geste `bloc_programmer`), annuler motivé (`bloc_annuler`), démarrer, terminer. R : **pas de chevauchement salle ni personne** (`SALLE_OCCUPEE`, `PERSONNE_OCCUPEE`, refusés même en urgence), chevauchements nés de la synchronisation signalés (`blocConflitsExistants`) | C : **côté** (latéralité), **matériel**. A : **déplacer le créneau** (par modification, non nommé), **appeler le patient** (la sonorisation existe ailleurs, non reliée), **reporter** (aucun état « reportée » : `programmee`, `en_cours`, `terminee`, `annulee`). Statuts « en salle de réveil » absent |
| 10 | Consultation pré-anesthésique (`m3-cpa`) | partiel | `bloc_cpa.dart` ; `bloc_regles.dart` (`blocRefusCpa`) | C : date, anesthésiste, antécédents anesthésiques, allergies, ASA, Mallampati, technique, consigne de jeûne, conclusion (réserves nommées exigées), observations. A : nouvelle CPA, imprimer la fiche | C : **traitement en cours**, **bilan** (champ dédié). Décisions : « apte / avec réserves / à reporter » au lieu de « apte / sous réserve / **contre-indiqué** ». F : ASA, décision, date prévue : aucun. A : **valider l'aptitude** (geste distinct et tracé), **prémédication**. R : **alerte bloquante au bloc si CPA > 30 jours ou aptitude non validée** : absente ; une intervention sans CPA est signalée au dossier, jamais bloquée |
| 11 | Check-listes du bloc (`m3-bloc-checklist`) | partiel (loin) | `bloc_checklist.dart` ; listes `listes.m3.checklistBlocEntree` / `Sortie` (paramètres datés) | C : **deux** listes (avant l'incision, avant la sortie de salle), points en base, responsable. Une liste incomplète est signalée, jamais refusée | C : **trois temps OMS** (avant induction, avant incision, avant sortie) ; la liste d'entrée mêle les deux premiers. F : étape, salle, date. A : **valider temps 1 / 2 / 3**, **événement indésirable**, impression. R : **clôture du dossier opératoire bloquée si le compte du temps 3 n'est pas conforme** : absente (§ 4). Écart avec la décision du 25/11 : § 2, C-1 |
| 12 | Dossier opératoire (`m3-bloc-dossier`) | partiel | `bloc_dossier.dart` ; `bloc_programmation.dart` (`blocDossierOperatoire`), `bloc_parcours.dart` | C : sélecteur d'intervention, en-tête (patient, âge, allergies en alerte, acte, salle, équipe, état), onglets pré / per / post, complétude (consentement, CPA, deux check-listes, CRA, CRO), consentement électronique signé (texte validé en vigueur, empreinte), forfait au panier du séjour (Direction, 07/12/2026). F : période, salle, statut. A : démarrer, terminer (= clôturer le passage) | C : **heures clés** (entrée en salle, induction, incision, fin, sortie), **actes codés**, **implants et numéro de lot**, **pertes sanguines**. F : type d'acte, **chirurgien**, **implant**. A : **traçabilité implant**, **transférer en SSPI** (aucun état). R : **lot obligatoire d'un dispositif implantable** : absent (§ 4) |
| 13 | Comptes rendus opératoires (`m3-bloc-cro`) | partiel (proche) | `bloc_cro.dart` ; `hos_passerelles.dart` (`hosValiderDocument`) | C : opérateur, aide-opérateur, anesthésiste (nommés), NIP, intervention, anesthésie, diagnostic per-opératoire, CIM-10, texte riche, modèles d'intervention. A : charger un modèle, enregistrer comme modèle, valider et verrouiller (un médecin), imprimer. R : **verrouillé après validation** (`DOCUMENT_VERROUILLE`) | C : rubriques **structurées** (indication, voie d'abord, constatations, gestes, fermeture, consignes) : aujourd'hui un texte libre. F : statut, chirurgien, spécialité. R : **erratum daté** : absent ; la correction se fait par un nouveau document et l'archivage de l'ancien (§ 2, C-3) |
| 14 | Comptes rendus d'anesthésie (`m3-cr-anesthesie`) | partiel (proche) | `bloc_cra.dart` ; `hos_passerelles.dart` (`blocScoreAldrete`, `blocValiderSortieSspi`) | C : date, CRO lié, technique, agents, incidents (« aucun » s'écrit), surveillance per-opératoire (texte), état au réveil, décision de sortie, **score d'Aldrete à cinq items**. A : imprimer, **valider la sortie de SSPI**. R : **retour seulement si Aldrete ≥ seuil** (paramètre `bloc.aldreteSeuilSortie`, attente 9, refus `ALDRETE_INSUFFISANT`) | C : **feuille per-op structurée** (constantes toutes les 5 min, drogues avec doses et heures, intubation, abords), **SSPI** comme période distincte. F : type d'anesthésie, incident, statut SSPI. Le retour en chambre n'est pas relié au lit (la validation n'agit que sur la feuille) |
| 15 | Fiche de surveillance (`m3-surveillance`) | partiel (loin) | `surv_surveillance.dart` ; `hos_regles.dart` (`hosCourbe`) | C : relevés horodatés (accueil et lit), courbe à cinq échelles sur sept dates. A : **alerte au médecin de garde** motivée et tracée (07/12) | C : surveillance **intensive** (pas de 15 / 30 min), **drains / Redons**, **extrémités**, **saignement**. F : fréquence, type, alerte. A : **+ point**, **quantifier un drain**, impression. R : **cumul des pertes par drain sur 24 h** : absent |
| 16 | Surveillance transfusionnelle (`m3-transfusion`) | partiel (loin) | `surv_transfusion.dart` ; `hos_regles.dart` (`hosTempsTransfusion`) | C : patient, service, date, **référence de la poche de PSL**, heure de début, responsable, protocole à temps imposés (avant la pose, 15, 30, 60, 90 min, fin, 1 h et 2 h après) sur huit éléments, incident et sa nature, conclusion | C : **type de produit (CGR, PFC, plaquettes)**, **ABO / Rh du patient et de la poche**, **contrôle ultime au lit (Beth-Vincent)**, péremption, déclaration d'hémovigilance. F : produit, statut, période. A : **valider le test ultime**, **déclarer une réaction** (au-delà de la case), impression. R : **démarrage bloqué si ABO incohérent** : absent (§ 4) |
| 17a | Score de Glasgow (`m3-glasgow`) | partiel | `surv_glasgow.dart` ; `hos_regles.dart` (`hosScoreGlasgow`, `hosTonGlasgow`), `hos_passerelles.dart` (`hosAlerteGlasgow`) | C : Y 1–4, V 1–5, M 1–6, total calculé jamais saisi, pupilles (taille, réactivité, anisocorie déduite). F : niveau (normal, altéré, coma). A : évaluer, alerte (action de ligne quand l'alerte est levée). R : **alerte si ≤ 8** et sur signes pupillaires | F : bandes « < 8, 9–12, 13–15 » (l'existant découpe 15 / 9–14 / ≤ 8), **baisse ≥ 2**. A : **courbe** d'évolution, **alerte réanimation** nommée. R : **chute de 2 points** : absente |
| 17b | Rapport médical, CRH (`m3-rapport`) | partiel (proche) | `surv_rapport.dart` ; `hos_passerelles.dart` (`hosImportSejourCrh`) ; `bloc_sorties.dart` (ordonnance de sortie) | C : quatorze rubriques du document officiel (texte riche), hypothèses / diagnostic retenu / diagnostic de sortie, CIM-10, import du séjour (motif, dernières constantes, actes de soins et du bloc, traitements). A : valider et verrouiller, imprimer ; l'ordonnance de sortie existe à l'écran des sorties | C : **RDV de contrôle** structuré. F : statut, **mode de sortie** (domicile, transfert, contre avis médical, décès), période. A : **lettre de sortie** distincte, impression groupée **lettre + ordonnance**. R : reprise **des diagnostics** (CIM-10 du CRO non repris) |

Note de numérotation : la spécification annonce 17 écrans et en décrit 18 en comptant le Rapport médical ; le tableau suit sa liste (17a, 17b) et compte donc 18 lignes. Les écrans voisins existants (Plan des lits, Chambres & lits, Visites aux hospitalisés, Sorties, Sortie contre avis médical, statistiques) ne sont pas dans la liste ; ils portent une partie des actions demandées (transfert de lit, lit à nettoyer, ordonnance de sortie).

---

## 2. Exigences : statut et confrontation aux décisions

### 2.1 Exigences DOCUMENTÉES (spécification du 08/12/2026), sans conflit

Toutes les exigences du tableau § 1 sont DOCUMENTÉES, sauf celles listées ci-dessous en contradiction, non applicables ou proposées. Celles qui reprennent une décision antérieure sont aussi **ARBITRÉES** :

| Exigence | Décision qui la porte déjà |
|---|---|
| Lit « à nettoyer » à la sortie, tâche de bionettoyage | Direction, 06/12/2026 (état du lit) et 07/12/2026 (INT-HOS-02) |
| Alerte d'allergie à l'administration | Direction, 07/12/2026 (INT-SOI-03) |
| Verrouillage du CRO et du CRH après validation | Direction, 07/12/2026 ; règle commune confirmée le 08/12/2026 (comptes rendus de spécialité, `hosDocumentVerrouille`) |
| Aldrete et sortie de SSPI ; Glasgow avec pupilles ; alerte au médecin de garde ; relève des consignes ; filtres avancés de la programmation | Direction, 07/12/2026 (lot `hospitalisation-maternite-v2-07-12.md`) |
| Intervention sans consentement signé refusée sauf urgence signalée | Direction (`DECISIONS-2026-11-21.md`, ligne « Bloc opératoire ») |
| Scores conformes à leur définition publiée (Glasgow, ASA, EVA) | Direction, 08/12/2026 (garde-fous médicaux, critères de recette) |
| Forfait opératoire au panier du séjour, un seul forfait | Direction, 07/12/2026 ; rappelé le 08/12/2026 |
| Praticiens lus du personnel RH, sans agent sorti | Direction, 07/12/2026 et 08/12/2026 |

### 2.2 CONTRADICTIONS ou écarts avec une décision datée (la décision l'emporte)

| N° | Spécification du 08/12 | Décision ou règle datée | Traitement proposé |
|---|---|---|---|
| C-1 | Check-liste OMS en **trois temps** | Décision du 25/11/2026 (rôle Responsable Bloc Opératoire) : il valide « les check-listes **d'entrée et de sortie** » ; fiche d'aide Q94 (check-liste du bloc) livrée **validée** le 25/11/2026 | La décision tient tant qu'elle n'est pas rouverte. PROPOSÉ : découper la liste d'entrée en « avant induction » et « avant incision » sans changer ses points (paramètres datés déjà en base), ce qui exige une nouvelle validation du Responsable Bloc et la mise à jour de la fiche Q94. À trancher par la Direction avec le Responsable Bloc |
| C-2 | Clôture du dossier **bloquée** si le compte du temps 3 n'est pas conforme ; alerte **bloquante** si CPA absente, non validée ou > 30 jours | Aucune décision datée ne l'interdit ; la doctrine du code (« signalé, jamais bloquant : l'urgence n'attend pas ») vient de la maquette, la seule règle bloquante décidée est celle du consentement « sauf urgence » | Pas une contradiction avec une décision, un changement de doctrine. PROPOSÉ : bloquer avec la même exception que le consentement (urgence déclarée, signalée et tracée). À trancher par la Direction, sur avis de l'anesthésiste et du Responsable Bloc |
| C-3 | CRO « verrouillé, seul un **erratum daté** est possible » | Règle du 07/12/2026 (`hosRefusModifierVerrouille`) : un document validé « se corrige par un nouveau document, l'ancien archivé (RG-14) » | Compatible si l'erratum est une **pièce liée** datée, signée, qui ne réécrit pas l'original. PROPOSÉ : erratum = fiche jointe au CRO (texte, auteur, instant, motif), imprimée à la suite ; l'original reste lisible. À valider par la Direction |
| C-4 | Demande d'examen d'un hospitalisé : la spécification du 07/12 demandait « aucun paiement comptant isolé, imputée au séjour » ; celle du 08/12 ne le redit pas | Décision du 16/11/2026 (`DECISIONS-16-11-ASSISTANT-AI-AK.md` §13, point 3) : une prestation n'est débloquée que lorsque sa ligne est payée ; commentaire du code daté du 02/12/2026 (« payée à la caisse, jamais refacturée à la sortie »), sans décision correspondante retrouvée au registre. Les pansements d'un hospitalisé sont passés au panier du séjour le 07/12/2026 | Écart ouvert, non tranché : les examens restent payés comptant, les pansements non. À trancher par la Direction, avec le comptable (facture de sortie, plafond par séjour M9) |
| C-5 | Admission en statut « **en attente de lit** » | Règle actuelle : une admission porte un lit, un lit ne porte qu'une admission active | Pas de décision contraire ; changement de modèle (admission sans lit). Touche la Maternité (admission de la parturiente sur un lit). À trancher par la Direction |
| C-6 | Bornes d'alerte de la feuille de température (T° ≥ 38,5, SpO₂ < 92 %) | Décision du 08/12/2026 : les bornes vitales sont un réglage daté `constantes.bornesVitales`, graine proposée à valider par le médecin chef ; il ne porte **ni la température ni la SpO₂**, dont les bornes restent en dur (`patAnormale` : 36–38 °C, SpO₂ < 94 %) | Les valeurs de la spécification diffèrent de celles du code et n'ont pas de source signée : elles entrent dans le réglage comme graine « à valider par le médecin chef » (§ 3), jamais en dur |

### 2.3 NON APPLICABLE au contexte

| Exigence de la spécification | Motif |
|---|---|
| « Actes **codés** » au sens d'une nomenclature d'actes étrangère (CCAM ou équivalent) | Aucune nomenclature d'actes n'est en vigueur au dépôt ni décidée ; les actes sont les **prestations tarifées** du référentiel unique (codes de « Tarifs et prix ») et le diagnostic se code en **CIM-10** (déjà au CRO et au CRH). « Actes codés » se lit donc « acte du référentiel tarifé » |
| Numéro de séjour « automatique » à la manière d'un IPP / IEP | Le logiciel a déjà son **code patient** (RG-01, jamais modifié) et sa **référence de séjour** (`numeroSuivant('hospitalisation.admissions')`) : rien à ajouter, l'exigence est satisfaite |
| « **Signer** » (CRO, CRH, CPA, soins) comme signature électronique | Aucune signature électronique qualifiée n'est prévue. Signer = **validation tracée** par un agent nommé du personnel RH (`hosValiderDocument` : auteur, instant, médecin exigé pour un compte rendu ; aucune action anonyme RG-12) ; l'imprimé porte la ligne de signature manuscrite (PRD des signatures, 06/12/2026). Seul le **consentement** a une signature électronique (empreinte), déjà faite |
| Plan synoptique « déplaçable » (glisser-déposer un patient d'un lit à l'autre) | Le transfert de lit est un geste nommé, motivé et annulable (`hosPatchTransfertLit`) ; un glisser-déposer n'est pas demandé explicitement et contournerait le refus nommé. Garder le geste |
| « Joindre une photo » prise à l'appareil | Le poste est un logiciel de bureau ; joindre un **fichier image** passe par la gestion documentaire du patient (déjà utilisée par la cardiologie pour l'ECG). La prise de vue au mobile n'est pas au périmètre (le mobile ne suit pas les modules du poste) |

### 2.4 PROPOSÉ (ajouts de l'analyse, à valider)

Listés au § 5 (écrans) et au § 6 (plan) ; chacun nomme son valideur au § 7.

---

## 3. Valeurs chiffrées de la spécification

| Valeur | Où elle est aujourd'hui | État | Proposition |
|---|---|---|---|
| Alerte rouge **T° ≥ 38,5 °C** | `patAnormale` (`packages/domaine/lib/src/patients/pat_releves.dart`, lignes 47–50) : alerte hors de **36–38 °C**, en dur, sans niveau critique ; non appelée par la feuille de température | **en dur, valeur différente** | Étendre `constantes.bornesVitales` à `temperature` (alerte et critique) ; graine « proposée, à valider par le médecin chef » ; la feuille de température et Mon service lisent le réglage. Le code ne garde que la graine |
| Alerte rouge **SpO₂ < 92 %** | `patAnormale` : alerte sous **94 %**, en dur | **en dur, valeur différente** | Même voie : `spo2` dans le réglage, alerte et critique, graine à valider |
| Pouls 60–100, FR 12–20 | `patAnormale`, en dur | en dur (hors spécification) | Même voie, par cohérence (une source) |
| Observation **> 24 h** sans décision ; filtres > 6, > 12, > 24 h | `hosDureeObservationReference = 24` (`hos_regles.dart`, ligne 120), en dur ; places des unités d'observation en dur (`hosUnitesObservation`) | **en dur** | Paramètre daté `hospitalisation.observationDureeHeures` (graine 24, à valider par le médecin chef) ; les bornes de filtre 6 / 12 sont des tranches d'affichage, pas des seuils ; unités et places en base (comme les salles du bloc) |
| CPA valable **30 jours** | absent (la CPA la plus récente à la date de l'intervention est prise, sans limite) | **absent** | Paramètre daté `bloc.cpaValiditeJours` (graine 30, à valider par l'anesthésiste) |
| **Aldrete ≥ 9/10** | paramètre daté `bloc.aldreteSeuilSortie` (attente 9, « proposition à valider »), refus `ALDRETE_INSUFFISANT` | **paramétré** | Rien à coder ; faire valider la graine par l'anesthésiste |
| Glasgow **≤ 8** | `hosTonGlasgow` (≤ 8 / ≤ 12) et `hosAlerteGlasgow` (≥ 9 = altéré), en dur | en dur, valeur conforme à la définition publiée (garde-fou du 08/12) | Le seuil de coma est une définition publiée de l'échelle : il peut rester au domaine **avec vecteurs** ; le dire à l'écran. Si la Direction veut le régler : paramètre daté |
| Glasgow : **chute de 2 points** | absent | **absent** | Règle du domaine (évaluation précédente du même patient au même séjour) ; écart en paramètre daté `hospitalisation.glasgowChuteAlerte` (graine 2, à valider par le médecin chef) ; vecteurs |
| Transfusion : **T0, T+15, fin, +2 h** | `hosTempsTransfusion` (avant la pose, 15, 30, 60, 90 min, fin, 1 h, 2 h après), en dur | en dur, couvre les quatre temps demandés et en ajoute | Liste en paramètre daté (`listes.m3.tempsTransfusion`, comme les check-listes) avec la graine actuelle, à valider par le médecin chef ; les quatre temps de la spécification marqués obligatoires |
| Cumul des drains **sur 24 h** | absent | absent | La fenêtre de 24 h est une définition (journée glissante) ; à confirmer par le médecin chef |
| Constantes per-op **toutes les 5 min** ; surveillance **15 / 30 min** | absent (texte libre) | absent | Intervalles proposés à la saisie, jamais imposés ; liste en paramètre daté, à valider par l'anesthésiste |

Règle commune : chaque valeur entre en base avec une graine **« proposée, à valider par le médecin chef »** (ou l'anesthésiste pour le bloc), dite en petit à côté de la valeur à l'écran et aux Paramètres, versionnée par date, synchronisée ; aucune n'est écrite dans une logique. Les cliquets `inventaire-en-dur` gagneraient une entrée pour `hosDureeObservationReference` et les bornes de `patAnormale`.

---

## 4. Règles de sécurité critiques : état actuel

| Règle | État | Preuve | Ce qui manque |
|---|---|---|---|
| Lit occupé ou bloqué non attribuable | **existe** | `hosRefusAdmission` (occupé), `hosRefusLitNonDisponible` (`LIT_A_NETTOYER`, `LIT_HORS_SERVICE`) appliqués à la création et à la correction (`hos_admissions.dart`, ligne 412) ; tests `m3_admissions_test.dart`, `hos_etat_lits_test.dart` | État **« réservé »** (absent des états du lit : disponible, à nettoyer, hors service). Le refus d'un lit occupé est un texte, pas un triplet code / motif / geste |
| Pas de chevauchement salle ou chirurgien au bloc | **existe** | `blocConflits` (`SALLE_OCCUPEE`, `PERSONNE_OCCUPEE`), refusé même en urgence ; conflits nés de la synchronisation signalés ; `bloc_programmation_test.dart` | Rien pour la règle ; le report d'une intervention (nouvel état) devra la rejouer |
| Check-liste OMS en 3 temps bloquant la clôture | **partiel** | Deux listes en base, incomplétude signalée ; la seule règle bloquante du dossier est le consentement | Trois temps (C-1), conformité du **comptage** au temps 3, refus nommé de la transition « terminée » sans temps 3 conforme, sauf urgence tracée (C-2) |
| Traçabilité du lot des implants | **absent** | aucun champ « implant », « lot » au bloc (seule l'imagerie et la maternité connaissent un lot) | Lignes d'implants au dossier opératoire : article du stock (dispositif implantable), **numéro de lot obligatoire**, quantité ; sortie de stock (RG-03) ; refus nommé `LOT_IMPLANT_REQUIS` |
| Compatibilité ABO bloquante | **absent** | `surv_transfusion.dart` : référence de poche seule | Groupe ABO / Rh du patient (au dossier, champ existant de la check-liste « groupe sanguin disponible ») et de la poche, type de produit, contrôle ultime saisi ; refus nommé `ABO_INCOMPATIBLE` du démarrage. La table de compatibilité par produit (CGR, PFC, plaquettes) est une règle médicale : à fournir et signer par le médecin chef ou le biologiste, jamais devinée |
| Alerte allergie à l'administration | **existe** | `EcranAdministrations.alerteAllergie` (`patControleAllergie`), blocage sans levée motivée du prescripteur, journal | Rapprochement par **DCI** (aujourd'hui produit du référentiel ou libellé) |
| Verrouillage du CRO après validation, erratum daté | **partiel** | `hosValiderDocument` (médecin, `DOCUMENT_VERROUILLE`), « Modifier » absent après validation | Erratum daté lié (C-3) |
| Aldrete pour le retour en chambre | **existe** | `blocValiderSortieSspi` (`ALDRETE_INCOMPLET`, `ALDRETE_INSUFFISANT`), seuil en paramètre | Lien avec le lit : le retour n'est pas un geste du séjour (pas d'état SSPI, pas de « retour en chambre ») |

---

## 5. Écrans manquants ou évidents (PROPOSÉ)

| Proposition | Motif | Réutilise |
|---|---|---|
| **Salle de réveil (SSPI)** : patients sortis de salle, Aldrete en cours, sortie validée, retour au lit | La spécification cite « transférer en SSPI », « statut SSPI », « autoriser retour en chambre » sans écran ; la spécification du 07/12 citait l'état « En salle de réveil » | Feuille d'anesthésie (Aldrete), programmation (nouvel état) ; peut être une vue du CRA plutôt qu'un écran (à trancher) |
| **Lits à nettoyer / bionettoyage** comme vue du service | La tâche existe déjà dans « RH → Sécurité et entretien » ; Mon service ne la montre pas | `hosTacheBionettoyage`, plan des lits |
| **Hémovigilance** (registre des réactions transfusionnelles) | « Déclarer réaction », « hémovigilance » : aujourd'hui une case et un texte | Surveillance transfusionnelle (filtre « incident » suffit peut-être) |
| **Registre des implants** (traçabilité descendante : quel patient a reçu tel lot) | Rappel d'un lot de dispositif | Dossier opératoire, stock |
| **Lettre de sortie** distincte du CRH | La spécification demande « imprimer lettre de sortie + ordonnance » | CRH, ordonnance de sortie existante |

Aucun de ces écrans n'est à créer sans arbitrage : chacun peut aussi être une vue ou un onglet d'un écran existant (une source, jamais deux).

---

## 6. Plan de correction priorisé

Base de l'estimation : **petit** = un écran ou une règle sans nouvelle collection (champs, filtres, refus nommé appelé d'une règle existante), un test poste ; **moyen** = une règle nouvelle du domaine avec vecteurs, un ou deux écrans, un paramètre daté, tests domaine et poste ; **grand** = nouvelle collection ou nouveau modèle synchronisé (fusion à la mère, `hos_fusion.dart`), plusieurs écrans et passerelles d'autres modules, banc de synchronisation à relancer. Aucune durée n'est donnée : elle dépend de la disponibilité des validations du § 7.

### P0 — Sécurité

| Lot | Contenu | Taille | Dépend de |
|---|---|---|---|
| P0-1 | Compatibilité ABO bloquante : produit, ABO / Rh patient et poche, contrôle ultime, péremption, refus `ABO_INCOMPATIBLE` au démarrage, déclaration de réaction | moyen (règle et vecteurs, champs, un écran) | table de compatibilité signée (médecin chef / biologiste) |
| P0-2 | Implants : lignes au dossier opératoire, lot obligatoire, sortie de stock | grand (nouvelle donnée liée au stock, synchronisation, passerelle pharmacie) | liste des dispositifs implantables (pharmacien) |
| P0-3 | Bornes température et SpO₂ dans `constantes.bornesVitales` (alerte et critique), sortie de `patAnormale` du code, alerte rouge à la feuille de température et à Mon service | moyen (règle et vecteurs `bornes_vitales.json`, deux écrans, migration de la graine) | graine validée par le médecin chef |
| P0-4 | Check-liste : trois temps, comptage conforme au temps 3, refus de « terminer » sinon (urgence tracée) | moyen | arbitrages C-1, C-2 |
| P0-5 | CPA : validité (paramètre), aptitude validée, refus de démarrer sinon (urgence tracée) ; décision « contre-indiqué » | moyen | arbitrage C-2, graine validée par l'anesthésiste |
| P0-6 | Glasgow : chute de N points (paramètre), courbe, alerte réanimation | petit à moyen (règle et vecteurs, un écran) | graine validée par le médecin chef |
| P0-7 | Erratum daté du CRO et du CRH (pièce liée, imprimée à la suite) | petit à moyen | arbitrage C-3 |
| P0-8 | Lit « réservé » ; refus d'un lit occupé en triplet code / motif / geste | petit à moyen (touche la Maternité : coordination avec l'agent en cours) | — |

### P1 — Parcours et passerelles

| Lot | Contenu | Taille |
|---|---|---|
| P1-1 | Admissions : mode d'entrée, motif, statut « en attente de lit », « Attribuer un lit », annulation motivée, bracelet et étiquettes | grand si l'admission sans lit est retenue (modèle, Maternité, statistiques d'occupation), moyen sinon |
| P1-2 | Demande d'examen d'un hospitalisé au panier du séjour (C-4) ; badge « Nouveau résultat » et résultat critique sur Mon service | moyen à grand (caisse M8, facture de sortie, plafond M9, valeurs critiques du labo à définir) |
| P1-3 | Administration : statuts refusé / oublié, suspendre, effet indésirable, commande à la pharmacie interne (dotation), DCI | moyen (passerelle pharmacie, RG-02 et RG-03 inchangées) |
| P1-4 | SSPI et retour en chambre : état « en salle de réveil » de l'intervention, retour au lit tracé | moyen |
| P1-5 | Programmation : report (état), latéralité, matériel, appel du patient (sonorisation existante) | petit à moyen |
| P1-6 | Bons de pansement : fréquence et échéances, réfection validée, photo par la gestion documentaire | moyen |
| P1-7 | Mon service : statut des lits, préparer la sortie, muter / transférer depuis la carte, régime et isolement | moyen (régime et isolement sont des données nouvelles du séjour) |
| P1-8 | Rapport médical : mode de sortie, RDV, lettre de sortie, reprise du CIM-10 du CRO | petit à moyen |

### P2 — Contenu, filtres, actions

| Lot | Contenu | Taille |
|---|---|---|
| P2-1 | Filtres manquants des douze écrans sans filtre et compléments des six autres (liste au § 1) | petit par écran, moyen pour l'ensemble (motif répétitif, un test par écran) |
| P2-2 | Impressions « Enregistrer sous » : check-liste, surveillance, transfusion, Glasgow, administrations (reste du 07/12) | petit par pièce |
| P2-3 | Feuille de température : bilan entrées / sorties, glycémie, EVA, plages | petit à moyen |
| P2-4 | Fiche de surveillance intensive : pas de 15 / 30 min, drains et Redons, cumul sur 24 h | moyen (règle de cumul et vecteurs) |
| P2-5 | CRO structuré en rubriques ; CRA per-op structuré (constantes toutes les 5 min, drogues, intubation, abords) | moyen chacun |
| P2-6 | Feuille de soins : en retard, annulé, reporter motivé, tranche horaire, consignes | petit à moyen |

Ordre conseillé : P0-3 et P0-8 d'abord (ils touchent des règles partagées avec la Maternité et l'accueil, à poser avant que la Maternité ne s'appuie dessus), puis P0-1, P0-4, P0-5 dès les arbitrages rendus. Vérifications à chaque lot : `dart test` (domaine, vecteurs), `flutter test` ciblé sur les écrans touchés (jamais deux suites en parallèle), `npm run banc:cible` dès qu'une collection synchronisée change, cliquets `inventaire-en-dur` et `controle-identite`.

---

## 7. Questions ouvertes

| N° | Question | Qui tranche |
|---|---|---|
| Q1 | Check-liste : trois temps OMS au lieu de deux listes (décision du 25/11/2026), et nouvelle validation de la fiche Q94 ? | Direction, avec le Responsable Bloc Opératoire |
| Q2 | Bloquer la clôture (temps 3 non conforme) et le démarrage (CPA absente, non validée, trop ancienne), avec l'exception d'urgence tracée du consentement ? | Direction, sur avis de l'anesthésiste |
| Q3 | Durée de validité de la CPA (graine 30 jours) | Anesthésiste |
| Q4 | Seuil d'Aldrete de sortie (graine 9/10 déjà en base) | Anesthésiste |
| Q5 | Bornes de la température et de la SpO₂ (spécification : 38,5 °C et 92 % ; code : 36–38 °C et 94 %) ; pouls et FR ; niveaux alerte et critique | Médecin chef |
| Q6 | Glasgow : écart de chute déclenchant l'alerte (graine 2 points), seuil de coma | Médecin chef |
| Q7 | Durée de référence de l'observation (graine 24 h) ; unités et nombre de places | Médecin chef (durée), Direction (unités) |
| Q8 | Table de compatibilité ABO / Rh par produit sanguin, contenu du contrôle ultime, temps de surveillance obligatoires | Médecin chef, avec le biologiste |
| Q9 | Valeurs critiques des analyses qui déclenchent le badge « résultat critique » | Biologiste |
| Q10 | Liste des dispositifs implantables suivis au lot ; sortie de stock au bloc | Pharmacien |
| Q11 | Examens d'un hospitalisé : payés comptant (règle du 16/11, §13.3) ou portés au panier du séjour comme les pansements depuis le 07/12 ? Effet sur le plafond par séjour M9 | Direction, avec le comptable |
| Q12 | Admission sans lit (« en attente de lit ») : retenue ? Effet sur la Maternité et le taux d'occupation | Direction |
| Q13 | Erratum d'un compte rendu validé : pièce liée ou nouveau document (règle du 07/12) ? | Direction |
| Q14 | Bracelet et étiquettes : quel matériel (imprimante, format, code-barres) ? Sans matériel décidé, rien n'est codé | Direction |
| Q15 | SSPI : écran à part ou vue de la feuille d'anesthésie ? | Direction, avec l'anesthésiste |
| Q16 | Régime et isolement du patient hospitalisé : listes de valeurs | Médecin chef |
| Q17 | Commande à la pharmacie depuis l'administration : dotation interne du service ou demande nominative ? | Pharmacien, avec la Direction |

Mesures que l'équipe peut faire elle-même (pas des questions) : ouvrir chaque écran pour confirmer les cases « existe » du § 1 ; vérifier que l'annulation d'une admission passe par l'archivage (RG-14) ; vérifier le rendu de Mon service à la largeur d'une tablette.

---

## 8. Ce que cette analyse ne fait pas

- L'analyse (§ 0 à 7) a été écrite sans modifier de code ; les corrections qui ont suivi, sur accord de la Direction du 08/12/2026, sont au § 9.
- Aucun chiffre nouveau n'est arrêté : les graines citées sont celles de la spécification ou du code, toutes à valider par la personne nommée au § 7.
- Les droits (`rbac.json`) n'appellent aucun changement pour les lots P2 ; les lots P0-1, P0-2, P0-7 et P1-4 pourront demander des gestes réservés (valider le contrôle ultime, tracer un implant, rédiger un erratum, autoriser le retour en chambre), à poser par les fiches de rôle, sans rôle nouveau.

---

## 9. Corrections appliquées le 08/12/2026 et reste à faire

La Direction a validé la démarche le 08/12/2026 et demandé les corrections P0, puis P1, puis le maximum de P2. Les questions ouvertes du § 7 RESTENT ouvertes : chaque valeur concernée est devenue un paramètre daté avec une graine dite en petit « proposé, à valider par … ». Mêmes changements dans les deux installations. Décisions consignées : `DECISIONS-2026-11-21.md`, section « Hospitalisation & Bloc (08/12) ».

### 9.1 Fait

| Lot | Ce qui est fait | Fichiers |
|---|---|---|
| P0-1 Transfusion ABO | Produit (CGR, PFC, plaquettes), groupes ABO / Rh du patient et de la poche, péremption, contrôle ultime ; refus nommés `PRODUIT_REQUIS`, `POCHE_REQUISE`, `GROUPE_NON_RENSEIGNE`, `POCHE_PERIMEE`, `ABO_INCOMPATIBLE`, `RH_INCOMPATIBLE`, `CONTROLE_ULTIME_REQUIS` avant l'écriture ; table `transfusion.compatibilite` (graine : règles usuelles CGR et PFC, Rh négatif pour les CGR ; plaquettes non contrôlées et c'est dit), proposé, à valider par le biologiste et le médecin chef ; filtres produit et incident ; détail | domaine `hospitalisation/hos_securite.dart` ; écran `m3/surv_transfusion.dart` |
| P0-2 Implants (partiel) | « Tracer un implant » au dossier opératoire (désignation, lot obligatoire, quantité ; refus `LOT_IMPLANT_REQUIS`) ; terminer une intervention dont un implant n'a pas de lot est refusé, même en urgence ; implants lus au détail | `hos_securite.dart`, `donnees/bloc_programmation_poste.dart`, `m3/bloc_dossier.dart` |
| P0-3 Bornes température et SpO₂ | `constantes.bornesVitales` connaît `temperature` et `spo2` ; graine complétée (critique dès 38,5 °C et sous 92 %), proposé, à valider par le médecin chef ; une base qui portait la graine précédente reçoit la nouvelle, une valeur réglée par la clinique n'est jamais réécrite ; une constante n'est dite qu'une fois ; colonne « Alerte » et filtre « hors normes / critiques » à la feuille de température ; badge « hors bornes » sur la carte de Mon service | domaine `patients/pat_bornes_vitales.dart` ; `m3/hos_temperature.dart`, `m3/hos_poste_soins.dart` |
| P0-4 Check-liste de sortie (partiel) | Terminer une intervention exige la check-liste de sortie du jour COMPLÈTE (refus `CHECKLIST_SORTIE_ABSENTE`, `COMPTAGE_NON_CONFORME`) ; urgence : signalé, non refusé ; exigence réglable (`bloc.clotureExigeChecklistSortie`, graine oui, proposé, à valider par la Direction et le Responsable Bloc) | `hos_securite.dart`, `bloc_programmation_poste.dart`, écrans de programmation et de dossier |
| P0-5 CPA au démarrage | Démarrer une intervention programmée exige une CPA apte (ou apte avec réserves) et valable (`bloc.cpaValiditeJours`, graine 30 jours, proposé, à valider par l'anesthésiste) ; refus `CPA_ABSENTE`, `CPA_NON_APTE`, `CPA_PERIMEE` ; urgence : signalé ; exigence réglable (`bloc.demarrageExigeCpa`) ; décision « Contre-indiqué » ajoutée ; filtres ASA, décision, validité à la CPA | `hos_securite.dart`, `hospitalisation/bloc_regles.dart`, `m3/bloc_cpa.dart` |
| P0-6 Glasgow | Baisse depuis l'évaluation précédente du même patient (`hospitalisation.glasgowChuteAlerte`, graine 2 points, proposé, à valider par le médecin chef) : alerte critique, tracée sur la fiche, action « Alerter » ; filtre « Évolution » | `hos_securite.dart`, `m3/surv_glasgow.dart` |
| P0-7 Erratum daté | « Ajouter un erratum daté » sur un CRO ou un CRH validé (texte, motif, auteur, instant ; refus `ERRATUM_SUR_BROUILLON`, `ERRATUM_VIDE`, `ERRATUM_SANS_MOTIF`, `ERRATUM_ANONYME`) ; le document validé ne change pas ; errata lus à la fiche et imprimés à la suite | `hos_securite.dart`, `m3/hos_erratum.dart` (nouveau), `m3/bloc_cro.dart`, `m3/surv_rapport.dart` |
| Observation | Durée de référence en paramètre daté (`hospitalisation.observationDureeHeures`, graine 24 h, proposé, à valider par le médecin chef) au lieu de la constante ; filtre de durée (> 6 h, > 12 h, > référence) | `hospitalisation/hos_regles.dart` (`hosDepasse` prend la durée), `m3/hos_observation.dart` |
| P2-1 Filtres | Statut et chirurgien aux CRO ; statut et séjour au CRH ; ASA, décision, validité à la CPA ; produit et incident à la transfusion ; évolution au Glasgow ; durée à l'observation ; hors normes à la feuille de température. `RegistreBloc` accepte des filtres | `m3/bloc_registre.dart` et écrans cités |

Tests ajoutés ou adaptés : `packages/domaine/test/hos_securite_test.dart` et vecteurs `test/vecteurs/hos_securite.json` (compatibilité, Glasgow, transitions du bloc, observation, erratum, bornes) ; `pat_bornes_morbidite_test.dart` (graine complétée, remplacement de la graine précédente) ; `apps/poste/test/m3_bloc_programmation_test.dart`, `mon_service_mere_test.dart` (CPA exigée), `m3_transfusion_test.dart` (groupes saisis, refus `ABO_INCOMPATIBLE`) ; vecteur `bornes_vitales.json` (39,2 °C devient critique ; deux cas ajoutés).

Vérifié le 08/12/2026, dans les deux installations : `dart test` de `hos_securite`, `pat_bornes_morbidite`, `bloc_regles`, `bloc_programmation`, `hos_regles` (tous verts) ; `flutter test -j 1` de `m3_bloc_programmation`, `mon_service_mere`, `m3_transfusion`, `m3_glasgow`, `m3_observation`, `m3_temperature`, `m3_bloc_dossier`, `m3_rapport`, `m3_bloc`, `hos_mat_v2` (144 verts) ; `flutter analyze` des fichiers touchés (informations seulement) ; contrôle d'identité à 0. Non lancés : suite complète du poste, banc de synchronisation (les nouveaux champs voyagent dans des collections existantes), mobile.

### 9.2 Reste à faire

| Lot | Ce qui reste | Pourquoi |
|---|---|---|
| P0-2 | Sortie de stock de l'implant (article du stock, RG-03), liste des dispositifs implantables, registre des implants | attend la liste du pharmacien (Q10) |
| P0-4 | Trois temps OMS | décision du 25/11/2026 (deux check-listes) : à trancher (Q1) |
| P0-8 | État de lit « réservé » ; refus d'un lit occupé en triplet code / motif / geste | touche la Maternité en cours de travail : à poser après sa passe |
| P1-1 | Admissions : mode d'entrée, motif, « en attente de lit », annulation motivée, bracelet et étiquettes | Q12, Q14 |
| P1-2 | Examens d'un hospitalisé au panier du séjour ; badge « résultat critique » | Q11 (Direction, comptable), Q9 (biologiste) |
| P1-3 | Administration : refusé / oublié, suspendre, effet indésirable, commande à la pharmacie, DCI | Q17 |
| P1-4 | SSPI : état de l'intervention, retour au lit tracé | Q15 |
| P1-5 à P1-8 | Report d'intervention, latéralité, matériel, appel du patient ; fréquence des pansements ; Mon service (statut des lits, sortie, mutation) ; CRH (mode de sortie, RDV, lettre) | non commencés |
| P2 | Filtres restants (administrations, soins, pansements, demande d'examen, surveillance, CRA, check-listes) ; impressions (check-liste, surveillance, transfusion, Glasgow, administrations) ; courbe du Glasgow ; surveillance intensive (drains, cumul sur 24 h) ; CRO et CRA structurés | non commencés |
| Code | Les bornes simples de `patAnormale` (36–38 °C, pouls, FR, SpO₂ < 94 %) et les couleurs de la feuille de température restent écrites dans le code ; les unités d'observation et leurs places aussi | à passer au réglage dans un lot suivant (une source) |
