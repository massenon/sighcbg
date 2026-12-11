/// HOSPITALISATION › « HOSPITALISATION & SURVEILLANCE » : QUATRE ÉCRANS DÉCIDÉS LE 08/12/2026 (Direction, lot 1 : `docs/suivi/LOTS-ECRANS-2026-12-08.md`).
///
///  * Transmissions infirmières : par patient hospitalisé, service et garde, une CIBLE et ses données / actions / résultats. Une transmission VALIDÉE est intangible :
///    elle ne se modifie plus, on en écrit une nouvelle.
///  * Évaluations infirmières : grilles EVA (douleur), Braden (escarres), chute ; le NIVEAU DE RISQUE se lit des seuils réglés (paramètres datés, à valider par le
///    médecin chef) ; la réévaluation est due après un délai réglé.
///  * Bilan hydrique & drains : entrées, sorties et drains d'une période de 24 h ; le SOLDE se calcule (entrées − sorties), jamais recopié ; un solde hors des bornes
///    réglées est signalé ; la période se clôture, rien ne s'efface.
///  * Transferts entre services : demande de mutation d'un hospitalisé vers un autre service (lit libre de ce service), prise en charge par le service d'accueil (le
///    séjour change de lit), annulation motivée AVANT la prise en charge seulement.
///
/// Règles PURES. Un refus se nomme (code, motif, geste). Aucune valeur clinique n'est inventée : toutes les bornes sont des paramètres « à valider ».
library;

import '../parametres/listes_reference.dart' show ListesReference;
import 'hos_passerelles.dart' show RefusHosMat;

