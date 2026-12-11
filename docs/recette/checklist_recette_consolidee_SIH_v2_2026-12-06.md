# Checklist de Recette Consolidée — Logiciel de Gestion Hospitalière (SIH V2)

**Périmètre :** Tests de validation finale post-passe d'intégration sur **CBG** puis **autre installation**, avant génération des installateurs.
**Total des scénarios de contrôle :** 52 tests couvrant les 11 domaines fonctionnels.

---

## Transversal & Sécurité

| ID | Fonctionnalité / Écran | Scénario de test | Critère d'acceptation (Résultat attendu) | Criticité | CBG (OK/KO) | autre installation (OK/KO) | Observations |
| :--- | :--- | :--- | :--- | :---: | :---: | :---: | :--- |
| **TR-01** | Isolation Multi-Cliniques (CBG / autre installation) | Vérifier tous les écrans, tickets PDF, badges et exports sur CBG puis sur autre installation. | Zéro mention de autre installation (nom, IFU, RCCM, NIM, sigle M10, slogan) dans CBG, et inversement. Contrôle d'identité = 0. | Critique | [ ] OK / [ ] KO | [ ] OK / [ ] KO | |
| **TR-02** | Purge des valeurs codées en dur | Contrôler les paramètres fiscaux, RH et catalogues sur un poste neuf. | Aucun taux AIB (1% ou 5%), aucune cotisation 1000 F, aucune validité 24 mois ni nom d'exemple ('Dr SAZO...') en dur. | Critique | [ ] OK / [ ] KO | [ ] OK / [ ] KO | |
| **TR-03** | Paramètres réglables en attente | Ouvrir la configuration administrateur. | Les paramètres plafond_perte_creance, depot_obligatoire, normaliser_reg, comptes_tresorerie et numerotation_M10 sont réglables. | Majeur | [ ] OK / [ ] KO | [ ] OK / [ ] KO | |

## MECeF & Fiscalité

| ID | Fonctionnalité / Écran | Scénario de test | Critère d'acceptation (Résultat attendu) | Criticité | CBG (OK/KO) | autre installation (OK/KO) | Observations |
| :--- | :--- | :--- | :--- | :---: | :---: | :---: | :--- |
| **MF-01** | Normalisation sur le montant brut total | Facturer un patient assuré à 80% pour un acte de 29 700 FCFA. | L'API e-MCF reçoit 29 700 FCFA (part assureur déclarée en 'crédit'). Ticket affiche 29 700 FCFA + Part Assureur (23 760) + Part Assuré (5 940). | Critique | [ ] OK / [ ] KO | [ ] OK / [ ] KO | |
| **MF-02** | Facture 100% assureur ou 100% crédit patient | Valider une facture sans encaissement immédiat (100% assureur ou crédit patient). | Normalisation e-MCF déclenchée dès l'émission en mode crédit. | Critique | [ ] OK / [ ] KO | [ ] OK / [ ] KO | |
| **MF-03** | Groupes de taxes [A] / [B] / [E] | Facturer des actes exonérés [A] et taxables [B] sur une même facture. | Chaque ligne affiche son groupe de taxe paramétré par catégorie et le récapitulatif fiscal DGI est exact. | Critique | [ ] OK / [ ] KO | [ ] OK / [ ] KO | |
| **MF-04** | Avoirs (FA) réellement transmis à la DGI | Annuler une facture normalisée depuis Factures, Remboursements et Écran MECeF. | Une facture d'avoir FA référençant le Code MECeF d'origine (FV) est réellement transmise à la DGI. | Critique | [ ] OK / [ ] KO | [ ] OK / [ ] KO | |
| **MF-05** | Facture annulée avant normalisation | Annuler une facture brouillon jamais envoyée à la DGI. | La facture prend le statut 'Sans objet' (et non 'Rejeté'). | Majeur | [ ] OK / [ ] KO | [ ] OK / [ ] KO | |
| **MF-06** | Sécurité inspecteur JSON & Journal | Inspecter un payload dans Transmission & réponses et consulter le Journal fiscal. | Le jeton JWT est masqué dans l'inspecteur et absent du journal. Le journal est inaltérable (ni édition ni archivage). | Critique | [ ] OK / [ ] KO | [ ] OK / [ ] KO | |
| **MF-07** | Impression & Téléchargement Ticket 80 mm | Cliquer sur Télécharger PDF depuis la fiche facture et depuis une ligne du tableau. | Ouvre 'Enregistrer sous' sur Téléchargements ; affiche montant en lettres et cadre Part Assureur / Part Assuré. | Majeur | [ ] OK / [ ] KO | [ ] OK / [ ] KO | |

