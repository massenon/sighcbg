// CLIQUET DU 03/12/2026 (Direction) : PAS D'EXPIRATION POUR L'APPAIRAGE. Un code d'appairage est à usage unique, annulable, régénérable, mais sans durée de validité : ni réglage,
// ni échéance calculée, ni texte « expire … » dans les écrans d'appairage. Ce test échoue si une durée ou une échéance réapparaît.
import 'dart:io';

import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

void main() {
  test('aucun réglage de durée de validité d’un code d’appairage', () {
    expect(definitionDeParametre('mere.validiteCodeAppairageMinutes'), isNull);
  });

  test('la mère n’écrit, ne calcule ni ne contrôle plus aucune échéance de code d’appairage', () {
    final t = File('../sync_dart/lib/src/mere.dart').readAsStringSync();
    for (final interdit in ['validiteCodeMs', 'validiteChoisieMs', 'noterCodesExpires', 'codeTtl', 'validite_s', "(c['expire']", "(c0['expire']", "(c1['expire']", 'expire>?', 'expire<=?']) {
      expect(t.contains(interdit), isFalse, reason: 'mere.dart : $interdit');
    }
    final pont = File('../sync_dart/lib/src/pont.dart').readAsStringSync();
    expect(pont.contains("c['expire']"), isFalse, reason: 'pont.dart : plus de contrôle d’échéance sur un code');
    expect(pont.contains('expireLe'), isFalse, reason: 'pont.dart : le relais ne reçoit plus d’échéance de code');
  });

  test('aucun écran d’appairage n’affiche « expire » pour un code', () {
    for (final f in [
      '../../apps/poste/lib/modules/mere/mra_supervision.dart',
      '../../apps/poste/lib/modules/mere/mrb_cle.dart',
      '../../apps/poste/lib/modules/mere/mrd_reprise_poste.dart',
      '../../apps/poste/lib/mere/console.dart',
      '../../apps/poste/lib/modules/auth/ins_modale.dart',
    ]) {
      final t = File(f).readAsStringSync();
      expect(RegExp(r"\(expire |'Expire |valable \$|validiteSecondes|validiteMinutes|durée de validité réglée").hasMatch(t), isFalse, reason: f);
    }
  });
}
