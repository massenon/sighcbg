# Inventaire des références « CDCT » (21/11/2026)

Décision de la Direction : plus aucune référence au cahier des charges technique (CDCT) dans un texte visible (écrans, notifications, données livrées).
Recherche insensible à la casse (`CDCT`, `CDC T`, « cahier des charges technique ») dans `apps/poste/lib`, `apps/mobile/lib`, `packages/*/lib`, `apps/web/{app,resources,public}`, `apps/poste/assets`, les jeux livrés (`apps/poste/test/fixtures/jeu_*`), `packages/*/data`. Le relais (`apps/web`), les assets mobiles et `packages/*/data` ne contenaient aucune occurrence.

## (a) Texte affiché ou donnée affichée : SUPPRIMÉ

| Fichier:ligne | Avant | Après |
|---|---|---|
| apps/poste/lib/modules/auth/acc_ecrans.dart:313 (connexion) | …aucun compte partagé (CDCT §12.2). | …aucun compte partagé. |
| acc_ecrans.dart:391 (toast) | …effectuée par l’Administrateur (CDCT §12.2). | …par l’Administrateur. |
| acc_ecrans.dart:517 | Politique de mot de passe de la clinique (CDCT §12.2). | …de la clinique. |
| acc_ecrans.dart:591 | …Administrateur et Direction (CDCT §12.2). | …Administrateur et Direction. |
| acc_ecrans.dart:825 (403) | …matrice RBAC (CDCT §12.1) et toute tentative… | …matrice RBAC et toute tentative… |
| packages/domaine/lib/src/acces/acc_verrou.dart:92 (écran verrouillé) | …accueil et caisse (CDCT §12.2). | …accueil et caisse. |
| apps/poste/lib/modules/cfg/cfb_fiscal.dart:726 | (semés aux valeurs du CDCT §10.10) | (semés aux valeurs de départ de la clinique) |
| apps/poste/lib/modules/dash/tbb_patient.dart:27 | …aucun accès direct au système (CDCT §5) : cet écran… | …au système : cet écran… |
| apps/poste/lib/modules/m1/documents.dart:389 | …dossiers patients papier (CDCT §24). | …papier. |
| documents.dart:452 | Reprise des dossiers patients — CDCT §24 | Reprise des dossiers patients |
| apps/poste/assets/donnees/ecrans-descriptions.json:458 | …papier (CDCT §24). | …papier. |
| apps/poste/lib/modules/m14/sessions.dart:114 | Le délai ordinaire (CDCT 12.2) ne change pas. | Le délai ordinaire ne change pas. |
| apps/poste/lib/modules/m14/securite_utilisateurs.dart:271 (colonne Source) | CDCT §12.2 nomme l’Administrateur… | La politique de sécurité nomme l’Administrateur… |
| apps/poste/lib/modules/m2/ag_registres.dart:27 | …médicaments (CDCT §10.5). | …médicaments. |
| apps/poste/lib/modules/m5/cat_reactifs.dart:36 | …consommables de laboratoire (CDCT §10.1). | …laboratoire. |
| packages/domaine/lib/src/import/jeux_import.dart:462 (source) | …se reprend (CDCT 4.3). | …se reprend. |
| packages/domaine/lib/src/parametres/definitions.dart:213,225,237 (source des taux CNSS/VPS) | CDCT §10.10 (D.PARAM_PAIE de la maquette) : 3,6 %… | Valeur de départ de la clinique : 3,6 %… (idem 16,4 % et 4 %) |
| definitions.dart:363 (aide) | (CDCT 12.2, politique de sécurité) | (politique de sécurité) |
| definitions.dart:846 (aide) | se verrouille (CDCT 12.2). | se verrouille. |
| packages/domaine/lib/src/securite/sec_sessions.dart:205 | CDCT §12.2 (verrouillage après échecs successifs) ; … | Verrouillage après échecs successifs ; … |
| sec_sessions.dart:209 | CDCT §12.2 (déconnexion automatique…) | Déconnexion automatique sur poste partagé : 15 minutes |
| apps/poste/test/fixtures/jeu_reference/actes.json et jeu_sobre/actes.json (3 chambres, champ `source`, affiché « Origine du prix ») | CDCT — types de chambre et tarifs journaliers | Types de chambre et tarifs journaliers |

## (b) Laissé volontairement

