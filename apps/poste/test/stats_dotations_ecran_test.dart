import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_poste/core/config_poste.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/main.dart';
import 'package:sigh_poste/modules/dot/stats_dotations.dart';

/// « Statistiques des dotations & action sociale » (Direction, 08/12/2026 au soir) : ruban Pilotage › « Pilotage & analyse », droits dérivés de « Fonds & donateurs » et
/// « Dons & gratuités », lecture seule, quatre indicateurs au plus, filtres avancés et export, seuils proposés dits en petit.
void main() {
  final nav = DonneesNavigation.depuisDossier();

  test('rangé au méga-menu « Pilotage & analyse » après « Statistiques RH » ; ouvert à la Direction et au comptable ; droits = union des deux écrans des dotations', () {
    final r = nav.manifeste.rangees.firstWhere((r) => r.code == 'PIL' && !r.secondaire && !r.alias);
    expect(r.ecrans, contains(DonneesNavigation.ecranStatsDotations));
    // ADAPTÉ (décision de la Direction du 08/12/2026, nuit, « rubans par parcours », `planRubans`) : statistiques RH, des assurances (lot 2), puis des dotations.
    expect(r.ecrans.indexOf(DonneesNavigation.ecranStatsDotations), r.ecrans.indexOf(DonneesNavigation.ecranStatsAssurances) + 1);
    expect(r.ecrans.indexOf(DonneesNavigation.ecranStatsAssurances), r.ecrans.indexOf(DonneesNavigation.ecranStatsRh) + 1);
    expect(nav.manifeste.ecran(DonneesNavigation.ecranStatsDotations)!.domaine, 'Pilotage');
    for (final role in nav.matrice.roles) {
      expect(nav.matrice.peutVoir(role, DonneesNavigation.ecranStatsDotations),
          nav.matrice.peutVoir(role, DonneesNavigation.ecranDotationsFonds) || nav.matrice.peutVoir(role, DonneesNavigation.ecranDonsGratuites),
          reason: role);
    }
    expect(nav.matrice.peutVoir('direction', DonneesNavigation.ecranStatsDotations), isTrue);
    expect(nav.matrice.peutVoir('comptable', DonneesNavigation.ecranStatsDotations), isTrue);
  });

  testWidgets('l’écran : quatre indicateurs, quatre agrégats exportables, coûts offerts, alertes, filtres ; aucune commande d’écriture', (t) async {
    t.view.physicalSize = const Size(1600, 2400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    await t.pumpWidget(SighPoste(
        key: UniqueKey(),
        donnees: nav,
        config: const ConfigPoste(mode: ModePoste.fileul, role: 'direction'),
        ecranInitial: DonneesNavigation.ecranStatsDotations,
        magasin: Magasin.depuisDossier(Magasin.collectionsDuJeu),
        horloge: () => DateTime(2026, 12, 8, 10)));
    for (var i = 0; i < 6; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.byType(KpiSigh), findsNWidgets(4));
    for (final l in ['Fonds reçus', 'Montant consommé', 'Solde disponible', 'Patients aidés']) {
      expect(find.text(l), findsWidgets, reason: l);
    }
    for (final k in ['statdot:fonds', 'statdot:donateurs', 'statdot:services', 'statdot:motifs', 'statdot:couts', 'statdot:alertes', 'statdot:filtres', 'statdot:seuils-a-valider']) {
      expect(find.byKey(Key(k)), findsOneWidget, reason: k);
    }
    final ecran = find.byType(EcranStatsDotations);
    for (final mot in ['Nouvelle', 'Nouveau', 'Enregistrer', 'Valider', 'Archiver']) {
      expect(find.descendant(of: ecran, matching: find.textContaining(mot)), findsNothing, reason: 'lecture seule : $mot');
    }
  });
}
