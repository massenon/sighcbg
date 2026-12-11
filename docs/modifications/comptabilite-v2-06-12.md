# Comptabilité (M12) : compléments du 06/12/2026

Manques relevés le 06/12/2026 sur la comptabilité, traités par ordre de priorité. Les règles chiffrées sont au domaine
(`packages/domaine/lib/src/comptabilite/cpa_v2.dart`, vecteurs `test/vecteurs/comptabilite_v2.json`) ; les écrans sont sous
`apps/poste/lib/modules/m12/`. Aucun compte n'est renuméroté, aucun code de journal n'est changé, aucun taux d'AIB n'est écrit
dans le code.

## Ce qui est fait

| Point | Fait |
|---|---|
| 1. Équilibre (RG-10) | `cpaExigerEquilibre` et `cpaRefusEquilibreAuto` : refus nommé `ECRITURE_DESEQUILIBREE` (motif, geste, écart par pièce, au centime). Branché sur les écritures de dépense, la contre-passation, la clôture, la réouverture, le report des à-nouveaux, le paiement de l'AIB. Un brouillon saisi déséquilibré est signalé (badge « Déséquilibrée », compteur, note du tableau de bord) et sa validation reste refusée. Les appels de la caisse sont hors zone : voir « Reste à brancher ». |
| 2. Tableau de bord | Comptes lus par racine (571*, 521*, 411*, 401*), brouillons exclus par défaut (le filtre « Statut » les rend), chiffre d'affaires et charges nets, créances des assureurs séparées de celles des patients. |
| 3. Barème de l'AIB | Plus aucun texte « taux arrêté du barème » ni « non arrêté au barème ». `cpdSignalTauxAibFacture` ne signale plus rien. Le moteur du barème (`cpd_bareme_aib.dart`, `aib.dart`) reste dans le dépôt, sans accès ni appel depuis M12 (fermeture réversible). |
| 4. AIB | Registre unique au taux saisi : à reverser (retenues sur prestations et sur salaires, AIB ajouté à une facture à un tiers payeur) et déductible (AIB facturé par un fournisseur, AIB retenu par un assureur). Filtres mois, type, tiers ou IFU, taux. État déclaratif mensuel et attestation individuelle de retenue imprimables. Paiement comptabilisé par une pièce équilibrée en brouillon. Une échéance AIB validée payée écrit la même pièce. |
| 5. Analytique | Recettes ventilées par le service de chaque ligne de facture. Centres lus dans le référentiel `centresCouts`. Clé de répartition par centre de support (somme à 100 %, refus nommé). Marge par centre ; ce qui ne se répartit pas est affiché à part. |
| 6. Écritures | Filtres période, fourchette de comptes, tiers, montant minimum et maximum, numéro de pièce ou code MECeF, lettrage. Totaux débit, crédit, écart recalculés au filtre. Lettrer et dé-lettrer sur la sélection. Documents numérisés rattachés à la pièce. Export FEC générique. Export « Sage Saari » marqué « à valider par le comptable ». |
| 7. Grand livre et balances | Grand livre auxiliaire par tiers (fourchette de comptes, non lettrées). Balances à six et huit colonnes sur période, comptes soldés masquables. Balance âgée des fournisseurs avec « Non échu ». |
| 10 (partiel). Documents numérisés | Champ « pièce comptable associée », colonne et filtre « lié / orphelin ». |
| Précision du 06/12 | Paramètre daté `comptabilite.comptesTresorerieParMode` (« mode=compte ; … », « * » pour les autres modes), initialisé à `*=521000`. Lu par `cpaCompteTresorerieDuMode`. Branché sur l'écriture du paiement d'une échéance AIB. |

## Reste à faire

