/// M1 — LA FICHE PATIENT : BANDEAU D'ALERTE PERMANENT ET HISTORIQUE FILTRABLE (Direction, 06/12/2026, écran « Fiche patient »).
///
/// Le bandeau rouge reprend ce que tout soignant doit voir avant d'agir : les allergies déclarées, le groupe sanguin (rhésus compris, « A+ »), les maladies
/// chroniques. Il se LIT sur le dossier, il ne se saisit pas ailleurs. L'historique rassemble les épisodes du dossier (consultations, hospitalisations,
/// laboratoire, imagerie, certificats, références et contre-références) en une seule chronologie que l'écran filtre par type. Une contre-référence se lie
/// à sa référence par le NUMÉRO de la fiche de référence (le seul identifiant partagé par les deux établissements) : la liaison se lit dans les deux sens.
/// Fonctions PURES : elles ne lisent que ce qu'on leur donne.
library;

import 'pat_allergies.dart' show patAllergiesDuPatient;
import 'pat_patients.dart';

/// Ce que le bandeau rouge montre. `vide` : rien à signaler (le bandeau le DIT, il ne disparaît pas).
class BandeauPatient {
  const BandeauPatient({required this.allergies, required this.groupeSanguin, required this.chroniques});
  final List<String> allergies;

  /// Groupe et rhésus (« O+ ») ; `null` : non renseigné (dit « groupe non renseigné », jamais présumé).
  final String? groupeSanguin;
  final List<String> chroniques;
  bool get vide => allergies.isEmpty && chroniques.isEmpty;
}

/// Les maladies chroniques du dossier : une liste, ou un texte séparé par « ; ». Champ `maladiesChroniques` de la fiche.
List<String> patMaladiesChroniques(FichePat? p) {
  final v = p?['maladiesChroniques'];
  final brut = v is List ? [for (final x in v) '$x'] : '${v ?? ''}'.split(';');
  return [for (final x in brut) if (x.trim().isNotEmpty) x.trim()];
}

BandeauPatient patBandeau(FichePat p) => BandeauPatient(
    allergies: patAllergiesDuPatient(p),
    groupeSanguin: patVrai(p['groupeSanguin']) ? '${p['groupeSanguin']}' : null,
    chroniques: patMaladiesChroniques(p));

/// Les types d'épisode de l'historique, dans l'ordre des filtres de l'écran.
const patRubriquesHistorique = <(String, String)>[
  ('consultation', 'Consultations'),
  ('hospitalisation', 'Hospitalisations'),
  ('laboratoire', 'Laboratoire'),
  ('imagerie', 'Imagerie'),
  ('certificat', 'Certificats'),
  ('reference', 'Références'),
];

/// Un épisode du dossier. `date` : ISO (jour ou date-heure), pour le tri ; `lien` : la pièce liée (contre-référence ↔ référence).
class EpisodeDossier {
  const EpisodeDossier({required this.type, required this.date, required this.libelle, this.detail = '', this.reference = '', this.lien});
  final String type;
  final String date;
  final String libelle;
  final String detail;
  final String reference;
  final String? lien;
}

String _s(Object? v) => patVrai(v) ? '$v' : '';

