# Tarifs, coordonnées de l'éditeur, pilotage, grille salariale, textes (25/11/2026, images 183 à 190)

Source : `docs/prd/DECISIONS-2026-11-21.md`, section « Demandes du 25/11/2026 (suite 2) ». Branche `tr-t68`.

## 1. Bandeau « type(s) de pièce sans tarif au catalogue » (image 183)

- Cause : `cfaNoteSansTarif` (domaine) ne regardait que le champ `tarifCode` des types de pièce, jamais le catalogue « Tarifs et prix ». Catalogue vide : tous les types sans code étaient listés.
- Correction : `cfaNoteSansTarif(types, codesCatalogue:)` (`packages/domaine/lib/src/configuration/cfa_regles.dart`) :
  - catalogue vide : aucun bandeau (rien à comparer) ;
  - catalogue rempli : seuls les types sans prestation rattachée, ou rattachés à un code absent du catalogue ;
  - état court : la phrase de fin « Une pièce non tarifée se délivre… » est retirée (ajoutée à `messages_supprimes_test`).
- Preuve que la liste est calculée : `cfa_regles_test` (libellé inventé à l'exécution retrouvé dans le bandeau), `cfg_tarifs_test` (catalogue vidé : aucun bandeau ; catalogue du jeu : compte et libellés lus du magasin).

## 2. Coordonnées de l'éditeur préremplies à la construction (image 184)

Le dépôt est public : il ne contient AUCUNE coordonnée. Le préremplissage se fait à la construction de l'installateur.

- `apps/poste/build_windows.bat` lit le fichier privé `%USERPROFILE%\.sigh-cbg\couverture.json` (ou `SIGH_COUVERTURE`), recopie ses clés `editeur`, `editeurAdditionnel` et `maitriseOeuvre` dans `apps/poste/installer/donnees-editeur.json` (ignoré par git, voir `.gitignore`), sans jamais afficher les valeurs.
  - Fichier privé absent : la construction continue et l'écrit (« installateur SANS graine, coordonnées de l'éditeur "A saisir" ») ;
  - JSON illisible : la construction s'arrête en le nommant ;
  - aucune des trois clés : la construction continue sans graine.
- `apps/poste/installer/sigh_poste.iss` pose `donnees-editeur.json` à côté de l'exécutable s'il existe (sinon message de compilation « ATTENTION »).
- Au premier démarrage de la MÈRE (après le semis des paramètres), `GraineEditeurPoste.appliquer` (`apps/poste/lib/core/graine_editeur_poste.dart`) fait de chaque valeur un RÉGLAGE DATÉ (`support.*`, auteur « Installation », motif « Graine de l'installation »), modifiable par le geste `reglage_editeur`. Une clé déjà réglée n'est jamais réécrite : la graine sert une fois, et une valeur effacée exprès reste effacée. Le journal nomme les clés, jamais les valeurs.
- Réglages : `support.editeurAuteur`, `support.editeurFonction`, `support.editeurEmails` (courriels joints par « ; »), `support.editeurTelephone` (téléphones joints par « / »), et quatre nouveaux, graines vides : `support.editeurAdditionnel`, `support.maitriseOeuvreNom`, `support.maitriseOeuvreDescription`, `support.maitriseOeuvreProjet`.
- Écrans : la ligne « Coordonnées de l'éditeur du logiciel » de l'assistant passe à « Saisies » dès que la graine a rempli le nom et un moyen de contact ; « Contactez l'éditeur » affiche l'éditeur, l'**éditeur associé** et la **maîtrise d'œuvre** (aucune ligne pour un champ vide) ; les sept réglages restent dans « Paramètres système › Paramètres ».
- Maîtrise d'ouvrage : précision de la Direction du 25/11/2026, il n'y a PAS de maîtrise d'ouvrage séparée. Le projet d'accompagnement fait partie de la maîtrise d'œuvre (champ `projet`). Aucune clé `maitriseOuvrage` n'est lue.
- Tests : graine FICTIVE (`graine_editeur_poste_test`, `acces_test` du domaine et du poste). Le relais web, le mobile et les manuels sont traités dans un lot séparé.

## 3. « Statistiques RH » au méga-menu « Pilotage & analyse » (image 185)

- `DonneesNavigation.adapterManifesteJson`, étape 9 : `pil-stats-rh` est aussi cité, en dernier, par la rangée principale du module PIL. Même écran, même droit (geste `rh_statistiques`). Idempotent.
- La rangée propre reste « Pilotage RH » : `Manifeste.rangeeDe` préfère la rangée qui porte le libellé de module de l'écran (fil d'Ariane et accès rapides inchangés).
- Tests : `pil_stats_rh_test`, `parite_ecrans_test`, `cfg_organisation_test`, `kpi_rangees_test`, plan du site (`acces_test`).

## 4. Grille salariale : colonne Actions

