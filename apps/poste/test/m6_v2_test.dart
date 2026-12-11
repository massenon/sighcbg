import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_poste/core/config_poste.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/impression/apercu.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/main.dart';

import 'aide_polices.dart';

/// PHARMACIE & STOCKS du 06/12/2026 : ce que les écrans de M6 portent EN PLUS (dotation interne, vente au comptoir, tableau de bord, double validation des
/// transferts, quarantaine, propositions, motifs et validation des pertes). Les règles sont rejouées sur les vecteurs du domaine (`stock_v2_test.dart`) ; ici,
/// l'ÉCRAN : ce qui est écrit, ce qui est refusé EN LE NOMMANT, et ce qu'un rôle en lecture ne voit pas. Données fictives.
final donnees = DonneesNavigation.depuisDossier();
final aujourdhui = DateTime(2026, 12, 6);

Fiche prod(String id, String designation, {num gros = 100, num detail = 40, num? seuil = 10, num? max, num? prix = 100, num? parBoite}) => {
      'id': id,
      'code': id,
      'designation': designation,
      'unite': 'Unité',
      'categorie': 'medicament',
      'stockGros': gros,
      'stockDetail': detail,
      'stock': gros + detail,
      if (prix != null) 'prixAchat': prix,
      if (prix != null) 'prixVente': prix,
      if (prix != null) 'cump': prix,
      if (seuil != null) 'seuilAlerte': seuil,
      if (max != null) 'seuilMax': max,
      if (parBoite != null) 'unitesParBoite': parBoite,
      'statut': 'actif',
    };

Fiche lot(String id, String produitId, String numero, String peremption, num reste, {bool bloque = false}) =>
    {'id': id, 'produitId': produitId, 'produit': produitId, 'numeroLot': numero, 'datePeremption': peremption, 'quantiteRestante': reste, 'statut': 'actif', if (bloque) 'bloque': true};

const sejour = <String, Object?>{'id': 'ADM1', 'reference': 'H00001', 'statut': 'en_cours', 'patientId': 'PAT1', 'patient': 'ESSAI Patient', 'patientCode': 'CBG/1/26', 'lit': 'A1'};

Fiche dotation(List<Fiche> lignes, {String id = 'DOT1'}) => {
      'id': id,
      'date': '2026-12-06T08:00:00.000',
      'service': 'Médecine',
      'prescripteur': 'Dr ESSAI',
      'admissionId': 'ADM1',
      'admissionReference': 'H00001',
      'patientId': 'PAT1',
      'patient': 'ESSAI Patient',
      'patientCode': 'CBG/1/26',
      'lignes': lignes,
      'statutDotation': 'en_attente',
      'statut': 'actif',
    };

Magasin magasin(Map<String, List<Fiche>> collections) => Magasin({'mouvements': const [], 'audit': const [], ...collections});

