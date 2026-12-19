import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_poste/core/config_poste.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/main.dart';

import 'aide_kpis.dart';
import 'aide_polices.dart';

/// TABLEAUX DE BORD DES RESPONSABLES RADIOLOGIE ET ASSURANCE (demande de la Direction du 25/11/2026) : montés sous la VRAIE matrice des droits, sous le rôle
/// concerné (indicateurs du kit, alertes, liste du jour, accès rapides limités aux écrans ouverts), sous un autre rôle (écran absent : la coque sert l'accueil de
/// ce rôle) et sur un jeu VIDE (états vides francs, délai « non disponible », aucun chiffre inventé). Aucun bandeau explicatif.
final donnees = DonneesNavigation.depuisDossier();

const _collections = [
  'rbac', 'modulesActifs', 'audit', 'rolesBase', 'specialites', 'postes', 'patients', 'factures', 'assureurs', 'couverturesAssurance', 'relances', 'facturesMere',
  'demandesImagerie', 'resultatsImagerie', 'examensImagerie'
];

Magasin jeuReference() => Magasin.depuisDossier(_collections);

/// Le même poste, registres métier VIDÉS (la configuration et les droits restent).
Magasin jeuVide() {
  final m = jeuReference();
  for (final n in ['patients', 'factures', 'assureurs', 'couverturesAssurance', 'relances', 'facturesMere', 'demandesImagerie', 'resultatsImagerie', 'examensImagerie']) {
    m.collection(n).remplacerContenu(const []);
  }
  return m;
}

