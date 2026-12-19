# Bloc (consentement, textes validés), constante périmée et « Mon service » sur le mobile (validations du 23/11/2026, nuit)

Branche `tr-t9`. Suite de `bloc-poste-soins-23-11.md` (dont la section « Pas fait » sur l'écran mobile est levée ici) et de `mobile-direction-suites-23-11.md` (même canal chiffré, même interrupteur de publication, mêmes dépôts signés). Décisions de la Direction (`docs/prd/DECISIONS-2026-11-21.md`, « Validations une à une du 23/11/2026 (nuit) ») : intervention sans consentement signé REFUSÉE sauf urgence ; textes rédigés et validés par le MÉDECIN RESPONSABLE (versionnés) ; service d'un patient = AILE de la chambre d'admission ; constante périmée après 4 heures (réglage « à valider ») ; écran « Mon service » sur mobile : OUI.

## 1. Bloc

| Point | Fait |
|---|---|
| Intervention sans consentement | Déjà codé, désormais prouvé par trois cas (domaine `bloc_consentement_texte_test`, poste `mon_service_mere_test`) : refus nommé `CONSENTEMENT_REQUIS` (le code valait `CONSENTEMENT_MANQUANT` : renommé, aucun autre usage), urgence qui passe (signalée, jamais refusée), consentement signé qui passe. |
| Geste réservé `bloc_valider_texte_consentement` | Origine : Directeur Médical (le médecin responsable de la matrice, rôle `dm`) et chirurgien ; réglable par la fiche de rôle. Distinct de `bloc_signer_consentement`. La commande « Valider ce texte » est ABSENTE sans lui, et le droit est refait au geste (`BlocProgrammationPoste.validerTexte`). |
| Statuts et versions | `validation` = `brouillon` ou `valide` (+ `validePar`, `valideLe`, empreinte SHA-256 du texte validé). Un texte sans statut (fiche antérieure) n'est PAS validé. Versionné par code, version et date d'effet, comme avant. Un texte validé l'emporte sur un brouillon plus récent dans la sélection ; un texte validé ne se réécrit plus (`TEXTE_VALIDE_FIGE`, garde d'écriture du magasin, d'où qu'elle vienne) : on ajoute une version. |
| Un texte non validé ne se signe pas | `CONSENTEMENT_TEXTE_NON_VALIDE` (nommé, avec son geste : faire valider par le médecin responsable) ; le dossier opératoire le dit au lieu d'offrir la signature. |

Autres refus nommés : `TEXTE_DEJA_VALIDE`, `TEXTE_SANS_CONTENU`. Fichiers : `packages/domaine/lib/src/hospitalisation/bloc_programmation.dart`, `packages/domaine/lib/src/droits/gestes_reserves.dart`, `apps/poste/lib/donnees/bloc_programmation_poste.dart`, `apps/poste/lib/modules/m3/bloc_programmation.dart` et `bloc_dossier.dart`. Le logiciel ne fournit toujours AUCUN texte.

## 2. Constante périmée (poste de soins)

