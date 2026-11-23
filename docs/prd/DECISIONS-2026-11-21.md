# Décisions de la Direction du 21/11/2026

Source : consignes écrites de la Direction à la session de travail. **Elles font foi.**

| # | Décision | Application |
|---|---|---|
| E1 | « Je valide toutes les décisions, plus de décision ouverte encore. » Toutes les décisions proposées jusqu'ici sont validées en l'état de leur proposition. | Les notes qui disaient « à confirmer par la Direction » pour une décision déjà proposée sont mises à jour (ex. question 65 de l'assistant : lecture des lits ouverte à l'aide-soignante, ambulancier refusé, comme décidé). Les VALEURS officielles (taux, comptes, tarifs, grilles) restent marquées « à valider » jusqu'à ce que l'écran de validation correspondant les confirme, avec auteur, date et motif : une décision ne remplace pas la trace d'une validation. |
| E2 | Aucun prix provisoire ne reste dans le jeu livré ni dans le code ; on peut tous les valider en lot. | Jeu livré sans prix ; « Valider les prix provisoires » (`docs/prd/DECISIONS-2026-11-21-VALIDATION-EN-LOT.md`). |
| E3 | Le régime de TVA de l'identité fiscale est un champ de sélection : exonéré, ou pas d'exonération (TVA incluse, taux lu du paramètre daté). | Écran « Paramètres fiscaux (IFU / RCCM) ». |
| E4 | Les bandeaux explicatifs des écrans « Activité des modules » et « Identité fiscale » sont supprimés ; les textes « non vérifié », « non testé » quittent le manuel ; la police du manuel est agrandie. | Code des deux écrans ; manuel administrateur. |
| E5 | L'administrateur système peut valider les taux fiscaux, l'AIB et les fiches d'aide de l'assistant ; l'auteur d'une fiche ne la valide jamais lui-même. | Gestes `fiscal_confirmer`, `fiches_aide_valider`. |

## Validations du 23/11/2026

| Sujet | Décision de la Direction |
|---|---|
| Régime de TVA | Libellés « Assujetti à la TVA » et « Exonéré de TVA » : VALIDÉS ; exonéré par défaut. |
| Régime d'imposition | Liste réel normal, réel simplifié, synthétique : VALIDÉE. |
| Verrou de session | 10 mots de passe erronés au verrou : déconnexion complète ; réglage unique synchronisé. |
| Caisse | Plusieurs versements, total exactement égal aux lignes cochées ; écran de réglage des modalités, état de caisse par jour et par modalité, rapprochement mobile money par référence : À FAIRE (agent `tr-caisse`). |

## Décisions du 23/11/2026 (mise à jour du logiciel, SMS)

