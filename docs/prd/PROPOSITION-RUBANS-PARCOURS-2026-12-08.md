# Proposition : rubans, méga-menus et écrans rangés par parcours (08/12/2026)

Statut : ~~PROPOSÉ~~ **ARBITRÉ par la Direction le 08/12/2026 (nuit)** : les 7 questions sont validées. Accueil du jour avec ses deux écrans, RH en 5, Administration en 2, Compta en 2, ordre des écrans appliqué tel quel. « Ce poste » passe dans « Réseau & Poste » : « Configuration Clinique » est donc coupée en DEUX méga-menus (Identité & organisation, Règles & paramètres) et non en trois.

Base : l'inventaire du poste du 08/12 (`docs/architecture/INVENTAIRE-RUBANS.md`), plus les décisions de la Direction du 08/12 au soir : 14 rubans, fusions, déplacements, nouveaux écrans.

Règles suivies :
- Chaque méga-menu liste ses écrans dans l'ordre où l'on travaille : d'abord le geste qui ouvre le parcours, puis les suivants, et à la fin les registres, les statistiques et le paramétrage.
- Aucun écran n'est retiré. Les droits ne changent pas, et aucun identifiant technique n'est renommé.
- (N) = nouvel écran déjà décidé le 08/12. **(P)** = nouvel écran proposé ici, à valider.

---

## 1. Accueil — parcours : arrivée → identification → rendez-vous / file → orientation

**Accueil du jour** (nouveau méga-menu proposé, en tête)
1. **(N, validé) Venues du jour** : tableau des patients arrivés aujourd'hui et de leur étape (arrivé, constantes, caisse, en consultation, en examen, sorti). Il ne fait que lire les données existantes.
2. **(N, validé) Tri à l'arrivée** : priorité d'une arrivée non programmée (urgence vitale, urgent, non urgent), avec orientation vers les urgences, la Maternité ou la file. Grille de tri « à valider par le médecin chef ».

**Patients & constantes**
1. Répertoire des patients
2. Patient externe
3. Constantes à l'accueil

**RDV, Visites & Consultations**
1. Registre des appels
2. Agenda
3. Rendez-vous & visites
4. File d'attente
5. Écran d'appel des patients
6. File par cabinet
7. Agenda du médecin
8. Consultations
9. Consultations & soins à domicile

**Hospitalisés et lits**
1. Plan des lits
2. Chambres & lits
3. Visites aux hospitalisés
4. Sorties d'hospitalisation
5. Sortie contre avis médical

**Courriers & orientation**
1. Courriers (départ / arrivée)
2. Répertoire des ambulances

**Tarification & information patient**
1. Référentiel tarifaire public
2. Fiche acte / prestation
3. Fiche analyse
4. Catalogue de l'imagerie
5. Natures de facture
6. Types de pièces certifiantes
7. Registre des certificats délivrés

## 2. Soins — parcours : dossier → consultation → prescription → suivi

**Patients & Dossier médical**
1. Répertoire des patients
2. Fiche patient
3. Patient externe
4. Constantes à l'accueil
5. Antécédents & allergies
6. Éléments médicaux
7. Fiches de référence
8. Fiches de contre-référence
9. Certificats & attestations
10. Fiche certificat / attestation
11. Documents numérisés
12. Plan de numérisation

**Consultations & prescriptions**
1. Dossiers de consultation
2. Fiche de consultation
3. Ordonnances & prescriptions (fusion décidée)
4. Salle de soins
5. Pathologies & morbidité

**Urgences & santé publique** (nouveau méga-menu, décidé le 08/12 dans la nuit)
1. (N) Urgences
2. (N) Maladies à déclaration obligatoire
3. (N) Vaccinations (tous âges)
4. (N) Suivi des maladies chroniques

**Spécialités**
1. Spécialités

**Médecine du travail**
1. Conventions de visites
2. Entreprises clientes et salariés
3. Visites de médecine du travail

## 3. Examens — parcours : demande → prélèvement ou acquisition → résultat → remise

**Laboratoire**
1. Demandes d'analyses
2. Demandes — hospitalisation
3. Demandes — maternité
4. Salle de prélèvement
5. (N) Analyses sous-traitées
6. (N) Contrôle qualité
7. Saisie des résultats
8. Fiche résultat de laboratoire
9. Comparatif des résultats
10. Impression des résultats
11. Banque de sang
12. Donneurs & transfusions
13. Réactifs & consommables
14. Catalogue des analyses
15. Unités de mesure
16. Valeurs de référence
17. Statistiques du laboratoire
18. Statistiques des réactifs

