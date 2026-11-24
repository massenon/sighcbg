# Types de pièces certifiantes en éditeur riche avec variables, et boutons du héros (demandes du 24/11/2026)

Branche `tr-t18`. Constat de la Direction : (a) on ne peut ni éditer ni créer un type de pièce avec un texte « en vigueur » en éditeur riche et variables ; (b) idem sur « Tarifs certificats et attestations » et « Certificats et attestations » ; (c) le bouton « Types de pièces certifiantes » manque parmi les trois boutons du héros, et un bouton d'importation doit y figurer quand l'écran gère l'import ; (d) les bandeaux des images 132 et 133 sont à supprimer partout.

## 1. Le texte en vigueur d'un type de pièce

| Quoi | Où |
|---|---|
| Mécanisme | Le même que les modèles de texte versionnés : collection `modelesCertificat`, une version par date d'effet, motif obligatoire, auteur, jamais de réécriture (`MODELE_FIGE`), geste réservé `certificat_modeles_regler`. Le corps d'une version est maintenant un document Delta (éditeur riche). Les versions d'avant (texte simple) restent valides et s'ouvrent converties sans perte. |
| Clé des versions | `patCleModele(typeId, trameId)` : l'identifiant de la trame quand le type en porte une (les versions déjà écrites continuent de s'appliquer), sinon l'identifiant du type. Tout type peut donc avoir un texte. |
| Créer un type | « Nouveau type de pièce » : sigle, intitulé, direction émettrice, « Exige un médecin signataire », « Délai de validité (jours) » et « Texte en vigueur » (éditeur riche, sélecteur de variables). Le texte devient la version 1 (date d'effet : le jour), jamais un champ du type. Refus nommés avant toute écriture : `TYPE_PIECE_NOM_REQUIS`, `TYPE_PIECE_DELAI_INVALIDE`, `VARIABLE_INCONNUE`, `GESTE_RESERVE` (poser un texte sans le geste). |
| Modifier | Les réglages par « Modifier » (journalisé). Le texte par « Texte en vigueur » : nouvelle version datée, motif obligatoire, aperçu avec valeurs d'exemple fictives ; l'ancienne version est conservée. Bouton ABSENT sans le droit d'écrire l'écran ET le geste. |
| Archiver | Inchangé : motif, annulable, RG-14. Les versions du texte restent. |
| Ligne de tarification | Décision du 21/11/2026 maintenue : le prix et la ligne ne se saisissent pas dans la modale du type ; « Tarifer » ouvre la modale de « Tarifs et prix » et rattache le type. |
| Sur les deux autres écrans | « Tarifs certificats et attestations » : bouton « Texte en vigueur » sur chaque carte de type (même modale, même geste). « Certificats et attestations » : l'éditeur riche est dans le formulaire de délivrance (§3). |

## 2. Les variables (domaine Dart pur : `pat_certificat_variables.dart`)

Syntaxe `{{cle}}`. Jeu FERMÉ, défini au domaine, jamais dans un écran : `patient_nom`, `patient_prenom`, `patient_nom_complet`, `patient_date_naissance`, `patient_sexe`, `patient_adresse`, `patient_profession`, `date_jour`, `date_examen` (saisie), `motif` (saisie), `duree_arret` (saisie), `piece_numero`, `medecin_signataire`, `medecin_titre`, `medecin_numero_ordre`, `clinique_nom`, `clinique_adresse`, `clinique_ville`.

- À l'enregistrement : une variable hors du jeu est refusée, `VARIABLE_INCONNUE`. Pour un type à trame, les jetons `{champ}` de la trame restent permis et ses mentions obligatoires (`MODELE_JETON_*`).
- À la délivrance : les variables sont rendues avec les valeurs RÉELLES (dossier du patient, fiche du médecin, identité de la clinique, numéro de la pièce, saisies), la mise en forme est gardée, et le texte rendu est COPIÉ sur la pièce (`contenuRiche`, et `contenu` en texte brut) : un certificat délivré ne change jamais (`CERTIFICAT_FIGE`). Une donnée absente refuse la délivrance, `VARIABLE_SANS_VALEUR`, avant toute écriture (pièce, dossier externe, caisse) : rien n'est inventé.
- Données que le logiciel ne portait pas : « Titre médical » et « Numéro d'ordre » ajoutés (facultatifs) à la fiche du personnel ; la profession du patient se lit du dossier quand elle existe. Vides, un texte qui les emploie refuse la délivrance.
- `clinique_ville` : la ville de l'identité de la clinique (réglage existant), jamais déduite autrement.
- Aperçu : valeurs d'exemple FICTIVES (`patExemplesVariables`), jamais celles d'un patient.
- Sélecteur « Insérer une variable » : bouton de la barre de l'éditeur (`EditeurTexteRiche.variables`), liste groupée dans une modale du kit.

## 3. La délivrance (`m1-pieces`)

Pour un type dont le texte en vigueur est riche : l'éditeur riche propose le texte du modèle (il se recalcule quand on change de type). Avec le geste `certificat_rediger_texte` : modifiable, avec le sélecteur de variables. Sans le geste : LECTURE SEULE (ni barre d'outils ni curseur), et c'est le texte du modèle à la date de délivrance qui est délivré, même si une autre valeur était postée. Les données saisies (date de l'examen, motif, durée d'arrêt) apparaissent et deviennent obligatoires quand le texte les emploie. Un type qui n'exige pas de signataire rend le médecin facultatif et s'imprime sans bloc de signature ; un type à délai porte « Valable jusqu'au … ». Le détail de la pièce, l'aperçu et le PDF rendent le texte riche.

