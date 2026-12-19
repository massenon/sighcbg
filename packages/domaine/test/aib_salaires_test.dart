// L'AIB SE SAISIT (décision du 01/12/2026) : un taux GÉNÉRAL sur les salaires, décimal, sans semence (0), appliqué d'office à chaque bulletin et modifiable sur un
// bulletin à valider ; un taux général sur les prestations de service ; le contrôle d'un taux saisi.
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

typedef M = Map<String, Object?>;

void main() {
  final auj = DateTime(2026, 11, 16, 10);
  final agent = <String, Object?>{
    'id': 'E1',
    'matricule': '001',
    'nomComplet': 'AGENT Test',
    'fonction': 'medecin',
    'salaireBase': 200000,
    'dateEmbauche': '2025-09-01',
    'statut': 'actif'
  };

  M version(String cle, Object? valeur, String dateEffet) {
    final r = Parametres.proposer(
        definition: definitionDeParametre(cle), versions: const [], usages: const [], valeur: valeur, dateEffet: dateEffet, auteur: 'RH Test', motif: 'Taux de la clinique');
    expect(r.ok, isTrue, reason: '${r.refus}');
    return {'id': r.valeur!.id, 'statut': 'actif', ...r.valeur!.toJson()};
  }

  group('le contrôle d’un taux saisi', () {
    test('décimal permis (virgule ou point), de 0 à 100, deux décimales au plus', () {
      expect(aibControlerTaux('2,5'), isNull);
      expect(aibControlerTaux(2.5), isNull);
      expect(aibControlerTaux('0'), isNull);
      expect(aibControlerTaux('1,25'), isNull);
      expect(aibControlerTaux('1,255'), startsWith('AIB_TAUX_INVALIDE'));
      expect(aibControlerTaux('101'), startsWith('AIB_TAUX_INVALIDE'));
      expect(aibControlerTaux('-1'), startsWith('AIB_TAUX_INVALIDE'));
      expect(aibControlerTaux('abc'), startsWith('AIB_TAUX_INVALIDE'));
      expect(aibLireTaux('2,5 %'), 2.5);
      expect(aibLibelleTaux(2.5), '2,5 %');
      expect(aibLibelleTaux(5), '5 %');
    });
  });

  group('les deux taux généraux : sans semence, aucun taux inventé', () {
    test('déclarés dans la famille AIB, défaut 0', () {
      for (final cle in [aibCleTauxSalaires, aibCleTauxPrestations]) {
        final d = definitionDeParametre(cle)!;
        expect([d.famille, d.defaut, d.type], ['bareme_aib', 0, TypeParametre.nombre], reason: cle);
      }
      expect(aibTauxGeneralA(const [], aibCleTauxPrestations, '2026-11-16'), 0);
      expect(aibTauxGeneralA([version(aibCleTauxPrestations, 2.5, '2026-11-01')], aibCleTauxPrestations, '2026-11-16'), 2.5);
      expect(aibTauxGeneralA([version(aibCleTauxPrestations, 2.5, '2026-11-01')], aibCleTauxPrestations, '2026-10-31'), 0, reason: 'avant sa date d’effet');
    });
  });

  group('l’AIB sur les salaires', () {
    test('sans taux réglé : aucune AIB, le bulletin garde sa forme', () {
      final c = paiCalculer(agent, 2026, 10, const PaiEntrees(), auj);
      expect(c.aib, 0);
      final f = paiBulletinDe(c, 'BUL-1', genereePar: 'RH', dateGeneration: '2026-11-16');
      expect(f.containsKey('aib'), isFalse);
      expect(f.containsKey('aibTaux'), isFalse);
    });

    test('un taux général de 2,5 % s’applique d’office au brut après sanction et réduit le net', () {
      final sans = paiCalculer(agent, 2026, 10, const PaiEntrees(), auj);
      final c = paiCalculer(agent, 2026, 10, PaiEntrees(parametres: [version(aibCleTauxSalaires, 2.5, '2026-11-01')]), auj);
      expect(c.aibTaux, 2.5);
      expect(c.aib, 5000);
      expect(c.totalRetenues, sans.totalRetenues + 5000);
      expect(c.net, sans.net - 5000);
      final f = paiBulletinDe(c, 'BUL-1', genereePar: 'RH', dateGeneration: '2026-11-16');
      expect([f['aibTaux'], f['aib']], [2.5, 5000]);
      expect((f['tauxPaie'] as Map)['aibSalaires'], 2.5, reason: 'le bulletin porte le taux qui l’a calculé');
      final octobre = paiCalculer(agent, 2026, 9, PaiEntrees(parametres: [version(aibCleTauxSalaires, 2.5, '2026-11-01')]), auj);
      expect(octobre.aib, 0, reason: 'un bulletin d’une période antérieure à la date d’effet n’en a pas');
    });

    test('le taux d’UN bulletin à valider se modifie ; un bulletin validé est figé', () {
      final c = paiCalculer(agent, 2026, 10, PaiEntrees(parametres: [version(aibCleTauxSalaires, 2.5, '2026-11-01')]), auj);
      final f = paiBulletinDe(c, 'BUL-1', genereePar: 'RH', dateGeneration: '2026-11-16');
      final r = paiModifierAibBulletin(f, '1,5');
      expect(r.refus, isNull);
      expect([r.maj!['aibTaux'], r.maj!['aib'], r.maj!['net'], r.maj!['totalRetenues']], [1.5, 3000, (f['net'] as num) + 2000, (f['totalRetenues'] as num) - 2000]);
      expect(paiModifierAibBulletin(f, '0').maj!['aib'], 0);
      expect(paiModifierAibBulletin(f, '200').refus, startsWith('AIB_TAUX_INVALIDE'));
      expect(paiModifierAibBulletin({...f, 'statutBulletin': 'valide'}, '1').refus, startsWith('BULLETIN_FIGE'));
    });
  });

  group('la retenue sur une prestation de service, au taux saisi', () {
    test('décimal permis ; nul, illisible ou sur une base nulle : refus nommés', () {
      final r = cpdRetenueAibAuTauxSaisi(taux: '2,5', base: 200000, date: DateTime(2026, 11, 16));
      expect([r.taux, r.montant, r.situation, r.dateEffet], [2.5, 5000, 'prestation_service', '2026-11-16']);
      expect(() => cpdRetenueAibAuTauxSaisi(taux: '0', base: 200000, date: DateTime(2026, 11, 16)), throwsA(isA<RefusRetenueAib>()));
      expect(() => cpdRetenueAibAuTauxSaisi(taux: 'x', base: 200000, date: DateTime(2026, 11, 16)), throwsA(isA<RefusRetenueAib>()));
      expect(() => cpdRetenueAibAuTauxSaisi(taux: '5', base: 0, date: DateTime(2026, 11, 16)), throwsA(isA<RefusRetenueAib>()));
    });
  });

  group('l’écriture de paie porte l’AIB retenue', () {
    test('crédit du compte de l’AIB retenu ; la pièce reste équilibrée (RG-10)', () {
      final c = paiCalculer(agent, 2026, 10, PaiEntrees(parametres: [version(aibCleTauxSalaires, 2.5, '2026-11-01')]), auj);
      final b = paiBulletinDe(c, 'BUL-1', genereePar: 'RH', dateGeneration: '2026-11-16');
      final p = paiPieceDePaie('Novembre 2026', [b], date: '2026-11-30', ecritures: const [], montantTexte: (n) => '$n', compteAibRetenu: '4478');
      expect(p.ok, isTrue, reason: p.refus);
      expect(p.debit, p.credit);
      final aib = p.fiches.firstWhere((f) => f['compte'] == '4478');
      expect([aib['credit'], aib['debit']], [5000, 0]);
      final sans = paiPieceDePaie('Novembre 2026', [paiBulletinDe(paiCalculer(agent, 2026, 10, const PaiEntrees(), auj), 'BUL-2')], date: '2026-11-30', ecritures: const [], montantTexte: (n) => '$n');
      expect(sans.fiches.any((f) => f['compte'] == '4478'), isFalse, reason: 'sans AIB, aucune ligne');
    });
  });
}
