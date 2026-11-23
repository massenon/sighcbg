import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

/// Décision AV (23/11/2026) : taux de satisfaction (notes 4 ou 5 sur les notes valides), recommandation (« Oui » ou « Plutôt oui »), taux de réponse « non calculable ».
void main() {
  final enquete = <String, Object?>{
    'id': 'E1',
    'questions': [
      {'code': 'Q1', 'type': 'note', 'libelle': 'Accueil'},
      {'code': 'Q2', 'type': 'note', 'libelle': 'Soins'},
      {'code': 'Q_RECO', 'type': 'choix', 'libelle': 'Recommanderiez-vous la clinique ?'},
    ],
  };
  Map<String, Object?> rep(Object? q1, Object? q2, String reco) => {
        'enqueteId': 'E1',
        'date': '2030-01-01',
        'reponses': {'Q1': q1, 'Q2': q2, 'Q_RECO': reco},
      };

  test('satisfaction = notes 4 ou 5 sur les notes VALIDES ; une note vide ou hors 1 à 5 ne compte pas', () {
    final s = qualSatisfaction(enquete, [rep(5, 4, 'Oui'), rep(3, 2, 'Plutôt oui'), rep('', 9, 'Non'), rep(4, null, 'Plutôt non')]);
    expect(s.notesValides, 5, reason: '5, 4, 3, 2 et 4 : le vide, le 9 et une réponse absente sont écartés');
    expect(s.notesSatisfaites, 3);
    expect(s.tauxSatisfaction, pourcent(3 / 5 * 100));
    expect(s.recommandent, 2, reason: '« Oui » et « Plutôt oui »');
  });

  test('sans note valide, le taux est « Non calculable », jamais 0 %', () {
    final s = qualSatisfaction(enquete, [rep('', null, 'Oui')]);
    expect(s.notesValides, 0);
    expect(s.tauxSatisfaction, 'Non calculable');
  });

  test('le taux de réponse est « Non calculable » tant que les passages à l\'accueil ne sont pas comptés', () {
    final s = qualSatisfaction(enquete, [rep(5, 5, 'Oui')]);
    expect(s.tauxReponse, 'Non calculable');
  });
}
