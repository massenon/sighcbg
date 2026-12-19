# Analyse — Dotations, dons & gratuités (08/12/2026)

Lecteurs : la Direction (périmètre, ruban, seuil, MECeF), le comptable (comptes SYSCOHADA, valorisation, reliquats), le pharmacien (lots donnés), l'équipe de recette.
Objet : dire où et comment la clinique gère les dons qu'elle REÇOIT (dotations entrantes) et ceux qu'elle ACCORDE (dotations sortantes), ce qui est construit, et ce qui attend une décision nommée.

## 1. Sources

| Source | Nature | Autorité |
|---|---|---|
| Demande de la Direction du 08/12/2026 (« nouvel écran et dans quel ruban pour les Dotations… ») | arbitrage écrit | fait foi sur le besoin |
| Proposition détaillée de la Direction (`ANALYSE_ECRANS_1.txt`, 70 lignes, lue en entier) : écrans A et B, champs des écrans existants, cas d'utilisation 1 à 3, plan de recette (tests 1 à 3) | proposition | fait foi sur le périmètre fonctionnel ; ses exemples chiffrés (50 000 FCFA, 10 000 000 FCFA) sont des EXEMPLES |
| `docs/prd/DECISIONS-2026-11-21.md` (01/12 au 08/12/2026) | décisions datées | **font foi** en cas de conflit |
| Code existant (caisse par versements, stock v2 FEFO, prise en charge du personnel, référentiel SYSCOHADA du 07/12/2026) | mesure | état réel |

Les noms d'organismes cités en exemple dans la proposition ne sont repris NULLE PART (code, graine, tests) : les données d'essai sont fictives (« Fondation d'essai », « ONG d'essai »).

## 2. Existant mesuré (avant cette passe)

- Aucun écran ni aucune collection de dons. Le mot « dotation » désigne déjà, au module Stock, la **dotation interne** d'un service ou d'un patient hospitalisé (collection `dotations`) : les dons ont donc leurs propres collections (`donateurs`, `enveloppesDotation`, `prisesEnChargeSociales`, `campagnesGratuites`).
- La caisse règle une facture par **versements** typés (`typesVersement`, `modalitesVersement`), chaque modalité pouvant porter son propre compte ; l'écriture d'un versement est « débit du compte du versement / crédit 706 » (RG-10 contrôlé avant écriture).
- La **prise en charge du personnel** (06/12/2026) : soins gratuits, NON comptabilisés, traçables, bon M10 non fiscalisé. Ce n'est pas un don.
- Les **remises** sont autorisées depuis le 08/12/2026 (agent caisse séparé) : écriture « remises accordées ». Un don n'est pas une remise.
- Stock : lots FEFO (`stkLotsSortables`, `lotFefo`), quarantaine, PAMP pour les médicaments (RG-02).

## 3. Recommandation de ruban (UNE option)

**Recommandé : un ruban « Dotations », placé juste après « Assurance », portant une seule rangée « Dotations & action sociale » (rangée SECONDAIRE du module technique M8).**

| Option | Pour | Contre |
|---|---|---|
| A. Rangée dans le ruban « Caisse » | proximité du règlement | la décision du 08/12/2026 réserve le ruban Caisse à « Facturation & Caisse » seule (test de non-régression) ; les dons concernent aussi le comptable, la pharmacie et l'action sociale |
| B. Rangée dans le ruban « Compta » | écritures | le travail quotidien (demandes, approbations, remises de médicaments) n'est pas comptable ; le caissier et le pharmacien n'ouvrent pas ce ruban |
| **C. Ruban « Dotations » (retenu)** | transverse (Direction, comptable, caissier, pharmacien) ; même famille que « Assurance » (un **tiers payeur**) ; n'apparaît qu'aux rôles qui ouvrent l'un de ses écrans | un ruban de plus dans la barre |

Pourquoi C : la dotation est un **payeur** comme l'assureur, pas une remise ni une écriture comptable seule ; la placer après « Assurance » le dit. Techniquement : rangée secondaire du module M8 (aucun nouveau module, aucun identifiant renommé, la fermeture de M8 la ferme), droits **dérivés** (aucune entrée dans `rbac.json`), réglage unique dans `donnees_navigation.dart` (`domaineRubanDotations`).

