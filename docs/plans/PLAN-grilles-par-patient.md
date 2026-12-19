# PLAN — La grille de prise en charge à la caisse, et la grille propre à un assuré

Source : `docs/prd/PRD-M8-M9-grilles-par-patient.md` (brouillon du 11/12/2026). Q1, Q2 et Q3 sont tranchées (11/12/2026, §10 bis du PRD) ; ce plan suit les options recommandées de Q4 à Q9, les étapes qui en dépendent sont signalées.
Base : `version-locale` après fusion de la PR #1 (fenêtre d'encaissement en quatre blocs, saisie libre de la grille d'une convention). Estimation : 4 à 5 jours. Branche : `claude/grilles-par-patient-<horodatage>` vers `version-locale`, puis report dans `sighcnt/clone-depuis-cbg/`.

**État (11/12/2026)** : étapes 1 à 7 faites dans SIGH-CBG, report dans SIGH-CNT (étape 8) fait dans `clone-depuis-cbg/`. Écarts au plan et limites : E5600 à E5607 de `docs/architecture/ECARTS-MAQUETTE.md` (saisie par une modale propre ouverte depuis le bloc, pas une section de « Ajouter une couverture » ; pas de scénario de banc à deux fileuls ; manuels non régénérés).

## Résultat attendu
- La fenêtre d'encaissement, « Nouvelle facture » et le tiroir de caisse montrent la grille qui s'applique au patient (provenance, familles, taux, plafonds, date d'effet) et, en synthèse, une ligne qui dit s'il y en a une.
- La caisse saisit une grille propre à un assuré en ajoutant sa couverture ou sur une couverture existante ; la prise en charge la lit en premier ; elle est marquée « à vérifier par l'Assurance ».
- Prouvé par des vecteurs du domaine (lecture, priorité, versions, refus nommés), des essais d'écran par porte, l'audit RBAC et le banc de synchronisation (deux postes, hub coupé).

## Étapes

### Étape 1 — Lire et dire la grille applicable (domaine, aucune écriture)
- Fichiers : `packages/domaine/lib/src/caisse/prise_en_charge.dart` (nouvelle fonction pure `grilleApplicable(patient, couvertures, souscripteurs, garanties, {garantiesAssure, date})` qui rend `{provenance: assure|convention|compagnie|aucune, libelleProvenance, lignes (une par série, version de la date), motif?}`), export dans `sigh_domaine.dart`.
- Ce qu'on fait : factoriser ce que `repartir` décide déjà (non assuré, carte non valide, tiers payant arrêté, sans souscripteur, sans grille) pour que la Synthèse dise le **même motif** que les lignes ; `repartir` appelle `grilleApplicable` au lieu de recalculer.
- Pièges : ne pas changer un seul taux calculé aujourd'hui (caractérisation d'abord : relancer `prise_en_charge.json` avant/après) ; la lecture prend la version **à la date de la pièce**, jamais la plus récente.
- Vérification : `cd packages/domaine && dart test test/prise_en_charge_test.dart test/ass_garanties_test.dart` → verts, vecteurs inchangés ; nouveaux vecteurs `grille_applicable.json` (les quatre motifs + trois provenances).
- Peut être livrée seule : oui.

### Étape 2 — Afficher la grille dans le bloc Assurance et la Synthèse (poste, lecture seule)
- Fichiers : `apps/poste/lib/modules/m8/recap_assurance.dart` (section repliable « Grille applicable », clé `caisse:grille-applicable`, écoute `garanties` et la future `garantiesAssure`) ; nouveau widget partagé `LigneSyntheseGrille` (même fichier) posé sous les indicateurs de `ouvrirEncaissementFacture` (`m8/paiements.dart`) ; colonne « Règle appliquée » du tableau des prestations (lit le champ figé `regle` de la ligne, via `niveauCascadeParCode`).
- Les trois portes passent par le même composant : `paiements.dart`, `facturation.dart` (« Nouvelle facture », date du jour), `caisse.dart` (tiroir).
- Pièges : sur une pièce émise, ne rien recalculer (la règle est celle figée) ; aucun libellé de provenance en dur côté écran (il vient du domaine) ; respecter le gabarit des blocs de la PR #1 (`titreSection`).
- Vérification : nouvel essai `apps/poste/test/caisse_grille_applicable_test.dart` (une provenance par cas, une porte par cas) ; `flutter analyze lib` sans erreur ; relancer `caisse_corrections_1112_test`, `m8_remises_recap_test`, `lot_1012b_caisse_pilotage_test`.
- Peut être livrée seule : **oui** — c'est déjà la moitié de la demande (afficher), sans toucher au schéma.

