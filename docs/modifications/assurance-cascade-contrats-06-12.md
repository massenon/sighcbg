# Assurances : cascade des taux et contrats historisés (06/12/2026)

Modules M9 (Assurances) et M8 (Caisse). Source de toutes les exigences ci-dessous : **Direction, 06/12/2026**. Les décisions antérieures restent en vigueur (`docs/prd/DECISIONS-2026-11-21.md`) : aucune remise, AIB jamais pour un patient, la part assureur se règle par la facture périodique adressée à la compagnie.

**Attention, MECeF.** Ce chantier a été écrit sous la règle du 05/12/2026 (« MECeF normalise la part patient »). La Direction l'a REMPLACÉE le 06/12/2026, en cours de chantier : la FACTURE ENTIÈRE est normalisée au passage en caisse (section « Normalisation MECeF et modes de règlement » des décisions). Cette nouvelle règle N'EST PAS appliquée par ce chantier : voir la section 5.

## 1. Exigences

| N° | Exigence | Source |
|---|---|---|
| E1 | Le contrat du patient est HISTORISÉ : un changement de compagnie n'écrase rien. L'ancienne couverture est clôturée (date de fin, statut Clôturée / Expirée / Résiliée, motif du changement, auteur, date) ; une nouvelle est créée (date de début, numéro de police, matricule). Pièce jointe possible (carte, attestation de prise en charge). | Direction 06/12/2026 |
| E2 | Geste « Changer d'assurance » à l'accueil et à l'écran des assurés. | Direction 06/12/2026 |
| E3 | Chaque facture pointe vers la COUVERTURE en vigueur à la DATE DU SOIN, pas vers le profil du jour : une facture de mai reste à l'ancienne compagnie si le patient change en juillet. | Direction 06/12/2026 |
| E4 | Cascade des taux, ligne par ligne, du plus précis au plus général : (1) prestation précise, (2) famille de prestation, (3) régime d'hospitalisation (type de chambre, plafond par jour), (4) service exécutant, (5) taux par défaut du contrat. | Direction 06/12/2026 |
| E5 | Plafond par acte ou par nuit : l'excédent bascule en part patient. Part assurance = montant × taux, dans la limite du plafond ; part patient = montant − part assurance. | Direction 06/12/2026 |
| E6 | La ligne de facture est FIGÉE à l'encaissement : taux, règle appliquée (niveau de la cascade), part assurance, part patient, couverture. Une modification ultérieure du barème ne change jamais une pièce émise. | Direction 06/12/2026 |
| E7 | Écran de caisse : tableau récapitulatif par ligne (Prestation, Service, Montant brut, Règle appliquée, Taux, Part assurance, Part patient) et total. Le caissier n'encaisse que la part patient. | Direction 06/12/2026 |
| E8 | Numéro de bon / accord de prise en charge : exigé à la validation quand la convention l'exige (réglage par compagnie), porté sur la ligne et repris au relevé mensuel. | Direction 06/12/2026 |
| E9 | DOUBLE ASSURANCE (rang 1 principale, rang 2 complémentaire), factures CHAÎNÉES : la facture n°1 se calcule sur le montant brut (NFS 10 000, 70 % : 7 000 à l'assureur 1, ticket modérateur 3 000) ; si le patient a une couverture active de rang 2, une facture n°2 liée (`factureParenteId`) naît sur la BASE du ticket modérateur (80 % de 3 000 : 2 400 à la mutuelle, reste 600 au patient). Chaque facture porte son propre numéro de bon et ne montre que ses montants. Le caissier n'encaisse que sur la facture finale ; encaisser le ticket modérateur sur la n°1 est refusé tant qu'une facture de rang 2 est active. L'avoir de la n°1 bloque ou annule la n°2. Chaque facture part au bordereau de sa compagnie. MECeF : la part patient finale. | Direction 06/12/2026 (ajout) |
| E10 | Section « Couverture assurance (M9) » du dossier patient : le taux ne se saisit plus sur le patient (il vient de la convention, par la cascade). L'assurance s'enregistre à la création comme la PREMIÈRE couverture de l'historique (rang 1, rang 2 facultatif), avec numéro de police, matricule, date de début et date d'expiration ; les changements passent ensuite par « Changer d'assurance ». | Direction 06/12/2026 (ajout) |
| E11 | Paiement en PLUSIEURS MODES pour une facture, à l'encaissement depuis « Nouvelle facture » : une modale où l'on saisit le montant par mode (espèces, TPE, Mobile Money ; pas de chèque pour un patient, décision du 05/12/2026), le reste à répartir se recalcule, validation quand la somme égale la part patient. Le bloc de saisie des versements existant est réutilisé. | Direction 06/12/2026 (ajout) |
| E12 | Supprimer l'encadré « Rappels » de l'écran de facturation. | Direction 06/12/2026 (ajout) |
| E13 | MECeF : la facture ENTIÈRE (montant brut total, hors part du personnel tant que ce point n'est pas tranché) est normalisée au passage en caisse ; le tiers-payant est un mode de financement, la part assureur devient la créance sur la compagnie. Remplace la décision du 05/12/2026. | Direction 06/12/2026 (nouvelle décision) |
| E14 | Modes de règlement au GUICHET d'un patient : espèces, Mobile Money, TPE/carte, crédit patient ; chèque et virement absents (commande absente, pas grisée) ; ils restent pour les assureurs et les tiers. | Direction 06/12/2026 (nouvelle décision) |
| E15 | Double assurance : la facture n°1 est normalisée sur le brut total ; la facture n°2 n'est PAS normalisée (sa base est déjà dans la n°1) et porte la référence et le code MECeF de la n°1. Proposition à valider. | Direction 06/12/2026 (nouvelle décision, à valider) |

## 2. Ce qui existait (mesuré avant d'écrire)

- **Couvertures datées** (`couverturesAssurance`) et `couvertureALaDate` : la couverture se lit déjà à la date (RG-09). `assChangerCouverture` clôt la couverture en cours la veille de la date d'effet et en ouvre une nouvelle, avec un motif obligatoire ; le geste s'appelait « Mettre à jour la couverture » et n'existait qu'à « Assurés & cartes ».
- **Garanties datées et versionnées** par souscripteur, catégorie et libellé (`ass_garanties.dart`) : une version ne se réécrit jamais, une date d'effet qu'une facture a dépassée est refusée.
- **Répartition** `repartir` (`packages/domaine/lib/src/caisse/prise_en_charge.dart`) : carte valide à la date, exclusions, accord préalable, puis UN seul niveau, la catégorie de garantie, avec un plafond appliqué à la ligne entière.
- **Émission** `emettreFacture` : la ligne gardait déjà son taux, sa part assureur, sa part patient et son motif ; la pièce est scindée en -A (couvert) et -B (non couvert) ; le règlement saisi ne porte que sur la part patient ; la base MECeF est la part réglée par le patient.
- **Manques constatés** :
  - le formulaire du dossier patient (M1) permettait de changer la compagnie, la police, le taux et l'expiration d'un patient déjà assuré, donc d'écraser la couverture sans trace ;
  - la couverture close ne portait ni statut, ni auteur, ni date du geste ; la nouvelle ne portait pas de matricule ;
  - la pièce prenait la compagnie sur le profil du jour (`patient.assureur`) et le relevé mensuel rangeait la facture sous le souscripteur du profil du jour ;
  - aucun niveau « prestation précise », « régime », « service » ni « défaut » ; un plafond « par jour » ne comptait pas les nuits ;
  - la ligne ne disait pas quelle règle l'avait couverte ; aucun numéro de bon.

## 3. Ce qui est fait

Une seule implémentation, dans `packages/domaine` ; le moteur existant est étendu, il n'y a pas de second moteur.

### Domaine

- `caisse/prise_en_charge.dart` : la **cascade** (`niveauxCascade`, `regleCascade`, `RegleAppliquee`). Une règle hors famille est une garantie comme les autres, dont la portée se lit dans le champ `categorie` : `@prestation`, `@regime`, `@service`, `@defaut` ; son `libelle` désigne la prestation, le type de chambre ou le service visé (`cibleId` pour un produit, reconnu à son identifiant). Elle profite donc sans rien ajouter des versions datées, de l'immutabilité et de la garde du magasin. `Repartition` rend en plus la règle de chaque ligne, la couverture (`couvertureId`) et la compagnie de la date du soin.
- **Plafond** : « par acte » et « par jour » se comptent par unité (plafond × quantité de la ligne : trois nuits, trois plafonds) ; les autres unités (par an, par personne) plafonnent la ligne, comme avant.
- `caisse/emission.dart` : la ligne émise fige `regle`, `regleNiveau`, `regleLibelle`, `plafond`, `unitePlafond`, `garantieId`, `couvertureId`, `bonPriseEnCharge`, en plus de `taux`, `partAssureur`, `partPatient`, `motifCouverture`. La pièce porte `couvertureId`, `souscripteurId`, `bonPriseEnCharge`, et sa compagnie est celle de la couverture à la date du soin. Refus nommé `BON_PRISE_EN_CHARGE_REQUIS` (motif, geste) quand la compagnie l'exige (`bonExige` sur sa fiche) et que la pièce porte une part assurance ; une pro-forma ne l'exige pas. `ligneSaisie` porte le service (`secteur`) et le régime (`regime`).
- `hospitalisation/hos_facture_sortie.dart` : la ligne de journée porte son régime (type de chambre).
- `assurances/ass_regles.dart` : `assChangerCouverture` écrit la clôture (`fin`, `statutCouverture`, `motifCloture`, `closPar`, `closLe`) et, sur la nouvelle couverture, `matricule`, `creePar`, `creeLe` ; `assStatutsCloture`, `assEtatCouverture` ; `assRefusEcrasementCouverture` (refus nommé `COUVERTURE_ECRASEE`) ; le relevé mensuel lit le souscripteur figé sur la pièce et rend les numéros de bon par patient (`AssLignePatient.bons`).
- `assurances/ass_garanties.dart` : `assPoserGarantie` accepte les quatre portées de la cascade (refus `REGLE_SANS_CIBLE`).
- Vecteurs `test/vecteurs/cascade_prise_en_charge.json` (18 cas) et `test/cascade_prise_en_charge_test.dart`.

### Poste

- `m8/facturation.dart` : tableau « Prise en charge par ligne » (les sept colonnes demandées et le total), dessiné pour un patient assuré ; champ « N° de bon / accord de prise en charge » dès qu'une part assurance existe, avec la mention de l'exigence ; le refus du moteur est affiché avec son code et son geste ; la journée d'hospitalisation porte son régime.
- `m9/assures.dart` : le geste s'appelle « Changer d'assurance » ; il demande le statut de la couverture qui s'achève, le matricule et, s'il en existe, une pièce numérisée du dossier à joindre ; l'historique dit l'état, le motif, l'auteur et la pièce jointe.
- `m1/fiche.dart` : bouton « Changer d'assurance » et historique des couvertures dans l'onglet « Assurance » de la fiche du patient (accueil).
- `m1/patients.dart` : la modification d'un dossier déjà assuré ne peut plus changer sa couverture (refus nommé, renvoi vers le geste).
- `m9/conventions.dart` : commande « Règle de la cascade » (souscripteur, niveau, cible choisie au catalogue, taux, plafond, date d'effet, motif). Aucun taux ni plafond n'est proposé.
- `m9/compagnies.dart` : case « La convention exige un numéro de bon ».

### Ajouts du 06/12/2026 (E9 à E12)

- **Double assurance** (domaine) : une couverture porte un `rang` (2 = complémentaire ; sans rang = principale). `couvertureALaDate`, `carteValide`, `souscripteurDe` et `repartir` se lisent par rang. `emettreFacture` émet, en plus de la facture de rang 1, la facture complémentaire : base = ticket modérateur des lignes que la principale couvre, même cascade sur la grille du souscripteur de rang 2, son propre bon (`bonComplementaire`, exigé selon la convention de SA compagnie), `rangAssurance: 2`, `factureParenteNumero`, sa compagnie, sa couverture, son souscripteur. La facture de rang 1 garde le ticket modérateur en mémoire (`ticketModerateur`, `partComplementaire`) mais sa part patient devient nulle : rien ne s'y encaisse, rien n'y est normalisé. Le règlement et la base MECeF portent sur la facture de rang 2. Refus nommés : `TICKET_MODERATEUR_REPORTE` (encaissement sur la n°1), `FACTURE_COMPLEMENTAIRE_BLOQUEE` (encaissement d'une n°2 bloquée), `FACTURE_COMPLEMENTAIRE_REGLEE` (avoir de la n°1 alors que la n°2 a déjà reçu un règlement). Une principale et une complémentaire ouvertes ensemble ne sont plus un conflit de couverture. Vecteurs `test/vecteurs/double_assurance.json` (l'exemple chiffré de la Direction en premier) et `test/double_assurance_test.dart`.
- **Double assurance** (poste) : `m8/facturation.dart` annonce la chaîne, propose le bon de la complémentaire, montre « Ticket modérateur », « Part assurance complémentaire » et le reste à la charge du patient, lie les deux pièces par leurs identifiants (`factureParenteId`, `factureComplementaireId`) ; `donnees/parcours_caisse.dart` refuse l'encaissement sur la n°1 ; `m8/avoirs.dart` refuse ou bloque (`bloquee`, motif, auteur, date : rien n'est supprimé) ; `m9/assures.dart` : « Changer d'assurance » vise la principale ou la complémentaire, l'historique dit le rang. Les deux factures entrent dans la facture compagnie existante par leur champ `assureur`, sans autre changement.
- **Dossier patient** (`m1/patients.dart`) : le champ « Taux de prise en charge (%) » n'est plus saisi : il reste affiché, verrouillé (lecture seule), avec le taux par défaut de la convention quand elle en porte un, sinon « selon la convention », et l'aide « Le taux s'applique ligne par ligne selon la convention (cascade). » (à la création, où aucun souscripteur n'est encore connu, il dit toujours « selon la convention ») ; la création demande le matricule et le début de la couverture, et une section « Assurance complémentaire (rang 2, facultative) » ; les couvertures saisies s'écrivent à l'historique (`assCouverturesOuverture`), avec refus nommé `COMPLEMENTAIRE_SANS_PRINCIPALE`. Un dossier non assuré qui reçoit sa première assurance l'écrit aussi à l'historique.
- **Paiement en plusieurs modes** (`m8/facturation.dart`) : commande « Régler en plusieurs modes », modale bâtie sur `SaisieVersements` (le bloc de la caisse, auquel s'ajoute l'option `guichetPatient` : ni chèque ni virement, E14) ; la validation exige que la somme égale la part du patient (refus `VERSEMENTS_INCOMPLETS`) ; la pièce est émise puis chaque versement est écrit par le moteur d'encaissement de la caisse (`encaisserFacture`).
- **Encadré « Rappels »** : retiré de l'écran de facturation.

### Ce qui change pour une clinique déjà en service

- Rien tant qu'aucune règle de cascade n'est saisie : les vecteurs d'avant passent tous à l'identique.
- Une garantie plafonnée « par jour » ou « par acte » sur une ligne de quantité supérieure à 1 couvre désormais jusqu'à plafond × quantité (auparavant un seul plafond pour toute la ligne).
- La couverture d'un patient assuré ne se modifie plus par le formulaire du dossier.

## 4. Questions ouvertes

| N° | Question | Qui tranche |
|---|---|---|
| Q1 | Ordre des niveaux 2 et 3 : pour une journée d'hospitalisation, une garantie de la famille « Hospitalisation » passe AVANT la règle du régime (ordre demandé). Le barème de référence porte une telle garantie : pour ce souscripteur, la règle par type de chambre ne s'appliquerait jamais. Faut-il faire passer le régime avant la famille pour les lignes d'hospitalisation ? | Direction |
| Q2 | Le « taux par défaut du contrat » est une règle saisie dans la convention du souscripteur. Le taux porté par la carte de l'assuré (`tauxPriseEnCharge`) reste informatif, comme avant. Doit-il servir de taux par défaut ? | Direction |
| Q3 | Les plafonds « par an » et « par personne » ne sont pas cumulés d'une facture à l'autre : ils plafonnent chaque ligne. Faut-il suivre la consommation annuelle par assuré ? | Direction, avec le Responsable Assurance |
| Q4 | La date du soin est la date de la facture (la caisse facture le jour même). Pour une facture de sortie d'hospitalisation à cheval sur un changement de couverture, quelle couverture retenir : celle de l'entrée, celle de la sortie, ou un partage ? | Direction |
| Q5 | La pièce jointe est une pièce déjà numérisée au dossier du patient, rattachée à la couverture ; il n'y a pas de dépôt de fichier propre à la couverture. Est-ce suffisant ? | Responsable Assurance |
| Q6 | Le numéro de bon est saisi une fois par facture et recopié sur chaque ligne couverte. Faut-il un bon par ligne ? Son format doit-il être contrôlé ? | Responsable Assurance |
| Q8 | Double assurance : une ligne que la principale ne couvre PAS DU TOUT reste entièrement au patient ; la complémentaire ne prend que sur le ticket modérateur des lignes couvertes. Doit-elle aussi couvrir les lignes refusées par la principale ? | Direction |
| Q9 | Double assurance : les prestations de la facture n°1 (analyses, imagerie) sont libérées dès son émission, puisque sa part patient est nulle, donc avant le règlement du reste sur la n°2. Faut-il les retenir jusqu'au paiement de la n°2 ? | Direction |
| Q10 | Double assurance : les états qui additionnent le montant des factures comptent le ticket modérateur deux fois (dans la n°1 et comme montant de la n°2). Les écritures comptables, elles, sont justes (produit = règlement + part assureur de chaque pièce). Quels états doivent ignorer le montant de la facture complémentaire ? | Direction, avec le comptable |
| Q11 | Avoir de la n°1 : la n°2 est BLOQUÉE (non supprimée) si elle n'a rien reçu, et l'avoir est refusé si elle a déjà été réglée. Faut-il plutôt émettre d'office l'avoir de la n°2 ? | Direction |
| Q12 | Une pro-forma ne se chaîne pas (une seule pièce, sans facture complémentaire). Est-ce voulu ? | Responsable Assurance |
| Q13 | Les écrans d'assurance affichent encore le taux porté par la fiche du patient (« Taux »), qui n'est plus saisi : faut-il retirer ces colonnes ou y lire le taux par défaut de la convention ? | Direction |
| Q7 | Le renouvellement d'une carte (même compagnie, nouvelle date d'expiration) passe désormais par « Changer d'assurance », avec un motif. Est-ce le geste voulu ? | Direction |

