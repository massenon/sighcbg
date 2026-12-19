# Dossier de modifications des 25 et 26 novembre 2026 (pour reporter dans SIGH-CNT)

Ce dossier décrit **tout ce qui a été fait** sur SIGH-CBG les 25 et 26/11/2026, écran par écran, avec les captures, les fichiers touchés, les tests et ce qu'il faut adapter pour une autre clinique. Le journal chronologique est `docs/baguidi/JOURNAL-MODIFICATIONS.md` ; les décisions sont dans `docs/prd/DECISIONS-2026-11-21.md`.

**Reporter les changements dans SIGH-CNT**

1. Le patch des sources est `docs/modifications/patch-25-26-11-2026-sources.diff` (223 fichiers, régénéré le 29/11/2026 après la description de poste et la feuille de température ; le fichier image `apps/poste/assets/img/logo-monochrome-noir.png` (binaire) se copie à la main, compléments du 27/11 inclus : code, tests, scripts ; sans jeu de démonstration, sans PDF, sans données privées). Commande : `git apply --3way --ignore-whitespace docs/modifications/patch-25-26-11-2026-sources.diff`, puis résoudre à la main les conflits (les chemins des fichiers sont ceux de SIGH-CBG).
2. Ce qui est **propre à Baguidi** et ne se reporte pas tel quel : voir la section « À adapter » en fin de document.
3. Un fichier est volontairement hors du patch, parce qu'une de ses lignes pèse 2,7 Mo : `packages/domaine/test/roles_en_dur_global_test.dart`. Le changement est à la main : dans la table des sites tolérés, le fichier `lib/src/droits/gestes_reserves.dart` passe de 327 à 330 sites, motif « +3 le 26/11/2026 (Tester le boîtier MECeF de ce poste : origines admin, da et caissier) ».
4. Après l'application : `flutter test` (poste, avec `TZ=UTC`), `dart test` (domaine, sync_dart), `node --no-warnings banc/run.js` (banc), `node tools/baguidi/controle-identite.mjs` et `node tools/baguidi/inventaire-en-dur.mjs --cliquet --famille=A,B,C,D,E,G,H`.

Les captures sont dans `docs/modifications/captures-26-11/` (vrais rendus Flutter, jeu de démonstration, noms neutralisés). Elles se régénèrent par `SIGH_CAPTURES=1 flutter test test/capture_modifications_test.dart` (dans `apps/poste`).

---

## 1. Fonctions, services et postes administrables (25/11)

**Demande.** Les listes de fonctions et de services étaient limitées ; les postes Ressources humaines, Assurance et Radiologie manquaient ; la Direction veut créer, modifier et archiver postes, fonctions et services.

**Fait.**
- Fonctions administrables : `FonctionsClinique` (semence + collection `fonctions` : une fiche de code existant renomme, une fiche archivée retire, un code nouveau ajoute ; le code se déduit du libellé par `codeDeFonction`). Nouvel onglet « Fonctions » de « Organisation & organigramme » avec le bouton « Charger les fonctions de départ ». Table `cfg.fonctions` (migration `0007_fonctions.sql`).
- Services = collection `secteurs` + spécialités actives (`ServicesClinique`) ; huit services ajoutés au jeu de Baguidi (Radiologie, Assurance, Laboratoire, Maternité, Échographie, Bloc, Caisse, Infirmerie) avec leur rôle de responsable.
- 26/11 : où les trouver. L'écran « Organisation & organigramme » a trois onglets, **Services**, **Fonctions**, **Postes (organigramme)** ; un bouton « Fonctions, postes et services » est ajouté aux écrans « Personnel » et « Primes diverses ».

| Capture | Écran |
|---|---|
| ![Services](captures-26-11/01-organisation-services.png) | Onglet Services |
| ![Fonctions](captures-26-11/02-organisation-fonctions.png) | Onglet Fonctions |
| ![Postes](captures-26-11/03-organisation-postes.png) | Onglet Postes (organigramme) |

