# Achats & fournisseurs (M7) : les onze écrans de la spécification du 06/12/2026

La Direction a remis le 06/12/2026 la spécification des onze écrans « Achats & fournisseurs ». Cette note donne le relevé initial
(ce qui existait, écran par écran), ce qui est fait, ce qui reste, et les limites. Les règles sont au domaine
(`packages/domaine/lib/src/achats/achats_v2.dart`, vecteurs `packages/domaine/test/vecteurs/achats-v2.json`) ; les écrans sont sous
`apps/poste/lib/modules/m7/` (fichiers d'origine étendus, compléments dans `v2_*.dart`).

Rien n'est une collection de plus : un écart vit sur son bon de livraison (`ecarts`), un règlement et un avoir sur leur facture
(`reglements`, `avoirs`). Aucun taux d'AIB, aucun compte, aucun nom d'agent n'est écrit dans le code.

## Relevé initial (avant ce lot)

| N° | Écran | État | Ce qui existait | Ce qui manquait |
|---|---|---|---|---|
| 1 | Bons d'expression de besoins | PARTIEL | Quatre vues, arbitrage (valider, rejeter avec motif, complément), PDF, filtres étape et service | Filtres période, demandeur, urgence, statut à cinq états ; conversion en bon de commande (le geste ouvrait l'écran des commandes sans créer la commande) |
| 2 | Bons de commande | PARTIEL | Registre, validation RG-04 par geste réservé, PDF, filtres statut et fournisseur, identité par le contenu | Origine, auteur, période ; totaux HT, TVA, TTC ; envoyer ; générer la réception ; dupliquer ; statuts « partiellement livrée » et « annulée » |
| 3 | Bons de livraison | PARTIEL | Registre, saisie manuelle, PDF, un bon par réception | Plusieurs bons par commande ; numéro du bon du fournisseur ; dépôt de destination ; scan du bon signé ; statut à trois états |
| 4 | Réceptions & contrôles | PARTIEL | Pointage reçu / commandé, entrée en stock gros, CUMP, deux à trois contrôleurs | Lots, péremptions et prix d'achat obligatoires ; résultat du contrôle ; écart typé ; livraison partielle (une commande passait « livrée » avec un manquant) |
| 5 | Écarts de livraison | PARTIEL (lecture seule) | Registre déduit des bons, état imprimé | Types, statuts, traitement (avoir, relivraison, clôture), fiche de non-conformité, reliquat, lien avec l'avoir |
| 6 | PV consommables | PARTIEL | PV à trois signatures, conclusion, réserves, PDF | Commission (magasinier, surveillant ou pharmacien, comptable), observations, PV signé puis validé, PDF officiel |
| 7 | PV réactifs | PARTIEL | Chaîne du froid | Intégrité, péremption suffisante, certificat d'analyse, visa du biologiste |
| 8 | Fournisseurs | PARTIEL | Registre, indicateurs, export | Filtres catégorie, AIB, statut ; IFU saisissable ; totaux achats / payé / encours ; export des soldes |
| 9 | Fiche fournisseur | PARTIEL | Tiroir d'identité, historique des commandes | Onglets ; RCCM, courriel, RIB, délai de règlement ; catalogue et derniers prix d'achat ; historique complet ; solde dû ; extrait de compte |
| 10 | Factures fournisseurs | PARTIEL | Registre, anomalie sur les montants, retenue d'AIB au taux saisi, AIB subi | Saisie d'une facture ; rapprochement à trois par article ; numéro normalisé ; statut comptable ; totaux ; comptabilisation ; règlement |
| 11 | Fiche facture fournisseur | PARTIEL | Tiroir de la facture | Prix du bon de commande contre prix facturé ; ventilation comptable ; scan ; règlements ; attestation de retenue ; avoir ; impression |

Aucun écran n'était ABSENT ; aucun n'était complet.

## Ce qui est fait

