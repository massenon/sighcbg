# PRD — M8/M9 : la grille de prise en charge à la caisse, et la grille propre à un assuré

Statut : arrêté le 11/12/2026 par l'utilisateur (« Lance le développement ») ; Q1 à Q3 tranchées, Q4 à Q9 retenues dans leur option recommandée (§10 bis) ; réalisé le 11/12/2026 dans SIGH-CBG (écarts E5600 à E5607 de `docs/architecture/ECARTS-MAQUETTE.md`)
Sources :
- Demande de l'utilisateur du 11/12/2026 (fil « Rédiger la PRD des grilles par patient ») : « Fenêtre d'encaissement : elle a 4 blocs. La Synthèse, l'Assurance (Ajouter une couverture, Modifier, Changer). Est-ce que le Ajouter permet d'ajouter des grilles, et aussi la Synthèse, l'Assurance devraient afficher les grilles s'il y en a, ou permettre de la saisir par la caisse. Donc on peut avoir des grilles par patient. »
- PR [massenon/sighcbg#1](https://github.com/massenon/sighcbg/pull/1) (fenêtre d'encaissement en quatre blocs, saisie ligne à ligne de la grille d'une convention sans barème) et son report [massenon/sighcnt#2](https://github.com/massenon/sighcnt/pull/2) dans `clone-depuis-cbg/`.
- Décisions déjà rendues et citées, non rouvertes : RG-09 (carte valide à la date) ; T13 du 14/11/2026 (« dater aussi les garanties », une version par date d'effet, jamais un écrasement) ; 16/11/2026 (à date égale, la dernière saisie l'emporte) ; 06/12/2026 (cascade des règles et complémentaire de rang 2) ; 08/12/2026 (récapitulatif de l'assurance à la caisse, tiers payant arrêté) ; 10/12/2026 (couverture saisie à la caisse marquée « à vérifier par l'Assurance », régularisation des pièces émises par avoir et nouvelle facture).

## 1. Problème

Aujourd'hui la grille de prise en charge (les garanties : famille de prestation, taux, plafond, unité du plafond) n'existe qu'à deux niveaux : la **convention d'un souscripteur** (l'employeur ou le groupe, écran « Conventions ») et, à défaut, la **compagnie**. `garantiesDe()` (`packages/domaine/lib/src/caisse/prise_en_charge.dart`) cherche la grille du souscripteur de la couverture, puis celle de la compagnie, et sinon chaque ligne repart avec le motif « Convention non saisie pour … » ou « Assuré non rattaché à un souscripteur » : le patient paie tout.

Au guichet, cela donne trois gestes impossibles :

1. **Voir la grille qui s'applique.** La fenêtre d'encaissement (PR #1) a quatre blocs : la synthèse de la pièce (4 indicateurs), l'Assurance (`RecapAssuranceCaisse`), les prestations à régler, le règlement. Le bloc Assurance dit la compagnie, la police, le matricule, la validité, « Taux / convention » (le taux du dossier et le nom du souscripteur) et les parts. Il ne montre **jamais la grille** : le caissier ne peut pas répondre à « pourquoi ma consultation est à 80 % et mes analyses à 0 % ? » sans quitter la caisse pour « Conventions ».
2. **Saisir une grille depuis la caisse.** « Ajouter une couverture » ouvre la modale de « Assurés et cartes » : compagnie, police, matricule, expiration, souscripteur (facultatif), complémentaire. Aucune grille. Un assuré qui se présente avec une police **individuelle** (sans employeur, sans convention saisie) ou avec une attestation de prise en charge qui fixe ses propres taux reste à 100 % patient, sauf à créer un souscripteur fictif à son nom dans « Conventions ».
3. **Avoir une grille propre à un patient.** Le modèle n'a pas de niveau « assuré » : deux assurés de la même compagnie sans souscripteur partagent la grille de la compagnie, ou rien.

## 2. Objectifs et non-objectifs

Objectifs (un critère de recette chacun, repris au §5) :

- O1. Le bloc **Assurance** de la fenêtre d'encaissement, de « Nouvelle facture » et du tiroir de facture **affiche la grille applicable** au patient à la date de la pièce, avec sa **provenance** (grille de l'assuré, convention du souscripteur, grille de la compagnie) et sa date d'effet.
- O2. Le bloc **Synthèse** dit en une ligne **si une grille s'applique et laquelle** (ou « Aucune grille : le patient règle tout »).
- O3. La caisse peut **saisir une grille** depuis la fenêtre d'encaissement : à la création de la couverture (« Ajouter une couverture ») et sur une couverture existante (« Saisir la grille » / « Nouvelle version de la grille »), famille par famille, sans aucun taux proposé.
- O4. Une grille peut être **propre à un assuré** (portée par sa couverture, gérée à « Assurés et cartes ») : la prise en charge la lit quand l'assurance du patient n'a pas de grille saisie (décision du 11/12/2026).
- O5. Une grille saisie à la caisse suit la **même doctrine que la couverture saisie à la caisse** : marquée « à vérifier par l'Assurance », journalisée (RG-12), notifiée sans nom aux postes de l'Assurance, et les pièces déjà émises ne se réécrivent pas (régularisation par avoir et nouvelle facture).

Non-objectifs :

- Pas de modification du barème de référence ni de la grille d'une convention depuis la caisse : la convention d'un employeur se gère à « Conventions » (le bouton « Saisir la grille » de la caisse ne la touche pas).
- Pas de recalcul d'une pièce émise (une pièce émise ne se réécrit jamais).
- Pas d'interfaçage avec les SI des assureurs (CDCT §4.3), pas de lecture automatique d'une carte ou d'une attestation.
- Pas de grille de la complémentaire (rang 2) dans ce lot : voir Q7.

## 3. Utilisateurs et rôles

Les droits viennent de la matrice (`packages/rbac/data/rbac.json`), jamais d'un nom de rôle dans le code. Constat : le caissier a déjà `m8-paiements` et `m9-conventions` en écriture (`[1, 1, 0]`) ; aucune ouverture de droit n'est nécessaire pour la lecture ni pour la saisie depuis la caisse.

| Rôle | Voit | Fait | Ne doit pas |
|---|---|---|---|
| Caissier(ère) | La grille applicable dans les blocs Synthèse et Assurance | Ajoute une couverture avec sa grille, saisit ou versionne la grille propre d'un assuré | Modifier la grille d'une convention ou d'une compagnie depuis la caisse ; confirmer sa propre saisie si Q3 le réserve à l'Assurance |
| Responsable des assurances (rôles qui modifient « Assurés et cartes ») | La notification « grilles à vérifier » (nombre seul), la grille de l'assuré à « Assurés et cartes » | Confirme ou corrige la grille ; lance la régularisation des pièces touchées | — |
| Rôles en lecture seule de M8/M9 | La grille applicable | — | Voir les commandes d'écriture : **absentes**, pas grisées |
| Rôles sans M8/M9 | — | — | Voir une grille (RG-13) ; les mobiles ne reçoivent jamais `garanties` ni la nouvelle collection |

## 4. Parcours

**A. Patient assuré avec convention déjà saisie** (le cas d'aujourd'hui) : la caisse ouvre la pièce ; la Synthèse dit « Grille : convention <souscripteur> (depuis le <date>) » ; le bloc Assurance déplie la grille (familles, taux, plafonds) et, pour chaque prestation à régler, la « Règle appliquée ». Rien ne s'écrit.

**B. Patient sans couverture qui présente une police individuelle** : la caisse ouvre « Encaissement » ; le bloc Assurance propose « Ajouter une couverture » ; la modale porte la couverture (compagnie, police, matricule, expiration) **et une section facultative « Grille de prise en charge de l'assuré »** (une ligne par famille, taux et plafond vides). À l'enregistrement : la couverture naît marquée « à vérifier par l'Assurance » (existant), les lignes de grille naissent **version 1 de leur série, depuis le début de la couverture**, marquées elles aussi « à vérifier », le journal reçoit « Grille de l'assuré saisie depuis la caisse ». La pièce en cours, déjà émise, garde ses parts ; la liste « Factures émises à régulariser » s'ouvre d'office si une pièce est touchée (existant).

**C. Patient assuré sans convention saisie** : la Synthèse dit « Aucune grille : le patient règle tout » ; le bloc Assurance affiche le motif (« Convention non saisie pour … ») et la commande **« Saisir la grille »** (droit d'écrire). Même écriture qu'en B.

**C bis. Patient qui a déjà une grille propre, puis dont la convention (ou la compagnie) reçoit sa grille** (décision du 11/12/2026, §10 bis) : à la date d'effet de la grille de la convention, c'est elle qui s'applique ; la grille propre reste écrite et visible à « Assurés et cartes » avec la mention « remplacée par la convention depuis le <date> ». Les pièces émises avant gardent leurs parts.

**D. La grille de l'assuré change** (avenant, nouvelle attestation) : « Nouvelle version de la grille » demande la **date d'effet** ; seules les lignes modifiées reçoivent une version ; une date d'effet antérieure à une pièce émise sous la grille est refusée en la nommant (garde existante `assGardeGarantie`, étendue à la grille de l'assuré).

**E. Vérification par l'Assurance** : sur son poste, la notification « N grilles à vérifier » (nombre seul) ouvre « Assurés et cartes » filtré ; « Confirmer la grille » fait tomber la marque (qui, quand : sur la fiche et au journal) ; une correction est une nouvelle version, puis la régularisation des pièces touchées après confirmation explicite.

## 5. Exigences fonctionnelles

**EF-M8-GP-01 — Afficher la grille applicable dans le bloc Assurance.** `RecapAssuranceCaisse` ajoute, sous les informations de la carte, une section repliable « Grille applicable » : une ligne par série en vigueur à la date (la date de la pièce pour une pièce émise, le jour pour « Nouvelle facture ») — famille, libellé, taux, plafond et unité, date d'effet, et la mention « à vérifier par l'Assurance » le cas échéant ; un en-tête dit la provenance (« Grille de l'assuré », « Convention : <souscripteur> », « Grille de la compagnie : <compagnie> »). Exclusions et accords préalables de la convention sous la grille. Source : demande du 11/12. Règles : RG-09, T13. Acceptation : pour un patient de chaque provenance, la section liste exactement `garantiesDe(...)` (une ligne par série, la version de la date) et affiche la bonne provenance ; pour un patient non assuré, la section est absente.

**EF-M8-GP-02 — Résumer la grille dans la Synthèse.** Le bloc Synthèse de la fenêtre d'encaissement ajoute, sous les quatre indicateurs, une ligne « Grille : <provenance> (depuis le <date>) », ou « Aucune grille : <motif> » (le motif est celui que `repartir` met sur la ligne), au ton d'attention quand aucune grille ne s'applique alors que le patient est assuré. Acceptation : la ligne et le motif coïncident avec `repartir` pour les quatre cas (non assuré, carte non valide, sans grille, avec grille).

**EF-M8-GP-03 — Dire la règle appliquée par prestation.** Le tableau « Prestations à régler » ajoute la colonne « Règle appliquée » (le texte que `RegleAppliquee` produit déjà pour la cascade, ou le motif de la ligne). Pour une pièce émise, la règle est celle **figée sur la ligne** (`regle`), jamais recalculée. Acceptation : le texte affiché = le champ figé de la ligne.

**EF-M9-GP-04 — Une grille propre à l'assuré.** Une grille peut être portée par une **couverture** (rang 1) : ses lignes ont la forme d'une garantie (famille/catégorie, libellé, taux 0-100 décimal, plafond, unité du plafond, date d'effet, rang de version) et sont versionnées comme T13. Décision du 11/12/2026 (Q1) : la grille est rangée sur la **couverture** du patient, gérée à « Assurés et cartes » ; techniquement, une collection `garantiesAssure`, chaque ligne liée par `couvertureId` (et `patientId` pour la lecture). Acceptation : poser, versionner et lire une grille d'assuré suit les mêmes vecteurs que `ass_garanties` (refus nommés compris).

**EF-M9-GP-05 — La grille de l'assuré s'applique quand l'assurance n'a pas de grille saisie** (décision du 11/12/2026, validée, §10 bis). `garantiesDe()` cherche, à la date de la pièce : (1) la grille de la convention du souscripteur ; sinon (2) la grille de la compagnie ; sinon (3) la grille propre de l'assuré, portée par sa couverture. Quand la grille retenue est celle de l'assuré, **elle s'applique seule et entière** (aucune famille n'est empruntée ailleurs). La cascade des niveaux (prestation, famille, régime, service, défaut) s'applique **à l'intérieur** de la grille retenue. Le motif « Assuré non rattaché à un souscripteur » ne s'applique plus quand la couverture porte sa grille. Acceptation : vecteurs `prise_en_charge` étendus (assuré avec grille propre et convention saisie : la convention ; grille propre et convention sans grille : la grille propre ; grille propre sans souscripteur ni grille de compagnie : la grille propre ; convention qui reçoit sa grille après la grille propre : la grille propre avant la date d'effet, la convention après).

**EF-M8-GP-06 — Saisir la grille en ajoutant la couverture.** La modale « Ajouter une couverture » (partagée avec « Assurés et cartes », une seule source) gagne une section facultative « Grille de prise en charge de l'assuré », une ligne par famille de `assCategoriesGarantie` (taux et plafond **vides** : aucun taux proposé, comme la saisie libre de la PR #1). Une famille sans taux n'est pas posée. Le contrôle de chaque ligne (`assPoserGarantie` en essai) se fait **avant** toute écriture : un refus nomme la ligne et n'écrit ni la couverture ni la grille. Acceptation : une modale enregistrée avec deux familles renseignées produit une couverture et deux lignes de grille version 1 ; une ligne refusée n'écrit rien.

**EF-M8-GP-07 — Saisir ou versionner la grille d'une couverture existante.** Dans le bloc Assurance, à côté de « Modifier la couverture » / « Changer d'assurance » : « Saisir la grille » quand la couverture n'en porte pas **et qu'aucune grille de convention ni de compagnie ne s'applique** (sinon la commande serait sans effet : la caisse lit la grille applicable et la provenance), « Nouvelle version de la grille » quand la couverture porte déjà la sienne (date d'effet obligatoire ; seules les lignes modifiées reçoivent une version). Ces commandes n'existent qu'avec le droit d'écrire de l'écran (absentes sinon) et ne touchent **jamais** la convention du souscripteur. Acceptation : sous un rôle sans droit d'écrire, les deux commandes sont absentes ; l'audit RBAC ne relève aucune promesse.

**EF-M8-GP-08 — Marque « à vérifier » et notification.** Toute grille d'assuré saisie ou versionnée depuis la caisse porte la marque « à vérifier par l'Assurance » (champ synchronisé), journalisée (RG-12 : qui, dossier, compagnie, lignes, avant/après) et notifiée **sans nom** aux rôles qui modifient « Assurés et cartes » (même mécanisme que `AlerteCartesAVerifier`, compteur commun ou séparé : Q4). « Confirmer la grille » fait tomber la marque. Acceptation : après saisie, le compteur augmente de un sur le poste de l'Assurance ; après confirmation, il revient.

**EF-M8-GP-09 — Pièces déjà émises.** Une grille saisie ou versionnée ne réécrit aucune pièce. Après la saisie, la caisse se voit proposer la liste « Factures émises à régulariser » (existant, `ouvrirRegularisation`, depuis la date d'effet) ; la régularisation reste un avoir puis une nouvelle facture, après confirmation explicite. Pour la pièce **en cours d'encaissement** : voir Q5. Acceptation : après saisie d'une grille datée du début de la couverture, la pièce ouverte garde ses parts et figure dans la liste avec son écart.

**EF-M8-GP-10 — Les mêmes blocs partout.** La section « Grille applicable » et la ligne de synthèse viennent du **même composant** dans les trois portes qui affichent `RecapAssuranceCaisse` : fenêtre d'encaissement (`paiements.dart`), « Nouvelle facture » (`facturation.dart`, parts recalculées au fil de la saisie), tiroir de la caisse (`caisse.dart`). Acceptation : un essai d'écran par porte.

## 6. Données

- **Nouvelle collection (proposée, Q1) `garantiesAssure`** — donnée opérationnelle rattachée au patient, pas de la configuration :
  `{id, couvertureId, patientId, assureur, categorie, libelle, taux, plafond, unitePlafond, dateEffet, version, source: 'caisse'|'assurance', aVerifier: bool, verifieePar?, verifieeLe?, saisiePar, saisieLe, statut}`.
  *Réalisation (11/12/2026)* : la marque « à vérifier » est portée par la COUVERTURE (`grilleAVerifier`, `grilleAVerifierPar`, `grilleAVerifierDepuis`, `grilleVerifieePar`, `grilleVerifieeLe`), pas par chaque ligne : une ligne de grille est immuable (famille B, ajout seul), la confirmation ne pourrait pas s'y écrire. `source` est un libellé (« Saisie à la caisse », « Saisie à l'écran « Assurés et cartes » »).
  Une ligne est **immuable** (une correction ajoute une version, T13) ; seule la marque de vérification se pose ensuite (voir §7). La clé de série devient `couvertureId | categorie | libelle normalisé`.
- `couverturesAssurance` : aucun champ nouveau obligatoire ; on peut y dénormaliser `grillePropre: true` pour les filtres de « Assurés et cartes » (à décider au plan).
- `garanties` (conventions, compagnies) : **inchangée**.
- Incrément du numéro de schéma (`schemaDonneesCourant`) : oui, une collection nouvelle. Jeu livré : aucune grille d'assuré semée (rien ne s'invente) ; le jeu de démonstration peut en porter une pour l'essai, marquée comme telle.
- `DICTIONNAIRE-DONNEES.md` et `packages/schema` à régénérer.

