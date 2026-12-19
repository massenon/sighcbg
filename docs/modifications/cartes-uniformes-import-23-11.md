# Cartes uniformes et page d'importation (Direction, 23/11/2026)

## Composants (une source, jamais deux)
- `CarteAccesSigh` (`apps/poste/lib/kit/carte.dart`) : carte d'accès commune (pastille icône, titre, description, pied facultatif, flèche). Titre 2 lignes au plus, description 2 lignes au plus, pied 1 ligne, tout est coupé par « … ». Utilisée par les hubs et « Paramètres système » (`ecran_hub.dart`, fonction `carteDuHub`), les modules de l'aide (`acc_support.dart`) et l'accueil de l'importation (`imp_ecrans.dart`). Les deux anciennes cartes `_CarteModule` sont supprimées.
- `RangeesEgalesSigh` : grille unique ; toutes les cartes d'une rangée ont la hauteur de la plus haute (`IntrinsicHeight`). Utilisée aussi par `KpiGrilleSigh`.
- `KpiSigh` : libellé, valeur et sous-texte sur une seule ligne, coupés par « … ».

## Page « Jeux d'import et historique des lots » (imp-accueil)
- Retirés des cartes : « Source : … », « Écrit dans : … », « Dernier lot / Aucun lot à ce jour » (ils restent dans l'écran du jeu et dans l'historique), et le bouton « Ouvrir » (la carte entière ouvre, flèche à droite, comme les hubs). Le statut « Supporté » reste en badge.
- Badge « Validé (…) » / « Proposition à valider » : il vient de la validation d'un jeu dont les valeurs n'ont pas de source officielle (moteur commun `ValidationPoste`, famille `jeux_import`, cas du catalogue des analyses, valeurs de laboratoire). Ce n'est pas un doublon, c'est la règle « une valeur sans source officielle est dite à valider » : elle est conservée, mais déplacée dans l'écran du jeu (note, bouton de validation, badge de validation, indicateur « Statut du jeu »), plus sur la carte. Le titre ne s'écrase plus lettre par lettre.
- « IMP » retiré du libellé du lien du ruban et de l'en-tête : adaptation `DonneesNavigation.adapterManifesteJson` (`libellesEcrans`/`libellesRuban` = « Importation de données »).

## Écarts voulus déclarés
`parite_ecrans_test.dart` (`_retiresParDecision['imp-accueil']` : « ouvrir »), `adaptations_navigation_test.dart`, `imp_ecrans_test.dart` (accueil du module).

## Gardes
`apps/poste/test/cartes_uniformes_test.dart` : deux lignes au plus, hauteurs égales par rangée, aucun débordement (texte très long), pour `CarteAccesSigh` et `KpiSigh`.
