/// MATERNITÉ : LE TABLEAU DE LA SALLE DE NAISSANCE ET LA VACCINATION DU NOUVEAU-NÉ (Direction, 08/12/2026, nuit : registre RD-A3-1 et RD-A3-2).
///
/// Règles PURES, lues par le poste. Le tableau de la salle de naissance LIT les partogrammes ouverts (aucune saisie, aucun double registre) : lit, dilatation,
/// dernier contrôle, temps écoulé, alertes (ligne d'alerte ou d'action franchie, rythme cardiaque fœtal hors bornes, contrôle en retard). Les bornes du rythme
/// cardiaque fœtal sont celles du partogramme (`maternite.dystocie.bcfMin` / `bcfMax`) ; le délai d'un contrôle en retard est un paramètre daté, proposition à valider.
///
/// La vaccination du nouveau-né lit les naissances (cases cochées à la naissance) et un registre propre des saisies (fait / non fait / reporté, date, lot, agent).
/// La liste des vaccins est une liste de référence datée, « à valider par le médecin chef et la sage-femme » (le calendrier vaccinal national n'est pas fourni).
/// Rien ne s'efface : une correction est une nouvelle saisie (RG-14). Un refus se nomme (code, motif, geste).
library;

import '../hospitalisation/hos_passerelles.dart' show RefusHosMat;
import 'mat_regles.dart' show matFranchitAction, matModelePartogramme, matNum;

String _t(Object? v) => '${v ?? ''}'.trim();
bool _archive(Map<String, Object?> f) => f['statut'] == 'archive' || f['archive'] == true;

// ---------------------------------------------------------------------------------------------------------------------------------------------
// PARAMÈTRES (propositions à valider)
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Le délai au-delà duquel un partogramme ouvert sans nouveau contrôle est « en retard » (minutes).
const String cleMatSalleControleRetardMinutes = 'maternite.salleNaissance.controleRetardMinutes';

/// La liste des vaccins et soins du nouveau-né suivis par l'écran « Vaccination du nouveau-né » : « code=libellé » séparés par « ; ». Le code d'un soin déjà coché
/// au registre des naissances (`vitK1`, `vpo0`, `bcg`, `hepB0`) relit cette case.
const String cleMatVaccinsNouveauNe = 'listes.m4.vaccinsNouveauNe';

// Leurs définitions (graine, bornes, source « à valider ») sont dans `parametres/definitions.dart`, le seul endroit où une valeur d'attente s'écrit.

// ---------------------------------------------------------------------------------------------------------------------------------------------
// TABLEAU DE LA SALLE DE NAISSANCE
// ---------------------------------------------------------------------------------------------------------------------------------------------

const String matAlerteLigneAlerte = 'ligne_alerte';
const String matAlerteLigneAction = 'ligne_action';
const String matAlerteRcf = 'rcf_anormal';
const String matAlerteControleRetard = 'controle_retard';

/// Les alertes du tableau, dans l'ordre d'affichage (code, libellé).
const List<({String code, String libelle})> matAlertesSalleNaissance = [
  (code: matAlerteLigneAction, libelle: 'Ligne d’action franchie'),
  (code: matAlerteLigneAlerte, libelle: 'Ligne d’alerte franchie'),
  (code: matAlerteRcf, libelle: 'RCF anormal'),
  (code: matAlerteControleRetard, libelle: 'Contrôle en retard'),
];

String matLibelleAlerteSalle(String code) => matAlertesSalleNaissance.where((a) => a.code == code).map((a) => a.libelle).firstOrNull ?? code;

/// Une femme en travail, telle que le tableau la montre. Aucun calcul n'est recopié : tout se relit du partogramme à chaque affichage.
class MatFemmeEnTravail {
  const MatFemmeEnTravail({
    required this.partogrammeId,
    required this.reference,
    required this.patient,
    required this.patientCode,
    required this.lit,
    required this.debut,
    required this.dilatation,
    required this.rcf,
    required this.dernierControle,
    required this.minutesEcoulees,
    required this.minutesDepuisControle,
    required this.alertes,
  });
  final String partogrammeId, reference, patient, patientCode, lit;
  final DateTime? debut, dernierControle;
  final num? dilatation, rcf;

