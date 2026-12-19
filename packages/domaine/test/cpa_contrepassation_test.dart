// La contre-passation d'une écriture validée (M12) : fonction pure, pièce inverse équilibrée par construction, refus nommés.
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

typedef F = Map<String, Object?>;

F ligne(String numero, String compte, num debit, num credit, {String statut = 'validee', String date = '2026-03-10', String journal = 'OD', F plus = const {}}) => {
      'id': '$numero-$compte-$debit-$credit',
      'numero': numero,
      'date': date,
      'journal': journal,
      'journalLibelle': 'Opérations diverses',
      'compte': compte,
      'compteLibelle': 'Compte $compte',
      'libelle': 'Achat',
      'debit': debit,
      'credit': credit,
      'centreCout': 'CC01',
      'piece': 'FA-12',
      'statut': statut,
      ...plus,
    };

CpaContrePassationRefus refus(void Function() f) {
  try {
    f();
  } on CpaContrePassationRefus catch (r) {
    return r;
  }
  fail('un refus était attendu');
}

void main() {
  final origine = [ligne('OD-2026-00001', '601100', 1000, 0), ligne('OD-2026-00001', '401000', 0, 1000)];

  CpaContrePassation passer(List<F> ecritures, {String motif = 'Erreur de compte', String date = '2026-04-01', List<F> exercices = const []}) => cpaContrePasser(
      actives: ecritures, toutes: ecritures, numero: 'OD-2026-00001', motif: motif, date: date, exercices: exercices);

  test('la pièce inverse permute débit et crédit ligne à ligne, garde comptes, journal et centre, et naît en brouillon équilibrée', () {
    final r = passer(origine);
    expect(r.numero, 'OD-2026-00002');
    expect(r.lignes.length, 2);
    for (var i = 0; i < 2; i++) {
      expect(r.lignes[i]['compte'], origine[i]['compte']);
      expect(r.lignes[i]['debit'], origine[i]['credit']);
      expect(r.lignes[i]['credit'], origine[i]['debit']);
      expect(r.lignes[i]['journal'], 'OD');
      expect(r.lignes[i]['centreCout'], 'CC01');
      expect(r.lignes[i]['statut'], 'brouillon');
      expect(r.lignes[i]['contrePasseDe'], 'OD-2026-00001');
      expect(r.lignes[i]['libelle'], 'Contre-passation de OD-2026-00001 — Erreur de compte');
      expect(r.lignes[i]['date'], '2026-04-01');
    }
    expect(() => cpaControlerEquilibre(r.lignes), returnsNormally);
    expect(r.marquageOriginale, {'contrePasseePar': 'OD-2026-00002'});
  });

  test('une pièce à trois lignes se contre-passe entière', () {
    final trois = [ligne('OD-2026-00001', '601100', 800, 0), ligne('OD-2026-00001', '445200', 200, 0), ligne('OD-2026-00001', '401000', 0, 1000)];
    final r = passer(trois);
    expect(r.lignes.map((x) => [x['debit'], x['credit']]).toList(), [[0, 800], [0, 200], [1000, 0]]);
  });

  test('la numérotation compte les pièces archivées (jamais un numéro réutilisé)', () {
    final r = cpaContrePasser(
        actives: origine, toutes: [...origine, ligne('OD-2026-00007', '601100', 1, 0, statut: 'archive')], numero: 'OD-2026-00001', motif: 'm', date: '2026-04-01');
    expect(r.numero, 'OD-2026-00008');
  });

  test('refus : motif vide, pièce introuvable, brouillon, contre-passation, déjà contre-passée, journal réservé', () {
    expect(refus(() => passer(origine, motif: '  ')).code, 'CONTREPASSATION_MOTIF_REQUIS');
    expect(refus(() => passer([])).code, 'PIECE_INTROUVABLE');
    expect(refus(() => passer([for (final x in origine) {...x, 'statut': 'brouillon'}])).code, 'PIECE_NON_VALIDEE');
    expect(refus(() => passer([for (final x in origine) {...x, 'contrePasseDe': 'OD-2025-00009'}])).code, 'PIECE_EST_CONTREPASSATION');
    final deja = passer(origine);
    final r = refus(() => passer([...origine, for (final x in deja.lignes) {...x, 'statut': 'validee'}]));
    expect(r.code, 'PIECE_DEJA_CONTREPASSEE');
    expect(r.geste, isNotEmpty);
    expect(r.motif, contains('OD-2026-00002'));
    expect(refus(() => passer([for (final x in origine) {...x, 'journal': 'CL'}])).code, 'JOURNAL_RESERVE');
  });

  test('une contre-passation en brouillon ARCHIVÉE libère l\'originale', () {
    final deja = passer(origine);
    final archivee = [for (final x in deja.lignes) {...x, 'statut': 'archive'}];
    expect(cpaContrePasseePar([...origine, ...archivee], 'OD-2026-00001'), isNull);
    expect(() => cpaContrePasser(actives: origine, toutes: [...origine, ...archivee], numero: 'OD-2026-00001', motif: 'm', date: '2026-04-01'), returnsNormally);
  });

  test('refus : date illisible, antérieure à l\'originale, exercice clos ou en clôture (nouvelle date), originale d\'un exercice clos', () {
    expect(refus(() => passer(origine, date: 'demain')).code, 'DATE_ILLISIBLE');
    expect(refus(() => passer(origine, date: '2026-03-09')).code, 'DATE_ANTERIEURE');
    final clos = [<String, Object?>{'annee': 2027, 'etat': 'clos', 'valideLe': '2028-02-01'}];
    expect(refus(() => passer(origine, date: '2027-01-05', exercices: clos)).code, 'EXERCICE_CLOS');
    final enCloture = [<String, Object?>{'annee': 2027, 'etat': 'en_cloture'}];
    expect(refus(() => passer(origine, date: '2027-01-05', exercices: enCloture)).code, 'EXERCICE_EN_CLOTURE');
    final originaleClose = [<String, Object?>{'annee': 2026, 'etat': 'clos', 'valideLe': '2027-02-01'}];
    expect(refus(() => passer(origine, date: '2027-01-05', exercices: originaleClose)).code, 'ORIGINALE_EXERCICE_CLOS');
  });

  test('aucun sigle RG-xx dans les textes affichés', () {
    final textes = <String>[];
    for (final f in <void Function()>[
      () => passer(origine, motif: ''),
      () => passer([]),
      () => passer([for (final x in origine) {...x, 'statut': 'brouillon'}]),
      () => passer(origine, date: 'x'),
    ]) {
      final r = refus(f);
      textes..add(r.motif)..add(r.geste);
    }
    for (final t in textes) {
      expect(RegExp(r'\bRG-\d').hasMatch(t), isFalse, reason: t);
    }
  });
}
