/// ADMINISTRATION › DIRECTION & SECRÉTARIAT : « Événements indésirables » (lot 2 des écrans décidés par la Direction le 08/12/2026 ; fiche :
/// `docs/suivi/LOTS-ECRANS-2026-12-08.md`, RD-L2-12).
///
/// Un événement indésirable (chute, erreur médicamenteuse, infection associée aux soins…) se DÉCLARE par tout agent, s'ANALYSE (causes), reçoit une ACTION CORRECTIVE
/// (responsable, échéance), puis se CLÔT (geste réservé, conclusion obligatoire). La typologie, l'échelle de gravité et les gravités dites « graves » sont des
/// PARAMÈTRES datés, « proposition à valider par le médecin chef et la Direction » : aucune classification officielle n'est inventée. Rien ne se supprime (RG-14).
///
/// Fonctions PURES ; un refus se nomme (code, motif, geste).
library;

import '../hospitalisation/hos_passerelles.dart' show RefusHosMat;

typedef FicheEi = Map<String, Object?>;

String _t(Object? v) => '${v ?? ''}'.trim();
String _jour(Object? v) {
  final s = _t(v);
  return s.length >= 10 ? s.substring(0, 10) : s;
}

const String cleEiTypes = 'listes.m13.typesEvenementIndesirable';
const String cleEiGravites = 'listes.m13.gravitesEvenementIndesirable';
const String cleEiGravitesGraves = 'qualite.evenementsIndesirablesGravitesGraves';

const String eiDeclare = 'declare';
const String eiAnalyse = 'analyse';
const String eiAction = 'action';
const String eiClos = 'clos';

const List<({String code, String libelle})> eiStatuts = [
  (code: eiDeclare, libelle: 'Déclaré'),
  (code: eiAnalyse, libelle: 'Analysé'),
  (code: eiAction, libelle: 'Action corrective engagée'),
  (code: eiClos, libelle: 'Clos'),
];

String eiLibelleStatut(String c) => eiStatuts.where((e) => e.code == c).map((e) => e.libelle).firstOrNull ?? c;

/// L'ÉTAT d'un événement, lu de ses dates : clos, action engagée, analysé, sinon déclaré.
String eiEtat(FicheEi e) {
  if (_t(e['closLe']).isNotEmpty) return eiClos;
  if (_t(e['actionLe']).isNotEmpty) return eiAction;
  if (_t(e['analyseLe']).isNotEmpty) return eiAnalyse;
  return eiDeclare;
}

/// Les codes de gravité dits « graves », lus d'un réglage (« grave; critique »).
List<String> eiGravitesGravesDe(Object? reglage) => [for (final x in _t(reglage).split(';')) if (x.trim().isNotEmpty) x.trim()];

/// L'événement est-il GRAVE (sa gravité parmi [graves]) ?
bool eiEstGrave(FicheEi e, List<String> graves) => graves.contains(_t(e['gravite']));

/// Le refus d'une DÉCLARATION, ou `null` : type, gravité, service, date (ni vide ni future), description (dix caractères au moins).
RefusHosMat? eiRefusDeclaration(FicheEi e, {required String jour}) {
  if (_t(e['type']).isEmpty) return const RefusHosMat('EI_TYPE_REQUIS', 'L’événement ne dit pas son type.', 'Choisir le type d’événement.');
  if (_t(e['gravite']).isEmpty) return const RefusHosMat('EI_GRAVITE_REQUISE', 'L’événement ne dit pas sa gravité.', 'Choisir la gravité.');
  if (_t(e['service']).isEmpty) return const RefusHosMat('EI_SERVICE_REQUIS', 'L’événement ne nomme pas le service où il a eu lieu.', 'Choisir le service.');
  final d = _jour(e['dateEvenement']);
  if (d.isEmpty || d.compareTo(jour) > 0) return const RefusHosMat('EI_DATE', 'La date de l’événement est vide ou future.', 'Corriger la date.');
  if (_t(e['description']).length < 10) return const RefusHosMat('EI_DESCRIPTION', 'La description de l’événement est trop courte (dix caractères au moins).', 'Décrire ce qui s’est passé.');
  return null;
}

/// Le refus d'ANALYSER, ou `null` : événement non clos, analyse écrite (dix caractères au moins).
RefusHosMat? eiRefusAnalyser(FicheEi e, String analyse) {
  if (eiEtat(e) == eiClos) return const RefusHosMat('EI_CLOS', 'Cet événement est clos : il ne se modifie plus.', 'Déclarer un nouvel événement si besoin.');
  if (analyse.trim().length < 10) return const RefusHosMat('EI_ANALYSE_REQUISE', 'L’analyse dit les causes (dix caractères au moins).', 'Écrire l’analyse des causes.');
  return null;
}

/// Le refus d'une ACTION CORRECTIVE, ou `null` : événement analysé et non clos, action et responsable écrits, échéance lisible et pas avant le [jour].
RefusHosMat? eiRefusAction(FicheEi e, {required String action, required String responsable, required String echeance, required String jour}) {
  final s = eiEtat(e);
  if (s == eiClos) return const RefusHosMat('EI_CLOS', 'Cet événement est clos : il ne se modifie plus.', 'Déclarer un nouvel événement si besoin.');
  if (s == eiDeclare) return const RefusHosMat('EI_NON_ANALYSE', 'L’action corrective suit l’analyse des causes.', 'Analyser l’événement d’abord.');
  if (action.trim().isEmpty) return const RefusHosMat('EI_ACTION_REQUISE', 'L’action corrective n’est pas décrite.', 'Décrire l’action corrective.');
  if (responsable.trim().isEmpty) return const RefusHosMat('EI_RESPONSABLE_REQUIS', 'L’action corrective n’a pas de responsable.', 'Nommer le responsable de l’action.');
  final d = _jour(echeance);
  if (DateTime.tryParse(d) == null || d.compareTo(jour) < 0) return const RefusHosMat('EI_ECHEANCE', 'L’échéance de l’action est vide ou passée.', 'Choisir une échéance à venir.');
  return null;
}

/// Le refus de CLORE (geste réservé), ou `null` : action corrective engagée, conclusion écrite.
RefusHosMat? eiRefusClore(FicheEi e, String conclusion) {
  final s = eiEtat(e);
  if (s == eiClos) return const RefusHosMat('EI_CLOS', 'Cet événement est déjà clos.', 'Aucun geste.');
  if (s != eiAction) return const RefusHosMat('EI_SANS_ACTION', 'Un événement se clôt quand son action corrective est engagée.', 'Analyser, puis engager l’action corrective.');
  if (conclusion.trim().length < 3) return const RefusHosMat('EI_CONCLUSION_REQUISE', 'La clôture porte sa conclusion.', 'Écrire la conclusion (efficacité de l’action).');
  return null;
}
