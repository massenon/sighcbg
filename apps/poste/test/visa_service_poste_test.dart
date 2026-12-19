import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/core/service_parametres.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/donnees/visa_service_poste.dart';

typedef M = Map<String, Object?>;

/// LE VISA DU CHEF DE SERVICE BRANCHÉ AU POSTE (Direction, 07/12/2026) : paramètre inactif, rien ne change ; actif, « Viser » n'est offert qu'au chef du service de la pièce
/// (geste `viser_service`), la validation finale est refusée sans visa (refus nommé), et le visa posé la lève — pour les besoins, les propositions de planning, les heures
/// supplémentaires et les congés.
void main() {
  final jour = DateTime(2026, 12, 7, 9);

  Magasin magasin() => Magasin({
        parCollectionParametres: <M>[],
        parCollectionUsages: <M>[],
        'audit': <M>[],
        'personnel': <M>[
          {'id': 'A1', 'statut': 'actif', 'nomComplet': 'ESSAI Chef', 'service': 'Laboratoire'},
          {'id': 'A2', 'statut': 'actif', 'nomComplet': 'ESSAI Agent', 'service': 'Laboratoire'},
        ],
        'postes': <M>[],
        'secteurs': <M>[
          {'id': 'SEC-LAB', 'libelle': 'Laboratoire', 'statut': 'actif', 'chefs': [
            {'agent': 'ESSAI Chef', 'depuis': '2026-01-01'}
          ]}
        ],
        'besoins': <M>[
          {'id': 'B1', 'reference': 'BEB-2026-0001', 'service': 'Laboratoire', 'statut': 'actif'}
        ],
        'propositionsPlanning': <M>[
          {'id': 'P1', 'employeId': 'A2', 'etat': 'proposee', 'statut': 'actif'}
        ],
        'heuresSup': <M>[
          {'id': 'H1', 'reference': 'HS-0001', 'service': 'Laboratoire', 'statut': 'actif'}
        ],
        'conges': <M>[
          {'id': 'C1', 'reference': 'CG-0001', 'employeId': 'A2', 'statutConge': 'en_attente', 'statut': 'actif'}
        ],
      });

  final gestes = DroitsGestes(fiches: [
    {'role': 'chef_labo', 'droitsGestes': {gesteViserService: true}},
  ]);

  void activer(Magasin m) {
    final r = serviceParametres(m, auteur: () => 'Direction', horloge: () => jour).regler(visaCleActif, true, '2026-12-01', motif: 'Décision de la Direction');
    expect(r.ok, isTrue, reason: '${r.refus}');
  }

  test('paramètre inactif (défaut) : aucune commande « Viser », aucune validation refusée', () {
    final m = magasin();
    expect(visaServiceActif(m, jour), isFalse);
    for (final col in visaCollectionsConcernees) {
      final piece = m.collection(col).toutes.first;
      expect(visaRefusValidationFinalePoste(m, col, piece, jour), isNull, reason: col);
      expect(visaOffert(m, col, piece, role: 'chef_labo', agent: 'ESSAI Chef', gestes: gestes, date: jour), isFalse, reason: col);
    }
  });

  test('paramètre actif : validation finale refusée sans visa ; « Viser » offert au seul chef du service ; le visa lève le refus', () {
    final m = magasin();
    activer(m);
    expect(visaServiceActif(m, jour), isTrue);
    for (final col in visaCollectionsConcernees) {
      final piece = m.collection(col).toutes.first;
      expect(visaRefusValidationFinalePoste(m, col, piece, jour)?.code, visaCodeRequis, reason: col);
      expect(visaOffert(m, col, piece, role: 'chef_labo', agent: 'ESSAI Chef', gestes: gestes, date: jour), isTrue, reason: '$col : le chef du service');
      expect(visaOffert(m, col, piece, role: 'chef_labo', agent: 'ESSAI Agent', gestes: gestes, date: jour), isFalse, reason: '$col : pas chef');
      expect(visaOffert(m, col, piece, role: 'agent', agent: 'ESSAI Chef', gestes: gestes, date: jour), isFalse, reason: '$col : sans le geste');
      final refus = viserPieceService(m, col, piece['id'], role: 'chef_labo', agent: 'ESSAI Agent', gestes: gestes, maintenant: jour);
      expect(refus.refus?.code, visaCodePasChef, reason: col);
      final r = viserPieceService(m, col, piece['id'], role: 'chef_labo', agent: 'ESSAI Chef', gestes: gestes, maintenant: jour);
      expect(r.refus, isNull, reason: col);
      final visee = m.collection(col).parId(piece['id'])!;
      expect(visee['visaServicePar'], 'ESSAI Chef');
      expect(visee['visaServiceService'], 'Laboratoire', reason: '$col : le service de la pièce, ou celui de l’agent');
      expect(visaRefusValidationFinalePoste(m, col, visee, jour), isNull, reason: '$col : visée, la validation finale passe');
      expect(visaOffert(m, col, visee, role: 'chef_labo', agent: 'ESSAI Chef', gestes: gestes, date: jour), isFalse, reason: '$col : déjà visée');
    }
    expect(m.collection('audit').toutes.where((a) => a['action'] == 'Visa du chef de service'), hasLength(4));
  });
}
