// PASSE DE DROITS DU MODULE RH (lot 6, 24/11/2026). Décisions de la Direction du 24/11/2026 (« droits RH, réattribution » : la RH propose, valide et consulte la rémunération ;
// précision du même jour : « il faut donner TOUS LES DROITS à RH dans son rôle »). Pour CHAQUE rôle mesuré, sur la matrice EN FORCE du jeu livré (fiches de rôle comprises) :
//  * chaque écran RH est ouvert ou fermé comme prévu, en lecture ou en écriture ;
//  * chaque geste du module RH est accordé ou refusé comme le dit son origine (ou la fiche du rôle) ;
//  * un écran AJOUTÉ par le poste (`ecransAjoutes`) a bien un droit DÉRIVÉ de son modèle dans la matrice (sauf les écrans réservés ou ouverts par un geste).
// Les rôles nommés ici sont des DONNÉES de test (les identifiants de la matrice engendrée), jamais une décision du code.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/donnees/magasin.dart';

const _jeu = 'assets/donnees/jeu';

List<Map<String, Object?>> _lire(String chemin) => [for (final f in (jsonDecode(File(chemin).readAsStringSync()) as List)) (f as Map).cast<String, Object?>()];

/// Les écrans du domaine RH, ajoutés par le poste ou venus de la maquette.
const _ecransRh = [
  'm10-personnel', 'm10-employe-profil', 'm10-contrats', 'm10-planning', 'm10-presences', 'm10-conges', 'm10-missions', 'm10-evaluations', 'm10-sanctions', 'm10-primes',
  'm10-participations', 'm10-fiches-poste', 'm10-affectations', 'm10-remunerations-a-valider', 'm10-grille-salariale', 'm11-calcul', 'm11-bulletins', 'm11-avances', 'm11-heures-sup',
  'm11-cotisations', 'm11-validation',
];

/// Les gestes du module RH (lot 1, lot 4).
const _gestesRh = [
  gesteRhAffecterPoste, gesteRhCloturerAffectation, gesteRhProposerRemuneration, gesteRhValiderRemuneration, gesteRhConsulterRemuneration, gesteRhConsulterCarriere,
  gesteRhStatistiques, gesteRhReglerGrille,
];

/// Les deux ÉTAPES du circuit RH : données aussi au RH le 24/11/2026 (demande de la Direction ; la séparation des tâches avec le surveillant et la DAF se règle par la fiche de rôle).
const _etapesCircuit = [gesteRhEtapeSurveillant, gesteRhEtapeDaf];

