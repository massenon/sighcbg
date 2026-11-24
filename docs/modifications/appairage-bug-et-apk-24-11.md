# Appairage d'un poste et d'un mobile : bug détecté et corrigé, profils, tableau des appareils, APK (24/11/2026)

Constat de la Direction (images 134 à 139, « suite » du 24/11/2026) : « on n'arrive pas à appairer un poste ni le mobile ; ça ne s'enregistre pas dans le tableau ; détecte le bug ». Le tableau des appareils de la mère (`mere-appareils`) et celui du relais côté poste (`rls-appareils`) lisent tous deux `GET /admin/etat` de la mère (table `appareils`).

## 1. Reproduction et causes réelles

Test de bout en bout `packages/sync_dart/test/appairage_e2e_relais_test.dart` : une vraie mère (`Mere`), le VRAI relais Laravel (`php -S` depuis `apps/web/public`, SQLite jetable migrée, secret de la mère dédié, port libre), un vrai fileul (`Fileul`) et le moteur du mobile (`Mobile`). Il génère un code à la mère (`/admin/code`, `/admin/code-mobile`), le saisit sur l'appareil, puis relit `GET /admin/etat` (ce que lit le tableau). Il est ignoré, avec sa raison, quand PHP ou `apps/web/vendor` manquent.

**Observé avant correctif** (relais et moteur de la veille) :

| Essai | Résultat |
|---|---|
| `POST /mere/code` avec le corps `{}` | `200 {ok:true}` : une ligne de code d'empreinte vide est écrite, rien d'utilisable |
| Mobile : code saisi, 20 tours de relève | l'appareil n'apparaît JAMAIS à la mère ; côté mobile `derniere_erreur=reseau`, `hors_ligne`, enveloppe « hello » n° 1 jamais déposée (`depose=0`) ; aucune alerte à la mère |

Causes (la première est la cause du « rien dans le tableau » mesurée) :

1. **Délais de 1,5 s contre un relais lent et saturé par la mère.** Le serveur intégré de PHP (le relais d'essai) traite une requête à la fois, ~0,7 s chacune sur ce poste (pas d'opcache). La mère lançait cinq tours de relève de 250 ms en parallèle : leurs requêtes occupaient le relais, celles du téléphone attendaient derrière et dépassaient le délai de réponse de 1,5 s (`mobile.dart`, `pont.dart`). Le téléphone concluait « réseau », ne déposait jamais son premier message, et la mère n'apprenait rien. Un hébergement mutualisé au premier appel est exposé au même délai trop court.
2. **Aucune adresse de relais saisissable sur le téléphone** : `SIGH_RELAIS` valait par défaut `https://relais.exemple.bj` (valeur d'exemple) ; un APK construit sans `--dart-define` ne pouvait donc jamais appairer, et l'adresse `http://…` d'un essai local n'était ni saisissable ni permise par Android (trafic en clair refusé).
3. **Relais : un code déclaré sans empreinte était accepté** (`{ok:true}`) sans rien poser de joignable.
4. **Mère : un code mobile que le relais ne reçoit pas restait émis**, l'erreur remontait brute (500) et le code était orphelin, jamais appairable.
5. **Tableau** : un code émis n'avait aucune ligne avant le premier contact de l'appareil ; l'état disait « Actif » ; ni date d'appairage ni profil de poste ; pas de bouton Actualiser ; refus affichés bruts (`$e`).
6. **Poste fileul** : le code d'un poste ne portait aucun profil, donc rien à enregistrer, afficher ni appliquer.
7. **Mobile Android : la base ne s'ouvrait pas** (`sigh-mobile.db`, chemin relatif : « unable to open database file », trouvé en lançant l'APK sur l'émulateur) ; l'application restait sur son écran d'attente et l'écran d'appairage n'apparaissait jamais. Corrigé : la base vit dans le dossier privé de l'application (`path_provider`, `apps/mobile/lib/main.dart`).

## 2. Correctifs

- **Relais** (`RelaisController::code`) : empreinte SHA-256 exigée (64 hexadécimaux), sinon `422 hash_invalide` (code, motif, geste), rien d'écrit. Test `RelaisTest::test_un_code_declare_sans_empreinte_valable_est_refuse_et_rien_n_est_ecrit`.
- **Moteur** (`packages/sync_dart`) : délai de réponse du relais `delaiReponseRelaisMs` = 15 s (la connexion garde 1,5 s : relais éteint, refus immédiat) ; les appels de la mère au relais passent UN PAR UN (`Pont.rel`), de sorte qu'un seul appel de la mère est en vol et que le téléphone garde sa place ; mobile : adresse de relais saisie (`relais`, normalisée : `relais.exemple.bj` devient `https://…`, `http://hôte:port` est gardée), rangée en base du téléphone et utilisée ensuite partout (`Mobile.adresseRelais`) ; refus nommés `adresse_relais_invalide` (422), `relais_injoignable` (503), `relais_reponse_invalide` (502) avec geste ; mère : `codeMobile` retire le code et rend `503 relais_injoignable` / `relais_refuse_code` si le relais ne l'a pas reçu ; `POST /admin/code` accepte le `profil` d'un poste (forme contrôlée, `422 profil_invalide`), l'appairage l'enregistre avec l'appareil (`appareils.profil`) et le rend au fileul (`Fileul.profilPoste`) ; `GET /admin/etat` rend aussi `codes` (émis, non saisis, non expirés ; jamais le code) et le service des appareils.
- **Mobile** (`apps/mobile`) : champ « Adresse du relais (facultatif) » à l'appairage, refus dits en français (code expiré, code déjà utilisé, code inconnu, appareil déjà appairé, relais injoignable) ; le build de DÉBOGAGE autorise le trafic en clair (`src/debug/AndroidManifest.xml`), le build release le refuse comme Android.
- **Poste mère** (`mra_supervision.dart`, `mra_affectation.dart`, `client_mere.dart`) : la ligne existe dès l'émission du code (« En attente d'appairage », expiration, type, profil), puis devient « Appairé » avec « Appairé le », « Profil et fonction » et « Dernier contact » ; bouton **Actualiser** ; refus lisibles (`phraseRefusAppairage` : code expiré, déjà utilisé, inconnu, appareil déjà appairé, relais injoignable, service de la mère muet) avec le geste que la mère nomme.

