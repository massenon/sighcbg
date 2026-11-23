# Factures à un tiers (23/11/2026) — décisions BE 1 à BE 12

Portage dans la réplique de la fonction « factures à un tiers » du projet d'origine, en l'adaptant à l'état de CETTE réplique. Rien n'a été copié du dépôt d'origine (données, noms, tarifs, textes) : seules les décisions de la Direction et la méthode ont servi.

## Ce qui existait déjà ici (v33) et qui est réutilisé

Une première « facture à une entreprise » née du RELEVÉ de M9 (`facturesTiers`, type `tiers_payeur`, `FT-AAAA-NNNNN`, émission réservée à la mère, demande déposée par un fileul, impression, avoir `avoirsTiers`, transmission MECeF). Elle n'est ni réécrite ni dupliquée : le nouveau circuit écrit **la même pièce** dans **la même collection** et la lit avec le même geste, la même impression, la même transmission.

## Ce qui est fait

| Décision | Réalisation | Où |
|---|---|---|
| BE 1 droits | Gestes `emettre_facture_tiers` (administrateur, caissier, DAF, comptable) et `corriger_facture_tiers` (administrateur, comptable, DAF). L'ancien `facture_tiers_emettre` est FONDU dans le premier (une seule porte). Le caissier ne décide jamais de l'AIB : la décision exige `aib_tenir` (refus `IMPUTATION_AIB_RESERVEE`) ; sur le circuit du relevé, qui choisit la situation à l'émission, le refus est `AIB_DECISION_RESERVEE`. | `droits/gestes_reserves.dart`, `comptabilite/tiers_payeurs.dart` |
| BE 2 montant dû | Réglage de clinique `tiers.modeMontantDu` (`base_plus_aib` par défaut, `aib_soustrait`), versionné par date, figé sur la pièce à l'émission (`modeMontantDu`, `montantDu`). Défaut d'attente marqué « à confirmer ». | `parametres/definitions.dart`, `tiersMontantDu` |
| BE 4 patients | Une pièce réunit les lignes de PLUSIEURS patients ; une prestation ne se facture qu'à un seul tiers (reste facturable = montant − part assureur − déjà pris ; une ligne sans prix est « non calculable » ; une ligne déjà encaissée ou une facture déjà normalisée est refusée). | `tiersProposer`, `tiersLignesFacturables` |
| BE 6 écritures | À l'émission : débit Clients du montant dû, crédit Prestations (hors taxes), TVA, AIB retenu (compte des Paramètres de l'AIB). L'avoir contre-passe au prorata CUMULÉ (la somme des avoirs refait exactement la facture). Équilibre vérifié (RG-10), brouillon. **D4** : en mode `aib_soustrait` avec un AIB, l'AIB retenu par le tiers serait de l'AIB SUBI : l'écriture n'est PAS passée, la pièce le dit (`ecritureStatut: non_passee`, `ecritureRaison: aib_subi`) et l'avoir n'en passe pas non plus. | `ecrituresFactureTiers`, `ecrituresAvoirFactureTiers` |
| BE 7 créance | Dû − avoirs − lettrages, par tiers ; tranches de la balance âgée lues en base (`tiers.balanceAgeeBorne1Jours` 30 / `…2Jours` 90, paire incohérente = valeurs semées ensemble) ; échéance = date + délai du tiers, sans délai « non calculable » (jamais zéro) ; règlement non lettré dit à part, trop-perçu jamais remboursé ni lettré d'office. | `tiersCreances`, `tiersLettrer` |
| BE 8 numéro | Poste rattaché à une mère : `FT-AAAA-PROV-<poste>-nnnn` ; mère ou poste seul : rang définitif. La mère remplace le provisoire par le rang définitif à la CRÉATION (`tiersNumeroDefinitifDe`, Dart ET banc Node), le fileul le relit ; une pièce émise ne se réécrit plus (`FACTURE_TIERS_FIGEE`, `FACTURE_TIERS_NUMERO_FIGE`). Le format du rang définitif reste celui de la série `caisse.factures-tiers` (5 chiffres, à valider). | `tiersNumeroFacture*`, `mere.dart`, `mere.js` |
| BE 9 assureur | Le tiers de type `assureur` converge avec M9 : la pièce née du relevé reçoit un code de tiers (fiche créée au vol si l'IFU est nouveau), le montant dû, l'écriture ; elle figure à la MÊME créance ; une facture patient réclamée par l'un des circuits (relevé, facture mère, lignes) l'est aussi pour les autres (`FILLE_DEJA_FACTUREE`). **RG-09 est inchangée** : le module ne lit aucune couverture (test), `carteValide` se lit toujours à la date de facturation (test). | `facture_tiers_poste.dart`, `tiers_payeurs_test.dart` |
| BE 11 caisse | Le tiers est facturé AVANT l'encaissement : la pièce émise réduit `partPatient` (et `reliquat`) des lignes prises en charge et note `partTiers` ; la caisse n'encaisse que le reste (test avec le moteur d'encaissement). Un avoir TOTAL rétablit la part. Boutons « Facturer un tiers » aux deux fenêtres d'encaissement (caisse, paiements), note « part facturée à un tiers ». | `TiersPoste.reduirePartPatient`, `m8/caisse.dart`, `m8/paiements.dart` |
| BE 12 avoirs | UNE collection, `avoirs` (type `avoir_tiers_payeur`) ; le registre MECeF la lit seule. L'ancienne `avoirsTiers` est versée dans `avoirs` à l'ouverture (copie, ancienne fiche archivée, RG-14), idempotent. La collection `avoirs` entière ne part plus vers un téléphone (RG-13, aucun écran mobile ne la lit). | `magasin.dart`, `mere.dart`, `mere.js` |
| Écran | `m8-factures-tiers` « Factures à un tiers » (ruban Facturation & Caisse, après « Factures », droits de lecture de « Factures », ajouté par `adapterManifeste`) : factures (brouillon, décision de l'AIB, émission, abandon, avoir, aperçu), tiers, règlements et lettrage, créances. | `m8/factures_tiers.dart` |
| Synchronisation | `tiersPayeurs`, `reglementsTiers`, `lettragesTiers` en famille A (mère Dart, banc Node, pont du poste) ; identifiants préfixés par l'étiquette du poste ; la pièce née des lignes s'écrit sur le poste émetteur ; celle du relevé reste à la mère. | `mere.dart`, `mere.js`, `pont_activite.dart` |

## Preuves

`dart test` du domaine (tiers_payeurs_test : 31 cas dont RG-09, D4, RG-10) ; poste : `tiers_poste_test`, `tiers_ecran_test` (écran et caisse), `tiers_sync_poste_test` (VRAIE mère Dart, deux fileuls hors ligne, rang provisoire puis définitif), `facture_tiers_*` mis à jour ; banc Node `FTR1` (inchangé) et `FTR2` (nouveau) ; cliquets `inventaire-en-dur` (un site toléré, motif écrit) et `roles_en_dur_global_test` (+5, motif écrit).

## Ce qui n'est PAS fait / limites

- Le banc avec la mère Dart (`banc:dart`, `banc:cible`) n'a pas pu être lancé : le binaire `packages/sync_dart/build/mere_bundle` n'est pas construit sur cette machine. La mère Dart est éprouvée en processus par `tiers_sync_poste_test` et `facture_tiers_sync_test`, pas par le banc de bout en bout.
- Le relais Laravel n'est pas touché ; PostgreSQL non éprouvé.
- Un avoir PARTIEL ne rétablit pas la part du patient (seul l'avoir total le fait) : cas rare, à décider.
- La transmission MECeF d'une pièce née des lignes reste à faire depuis la mère (le fileul ne transmet pas, le bouton n'est offert que par l'onglet du relevé de M9) ; l'écran « Factures à un tiers » n'a pas de bouton de transmission.
- Le jeu de démonstration (`apps/poste/assets/donnees/jeu`) n'est pas régénéré : aucune fiche de tiers n'est semée (« rien en dur »).
- Le manuel PDF n'est pas régénéré (sources HTML et `references.json` mises à jour).

## Décisions à prendre

1. **D4 et le mode « AIB soustrait »** : dans ce mode l'AIB retenu par le tiers est de l'AIB subi ; aucune écriture n'est passée. Faut-il lever D4 pour ce cas (compte d'AIB subi, écriture de créance sur l'État), ou garder le mode sans écriture ?
2. **Défaut du réglage `tiers.modeMontantDu`** : « base + AIB » (attente), à confirmer par la Direction.
3. **Largeur du rang** : la série `caisse.factures-tiers` donne `FT-AAAA-NNNNN` (5 chiffres) ; la décision écrit `FT-AAAA-nnnn`. Passer à 4 chiffres par la configuration des séries ?
4. **Poste fileul jamais rattaché** : il attribue un rang définitif local (pas de provisoire) ; deux postes seuls puis rattachés pourraient se heurter. À cadrer au rattachement.
5. **Avoir partiel et part du patient** (voir plus haut).
6. **Facture patient déjà encaissée** : refusée (le tiers se facture avant). Prévoir, ou non, un circuit « tiers facturé après encaissement » (point laissé ouvert par la Direction).
7. **Sortie d'hospitalisation (RG-06)** quand la part d'un tiers solvable est en créance : non traité ; la part du tiers n'est plus dans le reliquat du patient, donc ne bloque pas la sortie : à valider.
