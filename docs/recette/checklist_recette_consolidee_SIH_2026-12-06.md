# Cahier de Recette Consolidé — Logiciel de Gestion Hospitalière (CBG et autre installation)

**Périmètre :** Transversal, MECeF/DGI, Caisse M8, Assurances M9, Comptabilité SYSCOHADA, Pharmacie & Stocks (RG-02), Achats & Fournisseurs, Ressources Humaines & M10.

**Règles transversales verrouillées :**
- Isolation mono-clinique stricte (aucune mention de autre installation dans CBG et inversement).
- Normalisation MECeF sur le montant brut total avec groupes de taxes `[A]`/`[B]`/`[E]`.
- Exclusion stricte du chèque et du virement pour les paiements patients au guichet.
- Règle RG-02 en pharmacie : vente/cession au prix d'achat (PAMP), zéro marge.
- Taux AIB toujours saisis manuellement (aucun barème 1 % ou 5 % codé en dur) ; comptes `411110`, `706000`, `651100` conservés.

---

## 0. Transversal & Sécurité

| ID | Fonctionnalité / Écran | Scénario de test | Résultat attendu | Criticité | CBG | autre installation | Observations |
| :--- | :--- | :--- | :--- | :---: | :---: | :---: | :--- |
| **T-01** | Isolation mono-clinique (CBG / autre installation) | Vérifier en-têtes, tickets PDF, badges, états financiers et exports sur CBG puis autre installation | Zéro mention d'une clinique dans l'autre (nom, IFU, RCCM, NIM, slogan). Contrôle d'identité à 0 | Critique | [ ] OK / [ ] KO | [ ] OK / [ ] KO | |
| **T-02** | Absence de valeurs codées en dur | Inspecter code et écrans (taux AIB, NIM, tarifs, données fictives) | Aucune valeur inventée ni taux AIB 1%/5% figé en dur | Critique | [ ] OK / [ ] KO | [ ] OK / [ ] KO | |
| **T-03** | Paramètres réglables en attente Direction/Comptable | Vérifier l'écran Paramètres (plafond perte, dépôt obligatoire, normalisation régularisation, comptes trésorerie) | Les 4 paramètres sont exposés et modifiables sans recompiler | Majeur | [ ] OK / [ ] KO | [ ] OK / [ ] KO | |

## 1. MECeF & Fiscalité

| ID | Fonctionnalité / Écran | Scénario de test | Résultat attendu | Criticité | CBG | autre installation | Observations |
| :--- | :--- | :--- | :--- | :---: | :---: | :---: | :--- |
| **MECEF-01** | Normalisation sur montant brut total | Valider une facture de 29 700 FCFA avec 80% assurance (Part assuré 5 940 FCFA) | L'API e-MCF reçoit 29 700 FCFA (brut total), jamais la seule part patient | Critique | [ ] OK / [ ] KO | [ ] OK / [ ] KO | |
| **MECEF-02** | Groupes de taxes [A] / [B] / [E] | Facturer des actes exonérés [A] et taxables 18% [B] sur un même ticket | Chaque ligne porte son code taxe et le récapitulatif DGI correspond aux lignes | Critique | [ ] OK / [ ] KO | [ ] OK / [ ] KO | |
| **MECEF-03** | Avoirs (FA) réellement transmis à la DGI | Annuler totalement ou partiellement une facture normalisée FV | Génération d'une facture d'avoir FA transmise à l'API DGI avec référence du Code MECeF d'origine | Critique | [ ] OK / [ ] KO | [ ] OK / [ ] KO | |
| **MECEF-04** | Ticket PDF 80 mm conforme & Enregistrer sous | Télécharger et imprimer le ticket depuis la fiche facture et la ligne du tableau | Ouvre 'Enregistrer sous' sur Téléchargements ; affiche montant en lettres, bloc MECeF et cadre Part Assureur/Assuré | Critique | [ ] OK / [ ] KO | [ ] OK / [ ] KO | |
| **MECEF-05** | Écran Transmission & Inspecteur JSON sécurisé | Inspecter le payload requête/réponse DGI et tester la relance file d'attente | Payload lisible mais le Token JWT DGI est strictement masqué (***) | Critique | [ ] OK / [ ] KO | [ ] OK / [ ] KO | |
| **MECEF-06** | Journal des transactions inaltérable | Tenter de modifier ou supprimer une ligne dans le journal fiscal | Aucune action d'édition/suppression ; horodatage complet de chaque validation et réimpression | Majeur | [ ] OK / [ ] KO | [ ] OK / [ ] KO | |
| **MECEF-07** | Boîtier de ce poste & Config à onglets | Tester le ping e-MCF du poste et vérifier la config par onglets (Identité, API, Groupes de taxes) | NIM et compteurs FV/FA remontent correctement sans donnée de démonstration | Majeur | [ ] OK / [ ] KO | [ ] OK / [ ] KO | |

