import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

/// Les classements du vidage du jeu de démonstration sont une DONNÉE du dictionnaire (Direction, 21/11/2026), pas du code d'écran.
void main() {
  _organisation();
  test('les collections conservées qui portent des fiches du jeu sont bien essentielles (sinon la donnée ne servirait à rien)', () {
    for (final n in cfbFichesDuJeuConservees.keys) {
      expect(cfbEssentielles, contains(n));
    }
    expect(cfbFichesDuJeuConservees['prestataires'], 'fictif');
    // Étendu le 21/11/2026 (Direction) : le jeu livré marque `fictif: true` les fiches de ces référentiels.
    for (final n in ['produits', 'fournisseurs', 'souscripteurs', 'ambulances']) {
      expect(cfbFichesDuJeuConservees[n], 'fictif', reason: n);
    }
  });

  test('une fiche RÉELLE (sans marquage, marquage faux) de produits, fournisseurs, souscripteurs ou ambulances n’est jamais désignée', () {
    for (final n in ['produits', 'fournisseurs', 'souscripteurs', 'ambulances']) {
      expect(cfbEstFicheDuJeuConservee(n, {'fictif': true}), isTrue, reason: n);
      expect(cfbEstFicheDuJeuConservee(n, {'fictif': false}), isFalse, reason: n);
      expect(cfbEstFicheDuJeuConservee(n, {'designation': 'Réel'}), isFalse, reason: n);
      expect(cfbEstFicheDuJeuConservee(n, {'fictif': 'true'}), isFalse, reason: '$n : seul le booléen vrai marque une fiche fictive');
    }
  });

  test('la suppression physique est refusée, nommée, sur un fileul RATTACHÉ (à lancer depuis la mère) ; l’archivage et la mère ne le sont pas', () {
    MrbRefus? garde({required bool fileul, String mode = mrbModeSupprimer}) => mrbRefusReinit(
        fileulRattache: fileul,
        droitAnnuler: true,
        fenetreOuverte: true,
        confirmation: 'BAGUIDI',
        nomClinique: 'BAGUIDI',
        second: 'Dr Direction',
        auteur: 'Agent',
        mode: mode,
        motif: 'Fin de recette',
        suppressionConfirmee: true);
    final r = garde(fileul: true)!;
    expect(r.code, 'suppression_depuis_la_mere');
    expect(r.motif, contains('depuis le poste mère'));
    expect(r.geste, contains('poste mère'));
    expect(garde(fileul: false), isNull, reason: 'la mère ou un poste non rattaché la lance');
    expect(garde(fileul: true, mode: mrbModeArchiver), isNull, reason: 'archiver reste permis partout (RG-14)');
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

void _organisation() {
  test('l\'organisation de la clinique (spécialités, chambres, lits) est conservée : jamais une collection d\'activité hors jeu', () {
    expect(cfbConfigurationOrganisation, containsAll(['specialites', 'chambres', 'lits']));
    expect(cfbConfigurationOrganisation.toSet().length, cfbConfigurationOrganisation.length);
    for (final n in cfbConfigurationOrganisation) {
      expect(cfbActiviteHorsJeu, isNot(contains(n)), reason: n);
    }
    // Un plan de vidage qui la conserve ne la vide pas ; sans elle, il l'aurait vidée (le défaut du 23/11/2026).
    final tailles = {'specialites': 14, 'patients': 10};
    expect(cfbPlanVidage(tailles, {...cfbEssentielles, ...cfbConfigurationOrganisation}).collections, ['patients']);
    expect(cfbPlanVidage(tailles, {...cfbEssentielles}).collections, containsAll(['specialites', 'patients']));
  });
}
