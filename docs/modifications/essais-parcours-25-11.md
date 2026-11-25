# Essais de parcours du 25/11/2026 : défauts trouvés (`tr-t70`)

Source : `docs/prd/DECISIONS-2026-11-21.md`, « Demandes du 25/11/2026 (suite 2) », ligne « Simulations et essais demandés ». Les essais et leurs commandes sont listés dans `docs/guides/ESSAIS-DE-PARCOURS.md`.

## Défauts corrigés (commits séparés)

| # | Défaut révélé | Essai | Correctif |
|---|---|---|---|
| 1 | Sur la vraie mère, « Tester la liaison » (écran « Relais en ligne ») répondait toujours « Le test de liaison n'est pas proposé par le service de la mère ». La source réelle (`MrbSourceClient`) ne branchait pas le test. « Dernier battement » restait « non disponible ». | (d) | `MrbSourceClient.testerLiaison` appelle `POST /admin/synchro/envoyer` (battement puis remise de ce qui attend). `dernierBattement` lit `GET /admin/synchro/liaison`. Un service plus ancien (404) laisse « non disponible ». |
| 2 | Un secret refusé par le relais remontait `mere_requise`, sans motif ni geste. | (d) | `Pont._manuel` le nomme `secret_invalide`, comme à l'activation. Motif : « Le relais refuse le secret de la mère. » Geste : vérifier `RELAIS_SECRET_MERE`. `mrbCause` dit maintenant le geste de la mère. |
| 3 | Sur la vraie mère, l'écran « Clé de clinique » affichait « non disponible » pour l'empreinte (« Le service de la mère ne publie pas l'empreinte de sa clé »), alors que la mère la connaît. | (f) | Nouvelle route `GET /admin/cle/empreinte` (SHA-256, jamais la clé). `MrbSourceClient.empreinteCle` la lit. Un service plus ancien (404) laisse « non disponible ». |
| 4 | Le refus `bail_insuffisant` du poste (vente au-delà du quota local) n'avait pas de geste. | (g) | Geste ajouté : « Demander un bail plus grand à la mère (réseau local ou relais), ou vendre au plus le reste du quota local. » |

Commits : `974586b3` (1 à 3), `fbe7b446` (4). L'essai `mere_b_test` (adaptateur sur le service réel) est mis à jour : il verrouillait l'ancien « non disponible sans appel ».

## Défaut signalé, non corrigé (fichiers de `tr-t69`)

**La modale « Configurations à faire » ne se construit pas quand le service ne sait pas compter les appareils.**

- Quand : `compterAppareils` est nul. C'est le cas d'une mère dont l'activation est **reportée** faute de relais : `main.dart` ne pose `compterAppareils` qu'après l'activation.
- Cause : `initState` de la modale appelle `service.detecter()`. Sans compteur, `detecter()` ne passe par aucun `await` et appelle `notifyListeners()` **synchronement**, pendant la construction. Le `ListenableBuilder` parent est alors marqué pendant la construction (assertion `'!_dirty'`), et le corps de la modale n'est pas construit.
- Reproduction : `parcours_parametres_fiscaux_test.dart`, essai ignoré (`skip: true`). Il échoue sur `'!_dirty'` quand on retire `skip`.
- Toujours présent dans la branche `tr-t69` au 25/11/2026 (`e4e02967`).
- Correctif proposé (une ligne, au choix) :
  - dans `ins_modale.dart`, remplacer `unawaited(service.detecter())` de `initState` par `WidgetsBinding.instance.addPostFrameCallback((_) => service.detecter())` ;
  - ou, dans `ServiceInstallation.detecter()`, commencer par `await Future<void>.value();`.

## Constats sans correctif

- **« Copier » sur l'écran « Clé de clinique »** : l'écran n'a pas de bouton pour copier l'empreinte. La copie papier se fait par l'attestation (détenteur, scellé, contrôlé par). Le poste dispose de « Copier la clé » dans la fenêtre du code d'un mobile (`tr-t69`).
- **« À valider »** : l'écran des fiches d'aide marque les neuf fiches « Écrite, en attente de validation ». C'est l'état demandé, sous un autre libellé.
- **Pastille après un « Envoyer » refusé** : un « Envoyer » refusé (mère arrêtée) ne fait pas passer la pastille à « Hors ligne ». C'est la boucle du moteur qui le fait au tour suivant. Ce n'est pas un défaut : dans l'application, la boucle tourne toujours.
- **Profil du mobile** : il arrive parfois après les 10 s d'attente de `MoteurMobileSync.appairer`. L'écran le guette ensuite par `actualiser`. L'essai attend cet état.

## Vérifié

Les dix fichiers d'essai, un à la fois (voir le guide), et `mere_b_test`, `packages/sync_dart/test/liaison_relais_mere_test.dart`. Les cliquets sont relancés au moment de la livraison (voir le journal).

## Non vérifié

- La suite complète du poste.
- L'installation release.
- Un vrai second poste sur le réseau, et le pare-feu Windows.
- L'alerte « Aucun échange réussi depuis N min » de la mère (pas d'horloge injectable).
- PostgreSQL pour la mère.
- Le QR de `tr-t69` : son essai est prêt, mais il est ignoré tant que le QR n'est pas livré.
