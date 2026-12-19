# Recouvrement des créances d'assurance : bordereau, règlement, rejets partiels, lettrage (06/12/2026)

Source de toutes les exigences ci-dessous : **Direction, 06/12/2026** (demande orale consignée). Les décisions antérieures qui s'appliquent : aucune remise (05/12/2026), AIB au règlement des parts assurées (01/12/2026), facture à la compagnie en brouillon puis validée, normalisation MECeF au choix (05/12/2026).

## 1. Exigences

| N° | Exigence | Source |
|---|---|---|
| R1 | La facture à la compagnie (le bordereau du mois) porte le détail par patient et par passage : date des soins, patient, numéro de police ou de matricule, numéro du bon de prise en charge s'il existe, montant total, part réglée par le patient, net à payer par l'assurance. | Direction 06/12/2026 |
| R2 | Statut de recouvrement : générée (brouillon) → envoyée / déposée → partiellement réglée → soldée, ou en litige. | Direction 06/12/2026 |
| R3 | Règlement global reçu de l'assureur : date, mode (virement, chèque de l'assureur, Mobile Money…), référence, montant encaissé, avec ou sans AIB retenue. | Direction 06/12/2026 ; AIB : 01/12/2026 |
| R4 | Lettrage ligne par ligne : chaque ligne accordée à 100 % par défaut, le comptable ne modifie que les lignes contestées (accordé / rejeté) ; contrôle : total accordé + total rejeté = montant du bordereau. | Direction 06/12/2026 |
| R5 | Motif de rejet obligatoire, pris dans une liste normalisée paramétrable : plafond annuel atteint ; acte non couvert / hors nomenclature ; erreur de taux appliqué par la caisse ; bon de prise en charge absent ou illisible ; carte expirée à la date des soins. | Direction 06/12/2026 |
| R6 | Trois issues pour un montant rejeté : (A) recours, la ligne entre dans la file « Créances à re-soumettre » et dans le bordereau suivant, avec pièce jointe ; (B) report sur le patient, par une facture complémentaire de régularisation à son nom, dossier marqué « Débiteur » avec alerte à l'accueil ; (C) perte sur créance irrécouvrable, écriture comptable, solde définitif. Aucune facture d'origine n'est modifiée. | Direction 06/12/2026 |
| R8 | La facture à la compagnie N'EST PLUS NORMALISÉE (MECeF) : chaque facture individuelle est normalisée sur son montant total à la caisse ; la facture à la compagnie est un relevé récapitulatif de créances qui porte le numéro et le code MECeF de chaque facture individuelle. Les pièces déjà normalisées restent lisibles. | Direction 06/12/2026, `docs/prd/DECISIONS-2026-11-21.md`, « Normalisation MECeF et modes de règlement » |
| R9 | Modes de règlement des assureurs et des tiers : virement, chèque, espèces, Mobile Money (chèque et virement interdits au guichet des patients, permis ici). | Même décision |
| R7 | Indicateurs : taux de rejet par compagnie, par caissier et par service ; encours réel (en attente de paiement, en litige ou recours, irrécouvrable) ; délai moyen de paiement par compagnie ; écran Créances avec filtres avancés (période, compagnie, statut, motif) et export. | Direction 06/12/2026 |

## 2. Existant mesuré avant la modification

- `packages/domaine/lib/src/assurances/ass_facture_compagnie.dart` : brouillon, actualisation, validation, normalisation MECeF au choix, détail figé **par prestation** (pas par passage).
- `ass_regles.dart` (`assReglerMere`) : règlements cumulatifs et datés (date, montant, référence), retenue d'AIB, écriture banque / 411110 ; états `transmise` et `reglee` seulement ; aucun mode de règlement, aucun rejet, aucun lettrage.
- Écran « Facture mère assurance » (`m9/facture_mere.dart`) : brouillons, factures émises, règlement, impression ; écran « Créances assureurs » (`m9/creances.dart`) : balance âgée en lecture seule, sur les parts assurance des factures patients.
- Geste réservé `corriger_facture_tiers` (« avoir, lettrage ») : administrateur, comptable, Direction. Compte 651100 « Pertes sur créances clients » déjà au plan comptable.
- Rien pour : dépôt, mode de règlement, lettrage, motifs de rejet, issues, patient débiteur, taux de rejet, délai de paiement.

## 3. Ce qui est fait

### Domaine (`packages/domaine`)

