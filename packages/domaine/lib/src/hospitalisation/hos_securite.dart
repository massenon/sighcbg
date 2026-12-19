/// HOSPITALISATION & BLOC : LES RÈGLES DE SÉCURITÉ (Spécification Hospitalisation & Bloc, Direction, 08/12/2026 ; analyse `docs/prd/ANALYSE-HOSPITALISATION-BLOC-2026-12-08.md`).
///
/// Règles PURES : le poste lit ses collections et ses réglages datés, appelle ces fonctions, écrit ce qu'elles rendent. Un refus se nomme (code, motif, geste). Aucune valeur
/// clinique n'est écrite dans une logique : chaque seuil est un PARAMÈTRE DATÉ dont la valeur d'attente est une PROPOSITION À VALIDER par la personne nommée dans sa définition
/// (médecin chef, anesthésiste, biologiste, Direction), dite en petit à l'écran.
///
///  * démarrage d'une intervention : consultation pré-anesthésique présente, apte, et récente (`bloc.cpaValiditeJours`) — sauf urgence, signalée ;
///  * fin d'une intervention : check-liste de sortie de salle complète (compte des compresses, aiguilles et instruments compris) — sauf urgence, signalée ; numéro de lot de
///    chaque implant (toujours, même en urgence : la traçabilité d'un dispositif implanté n'attend pas) ;
///  * transfusion : produit, groupes ABO / Rh du patient et de la poche, compatibilité lue d'une table réglée (`transfusion.compatibilite`), contrôle ultime au lit, péremption ;
///  * Glasgow : baisse d'au moins N points depuis l'évaluation précédente (`hospitalisation.glasgowChuteAlerte`) ;
///  * observation : durée de référence (`hospitalisation.observationDureeHeures`) ;
///  * erratum daté d'un document validé (le document ne se réécrit pas).
library;

import '../parametres/parametres.dart';
import 'bloc_programmation.dart' show RefusProgrammationBloc, blocEtatEnCours, blocEtatTerminee;
import 'bloc_regles.dart' show blocConclusionsCpa;
import 'hos_passerelles.dart' show RefusHosMat, hosDocumentVerrouille;

String _t(Object? v) => '${v ?? ''}'.trim();

/// Le préfixe des entrées « Rhésus » de la table de compatibilité (`rh.<produit>.neg=NEG`) : le facteur Rhésus, pas un rôle.
const String _prefixeRhesus = 'rh';
String _iso(DateTime d) => d.toUtc().toIso8601String();
String _jour(Object? v) {
  final s = _t(v);
  return s.length >= 10 ? s.substring(0, 10) : s;
}

bool _vrai(Object? v) => v == true || const {'oui', 'true', '1'}.contains(_t(v).toLowerCase());

// ---------------------------------------------------------------------------------------------------------------------------------------------
// PARAMÈTRES DATÉS (graines : propositions à valider)
// ---------------------------------------------------------------------------------------------------------------------------------------------

const String cleObservationDureeHeures = 'hospitalisation.observationDureeHeures';

/// RD-N78 (09/12/2026) : les tranches de durée des filtres de la mise en observation (« plus de 6 h », « plus de 12 h »), réglables.
const String cleObservationTranchesHeures = 'hospitalisation.observationTranchesHeures';
const String cleGlasgowChuteAlerte = 'hospitalisation.glasgowChuteAlerte';
const String cleCpaValiditeJours = 'bloc.cpaValiditeJours';
const String cleBlocExigerCpa = 'bloc.demarrageExigeCpa';
const String cleBlocExigerChecklistSortie = 'bloc.clotureExigeChecklistSortie';
const String cleTransfusionCompatibilite = 'transfusion.compatibilite';

/// LA TABLE DE COMPATIBILITÉ proposée : pour chaque produit, le groupe ABO du PATIENT → les groupes de POCHE acceptés ; `rh.<produit>.neg=neg` : un patient Rh négatif ne
/// reçoit que du Rh négatif pour ce produit. Règles usuelles de transfusion (globules rouges : donneur compatible avec les anticorps du receveur ; plasma : règle inverse).
/// Les plaquettes ne sont PAS dans la graine : sans entrée, le groupe n'est pas contrôlé pour ce produit, et l'écran le dit. PROPOSITION à valider par le biologiste et le
/// médecin chef.
const String hosCompatibiliteProposee = 'cgr.O=O; cgr.A=A,O; cgr.B=B,O; cgr.AB=AB,A,B,O; '
    'pfc.O=O,A,B,AB; pfc.A=A,AB; pfc.B=B,AB; pfc.AB=AB; '
    'rh.cgr.neg=neg';