/// L'historique du dossier, du plus récent au plus ancien. [types] vide : tous les types.
List<EpisodeDossier> patHistorique({
  required FichePat patient,
  Iterable<FichePat> consultations = const [],
  Iterable<FichePat> admissions = const [],
  Iterable<FichePat> analyses = const [],
  Iterable<FichePat> imageries = const [],
  Iterable<FichePat> pieces = const [],
  Iterable<FichePat> references = const [],
  Iterable<FichePat> contreReferences = const [],
  Set<String> types = const {},
}) {
  final id = patient['id'];
  final code = patient['code'];
  bool sien(FichePat x) => (id != null && x['patientId'] == id) || (patVrai(code) && x['patientCode'] == code);
  final out = <EpisodeDossier>[];
  for (final x in consultations.where(sien)) {
    out.add(EpisodeDossier(
        type: 'consultation',
        date: _s(x['date']),
        libelle: _s(x['motif']).isEmpty ? 'Consultation' : 'Consultation — ${x['motif']}',
        detail: [
          if (patVrai(x['diagnosticCode']) || patVrai(x['diagnostic'])) 'Diagnostic : ${[_s(x['diagnosticCode']), _s(x['diagnostic'])].where((e) => e.isNotEmpty).join(' ')}',
          if (patVrai(x['medecin'])) '${x['medecin']}',
        ].join(' · '),
        reference: _s(x['reference'] ?? x['numero'])));
  }
  for (final x in admissions.where(sien)) {
    final sortie = _s(x['dateSortie']);
    out.add(EpisodeDossier(
        type: 'hospitalisation',
        date: _s(x['dateEntree']),
        libelle: 'Hospitalisation${patVrai(x['chambre']) ? ' — chambre ${x['chambre']}${patVrai(x['lit']) ? ', lit ${x['lit']}' : ''}' : ''}',
        detail: [if (patVrai(x['diagnosticEntree'])) '${x['diagnosticEntree']}', sortie.isEmpty ? 'en cours' : 'sortie le ${sortie.length >= 10 ? sortie.substring(0, 10) : sortie}'].join(' · '),
        reference: _s(x['numero'] ?? x['reference'])));
  }
  for (final x in analyses.where(sien)) {
    out.add(EpisodeDossier(
        type: 'laboratoire',
        date: _s(x['dateHeure'] ?? x['date']),
        libelle: 'Analyse — ${_s(x['analyse']).isEmpty ? 'examen de laboratoire' : x['analyse']}',
        detail: [_s(x['etatAnalyse']), _s(x['prescripteur'])].where((e) => e.isNotEmpty).join(' · '),
        reference: _s(x['reference'] ?? x['numero'])));
  }
  for (final x in imageries.where(sien)) {
    out.add(EpisodeDossier(
        type: 'imagerie',
        date: _s(x['dateHeure'] ?? x['date']),
        libelle: 'Imagerie — ${_s(x['examen']).isEmpty ? 'examen' : x['examen']}',
        detail: [_s(x['statut']), _s(x['prescripteur'])].where((e) => e.isNotEmpty).join(' · '),
        reference: _s(x['reference'] ?? x['numero'])));
  }
  for (final x in pieces.where(sien)) {
    out.add(EpisodeDossier(
        type: 'certificat',
        date: _s(x['dateDelivrance'] ?? x['date']),
        libelle: _s(x['libelle']).isEmpty ? 'Certificat' : '${x['libelle']}',
        detail: _s(x['medecin']),
        reference: _s(x['reference'])));
  }
  final siennes = references.where(sien).toList();
  final numeros = {for (final r in siennes) if (patVrai(r['numero'])) '${r['numero']}'};
  final retours = [for (final x in contreReferences) if (numeros.contains('${x['numeroReference']}') || sien(x)) x];
  for (final r in siennes) {
    final cr = retours.where((x) => '${x['numeroReference']}' == '${r['numero']}').firstOrNull;
    out.add(EpisodeDossier(
        type: 'reference',
        date: _s(r['dateReference'] ?? r['date']),
        libelle: '${r['sens'] == 'entrante' ? 'Référence reçue' : 'Référence'}${patVrai(r['centreDestination']) ? ' — ${r['centreDestination']}' : ''}',
        detail: cr == null ? 'aucune contre-référence reçue' : 'contre-référence reçue le ${_s(cr['dateArrivee'])}${patVrai(cr['centreAccueil']) ? ' (${cr['centreAccueil']})' : ''}',
        reference: _s(r['numero']),
        lien: cr == null ? null : _s(cr['reference'])));
  }
  for (final x in retours) {
    out.add(EpisodeDossier(
        type: 'reference',
        date: _s(x['dateArrivee'] ?? x['date']),
        libelle: 'Contre-référence${patVrai(x['centreAccueil']) ? ' — ${x['centreAccueil']}' : ''}',
        detail: 'en retour de la référence N° ${x['numeroReference']}',
        reference: _s(x['reference']),
        lien: _s(x['numeroReference'])));
  }
  final f = types.isEmpty ? out : out.where((e) => types.contains(e.type)).toList();
  f.sort((a, b) => b.date.compareTo(a.date));
  return f;
}
