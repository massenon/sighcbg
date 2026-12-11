import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// CLIQUET « AUCUNE LISTE DE SERVICES EN DUR » (Direction, 24/11/2026) : les services viennent de l'organisation (`secteurs`) et des spécialités actives, par UNE fonction (`optionsServices`,
/// `filtreService`, `ServicesClinique`). Ce test échoue si un champ « Service » reprend une liste écrite ou un réglage de liste propre, ou si une ligne du code porte une liste de noms de services.
const _champsService = ['service', 'affecteA', 'serviceDemandeur'];

/// Les écrans dont le champ « service » est un CODE d'énumération structurelle du laboratoire / du bloc (libellé réglable) ou une valeur tirée des demandes : écart connu, nommé.
const _exceptions = {
  // (09/12/2026, passe d'intégration) Dotations & action sociale (Direction, 08/12/2026) : le « service » d'une prise en charge sociale est le GROUPE DE PRESTATION
  // facturé (`dotSecteurs` = `groupesPrestation`, codes structurels de la facturation), pas un service de l'organisation.
  'lib/modules/dot/dons_gratuites.dart',
  'lib/modules/dot/stats_dotations.dart',
  'lib/modules/m3/bloc_demande_examen.dart',
  'lib/modules/m5/res_stats.dart',
  'lib/modules/pil/pil_clinique.dart',
};

const _mots = ['maternité', 'laboratoire', 'pharmacie', 'comptabilité', 'direction', 'médecine générale', 'soins infirmiers', 'imagerie', 'accueil', 'chirurgie', 'hospitalisation', 'bloc opératoire'];

final _anti = String.fromCharCode(92);

List<File> sources(String dossier) => [
      for (final f in Directory(dossier).listSync(recursive: true))
        if (f is File && f.path.endsWith('.dart')) f
    ];

String normaliserChemin(String p) => p.replaceAll(_anti, '/');

String chemin(File f) {
  final p = normaliserChemin(f.path);
  final i = p.lastIndexOf('lib/');
  return i < 0 ? p : p.substring(i);
}

/// Les chaînes d'une ligne, sans regex récursive (une ligne longue ne doit pas ralentir le test).
List<String> chaines(String ligne) {
  final out = <String>[];
  var i = 0;
  while (i < ligne.length) {
    if (ligne[i] == "'") {
      var j = i + 1;
      while (j < ligne.length && ligne[j] != "'") {
        j += ligne[j] == _anti ? 2 : 1;
      }
      if (j < ligne.length) out.add(ligne.substring(i + 1, j).toLowerCase());
      i = j + 1;
    } else {
      i++;
    }
  }
  return out;
}

void main() {
  test('tout champ ou filtre « Service » lit la fonction partagée, jamais une liste propre', () {
    final fautes = <String>[];
    for (final f in sources('lib')) {
      final p = chemin(f);
      if (_exceptions.contains(p) || p.endsWith('kit/services.dart')) continue;
      final lignes = f.readAsLinesSync();
      for (var i = 0; i < lignes.length; i++) {
        final l = lignes[i];
        if (l.trimLeft().startsWith('//')) continue;
        for (final nom in _champsService) {
          final cherche = RegExp("(ChampDef|FiltreTableau)\\(\\s*nom: '$nom',");
          if (!cherche.hasMatch(l)) continue;
          // Le contexte : la ligne et les trois suivantes (la déclaration tient parfois sur plusieurs lignes).
          final bloc = lignes.sublist(i, (i + 4).clamp(0, lignes.length)).join(' ');
          final selection = bloc.contains('TypeChamp.select') || l.contains('FiltreTableau');
          if (selection && !bloc.contains('optionsServices(')) fautes.add('$p:${i + 1} : $nom sans optionsServices()');
        }
      }
    }
    expect(fautes, isEmpty, reason: fautes.join('\n'));
  });

  test('aucun réglage « liste de services » ni liste de noms de services écrite dans le code', () {
    final fautes = <String>[];
    final reglage = RegExp("cle: '(listes\\.[a-z0-9]+\\.[A-Za-z]*(ervices|estinations)[A-Za-z]*)'");
    final lecture = RegExp("ListesReference\\.(valeurs|entrees)\\('listes\\.[a-z0-9]+\\.[A-Za-z]*(ervices|estinations)");
    for (final dossier in ['lib', '../../packages/domaine/lib']) {
      for (final f in sources(dossier)) {
        final p = normaliserChemin(f.path);
        if (p.endsWith('services_clinique.dart')) continue;
        if (p.contains('/parametres/definitions.dart')) {
          for (final m in reglage.allMatches(f.readAsStringSync())) {
            fautes.add('definitions.dart : réglage de liste de services ${m.group(1)}');
          }
          continue;
        }
        final lignes = f.readAsLinesSync();
        for (var i = 0; i < lignes.length; i++) {
          final l = lignes[i];
          if (l.trimLeft().startsWith('//')) continue;
          if (lecture.hasMatch(l)) fautes.add('$p:${i + 1} : liste de services lue d\'un réglage');
          final cs = chaines(l);
          final trouves = {
            for (final mot in _mots)
              if (cs.contains(mot)) mot
          };
          // Écart connu, nommé : les secteurs du catalogue des actes et la table code → libellé du secteur de soin ne sont pas la liste des services de la clinique.
          if (l.contains('importSecteursActes') || l.contains("'salle_soins'")) continue;
          if (trouves.length >= 3) fautes.add('$p:${i + 1} : liste de services en dur ($trouves)');
        }
      }
    }
    expect(fautes, isEmpty, reason: fautes.join('\n'));
  });

  test('le cliquet voit une faute : un champ « Service » à liste écrite serait refusé', () {
    const l = "ChampDef(nom: 'service', libelle: 'Service', type: TypeChamp.select, options: [OptionChamp('Maternité'), OptionChamp('Pharmacie'), OptionChamp('Accueil')]),";
    expect(RegExp("(ChampDef|FiltreTableau)\\(\\s*nom: 'service',").hasMatch(l) && !l.contains('optionsServices('), isTrue);
    expect(chaines(l).where(_mots.contains).length, 3);
  });
}
