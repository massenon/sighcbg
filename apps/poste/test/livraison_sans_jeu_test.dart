import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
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
    expect(fichiers['referentiels.json'], File('$jeu/referentiels.json').readAsStringSync());
  });

  test('un build sans jeu démarre à ZÉRO patient, facture et lot de stock, avec la configuration intacte', () {
    final m = sansJeu();
    for (final n in ['patients', 'factures', 'avoirs', 'consultations', 'ordonnances', 'ecritures', 'mouvements', 'lots', 'dispensations', 'admissions', 'bulletins', 'demandesAnalyses', 'rendezvous']) {
      expect(m.collection(n).toutes, isEmpty, reason: n);
    }
    final ref = complet();
    // Services, spécialités, tarifs, plan comptable, rôles et droits : les mêmes fiches que le jeu complet (rien de perdu).
    for (final n in ['secteurs', 'specialites', 'catalogueTarifs', 'tarifs', 'versionsTarif', 'comptes', 'rbac', 'rolesBase', 'modulesManifeste', 'modulesActifs', 'actes', 'analyses', 'assureurs', 'postes', 'naturesFacture', 'chambres', 'lits']) {
      expect(m.collection(n).toutes.length, ref.collection(n).toutes.length, reason: n);
      expect(jsonEncode(m.collection(n).toutes), jsonEncode(ref.collection(n).toutes), reason: n);
    }
    expect(m.collection('secteurs').actives, isNotEmpty);
    expect(m.collection('specialites').actives.length, 14);
    expect(m.collection('comptes').actives.length, greaterThan(1000));
    expect(m.collection('rolesBase').actives, isNotEmpty);
    expect(m.collection('catalogueTarifs').actives, isNotEmpty);
    // « Tarifs sans prix » : la livraison ne porte aucun prix que le jeu complet ne porte pas (même contenu, octet pour octet).
    expect(jsonEncode(m.collection('tarifs').toutes), jsonEncode(ref.collection('tarifs').toutes));
  });

  Object? sansNuls(Object? v) => v is Map ? {for (final e in v.entries) if (e.value != null) e.key: sansNuls(e.value)} : (v is List ? [for (final x in v) sansNuls(x)] : v);

  test('PARITÉ avec le vidage : le magasin sans jeu est exactement ce que laisse la suppression physique du jeu complet', () {
    final m = sansJeu();
    final vide = complet();
    cfbViderActivite(vide, 'parité livraison sans jeu');
    for (final n in LivraisonJeu.collectionsLivrees()) {
      if (n == 'audit') continue; // le vidage y écrit sa ligne de trace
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
    for (final k in ['Installation et données', 'Corbeille', 'Barème NS 131', 'Paramètres']) {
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
}
