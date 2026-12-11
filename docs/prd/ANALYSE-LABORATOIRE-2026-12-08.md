# Analyse du module Laboratoire & Banque de sang (08/12/2026)

Objet : confronter la « Spécification fonctionnelle des 15 écrans du module Laboratoire & Banque de sang » (Direction, 08/12/2026, avec ses deux écrans manquants et l'approfondissement du comparatif) à l'existant du poste et aux décisions datées, puis appliquer par priorité (P0 sécurité et qualité, P1 filtres avancés, P2 écrans et fonctions compatibles).

Lecteurs : la Direction (périmètre, priorités), le biologiste (bornes, seuils critiques, qualification des dons, compatibilité), le médecin chef (alertes au prescripteur), le pharmacien (réactifs en stock), le comptable (sous-traitance, coûts).

## Sources

| Source | Nature | Autorité |
|---|---|---|
| Spécification Laboratoire & Banque de sang (Direction, 08/12/2026), 219 lignes, lue entièrement | Demande de la Direction | Fait foi sauf contradiction avec une décision datée antérieure |
| `docs/prd/DECISIONS-2026-11-21.md` (décisions du 01/12 au 08/12/2026) | Arbitrages datés | **Font foi** en cas de conflit |
| `docs/prd/ANALYSE-HOSPITALISATION-BLOC-2026-12-08.md` | Analyse parallèle | Compatibilité ABO / Rh, surveillance transfusionnelle (réutilisées, pas de second circuit) |
| `docs/prd/ANALYSE-MATERNITE-2026-12-08.md` | Analyse parallèle | Demandes de la maternité, PTME |
| `docs/prd/ANALYSE-PHARMACIE-ACHATS-2026-12-08.md` | Analyse parallèle | PV de réactifs, FEFO, RG-02 / RG-03 |
| Code du poste : `apps/poste/lib/modules/m5/*` (20 fichiers, environ 7 400 lignes), domaine `packages/domaine/lib/src/labo/*` (16 fichiers, environ 3 500 lignes) | Existant mesuré | — |

## 0. Synthèse

- Le module existait déjà largement : registre des demandes, vues maternité et hospitalisation, salle de prélèvement, saisie avec **deux verrous** (validation technique puis biologique, séparation des rôles par capacité), **rectification versionnée** après validation biologique (motif obligatoire, version sortante conservée, prescripteur notifié), impression **réservée aux résultats rendus** et **réglés**, comparatif des seules mesures rendues avec variation, statistiques à cinq axes, catalogue, unités, valeurs de référence par lot de réactif et par sexe / âge (fiche analyse, 07/12), réactifs non visés bloqués (06/12, 07/12), banque de sang et donneurs (formes simples).
- Manquaient pour la sécurité : la ligne **« Femme enceinte »** des valeurs de référence, les **seuils critiques** et l'**alerte au prescripteur**, la **banque de sang** au sens de la spécification (statut de poche, quarantaine jusqu'aux quatre marqueurs, réservation avec compatibilité ABO / Rh bloquante, délivrance, destruction motivée, traçabilité donneur → poche → receveur), la **suspension** d'une analyse pour rupture de réactif.
- Appliqué le 08/12/2026 : tout le P0 ci-dessus, **les filtres avancés de 13 écrans sur 15** (le 14e, statistiques du laboratoire, les avait déjà ; le 15e, statistiques des réactifs, garde sa période — voir § 3), et en P2 : remise tracée, appel du patient en salle, ouverture de flacon et stabilité, délai moyen de rendu, onglet Transfusions des donneurs, filtres du comparatif.
- Restent : contrôle qualité interne et maintenance des automates, sous-traitance (deux écrans manquants), conversions d'unités, courbes, quelques actions de la spécification (§ 6).

## 1. Tableau par écran

