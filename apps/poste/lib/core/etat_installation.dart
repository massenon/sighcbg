/// L'ÉTAT D'INSTALLATION DU POSTE (PRD-POSTE-premiere-installation, EF-INST-01 et 03, PLAN étape 2).
///
/// DONNÉE LOCALE DU POSTE, jamais synchronisée : elle décrit CE poste (où en est son assistant), pas la clinique. Chaque poste a la sienne. Elle vit dans
/// les paramètres persistants du poste ([ParametresPoste]), pas dans le magasin partagé.
///
/// Les quatre étapes de la modale « Configurations à faire » (arbitrage de la Direction du 02/11/2026) :
///  A `mere`            : activer la mère (relais, secret, clé de clinique). Faite, ou REPORTÉE si le relais est injoignable.
///  B `configurations`  : les configurations de la clinique (écrans `cfg-*`).
///  C `comptes`         : les comptes des autres agents, dont un SECOND administrateur (obligatoire avant la clôture).
///  D `appairages`      : les postes fileuls et les mobiles.
library;

/// Où en est le poste.
enum PhaseInstallation {
  /// Rien n'a été installé : l'assistant propose « Première installation » ou « Rejoindre une clinique » (si le poste n'a aucun compte non plus).
  nonInstalle,

  /// Le premier compte existe, l'assistant n'est pas clos : la modale s'ouvre sur le tableau de bord.
  enCours,

  /// L'assistant est clos : il n'apparaît plus qu'à l'administrateur système.
  cloturee,
}

/// L'état d'une étape. `reportee` n'existe que pour la mère (relais injoignable).
enum EtapeEtat { aFaire, reportee, faite }

/// Les identifiants des étapes, dans l'ordre.
const List<String> etapesInstallation = ['mere', 'configurations', 'comptes', 'appairages'];

const Map<String, String> libellesEtapesInstallation = {
  'mere': 'Activer la mère',
  'configurations': 'Configurer la clinique',
  'comptes': 'Créer les comptes des agents',
  'appairages': 'Appairer les postes et les mobiles',
};

class EtatInstallation {
  const EtatInstallation({this.creeLe, this.creePar, this.etapes = const {}, this.clotureLe, this.cloturePar, this.lignesVerifiees = const {}, this.validationsDepliees});

  /// L'état d'un poste jamais installé.
  static const vide = EtatInstallation();

  final DateTime? creeLe;
  final String? creePar;

  /// `etape -> 'reportee' | 'faite'` ; une étape absente est « à faire ».
  final Map<String, String> etapes;
  final DateTime? clotureLe;
  final String? cloturePar;

  /// Les écrans de configuration que l'administrateur a vérifiés SANS rien y changer (la détection ne voit que ce qui s'écrit).
  final Set<String> lignesVerifiees;

  /// LE BLOC « VALIDATIONS » de l'étape 2, replié ou déplié (décision de l'utilisateur du 10/12/2026) : le dernier choix fait sur CE poste (préférence locale, jamais
  /// synchronisée). `null` : aucun choix, le bloc est replié par défaut ; il ne s'ouvre plus de lui-même (décision du 11/12/2026), son titre dit ce qui reste à contresigner.
  final bool? validationsDepliees;

  PhaseInstallation get phase =>
      clotureLe != null ? PhaseInstallation.cloturee : (creeLe != null ? PhaseInstallation.enCours : PhaseInstallation.nonInstalle);

  EtapeEtat etat(String etape) => switch (etapes[etape]) {
        'faite' => EtapeEtat.faite,
        'reportee' => EtapeEtat.reportee,
        _ => EtapeEtat.aFaire,
      };

  /// L'étape A est-elle réglée (faite ou reportée) ? Les autres étapes l'EXIGENT : la mère s'active d'abord, mais elle peut attendre le relais.
  bool get mereReglee => etat('mere') != EtapeEtat.aFaire;

  /// Pourquoi l'étape est verrouillée (le motif affiché à côté de la ligne grisée), ou `null` si elle est ouverte. L'étape A n'est jamais verrouillée.
  ///
  /// L'étape 2 « Configurer la clinique » RESTE VERROUILLÉE tant que la mère n'est pas activée (comportement confirmé par l'utilisateur le 10/12/2026, garde
  /// `installation_etat_test`) ; son motif dit où part la configuration une fois la mère activée et la configuration validée : au relais, pour la synchronisation.
  String? motifVerrou(String etape) {
    if (etape == 'mere') return null;
    if (!mereReglee) return etape == 'configurations' ? motifVerrouConfigurations : motifVerrouMere;
    return null;
  }

  /// L'AVERTISSEMENT de l'étape 2 quand la mère est seulement REPORTÉE (décision de l'utilisateur du 10/12/2026) : l'étape reste ouverte (comportement gardé), mais ce qui s'y règle
  /// n'est diffusé à personne avant l'activation. `null` : rien à avertir (mère activée, ou étape encore verrouillée, ou autre étape).
  String? avertissement(String etape) => etape == 'configurations' && etat('mere') == EtapeEtat.reportee ? avertissementMereReportee : null;