  /// `null` : non calculable (début illisible) — jamais zéro.
  final int? minutesEcoulees, minutesDepuisControle;
  final List<String> alertes;

  bool get enAlerte => alertes.isNotEmpty;

  Map<String, Object?> versJson() => {
        'partogrammeId': partogrammeId,
        'lit': lit,
        'dilatation': dilatation,
        'rcf': rcf,
        'dernierControle': dernierControle?.toIso8601String(),
        'minutesEcoulees': minutesEcoulees,
        'minutesDepuisControle': minutesDepuisControle,
        'alertes': alertes,
      };
}

/// Un partogramme OUVERT : ni archivé, ni clos, ni lié à un accouchement.
bool matPartogrammeOuvert(Map<String, Object?> p) => !_archive(p) && p['clos'] != true && _t(p['accouchementId']).isEmpty;

DateTime? _instant(Object? v) => DateTime.tryParse(_t(v));

/// L'instant d'une mesure : son `dateHeure` s'il est écrit, sinon le début du partogramme décalé de l'`heure` de la mesure.
DateTime? _instantMesure(Map<String, Object?> m, DateTime? debut) {
  final d = _instant(m['dateHeure']);
  if (d != null) return d;
  final h = matNum(m['heure']);
  if (debut == null || h == null) return null;
  return debut.add(Duration(minutes: (h * Duration.minutesPerHour).round()));
}

/// LE TABLEAU : une ligne par femme en travail (partogramme ouvert), triée par début (la plus ancienne d'abord).
///
/// [admissions] : le lit se lit sur le partogramme (`lit`), sinon sur le séjour en cours de la patiente. [bcfMin] / [bcfMax] : les bornes du rythme cardiaque fœtal EN
/// VIGUEUR (paramètres du partogramme). [controleRetardMinutes] : le délai en vigueur ([cleMatSalleControleRetardMinutes]).
List<MatFemmeEnTravail> matSalleNaissance({
  required Iterable<Map<String, Object?>> partogrammes,
  Iterable<Map<String, Object?>> admissions = const [],
  required DateTime maintenant,
  required int bcfMin,
  required int bcfMax,
  required int controleRetardMinutes,
}) {
  final modele = matModelePartogramme;
  final out = <MatFemmeEnTravail>[];
  for (final p in partogrammes) {
    if (!matPartogrammeOuvert(p)) continue;
    final debut = _instant(p['debut']);
    final mesures = [for (final x in (p['mesures'] as List? ?? const [])) if (x is Map) x.cast<String, Object?>()]
      ..sort((a, b) => (matNum(a['heure']) ?? 0).compareTo(matNum(b['heure']) ?? 0));
    final derniere = mesures.isEmpty ? null : mesures.last;
    final dernierControle = derniere == null ? debut : (_instantMesure(derniere, debut) ?? debut);
    final dilatation = derniere == null ? null : matNum(derniere['dilatation']);
    final rcf = derniere == null ? null : matNum(derniere['bdf'] ?? derniere['bcf'] ?? derniere['rcf']);
    final alertes = <String>[];
    if (matFranchitAction(p)) {
      alertes.add(matAlerteLigneAction);
    } else {
      // La ligne d'alerte : une mesure dont la dilatation est INFÉRIEURE à la ligne (départ + h × pente, plafonnée à 10). L'égalité ne franchit pas.
      final franchie = mesures.any((m) {
        final h = matNum(m['heure']), d = matNum(m['dilatation']);
        if (h == null || d == null) return false;
        final attendu = modele.alerteDepart + h * modele.alerteParHeure;
        return d < (attendu > 10 ? 10 : attendu);
      });
      if (franchie) alertes.add(matAlerteLigneAlerte);
    }
    if (rcf != null && (rcf < bcfMin || rcf > bcfMax)) alertes.add(matAlerteRcf);
    final depuis = dernierControle == null ? null : maintenant.difference(dernierControle).inMinutes;
    if (depuis != null && depuis >= controleRetardMinutes) alertes.add(matAlerteControleRetard);
    String lit = _t(p['lit'] ?? p['salle']);
    if (lit.isEmpty) {
      for (final a in admissions) {
        if (_archive(a) || a['statut'] != 'en_cours') continue;
        if (_t(a['patientId']).isNotEmpty && _t(a['patientId']) == _t(p['patientId'])) {
          lit = _t(a['lit']);
          break;
        }
      }
    }
    out.add(MatFemmeEnTravail(
      partogrammeId: _t(p['id']),
      reference: _t(p['reference']),
      patient: _t(p['patient']),
      patientCode: _t(p['patientCode']),
      lit: lit,
      debut: debut,
      dilatation: dilatation,
      rcf: rcf,
      dernierControle: dernierControle,
      minutesEcoulees: debut == null ? null : maintenant.difference(debut).inMinutes,
      minutesDepuisControle: depuis,
      alertes: alertes,
    ));
  }
  out.sort((a, b) => (a.debut ?? DateTime(9999)).compareTo(b.debut ?? DateTime(9999)));
  return out;
}

