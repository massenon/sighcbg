# Journal des modifications (poste, relais, outils)

Tenu à jour à chaque modification, à la demande de la Direction (21/11/2026). Une entrée = une modification livrée dans le dépôt, avec le fichier principal et la preuve (test). Les agents qui travaillent en parallèle écrivent leur propre fichier dans `docs/modifications/` ; ils sont ensuite repris ici.

Légende : **Testé** = test d'écran ou de domaine qui passe ; « non vérifié à l'écran » = aucun essai dans l'application réelle.

## 20/11/2026

### Outils et tests rendus fiables sous Windows
- `tools/baguidi/controle-identite.mjs` : chemins normalisés en `/` (50 fausses traces d'identité, puis 0). *Testé.*
- `tools/baguidi/inventaire-en-dur.mjs` : racine du dépôt et chemins sous Windows (`C:\C:\…`). *Testé.*
- `packages/domaine/test/*` (3 tests de garde) : indépendants des séparateurs de chemin et des fins de ligne. Les tests du domaine supposent un poste en UTC (`TZ=UTC`).
- `packages/sync_dart/lib/src/commun.dart` : `Base` ferme sa connexion quand l'ouverture est refusée (verrou de fichier sous Windows). *Testé (182/182).*
- `apps/web/tests/js/satisfaction.mjs` : s'exécute sous Windows (`pathToFileURL`). `apps/web/tests/Concerns/AvecPuitsSmtp.php`, `PanneauSmsTest.php` : tests portables, un administrateur créé deux fois. *Testé (PHPUnit 254).*
- `apps/poste/build_windows.bat` : vérifie `sqlite3mc.dll` (et non `sqlite3.dll`). Build Windows et installateur construits.
- `apps/poste/test/aide_polices.dart` : chemin de la police Lucide valide sous Windows.
- `CLAUDE.md` : commandes, architecture, garde-fous.

### Relais web
- Sidebar du panneau : la navigation défile sans barre de défilement (`public/css/panneau.css`). Feuilles de style versionnées (`?v=<date>`) : le navigateur ne garde plus l'ancien CSS.

### Poste
- **Écrans d'accès** (installation, connexion, session verrouillée) : plein écran (`FenetrePoste.definirPleinEcran`), marge de 16 à 8 px, plus de largeur plafonnée. *Testé ; non vérifié à l'écran.*
- **Ruban** : « Financier » devient « Finances » (adaptation dans `DonneesNavigation.adapterManifeste`, le manifeste de la maquette reste intact). *Testé.*
- **Importation de données (IMP)** : plus une rangée de 26 écrans du domaine Système ; un lien « Importation de données IMP » du domaine Administration ouvre la page d'accueil du module. *Testé.*
- **Spécialités (M2)** : la description ne s'affiche plus dans le tableau.
- **Son d'alerte** : un son WAV engendré par le poste, joué directement (ne dépend plus du schéma de sons de Windows). *Testé (fichier valide) ; non vérifié à l'oreille.*
- **Tarifs et prix** : « Valider le prix provisoire » sur les lignes qui n'avaient aucune commande (nomenclature, imagerie, certificats) ; champ « Secteur » obligatoire (liste tirée des données) dans la validation et dans la modification d'un prix ; le moteur autorise la confirmation d'un prix provisoire en l'état (`confirmerProvisoire`), l'import garde `PRIX_INCHANGE`. *Testé.*
- **Taux fiscaux et AIB** : le droit « confirmer un taux fiscal » est donné aussi à l'administrateur par défaut ; un message dit pourquoi la commande est absente. *Testé.*

## 21/11/2026

- **Reprise de la v34** (règlement en plusieurs versements) : les corrections ci-dessus sont reportées dessus.
- **Types de pièces certifiantes** : plus de champ « Acte du catalogue » dans la modale ; « Tarifer » / « Modifier le prix » ouvre la modale de prix de « Tarifs et prix » (prestation CERTIFICAT créée et rattachée) ; collision de sigles CALCULÉE (modifier un sigle la lève), texte fixe sur CMA et CMD supprimé. *Testé.*
- **Archivage du jeu** : les fiches archivées par la mise en production n'apparaissent plus dans les sections « archivés » des écrans (`CollectionMagasin.archivees`) ; la Corbeille les garde (`archiveesAvecJeu`). *Testé.*
- **Textes supprimés** : bandeaux de « Rendez-vous et visites » et de « File d'attente par cabinet » ; une règle vide n'affiche plus de cadre.
- **Fiches d'aide de l'assistant** : l'administrateur détient le droit de valider (jamais l'auteur de la fiche : règle des quatre yeux). *Testé.*
- Vérification de la spécification « règlement en plusieurs versements » contre la v34 : 30 tests passent ; le banc VERS1, l'écran d'encaissement et le reçu ne sont pas rejoués.

