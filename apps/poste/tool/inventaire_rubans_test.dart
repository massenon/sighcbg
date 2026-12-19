import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/modules/registre.dart';

/// INVENTAIRE DES RUBANS (Direction, 29/11/2026) : chaque ruban (domaine), ses méga-menus (rangées) et ses menus (écrans), avec l'état de chaque écran dans le poste
/// (réalisé ou « à porter ») : la base de la comparaison avec SIGH-CNT, qui y lit les écrans restés inachevés.
///
/// Sur demande seulement : `SIGH_INVENTAIRE=1 flutter test tool/inventaire_rubans_test.dart` (écrit docs/architecture/INVENTAIRE-RUBANS.md et .csv).
void main() {
  test('inventaire des rubans, méga-menus et menus', skip: Platform.environment['SIGH_INVENTAIRE'] == null, () {
    final donnees = DonneesNavigation.depuisDossier();
    final m = donnees.manifeste;
    final portes = ecransPortes().keys.toSet();
    final ajoutes = DonneesNavigation.ecransAjoutes.keys.toSet();
    final descriptions = (jsonDecode(File('assets/donnees/ecrans-descriptions.json').readAsStringSync()) as Map).cast<String, Object?>();
    String description(String id) {
      final d = descriptions[id];
      final texte = d is Map ? '${d['description'] ?? d['texte'] ?? d['resume'] ?? ''}' : (d == null ? '' : '$d');
      return texte.replaceAll('\n', ' ').replaceAll('|', '/').trim();
    }

    String propre(String s) => s.replaceAll('|', '/');

    // Où est réalisé chaque écran : la classe branchée dans les registres des modules, puis le fichier qui la définit (pour que SIGH-CNT sache quoi lire, reprendre ou adapter).
    final classes = <String, String>{};
    final enregistrement = RegExp(r"'([a-z0-9-]+)':\s*\(\w+,\s*\w+\)\s*=>\s*(?:const\s+)?(\w+)(?:\.\w+)?\(");
    final definition = RegExp(r'^(?:abstract\s+|final\s+)?class\s+(\w+)', multiLine: true);
    final fichiers = <String, String>{};
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'))) {
      final chemin = f.path.replaceAll('\\', '/');
      final source = f.readAsStringSync();
      if (chemin.contains('/registre')) {
        for (final x in enregistrement.allMatches(source)) {
          classes.putIfAbsent(x.group(1)!, () => x.group(2)!);
        }
      }
      for (final x in definition.allMatches(source)) {
        fichiers.putIfAbsent(x.group(1)!, () => chemin);
      }
    }
    String ou(String id) {
      final c = classes[id];
      if (c == null) return id.startsWith('hub-') ? 'page d\'accueil de module (engendrée)' : '';
      return '`$c` (`${fichiers[c] ?? '?'}`)';
    }
    bool realise(String id) => portes.contains(id) || id.startsWith('hub-');

    final md = StringBuffer()
      ..writeln('# Inventaire des rubans, méga-menus et menus du poste')
      ..writeln()
      ..writeln('Engendré par `SIGH_INVENTAIRE=1 flutter test tool/inventaire_rubans_test.dart` (poste SIGH-CBG, 29/11/2026). Un **ruban** est un domaine de la barre ; un **méga-menu** est une rangée de ce ruban (un module) ; un **menu** est un écran de la rangée.')
      ..writeln()
      ..writeln('- **Réalisé** : l\'écran est branché dans le poste (`ecransPortes`) ; une page d\'accueil de module (hub) est engendrée.')
      ..writeln('- **À porter** : l\'écran figure au manifeste de navigation mais n\'a pas encore de réalisation dans le poste ; il s\'affiche « à porter ». C\'est la liste de travail pour SIGH-CNT.')
      ..writeln('- **Ajouté** : écran que le logiciel ajoute au ruban par rapport à la maquette (`DonneesNavigation.ecransAjoutes`) ; il n\'a pas d\'équivalent dans la maquette de départ.')
      ..writeln('- Les droits ne sont pas décidés ici : le ruban n\'affiche que ce que la matrice des droits (`packages/rbac/data/rbac.json`) ouvre au rôle.')
      ..writeln();

    final csv = StringBuffer('ruban;megamenu_code;megamenu;ecran_id;ecran;module;etat;ajoute;classe_fichier;description\n');
    var total = 0, faits = 0;
    final aPorter = <String, List<String>>{};

    md
      ..writeln('## Synthèse par ruban')
      ..writeln()
      ..writeln('| Ruban | Méga-menus | Écrans | Réalisés | À porter |')
      ..writeln('|---|---:|---:|---:|---:|');
    final sections = StringBuffer();
    for (final d in m.domaines) {
      final rangees = m.rangees.where((r) => r.domaine == d.nom).toList();
      var n = 0, f = 0;
      sections
        ..writeln('## Ruban « ${d.nom} »')
        ..writeln();
      for (final r in rangees) {
        sections
          ..writeln('### Méga-menu « ${r.label} » (`${r.code}`${r.auRuban ? '' : ', non dessiné au ruban'})')
          ..writeln()
          ..writeln('| Menu (écran) | Identifiant | État | Réalisation dans le poste | Description |')
          ..writeln('|---|---|---|---|---|');
        for (final id in r.ecrans) {
          final e = m.ecran(id);
          if (e == null) continue;
          final libelle = r.libellesEcrans[id] ?? e.label;
          final ok = realise(id);
          n++;
          if (ok) f++;
          if (!ok) (aPorter[d.nom] ??= []).add('${r.label} › $libelle (`$id`)');
          final etat = '${ok ? 'Réalisé' : 'À porter'}${ajoutes.contains(id) ? ' · Ajouté' : ''}';
          sections.writeln('| ${propre(libelle)} | `$id` | $etat | ${ou(id)} | ${description(id)} |');
          csv.writeln('${d.nom};${r.code};${r.label};$id;${libelle.replaceAll(';', ',')};${e.moduleLabel};${ok ? 'realise' : 'a_porter'};${ajoutes.contains(id) ? 'oui' : 'non'};${ou(id).replaceAll(';', ',').replaceAll('`', '')};${description(id).replaceAll(';', ',')}');
        }
        sections.writeln();
      }
      total += n;
      faits += f;
      md.writeln('| ${d.nom} | ${rangees.length} | $n | $f | ${n - f} |');
    }
    md
      ..writeln('| **Total** | ${m.rangees.length} | **$total** | **$faits** | **${total - faits}** |')
      ..writeln()
      ..write(sections)
      ..writeln('## Écrans à porter (liste de travail pour SIGH-CNT)')
      ..writeln();
    if (aPorter.isEmpty) {
      md.writeln('Aucun : tous les écrans du manifeste ont une réalisation dans le poste.');
    } else {
      for (final e in aPorter.entries) {
        md.writeln('**${e.key}** (${e.value.length})');
        for (final l in e.value) {
          md.writeln('- $l');
        }
        md.writeln();
      }
    }
    md
      ..writeln('## Écrans ajoutés au ruban (hors maquette)')
      ..writeln();
    for (final id in ajoutes) {
      final e = m.ecran(id);
      md.writeln('- `$id`${e == null ? '' : ' : ${e.label} (${e.domaine} › ${e.moduleLabel})'}');
    }
    md.writeln();

    final dossier = Directory('../../docs/architecture')..createSync(recursive: true);
    File('${dossier.path}/INVENTAIRE-RUBANS.md').writeAsStringSync(md.toString());
    File('${dossier.path}/INVENTAIRE-RUBANS.csv').writeAsStringSync('﻿${csv.toString()}');
    expect(total, greaterThan(300));
  });
}
