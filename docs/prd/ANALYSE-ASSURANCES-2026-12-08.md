# Analyse — Assurances : rejets, encaissements, assurance du personnel, compagnies partenaires (08/12/2026)

Objet : confronter les demandes de la Direction du 08/12/2026 (ruban « Assurance ») à l'existant du dépôt et aux décisions datées (`DECISIONS-2026-11-21.md`, qui font foi), puis dire ce qui est appliqué, ce qui reste, et qui tranche.

Lecteurs : la Direction (périmètre, listes, seuils), le comptable (comptes proposés, lettrage), l'équipe (reste à faire).

## 1. Sources

| Source | Nature | Autorité |
|---|---|---|
| Demandes de la Direction du 08/12/2026 (écran « Rejets & contestations », écran « Encaissements & ventilation », rangée « Assurance du personnel ») | Demande écrite de la Direction | Fait foi pour le périmètre |
| Décision de la Direction du 08/12/2026 (même jour, plus tard) : les écrans de l'assurance du personnel QUITTENT le ruban RH pour le ruban Assurance, sans double accès | Arbitrage | Remplace la demande 3 (double accès) |
| Spécification « Compagnies partenaires » et « Fiche compagnie d'assurance » (08/12/2026) | Spécification reçue | S'applique sous réserve des décisions datées |
| Décisions du 01/12 (AIB), 05/12 (aucune remise), 06/12 (MECeF, modes, recouvrement, seuil de perte), 07/12 (SYSCOHADA, comptes validés, encaissement cas B, quatre cartes) | Arbitrages datés | Font foi en cas de conflit |

## 2. Existant mesuré (avant cette passe)

| Besoin | État | Où |
|---|---|---|
| Lettrage ligne par ligne (accordé / rejeté, motif normalisé obligatoire) | EXISTANT | `ass_recouvrement.dart` (`assLettrerBordereau`), écran « Facture mère assurance » |
| Trois issues d'un rejet : recours (416100), report sur le patient (411110, facture de régularisation), perte (651100 sous seuil, HAO 831000 sur décision de la Direction) | EXISTANT | `assIssuePrendreRecours`, `assIssueReporterSurPatient`, `assIssuePasserEnPerte` |
| File « Créances à re-soumettre », reprise dans le brouillon suivant | EXISTANT | `assCreancesAResoumettre`, `assReprisesPour` |
| Retour 416100 → 411120 | PARTIEL | Automatique au premier RÈGLEMENT du bordereau qui reprend la ligne ; pas à l'acceptation du recours |
| Règlement d'une facture à la compagnie avec AIB (retenue → 449200 ; ajoutée → 447000), compte du mode (virement 521100) | EXISTANT | `assReglerMere`, `assReglerBordereau` |
| Virement global réparti sur plusieurs relevés | PARTIEL | « Règlement global » (`assRefusReglementGlobal`, `reglerGlobalCompagnie`) : un seul taux d'AIB pour tout le virement, ni frais bancaires, ni reste non affecté |
| Liste des rejets dossier par dossier, toutes factures confondues | PARTIEL | Onglet « Règlements & rejets » de la fiche compagnie, section « Recouvrement » des créances ; aucun écran dédié |
| Fiche compagnie : IFU, RCCM, adresse, courriel, médecin-conseil, facturation, délai contractuel, plafond d'encours, mode de facturation, bon exigé | EXISTANT | `m9/compagnies.dart` |
| Statut contractuel, suspension du tiers payant | ABSENT | (seule la suspension d'une COUVERTURE d'assuré existait) |
| Pièces exigées par dossier | ABSENT (hors bon exigé) | |
| Échéance = dépôt + délai | EXISTANT | `assEcheance` (balance âgée, relances) |
| Assurance du personnel : écran fusionné, répertoire, fiche agent, bons, vérification | EXISTANT au ruban RH | `donnees_navigation.dart` |

## 3. Statut de chaque exigence

Légende : DOCUMENTÉ (une demande ou une décision le porte), PROPOSÉ (proposition à valider, destinataire nommé), ARBITRÉ (décision datée).

### Demande 1 — Rejets & contestations

