# Rangées de compteurs, bords alignés, légendes de figure (25/11/2026)

Source : `docs/prd/DECISIONS-2026-11-21.md`, section « Demandes du 25/11/2026 (suite : mentions NS, KPI, manuels) », lignes « KPI (image 182) » et « Manuels administrateur et utilisateur ». Capture : `docs/modifications/captures-direction-2026-11-24/image-182-kpi-hauteurs.png`. Branche `tr-t65`.

## 1. Rangées de compteurs (image 182)

**Constat.** Écran « Synchronisation » de la mère sans service : le bandeau jaune « Le service de la mère ne propose pas cet état… » collé à la rangée (écart 0 px), et la 4e carte (« Version du protocole », avec un sous-texte) plus haute que les trois autres.

**Cause racine.** Le kit avait déjà la bonne grille (`KpiGrilleSigh` → `RangeesEgalesSigh` : `IntrinsicHeight` + `Row` étirée, toutes les cartes d'une rangée à la hauteur de la plus haute). Mais la console de la mère utilisait deux grilles à elle, `grilleKpi` (`mra_commun.dart`, espace 16) et `mrbGrilleKpi` (`mrb_commun.dart`, espace 12), faites d'une `Wrap` de cartes à largeur fixe : chaque carte prenait sa hauteur propre. Elles servaient à 13 écrans (Supervision, Synchronisation, Appareils et appairage, Demandes d'accès, Conflits, Journal des opérations, Sauvegardes, Indicateurs publiés, Relais, Synchronisation côté fileul, Tableau du relais…).

**Correction (dans le kit).**
- `KpiGrilleSigh` reçoit l'option `selonNombre` (autant de colonnes que de compteurs, quatre au plus, dès 1024 px ; deux dès 640 px ; une en dessous) et accepte tout widget carte. Les deux grilles de la mère délèguent maintenant à `KpiGrilleSigh` : même hauteur dans la rangée, espace 12 partout (la console avait 16).
- Jetons d'espacement `EspaceSigh` (`apps/poste/lib/kit/carte.dart`) : 8, 12, 16, 20, 24 (échelle de la maquette). Un écart entre deux blocs empilés est l'un d'eux, jamais 0.
- Écran Synchronisation : bandeau séparé de la rangée par `EspaceSigh.s3` (12 px), colonne étirée (bords alignés).
- Inchangé : le sous-texte d'une carte reste sur une ligne coupée par « … » (règle du 23/11) ; libellé sur une ligne ; valeurs à la même ligne de base dans une rangée (même marge, même libellé d'une ligne).

## 2. Test de cohérence et écrans contrôlés

`apps/poste/test/kpi_rangees_test.dart` monte chaque écran dans la coque réelle (1440 × 900, jeu de démonstration ; la mère montée SANS service, réponses 503 : compteurs « non disponible » avec leurs sous-textes) et mesure :
- dans chaque rangée de compteurs, des hauteurs égales à 0,5 px près ;
- l'écart vertical entre la rangée et le bloc qui la précède (bandeau, rangée, carte, barre d'onglets) : un jeton de `EspaceSigh.rythme` ;
- sur la console de la mère, les bords gauche et droit des blocs de premier niveau (bandeaux, cartes, rangées) : un décalage de 0,5 à 48 px est un écart ;
- dans l'assistant « Configurations à faire avant l'utilisation » : étapes au même bord gauche et droit que la progression, écart entre étapes au rythme du kit.

Deux essais du kit vérifient la mesure elle-même : rangée « non disponible » avec un sous-texte très long (hauteurs égales, valeurs alignées), et l'ancienne disposition (bandeau collé) refusée.

**Rangées de compteurs (50 écrans).** Console de la mère : Supervision, Synchronisation, Appareils et appairage, Demandes d'accès, Conflits et doublons, « À traiter » consolidé, Journal des opérations, Sauvegardes et restauration, Indicateurs publiés, Relais en ligne, Service et démarrage, Base de données, Planificateur ; relais : Tableau. Tableaux de bord par rôle : médecin, infirmier, pharmacien, laborantin, stock, caissier, comptable, RH, réception, sage-femme, surveillant, responsable assurance, chirurgien. Pilotage : Direction, DA, administrateur, tableau croisé, Statistiques RH, tableau décisionnel. RH, paie, finances, logistique : tableau de bord RH, statistiques de présence, tableau de bord de la paie, de la comptabilité, de la facturation, des assurances, du stock, alertes de stock, commandes. Soins et hospitalisation : Mon service (poste de soins), Plan des lits, Admissions, Soins, statistiques d'hospitalisation, du laboratoire, de la maternité. Système : Utilisateurs, Système.