Future<void> monter(WidgetTester t, Magasin m, {required String role, String? ecran}) async {
  t.view.physicalSize = const Size(1600, 1200);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  await t.pumpWidget(SighPoste(
      donnees: donnees,
      config: ConfigPoste(mode: ModePoste.fileul, role: role, nomPoste: 'Poste'),
      magasin: m,
      ecranInitial: ecran,
      horloge: () => DateTime(2026, 11, 10, 10)));
  for (var i = 0; i < 4; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

/// Carte ou ligne de synthèse (quatre cartes au plus par écran, Direction, 07/12/2026).
String kpi(WidgetTester t, String libelle) => valeurIndicateur(t, libelle);

Set<String> raccourcis(WidgetTester t) => {for (final w in t.widgetList<RaccourcisSigh>(find.byType(RaccourcisSigh))) for (final i in w.items) i.id};

void main() {
  setUpAll(chargerPolices);
  tearDown(ToastsSigh.viderPourTests);

  group('Responsable Radiologie', () {
    testWidgets('sous son rôle : premier regard, huit indicateurs du kit, alertes, demandes du jour, modalités ; accès rapides = écrans ouverts au rôle', (t) async {
      final m = jeuReference();
      await monter(t, m, role: 'responsable_radiologie');
      expect(find.text('Tableau de bord — Responsable Radiologie'), findsWidgets);
      expect(find.byKey(const Key('tbb:premier-regard')), findsOneWidget);
      final kpis = libellesIndicateurs(t);
      expect(kpis, containsAll(['En attente de la caisse', 'Payés, à exécuter', 'Demandes du jour', 'Urgentes en cours', 'Comptes rendus à rédiger', 'Comptes rendus à rendre', 'Rendus ce mois-ci', 'Délai moyen de rendu']));
      expect(find.byType(KpiGrilleSigh), findsOneWidget, reason: 'la grille du kit aligne les cartes');
      expect(find.byType(KpiSigh), findsNWidgets(4), reason: 'quatre cartes au plus par écran (Direction, 07/12/2026) : la suite en ligne de synthèse');
      expect(find.byKey(const Key('tbb-radio:alertes')), findsOneWidget);
      expect(find.byKey(const Key('tbb-radio:jour')), findsOneWidget);
      expect(find.byKey(const Key('tbb-radio:modalites')), findsOneWidget);
      final mat = donnees.aChaud(m).matrice;
      expect(raccourcis(t), isNotEmpty);
      for (final id in raccourcis(t)) {
        expect(mat.peutVoir('responsable_radiologie', id), isTrue, reason: 'raccourci $id : un écran fermé au rôle est absent');
      }
      expect(find.text('Ce que votre profil ne voit pas'), findsNothing, reason: 'aucun bandeau explicatif');
      expect(find.textContaining('DAF'), findsNothing);
      // Le jeu de référence porte des demandes payées : le premier regard les compte, l'alerte « sans compte rendu » nomme son seuil à valider.
      expect(kpi(t, 'Payés, à exécuter'), isNot('0'));
      expect(find.textContaining('seuil à valider'), findsWidgets);
      await t.pump(const Duration(seconds: 10));
    });

    testWidgets('jeu vide : états vides francs, délai « non disponible », aucune alerte inventée', (t) async {
      await monter(t, jeuVide(), role: 'responsable_radiologie');
      expect(kpi(t, 'Délai moyen de rendu'), 'non disponible');
      expect(kpi(t, 'Payés, à exécuter'), '0');
      expect(find.text('Aucune demande d’imagerie aujourd’hui.'), findsOneWidget);
      expect(find.text('Aucune demande d’imagerie ce mois-ci.'), findsOneWidget);
      expect(find.textContaining('Aucune alerte'), findsOneWidget);
      await t.pump(const Duration(seconds: 10));
    });

    testWidgets('sous un autre rôle (médecin) : l’écran est absent, la coque sert l’accueil du médecin', (t) async {
      final m = jeuReference();
      expect(donnees.aChaud(m).matrice.peutVoir('medecin', 'dash-responsable-radiologie'), isFalse);
      await monter(t, m, role: 'medecin', ecran: 'dash-responsable-radiologie');
      expect(find.text('Tableau de bord — Responsable Radiologie'), findsNothing);
      expect(find.byKey(const Key('tbb-radio:alertes')), findsNothing);
      await t.pump(const Duration(seconds: 10));
    });
  });

  group('Responsable Assurance', () {
    testWidgets('sous son rôle : huit indicateurs, alertes, prises en charge du jour, relevés à émettre, créances en quatre tranches, tiers ; accès rapides ouverts au rôle', (t) async {
      final m = jeuReference();
      await monter(t, m, role: 'responsable_assurance');
      expect(find.text('Tableau de bord — Responsable Assurance'), findsWidgets);
      final kpis = libellesIndicateurs(t);
      expect(kpis, containsAll(['Prises en charge du jour', 'Assurés actifs', 'Cartes expirées', 'Créances des assureurs', 'Factures à un tiers émises', 'Factures à un tiers en attente', 'Impayé des tiers', 'Règlements du mois']));
      for (final k in ['tbb-assu:alertes', 'tbb-assu:pec-jour', 'tbb-assu:releves', 'tbb-assu:creances', 'tbb-assu:tiers']) {
        expect(find.byKey(Key(k)), findsOneWidget, reason: k);
      }
      final colonnes = t.widget<MiniTableauSigh>(find.descendant(of: find.byKey(const Key('tbb-assu:creances')), matching: find.byType(MiniTableauSigh))).colonnes.map((c) => c.libelle).toList();
      expect(colonnes, ['Compagnie', '0 à 30 jours', '31 à 60 jours', '61 à 90 jours', 'plus de 90 jours', 'Total'], reason: 'quatre tranches tirées des bornes du réglage (30 et 90 par défaut)');
      final mat = donnees.aChaud(m).matrice;
      final ids = raccourcis(t);
      expect(ids, containsAll(['m9-factures-assureur', 'm9-assures']));
      for (final id in ids) {
        expect(mat.peutVoir('responsable_assurance', id) || id == 'm8-factures-tiers', isTrue, reason: 'raccourci $id : un écran fermé au rôle est absent');
      }
      expect(find.text('Ce que votre profil ne voit pas'), findsNothing);
      expect(find.textContaining('DAF'), findsNothing);
      await t.pump(const Duration(seconds: 10));
    });

    testWidgets('jeu vide : aucune créance, aucun tiers, aucun relevé ; « Aucune alerte »', (t) async {
      await monter(t, jeuVide(), role: 'responsable_assurance');
      expect(kpi(t, 'Créances des assureurs'), contains('0'));
      expect(kpi(t, 'Prises en charge du jour'), '0');
      expect(find.text('Aucune créance sur les assureurs.'), findsOneWidget);
      expect(find.text('Aucune facture à un tiers.'), findsOneWidget);
      expect(find.text('Aucune prise en charge aujourd’hui.'), findsOneWidget);
      expect(find.textContaining('Aucune alerte'), findsOneWidget);
      await t.pump(const Duration(seconds: 10));
    });

    testWidgets('sous un autre rôle (Responsable Radiologie) : l’écran est absent', (t) async {
      final m = jeuReference();
      expect(donnees.aChaud(m).matrice.peutVoir('responsable_radiologie', 'dash-responsable-assurance'), isFalse);
      await monter(t, m, role: 'responsable_radiologie', ecran: 'dash-responsable-assurance');
      expect(find.text('Tableau de bord — Responsable Assurance'), findsNothing);
      expect(find.text('Tableau de bord — Responsable Radiologie'), findsWidgets);
      await t.pump(const Duration(seconds: 10));
    });
  });
}
