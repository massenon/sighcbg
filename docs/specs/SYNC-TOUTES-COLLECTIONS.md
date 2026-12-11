# Synchronisation de TOUTES les collections du poste

> Décision de l’utilisateur du 10/12/2026 (« tout synchroniser »). Source unique : `packages/domaine/lib/src/sync/tout_synchroniser.dart`. Lue par le pont du poste (`collectionsActivite`, `collectionsAjoutSeul`), par la configuration diffusée (`collectionsConfiguration`), par la table des familles de la mère (`familles`) et par son exclusion des téléphones. Cliquet : `apps/poste/test/tout_synchroniser_poste_test.dart` (une collection du poste déclarée nulle part fait échouer le test).

## Familles

| Famille | Sens | Règle |
|---|---|---|
| A — fiche descriptive | dans les deux sens | fusion par champ à trois voies au poste ; à la mère, champ modifié des deux côtés : première valeur gardée, seconde **conflit consigné** (`conflits`, statut `fusionnee`) |
| B — journal | dans les deux sens | ajout seul : seconde création `fiche_existe`, modification `journal_immuable` |
| R — référentiel | mère → postes | la mère seule écrit ; publiée avec la configuration ; le fileul refuse l’écriture locale (« réglé sur la mère ») |
| A + numérotation de registre | dans les deux sens | numéro provisoire au poste rattaché, rang définitif attribué par la mère, adopté par le flux |

**Aucune** collection de ce tableau ne part vers un téléphone (`syncV3JamaisMobile`, posée au chemin de lecture du mobile de la mère), sauf `chambres` qui y allait déjà (« Mon service » lit le plan des chambres, règle existante). Toutes voyagent **chiffrées** vers le relais, comme le reste, et restent filtrées par les droits à l’affichage. Colonne « Sensible » : PTME, maternité nominative, transfusion, paie, journal fiscal…

Écart motivé à la consigne « ajout seul pour les registres et comptes rendus » : ces fiches se créent en brouillon puis se complètent ou se valident **sur la même fiche** (relevé du code : chacune est modifiée par son écran). En famille B, la mère refuserait la validation (`journal_immuable`) et le pont n’enverrait plus rien après la création. Elles sont donc en A (aucune perte : champ à champ ; tout conflit consigné) ; seul le journal fiscal, inaltérable par sa garde, est en B.

## Tableau collection → famille → règle

