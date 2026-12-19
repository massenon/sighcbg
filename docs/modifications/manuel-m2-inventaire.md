# Manuel administrateur M2 : inventaire des écrans du domaine « Système »

Source : `apps/poste/assets/donnees/manifeste.json`, adapté par `DonneesNavigation.adapterManifeste` / `adapterManifesteJson` (`apps/poste/lib/core/donnees_navigation.dart`) : « Opérateurs GSM (Mobile Money) » et « Tarifs de consultation » sont ajoutés à la rangée « Configuration Clinique ». Vu depuis le rôle `admin` (la DAF voit les mêmes rangées ; la Direction aussi, avec moins de gestes).

Le domaine « Système » du ruban compte **deux rangées dessinées** : « Sécurité & Utilisateurs » (M14, 8 écrans) et « Configuration Clinique » (CFG, **26 écrans** : les 24 du manifeste, plus les deux ajoutés). La rangée « Importation de données » (IMP, 26 écrans) reste au manifeste mais n'est plus dessinée au ruban : un lien « Importation de données IMP » du domaine Administration ouvre `imp-accueil`. Le domaine contient en outre les écrans « autonomes » d'accès et d'aide (connexion, erreurs, plan du site, à propos, contact, assistant) et la page de cartes « Paramètres système » (`parametres-hub`).

**Le méga-menu « Configuration Clinique »** est le panneau du ruban ouvert par l'onglet « Système » : une ligne « Sécurité & Utilisateurs » (8 écrans) puis une ligne « Configuration Clinique » (26 pastilles), dans cet ordre exact. Capture : `cfg-01-ruban-systeme`.

Colonne « Captures du chapitre » : les fichiers `docs/manuels/src/admin/captures/cfg-NN-sujet.png` (et `.json` des repères) produits par `apps/poste/test/capture_manuel_config_test.dart`. Le test de couverture (dernier test de ce fichier) relit ce tableau et échoue si un identifiant n'a aucune capture. « Manuel actuel » : section de `docs/manuels/src/admin/manuel.html` qui en parle déjà ; « Captures existantes » : `docs/manuels/src/admin/images/brut/admin-NN-*.png`. Les captures du manuel utilisateur (`docs/manuels/src/utilisateur/captures`) couvrent le catalogue de tous les écrans (annexe) et quelques écrans clés (01 connexion, 02 verrou, 09 assistant, 202 contact de l'éditeur).


### Rangée « Configuration Clinique » (CFG), 26 écrans + page d'accueil du module

