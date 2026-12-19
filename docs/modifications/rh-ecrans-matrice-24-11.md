# Rôle RH : les écrans de son domaine dans la matrice des droits (24/11/2026)

Branche `tr-t56`. Source : `docs/prd/DECISIONS-2026-11-21.md`, section « Décisions du 24/11/2026 (écrans du rôle RH, installation en parallèle de la suite) », ligne « Rôle RH » (« donne la matrice des droits avec la fiche du personnel »).

## 1. Constat

La matrice engendrée `packages/rbac/data/rbac.json` (et ses copies `apps/poste/assets/donnees/rbac.json`, `apps/mobile/assets/droits/rbac.json`) portait le rôle `rh` ARCHIVÉ et SANS AUCUN ÉCRAN (`parRole.rh = {}`, tous les modules fermés). Le rôle ne vivait que par sa fiche de rôle `RBAC05` du jeu (superposition à chaud) : tout ce qui lit la matrice seule (manuels engendrés, panneau, mobile, un magasin sans la fiche) lui voyait zéro écran, pas même `m10-personnel`.

## 2. Ce qui change

- Nouvel outil `tools/baguidi/reporter-role-rouvert.mjs --role=rh [--verifier]` : la maquette qui engendrait la matrice n'est pas dans le dépôt ; l'outil REPORTE dans la matrice la fiche de base du rôle (`rolesBase` du jeu, elle-même CALCULÉE par le générateur du jeu à partir de la fiche `RBAC05` et de la matrice en force). Rien n'est saisi à la main : `archive` = celui de la fiche de base (false), `parRole.rh` = ses écrans qui sont des écrans du manifeste (hors pages d'accueil de module) ET que la superposition ouvre réellement (module ouvert, hors matrice, universel, ou ouvert écran par écran par la fiche : la fiche d'enquête publique, ajoutée par défaut à la fiche de base mais de module M13 fermé, n'y entre pas), `matriceModules.rh` = ses modules (M10, M11, RAP, DASH ouverts ; M1 et tout le reste fermés ; AUTH et SUP hors matrice inchangés). Les trois copies sont écrites à l'identique (JSON à un espace, CRLF). `--verifier` échoue si une copie diffère.
- La RÉFÉRENCE de la superposition (`rbac.reference.json`, poste et mobile : les fiches avec lesquelles la matrice a été extraite) reçoit la fiche `RBAC05` du jeu : la matrice portant ce que cette fiche ouvre, elle n'est plus une différence à superposer ; une fiche modifiée ensuite dans « Rôles et permissions » en redevient une. La parité « matrice recalculée = matrice extraite » (`droits_a_chaud_test`) tient.
- `rh` : **51 écrans** dans la matrice, actif (`archive: false`). Le pharmacien, lui, reste archivé à l'extraction (rouvert par sa fiche `RBAC03`).
- Les écrans AJOUTÉS par le poste n'entrent pas dans la matrice : affectations, propositions de rémunération à valider et grille salariale DÉRIVENT de `m10-personnel` ; les statistiques RH (`pil-stats-rh`) et l'import de la grille (`imp-grille-salariale`) suivent leur geste réservé (`rh_statistiques`, `rh_regler_grille`).
- La matrice EN FORCE du poste ne change pas (la fiche `RBAC05` donnait déjà ces droits) : jeu livré, `rbac.livre.json` (le RH ne va jamais au téléphone), fixtures `jeu_reference` / `jeu_sobre` non touchés.

## 3. Écrans donnés au rôle `rh`

