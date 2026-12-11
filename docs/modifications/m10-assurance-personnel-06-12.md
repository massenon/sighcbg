# Module M10 « Assurance du personnel » (06/12/2026)

Source : `docs/prd/DECISIONS-2026-11-21.md`, sections « Prise en charge du personnel », « Normalisation MECeF et modes de règlement » (ligne « Soins du personnel ») et « Client libre, ayants droit et assurance du personnel » (Direction, 06/12/2026), complétées par la précision de la Direction du même jour sur le gabarit du bon, sa numérotation et la commande « Vérifier un bon ».

Principe : la prise en charge du personnel et de sa famille est un avantage interne à 100 %, hors recettes, hors comptabilité, non fiscalisé. Un bon n'est pas une facture : aucun appel e-MCF, aucune écriture, aucune créance.

## Relevé initial (avant les travaux)

| Élément | État trouvé |
|---|---|
| Écran `m10-assurance-personnel` (`rhc_assurance_personnel.dart`) | Existe (porté de la maquette) : suivi en LECTURE SEULE des prestations lues au dossier patient de l'agent (consultations, analyses, hospitalisations). Aucune saisie, aucun bon, aucune famille, aucun plafond. Conservé tel quel (il est couvert par `m10_rhc2_test.dart`). |
| Collection `assurancesPersonnel` (`rha_fiche_employe.dart`, onglet « Assurances ») | Existe : couvertures EXTERNES d'un agent (organisme, numéro d'adhésion, taux), dossier RH. Autre objet que la prise en charge interne : non réutilisée, non modifiée. |
| `packages/domaine/lib/src/caisse/prise_en_charge_personnel.dart` et écran `m8-prises-en-charge-personnel` | Existent (créés ce jour par un autre lot) : part du personnel des pièces de caisse, état en lecture seule. Lus et appelés (lien depuis le tableau de bord M10), non dupliqués. |
| Ayants droit, quotas, âge limite, justificatif, plafond, dérogation, clôture au départ, bons M10, vérification par QR | Absents. |
| Gabarit du bon (`lignesBonPersonnel`, `qrBonPersonnel`, `imprimerBonPersonnel`, `telechargerBonPersonnelPdf`) | Livré en cours de lot par le moteur fiscal (`packages/domaine/lib/src/impression/ticket.dart`, `apps/poste/lib/impression/bon_personnel.dart`) : appelé tel quel. |
| Sortie de stock « Dotation personnel M10 » (`stkSortieDotationPersonnel`) | Livrée en cours de lot par le stock (`stock_v2.dart`) : appelée telle quelle. Aucune fonction de RÉINTÉGRATION d'une dotation du personnel n'existe (voir « Reste »). |

## Fait

### Domaine (`packages/domaine/lib/src/rh/assurance_personnel.dart`, neuf)