**Imagerie médicale**
1. Demandes d'imagerie médicale
2. Poste d'imagerie médicale
3. Tableau Échographie
4. Tableau Radiographie
5. Tableau Mammographie
6. Tableau Scanner
7. Tableau IRM
8. (N) Comptes rendus d'imagerie
9. Galerie des clichés

## 4. Hospitalisation — parcours : admission → séjour → bloc → sortie

**Hospitalisation & surveillance**
0. Mon service (poste de soins) — en tête (Direction, nuit du 08 au 09/12/2026, RD-N42)
1. Admissions (avec « en attente de lit », décidé)
1 bis. Mise en observation — juste après Admissions (Direction, nuit du 08 au 09/12/2026, RD-N42)
2. (N) Transmissions infirmières
3. Feuille de température
4. Fiche de surveillance
5. (N) Évaluations infirmières
6. Score de Glasgow
7. (N) Bilan hydrique & drains
8. Feuille de soins
9. Administration des traitements
10. Bons de pansement
11. Demande d'examen
12. Surveillance transfusionnelle
13. (N) Transferts entre services
14. Rapport médical

**Bloc opératoire & anesthésie**
1. Consultation pré-anesthésique
2. Programmation du bloc
3. Check-listes du bloc (3 temps OMS, décidé)
4. Comptes rendus d'anesthésie (onglet Salle de réveil, décidé)
5. Comptes rendus opératoires
6. Dossier opératoire

## 5. Maternité — parcours : grossesse → travail → naissance → post-partum

**Suivi & soins**
1. Dossier obstétrical
2. Suivi maternité
3. CPN & carte maternelle
4. Demande d'imagerie
5. Registre PTME
6. Hospitalisation maternité (grossesses pathologiques)
7. (N) Tableau de la salle de naissance
8. Partogramme
9. Accouchements
10. Dossier bébé & soins du nouveau-né
11. (N) Vaccination du nouveau-né
12. Suites de couches
13. Consultations post-natales (CPoN)
14. Planification familiale
15. Soins curatifs & urgences maternité

**Registres & comptes rendus**
1. Registre des naissances
2. Registre des décès
3. Registre SONUB / SONUC
4. Registre des avortements
5. Soins après avortement (SAA)
6. Comptes rendus de maternité

## 6. Logistique — parcours : besoin → achat → réception → stock → délivrance

