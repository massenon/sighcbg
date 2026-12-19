// L3 (Direction, 09/12/2026, VD-19) : la clôture mensuelle signale les trous de numérotation des écritures par poste et les postes non synchronisés — ALERTE seulement.
// Vecteurs : `test/vecteurs/cloture_plages_0912.json`.
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

import 'aide_vecteurs.dart';

List<Map<String, Object?>> _liste(Object? v) => [for (final x in (v as List? ?? const [])) (x as Map).cast<String, Object?>()];

void main() {
  final v = lireVecteurs('cloture_plages_0912');
  final mois = '${v['mois']}';

  for (final c in _liste(v['cas'])) {
    test('${c['nom']}', () {
      final a = cmAlertesPlagesPostes(mois, ecritures: _liste(c['ecritures']), plages: _liste(c['plages']), postes: _liste(c['postes']));
      final attendu = _liste(c['alertes']);
      expect(a.length, attendu.length, reason: '$a');
      for (var i = 0; i < attendu.length; i++) {
        expect(a[i].code, attendu[i]['code']);
        expect(a[i].poste, attendu[i]['poste']);
        expect(a[i].detail, contains('${attendu[i]['contient']}'));
      }
    });
  }

  test('une alerte ne bloque jamais la clôture : seuls les contrôles en échec la refusent', () {
    final c = _liste(v['cas']).firstWhere((x) => _liste(x['alertes']).isNotEmpty);
    expect(cmAlertesPlagesPostes(mois, ecritures: _liste(c['ecritures']), plages: _liste(c['plages']), postes: _liste(c['postes'])), isNotEmpty);
    final controles = [(code: 'pieces_equilibrees', libelle: 'Pièces équilibrées', ok: true, detail: '')];
    expect(cmRefusCloturer(mois, jour: '2026-12-09', clotures: const [], controles: controles), isNull, reason: 'laisse clôturer');
    expect(v['laisseCloturer'], isTrue);
  });
}
