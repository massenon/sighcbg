# Inventaire des pages du relais web (manuel administrateur, chapitre « Le relais web »)

Source : `apps/web/routes/*.php`, `resources/views/**`, `app/Livewire/Panneau/**`. Toutes les pages du panneau sont derrière `auth` + `superadmin` (sauf la connexion, réservée aux invités) ; la page de satisfaction est publique. Le test de couverture est dans `tools/manuel/capturer-relais.mjs` (constante `INVENTAIRE`, option `--verifier`) : il échoue si une route GET `panneau.*` ou une entrée ci-dessous n'a pas son PNG.

Les captures sont **générées** (relais réel Laravel + Livewire, base SQLite jetable, données fictives, peuplement par les vraies routes d'API), dans `docs/manuels/src/admin/captures/relais-NN-sujet.png` (+ `.json` de repères). Anciennes images du manuel actuel (`images/brut/relais-*.png`) : rendu Blade à données factices, non réelles ; elles sont remplacées.

| Page | URL | Rôle | Vide / rempli | Captures (préfixe `relais-`) |
|---|---|---|---|---|
| Connexion | `/panneau/connexion` | invité | formulaire ; refus « Identifiants refusés. » ; œil ; limite 6 essais par minute | 01, 02 (390 px), 03 (refusée), 04 (œil), 49 (après déconnexion) |
| Tableau de bord du relais | `/panneau` (`panneau.tableau`) | superadmin | « Jamais vue / Silencieuse / En ligne », volumes, alertes ; vide : « Aucune alerte levée », « Aucun indicateur reçu » | 05 |
| Tableau de bord de la clinique | `/panneau/clinique` | superadmin | vide : « Jamais publié » ; rempli : fraîcheur, cartes, courbe, postes | 06 |
| Synchronisation | `/panneau/synchronisation` | superadmin | mère, fileuls, mobiles, historique filtrable ; vides : « Non publié », « Aucun mobile appairé » | 07, 08 |
| Alertes et notifications | `/panneau/alertes` | superadmin | règles ; bouton « Envoyer un courriel de test » | 09, 10 |
| Appareils | `/panneau/appareils` | superadmin | vide : « Aucun appareil appairé » ; bouton « Révoquer » (confirmation) | 11, 12 |
| Boîtes aux lettres | `/panneau/boites` | superadmin | vide : « Aucune boîte » | 13 |
| Codes d'appairage | `/panneau/codes` | superadmin | lecture seule (le code se génère sur la mère) ; vide : « Aucun code déclaré » | 14, 15 |
| Indicateurs reçus | `/panneau/indicateurs` | superadmin | dernier envoi + historique 24 h | 16 |
| Consultation des copies | `/panneau/consultation` | superadmin | clé saisie dans le navigateur, coffre, recherche, pagination ; vide : « Aucune copie reçue. » | 17, 18 (clé fausse), 19, 20, 21 (coffre) |
| Journal d'audit du relais | `/panneau/journal` | superadmin | vide : « Journal vide. » | 22 |
| Comptes superadmin | `/panneau/superadmin` | superadmin | comptes, sessions, carte « SMS du relais » (lecture seule), changement de mot de passe (œil) | 23 à 29 |
| Preuve d'opacité | `/panneau/opacite` | superadmin | mesures | 30 |
| Paramètres du relais | `/panneau/parametres` | superadmin | paramètres `.env` (lecture), seuils de synchronisation, SMTP (+ test), récupération de la clé par courriel | 31 à 38 |
| Hébergement | `/panneau/hebergement` | superadmin | PHP, base, cron, disque, contrôles | 39 |
| Sauvegarde du relais | `/panneau/sauvegarde` | superadmin | exports, hors site, limites | 40 à 43 |
| Questionnaire de satisfaction | `/satisfaction/{jeton}` | public | formulaire, « Merci », jeton invalide (même réponse pour inconnu, expiré, révoqué) | 44, 45 (390 px), 46, 47 |
| Menu étroit (tiroir) | toute page sous 1 024 px | superadmin | bouton menu | 48 |
| Déconnexion, erreur | `POST /panneau/deconnexion`, URL inconnue | superadmin | retour à la connexion ; page 404 de Laravel (en anglais, non personnalisée) | 49, 50 |

Points d'API JSON appelés par les pages (pas des pages) : `/panneau/consultation/appareils|enveloppes|reglage`, `/panneau/smtp`, `/panneau/smtp/test`, `/panneau/consultation/coffre/envoyer`. Routes de la mère et des mobiles (`/mere/*`, `/appairage`, `/depot`, `/releve`, `/sauvegarde/*`, `/mere/sms*`, `/mere/satisfaction/*`) : sans écran, appelées par le logiciel. `welcome.blade.php` n'est pas servie (`/` renvoie au panneau).

Absent du relais (dit au manuel) : générer un code d'appairage (console de la mère), régler le fournisseur SMS (fichier `.env`), faire tourner la clé de la clinique (mère ; le relais ne la détient pas), régler la sauvegarde hors site côté poste (mère).
