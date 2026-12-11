/// ACCUEIL › « ACCUEIL DU JOUR » (Direction, 08/12/2026, nuit, réorganisation arbitrée des rubans) : « Venues du jour » et « Tri à l'arrivée ».
///
///  * Venues du jour : le tableau des patients ARRIVÉS AUJOURD'HUI (tickets de la file d'attente) et de leur étape — arrivé, en attente des constantes, en
///    consultation, en examen, à la caisse, sorti. Il ne fait que LIRE : l'étape du circuit (`agEtapeDe`), les tâches d'encaissement en attente, les demandes
///    d'examen du jour non terminées. Aucune donnée n'est recopiée.
///  * Tri à l'arrivée : la priorité d'une arrivée NON PROGRAMMÉE (urgence vitale, urgent, non urgent) se déduit des signes cochés selon la GRILLE DE TRI, liste de
///    référence datée « à valider par le médecin chef » ; l'orientation (urgences, Maternité, file d'attente) est proposée, jamais imposée. Abaisser la priorité
///    proposée exige une justification. Une réévaluation s'ajoute, rien ne s'efface (RG-14).
///
/// Un refus se nomme (code, motif, geste).
library;

import 'ag_circuit.dart' show RefusAg, agEtapeDe, agEtapeClos, agEtapeConsultation, agEtapeConstantes;
import 'ag_commun.dart' show AgFiche, agDate;

