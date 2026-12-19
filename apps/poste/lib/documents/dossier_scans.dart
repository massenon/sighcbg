import 'dart:io';

import 'package:sigh_domaine/sigh_domaine.dart' show docNomNormaliseValide;

import '../core/dossier_donnees.dart' show dossierApplication;
import '../kit/dossier_documents.dart' show documentsUtilisateur;

/// LE DOSSIER DES SCANS PAR DÉFAUT DU POSTE MÈRE (demande de l'utilisateur, 11/12/2026) : « Documents\SIGH-<clinique>\scans » de l'utilisateur Windows, au lieu de
/// « %LOCALAPPDATA%\<application>\donnees\scans », que personne ne retrouve. Le nom du dossier est FIXE (`SIGH-CBG`, `SIGH-CNT`), tiré du nom de l'application et non du
/// sigle modifiable : changer le sigle ne déplace pas les scans.
///
/// Trois garde-fous :
///  * « Documents » introuvable ou non inscriptible : l'ancien dossier reste celui des scans (aucun démarrage empêché) ;
///  * « Documents » REDIRIGÉ VERS ONEDRIVE (ou tout dossier synchronisé par un service en ligne) : l'ancien dossier reste celui des scans. Les scans portent des
///    données de santé nominatives ; les envoyer en clair chez un hébergeur tiers serait une fuite, et le relais lui-même ne les voit jamais ;
///  * un réglage explicite de la clinique (« Changer le dossier », réglage `dossierScans`) l'emporte toujours : ce module ne fixe que le DÉFAUT.
///
/// MIGRATION : un poste déjà en service garde ses fichiers dans l'ancien dossier tant qu'ils n'ont pas été COPIÉS et RELUS dans le nouveau (le déplacement de la mère :
/// copie, empreinte SHA-256 relue, bascule). L'ancien dossier n'est jamais vidé (RG-14) : un fichier témoin `DEPLACE-VERS-DOCUMENTS.txt` y dit où sont passés les scans,
/// et c'est lui qui fait démarrer les fois suivantes directement sur le nouveau dossier.
class DossierScans {
  DossierScans._();

  /// Le nom du fichier témoin laissé dans l'ancien dossier après la copie vérifiée.
  static const String temoin = 'DEPLACE-VERS-DOCUMENTS.txt';

  /// Le nom du dossier sous « Documents » : `SIGHCBG` → `SIGH-CBG`.
  static String get nomDossier => dossierApplication.startsWith('SIGH') ? 'SIGH-${dossierApplication.substring(4)}' : dossierApplication;

  /// Rend le chemin de « Documents » (`null` : introuvable). Injectable : un test n'écrit pas chez l'utilisateur.
  static String? Function() documents = documentsUtilisateur;

  static void reinitialiser() => documents = documentsUtilisateur;

  /// Le dossier est-il synchronisé par un service en ligne (OneDrive, Dropbox, Google Drive, iCloud) ?
  static bool estSynchroniseEnLigne(String chemin) => RegExp(r'onedrive|dropbox|google ?drive|icloud', caseSensitive: false).hasMatch(chemin);

  /// Le dossier des scans sous « Documents », s'il peut être créé et écrit et n'est pas synchronisé en ligne ; sinon `null`.
  static String? sousDocuments() {
    try {
      final doc = documents();
      if (doc == null || doc.isEmpty || !Directory(doc).existsSync() || estSynchroniseEnLigne(doc)) return null;
      final sep = Platform.pathSeparator;
      final cible = Directory('$doc$sep$nomDossier${sep}scans');
      cible.createSync(recursive: true);
      final essai = File('${cible.path}$sep.ecriture-${DateTime.now().microsecondsSinceEpoch}');
      essai.writeAsStringSync('');
      essai.deleteSync();
      return cible.path;
    } catch (_) {
      return null;
    }
  }

  /// L'ancien dossier tient-il des scans (fichiers au nom normalisé) ?
  static bool tientDesScans(String dossier) {
    try {
      final d = Directory(dossier);
      if (!d.existsSync()) return false;
      return d.listSync().whereType<File>().any((f) => docNomNormaliseValide(f.uri.pathSegments.last));
    } catch (_) {
      return false;
    }
  }

  /// L'ancien dossier a-t-il déjà été recopié (fichier témoin présent) ?
  static bool dejaDeplace(String ancien) => File('$ancien${Platform.pathSeparator}$temoin').existsSync();

  /// Le dossier sur lequel la mère DÉMARRE, et le dossier vers lequel il reste à recopier les scans (`null` : rien à recopier).
  ///  * « Documents » inutilisable : l'ancien dossier, rien à recopier ;
  ///  * ancien dossier vide, ou déjà recopié : le dossier sous « Documents » ;
  ///  * ancien dossier qui tient des scans non recopiés : la mère démarre sur l'ancien (rien n'est perdu si la copie échoue), puis les recopie ([migrer]).
  static ({String demarrage, String? aMigrerVers}) choisir(String ancien) {
    final nouveau = sousDocuments();
    if (nouveau == null || nouveau == ancien) return (demarrage: ancien, aMigrerVers: null);
    if (!tientDesScans(ancien) || dejaDeplace(ancien)) return (demarrage: nouveau, aMigrerVers: null);
    return (demarrage: ancien, aMigrerVers: nouveau);
  }

  /// Écrit le fichier témoin dans l'ancien dossier, une fois la copie vérifiée faite.
  static void marquerDeplace(String ancien, String nouveau, DateTime quand) {
    try {
      File('$ancien${Platform.pathSeparator}$temoin').writeAsStringSync(
          'Les scans de ce dossier ont été COPIÉS le ${quand.toIso8601String()} vers :\r\n$nouveau\r\n\r\n'
          'Chaque fichier a été relu et comparé à son empreinte avant la bascule. Ce dossier n’est plus utilisé par le logiciel ; il est conservé (rien ne se supprime). '
          'À l’administrateur de l’archiver sur un support protégé.\r\n');
    } catch (_) {/* le témoin manque : la mère redémarrera sur l'ancien dossier et recopiera, sans rien perdre */}
  }
}