### Étape 3 — La grille de l'assuré au domaine
- Fichiers : `packages/domaine/lib/src/assurances/ass_garanties.dart` (clé de série étendue : `couvertureId|categorie|libelle` quand la ligne porte `couvertureId` ; `assPoserGarantie` et `assGardeGarantie` acceptent une portée « assuré » ; la garde « date d'effet dépassée par une pièce émise » se lit sur les factures **du patient** et non du souscripteur) ; `prise_en_charge.dart` (`garantiesDe` : grille de la convention du souscripteur, sinon de la compagnie, sinon (décision Q2 du 11/12/2026) la grille propre de la couverture de la date, appliquée entière ; le motif « Assuré non rattaché à un souscripteur » ne tombe plus quand la couverture porte sa grille).
- La grille propre remplacée par une convention reste lisible : `grilleApplicable` rend aussi la grille propre écartée et la date de son remplacement, pour l'affichage « remplacée par la convention ».
- Vérification : vecteurs `prise_en_charge.json` étendus (grille propre et convention saisie : la convention ; grille propre et convention sans grille : la grille propre ; grille propre sans souscripteur ni grille de compagnie ; convention qui reçoit sa grille après la grille propre, avant et après sa date d'effet ; version à date égale), `ass_garanties_test.dart` étendu (refus nommés).
- Peut être livrée seule : oui (le domaine sans écran).

### Étape 4 — La collection `garantiesAssure` au poste
- Fichiers : magasin (déclaration de la collection et de sa garde d'immutabilité, au modèle de `garanties`), `packages/schema` (table), `docs/architecture/DICTIONNAIRE-DONNEES.md`, numéro de schéma (`schemaDonneesCourant` : +1), `LIBELLES`/corbeille si la collection doit y figurer (archivage RG-14 d'une version non utilisée seulement).
- Pièges : une ligne est immuable (la garde est au **moteur du magasin**, pas à l'écran) ; aucune ligne semée dans le jeu livré (rien ne s'invente) ; le jeu de démonstration peut en porter une, marquée.
- Vérification : `flutter test tool/generer_jeu_baguidi.dart` (déterministe) puis essais de parité sur `jeu_reference` ; `node tools/baguidi/inventaire-en-dur.mjs --cliquet …` conforme.
- Peut être livrée seule : non (sans écran de saisie, la collection reste vide).

### Étape 5 — Saisir la grille depuis la caisse (dépend de Q6)
- Fichiers : `apps/poste/lib/modules/m9/assures_couverture.dart` (`ajouterCouverture` : section facultative repliée « Grille de prise en charge de l'assuré », champs par famille — **sortir** `_champsFamilles`/`_valeursFamilles` de `m9/conventions.dart` vers une fonction partagée plutôt que les recopier) ; nouvelles fonctions `saisirGrilleAssure(ctx, patient)` et `versionnerGrilleAssure(ctx, patient)` (date d'effet obligatoire, seules les lignes modifiées) ; `m8/recap_assurance.dart` : commandes « Saisir la grille » (seulement quand aucune grille de convention ni de compagnie ne s'applique) / « Nouvelle version de la grille » à côté de « Modifier la couverture », **absentes** sans `c.droit.editer` ; les mêmes commandes et la grille propre dans la fiche de « Assurés et cartes » (décision Q1).
- Toutes les lignes sont contrôlées en essai (`assPoserGarantie(..., essai: true)`) **avant** la première écriture ; dans « Ajouter une couverture », la couverture et la grille s'écrivent ensemble ou pas du tout.
- Après écriture : `notifierCouvertureDepuisCaisse` étendu (journal « Grille de l'assuré saisie depuis la caisse », lignes avant/après) puis `ouvrirRegularisation(..., depuis: dateEffet)` comme pour la couverture.
- Pièges : ne jamais écrire dans `garanties` depuis la caisse ; aucun taux proposé ; un refus nomme la ligne (`code`, `motif`, `geste`).
- Vérification : essai `apps/poste/test/caisse_grille_assure_saisie_test.dart` (ajout avec deux familles → deux lignes version 1 ; refus → rien d'écrit ; nouvelle version datée ; parts de « Nouvelle facture » recalculées aussitôt ; pièce émise inchangée et listée à régulariser) ; `m9_couverture_assures_test` relancé.
- Peut être livrée seule : oui, avec l'étape 4.

### Étape 6 — Vérification par l'Assurance (dépend de Q4, Q8)
- Fichiers : `m9/assures_regularisation.dart` (`marquerGrilleAVerifier`, `confirmerGrille`), `apps/poste/lib/sync/alerte_cartes_a_verifier.dart` (compteur commun cartes + grilles, nombre seul, « Voir » filtré), geste réservé de la matrice pour la confirmation (`packages/rbac/data/rbac.json` **régénéré**, jamais édité à la main), « Assurés et cartes » : badge « grille propre », filtre « grilles à vérifier », grille lisible dans la fiche.
- Pièges : la confirmation n'est pas une réécriture de la ligne (journal de vérification ou champ de la couverture, cf. §7 du PRD) ; aucun nom de patient dans la notification.
- Vérification : essai d'écran (compteur +1 après saisie, retour après confirmation) ; `cd packages/rbac && node --test` ; audit des droits sous caissier, responsable des assurances, rôle en lecture seule (commandes absentes, 0 promesse).
- Peut être livrée seule : non (suit l'étape 5).

### Étape 7 — Synchronisation et banc de l'invariant
- Fichiers : `packages/sync_dart/lib/src/mere.dart` (`'garantiesAssure': 'B'`, ajout à `collectionsAssuranceJamaisMobile`), `apps/poste/lib/sync/pont_activite.dart` (collection d'activité envoyée et reçue), `packages/sync` (scénario de banc).
- Banc : deux fileuls, hub coupé : chacun pose une version de la même série à la même date d'effet ; au retour du hub, les deux lignes existent partout, la lecture garde la dernière saisie, aucune n'est perdue ; une pièce émise sur le poste qui n'avait pas la grille reste inchangée et apparaît à régulariser ; un mobile ne reçoit rien.
- Vérification : `cd packages/sync_dart && dart test`, `npm run banc:dart`, `npm run banc:sync`.
- Peut être livrée seule : non (suit l'étape 4).

### Étape 8 — Documentation et report dans SIGH-CNT
- `docs/architecture/ECARTS-MAQUETTE.md` : nouvelles entrées à partir de E5600 (grille de l'assuré, provenance affichée, famille B) ; `docs/manuels/src/utilisateur` (caisse) et `admin` (Assurances), puis régénération des deux PDF ; barrer dans le PRD les questions tranchées (convention du dépôt).
- Report : même diff dans `sighcnt/clone-depuis-cbg/` (identité CNT gardée), PR séparée vers `version-locale` de `sighcnt`, mêmes essais relancés là-bas.
- Vérification : `node tools/baguidi/controle-identite.mjs` → 0 ; cliquet des valeurs en dur conforme.

## Schéma et données
Une collection nouvelle (`garantiesAssure`) → numéro de schéma +1, table dans `packages/schema`, dictionnaire régénéré. Aucune grille semée dans le jeu livré. Volume : quelques lignes par assuré à police individuelle, négligeable.

## Synchronisation
Famille B (ajout seul) pour `garantiesAssure` ; la marque de vérification en famille B (journal) ou A (champ de la couverture). Invariant vérifié au banc : aucune version perdue, une pièce émise jamais réécrite, jamais vers un mobile. `garanties` (configuration, famille R) reste intouchée.

## Hors périmètre de ce plan
- Grille propre de la complémentaire (rang 2) : Q7.
- Impression de la « Règle appliquée » sur la facture et le reçu : possible après l'étape 2, à décider.
- Régularisation d'office de la pièce en cours : Q5 (le plan suit la recommandation : proposée, jamais automatique).

## Risques
| Risque | Signal précoce | Parade |
|---|---|---|
| Un taux déjà facturé change en refactorisant `repartir` | Vecteur `prise_en_charge.json` qui bouge à l'étape 1 | Caractérisation avant/après, aucune modification de vecteur existant admise |
| La caisse écrit par erreur dans la convention de l'employeur | Une ligne de `garanties` créée depuis `m8/` | Essai qui compte `garanties` avant/après la saisie à la caisse |
| Une grille saisie à la caisse n'atteint pas les autres postes | Banc à deux postes | Famille B déclarée côté mère et côté pont, scénario dédié |
| Commande offerte sans droit | Audit des droits | Commandes posées derrière `c.droit.editer`, absentes sinon |

## Définition de « fini »
`dart test` (domaine, sync_dart), essais du poste touchés et lots m8/m9/caisse/factures verts, `flutter analyze lib` sans erreur, `node --test` (rbac), bancs `banc:dart` et `banc:sync` verts, contrôle d'identité à 0, cliquet conforme ; PRD (questions barrées), écarts, manuels mis à jour ; même travail reporté et vérifié dans `sighcnt/clone-depuis-cbg/`.
