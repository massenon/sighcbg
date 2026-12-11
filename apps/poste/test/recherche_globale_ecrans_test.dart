import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/shell/recherche_globale.dart';

import 'm14_aide.dart';

/// LA RECHERCHE GLOBALE RETROUVE « fournisseur » ET « prescripteur » (Direction, 24/11/2026). Cause : un écran se trouvait par son libellé OU par le nom de son module, et la liste était coupée aux
/// six premiers dans l'ordre du manifeste ; « fournisseur » ramenait les six premiers écrans du module « Achats & Fournisseurs » (qui n'ont que le module pour lui correspondre) et jamais
/// l'écran « Fournisseurs » lui-même. Désormais : le libellé ou le titre d'abord, le module ensuite, douze résultats, pluriel et singulier indifférents, accents et casse ignorés.
void main() {
  final m = magasinM14();

  List<String> ecrans(String role, String q) {
    final g = rechercheGlobale(requete: q, role: role, nav: donneesNav.aChaud(m), magasin: m);
    return [for (final x in g.where((x) => x.groupe == 'Écrans')) for (final r in x.resultats) r.label];
  }

  test('« fournisseur » retrouve l\'écran « Fournisseurs » en administrateur et en rôle de stock, avant les écrans qui n\'ont que le module en commun', () {
    for (final role in ['admin', 'stock', 'direction']) {
      for (final q in ['fournisseur', 'fournisseurs', 'FOURNISSEUR', 'Fournisseurs ']) {
        final r = ecrans(role, q);
        expect(r, contains('Fournisseurs'), reason: '$role / « $q » : $r');
        expect(r, contains('Factures fournisseurs'), reason: '$role / « $q »');
        expect(r.indexOf('Fournisseurs'), lessThan(r.indexOf('Bons de commande')), reason: '$role : le libellé passe avant le module');
      }
    }
  });

  test('« prescripteur » retrouve « Prescripteurs & exécutants de soins » (singulier, pluriel, sans accents) en administrateur', () {
    for (final q in ['prescripteur', 'prescripteurs', 'Prescripteurs', 'executants']) {
      expect(ecrans('admin', q), contains('Prescripteurs & exécutants de soins'), reason: q);
    }
  });

  test('un rôle qui ne voit pas l\'écran ne le trouve pas : le rôle de stock n\'a pas « Prescripteurs »', () {
    expect(ecrans('stock', 'prescripteur'), isNot(contains('Prescripteurs & exécutants de soins')));
  });

  test('tous les écrans du manifeste visibles au rôle sont indexables par leur libellé', () {
    final nav = donneesNav.aChaud(m);
    var manques = <String>[];
    for (final e in nav.manifeste.tousLesEcrans) {
      // Les écrans retirés de la navigation (doublons, Direction, 08/12/2026) ne sont plus proposés par la recherche, par décision.
      if (e.standalone || !ecranOuvertAuRole(nav, 'admin', e.id) || DonneesNavigation.ecransHorsNavigation.contains(e.id)) continue;
      final trouves = rechercheGlobale(requete: e.label, role: 'admin', nav: nav, magasin: m)
          .where((g) => g.groupe == 'Écrans')
          .expand((g) => g.resultats)
          .map((r) => r.ecran)
          .toSet();
      // Un libellé trop court (moins de deux caractères) ne se cherche pas ; un libellé que plus de douze écrans partagent peut être coupé : il reste trouvé par une requête plus précise.
      if (e.label.trim().length >= 2 && trouves.length < 12 && !trouves.contains(e.id)) manques.add('${e.id} (${e.label})');
    }
    expect(manques, isEmpty, reason: manques.join(', '));
  });

  test('la correspondance : pluriel, accents, plusieurs mots', () {
    expect(correspondRecherche('Fournisseurs', 'fournisseur'), isTrue);
    expect(correspondRecherche('Fournisseur', 'fournisseurs'), isTrue);
    expect(correspondRecherche('Prescripteurs & exécutants de soins', 'executant soins'), isTrue);
    expect(correspondRecherche('Bons de commande', 'fournisseur'), isFalse);
  });

  test('les fournisseurs et les prescripteurs se retrouvent aussi par leur nom, sous le droit de leur écran', () {
    final nom = '${m.collection('fournisseurs').actives.first['nom']}';
    final g = rechercheGlobale(requete: nom.substring(0, 5), role: 'admin', nav: donneesNav.aChaud(m), magasin: m);
    expect(g.any((x) => x.groupe == 'Fournisseurs'), isTrue);
  });
}