Réglage de clinique `soins.constantePerimeeHeures` (famille « Hospitalisation », défaut 4, bornes 1 à 24, valeur d'attente dite « à valider », versionné par date, hors bornes : retour à 4). Alerte nommée `CONSTANTE_PERIMEE` sur « Mon service » (poste et téléphone) quand la dernière constante date de plus de N heures ; à N heures pile elle n'est pas périmée ; sans constante, c'est `CONSTANTES_ABSENTES` (jamais « périmée »). Ce n'est pas un jugement clinique : seule l'âge du relevé compte. `hosPosteSoins` reçoit le délai (`constantePerimeeHeures`), le poste le lit par `seuilClinique`. Le service d'un patient reste l'aile de la chambre d'admission (testé).

## 3. « Mon service » sur l'application mobile

### Ce qui est livré au téléphone (cloisonnement RG-13)

- **Le service du soignant est fixé par le code d'appairage** (console de la mère, champ « Service du soignant (aile) », deux consoles) : colonne `service` des tables `codes` et `appareils` (migration additive), refus nommé `service_inconnu` hors du plan des chambres, `service_non_applicable` hors profil soignant. Jamais choisi sur le téléphone. Sans service : le téléphone dit `SERVICE_NON_AFFECTE` et la mère ne lui envoie rien.
- **Le poste de la mère établit, par service, la vue** (`ServiceMonServiceMere`, `hosPosteSoins` : la même règle que l'écran du poste) et la remet à la mère de synchronisation (`POST /admin/mon-service`) ; **la mère la livre** (`diffuserMonService`) par le canal chiffré aux seuls appareils de profil `soignant` actifs dont le rôle détient le geste réservé `consulter_service_mobile` (relu dans ses fiches `rbac` à chaque diffusion) ET dont le service est celui du message : un message n'est jamais envoyé à un téléphone d'un autre service.
- **Message `mon_service`** (schéma fermé `mobValiderMonService`, contrôlé à la mère puis à la réception) : service, délai de péremption, et par patient hospitalisé en cours : lit, chambre, code et nom, dernière constante (valeurs relevées), soins planifiés, ordres à exécuter, traitements à administrer, alertes nommées, date d'établissement. Ni adresse, ni téléphone, ni diagnostic (testé : ces chaînes n'apparaissent pas).
- **Fraîcheur** : « Établi le 23/11/2026 à 14h05 (il y a 12 min) », dite « ancienne » au-delà de la graine d'ancienneté du tableau de la Direction ; « constante périmée » est recalculée à l'heure du téléphone.
- **Le canal suit l'interrupteur de publication** : fermé, une notice `publication_suspendue` par téléphone (il retire sa vue et dit `PUBLICATION_SUSPENDUE`), plus de vue, et les dépôts « Fait » / « Administrer » sont refusés ; à la réouverture la vue repart.

### Droits

- Écran du téléphone `mon-service`, relié à l'écran du poste `m3-poste-soins` (`mobEcransManifeste`) ; l'écran ajouté par le logiciel n'est pas dans le manifeste engendré : ses droits sont DÉRIVÉS de la feuille de soins (`mobEcransServiceDerives`, même mécanisme que `DonneesNavigation.ecransAjoutes` du poste, appliqué à la graine ET aux fiches reçues). Aucun fichier engendré n'est édité à la main : la graine est étendue par la SOURCE (constantes du domaine). Le profil du simulateur (données engendrées de la maquette) reçoit l'écran par `mobEcransAjoutesAuProfil` (soignant, sage-femme) ; `mobEcranOuvertAuProfil` en tient compte.
- Gestes réservés (origines réglables par fiche de rôle) : `consulter_service_mobile` (infirmier, sage-femme, aide-soignante) et `executer_service_mobile` (infirmier, sage-femme). Le médecin prescrit, il n'exécute pas : même avec le geste accordé par une fiche, `SOIN_NON_HABILITE` (règle `hosExecuteSoins` du domaine).
- L'onglet « Mon service » de l'accueil soignant suit la matrice et le profil ; les commandes « Fait » et « Administrer » sont ABSENTES sans droit d'écrire l'écran ET sans le geste d'exécution, relus à chaque affichage et refaits au geste (`DROIT_RETIRE`, `EXECUTION_RESERVEE`).

### « Fait » et « Administrer » : dépôts signés

Même mécanisme que la validation signée de la Direction (collection `validationsDeposees`, genres `service_soin_fait` et `service_administrer`) : le téléphone compose un dépôt signé (agent, rôle fixé à l'appairage, date UTC, empreinte SHA-256, observation facultative) ; la mère le contrôle à l'arrivée (`refusDepotServiceMobile` : publication ouverte, service affecté, genre, objet signé, rôle, empreinte, geste réservé, capacité d'exécuter) et n'écrit RIEN en cas de refus nommé ; elle l'écrit sans champ de verdict, sous le rôle et le service FIXÉS à l'appairage ; le poste de la mère l'applique (`ExecutionServicePoste`, branché dans `ServiceValidationsDeposees.traiter`) par les gestes existants : « Fait » pose les mêmes champs que `EcranSoins.soinFait`, « Administrer » passe par `EcranAdministrations.administrer` (`hosAdministrer`, mêmes refus). Le patient doit être hospitalisé en cours dans le service du téléphone, sinon `HORS_SERVICE`. Verdict écrit sur la même fiche : « Transmis, en attente » tant que la mère n'a rien écrit (jamais « fait » avant elle), puis appliqué, déjà fait (`SOIN_DEJA_FAIT`, `ADMINISTRATION_DEJA_FAITE`) ou refus nommé (`SOIN_INTROUVABLE`, `ADMINISTRATION_NON_DUE`, `EXECUTANT_INCONNU`, `ADMINISTRATION_REFUSEE`, `HORS_SERVICE`…). Journal RG-12 : « fait par X, appliqué par la mère, dépôt Y ».

### Mise en page tablette

Cartes sur 1, 2 ou 3 colonnes selon la largeur, commandes d'au moins 48 px de haut et de large (testées), onglets défilants.

## 4. Preuves

- `packages/domaine` : `bloc_consentement_texte_test` (les trois cas du consentement, brouillon et validation, versions, garde, geste, réglage et alerte périmée), `mob_service_test` (droits dérivés de la matrice rôle par rôle, message cloisonné et fermé, dépôts et refus nommés, affectation du service) ; cliquets `roles_en_dur_global_test` (262 sites : +7 motivés, origines des trois gestes) et `valeurs_en_dur_cliquet_test` conformes.
- `packages/sync_dart` : `mon_service_mobile_test` (livraison par service et par geste, aucun message d'un autre service, message non conforme, geste retiré, intervalle, interrupteur, refus des dépôts, rôle et service fixés par la mère, réception schéma fermé, notice de suspension).
- `apps/poste` : `mon_service_mere_test` (bloc : refus et passage ; textes : validation, garde ; vue par service, réglage daté de péremption, « Fait » et « Administrer » appliqués sous le nom de l'agent, `HORS_SERVICE`, verdict écrit sur la fiche).
- `apps/mobile` : `mon_service_ecrans_test` (écran, fraîcheur, vue vide, refus nommés, tablette et 48 px, dépôts signés, acquittement, commandes absentes sans le droit, droit retiré à chaud, publication suspendue).

## 5. Limites et non vérifié

- **Source des données : le magasin du poste de la MÈRE.** La feuille de soins (`soins`), les ordres (`taches`), les prescriptions et administrations d'hospitalisation ne sont PAS dans les collections que le pont d'activité synchronise (seuls admissions et constantes le sont) : la vue du téléphone reflète donc ce que le poste de la mère détient ; les soins saisis uniquement sur un fileul d'un service n'y sont pas encore. Les faire voyager exige des règles de fusion (un passage administré deux fois) : non fait, à décider.
- L'exécutant d'un « Administrer » est retrouvé par le NOM de l'agent saisi à l'appairage dans les soignants qui exécutent les soins : sans correspondance, refus nommé `EXECUTANT_INCONNU` (rapprocher le nom ou administrer au poste).
- Le build Android release (clé de signature) n'a pas été lancé ; pas de capture sur téléphone réel ; `MoteurMobileSync.deposerService` et la lecture des acquittements ne sont prouvés que par leurs parties (faux moteur qui compose comme le vrai, mère et mobile Dart testés sans relais) ; ni `banc:cible` (relais Laravel réel) ni le banc Node n'ont été étendus à ce scénario. Le relais n'a reçu aucune modification (reste opaque ; il ne connaît pas le service).
- Un téléphone déjà appairé n'a pas de service : il faut un nouveau code d'appairage qui le nomme (refus `SERVICE_NON_AFFECTE` en attendant). L'écran « Rôles & permissions » règle les trois nouveaux gestes comme les autres (non essayé à l'écran).
- `assistant_ecran_droits_test` (domaine) échoue sur `rolesBase.json : pharmacien` et `sauvegarde_horssite_test` (sync_dart, vrai relais Node) sur une coupure de connexion locale : étrangers à ce chantier (non corrigés ici).