| N° | Fait |
|---|---|
| 1 | Filtres période, statut (brouillon, en attente, approuvé, rejeté, converti en BC — déduit de l'étape), urgence, demandeur, service, étape ; le numéro se cherche dans la barre de recherche. « Convertir en bon de commande » en un clic : la commande naît « en attente de validation Direction » (RG-04) à la quantité accordée, chez le fournisseur habituel des articles (demandé s'il ne se lit nulle part) ; le besoin passe en préparation et porte la référence de sa commande. Annulable. |
| 2 | Filtres fournisseur, statut, origine (besoin, alerte de stock, saisie directe), auteur, période. Totaux HT, TVA (taux saisi sur la commande), TTC. Envoyer au fournisseur (commande validée seulement). Générer la réception (annonce un bon de livraison). Dupliquer (brouillon neuf à relire). Annuler (motif obligatoire, refusé dès qu'un bon existe). Commande depuis les alertes de stock (propositions du stock, par fournisseur habituel). Statuts « partiellement livrée » et « annulée », pris en compte par la règle de non-régression de la synchronisation. |
| 3 | Plusieurs bons par commande : le reste à livrer se lit sur les bons contrôlés. Numéro du bon du fournisseur (la référence interne reste celle de la série des bons). Dépôt de destination (dépôts du stock). Scan du bon signé, rangé aux documents comptables numérisés. Statut : en attente de contrôle, réceptionné, litige (tant qu'un écart est ouvert). |
| 4 | Pointage accepté / refusé / manquant contre l'attendu. Lot, péremption et prix d'achat unitaire obligatoires pour toute quantité acceptée (refus nommés) ; lot périmé refusé ; péremption sous le préavis signalée. Seul l'accepté entre en stock (dépôt de destination), crée ou complète son lot, écrit son mouvement et recalcule le coût moyen pondéré au prix saisi. Résultat du contrôle déduit (conforme, avec réserves, non conforme). Écarts ouverts par le pointage. Commande « partiellement livrée » tant qu'il reste à livrer. |
| 5 | Registre des écarts avec type (manquant, endommagé, péremption trop courte, erreur de référence) et statut (ouvert, avoir reçu, relivraison attendue, clôturé). Avoir reçu (numéro exigé, porté sur la facture liée), relivraison du reliquat (annonce un bon ; l'écart se clôt à sa réception), clôture (motif exigé sans avoir ni relivraison). Fiche de non-conformité et état des écarts en PDF. |
| 6 | Commission de réception proposée d'après l'organigramme, observations, PV établi puis signé puis validé (validation : geste réservé « Valider les achats »). PDF officiel : nom de chaque membre sous sa ligne, intitulés lus à l'organigramme, « La Direction ». |
| 7 | Intégrité des emballages, température (conforme ou hors plage, relevé facultatif), péremption suffisante, certificat d'analyse. Visa du biologiste (geste réservé du validateur du laboratoire) ; `achRefusUtilisationReactifs` nomme le refus d'utiliser des réactifs non visés. |
| 8 | Filtres catégorie, AIB, statut ; raison sociale et IFU par la recherche. Colonnes IFU, AIB, statut. Onglet « Soldes » : achats de la période, payé, encours, par fournisseur, exportable. L'annuaire s'exporte par le tableau. Un fournisseur suspendu n'est plus proposé à une commande neuve. |
| 9 | Fiche en trois onglets : Identité & fiscalité (IFU, RCCM, adresse, téléphone, courriel, RIB, délai de règlement, AIB, statut), Catalogue & derniers prix d'achat (le prix reçu l'emporte sur le prix commandé), Historique (bons de commande, bons de livraison, factures et règlements, solde dû au compte fournisseur des Paramètres). Extrait de compte exportable et imprimable. |
| 10 | « Nouvelle facture » sur une commande : lignes facturées, TVA à part, numéro normalisé, échéance proposée d'après le délai de règlement. Rapprochement à trois par article (quantité facturée ≠ reçue, prix facturé ≠ prix du bon de commande, article hors commande). Filtres rapprochement, règlement, comptabilité, fournisseur, période. Totaux HT, TVA, AIB retenu, net à payer, reste. « Valider et comptabiliser » : journal des achats, comptes lus de l'automatisation documentée, pièce en brouillon équilibrée. Règlement par virement, chèque, espèces ou Mobile Money, sur un compte de trésorerie de la clinique. |
| 11 | Fiche : prix du bon de commande contre prix facturé, totaux, AIB au taux saisi, payable, ventilation comptable (écritures passées ou proposées), règlements, avoirs, scan. Attestation de retenue d'AIB, avoir du fournisseur (contre-passe la charge au prorata sur une facture comptabilisée), impression de la fiche. |

## Cas de recette

100 commandés, 90 conformes, 10 endommagés : 90 entrent en stock gros, un écart « endommagé » est ouvert pour 10, la commande est partiellement livrée.
La facture de 100 se rapproche en anomalie et n'est payable qu'à hauteur de 90 ; un règlement au-delà est refusé en nommant l'écart.
L'avoir du fournisseur ramène le net à payer à 90 et solde la commande ; la relivraison du reliquat clôt l'écart et rend les 10 payables.
Le coût moyen pondéré est recalculé au prix d'achat saisi : 50 en stock à 800 F et 90 reçus à 1 000 F donnent 929 F.

## Reste à faire

| N° | Reste |
|---|---|
| 1 | L'urgence d'un besoin n'a pas de niveau (case « urgent » seulement). |
| 2 | L'envoi au fournisseur est un changement de statut : aucun courriel ne part. |
| 4 | Une commande qui porte deux fois le même article se pointe ligne par ligne, mais la proposition de prix d'achat reste une par produit. |
| 5 | L'avoir rattaché à un écart sans facture liée reste à enregistrer sur la facture quand elle arrive. |
| 7 | Le laboratoire ne lit pas encore `achRefusUtilisationReactifs` : le visa est porté et affiché, mais rien ne bloque la paillasse (branchement hors de M7). |
| 10 | Une facture ne se saisit que sur une commande. La TVA reste dans la charge (voir les limites). |
| Mobile | L'application mobile ne suit pas ces écrans. |

## Limites et points à valider

- Le domaine du stock n'offre pas de fonction d'entrée en stock : la réception réutilise la formule d'origine du coût moyen pondéré
  (`pampApresEntree`, extraite de `calculerReception`) et la fiche de lot du stock (`transformerLot`).
- La valeur de cession lue par le stock (`stkPrixAchat`) prend d'abord le prix d'achat en vigueur, puis le coût moyen pondéré. Une réception à un
  autre prix recalcule le coût moyen pondéré et ouvre une proposition de changement du prix d'achat ; le prix en vigueur ne change qu'à son acceptation.
- Ventilation comptable : la charge porte le montant toutes taxes, le fournisseur est crédité du même montant. À valider par le Comptable.
- Les types d'écart et les modes de règlement d'un fournisseur sont deux listes de la clinique (`listes.m7.typesEcartLivraison`, `listes.m7.modesReglementFournisseur`),
  initialisées aux valeurs de la spécification : à valider par la Direction.
- La série des factures fournisseurs n'est pas au référentiel de numérotation : la référence suit celle des factures déjà au registre.
- Non vérifié : PostgreSQL de la mère, synchronisation de bout en bout des nouveaux statuts (banc non relancé), rendu PDF réel, application mobile.

## Vérifications du 06/12/2026

- Domaine : `achats_v2_test.dart` 18 essais passés ; avec `achats_test`, `circuit_synchro_test`, `parametres_test`, `valeurs_en_dur_d_test`,
  `parametres_service_test`, `commande_identite_test`, `commande_rang_definitif_test` : 189 passés, 0 échec.
- Poste : `m7_v2_test.dart` 13 essais passés ; `m7_achats_test`, `m7_fournisseurs_test`, `m7_pv_test` passés après adaptation des essais que la
  spécification change (conversion en un clic, lots obligatoires, commission du PV, « Nouvelle facture »).
- Parité des écrans : les neuf écrans de M7 restent à 100 % (descriptions, indicateurs et en-têtes d'origine gardés).
- Cliquet des valeurs en dur : aucun fichier des achats n'y figure. Contrôle d'identité : 0.
- Échecs constatés hors de M7, non traités ici : quatre essais de `m7_aib_subi_test` et `m7_retenue_aib_test` échouent à leur étape sur l'écran
  `m12-aib` (libellés du registre changés par la comptabilité) ; `parite_ecrans_test` s'arrête sur `m9-relances`.

## Hors de la zone des achats

- Fait : deux listes ajoutées à `packages/domaine/lib/src/parametres/definitions.dart` (`listes.m7.typesEcartLivraison`,
  `listes.m7.modesReglementFournisseur`).
- À faire par le banc de synchronisation : `packages/sync/banc/mere.js` garde sa copie des rangs d'une commande ; y ajouter « partielle » (entre
  « transmise » et « livree ») et « annulee » (fin), et « partielle » aux états en aval et détenus.
- À faire par le stock : une fonction d'entrée en stock (lot, mouvement, coût moyen pondéré) que la réception appellerait ; `stkPrixAchat` lit le
  prix en vigueur avant le coût moyen pondéré.
- À faire par le laboratoire : refuser l'utilisation d'un réactif dont le PV n'est pas visé (`achRefusUtilisationReactifs`).