| Domaine | Collection | Famille | Règle | Sensible | Téléphone |
|---|---|---|---|---|---|
| Maternité | `grossesses` | A | Fusion par champ à trois voies au poste ; à la mère, champ modifié des deux côtés : première valeur gardée, seconde **conflit consigné** | oui | jamais |
| Maternité | `accouchements` | A | Fusion par champ ; **numéro de registre** : provisoire au poste rattaché, rang définitif attribué par la mère à la création, doublon définitif consigné et marqué — `reference` (série `maternite.accouchements`) | oui | jamais |
| Maternité | `naissances` | A | Fusion par champ ; **numéro de registre** : provisoire au poste rattaché, rang définitif attribué par la mère à la création, doublon définitif consigné et marqué — `reference` (série `maternite.naissances`) et `numeroOrdre` (N° d’ordre annuel, format de la clinique) | oui | jamais |
| Maternité | `partogrammes` | A | Fusion par champ à trois voies au poste ; à la mère, champ modifié des deux côtés : première valeur gardée, seconde **conflit consigné** |  | jamais |
| Maternité | `dossiersObstetricaux` | A | Fusion par champ à trois voies au poste ; à la mère, champ modifié des deux côtés : première valeur gardée, seconde **conflit consigné** | oui | jamais |
| Maternité | `planificationFamiliale` | A | Fusion par champ à trois voies au poste ; à la mère, champ modifié des deux côtés : première valeur gardée, seconde **conflit consigné** | oui | jamais |
| Maternité | `registreSONU` | A | Fusion par champ ; **numéro de registre** : provisoire au poste rattaché, rang définitif attribué par la mère à la création, doublon définitif consigné et marqué — `reference` (série `maternite.sonu`) |  | jamais |
| Maternité | `ptme` | A | Fusion par champ à trois voies au poste ; à la mère, champ modifié des deux côtés : première valeur gardée, seconde **conflit consigné** | oui | jamais |
| Maternité | `soinsCuratifsMaternite` | A | Fusion par champ à trois voies au poste ; à la mère, champ modifié des deux côtés : première valeur gardée, seconde **conflit consigné** |  | jamais |
| Maternité | `suiviMaternite` | A | Fusion par champ à trois voies au poste ; à la mère, champ modifié des deux côtés : première valeur gardée, seconde **conflit consigné** |  | jamais |
| Maternité | `crMaternite` | A | Fusion par champ ; un compte rendu se crée en brouillon puis se **valide sur la même fiche** (en B la mère refuserait la validation) ; validé, il est figé par la garde du poste |  | jamais |
| Maternité | `deces` | A | Fusion par champ ; **numéro de registre** : provisoire au poste rattaché, rang définitif attribué par la mère à la création, doublon définitif consigné et marqué — `reference` (série `maternite.deces`) | oui | jamais |
| Maternité | `vaccinationsNouveauNe` | A | Fusion par champ à trois voies au poste ; à la mère, champ modifié des deux côtés : première valeur gardée, seconde **conflit consigné** |  | jamais |
| Maternité | `vaccinations` | A | Fusion par champ à trois voies au poste ; à la mère, champ modifié des deux côtés : première valeur gardée, seconde **conflit consigné** |  | jamais |
| Maternité | `suitesCouches` | A | Fusion par champ à trois voies au poste ; à la mère, champ modifié des deux côtés : première valeur gardée, seconde **conflit consigné** |  | jamais |
| Maternité | `avortements` | A | Fusion par champ ; **numéro de registre** : provisoire au poste rattaché, rang définitif attribué par la mère à la création, doublon définitif consigné et marqué — `numeroOrdre` (`NNNN/AA`) | oui | jamais |
| Maternité | `soinsApresAvortement` | A | Fusion par champ à trois voies au poste ; à la mère, champ modifié des deux côtés : première valeur gardée, seconde **conflit consigné** | oui | jamais |
| Maternité | `demandesImagerieMaternite` | A | Fusion par champ à trois voies au poste ; à la mère, champ modifié des deux côtés : première valeur gardée, seconde **conflit consigné** |  | jamais |
| Soins et urgences | `bilansHydriques` | A | Fusion par champ à trois voies au poste ; à la mère, champ modifié des deux côtés : première valeur gardée, seconde **conflit consigné** |  | jamais |
| Soins et urgences | `evaluationsInfirmieres` | A | Fusion par champ à trois voies au poste ; à la mère, champ modifié des deux côtés : première valeur gardée, seconde **conflit consigné** |  | jamais |
| Soins et urgences | `transmissionsInfirmieres` | A | Fusion par champ à trois voies au poste ; à la mère, champ modifié des deux côtés : première valeur gardée, seconde **conflit consigné** |  | jamais |
| Soins et urgences | `transfertsServices` | A | Fusion par champ à trois voies au poste ; à la mère, champ modifié des deux côtés : première valeur gardée, seconde **conflit consigné** |  | jamais |
| Soins et urgences | `passagesUrgences` | A | Fusion par champ à trois voies au poste ; à la mère, champ modifié des deux côtés : première valeur gardée, seconde **conflit consigné** |  | jamais |
| Soins et urgences | `trisArrivee` | A | Fusion par champ à trois voies au poste ; à la mère, champ modifié des deux côtés : première valeur gardée, seconde **conflit consigné** |  | jamais |
| Soins et urgences | `declarationsMdo` | A | Fusion par champ à trois voies au poste ; à la mère, champ modifié des deux côtés : première valeur gardée, seconde **conflit consigné** | oui | jamais |
| Soins et urgences | `suivisChroniques` | A | Fusion par champ à trois voies au poste ; à la mère, champ modifié des deux côtés : première valeur gardée, seconde **conflit consigné** |  | jamais |
| Soins et urgences | `evenementsIndesirables` | A | Fusion par champ à trois voies au poste ; à la mère, champ modifié des deux côtés : première valeur gardée, seconde **conflit consigné** | oui | jamais |
| Soins et urgences | `consignesReleve` | A | Fusion par champ à trois voies au poste ; à la mère, champ modifié des deux côtés : première valeur gardée, seconde **conflit consigné** |  | jamais |
| Soins et urgences | `scoresGlasgow` | A | Fusion par champ à trois voies au poste ; à la mère, champ modifié des deux côtés : première valeur gardée, seconde **conflit consigné** |  | jamais |
| Soins et urgences | `rapportsMedicaux` | A | Fusion par champ à trois voies au poste ; à la mère, champ modifié des deux côtés : première valeur gardée, seconde **conflit consigné** |  | jamais |
| Soins et urgences | `visitesHospi` | A | Fusion par champ à trois voies au poste ; à la mère, champ modifié des deux côtés : première valeur gardée, seconde **conflit consigné** |  | jamais |
| Soins et urgences | `sortiesAvisMedical` | A | Fusion par champ à trois voies au poste ; à la mère, champ modifié des deux côtés : première valeur gardée, seconde **conflit consigné** |  | jamais |
| Soins et urgences | `lits` | A | Fusion par champ (l’état du lit change au service) ; identité commune pour les lits du jeu livré ; la configuration des chambres reste à la mère (R) |  | jamais |
| Dossier patient | `fichesReference` | A | Fusion par champ à trois voies au poste ; à la mère, champ modifié des deux côtés : première valeur gardée, seconde **conflit consigné** |  | jamais |
| Dossier patient | `contreReferences` | A | Fusion par champ à trois voies au poste ; à la mère, champ modifié des deux côtés : première valeur gardée, seconde **conflit consigné** |  | jamais |
| Dossier patient | `pieces` | A | Fusion par champ à trois voies au poste ; à la mère, champ modifié des deux côtés : première valeur gardée, seconde **conflit consigné** |  | jamais |
| Dossier patient | `conventionsVisites` | A | Fusion par champ à trois voies au poste ; à la mère, champ modifié des deux côtés : première valeur gardée, seconde **conflit consigné** |  | jamais |
| Laboratoire, imagerie, banque de sang | `controlesQualiteLabo` | A | Fusion par champ à trois voies au poste ; à la mère, champ modifié des deux côtés : première valeur gardée, seconde **conflit consigné** |  | jamais |
| Laboratoire, imagerie, banque de sang | `bordereauxSousTraitance` | A | Fusion par champ à trois voies au poste ; à la mère, champ modifié des deux côtés : première valeur gardée, seconde **conflit consigné** |  | jamais |
| Laboratoire, imagerie, banque de sang | `resultatsImagerie` | A | Fusion par champ à trois voies au poste ; à la mère, champ modifié des deux côtés : première valeur gardée, seconde **conflit consigné** |  | jamais |
| Laboratoire, imagerie, banque de sang | `clichesImagerie` | A | Fusion par champ à trois voies au poste ; à la mère, champ modifié des deux côtés : première valeur gardée, seconde **conflit consigné** |  | jamais |
| Laboratoire, imagerie, banque de sang | `poches` | A | Fusion par champ à trois voies au poste ; à la mère, champ modifié des deux côtés : première valeur gardée, seconde **conflit consigné** | oui | jamais |
| Laboratoire, imagerie, banque de sang | `donneurs` | A | Fusion par champ à trois voies au poste ; à la mère, champ modifié des deux côtés : première valeur gardée, seconde **conflit consigné** | oui | jamais |
| Laboratoire, imagerie, banque de sang | `surveillancesTransfusion` | A | Fusion par champ à trois voies au poste ; à la mère, champ modifié des deux côtés : première valeur gardée, seconde **conflit consigné** | oui | jamais |
| Laboratoire, imagerie, banque de sang | `seuilsDelta` | A | Fusion par champ à trois voies au poste ; à la mère, champ modifié des deux côtés : première valeur gardée, seconde **conflit consigné** |  | jamais |
| Pharmacie, stock et achats | `kitsUrgence` | A | Fusion par champ de la pièce ; le **stock** ne voyage jamais comme un champ : variations `deltasCompteurs` et réserve de chaque poste (RG-03) |  | jamais |
| Pharmacie, stock et achats | `rappelsLots` | A | Fusion par champ de la pièce ; le **stock** ne voyage jamais comme un champ : variations `deltasCompteurs` et réserve de chaque poste (RG-03) |  | jamais |
| Pharmacie, stock et achats | `retoursFournisseurs` | A | Fusion par champ de la pièce ; le **stock** ne voyage jamais comme un champ : variations `deltasCompteurs` et réserve de chaque poste (RG-03) |  | jamais |
| Pharmacie, stock et achats | `dispensations` | A | Fusion par champ de la pièce ; le **stock** ne voyage jamais comme un champ : variations `deltasCompteurs` et réserve de chaque poste (RG-03) |  | jamais |
| Pharmacie, stock et achats | `transferts` | A | Fusion par champ de la pièce ; le **stock** ne voyage jamais comme un champ : variations `deltasCompteurs` et réserve de chaque poste (RG-03) |  | jamais |
| Pharmacie, stock et achats | `inventaires` | A | Fusion par champ de la pièce ; le **stock** ne voyage jamais comme un champ : variations `deltasCompteurs` et réserve de chaque poste (RG-03) |  | jamais |
| Pharmacie, stock et achats | `comptagesInventaire` | A | Fusion par champ de la pièce ; le **stock** ne voyage jamais comme un champ : variations `deltasCompteurs` et réserve de chaque poste (RG-03) |  | jamais |
| Pharmacie, stock et achats | `livraisons` | A | Fusion par champ de la pièce ; le **stock** ne voyage jamais comme un champ : variations `deltasCompteurs` et réserve de chaque poste (RG-03) |  | jamais |
| Pharmacie, stock et achats | `pvReceptions` | A | Fusion par champ de la pièce ; le **stock** ne voyage jamais comme un champ : variations `deltasCompteurs` et réserve de chaque poste (RG-03) |  | jamais |
| Pharmacie, stock et achats | `facturesFournisseurs` | A | Fusion par champ de la pièce ; les **écritures** engendrées voyagent dans `ecritures`, équilibrées à la pièce (RG-10) |  | jamais |
| Pharmacie, stock et achats | `depenses` | A | Fusion par champ de la pièce ; les **écritures** engendrées voyagent dans `ecritures`, équilibrées à la pièce (RG-10) |  | jamais |
| Comptabilité | `cloturesMensuelles` | A | Fusion par champ de la pièce ; les **écritures** engendrées voyagent dans `ecritures`, équilibrées à la pièce (RG-10) |  | jamais |
| Comptabilité | `exportsComptables` | A | Fusion par champ de la pièce ; les **écritures** engendrées voyagent dans `ecritures`, équilibrées à la pièce (RG-10) |  | jamais |
| Comptabilité | `justificationsMecef` | A | Fusion par champ de la pièce ; les **écritures** engendrées voyagent dans `ecritures`, équilibrées à la pièce (RG-10) |  | jamais |
| Comptabilité | `rapprochements` | A | Fusion par champ de la pièce ; les **écritures** engendrées voyagent dans `ecritures`, équilibrées à la pièce (RG-10) |  | jamais |
| Comptabilité | `clotures` | A | Fusion par champ de la pièce ; les **écritures** engendrées voyagent dans `ecritures`, équilibrées à la pièce (RG-10) |  | jamais |
| Comptabilité | `archivesExercice` | A | Fusion par champ de la pièce ; les **écritures** engendrées voyagent dans `ecritures`, équilibrées à la pièce (RG-10) |  | jamais |
| Comptabilité | `echeancesFiscales` | A | Fusion par champ de la pièce ; les **écritures** engendrées voyagent dans `ecritures`, équilibrées à la pièce (RG-10) |  | jamais |
| Bloc | `cpa` | A | Fusion par champ ; un compte rendu se crée en brouillon puis se **valide sur la même fiche** (en B la mère refuserait la validation) ; validé, il est figé par la garde du poste |  | jamais |
| Bloc | `crOperatoires` | A | Fusion par champ ; un compte rendu se crée en brouillon puis se **valide sur la même fiche** (en B la mère refuserait la validation) ; validé, il est figé par la garde du poste |  | jamais |
| Bloc | `crAnesthesie` | A | Fusion par champ ; un compte rendu se crée en brouillon puis se **valide sur la même fiche** (en B la mère refuserait la validation) ; validé, il est figé par la garde du poste |  | jamais |
| Bloc | `checklistsBloc` | A | Fusion par champ à trois voies au poste ; à la mère, champ modifié des deux côtés : première valeur gardée, seconde **conflit consigné** |  | jamais |
| Bloc | `modelesIntervention` | A | Fusion par champ à trois voies au poste ; à la mère, champ modifié des deux côtés : première valeur gardée, seconde **conflit consigné** |  | jamais |
| Dotations, dons et prises en charge sociales | `campagnesGratuites` | A | Fusion par champ à trois voies au poste ; à la mère, champ modifié des deux côtés : première valeur gardée, seconde **conflit consigné** |  | jamais |
| Dotations, dons et prises en charge sociales | `donateurs` | A | Fusion par champ à trois voies au poste ; à la mère, champ modifié des deux côtés : première valeur gardée, seconde **conflit consigné** |  | jamais |
| Dotations, dons et prises en charge sociales | `enveloppesDotation` | A | Fusion par champ à trois voies au poste ; à la mère, champ modifié des deux côtés : première valeur gardée, seconde **conflit consigné** |  | jamais |
| Dotations, dons et prises en charge sociales | `prisesEnChargeSociales` | A | Fusion par champ à trois voies au poste ; à la mère, champ modifié des deux côtés : première valeur gardée, seconde **conflit consigné** |  | jamais |
| Personnel et paie | `bulletins` | A | Fusion par champ de la pièce ; les **écritures** engendrées voyagent dans `ecritures`, équilibrées à la pièce (RG-10) | oui | jamais |
| Personnel et paie | `avances` | A | Fusion par champ de la pièce ; les **écritures** engendrées voyagent dans `ecritures`, équilibrées à la pièce (RG-10) | oui | jamais |
| Personnel et paie | `heuresSup` | A | Fusion par champ de la pièce ; les **écritures** engendrées voyagent dans `ecritures`, équilibrées à la pièce (RG-10) | oui | jamais |
| Personnel et paie | `pretsEtudes` | A | Fusion par champ de la pièce ; les **écritures** engendrées voyagent dans `ecritures`, équilibrées à la pièce (RG-10) | oui | jamais |
| Personnel et paie | `assurancesPersonnel` | A | Fusion par champ à trois voies au poste ; à la mère, champ modifié des deux côtés : première valeur gardée, seconde **conflit consigné** | oui | jamais |
| Personnel et paie | `joursFeries` | A | Fusion par champ à trois voies au poste ; à la mère, champ modifié des deux côtés : première valeur gardée, seconde **conflit consigné** |  | jamais |
| Administration | `ambulance` | A | Fusion par champ à trois voies au poste ; à la mère, champ modifié des deux côtés : première valeur gardée, seconde **conflit consigné** |  | jamais |
| Administration | `evenementsEtablissement` | A | Fusion par champ à trois voies au poste ; à la mère, champ modifié des deux côtés : première valeur gardée, seconde **conflit consigné** |  | jamais |
| Administration | `documents` | A | Fusion par champ à trois voies au poste ; à la mère, champ modifié des deux côtés : première valeur gardée, seconde **conflit consigné** |  | jamais |
| Comptabilité (MECeF) | `journalFiscal` | B | Ajout seul : la trace fiscale est inaltérable (garde du poste) ; **ne reste pas locale** au poste qui détient l’e-MCF : une trace qui ne vivrait que sur une caisse disparaîtrait avec son disque, et la Direction lit le journal de toutes les caisses. Ce qui reste au poste détenteur, c’est la certification (appareil ou compte e-MCF et son jeton, jamais écrit dans le journal) ; chaque ligne porte le poste qui l’a écrite | oui | jamais |
| Configuration | `specialites` | R | La mère seule écrit, publiée avec la configuration ; organisation (menu des spécialités) | | jamais |
| Configuration | `fonctions` | R | La mère seule écrit, publiée avec la configuration ; organisation (fonctions) | | jamais |
| Configuration | `rappels` | R | La mère seule écrit, publiée avec la configuration ; configuration des rappels | | jamais |
| Configuration | `chambres` | R | La mère seule écrit, publiée avec la configuration ; déjà R à la mère, jamais publiée par le poste jusqu’ici | | déjà reçue (règle existante) |

