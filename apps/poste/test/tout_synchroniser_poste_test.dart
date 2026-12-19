import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/donnees/registres_poste.dart';
import 'package:sigh_poste/core/plages_codes.dart' show PlagesNumeros;
import 'package:sigh_poste/sync/configuration_sync.dart';
import 'package:sigh_poste/sync/fusion_activite.dart' show champsNumero;
import 'package:sigh_poste/sync/pont_activite.dart';
import 'package:sigh_sync/src/mere.dart' show familles;

/// TOUT SYNCHRONISER (décision de l'utilisateur du 10/12/2026). Le CLIQUET : toute collection que le code du poste écrit ou lit est déclarée quelque part — au pont, à la configuration
/// diffusée, à la table des familles de la mère, ou à la liste motivée de ce qui reste propre au poste (`syncV3LocalesAuPoste`). Une collection nouvelle déclarée nulle part fait
/// rougir ce test : elle ne voyagerait pas, en silence.
Set<String> releveDuPoste() {
  final noms = <String>{};
  final constantes = <String, String>{};
  final reConst = RegExp(r"(?:const|final|static const)(?: String)? ([A-Za-z_][A-Za-z0-9_]*)\s*=\s*'([A-Za-z0-9_]+)'");
  for (final dossier in ['lib', '../../packages/domaine/lib']) {
    for (final f in Directory(dossier).listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'))) {
      for (final m in reConst.allMatches(f.readAsStringSync())) {
        constantes.putIfAbsent(m.group(1)!, () => m.group(2)!);
      }
    }
  }
  final reLitteral = RegExp(r"collection\(\s*'([A-Za-z0-9_]+)'");
  final reIdent = RegExp(r'collection\(\s*([A-Za-z_][A-Za-z0-9_]*)\s*\)');
  for (final f in Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'))) {
    final t = f.readAsStringSync();
    noms.addAll(reLitteral.allMatches(t).map((m) => m.group(1)!));
    for (final m in reIdent.allMatches(t)) {
      final v = constantes[m.group(1)!];
      if (v != null) noms.add(v);
    }
  }
  for (final f in Directory('assets/donnees/jeu').listSync().whereType<File>().where((f) => f.path.endsWith('.json'))) {
    noms.add(f.uri.pathSegments.last.replaceAll('.json', ''));
  }
  return noms;
}

void main() {
  test('chaque collection de la passe est portée par le bon chemin : A et B au pont, R à la configuration diffusée', () {
    for (final c in [...syncV3Fiches, ...syncV3AjoutSeul]) {
      expect(collectionsActivite, contains(c), reason: c);
    }
    expect(collectionsAjoutSeul, containsAll(syncV3AjoutSeul));
    for (final c in syncV3ConfigurationMere) {
      expect(collectionsConfiguration(), contains(c), reason: c);
      expect(collectionsActivite, isNot(contains(c)), reason: '$c : la mère seule l’écrit, elle ne passe pas par le pont');
    }
    for (final c in syncV3LocalesAuPoste.keys) {
      expect(collectionsActivite, isNot(contains(c)), reason: '$c reste propre au poste');
    }
  });

  test('le cliquet : aucune collection du poste n’est déclarée NULLE PART', () {
    final declarees = {...collectionsActivite, ...collectionsConfiguration(), ...familles.keys, ...syncV3LocalesAuPoste.keys};
    final oubliees = releveDuPoste().difference(declarees);
    expect(oubliees, isEmpty, reason: 'collections qui ne voyagent pas sans que rien ne le dise : $oubliees');
  });

  test('les registres numérotés : numéros en doublon marqués au poste, règle de la mère au domaine', () {
    for (final c in registresNumerotes.keys) {
      expect(champsNumero.keys, contains(c), reason: c);
      expect(familles[c], 'A', reason: c);
    }
  });

  test('un poste RATTACHÉ écrit un numéro de registre PROVISOIRE propre à lui ; un poste AUTONOME garde la règle historique', () {
    final m = Magasin({'naissances': []}, 'POSTE');
    m.etiquettePoste = 'MAT1';
    expect(RegistresPoste.reference(m, 'maternite.naissances', date: '2026-12-10', historique: () => 'HISTORIQUE'), 'HISTORIQUE');
    PlagesNumeros.de(m).obtenir = (nom, taille, minimum, {annee}) async => (1, 50);
    final a = RegistresPoste.reference(m, 'maternite.naissances', date: '2026-12-10', historique: () => 'HISTORIQUE');
    final b = RegistresPoste.reference(m, 'maternite.naissances', date: '2026-12-10', historique: () => 'HISTORIQUE');
    expect(registreNumeroProvisoire(a), isTrue, reason: a);
    expect(a, contains('MAT1'), reason: 'le provisoire porte l’étiquette du poste : un autre poste ne peut pas le produire');
    expect(a, isNot(b), reason: 'jamais deux fois le même, même dans la même milliseconde');
    final o = RegistresPoste.ordreNaissance(m, format: 'N/{n}/{aaaa}', historique: () => {'numeroOrdre': 'X'});
    expect(registreNumeroProvisoire(o['numeroOrdre']), isTrue);
    expect(o[champFormatNumeroOrdre], 'N/{n}/{aaaa}', reason: 'la mère met le rang au format de la clinique');
  });
}
