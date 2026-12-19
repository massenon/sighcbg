import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sigh_poste/donnees/session_caisse_poste.dart';
import 'package:sigh_poste/core/config_poste.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/core/controleur_poste.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/core/parametres_poste.dart';
import 'package:sigh_poste/main.dart';
import 'package:sigh_poste/mere/activation.dart';
import 'package:sigh_poste/mere/client_mere.dart';
import 'package:sigh_poste/modules/registre.dart';

import 'aide_etat_maquette.dart';
import 'aide_polices.dart';
import 'activation_test.dart' show FauxService;
import 'parite/extracteur.dart';
import 'aide_remuneration.dart';

/// MESURE DE PARITÉ N1 (contenu) de chaque écran PORTÉ contre la fiche extraite de la maquette
/// (`docs/architecture/ecrans/<id>.json`, engendrée par `node build/extraire-ecrans.js`).
///
/// Deux obligations :
///  1. un écran déclaré « porté » ou « recetté » dans `docs/architecture/parite-statuts.json` DOIT être à 100 % ;
///  2. le rapport de TOUS les écrans présents dans `ecransPortes()` est écrit (`docs/architecture/rapport-parite-flutter.json`).
/// Un statut ne se déclare donc jamais « à l'œil » : il se MESURE.
/// Les écrans « portés » à qui il manque un texte de la maquette, relevés tous ensemble.
final _fautesParite = <String>[];