- Paramètres datés, famille « Ressources humaines », aucune limite semée (0 = aucune limite) : `rh.assurancePersonnel.quotaConjoints`, `.quotaEnfants`, `.ageLimiteEnfant`, `.justificatif` (averti ou exigé ; « averti » est une valeur d'attente à valider), `.plafondMode` (illimité, foyer, individuel), `.plafondAnnuel`, `.seuilAlertePlafondPct`.
- M10-FAM-01 à 04 (`apControlerAjoutMembre`, `apStatutMembre`, `apDateLimiteAge`, `apDesactiverMembre`), M10-PLF-01 à 03 (`apSituationPlafond`, `apSituationAgent`, `apConsommation`, `apControlerEmission`, `DerogationPlafond`), départ (`apCloturerDroits`, `apDroitsA`), annulation (`apAnnulerBon`), vérification (`apLireQr`, `apVerifierBon`), répertoire et suivi (`apLignesRepertoire`, `apLignesSuivi`, `apTotauxSuivi`).
- Chaque refus est nommé (`code`, `motif`, `geste`) : `M10_FAM_01_DOSSIER_REQUIS`, `M10_FAM_01_DOSSIER_DE_L_AGENT`, `M10_FAM_02_QUOTA_CONJOINTS`, `M10_FAM_02_QUOTA_ENFANTS`, `M10_FAM_02_AGE_LIMITE`, `M10_FAM_02_NAISSANCE_REQUISE`, `M10_FAM_03_JUSTIFICATIF_REQUIS`, `M10_FAM_04_DEJA_AYANT_DROIT`, `M10_PLF_03_DEPASSEMENT`, `M10_PLF_03_DEROGATION_INCOMPLETE`, `GESTE_RESERVE`, `M10_DROITS_CLOS`, `M10_COUVERTURE_NON_OUVERTE`, `M10_BENEFICIAIRE_EXPIRE`, `M10_BENEFICIAIRE_DESACTIVE`, `M10_BON_VIDE`, `M10_BON_QUANTITE`, `M10_BON_DEJA_ANNULE`, `M10_BON_ANNULATION_MOTIF`, `M10_DEPART_*`.
- Conventions retenues, à valider par la Direction : un enfant cesse d'être couvert le jour où il ATTEINT l'âge limite ; le jour du départ de l'agent est le dernier jour couvert ; un bon annulé ne compte plus à la consommation ; une prestation sans prix connu se dit « à valoriser » et ne compte pas pour zéro.

### Poste (`apps/poste/lib/modules/m10/`)

- `rhc_assurance_service.dart` : lit le magasin, appelle le domaine, écrit dans trois collections (`droitsAssurancePersonnel`, `ayantsDroitPersonnel`, `bonsPersonnel`). L'émission n'écrit ni facture ni écriture ; les médicaments sortent du stock par `stkSortieDotationPersonnel` (FEFO, PAMP), un refus du stock n'écrit rien. Numéro du bon : série `rh.bons-personnel` du référentiel de numérotation, format proposé `PEC-M10-<année>-<n°>`, réglable comme toute série.
- `rhc_assurance_m10.dart` : quatre écrans ajoutés au ruban RH à la suite de « Assurance du personnel » (droits dérivés de cet écran), plus l'écran « Vérifier un bon M10 » des postes qui exécutent.

| Écran | Fait |
|---|---|
| 1. Tableau de bord et suivi (`m10-assurance-tableau`) | Agents couverts, ayants droit actifs, valeur des soins (filtre, mois, année), médicaments au PAMP, agents proches et au-delà du plafond ; filtres période, agent, lien, service, statut du bon (`FiltresTableauBord`) ; export et impression du kit ; état de consommation par agent imprimé ; lien vers l'état de caisse « Prises en charge du personnel ». |
| 2. Répertoire (`m10-assurance-repertoire`) | Suit la liste du personnel (aucune saisie d'agent) ; recherche matricule, nom ; filtres service, fonction, statut du contrat, situation de plafond, droits ; colonnes matricule, agent, ayants droit actifs, plafond (ou illimité), consommé, solde, statut ; « Clôturer les droits (départ) » (absente sans le droit d'annuler ou une fois les droits clos). |
| 3. Fiche agent et famille (`m10-assurance-fiche`) | Identité et droits (dossier patient lié, début de couverture, plafond, consommé, solde) ; membres (nom, âge calculé, lien, dossier patient, justificatif, statut actif, expiré par limite d'âge, désactivé) ; ajout avec création rapide du dossier patient ; rattachement d'une pièce déjà numérisée (`PanneauScan`, `documentsPatient`) ; désactivation motivée ; historique des bons avec réimpression et PDF. |
| 4. Émission et registre (`m10-assurance-bons`) | Agent puis bénéficiaire (lui-même ou un ayant droit actif) ; droits et solde affichés ; actes, analyses et produits avec service déduit ; validation sans e-MCF, sans écriture, sans créance ; ticket interne (gabarit et QR du moteur) ; PDF `Bon_M10_<n°>.pdf` ; dérogation au plafond proposée au seul détenteur du geste `rh_assurance_deroger_plafond` ; « Vérifier un bon » (contenu du QR ou numéro : valide, annulé, expiré par départ, introuvable ; exécution enregistrée et journalisée) ; annulation motivée. |
| Vérifier un bon M10 (`m10-verifier-bon`) | Écran ouvert en lecture aux détenteurs du geste `rh_assurance_verifier_bon` (origine : biologiste, Responsable Radiologie, technicien d'échographie, pharmacien, caissier du dispensaire (comptoir de la pharmacie) ; réglable par la fiche de rôle), qui ne voient rien d'autre du module RH. Lecture du QR ou saisie du numéro : valide → « Enregistrer l'exécution » (portée sur le bon, journalisée) ; annulé (`M10_BON_ANNULE`), expiré par départ (`M10_BON_EXPIRE_DEPART`), introuvable (`M10_BON_INTROUVABLE`) → bloqué, refus nommé ; sans le geste → `GESTE_RESERVE`. Le même contenu est une modale réutilisable (`VerificationBonM10`, `apOuvrirVerification`). |

### Hunks à poser par les lots voisins (fichiers hors de la zone, décrits et non faits)

- Laboratoire, imagerie, pharmacie : une commande « Vérifier un bon M10 » sur leur écran de travail, absente sans le geste : `if (gestePeutEcran(c, gesteRhAssuranceVerifierBon)) BoutonSigh(libelle: 'Vérifier un bon M10', icone: LucideIcons.scanLine, onPressed: () => apOuvrirVerification(context, c, lieu: <service du poste>))` (le lieu d'exécution est nommé par l'écran appelant ; sans lui, le profil de l'agent est noté), import `modules/m10/rhc_assurance_m10.dart`. En attendant, ces rôles ont l'écran `m10-verifier-bon`.
- Statut de règlement d'une pièce de caisse à 100 % pour le personnel (`packages/domaine/lib/src/caisse/axes_facture.dart`) : ajouter `('prise_en_charge', 'Pris en charge (100 %)')` à `statutsReglementFacture` et, dans `statutReglementDeFacture`, rendre ce code avant la lecture de `statutPaiement` quand `f['priseEnChargePersonnel'] == true` et `montantImputeDeLaPiece(f) <= 0` : jamais « Impayée ». Les écrans de M8 qui affichent le statut le lisent déjà de cette fonction. Les bons M10 de ce lot ne sont pas des pièces de caisse : leur statut est « Validé » ou « Annulé », et le ticket dit « Prise en charge clinique : 100 % ».

### Hunks hors de la zone du lot

- `packages/domaine/lib/src/droits/gestes_reserves.dart` : gestes `rh_assurance_deroger_plafond` (origine RH, Direction administrative, Direction) et `rh_assurance_verifier_bon` (origine laboratoire, imagerie, pharmacie).
- `packages/domaine/lib/src/parametres/definitions.dart` : import et `...apDefinitionsParametres()`.
- `packages/domaine/lib/src/numerotation/semences_numerotation.dart` : série `rh.bons-personnel`.
- `packages/domaine/lib/sigh_domaine.dart` : export du fichier neuf.
- `apps/poste/lib/donnees/magasin.dart` : module M10 des trois collections.
- `apps/poste/lib/modules/m10/registre_m10.dart`, `apps/poste/lib/core/donnees_navigation.dart` : déclaration des cinq écrans (dont l'écran ouvert par geste).
- Tests : `packages/domaine/test/gestes_reserves_test.dart` (liste des gestes), `roles_en_dur_global_test.dart` (tolérance relevée de 8 sites pour les deux gestes, motif écrit), `numerotation_test.dart` (preuve de la série), `apps/poste/test/parite_ecrans_test.dart` (écrans de la cible).

## Reste

- Annulation d'un bon qui porte des médicaments : refusée en le nommant (`M10_BON_REINTEGRATION_STOCK`). Besoin adressé au stock : une fonction de réintégration d'une dotation du personnel (lots d'origine, mouvement d'entrée, justificatif du bon), symétrique de `stkSortieDotationPersonnel`.
- Synchronisation : les trois collections ne sont pas encore déclarées aux familles du protocole (mère, fileul, relais) ni à `cfbLibellesCollections` ; deux postes hors ligne peuvent tirer le même numéro de bon (plages de numéros à brancher, comme pour les bons d'achat).
- Justificatif : le fichier se numérise au dossier patient du membre puis se rattache à la fiche ; le dépôt direct depuis la modale d'ajout n'est pas fait.
- Le mobile ne connaît pas ces écrans. Les manuels et `ECARTS-MAQUETTE.md` ne sont pas mis à jour.
- Exécution d'un bon : l'autorisation est journalisée et portée sur le bon ; le laboratoire, l'imagerie et la pharmacie ne la relisent pas encore dans leurs propres écrans.

## Vérifications

Commandes lancées sous le verrou partagé, sur l'arbre de travail commun aux huit lots (non stabilisé au moment des relevés) :

| Commande | Résultat |
|---|---|
| `dart test test/assurance_personnel_test.dart` (domaine) | 80 réussis, 0 échec |
| `dart test` sur `gestes_reserves_test`, `roles_en_dur_global_test`, `numerotation_test`, `parametres_test`, `parametres_service_test` (avec le précédent) | 342 réussis, 1 échec : `numerotation_test` « une preuve par série » — six séries `rh.*` d'un autre lot (sanctions, formations, événements de carrière, incidents et opérations d'hygiène, avenants) sont semées sans preuve ; la série `rh.bons-personnel` a la sienne |
| `flutter analyze` (les deux fichiers neufs, `registre_m10.dart`, `donnees_navigation.dart`, le test) | aucune erreur ni avertissement ; 3 notes d'information (import `material.dart` déprécié, comme partout) |
| `flutter test test/m10_assurance_personnel_test.dart` | 12 réussis, 0 échec |
| `flutter test test/m10_rhc2_test.dart` (ancien écran « Assurance du personnel ») | 28 réussis |
| `flutter test test/m10_test.dart` | 39 réussis |
| `flutter test test/m10_mes_test.dart` | 7 réussis |
| `flutter test test/m8_prises_en_charge_personnel_test.dart` | 3 réussis |
| `flutter test test/m10_rhc_test.dart` | 37 réussis, 2 échecs sur `m10-badges` (QR et émission du badge, hors de ce lot) ; à la relance, le fichier ne compilait plus (`definitions.dart` lignes 1759 à 1771 en cours d'édition par un autre lot) : cause non établie, à relancer |
| `flutter test test/parite_ecrans_test.dart` | 1 réussi, 1 échec : « pathologie(s) retenue(s) * » et « tarif de la consultation (fcfa) », libellés de l'écran de consultation (hors de ce lot) ; les cinq écrans M10 sont déclarés écrans de la cible |
| `flutter test test/droits_rh_par_role_test.dart` | non mesuré : compilation cassée par des fichiers d'autres lots en cours d'édition (`m1/fiche.dart`, puis `definitions.dart`) |
| `node tools/baguidi/controle-identite.mjs` | 0 trace |
| `node tools/baguidi/inventaire-en-dur.mjs --cliquet --famille=A,B,C,D,E,G,H` | 1 écart, hors de ce lot (`patients/pat_synthese.dart`) ; aucun sur les fichiers du lot |

Non vérifié : la suite complète du poste, le banc de synchronisation, le mobile, l'impression réelle du ticket sur le rouleau, le clone de la clinique d'origine (mêmes fichiers, aucun test lancé).