**Achats & Fournisseurs** (passe en premier : la marchandise entre par l'achat)
1. Bons d'expression de besoins
2. Bons de commande
3. Bons de livraison
4. Réceptions & contrôles
5. PV de réception — consommables
6. PV de réception — réactifs
7. Écarts de livraison
8. (N) Retours fournisseurs
9. Factures fournisseurs
10. Fiche facture fournisseur
11. Fournisseurs
12. Fiche fournisseur

**Pharmacie & Stocks**
1. Tableau de bord stock
2. Stock gros (magasin)
3. Transferts gros → détail
3 bis. Mouvements de stock (Direction, nuit du 08 au 09/12/2026, RD-N42)
4. Stock détail (pharmacie)
5. (N) Demandes des services
6. Pharmacie interne — urgences
7. Pharmacie externe — voie orale
8. Dispensation
9. (N) Kits d'urgence
10. Lots & péremptions (FEFO)
11. (N) Rappels de lots
12. Alertes & seuils
13. Inventaires
14. Pertes, casses & rebuts
15. Étiquetage & emplacements
16. Suivi des ventes
17. Point du stock valorisé
18. Référentiel produits
19. Fiche médicament / produit
20. Importation Grand Stock

## 7. Caisse — parcours : facture → encaissement → clôture

**Facturation**
1. Tableau de bord facturation
2. Nouvelle facture
3. Factures
4. Fiche facture
5. Factures pro-forma
6. Factures à un tiers
7. Prises en charge du personnel
8. Factures d'avoir

**Encaissements & caisse**
1. Sessions de caisse (ouverture, billetage, clôture)
2. (N) File d'encaissement
3. Paiements
4. Reliquats
5. (N) Cautions & avances
6. Crédits patients (avoirs à rendre)
7. Remboursements & annulations
8. Bons de retour et remboursements
9. Opérations de caisse
10. État de caisse journalier
11. État de caisse par modalité
12. Rapprochement Paiements
13. Recettes par période
14. (N) Recettes par caissier
15. Paramètres de caisse

## 8. Compta — parcours : pièce → écriture → contrôle → état → clôture

**MECeF — Facture normalisée**
1. Tableau de bord fiscal
2. Factures normalisées
3. Transmission & réponses
4. Avoirs & annulations
5. Journal des transactions
6. (N) Rapprochement MECeF ↔ comptabilité
7. Boîtier de ce poste
8. Configuration fiscale

**Comptabilité courante** (proposition : on coupe « Comptabilité SYSCOHADA », 26 écrans, en deux)
1. Tableau de bord comptable
2. Dépenses journalières
3. Documents comptables numérisés
4. Écritures comptables
5. Journaux comptables
6. (N) Comptes de tiers & lettrage
7. Banques & rapprochements
8. Grand livre
9. Balance générale & âgée
10. Comptabilité analytique
11. Budgets
12. Immobilisations & amortissements
13. Acompte sur impôt (AIB)
14. Échéances fiscales & paiements
15. Plan comptable OHADA
16. Fiche compte comptable

**États & clôtures**
1. (N) Clôture mensuelle
2. Compte de résultat
3. Tableau des flux de trésorerie
4. Seuil de rentabilité
5. États financiers
6. (N) Export comptable
7. Exercices & clôtures
8. Bilan d'ouverture & à-nouveaux
9. Exercice de référence
10. Import de la liasse fiscale

## 9. Assurance — parcours : contrat → droits → prise en charge → facturation → paiement → recouvrement

**Assurances & Créances**
1. Tableau de bord assurances
2. Compagnies partenaires
3. Fiche compagnie d'assurance
4. Conventions & garanties
5. Assurés & cartes
6. (N) Accords préalables
7. Prises en charge
8. Factures mensuelles assureur
9. Facture mère assurance
10. Encaissements & ventilation des paiements assureurs
11. Rejets & contestations
12. Relances
13. Créances
14. Historique par assureur
15. (N) Extrait de compte assureur

**Assurance du personnel**
1. Assurance du personnel
2. Agents et ayants droit
3. Fiche agent et famille
4. Bons de prise en charge
5. Vérifier un bon

**Dotations & action sociale**
1. Fonds & donateurs
2. Dons & gratuités

## 10. RH — réarrangement proposé : 5 méga-menus au lieu de 4 (« Ressources humaines » en compte 23)

**Personnel & carrière** (« Affectations et carrière » y est intégré)
1. Tableau de bord RH
2. Fiches de poste
3. Personnel
4. Fiche employé
5. Contrats
6. Affectation de poste
7. Propositions à valider
8. Grille salariale
9. Évaluations
10. Sanctions
11. Prestataires externes

**Temps & présence**
1. Planning & gardes
2. Propositions de planning
3. Présences & absences
4. Congés
5. Ordres de mission
6. Statistiques de garde
7. Statistiques des permanences
8. Taux de présence par service

**Badges & vie au travail**
1. Badges du personnel
2. Planche d'impression des badges
2 bis. Modèles de badge (Direction, nuit du 08 au 09/12/2026, RD-N42)
3. Vérifier un badge
4. Événements du personnel
5. Frais de participation
6. Sécurité & entretien

**Personnel de soins**
1. Prescripteurs & exécutants de soins
2. Fiche prescripteur / exécutant

**Paie & Primes** (« Primes » y est déplacé)
1. Tableau de bord paie
2. Heures supplémentaires
3. Primes
4. Prêts & avances (fusion décidée)
5. Calcul de la paie
6. Validation de la paie
7. Bulletins de paie
8. Cotisations CNSS / ITS / VPS
9. Redevance ORTB

## 11. Administration — réarrangement proposé

**Direction & secrétariat** (vient de « Administration & Ambulance »)
1. Validations en attente
2. Notes de service
3. Réunions
4. Plan de travail annuel (PTA)
5. Événements & notifications
6. (N) Événements indésirables
7. Enquêtes & questionnaires
8. Satisfaction des patients

**Ambulance & parc technique**
1. Interventions ambulance
2. Parc technique & maintenance

**Gestion documentaire**
1. Bibliothèque documentaire
2. Workflow de validation
3. Archivage & conservation

**Rapports & Impression**
1. Bibliothèque des états
2. États de la Direction
3. Générateur de rapports
4. Historique des éditions

**Importation de données**
1. Importation de données

## 12. Système — réarrangement proposé de « Configuration Clinique » (21 écrans) en trois méga-menus

**Sécurité & Utilisateurs**
1. Utilisateurs
2. Rôles & permissions (RBAC)
3. Sécurité des utilisateurs
4. Sessions actives
5. Journal d'audit
6. Sauvegardes & restauration
7. Tâches planifiées

**Identité & organisation**
1. Identité & papier à en-tête (fusion décidée)
2. Organisation & organigramme
3. Paramètres fiscaux (IFU / RCCM)
4. Centres de coûts
5. Opérateurs GSM (Mobile Money)

**Règles & paramètres**
1. Règles métier versionnées
2. Paramètres comptables & obligations
3. Validations de l'AIB
4. Paramètres système
5. Activité des modules
6. Notifications
6 bis. Messagerie (SMTP) (Direction, nuit du 08 au 09/12/2026, RD-N42)
7. Rappels & messages
8. Fiches d'aide de l'assistant
9. Importation des types de pièces certifiantes
10. Sonorisation

**Ce poste**
1. Ce poste (mode fileul / mère)
2. Paramètres de ce poste
3. Synchronisation
4. Échanges entre postes (mode pair)
5. Export, import et mise à jour

**Importation de données** (non affichée sur la barre, inchangée)

## 13. Réseau & Poste (ex-« Poste mère »)

L'ordre ne change pas : Exploitation de la synchronisation · Sécurité et continuité · Liaison avec le relais · Relais en ligne · Plateforme locale · Cycle de vie.

Question : faut-il déplacer ici « Ce poste » (Système) pour regrouper tout ce qui concerne le poste ? Ce serait cohérent avec le nouveau nom du ruban.

## 14. Pilotage — parcours : vue d'ensemble → activité médicale → finances et ressources

**Pilotage & analyse**
1. Direction
2. Tableau de bord décisionnel
3. Statistiques de la Direction
4. Tableau de bord dynamique croisé
5. Statistiques des consultations
6. Statistiques des hospitalisations
7. Statistiques du bloc & anesthésie
8. Statistiques maternité & naissances
9. Statistiques des examens
10. Statistiques de l'imagerie médicale
11. Recettes & charges par groupe
12. Coût global de l'agent
13. Statistiques RH
14. (N) Statistiques des assurances
15. (N) Statistiques des dotations & action sociale
16. Administrateur

**Gestion & trésorerie**
1. Besoin en fonds de roulement
2. Coût à l'activité

**Tableaux de bord par poste** (rangés dans l'ordre du parcours patient)
1. Accueil
2. Caisse
3. Infirmier / Sage-femme
3 bis. Médecin (Direction, nuit du 08 au 09/12/2026, RD-N42)
4. Aide-soignante
5. Surveillant
6. Chirurgien
7. Anesthésiste
8. Responsable Bloc Opératoire
9. Responsable Maternité
10. Échographie
11. Responsable Radiologie
12. Biologiste médical
13. Pharmacie
14. Gestionnaire de stock
15. Comptabilité
16. Assistant Comptable
17. Responsable Assurance
18. Ressources humaines
19. Agent administratif
20. Assistant de Direction
21. Ambulance

---

## Écrans non placés par la première version (RD-N42), tranchés par la Direction (nuit du 08 au 09/12/2026)

Mon service en tête de « Hospitalisation & surveillance » ; Mise en observation juste après Admissions ; Mouvements de stock après « Transferts gros → détail » ; Modèles de badge après « Planche d'impression des badges » ; Messagerie (SMTP) dans Système › « Règles & paramètres » après Notifications ; tableau de bord « Médecin » après « Infirmier / Sage-femme ». « Mon espace » et « Mon compte » quittent les rubans et s'ouvrent par le menu du profil (avatar ou nom en haut à droite), qui existe.

## Questions à trancher (Direction)

1. Accueil : créer « Venues du jour » et « Tri à l'arrivée » (P) ?
2. RH : passer de 4 à 5 méga-menus, comme décrit au point 10 ?
3. Administration : couper « Administration & Ambulance » en « Direction & secrétariat » et « Ambulance & parc technique » ?
4. Compta : couper « Comptabilité SYSCOHADA » en « Comptabilité courante » et « États & clôtures » ?
5. Système : couper « Configuration Clinique » en trois (Identité & organisation, Règles & paramètres, Ce poste) ?
6. « Ce poste » : le laisser dans Système ou le passer dans « Réseau & Poste » ?
7. L'ordre des écrans par parcours, ruban par ruban : validé tel quel, ou avec corrections ?
