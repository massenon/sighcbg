// LES COMPLÉMENTS DE LA MATERNITÉ (décisions de l'utilisateur du 10/12/2026). Vecteurs : test/vecteurs/mat_complements_1012.json.
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

import 'aide_vecteurs.dart';

void main() {
  final v = lireVecteurs('mat_complements_1012');

  group('naissances : plus de deux enfants, mort-né frais ou macéré', () {
    for (final c in liste(v['enfants'])) {
      test('${c['nom']}', () {
        final r = matEnfantsDeAccouchement((c['accouchement']! as Map).cast<String, Object?>());
        final a = liste(c['attendu']);
        expect(r.length, a.length);
        for (var i = 0; i < a.length; i++) {
          expect(r[i].rang, a[i]['rang']);
          expect(r[i].sexe, a[i]['sexe']);
          expect(r[i].poids?.toDouble(), (a[i]['poids'] as num?)?.toDouble());
          expect(r[i].vivant, a[i]['vivant']);
          expect(r[i].mortNeType, a[i]['mortNeType']);
        }
      });
    }
    for (final c in liste(v['issues'])) {
      test('issue « ${c['attendu']} »', () => expect(matLibelleIssueNaissance((c['naissance']! as Map).cast<String, Object?>()), c['attendu']));
    }
  });

  group('CPN : alerte de pré-éclampsie sur les bornes réglées', () {
    for (final c in liste(v['preEclampsie'])) {
      test('${c['nom']}', () {
        final r = matAlertePreEclampsieCpn(
            tas: c['tas'], tad: c['tad'], proteinurie: c['proteinurie'], reglageBornes: c['reglage'], patient: (c['patiente']! as Map).cast<String, Object?>(), jour: DateTime(2026, 12, 10));
        final a = (c['attendu']! as Map).cast<String, Object?>();
        expect(r.motif != null, a['alerte'], reason: '${r.motif}');
        expect(r.bornesReglees, a['bornesReglees']);
        if (a['contient'] != null) expect(r.motif, contains('${a['contient']}'));
      });
    }
  });

  group('PTME : code confidentiel', () {
    for (final c in liste(v['codesPtme'])) {
      test('${c['nom']}', () {
        final r = matCodeConfidentielPtme(liste(c['existants']), DateTime.parse('${c['date']}'), format: '${c['format']}');
        final a = (c['attendu']! as Map).cast<String, Object?>();
        expect(r.code, a['code']);
        expect(r.rang, a['rang']);
      });
    }
  });

  group('imputation analytique de la maternité (RG-10 : l’écriture reste équilibrée)', () {
    final imp = (v['imputation']! as Map).cast<String, Object?>();
    final comptes = matComptesProduits('${imp['comptes']}');
    for (final c in liste(imp['cas'])) {
      test('${c['nom']}', () {
        final r = matImputerProduitsMaternite(liste(c['ecriture']),
            facture: (c['facture']! as Map).cast<String, Object?>(), comptes: comptes, sejourMaternite: c['sejourMaternite'] == true);
        final a = liste(c['attendu']);
        expect(r.length, a.length);
        for (var i = 0; i < a.length; i++) {
          expect(r[i]['compte'], a[i]['compte'], reason: 'ligne $i');
          expect((r[i]['debit']! as num).toDouble(), (a[i]['debit']! as num).toDouble(), reason: 'ligne $i débit');
          expect((r[i]['credit']! as num).toDouble(), (a[i]['credit']! as num).toDouble(), reason: 'ligne $i crédit');
          expect(r[i]['centreCout'], a[i]['centreCout'], reason: 'ligne $i centre');
        }
        final d = r.fold<num>(0, (s, x) => s + (x['debit']! as num)), cr = r.fold<num>(0, (s, x) => s + (x['credit']! as num));
        expect(d, cr, reason: 'équilibrée');
      });
    }
  });

  group('dossier obstétrical : Rhésus, utérus cicatriciel, GHR, référence', () {
    for (final c in liste(v['rhesus'])) {
      test('mère ${c['mere']} / procréateur ${c['procreateur']}', () => expect(matAlerteRhesus(groupeMere: c['mere'], groupeProcreateur: c['procreateur']) != null, c['alerte']));
    }
    test('utérus cicatriciel', () {
      expect(matAlerteUterusCicatriciel(0), isNull);
      expect(matAlerteUterusCicatriciel('2'), contains('2 césarienne'));
    });
    test('GHR et référence : refus nommés', () {
      expect(matRefusMarquerGhr('')?.code, 'MOTIF_GHR_REQUIS');
      expect(matRefusMarquerGhr('Pré-éclampsie'), isNull);
      expect(matRefusReference(structure: '', motif: 'x')?.code, 'STRUCTURE_REQUISE');
      expect(matRefusReference(structure: 'CHU', motif: '')?.code, 'MOTIF_REFERENCE_REQUIS');
      expect(matRefusReference(structure: 'CHU', motif: 'Dystocie'), isNull);
    });
  });

  group('stock : sortie FEFO d’un soin (RG-03, RG-05)', () {
    final produits = [
      {'id': 'PR1', 'designation': 'Vaccin d’essai', 'stockDetail': 3, 'stockGros': 0, 'stock': 3, 'cump': 500}
    ];
    final lots = [
      {'id': 'LT2', 'produitId': 'PR1', 'numeroLot': 'B-2', 'datePeremption': '2027-06-30', 'quantiteRestante': 2, 'statut': 'actif'},
      {'id': 'LT1', 'produitId': 'PR1', 'numeroLot': 'A-1', 'datePeremption': '2027-01-31', 'quantiteRestante': 1, 'statut': 'actif'},
      {'id': 'LT0', 'produitId': 'PR1', 'numeroLot': 'Z-0', 'datePeremption': '2026-11-30', 'quantiteRestante': 5, 'statut': 'actif'},
    ];
    StkFiche? lotDe(String id) => lots.firstWhere((l) => l['id'] == id);
    test('le premier lot à périmer (non périmé) sort d’abord ; le mouvement porte le circuit du soin', () {
      final s = stkSortieSoinFefo(
          produitId: 'PR1', quantite: 1, produits: produits, lots: lots, mouvementsExistants: const [], destination: 'Nouveau-né d’essai', justificatif: 'VNN-1', circuit: 'soins_maternite', libelle: 'Vaccination du nouveau-né', instant: '2026-12-10T08:00:00Z', utilisateur: 'U');
      expect(stkLotsServis(s.lignes), 'A-1');
      expect(s.mouvements.single['circuit'], 'soins_maternite');
      expect(s.mouvements.single['typeLabel'], 'Vaccination du nouveau-né');
      expect(s.lots.single.id, 'LT1');
      expect(lotDe('LT1'), isNotNull);
    });
    test('RG-03 : plus que le stock de détail, rien ne sort', () {
      expect(
          () => stkSortieSoinFefo(
              produitId: 'PR1', quantite: 4, produits: produits, lots: lots, mouvementsExistants: const [], destination: 'x', justificatif: 'y', circuit: 'soins_maternite', libelle: 'z', instant: '2026-12-10T08:00:00Z', utilisateur: 'U'),
          throwsA(isA<StkRefus>().having((e) => e.code, 'code', 'STOCK_INSUFFISANT')));
    });
  });
}
