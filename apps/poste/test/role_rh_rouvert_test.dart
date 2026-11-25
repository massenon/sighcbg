// LE RÔLE RH ROUVERT (réponses de la Direction du 24/11/2026, module RH ; précision du même jour : « tous les droits à RH dans son rôle ») : actif dans la matrice en force et dans les
// rôles de base, avec TOUT le domaine RH : M10 et M11 en écriture, coût de l'agent, statistiques RH, tous les gestes du module RH ; ni la caisse, ni la comptabilité, ni les soins.
// La réouverture est de la CONFIGURATION (fiche `rbac` datée, `rolesBase`, collections essentielles) : elle tient aussi dans un build SANS jeu (`SIGH_JEU=aucun`).
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/modules/cfg/cfb_livraison.dart';

import '../tool/preparer_jeu_livraison.dart' show fichiersLivraisonSansJeu;
import 'aide_nettoyage.dart';

final donnees = DonneesNavigation.depuisDossier();
const jeuDossier = 'assets/donnees/jeu';

List<Map<String, Object?>> lire(String chemin) =>
    [for (final f in (jsonDecode(File(chemin).readAsStringSync()) as List)) (f as Map).cast<String, Object?>()];

void verifierPerimetre(DonneesNavigation dn, DroitsGestes g) {
  final mat = dn.matrice;
  expect(mat.estArchive('rh'), isFalse, reason: 'rôle ACTIF');
  expect(mat.roles, contains('rh'));
  // TOUT le domaine RH (précision de la Direction du 24/11/2026) : M10 et M11 en écriture, contrats compris, primes, participations, coût de l'agent.
  for (final e in ['m10-personnel', 'm10-employe-profil', 'm10-planning', 'm10-presences', 'm10-conges', 'm10-evaluations', 'm10-contrats', 'm10-primes', 'm10-participations',
    'm10-cout-agent', 'm10-affectations', 'm10-remunerations-a-valider', 'm10-grille-salariale', 'm11-calcul', 'm11-bulletins']) {
    expect(mat.peutVoir('rh', e), isTrue, reason: e);
    expect(mat.peutEditer('rh', e), isTrue, reason: '$e (écriture)');
  }
  expect(mat.peutVoir('rh', 'dash-rh'), isTrue, reason: 'son accueil');
  expect(mat.peutVoir('rh', 'pil-stats-rh'), isTrue);
  // Ni la caisse, ni la comptabilité, ni les dossiers de soins, ni la pharmacie.
  for (final e in ['m8-caisse', 'm12-plan-comptable', 'm1-patients', 'm6-stock-detail']) {
    expect(mat.peutVoir('rh', e), isFalse, reason: e);
  }
  // Tous les gestes du module RH, la consultation de la rémunération comprise (la RH propose, valide et consulte).
  for (final geste in [gesteRhAffecterPoste, gesteRhCloturerAffectation, gesteRhProposerRemuneration, gesteRhValiderRemuneration, gesteRhConsulterRemuneration,
    gesteRhConsulterCarriere, gesteRhStatistiques, gesteRhReglerGrille, gesteRhImporterGrille, gesteRhEtapeSurveillant, gesteRhEtapeDaf]) {
    expect(g.peut('rh', geste), isTrue, reason: geste);
  }
}

void main() {
  tearDown(() => LivraisonJeu.sansJeu = false);

  group('le jeu livré : fiche de réouverture datée et fiche de base', () {
    test('RBAC05 : actif, daté du 24/11/2026, tout le domaine RH ; rolesBase : plus archivé', () {
      final f = lire('$jeuDossier/rbac.json').firstWhere((x) => x['role'] == 'rh');
      expect(f['statut'], 'actif');
      expect(f['definiLe'], '2026-11-24');
      expect('${f['motif']}', contains('24/11/2026'));
      final droits = (f['droits'] as Map).cast<String, Object?>();
      expect((droits['M10'] as Map)['voir'], isTrue);
      expect((droits['M11'] as Map)['voir'], isTrue, reason: 'la paie : tout le domaine RH');
      expect((droits['M1'] as Map)['voir'], isFalse, reason: 'les dossiers de soins restent fermés');
      final base = lire('$jeuDossier/rolesBase.json').firstWhere((x) => x['id'] == 'rh');
      expect(base['archive'], isFalse);
      expect((base['modules'] as Map)['M10'], [1, 1, 1]);
      expect((base['modules'] as Map)['M11'], [1, 1, 1]);
    });

    test('la matrice en force (jeu) : tout le domaine RH', () {
      final fiches = lire('$jeuDossier/rbac.json');
      final dn = donnees.aChaud(Magasin({'rbac': fiches}));
      verifierPerimetre(dn, DroitsGestes(fiches: fiches, estArchive: dn.matrice.estArchive, ecranActif: dn.matrice.ecranActif));
    });

    test('la copie du mobile (rbac.livre.json) est celle du jeu', () {
      expect(File('../mobile/assets/droits/rbac.livre.json').readAsStringSync().replaceAll('\r\n', '\n'), File('$jeuDossier/rbac.json').readAsStringSync().replaceAll('\r\n', '\n'));
    });
  });

  group('le BUILD SANS JEU (SIGH_JEU=aucun) : la réouverture est de la configuration conservée', () {
    late Directory sortie;
    setUpAll(() {
      final fichiers = fichiersLivraisonSansJeu(jeuDossier);
      sortie = Directory.systemTemp.createTempSync('sigh-rh-');
      fichiers.forEach((nom, contenu) => File('${sortie.path}/$nom').writeAsStringSync(contenu));
    });
    tearDownAll(() => supprimerTemp(sortie));

    test('rolesBase et rbac sont livrés ; le rôle RH y est actif avec le même périmètre', () {
      expect(LivraisonJeu.collectionsLivrees(), containsAll(['rolesBase', 'rbac']));
      LivraisonJeu.sansJeu = true;
      final m = Magasin.depuisDossier(LivraisonJeu.collectionsLivrees(), sortie.path);
      final base = m.collection('rolesBase').toutes.firstWhere((x) => x['id'] == 'rh');
      expect(base['archive'], isFalse);
      final fiche = m.collection('rbac').actives.firstWhere((x) => x['role'] == 'rh');
      expect(fiche['statut'], 'actif');
      expect(fiche['definiLe'], '2026-11-24');
      final dn = donnees.aChaud(m);
      verifierPerimetre(dn, DroitsGestes(fiches: m.collection('rbac').actives, estArchive: dn.matrice.estArchive, ecranActif: dn.matrice.ecranActif));
    });
  });
}
