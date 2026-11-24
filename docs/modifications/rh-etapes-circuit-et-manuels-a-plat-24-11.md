# Rôle RH : étapes du circuit ; manuels PDF à plat, pages de garde en 12 pt (24/11/2026)

Branche `tr-t49`. Source : `docs/prd/DECISIONS-2026-11-21.md`, section « Demandes du 24/11/2026 (circuit RH, limites du relais, manuels PDF) » (lignes « Rôle RH » et « Manuels »).

## 1. Rôle RH : les deux étapes du circuit

Décision : donner AUSSI au RH `rh_etape_surveillant` et `rh_etape_daf`, donc tous les gestes `rh_*`.

- Origines (`packages/domaine/lib/src/droits/gestes_reserves.dart`) : `rh_etape_surveillant` = surveillant, **rh**, administrateur ; `rh_etape_daf` = DAF, **rh**, administrateur. `rolesEtapeRh` (affichage) en découle (dérivé du référentiel).
- Fiche `RBAC05` (`apps/poste/tool/jeu_baguidi/socle.dart`, `_rouvrirLeRh`) : plus d'exclusion, tous les gestes `rh_*` sont accordés. Jeu régénéré (`flutter test tool/generer_jeu_baguidi.dart`), copie mobile `apps/mobile/assets/droits/rbac.livre.json` recopiée (seule `rbac.json` change dans le jeu). Les fixtures `jeu_reference` et `jeu_sobre` (jeu de la clinique d'origine) ne portent pas la fiche RBAC05 : non touchées.
- **À savoir** : cela réunit chez le RH des étapes de validation tenues d'ordinaire par d'autres rôles (surveillant, DAF). La séparation des tâches n'est plus assurée par défaut ; elle se rétablit, si la clinique la veut, en décochant ces deux gestes dans la fiche de rôle (« Rôles et permissions »). Valeur par défaut réglable, pas une règle du code.
- Tests : `droits_rh_par_role_test` (RH détient les deux étapes ; surveillant et DAF les gardent ; la Direction ne les a pas d'origine), `role_rh_rouvert_test` (liste des gestes complétée, y compris la copie mobile identique), `roles_en_dur_conversions_test` (origines et `rolesEtapeRh`), `roles_en_dur_global_test` (`gestes_reserves.dart` : 316 à 318 sites, motif daté « +2 le 24/11/2026 »), `gestes_reserves_test` (ordre du code inchangé : aucun geste ajouté).

## 2. Pages de garde : 12 pt au moins

Feuille `docs/manuels/src/commun/manuel.css` (rubrique couverture) : plus aucune taille sous 12 pt (corps des blocs 12 pt, étiquettes 12 pt, nom 13,5 pt, ligne de version 14 pt, ligne « Rôle / Édition / Document interne » 12 pt, ville 13 pt, sous-titre 16 pt, nom de la clinique 20 pt, devise 22 pt, titre 32 pt). Le pied de page « SIGH-CBG — … Page X / Y », imprimé aussi sur la couverture, passe de 10,5 pt à 12 pt (`generer.mjs`, modèle du pied). Vérifié par capture et par extraction des tailles de police de la page 1 des manuels administrateur, utilisateur, RH et du guide (couverture neutre) et d'un manuel de profil avec la couverture d'exemple (blocs éditeur et maîtrise d'œuvre pleins) : aucune taille sous 12 pt, pas de débordement ni de chevauchement.

**Défaut trouvé et corrigé en chemin** : les manuels administrateur et utilisateur étaient rendus à 2/3 de leur taille (Chromium « ajustait à la page » parce qu'un tableau du manuel administrateur, à mots insécables, et les images du catalogue de l'utilisateur dépassaient la largeur de la page) : leurs pages de garde sortaient à 8 pt et tout leur texte aussi. La feuille commune borne désormais cellules (`overflow-wrap`), blocs de code et images ; le manuel administrateur reçoit `@page couverture { margin: 0 }` (sa règle `@page` annulait la page de garde pleine page) ; `generer.mjs` nomme à la console tout élément plus large que la page (« ATTENTION largeur »). Conséquence : ces deux manuels sont à leur vraie taille et comptent plus de pages (administrateur 473 à 681, utilisateur 577 à 639).

## 3. PDF à plat

Les 14 PDF sont dans `docs/manuels/` (couverture NEUTRE, aucune donnée personnelle ; pages : administrateur 681, utilisateur 639, Comptable 55, Gestionnaire de stock 36, RH 62, Direction 55, Accueil 36, Caisse-Pharmacie 58, Laboratoire 27, Médecin 42, Sage-femme 34, Infirmier 36, Administration 40, guide général 34) :
`Manuel-administrateur-SIGH-CBG.pdf`, `Manuel-utilisateur-SIGH-CBG.pdf`, `Manuel-<profil>-SIGH-CBG.pdf` (Accueil, Administration, Caisse-Pharmacie, Comptable, Direction, Gestionnaire-de-stock, Infirmier, Laboratoire, Medecin, RH, Sage-femme) et `Guide-general-simplifie-SIGH-CBG.pdf` (renommé : ancien `Manuel-general-simplifie-SIGH-CBG.pdf`).

- Une génération, deux emplacements : `generer-profils.mjs` écrit dans `docs/manuels/profils/` (les scripts, `pages.json` et `profils/LISEZ-MOI.md` s'y réfèrent) puis copie chaque PDF à plat (`--livraison` : `livraison/manuels/` et `livraison/manuels/profils/`).
- Contrôle automatique en fin de `generer-tous.mjs` : 14 PDF présents, nombre de pages, aucune page blanche, aucune capture ni image absente des sources (administrateur, utilisateur ; les profils le contrôlent à l'assemblage), **guide général de 100 pages au plus** (`maxPages` de `profils.json`, erreur sinon) ; code de sortie 1 au moindre manquement ; `--controle` ne fait que ce contrôle ; tableau écrit dans `docs/manuels/pages.json`.
- Index : `docs/manuels/LISEZ-MOI.md` (liste, pages, mode d'emploi de la couverture de livraison) et `docs/manuels/profils/LISEZ-MOI.md` (engendré).

## 4. Limites

- Les PDF versionnés sont à couverture neutre : pour les remettre avec l'éditeur et la maîtrise d'œuvre, régénérer en local sans `--neutre` avec `~/.sigh-cbg/couverture.json` (jamais vers un dossier versionné : utiliser `--livraison`).
- Suite complète du poste non lancée. `droits_rh_par_role_test` « chaque écran AJOUTÉ par le poste… » reste rouge : `admin · mere-demandes-acces ← mere-appareils` (écran du lot « demande d'accès », sans lien avec le RH).
- Prérequis des manuels : Playwright 1.50.x avec Chromium (`NODE_PATH` si non installé dans le dépôt) et `pdftotext`.
