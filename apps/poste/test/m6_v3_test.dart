import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart' show cpaEcartsParPiece, money, stkComptesStock;
import 'package:sigh_poste/core/config_poste.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/impression/apercu.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/main.dart';
import 'package:sigh_poste/modules/m6/v3_suivi.dart' show SectionPointStockDate;

import 'aide_polices.dart';

/// PHARMACIE & STOCKS, décisions de la Direction du 06/12/2026 (suite de `m6_v2_test.dart`) : journal des mouvements inaltérable, écriture équilibrée d'une perte, perte
/// refusée restituée, registre de la dispensation, étiquetage (adresse, planche à code), cessions au PAMP, point du stock à une date, client libre au comptoir.
/// Données fictives.
final donnees = DonneesNavigation.depuisDossier();
final aujourdhui = DateTime(2026, 12, 6);

Fiche prod(String id, String designation, {num gros = 100, num detail = 40, num prix = 1200}) => {
      'id': id,
      'code': id,
      'designation': designation,
      'unite': 'Boîte',
      'categorie': 'medicament',
      'stockGros': gros,
      'stockDetail': detail,
      'stock': gros + detail,
      'prixAchat': prix,
      'prixVente': prix,
      'cump': prix,
      'seuilAlerte': 5,
      'statut': 'actif',
    };

Magasin magasin(Map<String, List<Fiche>> collections) => Magasin({'mouvements': const [], 'audit': const [], ...collections});

final plan = <Fiche>[
  for (final c in [stkComptesStock()!.charge, stkComptesStock()!.stock]) {'id': 'CPT$c', 'num': c, 'libelle': 'Compte $c', 'statut': 'actif'}
];