void main() {
  // La caisse par sessions n'est pas l'objet de ce fichier : le verrou d'essai évite de rouvrir une caisse à chaque scénario (voir `m8_sessions_caisse_test.dart`).
  setUpAll(() => SessionCaissePoste.desactiveEnEssai = true);
  setUpAll(chargerPolices);
  final donnees = DonneesNavigation.depuisDossier();
  final statuts =
      File('../../docs/architecture/parite-statuts.json').existsSync()
          ? (jsonDecode(File('../../docs/architecture/parite-statuts.json')
                  .readAsStringSync()) as Map)
              .cast<String, Object?>()
          : <String, Object?>{};

  Map<String, Object?>? fiche(String id) {
    final f = File('../../docs/architecture/ecrans/$id.json');
    return f.existsSync()
        ? (jsonDecode(f.readAsStringSync()) as Map).cast<String, Object?>()
        : null;
  }

  // Module RH, lot 4 (24/11/2026) : l'administrateur de la mesure lit la rémunération par sa fiche de rôle (le geste n'est plus d'origine que pour la DAF et la Direction).
  final magasin = accorderConsultationRemuneration(avecEtatMaquette(Magasin.depuisDossier(Magasin.collectionsDuJeu)));
  // Le jeu de la maquette n'a aucune prescription en file (elles naissent d'une consultation) : on en pose deux pour que la file se DESSINE
  // et que sa parité soit mesurée sur une file réelle, pas sur son état vide.
  final f0 = magasin.collection('factures').actives.first;
  magasin.collection('taches').inserer({
    'id': 'T1',
    'type': 'encaissement',
    'statut': 'en_attente',
    'factureId': f0['id'],
    'reference': 'ORD-1',
    'patient': f0['patient'],
    'patientCode': f0['patientCode'],
    'detail': 'Encaisser',
    'montant': 1000,
    'date': '2026-08-16'
  });
  magasin.collection('taches').inserer({
    'id': 'T2',
    'type': 'dispensation',
    'statut': 'bloque',
    'factureId': f0['id'],
    'reference': 'ORD-1',
    'patient': f0['patient'],
    'patientCode': f0['patientCode'],
    'detail': 'Délivrer',
    'montant': 1000,
    'date': '2026-08-16'
  });

  // m6-pharmacie-interne / -externe : le jeu n'a aucune ordonnance (la maquette ne les sème qu'à l'ouverture de M2) ; une ordonnance réglée à deux lignes
  // (une par voie) fait DESSINER le tableau des deux pharmacies, dont les en-têtes n'existent pas à l'état vide.
  final pharma = magasin.collection('produits').actives.first;
  magasin.collection('ordonnances').inserer({
    'id': 'ORD-PARITE',
    'numero': 'ORD-PARITE',
    'date': '2026-08-16',
    'patient': 'TEST Parité',
    'patientCode': 'CBG/1/26',
    'statutPaiement': 'soldee',
    'statutDispensation': 'en_attente',
    'medicaments': [
      {'produitId': pharma['id'], 'produit': pharma['designation'], 'quantite': 1, 'posologie': '1/j', 'voie': 'orale'},
      {'produitId': pharma['id'], 'produit': pharma['designation'], 'quantite': 1, 'posologie': '1/j', 'voie': 'parenterale'},
    ],
  });

  // ACTIVITÉS FERMÉES (modulesActifs, E203) : la coque ne sert pas un écran dont l'activité est fermée, pour aucun rôle (elle affiche « Activité
  // fermée » avec le motif). Les fiches de la maquette de ces écrans sont extraites ACTIVITÉ ROUVERTE : leur N1 se mesure donc sur le même état,
  // fiche de fermeture archivée (RG-14) le temps de la mesure, puis restaurée. Paramètres additifs de `mesurer` : `activiteRouverte` (rouvre l'activité
  // de l'écran) et `fixture` (collections posées le temps de la mesure : la maquette amorce poches et donneurs À L'OUVERTURE de l'écran, le jeu du poste
  // n'en porte pas, et les en-têtes d'un tableau vide ne se dessinent pas ; ce sont les jeux des vecteurs de la maquette, ceux de `m5_sang_test`).
  final fermes = <String>{
    for (final f in magasin.collection('modulesActifs').actives)
      for (final e in ((f['ecrans'] as List?) ?? const [])) '$e'
  };
  final vecteursSang = (jsonDecode(File('../../packages/domaine/test/vecteurs/sang.json').readAsStringSync()) as Map).cast<String, Object?>();
  List<Map<String, Object?>> lignes(Object? v) => [for (final x in (v as List)) (x as Map).cast<String, Object?>()];
  final fixtures = <String, Map<String, List<Map<String, Object?>>>>{
    'm5-banque-sang': {'poches': lignes((vecteursSang['banque'] as Map)['poches'])},
    'm5-donneurs': {'donneurs': lignes((vecteursSang['donneurs'] as Map)['donneurs'])},
  };
  // cfg-rappels (02/12/2026, Direction : tous les modèles de messages proposés sont validés) : le jeu livré les porte tous validés, or la commande « Valider » d'un modèle n'existe
  // que pour un modèle « à valider » (après une modification, par exemple). On pose donc, le temps de la mesure, un modèle « à valider », sans en laisser au jeu.
  fixtures['cfg-rappels'] = {
    'modelesMessage': [
      for (final e in magasin.collection('modelesMessage').toutes) {...e},
      {'id': 'MODPARITE', 'occasion': 'rdv', 'libelle': 'Modèle en attente', 'texte': 'Bonjour {{nom}}, rendez-vous le {{rdv}}.', 'actif': true, 'aValider': true},
    ],
  };
  // m10-propositions-planning : la maquette relève l'écran sous la session de l'administrateur, qui est un agent du personnel (« Proposer une modification » ne
  // se dessine que pour un agent). Au poste l'acteur du rôle admin est nommé par le libellé du rôle : on pose cet agent le temps de la mesure.
  fixtures['m10-propositions-planning'] = {
    'personnel': [
      for (final e in magasin.collection('personnel').toutes) {...e},
      {
        'id': 'EMPPARITE', 'statut': 'actif', 'nomComplet': donnees.matrice.libelle('admin') ?? 'admin', 'matricule': '0', 'fonction': 'medecin', 'service': 'Direction', 'poste': 'Administrateur',
      },
    ],
  };
  // m10-mes (lot L7) : même session de relevé (l'administrateur est un agent du personnel à la maquette, sans quoi l'espace « Mes » n'a aucune rubrique à dessiner).
  fixtures['m10-mes'] = fixtures['m10-propositions-planning']!;
  // Les écrans du module RLS lisent le relais PAR LA MÈRE (`/admin/etat`, `/admin/supervision`) : sans appareil, la commande « Révoquer » (une par ligne
  // d'appareil non révoqué) ne se dessine pas, et ses en-têtes de tableau non plus. Une mère qui répond avec un appareil actif, un appareil bloqué et un
  // contrôle de liaison fait DESSINER ces écrans comme le panneau de la maquette.
  final reponsesMere = <String, Object?>{
    '/admin/etat': {
      'epoch': 1,
      'seq_max': 120,
      'rep_seq': 118,
      'rep_n': 118,
      'appareils': [
        {'uuid': 'u-01', 'etiquette': 'Poste Caisse principale', 'role': 'fileul', 'etat': 'actif', 'dernier_contact': 1782000000000, 'dernier_seq': 120, 'derive_ms': 0},
        {'uuid': 'u-07', 'etiquette': 'Mobile Sage-femme de garde', 'role': 'mobile', 'etat': 'actif', 'dernier_contact': 1782000000000, 'dernier_seq': 100, 'derive_ms': 0},
      ],
      'bloques': ['u-07'],
      'derives': [],
      'alertes': [
        {'quand': 1782000000000, 'type': 'trou', 'appareil': 'u-07'}
      ],
      'conflits_ouverts': 0,
      'reinit_ouverte': false,
    },
    '/admin/supervision': {
      'etat': 'ok',
      'depot': 'sqlite',
      'controles': [
        {'nom': 'Relais en ligne', 'etat': 'ok', 'detail': 'dernier échange réussi'}
      ],
    },
    '/admin/compte': {'n': 42},
    '/admin/journal': {
      'liste': [
        {'quand': 1782000000000, 'niveau': 'info', 'source': 'relais', 'message': 'Appareil révoqué : u-09'}
      ]
    },
  };
  Future<Parite?> mesurer(WidgetTester t, String id, String role,
      {bool activiteRouverte = false, Map<String, List<Map<String, Object?>>> fixture = const {}}) async {
    final f = fiche(id);
    if (f == null || f['acces'] != 'ouvert') return null;
    // Les neuf écrans AUTONOMES (sans coque) ont leur propre mesure, qui les monte comme la coque le fait (session, jeton, placeholders et étiquettes
    // lus) : `parite_autonomes_test.dart`, contre des fiches extraites de leurs pages réelles (`build/extraire-autonomes.js`).
    if (f['autonome'] == true) return null;
    // `remplacerContenu` ne journalise pas : la mesure ne laisse aucune trace dans le journal d'audit que d'autres écrans affichent.
    final colModules = magasin.collection('modulesActifs');
    final avant = [for (final fm in colModules.toutes) {...fm}];
    if (activiteRouverte) {
      colModules.remplacerContenu([
        for (final fm in avant)
          ((fm['ecrans'] as List?) ?? const []).contains(id) ? {...fm, 'statut': 'archive'} : fm
      ]);
    }
    final avantFixture = {
      for (final k in fixture.keys) k: [for (final fm in magasin.collection(k).toutes) {...fm}]
    };
    fixture.forEach((k, v) => magasin.collection(k).remplacerContenu(v));

    t.view.physicalSize = const Size(1440, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    final client = ClientMere(
        base: Uri.parse('http://x'),
        secretAdmin: 's',
        client: MockClient((r) async =>
            id.startsWith('rls-') && reponsesMere.containsKey(r.url.path) ? http.Response(jsonEncode(reponsesMere[r.url.path]), 200) : http.Response('[]', 200)));
    final act = ActivationMere(
        stockage: StockageMemoire(),
        service: FauxService(),
        relaisPour: (_, __) => throw StateError('hors sujet'));
    final ctl = ControleurPoste(
        activation: act,
        config: ConfigPoste(
            mode: id.startsWith('mere-') || id.startsWith('rls-') ? ModePoste.mere : ModePoste.fileul,
            role: role,
            nomPoste: 'Test'));
    await t.pumpWidget(SighPoste(
        donnees: donnees,
        controleur: ctl,
        client: client,
        ecranInitial: id,
        // Les fiches de la maquette ont été extraites le 30/10/2026 à 10 h : certains libellés (durées de séjour du plan des lits) en dépendent.
        horloge: () => DateTime(2026, 10, 30, 10),
        magasin: magasin));
    for (var i = 0; i < 4; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    // GARDE (1er novembre 2026) : un écran déclaré porté doit être RENDU, pas la coque « Écran de la maquette à convertir ». Le test acceptait un
    // statut « porté » pour un identifiant absent de `ecransPortes` : la Direction a ouvert 22 pages d'accueil de module qui disaient « non commencé ».
    expect(find.byKey(const Key('ecran-a-porter')), findsNothing,
        reason: '$id affiche la coque EcranAPorter : il est dans ecransPortes mais ne se rend pas');
    final mesure = comparerContenu(id, f, textesVisibles(t));
    // L'activité est refermée aussitôt : les écrans mesurés ensuite retrouvent le jeu tel qu'il est.
    if (activiteRouverte) colModules.remplacerContenu(avant);
    avantFixture.forEach((k, v) => magasin.collection(k).remplacerContenu(v));
    return mesure;
  }

  // RÔLE DE MESURE (Direction de Baguidi, 16/11/2026, E3262) : la fiche de la maquette est relevée sous l'administrateur, qui arbitrait les besoins. Arbitrer est devenu le geste réservé
  // « Valider les achats », la Directrice Administrative SEULE d'origine : l'administrateur n'a plus l'onglet « Arbitrage & validation DAF ». La parité se mesure donc sous le rôle qui
  // DÉTIENT le droit (la DAF), sans masquer l'onglet ni accorder le geste à l'administrateur pour la mesure.
  const rolesDeMesure = {'m7-besoins': 'da'};

  // Écrans de la CIBLE sans équivalent à la maquette (assistant de première installation, récupération administrateur) : hors manifeste, donc hors de la
  // parité N1 ; ils sont couverts par `installation_ecrans_test.dart`. Le test ci-dessous vérifie qu'ils sont bien absents du manifeste.
  // + les écrans que la Direction a ajoutés au ruban (21/11/2026) : opérateurs GSM, tarifs de consultation (couverts par leurs propres tests) ; + 23/11/2026 : état de caisse par modalité et rapprochement Mobile Money (m8_etat_rapprochement_test.dart) ; + « Éléments médicaux » (m1_elements_medicaux_test.dart).
  // + les écrans que la Direction a ajoutés au ruban (21/11/2026) : opérateurs GSM, tarifs de consultation (couverts par leurs propres tests) ; + 23/11/2026 : état de caisse par modalité et rapprochement Mobile Money (m8_etat_rapprochement_test.dart) ; + « Éléments médicaux » (m1_elements_medicaux_test.dart) ; + 23/11/2026 : « Factures à un tiers » (m8-factures-tiers, tiers_ecran_test.dart).
  // + 23/11/2026 (nuit) : « Crédits patients » et « Paramètres de caisse » (m8_caisse_suites_test.dart).
  // 24/11/2026 : « Prescripteurs & exécutants de soins » et sa fiche passent du ruban Système au ruban RH (rangée « Personnel de soins ») ; la fiche est reprise (sélecteur, onglets, indicateurs) : écart voulu, Direction.
  // 24/11/2026 : « Visites aux hospitalisés », « Sorties d'hospitalisation », « Sortie contre avis médical », « Plan des lits » et « Chambres & lits » passent du ruban Hospitalisation au ruban Accueil (rangée « Hospitalisés et lits ») : écart voulu, Direction (ruban_accueil_hospitalises_test.dart).
  // 24/11/2026 (module RH, lot 3) : « Affectation de poste » (m10-affectations, rangée « Affectations et carrière » du ruban RH) : écran de la cible sans équivalent à la maquette, écart voulu, Direction (rh_affectations_ecran_test.dart).

  // 24/11/2026 (module RH, lot 5b) : « Statistiques RH » (pil-stats-rh, rangée « RH » du ruban Pilotage, réservée au geste rh_statistiques) : écran de la cible sans équivalent à la maquette, écart voulu, Direction (pil_stats_rh_test.dart).

  // 24/11/2026 (module RH, lot 4) : « Propositions à valider » (m10-remunerations-a-valider), « Grille salariale » (m10-grille-salariale), rangée « Affectations et carrière », et l'import du classeur de la grille (imp-grille-salariale) : écrans de la cible sans équivalent à la maquette, écart voulu, Direction (rh_remuneration_ecran_test.dart).
  // 25/11/2026 : « Importation des types de pièces certifiantes » (imp-types-piece, jeu types-piece) : le jeu livré des types est vidé, le mécanisme d'importation reste ; écran de la cible sans équivalent à la maquette, écart voulu, Direction (types_pieces_vides_variables_test.dart).
  // + 25/11/2026 : « Tableau de bord — Responsable Bloc Opératoire » (accueil du rôle créé ce jour, role_responsable_bloc_test.dart) : écran de la cible sans équivalent à la maquette.
  // + 06/12/2026 : « Assurance du personnel » (M10, prise en charge interne non fiscalisée) : tableau de bord, répertoire, fiche agent et famille, bons (m10_assurance_personnel_test.dart) : écrans de la cible sans équivalent à la maquette, écart voulu, Direction.
  const ecransDeLaCible = {'m10-assurance-tableau', 'm10-assurance-repertoire', 'm10-assurance-fiche', 'm10-assurance-bons', 'm10-verifier-bon', 'm8-prises-en-charge-personnel', 'cfg-sonorisation', 'mecef-boitier', 'imp-types-piece', 'pil-stats-rh', 'm10-affectations', 'ins-premiere', 'ins-rejoindre', 'auth-secours', 'cfg-operateurs-gsm', 'm2-tarifs-consultation', 'm8-etat-caisse-modalite', 'm8-rapprochement-mm', 'm1-elements-medicaux', 'mere-synchronisation', 'mere-demandes-acces', 'cfg-synchronisation', 'm8-facture-fiche', 'm7-facture-fournisseur-fiche', 'm7-fournisseur-fiche', 'm9-compagnie-fiche', 'm6-produit-fiche', 'cfg-acte-fiche', 'm1-piece-fiche', 'm5-resultat-fiche', 'm14-soignant-fiche', 'cfg-analyse-fiche', 'm12-compte-fiche', 'm8-factures-tiers', 'm8-sessions-caisse', 'm8-remboursements-caisse', 'm8-credits-patients', 'm8-parametres-caisse', 'm3-bloc-programmation', 'm3-bloc-dossier', 'm3-poste-soins', 'm10-remunerations-a-valider', 'm10-grille-salariale', 'imp-grille-salariale', 'dash-responsable-bloc', 'm12-documents-numerises', 'cfg-parametres-poste',
    // 07/12/2026 (administration v3, passe d'intégration) : l'import du répertoire des ambulances, écran de la cible sans équivalent à la maquette.
    'imp-ambulances',
    // 07/12/2026 (configuration v2) : les imports des nomenclatures normées (CIM-10, BI-RADS, tranches d'âge du ministère), écrans de la cible sans équivalent à la maquette.
    'imp-pathologies', 'imp-birads', 'imp-tranches-age',
    // 08/12/2026 (Assurances) : « Encaissements & ventilation des paiements assureurs » et « Rejets & contestations », écrans de la cible sans équivalent à la maquette, écart voulu, Direction.
    'm9-encaissements', 'm9-rejets',
    // 08/12/2026 (Dotations) : « Fonds & donateurs » et « Dons & gratuités » (ruban « Dotations »), écrans de la cible sans équivalent à la maquette (dotations_ecrans_test.dart).
    'm8-dotations-fonds', 'm8-dons-gratuites',
    // 08/12/2026 : « Statistiques des dotations & action sociale » (stats_dotations_ecran_test.dart) et les cinq écrans de la spécification Maternité (m4_specification_test.dart).
    'pil-stats-dotations', 'm4-demande-imagerie', 'm4-hospitalisation', 'm4-suites-couches', 'm4-avortements', 'm4-saa',
    // 08/12/2026 (lot 1 des écrans, lot1_ecrans_test.dart) : écrans de la cible sans équivalent à la maquette, décidés par la Direction.
    'm2-venues-jour', 'm2-tri-arrivee', 'm3-transmissions', 'm3-evaluations-infirmieres', 'm3-bilan-hydrique', 'm3-transferts-services', 'm4-salle-naissance',
    'm4-vaccination-nouveau-ne', 'm8-cautions', 'm8-file-encaissement', 'm8-recettes-caissiers',
    // 08/12/2026 (suite du lot 1, lot1_suite_ecrans_test.dart) : urgences et santé publique, contrôle qualité, sous-traitance, comptes rendus d'imagerie.
    'm2-urgences', 'm2-maladies-declaration', 'm2-vaccinations', 'm2-maladies-chroniques', 'm5-controle-qualite', 'm5-sous-traitance', 'm2-comptes-rendus-imagerie',
    // 09/12/2026 (lot 2 des écrans du 08/12, lot3_ecrans_test.dart) : logistique, comptabilité, assurances, événements indésirables.
    'm7-retours-fournisseurs', 'm6-demandes-services', 'm6-kits-urgence', 'm6-rappels-lots', 'mecef-rapprochement-compta', 'm12-comptes-tiers', 'm12-cloture-mensuelle',
    'm12-export-comptable', 'm9-accords-prealables', 'm9-extrait-compte', 'pil-stats-assurances', 'm13-evenements-indesirables',
    // 11/12/2026 (décision de l'utilisateur) : « Rapport d'activité par secteur » (activite_secteurs_ecran_test.dart), écran de la cible sans équivalent à la maquette.
    'pil-activite-secteurs',
    // 11/12/2026 (décision de l'utilisateur) : « Bons de décaissement » (Caisse) et « Déchets biomédicaux (DASRI) » (Logistique), écrans de la cible sans équivalent à la maquette (dasri_bons_decaissement_test.dart).
    'm8-bons-decaissement', 'm10-dechets-biomedicaux'};
  // + 01/12/2026 : « Documents comptables numérisés » et « Paramètres de ce poste » (fileul) : écrans de la cible sans équivalent à la maquette (m12_documents_numerises_test.dart, cfg_parametres_poste_test.dart).
  // + 23/11/2026 : « Programmation du bloc », « Dossier opératoire » et « Mon service » (modules hospitaliers courants, m3_bloc_programmation_test.dart) : écrans de la cible sans équivalent à la maquette.
  final portes = ecransPortes(
          controleur: ControleurPoste(
              activation: ActivationMere(
                  stockage: StockageMemoire(),
                  service: FauxService(),
                  relaisPour: (_, __) => throw StateError('x')),
              config: const ConfigPoste(mode: ModePoste.fileul)),
          client: ClientMere(base: Uri.parse('http://x'), secretAdmin: 's'))
      .keys
      .where((id) => !ecransDeLaCible.contains(id))
      .toList()
    ..sort();

  // INVENTAIRE HONNÊTE : un statut « porté » ou « recetté » n'est valable que si l'identifiant est dans `ecransPortes` (un widget Flutter existe) ET
  // si l'écran est mesuré ci-dessous (fiche N1) ou mesuré à part (écran autonome, `parite_autonomes_test.dart`). Dans l'autre sens, un écran de
  // `ecransPortes` doit être déclaré : un statut en retard fait mentir `PARITE-MAQUETTE.md`.
  test('statuts déclarés et ecransPortes disent la même chose', () {
    // Le manifeste de la MAQUETTE (non adapté) : les écrans de la cible n'y figurent pas, même quand le poste les ajoute à son ruban.
    final manifeste = {for (final e in ((jsonDecode(File('../../packages/referentiels/data/manifeste.json').readAsStringSync()) as Map)['ecrans'] as List)) '${(e as Map)['id']}'};
    expect(manifeste.intersection(ecransDeLaCible), isEmpty, reason: 'un écran de la cible ne figure pas au manifeste de la maquette');
    final declares = {
      for (final e in statuts.entries)
        if (e.value == 'porté' || e.value == 'recetté') e.key
    };
    final absents = declares.where((id) => !portes.contains(id)).toList()..sort();
    expect(absents, isEmpty, reason: 'déclarés porté ou recetté mais absents de ecransPortes (aucun widget Flutter) : $absents');
    final nonDeclares = portes.where((id) => !declares.contains(id)).toList()..sort();
    expect(nonDeclares, isEmpty, reason: 'présents dans ecransPortes mais non déclarés portés dans parite-statuts.json : $nonDeclares');
    final inconnus = statuts.keys.where((id) => !manifeste.contains(id)).toList()..sort();
    expect(inconnus, isEmpty, reason: 'statuts d’identifiants absents du manifeste : $inconnus');
    // Tout écran du manifeste (hubs compris) a un statut explicite.
    final sansStatut = manifeste.where((id) => !statuts.containsKey(id)).toList()..sort();
    expect(sansStatut, isEmpty, reason: 'écrans du manifeste sans statut : $sansStatut');
    // Un écran déclaré est mesuré : il a une fiche de la maquette (N1), ou c'est un écran autonome mesuré à part.
    final sansMesure = declares.where((id) {
      final f = fiche(id);
      return f == null || (f['acces'] != 'ouvert') && f['autonome'] != true;
    }).toList()..sort();
    expect(sansMesure, isEmpty, reason: 'déclarés portés mais sans fiche mesurable : $sansMesure');
  });

  testWidgets(
      'rapport de parité N1 des écrans portés + garde des statuts déclarés',
      (t) async {
    final rapport = <Map<String, Object?>>[];
    for (final id in portes) {
      // ÉCRANS RETIRÉS PAR DÉCISION (Direction, 07/12/2026 : l'Espace patient est écarté) : hors de la navigation, donc non mesurables ici ; retrait réversible
      // (`DonneesNavigation.ecransRetiresParDecision`), le statut déclaré et le widget restent. Le rapport le dit.
      if (DonneesNavigation.ecransRetiresParDecision.contains(id)) {
        rapport.add({'id': id, 'mesure': false, 'raison': 'retiré de la navigation par décision de la Direction (07/12/2026)'});
        continue;
      }
      final p = await mesurer(t, id, rolesDeMesure[id] ?? 'admin', activiteRouverte: fermes.contains(id), fixture: fixtures[id] ?? const {});
      if (p == null) {
        rapport.add({
          'id': id,
          'mesure': false,
          'raison': 'aucune fiche de la maquette (lancer extraire-ecrans.js), ou écran autonome mesuré à part (parite_autonomes_test.dart)'
        });
        continue;
      }
      rapport.add({
        'id': id,
        'mesure': true,
        'attendus': p.attendus,
        'presents': p.presents,
        'taux': double.parse(p.taux.toStringAsFixed(3)),
        'manquants': p.manquants
      });
      final declare = '${statuts[id] ?? 'non commencé'}';
      if (declare == 'porté' || declare == 'recetté') {
        // Libellés de la maquette RETIRÉS par une décision de la Direction de Baguidi (jamais un oubli) : ils ne sont pas réclamés.
        final manquants = [for (final x in p.manquants) if (!(_retiresParDecision[id] ?? const <String>{}).contains(x)) x];
        // Toutes les fautes sont relevées d'un coup (un écran en défaut n'en masque pas un autre).
        if (manquants.isNotEmpty) _fautesParite.add('$id est déclaré « $declare » mais il manque : $manquants');
      }
    }
    expect(_fautesParite, isEmpty, reason: _fautesParite.join('\n'));
    File('../../docs/architecture/rapport-parite-flutter.json')
        .writeAsStringSync(const JsonEncoder.withIndent(' ').convert({
      '_doc':
          'ENGENDRÉ par apps/poste/test/parite_ecrans_test.dart — ne pas éditer. Parité N1 (contenu) des écrans Flutter portés contre la maquette.',
      'ecrans_du_manifeste':
          donnees.manifeste.tousLesEcrans.where((e) => !e.hub).length,
      'ecrans_portes': portes.length,
      'ecrans': rapport,
    }));
  });
}

/// Libellés de la maquette retirés d'un écran par DÉCISION de la Direction de Baguidi, écran par écran (le rapport les mesure toujours, il ne les réclame plus).
const Map<String, Set<String>> _retiresParDecision = {
  // ADAPTÉ (passe d'intégration du 09/12/2026, RD-N41) — FUSIONS EN ONGLETS (Direction, 08/12/2026 au soir, `ecransFusionnesEnOnglets`) : l'écran absorbé quitte la navigation,
  // son lien ouvre son onglet dans l'écran qui reste ; ses libellés d'en-tête, de cartes et de colonnes ne sont plus ceux de la page mesurée.
  'cfg-entetes': {
    'l’unique identité légale imprimée sur tous les états de la clinique.',
    'ifu imprimé',
    'rccm imprimé',
    'version en force',
    'états alimentés',
    'paramètres fiscaux et validation',
    'identité légale imprimée sur chaque état',
  },
  'm11-avances': {
    'octroi et suivi du remboursement des avances, avec retenue automatique sur le bulletin.',
    'avances accordées',
    'montant total accordé',
    'restant dû',
    'retenues mensuelles',
    'toutes les avances',
    'archivés',
    'n°',
    'date',
    'mat.',
    'motif',
    'montant accordé',
    'mensualités',
    'retenue mensuelle',
  },
  'm2-prescriptions': {
    'registre unique des prescriptions d’ordonnance et de soins, quelle qu’en soit l’origine.',
    'prescriptions de soins',
    'en attente de règlement',
    'toutes',
    'en cours',
    'type',
    'origine',
    'destinataire',
    'nouvelle prescription de soins',
  },
  // FUSION des tableaux de bord « Maternité » et « Sage-femme » (Direction, 08/12/2026 : « tableau de bord Responsable Maternité fusionné », `ecransFusionnes`).
  'dash-maternite': {'tableau de bord — maternité'},
  'dash-sage-femme': {'travail en cours, termes proches, grossesses à risque et activité de la maternité — sans finance.', 'ce que votre profil ne voit pas'},
  // RUBANS PAR PARCOURS (Direction, 08/12/2026, nuit, arbitré : `planRubans`) : les rangées sont redécoupées et renommées ; la page d'accueil d'un module ne reprend plus
  // l'ancien titre de rangée de la maquette, et « Accueil du jour » passe en tête de l'Accueil (liste « Module concerné » de « Contacter l'éditeur »).
  'hub-cfg': {'tous les écrans du module cfg — configuration clinique.'},
  'hub-m10': {'tous les écrans du module m10 — ressources humaines.'},
  'hub-m12': {'tous les écrans du module m12 — comptabilité syscohada.'},
  'hub-m13': {'tous les écrans du module m13 — administration & ambulance.'},
  'hub-m3': {'tous les écrans du module m3 — hospitalisation.'},
  'hub-m4': {'tous les écrans du module m4 — maternité, naissances & décès.'},
  'hub-m8': {'tous les écrans du module m8 — facturation & caisse.'},
  'parametres-hub': {'configuration clinique # écran(s)'},
  'contact-editeur': {'m2 — rdv, visites & consultations'},
  // 07/12/2026 (Configuration v2) : le tableau figé des deux notes de service (objet, moteur piloté) est remplacé par les paramètres réels, leur statut et leur historique.
  'cfg-regles': {'objet', 'moteur piloté'},
  // 01/12/2026 : carte d'indicateur retirée (quatre cartes au plus, Direction).
  'm13-plan-annuel': {'budget prévu', 'budget réalisé'},
  // 01/12/2026 : carte d'indicateur retirée (quatre cartes au plus, Direction).
  'm10-presences': {'pointages comptés'},
  // 01/12/2026 : le tableau des badges ne garde que quatre indicateurs (Direction) ; « Retirés (perte, départ) » quitte l'écran.
  'm10-badges': {'retirés (perte, départ)'},
  // 01/12/2026 (Direction : quatre cartes KPI, jamais cinq) — une carte quitte chacun de ces écrans, le calcul reste ; écarts voulus.
  'adm-enquetes': {'modèles en attente de validation'},
  'adm-satisfaction': {'recommanderaient la clinique', 'avec commentaire libre'},
  // ÉCART VOULU (Direction, 06/12/2026, MECeF : « valeurs inventées retirées ») : la « TVA régularisée » des avoirs était RECALCULÉE par le poste (jamais rendue par la DGI) ;
  // la carte devient « Avoirs certifiés » (code MECeF/DGI reçu). La TVA d'un avoir se lit dans la réponse de la DGI, au registre.
  'mecef-avoirs': {'tva régularisée'},
  // ÉCART VOULU (passe d'intégration, 07/12/2026 ; refonte MECeF « rien d'inventé ») : « Mode de transmission », « Délai avant nouvelle tentative » et « Archivage automatique » étaient
  // trois champs de la maquette QU'AUCUN CODE NE LISAIT (valeurs posées dans le formulaire, sans effet) : retirés, pas recréés. Les « Contrôles automatiques à l'émission » étaient une
  // liste FIGÉE de coches toujours vertes : l'écran montre désormais les « Contrôles à l'émission (état réel) », calculés.
  // ÉCART VOULU (refonte du tableau de bord fiscal, Direction 06/12/2026, et AIB jamais pour un patient, 01/12/2026) : les cartes de la maquette deviennent le chiffre
  // d'affaires normalisé du jour et du mois, les pièces en attente et en erreur ; « AIB collecté » n'a plus d'objet ; « Dernière synchronisation » (date supposée) est remplacée
  // par l'état du dernier test réel ; « Recettes déclarées et TVA » par « Chiffre d'affaires normalisé (12 mois) ».
  'mecef-dashboard': {
    'factures émises aujourd’hui',
    'factures refusées',
    'aib collecté',
    'dernière synchronisation',
    'recettes déclarées et tva (# mois)',
  },
  // ÉCART VOULU (registre fiscal refondu, Direction 06/12/2026 : « le hors taxes et la TVA sont ceux de la réponse de la DGI, ou non transmis ») : « Montant HT » et « Montant TTC »
  // deviennent « Hors taxes (DGI) » et « TVA (DGI) » ; la « Nature » se lit au type fiscal (FV / FA) et reste une colonne au choix (« Colonnes ») du tableau.
  'mecef-factures': {'nature', 'montant ht', 'montant ttc'},
  // ÉCART VOULU (journal fiscal inaltérable, Direction 06/12/2026) : le journal des transactions de la maquette (réussies, échouées, réémissions ; identifiant, client,
  // montant, code de retour, statut) devient le JOURNAL FISCAL de l'e-MCF : action, utilisateur, poste, référence, code MECeF/DGI, NIM, résultat, détail, horodatage à la
  // seconde ; ses compteurs sont les validations de la DGI, les rejets et les retransmissions.
  'mecef-journal': {
    'réussies',
    'échouées',
    'réémissions',
    'horodatage',
    'identifiant mecef',
    'client',
    'montant',
    'code de retour',
    'statut',
    // La colonne « Opération » du journal de la maquette n'existe pas non plus au journal fiscal : jusqu'au 08/12/2026 le mot n'était trouvé que par hasard dans la pastille
    // « Opérations de caisse » du ruban « Finances » ; le MECeF est désormais au ruban « Compta », sans elle.
    'opération',
  },
  'mecef-config': {
    'mode de transmission',
    'délai avant nouvelle tentative (minutes)',
    'archivage automatique des factures transmises',
    'contrôles automatiques à l’émission',
  },
  // ÉCART VOULU (Direction, arbitrage de clôture du 07/12/2026) : « la Direction » remplace « la Directrice Administrative » dans les textes des bons de commande.
  'm7-commandes': {
    'commandes fournisseurs, validation par la directrice administrative et transmission.',
    'toute commande d’achat de stock gros doit être validée par la directrice administrative avant transmission au fournisseur.',
  },
  // + (transmission e-MCF réelle) « Synchroniser maintenant » (simulation) devient « Relancer tout » ; la TVA d'une pièce est celle de la réponse de la DGI, lue au registre.
  'mecef-transmission': {'taux de réussite', 'tva', 'synchroniser maintenant'},
  // ÉCART VOULU (« rien d'inventé ») : l'historique des états lit le JOURNAL RÉEL des éditions ; le jeu n'en porte aucune, le tableau vide le dit (ses colonnes paraissent dès la première édition).
  'rapports-historique': {'réf. document', 'état édité', 'généré par'},
  'm12-seuil-rentabilite': {'charges fixes', 'marge sur coût variable'},
  'm11-cotisations': {'masse salariale brute'},
  'm14-securite-utilisateurs': {'sessions ouvertes', 'mots de passe à renouveler'},
  'm2-dossiers-consultation': {'venues du jour'},
  'm3-stats-hospitalisations': {'séjours terminés', 'séjours en cours'},
  'm2-stats-consultations': {'rendez-vous planifiés, non encore honorés'},
  // 01/12/2026 : le bandeau « Les actes de planification familiale … sont NON COUVERTS par les assurances » quitte les Comptes rendus de maternité.
  'm4-comptes-rendus': {'non couverts'},
  // 01/12/2026 : l'indicateur « Délai de verrouillage » quitte les Sessions (quatre indicateurs, pas cinq) ; écart voulu, Direction.
  'm14-sessions': {'délai de verrouillage'},
  // 30/11/2026 : l'écran « État de caisse journalier » est refondu : les pièces et le détail des factures du jour ne font plus qu'un seul tableau (« Pièces du … »), avec la colonne Mode ; écart voulu, Direction.
  'm8-caisse': {'pièces de la journée — reçus et reliquats', 'détail des factures du #/#/#'},
  // 24/11/2026 : le tableau « Appairage des postes et des mobiles » est refait en CRUD complet : la colonne « Agent » devient « Utilisateur système » (le code est attribué à un compte) et « Dernier contact » devient « Dernier échange » ; écart voulu.
  // 24/11/2026 (essai piloté, image 167) : le compteur « Horloge à vérifier » quitte l'écran (la colonne Horloge et la note des appareils en dérive restent) ; écart voulu.
  'mere-appareils': {'agent', 'dernier contact', 'horloge à vérifier'},
  // 24/11/2026 (routes de la console, bandeaux) : la note d'explication « Débloquer remet l'appareil… ; Révoquer le retire… » quitte l'écran Intégrité. Les commandes Débloquer et
  // Révoquer restent sur chaque ligne d'appareil bloqué : sans appareil bloqué (jeu de mesure), leur nom n'est plus à l'écran ; écart voulu.
  'mere-integrite': {'débloquer', 'révoquer'},
  // 25/11/2026 (réseau local) : le compteur « Adresse locale » devient le TABLEAU des adresses IPv4 (adresse complète à saisir, « Copier » par adresse) et « Tester depuis un poste »
  // devient « Tester depuis cette machine » (le test part de la mère) ; écart voulu.
  'mere-reseau': {'adresse locale', 'tester depuis un poste'},
  // 24/11/2026 : la carte « Lot de migration » (système d'origine, référence du lot, date de tirage) quitte l'écran de reprise de stock : plus aucune mention du logiciel tiers ; écart voulu.
  // 01/12/2026 (Direction : quatre cartes) : la carte « Valorisés par la clinique » quitte aussi cet écran.
  'm6-import-grand-stock': {'lot de migration', 'valorisés par la clinique'},
  // 16/11/2026 (section 8) : la facture d'un PATIENT est normalisée MECeF sans acheteur ni AIB — le bloc « FACTURE NORMALISÉE » quitte l'écran.
  // 01/12/2026 : « on ne fait pas de remise » : les champs Remise, Type de remise, Motif de remise quittent la saisie d'une ligne ; écart voulu, Direction.
  // 06/12/2026 : l'encadré « Rappels » (trois notes) quitte l'écran de facturation ; écart voulu, Direction.
  // 09/12/2026 (utilisateur) : « Facture pro-forma » et « Ticket de caisse » quittent le bloc « Actions » ; ils sont DANS la fenêtre du récapitulatif qu'ouvre « Enregistrer et
  // encaisser » (avec « Régler en plusieurs modes ») ; écart voulu, la commande reste offerte.
  'm8-facturation': {'ifu de l’acheteur', 'nom de l’acheteur', 'taux d’aib', 'remise', 'motif de remise', 'rappels', 'facture pro-forma', 'ticket de caisse'},
  // 21/11/2026 : le méga-menu « Importation de données » (26 écrans) quitte le ruban Système, remplacé par le lien « Importation de données » (suffixe « IMP » retiré le 23/11/2026) : le libellé du catalogue des actes, que la maquette
  // ne montrait que dans ce menu (le jeu « tarifs et prix » a remplacé le jeu du catalogue des actes), n'est plus à l'écran.
  'imp-accueil': {'importation du catalogue des actes', 'ouvrir'},
  // 23/11/2026 : les cartes de jeu d'import suivent le modèle des hubs (la carte entière ouvre, flèche à droite) : le bouton « Ouvrir » disparaît ; écart voulu.
  // 23/11/2026 : « les quatorze certificats… » devient « les certificats… » (le nombre se calculait mal : 15 types).
  // 23/11/2026 : plus de validation manuelle d'un jeu d'importation (« Supporté » suffit) : le bouton « Valider » quitte l'écran du jeu des analyses.
  'imp-analyses': {'valider'},
  // 23/11/2026 : le cadre « Ce que l’ouverture engage » (3 notes RG-01, RG-09, date de naissance) quitte l’écran d’ouverture d’un dossier patient ; écart voulu.
  // 08/12/2026 : la section « Couverture assurance (M9) » quitte la page d'ouverture ; la couverture s'ajoute à « Assurés et cartes » (M9). La carte devient « Identité et
  // coordonnées », la description le dit ; écart voulu, Direction.
  'm1-patient-nouveau': {
    'ce que l’ouverture engage',
    'identité, coordonnées et couverture',
    'identité, coordonnées, âge déclaré à défaut de date de naissance et couverture d’assurance — le premier acte du parcours.',
    'compagnie d’assurance',
    'numéro de police',
    'taux de prise en charge (%)',
    'expiration de la carte',
  },
  // 23/11/2026 : le cadre « Ce que la validation écrit » (3 notes RG-03, magasin compté, article non compté) quitte l’écran de la feuille d’inventaire ; écart voulu.
  // ÉCART VOULU (Direction, 06/12/2026, pharmacie & stocks S7) : la feuille d'inventaire se saisit en COMPTAGE AVEUGLE — le compteur ne voit ni le stock théorique, ni les écarts,
  // ni leur valeur avant la clôture du comptage ; ces libellés de la maquette ne s'affichent donc pas sur la feuille (ils figurent à l'état d'inventaire validé).
  'm6-inventaire-feuille': {'ce que la validation écrit', 'articles inventoriés', 'écarts constatés', 'valeur des écarts', 'valeur'},
  'cfg-types-piece': {'les quatorze certificats et attestations que la clinique délivre.'},
  // 08/12/2026 : les colonnes Famille, Secteur, En vigueur depuis et Version de « Tarifs et prix » sont masquées à l'ouverture (menu « Colonnes ») ; écart voulu, Direction.
  'cfg-tarifs': {'famille', 'secteur', 'en vigueur depuis', 'version'},
  // 08/12/2026 (Importations) : chaque modèle porte les colonnes de la fiche d'aujourd'hui ; la description du jeu les énumère, la phrase de la maquette est allongée.
  'imp-assureurs': {'compagnies d’assurance : code, raison sociale, contacts, état de la convention.'},
  'imp-couvertures-assurance': {'changement de couverture d’un assuré à une date d’effet : compagnie, police, motif, expiration de la carte. la couverture en cours est close la veille.'},
  // 08/12/2026 : la carte « Rappels de facturation » est retirée de « Nouvelle ordonnance » et de la fiche de consultation (les règles demeurent) ; écart voulu, Direction.
  'm2-consultation-fiche': {'rappels de facturation'},
  // 08/12/2026 au soir : « Annuler » du formulaire devient « Abandonner l'ordonnance » (le « Annuler » de la fenêtre de récapitulatif revient au formulaire).
  'm2-ordonnance-nouvelle': {'rappels de facturation', 'annuler'},
  // 08/12/2026 (Assurances) : quatre cartes « actifs / suspendus, assurés, encours global, créances échues » à « Compagnies partenaires » ; écart voulu, Direction.
  'm9-compagnies': {'conventions actives', 'assurés couverts', 'créances totales'},
  // 23/11/2026 : même correction pour « Certificats & attestations » : « les quatorze pièces… » devient « les pièces… ».
  'm1-pieces': {'délivrance, numérotation et impression des quatorze pièces certifiantes de la clinique.'},
  // 23/11/2026 : « Certificats médicaux » lit le registre UNIQUE de « Certificats & attestations » : les sept cartes de gabarits de la maquette cèdent la place aux types de `typesPiece` (une source, jamais deux).
  'cfg-certificats': {
    // 24/11/2026 : l'écran des tarifs prend le nom commun « Tarifs des certificats & attestations » (écart voulu, Direction).
    'certificats médicaux',
    'certificat médical de reposaucun délivré',
    'certificat médical de grossesseaucun délivré',
    'attestation d’accouchementaucun délivré',
    'certificat médical initialaucun délivré',
    'certificat médical de guérisonaucun délivré',
    'certificat prénuptialaucun délivré',
    'certificat d’aptitude physiqueaucun délivré',
  },
  // 26/11/2026 : « Baseline financière 2025 » devient « Exercice de référence » ; l'année n'est plus écrite en dur (elle vient du classeur importé) ; écart voulu, Direction.
  'm12-baseline-2025': {'baseline financière 2025', 'compte de résultat réel de l’exercice 2025, servant de référence de comparaison à l’exercice courant.'},
  // 25/11/2026 (images 187 et 188) : « DAF » et « DA » deviennent « Direction » sur le circuit des besoins (« Arbitrage & validation Direction », « En attente d’arbitrage Direction ») ; écart voulu.
  'm7-besoins': {'en attente d’arbitrage daf', 'arbitrage & validation daf'},
};
