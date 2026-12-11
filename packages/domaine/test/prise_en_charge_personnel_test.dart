// LA PRISE EN CHARGE DU PERSONNEL (Direction, 06/12/2026) : soins gratuits, hors comptabilité (ni chiffre d'affaires, ni créance, ni écriture), mais traçables.
// Vecteurs : test/vecteurs/prise_en_charge_personnel.json.
import 'dart:convert';
import 'dart:io';

import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

Map<String, Object?> _m(Object? o) => (o as Map).cast<String, Object?>();
List<Map<String, Object?>> _l(Object? o) => [for (final x in (o as List? ?? const [])) _m(x)];

void main() {
  final v = _m(jsonDecode(File('test/vecteurs/prise_en_charge_personnel.json').readAsStringSync()));

  group('imputation : le chiffre d’affaires d’une pièce est son total moins la part du personnel', () {
    for (final c in _l(v['imputation'])) {
      test('${c['nom']}', () {
        final f = _m(c['facture']);
        expect(partPersonnelDeLaPiece(f), c['partPersonnel']);
        expect(montantImputeDeLaPiece(f), c['impute']);
      });
    }

    test('le chiffre d’affaires d’un jeu de pièces est la somme des montants imputés ; le champ calculé ne touche pas la pièce', () {
      final fs = [for (final c in _l(v['imputation'])) _m(c['facture'])];
      final attendu = _l(v['imputation']).fold<num>(0, (a, c) => a + (c['impute'] as num));
      expect(chiffreAffairesImpute(fs), attendu);
      final vues = avecMontantImpute(fs);
      expect(vues.fold<num>(0, (a, f) => a + (f[champMontantImpute] as num)), attendu);
      expect(fs.every((f) => !f.containsKey(champMontantImpute)), isTrue);
    });
  });

  group('écritures d’encaissement : la part du personnel n’y entre jamais, la pièce reste équilibrée (RG-10)', () {
    for (final c in _l(v['ecritures'])) {
      test('${c['nom']}', () {
        final f = _m(c['facture']);
        // Vecteurs écrits avec l'ancien plan (part assurée au 411110) : le référentiel SYSCOHADA du 07/12/2026 la porte au compte de la compagnie (cpa_syscohada_test.dart).
        final e = ecritureEncaissementSur(f, (c['montantRegle'] as num).toDouble(), '2026-12-06', const [], compteCreanceCompagnie: compteClientsAssurance);
        // Comptes validés par le comptable (07/12/2026) : la caisse des vecteurs (571000) est la caisse en vigueur (`compteCaisse`).
        expect([
          for (final x in e) {'compte': x['compte'], 'debit': x['debit'], 'credit': x['credit']}
        ], [
          for (final x in _l(c['attendu'])) {...x, if (x['compte'] == '571000') 'compte': compteCaisse}
        ]);
        final debit = e.fold<num>(0, (a, x) => a + (x['debit'] as num)), credit = e.fold<num>(0, (a, x) => a + (x['credit'] as num));
        expect(debit, credit, reason: 'RG-10');
        // Le produit écrit ne dépasse jamais le montant imputé de la pièce : la valeur servie au personnel n'est nulle part.
        final produit = e.where((x) => x['compte'] == comptePrestations).fold<num>(0, (a, x) => a + (x['credit'] as num));
        expect(produit <= montantImputeDeLaPiece(f), isTrue);
        final pers = partPersonnelDeLaPiece(f);
        if (pers > 0) expect(e.any((x) => x['debit'] == pers || x['credit'] == pers), isFalse, reason: 'aucune ligne du montant de la part du personnel');
      });
    }

    test('valoriser une ligne d’une pièce du personnel n’écrit rien : la part va au personnel, pas au patient ni à un compte', () {
      final f = _m(_l(v['etat'] is Map ? _m(v['etat'])['factures'] : null).firstWhere((x) => x['id'] == 'f6'));
      final r = valoriserLigne(f, 'L002', const PrixValorisation(prixUnitaire: 1500, regle: 'a_la_date'), utilisateur: 'Essai', maintenant: '2026-12-06T10:00:00.000');
      expect(r.refusCode, isNull, reason: '${r.refus}');
      expect(r.ecritures, isEmpty);
      expect(r.facture!['partPatient'], 0);
      expect(r.facture!['reliquat'], 0);
      expect(partPersonnelDeLaPiece(r.facture!), 2300);
      expect(montantImputeDeLaPiece(r.facture!), 0);
    });
  });

  group('avoir : il ne contre-passe que ce qui a été imputé', () {
    for (final c in _l(v['avoirs'])) {
      test('${c['nom']}', () {
        final f = _m(c['facture']);
        final deja = (c['deja'] as num).toDouble();
        AvoirEmis emettre() => emettreAvoir(
              facture: f,
              idAvoir: 'av-essai',
              lignes: _l(c['lignes']),
              motif: 'Erreur de saisie',
              jour: '2026-12-06',
              utilisateur: 'Essai',
              avoirs: [
                if (deja > 0) {'id': 'av-0', 'factureId': f['id'], 'montant': deja, 'reference': 'AVR-2026-00001', 'date': '2026-12-05'}
              ],
            );
        if (c['code'] == null) {
          final a = emettre();
          expect(a.avoir['montant'], c['montant']);
          final debit = a.ecritures.fold<num>(0, (s, x) => s + (x['debit'] as num)), credit = a.ecritures.fold<num>(0, (s, x) => s + (x['credit'] as num));
          expect(debit, credit, reason: 'RG-10');
        } else {
          expect(
              emettre,
              throwsA(isA<RefusAvoir>()
                  .having((r) => r.code, 'code', c['code'])
                  .having((r) => r.motif, 'motif', allOf(contains('${f['numero']}'), contains('personnel')))));
        }
      });
    }
  });

  group('état « Prises en charge du personnel » : traçable par période, agent, service et type de prestation', () {
    final e = _m(v['etat']);
    final factures = _l(e['factures']), personnel = _l(e['personnel']);
    for (final c in _l(e['cas'])) {
      test('${c['nom']}', () {
        final fl = _m(c['filtre']);
        final lignes = lignesPrisesEnChargePersonnel(factures,
            personnel: personnel, du: '${fl['du'] ?? ''}', au: '${fl['au'] ?? ''}', agent: '${fl['agent'] ?? ''}', service: '${fl['service'] ?? ''}', type: '${fl['type'] ?? ''}');
        expect([for (final l in lignes) l['id']], c['ids']);
        expect(totauxPecPersonnel(lignes).versJson(), c['totaux']);
      });
    }

    test('les regroupements par agent, par service et par type totalisent la même valeur', () {
      final lignes = lignesPrisesEnChargePersonnel(factures, personnel: personnel);
      final g = _m(e['groupes']);
      for (final axe in axesPecPersonnel.keys) {
        final r = groupesPecPersonnel(lignes, axe);
        expect([
          for (final x in r) [x.libelle, x.lignes, x.valeur, x.aValoriser]
        ], g[axe], reason: axe);
        expect(r.fold<num>(0, (a, x) => a + x.valeur), totauxPecPersonnel(lignes).valeur, reason: axe);
      }
    });

    test('une ligne servie sans prix figure sans valeur : « non calculable » n’est pas zéro', () {
      final l = lignesPrisesEnChargePersonnel(factures, personnel: personnel).firstWhere((x) => x['id'] == 'f6:L002');
      expect(l['valeur'], isNull);
      expect(l['aValoriser'], isTrue);
      expect(l['agent'], 'AGENT Troisième');
      expect(l['service'], libelleServiceNonRenseigne);
    });

    test('la valeur tracée et le chiffre d’affaires se complètent : ensemble, le total au tarif des pièces', () {
      final vivantes = [for (final f in factures) if (f['statut'] != 'archive' && f['proforma'] != true) f];
      final total = vivantes.fold<num>(0, (a, f) => a + (f['montantTTC'] as num));
      expect(chiffreAffairesImpute(vivantes) + totauxPecPersonnel(lignesPrisesEnChargePersonnel(factures, personnel: personnel)).valeur, total);
    });
  });
}
