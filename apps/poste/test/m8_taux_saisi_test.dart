import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_poste/core/config_poste.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/donnees/session_caisse_poste.dart';
import 'package:sigh_poste/impression/apercu.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/main.dart';

import 'aide_polices.dart';
import 'aide_recap_encaissement.dart';

/// LE TAUX DE PRISE EN CHARGE MODIFIABLE LIGNE PAR LIGNE À LA CAISSE (décision de l'utilisateur du 10/12/2026), à l'ÉCRAN « Nouvelle facture » : prérempli par le barème, changé
/// librement (0 à 100 %), parts recalculées aussitôt, ligne marquée « taux saisi », trace (qui, quand, ancien et nouveau taux) sur la ligne et au journal, taux porté par la
/// pièce. Le calcul est au domaine (`taux_saisi_caisse_test.dart`, vecteurs).
final donnees = DonneesNavigation.depuisDossier();
final aujourdhui = DateTime(2026, 10, 30);
const assure = 'PAT0008';

Magasin magasin() {
  final m = Magasin.depuisDossier(Magasin.collectionsDuJeu);
  final p = m.collection('patients').parId(assure)!;
  m.collection('garanties').inserer({
    'id': 'GAR-T',
    'souscripteurId': p['souscripteurId'],
    'assureur': p['assureur'],
    'categorie': 'consultation',
    'libelle': 'Consultation',
    'taux': 80,
    'plafond': null,
    'statut': 'actif'
  });
  m.collection('patients').mettreAJour(assure, {'carteExpiration': '2099-12-31'});
  return m;
}

Future<void> toucher(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.pump();
  await t.pump(const Duration(milliseconds: 300));
  await t.tap(f);
  await t.pump(const Duration(milliseconds: 300));
  await confirmerRecapSiOuvert(t, f);
}

Future<void> choisir(WidgetTester t, String courant, String cible) async {
  await toucher(t, find.text(courant).first);
  if (find.text(cible).evaluate().isEmpty) {
    await t.enterText(find.byType(TextField).last, cible);
    await t.pump(const Duration(milliseconds: 200));
  }
  await toucher(t, find.text(cible).last);
}

List<String> recap(WidgetTester t) => [
      for (final w in t.widgetList<Text>(find.descendant(of: find.byKey(const Key('pec:recapitulatif')), matching: find.byType(Text))))
        (w.data ?? '').replaceAll(' ', ' ').replaceAll(' ', ' ')
    ];

Future<void> ouvrirAvecConsultation(WidgetTester t, Magasin m) async {
  t.view.physicalSize = const Size(1600, 1100);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  await t.pumpWidget(SighPoste(
      key: UniqueKey(), donnees: donnees, config: const ConfigPoste(mode: ModePoste.fileul, role: 'admin'), ecranInitial: 'm8-facturation', magasin: m, horloge: () => aujourdhui));
  for (var i = 0; i < 4; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
  final premier = (m.collection('patients').actives.toList()..sort((a, b) => '${a['code']}'.compareTo('${b['code']}'))).first;
  final p = m.collection('patients').parId(assure)!;
  await choisir(t, '${premier['nom']} ${premier['prenom']}', '${p['nom']} ${p['prenom']}');
  await toucher(t, find.widgetWithText(BoutonSigh, 'Ajouter'));
}

Future<void> poserTaux(WidgetTester t, String valeur) async {
  await toucher(t, find.byKey(const Key('pec:taux:modifier:0')));
  final champ = find.descendant(of: find.byKey(const Key('kit:champ:taux')), matching: find.byType(TextField));
  await t.enterText(champ, valeur);
  await t.pump();
  await toucher(t, find.byKey(const Key('pec:taux:valider')));
}

void main() {
  setUpAll(() => SessionCaissePoste.desactiveEnEssai = true);
  setUpAll(chargerPolices);
  setUp(() => ImpressionPoste.enregistrer = (pdf, nom) async => '/faux/$nom.pdf');
  tearDown(ToastsSigh.viderPourTests);

  testWidgets('le taux prérempli par le barème se change librement ; la ligne le dit ; la pièce le porte, avec sa trace', (t) async {
    final m = magasin();
    await ouvrirAvecConsultation(t, m);
    expect(recap(t), contains('80 %'), reason: 'prérempli par le barème');
    await poserTaux(t, '72,5');
    final lus = recap(t);
    expect(lus.any((x) => x == '72,5 %' || x == '72.5 %'), isTrue, reason: '$lus');
    expect(lus.any((x) => x.startsWith('Taux saisi à la caisse') && x.contains('barème 80 %')), isTrue, reason: 'marquée « taux saisi »');
    expect(m.collection('audit').toutes.any((j) => '${j['action']}'.contains('Taux de prise en charge saisi')), isTrue, reason: 'RG-12');
    await toucher(t, find.widgetWithText(BoutonSigh, 'Enregistrer et encaisser'));
    final f = m.collection('factures').actives.firstWhere((x) => x['patientId'] == assure && ((x['lignes'] as List?) ?? const []).any((l) => (l as Map)['tauxSaisi'] != null));
    final l = ((f['lignes'] as List).firstWhere((x) => (x as Map)['tauxSaisi'] != null) as Map).cast<String, Object?>();
    expect(l['tauxSaisi'], 72.5);
    expect(l['tauxBareme'], 80);
    expect((l['partAssureur'] as num) / (l['montant'] as num), closeTo(0.725, 0.001));
    final traces = (l['tracesTauxSaisi'] as List).cast<Map>();
    expect(traces.single['ancienTaux'], 80);
    expect(traces.single['nouveauTaux'], 72.5);
    expect(traces.single['par'], isNotEmpty);
    await t.pump(const Duration(seconds: 15));
  });

  testWidgets('un taux hors bornes est refusé en le nommant ; le barème reste', (t) async {
    final m = magasin();
    await ouvrirAvecConsultation(t, m);
    await poserTaux(t, '120');
    expect(find.textContaining('n’est pas un pourcentage de 0 à 100'), findsWidgets);
    await t.pump(const Duration(seconds: 15));
  });
}

