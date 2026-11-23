import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Garde-fou (Direction, 23/11/2026) : aucun sigle de règle interne (RG-01 à RG-14, RG-xx) ne s'affiche.
///
/// On lit les LITTÉRAUX de chaîne du code (poste et domaine) et les données semées : un commentaire n'est pas affiché, un littéral l'est
/// (ou peut l'être). Seul est admis un littéral qui est tout entier un identifiant de règle (`'RG-07'`) : c'est une clé de données, que
/// l'écran présente autrement (colonne « N° »).
final _sigle = RegExp(r'RG-(\d|xx|XX)');
final _identifiantNu = RegExp(r'^RG-\d{2}$');
final _locution = RegExp(r'confirmée? par la Direction le \d');

/// Écrans d'importation (hub IMP) : hors périmètre de cette livraison (Direction, 23/11/2026, point 5) ; un autre agent s'en charge.
/// À VIDER quand il aura fini : la liste ne doit jamais grandir.
const _importationsReservees = [
  'lib/modules/imp/',
  'lib/import/',
  'lib/kit/importer.dart',
  'lib/sync/service_demandes_import.dart',
  'src/import/',
];
bool _reservee(String chemin) => _importationsReservees.any(chemin.replaceAll('\\', '/').contains);

/// Les littéraux d'un source Dart, sans les commentaires.
List<String> litteraux(String src) {
  final res = <String>[];
  var i = 0;
  final n = src.length;
  while (i < n) {
    final c = src[i];
    if (c == '/' && i + 1 < n && src[i + 1] == '/') {
      while (i < n && src[i] != '\n') {
        i++;
      }
    } else if (c == '/' && i + 1 < n && src[i + 1] == '*') {
      final f = src.indexOf('*/', i + 2);
      i = f < 0 ? n : f + 2;
    } else if (c == '\'' || c == '"') {
      final triple = i + 2 < n && src[i + 1] == c && src[i + 2] == c;
      final brut = i > 0 && src[i - 1] == 'r';
      final debut = i + (triple ? 3 : 1);
      var j = debut;
      while (j < n) {
        if (!brut && src[j] == '\\') {
          j += 2;
          continue;
        }
        if (!brut && src[j] == r'$' && j + 1 < n && src[j + 1] == '{') {
          // une interpolation est du code : on la saute en comptant les accolades
          var p = 1;
          final d = j + 2;
          j = d;
          while (j < n && p > 0) {
            if (src[j] == '{') p++;
            if (src[j] == '}') p--;
            j++;
          }
          res.addAll(litteraux(src.substring(d, j - 1)));
          continue;
        }
        if (triple) {
          if (src.startsWith(c * 3, j)) break;
        } else if (src[j] == c || src[j] == '\n') {
          break;
        }
        j++;
      }
      res.add(src.substring(debut, j > n ? n : j));
      i = j + (triple ? 3 : 1);
    } else {
      i++;
    }
  }
  return res;
}

Iterable<File> _fichiers(String racine, String ext) => Directory(racine)
    .listSync(recursive: true)
    .whereType<File>()
    .where((f) => f.path.endsWith(ext) && !f.path.contains('${Platform.pathSeparator}.dart_tool${Platform.pathSeparator}'));

void main() {
  test('le lecteur de littéraux ignore les commentaires et lit les chaînes', () {
    final l = litteraux("var a = 'x RG-01'; // RG-02\n/* RG-03 */ var b = \"y\";");
    expect(l, ['x RG-01', 'y']);
  });

  for (final racine in ['lib', '../../packages/domaine/lib']) {
    test('aucun littéral de $racine ne contient un sigle RG-xx', () {
      final fautes = <String>[];
      for (final f in _fichiers(racine, '.dart').where((f) => !_reservee(f.path))) {
        final lits = litteraux(f.readAsStringSync());
        for (final t in lits) {
          if (_sigle.hasMatch(t) && !_identifiantNu.hasMatch(t)) {
            fautes.add('${f.path} : ${t.length > 90 ? t.substring(0, 90) : t}');
          }
        }
      }
      expect(fautes, isEmpty, reason: 'sigle RG-xx dans un texte affichable :\n${fautes.join('\n')}');
    });
  }

  test('les données semées n\'affichent aucun sigle RG-xx', () {
    final fautes = <String>[];
    for (final f in [..._fichiers('assets/donnees/jeu', '.json'), File('assets/donnees/rbac.reference.json')]) {
      final s = f.readAsStringSync();
      if (_sigle.hasMatch(s)) fautes.add(f.path);
    }
    expect(fautes, isEmpty, reason: 'sigle RG-xx dans les données semées : $fautes');
  });

  test('aucune locution « confirmé par la Direction le JJ/MM/AAAA » dans un texte affichable', () {
    final fautes = <String>[];
    for (final racine in ['lib', '../../packages/domaine/lib']) {
      for (final f in _fichiers(racine, '.dart')) {
        for (final t in litteraux(f.readAsStringSync())) {
          if (_locution.hasMatch(t)) fautes.add(f.path);
        }
      }
    }
    for (final f in _fichiers('assets/donnees', '.json')) {
      if (_locution.hasMatch(f.readAsStringSync())) fautes.add(f.path);
    }
    expect(fautes, isEmpty, reason: 'locution à retirer : $fautes');
  });

  test('les bandeaux retirés ne reviennent pas (numérotation, impôt sur les sociétés, précisions du comptable)', () {
    const interdits = ['Une SEULE fabrique numérote', 'se paie par anticipation', 'Précisions du comptable de la clinique (réunion'];
    final fautes = <String>[];
    for (final f in _fichiers('lib/modules/cfg', '.dart')) {
      for (final t in litteraux(f.readAsStringSync())) {
        for (final x in interdits) {
          if (t.contains(x)) fautes.add('${f.path} : $x');
        }
      }
    }
    expect(fautes, isEmpty);
  });
}
