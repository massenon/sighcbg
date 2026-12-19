# Textes « draft » supprimés et libellé « Validation de la paie » (21/11/2026)

## Mission 1 : références « draf1 » / « draft »
- `apps/poste/lib/modules/cfg/cfb_regles.dart` : bandeau de « Règles métier versionnées », « (draf1 §23) » retiré ; la phrase reste correcte.
- `packages/domaine/test/draft_non_affiche_test.dart` : cliquet (chaînes de code hors commentaires, vues du relais, données livrées, jeux de test) ; le détecteur est testé sur des exemples fautifs et laisse passer le mot « draft » du code.
- `docs/modifications/inventaire-draft.md` : inventaire (une seule occurrence affichée ; un commentaire et trois documents conservés) et références internes voisines SIGNALÉES, non modifiées (« Bug 1 », « (A5) », « vague 21 », « §NN » de spécifications, chemins de documents).
- Aucune donnée du jeu, du manifeste ni des vecteurs ne contenait l'ancien texte : aucun test de parité à adapter pour cette mission.

## Mission 2 : « Validation de la paie »
- `apps/poste/lib/core/donnees_navigation.dart` : `adapterManifesteJson` renomme le libellé de `m11-validation` (« Validation Direction » devient « Validation de la paie »), idempotent ; le manifeste de la maquette n'est pas modifié. Le titre de l'écran et `ecrans-descriptions.json` disaient déjà « Validation de la paie ».
- `apps/poste/lib/modules/m11/pai_tableau_bord.dart` : accès rapide du tableau de bord paie renommé (écart voulu).
- Tests : `adaptations_navigation_test.dart` (nouveau test : libellé adapté, manifeste d'origine inchangé, entrée du ruban RH) ; `m11_calcul_test.dart` (attente de l'accès rapide, ÉCART VOULU 21/11/2026).
- Non modifiés (restent ceux de la maquette, donc « Validation Direction ») : `docs/architecture/ecrans/m11-validation.json` (`libelleManifeste`, `fil`), `plan-du-site.json`, `packages/domaine/test/vecteurs/acces.json`, `manifeste.json`, `parite.json`, fixtures du jeu. Les tests qui les lisent ne comparent pas ces libellés d'écran avec l'affichage.

## Tests passés
Domaine : `draft_non_affiche_test` (3). Poste : `adaptations_navigation_test`, `m11_calcul_test`, `m11_parite_test`, `parite_hubs_test`, `acces_test` (groupe plan-du-site), `cfb_parite_test` / `cfg_regles_test` (regles).

## Limites
- Non vérifié à l'écran : fil d'Ariane et recherche globale lisent le libellé du manifeste adapté (test sur le manifeste et le ruban seulement). `parite_ecrans_test`, `cfg_parite_test` et la suite complète du poste non lancés.
- Le plan du site dessiné lit ses libellés d'écran du manifeste adapté ; les vecteurs du plan (maquette) gardent l'ancien libellé.