## Caisse M8

| ID | Fonctionnalité / Écran | Scénario de test | Critère d'acceptation (Résultat attendu) | Criticité | CBG (OK/KO) | autre installation (OK/KO) | Observations |
| :--- | :--- | :--- | :--- | :---: | :---: | :---: | :--- |
| **CA-01** | Exclusion Chèque, Virement & Remises | Ouvrir Nouvelle facture pour un patient (assuré ou particulier). | Chèque, Virement et anciens champs de remise sont absents (uniquement Espèces, MTN, Moov, Celtis, TPE, Crédit patient). | Critique | [ ] OK / [ ] KO | [ ] OK / [ ] KO | |
| **CA-02** | Paiement fractionné (multi-modes) | Encaisser une même facture avec 2 modes différents (ex: Espèces + MTN MoMo). | Deux transactions distinctes sont enregistrées dans Paiements et la facture passe à Soldée. | Critique | [ ] OK / [ ] KO | [ ] OK / [ ] KO | |
| **CA-03** | Mode Client libre (sans dossier patient) | Facturer un Client libre en comptant puis tenter un paiement partiel ou par crédit/chèque. | Paiement comptant 100% accepté sans consommer de N° dossier ; paiement partiel, crédit et chèque bloqués avec refus nommés. | Critique | [ ] OK / [ ] KO | [ ] OK / [ ] KO | |
| **CA-04** | Alerte 'Débiteur' à la sélection patient | Sélectionner un patient ayant une facture de régularisation impayée dans Nouvelle facture. | Une alerte visuelle s'affiche immédiatement avec le montant exact dû. | Majeur | [ ] OK / [ ] KO | [ ] OK / [ ] KO | |
| **CA-05** | Historique caissier & Pro-forma | Consulter d'anciens paiements sans caissier et convertir une pro-forma en facture. | Les anciens paiements affichent 'Non renseigné' ; la pro-forma se convertit en 1 clic. | Majeur | [ ] OK / [ ] KO | [ ] OK / [ ] KO | |
| **CA-06** | Sessions, Billetage & Opérations libres | Ouvrir une session, saisir une opération libre, clôturer avec billetage. | L'écart de caisse (billetage vs théorique) est calculé exactement. | Majeur | [ ] OK / [ ] KO | [ ] OK / [ ] KO | |
| **CA-07** | Rapprochement Paiements (Import CSV) | Importer un relevé CSV (MTN, Moov, Celtis ou TPE) dans Rapprochement Paiements. | Les transactions correspondantes sont pointées et les écarts isolés. | Majeur | [ ] OK / [ ] KO | [ ] OK / [ ] KO | |

## Assurances M9

| ID | Fonctionnalité / Écran | Scénario de test | Critère d'acceptation (Résultat attendu) | Criticité | CBG (OK/KO) | autre installation (OK/KO) | Observations |
| :--- | :--- | :--- | :--- | :---: | :---: | :---: | :--- |
| **AS-01** | Fiche compagnie & sauvegarde IFU | Créer/modifier une compagnie d'assurance en renseignant son IFU et son RCCM. | L'IFU est bien sauvegardé en base et réaffiché sans perte. | Critique | [ ] OK / [ ] KO | [ ] OK / [ ] KO | |
| **AS-02** | Cascade des taux & Changement d'assureur | Facturer des actes avec taux spécifiques puis changer l'assurance d'un patient. | La cascade (Acte > Famille > Séjour > Service > Défaut) s'applique ; l'ancien contrat est clôturé sans altérer les anciennes factures. | Critique | [ ] OK / [ ] KO | [ ] OK / [ ] KO | |
| **AS-03** | Double assurance (Factures séparées) | Facturer un patient ayant Rang 1 (70%) et Rang 2 (80% sur TM). | 2 factures distinctes sont générées ; la n°2 reprend le numéro, le code MECeF et le NIM de la n°1 sans double appel DGI. | Critique | [ ] OK / [ ] KO | [ ] OK / [ ] KO | |
| **AS-04** | Ayant droit sur carte parent | Facturer un enfant rattaché à la police d'assurance externe de son parent. | Facture normalisée MECeF ; le ticket mentionne le titulaire de la carte et l'enfant soigné. | Majeur | [ ] OK / [ ] KO | [ ] OK / [ ] KO | |
| **AS-05** | Relevé récapitulatif des créances | Générer la facture mère mensuelle d'une compagnie d'assurance. | S'imprime comme un relevé non normalisé listant chaque passage avec le Code MECeF d'origine. | Critique | [ ] OK / [ ] KO | [ ] OK / [ ] KO | |
| **AS-06** | Cycle recouvrement (5 étapes) & Lettrage | Faire évoluer un relevé (Brouillon -> Déposée -> Partielle -> Soldée) et saisir un lettrage. | Validation bloquée si Accordé + Rejeté != Bordereau ou si le motif de rejet est vide. | Critique | [ ] OK / [ ] KO | [ ] OK / [ ] KO | |
| **AS-07** | Les 3 issues d'un rejet (Recours, Patient, Perte) | Traiter 3 rejets : 1 recours avec fichier PDF joint, 1 report patient, 1 perte. | Recours bascule au mois suivant avec fichier téléchargeable ; report active pastille Débiteur ; perte écrit sur 651100. | Critique | [ ] OK / [ ] KO | [ ] OK / [ ] KO | |
| **AS-08** | Reste dû réel & Balance âgée lettrée | Vérifier le tableau de bord assurances et la balance âgée après lettrage/rejets. | Le reste dû déduit les rejets clôturés ; la balance âgée est recalculée sur les lignes non lettrées. | Majeur | [ ] OK / [ ] KO | [ ] OK / [ ] KO | |

