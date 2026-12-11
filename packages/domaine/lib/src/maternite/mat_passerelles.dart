/// MATERNITÉ : LES PASSERELLES ET LES ALERTES (demande de la Direction, 07/12/2026 : INT-MAT-01, INT-MAT-03, perdue de vue, dystocie, médecin constatant, constantes
/// structurées de la CPN, export SONU / PTME). Règles PURES : le poste lit, appelle, écrit ce qui est rendu. Un refus se nomme ; les seuils sont des paramètres datés dont la
/// valeur d'attente est une PROPOSITION À VALIDER, dite à l'écran.
library;

import '../hospitalisation/hos_passerelles.dart';
import '../parametres/parametres.dart';

String _t(Object? v) => '${v ?? ''}'.trim();
bool _archive(Map<String, Object?> f) => f['statut'] == 'archive' || f['archive'] == true;
String _iso(DateTime d) => d.toUtc().toIso8601String();
String _jour(Object? v) {
  final s = _t(v);
  return s.length >= 10 ? s.substring(0, 10) : s;
}

num? _num(Object? v) => v is num ? v : num.tryParse(_t(v).replaceAll(',', '.'));

// ---------------------------------------------------------------------------------------------------------------------------------------------
// PARAMÈTRES (seuils à valider)
// ---------------------------------------------------------------------------------------------------------------------------------------------

const String cleMatDelaiPerdueDeVue = 'maternite.delaiPerdueDeVueJours';
const String cleMatDystocieStagnationHeures = 'maternite.dystocie.stagnationHeures';
const String cleMatDystocieBcfMin = 'maternite.dystocie.bcfMin';
const String cleMatDystocieBcfMax = 'maternite.dystocie.bcfMax';
const String cleMatDystocieContractionsMax = 'maternite.dystocie.contractionsMax';

/// LA GRAINE des paramètres de la maternité (et du seuil de sortie de SSPI du bloc), versée au registre. AUCUNE valeur ne vient d'un document de la clinique :
/// chacune est une proposition à valider par la Direction et les praticiens. Les règles lisent défaut et bornes de CETTE définition, jamais un nombre recopié.
List<DefinitionParametre> matDefinitionsParametres() => matGraineParametres();

List<DefinitionParametre> matGraineParametres() {
  const source = 'Proposition à valider : aucun document de la clinique ne fixe ce seuil';
  const applique = 'Maternité (M4) : suivi, partogramme';
  // Validations du 08/12/2026 (registre VM-06, VM-12) : graine ADOPTÉE par la Direction, contresignature du professionnel à recueillir.
  // RD-N77 (09/12/2026) : la date d'adoption est une donnée de la version (`adopteLe`), jamais écrite dans la source.
  const sourceAdoptee = 'Adopté par la Direction, contresignature du professionnel à recueillir';
  // Décision de l'utilisateur du 10/12/2026 : la date d'adoption est celle de l'installation (version 0 semée) ; ici, la marque seule.
  const adopteLe = adopteALInstallation;
  DefinitionParametre entier(String cle, String libelle, String aide, int defaut, int min, int max, {String appliquePar = applique, String src = source}) => DefinitionParametre(
      cle: cle,
      famille: 'hospitalisation',
      type: TypeParametre.entier,
      defaut: defaut,
      min: min,
      max: max,
      libelle: libelle,
      aide: aide,
      source: src,
      adopteLe: src == sourceAdoptee ? adopteLe : null,
      branche: true,
      appliquePar: appliquePar);
  return [
    entier(cleMatDelaiPerdueDeVue, 'Maternité : patiente « perdue de vue » après (jours sans visite)',
        'Une grossesse suivie dont la dernière visite (CPN, ou ouverture du dossier) remonte à ce nombre de jours, sans relance depuis, est signalée « perdue de vue ». Adopté par la Direction, à contresigner par la sage-femme.', 30, 7, 180,
        src: sourceAdoptee),
    entier(cleMatDystocieStagnationHeures, 'Partogramme : stagnation de la dilatation, alerte de dystocie après (heures)',
        'La dilatation qui ne progresse pas pendant ce nombre d’heures déclenche l’alerte de dystocie. Proposition à valider.', 2, 1, 6),
    entier(cleMatDystocieBcfMin, 'Partogramme : bruits du cœur fœtal, borne basse (battements/min)', 'Sous cette borne, alerte de souffrance fœtale. Proposition à valider.', 110, 60, 140),
    entier(cleMatDystocieBcfMax, 'Partogramme : bruits du cœur fœtal, borne haute (battements/min)', 'Au-dessus de cette borne, alerte de souffrance fœtale. Proposition à valider.', 160, 140, 220),
    entier(cleMatDystocieContractionsMax, 'Partogramme : contractions utérines, alerte au-delà de (par 10 min)', 'Au-delà, alerte d’hypercinésie utérine. Proposition à valider.', 5, 3, 10),
    const DefinitionParametre(
        cle: cleSeuilAldreteSortie,
        famille: 'hospitalisation',
        type: TypeParametre.entier,
        defaut: seuilAldreteSortieDefaut,
        min: 1,
        max: 10,
        libelle: 'Salle de réveil : score d’Aldrete minimal de sortie (/10)',
        aide: 'Sous ce score, la sortie de salle de surveillance post-interventionnelle (SSPI) est refusée. Adopté par la Direction, à contresigner par l’anesthésiste.',
        source: sourceAdoptee,
        adopteLe: adopteLe,
        branche: true,
        appliquePar: 'Comptes rendus d’anesthésie (M3)'),
  ];
}

