/// SOINS › « URGENCES & SANTÉ PUBLIQUE » (Direction, 08/12/2026, nuit, arbitré : `docs/prd/PROPOSITION-RUBANS-PARCOURS-2026-12-08.md` ; fiche de construction :
/// `docs/suivi/LOTS-ECRANS-2026-12-08.md`) : quatre écrans, quatre jeux de règles PURES.
///
///  * Urgences : le passage d'un patient (arrivée, box, médecin, premiers soins, décision : sortie, hospitalisation ou transfert). La priorité est celle du TRI
///    (`acc_jour.dart`), jamais une seconde grille. Une décision prise ne se réécrit plus.
///  * Maladies à déclaration obligatoire : la liste des maladies se LIT au référentiel des pathologies (case « déclaration obligatoire », fichier fourni par la clinique)
///    et, en attendant, à une liste de référence datée « proposition à valider par le médecin chef ». Les cas codés à la consultation sont PROPOSÉS, jamais déclarés à
///    la place du médecin. Marquer « transmise » est un geste réservé ; une déclaration transmise est intangible.
///  * Vaccinations (tous âges) : le registre des vaccinations, plus la LECTURE des vaccinations déjà saisies ailleurs (nouveau-né, spécialités) : aucun double registre.
///    Aucun calendrier n'est inventé : la date du rappel se saisit, la liste des vaccins est « à valider par le médecin chef ».
///  * Suivi des maladies chroniques : l'inscription d'un patient, sa prochaine visite, la sortie motivée. Les visites se LISENT aux consultations (aucune saisie en double) ;
///    « perdu de vue » se lit d'un délai réglé (proposition à valider par le médecin chef).
///
/// Un refus se nomme (code, motif, geste). Rien n'est supprimé (RG-14).
library;

import '../hospitalisation/hos_passerelles.dart' show RefusHosMat;
import 'acc_jour.dart' show accPrioritesTri;

typedef FicheUsp = Map<String, Object?>;

String _t(Object? v) => '${v ?? ''}'.trim();
bool _archive(FicheUsp f) => f['statut'] == 'archive' || f['archive'] == true;
String _jour(Object? v) {
  final s = _t(v);
  return s.length >= 10 ? s.substring(0, 10) : s;
}

DateTime? _date(Object? v) => DateTime.tryParse(_t(v));

// ---------------------------------------------------------------------------------------------------------------------------------------------
// PARAMÈTRES (définitions, graines et sources dans `parametres/definitions.dart`)
// ---------------------------------------------------------------------------------------------------------------------------------------------

const String cleUrgBox = 'listes.m2.boxUrgences';
const String cleMdoMaladies = 'listes.m2.maladiesDeclarationObligatoire';
const String cleVacVaccins = 'listes.m2.vaccinsTousAges';
const String cleVacDoses = 'listes.m2.dosesVaccin';
const String cleChrMaladies = 'listes.m2.maladiesChroniquesSuivies';
const String cleChrPerduDeVueJours = 'consultation.chroniquePerduDeVueJours';

// ---------------------------------------------------------------------------------------------------------------------------------------------
// 1. URGENCES
// ---------------------------------------------------------------------------------------------------------------------------------------------

const String urgAttenteMedecin = 'attente_medecin';
const String urgPrisEnCharge = 'pris_en_charge';
const String urgDecide = 'decide';

const List<({String code, String libelle})> urgEtats = [
  (code: urgAttenteMedecin, libelle: 'En attente du médecin'),
  (code: urgPrisEnCharge, libelle: 'Pris en charge'),
  (code: urgDecide, libelle: 'Décision prise'),
];

const String urgSortie = 'sortie';
const String urgHospitalisation = 'hospitalisation';
const String urgTransfert = 'transfert';

const List<({String code, String libelle})> urgDecisions = [
  (code: urgSortie, libelle: 'Sortie'),
  (code: urgHospitalisation, libelle: 'Hospitalisation'),
  (code: urgTransfert, libelle: 'Transfert vers un autre établissement'),
];

String urgLibelleEtat(String c) => urgEtats.where((e) => e.code == c).map((e) => e.libelle).firstOrNull ?? c;
String urgLibelleDecision(String c) => urgDecisions.where((e) => e.code == c).map((e) => e.libelle).firstOrNull ?? c;

