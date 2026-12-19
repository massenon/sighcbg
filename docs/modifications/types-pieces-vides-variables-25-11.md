# Types de pièces certifiantes vidés, variables expliquées, grille DAF, fiches toutes validées (25/11/2026)

Source : `docs/prd/DECISIONS-2026-11-21.md`, « Décisions du 25/11/2026 (suite : grille DAF, fiches toutes validées, types de pièces certifiantes) ». Branche `tr-t73`.

## 1. Grille salariale : la DAF garde le droit d'importer

- Origine du geste `rh_importer_grille` : RH, DAF (`da`), administrateur ; réglable par la fiche de rôle. Le rôle n'est écrit que dans le référentiel des gestes (`gestes_reserves.dart`).
- Cliquet `roles_en_dur_global_test` : 322 sites (+1), motif daté. Tests : `droit_import_test`, `droits_rh_par_role_test` (la DAF importe la grille, la Direction non sans le geste).
- Le jeu livré (`rbac.json`) régénéré : la fiche RH portait déjà ce geste dans le générateur (écart du lot précédent, rattrapé par la régénération).

## 2. Fiches d'aide : les neuf validées, aucune proposée

- `fichesAideValideesParLaDirection` = Q4, Q29, Q58, Q64, Q68, Q80, Q84, **Q94**, Q99 : la Q94 est livrée validée (« Direction », 25/11/2026, `validateurId` mention, ligne « Validation » au journal).
- Le domaine professionnel « bloc » reste porté sur la fiche, comme information : colonne « Validation » = « Direction · Relue par le professionnel nommé : à confirmer » (`ficheAideRelectureProAConfirmer`). `ficheAideCitable` accepte la validation livrée de la Direction sur une fiche à domaine pro ; un nom de professionnel n'est jamais livré (il serait inventé).
- Poste déjà chargé : la Q94 « proposée » passe à « validée » (même migration non destructive que les huit). La mère accepte cette validation livrée : domaine (`estValidationLivreeDirection`) et miroir `packages/sync/banc/mere.js`.
- Écran : « Sur les 9 fiches attendues : 9 rédigées, 9 validées. » Manuels sources (administrateur B.9, utilisateur « fiches d'aide ») mis à jour.

## 3. Types de pièces certifiantes

### a. Export

- `docs/donnees-livrees/types-pieces-certifiantes.xlsx` (19 lignes, format d'import `imp-types-piece`) : les 15 types du jeu livré, plus les quatre que le poste amorçait au démarrage (TPC16 « Certificat d'aptitude », TPC17 à TPC19 repos, initial, guérison), avec trame, code de grille, « à valider ». Aucun texte versionné n'était livré (`modelesCertificat` vide) : la colonne « Texte en vigueur » est vide, une trame garde son gabarit.
- La liste d'avant vit désormais dans les OUTILS seulement (`apps/poste/tool/jeu_baguidi/types_piece_historiques.dart`) : export et pièces fictives du jeu de démonstration.
- Nouveau jeu d'import `types-piece` (`jeux_import_types_piece.dart`, écran `imp-types-piece` ajouté par le poste, droits dérivés de `cfg-types-piece`, bouton « Importer » de l'écran). Une seule définition des colonnes (`lignesImportTypePiece`) sert l'export et l'import. Le texte importé devient une version datée du jour (motif dit), contrôlée comme une version (variables du moteur) et réservée au geste `certificat_modeles_regler`.
- Aller-retour prouvé : `packages/domaine/test/import_types_piece_test.dart` (types fabriqués, textes riche et simple) et `apps/poste/test/classeurs_rechargement_test.dart` (le classeur livré relu du .xlsx, rechargé à l'identique, mêmes octets que l'outil).

### b. Vidage

- `typesPiece` ajouté à `cfbCollectionsLivreesVides` (build sans jeu) ; le générateur ne recopie plus `typesPiece` : `assets/donnees/jeu/typesPiece.json` = `[]` (jeu régénéré, déterministe ; seuls `typesPiece.json` et `rbac.json` changent).
- Plus aucune liste de types dans le code de l'application : `patTypesPiece`, `patTypePieceCertificatAptitude2`, `patTypesPieceCertificatsDirection`, `patTramesParDefaut`, `mdtTypePiece` retirés du domaine ; amorces au démarrage retirées (`amorcerTypesCertificatsDirection`, partie « type » de `amorcerDecisionsDirection`). `typesPiece(m)` = `patTypesPieceDe(collection active)`.
- La trame se lit du champ `trame` de la fiche (nouveau champ « Trame (gabarit de texte) » de la modale, colonne du classeur). Reprise non destructive d'un poste déjà chargé : la fiche `TPC01` sans champ `trame` reçoit `grossesse`, une fois, journalisée (`patTramesAReprendre`, `reprendreTramesTypesPiece`).
- Fiche d'aptitude de la médecine du travail : son type se lit de la collection (celui que tarife `MT-FAP`) ; sans lui, refus nommé `TYPE_FICHE_APTITUDE_ABSENT` avant toute écriture.
- Gardés : les gabarits de trame (`cfaTypesCertificat`), le jeu des variables, les gestes. Fixtures de test `jeu_reference` / `jeu_sobre` gardées (données de test) ; les tests fabriquent leurs types (`test/aide_types_piece.dart`).

### c. « Modifier » un type : le texte

- Vérifié sur tous les cas (texte riche, ancien texte simple, sans texte, trame à graine, trame versionnée) et sur la modale du prix : test paramétré `types_pieces_vides_variables_test.dart`. Correctif : le contrôle du texte (création et modification) emploie la trame SAISIE dans la modale (et non celle d'avant).

### d. Variables expliquées

- Sous l'éditeur, panneau « Variables à utiliser (N) », replié par défaut : nom exact (`{{cle}}`), ce qu'elle insère (`PatVariableCertificat.insere`, tiré de l'origine), exemple de rendu, bouton « Insérer » à la position du curseur. Même panneau à la modification. Une seule source : `patVariablesCertificat`.
- `VARIABLE_INCONNUE` nomme chaque variable inconnue et propose la plus proche (`patVariableLaPlusProche`, distance d'édition).

### e. Écran « Tarifs des certificats & attestations » (ruban Accueil)

- Les cartes = types COURANTS de la collection (écoutée) : un type ajouté, modifié, archivé ou restauré apparaît ou disparaît sans rouvrir. Aucun type : `VideSigh` dans la `CarteSigh`. La carte ouvre le registre « Certificats & attestations » et son formulaire, le type déjà choisi (`EcranPieces.delivrerDepuisType`).
- Registre « Certificats & attestations » sans type : note nommée, « Délivrer une pièce » et la commande du héros absentes.

## Limites

- Fixtures de test `jeu_reference` et `jeu_sobre` non vidées (elles portent encore des types : données de test, source de l'export historique).
- Les PDF des manuels ne sont pas régénérés (sources seulement). L'ancien registre de `cfg-certificats` (fiches `certificats` d'avant l'unification) garde ses huit gabarits de lecture (`cfaTypesCertificat`).
- Tests lancés fichier par fichier (une suite complète du poste tournait ailleurs) ; aucune suite complète.
