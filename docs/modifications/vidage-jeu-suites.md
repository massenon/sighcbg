# Vidage du jeu de démonstration : suites (décisions de la Direction, 21/11/2026)

Branche `tr-reset2`. Suite de `docs/modifications/vidage-jeu-demonstration.md`. Quatre missions, chacune expliquée, corrigée, testée.

## 1. Fiches fictives des autres référentiels

**Constat dans le jeu livré** (`apps/poste/assets/donnees/jeu`) : le champ qui marque ces fiches est `fictif: true`, le même que pour les prestataires. Produits : 150 sur 150 ; fournisseurs : 5 sur 5 ; souscripteurs : 6 sur 6 ; ambulances : 8 sur 9.

**Correction (une ligne de donnée par collection).** `cfbFichesDuJeuConservees` (domaine, `cfb_donnees.dart`) devient `{prestataires, produits, fournisseurs, souscripteurs, ambulances: 'fictif'}`. Poste (`cfbArchiverJeuDemo`, `cfbViderActivite`) et mère (`Mere.reinitialiser`) lisent cette table : aucun écran n'en tient la liste, aucun code à changer. Archivage : les fiches fictives sont archivées (RG-14, restaurables depuis la Corbeille). Suppression physique : elles sont effacées, archivées ou non. Une fiche réelle (sans marquage, ou marquage faux, ou marquage non booléen) n'est jamais touchée.

