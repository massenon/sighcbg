# « Direction » au lieu de « DAF » et « DA » ; adresse du relais préremplie (25/11/2026)

Source : `docs/prd/DECISIONS-2026-11-21.md`, section « Confirmations du 25/11/2026 (hébergement du relais, historique, rôle du bloc, DAF et DA, Q94) ». Branche `tr-t77`.

## 1. « DAF » et « DA » remplacés par « Direction »

Règle appliquée, texte par texte :

- un texte qui décrit une **validation, un arbitrage, une décision, une confirmation ou une signature** dit « la Direction » (accord : « la Direction valide », « validé par la Direction », « Direction attendue ») ;
- un texte qui **nomme le rôle** (matrice des droits, écran des rôles, origine d'un geste réservé, accès à un écran, destinataires d'une alerte) garde « DAF » ;
- aucun identifiant technique n'est renommé (`da`, `validation_da`, `attente_validation`, gestes, variables, clés).

### Textes changés (poste, domaine)

| Écran / fichier | Avant | Après |
|---|---|---|
| Bons de commande (`m7/besoins_commandes.dart`), 2 boutons | « Valider (DA) » | « Valider (Direction) » |
| Statut de commande (domaine `achats/commandes.dart`) et refus `VALIDATION_RESERVEE` | « En attente de validation DA » | « En attente de validation Direction » |
| Assistant (domaine `ast_executeurs.dart`) | « en attente de validation DA » | « en attente de validation Direction » |
| Tableaux de bord du stock (`dash/tba_stock.dart`, `m6/stock_dashboard.dart`) | « Validation DA requise », « (validation DA requise) » | « Validation Direction requise », « (validation Direction requise) » |
| Circuit RH (`m10/rhb_circuit.dart`, `rha_conges.dart`, `rha_missions.dart`) | « …, DAF attendue » | « …, Direction attendue » |
| Configuration fiscale (`cfg/cfb_configuration_fiscale.dart`, domaine `cfb_fiscal_date.dart`) | « la Direction, la DAF ou l'administrateur », « Demander à la Direction ou à la DAF », « (Direction, DAF…) », retrait « à la DAF » | « la Direction ou l'administrateur », « Demander à la Direction », « (Direction…) », « à la Direction » |
| Validations qualité (`m13/qual_validations.dart`) | « la DA sur le bon », « la Direction, la DAF ou l'administrateur » | « la Direction sur le bon », « la Direction ou l'administrateur » |
| Pilotage, objectifs (`pil/pil_gestion.dart`) | « arrêtées par la Direction, la DAF ou l'administrateur » | « par la Direction ou l'administrateur » |
| Tarifs (`cfg/cft_tarifs.dart`), catalogue du laboratoire (`m5/cat_catalogue.dart`), consultation (domaine `cs_moteur.dart`) | « la DAF ou la Direction », « la DAF le tarife / est prévenue », « La DAF l'y ouvre » | « la Direction » |
| Centre de notifications (`shell/centre_notifications.dart`) | « La validation est un geste de la DAF », « la DAF clôt », « la Direction ou la DAF ne tranche pas » | « …de la Direction », « la Direction clôt », « la Direction ne tranche pas » |
| Caisse (`m8/session_ecrans.dart`, domaine `session_caisse.dart`), geste `caisse_valider_bon_retour` (aide) | « la DAF ou le comptable », « le DAF ou le comptable », « (DAF, comptable) » | « la Direction ou le comptable », « (Direction, comptable) » |
| Second profil confirmant (console de la mère, réinitialisation `mere/mrb_reinit.dart`, `cfg/cfb_systeme.dart`, refus domaine `mrb_regles.dart`) | « (DAF ou Direction) » | « (Direction) » |
| Tableau de bord du bloc (`dash/tbb_bloc.dart`) | « au Comptable principal et à la DAF » | « …et à la Direction » |
| PV de réception (`m7/pv_reception.dart`) | « magasinier, DAF, représentant du fournisseur » | « magasinier, Direction, … » |
| Fiches d'aide (`cfg/cfg_fiches_aide.dart`, domaine `fiches_aide.dart`) | « (Direction et DAF d'origine », « Direction ou à la DAF » | « (Direction d'origine », « Direction » |
| Barème de l'AIB, confirmations fiscales (domaine `cpd_bareme_aib.dart`, `confirmations_fiscales.dart`) | « au comptable ou à la DAF » | « au comptable ou à la Direction » |
| Rémunération (domaine `rh/remuneration.dart`) | « (RH, DAF ou Direction) » | « (RH ou Direction) » |

Manuels sources (`docs/manuels/src`) : `utilisateur/manuel.html` (validation des commandes, « En attente d'arbitrage Direction », la Direction arbitre chaque bon, confirmer un taux, valeur d'attente, validation de la rémunération), `admin/ch-configuration-clinique.html` (validation fiscale, date antérieure d'un prix, profils qui valident, notification d'une analyse sans prix, validation d'une fiche d'aide), `admin/ch-poste-mere.html` (validation de l'identité légale, second profil confirmant), `profils/assurance/profil.html` (décider de l'AIB). Les PDF ne sont pas régénérés.

### Occurrences gardées, et pourquoi

| Où | Texte | Motif |
|---|---|---|
| Matrice des droits, écran des rôles, catalogue des écrans (`catalogue.html`, 299 fois) | « Directrice de l'Administration et des Finances (DAF) » | nom du rôle (décision : il reste) |
| Domaine `droits/gestes_reserves.dart` (aides des gestes) et `docs/manuels/src/admin/references.json` | « Origine : …la DAF… » | origine du geste dans la matrice : nomme le rôle |
| Annexes du manuel administrateur (`ch-annexes.html`), tableaux de gestes de `ch-configuration-clinique.html`, `achats_valider` « DAF seulement » | colonnes de rôles | matrice des droits |
| `m14/securite_utilisateurs.dart` | « la création de compte l'impose aussi à la DAF » | citation de la politique de sécurité, nomme le rôle |
| `pil/pil_direction.dart` | « en l'absence de la DA ou à sa demande » | citation de la description de poste (texte source) |
| `cfg/cfa_pieces.dart`, `import/jeux_import_types_piece.dart` | « DG/DE, DA, CN, DM/DA… » | codes de direction émettrice du numéro de référence |
| Références des notes de service (`NS 131/07/DM/DA/…`, `NS 145/08/DA/…`) | « DA » | référence d'un document |
| `reglages_poste.dart`, `jeux_import.dart`, `pil_stats_rh.dart`, `fiche_equipe.dart`, `tba_regles.dart`, mobile `appairage.dart` (« DAF / administrateur »), manuels (code de reprise, code d'appairage, écrans du poste mère) | accès à un écran, à une donnée, à un code | nomme les rôles qui ont l'accès : ce n'est pas une validation |
| `cpe_liasse_import.dart`, domaine `documents_fiscaux_import.dart`, `facture_tiers_*.dart`, `cpc_donnees.dart` (« le DAF alerté »), manuel caisse (annulation d'un règlement) | import, émission, alerte, annulation | gestes réservés qui ne sont ni une validation ni un arbitrage |
| Domaine `cpd_parametres_aib.dart` | motif de graine « à valider par la Direction, la DAF, le comptable ou l'administrateur » | donnée écrite dans les versions des paramètres de l'AIB du jeu livré (`parametresAib.json`) : une version écrite ne se réécrit pas ; à reprendre à la prochaine génération du jeu |
| Commentaires du code | « DAF », « validation DA » | ne s'affichent pas |
| Captures des manuels (`captures/*.png`, `*.json`) | anciens textes | rendus figés, à refaire à la prochaine passe de captures |

### Écarts voulus et garde-fous

- Vecteurs de la maquette : ils ne sont pas modifiés. Écart voulu daté 25/11/2026, consigné dans le test qui compare (remplacement du texte attendu) : `barre.json` (« geste de la DAF », `barre_vecteurs_test`), `tba_dash.json` (« Validation DA requise », `dash_aide.ecartDirection`, `dash_stock_test`), `tbb_dash.json` (« Comptable principal et à la DAF », `dash_b_test`), bandeau du tableau de bord du stock (« validation DA requise », `m6_stock_test`). Les autres vecteurs qui portent encore l'ancien texte (`achats-commandes.json`, `stock.json`, `pilotage.json`, `rhb.json`, `planning_rh.json`, `cfb.json`) ne sont comparés à aucun texte changé : aucun écart à consigner.
- Moteurs de synchronisation : le refus `second_profil_requis` de la mère (`packages/sync_dart/lib/src/mere.dart`, banc `packages/sync/banc/mere.js`) dit aussi « (Direction) ».
- `messages_supprimes_test` : liste `_remplacesParDirection25112026` (les anciens textes ne reviennent pas dans un littéral de `lib/` ni du domaine).
- `roles_en_dur_global_test` : les libellés de rôle écrits en dur ne bougent pas.

## 2. Adresse du relais préremplie depuis le fichier privé

Décision : le relais est déposé sur l'hébergement de la clinique ; son adresse n'est écrite nulle part dans git. Elle vit dans le fichier privé `%USERPROFILE%\.sigh-cbg\couverture.json`, clé `relais` (adresse https complète).

- `tools/baguidi/graine-editeur.mjs` : `relaisDe` (normalise, refuse ce qui n'est pas `https://hôte[:port]`, sans citer la valeur). Le contrôle de fuite cherche l'adresse entière ET son nom d'hôte dans les fichiers suivis et les messages de commit.
- `tools/baguidi/construire-livrables-prives.mjs` : clé absente, ignorée avec un message ; sinon, hors git :
  - graine du poste `apps/poste/installer/donnees-editeur.json`, clé `relais` ;
  - `livraison/relais/.env.modele` (et à la racine du paquet avec `--paquet-relais`) : `production.env.exemple` avec `APP_URL` renseignée, secrets vides (`preparer-paquet-relais.mjs`, `ecrireEnvModele`) ;
  - `livraison/mobile/editeur-define.json` : `SIGH_RELAIS`.
- Poste : `GraineEditeurPoste.relaisParDefaut` (lecteur de graine existant) et règle `accRelaisDepuisGraine` (domaine). Le formulaire « Activer la mère » (`modules/auth/ins_modale.dart`) préremplit le champ (nom d'hôte, sans « https:// ») seulement si `ConfigCliniquePoste` n'a aucune adresse de relais ; modifiable ; rien n'est écrit avant « Activer ». `config_clinique.dart` et le `.iss` ne sont pas modifiés.
- Mobile : `EcranAppairage.relaisParDefaut` ; le relais de construction s'affiche en indication du champ « Adresse du relais » ; un champ vide appaire sur ce relais (« Laisser vide pour le relais de la clinique » dit vrai).
- Guides : `DEPLOIEMENT-CPANEL.md` (utiliser `.env.modele` à l'étape 2 ; le guide reste générique), `LIVRABLES-PRIVES.md`.
- Manuels sources : encadré « L'adresse du relais est préremplie à la construction » (`admin/ch-relais-web.html`, 8.2) et paragraphe au chapitre d'installation (`admin/ch-installation-logiciel.html`, 1.6). Aucun domaine n'y est écrit.
- Tests (valeurs fictives `https://relais.exemple.bj`) : `graine-editeur.test.mjs`, `acces_test` (domaine), `graine_editeur_poste_test`, `installation_ecrans_test` (préremplissage, adresse déjà réglée), `appairage_relais_defaut_test` (mobile).

## Ce qui n'est pas vérifié

- `apps/poste/build_windows.bat` (tenu par un autre lot) réécrit la graine avec les seules clés `editeur`, `editeurAdditionnel`, `maitriseOeuvre` : tant que `relais` n'est pas ajouté à sa liste, un installateur construit par ce script ne préremplit pas l'adresse. La graine écrite par `construire-livrables-prives.mjs` la porte.
- Aucune construction réelle (installateur, APK, paquet cPanel téléversé) ; aucun essai dans l'application réelle.
- Suite complète du poste non lancée : 45 fichiers de test lancés un par un (écrans touchés, parités, notifications, tableaux de bord, cliquets `messages_supprimes`, `rg_non_affiche`, `modaux_design`, `cartes_uniformes`), tous verts.
- Suite du domaine : 13 échecs ANTÉRIEURS à ce lot, sans rapport avec lui (`validation_test` : rôle `responsable_bloc` dans la liste des valideurs de la check-liste ; `cfb_regles_test` : décompte du jeu à 11460 au lieu de 11459 ; `valeurs_en_dur_cliquet_test` : plafond nul de `pat_pieces.dart` à retirer de la ligne de base).
- PDF des manuels et captures non régénérés.
