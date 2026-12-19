# Analyse de la rubrique Maternité (08/12/2026)

Sources analysées : **Spécification Maternité, Direction, 08/12/2026** (deux versions remises le même jour : 5 passerelles + 14 écrans ; puis spécification détaillée de quatre écrans : hospitalisation maternité, suites de couches, registre des avortements, soins après avortement), plus les demandes du même jour : « Créer son dossier » (P0), ruban « Maternité », « Demande d'imagerie ». Elles sont mesurées contre l'existant (écrans `apps/poste/lib/modules/m4/`, règles `packages/domaine/lib/src/maternite/`, manifeste adapté, droits, tests) et contre les décisions datées de `docs/prd/DECISIONS-2026-11-21.md`, qui l'emportent en cas de conflit.

Statuts : **DOCUMENTÉ** (porté par la spécification du 08/12/2026), **ARBITRÉ** (une décision datée le tranche, citée), **PROPOSÉ** (ajout de l'équipe, à valider par la personne nommée). État : **existant**, **partiel**, **absent** ; « fait le 08/12 » = posé dans ce lot.

## 1. Mesure de l'existant (avant le lot)

- Module M4 : 15 écrans au registre (`registre_m4.dart`), 14 au manifeste (méga-menu « Maternité, Naissances & Décès »), rangés au ruban « Hospitalisation » depuis le 23/11/2026.
- Lot du 07/12/2026 (`docs/modifications/hospitalisation-maternite-v2-07-12.md`) : passerelles INT-MAT-01 à 03 (admission sur lit de maternité, césarienne liée au bloc sans double forfait, dossier du nouveau-né et registre des naissances, rattachement M9/M10), perdue de vue, dystocie, médecin constatant, constantes de CPN structurées, exports SONU et PTME anonymisé, certificats, verrouillage.
- Lot du 08/12/2026 (autres agents, non défaits) : tableau de bord « Responsable Maternité » fusionné, « Autres soins / tests effectués » aux modales naissance et bébé, modale « Nouveau décès » sur trois lignes, outil « grossesse » au poste de gynécologie (`dpaJours`, vide par défaut).
- Il n'existait AUCUN moyen de créer un dossier patient depuis une liste de la maternité ; ni hospitalisation prénatale dédiée, ni suites de couches, ni registre des avortements, ni SAA, ni demande d'imagerie depuis la maternité.

## 2. P0 — « Créer son dossier » (fait le 08/12)

| Exigence | Statut | Avant | Après |
|---|---|---|---|
| Ligne « Créer son dossier » quand la patiente n'est pas dans la liste (dossier obstétrical et partout où la maternité choisit la parturiente, la mère ou la patiente) | DOCUMENTÉ | absent | **fait** : composant réutilisable du kit (`CreationVolee`, `ChampDef.creation`, `kit/formulaire.dart`) : une ligne au bas du panneau de la liste, hors de la recherche ; posé sur les 12 listes de patiente de M4 (dossier obstétrical, partogramme, CPN, accouchements, naissances/bébé, CPoN, PF, SONU, PTME, soins curatifs, comptes rendus, et les nouveaux écrans) |
| Mêmes règles que « Ouvrir un dossier patient » (code RG-01, doublons) | DOCUMENTÉ | — | **fait** : une seule écriture partagée `ouvrirDossierPatient` (`m1/patients.dart`), utilisée par la page d'ouverture et par la création à la volée ; code proposé et contrôlé (`patRefusCodeSaisi`) ; doublon probable refusé et nommé (`DOUBLON_PROBABLE`, mêmes nom, prénom, date de naissance ; case « Homonyme vérifié » pour passer outre) |
| Sexe féminin prérempli | DOCUMENTÉ | — | **fait** |
| Sélection directe sans perte de saisie | DOCUMENTÉ | — | **fait** : l'option créée s'ajoute au contrôleur du formulaire en cours (`ajouterEtChoisir`) ; la saisie déjà faite est intacte (test) |
| Commande absente sans droit | ARBITRÉ (règle 2 de CLAUDE.md) | — | présente pour l'agent qui écrit sur l'écran de maternité courant (le formulaire n'existe que pour lui). **Écart signalé** : la sage-femme n'a pas l'écriture sur « Ouvrir un dossier patient » dans la matrice engendrée ; la création depuis la maternité la lui ouvre. À confirmer par la Direction |

Limite : la page « Ouvrir un dossier patient » elle-même ne contrôle toujours pas les doublons probables (comportement inchangé, fusion des doublons à l'administrateur) ; l'étendre est à décider.

## 3. Écrans P1 et spécification détaillée (quatre écrans + demande d'imagerie)

| Écran | Existait ? | Ce qui a été créé (08/12) | Critère de recette | Reste |
|---|---|---|---|---|
| Hospitalisation maternité (grossesses pathologiques) `m4-hospitalisation` | **partiel** (admission sur lit depuis le partogramme et les soins curatifs ; plan des lits et sorties de l'Hospitalisation) | Écran sur les admissions EXISTANTES (aucun second système de lits) : plan des lits de maternité (Libre / Occupé / À désinfecter / Hors service, patiente, SA), admission (motif HTA/MAP/infection/autre, gravité, SA, responsable RH), « Attribuer / changer de lit », pancarte (TA, T°, pouls, protéinurie, MAF, BDCF, soin), plan de soins (renvoi aux soins et prescriptions existants, aucune dose), « Transférer en salle de travail », « Autoriser la sortie » avec RDV de CPN ; facture du séjour à « Sorties d'hospitalisation » | **fait et testé** : lit occupé refusé (`LIT_OCCUPE`) ; transfert = lit libéré (à désinfecter + tâche de bionettoyage) + partogramme pré-rempli | filtre « unité » = salle (chambre) ; pancarte sans courbe |
| Suites de couches `m4-suites-couches` | **absent** (seule la surveillance intégrée de 48 h au dossier) | Entrée AUTOMATIQUE à l'enregistrement d'un accouchement ; synthèse (mode, heure, pertes, groupe ; PTME dit « masqué ») ; surveillance (globe, lochies, TA, pouls, T°, périnée, transit, montée laiteuse, mise au sein, soins du bébé, alertes, avis médical) ; « Signaler une complication » (SONU), « Initier la PF post-partum », « Valider le bon de sortie » (ordonnance + RDV CPoN 1) ; durées de séjour en paramètre (72 h voie basse, 5 j césarienne : bornes hautes de la spécification, à valider) | **fait et testé** : bon de sortie bloqué sans vaccins de naissance (`VACCINS_NAISSANCE_MANQUANTS`) ou sur constante CRITIQUE des bornes vitales en vigueur sans avis tracé (`CONSTANTE_CRITIQUE_SANS_AVIS`) | **Fièvre ≥ 38,5 °C non jugée** : le réglage des bornes vitales n'a pas de température ; dit en petit à l'écran (à ajouter au réglage par le médecin chef) |
| Registre des avortements `m4-avortements` | **absent** (seul un compte rendu d'AMIU) | N° d'ordre annuel séquentiel strict (`0001/26`, archivés compris, non modifiable), âge, G/P, SA, type (spontané, provoqué sécurisé/médical, non sécurisé, molaire, GEU), état (complet, incomplet, septique, hémorragique), traitement, complication, issue ; filtres type, tranche d'âge (<18, 18-24, ≥25), état, période ; « Ouvrir la prise en charge SAA », « Déclarer une complication SONU » ; seuil de viabilité en paramètre NON semé (« protocole national 22 à 28 SA », à valider) | **fait et testé** : clôt le dossier obstétrical actif (« Interrompue », motif « Avortement ») et annule les CPN futures | export mensuel : l'export du tableau ; DHIS2/SNIGS « format à fournir » |
| Soins après avortement (SAA) `m4-saa` | **absent** | Fiche liée à une ligne du registre ; stabilisation, antibiotiques, antalgiques, méthode (AMIU, médicamenteuse misoprostol/mifépristone, curetage, expectative) ; anti-D, dépistage IST/VIH ; counseling PF obligatoire avant sortie (`COUNSELING_PF_REQUIS`) ; « Prescrire le protocole » (ordonnances existantes, aucune dose) ; « Enregistrer la méthode PFPA » ; fiche de sortie et counseling (PDF) | **fait et testé** : PF choisie → entrée de planification familiale créée (une seule) ; « Injection anti-D requise » (badge danger, pas de bandeau) si Rhésus négatif | — |
| Demande d'imagerie `m4-demande-imagerie` | **absent** depuis la maternité (le circuit de l'imagerie existe) | Demande d'un examen du CATALOGUE d'imagerie existant (l'échographie obstétricale en fait partie ; sinon l'écran le dit) ; même fonction que l'imagerie (`ouvrirDemandeImagerie`) : demande, facture (cascade de couverture M9/M10), tâche de caisse, tâche d'examen, notification ; examen sans tarif refusé en le nommant (jamais zéro) ; statut LU sur le circuit (demandée, facturée, réalisée, CR validé) ; le compte rendu validé revient au dossier obstétrical (carte « Imagerie demandée par la maternité ») | statut et facture : par le circuit existant | analyses de laboratoire jointes : non branchées (à faire par le circuit des demandes d'analyses) |
| Ruban « Maternité » | **absent** (M4 au ruban « Hospitalisation ») | Étape 11 bis de `adapterManifesteJson` : le module M4 entier (et ses écrans ajoutés) passe au ruban « Maternité », icône `baby`, juste après « Hospitalisation » ; droits inchangés, ruban absent sans écran ouvert | **testé** | — |

Les cinq écrans ajoutés sont déclarés par `DonneesNavigation.ecransAjoutes` (droits DÉRIVÉS d'un écran voisin de M4 : CPN, suivi, accouchements) : `manifeste.json` et `rbac.json` ne sont pas touchés.

## 4. Passerelles et règles de sécurité

| Exigence | Statut | Avant | Après |
|---|---|---|---|
| Hospitalisation (lits) | DOCUMENTÉ ; ARBITRÉ (INT-MAT-01, 07/12) | existant (admission depuis partogramme, soins curatifs) | + écran d'hospitalisation prénatale (§ 3) |
| Bloc : césarienne, pas de double facturation | DOCUMENTÉ ; ARBITRÉ (07/12) | existant (`hosSansDoubleForfait`) | inchangé |
| M9/M10 : rattachement 1 clic du bébé | DOCUMENTÉ | existant (`matRattacherM9`, `matRattacherM10`) | inchangé |
| Caisse M8 : forfait accouchement, facture du séjour, déduction de caution | DOCUMENTÉ | partiel (facture de sortie et caution existent ; déduction AU RÈGLEMENT à la caisse non faite, 07/12) | inchangé — reste |
| Comptabilité analytique « Maternité » (INT-MAT-05) | DOCUMENTÉ | absent | **reste** |
| Médecin obligatoire au décès | DOCUMENTÉ | existant (`CONSTATANT_NON_MEDECIN`) | inchangé |
| Libération du lit au décès | DOCUMENTÉ | existant | inchangé |
| Décès : RDV futurs et dossiers actifs clos | DOCUMENTÉ | absent | **fait** (`matSuitesDeces`) : RDV « Annulé », dossier obstétrical « Clôturée » motif « Décès » ; annulable |
| Décès : catégories, audit SDMR | DOCUMENTÉ | partiel (catégorie en saisie libre) | **fait** : liste (maternel < 42 j, néonatal précoce 0-7 j, tardif 8-28 j, mort-né, autre ; une ancienne saisie libre se relit) ; « À auditer » à la création pour ces catégories, « Marquer audité » |
| PTME anonymisé, accès restreint | DOCUMENTÉ | existant (export sans donnée nominative ; registre derrière les droits de M4) | inchangé ; code confidentiel et masquage par catégorie de données sensibles : **reste** |
| Numérotation stricte du registre des naissances (annuelle) | DOCUMENTÉ | partiel (`NAI-0001`, série continue, non annuelle) | **reste** : changer la série `maternite.naissances` demande la décision du format (les numéros émis ne changent jamais) |
| Création automatique bébés + registre (autant que d'enfants) | DOCUMENTÉ | partiel (deux nouveau-nés au plus : unique ou gémellaire) | inchangé — multiple au-delà de deux : **reste** |
| SONUB/SONUC prérempli si hémorragie > 500 ml ou césarienne | DOCUMENTÉ | absent (seuil 500 ml : aucun paramètre) | **reste** (le seuil serait un paramètre à valider) |
| Un seul dossier obstétrical ACTIF par patiente | DOCUMENTÉ | absent | **fait** (`DOSSIER_OBSTETRICAL_ACTIF`, page et modale) |
| Praticiens lus au personnel RH actif, sans doublon ni sorti | DOCUMENTÉ ; ARBITRÉ (07/12) | existant (`matPraticiens`) | utilisé par tous les nouveaux écrans |

## 5. Les 14 écrans de la spécification

| Écran | État | Fait le 08/12 | Reste |
|---|---|---|---|
| 1 Dossier obstétrical | partiel | « Créer son dossier » ; un seul actif ; états En cours / Accouchée / Interrompue-Avortement / Clôturée ; DPA par la durée RÉGLÉE (`dpaJours`, vide = « non calculée », était 280 j en dur) ; filtres trimestre et référent RH ; carte imagerie | césariennes antérieures, groupe/Rhésus de la patiente avec alerte d'incompatibilité, sérologies structurées, écho T1 comme base de DPA, filtres tranche d'âge et période DPA, actions « Recalculer DPA », « Marquer GHR », « Clôturer », « Référer », synthèse PDF dédiée (l'impression du dossier papier existe) |
| 2 Suivi maternité | existant (perdues de vue, délai paramétrable 30 j proposé, relance tracée) | — | contrôle des 4 KPI exacts de la spécification ; relance SMS par le relais (à vérifier) |
| 3 CPN & carte maternelle | existant (TA structurée, SP/TPI, VAT, envoi en caisse, carte PDF) | « Créer son dossier » | alerte de pré-éclampsie lue sur les bornes vitales (règle `matSuspicionPreEclampsie` posée au domaine, non branchée à l'écran) ; rang CPN1-CPN4+ à vérifier |
| 4 Partogramme | existant (lignes d'alerte/action, dystocie, admission sur lit, clôture vers accouchement) | pré-rempli par le transfert depuis l'hospitalisation | médicaments liés à la pharmacie interne |
| 5 Accouchements | existant | entrée automatique en suites de couches | GATPA/périnée/pertes structurés ; plus de deux enfants ; SONU prérempli ; statut de facturation en colonne |
| 6 Dossier bébé | existant (Apgar, soins, vaccins, M9/M10, autres soins) | — | N° de lot des vaccins ; alerte faible poids < 2500 g (seuil à paramétrer) ; transfert néonatologie |
| 7 CPoN | existant | — | échéancier J1-J3/J6-J8/J7-J14/J42 mère + enfant sur une vue |
| 8 Planification familiale | existant | entrée créée depuis le SAA | déstockage FEFO par lot (07/12 : non branché) ; durée de renouvellement par méthode en paramètre (graine « à valider ») ; carte de RDV PF |
| 9 SONUB/SONUC | existant (10 fonctions, export CSV mensuel) | renvois depuis suites de couches et avortements | fiche de référence ; export PDF |
| 10 PTME | partiel | — | code confidentiel, masquage par catégorie sensible, PCR 6 sem/9/18 mois |
| 11 Soins curatifs & urgences | existant (admettre, facturer) | — | triage rouge/jaune/vert, CIM-10, historique au dossier |
| 12 Comptes rendus | existant (certificats, verrouillage) | — | CR de sortie de suites de couches, lettre de référence ; DHIS2/SNIGS : aucun format documenté → « format à fournir » |
| 13 Registre des naissances | partiel | — | N° d'ordre annuel (voir § 4), mort-né frais/macéré, export annuel |
| 14 Registre des décès | partiel | catégories, audit SDMR, RDV et dossiers clos | — |

## 6. Divergences entre les deux versions du 08/12 et contradictions datées

1. **Écrans P1** : la première version demandait deux écrans (hospitalisation-suites de couches ; registre des avortements & SAA) ; la version détaillée en fait quatre. Union retenue : quatre écrans.
2. **Méthodes d'évacuation** : la première version cite AMIU, misoprostol, curetage ; la détaillée « médicamenteuse (misoprostol/mifépristone) », expectative. Union : « Médicamenteuse (misoprostol / mifépristone) » couvre le misoprostol.
3. **Types d'avortement** : spontané / provoqué (v1) contre cinq types (v2). Retenu : les cinq de la v2 (le provoqué s'y divise).
4. **« Demande d'échographie obstétricale & imagerie »** renommée « Demande d'imagerie » par la Direction le même jour : l'échographie est un examen du catalogue ; aucun catalogue parallèle.
5. **DPA** : la maternité calculait 280 j en dur ; la décision du 08/12 (spécialités) met la durée en paramètre vide. La décision l'emporte : « non calculée » tant que le médecin chef ne l'a pas réglée.
6. **Spécification du 07/12** : « aucun nouvel écran indépendant » ; la demande du 08/12 (plus récente, même Direction) en crée cinq. Retenue : la demande du 08/12.
7. **Signature** : « signature = validation tracée par le praticien RH » ; aucune signature électronique n'a été ajoutée.

## 7. Questions ouvertes

| Question | Qui tranche |
|---|---|
| Durée de référence de la DPA : 280 j (Naegele) ou 287 j ? À régler à la fiche de spécialité (vide aujourd'hui : DPA non calculée partout, y compris à la maternité) | Médecin chef |
| Seuil de viabilité (22 à 28 SA selon le protocole national) | Médecin chef |
| Durées de séjour en suites de couches (proposé : 72 h voie basse, 5 j césarienne) | Sage-femme et médecin chef |
| Borne de température (fièvre 38,5 °C de la spécification) à ajouter au réglage des bornes vitales | Médecin chef |
| La sage-femme peut-elle créer un dossier patient depuis la maternité alors que la matrice ne lui ouvre pas « Ouvrir un dossier patient » ? | Direction |
| Format du N° d'ordre annuel du registre des naissances (les numéros émis ne changent pas) | Direction |
| Seuil d'hémorragie (500 ml) et de faible poids (2500 g) en paramètres | Médecin chef |
| Centre de coût « Maternité » et comptes de l'imputation analytique | Comptable |
| Format DHIS2 / SNIGS des rapports mensuels | Direction (source) |
| Durées de renouvellement des méthodes PF | Sage-femme |
