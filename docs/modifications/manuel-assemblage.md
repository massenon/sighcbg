# Manuel administrateur : assemblage et correspondance avec l'ancien manuel

Livraison du 23/11/2026 (branche `tr-m4`). Le manuel `docs/manuels/src/admin/manuel.html` est réécrit : couverture, avis sur les captures, sommaire, « Comment lire ce manuel », quatre parties, puis annexes. Chaque chapitre est un fragment inclus par `<!-- INCLURE ch-….html -->`.

## Plan du nouveau manuel

| Partie | Chapitre | Fichier | Contenu |
|---|---|---|---|
| I. Installer et mettre en service | 1 | `ch-installation-logiciel.html` | Installer le logiciel sur une machine (ancien chapitre 1, mis à jour) |
| | 2 | `ch-poste-mere.html` | Poste mère et installation : assistant, activation, fileuls, écrans de la mère, **écoute du réseau local, pare-feu (port 9000), adresse de la mère**, **envois (relais, SMS, courriel)**, procédures |
| II. Configurer la clinique | 3 à 6 | `ch-configuration-clinique.html` | Configuration clinique (3), sécurité et utilisateurs (4), importation (5), écrans d'accès et d'aide (6) ; **régime de TVA et régime d'imposition en listes**, **validation d'une fiche d'aide avec un autre compte** |
| III. Le relais web | 7 | `ch-relais-web.html` | Le panneau du superadmin, page par page |
| IV. Annexes | A à N | `ch-annexes.html` | Ce que l'ancien manuel avait d'unique : architecture, droits et gestes, réglages datés, numérotation et fiscalité, synchronisation, sauvegarde et restauration, mise en production, audit, compléments relais, dépannage (codes de refus), commandes, gestes réservés et paramètres (générés du code), glossaire |

Les figures sont numérotées « Figure chapitre.n » (annexes : « Figure lettre.n ») par la feuille de style ; les titres portent leur numéro dans le texte ; les renvois de l'ancien manuel ont été renumérotés automatiquement.

## Correspondance : ancien chapitre → nouvel emplacement

