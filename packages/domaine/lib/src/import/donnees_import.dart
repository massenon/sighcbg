// ENGENDRÉ par prototype_html/build/vecteurs-import.js : référentiels de contrôle du module d'importation. Ne pas éditer.
/// Catégories d'articles (`D.CATEGORIES_PRODUIT`) : [identifiant, libellé].
const importCategoriesProduit = <List<String>>[
  ['medicament', 'Médicaments'],
  ['reactif', 'Réactifs de laboratoire'],
  ['conso_labo', 'Consommables de laboratoire'],
  ['conso_medical', 'Consommables médicaux'],
  ['fourniture', 'Fournitures administratives'],
  ['entretien', 'Produits d’entretien'],
  ['petit_materiel', 'Petit matériel médical'],
  ['immobilisation', 'Immobilisations'],
  // Ajout de la Direction du 08/12/2026 (hors maquette) : « Autre ». Les jeux d'import ne lisent plus cette liste : ils lisent la graine paramétrée
  // `libelles.m6.categoriesProduit` (`enumCategoriesProduit`), la même que la fiche article ; elle reste ici alignée sur elle.
  ['autre', 'Autre'],
];

/// Fonctions du personnel (`D.CAPACITES`).
const importFonctions = <String>['medecin', 'sage_femme', 'infirmier', 'aide_soignant', 'tsl', 'biologiste', 'accueil', 'caissiere', 'dispensatrice', 'direction', 'stock', 'comptable', 'securite', 'entretien', 'chauffeur', 'chirurgien'];

/// Groupes sanguins (`D.GROUPES_SANGUINS`).
const importGroupesSanguins = <String>['O+', 'O-', 'A+', 'A-', 'B+', 'B-', 'AB+', 'AB-'];

/// Journaux comptables (`D.JOURNAUX`) : [code, libellé].
const importJournaux = <List<String>>[
  ['ACH', 'Journal des achats'],
  ['VTE', 'Journal des ventes'],
  ['CAI', 'Journal de caisse-dépenses'],
  ['BQ', 'Journal de banque'],
  ['BQE', 'Journal de banque, dépenses'],
  ['SAL', 'Journal des salaires'],
  ['IMM', 'Journal des immobilisations'],
  ['OD', 'Journal des opérations diverses'],
  ['AN', 'Journal des à-nouveaux'],
];

/// Secteurs du catalogue des actes (`D.ACTES`).
/// Complétés le 24/11/2026 (build sans jeu : les tarifs sont vides, la liste ne peut plus se déduire d'eux) des trois secteurs que portent les prestations des classeurs de `docs/donnees-livrees/` :
/// Hospitalisation, Gynéco-obstétrique, Médecine du travail. Un secteur d'une prestation déjà au référentiel s'y ajoute encore (contexte du jeu « tarifs »).
const importSecteursActes = <String>['Médecine générale', 'Chirurgie', 'Maternité', 'Imagerie médicale', 'Soins et observation', 'Hospitalisation', 'Gynéco-obstétrique', 'Médecine du travail'];

/// Sections du laboratoire (`SIGH.labo.SECTIONS`) : [identifiant, libellé].
const importSectionsLabo = <List<String>>[
  ['hematologie', 'Hématologie'],
  ['serologie', 'Sérologie'],
  ['parasitologie', 'Parasitologie'],
  ['biochimie', 'Biochimie'],
  ['bacteriologie', 'Bactériologie'],
  ['hormonologie', 'Hormonologie'],
];

