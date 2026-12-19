/// LA VERSION ET LA DATE DE CONSTRUCTION du poste, posées par `build_windows.bat` (`--dart-define=SIGH_VERSION=` lu dans `pubspec.yaml`,
/// `--dart-define=SIGH_DATE_CONSTRUCTION=AAAA-MM-JJ`). Sans elles (lancement de développement), la version par défaut est celle du `pubspec.yaml` (un essai le vérifie)
/// et la date est vide : l'écran « À propos » dit « construction de développement ».
const String versionPoste = String.fromEnvironment('SIGH_VERSION', defaultValue: '0.1.0');
const String dateConstructionPoste = String.fromEnvironment('SIGH_DATE_CONSTRUCTION');
