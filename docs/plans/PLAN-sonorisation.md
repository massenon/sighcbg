# PLAN — Sonorisation personnalisée (lot 1)

Source : `docs/prd/PRD-sonorisation.md` (EX-01 à EX-52, invariants S-1 à S-6) · Estimation : une journée · Branche : branche courante, rien n'est commité.

## Résultat attendu

Le poste dit, en voix enregistrée (repli : voix livrée, puis synthèse Windows hors ligne), les événements du catalogue ; l'administrateur système et la Direction règlent par poste l'activation, le volume, la sourdine, les plages silencieuses, l'anti-rafale, et importent une voix humaine. Six événements réels sont branchés. Prouvé par : tests du domaine, tests du poste (service, branchements, écran), contrôle d'identité à 0, cliquet des valeurs en dur conforme.

## Étapes

### Étape 1 — Règles de gestion en Dart pur
- Fichiers : `packages/domaine/lib/src/sonorisation/sonorisation.dart` (nouveau), export dans `packages/domaine/lib/sigh_domaine.dart`, `packages/domaine/test/sonorisation_test.dart` (nouveau).
- Ce qu'on fait : catalogue (≈ 23 événements, code stable), refus nommé d'un gabarit nominatif (`SON_DONNEE_NOMINATIVE`), réglages (volume 0–100, sourdine, plages à cheval sur minuit, activation par événement, anti-rafale), versions datées, moteur de décision à raisons nommées.
- Pièges à éviter : aucune constante de clinique ; le nom de la clinique est une variable `{{clinique}}`, jamais un texte ; `sdk >=3.4` (pas d'éléments `?x` de collection).
- Vérification : `cd packages/domaine && dart test test/sonorisation_test.dart` → tout vert.
- Peut être livrée seule : oui.

### Étape 2 — Service de lecture du poste
- Fichiers : `apps/poste/lib/sonorisation/sonorisation_poste.dart` (nouveau).
- Ce qu'on fait : résolution enregistrement personnalisé → clip livré (si la phrase du manifeste est celle d'aujourd'hui) → synthèse (SAPI par PowerShell ; `espeak-ng` / `espeak` sous Linux) → silence + journal ; lecture WAV par `System.Media.SoundPlayer` en processus séparé (aucune dépendance ajoutée : le cache des paquets ne contient aucun lecteur audio) ; volume appliqué aux échantillons ; réglages dans `<données>/sonorisation.json` ; import/rétablissement des WAV dans `<données>/voix/`.
- Pièges à éviter : jamais d'exception ni d'attente d'un geste métier ; aucun processus sous `FLUTTER_TEST` ; un code d'événement ne sort jamais du dossier des voix.
- Vérification : `flutter test test/sonorisation_test.dart` (groupes « service »).
- Peut être livrée seule : oui.

### Étape 3 — Branchement de six événements réels
- Fichiers : `apps/poste/lib/sonorisation/branchements_sonorisation.dart` (nouveau) ; `apps/poste/lib/shell/coque.dart` (éditions ciblées : bienvenue à la connexion, alertes sonnées, branche du magasin).
- Ce qu'on fait : bienvenue (connexion), notification reçue, rupture de stock (alerte de stock critique), demande de laboratoire (alerte de prélèvement), rappel de rendez-vous (minuterie de 60 s), sortie à facturer (admission passée à « sortie », profil qui facture seulement).
- Pièges à éviter : ne pas toucher les fichiers des autres lots (facture de sortie, bloc de sorties) : on écoute la collection, on ne modifie pas l'écran ; rien n'est annoncé à l'ouverture pour ce qui existe déjà.
- Vérification : `flutter test test/sonorisation_test.dart` (groupe « branchements »), `flutter test test/coque_test.dart`.
- Peut être livrée seule : oui (après l'étape 2).

### Étape 4 — Écran « Sonorisation » et droits
- Fichiers : `apps/poste/lib/modules/cfg/cfg_sonorisation.dart` (nouveau), `registre_cfg.dart`, `apps/poste/lib/core/donnees_navigation.dart` (`ecransAjoutes`, `_fichesAjoutees` : droits dérivés de `cfg-systeme`, aucune édition de `rbac.json` ni du manifeste engendrés).
- Ce qu'on fait : liste par catégorie, case d'activation, « Écouter », « Importer un enregistrement (WAV) », « Rétablir la voix livrée », volume, sourdine, plages, anti-rafale ; enregistrement = nouvelle version datée.
- Pièges à éviter : texte jamais sous 11 pt, couleurs des jetons, une commande interdite est absente.
- Vérification : `flutter test test/sonorisation_test.dart` (groupe « écran »), `flutter test test/adaptations_navigation_test.dart`.
- Peut être livrée seule : oui.

### Étape 5 — Voix livrées
- Fichiers : `tools/voix/generer-voix.ps1`, `tools/voix/phrases.json` (engendré), `apps/poste/assets/audio/voix/*.wav` et `manifeste.json` (engendrés), `apps/poste/pubspec.yaml` (dossier d'assets).
- Ce qu'on fait : synthèse hors ligne avec la voix Windows française installée, ffmpeg (silences coupés, niveau normalisé, WAV 16 bits mono 22,05 kHz), un clip par événement ; la phrase d'identité cite le nom pris de l'identité du dépôt.
- Pièges à éviter : aucun téléchargement ; le script lit le catalogue du domaine (une source) ; manifeste sans BOM.
- Vérification : `powershell -File tools/voix/generer-voix.ps1 -Verifier` → « Tous les clips sont présents et à jour ».
- Peut être livrée seule : oui.

### Étape 6 — Garde-fous du dépôt
- Vérification : `node tools/baguidi/controle-identite.mjs` → 0 ; `node tools/baguidi/inventaire-en-dur.mjs --cliquet --famille=A,B,C,D,E,G,H` → conforme ; `flutter analyze` ciblé ; `dart test` ciblé.

### Étape 7 — Documentation
- Fichiers : `docs/prd/PRD-sonorisation.md`, ce plan ; recette manuelle du PRD §8.

## Schéma et données
Aucune base, aucune VERSION : les réglages sont un fichier local du poste (jamais synchronisé, jamais envoyé au relais). Poids des clips livrés : ≈ 3 Mo.

## Synchronisation
Aucune opération du journal, aucune famille de fusion : les réglages sont propres au poste (décision du 02/12/2026). Aucun invariant RG-03/RG-10 touché : pas d'étape de banc à deux postes.

## Hors périmètre de ce plan
Appel nominatif de patient (exclu par S-1), sonorisation du mobile, voix humaine réelle (à enregistrer, PRD §6.6), branchement des événements restants (synchronisation, sauvegarde, verrouillage, enquête, caisse), clonage de voix.

## Risques

| Risque | Signal précoce | Parade |
|---|---|---|
| Voix Windows française absente d'un poste | L'écran dit « Synthèse vocale du système » sans son | Les clips livrés couvrent le cas ; sinon silence + journal |
| PowerShell lent au premier appel | Annonce en retard de 1 à 2 s | Lecture lancée en arrière-plan, jamais attendue |
| Annonce qui pourrait citer un patient | — | Refus nommé du domaine + test sur tout le catalogue |
| Doublon son/voix | Bip puis voix | Voix courte, anti-rafale ; le bip reste réglable à « Notifications » |
| Collision avec les autres lots (coque, navigation) | Conflit de fusion | Éditions ciblées, aucune modification des fichiers de facturation |

## Définition de « fini »
Tests ciblés du domaine et du poste verts, `flutter analyze` sans erreur sur les fichiers touchés, contrôle d'identité à 0, cliquet conforme, clips vérifiés par `-Verifier`, PRD et plan écrits. Non fait : suite complète du poste, installateur, enregistrement humain.
