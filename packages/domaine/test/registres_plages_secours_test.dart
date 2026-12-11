import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

/// LES PLAGES DE SECOURS DES REGISTRES (décision de l'utilisateur du 10/12/2026) : hors ligne, un poste numérote dans sa plage réservée ; la mère ne donne jamais un rang réservé ;
/// les rangs non utilisés d'une plage sont des trous JUSTIFIÉS du registre, jamais un doublon.
void main() {
  final ordreAvortement = registresNumerotes['avortements']!.single;
  final ordreNaissance = registresNumerotes['naissances']!.firstWhere((r) => r.champ == 'numeroOrdre');

  test('rang ↔ numéro, pour chaque genre de registre ; un provisoire n’a pas de rang', () {
    expect(registreNumeroDuRang(ordreAvortement, 7, date: DateTime(2026, 3, 1)), '0007/26');
    expect(registreRangDe(ordreAvortement, '0007/26', annee: 2026), 7);
    expect(registreRangDe(ordreAvortement, '0007/25', annee: 2026), isNull, reason: 'une autre année');
    expect(registreNumeroDuRang(ordreNaissance, 12, date: DateTime(2026, 3, 1), format: 'N/{n}/{aaaa}'), 'N/12/2026');
    expect(registreRangDe(ordreNaissance, 'N/12/2026', annee: 2026, format: 'N/{n}/{aaaa}'), 12);
    expect(registreRangDe(ordreAvortement, 'PROV-X-1', annee: 2026), isNull);
    expect(carnetRegistre('naissances', 'reference'), 'naissances');
    expect(carnetRegistre('naissances', 'numeroOrdre'), 'naissances.numeroOrdre');
    expect(carnetsRegistres.keys, containsAll(['naissances', 'naissances.numeroOrdre', 'avortements', 'registreSONU', 'accouchements', 'deces']));
  });

  test('la mère ne donne JAMAIS un rang réservé à la plage de secours d’un poste : elle saute la plage', () {
    final existantes = [
      {'id': 'A1', 'numeroOrdre': '0001/26', 'dateAdmission': '2026-01-05'},
    ];
    final plages = [const PlageNumeros(nom: 'avortements', debut: 2, fin: 11, annee: 2026, appareil: 'F1')];
    final r = registreNumerosDefinitifs('avortements', {'dateAdmission': '2026-02-01', 'numeroOrdre': 'PROV-M-1'}, existantes, maintenant: DateTime(2026, 2, 1), plagesReservees: plages);
    expect(r['numeroOrdre'], '0012/26');
    expect(r['numeroOrdreProvisoire'], 'PROV-M-1', reason: 'le provisoire est gardé : la pièce imprimée avec lui est à rééditer');
    // Une plage d'une autre année ou d'un autre registre ne gêne pas.
    final r2 = registreNumerosDefinitifs('avortements', {'dateAdmission': '2026-02-01', 'numeroOrdre': 'PROV-M-2'}, existantes,
        maintenant: DateTime(2026, 2, 1), plagesReservees: [const PlageNumeros(nom: 'avortements', debut: 2, fin: 11, annee: 2025, appareil: 'F1')]);
    expect(r2['numeroOrdre'], '0002/26');
  });

  test('les rangs non utilisés des plages sont des trous JUSTIFIÉS, nommés par leur poste ; aucun rang utilisé n’y figure', () {
    final plages = [
      const PlageNumeros(nom: 'avortements', debut: 1, fin: 4, annee: 2025, appareil: 'F1'),
      const PlageNumeros(nom: 'avortements', debut: 5, fin: 8, annee: 2025, appareil: 'F2'),
    ];
    final fiches = [
      {'id': 'a', 'numeroOrdre': '0001/25', 'dateAdmission': '2025-03-01'},
      {'id': 'b', 'numeroOrdre': '0005/25', 'dateAdmission': '2025-03-01'},
      {'id': 'c', 'numeroOrdre': '0006/25', 'dateAdmission': '2025-03-02'},
    ];
    final trous = registreRangsNonUtilises(plages, fiches, annee: 2025, nomPoste: (u) => u == 'F1' ? 'Maternité 1' : 'Maternité 2');
    expect(trous.map((t) => t.rang).toList(), [2, 3, 4, 7, 8]);
    expect(trous.map((t) => t.numero).toSet().intersection({'0001/25', '0005/25', '0006/25'}), isEmpty);
    expect(trous.first.motif, contains('Maternité 1'));
    expect(trous.first.motif, contains('non utilisé'));
    expect(idRangNonUtilise('avortements', 2025, 2), 'RNU-avortements-2025-2');
    expect(familleDuRang, isNotEmpty);
  });
}

/// La collection des trous est synchronisée (famille A) et ne va jamais vers un téléphone.
final familleDuRang = [if (syncV3Fiches.contains(colRangsNonUtilises) && syncV3JamaisMobile.contains(colRangsNonUtilises)) colRangsNonUtilises];
