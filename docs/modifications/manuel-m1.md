# Manuel administrateur : chapitre « Poste mère et installation » (agent M1)

Date : 21/11/2026, branche `tr-m1`. Livre un chapitre autonome, sans toucher à `manuel.html` : l'assembleur l'inclut par `<!-- INCLURE ch-poste-mere.html -->`.

## Livrables
- `docs/manuels/src/admin/ch-poste-mere.html` : fragment HTML (sans `<html>`), français simple. Introduction « À qui s'adresse ce chapitre » (qui, vocabulaire, lecture des flèches, honnêteté sur les captures de démonstration), puis : première installation, connexion / mot de passe administrateur perdu / écran verrouillé, assistant « Configurations à faire avant l'utilisation » (étapes 1 à 4 et clôture), rattacher un fileul (côté mère et côté poste neuf, refus nommés), reprise d'un poste, révocation, les 27 écrans du domaine « Poste mère » (rangée par rangée : à quoi ça sert, ce qu'on voit, boutons un par un, après un clic, ce qu'il ne faut pas faire, « Si cela ne marche pas »), procédures d'exploitation (désactiver le mode mère, sauvegarder / restaurer, clé de clinique, mises à jour, mise en production). 124 figures annotées. Aucune mention « non vérifié » ; aucun style en ligne réduisant la taille du texte.
- 119 captures `docs/manuels/src/admin/captures/mere-NN-sujet.png` + `.json` de repères (numérotation propre au chapitre).
- `apps/poste/test/capture_manuel_mere_test.dart` (34 scénarios), `capture_manuel_mere_donnees.dart` (jeu de démonstration), `capture_manuel_mere_couverture_test.dart` (échoue si un écran de l'inventaire n'a pas de capture).
- `docs/modifications/manuel-m1-inventaire.md`.

## Regénérer les captures
`cd apps/poste && SIGH_CAPTURES=<dossier absolu>/docs/manuels/src/admin/captures TZ=UTC flutter test test/capture_manuel_mere_test.dart` (exécution COMPLÈTE : la numérotation NN suit l'ordre des scénarios ; pour une exécution partielle, `SIGH_NUM_DEBUT=<NN-1>`). Sans la variable, les tests sont ignorés. Les contacts d'appareils sont relatifs à l'heure du rendu (« il y a 4 min »).

## Écrans couverts
- Installation : accueil, création de l'administrateur (vide, rempli, deux refus), code de secours, assistant (vide, report, étape faite, étape 2 en cours / faite, prêt à clore, clos), fenêtre d'activation (vide, remplie, relais injoignable, secret refusé, clé trop courte, adresse invalide), les 8 écrans de configuration ouverts par l'assistant, comptes, rejoindre (vide, rempli, 7 refus nommés, reprise, attente, attente longue, rattaché), connexion, récupération du mot de passe administrateur (vide, refus, nouveau code), écran verrouillé.
- Domaine « Poste mère » : ruban, page d'accueil, et les 26 écrans (ids `mere-*`), avec les fenêtres et confirmations (appairage poste / mobile, code, révocation, renvoi, reprise, composer un lot, sauvegarde, vérification, clé / QR, restauration de clé avec refus et acceptation, réinitialisation, test du relais, secret, SMS, arrêt, désactivation, test réseau, étape de mise en service, import).

## Ce qui n'a pas pu être capturé, et pourquoi
- **La mère ne tourne pas dans les tests** : appareils, santé, sauvegardes, relais, SMS, plateforme sont des sources SIMULÉES (client HTTP simulé, `FauxMrc`, `MereDemoB`, `SourceMraSimulee`) ; le relais et le service sont des faux. Les textes, boutons et messages sont ceux du logiciel ; les refus d'activation viennent de la vraie `ActivationMere`.
- **Quatre écrans (« À traiter » consolidé, Journal des opérations, Plages et baux, Lots de tournée)** : avec le vrai client, le moteur n'expose aucune route de lecture, l'écran dit « non disponible » (capture « réelle »). La capture « exemple, source simulée » est dessinée seule (sans ruban) sur une source de démonstration.
- Écran de première installation vu dans l'état « aucun compte » seulement ; un vrai poste Windows, l'impression du code de secours (aperçu), le défilement de la fenêtre de l'assistant sur petit écran et les écrans `auth-forgot`, `auth-reset`, `auth-2fa` (domaine Système) ne sont pas capturés.
- Les huit écrans de configuration de l'étape 2 sont montrés tels que l'assistant les ouvre (vue d'ensemble) ; leur détail relève du chapitre « Configuration clinique ».
- Le résultat de l'export portable, de l'import et de « Préparer la mise à jour » (écrans du domaine Système) n'est pas capturé ici.

## Constats utiles
- **Service de la mère** : l'écran « Réseau local » dit que le service n'écoute que `127.0.0.1` ; le chapitre le formule comme règle de fonctionnement actuelle (un fileul d'une autre machine ne peut pas encore joindre la mère). Le démarrage automatique (service Windows) n'est pas livré (« non disponible »).
- Le mot de confirmation de la réinitialisation est « BAGUIDI » (l'intitulé du champ le dit), pas « CLINIQUE BAGUIDI ».
- Défaut corrigé côté test uniquement : `ServiceInstallation.detecter()` notifie de façon synchrone quand `compterAppareils` n'est pas posé (assertion « !_dirty » à l'ouverture de l'assistant) ; en production `main` le pose. Aucun code d'écran modifié.
- Les captures ont servi à relever « Version » et « Agent » des appareils : la mère ne les tient pas.

## Vérification
- PDF d'essai bâti hors dépôt (assemblage minimal `admin-essai-m1`, supprimé) : aucune cible introuvable, 149 pages, pages relues en image (flèches lisibles, fenêtres recadrées).
- `node tools/baguidi/controle-identite.mjs` : 0. `controle_noms_manuel_test.dart` et `capture_manuel_mere_couverture_test.dart` passent.
- À prévoir par l'assembleur : `ul.legende-fleches`, `span.num-rouge`, `span.tag.reel` et `.encadre.info|attention > span.titre` sont stylés dans `admin/manuel.css` ; `commun/manuel.css` ne les connaît pas (à ajouter si la feuille commune est retenue). `generer.mjs` exige `playwright` 1.50.x pour le chromium-1155 installé.
