import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

/// Les classements du vidage du jeu de démonstration sont une DONNÉE du dictionnaire (Direction, 21/11/2026), pas du code d'écran.
void main() {
  test('les collections conservées qui portent des fiches du jeu sont bien essentielles (sinon la donnée ne servirait à rien)', () {
    for (final n in cfbFichesDuJeuConservees.keys) {
      expect(cfbEssentielles, contains(n));
    }
    expect(cfbFichesDuJeuConservees['prestataires'], 'fictif');
  });

  test('une fiche est du jeu si SA collection est listée ET qu\'elle porte le marquage à vrai ; une fiche réelle n\'est jamais désignée', () {
    expect(cfbEstFicheDuJeuConservee('prestataires', {'fictif': true}), isTrue);
    expect(cfbEstFicheDuJeuConservee('prestataires', {'fictif': false}), isFalse);
    expect(cfbEstFicheDuJeuConservee('prestataires', {'nom': 'Dr Réel'}), isFalse);
    expect(cfbEstFicheDuJeuConservee('actes', {'fictif': true}), isFalse);
  });

  test('les collections d\'activité créées à l\'usage ne sont ni essentielles ni en double', () {
    expect(cfbActiviteHorsJeu.toSet().length, cfbActiviteHorsJeu.length);
    for (final n in cfbActiviteHorsJeu) {
      expect(cfbEssentielles, isNot(contains(n)), reason: n);
    }
  });
}
