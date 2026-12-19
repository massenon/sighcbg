# Stock initial par un fileul (AB, R 1) et validation à distance par la Direction (AD) — 23/11/2026

Décisions de la Direction (reprises du projet d'origine, confirmées le 23/11/2026 au soir) : `docs/prd/DECISIONS-2026-11-21.md`.

## 1. Stock initial créé et importé depuis un fileul (AB, R 1)

**Avant** : le stock détail initial et le bon de transfert étaient `reserveMere` (décision Q25 du 16/11/2026) : un fileul recevait `RESERVE_A_LA_MERE`. **Maintenant** : le gestionnaire de stock (le rôle qui a l'écriture sur `imp-stock-detail` et `imp-transferts` ; aucune ligne de matrice changée) les importe depuis son poste, un fileul rattaché compris. Rien n'est « en attente » : le journal les porte à la mère et aux autres fileuls automatiquement. Le Grand Stock passait déjà par une demande vérifiée (lot IMP-E) et garde son circuit, y compris R 2 (sortie sur lot refusé : article chez le fileul seul « Refusée par la mère », restitution partielle) et R 9 (annulation tant que la mère n'a pas statué, `MOUVEMENT_POSTERIEUR` ensuite) ; rien n'y est modifié.

| Pièce | Fichier |
|---|---|
| `reserveMere` retiré de `stock-detail` et `transferts` ; nouveau drapeau `lotParIdentite` | `packages/domaine/lib/src/import/jeux_import_stock.dart`, `moteur_import.dart` |
| Écriture sous l'**identité de contenu** du lot (W 1) : série `IMP` + 20 caractères du SHA-256 du jeu et de ses lignes normalisées, mêmes identifiants de fiche chez tous les postes | `appliquerStockInitial` (`apps/poste/lib/import/execution_import.dart`), `preparerLotImport` (domaine) |
| `LOT_DEJA_IMPORTE` : un fichier de même contenu déjà tenu est ignoré et nommé, même quand aucune ligne n'« existe » | `moteur_import.dart` |
| **Cause de compteur** : chaque variation de stock d'un stock initial porte la série du lot ; le pont ne la publie ni ne l'additionne qu'**une fois**, quel que soit l'ordre d'arrivée | `causesDeCompteur` (domaine), `pont_activite.dart` (`_pousserCompteurs`, `_tirerCompteurs`), `configuration_sync.dart` (le marqueur local survit à la fiche de la mère) |

Refus conservés : `STOCK_DETAIL_DEJA_ALIMENTE` / `STOCK_DETAIL_NON_NUL` (un fichier dont une cellule change est un autre lot, refusé pour un article déjà alimenté), `RG03_STOCK_INSUFFISANT` (transfert, RG-03), `DROIT_IMPORT_REFUSE`.

Preuves : `apps/poste/test/stock_initial_fileul_sync_test.dart` (vraie mère Dart, deux fileuls) : stock détail fait par F1, présent chez la mère et F2 sans demande, rejeu des ponts sans effet ; **même fichier importé par deux fileuls avant de se parler : 30 partout, jamais 60** ; bon de transfert (6 au magasin, 4 à la pharmacie partout, jamais deux fois) ; refus RG-03. Tests domaine mis à jour (`demande_import_test`, `demandes_import_ecran_test`).

**Limites dites** : (1) la fiche du **bon** (`transferts`) reste au poste émetteur, comme pour tout transfert : seuls les mouvements et les stocks voyagent (la faire voyager demande un chantier propre : collection du pont, famille de la mère, exclusion mobile car elle porte le coût moyen). (2) Le stock initial écrit par un fileul n'a pas de verdict de la mère (pas de demande) : l'annulation d'un tel lot reste refusée (`STOCK_POSE`, `TRANSFERT_EMIS`, comme avant) ; la correction passe par un mouvement ou un inventaire. (3) Banc `packages/sync` non étendu : le champ `cause` d'une variation est ajouté côté Dart, sans effet sur le protocole (champ libre).

## 2. Validation à distance par la Direction (AD)

Le mécanisme existant des demandes de prix déposées par un fileul (`propositionsTarif`, appliquées par la mère sous le rôle de l'auteur) est réutilisé ; deux genres de demande s'y ajoutent.

| Geste au poste rattaché | Ce qui part | Ce que fait la mère |
|---|---|---|
| « Oui » (y compris « Oui à tout », y compris la Direction) | genre `avisOui` | refait les contrôles sous le rôle de l'auteur, enregistre l'avis et le journalise, **ne décide rien** : la version reste « proposée », la DAF ou la Direction décide sur la mère |
| « Non » motivé | genre `decision` (inchangé) | décision appliquée sous le rôle de l'auteur |
| « Valider à distance (signé) » (nouveau geste réservé `valider_a_distance`, d'origine la Direction ; commande absente sans le droit) | genre `decisionSignee` : auteur, rôle, date et heure, motif obligatoire, empreinte SHA-256 | contrôle l'empreinte (`EMPREINTE_INVALIDE`) et le **droit réservé dans SA matrice** (`VALIDATION_A_DISTANCE_RESERVEE`) ; refus nommé et **rien d'écrit** sinon ; applique sous le rôle de l'auteur, journalise « décision signée à distance » |

Domaine pur : `packages/domaine/lib/src/validation/decision_signee.dart`. Poste : `TarifsPoste.decider`, `validerADistance`, `appliquerDemandes` ; bouton dans `cft_tarifs.dart`. L'empreinte est un sceau d'intégrité, pas une signature à clé (même statut que la signature des corrections OCR) ; l'identité de l'auteur vient du compte signataire déjà vérifié par la mère.

Preuves : `apps/poste/test/validation_distance_signee_test.dart` (proposition, non, signature appliquée sous le rôle direction, refus sans droit au poste et à la mère, signature altérée, motif obligatoire). Cliquet des rôles en dur : +1 site toléré (origine du geste).

**Limites dites** : le périmètre est celui des **prix** (« Tarifs et prix », « Oui à tout ») ; les autres validations de fileul (référentiels, circuits d'achat, planning) gardent leur dépôt existant, sans changement de sémantique du « Oui ». L'extension de la décision signée à ces circuits est à décider. Le geste n'a pas été essayé à l'écran avec un vrai poste rattaché.
