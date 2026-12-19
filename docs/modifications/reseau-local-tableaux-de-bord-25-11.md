# Réseau local et tableaux de bord des Responsables Radiologie et Assurance (25/11/2026, `tr-t75`)

Source : `docs/prd/DECISIONS-2026-11-21.md`, section « Demandes du 25/11/2026 (réseau local, tableaux de bord des trois responsables) ». Le tableau de bord du Responsable Bloc Opératoire est traité à part (`tr-t74`).

## 1. Mise en réseau : ce qui a été relu dans le code

| Fait | Source |
|---|---|
| Port du service de la mère : 9000, littéral du programme, **aucun réglage** | `apps/poste/lib/main.dart` (`ConfigMere(port: 9000)`), `apps/poste/lib/mere/activation.dart` (`portMereParDefaut`) |
| Écoute de tout le réseau local (`0.0.0.0`) ; `SIGH_ECOUTE=local` la restreint à la boucle locale | `packages/sync_dart/lib/src/mere.dart` (`HttpServer.bind`), `main.dart` |
| Route publique sans secret qui prouve le service : `GET /acces/cle` (empreinte de la clinique) | `packages/sync_dart/lib/src/demande_acces.dart` |
| Adresse attendue sur un fileul : `http://hôte:port` | `apps/poste/lib/core/service_installation.dart` (`controlerAdresse`) |
| L'installateur n'écrit que `{"relais": …}` dans `config-clinique.json` ; il **ne pose aucune règle de pare-feu** | `apps/poste/installer/sigh_poste.iss` |
| `config-clinique.json` : clés `relais`, `mere`, `empreinte` ; dossier des données puis dossier du programme | `apps/poste/lib/core/config_clinique.dart` |
| Chemin des fileuls `sync.cheminFileul` = `les_deux` par défaut (réseau local d'abord, relais en secours) | `packages/domaine/lib/src/mere/reprise_poste_regles.dart`, `packages/sync_dart/lib/src/fileul.dart` |
| Le service de la mère tourne dans le logiciel : aucun service Windows à démarrage automatique | `apps/poste/lib/modules/mere/mrc_sources.dart` (`demarrageAutomatique`) |
| Refus nommés : `mere_injoignable`, `mere_ne_repond_pas`, `CLINIQUE_INJOIGNABLE`, `CLINIQUE_NON_RECONNUE`, `ADRESSE_CLINIQUE_ABSENTE`, `service_non_demarre`, `relais_adresse_de_la_mere`, codes d'appairage | `liaison_sync.dart`, `fileul.dart`, `demande_acces.dart` (domaine), `activation.dart`, `service_installation.dart` |

## 2. Manuels (sources seulement, PDF non régénérés)

- Manuel administrateur : nouveau chapitre **2. Mettre la clinique en réseau** (`docs/manuels/src/admin/ch-reseau-local.html`) placé avant « Poste mère » : principe et schéma (serveur, commutateurs, postes, téléphones en Wi-Fi, relais), choix de la machine, adresse fixe (réservation par l'adresse MAC), activation, port et adresse (écran, `netstat`, `ipconfig`), pare-feu (`netsh … profile=private`, l'installateur ne la pose pas), test (`Test-NetConnection`, navigateur sur `/acces/cle`), poste fileul, secours par le relais, débits estimés (commutateurs 10/100 Mbit/s), dépannage par refus nommé, liste « à relever sur place ».
- Les chapitres suivants sont **renumérotés** (2 → 3 … 7 → 8) avec leurs renvois (« (3.5) », « 8.4.14 », « chapitre 4 ») ; les résumés de partie de `manuel.html` suivent.
- Chapitre 1 : prérequis et ordre d'installation alignés ; nouveau **1.9 Mettre la clinique en réseau : l'essentiel** (le résumé de deux pages).
- Chapitre 3 (Poste mère) : procédures « pare-feu » (profil Privé, plus de règle Public) et « adresse de la mère », fiche de l'écran « Réseau local » mises à jour ; les deux figures annotées de l'ancien écran sont retirées.
- Manuels de rôle : section **Votre tableau de bord** pour le Responsable Radiologie et le Responsable Assurance ; guide général : paragraphe sur le tableau de bord d'accueil.
- **Avant la prochaine génération des PDF** : refaire les captures `mere-111-reseau`, `mere-112-reseau-test` (`capture_manuel_mere_test.dart`, bouton « Tester depuis cette machine ») et les accueils `radiologie--accueil`, `assurance--accueil` ; sans cela la cible « Tester depuis cette machine » est introuvable.

## 3. Écran « Réseau local » de la mère (`mere-reseau`)

Indicateurs : **Port**, **Service** (« À l'écoute », « N'écoute pas » `mere_injoignable`, « À l'écoute sur cette machine seulement »), **Adresses IPv4**, **Postes joignables**. Tableau **Adresse à saisir sur les autres postes** : interface, adresse, `http://ip:port`, origine (« Adresse fixe », « Adresse non fixe (DHCP) » lue de `Get-NetIPAddress` / `ip -4 addr`, « Adresse automatique » pour 169.254, « non détectée » sinon), bouton **Copier** par adresse. **Tester depuis cette machine** : `GET /acces/cle` sur la boucle puis chaque adresse. Carte **Pare-feu Windows du serveur** (commande copiable). Refus nommés `PORT_INCONNU`, `AUCUNE_ADRESSE_RESEAU`, `mere_injoignable`. Bandeaux explicatifs retirés. Tests : `mere_c_test.dart` (groupe `mere-reseau`), `parcours/parcours_reseau_local_test.dart` (vraie mère).

## 4. Tableaux de bord

- `dash-responsable-radiologie` (`apps/poste/lib/modules/dash/tbb_radiologie.dart`, règles `tbbRadiologie`) : premier regard (payés à exécuter), accès rapides filtrés par la matrice, huit indicateurs (attente caisse, payés, du jour, urgentes, CR à rédiger, CR à rendre, rendus du mois, délai moyen de rendu « non disponible » sans paire tracée), alertes (urgentes ; sans compte rendu depuis N jours), demandes du jour, demandes du mois par modalité.
- Nouveau réglage daté **`imagerie.alerteSansCompteRenduJours`** (famille « imagerie », 7 jours, bornes 1 à 90) : **proposition à valider** ; l'écran dit « seuil à valider ».
- `dash-responsable-assurance` (`tbb_assurance.dart`, règles `tbbAssurance`) : relances (premier regard), huit indicateurs (prises en charge du jour, assurés actifs, cartes expirées, créances des assureurs, factures à un tiers émises et en attente, impayé des tiers dont échu, règlements du mois), alertes, prises en charge du jour, relevés mensuels à émettre (mois précédent sans facture mère qui le couvre), créances des assureurs en **quatre tranches** (`tranchesBalanceAgeePatient` sur les bornes du réglage `assurances.balanceAgeeAssureurBorne1Jours/2Jours` : 0-30, 31-60, 61-90, plus de 90 par défaut ; le milieu est la médiane des deux bornes, pas un réglage), factures à un tiers par tiers payeur.
- Le délai demande → rendu est une règle unique (`pilDelaisDemandeRendu`), partagée avec les statistiques de l'imagerie.
- Bandeau « Ce que votre profil ne voit pas » retiré des deux écrans (celui de la maternité reste). Aucun « DAF » ni « DA ».
- Tests : `packages/domaine/test/tbb_responsables_test.dart`, `apps/poste/test/dash_responsables_test.dart` (vraie matrice, rôle concerné, autre rôle, jeu vide), `roles_responsables_test.dart`, `kpi_rangees_test.dart` (radiologie ajoutée).
- Inventaire des écrans (`docs/architecture/ecrans/dash-responsable-*.json`, `ecrans.index.json`) et descriptions des hubs (`apps/poste/assets/donnees/ecrans-descriptions.json`) mis à jour ; ni libellé de manifeste ni rangement changés.

## 5. Ce qui n'est pas vérifié / reste à trancher

- Les durées du réseau sont des **estimations** (aucune mesure sur le réseau de la clinique) ; adresse du serveur, routeur, onduleur, Wi-Fi des téléphones, débit Internet : à relever sur place.
- La détection DHCP/fixe dépend de PowerShell (`Get-NetIPAddress`) ; une adresse réservée au routeur reste « non fixe (DHCP) » pour Windows.
- Le découpage 0-30/31-60/61-90/90+ suit les deux bornes réglables ; une troisième borne réglable n'existe pas (la tranche du milieu est la médiane).
- Pare-feu, service Windows et poste fileul sur une seconde machine réelle : non éprouvés ici.
