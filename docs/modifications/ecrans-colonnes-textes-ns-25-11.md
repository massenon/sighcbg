# Écrans : colonnes d'appairage, textes d'aide, Grand Stock, mentions NS (25/11/2026)

Demandes de la Direction du 25/11/2026 (`docs/prd/DECISIONS-2026-11-21.md`, sections « Demandes du 25/11/2026 » et « suite : mentions NS, KPI, manuels » ; images 171 à 179 et 181). Branche `tr-t63`.

## 1. Tableau « Appareils et appairage » (image 171)

- Colonnes affichées par défaut : Appareil, Type, Utilisateur système, Profil et fonction, État, Dernier échange, Retard.
- Colonnes secondaires masquées à l'ouverture, toujours au menu « Colonnes » : Code émis le, Appairé le, Première connexion, Mot de passe défini, Échéance ou motif, Chemin, Horloge, Version (`mraAppareilsColonnesSecondaires`, `apps/poste/lib/modules/mere/mra_supervision.dart`).
- Le choix du menu survit à l'actualisation : l'écran garde les colonnes masquées et les rend au tableau (nouveau rappel `alChangerColonnes` de `TableauSigh`, `apps/poste/lib/kit/tableau.dart`, relayé par `tableauMra`).
- Le motif d'un code annulé ou d'une révocation reste lisible sous le badge d'état (« Motif : … »), même colonne « Échéance ou motif » masquée : c'est un refus nommé. L'export de la colonne État le reprend.
- Test : `mra_ecrans_test.dart`, « 25/11/2026 (image 171) ».

## 2. Textes d'aide retirés (images 172 à 176)

Dialogues « Appairer un poste », « Appairer un mobile » et « Modifier » (`mra_affectation.dart`) et ancienne console (`apps/poste/lib/mere/console.dart`) :

- « Le code d'appairage est ATTRIBUÉ à cet utilisateur… Liste : comptes actifs… » (poste et mobile) ;
- « Le service est fixé par ce code… » ; « La fonction est fixée par ce code… » ; « Le profil est fixé par ce code… ».

De même nature, retirés aussi : l'aide du rôle de la Direction sur le téléphone (« Le téléphone CONSULTE le tableau de bord… ») et celle du rôle accordé d'une demande d'accès (« Le rôle souhaité est proposé ; vous pouvez en accorder un autre. Liste lue de la matrice des droits. »).

Gardés : les bornes de la durée de validité (« Entier de … à … minutes »), les formats d'aide du SMS d'essai, « Exigée pour un rôle à privilèges élevés » (condition d'un champ), les messages d'état et les refus nommés.

## 3. Importation du Grand Stock (image 178)

Écart constaté : sans article repris, l'état vide des trois onglets flottait sur le fond de page, alors que le contenu d'un onglet est une carte (un tableau est une carte). Correction (`apps/poste/lib/modules/m6/flux_reprise.dart`) : le même composant `VideSigh` posé dans une `CarteSigh` pour « Articles repris », « Points à traiter » et « Rapprochement au catalogue tarifaire » ; l'indice long de l'import est remplacé par une phrase d'état : « Le fichier d'inventaire n'a pas encore été importé. ». Test : `m6_flux_test.dart` (« build sans jeu »).

## 4. Mentions de note de service (images 179 et 181)

La ligne « Sanction NS 131 » du tiroir de calcul et du bulletin de paie devient « Sanction » (le taux suit). Plus aucune mention « — NS 131/07/DM/DA/CBG/2026 », « (NS 131) », « (NS 132) », « (NS 145) », « NS n° 132/… » sur un écran : titres d'écran (« Évaluations mensuelles », « Primes diverses »), menu et navigation (« Évaluations », « Primes », « Secteurs de la clinique »), onglets (« Barème d'évaluation », « Primes », « Secteurs »), titres de tableau et de modale, sous-titres, notes, indices de compteurs (texte seul), états vides, registres de notes de service (la colonne « Référence » est retirée, l'objet identifie la note).

- La donnée de base reste : `rhbNs131Reference`, `rhbNs132Reference`, `admNs131/132`, `cfbNs131/132`, `CfaNs145`, sources des barèmes et régimes au jeu.
- Une source affichée passe par `sansMentionNoteService` (`packages/domaine/lib/src/rh/rhb_regles.dart`) : la référence est retirée, une référence seule devient « Note de service ».
- Libellés engendrés (manifeste, rubriques, descriptions d'écran, parité) corrigés à la main dans toutes leurs copies, comme pour les renommages précédents (`prototype_html/` absent du dépôt) ; les vecteurs du domaine qui portaient ces libellés suivent.
- Manuels sources (`docs/manuels/src`) corrigés ; PDF **non régénérés**.

### Signalés, non modifiés (pièces imprimées ou journal)

| Où | Mention | Motif |
|---|---|---|
| `rhb_evaluations.dart` : fiche d'évaluation imprimée (« Référence barème »), note de service imprimée (« N/Réf. », « Référence ») | NS 131/07/DM/DA/CBG/2026 | Pièce réglementaire : la référence de la note fonde la retenue |
| `rhb_sanctions.dart` : notification de sanction imprimée | « en application du barème NS 131/07/… » | Idem |
| `rhb_primes.dart` : note de service des primes et état des primes imprimés | NS n° 132/07/DM/DA/CBG/2026 | Idem |
| `cfa_organisation.dart` : répartition des secteurs imprimée | NS 145/08/DA/CBG/2026 | Idem |
| `rhb_evaluations.dart`, `cfb_systeme.dart` : actions du journal | NS 131 | Donnée d'audit, pas un écran |

~~À trancher par la Direction : garder ou retirer la référence sur ces pièces imprimées.~~ Tranché le 25/11/2026 : RETIRER la référence de toutes les pièces imprimées (la donnée de base reste) ; fait sur `tr-t71`, voir `validations-fiches-ns-grille-riche-25-11.md`.

## 5. Garde-fous

- `messages_supprimes_test.dart` : liste du 25/11/2026 (textes d'aide, mentions, indice du Grand Stock) et un test qui refuse toute mention « NS 1xx » ou « (NS » dans un littéral de `lib/`, et tout usage brut d'une référence de note hors des pièces imprimées et du journal (liste fermée par fichier).
- Non traité ici : l'alignement des cartes KPI (`tr-t65`), les modales d'édition et l'éditeur riche (`tr-t64`), la régénération des PDF des manuels.
