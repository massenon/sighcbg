/// LE SOCLE COMMUN DES POSTES DE SPÉCIALITÉ ET LEURS OUTILS CLINIQUES (Spécification Spécialités, Direction, 08/12/2026). Règles PURES (aucune horloge, aucune écriture),
/// rejouées par `test/spec_socle_test.dart` sur les vecteurs `test/vecteurs/spec_socle.json`.
///
/// Ce que ce fichier apporte, sans nommer aucune spécialité (c'est la fiche qui DÉCLARE ses outils, une donnée) :
///  * les QUESTIONS qu'un outil apporte au formulaire ([specModeleEffectif]) : cocher un outil dans la fiche suffit à faire paraître ses questions, sans retoucher le modèle
///    (les fiches déjà installées gagnent l'outil par « Modifier la fiche ») ; une question déjà au modèle n'est jamais dupliquée ;
///  * les SCORES standard, selon leur définition publiée : Glasgow (échelle du module Hospitalisation, `hosGlasgow`, une seule source), classe ASA (échelle du bloc,
///    `blocAsa`), échelle de force musculaire MRC (0 à 5), EVA (0 à 10), terme et date prévue d'accouchement (durée de référence : paramètre de la fiche, à valider par le
///    médecin). Un score incomplet est « non calculable », jamais zéro ;
///  * le COMPTE RENDU verrouillé après validation (refus nommé `CR_VERROUILLE`) ;
///  * le BLOCAGE de l'aide de posologie quand le médicament correspond à une allergie du dossier (le contrôle d'allergie de la prescription, `patControleAllergie`) ;
///  * les SÉANCES sous accord préalable de l'assurance (quota, alerte, renouvellement) ;
///  * la SYNTHÈSE D'ACTIVITÉ COMPARÉE du référentiel (période et période précédente de même longueur).
///
/// Aucune dose, aucun seuil biologique, aucune table de croissance n'est écrit ici : ce qui n'a pas de source se dit « à valider » ou « à fournir ».
library;

import '../hospitalisation/bloc_regles.dart' show blocAsa;
import '../hospitalisation/hos_passerelles.dart' show hosAlerteGlasgow, hosDocumentVerrouille;
import '../hospitalisation/hos_regles.dart' show hosGlasgow;
import '../patients/pat_allergies.dart' show patControleAllergie;
import 'spec_calculs.dart' show FicheCalc, SpecRefusCalc, SpecEtatSeances, specEtatSeances, specOutilsDe;
import 'spec_donnees.dart'
    show specSectionsDesOutils, specLibellesForceMrc, specCaracteresIntervention, specBandesEva, specMentionSeuilPropose, specSeuilsProposes, specTablesReference;
import 'spec_moteur.dart' show specQuestionsPlates, specDeLaConsultation;

num? _num(Object? v) {
  if (v == null) return null;
  if (v is num) return v.isFinite ? v : null;
  final t = '$v'.trim().replaceAll(',', '.').replaceAll(RegExp(r'[\s  ]'), '');
  if (t.isEmpty) return null;
  return num.tryParse(t);
}

bool _entier(num x) => x == x.roundToDouble();
String _txt(Object? v) => v == null ? '' : '$v'.trim();
List<Map<String, Object?>> _liste(Object? v) => [for (final x in (v as List? ?? const [])) (x as Map).cast<String, Object?>()];

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Les questions apportées par les outils
// ---------------------------------------------------------------------------------------------------------------------------------------------

// Les SECTIONS apportées par chaque outil sont des DONNÉES semées avec les fiches (`specSectionsDesOutils`, spec_donnees.dart).

