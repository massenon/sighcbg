import '../format/format_fr.dart' show dateFR, money, nombre;
import '../format/js.dart' show nombreOuZero;
import '../assurances/ass_recouvrement.dart' show assResteARecouvrer, assTotalRejete;
import '../caisse/prise_en_charge_personnel.dart' show chiffreAffairesImpute;
import '../rapports/rap_regles.dart' show rapMs;
import 'adm_regles.dart' show AdmFiche, admDate, admVrai;

/// LOT ADMINISTRATION, GED ET RAPPORTS — VAGUE 2 (Direction, 06/12/2026, source S19 du PRD de la vague 2).
///
/// Les règles PURES que les écrans de M13, de la GED et des rapports appliquent : statuts et imputation du courrier, circuit des notes de service et accusé
/// de lecture nominatif, missions d'ambulance (kilométrage, véhicule, clôture, facturation au tarif en vigueur), échéances du répertoire, carnet
/// d'entretien du parc technique, réclamations, conservation des documents par catégorie (paramètre « à valider », aucune durée légale inventée),
/// comparaison N / N-1 des états de la Direction. Un refus se NOMME ([AdmRefus] : code, motif, geste) ; rien n'est supprimé (RG-14).
/// Symboles préfixés `adm` / `ged` / `Adm`.

/// Un refus nommé : un code stable, un motif lisible, le geste qui corrige.
class AdmRefus {
  const AdmRefus(this.code, this.motif, this.geste);
  final String code;
  final String motif;
  final String geste;
  @override
  String toString() => '$motif $geste';
}

String _t(Object? v) => '${v ?? ''}'.trim();

List<Map<String, Object?>> _liste(Object? v) => [
      if (v is List)
        for (final x in v)
          if (x is Map) x.cast<String, Object?>()
    ];

// ---------------------------------------------------------------------------------------------------------------------------------------------
// 1. Courriers : statut, confidentialité, imputation, lien au patient
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Les quatre statuts du courrier, dans l'ordre du circuit : (libellé, ton).
const Map<String, (String, String)> admStatutsCourrier = {
  'recu': ('Reçu', 'info'),
  'en_cours': ('En cours', 'warning'),
  'traite': ('Traité', 'success'),
  'archive': ('Archivé', 'neutral'),
};

/// Le statut d'un courrier : le champ `statutCourrier` s'il est connu, sinon DÉRIVÉ de l'ancien champ `traitement` (un courrier d'avant la vague 2 n'est
/// pas réécrit : « en attente » se lit « reçu »).
String admStatutCourrierCode(AdmFiche c) {
  final s = _t(c['statutCourrier']);
  if (admStatutsCourrier.containsKey(s)) return s;
  return switch (_t(c['traitement'])) { 'traite' => 'traite', 'en_cours' => 'en_cours', _ => 'recu' };
}

(String, String) admStatutCourrier(AdmFiche c) => admStatutsCourrier[admStatutCourrierCode(c)]!;

/// L'ancien champ `traitement` tenu à jour depuis le statut (les états imprimés et les filtres existants le lisent encore).
String admTraitementDuStatut(String statut) => switch (statut) { 'traite' || 'archive' => 'traite', 'en_cours' => 'en_cours', _ => 'en_attente' };

/// Les niveaux de confidentialité : (code, libellé). « Médical » : le courrier porte le secret médical (lien au patient).
const List<(String, String)> admConfidentialites = [
  ('ordinaire', 'Ordinaire'),
  ('confidentiel', 'Confidentiel'),
  ('medical', 'Médical (secret médical)'),
];

String admLibelleConfidentialite(Object? code) =>
    admConfidentialites.firstWhere((c) => c.$1 == _t(code), orElse: () => admConfidentialites.first).$2;

/// Un courrier MÉDICAL : marqué comme tel, ou rattaché à un patient.
bool admCourrierMedical(AdmFiche c) => _t(c['confidentialite']) == 'medical' || _t(c['patientCode']).isNotEmpty;

/// Un courrier confidentiel ou médical ne se LIT (objet, scan, pièces) que par qui détient le droit ; les autres voient la ligne au registre, objet masqué.
bool admCourrierLisible(AdmFiche c, {required bool peutLireConfidentiel}) =>
    peutLireConfidentiel || (_t(c['confidentialite']).isEmpty || _t(c['confidentialite']) == 'ordinaire') && _t(c['patientCode']).isEmpty;

/// Le circuit : reçu → en cours → traité → archivé ; « traité » peut revenir « en cours » (réponse à reprendre) ; archivé est terminal.
const Map<String, List<String>> _transitionsCourrier = {
  'recu': ['en_cours', 'traite'],
  'en_cours': ['traite'],
  'traite': ['en_cours', 'archive'],
  'archive': [],
};

AdmRefus? admRefusStatutCourrier(AdmFiche c, String cible) {
  final de = admStatutCourrierCode(c);
  if (!admStatutsCourrier.containsKey(cible)) {
    return AdmRefus('COURRIER_STATUT_INCONNU', 'Le statut « $cible » n’existe pas.', 'Choisir reçu, en cours, traité ou archivé.');
  }
  if (de == 'archive') {
    return const AdmRefus('COURRIER_ARCHIVE', 'Ce courrier est archivé : son registre est clos.', 'Enregistrer un nouveau courrier si l’affaire reprend.');
  }
  if (!(_transitionsCourrier[de] ?? const []).contains(cible)) {
    return AdmRefus('COURRIER_TRANSITION_INTERDITE', 'Un courrier « ${admStatutsCourrier[de]!.$1} » ne passe pas à « ${admStatutsCourrier[cible]!.$1} ».',
        'Suivre le circuit : reçu, en cours, traité, archivé.');
  }
  return null;
}