## 5. Non fait

**Mise à jour du 06/12/2026 (deuxième vague, `assurance-suivi-bons-relances-06-12.md`)** : l'écran du relevé mensuel affiche les numéros de bon et le rang de chaque facture ; la consommation annuelle par assuré se lit à « Assurés & cartes » (Q3 : lecture seule, le plafond annuel ne se cumule toujours pas dans le moteur de la caisse) ; la fiche du bon existe (Q6).

- L'écran du relevé mensuel (`m9/releve.dart`) n'affiche pas encore le numéro de bon : le domaine le rend (`AssLignePatient.bons`), l'écran est tenu par un autre chantier.
- Les pièces imprimées (facture, ticket) ne portent ni la règle appliquée ni le numéro de bon.
- L'application mobile et l'import de fichiers ne connaissent ni les règles de cascade ni le statut de clôture.
- Les manuels PDF et leurs captures nomment encore « Mettre à jour la couverture ».
- Le simulateur de répartition de « Conventions & garanties » ne propose pas de saisir un régime ou un service.
- Double assurance : la facture complémentaire n'est pas imprimée d'office avec sa parente (elle se réimprime à « Factures ») ; le règlement différé et la facture à un tiers n'ont pas été éprouvés sur une chaîne ; l'application mobile ne connaît pas le rang ; la complémentaire ne se saisit pas par import.
- **E13 NON FAIT (MECeF sur la facture entière).** Mesure : la base normalisée est définie en un seul endroit, `mecefMontants` (`packages/domaine/lib/src/mecef/montants.dart` : base = net − part assureur − part personnel), et elle est lue par l'émission, l'encaissement ligne à ligne (`caisse/encaissement.dart`), la contre-passation (`caisse/versements.dart`), la préparation de la normalisation (`mecef/normalisation.dart`, qui refuse `VENTE_NON_ENCAISSEE` une pièce sans règlement et exige que les paiements égalent la base), le ticket, les factures à un tiers et les états fiscaux. Passer à la facture entière demande : de redéfinir cette base ; de déclencher la normalisation d'une pièce dont la part patient est nulle ; de dire à l'appareil comment la part assureur est « payée » (crédit) ; de trancher ce que devient la normalisation facultative de la facture périodique de la compagnie (elle normaliserait une seconde fois le même chiffre d'affaires) ; de reprendre les vecteurs `mecef.json`, `mecef_montants.json`, `emission.json`, `encaissement.json`, `ticket.json` (engendrés par la maquette, absente de ce dépôt) et les jeux de référence. C'est un chantier fiscal à part entière, non entamé ici pour ne pas laisser le moteur fiscal à moitié changé. Les pièces émises par ce chantier portent donc encore la base « part réglée par le patient ».
- **E15 NON FAIT**, car il dépend de E13 : aujourd'hui la facture n°1 d'une chaîne (part patient nulle, aucun règlement) n'est pas normalisée et la n°2 l'est sur le reste payé par le patient.
- E14 n'est appliqué qu'à la nouvelle modale « Régler en plusieurs modes » ; les portes « Caisse » et « Paiements » et la liste « Mode de règlement » de « Nouvelle facture » gardent la liste des types des paramètres.
- Paiement en plusieurs modes : la pièce est émise sans règlement puis encaissée ; si un versement est refusé par le moteur, la facture reste émise et le reste s'encaisse à « Caisse » (l'écran le dit).
- Aucune règle de cascade ni exigence de bon n'est semée dans le jeu de démonstration : la clinique les saisit.