## Ce qui reste propre au poste (avec son motif)

| Collection | Motif |
|---|---|
| `codesAppairage` | technique : appairage du poste |
| `codesSecours` | technique : codes de secours du poste |
| `etatSecours` | technique : état du mode secours du poste |
| `conflitsPair` | technique : conflits vus par l’échange entre pairs (déduits) |
| `pontEtat` | technique : état du pont d’activité du poste |
| `plagesCodes` | les plages de numéros détenues PAR CE poste (la mère tient sa propre table) |
| `sessionsUtilisateur` | sessions ouvertes sur CE poste |
| `tentativesConnexion` | tentatives de connexion sur CE poste (le haché voyage, lui, dans `identifiants`) |
| `fileOcr` | file de lecture des scans propre au poste (les lectures voyagent, `lecturesOcr`) |
| `notifications` | chaque poste les DÉDUIT des mêmes données ; synchronisées, elles se doubleraient |
| `favorisEtats` | choix personnel de l’agent sur ce poste |
| `lotsPrimes` | sa validation doit être écrite par la mère seule (genre de dépôt à créer) : décision du 07/12/2026 |
| `modulesManifeste` | engendré du manifeste livré, identique partout |
| `rolesBase` | engendré de la matrice livrée, identique partout |
| `reglages` | réglages de l’affichage du poste |
| `audit` | journal d’audit du poste (RG-12) ; la mère tient le sien |
| `attestationsCle` | la mère seule : attestations de la clé de la clinique |
| `fichiersSauvegarde` | la mère seule : registre de ses sauvegardes |
| `miseEnService` | la mère seule : mise en service d’une base importée |
| `support` | graine de l’éditeur (assistance), identique partout |
| `tachesPlanifiees` | exploitation de la mère (tâches planifiées de son service) |
| `executionsTaches` | exploitation de la mère (exécutions de ses tâches) |
| `lotsImport` | technique : lot d’import en cours sur ce poste (la demande voyage, `demandesImport`) |
| `lotsImportation` | technique : lot d’import en cours sur ce poste |
| `piecesMisesDeCote` | pièces écartées à la réception par CE poste (dites à l’écran) |
| `piecesMobile` | transcription des pièces des téléphones sur ce poste |
| `referentiels` | référentiels statiques livrés, identiques partout |
| `exercices` | fiches déterministes `EXO-AAAA`, amorcées par chaque poste (décision du 17/11/2026) |

