/// M10 : POINTAGE RAPPROCHÉ DES VACATIONS (Direction, 23/11/2026, analyse des modules hospitaliers : « présences »).
///
/// Pour chaque agent et chaque jour, la PRÉSENCE RÉELLE (arrivée et départ pointés : badge, saisie du surveillant, ou un jour un lecteur biométrique) est comparée à la
/// VACATION PRÉVUE du planning, telle que la rend le calendrier de l'agent (`calendrierAgentRh` : régime de la catégorie, dérogation individuelle, remplacement, planning
/// personnalisé appliqué, une seule résolution). Rien n'est recopié : les horaires et la durée prévus sont ceux de [JourPlanningRh.horaires].
///
/// Fonctions PURES : elles reçoivent les fiches lues au magasin et rendent une lecture ou un refus nommé (code, motif, geste) ; elles n'écrivent rien et ne lisent jamais
/// l'horloge. Les règles chiffrées (tolérances, seuil des heures supplémentaires, majoration) sont des PARAMÈTRES EN BASE (`planning.*`, versionnés par date) : les valeurs
/// par défaut sont des propositions marquées « à valider », aucun document de la clinique ne les fixe.
///
/// Règles :
///  - une présence NON VALIDÉE (circuit du surveillant, RG-11) est visible mais ne compte pas : ni heures, ni heures supplémentaires ;
///  - RETARD : arrivée après le début de la vacation de plus de la tolérance ; DÉPART ANTICIPÉ : départ avant la fin prévue de plus de la tolérance ; la fin prévue est le
///    début plus la durée (une garde de 24 h finit le lendemain) ;
///  - HEURES EFFECTUÉES : du pointage d'arrivée au pointage de départ (départ avant l'arrivée : le lendemain) ;
///  - HEURES SUPPLÉMENTAIRES : le temps travaillé APRÈS la fin prévue, quand il atteint le seuil réglé ; l'arrivée en avance n'en crée pas ;
///  - ABSENCE NON JUSTIFIÉE : jour de vacation écoulé, aucune présence, aucun congé validé, aucun motif codé ; un jour qui n'est pas écoulé n'est jamais une absence ;
///  - une arrivée sans départ est « incomplète » : jamais d'heures inventées ;
///  - la SOURCE du pointage est `manuel`, `badge` ou `biometrie`. La lecture biométrique est HORS CODE tant que le matériel n'est pas connu : le point d'entrée est
///    [lignePointageDeLecteur], qui valide la ligne qu'un lecteur déposerait et la rend sous la forme d'une présence « à valider » ; elle suit alors le circuit comme toute présence.
library;

import '../droits/gestes_reserves.dart';
import '../paie/pai_moteur.dart';
import 'planning_rh.dart';
import 'regime_individuel.dart';

/// Les sources de pointage admises. `biometrie` : point d'entrée documenté, aucun lecteur n'est lu par le logiciel.
const String sourcePointageManuel = 'manuel', sourcePointageBadge = 'badge', sourcePointageBiometrie = 'biometrie';
const List<String> sourcesPointage = [sourcePointageManuel, sourcePointageBadge, sourcePointageBiometrie];

const String clePointageToleranceRetard = 'planning.pointageToleranceRetardMinutes';
const String clePointageToleranceDepart = 'planning.pointageToleranceDepartMinutes';
const String clePointageSeuilHeuresSup = 'planning.pointageSeuilHeuresSupMinutes';
const String clePointageMajoration = 'planning.pointageMajorationHeuresSup';

/// Les règles en vigueur (lues en base à la date du jour par l'appelant : `seuilEntierA`).
class ReglesPointageVacation {
  const ReglesPointageVacation({required this.toleranceRetardMin, required this.toleranceDepartMin, required this.seuilHeuresSupMin, required this.majorationPct});
  final int toleranceRetardMin, toleranceDepartMin, seuilHeuresSupMin, majorationPct;
}

/// Les codes d'écart d'un agent un jour. Un seul par ligne ; le plus grave l'emporte (absence, puis incomplet, puis retard et départ anticipé).
const String ptEcartConforme = 'conforme',
    ptEcartRetard = 'retard',
    ptEcartDepartAnticipe = 'depart_anticipe',
    ptEcartRetardEtDepart = 'retard_et_depart_anticipe',
    ptEcartAbsenceNonJustifiee = 'absence_non_justifiee',
    ptEcartAbsenceJustifiee = 'absence_justifiee',
    ptEcartIncomplet = 'pointage_incomplet',
    ptEcartHorsVacation = 'presence_hors_vacation',
    ptEcartAValider = 'a_valider',
    ptEcartAVenir = 'a_venir';

