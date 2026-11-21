# Inventaire du chapitre « Poste mère et installation » (manuel administrateur)

Établi le 21/11/2026 sur `tr-m1`. Sources : `apps/poste/lib/modules/auth/ins_ecrans.dart`, `ins_modale.dart`, `lib/mere/activation.dart`, `lib/core/service_installation.dart`, `etat_installation.dart`, `apps/poste/assets/donnees/manifeste.json` (domaine « Poste mère »).

Les captures sont dans `docs/manuels/src/admin/captures/mere-NN-sujet.png` (+ `.json` de repères). Le champ `ecran` du JSON dit l'écran couvert ; `apps/poste/test/capture_manuel_mere_couverture_test.dart` échoue si un identifiant ci-dessous n'a aucune capture.

## A. Installation et première connexion

| Identifiant | Écran | Source | Captures de ce chapitre (NN-sujet) | Captures antérieures |
|---|---|---|---|---|
| `ins-accueil` | « Installation du poste » (deux chemins) | `EcranAccueilInstallation` (route `index` sur poste neuf) | 01-installation-accueil | 100-ins-accueil (manuel utilisateur) |
| `ins-premiere` | « Créer l'administrateur » (route `ins-premiere`) | `EcranPremiereInstallation` | 02-premiere-vide, 03-premiere-remplie, 04-premiere-refus-confirmation, 05-premiere-refus-mot-de-passe | 101-ins-premiere (utilisateur) |
| `ins-code-secours` | « Votre code de secours » | `SceneCodeSecours` | 06-code-secours, 07-code-secours-range | 102-ins-secours (utilisateur) |
| `auth-secours` | « Mot de passe administrateur perdu » (route `auth-secours`) | `EcranRecuperationAdmin` | 49-secours-vide, 50-secours-refus-code, 51-secours-nouveau-code | aucune |
| `index` | Connexion (route `index` avec comptes) | `EcranConnexion` | 45-connexion-apres-rattachement, 47-connexion, 48-connexion-refus | 01-connexion (utilisateur) |
| `auth-lock` | Écran verrouillé | `acc_ecrans.dart` | 52-ecran-verrouille | 02-verrou (utilisateur) |
| `ins-assistant` | Modale « Configurations à faire avant l'utilisation » (4 étapes) | `ins_modale.dart` | 08-assistant-vide, 15-assistant-reportee, 16-assistant-faite, 17-assistant-etape-2, 18-assistant-configurations-en-cours, 19-assistant-configurations-faites, 20-assistant-pret-a-clore, 21-assistant-clos | 103-ins-configurations (utilisateur) |
| `ins-activation` | Fenêtre « Activer la mère » (étape 1) | `ins_modale.dart` `_modaleActivation`, `activation.dart` | 09-activation-vide, 10-activation-remplie, 11-activation-relais-injoignable, 12-activation-secret-refuse, 13-activation-cle-trop-courte, 14-activation-adresse-invalide | aucune |
| `ins-rejoindre` | « Rejoindre une clinique » (route `ins-rejoindre`) | `EcranRejoindre` | 32-rejoindre-vide, 33-rejoindre-rempli, 34-rejoindre-refus-adresse, 35-rejoindre-refus-code-expire, 36-rejoindre-refus-code-deja-servi, 37-rejoindre-refus-code-inconnu, 38-rejoindre-refus-eteinte, 39-rejoindre-refus-reprise-inconnue, 40-rejoindre-refus-reprise-deja-faite, 41-rejoindre-code-reprise | 104-ins-rejoindre (utilisateur) |
| `ins-reception` | « Réception de la configuration » / « Poste rattaché » | `EcranRejoindre` (état rattaché) | 42-rejoindre-attente-reprise-faite, 43-rejoindre-attente-longue, 44-rejoindre-poste-rattache, 46-rejoindre-attente-ordinaire | aucune |
| `ruban-poste-mere` | Méga-menu du domaine « Poste mère » (ruban) | `shell/ruban.dart` | 54-ruban-poste-mere | 04-ruban-accueil (autre domaine) |
| `cfg-entetes` | Étape 2 : Papier à en-tête officiel | manifeste | 22-config-entete | aucune |
| `cfg-fiscalite` | Étape 2 : Paramètres fiscaux (IFU / RCCM) | manifeste | 23-config-fiscalite | admin-12-fiscalite |
| `cfg-modules` | Étape 2 : Activité des modules | manifeste | 24-config-modules | admin-09-modules |
| `cfg-tarifs` | Étape 2 : Tarifs et prix | manifeste | 25-config-tarifs | aucune |
| `cfg-natures-facture` | Étape 2 : Natures de facture | manifeste | 26-config-natures-facture | 226, 227 (utilisateur) |
| `cfg-comptabilite` | Étape 2 : Paramètres comptables et obligations | manifeste | 27-config-comptabilite | 171 (utilisateur) |
| `mecef-config` | Étape 2 : Configuration fiscale (MECeF) | manifeste | 28-config-mecef | admin-11-mecef |
| `m14-roles` | Étape 2 : Rôles et permissions | manifeste | 29-config-roles | admin-01 à 03 |
| `m14-utilisateurs` | Étape 3 : Comptes utilisateurs | manifeste | 30-comptes-liste, 31-comptes-nouveau | admin-04, admin-05 |

