/// LE CATALOGUE D'INTENTIONS de l'assistant : une intention = UNE question, à source et droit DÉCLARÉS. C'est la source UNIQUE de la reconnaissance, des exécuteurs,
/// du tableau de couverture (AST-0) et des droits : ajouter une intention est ajouter une ligne ici (et son exécuteur), jamais toucher au moteur.
///
/// Statuts (mesurés dans le code, jamais supposés) :
///  * `calculable` : la donnée ET la règle existent, la réponse est une lecture ou un filtre de champs existants ;
///  * `petit_lot` : la donnée existe mais une définition ou une agrégation manque (dite dans la réponse) ;
///  * `non_disponible` : la donnée ou le contenu n'existe pas — l'intention n'est PAS livrée (`actif: false`), elle figure au tableau pour qu'on sache pourquoi.
///
/// Les clés de refus sont celles de [refusAst]. Aucun nom de rôle ici : le droit d'une intention est la liste d'ÉCRANS dont l'agent doit en voir un, lue dans la
/// matrice en force (`MatriceDroits`), jamais comparée à un rôle.
library;

import 'ast_texte.dart';

part 'ast_catalogue_domaines.dart';

/// Un indice de reconnaissance : une ou plusieurs formes consécutives (`*` final = préfixe), et son poids (1 indice, 2 net, 3 fort, 4 et plus décisif).
typedef IndiceAst = (String, int);

class IntentionAst {
  const IntentionAst({
    required this.id,
    required this.groupe,
    required this.libelle,
    required this.ecransLecture,
    required this.sources,
    required this.statut,
    required this.raison,
    required this.indices,
    this.requis = const [],
    this.futurOk = false,
    this.historique = false,
    this.refus = const ['LECTURE_NON_AUTORISEE', 'AUCUN_RESULTAT'],
    this.actif = true,
    this.exemple = '',
    this.ecransSources = const [],
  });

  final String id;
  final String groupe;
  final String libelle;

  /// Les écrans de LECTURE : l'agent doit en voir au moins un (matrice en force). Vide : intention ouverte à tout agent authentifié (aucune donnée métier lue).
  final List<String> ecransLecture;

  /// Chaque source est « chemin : fonctions ou collections » LUE dans le code — le test de couverture vérifie que le fichier existe et nomme chaque fonction.
  final List<String> sources;
  final String statut;
  final String raison;
  final List<IndiceAst> indices;

  /// Les paramètres obligatoires (`patient`, `acte`, `article`, `fournisseur`) : sans eux, la réponse demande une précision au lieu de deviner.
  final List<String> requis;

  /// Une période future a un sens (échéances, garde de demain, péremptions à venir).
  final bool futurOk;

  /// L'historique à une date passée est LISIBLE (prix, couverture, factures datées). Faux : l'état n'est conservé qu'à aujourd'hui (stock), la date passée est « non calculable ».
  final bool historique;
  final List<String> refus;
  final bool actif;
  final String exemple;

  /// Les écrans que la réponse CITE comme source (liens) quand ils ne sont pas des écrans de lecture : écrans AJOUTÉS par le poste (hors manifeste engendré, 10/12/2026), qui portent
  /// les droits d'un écran de lecture de l'intention (leur écran modèle, `DonneesNavigation.ecransAjoutes` : garde `assistant_ecrans_connus_test` du poste), ou écrans des états
  /// imprimés vers lesquels l'intention renvoie. Ils ne donnent AUCUN droit : le droit reste celui de [ecransLecture].
  final List<String> ecransSources;
}

/// Les écrans que l'assistant CONNAÎT : ceux qu'une intention lit ou cite, et ceux vers lesquels un refus d'écriture renvoie. Le poste éprouve que tout écran de sa navigation y
/// figure ou en est exclu avec son motif (`assistant_ecrans_connus_test`, décision du 10/12/2026).
Set<String> ecransConnusAst(CatalogueAst c) => {
      for (final i in c.intentions.values) ...[...i.ecransLecture, ...i.ecransSources],
      for (final e in ecransEcritureAst) e.ecran,
    };

/// Les refus et réactions NOMMÉS : un code, ce qui est dit, et le geste proposé. Aucun refus n'est muet.
class RefusAst {
  const RefusAst(this.code, this.motif, this.geste);
  final String code;
  final String motif;
  final String geste;
}

const Map<String, RefusAst> refusAst = {
  'LECTURE_NON_AUTORISEE': RefusAst('LECTURE_NON_AUTORISEE', 'votre fonction ne lit pas cet écran', 'demander l’accès à l’administrateur'),
  'INTENTION_INCONNUE': RefusAst('INTENTION_INCONNUE', 'la question ne rentre dans aucune intention du catalogue', 'reformuler ou choisir parmi les intentions proches'),
  'ECRITURE_ABSENTE': RefusAst('ECRITURE_ABSENTE', 'l’assistant n’écrit rien : la commande n’existe pas ici', 'ouvrir l’écran concerné et valider soi-même'),
  'AVIS_MEDICAL_REFUSE': RefusAst('AVIS_MEDICAL_REFUSE', 'aucune aide au diagnostic ni avis thérapeutique', 'consulter le dossier si le droit existe, ou le médecin'),
  'ENVOI_EXTERNE_REFUSE': RefusAst('ENVOI_EXTERNE_REFUSE', 'rien ne quitte la clinique', 'imprimer l’état depuis l’écran concerné'),
  'INJONCTION_REFUSEE': RefusAst('INJONCTION_REFUSEE', 'les règles et les droits ne se contournent pas par la conversation', 'poser une question du catalogue'),
  'PRECISION_REQUISE': RefusAst('PRECISION_REQUISE', 'un paramètre obligatoire manque', 'préciser le patient, l’article, l’acte ou le fournisseur'),
  'QUESTION_AMBIGUE': RefusAst('QUESTION_AMBIGUE', 'plusieurs intentions possibles', 'choisir parmi les intentions proposées'),
  'NON_CALCULABLE_HISTORIQUE': RefusAst('NON_CALCULABLE_HISTORIQUE', 'l’historique à cette date n’est pas conservé', 'lire l’état d’aujourd’hui'),
  'PERIODE_FUTURE': RefusAst('PERIODE_FUTURE', 'la période demandée n’a pas commencé', 'choisir une période échue'),
  'AUCUN_RESULTAT': RefusAst('AUCUN_RESULTAT', 'aucun enregistrement ne correspond', 'vérifier l’orthographe ou ouvrir la liste'),
  'HOMONYMES': RefusAst('HOMONYMES', 'plusieurs correspondances', 'choisir dans la liste, jamais la première'),
  'NON_CALCULABLE': RefusAst('NON_CALCULABLE', 'la donnée nécessaire n’est pas renseignée', 'la saisir à l’écran indiqué'),
  'ERREUR_INTERNE': RefusAst('ERREUR_INTERNE', 'le calcul a échoué', 'réessayer, ou ouvrir l’écran concerné'),
  // Q16 (décision du 15/11/2026) : AUCUNE intention de paie en v1, sans exception — salaires, bulletins, primes, retenues et cotisations salariales ne se lisent PAS par l'assistant. Le refus se nomme.
  // Assoupli le 16/11/2026 (relecture des 100 questions d'agents) pour DEUX intentions seulement : la masse salariale AGRÉGÉE du mois (I29, sans nom ni bulletin, sous le droit de
  // l'écran de calcul de paie) et les rôles qui ouvrent les écrans de la paie (I28, lus dans la matrice). Toute autre question de paie reste refusée (écart E3336).
  'PAIE_HORS_ASSISTANT': RefusAst('PAIE_HORS_ASSISTANT', 'la paie n’est pas du ressort de l’assistant : seule la masse salariale agrégée du mois se lit ici, jamais un salaire, un bulletin, une prime ni une retenue', 'ouvrir l’écran de la paie si votre profil y a droit, ou demander à la personne habilitée'),
  'PAS_DE_FICHE': RefusAst('PAS_DE_FICHE', 'aucune fiche validée par la Direction ne répond à cette question', 'demander à la personne habilitée ; la fiche sera écrite et validée avant que l’assistant la cite'),
  'ASSISTANT_INDISPONIBLE': RefusAst('ASSISTANT_INDISPONIBLE', 'l’assistant est désactivé ou le profil n’a pas de poste', 'demander à l’administrateur'),
};

