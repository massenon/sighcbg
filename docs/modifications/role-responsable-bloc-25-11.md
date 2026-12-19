# Rôle « Responsable Bloc Opératoire » (25/11/2026)

Branche `tr-t74`. Sources : `docs/prd/DECISIONS-2026-11-21.md`, sections « Décision du 25/11/2026 (rôle Responsable Bloc Opératoire) » et « Demandes du 25/11/2026 (réseau local, tableaux de bord des trois responsables) », qui font foi.

## 1. Le rôle

| | |
|---|---|
| Identifiant | `responsable_bloc` (jamais renommé) |
| Libellé / abrégé | Responsable Bloc Opératoire / Resp. Bloc |
| Couleur | `success`, celle des responsables de soins (Responsable Maternité, Surveillant) |
| Accueil | `dash-responsable-bloc` (nouveau tableau de bord, § 3) |
| Fiche de rôle | `RBAC28` du jeu, rôle créé (`nouveau`), datée et motivée, réglable dans « Rôles et permissions » |
| Organigramme | poste `RBO` « Responsable Bloc Opératoire » (`PST021`), rattaché au Directeur Général / Médecin chef comme RR et RA, niveau 4, **effectif 0**, aucun titulaire ; source : « Poste créé par décision de la Direction du 25/11/2026, absent de la fiche FCH_GRH_006 : place dans le graphe à confirmer » ; dernier de la légende |
| Personnes, comptes | **aucun** : l'administrateur y affecte la personne nommée (un test le vérifie sur tout le jeu) |

### Comment il est entré dans la matrice

La maquette qui engendrait `packages/rbac/data/rbac.json` n'est pas dans le dépôt. Le rôle suit la voie du Responsable Radiologie et du Responsable Assurance (fiche `nouveau` du jeu) et celle du rôle RH rouvert (report dans la matrice) :

1. `apps/poste/tool/jeu_baguidi/socle.dart`, `_creerLeResponsableBloc` : la fiche `RBAC28` et la fiche de base (`rolesBase`), dont les écrans sont **calculés** par la matrice en force (écrans ajoutés compris) ; idempotente.
2. `tools/baguidi/reporter-role-rouvert.mjs --role=responsable_bloc` : l'outil accepte désormais un rôle **absent** de la matrice s'il est créé par le jeu livré ; il l'ajoute à la fin de `roles` (libellés, couleur, accueil lus de la fiche de base), reporte ses écrans et ses modules, ajoute la fiche à la référence (`rbac.reference.json`). Une page de saisie (`servant`) suit désormais le registre qu'elle alimente (le répertoire est ouvert écran par écran, le module M1 restant fermé). `--verifier` : 0 pour `responsable_bloc` et `rh`.
3. Copies : `rbac.json` (paquet, poste, mobile), `rbac.reference.json` (poste, mobile), `rbac.livre.json` du mobile (copie du jeu : fiches de droits seulement, aucune donnée RH ni financière ne part au téléphone), fixtures `jeu_reference` et `jeu_sobre` (la fiche et la fiche de base, sinon la superposition à chaud y verrait une différence et retirerait les écrans).
4. Le jeu régénéré porte aussi la fiche RH avec `rh_importer_grille` (ajouté par `tr-t71` sans régénération) ; la référence RH est remise d'accord (`--role=rh`).

## 2. Écrans (matrice : 28 écrans ; au poste, avec les quatre écrans ajoutés : 32)

