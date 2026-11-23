# Mobile de la Direction : tableau de bord, pilotage et validations (23/11/2026)

Demande de la Direction du 23/11/2026 : la Direction (et seulement les rôles qui ont ces droits dans la matrice : la DAF pour ses fonctions minimales) doit pouvoir CONSULTER sur son téléphone (1) ses validations en attente et les valider, (2) les statistiques et le tableau de bord décisionnel, (3) « Pilotage & analyse ». Ce document étudie l'existant, dit ce qui est faisable sans nouvelle fuite, puis décrit ce qui est livré, les limites et les décisions à prendre.

## 1. Ce qui existait

### Le téléphone
`apps/mobile` n'avait que des écrans de SOINS : deux profils (`soignant`, `reception`), des fonctions de soignant (`mobFonctions`), un lot de tournée chiffré, aucune lecture d'agrégat. Les droits des écrans du téléphone sont dérivés de la matrice (`MatriceMobile`, `mobEcransManifeste`) ; la mère diffuse les fiches `rbac` et `modulesActifs`. Un téléphone ne pousse que les collections de son profil (`autorise` dans `packages/sync_dart/lib/src/mere.dart`).

### Côté relais (`apps/web`) : ADR-0005 et ADR-0007
Le relais ne stocke que des enveloppes chiffrées de bout en bout et, depuis ADR-0007, un INSTANTANÉ d'agrégats non nominatifs publié EN CLAIR par la mère (`POST /mere/indicateurs-clinique`, signé, interrupteur ouvert par défaut). Schéma fermé, calculé par `ikCalculer` (`packages/domaine/lib/src/mere/indicateurs_clinique.dart`), validé à la mère et au relais :

| Bloc | Mesures (entiers, `null` = non disponible) |
|---|---|
| `patients` | actifs, nouveaux du mois |
| `activite_mois` | consultations, visites, rendez-vous (M2), admissions (M3) |
| `facturation_mois` | factures émises, montant facturé, encaissé, reste dû |
| `stock` | articles sous seuil, lots proches de la péremption, lots périmés |
| `comptabilite` | échéances en retard, brouillons non validés, prochaine échéance (code, date) |
| divers | utilisateurs actifs, taux d'occupation des lits, postes (identifiant technique, dernière synchro), version, état du jeu |

Le panneau du relais (`VueIndicateurs`, page `/indicateurs`) en tire seize cartes en lecture seule, avec la variation contre l'instantané précédent et la fraîcheur. Il n'a ni détail ni liste ni validation.

### Côté poste
- Tableau de bord décisionnel (`m12-tableau-decisionnel`), `dash-direction`, `dash-da`, `m12-*`, `m2-stats-*` (hub « Pilotage & analyse », `apps/poste/lib/modules/pil`) : calculés à partir des fiches détaillées du magasin, avec ventilations (par groupe, par agent, par service, séries annuelles), objectifs, coûts. Ils lisent des dossiers.
- Tableaux de bord par poste (`apps/poste/lib/modules/dash`, `tba_*`, `tbb_*`) : un par rôle, mêmes sources.
- Validations : `adm-validations` (centre des validations) lit `valReferentielsVisiblesPar` (15 familles `valFamilles`, geste réservé par famille) ; le geste de valider un élément est `valValiderReferentiel`, tracé, motif, refus nommés. Un fileul DÉPOSE sa validation (`validationsDeposees`) et la mère l'applique en refaisant les contrôles.

## 2. Ce que le mobile peut afficher sans nouvelle fuite

| Besoin | Réponse | Fuite nouvelle ? |
|---|---|---|
| Tableau de bord (recettes, fréquentation, stocks critiques, créances) | L'instantané ADR-0007, déjà autorisé à sortir (en clair) vers le relais : le téléphone le reçoit par le canal CHIFFRÉ des téléphones | Non : même contenu, canal plus protégé |
| Pilotage & analyse | Les mêmes mesures, comparées au message précédent reçu (variation), plus le suivi des postes | Non |
| Validations en attente | Comptes par famille et libellé court des éléments en attente, restreints aux familles que le rôle valide (geste réservé) | Un peu : des libellés d'éléments de référentiel (tarif, modèle d'enquête, borne…) quittent la mère, mais jamais un patient ; chiffrés de bout en bout ; plafonnés (20 familles, 20 éléments, 120 caractères) |
| Ventilations fines, séries, listes d'impayés par nom, coûts par agent | Non | Oui : nominatif ou financier détaillé (RG-13) : refusé |

