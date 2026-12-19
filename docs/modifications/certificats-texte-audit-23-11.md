# Audit du texte des certificats médicaux (23/11/2026)

Question de la Direction : « Le contenu texte des certificats médicaux (ruban Soins) est-il éditable, et non éditable pour certains rôles ? »

Réponse courte : **avant cet audit, non.** Le texte d'une pièce délivrée restait modifiable (commande « Modifier ») par tout rôle qui écrit l'écran (administrateur, DAF, Directeur Médical, médecin, chirurgien, réception) ; aucun geste réservé ne distinguait le droit de rédiger ; les modèles de texte étaient des constantes du code, sans version. Les trois trous sont corrigés.

## 1. Où vit le texte

| Lieu | Contenu |
|---|---|
| `packages/domaine/lib/src/configuration/cfa_regles.dart` (`cfaTypesCertificat`, `cfaChampsCertificat`) | Les modèles (trames) à jetons `{praticien}`, `{patient}`, `{duree}`… : la **graine** du code. |
| Collection `modelesCertificat` (nouvelle) | Versions datées d'un modèle (motif, auteur) : elles l'emportent sur la graine à partir de leur date d'effet. |
| `apps/poste/lib/modules/m1/pieces.dart` (`transformerPiece`) | Compose le texte à la délivrance (modèle en vigueur à la date de délivrance + mentions saisies + texte libre) et le **copie** dans `contenu` de la pièce (collection `pieces`). |
| Écran « Certificats & attestations » (`m1-pieces`) | Délivrance (saisie du texte), détail, impression. |
| Écran « Certificats médicaux » (`cfg-certificats`) | Vue : cartes de types, registre en lecture, « Rééditer » (réimpression du texte déjà écrit). Aucun champ de texte. |
| `m1-certificats-externes` | Page de renvoi vers le registre unique (`documents.dart`) : aucun texte. |
| Fiche d'aptitude (`sp_travail.dart`) | Texte généré, délivré par la même fabrique (`transformerPiece`) : mêmes gardes. |

## 2. Verdict par écran