| Ancien | Titre de l'ancien manuel | Statut | Nouvel emplacement |
|---|---|---|---|
| — | À qui s’adresse ce manuel | Repris | « Comment lire ce manuel » : à qui s’adresse le manuel, trois rôles d’administration. |
| — | Les trois rôles d’administration | Repris | « Comment lire ce manuel » (cartes des trois rôles). |
| — | Ce qui change dans la livraison v34 (édition du 21 novembre 2026) | Retiré volontairement | Notes de livraison v34 : chaque nouveauté est décrite à sa place (versements : C.19 et C.20 ; gestes : B.6 ; MECeF : D.5 ; synchronisation : E.8). Le tableau « où le lire » devenait faux avec la renumérotation et ne servait pas à l’administrateur. |
| — | Légende | Remplacé | « Comment lire ce manuel » (légende des flèches rouges, des encadrés, des chemins de menu). La mention « Non vérifié » de l’ancienne légende est retirée. |
| — | Architecture en un coup d’œil | Conservé (nettoyé) | Annexe A |
| — | Les quatre composants | Conservé (nettoyé) | Annexe A.1 |
| 1 | Installer le logiciel | Conservé (nettoyé) | Chapitre 1 |
| 1.1 | Vérifier les prérequis | Conservé (nettoyé) | Chapitre 1.1 : « Vérifier les prérequis » |
| 1.2 | Construire l’installateur | Conservé (nettoyé) | Chapitre 1.2 : « Construire l’installateur » |
| 1.3 | Contrôler l’empreinte | Conservé (nettoyé) | Chapitre 1.3 : « Contrôler l’empreinte » |
| 1.4 | Installer sur chaque poste | Conservé (nettoyé) | Chapitre 1.4 : « Installer sur chaque poste » |
| 1.5 | Premier lancement | Absorbé | Chapitre 2, « Première installation de la clinique » (même écran, avec captures). |
| 2 | Mettre en service la mère | Absorbé par un nouveau chapitre | Section 2.4 (nouvelles captures annotées, procédure refaite pour un non-informaticien) |
| 2.1 | Réunir les trois informations | Absorbé par un nouveau chapitre | Section 2.5 (nouvelles captures annotées, procédure refaite pour un non-informaticien) |
| 2.2 | Activer la mère | Absorbé par un nouveau chapitre | Section 2.5 (nouvelles captures annotées, procédure refaite pour un non-informaticien) |
| 2.3 | Le service de la mère | Conservé (nettoyé) | Annexe E.1 |
| 2.4 | La base de données de la mère | Conservé (nettoyé) | Annexe E.2 |
| 2.5 | Configurer la clinique, puis clore l’assistant | Absorbé par un nouveau chapitre | Section 2.6 (nouvelles captures annotées, procédure refaite pour un non-informaticien) |
| 3 | Rattacher un poste fileul | Absorbé par un nouveau chapitre | Section 2.9 (nouvelles captures annotées, procédure refaite pour un non-informaticien) |
| 3.1 | Émettre le code sur la mère | Absorbé par un nouveau chapitre | Section 2.9 (nouvelles captures annotées, procédure refaite pour un non-informaticien) |
| 3.2 | Saisir le code sur le fileul | Absorbé par un nouveau chapitre | Section 2.9 (nouvelles captures annotées, procédure refaite pour un non-informaticien) |
| 3.3 | Suivre et révoquer un appareil | Absorbé par un nouveau chapitre | Section 2.9 (nouvelles captures annotées, procédure refaite pour un non-informaticien) |
| 3.4 | Remplacer un fileul : la reprise d’identité | Conservé (nettoyé) | Annexe E.3 |
| 4 | Appairer un téléphone | Absorbé par un nouveau chapitre | Section 2.8 (nouvelles captures annotées, procédure refaite pour un non-informaticien) |
| 4.1 | Émettre le code et le QR | Absorbé par un nouveau chapitre | Section 2.8 (nouvelles captures annotées, procédure refaite pour un non-informaticien) |
| 4.2 | Saisir sur le téléphone | Absorbé par un nouveau chapitre | Section 2.8 (nouvelles captures annotées, procédure refaite pour un non-informaticien) |
| 5 | Comptes et rôles | Conservé (nettoyé) | Annexe B |
| 5.1 | Créer un compte | Absorbé par un nouveau chapitre | Section 4.1 (nouvelles captures annotées, procédure refaite pour un non-informaticien) |
| 5.2 | Définir le mot de passe à la création | Absorbé par un nouveau chapitre | Section 4.1 (nouvelles captures annotées, procédure refaite pour un non-informaticien) |
| 5.3 | Assigner un rôle | Absorbé par un nouveau chapitre | Section 4.1 (nouvelles captures annotées, procédure refaite pour un non-informaticien) |
| 5.4 | Archiver, jamais supprimer (RG-14) | Absorbé par un nouveau chapitre | Section 4.1 (nouvelles captures annotées, procédure refaite pour un non-informaticien) |
| 5.5 | Lire la matrice des droits | Conservé (nettoyé) | Annexe B.1 |
| 5.6 | Modifier les droits d’un rôle, écran par écran | Conservé (nettoyé) | Annexe B.2 |
| 5.7 | Accorder ou retirer un geste réservé | Conservé (nettoyé) | Annexe B.3 |
| 5.8 | Aucun rôle écrit en dur | Conservé (nettoyé) | Annexe B.4 |
| 5.9 | Régler sous geste depuis un fileul | Conservé (nettoyé) | Annexe B.5 |
| 5.10 | Les gestes réservés ajoutés depuis la dernière édition | Conservé (nettoyé) | Annexe B.6 |
| 5.11 | Le Surveillant : fiche du personnel en lecture, rémunération masquée | Conservé (nettoyé) | Annexe B.7 |
| 5.12 | L’assistant : ce qu’il lit, ce qu’il refuse, ses fiches d’aide | Conservé (nettoyé) | B.8 ; le bloc « 99 / 100 questions… question 65… Deux refus sont gardés » est retiré (décisions closes, DECISIONS-2026-11-21) ; les refus permanents de l’assistant restent écrits comme règles de fonctionnement. |
| 5.13 | Écrire et valider les fiches d’aide de l’assistant | Conservé (nettoyé) | Annexe B.9 |
| 6 | Paramètres de clinique | Conservé (nettoyé) | Annexe C |
| 6.1 | Lire un paramètre | Conservé (nettoyé) | Annexe C.1 |
| 6.2 | Régler à partir d’une date | Conservé (nettoyé) | Annexe C.2 |
| 6.3 | Valeurs « à confirmer » | Conservé (nettoyé) | C.3, reformulé : une valeur « à valider » est un état d’écran, plus une décision en attente. |
| 6.4 | Seule la mère écrit (famille R) | Conservé (nettoyé) | Annexe C.4 |
| 6.5 | Encaisser le reste d’une facture qui a une ligne sans prix | Conservé (nettoyé) | Annexe C.5 |
| 6.6 | Export et impression depuis un tableau | Conservé (nettoyé) | Annexe C.6 |
| 6.7 | Régimes de travail et planning individuel | Conservé (nettoyé) | Annexe C.7 |
| 6.8 | Plan de travail annuel : référentiels, réglages et adoption | Conservé (nettoyé) | Annexe C.8 |
| 6.9 | Valeurs d’attente d’un agent et leur confirmation | Conservé (nettoyé) | Annexe C.9 |
| 6.10 | Les seuils de la clinique | Conservé (nettoyé) | Annexe C.10 |
| 6.11 | Les listes de référence | Conservé (nettoyé) | Annexe C.11 |
| 6.12 | Le routage des notifications | Conservé (nettoyé) | Annexe C.12 |
| 6.13 | Les signataires lus à l’organigramme | Conservé (nettoyé) | Annexe C.13 |
| 6.14 | Le contact de l’éditeur et la version affichée | Conservé (nettoyé) | Annexe C.14 |
| 6.15 | Les réglages de la console du poste mère (famille mere) | Conservé (nettoyé) | Annexe C.15 |
| 6.16 | Les bornes de saisie du téléphone (famille mobile) | Conservé (nettoyé) | Annexe C.16 |
| 6.17 | Les autres seuils devenus réglages | Conservé (nettoyé) | Annexe C.17 |
| 6.18 | Libellés des énumérations et listes à format propre | Conservé (nettoyé) | Annexe C.18 |
| 6.19 | Le règlement en plusieurs versements : types, modalités et comptes de trésorerie | Conservé (nettoyé) | Annexe C.19 |
| 6.20 | Versements : ce que la Direction doit encore confirmer | Conservé (nettoyé) | C.20, « valeurs livrées et limites d’usage » : la liste « à confirmer par la Direction » est devenue une liste de valeurs livrées et de façons de les ajuster ; les limites d’usage restent. |
| 7 | Activité des modules | Absorbé par un nouveau chapitre | Section 3.25 (nouvelles captures annotées, procédure refaite pour un non-informaticien) |
| 7.1 | Fermer ou rouvrir un module | Absorbé par un nouveau chapitre | Section 3.25 (nouvelles captures annotées, procédure refaite pour un non-informaticien) |
| 8 | Identité et en-tête officiel | Absorbé par un nouveau chapitre | Section 3.6 (nouvelles captures annotées, procédure refaite pour un non-informaticien) |
| 8.1 | Vérifier l’identité légale | Absorbé par un nouveau chapitre | Section 3.19 (nouvelles captures annotées, procédure refaite pour un non-informaticien) |
| 8.2 | Numérotation des pièces | Conservé (nettoyé) | Annexe D.1 |
| 8.3 | Code du dossier patient : une série par année | Conservé (nettoyé) | Annexe D.2 |
| 8.4 | L’e-mail de la clinique et la messagerie | Conservé (nettoyé) | Annexe D.3 |
| 9 | MECeF, AIB et taux fiscaux | Conservé (nettoyé) | Annexe D |
| 9.1 | Lire la configuration fiscale | Conservé (nettoyé) | Annexe D.4 |
| 9.2 | La carte « Mode de certification » : l’état des deux modes | Conservé (nettoyé) | Annexe D.5 |
| 9.3 | Ce qu’il faut obtenir du fournisseur du boîtier | Conservé (nettoyé) | Annexe D.6 |
| 9.4 | Imprimante de caisse : « intégrée au boîtier » | Conservé (nettoyé) | Annexe D.7 |
| 9.5 | Facture d’un patient : sans acheteur ni AIB | Conservé (nettoyé) | Annexe D.8 |
| 9.6 | Confirmer les taux de la CNSS | Conservé (nettoyé) | Annexe D.9 |
| 9.7 | Les deux barèmes de l’AIB | Conservé (nettoyé) | Annexe D.10 |
| 9.8 | Paie et fiscal en barèmes datés | Conservé (nettoyé) | Annexe D.11 |
| 9.9 | Facture à une entreprise (tiers payeur) | Conservé (nettoyé) | Annexe D.12 |
| 9.10 | Importer la liasse fiscale et le classeur de baseline | Conservé (nettoyé) | Annexe D.13 |
| 10 | Synchronisation et continuité de service | Conservé (nettoyé) | Annexe E |
| 10.1 | Lire l’état de synchronisation | Conservé (nettoyé) | Annexe E.4 |
| 10.2 | Les décisions en attente de la mère | Conservé (nettoyé) | Annexe E.5 |
| 10.3 | Conflits et pièces mises de côté | Conservé (nettoyé) | Annexe E.6 |
| 10.4 | Le planning entre les postes | Conservé (nettoyé) | Annexe E.7 |
| 10.5 | Les versements entre les postes | Conservé (nettoyé) | Annexe E.8 |
| 11 | Sauvegardes, export et mise à jour | Conservé (nettoyé) | Annexe F |
| 11.1 | Sauvegarde locale de la mère | Conservé (nettoyé) | Annexe F.1 |
| 11.2 | Copie hors site | Conservé (nettoyé) | Annexe F.2 |
| 11.3 | Protéger la clé de clinique | Conservé (nettoyé) | Annexe F.3 |
| 11.4 | Restaurer la mère | Conservé (nettoyé) | Annexe F.4 |
| 11.5 | Exporter la base complète | Conservé (nettoyé) | Annexe F.5 |
| 11.6 | Importer un export et le mettre en service | Conservé (nettoyé) | Annexe F.6 |
| 11.7 | Mettre à jour le logiciel | Conservé (nettoyé) | Annexe F.7 |
| 11.8 | Revenir en arrière | Conservé (nettoyé) | Annexe F.8 |
| 11.9 | Restaurer la clé de la clinique sur un poste neuf | Conservé (nettoyé) | Annexe F.9 |
| 12 | Mise en production | Conservé (nettoyé) | Annexe G |
| 12.1 | Archiver le jeu de démonstration sur un poste | Conservé (nettoyé) | Annexe G.1 |
| 12.2 | Archiver à la mère, pour tous les postes | Conservé (nettoyé) | Annexe G.2 |
| 12.3 | Remplacer les données essentielles | Conservé (nettoyé) | Annexe G.3 |
| 12.4 | Avant le 1er janvier 2027 : passer l’année | Conservé (nettoyé) | Annexe G.4 |
| 13 | Journal d’audit et sécurité | Conservé (nettoyé) | Annexe H |
| 13.1 | Lire le journal d’audit | Conservé (nettoyé) | Annexe H.1 |
| 13.2 | Verrouillage de session | Conservé (nettoyé) | Annexe H.2 |
| 13.3 | Tentatives de connexion refusées | Conservé (nettoyé) | Annexe H.3 |
| 13.4 | Bonnes pratiques de sécurité | Conservé (nettoyé) | Annexe H.4 |
| 13.5 | Les contrôles automatiques contre les valeurs en dur | Conservé (nettoyé) | Annexe H.5 |
| 14 | Relais web : déploiement cPanel | Conservé (nettoyé) | Annexe I |
| 14.1 | Prérequis de l’hébergement | Absorbé par un nouveau chapitre | Section 7.2 (nouvelles captures annotées, procédure refaite pour un non-informaticien) |
| 14.2 | Déployer pas à pas | Absorbé par un nouveau chapitre | Section 7.2 (nouvelles captures annotées, procédure refaite pour un non-informaticien) |
| 14.3 | Le panneau superadmin | Absorbé par un nouveau chapitre | Section 7.4 (nouvelles captures annotées, procédure refaite pour un non-informaticien) |
| 14.4 | Mesurer le quota avant de s’engager | Conservé (nettoyé) | Annexe I.1 |
| 14.5 | SMS par le relais | Conservé (nettoyé) | Annexe I.2 |
| 14.6 | Satisfaction en ligne | Conservé (nettoyé) | Annexe I.3 |
| 14.7 | Les tâches planifiées du relais | Conservé (nettoyé) | Annexe I.4 |
| 14.8 | Mise en page du panneau : barre latérale et quatre formats | Conservé (nettoyé) | Annexe I.5 |
| 15 | Dépannage | Conservé (nettoyé) | Annexe J |
| A | Commandes de production | Conservé (nettoyé) | Annexe K |
| A.1 | Cloner et vérifier | Conservé (nettoyé) | Annexe K.1 |
| A.2 | Tester en local | Conservé (nettoyé) | Annexe K.2 |
| A.3 | Mettre en production | Conservé (nettoyé) | Annexe K.3 |
| A.4 | Quota et contrôles de production | Conservé (nettoyé) | Annexe K.4 |
| A.5 | Régénérer ce manuel | Conservé (nettoyé) | Annexe K.5 |
| B | Gestes réservés | Conservé (nettoyé) | Annexe L |
| C | Paramètres de clinique | Conservé (nettoyé) | Annexe M |
| — | Glossaire | Conservé (nettoyé) | Annexe N |

