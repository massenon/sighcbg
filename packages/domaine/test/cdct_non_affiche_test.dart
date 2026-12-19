// Cliquet : aucune référence « CDCT » (le cahier des charges technique interne) dans un texte que l'utilisateur voit.
// Décision de la Direction du 21/11/2026 : « supprimer ces références sur tous les écrans, dans les textes et les notifications ».
//
// Règle : une chaîne de code (hors commentaires) ou une donnée livrée ne contient pas `CDCT`, sans tenir compte de la casse.
// Seule exception, nommée : la chaîne ENTIÈRE `CDCT` (code de provenance d'un compte du plan comptable, stocké en base et JAMAIS
// affiché : l'écran le traduit en « Complément »). Les commentaires de code, les noms de tests et `docs/` restent libres.
import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';

final _motif = RegExp(r'CDC\s?T', caseSensitive: false);

/// Retire les commentaires (`//`, `///`, `/* */`) d'un source Dart ou PHP/JS en respectant les chaînes de caractères.
/// Les chaînes sur plusieurs lignes ne sont pas suivies : leur contenu est conservé (détection prudente).
List<(int, String)> codeSansCommentaires(String source) {
  final sortie = <(int, String)>[];
  var dansBloc = false;
  var n = 0;
  for (final ligne in source.split('\n')) {
    n++;
    final b = StringBuffer();
    String? guillemet;
    var i = 0;
    while (i < ligne.length) {
      final c = ligne[i];
      final suivant = i + 1 < ligne.length ? ligne[i + 1] : '';
      if (dansBloc) {
        if (c == '*' && suivant == '/') {
          dansBloc = false;
          i += 2;
        } else {
          i++;
        }
        continue;
      }
      if (guillemet != null) {
        b.write(c);
        if (c == '\\' && i + 1 < ligne.length) {
          b.write(suivant);
          i += 2;
          continue;
        }
        if (c == guillemet) guillemet = null;
        i++;
        continue;
      }
      if (c == "'" || c == '"') {
        guillemet = c;
        b.write(c);
        i++;
        continue;
      }
      if (c == '/' && suivant == '/') break; // commentaire de fin de ligne
      if (c == '/' && suivant == '*') {
        dansBloc = true;
        i += 2;
        continue;
      }
      b.write(c);
      i++;
    }
    sortie.add((n, b.toString()));
  }
  return sortie;
}

/// Les lignes fautives d'un source : `CDCT` hors commentaire, sauf la chaîne entière `'CDCT'` / `"CDCT"`.
List<String> fautesDansSource(String chemin, String source) {
  final fautes = <String>[];
  for (final (n, code) in codeSansCommentaires(source)) {
    final sansCode = code.replaceAll("'CDCT'", "''").replaceAll('"CDCT"', '""');
    if (_motif.hasMatch(sansCode)) fautes.add('$chemin:$n : ${code.trim()}');
  }
  return fautes;
}

/// Une donnée livrée (JSON, CSV, texte) : aucun commentaire possible, toute occurrence est fautive sauf la valeur entière `"CDCT"`.
List<String> fautesDansDonnee(String chemin, String contenu) {
  final fautes = <String>[];
  var n = 0;
  for (final ligne in contenu.split('\n')) {
    n++;
    final reste = ligne.replaceAll('"CDCT"', '""');
    final m = _motif.firstMatch(reste);
    if (m != null) {
      final debut = m.start < 40 ? 0 : m.start - 40;
      final fin = m.end + 40 > reste.length ? reste.length : m.end + 40;
      fautes.add('$chemin:$n : …${reste.substring(debut, fin)}…');
    }
  }
  return fautes;
}

Directory _racine() {
  var d = Directory.current.absolute;
  for (var i = 0; i < 6; i++) {
    if (Directory('${d.path}/apps/poste').existsSync() && Directory('${d.path}/packages/domaine').existsSync()) return d;
    d = d.parent;
  }
  throw StateError('Racine du dépôt introuvable depuis ${Directory.current.path}');
}

Iterable<File> _fichiers(Directory racine, String dossier, Set<String> extensions) sync* {
  final d = Directory('${racine.path}/$dossier');
  if (!d.existsSync()) return;
  for (final e in d.listSync(recursive: true, followLinks: false)) {
    if (e is! File) continue;
    final p = e.path.replaceAll('\\', '/');
    if (p.contains('/vendor/') || p.contains('/node_modules/') || p.contains('/.dart_tool/') || p.contains('/build/') || p.contains('/storage/')) continue;
    final point = p.lastIndexOf('.');
    if (point < 0 || !extensions.contains(p.substring(point + 1).toLowerCase())) continue;
    yield e;
  }
}