## 3. Profils à appairer

| Profil demandé | Rôle de la matrice (poste) | Mobile |
|---|---|---|
| Comptable | `comptable` | pas d'application mobile pour ce profil (voir « Ce qu'il reste ») |
| Gestionnaire de stock | `stock` | idem |
| RH | `rh` (**archivé** dans la matrice : proposé « (archivé) », refusé avant l'appel de la mère en disant de rouvrir le rôle) | idem |
| Direction | `direction` | profil « Direction » (rôles qui détiennent le droit de consulter le tableau de bord, lus de la matrice) |
| Accueil | `reception` | « Réception de secours » |
| Caisse-Pharmacie | `caissier` (« Caissier — Dispensaire (Pharmacie) », avec sa session de caisse) | idem poste uniquement |
| Laborantin/Biologiste | `laborantin` | pas d'application mobile |
| Médecin | `medecin` | Soignant, fonction Médecin |
| Sage-femme | `sage_femme` (poste) | Soignant, fonction Sage-femme |
| Infirmier | `infirmier` | Soignant, fonction Infirmier |

- **Poste** : la liste de l'écran « Appairer un poste » est lue de la matrice en force (`profilsDePoste`, rôles `rbac.json` superposés aux décisions de droits), jamais écrite dans l'écran. Le profil choisi part avec le code, est enregistré avec l'appareil (`appareils.profil`), affiché au tableau (libellé du rôle), rendu au poste à l'appairage, rangé dans ses réglages (`profil_poste`) et **borne ses écrans** : `MatriceDroits.borneeAuProfil` garde, pour chaque rôle, l'intersection de ses droits et de ceux du profil ; la coque l'applique avant tout calcul de navigation (un administrateur sur un poste « Caissier » n'ouvre que les écrans du caissier). Un profil inconnu ou archivé ne borne rien (un poste ne devient jamais inutilisable) ; l'appairage à un rôle archivé est refusé en amont.
- **Mobile** : profils `soignant` (fonctions de `mobFonctions` : médecin, sage-femme, infirmier, aide-soignant), `reception`, `direction` ; fixés par le code, relus par la mère à chaque dépôt, appliqués à la première connexion (test de bout en bout : `profil=soignant`, `fonction=infirmier` reçus de la mère).

## 4. Preuves

- `dart test test/appairage_e2e_relais_test.dart` (sync_dart) : 6 essais (relais réel : code sans empreinte refusé ; mobile appairé avec profil visible à la mère et reçu du téléphone ; code à usage unique et refus nommés ; poste appairé avec profil ; code en attente puis retiré ; adresse `http://` saisie, adresse invalide, relais éteint). Compter ~1 minute (PHP sans opcache).
- `dart test` ciblés sync_dart (réappairage, validité du code, mobile, SMS, pont pair, supervision, santé de synchronisation) : 79 verts.
- `packages/domaine/test/poste_profil_test.dart` : les dix profils sont des rôles de la matrice ; borne par profil ; profil archivé ou inconnu sans effet.
- `apps/poste` : `mra_ecrans_test.dart` (ligne en attente, « Appairé », date, profil, Actualiser, liste lue de la matrice, refus dits), `installation_ecrans_test.dart` (profil rangé et borne les écrans), `bout_en_bout_test.dart`, `fileul_miroir_vide_test.dart` : 63 verts.
- `apps/web` : `php artisan test --filter=Relais` (vendor recopié depuis le dépôt principal, base SQLite en mémoire).

## 5. APK

- Construit : `cd apps/mobile && flutter build apk --debug --dart-define=SIGH_RELAIS=http://10.0.2.2:8100` (SDK dans `%LOCALAPPDATA%\Android\sdk`). Le build échouait avant : AGP 9.1.0 sous le minimum de Flutter (9.1.1, `settings.gradle.kts` relevé) et `java.util.Properties` non résolu dans `app/build.gradle.kts` (import ajouté).
- Fichier (hors dépôt, jamais commité ; `apps/mobile/android/build/` n'est pas ajouté non plus) : `C:\Users\tempuser\AppData\Local\Temp\claude\062a95ad77877a99\8bc64497-1101-4090-817a-c06076823f07\scratchpad\apk\sigh-cbg-mobile-debug.apk`, SHA-256 `021a164021d6c642cfcf0f7ab6f7033bd53bb0f190b168bdf63f70141148441c`.
- **Release** : non construit, aucune clé de signature (`android/key.properties` et `SIGH_KEYSTORE*` absents ; la construction release s'arrête sans clé : `docs/guides/SIGNATURE-ANDROID.md`).
- **Émulateur** : aucun appareil ni AVD n'existait ; l'image système Android 35 (Google APIs x86_64) a été installée avec `sdkmanager` et l'AVD `sigh_essai` créé (disque de données 8 Go : les 172 Mo d'APK ne tenaient pas dans l'espace par défaut). APK installé et lancé ; captures `ecran-4.png` (écran d'appairage avec le champ « Adresse du relais ») à `ecran-6.png` (écran du code PIN) dans le dossier de l'APK.
- **Appairage réel vérifié** : relais Laravel sur `127.0.0.1:8100`, mère Dart sur `9100` ; code `soignant` / `infirmier` émis à la mère, saisi sur l'émulateur avec l'adresse `http://10.0.2.2:8100` ; la mère liste aussitôt l'appareil (« Tel Infirmier », mobile, actif, profil `soignant`, fonction `infirmier`, date d'appairage, dernier contact) et le téléphone affiche « Soignant (infirmier) » à son premier contact.
- Téléphone réel : le même APK en débogage USB (`adb install -r`), l'adresse du relais saisie à l'appairage (`http://IP-du-PC:8100` en essai local ; le pare-feu du PC doit laisser passer le port). Un APK de production se construit avec `--dart-define=SIGH_RELAIS=https://…` et la clé de signature.

## 6. Ce qu'il reste

- Mobiles « Comptable », « Gestionnaire de stock », « RH », « Caisse-Pharmacie », « Laborantin » : l'application mobile n'a aucun écran pour ces rôles (profils `soignant`, `reception`, `direction` seulement) ; à décider par la Direction avant de les ajouter.
- Le rôle `rh` est archivé dans la matrice : pour appairer un poste RH, le rouvrir (Rôles et droits), comme le pharmacien.
- L'écran « Appareils » du relais (`rls-appareils`) ne montre pas encore le profil du poste.
- Le build release exige la clé de signature (`docs/guides/SIGNATURE-ANDROID.md`) : non fournie ici, aucun APK release n'a été produit.