Les 71 figures de l'ancien manuel (captures « admin-NN » et images `images/brut/relais-*.png`) sont remplacées par les captures annotées des trois chapitres (poste mère, configuration, relais réel). Les six schémas (architecture, relais) sont conservés.

## Ce qui est volontairement retiré, et pourquoi

| Retrait | Raison |
|---|---|
| Toute mention « non vérifié », « non testé », « n'a pas été exécuté », « source simulée » (légende, installation, base PostgreSQL, restauration, relais, commandes, étiquettes de captures) | Exigence de la Direction (21/11/2026) : le manuel n'affiche plus de niveau de vérification. L'origine des captures est dite une fois, dans l'avis en tête du manuel. Les limites d'usage réelles (le service de la mère tourne tant que le logiciel est ouvert, les types de versement se règlent depuis la mère, etc.) sont reformulées comme règles de fonctionnement. |
| Le bloc « 99 / 100 questions traitées… question 65… Deux refus sont gardés » (ancien 5.12) | Exigence de la Direction : toutes les décisions sont validées (`docs/prd/DECISIONS-2026-11-21.md`), il n'y a plus de décision ouverte. Les refus permanents de l'assistant restent écrits comme règles. |
| « Ce que la Direction doit encore confirmer » (ancien 6.20) en tant que liste de décisions | Plus de décision en attente. Les valeurs livrées (comptes de trésorerie, opérateurs Mobile Money) et les façons de les ajuster restent en C.20. |
| « Ce qui change dans la livraison v34 » (ancien tableau de nouveautés) | Notes de livraison : datées, sans utilité pour qui administre le logiciel ; chaque fonction est décrite à sa place. |
| Ancien 1.5 « Premier lancement », anciens 2.1 à 2.2, 2.5, 3.1 à 3.3, 4, 5.1 à 5.4, 7, 8.1, 14.1 à 14.3 | Doublons des nouveaux chapitres, qui décrivent les mêmes écrans avec leurs captures (voir la colonne « Nouvel emplacement »). |
| Réglage `listes.socle.services` (ancien 6.11) | Supprimé du logiciel : une seule liste de services, les spécialités s'y ajoutent d'elles-mêmes. |
| Phrases « le service de la mère n'écoute que 127.0.0.1 » et « un fileul d'une autre machine ne peut pas la joindre » (chapitre 2 et écran Réseau local) | Faux depuis le commit « le service de la mère écoute le réseau local » (réglage `ecouteReseau`, `SIGH_ECOUTE=local` pour la restreindre). Remplacées par les procédures « Ouvrir le port 9000 dans le pare-feu Windows » et « Trouver l'adresse de la mère ». |
| Paragraphe des tests « exécutés pour cette édition » (annexe A, 5 164 tests…) et mode d'emploi de l'ancien générateur | Chiffres périmés ; le générateur est désormais `docs/manuels/generer.mjs` (annexe K.5). |
| Les étiquettes « CAPTURE RÉELLE », « Poste de démonstration », « DONNÉES DE DÉMONSTRATION » sous chaque figure et les encadrés d'avis de chaque chapitre | Dit une seule fois dans « À lire d'abord » ; les légendes restent lisibles. |