| Domaine | Écrans | Droits |
|---|---|---|
| Bloc (M3) | Programmation du bloc (onglets Programme, Salles, Occupation, **Textes de consentement**), Dossier opératoire (dérivés de la consultation pré-anesthésique), Consultation pré-anesthésique, Check-listes du bloc | lire, écrire (jamais archiver) |
| Bloc (M3, PIL) | Comptes rendus opératoires, Comptes rendus d'anesthésie, Statistiques du bloc & anesthésie | lecture |
| Patients (M1) | Répertoire, Fiche patient, Antécédents & allergies, Dossier médical informatisé, page « Nouveau patient » et « Éléments médicaux » (suivent leur registre) | lecture |
| RH | Planning & gardes (lecture) ; Mon espace, Propositions de planning (écrans universels) | lecture / universels |
| Accueil, communs | `dash-responsable-bloc`, `dash-chirurgien` (modèle de ses droits), Validations en attente (lecture), Bons d'expression de besoins (universel), aide, assistant, contact de l'éditeur, plan du site, authentification ; notifications et profil (hors matrice) | comme tout rôle actif |

Fermés (commandes absentes) : admissions, soins, feuille de température, sorties, constantes, prescriptions, ordonnances, laboratoire, imagerie, maternité, caisse, facturation, assurances, comptabilité, MECeF, paie, RH (hors lecture du planning), stock, achats, paramétrage, rôles, mère, relais. Aucun module n'est ouvert en entier : un écran ajouté demain à M3 reste fermé (cloisonnement RG-13).

**Écrans du métier qui manquent** (dits dans le manuel) : aucun écran de planning propre au bloc (le planning lu est celui de la clinique) ; aucune marque « relu » sur un compte rendu opératoire ; le répertoire n'est pas limité aux seuls patients opérés.

## 3. Tableau de bord `dash-responsable-bloc`

