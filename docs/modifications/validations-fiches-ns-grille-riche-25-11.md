# Fiches d'aide validées, pièces sans note de service, import de la grille par la RH, éditeur riche généralisé (25/11/2026)

Source : `docs/prd/DECISIONS-2026-11-21.md`, section « Validations et décisions du 25/11/2026 (assistant, pièces imprimées, grille RH, éditeur riche, coordonnées de l'éditeur, journal) ». Branche `tr-t71`. Les coordonnées de l'éditeur (`tr-t72`) et l'actualisation complète du journal ne sont pas traitées ici.

## 1. Fiches d'aide : huit validées par la Direction, Q94 proposée

| Point | Fait |
|---|---|
| Livraison | `fichesAideRedigeesACharger` (domaine) rend Q4, Q29, Q58, Q64, Q68, Q80, Q84, Q99 à l'état `validee` avec la validation livrée (`ficheAideValidationLivree`) : `validePar` « Direction », `valideLe` 2026-11-25, `validateurId` `validation-livree-direction` (une mention, jamais un compte, distincte de l'auteur `redaction-livree` : « l'auteur ne valide pas » tient). Q94 reste `proposee`. |
| Citation | `ficheAideCitable` exige statut, validateur nommé et date : les huit sont citées (« Fiche validée par Direction le 25/11/2026 », écran à ouvrir) ; Q94 répond « pas de fiche validée ». |
| Journal | `chargerFichesAideRedigees` (poste) écrit une ligne « Validation » par fiche (CFG, Fiche d'aide), `validePar`, `valideLe`, motif « Validation livrée de la Direction ». |
| Migration | `fichesAideRedigeesAValider` : un poste déjà chargé voit les huit fiches PASSER de « proposée » à « validée » (seuls les champs de validation sont écrits). Jamais touchée : fiche archivée, déjà validée, modifiée (`modifieLe`), révision (`remplace`), auteur réel, texte différent du texte livré. Idempotent. |
| Synchronisation | La mère (`refusEcritureFicheAide`, miroir `mere.js`) accepte la validation livrée EXACTE (mêmes marques, fiche livrée d'une des huit questions, contenu inchangé) ; toute autre validation écrite par un poste rattaché reste refusée (`validation_reservee_mere`). |
| Écran | « Sur les 9 fiches attendues : 9 rédigées, 8 validées. » (accords au pluriel). |
| Cliquet des valeurs en dur | La date est une métadonnée (`ficheAideValidationLivreeJourValideLe`), le fichier des plafonds n'est pas modifié. |

Tests : `packages/domaine/test/fiches_aide_redigees_test.dart` (chargement, migration, règle d'écriture, assistant sur les neuf questions), `apps/poste/test/fiches_aide_redigees_ecran_test.dart`, `fiches_aide_ecran_test.dart`.

## 2. Pièces imprimées : plus aucune référence de note de service

- Retirée de la fiche d'évaluation (« Référence barème »), de la note de service (« N/Réf. », « Référence »), de la notification de sanction (« en application du barème d'évaluation en vigueur »), de la note et de l'état des primes, de la répartition des secteurs.
- Filet central : `PieceA4` (apps/poste/lib/impression/piece.dart) passe le titre, le sous-titre, le cartouche, les filtres et les blocs de texte par `sansMentionNoteService` ; une ligne de cartouche qui ne portait que la référence disparaît. `textesImprimes` énumère ce qui s'imprime.
- La donnée de base reste (`rhbNs131Reference`, `rhbNs132Reference`, `CfaNs145`, sources des barèmes, journal).
- Tests : `messages_supprimes_test.dart` (aucune mention « NS 1xx » dans les textes rendus d'une pièce ; usages bruts d'une référence de note limités au journal), `m10_evaluations_test.dart`, `cfg_organisation_test.dart`.

## 3. Import de la grille salariale par la RH

- Nouveau geste réservé `rh_importer_grille` (« Importer la grille salariale », module M10, écran `imp-grille-salariale`), origine : RH et administrateur, réglable par la fiche de rôle. Aucun nom de rôle ailleurs que dans le référentiel des gestes.
- L'écran d'import est réservé à ce geste (`DonneesNavigation.ecransReservesAGeste`) et le MOTEUR l'exige aussi (`ecransImportReservesAGeste`, `ProfilImport.peutImporterEcran`) : le geste de régler la grille ne suffit plus, la Direction et la DAF n'importent pas sans lui. Le bouton « Importer » du héros de la grille suit le même geste.
- La RH n'importe que la grille (ni le personnel ni les autres jeux). La validation d'une rémunération reste à la Direction (`rh_valider_remuneration`, inchangé).
- Tests : `droit_import_test.dart` (domaine), `droits_rh_par_role_test.dart`, `rh_remuneration_ecran_test.dart`, `role_rh_rouvert_test.dart`, `import_importer_test.dart`, `gestes_reserves_test.dart` (ordre du code), `roles_en_dur_global_test.dart` (+2, motif daté).

## 4. Éditeur riche généralisé

Décision et liste champ par champ : `audit-textarea-editeur-riche-25-11.md` (§ 2, colonne « Décision »). Même mécanisme que le premier lot : `TypeChamp.texteRiche, stockageTexte: true`, texte brut gardé sous le nom du champ, mise en forme sous `<nom>Riche`, ancien texte ouvert sans perte, impression par `blocTexteOuRiche` (titres, listes, gras) étendue au compte rendu d'anesthésie, à la consultation pré-anesthésique, au rapport médical, à la référence, aux procès-verbaux, au dossier de consultation et à la consultation spécialisée.

- Spécialités (toutes, ruban Soins) : `SpecChamp.riche` (questions « longtexte », conduite à tenir) ; la pièce porte `conduiteRiche` et `reponsesRiche`, jamais mêlés aux réponses.
- Fiche de consultation : le moteur garde `<nom>Riche` de ses quatre rubriques rédigées (`csRubriquesRedigeesFiche`).
- Laboratoire : résultat « texte » et commentaire général à l'éditeur riche, texte brut inchangé (`valeurs`, `commentaireGeneral`), mise en forme sous `valeursRiche` et `commentaireGeneralRiche`, suivie par la rectification.
- Imagerie : les zones rédigées des rubriques ; leur mise en forme est retirée des valeurs mesurées et relue à la réouverture.
- Cliquet : `apps/poste/test/textarea_documents_rediges_test.dart` (liste fermée et motivée des champs multilignes simples, fichier par fichier ; champs remplacés vérifiés).
- Tests d'écran ajustés (comparaisons à la maquette : la clé `<nom>Riche` n'est pas comparée, le texte brut l'est) : `m4_saisies_test`, `m10_aide`, `m13_test`, `m5_resultats_test`. Domaine : `editeur_riche_documents_test.dart`.

## 5. Limites

- Suite complète du poste non lancée (un fichier à la fois) ; banc de synchronisation (`npm run banc:sync`) non relancé : le miroir `mere.js` est vérifié à la syntaxe seulement.
- Manuels : sources mises à jour (assistant, gestes, profil RH), PDF non régénérés.
- Certificats : le champ libre d'un type sans texte riche reste simple (composé avec la trame et figé) ; à porter avec le circuit des pièces certifiantes.
- Les fiches de poste s'impriment en tableau : texte brut (puces et numéros gardés), pas de mise en forme.