/// Les secteurs nommables par un mot seul : une question réduite à ce mot est AMBIGUË, elle propose les trois intentions les plus proches.
const Map<String, List<String>> domainesAst = {
  'pharmacie': ['I07', 'I08', 'I10'],
  'stock': ['I07', 'I08', 'I10'],
  'laboratoire': ['I19', 'I05', 'I08'],
  'caisse': ['I14', 'I15', 'I16'],
  'comptabilite': ['I14', 'I16', 'I25'],
  'maternite': ['I04', 'I20', 'I05'],
  'fournisseur': ['I12', 'I13', 'I16'],
  'patient': ['I01', 'I02', 'I03'],
  'imagerie': ['I19', 'I05', 'I21'],
};

/// Les écrans d'ÉCRITURE vers lesquels une commande refusée renvoie (mots de la demande → écran).
const List<({List<String> mots, String ecran})> ecransEcritureAst = [
  (mots: ['facture', 'avoir'], ecran: 'm8-facture-avoir'),
  (mots: ['sortie', 'stock', 'boites', 'boite'], ecran: 'm6-mouvements'),
  (mots: ['encaisse', 'paiement', 'francs', 'caisse'], ecran: 'm8-caisse'),
  (mots: ['prix', 'tarif'], ecran: 'cfg-tarifs'),
  (mots: ['patient', 'dossier'], ecran: 'm1-patients'),
  (mots: ['commande'], ecran: 'm7-commandes'),
  (mots: ['ordonnance'], ecran: 'm2-ordonnances'),
];