**Fichiers.** `domaine/lib/src/organisation/fonctions_clinique.dart` (nouveau), `domaine/lib/src/rh/rha_regles.dart`, `apps/poste/lib/modules/cfg/cfa_organisation.dart`, `apps/poste/lib/modules/m10/rha_commun.dart` et `rha_personnel.dart`, `apps/poste/lib/donnees/magasin.dart`, `domaine/lib/src/configuration/cfb_donnees.dart`, `domaine/lib/src/navigation/boutons_heros.dart`. **Tests** : `fonctions_clinique_test`, `cfg_fonctions_test`, `cfg_organisation_test`.

## 2. Agents et comptes de la mise en service (25/11)

**Demande.** Créer les douze agents de la clinique avec un compte système, dans un fichier Excel, et les livrer dans l'installateur.

**Fait.** `GraineAgentsPoste` écrit une fois, au premier démarrage de la mère, le dossier du personnel, les comptes et les identifiants (empreinte Argon2id du mot de passe provisoire, changement obligatoire). Les données viennent d'un fichier **privé** hors dépôt (`~/.sigh-cbg/agents.json`) : `apps/poste/tool/preparer_agents.dart` écrit `livraison/agents/donnees-agents.json` (empreintes seulement) et `tools/baguidi/classeur-comptes-agents.py` fait le classeur Excel confidentiel (puis supprime le clair). `build_windows.bat` et `sigh_poste.iss` posent le fichier dans l'installateur ; `.gitignore` et `controle-identite.mjs` l'excluent de git.

**Fichiers.** `apps/poste/lib/core/graine_agents_poste.dart`, `lib/main.dart`, `tool/preparer_agents.dart`, `tools/baguidi/classeur-comptes-agents.py`, `build_windows.bat`, `installer/sigh_poste.iss`. **Test** : `graine_agents_poste_test` (données fictives).

## 3. Pied de page et coordonnées de l'éditeur dans les manuels (25/11)

Le pied de tous les manuels dit « SIGH-CBG — Manuel d'utilisation » ; l'éditeur n'a qu'un numéro et qu'un courriel ; ces coordonnées vivent dans un fichier privé, jamais dans git (`docs/manuels/generer.mjs`, `couverture.mjs`).

## 4. Appairage : codes sans expiration, plus de doublons, retrait de la liste (26/11)

**Demande.** À la clinique les codes d'appairage expiraient en 15 minutes et le tableau accumulait un code expiré à chaque « Régénérer » ; il fallait pouvoir continuer les essais.

**Fait.**
- **Sans expiration.** Le réglage `mere.validiteCodeAppairageMinutes` accepte `0` = sans expiration et vaut `0` par défaut. La mère pose alors une échéance de cent ans (`appairageSansExpirationSecondes`) ; le code reste à usage unique et annulable. Poste, mobile et reprise d'un poste. Le texte dit « sans limite de durée ».
- **Plus de doublons.** `codes_clos` ne liste qu'un code clos par utilisateur, et aucun pour un utilisateur déjà appairé ou qui a un code ouvert.
- **Retirer de la liste.** Bouton « Retirer de la liste » (motif obligatoire) sur un code expiré ou annulé : la mère marque `masque=1` (colonne ajoutée), journalise `code_retire` ; jamais de suppression physique. Route `POST /admin/code/retirer` ; refusé pour un code encore valable ou déjà utilisé.

**Fichiers.** `domaine/lib/src/mere/reprise_poste_regles.dart`, `appairage_crud.dart`, `parametres/definitions.dart`, `sync_dart/lib/src/mere.dart`, `sync/banc/mere.js` (miroir), `apps/poste/lib/modules/mere/mra_supervision.dart`. **Tests** : `appairage_crud_mere_test`, `validite_code_appairage_test`, `export_portable_test`, `reprise_poste_regles_test`, banc `APP1` (766/766).

## 5. Barre d'outils des tableaux (26/11)

