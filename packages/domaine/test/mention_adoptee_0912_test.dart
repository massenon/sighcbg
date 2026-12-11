import 'dart:convert';
import 'dart:io';

import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

/// L1, complément (Direction, 09/12/2026) : la mention d'une valeur ADOPTÉE se lit de l'état de validation des paramètres, jamais d'un texte fixe — « adopté par la
/// Direction le …, à contresigner par … » tant que la contresignature manque, puis « Validé par <nom> (<rôle>) le JJ/MM/AAAA. ».
void main() {
  const date = '2026-12-10';
  String mention(List<String> cles, {List<Map<String, Object?>> validations = const [], Map<String, List<Parametre>> versions = const {}}) =>
      mentionParametresAdoptes(cles,
          versions: (cle) => versions[cle] ?? const [], validations: validations, date: date, definition: definitionDeParametre, repli: 'REPLI');

  // ADAPTÉ (10/12/2026) : la date affichée est la DATE D'INSTALLATION, écrite dans la version 0 au semis ; sans version en base, la mention se dit sans date (rien n'est inventé).
  test('sans validation : la source adoptée de la définition, sans sa parenthèse', () {
    expect(mention([cleAccTriSignesVitaux]), 'Adopté par la Direction, à contresigner par le médecin chef.');
    expect(mention([cleHosGardes, cleHosCiblesTransmission]), 'Adopté par la Direction, à contresigner par le médecin chef et le surveillant de service.');
    final installe = {for (final k in [cleHosGardes, cleHosCiblesTransmission]) k: [Parametres.semer(definitionDeParametre(k)!, installeLe: '2027-03-02')]};
    expect(mention([cleHosGardes, cleHosCiblesTransmission], versions: installe), 'Adopté par la Direction le 02/03/2027, à contresigner par le médecin chef et le surveillant de service.');
    expect(mention([cleRtfMotifs]), contains('à contresigner par le pharmacien'));
  });

  test('défaut semé (version 0 en base) : toujours « adopté », tant que rien n’est validé', () {
    final semee = Parametres.semer(definitionDeParametre(cleAccTriSignesVitaux)!);
    expect(mention([cleAccTriSignesVitaux], versions: {cleAccTriSignesVitaux: [semee]}), startsWith('Adopté par la Direction'));
  });

  test('contresignée : « Validé par <nom> (<rôle>) le JJ/MM/AAAA. » ; plusieurs clés : toutes validées, la plus récente', () {
    final id1 = idVersionEnVigueur(cleHosGardes, const [], date, definition: definitionDeParametre(cleHosGardes));
    final id2 = idVersionEnVigueur(cleHosCiblesTransmission, const [], date, definition: definitionDeParametre(cleHosCiblesTransmission));
    final v1 = {'cle': cleHosGardes, 'versionId': id1, 'validePar': 'Agent Essai Un', 'valideRoleLibelle': 'Médecin chef', 'valideLe': '2026-12-09', 'statut': 'actif'};
    final v2 = {'cle': cleHosCiblesTransmission, 'versionId': id2, 'validePar': 'Agent Essai Deux', 'valideRoleLibelle': 'Administrateur', 'valideLe': '2026-12-10', 'statut': 'actif'};
    expect(mention([cleHosGardes], validations: [v1]), 'Validé par Agent Essai Un (Médecin chef) le 09/12/2026.');
    expect(mention([cleHosGardes, cleHosCiblesTransmission], validations: [v1]), startsWith('Adopté par la Direction'), reason: 'une clé reste à contresigner');
    expect(mention([cleHosGardes, cleHosCiblesTransmission], validations: [v1, v2]), 'Validé par Agent Essai Deux (Administrateur) le 10/12/2026.');
    expect(mention([cleHosGardes], validations: [{...v1, 'statut': 'archive'}]), startsWith('Adopté par la Direction'), reason: 'une validation retirée (archivée) ne compte plus');
  });

  test('clé inconnue : le repli', () {
    expect(mention(['cle.inconnue']), 'REPLI');
  });

  // RD-N77 (09/12/2026) : la date de la mention se LIT de la version (date d'adoption enregistrée), jamais d'un texte.
  group('RD-N77 : date d’adoption lue de la version', () {
    final v = jsonDecode(File('test/vecteurs/mention_date_adoption.json').readAsStringSync()) as Map<String, Object?>;
    for (final c in (v['cas'] as List).cast<Map<String, Object?>>()) {
      test('vecteur : ${c['mention']} @ ${c['adopteLe']}', () {
        expect(mentionAvecDateAdoption('${c['mention']}', c['adopteLe'] as String?), c['attendu']);
      });
    }

    test('aucune source ni aide de définition n’écrit la date d’une décision de la Direction ; une source « adoptée » porte sa date d’adoption', () {
      final datee = RegExp(r'direction[^\n.;]{0,40}?\d{1,2}/\d{1,2}/\d{4}', caseSensitive: false);
      for (final d in definitionsParametres) {
        expect(datee.hasMatch(d.aide), isFalse, reason: '${d.cle} : ${d.aide}');
      }
      for (final d in definitionsParametres) {
        expect(datee.hasMatch(d.source ?? ''), isFalse, reason: '${d.cle} : ${d.source}');
        // ADAPTÉ (10/12/2026) : une définition ne porte jamais de date d'adoption, seulement la marque ; la date est celle de l'installation (version 0 semée).
        if (d.adopteLe != null) expect(d.adopteLe, adopteALInstallation, reason: '${d.cle} : ${d.adopteLe}');
      }
    });

    // ADAPTÉ (décision de l'utilisateur du 10/12/2026) : la version 0 enregistre la DATE D'INSTALLATION, jamais une date écrite dans le code.
    test('la version 0 semée enregistre la date d’installation ; la mention lit CELLE de la version', () {
      final d = definitionDeParametre(cleAccTriSignesVitaux)!;
      expect(Parametres.semer(d).adopteLe, isNull, reason: 'sans date d’installation, aucune date inventée');
      final semee = Parametres.semer(d, installeLe: '2027-01-04');
      expect(semee.toJson()['adopteLe'], '2027-01-04');
      expect(Parametre.fromJson(semee.toJson()).adopteLe, '2027-01-04');
      expect(mention([cleAccTriSignesVitaux], versions: {cleAccTriSignesVitaux: [semee]}), 'Adopté par la Direction le 04/01/2027, à contresigner par le médecin chef.');
      expect(Parametres.semer(definitionDeParametre('stock.horizonsRisquePeremptionJours')!, installeLe: '2027-01-04').adopteLe, isNotNull,
          reason: 'valeur adoptée le 10/12/2026 : elle porte la date d’installation');
      expect(Parametres.semer(d, installeLe: 'illisible').adopteLe, isNull);
      // Un poste DÉJÀ installé garde la date qu'il porte.
      final autre = Parametre.fromJson({...semee.toJson(), 'adopteLe': '2026-12-09'});
      expect(mention([cleAccTriSignesVitaux], versions: {cleAccTriSignesVitaux: [autre]}), 'Adopté par la Direction le 09/12/2026, à contresigner par le médecin chef.');
      final ancienne = Parametre.fromJson({...semee.toJson()}..remove('adopteLe'));
      expect(mention([cleAccTriSignesVitaux], versions: {cleAccTriSignesVitaux: [ancienne]}), 'Adopté par la Direction, à contresigner par le médecin chef.',
          reason: 'une version 0 semée avant RD-N77 n’a pas de date : la mention se dit sans date');
    });

    test('le semis de la mère écrit la date d’installation ; un poste déjà installé garde la sienne', () {
      final fiches = <String, Map<String, Object?>>{};
      ServiceParametres service({String? installation, DateTime? jour}) => ServiceParametres(
          definitions: definitionsParametres,
          lireVersions: () => fiches.values.toList(),
          lireUsages: () => const [],
          ecrireVersion: (id, champs) => fiches[id] = {'id': id, ...champs},
          ecrireUsage: (_, __) {},
          auteur: () => 'Poste mère',
          maintenant: () => jour ?? DateTime(2027, 2, 1),
          dateInstallation: installation == null ? null : () => installation);
      // Un poste neuf sans date d'installation enregistrée : le jour du premier démarrage.
      expect(service().semerDefauts(), definitionsParametres.length);
      final id = Parametres.semer(definitionDeParametre(cleAccTriSignesVitaux)!).id;
      expect(fiches[id]!['adopteLe'], '2027-02-01');
      // Redémarrage, une autre date d'installation : rien n'est réécrit.
      expect(service(installation: '2027-05-05', jour: DateTime(2027, 5, 5)).semerDefauts(), 0);
      expect(fiches[id]!['adopteLe'], '2027-02-01');
      // Un paramètre non adopté ne porte aucune date.
      final nonAdopte = definitionsParametres.firstWhere((x) => x.adopteLe == null);
      expect(fiches[Parametres.semer(nonAdopte).id]!.containsKey('adopteLe'), isFalse);
      // La date d'installation enregistrée l'emporte sur le jour du semis.
      fiches.clear();
      service(installation: '2027-01-15', jour: DateTime(2027, 3, 1)).semerDefauts();
      expect(fiches[id]!['adopteLe'], '2027-01-15');
    });
  });
}
