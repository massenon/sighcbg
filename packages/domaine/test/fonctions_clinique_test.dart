import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

/// LES FONCTIONS DES AGENTS (Direction, 25/11/2026) : la semence porte RH, assurance, radiologie et bloc ; la collection `fonctions` ajoute, renomme ou archive.
void main() {
  tearDown(FonctionsClinique.debrancher);

  test('la semence propose les fonctions qui manquaient (ressources humaines, assurance, radiologie, bloc opératoire)', () {
    FonctionsClinique.debrancher();
    final codes = FonctionsClinique.en().map((e) => e.key).toSet();
    expect(codes, containsAll(['rh', 'responsable_assurance', 'responsable_radiologie', 'responsable_bloc', 'infirmier', 'medecin']));
    expect(FonctionsClinique.libelle('responsable_radiologie'), 'Responsable radiologie');
  });

  test('une fiche d’un code nouveau ajoute une fonction ; un code de la semence la renomme ; archivée, elle quitte la liste mais son libellé reste lisible', () {
    FonctionsClinique.brancher(() => [
          {'code': 'kine', 'libelle': 'Kinésithérapeute', 'statut': 'actif'},
          {'code': 'chauffeur', 'libelle': 'Chauffeur ambulancier', 'statut': 'actif'},
          {'code': 'securite', 'libelle': 'Agent de sécurité', 'statut': 'archive'},
          {'libelle': 'Pharmacien responsable', 'statut': 'actif'},
        ]);
    final l = {for (final e in FonctionsClinique.en()) e.key: e.value};
    expect(l['kine'], 'Kinésithérapeute');
    expect(l['chauffeur'], 'Chauffeur ambulancier');
    expect(l.containsKey('securite'), isFalse);
    expect(l['pharmacien_responsable'], 'Pharmacien responsable', reason: 'sans code, il est déduit du libellé');
    expect(FonctionsClinique.libelle('securite'), 'Agent de sécurité');
    expect(rhaFonctionLabel('kine'), 'Kinésithérapeute');
    expect(rhaFonctionLabel('inconnue'), 'inconnue');
  });

  test('une fonction archivée que porte encore un agent reste dans sa sélection', () {
    FonctionsClinique.brancher(() => [
          {'code': 'securite', 'libelle': 'Agent de sécurité', 'statut': 'archive'},
        ]);
    expect(FonctionsClinique.en().any((e) => e.key == 'securite'), isFalse);
    expect(FonctionsClinique.avecValeurs(['securite', 'ancienne']).map((e) => e.key), containsAll(['securite', 'ancienne']));
  });

  test('codeDeFonction : sans accents, en minuscules, mots reliés par « _ »', () {
    expect(codeDeFonction('Responsable Radiologie'), 'responsable_radiologie');
    expect(codeDeFonction('  Chargé(e) d’accueil — nuit '), 'charge_e_d_accueil_nuit');
  });
}
