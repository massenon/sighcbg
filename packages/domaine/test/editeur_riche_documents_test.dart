// L'ÉDITEUR RICHE GÉNÉRALISÉ (décision de la Direction du 25/11/2026 : « tous les documents rédigés passent à l'éditeur de texte riche ; les champs courts restent simples ») : côté domaine,
// la mise en forme d'un texte rédigé est rangée À CÔTÉ de son texte brut (`<nom>Riche`), jamais prise pour une réponse ni une valeur mesurée ; le texte brut reste ce que lisent les règles,
// les statistiques et les impressions d'avant.
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

void main() {
  final fiches = specFichesDeBase();
  final cardio = fiches.firstWhere((f) => f['code'] == 'cardiologie');
  final patient = {'id': 'P1', 'code': 'CBG/1/26', 'nom': 'EXEMPLE', 'prenom': 'Patient', 'sexe': 'M'};
  final delta = texteRicheDepuisTexte('Contrôle dans un mois');

  group('les spécialités (toutes) : questions rédigées et conduite à tenir', () {
    test('le générateur marque RICHE la conduite à tenir et chaque question « longtexte », jamais un champ court (antécédents, diagnostic, nombre)', () {
      for (final f in fiches) {
        final champs = specChampsDepuisModele(f['modele']);
        final conduite = champs.firstWhere((c) => c.nom == 'conduite');
        expect(conduite.riche, isTrue, reason: '${f['code']}');
        expect(champs.firstWhere((c) => c.nom == 'diagnostic').riche, isFalse, reason: '${f['code']} : le diagnostic est court');
        for (final c in champs.where((c) => c.nom.startsWith('ant_'))) {
          expect(c.riche, isFalse, reason: '${f['code']} · ${c.nom} : antécédent court');
        }
        for (final c in champs.where((c) => c.riche)) {
          expect(c.type, 'textarea', reason: '${f['code']} · ${c.nom} : seul un texte long passe à l’éditeur riche');
        }
      }
      expect(fiches.expand((f) => specChampsDepuisModele(f['modele'])).where((c) => c.riche && c.nom.startsWith(specPrefixeQuestion)), isNotEmpty,
          reason: 'au moins une spécialité porte une question rédigée');
    });

    test('la mise en forme est rangée à part : jamais une réponse, jamais un antécédent ; la pièce la porte à côté du texte brut', () {
      final s = specSeparer(cardio['modele'], {
        'q_fc': '88',
        'q_note': 'Souffle', 'q_noteRiche': texteRicheDepuisTexte('Souffle'),
        'diagnostic': 'Hypertension artérielle',
        'conduite': 'Contrôle dans un mois', 'conduiteRiche': delta,
      });
      expect(s.reponses.keys.any((k) => k.endsWith('Riche')), isFalse);
      expect(s.reponses['note'], 'Souffle');
      expect(s.conduite, 'Contrôle dans un mois', reason: 'le texte brut reste la valeur');
      expect(s.riches, {'q_note': texteRicheDepuisTexte('Souffle'), 'conduite': delta});
      final c = specNouvelleConsultation(fiche: cardio, patient: patient, saisie: s, praticien: 'Dr X', date: DateTime.utc(2026, 11, 25, 8), reference: 'C00001', tarif: 0);
      expect(c['conduite'], 'Contrôle dans un mois');
      expect(c['conduiteRiche'], delta);
      expect(c['reponsesRiche'], {'note': texteRicheDepuisTexte('Souffle')});
      expect((c['reponses'] as Map).keys.any((k) => '$k'.endsWith('Riche')), isFalse);
    });

    test('une saisie d’avant (sans mise en forme) s’enregistre comme avant : ni `conduiteRiche` ni `reponsesRiche`', () {
      final s = specSeparer(cardio['modele'], {'q_fc': '70', 'diagnostic': 'RAS', 'conduite': 'Repos'});
      final c = specNouvelleConsultation(fiche: cardio, patient: patient, saisie: s, praticien: 'Dr X', date: DateTime.utc(2026, 11, 25, 8), reference: 'C00002');
      expect(c.containsKey('conduiteRiche'), isFalse);
      expect(c.containsKey('reponsesRiche'), isFalse);
      expect(c['conduite'], 'Repos');
    });
  });

  test('la fiche de consultation : ses rubriques rédigées gardent leur mise en forme à l’enregistrement', () {
    expect(csRubriquesRedigeesFiche, containsAll(['resumeSyndromique', 'hypotheses', 'traitementEmblee', 'conduite']));
    expect(csRubriquesRedigeesFiche, isNot(contains('diagnostic')), reason: 'le diagnostic retenu est court et lu par les statistiques');
  });

  test('le texte brut d’un document riche garde puces et numéros (ce que lisent l’impression d’avant et l’export)', () {
    final d = texteRicheDepuisTexte('Antécédents :\n• HTA\n• Diabète');
    expect(texteRicheEnTexte(d), contains('HTA'));
    expect(texteRicheEnTexte(d), contains('Diabète'));
    expect(texteRicheVide(d), isFalse);
  });
}