## 2. Caisse M8

| ID | Fonctionnalité / Écran | Scénario de test | Résultat attendu | Criticité | CBG | autre installation | Observations |
| :--- | :--- | :--- | :--- | :---: | :---: | :---: | :--- |
| **M8-01** | Exclusion Chèque, Virement et remises résiduelles | Ouvrir Nouvelle facture pour un patient (assuré ou particulier) | Chèque, Virement et anciens champs remise absents (uniquement Espèces, MTN, Moov, Celtis, TPE, Crédit patient) | Critique | [ ] OK / [ ] KO | [ ] OK / [ ] KO | |
| **M8-02** | Paiement fractionné (multi-modes sur 1 facture) | Encaisser une même facture moitié en Espèces, moitié via MTN MoMo | Création de 2 lignes distinctes dans Paiements ; facture soldée | Critique | [ ] OK / [ ] KO | [ ] OK / [ ] KO | |
| **M8-03** | Mode Client libre (sans dossier patient) | Valider une vente en Client libre et tenter un paiement partiel ou crédit | Reliquat et crédit patient bloqués (100% comptant exigé) ; libellé neutre sans mention 'code autre installation' | Critique | [ ] OK / [ ] KO | [ ] OK / [ ] KO | |
| **M8-04** | Alerte 'Débiteur' dès sélection patient | Sélectionner en Nouvelle facture un patient ayant une facture de régularisation impayée | Bandeau d'alerte visuel immédiat affichant le montant dû avant validation | Majeur | [ ] OK / [ ] KO | [ ] OK / [ ] KO | |
| **M8-05** | Filtres avancés, Service déduit & Caissier | Filtrer Factures par service (Labo, Imagerie, Pharmacie...) et par caissier (y compris anciens paiements) | Service déduit automatiquement ; anciens paiements affichent 'Non renseigné' ; totaux recalculés en direct | Majeur | [ ] OK / [ ] KO | [ ] OK / [ ] KO | |
| **M8-06** | Pro-forma convertible & Sessions / Billetage | Convertir une pro-forma en facture définitive ; clôturer une session avec billetage | Conversion en 1 clic sans double saisie ; calcul exact de l'écart de caisse au billetage | Majeur | [ ] OK / [ ] KO | [ ] OK / [ ] KO | |
| **M8-07** | Rapprochement Paiements & Import CSV | Importer un fichier CSV (MTN, Moov, Celtis ou TPE) et lancer le pointage | Transactions pointées automatiquement par montant/référence et écarts isolés | Majeur | [ ] OK / [ ] KO | [ ] OK / [ ] KO | |

## 3. Assurances M9

