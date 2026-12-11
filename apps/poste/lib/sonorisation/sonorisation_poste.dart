import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:sigh_domaine/sigh_domaine.dart';

import '../core/config_clinique.dart';

/// LA SONORISATION DU POSTE (lot 1, `docs/prd/PRD-sonorisation.md`). Le service LIT et PARLE ; les règles (catalogue, aucune donnée nominative, volume, sourdine, plages
/// silencieuses, anti-rafale) sont dans `packages/domaine/lib/src/sonorisation/`.
///
/// Ordre de résolution d'une annonce (S-2) :
///  1. l'enregistrement PERSONNALISÉ de CE poste, `<données>/voix/<code>.wav` (voix humaine importée à l'écran) ;
///  2. le clip LIVRÉ `assets/audio/voix/<code>.wav`, à condition que la phrase pour laquelle il a été enregistré (`manifeste.json`) soit celle de l'événement AUJOURD'HUI
///     (le nom de la clinique ou une phrase a changé : le clip est périmé, on parle) ;
///  3. la synthèse vocale HORS LIGNE : Windows SAPI (`System.Speech`, PowerShell), Linux `espeak-ng` ou `espeak` ;
///  4. rien : le silence, et une ligne de journal. JAMAIS d'exception, JAMAIS de geste métier retardé (la lecture est lancée sans être attendue).
///
/// Les réglages sont PROPRES À CE POSTE (fichier `sonorisation.json` du dossier des données, jamais synchronisé), versionnés par date.
class SonorisationPoste {
  SonorisationPoste({
    String? dossier,
    DateTime Function()? horloge,
    Future<({int code, String sortie})> Function(String exe, List<String> args, Duration delai)? lanceur,
    Future<Uint8List?> Function(String code)? chargerLivre,
    Future<String?> Function()? chargerManifeste,
    String Function()? nomClinique,
    bool? windows,
    bool? linux,
    String? dossierTemporaire,
  })  : _dossier = dossier,
        _horloge = horloge ?? DateTime.now,
        _lanceur = lanceur ?? _lanceurReel,
        _chargerLivre = chargerLivre ?? _livreDepuisAssets,
        _chargerManifeste = chargerManifeste ?? _manifesteDepuisAssets,
        _nomClinique = nomClinique ?? _nomCliniqueIdentite,
        _windows = windows ?? Platform.isWindows,
        _linux = linux ?? Platform.isLinux,
        _tmp = dossierTemporaire ?? Directory.systemTemp.path {
    _versions = _lireVersions();
  }

  /// Le service du poste (créé à la première annonce sur le dossier des données de la configuration). Un test pose le sien.
  static SonorisationPoste? _courant;
  static SonorisationPoste get courant => _courant ??= SonorisationPoste(dossier: ConfigCliniquePoste.dossierEcriture);
  static set courant(SonorisationPoste? s) => _courant = s;

  /// Annonce l'événement [code] ; sans effet bloquant, sans exception. À appeler depuis n'importe quel geste du poste.
  static void annoncer(String code) {
    try {
      unawaited(courant.dire(code));
    } catch (_) {}
  }

  static const delaiMax = Duration(seconds: 25);
  static const dossierLivre = 'assets/audio/voix';
  static const nomFichierReglages = 'sonorisation.json';
  static const nomFichierJournal = 'sonorisation.journal.txt';
  static const maxVersions = 200;
  static const maxLignesJournal = 200;

  final String? _dossier;
  final DateTime Function() _horloge;
  final Future<({int code, String sortie})> Function(String exe, List<String> args, Duration delai) _lanceur;
  final Future<Uint8List?> Function(String code) _chargerLivre;
  final Future<String?> Function() _chargerManifeste;
  final String Function() _nomClinique;
  final bool _windows, _linux;
  final String _tmp;
  final MoteurAnnonces _moteur = MoteurAnnonces();
  List<VersionReglagesSonorisation> _versions = const [];
  Map<String, String>? _manifeste;
  Future<void> _file = Future.value();
  int _enAttente = 0;

  /// Le journal en mémoire (les plus récentes en dernier) : lu par l'écran et par les tests.
  final List<String> journal = [];