## 21/11/2026 (suite) : travaux des agents, fusionnés

Détail de chaque sujet dans `docs/modifications/`.

- **Mot de passe visible** (`oeil-mot-de-passe.md`) : œil afficher / masquer sur tous les champs mot de passe du poste (kit réutilisable `BasculeMotDePasse`) et du panneau du relais (`oeil-mdp.js`). *Testé (composant, connexion, session verrouillée, réinitialisation, réglages) ; non vérifié à l'écran ni dans un navigateur.*
- **Références « CDCT »** (`inventaire-cdct.md`) : retirées de tous les textes affichés (connexion, réinitialisation, 2FA, verrouillage, 403, espace patient, sessions, taux fiscaux, aides, imports, jeu) ; test garde-fou `cdct_non_affiche_test.dart`. Le code interne `'CDCT'` du plan comptable (provenance stockée, affichée « Complément ») est conservé.
- **Échéances fiscales** (`echeances-installation.md`) : date d'installation enregistrée une fois (collection `installationClinique`), plus d'échéance antérieure à l'installation, notifications calculées (retard, paiement proche, déclaration à préparer), 5e onglet « Échéance de l'AIB » dans Validations de l'AIB qui régénère liste, calendrier et notifications. Limites : voir le fichier.
- **Types de versement et opérateurs GSM** (`types-versement-operateurs-gsm.md`) : confirmation des types (statut « à confirmer » levé par un geste motivé), écran Opérateurs GSM dans le ruban Système et Configuration clinique, un seul type Mobile Money, anciens types mtn et moov archivés.
- **Tarif de consultation** (`tarif-consultation.md`) : écran « Tarifs de consultation », type de consultation listant les spécialités, tarif en sélection (jamais saisi), refus nommé sans prix.
- **Catalogue tarifaire** : renommé (sans « deux prix ») et refait en quatre composantes (actes médicaux et techniques ; séjours et forfaits ; examens médico-techniques ; pharmacie et consommables), lecture seule, « Modifier le prix » par la modale de « Tarifs et prix ». Parité mise à jour. *Rapport de l'agent interrompu : pas de fichier de détail.*
- **Lien Importation de données IMP** : corrigé à la fusion. Le lien pointait vers `hub-imp`, dont le droit est faux pour tous les rôles : il n'apparaissait jamais. Il ouvre maintenant `imp-accueil` avec le libellé « Importation de données IMP » ; la rangée de Système reste au manifeste (page d'accueil, plan du site) mais n'est plus dessinée au ruban (`RangeeRuban.auRuban`, `libellesRuban`).
- **Écarts de parité voulus** : « Financier » devient « Finances » ; le libellé « importation du catalogue des actes » (méga-menu supprimé) ; écrans ajoutés (opérateurs GSM, tarifs de consultation) hors de la parité maquette ; l'administrateur détient « confirmer un taux fiscal » et « valider une fiche d'aide ».

- **Vidage du jeu de démonstration** (`vidage-jeu-demonstration.md`) : les 12 prestataires externes fictifs sont archivés (archivage) ou effacés (suppression physique) via la donnée `cfbFichesDuJeuConservees` ; 11 collections d'activité créées à l'usage entrent dans l'archivage et le vidage (`cfbActiviteHorsJeu`) ; « Régénérer le jeu » REMET les données de test (le dit désormais) ; la suppression physique du poste exige le nom de la clinique, un second profil et le motif, après une sauvegarde ; celle de la mère garde la configuration, efface archives, journal technique et scans. *Testé ; non vérifié à l'écran ni sur une mère réelle.*

## 21/11/2026 (suite 2) : travaux fusionnés

Détail de chaque sujet dans `docs/modifications/`.

