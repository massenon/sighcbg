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

## 23/11/2026

### Manuel administrateur refait pour un non-informaticien
- `docs/manuels/src/admin/manuel.html` réécrit : couverture, avis sur les captures (dit une seule fois), sommaire sur pages agrandies avec numéros de page, « Comment lire ce manuel », quatre parties (I Installer, II Configurer, III Le relais web, IV Annexes), chapitres inclus par `<!-- INCLURE ch-….html -->`, figures numérotées « Figure chapitre.n ». Correspondance avec l'ancien manuel et retraits : `docs/modifications/manuel-assemblage.md`.
- Police agrandie (corps 12,5 pt, tableaux 11,5 pt, légendes 11 pt, pied de page 10,5 pt) ; mentions « non vérifié » et bloc « 99 / 100 questions » retirés.
- Nouveau dans le manuel : pare-feu (port 9000) et recherche de l'adresse de la mère, régime de TVA et régime d'imposition en listes, validation d'une fiche d'aide par un autre compte, envois (liaison relais, SMS, courriel de test) avec captures.
- Écran « Réseau local » de la mère : il annonce l'écoute réelle (réseau local par défaut, `SIGH_ECOUTE=local` pour la restreindre) au lieu de l'ancienne alerte (`mrc_sources.dart`). *Testé (mere_c_test).*
- `tools/manuel/controle-manuel.mjs` : phrases interdites, captures introuvables, écrans des inventaires sans figure, tailles de police, numéros de page du sommaire dans le PDF.
- `docs/manuels/generer.mjs` : encadrés à titre (`data-titre`), chemins de menu, annexes `references.json`, parties dans le sommaire, `pdftotext` xpdf reconnu. L'ancien générateur `src/admin/generer.mjs` et les images `src/admin/images/brut` sont supprimés (remplacés).

## En cours

Prix provisoires du jeu et validation en lot (agent encore au travail), manuel administrateur avec captures, essai réel mère et fileul.
