/// LE PLANNING PERSONNALISÉ (AW, Direction, 23/11/2026, reprise du projet d'origine) : le MODÈLE d'un agent (une semaine ou un mois type), ses versions DATÉES et son
/// APPLICATION à une période du planning.
///
/// Fonctions PURES (aucune écriture) : elles reçoivent les fiches lues au magasin, la date du jour, le rôle (ses gestes réservés) et la portée de la session, et rendent un
/// résultat ou un refus nommé (code, motif, geste). Règles de la Direction :
///
///  * une version de modèle est IMMUABLE et DATÉE : jamais rétroactive (`DATE_PASSEE`), jamais avant la dernière version (`VERSION_ANTERIEURE`), jamais deux le même jour ;
///  * la SEMAINE se lit en BOUCLE (le repos qui suit une garde du dimanche porte sur le lundi), le MOIS non (le 31 ne reboucle pas sur le 1er) ;
///  * l'APPLICATION écrit des vacations VALIDÉES par celui qui applique ; un jour DÉJÀ OCCUPÉ ou REFUSÉ par la grille (repos, jours du régime, double affectation) n'est JAMAIS
///    écrasé : il est dit et nommé dans le bilan, sans bloquer les autres jours ;
///  * une période d'application dure au plus [periodeMaxJoursRh] jours (366, un an : `PERIODE_TROP_LONGUE`) ;
///  * définir le modèle est le geste [gesteRhPlanningPersonnalise], l'appliquer (poser des vacations) est le geste [gesteRhEncadrer] : le Surveillant les exerce pour SON
///    équipe seulement (`FICHE_EQUIPE_RESERVEE`, `AGENT_HORS_EQUIPE`, voir `fiche_equipe.dart`).
library;

import '../droits/gestes_reserves.dart';
import 'fiche_equipe.dart';
import 'planning_rh.dart';
import 'rhb_regles.dart';

bool _peut(DroitsGestes? g, String role, String geste) => (g ?? gestesOrigine()).peut(role, geste);

String _dateFr(String iso) => '${iso.substring(8, 10)}/${iso.substring(5, 7)}/${iso.substring(0, 4)}';

