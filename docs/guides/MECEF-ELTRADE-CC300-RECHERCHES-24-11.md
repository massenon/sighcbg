# Recherches du 24/11/2026 : boîtier ELTRADE CC300, e-MCF de la DGI et adaptateur

Demande de la Direction du 24/11/2026 (« AS-TU FAIT LES RECHERCHES SUR L'ADAPTATEUR ELTRADE CC300 ? »). Recherche menée sur le matériel, le protocole et la réglementation seulement : aucune donnée de la clinique n'a été envoyée dans une requête. Dates de consultation : 24/11/2026. Règle : une valeur sans source officielle reste « à valider ».

## 1. Constats sourcés

### 1.1 L'API e-MCF de la DGI est PUBLIQUE (officielle)

| Constat | Source |
|---|---|
| Spécification Swagger officielle (OpenAPI), serveur `/sygmef-emcf` | `https://developper.impots.bj/sygmef-emcf/swagger/v1/swagger.json` |
| SDK v1.0 de la DGI avec exemples Java, C#, JavaScript, Python, PHP ; environnement de test par défaut ; production `https://sygmef.impots.bj/emcf` | `https://developper.impots.bj/sygmef-emcf/authorized/Sdk.html` |
| Authentification : jeton « Bearer » dans l'en-tête `Authorization`, délivré par la DGI (le NIM et l'IFU sont rendus par `/api/info/status`, avec la date de validité du jeton) | Swagger et SDK |

Points d'accès (tous rendent HTTP 200 dans la spécification, aucun autre statut n'est défini) :

- `GET /api/info/status`, `/api/info/taxGroups`, `/api/info/invoiceTypes`, `/api/info/paymentTypes`
- `GET /api/invoice` : état et liste des demandes en attente (`pendingRequestsCount`, `pendingRequestsList`, `pendingAibPayment*`)
- `POST /api/invoice` : ouvre une facture (`InvoiceRequestDataDto`), rend `InvoiceResponseDto` (`uid`, totaux `ta`..`taf`, `hab`, `had`, `vab`, `vad`, `aib`, `ts`, `total`, `errorCode`, `errorDesc`)
- `GET /api/invoice/{uid}` : détail
- `PUT /api/invoice/{uid}/confirm` : finalise, rend `SecurityElementsDto` (`dateTime`, `qrCode`, `codeMECeFDGI`, `counters`, `nim`, `errorCode`, `errorDesc`)
- `PUT /api/invoice/{uid}/cancel` : annule une demande ouverte (même réponse)

Énumérations de la spécification : types `FV, FA, EV, EA` ; groupes de taxe `A à F` ; groupes d'AIB `A, B` ; paiements `ESPECES, VIREMENT, CARTEBANCAIRE, MOBILEMONEY, CHEQUES, CREDIT, AUTRE`. Taux par groupe (`/api/info/taxGroups`) : a, b, c, d, e, f, aibA, aibB (entiers). Le SDK montre un avoir (FA, EA) avec `reference` (clients tiers : uid de la facture d'origine). Une facture n'est « normalisée » qu'après finalisation (guide de la DGI, cité par des sites secondaires).

Ce que la spécification NE donne PAS : liste des codes d'erreur (champs texte libres), champs obligatoires, format de `counters`, longueur des codes, délais de validité d'une demande ouverte, nombre maximal de demandes en attente, mode hors ligne, adresse de l'environnement de test (le SDK dit seulement qu'il est le défaut), procédure d'obtention du jeton. Des clients tiers rapportent des codes `1` (trop de demandes en attente), `3`, `8`, `20`, `99` : non officiels.

Autres sources (secondaires, non officielles) : clients ouverts `https://github.com/ikarha/emecef` (Node), `https://github.com/Banelsems/laraSgmefQR` (Laravel, 20 cas de test de la DGI automatisables), `https://github.com/Moubarak321/e-facture` (Django). Elles concordent avec le Swagger.

### 1.2 Le boîtier ELTRADE CC300 : aucune spécification officielle publique

