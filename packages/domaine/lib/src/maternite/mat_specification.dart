/// MATERNITÉ : RÈGLES DE LA SPÉCIFICATION DU 08/12/2026 (Direction, 14 écrans, deux versions remises le même jour). Règles PURES : un dossier obstétrical actif par
/// patiente, date prévue d'accouchement par la durée de référence RÉGLÉE (jamais écrite ici), catégories et suites d'un décès, registre des avortements et soins après
/// avortement (SAA), alerte de suspicion de pré-éclampsie lue sur les bornes vitales en vigueur, échéances de CPoN. Un refus se nomme (code, motif, geste) ; aucune
/// valeur médicale n'est inventée : ce qui n'a pas de source est un paramètre « à valider ».
library;

import '../hospitalisation/hos_passerelles.dart' show RefusHosMat;
import '../parametres/parametres.dart' show DefinitionParametre, TypeParametre, adopteALInstallation;
import '../specialites/spec_socle.dart' show specTermeGrossesse;
import '../sync/tout_synchroniser.dart' show cleTaillePlageSecoursRegistres, taillePlageSecoursRegistresGraine;

String _t(Object? v) => '${v ?? ''}'.trim();
bool _archive(Map<String, Object?> f) => f['statut'] == 'archive' || f['archive'] == true;

// ---------------------------------------------------------------------------------------------------------------------------------------------
// DOSSIER OBSTÉTRICAL : UN SEUL ACTIF PAR PATIENTE
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Les états d'un dossier obstétrical (spécification du 08/12/2026) : « suivi » (En cours), « accouchee », « interrompue » (Interrompue / Avortement), « clos » (Clôturée).
/// Les trois codes d'avant (`suivi`, `accouchee`, `clos`) gardent leur sens ; « interrompue » s'ajoute.
const List<({String code, String libelle})> matEtatsDossier = [
  (code: 'suivi', libelle: 'En cours'),
  (code: 'accouchee', libelle: 'Accouchée'),
  (code: 'interrompue', libelle: 'Interrompue / Avortement'),
  (code: 'clos', libelle: 'Clôturée'),
];

/// Un dossier est ACTIF tant qu'il n'est ni clôturé, ni interrompu, ni archivé (une accouchée reste suivie jusqu'à la clôture : suites de couches, CPoN).
bool matDossierActif(Map<String, Object?> d) => !_archive(d) && !const {'clos', 'interrompue'}.contains(_t(d['statutDossier']));

/// UN SEUL dossier obstétrical ACTIF par patiente : le refus nommé si [patientId] en a déjà un (autre que [exceptId]), sinon `null`.
RefusHosMat? matRefusDossierActif(Object? patientId, Iterable<Map<String, Object?>> dossiers, {Object? exceptId}) {
  final id = _t(patientId);
  if (id.isEmpty) return null;
  for (final d in dossiers) {
    if (_t(d['patientId']) == id && _t(d['id']) != _t(exceptId) && matDossierActif(d)) {
      return RefusHosMat('DOSSIER_OBSTETRICAL_ACTIF', 'La patiente a déjà un dossier obstétrical actif (${_t(d['numeroDossier'])}).',
          'Clôturer ce dossier (ou le marquer interrompu) avant d’en ouvrir un autre, ou compléter le dossier existant.');
    }
  }
  return null;
}

/// LA DURÉE DE RÉFÉRENCE DE LA GROSSESSE : le paramètre `dpaJours` déjà porté par la fiche de spécialité (décision du 08/12/2026, vide par défaut), lu sur la première fiche
/// active qui le règle. `null` : non réglée — la date prévue est alors « non calculée » (aucune durée n'est écrite ici : 280 ou 287 jours, à trancher par le médecin chef).
/// Décision du 09/12/2026 : à défaut d'une fiche qui la règle, le paramètre `maternite.dpaJours` ([reglage], défaut 280, à valider) ; 0 réglé = non calculée.
int? matDureeReferenceGrossesse(Iterable<Map<String, Object?>> specialites, {Object? reglage, bool parametre = true}) {
  for (final s in specialites) {
    if (_archive(s)) continue;
    final v = s['dpaJours'];
    final n = v is num ? v.toInt() : int.tryParse(_t(v));
    if (n != null && n > 0) return n;
  }
  return parametre ? matParametreSpecification(reglage, cleMatDpaJours) : null;
}

/// Terme (semaines d'aménorrhée + jours) au [jour] et date prévue par la durée RÉGLÉE (`specTermeGrossesse`, une seule règle). `dpa` est `null` quand la durée n'est pas
/// réglée ou la DDR absente ; `refus` le dit (`DUREE_REFERENCE_NON_REGLEE`, `DDR_ABSENTE`, `DDR_FUTURE`).
({String? dpa, int? semaines, int? jours, String? refusCode}) matTerme(Object? ddr, {required String jour, int? dureeReference}) {
  final t = specTermeGrossesse(ddr, jour: jour, joursReference: dureeReference);
  return (dpa: t.dpa, semaines: t.semaines, jours: t.jours, refusCode: t.refus?.code);
}

/// Le trimestre d'un terme en SA (1 : < 14 SA, 2 : 14 à 27 SA, 3 : ≥ 28 SA ; découpage usuel de l'OMS, sans seuil clinique d'alerte) ; `null` sans terme.
int? matTrimestre(int? semaines) => semaines == null ? null : (semaines < 14 ? 1 : (semaines < 28 ? 2 : 3));