| # | Écran (identifiant) | État avant | Après le 08/12 | Reste |
|---|---|---|---|---|
| 1 | Demandes d'analyses `m5-demandes` | PARTIEL : registre, état, catégorie, urgentes ; demande saisie bloquée par la caisse (06/12) | Filtres statut (attente de paiement, à prélever, en cours, validée), origine, urgence, période ; analyses suspendues absentes de la saisie | « Annuler / rembourser examen » : par le circuit existant de la caisse (avoir), pas de second geste au laboratoire |
| 2 | Demandes — maternité `m5-demandes-maternite` | PARTIEL : vue du registre, 4 cartes | Filtres statut du résultat, prescripteur, urgence, période | Type de bilan (CPN1, CPN3, urgence obstétricale, PTME) : la demande ne porte pas ce champ ; âge gestationnel en colonne ; « transmettre en salle de travail » |
| 3 | Demandes — hospitalisation `m5-demandes-hospitalisation` | PARTIEL : vue du registre | Filtres service, chambre / lit (séjour lié ou en cours), statut du tube, urgence vitale, période | Tournée de prélèvement, tube non conforme (hémolysé) avec nouveau prélèvement sans refacturation |
| 4 | Salle de prélèvement `m5-prelevement` | PARTIEL : prélèvement après règlement, transmission, bon d'analyse | Filtres statut de la file (en attente, appelé, prélevé), type de prélèvement, préleveur, urgence ; geste « Appeler le patient » (heure et agent tracés) | Étiquettes code-barres imprimées (voir § 2.3), refus de prélèvement motivé, décrément des consommables de prélèvement |
| 5 | Saisie des résultats `m5-resultats` | EXISTE : deux verrous, continuité, réactifs non visés bloqués, variation brutale signalée | Bornes au patient avec grossesse en cours ; badge « Critique bas / haut » à la saisie ; **notification critique** à la validation biologique ; filtres paillasse, statut de saisie, valeur critique, période, prescripteur (trois onglets) | Paillasse par automate, interfaçage (non applicable) |
| 6 | Fiche résultat de laboratoire `m5-resultat-fiche` (alias de `m5-resultats`) | EXISTE : compte rendu, rectification versionnée (erratum motivé, version initiale conservée) | Bornes au patient avec grossesse en cours sur la pièce imprimée | Envoi PDF par messagerie (hors périmètre de cette passe) |
| 7 | Comparatif des résultats `m5-resultats-comparatif` | EXISTE : seules les mesures rendues, variation à la mesure précédente, bornes de chaque époque | Filtres période (1, 3, 6 mois, 1 an, tout) et origine de la demande | Courbe, superposition de deux paramètres, différentiel de deux dates, annotation, filtre « valeurs pathologiques » |
| 8 | Impression des résultats `m5-impression-resultats` | EXISTE : seuls les résultats rendus, verrou de règlement | Filtres statut de remise, service, date de validation, paillasse ; colonne et geste « Marquer comme remis » (à qui, quand, par qui, une fois) | Impression groupée, SMS « résultats disponibles » (passerelle SMS existante, ADR-0009 : à brancher) |
| 9 | Catalogue des analyses `m5-catalogue` | EXISTE : catalogue, import (08/12) | Champs réalisation (sur place / sous-traitée), suspension pour rupture de réactif (motif obligatoire) ; analyse suspendue ABSENTE de la prescription, de l'accueil externe, de la demande d'examen du bloc et de la saisie d'une demande ; filtres sous-traitance et statut | Formules de calcul (clairance, LDL), coût de revient réactif par analyse, bilans groupés |
| 10 | Unités de mesure `m5-unites` | EXISTE | Champ système (conventionnel / SI), filtres système et statut | Règles de conversion ; refus d'archiver une unité liée (l'archivage existe, RG-14) |
| 11 | Valeurs de référence `m5-valeurs-reference` (+ fiche analyse de la Configuration) | EXISTE : par lot de réactif ; par sexe et âge depuis le 07/12 | Sexe « Femme enceinte » ; seuils critiques bas et haut (facultatifs, jamais semés) ; filtres sexe des lignes réglées, tranche d'âge, seuil critique saisi | « Dupliquer par tranche d'âge » |
| 12 | Réactifs & consommables `m5-reactifs` | EXISTE : stock, seuil, consommation ; réactifs non visés bloqués à la saisie | Geste « Déclarer l'ouverture du flacon » (stabilité en jours) ; colonne Flacon (fermé, ouvert, périmé — stabilité dépassée même si la boîte ne l'est pas) ; filtre statut du flacon | Perte / test raté (passe par la déclaration de perte du stock, M6), paillasse du réactif, demande de réapprovisionnement (bon de demande existant) |
| 13 | Statistiques des réactifs `m5-reactifs-stats` | EXISTE : consommation, période | — | Taux d'écart tests théoriques / résultats validés (le kit ne porte pas son nombre de tests théoriques) |
| 14 | Banque de sang `m5-banque-sang` | PARTIEL : poches, groupe, péremption, réservée oui / non | Réception (centre de transfusion : disponible ; don à la clinique : quarantaine, donneur obligatoire) ; qualification (4 marqueurs) et libération ; réservation avec **compatibilité ABO / Rh bloquante** (table de la transfusion) et verrouillage ; délivrance au service ; destruction motivée (statut) ; traçabilité au tiroir ; colonnes produit et statut ; filtres type de produit, statut, péremption proche | Impression de l'étiquette de poche |
| 15 | Donneurs & transfusions `m5-donneurs` | PARTIEL : registre, éligibilité, carte | Dépistage pré-don (4 marqueurs) sur la fiche ; statut sérologique ; poches issues du donneur ; onglet **Transfusions** (registre de la surveillance transfusionnelle, lu sans second circuit) ; filtres éligibilité, statut sérologique ; service, incident, période | Fiche d'incident d'hémovigilance : se déclare sur la surveillance transfusionnelle (M3) |
| 16 | Statistiques du laboratoire `m5-stats` | EXISTE : cinq axes (période, section, service, origine, sexe) | Délai moyen de rendu (validation biologique − prélèvement) en ligne de synthèse non cartée sous les quatre cartes | Taux de positivité, rapport épidémiologique (format non applicable, § 2.3) |
| M1 | Contrôle qualité interne & maintenance des automates | ABSENT | — | Écran à créer (grand), § 5 |
| M2 | Sous-traitance & examens externalisés | ABSENT (le champ « sous-traitée » existe désormais au catalogue) | — | Écran à créer (moyen à grand), § 5 |

