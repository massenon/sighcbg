# Comptabilité : référentiel SYSCOHADA (07/12/2026)

La Direction a transmis le 07/12/2026 un référentiel de règles SYSCOHADA révisé, non signé par le comptable
(`docs/prd/DECISIONS-2026-11-21.md`, section « Référentiel comptable SYSCOHADA »). Ses comptes deviennent les **défauts
paramétrables** du logiciel : chacun est un paramètre daté (famille « Comptabilité et recouvrement » des Paramètres),
semé en base, synchronisé, modifiable par une nouvelle version. Tous sont affichés **« à valider par le comptable »**.
Aucun compte n'est écrit dans une règle : le code ne porte que la graine. Une version de plus ne réécrit aucune écriture
déjà passée.

Domaine : `packages/domaine/lib/src/comptabilite/cpa_syscohada.dart` (comptes par rôle, correspondance des journaux,
gabarit Sage Saari, intangibilité, remise en banque, concordance). Vecteurs : `test/vecteurs/syscohada_ecritures.json`
(un par schéma d'écriture), test `test/cpa_syscohada_test.dart`. Poste : onglet « Référentiel SYSCOHADA (à valider) » du
plan comptable (`apps/poste/lib/modules/m12/cpa_referentiel_syscohada.dart`), test `apps/poste/test/compta_syscohada_test.dart`.

## Comptes par défaut (à valider par le comptable)

| Rôle | Paramètre | Défaut |
|---|---|---|
| Créance patient (régularisation d'un rejet reporté sur le patient) | `comptabilite.compteCreancePatient` | 411110 |
| Créance compagnie d'assurance (part assurée) | `comptabilite.compteCreanceCompagnie` | 411120 |
| Créance litigieuse (rejet en recours ou en litige) | `comptabilite.compteCreanceLitigieuse` | 416100 |
| Perte sur créance courante | `comptabilite.comptePerteCreance` | 651100 |
| Perte sur créance HAO (décision tracée de la Direction) | `comptabilite.comptePerteCreanceHao` | 831000 |
| Banque de la remise des chèques et de la télécollecte | `comptabilite.compteBanqueRemise` | 521000 |
| Commission de la télécollecte (TPE) | `comptabilite.compteCommissionTpe` | 631500 |
| Stock (médicaments et consommables) | `comptabilite.compteStock` | 311000 |
| Variation de stock (inventaire) | `comptabilite.compteVariationStock` | 603201 |
| Perte, casse, péremption de stock (603 ou 658) | `comptabilite.comptePerteStock` | 603201 |
| Produit (vente) | inchangé (`caisse.compteProduitAvoir` pour l'avoir) | 706000 |
| AIB retenu par la clinique / AIB subi | inchangé : rubrique « comptes » des Paramètres de l'AIB | 4478 / 4492 |

Trésorerie par mode (`comptabilite.comptesTresorerieParMode`, une ligne par mode ou par opérateur) :

| Mode | Défaut |
|---|---|
| Espèces | 571000 |
| Chèque reçu (tiers, assureurs) | 513000, puis 521000 à la remise |
| TPE / carte | 515000, puis 521000 à la télécollecte (commission 631500) |
| Mobile Money (sans opérateur) | 552000 |
| MTN, Moov, Celtiis | 552100, 552200, 552300 |
| Virement | 521000 |
| Autres modes (`*`) | 521000 |

Codes de journal (`comptabilite.correspondanceJournaux`) : les codes techniques sont gardés (une pièce émise les porte)
et mis en correspondance : ACH → AC, VTE → VE, CAI → CA, BQ et BQE → BQ, SAL, IMM, OD et CL → OD, AN → AN.

Export Sage Saari (`comptabilite.gabaritExportSage`) : colonnes Code journal, Date, N° pièce, N° compte, N° tiers,
Libellé, Débit, Crédit ; ordre, séparateur (tabulation par défaut), format de date (JJMMAA), séparateur décimal et
en-tête réglables. Le fichier s'écrit par « Enregistrer sous ». Pas de format FEC imposé (l'export FEC générique reste).

## Ce qui change dans les écritures

| Point du relevé | Fait |
|---|---|
| 1. Un rôle par compte | La part assurée est débitée au compte de la compagnie en vigueur (411120), marquée `creanceAssureur`, à l'encaissement, à la valorisation d'un prix, et créditée au règlement de la compagnie. Le compte 411110 devient celui des patients. Les écritures passées ne sont pas réécrites : une créance d'assureur constatée avant au 411110 est encore reconnue (pas de double constatation), une issue de rejet la solde là où elle est, et l'onglet du plan affiche l'**état de concordance** (solde ancien, solde du compte de la compagnie) avec un reclassement OD en brouillon, sur décision du comptable. |
| 2. Trésorerie par mode | La correspondance mode → compte s'applique à l'encaissement (mode de la pièce), aux versements (type, puis opérateur Mobile Money), à l'avoir remboursé en espèces, au règlement d'une compagnie, à l'échéance d'AIB. La fiche d'un type de versement qui porte un compte prime ; un type semé reçoit le compte de la correspondance. Un poste déjà installé garde sa version (« tous les modes au 521000 ») jusqu'à ce que le comptable règle la sienne : rien ne change pour lui sans geste. Remise des chèques (513 → 521) et télécollecte (515 → 521, commission 631) : commandes de l'onglet du plan comptable, pièce BQ en brouillon. |
| 3. Rejets | Report sur le patient : transfert créance compagnie → créance patient (411120 → 411110), jamais une vente ; la facture de régularisation porte `creanceTransferee` et son encaissement solde la créance du patient sans recréditer le 706. Recours : reclassement en 4161 (416100), retour au compte de la compagnie au premier règlement du bordereau qui reprend la créance. Perte : 6511 (651100) ; 831 seulement avec la décision tracée de la Direction (`hao`, `decideurDirection`, `decisionHao`), sinon refus nommé `PERTE_HAO_DECISION_REQUISE`. Jamais « remise ». |
| 4. Pertes de stock | Perte, casse, péremption : charge du paramètre (603201 par défaut, ou un 658), contre le stock (311000) ; inventaire : variation de stocks (603201). Plus jamais 651100. Le tableau « Automatisation des écritures » montre ces graines. |
| 5. AIB | Vérifié : retenue (paie, prestations, factures à un tiers) au compte « AIB retenu » des Paramètres de l'AIB (graine 4478) ; AIB subi (règlement d'une compagnie qui retient, facture fournisseur) au compte « AIB subi » (graine 4492). Le 447000 de la paie porte l'ITS, l'ORTB et la VPS, pas l'AIB. Aucun changement. |
| 6. Journaux | Correspondance documentée et paramétrable (colonne « Code documenté » de l'écran des journaux, reprise par l'export Sage). Écriture validée intangible, tenue au moteur (`cpaGardeEcritureValidee` sur la collection `ecritures`) : ni archivage, ni changement de compte, montant, date, journal, libellé ou statut ; la correction passe par la contre-passation. Une dépense dont l'écriture est validée n'offre plus « Modifier » ni « Archiver ». |
| 7. Export Sage Saari | Gabarit paramétrable, « Enregistrer sous ». |

## Ce que le comptable doit confirmer

1. Chaque compte du tableau ci-dessus (rôles, trésorerie par mode, journaux).
2. Les numéros des sous-comptes par banque (521…) et par opérateur Mobile Money (552…).
3. 603 ou 658 pour les pertes et péremptions de stock ; le compte de stock des consommables (31 ou 32).
4. Le gabarit exact d'import de son Sage Saari (colonnes, séparateur, date, décimales, montant nul vide ou à zéro, N° tiers).
5. Le reclassement des créances d'assurance écrites au 411110 avant le 07/12/2026 (état de concordance).
6. Le moment du retour de la créance litigieuse au compte de la compagnie (aujourd'hui : premier règlement du bordereau qui la reprend).

## Reste et limites

- Comptes absents du plan livré (411120, 416100, 513000, 515000, 552xxx, 631500, 831000) : l'onglet les propose et les
  crée par un geste sur un poste installé ; le générateur du jeu les ajoute au plan (`tool/jeu_baguidi/socle.dart`). Le jeu
  livré (`assets/donnees/jeu`) n'est PAS régénéré ici : `generer_jeu_baguidi_test` (jeu livré = générateur) échouera tant
  que `flutter test tool/generer_jeu_baguidi.dart` n'aura pas été relancé (plan, écritures, types de versement).
- La perte HAO n'a pas encore de case à l'écran du recouvrement : le domaine la porte, le poste passe la perte courante.
- Le procès-verbal d'une perte de stock n'est pas vérifié ici (circuit existant des pertes, M6).
- Les vecteurs de la maquette (encaissement, prise en charge du personnel, règlements de la facture mère) gardent l'ancien
  plan : ils rejouent l'arithmétique avec lui (écart voulu, dit dans les tests).