| Exigence | Statut | Réponse |
|---|---|---|
| Écran dans le ruban Assurance, rejets dossier par dossier | DOCUMENTÉ | FAIT : `m9-rejets` (droits de « Créances »), lit `assRejetsATraiter` |
| Motifs : carte expirée, acte exclu, absence de signature, dépassement de plafond, autre — liste paramétrable | DOCUMENTÉ | FAIT : la liste `listes.m9.motifsRejet` reçoit « Absence de signature » et « Autre motif » ; « Autre » exige une précision (`LETTRAGE_PRECISION_OBLIGATOIRE`). « Dépassement de plafond » = « Plafond annuel atteint » (existant) |
| (a) recycler / corriger et refacturer sur la facture mère suivante | DOCUMENTÉ | EXISTANT réutilisé : issue « Recours » + file à re-soumettre |
| (b) créance directe sur le patient (411110) | ARBITRÉ (07/12) | EXISTANT réutilisé |
| (c) perte : 651100 sous seuil ; au-delà ou 831000 : Direction | ARBITRÉ (06/12, 07/12) | EXISTANT réutilisé (seuil `recouvrement.seuilAutorisationPerte`, vide = tout à la Direction) |
| Contestation / litige : 416100 puis retour 411120 si recours accepté | ARBITRÉ (07/12, point 6) | FAIT : geste « Recours accepté par l'assureur » (`assRecoursAccepte`), écriture 411120 / 416100, jamais deux fois (même marque que le retour automatique) |
| Écritures équilibrées, journalisées, refus nommés | Invariant RG-10, RG-12 | Contrôle d'équilibre du domaine + `cpaRefusEquilibreAuto` avant écriture ; journal |
| Ne pas créer un second circuit | DOCUMENTÉ | Aucune règle refaite : l'écran appelle les issues existantes |

### Demande 2 — Encaissements & ventilation

| Exigence | Statut | Réponse |
|---|---|---|
| Saisie des bordereaux de règlement reçus | DOCUMENTÉ | FAIT : `m9-encaissements`, collection `bordereauxReglementAssureur` |
| Virement / chèque global affecté à plusieurs factures mères (lettrage 411120) | DOCUMENTÉ | FAIT : `assVentilerReglement` appelle la règle EXISTANTE du règlement pour chaque part |
| Affecter à des lignes de dossiers | DOCUMENTÉ | Par le lettrage existant (accordé / rejeté par ligne) ; le versement s'impute aux lignes accordées, de la plus ancienne à la plus récente (`assLignesOuvertes`) |
| Retenues à la source : AIB subi 449200 selon la règle existante | ARBITRÉ (01/12) | FAIT : taux SAISI à chaque facture, « retenue par l'assureur » ou « ajoutée par la clinique » ; aucun taux proposé |
| Frais bancaires : compte à proposer « à valider par le comptable » | DOCUMENTÉ | FAIT : paramètre `assurances.compteFraisBancaires`, graine 631800, PROPOSÉ, dit en petit à l'écran |
| Écart non affecté (reste à ventiler) | DOCUMENTÉ | FAIT : crédité au compte d'attente `assurances.compteAttenteReglement` (graine 471000, PROPOSÉ, à valider par le comptable), ventilé plus tard (`assVentilerReste`) |
| Banque 521100 | ARBITRÉ (07/12) | Correspondance mode → compte existante (virement 521100, chèque 513000) |
| Réutiliser le règlement de facture mère existant | DOCUMENTÉ | FAIT (aucune écriture de règlement réécrite) |

### Demande 3 — Assurance du personnel au ruban Assurance

| Exigence | Statut | Réponse |
|---|---|---|
| ~~Double accès RH + Assurance~~ | ~~DOCUMENTÉ~~ | Remplacé le même jour par la ligne suivante |
| TOUS les écrans de l'assurance du personnel quittent le ruban RH pour une rangée « Assurance du personnel » du ruban Assurance, une seule entrée, droits inchangés | ARBITRÉ (08/12) | FAIT : étape 11 ter de `adapterManifesteJson`. Écrans : « Assurance du personnel » (`m10-assurance-personnel`, écran fusionné), « Agents et ayants droit » (`m10-assurance-repertoire`), « Fiche agent et famille » (`m10-assurance-fiche`), « Bons de prise en charge » (`m10-assurance-bons`), « Vérifier un bon » (`m10-verifier-bon`) ; l'ancien `m10-assurance-tableau` reste un alias de l'écran fusionné. Un rôle RH garde ses droits d'écran et voit le ruban Assurance par cette rangée. « Prises en charge du personnel » (`m8-prises-en-charge-personnel`) est un état de CAISSE : il reste au ruban Caisse |

### Demande 4 — Compagnies partenaires et fiche compagnie

