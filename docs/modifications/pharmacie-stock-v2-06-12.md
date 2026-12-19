# Pharmacie & stocks : spécification des dix-huit écrans (06/12/2026)

La Direction a remis le 06/12/2026 la spécification des dix-huit écrans « Pharmacie & stocks ». Cette note dit ce qui existait, ce qui a été ajouté, ce qui reste, et ce qui attend une décision.

## Conflit à trancher par la Direction : prix de vente, marge, valeur de vente potentielle

La spécification parle de « prix de vente public », de « marge » et de « valeur de vente potentielle ». RG-02 (décision de la Direction, qui fait foi) impose le médicament **au prix d'achat, sans marge**.

Rien n'a été introduit : aucune marge, aucun prix de vente distinct, aucune « valeur de vente potentielle ». Partout où la spécification demande une valeur de vente, l'écran donne la valeur **au prix d'achat** (`stkValeurVente`). Le suivi des ventes rend le chiffre d'affaires et le coût d'achat côte à côte, sans appeler leur écart « marge ».

**Qui tranche : la Direction.** Si elle veut un prix de vente public et une marge, RG-02 doit être levée par une décision datée dans `docs/prd/`, puis le référentiel de prix (`tarifs`, `versionsTarif`) reçoit un prix de vente versionné. Ce n'est pas un réglage d'écran.

## Relevé initial (avant les ajouts)

| N° | Écran | État mesuré | Ce qui manquait |
|---|---|---|---|
| 1 | Pharmacie interne — urgences | PARTIEL | Seul le circuit « ordonnance réglée » existait. Pas de dotation d'un service ou d'un patient hospitalisé, pas de filtres, pas d'imputation au séjour, pas de bon de livraison interne. |
| 2 | Pharmacie externe — voie orale | PARTIEL | Délivrance des ordonnances réglées seulement. Pas de vente composée au comptoir, pas de statut brouillon / envoyé en caisse, pas de droits d'assurance affichés, pas d'étiquette de posologie. |
| 3 | Tableau de bord stock | PARTIEL | Valeur gros et détail, références, critiques, périmés, filtres et export existaient. Manquaient : ruptures et sous-seuil séparés, lots à 30/60/90 jours, chiffre d'affaires, classement des dix articles, entrées contre sorties, répartition des sorties. |
| 4 | Référentiel produits | PARTIEL | Catalogue, prix d'achat versionné, import. Manquaient : code-barres, DCI, forme, groupe de taxe DGI, statut d'assurance, seuil maximum, filtres correspondants. |
| 5 | Fiche produit | PARTIEL | Trois onglets (fiche, lots, mouvements). Manquaient : fiscalité, tarification, stocks par dépôt. |
| 6 | Stock gros | EXISTE | Situation, mouvements de la période, état imprimable. |
| 7 | Stock détail | EXISTE | Idem. |
| 8 | Transferts | PARTIEL | Bon multi-lignes émis en UN geste. Pas de double validation, pas de statut, pas de déconditionnement, pas de demande de réapprovisionnement. |
| 9 | Mouvements | PARTIEL | Registre, filtres type et dépôt, export. Manquaient : nature (achat, vente externe, dotation…), produit, lot, utilisateur, période. Le journal reste modifiable (écart E20). |
| 10 | Lots & péremptions | PARTIEL | Registre, FEFO, état des périmés. Manquaient : tranches d'échéance, quarantaine, renvoi vers les pertes. |
| 11 | Alertes & seuils | PARTIEL | Ruptures, sous-seuil, péremptions, en lecture seule. Manquaient : proposition de commande, proposition de transfert, paramétrage des seuils. |
| 12 | Inventaires | PARTIEL | Lancement, registre, état. Manquaient : feuille de comptage sans stock théorique, impact comptable. |
| 13 | Feuille d'inventaire | EXISTE | Saisie, écarts, régularisation (elle affiche le stock théorique). |
| 14 | Pertes, casses & rebuts | PARTIEL | Déclaration, constat. Manquaient : motif (chaîne du froid, autre), procès-verbal de destruction, validation, impact comptable (écart E21). |
| 15 | Dispensation | PARTIEL | Registre, file des ordonnances encaissées, bon imprimé. Manquent : filtre à délivrer / partiel / total, bon de retour. |
| 16 | Étiquetage & emplacements | PARTIEL | Casiers, plan des rayons, étiquettes de rayon. Manquent : allée / étagère / bac, planche de codes-barres. |
| 17 | Suivi des ventes / point du stock valorisé | PARTIEL | Quatre axes, parts assureur et assuré, cinq vues de stock. Manquent : coût d'achat, point à une date choisie, masquer les nuls. |
| 18 | Import grand stock | EXISTE | Modèle, vérification avant écriture, exécution, traçabilité (`jeux_import_stock.dart`). |

