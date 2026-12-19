# Hospitalisation, bloc et maternité : passerelles et compléments (07/12/2026)

Demande de la Direction du 07/12/2026 (spécification `UPDATED_SCREEN.txt`, écrans Hospitalisation / bloc / surveillances, Maternité, passerelles INT-MAT-01 à 05, INT-SOI-03, INT-HOS-01 et 02). Même changement dans les deux dépôts, sans donnée d'une clinique dans l'autre.

## Règles du domaine (Dart pur, testées)

- `packages/domaine/lib/src/hospitalisation/hos_passerelles.dart` : un seul forfait d'accouchement (`hosSansDoubleForfait`, `hosInterventionDeCesarienne`) ; caution d'hospitalisation versée par l'opération de caisse existante et déduite de la facture de sortie (`hosCautionDuPatient`, `hosDeduireCaution`) ; couverture à l'admission (assuré, personnel, particulier) ; tâche de bionettoyage née d'un lit libéré (`hosTacheBionettoyage`, liste de contrôle reprise de la dernière opération, jamais inventée) ; verrouillage des documents validés (`hosValiderDocument`, `hosRefusModifierVerrouille`) ; forme CIM-10 ; import des données du séjour dans le CRH ; score d'Aldrete et sortie de SSPI ; niveau de Glasgow avec pupilles et alerte ; alerte au médecin de garde ; relève des consignes ; filtres avancés de la programmation du bloc.
- `packages/domaine/lib/src/maternite/mat_passerelles.dart` : dossier patient du nouveau-né (code de la séquence de la clinique, prénom provisoire, mère liée) et entrée au registre des naissances « à compléter » ; rattachement proposé (M9, M10) ; admission de la parturiente ; patiente perdue de vue et relance tracée ; alerte de dystocie et clôture du partogramme vers l'accouchement ; médecin constatant = médecin ; constantes de CPN structurées ; exports SONU et PTME (PTME sans aucune donnée nominative).
- Paramètres datés ajoutés au registre (famille « Hospitalisation ») : délai « perdue de vue », trois seuils de dystocie, borne des contractions, seuil d'Aldrete de sortie. **Toutes ces valeurs sont des propositions à valider** (aucun document de la clinique ne les fixe) et l'écran le dit.

## Écrans

- Admissions : service, médecin responsable (agents sortis exclus), contrôle de couverture, caution encaissée par l'opération de caisse « Caution d'hospitalisation » (un refus de la caisse est dit, la caution reste à verser), filtres service / médecin / couverture.
- Sorties : la caution disponible et sa déduction sont affichées avec la facture de sortie proposée.
- Lit libéré (sortie, sortie contre avis, transfert, décès) : « à nettoyer » et tâche de bionettoyage dans « RH → Sécurité et entretien ».
- Bons de pansement : un patient hospitalisé n'a plus de facture comptant ; les séances entrent à la feuille de soins (panier du séjour).
- Administration des traitements : contrôle d'allergie (`patControleAllergie`) ; levée motivée par le prescripteur seulement, tracée sur l'administration et au journal.
- CRO : modèle d'intervention, CIM-10, validation et verrouillage. CRH : import du séjour, CIM-10, verrouillage. CRA : Aldrete et sortie de SSPI. Glasgow : pupilles, niveau, alerte tracée. Surveillance : alerte au médecin de garde. Poste de soins : relève des consignes. Programmation du bloc : filtres avancés. Dossier opératoire : état du forfait au panier.
- Maternité : praticiens par la lecture unique `praticiens()` sans agent sorti ; accouchement → césarienne liée au bloc, registre des naissances, dossier du nouveau-né ; naissance → rattachement M9 / M10 en un clic ; partogramme → admission sur un lit de maternité, alerte de dystocie, clôture vers l'accouchement ; suivi → perdues de vue et relance ; CPN → tension structurée, envoi en caisse ; soins curatifs → admettre, facturer ; comptes rendus → certificats d'accouchement et de grossesse, verrouillage ; registre des décès → CIM-10, médecin constatant médecin, verrouillage, séjour clos et lit libéré.

## Ce qui reste

- Déduction de la caution AU RÈGLEMENT de la pièce (module caisse M8, hors de ce lot) : la caisse doit proposer un versement de type `caution_hospitalisation` (portant la caution consommée) dans la facture de sortie reçue.
- Imputation analytique « Maternité » (INT-MAT-05) non traitée.
- Planification familiale : déstockage FEFO avec numéro de lot non branché.
- Impressions par « Enregistrer sous » de la feuille de soins, des administrations, de la check-list OMS, de la surveillance, de la transfusion et du Glasgow : non ajoutées.
- La collection `praticiens()` du parcours patient (`m2/praticiens_commun.dart`) propose encore les agents sortis ; la maternité et l'hospitalisation les filtrent de leur côté.
