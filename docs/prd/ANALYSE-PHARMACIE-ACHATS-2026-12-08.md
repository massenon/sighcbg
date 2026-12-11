# Pharmacie & Stocks, Achats & Fournisseurs : analyse de la spécification du 08/12/2026 contre l'existant

Demande de la Direction (08/12/2026) : « Lire et analyser avec l'existant ; les filtres avancés à mettre ; les nouvelles fonctionnalités à mettre ».
Lecteurs : la Direction (arbitrages), le pharmacien, le biologiste, le comptable, le gestionnaire de stock (signatures professionnelles), l'équipe (reste à faire).

## 1. Sources et autorité

| Source | Nature | Autorité |
|---|---|---|
| Spécification « 29 écrans Pharmacie & Stocks (18) et Achats & Fournisseurs (11) », remise le 08/12/2026 (fichier texte, 353 lignes, lu en entier) | Spécification fonctionnelle de la Direction | S'applique, SAUF là où une décision datée antérieure la contredit |
| `docs/prd/DECISIONS-2026-11-21.md` (06/12, 07/12, 08/12/2026) | Décisions datées de la Direction et du comptable | **Font foi** en cas de conflit |
| `docs/modifications/pharmacie-stock-v2-06-12.md`, `achats-v2-06-12.md` | Relevés et travaux du 06/12/2026 sur la même spécification (première remise) | Existant mesuré |
| `docs/prd/ANALYSES-ECARTS-2026-12-06.md` § 4 | Conflit prix de vente / marge déjà tranché | Fait foi |

Le fichier remis contient aussi, après les 29 écrans, trois blocs « Assurances & Créances » (encaissements assureurs, rejets et contestations, dix écrans du tiers payant). Ils sont **hors du périmètre de cette analyse** (passe « Assurances » du même jour : `docs/prd/ANALYSE-ASSURANCES-2026-12-08.md`). La rubrique « Manque-t-il des écrans à créer ? » du fichier ne concerne que les assurances : la spécification ne propose **aucun** écran manquant pour la pharmacie et les achats ; ceux du § 6 sont des PROPOSITIONS de l'équipe.

## 2. Ce qui fait foi contre la spécification (contradictions)

| Exigence de la spécification | Décision datée qui l'emporte | Ce qui est fait |
|---|---|---|
| « Prix de cession/vente » au référentiel, « Ajuster prix de vente » à la fiche produit | RG-02 : médicament au prix d'achat, zéro marge, PAMP immédiat (Direction, 06/12/2026) ; consommables et autres articles : proposition de prix datée à valider (Direction, 07/12/2026) | Aucun prix de vente libre pour un médicament. Un article hors médicament garde sa voie « Changer le prix » versionnée. **Correction du 08/12** : le prix de cession d'une vente au comptoir et d'un client libre suit désormais cette règle par catégorie (`stkPrixCession`) ; il lisait le PAMP pour TOUT article. |
| « Marge brute » au suivi des ventes ; « valeur potentielle de vente » au point du stock | RG-02 maintenue et verrouillée, « valorisation unique au PAMP » (06/12/2026) | Refusé. Le point du stock passe au PAMP (il lisait encore le prix de vente, défaut de la maquette). |
| Perte : « double validation Pharmacien chef + Direction/Comptabilité au-delà d'un seuil financier paramétré » | Pertes de stock en 6031 / 6032 contre 31 / 32 (ou 658), jamais 651100 (07/12/2026) ; validation actuelle par une AUTRE personne (06/12/2026) | Le seuil n'existe pas : **question ouverte** (Direction, comptable), voir § 7. Aucun compte n'est touché. |
| « Stock disponible = physique − réservé pour un transfert en attente » | Transfert à double validation : le gros baisse à l'EXPÉDITION, le détail monte à la RÉCEPTION (06/12/2026) | Non applicable tel quel : il n'y a pas de réservation, le brouillon ne réserve rien et l'expédié est « en transit » (`stkEnTransit`), dans aucun des deux stocks, et l'écran le dit. |
| Quatre cartes et plus (KPIs « taux de rupture, top consommations… ») | Quatre cartes au plus, sans exception (07/12/2026) | Indicateurs en surplus dans la rangée secondaire non cartée (existant). |
| « Envoyer PDF » au fournisseur, « Envoyer par email » | Aucune décision d'envoi de courriel (relais : SMS seulement, ADR-0009) | Non applicable : l'envoi reste un changement de statut + PDF imprimé. |
| « Exigence durée de vie résiduelle > 12 mois » à la réception | Aucun chiffre décidé ; le préavis de péremption est un paramètre de la clinique (`stock.delaiPreavisPeremptionJours`) | Le chiffre 12 mois n'est PAS écrit dans le code : la péremption sous le préavis est signalée (existant). Question au pharmacien (§ 7). |