## 7. Hors ligne et synchronisation

Constat déterminant : `garanties` est de la **configuration** (`cfbEssentielles`, famille R : **la mère seule écrit**, un fileul reçoit, `packages/sync_dart/lib/src/mere.dart`). Une caisse est souvent un **fileul** : une grille écrite dans `garanties` depuis la caisse d'un fileul ne remonterait pas, ou exigerait le circuit des demandes (comme `propositionsTarif`) et ne s'appliquerait qu'après passage par la mère.

Conséquence de Q1 (rangée sur la couverture) : `garantiesAssure` est une **donnée d'activité**, famille **B (journal, ajout seul)** : chaque version est une ligne jamais réécrite, deux postes qui versionnent la même série ajoutent deux lignes (identités propres) ; la lecture garde la règle de T13 (à date égale, la dernière saisie, par rang puis horodatage de saisie). La **vérification** n'est pas une réécriture de la ligne : c'est une ligne de journal de vérification (`verificationsGrilleAssure`, famille B) ou un champ de la couverture (famille A, champ à champ) — à trancher au plan, l'écran ne voit pas la différence.

Ce que l'écran dit :
- Grille saisie sur un fileul hors ligne : appliquée **tout de suite sur ce poste** à « Nouvelle facture » ; badge « à vérifier par l'Assurance » ; elle atteint les autres postes à la synchronisation suivante.
- Deux versions concurrentes de la même série à la même date d'effet sur deux postes : la dernière saisie l'emporte (16/11/2026), l'autre reste écrite et visible à l'historique de la série ; aucune n'est perdue.
- Une pièce émise sur un poste avant d'avoir reçu la grille d'un autre poste garde ses parts : elle apparaît à « Factures émises à régulariser ».
- Les mobiles ne reçoivent jamais `garantiesAssure` (ajout à `collectionsAssuranceJamaisMobile`).