## 2. Exigences : statut et confrontation aux décisions

### 2.1 DOCUMENTÉ (spécification du 08/12/2026), sans conflit

- Bloquer le prélèvement d'un externe non réglé : **existait** (`demReglee`, verrou visible et motivé).
- Séparation technicien / biologiste ; seule la validation biologique rend le résultat imprimable : **existait** (`validerBiologique`, `capacites`, impression sur les seuls résultats rendus).
- Toute modification après validation exige un motif et conserve la valeur initiale : **existait** (`rectifierResultat` : version sortante conservée, motif, notification « RÉSULTAT RECTIFIÉ »).
- Comparatif : seuls les résultats validés ; variation (−2,0 g/dl, −20 %) : **existait** (`mesuresRendues`, `variationEntre`).
- Normes « Femme enceinte » appliquées automatiquement à une patiente enceinte : **appliqué** (ligne `FE`, grossesse lue au dossier de grossesse à la date de la demande ; une demande peut la déclarer).
- Valeurs critiques : **appliqué** (seuils sur la ligne de référence, drapeau, notification critique).
- Banque de sang : compatibilité stricte et verrouillage de la poche réservée ; mise à disposition bloquée tant que VIH, VHB, VHC, syphilis ne sont pas « négatifs » : **appliqué**.
- Suspension d'une analyse pour rupture de réactif : **appliqué**, avec la règle « une commande interdite est absente, pas grisée » (CLAUDE.md, principe 2) au lieu de « grisée » (écart de vocabulaire, la règle du projet l'emporte).
- Stabilité après ouverture d'un réactif dépassée même si la boîte ne l'est pas : **appliqué** (statut du flacon « Périmé »).
- Délai moyen de rendu = validation biologique − validation du prélèvement : **appliqué** (`laboDelaiRenduMinutes`).

### 2.2 CONTRADICTIONS avec une décision datée (la décision l'emporte)

