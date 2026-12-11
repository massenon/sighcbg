/// LES AIDES DE CALCUL DES SPÉCIALITÉS ET LA FACTURATION GROUPÉE DE LA MÉDECINE DU TRAVAIL (07/12/2026). Règles PURES (aucune horloge, aucune écriture), rejouées par
/// `test/spec_calculs_test.dart`.
///
/// Quel calcul paraît à quelle consultation : la fiche de la spécialité le DIT (`outils`, une donnée de la fiche), jamais le code d'un écran. Les scores ne reprennent que des
/// formules PUBLIQUES, standard et documentées :
///  * IPSS (score international des symptômes prostatiques) : somme des 7 items cotés de 0 à 5 (0 à 35) ; bandes 0-7 légers, 8-19 modérés, 20-35 sévères ;
///  * DAS28 (activité de la polyarthrite rhumatoïde, 28 articulations) : formules officielles VS et CRP ; seuils d'activité 2,6 / 3,2 / 5,1 ;
///  * la posologie au poids n'est qu'une AIDE DE CALCUL : la dose par kilo est SAISIE par le praticien (aucune dose n'est écrite ici), le résultat n'est jamais une prescription.
/// Les bornes de la réfraction (sphère, cylindre, axe) sont celles de l'usage optique (pas de 0,25 dioptrie, axe de 0 à 180°).
library;

import 'dart:math' as math;

import '../comptabilite/tiers_payeurs.dart' show tiersLignesFacturables;

typedef FicheCalc = Map<String, Object?>;

/// Un refus nommé : code, motif lisible, geste de correction.
typedef SpecRefusCalc = ({String code, String motif, String geste});

num? _num(Object? v) {
  if (v == null) return null;
  if (v is num) return v.isFinite ? v : null;
  final t = '$v'.trim().replaceAll(',', '.').replaceAll(RegExp(r'[\s  ]'), '');
  if (t.isEmpty) return null;
  return num.tryParse(t);
}

bool _entier(num x) => x == x.roundToDouble();
String _txt(Object? v) => v == null ? '' : '$v'.trim();
String _dec(num x, [int n = 2]) => x.toStringAsFixed(n).replaceAll('.', ',');

/// Les aides de calcul qu'une fiche de spécialité peut déclarer (`outils`) : identifiant → libellé. La fiche choisit, l'écran affiche.
const specCodesOutils = <String, String>{
  'refraction': 'Réfraction et ordonnance de lunettes',
  'posologie': 'Calcul de posologie au poids (aide)',
  'ipss': 'Score IPSS',
  'das28': 'Score DAS28',
  'suivi_metabolique': 'Suivi HbA1c et poids',
  'ecg': 'Tracé d’électrocardiogramme joint',
  'seances': 'Séances numérotées et pointage',
  'vaccination': 'Registre de vaccination',
  'bilan_travail': 'Audiogramme, spirométrie et vision',
  // Spécification Spécialités, Direction, 08/12/2026 : leurs questions viennent de l'outil (`specSectionsDesOutils`, spec_socle.dart), pas du modèle.
  'glasgow': 'Score de Glasgow',
  'force': 'Force musculaire (0 à 5), réflexes, sensibilité',
  'asa': 'Bilan préopératoire (classe ASA, consentement)',
  'eva': 'Douleur (EVA)',
  'accord_m9': 'Accord préalable de l’assurance (séances)',
  'acuite': 'Vision de près et écart pupillaire',
  'grossesse': 'Suivi de grossesse (terme, date prévue)',
  'croissance': 'Croissance de l’enfant (courbes de référence)',
};

/// Les outils déclarés par une fiche, dans l'ordre de la fiche, inconnus écartés.
List<String> specOutilsDe(Map<String, Object?> fiche) => [for (final o in (fiche['outils'] as List? ?? const [])) if (specCodesOutils.containsKey('$o')) '$o'];

// ---------------------------------------------------------------------------------------------------------------------------------------------
// IPSS
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Les codes des 7 items de l'IPSS dans les réponses du modèle (`ipss_1` à `ipss_7`).
const specItemsIpss = ['ipss_1', 'ipss_2', 'ipss_3', 'ipss_4', 'ipss_5', 'ipss_6', 'ipss_7'];