## 3. Gaps constatés
1. Aucun transport d'agrégats vers un téléphone : créé (message `tableau_direction` sur le canal existant).
2. Aucun profil de téléphone pour la Direction : créé (profil technique `pilotage`).
3. Les statistiques détaillées du hub « Pilotage & analyse » du poste (ventilations, séries, objectifs) ne sont PAS portables sans publier des données nouvelles : le mobile n'affiche que les agrégats de l'instantané. Une extension (ventilations non nominatives par mois) passe par l'ADR-0007 (schéma fermé) et une décision de la Direction.
4. Les validations des « décisions en attente » (demandes de prix, circuit d'achat, arbitrages) ne sont pas dans le message : seules les 15 familles `valFamilles` y sont.
5. Valider depuis le téléphone : voir 5.

## 4. Ce qui est livré

### Domaine (`packages/domaine`)
- `mob_direction.dart` : schéma FERMÉ du message (`mobValiderTableauDirection`, instantané revalidé par `ikValider`), construction pure (`mobConstruireTableauDirection`), cartes d'indicateurs (`mobCartesTableau`, `mobCartesPilotage`, chemins vérifiés contre le schéma du relais), formatage (« non disponible » jamais zéro), variation, fraîcheur, refus nommés `VALIDATION_AU_POSTE` et `TABLEAU_NON_RECU`.
- Geste réservé `consulter_tableau_mobile` (`gestes_reserves.dart`) : origine Direction et DAF. C'est lui qui dit quels rôles peuvent porter le profil. Aucun nom de rôle décidant n'est écrit ailleurs (cliquet `roles_en_dur_global_test`).
- Écrans `tableau-de-bord`, `pilotage`, `validations` reliés aux écrans du poste `m12-tableau-decisionnel`, `dash-direction`, `adm-validations` : le droit est celui de la matrice, relu à chaque affichage. Aucun autre rôle (soin, réception, comptable, caissier…) ne les voit (testé).
- `mobRefusAffectation` : profil `pilotage` ; la fonction doit détenir le geste réservé (matrice en force si fournie, sinon l'origine).

### Mère (`packages/sync_dart`)
- `PublicationIndicateurs.diffuserTableauDirection` : aux seuls appareils actifs de profil `pilotage` dont le rôle détient le geste (relu à CHAQUE diffusion : retirer le geste coupe la diffusion sans réappairage), au rythme du réglage d'intervalle existant (900 s par défaut), le message `tableau_direction` est publié sur le canal chiffré existant (table `sortie`, enveloppes AES-GCM). Les familles à valider suivent le rôle (`valReferentielsVisiblesPar` sur les fiches `rbac` de la mère). Un message non conforme ne part jamais.
- Le profil `pilotage` n'a la permission d'écrire AUCUNE collection (`autorise`).
- Le téléphone (`Mobile`) revérifie le message (schéma fermé), garde le précédent pour la comparaison, ignore un message plus ancien, efface le tout à la révocation. Commande locale `GET /tableau`.
- Le relais Laravel n'est PAS modifié : le profil et la fonction y sont une étiquette, il ne voit rien de plus.

### Mobile (`apps/mobile`)
- Profil `ProfilMobile.direction` ; accueil de la Direction à trois onglets (chacun suit un droit : un onglet dont le droit est retiré disparaît à chaud) : « Tableau de bord décisionnel », « Pilotage & analyse », « Validations en attente ».
- Chaque écran affiche la DATE d'établissement (« Établi le … (il y a 12 min) ») et signale un tableau ancien ; il se met à jour à l'arrivée d'un message (actualisation au retour du réseau, la donnée reste lisible hors ligne) ; une donnée de démonstration est dite.
- Validations : liste en LECTURE, avec le renvoi nommé « à valider au poste ». Aucune commande de validation n'existe sur le téléphone (commande interdite = absente).

### Console de la mère (poste)
Le code d'appairage d'un mobile propose le profil « Direction (consultation) » et le rôle (identifiants des rôles qui détiennent le geste).

## 5. Pourquoi la validation est en lecture seule
Valider un élément est un geste RÉSERVÉ qui engage un professionnel nommé (rôle, motif obligatoire pour les champs chiffrés, contrôles propres à chaque famille, ligne de journal RG-12). Le seul chemin existant du « dépôt » (`validationsDeposees`) part d'un poste qui détient le magasin complet pour rejouer ces contrôles ; le téléphone de la Direction ne détient ni les fiches ni l'identité de session du poste, et lui donner le droit d'écrire une collection de validation élargirait la surface de ce profil. Décision d'ingénierie : lecture seule avec renvoi « à valider au poste ». Pour l'ouvrir plus tard : (a) accorder au profil `pilotage` la seule collection `validationsDeposees`, (b) faire pousser par le téléphone un dépôt `{famille, id, motif}` que la mère applique avec `valDeposer`/`ServiceValidationsDeposees` sous le rôle FIXÉ par le code d'appairage (jamais celui déclaré par le téléphone), (c) afficher « transmise à la mère, en attente » jusqu'au verdict. Ce n'est pas fait ici.

## 6. Limites et non vérifié
- Le build Android release (clé de signature) n'a pas été lancé ; validation par tests et `flutter analyze`.
- Les écrans n'ont pas été vus sur un téléphone réel ; pas de capture.
- Le test de bout en bout par un relais réel (banc `banc:cible`) n'a pas été étendu : le transport est prouvé par `packages/sync_dart/test/tableau_direction_test.dart` (mère, message, réception) sans relais.
- Les libellés de rôle de la console de la mère affichent l'identifiant du rôle (les libellés de la matrice ne sont pas disponibles au dialogue d'appairage).
- Le rôle de l'affectation est contrôlé par l'origine du geste à l'émission du code ; la diffusion, elle, relit la matrice en force.
- Le message part même si l'interrupteur « publier les indicateurs au relais » est fermé : cet interrupteur gouverne le flux EN CLAIR vers le relais, pas le canal chiffré des téléphones. À confirmer par la Direction.

## 7. Décisions à prendre par la Direction
1. Ouvrir la validation depuis le téléphone (voie décrite en 5) ou la garder au poste ?
2. Publier aux téléphones de la Direction des ventilations non nominatives supplémentaires (par mois, par service) ? Cela demande de compléter l'ADR-0007.
3. Les téléphones de la Direction doivent-ils suivre l'interrupteur de publication ?
4. Accorder le geste `consulter_tableau_mobile` à d'autres rôles (Directeur Médical, Comptable) ?
