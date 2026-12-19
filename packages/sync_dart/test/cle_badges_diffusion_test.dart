// LA CLÉ DE SIGNATURE DES BADGES (Direction, 06/12/2026) : configuration de la mère (famille R), diffusée aux postes desktop, JAMAIS vers un téléphone ;
// les collections d'activité de la vague 2 voyagent entre postes et jamais vers un téléphone non plus (passe d'intégration, 07/12/2026).
import 'package:sigh_domaine/sigh_domaine.dart' show rhColSecretsBadges, cfbActiviteSynchroniseeVague2, cfbActiviteSynchroniseeAjoutSeul;
import 'package:sigh_sync/src/mere.dart' show familles, collectionsPosteSeulement;
import 'package:test/test.dart';

void main() {
  test('la clé des badges est de la configuration que la mère seule écrit (famille R)', () {
    expect(familles[rhColSecretsBadges], 'R');
  });

  test('la clé des badges n’est JAMAIS diffusée à un téléphone', () {
    expect(collectionsPosteSeulement, contains(rhColSecretsBadges));
  });

  test('les collections d’activité de la vague 2 sont connues de la mère (A, ou B en ajout seul) : aucune n’est refusée « collection_inconnue »', () {
    for (final c in cfbActiviteSynchroniseeVague2) {
      expect(familles[c], 'A', reason: c);
    }
    for (final c in cfbActiviteSynchroniseeAjoutSeul) {
      expect(familles[c], 'B', reason: c);
    }
  });
}
