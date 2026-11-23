# Programmation du bloc opératoire et poste de soins par service (23/11/2026)

Branche `tr-w2`. Réponse de la Direction : OUI aux modules hospitaliers courants (voir `analyse-modules-hospitaliers-23-11.md`, qui supposait sans avoir ouvert d'écran). Deux chantiers : (1) la programmation du bloc, (2) le poste de soins par service.

## Ce que l'analyse supposait, relu au code

| Supposé | Constaté | Conséquence |
|---|---|---|
| « Consentement éclairé » existe comme type de la GED | Vrai : `patTypesDocument` et `docCategoriesDesTypes` (catégorie sensible `notes_consultation`). Mais la GED (`documentsPatient`) range des FICHIERS déposés | Le consentement électronique garde `typeDocument: Consentement éclairé` et applique les mêmes catégories sensibles à sa lecture ; il n'est PAS copié dans la GED (pas de fichier à déposer). Test : `blocTypeConsentementDansGed` |
| `m3-cpa`, `m3-bloc-checklist`, `m3-bloc-cro` existent | Vrai, mais ces fiches ne portent que le patient et une date, aucun lien vers une intervention | Le dossier opératoire les rattache par `interventionId` s'il existe, sinon par patient et date (règle écrite et testée) ; aucune fiche existante n'est modifiée |
| Il faut une vue « mon service » | Il n'existait aucune notion de service d'hospitalisation autre que l'AILE du plan des chambres (`HosChambre.aile`) | Service = aile de la chambre de l'admission |
| Ordres médicaux, soins, administrations existent | Vrai : file `taches` de type `acte` (feuille de soins), `soins` (planifié/réalisé), `prescriptions` + `administrations` (relais salle de soins / hospitalisation) | La vue les LIT ; exécuter et administrer passent par les gestes existants (rendus publics) |
| Le mobile est conçu pour téléphone | Vrai ; ses écrans sont décrits par des profils (`mobEcransDuProfil`) et reliés à la matrice par `mobEcransManifeste`, son manifeste est la graine engendrée | Écran mobile non fait (voir « Pas fait ») |

## 1. Programmation du bloc (module M3, ruban Hospitalisation)

Trois écrans, ajoutés par `DonneesNavigation.adapterManifeste` (le manifeste engendré n'est pas touché), rangés dans la rangée M3 « Hospitalisation » et recevant les droits de la consultation pré-anesthésique (`m3-cpa`) :

- `m3-bloc-programmation` « Programmation du bloc » (avant la CPA) : onglets Programme, Salles, Occupation des salles, Textes de consentement ;
- `m3-bloc-dossier` « Dossier opératoire » (après les check-listes) ;
- `m3-poste-soins` « Mon service (poste de soins) » (voir 2).

**Règles (domaine, `bloc_programmation.dart`)** : salle et personne jamais sur deux interventions qui se chevauchent (`SALLE_OCCUPEE`, `PERSONNE_OCCUPEE`, avec l'intervention en cause ; fin = début est permis ; une annulée libère) ; équipe avec au moins un chirurgien (`EQUIPE_SANS_OPERATEUR`), une personne un seul poste ; durée > 0 ; créneau d'ouverture de la salle (`SALLE_HORS_CRENEAU`) ; états programmée, en cours, terminée, annulée (motif obligatoire, `INTERVENTION_FIGEE` ensuite, garde refaite à l'écriture) ; taux d'occupation = minutes d'intervention ramenées à la plage / minutes d'ouverture, « non calculable » (jamais zéro) sans plage ; après synchronisation, `blocConflitsExistants` signale les chevauchements nés hors ligne (la mère ne perd aucune fiche, l'écran les dit).

**Urgence** : une intervention urgente n'attend ni le créneau ni le consentement ; c'est signalé, jamais refusé (même doctrine que « sans CPA »).

**Consentement électronique** : texte en base (`textesConsentementBloc`, versionné par date, un texte propre à l'acte l'emporte sur le général) ; le logiciel n'en fournit AUCUN (rien d'inventé : texte à rédiger et faire valider par le médecin responsable) ; signature par le patient ou son représentant (nom, qualité, lien obligatoire pour un représentant, date) ; empreinte SHA-256 du texte lu, de l'intervention et du signataire, recalculée (`blocConsentementIntegre`) ; pièce signée figée par garde d'écriture, révocation motivée et gardée ; texte déjà signé non réécrit. Démarrer une intervention exige un consentement valable (sauf urgence).

**Dossier opératoire unifié** : pré (consentement, CPA), per (check-liste d'entrée, compte rendu d'anesthésie, check-liste de sortie), post (compte rendu opératoire) ; une étape manquante est signalée, jamais bloquante ; chaque étape ouvre l'écran existant.

**Droits (gestes réservés réglables, identifiants nouveaux, rien renommé)** : `bloc_programmer` (chirurgien, surveillant, administrateur), `bloc_annuler` (chirurgien, surveillant, Direction, administrateur), `bloc_signer_consentement` (chirurgien, anesthésiste, médecin, infirmier). **Origines PROPOSÉES, à valider par la Direction** ; une fiche de rôle accorde ou retire. Les commandes sont ABSENTES sans le droit, et le droit est refait par le moteur (`BlocProgrammationPoste`). Démarrer et terminer suivent le droit d'écrire l'écran.

**Données** : collections `sallesBloc`, `interventionsBloc`, `consentementsBloc`, `textesConsentementBloc` (M3). Salles et textes sont de la configuration de l'établissement (jamais vidés avec le jeu : `cfbConfigurationOrganisation`) ; interventions et consentements sont de l'activité (vidage et archivage du jeu : `cfbActiviteHorsJeu`). Séries `INT-AAAA-NNNN`, `CSE-AAAA-NNNN`. Aucune suppression physique (RG-14).

**Synchronisation** : famille A (mère Dart, banc Node, pont du poste), identifiants préfixés du poste (`blocCollectionsAPrefixe`, car une intervention désigne sa salle par identifiant) ; JAMAIS vers un téléphone (`collectionsBlocJamaisMobile`, RG-13). Banc : scénario `BLC1`.

## 2. Poste de soins par service (« Mon service »)

Domaine `hos_poste_soins.dart` (8 cas) : `hosPosteSoins` rend, par patient hospitalisé EN COURS, le service (aile), la dernière constante, les soins planifiés, les ordres à exécuter, les traitements à administrer (règle du relais `hosSoinsDuSecteur`) et les alertes nommées : `CONSTANTES_ABSENTES`, `SOIN_EN_RETARD`, `ORDRE_URGENT`, `TRAITEMENT_NON_REGLE`. **Aucune donnée dupliquée** : lecture seule des collections existantes. **Aucun seuil clinique** : une constante n'est jamais jugée anormale (aucune borne arrêtée) ; son ancienneté est dite.

Écran `m3-poste-soins` : filtres service, salle (chambre), « Mes patients » (infirmier assigné à l'admission) ; indicateurs ; une carte par patient. « Fait » appelle `EcranSoins.soinFait` et « Administrer » `EcranAdministrations.dialogueAdministrer` (rendus publics, mêmes refus nommés : l'infirmier seul exécute). **Tablette** : cartes sur 1, 2 ou 3 colonnes selon la largeur, cibles tactiles d'au moins 48 px (testées), commandes d'exécution absentes en lecture seule. Garde « hospitalisation_soins » comme les écrans voisins.

## Preuves

Domaine : `bloc_programmation_test` (22), `hos_poste_soins_test` (8), cliquet rôles (+11 sites, motif écrit), gestes, numérotation ; suite domaine complète verte. Poste : `m3_bloc_programmation_test` (19 : magasin, gestes, gardes, écrans, tablette), `bloc_sync_poste_test` (vraie mère Dart, deux fileuls) ; parité et ruban mis à jour (écart daté : trois écrans de la cible, rangée M3 = 20 + 3). Banc Node `BLC1` et `FTR2` verts. Cliquets `controle-identite` (0) et `inventaire-en-dur` conformes ; rbac (22) vert ; `flutter analyze` : aucune erreur.

## Pas fait / limites

- **Écran mobile « Mon service » : NON FAIT.** Le mobile décrit ses écrans par profil (`mobEcransDuProfil`, données engendrées de la maquette) et les relie à la matrice par `mobEcransManifeste` ; son manifeste de droits est la graine engendrée, qui ignore les écrans ajoutés par le poste. Il faut donc : étendre ces données et la liaison de droits côté domaine, décider quelles collections (admissions, soins, ordres, prescriptions) la mère livre au téléphone (aujourd'hui rien de la programmation ne part, volontairement), puis l'écran. `hosPosteSoins` est en Dart pur et prêt à servir le mobile.
- Équipe : un chirurgien, un anesthésiste, un instrumentiste, un infirmier de bloc par intervention dans l'écran (le domaine accepte plusieurs personnes par poste). Les congés et le planning de garde ne sont pas consultés pour la disponibilité (seules les interventions le sont).
- Deux postes hors ligne peuvent programmer la même salle : la mère ne refuse pas, l'écran signale le conflit (comme les autres fiches de famille A).
- Pas d'impression du consentement ni de rattachement dans la GED par fichier ; pas de saisie manuscrite (signature = nom, date, empreinte, comme demandé).
- `banc:dart` et `banc:cible` non lancés (binaire `mere_bundle` non construit) ; `banc:sync` complet interrompu par un scénario antérieur (R18, délai de 150 s dépassé, étranger à ce chantier) : seuls `BLC1` et `FTR2` ont été relancés seuls. PostgreSQL, charge et suite complète du poste (~25 min) non lancées ; manuels PDF non régénérés.
- Le jeu de démonstration n'est pas régénéré : aucune salle, aucun texte de consentement n'est semé.

## Décisions à prendre

1. Origines des trois gestes (proposées ci-dessus).
2. Démarrer sans consentement : refus (sauf urgence) comme codé, ou simple signalement comme la check-liste ?
3. Texte(s) de consentement : à rédiger et valider par le médecin responsable (aucun n'est fourni).
4. Seuil d'ancienneté des constantes (alerte) : à fixer par la Direction si souhaité (aucun n'est supposé).
5. Mobile « Mon service » : périmètre de données livrées au téléphone et profils concernés.
