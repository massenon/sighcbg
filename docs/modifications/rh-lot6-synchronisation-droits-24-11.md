# Module RH, lot 6 : synchronisation, droits par défaut, réattribution d'un poste (24/11/2026)

Branche `tr-t43`. Sources : `docs/plans/PLAN-RH-affectation-poste-remuneration-statistiques.md` (lot 6), `docs/prd/DECISIONS-2026-11-21.md` (sections « Module RH : réponses de la Direction du 24/11/2026 » et « Réponses de la Direction du 24/11/2026 (droits RH, réattribution) », qui font foi) et la précision de la Direction transmise le même jour : « il faut donner tous les droits à RH dans son rôle ».

## 1. Synchronisation du module RH

| Collection | Avant | Maintenant |
|---|---|---|
| `affectations` | configuration (R) : un fileul était refusé (« réglé sur la mère ») | **activité (A)** : un fileul qui détient le geste écrit ; la mère relit le droit et applique les règles du domaine |
| `lignesRemuneration`, `grillesSalariales` | configuration (R) : un fileul était refusé | toujours R (la mère seule écrit et diffuse) ; un fileul **dépose** son geste (`validationsDeposees`, genre `rh_remuneration`) |

Règles (domaine `packages/domaine/lib/src/rh/rh_synchro.dart`, vecteurs `test/vecteurs/rh_synchro.json`, miroir JS `packages/sync/banc/rh-synchro.js`) :

- **Identité par le contenu** : la première version d'une affectation porte `AFP-<empreinte(agent, poste, début, type)>` (`rhIdAffectationContenu`), les suivantes `<lignée>#v<n>`. La même affectation saisie sur deux postes = une fiche ; la seconde saisie (motif, auteur différents) est gardée dans `saisiesConcurrentes`. Déjà pris sur le poste (lignée archivée de même contenu) : identifiant préfixé du poste.
- **Une clôture ne se défait jamais** ; deux versions concurrentes de même rang : la dernière reçue par la mère l'emporte, l'ancienne va dans `historique` (alerte `CLOTURE_MAINTENUE` si la concurrente rouvrait).
- **Chevauchement né hors ligne** : jamais refusé à la mère ; la fiche arrivée la seconde porte `conflitAffectation` (`AFFECTATION_CHEVAUCHANTE`) et une alerte ; rien n'est perdu (`rhAffectationsEnConflit` les liste).
- **Droit relu à la mère** : rôle déclaré (`roleAuteur`, jamais gardé), geste `rh_affecter_poste` (ouverture, correction) ou `rh_cloturer_affectation` (clôture, archivage) relu dans SA matrice ; refus `DROIT_AFFECTATION_REQUIS` / `ROLE_AUTEUR_ABSENT`, rien d'écrit. Un téléphone n'écrit jamais une affectation.
- **Rémunération déposée** : `RemunerationsPoste(m, deposer: …)` contrôle à blanc puis dépose ; la mère (`ServiceValidationsDeposees._appliquerRemunerationRh`) relit le **droit paie** (voir et écrire `m11-calcul`, `DROIT_PAIE_REQUIS`) et le geste, rejoue `proposer` / `decider` / `enregistrerVersionGrille` sous le nom de l'auteur ; la validation par l'auteur est refusée **à la mère** (`VALIDATEUR_EST_AUTEUR`). L'écran dit « Transmis à la mère, en attente » ; le verdict revient et est notifié. Aucun montant au journal ni dans le libellé du dépôt.
- **Deux chemins, un filtrage** : `Mere.tirerPour` sert `/sync/pull` et les tranches du relais ; un téléphone ne reçoit ni affectation, ni ligne, ni grille, ni dépôt (`collectionsCarriereRhJamaisMobile`, `collectionsPosteSeulement`) ; vers le relais, uniquement chiffré.

## 2. Droits par défaut

