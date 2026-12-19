import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// L (Direction, 23/11/2026) : la mention « Non porté au poste » est RETIRÉE de l'accueil des jeux d'import : le portage est fait, tous les jeux sont supportés. Aucun texte ne la remet.
void main() {
  test('aucune source du poste ni du domaine ne porte la mention « Non porté au poste »', () {
    final trouves = <String>[];
    for (final racine in ['lib', '../../packages/domaine/lib']) {
      for (final f in Directory(racine).listSync(recursive: true).whereType<File>()) {
        if (f.path.endsWith('.dart') && f.readAsStringSync().toLowerCase().contains('non porté au poste')) trouves.add(f.path);
      }
    }
    expect(trouves, isEmpty);
  });
}
