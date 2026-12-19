// RELECTURE DES MANUELS DU 09/12/2026 (point G) : une perte qui passe « À valider par la Direction » prévient la Direction par une notification ANONYME (le nombre seul) ;
// « Voir » ouvre les pertes filtrées sur « À valider par la Direction ». Vecteurs : test/vecteurs/perte_notification_0912.json.
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

import 'aide_vecteurs.dart';

void main() {
  final v = lireVecteurs('perte_notification_0912');
  for (final c in liste(v['cas'])) {
    group('${c['nom']}', () {
      final n = stkNotificationPerteDirection((c['perte']! as Map).cast<String, Object?>(), le: '${c['le']}');
      test('la notification attendue', () => memes(n, c['attendu'], 'notification'));
      test('anonyme : aucun nom de produit, de déclarant ni de valideur (contrôle F5)', () {
        expect(notifRefusNominative(n, [...(c['nomsInterdits']! as List), ...notifNomsDe((c['perte']! as Map).cast<String, Object?>())]), isNull);
        for (final nom in c['nomsInterdits']! as List) {
          for (final champ in notifChampsTexte) {
            expect('${n[champ] ?? ''}', isNot(contains('$nom')));
          }
        }
      });
      test('adressée au geste de validation de la Direction', () => expect(n['poste'], 'geste:$gesteValiderRefDirection'));
    });
  }
}