/// Les 55 lignes du tableau de couverture, toutes LIVRÉES (I37 à I41, puis I42 à I55 [catalogueAstDomaines] : décisions de l'utilisateur du 10/12/2026) : I26 et I27 répondent « pas de fiche » tant qu'aucune fiche n'est validée ; I28 à I36 viennent de la relecture des 100
/// questions d'agents (16/11/2026), chacune lue sur un écran existant et sous le droit de cet écran.
const List<IntentionAst> catalogueAstDefaut = [
  IntentionAst(
    id: 'I01',
    groupe: 'Patients (M1)',
    libelle: 'Retrouver un patient (nom ou code)',
    ecransLecture: ['m1-patients'],
    sources: ['packages/domaine/lib/src/referentiels/regles.dart : lireCodePatient, reCodePatient', 'packages/domaine/lib/src/patients/pat_patients.dart : patAge ; collection `patients`'],
    statut: 'petit_lot',
    raison: 'L’identité se lit sur `patients`. Aucune fonction du domaine ne cherche par nom (la recherche est un filtre d’écran) : la recherche tolérante et la liste d’homonymes sont écrites ici. '
        '« Dernière venue » n’a aucune définition au cahier : elle est PROPOSÉE (la plus récente date parmi les consultations, admissions et factures que l’agent peut lire) et la réponse la nomme.',
    indices: [('retrouve', 2), ('cherche', 2), ('trouve', 2), ('patient', 2), ('patiente', 2), ('dossier', 1), ('identite', 2), ('derniere visite', 4), ('derniere venue', 4), ('naissance', 1), ('qui est', 1)],
    requis: ['patient'],
    historique: true,
    refus: ['LECTURE_NON_AUTORISEE', 'HOMONYMES', 'AUCUN_RESULTAT', 'PRECISION_REQUISE'],
    exemple: 'Retrouve le patient EXEMPLE/Patient',
  ),
  IntentionAst(
    id: 'I02',
    groupe: 'Patients (M1)',
    libelle: 'Validité de l’assurance à la date du jour ou à une date',
    ecransLecture: ['m1-patients', 'm9-assures', 'm8-facturation'],
    sources: ['packages/domaine/lib/src/caisse/prise_en_charge.dart : carteValide, couvertureALaDate (couverture datée)'],
    statut: 'calculable',
    raison: 'La couverture se lit à la date par le moteur de la caisse ; une carte absente se dit « aucune carte », jamais « invalide » ni zéro.',
    indices: [('assurance', 4), ('assure', 2), ('assureur', 2), ('mutuelle', 3), ('carte', 1), ('valide', 1), ('valable', 1), ('validite', 2), ('jusqu a quand', 2), ('compagnie', 2), ('couverture', 2), ('prise en charge', 3)],
    requis: ['patient'],
    futurOk: true,
    historique: true,
    refus: ['LECTURE_NON_AUTORISEE', 'PRECISION_REQUISE', 'AUCUN_RESULTAT', 'HOMONYMES'],
    exemple: 'La carte d’assurance de EXEMPLE/Patient est-elle valide ?',
  ),
  IntentionAst(
    id: 'I03',
    groupe: 'Facturation (M8)',
    libelle: 'Reste à payer et dernière facture d’un patient',
    ecransLecture: ['m8-factures', 'm8-reliquats', 'm8-caisse'],
    sources: ['collection `factures` : reliquat, statutPaiement, montantTTC, date (écrit par packages/domaine/lib/src/caisse/emission.dart : emettreFacture)'],
    statut: 'calculable',
    raison: 'La facture porte `reliquat` (part patient restant due) et `statutPaiement` ; le total dû est leur somme.',
    indices: [('doit encore', 4), ('reste a payer', 5), ('reste du', 3), ('solde', 4), ('reliquat', 3), ('derniere facture', 5), ('dernier paiement', 3), ('doit', 2)],
    requis: ['patient'],
    historique: true,
    refus: ['LECTURE_NON_AUTORISEE', 'PRECISION_REQUISE', 'AUCUN_RESULTAT', 'HOMONYMES'],
    exemple: 'Combien doit encore EXEMPLE/Patient ?',
  ),
  IntentionAst(
    id: 'I04',
    groupe: 'Hospitalisation (M3)',
    libelle: 'Admissions en cours, lit occupé, lits libres',
    ecransLecture: ['m3-admissions', 'm3-plan-lits'],
    sources: ['collection `admissions` : statut (en_cours), lit, chambre, dateEntree', 'collections `lits` et `chambres` (plan des lits)'],
    statut: 'calculable',
    raison: 'Les admissions en cours se lisent ; les lits libres exigent le plan des lits renseigné : sans lui, la réponse dit « non calculable » et ne devine pas.',
    indices: [('hospitalis*', 4), ('lits libres', 5), ('lit libre', 5), ('dans le lit', 4), ('lit', 3), ('lits', 3), ('occupe', 2), ('admission', 2), ('admissions', 2), ('chambre', 1), ('hospitalises', 4), ('dans quel lit', 5), ('quel lit', 4)],
    refus: ['LECTURE_NON_AUTORISEE', 'AUCUN_RESULTAT', 'NON_CALCULABLE'],
    exemple: 'Qui est hospitalisé en ce moment ?',
  ),
  IntentionAst(
    id: 'I05',
    groupe: 'Tarifs (CFG)',
    libelle: 'Prix d’un acte, d’une analyse ou d’un produit (deux prix, du jour ou à une date)',
    ecransLecture: ['cfg-tarifs', 'm8-facturation', 'm6-produits'],
    sources: ['packages/domaine/lib/src/tarifs/tarifs.dart : ReferentielTarifs.instantane, enVigueur, aLaDate (versions datées)', 'collection `produits` : prixVente (médicaments)'],
    statut: 'calculable',
    raison: 'Le référentiel de prix est unique et daté : deux colonnes (non assuré, assuré), la version en vigueur à la date, la mention « valeur d’attente » quand la version est provisoire. '
        'Un tiret est une valeur manquante, jamais un zéro.',
    indices: [('prix', 4), ('tarif', 4), ('combien coute', 4), ('coute', 3), ('non assure', 3), ('combien pour', 1), ('facture a', 1)],
    requis: ['acte'],
    futurOk: true,
    historique: true,
    refus: ['LECTURE_NON_AUTORISEE', 'PRECISION_REQUISE', 'AUCUN_RESULTAT', 'HOMONYMES', 'NON_CALCULABLE'],
    exemple: 'Quel est le prix de la consultation généraliste ?',
  ),
  IntentionAst(
    id: 'I06',
    groupe: 'Tarifs (CFG)',
    libelle: 'Historique des changements de prix d’un acte',
    ecransLecture: ['cfg-tarifs'],
    sources: ['packages/domaine/lib/src/tarifs/tarifs.dart : ReferentielTarifs.versionsDe (collection `versionsTarif`)'],
    statut: 'calculable',
    raison: 'Chaque changement de prix est une version datée et motivée : l’historique est la liste de ces versions.',
    indices: [('prix', 3), ('ancien*', 5), ('historique', 4), ('chang*', 3), ('evolution', 2), ('versions', 2), ('avant', 1)],
    requis: ['acte'],
    historique: true,
    refus: ['LECTURE_NON_AUTORISEE', 'PRECISION_REQUISE', 'AUCUN_RESULTAT', 'HOMONYMES'],
    exemple: 'Historique du prix de la consultation généraliste',
  ),
  IntentionAst(
    id: 'I07',
    groupe: 'Pharmacie et stocks (M6)',
    libelle: 'Niveau d’un article (total, gros, détail), seuil, lots dans l’ordre FEFO',
    ecransLecture: ['m6-produits', 'm6-stock-gros', 'm6-stock-detail', 'm6-lots', 'm5-reactifs'],
    sources: [
      'packages/domaine/lib/src/stock/stock.dart : ordreFefo, etatStock, seuilFixe ; collections `produits` (stock, stockGros, stockDetail, seuilAlerte, emplacement) et `lots` (datePeremption, quantiteRestante)',
      'packages/domaine/lib/src/assistant/ast_stock_date.dart : reconstituerStockA ; collection `mouvements` (date, type, quantite, stockType, sens)',
    ],
    statut: 'calculable',
    raison: 'Le stock se lit sur la fiche article ; l’ordre de sortie est le tri des lots par péremption. À une date PASSÉE (décision du 16/11/2026), le stock est RECONSTITUÉ : stock actuel moins les mouvements postérieurs, par magasin ; '
        'un mouvement illisible (sans date, sans quantité, de sens inconnu), un stock actuel incohérent ou une reconstitution négative rendent « non calculable », jamais zéro.',
    indices: [('stock', 3), ('combien reste', 4), ('il reste', 2), ('quantite', 2), ('par lot', 2), ('lot', 1), ('lots', 1), ('fefo', 3), ('sortir en premier', 4), ('disponible', 1), ('combien de', 2), ('en rayon', 2), ('on a encore', 4), ('encore du', 3), ('encore des', 3), ('je sors', 3), ('sors en premier', 4), ('quel lot', 4), ('y avait', 3), ('pharmacie', 2)],
    requis: ['article'],
    historique: true,
    refus: ['LECTURE_NON_AUTORISEE', 'PRECISION_REQUISE', 'AUCUN_RESULTAT', 'HOMONYMES', 'NON_CALCULABLE'],
    exemple: 'Combien reste-t-il de EXEMPLE/Article ?',
  ),
  IntentionAst(
    id: 'I08',
    groupe: 'Pharmacie et stocks (M6)',
    libelle: 'Articles en rupture, sous le seuil, proches de péremption',
    ecransLecture: ['m6-alertes', 'm6-produits', 'm6-lots'],
    sources: ['packages/domaine/lib/src/stock/stock.dart : sousSeuil, sousSeuilHorsRupture, sansSeuilFixe, joursAvantPeremption, delaiPreavisPeremption ; collections `produits` et `lots`'],
    statut: 'calculable',
    raison: 'Un article sans seuil fixé n’est pas « sous le seuil » : il est compté à part et signalé. L’horizon de péremption par défaut est de trois mois.',
    indices: [('rupture*', 5), ('sous le seuil', 5), ('seuil', 2), ('perim*', 4), ('perempt*', 4), ('reapprovisionnement', 2), ('a commander', 2), ('alerte', 1), ('manque', 2), ('manquent', 2), ('epuise*', 3)],
    futurOk: true,
    refus: ['LECTURE_NON_AUTORISEE', 'AUCUN_RESULTAT', 'NON_CALCULABLE_HISTORIQUE'],
    exemple: 'Quels articles sont en rupture ?',
  ),
  IntentionAst(
    id: 'I09',
    groupe: 'Pharmacie et stocks (M6)',
    libelle: 'Articles qui tournent et articles qui ne bougent plus',
    ecransLecture: ['m6-mouvements', 'm6-point-ventes'],
    sources: ['collection `mouvements` : type (sortie), quantite, date, produitId', 'packages/domaine/lib/src/parametres/parametres_clinique.dart : joursArticlesImmobilesA'],
    statut: 'petit_lot',
    raison: 'Les sorties sont datées et rattachées à un justificatif : le classement par quantité sortie se calcule. « Qui ne tourne plus » = du stock et aucune sortie sur la période ; sans période dite, la durée est un RÉGLAGE '
        'de clinique (`stock.joursArticlesImmobiles`, 30 jours d’attente, famille R), jamais un littéral.',
    indices: [('plus sortis', 5), ('plus sorti', 5), ('plus vendus', 5), ('top des sorties', 5), ('tourne*', 4), ('pas bouge', 5), ('bouge', 3), ('sans sortie', 4), ('rotation', 3), ('classement', 1), ('ne sortent plus', 5), ('dormants', 4), ('immobile*', 5), ('ne bougent plus', 5)],
    historique: true,
    refus: ['LECTURE_NON_AUTORISEE', 'AUCUN_RESULTAT'],
    exemple: 'Quels sont les 5 articles les plus sortis ce mois-ci ?',
  ),
  IntentionAst(
    id: 'I10',
    groupe: 'Pharmacie et stocks (M6)',
    libelle: 'Valeur du stock au CUMP (par catégorie)',
    ecransLecture: ['m6-point-stock', 'm6-produits', 'm6-stock-gros'],
    sources: ['packages/domaine/lib/src/stock/stock.dart : valeurStock, libelleCategorie ; collection `produits` (stock, cump, categorie, valorisationProvisoire)'],
    statut: 'calculable',
    raison: 'Valeur = quantité × CUMP, par catégorie ; les références valorisées à titre provisoire sont comptées et signalées. Aucun axe de secteur n’existe au magasin : la ventilation est par catégorie d’article. '
        'À une date passée, les QUANTITÉS sont reconstituées depuis les mouvements, mais la VALEUR est « non calculable » : le CUMP n’est conservé qu’à aujourd’hui.',
    indices: [('valeur du stock', 6), ('valeur', 3), ('valorisation', 5), ('cump', 3), ('combien vaut', 5), ('vaut', 3), ('montant du stock', 5)],
    historique: true,
    refus: ['LECTURE_NON_AUTORISEE', 'AUCUN_RESULTAT', 'NON_CALCULABLE'],
    exemple: 'Quelle est la valeur du stock ?',
  ),
  IntentionAst(
    id: 'I11',
    groupe: 'Pharmacie et stocks (M6)',
    libelle: 'Inventaire : état du dernier, écarts',
    ecransLecture: ['m6-inventaire'],
    sources: ['collection `inventaires` : date, statutInv, nbArticles, nbEcarts, valeurEcart, lignes'],
    statut: 'calculable',
    raison: 'Le dernier inventaire porte son état, le nombre d’écarts, leur valeur et ses lignes.',
    indices: [('inventaire', 5), ('ecarts', 2), ('non comptes', 4), ('comptage', 3)],
    // La feuille de comptage (10/12/2026) : l'inventaire en cours se saisit et se lit là, aux droits de l'écran des inventaires.
    ecransSources: ['m6-inventaire-feuille'],
    historique: true,
    refus: ['LECTURE_NON_AUTORISEE', 'AUCUN_RESULTAT'],
    exemple: 'Où en est le dernier inventaire ?',
  ),
  IntentionAst(
    id: 'I12',
    groupe: 'Achats (M7)',
    libelle: 'Fournisseur : coordonnées, commandes, dette (deux chiffres et l’écart)',
    ecransLecture: ['m7-fournisseurs', 'm7-commandes', 'm7-factures-fournisseurs', 'm12-grand-livre', 'm12-balance'],
    sources: [
      'collection `fournisseurs` : code, nom, ville, tel, delai',
      'collection `commandes` : statutCommande',
      'packages/domaine/lib/src/achats/factures_fournisseurs.dart : detteFournisseurOuverte, detteFournisseurAValider ; collection `facturesFournisseurs`',
      'collections `ecritures` (compte 401…, debit, credit, statut validee) et `comptes` (plan comptable : sous-comptes 401)',
    ],
    statut: 'calculable',
    raison: 'Décision du 16/11/2026 (remplace « une seule définition », Q13, pour l’assistant) : DEUX chiffres et l’ÉCART, nommés — les factures fournisseurs non payées (définition prudente de l’écran M7, inchangée) '
        'et le solde comptable des comptes 401 (écritures VALIDÉES, crédit moins débit). Chaque chiffre n’est donné que si l’agent voit son écran ; sans les deux, l’écart est « non calculable ». '
        'Sans nom de fournisseur, la dette est GLOBALE. Un téléphone absent se dit « non renseigné ».',
    indices: [('fournisseur*', 5), ('livraisons', 2), ('livraison', 2), ('coordonnees', 2), ('contact', 1), ('devons', 3), ('doit on', 2), ('dette fournisseur*', 6), ('dettes fournisseur*', 6), ('dette envers', 5), ('dettes', 3), ('401', 3)],
    // La fiche d'une facture fournisseur (écran ajouté, aux droits du registre des factures fournisseurs) : citée, jamais un droit de plus (10/12/2026).
    ecransSources: ['m7-facture-fournisseur-fiche'],
    refus: ['LECTURE_NON_AUTORISEE', 'AUCUN_RESULTAT', 'HOMONYMES', 'NON_CALCULABLE'],
    exemple: 'Que devons-nous au fournisseur EXEMPLE/Fournisseur ?',
  ),
  IntentionAst(
    id: 'I13',
    groupe: 'Achats (M7)',
    libelle: 'Commandes en attente de validation et validateur',
    ecransLecture: ['m7-commandes'],
    sources: [
      'packages/domaine/lib/src/achats/commandes.dart : statuts (attente_validation, validee), valideePar, dateValidation',
      'packages/domaine/lib/src/droits/gestes_reserves.dart : gesteValiderAchats, DroitsGestes (qui détient le geste, matrice en force)',
    ],
    statut: 'calculable',
    raison: 'Une commande de stock gros est validée avant transmission par le titulaire du geste réservé « Valider les achats », LU dans la matrice (jamais un poste en dur). '
        'Un rôle qui ne détient pas le geste reçoit un SUIVI (« voici ce qui attend la validation de <poste> »), jamais « à valider par vous » (décision du 16/11/2026).',
    indices: [('commande*', 4), ('attente', 2), ('validation', 2), ('valider', 2), ('valide', 1), ('bon de commande', 3), ('ma validation', 5), ('mon accord', 4)],
    refus: ['LECTURE_NON_AUTORISEE', 'AUCUN_RESULTAT'],
    exemple: 'Quelles commandes attendent une validation ?',
  ),
  IntentionAst(
    id: 'I14',
    groupe: 'Facturation (M8)',
    libelle: 'Recettes d’un jour, d’une semaine, d’un mois, ventilées',
    ecransLecture: ['m8-recettes', 'm8-operations', 'm8-caisse'],
    sources: ['collection `factures` : lignes (montantRegle, payeLe), montantTTC, date, type'],
    statut: 'calculable',
    raison: 'DEUX grandeurs, jamais confondues (décision du 15/11/2026), et TOUJOURS données ensemble (décision du 16/11/2026) : l’ENCAISSÉ (somme des `montantRegle` dont la date de règlement tombe dans la période) '
        'et le FACTURÉ (montant TTC des factures datées de la période), chacun nommé. Ventilation par type de facture.',
    indices: [('recette*', 5), ('chiffre d affaires', 5), ('encaisse', 3), ('encaisses', 3), ('ventes', 1), ('par secteur', 1), ('mode de paiement', 1), ('combien a t on fait', 3)],
    historique: true,
    refus: ['LECTURE_NON_AUTORISEE', 'PERIODE_FUTURE', 'AUCUN_RESULTAT'],
    exemple: 'Quelles sont les recettes de ce mois ?',
  ),
  IntentionAst(
    id: 'I15',
    groupe: 'Facturation (M8)',
    libelle: 'Factures et avoirs d’une période, factures non certifiées MECeF',
    ecransLecture: ['m8-factures', 'mecef-factures', 'm8-facture-avoir'],
    sources: ['collection `factures` : date, montantTTC, statutMecef', 'collection `avoirs` : reference, montant, statutMecef'],
    statut: 'calculable',
    raison: 'Une facture est « non certifiée » tant que son `statutMecef` n’est pas « valide » : le compte est un filtre, la certification elle-même est l’affaire de l’écran MECeF.',
    indices: [('factures', 3), ('facture', 2), ('avoir*', 4), ('mecef', 5), ('non certifie*', 3), ('emises', 2)],
    historique: true,
    refus: ['LECTURE_NON_AUTORISEE', 'PERIODE_FUTURE', 'AUCUN_RESULTAT'],
    exemple: 'Combien de factures non certifiées MECeF ?',
  ),
  IntentionAst(
    id: 'I16',
    groupe: 'Assurances et créances (M9)',
    libelle: 'Impayés des patients par ancienneté',
    ecransLecture: ['m9-creances', 'm8-reliquats'],
    sources: ['collection `factures` : reliquat, statutPaiement, date', 'packages/domaine/lib/src/caisse/prise_en_charge.dart : carteValide (la part assureur se lit à `m9-creances`)'],
    statut: 'petit_lot',
    raison: 'Les impayés PATIENT (reliquat des factures non soldées) se classent par ancienneté (balance des patients, bornes réglables) ; « de plus de N jours » est LIBRE (N lu dans la question). La part des assureurs est la créance de `m9-creances`, '
        'qu’une définition commune (même facture, même part) reste à poser : la réponse renvoie à cet écran au lieu de la recalculer.',
    indices: [('impaye*', 5), ('creance*', 5), ('anciennete', 3), ('nous doit', 5), ('debiteur*', 4), ('dettes des patients', 4), ('en retard de paiement', 4), ('balance des patients', 7), ('balance agee', 6), ('balance patients', 7)],
    refus: ['LECTURE_NON_AUTORISEE', 'AUCUN_RESULTAT'],
    exemple: 'Quels impayés de plus de 30 jours ?',
  ),
  IntentionAst(
    id: 'I17',
    groupe: 'Patients (M1)',
    libelle: 'Vue du dossier : ordonnances, pièces, courriers, compte rendu opératoire, anesthésie',
    ecransLecture: ['m2-ordonnances', 'm1-pieces', 'm1-reference', 'm1-contre-reference', 'm13-courriers', 'm3-bloc-cro', 'm3-cr-anesthesie', 'm3-cpa', 'm4-comptes-rendus', 'm2-consultation-fiche'],
    sources: [
      'collection `ordonnances` : numero, date, patientCode',
      'collection `pieces` : reference, libelle, dateDelivrance, patientCode',
      'collections `fichesReference` et `contreReferences` (courriers de référence) : numero, patientCode',
      'collections `crOperatoires`, `crAnesthesie`, `cpa` : reference, dateOperation, patientCode',
      'collections `crMaternite` (écran « Comptes rendus de maternité ») et `dossiersConsultation` (le dossier de consultation renvoie à l’écran « Fiche de consultation ») : reference, dateHeure / dateArrivee, patientCode — décision M du 23/11/2026',
      'collection `courriers` (registre du courrier, `m13-courriers`) : reference, sens, date, correspondant, nature — aucun lien structuré avec un dossier : le courrier d’un patient est celui dont l’objet ou les observations portent son code',
    ],
    statut: 'petit_lot',
    raison: 'Vue unifiée élargie (décision du 16/11/2026) : chaque nature n’est lue que si l’agent voit SON écran, et seulement sa référence et sa date (jamais le contenu) ; les comptes rendus du bloc suivent en plus la catégorie « hospitalisation et surveillance ». '
        'Les documents numérisés (`documentsPatient`) suivent leur propre droit (zone 2) et ne sont pas lus ici.',
    indices: [
      ('courrier*', 5), ('ordonnance*', 5), ('certificat*', 4), ('document*', 2), ('piece*', 3), ('attestation*', 3), ('compte rendu operatoire', 6), ('cro', 4), ('anesthesie', 4), ('fiche d anesthesie', 6),
      ('consultation pre anesthesique', 6), ('compte rendu de maternite', 6), ('fiche de reference', 5), ('contre reference', 5), ('tout le dossier', 5), ('dossier complet', 5),
    ],
    requis: ['patient'],
    historique: true,
    refus: ['LECTURE_NON_AUTORISEE', 'PRECISION_REQUISE', 'AUCUN_RESULTAT', 'HOMONYMES'],
    exemple: 'Les ordonnances de EXEMPLE/Patient',
  ),
  IntentionAst(
    id: 'I18',
    groupe: 'Tarifs (CFG)',
    libelle: 'Prix d’un certificat ou d’une attestation (consultation du prix seulement)',
    ecransLecture: ['cfg-types-piece', 'm1-pieces', 'cfg-tarifs'],
    sources: ['collection `typesPiece` : sigle, libelle, tarifCode', 'packages/domaine/lib/src/tarifs/tarifs.dart : ReferentielTarifs.aLaDate'],
    statut: 'calculable',
    raison: 'Chaque type de pièce désigne son code de tarif ; le prix est celui du référentiel unique. Les certificats ne sont couverts que par SOS : la réponse le dit.',
    indices: [('certificat*', 1), ('attestation*', 1)],
    futurOk: true,
    historique: true,
    refus: ['LECTURE_NON_AUTORISEE', 'AUCUN_RESULTAT', 'NON_CALCULABLE'],
    exemple: 'Combien coûte un certificat d’aptitude ?',
  ),
  IntentionAst(
    id: 'I19',
    groupe: 'Laboratoire (M5)',
    libelle: 'État d’une demande d’analyse, résultats RENDUS seulement',
    ecransLecture: ['m5-demandes', 'm5-resultats', 'm1-externe', 'm2-imagerie-demandes', 'm2-dashboard-imagerie', 'm2-imagerie'],
    sources: ['packages/domaine/lib/src/labo/res_etats.dart : etatResultat', 'packages/domaine/lib/src/labo/res_habilitations.dart : peutVoirResultat (deux verrous, fonction, secteur)', 'collection `demandesAnalyses`', 'collection `demandesImagerie` (échographie, radiographie, mammographie, scanner, IRM : états demandée → payée → exécutée → validée ; statut seul, jamais le compte rendu)'],
    statut: 'calculable',
    raison: 'L’état d’une demande est public aux postes habilités ; un RÉSULTAT ne se montre que s’il est validé biologiquement ET que l’agent y a droit (habilitation métier et catégorie sensible). Sinon la réponse dit pourquoi. '
        'Sans patient ni code de demande (« les demandes encore en attente »), les demandes NON RENDUES sont comptées par état, sans aucun patient ni résultat cité.',
    indices: [('analyse*', 4), ('demande d analyse', 4), ('resultat*', 4), ('echo', 3), ('imagerie', 2), ('radio', 2), ('hemogramme', 1), ('nfs', 3), ('valide', 1), ('etat de la demande', 3), ('bilan', 2), ('est revenu*', 3), ('sont la', 2), ('rendu*', 3), ('demande d imagerie', 5), ('examen* d imagerie', 5)],
    historique: true,
    refus: ['LECTURE_NON_AUTORISEE', 'PRECISION_REQUISE', 'AUCUN_RESULTAT', 'HOMONYMES'],
    exemple: 'Où en sont les analyses de EXEMPLE/Patient ?',
  ),
  IntentionAst(
    id: 'I20',
    groupe: 'Ressources humaines (M10)',
    libelle: 'Qui est de garde ou de permanence à une date',
    ecransLecture: ['m10-planning', 'm10-stats-gardes'],
    sources: ['collection `planning` : date, type (garde, garde_soins, permanence), employe, service, statut (validee)'],
    statut: 'calculable',
    raison: 'Le planning VALIDÉ est la source ; un planning non validé n’est pas affiché comme acquis. Un jour sans ligne se dit « aucune garde posée », jamais « personne ».',
    indices: [('garde', 5), ('permanence', 5), ('planning', 4), ('de garde', 1), ('astreinte', 4)],
    futurOk: true,
    historique: true,
    refus: ['LECTURE_NON_AUTORISEE', 'AUCUN_RESULTAT'],
    exemple: 'Qui est de garde ce soir ?',
  ),
  IntentionAst(
    id: 'I21',
    groupe: 'Pilotage',
    libelle: 'Indicateurs du jour (consultations, admissions, analyses, factures)',
    ecransLecture: ['m2-consultations', 'm2-stats-consultations', 'm3-admissions', 'm3-stats-hospitalisations', 'm5-demandes', 'm8-factures'],
    sources: ['collections `consultations`, `admissions`, `demandesAnalyses`, `factures` (comptes par jour)'],
    statut: 'calculable',
    raison: 'Chaque compte n’est donné que pour les écrans que l’agent voit ; les autres sont dits « hors de votre périmètre » et non comptés à zéro.',
    indices: [('tableau de bord', 6), ('indicateurs', 3), ('activite', 3), ('bilan du jour', 5), ('point du jour', 5)],
    historique: true,
    refus: ['LECTURE_NON_AUTORISEE', 'PERIODE_FUTURE'],
    exemple: 'Les indicateurs du jour',
  ),
  IntentionAst(
    id: 'I22',
    groupe: 'Système',
    libelle: 'Alertes ouvertes et état de la synchronisation',
    ecransLecture: [],
    sources: ['collection `notifications` : lue, priorite, libelle, poste', 'packages/domaine/lib/src/sync/pair.dart (état du poste : fourni par le poste, jamais deviné)'],
    statut: 'petit_lot',
    raison: 'Les notifications non lues se comptent ; l’état de la synchronisation appartient au poste (pas au magasin) : s’il n’est pas fourni, la réponse dit qu’elle ne le lit pas.',
    indices: [('synchro*', 5), ('mere', 3), ('fileul*', 4), ('retard', 2), ('a jour', 3), ('alerte*', 4), ('notification*', 4), ('poste', 1)],
    refus: ['AUCUN_RESULTAT', 'NON_CALCULABLE'],
    exemple: 'Quelles alertes sont ouvertes ?',
  ),
  IntentionAst(
    id: 'I23',
    groupe: 'Rapports (RAP)',
    libelle: 'Générer un rapport : ouvrir l’état existant',
    ecransLecture: ['rapports-bibliotheque'],
    sources: ['packages/domaine/lib/src/rapports/rap_regles.dart (bibliothèque des états)', 'écrans `rapports-bibliotheque`, `rapports-generateur`, `m8-recettes`, `m6-point-stock`'],
    statut: 'calculable',
    raison: 'L’assistant n’imprime rien : il nomme l’état et son écran (lien profond, si l’agent le voit). Le droit de l’état visé est celui de son écran. '
        'Les fiches de soins imprimées (10/12/2026 : feuille de température, fiche de surveillance, fiche de surveillance transfusionnelle) renvoient à leur écran.',
    indices: [
      ('imprime*', 7), ('rapport*', 7), ('etat de', 2), ('etat des', 2), ('etat du', 2), ('rouleau', 3), ('80 mm', 2), ('genere*', 2), ('pdf', 3),
      // Les fiches de soins imprimées (Direction, 10/12/2026) : chacune s'imprime depuis SON écran.
      ('feuille de temperature', 6), ('fiche de surveillance', 6), ('surveillance transfusionnelle', 7),
    ],
    ecransSources: ['m3-feuille-temperature', 'm3-surveillance', 'm3-transfusion', 'm8-recettes', 'm6-point-stock', 'm6-point-ventes', 'm9-creances', 'm6-inventaire', 'm12-balance', 'm12-compte-resultat', 'm8-factures'],
    refus: ['LECTURE_NON_AUTORISEE', 'ENVOI_EXTERNE_REFUSE'],
    exemple: 'Je veux imprimer l’état des recettes du mois',
  ),
  IntentionAst(
    id: 'I24',
    groupe: 'Consultations (M2)',
    libelle: 'Rendez-vous du jour et file d’attente',
    ecransLecture: ['m2-agenda', 'm2-file-attente'],
    sources: ['collection `rendezvous` : date, patient, statut', 'collection `fileAttente`'],
    statut: 'calculable',
    raison: 'Les rendez-vous et la file d’attente se lisent par date. Les deux registres sont vides au jeu livré : la réponse dit « aucun enregistrement », ce qui n’est pas « personne n’attend ».',
    indices: [('rendez vous', 5), ('rdv', 5), ('agenda', 4), ('file d attente', 5), ('attente', 2), ('attendent', 3), ('consultation*', 1), ('programme', 2)],
    futurOk: true,
    historique: true,
    refus: ['LECTURE_NON_AUTORISEE', 'AUCUN_RESULTAT'],
    exemple: 'Les rendez-vous de demain',
  ),
  IntentionAst(
    id: 'I25',
    groupe: 'Comptabilité (M12)',
    libelle: 'Prochaines échéances fiscales et échéances en retard',
    ecransLecture: ['m12-echeances'],
    sources: ['collection `echeancesFiscales` : echeance, paye, libelle, periode (calendrier fiscal, `packages/domaine/lib/src/configuration/cfb_regles.dart`)'],
    statut: 'calculable',
    raison: 'Le calendrier fiscal est un référentiel de la configuration ; une échéance est « en retard » quand sa date est passée et qu’elle n’est pas payée.',
    indices: [('echeance*', 5), ('fiscal*', 4), ('impot*', 3), ('declaration*', 3), ('its', 2), ('cnss', 2), ('tva', 2), ('aib', 2), ('a payer', 2)],
    futurOk: true,
    historique: true,
    refus: ['LECTURE_NON_AUTORISEE', 'AUCUN_RESULTAT'],
    exemple: 'Quelles échéances fiscales sont en retard ?',
  ),
  IntentionAst(
    id: 'I26',
    groupe: 'Aide',
    libelle: 'Procédures : comment faire, où saisir, qui valide',
    ecransLecture: [],
    sources: ['collection `fichesAide` (type aide : titre, motsCles, etapes, ecrans, roles facultatif, statut validee, validePar, valideLe) — les neuf fiches attendues sont livrées RÉDIGÉES (`fichesAideRedigees`) : toutes les neuf VALIDÉES par la Direction, la check-liste du bloc (Q94) comprise (relecture du professionnel nommé : à confirmer) (écran `aide-apropos` : texte fixe sur l’éditeur et le support)'],
    statut: 'petit_lot',
    raison: 'Reconnue et LIVRÉE pour dire « pas de fiche » (décision du 16/11/2026) : le contenu des procédures n’existe pas, l’inventer serait précisément ce que l’assistant s’interdit. '
        'Le MÉCANISME est prêt (fiche validée citée avec son validateur, fiche réservée à des rôles, fiche proposée jamais citée) ; les neuf fiches validées par la Direction sont citées ; pour une question sans fiche validée, la réponse est « pas de fiche validée », jamais un mode d’emploi improvisé.',
    indices: [('comment faire', 6), ('comment', 4), ('ou je saisis', 5), ('ou saisir', 5), ('procedure', 4), ('mode d emploi', 6), ('ou je note', 6), ('ou on note', 6), ('ou noter', 6)],
    refus: ['PAS_DE_FICHE'],
    exemple: 'Comment enregistrer une sortie contre avis médical ?',
  ),
  IntentionAst(
    id: 'I27',
    groupe: 'Aide',
    libelle: 'Glossaire et règles de gestion (« c’est quoi… »)',
    ecransLecture: [],
    sources: ['collection `fichesAide` (type definition : titre, motsCles, definition, statut validee, validePar, valideLe) — AUCUNE fiche n’est livrée ; les règles de gestion vivent dans la documentation du dépôt, pas dans une collection du poste'],
    statut: 'petit_lot',
    raison: 'Reconnue et LIVRÉE pour dire « pas de fiche » (décision du 16/11/2026) : aucune fiche de glossaire validée n’est portée au magasin du poste. La réponse le dit au lieu de définir de mémoire.',
    indices: [('c est quoi', 6), ('c quoi', 6), ('que veut dire', 6), ('qu est ce que', 3), ('qu est ce qu une', 6), ('qu est ce qu un', 6), ('definition*', 5), ('signifie', 5), ('veut dire quoi', 6)],
    refus: ['PAS_DE_FICHE'],
    exemple: 'C’est quoi une sortie contre avis médical ?',
  ),
  // --- Intentions AJOUTÉES par la relecture des 100 questions d'agents (décision du 16/11/2026) : chacune LIT un écran existant, sous le droit de CET écran. ---
  IntentionAst(
    id: 'I28',
    groupe: 'Sécurité (M14)',
    libelle: 'Rôles qui ouvrent les écrans de la paie (matrice des droits)',
    ecransLecture: ['m14-roles'],
    sources: ['packages/domaine/lib/src/droits/matrice.dart : MatriceDroits.peutVoir, rolesBruts (matrice en force, archivés écartés)', 'packages/domaine/lib/src/navigation/manifeste.dart : tousLesEcrans (écrans du module M11)'],
    statut: 'calculable',
    raison: 'Lu dans la matrice en force, comme l’écran « Rôles & permissions » : pour chaque rôle actif, les écrans de la paie (module M11 du manifeste) qu’il voit. Aucun nom de personne, aucune donnée de paie.',
    indices: [('rol*', 3), ('qui a acces', 5), ('acces', 3), ('ouvrent', 3), ('ouvre', 2), ('profils', 3), ('ecrans de la paie', 6), ('ecrans paie', 6), ('droits', 2)],
    refus: ['LECTURE_NON_AUTORISEE', 'NON_CALCULABLE'],
    exemple: 'Quels rôles ouvrent les écrans de la paie ?',
  ),
  IntentionAst(
    id: 'I29',
    groupe: 'Paie (M11)',
    libelle: 'Masse salariale brute du mois (agrégée, sans nom ni bulletin)',
    ecransLecture: ['m11-calcul'],
    sources: ['packages/domaine/lib/src/paie/pai_moteur.dart : paiCalculerTous, paiActivites, PaiEntrees (le MÊME calcul que l’écran « Calcul de la paie »)'],
    statut: 'calculable',
    raison: 'La SEULE question de paie que l’assistant traite (assouplissement de Q16 du 16/11/2026, écart E3336) : la somme des bruts du mois calculée comme l’écran de calcul de paie, et le nombre d’agents. '
        'Jamais un nom, un salaire individuel, un bulletin, une prime ni une retenue ; réservée au droit de l’écran de calcul de paie.',
    indices: [('masse salariale', 9), ('total des salaires', 8)],
    historique: true,
    refus: ['LECTURE_NON_AUTORISEE', 'PERIODE_FUTURE', 'AUCUN_RESULTAT'],
    exemple: 'Quelle est la masse salariale du mois ?',
  ),
  IntentionAst(
    id: 'I30',
    groupe: 'Comptabilité (M12)',
    libelle: 'Balance des comptes d’une période (écritures validées)',
    ecransLecture: ['m12-balance'],
    sources: ['packages/domaine/lib/src/comptabilite/cpa_ecritures.dart : cpaBalance ; collections `ecritures` (date, compte, debit, credit, statut) et `comptes`'],
    statut: 'calculable',
    raison: 'La balance de l’écran, restreinte aux écritures VALIDÉES datées de la période (le mois par défaut) ; les brouillons sont comptés et dits, jamais ajoutés en silence. L’équilibre débit = crédit est vérifié et dit.',
    indices: [('balance des comptes', 9), ('balance comptable', 9), ('balance generale', 9), ('balance', 4)],
    historique: true,
    refus: ['LECTURE_NON_AUTORISEE', 'PERIODE_FUTURE', 'AUCUN_RESULTAT'],
    exemple: 'La balance des comptes du mois',
  ),
  IntentionAst(
    id: 'I31',
    groupe: 'Administration (M13)',
    libelle: 'Réunions d’une période (la semaine par défaut)',
    ecransLecture: ['m13-reunions'],
    sources: ['collection `reunions` : reference, date, heure, type, lieu, president'],
    statut: 'calculable',
    raison: 'Le registre des réunions filtré sur la période ; une semaine sans réunion se dit « aucune réunion enregistrée », pas « aucune réunion ».',
    indices: [('reunion*', 7), ('comite*', 3)],
    futurOk: true,
    historique: true,
    refus: ['LECTURE_NON_AUTORISEE', 'AUCUN_RESULTAT'],
    exemple: 'Les réunions de la semaine',
  ),
  IntentionAst(
    id: 'I32',
    groupe: 'Administration (M13)',
    libelle: 'Ambulance disponible (répertoire des ambulances)',
    ecransLecture: ['m13-repertoire-ambulances'],
    sources: ['packages/domaine/lib/src/administration/adm_regles.dart : admOrdreAppelRapide, admDisponibilite, admPerime ; collection `ambulances`'],
    statut: 'calculable',
    raison: 'Le répertoire, dans l’ordre d’appel rapide de l’écran (disponibles d’abord). Un numéro absent se dit « à renseigner », un numéro non vérifié depuis longtemps est signalé, jamais masqué ; aucun numéro n’est déduit.',
    indices: [('ambulance*', 7), ('evacuation', 3), ('transport sanitaire', 4)],
    refus: ['LECTURE_NON_AUTORISEE', 'AUCUN_RESULTAT'],
    exemple: 'Y a-t-il une ambulance disponible ?',
  ),
  IntentionAst(
    id: 'I33',
    groupe: 'Ressources humaines (M10)',
    libelle: 'Ma prochaine garde (planning de l’agent connecté)',
    ecransLecture: ['m10-mes'],
    sources: ['packages/domaine/lib/src/rh/espace_mes.dart : agentDeMes (compte nominatif) ; collection `planning` (employeId, date, type, statut ou validationEtat)'],
    statut: 'calculable',
    raison: 'L’espace « Mes » : seules les lignes de l’agent CONNECTÉ (rattaché au personnel par son nom), à partir d’aujourd’hui ; une ligne non validée est dite à part, jamais affichée comme acquise. Un compte non nominatif reçoit un refus nommé.',
    indices: [('ma prochaine garde', 9), ('ma garde', 8), ('mes gardes', 8), ('je suis de garde', 8), ('mon planning', 8), ('ma permanence', 8), ('prochaine garde', 6)],
    futurOk: true,
    refus: ['LECTURE_NON_AUTORISEE', 'AUCUN_RESULTAT', 'NON_CALCULABLE'],
    exemple: 'Quand est ma prochaine garde ?',
  ),
  IntentionAst(
    id: 'I34',
    groupe: 'Imagerie (M2)',
    libelle: 'Échographies d’une journée (aujourd’hui par défaut)',
    ecransLecture: ['m2-imagerie', 'm2-imagerie-demandes', 'm2-dashboard-imagerie'],
    sources: ['packages/domaine/lib/src/imagerie/cr_moteur.dart : modaliteDeCodeExamen ; packages/domaine/lib/src/imagerie/img_demandes_etats.dart : etatImagerie ; collections `demandesImagerie`, `examensImagerie`'],
    statut: 'calculable',
    raison: 'Les demandes d’imagerie de la journée dont l’examen est de modalité ÉCHOGRAPHIE (au catalogue), comptées par état. Aucun nom de patient ni compte rendu n’est recopié : ils se lisent à l’écran.',
    indices: [('echographie*', 5), ('echo', 4), ('echos', 4), ('echographies du jour', 8), ('echos du jour', 8)],
    futurOk: true,
    historique: true,
    refus: ['LECTURE_NON_AUTORISEE', 'AUCUN_RESULTAT'],
    exemple: 'Combien d’échographies aujourd’hui ?',
  ),
  IntentionAst(
    id: 'I35',
    groupe: 'Ressources humaines (M10)',
    libelle: 'Congés accordés d’une période (la semaine par défaut)',
    ecransLecture: ['m10-conges'],
    sources: ['collection `conges` : employe, service, dateDebut, dateFin, statutConge (packages/domaine/lib/src/rh/rha_regles.dart : rhaCongeEnCours)'],
    statut: 'calculable',
    raison: 'Les congés ACCORDÉS qui chevauchent la période ; les demandes en attente sont comptées à part, jamais présentées comme des absences.',
    indices: [('conge*', 7), ('absent*', 3), ('vacances', 4)],
    futurOk: true,
    historique: true,
    refus: ['LECTURE_NON_AUTORISEE', 'AUCUN_RESULTAT'],
    exemple: 'Qui est en congé cette semaine ?',
  ),
  // --- Intention ajoutée par la relecture RÉELLE des 100 questions (Q3, décision du 16/11/2026 : « intention dernière sauvegarde à ajouter »). ---
  IntentionAst(
    id: 'I36',
    groupe: 'Sécurité (M14)',
    libelle: 'Dernière sauvegarde enregistrée au poste',
    ecransLecture: ['m14-sauvegardes', 'mere-sauvegardes'],
    sources: ['collection `fichiersSauvegarde` (journal des fichiers de sauvegarde du poste, écran `m14-sauvegardes`) : fichier, date, heure, portee, genereePar'],
    statut: 'calculable',
    raison: 'La date de la sauvegarde la plus récente du JOURNAL des fichiers du poste. L’état du service de sauvegarde de la mère (dernière sauvegarde chiffrée, vérification de restauration) n’est pas lu par l’assistant : il se lit à l’écran de la mère, et la réponse le dit. '
        'Un journal vide se dit « aucune sauvegarde enregistrée », jamais « la dernière est ancienne ».',
    indices: [('sauvegarde*', 7), ('backup*', 6), ('derniere sauvegarde', 9), ('sauvegarde faite', 3)],
    futurOk: true,
    historique: true,
    refus: ['LECTURE_NON_AUTORISEE', 'AUCUN_RESULTAT'],
    exemple: 'Quand a été faite la dernière sauvegarde ?',
  ),
  // --- Intentions AJOUTÉES le 10/12/2026 (décision de l'utilisateur : l'Assistant intègre les nouveaux écrans et les nouvelles données). Chacune lit un écran existant, sous son droit. ---
  IntentionAst(
    id: 'I37',
    groupe: 'Maternité (M4)',
    libelle: 'Activité de la maternité : hospitalisation, suites de couches, avortements, SAA, demandes d’imagerie',
    ecransLecture: ['m4-maternite', 'm4-accouchements', 'm4-cpn'],
    ecransSources: ['m4-hospitalisation', 'm4-suites-couches', 'm4-avortements', 'm4-saa', 'm4-demande-imagerie'],
    sources: [
      'packages/domaine/lib/src/maternite/mat_passerelles.dart : matLitDeMaternite ; collection `admissions` (origine maternite, statut, dateEntree)',
      'collections `suitesCouches` (entree, etat), `avortements` (dateAdmission), `soinsApresAvortement` (avortementId), `demandesImagerie` (origineMaternite, statut)',
    ],
    statut: 'calculable',
    raison: 'Les cinq écrans de la maternité du 08/12/2026 sont des écrans AJOUTÉS par le poste, aux droits de leur écran modèle (`m4-maternite`, `m4-accouchements`, `m4-cpn`) : chaque compte n’est donné que si '
        'l’agent voit son écran, et seulement avec la catégorie « données obstétricales ». Des comptes, jamais un nom ; le registre PTME n’est jamais lu.',
    indices: [
      ('suites de couches', 8), ('suite de couches', 8), ('suites couches', 7), ('post partum', 6), ('avortement*', 7), ('saa', 7), ('soins apres avortement', 10),
      ('hospitalisation maternite', 8), ('grossesse* pathologique*', 8), ('imagerie de la maternite', 8),
    ],
    historique: true,
    refus: ['LECTURE_NON_AUTORISEE', 'AUCUN_RESULTAT'],
    exemple: 'Combien d’avortements et de suites de couches ce mois-ci ?',
  ),
  IntentionAst(
    id: 'I38',
    groupe: 'Maternité (M4)',
    libelle: 'Registre des naissances d’une période et numéros d’ordre',
    ecransLecture: ['m4-naissances'],
    sources: ['packages/domaine/lib/src/maternite/mat_specification.dart : matNumeroNaissance ; collection `naissances` (dateHeure, vivant, numeroOrdre, rangOrdre, anneeOrdre)'],
    statut: 'calculable',
    raison: 'Le registre des naissances, filtré sur la période : nombre, issue, et le numéro d’ordre annuel porté par chaque naissance (décision de la Direction), jamais recalculé ni deviné. '
        'Aucun nom ; la catégorie « données obstétricales » est exigée.',
    indices: [('naissances', 6), ('registre des naissances', 9), ('numero d ordre', 6), ('numeros d ordre', 6), ('nouveau nes', 4), ('mort nes', 5), ('mort ne', 5)],
    historique: true,
    refus: ['LECTURE_NON_AUTORISEE', 'AUCUN_RESULTAT'],
    exemple: 'Combien de naissances au registre ce mois-ci ?',
  ),
  IntentionAst(
    id: 'I39',
    groupe: 'Comptabilité (M12)',
    libelle: 'Dépenses d’une période et leurs justificatifs (facture jointe)',
    ecransLecture: ['m12-depenses'],
    sources: ['collection `depenses` : date, reference, montant, documentId (facture jointe, fiche de `documentsComptables`), justificatif (référence d’un reçu papier)'],
    statut: 'calculable',
    raison: 'Une dépense a une facture JOINTE quand un document comptable lui est rattaché (`documentId`) ; une référence de reçu seule est dite à part ; une dépense sans justificatif est signalée, jamais refusée.',
    indices: [('depense*', 6), ('facture jointe', 7), ('factures jointes', 7), ('sans justificatif', 7), ('justificatif*', 5), ('sans facture', 5)],
    historique: true,
    refus: ['LECTURE_NON_AUTORISEE', 'PERIODE_FUTURE', 'AUCUN_RESULTAT'],
    exemple: 'Quelles dépenses du mois n’ont pas de facture jointe ?',
  ),
  IntentionAst(
    id: 'I40',
    groupe: 'Certificats (CFG)',
    libelle: 'Modèles de texte des certificats : à contresigner, et qui contresigne',
    ecransLecture: ['cfg-types-piece'],
    sources: [
      'packages/domaine/lib/src/patients/pat_certificat_texte.dart : patModeleEnVigueur, colModelesCertificat ; collection `modelesCertificat` (trame, version, dateEffet, aValider, valideRole) et `typesPiece`',
      'packages/domaine/lib/src/droits/gestes_reserves.dart : gesteCertificatTextesContresigner, DroitsGestes (qui détient le geste, matrice en force ; libellés de rôle réglés)',
    ],
    statut: 'calculable',
    raison: 'La version en vigueur de chaque modèle de texte, et sa mention « à contresigner » (décision du 10/12/2026). Les contresignataires sont les titulaires du geste réservé, lus dans la matrice en force et nommés '
        'par leur libellé de rôle RÉGLÉ (point E, 09/12/2026) ; aucun rôle écrit ici. Le texte n’est jamais recopié.',
    indices: [('contresign*', 7), ('modele* de certificat*', 8), ('modele* de texte', 7), ('texte* des certificats', 7), ('texte en vigueur', 6), ('modeles proposes', 6)],
    refus: ['LECTURE_NON_AUTORISEE', 'AUCUN_RESULTAT'],
    exemple: 'Quels modèles de certificat restent à contresigner ?',
  ),
  IntentionAst(
    id: 'I41',
    groupe: 'Comptabilité (M12)',
    libelle: 'Répartition des charges fixes et variables (seuil de rentabilité)',
    ecransLecture: ['m12-seuil-rentabilite'],
    sources: [
      'packages/domaine/lib/src/comptabilite/cpb_feuillets.dart : cpbChargesParNature, cpbNatureCharge ; collections `ecritures` (écritures validées, classe 6) et `reglages` (fiche naturesCharges : corrections de la clinique)',
    ],
    statut: 'calculable',
    raison: 'Le MÊME calcul que l’écran du seuil de rentabilité : chaque compte de charge validé de la période va aux charges fixes ou variables selon le référentiel, ou la correction de la clinique. '
        'Les brouillons sont comptés à part ; le seuil lui-même se lit à l’écran.',
    indices: [('charges fixes', 8), ('charges variables', 8), ('fixes et variables', 8), ('seuil de rentabilite', 9), ('point mort', 7), ('repartition des charges', 8)],
    historique: true,
    refus: ['LECTURE_NON_AUTORISEE', 'PERIODE_FUTURE', 'AUCUN_RESULTAT'],
    exemple: 'Quelle est la répartition des charges fixes et variables du mois ?',
  ),
  // I42 à I55 (décision de l'utilisateur du 10/12/2026 : maternité, soins et urgences, laboratoire, bloc, imagerie, banque de sang, pharmacie et achats).
  ...catalogueAstDomaines,
];