String _ajoute(String iso, int n) {
  final p = iso.split('-').map(int.parse).toList();
  final d = DateTime.utc(p[0], p[1], p[2] + n);
  return '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}

/// Les périodicités d'un modèle : la SEMAINE (7 jours, 1 = lundi) et le MOIS (31 jours, le jour du mois).
const List<({String id, String libelle, int jours})> periodicitesPersoRh = [
  (id: 'hebdomadaire', libelle: 'Hebdomadaire', jours: 7),
  (id: 'mensuel', libelle: 'Mensuel', jours: 31),
];

/// La durée maximale d'une application (AW, Direction, 23/11/2026) : 366 jours, un an.
const int periodeMaxJoursRh = 366;

({String id, String libelle, int jours})? periodicitePersoRh(Object? id) {
  for (final p in periodicitesPersoRh) {
    if (p.id == id) return p;
  }
  return null;
}

String _libelleJourPerso(String periodicite, int n) => periodicite == 'hebdomadaire' ? joursSemaineRh[n - 1].libelle.toLowerCase() : 'le $n';

/// La version du modèle en vigueur pour un agent à une date : la dernière dont la date d'effet est atteinte (collection `planningsPersonnalises`, versions ACTIVES de l'agent).
FichePlanning? planningPersoRhALaDate(List<FichePlanning> versions, String date) {
  final triees = [...versions]..sort((a, b) => '${a['dateEffet']}'.compareTo('${b['dateEffet']}'));
  FichePlanning? v;
  for (final x in triees) {
    if ('${x['dateEffet']}'.compareTo(date) <= 0) v = x;
  }
  return v;
}

/// Le numéro d'un jour dans le modèle : jour du mois (mensuel), 1 (lundi) à 7 (dimanche) (hebdomadaire).
int numeroDuJourPersoRh(String periodicite, String jourIso) {
  final p = jourIso.split('-').map(int.parse).toList();
  if (periodicite == 'mensuel') return p[2];
  return DateTime.utc(p[0], p[1], p[2]).weekday;
}

/// Le type que le modèle prévoit pour un jour (`null` : jour libre).
String? typeDuModelePersoRh(FichePlanning version, String jourIso) {
  final n = numeroDuJourPersoRh('${version['periodicite']}', jourIso);
  for (final j in (version['jours'] as List? ?? const [])) {
    final m = (j as Map).cast<String, Object?>();
    if ((m['jour'] as num).toInt() == n) return '${m['type']}';
  }
  return null;
}

/// DÉFINIR une version de planning personnalisé : le refus nommé, ou les jours normalisés (triés). [regime] : celui de l'agent À LA DATE D'EFFET. [portee] et [moi] : la portée
/// de la session (le Surveillant ne règle que son équipe).
({RefusRh? refus, List<Map<String, Object?>>? jours}) validerPlanningPersoRh({
  required String role,
  required Map<String, Object?>? agent,
  required PorteePersonnel portee,
  required Map<String, Object?>? moi,
  required String? periodicite,
  required String? dateEffet,
  required String? motif,
  required Object? jours,
  required RegimeRhResolu regime,
  required List<FichePlanning> versions,
  required String aujourdhui,
  DroitsGestes? gestes,
}) {
  ({RefusRh? refus, List<Map<String, Object?>>? jours}) non(RefusRh r) => (refus: r, jours: null);
  if (!_peut(gestes, role, gesteRhPlanningPersonnalise)) {
    return non(const RefusRh('PLANNING_PERSO_RESERVE',
        'Le planning personnalisé se règle par un rôle qui détient le droit « Régler le planning personnalisé d’un agent » (fiche de droits du rôle).',
        'Demander à l’administrateur d’attribuer ce droit au rôle (fiche de droits du rôle).'));
  }
  if (agent == null) return non(const RefusRh('AGENT_INTROUVABLE', 'L’agent désigné n’existe pas au personnel.', 'Choisir un agent du personnel.'));
  final hors = controlerPerimetreEquipeRh(portee: portee, agent: agent, moi: moi);
  if (hors != null) return non(hors);
  final nomAgent = '${agent['nomComplet']}';
  final per = periodicitePersoRh(periodicite);
  if (per == null) {
    return non(RefusRh('PERIODICITE_INCONNUE', 'La périodicité « ${periodicite ?? ''} » n’existe pas : un planning personnalisé est hebdomadaire ou mensuel.', 'Choisir hebdomadaire ou mensuel.'));
  }
  final d = dateEffet ?? '';
  if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(d)) {
    return non(const RefusRh('DATE_INVALIDE', 'La date d’effet est absente ou illisible.', 'Choisir la date à partir de laquelle le modèle s’applique.'));
  }
  if ((motif ?? '').trim().isEmpty) return non(const RefusRh('MOTIF_OBLIGATOIRE', 'Le motif est obligatoire.', 'Dire pourquoi cet agent a un planning propre.'));
  if (d.compareTo(aujourdhui) < 0) {
    return non(RefusRh('DATE_PASSEE', 'La date d’effet (${_dateFr(d)}) est antérieure à aujourd’hui : un modèle ne s’applique jamais rétroactivement.', 'Choisir aujourd’hui ou une date à venir.'));
  }
  if (jours is! List || jours.isEmpty) return non(const RefusRh('MODELE_VIDE', 'Le modèle ne contient aucun jour.', 'Renseigner au moins un jour du modèle.'));
  final vus = <int>{};
  final propre = <Map<String, Object?>>[];
  for (final x in jours) {
    final m = x is Map ? x.cast<String, Object?>() : const <String, Object?>{};
    final brut = m['jour'];
    final n = brut is num ? brut : num.tryParse('$brut');
    if (n == null || !(n >= 1 && n <= per.jours) || n.floor() != n) {
      return non(RefusRh('JOUR_INVALIDE', 'Le jour « ${brut ?? ''} » n’existe pas dans un modèle ${per.libelle.toLowerCase()} (1 à ${per.jours}).', 'Corriger le numéro du jour.', {'jour': brut}));
    }
    final ni = n.toInt();
    if (!vus.add(ni)) return non(RefusRh('JOUR_EN_DOUBLE', 'Le jour $ni est donné deux fois dans le modèle.', 'Une seule vacation par jour.', {'jour': ni}));
    final t = m['type'];
    if (rhbTypePlanning(t as String?) == null) return non(RefusRh('TYPE_INCONNU', 'Le type de vacation « $t » n’existe pas.', 'Choisir un type du référentiel.', {'jour': ni}));
    propre.add({'jour': ni, 'type': t});
  }
  propre.sort((a, b) => (a['jour'] as int).compareTo(b['jour'] as int));
  final permis = typesAutorisesRh(regime);
  for (final j in propre) {
    if (!permis.contains(j['type'])) {
      return non(RefusRh('TYPE_NON_PERMIS', 'Le type « ${rhbTypePlanningLabel(j['type'])} » n’est pas permis par le régime de $nomAgent à la date d’effet (${_dateFr(d)}).',
          'Choisir un type de son régime (vacations, repos, congé, absence, remplacement), ou régler d’abord son régime individuel.', {'jour': j['jour'], 'type': j['type']}));
    }
  }
  final reposJours = regime.repos == 'repos48' ? 2 : 1;
  final gardes = [for (final j in propre) if (vacationsGardeRh.contains(j['type'])) j['jour'] as int];
  for (final g in gardes) {
    for (var r = 1; r <= reposJours; r++) {
      var suivant = g + r;
      // LA SEMAINE SE LIT EN BOUCLE (le dimanche précède le lundi) ; le MOIS NON (le 31 ne reboucle pas sur le 1er).
      if (per.id == 'hebdomadaire') suivant = ((suivant - 1) % 7) + 1;
      if (suivant != g && gardes.contains(suivant)) {
        return non(RefusRh('INCOMPATIBILITE_REPOS',
            'Incompatibilité : le repos de ${reposJours * 24} h qui suit une garde n’est pas respecté (garde ${_libelleJourPerso(per.id, g)} puis garde ${_libelleJourPerso(per.id, suivant)}${per.id == 'hebdomadaire' ? ', la semaine étant lue en boucle' : ''}).',
            'Espacer les gardes d’au moins ${reposJours * 24} h, ou régler d’abord le repos du régime de cet agent.', {'jour': g, 'autre': suivant, 'reposHeures': reposJours * 24}));
      }
    }
  }
  final triees = [...versions]..sort((a, b) => '${a['dateEffet']}'.compareTo('${b['dateEffet']}'));
  if (triees.any((v) => '${v['dateEffet']}' == d)) {
    return non(RefusRh('DATE_EXISTANTE', 'Une version commence déjà le ${_dateFr(d)} pour cet agent : une version ne se réécrit pas.', 'Choisir une date d’effet postérieure.'));
  }
  if (triees.isNotEmpty && '${triees.last['dateEffet']}'.compareTo(d) > 0) {
    return non(RefusRh('VERSION_ANTERIEURE',
        'La version la plus récente de cet agent commence le ${_dateFr('${triees.last['dateEffet']}')} : une version insérée avant elle masquerait l’historique.', 'Choisir une date d’effet postérieure à la dernière version.'));
  }
  return (refus: null, jours: propre);
}