## Comptabilité SYSCOHADA

| ID | Fonctionnalité / Écran | Scénario de test | Critère d'acceptation (Résultat attendu) | Criticité | CBG (OK/KO) | autre installation (OK/KO) | Observations |
| :--- | :--- | :--- | :--- | :---: | :---: | :---: | :--- |
| **CO-01** | Équilibre Débit = Crédit & Comptes câblés | Générer des écritures depuis la caisse, les assurances et les rejets. | Toute écriture déséquilibrée est bloquée ; les comptes 411110, 706000 et 651100 sont respectés. | Critique | [ ] OK / [ ] KO | [ ] OK / [ ] KO | |
| **CO-02** | AIB collecté et subi (Saisie libre) | Enregistrer une facture fournisseur avec AIB et un règlement assureur avec AIB subi. | Aucun barème (1% ou 5%) n'est appliqué automatiquement ; le taux est saisi manuellement. | Critique | [ ] OK / [ ] KO | [ ] OK / [ ] KO | |
| **CO-03** | Analytique par service & Filtres écritures | Filtrer les écritures par service, journal, compte et période. | Les recettes s'imputent sur le service déduit de la prestation ; les totaux Débit/Crédit/Solde se recalculent. | Majeur | [ ] OK / [ ] KO | [ ] OK / [ ] KO | |
| **CO-04** | Grand livre auxiliaire & Balances | Éditer le grand livre auxiliaire d'un assureur et la balance générale. | Les mouvements et soldes correspondent exactement aux écritures validées. | Majeur | [ ] OK / [ ] KO | [ ] OK / [ ] KO | |

## Pharmacie & Stocks

