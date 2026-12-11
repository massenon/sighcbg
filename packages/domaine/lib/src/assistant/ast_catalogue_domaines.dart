part of 'ast_catalogue.dart';

/// Les intentions AJOUTÉES par la décision de l'utilisateur du 10/12/2026 (« l'Assistant répond aussi sur la maternité, les soins et urgences, le laboratoire, le bloc,
/// l'imagerie, la banque de sang, la pharmacie et les achats ») : I42 à I55. Mêmes garanties que les autres : chacune LIT un écran existant sous le droit de CET écran
/// (un écran ajouté par le poste est lu sous les droits de son écran modèle et cité quand l'agent le voit), exige la catégorie sensible de ce qu'elle compte, ne rend
/// que des COMPTES et des références (jamais un nom de patient), n'écrit rien et ne donne aucun avis médical.
const List<IntentionAst> catalogueAstDomaines = [
  IntentionAst(
    id: 'I42',
    groupe: 'Maternité (M4)',
    libelle: 'Grossesses suivies et consultations prénatales (CPN) : dossiers ouverts, CPN de la période, perdues de vue',
    ecransLecture: ['m4-dossier-obstetrical', 'm4-cpn'],
    ecransSources: ['m4-maternite'],
    sources: [
      'packages/domaine/lib/src/maternite/mat_specification.dart : matDossierActif ; collection `dossiersObstetricaux` (statutDossier, dateEntree)',
      'packages/domaine/lib/src/maternite/mat_passerelles.dart : matPerduesDeVue, matDelaiPerdueDeVue ; collections `grossesses` (visites, gar) et `suiviMaternite` (relanceLe, lue sous le droit de l’écran de la maternité)',
    ],
    statut: 'calculable',
    raison: 'Le cahier obstétrical (dossiers actifs : ni clos ni interrompus) et le registre des CPN (visites datées) ; « perdue de vue » est la règle de l’écran de la maternité, au délai réglé. '
        'Des comptes seulement, sous la catégorie « données obstétricales ».',
    indices: [
      ('grossesse*', 6), ('cpn', 8), ('consultation* prenatale*', 9), ('dossier* obstetrica*', 9), ('suivi de grossesse', 9), ('enceinte*', 5), ('perdue* de vue', 3),
      ('grossesses a risque', 8), ('gar', 4),
    ],
    historique: true,
    refus: ['LECTURE_NON_AUTORISEE', 'AUCUN_RESULTAT'],
    exemple: 'Combien de CPN ce mois-ci ?',
  ),
  IntentionAst(
    id: 'I43',
    groupe: 'Maternité (M4)',
    libelle: 'Accouchements d’une période (par type) et partogrammes ouverts',
    ecransLecture: ['m4-accouchements', 'm4-partogramme'],
    ecransSources: ['m4-salle-naissance'],
    sources: [
      'collection `accouchements` : dateHeure, type, voie, issue',
      'packages/domaine/lib/src/maternite/mat_salle_naissance.dart : matPartogrammeOuvert ; collection `partogrammes` (reference, debut, clos, accouchementId)',
    ],
    statut: 'calculable',
    raison: 'Le registre des accouchements filtré sur la période (le mois par défaut), compté par type ; un partogramme est OUVERT tant qu’il n’est ni clos ni rattaché à un accouchement (règle de la salle de naissance). '
        'Références seulement, sous la catégorie « données obstétricales ».',
    indices: [
      ('accouchement*', 7), ('partogramme*', 9), ('cesarienne*', 7), ('voie basse', 6), ('salle de naissance', 8), ('salle d accouchement', 8), ('en travail', 6), ('parturiente*', 6),
      ('accouche*', 6),
    ],
    historique: true,
    refus: ['LECTURE_NON_AUTORISEE', 'PERIODE_FUTURE', 'AUCUN_RESULTAT'],
    exemple: 'Combien d’accouchements ce mois-ci ?',
  ),
  IntentionAst(
    id: 'I44',
    groupe: 'Maternité (M4)',
    libelle: 'Registre PTME : nombre de fiches d’une période (sans code ni nom)',
    ecransLecture: ['m4-ptme'],
    sources: ['collection `ptme` : date, categorie, depT1, depT2, depT3 ; catégorie sensible `ptme_vih` (packages/domaine/lib/src/droits/donnees_sensibles.dart : categoriesSensibles)'],
    statut: 'calculable',
    raison: 'CONFIDENTIALITÉ PTME (décision du 10/12/2026) : le registre ne se lit que sous la catégorie « Statut VIH et suivi PTME » ET le droit de l’écran ; un profil non habilité reçoit un refus, jamais un chiffre. '
        'Même habilité, l’assistant ne donne que des NOMBRES de fiches (période, catégorie N / A) : ni nom, ni code confidentiel, ni statut VIH, ni résultat — ils se lisent à l’écran.',
    indices: [('ptme', 10), ('prevention de la transmission', 9), ('transmission mere enfant', 9), ('enfant* expose*', 8), ('pcr', 6)],
    historique: true,
    refus: ['LECTURE_NON_AUTORISEE', 'PERIODE_FUTURE', 'AUCUN_RESULTAT'],
    exemple: 'Combien de fiches au registre PTME ce mois-ci ?',
  ),
  IntentionAst(
    id: 'I45',
    groupe: 'Maternité (M4)',
    libelle: 'Planification familiale, SONU et décès (maternels, néonatals) d’une période',
    ecransLecture: ['m4-planification', 'm4-sonu', 'm4-deces'],
    sources: [
      'collection `planificationFamiliale` : date, acceptante, methode',
      'collection `registreSONU` : dateHeure, evolution, fonctions, aCompleter',
      'packages/domaine/lib/src/maternite/mat_specification.dart : matCategoriesDeces ; collection `deces` (dateHeure, categorie, auditSdmr)',
    ],
    statut: 'calculable',
    raison: 'Trois registres de la maternité, chacun sous le droit de SON écran : les actes de planification familiale (nouvelles et anciennes acceptantes), les cas SONU (évolution, fiches à compléter) et les décès par catégorie '
        '(les décès maternels et ceux qui restent à auditer, SDMR). Des comptes, sous la catégorie « données obstétricales ».',
    indices: [
      ('planification familiale', 10), ('pf', 6), ('contracepti*', 7), ('acceptante*', 7), ('sonu', 10), ('soins obstetricaux', 8), ('deces maternel*', 10), ('mort* maternelle*', 10),
      ('deces', 5), ('sdmr', 8), ('mortalite maternelle', 10),
    ],
    historique: true,
    refus: ['LECTURE_NON_AUTORISEE', 'PERIODE_FUTURE', 'AUCUN_RESULTAT'],
    exemple: 'Combien de décès maternels cette année ?',
  ),
  IntentionAst(
    id: 'I46',
    groupe: 'Hospitalisation (M3)',
    libelle: 'Soins infirmiers : transmissions à valider, évaluations et réévaluations en retard, bilans hydriques ouverts, transferts entre services en attente',
    ecransLecture: ['m3-surveillance', 'm3-admissions'],
    ecransSources: ['m3-transmissions', 'm3-evaluations-infirmieres', 'm3-bilan-hydrique', 'm3-transferts-services'],
    sources: [
      'packages/domaine/lib/src/hospitalisation/hos_soins_infirmiers.dart : hosDernieresEvaluations, hosReevaluationEnRetard, hosLibelleStatutTransfert ; collections `transmissionsInfirmieres`, `evaluationsInfirmieres`, `bilansHydriques`, `transfertsServices`',
    ],
    statut: 'calculable',
    raison: 'Les quatre écrans de soins du lot 1 (08/12/2026) sont des écrans AJOUTÉS, aux droits de la fiche de surveillance (transmissions, évaluations, bilans) et des admissions (transferts) : chaque compte n’est donné que si l’agent voit son écran, '
        'et seulement avec la catégorie « hospitalisation et surveillance ». Le délai de réévaluation est le réglage de l’écran. Aucun nom.',
    indices: [
      ('transmission*', 7), ('releve infirmier*', 6), ('bilan* hydrique*', 10), ('evaluation* infirmiere*', 10), ('reevaluation*', 8), ('braden', 7), ('eva', 4), ('risque de chute', 7), ('escarre*', 6),
      ('transfert* entre services', 10), ('transfert* de service', 9), ('transfert*', 4), ('soins infirmiers', 6),
    ],
    historique: true,
    refus: ['LECTURE_NON_AUTORISEE', 'PERIODE_FUTURE', 'AUCUN_RESULTAT'],
    exemple: 'Quelles transmissions restent à valider aujourd’hui ?',
  ),
  IntentionAst(
    id: 'I47',
    groupe: 'Consultations (M2)',
    libelle: 'Tri à l’arrivée et passages aux urgences : par priorité, présents, durée moyenne',
    ecransLecture: ['m2-file-attente', 'm2-salle-soins'],
    ecransSources: ['m2-tri-arrivee', 'm2-urgences'],
    sources: [
      'packages/domaine/lib/src/consultation/acc_jour.dart : accPrioriteEnVigueur, accLibellePriorite ; collection `trisArrivee` (dateHeure, priorite, statut, reevaluations)',
      'packages/domaine/lib/src/consultation/urg_sante_publique.dart : urgEtat, urgLibelleEtat, urgDureeMoyenne ; collection `passagesUrgences` (dateHeure, decision, medecin)',
    ],
    statut: 'calculable',
    raison: 'Le tri (aux droits de la file d’attente) et les urgences (aux droits de la salle de soins), écrans ajoutés du lot 1 : les tris de la période par priorité EN VIGUEUR (réévaluations comprises), '
        'les passages par état (en attente du médecin, pris en charge, décidés) et la durée moyenne arrivée → décision, « non calculable » sans passage décidé. Aucun nom ni motif.',
    indices: [('tri', 6), ('tris', 6), ('trie*', 6), ('triage', 6), ('tri a l arrivee', 10), ('urgences', 6), ('urgence vitale', 7), ('passage* aux urgences', 10), ('passages', 3), ('box', 3)],
    historique: true,
    refus: ['LECTURE_NON_AUTORISEE', 'PERIODE_FUTURE', 'AUCUN_RESULTAT'],
    exemple: 'Combien de passages aux urgences aujourd’hui ?',
  ),
  IntentionAst(
    id: 'I48',
    groupe: 'Consultations (M2)',
    libelle: 'Maladies à déclaration obligatoire (MDO) et suivis des maladies chroniques',
    ecransLecture: ['m2-pathologies', 'm2-dossiers-consultation'],
    ecransSources: ['m2-maladies-declaration', 'm2-maladies-chroniques'],
    sources: [
      'packages/domaine/lib/src/consultation/urg_sante_publique.dart : mdoStatut, mdoLibelleStatut, chrDerniereVisite, chrPerduDeVue ; collections `declarationsMdo` (dateHeure, maladie, transmiseLe) et `suivisChroniques` (etat, maladie, prochaineVisite)',
    ],
    statut: 'calculable',
    raison: 'Les déclarations de la période par statut (à compléter, à transmettre, transmises) et par maladie, et les suivis chroniques actifs avec les perdus de vue (délai réglé) : écrans ajoutés du lot 1, aux droits des pathologies '
        'et du dossier de consultation, sous la catégorie « diagnostic et pathologie ». Des comptes, jamais un patient.',
    indices: [
      ('mdo', 10), ('declaration* obligatoire*', 10), ('maladie* a declaration', 10), ('a declarer', 6), ('maladie* chronique*', 10), ('suivi* chronique*', 10), ('chronique*', 6),
      ('perdu* de vue', 3), ('surveillance epidemiologique', 8),
    ],
    historique: true,
    refus: ['LECTURE_NON_AUTORISEE', 'PERIODE_FUTURE', 'AUCUN_RESULTAT'],
    exemple: 'Combien de déclarations MDO restent à transmettre ?',
  ),
  IntentionAst(
    id: 'I49',
    groupe: 'Qualité (M13)',
    libelle: 'Événements indésirables : déclarés, en analyse, en action, clos ; graves encore ouverts',
    ecransLecture: ['m13-evenements', 'm3-soins'],
    ecransSources: ['m13-evenements-indesirables'],
    sources: ['packages/domaine/lib/src/qualite/evenements_indesirables.dart : eiEtat, eiLibelleStatut, eiEstGrave, eiGravitesGravesDe ; collection `evenementsIndesirables` (dateEvenement, gravite, service)'],
    statut: 'calculable',
    raison: 'Le registre des événements indésirables (droits composés : événements et notifications, sinon feuille de soins) : l’état se lit de ses dates, la gravité « grave » est le réglage de la clinique. '
        'Ni déclarant ni description : des comptes par état et par service.',
    indices: [('evenement* indesirable*', 10), ('evenements graves', 7), ('ei', 3), ('presque accident*', 7), ('signalement*', 4)],
    historique: true,
    refus: ['LECTURE_NON_AUTORISEE', 'PERIODE_FUTURE', 'AUCUN_RESULTAT'],
    exemple: 'Combien d’événements indésirables restent ouverts ?',
  ),
  IntentionAst(
    id: 'I50',
    groupe: 'Laboratoire (M5)',
    libelle: 'Contrôle qualité (points acceptés, en alerte, rejetés) et sous-traitance (bordereaux, résultats attendus, retards)',
    ecransLecture: ['m5-resultats'],
    ecransSources: ['m5-controle-qualite', 'm5-sous-traitance'],
    sources: [
      'packages/domaine/lib/src/labo/labo_cq_soustraitance.dart : cqSerie, cqReglesViolees, cqStatutPropose, cqStatut, cqReglesDe, stEtat, stEnRetard, stLibelleStatut ; collections `controlesQualiteLabo` et `bordereauxSousTraitance`',
    ],
    statut: 'calculable',
    raison: 'Le statut d’un point de contrôle est la décision du biologiste, sinon la proposition des règles de rejet et d’alerte réglées (le MÊME calcul que l’écran). L’état d’un bordereau se lit de ses dates ; '
        '« en retard » = envoyé, résultat non reçu au-delà du délai réglé. Aucun résultat de patient n’est recopié.',
    indices: [
      ('controle* qualite', 10), ('controle* de qualite', 10), ('cq', 7), ('westgard', 7), ('rejete*', 3), ('sous traitance', 10), ('sous traite*', 8), ('bordereau*', 8),
      ('laboratoire* partenaire*', 8), ('labo* partenaire*', 8), ('laboratoire externe', 8),
    ],
    historique: true,
    refus: ['LECTURE_NON_AUTORISEE', 'PERIODE_FUTURE', 'AUCUN_RESULTAT'],
    exemple: 'Combien de contrôles qualité rejetés ce mois-ci ?',
  ),
  IntentionAst(
    id: 'I51',
    groupe: 'Bloc opératoire (M3)',
    libelle: 'Bloc : consultations pré-anesthésiques, comptes rendus opératoires et d’anesthésie, check-lists d’une période',
    ecransLecture: ['m3-cpa', 'm3-bloc-cro', 'm3-cr-anesthesie', 'm3-bloc-checklist'],
    sources: [
      'packages/domaine/lib/src/hospitalisation/hos_passerelles.dart : hosDocumentVerrouille ; collections `cpa` (date, conclusion), `crOperatoires` (dateOperation), `crAnesthesie` (dateOperation, incidents), `checklistsBloc` (dateHeure, moment, coches, total)',
    ],
    statut: 'calculable',
    raison: 'Les quatre registres du bloc, chacun sous le droit de SON écran et la catégorie « hospitalisation et surveillance » : les CPA par conclusion, les comptes rendus validés ou en rédaction, les check-lists incomplètes. '
        'Sans patient (le registre de la période) ; un patient nommé relève de la vue de son dossier (I17). Jamais le texte d’un compte rendu.',
    indices: [
      ('check list*', 9), ('checklist*', 9), ('liste de verification', 7), ('bloc operatoire', 7), ('bloc', 5), ('comptes rendus operatoires', 10), ('compte* rendu* d anesthesie', 10),
      ('cpa', 7), ('consultation* pre anesthesique*', 8), ('intervention*', 3), ('operes', 5),
    ],
    historique: true,
    refus: ['LECTURE_NON_AUTORISEE', 'PERIODE_FUTURE', 'AUCUN_RESULTAT'],
    exemple: 'Combien de check-lists du bloc incomplètes ce mois-ci ?',
  ),
  IntentionAst(
    id: 'I52',
    groupe: 'Imagerie (M2)',
    libelle: 'Comptes rendus d’imagerie (en rédaction, à signer, rendus) et clichés déposés d’une période',
    ecransLecture: ['m2-imagerie-cr', 'm2-imagerie', 'm2-echographie-galerie'],
    ecransSources: ['m2-comptes-rendus-imagerie'],
    sources: [
      'packages/domaine/lib/src/imagerie/img_comptes_rendus.dart : crEtat, crEstSigne ; collection `resultatsImagerie` (date, statut, signeLe, remisLe)',
      'collection `clichesImagerie` : date, examen, crReference',
    ],
    statut: 'calculable',
    raison: 'Le registre des comptes rendus (aux droits du tableau d’imagerie) compté par état — la règle de l’écran — et la galerie des clichés, sous la catégorie « résultats d’analyses et comptes rendus d’imagerie ». '
        'Jamais une conclusion ni un patient : ils se lisent à l’écran.',
    indices: [
      ('comptes rendus d imagerie', 10), ('resultat* d imagerie', 10), ('resultat* de l imagerie', 10), ('cliche*', 8), ('galerie', 6), ('a signer', 5), ('non signe*', 5), ('imagerie', 2),
    ],
    historique: true,
    refus: ['LECTURE_NON_AUTORISEE', 'PERIODE_FUTURE', 'AUCUN_RESULTAT'],
    exemple: 'Combien de comptes rendus d’imagerie restent à signer ?',
  ),
  IntentionAst(
    id: 'I53',
    groupe: 'Banque de sang (M5)',
    libelle: 'Banque de sang : poches disponibles par groupe, poches qui périment, donneurs, transfusions d’une période',
    // « Banque de sang » et « Donneurs & transfusions » ne sont ouverts par la matrice engendrée à aucun rôle : la graine les ouvre au laborantin (décision de l'utilisateur
    // du 10/12/2026, fiche de rôle). Chacun reste un écran de LECTURE : qui le voit, par la matrice en force, lit son registre.
    ecransLecture: ['m3-transfusion', 'm5-banque-sang', 'm5-donneurs'],
    sources: [
      'packages/domaine/lib/src/labo/sang_regles.dart : sangKpisBanque, sangPocheDisponible, sangDisponiblesGroupe, sangGroupes, sangDonneurDisponible, sangResteOrange ; collections `poches`, `donneurs`',
      'packages/domaine/lib/src/labo/labo_securite.dart : sangPerimeeLe, sangPeremptionProche ; collection `surveillancesTransfusion` (date, incident)',
    ],
    statut: 'calculable',
    raison: 'Chaque registre sous le droit de SON écran : la banque de sang (poches disponibles par groupe, péremption proche, périmées — la règle de l’écran), les donneurs et les transfusions. '
        'Les transfusions et la disponibilité des donneurs touchent au groupe sanguin et aux sérologies : elles exigent en plus la catégorie « groupe sanguin et sérologies » (le nombre de donneurs, non). Ni nom, ni patient, ni résultat de sérologie.',
    indices: [
      ('poche*', 8), ('banque de sang', 10), ('donneur*', 8), ('don* de sang', 9), ('transfusion*', 8), ('transfuse*', 7), ('psl', 6), ('produits sanguins', 8), ('cgr', 6),
    ],
    historique: true,
    refus: ['LECTURE_NON_AUTORISEE', 'PERIODE_FUTURE', 'AUCUN_RESULTAT'],
    exemple: 'Quelles poches de sang périment bientôt ?',
  ),
  IntentionAst(
    id: 'I54',
    groupe: 'Pharmacie et stocks (M6)',
    libelle: 'Pharmacie : dispensations de la période, ordonnances non délivrées, kits d’urgence non conformes ou en retard, rappels de lots ouverts',
    ecransLecture: ['m6-dispensation', 'm6-lots', 'm6-pharmacie-interne', 'm3-soins'],
    ecransSources: ['m6-kits-urgence', 'm6-rappels-lots'],
    sources: [
      'packages/domaine/lib/src/stock/delivrance_lignes.dart : etatDispensation, libelleDispensation ; collections `dispensations` (date, montant) et `ordonnances`',
      'packages/domaine/lib/src/stock/logistique_lot3.dart : kitEtat, kitEnRetard, kitLibelleStatut, ralEtat, ralLibelleStatut, ralUnitesBloquees ; collections `kitsUrgence`, `rappelsLots`, `lots`',
    ],
    statut: 'calculable',
    raison: 'Chaque registre sous le droit de SON écran : la dispensation (délivrances de la période, ordonnances encore non délivrées), les kits d’urgence (droits composés : pharmacie interne, sinon feuille de soins ; '
        'retard = dernier contrôle plus ancien que le délai réglé) et les rappels de lots (aux droits des lots ; état lu des dates et des lots bloqués). Aucun patient nommé.',
    indices: [
      ('dispensation*', 9), ('dispense*', 6), ('delivrance*', 3), ('non delivre*', 7), ('kit* d urgence', 10), ('kit', 6), ('kits', 6), ('rappel* de lot*', 10), ('lot* rappele*', 9),
      ('lots bloques', 8), ('retrait* de lot*', 9),
    ],
    historique: true,
    refus: ['LECTURE_NON_AUTORISEE', 'PERIODE_FUTURE', 'AUCUN_RESULTAT'],
    exemple: 'Quels kits d’urgence ne sont pas conformes ?',
  ),
  IntentionAst(
    id: 'I55',
    groupe: 'Achats (M7)',
    libelle: 'Achats : commandes en attente de livraison, livraisons et réceptions de la période, procès-verbaux, retours fournisseurs',
    ecransLecture: ['m7-livraisons', 'm7-receptions', 'm7-pv-reception-consommables', 'm7-pv-reception-reactifs', 'm7-ecarts'],
    ecransSources: ['m7-retours-fournisseurs'],
    sources: [
      'packages/domaine/lib/src/achats/commandes.dart : libelleCommande ; collections `commandes` (statutCommande) et `livraisons` (date, statutReception)',
      'collection `pvReceptions` : date, nature, conclusion',
      'packages/domaine/lib/src/stock/logistique_lot3.dart : rtfEtat, rtfLibelleStatut, rtfValeurARecouvrer ; collection `retoursFournisseurs`',
    ],
    statut: 'calculable',
    raison: 'Chaque registre sous le droit de SON écran : les commandes validées ou transmises et pas encore entièrement livrées (écran des réceptions), les livraisons de la période (conformes, avec écart), '
        'les procès-verbaux de réception par conclusion et les retours fournisseurs par état avec la valeur expédiée qui attend son avoir. La dette fournisseur se lit par I12.',
    indices: [
      ('livraison* en attente', 10), ('en attente de livraison', 10), ('pas encore livre*', 9), ('non livre*', 8), ('livraisons', 5), ('receptions', 3), ('receptionne*', 6),
      ('pv de reception', 10), ('proces verbal*', 8), ('proces verbaux', 8), ('retour* fournisseur*', 10), ('retour* au fournisseur', 10), ('retours', 5),
    ],
    historique: true,
    refus: ['LECTURE_NON_AUTORISEE', 'PERIODE_FUTURE', 'AUCUN_RESULTAT'],
    exemple: 'Quelles livraisons sont en attente ?',
  ),
  // I56 (décision de l'utilisateur du 11/12/2026) : le rapport d'activité par secteur, mêmes garanties (droit de l'écran, des comptes, rien d'écrit).
  IntentionAst(
    id: 'I56',
    groupe: 'Pilotage',
    libelle: 'Activité par secteur : actes facturés de chaque secteur sur la période, consultations de l’accueil, recettes de la pharmacie',
    ecransLecture: ['dash-direction'],
    ecransSources: ['pil-activite-secteurs'],
    sources: [
      'packages/domaine/lib/src/pilotage/pil_activite_secteurs.dart : actRapportSecteurs, actLireSecteurs, actLireRattachements ; collections `tarifs`, `factures`, `consultations`, `parametres`',
    ],
    statut: 'calculable',
    raison: 'Le calcul du rapport d’activité par secteur, sous le droit de son écran : le rattachement des actes est un réglage daté ; un acte non rattaché se signale, un comptage impossible '
        'est « non calculable ». Des comptes et un montant, jamais un patient.',
    indices: [
      ('activite* par secteur', 10), ('activite* des secteurs', 10), ('rapport d activite', 9), ('repartition des activites', 10), ('evaluation des secteurs', 9),
      ('secteurs de la clinique', 8),
    ],
    historique: true,
    refus: ['LECTURE_NON_AUTORISEE', 'PERIODE_FUTURE', 'AUCUN_RESULTAT'],
    exemple: 'Quelle est l’activité par secteur ce mois-ci ?',
  ),
];
