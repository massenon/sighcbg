# Textes nettoyés (demande de la Direction, 23/11/2026)

Quatre familles de textes ne s'affichent plus. Les commentaires de code, les identifiants techniques (`'RG-01'` comme clé de données) et la documentation `docs/` ne changent pas. Les écrans d'importation (hub IMP) sont hors périmètre : un autre agent s'en charge.

## 1. Bandeau de « Numérotation des pièces »

Écran Paramètres fiscaux, carte « Numérotation des pièces » : le bandeau « Une SEULE fabrique numérote toutes les pièces du logiciel… » (avec ses deux paragraphes : formats proposés au 16/11/2026, modification versionnée) est supprimé en entier. Fichier : `apps/poste/lib/modules/cfg/cfb_numerotation.dart`. La note « Ce poste est rattaché… » (poste fileul) reste.

## 2. Échéances et obligations fiscales

Supprimés dans `apps/poste/lib/modules/cfg/cfb_fiscal.dart` :

- le bandeau « Impôt sur les sociétés. L'impôt de l'exercice se paie par anticipation… » (écran des échéances) ;
- la note grise « Précisions du comptable — réunion du 19/08/2026 : le calendrier de la CCIB… » (source de l'écran des échéances) ;
- par recherche de fragments : le bandeau « L'impôt se paie par anticipation… » de la carte « Impôt sur les sociétés : quatre acomptes et une liquidation », et la source « Précisions du comptable de la clinique (réunion du 19 août 2026)… » en pied d'écran.

## 3. « confirmé par la Direction le JJ/MM/AAAA »

La locution est retirée, le reste de la phrase est gardé (« Le 10 mars. » au lieu de « Le 10 mars — confirmé par la Direction le 25/08/2026. »). Lieux : `packages/domaine/lib/src/configuration/cfb_donnees.dart` (5 notes d'obligations), `cfb_fiscal_date.dart` (`cfbSourceObligations`, devenu « Précisions du comptable (réunion du 19/08/2026) »), données semées `echeancesFiscales.json` et `obligationsFiscales.json`, fixtures `jeu_reference` et `jeu_sobre` (`valorisationsSage.json`), vecteurs `cfb.json` et `reprise.json`.

## 4. Sigles « RG-01 » à « RG-14 »

Environ 400 littéraux de chaîne du poste et du domaine, plus les données semées (`jeu/factures.json`, `jeu/rbac.json`, `rbac.reference.json`) et les copies du mobile (texte et tests du mobile compris) (`apps/mobile/assets/droits/rbac.*.json`, copies de la graine du poste, comparées par `mob_droits_test`).

Règle de reformulation :
- sigle seul entre parenthèses : retiré (« Facturation intégrale au patient. ») ;
- sigle en tête de phrase suivi de « — » ou « : » : retiré, la phrase garde son sens (« Le stock ne devient jamais négatif. ») ;
- « Conformément à RG-14, … » devient « Conformément aux règles de la clinique, … » ou la phrase directe ;
- sigle seul comme détail d'étape (tableaux de bord) : une phrase en français courant (« Le stock ne devient jamais négatif. », « La sortie suppose un solde apuré. », « Une commande de stock se valide par la Direction. », « Le rangement suit le principe du premier périmé, premier sorti. », « Les primes se calculent depuis le planning validé. ») ;
- cartes « Règles de gestion » (cfg-regles) : la colonne « Code » affiche 01 à 14 (le `code` interne `RG-01` reste la clé de données) ; l'indicateur « RG-01 à RG-14 » devient « Mémo des règles » ;
- les refus nommés gardent leur `code`, leur `motif` et leur `geste` ; seul le sigle quitte le motif.

**Écrans d'importation (hub IMP), non touchés (point 5)** : `apps/poste/lib/modules/imp/`, `lib/import/`, `lib/kit/importer.dart`, `lib/sync/service_demandes_import.dart`, `packages/domaine/lib/src/import/`, les trois descriptions de `ecrans-descriptions.json` (`imp-soldes-ouverture`, `imp-transferts`, `imp-tarifs-produits`, fichier engendré) et le modèle `modele-grand-stock.xlsx` portent encore des sigles RG-xx. Le garde-fou les exclut par une liste nommée (`_importationsReservees`) à vider quand l'autre agent aura fini.

Hors périmètre, non modifié : mots-clés de recherche de `rubriques.json` (non affichés), documentation.

## Tests

- Nouveau : `apps/poste/test/rg_non_affiche_test.dart`. Il lit les littéraux de chaîne (sans les commentaires) de `apps/poste/lib` et `packages/domaine/lib`, les données semées, et échoue si un texte contient `RG-\d`, une locution « confirmé(e) par la Direction le JJ/… », ou l'un des bandeaux retirés. Seule exception : un littéral qui est tout entier un identifiant (`'RG-07'`), clé de données.
- Tests existants adaptés : les attentes qui citaient le sigle citent maintenant le texte français. Écart voulu daté du 23/11/2026 dans `assistant_decisions_reelles_test.dart` : le document de la Direction (`docs/prd/ASSISTANT-100-questions-par-role.md`) garde ses sigles, le jeu non ; la comparaison retire les sigles du côté du document.
- Parité : `test/parite/extracteur.dart` admet comme écart voulu daté du 23/11/2026 tout libellé de la maquette qui porte un sigle `rg-xx`, et le mot « préfixe » du bandeau retiré ; tout autre libellé manquant reste une faute (les fiches `docs/architecture/ecrans/*.json` ne changent pas).
- Vecteurs mis à jour (`tba_dash.json`, `tbb_dash.json`, `cfb.json`, `stock_mouvements.json`, `bloc.json`) pour les détails d'étapes reformulés.
- Suites : domaine 5225 verts ; mobile 108 verts (23 ignorés d'origine) ; poste, suite complète lancée : 30 échecs au premier passage, tous corrigés (attentes qui citaient les sigles, vecteurs, parité) sauf 10 qui échouent aussi sur la branche de base, hors sujet (`entete_trois_zones_test`, `export_tableau_poste_test`, `export_section7_test` : animation encore active à la fermeture ; `fermetures_baguidi_test` : droit de `m8-etat-caisse-modalite`, déjà corrigé en amont). Fichiers touchés relancés seuls : verts.
- Cliquets : `controle-identite.mjs` (0), `inventaire-en-dur.mjs --cliquet` (conforme), `roles_en_dur_global_test` (vert).
