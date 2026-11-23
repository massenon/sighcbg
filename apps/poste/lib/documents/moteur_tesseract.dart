import 'dart:convert';
import 'dart:io';

import 'package:sigh_domaine/sigh_domaine.dart';

/// LE MOTEUR OCR LOCAL : TESSERACT (décision de la Direction du 23/11/2026, « Moteur OCR (T) »), embarqué dans l'installateur sous `{app}\ocr\` (binaire Windows de la communauté UB Mannheim,
/// licence Apache 2.0, plus les données de langue `fra` et `eng` de `tessdata_fast`). Le poste le DÉTECTE ([detecter]), le lance EN PROCESSUS (lanceur injectable, comme `CfbAudio.lanceur` :
/// AUCUN processus sous `flutter test`) et lit la sortie TSV (mots et confiance). Sans moteur, rien n'est inventé : [detecter] rend la raison dite à l'écran.
///
/// Un PDF scanné se lit page par page par le [RendeurPages] du poste ; sans rendeur, le refus nommé `RENDU_PAGES_ABSENT` s'applique (Tesseract ne lit pas les PDF).
class MoteurTesseract implements MoteurOcr {
  MoteurTesseract._({required this.exe, required this.tessdata, required this.version, required this.langues, this.delaiProcessus = const Duration(milliseconds: ocrDelaiDefautMs * 2)});

  /// L'identifiant technique du moteur (réglage `reglagesOcr`, fiches de lecture) : il ne change pas.
  static const idMoteur = 'tesseract';

  /// Les langues embarquées par l'installateur.
  static const languesLivrees = ['fra', 'eng'];

  /// Le chemin d'un moteur réglé à la main (variable d'environnement), prioritaire sur `{app}\ocr\tesseract.exe`.
  static const variableChemin = 'SIGH_OCR_TESSERACT';

  /// Le résultat d'un processus : code retour (`-1` : non démarré ou délai dépassé), sortie standard, sortie d'erreur.
  static Future<({int code, String sortie, String erreur})> Function(String exe, List<String> args, Duration delai) lanceur = (exe, args, delai) async {
    // Sous `flutter test` (variable FLUTTER_TEST) : AUCUN processus ; un test injecte son propre lanceur (faux moteur).
    if (Platform.environment.containsKey('FLUTTER_TEST')) return (code: -1, sortie: '', erreur: 'aucun processus sous flutter test');
    try {
      final p = await Process.start(exe, args, runInShell: false);
      final sortie = <int>[];
      final erreur = <int>[];
      final a = p.stdout.listen(sortie.addAll, onError: (_) {}).asFuture<void>().catchError((_) {});
      final b = p.stderr.listen(erreur.addAll, onError: (_) {}).asFuture<void>().catchError((_) {});
      final code = await p.exitCode.timeout(delai, onTimeout: () {
        p.kill();
        return -1;
      });
      await Future.wait([a, b]).timeout(const Duration(seconds: 5), onTimeout: () => const []);
      return (code: code, sortie: utf8.decode(sortie, allowMalformed: true), erreur: code == -1 && erreur.isEmpty ? 'délai dépassé' : utf8.decode(erreur, allowMalformed: true));
    } catch (_) {
      return (code: -1, sortie: '', erreur: 'moteur impossible à lancer');
    }
  };

  /// Un fichier existe-t-il ? Injectable (un test n'a pas besoin du vrai disque).
  static bool Function(String chemin) fichierExiste = (c) => File(c).existsSync();

  /// Le dossier du programme (là où `ocr\` est installé).
  static String Function() dossierProgramme = () => File(Platform.resolvedExecutable).parent.path;

  /// Le chemin réglé à la main, s'il y en a un.
  static String? Function() cheminRegle = () {
    final v = Platform.environment[variableChemin];
    return v == null || v.trim().isEmpty ? null : v.trim();
  };

  final String exe;
  final String tessdata;
  final Duration delaiProcessus;

  @override
  final String version;
  @override
  final List<String> langues;

  @override
  String get id => idMoteur;
  @override
  String get libelle => 'Tesseract $version (local)';
  @override
  List<String> get formats => const ['png', 'jpeg', 'webp'];

  static String _joindre(String a, String b) => a.endsWith('\\') || a.endsWith('/') ? '$a$b' : '$a${Platform.pathSeparator}$b';

  static String _parent(String chemin) {
    final i = chemin.lastIndexOf(RegExp(r'[\\/]'));
    return i <= 0 ? '.' : chemin.substring(0, i);
  }

  /// Le chemin attendu du moteur : le chemin réglé, sinon `{programme}\ocr\tesseract.exe`.
  static String cheminAttendu() => cheminRegle() ?? _joindre(_joindre(dossierProgramme(), 'ocr'), 'tesseract.exe');