  // ------------------------------------------------------------------------------------------------------------------------------------ réglages

  File? get _fichierReglages => _dossier == null ? null : File('$_dossier${Platform.pathSeparator}$nomFichierReglages');

  List<VersionReglagesSonorisation> _lireVersions() {
    try {
      final f = _fichierReglages;
      if (f != null && f.existsSync()) return versionsSonorisationDepuisJson(f.readAsStringSync());
    } catch (_) {}
    return const [];
  }

  List<VersionReglagesSonorisation> get versions => List.unmodifiable(_versions);

  /// Les réglages EN VIGUEUR maintenant (version datée la plus récente atteinte, sinon le défaut du domaine).
  ReglagesSonorisation get reglages => reglagesSonorisationAu(_versions, _horloge());

  /// Enregistre de NOUVEAUX réglages : une version datée est AJOUTÉE (on n'écrase pas). Rend les refus nommés, liste vide si c'est fait.
  List<RefusSonorisation> enregistrer(ReglagesSonorisation r, {String auteur = ''}) {
    final refus = r.refus();
    if (refus.isNotEmpty) return refus;
    final v = [..._versions, VersionReglagesSonorisation(_horloge(), r, auteur: auteur)];
    _versions = v.length > maxVersions ? v.sublist(v.length - maxVersions) : v;
    try {
      final f = _fichierReglages;
      if (f != null) {
        f.parent.createSync(recursive: true);
        f.writeAsStringSync(versionsSonorisationVersJson(_versions), flush: true);
      }
    } catch (e) {
      _noter('réglages non écrits sur le disque ($e) : valables jusqu’à la fermeture du poste');
    }
    return const [];
  }

  // ------------------------------------------------------------------------------------------------------------------------------------ enregistrements personnalisés

  Directory? get _dossierVoix => _dossier == null ? null : Directory('$_dossier${Platform.pathSeparator}voix');

  File? fichierPersonnalise(String code) => _dossierVoix == null || !_codeSur(code) ? null : File('${_dossierVoix!.path}${Platform.pathSeparator}$code.wav');

  bool aEnregistrementPersonnalise(String code) {
    try {
      return fichierPersonnalise(code)?.existsSync() ?? false;
    } catch (_) {
      return false;
    }
  }

  static bool _codeSur(String code) => RegExp(r'^[a-z0-9_]+$').hasMatch(code);

  /// Importe un WAV pour [code] : refus nommé s'il n'est pas un WAV PCM lisible ; l'enregistrement prend le pas sur le clip livré.
  RefusSonorisation? importer(String code, Uint8List octets) {
    if (evenementSonore(code) == null) return RefusSonorisation(sonRefusEvenement, 'Événement inconnu : « $code ».', 'Choisir un événement de la liste.');
    final infos = lireEnteteWav(octets);
    if (infos == null) {
      return const RefusSonorisation('SON_WAV_ILLISIBLE', 'Le fichier n’est pas un WAV PCM lisible (8 ou 16 bits).',
          'Convertir l’enregistrement : ffmpeg -i prise.m4a -ac 1 -ar 22050 -c:a pcm_s16le fichier.wav');
    }
    if (octets.length > 8 * 1024 * 1024) {
      return const RefusSonorisation('SON_WAV_TROP_LONG', 'Le fichier dépasse 8 Mo : une annonce dure quelques secondes.', 'Couper l’enregistrement à la phrase.');
    }
    final f = fichierPersonnalise(code);
    if (f == null) return const RefusSonorisation('SON_DOSSIER_ABSENT', 'Le dossier des données du poste est introuvable.', 'Relancer le poste.');
    try {
      f.parent.createSync(recursive: true);
      f.writeAsBytesSync(octets, flush: true);
    } catch (e) {
      return RefusSonorisation('SON_ECRITURE', 'L’enregistrement n’a pas pu être écrit ($e).', 'Vérifier les droits d’écriture du dossier des données.');
    }
    _noter('enregistrement personnalisé importé : $code');
    return null;
  }

