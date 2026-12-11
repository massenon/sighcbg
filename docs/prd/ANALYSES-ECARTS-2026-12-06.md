# Analyses d'écarts « spécification de la Direction ↔ existant » (06/12/2026)

Relevés faits en lecture seule sur l'arbre de travail du 06/12/2026, AVANT les corrections des agents de la vague 2 (l'état réel après corrections est dans les notes `docs/modifications/*-06-12.md`). Décisions : `docs/prd/DECISIONS-2026-11-21.md` ; suivi : `docs/prd/PRD-vague2-2026-12-06.md` ; recette : `docs/recette/`.

## 1. Assurances (11 écrans), Facturation & caisse (19), ticket — 31 points : 7 existent, 23 partiels, 1 absent
- Existaient : facture mère (brouillon, validation, bordereau, lettres, dépôt) ; liste des factures (filtres, ticket) ; factures à un tiers ; avoirs liés ; état par modalité ; cascade des taux et « Changer d'assurance ».
- Graves : annulation d'une facture normalisée sans avoir MECeF ; chèque encore possible hors de la fenêtre multi-modes ; restes du code de remise ; aide « IFU exigé pour normaliser » ; journal des paiements par facture et non par transaction.
- Assurances : tableau de bord sans CA tiers-payant, créances échues, taux de rejet, alertes ; fiche compagnie incomplète (RCCM, contacts, délai, mode de facturation) et IFU non enregistré ; pas de fiche de prise en charge ; historique par assureur sans extrait de compte (ABSENT) ; créances sans tranche « non échu » ni règlement global ; relances sans file ni journal ; assurés sans statut « suspendue », plafond consommé, aperçu ; conventions sans plafond par séjour.
- Caisse : état journalier (ouverture, décaissements, théorique), billetage, opérations libres, reliquats (échéancier, alerte), pro-forma à convertir, guichets/NIM/plafond, recettes par service et caissier, export Sage Saari, rapprochement (CSV, TPE, espèces, PV).
- Ticket : logo, n° de bon, service, récapitulatif par groupe de taxe ; groupe de taxe global au lieu de par prestation.

## 2. MECeF (7 écrans) — 7 partiels
- Graves : normalisation sur la part patient (décision du 06/12 : facture entière) ; un seul groupe de taxe ; avoirs jamais transmis (FA) mais dits « transmis » ; valeurs inventées (HT/TVA recalculés, « Dernière synchronisation : Aujourd'hui », contrôles toujours cochés, code de retour par défaut) ; « Synchroniser » n'envoie rien ; journal recalculé (pas inaltérable).
- Manques par écran : tableau de bord (CA jour/mois, [A]/[B]/[E], FV/FA, état API, NIM, rapport mensuel) ; registre (filtres, colonnes parts/NIM/compteurs/caissier, totaux par groupe, livre des ventes, QR, avoir) ; transmission (filtres, HTTP, tentatives, relancer tout, inspection sans jeton) ; avoirs ; journal ; boîtier ; configuration à onglets (URL essai/production, NIM, secours, groupes de taxe, aperçu).
- Aucune fuite du jeton JWT.

## 3. Comptabilité SYSCOHADA (23 écrans) — 2 existent, 21 partiels
- Graves : écritures déséquilibrées possibles (brouillon, écritures automatiques de caisse) ; tableau de bord sur comptes exacts en dur et brouillons compris ; restes du barème AIB ; AIB subi des assureurs hors registre ; valeurs en dur (centres analytiques, préfixe de budget).
- Manques : plan/fiche compte, journaux (création, clôture mensuelle, centralisateur), écritures (filtres, totaux, lettrage, pièce, FEC/Sage), grand livre auxiliaire, balances 6/8 colonnes, balance âgée fournisseurs, analytique par service, budgets, dégressif, banques (import, rapprochement), états SN/SMT, liasse, exercice (devise, décimales), clôture (amortissements, rapprochement), TVA au calendrier.
- À trancher par le comptable : comptes médicaux (4111/4112 ou 411110/411200), codes journaux, comptes de trésorerie par mode, format Sage Saari / FEC.

## 4. Pharmacie & stocks (18), Achats (11)
- Relevés faits par les agents de la vague 2 (voir `docs/modifications/pharmacie-stock-v2-06-12.md`, `achats-v2-06-12.md`).
- Conflit tranché : la spécification parlait de « prix de vente », « marge », « valeur vente potentielle » ; RG-02 (prix d'achat, zéro marge) maintenue.

## 5. Ressources humaines (26 écrans) — 1 en cours (M10), 24 partiels, 1 absent
- Hybrides (décision du 06/12 : garder et ajouter) : sanctions, événements, frais de participation, sécurité & entretien.
- Manques : clôture du départ en cascade, pièces numérisées, compte lié, contacts d'urgence ; contrats (avenants, renouvellement, résiliation) ; planning (matin/après-midi/nuit/astreinte, conflit congé, dupliquer, publier) ; congés (soldes) ; primes (import des gardes, lot mensuel) ; badges (QR signé, logo, lot) ; Mon espace (demande de congé) ; tableau de bord (sexe, absentéisme, échéances).
- Écarts : 1 000 F et 24 mois en dur ; aide AIB « taux général » ; textes propres à une clinique.

## 6. Parcours patient (24 écrans : RDV & consultations, hospitalisés & lits, patients & constantes, courriers & ambulances, tarification) — 1 existe, 23 partiels
- Grave : listes de praticiens lisant la seule collection `soignants` (vidée à la livraison) : file d'attente, file par cabinet, prescriptions, salle de soins, surveillance et bloc ; fonctions autorisées écrites en dur.
- Manques : agenda (vues, filtres, arrivée → file, planning imprimé) ; RDV (statut de facturation, envoi caisse/constantes) ; file (statuts, réaffectation) ; écran d'appel (plein écran, box, médecin, son) ; domicile (infirmier/sage-femme, constantes, facturation, feuille de route) ; appels (RDV, ambulance) ; consultation (CIM-10 absent, certificat depuis la consultation) ; tarifs jour/garde/férié ; visites aux hospitalisés (observations, prescriptions) ; sortie (ordonnance, CRH PDF, lit à nettoyer) ; contre avis médical (facture) ; plan des lits (assureur, états, transfert) ; constantes (glycémie, EVA, anomalies, courbe, alerte) ; patient externe (soins, client libre) ; courriers (lien patient, lettre PDF) ; ambulance (facture réelle) ; tarification (service, remboursable, groupe de taxe).
- Prix saisis librement hors référentiel : tarif RDV/domicile, montant ambulance.

## 7. Imagerie et laboratoire (signalés par la Direction le 06/12)
- Liste des examens vide (imagerie et laboratoire) : catalogues vidés à la livraison (décision du 24/11) alors que les tarifs étaient gardés (02/12). Correctif : catalogues livrés + message si vide.
- Prescripteurs vides : liste lisant la seule collection `soignants`. Correctif : soignants ∪ personnel RH (médecin, infirmier, sage-femme), extérieur en dernier.
- Exemple « Dr SAZO… » retiré des aides.

## 8. Patients & dossier médical (12 écrans) — relevé confié à l'agent du parcours patient
Points d'attention : « Supprimer » un document = archiver (RG-14) ; fusion des doublons tracée (fiche absorbée archivée) ; alerte d'allergie bloquante à la prescription.