| ID | Fonctionnalité / Écran | Scénario de test | Critère d'acceptation (Résultat attendu) | Criticité | CBG (OK/KO) | autre installation (OK/KO) | Observations |
| :--- | :--- | :--- | :--- | :---: | :---: | :---: | :--- |
| **PH-01** | Application stricte RG-02 (Zéro marge) | Consulter Fiche produit, Suivi des ventes et Point du stock valorisé. | Aucune marge ni prix majoré : cession strictement égale au PAMP (prix d'achat). | Critique | [ ] OK / [ ] KO | [ ] OK / [ ] KO | |
| **PH-02** | Transfert Gros -> Détail | Créer un transfert magasin vers pharmacie, expédier puis réceptionner. | Décrémente Gros à l'expédition et incrémente Détail uniquement à la confirmation de réception. | Majeur | [ ] OK / [ ] KO | [ ] OK / [ ] KO | |
| **PH-03** | Déstockage FEFO & Lots périmés | Vendre un médicament ayant 2 lots de péremptions différentes et bloquer un lot expiré. | Le lot périmant le plus tôt est déstocké en priorité ; le lot expiré est bloqué et basculé en pertes/rebuts. | Critique | [ ] OK / [ ] KO | [ ] OK / [ ] KO | |
| **PH-04** | Pharmacie interne urgences & Inventaire | Imputer un injectable sur un séjour hospitalier et réaliser un inventaire physique. | L'injectable s'ajoute à la facture d'hospitalisation ; l'inventaire régularise les écarts de stock. | Majeur | [ ] OK / [ ] KO | [ ] OK / [ ] KO | |

## Achats & Fournisseurs

| ID | Fonctionnalité / Écran | Scénario de test | Critère d'acceptation (Résultat attendu) | Criticité | CBG (OK/KO) | autre installation (OK/KO) | Observations |
| :--- | :--- | :--- | :--- | :---: | :---: | :---: | :--- |
| **AC-01** | Chaîne Besoin -> BC -> BL -> Réception | Convertir un besoin en BC, saisir un BL et réceptionner avec lots et péremptions. | Le stock gros est incrémenté et le PAMP recalculé automatiquement (RG-02). | Majeur | [ ] OK / [ ] KO | [ ] OK / [ ] KO | |
| **AC-02** | Écarts de livraison & PV spécialisés | Déclarer un manquant à la livraison et générer un PV Consommables et un PV Réactifs. | L'écart bloque le paiement des quantités manquantes ; les PV PDF s'impriment avec les signataires. | Majeur | [ ] OK / [ ] KO | [ ] OK / [ ] KO | |
| **AC-03** | Rapprochement 3 voies facture fournisseur | Saisir une facture fournisseur et la rapprocher du BC et de la réception. | Contrôle BC = Réception = Facture opérationnel et écriture générée en comptabilité. | Majeur | [ ] OK / [ ] KO | [ ] OK / [ ] KO | |

## RH & Module M10

| ID | Fonctionnalité / Écran | Scénario de test | Critère d'acceptation (Résultat attendu) | Criticité | CBG (OK/KO) | autre installation (OK/KO) | Observations |
| :--- | :--- | :--- | :--- | :---: | :---: | :---: | :--- |
| **RH-01** | Fiche employé, Contrats & Départ en cascade | Créer un employé, ajouter un avenant, puis exécuter 'Clôturer le départ'. | Le compte utilisateur, le badge QR et les droits M10 (agent + famille) sont désactivés en cascade. | Critique | [ ] OK / [ ] KO | [ ] OK / [ ] KO | |
| **RH-02** | Badges QR sécurisés & Planche A4 | Générer un badge, l'imprimer sur planche A4, le scanner dans Vérifier un badge avant et après révocation. | QR sécurisé valide avant révocation (vert), bloqué après révocation (rouge) ; logo de la clinique affiché. | Majeur | [ ] OK / [ ] KO | [ ] OK / [ ] KO | |
| **RH-03** | Planning, Congés (Acquis/Pris/Restants) & Primes | Valider un congé, tester un conflit de garde, importer les gardes dans Primes et demander un congé depuis Mon espace. | Compteurs congés exacts, alerte conflit garde/congé, calcul des primes validé. | Majeur | [ ] OK / [ ] KO | [ ] OK / [ ] KO | |
| **RH-04** | Fusion Existant + Ajouts (4 écrans hybrides) | Tester Sanctions (saisie + réponse), Événements (ajout ayant droit M10), Frais (cotisations + formations) et Sécurité (DASRI/bionettoyage). | Les fonctionnalités existantes et les nouveaux onglets/saisies cohabitent sans perte de données. | Majeur | [ ] OK / [ ] KO | [ ] OK / [ ] KO | |
| **RH-05** | Bon interne M10 (Non fiscalisé) & Vérifier un bon | Émettre un bon M10 pour un enfant d'agent (bandeau unique 'BON DE PRISE EN CHARGE INTERNE') puis le vérifier au Labo/Pharmacie. | Ticket Bon_M10_<n°>.pdf généré sans compteur MECeF ni écriture 706000 ; commande 'Vérifier un bon' affiche Valide/Expiré. | Critique | [ ] OK / [ ] KO | [ ] OK / [ ] KO | |

## Patients & Dossier Médical

| ID | Fonctionnalité / Écran | Scénario de test | Critère d'acceptation (Résultat attendu) | Criticité | CBG (OK/KO) | autre installation (OK/KO) | Observations |
| :--- | :--- | :--- | :--- | :---: | :---: | :---: | :--- |
| **PA-01** | Répertoire, Fiche patient & Allergies critiques | Créer un patient, saisir une allergie sévère et un groupe sanguin, puis ouvrir une consultation. | Bandeau rouge d'alerte allergie affiché en tête du dossier clinique ; séquence N° dossier propre à la clinique. | Critique | [ ] OK / [ ] KO | [ ] OK / [ ] KO | |
| **PA-02** | Constantes à l'accueil (Constatations) | Saisir Poids = 75 kg, Taille = 175 cm, T° = 39.2°C, TA = 160/95. | IMC calculé automatiquement (24,5 — 1 décimale, décision du 06/12) et alerte d'anomalie vitale transmise au médecin. | Majeur | [ ] OK / [ ] KO | [ ] OK / [ ] KO | |
| **PA-03** | Patient externe (Ordonnance extérieure) | Enregistrer un patient externe pour une analyse de laboratoire (1 assuré M9, 1 Client libre). | Le cas assuré passe en tiers-payant M9 ; le Client libre est encaissé comptant sans ouvrir de dossier. | Majeur | [ ] OK / [ ] KO | [ ] OK / [ ] KO | |
| **PA-04** | Certificats verrouillés & Fiches référence/contre-référence | Rédiger et verrouiller un certificat médical, émettre une fiche de référence PDF puis saisir la contre-référence. | Modification bloquée après verrouillage ; liaison référence/contre-référence conservée dans l'historique patient. | Majeur | [ ] OK / [ ] KO | [ ] OK / [ ] KO | |
| **PA-05** | Documents numérisés & Plan de numérisation | Importer un scan PDF sur une fiche patient et indexer un lot d'archives papier. | Document prévisualisable/téléchargeable ; avancement du lot mis à jour. | Mineur | [ ] OK / [ ] KO | [ ] OK / [ ] KO | |

## Clinique & Hospitalisation

| ID | Fonctionnalité / Écran | Scénario de test | Critère d'acceptation (Résultat attendu) | Criticité | CBG (OK/KO) | autre installation (OK/KO) | Observations |
| :--- | :--- | :--- | :--- | :---: | :---: | :---: | :--- |
| **CL-01** | Agenda, File d'attente & Écran d'appel | Planifier un RDV avec un médecin RH, enregistrer l'arrivée et appeler le patient. | Médecins RH listés sans doublon ; patient bascule en file d'attente puis sur l'écran d'appel. | Majeur | [ ] OK / [ ] KO | [ ] OK / [ ] KO | |
| **CL-02** | Consultations & Soins à domicile | Planifier un soin à domicile (infirmier RH), saisir les constatations à domicile et facturer. | Acte infirmier et frais de déplacement facturés en caisse M8 avec le service exact déduit. | Majeur | [ ] OK / [ ] KO | [ ] OK / [ ] KO | |
| **CL-03** | Hospitalisation, Plan des lits & Sortie (normale / contre avis) | Admettre un patient sur un lit libre, prescrire un soin interne, effectuer une sortie normale puis tester une sortie contre avis médical. | Lit passe Occupé -> À nettoyer ; facture finale consolide nuitées et actes ; décharge légale PDF générée. | Critique | [ ] OK / [ ] KO | [ ] OK / [ ] KO | |

## Laboratoire & Imagerie

| ID | Fonctionnalité / Écran | Scénario de test | Critère d'acceptation (Résultat attendu) | Criticité | CBG (OK/KO) | autre installation (OK/KO) | Observations |
| :--- | :--- | :--- | :--- | :---: | :---: | :---: | :--- |
| **LI-01** | Catalogues pré-remplis sur poste neuf | Ouvrir Laboratoire et Imagerie sur une installation neuve (CBG et autre installation). | examensLabo, variablesLabo, plagesReactif et actes d'imagerie sont présents (ou lien config affiché si vide). | Critique | [ ] OK / [ ] KO | [ ] OK / [ ] KO | |
| **LI-02** | Parcours complet Laboratoire & Comparaison | Prescrire une analyse (médecin RH), facturer, prélever, saisir, valider (technique puis biologique), comparer 2 résultats et imprimer. | Double validation opérationnelle, comparaison côte à côte fonctionnelle, résultat envoyé au médecin et PDF imprimé. | Critique | [ ] OK / [ ] KO | [ ] OK / [ ] KO | |
| **LI-03** | Parcours complet Imagerie & Galerie clichés | Demander un examen d'imagerie, facturer, réaliser (médecin/échographiste RH), rédiger CR par modalité, valider, uploader cliché et imprimer. | Compte rendu validé, cliché visible dans la galerie, statistiques par modalité justes et PDF téléchargeable. | Critique | [ ] OK / [ ] KO | [ ] OK / [ ] KO | |

---

## Procès-Verbal de Validation Finale (Recette CBG et autre installation)

- **Date de validation CBG :** ____ / ____ / 2026 — **Statut :** [ ] Validé sans réserve  [ ] Validé avec réserves mineures  [ ] Refusé
- **Date de validation autre installation :** ____ / ____ / 2026 — **Statut :** [ ] Validé sans réserve  [ ] Validé avec réserves mineures  [ ] Refusé
- **Feu vert génération des installateurs (CBG et autre installation) :** [ ] OUI  [ ] NON

| Rôle | Nom & Prénoms | Date | Signature |
| :--- | :--- | :--- | :--- |
| **Responsable Technique / Intégration** | | | |
| **Responsable Comptable & Fiscal** | | | |
| **Direction Générale** | | | |