/// Le correctif d'un changement de statut : statut, ancien champ `traitement` tenu, une ligne d'historique horodatée.
Map<String, Object?> admChangerStatutCourrier(AdmFiche c, String cible, {required String par, required DateTime le, String? motif}) => {
      'statutCourrier': cible,
      'traitement': admTraitementDuStatut(cible),
      'historique': [
        ..._liste(c['historique']),
        {'quand': le.toIso8601String(), 'par': par, 'action': 'Statut : ${admStatutsCourrier[cible]!.$1}', if (_t(motif).isNotEmpty) 'motif': _t(motif)},
      ],
    };

/// L'IMPUTATION d'un courrier (service, agent facultatif, consigne) : refusée sur un courrier archivé ou sans service.
AdmRefus? admRefusImputation(AdmFiche c, {required String service}) {
  if (admStatutCourrierCode(c) == 'archive') {
    return const AdmRefus('COURRIER_ARCHIVE', 'Ce courrier est archivé : il ne s’impute plus.', 'Enregistrer un nouveau courrier si l’affaire reprend.');
  }
  if (service.trim().isEmpty) {
    return const AdmRefus('IMPUTATION_SANS_SERVICE', 'Une imputation désigne le service qui traite le courrier.', 'Choisir le service imputé.');
  }
  return null;
}

/// Le correctif d'une imputation : le service imputé (`affecteA`), l'agent, la ligne d'imputation ; un courrier « reçu » passe « en cours ».
Map<String, Object?> admImputer(AdmFiche c, {required String service, String? agent, String? consigne, required String par, required DateTime le}) {
  final estRecu = admStatutCourrierCode(c) == 'recu';
  return {
    'affecteA': service,
    'imputeA': _t(agent).isEmpty ? null : _t(agent),
    if (estRecu) 'statutCourrier': 'en_cours',
    if (estRecu) 'traitement': 'en_cours',
    'imputations': [
      ..._liste(c['imputations']),
      {'quand': le.toIso8601String(), 'par': par, 'service': service, if (_t(agent).isNotEmpty) 'agent': _t(agent), if (_t(consigne).isNotEmpty) 'consigne': _t(consigne)},
    ],
  };
}

/// La lettre d'orientation n'existe que pour un courrier rattaché à un patient.
AdmRefus? admRefusLettreOrientation(AdmFiche c) => _t(c['patientCode']).isEmpty
    ? const AdmRefus('COURRIER_SANS_PATIENT', 'La lettre d’orientation se rédige pour un courrier médical rattaché à un patient.', 'Rattacher le courrier au dossier du patient.')
    : null;

// ---------------------------------------------------------------------------------------------------------------------------------------------
// 2. Réunions : participants nominatifs et plan d'actions
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Les participants d'une réunion : la liste nominative (personnel) si elle existe, sinon rien (l'ancien NOMBRE reste lu par l'écran).
List<String> admParticipants(AdmFiche r) => [
      if (r['participantsNoms'] is List)
        for (final x in r['participantsNoms'] as List)
          if (_t(x).isNotEmpty) _t(x)
    ];

/// Les actions décidées en séance : `{action, responsable, echeance, etat}` ; une action sans libellé est ignorée.
List<Map<String, Object?>> admPlanActions(AdmFiche r) => [
      for (final a in _liste(r['planActions']))
        if (_t(a['action']).isNotEmpty) a
    ];

const Map<String, (String, String)> admEtatsAction = {
  'a_faire': ('À faire', 'warning'),
  'en_cours': ('En cours', 'info'),
  'faite': ('Faite', 'success'),
};