**Bords alignés (33 écrans + l'assistant).** Les 28 écrans du domaine « Poste mère » (de Supervision à Reprise d'un poste) et les 5 écrans du relais vus par la mère.

**Non montés.** « Synchronisation » côté fileul, « Passerelle SMS » et « Appareils » du relais ne dessinent aucune rangée sans service : la première passe par la même grille (`mrbGrilleKpi`), donc par le même composant contrôlé.

**Résultat.** Seul écart trouvé et corrigé : le bandeau collé de l'écran Synchronisation (0 px). Les hauteurs inégales venaient des deux grilles de la mère, corrigées à la racine ; aucun autre écran n'avait de bord décalé.

## 3. Légendes de figure des manuels

**Constat de la Direction.** « Figure 2.1 · L'écran Installation du poste d'un poste neuf » coupée un mot par ligne.

**Ce qui a été mesuré.** Dans les PDF livrés (manuel administrateur, page 21), cette légende tient sur une ligne (288 pt), comme les autres légendes qui citent un « poste neuf » dans les 16 PDF du dossier (figures 2.66 et 2.95). Le défaut ne se reproduit donc pas avec le Chromium de l'atelier. La cause probable est une largeur « au contenu » : une figure placée dans un conteneur flexible, un bloc en ligne ou une cellule de tableau se resserre sur le mot le plus long de sa légende, l'image ayant une largeur en pourcentage.

**Correction (tous les manuels : administrateur, utilisateur, catalogue, profils, guide).**
- `docs/manuels/src/commun/manuel.css` : la légende est un bloc qui prend toute la largeur de sa figure, donc de l'image (`display: block`, `white-space: normal`, aucune coupure dans les mots, alignée à gauche ; centrée pour un schéma et pour le catalogue). Une figure d'une rangée `.paire` garde sa largeur de téléphone ou partage la rangée, jamais la largeur d'un mot.
- Numéro « Figure c.n · » en gras engendré par compteur dans tous les manuels (le manuel administrateur garde sa numérotation, annexes en lettres : les règles communes sont en `:where()`, sans spécificité). Les figures du catalogue des écrans ne sont pas numérotées.
- `docs/manuels/generer.mjs` : garde-fou au premier rendu. Chaque légende est mesurée (largeur rapportée à celle de son image, nombre de lignes) ; la console dit « Légendes de figure : N mesurée(s), M sur plus de deux lignes » et nomme toute légende plus étroite que son image ou à moins de trois mots par ligne.

**Contrôle par rendu (Playwright, chapitre de test, PDF non régénérés).**
- Chapitre « Poste mère et installation » du manuel administrateur seul : 138 légendes mesurées, aucune étroite, une sur plus de deux lignes ; pages 3, 5, 6, 7, 8 et 10 rendues en image : légende sous l'image, sur sa largeur, une à deux lignes, numéro en gras.
- Chapitres 1 et 2 du manuel utilisateur : 5 légendes, numérotées 2.1 à 2.5, une ligne chacune.
- Cas difficiles (figures dans une `.paire` sans classe téléphone, paire de téléphones, figure dans un conteneur flexible) : légendes à la largeur de leur image, trois à quatre lignes pour une phrase de 25 mots dans une demi-colonne, jamais un mot par ligne.

Les PDF (`Manuel-administrateur-SIGH-CBG.pdf`, `Manuel-utilisateur-SIGH-CBG.pdf`, profils, guide) seront régénérés à l'état final.

## 4. Cliquets

`controle-identite` : 0. `inventaire-en-dur --cliquet` (familles A à H, plafonds inchangés) : conforme. `roles_en_dur_global_test`, `gestes_reserves_test` (domaine) : verts. Poste, un fichier à la fois : voir le journal de la branche.

## Limites

- Les écrans de la mère sont contrôlés SANS service (état « non disponible ») : une mère qui répond affiche les mêmes grilles, mais des valeurs plus longues n'ont pas été mesurées écran par écran.
- La mesure des bords ne regarde que les bandeaux, cartes et rangées de premier niveau ; un tableau hors carte n'est pas mesuré.
- Le défaut de légende signalé n'a pas été reproduit : la correction supprime ses causes connues et le garde-fou de `generer.mjs` le nommera s'il réapparaît.
