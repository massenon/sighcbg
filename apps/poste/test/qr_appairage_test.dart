// DÉFAUT 5 DE L'ESSAI PILOTÉ DU 25/11/2026 : le QR de la clé de la clinique à l'émission du code d'un téléphone. L'encodeur (paquet `qr`, Dart pur, correction M, mode
// octet) est comparé MODULE POUR MODULE à un vecteur de référence calculé par un autre encodeur (Python `qrcode`, `test/fixtures/qr_appairage_reference.json`) : même
// version, même matrice pour chacun des huit masques, et la matrice dessinée est celle du masque choisi. Le texte du QR est relu par la règle du téléphone.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qr/qr.dart';
import 'package:sigh_domaine/sigh_domaine.dart' show mobLireTexteQr;
import 'package:sigh_poste/impression/feuilles.dart';
import 'package:sigh_poste/impression/piece.dart';
import 'package:sigh_poste/kit/kit.dart';

import 'aide_polices.dart';

List<String> _lignes(List<List<bool>> m) => [for (final l in m) l.map((x) => x ? '1' : '0').join()];

void main() {
  setUpAll(chargerPolices);
  final ref = (jsonDecode(File('test/fixtures/qr_appairage_reference.json').readAsStringSync()) as Map).cast<String, Object?>();
  final vecteurs = (ref['vecteurs'] as List).cast<Map>();

  for (final v in vecteurs) {
    final texte = '${v['texte']}';
    final masques = (v['masques'] as Map).cast<String, Object?>();
    test('« ${texte.split('|').take(2).join('|')}… » : même version et mêmes modules que la référence, pour chaque masque', () {
      final code = QrCode.fromData(data: texte, errorCorrectLevel: QrErrorCorrectLevel.M);
      expect(code.typeNumber, v['version'], reason: 'la plus petite version qui contient le texte en correction M, mode octet');
      for (var m = 0; m < 8; m++) {
        final image = QrImage.withMaskPattern(code, m);
        final attendu = (masques['$m'] as List).cast<String>();
        final obtenu = [for (var r = 0; r < image.moduleCount; r++) [for (var c = 0; c < image.moduleCount; c++) image.isDark(r, c) ? '1' : '0'].join()];
        expect(obtenu, attendu, reason: 'masque $m');
      }
      // La matrice DESSINÉE (écran, aperçu, PDF) est celle du masque que l'encodeur retient : elle figure parmi les huit de la référence.
      final dessinee = _lignes(QrCodeSigh.matrice(texte));
      final choisi = QrImage(code).maskPattern;
      expect(dessinee, (masques['$choisi'] as List).cast<String>());
    });
  }

  test('le texte du QR se relit par la règle du téléphone (code, clé exacte, relais)', () {
    final l = mobLireTexteQr('${vecteurs.first['texte']}')!;
    expect(l.code, 'ABCD2345');
    expect(l.cle, 'Il1O0oQ+/xyzABCDEFGHIJKLMNOPQRSTUVWXYZ012345=');
    expect(l.relais, 'https://relais.exemple.bj');
  });

  testWidgets('le QR est dessiné noir sur blanc avec sa zone de silence ; la clé se lit par groupes de 4, zéro barré', (t) async {
    final texte = '${vecteurs.first['texte']}';
    await t.pumpWidget(MaterialApp(
        home: Scaffold(
            body: Column(children: [
      QrCodeSigh(texte, key: const Key('qr'), taille: 196),
      const CleLisible('Il1O0oQ+/xyzABCD', key: Key('cle')),
    ]))));
    expect(QrCodeSigh.zoneSilence, 4);
    final p = (t.widget<CustomPaint>(find.descendant(of: find.byKey(const Key('qr')), matching: find.byType(CustomPaint))).painter! as PeintreQr);
    expect(p.modules.length, 41);
    expect(find.byKey(const ValueKey('cle-groupe-Il1O')), findsOneWidget);
    expect(find.byKey(const ValueKey('cle-groupe-0oQ+')), findsOneWidget);
    expect(find.bySemanticsLabel('Clé : Il1O 0oQ+ /xyz ABCD'), findsOneWidget);
  });

  testWidgets('Imprimer : la feuille porte le QR (aperçu)', (t) async {
    t.view.physicalSize = const Size(1400, 2400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final texte = '${vecteurs.first['texte']}';
    await t.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SingleChildScrollView(
                child: FeuilleA4(
                    piece: PieceA4(
                        titre: 'Code d’appairage',
                        reference: 'R-1',
                        utilisateur: 'admin',
                        edite: DateTime.utc(2026, 11, 25),
                        blocs: [BlocQr(texte, legende: 'QR : code, clé de la clinique')]))))));
    expect(find.byKey(const Key('apercu:qr')), findsOneWidget);
    expect(t.widget<QrCodeSigh>(find.byKey(const Key('apercu:qr'))).texte, texte);
    expect(find.text('QR : code, clé de la clinique'), findsOneWidget);
  });
}