## 8. Impression et états

- Aucune pièce nouvelle. La facture et le reçu impriment déjà les parts ; la « Règle appliquée » figée par ligne peut y figurer (voir plan, étape facultative).
- La fiche « Assurés et cartes » imprimable (si elle existe à l'écran) porte la grille de l'assuré avec sa provenance et la mention « à vérifier » tant qu'elle n'est pas confirmée.

## 9. Ce qui n'est pas documenté

- Aucun document de la clinique ne fixe les taux d'une police individuelle : la grille se saisit vide, ligne à ligne ; aucun taux d'attente n'est proposé.
- La liste des familles est celle de `assCategoriesGarantie` (existante), sans ajout.

## 10. Questions ouvertes pour la Direction

| # | Question | Option recommandée |
|---|---|---|
| Q1 | ~~Où vit la grille propre à un patient ? (a) dans sa **couverture**, collection d'activité synchronisée dans les deux sens ; (b) dans `garanties` (configuration, la mère seule écrit) : une caisse sur un fileul déposerait une demande, appliquée après passage par la mère ; (c) créer un « souscripteur individuel » au nom du patient dans « Conventions ».~~ | ~~(a) : la grille suit la couverture, s'applique tout de suite au guichet, même hors ligne, et ne pollue pas la liste des conventions.~~ |
| Q2 | ~~Un assuré qui a à la fois une grille propre et un souscripteur avec convention : la grille propre **remplace** toute la convention, ou **complète** la convention famille par famille ?~~ | ~~Remplace (une grille, une seule source, comme « un souscripteur qui porte sa grille la porte seule ») ; la caisse voit la provenance.~~ |
| Q3 | ~~Une grille saisie par la caisse s'applique-t-elle **dès la saisie** (marquée « à vérifier »), ou **seulement après confirmation** par l'Assurance ?~~ | ~~Dès la saisie, marquée « à vérifier » : même règle que la couverture saisie à la caisse (10/12/2026), sinon le patient repart à 100 %.~~ |
| Q4 | ~~La notification : un compteur commun « cartes et grilles à vérifier », ou deux compteurs ?~~ | ~~Commun : un seul geste « vérifier l'assuré » pour l'Assurance.~~ |
| Q5 | ~~La pièce **en cours d'encaissement** (déjà émise, sans paiement, non normalisée MECeF) : la régulariser d'office (avoir puis nouvelle facture) dès la grille saisie, ou seulement la proposer dans la liste ?~~ | ~~La proposer en tête de la liste, régularisation sur confirmation : une pièce émise ne se réécrit pas, et l'avoir doit rester un geste vu.~~ |
| Q6 | ~~Le bouton « Ajouter une couverture » porte la grille **dans la même modale** (section facultative), ou ouvre la grille **après** l'enregistrement de la couverture ?~~ | ~~Même modale, section facultative repliée : un seul enregistrement, contrôlé en bloc.~~ |
| Q7 | ~~Faut-il aussi une grille propre pour la **complémentaire** (rang 2) ?~~ | ~~Non dans ce lot ; à rouvrir si une mutuelle le demande.~~ |
| Q8 | ~~La caisse peut-elle **confirmer** elle-même une grille qu'elle a saisie, ou la confirmation est-elle réservée à l'Assurance ?~~ | ~~Réservée aux rôles qui modifient « Assurés et cartes » via un geste réservé de la matrice (pas de nom de rôle dans le code) ; la caisse qui a saisi ne confirme pas sa propre saisie.~~ |
| Q9 | ~~Le report dans SIGH-CNT (`sighcnt/clone-depuis-cbg/`) suit-il le même lot, après validation sur Baguidi ?~~ | ~~Oui, même diff reporté après fusion sur `sighcbg` (« les corrections vont de paire »).~~ |

## 10 bis. Décisions de l'utilisateur du 11/12/2026

| # | Réponse écrite | Ce que le PRD en retient |
|---|---|---|
| Q1 | « Sur sa couverture, dans Assurés » | La grille propre est rangée sur la **couverture** du patient (rang 1) et se gère à l'écran « Assurés et cartes » ; la caisse y accède par les mêmes modales (une seule source). Collection d'activité synchronisée dans les deux sens (§7). |
| Q2 | « Oui, si une assurance de la grille n'a pas été saisie » ; puis, le 11/12/2026 : « que la grille du patient ne s'applique que s'il n'existe aucune autre grille : OUI » | **Validé par l'utilisateur le 11/12/2026** : la grille propre du patient remplace la grille de l'assurance **seulement quand l'assurance (convention du souscripteur, à défaut compagnie) n'a pas de grille saisie** à la date de la pièce. Dès qu'une grille de convention ou de compagnie est en vigueur, c'est elle qui s'applique, et la grille propre est ignorée (mais conservée et affichée « remplacée par la convention »). Quand elle s'applique, la grille propre s'applique **entière**, sans emprunter de famille à une autre grille. Lecture écartée par l'utilisateur : « famille par famille ». |
| Q3 | « Oui, automatiquement » | La grille saisie à la caisse s'applique **dès l'enregistrement**, sans attendre la vérification ; la mention « à vérifier par l'Assurance » reste affichée jusqu'à confirmation (EF-M8-GP-08). |
| Q4 à Q9 | « Lance le développement » (11/12/2026), sans objection aux recommandations | Retenues telles que recommandées : Q4 compteur commun « cartes et grilles à vérifier » ; Q5 la pièce en cours n'est pas régularisée d'office, elle est proposée dans « Factures émises à régulariser » ; Q6 la grille se saisit dans la même modale que la couverture (section facultative) ; Q7 aucune grille propre pour la complémentaire dans ce lot ; Q8 la confirmation est un geste réservé de la matrice, la caisse qui a saisi ne confirme pas sa propre saisie ; Q9 le même lot est reporté dans `sighcnt/clone-depuis-cbg/`. |