/// La valeur EN VIGUEUR d'un paramètre de la graine : lue du réglage, bornée par la définition ; illisible ou hors bornes, le défaut de la définition.
int _entier(Object? reglage, String cle) {
  final d = matGraineParametres().firstWhere((x) => x.cle == cle);
  final v = int.tryParse(_t(reglage));
  final lu = v == null || (d.min != null && v < d.min!) || (d.max != null && v > d.max!) ? null : v;
  return lu ?? (d.defaut as int);
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// INT-MAT-03 : LE DOSSIER DU NOUVEAU-NÉ ET LE REGISTRE DES NAISSANCES
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// LE DOSSIER PATIENT du nouveau-né, créé à la naissance : le code est celui de la SÉQUENCE de la clinique (passé par l'appelant, RG-01), le nom est celui de la mère, le
/// prénom PROVISOIRE (« Nouveau-né », à compléter à la déclaration d'état civil), la date de naissance celle de la naissance, la mère liée (`merePatientId`). Refus nommé
/// sans mère, sans sexe ou sans code.
({Map<String, Object?>? patient, RefusHosMat? refus}) matDossierNouveauNe({
  required Map<String, Object?>? mere,
  required Object? sexe,
  required Object? dateHeure,
  required String code,
  Object? naissanceId,
  Object? accouchementId,
  int rang = 1,
  required String agent,
  required DateTime maintenant,
}) {
  if (mere == null) return (patient: null, refus: const RefusHosMat('NAISSANCE_MERE_INCONNUE', 'Le dossier de la mère est introuvable.', 'Choisir la mère au registre.'));
  final s = _t(sexe);
  if (s != 'M' && s != 'F') return (patient: null, refus: const RefusHosMat('NAISSANCE_SEXE_REQUIS', 'Le sexe du nouveau-né n’est pas renseigné.', 'Choisir le sexe.'));
  if (code.trim().isEmpty) return (patient: null, refus: const RefusHosMat('NAISSANCE_CODE_REQUIS', 'Aucun code de dossier n’a été attribué.', 'Réessayer : le code vient de la séquence de la clinique.'));
  return (
    patient: {
      'code': code.trim(),
      'nom': _t(mere['nom']),
      'prenom': rang > 1 ? 'Nouveau-né $rang' : 'Nouveau-né',
      'prenomProvisoire': true,
      'sexe': s,
      'dateNaissance': _jour(dateHeure),
      'naissanceConnue': 'date',
      'merePatientId': mere['id'],
      'mereCode': mere['code'],
      'origine': 'naissance',
      if (_t(naissanceId).isNotEmpty) 'naissanceId': naissanceId,
      if (_t(accouchementId).isNotEmpty) 'accouchementId': accouchementId,
      if (_t(mere['adresse']).isNotEmpty) 'adresse': mere['adresse'],
      if (_t(mere['telephone']).isNotEmpty) 'telephone': mere['telephone'],
      'dateCreation': _jour(maintenant.toIso8601String()),
      'creePar': agent,
    },
    refus: null
  );
}

/// L'ENTRÉE AU REGISTRE DES NAISSANCES née de l'accouchement : la mère, l'instant, le sexe, l'accouchement lié, la référence du registre (passée par l'appelant), marquée
/// « à compléter » (biométrie, Apgar, soins : ils se saisissent au dossier bébé). Jamais d'Apgar ni de poids supposé.
Map<String, Object?> matNaissanceDepuisAccouchement(Map<String, Object?> accouchement, {required Object? sexe, required String reference, int rang = 1, Object? poids, bool vivant = true}) => {
      'mereCode': accouchement['patientCode'],
      'mereId': accouchement['patientId'],
      'mere': accouchement['patient'],
      'dateHeure': accouchement['dateHeure'],
      'sexe': _t(sexe),
      'vivant': vivant,
      'declare': false,
      if (_num(poids) != null) 'poids': _num(poids),
      'accouchementId': accouchement['id'],
      if (_t(accouchement['admissionId']).isNotEmpty) 'admissionId': accouchement['admissionId'],
      'rang': rang,
      'reference': reference,
      'aCompleter': true,
      'origine': 'accouchement',
    };

/// Le rattachement proposé en un clic : à l'assurance de la mère (M9 : sa couverture en force), au foyer de l'assurance du personnel (M10 : la mère est un agent ou une
/// ayant droit), ou aucun. Rend ce qui est PROPOSÉ ; le rattachement passe par la fonction du module concerné (ses contrôles et ses refus sont les siens).
({bool m9, bool m10, String detail}) matRattachementPropose({Map<String, Object?>? couvertureMere, String? agentIdMere}) {
  final m9 = couvertureMere != null;
  final m10 = _t(agentIdMere).isNotEmpty;
  return (
    m9: m9,
    m10: m10,
    detail: [
      if (m9) 'Assurance de la mère (${_t(couvertureMere['assureurNom'] ?? couvertureMere['assureur'])})',
      if (m10) 'Foyer de l’assurance du personnel',
      if (!m9 && !m10) 'Aucune couverture de la mère : le nouveau-né est facturé avec elle (particulier).',
    ].join(' · ')
  );
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// INT-MAT-01 : ADMISSION D'UNE PARTURIENTE SUR UN LIT DE MATERNITÉ
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Le service d'hospitalisation de la maternité (identifiant de la liste des services, champ `service` de l'admission).
const String matServiceMaternite = 'maternite';

/// Les lits « de maternité » : ceux d'une chambre dont l'aile ou le service se lit « maternité » (la carte des chambres est celle de la clinique, jamais écrite ici).
bool matLitDeMaternite({Object? aile, Object? service}) {
  String n(Object? v) => _t(v).toLowerCase().replaceAll('é', 'e').replaceAll('è', 'e');
  return n(aile).contains('maternit') || n(service).contains('maternit');
}

/// L'ADMISSION d'une parturiente (salle de travail ou suites de couches) : la saisie à écrire par le circuit ordinaire des admissions (`hosConstruireAdmission`). Refus nommé :
/// patiente inconnue, déjà hospitalisée, aucun lit choisi.
({Map<String, Object?>? saisie, RefusHosMat? refus}) matAdmissionParturiente({
  required Map<String, Object?>? patiente,
  required String lit,
  required DateTime maintenant,
  required Iterable<Map<String, Object?>> admissionsActives,
  String motif = 'Parturiente — salle de travail',
  String medecin = '',
  String infirmier = '',
}) {
  if (patiente == null) return (saisie: null, refus: const RefusHosMat('PARTURIENTE_INCONNUE', 'La patiente est introuvable.', 'Choisir la patiente.'));
  if (admissionsActives.any((a) => a['statut'] == 'en_cours' && _t(a['patientId']) == _t(patiente['id']))) {
    return (saisie: null, refus: const RefusHosMat('PARTURIENTE_DEJA_HOSPITALISEE', 'La patiente a déjà un séjour en cours.', 'L’accouchement se rattache à ce séjour.'));
  }
  if (lit.trim().isEmpty) return (saisie: null, refus: const RefusHosMat('LIT_REQUIS', 'Aucun lit de maternité n’est choisi.', 'Choisir un lit libre de la maternité.'));
  return (
    saisie: {
      'patientCode': patiente['code'],
      'lit': lit,
      'service': matServiceMaternite,
      'dateEntree': _jour(maintenant.toIso8601String()),
      'priseEnCharge': 'plus_8h',
      'diagnosticEntree': motif,
      if (medecin.isNotEmpty) 'medecinResponsable': medecin,
      if (infirmier.isNotEmpty) 'infirmier': infirmier,
      'origine': 'maternite',
    },
    refus: null
  );
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// SUIVI : PATIENTE PERDUE DE VUE
// ---------------------------------------------------------------------------------------------------------------------------------------------

int matDelaiPerdueDeVue(Object? reglage) => _entier(reglage, cleMatDelaiPerdueDeVue);

/// LES PERDUES DE VUE : les grossesses SUIVIES (dossier non archivé, non accouchée, non close) dont la dernière visite (CPN de la patiente, sinon l'ouverture du dossier)
/// remonte à [delaiJours] ou plus, et qu'aucune relance n'a touchées depuis cette visite. Rend la grossesse, la dernière visite et le nombre de jours.
List<({Map<String, Object?> grossesse, String derniereVisite, int jours})> matPerduesDeVue(Iterable<Map<String, Object?>> grossesses, Iterable<Map<String, Object?>> cpns,
    {required DateTime aujourdhui, required int delaiJours}) {
  final auj = DateTime.utc(aujourdhui.year, aujourdhui.month, aujourdhui.day);
  final out = <({Map<String, Object?> grossesse, String derniereVisite, int jours})>[];
  for (final g in grossesses) {
    if (_archive(g) || g['statutDossier'] == 'accouchee' || g['statutDossier'] == 'clos' || g['accouchee'] == true) continue;
    final pid = _t(g['patientId']);
    var derniere = _jour(g['dateOuverture'] ?? g['date'] ?? g['_creeLe']);
    for (final c in cpns) {
      if (_archive(c) || _t(c['patientId']) != pid || pid.isEmpty) continue;
      final d = _jour(c['date'] ?? c['dateHeure']);
      if (d.compareTo(derniere) > 0) derniere = d;
    }
    final relance = _jour(g['relanceLe']);
    if (relance.isNotEmpty && relance.compareTo(derniere) >= 0) continue;
    final d = DateTime.tryParse(derniere);
    if (d == null) continue;
    final jours = auj.difference(DateTime.utc(d.year, d.month, d.day)).inDays;
    if (jours >= delaiJours) out.add((grossesse: g, derniereVisite: derniere, jours: jours));
  }
  return out;
}

/// RELANCER une patiente : la relance est tracée sur la grossesse (instant, auteur, moyen) ; elle sort des perdues de vue jusqu'au prochain délai.
({Map<String, Object?>? patch, RefusHosMat? refus}) matRelancer(Map<String, Object?> grossesse, {required String moyen, required String agent, required DateTime maintenant}) {
  if (agent.trim().isEmpty) return (patch: null, refus: const RefusHosMat('RELANCE_ANONYME', 'Aucune relance n’est anonyme.', 'Ouvrir une session nominative.'));
  if (moyen.trim().isEmpty) return (patch: null, refus: const RefusHosMat('RELANCE_MOYEN_REQUIS', 'Une relance dit son moyen (appel, SMS, visite).', 'Choisir le moyen de la relance.'));
  return (
    patch: {
      'relanceLe': _iso(maintenant),
      'relancePar': agent.trim(),
      'relances': [
        ...(grossesse['relances'] as List? ?? const []),
        {'le': _iso(maintenant), 'par': agent.trim(), 'moyen': moyen.trim()},
      ],
    },
    refus: null
  );
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// PARTOGRAMME : ALERTE DE DYSTOCIE ET CLÔTURE VERS L'ACCOUCHEMENT
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Les seuils de dystocie EN VIGUEUR (paramètres datés ; illisibles : les valeurs d'attente, propositions à valider).
({int stagnationHeures, int bcfMin, int bcfMax, int contractionsMax}) matSeuilsDystocie({Object? stagnation, Object? bcfMin, Object? bcfMax, Object? contractions}) => (
      stagnationHeures: _entier(stagnation, cleMatDystocieStagnationHeures),
      bcfMin: _entier(bcfMin, cleMatDystocieBcfMin),
      bcfMax: _entier(bcfMax, cleMatDystocieBcfMax),
      contractionsMax: _entier(contractions, cleMatDystocieContractionsMax),
    );

/// L'ALERTE DE DYSTOCIE d'un partogramme : la ligne d'action franchie ([actionFranchie], lue par `matFranchitAction`), une dilatation qui stagne depuis le seuil, des BCF hors
/// bornes, une hypercinésie. Rend les motifs (vide : aucune alerte). Le partogramme clos ne déclenche plus rien.
List<String> matAlertesDystocie(Map<String, Object?> partogramme, {required ({int stagnationHeures, int bcfMin, int bcfMax, int contractionsMax}) seuils, bool actionFranchie = false}) {
  if (partogramme['clos'] == true && partogramme['accouchementId'] != null) return const [];
  final motifs = <String>[];
  if (actionFranchie) motifs.add('Ligne d’action franchie');
  final mesures = [for (final x in (partogramme['mesures'] as List? ?? const [])) if (x is Map) x.cast<String, Object?>()]
    ..sort((a, b) => (_num(a['heure']) ?? 0).compareTo(_num(b['heure']) ?? 0));
  if (mesures.isNotEmpty) {
    final derniere = mesures.last;
    final hD = _num(derniere['heure']), dD = _num(derniere['dilatation']);
    if (hD != null && dD != null && dD < 10) {
      // La première mesure à la même dilatation : la stagnation dure depuis elle.
      num? debut;
      for (final m in mesures.reversed) {
        if (_num(m['dilatation']) == dD) {
          debut = _num(m['heure']);
        } else {
          break;
        }
      }
      if (debut != null && hD - debut >= seuils.stagnationHeures) motifs.add('Dilatation stagnante à ${_t(derniere['dilatation'])} cm depuis ${hD - debut} h');
    }
    final bcf = _num(derniere['bdf'] ?? derniere['bcf']);
    if (bcf != null && (bcf < seuils.bcfMin || bcf > seuils.bcfMax)) motifs.add('BCF à $bcf/min hors bornes (${seuils.bcfMin}–${seuils.bcfMax})');
    final cu = _num(derniere['contractions']);
    if (cu != null && cu > seuils.contractionsMax) motifs.add('$cu contractions/10 min (au-delà de ${seuils.contractionsMax})');
  }
  return motifs;
}

/// CLÔTURER le partogramme VERS L'ACCOUCHEMENT : la saisie préremplie de l'accouchement (parturiente, instant, praticien, durée du travail lue des mesures) et le patch du
/// partogramme (clos, accouchement à lier). Refus nommé : déjà clôturé vers un accouchement.
({Map<String, Object?>? accouchement, Map<String, Object?>? patch, RefusHosMat? refus}) matCloturerPartogramme(Map<String, Object?> partogramme, {required DateTime maintenant, required String agent}) {
  if (_t(partogramme['accouchementId']).isNotEmpty) {
    return (accouchement: null, patch: null, refus: const RefusHosMat('PARTOGRAMME_DEJA_CLOTURE', 'Ce partogramme est déjà clôturé vers un accouchement.', 'Ouvrir l’accouchement lié.'));
  }
  final mesures = [for (final x in (partogramme['mesures'] as List? ?? const [])) if (x is Map) x.cast<String, Object?>()];
  num? hMax;
  for (final m in mesures) {
    final h = _num(m['heure']);
    if (h != null && (hMax == null || h > hMax)) hMax = h;
  }
  return (
    accouchement: {
      'patientCode': partogramme['patientCode'],
      'dateHeure': maintenant.toIso8601String(),
      if (_t(partogramme['accoucheur']).isNotEmpty) 'sageFemme': partogramme['accoucheur'],
      if (hMax != null) 'duree': '$hMax h',
      'partogrammeId': partogramme['id'],
    },
    patch: {'clos': true, 'clotureLe': _iso(maintenant), 'cloturePar': agent},
    refus: null
  );
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// REGISTRE DES DÉCÈS : MÉDECIN CONSTATANT, CIM-10
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Le refus d'un constat de décès dont le signataire n'est pas MÉDECIN (la sage-femme et l'infirmier ne constatent pas un décès), ou `null`.
RefusHosMat? matRefusMedecinConstatant({required String nom, required bool estMedecin}) {
  if (nom.trim().isEmpty) return const RefusHosMat('CONSTATANT_REQUIS', 'Le médecin constatant n’est pas choisi.', 'Choisir un médecin du personnel.');
  if (!estMedecin) return RefusHosMat('CONSTATANT_NON_MEDECIN', '${nom.trim()} n’est pas médecin : seul un médecin constate un décès.', 'Choisir un médecin du personnel.');
  return null;
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// CPN : CONSTANTES STRUCTURÉES
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Les constantes structurées d'une CPN : terme, poids, tension systolique et diastolique, hauteur utérine, BCF (champs du formulaire, aucune norme clinique écrite ici).
const List<({String code, String libelle})> matConstantesCpn = [
  (code: 'termeSA', libelle: 'Terme'),
  (code: 'poids', libelle: 'Poids'),
  (code: 'taSystolique', libelle: 'TA systolique'),
  (code: 'taDiastolique', libelle: 'TA diastolique'),
  (code: 'hauteurUterine', libelle: 'Hauteur utérine'),
  (code: 'bcf', libelle: 'BCF'),
];

/// Le refus d'une constante de CPN qui n'est pas un nombre strictement positif (une faute de frappe, pas un avis clinique), ou `null`. Une constante vide est acceptée.
RefusHosMat? matRefusConstantesCpn(Map<String, Object?> v) {
  for (final c in matConstantesCpn) {
    final s = _t(v[c.code]);
    if (s.isEmpty) continue;
    final n = _num(s);
    if (n == null || n <= 0) {
      return RefusHosMat('CPN_CONSTANTE_INVALIDE', '${c.libelle} « $s » n’est pas un nombre positif.', 'Corriger la valeur saisie.');
    }
  }
  final sys = _num(v['taSystolique']), dia = _num(v['taDiastolique']);
  if (sys != null && dia != null && dia >= sys) {
    return const RefusHosMat('CPN_TENSION_INCOHERENTE', 'La diastolique doit être inférieure à la systolique.', 'Corriger la tension.');
  }
  return null;
}

/// La tension « sys/dia » recomposée depuis les champs structurés (vide si l'un manque).
String matTensionCpn(Map<String, Object?> v) {
  final s = _t(v['taSystolique']), d = _t(v['taDiastolique']);
  return s.isEmpty || d.isEmpty ? '' : '$s/$d';
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// EXPORTS SONU ET PTME (PTME ANONYMISÉ)
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// L'EXPORT PTME ANONYMISÉ : aucune donnée nominative (ni nom, ni code patient, ni téléphone, ni adresse) ; chaque ligne porte le MOIS et un rang d'anonymat dans le mois
/// (stable pour un même registre), la date (au jour) et les champs de suivi. [colonnes] : les champs de suivi à reprendre.
List<Map<String, Object?>> matExportPtmeAnonyme(Iterable<Map<String, Object?>> registre, {required List<String> colonnes}) {
  const champsNominatifs = {'nom', 'prenom', 'patient', 'patientCode', 'patientId', 'telephone', 'adresse', 'mere', 'mereCode', 'mereId', 'code'};
  final lignes = [for (final r in registre) if (!_archive(r)) r]..sort((a, b) => _jour(a['date'] ?? a['dateHeure']).compareTo(_jour(b['date'] ?? b['dateHeure'])));
  final rangParMois = <String, int>{};
  return [
    for (final r in lignes)
      {
        ...() {
          final jour = _jour(r['date'] ?? r['dateHeure']);
          final mois = jour.length >= 7 ? jour.substring(0, 7) : '';
          final n = (rangParMois[mois] ?? 0) + 1;
          rangParMois[mois] = n;
          return <String, Object?>{'mois': mois, 'anonymat': n};
        }(),
        'date': _jour(r['date'] ?? r['dateHeure']),
        for (final c in colonnes)
          if (!champsNominatifs.contains(c)) c: r[c],
      }
  ];
}

/// L'EXPORT SONU d'une période : une ligne par acte du registre (date, niveau, fonction, issue), sans donnée nominative, et le total par fonction signalétique.
({List<Map<String, Object?>> lignes, Map<String, int> parFonction}) matExportSonu(Iterable<Map<String, Object?>> registre, {required String du, required String au}) {
  final lignes = <Map<String, Object?>>[];
  final par = <String, int>{};
  for (final r in registre) {
    if (_archive(r)) continue;
    final d = _jour(r['date'] ?? r['dateHeure']);
    if (du.isNotEmpty && d.compareTo(du) < 0) continue;
    if (au.isNotEmpty && d.compareTo(au) > 0) continue;
    final f = _t(r['fonction'] ?? r['fonctionLibelle']);
    lignes.add({'date': d, 'niveau': r['niveau'], 'fonction': f, 'issueMaternelle': r['issueMaternelle'] ?? r['issue'], 'issueNeonatale': r['issueNeonatale']});
    par[f] = (par[f] ?? 0) + 1;
  }
  return (lignes: lignes, parFonction: par);
}
