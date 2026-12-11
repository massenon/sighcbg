/// CAISSE › « ENCAISSEMENTS & CAISSE » : TROIS ÉCRANS DÉCIDÉS LE 08/12/2026 (nuit, A quater ; registre RD-A4-1 à RD-A4-3).
///
///  * « Cautions & avances » : le registre des cautions d'hospitalisation (419100), LU des opérations de caisse « Caution d'hospitalisation » et des versements qui
///    l'imputent à la sortie (`hosCautionDuPatient`, même lecture que la facture de sortie). Le solde se CALCULE, il n'est jamais recopié. La restitution passe par une
///    opération de caisse « Restitution de caution » (sortie d'espèces, patient obligatoire, compte de la caution), le complément se demande sur le séjour.
///  * « File d'encaissement » : ce qui attend un paiement, lu des tâches d'encaissement existantes (une tâche = une pièce émise avec un reste dû). Aucune règle
///    d'encaissement nouvelle : l'encaissement passe par la fenêtre existante « Prescriptions à encaisser ». Une ligne libre d'ordonnance n'est jamais facturée : elle
///    n'y entre pas. Une pièce déjà soldée n'y entre pas (rien n'est encaissé deux fois).
///  * « Recettes par caissier » : les transactions du journal (même source que « Recettes par période ») ventilées par caissier, puis par service, et les écarts de
///    billetage des sessions closes du caissier sur la période.
///
/// Un refus se nomme (code, motif, geste).
library;

import '../caisse/axes_facture.dart' show LecteurFactures, cleAxeNonRenseigne;
import '../hospitalisation/hos_passerelles.dart' show RefusHosMat, hosCategorieCaution, hosCategorieRestitutionCaution;
import 'journal_encaissements.dart' show LigneTransaction, LigneVentilation, ventilerRecettes;