- Onglet « Feuille de calcul » (désormais un `TableauSigh` avec colonne ACTIONS) : **Modifier** sur chaque ligne (geste `rh_regler_grille`). La modale édite une NOUVELLE VERSION datée de la grille en vigueur où seule la ligne change (intitulé de la catégorie, coefficient de l'échelon, motif obligatoire) : `grilleAvecLigne` (domaine). Jamais une réécriture.
- Onglet « Versions datées » : colonne « Décision » (Proposée, Validée par…, Rejetée par…) et colonne ACTIONS :
  - **Modifier**, qui repart de la version (geste `rh_regler_grille`) ;
  - **Valider** et **Rejeter** (motif obligatoire) pour une version proposée, sous `rh_valider_remuneration`, ABSENTS pour l'auteur de la version.
- « Nouvelle version » reste en en-tête (héros). Toute version enregistrée naît proposée (`aValider`).
- Domaine (`grille_salariale.dart`) :
  - `controlerDecisionGrille` : refus `GESTE_RESERVE`, `VERSION_INTROUVABLE`, `VERSION_DEJA_DECIDEE`, `VALIDATEUR_EST_AUTEUR`, `MOTIF_REQUIS` ;
  - `champsDecisionGrilleDe` ;
  - une version REJETÉE reste lisible mais n'est jamais en vigueur (`grilleEnVigueur`, `grilleALaDate`).
- La garde du magasin (`gardeGrilleSalarialeRh`) laisse passer la seule décision d'une version proposée, par un autre que l'auteur.
- Poste rattaché : la décision se dépose à la mère (action `grille_decider`), qui relit le geste et refuse l'auteur.
- « Propositions à valider » porte aussi un tableau « Versions de la grille salariale à valider », avec les mêmes commandes. Les lignes de rémunération gardent Valider et Refuser.
- Tests : `rh_remuneration_ecran_test` (rôle RH, Direction, rôle sans droit), `rh_synchro_poste_test` (dépôt), `rh_lot3_reprise_test` (domaine).
- Manuel RH source : `docs/manuels/src/profils/rh/profil.html`, section « Éditer et valider la grille ». Les PDF ne sont pas régénérés.

## 5. Bandeau des effectifs supprimé (image 186)

- Supprimé de « Prescripteurs & exécutants de soins » (`m14/soignants.dart`). Le texte est ajouté à `messages_supprimes_test`. Les indicateurs restent calculés.

## 6. « DAF » et « DA » remplacés par « Direction » sur le circuit des besoins (images 187 et 188)

Le circuit des besoins (`m7-besoins`, `besoins_expression.dart`) :
- le bandeau du circuit (« La Direction arbitre… », « validation Direction ») et la note de l'agent ;
- l'onglet « Arbitrage & validation Direction » ;
- la note de la vue des achats ;
- le compteur « En attente d'arbitrage Direction » ;
- deux aides de champ.

L'étape du circuit (domaine `EtatBesoin('validation_da')`) s'affiche « Validation Direction ». L'identifiant technique ne change pas. Le vecteur de la maquette garde « Validation DA » : écart voulu, consigné dans `achats_test`. Le refus nommé de l'étape cite aussi « Validation Direction ».

Écrans qui affichent ENCORE « DAF » ou « DA » (non modifiés, la Direction tranchera) :

| Écran / fichier | Texte |
|---|---|
| `m7-commandes` (`besoins_commandes.dart`) | bouton « Valider (DA) » ; statut domaine « En attente de validation DA » (`commandes.dart`, lié au vecteur `achats-commandes`) |
| Tableau de bord du stock (`m6/stock_dashboard.dart`, `dash/tba_stock.dart`) | « validation DA requise » |
| Configuration fiscale (`cfg/cfb_configuration_fiscale.dart`, `cfb_fiscal_date.dart`) | mentions de la DAF (validation, confirmation) |
| Centre de notifications (`shell/centre_notifications.dart`) | « La validation est un geste de la DAF », « la DAF clôt l’une des deux », « la Direction ou la DAF » |
| Pilotage (`pil/pil_direction.dart`, `pil/pil_gestion.dart`) | raccourci « Validation DA », note « en l’absence de la DA » |
| Caisse (`m8/session_ecrans.dart`, domaine `session_caisse.dart`) | remise autorisée par la DAF |
| Bloc, postes (`dash/tbb_bloc.dart`, `dash/tbb_postes.dart`), catalogue du laboratoire (`m5/cat_catalogue.dart`), validations qualité (`m13/qual_validations.dart`) | mentions « DAF » |
| RH (`m10/rhb_circuit.dart`, `rha_missions.dart`, `rha_conges.dart`), sécurité (`m14/securite_utilisateurs.dart`), liasse (`m12/cpe_liasse_import.dart`), inventaire (`m6/mvt_inventaire_feuille.dart`), réception (`m7/pv_reception.dart`), réinitialisation de la mère (`mere/mrb_reinit.dart`) | une mention chacun |
| Domaine | libellés des gestes réservés (`gestes_reserves.dart`, 59 mentions « DAF » dans les descriptions d'origine), notes administratives, pièces patients, barème AIB, consultation |

Les pièces imprimées signées « La Directrice Administrative » ne sont pas concernées (ni « DAF » ni « DA »).

Suite (confirmation de la Direction du 25/11/2026) : ces textes sont traités dans `docs/modifications/direction-remplace-daf-da-relais-prerempli-25-11.md` (remplacés quand ils décrivent une validation ou un arbitrage ; gardés, avec leur motif, quand ils nomment le rôle).

## 7. Relevé et facture mensuelle de l'assureur (images 189 et 190)

- Titre : il est rendu par la page standard, comme sur tous les écrans (police de titre du kit). Aucun écart.
- État vide : le `VideSigh` était posé à nu sur le fond de la page. Il est maintenant DANS une `CarteSigh` (clé `releve:vide`), comme sur les autres écrans.
- Espacements : 16 entre les blocs, inchangés. Test : `m9_factures_test`.

## Ce qui n'est pas vérifié

- La construction réelle de l'installateur (Inno Setup, `flutter build windows`) n'a pas été lancée. Le fragment PowerShell de `build_windows.bat` a été exécuté seul : JSON sans BOM, structure lue sans afficher les valeurs.
- La suite complète du poste n'a pas été lancée. Les tests ont été lancés un fichier à la fois.
