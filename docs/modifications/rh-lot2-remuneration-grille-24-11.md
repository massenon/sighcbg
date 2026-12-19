# RH, lot 2 : rémunération, validation, grille salariale, prime d'ancienneté, carrière (24/11/2026)

Branche `tr-t33`. Domaine Dart pur et vecteurs : ni écran, ni magasin, ni synchronisation (lots suivants). Source des décisions : `docs/prd/DECISIONS-2026-11-21.md`, section « Module RH : réponses de la Direction du 24/11/2026 » (elle fait foi sur le PRD).

## Ce qui est livré

| Fichier | Contenu |
|---|---|
| `packages/domaine/lib/src/rh/remuneration.dart` | `LigneRemuneration`, `proposerRemuneration`, `deciderRemuneration`, `proposerAnnulationRemuneration`, `ligneEnVigueur`, `salairePourPaie`, `statutEffectifRemuneration` |
| `packages/domaine/lib/src/rh/grille_salariale.dart` | `GrilleSalariale`, `grilleParDefaut` (structure semée en JSON), `salaireDeGrille`, `echelonAtteint`, `controlerGrille`, `feuilleCalculGrille`, `grilleEnVigueur` |
| `packages/domaine/lib/src/rh/prime_anciennete.dart` | `ParametresPrimeAnciennete` (graine de la maquette), `primeAnciennete`, `primeAncienneteALaDate`, `congesAnciennete` |
| `packages/domaine/lib/src/rh/frise_carriere.dart` | `friseCarriere`, `AffectationCarriere` (interface minimale), `EvenementCarriere` |
| `packages/domaine/lib/src/import/jeux_import_rh.dart` | `jeuGrilleSalariale` : classeur d'import de la grille (format du moteur d'import) |
| `packages/domaine/lib/src/paie/pai_moteur.dart` | `PaiEntrees.lignesRemuneration`, `PaiCalcul.salaireSource` / `salaireLigneId` / `salaireNonValide` |
| `packages/domaine/test/vecteurs/rh_remuneration.json`, `rh_grille.json`, `rh_prime_anciennete.json` | vecteurs rejoués par `packages/domaine/test/rh_lot2_remuneration_test.dart` |

## Règles

- **Une augmentation est une nouvelle ligne datée**, jamais l'écrasement (RG-14). Annuler une ligne validée = une nouvelle ligne d'annulation (`type: annulation`, `annuleLigneId`), motivée, qui suit le même circuit ; la ligne visée devient « annulée » par dérivation (statut effectif), elle reste dans l'historique.
- **La ligne en vigueur** à une date est la dernière ligne VALIDÉE (non annulée) dont la date d'effet est ≤ cette date. À date d'effet égale : la plus tardivement validée, puis l'identifiant (ordre déterministe, indépendant de l'ordre du magasin).
- **Circuit** : proposition par qui détient le geste de proposition ; validation (ou refus motivé) par un second agent, jamais l'auteur (`VALIDATEUR_EST_AUTEUR`, comparaison sans casse ni espaces), qui détient le geste de validation. Les droits arrivent en booléens calculés par l'appelant (`DroitsGestes.peut`) : aucun nom de rôle dans le module.
- **Refus nommés** (code, motif, geste) : `GESTE_RESERVE`, `AGENT_REQUIS`, `AUTEUR_REQUIS`, `MONTANT_INVALIDE`, `DATE_INVALIDE`, `DATE_EFFET_ANTERIEURE_A_EMBAUCHE`, `MOTIF_REQUIS` (motif absent ou inconnu, motif « autre » ou baisse sans précision, refus ou annulation sans motif), `LIGNE_DEJA_TRAITEE`, `LIGNE_INTROUVABLE`, `VALIDATEUR_EST_AUTEUR`, `PAIE_DEJA_VALIDEE` (avec `periode`).
- **Rétroactivité** permise, sauf si le mois de la date d'effet est ≤ la dernière période de paie VALIDÉE (`dernierePeriodeValidee`, `AAAA-MM`, fournie par l'appelant). Le contrôle est refait à la validation (une paie a pu être validée entre-temps) ; refuser reste permis. Pas de rappel de salaire (plus tard), pas d'écriture comptable propre (la paie comptabilise).
- **Jamais l'horloge** : la date du jour est un paramètre (`aujourdhui`) ; le drapeau « rétroactive » en découle.

## Grille salariale réglable

Version DATÉE (jamais écrasée) : catégories ordonnées, échelons, coefficients relatifs, règle de passage d'échelon par durée, valeur de référence saisie par la clinique (valeur du point, ou salaire de base de référence : coefficient 100 = ce salaire). Salaire = coefficient × valeur de référence, arrondi au franc. **Valeur de référence vide ou nulle : « non calculable »** (jamais zéro, jamais inventé), y compris dans la feuille de calcul expliquée.

