// Les PRODUITS À RISQUE du point de stock valorisé (décision de l'utilisateur du 10/12/2026), éprouvés par leurs vecteurs (`test/vecteurs/stock_risque.json`).
import 'dart:convert';
import 'dart:io';

import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

void main() {
  final v = (jsonDecode(File('test/vecteurs/stock_risque.json').readAsStringSync()) as Map).cast<String, Object?>();
  group('stockARisque (vecteurs)', () {
    for (final c in (v['cas'] as List).cast<Map>()) {
      test('${c['nom']}', () {
        final r = stockARisque(
          produits: [for (final p in c['produits'] as List) (p as Map).cast<String, Object?>()],
          lots: [for (final l in c['lots'] as List) (l as Map).cast<String, Object?>()],
          horizons: [for (final h in c['horizons'] as List) h as int],
          auj: DateTime.parse('${c['auj']}'),
        );
        expect(jsonDecode(jsonEncode(r.toJson())), jsonDecode(jsonEncode(c['attendu'])));
      });
    }
  });
  group('les horizons viennent du réglage daté (graine à valider), jamais du code', () {
    for (final h in (v['horizons'] as List).cast<Map>()) {
      test('« ${h['valeur']} »', () => expect(horizonsRisqueDe(h['valeur']), h['attendu']));
    }
    // ADAPTÉ (validations du 10/12/2026) : les paliers 30, 60 et 90 jours sont adoptés ; le réglage reste daté et modifiable.
    test('la définition existe, adoptée, et sa graine se lit', () {
      final d = definitionDeParametre(cleHorizonsRisquePeremption)!;
      expect(d.source, contains('Adopté par la Direction'));
      expect(d.source, isNot(contains('à valider')));
      expect(horizonsRisqueDe(d.defaut), [30, 60, 90]);
      expect(horizonsRisqueA(const [], '2026-12-10'), horizonsRisqueDe(d.defaut));
    });
  });
}
