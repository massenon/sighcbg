import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

/// AN (Direction, 23/11/2026) : identité commune par le contenu des budgets, biens et couvertures ; numéros attribués par la mère, références traduites au passage du pont.
void main() {
  group('identité commune par le contenu', () {
    test('budget : exercice, centre, nature ; ni le montant ni le numéro, ni la casse ni les espaces de la nature', () {
      final a = identiteSyncGestion('budgets', {'exercice': 2026, 'centreCout': 'lab', 'nature': 'Charges de fonctionnement', 'prevu': 1, 'reference': 'BG-2026-001'});
      final b = identiteSyncGestion('budgets', {'exercice': 2026, 'centreCout': 'lab', 'nature': '  charges   de fonctionnement ', 'prevu': 9, 'reference': 'BG-2026-PF2-007'});
      expect(a, isNotNull);
      expect(a, startsWith('BUD2026.'));
      expect(b, a);
      expect(identiteSyncGestion('budgets', {'exercice': 2027, 'centreCout': 'lab', 'nature': 'Charges de fonctionnement'}), isNot(a));
      expect(identiteSyncGestion('budgets', {'exercice': 2026, 'centreCout': 'pha', 'nature': 'Charges de fonctionnement'}), isNot(a));
      expect(identiteSyncGestion('budgets', {'exercice': 2026, 'centreCout': 'lab'}), isNull, reason: 'clé incomplète : identité propre au poste, jamais inventée');
    });

    test('bien : désignation, jour d\'acquisition, valeur', () {
      final a = identiteSyncGestion('immobilisations', {'designation': 'Autoclave', 'dateAcquisition': '2025-03-01', 'valeurAcquisition': 1500000, 'reference': 'IM-001'});
      expect(identiteSyncGestion('immobilisations', {'designation': 'autoclave ', 'dateAcquisition': '2025-03-01T00:00:00.000', 'valeurAcquisition': 1500000, 'reference': 'IM-PF1-009'}), a);
      expect(identiteSyncGestion('immobilisations', {'designation': 'Autoclave', 'dateAcquisition': '2025-03-01', 'valeurAcquisition': 1500001}), isNot(a));
      expect(identiteSyncGestion('immobilisations', {'designation': '', 'dateAcquisition': '2025-03-01'}), isNull);
    });

    test('couverture : l\'assuré par son identité de synchronisation (pas son identifiant local) et la date d\'effet', () {
      final a = identiteSyncGestion('couverturesAssurance', {'patientId': 'PAT00012', 'debut': '2026-11-01'}, patientSync: 'F1-PAT00012');
      final b = identiteSyncGestion('couverturesAssurance', {'patientId': 'F1-PAT00012', 'debut': '2026-11-01'}, patientSync: 'F1-PAT00012');
      expect(b, a);
      expect(identiteSyncGestion('couverturesAssurance', {'patientId': 'PAT00012', 'debut': '2026-12-01'}, patientSync: 'F1-PAT00012'), isNot(a));
      expect(identiteSyncGestion('couverturesAssurance', {'debut': '2026-11-01'}), isNull);
    });

    test('une autre collection n\'a pas d\'identité par le contenu', () {
      expect(identiteSyncGestion('patients', {'code': 'X'}), isNull);
      expect(collectionsIdentiteContenu, {'budgets', 'immobilisations', 'couverturesAssurance'});
    });
  });

  group('références provisoires du fileul, définitives de la mère', () {
    test('budget : BG-<exercice>-P<poste>-nnn, rang suivant par poste ; bien : IM-P<poste>-nnn', () {
      expect(gestionReferenceProvisoirePoste('compta.budgets', annee: 2026, poste: 'F1', fiches: const []), 'BG-2026-PF1-001');
      expect(gestionReferenceProvisoirePoste('compta.budgets', annee: 2026, poste: 'F1', fiches: [{'reference': 'BG-2026-PF1-001'}, {'reference': 'BG-2026-PF2-005'}, {'reference': 'BG-2027-PF1-009'}]), 'BG-2026-PF1-002');
      expect(gestionReferenceProvisoirePoste('compta.immobilisations', poste: 'F1', fiches: [{'reference': 'IM-PF1-004'}, {'reference': 'IM-012'}]), 'IM-PF1-005');
    });

    test('une provisoire se reconnaît, une définitive non ; l\'année est celle de l\'exercice', () {
      expect(gestionReferenceProvisoire('BG-2026-PF1-001'), isTrue);
      expect(gestionReferenceProvisoire('IM-PF1-001'), isTrue);
      expect(gestionReferenceProvisoire('BG-2026-001'), isFalse);
      expect(gestionReferenceProvisoire('IM-001'), isFalse);
      expect(gestionAnneeProvisoire('BG-2026-PF1-001'), 2026);
      expect(gestionAnneeProvisoire('IM-PF1-001'), isNull);
    });

    test('sans poste (autonome, mère) : le numéro suivant de la série ; avec : la provisoire', () {
      final b = <Map<String, Object?>>[{'reference': 'BG-2026-003'}];
      expect(gestionReferenceSuivante('compta.budgets', annee: 2026, fiches: b), 'BG-2026-004');
      expect(gestionReferenceSuivante('compta.budgets', annee: 2026, poste: 'F1', fiches: b), 'BG-2026-PF1-001');
    });

    test('la mère donne le rang définitif au-dessus du plus grand rang définitif, les provisoires et les autres exercices ne comptent pas ; une définitive ne se réécrit pas', () {
      final refs = ['BG-2026-003', 'BG-2026-011', 'BG-2026-PF1-020', 'BG-2025-099'];
      expect(gestionReferenceDefinitiveDe('budgets', {'reference': 'BG-2026-PF2-001'}, refs), 'BG-2026-012');
      expect(gestionReferenceDefinitiveDe('budgets', {'reference': 'BG-2027-PF2-001'}, refs), 'BG-2027-001');
      expect(gestionReferenceDefinitiveDe('budgets', {'reference': 'BG-2026-007'}, refs), isNull);
      expect(gestionReferenceDefinitiveDe('immobilisations', {'reference': 'IM-PF1-001'}, ['IM-001', 'IM-014', 'IM-PF1-002']), 'IM-015');
      expect(gestionReferenceDefinitiveDe('couverturesAssurance', {'reference': 'IM-PF1-001'}, refs), isNull);
    });
  });

  group('traduction au passage du pont', () {
    test('l\'action qui désigne un budget par sa référence provisoire désigne sa définitive ; une action déjà définitive ou sans budget n\'est pas touchée', () {
      final budgets = [
        {'reference': 'BG-2026-012', 'referenceProvisoire': 'BG-2026-PF2-001'},
        {'reference': 'BG-2026-013'},
        {'reference': 'BG-2026-PF3-001', 'referenceProvisoire': 'BG-2026-PF3-001'},
      ];
      final actions = [
        {'id': 'A1', 'budgetReference': 'BG-2026-PF2-001'},
        {'id': 'A2', 'budgetReference': 'BG-2026-013'},
        {'id': 'A3'},
        {'id': 'A4', 'budgetReference': ' BG-2026-PF2-001 '},
        {'id': 'A5', 'budgetReference': 'BG-2026-PF3-001'},
      ];
      final t = gestionTraductionsBudget(budgets, actions);
      expect([for (final x in t) '${x.id}>${x.reference}'], ['A1>BG-2026-012', 'A4>BG-2026-012']);
    });
  });
}
