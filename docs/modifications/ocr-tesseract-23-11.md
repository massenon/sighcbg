# Moteur OCR local Tesseract embarqué (23/11/2026)

Décision de la Direction (T, confirmée le 23/11/2026 au soir) : le moteur de lecture des scans est **Tesseract**, embarqué dans l'installateur du poste, **actif d'office** dès qu'il est présent ; le texte lu est conservé **sans limite**.

## Ce qui existait

Le service `OcrPoste` (file locale, lectures immuables synchronisées, correction signée, réglage décidé à la mère) et l'interface `MoteurOcr` existaient, sans moteur. Rien de cela n'est changé : le moteur s'y branche.

## Ce qui est livré

| Pièce | Fichier |
|---|---|
| Moteur `MoteurTesseract` : détection (`{app}\ocr\tesseract.exe` ou variable `SIGH_OCR_TESSERACT`), version lue par `--version`, langues `fra` et `eng` selon `tessdata\`, lancement en processus, lecture de la sortie TSV (texte par ligne et paragraphe, confiance par mot) | `apps/poste/lib/documents/moteur_tesseract.dart` |
| Lanceur injectable `MoteurTesseract.lanceur` (comme `CfbAudio.lanceur`) : **aucun processus sous `flutter test`** | idem |
| Réglage par défaut « actif si moteur détecté » : tant que la mère n'a rien réglé, la lecture est active avec Tesseract ; un réglage daté posé à la mère l'emporte (elle peut désactiver) ; sans moteur, lecture désactivée et raison dite à l'écran (carte « Lecture des scans ») | `OcrPoste.reglage`, `OcrPoste.detecterTesseract`, `ocr_ui.dart`, `main.dart` |
| Texte conservé sans limite : plus de troncature à 20 000 caractères ni 4 000 mots, plus de refus `TEXTE_TROP_LONG` (les indicateurs `brutTronque` et `motsTronques` restent, à faux) | `doc_ocr.dart`, `doc_ocr_correction.dart` |
| Récupération des binaires, empreinte vérifiée, extraction | `tools/ocr/telecharger-tesseract.mjs` (+ test) |
| Copie sous `{app}\ocr\` | `apps/poste/installer/sigh_poste.iss` (section `[Files]`) |
| Étape de préparation de `build_windows.bat` (`SIGH_OCR=aucun` pour construire sans moteur) | `apps/poste/build_windows.bat` |

Les binaires ne sont **pas** dans le dépôt : `tools/ocr/.cache/` et `apps/poste/installer/ocr/` sont ignorés par `.gitignore`.

Zone du document : la lecture est faite chez le poste qui a le droit de lire la zone du scan (inchangé) ; le texte lu voyage vers tous les postes, **seul l'affichage est de zone** (inchangé). Relance et correction : réservées à qui peut écrire sur l'écran de la pièce (inchangé).

## Sources et empreintes (SHA-256)

| Fichier | Source | SHA-256 |
|---|---|---|
| `tesseract-ocr-w64-setup-5.4.0.20240606.exe` (build Windows UB Mannheim, Tesseract 5.4.0, Apache 2.0) | https://github.com/UB-Mannheim/tesseract/releases/tag/v5.4.0.20240606 | `c885fff6998e0608ba4bb8ab51436e1c6775c2bafc2559a19b423e18678b60c9` |
| `fra.traineddata` (tessdata_fast 4.1.0) | https://github.com/tesseract-ocr/tessdata_fast/tree/4.1.0 | `ced037562e8c80c13122dece28dd477d399af80911a28791a66a63ac1e3445ca` |
| `eng.traineddata` (tessdata_fast 4.1.0) | idem | `7d4322bd2a7749724879683fc3912cb542f19906c83bcc1a52132556427170b2` |

Ces empreintes ont été calculées sur des fichiers réellement téléchargés depuis ces adresses le 23/11/2026 ; le script refuse tout fichier dont l'empreinte diffère (`EMPREINTE_DIFFERENTE`).

## Limites, dites

- **L'extraction de l'installateur UB Mannheim (NSIS) n'a pas été exécutée ici** (l'environnement a refusé de lancer un programme téléchargé). Le script l'attend de 7-Zip (`7z.exe` dans le PATH ou `C:\Program Files\7-Zip`) ; à vérifier au premier `node tools/ocr/telecharger-tesseract.mjs`. `build_windows.bat` n'a pas été lancé.
- Le téléchargement et les empreintes sont, eux, vérifiés.
- **Aucun vrai scan n'a été lu par un vrai Tesseract** : les tests utilisent un faux lanceur. La qualité de lecture reste à mesurer sur les trois scans d'essai (dossier propre au poste, hors dépôt).
- **PDF scanné** : Tesseract ne lit que des images ; la lecture page par page demande un `RendeurPages` (PDF vers images) que le poste ne fournit pas encore. Sans lui, refus nommé `RENDU_PAGES_ABSENT` (geste : déposer le scan en image). Les images PNG, JPEG et WebP sont lues.
- Le chemin « réglé » du moteur est la variable d'environnement `SIGH_OCR_TESSERACT` (pas encore d'écran).
