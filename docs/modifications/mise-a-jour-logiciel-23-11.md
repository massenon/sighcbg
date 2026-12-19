# Mise à jour du logiciel : parcours guidé (23/11/2026, décisions BG 1 à BG 16)

Branche `tr-w4`. Source : `docs/prd/DECISIONS-2026-11-21.md`, section « Décisions du 23/11/2026 (mise à jour du logiciel, SMS) » (BG 1 à BG 16). Le dépôt portait déjà « Préparer la mise à jour » (décision 12 du 17/11/2026 : sauvegarde et export vérifiés, autorisation lue par l'installeur, chaîne de migrations, import dans un dossier neuf). Ce lot construit PAR-DESSUS le parcours guidé que les décisions BG demandent ; rien de l'existant n'est retiré.

## Ce qui est livré (testé)

| Réf. | Livré | Où | Preuve |
|---|---|---|---|
| BG 3 | Un seul droit `lancer_mise_a_jour` (administrateur, Directrice Administrative d'origine ; réattribuable à la fiche de rôle). Chaque méthode du parcours refait le contrôle ; sans le droit, les boutons sont ABSENTS. Les services d'export et d'import employés par le parcours n'exigent que ce geste (`avecPeut`). | `gestes_reserves.dart`, `maj_parcours_poste.dart` | `maj_parcours_regles_test`, `maj_parcours_test`, `maj_parcours_ecran_test` |
| BG 1, BG 16 | `maj.ageMaxCopieHeures` 24 (1 à 168). C'est l'ancien `maj.sauvegardeMaxHeures` RENOMMÉ (un réglage, jamais deux ; la constante Dart `cleMajSauvegardeMaxHeures` reste comme alias). Refus nommé `COPIE_TROP_ANCIENNE` (aussi `COPIE_ABSENTE`, `COPIE_NON_VERIFIEE`, `EXPORT_*`) avec le bouton « Faire une copie maintenant ». | `maj_parcours_regles.dart`, `definitions.dart` | idem |
| BG 9, BG 16 | `maj.retourArriereMinutes` 30 (5 à 480). | idem | idem |
| BG 2, BG 5, BG 16 | `maj.ecartVersionTolere` 1 (0 à 5) ; `maj.ecartVersionDeploiement` 2 (1 à 5, réglage ajouté pour que le « 2 » du déploiement ne soit pas une valeur en dur). État « déploiement en cours » explicite, déclaré à la mère. | idem, `maj_mere.dart` | `ecart_version_test` (sync_dart) |
| BG 4 | Le démarrage ne migre jamais seul : `Magasin.brancherPersistance(migrer: false)` (l'application) refuse un magasin d'un format plus ancien (`MIGRATION_A_LANCER`, rien n'est écrit). La migration est lancée par l'écran de démarrage `EcranMigrationDemarrage`. Les tests de données gardent `migrer: true` par défaut. | `magasin.dart`, `main.dart`, `cfg_parcours_maj.dart` | `maj_parcours_test`, `maj_parcours_ecran_test` |
| BG 4, BG 6 | Migration = suite versionnée de PAS reprenables (un pas = une migration de la chaîne) : après chaque pas le schéma et le journal de la méta avancent et la forme d'origine est rangée (`migrations/avant-<n>/`) ; une coupure se reprend au dernier pas sans rejouer les pas faits. Contrôle après migration (format atteint, comptes par collection identiques, archivées comprises). Migration d'exemple M002 « champs nuls retirés, noms archivés » (non destructive, idempotente, noms seulement au journal). | `maj_parcours_poste.dart` (`MigrationExplicite`), `migration_m002.dart` | idem |
| BG 7 | Export portable `.sghx` chiffré AES-256-GCM par la clé de la clinique (existant), relu avant d'être déclaré fait ; test : illisible sans la clé, aucun clair dans le fichier. | `base_portable_poste.dart` | `maj_parcours_test` |
| BG 9 | Retour arrière : la copie vérifiée est restaurée dans un dossier neuf SANS migration (format d'origine), durée mesurée contre `maj.retourArriereMinutes` (alerte nommée `RETOUR_ARRIERE_TROP_LONG`, non bloquante), puis bascule guidée (motif obligatoire, l'ancien magasin est renommé au démarrage suivant, jamais supprimé). `importer(migrer: false)` et `importerMereDansCibleNeuve(migrer: false)` portent ce mode. | `maj_parcours_poste.dart`, `base_portable_poste.dart`, `export_portable.dart` | `maj_parcours_test` |
| BG 11 | Journal `maj/journal.jsonl` : dates, noms de copie (nom de fichier sûr, sinon `?`), schémas, comptes par collection ; liste fermée de clés vérifiée à l'écriture ET à la lecture ; versé au journal d'audit au démarrage suivant (fichier rangé `journal.verse-<date>.jsonl`, jamais supprimé ; ligne altérée écartée et comptée). | `maj_parcours_poste.dart` (`JournalMaj`), `main.dart` | `maj_parcours_test` |
| BG 2, BG 5 | Écart de version : le fileul déclare son format (`X-Sigh-Schema`) ; la mère le compare au sien avec la tolérance (élargie pendant un déploiement). Au-delà : HTTP 426, `ECART_VERSION_FILEUL_ANCIEN` ou `ECART_VERSION_FILEUL_RECENT`, avec geste ; « mère d'abord » dit dans le refus ; la file du fileul est gardée. Contrôlé aussi à l'appairage d'un fileul neuf (le code n'est pas consommé). Routes `GET /admin/maj/etat`, `POST /admin/maj/deploiement`, `POST /admin/maj/schema` (le format de la mère se pose EXPLICITEMENT, jamais au-dessus du logiciel). | `maj_mere.dart`, `mere.dart`, `fileul.dart` | `ecart_version_test` |
| BG 8 | Indication de fenêtre (« la nuit ») à l'écran, sans contrainte technique ; l'arrêt maximal toléré n'est pas inventé (à donner par la Direction). | `majIndicationFenetre` | écran |
| BG 12 | Relais : `php artisan relais:mise-a-jour --oui` (exporte « avant migration », RELIT l'export, compare les comptes à la base, puis seulement migre ; refus nommés `EXPORT_NON_RELU`, `EXPORT_COMPTES_DIFFERENTS` ; simulation par défaut) et `php artisan relais:relire-export [fichier] [--restaurer --base=<sqlite neuf>]` (relit la forme et les comptes ; restaure dans une base NEUVE, jamais la base en service ; `CIBLE_EXISTE`, `RESTAURATION_ECART`). Le relais reste opaque : rien n'est déchiffré ni affiché. | `apps/web/app/Relais/Relecture.php`, `Console/Commands/` | `MiseAJourRelaisTest` |
| BG 13 | Restauration de la clé offerte dans Paramètres système (bouton de la carte, écran `EcranCleRestauration` existant). | `cfg_parcours_maj.dart` | `maj_parcours_ecran_test` (bouton) |
| Écran | Carte « Mise à jour du logiciel » (Système : `cfg-base-portable` et console de la mère) : état, étapes, journal, commandes sous le droit. | `cfg_parcours_maj.dart` | `maj_parcours_ecran_test` |

## Ordre de la mise à jour (à dire à la clinique)

1. Dans la version actuelle, sur la mère : carte « Mise à jour du logiciel », « Faire une copie maintenant » puis « Exporter la base (chiffré) » (moins de 24 h). Garder l'export et la clé de la clinique sous scellé hors de la machine.
2. La nuit, installer la version nouvelle sur la MÈRE d'abord. Au démarrage, si le format change, l'écran « Mise à jour du format des données » refuse (`MIGRATION_A_LANCER`), dit ce qui manque, puis lance la migration sur le secret d'administration du poste. Fermer et relancer.
3. Sur la mère : « Déclarer un déploiement en cours » (deux versions de format tolérées), mettre à jour les fileuls un par un (un fileul trop ancien ou trop récent reçoit le 426 nommé et garde sa file), puis « Déclarer le déploiement terminé ».
4. Si le contrôle après migration signale un écart : « Restaurer la copie vérifiée » puis « Basculer » (motif), réinstaller la version d'avant.

## Limites et choix à connaître

* **Le droit au démarrage.** Quand l'écran de migration s'affiche, aucune session n'est ouverte et les droits de la fiche de rôle sont dans le magasin, pas encore ouvert : l'écran se garde donc par le SECRET D'ADMINISTRATION du poste (celui des commandes de la mère), pas par `lancer_mise_a_jour`. À valider par la Direction ; l'alternative (ouvrir le magasin en lecture seule pour lire les fiches de rôle) est plus lourde.
* **La copie au démarrage** est une copie fichier par fichier du dossier du magasin, relue par une persistance neuve (mêmes comptes) : elle tient lieu de « copie » ; l'export portable doit avoir été fait avant, dans la version précédente. Sans export récent, la migration est refusée (`EXPORT_ABSENT` ou `EXPORT_TROP_ANCIEN`) ; le blocage de l'installeur reste levable par le geste réservé existant `maj_lever_blocage` en force majeure (hors parcours).
* **(Périmé le 23/11/2026, nuit : M002 est désormais dans la chaîne et le schéma courant est 2, voir `mise-a-jour-v2-sauvegarde-pharmacien-23-11.md`.) La chaîne livrée restait au schéma 1.** M002 est livrée, prouvée (`chaineAvecM002()`), mais PAS ajoutée à `migrationsDonnees` : l'y mettre fait passer `schemaDonneesCourant` à 2 et change le format de tous les magasins ; décision de la Direction. Un seul geste le fait (migration en fin de liste, incrément de la constante).
* **Le format de la mère** (`meta.schema` de `mere.db`) est posé par `POST /admin/maj/schema` après la migration du magasin ; si la mère n'était pas joignable à ce moment, le relancer à la main (la migration du magasin n'a pas besoin d'être rejouée).
* **Le format déclaré par un fileul** est celui de son magasin (branché dans `main.dart`) ; un fileul qui ne déclare rien (version d'avant) n'est pas refusé : on ne devine pas son format.
* **Le banc Node** (`packages/sync/banc/mere.js`, mère simulée) n'applique pas le 426 : seule la mère Dart (`packages/sync_dart`) le fait. L'en-tête ajouté est ignoré par lui (le banc reste vert).
* **Non vérifié** : le parcours dans l'application Windows réelle (installeur, redémarrage, SQLCipher), la durée du retour arrière sur le matériel de la clinique (BG 9 : mesure à faire), la mère sur PostgreSQL pour le retour arrière, la restauration du relais sur PostgreSQL (la restauration `--restaurer` écrit dans une base SQLite neuve).
* La mère n'enregistre toujours pas la version d'APPLICATION des appareils, seulement leur format de données.

## À planifier (non codé, BG 15 et suites)

* **Contrôle planifié de la copie hors site avec alerte** : tâche de la mère (réglage de fréquence daté, alerte `COPIE_HORS_SITE_ANCIENNE` dans les alertes de la console, lecture de l'âge de la dernière copie vérifiée de `horssite_mere`) ; le contrôle nocturne existe (`sauvegarde hors site`, ADR-0008), l'alerte « copie hors site trop ancienne avant mise à jour » n'est pas branchée.
* **Mise à jour guidée des fileuls depuis la mère** : liste des fileuls et de leur format déjà lue (`GET /admin/maj/etat`) ; reste la consigne par fileul (« installer la version N, relancer ») et le suivi du déploiement jusqu'à « terminé » automatique quand plus aucun fileul n'est en retard.
* **Restauration de la clé AU DÉMARRAGE** (BG 13, seconde moitié) : l'écran de migration renvoie vers Paramètres système ; une offre à l'ouverture d'un poste neuf sans clé reste à faire.
* **Resynchronisation d'un fileul après import** (BG 14 : « finie après un tour complet de plus de 20 s suivi de l'écriture du magasin ») : NON codé ; la durée de 20 s doit devenir un réglage daté (bornes à fixer) avant d'être écrite.
* **Arrêt maximal toléré** (BG 8) et **mesure du retour arrière** (BG 9) : à donner / à mesurer.
* Ajouter M002 à la chaîne de production (voir plus haut) et la mère Node du banc au 426.

## Commandes de vérification

```bash
cd packages/domaine && dart test test/maj_parcours_regles_test.dart test/gestes_reserves_test.dart test/maj_regles_test.dart
cd packages/sync_dart && dart test test/ecart_version_test.dart
cd apps/poste && flutter test test/maj_parcours_test.dart test/maj_parcours_ecran_test.dart
cd apps/web && php artisan test --filter=MiseAJourRelaisTest
```
