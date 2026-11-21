# Inventaire des références « draf1 » / « draft » dans les textes affichés

Décision de la Direction (21/11/2026) : supprimer sur tous les écrans les renvois à un document de cadrage interne (« draf1 §23 », « (draft 3) »…).

Recherche : `draf` (insensible à la casse) dans `apps/poste/lib`, `packages/*/lib`, `apps/mobile/lib`, `apps/web/app`, `apps/web/resources`, `apps/poste/assets/**` (jeu compris), `packages/*/data`, jeux de test. Le mot anglais « draft » (brouillon) dans du code, des noms de variables ou des clés techniques : aucun cas trouvé hors ceux ci-dessous.

| Fichier | Ligne | Avant | Après | Catégorie |
|---|---|---|---|---|
| `apps/poste/lib/modules/cfg/cfb_regles.dart` | 26 | « …est reliée à sa source (draf1 §23). Une nouvelle note de service… » | « …est reliée à sa source. Une nouvelle note de service… » | AFFICHÉ (bandeau de « Règles métier versionnées ») : corrigé |
| `packages/domaine/lib/src/rapports/rap_regles.dart` | 469 | `/// … (CDCT §21 + draf1 « Bibliothèque des États »)` | inchangé | commentaire : conservé |
| `docs/architecture/ARCHITECTURE-CIBLE.md`, `docs/architecture/AUDIT-don-de-sang-et-donneurs.md`, `docs/prd/PRD-replique-baguidi.md` | — | mentions de « draf » | inchangées | doc : conservé (jamais affiché) |

Aucune occurrence dans les données du jeu, `apps/poste/assets/donnees`, `packages/*/data`, le mobile ni le relais.

## Garde-fou

`packages/domaine/test/draft_non_affiche_test.dart` : échoue si une chaîne de code (hors commentaires) ou une donnée livrée contient `draf` + chiffre, `(draft`, `draf` seul ou `draft` + numéro ; le détecteur est testé sur des exemples fautifs.

## Autres références internes visibles du même genre (signalées, NON modifiées)

| Fichier | Ligne | Texte | Remarque |
|---|---|---|---|
| `apps/poste/lib/modules/m1/documents.dart` et `apps/poste/assets/donnees/ecrans-descriptions.json` (l. 450) | 525 / 450 | « …un seul point d’entrée du dossier (Bug 1). » | « Bug 1 » affiché (texte issu de la maquette) |
| `packages/domaine/lib/src/securite/sec_sessions.dart` | 207 | « Quinze minutes retenues au poste (A5) » | renvoi interne « (A5) » affiché |
| `packages/domaine/lib/src/parametres/definitions.dart` | 301 | « Usage de la clinique repris de la maquette (vague 21)… » | « vague 21 » affiché dans la source d'un paramètre |
| `packages/domaine/lib/src/parametres/definitions.dart` | 86, 97, 119, 710, 764, 804 | « …(docs/prd/DECISIONS-16-11-ASSISTANT-AI-AK.md, §11) » | chemin de document et § affichés dans la source d'un paramètre |
| `apps/poste/lib/modules/mere/mrb_cle.dart` 39, `mrb_sauvegardes.dart` 155, `mrb_source.dart` 271 et 273 | — | « (spec §12) », « Procédure (spec §10) » | renvois à une spécification interne, affichés |
| `apps/poste/lib/modules/pil/pil_clinique.dart` | 404 | « Rapport officiel maternité du 27/08/2026 — §5.3 » | source documentaire datée : probablement voulue |
| `packages/domaine/lib/src/maternite/mat_donnees.dart` | 219 | « Rapport maternité 27/08/2026 — Module C et §5.4 » | idem |
| `apps/poste/lib/modules/auth/acc_support.dart` 78 ; `definitions.dart` 846 | — | mentions du « cahier des charges » dans des textes d’aide | « Valeur du cahier des charges » en toutes lettres : non trouvée ; mentions simples à juger |
