// Coordonnées de l'éditeur et de la maîtrise d'œuvre à la page « Paramètres » (décision de la Direction du 25/11/2026) : lues de la graine du build
// (`--dart-define-from-file`, hors dépôt), jamais écrites dans le code. Graine FICTIVE uniquement (le dépôt est public).
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_mobile/core/editeur.dart';
import 'package:sigh_mobile/moteur/moteur_mobile.dart';
import 'package:sigh_mobile/ui/reglages.dart';

import 'aide_suite.dart';

final graineFictive = jsonEncode({
  'editeur': {'titre': 'ÉDITEUR', 'nom': 'Éditeur FICTIF', 'fonction': 'Fonction fictive', 'telephones': ['+000 00 00 00 00'], 'courriels': ['fictif@exemple.invalid']},
  'editeurAdditionnel': {'titre': 'ÉDITEUR (avec)', 'nom': 'Second FICTIF'},
  'maitriseOeuvre': {'titre': 'MAÎTRISE D’ŒUVRE', 'nom': 'Structure FICTIVE', 'description': 'Description fictive', 'projet': 'Projet fictif'},
});

Future<void> monter(WidgetTester t, String graine) async {
  t.view.physicalSize = const Size(800, 3200);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final m = FauxMoteurSuite(fonction: 'infirmier')..profil = ProfilMobile.soignant;
  await t.pumpWidget(MaterialApp(home: EcranReglages(moteur: m, profil: 'soignant', agent: 'agent', verrouillageActif: true, graineEditeur: graine)));
  await t.pumpAndSettle();
}

void main() {
  test('la graine se lit en trois blocs, dans l’ordre de la page de garde', () {
    final b = blocsEditeur(graineFictive);
    expect(b.map((x) => x.titre), ['ÉDITEUR', 'ÉDITEUR (avec)', 'MAÎTRISE D’ŒUVRE']);
    expect(b[0].lignes, ['Éditeur FICTIF', 'Fonction fictive', '+000 00 00 00 00', 'fictif@exemple.invalid']);
    expect(b[2].lignes, ['Structure FICTIVE', 'Description fictive', 'Projet fictif']);
  });

  test('graine absente, illisible ou sans nom : aucun bloc', () {
    expect(blocsEditeur(''), isEmpty);
    expect(blocsEditeur('{pas du json'), isEmpty);
    expect(blocsEditeur('[]'), isEmpty);
    expect(blocsEditeur(jsonEncode({'editeur': {'nom': '  '}})), isEmpty);
  });

  test('aucune graine dans le build de test : le code ne porte aucune valeur', () {
    expect(graineEditeurBuild, isEmpty);
    expect(Directory('assets').listSync(recursive: true).whereType<File>().where((f) => f.path.contains('editeur')), isEmpty);
  });

  testWidgets('Paramètres : sans graine, « Non renseigné »', (t) async {
    await monter(t, '');
    expect(find.text('Éditeur du logiciel'), findsOneWidget);
    expect(find.byKey(const Key('reglages-editeur-vide')), findsOneWidget);
    expect(find.text('Non renseigné'), findsOneWidget);
  });

  testWidgets('Paramètres : avec une graine fictive, l’éditeur et la maîtrise d’œuvre', (t) async {
    await monter(t, graineFictive);
    expect(find.text('Non renseigné'), findsNothing);
    for (final s in ['Éditeur FICTIF', 'Fonction fictive', '+000 00 00 00 00', 'fictif@exemple.invalid', 'Second FICTIF', 'MAÎTRISE D’ŒUVRE', 'Structure FICTIVE', 'Description fictive', 'Projet fictif']) {
      expect(find.text(s), findsOneWidget, reason: s);
    }
  });
}
