# Manuels d'utilisation par profil

Un manuel PDF par profil de poste : première connexion, journée type pas à pas (scénarios avec captures de l'écran **tel que ce rôle le voit**), refus fréquents, synchronisation hors ligne, ce qu'on ne fait jamais, aide-mémoire. Chaque manuel ne décrit que les écrans et les gestes que le rôle du profil détient par défaut ; les droits se règlent dans **Rôles et permissions**. Le manuel complet reste `docs/manuels/Manuel-utilisateur-SIGH-CBG.pdf`. Chaque PDF est aussi placé À PLAT dans `docs/manuels/` (même nom, même source : voir `docs/manuels/LISEZ-MOI.md`).

| Profil | Rôle(s) (matrice des droits) | Écrans principaux | Pages | Fichier |
|---|---|---|---|---|
| Comptable | Comptable | Comptabilité SYSCOHADA ; Facturation & Caisse ; Assurances & Créances ; Pharmacie & Stocks ; Paie & Primes | 66 | `Manuel-Comptable-SIGH-CBG.pdf` |
| Gestionnaire de stock | Gestionnaire de Stock | Pharmacie & Stocks ; Achats & Fournisseurs ; Facturation & Caisse | 42 | `Manuel-Gestionnaire-de-stock-SIGH-CBG.pdf` |
| Ressources humaines | Responsable RH ; Direction | Ressources humaines ; Paie & Primes | 57 | `Manuel-RH-SIGH-CBG.pdf` |
| Direction | Direction / Gérance | Configuration Clinique ; Ressources humaines ; Hospitalisation ; Comptabilité SYSCOHADA ; Administration & Ambulance | 62 | `Manuel-Direction-SIGH-CBG.pdf` |
| Accueil | Réception / Accueil | Hospitalisation ; RDV, Visites & Consultations ; Patients & Dossier médical ; Imagerie médicale ; Administration & Ambulance | 41 | `Manuel-Accueil-SIGH-CBG.pdf` |
| Caisse-Pharmacie | Caissier — Dispensaire (Pharmacie) | Facturation & Caisse ; Assurances & Créances ; Pharmacie & Stocks ; MECeF — Facture normalisée ; Patients & Dossier médical | 63 | `Manuel-Caisse-Pharmacie-SIGH-CBG.pdf` |
| Laborantin et biologiste | Biologiste médical | Laboratoire ; Achats & Fournisseurs ; Patients & Dossier médical ; Administration & Ambulance ; Configuration Clinique | 34 | `Manuel-Laboratoire-SIGH-CBG.pdf` |
| Médecin | Médecin | Hospitalisation ; Maternité, Naissances & Décès ; Patients & Dossier médical ; RDV, Visites & Consultations ; Consultations & prescriptions | 62 | `Manuel-Medecin-SIGH-CBG.pdf` |
| Sage-femme | Responsable Maternité (sage-femme) | Maternité, Naissances & Décès ; RDV, Visites & Consultations ; Consultations & prescriptions ; Patients & Dossier médical ; Laboratoire | 47 | `Manuel-Sage-femme-SIGH-CBG.pdf` |
| Infirmier | Infirmier / Sage-femme | Hospitalisation ; Maternité, Naissances & Décès ; Patients & Dossier médical ; Consultations & prescriptions ; RDV, Visites & Consultations | 58 | `Manuel-Infirmier-SIGH-CBG.pdf` |
| Administration | Agent Administratif | Administration & Ambulance ; Gestion documentaire ; Patients & Dossier médical ; Achats & Fournisseurs ; Hospitalisation | 41 | `Manuel-Administration-SIGH-CBG.pdf` |
| Responsable Radiologie | Responsable Radiologie | Imagerie médicale ; Laboratoire ; RDV, Visites & Consultations ; Patients & Dossier médical ; Configuration Clinique | 41 | `Manuel-Responsable-Radiologie-SIGH-CBG.pdf` |
| Responsable Assurance | Responsable Assurance | Assurances & Créances ; Facturation & Caisse ; Patients & Dossier médical ; Achats & Fournisseurs | 49 | `Manuel-Responsable-Assurance-SIGH-CBG.pdf` |
| Responsable Bloc Opératoire | Responsable Bloc Opératoire | Hospitalisation ; Patients & Dossier médical ; Achats & Fournisseurs ; Ressources humaines ; Administration & Ambulance | 41 | `Manuel-Responsable-Bloc-Operatoire-SIGH-CBG.pdf` |
| Directeur Médical | Directeur Médical | Hospitalisation ; Maternité, Naissances & Décès ; Laboratoire ; Patients & Dossier médical ; RDV, Visites & Consultations | 58 | `Manuel-Directeur-Medical-SIGH-CBG.pdf` |
| Direction | Direction | Ressources humaines ; Configuration Clinique ; Comptabilité SYSCOHADA ; Facturation & Caisse ; Pharmacie & Stocks | 75 | `Manuel-Direction-Administration-Finances-SIGH-CBG.pdf` |
| Secrétaire Administratif | Agent Administratif | Administration & Ambulance ; Gestion documentaire ; Patients & Dossier médical ; Achats & Fournisseurs ; Hospitalisation | 41 | `Manuel-Secretaire-Administratif-SIGH-CBG.pdf` |
| Infirmier — Hospitalisation | Infirmier / Sage-femme | Hospitalisation ; Maternité, Naissances & Décès ; Patients & Dossier médical ; Consultations & prescriptions ; RDV, Visites & Consultations | 52 | `Manuel-Infirmier-Hospitalisation-SIGH-CBG.pdf` |
| **Guide général simplifié** | Tous les métiers (découverte) | Connexion, navigation, journée type de chaque métier, gestes de base, glossaire | 40 (plafond 100) | `Guide-general-simplifie-SIGH-CBG.pdf` |

## Produire les PDF

```bash
node docs/manuels/generer-profils.mjs --plan                  # liste des captures à refaire avec le rôle du profil
cd apps/poste && SIGH_PROFILS=1 SIGH_CAPTURES=../../docs/manuels/src/profils/captures flutter test test/capture_manuel_test.dart
node docs/manuels/generer-profils.mjs [profil…]               # assemble, rend le PDF, compte les pages, contrôle
```

La table profil -> rôle(s) est `docs/manuels/profils.json` (seule source : le générateur ne code aucun rôle). Le texte propre à chaque profil est `docs/manuels/src/profils/<profil>/profil.html` ; les chapitres communs sont `docs/manuels/src/profils/commun/` ; les sections détaillées sont reprises par identifiant du manuel complet (`docs/manuels/src/utilisateur/manuel.html`) : une source, jamais deux.
