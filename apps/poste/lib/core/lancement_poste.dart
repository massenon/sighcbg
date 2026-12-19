/// LES ARGUMENTS DE LANCEMENT DU POSTE (décisions de la Direction du 25/11/2026, « démarrage automatique de la mère »).
///
/// `--reduit` (ou `--minimise`) : la fenêtre démarre RÉDUITE dans la barre des tâches. C'est l'argument que pose la tâche planifiée « SIGH-CBG, poste mère »
/// (déclenchée à l'ouverture de session de la machine du serveur) : la mère démarre son service local et son pont vers le relais SANS qu'un humain ait à
/// s'asseoir devant le serveur. Il ne change NI les droits NI la session : les écrans exigent toujours la connexion de l'utilisateur.
library;

/// Les arguments reconnus (casse indifférente) pour démarrer réduit.
const List<String> argumentsDemarrageReduit = ['--reduit', '--minimise'];

/// Le lancement demande-t-il une fenêtre réduite ?
bool demarrageReduit(List<String> arguments) => arguments.any((a) => argumentsDemarrageReduit.contains(a.trim().toLowerCase()));

/// Le lancement en cours (lu par `main` et par l'écran « Service et démarrage » de la mère).
class LancementPoste {
  LancementPoste._();

  /// `true` : le logiciel a été lancé réduit (par la tâche planifiée du poste mère, le plus souvent).
  static bool reduit = false;
}