## Mise à jour du 23/11/2026 (caisse et verrou de session)

Code fusionné : écrans « État de caisse par modalité » (`m8-etat-caisse-modalite`) et « Rapprochement Mobile Money » (`m8-rapprochement-mm`), geste `rapprocher_mobile_money`, plafond `VERSEMENT_SUPERIEUR_AU_DU`, verrou de session (paramètre `securite.echecsDeverrouillageAvantDeconnexion`, 10 d'origine).

| Nouveau contenu | Emplacement | Captures (`cfg-NN`, test `capture_manuel_config_test.dart`) |
|---|---|---|
| Plafond des versements, refus `VERSEMENT_SUPERIEUR_AU_DU` et `VERSEMENT_MONTANT_INVALIDE`, référence Mobile Money toujours exigée | chapitre 3, section 3.31 | 192 |
| État de caisse par modalité (période, cartes, tableau, hors jour, lecture seule) | 3.31 | 187 |
| Rapprochement Mobile Money : relevé collé, concordance référence et montant, refus nommés (tableau), geste réservé, lecture seule, limites d'usage | 3.31 | 188 à 191 |
| Verrou de session : écran verrouillé, mot de passe erroné, déconnexion au dixième échec, journal, réglage du nombre d'échecs | chapitre 4, section 4.9 | 193, 194, 195 |
| Régime d'imposition validé : plus aucune mention « à confirmer » (texte du manuel, aide de l'écran, commentaire du domaine) | chapitre 3, section 3.19 | recapture de 79 à 83 et 186 |