const Map<String, String> libellesEcartPointage = {
  ptEcartConforme: 'Conforme',
  ptEcartRetard: 'Retard',
  ptEcartDepartAnticipe: 'Départ anticipé',
  ptEcartRetardEtDepart: 'Retard et départ anticipé',
  ptEcartAbsenceNonJustifiee: 'Absence non justifiée',
  ptEcartAbsenceJustifiee: 'Absence justifiée',
  ptEcartIncomplet: 'Pointage incomplet',
  ptEcartHorsVacation: 'Présence hors vacation',
  ptEcartAValider: 'Pointage à valider',
  ptEcartAVenir: 'À venir',
};

/// Les codes qui demandent un geste du surveillant ou de la RH (le reste est conforme, justifié ou sans objet).
const Set<String> ptEcartsASurveiller = {ptEcartRetard, ptEcartDepartAnticipe, ptEcartRetardEtDepart, ptEcartAbsenceNonJustifiee, ptEcartIncomplet, ptEcartHorsVacation, ptEcartAValider};

int? _min(Object? h) {
  final m = RegExp(r'^(\d{1,2}):(\d{2})').firstMatch('${h ?? ''}');
  return m == null ? null : int.parse(m.group(1)!) * 60 + int.parse(m.group(2)!);
}

/// Une ligne du rapprochement : l'agent, le jour, ce qui était prévu, ce qui a été pointé, l'écart.
class EcartPointage {
  const EcartPointage({
    required this.agentId,
    required this.date,
    required this.code,
    this.service,
    this.vacationType,
    this.prevuDebut,
    this.prevuFin,
    this.minutesPrevues = 0,
    this.arrivee,
    this.depart,
    this.minutesEffectuees = 0,
    this.minutesRetard = 0,
    this.minutesDepartAnticipe = 0,
    this.minutesSup = 0,
    this.compte = false,
    this.source = sourcePointageManuel,
    this.presenceId,
  });
  final String agentId, date, code;
  final String? service, vacationType, prevuDebut, prevuFin, arrivee, depart, presenceId;
  final int minutesPrevues, minutesEffectuees, minutesRetard, minutesDepartAnticipe, minutesSup;

  /// Les heures de cette ligne COMPTENT-elles (présence validée) ? Faux : visible, jamais additionnée.
  final bool compte;
  final String source;
  String get libelle => libellesEcartPointage[code] ?? code;
  bool get asurveiller => ptEcartsASurveiller.contains(code);
}

/// La source d'un pointage : le champ `source`, sinon l'`origine` (le badge l'écrit), sinon `manuel`. Une valeur inconnue se lit « manuel » : elle n'invente pas de lecteur.
String sourcePointageDe(Map<String, Object?> presence) {
  for (final k in ['source', 'origine']) {
    final v = '${presence[k] ?? ''}';
    if (sourcesPointage.contains(v)) return v;
  }
  return sourcePointageManuel;
}

/// Les règles lues d'après quatre entiers de base (déjà bornés par l'appelant, voir `seuilEntierA`).
ReglesPointageVacation reglesPointage({required int toleranceRetard, required int toleranceDepart, required int seuilHeuresSup, required int majoration}) =>
    ReglesPointageVacation(toleranceRetardMin: toleranceRetard, toleranceDepartMin: toleranceDepart, seuilHeuresSupMin: seuilHeuresSup, majorationPct: majoration);

