/// LES DÉCLENCHEURS DE RAPPEL (Configuration v2, 07/12/2026, écran « Rappels & messages ») : QUAND un rappel se prépare, et PAR QUEL CANAL.
///
/// Trois déclencheurs, chacun réglé par des paramètres DATÉS (registre `parametres`, jamais une valeur lue dans le code) :
///  * « Rendez-vous J-n » : n jours avant le rendez-vous (n = 1 par défaut, spécification du module Configuration) ;
///  * « Patiente perdue de vue en CPN » : le délai est celui de la maternité (`maternite.delaiPerdueDeVueJours`, une seule source), à valider par la sage-femme ;
///  * « Relance assurance, niveaux 1 à 3 » : trois délais (jours après l'émission de la créance), VIDES par défaut : un niveau sans délai ne se déclenche pas (à valider par le
///    comptable et la Direction).
/// Le CANAL se choisit parmi l'interne (rappel préparé à l'écran, toujours disponible), le SMS (passerelle de la mère vers le relais) et le courriel. Ce qui n'est pas encore
/// branché pour l'envoi réel est DIT par [CanalRappel.brancheFor] : le modèle et le déclencheur suffisent, le logiciel ne prétend jamais avoir envoyé. Fonctions PURES.
library;

import '../maternite/mat_passerelles.dart' show cleMatDelaiPerdueDeVue;
import '../parametres/parametres.dart';
import '../parametres/parametres_clinique.dart' show seuilEntierDe;

/// Les canaux d'un rappel.
const String canalInterne = 'interne';
const String canalSms = 'sms';
const String canalCourriel = 'email';
const Map<String, String> libellesCanauxRappel = {canalInterne: 'Interne (rappel préparé à l’écran)', canalSms: 'SMS', canalCourriel: 'Courriel'};

/// Les clés des réglages.
const String cleRappelRdvJoursAvant = 'rappels.rdv.joursAvant';
const String cleRappelRdvCanal = 'rappels.rdv.canal';
const String cleRappelCpnCanal = 'rappels.cpn.canal';
const String cleRelanceAssuranceNiveau1 = 'rappels.relanceAssurance.niveau1Jours';
const String cleRelanceAssuranceNiveau2 = 'rappels.relanceAssurance.niveau2Jours';
const String cleRelanceAssuranceNiveau3 = 'rappels.relanceAssurance.niveau3Jours';
const String cleRelanceAssuranceCanal = 'rappels.relanceAssurance.canal';
const List<String> clesRelanceAssuranceNiveaux = [cleRelanceAssuranceNiveau1, cleRelanceAssuranceNiveau2, cleRelanceAssuranceNiveau3];

/// Un déclencheur : ses réglages, qui doit valider la valeur, et ce qui est branché.
class DeclencheurRappel {
  const DeclencheurRappel({required this.code, required this.libelle, required this.clesDelai, required this.cleCanal, required this.quiValide, required this.description});
  final String code;
  final String libelle;
  final List<String> clesDelai;
  final String cleCanal;

  /// Qui tranche la valeur (« à valider par … »).
  final String quiValide;
  final String description;
}

const List<DeclencheurRappel> declencheursRappel = [
  DeclencheurRappel(
      code: 'rdv',
      libelle: 'Rendez-vous J-n',
      clesDelai: [cleRappelRdvJoursAvant],
      cleCanal: cleRappelRdvCanal,
      quiValide: 'la Direction',
      description: 'Prépare le rappel des rendez-vous qui tombent n jours après aujourd’hui (n = 1 : la veille).'),
  DeclencheurRappel(
      code: 'cpn',
      libelle: 'Patiente perdue de vue en CPN',
      clesDelai: [cleMatDelaiPerdueDeVue],
      cleCanal: cleRappelCpnCanal,
      quiValide: 'la sage-femme',
      description: 'Prépare la relance d’une grossesse suivie dont la dernière visite remonte au délai de la maternité, sans relance depuis.'),
  DeclencheurRappel(
      code: 'relance-assurance',
      libelle: 'Relance assurance (niveaux 1 à 3)',
      clesDelai: clesRelanceAssuranceNiveaux,
      cleCanal: cleRelanceAssuranceCanal,
      quiValide: 'le comptable et la Direction',
      description: 'Prépare la relance d’une créance d’assurance non soldée au niveau dont le délai (jours depuis l’émission) est atteint.'),
];

/// L'état de branchement d'un canal pour l'ENVOI RÉEL : `null` = branché ; sinon le motif à afficher.
class CanalRappel {
  const CanalRappel._();

  /// Interne : toujours (le rappel est préparé et listé à l'écran). SMS : seulement le rappel de rendez-vous (passerelle de la mère, envois automatiques). Courriel : aucun
  /// envoi automatique de rappel n'est construit (le réglage SMTP sert aux envois manuels).
  static String? brancheFor(String declencheur, String canal) {
    if (canal == canalInterne) return null;
    if (canal == canalSms && declencheur == 'rdv') return null;
    if (canal == canalSms) return 'Envoi SMS non branché pour ce déclencheur : le rappel est préparé, à envoyer depuis « Passerelle SMS ».';
    return 'Envoi par courriel non branché : le rappel est préparé à l’écran, aucun courriel n’est envoyé.';
  }
}