| Identifiant | Libellé | Manuel actuel | Captures existantes (admin) | Captures du chapitre (cfg-NN) |
|---|---|---|---|---|
| `hub-cfg` | Configuration Clinique | non | aucune | 01-ruban-systeme, 02-hub-configuration |
| `cfg-organisation` | Organisation & organigramme | non | aucune | 30-organisation-secteurs, 31-organisation-nouveau-vide, 32-organisation-nouveau-refus, 33-organisation-nouveau-rempli, 34-organisation-nouveau-cree, 35-organisation-archiver, 36-organisation-organigramme, 37-organisation-roles |
| `cfg-branding` | Identité & papier à en-tête | 8.1 | admin-42 | 39-identite-formulaire, 40-identite-ressources, 41-identite-apercu |
| `cfg-tarifs` | Tarifs et prix | non | aucune | 06-tarifs-sans-prix, 07-tarifs-onglet-sans-prix, 08-tarifs-tarifer-vide, 09-tarifs-tarifer-refus, 10-tarifs-tarifer-rempli, 11-tarifs-proposition-en-attente, 12-tarifs-oui-confirmation, 13-tarifs-provisoires, 14-tarifs-provisoire-modale, 15-tarifs-provisoire-rempli, 16-tarifs-provisoire-valide, 17-tarifs-lot-modale, 18-tarifs-lot-coche, 19-tarifs-lot-refus, 20-tarifs-lot-secteur, 21-tarifs-lot-recapitulatif, 22-tarifs-apres-lot, 23-tarifs-historique, 24-tarifs-analyses, 25-tarifs-imagerie, 26-tarifs-certificats-a-confirmer, 27-tarifs-produits, 28-tarifs-nouvelle-prestation, 29-tarifs-detail |
| `cfg-catalogue` | Catalogue tarifaire | non | aucune | 43-catalogue-actes, 44-catalogue-sejours, 45-catalogue-examens, 46-catalogue-pharmacie, 47-catalogue-apres-prix, 48-catalogue-detail |
| `cfg-imagerie-catalogue` | Catalogue de l’imagerie | non | aucune | 49-imagerie-examens, 50-imagerie-variables, 51-imagerie-nouvel-examen |
| `cfg-entetes` | Papier à en-tête officiel | non | aucune | 42-entete-officiel |
| `cfg-types-piece` | Types de pièces certifiantes | non | aucune | 52-pieces-liste, 53-pieces-tarifer, 54-pieces-tarifer-rempli, 55-pieces-tarife, 56-pieces-nouveau, 57-pieces-collision |
| `cfg-rappels` | Rappels & messages | non | aucune | 58-rappels-modeles, 59-rappels-nouveau, 60-rappels-prepares, 61-rappels-variables |
| `cfg-certificats` | Certificats médicaux | non | aucune | 62-certificats-types |
| `cfg-natures-facture` | Natures de facture | 6.19 | admin-56, 57 | 63-natures-liste, 64-natures-nouvelle, 65-versement-types, 66-versement-type-valider, 67-versement-type-refus, 68-versement-type-rempli, 69-versement-type-confirme, 70-versement-modalites |
| `cfg-operateurs-gsm` | Opérateurs GSM (Mobile Money) | non | aucune | 71-operateurs-liste, 72-operateurs-nouveau, 73-operateurs-valider |
| `cfg-centres-couts` | Centres de coûts | non | aucune | 74-centres-liste, 75-centres-nouveau |
| `cfg-regles` | Règles métier versionnées | non | aucune | 100-regles-metier |
| `cfg-fiscalite` | Paramètres fiscaux (IFU / RCCM) | 8.1, 8.2, 9.1 | admin-11, 12, 31 | 79-fiscalite-complete, 80-fiscalite-identite-valider, 81-fiscalite-identite-validee, 82-fiscalite-numerotation-modifier, 83-fiscalite-numerotation-refus |
| `cfg-comptabilite` | Paramètres comptables & obligations | 9.6, 9.8 | admin-27, 32 | 84-comptabilite-complete, 85-comptabilite-taux-confirmer, 86-comptabilite-taux-refus, 87-comptabilite-taux-version |
| `cfg-validations-aib` | Validations de l’AIB | 9.7 (barème seulement) | admin-28 | 88-aib-synthese, 89-aib-taux-ecran, 90-aib-taux-prestations, 91-aib-taux-salaires, 92-aib-base, 93-aib-base-valider, 94-aib-ifu (synthèse : l’onglet « Branchement IFU » est retiré le 01/12/2026), 95-aib-comptes, 96-aib-comptes-valider, 97-aib-echeance, 98-aib-echeance-modifier, 99-aib-direction-lecture |
| `cfg-notifications` | Notifications | non | aucune | 101-notifications-ecran, 102-notifications-son |
| `cfg-fiches-aide` | Fiches d’aide de l’assistant | 5.13 | admin-49, 50 | 103-fiches-aide-liste, 104-fiches-aide-redaction |
| `cfg-compte` | Mon compte | non | aucune | 105-compte-ecran |
| `cfg-modules` | Activité des modules | 7.1 | admin-09 | 106-modules-liste, 107-modules-fermer, 108-modules-ferme |
| `cfg-systeme` | Paramètres système | 6, 12.1 | admin-06, 07, 08 | 109-systeme-installation, 110-systeme-corbeille, 111-systeme-primes, 112-systeme-bareme-ns131, 113-systeme-jeux-test, 114-systeme-autoriser, 115-systeme-autorise, 116-systeme-archiver, 117-systeme-archiver-refus, 118-systeme-archive-fait, 119-systeme-supprimer, 120-systeme-supprimer-refus, 121-systeme-supprimer-rempli, 122-systeme-relais, 123-systeme-scans, 124-systeme-parametres, 125-systeme-parametre-regler |
| `cfg-poste` | Ce poste (mode fileul / mère) | 2.2 | aucune | 126-poste-ce-poste |
| `cfg-pair` | Échanges entre postes (mode pair) | non | aucune | 127-pair-echanges |
| `cfg-parametres-poste` | Paramètres de ce poste (fileul, ajouté le 01/12/2026) | non | aucune | 207-parametres-poste-fileul (en fin de liste : aucun numéro ne bouge) |
| `cfg-sonorisation` | Sonorisation (annonces vocales de ce poste, ajouté le 02/12/2026) | non | aucune | 208-sonorisation-ecran (en fin de liste : aucun numéro ne bouge) |
| `cfg-smtp` | Messagerie (SMTP) | 8.4 | admin-43 | 128-messagerie-smtp |
| `cfg-base-portable` | Export, import et mise à jour | 11.5 à 11.9 | admin-38, 39 | 129-base-export-import, 130-base-export-fait |
| `cfg-synchronisation` | Synchronisation (santé de la synchronisation du poste, 23/11/2026) | non | aucune | 196-poste-synchronisation |
| `cfg-acte-fiche` | Fiche acte / prestation (ouverte par la recherche, 23/11/2026) | non | aucune | 201-fiche-acte |
| `m14-soignant-fiche` | Fiche prescripteur / exécutant (ouverte par la recherche, 23/11/2026) | non | aucune | 202-fiche-prescripteur |
| `cfg-analyse-fiche` | Fiche analyse (ouverte par la recherche, 23/11/2026) | non | aucune | 203-fiche-analyse |
| `m2-tarifs-consultation` | Tarifs de consultation | non | aucune | 76-consultation-tarifs, 77-consultation-tarifs-apres, 78-consultation-proposer |

