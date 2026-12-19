import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';

/// Les écrans qu'un rôle voit au ruban (domaine, méga-menu, menu). Sur demande : `SIGH_ROLE=medecin SIGH_SORTIE=fichier flutter test tool/ruban_role_test.dart`.
void main() {
  test('ruban d\'un rôle', skip: Platform.environment['SIGH_ROLE'] == null, () {
    final role = Platform.environment['SIGH_ROLE']!;
    final d = DonneesNavigation.depuisDossier();
    final ruban = d.manifeste.ruban(d.matrice, role, estMere: false);
    final b = StringBuffer();
    for (final dom in ruban) {
      b.writeln('## ${dom.nom} (${dom.nombreEcrans})');
      for (final r in dom.rangees) {
        b.writeln('  ${r.label} [${r.code}]');
        for (final e in r.ecrans) {
          b.writeln('    - ${e.id} : ${e.label}');
        }
      }
    }
    File(Platform.environment['SIGH_SORTIE'] ?? 'ruban.txt').writeAsStringSync(b.toString());
  });
}
