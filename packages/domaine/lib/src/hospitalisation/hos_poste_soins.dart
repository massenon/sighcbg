/// POSTE DE SOINS INFIRMIERS PAR SERVICE (M3, Direction, 23/11/2026) : la vue UNIQUE « mon service ».
///
/// Doctrine : cette vue ne possède AUCUNE donnée. Elle LIT ce que les écrans existants écrivent et rend, pour chaque patient hospitalisé du service : sa dernière constante (`constantes`), ses soins planifiés
/// (`soins`, la feuille de soins), les ordres médicaux à exécuter (`taches` de type `acte`, la file de la feuille de soins) et les traitements à administrer (`prescriptions` et `administrations`, par la règle
/// du relais `hosSoinsDuSecteur`). Exécuter un soin ou administrer un traitement se fait par les gestes de ces écrans, avec leurs refus nommés : rien n'est refait ici.
///
/// Un SERVICE est l'aile de l'établissement (`HosChambre.aile`) : un patient est du service de sa chambre. Aucun seuil clinique n'est écrit ici : une constante n'est jamais déclarée « anormale » par ce
/// poste (aucune borne n'est arrêtée par la Direction) ; l'âge de la dernière constante est DIT, et l'absence de constante est signalée.
library;

import '../parametres/parametres_clinique.dart' show seuilSeme;
import 'hos_fusion.dart' show hosAdministrationsEnDoublon, hosAlerteDoubleAdministration;
import 'hos_regles.dart';

/// L'état d'un signalement : son code (nommé), ce qui se passe, ce qu'il faut faire.
class AlertePosteSoins {
  const AlertePosteSoins(this.code, this.motif, this.geste);
  final String code;
  final String motif;
  final String geste;
  @override
  String toString() => '$code : $motif';
}

const String codePosteConstantesAbsentes = 'CONSTANTES_ABSENTES';
const String codePosteSoinEnRetard = 'SOIN_EN_RETARD';
const String codePosteTraitementBloque = 'TRAITEMENT_NON_REGLE';
const String codePosteOrdreUrgent = 'ORDRE_URGENT';

/// Une constante PÉRIMÉE (décision de la Direction du 23/11/2026) : la dernière constante du patient date de plus de N heures. N est un RÉGLAGE de clinique (`soins.constantePerimeeHeures`,
/// défaut 4, bornes 1 à 24, valeur à valider) : jamais une constante du code. Ce n'est pas un jugement clinique (aucune borne de valeur n'est arrêtée), seulement l'âge du relevé.
const String codePosteConstantePerimee = 'CONSTANTE_PERIMEE';

/// La clé du réglage de clinique : le délai, en heures, au-delà duquel une constante est périmée.
const String cleConstantePerimeeHeures = 'soins.constantePerimeeHeures';

/// Une constante relevée à [releveeLe] est-elle périmée à [maintenant] pour un délai de [heures] ? Un relevé du futur n'est pas périmé.
bool hosConstantePerimee(DateTime releveeLe, DateTime maintenant, int heures) => maintenant.difference(releveeLe) > Duration(hours: heures);

/// Le secteur du service d'hospitalisation pour la règle du relais des administrations (le même que l'écran « Administration des traitements »).
const String posteSoinsSecteur = 'hospitalisation';

/// Un patient hospitalisé tel que le poste de soins le montre.
class PatientPosteSoins {
  PatientPosteSoins({
    required this.admission,
    required this.service,
    required this.chambre,
    required this.derniereConstante,
    required this.soinsPlanifies,
    required this.ordres,
    required this.traitements,
    required this.alertes,
  });
  final HosFiche admission;

  /// L'aile de la chambre (vide si la chambre est inconnue du plan).
  final String service;
  final String chambre;
  final HosFiche? derniereConstante;
  final List<HosFiche> soinsPlanifies;
  final List<HosFiche> ordres;
  final List<HosSoinDu> traitements;
  final List<AlertePosteSoins> alertes;