## Ce qui est fait

Les règles sont en Dart dans `packages/domaine/lib/src/stock/stock_v2.dart`, exporté par `referentiels_stock.dart` (le fichier d'entrée du paquet n'est pas touché). Tous les noms commencent par `stk`. Un refus porte un code, un motif et un geste (`StkRefus`).

Les vecteurs `packages/domaine/test/vecteurs/stock_v2.json` sont **écrits à la main** depuis la spécification : la maquette n'est pas dans ce dépôt et ne porte pas ces écrans. Ils fixent les chiffres, ils ne prouvent pas une parité.

| Écran | Ajout | Fichiers du poste |
|---|---|---|
| Pharmacie interne | Section « Dotations » sous le tableau existant : demande (service, séjour, prescripteur, articles), filtres service / séjour / prescripteur / statut, recherche produit et DCI, « Servir » (sortie FEFO du stock de détail, RG-03 nommé), bon de livraison interne imprimé, annulation. La dispensation écrite porte `admissionId` : la facture du séjour la reprend (`PrestationsSejourPoste`), et la dotation se lit alors « facturée ». | `v2_pharmacie_interne.dart`, `flux_pharmacie.dart` |
| Pharmacie externe | Section « Ventes au comptoir » : composition, brouillon, « Envoyer à la caisse » par le geste unique `csPrescrire` (ordonnance, pièce de caisse, tâche bloquée), filtres compagnie ou particulier / statut / dispensateur, droits d'assurance lus à la cascade du contrat (lecture seule), étiquettes de posologie. La délivrance après paiement reste celle du tableau existant. | `v2_pharmacie_externe.dart` |
| Tableau de bord | Ruptures, sous-seuil, lots périmant aux trois horizons, volume cédé du jour et du mois au PAMP, dix articles les plus consommés, entrées contre sorties, répartition vente externe / dotation interne / pertes. Tout entre dans l'export et l'impression existants. | `v2_tableau_bord.dart`, `stock_dashboard.dart` |
| Référentiel et fiche produit | Champs code-barres, DCI, forme, groupe de taxe DGI (lu au référentiel de la DGI en vigueur), statut d'assurance, seuil maximum, unités par boîte ; filtres forme / groupe de taxe / assurance ; refus nommé d'un maximum sous le minimum ; fiche à quatre onglets (général et fiscalité, tarification, stocks par dépôt et lots, mouvements). | `stock_produits.dart`, `stock_commun.dart` |
| Transferts | Double validation : « Enregistrer le brouillon », « Expédier » (magasin débité, bon en transit), « Réceptionner » (pharmacie créditée, par une autre personne), « Annuler le bon » (motif ; un bon en transit restitue le magasin). Colonne et filtre « Statut ». « Déconditionner » (boîtes → unités). « Réapprovisionner la pharmacie » (proposition, puis brouillon de bon). | `v2_transferts.dart`, `mvt_transferts.dart` |
| Mouvements | Colonnes « Nature » et « Lot » ; filtres nature, produit, opérateur, période. | `mvt_mouvements.dart` |
| Lots | Filtres « Échéance » (périmés, sous le délai urgent, jusqu'au préavis, au-delà) et « Quarantaine » ; bloquer et lever (motif obligatoire) ; un lot bloqué ne sort plus (`lotFefo` et la dotation l'écartent) ; « Vers les pertes ». | `v2_lots.dart`, `stock_lots.dart` |
| Alertes & seuils | Onglets « Proposition de commande » et « Transfert gros → détail » (exportables), « Paramétrer les seuils ». | `v2_alertes.dart`, `stock_alertes.dart` |
| Inventaires | « Feuille de comptage » imprimée sans stock théorique ni prix ; « Impact comptable de la régularisation ». | `v2_inventaire.dart`, `mvt_inventaire.dart` |
| Pertes | Motif (péremption, casse, chaîne du froid, autre), référence du procès-verbal de destruction, procès-verbal imprimé, validation par une autre personne, impact comptable annoncé. | `v2_pertes.dart`, `mvt_pertes.dart` |

