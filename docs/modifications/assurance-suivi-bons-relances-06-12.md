# Assurances, deuxième vague : suivi du tiers-payant, bons, extrait de compte, règlement global, relances (06/12/2026)

Module M9. Source de toutes les exigences : **Direction, 06/12/2026** (manques relevés le jour même sur les deux chantiers précédents, `assurance-cascade-contrats-06-12.md` et `assurance-recouvrement-rejets-06-12.md`, plus les correctifs demandés). Modèle de référence cité par la Direction : les états d'un logiciel de gestion commerciale et comptable (grand livre, balance âgée). Une clinique par installation : aucun filtre « Clinique ».

## 1. Exigences

| N° | Exigence | Source |
|---|---|---|
| S1 | Tableau de bord : chiffre d'affaires tiers-payant, part assureur, part assuré encaissée, créances échues, taux de rejet ; créances par compagnie, encaissements et rejets par mois, chiffre d'affaires par service ; alertes (accords en attente, factures mensuelles prêtes à générer, créances au-delà des bornes réglées). | Direction 06/12/2026 |
| S2 | Fiche de la compagnie : l'IFU saisi doit être écrit (bug) ; RCCM, adresse, contacts du médecin-conseil et de la facturation / recouvrement, délai de paiement contractuel, mode de facturation, plafond global et encours ; onglets Conventions, Assurés, Factures & bordereaux, Règlements & rejets ; l'aide de l'IFU ne parle plus de normalisation. | Direction 06/12/2026 |
| S3 | Assurés : statut « suspendue », plafond annuel consommé, aperçu de la pièce jointe. | Direction 06/12/2026 |
| S4 | Conventions : plafond par séjour, en plus de par acte, par jour, par an. | Direction 06/12/2026 |
| S5 | Prises en charge : une vraie fiche de bon / accord préalable (numéro, patient, passage ou séjour, validité, montant estimé, taux validé, scan, statut en attente / validée / refusée / facturée), liée aux factures. | Direction 06/12/2026 |
| S6 | Facture mensuelle : afficher les bons, le chaînage de rang 2, des filtres avancés, le ticket par ligne. | Direction 06/12/2026 |
| S7 | Historique : extrait de compte à la manière d'un grand livre (date, type de pièce, référence, débit, crédit, solde progressif) et ventilation par service et par mois. | Direction 06/12/2026 |
| S8 | Créances : tranche « non échu » ; règlement global d'un virement réparti sur plusieurs relevés ; balance âgée calculée sur les lignes non lettrées, hors pertes et reports sur le patient. | Direction 06/12/2026 |
| S9 | Reste dû réel d'un relevé : réclamé, moins encaissé, moins rejets clôturés (reportés sur le patient ou passés en perte) ; un rejet en recours reste dans l'encours. | Direction 06/12/2026 |
| S10 | Recours : la pièce jointe est un vrai fichier (PDF, JPG, PNG) déposé par la numérisation du poste, rangé dans le dossier de données de l'installation. | Direction 06/12/2026 (et recette) |
| S11 | Relances : file automatique des relevés échus non soldés ; courriers de niveau 1, 2, 3 avec le relevé joint ; journal (appel, promesse de paiement, date de suivi, chargé). | Direction 06/12/2026 |
| S12 | Trois questions non tranchées deviennent des paramètres datés, éditables à l'écran des paramètres, semés sur le comportement d'avant et marqués « à valider » : plafond d'autorisation d'une perte, dépôt obligatoire avant règlement, normalisation de la pièce de régularisation. | Direction 06/12/2026 (précision) |
| S13 | Ayant droit externe (enfant, conjoint, parent à charge sur la carte d'un parent) : dossier patient propre ; couverture portant la compagnie et la police du parent, l'adhérent principal (lié à son dossier quand il en a un), le lien de parenté et la qualité « ayant droit » ; cascade de la police du parent ; le changement de compagnie du parent est proposé pour ses ayants droit (clôture et réouverture à la même date, journalisé) ; le relevé nomme l'adhérent, la police du parent et le bénéficiaire. Un client libre n'apparaît jamais aux assurances ; une facture du personnel (M10) n'entre dans aucun bordereau. | Direction 06/12/2026, `docs/prd/DECISIONS-2026-11-21.md`, « Client libre, ayants droit et assurance du personnel » |

## 2. Ce qui est fait

### Domaine (`packages/domaine`)

- `assurances/ass_suivi.dart` (nouveau, exporté par `ass_recouvrement.dart`) : lignes ouvertes (`assLignesOuvertes`), balance âgée avec « non échu » (`assBalanceAgeeOuverte`), encours et plafond d'une compagnie (`assEncoursCompagnie`), règlement global (`assRelevesARegler`, `assRepartirVirement`, `assRefusReglementGlobal`), extrait de compte (`assExtraitCompte`), ventilation (`assVentilationHistorique`), bons (`assBonEnregistrer`, `assBonDecider`, `assStatutBon`, `assFacturesDuBon`, `assRefusBonALaFacturation`), plafond par séjour (`assConsommeParSejour`, `assPlafonnerParSejour`), consommation annuelle (`assConsommationAnnuelle`), suspension (`assSuspendreCouverture`, `assLeverSuspension`), relances (`assFileRelances`, `assActionRelance`, `assSuivisRelance`), tableau de bord (`assPartAssureEncaissee`, `assTauxRejetGlobal`, `assEncaissementsRejetsParMois`, `assRelevesAGenerer`, `assCreancesAuDela`).
- `assurances/ass_regles.dart` : `assResteDuMere` devient le reste dû RÉEL (`assRejetsCloturesMere`) ; unité de plafond `sejour` ; `assEtatCouverture` dit « Suspendue » ; la lettre de relance nomme le relevé joint et, au niveau 2, rappelle la précédente (une relance d'avant garde sa lettre, mot pour mot).
- `assurances/ass_recouvrement.dart` : `assReglerBordereau` reçoit `depotObligatoire` (refus `REGLEMENT_AVANT_DEPOT` : date ET accusé) et `comptesTresorerie` (compte par mode) ; `assDeposerBordereau` complète l'accusé d'un dépôt déjà daté ; `assIssuePrendreRecours` reçoit `pieceJointeId` et `pieceNumerisee` (refus `RECOURS_PIECE_NON_NUMERISEE`) ; `assIssuePasserEnPerte` reçoit `plafondPerte` et `autoriseAuDela` (refus `PERTE_AU_DELA_DU_PLAFOND`) ; `assIssueReporterSurPatient` reçoit `normaliser` (étiquette `libellePiece` : « Facture de régularisation » ou « Avis de régularisation »).
- `parametres/definitions.dart` : trois paramètres datés de la famille « Assurances et créances », réglables sous le geste `regler_parametres_clinique` : `recouvrement.seuilAutorisationPerte` (texte, vide), `recouvrement.depotObligatoireAvantReglement` (booléen, non), `recouvrement.normaliserFactureRegularisation` (booléen, oui). Tous « à valider par la Direction ».
- Refus nommés ajoutés : `REGLEMENT_GLOBAL_MONTANT`, `_VIDE`, `_RELEVE_INCONNU`, `_AUTRE_COMPAGNIE`, `_DEPASSE`, `_NE_TOMBE_PAS` ; `BON_SANS_NUMERO`, `BON_SANS_COMPAGNIE`, `BON_SANS_PATIENT`, `BON_EN_DOUBLE`, `BON_VALIDITE_INVALIDE`, `BON_MONTANT_INVALIDE`, `BON_TAUX_INVALIDE`, `BON_DEJA_DECIDE`, `BON_INTROUVABLE`, `BON_DECISION_INCONNUE`, `BON_REFUS_SANS_MOTIF`, `BON_REFUSE`, `BON_EN_ATTENTE`, `BON_HORS_VALIDITE` ; `COUVERTURE_INTROUVABLE`, `COUVERTURE_CLOSE`, `COUVERTURE_DEJA_SUSPENDUE`, `COUVERTURE_NON_SUSPENDUE`, `SUSPENSION_SANS_MOTIF` ; `RELANCE_GENRE_INCONNU`, `RELANCE_SANS_COMPAGNIE`, `RELANCE_SANS_DATE`, `RELANCE_SUIVI_ANTERIEUR`, `PROMESSE_SANS_DATE`, `PROMESSE_DATE_PASSEE`, `PROMESSE_SANS_MONTANT`, `APPEL_SANS_COMPTE_RENDU`.
- Vecteurs `test/vecteurs/ass_suivi.json` (jeu fictif ; l'exemple du relevé de 56 000 de la Direction) et `test/ass_suivi_test.dart`.

### Poste (`apps/poste`)

- `donnees/facture_compagnie_poste.dart` : `reglagesRecouvrement` (lit les trois paramètres), `reglerGlobalCompagnie` (tout ou rien, une écriture équilibrée par relevé), le recours porte sa pièce, la perte suit le seuil (au-delà : geste réservé `valider_ref_direction`), le report suit l'étiquette.
- `modules/m9/suivi.dart` (nouveau) : briques partagées (pièce numérisée, règlement global, extrait de compte, ventilation, bons, file et journal des relances).
- `tableau_bord.dart` (S1), `compagnies.dart` (S2), `assures.dart` et `commun.dart` (S3), `prises_en_charge.dart` (S5), `releve.dart` (S6), `historique.dart` (S7), `creances.dart` (S8), `recouvrement.dart` (S10), `relances.dart` (S11). Le plafond par séjour se choisit à « Conventions & garanties » dès que l'unité existe (S4).
- La pièce d'un recours et le scan d'un bon sont des fiches du registre des documents numérisés de la clinique (`documentsComptables`) : le fichier est déposé par le panneau de scan existant et vit dans le dossier des scans de l'installation (chez la mère), isolé par installation.
- Le journal des relances vit dans la collection `relances` (champ `genre` : courrier, appel, promesse) : elle voyage déjà par la synchronisation.
- Tests : `test/m9_v2_test.dart` (nouveau) ; `test/m9_suivi_test.dart` (le groupe « Créances » compare désormais l'écran au moteur des lignes ouvertes) ; `test/m9_assurances_test.dart` (les huit premiers indicateurs du tableau de bord restent ceux de la maquette).

### Ayant droit, client libre, personnel (S13)

- Domaine (`ass_suivi.dart`) : `assRattacherAyantDroit` (refus `AYANT_DROIT_SANS_ADHERENT`, `AYANT_DROIT_SANS_LIEN`, `AYANT_DROIT_DE_SOI_MEME`, `ADHERENT_NON_ASSURE`, `ADHERENT_AYANT_DROIT`), `assAyantsDroitDe`, `assChangementsAyantsDroit` (le calcul est celui de `assChangerCouverture` : rien n'est écrasé), `assNommerAdherents`, `assMentionAdherent`, `assLiensParente` (lus de la liste datée `listes.m9.liensParenteAyantDroit` : enfant, conjoint(e), parent à charge, à valider). La couverture de l'ayant droit prend la compagnie, la police et le SOUSCRIPTEUR du parent : la cascade lue par la caisse est donc celle de la police du parent, sans toucher au moteur.
- `ass_regles.dart` : `assFacturesAssurance` écarte une pièce `clientLibre` ; `assFillesMere` (le relevé d'un bordereau) écarte les factures du personnel (`priseEnChargePersonnel`, `assFactureDuPersonnel`) et les clients libres ; les lignes ouvertes et l'extrait de compte aussi.
- Poste : « Assurés & cartes » › vérification de carte : commande « Ayant droit d’un adhérent » (adhérent choisi parmi les dossiers assurés, ou saisi s'il n'est pas patient ; lien de parenté), la qualité et le nombre d'ayants droit rattachés se lisent sur la fiche et l'historique ; « Changer d’assurance » du parent PROPOSE le même changement pour ses ayants droit (confirmation, journal). Le relevé récapitulatif imprimé (« Facture mère assurance »), le lettrage et l'onglet « Factures du mois » nomment l'adhérent, sa police et le bénéficiaire soigné.
- Limites : le ticket de caisse ne nomme pas encore l'adhérent (pièces de la caisse, hors de ce chantier) ; le rattachement demande une couverture à l'historique (un dossier ancien sans historique passe d'abord par « Changer d’assurance ») ; le changement d'assurance du parent fait PAR IMPORT d'un fichier ne bascule pas ses ayants droit (la commande « Changer d’assurance », à l'accueil comme à « Assurés & cartes », le propose) ; le relevé à l'écran par souscripteur (une ligne par patient) ne porte pas la mention, l'onglet par facture la porte.

### Ce qui change pour une clinique en service

- L'écran « Créances » ne compte plus ce que les compagnies ont déjà payé, ni les rejets reportés sur un patient ou passés en perte : ses totaux baissent d'autant. Les états d'avant additionnaient toutes les parts assurance, payées ou non.
- Sans délai de paiement sur la fiche d'une compagnie, rien n'est « non échu » : ses créances gardent leurs tranches d'avant.
- Le reste dû d'un relevé lettré déduit les rejets clôturés ; un relevé sans lettrage se lit comme avant.

## 3. Règles qui demandent une validation (propositions)

| N° | Proposition | Qui tranche |
|---|---|---|
| P1 | L'ancienneté d'une ligne se compte de la date des soins (comme avant) ; « non échu » se lit sur l'échéance = dépôt du relevé (à défaut émission ; pour une facture non relevée, sa date) + délai contractuel. | Direction, comptable |
| P2 | Un règlement global s'impute aux lignes accordées d'un relevé de la plus ancienne à la plus récente. | Comptable |
| P3 | Extrait de compte : le relevé est débité hors créances re-soumises (déjà débitées par le relevé d'origine) ; une facture non encore relevée est débitée pour sa part assurance. | Comptable |
| P4 | Un recours repris par un relevé validé reste dans le reste dû du relevé d'origine (S9) et dans le montant du nouveau relevé : l'encours global (lignes ouvertes, extrait) ne le compte qu'une fois, la somme des restes dus par relevé le compterait deux fois. | Comptable |
| P5 | Au-delà du seuil de perte, le geste exigé est `valider_ref_direction` (le geste de validation de la Direction déjà au registre). Un geste propre serait à créer si la Direction le veut distinct. | Direction |
| P6 | Le niveau du prochain courrier est le nombre de courriers déjà envoyés pour ce relevé, plus un, plafonné au dernier niveau de la liste `listes.m9.niveauxRelance`. | Responsable Assurance |
| P7 | Les types de document « Pièce de recours d’assurance » et « Bon de prise en charge » sont posés sur les fiches numérisées ; ils ne sont pas ajoutés à la liste des types du registre comptable. | Comptable |

## 4. Questions en attente (non tranchées, laissées réglables)

| Question | Où elle se règle aujourd'hui |
|---|---|
| Qui autorise une perte, et jusqu'à quel montant | Paramètre `recouvrement.seuilAutorisationPerte` (vide : le geste réservé du lettrage suffit) |
| Dépôt obligatoire avant règlement | Paramètre `recouvrement.depotObligatoireAvantReglement` (non) |
| Normalisation de la facture de régularisation | Paramètre `recouvrement.normaliserFactureRegularisation` (oui) : il ne change que l'étiquette de la pièce et l'attente de normalisation ; la normalisation elle-même relève du moteur fiscal |
| Comptes de trésorerie par mode de règlement | Argument `comptesTresorerie` du moteur (aucun paramètre exposé : banque pour tous les modes, comme avant) |
| Schéma comptable du report sur le patient | Arguments `compteCreance` et `compteProduit` du moteur (inchangés : 706000 / 411110) |

## 5. Non fait, limites

- **Plafond par séjour (S4)** : l'unité se saisit et le cumul existe (`assPlafonnerParSejour`), mais le moteur de répartition de la caisse (`caisse/prise_en_charge.dart`, `caisse/emission.dart`, hors du périmètre de ce chantier) ne l'appelle pas : une garantie « par séjour » plafonne aujourd'hui chaque LIGNE, pas le séjour. Hunk à poser : après `repartir`, pour une pièce rattachée à une admission, `lignes = assPlafonnerParSejour(lignes, dejaConsomme: assConsommeParSejour(admissionId, factures))`, puis recalcul des totaux ; et le libellé `'sejour': 'par séjour'` dans la table `_unitesPlafond` de `prise_en_charge.dart`.
- **Suspension (S3)** : les écrans de M9 la disent ; la caisse l'ignore (`carteValide` de `caisse/prise_en_charge.dart` ne lit pas `suspendue`). Hunk à poser : `carteValide` rend faux quand la couverture en vigueur porte `suspendue == true`.
- **Bon (S5)** : le lien est le NUMÉRO du bon porté par la pièce et ses lignes ; la caisse ne contrôle pas la fiche du bon. Hunk à poser à l'émission : `assRefusBonALaFacturation(bon, assureur, date, bons)`.
- La collection `bonsPriseEnCharge` n'est déclarée ni au registre des modules du magasin ni à la synchronisation (`donnees/magasin.dart`, `sync/pont_activite.dart`) : les bons restent sur le poste qui les saisit tant que ces deux hunks ne sont pas posés.
- Aucun écran ne règle les comptes de trésorerie par mode ni le schéma du report.
- L'avoir d'une facture déjà portée sur un relevé validé n'est pas un mouvement de l'extrait (la correction d'un relevé n'est pas modélisée).
- Les manuels PDF et leurs captures ne sont pas refaits. Le mobile ne connaît rien de cette vague.
