# Guide de portage vers SIGH-CNT : ce qui a été fait dans SIGH-CBG (état du 28/11/2026)

À qui s'adresse ce guide : à la personne qui applique les changements de SIGH-CBG à SIGH-CNT. Il explique, rubrique par rubrique, ce que la Direction a demandé, ce qui a été fait, où se trouve le code, comment le vérifier et ce qu'il faut adapter dans l'autre clinique. Les détails de chaque rubrique sont dans le document de détail cité, qui existe dans `docs/modifications/`. La liste des modifications est dans `docs/baguidi/JOURNAL-MODIFICATIONS.md`, les décisions dans `docs/prd/DECISIONS-2026-11-21.md`.

## 0. Comment appliquer

1. Appliquer le patch `docs/modifications/patch-25-26-11-2026-sources.diff` (280 fichiers, régénéré le 30/11/2026 : code, tests, vecteurs, scripts ; sans jeu de démonstration). Vérification : `git apply --check` puis `git apply`. Les fichiers de droits (cinq copies de la matrice et de ses références) sont dans un second patch, `docs/modifications/patch-droits-30-11-2026.diff` : à n'appliquer qu'après avoir comparé avec les rôles de CNT (voir le chapitre 22).
2. Copier à la main ce que le patch ne porte pas :
   - `apps/poste/assets/img/logo-monochrome-noir.png` (et `docs/images/logo-monochrome-blanc.png`) : fichiers binaires ;
   - le changement de `packages/domaine/test/roles_en_dur_global_test.dart` (une de ses lignes pèse 2,7 Mo, donc hors patch) : voir le chapitre 3 du dossier `modifications-25-26-11-2026.md` ;
   - les services, rôles de responsable et données propres à Baguidi ne se reportent pas : écrire ceux de CNT (`apps/poste/tool/jeu_baguidi/socle.dart` n'est pas dans le patch).
3. Passer le contrôle d'identité (`node tools/baguidi/controle-identite.mjs` doit dire 0), puis la suite du poste (`flutter test`, seule sur la machine, TZ=UTC).
4. Rien n'est écrit en dur : l'identité de la clinique, les coordonnées, l'adresse du relais et le logo viennent de la configuration.

## 1. Fiches à créer (recherche → fiche)

**Demande.** Retrouver un patient, un fournisseur, un agent, une compagnie d'assurance, une facture, un médicament, un acte, un certificat, un résultat de laboratoire, et tomber sur sa fiche (identité, historiques, actions), pas sur la liste.

**Fait.**
- Douze types de fiches sont ouverts depuis la recherche : patient, personnel, fournisseur, compagnie d'assurance, facture patient et fournisseur, médicament, acte, certificat ou attestation, résultat de laboratoire, plus prescripteur, analyse du catalogue et compte comptable.
- Fiches complétées : onglet Documents de la fiche fournisseur (liste, ouverture, rattachement), lien produit - allergie avec refus nommé à la délivrance, journal d'audit sous les fiches patient et agent.
- Un filtre « Patients : … » dans la recherche, limité par le droit de l'écran de la fiche.

**Où.** Domaine `RechercheFiches` et passerelle `CiblesFiches`. Recherche globale : `apps/poste/lib/shell/recherche_globale.dart`. Fiches : `apps/poste/lib/modules/fiches/`.
**Détail :** `recherche-fiches-23-11.md`, `relais-limites-corrigees-24-11.md`, `fiche-prescripteur-et-ruban-rh-24-11.md`.
**Adapter pour CNT.** Rien de propre à Baguidi : les fiches lisent les collections. Vérifier que les droits des écrans de fiche existent dans la matrice de CNT.

## 2. Barre de recherche améliorée

**Fait.** Les résultats se classent par rang et par type avec une pastille de type ; « fournisseurs » et « prescripteurs » sont retrouvés ; Entrée ouvre le premier résultat ; des champs de recherche ont été ajoutés à des listes qui n'en avaient pas ; chaque résultat respecte les droits du profil.
**Détail :** `recherche-fiches-23-11.md`, `services-specialites-recherche.md`.
**Test :** les tests de la recherche globale et de `RechercheFiches` (domaine).

## 3. Reconstruction de pages avec le design system

Les pages reprises utilisent maintenant les composants communs au lieu de mises en page propres :
- **Cartes uniformes** : `CarteAccesSigh`, `RangeesEgalesSigh` (kit : `apps/poste/lib/kit/carte.dart`). Titre et description sur 2 lignes au plus, même hauteur par rangée. Détail : `cartes-uniformes-import-23-11.md`.
- **Compteurs (KPI)** : `KpiSigh` et `KpiGrilleSigh`, libellé, valeur et sous-texte sur une seule ligne, toutes les cartes d'une rangée à la même hauteur, jetons d'espacement `EspaceSigh`. Détail : `kpi-alignement-legendes-25-11.md`.
- **Dossier opératoire** et **fiche prescripteur** refaits : `dossier-operatoire-refonte-24-11.md`, `fiche-prescripteur-et-ruban-rh-24-11.md`.
- **Modales d'édition** : `modales-edition-editeur-riche-25-11.md`.
- **Écrans d'accès** (installation, connexion, verrou) : plein écran, marges réduites ; le plein écran au démarrage a ensuite été retiré (F11 à la demande), voir `ecrans-acces-reglages-poste-23-11.md`.

**Règle à garder.** Les valeurs de design viennent des jetons (`docs/design/design-tokens.json`), jamais d'une couleur ou d'une taille écrite dans l'écran. Les jetons sont engendrés : on les régénère, on ne les édite pas.

## 4. Barre d'outils des tableaux : une seule ligne

Recherche, filtres et commandes (Colonnes, Exporter, « Nouveau » / « Ajouter ») tiennent sur **une seule ligne** quand la place suffit : la recherche se rétrécit (jusqu'à 160 px) avant que le bouton de création ne passe à la ligne. La colonne « Actions » disparaît quand aucune ligne n'a de commande.
**Où :** `apps/poste/lib/kit/tableau.dart`. **Test :** `kit_filtres_test`. **Détail :** chapitre 5 de `modifications-25-26-11-2026.md`.

## 5. Assistant d'aide en tiroir (offcanvas)

L'assistant s'ouvre en **tiroir** par-dessus l'écran de travail en cours, au lieu d'un écran qui remplace le travail.
**Où :** coque `apps/poste/lib/shell/coque.dart` (`_ouvrirAssistantEnTiroir`), `EcranAssistant(enTiroir:)`. **Test :** `apps/poste/test/assistant_tiroir_test.dart`. **Détail :** chapitre 14 de `modifications-25-26-11-2026.md`.
**Validations de l'assistant :** neuf fiches d'aide rédigées (Q4, Q29, Q58, Q64, Q68, Q80, Q84, Q94, Q99) sont livrées validées par la Direction, tracées au journal ; migration non destructive d'un poste déjà chargé ; l'assistant les cite. Détail : `fiches-aide-assistant-redigees-24-11.md`, `validations-fiches-ns-grille-riche-25-11.md`.
**Adapter pour CNT.** Le contenu des fiches d'aide est propre à la clinique : faire valider les siennes par la Direction de CNT ; ne pas reprendre les validations de CBG.

## 6. Importation de données

**Ce qui a changé.**
1. **Le méga-menu « Importation de données » est supprimé** du ruban Système (il y tenait 26 écrans). Un seul lien « Importation de données » du domaine Administration ouvre la page d'accueil du module (`imp-accueil`). Le mot « IMP » est retiré des libellés. La rangée reste au manifeste (plan du site) mais n'est plus dessinée au ruban (`RangeeRuban.auRuban`, `libellesRuban`).
2. **Nouvel écran d'accueil** : « Jeux d'import et historique des lots », en cartes uniformes sans « Source », « Écrit dans », « Ouvrir » ; la carte entière ouvre le jeu ; badge « Validé » ou « Proposition à valider » pour un jeu dont les valeurs n'ont pas de source officielle.
3. **Bouton « Importer » dans les écrans** : un seul composant partagé (`apps/poste/lib/kit/importer.dart`, `actionsImporter(context, 'jeu')`) donne le bouton et sa fenêtre en trois étapes (modèle .xlsx/.csv, vérification complète sans rien écrire, import en un seul geste, tout ou rien). Il est posé dans les actions d'en-tête de 32 écrans (produits, personnel, prestataires, patients, catalogue, tarifs, centres de coûts, pièces, natures, imagerie, fiche prescripteur, etc.). La commande est **absente, jamais grisée**, sans le droit d'importer.
4. **Catalogue vide** : un catalogue de laboratoire ou de pharmacie vide affiche le statut « À importer » (et non « Intégré — tarifs à confirmer »).

5. **Tableau vide** (28/11/2026) : quand l'écran appartient à un module qui importe ses données et que les données que le jeu alimente sont **absentes**, le tableau vide propose « Importer » ; la fenêtre d'import s'ouvre par-dessus l'écran courant, on ne le quitte pas. Le bouton est absent sans le droit d'importer ; il n'apparaît ni pour une recherche sans résultat, ni pour une liste d'archives, ni pour un tableau secondaire vide d'un écran qui a déjà ses données. Mécanisme : la coque pose `JeuImportEcran` (le jeu déclaré par `actionsImporter` dans l'en-tête de l'écran) ; `TableauSigh` (`proposerImport`) et `VideSigh` le lisent. Fichiers : `apps/poste/lib/kit/importer.dart`, `kit/tableau.dart`, `kit/carte.dart`, `shell/coque.dart` ; test `import_tableau_vide_test.dart`.
6. **Accès rapides** : le héros de l'écran (accès rapides de l'en-tête) porte déjà l'accès « Importer » du jeu de l'écran (`accesRapides(... ecranImport, peutImporter ...)` dans `shell/coque.dart`).

**Où :** `apps/poste/lib/kit/importer.dart`, `apps/poste/lib/import/`, `DonneesNavigation.adapterManifesteJson`. **Détail :** `cartes-uniformes-import-23-11.md`, `personnel-voyage-import-produits-23-11.md`, `export-xlsx-et-vidage-tarifs-24-11.md`.
**Adapter pour CNT.** Le jeu livré est vidé : à l'installation, les tableaux sont vides et l'importation se fait par le bouton de l'en-tête ou par le bouton du tableau vide. Les 27 classeurs de `docs/donnees-livrees/` sont ceux de Baguidi ; produire ceux de CNT avec `apps/poste/tool/exporter_jeu_xlsx.dart`.

## 7. Ruban « Hospitalisation »

**Composition** (ordre de la capture de la Direction) : Spécialités, Médecine du travail, Hospitalisation, Maternité-Naissances-Décès. Le Laboratoire reste dans « Soins », avec tous ses écrans. « Soins » garde Patients et dossier médical, Consultations et prescriptions, Imagerie médicale, Laboratoire.
**Un seul réglage pour le nom** : `DonneesNavigation.nomRubanServicesCliniquesParDefaut = 'Hospitalisation'` ; on le renomme là, nulle part ailleurs.
**Méga-menus** : chaque module du ruban garde son méga-menu de rangées ; le manifeste engendré n'est pas modifié (adaptation n° 4 de `adapterManifesteJson`). Le vidage du jeu de démonstration ne vide plus les spécialités, chambres et lits.
**Ruban RH** : « Prescripteurs et exécutants de soins » et la fiche quittent Système pour le ruban RH, rangée « Personnel de soins » ; la fiche prescripteur reprend le design de référence. « Pilotage RH » est retiré du ruban Pilotage ; « Statistiques RH » n'est cité que par la rangée principale.
**Détail :** `nouveau-ruban-rbac-vidage-23-11.md`, `fiche-prescripteur-et-ruban-rh-24-11.md`, `ruban-accueil-hospitalises-24-11.md`.

## 8. Demandes d'accès, appairages, relais

- **Demande d'accès d'un fileul** : le poste demande son accès par le relais (onglet « Demander l'accès » de « Rejoindre une clinique ») ; la mère voit la demande à son écran (Approuver, Refuser, Bloquer l'expéditeur, bouton « Détail » avec la décision), une alerte modale de relance et un bouton dans la barre du haut. L'adresse du relais vient de la configuration de la clinique, préremplie à l'installation. Détail : `demande-acces-fileul-24-11.md`, `demande-acces-par-le-relais-24-11.md`, `demande-acces-simplifiee-relance-24-11.md`. Écran : `apps/poste/lib/modules/mere/mrd_demandes_acces.dart`.
- **Écran « Appareils et appairage »** : colonnes réduites à l'essentiel, bouton « Actualiser » sur la ligne des boutons ; codes d'appairage **sans expiration** par défaut (réglage `mere.validiteCodeAppairageMinutes`, 0 = sans expiration, à usage unique et annulable) ; plus de doublons ; bouton « Retirer de la liste » avec motif sur un code expiré ou annulé ; boutons d'action présents dans tous les tableaux qui en ont besoin. Détail : `appairage-crud-notifications-24-11.md`, `code-appairage-affichage-25-11.md`, chapitre 4 de `modifications-25-26-11-2026.md`.
- **Pastille « Hors ligne »** corrigée, icône de synchronisation dans la barre du haut : `pastille-premier-echange-24-11.md`, `synchronisation-barre-superieure-24-11.md`.
- **Message d'erreur « Saisie journalisée, non appliquée — Simulation »** : il venait de l'écran « Paramètres fiscaux » du module e-MECeF, une saisie simulée qui ne conservait rien. Ce formulaire est en lecture seule et le bouton ouvre l'écran réel `cfg-fiscalite`. Test : `mecef_test`.

## 9. Éditeur de texte riche

Composant du kit `EditeurTexteRiche` (paquet `flutter_quill` 11.6.0, licence MIT, hors ligne), champ `TypeChamp.texteRiche`. Le rendu est fait en Dart pur (`texte_riche.dart` : texte brut, HTML assaini par liste blanche, lignes du PDF). Utilisé par : modèles de rapports éditables, types de pièces certifiantes (avec un jeu fermé de variables `{{…}}`), documents rédigés cliniques et administratifs (anesthésie, laboratoire, spécialités, procès-verbaux, fiches de poste). Les champs courts restent simples (cliquet `textarea_documents_rediges_test`).
**Détail :** `editeur-texte-riche-modeles-rapports-23-11.md`, `audit-textarea-editeur-riche-25-11.md`, `types-pieces-editeur-riche-et-boutons-heros-24-11.md`.
**Attention.** Le paquet ajoute des plugins : lancer `flutter pub get` dans `apps/poste` et reconstruire.

## 10. Rapports

- **Modèles de rapports** : chaque modèle se télécharge en PDF (papier à en-tête, emplacement choisi) ; modèles éditables : `rap-telechargement-modeles.md`.
- **Impressions refaites** (27 et 28/11/2026) : voir le chapitre 11.

## 11. Impressions (27 et 28/11/2026)

- « La Directrice Administrative » devient « La Direction » dans les signatures (le libellé est fixe pour la Direction, il ne se surcharge plus par l'organigramme).
- **Logo monochrome noir** en en-tête de toutes les impressions (en-tête en trois zones de l'A4 et du PDF, fiche paysage) : `LogoClinique.assetImpression` ; l'écran garde le logo en couleur.
- **Facture normalisée A4** avec bloc fiscal e-MECeF (QR, code MECeF, NIM, compteurs, heure) ; **ticket de caisse** calqué sur le ticket existant de la clinique.
- **États financiers** au format de la liasse DGI ; **fiches de référence et de contre-référence** au format du formulaire papier.
- **Dossier de maternité** en cinq pages au format du dossier papier (option `serre` du formulaire pour que la grille de consultations prénatales tienne sur la page 2).
- Spécimens régénérés dans `presentation/` par `SIGH_SPECIMENS=1 flutter test tool/specimens/generer_specimens_test.dart`.
- **Où :** `apps/poste/lib/impression/` (`piece.dart`, `feuilles.dart`, `pdf.dart`), `apps/poste/lib/modules/m4/mat_dossier_imprime.dart`, `apps/poste/lib/modules/mecef/commun.dart`, `packages/domaine/lib/src/impression/ticket.dart`.
- **Adapter pour CNT.** Les modèles papier (dossier de maternité, fiche de référence, ticket, liasse) sont ceux de Baguidi : demander à CNT ses propres formulaires et reprendre les mêmes blocs (`BlocFormulaire`, `BlocDessin`, `EnteteLiasse`).

## 12. Personnel, comptes, RH, pilotage

- **Comptes et agents créés** à la mise en service, fonctions, services et postes administrables : chapitres 1 et 2 de `modifications-25-26-11-2026.md`, `fonctions-services-administrables-25-11.md`.
- **Statistiques RH** (`pil-stats-rh`, geste `rh_statistiques`) : effectifs, pyramides, mouvements, rotation, postes vacants, masse salariale réservée au droit de rémunération, masquage des petits effectifs (seuil 5 réglable). Détail : `rh-lot5a-statistiques-domaine-24-11.md`, `rh-lot5b-statistiques-ecran-24-11.md`.
- **Import de la grille salariale** par la RH (geste `rh_importer_grille`).
- **Direction sur mobile** : profil de mobile `pilotage` (rôles qui détiennent le geste `consulter_tableau_mobile`), trois écrans en lecture : « Tableau de bord décisionnel », « Pilotage et analyse », « Validations en attente » ; validation par décision signée. Détail : `mobile-direction-23-11.md`, `mobile-direction-suites-23-11.md`.
- **Le code PIN du mobile** et le verrou après trois échecs : levés sur demande (chapitre 15).

## 13. Logos monochromes

`docs/images/logo-monochrome-noir.png` et `-blanc.png` (748 × 768, fond transparent). La version noire sert au papier, la blanche aux fonds sombres. CNT doit fournir son propre logo et en tirer les deux versions ; le chemin de l'asset est dans `LogoClinique` (un seul endroit).

## 14. Réponses aux questions posées le 24/11/2026

| Question | Réponse et état |
|---|---|
| Point 2 : un fileul qui demande son accès | Réalisé : protocole par le relais, écran de la mère, alerte de relance, bouton dans la barre (chapitre 8). |
| Point 5 : prescripteurs et exécutants dans le ruban RH, exception sur `manifeste.json` ? | Aucune exception : le manifeste engendré n'est pas modifié ; le déplacement est une adaptation de `adapterManifesteJson` (chapitre 7). |
| Point 7 et « Demande d'accès » : de quel écran s'agit-il ? | L'écran de la mère « Demandes d'accès » et l'onglet « Demander l'accès » du fileul (chapitre 8). |
| Le menu « Importation de données » doit-il disparaître du ruban ? | Oui : le méga-menu est supprimé, remplacé par un seul lien dans Administration (chapitre 6). |
| Mobile : concerné par ces points ? | Non pour les bandeaux et sigles ; le mobile a reçu le profil « pilotage » de la Direction (chapitre 12). |

## 15. Rapport médical de consultation (28/11/2026)

**Demande.** Pouvoir imprimer un rapport médical qui détaille toutes les informations d'une consultation.

**Fait.** Un bouton « Rapport médical » est ajouté à côté d'« Imprimer le dossier », dans la fenêtre de détail d'un dossier de consultation et sur la ligne du tableau des dossiers. Il imprime « RAPPORT MÉDICAL DE CONSULTATION » : tout ce que le dossier imprimé contient déjà (anamnèse, antécédents, allergies, examen clinique, constantes) **et** le diagnostic retenu, les pathologies retenues, les examens complémentaires avec leurs résultats (« Résultat en attente » quand le laboratoire n'a rien rendu), l'imagerie demandée, le traitement prescrit, les actes prescrits, l'orientation et le prochain rendez-vous. Tout est lu dans ce qui est enregistré ; rien n'est complété à la main.
**Où :** `apps/poste/lib/modules/m2/cs_commun.dart` (`pieceDossier(c, d, rapport: true)`, `imprimerRapportMedicalConsultation`, `_sectionsRapportMedical`) ; boutons dans `cs_dossiers.dart` ; test `cs_rapport_medical_test.dart`.
**Les autres boutons restent** : « Imprimer le dossier » (dossier de consultation seul), « Imprimer » d'une consultation (compte rendu) et « Imprimer le rapport » du séjour hospitalier (`m3-rapport`).
**Mise en page.** Un intertitre ne reste jamais seul en bas de page : `BlocTexte(solidaire: true)` et regroupement dans un `Inseparable` (`apps/poste/lib/impression/pdf.dart`, `_grouperSolidaires`), pour le rapport et le dossier. Le traitement et les actes prescrits sont vérifiés avec des lignes réelles (test `cs_rapport_medical_test`).
**Adapter pour CNT.** Aucune donnée propre à Baguidi : le rapport lit les collections du dossier.

## 16. Inventaire des rubans, méga-menus et menus (comparaison avec CNT)

`docs/architecture/INVENTAIRE-RUBANS.md` (lisible) et `INVENTAIRE-RUBANS.csv` (tri et filtre dans un tableur) listent, pour chacun des 11 rubans, ses méga-menus (rangées) et ses menus (écrans) : identifiant, libellé, état (réalisé ou à porter, ajouté hors maquette) et classe Dart qui réalise l'écran dans le poste, avec son fichier. C'est la grille de comparaison : on y repère les écrans que CNT n'a pas encore et on lit où les reprendre. Il se régénère par `SIGH_INVENTAIRE=1 flutter test tool/inventaire_rubans_test.dart` (poste, dossier `apps/poste`).
**Lecture.** Dans le poste de Baguidi, 391 écrans sur 392 sont réalisés ; le seul « à porter » est l'écran « Ce poste » de la configuration. Pour CNT, la liste de travail est la différence entre cet inventaire et ses propres écrans. 47 écrans réalisés n'ont pas de classe listée : ils sont engendrés par une boucle ou une fabrique (fiches, jeux d'importation, imagerie) ; leur registre est le fichier du module.

## 17. Demande d'accès : pas de durée de validité (29/11/2026)

Le réglage `mere.validiteDemandeAccesHeures` vaut 0 par défaut : une demande d'accès en attente n'expire pas (même règle que le code d'appairage). Une durée de 1 à 720 heures reste réglable. Fichiers : `packages/domaine/lib/src/mere/demande_acces.dart` (`daSansExpirationHeures`, `daValiditeEffectiveHeures`), `packages/sync_dart/lib/src/demande_acces.dart`, `packages/domaine/lib/src/parametres/definitions.dart`, écran `apps/poste/lib/modules/mere/mrd_demandes_acces.dart`. Tests : `demande_acces_test` (domaine), `demande_acces_e2e_test` et `demande_acces_relais_e2e_test` (mère et relais réel).

## 18. Suppression définitive d'une fiche archivée (29/11/2026)

**Règle.** L'onglet « Archivés » de chaque registre propose « Suppression définitive » (icône sur la ligne, action de groupe sur la sélection). Réservée à l'administrateur (`systeme_administrer`), sur des fiches ARCHIVÉES seulement, avec un motif obligatoire, un avertissement d'irréversibilité, une sauvegarde chiffrée écrite et relue avant, et un refus nommé si la fiche est encore utilisée par une autre ou si le poste est rattaché à une mère.
**Mécanisme.** La fiche devient une pierre tombale : `statut: supprime`, chaque donnée à `null`, identité (`id`, `idSync`, `_creeLe`) et marques conservées. Les listes ne la voient pas ; la persistance, l'export portable et le pont de synchronisation la portent aux autres postes (`CollectionMagasin.toutesAvecSupprimees`). Les champs à `null` effacent les données partout : la fusion se fait champ par champ, un champ retiré resterait chez les autres.
**Fichiers à reporter.** `apps/poste/lib/donnees/magasin.dart` (visibilité, `supprimerDefinitivement`), `apps/poste/lib/kit/suppression_definitive.dart` (nouveau : droit, références, fenêtre, sauvegarde), `kit/crud.dart` et les onglets d'archives de `m1/commun_m1.dart`, `m2/ag_rendezvous.dart`, `m2/cs_consultations.dart`, `m3/surv_visites.dart`, `m4/mat_crud.dart`, `m5/sang_crud.dart`, `m6/mvt_mouvements.dart`, `m6/stock_crud.dart`, `m7/pv_crud.dart`, `m14/crud_m14.dart` ; `sync/pont_activite.dart` et `sync/configuration_sync.dart` (lecture de `toutesAvecSupprimees`). Tests : `suppression_definitive_test.dart`, `suppression_definitive_sync_test.dart`.
**Limites.** Pas encore sur les registres à puces de configuration (référentiels du plan, archives de versement). Le mobile n'a pas de traitement propre : une fiche supprimée qui lui avait été transmise s'y afficherait vide. Une fiche supprimée définitivement ne peut pas être restaurée : seule la sauvegarde chiffrée d'avant la suppression la contient.
**À adapter pour CNT.** Aucune donnée propre à Baguidi. L'administrateur est défini par la matrice des droits de CNT.

## 19. Description de poste (29/11/2026)

**Demande.** La fiche de poste suit les descriptions de poste remises, à la création, à l'édition et à l'impression, et chaque poste de l'organigramme a sa fiche en base.
**Fait.**
- **Formulaire** (`apps/poste/lib/modules/m10/rha_fiches_poste.dart`) : quatre parties ; les missions se saisissent par blocs (nombre de missions, puis intitulé, activités, résultats attendus pour chacune, un par ligne) ; relations internes et externes (entités, moyens de contact) ; environnement (lieux, moyens) ; compétences (diplômes, savoir-faire, savoir-être). Le statut du titulaire est le champ `statutTitulaire` (l'ancien rangement dans `statut` est repris à la lecture).
- **Impression** (`modules/m10/fiche_poste_imprimee.dart`) : les quatre tableaux du document, la colonne « Missions » couvre les activités de la mission (`GroupeForm.avant` dans `impression/piece.dart`, `pdf.dart`, `feuilles.dart`), activités numérotées en continu.
- **Une fiche par poste** (`donnees/fiches_poste_poste.dart`, `amorcerFichesPoste`, appelé dans `main.dart`) : créée au démarrage de la mère ou d'un poste autonome et à chaque poste ajouté ; identifiant `FDP-<poste>` (aucun doublon entre postes) ; « à rédiger » ; la mise en production rétablit les fiches archivées avec le jeu.
- **Règles du domaine** : `packages/domaine/lib/src/rh/fiche_poste.dart`. Tests : `fiche_poste_test` (domaine), `fiche_poste_imprimee_test`, `fiche_poste_ecran_test`, `fiches_poste_amorcage_test`, `m10_test` adapté.
**À adapter pour CNT.** Les deux documents remis sont ceux de CNT : leur contenu (missions, relations, compétences) n'est pas repris dans le dépôt, seulement la forme. CNT garde ses propres fiches et peut en saisir le contenu avec le formulaire. Les fiches des postes de Baguidi créées par l'amorçage ne portent que l'intitulé et le niveau.

## 20. Feuille de température (29/11/2026)

**Demande.** « Importer » la feuille de température papier de la clinique.
**Fait.** « Imprimer la feuille » de l'écran `m3-feuille-temperature` imprime le formulaire papier (`modules/m3/hos_temperature_imprimee.dart`) : cartouche d'identité, grille de sept jours (matin, midi, soir), échelles TA, pouls, T, FR et diurèse, lignes libres, nom de l'infirmier ; les relevés du patient s'y reportent (T en points reliés, pouls en croix, TA en barre, FR en carré, diurèse en cercle). Au-delà de sept jours, une feuille de plus. L'ancien tableau est gardé sous « Imprimer le tableau ». Règles pures : `packages/domaine/lib/src/hospitalisation/feuille_temperature.dart` ; tests : `feuille_temperature_test` (domaine), `hos_temperature_feuille_test`, `m3_temperature_test` adapté.
**Limites.** Créneaux matin avant 11 h, midi de 11 h à 16 h 59, soir dès 17 h : à valider ; le service et le médecin traitant restent en pointillés ; la saisie reste le relevé numérique (pas de saisie sur la grille).
**À adapter pour CNT.** Aucune donnée propre à Baguidi : le formulaire reprend l'identité de la clinique par l'en-tête commun.

## 21. Ce qui reste ouvert

- Suppression définitive avec motif dans les archives : décision de la Direction attendue.
- Test de l'installateur sur le poste de la clinique (installation par-dessus l'existant) et essai réel du boîtier e-MECeF au poste de caisse.
- Le rapport médical de consultation n'a pas été relu sur un dossier réel de la clinique (essayé sur le jeu de démonstration et sur des lignes de traitement de test).
- Le son d'alerte est engendré par le poste ; il n'a pas été vérifié à l'oreille.


## 22. Compléments du 30/11/2026

À reporter après le chapitre 21 (le détail et les fichiers sont dans le journal du 30/11/2026).

- **Caisse.** Bouton « Ouvrir / Clôturer la caisse » dans la barre du haut ; clôture par un seul champ « Fond de caisse » ; plusieurs sessions par guichet par défaut (`caisse.plusieursSessionsParGuichet` à vrai) ; refus de rôle et de session retirés à l'ouverture, à la clôture et au rejeu (`packages/domaine/lib/src/caisse/session_caisse.dart`) ; validation et écart gardent leurs gestes réservés. « Délivrer une ordonnance » est validé d'office à « Régler une facture » pour le profil qui a le droit d'écrire sur la dispensation (décision sur la matrice, jamais sur un nom de rôle : le cliquet des rôles en dur l'impose).
- **Écrans.** « État de caisse journalier » redessiné ; trois champs d'encaissement sur une rangée ; ligne de facture sur deux rangées (largeur d'un sixième, `ColChamp.sixieme`) ; bandeau des remboursements retiré ; mention seule « Information restreinte » ; messages « Origine PROPOSÉE… » retirés ; Relevé et Facture mensuelle assureur redessinés ; action « Éditer la facture » sur les Ordonnances.
- **Droits.** Les résultats d'analyses se lisent par l'infirmier, l'aide-soignant et l'accueil. Le médecin et l'anesthésiste n'ont plus aucun écran de Pharmacie & Stocks (le module reste au caissier, au comptable et au gestionnaire de stock) ; le rôle pharmacien reste archivé. Les vecteurs concernés (`barre.json`, `cfb.json`, `ruban.json`, `securite.json`, `resultats.json`, `assistant_droits.json`) suivent ; `assistant_droits.json` se régénère avec `matriceDroits` (voir `assistant_mesure_test.dart`).
- **Manuels.** Toute section « Contactez l'éditeur » est retirée des manuels et de la couverture neutre ; l'écran reste dans le poste.
- **Pièges.** Les tests de dates du domaine demandent `TZ=UTC`. La ligne de base des valeurs en dur porte désormais la feuille de température imprimée (graduations du papier). La suite complète du poste a quatre tests de relais réel et de grand stock qui échouent sous charge et passent seuls.
