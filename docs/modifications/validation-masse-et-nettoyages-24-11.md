# Validation en masse et nettoyages (24/11/2026)

Demandes de la Direction du 24/11/2026 (`docs/prd/DECISIONS-2026-11-21.md`, section « Demandes du 24/11/2026 »), captures 127 à 133.

## 1. Validation en masse de la numérotation des pièces

Écran « Paramètres fiscaux (IFU / RCCM) » (`cfg-fiscalite`, carte « Numérotation des pièces », `cfb_numerotation.dart`).

- Un seul bouton **« Valider toute la numérotation »** (clé `cfb:numerotation:valider-tout`). Il est ABSENT sans le geste réservé `numerotation_modifier` et quand aucune série n'est « à valider ».
- Geste : `ServiceValidationsDeposees.validerSeriesEnMasse`. Pour chaque série « à valider », il écrit UNE version datée d'aujourd'hui qui reprend le format tel quel (motif « Validation en masse de la numérotation »), journalisée (RG-12), avec le même contrôle que `modifierSerie` (le geste unitaire n'est pas modifié). Une ligne de synthèse s'ajoute au journal.
- Refus : sans le geste, UN refus nommé (`NUMEROTATION_RESERVEE`) pour tout le lot, rien d'écrit. Une série incomplète ou invalide (`FORMAT_INVALIDE`) ou déjà versionnée à cette date (`VERSION_EXISTANTE`) est refusée nommément (code, motif, geste) : rien n'est écrit pour elle, elle reste « à valider », les autres sont validées. L'écran liste les lignes refusées.
- Idempotent : une série arrêtée, ou dont la validation attend déjà la mère, n'est pas retraitée. Sur un fileul rattaché, chaque validation est DÉPOSÉE à la mère (famille R).
- Le bouton « Modifier » de la ligne reste : c'est l'édition d'un format (nouvelle version, motif, date d'effet), pas une validation. La validation ligne par ligne n'existait que comme enregistrement d'un format inchangé par cette modale ; le bouton de masse la remplace.

## 2. Autres écrans

Fait : `ValidationPoste.validerEnMasse` / `boutonMasse` (kit `validation_poste.dart`) répètent le geste unitaire du moteur de validation commun (même rôle de session, mêmes refus nommés par ligne, une ligne de journal par élément plus une synthèse, dépôt à la mère sur un fileul). Le bouton « Tout valider (N) » est posé dans les trois tableaux génériques à validation (`cfa_commun`, `mat_crud`, `stock_crud`) : il couvre tous les écrans qui déclarent `validation:` (imagerie, modèles de messages et de badges, variables et unités de laboratoire, valorisation des produits, etc.). Absent hors des rôles de la famille et quand rien n'attend.

Déjà en masse, rien à faire : prix provisoires (`cft:valider-lot`), identité légale et obligations (« Valider les obligations » valide la configuration entière).

Écarté, avec la raison :
- **Validation des résultats d'analyses, GED, qualité** (`qual_validations`, `ged_workflow`) : jamais en masse, décision de doctrine (geste humain porté à son poste, responsabilité personnelle).
- **Barème AIB** (`cfg_validations_aib`) : un taux sans arrêté officiel ne se valide pas en bloc (D1, D8) ; une version à la fois.
- **Paiements d'échéances, écritures, paie, inventaire, transferts, reprise de stock** : ce sont des actes comptables ou de stock, pas des validations de référentiel ; la comptabilité de chaque pièce reste unitaire (RG-10).
- **Natures de facture, règles de répartition, référentiels d'import** : aucune validation « à valider » dans le code actuel, rien à regrouper.
- **Assistant de première installation** : ses étapes se valident une à une (geste humain par étape) ; ses éléments « à valider » sont ceux des référentiels ci-dessus.

## 3. Textes retirés

- Aide du champ « Secret de la mère » (`ins_modale.dart`) : « dans le fichier .env du relais » retiré.
- Les 4 bandeaux des images 128 à 131 supprimés du poste (`mecef/ecrans.dart`) : « Boîtier physique : ELTRADE CC300… », « Le boîtier … est à la fois le MECeF et l'imprimante de caisse… » (carte imprimante et carte du boîtier), « Ce réglage DÉCRIT l'appareil… ». Le getter `mentionIntegree` du domaine est supprimé. Le manuel utilisateur, le manuel administrateur et `docs/architecture/ecrans/mecef-config.json` ne les reprennent plus. Les PDF des manuels se régénèrent par `docs/manuels/generer.mjs` (non relancé ici).
- Le cliquet `messages_supprimes_test` porte ces textes (`_supprimesLe24112026`). Les textes des images 127 et 132/133 relèvent d'autres lots.

## 4. Corrections du pilotage

- **Comptes utilisateurs du tableau de bord (`dash-admin`)** : le compteur comptait les agents du personnel (0 sur un jeu vide). Il compte désormais les comptes réels de la collection `utilisateurs` (`pilAdmin(comptesUtilisateurs:)`, écran écouté sur cette collection). Tests : `pilotage_test.dart` (deux comptes, aucun agent : 2).
- **Double facteur de l'administrateur d'amorçage** : la règle est celle du geste réservé « Double facteur imposé au rôle » (`secDoubleFacteurExige`), déjà utilisée par « Sécurité des comptes ». Choix : le double facteur est EXIGÉ pour ces rôles et signalé **« À activer »** (badge d'attention) tant qu'il n'est pas activé, sur les deux écrans (Utilisateurs et Sécurité des comptes, qui disait « Manquant »). Le texte de l'écran Utilisateurs dit la vérité : la commande d'activation est « Modifier le compte › Authentification à deux facteurs ». La connexion n'est jamais bloquée (le second facteur n'est pas encore vérifié à l'entrée, et le compte d'amorçage doit pouvoir entrer pour l'activer). « Non requis » ne s'affiche plus que pour les rôles non concernés.
- **Avatar d'un compte sans agent** : le nom affiché est l'identifiant du compte (jamais l'agent de démonstration d'un autre) et `initialesDe` en tire les initiales (« admin.essai » : AE). Test : `validation_masse_test.dart`.

## Limites

Rien n'a été essayé à l'écran réel ; tests ciblés seulement (suite complète du poste non lancée). Les PDF des manuels ne sont pas régénérés.