  String get lit => '${admission['lit'] ?? ''}';
  String get patient => '${admission['patient'] ?? ''}';
  bool get aDesChosesAFaire => soinsPlanifies.isNotEmpty || ordres.isNotEmpty || traitements.isNotEmpty;
}

String _s(Object? v) => '${v ?? ''}';
bool _actif(HosFiche f) => f['statut'] != 'archive' && f['actif'] != false;

/// Les services (ailes) du plan de l'établissement, dans l'ordre du plan, sans doublon.
List<String> hosServicesDeSoins() {
  final out = <String>[];
  for (final c in hosChambres) {
    if (!out.contains(c.aile)) out.add(c.aile);
  }
  return out;
}

/// La chambre d'une admission : son champ `chambre`, à défaut la chambre du lit (« A2 LIT1 » → A2).
String hosChambreDeAdmission(HosFiche a) {
  final c = _s(a['chambre']).trim();
  if (c.isNotEmpty) return c;
  final lit = _s(a['lit']).trim();
  for (final ch in hosChambres) {
    if (ch.lits.contains(lit)) return ch.code;
  }
  return '';
}

/// Le service (aile) d'une chambre, vide si la chambre n'est pas au plan.
String hosServiceDeChambre(String chambre) {
  for (final c in hosChambres) {
    if (c.code == chambre) return c.aile;
  }
  return '';
}

/// L'instant d'un soin planifié (`date` AAAA-MM-JJ et `heure` HH:mm), sans fuseau ; `null` si illisible.
DateTime? hosInstantSoin(HosFiche s) {
  final d = _s(s['date']);
  final h = _s(s['heure']).isEmpty ? '00:00' : _s(s['heure']);
  return DateTime.tryParse('${d.length >= 10 ? d.substring(0, 10) : d}T${h.length == 5 ? h : '00:00'}:00');
}

/// Un instant de constante (`dateHeure` « 2026-08-16T09:00 », heure locale sans fuseau ou instant ISO) ; `null` si illisible.
DateTime? hosInstantConstante(HosFiche c) => DateTime.tryParse(_s(c['dateHeure']));

