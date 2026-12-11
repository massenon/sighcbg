// M12 `m12-documents-numerises` — « Documents comptables numérisés » (Direction, 01/12/2026) : droits composés (comptable, stock, Responsable Assurance, administrateur, DAF ;
// aucun rôle clinique), création, fichier joint par le service des scans commun (nom normalisé chez la mère), archivage avec motif journalisé, liste des types éditable.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/documents/panneau_scan.dart';
import 'package:sigh_poste/documents/service_fichiers.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/modules/m12/cpf_documents_numerises.dart';
import 'package:sigh_sync/sigh_sync.dart';

import 'aide_polices.dart';
import 'm14_aide.dart';

const ecran = DonneesNavigation.ecranDocumentsComptables;
final png = Uint8List.fromList(base64.decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg=='));

Magasin jeu() => Magasin.depuisDossier(Magasin.collectionsDuJeu);

Fiche piece(String id, {String type = 'Facture fournisseur'}) => {
      'id': id, 'type': type, 'date': '2026-10-28', 'numeroPiece': 'FAC-778', 'natureTiers': 'fournisseur', 'tiers': 'Pharmacie EXEMPLE',
      'montant': 125000, 'observations': '', 'statut': 'actif'
    };

void main() {
  late Directory tmp;
  late StockFichiers stock;
  setUpAll(chargerPolices);
  setUp(() {
    tmp = Directory.systemTemp.createTempSync('sigh-dcn-');
    stock = StockFichiers('${tmp.path}/scans');
    SelecteursScan.reinitialiser();
  });
  tearDown(() {
    SelecteursScan.reinitialiser();
    ToastsSigh.viderPourTests();
    tmp.deleteSync(recursive: true);
  });

  ServiceFichiers brancher(Magasin m) {
    final s = ServiceFichiers.de(m);
    s.stockagePour = (_) => stock;
    s.lireInfo = () async => {'dossier': stock.dossier, 'fichiers': stock.nombre};
    return s;
  }

  group('navigation et droits', () {
    test('rangé dans la rangée « Comptabilité SYSCOHADA » (M12), juste après « Dépenses de trésorerie »', () {
      final nav = donneesNav;
      expect(nav.manifeste.ecran(ecran)?.module, 'M12');
      final r = nav.manifeste.rangeeDe(ecran)!;
      expect(r.code, 'M12');
      expect(r.ecrans.indexOf(ecran), r.ecrans.indexOf('m12-depenses') + 1);
      expect(nav.titreDeclare(ecran), 'Documents comptables numérisés');
    });

    test('droits composés, « aucune restriction » (Direction, 01/12/2026) : tout rôle qui écrit archive aussi ; la Direction / Gérance lit ; aucun rôle clinique', () {
      final mat = donneesNav.aChaud(jeu()).matrice;
      for (final role in ['comptable', 'stock', 'responsable_assurance', 'aide_comptable', 'admin', 'da']) {
        final d = mat.droit(role, ecran);
        expect((d.voir, d.editer, d.annuler), (true, true, true), reason: '$role : voir, éditer, archiver');
      }
      final dir = mat.droit('direction', ecran);
      expect((dir.voir, dir.editer, dir.annuler), (true, false, false), reason: 'la Direction lit le registre (elle lit la comptabilité sans la tenir)');
      for (final role in ['medecin', 'infirmier', 'sage_femme', 'aide_soignant', 'laborantin', 'chirurgien', 'anesthesiste', 'reception', 'responsable_bloc', 'echographiste', 'pharmacien']) {
        expect(mat.peutVoir(role, ecran), isFalse, reason: '$role : rôle clinique, écran absent');
      }
      // Tout rôle qui édite archive : la règle, pas une liste.
      for (final role in mat.roles) {
        final d = mat.droit(role, ecran);
        if (d.editer) expect(d.annuler, isTrue, reason: role);
      }
    });
  });

  group('écran', () {
    casM14('un rôle clinique n’ouvre pas l’écran : aucune commande, aucun registre', (t) async {
      final m = jeu();
      await ouvrirM14(t, m, ecran, role: 'medecin');
      expect(find.text('Documents enregistrés'), findsNothing);
      expect(find.byKey(const Key('dcn:gerer-types')), findsNothing);
      expect(find.widgetWithText(BoutonSigh, 'Nouveau'), findsNothing);
    });

    casM14('en lecture seule : Nouveau, Modifier, Archiver et Types de document sont ABSENTS ; le bandeau le dit', (t) async {
      final m = jeu();
      m.collection(colDocumentsComptables).inserer(piece('DCN00001'), prefixe: 'DCN');
      await ouvrirM14(t, m, ecran, role: 'comptable', donnees: donneesLectureSeule('comptable', 'm12-ecritures'));
      expect(find.text('Documents enregistrés'), findsOneWidget);
      expect(find.widgetWithText(BoutonSigh, 'Nouveau'), findsNothing);
      expect(find.byTooltip('Modifier'), findsNothing);
      expect(find.byTooltip('Archiver'), findsNothing);
      expect(find.byKey(const Key('dcn:gerer-types')), findsNothing);
      expect(find.textContaining('Lecture seule'), findsOneWidget);
    });

    casM14('création par le gestionnaire de stock : N° d’enregistrement, montant vide = non renseigné (jamais zéro), journalisée', (t) async {
      final m = jeu();
      await ouvrirM14(t, m, ecran, role: 'stock');
      await toucherM14(t, find.widgetWithText(BoutonSigh, 'Nouveau'));
      await choisirM14(t, 'type', 'Bon de livraison');
      await saisir(t, 'numeroPiece', 'BL-2026-114');
      await saisir(t, 'tiers', 'Pharmacie EXEMPLE');
      await toucherM14(t, find.widgetWithText(BoutonSigh, 'Créer'));
      final f = m.collection(colDocumentsComptables).actives.single;
      expect(f['id'], 'DCN00001');
      expect(f.containsKey('reference'), isFalse, reason: 'aucune numérotation inventée : la référence du document est celle qu’il porte');
      expect(f['type'], 'Bon de livraison');
      expect(f['numeroPiece'], 'BL-2026-114');
      expect(f['natureTiers'], 'fournisseur');
      expect(f['montant'], isNull, reason: 'non renseigné n’est pas zéro');
      expect(f['date'], '2026-10-30');
      expect(f['statut'], 'actif');
      final a = m.collection('audit').toutes.first;
      expect([a['action'], a['module']], ['Création', 'M12']);
    });

    casM14('fichier joint : déposé depuis la fiche par le panneau de scan commun, rangé chez la mère sous un nom normalisé COMPTA', (t) async {
      final m = jeu();
      brancher(m);
      m.collection(colDocumentsComptables).inserer(piece('DCN00007'), prefixe: 'DCN');
      SelecteursScan.choisir = (famille) async {
        expect(famille, docFamilleComptable);
        return ScanChoisi('facture scannée.png', png);
      };
      await ouvrirM14(t, m, ecran, role: 'comptable');
      expect(find.text('À scanner'), findsWidgets);
      await toucherM14(t, find.byTooltip('Consulter').first);
      // Le tiroir glisse depuis la droite : on le laisse s'ouvrir.
      await t.pump(const Duration(seconds: 1));
      expect(find.byKey(const Key('panneau-scan')), findsOneWidget);
      await toucherM14(t, find.widgetWithText(BoutonSigh, 'Déposer un scan'));
      for (var i = 0; i < 4; i++) {
        await t.pump(const Duration(milliseconds: 150));
      }
      final f = m.collection(colDocumentsComptables).parId('DCN00007')!;
      expect(docNumerise(f), isTrue);
      final nom = '${docScan(f)!['nomNormalise']}';
      expect(nom, '2026-10-28_COMPTA_facture-fournisseur_007.png');
      expect(docNomNormaliseValide(nom), isTrue, reason: 'la mère accepte ce nom');
      expect(File('${stock.dossier}/$nom').existsSync(), isTrue);
      expect(f.containsKey('donnees'), isFalse, reason: 'aucun octet de fichier dans la fiche');
      expect(m.collection('audit').toutes.any((a) => a['action'] == 'Dépôt d’un scan' && a['module'] == 'M12'), isTrue);
      expect(find.byKey(const Key('visionneuse:vue')), findsOneWidget, reason: 'aperçu de l’image');
    });

    casM14('archivage : le motif est exigé, journalisé sous M12 ; la fiche reste (onglet Archivés), jamais supprimée', (t) async {
      final m = jeu();
      m.collection(colDocumentsComptables).inserer(piece('DCN00001'), prefixe: 'DCN');
      await ouvrirM14(t, m, ecran, role: 'da');
      await toucherM14(t, find.byTooltip('Archiver').first);
      await t.tap(find.widgetWithText(BoutonSigh, 'Archiver').last);
      await t.pump(const Duration(milliseconds: 400));
      expect(m.collection(colDocumentsComptables).archivees, isEmpty, reason: 'sans motif, rien n’est archivé');
      await t.enterText(find.byType(TextField).last, 'Doublon du relevé d’octobre');
      await t.pump();
      await t.tap(find.widgetWithText(BoutonSigh, 'Archiver').last);
      await t.pump(const Duration(milliseconds: 400));
      expect(m.collection(colDocumentsComptables).archivees.length, 1);
      expect(m.collection(colDocumentsComptables).toutes.length, 1, reason: 'RG-14 : rien n’est supprimé');
      final motif = m.collection('audit').toutes.firstWhere((a) => a['action'] == 'Motif d’archivage');
      expect(motif['module'], 'M12');
      expect(jsonEncode(motif), contains('Doublon du relevé d’octobre'));
    });

    for (final role in ['responsable_assurance', 'aide_comptable']) {
      casM14('« aucune restriction » : $role enregistre ET archive (commande présente, archivage effectif, journalisé)', (t) async {
        final m = jeu();
        m.collection(colDocumentsComptables).inserer(piece('DCN00001'), prefixe: 'DCN');
        await ouvrirM14(t, m, ecran, role: role);
        expect(find.byKey(const Key('dcn:gerer-types')), findsOneWidget, reason: 'écriture');
        expect(find.byTooltip('Archiver'), findsWidgets, reason: 'archivage : commande présente');
        await toucherM14(t, find.byTooltip('Archiver').first);
        await t.enterText(find.byType(TextField).last, 'Pièce saisie en double');
        await t.pump();
        await t.tap(find.widgetWithText(BoutonSigh, 'Archiver').last);
        await t.pump(const Duration(milliseconds: 400));
        expect(m.collection(colDocumentsComptables).archivees.length, 1, reason: role);
        expect(m.collection('audit').toutes.any((a) => a['action'] == 'Motif d’archivage'), isTrue);
      });
    }

    casM14('la Direction / Gérance LIT le registre : ni écriture ni archivage (commandes absentes)', (t) async {
      final m = jeu();
      m.collection(colDocumentsComptables).inserer(piece('DCN00001'), prefixe: 'DCN');
      await ouvrirM14(t, m, ecran, role: 'direction');
      expect(find.textContaining('FAC-778'), findsWidgets, reason: 'la pièce se lit');
      expect(find.byTooltip('Archiver'), findsNothing);
      expect(find.byKey(const Key('dcn:gerer-types')), findsNothing);
    });

    casM14('types de document : la liste est celle de la clinique — un ajout se propose, un doublon est refusé en le nommant, un type archivé disparaît', (t) async {
      final m = jeu();
      await ouvrirM14(t, m, ecran, role: 'comptable');
      expect(typesDocumentsComptables(m), containsAll(['Facture fournisseur', 'Chèque', 'Bordereau d’assurance']));
      await toucherM14(t, find.byKey(const Key('dcn:gerer-types')));
      await t.enterText(find.byKey(const Key('dcn:type:saisie')), 'note de frais');
      await toucherM14(t, find.byKey(const Key('dcn:type:ajouter')));
      expect(typesDocumentsComptables(m), contains('Note de frais'));
      await t.enterText(find.byKey(const Key('dcn:type:saisie')), 'Chèque');
      await toucherM14(t, find.byKey(const Key('dcn:type:ajouter')));
      expect(find.textContaining('ELEMENT_DOUBLON'), findsOneWidget);
      await toucherM14(t, find.descendant(of: find.byKey(const Key('dcn:type:Chèque')), matching: find.byTooltip('Archiver ce type')));
      expect(typesDocumentsComptables(m), isNot(contains('Chèque')));
      expect(m.collection('elementsReference').toutes.where((f) => f['liste'] == refListeTypesDocumentsComptables && f['statut'] == 'archive'), hasLength(1),
          reason: 'archivé, jamais supprimé');
    });
  });

  test('service : un document comptable se dépose avec les règles du dossier patient, sans zone sensible ni patient', () async {
    final m = Magasin({'audit': const [], 'reglages': const [], 'fichiers': const [], colDocumentsComptables: [piece('F2-DCN00012', type: 'Relevé bancaire')]}, 'POSTE');
    // Le poste qui dépose écrit son étiquette dans le nom : deux postes hors ligne ne prennent jamais le même nom chez la mère.
    m.etiquettePoste = 'F2';
    final s = brancher(m);
    final r = await s.deposer(famille: docFamilleComptable, ficheId: 'F2-DCN00012', nomOrigine: 'releve.png', octets: png);
    expect(r.scan['nomNormalise'], '2026-10-28_COMPTA-F2_releve-bancaire_012.png');
    expect(docNomNormaliseValide('${r.scan['nomNormalise']}'), isTrue);
    expect(docReglesDe(docFamilleComptable), docFamillePatient);
    expect(m.collection('fichiers').parId(docSha256(png))?['familles'], [docFamilleComptable]);
  });
}