/// Ce que l'écran dit, en petit, à côté d'un seuil semé. VALIDATIONS DU 08/12/2026 (Direction, registre VM-09 à VM-13, VD-21) : les graines médicales sont ADOPTÉES par la
/// Direction, la contresignature du professionnel reste à recueillir (la Direction ne signe pas à sa place) ; les deux exigences du bloc sont VALIDÉES par la Direction.
const String hosMentionProposeMedecinChef = 'adopté par la Direction, à contresigner par le médecin chef';
const String hosMentionProposeAnesthesiste = 'adopté par la Direction, à contresigner par l’anesthésiste';
const String hosMentionProposeBiologiste = 'adopté par la Direction, à contresigner par le biologiste et le médecin chef';
// RD-N77 (09/12/2026) : aucune date dans ces textes ; la date d'adoption est une donnée de la version ([_adopteLe], `DefinitionParametre.adopteLe`).
const String hosMentionProposeDirection = 'validé par la Direction';

const String _source = 'Adopté par la Direction (Spécification Hospitalisation & Bloc), contresignature du professionnel à recueillir';
const String _sourceAlerte = 'Décision de la Direction (nuit) : alerte seulement, jamais de refus (remplace l’exigence d’abord validée)';
// Décision de l'utilisateur du 10/12/2026 : la date d'adoption est celle de l'installation (version 0 semée) ; ici, la marque seule.
const String _tranchesAdopteLe = adopteALInstallation;
const String _adopteLe = adopteALInstallation;

