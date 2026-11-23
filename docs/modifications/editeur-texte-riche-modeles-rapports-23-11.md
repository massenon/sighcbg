# Éditeur de texte riche et modèles de rapports éditables (demande du 23/11/2026)

Branche `tr-t13`. Demande : « Modèles de rapports : téléchargeables et éditables ? Éditeur de texte riche type Quill » (`DECISIONS-2026-11-21.md`, dernière ligne). Constat de départ : quatre modèles FIXES (nom, destinataire, sections), téléchargeables en PDF, non éditables ; aucun éditeur de texte riche dans le logiciel.

## 1. Le paquet retenu

| | |
|---|---|
| Paquet | `flutter_quill` **11.6.0** (pub.dev, publié le 16/09/2026), figé dans `apps/poste/pubspec.yaml` |
| Licence | **MIT** (fichier `LICENSE` du paquet) : aucune obligation autre que de conserver l'avis de licence dans la distribution ; aucune clause copyleft, compatible avec un dépôt public et un logiciel fermé |
| Pourquoi lui | Le plus utilisé et maintenu de l'écosystème Flutter (modèle Quill : document Delta, 2 160 mentions « J'aime », ~350 000 téléchargements par mois), toutes plateformes dont Windows et Linux, raccourcis clavier intégrés (Ctrl+B, I, U, Z, Y) |
| Dépendances tirées | `dart_quill_delta`, `flutter_quill_delta_from_html`, `html`, `markdown`, `url_launcher`, `flutter_colorpicker`, `quill_native_bridge`, `flutter_keyboard_visibility_temp_fork` (+ plateformes). Toutes de licences permissives ; ajout de 33 paquets au `pubspec.lock` |
| Hors ligne | Le composant ne charge RIEN d'Internet : aucune image ni police distante, aucun objet intégré (refusés au domaine), l'ouverture d'un lien est neutralisée (`onLaunchUrl`). Vérifié : `flutter pub get --offline` réussit une fois les paquets en cache |
| Tableaux | **Non pris en charge** : le noyau de `flutter_quill` 11 n'offre pas de tableau. Dit à l'écran par l'absence du bouton ; un tableau reste possible plus tard (extension ou composant maison), sans changer le format Delta stocké |

Limite non vérifiée : **le build Windows complet (`build_windows.bat`, Inno Setup) n'a pas été relancé** ; seuls l'analyse, les tests de widgets et `pub get` (en ligne puis hors ligne) l'ont été. Les plugins natifs ajoutés (`quill_native_bridge`, `flutter_keyboard_visibility_windows`, `url_launcher_windows`) sont enregistrés dans `windows/flutter/generated_plugins.cmake` : à confirmer par un build Windows réel avant livraison.

## 2. Le composant du kit : `EditeurTexteRiche`

`apps/poste/lib/kit/editeur_texte_riche.dart` (exporté par `kit.dart`).

