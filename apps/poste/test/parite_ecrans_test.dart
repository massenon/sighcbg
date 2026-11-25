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
  const ecransDeLaCible = {'imp-types-piece', 'pil-stats-rh', 'm10-affectations', 'ins-premiere', 'ins-rejoindre', 'auth-secours', 'cfg-operateurs-gsm', 'm2-tarifs-consultation', 'm8-etat-caisse-modalite', 'm8-rapprochement-mm', 'm1-elements-medicaux', 'mere-synchronisation', 'mere-demandes-acces', 'cfg-synchronisation', 'm8-facture-fiche', 'm7-facture-fournisseur-fiche', 'm7-fournisseur-fiche', 'm9-compagnie-fiche', 'm6-produit-fiche', 'cfg-acte-fiche', 'm1-piece-fiche', 'm5-resultat-fiche', 'm14-soignant-fiche', 'cfg-analyse-fiche', 'm12-compte-fiche', 'm8-factures-tiers', 'm8-sessions-caisse', 'm8-remboursements-caisse', 'm8-credits-patients', 'm8-parametres-caisse', 'm3-bloc-programmation', 'm3-bloc-dossier', 'm3-poste-soins', 'm10-remunerations-a-valider', 'm10-grille-salariale', 'imp-grille-salariale', 'dash-responsable-bloc'};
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
        expect(manquants, isEmpty,
            reason:
                '$id est déclaré « $declare » mais il manque : $manquants');
      }
    }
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
  'm6-import-grand-stock': {'lot de migration'},
  // 16/11/2026 (section 8) : la facture d'un PATIENT est normalisée MECeF sans acheteur ni AIB — le bloc « FACTURE NORMALISÉE » quitte l'écran.
  'm8-facturation': {'ifu de l’acheteur', 'nom de l’acheteur', 'taux d’aib'},
  // 21/11/2026 : le méga-menu « Importation de données » (26 écrans) quitte le ruban Système, remplacé par le lien « Importation de données » (suffixe « IMP » retiré le 23/11/2026) : le libellé du catalogue des actes, que la maquette
  // ne montrait que dans ce menu (le jeu « tarifs et prix » a remplacé le jeu du catalogue des actes), n'est plus à l'écran.
  'imp-accueil': {'importation du catalogue des actes', 'ouvrir'},
  // 23/11/2026 : les cartes de jeu d'import suivent le modèle des hubs (la carte entière ouvre, flèche à droite) : le bouton « Ouvrir » disparaît ; écart voulu.
  // 23/11/2026 : « les quatorze certificats… » devient « les certificats… » (le nombre se calculait mal : 15 types).
  // 23/11/2026 : plus de validation manuelle d'un jeu d'importation (« Supporté » suffit) : le bouton « Valider » quitte l'écran du jeu des analyses.
  'imp-analyses': {'valider'},
  // 23/11/2026 : le cadre « Ce que l’ouverture engage » (3 notes RG-01, RG-09, date de naissance) quitte l’écran d’ouverture d’un dossier patient ; écart voulu.
  'm1-patient-nouveau': {'ce que l’ouverture engage'},
  // 23/11/2026 : le cadre « Ce que la validation écrit » (3 notes RG-03, magasin compté, article non compté) quitte l’écran de la feuille d’inventaire ; écart voulu.
  'm6-inventaire-feuille': {'ce que la validation écrit'},
  'cfg-types-piece': {'les quatorze certificats et attestations que la clinique délivre.'},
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
  // 25/11/2026 (images 187 et 188) : « DAF » et « DA » deviennent « Direction » sur le circuit des besoins (« Arbitrage & validation Direction », « En attente d’arbitrage Direction ») ; écart voulu.
  'm7-besoins': {'en attente d’arbitrage daf', 'arbitrage & validation daf'},
};
