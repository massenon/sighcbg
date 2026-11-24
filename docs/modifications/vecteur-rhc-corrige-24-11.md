# Vecteur `rhc.json` : l'effectif n'est plus écrit en dur (24/11/2026)

Demande de la Direction : « le vecteur `rhc.json` garde « sur 44 agents » : faut le faire et corriger ».

## L'écran

L'indicateur est « Agents ayant un dossier patient » de l'écran `m10-assurance-personnel` (`apps/poste/lib/modules/m10/rhc_assurance_personnel.dart`). Son indice vient de `'sur ${nombre(rhcPersonnel(c).length)} agents'` : le nombre de fiches du personnel non archivées du magasin. L'écran était donc déjà juste ; aucune correction de code pour cet indice. Ce qui était faux, c'était le vecteur, relevé sur la maquette qui écrivait 44 : il ne valait que pour un effectif de 44.

## Le vecteur

| Fichier | Ancienne valeur | Nouvelle valeur | Raison |
|---|---|---|---|
| `packages/domaine/test/vecteurs/rhc.json` (21 occurrences : 11 indices `kpis`, 10 textes de page relevés) | `sur 44 agents` | `sur {effectif} agents` | l'effectif ne se grave pas dans un vecteur ; le jeton `{effectif}` est remplacé à la comparaison |
| `apps/poste/test/m10_rhc_aide.dart` (`kpisIdentiquesRhc`) | comparait l'indice tel quel | remplace `{effectif}` par le nombre de fiches non archivées du jeu monté, relu dans le jeu (pas à l'écran), ou par le paramètre `effectif:` quand un test remplace le personnel | le test compare de nouveau l'indice, sans écart déclaré |

Aucun écart déclaré n'excluait cet indice des tests : rien à retirer. Sur le jeu de référence (44 fiches actives) l'écran affiche encore « sur 44 agents » : la valeur est la même, sa source est le calcul.

## Autres occurrences d'un effectif en dur (recherche dans tous les vecteurs, le domaine et le poste)

| Occurrence | Verdict |
|---|---|
| `import.json` et `jeux_import.dart` : source du jeu d'import du personnel, « ... (docs/) : 44 agents. » | CORRIGÉE : texte affiché à l'écran d'import, écrit en dur dans le code ; devient « Organigramme et liste du personnel de la clinique (docs/). » (code et vecteur) |
| `cfg.json` : cartouche « Effectif total / 44 agents » de l'organigramme imprimé | légitime : calculé par `cfaEffectifTotal` ; relevé du jeu |
| `pilotage.json` : « Effectif 44 agents » (tableau de bord) | légitime : `${nombre(personnel.length)} agents` (`pil_tableaux.dart`) |
| `paie.json` : « Agents redevables 44 », « ORTB Radio 44 agents », « sur 44 enregistrements » | légitimes : comptes calculés des états de paie et de la pagination |
| `rap.json` (« sur 443 unité(s) »), `tbb_dash.json` (« dépassé de 44 j ») | sans rapport avec l'effectif |
| `m11_calcul_test.dart` (libellé de cas « les 44 agents »), `m11_registres_test.dart` (« sur 44 enregistrements ») | commentaires et compte du jeu de test, pas un texte d'écran |

## Vérification

`dart test test/rhc_regles_test.dart test/demande_import_test.dart test/idempotence_import_test.dart` (domaine, TZ=UTC) ; `flutter test test/m10_rhc2_test.dart test/m10_rhc_test.dart test/imp_ecrans_test.dart test/dash_rh_test.dart test/m10_stats_test.dart test/parite_ecrans_test.dart` (poste) ; cliquets `inventaire-en-dur`, `controle-identite`, `messages_supprimes`, `rg_non_affiche`.