void main() {
  final fiches = _lire('$_jeu/rbac.json');
  final dn = DonneesNavigation.depuisDossier().aChaud(Magasin({'rbac': fiches, 'modulesActifs': _lire('$_jeu/modulesActifs.json')}));
  final mat = dn.matrice;
  final g = DroitsGestes(fiches: fiches, estArchive: mat.estArchive, ecranActif: mat.ecranActif);

  void ecrans(String role, Iterable<String> ids, {required bool voir, bool? editer}) {
    for (final e in ids) {
      expect(mat.peutVoir(role, e), voir, reason: '$role · $e (voir)');
      if (editer != null) expect(mat.peutEditer(role, e), editer, reason: '$role · $e (écrire)');
    }
  }

  void gestes(String role, Iterable<String> accordes) {
    for (final geste in _gestesRh) {
      expect(g.peut(role, geste), accordes.contains(geste), reason: '$role · $geste');
    }
  }

  group('par rôle : écrans RH et gestes du module RH', () {
    test('RH : TOUT le domaine RH en écriture (M10, M11, coût de l’agent, statistiques), tous les gestes ; rien hors RH', () {
      expect(mat.estArchive('rh'), isFalse);
      ecrans('rh', [..._ecransRh, 'm10-cout-agent', 'dash-rh'], voir: true, editer: true);
      ecrans('rh', ['pil-stats-rh'], voir: true);
      gestes('rh', _gestesRh);
      // les ÉTAPES du circuit (surveillant, DAF) : ajoutées au RH par la Direction le 24/11/2026
      for (final etape in _etapesCircuit) {
        expect(g.peut('rh', etape), isTrue, reason: 'rh · $etape');
      }
      // le surveillant et la DAF les gardent ; la Direction ne les a pas d'origine
      expect(g.peut('surveillant', gesteRhEtapeSurveillant), isTrue);
      expect(g.peut('da', gesteRhEtapeDaf), isTrue);
      expect(g.peut('direction', gesteRhEtapeSurveillant), isFalse);
      // le droit paie (voir et écrire `m11-calcul`), relu par la mère à chaque dépôt
      expect(mat.peutVoir('rh', ecranDroitPaieImport) && mat.peutEditer('rh', ecranDroitPaieImport), isTrue);
      // hors du domaine RH : caisse, comptabilité générale, soins, pharmacie, laboratoire, tableaux de bord des autres métiers
      ecrans('rh', ['m8-caisse', 'm8-facturation', 'm12-plan-comptable', 'm12-journal', 'm1-patients', 'm6-dispensation', 'm5-resultats', 'dash-direction', 'dash-medecin'], voir: false);
    });

    test('DAF : les écrans RH et TOUS les gestes, grille comprise', () {
      ecrans('da', [..._ecransRh, 'pil-stats-rh'], voir: true);
      ecrans('da', ['m10-affectations', 'm10-remunerations-a-valider', 'm10-grille-salariale', 'm10-personnel'], voir: true, editer: true);
      gestes('da', _gestesRh);
    });

    test('Direction : les écrans RH lus, TOUS les gestes, grille comprise', () {
      ecrans('direction', ['m10-personnel', 'm10-affectations', 'm10-remunerations-a-valider', 'm10-grille-salariale', 'pil-stats-rh'], voir: true);
      gestes('direction', _gestesRh);
    });

    test('administrateur : les statistiques RH, la carrière d’un agent (11/12/2026) et le réglage de la grille (13/12/2026) selon l’origine, pas la rémunération', () {
      ecrans('admin', ['pil-stats-rh', 'm10-personnel', 'm10-affectations'], voir: true);
      gestes('admin', [gesteRhStatistiques, gesteRhConsulterCarriere, gesteRhReglerGrille]);
    });

    test('comptable : la paie, aucun écran RH du M10, aucun geste RH, pas les statistiques RH', () {
      ecrans('comptable', ['m11-calcul', 'm11-bulletins'], voir: true);
      ecrans('comptable', ['m10-personnel', 'm10-affectations', 'm10-remunerations-a-valider', 'm10-grille-salariale', 'pil-stats-rh'], voir: false);
      gestes('comptable', const []);
    });

    test('infirmier : aucun écran RH, aucun geste RH', () {
      // (son planning et ses demandes lui restent ouverts par la matrice : ils ne sont pas mesurés ici)
      ecrans('infirmier', ['m10-personnel', 'm10-contrats', 'm10-primes', 'm10-affectations', 'm10-remunerations-a-valider', 'm10-grille-salariale', 'm11-calcul', 'm11-bulletins',
        'pil-stats-rh', 'm10-cout-agent'], voir: false);
      gestes('infirmier', const []);
    });
  });

  test('import de la grille salariale (validations de la Direction du 25/11/2026) : la RH et la DAF l’importent, elle seule ; pas la Direction sans le geste ; la validation reste à la Direction', () {
    ProfilImport profil(String role, {DroitsGestes? gestes}) => ProfilImport(role: role, droitEcran: (e) => mat.droit(role, e), gesteDroit: (x) => (gestes ?? g).peut(role, x));
    final grille = jeuImportParEcran(DonneesNavigation.ecranImportGrilleSalariale)!;
    expect(profil('rh').peutImporterEcran(grille.ecran), isTrue, reason: 'la RH importe la grille');
    expect(profil('rh').peutImporterEcran(jeuPersonnel.ecran), isFalse, reason: 'la RH n’importe pas le personnel');
    expect([for (final j in jeuxImport) if (j.id != grille.id && profil('rh').peutImporterEcran(j.ecran)) j.id], isEmpty, reason: 'ni les autres jeux');
    expect(profil('direction').peutImporterEcran(grille.ecran), isFalse, reason: 'la Direction n’importe pas sans le geste');
    // Décision du 25/11/2026 (suite) : la DAF garde le droit d'importer la grille (origine du geste : RH, DAF, administrateur), elle seule.
    expect(profil('da').peutImporterEcran(grille.ecran), isTrue, reason: 'la DAF importe la grille');
    expect(g.peut('da', gesteRhImporterGrille), isTrue);
    // Même si l'écran lui était ouvert, le moteur exige le geste (le bouton absent ne protège rien).
    expect(ProfilImport(role: 'direction', droitEcran: (_) => const Droit(voir: true, editer: true, annuler: false), gesteDroit: (x) => g.peut('direction', x)).peutImporterEcran(grille.ecran), isFalse);
    expect(g.peut('direction', gesteRhValiderRemuneration), isTrue, reason: 'la validation reste à la Direction (geste inchangé)');
  });

  test('chaque écran AJOUTÉ par le poste a un droit DÉRIVÉ de son modèle, pour chaque rôle', () {
    final reserves = {...DonneesNavigation.ecransReservesAGeste, ...DonneesNavigation.ecransReservesAppairage};
    final parGeste = {...reserves.keys, ...DonneesNavigation.ecransOuvertsParGeste.keys};
    var mesures = 0;
    for (final e in DonneesNavigation.ecransAjoutes.entries) {
      if (dn.manifeste.ecran(e.key) == null) continue;
      for (final role in mat.roles) {
        final ajoute = mat.droit(role, e.key), modele = mat.droit(role, e.value);
        if (parGeste.contains(e.key)) {
          // l'écran réservé suit SON geste, jamais le modèle seul
          final geste = reserves[e.key];
          if (geste != null && !mat.estArchive(role)) expect(ajoute.voir, g.peut(role, geste), reason: '$role · ${e.key} (réservé à $geste)');
          continue;
        }
        expect((ajoute.voir, ajoute.editer, ajoute.annuler), (modele.voir, modele.editer, modele.annuler), reason: '$role · ${e.key} ← ${e.value}');
        mesures++;
      }
    }
    expect(mesures, greaterThan(0));
  });

  test('la fiche de base du rôle RH liste les écrans que la matrice lui ouvre réellement', () {
    final base = _lire('$_jeu/rolesBase.json').firstWhere((x) => x['id'] == 'rh');
    final listes = (base['ecrans'] as Map).keys.toSet();
    for (final e in ['m10-affectations', 'm10-remunerations-a-valider', 'm10-grille-salariale', 'pil-stats-rh', 'm11-calcul', 'm10-cout-agent', 'm10-primes']) {
      expect(listes, contains(e));
    }
    expect(listes.length, greaterThan(40), reason: 'plus seulement cinq écrans');
    expect((base['modules'] as Map)['M11'], [1, 1, 1]);
  });
}
