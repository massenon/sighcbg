# Les neuf fiches d'aide de l'assistant : rédigées, en attente de validation (Direction, 24/11/2026)

Demande (image 152) : « il faut qu'on valide les 9 fiches d'aide de l'assistant ». Les neuf fiches attendues (Q4, Q29, Q58, Q64, Q68, Q80, Q84, Q94, Q99) sont **rédigées** ; aucune n'est validée.

## 1. Ce qui est livré

| Pièce | Rôle |
|---|---|
| `packages/domaine/lib/src/administration/fiches_aide_redigees.dart` | Le contenu des neuf fiches (titre, mots-clés, écrans cités, étapes ou définition), la liste `fichesAideRedigees`, et `fichesAideRedigeesACharger` (idempotent, toujours `proposee`). |
| `apps/poste/lib/donnees/fiches_aide_redigees_poste.dart` | `chargerFichesAideRedigees(magasin)`, appelé au démarrage (`main.dart`) : la mère et chaque fileul posent les mêmes fiches (identifiants `FAI-Q4`…, aucune date saisie, aucune opération échangée) ; la validation voyage ensuite par la synchronisation. Une fiche déjà présente, même archivée, n'est jamais recréée. |
| `validerFicheAideEnMasse`, `ficheAideValidableEnMasse`, `codeProfessionnelNommeRequis` (`fiches_aide.dart`) | La règle de « Tout valider ». |
| Écran `cfg-fiches-aide` | Bouton « Tout valider (N) » ; bandeau d'état fidèle. |

État de chaque fiche à la livraison : **statut `proposee`, « Écrite, en attente de validation »**, auteur « Rédaction livrée avec le logiciel » (une mention, pas un compte : personne ne peut s'en dire l'auteur pour échapper à la règle « l'auteur ne valide pas »). L'assistant répond « pas de fiche validée » (code `PAS_DE_FICHE`, avec le nombre de fiches en attente) tant qu'une fiche n'est pas validée.

## 2. Le contenu : ce que le logiciel fait aujourd'hui

Chaque aide donne le chemin réel (ruban, module, écran), les boutons et champs tels qu'ils s'affichent, ce qu'il ne faut jamais faire et le droit nécessaire (en droit, jamais en nom de rôle). Chaque fiche cite ses écrans : le lien « Ouvrir l'écran » de l'assistant.

| Q | Fiche | Écran(s) cité(s) | Point à connaître |
|---|---|---|---|
| 4 | Créer un nouvel utilisateur et lui donner un rôle | `m14-utilisateurs` | « Nouveau », rôle (RBAC), mot de passe, « Réinitialiser le mot de passe » ; on désactive ou on archive, on ne supprime pas |
| 29 | Noter la sortie d'un patient hospitalisé | `m3-sorties` | « Préparer la sortie », solde ou dérogation, trois points obligatoires, « Finaliser la sortie » |
| 58 | Enregistrer un courrier entrant | `m13-courriers` | « Nouveau », sens « Courrier arrivée », numéro d'ordre donné par le logiciel, scan |
| 64 | Remplir la fiche de transport | `m13-ambulance` | « Nouveau », champs de l'intervention, « Imprimer » : fiche d'intervention |
| 68 | Noter les constantes d'un patient | `m1-constantes`, `m3-feuille-temperature` | deux écrans : accueil et patient hospitalisé |
| 80 | Valider une proposition de planning | `m10-propositions-planning` | icônes « Valider cette proposition » / « Refuser cette proposition », geste « Encadrer le planning du personnel » |
| 84 | Faire une note de service | `m13-notes-service`, `m13-courriers` | **voir 4** |
| 94 | Remplir la check-liste du bloc | `m3-bloc-checklist`, `m3-bloc-programmation` | deux onglets (entrée, sortie), consentement signé depuis le dossier opératoire |
| 99 | C'est quoi un avoir ? (définition) | `m8-facture-avoir` | annule ou réduit une facture déjà émise, jamais un effacement ; écran « Factures d'avoir » |

Pour Q94, le texte du consentement signé est celui que le médecin responsable a validé ; la fiche ne reprend pas la liste des points de la check-liste (elle est paramétrable et arrêtée par les praticiens du bloc).

## 3. « Tout valider (N) »

- Bouton **absent** sans le geste réservé de validation, et quand le rôle n'a rien à valider. N = les fiches rédigées que le rôle courant a le droit de valider (la Direction : 8).
- Confirmation, puis le geste unitaire est répété fiche par fiche sous le même rôle. **Une ligne de journal « Validation » par fiche** et une ligne « Validation en masse » (validées, transmises à la mère, refusées).
- La fiche Q94 (check-liste du bloc) engage un professionnel : elle ne se valide en masse que par un détenteur du geste du bloc, qui atteste l'avoir relue (son nom et la date du jour y sont portés). Toute autre personne reçoit le refus nommé **`PROFESSIONNEL_NOMME_REQUIS`** : la fiche reste « proposée », elle est nommée dans le message (liste des lignes refusées et note de l'écran), les autres sont validées.
- Les gardes du geste unitaire demeurent : l'auteur ne valide pas sa fiche (`AUTEUR_NE_VALIDE_PAS`), `GESTE_RESERVE`, rôle cité disparu de la matrice, etc. ; chaque refus est nommé dans le bilan.
- Idempotent : une fiche validée n'est plus « en attente », rejouer ne fait rien (le bouton disparaît).
- Poste rattaché : chaque demande est déposée à la mère (circuit existant), qui refait les contrôles ; rien n'est « validé » avant sa confirmation.

Le bandeau « Aucune des 9 fiches attendues n'est encore écrite… » est remplacé par : « Sur les 9 fiches attendues : N rédigée(s), N validée(s). … Tant qu'une fiche n'est pas validée, l'assistant répond « pas de fiche validée »… ».

## 4. À décider par la Direction

- **Q84 « Comment je fais une note de service ? »** : l'écran « Notes de service » est une consultation des notes en vigueur (barèmes d'évaluation et de primes) ; **il n'offre aucun bouton de création**. La fiche le dit honnêtement : la note se rédige et se signe hors du logiciel, puis on en garde la trace par un courrier départ avec scan. Si la Direction veut créer la note dans le logiciel, c'est une évolution à demander ; la fiche sera alors révisée.
- Validation : la Direction relit puis valide (unitairement ou « Tout valider ») ; **Q94 est validée par un professionnel nommé** (détenteur du geste du bloc), jamais par la Direction à sa place.

## 5. Vérifications

Tests domaine : `packages/domaine/test/fiches_aide_redigees_test.dart` (contenu, écrans au manifeste, aucun nom de rôle ni mention de règle, chargement idempotent, assistant : « pas de fiche validée » sans validation et citation avec validation pour les neuf questions, validation en masse). Tests poste : `apps/poste/test/fiches_aide_redigees_ecran_test.dart` (chargement, écran, « Tout valider », journal, sans geste, assistant) et `fiches_aide_ecran_test.dart` (adapté). Non régénérés : les PDF des manuels (sources HTML mises à jour : B.9 et 3.23) et la capture de l'écran.
