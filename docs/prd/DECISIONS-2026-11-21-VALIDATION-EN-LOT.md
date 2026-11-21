# Décisions du 21/11/2026 : aucun prix provisoire dans le jeu livré, et validation en lot

| # | Décision de la Direction (21/11/2026) | Application |
|---|---|---|
| L1 | « Aucun prix provisoire ne doit rester en dur dans le code : le poste démarre SANS aucun prix, la clinique saisit sa grille, rien d'hérité ne reste dans le code ni dans le jeu. » | Le jeu livré (`apps/poste/assets/donnees/jeu`) garde le référentiel des prestations (codes, libellés, familles, secteurs, codes de grille, couverture assurable) et ne porte aucun prix ni aucune version de prix : `versionsTarif` est vide, `actes`, `analyses`, `catalogueTarifs`, `tarifs` et les types de chambre n'ont ni `prix*`, ni `tarif`, ni `tarifProvisoire`, ni source « héritée ». Le jeu est engendré : la dernière étape du générateur (`tool/jeu_baguidi/sans_prix.dart`) retire les prix. |
| L2 | « Les écrans affichent « à valider », jamais zéro. » | Sans prix en vigueur, les écrans disent « à valider » ou « Sans prix en vigueur » ; la facturation refuse la ligne (`TARIF_A_VALIDER`). Les prestations se tarifent par « Tarifer », « Proposer un changement » ou l'import. |
| L3 | Les pièces émises (factures, consultations, prescriptions, ventes, créances) gardent leurs montants. | Un prix ne se réécrit pas : l'équilibre comptable (RG-10) du jeu est celui des pièces, inchangé. Les prix d'achat et de vente des produits du stock ne sont pas touchés (autre registre). |
| L4 | « Et pouvoir TOUS les valider » : une commande « Valider les prix provisoires » dans « Tarifs et prix », pour les prix qui deviennent provisoires plus tard (import d'une grille, migration, saisie). | Voir ci-dessous. |

## Dérogation à la règle « un geste = un élément »

Jusqu'ici, valider un prix provisoire était un geste sur UN prix (« Valider le prix provisoire », 20/11/2026). La Direction a demandé expressément de pouvoir les valider tous d'un coup : c'est une **dérogation consciente** à « un geste = un élément », limitée à ce seul geste.

Ce que fait la commande : une modale montre le tableau des prix provisoires en vigueur (code, prestation, prix non assuré et assuré, secteur) avec une case par ligne, « Tout cocher » et « Tout décocher » (rien n'est coché au départ). Elle exige un motif, et le secteur quand une ligne cochée n'en a pas. Elle applique ensuite, à chaque ligne cochée, **la même décision unitaire** que « Valider le prix provisoire » (la proposition confirmée en l'état, `confirmerProvisoire`, par le moteur des prix). Un récapitulatif dit combien de prix sont validés, combien sont refusés, et pourquoi.

Garde-fous (tous testés) :

1. **Geste réservé** : « décider un prix » (`tarif_decider`), le même que la décision unitaire. Sans lui, la commande est absente de l'écran (pas grisée) et le domaine refuse (`VALIDATION_RESERVEE`). Un poste fileul dépose une demande par prix, que la mère applique.
2. **Motif obligatoire** (`MOTIF_REQUIS`), écrit sur chacune des versions ; **secteur obligatoire** par ligne quand il manque (`SECTEUR_REQUIS`, refusé avant toute écriture) ; **sélection non vide** (`LOT_VIDE`).
3. **Journal par ligne** : une version (la version 1 provisoire reste lisible, la nouvelle la remplace à la date du jour) et une ligne de journal PAR prix, plus une ligne de journal qui résume le lot. Rien n'est écrasé.
4. **Annulation par version** : chaque prix validé est une version distincte ; la corriger ou la remplacer passe par le circuit ordinaire (« Proposer un changement », Oui ou Non), jamais par un retour en arrière global.
5. **Aucune écriture à côté du moteur** : le lot est une boucle sur la décision unitaire (`TarifsPoste.proposer`) ; chaque contrôle du moteur (usage par une pièce, date, proposition en attente) est refait pour chaque ligne.
6. **Refus nommé par ligne**, sans arrêter les autres : le récapitulatif liste la ligne, le code du refus, son motif et le geste qui corrige.
7. **Les autres gestes restent unitaires** : « Oui à tout » (propositions) garde sa comparaison obligatoire et son seuil ; aucune autre validation en lot n'est ouverte par cette décision.

## Gardes complémentaires

- Un poste dont le référentiel de prestations existe mais sans aucune version de prix compte comme « référentiel présent » : les fiches de lecture (`actes`, `analyses`, catalogue) ne se modifient pas à la main (`tarGardeLecture`), un prix ne s'écrit qu'à l'écran « Tarifs et prix ».
- Un cliquet de contrôle (`packages/domaine/test/tarifs_sans_prix_livre_test.dart`) échoue si un prix hérité réapparaît dans le jeu livré.
