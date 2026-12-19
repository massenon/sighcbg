import 'dart:io';

/// Supprime un dossier temporaire de test. Sous Windows, un fichier SQLite ou un processus de la « vraie mère »
/// peut tenir encore son verrou quelques centaines de millisecondes après l'arrêt : la suppression est donc
/// réessayée, puis abandonnée en silence (le dossier est dans le répertoire temporaire du système). Ailleurs,
/// toute erreur de suppression reste une erreur du test.
Future<void> supprimerTemp(FileSystemEntity d) async {
  if (!Platform.isWindows) {
    if (d.existsSync()) d.deleteSync(recursive: true);
    return;
  }
  for (var i = 0; i < 20; i++) {
    try {
      if (d.existsSync()) d.deleteSync(recursive: true);
      return;
    } on FileSystemException {
      await Future<void>.delayed(const Duration(milliseconds: 250));
    }
  }
}