/// Une ligne de l'aperçu (ou du bilan) d'une application de modèle : `a_poser`, `occupe` (`JOUR_OCCUPE`), `refuse` (code de la grille), `libre`, `sans_modele`.
class LigneApplicationRh {
  LigneApplicationRh(this.date, this.etat, this.type, {this.code, this.versionId, this.regime, this.motif});
  final String date, etat;
  final String? type, code, versionId, motif;
  final RegimeRhResolu? regime;
  Map<String, Object?> toJson() => {'date': date, 'etat': etat, 'type': type, 'code': code};
}

/// Le nombre de jours d'une période [du] → [au] (inclus), ou `null` si une borne est illisible.
int? joursDePeriodeRh(String du, String au) {
  final iso = RegExp(r'^\d{4}-\d{2}-\d{2}$');
  if (!iso.hasMatch(du) || !iso.hasMatch(au)) return null;
  final a = du.split('-').map(int.parse).toList(), b = au.split('-').map(int.parse).toList();
  return DateTime.utc(b[0], b[1], b[2]).difference(DateTime.utc(a[0], a[1], a[2])).inDays + 1;
}

/// APPLIQUER le modèle d'un agent à une période : l'APERÇU (aucune écriture) ; le poste écrit ensuite les lignes `a_poser`, VALIDÉES par celui qui applique. Un jour occupé
/// n'est JAMAIS écrasé ; chaque jour passe par le contrôle unique (`controlerVacationRh`), les gardes déjà retenues de la période comptant dans le repos.
({RefusRh? refus, List<LigneApplicationRh> lignes}) apercuApplicationPersoRh({
  required String role,
  required Map<String, Object?>? agent,
  required PorteePersonnel portee,
  required Map<String, Object?>? moi,
  required String? du,
  required String? au,
  required List<FichePlanning> versions,
  required List<FichePlanning> planningActif,
  required RegimeRhResolu Function(String date) regimeALaDate,
  DroitsGestes? gestes,
  List<FichePlanning> conges = const [],
}) {
  ({RefusRh? refus, List<LigneApplicationRh> lignes}) non(RefusRh r) => (refus: r, lignes: const <LigneApplicationRh>[]);
  final r0 = peutPoserPlanningRh(role, gestes: gestes);
  if (r0 != null) return non(r0);
  if (agent == null) return non(const RefusRh('AGENT_INTROUVABLE', 'L’agent désigné n’existe pas au personnel.', 'Choisir un agent du personnel.'));
  final hors = controlerPerimetreEquipeRh(portee: portee, agent: agent, moi: moi);
  if (hors != null) return non(hors);
  final d1 = du ?? '', d2 = au ?? '';
  final nb = joursDePeriodeRh(d1, d2);
  if (nb == null) return non(const RefusRh('DATE_INVALIDE', 'La période est absente ou illisible.', 'Choisir un premier et un dernier jour.'));
  if (d2.compareTo(d1) < 0) return non(RefusRh('PERIODE_INVERSEE', 'Le dernier jour (${_dateFr(d2)}) précède le premier (${_dateFr(d1)}).', 'Corriger la période.'));
  if (nb > periodeMaxJoursRh) {
    return non(RefusRh('PERIODE_TROP_LONGUE', 'La période couvre $nb jours : au plus $periodeMaxJoursRh jours (un an) d’un coup.', 'Appliquer le modèle par périodes plus courtes.', {'jours': nb}));
  }
  if (versions.isEmpty) return non(RefusRh('AUCUN_MODELE', '${agent['nomComplet']} n’a pas de planning personnalisé.', 'Définir son planning personnalisé sur sa fiche.'));
  final occupes = [for (final p in planningActif) if (p['employeId'] == agent['id']) p];
  final simules = <FichePlanning>[];
  final lignes = <LigneApplicationRh>[];
  for (var i = 0; i < nb; i++) {
    final jour = _ajoute(d1, i);
    final v = planningPersoRhALaDate(versions, jour);
    if (v == null) {
      lignes.add(LigneApplicationRh(jour, 'sans_modele', null));
      continue;
    }
    final type = typeDuModelePersoRh(v, jour);
    if (type == null) {
      lignes.add(LigneApplicationRh(jour, 'libre', null, versionId: v['id'] as String?));
      continue;
    }
    if (occupes.any((p) => '${p['date']}'.startsWith(jour))) {
      lignes.add(LigneApplicationRh(jour, 'occupe', type, code: 'JOUR_OCCUPE', versionId: v['id'] as String?,
          motif: '${agent['nomComplet']} a déjà une vacation le ${_dateFr(jour)} : elle n’est pas écrasée.'));
      continue;
    }
    final regime = regimeALaDate(jour);
    final refus = controlerVacationRh(agent: agent, planningActif: [...occupes, ...simules], regime: regime, date: jour, type: type, conges: conges);
    if (refus != null) {
      lignes.add(LigneApplicationRh(jour, 'refuse', type, code: refus.code, versionId: v['id'] as String?, motif: refus.motif));
      continue;
    }
    simules.add({'id': 'SIM$i', 'employeId': agent['id'], 'date': jour, 'type': type});
    lignes.add(LigneApplicationRh(jour, 'a_poser', type, versionId: v['id'] as String?, regime: regime));
  }
  return (refus: null, lignes: lignes);
}

/// Une version de planning personnalisé ne se réécrit ni ne s'archive : les vacations qu'elle a produites se lisent sous elle. `null` : l'opération passe (l'insertion seule).
String? gardePlanningPersonnaliseRh(String operation) => operation == 'modifier' || operation == 'archiver'
    ? 'PLANNING_PERSO_FIGE : une version de planning personnalisé ne se réécrit ni ne s’archive. Ajouter une nouvelle version à une date d’effet postérieure.'
    : null;