/// Le rapprochement d'UN jour d'UN agent. [presences] : les présences ACTIVES de l'agent ce jour ; [aujourdhui] : AAAA-MM-JJ.
/// Sans vacation travaillée ni présence : `null` (rien à rapprocher).
EcartPointage? ecartPointageJour({
  required String agentId,
  String? service,
  required JourPlanningRh jour,
  required List<Map<String, Object?>> presences,
  required ReglesPointageVacation regles,
  required String aujourdhui,
}) {
  final h = jour.horaires;
  final prevue = jour.vacation != null && h != null && h.duree > 0 && _min(h.debut) != null;
  final debut = prevue ? _min(h.debut)! : null;
  final prevues = prevue ? (h.duree * 60).round() : 0;
  final fin = prevue ? debut! + prevues : null;
  String? hhmm(int? m) => m == null ? null : '${((m ~/ 60) % 24).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}';

  final actives = [for (final p in presences) if (p['statut'] != 'archive' && '${p['date']}'.startsWith(jour.date)) p];
  // L'état « absent » ou « congé » d'une présence n'est pas un pointage d'arrivée.
  final pointees = [for (final p in actives) if (p['etat'] != 'absent' && p['etat'] != 'conge' && _min(p['heureArrivee']) != null) p];
  final absences = [for (final p in actives) if (p['etat'] == 'absent' || p['etat'] == 'conge') p];

  if (pointees.isEmpty) {
    if (!prevue) return null;
    final justifiee = jour.conge != null || absences.any((p) => p['etat'] == 'conge' || '${p['motifCode'] ?? ''}'.isNotEmpty);
    final base = (agentId: agentId, service: service);
    EcartPointage ligne(String code, {bool compte = false}) => EcartPointage(
        agentId: base.agentId,
        date: jour.date,
        service: base.service,
        code: code,
        vacationType: '${jour.vacation!['type']}',
        prevuDebut: h.debut,
        prevuFin: hhmm(fin),
        minutesPrevues: prevues,
        compte: compte,
        presenceId: absences.isEmpty ? null : '${absences.first['id']}');
    if (justifiee) return ligne(ptEcartAbsenceJustifiee);
    if (jour.date.compareTo(aujourdhui) >= 0) return ligne(ptEcartAVenir);
    if (absences.any((p) => etatValidationRh('presences', p) != 'valide')) return ligne(ptEcartAValider);
    return ligne(ptEcartAbsenceNonJustifiee, compte: true);
  }

  // Première arrivée, dernier départ du jour.
  int? arrivee;
  int? depart;
  Map<String, Object?> ref = pointees.first;
  for (final p in pointees) {
    final a = _min(p['heureArrivee'])!;
    if (arrivee == null || a < arrivee) {
      arrivee = a;
      ref = p;
    }
  }
  var ouverte = false;
  for (final p in pointees) {
    final a = _min(p['heureArrivee'])!;
    final d = _min(p['heureDepart']);
    if (d == null) {
      ouverte = true;
      continue;
    }
    // Le départ est lu le jour même, ou le lendemain : avec une vacation prévue, l'occurrence la plus proche de la fin prévue (une garde de 24 h finit le lendemain).
    var dd = d <= a ? d + 1440 : d;
    if (fin != null && d + 1440 > a && (d + 1440 - fin).abs() < (dd - fin).abs()) dd = d + 1440;
    if (depart == null || dd > depart) depart = dd;
  }
  final valide = pointees.every((p) => etatValidationRh('presences', p) == 'valide');
  final source = sourcePointageDe(ref);
  EcartPointage ligne(String code, {int effectuees = 0, int retard = 0, int anticipe = 0, int sup = 0}) => EcartPointage(
      agentId: agentId,
      date: jour.date,
      service: service,
      code: code,
      vacationType: jour.vacation == null ? null : '${jour.vacation!['type']}',
      prevuDebut: prevue ? h.debut : null,
      prevuFin: hhmm(fin),
      minutesPrevues: prevues,
      arrivee: hhmm(arrivee),
      depart: depart == null ? null : hhmm(depart),
      minutesEffectuees: effectuees,
      minutesRetard: retard,
      minutesDepartAnticipe: anticipe,
      minutesSup: sup,
      compte: valide,
      source: source,
      presenceId: '${ref['id']}');

  if (!valide) return ligne(ptEcartAValider);
  if (ouverte || depart == null) return ligne(ptEcartIncomplet);
  final effectuees = depart - arrivee!;
  if (!prevue) return ligne(ptEcartHorsVacation, effectuees: effectuees);
  final retardBrut = arrivee - debut!;
  final retard = retardBrut > regles.toleranceRetardMin ? retardBrut : 0;
  final anticipeBrut = fin! - depart;
  final anticipe = anticipeBrut > regles.toleranceDepartMin ? anticipeBrut : 0;
  final apres = depart - fin;
  final sup = apres > 0 && apres >= regles.seuilHeuresSupMin ? apres : 0;
  final code = retard > 0 && anticipe > 0 ? ptEcartRetardEtDepart : (retard > 0 ? ptEcartRetard : (anticipe > 0 ? ptEcartDepartAnticipe : ptEcartConforme));
  return ligne(code, effectuees: effectuees, retard: retard, anticipe: anticipe, sup: sup);
}