## Règles propres

### Numérotation des registres (naissances, avortements, SONU, accouchements, décès)

Un numéro de registre ne se **réattribue** jamais et ne se **duplique** pas entre deux postes hors ligne.

1. Un poste **rattaché** (fileul, ou la mère elle-même : `PlagesNumeros.actif`) n’invente pas le rang : il écrit un numéro **provisoire** (`N/PROV-<poste>-<instant>-<n>/26`, `PROV-<poste>-…`) qu’aucun autre poste ne peut produire (`RegistresPoste`, `apps/poste/lib/donnees/registres_poste.dart`). Le N° d’ordre des naissances part avec le **format** de la clinique (`formatNumeroOrdre`) : la mère n’a pas à lire le paramètre.
2. La **mère**, à la création, attribue le rang **définitif** : le plus grand rang de l’année (archives comprises) + 1, dans l’ordre d’arrivée (`registreNumerosDefinitifs` du domaine, appliqué par `mere.dart`). Le registre reste **séquentiel sans trou** (aucune plage réservée qui se perdrait). L’accusé rend tous les numéros (`numeros`) ; le fileul les adopte (`fileul.dart`) et le journal les porte : la fusion à trois voies du pont les prend (le poste n’a pas touché le champ).
3. Un numéro **définitif** venu d’un poste (version antérieure) qui en double un autre : la fiche est **gardée**, jamais renumérotée en silence ; le doublon est **consigné** à la mère (`conflits`, `doublon_numero`, événement d’alerte) et **marqué** au poste (`numeroEnDoublon`).
4. Un poste **autonome** (sans mère) garde la règle historique (plus grand rang + 1).

