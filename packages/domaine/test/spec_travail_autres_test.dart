// La visite de médecine du travail : « Autre entreprise… » et « Autre… » (Direction, 23/11/2026). Aucun refus tant que l'entreprise et la nature sont nommées ; une saisie libre qui
// désigne une valeur connue la retrouve (jamais de doublon) ; une nature ajoutée n'a pas d'acte tarifé (le logiciel n'invente aucun tarif).
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

void main() {
  final entreprises = [
    {'id': 'SOU001', 'nom': 'Société Cotonnière du Borgou'},
    {'id': 'SOU002', 'nom': 'Huilerie de Parakou'},
  ];

  group('nature de la visite', () {
    test('les trois natures réglementaires gardent leur acte et leur grille', () {
      final r = mdtResoudreNature('embauche');
      expect(r.nature!.acte, 'MT01');
      expect(r.nature!.tarifee, isTrue);
      expect(r.nature!.ajoutee, isFalse);
    });

    test('« Autre… » avec un libellé : nature ajoutée, code stable, sans acte tarifé', () {
      final r = mdtResoudreNature(mdtChoixAutre, libelleLibre: ' visite de pré-reprise ');
      expect(r.refus, isNull);
      expect(r.nature!.code, 'autre-visite-de-pre-reprise');
      expect(r.nature!.libelle, 'Visite de pré-reprise');
      expect(r.nature!.ajoutee, isTrue);
      expect(r.nature!.tarifee, isFalse);
    });

    test('« Autre… » sans libellé : refus nommé ; un libellé qui est celui d’une nature réglementaire ou déjà ajoutée la désigne, sans doublon', () {
      expect(mdtResoudreNature(mdtChoixAutre, libelleLibre: '  ').refus?.code, 'NATURE_VISITE_REQUISE');
      final reg = mdtResoudreNature(mdtChoixAutre, libelleLibre: 'visite médicale de reprise');
      expect(reg.nature!.code, 'reprise');
      expect(reg.nature!.ajoutee, isFalse);
      final deja = mdtResoudreNature(mdtChoixAutre, libelleLibre: 'VISITE DE PRÉ-REPRISE', ajoutees: ['Visite de pré-reprise']);
      expect(deja.nature!.ajoutee, isFalse, reason: 'déjà au référentiel : rien à ajouter');
      expect(deja.nature!.code, 'autre-visite-de-pre-reprise');
    });

    test('une nature ajoutée se choisit ensuite par son code ; un code inconnu est refusé et nommé', () {
      expect(mdtResoudreNature('autre-visite-de-pre-reprise', ajoutees: ['Visite de pré-reprise']).nature!.libelle, 'Visite de pré-reprise');
      expect(mdtResoudreNature('autre-inconnue').refus?.code, 'NATURE_VISITE_REQUISE');
      expect(mdtResoudreNature(null).refus?.geste, contains('Autre'));
    });

    test('natures proposées : réglementaires puis ajoutées, sans doublon ; libellé lu sur la fiche', () {
      final l = mdtNaturesProposees(['Visite de pré-reprise', 'visite de pré-reprise', 'Visite médicale périodique']);
      expect(l.map((n) => n.code).toList(), ['embauche', 'periodique', 'reprise', 'autre-visite-de-pre-reprise']);
      expect(mdtLibelleNature({'natureVisite': 'periodique'}), 'Visite médicale périodique');
      expect(mdtLibelleNature({'natureVisite': 'autre-x', 'natureLibelle': 'Visite spéciale'}), 'Visite spéciale');
    });
  });

  group('entreprise de la visite', () {
    test('une entreprise de la liste', () {
      final r = mdtResoudreEntreprise('SOU002', entreprises: entreprises);
      expect(r.entreprise!.nom, 'Huilerie de Parakou');
      expect(r.entreprise!.nouvelle, isFalse);
    });

    test('« Autre entreprise… » : un nom nouveau est à créer ; un nom connu (sans accent ni casse) retrouve la fiche ; un nom vide est refusé et nommé', () {
      final neuve = mdtResoudreEntreprise(mdtChoixAutre, nomLibre: 'menuiserie du nord', entreprises: entreprises);
      expect(neuve.refus, isNull);
      expect(neuve.entreprise!.nouvelle, isTrue);
      expect(neuve.entreprise!.id, isNull);
      expect(neuve.entreprise!.nom, 'Menuiserie du nord');
      final connue = mdtResoudreEntreprise(mdtChoixAutre, nomLibre: ' HUILERIE de parakou', entreprises: entreprises);
      expect(connue.entreprise!.id, 'SOU002');
      expect(connue.entreprise!.nouvelle, isFalse);
      expect(mdtResoudreEntreprise(mdtChoixAutre, nomLibre: '', entreprises: entreprises).refus?.code, 'ENTREPRISE_NOM_REQUIS');
    });

    test('aucune entreprise choisie : refus nommé qui oriente vers « Autre entreprise… »', () {
      final r = mdtResoudreEntreprise('', entreprises: entreprises);
      expect(r.refus?.code, 'ENTREPRISE_REQUISE');
      expect(r.refus?.geste, contains('Autre entreprise'));
    });
  });
}
