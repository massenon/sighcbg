// VD-18 (Direction, 08/12/2026, nuit) : l'auteur d'un bon de remboursement ne le valide jamais lui-même. Vecteurs : `test/vecteurs/bon_retour_auteur.json`.
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

import 'aide_vecteurs.dart';

void main() {
  final v = lireVecteurs('bon_retour_auteur');
  for (final c in liste(v['cas'])) {
    test('${c['nom']}', () {
      final role = '${c['role']}';
      // Le rôle détient les deux gestes (valider un bon, validation financière) : seule la règle de l'auteur est éprouvée.
      final gestes = DroitsGestes(fiches: [
        {'id': 'R-$role', 'role': role, 'droitsGestes': {gesteCaisseValiderBonRetour: true, gesteCaisseValiderCloture: true}},
      ]);
      final r = validerBon(
          bon: {'id': 'BR1', 'numero': 'BR-2026-00001', 'statut': statutBonPropose, 'motifCode': c['motifCode'], 'propositionPar': c['proposePar'], 'montant': 1000},
          utilisateur: '${c['valideur']}',
          role: role,
          gestes: gestes,
          maintenant: '2026-12-08T10:00:00',
          refuser: c['refuser'] == true,
          motifRefus: '${c['motifRefus'] ?? ''}');
      expect(r.refus?.code, c['attendu']);
      if (r.refus != null) {
        expect(r.refus!.motif, isNotEmpty);
        expect(r.refus!.geste, isNotNull, reason: 'un refus nommé dit le geste de correction');
      }
    });
  }
}
