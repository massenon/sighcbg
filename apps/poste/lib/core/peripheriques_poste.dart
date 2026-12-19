import 'dart:convert';
import 'dart:io';

import 'config_clinique.dart';

/// LES PÉRIPHÉRIQUES DE CE POSTE (« Paramètres de ce poste », finitions du 07/12/2026) : l'imprimante A4 choisie parmi celles du système et la douchette (préfixe, suffixe).
/// Réglages PROPRES au poste (fichier `peripheriques.json` du dossier des données, jamais synchronisé : une imprimante est celle d'une machine), VERSIONNÉS par date : chaque
/// enregistrement AJOUTE une version, la plus récente fait foi. Défaut : imprimante par défaut du système, ni préfixe ni suffixe.
class ReglagesPeripheriques {
  const ReglagesPeripheriques({this.imprimanteA4, this.prefixeDouchette = '', this.suffixeDouchette = ''});

  /// `null` = l'imprimante par défaut du système.
  final String? imprimanteA4;
  final String prefixeDouchette, suffixeDouchette;

  Map<String, Object?> versJson() => {'imprimanteA4': imprimanteA4, 'prefixeDouchette': prefixeDouchette, 'suffixeDouchette': suffixeDouchette};
  static ReglagesPeripheriques depuisJson(Map j) => ReglagesPeripheriques(
      imprimanteA4: '${j['imprimanteA4'] ?? ''}'.trim().isEmpty ? null : '${j['imprimanteA4']}'.trim(),
      prefixeDouchette: '${j['prefixeDouchette'] ?? ''}',
      suffixeDouchette: '${j['suffixeDouchette'] ?? ''}');
}

class PeripheriquesPoste {
  PeripheriquesPoste({String? dossier, DateTime Function()? horloge})
      : _dossier = dossier,
        _horloge = horloge ?? DateTime.now {
    _versions = _lire();
  }

  final String? _dossier;
  final DateTime Function() _horloge;
  List<Map<String, Object?>> _versions = const [];

  static const nomFichier = 'peripheriques.json';
  static PeripheriquesPoste? _courant;
  static PeripheriquesPoste get courant => _courant ??= PeripheriquesPoste(dossier: ConfigCliniquePoste.dossierEcriture);
  static set courant(PeripheriquesPoste? p) => _courant = p;

  /// La liste des imprimantes du SYSTÈME (injectable : un test ne lance aucun processus). Windows : `Get-Printer` ; ailleurs : `lpstat -a` (CUPS). Vide si la commande échoue.
  static Future<List<String>> Function() imprimantesSysteme = _imprimantesNatives;

  static Future<List<String>> _imprimantesNatives() async {
    if (Platform.environment.containsKey('FLUTTER_TEST')) return const [];
    try {
      if (Platform.isWindows) {
        final r = await Process.run('powershell', ['-NoProfile', '-NonInteractive', '-Command', 'Get-Printer | Select-Object -ExpandProperty Name']);
        if (r.exitCode != 0) return const [];
        return [for (final l in '${r.stdout}'.split(RegExp(r'[\r\n]+'))) if (l.trim().isNotEmpty) l.trim()];
      }
      final r = await Process.run('lpstat', ['-a']);
      if (r.exitCode != 0) return const [];
      return [for (final l in '${r.stdout}'.split('\n')) if (l.trim().isNotEmpty) l.trim().split(RegExp(r'\s+')).first];
    } catch (_) {
      return const [];
    }
  }

  File? get _fichier => _dossier == null ? null : File('$_dossier${Platform.pathSeparator}$nomFichier');

  List<Map<String, Object?>> _lire() {
    try {
      final f = _fichier;
      if (f == null || !f.existsSync()) return const [];
      final j = jsonDecode(f.readAsStringSync());
      if (j is! List) return const [];
      return [for (final x in j) if (x is Map) x.cast<String, Object?>()];
    } catch (_) {
      return const [];
    }
  }

  /// Les versions enregistrées (la plus ancienne d'abord).
  List<Map<String, Object?>> get versions => List.unmodifiable(_versions);

  /// Les réglages EN VIGUEUR (la dernière version), ou le défaut.
  ReglagesPeripheriques get reglages => _versions.isEmpty ? const ReglagesPeripheriques() : ReglagesPeripheriques.depuisJson(_versions.last);

  /// Ajoute une version datée ; rend le motif d'un échec d'écriture (la version reste en mémoire), `null` sinon.
  String? enregistrer(ReglagesPeripheriques r, {String auteur = ''}) {
    _versions = [..._versions, {...r.versJson(), 'date': _horloge().toIso8601String(), 'auteur': auteur}];
    final f = _fichier;
    if (f == null) return 'Ce poste n’a pas de dossier de données : le réglage vaut jusqu’à la fermeture.';
    try {
      f.parent.createSync(recursive: true);
      f.writeAsStringSync(const JsonEncoder.withIndent('  ').convert(_versions), flush: true);
      return null;
    } catch (e) {
      return 'Écriture impossible ($e).';
    }
  }
}