String _lireUtf8(File f) => utf8.decode(f.readAsBytesSync(), allowMalformed: true);

void main() {
  group('CDCT jamais affiché (cliquet)', () {
    test('le détecteur échoue sur un exemple fautif et ignore les commentaires', () {
      expect(fautesDansSource('x.dart', "const t = 'Aucun compte partagé (CDCT §12.2).';"), isNotEmpty);
      expect(fautesDansSource('x.dart', "const t = 'Variante cdct 12.2';"), isNotEmpty);
      expect(fautesDansSource('x.dart', "const t = 'cahier CDC T';"), isNotEmpty);
      expect(fautesDansSource('x.dart', "final a = 'ok'; // (CDCT §4.3) commentaire"), isEmpty);
      expect(fautesDansSource('x.dart', '/// Règle du CDCT §12.2\nconst t = "ok";'), isEmpty);
      expect(fautesDansSource('x.dart', '/* CDCT\n sur deux lignes */ const t = 1;'), isEmpty);
      expect(fautesDansSource('x.dart', "const t = 'http://x/CDCT';"), isNotEmpty, reason: 'les deux barres dans une chaîne ne sont pas un commentaire');
      expect(fautesDansSource('x.dart', "final s = f['source'] == 'CDCT';"), isEmpty, reason: 'code de provenance interne, jamais affiché');
      expect(fautesDansDonnee('j.json', '{"source":"CDCT — types de chambre"}'), isNotEmpty);
      expect(fautesDansDonnee('j.json', '{"source":"CDCT"}'), isEmpty);
    });

    test('aucune chaîne de code affichable ne contient CDCT (poste, domaine, mobile, vues du relais)', () {
      final racine = _racine();
      final fautes = <String>[];
      for (final dossier in ['apps/poste/lib', 'packages/domaine/lib', 'packages/sync_dart/lib', 'apps/mobile/lib']) {
        for (final f in _fichiers(racine, dossier, {'dart'})) {
          fautes.addAll(fautesDansSource(f.path.substring(racine.path.length + 1), _lireUtf8(f)));
        }
      }
      for (final dossier in ['apps/web/app', 'apps/web/resources', 'apps/web/public']) {
        for (final f in _fichiers(racine, dossier, {'php', 'js', 'mjs', 'css', 'html', 'htm', 'svg', 'txt', 'json', 'md'})) {
          final chemin = f.path.substring(racine.path.length + 1);
          final texte = _lireUtf8(f);
          final blade = chemin.endsWith('.blade.php') || chemin.endsWith('.html') || chemin.endsWith('.htm') || chemin.endsWith('.md');
          fautes.addAll(blade || chemin.endsWith('.json') || chemin.endsWith('.txt') ? fautesDansDonnee(chemin, texte) : fautesDansSource(chemin, texte));
        }
      }
      expect(fautes, isEmpty, reason: 'Références CDCT visibles à supprimer :\n${fautes.join('\n')}');
    });

    test('aucune donnée livrée ne contient CDCT (assets, jeux, données des paquets)', () {
      final racine = _racine();
      final fautes = <String>[];
      final dossiers = <String>[
        'apps/poste/assets',
        'apps/poste/test/fixtures/jeu_reference',
        'apps/poste/test/fixtures/jeu_sobre',
        'apps/mobile/assets',
      ];
      final paquets = Directory('${racine.path}/packages');
      if (paquets.existsSync()) {
        for (final p in paquets.listSync().whereType<Directory>()) {
          dossiers.add('packages/${p.path.replaceAll('\\', '/').split('/').last}/data');
        }
      }
      for (final dossier in dossiers) {
        for (final f in _fichiers(racine, dossier, {'json', 'csv', 'txt', 'md', 'xml', 'yaml', 'yml', 'html'})) {
          fautes.addAll(fautesDansDonnee(f.path.substring(racine.path.length + 1), _lireUtf8(f)));
        }
      }
      expect(fautes, isEmpty, reason: 'Références CDCT dans des données livrées :\n${fautes.join('\n')}');
    });
  });
}
