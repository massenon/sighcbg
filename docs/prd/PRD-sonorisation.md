# PRD — Sonorisation personnalisée de SIGH (annonces vocales)

Version 1 du 02/12/2026 · Lot 1 · Auteur : équipe de développement · Décideur : la Direction (voir §10)

## 1. Objet et lecteurs

Doter le poste SIGH d'une **sonorisation personnalisée** : des annonces parlées, à voix humaine enregistrée, qui accompagnent le travail (accueil, notifications, stock, rendez-vous, laboratoire, caisse, sortie de patient à facturer, synchronisation, verrouillage). Le document sert à la Direction (valider le périmètre et les questions du §9), à l'administrateur système (régler le poste), aux développeurs (construire) et à la personne qui enregistrera les voix (§6.5).

## 2. Sources

| Source | Nature | Autorité |
|---|---|---|
| Instruction du décideur, 02/12/2026 (lancer le premier lot ; voix humaine enregistrée préférée ; repli synthèse vocale Windows hors ligne ; réglages par poste ; jamais de nom de patient prononcé) | Arbitrage oral consigné | Fait foi (ARBITRÉ) |
| `docs/prd/DECISIONS-2026-11-09.md`, `DECISIONS-2026-11-21.md` | Décisions de la Direction | Priment en cas de conflit |
| Code existant : canal sonore des alertes (`apps/poste/lib/shell/son_alertes.dart`, `cfb_notifications.dart`), centre de notifications, surcharges propres au poste | Existant mesuré | Référence technique |
| Charte de confidentialité du dépôt (RG-13, cloisonnement ; aucune donnée médicale dans une alerte) | Règle du projet | Invariant |

Non lu : aucune maquette ni cahier des charges ne décrit de sonorisation parlée ; tout le §6 qui n'est pas ARBITRÉ est PROPOSÉ.

## 3. Contexte et existant (mesuré)

