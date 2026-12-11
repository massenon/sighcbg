import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_poste/core/journal_disque.dart';

void main() {
  test('le journal du poste écrit, horodaté, dans le fichier du jour sous journaux/', () {
    final d = Directory.systemTemp.createTempSync('journal');
    addTearDown(() => d.deleteSync(recursive: true));
    final precedent = debugPrint;
    final j = JournalDisque.installer(d.path, horloge: () => DateTime(2026, 12, 11, 18, 5), guetter: false);
    addTearDown(() {
      debugPrint = precedent;
      JournalDisque.courant = null;
    });
    debugPrint('message du poste');
    journaliserDisque('Connexion : vérification du mot de passe.');
    final f = File('${d.path}/journaux/poste-2026-12-11.log');
    expect(j.fichier.path, f.path);
    final lignes = f.readAsLinesSync();
    expect(lignes, hasLength(2));
    expect(lignes.first, startsWith('2026-12-11T18:05:00.000 message du poste'));
    expect(lignes.last, endsWith('Connexion : vérification du mot de passe.'));
  });

  test('le guetteur nomme un battement en retard, jamais un battement ordinaire', () {
    expect(JournalDisque.noterBattement(const Duration(seconds: 1)), isNull);
    expect(JournalDisque.noterBattement(const Duration(milliseconds: 2900)), isNull);
    expect(JournalDisque.noterBattement(const Duration(milliseconds: 12400)), contains('bloqué 12.4 s'));
  });
}
