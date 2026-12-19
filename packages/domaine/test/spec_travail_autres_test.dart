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

  group('l\'acte d\'une nature ajoutée (Direction, 23/11/2026)', () {
    test('le code d\'acte est le premier libre à partir de MT06, grille et acte pris comptés', () {
      expect(mdtCodeActeNature(['MT01', 'MT02', 'MT03', 'MT04', 'MT05']), 'MT06');
      expect(mdtCodeActeNature(['MT01', 'MT06', 'mt07']), 'MT08');
      expect(mdtCodeActeNature(['MT-N06']), 'MT07', reason: 'un code de grille pris n\'est pas réutilisé');
      expect(mdtCodeGrilleNature('MT06'), 'MT-N06');
    });

    test('la prestation est une identité SANS PRIX : famille consultation, secteur Médecine du travail, aucune version, prix à valider', () {
      final p = mdtPrestationNature(libelle: 'Visite de pré-reprise', codeActe: 'MT06');
      expect([p['code'], p['codeActe'], p['codeGrille'], p['famille'], p['secteur'], p['statut']], ['MT06', 'MT06', 'MT-N06', 'CONSULTATION', 'Médecine du travail', 'actif']);
      expect(p.containsKey('prixNonAssure'), isFalse);
      final h = ReferentielTarifs([p], const []);
      expect(tarMesurerSansPrix(h, '2026-11-23').nombre('jamais_tarife'), 1, reason: 'jamais tarifé : « à valider », pas zéro');
    });

    test('la note dit l\'acte et le geste, nommément', () {
      final n = mdtNoteNatureSansPrix('Visite de pré-reprise', 'MT06');
      expect(n, contains('MT06'));
      expect(n, contains('prix à valider'));
      expect(n, contains('Tarifs et prix'));
    });
  });
}
