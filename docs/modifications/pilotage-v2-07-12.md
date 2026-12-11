# Pilotage v2 — relevé du 07/12/2026

Zone : `apps/poste/lib/modules/pil/*`, `dash/*`, `m12/cpc_bfr.dart`, `m12/cpc_cout_activite.dart`, domaine `pilotage/*`, `comptabilite/cpc_bfr.dart`, `tableaux_de_bord/*`, `donnees/certificats_poste.dart`, `cfg/cfa_pieces.dart` (libellés seulement). Appliqué dans les deux dépôts (mêmes hunks ; les lignes propres à chaque clinique ne sont pas touchées).

## 1. Chiffres justes

| Sujet | Avant | Après | Où |
|---|---|---|---|
| Créances des compagnies (BFR, tableau décisionnel, alertes de recouvrement, notifications, Assistant de Direction) | part assureur brute des factures | reste dû RÉEL : lignes ouvertes de M9 (`assLignesOuvertes` : réclamé − règlements − rejets clôturés ; facture non relevée : part assurance − avoir ; facture du personnel exclue) | `cpcCreancesAssureurs`, `cpcBfr(meres:)`, `cpcAlertesRecouvrement(meres:)`, `pilIndicateurs(resteDuReel:)`, `tbbAssistantDirection(meres:)` |
| Stock (BFR, Direction, rotation) | prix de vente par défaut ; `cump` sans repli | PAMP partout (`MethodeValorisation.cump` par défaut, repli prix d'achat) | `cpcBfr`, `pilSortiesValorisees`, `pilIndicateurs`, `pilDirection` |
| Part du personnel (M10) | comptée dans les montants par ligne | DÉDUITE ligne à ligne (`pilMontantImputeLigne`) | `pilMesuresDa`, source « Actes » du TCD, `pilRentabilite` |
| Coût global de l'agent | brut + charges | + carte « Coût global du mois » : coût employeur + primes du lot VALIDÉ (`rhfPrimesPourPaie`) + consommation M10 du mois (bons, produits au PAMP, actes au tarif ; lignes « à valoriser » dites) | `pilConsommationM10Mois`, `pilKpisCoutGlobal` |

Les vecteurs de la maquette restent rejoués : sans `meres` / `resteDuReel`, le calcul d'origine est conservé (écart voulu documenté dans les tests).

## 2. « DA »

- `pil_direction.dart` : « en l'absence de la Direction ».
- `certificats_poste.dart` : le segment `DA` reste la valeur TECHNIQUE du numéro (`…/DA/année`, une pièce émise ne se réécrit pas) ; l'affichage « Direction émettrice » passe par `CertificatsPoste.libelleDirection` (« Direction », « DM / Direction », « DG / Direction »).
- `cfa_pieces.dart` : aide du champ sans l'ancien sigle ; détail par `libelleDirection`. `fiches/fiches.dart` (hors zone, une ligne) : idem.

## 3. Écrans complétés

- Direction : bandeau `FiltresTableauBord` (période, export, impression), comparaison N-1 sur le chiffre d'affaires, KPI encours M9, prise en charge M10, trésorerie de la période (encaissé − dépenses), lien « Décisions en attente » (`adm-validations`, absent si l'écran est fermé au profil).
- Statistiques de la Direction : filtres Pôle et Clientèle (M9 / M10 / particulier, `pilFiltrerDa`), taux de recouvrement et de rejet (`pilTauxRecouvrement`, `pilTauxRejet`), export et impression (PDF).
- TCD : axes « Caissier / encaisseur » et « Mode de paiement », mesure « Part assuré (patient) », sources « Séjours » et « Paie ».
- Administrateur : dernière sauvegarde lue au registre `fichiersSauvegarde` (« Aucune » sinon) ; carte « Certification e-MCF et synchronisation » (mode et boîtier lus en base, pièces en attente / en erreur, liens Tester le boîtier, Transmission, File de synchronisation, Journal).
- Tableau décisionnel : horizon 3 / 6 / 12 mois (à l'ouverture : la période paramétrée), délai de paiement des compagnies (`pilDelaiPaiementAssureurs`).
- Tableaux de bord par poste : RH (rôle actif : congés en attente, congés en cours, contrats à échéance proche selon la règle de l'écran des contrats, badges) ; gestionnaire de stock (lots dans le préavis `stock.delaiPreavisPeremptionJours`) ; pharmacie et caisse (« Vérifier un bon M10 », `apOuvrirVerification`, absent sans le droit) ; accueil (alerte « Débiteur », `assAlerteDebiteur`, réservée à qui voit la couverture) ; Assistant de Direction déplacé dans `dash/tbb_assistant_comptable.dart`.

## 4. Espace patient (décision de la Direction du 07/12/2026)

`dash-patient` retiré de la navigation, de façon réversible : `DonneesNavigation.ecransRetiresParDecision` (le registre des écrans, le widget et les droits restent). L'état « Situation du patient » reste imprimable par `imprimerSituationPatient` (`dash/tbb_patient.dart`) ; il n'existait QUE dans l'Espace patient : la fiche patient (M1) doit l'appeler (hunk à poser par l'équipe M1).

## Reste

Satisfaction au tableau décisionnel ; clés d'imputation paramétrables du coût à l'activité ; bandeau `FiltresTableauBord` et filtres listés des statistiques maternité / imagerie / examens / consultations / bloc / hospitalisations ; responsable maternité, comptabilité (AIB/DGI, CA), agent administratif ; vue sauvegardée du TCD ; seuil d'urgence de péremption à 30 jours (aucun paramètre n'existe, non inventé).

## Droits (non modifiés : `rbac.json` est engendré)

`parRole.comptable` ouvre `dash-da`, `dash-croise`, `m10-cout-agent`, `m12-rentabilite-groupes` ([1,1,1]). Le cahier les réserve à la Direction, à l'administrateur et aux chefs de pôle : retirer ces quatre entrées du rôle `comptable` à la source de la matrice, et les ouvrir en lecture ([1,0,0]) aux rôles de chef de pôle que la Direction désignera.