- **Prix provisoires** (`prix-provisoires-et-validation-en-lot.md`, décision `docs/prd/DECISIONS-2026-11-21-VALIDATION-EN-LOT.md`) : le jeu livré n'a plus aucun prix ; « Valider les prix provisoires » (validation en lot, motif, une version et une ligne de journal par prix, refus nommé par ligne).
- **Textes « draft »** (`inventaire-draft.md`) : « (draf1 §23) » retiré ; cliquet `draft_non_affiche_test.dart`. Libellé « Validation de la paie » au ruban RH (adaptation `adapterManifesteJson`).
- **Modèles de rapports** (`rap-telechargement-modeles.md`) : chaque modèle se télécharge en PDF (papier à en-tête, emplacement choisi) ; l'enregistrement en PDF de l'aperçu n'avale plus ses erreurs.
- **Validation de l'AIB** (`aib-validation-statuts.md`) : cadre « Où en est la validation », « Arrêter ce taux », « Valider cette version » dans les onglets base, IFU, comptes ; messages d'absence de droit. La cause chez la Direction : ancienne version installée sans le droit donné à l'administrateur.
- **Vidage du jeu de démonstration** (`vidage-jeu-demonstration.md`, `vidage-jeu-suites.md`) : prestataires, produits, fournisseurs, souscripteurs, ambulances fictifs archivés / effacés ; 11 collections d'activité hors jeu ajoutées au vidage ; suppression physique depuis la MÈRE seulement (refus nommé sur un fileul), sauvegarde CHIFFRÉE `.sghx` relue avant d'agir, le fileul purge à l'annonce de la mère ; « Régénérer » remet le jeu livré (message clarifié). Banc de synchronisation : `IMPORT-IMP1` (dart introuvable sous Windows) et `SYNC-R5` (délais sous charge) corrigés : 715/715.
- **Services, spécialités, recherche** (`services-specialites-recherche.md`) : une seule source de services (`ServicesClinique`, 15 écrans), sans doublon ; une spécialité créée devient un service et prépare sa prestation de consultation « à valider » ; recherche globale : « fournisseurs » et « prescripteurs » retrouvés ; champs de recherche ajoutés à 4 listes ; cadre bleu à clé retiré de 4 écrans de mot de passe.
- **Tri de la suite complète** (`triage-suite-complete.md`) : verrous de fichiers Windows, chemins et CRLF, droits de « Tarifs de consultation » trop larges (corrigé), dérivation des droits, écarts voulus déclarés. Restent 9 échecs d'impression propres à Windows, identiques sur la v34 d'origine.
- **Régime de TVA et régime d'imposition** : « Régime de TVA » = liste « Assujetti à la TVA » / « Exonéré de TVA » (exonéré par défaut) ; nouveau champ « Régime d'imposition » (réel normal, réel simplifié, synthétique : liste à confirmer avec la DGI et l'expert-comptable). Bandeaux de « Activité des modules » et « Paramètres fiscaux » supprimés. Libellé « Les certificats et attestations que la clinique délivre » (sans nombre). Type de pièce sans prix : « à valider » (plus « 0 FCFA »).
- **Écoute réseau de la mère** : le service de la mère n'écoutait que `127.0.0.1` ; réglage `ecouteReseau` (ouvert au réseau local par défaut dans le poste, `SIGH_ECOUTE=local` pour le restreindre) ; test `mere_ecoute_reseau_test.dart`. Le port 9000 doit être autorisé dans le pare-feu Windows de la mère.
- **Décisions du 21/11/2026** : `docs/prd/DECISIONS-2026-11-21.md` (toutes les décisions validées ; question 65 de l'assistant : lecture des lits pour l'aide-soignante, ambulancier refusé).
- **Tests** : PHPUnit 254, rbac 22, relais web 37, `sync_dart` 185, domaine 5 204+, banc de synchronisation 715/715 ; poste : suite complète à relancer sur l'ensemble final. `phpunit.xml` fixe `APP_URL`.

## 23/11/2026 : manuel administrateur

- Trois chapitres générés par les tests d'écran et par un vrai relais de démonstration : Poste mère et installation (119 captures, 124 figures), Configuration clinique (179 captures, 75 écrans du domaine Système), Relais web (50 captures réelles, script `tools/manuel/capturer-relais.mjs`). Tests de couverture : un écran sans capture fait échouer le test.
- Assemblage final en cours : sommaire sur une page agrandie avec numéros de page, police agrandie, mentions « non vérifié » et bloc « 99 / 100 » retirés, contrôle automatique `tools/manuel/controle-manuel.mjs`, captures à refaire (régimes fiscaux, modules, types de pièces) et à ajouter (validation d'une fiche d'aide, envois SMS, courriel, relais).

- **Verrou de session : déconnexion complète** (décision du 23/11/2026) : après 10 mots de passe erronés sur l'écran « Session verrouillée », l'utilisateur est déconnecté complètement et revient à la connexion (journal « Déconnexion après échecs au verrou »). Seuil = paramètre daté `securite.echecsDeverrouillageAvantDeconnexion` (10 d'attente, bornes 1 à 100), réglable et synchronisé du poste vers le relais (un seul réglage). Test `acces_test.dart`.

## 23/11/2026 : caisse, versements, rapprochement Mobile Money

- Plafond des versements (`VERSEMENT_SUPERIEUR_AU_DU`, montants entiers, référence toujours exigée pour le Mobile Money), **état de caisse par modalité** (`m8-etat-caisse-modalite`), **rapprochement Mobile Money par référence** (`m8-rapprochement-mm`, geste réservé `rapprocher_mobile_money`, collection `rapprochementsVersement` famille B jamais vers un téléphone). Détail, fichiers et limites : `docs/modifications/caisse-versements-rapprochement.md`. *Testé* (`etat_caisse_rapprochement_test.dart`, `m8_etat_rapprochement_test.dart`) ; non vérifié dans l'application réelle ni au banc de synchronisation.

- **Fenêtre blanche au démarrage de l'installateur (23/11/2026)** : sur la version publiée, la surface de dessin restait blanche tant que la fenêtre n'était pas redimensionnée (le mode de développement n'avait pas le défaut). Correctifs dans le lanceur Windows (`windows/runner`) : la fenêtre naît à la taille de la zone de travail de l'écran (plus de saut de taille) et un redimensionnement d'un pixel, invisible, redessine la surface ; le plein écran logiciel du démarrage est remplacé par cette taille (F11 et la barre supérieure basculent toujours). Vérifié par capture sur le poste de développement.
- **Écrans d'accès (installation, connexion, verrou, réinitialisation, mot de passe oublié)** : bloc de saisie centré haut/bas et gauche/droite, marge extérieure de 32 px (8 px jugés trop faibles), marge intérieure de 64 px ; note de simulation retirée du formulaire « mot de passe oublié » ; `NoteSigh` sans texte ne s'affiche plus.
- **Caisse** : état de caisse par modalité, rapprochement Mobile Money (`m8-etat-caisse-modalite`, `m8-rapprochement-mm`), geste `rapprocher_mobile_money`, refus `VERSEMENT_SUPERIEUR_AU_DU` ; définitions « hors jour », rapprochement non annulable et état limité aux versements enregistrés VALIDÉES par la Direction le 23/11/2026.

- **Retraits demandés le 23/11/2026** : bannière « À confirmer par la Direction » de l'écran « État de caisse par modalité » ; note « Ce poste en remplace un autre… code de reprise » de l'écran « Rejoindre une clinique » ; cadres bleus à icône seule (lien, personne+, cadenas, clé) en tête des écrans d'accès (installation, rejoindre, connexion, verrou, réinitialisation, mot de passe oublié). Tests mis à jour (`installation_ecrans_test.dart`).
- **Manuels** : mission d'actualisation confiée à l'agent d'assemblage (recaptures des écrans d'accès et de l'état de caisse, textes, sommaire, PDF) ; rapport dans `docs/modifications/manuel-assemblage.md`.
- **Essai sur ce poste (23/11/2026, piloté devant la Direction)** : installateur reconstruit et installé ; première installation → compte administrateur (`essai.admin`, poste d'essai) → code de secours → tableau de bord → assistant « Configurations à faire avant l'utilisation » → « Activer la mère » (relais injoignable : refus nommé et « Reporter l'activation » : conforme) → « Paramètres fiscaux » : régime de TVA et régime d'imposition en listes, enregistrés puis identité légale validée (journal RG-12). Écarts trouvés et corrigés : le régime de TVA n'était pas proposé « Exonéré » par défaut (corrigé) ; le message d'injoignabilité du relais affichait l'exception technique (remplacé par une phrase lisible). Reste à faire : second administrateur, comptes des agents, tarifs, validations AIB/comptes, activation réelle de la mère avec un relais, appairage du fileul (second ordinateur).

## 23/11/2026 : formulaires patient, GED, visites du travail, éléments médicaux, certificats

- **GED** : type « Autres » toujours en dernier et « Titre du document » (obligatoire pour « Autres », refus `TITRE_DOCUMENT_REQUIS`) dans « Ajouter un document au dossier » ; le titre remplace le nom du fichier dans la liste et se cherche. **Visites de médecine du travail** : « Autre entreprise… » (fiche entreprise cliente créée) et « Autre… » (nature, enrichit le référentiel, sans acte tarifé : dit, jamais inventé). **Ouverture du dossier** : allergies et antécédents en saisie libre (enrichissent le référentiel), quartier en texte libre avec suggestions, phrase de blocage retirée de l'aide. **Éléments médicaux** (`m1-elements-medicaux`, collection `elementsReference`, famille A) : référentiels d'allergies et d'antécédents, créer, modifier, archiver, restaurer, doublon refusé et nommé. **Certificats** : « Certificats médicaux » (8 gabarits en code, `certificats`, sans caisse) et « Certificats & attestations » (`typesPiece`, `pieces`, grille, caisse) étaient deux sources ; le premier devient une vue du registre unique, l'ancien registre reste lisible. Détail, incohérences trouvées, décisions à prendre et limites : `docs/modifications/formulaires-patient-ged-visites-23-11.md`. *Testé* (domaine, widgets, parité, cliquets) ; non vérifié : suite complète, banc de synchronisation pour `elementsReference`, application réelle.
## 23/11/2026 : textes nettoyés

- **Textes retirés à la demande de la Direction** : bandeau « Une SEULE fabrique numérote… » (Numérotation des pièces), bandeau « se paie par anticipation » et notes « Précisions du comptable » (échéances et obligations fiscales), locution « confirmé par la Direction le JJ/MM/AAAA » (domaine, données semées, vecteurs), sigles « RG-01 » à « RG-14 » de tous les textes visibles (reformulés en français courant ; colonne « N° » dans les règles de gestion). Hors périmètre : écrans d'importation. Détail : `docs/modifications/textes-nettoyes-23-11.md`. *Testé : nouveau garde-fou `apps/poste/test/rg_non_affiche_test.dart`, domaine 5225 tests, cliquets.*

## 23/11/2026 (soir) : demandes de la Direction de cette séance et leur traitement

| Demande | Traitement |
|---|---|
| Retirer bannière « À confirmer » de l'état de caisse, note « code de reprise », cadres bleus à icône des écrans d'accès | Fait (tests mis à jour). |
| Écrans d'accès centrés, marges plus larges | Fait : marge extérieure 32 px, intérieure 64 px. |
| Fenêtre blanche / « s'ouvre, se réduit, s'agrandit » à l'installation | Cause : surface de dessin blanche tant que la fenêtre n'est pas redimensionnée (version publiée). Correctif dans le lanceur Windows (fenêtre créée à la taille de la zone de travail + redimensionnement d'un pixel). |
| Barre des tâches cachée | Le démarrage demandait le plein écran : retiré (chantier `tr-cad`) ; F11 bascule à la demande. |
| Relais local pour activer la mère | Relais local lancé (`http://127.0.0.1:8000`), refus nommé si l'adresse saisie est celle de la mère (`relais_adresse_de_la_mere`). |
| Supprimer cadres « Ce que la validation écrit », « Ce que l'ouverture engage » ; puis « Ce que le cycle finance / le dossier engage / le cahier engage / fait la reprise / Ce qui fait foi » | Les deux premiers retirés ; les cinq autres confiés à `tr-cad` (décision OUI). |
| Supprimer la phrase « confirmé par la Direction le 25/08/2026 », les bandeaux de numérotation et d'impôt sur les sociétés, tous les « RG-xx » affichés | Fait (garde-fou `rg_non_affiche_test`) ; écrans d'importation et deux littéraux repris. |
| Document numérisé : « Autres » en bas de liste + champ « Titre du document » | Fait. |
| Visite de médecine du travail : entreprise et nature de visite hors liste | Fait ; la nature ajoutée reçoit un acte et un tarif « à valider » (décision OUI, `tr-cad`). |
| Ouvrir un dossier patient : allergies et quartier non bloquants ; CRUD des antécédents et allergies | Fait (écran « Éléments médicaux »). |
| Types de certificats « repos », « initial », « guérison » ; terme de grossesse branché | Décision OUI, confiée à `tr-cad`. |
| Incohérence « Certificats médicaux » / « Certificats & attestations » | Une seule source (registre unique), l'ancien registre reste lisible. |
| Nouveau ruban « Hospitalisation » (Spécialités, Médecine du travail, Hospitalisation, Maternité-naissances-décès ; Laboratoire reste dans Soins), droits d'affichage | Fait, droits prouvés par rôle ; pas de ligne propre au ruban dans « Rôles & permissions » (décision de la Direction). |
| Le vidage du jeu efface les spécialités et le méga-menu | Corrigé : spécialités, chambres et lits sont de la configuration conservée. |
| Cartes : deux lignes de description, hauteurs égales, KPI uniformes, écran d'importation en cartes, retrait du suffixe « IMP » | Fait (test visuel du KPI à corriger : en cours). |
| Plus de validation manuelle des jeux d'importation ; champ « Texte cité » supprimé ; bandeaux de la configuration fiscale MECeF supprimés | Fait. |
| Régime de TVA exonéré par défaut ; libellés et régimes d'imposition validés | Fait et noté dans `docs/prd/DECISIONS-2026-11-21.md`. |
| Modale d'ajout des spécialités sans les champs « prestation par une personne externe » | Vérification et ajout confiés à `tr-cad`. |
| Exporter le jeu en xlsx, puis builds Windows sans jeu et onglet « Jeu de données » désactivé | Chantier `tr-jeu` en cours (export dans `C:\Projects\sighcbg-exports-jeu\`, hors dépôt). |
| Le Directeur voit-il les statistiques sur l'APK ? | Non : l'application mobile ne contient que des écrans de soins ; tableau de bord Direction mobile = nouvelle fonctionnalité à décider. |
| Réinstaller et reprendre la configuration pilote (poste + relais) | À faire après la fusion finale (poste d'essai : utilisateur `essai.admin`, mot de passe d'essai jetable). |

## Captures fournies par la Direction (archivées)

Les captures d'écran envoyées avec les demandes du 21 et du 23/11/2026 sont conservées dans `docs/modifications/captures-direction-2026-11-23/` (42 images, plus 16 dans `suppressions/`, les messages à supprimer). Chaque demande du tableau ci-dessus s'appuie sur elles ; le détail des messages supprimés (image → texte → fichier) est dans `docs/modifications/messages-supprimes-23-11.md`.

## Nouvelles demandes du 23/11/2026 (en cours)

- **Recherche globale → fiche** : tout résultat (patient, personnel, fournisseur, compagnie d'assurance, facture, médicament, acte, certificat/attestation, résultat de laboratoire) ouvre la fiche représentative avec ses historiques ; fiches à créer si absentes.
- **Son + modale de notification**, même écran verrouillé ; la modale s'affiche d'elle-même au déverrouillage.
- **Messages à supprimer** : « La prestation est créée sans prix en vigueur… » et « Deux états, visibles : Enregistrer dépose une proposition… ».
- **Décisions BG 1 à 16, AU 1, AU 3, fournisseur SMS** : consignées dans `docs/prd/DECISIONS-2026-11-21.md`.

- **Décisions BE (factures à un tiers) et BF (équipe du Surveillant)** consignées dans `docs/prd/DECISIONS-2026-11-21.md`. Points à lever avant de coder : BE 6 contre D4 (écriture d'AIB), valeur par défaut du réglage BE 2, masquage des champs de paie au niveau du domaine (BF 1).

- **Décisions AY, AW et suite de BF** (flux du projet d'origine) consignées dans `docs/prd/DECISIONS-2026-11-21.md` ; les fonctions (plan annuel, planning personnalisé, équipe du Surveillant, factures à un tiers) ne sont pas encore portées dans ce dépôt.

- **Portage décidé (OUI) des fonctions du projet d'origine** : factures à un tiers, planning personnalisé, équipe du Surveillant, plan annuel, puis réglages AX/AV/AG/AF/AO/AN/AP/AM ; décisions consignées dans `docs/prd/DECISIONS-2026-11-21.md`. « Corriger les limites » de la recherche vers les fiches : demandé (allergies liées, documents du fournisseur, fiches prescripteur/analyse/compte, journal d'audit sur patient et agent, annulation d'un certificat depuis sa fiche).

## En attente

- **Questions de la Direction** : aucune ouverte (décisions du 21/11/2026 validées). Libellés « Assujetti / Exonéré » et liste des régimes d'imposition : à faire confirmer par l'expert-comptable.
- **Validations en attente (à faire aux écrans, avec auteur, date et motif)** : barème de l'AIB (1 % et 3 % non arrêtés ; 5 % arrêté au 07/09/2026), comptes de l'AIB (4492, 4478, 891, 401000 « à confirmer par l'expert-comptable »), taux fiscaux (CNSS, VPS, barème de l'ITS, TVA), type de versement 521000 (Banque) et opérateurs MTN / Moov / Celtiis (valeurs d'attente), tarifs : tous à poser puisque le jeu n'a plus de prix.
- **Reste à faire** : suite complète du poste sur l'ensemble final, reconstruction de l'installateur, essai réel mère et fileul sur deux ordinateurs, manuel final.

### Détail de l'assemblage du manuel (rapport de l'agent)

- `docs/manuels/src/admin/manuel.html` réécrit : couverture, avis sur les captures (dit une seule fois), sommaire sur pages agrandies avec numéros de page, « Comment lire ce manuel », quatre parties (I Installer, II Configurer, III Le relais web, IV Annexes), chapitres inclus par `<!-- INCLURE ch-….html -->`, figures numérotées « Figure chapitre.n ». Correspondance avec l'ancien manuel et retraits : `docs/modifications/manuel-assemblage.md`.
- Police agrandie (corps 12,5 pt, tableaux 11,5 pt, légendes 11 pt, pied de page 10,5 pt) ; mentions « non vérifié » et bloc « 99 / 100 questions » retirés.
- Nouveau dans le manuel : pare-feu (port 9000) et recherche de l'adresse de la mère, régime de TVA et régime d'imposition en listes, validation d'une fiche d'aide par un autre compte, envois (liaison relais, SMS, courriel de test) avec captures.
- Écran « Réseau local » de la mère : il annonce l'écoute réelle (réseau local par défaut, `SIGH_ECOUTE=local` pour la restreindre) au lieu de l'ancienne alerte (`mrc_sources.dart`). *Testé (mere_c_test).*
- `tools/manuel/controle-manuel.mjs` : phrases interdites, captures introuvables, écrans des inventaires sans figure, tailles de police, numéros de page du sommaire dans le PDF.
- `docs/manuels/generer.mjs` : encadrés à titre (`data-titre`), chemins de menu, annexes `references.json`, parties dans le sommaire, `pdftotext` xpdf reconnu. L'ancien générateur `src/admin/generer.mjs` et les images `src/admin/images/brut` sont supprimés (remplacés).

- 23/11/2026 : cartes uniformes (composants `CarteAccesSigh` et `RangeesEgalesSigh` : 2 lignes au plus, même hauteur par rangée, compteurs sur une ligne), accueil de l'importation en cartes de hub sans Source/Écrit dans/Ouvrir, validation de jeu déplacée dans l'écran du jeu, suffixe « IMP » retiré du lien. Voir `docs/modifications/cartes-uniformes-import-23-11.md`. *Testé (cartes_uniformes_test, imp_ecrans_test, parite_ecrans_test).*
- 23/11/2026 (tr-rub) : nouveau ruban « Hospitalisation » (Hospitalisation, Maternité, Laboratoire quittent « Soins » ; nom en un seul réglage `DonneesNavigation.nomRubanServicesCliniquesParDefaut`), droits d'affichage prouvés rôle par rôle, et le vidage du jeu de démonstration ne vide plus les spécialités, chambres et lits (`cfbConfigurationOrganisation`). Détail : `docs/modifications/nouveau-ruban-rbac-vidage-23-11.md`. *Testé (ruban_services_cliniques_test, vidage_configuration_test).*
- 23/11/2026 : retraits de validations et activation de la mère. Plus de validation manuelle d'un jeu d'importation (analyses « Supporté », famille `jeux_import` retirée) ; champ « Texte cité » obligatoire retiré de la confirmation fiscale (le motif suffit, `TEXTE_REQUIS` supprimé) ; bandeaux AIB et régime exonéré retirés de la configuration MECeF ; activation de la mère : aide du champ relais, refus nommé `relais_adresse_de_la_mere` avant toute requête, messages sans texte d'exception. Voir `docs/modifications/validations-retraits-23-11.md`.
- 23/11/2026 (tr-jeu) : sauvegarde du jeu de démonstration en Excel (`tools/baguidi/exporter-jeu-xlsx.mjs`, un classeur par collection, 170 collections, 7 765 fiches, hors dépôt) puis livraison Windows SANS jeu : réglage de compilation `SIGH_JEU` (`aucun` par défaut en release et dans `build_windows.bat`), assets du jeu vidés physiquement du build (étape [6b/9], `tool/preparer_jeu_livraison.dart`), onglet « Jeux de test » et commandes qui y mènent absents. Détail : `docs/modifications/livraison-sans-jeu-23-11.md`. *Testé (livraison_sans_jeu_test.dart) ; `build_windows.bat` non lancé.*
- 23/11/2026 (tr-ecr) : panneau bleu des écrans d'accès centré (vertical et horizontal, marges homogènes) ; écran « Ce poste » en deux blocs côte à côte (formulaire d'activation | état de santé de la synchronisation et de l'activation de la mère), empilés sous 900 px. Voir `docs/modifications/ecrans-acces-reglages-poste-23-11.md`.
- 23/11/2026 (tr-cad) : cadres de notes pédagogiques retirés (5 cartes), sigles RG des écrans d'importation reformulés (liste `_importationsReservees` vidée), types « Certificat de repos / initial / de guérison » au registre unique (à valider, prix à valider, trames) avec le terme maximal de grossesse branché, acte et prix « à valider » créés pour toute nature de visite de médecine du travail ajoutée, « Prestation réalisée par » (personne de la clinique ou prestataire externe, modèle de M10) dans les modales d'ajout des spécialités, plein écran retiré de l'état de départ (barre des tâches visible). Voir `docs/modifications/cadres-certificats-natures-specialites-23-11.md`. *Testé (domaine complet ; specialites_test, pieces_certificats_trames_test, rg_non_affiche_test, parite_ecrans_test, cfg_parite_test, demarrage_poste_test ; cliquets identité et valeurs en dur conformes).*

- 23/11/2026 (tr-mob) : téléphone de la Direction. Nouveau profil de mobile `pilotage` (rôles qui détiennent le geste réservé `consulter_tableau_mobile` : Direction, DAF) avec trois écrans en lecture, « Tableau de bord décisionnel », « Pilotage & analyse » et « Validations en attente », droits dérivés de la matrice. La mère diffuse l'instantané d'agrégats non nominatifs d'ADR-0007 et les éléments à valider par le canal chiffré des téléphones (message `tableau_direction`, schéma fermé, revérifié par le téléphone, date de fraîcheur affichée). Validation depuis le téléphone NON ouverte : liste en lecture, renvoi nommé « à valider au poste ». Relais inchangé. Étude, limites et décisions : `docs/modifications/mobile-direction-23-11.md`.
- 23/11/2026 (tr-sup) : 22 messages affichés supprimés (aides de champ Sigle et date de l'IFU, bandeaux secteurs/organisation/catalogue tarifaire, bandeaux d'accueil, liasse et états M12, seuil, AIB, échéances, clôture, ouverture, badges, évaluations NS 131) ; les règles restent, seul le texte part. Garde-fou `messages_supprimes_test`. Voir `docs/modifications/messages-supprimes-23-11.md`.
- 23/11/2026 (tr-col) : règle « sigle unique » du domaine (`sigleUnique`, `sigleResoudre`) : doublon refusé (`SIGLE_DOUBLON`), collision signalée avec sigle suivant libre `CMA-1`, `CMA-2`… (archivés compris), branchée sur types de pièces, natures de facture, secteurs, centres, compagnies et fournisseurs ; bouton « Résoudre les collisions » des types de pièces (types utilisés conservés). Son de test : cause trouvée (lancement détaché qui rendait « émis » sans lire le code retour), lecture attendue avec délai et code retour, refus nommé `SON_NON_JOUE`. Voir `docs/modifications/sigles-collisions-son-23-11.md`.
- 23/11/2026 (tr-ntf) : modale de notification accompagnant le son (une seule modale à liste, Voir / Acquitter / Plus tard ; texte neutre « N nouvelles notifications » sous l'écran verrouillé, RG-13 ; ouverture automatique au déverrouillage s'il y a des non lues ; respecte rôle, « notifications visuelles » et case application de l'événement). Deux messages du catalogue tarifaire retirés (garde-fou `messages_supprimes_test`). Décision AU 3 : envois SMS automatiques (rappel de la veille, vœux) à tout moment, sans restriction d'heure ; `sms.heureExecution` sans effet ; envois désactivés par défaut ; Twilio déjà fournisseur nommé. Voir `docs/modifications/notifications-modale-rappels-23-11.md`.
- 23/11/2026 (tr-rch) : la recherche globale ouvre la FICHE de l'élément par identifiant, pour neuf types (patient, personnel, fournisseur, compagnie, facture patient et fournisseur, médicament, acte, certificat/attestation, résultat de laboratoire) : domaine `RechercheFiches` (rang, filtre « Patients : … », filtre par droit de l'écran de la fiche), passerelle `CiblesFiches`, pastille de type, Entrée ouvre le premier résultat ; huit écrans de fiche ajoutés (`m8-facture-fiche`, `m7-facture-fournisseur-fiche`, `m7-fournisseur-fiche`, `m9-compagnie-fiche`, `m6-produit-fiche`, `cfg-acte-fiche`, `m1-piece-fiche`, `m5-resultat-fiche`) à droits dérivés de l'écran de liste, patient et agent réutilisés. Étude et reste à faire : `docs/modifications/recherche-fiches-23-11.md`.
- 23/11/2026 (tr-rch, suite) : limites des fiches corrigées : lien produit - allergie (`allergenes`, refus nommé `ALLERGIE_PATIENT` à la délivrance), onglet Documents de la fiche fournisseur (GED : liste, ouverture, rattachement), fiches Prescripteur, Analyse du catalogue et Compte comptable branchées à la recherche (douze types), journal d'audit sous les fiches patient et agent, annulation motivée d'une pièce depuis sa fiche. Détail : `docs/modifications/recherche-fiches-23-11.md`.
