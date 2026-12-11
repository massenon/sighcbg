# MECeF : la facture entière est normalisée (06/12/2026)

Source : `docs/prd/DECISIONS-2026-11-21.md`, section « Normalisation MECeF et modes de règlement (Direction, 06/12/2026) ». Cette note dit ce qui a changé dans le moteur fiscal et au guichet de « Nouvelle facture », ce qui reste à valider, et ce qui n'est pas fait.

## 1. Base MECeF = la facture entière

| Avant | Depuis le 06/12/2026 |
|---|---|
| Base = part réglée par le patient ; une pièce 100 % assureur ne se normalisait pas. | Base = montant net total de la pièce, part de l'assureur comprise. Une pièce dont le patient ne doit rien se normalise aussi, dès l'émission. |
| `baseMecef` suivait les encaissements. | `baseMecef` est le total de la pièce ; elle ne dépend plus de ce qui est encaissé. |

- La **part du personnel** (soins gratuits) reste **hors base**. Tranché le 06/12/2026 : la prise en charge du personnel n'est **pas fiscalisée** (voir la section 7).
- La part de l'assureur est dite à l'API e-MECeF comme un **paiement en créance** : type `CREDIT` du référentiel e-MCF, à défaut `AUTRE`. Si le référentiel ne porte ni l'un ni l'autre, la transmission refuse (`MECEF_MODE_PART_ASSUREUR_ABSENT`) ; aucun code n'est inventé. Correspondance à valider avec la DGI.
- **Double assurance** (proposition à valider par la Direction) : la facture n°1 (rang 1) est normalisée sur son montant brut ; la facture n°2 (rang 2) ne se normalise pas (`statutMecef: sans_objet`, `baseMecef: 0`, refus nommé `FACTURE_RANG2_NON_NORMALISEE` si on le demande) et reçoit le numéro et le code MECeF de la n°1 (`mecefParenteNumero`, `numeroMecefParente`, `codeMecefDgiParente`, `nimMecefParente`) dès que la n°1 est réellement normalisée.
- La facture normalisée imprimée (`factureNormalisee`) ne somme plus la part du personnel : total et net à payer sont le montant imputé, une ligne « Prise en charge du personnel (gratuite, hors base) » le dit.
- Vecteurs recalculés (la maquette n'est pas dans ce dépôt) : `mecef_montants.json` (224 ventes), `emission.json`, `encaissement.json`, `double_assurance.json` ; nouveau `mecef_facture_entiere.json` (écrit à la main).

## 2. Groupe de taxe par ligne

- Nouveau réglage daté `mecef.emecef.groupesTaxeParCategorie` (famille `mecef`, texte « catégorie=GROUPE ; … »). **Graine vide, à valider** avec la DGI et l'expert-comptable : toute ligne prend alors le groupe global `mecef.emecef.groupeTaxe`.
- Le groupe est **figé sur chaque ligne à l'émission** (`groupeTaxe`), envoyé par ligne à l'API, et figé à la validation sur une ligne qui n'en portait pas. Le ticket lit `ligne['groupeTaxe']`.

## 3. Avoirs réellement transmis

- L'avoir d'une facture normalisée est envoyé comme **facture d'avoir** (`FA`), référence = code MECeF/DGI de la facture de vente ; il reçoit son propre code (`transmettreAvoirEmecef`). Tant que rien n'est rendu il reste « en attente » ou « rejeté », avec le motif : il ne se dit jamais « transmis ».
- L'**annulation** d'une facture normalisée (`enregistrerOperation`, nature « Annulation ») émet un **avoir MECeF** pour tout ce qui reste de la pièce ; son statut fiscal n'est plus basculé à « rejeté » (écart E11 corrigé). Refus nommé `ANNULATION_DEJA_CONTREPASSEE` si les avoirs couvrent déjà tout.
- `avoirMecef` ne rend plus une fiche « valide » d'office.

## 4. Journal fiscal

- Nouveau fichier `apps/poste/lib/donnees/journal_fiscal_poste.dart` : `journaliserEvenementFiscal` **ajoute** une fiche à la collection `journalFiscal` (horodatage à la seconde, utilisateur, poste). Modification et archivage refusés au moteur (`JOURNAL_FISCAL_INALTERABLE`). Le jeton n'y entre jamais (`epurerJeton`).
- Événements écrits : demande de signature, validation DGI, rejet, retransmission, avoir, changement de NIM.

## 5. Guichet « Nouvelle facture »

- Chèque et virement absents des modes de règlement (réservés aux assureurs et aux tiers).
- Code de la remise exceptionnelle retiré, ainsi que l'affichage « · remise » (aucune remise).
- Alerte « Débiteur » dès la sélection du patient, avec le montant de la régularisation impayée (même source que la fiche du patient : `assDettePatient`).

## 6. Client libre (RL-CL-01 à RL-CL-12)

- Il règle **100 % au comptant** : total encaissé = total de la facture, sinon refus nommé `CLIENT_LIBRE_COMPTANT` (« Un Client libre doit régler 100 % au comptant ; pour un différé, ouvrir un dossier patient »). Plusieurs modes sont permis si leur somme fait 100 %.
- Reliquat, paiement partiel et différé sont absents de l'écran pour lui. Ni chèque ni virement (`CLIENT_LIBRE_SANS_CHEQUE_NI_VIREMENT`), ni crédit patient, avance ou caution (`CLIENT_LIBRE_SANS_CREDIT`).
- Son avoir est un **remboursement direct en caisse** : un avoir en crédit patient est refusé (`AVOIR_CLIENT_LIBRE_SANS_CREDIT`) ; l'annulation et l'avoir MECeF prennent d'office le remboursement en espèces.
- « Convertir en dossier patient » : la règle est au domaine (`convertirClientLibreEnPatient`), refusée dès que la facture est normalisée (`CONVERSION_FACTURE_NORMALISEE`). **Le bouton n'est pas posé** : il relève de l'écran « Factures ».
- Comptabilité (tiers générique 411110, lettrage immédiat) : non touchée ici, elle relève du lot comptable.

## 7. Prise en charge du personnel : non fiscalisée

- Une pièce dont la part du personnel fait 100 % (`estBonPriseEnChargePersonnel`) n'appelle jamais l'e-MCF, ne consomme ni code, ni NIM, ni compteur, n'écrit rien au journal fiscal ni sur la pièce (`normaliserVente` et `transmettreEmecef` l'ignorent ; `preparerNormalisation` refuse `SANS_BASE_MECEF`).
- Son ticket est le **bon de prise en charge interne** (gabarit 80 mm de la Direction du 06/12/2026), dans `impression/ticket.dart` : `lignesBonPersonnel(EntreeBonPersonnel)`. Huit blocs : identité de la clinique ; bandeau encadré d'une seule ligne, « BON DE PRISE EN CHARGE INTERNE » ; n° du bon, date et heure, opérateur ; agent titulaire puis bénéficiaire soigné (« Lui-même (Titulaire) », ou nom, lien et n° de dossier) ; tableau des prestations (médicaments marqués « * ») ; valorisation statistique, prise en charge 100 %, net à payer 0 FCFA ; contrôle interne ; formule de pied de l'identité.
- Le QR est interne : `qrBonPersonnel` rend `M10|<sigle de la clinique>|<n° du bon>|<matricule>|<date ISO>|<montant statistique>`, répété en clair (« ID : … »). Jamais un code MECeF. Le bon ne porte ni NIM, ni compteurs, ni code MECeF/DGI, ni groupe de taxe, ni mention « normalisée ».
- Pour le lot M10 : `bonPersonnelDePiece(piece, numero:, date:, agent:, beneficiaire:, lien:)` construit le bon depuis une pièce ; `entreeBonPersonnel(bon)` le passe au circuit du ticket ; au poste, `imprimerBonPersonnel` (aperçu) et `telechargerBonPersonnelPdf` (nom proposé `Bon_M10_<n°>.pdf`) dans `apps/poste/lib/impression/bon_personnel.dart`. **Aucun écran ne les appelle encore.**
- Le n° du bon est passé par l'appelant : la **série de numérotation propre au bon M10 n'est pas déclarée** (elle relève des semences de numérotation).
- Écart avec le gabarit : le tableau du rouleau n'a qu'une colonne étroite ; les cellules sont dans l'ordre désignation, quantité, service, valeur, pas désignation, service, quantité, valeur.

