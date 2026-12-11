import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/core/config_poste.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/impression/piece.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/main.dart';
import 'package:sigh_poste/modules/pil/pil_activite_secteurs.dart';

import 'aide_polices.dart';

/// « Rapport d'activité par secteur » (décision de l'utilisateur du 11/12/2026) : ruban Pilotage › « Pilotage & analyse », après les statistiques des dotations ; droits de
/// l'écran « Direction » ; lecture seule ; le calcul est celui du domaine (`actRapportSecteurs`), l'écran l'affiche ; « non calculable » jamais zéro ; impression A4 avec
/// en-tête et signature de la Direction (jamais « DAF »).
void main() {
  setUpAll(chargerPolices);
  tearDown(ToastsSigh.viderPourTests);
  final nav = DonneesNavigation.depuisDossier();
  const id = DonneesNavigation.ecranActiviteSecteurs;

  test('rangé au méga-menu « Pilotage & analyse » juste après les statistiques des dotations ; droits = ceux de l’écran « Direction »', () {
    final r = nav.manifeste.rangees.firstWhere((r) => r.code == 'PIL' && !r.secondaire && !r.alias);
    expect(r.ecrans, contains(id));
    expect(r.ecrans.indexOf(id), r.ecrans.indexOf(DonneesNavigation.ecranStatsDotations) + 1);
    expect(nav.manifeste.ecran(id)!.domaine, 'Pilotage');
    expect(nav.manifeste.ecran(id)!.label, 'Rapport d’activité par secteur');
    for (final role in nav.matrice.roles) {
      expect(nav.matrice.peutVoir(role, id), nav.matrice.peutVoir(role, DonneesNavigation.ecranModeleActiviteSecteurs), reason: role);
    }
    expect(nav.matrice.peutVoir('direction', id), isTrue);
    expect(nav.matrice.peutVoir('caissier', id), isFalse, reason: 'le caissier ne voit pas l’écran de la Direction');
  });

  Future<Magasin> ouvrir(WidgetTester t, {Magasin? magasin}) async {
    t.view.physicalSize = const Size(1600, 4000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    final m = magasin ?? Magasin.depuisDossier(Magasin.collectionsDuJeu);
    await t.pumpWidget(SighPoste(
        key: UniqueKey(),
        donnees: nav,
        config: const ConfigPoste(mode: ModePoste.fileul, role: 'direction'),
        ecranInitial: id,
        magasin: m,
        horloge: () => DateTime(2026, 9, 15, 10)));
    for (var i = 0; i < 6; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    return m;
  }

  testWidgets('l’écran affiche les huit secteurs du réglage, le mois en cours par défaut, les actes non rattachés ; aucune commande d’écriture', (t) async {
    final m = await ouvrir(t);
    expect(find.byType(EcranActiviteSecteurs), findsOneWidget);
    // Le calcul du domaine sur la même période (le mois en cours) : l'écran l'affiche, il ne le refait pas.
    final r = actRapportSecteurs(
      secteursTexte: definitionDeParametre(actCleSecteurs)!.defaut,
      rattachementsTexte: definitionDeParametre(actCleRattachements)!.defaut,
      catalogue: m.collection('tarifs').toutes,
      factures: m.collection('factures').toutes,
      consultations: m.collection('consultations').toutes,
      du: '2026-09-01',
      au: '2026-09-30',
    );
    expect(r.secteurs, hasLength(8));
    for (final s in r.secteurs) {
      expect(find.byKey(Key('actsec:secteur:${s.secteur.code}')), findsOneWidget, reason: s.secteur.code);
      expect(find.textContaining(s.secteur.libelle), findsWidgets, reason: s.secteur.libelle);
    }
    expect(find.byKey(const Key('actsec:non-rattaches')), findsOneWidget);
    expect(find.byKey(const Key('actsec:a-valider')), findsOneWidget);
    expect(find.byKey(const Key('tb:exporter:activite-secteurs')), findsOneWidget);
    expect(find.byKey(const Key('tb:imprimer:activite-secteurs')), findsOneWidget);
    final ecran = find.byType(EcranActiviteSecteurs);
    for (final mot in ['Nouvelle', 'Nouveau', 'Enregistrer', 'Valider', 'Archiver']) {
      expect(find.descendant(of: ecran, matching: find.textContaining(mot)), findsNothing, reason: 'lecture seule : $mot');
    }
  });

  testWidgets('un secteur sans rattachement s’écrit « non calculable », jamais 0 ; un acte non rattaché est signalé', (t) async {
    final m = Magasin.depuisDossier(Magasin.collectionsDuJeu);
    // Le réglage daté réduit le rattachement à la consultation généraliste (version datée, jamais écrasée).
    m.collection('parametres').inserer({
      'id': '$actCleRattachements@2026-01-01@1',
      'cle': actCleRattachements,
      'valeur': 'MG01=medecine',
      'version': 1,
      'dateEffet': '2026-01-01',
      'famille': 'listes_rap',
      'type': 'texte',
      'statut': 'actif',
    });
    await ouvrir(t, magasin: m);
    expect(find.textContaining('Chirurgie — total : non calculable (aucun acte rattaché)'), findsOneWidget);
    expect(find.textContaining('Imagerie médicale — total : 0'), findsNothing, reason: 'jamais zéro pour un comptage impossible');
    expect(find.descendant(of: find.byKey(const Key('actsec:non-rattaches')), matching: find.text('MG02')), findsOneWidget);
  });

  testWidgets('l’impression : A4, titre, filtres en force, signature « La Direction » (jamais « DAF »)', (t) async {
    await ouvrir(t);
    await t.tap(find.byKey(const Key('tb:imprimer:activite-secteurs')));
    for (var i = 0; i < 6; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Rapport d’activité par secteur'), findsWidgets);
    // La signature de la Direction : son intitulé est lu à l'organigramme (jamais « DAF »), le nom du titulaire au personnel, sous la ligne.
    expect(find.textContaining('Signature'), findsWidgets, reason: 'la ligne de signature de la Direction');
    expect(find.textContaining('DAF'), findsNothing);
    expect(find.textContaining('Période'), findsWidgets, reason: 'les filtres en force sont écrits en tête');
    expect(const Signature('La Direction', qualite: PaiQualite.direction).role, isNot(contains('DAF')));
  });
}