String _t(Object? v) => '${v ?? ''}'.trim();
bool _archive(Map<String, Object?> f) => f['statut'] == 'archive' || f['archive'] == true;
num? _num(Object? v) => v is num ? v : num.tryParse(_t(v).replaceAll(',', '.'));
String _jour(Object? v) {
  final s = _t(v);
  return s.length >= 10 ? s.substring(0, 10) : s;
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// PARAMÈTRES (propositions à valider par le médecin chef)
// ---------------------------------------------------------------------------------------------------------------------------------------------

const String cleHosGardes = 'listes.m3.gardesInfirmieres';
const String cleHosCiblesTransmission = 'listes.m3.ciblesTransmission';
const String cleHosEvaSeuilModere = 'hospitalisation.evaluations.evaSeuilModere';
const String cleHosEvaSeuilEleve = 'hospitalisation.evaluations.evaSeuilEleve';
const String cleHosBradenSeuilModere = 'hospitalisation.evaluations.bradenSeuilModere';
const String cleHosBradenSeuilEleve = 'hospitalisation.evaluations.bradenSeuilEleve';
const String cleHosChuteSeuilModere = 'hospitalisation.evaluations.chuteSeuilModere';
const String cleHosChuteSeuilEleve = 'hospitalisation.evaluations.chuteSeuilEleve';
const String cleHosReevaluationHeures = 'hospitalisation.evaluations.reevaluationHeures';
const String cleHosBilanSoldeMin = 'hospitalisation.bilanHydrique.soldeMinMl';
const String cleHosBilanSoldeMax = 'hospitalisation.bilanHydrique.soldeMaxMl';

const String cleHosGrillesEvaluation = 'listes.m3.grillesEvaluation';
const String cleHosBilanDureeHeures = 'hospitalisation.bilanHydrique.dureeHeures';

// Leurs définitions (graine, bornes, source « à valider par le médecin chef ») sont dans `parametres/definitions.dart`.

// ---------------------------------------------------------------------------------------------------------------------------------------------
// TRANSMISSIONS INFIRMIÈRES
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Le refus d'une transmission, ou `null` : patient hospitalisé, garde, cible, et au moins une des trois rubriques (données, actions, résultats) renseignée.
RefusHosMat? hosRefusTransmission({required String admissionId, required String garde, required String cible, required String donnees, required String actions, required String resultats}) {
  if (admissionId.isEmpty) return const RefusHosMat('TRANSMISSION_PATIENT_REQUIS', 'La transmission ne porte sur aucun patient hospitalisé.', 'Choisir le patient (séjour en cours).');
  if (garde.isEmpty) return const RefusHosMat('TRANSMISSION_GARDE_REQUISE', 'La garde n’est pas choisie.', 'Choisir la garde.');
  if (cible.isEmpty) return const RefusHosMat('TRANSMISSION_CIBLE_REQUISE', 'La cible de la transmission n’est pas choisie.', 'Choisir la cible.');
  if (donnees.isEmpty && actions.isEmpty && resultats.isEmpty) {
    return const RefusHosMat('TRANSMISSION_VIDE', 'Ni données, ni actions, ni résultats : la transmission est vide.', 'Écrire au moins une rubrique.');
  }
  return null;
}

/// Une transmission VALIDÉE est intangible : le refus de la modifier ou de la valider à nouveau, ou `null`.
RefusHosMat? hosRefusModifierTransmission(Map<String, Object?> t) => t['validee'] == true
    ? const RefusHosMat('TRANSMISSION_VALIDEE', 'Cette transmission est validée : elle ne se modifie plus.', 'Écrire une nouvelle transmission qui la complète.')
    : null;

/// Ce que la validation écrit (horodatée, signée).
Map<String, Object?> hosPatchValiderTransmission(String agent, DateTime maintenant) => {'validee': true, 'valideeLe': maintenant.toIso8601String(), 'valideePar': agent};

/// L'HISTORIQUE des transmissions d'un séjour (ou d'un patient), de la plus récente à la plus ancienne, archivées exclues.
List<Map<String, Object?>> hosHistoriqueTransmissions(Iterable<Map<String, Object?>> transmissions, {String admissionId = '', String patientId = ''}) {
  final l = [
    for (final t in transmissions)
      if (!_archive(t) && ((admissionId.isNotEmpty && _t(t['admissionId']) == admissionId) || (patientId.isNotEmpty && _t(t['patientId']) == patientId))) t
  ];
  l.sort((a, b) => _t(b['dateHeure']).compareTo(_t(a['dateHeure'])));
  return l;
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// ÉVALUATIONS INFIRMIÈRES
// ---------------------------------------------------------------------------------------------------------------------------------------------

const String hosGrilleEva = 'eva';
const String hosGrilleBraden = 'braden';
const String hosGrilleChute = 'chute';

/// Les grilles lues d'une liste de référence (« code|libellé|score minimal|score maximal ») ; une entrée illisible est ignorée.
List<({String code, String libelle, int min, int max})> hosLireGrillesEvaluation(Iterable<String> entrees) => [
      for (final e in entrees)
        if (e.split('|') case [final code, final libelle, final mn, final mx] when int.tryParse(mn.trim()) != null && int.tryParse(mx.trim()) != null)
          (code: code.trim(), libelle: libelle.trim(), min: int.parse(mn.trim()), max: int.parse(mx.trim()))
    ];

/// Les grilles EN VIGUEUR (liste de référence datée `listes.m3.grillesEvaluation`).
List<({String code, String libelle, int min, int max})> get hosGrillesEvaluation => hosLireGrillesEvaluation(ListesReference.valeurs(cleHosGrillesEvaluation));

const String hosRisqueFaible = 'faible';
const String hosRisqueModere = 'modere';
const String hosRisqueEleve = 'eleve';

const List<({String code, String libelle})> hosNiveauxRisque = [
  (code: hosRisqueEleve, libelle: 'Risque élevé'),
  (code: hosRisqueModere, libelle: 'Risque modéré'),
  (code: hosRisqueFaible, libelle: 'Risque faible'),
];

String hosLibelleGrille(String code) => hosGrillesEvaluation.where((g) => g.code == code).map((g) => g.libelle).firstOrNull ?? code;
String hosLibelleRisque(String code) => hosNiveauxRisque.where((g) => g.code == code).map((g) => g.libelle).firstOrNull ?? code;

/// Les seuils EN VIGUEUR (paramètres datés).
class HosSeuilsEvaluation {
  const HosSeuilsEvaluation(
      {required this.evaModere, required this.evaEleve, required this.bradenModere, required this.bradenEleve, required this.chuteModere, required this.chuteEleve});
  final int evaModere, evaEleve, bradenModere, bradenEleve, chuteModere, chuteEleve;
}

/// Le refus d'un score, ou `null` : grille connue, score entier dans les bornes de la grille.
RefusHosMat? hosRefusEvaluation(String grille, Object? score) {
  final g = hosGrillesEvaluation.where((x) => x.code == grille).firstOrNull;
  if (g == null) return const RefusHosMat('EVALUATION_GRILLE_INCONNUE', 'La grille n’est ni l’EVA, ni Braden, ni le risque de chute.', 'Choisir la grille.');
  final s = _num(score);
  if (s == null || s != s.truncate() || s < g.min || s > g.max) {
    return RefusHosMat('EVALUATION_SCORE_HORS_BORNES', 'Le score ${g.libelle} est un entier de ${g.min} à ${g.max}.', 'Corriger le score.');
  }
  return null;
}

/// LE NIVEAU DE RISQUE d'un score. EVA et chute : plus le score est haut, plus le risque l'est. Braden : plus le score est BAS, plus le risque l'est.
String hosNiveauRisque(String grille, num score, HosSeuilsEvaluation s) {
  switch (grille) {
    case hosGrilleBraden:
      if (score <= s.bradenEleve) return hosRisqueEleve;
      if (score <= s.bradenModere) return hosRisqueModere;
      return hosRisqueFaible;
    case hosGrilleChute:
      if (score >= s.chuteEleve) return hosRisqueEleve;
      if (score >= s.chuteModere) return hosRisqueModere;
      return hosRisqueFaible;
    default:
      if (score >= s.evaEleve) return hosRisqueEleve;
      if (score >= s.evaModere) return hosRisqueModere;
      return hosRisqueFaible;
  }
}

/// La DERNIÈRE évaluation de chaque couple (séjour, grille), archivées exclues : c'est elle qui dit le risque en cours et la réévaluation due.
List<Map<String, Object?>> hosDernieresEvaluations(Iterable<Map<String, Object?>> evaluations) {
  final der = <String, Map<String, Object?>>{};
  for (final e in evaluations) {
    if (_archive(e)) continue;
    final k = '${_t(e['admissionId'])}|${_t(e['grille'])}';
    final a = der[k];
    if (a == null || _t(e['dateHeure']).compareTo(_t(a['dateHeure'])) >= 0) der[k] = e;
  }
  return der.values.toList();
}

/// Une évaluation est-elle la dernière de son couple (séjour, grille) ?
bool hosEstDerniereEvaluation(Map<String, Object?> e, Iterable<Map<String, Object?>> evaluations) => hosDernieresEvaluations(evaluations).any((x) => identical(x, e) || _t(x['id']) == _t(e['id']));

/// La réévaluation est-elle EN RETARD ? Seulement pour la dernière évaluation d'un séjour EN COURS, au-delà de [heures].
bool hosReevaluationEnRetard(Map<String, Object?> e, {required DateTime maintenant, required int heures, required bool sejourEnCours, required bool derniere}) {
  if (!sejourEnCours || !derniere || _archive(e)) return false;
  final d = DateTime.tryParse(_t(e['dateHeure']));
  return d != null && maintenant.difference(d) >= Duration(hours: heures);
}

/// L'ÉVOLUTION d'une grille pour un séjour : (instant, score) dans l'ordre chronologique.
List<(String, num)> hosEvolutionEvaluations(Iterable<Map<String, Object?>> evaluations, {required String admissionId, required String grille}) {
  final l = [
    for (final e in evaluations)
      if (!_archive(e) && _t(e['admissionId']) == admissionId && _t(e['grille']) == grille && _num(e['score']) != null) (_t(e['dateHeure']), _num(e['score'])!)
  ]..sort((a, b) => a.$1.compareTo(b.$1));
  return l;
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// BILAN HYDRIQUE & DRAINS
// ---------------------------------------------------------------------------------------------------------------------------------------------

const String hosSensEntree = 'entree';
const String hosSensSortie = 'sortie';

List<Map<String, Object?>> _l(Object? v) => [for (final x in (v as List? ?? const [])) if (x is Map) x.cast<String, Object?>()];

num _somme(Iterable<Map<String, Object?>> l) => l.fold<num>(0, (a, x) => a + (_num(x['volume']) ?? 0));

/// Le total des ENTRÉES (ml) d'un bilan.
num hosTotalEntrees(Map<String, Object?> b) => _somme(_l(b['mouvements']).where((m) => m['sens'] == hosSensEntree && m['annule'] != true));

/// Le total des SORTIES (ml) : sorties saisies (diurèse, vomissements…) et recueils des drains. Un recueil daté APRÈS le retrait de son drain ne compte pas
/// (écart relevé par les manuels, 09/12/2026).
num hosTotalSorties(Map<String, Object?> b) {
  final retraits = {for (final d in _l(b['drains'])) if (_t(d['retireLe']).isNotEmpty) _t(d['id']): DateTime.tryParse(_t(d['retireLe']))};
  bool apresRetrait(Map<String, Object?> m) {
    final r = retraits[_t(m['drainId'])];
    final q = DateTime.tryParse(_t(m['dateHeure']));
    return r != null && q != null && q.isAfter(r);
  }

  return _somme(_l(b['mouvements']).where((m) => m['sens'] == hosSensSortie && m['annule'] != true && !apresRetrait(m)));
}

/// Le SOLDE (ml) = entrées − sorties, calculé à chaque lecture.
num hosSoldeHydrique(Map<String, Object?> b) => hosTotalEntrees(b) - hosTotalSorties(b);

/// Le solde est-il hors des bornes réglées ?
bool hosSoldeHorsBornes(num solde, {required num min, required num max}) => solde < min || solde > max;

/// Un drain actif : posé et non retiré.
bool hosDrainActif(Map<String, Object?> b) => _l(b['drains']).any((d) => _t(d['retireLe']).isEmpty);

/// La fin de la période d'un bilan (début + [dureeHeures], paramètre `hospitalisation.bilanHydrique.dureeHeures`), ou `null`.
DateTime? hosFinBilan(Map<String, Object?> b, int dureeHeures) => DateTime.tryParse(_t(b['debut']))?.add(Duration(hours: dureeHeures));

/// Le refus d'une saisie (entrée ou sortie), ou `null` : bilan ouvert, sens connu, nature écrite, volume entier strictement positif, drain connu et actif pour un recueil.
RefusHosMat? hosRefusSaisieBilan(Map<String, Object?> b, {required String sens, required String nature, required Object? volume, String drainId = ''}) {
  if (b['clos'] == true) return const RefusHosMat('BILAN_CLOS', 'Le bilan de ces 24 h est clôturé.', 'Ouvrir le bilan de la période suivante.');
  if (sens != hosSensEntree && sens != hosSensSortie) return const RefusHosMat('BILAN_SENS_INCONNU', 'Une saisie est une entrée ou une sortie.', 'Choisir le sens.');
  if (nature.trim().isEmpty && drainId.isEmpty) return const RefusHosMat('BILAN_NATURE_REQUISE', 'La nature de la saisie n’est pas écrite (perfusion, boisson, diurèse…).', 'Écrire la nature.');
  final v = _num(volume);
  if (v == null || v <= 0 || v != v.truncate()) return const RefusHosMat('BILAN_VOLUME_INVALIDE', 'Le volume est un nombre entier de millilitres strictement positif.', 'Corriger le volume.');
  if (drainId.isNotEmpty) {
    final d = _l(b['drains']).where((x) => _t(x['id']) == drainId).firstOrNull;
    if (d == null || _t(d['retireLe']).isNotEmpty) return const RefusHosMat('DRAIN_INACTIF', 'Ce drain n’est pas posé sur ce bilan, ou il est retiré.', 'Choisir un drain actif.');
    if (sens != hosSensSortie) return const RefusHosMat('DRAIN_SORTIE_SEULE', 'Le recueil d’un drain est une sortie.', 'Saisir le recueil en sortie.');
  }
  return null;
}

/// Le refus d'ajouter un drain, ou `null`.
RefusHosMat? hosRefusAjouterDrain(Map<String, Object?> b, {required String type, required String site}) {
  if (b['clos'] == true) return const RefusHosMat('BILAN_CLOS', 'Le bilan de ces 24 h est clôturé.', 'Ouvrir le bilan de la période suivante.');
  if (type.trim().isEmpty || site.trim().isEmpty) return const RefusHosMat('DRAIN_TYPE_SITE_REQUIS', 'Le type et le site du drain sont à écrire.', 'Écrire le type et le site.');
  return null;
}

/// LES DRAINS ACTIFS d'un bilan : posés et non retirés.
List<Map<String, Object?>> hosDrainsActifs(Map<String, Object?> b) => [for (final d in _l(b['drains'])) if (_t(d['retireLe']).isEmpty) d];

/// RETIRER UN DRAIN (écart relevé par les manuels, 09/12/2026) : le refus, ou `null` — bilan ouvert, drain posé sur ce bilan et non retiré, date et heure du retrait
/// écrites, ni dans le futur ni avant la pose. Le drain retiré n'accepte plus de recueil (`DRAIN_INACTIF`) et un recueil daté après son retrait ne compte pas dans
/// les sorties ([hosTotalSorties]).
RefusHosMat? hosRefusRetirerDrain(Map<String, Object?> b, {required String drainId, required String retireLe, required DateTime maintenant}) {
  if (b['clos'] == true) return const RefusHosMat('BILAN_CLOS', 'Le bilan de ces 24 h est clôturé.', 'Ouvrir le bilan de la période suivante.');
  final d = _l(b['drains']).where((x) => _t(x['id']) == drainId).firstOrNull;
  if (d == null) return const RefusHosMat('DRAIN_INCONNU', 'Ce drain n’est pas posé sur ce bilan.', 'Choisir un drain du bilan.');
  if (_t(d['retireLe']).isNotEmpty) return const RefusHosMat('DRAIN_DEJA_RETIRE', 'Ce drain est déjà retiré.', 'Choisir un drain actif.');
  final quand = DateTime.tryParse(retireLe.trim());
  if (quand == null) return const RefusHosMat('DRAIN_RETRAIT_HEURE_REQUISE', 'La date et l’heure du retrait ne sont pas écrites.', 'Saisir la date et l’heure du retrait.');
  if (quand.isAfter(maintenant)) return const RefusHosMat('DRAIN_RETRAIT_FUTUR', 'Le retrait est daté dans le futur.', 'Corriger la date et l’heure du retrait.');
  final pose = DateTime.tryParse(_t(d['poseLe']));
  if (pose != null && quand.isBefore(pose)) return const RefusHosMat('DRAIN_RETRAIT_AVANT_POSE', 'Le retrait précède la pose du drain.', 'Corriger la date et l’heure du retrait.');
  return null;
}

/// L'écriture du retrait : le drain garde sa fiche (rien ne s'efface), daté du retrait et signé de l'agent.
Map<String, Object?> hosPatchRetirerDrain(Map<String, Object?> b, {required String drainId, required String retireLe, required String agent}) => {
      'drains': [
        for (final d in _l(b['drains'])) _t(d['id']) == drainId ? {...d, 'retireLe': retireLe.trim(), 'retirePar': agent} : d
      ]
    };

/// Le refus de CLÔTURER les 24 h, ou `null` : déjà clos, ou période non écoulée.
RefusHosMat? hosRefusCloturerBilan(Map<String, Object?> b, DateTime maintenant, {required int dureeHeures}) {
  if (b['clos'] == true) return const RefusHosMat('BILAN_DEJA_CLOS', 'Ce bilan est déjà clôturé.', 'Ouvrir le bilan de la période suivante.');
  final fin = hosFinBilan(b, dureeHeures);
  if (fin != null && maintenant.isBefore(fin)) {
    return RefusHosMat('BILAN_PERIODE_EN_COURS', 'Les $dureeHeures h du bilan ne sont pas écoulées.', 'Clôturer à la fin de la période (début + $dureeHeures h).');
  }
  return null;
}

/// Ce que la clôture écrit : les totaux ARRÊTÉS (entrées, sorties, solde) au moment de la clôture, l'agent, l'heure. Les saisies restent.
Map<String, Object?> hosPatchCloturerBilan(Map<String, Object?> b, String agent, DateTime maintenant) =>
    {'clos': true, 'closLe': maintenant.toIso8601String(), 'closPar': agent, 'totalEntrees': hosTotalEntrees(b), 'totalSorties': hosTotalSorties(b), 'solde': hosSoldeHydrique(b)};

// ---------------------------------------------------------------------------------------------------------------------------------------------
// TRANSFERTS ENTRE SERVICES
// ---------------------------------------------------------------------------------------------------------------------------------------------

const String hosTransfertDemande = 'demande';
const String hosTransfertPrisEnCharge = 'pris_en_charge';
const String hosTransfertAnnule = 'annule';

const List<({String code, String libelle})> hosStatutsTransfert = [
  (code: hosTransfertDemande, libelle: 'Demandé'),
  (code: hosTransfertPrisEnCharge, libelle: 'Pris en charge'),
  (code: hosTransfertAnnule, libelle: 'Annulé'),
];

String hosLibelleStatutTransfert(String code) => hosStatutsTransfert.where((s) => s.code == code).map((s) => s.libelle).firstOrNull ?? code;

/// Le refus d'une DEMANDE de transfert, ou `null`.
///
/// [admission] : le séjour (en cours) ; [serviceOrigine] : le service du lit actuel ; [litsDestination] : les lits du service d'accueil ; [litOccupe] : le lit
/// choisi est-il occupé ? [transferts] : les transferts existants (un seul transfert « demandé » à la fois par séjour).
RefusHosMat? hosRefusTransfert({
  required Map<String, Object?>? admission,
  required String serviceOrigine,
  required String serviceDestination,
  required String litDestination,
  required List<String> litsDestination,
  required bool litOccupe,
  required String motif,
  required Iterable<Map<String, Object?>> transferts,
}) {
  if (admission == null) return const RefusHosMat('TRANSFERT_SEJOUR_REQUIS', 'Aucun séjour choisi.', 'Choisir un patient hospitalisé.');
  if (admission['statut'] != 'en_cours') return const RefusHosMat('TRANSFERT_SEJOUR_CLOS', 'Ce séjour n’est plus en cours.', 'Choisir un séjour en cours.');
  if (serviceDestination.isEmpty) return const RefusHosMat('TRANSFERT_SERVICE_REQUIS', 'Le service d’accueil n’est pas choisi.', 'Choisir le service d’accueil.');
  if (serviceDestination == serviceOrigine) {
    return const RefusHosMat('TRANSFERT_MEME_SERVICE', 'Le service d’accueil est celui où le patient est déjà.', 'Changer de lit dans le service, ou choisir un autre service.');
  }
  if (motif.trim().isEmpty) return const RefusHosMat('TRANSFERT_MOTIF_REQUIS', 'Le motif du transfert n’est pas écrit.', 'Écrire le motif.');
  if (transferts.any((t) => !_archive(t) && _t(t['admissionId']) == _t(admission['id']) && t['etat'] == hosTransfertDemande)) {
    return const RefusHosMat('TRANSFERT_DEJA_DEMANDE', 'Un transfert de ce séjour est déjà demandé.', 'Faire prendre en charge, ou annuler, le transfert en cours.');
  }
  if (litDestination.isEmpty) return const RefusHosMat('TRANSFERT_LIT_REQUIS', 'Le lit d’accueil n’est pas choisi.', 'Choisir un lit libre du service d’accueil.');
  if (!litsDestination.contains(litDestination)) return const RefusHosMat('TRANSFERT_LIT_HORS_SERVICE', 'Ce lit n’est pas un lit du service d’accueil.', 'Choisir un lit du service d’accueil.');
  if (litOccupe) return const RefusHosMat('TRANSFERT_LIT_OCCUPE', 'Le lit d’accueil est occupé.', 'Choisir un lit libre.');
  return null;
}

/// Le refus de PRENDRE EN CHARGE un transfert (le service d'accueil reçoit le patient), ou `null`.
RefusHosMat? hosRefusPriseEnChargeTransfert(Map<String, Object?> t, {required bool litOccupe, required bool sejourEnCours}) {
  if (t['etat'] != hosTransfertDemande) {
    return RefusHosMat('TRANSFERT_NON_DEMANDE', 'Ce transfert est ${hosLibelleStatutTransfert(_t(t['etat'])).toLowerCase()} : il ne se prend plus en charge.', 'Ouvrir le transfert en cours.');
  }
  if (!sejourEnCours) return const RefusHosMat('TRANSFERT_SEJOUR_CLOS', 'Le séjour n’est plus en cours.', 'Annuler le transfert.');
  if (litOccupe) return const RefusHosMat('TRANSFERT_LIT_OCCUPE', 'Le lit d’accueil est désormais occupé.', 'Annuler ce transfert et en demander un autre sur un lit libre.');
  return null;
}

/// Le refus d'ANNULER un transfert, ou `null` : seulement AVANT la prise en charge, et motivé.
RefusHosMat? hosRefusAnnulerTransfert(Map<String, Object?> t, String motif) {
  if (t['etat'] == hosTransfertPrisEnCharge) {
    return const RefusHosMat('TRANSFERT_DEJA_PRIS_EN_CHARGE', 'Le patient est déjà pris en charge par le service d’accueil : le transfert ne s’annule plus.', 'Demander un nouveau transfert en sens inverse.');
  }
  if (t['etat'] == hosTransfertAnnule) return const RefusHosMat('TRANSFERT_DEJA_ANNULE', 'Ce transfert est déjà annulé.', 'Aucun geste à faire.');
  if (motif.trim().isEmpty) return const RefusHosMat('TRANSFERT_MOTIF_ANNULATION_REQUIS', 'L’annulation d’un transfert se motive.', 'Écrire le motif de l’annulation.');
  return null;
}

/// Le nombre de transferts DEMANDÉS le [jour] (AAAA-MM-JJ), archivés exclus, annulés compris (ils ont été demandés).
int hosTransfertsDuJour(Iterable<Map<String, Object?>> transferts, String jour) => transferts.where((t) => !_archive(t) && _jour(t['dateHeure']) == jour).length;
