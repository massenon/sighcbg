import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/shell/recherche_globale.dart';

/// LA BASE ÉLARGIE DE LA RECHERCHE GLOBALE (décision de l'utilisateur du 10/12/2026 : « mode de paiement » ne proposait aucun écran). Sources uniques : le manifeste adapté
/// (titres, libellés du ruban et du méga-menu), `donnees_navigation` (onglets des écrans fusionnés), les descriptions d'écrans et les définitions des paramètres ; aucune liste
/// recopiée. Les droits sont respectés : un écran interdit n'est jamais proposé.
final nav = DonneesNavigation.depuisDossier();
final magasin = Magasin(const {}, 'POSTE', const {});

List<ResultatRecherche> chercher(String q, String role) => [for (final g in rechercheGlobale(requete: q, role: role, nav: nav, magasin: magasin, fiches: true)) ...g.resultats];

void main() {
  test('« mode de paiement » propose l’écran où se règlent les modes de paiement (Paramètres système, onglet Paramètres), sans casse, sans accent, au pluriel près', () {
    for (final q in ['mode de paiement', 'Modes de paiement', 'MODE DE PAÏEMENT', 'modes paiement']) {
      final r = chercher(q, 'admin');
      expect(r.where((x) => x.ecran == ecranReglages && x.onglet == ongletReglages && x.label == 'Modes de paiement'), isNotEmpty, reason: q);
    }
  });

  test('un titre d’ONGLET est trouvé : « Avances sur salaire » (onglet de « Prêts et avances ») ouvre son onglet, sous les droits de son écran d’origine', () {
    final r = chercher('avances sur salaire', 'rh');
    expect(r.where((x) => x.ecran == 'm11-avances'), isNotEmpty);
    expect(DonneesNavigation.ecranOuvert('m11-avances'), 'm11-prets-etudes', reason: 'la coque ouvre l’écran qui reste, sur cet onglet');
    expect(chercher('avances sur salaire', 'sage_femme').where((x) => x.ecran == 'm11-avances'), isEmpty, reason: 'un onglet interdit n’est pas proposé');
  });

  test('un libellé du ruban ou du méga-menu trouve ses écrans', () {
    final rangee = nav.manifeste.rangees.firstWhere((r) => r.label == DonneesNavigation.libelleRangeeAccueilDuJour);
    final r = chercher(DonneesNavigation.libelleRangeeAccueilDuJour, 'admin');
    expect(r.map((x) => x.ecran), containsAll([for (final e in rangee.ecrans) if (ecranOuvertAuRole(nav, 'admin', e)) e].take(1)));
  });

  test('les droits sont respectés : un profil qui n’ouvre pas « Paramètres système » n’y est pas renvoyé', () {
    expect(ecranOuvertAuRole(nav, 'sage_femme', ecranReglages), isFalse);
    expect(chercher('mode de paiement', 'sage_femme').where((x) => x.ecran == ecranReglages), isEmpty);
  });
}
