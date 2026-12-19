# Administration, GED et rapports : vague 2 (Direction, 06/12/2026, source S19)

Mission : mesurer les 18 écrans demandés (administration et ambulances, gestion documentaire, rapports et impression), puis combler les manques. Règles tenues : un refus se nomme (`AdmRefus` : code, motif, geste) ; une commande interdite est absente ; rien ne se supprime (RG-14) ; aucune valeur inventée (durées de conservation, tarifs) ; « la Direction ».

## 1. Relevé (avant les travaux)

| # | Écran | Mesure | Ce qui manquait |
|---|---|---|---|
| 1 | Courriers | PARTIEL | n° chrono, sens, tiers, objet, service, scan : présents. Manquaient : confidentialité, statuts reçu / archivé, geste « imputer », bordereau de transmission, lien au patient, lettre d'orientation. |
| 2 | Réunions | PARTIEL | types, ordre du jour, résolutions, convocation et PV en PDF : présents. Manquaient : participants nominatifs (seul un nombre), plan d'actions. |
| 3 | Événements & notifications | PARTIEL | catégories, case « notifier » : présentes. Manquaient : public cible, diffusion réelle d'une notification interne. |
| 4 | PTA | EXISTE | axes, service, responsable, budget lié, calendrier trimestriel, avancement, adoption, bilan imprimé (lot PTA du 17/11). |
| 5 | Notes de service | ABSENT | seules les deux notes qui pilotent les moteurs (NS 131, NS 132) s'affichaient ; ni rédaction, ni circuit, ni accusé de lecture. |
| 6 | Interventions ambulance | PARTIEL | montant SAISI LIBREMENT, case « facturée » cochée à la main ; ni véhicule, ni compteurs, ni clôture, ni facture. |
| 7 | Répertoire des ambulances | PARTIEL | type (clinique / partenaire), disponibilité, vérification : présents. Manquaient : échéances assurance / visite, état « maintenance », disponibilité suivie par les missions, message et lien vers l'import. |
| 8 | Parc technique | PARTIEL | équipements, périodicité, entretien échu : présents. Manquaient : tickets de panne, coût, carnet d'entretien, lien aux immobilisations. |
| 9 | Validations en attente | PARTIEL | le centre ORIENTE (comptes et liens) ; aucune décision de la Direction ne s'y prenait. |
| 10 | Enquêtes | PARTIEL | modèles, questions, recueil, liens de partage, QR : présents. Pas d'activation / clôture par service, pas d'export CSV dédié (l'export du tableau existe). |
| 11 | Satisfaction | PARTIEL | notes moyennes, recommandation, commentaires, modération : présents. Manquaient : avis par service, réclamations avec action corrective. |
| 12 | Bibliothèque documentaire | PARTIEL | catégories, rattachement, validation, numéro de version affiché. Manquent : gestion des versions, statut en vigueur / en révision / obsolète, droits par rôle, import, téléchargement. |
| 13 | Workflow documentaire | PARTIEL | validation / rejet avec motif, renvoi pour correction, trace. Manque : visa du chef de service AVANT l'approbation de la Direction. |
| 14 | Archivage & conservation | PARTIEL, FAUX | durées LÉGALES INVENTÉES écrites en dur (20 / 10 / 5 ans) ; aucun verrouillage. |
| 15 | Bibliothèque des états | PARTIEL | catalogue par domaine, exécution, PDF, Excel par le tableau. Manquent : favoris, périodicité. |
| 16 | États de la Direction | PARTIEL | points de vente par période et par axe, PDF. Manquaient : encaissements comparés, encours et rejets des assurances, masse salariale, fréquentation, stock, satisfaction, N-1, rapport de gestion. |
| 17 | Générateur de rapports | PARTIEL | rapport rédigé à partir de modèles (sections, texte riche, copie figée). Pas de générateur de requêtes (source, colonnes, filtres, regroupements, calculs). |
| 18 | Historique des éditions | PARTIEL, FAUX | complété par SOIXANTE LIGNES INVENTÉES (graine 3221, état tiré au hasard) ; seule « Archiver » à l'aperçu était tracée. |

## 2. Fait

- **Domaine** (`packages/domaine/lib/src/administration/adm_v2.dart`, exporté par `adm_regles.dart` ; tests `test/adm_v2_test.dart`) : statuts et imputation du courrier, confidentialité, lettre d'orientation ; participants et plan d'actions ; diffusion d'une notification ; circuit des notes de service et accusé de lecture ; compteurs, véhicule, tarif et facturation des missions ; échéances du répertoire ; carnet d'entretien ; réclamations et avis par service ; conservation GED par paramètre et versement ; synthèse N / N-1 de la Direction ; éditions lues au journal. Disponibilité « En maintenance » ajoutée au répertoire (`adm_regles.dart`). Deux séries de numérotation (`adm.notes-service` NS-AAAA-NNN, `qualite.reclamations` REC-AAAA-NNNN). Deux paramètres (`definitions.dart`) : `ged.conservationParCategorie` (texte, semé VIDE) et `administration.joursAlerteEcheanceAmbulance` (30, à valider).
- **1 Courriers** : statut reçu / en cours / traité / archivé (l'ancien champ `traitement` reste tenu) ; confidentialité ; patient concerné (courrier médical, objet et scan masqués à qui ne tient pas le registre) ; « Imputer » (service, agent, consigne, historique) ; « Marquer traité », « Classer aux archives » ; bordereau de transmission et lettre d'orientation en PDF.
- **2 Réunions** : participants choisis au personnel (le nombre en découle), plan d'actions (action, responsable, échéance, état, retard signalé), repris au PV PDF.
- **3 Événements** : public cible (tout le personnel ou un rôle), « Diffuser une notification interne » (cloche des postes, trace, annulable).
- **5 Notes de service** : registre `notesService` : brouillon → soumise → publiée (signée par la Direction, geste `valider_ref_direction`) ou renvoyée avec motif → archivée ; notification à la publication ; accusé de lecture nominatif, suivi lus / non lus ; PDF (filigrane PROJET avant publication). Les notes NS 131 / 132 restent affichées dessous.
- **6 Missions d'ambulance** : type de course, véhicule du répertoire (refusé s'il est en maintenance, indisponible ou déjà engagé), équipage lu au personnel, compteurs au départ et au retour ; « Clôturer la mission » (refus si le retour est inférieur au départ) ; « Facturer à la caisse » : pièce émise par le moteur UNIQUE (`emettrePiece`, M2) au tarif EN VIGUEUR (forfait + km × prix au km, paramètres datés « à valider ») — plus aucun montant saisi ; « Imputer au personnel » (gratuit, hors comptabilité, valeur au tarif tracée) ; fiche de mission PDF.
- **7 Répertoire** : immatriculation, échéances assurance / visite (alerte paramétrée), état « En maintenance » ; la disponibilité suit les missions (en course au départ, disponible à la clôture) ; catalogue vide : message et « Ouvrir les importations ».
- **8 Parc technique** : carnet d'entretien (maintenance préventive, ticket de panne ouvert / en cours / résolu, réparation, coût cumulé, entrées sans coût dites), l'équipement passe en panne et revient en service par les tickets ; lien en lecture au registre des immobilisations ; carnet d'entretien PDF.
- **9 Validations en attente** : « Décisions de la Direction en attente », corbeille UNIQUE qui lit les demandes des modules : congés et ordres de mission (approuver / rejeter par `PlanningRhPoste.trancher`, refus nommés du module), notes de service soumises (publier / renvoyer avec motif) ; bons de besoins à l'étape « Validation Direction » et bons de commande en attente : lus, ouverts à leur écran (voir § 4).
- **11 Satisfaction** : onglet « Réclamations » (`reclamations`) : saisie par service, traitement, clôture refusée sans action corrective, fiche PDF ; avis par service (réclamations, note moyenne des réponses qui portent un service).
- **14 Archivage** : plus aucune durée en dur ; durée par catégorie lue au paramètre, « Durée à valider » dite à l'écran tant qu'elle n'est pas réglée (aucune échéance calculée) ; « Verser aux archives » : document approuvé seulement, verrouillage DÉFINITIF (ni modification ni archivage) ; « échue » signale, ne supprime rien ; bordereau repris.
- **16 États de la Direction** : synthèse de gestion de la période comparée à la même période N-1 (chiffre d'affaires imputé, encaissements, encours et taux de rejet des assurances, masse salariale et sa part des recettes, consultations, valeur du stock au PAMP, satisfaction ; « non calculable » n'est jamais zéro), fréquentation par service, rapport de gestion PDF, export Excel par le tableau. Aucun « DA » affiché.
- **18 Historique des éditions** : les soixante lignes inventées sont retirées ; seul le journal d'audit est lu (`admEditionsDuJournal`) avec rôle, état, filtres, format ; « Enregistrer en PDF » est désormais tracé (action « Export ») comme « Archiver » (`impression/apercu.dart`) ; export PDF du journal.

## 3. Reste

Les points 10, 12, 13, 15, 17 et le jeu d'import du point 7 sont faits par la vague 3 (§ 7 ci-dessous) ; ~~ce qui suit est la liste d'avant la vague 3~~ :

- ~~**10 Enquêtes** : activation / clôture par service et export CSV propre ; non faits (l'export du tableau existe).~~ Fait (§ 7).
- ~~**12 Bibliothèque** : versions, statut en vigueur / en révision / obsolète, droits par rôle, import et téléchargement « Enregistrer sous » ; non faits (demande le branchement au service des fichiers de la mère).~~ Fait (§ 7).
- ~~**13 Workflow** : visa du chef de service avant la Direction ; non fait.~~ Fait (§ 7).
- ~~**15 Bibliothèque des états** : favoris et périodicité ; non faits.~~ Fait (§ 7).
- ~~**17 Générateur** : générateur de requêtes (source, colonnes, filtres, regroupements, calculs, modèle sauvegardé) ; non fait.~~ Fait (§ 7).
- **7** : le jeu d'import des ambulances existe au domaine (§ 7) ; son ÉCRAN d'import (`imp-ambulances`) attend les hunks hors zone du § 7.4.
- **Synchronisation** : les nouvelles collections `notesService` et `reclamations` vivent au poste et se sauvegardent ; elles ne voyagent pas encore (hunk § 4). Idem pour celles de la vague 3 (§ 7.4).

## 4. Hunks hors zone (décrits, non appliqués)

- `apps/poste/lib/sync/pont_activite.dart` : ajouter `'notesService'` et `'reclamations'` à `collectionsActivite` (fusion champ à champ, jamais vers un téléphone).
- `apps/poste/lib/donnees/magasin.dart` : `_modules` : `'notesService': 'M13'`, `'reclamations': 'M13'` (libellé du module au journal).
- `packages/domaine/lib/src/configuration/cfb_donnees.dart` : `cfbActiviteHorsJeu` : `'notesService'`, `'reclamations'` (vidage et archivage du jeu de démonstration).
- **Achats (M7)** : exposer `arbitrerBesoin(ContexteEcran, Fiche, Arbitrage, motif)` depuis `_envoyer` de `m7/besoins_expression.dart` (l. 570-614 : dépôt fileul, mise à jour, notifications) et `validerCommande(ContexteEcran, Fiche)` depuis `_valider` de `m7/besoins_commandes.dart` (l. 289-317) ; la corbeille les appellera au lieu d'« Ouvrir ».
- **Créances (M9)** : la perte au-delà du seuil n'a pas d'état « en attente de la Direction » : elle est refusée sur-le-champ (`assIssuePasserEnPerte`, `PERTE_AU_DELA_DU_PLAFOND`). Il faut un état `perteDemandee` sur le rejet, puis la corbeille appellera `prendreIssueRejet(issue: 'perte')` sous le geste `valider_ref_direction`.
- **Paie (M11)** : les avances naissent accordées (`statutAvance: en_cours`) ; une validation de la Direction demande un état `a_valider` et une fonction de décision.
- **Caisse (M8)** : aucun avoir « exceptionnel » n'attend la Direction ; les demandes de remboursement relèvent du superviseur de caisse (`_decider`, `m8/remboursements.dart`).
- **M10** : l'état des soins du personnel peut lire les missions d'ambulance `imputation: 'personnel'` (`valeurAuTarif`, `agentImpute`).
- **Pharmacie (M6), clone de l'autre installation** : `m6/mvt_inventaire_feuille.dart` l. 223 « magasinier, pharmacien et DA » → « magasinier, pharmacien et la Direction ».
- **RH, clone** : `rh/fiche_equipe.dart` l. 205 « (la DA ou l’administrateur) » → « (la Direction ou l’administrateur) ». `rh/fiche_poste_graine.dart` cite les descriptions de poste d'origine (« Directrice Administrative (DA) ») : citation de document, laissée à l'arbitrage.

## 5. « DA » dans le clone de l'autre installation

Remplacé par « la Direction » (textes affichés) : `m12/cpe_liasse_import.dart`, `m14/securite_utilisateurs.dart`, `pil/pil_direction.dart`, `reglages_poste.dart`, `sync/service_circuit_achats.dart`, `mobile/lib/ui/appairage.dart`, domaine `cpc_donnees.dart`, `cpd_parametres_aib.dart`, `documents_fiscaux_import.dart` (2), `facture_tiers_payeur.dart`, `facture_tiers_suite.dart`, `facture_tiers_synchro.dart`, `pil_stats_rh.dart`, `qual_validations.dart`, `tba_regles.dart` ; tests alignés (`cfg_poste_test.dart`, `dash_rh_test.dart`). Gardés : les segments de numéro (« DG/DA », « DM/DA » des certificats et des types de pièce), les références de notes de service (« NS 131/07/DM/DA/… »), les commentaires de code, les noms d'acteurs des tests.

## 6. Vérifications (dépôt public, 06/12/2026, sous verrou)

- `dart test test/adm_v2_test.dart` : 12 tests passés ; avec `adm_regles_test.dart` : 48 passés ; `numerotation_test.dart` + `adm_regles_test.dart` : 219 passés (preuves des séries `adm.notes-service` et `qualite.reclamations` ajoutées).
- `flutter analyze lib/modules/m13 lib/modules/ged lib/modules/rap lib/impression/apercu.dart test/admin_ged_rap_v2_test.dart` : aucune erreur (avertissements de dépréciation de `material.dart` communs à tout le poste).
- `flutter test test/admin_ged_rap_v2_test.dart test/ged_test.dart test/rap_test.dart` : 55 passés. `m13_test.dart` et `qualite_m13_test.dart` : passés. `parite_ecrans_test.dart` : un seul écart, `m6-inventaire-feuille` (pharmacie, hors zone).
- Tests adaptés aux écarts voulus : `m13_test` (statut, confidentialité, public cible ignorés à la comparaison ; création d'intervention sans montant), `ged_test` (durées par paramètre réglé au banc ; cas des bornes recalculé par catégorie ; la durée ne se saisit plus par document), `rap_test` (historique sans lignes inventées ; KPI de la Direction lus dans la grille).
- `controle-identite.mjs` : 0. Cliquet des valeurs en dur : conforme.
- Non vérifié : suites complètes, autre installation (compilation et tests non lancés), synchronisation des deux nouvelles collections (hunk non appliqué).

## 7. Vague 3 (Direction, 06/12/2026) : ce qui restait

### 7.1 Domaine

- `packages/domaine/lib/src/administration/adm_v3.dart` (exporté par `adm_regles.dart` ; tests `test/adm_v3_test.dart`, 15 tests) : campagne d'enquête (brouillon → active → clôturée, terminale ; une enquête d'avant la vague 3 est « active »), réponse papier (feuillet obligatoire et unique, date non future, canal `Questionnaire papier`), réponse portant le SERVICE de l'enquête, score moyen (« non calculable » sans note, jamais zéro), export CSV dédié, scores par service ; statut documentaire (en vigueur / en révision / obsolète, dérivé de la validation pour l'existant), nouvelle version (la précédente conservée, fichier compris), obsolescence motivée, droits de lecture par rôle ; circuit rédaction → visa du chef de service DÉSIGNÉ → approbation de la Direction → publication, renvoi commenté, visas horodatés ; favoris et réglage des états (« À régler » sans réglage : aucune périodicité inventée) ; moteur du générateur de requêtes (sources, colonnes, filtres ET, regroupement, somme / moyenne / comptage, CSV, modèle).
- `adm_import_ambulances.dart` : `jeuAmbulances` (écran `imp-ambulances`), joué entier par le moteur d'import commun (modèle, contrôle, exécution, annulation refusée sous une mission) : immatriculation unique (fichier et répertoire), numéro absent = fiche « à compléter » (jamais inventé), disponibilité vide = « indisponible ».
- `doc_regles.dart` : famille `ged` (PDF, JPEG, PNG, Word DOCX, Excel XLSX reconnus sur leurs OCTETS — archive OOXML « word/ » ou « xl/ ») ; noms normalisés `.docx` / `.xlsx` admis par la mère. Les autres familles ne changent pas.
- Série `ged.documents` (DOC-AAAA-NNNNN, même format que les documents du jeu), preuve dans `numerotation_test.dart`.

### 7.2 Poste

- **10 Enquêtes** (`m13/qual_enquetes.dart`) : service de la campagne au modèle ; un nouveau modèle naît en brouillon ; « Activer » / « Clôturer » (absents quand la règle refuse) ; « Recueillir » absent hors campagne active ; « Saisir un questionnaire papier » ; « Exporter les réponses (CSV) » (« Enregistrer sous », journalisé, sous le geste d'export) ; colonnes Service, Campagne, Score moyen EN FIN de ligne. La satisfaction (`qual_satisfaction.dart`) affiche le score moyen des enquêtes par service ; les réponses portant un service alimentent aussi les avis par service des réclamations.
- **12 Bibliothèque** (`ged/ged_bibliotheque.dart`, `ged/ged_v3.dart`) : « Rédiger un document » (titre, catégorie, service, chef de service choisi au personnel, rôles admis à lire choisis parmi ceux que la MATRICE ouvre à la bibliothèque) ; un document réservé est ABSENT pour les autres rôles (le gestionnaire voit tout) ; statut en fin de ligne et filtre ; « Nouvelle version », « Droits de lecture », « Rendre obsolète » ; au tiroir : fichier par le service des scans (famille `ged`, code de rangement `GED`, `apps/poste/lib/documents/service_fichiers.dart`), aperçu, « Enregistrer sous… » (`choisirFichierTelechargement`, aussi pour une version conservée), versions conservées, historique des visas.
- **13 Workflow** (`ged/ged_workflow.dart`) : tableau « Circuit de rédaction » (affiché quand un document y est) : « Soumettre au visa », « Viser » (au seul chef désigné, nom comparé sans casse), « Approuver et publier » (geste `valider_ref_direction`), « Renvoyer pour correction » (commentaire obligatoire), historique des visas. Un document du circuit n'entre plus dans la file de validation directe de la maquette.
- **15 Bibliothèque des états** (`rap/rap_bibliotheque.dart`, `rap/rap_favoris.dart`) : étoile par état (collection `favorisEtats`, par utilisateur ; retirer = archiver), « Mes états favoris » (tableau exportable PDF / Excel, « Exécuter » ouvre l'écran producteur où l'état se prévisualise, s'imprime et s'exporte), périodicité recommandée et format réglés par qui écrit sur l'écran (`reglagesEtats`).
- **17 Générateur** (`rap/rap_generateur.dart`, `rap/rap_requetes.dart`) : carte « Générateur de requêtes » sous le rapport rédigé : sources ABSENTES quand leur écran producteur est fermé au profil (factures et actes : `m8-factures`, consultations : `m2-consultations`, stocks : `m6-produits`, personnel : `m10-personnel`, sans rémunération ni coordonnées), colonnes, filtres, regroupement, calculs, exécution sur les fiches actives, CSV / Excel / PDF, modèles par auteur (`modelesRequetes`).

### 7.3 Vérifications (dépôt public, 06-07/12/2026, sous verrou)

- `dart test test/adm_v3_test.dart test/numerotation_test.dart test/adm_v2_test.dart test/doc_*_test.dart` : 259 passés. Autre installation : `adm_v3_test` + `numerotation_test` + `doc_regles_test` : 221 passés.
- `flutter test` `admin_ged_rap_v3_test` (7 tests), `admin_ged_rap_v2_test`, `ged_test`, `rap_test`, `m13_test`, `qualite_m13_test` : 137 passés, 1 échec (`qualite_m13_test` : en-têtes des enquêtes) corrigé (colonnes en fin de ligne, test aligné), puis `qualite_m13_test` + `admin_ged_rap_v3_test` + `m13_test` : 83 passés. `parite_ecrans_test` : un seul écart, `m6-inventaire-feuille` (pharmacie, hors zone, déjà relevé).
- `flutter analyze` (ged, rap, m13, service_fichiers, test v3) : aucune erreur ; un avertissement antérieur (`qual_enquetes.dart`, `r!` du pied de modale). `dart analyze` (administration, documents, test v3) : aucun problème.
- `controle-identite.mjs` : 0. Cliquet A, B, C, D, E, G, H : conforme.
- Non vérifié : suites complètes ; widgets de l'autre installation ; dépôt réel d'un DOCX / XLSX chez une mère (contrôle prouvé au domaine seulement) ; synchronisation des nouvelles collections.

### 7.4 Hunks hors zone (décrits, non appliqués)

- **Écran d'import des ambulances** : `packages/domaine/lib/src/import/jeux_import.dart`, liste `jeuxImport` : ajouter `jeuAmbulances` (import `../administration/adm_import_ambulances.dart`) ; `apps/poste/lib/core/donnees_navigation.dart` : `ecransAjoutes` `'imp-ambulances': 'imp-courriers'` (droits du jeu des courriers) et `_fichesAjoutees` `'imp-ambulances': (label: 'Importation du répertoire des ambulances', icone: 'file-up', apres: null)` ; `apps/poste/test/imp_ecrans_test.dart` : 28 → 29 jeux ; le bouton « Ouvrir les importations » du répertoire peut alors viser `imp-ambulances`.
- **Synchronisation** des collections de la vague 3 : `pont_activite.dart` `collectionsActivite` : ajouter `'reglagesEtats'`, `'modelesRequetes'` (les favoris `favorisEtats` peuvent rester propres au poste) ; `magasin.dart` `_modules` : `'favorisEtats': 'RAP'`, `'reglagesEtats': 'RAP'`, `'modelesRequetes': 'RAP'` ; `cfb_donnees.dart` `cfbActiviteHorsJeu` : les trois mêmes.
- **Autre installation, textes « DA »** : `m6/mvt_inventaire_feuille.dart` (désormais l. 233) « Pièce signée magasinier, pharmacien et DA » → « Pièce signée magasinier, pharmacien et la Direction ». `rh/fiche_equipe.dart` n'existe plus dans le clone ; aucun autre « DA » AFFICHÉ trouvé (restent des commentaires : `service_installation.dart`, `tarifs_poste.dart`, `pil_gestion.dart`, `donnees_navigation.dart`).