String _t(Object? v) => '${v ?? ''}'.trim();
bool _archive(Map<String, Object?> f) => f['statut'] == 'archive' || f['archive'] == true;
num _n(Object? v) => v is num ? v : (num.tryParse(_t(v).replaceAll(RegExp(r'[\s  ]'), '').replaceAll(',', '.')) ?? 0);
String _jour(Object? v) {
  final s = _t(v);
  return s.length >= 10 ? s.substring(0, 10) : s;
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// CAUTIONS & AVANCES
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// La catégorie d'opération de caisse qui REND une caution (sortie d'espèces, au dossier du patient). Même compte que la caution (419100, référentiel en vigueur).
const String caiCategorieRestitutionCaution = hosCategorieRestitutionCaution;

const String caiCautionVersee = 'versee';
const String caiCautionComplement = 'complement_demande';
const String caiCautionDeduite = 'deduite_sortie';
const String caiCautionARendre = 'a_rendre';
const String caiCautionRendue = 'rendue';

const List<({String code, String libelle})> caiEtatsCaution = [
  (code: caiCautionVersee, libelle: 'Versée (séjour en cours)'),
  (code: caiCautionComplement, libelle: 'Complément demandé'),
  (code: caiCautionDeduite, libelle: 'Déduite à la sortie'),
  (code: caiCautionARendre, libelle: 'À rendre'),
  (code: caiCautionRendue, libelle: 'Rendue'),
];

String caiLibelleEtatCaution(String code) => caiEtatsCaution.where((e) => e.code == code).map((e) => e.libelle).firstOrNull ?? code;

/// La caution d'un patient, telle que le registre la montre.
class CaiCaution {
  const CaiCaution({
    required this.patientId,
    required this.versee,
    required this.consommee,
    required this.rendue,
    required this.complementDemande,
    required this.sejourEnCours,
    required this.derniereOperation,
  });
  final String patientId;
  final num versee, consommee, rendue;

  /// Le complément demandé et non encore couvert (0 : aucun).
  final num complementDemande;
  final bool sejourEnCours;
  final String derniereOperation;

  /// Le SOLDE, calculé : versé − consommé (imputé sur les pièces) − rendu ; jamais négatif.
  num get solde {
    final s = versee - consommee - rendue;
    return s < 0 ? 0 : s;
  }

  String get etat {
    if (complementDemande > 0) return caiCautionComplement;
    if (solde > 0) return sejourEnCours ? caiCautionVersee : caiCautionARendre;
    if (rendue > 0) return caiCautionRendue;
    if (consommee > 0) return caiCautionDeduite;
    return caiCautionVersee;
  }

  Map<String, Object?> versJson() =>
      {'patientId': patientId, 'versee': versee, 'consommee': consommee, 'rendue': rendue, 'solde': solde, 'complementDemande': complementDemande, 'etat': etat};
}

/// LE REGISTRE DES CAUTIONS : une ligne par patient qui a versé une caution (opérations de caisse « Caution d'hospitalisation » non archivées).
///
/// [mouvements] : `mouvementsCaisse` ; [versements] : `versements` (l'imputation de la caution à la sortie, contre-passations déduites) ; [admissions] : le séjour en
/// cours, et le complément demandé (`cautionComplementDemande`, `cautionComplementLe`) que les cautions versées DEPUIS la demande couvrent.
List<CaiCaution> caiRegistreCautions({
  required Iterable<Map<String, Object?>> mouvements,
  required Iterable<Map<String, Object?>> versements,
  Iterable<Map<String, Object?>> admissions = const [],
}) {
  final verse = <String, num>{}, rendu = <String, num>{}, derniere = <String, String>{};
  final versesDates = <String, List<(String, num)>>{};
  for (final m in mouvements) {
    if (_archive(m)) continue;
    final pid = _t(m['patientOperationId']);
    if (pid.isEmpty) continue;
    if (m['categorie'] == hosCategorieCaution) {
      verse[pid] = (verse[pid] ?? 0) + _n(m['montant']);
      versesDates.putIfAbsent(pid, () => []).add((_t(m['date'] ?? m['creeLe']), _n(m['montant'])));
    } else if (m['categorie'] == caiCategorieRestitutionCaution) {
      rendu[pid] = (rendu[pid] ?? 0) + _n(m['montant']);
    } else {
      continue;
    }
    final d = _t(m['date'] ?? m['creeLe']);
    if (d.compareTo(derniere[pid] ?? '') > 0) derniere[pid] = d;
  }
  final annules = {for (final v in versements) if (v['sens'] == 'contrepassation') _t(v['annule'])};
  final impute = <String, num>{};
  for (final v in versements) {
    if (_archive(v) || v['type'] != hosCategorieCaution || v['sens'] == 'contrepassation' || annules.contains(_t(v['id']))) continue;
    final pid = _t(v['patientId']);
    impute[pid] = (impute[pid] ?? 0) + _n(v['montant']);
  }
  final out = <CaiCaution>[];
  for (final pid in verse.keys) {
    final enCours = admissions.where((a) => !_archive(a) && a['statut'] == 'en_cours' && _t(a['patientId']) == pid).toList();
    num complement = 0;
    for (final a in enCours) {
      final demande = _n(a['cautionComplementDemande']);
      if (demande <= 0) continue;
      final depuis = _t(a['cautionComplementLe']);
      final verseDepuis = (versesDates[pid] ?? const []).where((x) => depuis.isEmpty || x.$1.compareTo(depuis) >= 0).fold<num>(0, (s, x) => s + x.$2);
      if (verseDepuis < demande) complement += demande - verseDepuis;
    }
    out.add(CaiCaution(
        patientId: pid,
        versee: verse[pid] ?? 0,
        consommee: impute[pid] ?? 0,
        rendue: rendu[pid] ?? 0,
        complementDemande: complement,
        sejourEnCours: enCours.isNotEmpty,
        derniereOperation: derniere[pid] ?? ''));
  }
  out.sort((a, b) {
    final c = b.derniereOperation.compareTo(a.derniereOperation);
    return c != 0 ? c : a.patientId.compareTo(b.patientId);
  });
  return out;
}

/// Le refus de RENDRE [montant] sur une caution ([c]), ou `null` : un entier strictement positif, au plus le solde, et jamais pendant le séjour (la caution couvre
/// la facture de sortie).
RefusHosMat? caiRefusRestitutionCaution(CaiCaution c, num montant) {
  if (c.sejourEnCours) {
    return const RefusHosMat('CAUTION_SEJOUR_EN_COURS', 'Le séjour est en cours : la caution couvrira la facture de sortie.', 'Rendre la caution après la sortie et la facture de sortie.');
  }
  if (!(montant > 0) || montant != montant.truncate()) {
    return const RefusHosMat('CAUTION_RESTITUTION_MONTANT', 'Le montant rendu est un entier de francs strictement positif.', 'Corriger le montant.');
  }
  if (montant > c.solde) {
    return RefusHosMat('CAUTION_RESTITUTION_SUPERIEURE_AU_SOLDE', 'Le montant rendu dépasse le solde de la caution (${c.solde}).', 'Rendre au plus le solde.');
  }
  return null;
}

/// Le refus de DEMANDER un complément de caution, ou `null` : un séjour en cours et un entier strictement positif.
RefusHosMat? caiRefusComplementCaution({required bool sejourEnCours, required num montant}) {
  if (!sejourEnCours) return const RefusHosMat('CAUTION_SANS_SEJOUR', 'Un complément de caution se demande pendant un séjour en cours.', 'Ouvrir le séjour du patient.');
  if (!(montant > 0) || montant != montant.truncate()) {
    return const RefusHosMat('CAUTION_COMPLEMENT_MONTANT', 'Le complément demandé est un entier de francs strictement positif.', 'Corriger le montant.');
  }
  return null;
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// FILE D'ENCAISSEMENT
// ---------------------------------------------------------------------------------------------------------------------------------------------

const String caiOrigineOrdonnance = 'ordonnance';
const String caiOrigineExamen = 'examen';
const String caiOrigineActe = 'acte';
const String caiOrigineSortie = 'sortie';

const List<({String code, String libelle})> caiOriginesAttente = [
  (code: caiOrigineOrdonnance, libelle: 'Ordonnance'),
  (code: caiOrigineExamen, libelle: 'Examen'),
  (code: caiOrigineActe, libelle: 'Acte / consultation'),
  (code: caiOrigineSortie, libelle: 'Sortie d’hospitalisation'),
];

String caiLibelleOrigine(String code) => caiOriginesAttente.where((e) => e.code == code).map((e) => e.libelle).firstOrNull ?? code;

/// Une ligne de facture LIBRE (médicament que le patient se procure lui-même) : jamais facturée, jamais encaissée.
bool caiLigneLibre(Map<String, Object?> l) => l['ligneLibre'] == true || l['libre'] == true;

/// L'ORIGINE de ce qui attend : sortie d'hospitalisation (pièce liée à un séjour, nature « Hospitalisation »), ordonnance (tâche née d'une ordonnance, pharmacie),
/// examen (analyses, imagerie), sinon acte ou consultation.
String caiOrigineAttente(Map<String, Object?> tache, Map<String, Object?>? facture) {
  final f = facture ?? const <String, Object?>{};
  final type = _t(f['type']).toLowerCase();
  if (_t(f['admissionId']).isNotEmpty || _t(f['sortieAdmissionId']).isNotEmpty || type.contains('hospitalisation')) return caiOrigineSortie;
  if (_t(tache['ordonnanceId']).isNotEmpty || type.contains('pharmacie') || type.contains('prescription')) return caiOrigineOrdonnance;
  final lignes = [for (final l in (f['lignes'] as List? ?? const [])) if (l is Map) l.cast<String, Object?>()];
  if (type.contains('laboratoire') || type.contains('imagerie') || type.contains('examen') ||
      lignes.isNotEmpty && lignes.every((l) => const {'analyse', 'imagerie'}.contains(_t(l['categorie'])) || const {'analyse', 'imagerie'}.contains(_t(l['nature'])))) {
    return caiOrigineExamen;
  }
  return caiOrigineActe;
}

/// Ce qui attend un paiement.
class CaiAttente {
  const CaiAttente({
    required this.tacheId,
    required this.factureId,
    required this.reference,
    required this.patientId,
    required this.patient,
    required this.patientCode,
    required this.origine,
    required this.montant,
    required this.depuis,
    required this.minutesAttente,
    required this.urgent,
    required this.bloque,
  });
  final String tacheId, factureId, reference, patientId, patient, patientCode, origine, depuis;
  final num montant;
  final int? minutesAttente;
  final bool urgent, bloque;

  Map<String, Object?> versJson() => {'tacheId': tacheId, 'factureId': factureId, 'origine': origine, 'montant': montant, 'minutesAttente': minutesAttente, 'urgent': urgent};
}

/// LA FILE D'ENCAISSEMENT : les tâches d'encaissement non faites (archivées exclues), dont la pièce existe et garde un reste dû hors lignes libres ; l'urgence
/// d'abord, puis la plus ancienne. Le montant est le reste dû de la pièce (lignes libres exclues), jamais un montant recopié de la tâche.
List<CaiAttente> caiFileEncaissement({
  required Iterable<Map<String, Object?>> taches,
  required Iterable<Map<String, Object?>> factures,
  required DateTime maintenant,
}) {
  final parId = {for (final f in factures) if (!_archive(f)) _t(f['id']): f};
  final out = <CaiAttente>[];
  for (final t in taches) {
    if (_archive(t) || t['type'] != 'encaissement' || t['statut'] == 'fait') continue;
    final f = parId[_t(t['factureId'])];
    if (f == null) continue;
    final lignes = [for (final l in (f['lignes'] as List? ?? const [])) if (l is Map) l.cast<String, Object?>()];
    num du;
    if (lignes.isEmpty) {
      du = _n(f['reliquat']);
    } else {
      du = 0;
      for (final l in lignes) {
        if (caiLigneLibre(l) || l['statutPaiement'] == 'paye') continue;
        du += _n(l['partPatient'] ?? l['montant']);
      }
      final reliquat = f['reliquat'] == null ? du : _n(f['reliquat']);
      if (reliquat < du) du = reliquat;
    }
    if (du <= 0) continue;
    final depuis = _t(t['creeLe'] ?? t['date']);
    final d = DateTime.tryParse(depuis);
    out.add(CaiAttente(
      tacheId: _t(t['id']),
      factureId: _t(f['id']),
      reference: _t(t['reference'] ?? f['numero']),
      patientId: _t(t['patientId'] ?? f['patientId']),
      patient: _t(t['patient'] ?? f['patient']),
      patientCode: _t(t['patientCode'] ?? f['patientCode']),
      origine: caiOrigineAttente(t, f),
      montant: du,
      depuis: depuis,
      minutesAttente: d == null ? null : maintenant.difference(d).inMinutes,
      urgent: t['urgent'] == true,
      bloque: t['statut'] == 'bloque',
    ));
  }
  out.sort((a, b) {
    if (a.urgent != b.urgent) return a.urgent ? -1 : 1;
    final c = a.depuis.compareTo(b.depuis);
    return c != 0 ? c : a.tacheId.compareTo(b.tacheId);
  });
  return out;
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// RECETTES PAR CAISSIER
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Les recettes d'un caissier sur la période.
class CaiRecettesCaissier {
  const CaiRecettesCaissier({required this.caissier, required this.nombre, required this.montant, required this.parService, required this.sessions, required this.ecart, required this.sessionsAvecEcart});
  final String caissier;
  final int nombre;
  final num montant;
  final List<LigneVentilation> parService;

  /// Sessions closes sur la période, somme SIGNÉE de leurs écarts de billetage (compté − théorique), sessions dont l'écart n'est pas nul.
  final int sessions;
  final num ecart;
  final int sessionsAvecEcart;

  Map<String, Object?> versJson() => {
        'caissier': caissier,
        'nombre': nombre,
        'montant': montant,
        'parService': [for (final s in parService) [s.cle, s.montant]],
        'sessions': sessions,
        'ecart': ecart,
        'sessionsAvecEcart': sessionsAvecEcart,
      };
}

/// Le nom du caissier d'une session (le champ que l'ouverture écrit).
String caiCaissierDeSession(Map<String, Object?> s) => _t(s['nomUtilisateur']).isNotEmpty ? _t(s['nomUtilisateur']) : _t(s['utilisateurNom']);

/// LES RECETTES PAR CAISSIER : [transactions] est le journal (`journalTransactions`), déjà borné par l'appelant ou borné ici par [du] / [au] (jour de la
/// transaction) ; la ventilation par service est celle de « Recettes par période » (`ventilerRecettes`, prorata de la part du patient). [sessions] : les sessions de
/// caisse ; une session compte si elle est fermée (`fermeLe`) dans la période. Un caissier sans recette mais avec une session close apparaît (écart sans recette).
List<CaiRecettesCaissier> caiRecettesParCaissier({
  required Iterable<LigneTransaction> transactions,
  required Iterable<Map<String, Object?>> factures,
  required LecteurFactures lecteur,
  Iterable<Map<String, Object?>> sessions = const [],
  String du = '',
  String au = '',
}) {
  bool dans(String jour) => (du.isEmpty || jour.compareTo(du) >= 0) && (au.isEmpty || jour.compareTo(au) <= 0);
  final parCaissier = <String, List<LigneTransaction>>{};
  for (final t in transactions) {
    if (!dans(_jour(t.date))) continue;
    parCaissier.putIfAbsent(t.encaissePar.isEmpty ? cleAxeNonRenseigne : t.encaissePar, () => []).add(t);
  }
  final sess = <String, List<Map<String, Object?>>>{};
  for (final s in sessions) {
    if (_archive(s) || _t(s['fermeLe']).isEmpty || !dans(_jour(s['fermeLe']))) continue;
    final nom = caiCaissierDeSession(s);
    sess.putIfAbsent(nom.isEmpty ? cleAxeNonRenseigne : nom, () => []).add(s);
  }
  final noms = {...parCaissier.keys, ...sess.keys}.toList()..sort();
  final out = <CaiRecettesCaissier>[];
  for (final nom in noms) {
    final v = ventilerRecettes(parCaissier[nom] ?? const [], factures: factures, lecteur: lecteur);
    final ss = sess[nom] ?? const [];
    out.add(CaiRecettesCaissier(
      caissier: nom,
      nombre: v.nombre,
      montant: v.total,
      parService: v.parService,
      sessions: ss.length,
      ecart: ss.fold<num>(0, (a, s) => a + _n(s['ecart'])),
      sessionsAvecEcart: ss.where((s) => _n(s['ecart']) != 0).length,
    ));
  }
  out.sort((a, b) {
    final c = b.montant.compareTo(a.montant);
    return c != 0 ? c : a.caissier.compareTo(b.caissier);
  });
  return out;
}
