import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

typedef M = Map<String, Object?>;

M t(String id, String sigle, String libelle, {String direction = 'DG/DE', bool archive = false}) =>
    {'id': id, 'sigle': sigle, 'libelle': libelle, 'direction': direction, if (archive) 'statut': 'archive'};

ResultatSigle verifier(M fiche, List<M> existants, {Object? idExistant}) =>
    sigleUnique(fiche: fiche, existants: existants, champsSens: const ['direction'], idExistant: idExistant);

void main() {
  final accouchement = t('TPC03', 'CMA', 'Certificat médical d’accouchement');

  group('normalisation', () {
    test('sigle : casse, accents et espaces', () {
      expect(sigleNormalise(' c m a '), 'CMA');
      expect(sigleNormalise('Cé-1'), 'CE-1');
    });
    test('libellé : casse, accents, apostrophes, espaces', () {
      expect(sigleLibelleNormalise('  Certificat  médical d’ACCOUCHEMENT '), sigleLibelleNormalise("certificat medical d'accouchement"));
    });
  });

  group('sigleUnique', () {
    test('sigle libre : rien à dire', () {
      final r = verifier(t('n', 'CAP', 'Certificat d’aptitude'), [accouchement]);
      expect(r.verdict, VerdictSigle.libre);
      expect(r.sigle, 'CAP');
    });

    test('même sigle ET même libellé ET même sens : DOUBLON, refus nommé', () {
      final r = verifier(t('n', 'cma', 'CERTIFICAT MEDICAL D’ACCOUCHEMENT'), [accouchement]);
      expect(r.verdict, VerdictSigle.doublon);
      expect(r.refuse, isTrue);
      expect(r.code, 'SIGLE_DOUBLON');
      expect(r.motif, contains('existe déjà'));
      expect(r.geste, 'Modifiez la fiche existante ou archivez-la.');
    });

    test('même sigle et même libellé mais SENS différent : ce n’est pas le même élément (collision)', () {
      final r = verifier(t('n', 'CMA', 'Certificat médical d’accouchement', direction: 'DA'), [accouchement]);
      expect(r.verdict, VerdictSigle.collision);
      expect(r.sigle, 'CMA-1');
    });

    test('même sigle, libellé différent : COLLISION, information claire, sigle CMA-1', () {
      final r = verifier(t('n', 'CMA', 'Certificat médical d’aptitude'), [accouchement]);
      expect(r.collision, isTrue);
      expect(r.sigle, 'CMA-1');
      expect(r.information, contains('Le sigle CMA est déjà utilisé par « Certificat médical d’accouchement »'));
      expect(r.information, contains('ce nouvel élément recevra le sigle CMA-1'));
      expect(r.conflits.single['id'], 'TPC03');
    });

    test('suffixes consécutifs : premier libre, sans trou réutilisé', () {
      final base = [accouchement, t('b', 'CMA-1', 'Autre un'), t('c', 'CMA-2', 'Autre deux')];
      expect(verifier(t('n', 'CMA', 'Nouveau'), base).sigle, 'CMA-3');
      // CMA-1 libre mais CMA-2 pris : le premier libre est CMA-1.
      expect(verifier(t('n', 'CMA', 'Nouveau'), [accouchement, t('c', 'CMA-2', 'Autre deux')]).sigle, 'CMA-1');
    });

    test('les archivés comptent : un sigle archivé n’est jamais réutilisé', () {
      final base = [accouchement, t('b', 'CMA-1', 'Ancien', archive: true)];
      expect(verifier(t('n', 'CMA', 'Nouveau'), base).sigle, 'CMA-2');
      // Doublon avec un archivé : refus, et le motif le dit.
      final r = verifier(t('n', 'CAP', 'Ancien'), [t('b', 'CAP', 'Ancien', archive: true)]);
      expect(r.verdict, VerdictSigle.doublon);
      expect(r.motif, contains('archivée'));
    });

    test('un doublon se reconnaît aussi sous son sigle suffixé (CMA-1 existe, même nom)', () {
      final r = verifier(t('n', 'CMA', 'Certificat médical d’aptitude'), [accouchement, t('b', 'CMA-1', 'Certificat médical d’aptitude')]);
      expect(r.verdict, VerdictSigle.doublon);
    });

    test('la fiche en modification est exclue de la comparaison', () {
      final r = verifier(t('TPC03', 'CMA', 'Certificat médical d’accouchement'), [accouchement], idExistant: 'TPC03');
      expect(r.verdict, VerdictSigle.libre);
    });

    test('comparaison normalisée : casse, accents, espaces', () {
      final r = verifier(t('n', ' cma ', 'Autre'), [accouchement]);
      expect(r.collision, isTrue);
      expect(r.sigle, 'cma-1', reason: 'le suffixe se pose sur le sigle saisi');
      expect(sigleUnique(fiche: {'id': 'n', 'code': 'é a', 'libelle': 'x'}, existants: [
        {'id': 'a', 'code': 'E A', 'libelle': 'y'}
      ], champSigle: 'code').sigle, 'é a-1');
    });

    test('sigle vide : libre (l’écran attribue son code automatique avant)', () {
      expect(verifier(t('n', '', 'x'), [accouchement]).verdict, VerdictSigle.libre);
    });

    test('modification : « cet élément recevra »', () {
      final r = sigleUnique(fiche: t('TPC09', 'CMA', 'Autre'), existants: [accouchement], idExistant: 'TPC09', nouveau: false);
      expect(r.information, contains('cet élément recevra le sigle CMA-1'));
    });
  });

  group('sigleResoudre', () {
    final types = [
      t('TPC03', 'CMA', 'Accouchement'),
      t('TPC04', 'CMA', 'Aptitude'),
      t('TPC06', 'CMD', 'Décès'),
      t('TPC07', 'CMD', 'Genre de mort'),
      t('TPC08', 'XYZ', 'Seul'),
      t('TPC99', 'CMA-1', 'Ancien archivé', archive: true),
    ];
    final actifs = [for (final x in types) if (x['statut'] != 'archive') x];

    test('aucun utilisé : le premier garde, les autres reçoivent le suivant libre (archivés comptés)', () {
      final r = sigleResoudre(actifs: actifs, tous: types, estUtilise: (_) => false);
      expect([for (final c in r.changements) '${c.id}:${c.ancien}->${c.nouveau}'], ['TPC04:CMA->CMA-2', 'TPC07:CMD->CMD-1']);
      expect(r.conserves, isEmpty);
    });

    test('un type utilisé garde son sigle (même s’il n’est pas le premier)', () {
      final r = sigleResoudre(actifs: actifs, tous: types, estUtilise: (f) => f['id'] == 'TPC04');
      expect(r.changements.first.id, 'TPC03');
      expect(r.changements.any((c) => c.id == 'TPC04'), isFalse);
    });

    test('deux types utilisés du même sigle : on n’y touche pas, on informe', () {
      final r = sigleResoudre(actifs: actifs, tous: types, estUtilise: (f) => f['sigle'] == 'CMD');
      expect(r.changements.any((c) => c.ancien == 'CMD'), isFalse);
      expect([for (final c in r.conserves) c.id], ['TPC06', 'TPC07']);
    });

    test('sans collision : plan vide', () {
      expect(sigleResoudre(actifs: [types[4]], tous: types, estUtilise: (_) => false).vide, isTrue);
    });

    test('résolution déterministe sur trois porteurs du même sigle', () {
      final trois = [t('a', 'X', 'un'), t('b', 'X', 'deux'), t('c', 'X', 'trois')];
      final r = sigleResoudre(actifs: trois, tous: trois, estUtilise: (_) => false);
      expect([for (final c in r.changements) c.nouveau], ['X-1', 'X-2']);
    });
  });
}