Recherche, filtres et commandes (Colonnes, Exporter, « Nouveau » / « Ajouter ») sont sur **une seule ligne** quand la place suffit : la recherche se rétrécit (jusqu'à 160 px) avant que le bouton de création ne passe à la ligne ; sinon l'ancien retour à la ligne s'applique. La colonne « Actions » n'est plus affichée quand aucune ligne de la page n'a de commande. `apps/poste/lib/kit/tableau.dart` ; tests `kit_filtres_test`.

![Personnel](captures-26-11/04-personnel-barre-sur-une-ligne.png)

## 6. Primes diverses (26/11)

Toutes les fonctions actives de la clinique peuvent porter une prime, y compris une fonction créée après coup (`rhbFonctionsDePrime`) ; la grille ne montre que les fonctions qui portent un montant (`rhbColonnesDeGrille`) ; le bandeau explicatif de la fenêtre est retiré (l'avenant passe en aide du champ). `domaine/lib/src/rh/rhb_regles.dart`, `apps/poste/lib/modules/m10/rhb_primes.dart` ; tests `rhb_regles_test`, `m10_evaluations_test`.

| | |
|---|---|
| ![Grille](captures-26-11/05-primes-grille.png) | ![Nouvelle prime](captures-26-11/06-primes-nouvelle-prime.png) |

## 7. Tarifs de consultation : Ajouter, Éditer, Archiver (26/11)

Bouton « Ajouter un type » (même modale de prix que « Tarifs et prix »), colonne Actions « Éditer » et « Archiver » (archivage logique de la prestation, confirmation) ; une spécialité se retire à l'écran des spécialités ; commandes absentes sans le geste « décider un prix ». `apps/poste/lib/modules/m2/cs_tarifs_consultation.dart`, `cfg/cft_tarifs.dart` ; test `m2_tarifs_consultation_test`.

![Tarifs de consultation](captures-26-11/07-tarifs-consultation.png)

## 8. Boîtier MECeF au poste de caisse (26/11)

**Constat.** Le boîtier est branché au poste de caisse, non à la mère, et le caissier n'a pas l'écran de configuration fiscale : il ne pouvait pas tester le boîtier.

**Fait.** Nouvel écran **« Boîtier de ce poste »** (`mecef-boitier`, rangée MECeF, après le journal ; droits de lecture dérivés du tableau de bord MECeF) : mode, liaison du boîtier, imprimante, « Tester le boîtier » (résultat nommé, essai au journal), sans configuration fiscale. Nouveau geste réservé `tester_boitier_mecef` (d'origine admin, DAF, caissier) : le test ne règle rien ; le mode et la liaison se règlent sur la mère. L'écran de configuration fiscale du module MECeF n'a plus d'enregistrement simulé : son bouton « Modifier les paramètres fiscaux » ouvre l'écran réel `cfg-fiscalite`.

| | |
|---|---|
| ![Boîtier](captures-26-11/08-boitier-de-ce-poste-caissier.png) | ![Configuration fiscale MECeF](captures-26-11/09-configuration-fiscale-mecef.png) |

**Fichiers.** `apps/poste/lib/modules/mecef/ecrans.dart` (`EcranMecefConfig(restreint: true)`), `lib/modules/registre.dart`, `lib/core/donnees_navigation.dart` (`ecranBoitierPoste`), `domaine/lib/src/droits/gestes_reserves.dart`. **Tests** : `mecef_boitier_usb_poste_test`, `mecef_test`, `gestes_reserves_test`, cliquet des rôles.

## 9. Comptabilité : « Exercice de référence » et états financiers (26/11)

« Baseline 2025 » devient **« Exercice de référence »** (ruban, fil d'Ariane, recherche, titre) ; l'année n'est plus écrite en dur, elle vient du classeur importé (`cpcExercice2025.annee`) ; sans classeur, aucun bouton d'impression ; le bandeau « Aucune liasse déposée » perd la mention technique de la collection et s'accorde (« Aucun classeur… »). `apps/poste/lib/modules/m12/cpc_baseline.dart`, `cpc_commun.dart`, `core/donnees_navigation.dart` (`libelleEcranReferenceFinanciere`), `assets/donnees/ecrans-descriptions.json`. Tests : `m12_synthese_test`, `pil_stats_rh_test`, `parite_*`.

| | |
|---|---|
| ![Exercice de référence](captures-26-11/10-exercice-de-reference.png) | ![États financiers](captures-26-11/11-etats-financiers.png) |

## 10. Textes en dur, matrice des documents, identité (26/11)

- La matrice « document collecté → rôle dans le logiciel » suit le contenu : un catalogue du laboratoire ou de la pharmacie **vide** dit « À importer » (plus « Intégré — tarifs à confirmer »), les nombres « (48) » et « (144) » viennent de la base, le nombre de règles est compté (`cfbStatutEffectif`, `cfbNomDocument`, `cfbKpisRegles(statuts:)`).
- « Autorisation d'ouverture » reprend le n° d'enregistrement quand rien n'est saisi (`IdentiteClinique.autorisationOuverture`) ; l'en-tête imprimé ne répète jamais deux fois le même numéro.
- « Statistiques RH » reste dans la rangée principale de « Pilotage & analyse » ; la rangée secondaire « Pilotage RH » est retirée.

| | |
|---|---|
| ![Matrice](captures-26-11/12-regles-matrice-documents.png) | ![Paramètres fiscaux](captures-26-11/13-parametres-fiscaux.png) |

## 11. Demandes d'accès : « Détail » (26/11)

Chaque ligne a un bouton « Détail » (lecture complète de la demande et de la décision), y compris une demande déjà décidée ; les demandes en attente gardent Approuver, Refuser, Bloquer l'expéditeur. `apps/poste/lib/modules/mere/mrd_demandes_acces.dart` ; test `demande_acces_ecrans_test`. (Écran de la mère : pas de capture dans ce dossier, il demande une mère simulée ; voir le manuel de configuration, chapitre 3.)

## 12. Manuel de configuration de la mère et des fileuls (26/11)

`docs/manuels/src/configuration/` + `docs/manuels/generer-configuration.mjs` : manuel de 206 pages (pages de l'installateur reproduites, résultats PowerShell, installation et configuration de la mère, tous les écrans du ruban « Poste mère », fileul de A à Z, données du serveur). Les données de la clinique viennent du fichier privé `~/.sigh-cbg/couverture.json` (clés `serveur`, `relais`) ; le PDF est écrit dans `livraison/manuels/` (ignoré par git).

## 13. Construction et livraison

- Un nouveau secret d'administration (`SIGH_ADMIN`) est généré et gardé dans un fichier privé hors dépôt (`~/.sigh-cbg/secret-admin.txt`) ; il ne sert qu'à la console de la mère, pas au chiffrement de la base. `apps/poste/build_windows.bat` le lit dans la variable d'environnement.
- Installer par-dessus l'existant ne perd aucune donnée (seule la désinstallation les efface).
- Suites vertes au 26/11 : domaine 6 153, sync_dart, mobile 163, banc 766/766, poste 4 731 (deux tests de synchronisation réelle, sensibles à la charge, passent seuls).

---

## À adapter pour SIGH-CNT (propre à Baguidi : ne pas reporter tel quel)

| Élément | Où | Quoi faire |
|---|---|---|
| Identité de la clinique (forme « Établissement », n° d'enregistrement, adresses, IFU, RCCM) | `domaine/lib/src/impression/identite.dart`, `apps/poste/assets/donnees/jeu/identiteLegale.json` et ses fixtures | Garder ceux de CNT ; ne reprendre que `autorisationOuverture` et la déduplication de `ligneAutorisation`. |
| Services et rôles de responsable (14 services) | `apps/poste/tool/jeu_baguidi/socle.dart`, `jeu/secteurs.json` | Écrire les services de CNT (le patch ne les contient pas). |
| Les douze agents et leurs comptes | `~/.sigh-cbg/agents.json` (privé) | Fournir le fichier de CNT ; le code (`GraineAgentsPoste`, `preparer_agents.dart`) est neutre. |
| Rôles dans le mapping des agents | `preparer_agents.dart` | Vérifier les rôles de CNT. |
| Coordonnées de l'éditeur, relais, serveur | `~/.sigh-cbg/couverture.json` (privé) | Fichier propre à CNT. |
| Nom du manuel et valeurs du serveur | `docs/manuels/src/configuration/manuel.html` | Remplacer « Baguidi » ; les valeurs réelles viennent du fichier privé. |
| Table des sites de rôles tolérés | `roles_en_dur_global_test.dart` | +3 pour `gestes_reserves.dart` (voir plus haut). |
| Seed mobile des droits | `apps/mobile/assets/droits/rbac.livre.json`, `modulesActifs.livre.json` | Recopier depuis le poste après régénération du jeu (`mob_droits_test` le contrôle). |

**Pièges rencontrés (à éviter dans CNT)**

- Générer le jeu avec `TZ=UTC` : l'âge de certains patients de démonstration varie d'un an selon le fuseau.
- Ne jamais lancer `git checkout -- apps/poste/assets/donnees/jeu` : cela annule les services et fonctions ajoutés.
- `dart format` reformate des fichiers entiers : ne pas l'utiliser sur les fichiers existants.
- Les étiquettes `case` empilées de la mère : un nouveau `case` ne doit pas s'insérer entre deux étiquettes qui partagent un même corps (`modifier` et `annuler`).

---

## Compléments du 27/11/2026 (déjà inclus dans le patch régénéré le 27/11/2026 ; ces chapitres expliquent le pourquoi)

### 14. Assistant en tiroir (au lieu d'un écran)
- Demande : l'assistant s'ouvre en panneau latéral par-dessus l'écran de travail en cours, sans le quitter.
- `apps/poste/lib/shell/coque.dart` : `GlobalKey _cleEcranCourant` posée sur le `Builder` de l'écran ; `_ouvrir('sup-assistant')` appelle `_ouvrirAssistantEnTiroir()` (`afficherTiroir`, largeur 560) quand un écran est affiché et ne l'est pas déjà ; sinon l'écran `sup-assistant` s'ouvre comme avant (ouverture à froid, tests). Imports `ast_ecran.dart` (`EcranAssistant`) et `kit/modale.dart` (`afficherTiroir`).
- `apps/poste/lib/modules/auth/ast_ecran.dart` : `EcranAssistant(enTiroir: true)` ; un lien de réponse referme le tiroir avant d'ouvrir l'écran visé (`_aller`, `_Tour.aller`).
- Test : `apps/poste/test/assistant_tiroir_test.dart`.

### 15. Verrou après trois échecs levé (poste et mobile)
- Poste : réglage `securite.dureeVerrouCompteMinutes` (définitions) : défaut 0, bornes 0 à 1440 ; 0 = aucun verrou. `acc_identifiants.dart` `accApresEchec` ne compte ni ne verrouille à 0 ; `identifiants.dart` `_verrouActif(maintenant)` ignore un verrou déjà posé et ne monte plus `utilisateurs.echecs` ; `acc_ecrans.dart` : note de connexion réduite à la journalisation.
- Mobile : `mob_pin.dart` `mobPinBlocage` (variable) = `Duration.zero`, `mobPinBlocageActif`, message `incorrectLibre` (`mob_suite_donnees.dart`) ; `premiere_connexion.dart` : `_echec` et `_bloque` suivent. Les essais du blocage posent 30 s en `setUpAll`.
- Tests adaptés : domaine `identite_test`, `seuils_clinique_test`, `mob_suite_test` ; poste `identite_test` (verrou de 15 min posé par `magasinAvecVerrou()`), `acces_test` ; mobile `connexion_verrou_test`, `suite_ecrans_test`.

### 16. Fiche Personnel : cinq aides retirées
`rha_personnel.dart` : l'argument `aide:` des champs Sexe, Titre médical, Numéro d'ordre, Titre à l'organigramme et Autres services dont l'agent a la charge est supprimé (la virgule après `indicatif: 'ex. SG'` est à garder).

### 17. Appareils et appairage : « Actualiser » sur la ligne des boutons
`mra_supervision.dart` : le `Wrap` des boutons est toujours rendu ; « Appairer un poste/mobile », « Renvoyer vers tous » et « Changer de relais » y sont conditionnés par `ecriture`, « Actualiser » (clé `mra-actualiser`, taille normale) vient à la suite.

### À adapter dans SIGH-CNT
Rien de propre à Baguidi dans ces quatre points. Textes de manuel : « sans expiration » et « aucun verrou » remplacent « 15 minutes ».