- Barre d'outils dans le style du kit, cibles de 36 × 36 px, état « actif » visible, infobulles qui disent le raccourci : gras, italique, souligné, titres 1 à 3, puces, liste numérotée, alignement (gauche, centre, droite, justifié), annuler, rétablir.
- Contenu : document **Delta** en JSON (chaîne) ; `onChanged` rend `''` quand le texte est vide. Une valeur posée de l'extérieur remplace le contenu ; l'écho de la propre saisie n'y touche pas.
- **Lecture seule** (`lectureSeule: true`) : même composant, sans barre d'outils ni curseur (la commande d'édition est ABSENTE, pas grisée).
- Champ de formulaire : `TypeChamp.texteRiche` (valeur = Delta JSON).
- La famille de caractères vient du thème (aucune police écrite dans le composant ; un style sans famille, hors `Material`, retombait sur la police d'erreur : repéré à la capture et corrigé).

## 3. Le rendu en domaine Dart pur

`packages/domaine/lib/src/rapports/texte_riche.dart` (aucune dépendance à l'éditeur ; partagé poste, mobile, mère).

| Fonction | Rôle |
|---|---|
| `texteRicheEnTexte` | texte brut (puces « • », numéros, retraits) |
| `texteRicheEnHtml` | HTML **assaini** : liste blanche `p br h1 h2 h3 strong em u s ul ol li blockquote pre a`, texte toujours échappé, seuls attributs `href` (http, https, mailto, avec `rel="noopener noreferrer"`) et `style="text-align:…"` ; jamais de script, de style libre, de gestionnaire d'événement ni d'URL `javascript:` |
| `texteRicheAssainirHtml` | assainit un HTML quelconque (retire script, style, iframe, object, embed, svg, commentaires ; idempotent) |
| `texteRicheLignes` | lignes typées pour le PDF du gabarit officiel (`BlocRiche` de `impression/piece.dart`, rendu par `pdf.dart` et `feuilles.dart`) |
| `texteRicheRefus` | refus nommés : `TEXTE_RICHE_JSON_INVALIDE`, `_FORMAT_INVALIDE`, `_OPERATION_REFUSEE`, `_INTEGRATION_REFUSEE` (image, vidéo), `_TROP_LONG` (200 000 caractères) |
| `texteRicheDepuisTexte` | migration d'un texte simple en Delta, sans perte |

Au PDF, le gabarit officiel n'a qu'une famille de caractères : gras et italique ensemble prennent le gras ; couleur, police et taille libres sont ignorées.

## 4. Modèles de rapports éditables

Domaine : `rap_modeles.dart` ; poste : `donnees/modeles_rapports_poste.dart`, écran `modules/rap/rap_modeles_ui.dart` (carte « Modèles enregistrés » du générateur).

- **Données** : collection `modelesRapports`, **famille B** (ajout seul, la mère fait foi), miroir `sync_dart/mere.dart` et `sync/banc/mere.js`, jamais vers un téléphone, rangée dans la configuration de l'établissement (jamais vidée avec le jeu de démonstration). Une VERSION est immuable (garde `MODELE_RAPPORT_FIGE`) : nom, destinataire, sections, `introRiche`, `conclusionRiche`, `dateEffet`, `motif`, `archive`, `code` (identité de la lignée, propre au poste), `version`.
- **Graine** : les quatre modèles d'origine (`rapModeles`) sont lus du code (codes `GRAINE-1` à `GRAINE-4`, version 0), jamais copiés en base d'office ni écrasés. Les modifier ajoute la version 1 qui prend le relais ; la version d'origine reste consultable dans « Versions ».
- **Gestes** : créer, modifier (nouvelle version datée, **motif obligatoire** `MODELE_MOTIF_REQUIS`), dupliquer (« Copie de … »), archiver et rétablir (RG-14 : une version « archivée », rien de supprimé, motif demandé), importer.
- **Droit** : geste réservé `rapports_modeles_editer` (`gesteRapportsModelesEditer`), origine **Direction et DAF** (`direction`, `da`), réglable par la fiche de rôle dans « Rôles & permissions ». Refait à CHAQUE écriture par le service (refus `MODELE_GESTE_RESERVE`). **Sans le droit** : « Nouveau modèle », « Importer », « Modifier », « Dupliquer », « Archiver » sont ABSENTS ; le modèle s'ouvre en lecture seule (« Consulter ») avec une note qui le dit ; les exports restent offerts.
- **Copie figée** : au chargement d'un modèle dans le formulaire, le poste prend une copie (code, version, introduction, conclusion). Le rapport généré (aperçu, PDF) utilise CETTE copie, affichée en lecture seule dans la carte « Textes du modèle chargé », et la **journalise** (« Rapport généré depuis un modèle ») : modifier le modèle ensuite ne change pas un rapport déjà produit. Le téléchargement direct d'un modèle utilise ses textes du moment et les journalise de même.
- **Exports** : PDF (existant, désormais avec introduction et conclusion en blocs riches), HTML assaini (document autonome, politique `default-src 'none'`, aucune URL externe), texte brut, JSON du logiciel (`sigh-modele-rapport`, version de format 1).
- **Import** (JSON du logiciel) : refus nommés `MODELE_IMPORT_JSON_INVALIDE`, `_FORMAT_INCONNU`, `_VERSION_NON_SUPPORTEE`, `_TROP_GRAND` (1 Mo), puis ceux d'un modèle ordinaire (`MODELE_NOM_REQUIS`, `_SECTION_REQUISE`, `_SECTION_INCONNUE`, `_TEXTE_INVALIDE`, `_NOM_EN_DOUBLE`). Le fichier ne choisit jamais l'identité : le modèle importé est NEUF (code du poste).
- Les échanges de fichiers (`FichiersModeles`) sont injectables ; une erreur d'écriture se dit à l'écran.

## 5. Textes de consentement du bloc

`modules/m3/bloc_programmation.dart` : le champ texte simple devient l'éditeur riche (`texteRiche`, Delta). `texte` en garde la forme BRUTE, recalculée à chaque enregistrement : l'empreinte de la signature, la recherche et l'aperçu de liste n'ont pas changé. Un texte d'avant l'éditeur s'ouvre converti sans perte (`adapterExistante`). Brouillon : éditable ; **validé** : figé (refus `TEXTE_VALIDE_FIGE` inchangé) et affiché en lecture seule dans le détail. Le dossier opératoire montre au signataire le même texte en lecture seule, mis en forme. Le relais ne connaît toujours pas ces textes (opacité inchangée).

## 6. Adoption à venir (non modifiée ici) : champs texte à migrer

L'éditeur riche s'adopte par `type: TypeChamp.texteRiche` + un champ brut dérivé (voir §5) ; rien de ce qui suit n'a été touché.

- **Corps types de certificats** (écran `cfg-certificats`, `modules/cfg/cfa_pieces.dart`, « Certificats médicaux ») : aucun champ de corps de texte n'existe encore dans le code (l'écran gère types, sigles, direction émettrice et prix). À créer : `corps` du type de pièce (versionné par date, comme les textes de consentement), avec lecture seule pour un rôle sans droit (audit du 23/11 « contenu texte éditable ou non selon les rôles » : à FIXER par un geste réglable, comme `rapports_modeles_editer`).
- **M13, courriers** (`modules/m13/adm_registres.dart`) : `observations` (l. 132, courrier) ; `observation` (l. 528).
- **M13, réunions** (`adm_registres.dart`) : `ordreDuJour` (l. 252), `resolutions` (l. 254) ; compte rendu rédigé : aujourd'hui une simple case (`compteRendu`), à remplacer par un texte riche.
- **M13, vues** (`modules/m13/adm_vues.dart`) : `observations` (l. 66 et 331) ; plan de travail (`pta_vues.dart`) : `observations` (l. 604).
- **Notes de service** (écran `m13-notes-service`) : le corps de la note n'est pas saisi dans le logiciel (référence et version en vigueur seulement) ; le texte riche s'y ajoutera avec la même règle de version datée.
- Autres textes longs, hors périmètre demandé, candidats ensuite : fiches de poste RH (`rha_fiches_poste.dart`, `resume`, `savoirFaire`, `savoirEtre`…).

## 7. Preuves

- Domaine : `texte_riche_test.dart` (rendu texte, HTML, lignes PDF, assainissement hostile, refus) et `rap_modeles_test.dart` (graine, versions, archivage, refus, import/export, copie figée) ; `gestes_reserves_test` à jour ; cliquet `roles_en_dur_global_test` (+2 : origine du nouveau geste) ; cliquets `inventaire-en-dur` (A à H conformes) et `controle-identite` (0).
- Poste : `editeur_texte_riche_test.dart` (saisie, gras, cibles 36 px, lecture seule, valeur externe, contenu illisible) ; `rap_modeles_poste_test.dart` (droits par geste et fiche de rôle, versions, graine préservée, garde de la collection, motif, archivage, import, commandes absentes sans le droit, création et modification à l'écran, export HTML, copie figée) ; les tests existants du générateur (`rap_test`) passent ; cliquets `modaux_design_test` (un menu natif a été remplacé par une modale du kit), `cartes_uniformes_test`, `messages_supprimes_test`.
- Captures (harnais `capture_editeur_riche_test.dart`, `SIGH_CAPTURES=1`) : `captures-direction-2026-11-23/editeur-riche-01-modeles.png`, `-02-edition-modele.png`, `-03-modele-lecture-seule.png`.

## 8. Pas fait, à savoir

- Build Windows complet non relancé (voir §1) ; suite complète du poste non lancée (tourne ailleurs).
- `bloc_sync_poste_test` échoue sur `CONSENTEMENT_TEXTE_NON_VALIDE` : le test insère un texte sans `validation`, ce que la règle de validation du lot précédent refuse ; étranger à ce chantier, non corrigé.
- Pas de tableau, d'image, de couleur ni de police libre dans le texte riche.
- Le relais Laravel n'est pas modifié ; ni le banc Node, ni `banc:cible` n'ont été étendus à la collection `modelesRapports` (famille B ajoutée aux deux cartes de familles).
- Le mobile ne lit pas les modèles.