### Rangée « Sécurité & Utilisateurs » (M14), 8 écrans + page d'accueil du module

| Identifiant | Libellé | Manuel actuel | Captures existantes (admin) | Captures du chapitre (cfg-NN) |
|---|---|---|---|---|
| `hub-m14` | Sécurité & Utilisateurs | non | aucune | 01-ruban-systeme, 03-hub-securite |
| `m14-utilisateurs` | Utilisateurs | 5.1 à 5.4 | admin-04, 05 | 131-utilisateurs-liste, 132-utilisateurs-nouveau, 38-services-liste-unique |
| `m14-securite-utilisateurs` | Sécurité des utilisateurs | 13.2, 13.3 | aucune | 133-securite-politique, 134-securite-comptes, 135-securite-tentatives, 136-securite-sessions |
| `m14-roles` | Rôles & permissions (RBAC) | 5.5 à 5.10 | admin-01, 02, 03 | 137-roles-matrice |
| `m14-soignants` | Prescripteurs & exécutants de soins | non | aucune | 138-prescripteurs-liste |
| `m14-sessions` | Sessions actives | 13.2 | aucune | 139-sessions-actives |
| `m14-audit` | Journal d’audit | 13.1 | admin-10 | 140-audit-journal |
| `m14-sauvegardes` | Sauvegardes & restauration | 11.1 | admin-13 | 141-sauvegardes-restauration |
| `m14-taches` | Tâches planifiées | 10.1 | aucune | 142-taches-planifiees |

### Rangée « Importation de données » (IMP), 26 écrans + page d'accueil du module