Structure par défaut (proposition d'expert RH, **« à valider »**, aucun document de la clinique, aucun montant en francs) : six catégories C1 à C6 de coefficients relatifs 100, 125, 155, 195, 250, 330 à l'échelon 1 ; cinq échelons, pas de 3 % du coefficient de la catégorie ; passage biennal (24 mois). Elle est portée par `grilleStructureSemence` (JSON, comme `paiBaremeItsSemence`) pour que le cliquet « valeurs en dur » ne la compte pas ; la Direction la règle ou la remplace par l'import.

**Classeur d'import** (`jeuGrilleSalariale`) : une ligne par échelon (catégorie, échelon, coefficient, date d'effet, durée facultative), aucun montant. Un fichier = UNE version datée ; la valeur de référence de la version en vigueur est reprise (vide si aucune). Refus : `DATES_DIFFERENTES`, `VERSION_DEJA_TENUE`, `ECHELONS_NON_CONSECUTIFS`, `COEFFICIENT_DECROISSANT`. Jeu restreint (rémunération, RG-13). **Point de jonction** : il n'est pas encore dans la liste `jeuxImport` : son écran `imp-grille-salariale`, son entrée au manifeste et ses droits viendront avec le lot des écrans (les cliquets de parité exigent qu'un jeu listé ait son écran). Il se rejoue aujourd'hui par `analyserLignes` / `appliquer`.

## Prime et congés d'ancienneté

Paramètres datés : taux par année (%), seuil (années), plafond (% du salaire de base, aucun par défaut), paliers de congés (aucun par défaut : « non paramétré », jamais zéro). Seule graine : celle de la maquette déjà portée par le moteur de paie (2 % par an dès 2 ans), marquée « à valider ». Sans plafond, `primeAnciennete` est identique à `paiPrimeAnciennete` (vecteur de parité). Taux, seuil ou salaire absent : non calculable. Les autres primes restent celles de `grillePrimes` (déjà réglable), inchangées.

**Point de jonction avec le lot 1** : l'ancienneté n'est pas recalculée ici. `primeAnciennete` reçoit les années en paramètre ; `primeAncienneteALaDate` reçoit la formule UNIQUE du lot 1 (`(dateEmbauche, dateRef) → années entières`) en fonction injectée. À la fusion : lui passer `ancienneteEnAnnees` du lot 1, et faire lire cette formule au moteur de paie à la place de `paiAnciennete` (`pai_moteur.dart`, ligne `final ans = paiAnciennete(employe, aujourdhui)`, laissée intacte pour ne pas casser `rh.json` ni les références de paie).

## Frise de carrière

`friseCarriere` fusionne, chronologiquement (ordre déterministe à date égale), affectations (interface `AffectationCarriere`, début et fin éventuelle), lignes validées non annulées (un motif « promotion » donne un événement `promotion`), évaluations (une retenue `prelevementPct` > 0 donne en plus un événement `sanction`), sanctions, formations, missions et promotions : date, type, libellé, détail, montant. Sans le droit de consultation de la rémunération (booléen), le montant est `null`, `montantMasque` vrai et le détail ne cite ni montant ni taux (RG-13). Entrées sans date lisible écartées, jamais datées d'office.

## Lecture par la paie

`paiCalculer` lit le salaire de base sur la ligne validée en vigueur au PREMIER JOUR de la période (la même date que les taux datés, `paiDateTauxBulletin`), jamais l'horloge. **Repli** : aucune ligne validée à cette date, ou `lignesRemuneration` vide : salaire du dossier, `salaireSource = dossier_non_valide` (`PaiCalcul.salaireNonValide`), à dire sur le bulletin (écran : lot suivant). Avec la source `ligne_validee`, `salaireLigneId` nomme la ligne. Les lignes archivées sont ignorées.

Conséquence assumée : une augmentation datée du 15 du mois ne joue qu'à partir de la période suivante (date de la période = 1er jour). Sans aucune ligne, les bulletins sont identiques à ceux d'avant le lot (test de non-régression ; `paie_test.dart`, `paie_baremes_dates_test.dart`, `paie_bascules_test.dart`, `paie_vacations_attente_test.dart` verts).

Non branché (lot 3, persistance) : `entreesPaie` (`apps/poste/lib/modules/m11/pai_commun.dart`) et `_i29` (`ast_executeurs.dart`) ne passent pas encore `lignesRemuneration` (la collection `remunerations` n'existe pas encore). Le taux horaire des heures supplémentaires et le plafond d'une avance lisent toujours le salaire du dossier (ils ne sont pas à la date d'une paie) : le champ du dossier devient un rappel aligné par la migration du lot 3.

## Gestes : point de jonction avec le lot 1

`rh_proposer_remuneration`, `rh_valider_remuneration` et `rh_consulter_remuneration` ne sont PAS déclarés dans `gestes_reserves.dart` par ce lot (le lot 1 les déclare : RH, DAF et Direction par défaut pour la validation, réglables). Ce module les référence par leur identifiant littéral (`gesteRemunerationProposer`, `gesteRemunerationValider`, `gesteRemunerationConsulter`). À la fusion : remplacer ces trois constantes par celles du lot 1 et rapprocher les deux déclarations.

## Vérification

```
cd packages/domaine && dart test test/rh_lot2_remuneration_test.dart test/valeurs_en_dur_cliquet_test.dart test/paie_test.dart test/paie_baremes_dates_test.dart
```

Suite complète du domaine : 5 échecs avant correction du cliquet, 3 restent et sont **antérieurs** au lot (mesurés aussi dans le dépôt principal sans mes fichiers) : `cfb_regles_test` (référentiels statiques), `mecef_imprimante_modes_test` (ELTRADE CC300), `pat_certificat_variables_test` (écran inconnu `m14-soignant-fiche`). Non vérifié : suite du poste (non lancée), banc de synchronisation, écrans.