/// LE MODÈLE EFFECTIF d'une fiche : son modèle, complété des sections de ses outils (dans l'ordre de la fiche), sans jamais répéter une question déjà présente (même code).
/// C'est lui que le formulaire, la séparation des réponses, les bornes et la lecture des réponses utilisent.
Map<String, Object?> specModeleEffectif(FicheCalc fiche) {
  final m = (fiche['modele'] as Map?)?.cast<String, Object?>() ?? const <String, Object?>{};
  final codes = {for (final q in specQuestionsPlates(m)) '${q['code']}'};
  final sections = [..._liste(m['sections'])];
  final apports = specSectionsDesOutils();
  for (final o in specOutilsDe(fiche)) {
    final s = apports[o];
    if (s == null) continue;
    final champs = [for (final q in _liste(s['champs'])) if (codes.add('${q['code']}')) q];
    if (champs.isNotEmpty) sections.add({'titre': s['titre'], 'champs': champs});
  }
  return {...m, 'sections': sections};
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Scores standard
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Les codes des trois axes de Glasgow dans les réponses (yeux, verbal, moteur), dans l'ordre de `hosGlasgow`.
const specAxesGlasgow = ['glasgow_y', 'glasgow_v', 'glasgow_m'];

/// LE SCORE DE GLASGOW : somme des trois axes (3 à 15), chaque axe borné par l'échelle (`hosGlasgow`) ; niveau lu de `hosAlerteGlasgow`. Un axe manquant : non calculable.
({int? score, String? niveau, SpecRefusCalc? refus}) specGlasgow(Map<String, Object?> reponses) {
  var total = 0;
  for (var i = 0; i < specAxesGlasgow.length; i++) {
    final v = _num(reponses[specAxesGlasgow[i]]);
    final points = [for (final it in hosGlasgow[i].$2) it.$2];
    if (v == null) {
      return (score: null, niveau: null, refus: (code: 'GLASGOW_INCOMPLET', motif: '« ${hosGlasgow[i].$1} » n’est pas cotée : le score est non calculable.', geste: 'Coter les trois axes.'));
    }
    if (!_entier(v) || !points.contains(v.toInt())) {
      return (
        score: null,
        niveau: null,
        refus: (code: 'GLASGOW_AXE_INVALIDE', motif: '« ${hosGlasgow[i].$1} » vaut « $v » : cet axe se cote de ${points.reduce((a, b) => a < b ? a : b)} à ${points.reduce((a, b) => a > b ? a : b)}.', geste: 'Corriger la cotation de l’axe.')
      );
    }
    total += v.toInt();
  }
  return (score: total, niveau: hosAlerteGlasgow(total).libelle, refus: null);
}

/// LA CLASSE ASA d'une réponse (le libellé de `blocAsa`, ou son code « I » à « V ») ; le suffixe « E » (urgence) s'ajoute quand l'intervention est une urgence.
({String? classe, String? libelle, SpecRefusCalc? refus}) specAsa(Object? valeur, {Object? urgence}) {
  final t = _txt(valeur);
  if (t.isEmpty) return (classe: null, libelle: null, refus: (code: 'ASA_ABSENTE', motif: 'La classe ASA n’est pas portée.', geste: 'Choisir la classe ASA du patient.'));
  final o = blocAsa.where((x) => x.label == t || x.id == t.toUpperCase() || 'ASA ${x.id}' == t.toUpperCase()).firstOrNull;
  if (o == null) return (classe: null, libelle: null, refus: (code: 'ASA_INVALIDE', motif: '« $t » n’est pas une classe ASA de l’échelle du bloc.', geste: 'Choisir une classe de I à V.'));
  // Le caractère « urgence » est la seconde valeur de la liste semée (`specCaracteresIntervention`) : aucun libellé écrit ici.
  final e = _txt(urgence) == specCaracteresIntervention.last;
  return (classe: '${o.id}${e ? 'E' : ''}', libelle: '${o.label}${e ? ' — urgence (E)' : ''}', refus: null);
}

/// L'ÉCHELLE DE FORCE MUSCULAIRE (Medical Research Council) : la cote et son libellé publié (`specLibellesForceMrc`, spec_donnees.dart) ; la borne haute est lue de l'échelle.
({int? cote, String? libelle, SpecRefusCalc? refus}) specForceMrc(Object? valeur) {
  final v = _num(valeur);
  if (v == null) return (cote: null, libelle: null, refus: (code: 'FORCE_ABSENTE', motif: 'La force n’est pas cotée.', geste: 'Coter de 0 à 5.'));
  final haut = specLibellesForceMrc.length - 1;
  if (!_entier(v) || v < 0 || v > haut) return (cote: null, libelle: null, refus: (code: 'FORCE_INVALIDE', motif: 'La force vaut « $v » : l’échelle va de 0 à $haut, par entiers.', geste: 'Corriger la cotation.'));
  return (cote: v.toInt(), libelle: specLibellesForceMrc[v.toInt()], refus: null);
}

/// L'EVA : une valeur de 0 à 10 et son INTERPRÉTATION, lue des bandes semées (`specBandesEva`, spec_donnees.dart).
({num? valeur, String? interpretation, SpecRefusCalc? refus}) specEva(Object? valeur) {
  final v = _num(valeur);
  if (v == null) return (valeur: null, interpretation: null, refus: (code: 'EVA_ABSENTE', motif: 'La douleur n’est pas cotée.', geste: 'Coter l’EVA de 0 à 10.'));
  if (v < 0 || v > 10) return (valeur: null, interpretation: null, refus: (code: 'EVA_INVALIDE', motif: 'L’EVA vaut « $v » : elle va de 0 à 10.', geste: 'Corriger la cotation.'));
  return (valeur: v, interpretation: [for (final b in specBandesEva) if (v >= b.$1) b.$2].last, refus: null);
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Seuils proposés (PSA, HbA1c, PIO) et tables de référence non embarquées (garde-fous de la Direction, 08/12/2026)
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// La lecture d'une valeur contre son SEUIL PROPOSÉ : le seuil (celui réglé à la fiche, `seuils`, sinon le seuil semé), le dépassement, et la MENTION qui l'accompagne
/// toujours (« proposé, à valider par le médecin »). `null` : la question n'a pas de seuil, ou la valeur n'est pas un nombre.
({num seuil, String unite, String libelle, bool depasse, String mention})? specLectureSeuil(String code, Object? valeur, {FicheCalc fiche = const {}}) {
  final p = specSeuilsProposes[code];
  final v = _num(valeur);
  if (p == null || v == null) return null;
  final regle = _num(((fiche['seuils'] as Map?) ?? const {})[code]);
  return (seuil: regle ?? p.seuil, unite: p.unite, libelle: p.libelle, depasse: v > (regle ?? p.seuil), mention: specMentionSeuilPropose);
}

/// Le texte d'une table de référence : « à fournir » tant qu'elle n'est pas embarquée (jamais une donnée inventée).
String specEtatTableReference(String code) {
  final t = specTablesReference[code];
  if (t == null) return 'table inconnue';
  return t.embarquee ? '${t.libelle} : chargée' : '${t.libelle} : à fournir (non embarquée)';
}

String _iso(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

DateTime? _jourDe(Object? v) {
  final t = _txt(v);
  if (t.length < 10) return null;
  final d = DateTime.tryParse(t.substring(0, 10));
  return d == null ? null : DateTime.utc(d.year, d.month, d.day);
}

/// LE TERME en semaines d'aménorrhée au [jour] et LA DATE PRÉVUE D'ACCOUCHEMENT : DDR + [joursReference], la durée de référence étant un PARAMÈTRE de la fiche de la
/// spécialité (`dpaJours`, vide par défaut : aucune durée n'est écrite ici). Règle de Naegele ou usage de la clinique : à valider par le médecin, dit à l'écran. Sans durée
/// réglée, le terme se calcule et la date prévue est « non calculée » (refus nommé `DUREE_REFERENCE_NON_REGLEE`).
({String? dpa, int? semaines, int? jours, SpecRefusCalc? refus}) specTermeGrossesse(Object? ddr, {required String jour, int? joursReference}) {
  final d = _jourDe(ddr);
  if (d == null) return (dpa: null, semaines: null, jours: null, refus: (code: 'DDR_ABSENTE', motif: 'La date des dernières règles n’est pas portée : terme et date prévue non calculables.', geste: 'Saisir la date des dernières règles.'));
  final j = _jourDe(jour);
  if (j == null || j.isBefore(d)) {
    return (dpa: null, semaines: null, jours: null, refus: (code: 'DDR_FUTURE', motif: 'La date des dernières règles est postérieure au jour de la consultation.', geste: 'Corriger la date des dernières règles.'));
  }
  final ecart = j.difference(d).inDays;
  final semaine = DateTime.daysPerWeek;
  if (joursReference == null || joursReference <= 0) {
    return (
      dpa: null,
      semaines: ecart ~/ semaine,
      jours: ecart % semaine,
      refus: (code: 'DUREE_REFERENCE_NON_REGLEE', motif: 'La durée de référence de la grossesse n’est pas réglée à la fiche : date prévue non calculée.', geste: 'Régler la durée de référence à la fiche de la spécialité (à valider par le médecin).')
    );
  }
  return (dpa: _iso(d.add(Duration(days: joursReference))), semaines: ecart ~/ semaine, jours: ecart % semaine, refus: null);
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Le compte rendu : verrouillé après validation
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Validé = VERROUILLÉ, lu par la règle commune des documents validés (`hosDocumentVerrouille` : mêmes champs `verrouille`, `valideLe`, `validePar` que les comptes rendus
/// du bloc) : une seule lecture du verrou.
bool specCrValide(FicheCalc c) => hosDocumentVerrouille(c);

/// Le refus de modifier un compte rendu VALIDÉ : il ne se réécrit plus (une pièce émise ne se réécrit jamais).
SpecRefusCalc? specRefusModificationCr(FicheCalc c) => specCrValide(c)
    ? (
        code: 'CR_VERROUILLE',
        motif: 'Le compte rendu a été validé${_txt(c['validePar']).isEmpty ? '' : ' par ${c['validePar']}'} : il est verrouillé.',
        geste: 'Consigner le complément dans une nouvelle consultation : le compte rendu validé ne se réécrit pas.'
      )
    : null;

/// Le refus de valider : déjà validé, ou sans conclusion (diagnostic).
SpecRefusCalc? specRefusValidationCr(FicheCalc c) {
  if (specCrValide(c)) return specRefusModificationCr(c);
  if (_txt(c['diagnostic']).isEmpty) return (code: 'CR_SANS_CONCLUSION', motif: 'Le compte rendu ne porte aucun diagnostic.', geste: 'Rédiger le diagnostic avant de valider.');
  return null;
}

/// Ce que la validation écrit sur la consultation (qui, quand).
Map<String, Object?> specValidationCr({required String auteur, required DateTime maintenant}) =>
    {'verrouille': true, 'valideLe': maintenant.toUtc().toIso8601String(), 'validePar': auteur};

/// Le statut du compte rendu : `valide` ou `a_valider`.
String specStatutCr(FicheCalc c) => specCrValide(c) ? 'valide' : 'a_valider';
const specStatutsCr = <String, String>{'a_valider': 'Compte rendu à valider', 'valide': 'Compte rendu validé'};

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Pédiatrie sécurisée : l'aide de posologie bloquée par une allergie du dossier
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Le BLOCAGE de l'aide de posologie : le médicament considéré (`poso_produit`) correspond à une allergie du dossier du patient. Le contrôle est celui de la prescription.
SpecRefusCalc? specRefusPosologieAllergie(FicheCalc? patient, Map<String, Object?> reponses) {
  final produit = _txt(reponses['poso_produit']);
  if (produit.isEmpty) return null;
  final a = patControleAllergie(patient, {'designation': produit});
  if (a == null) return null;
  return (code: a.code, motif: a.motif, geste: 'Aide de calcul bloquée : choisir un autre médicament. La levée d’une alerte d’allergie se fait à l’ordonnance, par le prescripteur, avec un motif.');
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Rééducation par séances sous accord préalable de l'assurance
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Le suivi d'une série de séances : l'état des séances ([SpecEtatSeances]), l'accord préalable de l'assurance (séances accordées, référence), le compteur qui décroît et
/// le statut de la série.
class SpecSuiviSeances {
  const SpecSuiviSeances({required this.etat, required this.statut, this.accordees, this.accordReference, this.demande});
  final SpecEtatSeances etat;

  /// `sans_prescription` · `bilan_initial` · `en_cours` · `a_renouveler` · `cloture`.
  final String statut;

  /// Séances accordées par l'assurance pour la série (null : pas d'accord saisi, non calculable).
  final int? accordees;
  final String? accordReference;

  /// La demande de renouvellement déjà faite pour la série (null : aucune).
  final Map<String, Object?>? demande;

  /// Le compteur : séances restantes sous l'accord (null sans accord).
  int? get restantesAccord => accordees == null ? null : (accordees! - etat.faites < 0 ? 0 : accordees! - etat.faites);
}

const specStatutsSuiviSeances = <String, String>{
  'sans_prescription': 'Sans prescription de séances',
  'bilan_initial': 'Bilan initial',
  'en_cours': 'En rééducation',
  'a_renouveler': 'À renouveler (accord de l’assurance)',
  'cloture': 'Clôturé',
};

/// LE SUIVI DE LA SÉRIE EN COURS d'un patient dans une spécialité. L'alerte de renouvellement se lève quand il reste [alerteAvant] séances ou moins (paramètre de la fiche ;
/// vide : à l'épuisement), sous la prescription OU sous l'accord de l'assurance, le premier des deux.
SpecSuiviSeances specSuiviSeances(Iterable<FicheCalc> consultations, {required String patientCode, required String specialite, int? alerteAvant}) {
  final liste = consultations.toList();
  final etat = specEtatSeances(liste, patientCode: patientCode, specialite: specialite, alerteAvant: alerteAvant);
  if (etat.serieId == null) return SpecSuiviSeances(etat: etat, statut: 'sans_prescription');
  final ouverture = liste.where((c) => c['id'] == etat.serieId).firstOrNull ?? const <String, Object?>{};
  final rep = (ouverture['reponses'] as Map?)?.cast<String, Object?>() ?? const <String, Object?>{};
  final acc = _num(rep['seances_accordees']);
  final accordees = acc == null || acc <= 0 ? null : acc.toInt();
  final serie = [
    for (final c in liste)
      if (c['statut'] == 'terminee' && c['patientCode'] == patientCode && c['specialite'] == specialite && _txt(c['date']).compareTo(_txt(ouverture['date'])) >= 0) c
  ];
  final cloturee = serie.any((c) => _txt(((c['reponses'] as Map?) ?? const {})['fin_serie']) == 'Oui');
  final seuil = alerteAvant == null || alerteAvant < 0 ? 0 : alerteAvant;
  final restAcc = accordees == null ? null : accordees - etat.faites;
  final alerte = etat.alerte || (restAcc != null && restAcc <= seuil);
  final String statut;
  if (cloturee) {
    statut = 'cloture';
  } else if (etat.statut == 'a_renouveler' || alerte) {
    statut = 'a_renouveler';
  } else if (etat.faites <= 1) {
    statut = 'bilan_initial';
  } else {
    statut = 'en_cours';
  }
  final d = ouverture['renouvellementM9'];
  return SpecSuiviSeances(
      etat: etat,
      statut: statut,
      accordees: accordees,
      accordReference: _txt(rep['accord_reference']).isEmpty ? null : _txt(rep['accord_reference']),
      demande: d is Map ? d.cast<String, Object?>() : null);
}

/// Le refus de pointer une séance : série clôturée, ou accord de l'assurance épuisé (le quota ne se dépasse pas en silence). Une consultation qui ouvre une nouvelle série
/// (séances prévues saisies) n'est jamais refusée ici.
SpecRefusCalc? specRefusPointageAccord(SpecSuiviSeances s, {Object? nouvellesPrevues}) {
  final n = _num(nouvellesPrevues);
  if (n != null && n > 0) return null;
  if (s.statut == 'cloture') {
    return (code: 'SERIE_CLOTUREE', motif: 'La série de séances est clôturée (rééducation terminée).', geste: 'Ouvrir une nouvelle série : saisir le nombre de séances prévues.');
  }
  final r = s.restantesAccord;
  if (r != null && r <= 0) {
    return (
      code: 'ACCORD_M9_EPUISE',
      motif: 'Les ${s.accordees} séances accordées par l’assurance${s.accordReference == null ? '' : ' (accord ${s.accordReference})'} sont toutes pointées.',
      geste: 'Demander le renouvellement de la prise en charge, puis ouvrir la nouvelle série avec les séances accordées.'
    );
  }
  return null;
}

/// LA DEMANDE DE RENOUVELLEMENT de la prise en charge : ce qui s'écrit sur la consultation qui ouvre la série (`renouvellementM9`), ou le refus nommé.
({Map<String, Object?>? patch, SpecRefusCalc? refus}) specDemandeRenouvellement(SpecSuiviSeances s, {required String auteur, required DateTime maintenant, Object? seancesDemandees}) {
  if (s.etat.serieId == null) {
    return (patch: null, refus: (code: 'SANS_SERIE', motif: 'Aucune série de séances n’est ouverte pour ce patient.', geste: 'Saisir d’abord le bilan avec le nombre de séances prévues.'));
  }
  if (s.statut == 'cloture') {
    return (patch: null, refus: (code: 'SERIE_CLOTUREE', motif: 'La série est clôturée : il n’y a rien à renouveler.', geste: 'Ouvrir une nouvelle série si la rééducation reprend.'));
  }
  if (s.demande != null) {
    return (patch: null, refus: (code: 'DEMANDE_DEJA_FAITE', motif: 'Le renouvellement a déjà été demandé${_txt(s.demande!['demandeLe']).length >= 10 ? ' le ${_txt(s.demande!['demandeLe']).substring(0, 10)}' : ''}.', geste: 'Attendre la réponse de l’assurance, puis ouvrir la nouvelle série.'));
  }
  final n = _num(seancesDemandees);
  if (n == null || !_entier(n) || n <= 0) {
    return (patch: null, refus: (code: 'SEANCES_DEMANDEES_INVALIDES', motif: 'Le nombre de séances demandées doit être un entier positif.', geste: 'Saisir le nombre de séances demandées.'));
  }
  return (
    patch: {
      'renouvellementM9': {'demandeLe': maintenant.toUtc().toIso8601String(), 'demandePar': auteur, 'seancesDemandees': n.toInt(), 'statut': 'demandee'}
    },
    refus: null
  );
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// La synthèse d'activité comparée du référentiel
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Une ligne de la synthèse : la spécialité, ses consultations et son facturé sur la période et la période précédente.
typedef SpecLigneSynthese = ({String code, int courant, int precedent, num factureCourant, num facturePrecedent});

/// LA SYNTHÈSE COMPARÉE : les consultations enregistrées (`terminee`) des [codes] entre [du] et [au] (jours ISO inclus), et sur la période PRÉCÉDENTE de même longueur. Le
/// facturé est le montant porté par la consultation (`tarif`, ce que la caisse a émis), jamais l'encaissé.
({int courant, int precedent, num factureCourant, num facturePrecedent, String duPrecedent, String auPrecedent, List<SpecLigneSynthese> lignes}) specSyntheseComparee(
    Iterable<FicheCalc> consultations, Iterable<String> codes,
    {required String du, required String au}) {
  final d = _jourDe(du)!, a = _jourDe(au)!;
  final longueur = a.difference(d).inDays + 1;
  final pa = d.subtract(const Duration(days: 1));
  final pd = pa.subtract(Duration(days: longueur - 1));
  final duP = _iso(pd), auP = _iso(pa);
  final parCode = {for (final c in codes) c: [0, 0, 0.0 as num, 0.0 as num]};
  for (final c in consultations) {
    if (c['statut'] != 'terminee') continue;
    final code = specDeLaConsultation(c);
    final l = parCode[code];
    if (l == null) continue;
    final j = _txt(c['date']).length >= 10 ? _txt(c['date']).substring(0, 10) : '';
    final t = _num(c['tarif']) ?? 0;
    if (j.compareTo(du) >= 0 && j.compareTo(au) <= 0) {
      l[0] = (l[0] as int) + 1;
      l[2] = l[2] + t;
    } else if (j.compareTo(duP) >= 0 && j.compareTo(auP) <= 0) {
      l[1] = (l[1] as int) + 1;
      l[3] = l[3] + t;
    }
  }
  final lignes = [
    for (final e in parCode.entries) (code: e.key, courant: e.value[0] as int, precedent: e.value[1] as int, factureCourant: e.value[2], facturePrecedent: e.value[3])
  ];
  return (
    courant: lignes.fold<int>(0, (s, l) => s + l.courant),
    precedent: lignes.fold<int>(0, (s, l) => s + l.precedent),
    factureCourant: lignes.fold<num>(0, (s, l) => s + l.factureCourant),
    facturePrecedent: lignes.fold<num>(0, (s, l) => s + l.facturePrecedent),
    duPrecedent: duP,
    auPrecedent: auP,
    lignes: lignes,
  );
}

/// L'écart lisible entre deux valeurs : « +3 (+25 %) », « −2 (−10 %) », « +4 (période précédente nulle) ». Le pourcentage n'est jamais calculé sur zéro.
String specEcart(num courant, num precedent) {
  final diff = courant - precedent;
  final signe = diff > 0 ? '+' : (diff < 0 ? '−' : '');
  String n(num x) => x == x.roundToDouble() ? '${x.toInt()}' : x.toStringAsFixed(1).replaceAll('.', ',');
  if (precedent == 0) return '$signe${n(diff.abs())} (période précédente nulle)';
  final pct = (diff / precedent * 100).round();
  return '$signe${n(diff.abs())} ($signe${pct.abs()} %)';
}