- Le poste sait déjà **sonner** (bip engendré, `SoundPlayer` via PowerShell, profils silencieux/critique, temporisation par alerte) : c'est un canal d'alerte, sans parole, réglé à l'écran « Notifications ».
- Aucune dépendance audio n'est déclarée dans `apps/poste/pubspec.yaml` et aucune n'est disponible hors ligne dans le cache des paquets : la lecture passe par le système (PowerShell / .NET sous Windows, `espeak` sous Linux).
- Les réglages « propres à un poste » existent déjà (surcharges, jamais synchronisées) ; la Direction veut ici que **chaque poste règle sa sonorisation** (une salle d'attente n'a pas le volume d'un bureau).

## 4. Périmètre et hors-périmètre

**Dans le lot 1** : catalogue d'une vingtaine d'événements sonores ; règles de gestion en Dart pur ; service de lecture du poste (clip enregistré, sinon synthèse) ; écran de paramétrage ; branchement de six événements réels ; clips livrés par synthèse hors ligne ; procédure d'enregistrement d'une vraie voix.

| Hors périmètre | Motif | Nature |
|---|---|---|
| Prononcer un nom, un prénom, un numéro de dossier ou toute donnée de patient (« Monsieur X est attendu ») | Invariant S-1 (confidentialité) | Hors périmètre définitif |
| Appel de patient en salle d'attente, avec nom | Idem ; un appel par numéro de ticket pourrait être étudié | Plus tard, après décision (Q3) |
| Synchronisation des réglages vers la mère ou le relais | Les réglages sont par poste | Hors périmètre |
| Sonorisation de l'application mobile | Poste Windows/Linux d'abord | Plus tard |
| Clonage ou génération de voix par un service en ligne | Aucun téléchargement, aucune donnée sortante | Hors périmètre |
| Reconnaissance vocale | Sans objet | Hors périmètre |

## 5. Invariants

- **S-1** Aucune donnée nominative de patient dans une phrase parlée. Un gabarit qui contient une variable nominative (`{{nom}}`, `{{patient}}`, `{{prenom}}`, `{{agent}}`, `{{medecin}}`, `{{telephone}}`, `{{dossier}}`...) est **refusé** par un refus nommé (`code`, `motif`, `geste`). Les seules variables admises sont celles d'une liste fermée non nominative (nom de la clinique, nombre).
- **S-2** Un enregistrement humain **prend le pas** sur le clip livré, qui prend le pas sur la synthèse ; une panne de lecture ne lève jamais d'exception et ne bloque jamais le geste métier (silence + journal).
- **S-3** Aucune annonce n'est jamais la seule trace d'une alerte : cloche, badge et messages restent la source (le son est un canal).
- **S-4** Les réglages sont **paramétrables en base avec un défaut**, versionnés par date, propres au poste ; aucune constante métier n'est lue dans le code (graine du domaine seulement). Le nom de la clinique parlé vient de l'identité (`IdentiteClinique`), jamais d'un texte écrit en dur.
- **S-5** Une valeur sans source est dite « à valider » à l'écran (plage silencieuse, volume, délai anti-rafale).
- **S-6** Un événement inconnu ne produit rien (aucune phrase inventée) et se journalise.

## 6. Exigences

### 6.1 Catalogue d'événements

- **EX-01** Le catalogue donne, pour chaque événement : code stable (non renommable), libellé, phrase générique parlée, gravité (information, important, critique), catégorie. Source : instruction du 02/12/2026. Statut : ARBITRÉ.
- **EX-02** Environ vingt événements, répartis en catégories : accueil, notification, stock, rendez-vous, laboratoire, demandes, caisse, hospitalisation, synchronisation, sécurité, enquête, sauvegarde. Source : instruction du 02/12/2026 ; liste précise = proposition. Statut : PROPOSÉ (liste), ARBITRÉ (principe).
- **EX-03** La phrase de bienvenue cite le nom de la clinique pris de l'identité : « Soyez les bienvenus à la Clinique Baguidi. » Source : instruction du 02/12/2026. Statut : ARBITRÉ.

### 6.2 Règles de gestion (domaine)

- **EX-10** Refus nommé d'un gabarit à variable nominative (S-1). Statut : ARBITRÉ.
- **EX-11** Volume de 0 à 100 (0 = muet) ; une valeur hors bornes est refusée en nommant. Défaut 70, à valider. Statut : PROPOSÉ.
- **EX-12** Sourdine globale (coupe tout, y compris les événements critiques). Statut : PROPOSÉ.
- **EX-13** Activation par événement (case à cocher). Statut : ARBITRÉ (principe) / PROPOSÉ (défaut : tous actifs).
- **EX-14** Plages silencieuses : une ou plusieurs plages horaires, y compris à cheval sur minuit ; défaut 22:00–06:00, modifiable ; à valider. Statut : PROPOSÉ.
- **EX-15** Anti-rafale : jamais deux annonces du même événement à moins de N secondes ; défaut 30 s, à valider. Statut : PROPOSÉ.
- **EX-17** Avance du rappel de rendez-vous réglable par poste (défaut 15 minutes, à valider ; 0 : pas de rappel). Statut : PROPOSÉ.
- **EX-16** Chaque décision se nomme : annoncer, ou la raison du silence (`sourdine`, `evenement_desactive`, `plage_silencieuse`, `anti_rafale`, `volume_nul`, `evenement_inconnu`). Statut : PROPOSÉ.

### 6.3 Poste : lecture

- **EX-20** Ordre de résolution : (1) enregistrement personnalisé `<données>/voix/<code>.wav` ; (2) clip livré `assets/audio/voix/<code>.wav`, **à condition que la phrase pour laquelle il a été enregistré soit celle de l'événement aujourd'hui** (sinon le nom de la clinique a changé et le clip est périmé) ; (3) synthèse vocale hors ligne. Source : instruction du 02/12/2026. Statut : ARBITRÉ.
- **EX-21** Synthèse : Windows, SAPI par PowerShell (`System.Speech`) en processus séparé ; Linux, `espeak-ng` ou `espeak` s'il est présent ; sans moteur : silence et journal, jamais d'exception. Statut : ARBITRÉ.
- **EX-22** Lecture d'un WAV : `System.Media.SoundPlayer` par PowerShell en processus séparé (aucune dépendance nouvelle). Le volume est appliqué au fichier avant lecture (échelle des échantillons 16 bits). Statut : PROPOSÉ (moyen).
- **EX-23** Le service ne lit rien sous test automatisé (variable `FLUTTER_TEST`) et sait injecter un lanceur de processus. Statut : PROPOSÉ.

### 6.4 Poste : écran de paramétrage

- **EX-30** Écran « Sonorisation » du module CFG : liste des événements avec case d'activation, bouton « Écouter », « Importer un enregistrement (WAV) », « Rétablir la voix livrée » ; volume, sourdine, plages silencieuses, délai anti-rafale. Source : instruction du 02/12/2026. Statut : ARBITRÉ.
- **EX-31** Droits : administrateur système et Direction, droits de lecture/écriture de l'écran « Paramètres système ». Une commande interdite est absente, pas grisée. Statut : ARBITRÉ.
- **EX-32** Réglages versionnés par date, propres au poste (fichier `sonorisation.json` du dossier des données, jamais synchronisé) : chaque enregistrement ajoute une version ; la version en vigueur est la plus récente dont la date est atteinte. Statut : ARBITRÉ (par poste, versionné) / PROPOSÉ (fichier).
- **EX-33** Import d'un WAV : refus nommé si le fichier n'est pas un WAV PCM lisible. Statut : PROPOSÉ.

### 6.5 Événements branchés dans ce lot

- **EX-40** Bienvenue à la connexion ; notification reçue ; rupture de stock ; rappel de rendez-vous ; demande de laboratoire ; sortie à facturer. Statut : ARBITRÉ (« au moins six »).
- **EX-41** Les autres événements du catalogue sont déclarés, réglables et audibles à l'écran, branchés plus tard. Statut : PROPOSÉ.

### 6.6 Voix

- **EX-50** Les clips livrés sont une **voix de synthèse de repli** (voix Windows française installée, hors ligne), un clip par événement, format WAV 16 bits mono 22,05 kHz, silences coupés. Source : instruction du 02/12/2026 (pas d'outil de clonage disponible). Statut : ARBITRÉ.
- **EX-51** Les enregistrements humains remplaceront les clips : même nom de fichier dans `assets/audio/voix/`, ou import à l'écran (par poste). Statut : ARBITRÉ.
- **EX-52** Un script réutilisable (`tools/voix/generer-voix.ps1`) engendre les clips et leur manifeste ; la phrase d'identité est prise de l'identité du dépôt. Statut : ARBITRÉ.

#### Comment enregistrer une vraie voix

1. Matériel : micro de bonne qualité, pièce calme, distance de 15 cm, débit posé, ton chaleureux et professionnel.
2. Lire **chaque phrase du catalogue** (tableau du §6.7 et `tools/voix/phrases.json` engendré par le script), une prise par phrase, sans bruit avant ni après.
3. Format attendu : **WAV PCM 16 bits, mono, 22 050 Hz** (24 ou 44,1 kHz acceptés, mono recommandé). Conversion : `ffmpeg -i prise.m4a -ac 1 -ar 22050 -c:a pcm_s16le <code>.wav`. Couper le silence initial et final (moins de 0,2 s) ; durée visée : 1 à 6 secondes.
4. Nommer le fichier `<code>.wav` (ex. `stock_rupture.wav`).
5. Deux voies : copier dans `apps/poste/assets/audio/voix/` (remplace le clip livré pour tous les postes, à la prochaine livraison, et **mettre à jour `manifeste.json`** ou relancer le script avec `-Verifier`) ; ou, poste par poste, écran « Sonorisation » › « Importer un enregistrement (WAV) ».
6. Réécouter à l'écran (« Écouter ») au volume de la salle.

### 6.7 Catalogue proposé (phrases génériques, sans donnée de patient)

Le catalogue vit dans `packages/domaine/lib/src/sonorisation/sonorisation.dart` ; le script en tire la liste des phrases à lire.

## 7. Rôles et habilitations

| Rôle | Écran « Sonorisation » |
|---|---|
| Administrateur système | lit et écrit |
| Direction | lit et écrit |
| Tous les autres | écran absent ; ils entendent les annonces réglées sur le poste |

Les droits de l'écran sont ceux de « Paramètres système » (modèle `cfg-systeme` de la matrice engendrée, non éditée à la main : écran ajouté par `DonneesNavigation.ecransAjoutes`).

## 8. Critères de recette (parcours)

1. **Accueil** : administrateur se connecte → le poste dit « Soyez les bienvenus à la Clinique Baguidi » (clip livré, sinon synthèse) → il ouvre Sonorisation, coupe l'événement « Bienvenue », se reconnecte : silence.
2. **Stock** : un produit passe sous son seuil → le centre de notifications l'annonce → « un produit est en rupture » est dit une seule fois, pas deux fois en moins de 30 s.
3. **Silence nocturne** : à 23:00, aucune annonce ; à 07:00, annonces rétablies.
4. **Voix humaine** : importer un WAV pour « Notification reçue » → le bouton Écouter le joue ; « Rétablir la voix livrée » → retour au clip livré.
5. **Confidentialité** : essayer un gabarit « {{patient}} est attendu » dans le domaine → refus nommé `SON_DONNEE_NOMINATIVE`.
6. **Panne** : sans moteur vocal ni périphérique audio, aucune exception, une ligne de journal.

## 9. Questions ouvertes

| N° | Question | Destinataire |
|---|---|---|
| Q1 | Valeurs par défaut : plage 22:00–06:00, volume 70, anti-rafale 30 s | La Direction |
| Q2 | Faut-il que les événements critiques percent les plages silencieuses et la sourdine ? (aujourd'hui non) | La Direction |
| Q3 | Un appel de patient par numéro de ticket (sans nom) est-il souhaité ? | La Direction |
| Q4 | Qui lit les phrases à voix haute, et la voix est-elle masculine, féminine ? Accord de la personne enregistrée sur l'usage de sa voix dans le logiciel | La Direction (et la personne concernée) |
| Q5 | Libellés et formulations des phrases (registre, vouvoiement) | La Direction |
| Q6 | Langues locales (fon, dendi, bariba) pour l'accueil | La Direction |

## 10. Journal des arbitrages

| Date | Décision | Décideur |
|---|---|---|
| 02/12/2026 | Lancer le premier lot de la sonorisation | Décideur du projet |
| 02/12/2026 | Voix humaine enregistrée préférée ; repli = synthèse vocale Windows hors ligne | Décideur du projet |
| 02/12/2026 | Réglages par poste | Décideur du projet |
| 02/12/2026 | Jamais de nom de patient prononcé | Décideur du projet |
| 02/12/2026 | Créer les voix avec les outils disponibles : aucun outil de clonage ; synthèse hors ligne livrée en repli, remplaçable par enregistrement humain | Décideur du projet (consigné par l'équipe) |
