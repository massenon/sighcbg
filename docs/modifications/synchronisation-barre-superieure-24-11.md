# Pastille « Hors ligne » corrigée et icône de synchronisation dans la barre supérieure (24/11/2026)

Demandes de la Direction du 24/11/2026 : « Barre supérieure / Synchronisation » et « Pastille « Hors ligne » alors que la mère est activée » (`docs/prd/DECISIONS-2026-11-21.md`, dernière section). Captures : `docs/modifications/captures-direction-2026-11-24/134-synchro-modale-a-jour.png`, `135-synchro-modale-envoi.png`, `136-synchro-modale-echec.png`.

## 1. La cause de « Hors ligne · depuis 50 min »

La mère n'était pas en cause : elle bat vers le relais toutes les 300 ms (`Pont.demarrer`, `POST /mere/battement`) et le relais répondait. C'est la **pastille** qui lisait le mauvais état. `main.dart` donnait à la coque `moteur.source()`, la source du **moteur de fileul** embarqué, quel que soit le rôle du poste. Sur une mère (et sur un poste jamais rattaché), ce moteur n'est appairé à personne : chaque cycle échoue, il se lit « hors ligne » depuis son démarrage. La pastille mesurait donc une liaison qui n'existe pas.

## 2. Ce que la pastille juge désormais

| Poste | Liaison jugée | « Hors ligne » quand | Source |
|---|---|---|---|
| Mère | mère vers relais | le relais ne répond plus (dernier échange réussi trop ancien, jugement du domaine `synchroJugerMere`, seuils réglés 2 min en retard, 5 min silencieux) ou la mère n'est pas activée sur ce poste (service local muet, code `mere_non_activee`) | `GET /admin/synchro/liaison` |
| Fileul appairé | ce poste vers la mère | la mère ne répond pas | moteur de fileul (`GET /etat`, dernier cycle réussi) |
| Poste jamais appairé, ou mère sans relais | aucune | jamais : « Autonome » (ce n'est pas une panne) | `appaire` du moteur, `actif` du relais |

« Hors ligne depuis N min » compte à partir du **dernier échange réussi** quand il est connu, pas du démarrage du moteur.

Moteur (`packages/sync_dart`) : `liaisonRelaisMere` (une lecture, sans appel réseau : dernier échange réussi, jugement, reste à répliquer, dernier échec nommé), `Pont.dernierEchecRelais` (code et motif en français : `relais_injoignable`, `relais_ne_repond_pas`, ou le code du relais), `Pont.dernierEchangeRelaisMs`.

## 3. L'icône et la fenêtre « Synchronisation »

- **Icône** (`barre-synchro`, à côté de la cloche) : couleur et point selon l'état (vert à jour, bleu envoi en cours, rouge échec, orange en retard ou hors ligne, gris-bleu autonome) ; libellé lu aux lecteurs d'écran ; Entrée ou Espace l'ouvre.
- **Fenêtre** (`afficherModale` du kit, `shell/modal_synchronisation.dart`) : l'état global, la dernière synchronisation réussie datée (« il y a 3 min »), le nombre d'éléments en attente d'envoi, les échecs récents avec leur code nommé, leur motif en français courant et le geste qui les corrige, puis les boutons.
- **Boutons** : « Actualiser » (relit l'état, ouvert à tous) ; « Envoyer » ; « Recevoir » ; « Envoi sur tous les postes fileuls » (**mère seule**, absent d'un fileul) ; « Détails » (ouvre l'écran complet `mere-synchronisation` ou `cfg-synchronisation`, s'il est ouvert au rôle).
- **Un clic ne bloque jamais l'écran** : le geste part en tâche asynchrone, la fenêtre dit « Envoi en cours » (indicateur), reste utilisable, puis affiche la réussite ou le refus nommé (code, motif, geste). Un seul geste à la fois ; pas de double clic.
- **Mère** : « Envoyer » = battement d'épreuve, diffusion des droits, dépôts vers les téléphones, réplication du journal ; « Recevoir » = relève des dépôts des téléphones. Un relais muet est refusé (`relais_injoignable`, `relais_ne_repond_pas`, `relais_non_configure`), jamais « envoyé » à vide.
- **Fileul** : « Envoyer » et « Recevoir » passent par la même file que la boucle permanente (`Fileul.echangerMaintenant`), jamais deux lectures du journal entremêlées ; refus nommés `poste_suspendu`, `mere_injoignable`, `mere_ne_repond_pas`.
- **« Envoi sur tous les postes fileuls »** (`POST /admin/synchro/fileuls`) : la mère inscrit la demande (date, journal technique) puis attend au plus 4 s que chaque fileul actif se manifeste. Un fileul ne reçoit pas d'ordre : sa boucle permanente envoie puis reçoit au plus toutes les secondes ; la demande mesure donc la réponse de chaque poste. Résultat par poste ; un poste muet est nommé (`poste_ne_repond_pas`, `poste_jamais_vu`) avec son geste.

## 4. Droit : geste réservé `sync_declencher`

Nouveau geste réglable dans la matrice (`packages/domaine/lib/src/droits/gestes_reserves.dart`) : « Déclencher la synchronisation à la main ». **Origine proposée, à valider par la Direction : administrateur, DAF, Direction.** Sans lui, « Envoyer », « Recevoir » et « Envoi sur tous les postes fileuls » sont **absents** de la fenêtre (pas grisés) ; l'état et « Actualiser » restent lisibles. Cliquet des rôles en dur : plafond de `gestes_reserves.dart` passé de 282 à 285 (les trois rôles d'origine).

## 5. Tests

- `packages/sync_dart/test/liaison_relais_mere_test.dart` : vraie mère, faux relais (serveur local qu'on éteint) : battement réussi, relais muet nommé, refus 503 repris, mère sans relais, « Envoyer » et « Recevoir », envoi aux fileuls poste par poste.
- `apps/poste/test/liaison_reelle_test.dart` : vraie mère par son service HTTP, faux relais, vrai fileul : la pastille de la mère dit « Synchronisé » datée ; relais coupé ; mère arrêtée (`mere_non_activee`) ; mère sans relais (« Autonome ») ; fileul autonome puis appairé ; fileul qui perd la mère.
- `apps/poste/test/synchro_barre_test.dart` : états À jour, Envoi, Échec, Hors ligne, Autonome ; boutons absents sans droit ; envoi aux fileuls absent d'un fileul ; geste non bloquant ; refus nommé affiché ; clavier ; icône dans la coque. `moteur_fileul_test.dart` : un moteur jamais appairé se lit « Autonome ».
- Verts aussi : `modaux_design`, `cartes_uniformes`, `messages_supprimes`, `rg_non_affiche`, `coque`, `coque_droits`, `barre_gestes`, `pastille`, `source_sync`, `panne_connexion`, `bout_en_bout`, `parite_ecrans`, `roles_en_dur_global`, `gestes_reserves`, contrôle d'identité à 0, cliquet des valeurs en dur.

## 6. Limites dites

Non lancés : la suite complète du poste, le banc `banc:cible`, un relais Laravel réel (le relais est simulé par un serveur local) ; l'application n'a pas été regardée lancée (captures de test, jeu sobre). La pastille d'un fileul rattaché pendant la session lit l'état du moteur sans redémarrage (le rattachement se fait au moteur déjà en place). Les fileuls ne reçoivent pas d'ordre de la mère : l'« envoi sur tous les postes » est une demande mesurée, pas une commande à distance.
