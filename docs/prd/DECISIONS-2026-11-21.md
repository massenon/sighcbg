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

## Décisions du 23/11/2026 reprises du projet d'origine (plan annuel AY, planning individuel AW, suite de BF)

Ces décisions viennent du flux de décisions du projet d'origine (la réplique les reprend à l'identique). Les fonctions correspondantes (plan annuel d'actions, planning personnalisé, équipe du Surveillant, factures à un tiers) ne sont PAS dans ce dépôt à ce jour : rien n'est codé ici, les décisions sont consignées pour le jour où elles seront portées. **Mise à jour du 23/11/2026 (branche `tr-pln`) : le planning personnalisé, l'équipe du Surveillant (BF 1 à 7) et les décisions AW sont PORTÉS** ; voir `docs/modifications/planning-equipe-surveillant-23-11.md`.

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

## Décisions du 23/11/2026 reprises du projet d'origine (MECeF et imprimante AX, satisfaction AV, inventaire AP, paramètres AO, identité AN, imagerie AM, clôture AG, import AF)

| Réf. | Sujet | Décision |
|---|---|---|
| AX | Imprimante de caisse | Droit propre de la fiche RBAC (administrateur, Directrice Administrative) ; liaison inconnue à constater (USB ou Ethernet) puis à régler ; un réglage ne s'insère pas dans le passé (date d'effet aujourd'hui ou à venir) |
| AX | État de la caisse | Vente encaissée = montant payé positif, comptée tant que sa facture n'est pas normalisée ; avoirs en attente à part ; montant inconnu = total « Non calculable » |
| AX | Mode démonstration MECeF | On peut l'activer et le désactiver ; désactivé, il n'est plus proposé |
| AV | Collecte de satisfaction en ligne | ACTIVÉE dès qu'un lien existe |
| AV | Taux | Satisfaction = notes 4 ou 5 sur les notes valides ; recommandation = « Oui » ou « Plutôt oui » ; taux de réponse « non calculable » tant que les passages à l'accueil ne sont pas comptés |
| AV | Limites techniques | 10 réponses par adresse par 10 minutes, enveloppe 16 Kio, commentaire de 1 000 caractères, 200 liens ouverts au plus |
| AV | Sept points de collecte | Accueil, consultation, laboratoire, pharmacie, maternité, hospitalisation, sortie, réglés en base ; appréciation du personnel par catégorie à porter |
| AV | Navigateurs anciens | La page exige WebCrypto X25519 et le dit sinon, sans repli |
| AV | Révocation d'un lien | Réponse refusée (`lien_revoque`) si reçue un jour après la révocation, acceptée le jour même |
| AV | Priorité hors lot | 1) modération des commentaires (puis kiosque hors ligne, langues, alertes SMS) |
| AP | Inventaire | La case d'une ligne part VIDE (un article non compté reste « non compté ») ; validation avec articles non comptés non bloquante, dite au résumé et au registre |
| AO | `regler_parametres_clinique` | Administrateur, DAF, COMPTABLE et DIRECTION ; bornes : préavis 1–730 jours, première tranche 1–365, seconde plus grande et au plus 730 ; les états lisent le préavis à la date du jour ; balance âgée des patients : tranches DISTINCTES de celles des assureurs |
| AN | Identité commune par le contenu | Même budget, bien ou couverture écrit sur deux postes = une fiche ; montants différents : première valeur gardée, conflit nommé |
| AN | Numéros BG-AAAA-NNN et IM-NNN | Attribués par la MÈRE ; lot de traduction des références au passage du pont à faire |
| AM | Imagerie | Examen absent du catalogue : refusé (`EXAMEN_INCONNU`) ; examen du catalogue sans tarif : se prescrit ; article sans prix refusé à la composition en caisse manuelle et pharmacie |
| AG | Circuit de clôture annuelle | Droit `regler_circuit_cloture` : administrateur, DAF, comptable, Direction ; la mère seule écrit, version datée motivée |
| AG | Comptable | Un comptable PEUT démarrer et clôturer seul |
| AG | Écritures d'inventaire en clôture | Réglage à liste propre (défaut comptable et administrateur) |
| AG | Exercice suivant | S'ouvre à partir de décembre (réglable) ; le serveur alerte, le poste ouvre |
| AG | Postes appairés | Saisie manuelle d'inventaire acceptée en clôture (rôle de l'auteur contrôlé sur son poste) |
| AG | Réglages « administrateur et DAF » (fichiers, lecture des scans, MECeF) | Un droit PAR RÉGLAGE |
| AG | Ouverture « inconnue » | Un exercice précédent clos sans à-nouveau affiche « Inconnu », jamais zéro |
| AF | Référentiel produits importé par un fileul | Peut venir du fileul ; la mère valide EN BLOC (pas un par un) |
| AF | Collection `catalogueTarifs` | À retirer dans un lot propre |
| AF | Changement de jour sans tâche de minuit | Projection à l'ouverture d'un écran |
| AF | Première analyse d'un article sans prestation de prix | Garder le poste ainsi (l'accepte) |
| Portage | Fonctions du projet d'origine | PORTER dans cette réplique : factures à un tiers (BE), planning personnalisé et équipe du Surveillant (AW, BF), plan annuel (AY), puis les réglages ci-dessus ; ordre : factures à un tiers, planning/Surveillant, plan annuel |