/// Les définitions versées au registre des paramètres (famille « hospitalisation »).
List<DefinitionParametre> hosSecuriteDefinitionsParametres() => const [
      DefinitionParametre(
          cle: cleObservationDureeHeures,
          famille: 'hospitalisation',
          type: TypeParametre.entier,
          defaut: 24,
          min: 1,
          max: 96,
          libelle: 'Mise en observation : alerte au-delà de (heures sans décision)',
          aide: 'Un patient en observation depuis plus longtemps, sans décision d’orientation, est signalé. Adopté par la Direction, à contresigner par le médecin chef.',
          source: _source,
          adopteLe: _adopteLe,
          appliquePar: 'Mise en observation (M3)'),
      DefinitionParametre(
          cle: cleGlasgowChuteAlerte,
          famille: 'hospitalisation',
          type: TypeParametre.entier,
          defaut: 2,
          min: 1,
          max: 6,
          libelle: 'Score de Glasgow : alerte critique sur une baisse d’au moins (points)',
          aide: 'Une évaluation inférieure d’au moins ce nombre de points à la précédente du même patient lève l’alerte critique. Adopté par la Direction, à contresigner par le médecin chef.',
          source: _source,
          adopteLe: _adopteLe,
          appliquePar: 'Score de Glasgow (M3)'),
      DefinitionParametre(
          cle: cleCpaValiditeJours,
          famille: 'hospitalisation',
          type: TypeParametre.entier,
          defaut: 30,
          min: 1,
          max: 365,
          libelle: 'Bloc : consultation pré-anesthésique valable (jours avant l’intervention)',
          aide: 'Une CPA plus ancienne ne permet pas de démarrer une intervention programmée (l’urgence est signalée, jamais refusée). Adopté par la Direction, à contresigner par l’anesthésiste.',
          source: _source,
          adopteLe: _adopteLe,
          appliquePar: 'Programmation du bloc, Dossier opératoire (M3)'),
      DefinitionParametre(
          cle: cleBlocExigerCpa,
          famille: 'hospitalisation',
          type: TypeParametre.booleen,
          // Direction, 08/12/2026 (nuit) : CPA absente ou périmée = ALERTE seulement, jamais de refus ; la graine passe à « alerte » (Non), le réglage reste possible.
          defaut: false,
          libelle: 'Bloc : démarrer une intervention programmée exige une CPA apte et valable (Non = alerte seulement)',
          aide: 'Non (graine) : sans CPA, avec une CPA « à reporter » ou « contre-indiqué », ou trop ancienne, le démarrage est permis et l’alerte est tracée. Oui : le démarrage est refusé en le nommant ; l’urgence est signalée. Décidé par la Direction.',
          source: _sourceAlerte,
          adopteLe: _adopteLe,
          appliquePar: 'Programmation du bloc, Dossier opératoire (M3)'),
      DefinitionParametre(
          cle: cleBlocExigerChecklistSortie,
          famille: 'hospitalisation',
          type: TypeParametre.booleen,
          // Direction, 08/12/2026 (nuit) : check-liste incomplète = ALERTE seulement, jamais de refus ; graine « alerte » (Non), réglable.
          defaut: false,
          libelle: 'Bloc : terminer une intervention exige la check-liste de sortie de salle complète (Non = alerte seulement)',
          aide: 'Non (graine) : sans check-liste de sortie du jour, ou avec un point non vérifié (compte des compresses, aiguilles et instruments compris), la clôture est permise et l’alerte est tracée. Oui : la clôture est refusée en le nommant ; l’urgence est signalée. Décidé par la Direction.',
          source: _sourceAlerte,
          adopteLe: _adopteLe,
          appliquePar: 'Programmation du bloc, Dossier opératoire (M3)'),
      DefinitionParametre(
          cle: cleTransfusionCompatibilite,
          famille: 'hospitalisation',
          type: TypeParametre.texte,
          defaut: hosCompatibiliteProposee,
          libelle: 'Transfusion : table de compatibilité ABO / Rh par produit',
          aide: 'Entrées « produit.GROUPE_DU_PATIENT=groupes de poche acceptés » séparées par « ; » (produits : cgr, pfc, plaquettes) et « rh.produit.neg=neg » (patient Rh négatif : poche Rh négatif seulement). Un produit sans entrée n’est pas contrôlé, et l’écran le dit. Adopté par la Direction, à contresigner par le biologiste et le médecin chef.',
          source: _source,
          adopteLe: _adopteLe,
          appliquePar: 'Surveillance transfusionnelle (M3)'),
      // RD-N78 (décision du 09/12/2026) : les tranches de durée des filtres de l'observation, réglables ; graine = les tranches d'avant.
      DefinitionParametre(
          cle: cleObservationTranchesHeures,
          famille: 'hospitalisation',
          type: TypeParametre.texte,
          defaut: '6;12',
          libelle: 'Mise en observation : tranches de durée des filtres (heures)',
          aide: 'Heures entières séparées par un point-virgule : chaque tranche devient un filtre « Plus de N h » de la mise en observation ; la durée de référence s’y ajoute. Illisible : la graine. Adopté par la Direction, à contresigner par le médecin chef.',
          source: 'Adopté par la Direction, à contresigner par le médecin chef (tranches de la spécification Hospitalisation & Bloc)',
          adopteLe: _tranchesAdopteLe,
          appliquePar: 'Mise en observation (M3) : filtres'),
    ];

DefinitionParametre _def(String cle) => hosSecuriteDefinitionsParametres().firstWhere((d) => d.cle == cle);

/// La valeur ENTIÈRE en vigueur d'un paramètre de ce fichier : lue du réglage, bornée par sa définition ; illisible ou hors bornes, la graine.
int hosSecuriteEntier(Object? reglage, String cle) {
  final d = _def(cle);
  final v = int.tryParse(_t(reglage));
  final ok = v != null && (d.min == null || v >= d.min!) && (d.max == null || v <= d.max!);
  return ok ? v : d.defaut as int;
}

