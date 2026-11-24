# Pastille « En attente du premier échange » et tests indépendants de la charge (24/11/2026, `tr-t57`)

Source : `docs/prd/DECISIONS-2026-11-21.md`, section « Décisions du 24/11/2026 (boîtier en USB, pastille, tests, installateur avec OCR) » (elle fait foi).

## 1. Pastille d'un fileul fraîchement appairé

**Constat.** Un poste fileul appairé qui n'avait encore réussi aucun échange avec la mère affichait « Synchronisé » : `lireEtat` (`apps/poste/lib/sync/source_sync.dart`) rendait `synchronise` dès que le moteur n'était ni hors ligne, ni suspendu, ni chargé, même quand `dernierSucces` était vide.

**Correction.**

| Fichier | Changement |
|---|---|
| `apps/poste/lib/sync/etat_sync.dart` | Nouveau niveau `NiveauSync.premierEchange` (libellé « En attente du premier échange », teinte neutre ardoise) et voyant `VoyantSync.premierEchange` |
| `apps/poste/lib/sync/source_sync.dart` | Fileul (`liaison == fileul`) sans `dernierSucces` : `premierEchange` ; hors ligne, suspendu, en retard et « des opérations partent » passent avant. La mère et le poste autonome ne passent pas par cette règle |
| `apps/poste/lib/sync/moteur_fileul.dart` | Phrase du moteur : « Aucun échange réussi avec la mère depuis l'appairage : ce poste attend son premier échange… » (plus « La liaison avec la mère fonctionne » sur une liaison jamais éprouvée) |
| `apps/poste/lib/shell/modal_synchronisation.dart` | Ton neutre, icône sablier, phrase ; « Dernière synchronisation réussie » : « Aucun échange réussi depuis l'appairage. » pour un fileul |
| `apps/poste/lib/shell/barre_superieure.dart` | Point de l'icône en ardoise (`slate300`) |
| `docs/manuels/src/utilisateur/manuel.html` | Ligne ajoutée au tableau de la pastille (PDF non régénéré) |

Dès que `dernierSucces` est daté (premier cycle réussi, persisté par le moteur dans `dernier_ok`), la pastille passe à « Synchronisé ». Le mobile n'est pas touché.

**Tests.** `liaison_reelle_test` (vraie mère, vrai fileul) : appairé puis non démarré, l'état est « En attente du premier échange » (niveau, libellé, voyant, phrase, `dernierSucces` vide), la pastille le montre, puis « Synchronisé » et « À jour » après le premier échange. `source_sync_test`, `pastille_test`, `synchro_barre_test` (fenêtre, point de la barre, ordre des voyants) complétés. Aucune assertion affaiblie.

## 2. Tests sensibles à la charge

| Test | Avant | Après |
|---|---|---|
| `packages/sync_dart/test/silence_par_poste_e2e_test.dart` | Pause fixe de 3,2 s contre un délai de 2,5 s ; « pas de silence » affirmé quelle que soit la durée de `php artisan` | « Pas de silence » et « de retour » affirmés seulement sur un signe + cron dont la durée MESURÉE est restée sous le délai (sinon on rejoue) ; l'ouverture du silence s'attend comme un état (cron joué en boucle), échéance de 2 min. Délai du banc porté de 2,5 s à 15 s : un signe + cron prend déjà ≈ 2,2 s au repos, et un silence passager était noté au journal par la relève automatique de la mère (toutes les 5 s), d'où des événements en double. Ports déjà tirés du système (port 0) |
| `packages/domaine/test/assistant_mesure_test.dart` (« temps ») | Moyenne absolue < 5 ms | Coût du moteur comparé à une base de référence mesurée dans le même test (balayage naïf du catalogue à distance bornée), passages alternés, meilleur passage gardé ; plafond relatif de 12 (mesuré : ≈ 3,5 ; l'ancien plafond valait ≈ 4 fois la moyenne d'alors) |

**Essais.** Chaque test lancé 5 fois de suite pendant que d'autres tests lourds tournaient : silence par poste 5/5 vert (28 à 42 s, en parallèle de `appairage_e2e_relais_test` et de la suite du domaine en boucle) ; « temps » de l'assistant 5/5 vert (en parallèle des tests Flutter de synchronisation du poste), puis 5/5 de nouveau. Une version intermédiaire gardant le délai de 2,5 s échouait 4 fois sur 5 sous la même charge.

## Limites

- Suite complète du poste non relancée (consigne) ; captures et PDF des manuels non régénérés.
- Le relais n'a pas d'horloge injectable : le test de silence mesure la durée réelle au lieu de la simuler.