/// Le calendrier d'un agent rapproché de ses présences, du premier au dernier jour de [jours] (les lignes sans objet sont omises).
List<EcartPointage> ecartsPointageAgent({
  required String agentId,
  String? service,
  required List<JourPlanningRh> jours,
  required List<Map<String, Object?>> presencesAgent,
  required ReglesPointageVacation regles,
  required String aujourdhui,
}) {
  final out = <EcartPointage>[];
  for (final j in jours) {
    final e = ecartPointageJour(agentId: agentId, service: service, jour: j, presences: presencesAgent, regles: regles, aujourdhui: aujourdhui);
    if (e != null) out.add(e);
  }
  return out;
}

/// Une présence pointée un jour qui n'est PAS dans [jours] (aucune vacation, calendrier non demandé) n'est pas perdue : l'appelant passe tous les jours de la période.
/// La synthèse d'un agent sur la période : seules les lignes qui COMPTENT s'additionnent.
class SynthesePointageAgent {
  const SynthesePointageAgent({
    required this.agentId,
    this.service,
    this.joursPrevus = 0,
    this.joursPointes = 0,
    this.retards = 0,
    this.departsAnticipes = 0,
    this.absencesNonJustifiees = 0,
    this.aValider = 0,
    this.incomplets = 0,
    this.minutesPrevues = 0,
    this.minutesEffectuees = 0,
    this.minutesSup = 0,
  });
  final String agentId;
  final String? service;
  final int joursPrevus, joursPointes, retards, departsAnticipes, absencesNonJustifiees, aValider, incomplets, minutesPrevues, minutesEffectuees, minutesSup;

  double get heuresEffectuees => minutesEffectuees / 60;
  double get heuresSup => minutesSup / 60;
}

SynthesePointageAgent synthesePointageAgent(String agentId, Iterable<EcartPointage> lignes) {
  var prevus = 0, pointes = 0, retards = 0, departs = 0, absences = 0, aValider = 0, incomplets = 0, mp = 0, me = 0, ms = 0;
  String? service;
  for (final e in lignes) {
    if (e.agentId != agentId) continue;
    service ??= e.service;
    if (e.code == ptEcartAVenir) continue;
    if (e.minutesPrevues > 0) prevus++;
    if (e.code == ptEcartAValider) aValider++;
    if (e.code == ptEcartIncomplet) incomplets++;
    if (e.code == ptEcartAbsenceNonJustifiee) absences++;
    if (!e.compte) continue;
    if (e.arrivee != null) pointes++;
    if (e.minutesRetard > 0) retards++;
    if (e.minutesDepartAnticipe > 0) departs++;
    mp += e.minutesPrevues;
    me += e.minutesEffectuees;
    ms += e.minutesSup;
  }
  return SynthesePointageAgent(
      agentId: agentId,
      service: service,
      joursPrevus: prevus,
      joursPointes: pointes,
      retards: retards,
      departsAnticipes: departs,
      absencesNonJustifiees: absences,
      aValider: aValider,
      incomplets: incomplets,
      minutesPrevues: mp,
      minutesEffectuees: me,
      minutesSup: ms);
}

/// La vue « écarts de pointage » d'un SERVICE : les lignes à surveiller, de la plus ancienne à la plus récente (l'agent puis le jour), et le décompte par code.
({List<EcartPointage> aSurveiller, Map<String, int> parCode}) vueEcartsService(Iterable<EcartPointage> lignes, {String? service}) {
  final choisies = [for (final e in lignes) if (service == null || service.isEmpty || e.service == service) e];
  final parCode = <String, int>{};
  for (final e in choisies) {
    parCode[e.code] = (parCode[e.code] ?? 0) + 1;
  }
  final liste = [for (final e in choisies) if (e.asurveiller) e]..sort((a, b) {
      final c = a.date.compareTo(b.date);
      return c != 0 ? c : a.agentId.compareTo(b.agentId);
    });
  return (aSurveiller: liste, parCode: parCode);
}

// --- le point d'entrée d'un lecteur biométrique (HORS CODE : aucun matériel connu) ------------------------------------------------------------

