# RBAC, notifications et divers (réponses de la Direction du 23/11/2026, nuit)

Branche `tr-t3`. Sept points, un commit chacun. Source : `docs/prd/DECISIONS-2026-11-21.md`, section « Réponses de la Direction du 23/11/2026 (nuit) ».

## 1. BF 3 : aucun rôle écrit en dur dans les règles RH

Audit de `packages/domaine/lib/src/rh/*` et `apps/poste/lib/modules/m10/*` : toutes les décisions de droit passaient déjà par un geste réservé (`rh_encadrer`, `rh_planning_individuel`, `rh_planning_personnalise`, `rh_confirmer_valeur`, `ouvrir_fiche_personnel_equipe`, `rh_pointer_badge`, étapes du circuit) ou par la matrice (`peutVoir` / `peutEditer`). Restait du TEXTE : des refus nommaient des rôles (« par le surveillant ou la Directrice Administrative »).

* Refus de `planning_rh`, `planning_perso`, `pointage_badge`, `rhaConfirmerValeur` : ils nomment désormais le DROIT à détenir (« fiche de droits du rôle »), jamais un rôle. La graine d'origine ne vit que dans `gestes_reserves.dart`.
* Identifiants d'étape du circuit (`surveillant`, `daf`, stockés sur les pièces, donc non renommables) : constantes `etapeRhChef`, `etapeRhDirection` ; qui tranche chaque étape reste le geste `gesteEtapeRh`.
* Cliquet `roles_en_dur_global_test` : `lib/src/rh/planning_rh.dart` passe de 2 sites tolérés à 0 (entrée retirée). La tolérance ne fait que décroître.
* Écarts datés de parité : `planning_rh_test` (`ecart`) et `mes_pointage_test` (`ecartPointage`) : les vecteurs de la maquette nomment des rôles, le domaine nomme le droit.

## 2. Agent sans catégorie ni CNSS : « Les choses à renseigner »

* Domaine : `rhaChosesARenseigner(agents)` : pour chaque agent actif, les valeurs d'attente (catégorie, CNSS, date d'embauche, salaire) VIDES. Une valeur présente mais provisoire n'y figure pas (elle se confirme).
* Centre de notifications : source `personnel_a_renseigner`, une alerte « Les choses à renseigner » (détail : agent par agent). Routage : droit de MODIFIER l'écran `m10-personnel` dans la matrice en force (`ecranEdite`), jamais une liste de rôles. La clé de l'alerte porte une empreinte de ce qui manque : elle se met à jour à chaque saisie, un ancien acquittement ne cache pas un manque nouveau, et elle disparaît quand tout est renseigné. Priorité « information ».
* Le marquage « à renseigner » de la fiche est inchangé.
* Écarts datés : `barre_vecteurs_test` (source écartée de la comparaison à la maquette) et `barre_gestes_test` (la sonde porte des agents complets).
* Tests : `rha_valeurs_attente_test`, `personnel_a_renseigner_notif_test`.

## 3. P 4 : droit paie de l'auteur d'une demande

`refusDroitPaieDemande(jeu, profil)` : un jeu qui porte de la paie (colonne réservée : le salaire de base du jeu « personnel ») exige le droit paie de l'AUTEUR (le droit de la matrice sur l'écran de calcul de la paie, pas un nom de rôle) : refus nommé `DROIT_PAIE_REQUIS`, rien d'écrit ni déposé. Jugé par le fileul avant toute écriture (`importerDirectEtDemander`, `appliquerImportPoste`) et revérifié par la mère sur le profil de l'auteur relu chez elle (`traiterDemandeImport`, avant `JEU_RESTREINT`).

Limite dite : la règle L (« jeu restreint jamais en demande ») et la réservation du personnel à la mère sont conservées ; avec le droit paie, un jeu restreint reste refusé `JEU_RESTREINT` / `RESERVE_A_LA_MERE`. Je n'ai donc pas ouvert un nouveau chemin de transport du personnel (cela aurait contredit la décision L du même jour) ; la garde `DROIT_PAIE_REQUIS` s'applique à tout jeu qui porte de la paie, si la Direction l'ouvre un jour. À arbitrer si la Direction voulait que le personnel voyage réellement.

## 4. Modale de notification même sans son

`SonAlertes` : son coupé ou profil silencieux = aucun son, MAIS la liste des nouvelles alertes (non acquittées, dédoublonnées par la temporisation) est donnée à la modale. Règles inchangées : alerte reçue d'ailleurs, texte neutre sous verrou, ouverture au déverrouillage, file unique, droits, aucune ouverture pour ses propres alertes, réglage « Notifications visuelles ». Le profil « critique » ne filtre que quand le son est actif. Test : `notifications_modale_test` (deux cas).

## 5. Sigles : geste réservé distinct

Geste `sigles_resoudre_collisions` (origine : Direction et administrateur, réattribuable à la fiche de droits du rôle). Le bouton « Résoudre les collisions » de `cfg-types-piece` est ABSENT sans lui (en plus du droit d'écrire sur l'écran), et le geste est relu au moment d'agir (refus nommé `GESTE_RESERVE`). Cliquet : `gestes_reserves.dart` 227 puis 229 sites (les deux rôles d'origine, listés au motif).

## 6. Build sans jeu : « Réinitialisation de production » retirée

`Manifeste.sansEcrans` et `DonneesNavigation.ecransRetiresSansJeu` (`mere-reinit`) : quand `LivraisonJeu.sansJeu`, l'écran n'est ni au ruban, ni dans les cartes d'accueil, ni au plan du site, ni à la recherche ; le lien de l'étape « Jeu de départ » était déjà absent. Retrait de l'affichage : le code de l'écran et les droits restent (fermeture réversible). Test : `livraison_sans_jeu_test`.

## 7. Messages retirés (texte seul, règles gardées)

« Le formulaire déposé ne se recoupe pas partout… » (`cpb_feuillets`, `cpc_etats`) ; les deux notes explicatives « Seules les classes 1 à 5… » de l'ouverture des comptes (`cpc_ouverture`, écran et état imprimé) ; la phrase « Grille de la note NS 132… » de `rhb_primes` (la phrase sur le calcul automatique est conservée). Ajoutés à `messages_supprimes_test.dart` (rubrique D). Les notes d'état (report équilibré ou non, à-nouveaux déjà écrits) restent : ce sont des constats, pas des explications.

## Non vérifié

Aucune capture de l'écran réel ; `build_windows.bat` non lancé ; la suite complète du poste (20 à 25 minutes) n'a pas été rejouée en entier : seules les suites touchées l'ont été.
