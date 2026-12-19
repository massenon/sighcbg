// Cliquet : aucune référence à un document de cadrage interne (« draf1 §23 », « (draft 3) », « draf2 »…) dans un texte que l'utilisateur voit.
// Décision de la Direction du 21/11/2026 : « supprimer ces références sur tous les écrans » (bandeau de « Règles métier versionnées »).
//
// Sont fautifs : `draf` suivi d'un chiffre (draf1, draf 2), `(draft` ou `(draf` ouvrant une parenthèse de renvoi, `draf` seul (abréviation), `draft` suivi
// d'un numéro (« draft 3 »). Le mot anglais « draft » (brouillon) dans du code, un nom de variable ou une clé technique reste libre, comme les commentaires et `docs/`.
import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';

import 'cdct_non_affiche_test.dart' show codeSansCommentaires;

final _motif = RegExp(r'draf\s?\d|\(\s*draf|\bdraf\b|\bdraft\s+\d', caseSensitive: false);

/// Les lignes fautives d'un source (hors commentaires).
List<String> fautesDansSource(String chemin, String source) =>
    [for (final (n, code) in codeSansCommentaires(source)) if (_motif.hasMatch(code)) '$chemin:$n : ${code.trim()}'];

/// Une donnée livrée (aucun commentaire possible) : toute occurrence est fautive.
List<String> fautesDansDonnee(String chemin, String contenu) {
  final fautes = <String>[];
  var n = 0;
  for (final ligne in contenu.split('\n')) {
    n++;
    final m = _motif.firstMatch(ligne);
    if (m != null) {
      final debut = m.start < 40 ? 0 : m.start - 40;
      final fin = m.end + 40 > ligne.length ? ligne.length : m.end + 40;
      fautes.add('$chemin:$n : …${ligne.substring(debut, fin)}…');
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
    final p = e.path.replaceAll(r'\', '/');
    if (p.contains('/vendor/') || p.contains('/node_modules/') || p.contains('/.dart_tool/') || p.contains('/build/') || p.contains('/storage/')) continue;
    final point = p.lastIndexOf('.');
    if (point < 0 || !extensions.contains(p.substring(point + 1).toLowerCase())) continue;
    yield e;
  }
}

String _lireUtf8(File f) => utf8.decode(f.readAsBytesSync(), allowMalformed: true);

void main() {
  group('références « draf » jamais affichées (cliquet)', () {
    test('le détecteur échoue sur un exemple fautif et laisse passer le mot « draft » du code', () {
      expect(fautesDansSource('x.dart', "const t = 'reliée à sa source (draf1 §23).';"), isNotEmpty);
      expect(fautesDansSource('x.dart', "const t = 'Règle (draft 3)';"), isNotEmpty);
      expect(fautesDansSource('x.dart', "const t = 'voir draf2';"), isNotEmpty);
      expect(fautesDansSource('x.dart', "const t = 'Cadrage (draft';"), isNotEmpty);
      expect(fautesDansSource('x.dart', "const t = 'selon le draf';"), isNotEmpty);
      expect(fautesDansSource('x.dart', "final brouillon = 'draft'; final draftId = 1; // (draf1 §23) commentaire"), isEmpty);
      expect(fautesDansSource('x.dart', '/// draf1 §23\nconst t = "ok";'), isEmpty);
      expect(fautesDansDonnee('j.json', '{"regle":"source (draf1 §23)"}'), isNotEmpty);
      expect(fautesDansDonnee('j.json', '{"statut":"draft"}'), isEmpty);
    });

    test('aucune chaîne de code affichable ne contient de renvoi « draf » (poste, domaine, mobile, vues du relais)', () {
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
          final donnee = chemin.endsWith('.blade.php') || chemin.endsWith('.html') || chemin.endsWith('.htm') || chemin.endsWith('.md') || chemin.endsWith('.json') || chemin.endsWith('.txt');
          fautes.addAll(donnee ? fautesDansDonnee(chemin, texte) : fautesDansSource(chemin, texte));
        }
      }
      expect(fautes, isEmpty, reason: 'Renvois « draf » visibles à supprimer :\n${fautes.join('\n')}');
    });

    test('aucune donnée livrée ne contient de renvoi « draf » (assets, jeux, données des paquets)', () {
      final racine = _racine();
      final fautes = <String>[];
      final dossiers = <String>['apps/poste/assets', 'apps/poste/test/fixtures/jeu_reference', 'apps/poste/test/fixtures/jeu_sobre', 'apps/mobile/assets'];
      final paquets = Directory('${racine.path}/packages');
      if (paquets.existsSync()) {
        for (final p in paquets.listSync().whereType<Directory>()) {
          dossiers.add('packages/${p.path.replaceAll(r'\', '/').split('/').last}/data');
        }
      }
      for (final dossier in dossiers) {
        for (final f in _fichiers(racine, dossier, {'json', 'csv', 'txt', 'md', 'xml', 'yaml', 'yml', 'html'})) {
          fautes.addAll(fautesDansDonnee(f.path.substring(racine.path.length + 1), _lireUtf8(f)));
        }
      }
      expect(fautes, isEmpty, reason: 'Renvois « draf » dans des données livrées :\n${fautes.join('\n')}');
    });
  });
}