/// La ligne qu'un lecteur déposerait : refus nommé, ou la présence « à valider » à écrire. Le logiciel NE LIT AUCUN lecteur ; ce point d'entrée fixe seulement la forme
/// acceptée le jour où un lecteur déposera ses lignes : l'agent (identifiant), la date, l'heure d'arrivée (HH:MM), l'heure de départ éventuelle, la source `biometrie`.
/// Une ligne de lecteur ne contourne jamais le circuit : elle naît « à valider » (RG-11) et ne compte qu'une fois validée.
({RefusRh? refus, Map<String, Object?>? presence}) lignePointageDeLecteur({
  required Map<String, Object?> ligne,
  required Map<String, Object?>? agent,
  required String aujourdhui,
  required String acteur,
}) {
  ({RefusRh? refus, Map<String, Object?>? presence}) non(RefusRh r) => (refus: r, presence: null);
  final source = '${ligne['source'] ?? ''}';
  if (!sourcesPointage.contains(source)) {
    return non(RefusRh('SOURCE_POINTAGE_INCONNUE', 'La source de pointage « $source » n’existe pas.', 'Utiliser l’une des sources : ${sourcesPointage.join(', ')}.'));
  }
  if (source == sourcePointageManuel) {
    return non(const RefusRh('SOURCE_POINTAGE_MANUELLE', 'Un lecteur ne dépose pas de saisie manuelle : la saisie se fait au registre des présences.', 'Déposer une ligne de source « biometrie » ou « badge ».'));
  }
  if (agent == null || agent['statut'] == 'archive') {
    return non(const RefusRh('AGENT_INTROUVABLE', 'L’agent de cette ligne n’existe pas au personnel.', 'Faire corriger le jumelage du lecteur avec le personnel.'));
  }
  final date = '${ligne['date'] ?? ''}';
  if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(date) || DateTime.tryParse(date) == null) {
    return non(const RefusRh('DATE_POINTAGE_INVALIDE', 'La date du pointage n’est pas une date (AAAA-MM-JJ).', 'Corriger la ligne déposée.'));
  }
  if (date.compareTo(aujourdhui) > 0) {
    return non(const RefusRh('POINTAGE_FUTUR', 'Un pointage ne se dépose pas pour un jour à venir.', 'Corriger la date ou l’horloge du lecteur.'));
  }
  final arrivee = _min(ligne['heureArrivee']);
  final departTexte = '${ligne['heureDepart'] ?? ''}';
  final depart = _min(departTexte);
  if (arrivee == null || arrivee >= 1440) {
    return non(const RefusRh('HEURE_POINTAGE_INVALIDE', 'L’heure d’arrivée n’est pas une heure (HH:MM).', 'Corriger la ligne déposée.'));
  }
  if (departTexte.isNotEmpty && depart == null) {
    return non(const RefusRh('HEURE_POINTAGE_INVALIDE', 'L’heure de départ n’est pas une heure (HH:MM).', 'Corriger la ligne déposée.'));
  }
  return (
    refus: null,
    presence: {
      'date': date,
      'employeId': agent['id'],
      'employe': agent['nomComplet'],
      'matricule': agent['matricule'],
      'service': agent['service'],
      'etat': 'present',
      'heureArrivee': '${ligne['heureArrivee']}'.substring(0, 5),
      if (depart != null) 'heureDepart': departTexte.substring(0, 5),
      'origine': source,
      'source': source,
      'validationEtat': 'a_valider',
      'etapesFaites': <Object?>[],
      'saisiPar': acteur,
      'saisiLe': aujourdhui,
    }
  );
}

// --- l'export des heures vers la paie ---------------------------------------------------------------------------------------------------------

/// Le geste qui propose les heures du pointage à la paie : le surveillant, la RH, la DAF, l'administrateur (origine : référentiel des gestes réservés).
/// Les heures supplémentaires proposées naissent NON VALIDÉES : la validation reste celle de l'écran des heures supplémentaires de la paie (une seule source).
const String _clePointage = 'pointageCle';

/// La clé d'idempotence d'une proposition : un agent et un mois de paie portent AU PLUS UNE déclaration issue du pointage.
String clePointagePaie(String agentId, String periode) => '$agentId|$periode';

class ResultatExportPaie {
  const ResultatExportPaie({this.refus, this.creations = const [], this.mises = const [], this.ignores = const []});
  final RefusRh? refus;

  /// Les déclarations à insérer au registre des heures supplémentaires.
  final List<Map<String, Object?>> creations;

