# Essais de parcours

Source : `docs/prd/DECISIONS-2026-11-21.md`, section « Demandes du 25/11/2026 (suite 2) », ligne « Simulations et essais demandés » : « ÉPROUVER par des essais automatisés, puis à l'essai piloté ».

Un essai de parcours enchaîne les vraies pièces : la vraie mère (`packages/sync_dart`), le vrai relais Laravel (`php -S` sur un port libre, base SQLite jetable, migrations jouées), la vraie console ou les vrais écrans du poste, et le vrai moteur du fileul ou du mobile. Un faux réseau (mandataire HTTP qu'on coupe) sert quand il le faut. Chaque essai vérifie les refus nommés (code, motif, geste) et l'absence de secret en clair dans les journaux.

## Prérequis

- Flutter (`flutter.bat` sous Windows), `TZ=UTC`.
- PHP 8.2 ou plus dans le `PATH`, et `apps/web/vendor` présent (`composer install`, ou copie du dossier du dépôt principal, il est ignoré par git). Sans eux, les essais qui ont besoin du relais sont **ignorés avec leur raison**. Les autres tournent quand même.
- Des ports libres : chaque essai demande un port au système (port 0). Aucun essai ne touche au port 8000, au service installé (port 9000, `C:\Program Files\SIGH-CBG`, `%LOCALAPPDATA%\SIGHCBG`) ni à l'émulateur Android.
- **Un fichier à la fois** (mémoire). Jamais la suite complète en parallèle.

## Liste des essais

Durées mesurées le 25/11/2026 sur le poste de développement, compilation comprise (environ 20 à 60 s de plus au premier lancement).

| Thème | Commande (depuis `apps/poste`, sauf mention) | Durée | Relais réel |
|---|---|---|---|
| (a) Appairage d'un poste fileul : code émis à la console (fenêtre affichée), réseau local puis relais seul, compte attribué, première connexion, pastille « En attente du premier échange » puis « Synchronisé », ligne du tableau | `flutter test test/parcours/parcours_appairage_fileul_test.dart` | ≈ 3 min | oui |
| (b) Paramètres fiscaux, comptables et obligations : saisie, validation, version datée, assistant « Configurations à faire », MECeF « Rien à changer », diffusion chiffrée au fileul par le relais | `flutter test test/parcours/parcours_parametres_fiscaux_test.dart` | ≈ 1 min | diffusion seulement |
| (c) Aide de l'assistant : neuf fiches en attente de validation, recherche, refus `PAS_DE_FICHE`, citation d'une fiche validée, droits | `flutter test test/parcours/parcours_aide_assistant_test.dart` | ≈ 25 s | non |
| (d) Relais web : écran « Relais en ligne », « Tester la liaison » (joignable, injoignable, secret faux), activation (secret faux, relais injoignable, mère déjà active, remplacement de la mère, audit) | `flutter test test/parcours/parcours_relais_web_test.dart` | ≈ 1 min 30 | oui |
| (e) Code d'appairage d'un mobile : fenêtre (code, clé, Copier, Imprimer, QR), appairage par le moteur mobile | `flutter test test/parcours/parcours_code_mobile_qr_test.dart` | ≈ 55 s | oui |
| (e) côté application mobile : appairage par `MoteurMobileSync` | depuis `apps/mobile` : `flutter test test/parcours_appairage_mobile_test.dart` | ≈ 1 min 10 | oui |
| (f) Clé de la clinique : empreinte lisible, attestation de la copie papier, restauration sur un poste neuf, `CLINIQUE_NON_RECONNUE` | `flutter test test/parcours/parcours_cle_clinique_test.dart` | ≈ 30 s | non |
| (g) Plages de numéros et baux de stock de deux postes, RG-03 | `flutter test test/parcours/parcours_plages_baux_test.dart` | ≈ 35 s | non |
| (h) Réseau local : écran (port, adresse, pare-feu, accès TCP), bascule `les_deux` local → relais → local, mère coupée puis revenue | `flutter test test/parcours/parcours_reseau_local_test.dart` | ≈ 1 min 40 | bascule seulement |

Les outils partagés sont dans `apps/poste/test/parcours/outils_parcours.dart` : `RelaisPhp`, `Mandataire`, `appelerHttp`, `attendreEtat`, `sansSecretEnClair`. Ce fichier n'est pas un essai. L'essai mobile l'importe par chemin relatif.

## Essais ignorés exprès

- (e) « le QR de la clé de la clinique est AFFICHÉ » : ignoré tant que `mra_supervision.dart` contient encore « QR de la clé : non disponible ». Le QR est en cours chez `tr-t69`. L'essai repart de lui-même dès que ce texte disparaît.
- (b) « la modale “Configurations à faire” s'ouvre sans erreur quand la mère ne sait pas compter ses appareils » : il reproduit un défaut signalé (`docs/modifications/essais-parcours-25-11.md`, défaut 3). Retirer `skip: true` une fois le correctif livré.

## Limites

- L'alerte « Aucun échange réussi depuis N min » de l'écran « Relais en ligne » (plus de 5 min) n'est pas reproduite. La mère n'a pas d'horloge injectable, et son battement réécrit la date du dernier échange toutes les 300 ms. L'essai vérifie à la place l'échec nommé de la liaison. Côté relais, l'alerte de silence (mère silencieuse) est éprouvée par le remplacement de la mère.
- Le test d'accès « depuis un autre poste » se lance depuis la même machine, par l'adresse IPv4 du réseau local. Un vrai second poste, le pare-feu Windows et le profil réseau ne sont pas éprouvés.
- La diffusion fiscale part d'une fiche journalisée à la mère (`Mere.journaliser`). Le pont d'activité de la coque du poste mère n'est pas monté.
- (d) : un échec isolé de l'essai d'activation (remplacement de la mère) a été vu une fois sur quatre lancements complets. La cause n'a pas été établie. Les trois autres lancements, et le lancement isolé, ont réussi.