  static const String avertissementMereReportee =
      'La mère n’est pas encore activée : ces réglages ne seront diffusés aux autres postes et au relais qu’à son activation.';

  static const String motifVerrouMere = 'Activer d’abord la mère : une configuration saisie avant n’est diffusée à personne.';
  static const String motifVerrouConfigurations =
      '$motifVerrouMere Après l’activation de la mère et la validation, la configuration part au relais pour la synchronisation des autres postes et des mobiles.';

  /// Toutes les étapes sont-elles `faite` ? La clôture exige en plus deux administrateurs (contrôlé par l'appelant, qui connaît les comptes).
  bool get toutesFaites => etapesInstallation.every((e) => etat(e) == EtapeEtat.faite);

  /// Combien d'étapes sont faites, sur quatre (la progression affichée).
  int get nombreFaites => etapesInstallation.where((e) => etat(e) == EtapeEtat.faite).length;

  /// Le premier compte vient d'être créé.
  EtatInstallation creer({required DateTime maintenant, required String par}) =>
      EtatInstallation(creeLe: maintenant, creePar: par, etapes: etapes, clotureLe: clotureLe, cloturePar: cloturePar, lignesVerifiees: lignesVerifiees, validationsDepliees: validationsDepliees);

  /// Marque une étape. Une étape inconnue est refusée (une faute de frappe ne doit pas passer pour une étape faite).
  EtatInstallation marquer(String etape, EtapeEtat valeur) {
    if (!etapesInstallation.contains(etape)) throw ArgumentError('Étape d’installation inconnue : $etape');
    final suite = Map<String, String>.of(etapes);
    switch (valeur) {
      case EtapeEtat.aFaire:
        suite.remove(etape);
      case EtapeEtat.reportee:
        suite[etape] = 'reportee';
      case EtapeEtat.faite:
        suite[etape] = 'faite';
    }
    return EtatInstallation(creeLe: creeLe, creePar: creePar, etapes: suite, clotureLe: clotureLe, cloturePar: cloturePar, lignesVerifiees: lignesVerifiees, validationsDepliees: validationsDepliees);
  }

  EtatInstallation cloturer({required DateTime maintenant, required String par}) =>
      EtatInstallation(creeLe: creeLe, creePar: creePar, etapes: etapes, clotureLe: maintenant, cloturePar: par, lignesVerifiees: lignesVerifiees, validationsDepliees: validationsDepliees);

  EtatInstallation verifierLigne(String ecran) =>
      EtatInstallation(creeLe: creeLe, creePar: creePar, etapes: etapes, clotureLe: clotureLe, cloturePar: cloturePar, lignesVerifiees: {...lignesVerifiees, ecran}, validationsDepliees: validationsDepliees);

  /// Mémorise le choix replié / déplié du bloc « Validations ».
  EtatInstallation avecValidationsDepliees(bool depliees) =>
      EtatInstallation(creeLe: creeLe, creePar: creePar, etapes: etapes, clotureLe: clotureLe, cloturePar: cloturePar, lignesVerifiees: lignesVerifiees, validationsDepliees: depliees);

  Map<String, Object?> toJson() => {
        'lignes_verifiees': lignesVerifiees.toList(),
        'cree_le': creeLe?.toIso8601String(),
        'cree_par': creePar,
        'etapes': etapes,
        'cloture_le': clotureLe?.toIso8601String(),
        'cloture_par': cloturePar,
        if (validationsDepliees != null) 'validations_depliees': validationsDepliees,
      };

  /// Relit l'état ; une clé absente (poste d'avant l'assistant) donne l'état VIDE, jamais une erreur.
  factory EtatInstallation.depuisJson(Object? j) {
    if (j is! Map) return vide;
    final e = j['etapes'];
    return EtatInstallation(
      creeLe: DateTime.tryParse('${j['cree_le'] ?? ''}'),
      creePar: j['cree_par'] as String?,
      etapes: e is Map ? {for (final k in e.keys) if (etapesInstallation.contains('$k')) '$k': '${e[k]}'} : const {},
      clotureLe: DateTime.tryParse('${j['cloture_le'] ?? ''}'),
      cloturePar: j['cloture_par'] as String?,
      lignesVerifiees: j['lignes_verifiees'] is List ? {for (final x in j['lignes_verifiees'] as List) '$x'} : const {},
      validationsDepliees: j['validations_depliees'] is bool ? j['validations_depliees'] as bool : null,
    );
  }
}

/// Faut-il proposer l'assistant au démarrage ? Oui seulement si le poste n'a JAMAIS été installé ET n'a aucun compte. Un poste qui porte déjà des comptes
/// (jeu de démonstration, tests, poste d'avant l'assistant) garde son chemin : l'assistant ne le détourne jamais.
bool posteVide(EtatInstallation etat, {required int nombreComptes}) => etat.phase == PhaseInstallation.nonInstalle && nombreComptes == 0;
