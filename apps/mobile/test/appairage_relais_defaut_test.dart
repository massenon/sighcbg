import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_mobile/ui/appairage.dart';

import 'aide_mobile.dart';

/// LE RELAIS DE LA CLINIQUE PAR DÉFAUT (Direction, 25/11/2026) : l'APK porte l'adresse du relais (`SIGH_RELAIS`, écrite hors dépôt depuis le fichier privé) ;
/// « Laisser vide pour le relais de la clinique » dit vrai : un champ vide appaire sur ce relais, qui s'affiche en indication. Adresse FICTIVE.
void main() {
  Future<FauxMoteur> monter(WidgetTester t, {String relaisParDefaut = ''}) async {
    final m = FauxMoteur();
    await t.pumpWidget(MaterialApp(home: EcranAppairage(moteur: m, relaisParDefaut: relaisParDefaut, apres: () {})));
    return m;
  }

  testWidgets('le relais de construction s’affiche en indication ; laissé vide, l’appairage part sans adresse (le moteur prend le relais de la clinique)', (t) async {
    final m = await monter(t, relaisParDefaut: 'https://relais.exemple.bj');
    final champ = t.widget<TextField>(find.byKey(const Key('relais')));
    expect(champ.decoration!.hintText, 'https://relais.exemple.bj');
    expect(champ.controller!.text, isEmpty, reason: 'une indication, pas une saisie : le champ reste facultatif');
    expect(champ.decoration!.helperText, startsWith('Laisser vide pour le relais de la clinique.'));
    await t.enterText(find.byKey(const Key('code')), 'ABCD2345');
    await t.enterText(find.byKey(const Key('cle')), 'cle-clinique');
    await t.enterText(find.byKey(const Key('agent')), 'Agent d’essai');
    await t.tap(find.byKey(const Key('appairer')));
    await t.pumpAndSettle();
    expect(m.codeAppairage, 'ABCD2345');
    expect(m.relaisAppairage, isEmpty);
  });

  testWidgets('une adresse saisie l’emporte ; sans relais de construction, aucune indication', (t) async {
    final m = await monter(t);
    expect(t.widget<TextField>(find.byKey(const Key('relais'))).decoration!.hintText, isNull);
    await t.enterText(find.byKey(const Key('code')), 'ABCD2345');
    await t.enterText(find.byKey(const Key('cle')), 'cle-clinique');
    await t.enterText(find.byKey(const Key('agent')), 'Agent d’essai');
    await t.enterText(find.byKey(const Key('relais')), 'http://10.0.2.2:8100');
    await t.tap(find.byKey(const Key('appairer')));
    await t.pumpAndSettle();
    expect(m.relaisAppairage, 'http://10.0.2.2:8100');
  });
}
