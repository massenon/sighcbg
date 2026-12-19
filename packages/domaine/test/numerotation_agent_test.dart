import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

void main() {
  test('le prochain numéro garde le préfixe et les zéros du plus grand', () {
    expect(prochainNumeroAgent(const []), '1');
    expect(prochainNumeroAgent(['45', '9', '12']), '46');
    expect(prochainNumeroAgent(['EMP07', 'EMP03', null, 'x']), 'EMP08');
    expect(prochainNumeroAgent(['EMP99']), 'EMP100');
  });

  test('le matricule proposé du personnel est SIGLE/PERS/NNNN : plus grand rang du format + 1, anciens formats ignorés', () {
    expect(prochainMatriculePersonnel(const [], sigle: 'CBG'), 'CBG/PERS/0001');
    expect(prochainMatriculePersonnel(['CBG/PERS/0001', 'CBG/PERS/0007', 'CBG/PERS/0003'], sigle: 'CBG'), 'CBG/PERS/0008');
    expect(prochainMatriculePersonnel(['AGT001', '45', null, 'CNT/PERS/0009'], sigle: 'CBG'), 'CBG/PERS/0001', reason: 'ancien format ou autre sigle : repart de 0001');
    expect(prochainMatriculePersonnel(['AGT040', 'CNT/PERS/0004'], sigle: 'CNT'), 'CNT/PERS/0005');
    expect(prochainMatriculePersonnel(['cbg/pers/0012'], sigle: 'CBG'), 'CBG/PERS/0013');
    expect(prochainMatriculePersonnel(['CBG/PERS/9999'], sigle: 'CBG'), 'CBG/PERS/10000');
    expect(prochainMatriculePersonnel(const [], sigle: ''), 'PERS/0001');
  });

  test('un doublon est refusé, archivés compris, jamais contre soi-même', () {
    final fiches = <Map<String, Object?>>[
      {'id': 'EMP01', 'matricule': '45', 'nomComplet': 'A B', 'statut': 'archive', 'numeroOrdre': 'OM12'},
      {'id': 'EMP02', 'matricule': '46', 'nomComplet': 'C D', 'statut': 'actif'},
    ];
    final r = refusNumeroAgentDoublon(fiches, champ: 'matricule', valeur: ' 45 ');
    expect(r!.code, 'MATRICULE_DEJA_ATTRIBUE');
    expect(r.motif, contains('archivé'));
    expect(refusNumeroAgentDoublon(fiches, champ: 'matricule', valeur: '45', idCourant: 'EMP01'), isNull);
    expect(refusNumeroAgentDoublon(fiches, champ: 'matricule', valeur: '47'), isNull);
    expect(refusNumeroAgentDoublon(fiches, champ: 'numeroOrdre', valeur: 'om12')!.code, 'NUMERO_ORDRE_DEJA_ATTRIBUE');
    expect(refusNumeroAgentDoublon(fiches, champ: 'numeroOrdre', valeur: ''), isNull);
  });
}