/// L'ÉTAT d'un passage : décision prise ; sinon pris en charge dès qu'un médecin est nommé ; sinon en attente du médecin.
String urgEtat(FicheUsp p) {
  if (_t(p['decision']).isNotEmpty) return urgDecide;
  if (_t(p['medecin']).isNotEmpty) return urgPrisEnCharge;
  return urgAttenteMedecin;
}

/// Les passages PRÉSENTS : non archivés, sans décision.
List<FicheUsp> urgPresents(Iterable<FicheUsp> passages) => [for (final p in passages) if (!_archive(p) && urgEtat(p) != urgDecide) p];

/// Les box occupés par un passage présent (hors [sauf]).
Set<String> urgBoxOccupes(Iterable<FicheUsp> passages, {String? sauf}) => {
      for (final p in urgPresents(passages))
        if (_t(p['box']).isNotEmpty && _t(p['id']) != (sauf ?? '')) _t(p['box'])
    };

/// La durée du passage en minutes (arrivée → décision), `null` tant qu'il n'y a pas de décision ou si une date est illisible.
int? urgDureeMinutes(FicheUsp p) {
  final a = _date(p['dateHeure']), d = _date(p['decisionLe']);
  if (a == null || d == null || urgEtat(p) != urgDecide) return null;
  final m = d.difference(a).inMinutes;
  return m < 0 ? null : m;
}

/// La DURÉE MOYENNE des passages décidés (minutes, arrondie) ; `null` = non calculable (aucun passage décidé lisible), jamais zéro.
int? urgDureeMoyenne(Iterable<FicheUsp> passages) {
  final l = [for (final p in passages) if (!_archive(p)) urgDureeMinutes(p)].whereType<int>().toList();
  if (l.isEmpty) return null;
  return (l.fold<int>(0, (a, b) => a + b) / l.length).round();
}

/// Le refus d'une ARRIVÉE, ou `null` : motif écrit, priorité de la grille de tri.
RefusHosMat? urgRefusArrivee({required String motif, required String priorite}) {
  if (motif.trim().isEmpty) return const RefusHosMat('URG_MOTIF_REQUIS', 'Le motif de l’arrivée aux urgences n’est pas écrit.', 'Écrire le motif.');
  if (!accPrioritesTri.any((p) => p.code == priorite)) {
    return const RefusHosMat('URG_PRIORITE_INCONNUE', 'La priorité n’est pas une priorité de la grille de tri.', 'Choisir la priorité.');
  }
  return null;
}

RefusHosMat? _decide(FicheUsp p) =>
    urgEtat(p) == urgDecide ? const RefusHosMat('URG_DEJA_DECIDE', 'La décision de ce passage est prise : il ne se modifie plus.', 'Ouvrir un nouveau passage si le patient revient.') : null;

/// Le refus d'ATTRIBUER un box, ou `null` : passage décidé, box hors de la liste réglée, box occupé par un autre passage présent.
RefusHosMat? urgRefusBox(FicheUsp p, String box, {required List<String> boxes, required Set<String> occupes}) {
  final d = _decide(p);
  if (d != null) return d;
  if (!boxes.contains(box.trim())) return const RefusHosMat('URG_BOX_INCONNU', 'Ce box n’est pas dans la liste des box des urgences.', 'Choisir un box de la liste (réglable).');
  if (occupes.contains(box.trim())) return RefusHosMat('URG_BOX_OCCUPE', 'Le box « ${box.trim()} » est occupé par un autre patient présent.', 'Choisir un box libre.');
  return null;
}

/// Le refus d'un PREMIER SOIN, ou `null`.
RefusHosMat? urgRefusPremiersSoins(FicheUsp p, String acte) {
  final d = _decide(p);
  if (d != null) return d;
  if (acte.trim().isEmpty) return const RefusHosMat('URG_SOIN_VIDE', 'Le soin donné n’est pas décrit.', 'Décrire le soin.');
  return null;
}