Limites dites : hors ligne, la pièce imprimée porte le numéro provisoire ; le numéro du registre papier se reporte au retour de la liaison. L’échange entre pairs (mère éteinte, ADR-0006) ne porte pas ces collections (`famillesPair` inchangée) : elles attendent la mère.

### Stock et lots (RG-03)

Les pièces de stock de la passe (dispensations, transferts, inventaires, comptages, livraisons, PV de réception, retours, rappels de lots, kits d’urgence) sont des fiches A. Le **stock** lui-même ne voyage jamais comme un champ : il bouge par ses variations (`deltasCompteurs`, une fiche par variation, jamais modifiée) et chaque poste sort dans sa **réserve** (`ReservationStock`) ; un stock négatif né de deux postes hors ligne est **marqué** (`stockNegatifDetecte`), jamais corrigé en silence. Inchangé par cette passe.

### Pièces comptables (RG-10)

Dépenses, factures fournisseurs, bulletins, avances, clôtures mensuelles, exports, justifications MECeF : fiches A. Les **écritures** qu’elles engendrent voyagent dans `ecritures` (règles existantes : écriture équilibrée à la pièce, numéro en doublon marqué). Inchangé par cette passe.

## Scénarios et essais

| Où | Ce qui est prouvé |
|---|---|
| `packages/sync_dart/test/tout_synchroniser_mere_test.dart` | familles de la passe à la mère ; deux fileuls hors ligne → numéros définitifs distincts et consécutifs (naissances, avortements, SONU), archivé jamais réattribué ; doublon définitif gardé et consigné ; fiche A modifiée des deux côtés : conflit consigné, champs disjoints fusionnés ; journal fiscal en ajout seul ; R refusée d’un fileul ; rien vers un téléphone ; **de bout en bout** : deux fileuls réels coupés puis reconnectés (aucune perte, aucun doublon, conflit consigné) |
| `packages/sync/banc/scenarios-tout-sync.js` (`TOUT1`) | le même parcours sur le banc à plusieurs processus (mère, fileuls, téléphone, relais) |
| `packages/sync_dart/test/coupure_client_mere_test.dart` | un client qui coupe pendant l’envoi du corps ne tue pas la mère |
| `apps/poste/test/tout_synchroniser_poste_test.dart` | chemins du poste (pont, configuration) ; **cliquet** du relevé ; numéro provisoire propre au poste rattaché |
| `apps/poste/test/droits_mere_vers_fileul_sync_test.dart` | droits de rôle de la mère au fileul, à chaud ; migration des droits par défaut |