Le sommaire, les figures et les renvois se renumérotent seuls ; le contrôle `controle-manuel.mjs` lit les trois inventaires (aucune capture nouvelle n'y est exigée, les deux écrans de caisse sont hors des inventaires M1 à M3).

## Mise à jour du 23/11/2026 (suite) : écrans d'accès, caisse, fenêtre

Code fusionné : écrans d'accès sans cadre bleu à icône en tête, bloc de saisie centré (marges 32 px extérieur, 64 px intérieur) ; « Rejoindre une clinique » sans la note du code de reprise ; « Mot de passe oublié » sans la note de simulation ; « État de caisse par modalité » sans la bannière « À confirmer par la Direction » ; poste ouvert à la taille de la zone de travail (F11 et la barre supérieure basculent toujours en plein écran).

| Changement | Manuels | Ce qui a été fait |
|---|---|---|
| Écrans d'accès recentrés, sans cadre bleu | administrateur (chapitres 2 et 6) et utilisateur (installation, connexion, verrou) | Recapture de toutes les figures : `capture_manuel_mere_test.dart` (mere-NN, 119 images), `capture_manuel_config_test.dart` (cfg-169 à 179, 187), `capture_manuel_test.dart` (utilisateur). Les recadrages sont revus à l'œil. |
| Note du code de reprise retirée de « Rejoindre une clinique » | administrateur 2.9, utilisateur « Rejoindre une clinique existante » | Repère 4 (`rej:aide-reprise`) et sa légende supprimés ; le champ « Code d'appairage ou de reprise » et la procédure de reprise restent (la reprise existe toujours). |
| Note de simulation de « Mot de passe oublié » | les deux | Nouvelle capture ; aucun texte ne la décrivait. |
| Bannière de l'état de caisse | administrateur 3.31 | Recapture (cfg-187). |
| Fenêtre à la taille de la zone de travail | les deux | Aucune phrase ne décrivait le plein écran au démarrage ; rien à retirer. |
| Régimes fiscaux et libellés TVA validés | administrateur 3.19 ; utilisateur vérifié | Aucune mention « à confirmer » ne les concerne. |
