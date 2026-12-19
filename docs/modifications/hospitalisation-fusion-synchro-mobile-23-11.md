# Hospitalisation des fileuls vers la mère, écran « Synchronisation » du mobile, réappairage, exécutant inconnu (23/11/2026)

Branche `tr-t11`. Suite de `bloc-consentement-mon-service-mobile-23-11.md` (dont la limite « les soins saisis sur un fileul ne remontent pas » est levée ici). Décisions de la Direction (`docs/prd/DECISIONS-2026-11-21.md`, « Demandes du 23/11/2026 (suites hospitalisation et mobile) ») : fusion des soins, ordres, prescriptions et administrations : OUI ; écran de synchronisation sur le mobile : OUI ; téléphone déjà appairé sans service : OUI, demander le RÉAPPAIRAGE ; exécutant retrouvé par le nom d'appairage, sinon « exécutant inconnu » : OUI (gardé).

## 1. L'hospitalisation voyage des fileuls vers la mère

### Ce qui voyage

| Collection | Ce qui voyage | Identité de synchronisation | Famille de la mère |
|---|---|---|---|
| `soins` (feuille de soins) | tout | PAR LE CONTENU : code du dossier + acte + jour + heure prévue | A |
| `taches` | les ORDRES seulement (`type: acte`) ; une tâche d'encaissement ou d'examen reste au poste | PAR LE CONTENU : code du dossier + détail + jour | A |
| `prescriptions` | celles des postes ; JAMAIS la pièce d'un téléphone (`origine: mobile`, elle suit la transcription) | PAR LE CONTENU : dossier + modalité + jour + libellés des lignes | C (déjà) |
| `administrations` | tout | PROPRE AU POSTE (deux passages = deux fiches, aucune perdue) | A |

Le dossier est désigné par son CODE (RG-01), jamais par un identifiant local. Les références (patient, admission, prescription, facture) voyagent en identité de synchronisation et sont retraduites en identifiant local à la réception, à chaque tour (la fiche désignée peut arriver après) : la prescription d'une administration est retrouvée sur chaque poste.

### Les règles (domaine, Dart pur : `packages/domaine/lib/src/hospitalisation/hos_fusion.dart`)

