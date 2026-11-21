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

## En cours (agents, 21/11/2026)

Voir `docs/modifications/` : mot de passe visible (œil), suppression des références « CDCT » des écrans, échéances fiscales, types de versement et opérateurs, tarif de consultation, catalogue tarifaire, prix provisoires du jeu.