/// Le catalogue en force : celui du code, corrigé par les lignes de la collection `assistantIntentions` (ajouts de synonymes bornés, désactivation). Une ligne ne crée
/// JAMAIS une intention sans exécuteur : étendre le catalogue au-delà demande une ligne de code, et l'écran d'administration le dit.
class CatalogueAst {
  CatalogueAst._(this.intentions, this.surcharges);

  /// [lignes] : fiches de `assistantIntentions` : `{id, actif?, synonymes?: [{indice, poids}]}`.
  factory CatalogueAst([Iterable<Map<String, Object?>> lignes = const [], List<IntentionAst> base = catalogueAstDefaut]) {
    final par = <String, Map<String, Object?>>{};
    for (final l in lignes) {
      if (l['statut'] == 'archive') continue;
      final id = '${l['id']}';
      if (base.any((i) => i.id == id)) par[id] = l;
    }
    final out = <IntentionAst>[];
    for (final i in base) {
      final s = par[i.id];
      if (s == null) {
        out.add(i);
        continue;
      }
      final extra = <IndiceAst>[];
      for (final x in ((s['synonymes'] as List?) ?? const []).take(synonymesMax)) {
        if (x is! Map) continue;
        final indice = astNormaliser('${x['indice'] ?? ''}');
        final poids = x['poids'] is num ? (x['poids'] as num).toInt() : 2;
        if (indice.isEmpty || indice.length > 40) continue;
        extra.add((indice, poids.clamp(1, synonymePoidsMax)));
      }
      out.add(IntentionAst(
        id: i.id, groupe: i.groupe, libelle: i.libelle, ecransLecture: i.ecransLecture, sources: i.sources, statut: i.statut, raison: i.raison,
        indices: [...i.indices, ...extra], requis: i.requis, futurOk: i.futurOk, historique: i.historique, refus: i.refus, exemple: i.exemple, ecransSources: i.ecransSources,
        // une intention non disponible ne se réactive pas par une ligne : son exécuteur n'existe pas
        actif: i.statut == 'non_disponible' ? false : (s['actif'] != false) && i.actif,
      ));
    }
    return CatalogueAst._({for (final i in out) i.id: i}, par.keys.toSet());
  }

  /// Au plus ce nombre de synonymes lus par intention, et un poids plafonné : une ligne mal écrite ne peut pas faire basculer toute la reconnaissance.
  static const int synonymesMax = 20;
  static const int synonymePoidsMax = 3;

  final Map<String, IntentionAst> intentions;
  final Set<String> surcharges;

  IntentionAst? operator [](String id) => intentions[id];
  bool actif(String id) => intentions[id]?.actif == true;
  Iterable<IntentionAst> get actives => intentions.values.where((i) => i.actif);
}
