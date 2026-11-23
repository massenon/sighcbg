import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

/// BB 1-3 (Direction, 23/11/2026) : la mère numérote aussi les commandes par le service. Le rang définitif est unique par construction : au-dessus du plus grand rang définitif écrit, jamais un provisoire.
void main() {
  test('une référence provisoire se reconnaît (année de la pièce) ; une définitive non', () {
    expect(commandeReferenceProvisoire('BC-2026-PROV-K3F9'), isTrue);
    expect(commandeAnneeProvisoire('BC-2026-PROV-K3F9'), 2026);
    expect(commandeReferenceProvisoire('BC-2026-0012'), isFalse);
    expect(commandeAnneeProvisoire('BC-2026-0012'), isNull);
    expect(commandeReferenceProvisoire(null), isFalse);
  });

  test('le rang minimal suit le plus grand rang définitif de l\'année (les provisoires et les autres années ne comptent pas) ; le format est celui de la série', () {
    final refs = ['BC-2026-0003', 'BC-2026-0011', 'BC-2026-PROV-AAA', 'BC-2025-0099'];
    expect(commandeRangMinimalDefinitif(2026, refs), 12);
    expect(commandeRangMinimalDefinitif(2027, refs), 1);
    expect(commandeReferenceDefinitive(2026, 12), 'BC-2026-0012');
  });
}