| Exigence | Statut | Réponse |
|---|---|---|
| 4 KPI : actifs vs suspendus, assurés, encours global, créances échues | DOCUMENTÉ | FAIT (quatre cartes) |
| Raison sociale + code ; logo | DOCUMENTÉ | Code et raison sociale : existants. Logo : le dépôt ne gère pas de logo de compagnie (hors périmètre, dit) |
| Catégorie (liste paramétrable) | DOCUMENTÉ | FAIT : `listes.m9.categoriesCompagnie`, à valider par la Direction |
| Statut contractuel (Actif, Sous surveillance, Suspendu pour impayés, Résilié) | DOCUMENTÉ | FAIT : `statutContrat` ; « Archivé » = archivage RG-14 existant |
| Nb assurés actifs | DOCUMENTÉ | Existant (colonne « Assurés ») |
| Plafond d'encours vs encours (barre) | DOCUMENTÉ | FAIT (colonne avec barre) |
| Délai contractuel vs délai réel (DSO) | DOCUMENTÉ | FAIT (délai réel = délai moyen de paiement du recouvrement, « non calculable » sans règlement) |
| Actions Voir / Modifier / Suspendre-Réactiver / Exporter relevé | DOCUMENTÉ | Voir, Modifier : existants ; Suspendre / Réactiver / Résilier : dans la fiche ; Exporter : export du tableau (kit) et extrait de compte existant |
| Recherche nom / sigle / code / IFU | DOCUMENTÉ | Recherche du tableau (existante) |
| Filtres catégorie, statut, dépassement de plafond | DOCUMENTÉ | FAIT |
| Filtre factures échues > 60 j | DOCUMENTÉ | Existant par le filtre « Ancienneté de la dette » sur les bornes RÉGLÉES de la balance âgée (aucun 60 écrit) |
| Filtre convention expirant < 30 j (seuil en paramètre) | DOCUMENTÉ | PARTIEL : champ « Fin de la convention » et règle `assConventionExpireDans` ; le filtre et son seuil paramétré restent à poser |
| Suspendre / réactiver : motif obligatoire, double validation Direction / Comptabilité | DOCUMENTÉ | FAIT : `assDemanderStatut` / `assValiderStatut` (deux personnes distinctes ; gestes « Valider les référentiels du ressort de la Direction » et « Corriger une facture à un tiers payeur ») |
| Blocage immédiat du tiers payant à l'accueil, à la caisse, à la pharmacie externe ; refus nommé « Tiers payant suspendu pour cet organisme — encaissement comptant requis », pas un bandeau | DOCUMENTÉ | FAIT : `tiersPayantArreteLe` lu par la répartition (`repartir`, `totauxEmission`, `emettreFacture`), la prescription (`csPrescrire` : consultation, pharmacie) et les droits de la pharmacie (`stkDroitsPharmacie`) ; code `TIERS_PAYANT_SUSPENDU` (`TIERS_PAYANT_RESILIE` pour une résiliation) dit sur la ligne. Limite : la facturation des postes de spécialité (`sp_commun.dart`) ne passe pas encore les fiches des compagnies |
| Comparer les grilles de 2 à 3 compagnies | DOCUMENTÉ | ABSENT (reste à faire) |
| Alerte plafond (ton du kit) | DOCUMENTÉ | Existant (note « danger » dans la fiche) + barre rouge |
| Option « blocage automatique » au-delà du plafond | DOCUMENTÉ | NON APPLIQUÉ : l'encours ne se calcule pas à la répartition (il faut les factures mères) ; à trancher avec la Direction (proposition : la suspension manuelle double-validée) |
| Compagnie avec assurés / factures jamais supprimée | Invariant RG-14 | Existant : archivage seulement ; résiliation par statut |
| Fiche, onglet 1 : identité, délai contractuel « à compter du dépôt de la facture mère », plafond, coordonnées bancaires, mode de règlement | DOCUMENTÉ | FAIT (banque, RIB, mode habituel ajoutés). Mobile Money pour un assureur : ARBITRÉ le 08/12/2026 (admis) ; graine des assureurs et tiers : virement, chèque, Mobile Money par opérateur |
| Taux de remise globale conventionnelle | ARBITRÉ (08/12/2026, remplace le 05/12) | FAIT : champ facultatif stocké, appliqué par la règle de remise de la caisse (non livrée : sans effet) |
| Onglet 2 : contacts (médecin-conseil, facturation, responsable comptabilité) utilisés pour bordereaux et relances | DOCUMENTÉ | FAIT : « Responsable comptabilité » ajouté ; la relance prend son courriel (`assCourrielRelance`) |
| Onglet 3 : pièces exigées, bon au-delà d'un seuil ou pour hospitalisation ; « Pièce manquante » bloquante | DOCUMENTÉ | FAIT : `piecesExigees`, `bonPecSeuil`, `bonPecHospitalisation` ; pointage des pièces sur une fiche à part (`piecesDossiersAssurance`, la facture émise n'est pas réécrite) ; refus `PIECE_MANQUANTE` au brouillon, à l'actualisation, à la validation et à l'émission directe de la facture à la compagnie |
| Format de bordereau | DOCUMENTÉ | Existant : « Mode de facturation » (bordereau mensuel / facture individuelle) |
| Onglet 4 : conventions et garanties | DOCUMENTÉ | Existant (onglet « Conventions ») ; renouveler / clôturer : par « Conventions & garanties » |
| Onglet 5 : activité (assurés, factures mères, règlements, rejets, taux de rejet) | DOCUMENTÉ | Existant + taux de rejet moyen dans la carte de statut |
| Imprimer la fiche partenaire | DOCUMENTÉ | Existant, complété (statut, catégorie, responsable comptabilité, pièces) |
| Échéance = dépôt + délai (01/12/2026 + 45 j = 15/01/2027) | DOCUMENTÉ | FAIT : `assEcheanceFactureCompagnie`, vecteur |
| Relance niveau 1 pré-remplie avec le courriel du responsable comptabilité | DOCUMENTÉ | FAIT (courrier de relance) |