- Origines (`gestes_reserves.dart`) : `rh_proposer_remuneration` + Direction ; `rh_consulter_remuneration` + RH ; `rh_regler_grille` + RH. Les huit gestes `rh_*` du module : RH, DAF, Direction ; `rh_statistiques` : Direction, DAF, RH, administrateur (inchangé).
- Fiche `RBAC05` du rôle RH (générateur `tool/jeu_baguidi/socle.dart`, `_rouvrirLeRh`) : M10 et M11 en écriture (donc le droit paie), coût de l'agent et tableau de bord RH, tous les gestes `rh_*` **sauf** `rh_etape_surveillant` et `rh_etape_daf` (étapes d'un circuit tenues par d'autres personnes : choix fait ici, à valider). Les fermetures de M11, des rapports, des tableaux de bord, des primes, des frais de participation et du coût de l'agent sont levées ; M1 (soins) reste fermé ; caisse, comptabilité, pharmacie, laboratoire restent fermés par la matrice d'origine.
- `rolesBase` du rôle RH : ses `ecrans` sont calculés par la matrice EN FORCE (57 écrans au lieu de 15) ; modules M10, M11, RAP, DASH ouverts.
- Jeu régénéré, copie mobile `rbac.livre.json` recopiée. Les fixtures `jeu_reference` / `jeu_sobre` (jeu de la clinique d'origine) ne sont pas touchées.

## 3. Réattribution d'un poste fileul

- Console « Appareils et appairage » ▸ **Modifier** un poste appairé avec un autre utilisateur : la mère émet un **code à usage unique** (rendu une fois, affiché par la modale du code : copier, imprimer), n'en garde que l'**empreinte Argon2id** (colonne `appareils.code_reattribution`), remet « première connexion » et « mot de passe défini » à zéro, journalise (`code_emis`, motif « réattribution du poste ») : la cloche le dit, jamais le code.
- Le poste reçoit l'empreinte à son prochain tirage (`poste.code_premiere_connexion`, réseau local et relais), la range (`poserEmpreinteCodeAppairage`, jamais reposée une fois rangée), retire le compte de l'ancien utilisateur et **ferme sa session** (`fermerParReattribution`, message `uaMessagePosteReattribue`). Le nouvel utilisateur se connecte avec le code puis définit son mot de passe ; la mère efface l'empreinte à la première connexion.
- Téléphones appairés avant leur utilisateur attribué : `GET /admin/etat` → `a_reappairer_pin` ; la console les dit « À réappairer (code PIN) » avec le message `appMessageAReappairerPin`.

## 4. Manuels (sources seulement, PDF non régénérés)

Manuel utilisateur : « Affecter un agent à un poste », « La rémunération », « La carrière et la grille », « Les statistiques RH », « Le module RH entre les postes », « Première connexion sur un poste attribué ou réattribué » ; profil RH (scénario 5, aide-mémoire). Manuel administrateur : « Réattribuer un poste fileul » (2.9), téléphones « À réappairer (code PIN) », annexe B.6 (huit gestes RH).

## 5. Preuves

- Domaine : `rh_synchro_test.dart` (20), `rh_lot4_remuneration_ecrans_test`, `gestes_reserves_test`, `roles_en_dur_global_test` (+3 sites, motif daté), suite complète du domaine : un échec préexistant hors lot (`cfb_regles_test`, « essentielles et libellés de collection », comparaison à la maquette absente du dépôt).
- Mère réelle : `packages/sync_dart/test/rh_synchro_mere_test.dart` (familles, droit relu, même filtrage local/relais, rien vers un téléphone), `reattribution_poste_mere_test.dart` (code rendu une fois, empreinte vérifiée par Argon2id, ancien compte retiré, première connexion, « à réappairer »).
- Poste contre la vraie mère Dart : `rh_synchro_poste_test.dart` (8 : deux fileuls hors ligne même affectation, chevauchement nommé, clôtures concurrentes, rôle sans geste, proposition déposée et validée à la mère par un second agent, validation par l'auteur refusée, droit paie relu, grille) ; `reattribution_poste_test.dart` ; `droits_rh_par_role_test.dart` (RH, DAF, Direction, administrateur, comptable, infirmier ; écrans ajoutés dérivés) ; `role_rh_rouvert_test` ; `rh_captures_par_role_test.dart` ; non-régression : `rh_affectations_ecran_test`, `rh_remuneration_ecran_test`, `rh_remuneration_paie_e2e_test`, `configuration_sync_test`, `pil_stats_rh_test`, `parite_ecrans_test`, `m14_roles_test`, `generer_jeu_baguidi_test`, `imp_ecrans_test`, `messages_supprimes_test`, `cartes_uniformes_test`, `modaux_design_test`, `rg_non_affiche_test`, `premiere_connexion_poste_test`, `mra_ecrans_test`, `session_poste_attribue_test`, `installation_ecrans_test`.
- Banc : scénario `RH1` (13 vérifications) vert en Node **et** en Dart (`SIGH_MERE/FILEUL/MOBILE=dart`, binaires construits par `dart build cli`) ; banc Node complet 765/765.
- Cliquets : `controle-identite` 0 ; `inventaire-en-dur` conforme (plafonds non modifiés).
- Captures : `captures-direction-2026-11-24/rh-lot6-<rôle>-<écran>.png` (RH, DAF, Direction, administrateur, comptable × affectations, propositions, grille, statistiques).

## 6. Limites et écarts

- `acces_test` « plan-du-site, inventaire complet » rouge : deux libellés « RH » (rubrique de domaine et rangée « RH » du Pilotage, lot 5b) ; non causé par ce lot, non corrigé.
- Non lancés : suite complète du poste, `banc:cible` (relais Laravel), `banc:pg`, PostgreSQL de la mère (la colonne `code_reattribution` est ajoutée par `ALTER TABLE`, éprouvée sur SQLite), installateur et postes réels, mobile.
- La « plus récente » version d'une affectation est la dernière reçue par la mère (son horloge), comme l'hospitalisation.
- L'écran « Affectation de poste » ne montre pas encore de badge pour une affectation en conflit (le champ `conflitAffectation` et `rhAffectationsEnConflit` existent).
- Exclusion des étapes `rh_etape_surveillant` / `rh_etape_daf` de la fiche RH : à valider par la Direction.
- Le banc Node ne rejoue pas l'application d'un dépôt de rémunération (elle vit au poste mère, Flutter) : il prouve le refus d'écriture directe et l'arrivée du dépôt ; l'application est prouvée par `rh_synchro_poste_test.dart`.
