import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/core/config_poste.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/shell/recherche_globale.dart' show ecranOuvertAuRole;
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/donnees/persistance.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/modules/cfg/cfb_livraison.dart';
import 'package:sigh_poste/modules/cfg/cfb_systeme.dart';
import 'package:sigh_poste/modules/mere/mrc_sources.dart';

import '../tool/preparer_jeu_livraison.dart' show fichiersLivraisonSansJeu;
import 'aide_nettoyage.dart';
import 'aide_polices.dart';
import 'm14_aide.dart';

/// LA LIVRAISON SANS JEU (Direction, 23/11/2026) : un build « sans jeu » démarre avec zéro patient, zéro facture, zéro lot de stock, et la configuration intacte ; l'onglet
/// « Jeux de test » et les commandes qui y mènent sont ABSENTS. Un build avec jeu (les tests) garde tout.
void main() {
  setUpAll(chargerPolices);
  tearDown(() {
    LivraisonJeu.sansJeu = false;
    ToastsSigh.viderPourTests();
    CfbPersistance.disponible = () => false;
  });

  const jeu = 'assets/donnees/jeu';
  late Directory sortie;
  late Map<String, String> fichiers;

  setUpAll(() {
    // Ce que `tool/preparer_jeu_livraison.dart` écrit dans le build : exactement ces fichiers, rien d'autre.
    fichiers = fichiersLivraisonSansJeu(jeu);
    sortie = Directory.systemTemp.createTempSync('sigh-sans-jeu-');
    fichiers.forEach((nom, contenu) => File('${sortie.path}/$nom').writeAsStringSync(contenu));
  });
  tearDownAll(() => supprimerTemp(sortie));

  Magasin sansJeu() => Magasin.depuisDossier(LivraisonJeu.collectionsLivrees(), sortie.path);
  Magasin complet() => Magasin.depuisDossier(Magasin.collectionsDuJeu, jeu);

  test('le réglage : build avec jeu par défaut (tests, développement) ; sans jeu quand on le pose', () {
    expect(LivraisonJeu.avecJeu, isTrue);
    expect(LivraisonJeu.collectionsAChargerAuDemarrage(), Magasin.collectionsDuJeu);
    LivraisonJeu.sansJeu = true;
    expect(LivraisonJeu.avecJeu, isFalse);
    expect(LivraisonJeu.collectionsAChargerAuDemarrage(), LivraisonJeu.collectionsLivrees());
    expect(LivraisonJeu.collectionsLivrees().length, lessThan(Magasin.collectionsDuJeu.length ~/ 2));
  });

  test('les assets livrés sans jeu : AUCUN fichier d\'activité, aucune fiche fictive, journal vide', () {
    final noms = fichiers.keys.map((n) => n.replaceAll('.json', '')).toSet();
    final conservees = cfbCollectionsConservees();
    for (final n in noms.difference({'referentiels'})) {
      expect(conservees.contains(n), isTrue, reason: '$n n\'est pas de la configuration : il ne se livre pas');
    }
    for (final n in ['patients', 'factures', 'avoirs', 'consultations', 'ordonnances', 'ecritures', 'mouvements', 'lots', 'admissions', 'bulletins', 'accouchements', 'dispensations']) {
      expect(noms, isNot(contains(n)), reason: n);
    }
    // Aucune ligne des fichiers livrés ne porte le marquage « fictif » des référentiels ; les fichiers du jeu complet, eux, le portent.
    for (final n in ['produits', 'fournisseurs', 'souscripteurs', 'prestataires']) {
      expect(jsonDecode(fichiers['$n.json']!), isEmpty, reason: n);
    }
    expect(jsonDecode(fichiers['audit.json']!), isEmpty);
    expect(jsonDecode(fichiers['utilisateurs.json']!), isEmpty, reason: 'les comptes sans mot de passe du jeu partent');
    // 24/11/2026 (Direction) : le référentiel statique livré ne porte plus la liste des analyses ni le barème de garanties (exportés dans docs/donnees-livrees), mais garde `typesChambre` et `paramFiscal`.
    final ref = (jsonDecode(fichiers['referentiels.json']!) as Map).cast<String, Object?>();
    final refComplet = (jsonDecode(File('$jeu/referentiels.json').readAsStringSync()) as Map).cast<String, Object?>();
    expect(ref['analyses'], isEmpty);
    // 11/12/2026 (utilisateur) : le barème de remboursement est livré, identique au jeu complet.
    expect(ref['garanties'], refComplet['garanties']);
    expect(ref['typesChambre'], refComplet['typesChambre']);
    expect(ref['paramFiscal'], refComplet['paramFiscal']);
    // Les collections de données chiffrées : des fichiers `[]` (le nombre de fichiers livrés ne change pas).
    for (final n in cfbCollectionsLivreesVides) {
      // 02/12/2026 : tarifs, versions de prix et analyses gardent la part des familles de `cfbFamillesTarifLivrees` (voir le test dédié).
      if (cfbCollectionsLivreesFiltrees.contains(n)) continue;
      if (fichiers.containsKey('$n.json')) expect(jsonDecode(fichiers['$n.json']!), isEmpty, reason: n);
    }
  });

  test('un build sans jeu démarre à ZÉRO patient, facture et lot de stock, avec la configuration intacte', () {
    final m = sansJeu();
    for (final n in ['patients', 'factures', 'avoirs', 'consultations', 'ordonnances', 'ecritures', 'mouvements', 'lots', 'dispensations', 'admissions', 'bulletins', 'demandesAnalyses', 'rendezvous']) {
      expect(m.collection(n).toutes, isEmpty, reason: n);
    }
    final ref = complet();
    // Services, spécialités, tarifs, plan comptable, rôles et droits : les mêmes fiches que le jeu complet (rien de perdu).
    for (final n in ['secteurs', 'specialites', 'comptes', 'rbac', 'rolesBase', 'modulesManifeste', 'modulesActifs', 'postes', 'naturesFacture', 'typesVersement', 'modalitesVersement', 'chambres', 'lits']) {
      // Les fiches marquées FICTIVES du jeu (le poste « Assistant de Direction » de l'organigramme) ne partent pas dans un build sans jeu : seul écart avec le jeu complet.
      final attendues = ref.collection(n).toutes.where((f) => f['fictif'] != true).toList();
      expect(m.collection(n).toutes.length, attendues.length, reason: n);
      expect(jsonEncode(m.collection(n).toutes), jsonEncode(attendues), reason: n);
    }
    // Direction, 25/11/2026 : AUCUN type de pièce certifiante livré (classeur et import « types-piece »).
    expect(m.collection('typesPiece').toutes, isEmpty);
    expect(m.collection('secteurs').actives, isNotEmpty);
    expect(m.collection('specialites').actives.length, 14);
    expect(m.collection('comptes').actives.length, greaterThan(1000));
    expect(m.collection('rolesBase').actives, isNotEmpty);
    // ÉCART VOULU du 24/11/2026 (Direction : « tout exporter en xlsx puis tout vider ») : tarifs, catalogues, analyses, imagerie, assureurs, garanties, grilles… sont VIDES,
    // alors que le jeu complet les porte ; leurs classeurs sont dans `docs/donnees-livrees/`.
    for (final n in cfbCollectionsLivreesVides) {
      if (cfbCollectionsLivreesFiltrees.contains(n)) continue; // gardées pour les familles de `cfbFamillesTarifLivrees` (02/12/2026)
      expect(m.collection(n).toutes, isEmpty, reason: '$n est vidé en livraison sans jeu');
    }
    // 02/12/2026 : le catalogue tarifaire n'est plus vide aux onglets « Séjours et forfaits » et « Examens médico-techniques » ; seules les familles listées sont gardées.
    expect({for (final p in m.collection('tarifs').toutes) '${p['famille']}'}, cfbFamillesTarifLivrees.toSet());
    expect(m.collection('analyses').toutes, isNotEmpty);
    expect(ref.collection('tarifs').toutes, isNotEmpty, reason: 'le jeu complet (tests, démonstration) les garde');
    expect(m.referentiel('analyses'), isEmpty);
    expect(m.referentiels['garanties'], isNotNull, reason: 'le barème de remboursement est livré (11/12/2026)');
  });

  Object? sansNuls(Object? v) => v is Map ? {for (final e in v.entries) if (e.value != null) e.key: sansNuls(e.value)} : (v is List ? [for (final x in v) sansNuls(x)] : v);

  test('PARITÉ avec le vidage : le magasin sans jeu est exactement ce que laisse la suppression physique du jeu complet', () {
    final m = sansJeu();
    final vide = complet();
    cfbViderActivite(vide, 'parité livraison sans jeu');
    for (final n in LivraisonJeu.collectionsLivrees()) {
      if (n == 'audit') continue; // le vidage y écrit sa ligne de trace
      if (cfbCollectionsLivreesVides.contains(n)) continue; // écart voulu du 24/11/2026 : le vidage du jeu GARDE ces données de configuration, la livraison les retire
      expect(jsonEncode(sansNuls(m.collection(n).toutes)), jsonEncode(sansNuls(vide.collection(n).toutes)), reason: n);
    }
  });

  test('l\'épuration est idempotente : un magasin chargé depuis des assets déjà épurés ne change pas', () {
    final m = sansJeu();
    final avant = {for (final n in LivraisonJeu.collectionsLivrees()) n: jsonEncode(sansNuls(m.collection(n).toutes))};
    LivraisonJeu.epurerMagasin(m);
    for (final n in LivraisonJeu.collectionsLivrees()) {
      if (n == 'audit') continue;
      expect(jsonEncode(sansNuls(m.collection(n).toutes)), avant[n], reason: n);
    }
    // Garde-fou : sur le jeu COMPLET chargé par erreur, l'épuration retire bien l'activité des collections conservées.
    final c = complet();
    expect(c.collection('produits').toutes, isNotEmpty);
    LivraisonJeu.epurerMagasin(c);
    expect(c.collection('produits').toutes, isEmpty);
  });

  test("l'ordre RÉEL du démarrage : épurer le jeu de départ puis brancher la persistance ne lève pas (poste blanc au premier lancement, 24/11/2026)", () async {
    final m = sansJeu();
    LivraisonJeu.epurerMagasin(m);
    final dossier = Directory.systemTemp.createTempSync('sigh_demarrage_');
    addTearDown(() => dossier.deleteSync(recursive: true));
    await m.brancherPersistance(PersistanceFichiers('${dossier.path}/magasin'), migrer: false);
    expect(m.collection('patients').toutes, isEmpty, reason: 'zéro patient : le jeu de départ est épuré');
  });

  casM14('build sans jeu : l\'onglet « Jeux de test » et « Réinitialiser le jeu de données » sont ABSENTS (non grisés) ; le reste de l\'écran reste', (t) async {
    LivraisonJeu.sansJeu = true;
    final m = magasinM14();
    await ouvrirM14(t, m, 'cfg-systeme');
    expect(find.text('Jeux de test'), findsNothing);
    expect(find.byKey(const Key('kit:onglet:reinitialisation')), findsNothing);
    expect(find.widgetWithText(BoutonSigh, 'Réinitialiser le jeu de données'), findsNothing);
    for (final k in ['Installation et données', 'Corbeille', 'Barème d’évaluation', 'Paramètres']) {
      expect(find.text(k), findsWidgets, reason: k);
    }
    for (final b in ['Exporter les données', 'Sauvegardes']) {
      expect(find.widgetWithText(BoutonSigh, b), findsOneWidget, reason: b);
    }
  });

  casM14('build avec jeu (les tests) : l\'onglet et le bouton sont là', (t) async {
    final m = magasinM14();
    await ouvrirM14(t, m, 'cfg-systeme');
    expect(find.text('Jeux de test'), findsWidgets);
    expect(find.widgetWithText(BoutonSigh, 'Réinitialiser le jeu de données'), findsOneWidget);
  });

  test('« Réinitialisation de production » (mere-reinit) : retirée de la navigation du build sans jeu (ruban, cartes, plan, recherche, droits de lecture) ; présente avec le jeu', () {
    final avec = DonneesNavigation.depuisDossier();
    expect(avec.manifeste.ecran('mere-reinit'), isNotNull, reason: 'avec le jeu, l’écran est au manifeste');
    LivraisonJeu.sansJeu = true;
    final sans = DonneesNavigation.depuisDossier();
    expect(sans.manifeste.ecran('mere-reinit'), isNull);
    expect([for (final r in sans.manifeste.rangees) ...r.ecrans], isNot(contains('mere-reinit')), reason: 'ni dans une rangée du ruban ni dans une carte de hub');
    expect(sans.manifeste.tousLesEcrans.length, avec.manifeste.tousLesEcrans.length - 1, reason: 'un seul écran retiré (écart daté de parité)');
    for (final r in ['admin', 'da', 'direction']) {
      expect(ecranOuvertAuRole(sans, r, 'mere-reinit'), isFalse, reason: r);
    }
  });

  test('mise en service de la mère : sans jeu, l\'étape « Jeu de départ » est faite d\'office (rien à choisir)', () async {
    final m = magasinM14();
    final s = MrcSourcesReelles(magasin: m, horloge: () => DateTime(2026, 11, 23));
    var c = await s.constats(const ConfigPoste(mode: ModePoste.fileul), null);
    expect(c['jeu_depart'], isFalse);
    LivraisonJeu.sansJeu = true;
    c = await s.constats(const ConfigPoste(mode: ModePoste.fileul), null);
    expect(c['jeu_depart'], isTrue);
  });

  // --- ÉCRANS DE TARIFICATION DU BUILD SANS JEU (Direction, 24/11/2026) : état vide clair, aucune exception sur des collections vides. ---
  const ecransTarification = [
    'cfg-tarifs', 'cfg-catalogue', 'cfg-certificats', 'cfg-types-piece', 'cfg-imagerie-catalogue', 'm1-pieces', 'm2-tarifs-consultation', 'm5-catalogue',
    'm9-compagnies', 'm9-conventions', 'm10-primes', 'm10-sanctions', 'm13-repertoire-ambulances', 'm6-etiquetage', 'm6-import-grand-stock', 'm3-chambres',
  ];
  for (final e in ecransTarification) {
    casM14("build sans jeu : « $e » s’ouvre sans exception sur des données vidées", (t) async {
      LivraisonJeu.sansJeu = true;
      await ouvrirM14(t, sansJeu(), e, role: 'admin');
      expect(t.takeException(), isNull, reason: e);
      expect(find.byType(Scaffold).evaluate().isNotEmpty || find.byType(Text).evaluate().isNotEmpty, isTrue);
    });
  }

  casM14("build sans jeu : « Tarifs et prix » porte les journées, les analyses et l’imagerie tarifées (02/12/2026) et propose toujours l’import", (t) async {
    LivraisonJeu.sansJeu = true;
    await ouvrirM14(t, sansJeu(), 'cfg-tarifs', role: 'admin');
    expect(find.byKey(const Key('cft:vide-referentiel')), findsNothing, reason: 'les familles gardées sont livrées');
    expect(find.byKey(const Key('importer-tarifs')), findsWidgets, reason: 'bouton Importer');
  });

  casM14("build sans jeu : « Catalogue tarifaire » porte les familles gardées (plus d’état vide global) et propose l’import", (t) async {
    LivraisonJeu.sansJeu = true;
    await ouvrirM14(t, sansJeu(), 'cfg-catalogue', role: 'admin');
    // 02/12/2026 : les journées, les analyses et l'imagerie livrées remplissent les onglets Séjours et Examens ; l'état vide ne s'applique plus au catalogue entier.
    expect(find.byKey(const Key('cfg-catalogue:vide')), findsNothing);
    expect(find.byKey(const Key('importer-tarifs')), findsWidgets);
  });

  casM14("build AVEC jeu : « Tarifs et prix » ne montre PAS l’état vide (le jeu garde ses tarifs)", (t) async {
    await ouvrirM14(t, magasinM14(), 'cfg-tarifs', role: 'admin');
    expect(find.byKey(const Key('cft:vide-referentiel')), findsNothing);
  });

  // --- GARDÉS ET VIDÉS (Direction, 24/11/2026, suite) ---
  test('la grille des primes, le barème NS 131 et les objectifs de pilotage sont GARDÉS (les mêmes fiches que le jeu complet) ; le parc technique et le répertoire des ambulances sont VIDÉS', () {
    final m = sansJeu(), ref = complet();
    for (final n in ['grillePrimes', 'baremeNS131', 'objectifsPilotage']) {
      expect(cfbCollectionsLivreesVides, isNot(contains(n)), reason: n);
      expect(m.collection(n).toutes, isNotEmpty, reason: '$n est gardé');
      expect(jsonEncode(m.collection(n).toutes), jsonEncode(ref.collection(n).toutes), reason: n);
    }
    for (final n in ['materiel', 'ambulances']) {
      expect(m.collection(n).toutes, isEmpty, reason: n);
    }
    // Direction, 06/12/2026 (« la liste des examens d'imagerie s'affichait vide », puis « Analyse demandée » au laboratoire) : les catalogues d'imagerie et de laboratoire,
    // leurs variables et leurs plages sont LIVRÉS, tels que le jeu les porte (les mêmes fiches, aucune inventée).
    for (final n in ['examensImagerie', 'variablesImagerie', 'examensLabo', 'variablesLabo', 'plagesReactif']) {
      expect(cfbCollectionsLivreesVides, isNot(contains(n)), reason: n);
      expect(LivraisonJeu.collectionsLivrees(), contains(n), reason: n);
      expect(jsonEncode(m.collection(n).toutes), jsonEncode(ref.collection(n).toutes), reason: n);
    }
    for (final n in ['examensImagerie', 'variablesImagerie', 'examensLabo', 'variablesLabo']) {
      expect(m.collection(n).toutes, isNotEmpty, reason: '$n est livré');
    }
  });

  casM14("build sans jeu : ouvrir le parc technique, le répertoire des ambulances et le catalogue des analyses NE SÈME RIEN (écrans vides, aucune semence du code)", (t) async {
    LivraisonJeu.sansJeu = true;
    final m = sansJeu();
    for (final e in ['m13-maintenance', 'm13-repertoire-ambulances', 'm5-catalogue', 'm13-evenements']) {
      await ouvrirM14(t, m, e, role: 'admin');
      expect(t.takeException(), isNull, reason: e);
    }
    for (final n in ['materiel', 'ambulances', 'evenementsEtablissement']) {
      expect(m.collection(n).toutes, isEmpty, reason: '$n : aucune semence dans un build sans jeu');
    }
  });

  casM14("build AVEC jeu : le parc technique et le répertoire des ambulances gardent leur semence de démonstration à l'ouverture", (t) async {
    final m = magasinM14();
    await ouvrirM14(t, m, 'm13-maintenance', role: 'admin');
    await ouvrirM14(t, m, 'm13-repertoire-ambulances', role: 'admin');
    expect(m.collection('materiel').toutes, isNotEmpty);
    expect(m.collection('ambulances').toutes, isNotEmpty);
  });

  // Les trois écrans des jeux GARDÉS les AFFICHENT et permettent de les MODIFIER ; la commande est ABSENTE sans le droit d'éditer.
  casM14("build sans jeu : « Primes » affiche la grille gardée et propose « Modifier cette prime » (absent en lecture seule)", (t) async {
    LivraisonJeu.sansJeu = true;
    final m = sansJeu();
    await ouvrirM14(t, m, 'm10-primes', role: 'admin');
    expect(t.takeException(), isNull);
    expect(find.byTooltip('Modifier cette prime'), findsWidgets);
    await ouvrirM14(t, m, 'm10-primes', role: 'direction', donnees: donneesLectureSeule('direction', 'm10-primes'));
    expect(find.byTooltip('Modifier cette prime'), findsNothing, reason: 'commande absente sans le droit d’éditer');
  });

  casM14("build sans jeu : le barème NS 131 gardé s’affiche à l’écran des évaluations (critères du barème)", (t) async {
    LivraisonJeu.sansJeu = true;
    await ouvrirM14(t, sansJeu(), 'm10-evaluations', role: 'admin');
    expect(t.takeException(), isNull);
    expect(find.textContaining('Barème d’évaluation'), findsWidgets);
  });

  casM14("build sans jeu : « Objectifs & seuils » affiche les objectifs gardés et propose « Modifier » (absent en lecture seule)", (t) async {
    LivraisonJeu.sansJeu = true;
    final m = sansJeu();
    await ouvrirM14(t, m, 'm12-tableau-decisionnel', role: 'admin');
    await toucherM14(t, find.text('Objectifs & seuils'));
    expect(t.takeException(), isNull);
    expect(find.byTooltip('Modifier'), findsWidgets);
    await ouvrirM14(t, m, 'm12-tableau-decisionnel', role: 'direction', donnees: donneesLectureSeule('direction', 'm12-tableau-decisionnel'));
    await toucherM14(t, find.text('Objectifs & seuils'));
    expect(find.byTooltip('Modifier'), findsNothing, reason: 'commande absente sans le droit d’éditer');
  });

  test("CLIQUET (03/12/2026) : aucune collection d'historique opérationnel (sauvegardes, synchronisation, alertes, sessions, imports, exports, messages envoyés…) dans le jeu « aucun »", () {
    const historiques = {
      'sauvegardes', 'fichiersSauvegarde', 'journalSynchronisation', 'syncJournal', 'alertes', 'notifications', 'notificationsEnvoyees', 'sessions', 'tentativesConnexion', 'imports', 'exports',
      'messagesEnvoyes', 'versionsLogicielles', 'tachesExecutions', 'audit', 'journalAcces',
    };
    final noms = fichiers.keys.map((n) => n.replaceAll('.json', '')).toSet();
    for (final n in historiques) {
      if (!noms.contains(n)) continue;
      expect(jsonDecode(fichiers['$n.json']!), isEmpty, reason: '$n : historique fictif dans le jeu aucun');
    }
    final m = sansJeu();
    for (final n in ['sauvegardes', 'fichiersSauvegarde']) {
      expect(m.collection(n).toutes, isEmpty, reason: n);
    }
  });

  test('CLIQUET : un build sans jeu ne livre que de la configuration structurelle (liste fermée ; toute autre collection non vide casse ce test)', () {
    const structurelles = {
      'naturesFacture', 'unitesLabo', 'regimesTravail', 'pathologies', 'ptaAxes', 'ptaEtats', 'ptaFinancements', 'secteurs', 'postes', 'modelesMessage', 'enquetes',
      'specialites', 'situationsAib', 'baremeAib', 'parametresAib', 'referentielsEmcf', 'fichesDocumentaires', 'comptes', 'banques', 'centresCouts', 'rbac', 'rolesBase', 'modulesManifeste', 'modelesBadge',
      'identiteLegale', 'obligationsFiscales', 'typesVersement', 'modalitesVersement',
      // Le plan des chambres et des lits (Direction, 01/12/2026) : donnée de configuration, semée à l'ouverture et modifiable à « Chambres & lits ».
      'chambres', 'lits',
      // GARDÉS sur décision de la Direction du 24/11/2026 (« on les garde, on peut les modifier ») : modifiables à leur écran.
      'grillePrimes', 'baremeNS131', 'objectifsPilotage',
      // 02/12/2026 : journées d'hospitalisation, analyses et imagerie tarifées (onglets du catalogue tarifaire), tels que le jeu de la clinique les porte.
      'tarifs', 'versionsTarif', 'analyses',
      // 06/12/2026 : les catalogues des examens d'imagerie et de laboratoire, leurs variables et leurs plages (les listes « Examen » et « Analyse demandée » étaient vides).
      'examensImagerie', 'variablesImagerie', 'examensLabo', 'variablesLabo', 'plagesReactif',
    };
    final m = sansJeu();
    final nonVides = {for (final n in LivraisonJeu.collectionsLivrees()) if (m.collection(n).toutes.isNotEmpty) n};
    expect(nonVides.difference(structurelles), isEmpty, reason: 'données de clinique restantes : à vider (cfbCollectionsLivreesVides) et à exporter (tool/exporter_jeu_xlsx.dart)');
  });
}
