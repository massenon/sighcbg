import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/shell/recherche_globale.dart' show ecranOuvertAuRole;

/// LE GESTIONNAIRE DE STOCK ET LE MODULE ASSURANCES DANS CETTE INSTALLATION (10/12/2026) : une autre installation ouvre le module Assurances (M9) à son rôle `stock` par sa
/// graine (fiche de rôle). Ici, rien ne change : la fiche de rôle livrée ne décide rien sur M9 et le Gestionnaire de stock n'en voit ni les écrans ni la page d'accueil.
final donnees = DonneesNavigation.depuisDossier();

void main() {
  test('jeu livré : la fiche du Gestionnaire de stock ne porte aucun droit sur M9, et il ne voit rien du module', () {
    final m = Magasin.depuisDossier(['rbac', 'modulesActifs', 'specialites'], 'assets/donnees/jeu');
    final fiche = m.collection('rbac').toutes.firstWhere((f) => f['role'] == 'stock');
    expect((fiche['droits'] as Map?)?.containsKey('M9') ?? false, isFalse);
    final nav = donnees.aChaud(m);
    final m9 = [
      for (final e in nav.manifeste.tousLesEcrans)
        if (e.module == 'M9' && nav.matrice.peutVoir('stock', e.id)) e.id
    ];
    expect(m9, isEmpty);
    expect(ecranOuvertAuRole(nav, 'stock', 'hub-m9'), isFalse);
  });
}