- `ass_facture_compagnie.dart` : `assPassagesMere` (une ligne par facture patient : date, patient, police, bon s'il existe, total, part patient, net ; service et encaisseur relevés pour les statistiques), figés dans la pièce (`passages`) ; `assPassagesDeLaMere` relit une pièce antérieure depuis ses factures patients. Le brouillon porte les créances re-soumises (`reprises`, `montantReprises`), qui s'ajoutent au montant réclamé ; un bordereau qui ne porte que des reprises est permis.
- `ass_recouvrement.dart` (nouveau) :
  - dépôt (`assDeposerBordereau`), statut de recouvrement (`assStatutRecouvrement` : brouillon, générée, envoyée / déposée, partiellement réglée, en litige, soldée) ;
  - règlement global (`assReglerBordereau`) : complète `assReglerMere` (inchangé) du **mode**, refuse un versement supérieur à l'accordé, solde la pièce quand plus rien n'est ouvert ;
  - lettrage (`assLettrerBordereau`) : seules les lignes contestées se saisissent ; refus nommés `LETTRAGE_RESERVE`, `LETTRAGE_LIGNE_INCONNUE`, `LETTRAGE_LIGNE_EN_DOUBLE`, `LETTRAGE_MONTANT_INVALIDE`, `LETTRAGE_LIGNE_NE_TOMBE_PAS`, `LETTRAGE_MOTIF_OBLIGATOIRE`, `LETTRAGE_MOTIF_INCONNU`, `LETTRAGE_ISSUE_DEJA_PRISE`, `LETTRAGE_NE_TOMBE_PAS` (accordé + rejeté ≠ bordereau), `LETTRAGE_SOUS_LE_REGLE` ;
  - issues : `assIssuePrendreRecours` (pièce obligatoire, aucune écriture), `assIssueReporterSurPatient` (facture complémentaire au nom du patient, écriture débit 706000 / crédit 411110), `assIssuePasserEnPerte` (écriture débit 651100 / crédit 411110, libellé « Perte sur créance irrécouvrable ») ; toutes équilibrées (RG-10), en brouillon, numérotées par la série `assurances.recouvrement` (RCA-AAAA-NNNNN, journal OD) ;
  - file « Créances à re-soumettre » (`assCreancesAResoumettre`, `assReprisesPour`) : dérivée des lettrages, jamais stockée à part ; une créance reprise par un brouillon sort de la file, y revient si le brouillon est archivé ;
  - patient débiteur (`assDettePatient`, `assAlerteDebiteur`) : dérivé des factures complémentaires non soldées, jamais un drapeau stocké (il se lève seul au règlement) ;
  - indicateurs (`assRecouvrement`) : encours, taux de rejet par compagnie, encaisseur, service et motif, délai moyen de paiement, filtres période, compagnie, statut, motif. Un taux sans base et un délai sans règlement sont « non calculables », jamais zéro.
- Paramètres datés (graines **à valider par la Direction**) : `listes.m9.motifsRejet` (les cinq motifs cités, entrées « code=Libellé ») et `listes.m9.modesReglementAssureur` (virement, chèque de l'assureur, espèces, Mobile Money).
- Normalisation fermée (R8) : `assRefusNormalisationMere` refuse d'abord, sous le code `MERE_NON_NORMALISEE` (constante `assNormalisationMereOuverte` à faux) ; le code de la normalisation reste en place, fermé. Chaque passage porte le code MECeF de sa facture individuelle (`numeroMecef`) quand elle est signée.
- Vecteurs : `test/vecteurs/ass_recouvrement.json` (exemple de la Direction : bordereau de 56 000, 29 000 payés, 15 000 reportés sur le patient pour plafond, 12 000 à re-soumettre pour bon manquant ; refus du lettrage ; perte). Tests : `test/ass_recouvrement_test.dart`.

### Poste (`apps/poste`)

- `lib/donnees/facture_compagnie_poste.dart` : `deposerFactureCompagnie`, `reglerFactureCompagnie`, `lettrerFactureCompagnie`, `prendreIssueRejet` (écritures, facture complémentaire, journal d'audit ; un refus n'écrit rien ; chaque geste rend de quoi le défaire par archivage, RG-14).
- `lib/modules/m9/recouvrement.dart` (nouveau) : fenêtres du dépôt, du lettrage et des issues ; section « Recouvrement » de l'écran Créances.
- `lib/modules/m9/facture_mere.dart` : la commande « Normaliser (MECeF) » est retirée (absente pour tous ; une pièce déjà normalisée garde son bloc fiscal à l'écran et à l'impression) ; le brouillon reprend la file à re-soumettre ; l'impression porte le « Relevé récapitulatif des créances — par patient et par passage », avec la colonne « Code MECeF » de chaque facture individuelle, et les créances re-soumises ; colonne « Recouvrement » ; commandes « Marquer envoyée / déposée », « Lettrer ligne par ligne », « Traiter les rejets » (absentes sans le droit ou sans objet) ; règlement avec son mode.
- `lib/modules/m9/creances.dart` : section « Recouvrement » sous la balance âgée (bandeau de filtres de `pil_filtres_stats.dart`, tableaux exportables par le kit).
- `lib/modules/m1/fiche.dart` : pastille « Débiteur » et alerte en tête de la fiche du patient.
- Test : `test/m9_recouvrement_test.dart`.

## 4. Limites connues

**Mise à jour du 06/12/2026 (deuxième vague, `assurance-suivi-bons-relances-06-12.md`)** : les trois premières limites ci-dessous sont LEVÉES (le reste dû déduit les rejets clôturés ; la balance âgée se calcule sur les lignes non lettrées ; la pièce d'un recours est un fichier numérisé), l'écran des relances est repris, et trois des questions de la section 5 (Q5, Q7, Q9) sont devenues des paramètres datés, toujours à valider.

- `assResteDuMere` (moteur `ass_regles.dart`, non modifié ici) ignore les rejets : les écrans qui le lisent encore (tableau de bord et relevé des assurances) affichent le reste dû sans déduire les montants rejetés. Le champ `reliquat` de la pièce, lui, est juste.
- La balance âgée de l'écran Créances reste calculée sur les parts assurance des factures patients ; elle n'est pas recalculée d'après les lettrages.
- La pièce jointe d'un recours est un intitulé saisi ; aucun fichier numérisé n'est attaché.
- L'alerte « Débiteur » paraît sur la fiche du patient ; elle n'est pas répétée dans la file d'attente ni à l'écran de facturation.
- L'émission directe (« Émettre la facture mère », sans brouillon) ne reprend pas les créances à re-soumettre : elles passent par le brouillon.
- Une issue prise ne se défait pas à l'écran (seulement par l'annulation immédiate proposée après le geste).
- Le code MECeF d'une facture patient signée APRÈS la validation du relevé n'est pas figé dans la pièce : l'impression le lit alors sur la facture patient du moment.
- La fiche d'une compagnie garde son champ IFU et les pièces normalisées avant le 06/12/2026 gardent leur état « Normalisée » ; rien n'est réécrit.
- L'écran des relances n'est pas modifié. Le mobile ne connaît pas le recouvrement.

## 5. Questions ouvertes

| N° | Question | Qui tranche |
|---|---|---|
| Q1 | La liste des cinq motifs de rejet et celle des trois modes de règlement sont-elles complètes et bien libellées ? | Direction |
| Q2 | Écriture du report sur le patient : débit 706000 / crédit 411110 (le produit est constaté de nouveau à l'encaissement de la facture complémentaire, comme pour toute facture patient), ou débit 411000 / crédit 411110 ? | Comptable |
| Q3 | Compte de la perte sur créance : 651100 « Pertes sur créances clients » convient-il, et faut-il une provision préalable ? | Comptable |
| Q4 | Compte de trésorerie selon le mode de règlement : aujourd'hui 521000 Banque pour tous les modes, y compris les espèces et Mobile Money. Un règlement en espèces d'un assureur devrait-il débiter la caisse (571000) et entrer dans la session de caisse ? | Comptable |
| Q5 | Qui décide d'une perte sur créance : le geste « corriger une facture à un tiers payeur » (administrateur, comptable, Direction) suffit-il, ou la Direction seule, avec un seuil ? | Direction |
| Q6 | Le recours doit-il porter un fichier numérisé obligatoire, et un délai au-delà duquel il passe en perte ? | Direction |
| Q7 | Le dépôt est-il obligatoire avant tout règlement ? Aujourd'hui il ne l'est pas. | Direction |
| Q8 | Taux de rejet par caissier : l'agent retenu est celui qui a encaissé la facture patient ; faut-il plutôt celui qui l'a émise ? | Direction |
| Q9 | La facture complémentaire de régularisation se normalise-t-elle à son encaissement ? Sa base (la part que l'assureur refuse) est déjà dans la facture d'origine, normalisée en entier depuis le 06/12/2026 : la normaliser de nouveau déclarerait deux fois le même chiffre d'affaires. Aujourd'hui elle suit le circuit d'une facture patient ordinaire. | Direction, comptable |
| Q10 | Écriture du report sur le patient (Q2) à revoir avec la normalisation de la facture entière : le produit étant constaté une fois, l'encaissement de la facture complémentaire ne doit pas le constater de nouveau. | Comptable |