| Domaine | Écrans | Droits |
|---|---|---|
| Ressources humaines (M10) | `m10-personnel`, `m10-employe-profil`, `m10-contrats`, `m10-fiches-poste`, `m10-dashboard`, `m10-planning`, `m10-propositions-planning`, `m10-presences`, `m10-conges`, `m10-missions`, `m10-evaluations`, `m10-sanctions`, `m10-primes`, `m10-participations`, `m10-evenements`, `m10-assurance-personnel`, `m10-prestataires`, `m10-securite-entretien`, `m10-badges`, `m10-badges-verification`, `m10-badges-modeles`, `m10-badges-impression`, `m10-stats-gardes`, `m10-stats-permanences`, `m10-stats-presence`, `m10-mes` | lire, écrire, archiver |
| Paie (M11) | `m11-calcul`, `m11-bulletins`, `m11-cotisations`, `m11-heures-sup`, `m11-avances`, `m11-prets-etudes`, `m11-ortb`, `m11-dashboard`, `m11-validation` | lire, écrire, archiver |
| Pilotage, accueil, rapports | `m10-cout-agent`, `dash-rh` (accueil), `rapports-bibliotheque` | lire, écrire, archiver |
| Communs à tout rôle actif | `index`, `auth-forgot`, `auth-reset`, `auth-2fa`, `auth-lock`, `error-404`, `error-403`, `plan-du-site`, `aide-apropos`, `parametres-hub`, `contact-editeur`, `sup-assistant`, `m7-besoins` (sans archivage) ; notifications et profil sont hors matrice, ouverts à toute session | comme les autres rôles |
| Ajoutés par le poste (dérivés) | `m10-affectations`, `m10-remunerations-a-valider`, `m10-grille-salariale` (de `m10-personnel`) ; `pil-stats-rh`, `imp-grille-salariale` (par geste) | suivent le modèle ou le geste |

Aucun écran de caisse (M8), comptabilité (M12, MECeF), stock et pharmacie (M6), achats hors bons de besoin, laboratoire, soins (M1 à M5), administration (M14), paramétrage (CFG), mère ou relais.

## 4. Preuves

- `packages/rbac` : `node --test` 23/23 ; le test « Pharmacie et RH archivés » devient « Pharmacie archivée » ; **cliquet** « RH : actif, la fiche du personnel et le domaine RH… » (échoue si le rôle RH n'a aucun écran, s'il perd `m10-personnel` ou son accueil, ou s'il reçoit un écran hors domaine).
- `node tools/baguidi/reporter-role-rouvert.mjs --role=rh --verifier` : 0.
- Domaine : tests qui supposaient le RH archivé dans la matrice mis à jour (`droits_test` + **cliquet** « rôle RH : actif, la fiche du personnel… », `droits_a_chaud_test`, `assistant_ecran_droits_test`, `poste_profil_test` : le pharmacien sert d'exemple de rôle archivé) ; `ruban_test` : le vecteur de la maquette (rôle RH archivé, ruban vide) ne vaut plus pour un rôle rouvert, son ruban est mesuré sur la matrice (écrans ouverts seulement, domaines RH, Administration, Pilotage, Logistique ; aucun écran de caisse, comptabilité, stock, soins, paramétrage).
- Poste (tests ciblés) : `droits_rh_par_role_test`, `role_rh_rouvert_test`, `m14_roles_test`, `parite_ecrans_test`, `acces_test`, `pil_stats_rh_test`, `messages_supprimes_test`, `rg_non_affiche_test`, `rh_captures_par_role_test`, `configuration_sync_test`.
- Cliquets : `controle-identite`, `inventaire-en-dur` (plafonds non modifiés).

## 5. Limites

- `m11-validation` est en écriture pour le RH (fiche `RBAC05` : « M11 en entier ») alors que le comptable ne l'a qu'en lecture (séparation des tâches A2) : conforme à la décision « tous les droits du domaine RH », à décocher dans la fiche de rôle si la clinique veut que seule la Direction signe la paie.
- Les manuels PDF ne sont pas régénérés (source `docs/manuels/src/profils/rh/profil.html` mise à jour) ; le chapitre engendré « Vos écrans » du manuel RH s'appuiera désormais aussi sur le rôle `rh`.
- Suite complète du poste, banc et build non lancés ici.
