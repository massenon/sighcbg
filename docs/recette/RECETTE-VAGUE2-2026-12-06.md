# Recette de la vague 2 (Direction, 06/12/2026) — à dérouler sur CBG puis sur l’autre installation avant la mise en production

Statut de chaque ligne : OK / KO (avec preuve : test automatique, capture ou pilotage).

## 0. Transverse
- [ ] Étanchéité : aucune donnée de l'autre clinique (nom, IFU, RCCM, NIM, slogan) dans les écrans, tickets PDF et exports.
- [ ] Aucune valeur fictive : ni taux d'AIB figé, ni NIM de test en production, ni données de démonstration résiduelles.
- [ ] Paramètres réglables exposés et modifiables sans code : seuil d'autorisation d'une perte sur créance, dépôt obligatoire avant règlement, normalisation de la facture de régularisation, comptes de trésorerie par mode (521000 par défaut).

## 1. MECeF (moteur et 7 écrans)
- [ ] Facture de 29 700 avec 80 % d'assurance : 29 700 transmis à l'API e-MCF (pas 5 940).
- [ ] Groupe de taxe [A]/[B]/[E] par ligne ; le récapitulatif du ticket correspond aux lignes.
- [ ] Annulation d'une facture normalisée : avoir FA envoyé à la DGI avec le code MECeF d'origine.
- [ ] Inspecteur JSON : jeton JWT jamais affiché.
- [ ] Journal des transactions : validation, réimpression, tentative d'annulation horodatées ; ni suppression ni édition.
- [ ] Ticket 80 mm : « Enregistrer sous » sur Téléchargements ; montant en lettres ; encadré Part assureur / Part assuré.

## 2. Caisse M8
- [ ] Nouvelle facture patient : ni chèque, ni virement, ni remise (espèces, MTN, Moov, Celtis, TPE, crédit patient).
- [ ] Paiement en deux modes : deux lignes dans Paiements, facture soldée.
- [ ] Alerte « Débiteur » dès la sélection du patient.
- [ ] Anciens paiements sans caissier : « Non renseigné », sans erreur.
- [ ] Pro-forma convertie en un clic ; clôture de session : écart billetage / théorique juste.
- [ ] Rapprochement Paiements : import CSV (MTN, Moov, Celtis, TPE), pointage automatique, écarts isolés.

## 3. Assurances M9
- [ ] Fiche compagnie : IFU et RCCM enregistrés et réaffichés.
- [ ] Changement d'assurance : ancien contrat clôturé, anciennes factures inchangées.
- [ ] Double assurance : deux factures, la seconde sur le ticket modérateur de la première.
- [ ] Facture mère : relevé non normalisé avec le code MECeF de chaque facture.
- [ ] Lettrage bloqué si accordé + rejeté ≠ bordereau ou motif vide ; recours avec vrai fichier joint ; report patient → régularisation + pastille « Débiteur » ; perte → écriture sur 651100.
- [ ] Reste dû déduit des rejets clôturés ; balance âgée sur les lignes non lettrées.

## 4. Comptabilité
- [ ] Écriture déséquilibrée impossible à valider.
- [ ] Écritures automatiques sur 411110, 706000, 651100 (521000 par défaut).
- [ ] AIB : taux saisi, aucun barème.
- [ ] Écritures : totaux débit / crédit / solde recalculés selon le filtre.
- [ ] Analytique : recettes ventilées par le service de la prestation.

## 5. Pharmacie & stocks (RG-02)
- [ ] Aucune marge ni prix de vente majoré (fiche produit, suivi des ventes, point du stock valorisé au PAMP).
- [ ] Transfert gros → détail : magasin décrémenté à l'expédition, pharmacie incrémentée à la réception.
- [ ] Vente externe et dotation urgences : déstockage FEFO automatique.
- [ ] Bon de retour : quantité réintégrée sur le lot d'origine et avoir FA.
