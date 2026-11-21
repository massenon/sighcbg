import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

void main() {
  tearDown(ServicesClinique.debrancher);

  test('les doublons de casse et d\'accents ne font qu\'un service, en casse normale, triés', () {
    final r = servicesDeLaClinique(secteurs: [
      {'libelle': 'DIRECTION'},
      {'libelle': 'Direction'},
      {'libelle': 'COMPTABILITÉ'},
      {'libelle': 'Comptabilite'},
      {'libelle': 'MÉDECINE GÉNÉRALE'},
      {'libelle': 'Médecine générale'},
      {'libelle': 'ADMINISTRATION'},
      {'libelle': 'RH'},
      {'libelle': 'Ancien', 'statut': 'archive'},
    ]);
    expect(r, ['Administration', 'Comptabilite', 'Direction', 'Médecine générale', 'RH']);
  });

  test('une variante en casse normale l\'emporte, sinon les capitales sont rabattues', () {
    expect(servicesDeLaClinique(secteurs: [{'libelle': 'SOINS INFIRMIERS'}]), ['Soins infirmiers']);
    expect(servicesDeLaClinique(secteurs: [{'libelle': 'SOINS INFIRMIERS'}, {'libelle': 'Soins   infirmiers'}]), ['Soins infirmiers']);
  });

  test('une spécialité active est un service, archivée elle n\'en est plus un ; jamais de doublon avec l\'organisation', () {
    final secteurs = [{'libelle': 'PÉDIATRIE'}];
    expect(servicesDeLaClinique(secteurs: secteurs, specialites: [{'libelle': 'Pédiatrie', 'statut': 'actif'}, {'libelle': 'Dermatologie', 'statut': 'actif'}]), ['Dermatologie', 'Pédiatrie']);
    expect(servicesDeLaClinique(secteurs: secteurs, specialites: [{'libelle': 'Dermatologie', 'statut': 'archive'}]), ['Pédiatrie']);
  });

  test('une ancienne valeur portée par une fiche reste lisible, sans doublon', () {
    final r = servicesDeLaClinique(secteurs: [{'libelle': 'DIRECTION'}], supplementaires: ['Direction', 'Ancien service', '']);
    expect(r, ['Ancien service', 'Direction']);
  });

  test('le registre branché lit les deux collections', () {
    var secteurs = <Map<String, Object?>>[{'libelle': 'LABORATOIRE'}];
    ServicesClinique.brancher(() => secteurs, () => [{'libelle': 'Cardiologie'}]);
    expect(ServicesClinique.libelles(), ['Cardiologie', 'Laboratoire']);
    expect(ServicesClinique.libelleAffiche('LABORATOIRE'), 'Laboratoire');
    expect(ServicesClinique.memeService('LABORATOIRE', 'laboratoire'), isTrue);
    secteurs = [];
    expect(ServicesClinique.libelles(), ['Cardiologie']);
  });
}