  /// « Rétablir la voix livrée » : retire l'enregistrement personnalisé de CE poste.
  bool retablir(String code) {
    try {
      final f = fichierPersonnalise(code);
      if (f != null && f.existsSync()) {
        f.deleteSync();
        _noter('voix livrée rétablie : $code');
        return true;
      }
    } catch (_) {}
    return false;
  }

  // ------------------------------------------------------------------------------------------------------------------------------------ annonce

  /// La phrase d'aujourd'hui pour [code] (variables prises de l'identité), `null` si elle ne peut pas être dite.
  String? phrase(String code) {
    final e = evenementSonore(code);
    if (e == null) return null;
    final r = phraseParlee(e, variables: {'clinique': _nomClinique()});
    if (r.refus != null) _noter('phrase refusée pour $code : ${r.refus}');
    return r.phrase;
  }

  /// Décide (règles du domaine) puis joue. Rend la raison et la source ; ne lève jamais.
  Future<ResultatAnnonce> dire(String code, {bool ignorerLesRegles = false}) async {
    try {
      final maintenant = _horloge();
      final r = reglages;
      final raison = ignorerLesRegles ? (evenementSonore(code) == null ? RaisonSon.evenementInconnu : RaisonSon.annoncer) : _moteur.decider(code, maintenant, r);
      if (raison != RaisonSon.annoncer) {
        if (raison == RaisonSon.evenementInconnu) _noter('événement inconnu ignoré : $code');
        return ResultatAnnonce(raison, 'aucune');
      }
      final p = phrase(code);
      if (p == null) return ResultatAnnonce(raison, 'aucune', motif: 'phrase impossible à composer');
      if (_enAttente >= 3) {
        _noter('file d’annonces pleine : $code abandonnée');
        return ResultatAnnonce(raison, 'aucune', motif: 'file pleine');
      }
      // Le volume de lecture : celui des réglages, relevé au plancher pour une alerte critique (décision du 03/12/2026).
      final volume = r.volumeEffectif(code);
      final source = await _preparer(code, p);
      _enAttente++;
      final completer = Completer<ResultatAnnonce>();
      _file = _file.then((_) async {
        try {
          completer.complete(await _jouer(code, p, source, volume));
        } catch (e) {
          _noter('lecture impossible pour $code ($e)');
          completer.complete(ResultatAnnonce(raison, 'aucune', motif: '$e'));
        } finally {
          _enAttente--;
        }
      });
      // La lecture se déroule en arrière-plan : le geste métier n'attend jamais la voix. Un appelant qui veut le résultat (écran, test) attend [completer].
      return await completer.future;
    } catch (e) {
      _noter('annonce $code abandonnée ($e)');
      return ResultatAnnonce(RaisonSon.annoncer, 'aucune', motif: '$e');
    }
  }

  /// « Écouter » : joue l'événement quel que soit l'état (sourdine, plage silencieuse, événement désactivé), au volume réglé (au moins 30 pour qu'on entende).
  Future<ResultatAnnonce> ecouter(String code) => dire(code, ignorerLesRegles: true);

  /// Quelle voix serait utilisée pour [code] : `enregistrement`, `livre` ou `synthese` (sans rien jouer).
  Future<String> sourceDe(String code) async => (await _preparer(code, phrase(code) ?? '')).$1;

  Future<(String, Uint8List?)> _preparer(String code, String phrase) async {
    try {
      final f = fichierPersonnalise(code);
      if (f != null && f.existsSync()) return ('enregistrement', f.readAsBytesSync());
    } catch (e) {
      _noter('enregistrement personnalisé illisible pour $code ($e)');
    }
    try {
      _manifeste ??= await _lireManifeste();
      if (_manifeste![code] == phrase) {
        final b = await _chargerLivre(code);
        if (b != null && lireEnteteWav(b) != null) return ('livre', b);
      }
    } catch (_) {}
    return ('synthese', null);
  }

  Future<Map<String, String>> _lireManifeste() async {
    try {
      final t = await _chargerManifeste();
      if (t == null) return {};
      final j = jsonDecode(t);
      final c = j is Map ? j['clips'] : null;
      return c is Map ? {for (final e in c.entries) '${e.key}': '${e.value}'} : {};
    } catch (_) {
      return {};
    }
  }