/// La valeur BOOLÉENNE en vigueur (illisible : la graine).
bool hosSecuriteBooleen(Object? reglage, String cle) {
  final s = _t(reglage).toLowerCase();
  if (const {'true', 'oui', '1'}.contains(s) || reglage == true) return true;
  if (const {'false', 'non', '0'}.contains(s) || reglage == false) return false;
  return _def(cle).defaut as bool;
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// OBSERVATION
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// L'observation DÉPASSE-t-elle la durée de référence SANS décision ? (Une observation close, ou orientée, n'est plus en attente de décision.)
bool hosObservationSansDecisionAuDela(Map<String, Object?> o, DateTime maintenant, int heures) {
  if (_t(o['dateSortie']).isNotEmpty || _t(o['orientation']).isNotEmpty) return false;
  final d = DateTime.tryParse(_t(o['dateEntree']).length == 10 && _t(o['heureEntree']).isNotEmpty ? '${_t(o['dateEntree'])}T${_t(o['heureEntree'])}' : _t(o['dateEntree']));
  if (d == null) return false;
  return maintenant.difference(d) > Duration(hours: heures);
}

/// LES TRANCHES DE DURÉE D'UNE OBSERVATION (RD-N78, décision du 09/12/2026) : réglage daté [cleObservationTranchesHeures] (« 6;12 » : heures entières positives séparées
/// par « ; »), lu croissant et sans doublon ; illisible ou vide : la graine de la définition. Jamais un nombre du code.
List<int> hosTranchesObservation(Object? reglage) {
  List<int>? lire(Object? v) {
    final xs = [for (final s in '${v ?? ''}'.split(RegExp(r'[;,\s]+'))) if (s.trim().isNotEmpty) int.tryParse(s.trim())];
    if (xs.isEmpty || xs.any((x) => x == null || x <= 0)) return null;
    return ({for (final x in xs) x!}.toList()..sort());
  }

  return lire(reglage) ?? lire(_def(cleObservationTranchesHeures).defaut) ?? const [];
}

/// La tranche de durée d'une observation, pour les filtres (« plus de N h » pour chaque tranche réglée, puis « plus de N h » : la référence réglée). [tranches] : celles
/// du réglage ([hosTranchesObservation]) ; à défaut, la graine. Code : `plus_reference`, `plus_<n>` (la plus haute tranche dépassée) ou `moins_<première tranche>`.
String hosTrancheObservation(int heures, int reference, {List<int>? tranches}) {
  if (heures > reference) return 'plus_reference';
  final t = tranches ?? hosTranchesObservation(null);
  for (final n in t.reversed) {
    if (heures > n) return 'plus_$n';
  }
  return t.isEmpty ? 'moins' : 'moins_${t.first}';
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// BLOC : SÉCURITÉ DES TRANSITIONS
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Les implants d'une intervention : `{designation, lot, quantite, par, le}`.
List<Map<String, Object?>> blocImplants(Map<String, Object?> intervention) => [
      for (final x in (intervention['implants'] is List ? intervention['implants'] as List : const [])) if (x is Map) x.cast<String, Object?>()
    ];

/// Le refus d'un implant SANS numéro de lot, ou sans désignation.
RefusProgrammationBloc? blocRefusImplant(Map<String, Object?> implant) {
  if (_t(implant['designation']).isEmpty) {
    return const RefusProgrammationBloc('IMPLANT_SANS_DESIGNATION', 'Le dispositif implanté n’est pas nommé.', 'Nommer le dispositif (article ou désignation du fabricant).');
  }
  if (_t(implant['lot']).isEmpty) {
    return RefusProgrammationBloc('LOT_IMPLANT_REQUIS', 'Le dispositif implantable « ${_t(implant['designation'])} » n’a pas de numéro de lot.',
        'Saisir le numéro de lot porté par l’étiquette du dispositif : il est obligatoire pour la traçabilité.');
  }
  return null;
}

/// La SÉCURITÉ d'une transition, en plus de [blocRefusTransition] : rend le refus nommé et, pour une urgence, les alertes (signalées, jamais refusées).
/// [cpa] : la CPA rattachée (la plus récente à la date de l'intervention), [checklistSortie] : la check-liste de sortie de salle du jour.
({RefusProgrammationBloc? refus, List<RefusProgrammationBloc> alertes}) blocSecuriteTransition(
  Map<String, Object?> intervention,
  String vers, {
  Map<String, Object?>? cpa,
  Map<String, Object?>? checklistSortie,
  required int cpaValiditeJours,
  bool exigerCpa = true,
  bool exigerChecklist = true,
}) {
  final urgence = intervention['urgence'] == true;
  // Direction, 08/12/2026 (nuit) : une exigence RÉGLÉE à « alerte » (graine) ne refuse jamais ; ses constats sont rendus en ALERTES, comme pour une urgence.
  final constats = <RefusProgrammationBloc>[];
  final alertesSeules = <RefusProgrammationBloc>[];
  if (vers == blocEtatEnCours) {
    final avant = constats.length;
    _constatsCpa(intervention, cpa, cpaValiditeJours, constats);
    if (!exigerCpa) alertesSeules.addAll(constats.sublist(avant));
    if (!exigerCpa) constats.removeRange(avant, constats.length);
  }
  if (vers == blocEtatTerminee) {
    for (final i in blocImplants(intervention)) {
      final r = blocRefusImplant(i);
      if (r != null) return (refus: r, alertes: const []);
    }
    final avant = constats.length;
    _constatsChecklist(checklistSortie, constats);
    if (!exigerChecklist) alertesSeules.addAll(constats.sublist(avant));
    if (!exigerChecklist) constats.removeRange(avant, constats.length);
  }
  if (constats.isEmpty) return (refus: null, alertes: alertesSeules);
  return urgence ? (refus: null, alertes: [...constats, ...alertesSeules]) : (refus: constats.first, alertes: alertesSeules);
}

/// Les constats sur la CPA au démarrage (absente, non apte, périmée).
void _constatsCpa(Map<String, Object?> intervention, Map<String, Object?>? cpa, int cpaValiditeJours, List<RefusProgrammationBloc> constats) {
  {
    if (cpa == null) {
      constats.add(const RefusProgrammationBloc('CPA_ABSENTE', 'Aucune consultation pré-anesthésique n’est rattachée à cette intervention.',
          'Faire la consultation pré-anesthésique, ou marquer l’intervention urgente.'));
    } else {
      final conclusion = _t(cpa['conclusion']);
      if (conclusion != blocConclusionsCpa[0] && conclusion != blocConclusionsCpa[1]) {
        constats.add(RefusProgrammationBloc('CPA_NON_APTE', 'La consultation pré-anesthésique conclut « ${conclusion.isEmpty ? 'sans conclusion' : conclusion} ».',
            'Obtenir une conclusion d’aptitude de l’anesthésiste, ou marquer l’intervention urgente.'));
      }
      final dCpa = DateTime.tryParse(_jour(cpa['date']));
      final dInt = DateTime.tryParse(_jour(intervention['date']));
      if (dCpa != null && dInt != null && dInt.difference(dCpa).inDays > cpaValiditeJours) {
        constats.add(RefusProgrammationBloc('CPA_PERIMEE', 'La consultation pré-anesthésique date du ${_jour(cpa['date'])} : plus de $cpaValiditeJours jours avant l’intervention.',
            'Refaire la consultation pré-anesthésique, ou marquer l’intervention urgente.'));
      }
    }
  }
}

/// Les constats sur la check-liste de sortie de salle (absente, comptage non conforme).
void _constatsChecklist(Map<String, Object?>? checklistSortie, List<RefusProgrammationBloc> constats) {
  if (checklistSortie == null) {
    constats.add(const RefusProgrammationBloc('CHECKLIST_SORTIE_ABSENTE', 'La check-liste de sortie de salle n’est pas remplie pour cette intervention.',
        'Remplir la check-liste de sortie (compte des compresses, aiguilles et instruments compris), ou marquer l’intervention urgente.'));
  } else {
    final coches = num.tryParse(_t(checklistSortie['coches'])) ?? 0;
    final total = num.tryParse(_t(checklistSortie['total'])) ?? 0;
    if (total == 0 || coches < total) {
      constats.add(RefusProgrammationBloc('COMPTAGE_NON_CONFORME', 'La check-liste de sortie ${_t(checklistSortie['reference'])} a ${total - coches} point(s) non vérifié(s) sur $total.',
          'Refaire le compte et remplir une check-liste de sortie complète, ou marquer l’intervention urgente.'));
    }
  }
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// TRANSFUSION : COMPATIBILITÉ ABO / RH
// ---------------------------------------------------------------------------------------------------------------------------------------------

const List<({String code, String libelle})> hosProduitsSanguins = [
  (code: 'cgr', libelle: 'Concentré de globules rouges (CGR)'),
  (code: 'pfc', libelle: 'Plasma frais congelé (PFC)'),
  (code: 'plaquettes', libelle: 'Concentré de plaquettes'),
];
const List<String> hosGroupesAbo = ['O', 'A', 'B', 'AB'];
const List<({String code, String libelle})> hosRhesus = [(code: 'pos', libelle: 'Rh positif'), (code: 'neg', libelle: 'Rh négatif')];

/// La table lue : produit → (groupe du patient → groupes de poche acceptés), produit → Rh négatif exigé.
({Map<String, Map<String, Set<String>>> abo, Set<String> rhNegExige}) hosLireCompatibilite(Object? reglage) {
  final abo = <String, Map<String, Set<String>>>{};
  final rh = <String>{};
  for (final e in _t(reglage).split(';')) {
    final kv = e.split('=');
    if (kv.length != 2) continue;
    final k = kv[0].trim().split('.');
    final v = {for (final x in kv[1].split(',')) x.trim().toUpperCase()}..remove('');
    if (k.length == 3 && k[0] == _prefixeRhesus && k[2] == 'neg' && v.contains('NEG')) {
      rh.add(k[1].toLowerCase());
    } else if (k.length == 2 && hosGroupesAbo.contains(k[1].toUpperCase())) {
      abo.putIfAbsent(k[0].toLowerCase(), () => {})[k[1].toUpperCase()] = v;
    }
  }
  return (abo: abo, rhNegExige: rh);
}

/// Le contrôle d'une transfusion AVANT son démarrage : refus nommé, ou `null`. [reglage] : la table en vigueur (vide : la graine).
/// [jour] : la date de la pose (AAAA-MM-JJ), comparée à la péremption de la poche.
RefusHosMat? hosRefusTransfusion(Map<String, Object?> v, {Object? reglage, required String jour}) {
  final produit = _t(v['produit']).toLowerCase();
  if (produit.isEmpty) return const RefusHosMat('PRODUIT_REQUIS', 'Le produit sanguin n’est pas dit.', 'Choisir CGR, PFC ou plaquettes.');
  if (_t(v['poche']).isEmpty) return const RefusHosMat('POCHE_REQUISE', 'Le numéro de la poche n’est pas saisi.', 'Saisir le numéro porté par l’étiquette de la poche.');
  final gp = _t(v['aboPatient']).toUpperCase(), gd = _t(v['aboPoche']).toUpperCase();
  final rp = _t(v['rhPatient']).toLowerCase(), rd = _t(v['rhPoche']).toLowerCase();
  if (!hosGroupesAbo.contains(gp) || !hosGroupesAbo.contains(gd) || rp.isEmpty || rd.isEmpty) {
    return const RefusHosMat('GROUPE_NON_RENSEIGNE', 'Les groupes ABO et Rh du patient et de la poche ne sont pas tous saisis.', 'Saisir les quatre valeurs, lues sur la carte de groupe et sur la poche.');
  }
  final p = _jour(v['peremption']);
  if (p.isNotEmpty && p.compareTo(jour) < 0) {
    return RefusHosMat('POCHE_PERIMEE', 'La poche ${_t(v['poche'])} est périmée depuis le $p.', 'Ne pas poser cette poche ; en demander une autre.');
  }
  final table = hosLireCompatibilite(_t(reglage).isEmpty ? hosCompatibiliteProposee : reglage);
  final acceptes = table.abo[produit]?[gp];
  if (acceptes != null && !acceptes.contains(gd)) {
    return RefusHosMat('ABO_INCOMPATIBLE', 'Poche du groupe $gd pour un patient du groupe $gp : incompatible pour ce produit (acceptés : ${acceptes.join(', ')}).',
        'Ne pas démarrer ; vérifier l’identité du patient et de la poche, appeler le médecin.');
  }
  if (table.rhNegExige.contains(produit) && rp == 'neg' && rd != 'neg') {
    return const RefusHosMat('RH_INCOMPATIBLE', 'Poche Rh positif pour un patient Rh négatif.', 'Ne pas démarrer ; demander une poche Rh négatif, appeler le médecin.');
  }
  if (!_vrai(v['controleUltime'])) {
    return const RefusHosMat('CONTROLE_ULTIME_REQUIS', 'Le contrôle ultime au lit du patient n’est pas validé.', 'Faire le contrôle ultime (concordance patient, poche, groupes), puis le cocher.');
  }
  return null;
}

/// Le produit est-il contrôlé par la table en vigueur ? (Sinon l'écran dit « groupe non contrôlé pour ce produit ».)
bool hosProduitControle(String produit, Object? reglage) =>
    hosLireCompatibilite(_t(reglage).isEmpty ? hosCompatibiliteProposee : reglage).abo.containsKey(produit.toLowerCase());

// ---------------------------------------------------------------------------------------------------------------------------------------------
// GLASGOW : BAISSE DEPUIS L'ÉVALUATION PRÉCÉDENTE
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Le motif d'alerte d'une BAISSE du score de Glasgow d'au moins [seuil] points depuis [precedent] (même patient), ou `null`.
String? hosChuteGlasgow(num score, num? precedent, int seuil) =>
    precedent != null && precedent - score >= seuil ? 'Baisse de ${precedent - score} point(s) depuis l’évaluation précédente ($precedent → $score)' : null;

/// L'évaluation PRÉCÉDENTE d'un patient (la plus récente avant [instant], archivées exclues), parmi [evaluations].
Map<String, Object?>? hosGlasgowPrecedent(Iterable<Map<String, Object?>> evaluations, Object? patientId, String instant, {Object? exclureId}) {
  Map<String, Object?>? best;
  for (final e in evaluations) {
    if (_t(e['patientId']) != _t(patientId) || _t(patientId).isEmpty || e['statut'] == 'archive') continue;
    if (exclureId != null && _t(e['id']) == _t(exclureId)) continue;
    final q = _t(e['dateHeure'] ?? e['date']);
    if (q.compareTo(instant) >= 0) continue;
    if (best == null || q.compareTo(_t(best['dateHeure'] ?? best['date'])) > 0) best = e;
  }
  return best;
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// ERRATUM DATÉ D'UN DOCUMENT VALIDÉ
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Les errata d'un document : `{texte, motif, par, le}` dans l'ordre d'écriture.
List<Map<String, Object?>> hosErrata(Map<String, Object?> f) => [
      for (final x in (f['errata'] is List ? f['errata'] as List : const [])) if (x is Map) x.cast<String, Object?>()
    ];

/// AJOUTER UN ERRATUM à un document VALIDÉ : le document ne change pas, l'erratum s'y ajoute (texte, motif, auteur, instant). Rend le patch (`errata` complété), ou le refus nommé.
/// [texteRiche] (RD-N76, 09/12/2026) : la correction mise en forme à l'éditeur riche, rangée à côté du texte brut.
({Map<String, Object?>? patch, RefusHosMat? refus}) hosAjouterErratum(Map<String, Object?> f,
    {required String texte, required String motif, required String agent, required DateTime maintenant, String texteRiche = ''}) {
  if (!hosDocumentVerrouille(f)) {
    return (patch: null, refus: const RefusHosMat('ERRATUM_SUR_BROUILLON', 'Le document n’est pas validé : il se corrige directement.', 'Modifier le document, puis le valider.'));
  }
  if (agent.trim().isEmpty) return (patch: null, refus: const RefusHosMat('ERRATUM_ANONYME', 'Aucun erratum n’est anonyme.', 'Ouvrir une session nominative.'));
  if (texte.trim().isEmpty) return (patch: null, refus: const RefusHosMat('ERRATUM_VIDE', 'L’erratum ne dit rien.', 'Écrire la correction.'));
  if (motif.trim().isEmpty) return (patch: null, refus: const RefusHosMat('ERRATUM_SANS_MOTIF', 'Un erratum se motive.', 'Dire pourquoi le document est corrigé.'));
  return (
    patch: {
      'errata': [
        ...hosErrata(f),
        {'texte': texte.trim(), 'motif': motif.trim(), 'par': agent.trim(), 'le': _iso(maintenant), if (texteRiche.trim().isNotEmpty) 'texteRiche': texteRiche},
      ],
    },
    refus: null
  );
}
