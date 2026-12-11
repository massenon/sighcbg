import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/core/config_poste.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/kit/suppression_definitive.dart';
import 'package:sigh_poste/main.dart';

import 'aide_polices.dart';

/// LA SUPPRESSION DÉFINITIVE D'UNE FICHE ARCHIVÉE (Direction, 29/11/2026) : l'option de l'onglet « Archivés » : administrateur seul, motif obligatoire, sauvegarde chiffrée avant, refus d'une fiche encore
/// utilisée, pierre tombale qui voyage (toutes les données effacées) et que plus rien ne voit.
final donnees = DonneesNavigation.depuisDossier();

Map<String, Object?> patient(String id, {String statut = 'actif'}) => {'id': id, 'code': 'CBG/$id/26', 'nom': 'NOM$id', 'prenom': 'Prenom$id', 'sexe': 'F', 'statut': statut, 'telephone': '97000000'};

Magasin magasin({List<Map<String, Object?>> consultations = const []}) => Magasin({
      'patients': [patient('P1', statut: 'archive'), patient('P2'), patient('P3', statut: 'archive')],
      'consultations': consultations,
      collectionLots: const [],
      'audit': const [],
    });

Future<void> ouvrir(WidgetTester t, Magasin m, {required String role}) async {
  t.view.physicalSize = const Size(1600, 1400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  await t.pumpWidget(SighPoste(
      key: UniqueKey(),
      donnees: donnees,
      config: ConfigPoste(mode: ModePoste.fileul, role: role),
      ecranInitial: 'm1-patients',
      magasin: m,
      horloge: () => DateTime(2026, 11, 29)));
  for (var i = 0; i < 4; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
  await t.tap(find.textContaining('Archivés').first);
  await t.pump(const Duration(milliseconds: 300));
}

void main() {
  setUpAll(chargerPolices);
  tearDown(() => sauvegardeAvantSuppressionInjectee = null);

  test('la pierre tombale : données effacées, identité gardée, invisible partout, visible de la synchronisation', () {
    final m = magasin();
    final col = m.collection('patients');
    final n = col.supprimerDefinitivement(['P1', 'P2'], motif: ' doublon saisi par erreur ', par: 'Admin', quand: DateTime.utc(2026, 11, 29, 10));
    expect(n, 1, reason: 'seule la fiche archivée (P1) est supprimée : P2 est active, elle est ignorée');
    expect(col.actives.map((f) => f['id']), ['P2']);
    expect(col.archivees.map((f) => f['id']), ['P3']);
    expect(col.toutes.map((f) => f['id']), ['P2', 'P3']);
    expect(col.parId('P1'), isNull);
    final tombale = col.toutesAvecSupprimees.firstWhere((f) => f['id'] == 'P1');
    expect(tombale['statut'], 'supprime');
    expect(tombale['_motifSuppression'], 'doublon saisi par erreur');
    expect(tombale['_supprimePar'], 'Admin');
    // Chaque donnée est mise à null (et non retirée) : la fusion champ par champ l'efface chez les autres postes.
    expect(tombale['nom'], isNull);
    expect(tombale.containsKey('nom'), isTrue);
    expect(tombale['telephone'], isNull);
    expect(CollectionMagasin.estSupprimee(tombale), isTrue);
    // Une seconde suppression de la même fiche ne fait rien.
    expect(col.supprimerDefinitivement(['P1'], motif: 'x', par: 'Admin', quand: DateTime.utc(2026, 11, 30)), 0);
  });

  test('qui utilise la fiche : un champ d’une autre collection qui porte son identifiant', () {
    final m = magasin(consultations: [
      {'id': 'C1', 'patientId': 'P1', 'statut': 'actif'},
      {'id': 'C2', 'fichesIds': ['P1', 'X'], 'statut': 'archive'},
      {'id': 'C3', 'patientId': 'P3', 'statut': 'actif'},
    ]);
    final usages = usagesDeLaFiche(m, 'patients', m.collection('patients').parId('P1')!);
    expect(usages, {'consultations': 2});
    expect(usagesDeLaFiche(m, 'patients', m.collection('patients').parId('P2')!), isEmpty);
  });

  testWidgets('l’administrateur supprime une fiche archivée : motif exigé, sauvegarde faite avant, la fiche disparaît des archives', (t) async {
    final m = magasin();
    final ordre = <String>[];
    sauvegardeAvantSuppressionInjectee = (_) async {
      ordre.add('sauvegarde (patients encore présents : ${m.collection('patients').archivees.length})');
      return 'C:/donnees/sauvegardes-avant-suppression/sigh-avant-suppression-essai.sghx';
    };
    await ouvrir(t, m, role: 'admin');
    expect(find.byKey(const Key('archives:suppression-definitive')), findsNWidgets(2), reason: 'une icône par fiche archivée');
    await t.tap(find.byKey(const Key('archives:suppression-definitive')).first);
    await t.pump(const Duration(milliseconds: 400));
    // L'avertissement est dit, l'action est dite irréversible.
    expect(find.textContaining('DÉFINITIVE et IRRÉVERSIBLE'), findsOneWidget);
    // Sans motif : refusé, rien n'est supprimé, la sauvegarde n'est pas écrite.
    await t.tap(find.text('Supprimer définitivement').last);
    await t.pump(const Duration(milliseconds: 400));
    expect(m.collection('patients').archivees.length, 2);
    expect(ordre, isEmpty);
    // Avec un motif : la sauvegarde est écrite AVANT, puis la fiche est supprimée.
    await t.pump(const Duration(milliseconds: 400));
    if (find.byType(TextField).evaluate().isEmpty) {
      await t.tap(find.byKey(const Key('archives:suppression-definitive')).first);
      await t.pump(const Duration(milliseconds: 400));
    }
    await t.enterText(find.byType(TextField).last, 'doublon');
    await t.tap(find.text('Supprimer définitivement').last);
    await t.pump(const Duration(milliseconds: 600));
    expect(ordre, ['sauvegarde (patients encore présents : 2)']);
    expect(m.collection('patients').archivees.length, 1);
    expect(m.collection('patients').toutesAvecSupprimees.where((f) => f['statut'] == 'supprime').length, 1);
    final journal = m.collection('audit').toutes.map((e) => '${e['action']}').toList();
    expect(journal, contains('Suppression définitive'));
    expect(journal, contains('Suppression définitive (sauvegarde)'));
    await t.pump(const Duration(seconds: 6));
  });

  testWidgets('une fiche encore utilisée ne se supprime pas ; sans sauvegarde, rien n’est supprimé', (t) async {
    final m = magasin(consultations: [
      {'id': 'C1', 'patientId': 'P1', 'statut': 'actif'}
    ]);
    sauvegardeAvantSuppressionInjectee = (_) async => throw StateError('disque plein');
    await ouvrir(t, m, role: 'admin');
    await t.tap(find.byKey(const Key('archives:suppression-definitive')).first);
    await t.pump(const Duration(milliseconds: 600));
    expect(find.textContaining('est encore utilisée par'), findsOneWidget);
    expect(find.textContaining('DÉFINITIVE et IRRÉVERSIBLE'), findsNothing, reason: 'le refus vient AVANT la fenêtre de confirmation');
    expect(m.collection('patients').archivees.length, 2);
    await t.pump(const Duration(seconds: 6));
  });

  testWidgets('sans le droit de l’administrateur, la commande est absente (jamais grisée)', (t) async {
    final m = magasin();
    await ouvrir(t, m, role: 'reception');
    expect(find.byKey(const Key('archives:suppression-definitive')), findsNothing);
    expect(find.byKey(const Key('archives:suppression-definitive-groupe')), findsNothing);
    expect(find.text('Suppression définitive'), findsNothing);
  });
}