| Règle | Où elle s'applique | Refus ou alerte nommés |
|---|---|---|
| (a) même soin, ordre ou prescription saisi sur deux postes = UNE fiche | `hosIdentiteContenu` (le pont donne l'identité ; la mère fusionne la seconde création comme une modification) | — |
| (b) un acte FAIT ou ADMINISTRÉ ne se défait jamais : « fait » l'emporte sur « dû », l'exécutant et l'horodatage du PREMIER fait sont gardés, le second est noté `executionsEnConflit` (par, le, retenu), jamais écrasé ; un fait ne s'archive pas | `hosDecider` (mère), `hosFusionnerRecu` (pont) | `ACTE_IRREVERSIBLE` ; alerte `EXECUTION_EN_DOUBLE` |
| (c) deux administrations du même passage (même prescription, même ligne, même rang) par deux postes : les deux fiches restent, la seconde est marquée `doubleAdministration`, l'alerte est écrite sur la fiche et signalée au soignant (« Mon service », poste ET téléphone) | `hosDecider`, `hosAdministrationsEnDoublon`, `hosPosteSoins` | alerte `DOUBLE_ADMINISTRATION` |
| (d) un ordre ou une prescription modifié sur deux postes : la version la plus récente PAR L'HORLOGE DE LA MÈRE gagne (`version`, `versionLe`), l'ancienne reste en `historique` ; une exécution se rattache à la version qu'elle a exécutée (`versionExecutee`) ; une modification d'un ordre déjà exécuté est REFUSÉE et gardée dans `versionsRefusees` | `hosDecider` | `ORDRE_DEJA_EXECUTE` |
| (e) l'annulation d'un ordre (archivage, RG-14) l'emporte sur une exécution postérieure : l'ordre reste annulé, l'exécution est gardée (`executionApresAnnulation`) et ALERTÉE ; idem pour une administration sur une prescription annulée | `hosDecider` | alerte `EXECUTION_APRES_ANNULATION` |
| (f) droits : l'auteur déclare son rôle (`roleAuteur`, posé par le pont, jamais gardé sur la fiche) ; la mère RELIT le geste dans SA matrice | `hosRefusDroit` (mère) | `DROIT_HOSPITALISATION_REQUIS`, `ROLE_AUTEUR_ABSENT` |

Trois gestes réservés NOUVEAUX (origines PROPOSÉES, à valider par la Direction ; la fiche de rôle accorde ou retire) : `hos_deposer_soins` (soins faits et administrations : infirmier, sage_femme, surveillant), `hos_deposer_ordres` (création, modification et annulation d'un ordre ou d'une prescription : medecin, chirurgien, anesthesiste, dm), `hos_deposer_reglement` (passage « bloqué » à « en attente », statut de paiement : caissier, pharmacien). Le geste exigé dépend des CHAMPS écrits : un infirmier marque un ordre « fait » mais ne change pas ce qui est prescrit ; la caisse débloque un ordre mais ne l'exécute pas.

Les règles chiffrées sont des VECTEURS (`packages/domaine/test/vecteurs/hos_fusion.json` : 18 décisions, doubles, identités, droits) rejoués par le test Dart ET par le miroir JS de la mère du banc (`packages/sync/banc/hos-fusion.test.js`).

### Où c'est branché

- **Mère Dart** (`packages/sync_dart/lib/src/mere.dart`) : familles `soins`, `taches`, `administrations` (A) ; `traiterHospitalisation` applique la décision du domaine avant la suite ordinaire de `traiter` (droit relu dans `rbac`, marques et alertes écrites sur la fiche ; le journal technique ne reçoit que le code et l'identifiant de fiche, jamais le motif ni un nom de patient). Exclusions du téléphone : `collectionsHospitalisationJamaisMobile` et `sqlPrescriptionsDesMobilesSeules` (un téléphone ne voit que les prescriptions créées par un appareil mobile).
- **Pont du poste** (`apps/poste/lib/sync/pont_activite.dart`) : quatre collections de plus ; identité par le contenu ; traduction des références ; seules les fiches synchronisables partent ; rôle déclaré (par défaut le rôle de l'acteur de la session) ; fusion à la réception ; compteur `doublesAdministrationsCompte`.
- **Mon service** : la vue du téléphone est établie par le poste de la mère à partir de SON magasin, désormais alimenté par les fiches fusionnées des fileuls ; l'alerte `DOUBLE_ADMINISTRATION` y figure (message à schéma fermé inchangé : le code d'alerte est libre).
- **Banc Node** : la mère de référence reprend les règles (`banc/hos-fusion.js`, miroir des vecteurs) ; scénario `HOS1` (seize vérifications : même soin deux fois, fait contre dû, double « fait », double administration, ordre modifié des deux côtés, refus d'un ordre exécuté, annulation contre exécution, droit relu, mère coupée puis relancée sans doublon, rien vers un téléphone).

## 2. Écran « Synchronisation » du mobile

`apps/mobile/lib/ui/synchronisation.dart` (bouton dans la barre de chaque profil, y compris la Direction). Il dit : la dernière synchronisation RÉUSSIE avec sa date et son âge, les éléments en attente d'envoi (et les refus à traiter, avec le lien), l'erreur sans jargon (jamais un code brut : `mobTexteErreurSync`), l'état du canal (connecté, hors ligne, suspendu), l'interrupteur de publication de la clinique avec sa date, la version du protocole, et le bouton « Synchroniser maintenant » (48 px, désactivé quand le téléphone est suspendu). L'écran `sync` existait déjà dans les profils du simulateur (hors matrice : c'est l'appareil lui-même) ; la SOURCE (`mobEcransAjoutesAuProfil`) l'ajoute au téléphone de la Direction, aucun fichier engendré n'est édité. Le moteur du téléphone (`packages/sync_dart/lib/src/mobile.dart`) garde la date du dernier tour réussi et le code de la dernière erreur ; un seul tour à la fois (le bouton rejoint le tour en cours). Les textes d'erreur sont des propositions à valider.

## 3. Réappairage

Un téléphone appairé dont le profil ouvre « Mon service » mais dont la fiche d'appairage ne porte AUCUN service affiche à l'ouverture : « Cet appareil doit être réapparié : demandez un nouveau code qui nomme votre service. » avec le bouton « Saisir le nouveau code » (écran d'appairage en mode réappairage, nom d'appairage proposé). Tant qu'il n'est pas réapparié, l'onglet « Mon service » est ABSENT et le reste fonctionne (agenda, dossiers, réglages). Un médecin, la réception ou la Direction n'ont pas besoin de service : aucun message.

Le relais refuse qu'un appareil déjà appairé reprenne un code (`appareil_deja_appaire`, règle existante, le relais reste opaque) : le réappairage donne donc au téléphone une NOUVELLE identité (`Mobile.reappairer`). Les saisies non acquittées repartent sous la nouvelle identité (rejouables) ; si le nouveau code est REFUSÉ, l'ancienne session est rendue telle quelle (test). L'ancienne identité reste à la console de la mère : l'administrateur peut la révoquer.

## 4. Exécutant d'une administration

Règle gardée : l'exécutant est retrouvé par le NOM d'appairage parmi les soignants qui exécutent les soins ; sans correspondance, refus nommé `EXECUTANT_INCONNU` (l'identifiant technique n'est pas renommé : il s'écrit sans accent). Sur le téléphone la phrase se lit sans jargon : « Votre nom d'appairage ne correspond à aucun agent : contactez l'administrateur » (`mobDepotServiceLire`, textes dans `mob_synchro_ecran.dart`).

## 5. Preuves

- Domaine : `hos_fusion_test` (40), `mob_synchro_ecran_test`, `hos_poste_soins_test` (+ double administration), `gestes_reserves_test`, `roles_en_dur_global_test` (275 sites : +9 motivés, origines des trois gestes), `valeurs_en_dur_cliquet_test`.
- sync_dart : `hospitalisation_fusion_mere_test` (8, vraie mère), `reappairage_mobile_test` (3).
- Poste : `hospitalisation_sync_poste_test` (5 : vraie mère Dart, deux fileuls hors ligne et le poste de la mère), `mon_service_mere_test`.
- Banc Node : `hos-fusion.test.js` (27), scénario `HOS1` (16/16).
- Mobile : `synchronisation_reappairage_test` (9), `mon_service_ecrans_test` mis à jour (le refus `SERVICE_NON_AFFECTE` sur l'onglet est remplacé par l'absence de l'onglet et le message de réappairage).

## 6. Limites et non vérifié

- **Rôle de l'auteur déclaré par le poste** : la mère relit le geste dans sa matrice mais ne peut pas prouver que le rôle déclaré est celui de la session (l'appareil est authentifié, pas l'utilisateur). Le pont déclare le rôle de la session AU MOMENT de l'envoi (un geste fait par un agent puis envoyé après un changement de session porte le rôle du nouvel agent).
- **Identité par le contenu** : deux ordres de même détail le même jour pour le même dossier sont une seule fiche (la clé est « objet + horaire », comme demandé). Les champs de contenu d'un ordre (`detail`, `urgent`) et d'une prescription (`lignes`, `modalite`) sont des listes d'attente à valider avec le service.
- Le mode PAIR (copie à deux par le relais) n'est pas étendu à ces collections.
- `banc:dart` et `banc:cible` NON lancés (binaire `mere_bundle` non construit : le banc Dart sort sur `ENOENT`) ; PostgreSQL, charge, build Android release, capture sur téléphone réel NON vérifiés. Le réappairage n'a pas été essayé contre un relais réel (relais simulé par un petit serveur dans le test) ; la bienvenue de la mère après réappairage n'a pas été rejouée de bout en bout.
- Les alertes d'hospitalisation sont écrites sur la fiche et signalées dans « Mon service » ; la console de la mère ne les affiche pas encore dans un écran dédié (le compteur `doublesAdministrationsCompte` du pont est prêt).
- Suite complète du poste non lancée (consigne) ; `e2e_banc_test` du mobile a échoué une fois dans la suite complète du mobile et passe seul (à surveiller).