## Ce qui reste à faire ou à trancher

| Point | Qui tranche ou qui fait |
|---|---|
| Poser « Convertir en dossier patient » à l'écran « Factures » ; brancher l'impression du bon du personnel ; déclarer la série de numérotation du bon M10 | Lots caisse, M10 et numérotation |
| Écritures du client libre : tiers générique 411110 et lettrage immédiat | Lot comptable |
| La facture n°2 d'une double assurance reste-t-elle non normalisée ? | Direction |
| Type de paiement e-MCF de la part assureur (`CREDIT`, à défaut `AUTRE`) | DGI, expert-comptable |
| Correspondance catégorie de prestation → groupe de taxe | DGI, expert-comptable |
| Une facture à crédit patient (rien d'encaissé) se normalise-t-elle dès l'émission ? Aujourd'hui elle attend le solde de la part du patient. | Direction |
| Brancher `transmettreAvoirEmecef` dans `ecrireAvoirEmis` (`m8/commun.dart`) pour les avoirs nés de « Remboursements » et de l'écran MECeF ; aujourd'hui seul l'écran « Factures d'avoir » transmet. | Lots caisse et écrans MECeF |
| Poser la garde d'inaltérabilité de `journalFiscal` dans `magasin.dart` et inscrire la collection à la synchronisation | Lots magasin et synchronisation |
| Une pièce 100 % personnel reste « impayée » (reliquat 0) et compte dans les impayés : elle naît dans la consultation, l'imagerie et le patient externe | Lots de ces moteurs |
| Mode boîtier : aucun appareil n'émet, factures et avoirs restent en attente de certification | Fournisseur du boîtier |
| Le jeu de démonstration et ses fixtures portent encore l'ancienne `baseMecef` (une pièce émise n'est jamais réécrite) | Lot du générateur du jeu |