Future<void> ouvrir(WidgetTester t, Magasin m, String ecran, {String role = 'admin'}) async {
  t.view.physicalSize = const Size(1800, 2400);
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

void main() {
  setUpAll(chargerPolices);
  setUp(() => ImpressionPoste.enregistrer = (pdf, nom) async => '/faux/$nom.pdf');
  tearDown(ToastsSigh.viderPourTests);

  group('pharmacie interne — dotation d’un patient hospitalisé', () {
    cas('servir : sortie FEFO du stock de détail, bon de livraison interne, imputation au séjour', (t) async {
      final m = magasin({
        'produits': [prod('P1', 'PARACETAMOL ESSAI')],
        'lots': [lot('L1', 'P1', 'LOT-TARD', '2027-12-31', 30), lot('L2', 'P1', 'LOT-TOT', '2027-03-31', 6), lot('L3', 'P1', 'LOT-BLOQUE', '2027-01-31', 50, bloque: true)],
        'admissions': [sejour],
        'dotations': [
          dotation([
            {'produitId': 'P1', 'produit': 'PARACETAMOL ESSAI', 'unite': 'Unité', 'quantite': 10}
          ])
        ],
      });
      await ouvrir(t, m, 'm6-pharmacie-interne');
      expect(find.text('Dotations des services et des patients hospitalisés'), findsOneWidget);
      expect(find.text('En attente'), findsWidgets);
      await toucher(t, find.widgetWithText(BoutonSigh, 'Servir'));
      expect(find.text('Servir la dotation ?'), findsOneWidget);
      await toucher(t, find.widgetWithText(BoutonSigh, 'Servir').last);
      final p = m.collection('produits').parId('P1')!;
      expect(p['stockDetail'], 30);
      expect(p['stock'], 130);
      final mv = m.collection('mouvements').actives;
      expect({for (final x in mv) x['lot']: x['quantite']}, {'LOT-TOT': 6, 'LOT-TARD': 4}, reason: 'FEFO : le lot qui périme d’abord, jamais le lot en quarantaine');
      expect(mv.every((x) => x['type'] == 'sortie' && x['stockType'] == 'detail' && '${x['justificatif']}'.startsWith('Bon de livraison interne ')), isTrue);
      final d = m.collection('dispensations').actives.single;
      expect(d['admissionId'], 'ADM1', reason: 'la facture du séjour reprend la dispensation : imputation au dossier');
      expect(d['montant'], 1000, reason: 'RG-02 : au prix d’achat');
      expect(d['factureId'], isNull);
      final dot = m.collection('dotations').parId('DOT1')!;
      expect(dot['statutDotation'], 'servi');
      expect(dot['dispensationId'], d['id']);
      expect(m.collection('lots').parId('L2')!['quantiteRestante'], 0);
      expect(m.collection('lots').parId('L3')!['quantiteRestante'], 50);
      expect(find.textContaining('Dotation servie — bon de livraison interne'), findsOneWidget);
      expect(find.text('Imputé au séjour'), findsWidgets, reason: 'servie pour un séjour : imputée, pas encore facturée');
      expect(find.byTooltip('Bon de livraison interne'), findsOneWidget);
      // La facture du séjour marque la dispensation : la dotation se lit « facturée ».
      m.collection('dispensations').mettreAJour(d['id'], {'factureId': 'FAC1'});
      await t.pump(const Duration(milliseconds: 300));
      expect(find.text('Facturé'), findsWidgets);
    });

    cas('RG-03 : stock de la pharmacie insuffisant → refus NOMMÉ, rien ne sort', (t) async {
      final m = magasin({
        'produits': [prod('P1', 'CEFTRIAXONE ESSAI', detail: 2)],
        'admissions': [sejour],
        'dotations': [
          dotation([
            {'produitId': 'P1', 'produit': 'CEFTRIAXONE ESSAI', 'quantite': 5}
          ])
        ],
      });
      await ouvrir(t, m, 'm6-pharmacie-interne');
      await toucher(t, find.widgetWithText(BoutonSigh, 'Servir'));
      await toucher(t, find.widgetWithText(BoutonSigh, 'Servir').last);
      expect(find.textContaining('STOCK_INSUFFISANT : Dotation refusée — stock de la pharmacie insuffisant sur « CEFTRIAXONE ESSAI »'), findsOneWidget);
      expect(m.collection('mouvements').actives, isEmpty);
      expect(m.collection('dispensations').actives, isEmpty);
      expect(m.collection('produits').parId('P1')!['stockDetail'], 2, reason: 'le stock ne devient JAMAIS négatif');
    });

    cas('sans le droit d’écrire (Direction : lecture), « Nouvelle dotation » et « Servir » sont ABSENTS', (t) async {
      final m = magasin({
        'produits': [prod('P1', 'PARACETAMOL ESSAI')],
        'dotations': [
          dotation([
            {'produitId': 'P1', 'produit': 'PARACETAMOL ESSAI', 'quantite': 1}
          ])
        ],
      });
      await ouvrir(t, m, 'm6-pharmacie-interne', role: 'direction');
      expect(find.text('Dotations des services et des patients hospitalisés'), findsOneWidget);
      expect(find.text('Nouvelle dotation'), findsNothing);
      expect(find.widgetWithText(BoutonSigh, 'Servir'), findsNothing);
    });
  });

  group('pharmacie externe — vente au comptoir', () {
    Fiche vente({String patientCode = 'CBG/1/26'}) => {
          'id': 'VCO1',
          'date': '2026-12-06T08:30:00.000',
          'patientCode': patientCode,
          'patientId': patientCode.isEmpty ? null : 'PAT1',
          'patient': patientCode.isEmpty ? '' : 'ESSAI Patient',
          'numeroOrdonnance': 'EXT-77',
          'prescripteur': 'Dr DEHORS',
          'dispensateur': 'Essai',
          'lignes': [
            {'produitId': 'P1', 'produit': 'PARACETAMOL ESSAI', 'unite': 'Unité', 'quantite': 4, 'posologie': '1 matin et soir', 'duree': '2 jours'}
          ],
          'statut': 'actif',
        };
    const patient = <String, Object?>{'id': 'PAT1', 'code': 'CBG/1/26', 'nom': 'ESSAI', 'prenom': 'Patient', 'statut': 'actif'};

    cas('« Envoyer à la caisse » : l’ordonnance et la pièce de caisse naissent, la vente passe « Envoyé en caisse », rien ne sort du stock', (t) async {
      final m = magasin({
        'produits': [prod('P1', 'PARACETAMOL ESSAI')],
        'patients': [patient],
        'ventesComptoir': [vente()],
        'ordonnances': const [],
        'factures': const [],
        'taches': const [],
      });
      await ouvrir(t, m, 'm6-pharmacie-externe');
      expect(find.text('Ventes au comptoir'), findsOneWidget);
      expect(find.widgetWithText(BoutonSigh, 'Vérifier un bon'), findsOneWidget);
      expect(find.text('Brouillon'), findsWidgets);
      expect(find.text('Particulier'), findsWidgets, reason: 'aucune compagnie au dossier : la vente est celle d’un particulier');
      await toucher(t, find.widgetWithText(BoutonSigh, 'Envoyer à la caisse'));
      final o = m.collection('ordonnances').actives.single;
      expect(o['origine'], 'comptoir');
      expect(o['numeroOrdonnanceExterne'], 'EXT-77');
      expect(o['statutPaiement'], 'impayee');
      expect(((o['medicaments'] as List).single as Map)['voie'], 'orale', reason: 'une vente au comptoir est emportée : pharmacie externe');
      final f = m.collection('factures').actives.single;
      expect(f['ordonnanceId'], o['id']);
      expect(f['montantTTC'] ?? f['montant'] ?? f['montantHT'], 400, reason: 'RG-02 : 4 × 100, au prix d’achat');
      final v = m.collection('ventesComptoir').parId('VCO1')!;
      expect(v['ordonnanceId'], o['id']);
      expect(v['factureNumero'], f['numero']);
      expect(m.collection('produits').parId('P1')!['stockDetail'], 40, reason: 'rien ne sort avant le règlement');
      expect(m.collection('mouvements').actives, isEmpty);
      expect(find.text('Envoyé en caisse'), findsWidgets);
      expect(find.byTooltip('Étiquettes de posologie'), findsOneWidget);
      // La ligne est maintenant dans la file de la pharmacie externe, EN ATTENTE du règlement.
      expect(find.text('En attente — non réglée à la caisse'), findsOneWidget);
    });

    cas('un brouillon sans patient ne part pas à la caisse : refus NOMMÉ', (t) async {
      final m = magasin({
        'produits': [prod('P1', 'PARACETAMOL ESSAI')],
        'ventesComptoir': [vente(patientCode: '')],
      });
      await ouvrir(t, m, 'm6-pharmacie-externe');
      await toucher(t, find.widgetWithText(BoutonSigh, 'Envoyer à la caisse'));
      expect(find.textContaining('PATIENT_ABSENT : Une vente envoyée à la caisse porte un patient connu.'), findsOneWidget);
      expect(m.collection('ordonnances').actives, isEmpty);
    });
  });

  group('transfert à double validation', () {
    Fiche bon(String statut, {num quantite = 30}) => {
          'id': 'TRF1',
          'reference': 'TR-00001',
          'date': '2026-12-06',
          'demandeur': 'Pharmacie',
          'statutTransfert': statut,
          'lignes': [
            {'produitId': 'P1', 'code': 'P1', 'produit': 'PARACETAMOL ESSAI', 'categorie': 'medicament', 'unite': 'Unité', 'cump': 100, 'quantite': quantite}
          ],
          'statut': 'actif',
        };

    cas('« Expédier » débite le magasin et met le bon en transit ; la même personne ne réceptionne pas son bon', (t) async {
      final m = magasin({
        'produits': [prod('P1', 'PARACETAMOL ESSAI')],
        'transferts': [bon('brouillon')],
      });
      await ouvrir(t, m, 'm6-transferts');
      expect(find.text('Brouillon'), findsWidgets);
      await toucher(t, find.widgetWithText(BoutonSigh, 'Expédier'));
      await toucher(t, find.widgetWithText(BoutonSigh, 'Expédier').last);
      var p = m.collection('produits').parId('P1')!;
      expect(p['stockGros'], 70);
      expect(p['stockDetail'], 40, reason: 'la pharmacie n’est créditée qu’à la réception');
      expect(m.collection('transferts').parId('TRF1')!['statutTransfert'], 'en_transit');
      expect(m.collection('mouvements').actives.single['stockType'], 'gros');
      expect(find.text('En transit'), findsWidgets);
      await toucher(t, find.widgetWithText(BoutonSigh, 'Réceptionner'));
      await toucher(t, find.widgetWithText(BoutonSigh, 'Réceptionner').last);
      expect(find.textContaining('DOUBLE_VALIDATION : Le bon TR-00001 a été expédié par'), findsOneWidget);
      p = m.collection('produits').parId('P1')!;
      expect(p['stockDetail'], 40);
      expect(m.collection('transferts').parId('TRF1')!['statutTransfert'], 'en_transit');
    });

    cas('un bon expédié par un autre se réceptionne : la pharmacie est créditée', (t) async {
      final m = magasin({
        'produits': [prod('P1', 'PARACETAMOL ESSAI', gros: 70)],
        'transferts': [
          {...bon('en_transit'), 'expediePar': 'MAGASINIER Autre', 'expedieParId': 'U-AUTRE'}
        ],
      });
      await ouvrir(t, m, 'm6-transferts');
      await toucher(t, find.widgetWithText(BoutonSigh, 'Réceptionner'));
      await toucher(t, find.widgetWithText(BoutonSigh, 'Réceptionner').last);
      expect(m.collection('produits').parId('P1')!['stockDetail'], 70);
      expect(m.collection('transferts').parId('TRF1')!['statutTransfert'], 'receptionne');
    });

    cas('RG-03 : quantité supérieure au disponible → refus NOMMÉ, le bon reste un brouillon', (t) async {
      final m = magasin({
        'produits': [prod('P1', 'PARACETAMOL ESSAI', gros: 10)],
        'transferts': [bon('brouillon')],
      });
      await ouvrir(t, m, 'm6-transferts');
      await toucher(t, find.widgetWithText(BoutonSigh, 'Expédier'));
      await toucher(t, find.widgetWithText(BoutonSigh, 'Expédier').last);
      expect(find.textContaining('QUANTITE_SUPERIEURE_AU_DISPONIBLE : Expédition refusée — « PARACETAMOL ESSAI »'), findsOneWidget);
      expect(m.collection('produits').parId('P1')!['stockGros'], 10);
      expect(m.collection('transferts').parId('TRF1')!['statutTransfert'], 'brouillon');
    });
  });

  group('tableau de bord, journal, lots, alertes, pertes', () {
    cas('le tableau de bord porte ruptures, sous-seuil, lots périmant aux trois horizons, chiffre d’affaires et classement', (t) async {
      final m = magasin({
        'produits': [prod('P1', 'PARACETAMOL ESSAI'), prod('P2', 'RUPTURE ESSAI', gros: 0, detail: 0)],
        'lots': [lot('L1', 'P1', 'LOT-A', '2026-12-20', 5), lot('L2', 'P1', 'LOT-B', '2027-02-10', 5)],
        'mouvements': [
          {'id': 'M1', 'reference': 'M000001', 'date': '2026-12-05', 'produitId': 'P1', 'produit': 'PARACETAMOL ESSAI', 'type': 'sortie', 'quantite': 7, 'stockType': 'detail', 'justificatif': 'Facture FN-2026-00001', 'statut': 'actif'}
        ],
        'factures': [
          {'id': 'F1', 'numero': 'FN-2026-00001', 'date': '2026-12-06', 'statut': 'actif', 'lignes': [
            {'produitId': 'P1', 'quantite': 7, 'montant': 700}
          ]}
        ],
      });
      await ouvrir(t, m, 'm6-dashboard');
      for (final libelle in ['Références en rupture', 'Références sous le seuil (hors rupture)', 'Volume cédé du jour (PAMP)', 'Volume cédé du mois (PAMP)', 'Les 10 articles les plus consommés', 'Répartition des sorties (au prix d’achat)']) {
        expect(find.text(libelle), findsOneWidget, reason: libelle);
      }
      expect(find.textContaining('Lots périmant sous '), findsNWidgets(3));
    });

    cas('le journal des mouvements porte la nature et le lot', (t) async {
      final m = magasin({
        'produits': [prod('P1', 'PARACETAMOL ESSAI')],
        'mouvements': [
          {'id': 'M1', 'reference': 'M000001', 'date': '2026-12-05', 'produitId': 'P1', 'produit': 'PARACETAMOL ESSAI', 'type': 'sortie', 'typeLabel': 'Sortie', 'quantite': 7, 'stockType': 'detail', 'circuit': 'dotation_interne', 'justificatif': 'Bon de livraison interne DISP-00001', 'lot': 'LOT-A', 'utilisateur': 'Essai', 'statut': 'actif'}
        ],
      });
      await ouvrir(t, m, 'm6-mouvements');
      expect(find.text('Dotation interne'), findsWidgets);
      expect(find.text('LOT-A'), findsOneWidget);
    });

    cas('bloquer un lot exige un motif : sans motif, refus NOMMÉ ; avec, le lot est en quarantaine', (t) async {
      final m = magasin({
        'produits': [prod('P1', 'PARACETAMOL ESSAI')],
        'lots': [lot('L1', 'P1', 'LOT-A', '2027-12-20', 5)],
      });
      await ouvrir(t, m, 'm6-lots');
      await toucher(t, find.byTooltip('Bloquer le lot (quarantaine)'));
      await toucher(t, find.widgetWithText(BoutonSigh, 'Bloquer le lot'));
      expect(find.textContaining('MOTIF_QUARANTAINE_ABSENT'), findsOneWidget);
      expect(m.collection('lots').parId('L1')!['bloque'], isNot(true));
      await toucher(t, find.byTooltip('Bloquer le lot (quarantaine)'));
      await t.enterText(find.byKey(const Key('v2:motif')), 'Rappel de lot');
      await toucher(t, find.widgetWithText(BoutonSigh, 'Bloquer le lot'));
      expect(m.collection('lots').parId('L1')!['bloque'], isTrue);
      expect(m.collection('lots').parId('L1')!['motifBlocage'], 'Rappel de lot');
      expect(find.byTooltip('Lever la quarantaine'), findsOneWidget);
    });

    cas('les alertes proposent la commande (jusqu’au seuil maximum) et le transfert', (t) async {
      final m = magasin({
        'produits': [prod('P1', 'SOUS SEUIL ESSAI', gros: 3, detail: 2, seuil: 10, max: 50)],
      });
      await ouvrir(t, m, 'm6-alertes');
      await toucher(t, find.textContaining('Proposition de commande'));
      expect(find.text('Proposition de commande fournisseur'), findsOneWidget);
      expect(find.text('45'), findsWidgets, reason: '50 − 5 : jusqu’au seuil maximum');
      expect(find.text('jusqu’au seuil maximum'), findsOneWidget);
    });

    cas('une perte à valider : la commande « Valider la perte » existe, et celui qui a déclaré ne valide pas', (t) async {
      final m = magasin({
        'produits': [prod('P1', 'PARACETAMOL ESSAI')],
        'mouvements': [
          {'id': 'MP1', 'reference': 'MVT-00001', 'date': '2026-12-05', 'produitId': 'P1', 'produit': 'PARACETAMOL ESSAI', 'type': 'perte', 'typeLabel': 'Perte', 'motifPerte': 'chaine_froid', 'pvDestruction': 'PV 1/2026', 'quantite': 2, 'stockType': 'detail', 'justificatif': 'PV 1/2026', 'utilisateur': 'AUTRE Agent', 'declareParId': 'U-AUTRE', 'statutPerte': 'a_valider', 'statut': 'actif'}
        ],
      });
      await ouvrir(t, m, 'm6-pertes');
      expect(find.text('Rupture de la chaîne du froid'), findsWidgets);
      expect(find.text('À valider'), findsWidgets);
      await toucher(t, find.widgetWithText(BoutonSigh, 'Valider la perte'));
      expect(m.collection('mouvements').parId('MP1')!['statutPerte'], 'validee');
      // 06/12/2026 : la perte validée PASSE son écriture équilibrée (RG-10), comptes lus à l'automatisation du plan.
      expect(find.textContaining('écriture de perte passée'), findsOneWidget);
      final ecr = m.collection('ecritures').actives.where((e) => e['pieceNumero'] == 'MVT-00001').toList();
      expect(ecr.length, 2);
      expect(ecr.fold<num>(0, (a, e) => a + (e['debit'] as num)), ecr.fold<num>(0, (a, e) => a + (e['credit'] as num)));
    });
  });
}