  /// Les déclarations non validées à mettre à jour : (id, champs).
  final List<({String id, Map<String, Object?> champs})> mises;

  /// Ce qui n'est pas exporté, avec le motif nommé (jamais en silence).
  final List<({String agentId, String code, String motif})> ignores;
}

/// L'EXPORT des heures supplémentaires d'un mois : réutilise la déclaration d'heures de la paie (`paiHeuresSupTransform` : taux horaire, montant, référence).
/// [syntheses] : les synthèses du mois par agent ; [periode] : le libellé du mois de paie (`paiPeriodeLibelle`) ; [existantes] : les déclarations ACTIVES (toutes).
/// Une déclaration issue du pointage déjà VALIDÉE n'est jamais modifiée (refus nommé dans [ignores]) ; non validée, elle est mise à jour (pas de doublon). Sans heure
/// supplémentaire, rien n'est proposé. Un agent sans salaire de base renseigné est ignoré avec son motif (le moteur de paie ne le calcule pas).
ResultatExportPaie exporterHeuresVersPaie({
  required String role,
  required Iterable<SynthesePointageAgent> syntheses,
  required String periode,
  required List<Map<String, Object?>> personnel,
  required List<Map<String, Object?>> existantes,
  required ReglesPointageVacation regles,
  required String Function() reference,
  DroitsGestes? gestes,
}) {
  if (!(gestes ?? gestesOrigine()).peut(role, gesteRhExporterPointagePaie)) {
    return const ResultatExportPaie(
        refus: RefusRh('EXPORT_PAIE_RESERVE', 'L’export des heures du pointage vers la paie se fait au poste d’un rôle qui détient le droit « Exporter le pointage vers la paie » (fiche de droits du rôle).',
            'Demander au surveillant, à la RH ou à la Directrice Administrative.'));
  }
  final creations = <Map<String, Object?>>[];
  final mises = <({String id, Map<String, Object?> champs})>[];
  final ignores = <({String agentId, String code, String motif})>[];
  for (final s in syntheses) {
    if (s.minutesSup <= 0) continue;
    final agent = personnel.where((p) => p['id'] == s.agentId && p['statut'] != 'archive').firstOrNull;
    if (agent == null) {
      ignores.add((agentId: s.agentId, code: 'AGENT_INTROUVABLE', motif: 'L’agent n’existe plus au personnel.'));
      continue;
    }
    if (!paiAgentPaye(agent)) {
      ignores.add((agentId: s.agentId, code: 'SALAIRE_NON_RENSEIGNE', motif: 'Le salaire de base de ${agent['nomComplet']} n’est pas renseigné : la paie ne peut pas valoriser ses heures.'));
      continue;
    }
    final cle = clePointagePaie(s.agentId, periode);
    final deja = existantes.where((x) => x['statut'] != 'archive' && x[_clePointage] == cle).firstOrNull;
    // Le quart d'heure inférieur : une heure supplémentaire n'est jamais arrondie en faveur du pointage.
    final heures = (s.minutesSup ~/ 15) * 15 / 60;
    if (heures <= 0) continue;
    final base = <String, Object?>{
      'employeId': s.agentId,
      'periode': periode,
      'heures': heures,
      'majoration': regles.majorationPct,
      'motif': 'Pointage rapproché des vacations',
      'valide': false,
      'origine': 'pointage',
      _clePointage: cle,
      'pointageMinutes': s.minutesSup,
    };
    if (deja != null) {
      if (deja['valide'] == true) {
        ignores.add((agentId: s.agentId, code: 'HEURES_DEJA_VALIDEES', motif: 'Les heures de ${agent['nomComplet']} pour $periode sont déjà validées à la paie : elles ne se modifient plus ici.'));
        continue;
      }
      if (deja['heures'] == heures && deja['majoration'] == regles.majorationPct) continue;
      final f = paiHeuresSupTransform({...deja, ...base}, agent, reference: () => '${deja['reference']}');
      mises.add((id: '${deja['id']}', champs: {'heures': f['heures'], 'majoration': f['majoration'], 'tauxHoraire': f['tauxHoraire'], 'montant': f['montant'], 'pointageMinutes': s.minutesSup}));
      continue;
    }
    creations.add(paiHeuresSupTransform(base, agent, reference: reference));
  }
  return ResultatExportPaie(creations: creations, mises: mises, ignores: ignores);
}
