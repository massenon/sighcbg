import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

/// Propositions de planning saisies par le responsable à la place de l'agent (Direction, 01/12/2026) : règles pures et refus nommés.
void main() {
  final agent = {'id': 'EMP01', 'nomComplet': 'Agent Un', 'statut': 'actif'};
  Map<String, Object?> prop({String etat = 'proposee', bool pourLeCompte = true, String par = 'Surveillant X'}) => {
        'id': 'PPL1', 'employeId': 'EMP01', 'etat': etat, 'statut': 'actif', if (pourLeCompte) ...{'saisiPourLeCompte': true, 'proposePar': par},
      };

  group('saisie pour le compte', () {
    test('le détenteur du droit d\'encadrer peut saisir pour un autre agent', () {
      expect(peutSaisirPourAgentRh(role: 'surveillant', agent: agent, moiId: 'EMP99'), isNull);
    });
    test('un agent simple ne saisit pas pour autrui (SAISIE_RESERVEE)', () {
      expect(peutSaisirPourAgentRh(role: 'medecin', agent: agent, moiId: 'EMP99')?.code, 'SAISIE_RESERVEE');
    });
    test('agent inconnu ou archivé : AGENT_INTROUVABLE ; soi-même : SAISIE_POUR_SOI', () {
      expect(peutSaisirPourAgentRh(role: 'surveillant', agent: null)?.code, 'AGENT_INTROUVABLE');
      expect(peutSaisirPourAgentRh(role: 'surveillant', agent: {...agent, 'statut': 'archive'})?.code, 'AGENT_INTROUVABLE');
      expect(peutSaisirPourAgentRh(role: 'surveillant', agent: agent, moiId: 'EMP01')?.code, 'SAISIE_POUR_SOI');
    });
    test('les marques de traçabilité et la phrase du journal', () {
      expect(marquesSaisiePourLeCompteRh(agent: agent, acteur: 'Surveillant X'), {'proposePar': 'Surveillant X', 'pourAgent': 'Agent Un', 'saisiPourLeCompte': true});
      expect(phraseSaisiePourLeCompteRh('Surveillant X', 'Agent Un'), 'Proposition saisie par Surveillant X pour le compte de Agent Un');
    });
  });

  group('modifier et archiver', () {
    test('une proposition à valider se modifie', () {
      expect(peutModifierPropositionRh(proposition: prop(), role: 'surveillant'), isNull);
    });
    test('validée, refusée ou retirée : PROPOSITION_FIGEE ; archivée : PROPOSITION_INTROUVABLE', () {
      for (final e in ['validee', 'refusee', 'annulee']) {
        expect(peutModifierPropositionRh(proposition: prop(etat: e), role: 'surveillant')?.code, 'PROPOSITION_FIGEE', reason: e);
      }
      expect(peutModifierPropositionRh(proposition: {...prop(), 'statut': 'archive'}, role: 'surveillant')?.code, 'PROPOSITION_INTROUVABLE');
      expect(peutModifierPropositionRh(proposition: null, role: 'surveillant')?.code, 'PROPOSITION_INTROUVABLE');
    });
    test('un agent simple ne modifie pas (SAISIE_RESERVEE)', () {
      expect(peutModifierPropositionRh(proposition: prop(), role: 'medecin')?.code, 'SAISIE_RESERVEE');
    });
    test('archiver exige le motif, rend les marques ; une proposition tranchée ne s\'archive pas', () {
      final sans = archiverPropositionRh(proposition: prop(), role: 'surveillant', motif: ' ', aujourdhui: '2026-12-01', acteur: 'Surveillant X');
      expect(sans.refus?.code, 'MOTIF_OBLIGATOIRE');
      final ok = archiverPropositionRh(proposition: prop(), role: 'surveillant', motif: 'Doublon', aujourdhui: '2026-12-01', acteur: 'Surveillant X');
      expect(ok.refus, isNull);
      expect(ok.patch, {'motifArchivage': 'Doublon', 'archiveLe': '2026-12-01', 'archivePar': 'Surveillant X'});
      final figee = archiverPropositionRh(proposition: prop(etat: 'validee'), role: 'surveillant', motif: 'x', aujourdhui: '2026-12-01', acteur: 'S');
      expect(figee.refus?.code, 'PROPOSITION_FIGEE');
      expect(figee.refus!.motif, contains('ne s’archive plus'));
    });
  });

  group('trancher sa propre saisie', () {
    test('celui qui a saisi pour le compte peut aussi trancher sa saisie (Direction, 01/12/2026)', () {
      for (final d in ['valider', 'refuser']) {
        expect(peutTrancherPropositionRh(proposition: prop(), role: 'surveillant', decision: d, motif: 'm', acteur: 'Surveillant X'), isNull, reason: d);
      }
    });
    test('un autre habilité tranche ; une proposition normale reste tranchable par son seul habilité', () {
      expect(peutTrancherPropositionRh(proposition: prop(), role: 'surveillant', decision: 'valider', motif: null, acteur: 'Autre'), isNull);
      expect(peutTrancherPropositionRh(proposition: prop(pourLeCompte: false), role: 'surveillant', decision: 'valider', motif: null, acteur: 'Surveillant X'), isNull);
    });
  });
}
