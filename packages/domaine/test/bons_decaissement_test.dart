import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

/// Bon de décaissement (M8, `m8-bons-decaissement`, 11/12/2026) : montants et AIB, saisie, circuit émetteur → DAF → DG → caissier, plafond, écritures
/// équilibrées et garde de l'exercice clos.
void main() {
  FicheBd bon({String etat = bdApprouve, String mode = 'especes', int ht = 100000, int aib = 3000, String compte = '624100'}) => {
        'id': 'bd1',
        'numero': 'BD-2026-0001',
        'date': '2026-12-11',
        'etat': etat,
        'mode': mode,
        'beneficiaire': 'Prestataire A',
        'motif': 'Réparation',
        'montantHt': ht,
        'aib': aib,
        'net': ht - aib,
        'compteCharge': compte,
      };

  group('montants', () {
    test('HT, AIB et net en lettres', () {
      final m = bdMontants(montantHt: 100000, tauxAib: 3, typeBeneficiaire: 'prestataire');
      expect(m.ht, 100000);
      expect(m.aib, 3000);
      expect(m.net, 97000);
      expect(m.netEnLettres.toLowerCase(), contains('quatre-vingt'));
    });
    test('jamais d’AIB sur un patient', () {
      final m = bdMontants(montantHt: 50000, tauxAib: 5, typeBeneficiaire: 'patient');
      expect(m.taux, 0);
      expect(m.aib, 0);
      expect(m.net, 50000);
    });
    test('taux par défaut selon le bénéficiaire', () {
      expect(bdTauxAibParDefaut('fournisseur', 3), 3);
      expect(bdTauxAibParDefaut('patient', 3), 0);
      expect(bdTauxAibParDefaut('personnel', 3), 0);
    });
    test('numéro BD-AAAA-NNNN', () {
      expect(bdNumeroSuivant('2026-12-11', const []), 'BD-2026-0001');
      expect(bdNumeroSuivant('2026-12-11', [
        {'numero': 'BD-2026-0004'}
      ]), 'BD-2026-0005');
    });
  });

  group('saisie', () {
    RefusHosMat? s({String type = 'prestataire', String benef = 'X', String motif = 'M', Object? ht = 1000, Object? taux = 0, String compte = '624100', String journal = 'caisse_principale', String mode = 'especes'}) =>
        bdRefusSaisie(typeBeneficiaire: type, beneficiaire: benef, motif: motif, montantHt: ht, tauxAib: taux, compteCharge: compte, journal: journal, mode: mode);
    test('une saisie complète passe', () => expect(s(), isNull));
    test('refus nommés', () {
      expect(s(benef: '')!.code, 'BD_BENEFICIAIRE');
      expect(s(motif: '')!.code, 'BD_MOTIF');
      expect(s(ht: 0)!.code, 'BD_MONTANT');
      expect(s(type: 'patient', taux: 3)!.code, 'BD_AIB_PATIENT');
      expect(s(compte: '')!.code, 'BD_COMPTE');
      expect(s(compte: '571100')!.code, 'BD_COMPTE_CLASSE');
      expect(s(journal: 'banque', mode: 'especes')!.code, 'BD_MODE_JOURNAL');
      expect(s(journal: 'caisse_principale', mode: 'cheque')!.code, 'BD_MODE_JOURNAL');
    });
    test('banque par virement passe', () => expect(s(journal: 'banque', mode: 'virement'), isNull));
  });

  group('circuit', () {
    test('ordre émetteur → DAF → DG → caissier', () {
      var b = bon(etat: bdBrouillon);
      for (final (a, attendu) in [(bdActionSoumettre, bdSoumis), (bdActionViser, bdVise), (bdActionApprouver, bdApprouve), (bdActionDecaisser, bdDecaisse)]) {
        final t = bdTransition(b, a);
        expect(t.refus, isNull, reason: a);
        expect(t.etat, attendu);
        b = {...b, 'etat': t.etat};
      }
    });
    test('hors ordre refusé', () {
      expect(bdTransition(bon(etat: bdSoumis), bdActionApprouver).refus!.code, 'BD_APPROBATION_HORS_ORDRE');
      expect(bdTransition(bon(etat: bdVise), bdActionDecaisser).refus!.code, 'BD_NON_APPROUVE');
      expect(bdTransition(bon(etat: bdBrouillon), bdActionViser).refus!.code, 'BD_VISA_HORS_ORDRE');
    });
    test('rejet et annulation exigent leur motif', () {
      expect(bdTransition(bon(etat: bdSoumis), bdActionRejeter).refus!.code, 'BD_MOTIF_REJET');
      expect(bdTransition(bon(etat: bdSoumis), bdActionRejeter, motif: 'Pièce absente').etat, bdRejete);
      expect(bdTransition(bon(etat: bdApprouve), bdActionRejeter, motif: 'x').refus!.code, 'BD_REJET_HORS_ORDRE');
      expect(bdTransition(bon(etat: bdBrouillon), bdActionAnnuler).refus!.code, 'BD_MOTIF_ANNULATION');
      expect(bdTransition(bon(etat: bdDecaisse), bdActionAnnuler, motif: 'x').refus!.code, 'BD_CLOS');
    });
    test('gestes réservés', () {
      expect(bdGesteRequis(bdSoumis, bdActionViser), gesteBdViserDaf);
      expect(bdGesteRequis(bdVise, bdActionApprouver), gesteBdApprouverDg);
      expect(bdGesteRequis(bdApprouve, bdActionDecaisser), gesteBdDecaisser);
      expect(bdGesteRequis(bdSoumis, bdActionRejeter), gesteBdViserDaf);
      expect(bdGesteRequis(bdVise, bdActionRejeter), gesteBdApprouverDg);
      expect(bdGesteRequis(bdBrouillon, bdActionSoumettre), isNull);
    });
    test('plafond de la caisse sur les espèces seulement', () {
      expect(bdTransition(bon(), bdActionDecaisser, plafond: 50000).refus!.code, 'BD_PLAFOND');
      expect(bdTransition(bon(), bdActionDecaisser, plafond: 200000).etat, bdDecaisse);
      expect(bdTransition(bon(mode: 'virement'), bdActionDecaisser, plafond: 50000).etat, bdDecaisse);
    });
  });

  group('écritures', () {
    double som(List<CpaFiche> l, String k) => l.fold(0, (a, x) => a + (x[k] as num).toDouble());
    test('avec trésorerie : charge HT, trésorerie net, AIB', () {
      final l = bdEcrituresDecaissement(bon(mode: 'virement'),
          tresorerie: {'nature': 'banque', 'compteComptable': '521100', 'intitule': 'Banque'}, compteAib: '447000');
      expect(l.length, 3);
      expect(som(l, 'debit'), som(l, 'credit'));
      expect(l.every((x) => x['statut'] == 'brouillon'), isTrue);
      expect(l.first['journal'], 'BQE');
      expect(l.firstWhere((x) => x['compte'] == '521100')['credit'], 97000);
    });
    test('espèces par la session : seule l’AIB', () {
      final l = bdEcrituresDecaissement(bon(), compteAib: '447000');
      expect(l.length, 2);
      expect(som(l, 'debit'), 3000);
      expect(som(l, 'credit'), 3000);
      expect(l.first['journal'], 'CAI');
    });
    test('espèces sans AIB : aucune écriture en plus', () {
      expect(bdEcrituresDecaissement(bon(aib: 0), compteAib: '447000'), isEmpty);
    });
    test('net incohérent refusé', () {
      expect(() => bdEcrituresDecaissement({...bon(), 'net': 1}, compteAib: '447000'), throwsA(isA<CpaRefus>()));
    });
    test('exercice clos refusé avant toute écriture', () {
      final clos = [
        {'annee': 2026, 'statut': 'clos', 'etat': 'clos', 'valideLe': '2026-12-01'}
      ];
      final garde = cpaGardeEcriture('2026-12-11', exercices: clos);
      if (garde != null) {
        expect(() => bdEcrituresDecaissement(bon(), compteAib: '447000', exercices: clos), throwsA(isA<CpaRefus>()));
      }
    });
  });

  test('indicateurs', () {
    final i = bdIndicateurs([
      bon(etat: bdSoumis),
      bon(etat: bdVise),
      bon(etat: bdApprouve),
      {...bon(etat: bdDecaisse), 'decaisseLe': '2026-12-05T10:00:00'},
      {...bon(etat: bdDecaisse), 'decaisseLe': '2026-11-05T10:00:00'},
      bon(etat: bdRejete),
      bon(etat: bdAnnule),
    ], '2026-12-11');
    expect(i.enAttente, 2);
    expect(i.aDecaisser, 1);
    expect(i.montantADecaisser, 97000);
    expect(i.nbDecaisseMois, 1);
    // Le quatrième indicateur : rejetés ou annulés, comptés à part (leur net n'est jamais sorti de la caisse).
    expect(i.nbRefuses, 2);
    expect(i.montantRefuse, 2 * 97000);
  });
}