/// Le score IPSS : somme des 7 items (chacun entier de 0 à 5). Tant qu'un item manque, le score est NON CALCULABLE (refus nommé, jamais un zéro).
({int? score, String? severite, SpecRefusCalc? refus}) specIpss(Map<String, Object?> reponses) {
  var total = 0;
  for (var i = 0; i < specItemsIpss.length; i++) {
    final v = _num(reponses[specItemsIpss[i]]);
    if (v == null) {
      return (score: null, severite: null, refus: (code: 'IPSS_INCOMPLET', motif: 'L’item ${i + 1} de l’IPSS n’est pas coté : le score est non calculable.', geste: 'Coter les sept items de 0 à 5.'));
    }
    if (!_entier(v) || v < 0 || v > 5) {
      return (score: null, severite: null, refus: (code: 'IPSS_ITEM_INVALIDE', motif: 'L’item ${i + 1} de l’IPSS vaut « $v » : chaque item est un entier de 0 à 5.', geste: 'Corriger la cotation de l’item.'));
    }
    total += v.toInt();
  }
  return (score: total, severite: total <= 7 ? 'Symptômes légers' : (total <= 19 ? 'Symptômes modérés' : 'Symptômes sévères'), refus: null);
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// DAS28
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Le DAS28 : formule VS si la VS est saisie, sinon formule CRP. [nad] / [nag] : articulations douloureuses / gonflées (0 à 28), [egp] : appréciation globale du patient
/// (0 à 100 mm), [vs] en mm à la 1re heure (> 0), [crp] en mg/l (≥ 0).
///  * DAS28-VS  = 0,56·√NAD + 0,28·√NAG + 0,70·ln(VS) + 0,014·EGP
///  * DAS28-CRP = 0,56·√NAD + 0,28·√NAG + 0,36·ln(CRP + 1) + 0,014·EGP + 0,96
({double? score, String? formule, String? activite, SpecRefusCalc? refus}) specDas28({Object? nad, Object? nag, Object? egp, Object? vs, Object? crp}) {
  ({double? score, String? formule, String? activite, SpecRefusCalc? refus}) non(String code, String motif, String geste) =>
      (score: null, formule: null, activite: null, refus: (code: code, motif: motif, geste: geste));
  final d = _num(nad), g = _num(nag), e = _num(egp), v = _num(vs), c = _num(crp);
  if (d == null || g == null || e == null) return non('DAS28_INCOMPLET', 'Le DAS28 demande les articulations douloureuses, les articulations gonflées et l’appréciation globale du patient.', 'Saisir les trois valeurs.');
  if (!_entier(d) || d < 0 || d > 28) return non('DAS28_NAD_INVALIDE', 'Le nombre d’articulations douloureuses (« $d ») est un entier de 0 à 28.', 'Corriger le décompte.');
  if (!_entier(g) || g < 0 || g > 28) return non('DAS28_NAG_INVALIDE', 'Le nombre d’articulations gonflées (« $g ») est un entier de 0 à 28.', 'Corriger le décompte.');
  if (e < 0 || e > 100) return non('DAS28_EGP_INVALIDE', 'L’appréciation globale du patient (« $e ») se cote de 0 à 100 mm.', 'Corriger la cotation.');
  double s;
  String formule;
  if (v != null) {
    if (v <= 0) return non('DAS28_VS_INVALIDE', 'La vitesse de sédimentation (« $v ») doit être strictement positive.', 'Corriger la VS, ou saisir la CRP.');
    s = 0.56 * math.sqrt(d) + 0.28 * math.sqrt(g) + 0.70 * math.log(v) + 0.014 * e;
    formule = 'DAS28-VS';
  } else if (c != null) {
    if (c < 0) return non('DAS28_CRP_INVALIDE', 'La CRP (« $c ») ne peut pas être négative.', 'Corriger la CRP.');
    s = 0.56 * math.sqrt(d) + 0.28 * math.sqrt(g) + 0.36 * math.log(c + 1) + 0.014 * e + 0.96;
    formule = 'DAS28-CRP';
  } else {
    return non('DAS28_SANS_MARQUEUR', 'Le DAS28 demande la VS ou la CRP : sans l’une ou l’autre il est non calculable.', 'Saisir la VS (mm) ou la CRP (mg/l).');
  }
  final arrondi = (s * 100).round() / 100;
  final activite = arrondi < 2.6 ? 'Rémission' : (arrondi <= 3.2 ? 'Activité faible' : (arrondi <= 5.1 ? 'Activité modérée' : 'Activité élevée'));
  return (score: arrondi, formule: formule, activite: activite, refus: null);
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Posologie au poids — une AIDE, jamais une prescription
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Le texte qui accompagne TOUJOURS le résultat de l'aide : la prescription reste un geste du praticien.
const specAvertissementPosologie = 'Aide de calcul : la dose par kilo est saisie par le praticien ; le résultat n’est pas une prescription et ne s’écrit sur aucune ordonnance.';

/// La dose au poids : [poidsKg] × [mgParKg], répartie en [prises] (facultatif), plafonnée à [doseMaxMg] si le praticien la saisit (le plafond est DIT, jamais appliqué en silence).
({double? doseMg, double? parPriseMg, bool plafonnee, SpecRefusCalc? refus}) specPosologie({Object? poidsKg, Object? mgParKg, Object? prises, Object? doseMaxMg}) {
  ({double? doseMg, double? parPriseMg, bool plafonnee, SpecRefusCalc? refus}) non(String code, String motif, String geste) =>
      (doseMg: null, parPriseMg: null, plafonnee: false, refus: (code: code, motif: motif, geste: geste));
  final p = _num(poidsKg), k = _num(mgParKg), n = _num(prises), mx = _num(doseMaxMg);
  if (p == null || p <= 0 || p > 400) return non('POSOLOGIE_POIDS_INVALIDE', 'Le poids (« ${_txt(poidsKg)} ») est un nombre de kilos strictement positif.', 'Saisir le poids de l’enfant.');
  if (k == null || k <= 0) return non('POSOLOGIE_DOSE_ABSENTE', 'La dose par kilo n’est pas saisie : aucune dose n’est proposée par le logiciel.', 'Saisir la dose par kilo retenue par le praticien.');
  if (n != null && (!_entier(n) || n < 1)) return non('POSOLOGIE_PRISES_INVALIDES', 'Le nombre de prises (« $n ») est un entier d’au moins 1.', 'Corriger le nombre de prises.');
  if (mx != null && mx <= 0) return non('POSOLOGIE_PLAFOND_INVALIDE', 'La dose maximale (« $mx ») doit être strictement positive.', 'Corriger ou vider la dose maximale.');
  var dose = (p * k).toDouble();
  var plafond = false;
  if (mx != null && dose > mx) {
    dose = mx.toDouble();
    plafond = true;
  }
  final arr = (dose * 100).round() / 100;
  return (doseMg: arr, parPriseMg: n == null ? null : ((arr / n) * 100).round() / 100, plafonnee: plafond, refus: null);
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Réfraction
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Les codes de réfraction dans les réponses du modèle (œil droit, œil gauche, addition).
const specChampsRefraction = ['sph_od', 'cyl_od', 'axe_od', 'sph_og', 'cyl_og', 'axe_og', 'addition'];

bool _quart(num x) => ((x * 4) - (x * 4).round()).abs() < 1e-9;

/// Le refus nommé d'une réfraction, ou null. Sphère de -30 à +30, cylindre de -10 à +10, par pas de 0,25 ; axe entier de 0 à 180, exigé quand le cylindre n'est pas nul ;
/// addition de 0 à 4 par pas de 0,25. Une réfraction vide n'est pas refusée (la question est facultative).
SpecRefusCalc? specRefusRefraction(Map<String, Object?> reponses) {
  for (final oeil in const [('od', 'œil droit'), ('og', 'œil gauche')]) {
    final s = _num(reponses['sph_${oeil.$1}']), c = _num(reponses['cyl_${oeil.$1}']), a = _num(reponses['axe_${oeil.$1}']);
    if (s != null && (s < -30 || s > 30 || !_quart(s))) {
      return (code: 'REFRACTION_SPHERE_INVALIDE', motif: 'La sphère de l’${oeil.$2} (« $s ») va de -30 à +30 dioptries, par pas de 0,25.', geste: 'Corriger la sphère.');
    }
    if (c != null && (c < -10 || c > 10 || !_quart(c))) {
      return (code: 'REFRACTION_CYLINDRE_INVALIDE', motif: 'Le cylindre de l’${oeil.$2} (« $c ») va de -10 à +10 dioptries, par pas de 0,25.', geste: 'Corriger le cylindre.');
    }
    if (a != null && (!_entier(a) || a < 0 || a > 180)) {
      return (code: 'REFRACTION_AXE_INVALIDE', motif: 'L’axe de l’${oeil.$2} (« $a ») est un entier de 0 à 180 degrés.', geste: 'Corriger l’axe.');
    }
    if (c != null && c != 0 && a == null) {
      return (code: 'REFRACTION_AXE_ABSENT', motif: 'Le cylindre de l’${oeil.$2} n’est pas nul : son axe est obligatoire.', geste: 'Saisir l’axe du cylindre.');
    }
  }
  final ad = _num(reponses['addition']);
  if (ad != null && (ad < 0 || ad > 4 || !_quart(ad))) {
    return (code: 'REFRACTION_ADDITION_INVALIDE', motif: 'L’addition (« $ad ») va de 0 à 4 dioptries, par pas de 0,25.', geste: 'Corriger l’addition.');
  }
  return null;
}

String _signe(num x) => '${x > 0 ? '+' : (x < 0 ? '−' : '')}${_dec(x.abs())}';

/// La formule d'un verre telle qu'elle s'imprime : « +1,25 (−0,50 à 90°) » ; « — » sans sphère ni cylindre.
String specFormuleVerre(Object? sphere, Object? cylindre, Object? axe) {
  final s = _num(sphere), c = _num(cylindre), a = _num(axe);
  if (s == null && (c == null || c == 0)) return '—';
  final base = s == null || s == 0 ? 'Plan' : _signe(s);
  return c == null || c == 0 ? base : '$base (${_signe(c)} à ${a?.toInt() ?? '?'}°)';
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Séances (kinésithérapie, orthophonie) : numérotation, pointage, alerte, renouvellement
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// L'état d'une série de séances d'un patient dans une spécialité.
class SpecEtatSeances {
  const SpecEtatSeances({required this.faites, required this.prescrites, required this.numeroSuivant, required this.statut, required this.alerte, this.serieId});

  /// Séances déjà pointées dans la série en cours.
  final int faites;

  /// Séances prescrites par la série en cours ; `null` : aucune prescription (non calculable, pas zéro).
  final int? prescrites;
  final int numeroSuivant;

  /// `sans_prescription` · `en_cours` · `a_renouveler` (séances épuisées).
  final String statut;

  /// Vrai quand le seuil d'alerte est atteint (renouvellement à demander).
  final bool alerte;

  /// La consultation qui ouvre la série (le bilan ou le renouvellement).
  final Object? serieId;
  int? get restantes => prescrites == null ? null : (prescrites! - faites < 0 ? 0 : prescrites! - faites);
}

String specLibelleStatutSeances(String s) => switch (s) {
      'en_cours' => 'En cours',
      'a_renouveler' => 'Séances épuisées — à renouveler',
      _ => 'Sans prescription de séances',
    };

/// L'état de la série EN COURS : la dernière consultation de ce patient dans cette spécialité qui porte un nombre de séances prévues (`seances_prevues`) ouvre la série ;
/// elle et les suivantes sont les séances faites. [alerteAvant] : le paramètre de la fiche (`seancesAlerteAvant`) — l'alerte se lève quand il reste ce nombre de séances ou moins
/// (vide : l'alerte se lève à l'épuisement).
SpecEtatSeances specEtatSeances(Iterable<FicheCalc> consultations, {required String patientCode, required String specialite, int? alerteAvant}) {
  final siennes = [
    for (final c in consultations)
      if (c['statut'] != 'archive' && c['patientCode'] == patientCode && (c['specialite'] == specialite) && c['statut'] == 'terminee') c
  ]..sort((a, b) => _txt(a['date']).compareTo(_txt(b['date'])));
  var debut = -1;
  int? prescrites;
  for (var i = siennes.length - 1; i >= 0; i--) {
    final p = _num(((siennes[i]['reponses'] as Map?) ?? const {})['seances_prevues']);
    if (p != null && p > 0) {
      debut = i;
      prescrites = p.toInt();
      break;
    }
  }
  if (debut < 0) {
    return SpecEtatSeances(faites: siennes.length, prescrites: null, numeroSuivant: siennes.length + 1, statut: 'sans_prescription', alerte: false);
  }
  final faites = siennes.length - debut;
  final epuisees = faites >= prescrites!;
  final seuil = alerteAvant == null || alerteAvant < 0 ? 0 : alerteAvant;
  return SpecEtatSeances(
      faites: faites,
      prescrites: prescrites,
      numeroSuivant: faites + 1,
      statut: epuisees ? 'a_renouveler' : 'en_cours',
      alerte: prescrites - faites <= seuil,
      serieId: siennes[debut]['id']);
}

/// Le refus de pointer une séance au-delà de la prescription, ou null : la série épuisée se RENOUVELLE (nouvelle prescription de séances), elle ne se prolonge pas en silence.
SpecRefusCalc? specRefusPointage(SpecEtatSeances e, {Object? nouvellesPrevues}) {
  final n = _num(nouvellesPrevues);
  if (n != null && n > 0) return null; // la consultation ouvre une nouvelle série (bilan ou renouvellement)
  if (e.statut == 'a_renouveler') {
    return (
      code: 'SEANCES_EPUISEES',
      motif: 'Les ${e.prescrites} séances prescrites sont toutes pointées.',
      geste: 'Demander le renouvellement (prise en charge de l’assurance s’il y a lieu), puis saisir le nombre de séances prévues de la nouvelle série.'
    );
  }
  return null;
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Vaccination : rappel
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Le statut du rappel d'une vaccination : `sans_rappel` · `a_jour` · `proche` (dans [delaiAlerteJours], paramètre de la fiche `rappelAlerteJours` ; vide : jamais
/// « proche », aucun délai n'est inventé) · `en_retard`.
String specStatutRappel(Object? dateRappel, String aujourdhui, {int? delaiAlerteJours}) {
  final r = _txt(dateRappel);
  if (r.length < 10) return 'sans_rappel';
  final d = DateTime.tryParse(r.substring(0, 10)), a = DateTime.tryParse(aujourdhui.length >= 10 ? aujourdhui.substring(0, 10) : aujourdhui);
  if (d == null || a == null) return 'sans_rappel';
  final ecart = d.difference(a).inDays;
  if (ecart < 0) return 'en_retard';
  return delaiAlerteJours != null && ecart <= delaiAlerteJours ? 'proche' : 'a_jour';
}

String specLibelleRappel(String s) => switch (s) {
      'a_jour' => 'À jour',
      'proche' => 'Rappel proche',
      'en_retard' => 'Rappel en retard',
      _ => 'Sans rappel',
    };

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Filtres des écrans de spécialité
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Le statut de facturation d'une consultation de spécialité : `facturee` (pièce de caisse), `externe` (prestataire externe sans pièce), `sans_piece`.
String specStatutConsultation(FicheCalc c) {
  if (_txt(c['factureTiersId']).isNotEmpty) return 'facturee_tiers';
  if (_txt(c['factureId']).isNotEmpty) return 'facturee';
  return 'sans_piece';
}

const specStatutsConsultation = <String, String>{
  'facturee': 'Facturée (caisse)',
  'facturee_tiers': 'Facturée à un tiers',
  'sans_piece': 'Sans pièce de caisse',
};

/// Le filtre avancé : période (jours ISO inclus, vides = ouverts), patient (code), praticien (identifiant `medecinId` OU nom, pour les fiches écrites avant l'identifiant), statut.
List<FicheCalc> specFiltrer(Iterable<FicheCalc> lignes, {String? du, String? au, String? patientCode, String? praticien, String? statut}) {
  bool ok(FicheCalc c) {
    final j = _txt(c['date']).length >= 10 ? _txt(c['date']).substring(0, 10) : _txt(c['date']);
    if (_txt(du).isNotEmpty && j.compareTo(_txt(du)) < 0) return false;
    if (_txt(au).isNotEmpty && j.compareTo(_txt(au)) > 0) return false;
    if (_txt(patientCode).isNotEmpty && c['patientCode'] != patientCode) return false;
    if (_txt(praticien).isNotEmpty && _txt(c['medecinId']) != praticien && _txt(c['medecin']) != praticien) return false;
    if (_txt(statut).isNotEmpty && specStatutConsultation(c) != statut) return false;
    return true;
  }

  return [for (final c in lignes) if (ok(c)) c];
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Médecine du travail : campagne, statut de la visite, facture groupée à l'entreprise (INT-FIN-02)
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Le statut d'une visite : `planifiee` (rendez-vous), `realisee`, `facturee_entreprise` (portée sur une facture à un tiers).
String mdtStatutVisite(FicheCalc v) {
  if (_txt(v['factureTiersId']).isNotEmpty) return 'facturee_entreprise';
  return v['statut'] == 'terminee' ? 'realisee' : 'planifiee';
}

const mdtStatutsVisite = <String, String>{
  'planifiee': 'Planifiée',
  'realisee': 'Réalisée',
  'facturee_entreprise': 'Facturée à l’entreprise',
};

/// LA CAMPAGNE d'une entreprise : un rendez-vous par salarié, sauf pour celui qui a DÉJÀ une visite planifiée dans cette campagne ou à venir (jamais deux rendez-vous).
/// Rend les salariés à planifier et ceux qui sont écartés, avec leur motif.
({List<FicheCalc> aPlanifier, List<({FicheCalc salarie, String motif})> ecartes}) mdtPlanCampagne(
    {required Iterable<FicheCalc> salaries, required Iterable<FicheCalc> visites, required String jour}) {
  final dejaPlanifies = <String>{
    for (final v in visites)
      if (v['statut'] != 'archive' && v['statut'] != 'terminee' && _txt(v['date']).compareTo(jour) >= 0) _txt(v['patientCode'])
  };
  final a = <FicheCalc>[];
  final e = <({FicheCalc salarie, String motif})>[];
  for (final s in salaries) {
    if (s['statut'] == 'archive') continue;
    if (dejaPlanifies.contains(_txt(s['code']))) {
      e.add((salarie: s, motif: 'Une visite est déjà planifiée pour ce salarié.'));
    } else {
      a.add(s);
    }
  }
  return (aPlanifier: a, ecartes: e);
}

/// LES LIGNES DE LA FACTURE GROUPÉE à l'entreprise (INT-FIN-02) : pour chaque visite RÉALISÉE de l'entreprise (de la campagne si [campagneId]), les lignes de sa pièce de caisse
/// qui restent facturables à un tiers (`tiersLignesFacturables` : la part déjà prise par un tiers, encaissée ou sans prix n'est jamais reprise). Une visite déjà portée sur une
/// facture à un tiers est ÉCARTÉE (jamais facturer deux fois) ; une visite sans pièce de caisse (prix à valider) aussi, avec son motif.
({List<FicheCalc> demandees, List<({String visiteId, String motif})> ecartees}) mdtLignesFactureGroupee({
  required Iterable<FicheCalc> visites,
  required String entrepriseId,
  String? campagneId,
  required FicheCalc? Function(Object? factureId) facture,
  required Iterable<FicheCalc> piecesTiers,
}) {
  final demandees = <FicheCalc>[];
  final ecartees = <({String visiteId, String motif})>[];
  for (final v in visites) {
    if (v['statut'] != 'terminee' || v['entrepriseId'] != entrepriseId) continue;
    if (_txt(campagneId).isNotEmpty && v['campagneId'] != campagneId) continue;
    final id = _txt(v['id']);
    if (mdtStatutVisite(v) == 'facturee_entreprise') {
      ecartees.add((visiteId: id, motif: 'Déjà portée sur la facture à un tiers ${_txt(v['factureTiersNumero']).isEmpty ? _txt(v['factureTiersId']) : _txt(v['factureTiersNumero'])}.'));
      continue;
    }
    if (_txt(v['factureId']).isEmpty) {
      ecartees.add((visiteId: id, motif: 'Aucune pièce de caisse : le prix de la visite est à valider (« Tarifs et prix »).'));
      continue;
    }
    final lf = tiersLignesFacturables(facture(v['factureId']), piecesTiers);
    if (!lf.ok) {
      ecartees.add((visiteId: id, motif: '${lf.refus!.code} — ${lf.refus!.motif}'));
      continue;
    }
    var prises = 0;
    for (final l in (lf.donnees!['lignes'] as List).cast<Map<String, Object?>>()) {
      final dispo = l['disponible'];
      if (dispo is int && dispo > 0) {
        demandees.add({'factureId': v['factureId'], 'ligneId': l['ligneId'], 'montant': dispo, 'visiteId': id});
        prises++;
      }
    }
    if (prises == 0) ecartees.add((visiteId: id, motif: 'Plus rien de facturable : la pièce est encaissée, déjà prise par un tiers, ou sans prix.'));
  }
  return (demandees: demandees, ecartees: ecartees);
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Import CSV des salariés
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Les colonnes reconnues de l'import (en-tête, sans accent ni casse) ; `nom` est obligatoire.
const mdtColonnesCsv = ['nom', 'prenom', 'matricule', 'poste', 'sexe', 'date_naissance', 'telephone'];

String _cle(String s) => s
    .trim()
    .toLowerCase()
    .replaceAll(RegExp('[éèêë]'), 'e')
    .replaceAll(RegExp('[àâ]'), 'a')
    .replaceAll(RegExp('[îï]'), 'i')
    .replaceAll(RegExp('[ôö]'), 'o')
    .replaceAll(RegExp('[ùûü]'), 'u')
    .replaceAll('ç', 'c')
    .replaceAll(RegExp(r'[\s-]+'), '_');

/// Lit un CSV de salariés (séparateur « ; » ou « , », première ligne = en-tête). Rend les lignes lisibles et les lignes refusées (numéro de ligne, motif) ; le refus global
/// (en-tête sans colonne « nom ») est nommé.
({List<FicheCalc> salaries, List<({int ligne, String motif})> rejets, SpecRefusCalc? refus}) mdtLireCsvSalaries(String texte) {
  final lignes = texte.replaceAll('\r\n', '\n').replaceAll('\r', '\n').split('\n').where((l) => l.trim().isNotEmpty).toList();
  if (lignes.isEmpty) return (salaries: const [], rejets: const [], refus: (code: 'CSV_VIDE', motif: 'Le fichier ne contient aucune ligne.', geste: 'Choisir le fichier des salariés.'));
  final sep = lignes.first.contains(';') ? ';' : ',';
  final entete = [for (final x in lignes.first.split(sep)) _cle(x)];
  if (!entete.contains('nom')) {
    return (salaries: const [], rejets: const [], refus: (code: 'CSV_SANS_NOM', motif: 'La première ligne doit nommer les colonnes, dont « nom ».', geste: 'Colonnes reconnues : ${mdtColonnesCsv.join(', ')}.'));
  }
  final out = <FicheCalc>[];
  final rejets = <({int ligne, String motif})>[];
  final vus = <String>{};
  for (var i = 1; i < lignes.length; i++) {
    final cols = lignes[i].split(sep);
    final f = <String, Object?>{};
    for (var j = 0; j < entete.length && j < cols.length; j++) {
      if (mdtColonnesCsv.contains(entete[j])) f[entete[j]] = cols[j].trim();
    }
    if (_txt(f['nom']).isEmpty) {
      rejets.add((ligne: i + 1, motif: 'Nom absent.'));
      continue;
    }
    final cle = _txt(f['matricule']).isNotEmpty ? 'm:${_txt(f['matricule'])}' : 'n:${_cle('${f['nom']} ${f['prenom'] ?? ''}')}';
    if (!vus.add(cle)) {
      rejets.add((ligne: i + 1, motif: 'Salarié répété dans le fichier.'));
      continue;
    }
    out.add(f);
  }
  return (salaries: out, rejets: rejets, refus: null);
}
