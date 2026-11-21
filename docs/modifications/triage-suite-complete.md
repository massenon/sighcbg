# Triage de la suite complète (49 échecs poste, 1 domaine)

Base de comparaison : v34 d'origine (`sighcbg-base`). Tests relancés par groupes sur la branche `tr-triage`.

| Test (fichier) | Cause réelle | Correction ou statut | Preuve |
|---|---|---|---|
| 21 tests « vraie mère » / sync : `conflit_couverture_sync`, `circuit_achats_sync`, `demandes_import_sync`, `demandes_import_referentiels_sync`, `demandes_import_prestataires_sync`, `droits_decisions`, `facture_tiers_sync` (2), `fiches_aide_sync` (2), `fiche_aide_liasse_sync` (2), `garanties_sync`, `panne_connexion`, `planning_sync` (2), `pont_bout_en_bout`, `pta_sync`, `cfg_identite` | (c) Windows : la suppression du dossier temporaire échoue (`errno = 32`, SQLite ou processus de la mère tient encore son verrou) et fait échouer le test en `tearDown` | `test/aide_nettoyage.dart` : `supprimerTemp` (réessais sous Windows, strict ailleurs), appliqué à tous les `deleteSync` de `tearDown` | tous passent |
| `prix_achat_sync`, `validations_fileul_depot` (délai de 4 min) | (c) charge de la machine pendant la suite complète (ports et processus de la mère) | aucune ; passent isolés | passent |
| `garde_listes_prix`, `lecteurs_prix_produits`, `specimens_ignores`, `generer_jeu_baguidi` (octets) | (c) chemins en `\` et fins de ligne CRLF de la copie de travail | normalisation `\` vers `/` et `\r\n` vers `\n` dans les tests | passent |
| `cfg_identite` (nom du fichier déposé) | (c)/(b) `Platform.pathSeparator` : un chemin en `/` n'était pas découpé sous Windows | code : `cfa_identite.dart` découpe sur `/` et `\` | passe |
| `cle_clinique_poste` (format SGHK) | (c) le test posait la clé en clair, DPAPI Windows la refuse ; préexistant sur la v34 | le test écrit la sauvegarde SGHK directement sous Windows | passe |
| `coque_droits` (aChaud sans fiche) | (b) `aChaud` recréait la navigation à chaque appel (écrans ajoutés) | code : sans superposition, la matrice déjà adaptée est rendue telle quelle | passe |
| `fermetures_baguidi`, `m2_tarifs_consultation` (4), `cfg_organisation` | (b) vrai défaut du code : l'écran « Tarifs de consultation » avait pour rôles l'union de « Consultations » et « Tarifs et prix » au manifeste, ce qui ouvrait le module M2 entier à la DAF (elle voyait « Registre des visites ») ; de plus deux passages de `avecDroitsDerives` retiraient au second ce que le premier accordait (la DAF perdait l'écran) | code : rôles vides au manifeste, droits dérivés seulement de la matrice par `MatriceDroits.avecDroitDeriveDeModeles` (domaine) | passent |
| `m2_tarifs_consultation` (prix) | (b) jeu livré sans aucun prix | le test pose la grille de référence (`semerGrilleDeReference`) | passe |
| `fermetures_baguidi` / `cfg_organisation` | (b) écart voulu : écran « Tarifs de consultation » et lien Importation IMP | exclus des comparaisons, daté 21/11/2026 | passent |
| `m12_aib` | (b) écart voulu : l'administrateur détient `fiscal_confirmer` | attente changée, daté | passe |
| `fiches_aide_ecran` | (b) écart voulu : l'administrateur détient `fiches_aide_valider` | le test retire le geste par une fiche de rôle | passe |
| `import_classeur` (modèle patients) | (b) écart voulu : suppression de « (CDCT x.y) » | le texte de la maquette est nettoyé de « (CDCT …) » | passe |
| `parite_autonomes` (plan du site) | (b) écart voulu : deux écrans de plus au compte du plan du site | phrase de comptage déclarée en écart assumé | passe |
| `m8_caisse` (KPI par mode) | (b) test faux : ordre des types en service (Mobile Money avant les modes mtn et moov d'avant les types) | ordre de l'attente corrigé | passe |
| `tarifs_ecran` (modale du catalogue) | test faux : le libellé porte « * » (champ requis) | `textContaining` | passe |
| `cfb_regles` (domaine) | (b) écart voulu : `installationClinique` est essentielle (date d'installation) | liste nommée dans le test | passe |
| `entete_trois_zones` (2), `export_section7` (5), `export_tableau_poste` (2) | (a)/(c) PRÉEXISTANT sur la v34, même échec : « An animation is still running even after the widget tree was disposed » (message système de changement de polices sous Windows) | non corrigé ; la tentative de laisser passer le message dans `chargerPolices` bloque le test | identique en base |

Reste à l'issue : 9 échecs préexistants Windows (impression), aucun autre. `Failed to create server socket` observé une fois : conflit de port avec un autre processus de test en parallèle, relancé avec succès.