| Identifiant | Libellé | Manuel actuel | Captures existantes (admin) | Captures du chapitre (cfg-NN) |
|---|---|---|---|---|
| `hub-imp` | Importation de données | non | aucune | 04-hub-importation |
| `imp-accueil` | Jeux d’import et historique des lots | non | aucune | 143-import-accueil |
| `imp-patients` | Importation du répertoire patients | non | aucune | 144-import-patients |
| `imp-personnel` | Importation du personnel | non | aucune | 145-import-personnel |
| `imp-actes` | Importation du catalogue des actes | non | aucune | 146-import-actes |
| `imp-analyses` | Importation du catalogue des analyses | non | aucune | 147-import-analyses |
| `imp-fournisseurs` | Importation des fournisseurs | non | aucune | 148-import-fournisseurs |
| `imp-assureurs` | Importation des compagnies d’assurance | non | aucune | 149-import-assureurs |
| `imp-souscripteurs` | Importation des souscripteurs | non | aucune | 150-import-souscripteurs |
| `imp-plan-comptable` | Importation du plan comptable | non | aucune | 151-import-plan-comptable |
| `imp-soldes-ouverture` | Importation des soldes d’ouverture | non | aucune | 152-import-soldes-ouverture |
| `imp-produits` | Importation du référentiel produits | non | aucune | 153-import-produits |
| `imp-stock-detail` | Importation du stock détail initial | non | aucune | 154-import-stock-detail |
| `imp-transferts` | Importation d’un transfert gros → détail | non | aucune | 155-import-transferts |
| `imp-inventaire` | Importation d’un comptage d’inventaire | non | aucune | 156-import-inventaire |
| `imp-emplacements` | Importation des emplacements | non | aucune | 157-import-emplacements |
| `imp-courriers` | Importation du registre des courriers | non | aucune | 158-import-courriers |
| `imp-natures-facture` | Importation des natures de facture | non | aucune | 159-import-natures-facture |
| `imp-centres-couts` | Importation des centres de coûts | non | aucune | 160-import-centres-couts |
| `imp-unites-labo` | Importation des unités de mesure | non | aucune | 161-import-unites-labo |
| `imp-catalogue-imagerie` | Importation du catalogue de l’imagerie | non | aucune | 162-import-catalogue-imagerie |
| `imp-prestataires` | Importation des prestataires externes | non | aucune | 163-import-prestataires |
| `imp-immobilisations` | Importation des immobilisations | non | aucune | 164-import-immobilisations |
| `imp-budgets` | Importation des budgets | non | aucune | 165-import-budgets |
| `imp-garanties` | Importation des garanties des souscripteurs | non | aucune | 166-import-garanties |
| `imp-couvertures-assurance` | Importation des couvertures d’assurance | non | aucune | 167-import-couvertures-assurance |
| `imp-tarifs-produits` | Importation des prix d’achat | non | aucune | 168-import-tarifs-produits |
| `imp-grille-salariale` | Importation de la grille salariale | non | aucune | 204-import-grille-salariale |
| `imp-types-piece` | Importation des types de pièces certifiantes | non | aucune | 207-import-types-piece |
| `imp-ambulances` | Importation du répertoire des ambulances (ajouté le 07/12/2026) | non | aucune | 209-import-ambulances (en fin de liste : aucun numéro ne bouge) |
| `imp-birads` | Importation des catégories BI-RADS (Configuration v2, ajouté le 07/12/2026) | non | aucune | 210-import-birads (en fin de liste : aucun numéro ne bouge) |
| `imp-pathologies` | Importation du référentiel des pathologies (CIM-10) (rangée « Importation » depuis le 07/12/2026) | non | aucune | 211-import-pathologies (en fin de liste) |
| `imp-tranches-age` | Importation des tranches d’âge du ministère (rangée « Importation » depuis le 07/12/2026) | non | aucune | 212-import-tranches-age (en fin de liste) |

### Page de cartes « Paramètres système » et écrans autonomes d'accès et d'aide

| Identifiant | Libellé | Manuel actuel | Captures existantes (admin) | Captures du chapitre (cfg-NN) |
|---|---|---|---|---|
| `parametres-hub` | Paramètres système | non | aucune | 05-cartes-parametres |
| `index` | Connexion | non | aucune | 169-acces-connexion |
| `auth-forgot` | Mot de passe oublié | non | aucune | 170-acces-mot-de-passe-oublie |
| `auth-reset` | Réinitialisation du mot de passe | non | aucune | 171-acces-reinitialisation |
| `auth-2fa` | Vérification en 2 étapes | non | aucune | 172-acces-deux-etapes |
| `auth-lock` | Écran verrouillé | non | aucune | 173-acces-verrou |
| `error-404` | Page introuvable | non | aucune | 174-acces-erreur-404 |
| `error-403` | Accès refusé | non | aucune | 175-acces-erreur-403 |
| `plan-du-site` | Plan du site | non | aucune | 176-aide-plan-du-site |
| `aide-apropos` | Aide & À propos | non | aucune | 177-aide-a-propos |
| `contact-editeur` | Contactez l’éditeur | non | aucune | 178-aide-contact-editeur |
| `sup-assistant` | Assistant | non | aucune | 179-aide-assistant |

## Bilan

- Écrans inventoriés : 76 ; captures du chapitre : 179 fichiers PNG ; écrans sans capture : 0.
- Déjà couvert par le manuel actuel : rôles et gestes (5.5 à 5.10), utilisateurs (5.1 à 5.4), paramètres (6), modules (7), identité et numérotation (8), taux et barème AIB (9.6 à 9.8), export, import et mise à jour (11.5 à 11.9), mise en production (12), journal d'audit (13.1). Ce chapitre les REPREND avec des captures de chaque étape.
- Manquait au manuel actuel : Tarifs et prix (tarifer, proposer, valider un prix provisoire, valider en lot), Catalogue tarifaire en quatre composantes, Catalogue de l'imagerie, Types de pièces certifiantes et « Tarifer », Rappels et messages, Certificats médicaux, Opérateurs GSM, Centres de coûts, Règles métier versionnées, Validations de l'AIB (quatre étapes et échéance), Notifications, Échanges entre postes (mode pair), Ce poste, Tarifs de consultation, Importation de données (26 écrans), liste unique de services, suppression physique du jeu de démonstration (second profil, sauvegarde chiffrée).