// ---------------------------------------------------------------------------------------------------------------------------------------------
// CPN : SUSPICION DE PRÉ-ÉCLAMPSIE (bornes vitales en vigueur, aucun seuil écrit ici)
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// SUSPICION DE PRÉ-ÉCLAMPSIE : tension hors des bornes d'alerte EN VIGUEUR ([alerteTas] : la systolique à partir de laquelle on alerte, [alerteTad] : idem diastolique, lues
/// au réglage `constantes.bornesVitales` par l'appelant) OU protéinurie positive à la bandelette. Sans borne réglée, seule la protéinurie compte. Rend le motif, ou `null`.
String? matSuspicionPreEclampsie({Object? tas, Object? tad, Object? proteinurie, num? alerteTas, num? alerteTad}) {
  num? n(Object? v) => v is num ? v : num.tryParse(_t(v).replaceAll(',', '.'));
  final s = n(tas), d = n(tad);
  final motifs = <String>[];
  if (s != null && alerteTas != null && s >= alerteTas) motifs.add('TA systolique ${_t(tas)}');
  if (d != null && alerteTad != null && d >= alerteTad) motifs.add('TA diastolique ${_t(tad)}');
  final p = _t(proteinurie).toLowerCase();
  if (p.contains('+') || p == 'positive' || p == 'positif') motifs.add('protéinurie ${_t(proteinurie)}');
  return motifs.isEmpty ? null : 'Suspicion de pré-éclampsie : ${motifs.join(', ')}.';
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// REGISTRE DES DÉCÈS : CATÉGORIES, AUDIT, SUITES
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Les catégories du registre (spécification du 08/12/2026 : maternel < 42 jours post-partum, néonatal précoce 0 à 7 jours, néonatal tardif 8 à 28 jours, mort-né), plus
/// « autre décès » pour tout le reste. L'ancienne saisie libre se relit telle quelle.
const List<({String code, String libelle})> matCategoriesDeces = [
  (code: 'maternel', libelle: 'Décès maternel (grossesse ou < 42 jours post-partum)'),
  (code: 'neonatal_precoce', libelle: 'Décès néonatal précoce (0 à 7 jours)'),
  (code: 'neonatal_tardif', libelle: 'Décès néonatal tardif (8 à 28 jours)'),
  (code: 'mort_ne', libelle: 'Mort-né'),
  (code: 'autre', libelle: 'Autre décès'),
];

/// Les catégories soumises à l'AUDIT SDMR (surveillance des décès maternels et riposte ; néonatals et mort-nés inclus) : « À auditer » à la création, « Audité » ensuite.
const Set<String> matCategoriesAuditSdmr = {'maternel', 'neonatal_precoce', 'neonatal_tardif', 'mort_ne'};

/// La catégorie PROPOSÉE d'après l'âge du défunt en jours ([ageJours]) et un accouchement de la défunte dans les 42 jours ([accoucheeDepuisJours]) ; `null` : rien à proposer.
/// Proposée seulement : le médecin la choisit.
String? matCategorieDecesProposee({int? ageJours, int? accoucheeDepuisJours}) {
  if (accoucheeDepuisJours != null && accoucheeDepuisJours >= 0 && accoucheeDepuisJours < 42) return 'maternel';
  if (ageJours == null || ageJours < 0) return null;
  if (ageJours <= 7) return 'neonatal_precoce';
  if (ageJours <= 28) return 'neonatal_tardif';
  return null;
}

/// LES SUITES D'UN DÉCÈS (spécification du 08/12/2026) : les rendez-vous FUTURS du défunt (à partir du [jour], non terminés) et ses dossiers obstétricaux ACTIFS, à clore.
({List<String> rendezVous, List<String> dossiers}) matSuitesDeces(Object? patientId, {required String jour, required Iterable<Map<String, Object?>> rendezVous, required Iterable<Map<String, Object?>> dossiers}) {
  final id = _t(patientId);
  if (id.isEmpty) return (rendezVous: const [], dossiers: const []);
  final j = jour.length >= 10 ? jour.substring(0, 10) : jour;
  return (
    rendezVous: [
      for (final r in rendezVous)
        if (!_archive(r) && _t(r['patientId']) == id && _t(r['date']).length >= 10 && _t(r['date']).substring(0, 10).compareTo(j) >= 0 && !const {'terminee', 'annule', 'non_honore'}.contains(_t(r['statut'])))
          _t(r['id'])
    ],
    dossiers: [
      for (final d in dossiers)
        if (_t(d['patientId']) == id && matDossierActif(d)) _t(d['id'])
    ],
  );
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// REGISTRE DES AVORTEMENTS ET SOINS APRÈS AVORTEMENT (SAA)
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// LE N° D'ORDRE ANNUEL d'un registre (« 0001/26 ») : séquentiel STRICT dans l'année de [date], lu sur TOUTES les fiches du registre (archivées comprises, jamais réutilisé),
/// jamais modifiable par le formulaire (l'appelant le garde à la modification).
String matNumeroOrdreAnnuel(Iterable<Map<String, Object?>> existants, DateTime date, {String champ = 'numeroOrdre'}) {
  final an = '${date.year}'.substring(2);
  var max = 0;
  for (final x in existants) {
    final m = RegExp(r'^(\d+)/(\d{2})$').firstMatch(_t(x[champ]));
    if (m != null && m.group(2) == an) {
      final k = int.parse(m.group(1)!);
      if (k > max) max = k;
    }
  }
  return '${(max + 1).toString().padLeft(4, '0')}/$an';
}

/// Les types du registre (spécification détaillée du 08/12/2026).
const List<({String code, String libelle})> matTypesAvortement = [
  (code: 'spontane', libelle: 'Spontané'),
  (code: 'provoque_securise', libelle: 'Provoqué sécurisé / médical'),
  (code: 'provoque_non_securise', libelle: 'Provoqué non sécurisé'),
  (code: 'molaire', libelle: 'Molaire'),
  (code: 'geu', libelle: 'Grossesse extra-utérine (GEU)'),
];

/// L'état à l'admission (spécification détaillée du 08/12/2026).
const List<({String code, String libelle})> matEtatsAdmissionAvortement = [
  (code: 'complet', libelle: 'Complet'),
  (code: 'incomplet', libelle: 'Incomplet'),
  (code: 'septique', libelle: 'Septique'),
  (code: 'hemorragique', libelle: 'Hémorragique'),
];

/// LES BORNES DES TRANCHES D'ÂGE du registre des avortements (RD-N78, décision du 09/12/2026) : réglage daté [cleMatAvortementTranchesAge] (« 18;25 » : âges entiers
/// positifs séparés par « ; »), lus croissants et sans doublon ; illisible ou vide : la graine de la définition. Jamais un nombre du code.
List<int> matBornesTranchesAge(Object? reglage) {
  List<int>? lire(Object? v) {
    final xs = [for (final s in '${v ?? ''}'.split(RegExp(r'[;,\s]+'))) if (s.trim().isNotEmpty) int.tryParse(s.trim())];
    if (xs.isEmpty || xs.any((x) => x == null || x <= 0)) return null;
    return ({for (final x in xs) x!}.toList()..sort());
  }

  return lire(reglage) ?? lire(matSpecificationParametres().firstWhere((d) => d.cle == cleMatAvortementTranchesAge).defaut) ?? const [];
}

/// La tranche d'âge du registre (graine de la spécification : moins de 18 ans, 18 à 24 ans, 25 ans et plus) ; `''` sans âge. [bornes] : celles du réglage
/// ([matBornesTranchesAge]) ; à défaut, la graine. Codes : `<b1`, `b1-(b2−1)`, …, `>=bn`.
String matTrancheAgeAvortement(int? age, {List<int>? bornes}) {
  if (age == null) return '';
  final b = bornes ?? matBornesTranchesAge(null);
  if (b.isEmpty) return '';
  if (age < b.first) return '<${b.first}';
  for (var i = 0; i + 1 < b.length; i++) {
    if (age < b[i + 1]) return '${b[i]}-${b[i + 1] - 1}';
  }
  return '>=${b.last}';
}

/// Les tranches d'âge proposées aux filtres, dans l'ordre : `(code, libellé)`.
List<(String, String)> matTranchesAgeAvortement(List<int> bornes) => [
      if (bornes.isNotEmpty) ('<${bornes.first}', 'Moins de ${bornes.first} ans'),
      for (var i = 0; i + 1 < bornes.length; i++) ('${bornes[i]}-${bornes[i + 1] - 1}', '${bornes[i]} à ${bornes[i + 1] - 1} ans'),
      if (bornes.isNotEmpty) ('>=${bornes.last}', '${bornes.last} ans et plus'),
    ];

/// Les méthodes d'évacuation utérine des SOINS APRÈS AVORTEMENT (spécification détaillée). `fonctionSonu` : la fonction signalétique qu'elle réalise (AMIU et curetage =
/// fonction 5 « AMIU / curetage / curage » du référentiel SONU de la clinique) ; la méthode médicamenteuse et l'expectative ne la réalisent pas.
const List<({String code, String libelle, int? fonctionSonu})> matMethodesEvacuation = [
  (code: 'amiu', libelle: 'AMIU (aspiration manuelle intra-utérine)', fonctionSonu: 5),
  (code: 'medicamenteuse', libelle: 'Médicamenteuse (misoprostol / mifépristone)', fonctionSonu: null),
  (code: 'curetage', libelle: 'Curetage', fonctionSonu: 5),
  (code: 'expectative', libelle: 'Expectative', fonctionSonu: null),
];

/// Anti-D REQUIS : Rhésus négatif lu sur le groupe sanguin (« O- », « A Rh- », « B négatif »). Rend `false` sans groupe connu (rien n'est présumé).
bool matAntiDRequis(Object? groupeSanguin) {
  final g = _t(groupeSanguin).toLowerCase().replaceAll(' ', '');
  if (g.isEmpty) return false;
  return g.endsWith('-') || g.contains('rh-') || g.contains('neg') || g.contains('nég');
}

/// Le refus de la SORTIE d'une patiente des soins après avortement sans le counseling de planification familiale (obligatoire avant la sortie, spécification), ou `null`.
RefusHosMat? matRefusSortieSaa(Map<String, Object?> s) {
  if (s['counselingPf'] != true) {
    return const RefusHosMat('COUNSELING_PF_REQUIS', 'Le counseling de planification familiale n’est pas tracé : la sortie est refusée.',
        'Cocher « Counseling PF fait » (et la méthode adoptée, s’il y en a une), puis valider la sortie.');
  }
  return null;
}

/// Le refus d'une fiche de SOINS APRÈS AVORTEMENT, ou `null` : rattachée à une ligne du registre, méthode connue.
RefusHosMat? matRefusSaa(Map<String, Object?> s) {
  if (_t(s['avortementId']).isEmpty) {
    return const RefusHosMat('LIGNE_REGISTRE_REQUISE', 'La fiche de soins n’est rattachée à aucune ligne du registre des avortements.', 'Choisir le cas du registre.');
  }
  if (!matMethodesEvacuation.any((m) => m.code == _t(s['methode']))) {
    return const RefusHosMat('METHODE_REQUISE', 'La méthode d’évacuation utérine n’est pas choisie.', 'Choisir AMIU, médicamenteuse, curetage ou expectative.');
  }
  return null;
}

const List<({String code, String libelle})> matIssuesAvortement = [
  (code: 'guerie', libelle: 'Guérie'),
  (code: 'referee', libelle: 'Référée'),
  (code: 'decedee', libelle: 'Décédée'),
];

/// Les fonctions SONU réalisées par une prise en charge d'avortement : celle de la méthode d'évacuation, plus celles cochées (antibiotiques, utérotoniques, transfusion…).
List<int> matFonctionsSonuAvortement(Map<String, Object?> a) {
  final r = <int>{};
  for (final m in matMethodesEvacuation) {
    if (m.code == _t(a['methode']) && m.fonctionSonu != null) r.add(m.fonctionSonu!);
  }
  for (final x in (a['fonctionsSonu'] as List?) ?? const []) {
    final n = x is num ? x.toInt() : int.tryParse('$x');
    if (n != null && n >= 1 && n <= 10) r.add(n);
  }
  return r.toList()..sort();
}

/// Le refus d'une entrée au registre des avortements, ou `null` : type et état à l'admission connus ; une PF acceptée suppose une PF proposée ; un âge gestationnel saisi
/// est un nombre positif de semaines (aucune borne de viabilité n'est écrite ici : c'est un paramètre, à valider).
RefusHosMat? matRefusAvortement(Map<String, Object?> a) {
  if (!matTypesAvortement.any((t) => t.code == _t(a['type']))) {
    return const RefusHosMat('TYPE_AVORTEMENT_REQUIS', 'Le type d’avortement n’est pas choisi.', 'Choisir le type (spontané, provoqué sécurisé, non sécurisé, molaire, GEU).');
  }
  if (!matEtatsAdmissionAvortement.any((m) => m.code == _t(a['etatAdmission']))) {
    return const RefusHosMat('ETAT_ADMISSION_REQUIS', 'L’état à l’admission n’est pas choisi.', 'Choisir complet, incomplet, septique ou hémorragique.');
  }
  final ag = _t(a['ageGestationnel']);
  if (ag.isNotEmpty) {
    final n = num.tryParse(ag.replaceAll(',', '.'));
    // Aucune borne clinique n'est écrite ici (la limite entre avortement et accouchement n'est fixée par aucun document de la clinique) : seul un nombre positif est exigé.
    if (n == null || n <= 0) {
      return const RefusHosMat('AGE_GESTATIONNEL_ILLISIBLE', 'L’âge gestationnel saisi n’est pas un nombre de semaines.', 'Saisir l’âge gestationnel en semaines d’aménorrhée.');
    }
  }
  final propose = a['pfProposee'] == true, accepte = a['pfAcceptee'] == true;
  if (accepte && !propose) {
    return const RefusHosMat('PF_NON_PROPOSEE', 'La planification familiale est dite acceptée sans avoir été proposée.', 'Cocher « PF post-avortement proposée ».');
  }
  return null;
}

/// Un rendez-vous de CONSULTATION PRÉNATALE : son motif, son type ou son service le dit (CPN, prénatal, maternité). Lecture prudente : un rendez-vous qui ne le dit pas
/// n'est pas touché.
bool matRendezVousCpn(Map<String, Object?> r) {
  final s = '${r['motif'] ?? ''} ${r['type'] ?? ''} ${r['service'] ?? ''} ${r['objet'] ?? ''}'.toLowerCase();
  return s.contains('cpn') || s.contains('prénatal') || s.contains('prenatal') || s.contains('maternit');
}

/// LES SUITES D'UN AVORTEMENT ENREGISTRÉ (spécification détaillée, critère de recette) : le dossier obstétrical ACTIF de la patiente se clôt (« interrompue », motif
/// « Avortement ») et ses rendez-vous de CPN FUTURS s'annulent.
({List<String> rendezVous, List<String> dossiers}) matSuitesAvortement(Object? patientId, {required String jour, required Iterable<Map<String, Object?>> rendezVous, required Iterable<Map<String, Object?>> dossiers}) {
  final s = matSuitesDeces(patientId, jour: jour, rendezVous: rendezVous.where(matRendezVousCpn), dossiers: dossiers);
  return s;
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// HOSPITALISATION MATERNITÉ ET SUITES DE COUCHES
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Les motifs d'hospitalisation d'une grossesse pathologique (filtre de la spécification : HTA, MAP, infection, autre).
const List<({String code, String libelle})> matMotifsHospitalisation = [
  (code: 'hta', libelle: 'HTA / pré-éclampsie'),
  (code: 'map', libelle: 'Menace d’accouchement prématuré (MAP)'),
  (code: 'infection', libelle: 'Infection'),
  (code: 'autre', libelle: 'Autre'),
];

const List<({String code, String libelle})> matGravites = [
  (code: 'moderee', libelle: 'Modérée'),
  (code: 'severe', libelle: 'Sévère'),
];

/// LE PARTOGRAMME PRÉ-REMPLI au transfert en salle de travail (spécification détaillée) : la patiente, l'admission d'origine, le jour et l'heure ; la sage-femme complète.
Map<String, Object?> matPartogrammeDepuisHospitalisation(Map<String, Object?> admission, {required DateTime maintenant}) {
  String p(int n) => n.toString().padLeft(2, '0');
  final l = maintenant.toLocal();
  return {
    'patientId': admission['patientId'],
    'patientCode': admission['patientCode'],
    'patient': admission['patient'],
    'date': '${l.year}-${p(l.month)}-${p(l.day)}',
    'heureDebut': '${p(l.hour)}:${p(l.minute)}',
    'admissionOrigineId': admission['id'],
    'origine': 'Transfert de l’hospitalisation maternité',
  };
}

/// Durée de séjour en suites de couches, en tranches du filtre (spécification : moins de 24 h, 24 à 48 h, plus de 72 h ; 48 à 72 h ajouté pour ne rien perdre).
String matTrancheSejourSuites(DateTime entree, DateTime maintenant) {
  final h = maintenant.difference(entree).inHours;
  if (h < 24) return '<24h';
  if (h <= 48) return '24-48h';
  if (h <= 72) return '48-72h';
  return '>72h';
}

/// LE BON DE SORTIE des suites de couches est BLOQUÉ (critère de recette) : (1) le nouveau-né n'a pas ses vaccins de naissance ; (2) une constante CRITIQUE (la borne
/// critique en vigueur, jamais un seuil écrit ici) est enregistrée sans avis médical tracé. Rend le refus nommé, ou `null`.
RefusHosMat? matRefusBonSortieSuites({required bool bebeSansVaccins, required List<String> critiquesSansAvis, bool sansBebe = false}) {
  if (!sansBebe && bebeSansVaccins) {
    return const RefusHosMat('VACCINS_NAISSANCE_MANQUANTS', 'Le nouveau-né n’a pas ses vaccins de naissance enregistrés : le bon de sortie est bloqué.',
        'Enregistrer les vaccins de naissance (avec le numéro de lot) au dossier du nouveau-né.');
  }
  if (critiquesSansAvis.isNotEmpty) {
    return RefusHosMat('CONSTANTE_CRITIQUE_SANS_AVIS', 'Constante critique sans avis médical tracé : ${critiquesSansAvis.join(', ')}.',
        'Tracer l’avis du médecin sur la surveillance (« Avis médical »), puis valider la sortie.');
  }
  return null;
}

/// Les alertes post-partum d'une surveillance (filtre « alerte post-partum » : fièvre, saignement, HTA) lues sur les drapeaux posés par la saisie.
List<String> matAlertesPostPartum(Map<String, Object?> s) => [
      if (s['alerteFievre'] == true) 'fièvre',
      if (s['alerteSaignement'] == true) 'saignement',
      if (s['alerteHta'] == true) 'HTA',
    ];

// ---------------------------------------------------------------------------------------------------------------------------------------------
// DEMANDE D'ÉCHOGRAPHIE OBSTÉTRICALE
// ---------------------------------------------------------------------------------------------------------------------------------------------

const List<({String code, String libelle})> matTypesEcho = [
  (code: 't1', libelle: 'T1 — datation'),
  (code: 't2', libelle: 'T2 — morphologique'),
  (code: 't3', libelle: 'T3 — croissance'),
  (code: 'autre', libelle: 'Autre'),
];

/// Le statut d'une demande d'échographie LU sur le circuit de l'imagerie (jamais saisi) : « demandée », « facturée », « réalisée », « CR validé ».
String matStatutEcho({required bool facturee, required bool realisee, required bool crValide}) =>
    crValide ? 'cr_valide' : (realisee ? 'realisee' : (facturee ? 'facturee' : 'demandee'));

const Map<String, String> matLibellesStatutEcho = {'demandee': 'Demandée', 'facturee': 'Facturée', 'realisee': 'Réalisée', 'cr_valide': 'CR validé'};

// ---------------------------------------------------------------------------------------------------------------------------------------------
// PARAMÈTRES (graine « à valider »)
// ---------------------------------------------------------------------------------------------------------------------------------------------

const String cleMatSeuilViabiliteSA = 'maternite.avortement.seuilViabiliteSA';
const String cleMatSuitesVoieBasseHeures = 'maternite.suitesCouches.dureeVoieBasseHeures';
const String cleMatSuitesCesarienneJours = 'maternite.suitesCouches.dureeCesarienneJours';

/// RD-N78 (09/12/2026) : les bornes des tranches d'âge du registre des avortements, réglables.
const String cleMatAvortementTranchesAge = 'maternite.avortement.tranchesAge';

// RD-N77 (09/12/2026) : les dates d'adoption par la Direction, données des versions semées (lues par la mention).
// Décision de l'utilisateur du 10/12/2026 : la date d'adoption est celle de l'installation (version 0 semée) ; ici, la marque seule.
const String _specAdopteLe = adopteALInstallation;
const String _decisions0912AdopteLe = adopteALInstallation;

/// Décisions de la Direction du 09/12/2026 (réglables, « à valider » par le professionnel nommé).
const String cleMatDpaJours = 'maternite.dpaJours';
const String cleMatSeuilHemorragieMl = 'maternite.seuilHemorragieMl';
const String cleMatFaiblePoidsG = 'maternite.faiblePoidsG';
const String cleMatPfDurees = 'maternite.pf.dureesRenouvellementMois';
const String cleMatFormatNumeroNaissance = 'maternite.naissances.formatNumero';
const String cleMatComptesProduits = 'maternite.comptesProduits';

/// Durées usuelles (Direction, 09/12/2026) : injectables 3 mois, pilules 1 mois, implant 3 ans (Implanon) ou 5 ans (Jadelle), DIU 10 ans. Les méthodes définitives et les
/// méthodes de barrière n'ont pas de renouvellement. Le NORISTÉRAT est une méthode À PART, à 2 mois (validation de l'utilisateur du 10/12/2026) ; Dépo-Provera et Sayana restent à 3 mois.
const String matPfDureesGraine = 'depo_im=3; dmpa_sc=3; noristerat=2; co=1; pilule=1; implanon=36; implanon_pp=36; jadelle=60; jadelle_pp=60; diu=120; diu_pp=120';

/// La graine d'AVANT la validation du 10/12/2026 (Noristérat compté avec les injectables, 3 mois) : une base qui la porte encore, jamais réglée par la clinique, reçoit la nouvelle.
const String matPfDureesGraineAvant1012 = 'depo_im=3; dmpa_sc=3; noristerat=3; co=1; pilule=1; implanon=36; implanon_pp=36; jadelle=60; jadelle_pp=60; diu=120; diu_pp=120';

const String matFormatNumeroNaissanceGraine = 'N/{n}/{aaaa}';

/// Le CODE CONFIDENTIEL du registre PTME (décision de l'utilisateur du 10/12/2026) : un identifiant ANONYME, jamais un mot de passe ; format ADOPTÉ (validation du 10/12/2026),
/// toujours réglable ; « {n} » le rang annuel (quatre chiffres).
const String cleMatFormatCodePtme = 'maternite.ptme.formatCodeConfidentiel';
const String matFormatCodePtmeGraine = 'PTME-C{n}/{aaaa}';

/// Sous-comptes VALIDÉS (décision de l'utilisateur du 10/12/2026), sous le 7061 « Services vendus dans la Région » du plan de la clinique : valeurs par défaut, modifiables par
/// le comptable. Ils remplacent les 706300 / 706310 / 706320 de la première validation (le préfixe 7063 désigne au SYSCOHADA révisé les services vendus aux entités du groupe).
const String matComptesProduitsGraine = '706110=Prestations — Maternité : accouchements; 706120=Prestations — Maternité : CPN, CPoN et planification familiale; '
    '706130=Prestations — Maternité : hospitalisation et suites de couches';

/// La graine d'AVANT le passage sous 7061 (10/12/2026) : une base qui la porte encore, jamais réglée par le comptable, reçoit la nouvelle (`grainesRemplacees`).
const String matComptesProduitsGraineAvant7061 = '706300=Prestations — Maternité : accouchements; 706310=Prestations — Maternité : CPN, CPoN et planification familiale; '
    '706320=Prestations — Maternité : hospitalisation et suites de couches';
const String _tranchesAgeAdopteLe = adopteALInstallation;

/// Les paramètres de la spécification du 08/12/2026. Seuil de viabilité : AUCUNE valeur semée (0 = non réglé ; le protocole national cite 22 à 28 SA, la clinique tranche).
/// Durées de séjour en suites de couches : la borne HAUTE de la fourchette de la spécification (72 h voie basse, 5 jours césarienne), proposée à valider.
List<DefinitionParametre> matSpecificationParametres() {
  const applique = 'Maternité (M4) : registre des avortements, suites de couches';
  return const [
    // Décision de la Direction du 09/12/2026 : 28 SA par défaut, réglable (0 : non réglé).
    DefinitionParametre(
        cle: cleMatSeuilViabiliteSA,
        famille: 'hospitalisation',
        type: TypeParametre.entier,
        defaut: 28,
        min: 0,
        max: 40,
        libelle: 'Maternité : seuil de viabilité (semaines d’aménorrhée)',
        aide: 'Sous ce terme, la perte de grossesse relève du registre des avortements. Le protocole national cite 22 à 28 SA : 28 adopté par la Direction, à contresigner par le médecin chef. 0 : non réglé.',
        adopteLe: _decisions0912AdopteLe,
        source: 'Adopté par la Direction, contresignature du médecin chef à recueillir',
        branche: true,
        appliquePar: applique),
    // Décisions de la Direction du 09/12/2026 (toutes réglables, versionnées par date, « à valider » dit à l'écran) :
    DefinitionParametre(
        cle: cleMatDpaJours,
        famille: 'hospitalisation',
        type: TypeParametre.entier,
        defaut: 280,
        min: 0,
        max: 300,
        libelle: 'Maternité : durée de référence de la grossesse (jours, date prévue d’accouchement = DDR + durée)',
        aide: 'Règle de Naegele : 280 jours, adoptée par la Direction, à contresigner par le médecin chef. Une fiche de spécialité qui règle sa propre durée (`dpaJours`) l’emporte pour ses consultations. 0 : non calculée.',
        adopteLe: _decisions0912AdopteLe,
        source: 'Adopté par la Direction, contresignature du médecin chef à recueillir',
        branche: true,
        appliquePar: 'Maternité (M4) : dossier obstétrical ; spécialités : outil grossesse'),
    DefinitionParametre(
        cle: cleMatSeuilHemorragieMl,
        famille: 'hospitalisation',
        type: TypeParametre.entier,
        defaut: 500,
        min: 0,
        max: 5000,
        libelle: 'Maternité : hémorragie du post-partum, pertes au-delà de (ml)',
        aide: 'Au-delà, l’accouchement préremplit une fiche SONU à compléter. Adopté par la Direction, à contresigner par le médecin chef.',
        adopteLe: _decisions0912AdopteLe,
        source: 'Adopté par la Direction, contresignature du médecin chef à recueillir',
        branche: true,
        appliquePar: 'Accouchements (M4) : SONU prérempli'),
    DefinitionParametre(
        cle: cleMatFaiblePoidsG,
        famille: 'hospitalisation',
        type: TypeParametre.entier,
        defaut: 2500,
        min: 0,
        max: 6000,
        libelle: 'Maternité : faible poids de naissance, sous (grammes)',
        aide: 'Sous ce poids, le nouveau-né est signalé « faible poids ». Adopté par la Direction, à contresigner par le médecin chef.',
        adopteLe: _decisions0912AdopteLe,
        source: 'Adopté par la Direction, contresignature du médecin chef à recueillir',
        branche: true,
        appliquePar: 'Naissances et dossier bébé (M4)'),
    // LES PLAGES DE SECOURS DES REGISTRES (décision de l'utilisateur du 10/12/2026) : taille réservée d'avance à chaque poste, par registre et par année, pour numéroter hors ligne.
    // Graine proposée, à valider (aucune date d'adoption : dit « à valider » à l'écran).
    DefinitionParametre(
        cle: cleTaillePlageSecoursRegistres,
        famille: 'hospitalisation',
        type: TypeParametre.entier,
        defaut: taillePlageSecoursRegistresGraine,
        min: 0,
        libelle: 'Registres (naissances, avortements, SONU, accouchements, décès) : numéros réservés à chaque poste pour travailler hors ligne',
        aide: 'Hors ligne, un poste numérote dans sa plage de secours : la pièce porte un numéro définitif. Les numéros non utilisés sont inscrits au registre avec leur motif (trous justifiés). 0 : pas de plage de secours (hors ligne, numéro provisoire). Proposition à valider par la Direction.',
        source: 'Proposition à valider par la Direction',
        branche: true,
        appliquePar: 'Registres de la maternité (M4)'),
    DefinitionParametre(
        cle: cleMatPfDurees,
        famille: 'hospitalisation',
        type: TypeParametre.texte,
        defaut: matPfDureesGraine,
        libelle: 'Planification familiale : durée avant renouvellement, par méthode (mois)',
        aide: 'Entrées « code=mois » séparées par « ; » (codes des méthodes du registre PF). Méthode absente : pas de date calculée. Noristérat : 2 mois (méthode à part) ; Dépo-Provera et Sayana : 3 mois. Durées usuelles adoptées par la Direction, à contresigner par la sage-femme.',
        adopteLe: _decisions0912AdopteLe,
        source: 'Adopté par la Direction, contresignature de la sage-femme à recueillir',
        branche: true,
        appliquePar: 'Planification familiale (M4) : prochain rendez-vous'),
    DefinitionParametre(
        cle: cleMatFormatNumeroNaissance,
        famille: 'hospitalisation',
        type: TypeParametre.texte,
        defaut: matFormatNumeroNaissanceGraine,
        libelle: 'Registre des naissances : format du N° d’ordre',
        aide: '« {n} » : le rang dans l’année (repart à 1 au 1ᵉʳ janvier, sans trou) ; « {aaaa} » : l’année. Un numéro attribué ne change jamais. Adopté par la Direction.',
        adopteLe: _decisions0912AdopteLe,
        source: 'Adopté par la Direction',
        branche: true,
        appliquePar: 'Registre des naissances (M4)'),
    DefinitionParametre(
        cle: cleMatFormatCodePtme,
        famille: 'hospitalisation',
        type: TypeParametre.texte,
        defaut: matFormatCodePtmeGraine,
        libelle: 'Registre PTME : format du code confidentiel',
        aide: '« {n} » : le rang dans l’année (quatre chiffres, sans trou, jamais réutilisé) ; « {aaaa} » : l’année. Un identifiant anonyme, jamais un mot de passe : un agent non habilité voit la fiche sous ce code, sans nom ni donnée VIH. Un code attribué ne change jamais. Format adopté par la Direction, réglable.',
        adopteLe: _decisions0912AdopteLe,
        source: 'Adopté par la Direction',
        branche: true,
        appliquePar: 'Registre PTME (M4) : code confidentiel'),
    DefinitionParametre(
        cle: cleMatComptesProduits,
        famille: 'comptabilite',
        type: TypeParametre.texte,
        defaut: matComptesProduitsGraine,
        libelle: 'Maternité : sous-comptes de produits (SYSCOHADA, classe 70)',
        aide: 'Entrées « compte=libellé » séparées par « ; », rattachées au centre de coût « Maternité ». Comptes validés par la Direction : 706110 accouchements, 706120 CPN, CPoN et planification familiale, 706130 hospitalisation et suites de couches (sous le 7061). Le comptable les corrige ici par une nouvelle version datée.',
        adopteLe: _decisions0912AdopteLe,
        source: 'Adopté par la Direction ; modifiable par le comptable',
        branche: true,
        appliquePar: 'Comptabilité (M12) : imputation de la maternité'),
    DefinitionParametre(
        cle: cleMatSuitesVoieBasseHeures,
        famille: 'hospitalisation',
        type: TypeParametre.entier,
        defaut: 72,
        min: 1,
        max: 240,
        libelle: 'Suites de couches : durée de séjour après voie basse (heures)',
        aide: 'Sortie prévue à cette durée après l’accouchement. La spécification dit 24 à 72 h : adopté par la Direction, à contresigner par le médecin chef et la sage-femme.',
        // RD-N77 (09/12/2026) : la date d'adoption est une donnée de la version, jamais écrite dans la source.
        adopteLe: _specAdopteLe,
        source: 'Adopté par la Direction (borne haute de la spécification), contresignature du médecin chef et de la sage-femme à recueillir',
        branche: true,
        appliquePar: applique),
    DefinitionParametre(
        cle: cleMatSuitesCesarienneJours,
        famille: 'hospitalisation',
        type: TypeParametre.entier,
        defaut: 5,
        min: 1,
        max: 30,
        libelle: 'Suites de couches : durée de séjour après césarienne (jours)',
        aide: 'Sortie prévue à cette durée après la césarienne. La spécification dit 3 à 5 jours : adopté par la Direction, à contresigner par le médecin chef et la sage-femme.',
        // RD-N77 (09/12/2026) : la date d'adoption est une donnée de la version, jamais écrite dans la source.
        adopteLe: _specAdopteLe,
        source: 'Adopté par la Direction (borne haute de la spécification), contresignature du médecin chef et de la sage-femme à recueillir',
        branche: true,
        appliquePar: applique),
    // RD-N78 (décision du 09/12/2026) : les tranches d'âge du registre des avortements, réglables ; graine = celles de la spécification (moins de 18, 18 à 24, 25 et plus).
    DefinitionParametre(
        cle: cleMatAvortementTranchesAge,
        famille: 'hospitalisation',
        type: TypeParametre.texte,
        defaut: '18;25',
        libelle: 'Maternité : bornes des tranches d’âge du registre des avortements (ans)',
        aide: 'Âges entiers séparés par un point-virgule : « 18;25 » donne moins de 18 ans, 18 à 24 ans, 25 ans et plus. Illisible : la graine. Adopté par la Direction, à contresigner par le médecin chef.',
        source: 'Adopté par la Direction, à contresigner par le médecin chef (tranches de la spécification Maternité)',
        adopteLe: _tranchesAgeAdopteLe,
        branche: true,
        appliquePar: 'Registre des avortements (M4) : tranche d’âge'),
  ];
}

/// La valeur en vigueur d'un paramètre de la spécification : lue du réglage, bornée ; sinon le défaut. 0 pour le seuil de viabilité = non réglé (`null`).
int? matParametreSpecification(Object? reglage, String cle) {
  final d = matSpecificationParametres().firstWhere((x) => x.cle == cle);
  final v = int.tryParse(_t(reglage));
  final lu = v == null || (d.min != null && v < d.min!) || (d.max != null && v > d.max!) ? null : v;
  final r = lu ?? (d.defaut as int);
  return r == 0 ? null : r;
}

/// La valeur en vigueur d'un paramètre TEXTE de la spécification : le réglage, sinon le défaut.
String matParametreTexte(Object? reglage, String cle) {
  final t = _t(reglage);
  return t.isNotEmpty ? t : '${matSpecificationParametres().firstWhere((x) => x.cle == cle).defaut ?? ''}';
}

/// Les durées de renouvellement PF lues (« code=mois ; … »), entrées illisibles ignorées.
Map<String, int> matPfDurees(String texte) => {
      for (final e in texte.split(';'))
        if (e.split('=').length == 2 && int.tryParse(e.split('=')[1].trim()) != null) e.split('=')[0].trim(): int.parse(e.split('=')[1].trim())
    };

/// La date du prochain renouvellement d'une méthode PF posée le [date] (AAAA-MM-JJ) : + la durée de la méthode, en mois ; `null` sans durée (méthode définitive ou barrière).
String? matDateRenouvellementPf(Object? date, Object? methode, String durees) {
  final d = DateTime.tryParse(_t(date));
  final mois = matPfDurees(durees)[_t(methode)];
  if (d == null || mois == null || mois <= 0) return null;
  final r = DateTime.utc(d.year, d.month + mois, d.day);
  String p(int n) => n.toString().padLeft(2, '0');
  return '${r.year}-${p(r.month)}-${p(r.day)}';
}

/// Le N° D'ORDRE du registre des naissances : le rang dans l'année de [date] (le plus grand rang de l'année, archivés compris, plus un : séquentiel, sans trou, jamais
/// réutilisé), mis au [format] (« {n} », « {aaaa} »). Rend le numéro, le rang et l'année (gardés sur la fiche).
({String numero, int rang, int annee}) matNumeroNaissance(Iterable<Map<String, Object?>> existants, DateTime date, {String format = matFormatNumeroNaissanceGraine}) {
  var max = 0;
  for (final x in existants) {
    if ('${x['anneeOrdre'] ?? ''}' != '${date.year}') continue;
    final k = x['rangOrdre'] is num ? (x['rangOrdre'] as num).toInt() : int.tryParse(_t(x['rangOrdre'])) ?? 0;
    if (k > max) max = k;
  }
  final rang = max + 1;
  final f = format.contains('{n}') ? format : matFormatNumeroNaissanceGraine;
  return (numero: f.replaceAll('{n}', '$rang').replaceAll('{aaaa}', '${date.year}'), rang: rang, annee: date.year);
}

/// FAIBLE POIDS de naissance : poids saisi en KILOGRAMMES (fiche de naissance) sous le seuil en GRAMMES ; `false` sans poids ou sans seuil.
bool matFaiblePoids(Object? poidsKg, int? seuilG) {
  final p = num.tryParse(_t(poidsKg).replaceAll(',', '.'));
  return p != null && p > 0 && seuilG != null && p * 1000 < seuilG;
}

/// LA FICHE SONU PRÉREMPLIE d'un accouchement (spécification du 08/12, seuil du 09/12) : césarienne → fonction 10 ; pertes AU-DELÀ du seuil → fonction 3 (oxytociques).
/// `null` sinon. La fiche naît « à compléter » : la sage-femme confirme ou corrige les fonctions.
Map<String, Object?>? matSonuDepuisAccouchement(Map<String, Object?> acc, {int? seuilHemorragieMl}) {
  final pertes = num.tryParse(_t(acc['quantiteSang']).replaceAll(',', '.'));
  final hemorragie = pertes != null && seuilHemorragieMl != null && pertes > seuilHemorragieMl;
  final cesarienne = _t(acc['voie']) == 'Césarienne' || _t(acc['type']) == 'Césarienne';
  if (!hemorragie && !cesarienne) return null;
  return {
    'patientId': acc['patientId'],
    'patientCode': acc['patientCode'],
    'patient': acc['patient'],
    'dateHeure': acc['dateHeure'],
    'fonctions': [if (hemorragie) 3, if (cesarienne) 10],
    'accouchementId': acc['id'],
    'aCompleter': true,
    'origine': [if (cesarienne) 'césarienne', if (hemorragie) 'hémorragie de $pertes ml'].join(', '),
  };
}

/// Les sous-comptes de produits proposés (« compte=libellé ; … »).
List<({String compte, String libelle})> matComptesProduits(String texte) => [
      for (final e in texte.split(';'))
        if (e.contains('=') && e.split('=').first.trim().isNotEmpty) (compte: e.split('=').first.trim(), libelle: e.substring(e.indexOf('=') + 1).trim())
    ];

/// LE CANEVAS PROVISOIRE des indicateurs mensuels de la maternité (Direction, 09/12/2026 : en attendant le canevas officiel DHIS2 / SNIGS, « provisoire, à valider »).
/// Comptes sur la période [du]–[au] (AAAA-MM-JJ, bornes comprises), sans aucune donnée nominative.
List<({String code, String libelle, int valeur})> matIndicateursMaternite({
  required String du,
  required String au,
  required Iterable<Map<String, Object?>> accouchements,
  required Iterable<Map<String, Object?>> naissances,
  required Iterable<Map<String, Object?>> cpn,
  required Iterable<Map<String, Object?>> deces,
  required Iterable<Map<String, Object?>> avortements,
  required Iterable<Map<String, Object?>> planification,
  required Iterable<Map<String, Object?>> sonu,
  int? faiblePoidsG,
}) {
  bool dans(Map<String, Object?> f, String champ) {
    if (_archive(f)) return false;
    final j = _t(f[champ]);
    if (j.length < 10) return false;
    final d = j.substring(0, 10);
    return d.compareTo(du) >= 0 && d.compareTo(au) <= 0;
  }

  final acc = [for (final a in accouchements) if (dans(a, 'dateHeure')) a];
  final nai = [for (final n in naissances) if (dans(n, 'dateHeure')) n];
  final dec = [for (final d in deces) if (dans(d, 'dateHeure')) d];
  return [
    (code: 'MAT_ACC', libelle: 'Accouchements', valeur: acc.length),
    (code: 'MAT_ACC_CES', libelle: 'dont césariennes', valeur: acc.where((a) => _t(a['voie']) == 'Césarienne').length),
    (code: 'MAT_NV', libelle: 'Naissances vivantes', valeur: nai.where((n) => n['vivant'] != false).length),
    (code: 'MAT_MN', libelle: 'Mort-nés', valeur: nai.where((n) => n['vivant'] == false).length),
    (code: 'MAT_FP', libelle: 'Nouveau-nés de faible poids', valeur: nai.where((n) => matFaiblePoids(n['poids'], faiblePoidsG)).length),
    (code: 'MAT_CPN', libelle: 'Consultations prénatales', valeur: [for (final c in cpn) if (dans(c, 'date') || dans(c, 'dateHeure')) c].length),
    (code: 'MAT_AVT', libelle: 'Avortements enregistrés', valeur: [for (final a in avortements) if (dans(a, 'dateAdmission')) a].length),
    (code: 'MAT_PF_A', libelle: 'PF : nouvelles acceptantes', valeur: [for (final p in planification) if (dans(p, 'date') && _t(p['acceptante']) == 'A') p].length),
    (code: 'MAT_SONU', libelle: 'Actes SONU', valeur: [for (final s in sonu) if (dans(s, 'dateHeure')) s].length),
    (code: 'MAT_DC_MAT', libelle: 'Décès maternels', valeur: dec.where((d) => _t(d['categorie']) == 'maternel').length),
    (code: 'MAT_DC_NN', libelle: 'Décès néonatals (précoces et tardifs)', valeur: dec.where((d) => _t(d['categorie']).startsWith('neonatal')).length),
  ];
}

/// La mention du canevas, dite à l'écran et en tête de l'export.
const String matMentionCanevasIndicateurs = 'Canevas PROVISOIRE, à valider : en attente du canevas officiel DHIS2 / SNIGS.';
