import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_poste/core/config_poste.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/main.dart';

import 'fuseau_aide.dart';

/// Vague 2 de l'administration, de la GED et des rapports (Direction, 06/12/2026, S19) : les gestes nouveaux des écrans, joués comme l'agent les joue.
typedef M = Map<String, Object?>;
M obj(Object? o) => (o as Map).cast<String, Object?>();
List<M> jeu(String nom) => [for (final x in jsonDecode(File('test/fixtures/jeu_reference/$nom.json').readAsStringSync()) as List) obj(x)];

final donnees = DonneesNavigation.depuisDossier();
final auj = instantMaquette(2026, 10, 30, 10);

Magasin poste(Map<String, List<M>> collections) => Magasin({
      'audit': const [],
      'personnel': jeu('personnel'),
      'patients': jeu('patients'),
      for (final e in collections.entries) e.key: [for (final x in e.value) {...x}],
    }, 'POSTE');

Future<void> ouvrir(WidgetTester t, Magasin m, String ecran, {String role = 'admin'}) async {
  t.view.physicalSize = const Size(2800, 1400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  await t.pumpWidget(SighPoste(
      key: UniqueKey(), donnees: donnees, config: ConfigPoste(mode: ModePoste.fileul, role: role), ecranInitial: ecran, magasin: m, horloge: () => auj));
  for (var i = 0; i < 4; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Future<void> cliquer(WidgetTester t, Finder f) async {
  await t.ensureVisible(f.first);
  await t.pump();
  await t.tap(f.first);
  await t.pump(const Duration(milliseconds: 400));
}

void poser(WidgetTester t, Map<String, Object?> saisie) {
  final ctl = t.widget<FormulaireSigh>(find.byType(FormulaireSigh).last).controleur;
  for (final e in saisie.entries) {
    ctl.poser(e.key, e.value is bool ? e.value : '${e.value}');
  }
}

void main() {
  tearDown(ToastsSigh.viderPourTests);
  final patient = jeu('patients').first;

  testWidgets('notes de service : la Direction signe et publie, le personnel est notifié, l’agent accuse lecture', (t) async {
    final m = poste({
      'notesService': [
        {'id': 'NDS1', 'statut': 'actif', 'reference': 'NS-2026-001', 'objet': 'Horaires des gardes', 'texte': 'Texte de la note', 'statutNote': 'soumise'}
      ],
      'notifications': [],
    });
    await ouvrir(t, m, 'm13-notes-service');
    expect(find.text('Registre des notes de service'), findsOneWidget);
    expect(find.byTooltip('Modifier'), findsNothing, reason: 'une note soumise ne se modifie pas');
    await cliquer(t, find.byTooltip('Signer et publier'));
    expect(m.collection('notesService').parId('NDS1')!['statutNote'], 'publiee');
    expect(m.collection('notifications').actives.where((n) => n['type'] == 'note_service'), hasLength(1));
    await cliquer(t, find.byTooltip('Accuser lecture'));
    expect(m.collection('notesService').parId('NDS1')!['accuses'], hasLength(1));
    expect(find.byTooltip('Accuser lecture'), findsNothing, reason: 'un accusé de lecture, une fois');
    await t.pump(const Duration(seconds: 10));
  });

  testWidgets('note de service : le texte est un document mis en forme ; un ancien texte brut s’ouvre sans perte et se réécrit en Delta', (t) async {
    final m = poste({
      'notesService': [
        {'id': 'NDS3', 'statut': 'actif', 'reference': 'NS-2026-003', 'objet': 'Accueil', 'texte': 'Première ligne\nSeconde ligne', 'statutNote': 'brouillon'}
      ],
    });
    await ouvrir(t, m, 'm13-notes-service');
    await cliquer(t, find.byTooltip('Modifier'));
    expect(find.byKey(const Key('kit:champ:texte:riche')), findsOneWidget, reason: 'le texte de la note passe à l’éditeur riche (08/12/2026)');
    await cliquer(t, find.widgetWithText(BoutonSigh, 'Enregistrer'));
    final n = m.collection('notesService').parId('NDS3')!;
    expect(n['texte'], 'Première ligne\nSeconde ligne', reason: 'le texte brut reste entier');
    expect('${n['texteRiche']}', contains('Seconde ligne'));
    await t.pump(const Duration(seconds: 10));
  });

  testWidgets('ambulance : clôture aux compteurs puis facturation par le moteur de la caisse (aucun montant saisi)', (t) async {
    final m = poste({
      'ambulance': [
        {'id': 'AMB1', 'statut': 'actif', 'reference': 'AM-2026-0001', 'dateHeure': '2026-10-30T08:00', 'patientCode': patient['code'], 'patientId': patient['id'], 'motif': 'Transfert', 'destination': 'Hôpital', 'etat': 'en_cours', 'kmDepart': 1000}
      ],
      'factures': [],
      'ecritures': [],
    });
    await ouvrir(t, m, 'm13-ambulance');
    expect(find.byTooltip('Facturer à la caisse'), findsNothing, reason: 'une mission non clôturée ne se facture pas');
    await cliquer(t, find.byTooltip('Clôturer la mission'));
    poser(t, {'kmDepart': 1000, 'kmRetour': 990});
    await cliquer(t, find.widgetWithText(BoutonSigh, 'Clôturer'));
    expect(m.collection('ambulance').parId('AMB1')!['etat'], 'en_cours', reason: 'compteur au retour inférieur : refus nommé');
    // Le compte rendu de mission est un document mis en forme (Direction, 08/12/2026) : le texte brut reste sous `compteRendu`, le Delta va sous `compteRenduRiche`.
    expect(find.byKey(const Key('kit:champ:compteRendu:riche')), findsOneWidget);
    poser(t, {'kmRetour': 1012, 'compteRendu': '[{"insert":"Trajet","attributes":{"bold":true}},{"insert":" sans incident\\n"}]'});
    await cliquer(t, find.widgetWithText(BoutonSigh, 'Clôturer'));
    final mission = m.collection('ambulance').parId('AMB1')!;
    expect(mission['etat'], 'terminee');
    expect(mission['kilometrage'], 12);
    expect(mission['compteRendu'], 'Trajet sans incident');
    expect('${mission['compteRenduRiche']}', contains('"bold":true'));
    await t.pump(const Duration(seconds: 10));
    await cliquer(t, find.byTooltip('Facturer à la caisse'));
    final f = m.collection('factures').actives.where((x) => x['missionAmbulanceId'] == 'AMB1').toList();
    expect(f, isNotEmpty, reason: 'la pièce naît au moteur unique, réglée ensuite à la caisse');
    expect(m.collection('ambulance').parId('AMB1')!['factureId'], f.first['id']);
    expect(m.collection('ambulance').parId('AMB1')!['tarif'], isNotNull);
    await t.pump(const Duration(seconds: 10));
  });

  testWidgets('archivage GED : durée « à valider » (aucune durée inventée), le versement verrouille', (t) async {
    final m = poste({
      'documents': [
        {'id': 'D1', 'statut': 'actif', 'reference': 'GED-0001', 'libelle': 'Contrat de maintenance', 'categorie': 'contrat', 'date': '2020-01-01', 'etatValidation': 'valide', 'conservation': 5}
      ],
    });
    await ouvrir(t, m, 'ged-archives');
    expect(find.textContaining('Durée de conservation à valider'), findsOneWidget);
    expect(find.text('Durée à valider'), findsWidgets);
    await cliquer(t, find.byTooltip('Verser aux archives (verrouillage définitif)'));
    await cliquer(t, find.widgetWithText(BoutonSigh, 'Verser et verrouiller'));
    expect(m.collection('documents').parId('D1')!['verseAuxArchives'], isTrue);
    expect(find.byTooltip('Modifier'), findsNothing, reason: 'un document versé est en lecture seule');
    await t.pump(const Duration(seconds: 10));
  });

  testWidgets('historique des éditions : le journal d’audit seul, sans ligne inventée', (t) async {
    final vide = poste({});
    await ouvrir(t, vide, 'rapports-historique');
    expect(find.textContaining('Aucune édition au journal'), findsOneWidget);
    final m = poste({});
    m.journaliser('Export', 'RAP', 'Document', 'DOC-1', null, {'titre': 'Rapport de gestion', 'format': 'PDF', 'role': 'admin'});
    await ouvrir(t, m, 'rapports-historique');
    expect(find.text('Rapport de gestion'), findsWidgets);
  });

  testWidgets('corbeille des décisions de la Direction : une note soumise se publie depuis les validations', (t) async {
    final m = poste({
      'notesService': [
        {'id': 'NDS2', 'statut': 'actif', 'reference': 'NS-2026-002', 'objet': 'Tenue de travail', 'texte': 'Texte', 'statutNote': 'soumise'}
      ],
    });
    await ouvrir(t, m, 'adm-validations');
    expect(find.text('Décisions de la Direction en attente'), findsOneWidget);
    await cliquer(t, find.byTooltip('Approuver'));
    expect(m.collection('notesService').parId('NDS2')!['statutNote'], 'publiee');
    await t.pump(const Duration(seconds: 10));
  });

  testWidgets('états de la Direction : synthèse N / N-1 et rapport de gestion', (t) async {
    final m = poste({'factures': jeu('factures'), 'produits': jeu('produits')});
    await ouvrir(t, m, 'rapports-direction');
    expect(find.textContaining('Synthèse de gestion'), findsOneWidget);
    expect(find.widgetWithText(BoutonSigh, 'Rapport de gestion (PDF)'), findsOneWidget);
  });

  testWidgets('courriers : un courrier médical rattaché au patient propose la lettre d’orientation et le bordereau', (t) async {
    final m = poste({
      'courriers': [
        {'id': 'C1', 'statut': 'actif', 'reference': 'ARR-2026-0001', 'sens': 'arrivee', 'date': '2026-10-01', 'correspondant': 'Centre de santé', 'objet': 'Résultats', 'nature': 'Lettre', 'traitement': 'en_attente', 'patientCode': patient['code']}
      ],
    });
    await ouvrir(t, m, 'm13-courriers');
    expect(find.text('Reçu'), findsWidgets);
    expect(find.byTooltip('Lettre d’orientation'), findsOneWidget);
    expect(find.byTooltip('Bordereau de transmission'), findsOneWidget);
    expect(find.byTooltip('Imputer'), findsOneWidget);
  });
}