  Future<ResultatAnnonce> _jouer(String code, String phrase, (String, Uint8List?) source, int volume) async {
    if (volume <= 0) return const ResultatAnnonce(RaisonSon.volumeNul, 'aucune');
    final (origine, octets) = source;
    if (octets != null) {
      final ok = await _jouerWav(code, appliquerVolume(octets, volume));
      if (ok) return ResultatAnnonce(RaisonSon.annoncer, origine);
      _noter('lecture du clip $origine impossible pour $code : repli sur la synthèse');
    }
    final ok = await _parler(phrase, volume);
    if (ok) return ResultatAnnonce(RaisonSon.annoncer, 'synthese');
    _noter('aucun moteur vocal ni périphérique audio disponible : $code reste silencieuse');
    return const ResultatAnnonce(RaisonSon.annoncer, 'aucune', motif: 'aucun moteur');
  }

  Future<bool> _jouerWav(String code, Uint8List octets) async {
    try {
      final f = File('$_tmp${Platform.pathSeparator}sigh_voix_$code.wav');
      f.writeAsBytesSync(octets, flush: true);
      final chemin = f.path.replaceAll("'", "''");
      if (_windows) {
        final r = await _lanceur('powershell', ['-NoProfile', '-NonInteractive', '-WindowStyle', 'Hidden', '-Command', "\$ErrorActionPreference='Stop'; (New-Object System.Media.SoundPlayer '$chemin').PlaySync()"], delaiMax);
        return r.code == 0;
      }
      if (_linux) {
        for (final lecteur in const ['aplay', 'paplay']) {
          final r = await _lanceur(lecteur, lecteur == 'aplay' ? ['-q', f.path] : [f.path], delaiMax);
          if (r.code == 0) return true;
        }
      }
    } catch (e) {
      _noter('lecture du WAV impossible ($e)');
    }
    return false;
  }

  Future<bool> _parler(String phrase, int volume) async {
    try {
      if (_windows) {
        final texte = phrase.replaceAll("'", "''");
        final script = "\$ErrorActionPreference='Stop'; Add-Type -AssemblyName System.Speech; \$s = New-Object System.Speech.Synthesis.SpeechSynthesizer; "
            "try { \$s.SelectVoiceByHints([System.Speech.Synthesis.VoiceGender]::NotSet, [System.Speech.Synthesis.VoiceAge]::NotSet, 0, [System.Globalization.CultureInfo]::GetCultureInfo('fr-FR')) } catch {}; "
            "\$s.Volume = $volume; \$s.Speak('$texte')";
        final r = await _lanceur('powershell', ['-NoProfile', '-NonInteractive', '-WindowStyle', 'Hidden', '-Command', script], delaiMax);
        return r.code == 0;
      }
      if (_linux) {
        for (final moteur in const ['espeak-ng', 'espeak']) {
          final r = await _lanceur(moteur, ['-v', 'fr', '-a', '${(volume * 2).clamp(0, 200)}', phrase], delaiMax);
          if (r.code == 0) return true;
        }
      }
    } catch (e) {
      _noter('synthèse vocale impossible ($e)');
    }
    return false;
  }

  // ------------------------------------------------------------------------------------------------------------------------------------ journal

  void _noter(String texte) {
    final l = '${_horloge().toIso8601String()} $texte';
    journal.add(l);
    if (journal.length > maxLignesJournal) journal.removeRange(0, journal.length - maxLignesJournal);
    try {
      final d = _dossier;
      if (d != null && !Platform.environment.containsKey('FLUTTER_TEST')) {
        final f = File('$d${Platform.pathSeparator}$nomFichierJournal');
        if (f.existsSync() && f.lengthSync() > 200 * 1024) f.deleteSync();
        f.parent.createSync(recursive: true);
        f.writeAsStringSync('$l\n', mode: FileMode.append, flush: true);
      }
    } catch (_) {}
  }

  // ------------------------------------------------------------------------------------------------------------------------------------ valeurs par défaut des dépendances

  static String _nomCliniqueIdentite() => nomParleDeLIdentite(IdentiteClinique.nomCourt.isEmpty ? IdentiteClinique.nom : IdentiteClinique.nomCourt);