/// Une action décidée est EN RETARD quand son échéance est passée et qu'elle n'est pas faite.
bool admActionEnRetard(Map<String, Object?> a, DateTime aujourdhui) {
  final e = admDate(a['echeance']);
  return e != null && _t(a['etat']) != 'faite' && DateTime(e.year, e.month, e.day).isBefore(DateTime(aujourdhui.year, aujourdhui.month, aujourdhui.day));
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// 3. Événements : public cible et diffusion d'une notification interne
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// La notification de poste qu'une diffusion écrit : [public] vaut `tous` (tout le personnel) ou l'identifiant d'un rôle (lu à la matrice des droits).
Map<String, Object?> admNotificationDiffusion(AdmFiche e, {required String public, required DateTime le, required String par}) => {
      'type': 'evenement_etablissement',
      'poste': public.isEmpty ? 'tous' : public,
      'destinataire': null,
      'libelle': 'Événement : ${_t(e['libelle'])}',
      'detail': [
        if (admDate(e['date']) != null) 'Le ${dateFR(admDate(e['date'])!)}${_t(e['heure']).isEmpty ? '' : ' à ${_t(e['heure'])}'}',
        if (_t(e['lieu']).isNotEmpty) _t(e['lieu']),
        'diffusé par $par',
      ].join(' — '),
      'priorite': 'normale',
      'reference': _t(e['reference']),
      'ecran': 'm13-evenements',
      'lue': false,
      'creeLe': le.toIso8601String(),
      'statut': 'actif',
    };

AdmRefus? admRefusDiffusion(AdmFiche e) {
  if (_t(e['statut']) == 'archive') {
    return const AdmRefus('EVENEMENT_ARCHIVE', 'Un événement archivé ne se diffuse plus.', 'Restaurer l’événement, ou en créer un nouveau.');
  }
  return null;
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// 5. Notes de service : brouillon → soumise → publiée (signée par la Direction) → archivée ; accusé de lecture nominatif
// ---------------------------------------------------------------------------------------------------------------------------------------------

const Map<String, (String, String)> admStatutsNote = {
  'brouillon': ('Brouillon', 'neutral'),
  'soumise': ('Soumise à la Direction', 'warning'),
  'publiee': ('Publiée', 'success'),
  'archivee': ('Archivée', 'neutral'),
};

String admStatutNoteCode(AdmFiche n) => admStatutsNote.containsKey(_t(n['statutNote'])) ? _t(n['statutNote']) : 'brouillon';

/// Une note publiée ou archivée ne se réécrit pas : une nouvelle note la remplace.
AdmRefus? admRefusModifierNote(AdmFiche n) => switch (admStatutNoteCode(n)) {
      'publiee' || 'archivee' => const AdmRefus('NOTE_FIGEE', 'Une note publiée est signée : son texte ne se réécrit pas.', 'Rédiger une nouvelle note qui la remplace, puis archiver celle-ci.'),
      'soumise' => const AdmRefus('NOTE_SOUMISE', 'La note est soumise à la Direction : elle ne se modifie pas pendant l’examen.', 'Attendre la décision, ou demander son retour en brouillon.'),
      _ => null,
    };

/// Les transitions : soumettre (rédacteur), publier ou renvoyer (Direction ; renvoi motivé), archiver (Direction).
AdmRefus? admRefusTransitionNote(AdmFiche n, String vers, {required bool direction, String? motif}) {
  final de = admStatutNoteCode(n);
  final permis = switch (de) {
    'brouillon' => ['soumise'],
    'soumise' => ['publiee', 'brouillon'],
    'publiee' => ['archivee'],
    _ => const <String>[],
  };
  if (!permis.contains(vers)) {
    return AdmRefus('NOTE_TRANSITION_INTERDITE', 'Une note « ${admStatutsNote[de]!.$1} » ne passe pas à « ${admStatutsNote[vers]?.$1 ?? vers} ».',
        'Suivre le circuit : brouillon, soumise, publiée, archivée.');
  }
  if (vers != 'soumise' && !direction) {
    return const AdmRefus('NOTE_RESERVEE_DIRECTION', 'Publier, renvoyer ou archiver une note de service revient à la Direction.', 'Soumettre la note : la Direction la signe.');
  }
  if (vers == 'brouillon' && _t(motif).isEmpty) {
    return const AdmRefus('NOTE_RENVOI_SANS_MOTIF', 'Un renvoi au rédacteur se motive.', 'Écrire le motif du renvoi.');
  }
  if (vers == 'soumise' && (_t(n['objet']).isEmpty || _t(n['texte']).isEmpty)) {
    return const AdmRefus('NOTE_INCOMPLETE', 'Une note se soumet avec son objet et son texte.', 'Compléter l’objet et le texte de la note.');
  }
  return null;
}

/// Le correctif d'une transition : statut, signature à la publication, une ligne d'historique horodatée.
Map<String, Object?> admTransitionNote(AdmFiche n, String vers, {required String par, required DateTime le, String? motif}) => {
      'statutNote': vers,
      if (vers == 'publiee') ...{'signePar': par, 'publieeLe': le.toIso8601String()},
      if (vers == 'archivee') 'archiveeLe': le.toIso8601String(),
      'historique': [
        ..._liste(n['historique']),
        {'quand': le.toIso8601String(), 'par': par, 'action': admStatutsNote[vers]!.$1, if (_t(motif).isNotEmpty) 'motif': _t(motif)},
      ],
    };

/// Les accusés de lecture d'une note : `{nom, utilisateurId, role, le}`.
List<Map<String, Object?>> admAccuses(AdmFiche n) => _liste(n['accuses']);

bool admAAccuse(AdmFiche n, String nom) => admAccuses(n).any((a) => _t(a['nom']) == nom.trim());

AdmRefus? admRefusAccuse(AdmFiche n, String nom) {
  if (admStatutNoteCode(n) != 'publiee') {
    return const AdmRefus('NOTE_NON_PUBLIEE', 'On accuse lecture d’une note publiée.', 'Attendre la publication par la Direction.');
  }
  if (nom.trim().isEmpty) {
    return const AdmRefus('ACCUSE_ANONYME', 'Un accusé de lecture est nominatif.', 'Ouvrir une session nominative.');
  }
  if (admAAccuse(n, nom)) {
    return const AdmRefus('ACCUSE_DEJA', 'Vous avez déjà accusé lecture de cette note.', 'Rien à faire.');
  }
  return null;
}

Map<String, Object?> admAccuserLecture(AdmFiche n, {required String nom, String? utilisateurId, String? role, required DateTime le}) => {
      'accuses': [
        ...admAccuses(n),
        {'nom': nom.trim(), if (_t(utilisateurId).isNotEmpty) 'utilisateurId': utilisateurId, if (_t(role).isNotEmpty) 'role': role, 'le': le.toIso8601String()},
      ],
    };

/// Qui n'a pas encore accusé lecture, parmi [destinataires] (noms du personnel actif).
List<String> admNonLecteurs(AdmFiche n, Iterable<String> destinataires) => [
      for (final d in destinataires)
        if (!admAAccuse(n, d)) d
    ];

// ---------------------------------------------------------------------------------------------------------------------------------------------
// 6 et 7. Missions d'ambulance et répertoire
// ---------------------------------------------------------------------------------------------------------------------------------------------

num? _nb(Object? v) => v is num ? v : num.tryParse(_t(v).replaceAll(',', '.'));

/// Le kilométrage d'une mission : compteur au retour moins compteur au départ ; à défaut (mission d'avant la vague 2), le kilométrage saisi.
num? admKmParcourus(AdmFiche m) {
  final d = _nb(m['kmDepart']), r = _nb(m['kmRetour']);
  if (d != null && r != null) return r - d;
  return _nb(m['kilometrage']);
}

AdmRefus? admRefusCompteurs(Object? kmDepart, Object? kmRetour, {bool cloture = false}) {
  final d = _nb(kmDepart), r = _nb(kmRetour);
  if (d != null && d < 0 || r != null && r < 0) {
    return const AdmRefus('KM_NEGATIF', 'Un compteur kilométrique n’est jamais négatif.', 'Relever le compteur du véhicule.');
  }
  if (cloture && (d == null || r == null)) {
    return const AdmRefus('KM_MANQUANTS', 'La clôture exige les compteurs au départ et au retour.', 'Relever les deux compteurs du véhicule.');
  }
  if (d != null && r != null && r < d) {
    return const AdmRefus('KM_RETOUR_INFERIEUR', 'Le compteur au retour est inférieur au compteur au départ.', 'Corriger le relevé du compteur.');
  }
  return null;
}

/// Le véhicule d'une mission doit être de la clinique et libre : en maintenance ou indisponible, ou déjà engagé dans une autre mission en cours, il est refusé.
AdmRefus? admRefusVehicule(AdmFiche? vehicule, Iterable<AdmFiche> missions, {Object? missionId}) {
  if (vehicule == null) return null;
  final dispo = _t(vehicule['disponibilite']);
  if (dispo == 'maintenance' || dispo == 'indisponible') {
    return AdmRefus('VEHICULE_INDISPONIBLE', '« ${_t(vehicule['libelle'])} » est ${dispo == 'maintenance' ? 'en maintenance' : 'indisponible'}.', 'Choisir un autre véhicule, ou une structure partenaire.');
  }
  final engage = missions.any((m) => m['id'] != missionId && _t(m['statut']) != 'archive' && _t(m['etat']) == 'en_cours' && _t(m['vehiculeId']) == _t(vehicule['id']));
  if (engage) {
    return AdmRefus('VEHICULE_EN_INTERVENTION', '« ${_t(vehicule['libelle'])} » est déjà en intervention.', 'Clôturer la mission en cours, ou choisir un autre véhicule.');
  }
  return null;
}

/// La disponibilité du véhicule que l'état d'une mission impose (null : la mission ne la change pas).
String? admDisponibiliteParMission(String etat) => switch (etat) { 'en_cours' => 'en_course', 'terminee' => 'disponible', _ => null };

/// Le prix d'une mission au tarif EN VIGUEUR (forfait + kilomètres × prix au kilomètre) : jamais un montant saisi.
({num forfait, num km, num parKm, num total}) admTarifMission(num km, {required num forfait, required num parKm}) =>
    (forfait: forfait, km: km, parKm: parKm, total: forfait + km * parKm);

/// Facturer une mission : clôturée, ni facturée ni imputée, avec un patient et un kilométrage.
AdmRefus? admRefusFacturationMission(AdmFiche m) {
  if (_t(m['etat']) != 'terminee') {
    return const AdmRefus('MISSION_NON_CLOTUREE', 'Une mission se facture une fois clôturée.', 'Clôturer la mission avec les compteurs au départ et au retour.');
  }
  if (_t(m['factureId']).isNotEmpty || admVrai(m['facture']) || _t(m['imputation']) == 'personnel') {
    return const AdmRefus('MISSION_DEJA_FACTUREE', 'Cette mission est déjà facturée ou imputée au personnel.', 'Rien à faire.');
  }
  if (_t(m['patientCode']).isEmpty && _t(m['patientId']).isEmpty) {
    return const AdmRefus('MISSION_SANS_PATIENT', 'Une mission se facture au patient transporté.', 'Renseigner le patient de la mission.');
  }
  final km = admKmParcourus(m);
  if (km == null || km < 0) {
    return const AdmRefus('MISSION_SANS_KILOMETRAGE', 'Le kilométrage de la mission n’est pas connu.', 'Relever les compteurs au départ et au retour.');
  }
  return null;
}

/// La disponibilité « en maintenance » (Direction, 06/12/2026) : ajoutée à la liste du répertoire.
const String admDispoMaintenance = 'maintenance';

/// Les alertes d'échéance d'une ambulance (assurance, visite technique) : échue, ou à moins de [joursAlerte] jours.
List<String> admAlertesEcheances(AdmFiche r, DateTime aujourdhui, {required int joursAlerte}) {
  final out = <String>[];
  final auj = DateTime(aujourdhui.year, aujourdhui.month, aujourdhui.day);
  for (final (cle, libelle) in const [('echeanceAssurance', 'Assurance'), ('echeanceVisite', 'Visite technique')]) {
    final d = admDate(r[cle]);
    if (d == null) continue;
    final j = DateTime(d.year, d.month, d.day).difference(auj).inDays;
    if (j < 0) {
      out.add('$libelle échue depuis le ${dateFR(d)}');
    } else if (j <= joursAlerte) {
      out.add('$libelle à renouveler avant le ${dateFR(d)} (dans $j j)');
    }
  }
  return out;
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// 8. Parc technique : carnet d'entretien (maintenance préventive, tickets de panne, coût)
// ---------------------------------------------------------------------------------------------------------------------------------------------

const Map<String, String> admTypesCarnet = {
  'preventive': 'Maintenance préventive',
  'panne': 'Ticket de panne',
  'corrective': 'Réparation',
};

const Map<String, (String, String)> admStatutsTicket = {
  'ouvert': ('Ouvert', 'danger'),
  'en_cours': ('En cours', 'warning'),
  'resolu': ('Résolu', 'success'),
};

List<Map<String, Object?>> admCarnet(AdmFiche materiel) => _liste(materiel['carnet']);

/// Le coût cumulé du carnet (les coûts non renseignés ne comptent pas : un tiret n'est pas un zéro, le nombre d'entrées sans coût se dit à part).
({num total, int sansCout}) admCoutCarnet(AdmFiche materiel) {
  num total = 0;
  var sans = 0;
  for (final e in admCarnet(materiel)) {
    final c = _nb(e['cout']);
    if (c == null) {
      sans++;
    } else {
      total += c;
    }
  }
  return (total: total, sansCout: sans);
}

AdmRefus? admRefusEntreeCarnet(Map<String, Object?> e) {
  if (!admTypesCarnet.containsKey(_t(e['type']))) {
    return const AdmRefus('CARNET_TYPE', 'Le type d’intervention est requis.', 'Choisir maintenance préventive, ticket de panne ou réparation.');
  }
  if (admDate(e['date']) == null) return const AdmRefus('CARNET_DATE', 'La date de l’intervention est requise.', 'Saisir la date.');
  if (_t(e['description']).isEmpty) return const AdmRefus('CARNET_DESCRIPTION', 'L’intervention se décrit.', 'Décrire la panne ou l’entretien.');
  final c = _nb(e['cout']);
  if (c != null && c < 0) return const AdmRefus('CARNET_COUT_NEGATIF', 'Un coût n’est jamais négatif.', 'Corriger le coût.');
  return null;
}

/// Le correctif d'une entrée au carnet : la ligne ajoutée ; un entretien préventif date le dernier entretien ; un ticket ouvert met l'équipement en panne ; quand
/// plus aucun ticket n'est ouvert, l'équipement revient en service.
Map<String, Object?> admAjouterAuCarnet(AdmFiche materiel, Map<String, Object?> entree, {required String par, required DateTime le}) {
  final ligne = {
    'id': 'CAR${(admCarnet(materiel).length + 1).toString().padLeft(3, '0')}',
    ...entree,
    if (_t(entree['type']) == 'panne' && _t(entree['statutTicket']).isEmpty) 'statutTicket': 'ouvert',
    'par': par,
    'saisiLe': le.toIso8601String(),
  };
  final carnet = [...admCarnet(materiel), ligne];
  return {'carnet': carnet, ..._etatDuCarnet(materiel, carnet, entree)};
}

/// Le correctif d'un changement de statut d'un ticket de panne.
Map<String, Object?> admStatutTicket(AdmFiche materiel, String ticketId, String statut, {required String par, required DateTime le}) {
  final carnet = [
    for (final e in admCarnet(materiel))
      if (e['id'] == ticketId) {...e, 'statutTicket': statut, if (statut == 'resolu') ...{'resoluLe': le.toIso8601String(), 'resoluPar': par}} else e
  ];
  return {'carnet': carnet, ..._etatDuCarnet(materiel, carnet, const {})};
}

Map<String, Object?> _etatDuCarnet(AdmFiche materiel, List<Map<String, Object?>> carnet, Map<String, Object?> entree) {
  final ouverts = carnet.where((e) => _t(e['type']) == 'panne' && _t(e['statutTicket']) != 'resolu').length;
  return {
    if (_t(entree['type']) == 'preventive') 'dernierEntretien': _t(entree['date']),
    if (ouverts > 0) 'etat': 'panne' else if (_t(materiel['etat']) == 'panne') 'etat': 'service',
  };
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// 11. Réclamations
// ---------------------------------------------------------------------------------------------------------------------------------------------

const Map<String, (String, String)> admStatutsReclamation = {
  'ouverte': ('Ouverte', 'danger'),
  'en_traitement': ('En traitement', 'warning'),
  'cloturee': ('Clôturée', 'success'),
};

String admStatutReclamationCode(AdmFiche r) => admStatutsReclamation.containsKey(_t(r['statutReclamation'])) ? _t(r['statutReclamation']) : 'ouverte';

/// Une réclamation se clôture avec son action corrective ; une réclamation clôturée ne se rouvre pas (on en enregistre une nouvelle).
AdmRefus? admRefusStatutReclamation(AdmFiche r, String vers, {String? actionCorrective}) {
  final de = admStatutReclamationCode(r);
  if (de == 'cloturee') {
    return const AdmRefus('RECLAMATION_CLOTUREE', 'Cette réclamation est clôturée.', 'Enregistrer une nouvelle réclamation si le problème revient.');
  }
  if (vers == 'cloturee' && _t(actionCorrective ?? r['actionCorrective']).isEmpty) {
    return const AdmRefus('RECLAMATION_SANS_ACTION', 'Une réclamation se clôture avec l’action corrective menée.', 'Décrire l’action corrective.');
  }
  if (!admStatutsReclamation.containsKey(vers)) {
    return AdmRefus('RECLAMATION_STATUT_INCONNU', 'Le statut « $vers » n’existe pas.', 'Choisir ouverte, en traitement ou clôturée.');
  }
  return null;
}

/// Les avis par service : réclamations (toutes, ouvertes) et note moyenne des réponses qui portent un service. Clé : le service ; « Non précisé » sinon.
List<({String service, int reclamations, int ouvertes, double? noteMoyenne, int reponses})> admAvisParService(
    Iterable<AdmFiche> reclamations, Iterable<AdmFiche> reponses,
    {double? Function(AdmFiche reponse)? note}) {
  const sans = 'Non précisé';
  final rec = <String, int>{}, ouv = <String, int>{}, somme = <String, double>{}, nb = <String, int>{};
  for (final r in reclamations) {
    final s = _t(r['service']).isEmpty ? sans : _t(r['service']);
    rec[s] = (rec[s] ?? 0) + 1;
    if (admStatutReclamationCode(r) != 'cloturee') ouv[s] = (ouv[s] ?? 0) + 1;
  }
  for (final r in reponses) {
    final s = _t(r['service']);
    if (s.isEmpty) continue;
    final n = note?.call(r);
    if (n == null) continue;
    somme[s] = (somme[s] ?? 0) + n;
    nb[s] = (nb[s] ?? 0) + 1;
  }
  final services = {...rec.keys, ...nb.keys}.toList()..sort();
  return [
    for (final s in services)
      (
        service: s,
        reclamations: rec[s] ?? 0,
        ouvertes: ouv[s] ?? 0,
        noteMoyenne: (nb[s] ?? 0) == 0 ? null : ((somme[s]! / nb[s]!) * 10).round() / 10,
        reponses: nb[s] ?? 0,
      )
  ];
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// 14. GED : conservation par catégorie (paramètre), versement aux archives (verrouillage)
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Le paramètre des durées de conservation par catégorie : « categorie=années; categorie=années ». Semé VIDE : aucune durée légale n'est inventée ; une catégorie
/// absente se dit « durée à valider ».
const String gedCleConservation = 'ged.conservationParCategorie';

Map<String, int> gedDureesConservation(Object? valeur) {
  final out = <String, int>{};
  for (final morceau in _t(valeur).split(RegExp(r'[;\n]'))) {
    final i = morceau.indexOf('=');
    if (i <= 0) continue;
    final n = int.tryParse(morceau.substring(i + 1).trim());
    if (n != null && n > 0) out[morceau.substring(0, i).trim()] = n;
  }
  return out;
}

String gedEcrireDurees(Map<String, int> durees) => [for (final e in durees.entries) '${e.key}=${e.value}'].join('; ');

int? gedDureeDocument(AdmFiche d, Map<String, int> durees) => durees[_t(d['categorie'])];

/// L'échéance de conservation : date du document + la durée de SA catégorie en années civiles ; null quand la durée est à valider.
DateTime? gedEcheanceConservation(AdmFiche d, Map<String, int> durees) {
  final x = admDate(d['date']);
  final n = gedDureeDocument(d, durees);
  if (x == null || n == null) return null;
  return DateTime(x.year + n, x.month, x.day);
}

/// L'état de conservation : `a_valider` (durée non réglée), `en_cours`, `echue` (SIGNALÉE : rien n'est supprimé, RG-14).
String gedEtatConservation(AdmFiche d, Map<String, int> durees, DateTime aujourdhui) {
  final e = gedEcheanceConservation(d, durees);
  if (e == null) return 'a_valider';
  return e.isBefore(DateTime(aujourdhui.year, aujourdhui.month, aujourdhui.day)) ? 'echue' : 'en_cours';
}

const Map<String, (String, String)> gedEtatsConservation = {
  'a_valider': ('Durée à valider', 'warning'),
  'en_cours': ('En conservation', 'success'),
  'echue': ('Échue : à examiner', 'danger'),
};

/// Un document VERSÉ aux archives est verrouillé : lecture seule, définitivement.
bool gedVerse(AdmFiche d) => d['verseAuxArchives'] == true;

AdmRefus? gedRefusModifier(AdmFiche d) => gedVerse(d)
    ? const AdmRefus('GED_ARCHIVE_VERROUILLE', 'Ce document est versé aux archives : il est verrouillé en lecture seule.', 'Consulter ou imprimer le document ; une nouvelle version se crée à part.')
    : null;

AdmRefus? gedRefusVerser(AdmFiche d) {
  if (gedVerse(d)) return const AdmRefus('GED_DEJA_VERSE', 'Ce document est déjà versé aux archives.', 'Rien à faire.');
  if (_t(d['etatValidation']) != 'valide') {
    return const AdmRefus('GED_NON_VALIDE', 'Seul un document approuvé se verse aux archives.', 'Faire approuver le document par la Direction (workflow).');
  }
  return null;
}

Map<String, Object?> gedVerser(AdmFiche d, {required String par, required DateTime le}) =>
    {'verseAuxArchives': true, 'archive': true, 'verseLe': le.toIso8601String(), 'versePar': par};

// ---------------------------------------------------------------------------------------------------------------------------------------------
// 16. États de la Direction : comparaison N / N-1
// ---------------------------------------------------------------------------------------------------------------------------------------------

class AdmComparaison {
  const AdmComparaison(this.libelle, this.n, this.n1, {this.unite = 'money', this.note});
  final String libelle;

  /// null : non calculable (jamais zéro).
  final num? n, n1;

  /// `money`, `nombre`, `pourcent`, `note`.
  final String unite;
  final String? note;

  /// La variation relative en %, ou null (« non calculable ») quand N-1 est nul ou inconnu.
  double? get variation => n == null || n1 == null || n1 == 0 ? null : ((n! - n1!) / n1!.abs() * 1000).round() / 10;

  String formater(num? v) {
    if (v == null) return 'non calculable';
    return switch (unite) {
      'money' => money(v),
      'pourcent' => '${(v * 10).round() / 10} %',
      'note' => '${(v * 10).round() / 10} / 5',
      _ => nombre(v),
    };
  }

  String get variationTexte {
    final v = variation;
    if (v == null) return 'non calculable';
    return '${v > 0 ? '+' : ''}$v %';
  }
}

/// La part d'une valeur dans une autre, en % ; null si le dénominateur est nul (non calculable).
double? admRatio(num? numerateur, num? denominateur) =>
    numerateur == null || denominateur == null || denominateur == 0 ? null : numerateur / denominateur * 100;

/// La valeur d'un stock au PAMP : quantité × coût moyen pondéré (`cump`, à défaut le prix d'achat) ; un article sans coût n'est pas compté et se dit.
({double valeur, int sansCout}) admValeurStock(Iterable<AdmFiche> produits) {
  var v = 0.0;
  var sans = 0;
  for (final p in produits) {
    final q = nombreOuZero(p['stock']);
    final c = _nb(p['cump']) ?? _nb(p['prixAchat']);
    if (c == null) {
      if (q != 0) sans++;
      continue;
    }
    v += q * c;
  }
  return (valeur: v, sansCout: sans);
}

/// La note d'une réponse d'enquête : moyenne de ses réponses numériques de 1 à 5 ; null si elle n'en porte aucune.
double? admNoteReponse(AdmFiche r) {
  final valeurs = r['reponses'] is Map ? (r['reponses'] as Map).values : const [];
  final notes = [
    for (final v in valeurs)
      if (v is num && v >= 1 && v <= 5) v.toDouble()
  ];
  return notes.isEmpty ? null : notes.reduce((a, b) => a + b) / notes.length;
}

/// Une fenêtre de dates (millisecondes, bornes incluses).
typedef AdmFenetre = ({int debut, int fin});

bool _dans(Object? date, AdmFenetre f) {
  final t = rapMs(date);
  return t != null && t >= f.debut && t <= f.fin;
}

/// La SYNTHÈSE DE GESTION de la Direction sur la fenêtre [n] comparée à [n1] (la même fenêtre un an plus tôt) : chiffre d'affaires (montant imputé, hors part
/// du personnel) et encaissements, encours et taux de rejet des assurances, masse salariale et sa part des recettes, fréquentation (consultations), valeur
/// du stock au PAMP (instantané du jour : sans historique, N-1 est « non calculable »), satisfaction. « Non calculable » n'est jamais zéro.
({List<AdmComparaison> lignes, List<({String service, int n, int n1})> frequentation, int stockSansCout}) admSyntheseDirection({
  required Iterable<AdmFiche> factures,
  required Iterable<AdmFiche> facturesMere,
  required Iterable<AdmFiche> bulletins,
  required Iterable<AdmFiche> consultations,
  required Iterable<AdmFiche> produits,
  required Iterable<AdmFiche> reponses,
  required AdmFenetre n,
  required AdmFenetre n1,
}) {
  List<AdmFiche> fac(AdmFenetre f) => [for (final x in factures) if (_dans(x['date'], f) && nombreOuZero(x['montantTTC']) >= 0) x];
  List<AdmFiche> meres(AdmFenetre f) => [for (final x in facturesMere) if (_dans(x['dateEmission'] ?? x['fin'] ?? x['date'], f)) x];
  List<AdmFiche> bul(AdmFenetre f) => [
        for (final b in bulletins)
          if (b['annee'] is num && b['mois'] is num && _dans(DateTime.utc((b['annee'] as num).toInt(), (b['mois'] as num).toInt() + 1, 1).toIso8601String(), f)) b
      ];
  num? somme(Iterable<AdmFiche> l, num Function(AdmFiche) v) => l.isEmpty ? null : l.fold<num>(0, (a, x) => a + v(x));
  double? taux(AdmFenetre f) {
    final m = meres(f);
    final reclame = m.fold<double>(0, (a, x) => a + nombreOuZero(x['montantReclame']));
    return admRatio(m.fold<double>(0, (a, x) => a + assTotalRejete(x)), reclame);
  }

  num? encours(AdmFenetre f) {
    final m = [for (final x in facturesMere) if ((rapMs(x['dateEmission'] ?? x['fin'] ?? x['date']) ?? f.fin + 1) <= f.fin) x];
    return somme(m, assResteARecouvrer);
  }

  double? satisfaction(AdmFenetre f) {
    final notes = [for (final r in reponses) if (_dans(r['date'], f)) admNoteReponse(r)].whereType<double>().toList();
    return notes.isEmpty ? null : notes.reduce((a, b) => a + b) / notes.length;
  }

  final fN = fac(n), fN1 = fac(n1);
  final caN = fN.isEmpty ? null : chiffreAffairesImpute(fN), caN1 = fN1.isEmpty ? null : chiffreAffairesImpute(fN1);
  final msN = somme(bul(n), (b) => nombreOuZero(b['brut'])), msN1 = somme(bul(n1), (b) => nombreOuZero(b['brut']));
  final consN = [for (final c in consultations) if (_dans(c['date'], n)) c], consN1 = [for (final c in consultations) if (_dans(c['date'], n1)) c];
  final stock = admValeurStock(produits);
  String service(AdmFiche c) {
    for (final k in const ['service', 'specialiteLibelle', 'type']) {
      if (_t(c[k]).isNotEmpty) return _t(c[k]);
    }
    return 'Non précisé';
  }

  final parService = <String, (int, int)>{};
  for (final c in consN) {
    final s = service(c);
    parService[s] = ((parService[s]?.$1 ?? 0) + 1, parService[s]?.$2 ?? 0);
  }
  for (final c in consN1) {
    final s = service(c);
    parService[s] = (parService[s]?.$1 ?? 0, (parService[s]?.$2 ?? 0) + 1);
  }
  final services = parService.keys.toList()..sort();
  return (
    lignes: [
      AdmComparaison('Chiffre d’affaires (montant imputé)', caN, caN1),
      AdmComparaison('Encaissements sur les pièces de la période', somme(fN, (x) => nombreOuZero(x['montantPaye'])), somme(fN1, (x) => nombreOuZero(x['montantPaye']))),
      AdmComparaison('Encours des assurances à la fin de la période', encours(n), encours(n1)),
      AdmComparaison('Taux de rejet des assurances', taux(n), taux(n1), unite: 'pourcent'),
      AdmComparaison('Masse salariale (brut des bulletins)', msN, msN1),
      AdmComparaison('Masse salariale / chiffre d’affaires', admRatio(msN, caN), admRatio(msN1, caN1), unite: 'pourcent'),
      AdmComparaison('Consultations (fréquentation)', consN.length, consN1.length, unite: 'nombre'),
      AdmComparaison('Valeur du stock au PAMP (ce jour)', stock.valeur, null,
          note: stock.sansCout > 0 ? '${stock.sansCout} article(s) en stock sans coût : non comptés.' : 'Sans historique du stock, N-1 n’est pas calculable.'),
      AdmComparaison('Satisfaction (note moyenne des réponses)', satisfaction(n), satisfaction(n1), unite: 'note'),
    ],
    frequentation: [for (final s in services) (service: s, n: parService[s]!.$1, n1: parService[s]!.$2)],
    stockSansCout: stock.sansCout,
  );
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// 18. Historique des éditions : le journal d'audit SEUL (aucune ligne de démonstration)
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Les actions du journal d'audit qui sont des éditions : impression archivée, export écrit, réimpression.
const Map<String, String> admActionsEdition = {'Impression': 'Impression', 'Export': 'Export', 'Réimpression': 'Réimpression'};

/// Les éditions lues au JOURNAL D'AUDIT (vague 2, Direction, 06/12/2026) : date-heure, utilisateur, rôle, état (titre de la pièce), filtres, format, poste.
/// Aucune ligne n'est fabriquée : un journal vide donne un historique vide, qui le dit.
List<AdmFiche> admEditionsDuJournal(Iterable<AdmFiche> audit) => [
      for (final a in audit)
        if (admActionsEdition.containsKey(_t(a['action'])))
          () {
            final apres = a['apres'] is Map ? (a['apres'] as Map).cast<String, Object?>() : const <String, Object?>{};
            return <String, Object?>{
              'id': a['id'],
              'reference': _t(a['reference']).isEmpty ? '—' : _t(a['reference']),
              'dateHeure': a['dateHeure'],
              'utilisateur': _t(a['utilisateur']).isEmpty ? '—' : _t(a['utilisateur']),
              'role': _t(apres['role']).isEmpty ? '—' : _t(apres['role']),
              'etat': _t(apres['titre']).isEmpty ? _t(a['entite']) : _t(apres['titre']),
              'filtres': apres['filtres'] is List ? (apres['filtres'] as List).join(' ; ') : '',
              'format': _t(apres['format']).isEmpty ? 'PDF' : _t(apres['format']),
              'action': admActionsEdition[_t(a['action'])],
              'module': _t(a['module']),
              'poste': _t(a['poste']),
            };
          }()
    ];