## 4. Contradictions avec les décisions (NON appliquées)

| Point de la spécification | Décision qui l'emporte | Traitement |
|---|---|---|
| ~~« Taux de remise globale conventionnelle »~~ | ~~05/12/2026 : AUCUNE remise~~ | Contradiction LEVÉE le 08/12/2026 : la Direction remplace la décision du 05/12. Le taux est un paramètre facultatif de la fiche compagnie, STOCKÉ, « appliqué par la règle de remise de la caisse » ; cette règle n'étant pas livrée à la fin de cette passe, il n'a aucun effet sur les factures |
| Noms réels de compagnies en exemple | Données fictives seulement ; aucun nom réel en dur | Non repris |
| « Signature électronique » (pièces, conventions) | Hors décisions (aucune signature électronique arbitrée) | Non appliqué |
| « Blocage automatique » du tiers payant au-delà du plafond d'encours | Le blocage du tiers payant passe par la double validation (même spécification) ; un blocage sans décideur contredit la règle du double contrôle | Non appliqué ; question à la Direction |
| Rejet irrécouvrable « remis » | 05/12 : c'est une « perte sur créance », jamais une remise | Libellés : « perte sur créance » |
| Plus de quatre indicateurs | 07/12 : quatre cartes au plus | Quatre cartes sur chaque écran |
| Bandeau « Tiers payant suspendu » | Demande : refus nommé, pas de bandeau | Refus nommé sur la ligne de prise en charge |
| Retour 416 → 411120 « dès recours accepté ou réintégré » vs code (au premier règlement du bordereau qui reprend) | 07/12, point 6 | Acceptation : geste ajouté. Réintégration : le retour reste au premier règlement du bordereau qui reprend la ligne (écart conservé, à confirmer par le comptable) |

## 5. Plan appliqué (par priorité)

- P0 : tiers payant arrêté (répartition, prescription, pharmacie) ; pièces exigées bloquantes ; double validation du statut ; écritures équilibrées des nouvelles opérations ; aucune suppression (archivage, pointages non réécrits).
- P1 : écrans `m9-rejets` et `m9-encaissements` (domaine `ass_ventilation.dart`, colle `donnees/ventilation_assureur_poste.dart`).
- P2 : rangée « Assurance du personnel » au ruban Assurance.
- P3 : compagnies (KPI, colonnes, filtres, statut, champs de fiche), relance.

Vecteurs : `packages/domaine/test/vecteurs/ass_ventilation.json` (test `ass_ventilation_test.dart`).

## 6. Reste à faire

- Filtre « Convention expirant dans N jours » avec son seuil en paramètre.
- Comparer les grilles tarifaires de 2 à 3 compagnies.
- Tiers payant arrêté dans la facturation des postes de spécialité (`sp_commun.dart`).
- Logo de compagnie (le dépôt n'en gère pas).
- Mobile : ne suit pas ces écrans.

## 7. Questions ouvertes

| Question | Qui tranche |
|---|---|
| Comptes 631800 (frais bancaires) et 471000 (reste à ventiler) | Le comptable |
| Retour 416 → 411120 à la VALIDATION du bordereau qui reprend la ligne (et non à son premier règlement) | Le comptable |
| Blocage automatique au-delà du plafond d'encours, ou alerte seule | La Direction |
| ~~Mobile Money admis pour le règlement d'un assureur~~ | ~~La Direction~~ — TRANCHÉ le 08/12/2026 : admis ; modes admis paramétrés par type de payeur (`listes.reglement.modesGuichetPatient`, `listes.m9.modesReglementAssureur` : virement, chèque, Mobile Money MTN, Moov, Celtiis ; comptes validés 5521, 5522, 5523) |
| Raccorder le refus « ni chèque ni virement » du client libre à la liste paramétrée du guichet | La passe de la caisse (avec la Direction) |
| Listes : catégories de compagnie, pièces exigibles, nouveaux motifs de rejet | La Direction |
| Le seuil de perte (`recouvrement.seuilAutorisationPerte`) reste vide : toute perte passe par la Direction | La Direction |