Future<void> ouvrir(WidgetTester t, Magasin m, String ecran, {String role = 'admin'}) async {
  t.view.physicalSize = const Size(1800, 2600);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  await t.pumpWidget(SighPoste(key: UniqueKey(), donnees: donnees, config: ConfigPoste(mode: ModePoste.fileul, role: role), ecranInitial: ecran, magasin: m, horloge: () => aujourdhui));
  for (var i = 0; i < 4; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Future<void> toucher(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.pump();
  await t.tap(f);
  await t.pump(const Duration(milliseconds: 300));
}

void cas(String nom, Future<void> Function(WidgetTester) corps) => testWidgets(nom, (t) async {
      await corps(t);
      await t.pump(const Duration(seconds: 15));
    });

Fiche casse({String statut = 'a_valider'}) => {
      'id': 'MC1', 'reference': 'MVT-00009', 'date': '2026-12-06', 'produitId': 'P1', 'produit': 'AMOX ESSAI', 'type': 'casse', 'typeLabel': 'Casse / bris', 'motifPerte': 'casse', //
      'quantite': 2, 'stockType': 'detail', 'justificatif': 'Constat 1', 'utilisateur': 'AUTRE Agent', 'declareParId': 'U-AUTRE', 'statutPerte': statut, 'valeur': 2400, 'statut': 'actif',
    };

void main() {
  setUpAll(chargerPolices);
  setUp(() => ImpressionPoste.enregistrer = (pdf, nom) async => '/faux/$nom.pdf');
  tearDown(ToastsSigh.viderPourTests);

  group('pertes : écriture équilibrée, refus restitué', () {
    cas('casse validée → écriture de perte équilibrée au journal, comptes de l’automatisation, annulable', (t) async {
      final m = magasin({'produits': [prod('P1', 'AMOX ESSAI', detail: 38)], 'mouvements': [casse()], 'comptes': plan});
      await ouvrir(t, m, 'm6-pertes');
      await toucher(t, find.widgetWithText(BoutonSigh, 'Valider la perte'));
      final ecr = m.collection('ecritures').actives.where((e) => e['pieceNumero'] == 'MVT-00009').toList();
      expect(ecr.length, 2);
      expect(cpaEcartsParPiece(ecr), isEmpty, reason: 'RG-10');
      expect(ecr.firstWhere((e) => (e['debit'] as num) > 0)['compte'], stkComptesStock()!.charge);
      expect(ecr.firstWhere((e) => (e['credit'] as num) > 0)['compte'], stkComptesStock()!.stock);
      expect(ecr.first['debit'] == 2400 || ecr.last['debit'] == 2400, isTrue);
      await toucher(t, find.text('Annuler').last);
      expect(m.collection('ecritures').actives.where((e) => e['pieceNumero'] == 'MVT-00009'), isEmpty);
      expect(m.collection('mouvements').parId('MC1')!['statutPerte'], 'a_valider');
    });

    cas('perte refusée → le stock décompté revient par un mouvement inverse tracé ; le mouvement de perte reste au journal', (t) async {
      final m = magasin({'produits': [prod('P1', 'AMOX ESSAI', detail: 38)], 'mouvements': [casse()], 'comptes': plan});
      await ouvrir(t, m, 'm6-pertes');
      await toucher(t, find.byTooltip('Refuser la perte'));
      await t.enterText(find.byKey(const Key('v2:motif')), 'Boîte retrouvée intacte');
      await t.pump(const Duration(milliseconds: 100));
      await toucher(t, find.widgetWithText(BoutonSigh, 'Refuser la perte'));
      final perte = m.collection('mouvements').parId('MC1')!;
      expect(perte['statutPerte'], 'refusee');
      expect(perte['quantite'], 2, reason: 'le contenu du mouvement ne change pas');
      final inverse = m.collection('mouvements').actives.firstWhere((x) => x['corrige'] == 'MVT-00009');
      expect(inverse['type'], 'entree');
      expect(perte['corrigePar'], inverse['reference']);
      expect(m.collection('produits').parId('P1')!['stockDetail'], 40);
      expect(m.collection('ecritures').actives, isEmpty, reason: 'une perte refusée n’a pas d’impact comptable');
    });
  });

  group('journal inaltérable au moteur', () {
    cas('un mouvement venu d’ailleurs ne s’archive ni ne se modifie ; une annotation passe', (t) async {
      final m = magasin({'produits': [prod('P1', 'AMOX ESSAI')], 'mouvements': [casse(statut: 'validee')]});
      final col = m.collection('mouvements');
      expect(() => col.archiver('MC1'), throwsA(isA<EcritureRefusee>()));
      expect(() => col.mettreAJour('MC1', {'quantite': 3}), throwsA(isA<EcritureRefusee>()));
      col.mettreAJour('MC1', {'pvDocumentId': 'DCN1'});
      expect(col.parId('MC1')!['pvDocumentId'], 'DCN1');
      await ouvrir(t, m, 'm6-mouvements');
      expect(find.byTooltip('Modifier'), findsNothing);
      expect(find.byTooltip('Archiver'), findsNothing);
    });
  });

  group('dispensation', () {
    cas('le registre : une ordonnance réglée « À délivrer », un bon M10 « Délivré » ; filtre par état', (t) async {
      final m = magasin({
        'produits': [prod('P1', 'AMOX ESSAI')],
        'ordonnances': [
          {'id': 'O1', 'numero': 'ORD-ESSAI-1', 'date': '2026-12-06', 'patient': 'ESSAI Patient', 'statutPaiement': 'soldee', 'statutDispensation': 'en_attente', 'medicaments': [{'produitId': 'P1', 'produit': 'AMOX ESSAI', 'quantite': 1}], 'statut': 'actif'}
        ],
        'factures': [{'id': 'F1', 'numero': 'FAC-ESSAI-1', 'ordonnanceId': 'O1', 'statutPaiement': 'soldee', 'lignes': [], 'statut': 'actif'}],
        'bonsPersonnel': [
          {'id': 'B1', 'numero': 'BPP-ESSAI-1', 'date': '2026-12-05', 'beneficiaire': 'Agent ESSAI', 'lignes': [{'nature': 'produit', 'refId': 'P1', 'quantite': 1}], 'statut': 'actif'}
        ],
      });
      await ouvrir(t, m, 'm6-dispensation');
      expect(find.text('Registre des ordonnances servies'), findsOneWidget);
      expect(find.text('ORD-ESSAI-1'), findsWidgets);
      expect(find.text('BPP-ESSAI-1'), findsWidgets);
      expect(find.text('À délivrer'), findsWidgets);
      expect(find.text('Délivré'), findsWidgets);
      expect(find.widgetWithText(BoutonSigh, 'Confirmer la remise'), findsOneWidget, reason: 'seule l’ordonnance non servie se remet');
    });

    cas('le bon de retour d’une dispensation : les unités reviennent au stock de détail, le bon est porté par la dispensation', (t) async {
      final m = magasin({
        'produits': [prod('P1', 'AMOX ESSAI', detail: 10)],
        'dispensations': [
          {'id': 'D1', 'reference': 'DSP-ESSAI-1', 'date': '2026-12-06', 'patient': 'ESSAI Patient', 'lignes': [{'produitId': 'P1', 'produit': 'AMOX ESSAI', 'quantite': 3, 'unite': 'Boîte', 'prix': 1200}], 'statut': 'actif'}
        ],
      });
      await ouvrir(t, m, 'm6-dispensation');
      await toucher(t, find.byTooltip('Bon de retour').first);
      await t.enterText(find.descendant(of: find.byKey(const Key('kit:champ:q0')), matching: find.byType(TextField)), '2');
      await t.enterText(find.descendant(of: find.byKey(const Key('kit:champ:motif')), matching: find.byType(TextField)), 'Traitement arrêté');
      await t.pump(const Duration(milliseconds: 100));
      await toucher(t, find.widgetWithText(BoutonSigh, 'Enregistrer le bon de retour'));
      expect(m.collection('produits').parId('P1')!['stockDetail'], 12);
      expect((m.collection('dispensations').parId('D1')!['retours'] as List).length, 1);
      expect(m.collection('mouvements').actives.where((x) => x['nature'] == 'retour_patient').length, 1);
    });
  });

  group('étiquetage, cessions, point du stock, comptoir', () {
    cas('l’emplacement porte allée · étagère · bac ; la planche à code s’imprime', (t) async {
      final m = magasin({
        'produits': [prod('P1', 'AMOX ESSAI')..['emplacement'] = 'C1'],
        'emplacements': [{'id': 'E1', 'code': 'C1', 'libelle': 'Casier essai', 'zone': 'Rayonnage sec', 'allee': 'A', 'etagere': '2', 'bac': '3', 'statut': 'actif'}],
      });
      await ouvrir(t, m, 'm6-etiquetage');
      expect(find.text('Allée A · Étagère 2 · Bac 3'), findsWidgets);
      await toucher(t, find.widgetWithText(BoutonSigh, 'Planche de codes-barres'));
      await t.pumpAndSettle();
      expect(find.text('Planche d’étiquettes à code'), findsWidgets);
    });

    cas('les cessions au PAMP : volume brut, parts assureur et assuré, pris en charge M10', (t) async {
      final m = magasin({
        'produits': [prod('P1', 'AMOX ESSAI')],
        'factures': [
          {'id': 'F1', 'numero': 'FAC-ESSAI-1', 'date': '2026-12-06', 'patient': 'ESSAI Patient', 'clientLibre': true, 'statut': 'actif', 'lignes': [
            {'produitId': 'P1', 'designation': 'AMOX ESSAI', 'quantite': 2, 'montant': 2400, 'partPatient': 2400}
          ]}
        ],
      });
      await ouvrir(t, m, 'm6-point-ventes');
      expect(find.text('Cessions de la pharmacie au PAMP'), findsOneWidget);
      expect(find.text('Volume brut (PAMP)'), findsOneWidget);
      expect(find.text('Pris en charge M10 (pharmacie)'), findsOneWidget);
      expect(find.text(money(2400)), findsWidgets);
    });

    cas('le point du stock à une date, au PAMP, masque les nuls', (t) async {
      final m = magasin({'produits': [prod('P1', 'AMOX ESSAI', gros: 0, detail: 0), prod('P2', 'PARA ESSAI', gros: 3, detail: 0, prix: 50)]});
      await ouvrir(t, m, 'm6-point-stock');
      expect(find.text('Point du stock valorisé à une date (PAMP)'), findsOneWidget);
      final section = find.byType(SectionPointStockDate);
      expect(find.descendant(of: section, matching: find.text('PARA ESSAI')), findsWidgets);
      expect(find.descendant(of: section, matching: find.text('AMOX ESSAI')), findsNothing, reason: 'quantité nulle masquée');
    });

    cas('la vente au comptoir propose le client libre (client de passage sans dossier)', (t) async {
      final m = magasin({'produits': [prod('P1', 'AMOX ESSAI')]});
      await ouvrir(t, m, 'm6-pharmacie-externe');
      await toucher(t, find.widgetWithText(BoutonSigh, 'Nouvelle vente au comptoir'));
      await toucher(t, find.descendant(of: find.byKey(const Key('kit:champ:patientCode')), matching: find.byType(InkWell)).first);
      expect(find.text('Client libre (client de passage sans dossier)'), findsWidgets);
    });
  });
}
