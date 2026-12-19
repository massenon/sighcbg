# Manuel administrateur : chapitre « Le relais web » (agent M3)

## Livré

- `docs/manuels/src/admin/ch-relais-web.html` : fragment autonome (à inclure par `<!-- INCLURE ch-relais-web.html -->`). Contenu : à quoi sert le relais en français simple, ce qu'il ne fait pas, installation cPanel pas à pas, connexion, visite de chaque page du panneau (zones, boutons, messages, états vides), 15 procédures numérotées avec captures annotées et un encadré « Si cela ne marche pas » par procédure (connexion, connexion refusée, courriel de test, révocation, appairage, SMS, SMTP et message de test, consultation d'une copie, coffre de la clé, mot de passe, sauvegarde hors site, satisfaction, déconnexion), sécurité (secret de la mère, clé, phrase du coffre, mot de passe, `.env`). Numérotation interne R.1 à R.12 : l'assembleur la renumérote.
- `tools/manuel/capturer-relais.mjs` : relais RÉEL jetable (SQLite hors dépôt, `.env` engendré, faux serveur SMTP local), peuplé par les vraies routes d'API (mère, deux mobiles, enveloppes, copie chiffrée lisible avec une clé de démonstration tirée au hasard, indicateurs, instantané signé, SMS, lien de satisfaction, copies hors site), 50 captures `relais-NN-sujet.png` + `.json` de repères dans `docs/manuels/src/admin/captures/` (1440 px, thème clair, ×2 ; variantes 390 px). Test de couverture : le script échoue si une route GET `panneau.*` (via `php artisan route:list`) ou une entrée de l'inventaire n'a pas son PNG ; `--verifier` ne fait que ce test.
- `docs/modifications/manuel-m3-inventaire.md` : inventaire des pages.

## Faits à connaître (écarts avec ce que demandait le brief)

- **Générer un code d'appairage** : ce n'est pas une page du relais (console de la mère, route `POST /mere/code`). Le chapitre le dit ; la capture montre le code reçu au relais (« Valide »).
- **Réglages SMS** : ils ne sont pas à l'écran. Le fournisseur (`journal` / `http` / `twilio` / `vonage`) se règle dans le `.env` ; le panneau n'a qu'une carte de lecture « SMS du relais » (page Comptes superadmin). Captures : pilote journal (file de 3, puis 3 envoyés), et pilote `vonage` SANS identifiants (paramètres manquants nommés) : aucun compte inventé.
- **Rotation de la clé** : le relais ne la détient pas ni ne la fait tourner. Le chapitre décrit la rotation du secret de la mère (`.env` des deux côtés), la réinscription du coffre après rotation de la clé, et la parcours coffre de récupération par courriel (capturé de bout en bout : le coffre est réellement envoyé au faux SMTP puis collé).
- **Mot de passe superadmin** : œil afficher/masquer sur connexion, changement de mot de passe, SMTP et clé. Limite des essais : 6 par minute.
- Taille de bloc par défaut de la sauvegarde hors site : 2 Mio dans le code (le texte de l'ancien manuel disait 1 Mio) ; le chapitre ne la chiffre pas.
- Page 404 : page standard de Laravel en anglais (non personnalisée) ; mise en évidence au chapitre.
- Double facteur : colonne « Non activé » (non disponible).
- Anciennes images `images/brut/relais-*.png` (rendu Blade à données factices) : non reprises par ce chapitre.

## Environnement et limites (pour mémoire, pas pour le manuel)

- Relais exécuté sous PHP 8.3, SQLite, Laravel 12 installé par `composer install` (long sous Windows : autoload). PostgreSQL non utilisé. Navigateur : Chromium 133 (revision 1155) via `executablePath` avec Playwright 1.55 installé hors dépôt (`%TEMP%\pw3`) ; Playwright 1.50.1 (`%TEMP%\pw3b`) pour `generer.mjs` qui lance Chromium par défaut.
- Non éprouvés : hébergement cPanel réel, fournisseur SMS réel, messagerie SMTP réelle (un faux serveur local a servi), autres navigateurs.
- Le serveur `php artisan serve` du script est arrêté par `taskkill /T` sur son PID ; `.env` généré (ignoré par git) porte le marqueur du script.
- Données : tous les noms, numéros (`+2290100000x`) et la clé sont fictifs ; le mot de passe de démonstration visible sur certaines captures est propre à ce relais jetable.
