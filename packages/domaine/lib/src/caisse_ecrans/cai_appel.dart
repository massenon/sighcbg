/// CAISSE › « FILE D'ENCAISSEMENT » : APPELER LE PATIENT (écart relevé par les manuels, corrigé le 09/12/2026). L'appel est celui de la file d'attente : un ticket du
/// poste « caisse » passe « servi » (numéro affiché à l'écran de salle d'attente, jamais un nom). Le ticket de caisse du patient qui attend déjà est appelé ; sinon un
/// ticket du jour est créé pour lui puis appelé, au rang du poste. Fonctions PURES ; un refus se nomme (code, motif, geste).
library;

import '../consultation/ag_circuit.dart' show RefusAg;
import '../consultation/ag_commun.dart' show agDebutTexte;
import '../consultation/ag_file.dart' show agTicket, agPatchAppel;
import '../format/format_fr.dart' show iso;

typedef FicheAppel = Map<String, Object?>;

/// Le code du poste de la file qui encaisse.
const String caiPosteFileCaisse = 'caisse';

String _t(Object? v) => '${v ?? ''}'.trim();

/// L'appel d'un patient de la file d'encaissement : le ticket existant à appeler ([ticketId]) OU le ticket à créer ([nouveau]), et le patch d'appel ([appel]).
class AppelEncaissement {
  const AppelEncaissement({this.ticketId, this.nouveau, required this.appel});
  final String? ticketId;
  final FicheAppel? nouveau;
  final FicheAppel appel;
}

/// APPELER un patient de la file d'encaissement. Refus nommés : patient non identifié (`CAI_APPEL_SANS_PATIENT`), poste « caisse » absent de la file
/// (`CAI_APPEL_POSTE_ABSENT`). Le ticket du jour du patient au poste caisse, en attente, est appelé ; sinon un ticket est créé (urgence si la pièce est urgente).
AppelEncaissement caiAppelEncaissement({
  required String patientCode,
  required String reference,
  required bool urgent,
  required List<String> postes,
  required Iterable<FicheAppel> tickets,
  required Iterable<FicheAppel> patients,
  required String agent,
  required DateTime maintenant,
}) {
  if (patientCode.trim().isEmpty) {
    throw const RefusAg('CAI_APPEL_SANS_PATIENT', 'La pièce n’est rattachée à aucun dossier : il n’y a personne à appeler.', 'Encaisser au guichet sans appel.');
  }
  if (!postes.contains(caiPosteFileCaisse)) {
    throw const RefusAg('CAI_APPEL_POSTE_ABSENT', 'Le poste « Caisse » n’est pas un poste de la file d’attente.', 'Régler les postes de la file (Paramètres).');
  }
  final jour = iso(maintenant);
  final appel = agPatchAppel(agent, maintenant);
  for (final t in tickets) {
    if (t['statut'] == 'archive' || t['poste'] != caiPosteFileCaisse || t['etat'] != 'attente') continue;
    if (_t(t['patientCode']) != patientCode.trim() || agDebutTexte(t['arriveeLe'], 10) != jour) continue;
    return AppelEncaissement(ticketId: _t(t['id']), appel: appel);
  }
  final nouveau = {
    ...agTicket(
        poste: caiPosteFileCaisse,
        patientCode: patientCode.trim(),
        priorite: urgent ? 'urgence' : 'ordre_arrivee',
        motif: reference.trim().isEmpty ? 'Encaissement' : 'Encaissement — ${reference.trim()}',
        patients: patients,
        tous: tickets,
        maintenant: maintenant),
    'origine': 'file_encaissement',
  };
  return AppelEncaissement(nouveau: nouveau, appel: appel);
}
