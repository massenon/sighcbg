import 'dart:io';

import 'package:sigh_domaine/sigh_domaine.dart';

/// LE DOSSIER PAR DÉFAUT DES EXPORTS DE LA BASE (Direction, 02/12/2026) : « Documents\SIGH-[sigle]\exports » de l'utilisateur, modifiable par « Parcourir ». Jamais l'emplacement des données vives.
/// Windows : le dossier « Documents » inscrit au registre de l'utilisateur (suit une redirection OneDrive, comme `SHGetKnownFolderPath`), sinon `%USERPROFILE%\Documents` ; Linux : `~/Documents`
/// (ou `XDG_DOCUMENTS_DIR`). Introuvable ou non inscriptible : repli sur l'ancien dossier (`<données>/exports`). Le résolveur de « Documents » est INJECTABLE : un test n'écrit pas chez l'utilisateur.
class DossierExports {
  DossierExports._();

  /// Le nom du dossier de l'application sous « Documents » : `SIGH-` + le sigle de l'identité de la clinique (jamais écrit en dur).
  static String get nomDossier => 'SIGH-${IdentiteClinique.sigle}';

  /// Rend le chemin du dossier « Documents » de l'utilisateur, ou `null` s'il est introuvable.
  static String? Function() documents = documentsUtilisateur;

  static void reinitialiser() => documents = documentsUtilisateur;

  /// Le dossier d'export proposé : `Documents/SIGH-[sigle]/exports` s'il peut être créé et écrit, sinon [repli].
  static String parDefaut(String repli) {
    try {
      final doc = documents();
      if (doc != null && doc.isNotEmpty && Directory(doc).existsSync()) {
        final cible = Directory('$doc${Platform.pathSeparator}$nomDossier${Platform.pathSeparator}exports');
        cible.createSync(recursive: true);
        final essai = File('${cible.path}${Platform.pathSeparator}.ecriture-${DateTime.now().microsecondsSinceEpoch}');
        essai.writeAsStringSync('');
        essai.deleteSync();
        return cible.path;
      }
    } catch (_) {
      // repli ci-dessous
    }
    return repli;
  }
}

/// Le dossier « Documents » réel de l'utilisateur (`null` si introuvable).
String? documentsUtilisateur() {
  final env = Platform.environment;
  try {
    if (Platform.isWindows) {
      final r = Process.runSync('reg', _argsRegistreDocuments);
      if (r.exitCode == 0) {
        final m = RegExp(r'Personal\s+REG(?:_EXPAND)?_SZ\s+(.+)').firstMatch('${r.stdout}');
        if (m != null) {
          final brut = m.group(1)!.trim().replaceAllMapped(RegExp(r'%([^%]+)%'), (x) => env[x.group(1)!] ?? x.group(0)!);
          if (!brut.contains('%') && Directory(brut).existsSync()) return brut;
        }
      }
      final home = env['USERPROFILE'];
      if (home != null) {
        final d = '$home/Documents';
        if (Directory(d).existsSync()) return d;
      }
      return null;
    }
    final xdg = env['XDG_DOCUMENTS_DIR'];
    if (xdg != null && xdg.isNotEmpty && Directory(xdg).existsSync()) return xdg;
    final home = env['HOME'];
    if (home != null) {
      final d = '$home/Documents';
      if (Directory(d).existsSync()) return d;
    }
  } catch (_) {}
  return null;
}

/// Les arguments de `reg` qui lisent le dossier « Documents » (structure du système, pas une valeur de clinique).
final List<String> _argsRegistreDocuments = ('query|' r'HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\User Shell Folders' '|/v|Personal').split('|');
