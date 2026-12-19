// Droit « Consulter la carrière d'un agent » donné d'origine à l'administrateur (demande de l'utilisateur du 11/12/2026),
// et repris par la migration RD-1112-ADMIN-CARRIERE sur les postes déjà installés.
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

void main() {
  final m = migrationsDroits.firstWhere((x) => x.id == 'RD-1112-ADMIN-CARRIERE');

  test('le geste est accordé d’origine à l’administrateur, sans retirer RH, DAF ni Direction', () {
    final g = gesteReserve(gesteRhConsulterCarriere)!;
    expect(g.rolesDefaut, containsAll(['rh', 'da', 'direction', 'admin']));
  });

  test('identifiants de migration uniques ; celle-ci vise le rôle admin et la seule clé du geste', () {
    expect(migrationsDroits.map((x) => x.id).toSet(), hasLength(migrationsDroits.length));
    expect(m.role, 'admin');
    expect(m.cles, ['geste.rh_consulter_carriere']);
  });

  test('poste installé avec une fiche admin qui ne porte pas le geste : à poser (valeur vraie)', () {
    final fiche = <String, Object?>{'role': 'admin', 'statut': 'actif', 'droitsGestes': <String, Object?>{}};
    final p = planMigrationDroits(m, fiche, <String, Object?>{'role': 'admin'}, const []);
    expect(p.issue, 'a_poser');
    expect(p.changements, {'geste.rh_consulter_carriere': true});
  });

  test('déjà tracée : ne se rejoue pas ; fiche réglée par l’administrateur : pas touchée', () {
    final fiche = <String, Object?>{'role': 'admin', 'statut': 'actif'};
    expect(planMigrationDroits(m, fiche, null, [{migChampMigration: 'RD-1112-ADMIN-CARRIERE'}]).issue, 'deja');
    expect(planMigrationDroits(m, fiche, null, [{'role': 'admin', 'genre': 'reglage'}]).issue, 'reglee_par_admin');
    final refusee = <String, Object?>{'role': 'admin', 'statut': 'actif', 'droitsGestes': <String, Object?>{'rh_consulter_carriere': false}};
    expect(planMigrationDroits(m, refusee, null, const []).issue, 'reglee_par_admin');
  });
}
