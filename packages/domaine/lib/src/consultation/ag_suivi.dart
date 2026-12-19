/// Accueil M2 — SUIVI LU (Direction, 06/12/2026) : statut d'un appel du standard, périodes de l'agenda (jour, semaine, mois), plages bloquées de l'agenda d'un
/// médecin, lieu d'une intervention (cabinet, hospitalisation, domicile), feuille de route des interventions à domicile. Rien n'est inventé : une donnée absente
/// reste absente, un refus se nomme (code, motif, geste).
library;

import 'ag_circuit.dart' show RefusAg;
import 'ag_commun.dart';

typedef AgSuiviFiche = Map<String, Object?>;

// --- appels -----------------------------------------------------------------------------------------------------------------------------

const agStatutsAppel = [
  (code: 'a_traiter', libelle: 'À traiter', ton: 'warning'),
  (code: 'traite', libelle: 'Traité', ton: 'success'),
  (code: 'converti', libelle: 'Converti en rendez-vous', ton: 'info'),
];

/// Le statut d'un appel : converti s'il a donné un rendez-vous (`rdvId`), sinon celui écrit (`statutAppel`), sinon traité dès qu'une suite est donnée.
String agStatutAppel(AgSuiviFiche appel) {
  if (agVrai(appel['rdvId'])) return 'converti';
  final s = '${appel['statutAppel'] ?? ''}';
  if (s == 'a_traiter' || s == 'traite') return s;
  return agVrai(appel['suite']) ? 'traite' : 'a_traiter';
}

String agLibelleStatutAppel(String code) => agStatutsAppel.firstWhere((s) => s.code == code, orElse: () => agStatutsAppel.first).libelle;

/// Le refus de convertir un appel en rendez-vous, ou `null` : un appel déjà converti ne se convertit pas deux fois.
RefusAg? agRefusConvertirAppel(AgSuiviFiche appel) => agVrai(appel['rdvId'])
    ? RefusAg('APPEL_DEJA_CONVERTI', 'Cet appel a déjà donné le rendez-vous ${appel['rdvReference'] ?? appel['rdvId']}.', 'Ouvrir ce rendez-vous à l’agenda.')
    : null;

/// Ce que la conversion écrit sur l'appel.
AgSuiviFiche agPatchAppelConverti(AgSuiviFiche rdv, String agent, DateTime maintenant) =>
    {'rdvId': rdv['id'], 'rdvReference': rdv['reference'], 'statutAppel': 'converti', 'convertiLe': maintenant.toUtc().toIso8601String(), 'convertiPar': agent};

// --- périodes de l'agenda ---------------------------------------------------------------------------------------------------------------