| Exigence de la spécification | Décision | Ce qui est fait |
|---|---|---|
| Remise « portail service » ; « Envoyer PDF par WhatsApp / Email » ; résultats « envoyés par canal numérique » | Pas d'Espace patient, pas de consultation de résultats par le patient, pas de portail (Direction, 07/12/2026) | Aucun portail ; la remise se trace au guichet ; l'envoi numérique au patient n'est pas construit. Le SMS « résultats disponibles » (sans résultat) reste une question (§ 7). |
| Normes « paramétrées » avec exemple « seuil d'anémie Hb < 11 g/dl » | Bornes de référence du laboratoire « à valider par le biologiste » ; aucune valeur biologique inventée présentée comme validée | Aucune borne ni seuil n'est semé ; l'exemple ne sert qu'aux essais. Une borne vide se dit « À valider par le biologiste ». |
| Tableaux de bord riches (statistiques, banque de sang) | Quatre cartes KPI au plus (01/12/2026) ; aucun nouveau bandeau | Délai de rendu en ligne de synthèse non cartée ; aucune carte ni bandeau ajouté ; les explications sont en aide de champ. |
| « Griser » l'examen suspendu | Une commande interdite est absente, pas grisée (CLAUDE.md, principe 2) | L'analyse suspendue disparaît des listes. |
| Annulation / remboursement d'examen au laboratoire | Une pièce émise ne se réécrit pas ; remboursement par avoir (caisse, 08/12/2026) | Pas de second geste au laboratoire : avoir à la caisse. |
| Banque de sang « activité fermée » (commentaires anciens du code) | Banque de sang activée pour cette installation (jeu de démonstration) ; fermeture réversible (`modulesActifs`) | Les écrans sont complétés ; la fermeture reste possible. |
| Notification d'alerte portant l'identité du patient | Une notification ne porte jamais de liste nominative (08/12/2026) | La notification critique porte la référence de la demande et le code patient, jamais le nom. |

### 2.3 NON APPLICABLE au contexte (motif)

| Exigence | Motif |
|---|---|
| Récupération automatique depuis les automates (HL7 / ASTM), « automate » comme filtre de saisie, point CQI « récupération auto HL7 » | Aucun interfaçage d'automate ni LIS n'est prévu (poste autonome hors ligne, ADR-0005) ; aucune liste d'automates n'existe. |
| Rapport épidémiologique au format SNIGS / DHIS2 | Aucun format d'échange national n'est spécifié ni fourni ; l'export du tableau (xlsx, CSV, PDF) existe. |
| Étiquettes « code-barres » lues par un lecteur | Aucun matériel de lecture n'est prévu ; l'identité patient–échantillon est portée par le code d'analyse unique NNNNN-AAAA et le bon d'analyse imprimé (`etiquetage.json`). Une étiquette imprimée sans lecteur reste possible (P2). |
| Sous-traitants nommés (laboratoires du secteur privé ou de référence cités en exemple) | Aucun nom réel de laboratoire dans le logiciel ; chaque clinique saisit ses partenaires. |
| Courbes de Levey-Jennings tracées depuis un automate | Dépend de l'écran CQI (absent) ; saisie manuelle possible quand il sera construit. |

### 2.4 PROPOSÉ (ajouts de l'analyse, à valider)

- Poche reçue d'un centre de transfusion : réputée qualifiée et disponible à la réception (le centre qualifie). **À valider par le biologiste.**
- Péremption proche d'une poche : paramètre daté `laboratoire.peremptionPocheAlerteJours`, graine 5 (chiffre de la spécification), **à confirmer par le biologiste**.
- Grossesse en cours : dossier de grossesse actif, DDR passée, DPA non dépassée, pas d'accouchement depuis ; au-delà de la DPA, rien n'est présumé (la demande peut déclarer la grossesse). **À valider par le biologiste et la sage-femme responsable.**
- Seuil critique cohérent : critique bas sous la borne basse, critique haut au-dessus de la borne haute (refus `SEUIL_CRITIQUE_INCOHERENT`).

## 3. Filtres avancés

