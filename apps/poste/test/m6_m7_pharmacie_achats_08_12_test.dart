import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_poste/core/config_poste.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/main.dart';

import 'aide_polices.dart';

/// PHARMACIE & ACHATS, spécification de la Direction du 08/12/2026 (29 écrans) : les filtres avancés ajoutés, écran par écran, et les critères de recette appliqués
/// au poste (code d'article unique, stock non modifiable par la fiche, signal de la chaîne du froid). Relevé : `docs/prd/ANALYSE-PHARMACIE-ACHATS-2026-12-08.md`.
/// Données : le jeu sobre des essais, plus quelques fiches fictives.
final donnees = DonneesNavigation.depuisDossier();
final aujourdhui = DateTime(2026, 12, 8);

Magasin jeu() => Magasin.depuisDossier(Magasin.collectionsDuJeu, 'test/fixtures/jeu_sobre');

Future<void> ouvrir(WidgetTester t, Magasin m, String ecran) async {
  t.view.physicalSize = const Size(1800, 2600);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  await t.pumpWidget(SighPoste(key: UniqueKey(), donnees: donnees, config: ConfigPoste(mode: ModePoste.fileul, role: 'admin'), ecranInitial: ecran, magasin: m, horloge: () => aujourdhui));
  for (var i = 0; i < 4; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

/// Les libellés des filtres de TOUS les tableaux affichés (le composant de filtres du kit).
Set<String> filtres(WidgetTester t) => {
      for (final w in t.widgetList<TableauSigh>(find.byType(TableauSigh, skipOffstage: false)))
        for (final f in w.filtres) f.libelle
    };

void cas(String nom, Future<void> Function(WidgetTester) corps) => testWidgets(nom, (t) async {
      await corps(t);
      await t.pump(const Duration(seconds: 15));
    });

void main() {
  setUpAll(chargerPolices);
  tearDown(ToastsSigh.viderPourTests);

  group('filtres avancés présents, écran par écran', () {
    const attendus = <String, List<String>>{
      'm6-produits': ['Catégorie', 'État du stock', 'Conservation'],
      'm6-stock-gros': ['Catégorie', 'Niveau de stock', 'Emplacement'],
      'm6-stock-detail': ['Catégorie', 'Niveau de stock', 'Emplacement'],
      'm6-lots': ['Échéance', 'Quarantaine', 'Fournisseur du lot', 'Emplacement'],
      'm6-alertes': ['Catégorie', 'Dépôt en alerte', 'Fournisseur'],
      'm6-mouvements': ['Type', 'Stock', 'Produit', 'Opérateur', 'Période', 'Lot'],
      'm6-inventaire': ['Statut', 'Dépôt', 'Écarts', 'Période'],
      'm6-pertes': ['Motif', 'Validation', 'Période'],
      'm6-etiquetage': ['Zone', 'Zone thermique', 'Emplacement', 'Conservation', 'Chaîne du froid'],
      'm6-pharmacie-interne': ['Service demandeur', 'Statut', 'Période'],
      'm6-pharmacie-externe': ['Circuit', 'Statut', 'Période'],
      'm6-dispensation': ['État', 'Origine', 'Prescripteur', 'Période'],
      'm7-receptions': ['Fournisseur', 'Période'],
      'm7-pv-reception-consommables': ['Statut', 'Fournisseur', 'Période'],
      'm7-pv-reception-reactifs': ['Visa du biologiste', 'Fournisseur', 'Chaîne du froid respectée'],
      'm7-fournisseurs': ['Catégorie', 'Statut', 'Ville'],
      'm7-factures-fournisseurs': ['Fournisseur', 'Échéance dépassée'],
    };
    for (final e in attendus.entries) {
      cas('${e.key} : ${e.value.join(', ')}', (t) async {
        await ouvrir(t, jeu(), e.key);
        final f = filtres(t);
        for (final l in e.value) {
          expect(f, contains(l), reason: '${e.key} : filtre « $l » attendu, présents : $f');
        }
      });
    }

    cas('m6-dashboard : l’axe « Dépôt » du tableau de bord', (t) async {
      await ouvrir(t, jeu(), 'm6-dashboard');
      expect(find.text('Dépôt', skipOffstage: false), findsWidgets);
    });
  });

  group('recette appliquée au poste', () {
    Fiche p(String id, String code, {String? emplacement, String? conservation}) => {
          'id': id, 'code': code, 'designation': 'ARTICLE $code', 'unite': 'Boîte', 'categorie': 'medicament', 'stockGros': 10, 'stockDetail': 2, 'stock': 12, //
          'prixAchat': 500, 'prixVente': 500, 'cump': 500, 'seuilAlerte': 2, 'statut': 'actif',
          if (emplacement != null) 'emplacement': emplacement, if (conservation != null) 'conservation': conservation,
        };

    Future<void> saisir(WidgetTester t, String champ, String valeur) async {
      await t.enterText(find.descendant(of: find.byKey(Key('kit:champ:$champ')), matching: find.byType(TextField)), valeur);
      await t.pump();
    }

    cas('référentiel produits : un code déjà porté (même archivé) est REFUSÉ en le nommant, rien n’est écrit', (t) async {
      final m = Magasin({'produits': [p('P1', 'MED-001'), {...p('P2', 'MED-002'), 'statut': 'archive'}], 'mouvements': const [], 'audit': const []});
      await ouvrir(t, m, 'm6-produits');
      final avant = m.collection('produits').toutes.length;
      for (final code in ['MED-001', 'med-002']) {
        await t.tap(find.text('Nouveau'));
        await t.pump(const Duration(milliseconds: 300));
        await saisir(t, 'code', code);
        await saisir(t, 'designation', 'DOUBLON');
        await saisir(t, 'prixAchat', '100');
        await t.ensureVisible(find.widgetWithText(BoutonSigh, 'Créer'));
        await t.tap(find.widgetWithText(BoutonSigh, 'Créer'));
        await t.pump(const Duration(milliseconds: 300));
        expect(find.textContaining('CODE_PRODUIT_EXISTANT'), findsWidgets, reason: code);
        expect(m.collection('produits').toutes.length, avant);
        await t.tap(find.widgetWithText(BoutonSigh, 'Annuler').last);
        await t.pump(const Duration(milliseconds: 300));
        ToastsSigh.viderPourTests();
      }
    });

    cas('étiquetage : un article à conserver au froid rangé hors d’un emplacement froid est signalé (icône + libellé)', (t) async {
      final m = Magasin({
        'produits': [p('P1', 'VAC-001', emplacement: 'RA-01', conservation: 'froid'), p('P2', 'VAC-002', emplacement: 'FR-01', conservation: 'froid')],
        'emplacements': [
          {'id': 'E1', 'code': 'RA-01', 'libelle': 'Rayon A', 'zone': 'Rayonnage sec', 'temperature': 'Ambiante', 'statut': 'actif'},
          {'id': 'E2', 'code': 'FR-01', 'libelle': 'Réfrigérateur', 'zone': 'Chaîne du froid', 'temperature': '2 à 8 °C', 'statut': 'actif'},
        ],
        'lots': const [],
        'mouvements': const [],
        'audit': const [],
      });
      await ouvrir(t, m, 'm6-etiquetage');
      expect(find.text('Hors emplacement froid', skipOffstage: false), findsOneWidget);
    });
  });
}