  /// Cherche le moteur sur ce poste. `moteur` est `null` quand il est absent, et `raison` le dit (écran, journal) : jamais une lecture promise sans moteur.
  static Future<({MoteurTesseract? moteur, String raison})> detecter({String? chemin}) async {
    final exe = chemin ?? cheminAttendu();
    if (!fichierExiste(exe)) {
      return (moteur: null, raison: 'le moteur Tesseract n’est pas installé sur ce poste ($exe est absent) : réinstaller le poste avec son moteur de lecture');
    }
    final tessdata = _joindre(_parent(exe), 'tessdata');
    final langues = [for (final l in languesLivrees) if (fichierExiste(_joindre(tessdata, '$l.traineddata'))) l];
    if (langues.isEmpty) {
      return (moteur: null, raison: 'les données de langue de Tesseract sont absentes ($tessdata) : réinstaller le poste avec son moteur de lecture');
    }
    final v = await lanceur(exe, const ['--version'], const Duration(seconds: 20));
    if (v.code != 0) {
      return (moteur: null, raison: 'Tesseract ne démarre pas sur ce poste (${_courte(v.erreur.isEmpty ? v.sortie : v.erreur)})');
    }
    final m = RegExp(r'tesseract\s+v?([0-9][0-9A-Za-z.\-]*)', caseSensitive: false).firstMatch('${v.sortie}\n${v.erreur}');
    return (moteur: MoteurTesseract._(exe: exe, tessdata: tessdata, version: m?.group(1) ?? 'inconnue', langues: langues), raison: 'Tesseract ${m?.group(1) ?? ''} détecté'.trim());
  }

  static String _courte(String brut) {
    final l = brut.split(RegExp(r'[\r\n]+')).map((s) => s.trim()).where((s) => s.isNotEmpty).firstOrNull ?? 'raison inconnue';
    return l.length > 90 ? '${l.substring(0, 90)}…' : l;
  }

  @override
  Future<ResultatOcr> lire(EntreeOcr entree) async {
    if (!langues.contains(entree.langue)) {
      throw ErreurOcr(ocrRefus(CodeOcr.langueAbsente, 'Tesseract ne lit pas la langue « ${entree.langue} » (langues installées : ${langues.join(', ')})'));
    }
    final debut = DateTime.now();
    final dossier = Directory.systemTemp.createTempSync('sigh-ocr-');
    try {
      final image = File(_joindre(dossier.path, 'page.${entree.format == 'jpeg' ? 'jpg' : entree.format}'));
      image.writeAsBytesSync(entree.octets, flush: true);
      final r = await lanceur(exe, [image.path, 'stdout', '-l', entree.langue, '--tessdata-dir', tessdata, '--psm', '3', 'tsv'], delaiProcessus);
      if (r.code != 0) {
        throw ErreurOcr(ocrRefus(CodeOcr.moteurEnEchec, 'Tesseract s’est arrêté (code ${r.code}) : ${_courte(r.erreur.isEmpty ? r.sortie : r.erreur)}'));
      }
      final lu = lireTsv(r.sortie);
      return ResultatOcr(
          texte: lu.texte, mots: lu.mots, langue: entree.langue, moteur: id, version: version, pages: 1, dureeMs: DateTime.now().difference(debut).inMilliseconds);
    } finally {
      try {
        dossier.deleteSync(recursive: true);
      } catch (_) {}
    }
  }

  /// Lit la sortie TSV de Tesseract (niveau 5 = mot) : le texte, ligne par ligne, un saut de ligne vide entre deux paragraphes, et les mots avec leur confiance (0 à 1).
  static ({String texte, List<MotOcr> mots}) lireTsv(String tsv) {
    final mots = <MotOcr>[];
    final sortie = StringBuffer();
    String? ligneCourante;
    String? paragrapheCourant;
    var premiere = true;
    for (final brute in const LineSplitter().convert(tsv)) {
      final c = brute.split('\t');
      if (c.length < 12 || c[0] != '5') continue;
      final mot = c.sublist(11).join('\t').trim();
      if (mot.isEmpty) continue;
      final cleLigne = '${c[2]}.${c[3]}.${c[4]}';
      final clePar = '${c[2]}.${c[3]}';
      if (cleLigne != ligneCourante) {
        if (!premiere) sortie.write(clePar != paragrapheCourant ? '\n\n' : '\n');
        ligneCourante = cleLigne;
        paragrapheCourant = clePar;
      } else {
        sortie.write(' ');
      }
      premiere = false;
      sortie.write(mot);
      final conf = double.tryParse(c[10]);
      mots.add(MotOcr(mot, conf == null || conf < 0 ? null : (conf / 100).clamp(0.0, 1.0)));
    }
    return (texte: sortie.toString(), mots: mots);
  }

  /// Utile aux tests : un moteur sans détection (chemins posés à la main).
  static MoteurTesseract pourTest({required String exe, String version = '5.4.0', List<String> langues = const ['fra', 'eng']}) =>
      MoteurTesseract._(exe: exe, tessdata: _joindre(_parent(exe), 'tessdata'), version: version, langues: langues);
}