## B. Domaine « Poste mère » du manifeste (27 écrans : 1 page d'accueil et 26 écrans, en cinq rangées)

Rôles : `admin`, `da`. Module `MERE`.

| Rangée | Identifiant | Libellé | Captures de ce chapitre (NN-sujet) | Captures antérieures |
|---|---|---|---|---|
| (page d'accueil) | `hub-mere` | Exploitation de la synchronisation | 53-hub-exploitation | aucune |
| Exploitation de la synchronisation | `mere-supervision` | Supervision | 55-supervision, 56-supervision-sauvegarde-faite | admin/images/brut : admin-16-mere-supervision |
| Exploitation de la synchronisation | `mere-appareils` | Appareils et appairage | 57-appareils, 58-appairer-poste-vide, 59-appairer-poste-rempli, 60-appairer-poste-code, 61-appairer-mobile-vide, 62-appairer-mobile-rempli, 63-appairer-mobile-code, 64-revoquer-confirmer, 65-renvoyer-confirmer | admin/images/brut : admin-14-mere-appareils, admin-15-mere-appairer |
| Exploitation de la synchronisation | `mere-reprise-poste` | Reprise d’un poste | 66-reprise-liste, 67-reprise-nom-du-poste-neuf, 68-reprise-code, 69-reprise-emis | admin/images/brut : admin-44-mere-reprise, admin-45-reprise-nom, admin-46-reprise-code; utilisateur : 190 à 193 |
| Exploitation de la synchronisation | `mere-conflits` | Conflits et doublons | 70-conflits | aucune |
| Exploitation de la synchronisation | `mere-a-traiter` | « À traiter » consolidé | 71-a-traiter-non-disponible, 72-a-traiter-exemple-source-simulee | aucune |
| Exploitation de la synchronisation | `mere-journal-operations` | Journal des opérations | 73-journal-operations-non-disponible, 74-journal-operations-exemple-source-simulee | aucune |
| Exploitation de la synchronisation | `mere-plages-baux` | Plages de numéros et baux de stock | 75-plages-baux-non-disponible, 76-plages-baux-exemple-source-simulee | aucune |
| Exploitation de la synchronisation | `mere-lots-tournee` | Lots de tournée (mobiles) | 77-lots-tournee-non-disponible, 78-lots-tournee-exemple-source-simulee, 79-lots-tournee-composer | aucune |
| Sécurité et continuité | `mere-journal-technique` | Journal technique | 80-journal-technique | aucune |
| Sécurité et continuité | `mere-sauvegardes` | Sauvegardes et restauration | 81-sauvegardes, 82-sauvegardes-faite, 83-sauvegardes-verifiee, 84-sauvegardes-restaurer, 85-sauvegardes-remplacer-la-mere | admin/images/brut : admin-17-mere-sauvegardes |
| Sécurité et continuité | `mere-cle-clinique` | Clé de clinique | 86-cle-clinique, 87-cle-faire-tourner-confirmer, 88-cle-qr-mobile-affectation, 89-cle-qr-mobile | admin/images/brut : admin-18-mere-cle |
| Sécurité et continuité | `mere-cle-restauration` | Restaurer la clé de la clinique | 90-cle-restauration, 91-cle-restauration-remplie, 92-cle-restauration-refus-empreinte, 93-cle-restauration-acceptee | admin/images/brut : admin-39-cle-restauration; utilisateur : 114 |
| Sécurité et continuité | `mere-integrite` | Intégrité et altérations | 94-integrite | aucune |
| Sécurité et continuité | `mere-reinit` | Réinitialisation de production | 95-reinit, 96-reinit-fenetre-ouverte, 97-reinit-remplie, 98-reinit-confirmer | admin/images/brut : admin-20-mere-reinit |
| Liaison avec le relais | `mere-relais` | Relais en ligne | 99-relais, 100-relais-test, 101-relais-secret-confirmer | admin/images/brut : admin-19-mere-relais |
| Liaison avec le relais | `mere-indicateurs` | Indicateurs publiés | 102-indicateurs | aucune |
| Liaison avec le relais | `mere-sms-passerelle` | Passerelle SMS | 103-sms-passerelle | admin/images/brut : admin-21-sms-passerelle; utilisateur : 140, 142 |
| Liaison avec le relais | `mere-sms-journal` | Journal des envois SMS | 104-sms-journal, 105-sms-composer | admin/images/brut : admin-22-sms-journal; utilisateur : 141, 215 |
| Plateforme locale | `mere-service` | Service et démarrage | 106-service, 107-service-arreter-confirmer, 108-service-arrete, 109-service-desactiver | aucune |
| Plateforme locale | `mere-base` | Base de données locale | 110-base | aucune |
| Plateforme locale | `mere-reseau` | Réseau local | 111-reseau, 112-reseau-test | aucune |
| Plateforme locale | `mere-planificateur` | Planificateur | 113-planificateur | aucune |
| Plateforme locale | `mere-notifications` | Notifications serveur | 114-notifications | aucune |
| Cycle de vie | `mere-mise-en-service` | Assistant de première mise en service | 115-mise-en-service, 116-mise-en-service-etape | aucune |
| Cycle de vie | `mere-mises-a-jour` | Mises à jour et compatibilité | 117-mises-a-jour | aucune |
| Cycle de vie | `mere-import` | Import de migration | 118-import, 119-import-fichier | aucune |

## C. Ce qui manquait avant ce chapitre

Écrans du domaine sans aucune capture antérieure : `mere-conflits`, `mere-a-traiter`, `mere-journal-operations`, `mere-plages-baux`, `mere-lots-tournee`, `mere-journal-technique`, `mere-integrite`, `mere-indicateurs`, `mere-service`, `mere-base`, `mere-reseau`, `mere-planificateur`, `mere-notifications`, `mere-mise-en-service`, `mere-mises-a-jour`, `mere-import`.

Parcours sans capture antérieure : activation de la mère (fenêtre, refus, report), états de l'assistant (étapes verrouillées, report, étape 2 en cours, étape 2 faite, prêt à clore, clos), refus de la création de l'administrateur, récupération du mot de passe administrateur, refus nommés de « Rejoindre une clinique », attente de la configuration, reprise vue du poste neuf.

Après ce chapitre, tous les identifiants ci-dessus ont au moins une capture (test de couverture).

