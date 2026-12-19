# Les cinq défauts de l'essai piloté du 25/11/2026 et le QR de la clé de la clinique

Source : `docs/prd/DECISIONS-2026-11-21.md`, sections « Résultat de l'essai piloté du 25/11/2026 » et « Demandes du 25/11/2026 (suite 2) », ligne « Défauts de l'essai piloté » (CORRIGER LES CINQ).

## 1. Soignant sans service

Constat : un code de soignant émis avec « Aucun service » donnait un téléphone connecté mais inutilisable (« Cet appareil doit être réapparié : demandez un nouveau code qui nomme votre service »).

Correctif :

- Domaine (`mob_regles.dart`) : `mobServiceRequis(profil, fonction)`. La règle est vraie quand le profil du code porte un service et que la fonction ouvre l'écran « Mon service » sur le téléphone (écrans du profil du simulateur plus `mobEcransAjoutesAuProfil`). Aucune fonction n'est nommée dans la règle. Infirmier, aide-soignant et sage-femme l'exigent. Le médecin, la réception et la Direction ne l'exigent pas.
- `mobRefusAffectation` rend `SERVICE_REQUIS` (motif et geste, `mobRefusServiceRequis`) après le contrôle de la fonction : une fonction inconnue reste dite comme telle.
- Mère : `POST /admin/code-mobile` et `POST /admin/code` (rôle mobile) passent par `affectationMobile`, donc par la même règle. Le refus est un 422 nommé. Le banc Node (`mere.js`) fait le même refus. Son aide `m.mobile` donne un service aux fonctions concernées. Le scénario R27 vérifie le refus.
- Console (`mra_affectation.dart`) : le champ « Service du soignant » est obligatoire (`requisSi`, marqué « * ») selon la règle du domaine. Sans service, le message du refus nommé s'affiche sous le champ : « … (SERVICE_REQUIS) », avec le geste. Rien n'est émis.
- Téléphone : si le cas se présente quand même (code émis avant ce correctif), le bandeau de réappairage garde le texte demandé par la Direction. Il ajoute ce qui marche encore (`mobExplicationSansService`).

## 2. « ADMIN Essai » affiché deux fois

Cause : l'en-tête « Téléphone attribué à » affichait le nom en gras, puis `libelle`, c'est-à-dire « nom (rôle) » (voir `appUtilisateursAppairables`). Le nom apparaissait donc deux fois.

Correctif : la sous-ligne vient de `appSousLigneAttribue` (domaine). Elle reprend le rôle entre parenthèses du libellé, sinon le libellé quand il diffère du nom, sinon l'identifiant du rôle. Elle n'est jamais le nom répété. Test : `utilisateur_attribue_mobile_test`.

## 3. Barre supérieure pendant la synchronisation

- La pastille est compacte : état et compteurs (« Synchronisation… · 543 en attente »). Elle est bornée à 230 px, avec points de suspension. La durée (« depuis 42 s ») passe dans l'infobulle et dans la fenêtre « Synchronisation » (ligne « Dans cet état depuis »). Le libellé d'accessibilité reste complet.
- La recherche prend la place qui reste (448 px, 500 px à partir de 1700 px de barre). Son invite n'est jamais coupée : la phrase entière si elle tient (mesurée), sinon « Rechercher… ».
- Le profil garde sa largeur naturelle : nom et rôle entiers, jusqu'à 160 px. Sous 1440 px, « Actions » ne garde que son icône et la marque se resserre. Sous 900 px, il ne reste que le logo et l'avatar.
- Test `barre_largeur_test.dart` : à 1280, 1536 et 1920 px, avec une barre chargée, il n'y a aucun débordement, le nom et le rôle sont entiers, l'invite est entière et la pastille compacte. Un cas est aussi testé à la largeur d'un téléphone.

## 4. L'assistant « Configurations à faire » se met à jour tout seul

