// ÉCARTS RELEVÉS PAR LES MANUELS (09/12/2026, point G, deuxième part) : un contrôle qualité rejeté bloque la validation des résultats de sa série ; historique des
// réouvertures d'un mois clos, affiché et imprimable ; « Télécharger à nouveau » un export comptable est journalisé (RG-12) ; « Retirer du stock » sur plusieurs lots
// rappelés ; signer un ancien compte rendu d'imagerie rendu sans signature.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/core/config_poste.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/donnees/session_caisse_poste.dart';
import 'package:sigh_poste/impression/apercu.dart';
import 'package:sigh_poste/impression/piece.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/main.dart';
import 'package:sigh_poste/modules/m5/labo_cq_soustraitance_ecrans.dart' show refusCqSeriePatient, colControlesQualite;
import 'package:sigh_poste/shell/contexte_ecran.dart';

import 'aide_polices.dart';

final nav = DonneesNavigation.depuisDossier();
final maintenant = DateTime(2026, 12, 8, 10);

Future<void> ouvrir(WidgetTester t, Magasin m, String ecran, String role) async {
  t.view.physicalSize = const Size(1800, 1400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  await t.pumpWidget(SighPoste(
      key: UniqueKey(), donnees: nav, config: ConfigPoste(mode: ModePoste.fileul, role: role), ecranInitial: ecran, magasin: m, horloge: () => maintenant));
  for (var i = 0; i < 5; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Finder cle(String k) => find.byKey(Key(k));
Magasin jeu() => Magasin.depuisDossier(Magasin.collectionsDuJeu);
Iterable<Map<String, Object?>> journal(Magasin m, String action) => m.collection('audit').toutes.where((x) => x['action'] == action);

void main() {
  setUpAll(() => SessionCaissePoste.desactiveEnEssai = true);
  setUpAll(chargerPolices);
  setUp(() => ImpressionPoste.enregistrer = (pdf, nom) async => '/faux/$nom.pdf');
  tearDown(() {
    ToastsSigh.viderPourTests();
    temoinApercu = null;
  });

  test('contrôle qualité REJETÉ : la validation des résultats patients de sa série est refusée (refus nommé), levée par un contrôle accepté', () {
    final m = Magasin(const {}, 'POSTE');
    final c = ContexteEcran(
        ecranId: 'm5-resultats', role: 'laborantin', droit: const Droit(voir: true, editer: true, annuler: true), magasin: m, aller: (_) {}, child: const SizedBox());
    final col = m.collection(colControlesQualite);
    col.inserer({'id': 'Q1', 'automate': 'Automate Essai', 'analyseCode': 'GLY', 'analyse': 'Glycémie essai', 'niveau': 'Normal', 'lot': 'L1', 'decision': 'rejete', 'dateHeure': '2026-12-08T08:00:00'});
    final r = {'id': 'D1', 'analyseCode': 'GLY'};
    final refus = refusCqSeriePatient(c, r);
    expect(refus?.code, 'CQ_SERIE_REJETEE');
    expect(refus!.geste, isNotEmpty);
    expect(refusCqSeriePatient(c, {'id': 'D2', 'analyseCode': 'CRE'}), isNull, reason: 'une autre analyse n’est pas concernée');
    expect(refusCqSeriePatient(c, {'id': 'D3'}, codeSaisie: 'GLY')?.code, 'CQ_SERIE_REJETEE', reason: 'le code de saisie suffit');
    col.inserer({'id': 'Q2', 'automate': 'Automate Essai', 'analyseCode': 'GLY', 'niveau': 'Normal', 'lot': 'L1', 'decision': 'accepte', 'dateHeure': '2026-12-08T09:00:00'});
    expect(refusCqSeriePatient(c, r), isNull, reason: 'un nouveau contrôle accepté lève le blocage');
    // Les deux validations (technique et biologique) passent par ce refus.
    final src = File('lib/modules/m5/res_resultats.dart').readAsStringSync();
    expect(RegExp(r'refusCqSeriePatient\(').allMatches(src).length, 2);
  });

  testWidgets('Clôture mensuelle : l’historique des réouvertures (motif, qui, quand) affiché au détail et imprimable', (t) async {
    final m = jeu();
    m.collection('cloturesMensuelles').inserer({
      'id': 'CLM1', 'mois': '2026-09', 'etat': 'clos', 'clotureLe': '2026-10-05T08:00:00', 'cloturePar': 'Agent Essai',
      'historique': [
        {'geste': 'cloture', 'le': '2026-10-02T08:00:00', 'par': 'Agent Essai'},
        {'geste': 'reouverture', 'motif': 'Facture oubliée essai', 'le': '2026-10-03T08:00:00', 'par': 'Comptable Essai'},
        {'geste': 'cloture', 'le': '2026-10-05T08:00:00', 'par': 'Agent Essai'},
      ]
    });
    await ouvrir(t, m, 'm12-cloture-mensuelle', 'comptable');
    expect(cle('clm:reouvertures:2026-09'), findsOneWidget);
    expect(cle('clm:reouvertures:2026-10'), findsNothing, reason: 'aucun mois rouvert : pas de commande');
    await t.tap(cle('clm:voir:2026-09'));
    await t.pump(const Duration(milliseconds: 400));
    expect(find.textContaining('Facture oubliée essai'), findsWidgets);
    expect(find.textContaining('Comptable Essai'), findsWidgets);
    await ouvrir(t, m, 'm12-cloture-mensuelle', 'comptable');
    PieceA4? piece;
    temoinApercu = (p) => piece = p;
    await t.tap(cle('clm:reouvertures:2026-09'));
    await t.pump(const Duration(milliseconds: 400));
    expect(piece, isNotNull, reason: 'l’historique s’imprime');
    expect(piece!.titre, 'Historique des réouvertures');
  });

  testWidgets('Export comptable : « Télécharger à nouveau » est journalisé (RG-12) et gardé sur la fiche de l’export', (t) async {
    final avant = ImpressionPoste.enregistrerTexte;
    ImpressionPoste.enregistrerTexte = (contenu, nom) async => '/faux/$nom';
    addTearDown(() => ImpressionPoste.enregistrerTexte = avant);
    final m = jeu();
    m.collection('exportsComptables').inserer({'id': 'X1', 'dateHeure': '2026-12-01T08:00:00', 'du': '2026-11-01', 'au': '2026-11-30', 'journal': '', 'format': 'fec', 'lignes': 3, 'par': 'Exporteur Essai'});
    await ouvrir(t, m, 'm12-export-comptable', 'comptable');
    await t.tap(cle('exc:retelecharger:X1'));
    await t.pump(const Duration(milliseconds: 400));
    expect(journal(m, 'Export comptable téléchargé à nouveau').length, 1);
    final f = m.collection('exportsComptables').parId('X1')!;
    expect((f['retelechargements'] as List).length, 1);
    expect(((f['retelechargements'] as List).single as Map)['par'], isNotEmpty, reason: 'aucune action anonyme');
    await t.pump(const Duration(seconds: 15));
  });

  testWidgets('Rappels de lots : « Retirer du stock » sur PLUSIEURS lots cochés, un retour préparé et journalisé par lot', (t) async {
    final m = jeu();
    final p = m.collection('produits').actives.first;
    final f = m.collection('fournisseurs').actives.first;
    final code = '${f['code'] ?? f['id']}';
    for (final (id, n) in [('LXA', 'ESSAI-RAL-A'), ('LXB', 'ESSAI-RAL-B')]) {
      m.collection('lots').inserer({'id': id, 'produitId': p['id'], 'numeroLot': n, 'quantiteRestante': 4, 'bloque': true, 'fournisseur': code, 'peremption': '2027-12-31'});
    }
    m.collection('rappelsLots').inserer({
      'id': 'A1', 'numero': 'RAL-ESSAI-1', 'produitId': p['id'], 'produit': 'Article essai', 'lots': ['ESSAI-RAL-A', 'ESSAI-RAL-B'], 'source': 'fabricant', 'motif': 'Défaut essai',
      'dateRappel': '2026-12-07'
    });
    await ouvrir(t, m, 'm6-rappels-lots', 'stock');
    await t.tap(cle('ral:retirer:A1'));
    await t.pump(const Duration(milliseconds: 400));
    expect(find.textContaining('Retirer les lots cochés'), findsWidgets, reason: 'plusieurs lots : la fenêtre de sélection s’ouvre');
    await t.tap(find.text('Retirer les lots cochés').last);
    await t.pump(const Duration(milliseconds: 400));
    final retours = m.collection('retoursFournisseurs').actives.where((x) => x['rappelId'] == 'A1').toList();
    expect({for (final r in retours) r['lotId']}, {'LXA', 'LXB'});
    expect(journal(m, 'Retrait d’un lot rappelé (retour préparé)').length, 2);
    expect(m.collection('rappelsLots').parId('A1')!['retireLe'], isNotNull, reason: 'tous les lots ont leur retour : le rappel est retiré');
    expect(m.collection('lots').parId('LXA')!['quantiteRestante'], 4, reason: 'rien ne sort du stock avant « Expédier »');
    await t.pump(const Duration(seconds: 15));
  });

  testWidgets('Comptes rendus d’imagerie : un ancien compte rendu RENDU sans signature se signe après coup (radiologue), journalisé', (t) async {
    final m = jeu();
    m.collection('resultatsImagerie').inserer({
      'id': 'R9', 'reference': 'CR-ESSAI-9', 'examen': 'Examen essai', 'patient': 'Image Essai', 'patientCode': 'I/009/26', 'conclusion': 'Normal', 'statut': 'rendu',
      'date': '2026-11-08T08:00:00', 'realisateur': 'Radiologue Essai'
    });
    await ouvrir(t, m, 'm2-comptes-rendus-imagerie', 'echographiste');
    expect(cle('crimg:signer:R9'), findsNothing, reason: 'geste réservé du radiologue');
    await ouvrir(t, m, 'm2-comptes-rendus-imagerie', 'responsable_radiologie');
    expect(cle('crimg:signer:R9'), findsOneWidget);
    await t.tap(cle('crimg:signer:R9'));
    await t.pump(const Duration(milliseconds: 300));
    await t.tap(find.text('Signer').last);
    await t.pump(const Duration(milliseconds: 300));
    expect(m.collection('resultatsImagerie').parId('R9')!['signeLe'], isNotNull);
    expect(journal(m, 'Signature d’un compte rendu rendu sans signature (régularisation)').length, 1);
    await t.pump(const Duration(seconds: 15));
  });
}
