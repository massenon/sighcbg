// LE RÔLE RH ROUVERT (réponses de la Direction du 24/11/2026, module RH) : actif dans la matrice en force et dans les rôles de base, avec le périmètre « ressources humaines SANS droit paie » :
// M10 (personnel, planning, présences, congés, évaluations), contrats en LECTURE, tableau de bord RH ; ni la paie (M11), ni les primes, ni les frais de participation, ni la rémunération.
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
  for (final e in ['m10-personnel', 'm10-employe-profil', 'm10-planning', 'm10-presences', 'm10-conges', 'm10-evaluations']) {
    expect(mat.peutVoir('rh', e), isTrue, reason: e);
    expect(mat.peutEditer('rh', e), isTrue, reason: '$e (écriture)');
  }
  expect(mat.peutVoir('rh', 'dash-rh'), isTrue, reason: 'son accueil');
  expect(mat.peutVoir('rh', 'm10-contrats'), isTrue);
  expect(mat.peutEditer('rh', 'm10-contrats'), isFalse, reason: 'les contrats se lisent seulement');
  // SANS droit paie : ni les primes, ni les frais de participation, ni le coût de l'agent, ni la paie.
  for (final e in ['m10-primes', 'm10-participations', 'm10-cout-agent', 'm11-calcul', 'm11-bulletins']) {
    expect(mat.peutVoir('rh', e), isFalse, reason: '$e : sans droit paie');
  }
  // Ni la caisse, ni la comptabilité, ni les dossiers de soins.
  for (final e in ['m8-caisse', 'm12-plan-comptable', 'm1-patients', 'm6-stock-detail']) {
    expect(mat.peutVoir('rh', e), isFalse, reason: e);
  }
  // Les gestes du module RH : d'origine (proposés), jamais la consultation de la rémunération.
  for (final geste in [gesteRhAffecterPoste, gesteRhCloturerAffectation, gesteRhConsulterCarriere, gesteRhStatistiques]) {
    expect(g.peut('rh', geste), isTrue, reason: geste);
  }
  expect(g.peut('rh', gesteRhConsulterRemuneration), isFalse, reason: 'un seul droit de consultation de la rémunération : DAF et Direction d\'origine, pas la RH');
}

void main() {
  tearDown(() => LivraisonJeu.sansJeu = false);

  group('le jeu livré : fiche de réouverture datée et fiche de base', () {
    test('RBAC05 : actif, daté du 24/11/2026, sans droit paie ; rolesBase : plus archivé', () {
      final f = lire('$jeuDossier/rbac.json').firstWhere((x) => x['role'] == 'rh');
      expect(f['statut'], 'actif');
      expect(f['definiLe'], '2026-11-24');
      expect('${f['motif']}', contains('24/11/2026'));
      final droits = (f['droits'] as Map).cast<String, Object?>();
      expect((droits['M10'] as Map)['voir'], isTrue);
      for (final m in ['M1', 'M11', 'RAP', 'DASH']) {
        expect((droits[m] as Map)['voir'], isFalse, reason: '$m fermé explicitement : ni la paie (M11) ni ce que le rôle d’origine rouvrait');
      }
      final base = lire('$jeuDossier/rolesBase.json').firstWhere((x) => x['id'] == 'rh');
      expect(base['archive'], isFalse);
      expect((base['modules'] as Map)['M10'], [1, 1, 1]);
      expect((base['modules'] as Map)['M11'], [0, 0, 0]);
    });

    test('la matrice en force (jeu) : périmètre RH sans droit paie', () {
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