## Décisions du 23/11/2026 reprises du projet d'origine (AC, AD, AB, W, U, T, S, R, AE, AF)

| Réf. | Sujet | Décision |
|---|---|---|
| AF | Prix d'achat du référentiel produits importé par un fileul | Peut venir du fileul ; la mère valide EN BLOC (déjà noté) |
| AC | Seuils d'acceptation de l'assistant déterministe (vraies questions) | Bonne intention ≥ 90 %, mauvaise intention répondue ≤ 2 %, zéro réponse inventée, 100 % des écritures et avis médicaux refusés |
| AC | Dernière visite d'un patient | La plus récente des dates de consultation, d'admission et de facture |
| AC | Stock à une date passée | Lancer un LOT d'INSTANTANÉ DATÉ du stock (d'ici là : « non calculable » `NON_CALCULABLE_HISTORIQUE`) |
| AC | Paie dans l'assistant | Aucune intention de paie en version 1 (`INTENTION_INCONNUE`) |
| AC | Questions réelles | Cinq par rôle (réception, caisse, pharmacie, stock, comptabilité, laboratoire, Direction) avec fautes et abréviations, en plus des cent de l'annexe |
| AD | Une demande par ligne pour les prix | La demande d'import vérifiée est rejouée ligne à ligne par la mère sous le rôle de l'auteur |
| AD | Le « Oui » d'un fileul | Vaut proposition, même de la Direction (la décision revient à la DAF ou à la Direction sur la mère) ; la Direction peut aussi VALIDER À DISTANCE par une décision signée appliquée par la mère (à confirmer) |
| AD | Garanties | Écrites chez le fileul ET demandées, versions lues à la date de la pièce |
| AD | Facture sous une couverture | Tenir un HORODATAGE DE CRÉATION sur les factures |
| AD | Courriers | Gardé tel quel (droits d'origine de l'administration) |
| AD | Budget d'un exercice clos | L'écran « Budgets » refuse aussi la saisie manuelle |
| AB | Stock détail initial et bon de transfert | C'est le GESTIONNAIRE DE STOCK qui les fait (depuis son poste, y compris un fileul), synchronisés vers la mère et les autres fileuls (exception à « réservé à la mère » : contrôle contre le double comptage au rejeu) |
| AB | Régularisation d'un comptage importé | L'import crée une feuille « à régulariser » sans toucher au stock ; la régularisation est un geste humain (droit d'éditer « Inventaires ») |
| AB | Fiche de consultation de la vue unifiée | Lecture = le DOSSIER de consultation qui renvoie à l'écran « Fiche de consultation » |
| AB | Remplacement d'un fichier | L'ancienne pièce est RETIRÉE, l'historique est listé, pas de lecture de l'ancienne version |
| W 1 | « Le même fichier » | Identité de CONTENU normalisé (SHA-256 du jeu et de ses lignes) |
| W 2-7 | Idempotence des imports | Fichier presque identique = autre lot (`DOUBLON_MAGASIN`) ; identité retenue tant que des fiches du lot existent ; même fichier du même fileul : permis si le lot précédent est défait sinon `LOT_DEJA_IMPORTE` ; refus de la mère rejoué à l'analyse ; adoption sous une autre série avec rebase ; identifiants de fiches `IMP` + 20 premiers caractères de l'identité (suffixe T<n>) |
| AE | Grille imprimée | Comparaison de STRUCTURE (pas pixel à pixel) |
| U 1 | Conservation de l'historique de synchronisation | 90 jours (bornes 30 et 365) |
| U 2 | Intervalle entre deux relevés | 10 minutes (bornes 1 et 60) |
| U 3 | Fileul « en retard » / « silencieux » | 30 minutes / 240 minutes, ou plus de 500 opérations de retard de journal |
| U 4 | Mère « en retard » / « silencieuse » | 2 minutes / 5 minutes ; l'alerte de battement lit le réglage en base |
| U 5 | Mobile « en retard » / « silencieux » | 12 h / 48 h |
| U 6 | Boîte qui grossit | 200 enveloppes non relevées |
| U 7-8 | Publication des fileuls | La mère publie leur état ; nom du poste = étiquette d'appairage (40 caractères, jamais un identifiant de dossier), avec consigne |
| U 9 | Version du protocole | La mère PUBLIE un numéro de version |
| U 10 | Accès du panneau du relais | Réservé aux comptes `superadmin` |
| U 11 | Fileul « jamais vu » | Alerte après 1 jour sans premier contact (corrigé le 23/11/2026 : 3 jours était trop) |
| U 12 | Écran « Synchronisation » | À PORTER AU POSTE (la mère a déjà les compteurs) |
| T | Lecture OCR | ACTIVÉE d'office dès qu'un moteur est installé ; moteur LOCAL installé avec le poste ; texte conservé sans limite ; relance par qui peut écrire sur l'écran de la pièce ; texte lu d'une zone 2 voyage vers tous les fileuls (seul l'affichage est de zone) ; trois scans d'essai (dossier propre au poste, hors dépôt) |
| S | Fichiers | Même clé que le magasin (une seule clé à sauvegarder) ; pas de transit par le relais en ligne ; PDF ouvert dans l'application du système depuis une copie temporaire en clair (effacée après dix minutes) ; rôle de la zone déclaré par le poste ; le poste mère et son service partagent le dossier des fichiers |
| R 1 | Grand Stock importé par un fileul | Le gestionnaire de stock peut créer et importer le stock initial (c'est son rôle) ; synchronisation automatique vers les autres postes (à rapprocher de AB ci-dessus) |
| R 2, 8, 9 | Sorties sur lot en attente, deux fileuls, annulation | Sortie déjà faite sur lot refusé : article chez le fileul seul, « Refusée par la mère », restitution partielle ; même inventaire adopté, cellule qui change refusée `DOUBLON_MAGASIN` ; annulation permise tant que la mère n'a pas statué, refusée après (`MOUVEMENT_POSTERIEUR` pour le Grand Stock) |

## Confirmations du 23/11/2026 (soir)

| Sujet | Décision |
|---|---|
| Stock initial par un fileul (AB, R 1) | CONFIRMÉ : le gestionnaire de stock crée et importe le stock initial depuis son poste, synchronisé automatiquement vers la mère et les autres fileuls ; contrôle contre le double comptage au rejeu du journal ; R 2 reste valable (sortie sur lot refusé : « Refusée par la mère », article chez le fileul seul) |
| Validation à distance par la Direction (AD) | CONFIRMÉ : décision signée appliquée par la mère |
| Moteur OCR (T) | TESSERACT, embarqué dans l'installateur, activé d'office |
| Écran « Synchronisation » (U 12) | Au poste, côté MÈRE comme côté FILEUL |
| Version du protocole (U 9) | La mère la publie : OUI |
| Alerte d'un fileul « jamais vu » (U 11) | UN JOUR (et non trois) |
| Instantané daté du stock (AC), horodatage de création des factures (AD) | À faire |
| Retrait de `catalogueTarifs` (AF) | EN SUSPENS : la Direction demande pourquoi le retirer ; rien n'est retiré tant qu'elle n'a pas tranché |

## Décisions du 23/11/2026 (suite : Q, P, S, R, arbitrages, caisse par sessions)

| Réf. | Sujet | Décision |
|---|---|---|
| Q | Seuils d'alerte de variation du laboratoire | Jugés au seuil validé en vigueur à la date de la VALIDATION BIOLOGIQUE (jamais en arrière) ; seuil relatif non évalué si la valeur précédente est nulle (seul l'absolu l'est) ; l'alerte se voit du médecin au comparatif ; les seuils ne sont pas au centre « Validations en attente » (geste propre Enregistré puis Validé, motif obligatoire) |
| P | Import de résultats par un fileul | La mère confirme seulement si elle écrit EXACTEMENT les mêmes lignes (`RESULTAT_DIFFERENT`) ; fiche utilisée par un acte émis non archivée si la mère refuse ; annulation du lot chez le fileul permise tant que la mère n'a pas statué ; jeu restreint de configuration : ÉTENDRE AU PERSONNEL (les lignes voyagent dans la demande : droit paie exigé de l'auteur, refus nommé sinon) |
| S, R | Fichiers, Grand Stock | Confirmés (voir tableaux précédents) |
| AM | Article sans prix | REFUSÉ À LA COMPOSITION (remplace la décision locale du 16/11 « prix à valoriser ») |
| AG | Écritures d'inventaire en clôture | Piloté par le RBAC : défaut comptable et DAF, l'administrateur peut l'ajouter par la fiche de rôle |
| Caisse | Sessions de caisse (vacations) | À IMPLÉMENTER après analyse de l'existant : ouverture obligatoire avec fond de caisse et billetage, comparaison au solde de clôture précédent, une seule session active par caissier et poste, facturation/encaissement verrouillés sans session OUVERTE, rattachement de chaque reçu à la session, clôture avec montant théorique / réel / écart et brouillard de caisse par mode et par catégorie, statuts OUVERTE / EN_ATTENTE_VALIDATION / CLOTUREE |
| Caisse | Reliquats et remboursements | Reliquat de caisse (report de fond), reliquat patient (avoir) rattaché au dossier du patient et non au caissier, remboursement avec bon d'avoir ou de retour validé et lien obligatoire avec le reçu d'origine, alimentation de caisse (mouvement interne), file « Remboursements à effectuer » à l'ouverture, alerte de liquidité |
| Règles métier | Stock, audit, retours, remises | Disponibilité vérifiée en temps réel avec alerte au seuil minimal ; sortie FEFO ; circuit de retour avec réintégration contrôlée et avoir tracé en caisse ; calcul de la part assurance et du reste à charge, remises exceptionnelles soumises à autorisation ; journalisation (utilisateur, horodatage, motif) de chaque facture, encaissement, annulation, modification de stock |