| ID | Fonctionnalité / Écran | Scénario de test | Résultat attendu | Criticité | CBG | autre installation | Observations |
| :--- | :--- | :--- | :--- | :---: | :---: | :---: | :--- |
| **M9-01** | Fiche compagnie & sauvegarde IFU | Créer et modifier une compagnie d'assurance en renseignant IFU, RCCM et délais | L'IFU et toutes les informations fiscales sont enregistrés et réaffichés sans perte | Critique | [ ] OK / [ ] KO | [ ] OK / [ ] KO | |
| **M9-02** | Cascade des taux & Historique changements | Facturer actes/hospitalisation/services à taux différents ; changer l'assurance d'un patient | Priorité Acte > Famille > Hospitalisation > Service > Défaut ; ancien contrat clôturé sans altérer l'historique | Critique | [ ] OK / [ ] KO | [ ] OK / [ ] KO | |
| **M9-03** | Double assurance (Factures séparées Rang 1 & Rang 2) | Valider un passage pour un patient ayant Rang 1 (70%) et Rang 2 (80% sur TM) | Génère 2 factures distinctes : Facture 2 prend bien pour base le ticket modérateur de Facture 1 | Critique | [ ] OK / [ ] KO | [ ] OK / [ ] KO | |
| **M9-04** | Ayant droit externe sur carte assurance parent | Facturer un enfant/conjoint rattaché à la police d'assurance externe de son parent | Ticket MECeF normalisé sur le brut ; affiche titulaire carte + ayant droit ; bascule dans bordereau compagnie | Majeur | [ ] OK / [ ] KO | [ ] OK / [ ] KO | |
| **M9-05** | Relevé récapitulatif des créances (ex-Facture mère) | Générer et imprimer le relevé mensuel d'une compagnie d'assurance | Document non normalisé listant le Code MECeF de chaque facture individuelle et le net à payer | Critique | [ ] OK / [ ] KO | [ ] OK / [ ] KO | |
| **M9-06** | Recouvrement 5 étapes & Règlement assureur | Passer un bordereau de Brouillon à Déposée (avec accusé), puis enregistrer un règlement | Modes Virement, Chèque, Espèces, Mobile Money disponibles pour l'assureur | Majeur | [ ] OK / [ ] KO | [ ] OK / [ ] KO | |
| **M9-07** | Lettrage & 3 issues des rejets (avec fichier joint) | Saisir un règlement partiel, qualifier le rejet et tester Recours, Report patient et Perte | Accordé + Rejeté = Bordereau ; Recours accepte un vrai fichier PDF/Image ; Report active pastille Débiteur ; Perte écrit sur 651100 | Critique | [ ] OK / [ ] KO | [ ] OK / [ ] KO | |
| **M9-08** | Reste dû réel & Balance âgée sur lettrage | Vérifier le tableau de bord Assurances et la balance âgée après lettrage d'un rejet | Reste dû déduit les rejets clôturés ; balance âgée recalculée sur les lignes non lettrées | Majeur | [ ] OK / [ ] KO | [ ] OK / [ ] KO | |

## 4. Comptabilité SYSCOHADA

| ID | Fonctionnalité / Écran | Scénario de test | Résultat attendu | Criticité | CBG | autre installation | Observations |
| :--- | :--- | :--- | :--- | :---: | :---: | :---: | :--- |
| **COMPTA-01** | Équilibre forcé Débit = Crédit | Tenter de valider une écriture comptable déséquilibrée dans le journal OD | Validation strictement bloquée tant que Total Débit != Total Crédit | Critique | [ ] OK / [ ] KO | [ ] OK / [ ] KO | |
| **COMPTA-02** | Respect des comptes câblés (411110, 706000, 651100) | Contrôler les écritures générées automatiquement par la Caisse et le Recouvrement | Utilisation exacte des comptes 411110, 706000, 651100 (et compte trésorerie paramétré) | Critique | [ ] OK / [ ] KO | [ ] OK / [ ] KO | |
| **COMPTA-03** | Saisie libre AIB (Collecté & Subi) | Enregistrer une retenue AIB sur facture fournisseur et un AIB subi sur règlement compagnie | Saisie manuelle libre du taux AIB sans aucun barème ni 1%/5% pré-rempli en dur | Critique | [ ] OK / [ ] KO | [ ] OK / [ ] KO | |
| **COMPTA-04** | Analytique par service, Grand livre & Balances | Filtrer les écritures, consulter le Grand livre auxiliaire et la Balance générale/âgée | Ventilation analytique conforme aux services des prestations ; totaux filtrés exacts ; pas de filtre multi-clinique | Majeur | [ ] OK / [ ] KO | [ ] OK / [ ] KO | |

## 5. Pharmacie & Stocks

| ID | Fonctionnalité / Écran | Scénario de test | Résultat attendu | Criticité | CBG | autre installation | Observations |
| :--- | :--- | :--- | :--- | :---: | :---: | :---: | :--- |
| **PHARM-01** | Application stricte règle RG-02 (Zéro marge) | Inspecter Fiche produit, Suivi des ventes et Point du stock valorisé | Aucune marge ni prix majoré ; vente/cession strictement égale au prix d'achat (PAMP) | Critique | [ ] OK / [ ] KO | [ ] OK / [ ] KO | |
| **PHARM-02** | Transfert Gros -> Détail (Double validation) | Créer un transfert magasin vers pharmacie détail et confirmer la réception | Stock Gros décrémenté à l'expédition, Stock Détail incrémenté uniquement à la réception | Majeur | [ ] OK / [ ] KO | [ ] OK / [ ] KO | |
| **PHARM-03** | Déstockage automatique FEFO & Retours | Valider une dispensation externe/urgences puis enregistrer un bon de retour | Déstocke le lot expirant le plus tôt ; le retour réintègre le lot d'origine après avoir FA | Critique | [ ] OK / [ ] KO | [ ] OK / [ ] KO | |
| **PHARM-04** | Inventaires, Péremptions & Pertes/Rebuts | Valider un inventaire avec écart et déclarer un lot périmé en perte/rebut | Stocks mis à jour et écritures de régularisation/perte transmises en comptabilité | Majeur | [ ] OK / [ ] KO | [ ] OK / [ ] KO | |