int? _entier(Object? v) {
  if (v is int) return v;
  if (v is num && v == v.truncate()) return v.toInt();
  return int.tryParse('${v ?? ''}'.trim());
}

/// Le nombre de jours avant le rendez-vous (réglage) ; illisible ou hors des bornes de la définition : son défaut semé.
int rappelJoursAvantRdv(Object? reglage) => seuilEntierDe(cleRappelRdvJoursAvant, reglage);

/// Les délais des trois niveaux de relance (jours) ; un niveau vide ou illisible vaut `null` (il ne se déclenche pas).
List<int?> relanceDelaisNiveaux(List<Object?> reglages) => [
      for (final r in reglages)
        () {
          final n = _entier(r);
          return n == null || n < 1 ? null : n;
        }()
    ];

/// Le jour `AAAA-MM-JJ` décalé de [jours].
String _decaler(String jour, int jours) {
  final d = DateTime.parse('${jour}T00:00:00Z').add(Duration(days: jours));
  return '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}

/// LES RENDEZ-VOUS À RAPPELER le [jour] : ceux dont la date (`date`, `AAAA-MM-JJ…`) tombe [joursAvant] jours plus tard, non annulés ni archivés.
List<Map<String, Object?>> rappelsRdvADeclencher(Iterable<Map<String, Object?>> rendezVous, String jour, int joursAvant) {
  final cible = _decaler(jour, joursAvant);
  return [
    for (final r in rendezVous)
      if (r['statut'] != 'archive' && !'${r['statut'] ?? ''}'.toLowerCase().contains('annul') && r['etat'] != 'annule' && '${r['date'] ?? ''}'.startsWith(cible)) r
  ];
}

/// LE NIVEAU DE RELANCE dû pour une créance émise depuis [joursEcoules] jours : le plus haut niveau dont le délai est atteint (1 à 3) ; 0 si aucun (ou aucun délai réglé).
/// Les niveaux se lisent dans l'ordre : un niveau sans délai interrompt la progression (on ne saute pas un niveau non réglé).
int relanceNiveauDu(int joursEcoules, List<int?> delais) {
  var niveau = 0;
  for (var i = 0; i < delais.length; i++) {
    final d = delais[i];
    if (d == null) break;
    if (joursEcoules >= d) niveau = i + 1;
  }
  return niveau;
}

/// Les définitions de ces réglages, versées au registre (`definitions.dart`). Aucune valeur inventée : le J-1 vient de la spécification, les délais de relance sont vides.
List<DefinitionParametre> rappelsDefinitionsParametres() => rappelsGraineParametres();

/// LA GRAINE des réglages de rappel : défauts et bornes de plausibilité de saisie, lus par les règles dans CETTE définition, jamais recopiés.
List<DefinitionParametre> rappelsGraineParametres() {
  const choix = [canalInterne, canalSms, canalCourriel];
  DefinitionParametre canal(String cle, String famille, String libelle) => DefinitionParametre(
      cle: cle,
      famille: famille,
      type: TypeParametre.choix,
      choix: choix,
      libellesChoix: libellesCanauxRappel,
      defaut: canalInterne,
      libelle: libelle,
      aide: 'Interne : le rappel est préparé à l’écran « Rappels & messages ». SMS et courriel : l’écran dit ce qui n’est pas encore branché pour l’envoi réel.',
      source: 'Proposition à valider : l’interne par défaut (aucun message ne sort sans décision)',
      branche: true,
      appliquePar: 'Rappels & messages (Configuration) : déclencheurs');
  DefinitionParametre niveau(String cle, int n) => DefinitionParametre(
      cle: cle,
      famille: 'assurances',
      type: TypeParametre.texte,
      defaut: '',
      libelle: 'Relance assurance : niveau $n après (jours depuis l’émission de la créance)',
      aide: 'Entier en jours. VIDE : ce niveau ne se déclenche pas (aucun délai n’est supposé). Les niveaux se suivent : un niveau vide arrête la progression. À valider par le comptable et la Direction.',
      source: 'À valider par le comptable et la Direction : aucun délai supposé',
      branche: true,
      appliquePar: 'Rappels & messages (Configuration) : relance des assureurs');
  return [
    const DefinitionParametre(
        cle: cleRappelRdvJoursAvant,
        famille: 'consultation',
        type: TypeParametre.entier,
        defaut: 1,
        min: 1,
        max: 60,
        libelle: 'Rappel de rendez-vous : jours avant le rendez-vous (J-n)',
        aide: 'Le rappel se prépare n jours avant le rendez-vous ; 1 = la veille. Entier de 1 à 60. Se règle par une nouvelle version datée.',
        source: 'Spécification du module Configuration (07/12/2026) : J-1 par défaut, réglable',
        branche: true,
        appliquePar: 'Rappels & messages (Configuration) : déclencheurs'),
    canal(cleRappelRdvCanal, 'consultation', 'Rappel de rendez-vous : canal'),
    canal(cleRappelCpnCanal, 'hospitalisation', 'Patiente perdue de vue en CPN : canal de la relance'),
    niveau(cleRelanceAssuranceNiveau1, 1),
    niveau(cleRelanceAssuranceNiveau2, 2),
    niveau(cleRelanceAssuranceNiveau3, 3),
    canal(cleRelanceAssuranceCanal, 'assurances', 'Relance assurance : canal'),
  ];
}