## 4. Bandeaux supprimés

« L'assurance ne couvre pas les certificats, à l'exception de SOS… » (note de `m1-pieces`) et « Chaque pièce reçoit un numéro d'ordre dans l'année… » (aide de l'écran) : retirés de `pieces.dart` et de `docs/architecture/ecrans/m1-pieces.json`, ajoutés au cliquet `messages_supprimes_test` (section E). La règle de gestion est inchangée (aucune couverture hors SOS, motif porté par la pièce de caisse). Les manuels PDF (`docs/manuels`) ne contiennent pas ces textes dans leurs sources ; ils ne sont pas régénérés ici (468 et 570 pages) : à refaire à la prochaine passe de manuels.

## 5. Les boutons du héros, par écran

UNE source : `packages/domaine/lib/src/navigation/boutons_heros.dart` (`boutonsHerosParEcran`, au plus 3 boutons par écran). Ordre d'affichage : (1) les actions que l'écran déclare lui-même, (2) la table, (3) à défaut les voisins du module puis l'accueil du module. Un libellé n'est jamais proposé deux fois ; l'« Importer » que l'écran déclare déjà (fenêtre d'import) tient la place du bouton de la table.

Trois sortes : `ecran` (ouvre l'écran visé, libellé du manifeste sauf indication), `importer` (ouvre l'écran d'import du jeu, `imp-…`), `nouveau` (la commande de création de l'écran, `commandeNouveau`). Droits : l'écran visé doit être OUVERT au rôle (même hors du ruban), « Importer » suppose le droit d'importer le jeu, un geste réservé éventuel (`BoutonHeroDef.geste`) est relu ; sinon le bouton est ABSENT, jamais grisé. Aucun rôle n'est nommé.

| Écran | Boutons de la table (dans l'ordre) |
|---|---|
| `m1-pieces` Certificats & attestations | Types de pièces certifiantes ; Tarifs des certificats ; Nouvelle pièce (ouvre le formulaire de délivrance) |
| `cfg-types-piece` | Certificats & attestations ; Tarifs des certificats |
| `cfg-certificats` | Types de pièces certifiantes (« Délivrer une pièce » est déclaré par l'écran) |
| `cfg-tarifs`, `cfg-catalogue` | Importer (actes et tarifs) |
| `cfg-imagerie-catalogue` | Importer (catalogue d'imagerie) |
| `cfg-natures-facture`, `cfg-centres-couts` | Importer (natures de facture ; centres de coûts) |
| `m1-patients` | Importer (patients) |
| `m5-catalogue`, `m5-unites` | Importer (analyses ; unités du laboratoire) |
| `m6-produits`, `m6-stock-gros`, `m6-stock-detail`, `m6-transferts`, `m6-inventaire`, `m6-etiquetage` | Importer (produits ; grand stock ; stock détail ; transferts ; inventaire ; emplacements) |
| `m7-fournisseurs` | Importer (fournisseurs) |
| `m9-compagnies`, `m9-conventions`, `m9-assures` | Importer (assureurs ; souscripteurs ; couvertures des assurés) |
| `m10-personnel`, `m10-prestataires` | Importer (personnel ; prestataires) |
| `m12-plan-comptable`, `m12-budgets`, `m12-immobilisations`, `m12-ouverture` | Importer (plan comptable ; budgets ; immobilisations ; soldes d'ouverture) |
| `m13-courriers` | Importer (courriers) |

Un écran absent de la table garde la règle des voisins. Écarts voulus : aucun écran de parité ne change de contenu (le bouton de la table remplace un voisin, même nombre de boutons, jamais plus de trois). Mobile : non concerné.

## 6. Preuves

- Domaine : `pat_certificat_variables_test.dart` (jeu fermé, `VARIABLE_INCONNUE`, `VARIABLE_SANS_VALEUR`, rendu et mise en forme, jetons de trame, versions riches, réglages de type, table des boutons : au plus 3, écrans et jeux existants dans le manifeste).
- Poste : `types_piece_texte_riche_test.dart` (15 cas : création, refus, versions, sélecteur de variables, absence sans geste, archivage, délivrance avec et sans geste, donnée manquante, saisies, type sans signataire et délai, boutons du héros, « Importer » absent sans droit et non doublé) ; `certificats_texte_fige_test.dart` adapté (le modèle est un document riche) ; `messages_supprimes_test`, `modaux_design_test`, `rg_non_affiche_test`, `cartes_uniformes_test`, `acces_test`, `parite_hubs_test`, `parite_ecrans_test` verts ; cliquets `controle-identite` (0) et `inventaire-en-dur` (A à H conformes) verts, `roles_en_dur_global_test` (domaine) vert.
- Captures (`capture_types_piece_test.dart`, `SIGH_CAPTURES=1`) : `captures-direction-2026-11-24/types-piece-01` à `-07` (liste, texte en vigueur avec aperçu, sélecteur de variables, création, héros de « Certificats & attestations », héros d'un écran d'import, délivrance).

## 7. Limites

Suite complète du poste non lancée (tests ciblés seulement) ; build Windows non refait ; manuels PDF non régénérés ; le mobile ne lit pas les textes des certificats ; les variables du médecin (titre, numéro d'ordre) restent vides tant que la fiche de l'agent n'est pas renseignée.
