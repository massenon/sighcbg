// Raccord du 07/12/2026 : le règlement d'une compagnie débite le compte de trésorerie DE SON MODE (paramètre daté `comptabilite.comptesTresorerieParMode`,
// référentiel SYSCOHADA à valider par le comptable), jamais un compte unique ; l'AIB est retenue par la compagnie (AIB subi, 449) ou ajoutée par la clinique
// (AIB retenu, dette envers l'État, 447), décision du 01/12/2026 ; chaque écriture est équilibrée (RG-10).
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

typedef M = Map<String, Object?>;

num debit(List<M> l) => l.fold<num>(0, (n, x) => n + (x['debit'] as num));
num credit(List<M> l) => l.fold<num>(0, (n, x) => n + (x['credit'] as num));
M tresorerie(List<M> l) => l.singleWhere((e) => e['tresorerie'] == true);

void main() {
  M mere() => {
        'id': 'MERE1',
        'numero': 'FM-2026-0001',
        'compagnie': 'Compagnie A',
        'etat': 'transmise',
        'montantReclame': 100000,
        'reglements': const <M>[],
      };

  // ADAPTÉ (décision du 08/12/2026, `listes.m9.modesReglementAssureur`) : une compagnie règle par virement, chèque ou Mobile Money PAR OPÉRATEUR (mtn, moov,
  // celtiis) ; « especes » et « mobile_money » ne sont plus des modes admis d'un assureur (ils restent lisibles sur les règlements déjà saisis). Les cas « especes »
  // et « mobile_money » deviennent « mtn » et « moov » : la règle vérifiée (le compte DU MODE, lu à la correspondance) est la même.
  const correspondance = 'especes=571000 ; cheque=513000 ; mobile_money=552000 ; mtn=552100 ; moov=552200 ; celtiis=552300 ; virement=521000 ; *=521000';

  group('le compte de trésorerie du mode', () {
    for (final cas in const [('cheque', '513000'), ('virement', '521000'), ('mtn', '552100'), ('moov', '552200'), ('celtiis', '552300')]) {
      test('un règlement par ${cas.$1} débite ${cas.$2}', () {
        final r = assReglerBordereau(mere(), date: '2026-12-07', montant: 40000, mode: cas.$1, reference: 'REF-1', comptesParMode: correspondance);
        expect(r.ok, isTrue, reason: r.refus?.motif);
        final e = r.reglement!.ecritures;
        expect(tresorerie(e)['compte'], cas.$2);
        expect(debit(e), credit(e), reason: 'RG-10');
      });
    }

    test('une correspondance modifiée par le comptable s’applique (aucun compte écrit dans le code)', () {
      final r = assReglerBordereau(mere(), date: '2026-12-07', montant: 1000, mode: 'cheque', reference: 'CHQ', comptesParMode: 'cheque=513900 ; *=521000');
      expect(tresorerie(r.reglement!.ecritures)['compte'], '513900');
    });

    test('sans correspondance lisible, la correspondance par défaut du référentiel', () {
      final r = assReglerBordereau(mere(), date: '2026-12-07', montant: 1000, mode: 'cheque', reference: 'CHQ');
      expect(tresorerie(r.reglement!.ecritures)['compte'], cpaCompteTresorerieDuMode(cpaComptesTresorerieEnVigueur(), 'cheque'));
    });
  });

  group('l’AIB au règlement d’une part assurée', () {
    test('la compagnie retient l’AIB : trésorerie = montant − AIB, débit de l’AIB subi, crédit de la créance du montant', () {
      final r = assReglerBordereau(mere(), date: '2026-12-07', montant: 40000, mode: 'virement', reference: 'V', aibTaux: '2,5', compteAibSubi: '449200', comptesParMode: correspondance);
      final e = r.reglement!.ecritures;
      expect(tresorerie(e)['debit'], 39000);
      expect(e.singleWhere((x) => x['compte'] == '449200')['debit'], 1000);
      expect(e.singleWhere((x) => x['creanceAssureur'] == true)['credit'], 40000);
      expect(r.reglement!.reglement['aibRetenu'], 1000);
      expect(debit(e), credit(e), reason: 'RG-10');
    });

    test('la clinique ajoute l’AIB : trésorerie = montant + AIB, crédit de l’AIB retenu (dette envers l’État), créance soldée du montant', () {
      final r = assReglerBordereau(mere(), date: '2026-12-07', montant: 40000, mode: 'cheque', reference: 'CHQ-2',
          aibTaux: '2,5', aibSens: assAibAjouteParClinique, compteAibCollecte: '447200', comptesParMode: correspondance);
      expect(r.ok, isTrue, reason: r.refus?.motif);
      final e = r.reglement!.ecritures;
      expect(tresorerie(e)['compte'], '513000');
      expect(tresorerie(e)['debit'], 41000);
      expect(e.singleWhere((x) => x['compte'] == '447200')['credit'], 1000);
      expect(e.where((x) => x['compte'] == '449200'), isEmpty, reason: 'pas d’AIB subi quand la clinique l’ajoute');
      expect(e.singleWhere((x) => x['creanceAssureur'] == true)['credit'], 40000);
      expect(r.reglement!.reglement['aibAjoute'], 1000);
      expect(r.reglement!.reglement['brutRecu'], 41000);
      expect(r.reglement!.patch['reliquat'], 60000, reason: 'l’AIB ajoutée ne réduit pas la créance au-delà du montant imputé');
      expect(debit(e), credit(e), reason: 'RG-10');
    });

    test('compte de l’AIB absent : refus nommé, rien n’est écrit', () {
      final a = assReglerBordereau(mere(), date: '2026-12-07', montant: 40000, mode: 'cheque', reference: 'C', aibTaux: 5, aibSens: assAibAjouteParClinique);
      expect(a.refus!.code, 'REGLEMENT_REFUSE');
      expect(a.refus!.motif, contains('AIB retenu'));
      final b = assReglerBordereau(mere(), date: '2026-12-07', montant: 40000, mode: 'cheque', reference: 'C', aibTaux: 5);
      expect(b.refus!.motif, contains('AIB subi'));
      final c = assReglerBordereau(mere(), date: '2026-12-07', montant: 40000, mode: 'cheque', reference: 'C', aibTaux: 5, aibSens: 'patient', compteAibSubi: '449200');
      expect(c.refus!.code, 'REGLEMENT_REFUSE');
    });

    test('sans taux, aucune ligne d’AIB, quel que soit le sens', () {
      final r = assReglerBordereau(mere(), date: '2026-12-07', montant: 40000, mode: 'virement', reference: 'V', aibSens: assAibAjouteParClinique, comptesParMode: correspondance);
      expect(r.reglement!.ecritures, hasLength(2));
      expect(tresorerie(r.reglement!.ecritures)['debit'], 40000);
    });
  });
}