**Intégrité.** Un produit fictif qui a des mouvements de stock : les mouvements, lots et lignes de commande sont de l'activité, que le vidage retire TOUJOURS en entier (actifs et archivés). La fiche produit fictive et ses mouvements partent donc ensemble : archivés ensemble à l'archivage (restaurables ensemble), effacés ensemble à la suppression physique. Il ne reste jamais de mouvement orphelin. Ce qui n'est pas géré : une fiche RÉELLE d'un référentiel qui citerait un fournisseur ou un produit fictif par son libellé (champ texte `fournisseur` d'un produit réel, par exemple) garde ce libellé ; ce n'est pas une clé étrangère contrôlée.

**À savoir.** La neuvième ambulance du jeu (« Structure partenaire, numéro à renseigner », `aCompleter: true`) n'est PAS marquée fictive : c'est une fiche à compléter, elle reste. L'écran du répertoire des ambulances ne ressème le répertoire que si la collection est entièrement vide : ce n'est pas le cas.

## 2. Suppression physique lancée depuis un fileul : refusée, elle se lance depuis la mère

- **Refus nommé** : `suppression_depuis_la_mere` (`mrbRefusSuppressionDepuisFileul`, `mrb_regles.dart`), motif « La suppression physique se lance depuis le poste mère : ce poste est rattaché… », geste « À lancer depuis le poste mère : console de la mère, Réinitialisation de production, mode Supprimer physiquement… ». `MrbRefus` et `CfbRefusArchivage` portent désormais `geste` (et `code`).
- **Où il est tenu** : `mrbRefusReinit(fileulRattache:)` (première garde du mode « supprimer »), appelé par `cfbRefusSuppressionPhysique`, donc par `cfbSupprimerJeuPhysiquement` et par le formulaire (qui refuse avant même de s'ouvrir, par un toast qui nomme le code et dit où aller). « Rattaché » = `ServiceInstallation.de(magasin).rattache`. Un poste non rattaché et la mère lancent la commande. L'archivage (défaut, RG-14) reste permis partout.
- **Propagation mère vers fileuls.** Constat : la mère changeait déjà d'époque et le moteur du fileul se réinitialisait (journal, curseur), MAIS le magasin du poste (l'activité affichée) n'était pas purgé : le pont ne fait qu'ajouter et mettre à jour. Correction : la mère inscrit l'époque de la suppression (`epoch_suppression`) et la dit dans la réponse 409 `epoch_inconnue` ; le moteur fileul (`Fileul.surSuppressionPhysique`, `MoteurFileul`) avertit l'application, qui purge l'activité locale (`cfbPurgerSurSuppressionDeLaMere`, mêmes collections, mêmes fiches fictives, une ligne de trace au journal : origine `mere`, époque). Un changement d'époque dû à une restauration de la mère n'avertit pas : le fileul n'efface rien. Un fileul resté deux époques en arrière est averti quand même (l'époque de suppression est supérieure à la sienne). Les saisies non envoyées sont exportées par le moteur avant (comportement existant, fichier `.export-*.json`).
- La console de la mère dit désormais que les postes rattachés purgent leur activité locale.

## 3. Sauvegarde avant suppression : chiffrée

- Mécanisme réutilisé : `ServiceBasePortable` (export complet portable, `.sghx`, AES-256-GCM par la clé de la clinique, manifeste et empreinte, relu après écriture). Nouvelle méthode `exporterAvantSuppression()` : même format, même en-tête, dossier `sauvegardes-avant-suppression` du poste, ne demande pas le geste réservé `base_exporter` (la suppression a ses propres gardes), refus nommé `SAUVEGARDE_NON_VERIFIEE` si la relecture échoue ; la méthode d'export existante est refactorée (`_exporter`) sans changement de comportement.
- Chaîne `cfbSupprimerAvecSauvegardeChiffree` : gardes (avant toute écriture) puis sauvegarde chiffrée écrite et relue, puis suppression. Échec d'écriture, clé absente (`CLE_ABSENTE`), service absent (`SAUVEGARDE_INDISPONIBLE`) ou relecture en échec : rien n'est supprimé, le formulaire le dit.
- `cfbSupprimerJeuPhysiquement` exige désormais `sauvegarde` (chemin d'un `.sghx` existant dont le manifeste se lit) ; sinon refus nommé `sauvegarde_absente`. Le journal de trace porte le chemin et `sauvegardeChiffree: true`.
- L'ancien JSON en clair n'est plus écrit pour cette suppression. « Générer une sauvegarde » (onglet Données) reste un export JSON : hors du périmètre demandé.

## Fichier par fichier

- `packages/domaine/lib/src/configuration/cfb_donnees.dart` : table étendue ; `cfb_archivage.dart` : `CfbRefusArchivage(code, geste)` ; `mere/mrb_regles.dart` : `MrbRefus.geste`, `mrbRefusSuppressionDepuisFileul`, `fileulRattache`.
- `apps/poste/lib/modules/cfg/cfb_systeme.dart` : refus fileul, `cfbRefusSauvegarde`, `cfbSauvegardeChiffreeAvantSuppression`, `cfbSupprimerAvecSauvegardeChiffree`, `cfbPurgerSurSuppressionDeLaMere`, formulaire et textes.
- `apps/poste/lib/donnees/base_portable_poste.dart` : `exporterAvantSuppression`, `_exporter` ; `apps/poste/lib/main.dart` : branchement de l'avertissement du moteur ; `apps/poste/lib/sync/moteur_fileul.dart` ; `apps/poste/lib/modules/mere/mrb_reinit.dart` (texte).
- `packages/sync_dart/lib/src/mere.dart` (`epoch_suppression`), `fileul.dart` (`surSuppressionPhysique`, `traiterEpoque`).
- Banc : voir 4.

## 4. Banc de synchronisation

(a) **IMPORT-IMP1.** Cause en deux temps. 1) `spawn('dart')` sans shell échoue sous Windows (`dart` est un `dart.bat`) : `shell: win32` dans `packages/sync/banc/scenarios-import.js`. 2) Une fois lancé, `dart run tool/import_banc.dart` recompile à chaque appel (environ 5 s) et le scénario en fait des dizaines : il dépassait le garde-fou de 150 s. L'outil est maintenant compilé UNE fois (`dart compile exe`, environ 10 s, supprimé à la sortie), avec repli sur `dart run`. Le scénario passe en environ 19 s (37 vérifications).
(b) **SYNC-R5.** Cause : attente de convergence de 15 s puis 10 s (valeur par défaut) après réseau rétabli, trop courte quand la machine est chargée par une suite parallèle (le test attend que deux fileuls se rejoignent par plusieurs allers-retours). Correction : attentes conditionnelles (on sort dès que c'est vrai) avec des plafonds de 45 s (convergence) et 30 s (première réception), dans la limite des 150 s du scénario.
Banc complet : voir « Tests ».

## Tests

- Nouveaux : `apps/poste/test/vidage_suites_test.dart` (10 tests : quatre référentiels, jeu livré, fiche réelle conservée, produit fictif et mouvements ; écrans produits, fournisseurs, répertoire des ambulances ; refus fileul rattaché ; poste non rattaché ; fileul qui reçoit la purge ; sauvegarde chiffrée sans donnée en clair, relue, refusée avec une autre clé ; échec d'écriture, clé absente, service absent, sauvegarde absente ou en clair : rien supprimé) ; `packages/sync_dart/test/suppression_physique_fileul_test.dart` (VRAIE mère et VRAIS fileuls : annonce une fois, restauration sans purge, fileul en retard) ; `packages/domaine/test/cfb_vidage_donnees_test.dart` (+2).
- Adaptés : `vidage_jeu_complet_test.dart`, `archivage_jeu_test.dart`, `cfg_systeme_test.dart` (suppression avec sauvegarde chiffrée réelle).
- Garde-fous : identité 0 ; cliquet « valeurs en dur » conforme ; `roles_en_dur_global_test` vert.

## Limites

- Non vérifié à l'écran ni sur une vraie mère avec relais. La purge d'un fileul est testée sur le magasin et sur le moteur séparément ; le branchement `main.dart` (moteur vers magasin) n'a pas de test d'application complète.
- Une saisie faite sur le fileul entre l'annonce de l'époque et la purge peut être purgée avec le reste (le moteur a exporté la file avant ; le magasin n'est pas exporté).
- La sauvegarde chiffrée est celle du poste qui lance la suppression : sur la mère, le poste mère exporte son magasin local et son journal ; la sauvegarde de la base de la mère (`Mere.reinitialiser`) est faite en plus par le service, comme avant.
- Le banc Node (`packages/sync/banc/mere.js`) ne connaît pas `epoch_suppression` (il simule la mère de référence) : le comportement est prouvé par le test Dart ci-dessus.
