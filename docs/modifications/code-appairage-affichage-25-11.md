# Code d'appairage émis mais jamais affiché (essai piloté du 25/11/2026)

Constat (bloquant, `docs/prd/DECISIONS-2026-11-21.md`, « Constats de l'essai piloté du 25/11/2026 ») : console de la mère, « Appareils et appairage », « Appairer un mobile » puis « Générer le code ». La fenêtre de saisie se ferme, la ligne passe à « Code émis (expire …) », « Codes en attente » augmente, la cloche annonce le code émis, mais la fenêtre qui doit afficher le code (code, clé, Copier, Imprimer) ne s'ouvre jamais. Le service de la mère émet pourtant le code (`POST /admin/code-mobile`).

## Cause racine

`_appairer`, `_regenerer` et la réattribution (`mra_supervision.dart`), ainsi que `_generer` de la reprise d'un poste (`mrd_reprise_poste.dart`), faisaient `if (mounted) await _afficherCode(...)` (ou `if (!mounted) return;`) **après** l'attente de l'émission, et ouvraient la fenêtre depuis le contexte de l'écran. Aucune branche « sinon » n'existait.

Un code de mobile n'est rendu qu'une fois que la mère a déclaré son empreinte au relais (`Mere.codeMobile`, `pont.declarerCode`). Si le relais est lent, l'attente dure. Si l'écran est rafraîchi pendant ce temps, il est reconstruit avec un état neuf (c'est ce que fait « Actualiser » de la coque, `KeyedSubtree('actualisation-N')`). L'ancien état n'est alors plus monté, et `mounted` est faux à l'arrivée de la réponse. L'affichage unique est sauté **en silence** et le code est perdu. Le nouvel état relit la mère : la ligne « Code émis » et le compteur apparaissent, et la cloche (journal d'appairage) annonce le code. C'est exactement le symptôme constaté.

Ce que l'essai ne reproduit pas : quel geste a rafraîchi l'écran dans l'installation (F5, clic droit « Actualiser », ou une autre reconstruction de la coque). L'essai ne monte pas la coque complète : il fait ce que fait la coque, reconstruire l'écran sous une nouvelle clé. On a aussi remarqué que la console n'indique rien pendant que la mère attend le relais.

## Correctif

- `lib/modules/mere/affichage_code.dart` (nouveau) : `AffichageCodeStable.capturer(context)` capture le **navigateur racine** et le contexte d'écran **avant** l'émission. La fenêtre s'ouvre depuis ce navigateur, qui survit au rafraîchissement de l'écran. Elle reste ouverte jusqu'à ce que l'utilisateur la ferme.
  - « Lu » veut dire : l'utilisateur a touché Copier, Imprimer ou Fermer.
  - Si la fenêtre se ferme sans avoir été lue (fond, Échap, ou retrait par une autre fenêtre), l'écran propose de **réémettre** un code (`mra-code-non-lu`). L'ancien est annulé (`/admin/code/annuler`, il reste au registre, RG-14), un nouveau est émis avec la même attribution et affiché. L'ancien n'est jamais réaffiché.
  - Si la fenêtre ne peut pas s'ouvrir, un refus nommé s'affiche (`code_non_affiche`, motif, geste « Réémettre un code »).
- `afficherModale` (kit) : paramètre optionnel `contexteEcran`, pour relayer un contexte capturé quand la fenêtre s'ouvre depuis le navigateur racine.
- `mra_supervision.dart` : poste, mobile, régénération et réattribution passent par cette capture. Copier, Imprimer et Fermer agissent depuis le contexte de la fenêtre. Un refus d'émission s'affiche aussi depuis le contexte stable. Les textes et les colonnes ne changent pas.
- `mrd_reprise_poste.dart` : même chose pour le code de reprise. La réémission annule l'ancien code par sa référence.
- `client_mere.dart` : `CodeMobileEmis.ref` et `CodeReprise.ref` (la référence du code, jamais le code).
- Cloche (`appNotification`, domaine) : « Le code n'est affiché qu'une fois, à l'émission » devient « Il ne se relit nulle part : s'il n'a pas été noté à son émission, en régénérer un depuis « Appareils et appairage » ». Le texte n'invite plus à chercher un code introuvable.

## Preuve

`apps/poste/test/code_appairage_affichage_test.dart` monte la vraie console sur la vraie mère (`packages/sync_dart`), avec un relais réel dont la déclaration du code est lente (1,5 s), et rafraîchit l'écran pendant l'émission :

1. mobile : code, clé, Copier et Imprimer affichés et encore visibles plus tard, jusqu'à Fermer ;
2. poste : code ordinaire affiché ;
3. fenêtre retirée sans geste : proposition de réémettre, jamais l'ancien code ; nouveau code différent ; un seul code valide à la mère ;
4. reprise d'un poste (source lente) : code de reprise affiché.

Mutation de preuve : avec `mra_supervision.dart` et `mrd_reprise_poste.dart` de `HEAD`, les 4 essais échouent. Avec le correctif, les 4 passent.

Essais relancés, un fichier à la fois : `mra_ecrans_test`, `reprise_poste_ecran_test`, `console_mere_reelle_test`, `modaux_design_test`, `messages_supprimes_test`, `rg_non_affiche_test`, `parite_ecrans_test`. Côté domaine : `appairage_crud_test` (nouvel essai sur le texte de la cloche), `gestes_reserves_test`, `roles_en_dur_global_test`. Contrôle d'identité, `inventaire-en-dur`.

Non vérifié : l'installation release elle-même (le geste exact qui a rafraîchi l'écran), la coque complète, la suite entière du poste.