Cause : la détection ne tournait que pendant que la modale était ouverte (à l'ouverture, puis toutes les 2 s). Or « aller » ferme la modale pour ouvrir l'écran. Un réglage fait ensuite ne recalculait donc rien : ni la ligne, ni l'étape, ni la pastille de la barre.

Correctif : `ServiceInstallation` écoute le magasin (`audit`, `utilisateurs`, `identifiants`, `parametres`). Chaque écriture relance la détection une fois par tour, tant que l'assistant est en cours. La modale et la pastille de la barre écoutent le service. Test `installation_service_test` (« l'assistant se met à jour tout seul »). Mutation de preuve : sans l'écoute, le test échoue.

## 5. QR de la clé de la clinique

- Encodeur : le paquet `qr` (MIT, Dart pur, déjà dépendance du poste pour les QR des enquêtes et des badges). Aucun service externe. Correction M, mode octet. Dessin `QrCodeSigh` (kit) en `CustomPainter`, noir sur blanc, zone de silence de 4 modules. La même matrice sert à l'écran, à l'aperçu (`BlocQr`) et au PDF.
- Contenu (domaine `mob_qr_appairage.dart`) : `SIGHAPP1|<code>|<clé exacte>|<adresse du relais>`. L'écran « Clé de clinique » produit désormais la même forme (`mrbPayloadQrMobile`). L'ancienne forme `sigh-mobile:1:…` se relit encore.
- **Le téléphone n'a pas de lecteur de QR** (pas de caméra dans l'application). L'écran d'appairage du mobile a donc un champ **« Texte du QR »** : on y colle le texte lu par l'appareil photo, et le code, la clé et le relais se remplissent. Un autre texte ne remplit rien et le dit. Les espaces d'une clé recopiée par groupes sont retirés.
- Fenêtre du code : la clé s'affiche en police à chasse fixe du kit (`LiberationMono`), par groupes de 4, chiffres en bleu, zéro barré (tracé) : c'est `CleLisible`. Le QR est affiché dessous. « Copier la clé » copie la clé exacte. « Imprimer » ajoute la clé groupée et le QR. La clé n'est ni journalisée ni affichée dans un message.
- Preuve : `qr_appairage_test.dart` compare la matrice module pour module à un vecteur calculé par Python `qrcode` 8.2 (`test/fixtures/qr_appairage_reference.json`, deux textes, les huit masques) : même version, mêmes modules, matrice dessinée égale à celle du masque retenu. Le vecteur a été vérifié contre un autre encodeur : `segno` diffère de 152 modules sur ce texte, alors que `qrcode` et le paquet Dart coïncident exactement. Le test rougirait donc sur un encodage faux.

## Essais relancés (un fichier à la fois)

Domaine : `mob_qr_appairage_test`, `mob_service_test`, `mob_direction_test`, `mob_transcription_test`, `mrb_regles_test`, `gestes_reserves_test`, `roles_en_dur_global_test`, `roles_en_dur_conversions_test`, `mob_synchro_ecran_test`, `appairage_crud_test`. Moteur : `mon_service_mobile_test`. Banc Node : R27 (14/14). Poste : `mra_ecrans_test`, `qr_appairage_test`, `barre_largeur_test`, `pastille_test`, `synchro_barre_test`, `barre_gestes_test`, `coque_test`, `installation_service_test`, `installation_ecrans_test`, `installation_etat_test`, `mere_b_test`, `code_appairage_affichage_test`, `console_test`, `messages_supprimes_test`, `rg_non_affiche_test`, `modaux_design_test`, `kit_parite_test`, `parite_ecrans_test`. Mobile : `utilisateur_attribue_mobile_test`, `synchronisation_reappairage_test`, `e2e_droits_test`, `e2e_suite_test`, `parite_mobile_test`. `inventaire-en-dur` est conforme.

## Non vérifié

- Le banc avec la mère Dart (`banc:dart`, `banc:cible`) : le paquet `mere_bundle` n'est pas construit dans ce worktree.
- Les essais qui exigent le relais Laravel (`vendor` absent) : `appairage_e2e_relais_test`, `mere_activee_a_chaud_relais_e2e_test`. Ils ont été mis à jour (service fourni) mais sont sautés.
- La lecture du QR par un vrai téléphone. Les suites complètes. Les PDF des manuels (sources corrigées, non régénérés).
- `controle-identite` signale 1 trace, antérieure à ce lot : `docs/prd/DECISIONS-2026-11-21.md:512`, commit `f6c2406d`.