| Réf. | Sujet | Décision de la Direction |
|---|---|---|
| BG 1 | Ancienneté maximale de la copie vérifiée avant migration ou import (`maj.ageMaxCopieHeures`) | 24 h |
| BG 2 | Écart de version de format toléré mère / fileul (`maj.ecartVersionTolere`) | Une version (défaut), portée à DEUX pendant un déploiement (voir BG 5) |
| BG 3 | Droit du parcours de mise à jour | Un seul droit `lancer_mise_a_jour` (administrateur, Directrice Administrative) |
| BG 4 | Lancement d'une migration de format | Explicite partout (le démarrage ne migre jamais seul) |
| BG 5 | Erreur 426 : mère non migrée / fileul neuf | Tolérer DEUX versions pendant le déploiement |
| BG 6 | Migration M002 (champs nuls retirés, noms archivés) | La garder |
| BG 7 | Export portable hors de la clinique | Jamais lisible sans la clé de la clinique |
| BG 8 | Fenêtre de mise à jour du logiciel | La nuit (arrêt maximal toléré : à donner) |
| BG 9 | Retour arrière visé | Moins de 30 minutes (valeur confirmée ; mesure sur le matériel de la clinique à faire) |
| BG 10 | Taille totale des scans | 20 Mo (déclaré, non mesuré) |
| BG 11 | Journal de mise à jour `maj/journal.jsonl` versé au journal d'audit au démarrage suivant | D'accord |
| BG 12 | Commandes du relais `relais:mise-a-jour` et `relais:relire-export --restaurer` | D'accord |
| BG 13 | Restauration de la clé | Au démarrage ET dans Paramètres système |
| BG 14 | Resynchronisation d'un fileul après import : finie après un tour complet de plus de 20 s suivi de l'écriture du magasin | D'accord |
| BG 15 | Contrôle planifié de la copie hors site avec alerte ; mise à jour guidée des fileuls depuis la mère | À planifier |
| BG 16 | Paramètres de la famille `clinique` : `maj.ageMaxCopieHeures` 24, `maj.retourArriereMinutes` 30, `maj.ecartVersionTolere` 1 (bornes 1–168, 5–480, 0–5) | D'accord |
| AU 1 | Envois SMS automatiques | Désactivés par défaut (la Direction a validé les heures, le consentement et les modèles, pas l'activation) |
| AU 3 | Rendez-vous pris tardivement | Les rappels peuvent partir À TOUT MOMENT : aucune restriction d'heure |
| SMS | Premier fournisseur de la recette sur site | Twilio |
| Recherche | Résultats de la recherche globale | Toute recherche (patient, personnel, fournisseur, compagnie d'assurance, facture, médicament, acte, certificat/attestation, résultat de laboratoire) atterrit sur la FICHE de l'élément, avec ses historiques ; fiches à créer si absentes |
| Notification | Son d'alerte | Accompagné d'une modale de notification, même écran verrouillé ; à la reprise, la modale s'affiche d'elle-même |

## Décisions du 23/11/2026 (factures à un tiers, équipe du Surveillant)

| Réf. | Sujet | Décision de la Direction |
|---|---|---|
| BE 1 | Droits des factures à un tiers | `emettre_facture_tiers` : administrateur, caissier, Directrice Administrative, comptable ; `corriger_facture_tiers` (avoir, lettrage) : administrateur, comptable, DAF. Le caissier propose et émet, il ne décide jamais de l'AIB. Gardé ainsi. |
| BE 2 | Montant dû et AIB | RÉGLAGE SYSTÈME à deux modes (net à payer = base + AIB, comme le moteur MECeF ; ou AIB soustrait du montant versé) : la clinique active celui qu'elle veut. Défaut d'attente à confirmer. |
| BE 4 | Patients par pièce | PLUSIEURS patients par pièce autorisés (facture mensuelle d'une entreprise) ; une prestation reste pour un seul tiers. |
| BE 6 | Écritures comptables de la facture à un tiers | Faire les écritures MAINTENANT (clients, produit, AIB) ; l'avoir de la facture à un tiers suit la même voie. À vérifier contre D4 (aucune écriture d'AIB subi). |
| BE 7 | Créance d'un tiers | Net moins lettrages, par tiers, tranches de la balance âgée en base (30 et 90 jours), échéance = date de la pièce + délai du tiers (sans délai : « non calculable ») ; un trop-perçu reste non lettré. Gardé. |
| BE 8 | Numéro FT-AAAA-nnnn | Rang PROVISOIRE attribué par le poste émetteur, puis rang DÉFINITIF donné par la mère. |
| BE 9 | Tiers de type assureur / factures mensuelles m9-* | FAIRE CONVERGER les deux circuits. |
| BE 11 | Caisse et part d'un tiers | Le tiers est facturé AVANT l'encaissement ; la caisse n'encaisse que la part du patient. |
| BE 12 | Avoirs | UNE SEULE collection d'avoirs (le registre MECeF `mecef-avoirs` la lit). |
| BF 1 | Équipe du Surveillant | Il OUVRE LA FICHE COMPLÈTE de l'agent, avec les champs de paie (salaire, CNSS, assurance, primes) masqués côté domaine. |
| BF 2 | Rattachement | Le Surveillant peut avoir PLUSIEURS services ; son équipe = les agents de ces services, sans lui-même ; sans fiche de personnel : refus nommé. |
| BF 3 | Droits du Surveillant | Ouvrir la fiche d'équipe, régler le planning personnalisé de son équipe ET le régime individuel ; valeurs d'attente : administrateur et DAF seulement. |

**Statut du portage de BE (23/11/2026, branche `tr-tie`) :** fait dans cette réplique (domaine, poste, synchronisation, droits, écran `m8-factures-tiers`, caisse, convergence avec M9) ; voir `docs/modifications/factures-tiers-23-11.md` pour le détail, les limites et les sept décisions encore à prendre (dont D4 pour le mode « AIB soustrait »).

## Décisions du 23/11/2026 reprises du projet d'origine (plan annuel AY, planning individuel AW, suite de BF)

Ces décisions viennent du flux de décisions du projet d'origine (la réplique les reprend à l'identique). Les fonctions correspondantes (plan annuel d'actions, planning personnalisé, équipe du Surveillant, factures à un tiers) ne sont PAS dans ce dépôt à ce jour : rien n'est codé ici, les décisions sont consignées pour le jour où elles seront portées.

| Réf. | Sujet | Décision |
|---|---|---|
| BF 4 | Rôles qui lisent déjà tout le personnel (administrateur, DAF, Direction) | Aucun périmètre d'équipe, pas de limite |
| BF 5 | Droit de planning sans lecture complète ni fiche d'équipe | Refusé (`FICHE_EQUIPE_RESERVEE`) |
| BF 6 | Valeur d'attente (salaire, catégorie, date d'embauche, CNSS) | Ni lue ni confirmée depuis la portée d'équipe (`VALEUR_ATTENTE_HORS_PORTEE`) |
| BF 7 | Vacations (poser, retirer, appliquer un modèle) | À convertir en geste réservé au lot DROITS |
| AY | Champs figés à l'adoption du plan | Contenu (libellé, axe, trimestres, responsable, budget prévu, ligne Budgets, indicateur, cible) figé par version datée ; suivi (état, pourcentage, réalisé, observations) libre |
| AY | Reconduire | Copie datée des actions non réalisées d'un exercice précédent, suivi remis à zéro, une fois par action, jamais vers un plan adopté |
| AY | Trimestres | Quatre trimestres de trois mois depuis le premier jour de l'exercice (civil) |
| AY | Alerte de retard | `plan.graceRetardJours`, défaut 0, bornes 0 à 90 (`regler_parametres_clinique`) |
| AY | Budget | Le réalisé est LU EN COMPTABILITÉ (le prévu se saisit sur l'action ; « non renseigné », jamais zéro) |
| AY | Signataires | Réglage daté (fonction par référence à un poste de l'organigramme, défaut DAF et Directeur Médical), titulaire lu à l'impression |
| AY | Axes et états d'avancement | Référentiels en base (9 axes, 3 états) ; écran d'édition À LIVRER |
| AY | Numéro PA-AAAA-NNN | Attribué par chaque poste (doublon possible hors ligne, comme les budgets) ; la maquette sème 12 actions, le poste aucune |
| AY 35 | Qui adopte | Direction et DAF |
| AW | Mode « remplace » | Exige les vacations ET le repos ; cycle, honoraire et périodicité non dits restent « non défini » |
| AW | Application d'un planning personnalisé | Vacations écrites VALIDÉES par celui qui applique |
| AW | Jour déjà occupé ou refusé par la grille | Jamais écrasé, dit et nommé, sans bloquer les autres jours |
| AW | Durée maximale d'application | 366 jours (un an) (`PERIODE_TROP_LONGUE`), date d'effet jamais passée |
| AW | Semaine lue en boucle, mois non | Accepté |
| AW | Valeurs d'attente du jeu de démonstration | Les quatre valeurs de tous les agents marquées « valeur d'attente » ; un agent créé sans valeur n'en porte aucune ; la confirmation exige un motif |
| AW | Synchronisation | Le planning personnalisé voyage entre postes ; les régimes individuels voyagent aussi (lot à part) |