| Écran | Éditeur autorisé (avant → après) | État du certificat | Verdict avant | Correction | Preuve |
|---|---|---|---|---|---|
| `m1-pieces` — délivrer (saisie du texte) | Droit d'écrire l'écran (admin, DAF, Directeur Médical, médecin, chirurgien, réception) → **plus** geste `certificat_rediger_texte` (Directeur Médical, médecin, chirurgien d'origine) **et** lecture `notes_consultation` | Création = délivrance | Trou : un rôle sans qualité médicale pouvait écrire un texte médical | Champs de texte **absents** sans le geste ; refus nommé `CERTIFICAT_TEXTE_RESERVE` (seconde porte) | `pieces.dart:19` (`peutRedigerTexteCertificat`), `:236`, `:295` ; test `certificats_texte_fige_test.dart` (« sans le geste, aucun champ de texte ») |
| `m1-pieces` — « Modifier » une pièce délivrée | Même liste de rôles | Délivrée, donc devait être figée | **Trou majeur** : texte, signataire, date et destinataire réécrits après délivrance | Commande **absente** (`modifiable: false`) ; garde du moteur `CERTIFICAT_FIGE` sur la collection (écran, import, script) | `pieces.dart:451` ; `magasin.dart:836` ; `pat_certificat_texte.dart` (`patGardePiece`) ; tests domaine + poste |
| `m1-pieces` — correction | (n'existait pas) → geste `certificat_rediger_texte` + droit d'écrire | Ancienne pièce archivée (RG-14), nouvelle pièce qui la référence | Trou : aucune voie de correction sans réécriture | Commande « Corriger (nouveau certificat) » : motif obligatoire, numéro neuf, pièce de caisse conservée (rien de refacturé), annulable | `pieces.dart:78` (`corrigerPiece`) ; test « la correction délivre un NOUVEAU certificat… » |
| `m1-pieces` — annuler (archiver) | Droit d'annuler de l'écran | Archivée avec motif, conservée | Conforme | — | `commun_m1.dart` (`_archiver`), `fiches.dart` (`annulerAvecMotif`) |
| Fiche de la pièce / impression | Lecture ; texte masqué sans `notes_consultation` | Lit `contenu` figé | Conforme | — | `pieces.dart` (`blocsPiece`) ; `donnees_sensibles_test.dart` |
| `cfg-certificats` « Certificats médicaux » | Lecture ; « Rééditer » = réimpression | Lit les pièces | Conforme (aucune écriture de texte) | — | `cfa_pieces.dart` (`_registre`, `_ancienRegistre` : lecture seule) |
| `m1-certificats-externes` | — | — | Conforme (renvoi) | — | `documents.dart:554` |
| Modèles de texte (`cfg-types-piece`) | Personne (constante du code) → geste `certificat_modeles_regler` (Direction, Directeur Médical d'origine) | Version datée, figée | **Trou** : modèle non éditable, sans version, sans motif | Commande « Modèle de texte » (absente sans le geste) ; version datée (date d'effet ≥ aujourd'hui), motif obligatoire, auteur ; une version ne se réécrit pas (`MODELE_FIGE`) ; historique au détail | `cfa_pieces.dart:188` ; `magasin.dart:837` ; tests |
| Modèle modifié → certificat délivré | — | Texte copié à la délivrance | Conforme par construction, désormais prouvé | `modeleVersion` portée par la pièce | test « un modèle modifié ne change jamais un certificat déjà délivré » |
| Libellés « Certificats médicaux » / « Certificats & attestations » | — | — | **Non résolu** (voir ci-dessous) | Non corrigé ici | `manifeste.json:134`, `:5573` |

### Libellés (point 5)

Le **contenu** est unifié (une source, le registre `pieces`). Les **libellés** ne le sont pas : trois noms coexistent pour trois entrées — « Certificats & attestations » (`m1-pieces`, Soins), « Certificats médicaux » (`cfg-certificats`, Système ; titre d'écran, chapitre 3.12 du manuel d'administration, catalogue) et « Tarifs des certificats & attestations » (alias du ruban Tarification, `manifeste.json:134`). Le manifeste est **engendré** (`prototype_html/`, absent de ce dépôt) : on ne l'édite pas à la main. Le choix du nom commun est à trancher par la Direction, puis à régénérer avec le manifeste, les fixtures, les manuels et le test de parité.

## 3. Gestes réservés ajoutés (réglables à la fiche de rôle)

| Geste | Rôles d'origine (à valider) | Effet |
|---|---|---|
| `certificat_rediger_texte` | Directeur Médical, médecin, chirurgien | Saisir le texte d'un certificat médical, le corriger par un nouveau certificat. Sans lui : champs et commande absents ; refus `CERTIFICAT_TEXTE_RESERVE`. |
| `certificat_modeles_regler` | Directeur Médical, Direction | Poser une nouvelle version datée d'un modèle de texte. Le Directeur Médical n'ouvre pas l'écran « Types de pièces certifiantes » d'origine : la Direction doit le lui ouvrir (« Régler écran par écran »). |

Refus nommés (`code`, `motif`, `geste`) : `CERTIFICAT_FIGE`, `CERTIFICAT_TEXTE_RESERVE`, `CORRECTION_MOTIF_REQUIS`, `CORRECTION_TEXTE_VIDE`, `CORRECTION_PIECE_ARCHIVEE`, `CORRECTION_DEJA_FAITE`, `MODELE_FIGE`, `MODELE_MOTIF_REQUIS`, `MODELE_VIDE`, `MODELE_JETON_INCONNU`, `MODELE_JETON_MANQUANT`, `MODELE_DATE_PASSEE`, `MODELE_TRAME_INCONNUE`.

## 4. Fichiers

Domaine : `packages/domaine/lib/src/patients/pat_certificat_texte.dart` (nouveau), `pat_trames.dart` (paramètre `modele`), `droits/gestes_reserves.dart`, `configuration/cfb_donnees.dart` (collection `modelesCertificat`, conservée au vidage du jeu). Poste : `modules/m1/pieces.dart`, `modules/cfg/cfa_pieces.dart`, `donnees/magasin.dart`. Tests : `packages/domaine/test/pat_certificat_texte_test.dart`, `apps/poste/test/certificats_texte_fige_test.dart` ; `gestes_reserves_test.dart` et `roles_en_dur_global_test.dart` ajustés (sites tolérés 266 → 271, plus un fichier de 3 noms de champ, motif consigné).

## 5. Limites

- La garde est au moteur du **poste**. Une fiche reçue d'un autre poste passe hors garde (`appliquerDistante`) ; la mère ne refait pas ce contrôle : à ajouter si la Direction veut que la mère rejette une réécriture venue d'un fileul modifié.
- Les pièces déjà délivrées (jeu livré) sont figées d'office ; aucune migration.
- Les manuels PDF et `docs/manuels/src/admin/references.json` (liste des gestes) n'ont pas été régénérés.
- Suite complète du poste non lancée (tests ciblés seulement).
