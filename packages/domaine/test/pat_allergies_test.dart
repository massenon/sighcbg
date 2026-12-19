// LE CONTRÔLE D'ALLERGIE À LA PRESCRIPTION (Direction, 06/12/2026) : alerte nommée par DCI, classe ou désignation lues sur les fiches ; levée réservée au prescripteur, motivée, tracée.
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

void main() {
  final patient = <String, Object?>{'id': 'P1', 'allergies': 'Aspirine; Pénicillines'};
  final maintenant = DateTime.utc(2026, 12, 6, 9);

  test('les allergies du dossier : texte ou liste ; « aucune allergie » et les vides ne comptent pas', () {
    expect(patAllergiesDuPatient(patient), ['Aspirine', 'Pénicillines']);
    expect(patAllergiesDuPatient({'allergies': ['Iode', '', patAucuneAllergie]}), ['Iode']);
    expect(patAllergiesDuPatient({'allergies': null}), isEmpty);
    expect(patAllergiesDuPatient(null), isEmpty);
  });

  test('correspondance par DCI, puis classe, puis désignation ; sans accents ni casse', () {
    expect(patControleAllergie(patient, {'designation': 'Comprimé 500 mg', 'dci': 'ASPIRINE'})!.par, 'dci');
    expect(patControleAllergie(patient, {'designation': 'Gélule 500 mg', 'dci': 'Amoxicilline', 'classe': 'Penicillines'})!.par, 'classe');
    expect(patControleAllergie(patient, {'designation': 'Aspirine 500 mg comprimé'})!.par, 'designation');
    expect(patControleAllergie(patient, {'designation': 'Paracétamol 500 mg', 'dci': 'Paracétamol', 'classe': 'Antalgiques'}), isNull);
    expect(patControleAllergie({'allergies': ''}, {'designation': 'Aspirine 500 mg'}), isNull);
  });

  test('l\'alerte se nomme : code, motif, geste', () {
    final a = patControleAllergie(patient, {'designation': 'Aspirine 500 mg comprimé'})!;
    expect(a.code, 'ALLERGIE_PATIENT');
    expect(a.motif, contains('Aspirine'));
    expect(a.geste, contains('prescripteur'));
    expect(patControleAllergies(patient, [{'designation': 'Aspirine 500 mg'}, {'designation': 'Paracétamol 500 mg'}]).length, 1);
  });

  test('la levée : par le prescripteur seulement, avec un motif ; la trace porte qui, pourquoi, quand', () {
    final a = patControleAllergie(patient, {'designation': 'Aspirine 500 mg comprimé'})!;
    expect(() => patLeverAlerteAllergie(a, prescripteur: 'ESSAI Médecin', auteur: 'ESSAI Infirmier', motif: 'bénéfice attendu', maintenant: maintenant),
        throwsA(isA<RefusLeveeAllergie>().having((e) => e.code, 'code', 'LEVEE_RESERVEE_PRESCRIPTEUR')));
    expect(() => patLeverAlerteAllergie(a, prescripteur: 'ESSAI Médecin', auteur: 'ESSAI Médecin', motif: '  ', maintenant: maintenant),
        throwsA(isA<RefusLeveeAllergie>().having((e) => e.code, 'code', 'MOTIF_REQUIS')));
    final t = patLeverAlerteAllergie(a, prescripteur: 'ESSAI Médecin', auteur: 'essai médecin', motif: 'bénéfice attendu', maintenant: maintenant);
    expect(t['allergieLevee'], true);
    expect(t['allergieLeveePar'], 'ESSAI Médecin');
    expect(t['allergieLeveeMotif'], 'bénéfice attendu');
    expect(t['allergieLeveeLe'], '2026-12-06T09:00:00.000Z');
  });
}