  static Future<Uint8List?> _livreDepuisAssets(String code) async {
    try {
      final d = await rootBundle.load('$dossierLivre/$code.wav');
      return d.buffer.asUint8List(d.offsetInBytes, d.lengthInBytes);
    } catch (_) {
      return null;
    }
  }

  static Future<String?> _manifesteDepuisAssets() async {
    try {
      return await rootBundle.loadString('$dossierLivre/manifeste.json');
    } catch (_) {
      return null;
    }
  }

  static Future<({int code, String sortie})> _lanceurReel(String exe, List<String> args, Duration delai) async {
    // Sous `flutter test` : aucun processus, aucun son ; un test injecte son propre lanceur.
    if (Platform.environment.containsKey('FLUTTER_TEST')) return (code: 0, sortie: '');
    try {
      final p = await Process.start(exe, args);
      final sortie = StringBuffer();
      p.stdout.transform(const SystemEncoding().decoder).listen(sortie.write, onError: (_) {});
      p.stderr.transform(const SystemEncoding().decoder).listen(sortie.write, onError: (_) {});
      final code = await p.exitCode.timeout(delai, onTimeout: () {
        p.kill();
        return -1;
      });
      return (code: code, sortie: sortie.toString().trim());
    } catch (_) {
      return (code: -1, sortie: 'processus impossible à lancer');
    }
  }
}

/// Le résultat d'une annonce : [raison] (annoncer ou la raison du silence), [source] (`enregistrement`, `livre`, `synthese`, `aucune`).
class ResultatAnnonce {
  const ResultatAnnonce(this.raison, this.source, {this.motif});
  final RaisonSon raison;
  final String source;
  final String? motif;
  bool get jouee => raison == RaisonSon.annoncer && source != 'aucune';
}

/// L'en-tête d'un WAV PCM lisible, ou `null` : (canaux, fréquence, bits, début des données, taille des données).
({int canaux, int frequence, int bits, int debut, int taille})? lireEnteteWav(Uint8List b) {
  try {
    if (b.length < 44) return null;
    final d = ByteData.sublistView(b);
    String tag(int o) => String.fromCharCodes(b.sublist(o, o + 4));
    if (tag(0) != 'RIFF' || tag(8) != 'WAVE') return null;
    var o = 12;
    int? canaux, freq, bits;
    while (o + 8 <= b.length) {
      final id = tag(o);
      final n = d.getUint32(o + 4, Endian.little);
      if (id == 'fmt ') {
        if (d.getUint16(o + 8, Endian.little) != 1) return null;
        canaux = d.getUint16(o + 10, Endian.little);
        freq = d.getUint32(o + 12, Endian.little);
        bits = d.getUint16(o + 22, Endian.little);
      } else if (id == 'data') {
        if (canaux == null || freq == null || bits == null) return null;
        if (bits != 8 && bits != 16) return null;
        if (canaux < 1 || canaux > 2 || freq < 4000 || freq > 192000) return null;
        final taille = (o + 8 + n > b.length) ? b.length - (o + 8) : n;
        if (taille <= 0) return null;
        return (canaux: canaux, frequence: freq, bits: bits, debut: o + 8, taille: taille);
      }
      o += 8 + n + (n.isOdd ? 1 : 0);
    }
  } catch (_) {}
  return null;
}

/// Applique le volume (0 à 100) aux échantillons d'un WAV PCM 16 bits (copie ; 100 ou autre format : inchangé). Le volume du système reste maître.
Uint8List appliquerVolume(Uint8List wav, int volume) {
  final i = lireEnteteWav(wav);
  if (i == null || i.bits != 16 || volume >= 100) return wav;
  final v = volume.clamp(0, 100) / 100.0;
  final sortie = Uint8List.fromList(wav);
  final d = ByteData.sublistView(sortie);
  for (var o = i.debut; o + 1 < i.debut + i.taille; o += 2) {
    d.setInt16(o, (d.getInt16(o, Endian.little) * v).round().clamp(-32768, 32767), Endian.little);
  }
  return sortie;
}
