// LES FILTRES AVANCÉS DES ÉCRANS DE LA CAISSE (Direction, 08/12/2026) : « Factures », « Factures pro-forma », « Paiements », « Reliquats de factures » et
// « Remboursements & annulations » portent le bandeau de filtres du kit (période, patient, agent, mode, statut, assureur, service, fourchette de montant, et les axes
// propres à chaque écran) ; un filtre posé réduit les lignes du tableau.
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

final donnees = DonneesNavigation.depuisDossier();
final aujourdhui = DateTime(2026, 10, 30);
num n(Object? v) => v is num ? v : (num.tryParse('${v ?? ''}') ?? 0);

Future<void> ouvrir(WidgetTester t, Magasin m, String ecran, {String role = 'admin'}) async {
  t.view.physicalSize = const Size(1800, 1200);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  await t.pumpWidget(SighPoste(
      key: UniqueKey(), donnees: donnees, config: ConfigPoste(mode: ModePoste.fileul, role: role), ecranInitial: ecran, magasin: m, horloge: () => aujourdhui));
  for (var i = 0; i < 4; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

/// Les axes attendus sont présents dans le bandeau.
void axes(List<String> noms) {
  for (final x in noms) {
    expect(find.byKey(Key('kit:champ:$x')), findsWidgets, reason: 'axe « $x »');
  }
}

/// Saisit un montant minimum hors d'atteinte : la ligne [temoin], visible avant, disparaît.
Future<void> fourchetteVide(WidgetTester t, String temoin) async {
  expect(find.text(temoin), findsWidgets, reason: 'la ligne témoin est visible sans filtre');
  final champ = find.descendant(of: find.byKey(const Key('kit:champ:montantMin')), matching: find.byType(TextField));
  await t.ensureVisible(champ);
  await t.enterText(champ, '999999999');
  await t.pump(const Duration(milliseconds: 300));
  expect(find.text(temoin), findsNothing, reason: 'le filtre « montant minimum » retire la ligne');
}

Fiche plusRecente(Iterable<Fiche> fs) => (fs.toList()..sort((a, b) => '${b['date']}'.compareTo('${a['date']}'))).first;

void main() {
  setUpAll(() => SessionCaissePoste.desactiveEnEssai = true);
  setUpAll(chargerPolices);
  setUp(() => ImpressionPoste.enregistrer = (pdf, nom) async => '/faux/$nom.pdf');
  tearDown(ToastsSigh.viderPourTests);

  testWidgets('Factures : les axes du registre et la fourchette de montant ; le filtre réduit les lignes', (t) async {
    final m = Magasin.depuisDossier(Magasin.collectionsDuJeu);
    await ouvrir(t, m, 'm8-factures');
    axes(['periode', 'du', 'au', 'patient', 'assureur', 'statut', 'fiscal', 'mode', 'service', 'montantMin', 'montantMax']);
    await fourchetteVide(t, '${plusRecente(m.collection('factures').actives)['numero']}');
  });

  testWidgets('Factures pro-forma : patient, agent, assureur, conversion, montant ; le filtre réduit les lignes', (t) async {
    final m = Magasin.depuisDossier(Magasin.collectionsDuJeu);
    m.collection('factures').inserer({
      'id': 'PF-ESSAI',
      'numero': 'PRO-2026-09999',
      'proforma': true,
      'date': '2026-10-29',
      'patient': 'Patient Essai',
      'patientCode': 'ESSAI/1/26',
      'type': 'Consultation',
      'montantTTC': 5000,
      'montantHT': 5000,
      'partPatient': 5000,
      'reliquat': 0,
      'lignes': const [],
      'statut': 'actif',
    });
    await ouvrir(t, m, 'm8-proforma');
    axes(['periode', 'patient', 'converti', 'montantMin', 'montantMax']);
    await fourchetteVide(t, 'PRO-2026-09999');
  });

  testWidgets('Paiements : les axes du registre (mode des types en service, agent, statut) et la fourchette ; le filtre réduit les lignes', (t) async {
    final m = Magasin.depuisDossier(Magasin.collectionsDuJeu);
    await ouvrir(t, m, 'm8-paiements');
    axes(['periode', 'patient', 'statut', 'mode', 'montantMin', 'montantMax']);
    await fourchetteVide(t, '${plusRecente(m.collection('factures').actives.where((f) => n(f['reliquat']) > 0))['numero']}');
  });

  testWidgets('Reliquats : les axes du registre, l’échéance et la fourchette du reste dû ; le filtre réduit les lignes', (t) async {
    final m = Magasin.depuisDossier(Magasin.collectionsDuJeu);
    await ouvrir(t, m, 'm8-reliquats');
    axes(['periode', 'patient', 'statut', 'echeance', 'montantMin', 'montantMax']);
    final dues = m.collection('factures').actives.where((f) => n(f['reliquat']) > 0).toList()..sort((a, b) => n(b['reliquat']).compareTo(n(a['reliquat'])));
    await fourchetteVide(t, '${dues.first['numero']}');
  });

  testWidgets('Remboursements & annulations : agent, nature, motif, facture concernée, montant ; le filtre réduit les lignes', (t) async {
    final m = Magasin.depuisDossier(Magasin.collectionsDuJeu);
    final f = plusRecente(m.collection('factures').actives);
    m.collection('remboursements').inserer({
      'id': 'RBT-ESSAI',
      'reference': 'RB-ESSAI-0001',
      'date': '2026-10-29',
      'nature': 'Remboursement',
      'motifAvoir': 'remboursement',
      'montant': 1500,
      'motif': 'Trop-perçu rendu',
      'factureId': f['id'],
      'factureNumero': f['numero'],
      'patient': f['patient'],
      'patientCode': f['patientCode'],
      'autorisePar': 'Agent Essai',
      'statut': 'actif',
    });
    await ouvrir(t, m, 'm8-remboursements');
    axes(['periode', 'patient', 'agent', 'opNature', 'motifCas', 'motifTexte', 'montantMin', 'montantMax']);
    await fourchetteVide(t, 'RB-ESSAI-0001');
  });
}