- La DGI prévoit deux types de machines : l'unité de facturation « UF » et le module de contrôle de facturation « MCF », certifiés, à acquérir auprès d'un distributeur agréé. Le guide officiel contient une section sur les machines ELTRADE, classées en UF (rapporté par la recherche ; le PDF `GUIDE-DE-FACTURATION-NORMALISEE.pdf` du site de la DGI et le manuel e-MECeF de juin 2022 (`api.impots.bj/media/62b9cd08db7f0_MANUEL DE FACTURATION E-MECEF.pdf`) n'ont pas pu être téléchargés depuis ce poste : à lire en entier, voir § 3).
- Un pilote NON officiel existe : `https://github.com/issotina/eltrade-cc300-driver` (Go, v0.1.3, dernier commit 14/04/2021, aucune licence indiquée). C'est un petit serveur HTTP local (`http://localhost:38917`) : `GET /check` (503 `DeviceNotConnected` ou 200 `Ready`), `GET /info` (NIM, IFU, TIME, compteurs `SellBillCounter`, `SettlementBillCounter`, `DocumentOnDeviceCount`, `UploadedDocumentCount`, taux `TaxA` à `TaxD`, `LastConnectionToServer`, ~4 s), `POST /bill` (retourne `qr_code`). Son schéma `bill.spec.json` : `seller_id`, `seller_name` (30 car.), `payments[{mode V|C|M|D|E|A, amount}]`, `products[{label 60, tax A-F, price TTC, items, bar_code 24, specific_tax, specific_tax_desc 16, original_price, price_change_explanation 24}]`, `buyer_ifu`, `buyer_name`, `aib` (`1%`, `5%`, `N/A`), `rt` (FA, CA, EA, ER) avec `rn` = référence « NIM-TC », ou `vt` (FV, CV, EV, EC). Il NE dit PAS comment le boîtier se branche (série, USB, réseau) : le protocole entre le pilote et le boîtier n'est pas documenté publiquement.
- Aucune fiche constructeur du CC300 (interface, imprimante 80 mm, jeu de commandes), aucune liste de distributeurs agréés, aucune procédure d'homologation n'a été trouvée. La recherche « ELTRADE CC300 » donne des résultats sans rapport. Le site du constructeur (`eltrade.com`, Bulgarie) n'a donné que le profil de la société.
- Contradiction à noter : le Swagger dit « e-MCF » (service en ligne), le pilote parle d'un boîtier local (UF) ; ce sont DEUX voies distinctes (en ligne par jeton, ou boîtier physique), conformes au dépôt (modes `emecef` et `boitier`). Les types du pilote (`CV`, `EC`, `CA`, `ER` : copies) n'existent pas dans le Swagger. Les AIB du pilote (`1%`, `5%`) diffèrent des groupes `A`, `B` du Swagger (la correspondance n'est pas publiée : à valider, D8).

## 2. Confrontation avec le dépôt

| Point | Dépôt | Constat |
|---|---|---|
| Modèle du boîtier | `mecef.modeleBoitier` = ELTRADE CC300 (Direction, 16/11/2026) | Confirmé : le pilote tiers existe pour ce modèle. |
| « Aucun protocole connu » (guide `MECEF-BOITIER-ELTRADE-CC300.md`) | vrai pour le boîtier | Désormais FAUX pour l'e-MCF : l'API REST est publique ; reste vrai pour la liaison boîtier. |
| Interface `AdaptateurMecef.emettre` (`mode.dart`) | une seule méthode | Insuffisante : le cycle réel est ouverture puis finalisation (deux temps, `uid`), avec annulation, avoir et état. |
| `normaliserVente` synchrone | | Doit devenir asynchrone (déjà signalé, lot M3). |
| Types de facture, groupes A à F | `mecef.dart` (régimes, TVA) | Les groupes A à F existent dans la DGI ; la correspondance avec les régimes TVA de la clinique est à valider avec la DGI. |
| Facture patient sans acheteur ni AIB | décision 16/11/2026 | Compatible : `client` et `aib` sont facultatifs dans le Swagger (aucun champ obligatoire déclaré). |
| AIB : barème daté, 0 % sans taux arrêté (D1, D8) | | Le Swagger n'a que deux groupes d'AIB `A`, `B` : les taux se lisent de `/api/info/taxGroups` (`aibA`, `aibB`), jamais en dur. |
| Numéro fiscal | jamais fabriqué | Respecté : l'adaptateur simulé préfixe tout de `SIMULATION-`. |

## 3. Ce qu'il faut encore obtenir

De la DGI (`mecefbenin@finances.bj`, `https://developper.impots.bj`, `https://e-mecef.impots.bj`) :
1. Un accès à l'environnement de TEST : adresse, jeton de test, IFU de test, et la procédure de passage en production.
2. Le jeton de production de la clinique et la procédure d'homologation du logiciel (les 20 cas de test automatisables cités par un client tiers sont-ils ceux de la DGI ?).
3. Le « Guide de facturation normalisée » (avril 2022) et le « Manuel de facturation e-MECeF » (juin 2022), en entier ; la liste des codes d'erreur ; le format de `counters` ; le délai de vie d'une demande ouverte et le nombre maximal de demandes en attente ; le comportement hors ligne et les délais de transmission ; la correspondance régime de TVA / groupes de taxe et AIB (groupes A, B) ; les mentions obligatoires et le format du QR.
4. La liste des distributeurs agréés et l'agrément du CC300 (UF ou MCF ?).

Du fournisseur du boîtier (ELTRADE ou son distributeur) :
5. Le manuel d'intégration éditeur du CC300 : interface physique (série, USB avec ou sans port série virtuel, Ethernet), paramètres, pilote Windows ; jeu de commandes ; imprimante 80 mm intégrée (largeur, commandes de découpe, QR) ; codes de retour.
6. Le pilote officiel (le service local `localhost:38917` est-il toujours le pilote livré ?), un simulateur ou boîtier de test, la mémoire fiscale (capacité, mémoire pleine), la reprise après coupure.
7. Le contact de support et le nombre de boîtiers prévus.

## 4. Contrat d'adaptateur proposé (livré dans le domaine)

Fichier : `packages/domaine/lib/src/mecef/adaptateur_dgi.dart`. Nom `AdaptateurMecefDgi` (l'ancien `AdaptateurMecef.emettre` reste celui de l'orchestration actuelle ; il sera remplacé à l'étape 3).

| Méthode | Rôle | Point d'accès e-MCF |
|---|---|---|
| `statut()` | service joignable, NIM, jeton valide, demandes en attente | `GET /api/info/status` |
| `ouvrirFacture(DemandeFacture)` | ouvre FV ou EV, rend `uid` et totaux | `POST /api/invoice` |
| `finaliser(uid)` | rend code MECeF/DGI, QR, NIM, compteurs bruts | `PUT .../confirm` |
| `annuler(uid)` | annule une demande ouverte | `PUT .../cancel` |
| `avoir(DemandeFacture)` | FA ou EA avec `reference` | `POST /api/invoice` |
| `lireCompteurs()` | NIM et demandes en attente (le champ `counters` n'est lisible qu'à la finalisation, format non spécifié) | `GET /api/invoice` |

Erreurs nommées (`ErreurMecef`, avec `code`, `motif`, `geste`) : `MECEF_ADAPTATEUR_DESACTIVE`, `MECEF_NON_JOIGNABLE`, `MECEF_JETON_REFUSE`, `MECEF_REFUS_DGI` (le `errorCode` et `errorDesc` de la DGI rendus tels quels), `MECEF_REPONSE_ILLISIBLE`, `MECEF_DEMANDE_INVALIDE`. Mode simulation : `AdaptateurMecefSimule` (`simulation` vrai, valeurs préfixées `SIMULATION-`, jamais présentées comme fiscales). Squelette réel : `AdaptateurMecefEmcfRest`, désactivé par défaut, transport injecté (aucune dépendance réseau dans le domaine), jeton et adresse lus des réglages. Tests : `test/mecef_adaptateur_dgi_test.dart` avec les vecteurs `test/vecteurs/mecef_emcf_swagger.json` (écrits à la main d'après le Swagger, valeurs fictives).

Limite : non éprouvé contre le service de la DGI. Aucun adaptateur du boîtier CC300 : sans documentation officielle, le protocole du pilote tiers (non officiel, 2021) ne suffit pas à un adaptateur sûr.

## 5. Plan d'implémentation par étapes vérifiables

1. FAIT : contrat, simulé, squelette e-MCF, vecteurs (`dart test test/mecef_adaptateur_dgi_test.dart`).
2. Réglages de clinique (famille `mecef`, droit `reglage_mecef`) : activation de l'adaptateur (défaut faux), adresse, jeton (stocké chiffré, famille R, jamais envoyé vers un téléphone), IFU. Vérification : test du registre, test de non-fuite vers le mobile.
3. Transport HTTP dans `apps/poste/lib/` (client `dart:io`, jeton Bearer, délai d'attente) et remplacement de `AdaptateurMecef.emettre` par le cycle ouverture puis finalisation ; `normaliserVente` asynchrone ; retransmission sans doublon (garder l'`uid` ouvert sur la pièce). Vérification : tests avec transport simulé, `flutter test` ciblé.
4. Mapping facture vers `DemandeFacture` (groupes de taxe, AIB lu de `/api/info/taxGroups`, facture patient sans acheteur) après réponse DGI sur la correspondance. Vérification : vecteurs de normalisation existants inchangés.
5. Écran : état du service, demandes en attente, impression du code, du QR, du NIM et des compteurs sur le ticket 80 mm. Vérification : capture.
6. Essai contre l'environnement de TEST de la DGI (20 cas), puis homologation, puis production.
7. Boîtier CC300 : seulement après la documentation du § 3 (5, 6) ; sinon utiliser la voie en ligne e-MCF.

## 6. Sources consultées

Voir § 1 ; en plus : `https://edicomgroup.com/fr/blog/facture-electronique-benin-systeme-facture-normalisee` (secondaire, rien de technique), `https://dddinvoices.com/learn/e-invoicing-in-benin-facture-normalise-rules-dgi-requirements` (secondaire). Inaccessibles depuis ce poste : `impots.finances.gouv.bj` (connexion refusée), `api.impots.bj`, `salesdatacontroller.com` (copie du guide, verrouillée).