String _t(Object? v) => '${v ?? ''}'.trim();
bool _archive(AgFiche f) => f['statut'] == 'archive' || f['archive'] == true;
String _jour(Object? v) {
  final s = _t(v);
  return s.length >= 10 ? s.substring(0, 10) : s;
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// PARAMÈTRES : LA GRILLE DE TRI (à valider par le médecin chef)
// ---------------------------------------------------------------------------------------------------------------------------------------------

const String cleAccTriSignesVitaux = 'listes.m2.triSignesUrgenceVitale';
const String cleAccTriSignesUrgents = 'listes.m2.triSignesUrgent';
const String cleAccTriReevaluationMinutes = 'consultation.triReevaluationMinutes';

// Leurs définitions (graine, bornes, source « à valider par le médecin chef ») sont dans `parametres/definitions.dart`.

// ---------------------------------------------------------------------------------------------------------------------------------------------
// VENUES DU JOUR
// ---------------------------------------------------------------------------------------------------------------------------------------------

const String accEtapeArrive = 'arrive';
const String accEtapeConstantes = 'constantes';
const String accEtapeConsultation = 'consultation';
const String accEtapeExamen = 'examen';
const String accEtapeCaisse = 'caisse';
const String accEtapeSorti = 'sorti';

/// Les étapes d'une venue, dans l'ordre du parcours : (code, libellé, étape suivante lisible).
const List<({String code, String libelle, String suivante})> accEtapesVenue = [
  (code: accEtapeArrive, libelle: 'Arrivé', suivante: 'Consultation ou orientation'),
  (code: accEtapeConstantes, libelle: 'En attente des constantes', suivante: 'Constantes à l’accueil'),
  (code: accEtapeConsultation, libelle: 'En consultation', suivante: 'Clôture de la consultation'),
  (code: accEtapeExamen, libelle: 'En examen', suivante: 'Résultat de l’examen'),
  (code: accEtapeCaisse, libelle: 'À la caisse', suivante: 'Encaissement'),
  (code: accEtapeSorti, libelle: 'Sorti', suivante: '—'),
];

String accLibelleEtape(String code) => accEtapesVenue.where((e) => e.code == code).map((e) => e.libelle).firstOrNull ?? code;
String accEtapeSuivante(String code) => accEtapesVenue.where((e) => e.code == code).map((e) => e.suivante).firstOrNull ?? '—';

bool _memePatient(AgFiche a, AgFiche ticket) =>
    (_t(ticket['patientId']).isNotEmpty && _t(a['patientId']) == _t(ticket['patientId'])) ||
    (_t(ticket['patientCode']).isNotEmpty && _t(a['patientCode']) == _t(ticket['patientCode']));

/// Une tâche d'encaissement du patient EN ATTENTE (créée le jour, ni faite ni archivée).
bool accEnCaisse(AgFiche ticket, Iterable<AgFiche> taches, String jour) => taches.any((t) =>
    !_archive(t) && t['type'] == 'encaissement' && t['statut'] != 'fait' && _memePatient(t, ticket) && _jour(t['creeLe'] ?? t['date']) == jour);

/// Une demande d'examen est-elle TERMINÉE (analyse validée ou remise, imagerie validée ou remise, annulée, archivée) ? Lu de son état (`etatAnalyse`, sinon `statut`).
bool accExamenTermine(AgFiche d) {
  final etat = _t(d['etatAnalyse']).isNotEmpty ? _t(d['etatAnalyse']) : _t(d['statut']);
  return etat.startsWith('valid') || etat.startsWith('remis') || etat.startsWith('termin') || etat.startsWith('annul') || etat == 'archive';
}

/// Une demande d'examen du patient, du jour, non terminée.
bool accEnExamen(AgFiche ticket, Iterable<AgFiche> demandes, String jour) =>
    demandes.any((d) => _memePatient(d, ticket) && _jour(d['dateHeure'] ?? d['date']) == jour && !accExamenTermine(d));

/// Le patient a-t-il une couverture d'assurance en vigueur au [jour] (non archivée, non résiliée ni suspendue, dans ses dates) ?
bool accAssure(Object? patientId, Iterable<AgFiche> couvertures, String jour) => couvertures.any((c) {
      if (_archive(c) || _t(c['patientId']) != _t(patientId) || _t(patientId).isEmpty) return false;
      if (const {'resiliee', 'resilie', 'suspendue', 'suspendu', 'inactive'}.contains(_t(c['statut']))) return false;
      final debut = _jour(c['dateDebut']), fin = _jour(c['dateFin']);
      return (debut.isEmpty || debut.compareTo(jour) <= 0) && (fin.isEmpty || fin.compareTo(jour) >= 0);
    });

/// L'ÉTAPE d'une venue : sortie du circuit (ticket clos) → à la caisse si une tâche d'encaissement attend, en examen si une demande du jour n'est pas
/// terminée, sinon sorti ; dans le circuit → en consultation, en attente des constantes, sinon arrivé.
String accEtapeVenue(AgFiche ticket,
    {Iterable<AgFiche> constantes = const [],
    Iterable<AgFiche> consultations = const [],
    Iterable<AgFiche> taches = const [],
    Iterable<AgFiche> demandes = const [],
    required String jour}) {
  final circuit = agEtapeDe(ticket, constantes: constantes, consultations: consultations);
  // Hors circuit (ticket sans étape) : « servi » veut dire APPELÉ par le poste (pris en charge), « clos » terminé.
  final termine = circuit == agEtapeClos || ticket['etat'] == 'clos';
  if (termine) {
    if (accEnCaisse(ticket, taches, jour)) return accEtapeCaisse;
    if (accEnExamen(ticket, demandes, jour)) return accEtapeExamen;
    return accEtapeSorti;
  }
  if (circuit == agEtapeConsultation || (circuit == null && ticket['etat'] == 'servi')) return accEtapeConsultation;
  if (circuit == agEtapeConstantes) return accEtapeConstantes;
  return accEtapeArrive;
}

/// Une venue du jour (une ligne du tableau).
class AccVenue {
  const AccVenue({required this.ticket, required this.etape, required this.assure, required this.heure});
  final AgFiche ticket;
  final String etape;
  final bool assure;

  /// « HH:mm » de l'arrivée (heure locale du poste), vide si illisible.
  final String heure;

  Map<String, Object?> versJson() => {'id': ticket['id'], 'etape': etape, 'assure': assure, 'heure': heure};
}

/// LES VENUES DU JOUR : les tickets non archivés arrivés le [jour] (`arriveeLe`), du plus ancien au plus récent, avec leur étape et l'assurance du patient.
List<AccVenue> accVenuesDuJour({
  required Iterable<AgFiche> tickets,
  Iterable<AgFiche> constantes = const [],
  Iterable<AgFiche> consultations = const [],
  Iterable<AgFiche> taches = const [],
  Iterable<AgFiche> demandes = const [],
  Iterable<AgFiche> couvertures = const [],
  required String jour,
}) {
  final out = <AccVenue>[];
  for (final t in tickets) {
    if (_archive(t)) continue;
    final d = agDate(t['arriveeLe']);
    final local = d?.toLocal();
    final jourArrivee = local == null ? _jour(t['arriveeLe']) : '${local.year.toString().padLeft(4, '0')}-${local.month.toString().padLeft(2, '0')}-${local.day.toString().padLeft(2, '0')}';
    if (jourArrivee != jour) continue;
    out.add(AccVenue(
      ticket: t,
      etape: accEtapeVenue(t, constantes: constantes, consultations: consultations, taches: taches, demandes: demandes, jour: jour),
      assure: accAssure(t['patientId'], couvertures, jour),
      heure: local == null ? '' : '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}',
    ));
  }
  out.sort((a, b) => _t(a.ticket['arriveeLe']).compareTo(_t(b.ticket['arriveeLe'])));
  return out;
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// TRI À L'ARRIVÉE
// ---------------------------------------------------------------------------------------------------------------------------------------------

const String accPrioriteVitale = 'urgence_vitale';
const String accPrioriteUrgent = 'urgent';
const String accPrioriteNonUrgent = 'non_urgent';

/// Les priorités, de la plus haute à la plus basse.
const List<({String code, String libelle})> accPrioritesTri = [
  (code: accPrioriteVitale, libelle: 'Urgence vitale'),
  (code: accPrioriteUrgent, libelle: 'Urgent'),
  (code: accPrioriteNonUrgent, libelle: 'Non urgent'),
];

const String accOrientationUrgences = 'urgences';
const String accOrientationMaternite = 'maternite';
const String accOrientationFile = 'file';

const List<({String code, String libelle})> accOrientationsTri = [
  (code: accOrientationUrgences, libelle: 'Urgences'),
  (code: accOrientationMaternite, libelle: 'Maternité'),
  (code: accOrientationFile, libelle: 'File d’attente'),
];

String accLibellePriorite(String code) => accPrioritesTri.where((e) => e.code == code).map((e) => e.libelle).firstOrNull ?? code;
String accLibelleOrientation(String code) => accOrientationsTri.where((e) => e.code == code).map((e) => e.libelle).firstOrNull ?? code;

int _rang(String priorite) {
  final i = accPrioritesTri.indexWhere((p) => p.code == priorite);
  return i < 0 ? accPrioritesTri.length : i;
}

/// LA PRIORITÉ selon la grille : un signe d'urgence vitale coché → urgence vitale ; sinon un signe d'urgence → urgent ; sinon non urgent.
String accPrioriteTri(Iterable<String> signes, {required List<String> signesVitaux, required List<String> signesUrgents}) {
  final s = {for (final x in signes) x.trim()};
  if (signesVitaux.any(s.contains)) return accPrioriteVitale;
  if (signesUrgents.any(s.contains)) return accPrioriteUrgent;
  return accPrioriteNonUrgent;
}

/// L'ORIENTATION PROPOSÉE : urgence vitale → urgences ; grossesse (ou signe de grossesse) → Maternité ; urgent → urgences ; sinon la file d'attente.
String accOrientationProposee(String priorite, {bool grossesse = false}) {
  if (priorite == accPrioriteVitale) return accOrientationUrgences;
  if (grossesse) return accOrientationMaternite;
  if (priorite == accPrioriteUrgent) return accOrientationUrgences;
  return accOrientationFile;
}

/// Le refus d'un tri, ou `null` : motif d'arrivée requis, priorité et orientation connues, priorité ABAISSÉE sous celle de la grille sans justification.
RefusAg? accRefusTri({required String motif, required String priorite, required String prioriteGrille, required String orientation, String justification = ''}) {
  if (motif.trim().isEmpty) return const RefusAg('TRI_MOTIF_REQUIS', 'Le motif de l’arrivée n’est pas écrit.', 'Écrire le motif de l’arrivée.');
  if (!accPrioritesTri.any((p) => p.code == priorite)) return const RefusAg('TRI_PRIORITE_INCONNUE', 'La priorité n’est pas une priorité de la grille.', 'Choisir la priorité.');
  if (orientation.isNotEmpty && !accOrientationsTri.any((o) => o.code == orientation)) {
    return const RefusAg('TRI_ORIENTATION_INCONNUE', 'L’orientation n’est ni les urgences, ni la Maternité, ni la file d’attente.', 'Choisir l’orientation.');
  }
  if (_rang(priorite) > _rang(prioriteGrille) && justification.trim().isEmpty) {
    return RefusAg('TRI_PRIORITE_ABAISSEE', 'La priorité choisie (${accLibellePriorite(priorite)}) est plus basse que celle de la grille (${accLibellePriorite(prioriteGrille)}).',
        'Écrire la justification, ou garder la priorité de la grille.');
  }
  return null;
}

/// Le refus d'ORIENTER un tri, ou `null` : déjà orienté, orientation inconnue.
RefusAg? accRefusOrienter(AgFiche tri, String orientation) {
  if (tri['statut'] == 'oriente') return const RefusAg('TRI_DEJA_ORIENTE', 'Cette arrivée est déjà orientée.', 'Réévaluer le tri si son état a changé.');
  if (!accOrientationsTri.any((o) => o.code == orientation)) {
    return const RefusAg('TRI_ORIENTATION_INCONNUE', 'L’orientation n’est ni les urgences, ni la Maternité, ni la file d’attente.', 'Choisir l’orientation.');
  }
  return null;
}

/// L'instant du DERNIER tri d'une arrivée : la dernière réévaluation, sinon le tri initial.
DateTime? accDernierTri(AgFiche tri) {
  DateTime? d = agDate(tri['dateHeure']);
  for (final r in (tri['reevaluations'] as List? ?? const [])) {
    if (r is! Map) continue;
    final x = agDate(r['dateHeure']);
    if (x != null && (d == null || x.isAfter(d))) d = x;
  }
  return d;
}

/// La priorité EN VIGUEUR d'une arrivée : celle de la dernière réévaluation, sinon celle du tri initial.
String accPrioriteEnVigueur(AgFiche tri) {
  var p = _t(tri['priorite']);
  DateTime? d = agDate(tri['dateHeure']);
  for (final r in (tri['reevaluations'] as List? ?? const [])) {
    if (r is! Map) continue;
    final x = agDate(r['dateHeure']);
    if (x != null && (d == null || !x.isBefore(d))) {
      d = x;
      p = _t(r['priorite']);
    }
  }
  return p;
}

/// Une RÉÉVALUATION est-elle due ? Arrivée non orientée, non archivée, dont le dernier tri remonte à [minutes] ou plus.
bool accReevaluationDue(AgFiche tri, DateTime maintenant, int minutes) {
  if (_archive(tri) || tri['statut'] == 'oriente') return false;
  final d = accDernierTri(tri);
  return d != null && maintenant.difference(d).inMinutes >= minutes;
}