/// Le poste de soins : un [PatientPosteSoins] par patient hospitalisé EN COURS, trié par lit.
///
/// [service] : l'aile (`null` ou vide = tous les services). [chambre] : une chambre (`null` ou vide = toutes). [infirmier] : le nom de l'infirmier assigné à l'admission (`null` = tous les patients du service).
/// [maintenant] : l'heure du poste (un soin planifié passé est « en retard »).
List<PatientPosteSoins> hosPosteSoins({
  required Iterable<HosFiche> admissions,
  Iterable<HosFiche> constantes = const [],
  Iterable<HosFiche> soins = const [],
  Iterable<HosFiche> taches = const [],
  Iterable<HosFiche> prescriptions = const [],
  Iterable<HosFiche> administrations = const [],
  required DateTime maintenant,
  String? service,
  String? chambre,
  String? infirmier,
  int? constantePerimeeHeures,
}) {
  // Sans réglage fourni : la valeur d'attente de la définition du paramètre (jamais une constante du code).
  final heuresPerimee = constantePerimeeHeures ?? seuilSeme(cleConstantePerimeeHeures);
  final dus = hosSoinsDuSecteur(posteSoinsSecteur, prescriptions.where(_actif), administrations.where(_actif));
  final doublesAdministrations = hosAdministrationsEnDoublon(administrations.where(_actif));
  final out = <PatientPosteSoins>[];
  for (final a in hosEnCours(admissions.where(_actif))) {
    final ch = hosChambreDeAdmission(a);
    final svc = hosServiceDeChambre(ch);
    if (_s(service).isNotEmpty && svc != service) continue;
    if (_s(chambre).isNotEmpty && ch != chambre) continue;
    if (_s(infirmier).isNotEmpty && _s(a['infirmier']) != infirmier) continue;
    final pid = _s(a['patientId']);
    final admissionId = _s(a['id']);
    // La dernière constante : la plus récente du patient.
    HosFiche? derniere;
    for (final k in constantes) {
      if (!_actif(k) || _s(k['patientId']) != pid || pid.isEmpty) continue;
      final t = hosInstantConstante(k);
      if (t == null) continue;
      if (derniere == null || t.isAfter(hosInstantConstante(derniere)!)) derniere = k;
    }
    final planifies = [
      for (final s in soins)
        if (_actif(s) && _s(s['etat']) == 'planifie' && (_s(s['admissionId']) == admissionId || (pid.isNotEmpty && _s(s['patientId']) == pid))) s
    ]..sort((x, y) => (hosInstantSoin(x) ?? DateTime(0)).compareTo(hosInstantSoin(y) ?? DateTime(0)));
    final ordres = [
      for (final t in taches)
        if (_actif(t) && _s(t['type']) == 'acte' && _s(t['statut']) != 'fait' && pid.isNotEmpty && _s(t['patientId']) == pid) t
    ]..sort((x, y) {
        final ux = x['urgent'] == true, uy = y['urgent'] == true;
        return ux != uy ? (uy ? 1 : -1) : _s(x['date']).compareTo(_s(y['date']));
      });
    final traitements = [for (final d in dus) if (pid.isNotEmpty && _s(d.prescription['patientId']) == pid) d];
    final alertes = <AlertePosteSoins>[
      if (derniere == null)
        const AlertePosteSoins(codePosteConstantesAbsentes, 'Aucune constante enregistrée pour ce patient.', 'Relever les constantes (écran « Constantes »).')
      else if (hosConstantePerimee(hosInstantConstante(derniere)!, maintenant, heuresPerimee))
        AlertePosteSoins(codePosteConstantePerimee, 'Constante périmée : la dernière date de plus de $heuresPerimee h (${_s(derniere['dateHeure'])}).', 'Relever de nouvelles constantes (écran « Constantes »).'),
      for (final s in planifies)
        if ((hosInstantSoin(s) ?? maintenant.add(const Duration(days: 1))).isBefore(maintenant))
          AlertePosteSoins(codePosteSoinEnRetard, '${s['acte']} prévu le ${_s(s['date'])} à ${_s(s['heure'])} n’est pas fait.', 'Le réaliser à la feuille de soins, ou le replanifier.'),
      for (final t in ordres)
        if (t['urgent'] == true) AlertePosteSoins(codePosteOrdreUrgent, 'Ordre urgent : ${_s(t['detail']).isEmpty ? _s(t['libelle']) : _s(t['detail'])}.', 'L’exécuter en priorité.'),
      for (final d in traitements)
        if (d.bloque) AlertePosteSoins(codePosteTraitementBloque, '${_s(d.ligne['libelle'])} : prescription non réglée, l’administration reste bloquée.', 'Faire régler la prescription en caisse.'),
      // (23/11/2026) Deux postes ont administré le même passage : les deux administrations sont gardées, le conflit est nommé au soignant.
      for (final g in doublesAdministrations)
        if (_s(g.first['patientId']) == pid && pid.isNotEmpty)
          AlertePosteSoins(hosAlerteDoubleAdministration(g).code, hosAlerteDoubleAdministration(g).motif, 'Le faire constater par l’infirmier responsable : ne rien administrer de plus avant.'),
    ];
    out.add(PatientPosteSoins(
        admission: a,
        service: svc,
        chambre: ch,
        derniereConstante: derniere,
        soinsPlanifies: planifies,
        ordres: ordres,
        traitements: traitements,
        alertes: alertes));
  }
  out.sort((x, y) => x.lit.compareTo(y.lit));
  return out;
}

/// Les totaux du poste (bandeau d'en-tête) : patients, soins planifiés, ordres, traitements, patients avec alerte.
({int patients, int soins, int ordres, int traitements, int alertes}) hosPosteSoinsTotaux(List<PatientPosteSoins> l) => (
      patients: l.length,
      soins: l.fold(0, (n, p) => n + p.soinsPlanifies.length),
      ordres: l.fold(0, (n, p) => n + p.ordres.length),
      traitements: l.fold(0, (n, p) => n + p.traitements.length),
      alertes: l.where((p) => p.alertes.isNotEmpty).length,
    );