| Point | Reste |
|---|---|
| 8. Plan et fiche de compte | Filtres type et statut, sens normal, rattachement analytique, onglets mouvements / N-1 / pièces, extrait de compte imprimé. |
| 9. Journaux | Création d'un journal, statut mensuel ouvert ou clôturé, clôture mensuelle, journal centralisateur imprimé. |
| 10. Dépenses | Bénéficiaire, statut, reçu numérisé. |
| 11. Budgets | Budget par compte, import, alerte, réalisé filtré sur l'exercice du budget, numérotation paramétrée. |
| 12. Immobilisations et banques | Dégressif et écriture de dotation ; import du relevé, rapprochement automatique, régularisation, état de rapprochement. |
| 13. États, exercice, clôture, échéances | Système normal ou SMT, notes annexes, liasse PDF ; devise, décimales, exercice de comparaison ; contrôles de clôture ; TVA au calendrier. |

## Reste à brancher hors de la zone M12

1. `apps/poste/lib/donnees/parcours_caisse.dart` (lignes 140, 378, 517) et `session_caisse_poste.dart` (lignes 126, 175) : appeler
   `cpaRefusEquilibreAuto(lignes, origine: …)` avant chaque `collection('ecritures').inserer`, et rendre le refus au lieu d'écrire.
   Même appel dans `tiers_poste.dart` (307), `facture_tiers_poste.dart` (234), `facture_compagnie_poste.dart` (152, 224) et
   `modules/m11/pai_validation.dart` (78).
2. `apps/poste/lib/donnees/tiers_poste.dart` (219-220) : retirer `situations:` et `versions:` de l'appel à `tiersDeciderAib`
   (arguments devenus facultatifs et ignorés).
3. `packages/domaine/lib/src/assurances/ass_regles.dart` (1161) : remplacer le compte `521000` écrit par
   `cpaCompteTresorerieDuMode(reglage, mode)`, `reglage` étant la valeur du paramètre à la date du règlement.
4. Appelants de `ass_recouvrement.dart` (argument `comptesTresorerie`) : passer `cpaLireComptesTresorerieParMode(reglage)`.
5. `packages/domaine/lib/src/caisse/versements.dart` : `compteTresorerieAttente` et `cpaCompteTresorerieAttente` portent la même
   valeur ; n'en garder qu'une.

## Questions au comptable

1. Plan des clients : garde-t-on `411000` (patients), `411110` et `411200` (assureurs), ou passe-t-on à `4111` et `4112` ? Le
   tableau de bord classe aujourd'hui en « assureurs » les comptes qui commencent par `41111` ou `4112`.
2. Journaux : les codes actuels (ACH, VTE, CAI, BQ, BQE, SAL, IMM, OD, AN, CL) sont-ils ceux de son logiciel ?
3. Comptes de trésorerie par mode de règlement : quel compte pour les espèces, le chèque, le virement, le Mobile Money, le TPE ?
   Tant qu'il n'a pas répondu, tous les modes vont au `521000`.
4. Sage Saari : quel modèle d'import (ordre des colonnes, format de date, séparateur, longueur des comptes, compte de tiers) ?
   L'export proposé porte : journal, date, compte général, compte tiers, référence de pièce, libellé, débit, crédit.
5. Trésorerie du tableau de bord : faut-il ajouter d'autres racines que `571` et `521` (Mobile Money, autres banques) ?
6. Chiffre d'affaires et charges : nets des écritures inverses (avoirs, contre-passations), est-ce la lecture attendue ?
7. AIB : dans quel journal passer le paiement à l'État (aujourd'hui BQE pour la banque, CAI pour la caisse, OD sinon) ?
8. Balance à colonnes : l'ouverture est la somme des à-nouveaux et des mouvements antérieurs à la période ; à confirmer.

## Questions à la Direction

1. Faut-il proposer une valeur de taux d'AIB par flux ? Aujourd'hui les trois taux généraux sont vides (0) et se saisissent.
2. État déclaratif de l'AIB : les deux totaux (à reverser, déductible) sont imprimés séparément, sans compensation. Est-ce voulu ?
3. Attestation de retenue : qui la signe (aujourd'hui le comptable et la Direction) ?
4. Clés de répartition des charges indirectes : qui les arrête, et sur quelle base (chiffre d'affaires, effectif, surface) ?
5. Rattachement des services aux centres analytiques : laboratoire et bloc opératoire doivent-ils être des centres séparés ?