| Écran | Présents avant | Ajoutés le 08/12 | À ajouter |
|---|---|---|---|
| Demandes d'analyses | État, catégorie, priorité | Statut (attente de paiement, à prélever, en cours d'analyse, validée), origine (externe, urgences, maternité, hospitalisation, consultation), urgence oui / non, période | — |
| Demandes — maternité | (aucun) | Statut du résultat, prescripteur (sage-femme / gynécologue), urgence, période | Type de bilan (le champ n'existe pas sur la demande) |
| Demandes — hospitalisation | (aucun) | Service hospitalier, chambre / lit, statut du tube, urgence vitale, période | — |
| Salle de prélèvement | (aucun) | Statut de la file, type de prélèvement (sanguin, urinaire, selles, vaginal / urétral, autre), préleveur, urgence | — |
| Saisie des résultats (3 onglets) | (aucun) | Paillasse, statut de saisie, valeur critique, période, prescripteur | Automate (non applicable) |
| Fiche résultat | Recherche du tableau | (même écran que la saisie) | — |
| Comparatif | Patient, examen, mesure | Période (1, 3, 6 mois, 1 an, tout), origine de la demande | Paillasse multi-sélection, paramètre précis, « valeurs pathologiques uniquement » |
| Impression des résultats | (aucun) | Statut de remise, service demandeur, date de validation, paillasse | — |
| Catalogue des analyses | Catégorie, échantillon | Sous-traitance, statut (actif / suspendu) | — |
| Unités de mesure | Domaine | Système, statut | — |
| Valeurs de référence | Section, examen, état | Sexe des lignes réglées (Femme enceinte comprise), tranche d'âge, seuil critique saisi | — |
| Réactifs & consommables | Catégorie, niveau de stock | Statut du flacon | Paillasse (le produit ne la porte pas) |
| Statistiques des réactifs | Période | — | Réactif / kit, paillasse |
| Banque de sang | Groupe, état | Type de produit, statut de la poche, péremption sous N jours | — |
| Donneurs & transfusions | Groupe, type de don | Éligibilité, statut sérologique ; onglet Transfusions : service, incident, période | — |
| Statistiques du laboratoire | Période, section, service, origine, sexe | — (déjà conformes) | — |

## 4. Nouveaux écrans et fonctionnalités

Taille : petit (moins d'une demi-journée, un fichier), moyen (un écran ou une règle avec ses vecteurs), grand (nouvelle collection, plusieurs écrans, synchronisation). Base : l'existant mesuré au § 1.

| Fonction | Priorité | Taille | État |
|---|---|---|---|
| Ligne « Femme enceinte », grossesse en cours | P0 | moyen | FAIT |
| Seuils critiques, drapeau, notification critique au prescripteur | P0 | moyen | FAIT |
| Banque de sang : réception, quarantaine, qualification, réservation ABO / Rh, délivrance, destruction, traçabilité | P0 | grand | FAIT |
| Suspension d'une analyse (rupture de réactif) absente de la prescription | P0 | petit | FAIT |
| Filtres avancés de 13 écrans | P1 | moyen | FAIT |
| Marquer comme remis, appel du patient, ouverture de flacon, délai de rendu, onglet Transfusions, filtres du comparatif | P2 | petit à moyen | FAIT |
| Sous-traitance & examens externalisés (bordereau, suivi, intégration du PDF, visa du biologiste, rapprochement facture) | P2 | grand (collection, écran, pièce jointe, écriture fournisseur) | RESTE |
| Contrôle qualité interne (Westgard, Levey-Jennings) et carnet des automates, blocage de la validation sur CQI rejeté | P2 | grand | RESTE |
| Tube non conforme : nouveau prélèvement sans refacturation, notification à Mon service | P2 | moyen | RESTE |
| Comparatif : courbe, deux paramètres, différentiel, annotation | P2 | moyen | RESTE |
| Conversions d'unités (g/dl ↔ g/l) avant courbe et variation | P2 | moyen (règle et vecteurs) | RESTE |
| Alerte immédiate au dossier Maternité (VIH positif, protéinurie positive) | P2 | moyen (règle de positivité par variable qualitative) | RESTE |
| Décrément des consommables de prélèvement à la validation du prélèvement | P2 | moyen (sortie de stock FEFO, RG-03) | RESTE |
| Taux d'écart tests théoriques / résultats validés | P2 | petit (champ « tests par kit ») | RESTE |
| Étiquette imprimée (patient, numéro de tube, heure) | P2 | petit | RESTE |
| Rappel de maintenance au démarrage de session | P2 | dépend du CQI | RESTE |

## 5. Les deux écrans manquants (spécification de cadrage)

1. **Contrôle qualité interne & maintenance des automates.** Saisie d'un point de contrôle (paramètre, niveau, lot du sérum, moyenne et écart-type du fabricant), règles de Westgard (±2 SD alerte, ±3 SD rejet), statut de la paillasse, journal des interventions. Le blocage de la validation biologique sur un CQI rejeté s'ajouterait au contrôle existant de `_validerBio` (même endroit que le blocage des réactifs non visés). Les cibles et écarts-types viennent du fabricant : rien n'est semé.
2. **Sous-traitance.** Le catalogue porte désormais « sous-traitée » ; il faut une collection des envois (statut à préparer, expédié, en cours, résultat reçu, clôturé), le bordereau imprimé, l'intégration du PDF reçu (GED existante) sous VISA du biologiste avant l'impression (même règle que la validation biologique), le rapprochement de la facture du sous-traitant (circuit des factures fournisseurs, M7).

## 6. Questions ouvertes (QUI tranche)

| # | Question | Qui tranche |
|---|---|---|
| Q1 | Les seuils critiques (valeurs paniques) par variable, sexe, âge, grossesse : lesquels saisir ? | Biologiste |
| Q2 | Les bornes « Femme enceinte » (Hb, plaquettes, etc.) : lesquelles ? | Biologiste |
| Q3 | Poche reçue d'un centre de transfusion : disponible à la réception, ou quarantaine aussi ? | Biologiste |
| Q4 | Péremption proche d'une poche : 5 jours (spécification) ou autre ? | Biologiste |
| Q5 | Une valeur critique doit-elle aussi être téléphonée et l'appel tracé (qui, à qui, quand) ? | Médecin chef et biologiste |
| Q6 | SMS « résultats disponibles » au patient (sans contenu médical) : compatible avec la décision du 07/12 ? | Direction |
| Q7 | Sous-traitance : quels partenaires, quel coût, quelle marge, quel compte fournisseur ? | Direction et comptable |
| Q8 | CQI : faut-il bloquer la validation biologique sur un contrôle rejeté (et qui lève le blocage) ? | Biologiste et Direction |
| Q9 | Tube non conforme : le nouveau prélèvement est-il toujours gratuit ? | Direction |
| Q10 | Décrément automatique des consommables de prélèvement : quelle quantité par tube ? | Pharmacien et biologiste |
| Q11 | Types de bilan de la maternité (CPN1, CPN3, PTME, urgence obstétricale) : à porter sur la demande ? | Sage-femme responsable et médecin chef |

## 7. Ce que cette passe ne fait pas

- Aucune valeur biologique n'est semée ; aucune table de compatibilité nouvelle (celle de la transfusion est réutilisée) ; aucun second registre des transfusions.
- Le mobile ne suit pas ces écrans (CLAUDE.md : le mobile ne suit pas encore les fermetures de modules).
- Non vérifié : la suite complète du poste (20 à 25 min, une fois par fusion), le banc de synchronisation des nouveaux champs (ils voyagent comme tout champ de fiche).

## 8. Corrections appliquées le 08/12/2026

- Domaine : `packages/domaine/lib/src/labo/labo_securite.dart` (classements, drapeau, grossesse, délai de rendu, banque de sang, flacon), `configuration/cfg_finitions.dart` (sexe `FE`, seuils critiques, refus `SEUIL_CRITIQUE_INCOHERENT`, `enceinte`), `labo/sang_regles.dart` (une poche en quarantaine, réservée, délivrée, transfusée ou détruite n'est pas disponible), paramètre `laboratoire.peremptionPocheAlerteJours`. Vecteurs : `test/vecteurs/labo_securite.json` ; essais : `test/labo_securite_test.dart`.
- Poste : `apps/poste/lib/modules/m5/labo_securite_poste.dart` (bornes au patient, valeurs critiques, notification, filtres, gestes de la banque de sang, remise, appel, flacon, registre des transfusions) ; écrans `dem_registre`, `dem_service`, `dem_prelevement`, `res_resultats`, `res_commun`, `res_impression`, `res_comparatif`, `res_stats`, `cat_catalogue`, `cat_unites`, `cat_valeurs`, `cat_reactifs`, `sang_banque`, `sang_donneurs` ; `cfg/cfg_fiches_catalogue.dart` (seuils critiques) ; prescription sans analyse suspendue : `m2/cs_commun.dart`, `m1/externe.dart`, `m3/bloc_demande_examen.dart` ; lien de la notification : `shell/centre_notifications.dart`. Essais : `apps/poste/test/m5_labo_specification_test.dart`.
