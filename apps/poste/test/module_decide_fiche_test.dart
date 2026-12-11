import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/shell/recherche_globale.dart' show ecranOuvertAuRole;

/// UN MODULE OUVERT PAR LA FICHE DE RÔLE (10/12/2026) : une décision sur le MODULE entier (`droits.<module>.voir`, « Rôles & permissions » ou graine de l'installation)
/// ouvre ses écrans ET sa page d'accueil (hub), au ruban comme au fil d'Ariane et à la recherche ; une surcharge d'un écran seul ouvre l'écran, pas la page du module.
/// Mécanisme générique : aucune installation nommée, le rôle et le module de l'essai ne sont que des exemples.
final donnees = DonneesNavigation.depuisDossier();

Magasin poste() => Magasin.depuisDossier(['rbac', 'modulesActifs', 'specialites']);

const role = 'stock';
const hub = 'hub-m9';

List<String> ecransDuModule(String code) => [
      for (final e in donnees.manifeste.tousLesEcrans)
        if (!e.hub && e.module == code) e.id
    ];

void decider(Magasin m, Map<String, Object?> patch) {
  final f = m.collection('rbac').toutes.firstWhere((x) => x['role'] == role);
  m.collection('rbac').mettreAJour(f['id'], patch);
}

void main() {
  test('sans décision : la fiche de référence ne donne pas le module, ni ses écrans ni sa page d’accueil', () {
    final nav = donnees.aChaud(poste());
    expect([for (final e in ecransDuModule('M9')) if (nav.matrice.peutVoir(role, e)) e], isEmpty);
    expect(ecranOuvertAuRole(nav, role, hub), isFalse);
  });

  test('une décision sur le MODULE ouvre tous ses écrans en lecture et en écriture, sans annulation, et sa page d’accueil', () {
    final m = poste();
    final f = m.collection('rbac').toutes.firstWhere((x) => x['role'] == role);
    decider(m, {
      'droits': {
        ...((f['droits'] as Map?)?.cast<String, Object?>() ?? const {}),
        'M9': {'voir': true, 'editer': true, 'annuler': false},
      }
    });
    final nav = donnees.aChaud(m);
    final ecrans = ecransDuModule('M9');
    expect(ecrans, isNotEmpty);
    for (final e in ecrans) {
      expect(nav.matrice.peutVoir(role, e), isTrue, reason: e);
      expect(nav.matrice.peutEditer(role, e), isTrue, reason: e);
      expect(nav.matrice.peutAnnuler(role, e), isFalse, reason: e);
    }
    expect(nav.moduleVisible(role, 'M9'), isTrue);
    expect(ecranOuvertAuRole(nav, role, hub), isTrue);
    expect(DonneesNavigation.modulesDecides(m.collection('rbac').toutes, nav.referenceRbac!), {
      role: {'M9': true}
    });
  });

  test('une surcharge d’un ÉCRAN seul ouvre l’écran, pas la page d’accueil du module', () {
    final m = poste();
    decider(m, {
      'droitsEcrans': {'m9-assures': {'voir': true, 'editer': true, 'annuler': false}}
    });
    final nav = donnees.aChaud(m);
    expect(nav.matrice.peutVoir(role, 'm9-assures'), isTrue);
    expect(nav.moduleVisible(role, 'M9'), isFalse);
    expect(ecranOuvertAuRole(nav, role, hub), isFalse);
  });

  test('une fiche inchangée ne décide rien : la matrice engendrée reste en force', () {
    final m = poste();
    expect(DonneesNavigation.modulesDecides(m.collection('rbac').toutes, donnees.referenceRbac!), isEmpty);
  });
}
