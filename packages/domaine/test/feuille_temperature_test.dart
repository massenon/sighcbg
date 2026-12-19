import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

/// LA FEUILLE DE TEMPÉRATURE PAPIER (Direction, 29/11/2026) : créneaux matin, midi et soir, feuilles de sept jours, place d'une valeur sur une échelle, IMC.
void main() {
  test('le créneau : matin avant 11 h, midi de 11 h à 16 h 59, soir à partir de 17 h', () {
    expect([for (final h in ['06:30', '08:00', '10:59', '11:00', '14:20', '16:59', '17:00', '21:15', '00:05']) ftCreneau(h)], [0, 0, 0, 1, 1, 1, 2, 2, 0]);
    expect(ftCreneau(null), 0);
    expect(ftCreneau('illisible'), 0);
    expect(ftCreneaux, ['M', 'Mi', 'S']);
  });

  test('la place d\'une valeur sur une échelle : interpolée entre deux graduations, bornée à la grille', () {
    expect(ftPosition(ftEchelleTemperature, 41), 0);
    expect(ftPosition(ftEchelleTemperature, 45), 0, reason: 'au-dessus de la grille : bornée en haut');
    expect(ftPosition(ftEchelleTemperature, 40), 1);
    expect(ftPosition(ftEchelleTemperature, 38.5), closeTo(2.5, 1e-9));
    expect(ftPosition(ftEchelleTemperature, 36), 5);
    expect(ftPosition(ftEchelleTemperature, 35), 6, reason: 'une bande sous la dernière graduation : bas de la grille');
    expect(ftPosition(ftEchelleTemperature, 20), 6, reason: 'bornée en bas');
    // Le pouls n'est pas à pas égal : 180 à 140 puis 20 par bande.
    expect(ftPosition(ftEchellePouls, 160), closeTo(0.5, 1e-9));
    expect(ftPosition(ftEchellePouls, 130), closeTo(1.5, 1e-9));
    expect(ftPosition(ftEchellePouls, 93), closeTo(3.35, 1e-9));
    expect(ftPosition(ftEchelleDiurese, 1166), closeTo(2.668, 1e-3), reason: 'diurèse en mL sur une échelle graduée en litres');
    expect(ftPosition(ftEchelleTa, 12), closeTo(3.6, 1e-9), reason: 'TA en cmHg');
  });

  test('les feuilles : sept jours calendaires chacune à partir du premier relevé ; sans relevé, une feuille vide', () {
    final r = [
      for (final (d, h) in [('2026-10-09', '18:00'), ('2026-10-09', '08:00'), ('2026-10-12', '12:00'), ('2026-10-15', '07:00'), ('2026-10-16', '08:00'), ('2026-10-20', '08:00')]) <String, Object?>{'date': d, 'heure': h},
    ];
    final f = ftFeuilles(r, auj: DateTime(2026, 11, 29));
    expect(f.length, 2, reason: 'du 9 au 15 octobre, puis du 16 au 22');
    expect(f[0].premierJour, DateTime(2026, 10, 9));
    expect(f[0].releves.length, 4);
    expect(f[0].releves.first['heure'], '08:00', reason: 'rangés du plus ancien au plus récent');
    expect(f[1].premierJour, DateTime(2026, 10, 16));
    expect(f[1].releves.length, 2);
    expect(ftRangDuJour(f[0], r[2]), 3);
    expect(ftRangDuJour(f[0], r[4]), isNull, reason: 'le 16 n\'est pas sur la feuille du 9');
    expect(ftRangDuJour(f[1], r[5]), 4);
    final vide = ftFeuilles(const [], auj: DateTime(2026, 11, 29, 10));
    expect(vide.length, 1);
    expect(vide.first.releves, isEmpty);
    expect(vide.first.premierJour, DateTime(2026, 11, 29));
  });

  test('l\'IMC : une décimale, rien sans poids ou sans taille', () {
    expect(ftImc(60, 164), 22.3);
    expect(ftImc(null, 164), isNull);
    expect(ftImc(60, 0), isNull);
  });
}
