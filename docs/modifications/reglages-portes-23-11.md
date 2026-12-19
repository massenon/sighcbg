# Décisions du 23/11/2026 reprises du projet d'origine : ce qui est porté ici

Source : `docs/prd/DECISIONS-2026-11-21.md`, section « Décisions du 23/11/2026 reprises du projet d'origine (MECeF et imprimante AX, satisfaction AV, inventaire AP, paramètres AO, identité AN, imagerie AM, clôture AG, import AF) ». Branche `tr-reg`. Le projet d'origine a été lu en lecture seule ; aucune donnée, aucun nom ni tarif de l'autre clinique n'a été copié (contrôle d'identité à 0).

Chaque ligne dit « déjà présent », « porté » ou « non porté (raison) ». Les identifiants techniques ne sont pas renommés : le droit de la décision AG `regler_circuit_cloture` est ici le geste réservé existant `cloture_circuit`.

## 1. AG, clôture annuelle

| Point | État |
|---|---|
| Droit du circuit de clôture : administrateur, DAF, comptable, Direction | **Porté** : `cloture_circuit` passe de (admin, DAF) à (admin, DAF, comptable, Direction). Le contrôle des rôles en dur compte désormais 3 sites de plus (motif daté dans le test). |
| Un comptable peut démarrer et clôturer seul | **Porté** par un geste réservé séparé `cloture_seul` (origine : le comptable ; une fiche de rôle le retire). Sans lui, la séparation « jamais celui qui a démarré » reste exigée (refus nommé). Écart daté avec Q2 du 17/11 (barrée dans `DECISIONS-Q1-42.md`) ; vecteur de la maquette adapté dans `cpc_exercice_test.dart`. |
| Liste propre des écritures d'inventaire en clôture | **Déjà présent** : geste `cloture_inventaire` (comptable, DAF). La décision dit « comptable et administrateur » par défaut ; la décision locale du 17/11 (point 7) donne comptable et DAF : **non modifié**, à arbitrer par la Direction. |
| Ouverture de l'exercice suivant à partir de décembre, réglable | **Déjà présent** (`exerciceOuvertureSuivantMois`, défaut 12). |
| « Inconnu » jamais zéro (ouverture d'un exercice précédent non clos sans à-nouveau) | **Déjà présent** (`CpcStatutOuverture.inconnue`). |
| Un droit par réglage (fichiers, lecture des scans, MECeF) | **Déjà présent** (`reglage_fichiers`, `reglage_ocr`, `reglage_mecef`). |
| Collection de réglages versionnés du circuit (listes de rôles par geste, version datée motivée) | **Non porté** : le circuit est ici un geste réservé unique plus `cloture_seul` ; les listes de rôles par étape du projet d'origine ne sont pas reprises. |
| Postes appairés : avertissement avant de démarrer | **Non porté** (le poste avertit déjà des pièces mises de côté ; l'état des fileuls vus de la mère n'est pas relié). |

## 2. AX, MECeF et imprimante de caisse

| Point | État |
|---|---|
| Droit propre de l'imprimante de caisse (administrateur, DAF) | **Porté** : geste `reglage_imprimante_caisse`, distinct de `reglage_mecef` ; les quatre paramètres de l'imprimante le déclarent. La carte de l'écran « Configuration fiscale » le lit. |
| Réglage jamais dans le passé | **Déjà présent** : le poste date toujours le réglage du jour. |
| Liaison inconnue à constater (USB ou Ethernet) | **Déjà présent sous une autre forme** : l'interface est semée vide, dite « à renseigner / à valider » ; pas de liste fermée USB-Ethernet. |
| État de la caisse, vente encaissée = montant payé positif, avoirs à part, « Non calculable » | **Porté** : `etatCaisseMecef` (domaine, testé) et carte « État de la caisse » au tableau de bord fiscal MECeF. |
| Mode démonstration activable et désactivable, non proposé désactivé | **Non porté** : le poste n'a aucun mode simulé (aucun adaptateur, aucun numéro simulé présenté comme fiscal, décision du 09/11) ; rien à activer. |

## 3. AF, import et catalogueTarifs

| Point | État |
|---|---|
| Référentiel produits importé par un fileul, validé en bloc par la mère | **Non porté** : lot à part (import fileul, validation en bloc, synchronisation). |
| Retrait de la collection `catalogueTarifs` | **Non porté** : 44 fichiers la citent (écran des tarifs, parité, vecteurs `cfb.json` et `consultation.json`, jeu livré, schéma SQL). Le code dit déjà qu'elle n'est plus qu'une projection de lecture (`tarifs_poste.dart`) ; le retrait doit être un lot propre avec régénération des vecteurs et du jeu. |
| Projection du jour à l'ouverture d'un écran | **Non porté** (une projection au démarrage existe ; pas à l'ouverture de chaque écran). |

## 4. AO, paramètres de clinique

| Point | État |
|---|---|
| Droit `regler_parametres_clinique` : administrateur, DAF, comptable, Direction | **Porté** : geste réservé ; les six paramètres (préavis de péremption, articles immobiles, bornes patients et assureurs) le déclarent. Le droit n'ouvre pas l'écran : le comptable et la Direction y accèdent selon leur droit d'écran. |
| Bornes : préavis 1 à 730, première tranche 1 à 365, seconde au plus 730 | **Porté à l'écriture** : `bornesStrictes` refuse hors bornes en le nommant (`hors_bornes`) ; la lecture retombait déjà sur la semence. La cohérence « seconde plus grande que la première » reste vérifiée à la lecture (la paire entière retombe sur la semence). |
| États à la date du jour | **Déjà présent** (lecture datée). |
| Balance âgée des patients à tranches distinctes de celles des assureurs | **Déjà présent** (clés distinctes) ; test ajouté. |

## 5. AN, identité commune et numéros par la mère

**Non porté** : une fiche par contenu pour budget, bien et couverture (conflit nommé) et numéros `BG-AAAA-NNN` / `IM-NNN` attribués par la mère avec traduction des références au pont. Chantier de synchronisation (banc requis) à planifier à part.

## 6. AP, inventaire

| Point | État |
|---|---|
| Case vide par défaut, un article non compté reste « non compté » | **Porté** : la case part vide ; vide = non compté (plus de stock théorique recopié ni de zéro). |
| Validation non bloquante avec articles non comptés, dite au résumé et au registre | **Porté** : note sous la feuille, message de validation, ligne du registre (déjà présent). |

## 7. AM, imagerie

| Point | État |
|---|---|
| Examen absent du catalogue refusé (`EXAMEN_INCONNU`) | **Porté** à l'ouverture d'une demande d'imagerie (écart daté au vecteur de la maquette). |
| Examen du catalogue sans tarif : se prescrit | **Non porté** : ici la prescription en consultation passe déjà, mais l'ouverture d'une demande avec facture refuse un examen sans tarif ; la séparer exige de défaire le couple demande-facture. |
| Article sans prix refusé à la composition en caisse manuelle et en pharmacie | **Non porté** : en conflit avec la décision locale du 16/11 (« le médecin prescrit toujours, ligne à valoriser, refus à l'encaissement ligne par ligne »). À arbitrer par la Direction. |

## 8. AV, satisfaction en ligne

| Point | État |
|---|---|
| Relais Laravel : enveloppe 16 Kio, commentaire 1 000 caractères | **Déjà présent**. |
| 10 réponses par adresse par 10 minutes | **Porté** (la fenêtre était d'une minute). |
| 200 liens ouverts au plus | **Porté** (`liens_ouverts_max`, refus nommé, un lien révoqué libère une place). |
| Révocation : réponse refusée `lien_revoque` un jour après, acceptée le jour même | **Porté** (la page et le modèle restent neutres). Test existant adapté. |
| Taux de satisfaction (notes 4 ou 5), recommandation (Oui, Plutôt oui), taux de réponse « non calculable » | Recommandation **déjà présente** ; taux de satisfaction et taux de réponse **portés** (domaine testé, cartes de l'écran). |
| Sept points de collecte réglés en base | **Porté en base seulement** : paramètre daté `qualite.pointsCollecteSatisfaction` (marqué « non branché »), l'écran de collecte ne le lit pas encore. Appréciation du personnel par catégorie : non porté. |
| Collecte activée dès qu'un lien existe | **Déjà présent de fait** : aucun interrupteur séparé, un lien publié et non révoqué ni expiré ouvre la collecte. |
| Page : exigence WebCrypto X25519 dite sans repli | **Non porté** : la page garde un repli en BigInt ; le supprimer est un choix de sécurité à confirmer. |
| Priorité : modération des commentaires | **Non porté** (aucune modération ici ; à faire en premier dans le lot suivant). |

## Vérifications

Domaine : tests ciblés et suite complète. Poste : tests ciblés (clôture M12, MECeF, inventaire, imagerie). Relais : `php artisan test --filter=SatisfactionEnLigne`. Cliquets : contrôle d'identité à 0, valeurs en dur, rôles en dur. La suite complète du poste (environ 25 minutes) n'a pas été relancée ; le banc de synchronisation n'a pas été relancé (aucune règle de protocole modifiée).
