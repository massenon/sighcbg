/// HOSPITALISATION, BLOC ET MATERNITÉ : LES PASSERELLES (demande de la Direction, 07/12/2026 : INT-MAT-02, INT-MAT-04, INT-HOS-02, caution d'hospitalisation, verrouillage
/// des comptes rendus, score d'Aldrete, Glasgow avec pupilles). Règles PURES (Dart, aucune lecture de base) : le poste lit ses collections, appelle ces fonctions et écrit ce
/// qu'elles rendent. Un refus se nomme (code, motif, geste). Aucun prix, aucun taux, aucune borne de clinique n'est écrit ici : ce qui se règle est un paramètre daté, et sa
/// valeur d'attente est dite « proposition à valider ».
library;

import 'hos_regles.dart' show hosGlasgow;

/// Un refus NOMMÉ des passerelles : ce qui est refusé, pourquoi, le geste qui débloque.
class RefusHosMat {
  const RefusHosMat(this.code, this.motif, this.geste);
  final String code;
  final String motif;
  final String geste;
  String get message => '$motif $geste ($code)';
  @override
  String toString() => '$code : $motif';
}

String _t(Object? v) => '${v ?? ''}'.trim();
num _n(Object? v) => v is num ? v : (num.tryParse(_t(v).replaceAll(',', '.')) ?? 0);
bool _archive(Map<String, Object?> f) => f['statut'] == 'archive' || f['archive'] == true;
String _iso(DateTime d) => d.toUtc().toIso8601String();
String _jour(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

// ---------------------------------------------------------------------------------------------------------------------------------------------
// INT-MAT-02 : CÉSARIENNE ↔ BLOC, SANS DOUBLE FORFAIT
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Le champ de la ligne d'ACTE d'une intervention du bloc (voir `PrestationsSejourPoste`) et celui du forfait d'un accouchement.
const String hosChampActeIntervention = 'factureIdActe';
const String hosChampForfaitAccouchement = 'factureIdAccouchement';

/// Une prestation écartée parce qu'elle doublerait un forfait, et pourquoi (dit à l'écran, jamais facturée).
typedef HosPrestationDoublon = ({Map<String, Object?> prestation, String motif});

String _base(Object? id) {
  final s = _t(id);
  final i = s.indexOf('#');
  return i < 0 ? s : s.substring(0, i);
}

bool _champ(Map<String, Object?> p, String champ) => _t(p['id']).endsWith('#$champ');

/// LE FORFAIT D'ACCOUCHEMENT FACTURÉ UNE SEULE FOIS. [candidats] : les prestations candidates du séjour (forme de `hos_prestations_sejour.dart`), où
///  - la ligne du forfait d'un accouchement (`#factureIdAccouchement`) porte `cesarienne` (bool) et `interventionId` (l'intervention du bloc liée, facultative) ;
///  - la ligne d'acte d'une intervention (`#factureIdActe`) porte `accouchementId` (l'accouchement lié, facultatif) ;
///  - une ligne d'acte associé d'un accouchement qui est elle-même un forfait d'accouchement (voie basse, césarienne) porte `forfait: true`.
///
/// Règles : (1) une CÉSARIENNE liée à une intervention du bloc ne facture QUE le forfait césarienne de l'accouchement : la ligne d'acte de l'intervention est écartée
/// (l'anesthésie et les consommables restent, ils ne font pas partie du forfait tant qu'aucun texte ne le dit) ; (2) un acte associé qui est un forfait d'accouchement est
/// écarté : l'accouchement porte déjà le sien (jamais voie basse ET césarienne). Rien n'est supprimé : l'écart est rendu avec son motif.
({List<Map<String, Object?>> retenues, List<HosPrestationDoublon> ecartees}) hosSansDoubleForfait(Iterable<Map<String, Object?>> candidats) {
  final liste = candidats.toList();
  // Les liens accouchement → intervention, lus des deux côtés.
  final interventionDe = <String, String>{};
  final cesarienne = <String, bool>{};
  for (final p in liste) {
    if (p['collection'] == 'accouchements' && _champ(p, hosChampForfaitAccouchement)) {
      final acc = _base(p['id']);
      cesarienne[acc] = p['cesarienne'] == true;
      if (_t(p['interventionId']).isNotEmpty) interventionDe[acc] = _t(p['interventionId']);
    }
  }
  for (final p in liste) {
    if (p['collection'] != 'accouchements' && _champ(p, hosChampActeIntervention) && _t(p['accouchementId']).isNotEmpty) {
      interventionDe.putIfAbsent(_t(p['accouchementId']), () => _base(p['id']));
    }
  }
  final actesCouverts = <String, String>{
    for (final e in interventionDe.entries)
      if (cesarienne[e.key] == true) e.value: e.key
  };
  final retenues = <Map<String, Object?>>[];
  final ecartees = <HosPrestationDoublon>[];
  for (final p in liste) {
    if (p['collection'] != 'accouchements' && _champ(p, hosChampActeIntervention) && actesCouverts.containsKey(_base(p['id']))) {
      ecartees.add((
        prestation: p,
        motif: 'Acte de l’intervention couvert par le forfait césarienne de l’accouchement ${actesCouverts[_base(p['id'])]} : il n’est pas facturé une seconde fois.'
      ));
      continue;
    }
    if (p['collection'] == 'accouchements' && !_champ(p, hosChampForfaitAccouchement) && p['forfait'] == true) {
      ecartees.add((prestation: p, motif: 'Forfait d’accouchement saisi en acte associé : l’accouchement porte déjà son forfait (jamais deux forfaits).'));
      continue;
    }
    retenues.add(p);
  }
  return (retenues: retenues, ecartees: ecartees);
}

/// Le libellé est-il celui d'un FORFAIT d'accouchement (voie basse, eutocique, dystocique, césarienne) ? Lu au libellé, aucun code écrit ici.
bool hosEstForfaitAccouchement(Object? libelle) {
  final l = _sansAccent(_t(libelle)).toLowerCase();
  return l.contains('cesarienne') || (l.contains('accouchement') && !l.contains('certificat'));
}

String _sansAccent(String s) {
  const de = 'àâäéèêëîïôöùûüçÀÂÄÉÈÊËÎÏÔÖÙÛÜÇ';
  const vers = 'aaaeeeeiioouuucAAAEEEEIIOOUUUC';
  final b = StringBuffer();
  for (final r in s.runes) {
    final c = String.fromCharCode(r);
    final i = de.indexOf(c);
    b.write(i < 0 ? c : vers[i]);
  }
  return b.toString();
}

/// L'intervention du bloc à LIER à un accouchement par césarienne : celle que l'accouchement désigne, sinon celle qui le désigne, sinon la seule intervention de la
/// patiente au même jour dont l'acte se lit « césarienne ». `null` : aucune (la liaison se fait à la main).
Map<String, Object?>? hosInterventionDeCesarienne(Map<String, Object?> accouchement, Iterable<Map<String, Object?>> interventions) {
  final actives = [for (final i in interventions) if (!_archive(i)) i];
  final designee = _t(accouchement['interventionId']);
  if (designee.isNotEmpty) return actives.where((i) => _t(i['id']) == designee).firstOrNull;
  final qui = actives.where((i) => _t(i['accouchementId']) == _t(accouchement['id']) && _t(accouchement['id']).isNotEmpty).firstOrNull;
  if (qui != null) return qui;
  final jour = _t(accouchement['dateHeure']).length >= 10 ? _t(accouchement['dateHeure']).substring(0, 10) : '';
  final memes = [
    for (final i in actives)
      if (_t(i['patientId']) == _t(accouchement['patientId']) &&
          _t(i['patientId']).isNotEmpty &&
          _sansAccent(_t(i['acte'])).toLowerCase().contains('cesarienne') &&
          (jour.isEmpty || _t(i['date']).startsWith(jour)))
        i
  ];
  return memes.length == 1 ? memes.first : null;
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// CAUTION D'HOSPITALISATION (versée à l'admission, déduite de la facture de sortie)
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// La catégorie d'opération de caisse de la caution (celle de « Opérations de caisse », `categoriesOperationLibre`) : la caution est versée par CETTE opération, jamais
/// par une écriture propre à l'hospitalisation. Le versement qui l'IMPUTE sur une pièce porte le même code (`type`) et la caution qu'il consomme (`cautionId`).
const String hosCategorieCaution = 'caution_hospitalisation';

/// La catégorie d'opération de caisse qui REND une caution au patient (sortie d'espèces ; « Cautions & avances », 08/12/2026, nuit).
const String hosCategorieRestitutionCaution = 'restitution_caution';

/// La caution d'un patient : versée (opérations de caisse « caution » non archivées, à son dossier), déjà imputée sur des pièces (versements de type caution, contre-passations
/// déduites), disponible. [mouvements] : `mouvementsCaisse` ; [versements] : `versements`.
({num versee, num imputee, num disponible, List<String> operations}) hosCautionDuPatient(Object? patientId, Iterable<Map<String, Object?>> mouvements, Iterable<Map<String, Object?>> versements) {
  final pid = _t(patientId);
  if (pid.isEmpty) return (versee: 0, imputee: 0, disponible: 0, operations: const []);
  num versee = 0;
  final ops = <String>[];
  for (final m in mouvements) {
    if (_archive(m) || _t(m['patientOperationId']) != pid) continue;
    // Une caution RENDUE (« Cautions & avances », 08/12/2026, nuit) n'est plus disponible : elle se déduit de ce qui a été versé.
    if (m['categorie'] == hosCategorieRestitutionCaution) {
      versee -= _n(m['montant']);
      continue;
    }
    if (m['categorie'] != hosCategorieCaution) continue;
    versee += _n(m['montant']);
    ops.add(_t(m['numero'] ?? m['id']));
  }
  final annules = {for (final v in versements) if (v['sens'] == 'contrepassation') _t(v['annule'])};
  num imputee = 0;
  for (final v in versements) {
    if (_archive(v) || v['type'] != hosCategorieCaution || _t(v['patientId']) != pid || v['sens'] == 'contrepassation' || annules.contains(_t(v['id']))) continue;
    imputee += _n(v['montant']);
  }
  final dispo = versee - imputee;
  return (versee: versee, imputee: imputee, disponible: dispo < 0 ? 0 : dispo, operations: ops);
}

/// LA DÉDUCTION de la caution sur la facture de sortie : la caution couvre au plus le total ; le reste dû se paie au guichet ou passe en reliquat (pastille « débiteur ») ;
/// la caution non consommée reste au dossier (restituable). Jamais négatif.
({num deduite, num resteDu, num cautionRestante}) hosDeduireCaution({required num total, required num disponible}) {
  final t = total < 0 ? 0 : total;
  final d = disponible < 0 ? 0 : disponible;
  final deduite = d < t ? d : t;
  return (deduite: deduite, resteDu: t - deduite, cautionRestante: d - deduite);
}

/// Le refus d'une caution saisie à l'admission, ou `null` : un montant entier de francs strictement positif (vide ou 0 : pas de caution, aucun refus).
RefusHosMat? hosRefusMontantCaution(Object? montant) {
  final s = _t(montant);
  if (s.isEmpty || s == '0') return null;
  final n = num.tryParse(s.replaceAll(RegExp(r'[\s  ]'), '').replaceAll(',', '.'));
  if (n == null || n <= 0 || n != n.truncate()) {
    return const RefusHosMat('CAUTION_MONTANT_INVALIDE', 'Le montant de la caution est un entier de francs strictement positif.', 'Corriger le montant, ou le laisser vide.');
  }
  return null;
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// COUVERTURE À L'ADMISSION (M9 assurance, M10 personnel, particulier)
// ---------------------------------------------------------------------------------------------------------------------------------------------

const String hosCouvertureAssure = 'assure_m9';
const String hosCouverturePersonnel = 'personnel_m10';
const String hosCouvertureParticulier = 'particulier';

const Map<String, String> hosLibellesCouverture = {
  hosCouvertureAssure: 'Assuré (M9)',
  hosCouverturePersonnel: 'Personnel (M10)',
  hosCouvertureParticulier: 'Particulier',
};

/// LA COUVERTURE d'un patient à l'admission : l'assurance EN FORCE à la date (lue par l'appelant avec `couvertureALaDate`, RG-09), sinon l'ayant droit ACTIF de l'assurance du
/// personnel, sinon particulier — à qui la caution est demandée (elle n'est jamais imposée par le logiciel : la clinique la fixe). [plafondSejour] : le plafond par séjour de
/// la garantie, s'il est connu (sinon `null`, jamais zéro).
({String code, String libelle, String detail, bool cautionConseillee}) hosCouvertureAdmission({Map<String, Object?>? assurance, bool membreM10 = false, num? plafondSejour}) {
  if (assurance != null) {
    final nom = _t(assurance['assureurNom']).isEmpty ? _t(assurance['assureur']) : _t(assurance['assureurNom']);
    final taux = _t(assurance['tauxPriseEnCharge']);
    return (
      code: hosCouvertureAssure,
      libelle: hosLibellesCouverture[hosCouvertureAssure]!,
      detail: [
        if (nom.isNotEmpty) nom,
        if (taux.isNotEmpty) 'taux $taux %',
        plafondSejour == null ? 'plafond par séjour non renseigné' : 'plafond par séjour $plafondSejour',
      ].join(' · '),
      cautionConseillee: false,
    );
  }
  if (membreM10) {
    return (code: hosCouverturePersonnel, libelle: hosLibellesCouverture[hosCouverturePersonnel]!, detail: 'Bon interne de l’assurance du personnel (hors MECeF).', cautionConseillee: false);
  }
  return (
    code: hosCouvertureParticulier,
    libelle: hosLibellesCouverture[hosCouvertureParticulier]!,
    detail: 'Aucune couverture en force à la date : la caution d’hospitalisation se verse à la caisse et se déduit de la facture de sortie.',
    cautionConseillee: true,
  );
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// INT-HOS-02 : LIT LIBÉRÉ → TÂCHE DE BIONETTOYAGE (RH, Sécurité & entretien)
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// La collection et le type de l'opération d'hygiène (ceux de `rh_v2_regles.dart` : `operationsHygiene`, `bionettoyage_chambre`) — repris ici pour que la règle reste pure.
const String hosColHygiene = 'operationsHygiene';
const String hosTypeBionettoyage = 'bionettoyage_chambre';

/// LA TÂCHE DE BIONETTOYAGE née d'un lit libéré (sortie, décès, transfert) : une opération d'hygiène PLANIFIÉE, au lieu du lit, rattachée au séjour. Sa liste de contrôle
/// est celle de la DERNIÈRE opération de bionettoyage de chambre de la clinique (le logiciel n'en invente aucune) ; sans précédent, elle est à saisir (`pointsASaisir`).
/// `null` : une tâche planifiée existe déjà pour ce lit et ce séjour (jamais deux).
Map<String, Object?>? hosTacheBionettoyage({
  required String lit,
  String chambre = '',
  Object? admissionId,
  String reference = '',
  required String cause,
  required String agent,
  required DateTime maintenant,
  required Iterable<Map<String, Object?>> operationsExistantes,
}) {
  if (lit.trim().isEmpty) return null;
  final existantes = [for (final o in operationsExistantes) if (!_archive(o) && o['type'] == hosTypeBionettoyage) o];
  if (existantes.any((o) => _t(o['litCode']) == lit && o['etat'] != 'faite' && _t(o['admissionId']) == _t(admissionId))) return null;
  String points = '';
  String? derniere;
  for (final o in existantes) {
    final p = _t(o['points']);
    if (p.isEmpty) continue;
    final d = _t(o['date']);
    if (derniere == null || d.compareTo(derniere) >= 0) {
      derniere = d;
      points = p;
    }
  }
  return {
    'type': hosTypeBionettoyage,
    'date': _jour(maintenant),
    'lieu': chambre.trim().isEmpty ? 'Lit $lit' : 'Lit $lit (chambre ${chambre.trim()})',
    'litCode': lit,
    'etat': 'planifiee',
    'points': points,
    if (points.isEmpty) 'pointsASaisir': true,
    'origine': 'hospitalisation',
    'cause': cause,
    if (_t(admissionId).isNotEmpty) 'admissionId': admissionId,
    if (reference.isNotEmpty) 'sejour': reference,
    'description': 'Lit libéré ($cause)${reference.isEmpty ? '' : ' — séjour $reference'} : bionettoyage à exécuter avant toute nouvelle admission.',
    'creePar': agent,
    'creeLe': _iso(maintenant),
  };
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// VERROUILLAGE DES DOCUMENTS (CRO, CRH, comptes rendus et certificats de maternité, constat de décès)
// ---------------------------------------------------------------------------------------------------------------------------------------------

const String hosRedactionBrouillon = 'brouillon';
const String hosRedactionValide = 'valide';

/// Le document est-il VERROUILLÉ (validé) ? Un document validé ne se modifie plus : il se corrige par un nouveau document, l'ancien archivé (RG-14).
bool hosDocumentVerrouille(Map<String, Object?>? f) => f != null && (f['verrouille'] == true || f['statutRedaction'] == hosRedactionValide);

/// Le refus de MODIFIER un document validé, ou `null`.
RefusHosMat? hosRefusModifierVerrouille(Map<String, Object?>? f, String libelle) => hosDocumentVerrouille(f)
    ? RefusHosMat('DOCUMENT_VERROUILLE', 'Le $libelle ${_t(f!['reference'] ?? f['numero'] ?? f['id'])} est validé et verrouillé (le ${_t(f['valideLe']).length >= 10 ? _t(f['valideLe']).substring(0, 10) : '—'} par ${_t(f['validePar']).isEmpty ? '—' : _t(f['validePar'])}).',
        'Il ne se modifie plus : rédiger un nouveau document, et archiver celui-ci avec un motif.')
    : null;

/// VALIDER ET VERROUILLER : rend le patch (statut validé, auteur, instant), ou le refus nommé (déjà validé ; champ obligatoire vide ; [estMedecin] faux quand la signature
/// est réservée à un médecin ; aucune action anonyme).
({Map<String, Object?>? patch, RefusHosMat? refus}) hosValiderDocument(Map<String, Object?> f,
    {required String libelle, required String agent, required DateTime maintenant, Map<String, String> champsRequis = const {}, bool? estMedecin}) {
  if (hosDocumentVerrouille(f)) return (patch: null, refus: hosRefusModifierVerrouille(f, libelle));
  if (agent.trim().isEmpty) return (patch: null, refus: const RefusHosMat('VALIDATION_ANONYME', 'Aucune validation n’est anonyme.', 'Ouvrir une session nominative.'));
  for (final e in champsRequis.entries) {
    if (_t(f[e.key]).isEmpty) {
      return (patch: null, refus: RefusHosMat('DOCUMENT_INCOMPLET', 'Le $libelle ne se valide pas sans « ${e.value} ».', 'Compléter « ${e.value} », puis valider.'));
    }
  }
  if (estMedecin == false) {
    return (patch: null, refus: RefusHosMat('SIGNATAIRE_NON_MEDECIN', 'Le $libelle se valide par un médecin.', 'Choisir un médecin du personnel comme signataire.'));
  }
  return (patch: {'statutRedaction': hosRedactionValide, 'verrouille': true, 'valideLe': _iso(maintenant), 'validePar': agent.trim()}, refus: null);
}

/// Un code CIM-10 a-t-il la forme attendue (une lettre, deux chiffres, puis facultativement un point et un à quatre caractères) ? Vide : accepté (le libellé suffit).
bool hosCodeCim10Forme(Object? code) {
  final c = _t(code).toUpperCase();
  return c.isEmpty || RegExp(r'^[A-Z][0-9]{2}(\.?[0-9A-Z]{1,4})?$').hasMatch(c);
}

/// IMPORTER LES DONNÉES DU SÉJOUR dans le CRH : le motif d'admission, les diagnostics, les dernières constantes, les actes réalisés (soins, bloc), le traitement en cours. Rend
/// les champs du formulaire à préremplir — jamais écrits sur un CRH validé (l'appelant vérifie le verrou).
Map<String, String> hosImportSejourCrh({
  required Map<String, Object?> admission,
  Iterable<Map<String, Object?>> constantes = const [],
  Iterable<Map<String, Object?>> soins = const [],
  Iterable<Map<String, Object?>> interventions = const [],
  Iterable<Map<String, Object?>> prescriptions = const [],
}) {
  final aid = _t(admission['id']);
  final pid = _t(admission['patientId']);
  bool duSejour(Map<String, Object?> x) => !_archive(x) && (_t(x['admissionId']) == aid || (_t(x['admissionId']).isEmpty && _t(x['patientId']) == pid && pid.isNotEmpty));
  final cst = [for (final c in constantes) if (duSejour(c)) c]..sort((a, b) => _t(a['dateHeure'] ?? a['date']).compareTo(_t(b['dateHeure'] ?? b['date'])));
  final derniere = cst.isEmpty ? null : cst.last;
  final actes = <String>{
    for (final s in soins)
      if (duSejour(s) && s['etat'] == 'realise' && _t(s['acte']).isNotEmpty) _t(s['acte']),
    for (final i in interventions)
      if (duSejour(i) && _t(i['acte']).isNotEmpty) 'Bloc : ${_t(i['acte'])}',
  };
  final traitements = <String>{
    for (final p in prescriptions)
      if (duSejour(p))
        for (final l in (p['lignes'] as List? ?? const []))
          if (l is Map && _t(l['produit'] ?? l['libelle'] ?? l['designation']).isNotEmpty) _t(l['produit'] ?? l['libelle'] ?? l['designation']),
  };
  String c(String k, String u) => _t(derniere?[k]).isEmpty ? '' : '$k ${_t(derniere![k])}$u';
  return {
    'motif': _t(admission['diagnosticEntree']),
    if (_t(admission['symptomes']).isNotEmpty) 'resume': _t(admission['symptomes']),
    if (derniere != null) 'constantes': [c('temperature', ' °C'), c('tension', ''), c('pouls', ' bpm'), c('spo2', ' %'), c('poids', ' kg')].where((x) => x.isNotEmpty).join(' · '),
    if (actes.isNotEmpty) 'actes': actes.join('\n'),
    if (traitements.isNotEmpty) 'traitementSortie': traitements.join('\n'),
  };
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// SALLE DE RÉVEIL : SCORE D'ALDRETE ET SORTIE DE SSPI
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Les cinq items du score d'Aldrete (0 à 2 chacun, total sur 10) : activité motrice, respiration, circulation, conscience, saturation.
const List<({String code, String libelle})> blocItemsAldrete = [
  (code: 'aldreteActivite', libelle: 'Activité motrice'),
  (code: 'aldreteRespiration', libelle: 'Respiration'),
  (code: 'aldreteCirculation', libelle: 'Circulation (pression artérielle)'),
  (code: 'aldreteConscience', libelle: 'Conscience'),
  (code: 'aldreteSaturation', libelle: 'Saturation en oxygène'),
];

/// La clé du seuil de sortie de SSPI (paramètre daté) et sa valeur d'attente, PROPOSITION À VALIDER par le médecin anesthésiste et la Direction.
const String cleSeuilAldreteSortie = 'bloc.aldreteSeuilSortie';
const int seuilAldreteSortieDefaut = 9;

/// Le score d'Aldrete maximal : deux points par item.
int get blocAldreteMax => blocItemsAldrete.length * 2;

/// Le score d'Aldrete d'une feuille : la somme des cinq items, ou `null` si un item manque ou sort de 0 à 2 (« non calculable » n'est pas zéro).
int? blocScoreAldrete(Map<String, Object?> f) {
  var s = 0;
  for (final it in blocItemsAldrete) {
    final v = num.tryParse(_t(f[it.code]));
    if (v == null || v < 0 || v > 2 || v != v.truncate()) return null;
    s += v.toInt();
  }
  return s;
}

/// Le seuil EN VIGUEUR lu du paramètre (illisible ou hors de 1 au score maximal : la valeur d'attente).
int blocSeuilAldrete(Object? reglage) {
  final v = int.tryParse(_t(reglage));
  final lu = v == null || v < 1 || v > blocAldreteMax ? null : v;
  return lu ?? seuilAldreteSortieDefaut;
}

/// VALIDER LA SORTIE DE SSPI : refusée sans score complet, ou sous le seuil (le patient reste en salle de réveil). Rend le patch, ou le refus nommé.
({Map<String, Object?>? patch, RefusHosMat? refus}) blocValiderSortieSspi(Map<String, Object?> feuille, {required int seuil, required String agent, required DateTime maintenant}) {
  if (feuille['sortieSspiValidee'] == true) {
    return (patch: null, refus: const RefusHosMat('SSPI_DEJA_SORTI', 'La sortie de salle de réveil est déjà validée.', 'Rien à faire.'));
  }
  final s = blocScoreAldrete(feuille);
  if (s == null) {
    return (patch: null, refus: const RefusHosMat('ALDRETE_INCOMPLET', 'Le score d’Aldrete n’est pas calculable : un des cinq items manque (0, 1 ou 2).', 'Coter les cinq items, puis valider.'));
  }
  if (s < seuil) {
    return (
      patch: null,
      refus: RefusHosMat('ALDRETE_INSUFFISANT', 'Score d’Aldrete $s/10 : sous le seuil de sortie ($seuil/10).', 'Garder le patient en salle de réveil et réévaluer.')
    );
  }
  return (patch: {'aldreteScore': s, 'sortieSspiValidee': true, 'sortieSspiLe': _iso(maintenant), 'sortieSspiPar': agent, 'statutRedaction': hosRedactionValide}, refus: null);
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// GLASGOW : NIVEAU DE VIGILANCE, PUPILLES, ALERTE
// ---------------------------------------------------------------------------------------------------------------------------------------------

const List<({String code, String libelle})> hosTaillesPupille = [(code: 'normale', libelle: 'Normale'), (code: 'myosis', libelle: 'Myosis'), (code: 'mydriase', libelle: 'Mydriase')];

/// LE NIVEAU DE VIGILANCE et l'ALERTE d'une évaluation de Glasgow : normal (15), altéré (9 à 14), coma (≤ 8, alerte critique) ; s'y ajoutent les signes pupillaires
/// (anisocorie, pupille aréactive, mydriase) qui déclenchent l'alerte quel que soit le score. Les motifs sont dits.
/// Le score de Glasgow maximal, lu de l'échelle (`hosGlasgow` : la somme des maxima des trois axes).
int get hosGlasgowScoreMax => hosGlasgow.fold<int>(0, (a, axe) => a + axe.$2.fold<int>(0, (m, it) => it.$2 > m ? it.$2 : m));

({String niveau, String libelle, bool alerte, List<String> motifs}) hosAlerteGlasgow(num score, {Object? pupilleGauche, Object? pupilleDroite, Object? reactiveGauche, Object? reactiveDroite}) {
  final motifs = <String>[];
  final niveau = score >= hosGlasgowScoreMax ? 'normal' : (score >= 9 ? 'altere' : 'coma');
  if (niveau == 'coma') motifs.add('Score $score/15 : coma (≤ 8)');
  final g = _t(pupilleGauche), d = _t(pupilleDroite);
  if (g.isNotEmpty && d.isNotEmpty && g != d) motifs.add('Anisocorie (pupilles inégales)');
  if (g == 'mydriase' || d == 'mydriase') motifs.add('Mydriase');
  bool non(Object? v) => v == false || _t(v) == 'non' || _t(v) == 'false';
  if (non(reactiveGauche) || non(reactiveDroite)) motifs.add('Pupille aréactive à la lumière');
  return (
    niveau: niveau,
    libelle: switch (niveau) { 'normal' => 'Normal (15)', 'altere' => 'Altéré (9–14)', _ => 'Coma (≤ 8) — alerte critique' },
    alerte: motifs.isNotEmpty,
    motifs: motifs,
  );
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// ALERTE AU MÉDECIN DE GARDE (fiche de surveillance, Glasgow)
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// L'ALERTE tracée au médecin de garde : qui alerte, quand, pourquoi, quel médecin (facultatif : la garde peut être inconnue du poste). Refusée sans motif (une alerte se motive).
({Map<String, Object?>? alerte, RefusHosMat? refus}) hosAlerteMedecinGarde({
  required String motif,
  required String agent,
  required DateTime maintenant,
  Object? patientId,
  Object? admissionId,
  String medecin = '',
  String source = '',
}) {
  if (motif.trim().isEmpty) return (alerte: null, refus: const RefusHosMat('ALERTE_MOTIF_REQUIS', 'Une alerte au médecin de garde se motive.', 'Écrire ce qui est constaté.'));
  if (agent.trim().isEmpty) return (alerte: null, refus: const RefusHosMat('ALERTE_ANONYME', 'Aucune alerte n’est anonyme.', 'Ouvrir une session nominative.'));
  return (
    alerte: {
      'motif': motif.trim(),
      'par': agent.trim(),
      'le': _iso(maintenant),
      if (medecin.trim().isNotEmpty) 'medecin': medecin.trim(),
      if (_t(patientId).isNotEmpty) 'patientId': patientId,
      if (_t(admissionId).isNotEmpty) 'admissionId': admissionId,
      if (source.isNotEmpty) 'source': source,
      'statut': 'envoyee',
    },
    refus: null
  );
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// RELÈVE DES CONSIGNES (poste de soins)
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// UNE CONSIGNE DE RELÈVE transmise à l'équipe suivante : service, équipe, texte, auteur, instant ; refusée vide. Une consigne ne se réécrit pas : elle s'ACQUITTE
/// (`hosAcquitterConsigne`) par un agent de l'équipe suivante.
({Map<String, Object?>? consigne, RefusHosMat? refus}) hosConsigneReleve({required String texte, required String service, required String equipe, required String agent, required DateTime maintenant, Object? admissionId}) {
  if (texte.trim().isEmpty) return (consigne: null, refus: const RefusHosMat('CONSIGNE_VIDE', 'Une consigne de relève porte un texte.', 'Écrire la consigne.'));
  if (agent.trim().isEmpty) return (consigne: null, refus: const RefusHosMat('CONSIGNE_ANONYME', 'Aucune consigne n’est anonyme.', 'Ouvrir une session nominative.'));
  return (
    consigne: {
      'texte': texte.trim(),
      'service': service.trim(),
      'equipe': equipe.trim(),
      'par': agent.trim(),
      'le': _iso(maintenant),
      'jour': _jour(maintenant),
      if (_t(admissionId).isNotEmpty) 'admissionId': admissionId,
      'acquittee': false,
    },
    refus: null
  );
}

/// ACQUITTER une consigne (lue par l'équipe suivante) : jamais par son auteur, jamais deux fois.
({Map<String, Object?>? patch, RefusHosMat? refus}) hosAcquitterConsigne(Map<String, Object?> consigne, {required String agent, required DateTime maintenant}) {
  if (consigne['acquittee'] == true) return (patch: null, refus: const RefusHosMat('CONSIGNE_DEJA_LUE', 'Cette consigne est déjà acquittée.', 'Rien à faire.'));
  if (agent.trim().isEmpty) return (patch: null, refus: const RefusHosMat('CONSIGNE_ANONYME', 'Aucune action n’est anonyme.', 'Ouvrir une session nominative.'));
  if (_t(consigne['par']) == agent.trim()) {
    return (patch: null, refus: const RefusHosMat('CONSIGNE_AUTEUR', 'L’auteur d’une consigne ne l’acquitte pas : c’est l’équipe suivante qui la lit.', 'Faire acquitter par l’équipe qui prend la relève.'));
  }
  return (patch: {'acquittee': true, 'acquitteePar': agent.trim(), 'acquitteeLe': _iso(maintenant)}, refus: null);
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// PROGRAMMATION DU BLOC : FILTRES AVANCÉS
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Les interventions qui passent les FILTRES AVANCÉS de la programmation : période (du / au, sur la date), salle, chirurgien, anesthésiste, type (programmée, urgence),
/// statut. Un filtre vide laisse tout passer.
List<Map<String, Object?>> blocFiltrerProgrammation(Iterable<Map<String, Object?>> interventions,
    {String du = '', String au = '', String salle = '', String chirurgien = '', String anesthesiste = '', String type = '', String etat = ''}) {
  bool ok(Map<String, Object?> i) {
    final d = _t(i['date']).length >= 10 ? _t(i['date']).substring(0, 10) : _t(i['date']);
    if (du.isNotEmpty && d.compareTo(du) < 0) return false;
    if (au.isNotEmpty && d.compareTo(au) > 0) return false;
    if (salle.isNotEmpty && _t(i['salle']) != salle) return false;
    if (chirurgien.isNotEmpty && _t(i['chirurgien']) != chirurgien && _t(i['chirurgienId']) != chirurgien) return false;
    if (anesthesiste.isNotEmpty && _t(i['anesthesiste']) != anesthesiste && _t(i['anesthesisteId']) != anesthesiste) return false;
    if (type.isNotEmpty && _t(i['type'] ?? i['urgence']) != type) return false;
    if (etat.isNotEmpty && _t(i['etat']) != etat) return false;
    return true;
  }

  return [for (final i in interventions) if (ok(i)) i];
}