## 6. Achats & Fournisseurs

| ID | Fonctionnalité / Écran | Scénario de test | Résultat attendu | Criticité | CBG | autre installation | Observations |
| :--- | :--- | :--- | :--- | :---: | :---: | :---: | :--- |
| **ACH-01** | Circuit Expression besoin -> BC -> BL -> Réception | Convertir un besoin en BC, saisir le BL et valider la réception avec lots et péremptions | Entrée en Stock Gros avec lots FEFO et recalcul automatique du PAMP (règle RG-02) | Critique | [ ] OK / [ ] KO | [ ] OK / [ ] KO | |
| **ACH-02** | Écarts de livraison & PV spécialisés | Signaler un manquant à la réception ; éditer PV Consommables et PV Réactifs Labo | Écart tracé bloquant le paiement du manquant ; PV Réactifs exige visa laboratoire et température | Majeur | [ ] OK / [ ] KO | [ ] OK / [ ] KO | |
| **ACH-03** | Facture fournisseur & Rapprochement 3 voies | Enregistrer une facture fournisseur (avec IFU et taux AIB saisi) et la rapprocher du BL | Contrôle BC = Réception = Facture ; écriture journal Achats (AC) et attestation AIB générée | Majeur | [ ] OK / [ ] KO | [ ] OK / [ ] KO | |

## 7. RH & Module M10

| ID | Fonctionnalité / Écran | Scénario de test | Résultat attendu | Criticité | CBG | autre installation | Observations |
| :--- | :--- | :--- | :--- | :---: | :---: | :---: | :--- |
| **RH-01** | Fiche employé, Contrats & Badges QR Code | Créer un agent, éditer son badge sur planche A4, le scanner puis le révoquer | Scan valide = vert ; scan après révocation = rouge ; planche A4 aux couleurs de la clinique active | Majeur | [ ] OK / [ ] KO | [ ] OK / [ ] KO | |
| **RH-02** | Planning, Congés, Statistiques de garde & Primes | Valider un congé, tester détection conflit garde, calculer stats gardes et générer primes | Chevauchement congé/garde bloqué ; transfert exact des gardes vers les primes mensuelles | Majeur | [ ] OK / [ ] KO | [ ] OK / [ ] KO | |
| **RH-03** | Assurance personnel M10 (Interne non normalisé) | Ajouter un ayant droit famille, émettre un bon M10 (ticket 80 mm QR) et vérifier MECeF/Compta | Ticket M10 imprimé avec QR interne, zéro compteur MECeF consommé, zéro écriture 706000 | Critique | [ ] OK / [ ] KO | [ ] OK / [ ] KO | |
| **RH-04** | Clôture départ agent (Bascule en cascade) | Clôturer le contrat d'un agent dans Fiche employé / Contrats | Désactivation immédiate du compte, du badge et des droits M10 de l'agent et de toute sa famille | Critique | [ ] OK / [ ] KO | [ ] OK / [ ] KO | |
| **RH-05** | Prestataires externes & Sécurité/Hygiène | Enregistrer un médecin vacataire (avec IFU) et valider une checklist DASRI/bionettoyage | Prestataire disponible pour honoraires/AIB ; rapport hygiène horodaté | Mineur | [ ] OK / [ ] KO | [ ] OK / [ ] KO | |

---

## Procès-Verbal de Validation Finale

| Établissement | Date de recette | Testeur / Responsable | Statut global | Signature |
| :--- | :--- | :--- | :--- | :--- |
| **Clinique CBG** | ____/____/2026 | | [ ] Validé  [ ] Réserves | |
| **Autre installation** | ____/____/2026 | | [ ] Validé  [ ] Réserves | |