Deux collections naissent à l'usage : `dotations` et `ventesComptoir`.

Les horizons 30 / 60 / 90 jours ne sont pas écrits dans le code : ils viennent des deux paramètres de clinique `stock.delaiEcheanceUrgenteJours` et `stock.delaiPreavisPeremptionJours` (le délai urgent, le préavis, et leur milieu).

## Compléments de la Direction du 06/12/2026 (spécification consolidée)

| Demande | Ce qui est fait |
|---|---|
| **Zéro décalage du prix de cession** | `stkPrixAchat` lit désormais le PAMP (`cump`) AVANT le prix d'achat de la fiche : dès qu'une réception validée recalcule le PAMP, il est le prix de cession dans tout ce que le stock valorise (dotation, bon de livraison interne, total d'une vente composée, propositions, répartition, volume cédé). Recette essayée : reçu à 1 200, cédé à 1 200. **Reste hors de la zone du stock** : la pièce de caisse (`csPrescrire`, `cs_moteur.dart`) et le moteur de prix (`TarifsPoste`, `tarifs` / `versionsTarif`) lisent encore le prix d'achat versionné, qui ne change qu'à l'acceptation d'une proposition de prix. Hunk à faire par leurs agents : à la réception validée, écrire la version de prix d'achat au PAMP du jour (ou faire lire `cump` au moteur de prix pour la catégorie sans marge). Tant qu'il n'est pas fait, le total affiché d'une vente au comptoir (PAMP) peut différer du montant de la pièce de caisse (prix d'achat versionné). |
| FEFO : lots 03/2027 et 11/2027 | Essayé au domaine : 03/2027 sort en premier (`stkAllouerFefo`, `lotFefo`). |
| Pharmacie interne : statut « Imputé au séjour » | Une dotation servie pour un séjour se lit « Imputé au séjour » ; une dotation de service reste « Servi » ; « Facturé » quand la facture du séjour l'a reprise. |
| Pharmacie interne : prescripteur = personnel RH | La liste « Prescripteur » est `praticiensPrescripteurs` (`m5/dem_commun.dart`, lue, non modifiée). |
| Pharmacie externe : circuits | Colonne et filtre « Circuit » : Particulier, Assuré M9, Personnel M10, Client libre (`stkCircuitClient`). Le client libre sans dossier reste facturé à « Facturation ». |
| Pharmacie externe : « Vérifier un bon M10 » | La commande ouvre la vérification de M10 pour la pharmacie (`apOuvrirVerification(…, lieu: 'pharmacie')`, écran existant de l'agent M10, appelé sans le modifier). |
| Dispensation M10 sans facture DGI | `stkSortieDotationPersonnel` : sortie FEFO, valorisée au PAMP, aucune pièce de caisse. **Non branchée** : l'écran de M10 doit l'appeler à l'exécution du bon en pharmacie. |
| Tableau de bord : PAMP, volume cédé | Les deux indicateurs « chiffre d'affaires » sont remplacés par « Volume cédé du jour (PAMP) » et « Volume cédé du mois (PAMP) » (`stkVolumeCede`). |
| Suivi des ventes : totaux et filtre client | Règle au domaine (`stkTotauxSuiviVentes` : volume brut au PAMP, part assureur, part assuré, pris en charge M10, filtre par circuit). **Écran non fait.** |
| Inventaire : feuille aveugle | Faite (feuille imprimée). La saisie à l'écran affiche encore le stock théorique. |

## Décisions du 06/12/2026 appliquées (second lot)

Règles au domaine dans `packages/domaine/lib/src/stock/stock_v3.dart` (exporté par `referentiels_stock.dart`), essayées par `test/stock_v3_test.dart` et le vecteur écrit à la main `test/vecteurs/stock_v3_dotation.json`. Essais d'écran : `apps/poste/test/m6_v3_test.dart`, et `m6_mouvements_test.dart` / `m6_v2_test.dart` mis à jour.

| Sujet | Ce qui est fait |
|---|---|
| Transfert direct en un geste | **Fermé** : « Valider le transfert » est absent (commande retirée, méthode supprimée). Un bon naît brouillon, s'expédie (le gros baisse), se réceptionne par une autre personne (le détail monte). |
| Journal des mouvements inaltérable | Garde **au moteur du magasin** (`stkGardeMouvement`, posée sur `mouvements` dans `magasin.dart`) : refus `MOUVEMENT_INALTERABLE` de toute modification du contenu (article, quantité, sens, dépôt, date, lot, justificatif, auteur…) et de tout archivage. Passent : les annotations (validation d'une perte, pièce jointe, marque de correction, écriture liée) et le « Annuler » du geste qui vient d'écrire le mouvement sur ce poste. « Modifier », « Archiver », l'archivage en lot et la suppression définitive sont absents de l'écran « Mouvements » ; « Corriger » écrit le mouvement inverse tracé (`stkCorrigerMouvement` : motif obligatoire, RG-03, un transfert s'annule par son bon, une régularisation par un inventaire). |
| Inventaire à l'aveugle | La saisie à l'écran ne montre ni stock théorique, ni écart, ni valeur ; l'écart paraît après la validation (tableau « Écarts constatés » du résultat). |
| Écriture comptable | À la validation d'un inventaire et d'une perte : pièce **équilibrée** (`stkEcrituresImpact` → `cpaEcrituresDeSaisie` + `cpaRefusEquilibreAuto`), en brouillon, comptes **lus** à l'automatisation documentée « Perte ou casse de stock » (`cpaAutomatisations`) et vérifiés au plan `comptes` (`COMPTE_ABSENT_DU_PLAN`), idempotente par pièce (`ECRITURE_DEJA_PASSEE`). Charge : débit charge / crédit stock ; excédent : l'inverse. **À valider par le Comptable** (le compte de charge de l'automatisation est libellé « Pertes sur créances clients » au plan livré). |
| Pertes | Refusée : le stock décompté revient par un mouvement inverse tracé. La pièce signée du procès-verbal se joint par la numérisation existante (`documentsComptables`, `PanneauScan`), rattachée à la perte par une annotation (`pvDocumentId`). |
| Zéro décalage | `TarifsPoste.proposerPrixReception` : pour un médicament (catégorie sans marge) dont la réception a recalculé le PAMP, la version de prix d'achat est posée **au PAMP** (`stkPampVersion`) et **validée** par la décision du 06/12/2026 (motif `stkMotifVersionPamp`) ; la projection met la fiche produit au PAMP, la pièce de caisse le lit. `annulerVersionPamp` défait cette version. Les contrôles communs restent (pièce déjà émise à la date d'effet, proposition en attente, date passée) : un refus se dit, la réception n'est pas bloquée. |
| Tâche de réapprovisionnement | Servir une dotation sous le seuil ouvre la tâche (`alerterStock`, comme la délivrance). |
| Dispensation | Registre des ordonnances servies (réglées, MECeF ou non) et des bons M10 (`stkRegistreDispensation`), filtre à délivrer / partiel / délivré, « Confirmer la remise » (moteur de délivrance existant, FEFO). Bon de retour (`stkBonRetour`) porté par la dispensation (`retours`) ; pour un client libre, le bon naît « à valider » et sa validation appelle `stkValiderRetourClientLibre` (lot d'origine). |
| Étiquetage | Allée / étagère / bac au formulaire et en colonne ; « Planche de codes-barres » (`stkPlancheCodesBarres`), code dessiné en QR (seul symbole du gabarit d'impression), article sans code nommé, jamais un code inventé. |
| Suivi des ventes | « Cessions de la pharmacie au PAMP » : filtres client (circuit) / compagnie / produit / dispensateur / période, totaux Volume brut, Part assureur, Part assuré, Pris en charge M10, export. |
| Point du stock | « Point du stock valorisé à une date (PAMP) » : date, dépôt, masquer les nuls, export. |
| Client libre au comptoir | Option « Client libre » de la vente au comptoir : lignes au PAMP (`stkLignesClientLibre`, refus nommés), déposées pour « Facturation » (client libre) puis ouverture de l'écran. |
| Annulation d'une dotation M10 | `stkAnnulerDotationPersonnel` (demande de l'agent M10) : chaque sortie revient à son lot d'origine par un mouvement inverse horodaté « Annulation dotation personnel M10 » ; le mouvement initial n'est qu'annoté (`annulePar`). |
| Collections | `dotations` et `ventesComptoir` déclarées (`cfbActiviteHorsJeu`, `cfbLibellesCollections`, `_modules` du magasin). |

## Ce qui reste

| Sujet | Reste |
|---|---|
| Import grand stock | `stkControlerImport` (doublons, dates, journal d'anomalies) n'est pas branché : l'import vit dans le moteur d'import (`packages/domaine/lib/src/import/jeux_import_stock.dart`, zone IMP), qui a déjà son modèle .xlsx, sa vérification avant écriture et son exécution. Hunk : appeler `stkControlerImport` dans les `regles` du jeu du stock initial pour `LOT_DEJA_PERIME` et `DATE_ILLISIBLE`. |
| Client libre | La facturation ne reprend pas encore le dépôt (voir hunks). |
| Transferts | L'archivage en lot peut encore archiver un bon en transit (kit `ArchivageLot`). |
| Bon de livraison interne | Numéro propre (série de numérotation) facultatif, non fait. |

## Hunks hors de la zone du stock (second lot, décrits, non faits)

| Fichier | Hunk |
|---|---|
| `apps/poste/lib/modules/m8/facturation.dart`, `_reprendreSortie` | Si `FactureSortiePoste.enAttente.value['clientLibre'] == true` : `_patient.poser('patient', _idLibre)`, nature de la pharmacie, `_lignes` = les lignes déposées (`nature: medicament`, `produitId`, `prixUnitaire`, `montant`), garder `venteComptoirId` sur la pièce émise. Aujourd'hui la reprise rend la main faute de `patientId` (le dépôt est perdu sans dommage). |
| `apps/poste/lib/modules/m8/*` (bons de retour d'un client libre) | Un bon de retour de caisse d'un client libre qui porte des médicaments doit naître `statutRetour: 'a_valider'` avec `lignes: [{produitId, produit, quantite, lot, nonOuvert}]` ; la validation au stock se fait à « Dispensation ». |
| `packages/domaine/lib/src/caisse/prise_en_charge.dart` (cascade) | Honorer `assurance == 'exclu'` d'un produit : dans le calcul de la part assureur d'une ligne `produitId`, si la fiche produit porte `assurance: 'exclu'`, taux assureur 0 (ligne à la charge du patient), motif « article exclu de la prise en charge ». |
| `apps/poste/lib/modules/m7/besoins_receptions.dart` | L'annulation d'une réception défait la version au PAMP par `tarifs.annulerVersionPamp(id, motif)` (et non `retirer`, qui refuse une version validée) ; le message « proposition(s) ouverte(s) » dit « prix d'achat aligné sur le PAMP » quand la version porte `pampReception`. |
| `apps/poste/lib/modules/m10/rhc_assurance_service.dart` (annulation d'un bon) | Remplacer le refus `M10_BON_REINTEGRATION_STOCK` par : lire au journal les mouvements du bon (`bon['mouvementsStock']` → `mouvements` par `reference`), appeler `stkAnnulerDotationPersonnel(sorties:, produits:, lots:, mouvementsExistants:, motif:, instant:, utilisateur:)`, puis écrire `ecrireCorrectifs(produits, r.produits)`, `ecrireCorrectifs(lots, r.lots)`, `ecrireMouvements(m, r.mouvements)` et, pour chaque `r.marques`, `mouvements.mettreAJour(x.id, x.patch)` (annotation `annulePar` : la garde l'accepte). |
| `sync` (fileul) | La demande déposée au PAMP porte `pampReception: true` ; la mère doit l'appliquer validée (`appliquerDemandes`) sans exiger le geste « décider un prix ». |

## Fonctions exposées aux autres modules

### Comptabilité (`packages/domaine/lib/src/comptabilite/*`, hors de la zone du stock)

Le stock n'écrit aucune écriture et ne choisit aucun compte.

- `List<StkImpactComptable> stkImpactInventaire(Map<String, Object?> inventaire)` : une ligne « charge » pour les manquants, une ligne « produit » pour les excédents, au coût moyen pondéré. Liste vide sans écart.
- `StkImpactComptable? stkImpactPerte(Map<String, Object?> perte, Iterable<Map<String, Object?>> produits)` : une charge (classe 6) pour une perte **validée** ; `null` sinon.
- `StkImpactComptable` porte `origine` (`ecart_inventaire` ou `perte_stock`), `piece`, `date`, `libelle`, `montant` (toujours positif), `sens` (`charge` ou `produit`), `motif`, `magasin`, et `toMap()`.

Hunk à écrire côté comptabilité : à la validation d'un inventaire et à la validation d'une perte, appeler la fonction, puis passer une écriture équilibrée (RG-10) au journal des opérations diverses avec `pieceNumero = impact.piece`. Pour `sens == 'charge'` : débit d'un compte de charge de classe 6, crédit du compte de stock de classe 3. Pour `sens == 'produit'` : l'inverse. Les numéros de compte sont à lire au plan comptable ou à un paramètre de clinique, jamais en dur. L'écriture doit être idempotente par pièce.

### Achats (réception d'une livraison)

Signatures stables, dans `stock_v2.dart` :

- `num stkPampApresEntree(Map<String, Object?> produit, num quantite, num prixUnitaire)` : (stock total × coût moyen + quantité × prix) / (stock total + quantité), arrondi à l'unité ; sans stock ou sans coût moyen, le prix de l'entrée. Même formule que `achats/reception.dart`.
- `StkEntree stkEntreeStockGros({required produit, required num quantite, required num? prixUnitaire, required numeroLot, required datePeremption, required String justificatif, required mouvementsExistants, required String instant, required String utilisateur})`. Rend `({patch, avant, lot, mouvement, pamp})` : le correctif du produit (`stockGros`, `stock`, `cump`), la fiche du lot à insérer dans `lots`, le mouvement à insérer dans `mouvements`. Refus nommés : `QUANTITE_INVALIDE`, `PRIX_ACHAT_ABSENT`, `LOT_ABSENT`, `LOT_DEJA_PERIME`. Le prix d'achat en vigueur de la fiche n'est pas touché.
- `List<StkProposition> stkProposerCommande(Iterable<Map<String, Object?>> produits)` : les articles au seuil minimum ou dessous et la quantité proposée (jusqu'au seuil maximum).

### Retour d'un client libre (RL-CL-10) et dotation du personnel (M10) : ajout de la Direction du 06/12/2026

Règles au domaine, essayées sur vecteurs ; **aucun écran n'est fait** : la caisse (bon de retour) et les ressources humaines (prise en charge du personnel) appellent ces fonctions et écrivent ce qu'elles rendent.

- `stkValiderRetourClientLibre({required bon, required produits, required lots, required mouvementsExistants, required String instant, required String utilisateur})`. Le bon : `{id, reference, statutRetour: 'a_valider', lignes: [{produitId, produit, quantite, lot, nonOuvert}]}`. Rend `({bonPatch, mouvements, produits, lots})`. Le médicament non ouvert réintègre son lot d'origine au stock de détail **seulement à la validation** ; un mouvement « Retour client libre » horodaté (`horodatage`) par ligne. Refus nommés : `RETOUR_DEJA_TRAITE`, `RETOUR_VIDE`, `MEDICAMENT_OUVERT`, `LOT_ORIGINE_INCONNU`, `LOT_NON_REINTEGRABLE` (lot périmé ou en quarantaine), `PRODUIT_INCONNU`.
- `stkSortieDotationPersonnel({required List lignes, required produits, required lots, required mouvementsExistants, required String beneficiaire, required String justificatif, required String instant, required String utilisateur})`. `lignes` : `[{produitId, quantite}]`. Rend `({mouvements, produits, lots, lignes, valeur})`. Sortie du stock de détail en FEFO, valorisée au PAMP (`cump`, à défaut le prix d'achat ; RG-02), mouvement « Dotation personnel M10 ». `valeur` est `null` dès qu'un article n'a pas de coût (« à valoriser », jamais zéro). Refus nommés : `JUSTIFICATIF_ABSENT`, `DOTATION_VIDE`, `PRODUIT_INCONNU`, `STOCK_INSUFFISANT`.

Les correctifs rendus (`produits`, `lots`) portent `id`, `patch` et `avant` : l'appelant applique `patch` et garde `avant` pour l'annulation.

### Caisse et assurances

- `stkDroitsPharmacie(...)` lit `carteValide`, `souscripteurDe`, `garantiesDe` et `regleCascade` ; il ne modifie rien.
- Hunk à décider côté caisse : faire honorer `assurance == 'exclu'` d'un article par le calcul de la part assureur. Aujourd'hui ce champ informe seulement.

## Hunks hors de la zone du stock (décrits, non faits)

| Fichier | Hunk |
|---|---|
| `apps/poste/lib/donnees/magasin.dart`, table `_modules` | Ajouter `'dotations': 'M6'` et `'ventesComptoir': 'M6'` : sans elles le journal écrit le module « — » pour ces deux collections. |
| `packages/domaine/lib/src/configuration/cfb_donnees.dart` | Déclarer `dotations` et `ventesComptoir` (module, libellé) comme les autres collections de M6. **Sans cette déclaration, il n'est pas vérifié que ces deux collections voyagent par la synchronisation entre postes.** |
| `packages/domaine/lib/src/numerotation/semences_numerotation.dart` | Facultatif : une série propre aux bons de livraison interne. Aujourd'hui le bon porte le numéro de la dispensation (`stock.dispensations`). |
| `packages/referentiels/data/manifeste.json`, `docs/architecture/ecrans/` | Les descriptions des écrans ne disent pas les ajouts (fichiers engendrés : à régénérer, pas à éditer). |

## Ce qui n'est pas vérifié

- La synchronisation de `dotations` et `ventesComptoir` entre postes, et tout le mobile.
- La facture du séjour reprenant réellement une dotation servie : l'essai vérifie que la dispensation porte le séjour et que le statut suit `factureId`, il ne joue pas la facture de sortie.
- Le rendu imprimé des pièces nouvelles (bon de livraison interne, étiquettes de posologie, procès-verbal de destruction, feuille de comptage).
- La suite complète du poste n'a pas été lancée (consigne : quelques fichiers sous verrou).