Commentaires de code (aucune chaîne) : apps/mobile/lib/core/theme.dart:30 ; apps/poste/lib/core/theme.dart:106 ; donnees/verrou_secours_poste.dart:28 ; kit/graphiques.dart:8 ; modules/auth/acc_registre_sessions.dart:29 ; auth/acc_session.dart:9 (cite aussi « vague 22 ») ; cfg/cfb_fiscal.dart:295 ; dash/tbb_patient.dart:12 ; m1/documents.dart:379 ; m2/ag_registres.dart:14 ; m8/facturation.dart:507 ; rap/rap_bibliotheque.dart:10 ; domaine : acces/acc_connexion.dart:138, acc_identifiants.dart:60 et 136, acc_verrou.dart:1, caisse/emission.dart:179 et 363, comptabilite/cpa_plan.dart:5, cpa_referentiels.dart:159-160, configuration/cfb_regles.dart:231, confirmations_fiscales.dart:60, design/jetons.dart:142, paie/pai_baremes.dart:40, pai_moteur.dart:28, rapports/rap_regles.dart:469, securite/sec_exploitation.dart:28, verrou_secours.dart:7 et 27, tableaux_de_bord/tbb_regles.dart:583 ; tools/baguidi/inventaire-en-dur.mjs:724 (expression de détection) ; `.claude/skills/{adr,prd}/SKILL.md` ; la totalité de `docs/` (ADR, ARCHITECTURE-CIBLE, ECARTS-MAQUETTE, etc.) ; noms de tests.

Code de provenance interne `'CDCT'` (comptes du plan comptable : `cpa_plan.dart:100-118`, `cpa_referentiels.dart:164`, `cpa_plan_comptable.dart:145` valeur de filtre, `m12_comptabilite_test.dart:166`, `fixtures/jeu_*/comptes.json`, `vecteurs/comptabilite.json`). C'est une valeur stockée en base, JAMAIS affichée : l'écran la traduit en « Complément ». La renommer exigerait une migration des comptes existants ; le garde-fou l'autorise nommément (chaîne entière `CDCT`).

Données de maquette conservées : `docs/architecture/ecrans/cfg-comptabilite.json` (texte de la maquette « Assiettes arrêtées par le CDCT §10.10 », absent du poste) et `vecteurs/{cfb,paie,pilotage}.json` (champ `source: "CDCT §10.10"` et libellés issus de la maquette, non produits par le code du poste ; `cfb.json` lignes 5942 et 5995 reprennent le texte de la maquette). À revoir si ces vecteurs sont un jour comparés au code.

## Autres références internes visibles signalées, NON modifiées (non collées à un CDCT)

- definitions.dart:846 : « Valeur du cahier des charges. » (texte d'aide affiché).
- sec_sessions.dart:205 et 207 : « (A5) » (sigle de décision interne) dans la colonne de source ; mentions « la maquette » dans les textes voisins.
- À rechercher ensuite (hors périmètre) : « maquette », « PRD », « vague NN », « Bug N des Instructions » dans les chaînes affichées.

## Tests de parité et vecteurs mis à jour (écart voulu par la Direction)

`docs/architecture/ecrans/` : auth-2fa, auth-lock, auth-reset, error-403, index, m1-numerisation, m14-sessions (parenthèse CDCT retirée). `packages/domaine/test/vecteurs/` : acces.json, import.json, sessions_securite.json, cfg.json.

## Garde-fou

`packages/domaine/test/cdct_non_affiche_test.dart`, 3 tests. (1) Le détecteur échoue sur des exemples fautifs et ignore commentaires et le code `'CDCT'`. (2) Aucune chaîne de code hors commentaires dans `apps/poste/lib`, `packages/domaine/lib`, `packages/sync_dart/lib`, `apps/mobile/lib`, vues du relais. (3) Aucune donnée livrée (assets, jeux de test, `packages/*/data`). Preuve qu'il échoue : une première exécution, qui lisait par erreur l'arbre d'origine non corrigé, a listé les occurrences ci-dessus.

## Tests lancés

Domaine : cdct_non_affiche, acces, cfb_regles, import, paie, parametres_service, pilotage, sessions_securite, securite, seuils_clinique, roles_en_dur_global : 492 réussis. Poste : acces, m14_sessions, m14_securite_utilisateurs, parite_ecrans, cfg_parite, cfb_parite, m12_comptabilite, m1, m14_utilisateurs : tous réussis (sous Windows, le chargeur de polices `test/aide_polices.dart` échoue sur le chemin `/C:/...` ; corrigé localement avec `Uri.parse(...).toFilePath()` pour lancer les tests, correction NON commitée).