/// Le refus d'une DÉCISION, ou `null` : passage déjà décidé, décision inconnue, médecin non nommé, transfert sans établissement d'accueil.
RefusHosMat? urgRefusDecision(FicheUsp p, {required String decision, required String medecin, String destination = ''}) {
  final d = _decide(p);
  if (d != null) return d;
  if (!urgDecisions.any((x) => x.code == decision)) {
    return const RefusHosMat('URG_DECISION_INCONNUE', 'La décision est une sortie, une hospitalisation ou un transfert.', 'Choisir la décision.');
  }
  if (medecin.trim().isEmpty) return const RefusHosMat('URG_MEDECIN_REQUIS', 'La décision est prise par un médecin nommé.', 'Nommer le médecin qui décide.');
  if (decision == urgTransfert && destination.trim().isEmpty) {
    return const RefusHosMat('URG_TRANSFERT_DESTINATION', 'Un transfert nomme l’établissement d’accueil.', 'Écrire l’établissement d’accueil.');
  }
  return null;
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// 2. MALADIES À DÉCLARATION OBLIGATOIRE
// ---------------------------------------------------------------------------------------------------------------------------------------------

const String mdoACompleter = 'a_completer';
const String mdoATransmettre = 'a_transmettre';
const String mdoTransmise = 'transmise';

const List<({String code, String libelle})> mdoStatuts = [
  (code: mdoACompleter, libelle: 'Fiche à compléter'),
  (code: mdoATransmettre, libelle: 'À transmettre'),
  (code: mdoTransmise, libelle: 'Transmise'),
];

String mdoLibelleStatut(String c) => mdoStatuts.where((e) => e.code == c).map((e) => e.libelle).firstOrNull ?? c;

/// La classification d'un cas déclaré.
const List<({String code, String libelle})> mdoClassifications = [
  (code: 'suspect', libelle: 'Cas suspect'),
  (code: 'probable', libelle: 'Cas probable'),
  (code: 'confirme', libelle: 'Cas confirmé'),
];

String mdoLibelleClassification(String c) => mdoClassifications.where((e) => e.code == c).map((e) => e.libelle).firstOrNull ?? c;

/// LES MALADIES À DÉCLARATION OBLIGATOIRE : d'abord celles du RÉFÉRENTIEL DES PATHOLOGIES cochées « déclaration obligatoire » (libellé), puis celles de la liste de
/// référence ([liste], à valider par le médecin chef) qui n'y sont pas déjà (comparaison sans casse). Une pathologie archivée ne compte pas.
List<String> mdoMaladies(Iterable<FicheUsp> referentiel, List<String> liste) {
  final out = <String>[];
  final vus = <String>{};
  for (final p in referentiel) {
    if (_archive(p) || p['notifiable'] != true) continue;
    final l = _t(p['libelle']);
    if (l.isNotEmpty && vus.add(l.toLowerCase())) out.add(l);
  }
  for (final l in liste) {
    if (l.trim().isNotEmpty && vus.add(l.trim().toLowerCase())) out.add(l.trim());
  }
  return out;
}

/// LA SEMAINE ISO d'une date (« 2026-S50 ») ; vide si la date est illisible.
String mdoSemaine(Object? date) {
  final j = _jour(date);
  final d = DateTime.tryParse(j);
  if (d == null) return '';
  final jour = DateTime.utc(d.year, d.month, d.day);
  final jeudi = jour.add(Duration(days: DateTime.thursday - jour.weekday));
  final premier = DateTime.utc(jeudi.year, 1, 1);
  final semaine = (jeudi.difference(premier).inDays ~/ 7) + 1;
  return '${jeudi.year}-S${semaine.toString().padLeft(2, '0')}';
}

/// Les champs qu'une fiche de déclaration doit porter avant d'être transmise : (champ, libellé).
const List<(String, String)> mdoChampsFiche = [
  ('maladie', 'la maladie'),
  ('patient', 'le patient'),
  ('dateDebutSignes', 'la date de début des signes'),
  ('classification', 'la classification du cas'),
];

/// Les champs manquants de la fiche (libellés), vide si elle est complète.
List<String> mdoChampsManquants(FicheUsp d) => [for (final c in mdoChampsFiche) if (_t(d[c.$1]).isEmpty) c.$2];

/// Le STATUT d'une déclaration : transmise si elle porte sa transmission ; sinon à transmettre si la fiche est complète ; sinon à compléter.
String mdoStatut(FicheUsp d) {
  if (_t(d['transmiseLe']).isNotEmpty) return mdoTransmise;
  return mdoChampsManquants(d).isEmpty ? mdoATransmettre : mdoACompleter;
}

/// Le refus d'une DÉCLARATION, ou `null` : maladie connue (référentiel ou liste), patient nommé.
RefusHosMat? mdoRefusDeclarer({required String maladie, required String patient, required List<String> maladies}) {
  if (maladie.trim().isEmpty || !maladies.any((m) => m.toLowerCase() == maladie.trim().toLowerCase())) {
    return const RefusHosMat('MDO_MALADIE_INCONNUE', 'La maladie n’est pas une maladie à déclaration obligatoire du référentiel ou de la liste réglée.', 'Choisir la maladie dans la liste.');
  }
  if (patient.trim().isEmpty) return const RefusHosMat('MDO_PATIENT_REQUIS', 'Une déclaration nomme le patient (son dossier).', 'Choisir le patient.');
  return null;
}

/// Le refus de COMPLÉTER une déclaration, ou `null` : une déclaration transmise est intangible.
RefusHosMat? mdoRefusCompleter(FicheUsp d) => mdoStatut(d) == mdoTransmise
    ? const RefusHosMat('MDO_TRANSMISE_INTANGIBLE', 'Cette déclaration est transmise : elle ne se modifie plus.', 'Déclarer un complément par une nouvelle déclaration si l’état du cas a changé.')
    : null;

/// Le refus de MARQUER « TRANSMISE », ou `null` : déjà transmise, fiche incomplète (manquants nommés), moyen de transmission non dit.
RefusHosMat? mdoRefusTransmettre(FicheUsp d, {required String moyen}) {
  if (mdoStatut(d) == mdoTransmise) return const RefusHosMat('MDO_DEJA_TRANSMISE', 'Cette déclaration est déjà marquée transmise.', 'Aucun geste : la transmission est enregistrée.');
  final manque = mdoChampsManquants(d);
  if (manque.isNotEmpty) return RefusHosMat('MDO_FICHE_INCOMPLETE', 'La fiche ne porte pas ${manque.join(', ')}.', 'Compléter la fiche avant de la marquer transmise.');
  if (moyen.trim().isEmpty) return const RefusHosMat('MDO_MOYEN_REQUIS', 'Le moyen de transmission n’est pas dit.', 'Écrire comment la déclaration a été transmise.');
  return null;
}

/// Les CONSULTATIONS À DÉCLARER : non archivées, dont la pathologie principale (premier code du référentiel, sinon le diagnostic codé) est cochée « déclaration
/// obligatoire » au référentiel, et qu'aucune déclaration (même archivée) ne cite encore (`consultationId`). PROPOSÉES au médecin, jamais déclarées à sa place.
List<FicheUsp> mdoConsultationsADeclarer(Iterable<FicheUsp> consultations, Iterable<FicheUsp> referentiel, Iterable<FicheUsp> declarations) {
  final notifiables = {for (final p in referentiel) if (!_archive(p) && p['notifiable'] == true) _t(p['code'])};
  final deja = {for (final d in declarations) _t(d['consultationId'])}..remove('');
  final out = <FicheUsp>[];
  for (final c in consultations) {
    if (_archive(c) || deja.contains(_t(c['id']))) continue;
    final codes = [for (final x in (c['pathologies'] as List? ?? const [])) '$x'];
    final code = codes.isNotEmpty ? codes.first : _t(c['diagnosticCode']);
    if (code.isNotEmpty && notifiables.contains(code)) out.add(c);
  }
  return out;
}

/// Le libellé de la pathologie notifiable d'une consultation (le référentiel), vide sinon.
String mdoMaladieDeConsultation(FicheUsp c, Iterable<FicheUsp> referentiel) {
  final codes = [for (final x in (c['pathologies'] as List? ?? const [])) '$x'];
  final code = codes.isNotEmpty ? codes.first : _t(c['diagnosticCode']);
  return _t(referentiel.where((p) => _t(p['code']) == code && !_archive(p)).firstOrNull?['libelle']);
}

/// LE REGISTRE HEBDOMADAIRE : pour la [semaine], le nombre de cas par maladie (déclarations non archivées), de la plus fréquente à la moins fréquente.
List<({String maladie, int cas, int transmis})> mdoRegistreHebdomadaire(Iterable<FicheUsp> declarations, String semaine) {
  final par = <String, ({int cas, int transmis})>{};
  for (final d in declarations) {
    if (_archive(d) || mdoSemaine(d['dateHeure']) != semaine) continue;
    final m = _t(d['maladie']);
    final x = par[m] ?? (cas: 0, transmis: 0);
    par[m] = (cas: x.cas + 1, transmis: x.transmis + (mdoStatut(d) == mdoTransmise ? 1 : 0));
  }
  final l = [for (final e in par.entries) (maladie: e.key, cas: e.value.cas, transmis: e.value.transmis)];
  l.sort((a, b) => b.cas != a.cas ? b.cas.compareTo(a.cas) : a.maladie.compareTo(b.maladie));
  return l;
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// 3. VACCINATIONS (TOUS ÂGES)
// ---------------------------------------------------------------------------------------------------------------------------------------------

const String vacFait = 'fait';
const String vacReporte = 'reporte';

const List<({String code, String libelle})> vacStatuts = [(code: vacFait, libelle: 'Fait'), (code: vacReporte, libelle: 'Reporté')];

const String vacRappelSans = 'sans_rappel';
const String vacRappelAVenir = 'a_venir';
const String vacRappelDuMois = 'du_ce_mois';
const String vacRappelEnRetard = 'en_retard';
const String vacRappelFait = 'fait';

const List<({String code, String libelle})> vacEtatsRappel = [
  (code: vacRappelEnRetard, libelle: 'Rappel en retard'),
  (code: vacRappelDuMois, libelle: 'Rappel dû ce mois'),
  (code: vacRappelAVenir, libelle: 'Rappel à venir'),
  (code: vacRappelFait, libelle: 'Rappel fait'),
  (code: vacRappelSans, libelle: 'Sans rappel'),
];

String vacLibelleRappel(String c) => vacEtatsRappel.where((e) => e.code == c).map((e) => e.libelle).firstOrNull ?? c;

/// Le refus d'une SAISIE de vaccination, ou `null`. Fait : vaccin, date (pas dans le futur), numéro de lot ; rappel éventuel APRÈS la date. Reporté : motif et nouvelle date à venir.
RefusHosMat? vacRefusSaisie(
    {required String statut, required String vaccin, required String patient, String date = '', String lot = '', String rappel = '', String motif = '', required String jour}) {
  if (patient.trim().isEmpty) return const RefusHosMat('VAC_PATIENT_REQUIS', 'La vaccination nomme le patient (son dossier).', 'Choisir le patient.');
  if (vaccin.trim().isEmpty) return const RefusHosMat('VAC_VACCIN_REQUIS', 'Le vaccin n’est pas choisi.', 'Choisir le vaccin.');
  if (statut == vacFait) {
    if (date.trim().isEmpty) return const RefusHosMat('VAC_DATE_REQUISE', 'Une vaccination faite porte sa date.', 'Saisir la date d’administration.');
    if (_jour(date).compareTo(jour) > 0) return const RefusHosMat('VAC_DATE_FUTURE', 'La date d’administration est dans le futur.', 'Corriger la date.');
    if (lot.trim().isEmpty) return const RefusHosMat('VAC_LOT_REQUIS', 'Une vaccination faite porte le numéro de lot du produit (traçabilité).', 'Saisir le numéro de lot.');
    if (rappel.trim().isNotEmpty && _jour(rappel).compareTo(_jour(date)) <= 0) {
      return const RefusHosMat('VAC_RAPPEL_AVANT', 'La date du rappel n’est pas après la date d’administration.', 'Corriger la date du rappel, ou la laisser vide.');
    }
    return null;
  }
  if (statut == vacReporte) {
    if (motif.trim().isEmpty) return const RefusHosMat('VAC_MOTIF_REQUIS', 'Une vaccination reportée porte son motif.', 'Écrire le motif du report.');
    if (rappel.trim().isEmpty || _jour(rappel).compareTo(jour) <= 0) {
      return const RefusHosMat('VAC_REPORT_DATE', 'Le report fixe une nouvelle date à venir.', 'Saisir la nouvelle date (après aujourd’hui).');
    }
    return null;
  }
  return const RefusHosMat('VAC_STATUT_INCONNU', 'Une vaccination est « faite » ou « reportée ».', 'Choisir le statut.');
}

/// Le refus de REPORTER le rappel d'une vaccination, ou `null` : la vaccination porte un rappel, la nouvelle date est à venir, le motif est écrit.
RefusHosMat? vacRefusReporter(FicheUsp v, {required String nouvelleDate, required String motif, required String jour}) {
  if (_t(v['rappel']).isEmpty) return const RefusHosMat('VAC_SANS_RAPPEL', 'Cette vaccination ne porte pas de rappel à reporter.', 'Enregistrer une nouvelle vaccination.');
  if (motif.trim().isEmpty) return const RefusHosMat('VAC_MOTIF_REQUIS', 'Un report porte son motif.', 'Écrire le motif du report.');
  if (nouvelleDate.trim().isEmpty || _jour(nouvelleDate).compareTo(jour) <= 0) {
    return const RefusHosMat('VAC_REPORT_DATE', 'Le report fixe une nouvelle date à venir.', 'Saisir la nouvelle date (après aujourd’hui).');
  }
  return null;
}

/// L'ÉTAT DU RAPPEL d'une vaccination au [jour] (« AAAA-MM-JJ ») : fait si une vaccination PLUS RÉCENTE du même vaccin existe pour le patient dans [toutes] ; sinon
/// en retard (date passée), dû ce mois (dans le mois du jour), à venir ; sans rappel si aucune date n'est saisie (aucun calendrier n'est inventé).
String vacEtatRappel(FicheUsp v, Iterable<FicheUsp> toutes, String jour) {
  final r = _jour(v['rappel']);
  if (r.isEmpty) return vacRappelSans;
  final patient = _t(v['patientCode']), vaccin = _t(v['vaccin']).toLowerCase(), date = _jour(v['date']);
  final suite = toutes.any((x) =>
      !_archive(x) &&
      _t(x['id']) != _t(v['id']) &&
      _t(x['statut']) == vacFait &&
      _t(x['patientCode']) == patient &&
      _t(x['vaccin']).toLowerCase() == vaccin &&
      _jour(x['date']).compareTo(date) > 0);
  if (suite) return vacRappelFait;
  if (r.compareTo(jour) < 0) return vacRappelEnRetard;
  if (r.length >= 7 && jour.length >= 7 && r.substring(0, 7) == jour.substring(0, 7)) return vacRappelDuMois;
  return vacRappelAVenir;
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// 4. SUIVI DES MALADIES CHRONIQUES
// ---------------------------------------------------------------------------------------------------------------------------------------------

const String chrActif = 'actif';
const String chrSorti = 'sorti';

/// La DERNIÈRE VISITE d'un suivi : la date (« AAAA-MM-JJ ») de la consultation non archivée la plus récente du patient, vide sinon. Les visites se lisent aux
/// consultations ; rien ne se saisit en double.
String chrDerniereVisite(FicheUsp suivi, Iterable<FicheUsp> consultations) {
  final code = _t(suivi['patientCode']), id = _t(suivi['patientId']);
  var d = '';
  for (final c in consultations) {
    if (_archive(c)) continue;
    final meme = (code.isNotEmpty && _t(c['patientCode']) == code) || (id.isNotEmpty && _t(c['patientId']) == id);
    if (!meme) continue;
    final j = _jour(c['date']);
    if (j.compareTo(d) > 0) d = j;
  }
  return d;
}

/// Le suivi est-il PERDU DE VUE au [jour] ? Suivi actif dont la date de référence (prochaine visite planifiée, sinon dernière visite) est dépassée de plus de [delaiJours].
/// Sans aucune date : non (rien ne se devine).
bool chrPerduDeVue(FicheUsp suivi, {required String derniereVisite, required String jour, required int delaiJours}) {
  if (_archive(suivi) || _t(suivi['etat']) == chrSorti) return false;
  final ref = _jour(suivi['prochaineVisite']).isNotEmpty ? _jour(suivi['prochaineVisite']) : derniereVisite;
  final r = DateTime.tryParse(ref), j = DateTime.tryParse(jour);
  if (r == null || j == null) return false;
  // Une visite faite APRÈS la prochaine visite prévue la rattrape.
  if (_jour(suivi['prochaineVisite']).isNotEmpty && derniereVisite.compareTo(_jour(suivi['prochaineVisite'])) >= 0) return false;
  return j.difference(r).inDays > delaiJours;
}

/// Le refus d'une INSCRIPTION, ou `null` : patient, maladie, et pas déjà un suivi actif du patient pour la même maladie.
RefusHosMat? chrRefusInscrire({required String patientCode, required String maladie, required Iterable<FicheUsp> suivis}) {
  if (patientCode.trim().isEmpty) return const RefusHosMat('CHR_PATIENT_REQUIS', 'L’inscription nomme le patient (son dossier).', 'Choisir le patient.');
  if (maladie.trim().isEmpty) return const RefusHosMat('CHR_MALADIE_REQUISE', 'La maladie suivie n’est pas choisie.', 'Choisir la maladie.');
  final deja = suivis.any((s) =>
      !_archive(s) && _t(s['etat']) != chrSorti && _t(s['patientCode']) == patientCode.trim() && _t(s['maladie']).toLowerCase() == maladie.trim().toLowerCase());
  if (deja) return const RefusHosMat('CHR_DEJA_SUIVI', 'Ce patient est déjà suivi pour cette maladie.', 'Planifier sa prochaine visite sur le suivi existant.');
  return null;
}

RefusHosMat? _sorti(FicheUsp s) =>
    _t(s['etat']) == chrSorti ? const RefusHosMat('CHR_SORTI', 'Ce patient est sorti du suivi.', 'Le réinscrire s’il reprend le suivi.') : null;

/// Le refus de PLANIFIER la prochaine visite, ou `null` : suivi actif, date à venir (au plus tôt aujourd'hui).
RefusHosMat? chrRefusPlanifier(FicheUsp s, {required String date, required String jour}) {
  final x = _sorti(s);
  if (x != null) return x;
  if (date.trim().isEmpty || _jour(date).compareTo(jour) < 0) {
    return const RefusHosMat('CHR_DATE_PASSEE', 'La prochaine visite n’est pas à venir.', 'Choisir une date à partir d’aujourd’hui.');
  }
  return null;
}

/// Le refus de SORTIR du suivi, ou `null` : suivi actif, motif écrit.
RefusHosMat? chrRefusSortir(FicheUsp s, {required String motif}) {
  final x = _sorti(s);
  if (x != null) return x;
  if (motif.trim().isEmpty) return const RefusHosMat('CHR_SORTIE_MOTIF', 'La sortie du suivi porte son motif.', 'Écrire le motif (guéri, transféré, décédé, refus…).');
  return null;
}

/// Les VISITES DU MOIS ([mois] « AAAA-MM ») : les consultations non archivées des patients suivis (suivis actifs) faites ce mois-là.
int chrVisitesDuMois(Iterable<FicheUsp> suivis, Iterable<FicheUsp> consultations, String mois) {
  final codes = {for (final s in suivis) if (!_archive(s) && _t(s['etat']) != chrSorti) _t(s['patientCode'])}..remove('');
  return consultations.where((c) => !_archive(c) && codes.contains(_t(c['patientCode'])) && _jour(c['date']).startsWith(mois)).length;
}

/// Les patients dont le DOSSIER déclare une maladie chronique (champ `maladiesChroniques`, liste ou texte « ; ») sans suivi actif : (patient, maladies). Proposés à l'inscription.
List<(FicheUsp, List<String>)> chrPatientsSansSuivi(Iterable<FicheUsp> patients, Iterable<FicheUsp> suivis) {
  final suivisActifs = {for (final s in suivis) if (!_archive(s) && _t(s['etat']) != chrSorti) _t(s['patientCode'])};
  final out = <(FicheUsp, List<String>)>[];
  for (final p in patients) {
    if (_archive(p) || suivisActifs.contains(_t(p['code']))) continue;
    final v = p['maladiesChroniques'];
    final l = v is List ? [for (final x in v) _t(x)] : _t(v).split(';').map((x) => x.trim()).toList();
    final m = [for (final x in l) if (x.isNotEmpty) x];
    if (m.isNotEmpty) out.add((p, m));
  }
  return out;
}