## 3. Relevé écran par écran (29)

Légende : EXISTE (tout le contenu demandé, aux décisions près), PARTIEL, ABSENT. Pour chaque exigence : DOCUMENTÉ (l'existant la porte, fichier cité), APPLIQUÉ 08/12 (fait par cette passe), CONTRADICTION (§ 2), NON APPLICABLE (motif), RESTE (§ 5).

### 3.1 Pharmacie & Stocks (18)

| N° | Écran (identifiant) | État | Exigences |
|---|---|---|---|
| 1 | Tableau de bord stock (`m6-dashboard`) | PARTIEL → EXISTE | KPIs, ruptures, sous-seuil, péremptions 30/60/90 j (paramètres), top consommations : DOCUMENTÉ (`stock_dashboard.dart`, `v2_tableau_bord.dart`). Filtres catégorie, emplacement, période, type : DOCUMENTÉ ; **dépôt : APPLIQUÉ 08/12**. Export, accès aux ruptures : DOCUMENTÉ. **Recette « chiffres = somme du point du stock valorisé » : APPLIQUÉ 08/12** (calcul unique `stkValeurStockPamp`, identique au « Point du stock valorisé à une date (PAMP) »). |
| 2 | Référentiel produits (`m6-produits`) | PARTIEL | Code, DCI, forme, unité, conditionnement, PAMP, statut : DOCUMENTÉ. Dosage, classe ATC / thérapeutique, liste I / II : ABSENTS de la fiche → RESTE (champs à valider par le pharmacien). Import catalogue : DOCUMENTÉ (jeu « produits »). Désactiver = archiver (RG-14) : DOCUMENTÉ. **Recette « deux produits au même code » : APPLIQUÉ 08/12** (`CODE_PRODUIT_EXISTANT`, archivés compris). « Suppression d'un produit mouvementé » : DOCUMENTÉ (seule la suppression définitive d'une fiche archivée existe, refusée `FICHE_UTILISEE` dès qu'un mouvement la cite). |
| 3 | Fiche produit (tiroir du référentiel) | PARTIEL | Unités par boîte, seuils min / alerte / max, stock par dépôt, lots, mouvements, historique des prix d'achat : DOCUMENTÉ. Contre-indications / interactions : PARTIEL (allergènes refusés à la délivrance `ALLERGIE_PATIENT`) ; interactions médicamenteuses : RESTE (référentiel à fournir, § 7). « Ajuster prix de vente » : CONTRADICTION (§ 2). Recette déconditionnement 1 boîte de 30 → 30 unités : DOCUMENTÉ (`stkDeconditionner`, refus `CONDITIONNEMENT_ABSENT`). |
| 4 | Importation Grand Stock (`m6-import-grand-stock`) | PARTIEL → EXISTE | Prévisualisation, erreurs de format, lots, péremptions, modèle, simulation (vérification avant écriture), intégration : DOCUMENTÉ (moteur d'import). **Recette « rejet d'une péremption antérieure au jour » : APPLIQUÉ 08/12** (`PEREMPTION_PASSEE` passe d'avertissement à refus). Quantité négative : DOCUMENTÉ (`RG03_STOCK_NEGATIF`). Filtre « statut de ligne » : DOCUMENTÉ (écran du moteur d'import). Dépôt cible : NON APPLICABLE (le Grand Stock est le magasin par définition). |
| 5 | Stock gros (`m6-stock-gros`) | PARTIEL → EXISTE | État, emplacement, mouvements de la période, état imprimable : DOCUMENTÉ. **Filtres niveau (rupture, bas, normal, surstock) et emplacement (sans emplacement compris) : APPLIQUÉ 08/12.** « Initier transfert » : DOCUMENTÉ (« Transferts »). Quantité réservée : NON APPLICABLE (§ 2). |
| 6 | Stock détail (`m6-stock-detail`) | PARTIEL → EXISTE | **Filtres niveau (« rupture imminente » = bas) et emplacement : APPLIQUÉ 08/12.** Point de dispensation (pharmacie centrale, bloc, maternité) : NON APPLICABLE (un seul stock de détail ; les services sont servis par dotation). Classe thérapeutique : RESTE (champ absent). Décrément à la dispensation : DOCUMENTÉ. |
| 7 | Transferts gros → détail (`m6-transferts`) | EXISTE | Brouillon, expédition, réception par une autre personne, annulation, déconditionnement, filtres destination et statut : DOCUMENTÉ (`v2_transferts.dart`). Dépôt source : NON APPLICABLE (source unique : le magasin). Picking FEFO : DOCUMENTÉ. Recette « débit / crédit à la validation » : DOCUMENTÉ, avec la décision du 06/12 (débit à l'expédition). |
| 8 | Mouvements de stock (`m6-mouvements`) | EXISTE | Journal inaltérable (`stkGardeMouvement`), filtres type, stock, nature, produit, opérateur, période : DOCUMENTÉ. **Filtre « Lot » : APPLIQUÉ 08/12.** Recette lecture seule : DOCUMENTÉ (`m6_v3_test.dart`). |
| 9 | Lots & péremptions FEFO (`m6-lots`) | PARTIEL → EXISTE | Échéances, quarantaine, vers les pertes : DOCUMENTÉ. **Filtres fournisseur du lot et emplacement : APPLIQUÉ 08/12.** Recette FEFO et lot expiré bloqué : DOCUMENTÉ (`stkLotsSortables`). « Lister les patients ayant reçu ce lot » : RESTE (pharmacovigilance, § 5). |
| 10 | Alertes & seuils (`m6-alertes`) | PARTIEL | Ruptures, sous-seuil, péremptions, proposition de commande et de transfert, paramétrage des seuils : DOCUMENTÉ. **Filtres catégorie, dépôt en alerte, fournisseur : APPLIQUÉ 08/12.** Création groupée d'un besoin : DOCUMENTÉ (« Exprimer le besoin »). Surstock (onglet) et CMM : RESTE (fenêtre de calcul de la CMM à fixer, § 7). |
| 11 | Étiquetage & emplacements (`m6-etiquetage`) | PARTIEL → EXISTE | Casiers, allée / étagère / bac, planche de codes : DOCUMENTÉ. **Filtres zone thermique, sans emplacement, conservation, chaîne du froid ; champ « Conservation » de la fiche ; signal « Hors emplacement froid » : APPLIQUÉ 08/12** (recette). Dépôt de l'emplacement : NON APPLICABLE (le casier ne porte pas de dépôt). |
| 12 | Pharmacie interne — urgences (`m6-pharmacie-interne`) | PARTIEL | Dotations, imputation au séjour, filtres service, séjour, prescripteur, statut : DOCUMENTÉ. **Filtre période : APPLIQUÉ 08/12.** Degré d'urgence (vital / standard) : RESTE (champ absent de la dotation). Kits d'urgence : RESTE (composition à fournir par le pharmacien). Retour service : DOCUMENTÉ (bon de retour). |
| 13 | Pharmacie externe — voie orale (`m6-pharmacie-externe`) | PARTIEL | Vente au comptoir, circuits, droits d'assurance lus, étiquettes de posologie : DOCUMENTÉ. **Filtre période : APPLIQUÉ 08/12.** Type d'ordonnance (externe / sortie d'hospitalisation) : RESTE. Substituer par générique : RESTE (référentiel DCI ↔ spécialités à valider). Alerte d'interaction : RESTE ; alerte d'allergie : DOCUMENTÉ. |
| 14 | Dispensation (`m6-dispensation`) | PARTIEL | Registre, filtre état et origine (canal) : DOCUMENTÉ. **Filtres prescripteur et période : APPLIQUÉ 08/12.** Pharmacien validateur : RESTE (le registre ne le porte pas). Scanner lot : NON APPLICABLE (aucune douchette décidée). Recette « annulation = même lot » : DOCUMENTÉ (`stkBonRetour`, lot d'origine). |
| 15 | Suivi des ventes (`m6-point-ventes`) | PARTIEL | Cessions au PAMP, filtres client, compagnie, produit, dispensateur, période : DOCUMENTÉ (`v3_suivi.dart`). Mode de règlement et caissier : RESTE (lus aux pièces de caisse, zone de la caisse). Marge brute : CONTRADICTION. Recette « ventes = part patient + part tiers + subventions » : DOCUMENTÉ (`stkTotauxSuiviVentes`). Clôture de caisse pharmacie : NON APPLICABLE (la clôture est celle de la caisse M8). |
| 16 | Inventaires (`m6-inventaire`) | PARTIEL → EXISTE | Saisie à l'aveugle, feuille de comptage, impact comptable : DOCUMENTÉ. **Filtres statut, dépôt, écarts négatifs / positifs, période : APPLIQUÉ 08/12.** Verrouillage de la période après validation : RESTE (§ 5). |
| 17 | Pertes, casses & rebuts (`m6-pertes`) | PARTIEL | Motif, PV de destruction, validation par une autre personne, écriture équilibrée : DOCUMENTÉ. **Filtre période : APPLIQUÉ 08/12.** Double validation au-delà d'un seuil : question (§ 2, § 7). Photo du constat : DOCUMENTÉ (numérisation des pièces). |
| 18 | Point du stock valorisé (`m6-point-stock`) | PARTIEL → EXISTE | Date, dépôt, famille, export : DOCUMENTÉ. **Méthode de valorisation : PAMP (APPLIQUÉ 08/12, décision du 06/12).** Arrêté mensuel : RESTE. Valeur potentielle de vente : CONTRADICTION. Recette CUMP recalculé à chaque réception : DOCUMENTÉ (`stkPampApresEntree`, réception). |

### 3.2 Achats & Fournisseurs (11)

| N° | Écran | État | Exigences |
|---|---|---|---|
| 19 | Bons d'expression de besoins (`m7-besoins`) | EXISTE | Filtres service, statut, urgence, période, demandeur ; conversion en commande ; visa des chefs de service paramétrable (07/12) : DOCUMENTÉ. Niveaux d'urgence au-delà d'urgent / normal : RESTE. |
| 20 | Bons de commande (`m7-commandes`) | EXISTE | Filtres fournisseur, statut, origine, auteur, période ; totaux HT / TVA / TTC ; dupliquer ; annuler ; « partiellement livrée » automatique : DOCUMENTÉ. Fournisseur suspendu absent des choix et retiré d'une duplication : DOCUMENTÉ ; refus nommé à la VALIDATION d'un brouillon dont le fournisseur a été suspendu depuis : RESTE. |
| 21 | Bons de livraison (`m7-livraisons`) | EXISTE | Filtres fournisseur, réception (conformité), statut, dépôt, période ; n° BC par la recherche : DOCUMENTÉ. Recette « pas de BL sur un BC soldé » : DOCUMENTÉ (`COMMANDE_DEJA_LIVREE`, `COMMANDE_NON_RECEPTIONNABLE`). |
| 22 | Réceptions & contrôles (`m7-receptions`) | PARTIEL → EXISTE | Lots, péremptions, prix obligatoires, conformité : DOCUMENTÉ. **Filtres fournisseur et période : APPLIQUÉ 08/12** (la conformité se filtre aux bons de livraison). Recette « crédit immédiat du stock gros avec les lots saisis » : DOCUMENTÉ. |
| 23 | Écarts de livraison (`m7-ecarts`) | EXISTE | Types, statuts, filtres, avoir, relivraison, clôture ; écart négatif hors stock : DOCUMENTÉ. Courrier de réclamation : DOCUMENTÉ (fiche de non-conformité). |
| 24 | PV de réception — consommables | PARTIEL → EXISTE | Commission, signature, validation, PDF : DOCUMENTÉ. **Filtre fournisseur : APPLIQUÉ 08/12.** Signature numérique : NON APPLICABLE (aucune signature électronique décidée ; « signer » = geste tracé). Filtrage automatique des seuls consommables : DOCUMENTÉ (nature du PV). |
| 25 | PV de réception — réactifs | PARTIEL | Visa du biologiste (visa paramétrable des chefs de service, 07/12) : DOCUMENTÉ. **Filtres fournisseur et chaîne du froid respectée : APPLIQUÉ 08/12.** Blocage au laboratoire tant que le PV n'est pas visé : RESTE (le laboratoire doit lire `achRefusUtilisationReactifs`, décision du 07/12 « à raccorder »). |
| 26 | Fournisseurs (`m7-fournisseurs`) | EXISTE | Filtres catégorie, AIB, statut ; **ville : APPLIQUÉ 08/12** ; soldes, export : DOCUMENTÉ. Taux de service et respect des délais : RESTE. Comparer tarifs : PARTIEL (catalogue et derniers prix par fournisseur). |
| 27 | Fiche fournisseur | EXISTE | Onglets identité, catalogue, historique ; IFU, RCCM, RIB, délai de règlement : DOCUMENTÉ. Recette « grille tarifaire appliquée au BC » : PARTIEL (le dernier prix reçu est proposé) ; grille contractuelle datée : RESTE. Évaluer fournisseur : RESTE. |
| 28 | Factures fournisseurs (`m7-factures-fournisseurs`) | EXISTE | Rapprochement à trois, filtres rapprochement, règlement, comptabilité, fournisseur, période ; validation par le comptable (07/12) ; AIB sur prestations de service au taux saisi par retenue : DOCUMENTÉ. **Filtre « Échéance dépassée » : APPLIQUÉ 08/12** (`achEcheanceDepassee`). Recette « BAP bloqué par un écart non résolu » : DOCUMENTÉ (payable plafonné, `REGLEMENT_EXCEDE_PAYABLE`). |
| 29 | Fiche facture fournisseur | EXISTE | HT / TVA / avoir, scan, règlements, reste à payer : DOCUMENTÉ. Filtre « lignes en écart uniquement » : RESTE (petit). |

Synthèse : avant cette passe, 9 EXISTE, 20 PARTIEL, 0 ABSENT ; après, 19 EXISTE, 10 PARTIEL, 0 ABSENT.

## 4. Filtres avancés

Tous passent par le composant de filtres du kit (`FiltreTableau` de `TableauSigh`, ou les axes du tableau de bord) ; les options viennent des fiches, des référentiels ou du domaine (`packages/domaine/lib/src/stock/stock_v4.dart`, `apps/poste/lib/modules/m6/v4_filtres.dart`).

| Écran | Présents avant le 08/12 | Ajoutés le 08/12 | Non ajoutés (motif) |
|---|---|---|---|
| Tableau de bord stock | Catégorie, emplacement, période, type de mouvement | **Dépôt** | — |
| Référentiel produits | Catégorie, état du stock, forme, groupe de taxe, assurance, à valoriser, archivés (onglet) | **Surstock** (état du stock), **Conservation** | Classe ATC, liste I / II : champs absents |
| Fiche produit | Onglets dépôts, lots, mouvements | — | Période d'historique, fournisseurs agréés : RESTE |
| Importation Grand Stock | Statut de ligne (moteur d'import) | — | Dépôt cible : non applicable |
| Stock gros | Catégorie | **Niveau de stock, Emplacement** | — |
| Stock détail | Catégorie | **Niveau de stock, Emplacement** | Point de dispensation : non applicable ; classe thérapeutique : champ absent |
| Transferts | Destination, statut, famille | — | Dépôt source : non applicable |
| Mouvements | Type, stock (dépôt), nature, produit, opérateur, période | **Lot** | — |
| Lots & péremptions | État, échéance, quarantaine | **Fournisseur du lot, Emplacement** | Dépôt : le lot ne porte pas de dépôt |
| Alertes & seuils | Onglets (rupture, sous-seuil, péremptions) | **Catégorie, Dépôt en alerte, Fournisseur** | CMM : fenêtre à fixer ; surstock : RESTE |
| Étiquetage & emplacements | Zone | **Zone thermique ; articles : Emplacement (sans / avec), Conservation, Chaîne du froid** | Dépôt : non applicable |
| Pharmacie interne | Service, séjour, prescripteur, statut | **Période** | Degré d'urgence : champ absent |
| Pharmacie externe | Circuit, compagnie, statut, dispensateur | **Période** | Type d'ordonnance : champ absent |
| Dispensation | État, origine (canal) | **Prescripteur, Période** | Pharmacien validateur : non porté par le registre |
| Suivi des ventes | Client, compagnie, produit, dispensateur, période | — | Mode de règlement, caissier : RESTE (pièces de caisse) |
| Inventaires | — | **Statut, Dépôt, Écarts, Période** | — |
| Pertes, casses & rebuts | Nature, motif, validation | **Période** | — |
| Point du stock valorisé | Date, dépôt, famille, masquer les nuls | — | — |
| Bons d'expression de besoins | Étape, service, période, statut, urgence, demandeur | — | — |
| Bons de commande | Statut, fournisseur, période, origine, auteur | — | — |
| Bons de livraison | Fournisseur, réception, statut, dépôt, période | — | N° BC : par la recherche |
| Réceptions & contrôles | — | **Fournisseur, Période** (deux tableaux) | Conformité : aux bons de livraison |
| Écarts de livraison | Fournisseur, type, statut, période | — | — |
| PV consommables | Statut, conclusion, période | **Fournisseur** | — |
| PV réactifs | Statut, conclusion, visa du biologiste, période | **Fournisseur, Chaîne du froid respectée** | — |
| Fournisseurs | Catégorie, AIB, statut | **Ville** | Pays : champ absent |
| Fiche fournisseur | Onglets | — | — |
| Factures fournisseurs | Rapprochement, règlement, fournisseur, comptabilité, période | **Échéance dépassée** | — |
| Fiche facture | — | — | Lignes en écart : RESTE |

## 5. Nouvelles fonctionnalités

Taille : petit (un écran, une règle, moins d'une journée), moyen (deux ou trois fichiers et une règle au domaine, un à deux jours), grand (nouvelle collection, plusieurs écrans ou un autre module, plus de deux jours). Base : le nombre de fichiers et de règles touchés, mesuré sur l'existant.

| Fonctionnalité | Priorité | Taille (base) | État |
|---|---|---|---|
| Code d'article unique, archivés compris | P0 | petit (une règle, un écran) | **APPLIQUÉ** |
| Import Grand Stock : péremption dépassée rejetée | P0 | petit (une règle, un vecteur) | **APPLIQUÉ** |
| Valeur du stock : un seul calcul (tableau de bord = point du stock), point du stock au PAMP | P0 | petit (une règle, deux écrans) | **APPLIQUÉ** |
| Stock non modifiable par la fiche produit (modification) : seul un mouvement tracé le change | P0 | petit (un formulaire) | **APPLIQUÉ** |
| Prix de cession par catégorie (médicament PAMP ; autre article prix validé) au comptoir et au client libre | P0 | petit (deux règles) | **APPLIQUÉ** |
| Conservation « chaîne du froid » et signal hors emplacement froid | P1 | moyen (champ, règle, écran) | **APPLIQUÉ** |
| Filtres avancés (§ 4) | P1 | moyen (dix-sept écrans, un fichier de filtres) | **APPLIQUÉ** |
| Unité de gestion unique du stock (gros en boîtes, détail en unités, PAMP par quelle unité ?) | P0 | grand (fiche, mouvements, valorisation, reprise) | RESTE : question au pharmacien et au comptable (§ 7) |
| Stock initial saisi à la CRÉATION d'un article sans mouvement d'entrée | P0 | petit (écrire le mouvement « stock initial ») | RESTE |
| Verrouillage de la période après un inventaire validé | P1 | moyen (garde du magasin) | RESTE |
| Double validation d'une perte au-delà d'un seuil paramétré | P1 | moyen (paramètre daté, règle, écran) | RESTE (seuil à décider) |
| Refus nommé à la validation d'une commande dont le fournisseur est suspendu | P1 | petit | RESTE |
| Blocage des réactifs non visés au laboratoire | P1 | petit (lecture de `achRefusUtilisationReactifs` dans le laboratoire) | RESTE (zone du laboratoire) |
| Pharmacovigilance : patients ayant reçu un lot | P2 | moyen (lecture des dispensations par lot) | RESTE |
| Alertes : onglet surstock, CMM et quantité suggérée sur la CMM | P2 | moyen | RESTE (fenêtre de la CMM à fixer) |
| Arrêté mensuel du point du stock | P2 | moyen (instantané daté) | RESTE |
| Dosage, classe ATC / thérapeutique, liste I / II à la fiche produit, filtres associés | P2 | moyen (champs, import, filtres) | RESTE (liste à valider par le pharmacien) |
| Degré d'urgence d'une dotation, kits d'urgence | P2 | moyen | RESTE (composition des kits : pharmacien) |
| Type d'ordonnance, substitution par générique, interactions médicamenteuses | P2 | grand (référentiel absent) | RESTE |
| Suivi des ventes : mode de règlement, caissier | P2 | petit (lecture des pièces de caisse) | RESTE |
| Fournisseurs : taux de service, respect des délais, évaluation, grille tarifaire contractuelle datée | P2 | moyen | RESTE |
| Fiche facture : « lignes en écart uniquement » | P2 | petit | RESTE |

## 6. Écrans manquants proposés (PROPOSÉ, validation nommée attendue)

| Écran proposé | Pourquoi | Qui valide |
|---|---|---|
| Retours fournisseurs (périmés, non conformes) | Le circuit « retour aux fournisseurs habilités » existe en texte, pas en pièce | Pharmacien, Direction |
| Pharmacovigilance (lot → patients) | Demandé comme bouton aux lots ; un écran le rendrait exportable | Pharmacien |
| Kits d'urgence (composition, délivrance en un geste) | Demandé à la pharmacie interne | Pharmacien, Responsable Bloc Opératoire |

## 7. Questions ouvertes

| Question | Qui tranche |
|---|---|
| Unité de gestion : le stock gros se compte en boîtes et le détail en unités après déconditionnement ; le total additionne les deux et la valeur multiplie par un seul PAMP. Faut-il un stock tenu en une seule unité (l'unité de dispensation) ? | Pharmacien et comptable |
| Arrondi de la valeur : PAMP arrondi au franc avant multiplication (vues de la maquette) ou valeur exacte arrondie à la ligne (tableau de bord, point à une date) ? | Comptable |
| Seuil financier au-delà duquel une perte exige une seconde validation (pharmacien chef puis Direction ou comptable) ; tant qu'il n'est pas fixé, la règle d'aujourd'hui (une autre personne) reste | Direction et comptable |
| Durée de vie résiduelle minimale à la réception (la spécification dit 12 mois ; aujourd'hui, le préavis de péremption de la clinique) | Pharmacien (et biologiste pour les réactifs) |
| Fenêtre de calcul de la CMM (nombre de mois) | Pharmacien, gestionnaire de stock |
| Liste des classes thérapeutiques et des listes I / II à porter à la fiche | Pharmacien |
| Composition des kits d'urgence (césarienne, paludisme grave) | Pharmacien, médecin chef |
| Les noms d'organismes publics d'achat cités dans des textes de l'écran et des exemples d'import (fournisseurs habilités) restent-ils, ou passent-ils à une mention générique ? | Direction |

## 8. Ce qui n'est pas vérifié

- La suite complète du poste n'a pas été lancée (consigne : fichiers touchés seulement, sous verrou).
- Le banc de synchronisation n'a pas été relancé (le champ `conservation` voyage avec la fiche produit, sans nouvelle collection).
- Le mobile ne suit pas ces écrans.
