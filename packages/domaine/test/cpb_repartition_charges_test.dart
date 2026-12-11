// RÉPARTITION DES CHARGES FIXES ET VARIABLES (second graphique de l'écran « Seuil de rentabilité », demande du 10/12/2026). Vecteurs :
// test/vecteurs/cpb_repartition_charges.json. « Non calculable » n'est pas zéro : la fonction rend `null`, jamais une répartition vide.
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

import 'aide_vecteurs.dart';

void main() {
  final v = lireVecteurs('cpb_repartition_charges');
  for (final c in liste(v['cas'])) {
    test('${c['nom']}', () {
      final r = cpbRepartitionCharges(fixe: c['fixe']! as num, variable: c['variable']! as num);
      final a = c['attendu'] as Map?;
      if (a == null) {
        expect(r, isNull, reason: 'non calculable');
        return;
      }
      expect(r, isNotNull);
      expect(r!.fixe, (c['fixe']! as num).toDouble());
      expect(r.variable, (c['variable']! as num).toDouble());
      expect(r.total, closeTo((a['total']! as num).toDouble(), 1e-9));
      expect(r.partFixe, closeTo((a['partFixe']! as num).toDouble(), 1e-9));
      expect(r.partVariable, closeTo((a['partVariable']! as num).toDouble(), 1e-9));
    });
  }
}
