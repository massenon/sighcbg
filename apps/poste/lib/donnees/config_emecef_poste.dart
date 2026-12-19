import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';

import '../sync/config_pair.dart';

/// Le dossier où vit `emecef.json` : posé par `main.dart` (comme celui de `smtp.json`). Absent (tests sans dossier), l'écran le dit.
class EtatEmecefPoste {
  const EtatEmecefPoste._();
  static String? dossier;
}

/// LE JETON e-MECeF de CE poste : le JWT d'authentification du compte e-MECeF de la clinique (en-tête `Bearer` de l'API de la DGI), dans `emecef.json` du dossier de données.
///
/// Règles (Direction, 02/12/2026) : il est SAISI aux paramètres, CHIFFRÉ (AES-256-GCM sous la clé locale du poste, celle qui chiffre déjà le magasin), MASQUÉ à
/// l'écran, et [lireBrut] ne dit que « défini ou non » : il n'est JAMAIS relu par un écran, jamais écrit dans le magasin (donc ni journal d'audit, ni synchronisation, ni exportation, ni
/// sauvegarde du magasin), jamais copié dans un message. Sans clé locale (`SIGH_CHIFFREMENT=non`), le jeton est REFUSÉ (jamais rangé en clair, contrairement au mot de passe SMTP) :
/// le refus se nomme. Un fichier altéré, ou chiffré par un autre poste, n'est pas deviné.
class ConfigEmecefPoste {
  const ConfigEmecefPoste._();

  static const _aad = 'emecef.json:jeton';
  static final _aes = AesGcm.with256bits().toSync();

  static File _fichier(String dossier) => File('$dossier/emecef.json');

  static Map<String, Object?> _lire(String dossier) {
    final f = _fichier(dossier);
    if (!f.existsSync()) return {};
    try {
      final j = jsonDecode(f.readAsStringSync());
      return j is Map ? j.cast<String, Object?>() : {};
    } catch (_) {
      return {};
    }
  }

  static void _ecrire(String dossier, Map<String, Object?> m) {
    Directory(dossier).createSync(recursive: true);
    final cible = _fichier(dossier);
    final tmp = File('${cible.path}.tmp');
    tmp.writeAsStringSync(const JsonEncoder.withIndent('  ').convert(m), flush: true);
    tmp.renameSync(cible.path);
  }

  /// Ce que l'écran a le droit de voir : jamais le jeton, ni son chiffré.
  static Map<String, Object?> lireBrut(String dossier) {
    final j = _lire(dossier);
    final defini = '${j['jeton_chiffre'] ?? ''}'.isNotEmpty;
    return {
      'jetonDefini': defini,
      'jetonIllisible': defini && _essayer(() => _dechiffrer('${j['jeton_chiffre']}', ConfigPairPoste.cleLocale)) == null,
      'saisiLe': j['saisiLe'],
      'testeLe': j['testeLe'],
      'testeOk': j['testeOk'],
      'testeEchec': j['testeEchec'],
    };
  }

  static T? _essayer<T>(T Function() f) {
    try {
      return f();
    } on FormatException {
      return null;
    }
  }

  static String _dechiffrer(String b64, List<int>? locale) {
    if (locale == null) throw const FormatException('emecef.json : le jeton est chiffré par la clé locale de ce poste, qui n’est pas disponible (SIGH_CHIFFREMENT=non ?)');
    try {
      final boite = SecretBox.fromConcatenation(base64.decode(b64), nonceLength: 12, macLength: 16);
      return utf8.decode(_aes.decryptSync(boite, secretKeyData: SecretKeyData(locale), aad: utf8.encode(_aad)));
    } catch (_) {
      throw const FormatException('emecef.json : le jeton est illisible (fichier altéré, ou chiffré par un autre poste ou une autre session Windows)');
    }
  }

  /// Le jeton en clair, EN MÉMOIRE seulement, pour l'en-tête d'une requête. `''` s'il n'y en a pas ou s'il est illisible (le test et la transmission le disent : « jeton »).
  static String jeton(String dossier) {
    final j = _lire(dossier);
    final c = '${j['jeton_chiffre'] ?? ''}';
    if (c.isEmpty) return '';
    return _essayer(() => _dechiffrer(c, ConfigPairPoste.cleLocale)) ?? '';
  }

  /// Enregistre le jeton, CHIFFRÉ. Un jeton vide ne change rien. Refus nommé (`FormatException`) sans clé locale : jamais rangé en clair.
  static void ecrireJeton(String dossier, String jeton) {
    final t = jeton.trim();
    if (t.isEmpty) return;
    final locale = ConfigPairPoste.cleLocale;
    if (locale == null) {
      throw const FormatException('Le jeton e-MECeF ne se range que chiffré : la clé locale du poste n’est pas disponible (SIGH_CHIFFREMENT=non). Rien n’a été enregistré.');
    }
    final boite = _aes.encryptSync(utf8.encode(t), secretKeyData: SecretKeyData(locale), aad: utf8.encode(_aad));
    final j = _lire(dossier)
      ..['jeton_chiffre'] = base64.encode(boite.concatenation())
      ..['saisiLe'] = DateTime.now().toIso8601String()
      ..remove('testeOk')
      ..remove('testeLe')
      ..remove('testeEchec');
    _ecrire(dossier, j);
  }

  /// Retire le jeton (révocation ou changement de compte).
  static void effacerJeton(String dossier) {
    final j = _lire(dossier)
      ..remove('jeton_chiffre')
      ..remove('saisiLe')
      ..remove('testeOk')
      ..remove('testeLe')
      ..remove('testeEchec');
    _ecrire(dossier, j);
  }

  /// Retient le résultat du dernier test (sans le jeton : [echec] est le motif déjà épuré).
  static void noterTest(String dossier, {required bool ok, String? echec}) {
    // Le jeton commun de la clinique vit dans la configuration (10/12/2026) : le résultat du test se retient même sans jeton rangé dans ce fichier.
    final j = _lire(dossier);
    j['testeOk'] = ok;
    j['testeLe'] = DateTime.now().toIso8601String();
    j['testeEchec'] = echec;
    _ecrire(dossier, j);
  }
}
