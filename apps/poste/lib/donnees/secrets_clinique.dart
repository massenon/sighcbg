import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:sigh_domaine/sigh_domaine.dart' show mecefColSecrets, mecefIdJetonClinique, rhColSecretsBadges;

import '../sync/config_pair.dart';
import 'magasin.dart';

/// LES SECRETS DE LA CLINIQUE, CHIFFRÉS PARTOUT (décision de l'utilisateur du 10/12/2026, V-SEC-1012-SECRETS-REPOS) : le jeton e-MECeF (`secretsEmecef`) et la clé de signature des
/// badges (`secretsRh`) ne sont plus jamais écrits en clair. La fiche porte [champ] (`valeurChiffree`) : AES-256-GCM par la CLÉ DE LA CLINIQUE (commune aux postes : celle des
/// enveloppes du relais et des scans), données authentifiées `secret|<collection>|<fiche>` (une valeur recopiée dans une autre fiche ne se déchiffre pas). Le magasin du poste, la base
/// de la mère (SQLite comme PostgreSQL), son journal d'opérations, ses sauvegardes et les échanges ne voient donc que le chiffré ; seul le poste qui s'en sert le déchiffre, au moment
/// de l'utiliser, en mémoire.
///
/// La clé : celle de la clinique ([cleClinique], posée par `main.dart` : la mère la tient de son service, un fileul de sa configuration « Rejoindre une clinique ») ; à défaut (poste
/// autonome qui n'a encore rejoint aucune clinique), la clé locale du poste ([ConfigPairPoste.cleLocale]), marquée `cle: poste` sur la fiche et rechiffrée par la clé de la clinique
/// dès que la mère la connaît ([migrerSecretsEnClair]). Sans AUCUNE clé (développement, `SIGH_CHIFFREMENT=non`, essais sans clé), le magasin entier est déjà en clair : la valeur reste
/// dans son champ historique, c'est dit ([chiffrementDisponible]).
class SecretsClinique {
  SecretsClinique._();

  /// Le champ chiffré des fiches de secrets.
  static const String champ = 'valeurChiffree';

  /// Le champ qui dit quelle clé a chiffré la valeur : `clinique` ou `poste`.
  static const String champCle = 'cle_de';

  /// Les champs EN CLAIR historiques, par collection (ils sont vidés à l'écriture chiffrée).
  static const Map<String, String> champsClairs = {mecefColSecrets: 'jeton', rhColSecretsBadges: 'cle'};

  /// La clé de la clinique en service sur ce poste (32 octets), ou `null`. Posée par `main.dart`.
  static List<int>? Function()? cleClinique;

  static final _aes = AesGcm.with256bits().toSync();

  static List<int>? get _clinique {
    final k = cleClinique?.call();
    return k != null && k.length == 32 ? k : null;
  }

  static List<int>? get _poste {
    final k = ConfigPairPoste.cleLocale;
    return k != null && k.length == 32 ? k : null;
  }

  /// Une clé est-elle disponible pour chiffrer ? Sinon la valeur reste dans son champ historique (poste sans aucun chiffrement).
  static bool get chiffrementDisponible => _clinique != null || _poste != null;

  static List<int> _aad(String collection, Object? id) => utf8.encode('secret|$collection|${id ?? ''}');

  /// Les champs à écrire pour ranger [valeur] dans la fiche [id] de [collection] : la valeur chiffrée, la clé utilisée, le champ clair VIDÉ. Sans aucune clé : le champ historique.
  static Map<String, Object?> champsPour(String collection, Object? id, String valeur) {
    final clair = champsClairs[collection]!;
    final k = _clinique ?? _poste;
    if (k == null) return {clair: valeur, champ: null, champCle: null};
    final b = _aes.encryptSync(utf8.encode(valeur), secretKeyData: SecretKeyData(k), nonce: _aes.newNonce(), aad: _aad(collection, id));
    return {champ: base64.encode(b.concatenation()), champCle: _clinique != null ? 'clinique' : 'poste', clair: null};
  }

  /// La valeur d'une fiche de secret, déchiffrée EN MÉMOIRE au moment de l'usage ; `''` si la fiche n'en porte pas ou si ce poste ne peut pas la lire (clé absente ou différente :
  /// jamais devinée). Une fiche d'avant la migration (champ clair) est lue telle quelle, le temps que la mère la rechiffre.
  static String valeur(String collection, Map<String, Object?>? f) {
    if (f == null) return '';
    final c = '${f[champ] ?? ''}';
    if (c.isEmpty) return '${f[champsClairs[collection]] ?? ''}'.trim();
    for (final k in [if (f[champCle] == 'poste') _poste else _clinique, _clinique, _poste]) {
      if (k == null) continue;
      try {
        final boite = SecretBox.fromConcatenation(base64.decode(c), nonceLength: 12, macLength: 16);
        return utf8.decode(_aes.decryptSync(boite, secretKeyData: SecretKeyData(k), aad: _aad(collection, f['id']))).trim();
      } catch (_) {/* autre clé */}
    }
    return '';
  }

  /// Le jeton e-MECeF de la clinique porté par le magasin (fiche [mecefIdJetonClinique]), déchiffré en mémoire ; `''` s'il n'est pas reçu, retiré ou illisible ici.
  static String jetonEmecef(Magasin m) {
    final f = m.collection(mecefColSecrets).parId(mecefIdJetonClinique);
    if (f == null || f['statut'] == 'archive') return '';
    return valeur(mecefColSecrets, f);
  }

  /// LA MIGRATION DES SECRETS EN CLAIR (au démarrage de la MÈRE, ou d'un poste qui n'a rejoint aucune clinique ; idempotente) : chaque fiche de secret qui porte encore sa valeur en
  /// clair, ou chiffrée par la clé locale alors que la clé de la clinique est connue, est réécrite chiffrée par la clé de la clinique, son champ clair VIDÉ, SANS journal d'audit
  /// (RG-12 : le geste est tracé, jamais la valeur). La fiche réécrite part vers les postes par la configuration diffusée : le journal d'opérations de la mère ne reçoit que le
  /// chiffré. Les lignes ANCIENNES de ce journal gardent ce qu'elles portaient (rien n'est supprimé, RG-14) : voir `docs/prd` (décision du 10/12/2026). Rend le nombre de fiches réécrites.
  static int migrerSecretsEnClair(Magasin m) {
    if (_clinique == null && _poste == null) return 0;
    var n = 0;
    for (final col in champsClairs.keys) {
      final c = m.collection(col);
      for (final f in List<Fiche>.of(c.toutes)) {
        final clair = '${f[champsClairs[col]] ?? ''}'.trim();
        final aRechiffrer = '${f[champ] ?? ''}'.isNotEmpty && f[champCle] == 'poste' && _clinique != null;
        if (clair.isEmpty && !aRechiffrer) continue;
        final v = clair.isNotEmpty ? clair : valeur(col, f);
        if (v.isEmpty) continue;
        c.mettreAJour(f['id'], champsPour(col, f['id'], v), journaliser: false);
        n++;
      }
    }
    if (n > 0) m.journaliser('Secrets de la clinique rechiffrés', 'SOCLE', 'configuration', 'secrets', null, {'fiches': n, 'valeur': 'jamais journalisée'});
    return n;
  }
}
