# Nouveau ruban « Hospitalisation », droits d'affichage, vidage et configuration (23/11/2026)

Branche `tr-rub`. Trois demandes de la Direction, chacune expliquée, corrigée, testée.

## A. Le ruban « Hospitalisation »

**Construction du ruban (constat).** Le manifeste de la maquette (`manifeste.json`, engendré) donne des DOMAINES (onglets), chacun avec des RANGÉES (une par module : le méga-menu) qui listent des ÉCRANS. Le poste ne modifie jamais ce fichier : `DonneesNavigation.adapterManifesteJson` (domaine « Finances », lien « Importation de données », « Tarifs de consultation ») et `adapterManifeste` (écrans ajoutés) l'adaptent au chargement. `Manifeste.ruban(matrice, rôle)` filtre par les droits : une rangée sans écran visible et un domaine sans rangée n'existent pas (commande absente, pas grisée).

**Changement.** Nouvelle adaptation n° 4 de `adapterManifesteJson` : les rangées principales M3 (Hospitalisation, 20 écrans), M4 (Maternité, Naissances & Décès, 14) et M5 (Laboratoire, 15) passent du domaine « Soins » à un nouveau domaine inséré juste après lui. Les écrans de ces modules prennent le même domaine (fil d'Ariane de la coque : Accueil > Hospitalisation > module > écran ; page d'accueil du module et plan du site lisent le même manifeste). « Soins » garde Patients & Dossier médical, Consultations & prescriptions, Imagerie, Spécialités, Médecine du travail.

**Un seul réglage pour le nom.** `DonneesNavigation.nomRubanServicesCliniquesParDefaut = 'Hospitalisation'` (décision de la Direction du 23/11/2026 ; nom proposé d'abord : « Services cliniques » ; modifiable). C'est le seul endroit du code où le nom est écrit (un test le vérifie) ; `adapterManifesteJson(..., nomRubanServicesCliniques: ...)` accepte un autre nom, et tout (rangées, écrans, ruban, fil d'Ariane, matrice) suit. Pour renommer : changer cette constante. Icône : `iconeRubanServicesCliniques` (`heart-pulse`).

**Inchangés** : identifiants d'écrans, modules M1 à M14, rôles, collections, droits, ordre des écrans, libellés, raccourcis du ruban (Patients, Consultations, Pharmacie, Facturation), recherche globale (elle lit les écrans, pas le domaine), fermetures de module.

**Écrans de configuration qui affichaient le domaine.** « Rôles & permissions » (`m14-roles`) et `cfg-modules` lisent la collection `modulesManifeste` (jeu livré, domaine de la maquette). `rangeesManifeste` (m14) rend désormais le domaine du manifeste ADAPTÉ : ils disent « Hospitalisation · M3 ». Le jeu livré et ses fixtures ne bougent pas. Cet écran règle les droits par MODULE (M1 à M14) et non par ruban ou section : le nouveau ruban n'a pas de ligne propre, ses droits se règlent par les lignes M3, M4 et M5, comme avant (ni ligne en double, ni source de plus).

## B. Droits d'affichage

Le ruban suit les droits sans code de plus : la visibilité d'un écran vient de la matrice (`peutVoir`), la section et le ruban se déduisent de ce qui reste. Test `apps/poste/test/ruban_services_cliniques_test.dart`, pour CHAQUE rôle de `rbac.json` (poste et mère) :
- les écrans visibles dans chacune des trois sections sont exactement les mêmes qu'avant le déplacement, et exactement ceux que la matrice ouvre ;
- une section sans écran visible est absente, le ruban n'apparaît que si au moins un écran déplacé est visible (il existe des rôles des deux sortes) ;
- « Soins » (hors trois sections) et les autres domaines, leurs nombres d'écrans, les raccourcis et les pages d'accueil de module sont identiques.

## C. Vidage du jeu de démonstration : la configuration ne s'efface plus

**Cause.** Les spécialités (`specialites`, 14 fiches : le méga-menu « Spécialités » est engendré par ces fiches), les chambres et les lits étaient classés « activité » : absents de `cfbEssentielles`, donc archivés par « Archiver le jeu » et effacés par la suppression physique, ce qui vidait le méga-menu et les choix de service. (Reproduit : la spécialité disparaît, le menu et `servicesDeLaClinique` aussi.)

**Correction.** Nouvelle liste du domaine `cfbConfigurationOrganisation = [specialites, chambres, lits]` et fonction poste `cfbCollectionsConservees()` (essentielles + organisation + techniques) lue par tous les gestes : archivage, suppression physique, purge d'un fileul après suppression de la mère, bilans de l'écran. Liste à part et non ajout aux essentielles : celles-ci définissent aussi ce que la mère diffuse (famille R, « la mère seule écrit ») ; changer la propagation des spécialités n'était pas l'objet. La mère ne détient pas `specialites` (collection inconnue du moteur) et gardait déjà `chambres`.

**Audit des autres collections de configuration.** Conservées (déjà) : `secteurs` (services), `naturesFacture`, `typesVersement`, `modalitesVersement`, `centresCouts`, `postes`, `modulesActifs`, `rbac`, `rolesBase`, `modulesManifeste`, `reglages`, paramètres versionnés, barèmes (AIB, NS131), identité légale, obligations fiscales, tarifs, catalogues, référentiels (actes, analyses, examens, unités, emplacements…), `installationClinique`, et toutes les autres de `cfbEssentielles`. Corrigées ici : `specialites`, `chambres`, `lits`. Laissées en activité, volontairement : `fichesPoste` (décision de la Direction du 01/11/2026 : les fiches de poste de démonstration partent), `tachesPlanifiees` (instantané du planificateur du serveur, pas un réglage du poste), `checklistsBloc`, `planAnnuel`, `plansTravail` (saisies d'activité). Comptes `utilisateurs` sans mot de passe : retirés comme avant (décision du 03/11/2026, ce ne sont pas de la configuration). Fiches fictives de `produits`, `fournisseurs`, `souscripteurs`, `ambulances`, `prestataires` : retirées comme avant (décision du 21/11/2026).

**Test** `apps/poste/test/vidage_configuration_test.dart` : après archivage, puis après suppression physique (sauvegarde chiffrée réelle), les spécialités actives (dont une créée après livraison), le méga-menu « Spécialités » du ruban et la liste des services restent ; aucune fiche d'aucune collection de configuration n'est perdue ; l'activité, elle, est vidée. Test de domaine : `cfb_vidage_donnees_test.dart`.

## Limites

Pas de vérification visuelle du ruban à l'écran (tests de widgets et de données seulement). Le réglage du nom est une constante de code, pas un paramètre saisi en base : si la Direction veut le changer sans livraison, il faudra l'ajouter aux paramètres versionnés.