/// La période affichée par l'agenda : `jour`, `semaine` (du lundi au dimanche) ou `mois`, autour de [jour]. Bornes incluses, en dates locales AAAA-MM-JJ.
({String du, String au}) agPeriodeVue(String vue, DateTime jour) {
  String j(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  final d = DateTime(jour.year, jour.month, jour.day);
  switch (vue) {
    case 'semaine':
      final lundi = d.subtract(Duration(days: d.weekday - 1));
      return (du: j(lundi), au: j(lundi.add(const Duration(days: 6))));
    case 'mois':
      return (du: j(DateTime(d.year, d.month, 1)), au: j(DateTime(d.year, d.month + 1, 0)));
    default:
      return (du: j(d), au: j(d));
  }
}

/// La période suivante (pas > 0) ou précédente (pas < 0) de la même vue.
DateTime agDecalerVue(String vue, DateTime jour, int pas) => switch (vue) {
      'semaine' => jour.add(Duration(days: 7 * pas)),
      'mois' => DateTime(jour.year, jour.month + pas, 1),
      _ => jour.add(Duration(days: pas)),
    };

/// L'indice de couleur STABLE d'une clé (service ou praticien) parmi [n] couleurs : la même clé garde toujours la même couleur, sans table écrite.
int agIndiceCouleur(Object? cle, int n) {
  if (n <= 0) return 0;
  var h = 0;
  for (final u in '${cle ?? ''}'.codeUnits) {
    h = (h * 31 + u) & 0x7fffffff;
  }
  return h % n;
}

// --- agenda du médecin ------------------------------------------------------------------------------------------------------------------

/// Le LIEU d'une intervention de l'agenda du médecin : `domicile` (type Domicile), `hospitalisation` (visite de séjour), sinon `cabinet`.
String agLieuIntervention(AgSuiviFiche r) {
  if (r['type'] == 'Domicile') return 'domicile';
  if (r['lieu'] == 'hospitalisation' || agVrai(r['admissionId'])) return 'hospitalisation';
  return 'cabinet';
}

const agLieux = [
  (code: 'cabinet', libelle: 'Cabinet'),
  (code: 'hospitalisation', libelle: 'Hospitalisation'),
  (code: 'domicile', libelle: 'Domicile'),
];

String agLibelleLieu(Object? code) => agLieux.where((l) => l.code == '$code').firstOrNull?.libelle ?? '—';

/// BLOQUER UNE PLAGE de l'agenda d'un praticien : début avant fin, motif écrit, aucun chevauchement avec une plage déjà bloquée du même praticien. Rend la fiche.
AgSuiviFiche agBloquerPlage({
  required String praticien,
  required String debut,
  required String fin,
  required String motif,
  required Iterable<AgSuiviFiche> plagesExistantes,
  required String agent,
  required DateTime maintenant,
}) {
  if (praticien.trim().isEmpty) throw const RefusAg('PRATICIEN_REQUIS', 'Une plage se bloque dans l’agenda d’un praticien.', 'Choisir le praticien.');
  final d = DateTime.tryParse(debut), f = DateTime.tryParse(fin);
  if (d == null || f == null) throw const RefusAg('PLAGE_INVALIDE', 'Le début et la fin de la plage sont des dates et heures.', 'Saisir le début et la fin.');
  if (!f.isAfter(d)) throw const RefusAg('PLAGE_INVERSEE', 'La fin de la plage précède son début.', 'Corriger les heures.');
  if (motif.trim().isEmpty) throw const RefusAg('MOTIF_REQUIS', 'Une plage bloquée porte son motif.', 'Écrire le motif (congé, bloc, formation…).');
  for (final p in plagesExistantes) {
    if (p['statut'] == 'archive' || p['praticien'] != praticien) continue;
    final pd = DateTime.tryParse('${p['debut']}'), pf = DateTime.tryParse('${p['fin']}');
    if (pd != null && pf != null && d.isBefore(pf) && pd.isBefore(f)) {
      throw RefusAg('PLAGE_CHEVAUCHE', 'La plage chevauche une plage déjà bloquée (${p['debut']} → ${p['fin']}).', 'Choisir d’autres heures, ou modifier la plage existante.');
    }
  }
  return {'praticien': praticien, 'debut': debut, 'fin': fin, 'motif': motif.trim(), 'bloqueePar': agent, 'bloqueeLe': maintenant.toUtc().toIso8601String(), 'statut': 'actif'};
}

/// La plage bloquée qui contient [date] pour [praticien], ou `null` (un rendez-vous pris dedans est signalé, pas effacé).
AgSuiviFiche? agPlageBloquee(String praticien, Object? date, Iterable<AgSuiviFiche> plages) {
  final d = DateTime.tryParse('${date ?? ''}');
  if (d == null) return null;
  for (final p in plages) {
    if (p['statut'] == 'archive' || p['praticien'] != praticien) continue;
    final pd = DateTime.tryParse('${p['debut']}'), pf = DateTime.tryParse('${p['fin']}');
    if (pd != null && pf != null && !d.isBefore(pd) && d.isBefore(pf)) return p;
  }
  return null;
}

// --- domicile ---------------------------------------------------------------------------------------------------------------------------

/// LA FEUILLE DE ROUTE d'un jour : les interventions à domicile du jour (ni annulées ni archivées), groupées par intervenant, triées par zone puis par heure.
Map<String, List<AgSuiviFiche>> agFeuilleDeRoute(Iterable<AgSuiviFiche> consultations, String jour) {
  final l = [
    for (final r in consultations)
      if (r['type'] == 'Domicile' && r['statut'] != 'archive' && r['statut'] != 'annulee' && agDebutTexte(r['date'], 10) == jour) r
  ]..sort((a, b) {
      final z = '${a['zone'] ?? ''}'.compareTo('${b['zone'] ?? ''}');
      return z != 0 ? z : '${a['date']}'.compareTo('${b['date']}');
    });
  final out = <String, List<AgSuiviFiche>>{};
  for (final r in l) {
    out.putIfAbsent('${r['medecin'] ?? '—'}', () => []).add(r);
  }
  return out;
}