## 4. Périmètre

**Dans le périmètre** (construit, voir §6) :
- ENTRANT : dotation financière (enveloppe : montant, consommé, solde, périmètre de secteurs, expiration), don en nature (lots entrés au stock avec l'origine « don »), équipement (immobilisation reçue à titre gratuit).
- SORTANT : prise en charge sociale (indigence, campagne, geste de la Direction, autre motif social) imputée sur une enveloppe ; campagne gratuite ; remise gratuite d'un médicament donné.
- Fonds social interne de la clinique = un donateur de catégorie « fonds interne » (sa consommation est une charge : dons accordés).

**Hors périmètre** :
- les soins du personnel et de sa famille (prise en charge du personnel, M10, décision du 06/12/2026) : refus nommé `DOT_MOTIF_PERSONNEL` si on tente de les passer en don ;
- les remises (décision du 08/12/2026) : un don n'est jamais saisi comme remise ;
- le mobile (`apps/mobile`) : il ne suit pas encore ces écrans (plus tard) ;
- la reprise annuelle de la subvention d'investissement au résultat, la restitution d'un reliquat au donateur : **plus tard**, après décision du comptable.

## 5. Invariants (renvoi)

RG-03 (stock jamais négatif : la remise gratuite ne prend que les lots donnés, rien ne sort au-delà), RG-05 (FEFO), RG-10 (écritures équilibrées, contrôlées avant écriture, en brouillon), RG-12 (journal), RG-14 (rien ne se supprime : rejet, clôture, archivage), refus nommés (`code`, `motif`, `geste`), commande interdite absente. **Nouveaux invariants du circuit** :
- I-DOT-1 : le solde d'une enveloppe financière = montant − versements « Dotation » non annulés ; jamais négatif ; il n'est recopié nulle part (une source : les versements).
- I-DOT-2 : une imputation est refusée au-delà du solde, hors périmètre, après expiration, sur une enveloppe non validée ou clôturée.
- I-DOT-3 : un lot d'origine « don » ne sort jamais par la FEFO ordinaire ni par la vente.

## 6. Exigences, statut et ce qui est construit

### 6.1 Écran A — « Fonds & donateurs » (`m8-dotations-fonds`, ruban Dotations)

| Exigence | Source | Statut | Construit |
|---|---|---|---|
| Répertoire des donateurs (État, ONG, fondation, mécène, fonds social interne) | proposition, écran A | DOCUMENTÉ | onglet « Donateurs & partenaires », filtre Catégorie |
| Portefeuille des enveloppes : alloué, consommé, solde, périmètre, expiration | proposition, écran A | DOCUMENTÉ | onglet « Enveloppes & dons » ; état LU (en attente, active, épuisée, expirée, clôturée) |
| Filtres : type, donateur, statut, affectation clinique | proposition | DOCUMENTÉ | 4 filtres (l'affectation « tout service » couvre chaque secteur) |
| Actions : enregistrer un don entrant, allouer une enveloppe financière, intégrer un don en stock, rapport d'utilisation donateur, attestation de don | proposition | DOCUMENTÉ | « Enregistrer un don entrant » (nature : financière / médicaments-stock / équipement), « Valider (rendre disponible) », « Intégrer le don en stock pharmacie », « Rapport d'utilisation au donateur » (PDF), « Attestation de don » (PDF), « Clôturer l'enveloppe » |
| Validation de l'enveloppe avant tout usage | PROPOSÉ (contrôle interne) | à valider : Direction | une enveloppe non validée ne règle rien (`DOT_ENVELOPPE_NON_VALIDEE`) |
| Reçu FISCAL de don | proposition (« reçu fiscal / attestation ») | QUESTION | l'attestation porte « valeur de reçu fiscal : non établie » (§9, Q5) |
| 4 KPI au plus | décision | ARBITRÉ | enveloppes actives, solde disponible, consommé, en attente de validation |

### 6.2 Écran B — « Dons & gratuités » (`m8-dons-gratuites`, ruban Dotations)

| Exigence | Source | Statut | Construit |
|---|---|---|---|
| Demande d'exonération / indigence : enquête (revenus, situation, justificatif), taux, enveloppe source | proposition, écran B | DOCUMENTÉ | « Accorder une prise en charge sociale » ; justificatif obligatoire pour l'indigence |
| Approbation / rejet ; au-delà d'un seuil, validation électronique de la Direction | proposition, recette écran B | DOCUMENTÉ (le chiffre 50 000 est un exemple) | seuil = paramètre daté (50 000, « à confirmer par la Direction ») ; au-delà, geste `dotation_accorder` (Direction) ; le demandeur n'approuve pas sa propre demande |
| Journal des soins et médicaments offerts : coût pour la clinique vs facturé au patient | proposition | DOCUMENTÉ | onglet « Journal » : coût, part de la dotation, laissé au patient |
| Campagnes gratuites (actes exonérés automatiquement) | proposition | DOCUMENTÉ | onglet « Campagnes » ; pendant une campagne ouverte, la caisse accepte la dotation sans demande individuelle, dans le périmètre de la campagne |
| Filtres : motif, fonds imputé, service, validateur, période | proposition | DOCUMENTÉ | 6 filtres (+ statut) |
| Actions : accorder, approuver/rejeter, clôturer campagne, exporter bilan social (PDF/Excel) | proposition | DOCUMENTÉ | toutes ; export Excel/CSV des tableaux, « Bilan social (PDF) » |
| Motif « Personnel/Famille » | proposition (filtre) | **CONTREDIT** (décision du 06/12) | NON appliqué : refus nommé, renvoi au bon M10 (§8) |
| Délivrer sur stock don | proposition (pharmacie : dispensation) | DOCUMENTÉ | « Délivrer sur stock don » (geste `dotation_stock`) |

### 6.3 Champs et passerelles dans les écrans existants

| Module | Proposition | Construit | Reste |
|---|---|---|---|
| **Caisse & facturation** | mode de règlement « Dotation / Fonds social » + liste de l'enveloppe ; ventilation part patient / part fonds ; reçu « pris en charge par… » | à la validation d'une enveloppe financière, un **type de versement** « Dotation / Fonds social » et une **modalité par enveloppe** (à son compte) sont créés : la caisse les offre sans écran nouveau. Contrôle AVANT écriture (`refusDotationCaisse`) : enveloppe validée, ouverte, non expirée, solde, périmètre × taux accordé, reste de la prise en charge. Au-delà du solde : refus qui nomme le reliquat (« limiter à 30 000 ; 10 000 restent au patient », recette test 2). La facture est émise au tarif et normalisée ; l'écriture est « débit du compte de l'enveloppe / crédit 706 » — **jamais une remise**. | le reçu détaillé porte le libellé du versement (« Dotation / Fonds social ENV-… — donateur ») ; une mention dédiée « Pris en charge par… » sur le ticket n'est pas ajoutée (MECeF : le ticket ne mentionne pas les versements, décision existante) ; le champ « motif de gratuité » est porté par la prise en charge, pas par la facture |
| **Pharmacie : réceptions** | type d'entrée « Don reçu », donateur, valeur estimée ; prix d'achat 0 ; lot tagué [DON] | « Intégrer le don en stock pharmacie » (depuis Fonds & donateurs) : lot `origineStock = don`, `prixAchat = 0`, valeur estimée en mention, mouvement « Entrée — don reçu » ; le coût moyen (PAMP) n'est pas recalculé | l'écran « Réceptions & contrôles » (M7) n'a pas reçu de type « don » : l'entrée passe par l'écran A (un seul chemin) |
| **Pharmacie : dispensation / comptoir** | délivrer sur stock don ; interdire la vente payante des lots [DON] | la FEFO ordinaire (`stkLotsSortables`, `lotFefo`) **ignore** les lots donnés ; « Envoyer à la caisse » (vente au comptoir) est refusé au-delà du stock vendable (`DOT_VENTE_STOCK_DON` : « Produit issu d'un don — vente interdite », recette test 1) ; remise gratuite FEFO parmi les lots donnés seulement | la facture « client libre » de l'écran Facturation n'est pas contrôlée (§7) |
| **Stock : point valorisé & mouvements** | filtre et colonne « Origine stock » | les lots et mouvements portent `origineStock = don`, `enveloppeId`, `valeurEstimee` | le filtre « Origine » des écrans de stock n'est pas ajouté (écrans tenus par un autre chantier, §7) |
| **Comptabilité** | comptes dédiés classe 7 / classe 6 ; écritures automatiques | réception d'un don financier externe 521100 / 477000 ; consommation 477000 (ou 658200 pour le fonds interne) / 706000 par la caisse ; équipement 241000 / 141800 ; don en nature : rien (à zéro, défaut) ou 601000 / 758000 (valeur estimée). Tout en brouillon, équilibré, comptes **paramètres datés** | §9 Q2 à Q4 |
| **Dossier patient** | case « indigent / bénéficiaire », n° de bon social ou code de campagne ; badge vert | action « Marquer le dossier indigent / bénéficiaire » (champs `indigent`, `bonSocial` de la fiche patient) ; badge « Prise en charge sociale » dans « Dons & gratuités » (`dotBeneficiaire`) | le badge n'est pas encore affiché dans l'en-tête du dossier patient (M1, autre chantier) ; la case n'est pas dans le formulaire « Nouveau patient » |

### 6.4 Droits

Trois gestes réservés nouveaux, portés par la fiche de rôle (aucune migration nécessaire : un geste sans décision suit son origine, `DroitsGestes.peut`) :

| Geste | Origine | Ce qu'il permet |
|---|---|---|
| `dotation_gerer` | admin, da, direction, comptable | enregistrer donateur et don, valider, clôturer une enveloppe |
| `dotation_accorder` | da, direction | approuver une prise en charge au-delà du seuil ; clôturer une campagne |
| `dotation_stock` | pharmacien, stock, admin, da | intégrer un don en stock ; délivrer sur stock don |

Lecture des écrans : dérivée (droits composés) — « Fonds & donateurs » de « Écritures comptables » sinon « Lots » ; « Dons & gratuités » de « Recettes par période » sinon « Lots ». Si la Direction veut un autre public, la fiche de rôle le règle sans code ; si un geste doit être RETIRÉ à un rôle déjà installé, une migration du type `migration_droits_accueil.dart` le posera (non nécessaire aujourd'hui).

## 7. Circuits et cas d'utilisation (recette)

**UC 1 — Don de médicaments.** (1) Fonds & donateurs › « Enregistrer un don entrant », nature « Médicaments / stock », valeur estimée. (2) « Valider ». (3) « Intégrer le don en stock pharmacie » : article, quantité, n° de lot, péremption, valeur unitaire estimée → lot `don`, coût nul. (4) Dons & gratuités › prise en charge approuvée → « Délivrer sur stock don » : sortie FEFO parmi les lots donnés, rapport du donateur alimenté. *Attendu* : stock de la pharmacie + quantité ; PAMP inchangé ; vente au comptoir au-delà du stock commercial refusée.

**UC 2 — Césarienne offerte.** (1) Dons & gratuités › « Accorder une prise en charge sociale » (150 000, enveloppe Maternité). (2) Au-delà du seuil : la Direction approuve (un autre rôle reçoit `DOT_VALIDATION_DIRECTION`). (3) Caisse : versement « Dotation / Fonds social », modalité = l'enveloppe → contrôles, facture soldée, normalisée au montant, écriture 477000 (ou 658200) / 706000.

**UC 3 — Échographe donné.** (1) Don « Équipement », désignation, service, valeur estimée. (2) « Valider » → fiche d'immobilisation « Don de … — inaliénable », écriture 241000 / 141800.

**Plan de recette** (rejoué par `packages/domaine/test/dotations_test.dart` et `apps/poste/test/dotations_ecrans_test.dart`) :
- Test 1 (étanchéité) : vendre la quantité issue d'un don → `DOT_VENTE_STOCK_DON` ; la FEFO ordinaire saute le lot donné même s'il périme le premier.
- Test 2 (plafond) : enveloppe 100 000 ; 70 000 réglés ; 40 000 refusés (`DOT_SOLDE_INSUFFISANT`, le geste nomme 30 000) ; 30 000 par l'enveloppe et 10 000 par le patient passent dans le MÊME règlement (une prestation ne se règle qu'entière, règle des versements) ; l'enveloppe devient « épuisée ».
- Test 3 (traçabilité) : le rapport du donateur porte dossier, date, acte, montant ou quantité, validateur ; une ligne incomplète est marquée « À compléter », jamais masquée.
- Écran B : au-delà du seuil, seule la Direction approuve ; motif « personnel » refusé.
- Écran A : sans validation, rien ne se règle ; après clôture, la modalité de caisse disparaît.

## 8. Ce qui contredit une décision datée (NON appliqué)

| Proposition | Décision | Traitement |
|---|---|---|
| Motif « Personnel/Famille » parmi les motifs de gratuité | 06/12/2026 : soins du personnel gratuits, NON comptabilisés, bon M10 non fiscalisé | refusé (`DOT_MOTIF_PERSONNEL`), renvoi au bon M10 |
| « Ventilation automatique Part Patient = 0 FCFA » au sens d'une remise | 08/12/2026 : remises autorisées mais distinctes ; un don n'est pas une remise | la part de la dotation est un **versement** d'un payeur ; aucune écriture de remise |
| Entrée en stock à 0 FCFA « pour ne pas fausser le CUMP » | RG-02 : PAMP des médicaments | compatible : le lot donné n'entre pas dans le PAMP ; sa valeur estimée reste une mention (paramètre `dotations.valorisationDonsNature`) |
| « Génération automatique d'écritures d'équilibrage lors des gratuités » | comptabilité à l'encaissement (cas B), RG-10 | l'écriture naît au **règlement** par la dotation (encaissement), équilibrée, en brouillon |

## 9. Questions ouvertes (qui tranche)

| # | Question | Défaut construit (le plus prudent) | Qui |
|---|---|---|---|
| Q1 | MECeF : une prestation offerte doit-elle être normalisée ? | facture normalisée au montant, réglée par la dotation comme payeur (paramètre `dotations.mecefPrestationOfferte`, l'autre valeur n'est PAS branchée) | Direction + comptable |
| Q2 | Compte des fonds reçus d'un donateur à consommer | 477000 (produits constatés d'avance) — PROPOSÉ ; alternatives : subvention d'exploitation 71x, fonds dédiés | comptable |
| Q3 | Compte des dons accordés (fonds social) | 658200 (SYSCOHADA 6582 dons) — PROPOSÉ | comptable |
| Q4 | Équipement reçu : 241000 / 141800 ; reprise annuelle au résultat (865) ; don en nature valorisé 601000 / 758000 | PROPOSÉS ; reprise non écrite | comptable |
| Q5 | L'attestation de don vaut-elle reçu fiscal pour le donateur ? | non : mention « non établie » | comptable (+ juriste si besoin) |
| Q6 | Seuil de validation de la Direction | 50 000 FCFA (exemple de la proposition) | Direction |
| Q7 | Sort du reliquat d'une enveloppe clôturée ou expirée (restitution, reprise en produit) | rien n'est écrit ; reliquat lisible sur l'enveloppe | comptable + Direction (selon la convention du donateur) |
| Q8 | Qui demande une prise en charge (assistant social ? médecin ?) — aucun rôle « assistant social » n'existe | quiconque édite « Dons & gratuités » | Direction |
| Q9 | Stock donné : entrée directe à la pharmacie (stock de détail) ou au magasin (gros) ? | pharmacie (détail) | pharmacien |

## 10. Reste à faire (nommé)

- Badge « Prise en charge sociale » dans l'en-tête du dossier patient (M1) et case « indigent » au formulaire patient.
- Filtre « Origine du stock » (acheté / don) dans les écrans « Lots » et « Mouvements » (M6).
- Contrôle `DOT_VENTE_STOCK_DON` sur la facture « client libre » (Facturation) et sur la délivrance après paiement.
- Type d'entrée « Don reçu » dans « Réceptions & contrôles » (M7), si la Direction veut un second chemin.
- Suivi par le mobile ; série de numérotation paramétrable (`ENV`, `PCS`, `CAMP` sont des séries locales `PRÉFIXE-AAAA-NNNNN`).