La maquette n'a pas de tableau propre à ce rôle (`dash-chirurgien` était l'accueil provisoire) ; le complément de la Direction du 25/11/2026 demande de le créer. Écran AJOUTÉ par le poste (`DonneesNavigation.ecransAjoutes`, modèle `dash-chirurgien` : droits dérivés pour le Responsable Bloc, le chirurgien, l'administrateur, le Directeur Médical et la Direction). Règles au domaine, `packages/domaine/lib/src/tableaux_de_bord/tbb_responsable_bloc.dart` (test `tbb_responsable_bloc_test.dart`), lues des collections du bloc (`interventionsBloc`, `sallesBloc`, `consentementsBloc`, `checklistsBloc`, `crOperatoires`, `cpa`, `crAnesthesie`) avec les règles du dossier opératoire et de l'occupation :

- premier regard : interventions programmées aujourd'hui ;
- indicateurs (`KpiGrilleSigh`) : programmées cette semaine (hors annulées), en cours, check-listes incomplètes (commencées incomplètes + interventions terminées sans check-liste d'entrée ou de sortie), consentements non signés (interventions à venir ou en cours), comptes rendus à relire (**opérations des sept derniers jours** : aucune marque « relu » n'existe, la période est dite à l'écran) ;
- cartes (`CarteSigh`, `VideSigh`) : alertes du bloc (avec lien vers l'écran où agir), interventions du jour (heure, patient, acte, salle, état, étapes manquantes du dossier), occupation des salles de la semaine (« non calculable » sans plage d'ouverture), accès rapides, parcours, ce que le profil ne voit pas. Aucun montant.

## 4. Gestes réservés (origine, `gestes_reserves.dart`)

| Geste | Origine après ce lot |
|---|---|
| `valider_ref_bloc` | **responsable_bloc**, chirurgien, anesthésiste |
| `bloc_programmer` | chirurgien, surveillant, administrateur, **responsable_bloc** |
| `bloc_annuler` | chirurgien, surveillant, Direction, administrateur, **responsable_bloc** (choix fait ici pour tenir le programme ; à valider) |
| `bloc_signer_consentement` | chirurgien, anesthésiste, médecin, infirmier, **responsable_bloc** |
| `bloc_valider_texte_consentement` | Directeur Médical, chirurgien, **responsable_bloc** (la décision lui donne la validation des textes de consentement) |

Il ne détient ni `gerer_appairage` ni `systeme_administrer` : il reste proposable à la demande d'accès, à l'appairage d'un compte et à l'affectation (listes dérivées de la matrice et des gestes, aucune liste écrite). Textes d'écran ajustés : la note des check-listes (« à valider par le Responsable Bloc Opératoire ou les praticiens du bloc ») et la confirmation de validation d'un texte (« comme détenteur du geste… » au lieu de « comme médecin responsable »). `references.json` des manuels : les cinq entrées recopiées du code.

## 5. Manuel

`Manuel-Responsable-Bloc-Operatoire-SIGH-CBG.pdf`, à plat dans `docs/manuels/` et dans `profils/`, couverture neutre, profil `bloc` de `profils.json`, texte `docs/manuels/src/profils/bloc/profil.html`, captures réelles du rôle (`SIGH_PROFILS=bloc`, `bloc--*`). **41 pages**, contrôles du générateur passés (aucune page blanche, sommaire complet, polices), aucun texte interdit (RG-xx, SAGE, NS, « décision de la Direction du ») dans le texte extrait. Contenu : journée type ; tableau de bord ; programmer une intervention et faire signer le consentement (section du manuel complet reprise, captures refaites avec le rôle) ; annuler ; rédiger et valider un texte de consentement ; dossier opératoire ; remplir et valider les check-listes ; relire les comptes rendus et la consultation pré-anesthésique ; lire le dossier d'un patient ; planning des gardes ; besoins ; ce que le profil ne peut pas faire ; messages et gestes à faire ; questions fréquentes ; aide-mémoire. `pages.json` (deux), les deux `LISEZ-MOI.md` et `generer-tous.mjs` passent à 17 manuels. Manuel complet (source seulement, PDF non régénéré) : origines des gestes du bloc, de la validation des textes de consentement et de la fiche Q94 corrigées.

## 6. Preuves

- `packages/rbac` : `node --test` 24/24 (nouveau cliquet « Responsable Bloc Opératoire »).
- Domaine : `gestes_reserves_test`, `roles_en_dur_global_test` (321 → 326 sites, motif daté), `roles_en_dur_conversions_test`, `droits_test`, `droits_a_chaud_test`, `ruban_test`, `tbb_responsable_bloc_test` (nouveau).
- Poste (un fichier à la fois) : `role_responsable_bloc_test` (nouveau : matrice, à chaud, écrans, gestes, demande d'accès, organigramme, aucune personne, tableau de bord), `roles_responsables_test`, `m14_roles_test` (25 rôles actifs avec le rôle créé à l'écran), `acces_test` (chiffre « profils » de l'aide : celui de la maquette + 1), `droits_rh_par_role_test`, `role_rh_rouvert_test`, `parite_ecrans_test`, plan du site, `generer_jeu_baguidi_test`, `ouvertures_lecture_test`, `dash_accueil_test`, `cfg_organigramme_imprime_test` (21 postes, 19 abréviations, deux pages ; un poste ajouté fait passer la légende à trois pages), `cfg_organigramme_modifiable_test`, `organigramme_titre_test`, `demande_acces_ecrans_test`, `m3_bloc_test`, `m3_bloc_programmation_test`, `m3_bloc_dossier_test`, `messages_supprimes_test`, `rg_non_affiche_test`, `modaux_design_test`, `cartes_uniformes_test`.
- Cliquets : `controle-identite` 0 ; `inventaire-en-dur` conforme (plafonds non modifiés) ; `reporter-role-rouvert --verifier` (bloc, rh).
- Jeu : régénéré, déterministe (seconde passe : 0 fichier réécrit).

## 7. Limites

Non lancés : suite complète du poste, banc de synchronisation, relais, mobile. Le Guide général simplifié (journée type par métier) n'est pas régénéré. L'origine `bloc_annuler` et la couleur sont des choix à valider. L'organigramme imprimé place RBO dans un espace libre du graphe : place à confirmer par la Direction.
