// LE LIEN PRODUIT - ALLERGIE (Direction, 23/11/2026) : un produit déclare les substances / allergènes qu'il touche (`allergenes`) ; la délivrance est refusée, nommément (ALLERGIE_PATIENT),
// quand le patient porte l'une de ces allergies. Comparaison sans casse ni accents ; sans allergène déclaré, ou sans allergie du patient, rien ne change.
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

void main() {
  Map<String, Object?> produit(String id, {Object? allergenes}) => {
        'id': id,
        'code': id,
        'designation': 'PRODUIT $id',
        'unite': 'Boîte',
        'stock': 40,
        'stockDetail': 40,
        'prixAchat': 100,
        'prixVente': 100,
        'cump': 100,
        'seuilAlerte': 2,
        if (allergenes != null) 'allergenes': allergenes,
      };

  group('allergenesEnConflit', () {
    test('l\'intersection, sans casse ni accents ; liste ou texte', () {
      final p = produit('P1', allergenes: ['Pénicilline', 'Sulfamides']);
      expect(allergenesEnConflit(p, {'allergies': ['penicilline']}), ['penicilline']);
      expect(allergenesEnConflit(p, {'allergies': 'Arachide, SULFAMIDES'}), ['SULFAMIDES']);
      expect(allergenesEnConflit(p, {'allergies': ['Latex']}), isEmpty);
      expect(allergenesEnConflit(p, null), isEmpty);
      expect(allergenesEnConflit(produit('P2'), {'allergies': ['Latex']}), isEmpty);
    });

    test('un CONSOMMABLE (conso_medical, petit_materiel) n\'a aucun contrôle d\'allergie à la délivrance (catégorie distincte, 23/11/2026)', () {
      for (final cat in ['conso_medical', 'petit_materiel']) {
        final c = {...produit('C1', allergenes: ['Latex']), 'categorie': cat};
        expect(allergenesEnConflit(c, {'allergies': ['Latex']}), isEmpty, reason: cat);
      }
      final med = {...produit('M1', allergenes: ['Latex']), 'categorie': 'medicament'};
      expect(allergenesEnConflit(med, {'allergies': ['Latex']}), ['Latex']);
    });

    test('la péremption d\'un consommable ne se suit que s\'il existe une date : un lot sans date reste délivrable', () {
      final lots = [
        {'id': 'L1', 'produitId': 'C1', 'quantiteRestante': 10, 'datePeremption': '2026-01-01'},
        {'id': 'L2', 'produitId': 'C1', 'quantiteRestante': 10},
      ];
      expect(lotFefo('C1', lots, '2026-11-23')!['id'], 'L2', reason: 'le lot périmé est écarté, le lot sans date reste délivrable');
      expect(lotFefo('C1', [lots.last], '2026-11-23')!['id'], 'L2');
    });

    test('catégorie de garantie : « consommable » est distincte de « médicament », réglée séparément dans la convention', () {
      expect(categorieLigne('consommable', 'Gants stériles'), 'consommable');
      expect(categorieLigne('medicament', 'Paracétamol'), 'medicament');
    });
  });

  group('la délivrance s\'appuie sur le lien', () {
    final ordonnance = {
      'id': 'O1',
      'numero': 'ORD-2026-00001',
      'patient': 'TEST Patient',
      'factureId': 'F1',
      'statutPaiement': 'soldee',
      'statutDispensation': 'en_attente',
      'medicaments': [
        {'produitId': 'P1', 'produit': 'PRODUIT P1', 'quantite': 2, 'prix': 100, 'total': 200},
      ],
    };
    final facture = {
      'id': 'F1',
      'ordonnanceId': 'O1',
      'lignes': [
        {'id': 'L001', 'categorie': 'medicament', 'designation': 'PRODUIT P1', 'produitId': 'P1', 'quantite': 2, 'montant': 200, 'partPatient': 200, 'statutPaiement': 'paye'},
      ],
    };

    DelivranceLignes delivrer(Map<String, Object?> prod, Map<String, Object?>? patient) => delivrerLignes(
        ordonnance: ordonnance,
        facture: facture,
        produits: [prod],
        taches: const [],
        mouvementsExistants: const [],
        patient: patient,
        methode: 'prixVente',
        utilisateur: 'Agent de la pharmacie',
        instant: '2026-11-23T09:00:00.000');

    test('le patient porte l\'allergie : refus nommé, rien n\'est écrit', () {
      try {
        delivrer(produit('P1', allergenes: ['Pénicilline']), {'allergies': ['Pénicilline']});
        fail('la délivrance aurait dû être refusée');
      } on RefusDelivrance catch (e) {
        expect(e.motif, startsWith('ALLERGIE_PATIENT'));
        expect(e.motif, contains('PRODUIT P1'));
        expect(e.motif, contains('Geste'));
      }
    });

    test('le patient ne porte pas l\'allergie, ou le produit n\'en déclare aucune : la délivrance passe', () {
      expect(delivrer(produit('P1', allergenes: ['Pénicilline']), {'allergies': ['Latex']}).mouvements, isNotEmpty);
      expect(delivrer(produit('P1'), {'allergies': ['Pénicilline']}).mouvements, isNotEmpty);
      expect(delivrer(produit('P1', allergenes: ['Pénicilline']), null).mouvements, isNotEmpty, reason: 'patient inconnu : pas de conflit établi');
    });
  });
}