/// Une durée en minutes, lisible : « 2 h 05 », « 45 min » ; `null` → « — » (non calculable, jamais zéro).
String matDureeLisible(int? minutes) {
  if (minutes == null) return '—';
  if (minutes < 0) return '—';
  const parHeure = Duration.minutesPerHour;
  if (minutes < parHeure) return '$minutes min';
  return '${minutes ~/ parHeure} h ${(minutes % parHeure).toString().padLeft(2, '0')}';
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// VACCINATION DU NOUVEAU-NÉ
// ---------------------------------------------------------------------------------------------------------------------------------------------

const String matVaccinFait = 'fait';
const String matVaccinNonFait = 'non_fait';
const String matVaccinReporte = 'reporte';
const String matVaccinARenseigner = 'a_renseigner';

const List<({String code, String libelle})> matStatutsVaccinNn = [
  (code: matVaccinFait, libelle: 'Fait'),
  (code: matVaccinNonFait, libelle: 'Non fait'),
  (code: matVaccinReporte, libelle: 'Reporté'),
  (code: matVaccinARenseigner, libelle: 'À renseigner'),
];

String matLibelleStatutVaccinNn(String code) => matStatutsVaccinNn.where((s) => s.code == code).map((s) => s.libelle).firstOrNull ?? code;

/// La liste des vaccins lue de la liste de référence (« code=libellé ») ; une entrée sans « = » vaut code et libellé. Doublons de code ignorés.
List<({String code, String libelle})> matVaccinsNouveauNe(Iterable<String> entrees) {
  final out = <({String code, String libelle})>[];
  for (final e in entrees) {
    final s = e.trim();
    if (s.isEmpty) continue;
    final i = s.indexOf('=');
    final code = (i < 0 ? s : s.substring(0, i)).trim();
    final libelle = (i < 0 ? s : s.substring(i + 1)).trim();
    if (code.isEmpty || out.any((x) => x.code == code)) continue;
    out.add((code: code, libelle: libelle.isEmpty ? code : libelle));
  }
  return out;
}

/// L'état d'un vaccin pour un nouveau-né.
class MatVaccinNn {
  const MatVaccinNn({required this.code, required this.libelle, required this.statut, this.date = '', this.lot = '', this.agent = '', this.motif = '', this.source = ''});
  final String code, libelle, statut, date, lot, agent, motif;

  /// `saisie` (registre des vaccinations), `naissance` (case cochée au registre des naissances), vide (rien).
  final String source;
  bool get manquant => statut != matVaccinFait;

  Map<String, Object?> versJson() => {'code': code, 'statut': statut, 'date': date, 'lot': lot, 'agent': agent, 'source': source};
}

/// Un nouveau-né suivi : né vivant, fiche non archivée.
bool matNouveauNeSuivi(Map<String, Object?> naissance) => !_archive(naissance) && naissance['vivant'] != false;

/// L'ÉTAT DES VACCINS d'un nouveau-né : la DERNIÈRE saisie du registre pour chaque vaccin l'emporte (ordre de saisie `saisieLe`, puis ordre de la liste) ; à défaut,
/// la case cochée à la naissance vaut « fait » (date de la naissance) ; sinon « à renseigner ».
List<MatVaccinNn> matEtatVaccinsNouveauNe(Map<String, Object?> naissance, Iterable<Map<String, Object?>> saisies, List<({String code, String libelle})> vaccins) {
  final id = _t(naissance['id']);
  final propres = [for (final s in saisies) if (!_archive(s) && _t(s['naissanceId']) == id) s];
  final indexees = [for (var i = 0; i < propres.length; i++) (i, propres[i])]
    ..sort((a, b) {
      final c = _t(a.$2['saisieLe']).compareTo(_t(b.$2['saisieLe']));
      return c != 0 ? c : a.$1.compareTo(b.$1);
    });
  final derniere = <String, Map<String, Object?>>{};
  for (final e in indexees) {
    derniere[_t(e.$2['vaccin'])] = e.$2;
  }
  final jourNaissance = _t(naissance['dateHeure']).length >= 10 ? _t(naissance['dateHeure']).substring(0, 10) : _t(naissance['dateHeure']);
  return [
    for (final v in vaccins)
      () {
        final s = derniere[v.code];
        if (s != null) {
          return MatVaccinNn(
              code: v.code, libelle: v.libelle, statut: _t(s['statut']), date: _t(s['date']), lot: _t(s['lot']), agent: _t(s['agent']), motif: _t(s['motif']), source: 'saisie');
        }
        if (naissance[v.code] == true) return MatVaccinNn(code: v.code, libelle: v.libelle, statut: matVaccinFait, date: jourNaissance, source: 'naissance');
        return MatVaccinNn(code: v.code, libelle: v.libelle, statut: matVaccinARenseigner);
      }()
  ];
}

/// Le refus d'une saisie de vaccination, ou `null`. Fait : date (pas dans le futur, pas avant la naissance) et lot ; non fait ou reporté : un motif.
RefusHosMat? matRefusSaisieVaccinNn({required String statut, required String date, required String lot, required String motif, required String jour, String naissance = ''}) {
  if (!const {matVaccinFait, matVaccinNonFait, matVaccinReporte}.contains(statut)) {
    return const RefusHosMat('VACCIN_STATUT_INCONNU', 'Le statut d’une vaccination est « fait », « non fait » ou « reporté ».', 'Choisir le statut.');
  }
  if (statut == matVaccinFait) {
    if (date.trim().isEmpty) return const RefusHosMat('VACCIN_DATE_REQUISE', 'Un vaccin fait porte sa date.', 'Saisir la date d’administration.');
    if (date.compareTo(jour) > 0) return const RefusHosMat('VACCIN_DATE_FUTURE', 'La date d’administration est dans le futur.', 'Corriger la date.');
    final n = naissance.length >= 10 ? naissance.substring(0, 10) : naissance;
    if (n.isNotEmpty && date.compareTo(n) < 0) return const RefusHosMat('VACCIN_AVANT_NAISSANCE', 'La date d’administration précède la naissance.', 'Corriger la date.');
    if (lot.trim().isEmpty) return const RefusHosMat('VACCIN_LOT_REQUIS', 'Un vaccin fait porte le numéro de lot du produit administré (traçabilité).', 'Saisir le numéro de lot.');
  } else if (motif.trim().isEmpty) {
    return RefusHosMat('VACCIN_MOTIF_REQUIS', 'Un vaccin ${statut == matVaccinReporte ? 'reporté' : 'non fait'} porte son motif.', 'Écrire le motif.');
  }
  return null;
}
