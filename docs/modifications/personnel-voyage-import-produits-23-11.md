# Le personnel voyage dans une demande de fileul (P 4) et l'import du référentiel produits par un fileul (AF) — 23/11/2026

Décisions de la Direction (« Validations une à une du 23/11/2026 (nuit) », `docs/prd/DECISIONS-2026-11-21.md`) :
- **Personnel (P 4)** : FAIRE VOYAGER le personnel dans la demande, droit paie exigé de l'auteur, relu par la mère. Cela **remplace** « jeu restreint jamais en demande » (ligne L des réponses de la nuit) **pour le personnel seulement**.
- **Import produits (AF)** : tout fileul dont l'utilisateur a le droit peut déposer le fichier ; vérification et validation AUTOMATIQUES ; la mère applique EN UN SEUL BLOC.

## 1. Le personnel dans la demande d'un fileul

**Changement de la règle L / P.** Avant : un jeu restreint ne passait jamais par une demande ; le personnel (restreint, cible de configuration) était « réservé à la mère » (`RESERVE_A_LA_MERE`). Maintenant : un drapeau de jeu `voyageSiDroitPaie` (donnée du jeu, jamais un nom de jeu ou de rôle dans la règle) lève la règle pour le seul jeu `personnel`. Les autres jeux restreints (patients, soldes, courriers, stock vivant, couvertures, budgets, immobilisations, tarifs) gardent leur règle (`JEU_NON_DEMANDABLE` au fileul, `JEU_RESTREINT` à la mère pour une demande forgée).

| Pièce | Fichier |
|---|---|
| Drapeau `voyageSiDroitPaie` | `packages/domaine/lib/src/import/moteur_import.dart` ; posé sur `jeuPersonnel` (`jeux_import.dart`) |
| Régime : `exigeLaMere` vrai, `reserveALaMere` faux pour ce jeu ; refus `JEU_RESTREINT` de la mère levé pour lui seul ; refus de rejeu de la mère sur un jeu restreint : code seulement, jamais une valeur de cellule | `demande_import.dart` |
| `DROIT_PAIE_REQUIS` (déjà en place, P 4) : jugé par le fileul avant toute écriture (`importerDirectEtDemander`, `appliquerImportPoste`), RELU par la mère sur le profil de l'auteur tiré de SA matrice, avant tout autre refus ; rien d'écrit sinon | `demande_import.dart` |
| Libellé de la voie (poste, écran « Rôles » de M14), texte avant l'envoi | `execution_import.dart`, `modules/m14/roles.dart` |
| Outil du banc : droit paie jugé avant tout, colonnes réservées accordées selon le profil | `packages/domaine/tool/import_banc.dart` |

**Confidentialité (RG-13).** Les lignes (salaire de base compris) voyagent chiffrées de bout en bout (le relais ne voit que des enveloppes) ; dans la mère et le poste auteur, elles sont en clair dans la fiche de la demande jusqu'au verdict, qui les EFFACE. La collection des demandes ne se synchronise qu'entre la mère et le poste auteur (jamais un autre fileul, jamais un téléphone : règle déjà en place, prouvée par le banc). Le journal d'audit ne porte ni ligne ni montant (jeu, fichier, nombre de lignes, rôle, code). La rémunération du personnel n'est publiée à aucun autre poste par la configuration (règle inchangée).

Preuves :
- `packages/domaine/test/demande_import_test.dart` : régime (seul `personnel` passe), drapeau unique, avec droit paie (appliqué sous les mêmes identifiants, lignes effacées, aucun montant au journal), sans droit paie (refus nommé au fileul ET à la mère), refus de la mère sans valeur de cellule.
- `apps/poste/test/personnel_demande_fileul_sync_test.dart` : vraie mère Dart + vrai fileul + vrais ponts, de bout en bout : sans droit paie rien n'est écrit ni déposé ; avec, la mère relit et applique ; demande forgée refusée (`DROIT_PAIE_REQUIS`) puis écriture restituée ; aucun montant dans les deux journaux d'audit.
- Banc `packages/sync/banc` scénario IMP1 §10 : demande du personnel jamais reçue par un second fileul ni un téléphone, relais sans salaire ni nom (octets déchiffrés compris), enveloppe lisible avec la clé de clinique, application par la mère, demande forgée refusée.

## 2. L'import du référentiel produits par un fileul (AF)

Le mécanisme existant suffisait : le jeu `produits` (cible `produits`, configuration de la mère) passe déjà par `demandesImport` sur un fileul. Aucun code de règle n'a été ajouté ; le comportement voulu est maintenant **prouvé de bout en bout** :

| Exigence | Où elle se tient |
|---|---|
| Droit d'import de produits lu de la matrice (écran `imp-produits`), refus `DROIT_IMPORT_REFUSE` | moteur d'import, avant toute écriture |
| Vérification et validation automatiques, refus nommés ligne par ligne (ligne, colonne, code), rien d'écrit ni déposé si refus | `analyserLignes`, `importerDirectEtDemander` |
| La mère applique l'ensemble en UN SEUL BLOC : un lot, une décision, sous le rôle et le nom de l'auteur | `traiterDemandeImport` (analyse rejouée sur tout le fichier : un refus refuse tout) |
| Prix d'achat de la version 1 venu du lot : `TarifsPoste.assurerProduits` lit le `prixAchat` de la fiche écrite par le lot, aussitôt après le traitement de la mère, sans date d'effet inventée | `service_demandes_import.dart` |
| Idempotence par identité de contenu : `LOT_DEJA_IMPORTE` (même fichier, même fileul ou autre) | identité de lot (W 1) |
| Annulation tant que la mère n'a pas statué (demande retirée, lot archivé, rien écrit à la mère) | `annulerLotDuFileul` |
| Refus du bloc ENTIER si l'état de la mère a changé : `DOUBLON_MAGASIN` (article créé entre-temps) ou `RESULTAT_DIFFERENT` (« ignorer les existants » : la mère n'écrirait pas les mêmes lignes) ; le fileul restitue tout | `traiterDemandeImport`, `restituerLotDirect` |

Preuve : `apps/poste/test/import_produits_fileul_bloc_test.dart` (vraie mère, deux fileuls, rôle gestionnaire de stock) : rôle sans droit refusé, fichier à une ligne refusée (ligne nommée, rien d'écrit), bloc de trois articles appliqué avec trois versions 1 aux prix du lot, `LOT_DEJA_IMPORTE` pour les deux fileuls, annulation avec mère arrêtée, refus du bloc entier sur doublon créé à la mère, `RESULTAT_DIFFERENT`.

## Limites dites

- Le « Oui » de la DAF sur un prix reste le circuit des prix ; ici la version 1 reprend le prix d'achat du lot (origine « reprise »), comme avant.
- Le geste n'a pas été essayé à l'écran avec un vrai poste rattaché.
- Après confirmation, la fiche du personnel de la mère remplace celle du fileul ; la rémunération n'étant publiée à personne, le fileul ne relit pas le salaire qu'il avait posé (comportement de la configuration, inchangé).
- `packages/domaine/test/assistant_ecran_droits_test.dart` échoue dans cet arbre, indépendamment de ce lot (`rolesBase.json` : fiche du rôle pharmacien ; constaté, non traité ici).
