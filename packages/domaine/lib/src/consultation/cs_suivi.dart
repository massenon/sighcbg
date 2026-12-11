/// Consultations & prescriptions — LE SUIVI LU (Direction, 06/12/2026) : statut financier d'un dossier de consultation, couverture du patient, résultats attendus,
/// vue transversale des examens prescrits (laboratoire + imagerie), statut de paiement d'un soin. Tout est LU sur ce qui est écrit ailleurs (factures, demandes,
/// comptes rendus) : rien ne se saisit ici, aucun statut n'est stocké en double.
library;

typedef CsSuiviFiche = Map<String, Object?>;

bool _v(Object? x) => !(x == null || x == false || '$x'.trim().isEmpty);
bool _archive(CsSuiviFiche f) => f['statut'] == 'archive';

/// Un statut lu : code, libellé, ton (succes, info, attention, danger, navy, neutre).
class CsStatutLu {
  const CsStatutLu(this.code, this.libelle, this.ton);
  final String code;
  final String libelle;
  final String ton;
}

// --- couverture -----------------------------------------------------------------------------------------------------------------------------

/// Qui paie : une compagnie (M9), la clinique pour son personnel (M10), le patient lui-même. Même règle que le filtre du répertoire des patients.
const csCouvertures = [
  CsStatutLu('m9', 'Assurance (M9)', 'info'),
  CsStatutLu('m10', 'Personnel (M10)', 'navy'),
  CsStatutLu('particulier', 'Particulier', 'neutre'),
];

String csCouverturePatient(CsSuiviFiche? patient) {
  if (patient == null) return 'particulier';
  if (_v(patient['personnelId'])) return 'm10';
  if (_v(patient['assureur'])) return 'm9';
  return 'particulier';
}

// --- factures ---------------------------------------------------------------------------------------------------------------------------

/// Les statuts FINANCIERS lus sur une ou plusieurs factures.
const csStatutsFinanciers = [
  CsStatutLu('sans_facture', 'Sans facture', 'neutre'),
  CsStatutLu('a_regler', 'À régler en caisse', 'attention'),
  CsStatutLu('partiel', 'Partiellement réglé', 'info'),
  CsStatutLu('regle', 'Réglé', 'succes'),
  CsStatutLu('facture_mecef', 'Facturé MECeF', 'succes'),
  CsStatutLu('pris_en_charge', 'Pris en charge M10', 'navy'),
];

CsStatutLu csStatutFinancier(String code) => csStatutsFinanciers.firstWhere((s) => s.code == code, orElse: () => csStatutsFinanciers.first);

/// Le statut financier de [factures] (déjà filtrées sur la pièce concernée) : M10 l'emporte, puis la normalisation MECeF, puis le règlement.
String csStatutFinancierFactures(Iterable<CsSuiviFiche> factures) {
  final l = [for (final f in factures) if (!_archive(f) && f['proforma'] != true) f];
  if (l.isEmpty) return 'sans_facture';
  if (l.any((f) => _v(f['priseEnChargePersonnel']))) return 'pris_en_charge';
  if (l.any((f) => f['statutMecef'] == 'valide' || _v(f['numeroMecef']))) return 'facture_mecef';
  if (l.every((f) => f['statutPaiement'] == 'soldee')) return 'regle';
  if (l.any((f) => f['statutPaiement'] == 'partielle' || f['statutPaiement'] == 'soldee')) return 'partiel';
  return 'a_regler';
}

List<CsSuiviFiche> _ordonnancesDu(CsSuiviFiche dossier, Iterable<CsSuiviFiche> ordonnances) {
  final ids = {for (final x in (dossier['ordonnanceIds'] as List? ?? const [])) '$x'};
  return [
    for (final o in ordonnances)
      if (!_archive(o) && (ids.contains('${o['id']}') || (_v(dossier['id']) && o['dossierConsultationId'] == dossier['id']))) o
  ];
}

/// Le statut financier d'un DOSSIER DE CONSULTATION : celui des factures de ses ordonnances (la fiche de consultation est la seule à prescrire vers la caisse).
String csStatutFinancierDossier(CsSuiviFiche dossier, {required Iterable<CsSuiviFiche> ordonnances, required Iterable<CsSuiviFiche> factures}) {
  final ids = {for (final o in _ordonnancesDu(dossier, ordonnances)) if (_v(o['factureId'])) '${o['factureId']}'};
  return csStatutFinancierFactures([
    for (final f in factures)
      if (ids.contains('${f['id']}') || (_v(dossier['id']) && f['dossierConsultationId'] == dossier['id'])) f
  ]);
}

// --- examens prescrits (laboratoire + imagerie) -----------------------------------------------------------------------------------------

/// Les statuts d'un examen prescrit, dans l'ordre du parcours.
const csStatutsExamen = [
  CsStatutLu('prescrit', 'Prescrit', 'attention'),
  CsStatutLu('facture', 'Facturé (MECeF / M10)', 'info'),
  CsStatutLu('en_cours', 'En cours', 'navy'),
  CsStatutLu('resultat_valide', 'Résultat validé', 'succes'),
];

CsStatutLu csStatutExamen(String code) => csStatutsExamen.firstWhere((s) => s.code == code, orElse: () => csStatutsExamen.first);

const _etatsLaboEnCours = {'preleve', 'en_cours', 'valide_technique'};

/// LA VUE TRANSVERSALE des examens prescrits : une ligne par demande d'analyse et par demande d'imagerie. Statut : résultat validé (analyse `valide`, imagerie `validee`
/// ou compte rendu rendu) > en cours (prélevé, en analyse, validé techniquement ; imagerie exécutée) > facturé (la pièce existe et n'est plus bloquante : réglée,
/// normalisée MECeF ou prise en charge M10) > prescrit. La facture se lit par la demande (`factureId`) ou par son ordonnance.
List<CsSuiviFiche> csExamensPrescrits({
  required Iterable<CsSuiviFiche> analyses,
  required Iterable<CsSuiviFiche> imagerie,
  Iterable<CsSuiviFiche> ordonnances = const [],
  Iterable<CsSuiviFiche> factures = const [],
  Iterable<CsSuiviFiche> comptesRendusImagerie = const [],
}) {
  final fParId = {for (final f in factures) '${f['id']}': f};
  final oParId = {for (final o in ordonnances) '${o['id']}': o};
  CsSuiviFiche? facture(CsSuiviFiche d) {
    final id = _v(d['factureId']) ? '${d['factureId']}' : '${oParId['${d['ordonnanceId']}']?['factureId'] ?? ''}';
    return fParId[id];
  }

  String financier(CsSuiviFiche d) {
    final f = facture(d);
    return f == null ? 'sans_facture' : csStatutFinancierFactures([f]);
  }

  CsSuiviFiche ligne(CsSuiviFiche d, String source, String statut, {required bool resultat}) {
    final f = facture(d);
    return {
      'id': '$source:${d['id']}',
      'refId': d['id'],
      'source': source,
      'reference': d['reference'],
      'dateHeure': d['dateHeure'] ?? d['date'],
      'patient': d['patient'],
      'patientCode': d['patientCode'],
      'patientId': d['patientId'],
      'examen': source == 'labo' ? (d['analyse'] ?? d['analyseCode']) : (d['examen'] ?? d['examenCode']),
      'prescripteur': d['prescripteur'],
      'urgent': d['urgent'] == true,
      'statutExamen': statut,
      'financier': financier(d),
      'factureNumero': f?['numero'] ?? d['factureNumero'],
      'ordonnanceNumero': d['ordonnanceNumero'],
      'resultatConsultable': resultat,
    };
  }

  final out = <CsSuiviFiche>[];
  for (final d in analyses) {
    if (_archive(d)) continue;
    final e = '${d['etatAnalyse'] ?? ''}';
    final fin = financier(d);
    final paye = d['bloqueParPaiement'] == false || fin == 'regle' || fin == 'facture_mecef' || fin == 'pris_en_charge';
    final s = e == 'valide' ? 'resultat_valide' : (_etatsLaboEnCours.contains(e) ? 'en_cours' : (paye ? 'facture' : 'prescrit'));
    out.add(ligne(d, 'labo', s, resultat: s == 'resultat_valide'));
  }
  final crRendus = {
    for (final cr in comptesRendusImagerie)
      if (!_archive(cr) && (cr['statut'] == 'rendu' || cr['statut'] == 'valide')) '${cr['demandeImagerieId'] ?? cr['demandeId'] ?? ''}'
  };
  for (final d in imagerie) {
    if (_archive(d)) continue;
    final e = '${d['statut'] ?? ''}';
    final fin = financier(d);
    final paye = d['bloqueParPaiement'] == false || e == 'payee' || fin == 'regle' || fin == 'facture_mecef' || fin == 'pris_en_charge';
    final valide = e == 'validee' || crRendus.contains('${d['id']}');
    final s = valide ? 'resultat_valide' : (e == 'executee' ? 'en_cours' : (paye ? 'facture' : 'prescrit'));
    out.add(ligne(d, 'imagerie', s, resultat: valide));
  }
  return out;
}

/// Le dossier attend-il des RÉSULTATS ? Vrai quand une analyse ou une imagerie de ses ordonnances n'a pas encore de résultat validé.
bool csResultatsEnAttente(CsSuiviFiche dossier,
    {required Iterable<CsSuiviFiche> ordonnances, required Iterable<CsSuiviFiche> analyses, required Iterable<CsSuiviFiche> imagerie}) {
  final ords = _ordonnancesDu(dossier, ordonnances);
  if (ords.isEmpty) return dossier['etat'] == 'attente_labo';
  final ids = {for (final o in ords) '${o['id']}'};
  final factures = {for (final o in ords) if (_v(o['factureId'])) '${o['factureId']}'};
  final lignes = csExamensPrescrits(
      analyses: [for (final a in analyses) if (ids.contains('${a['ordonnanceId']}')) a],
      imagerie: [for (final i in imagerie) if (factures.contains('${i['factureId']}')) i]);
  return lignes.any((l) => l['statutExamen'] != 'resultat_valide');
}

// --- soins ------------------------------------------------------------------------------------------------------------------------------

/// Les trois statuts de paiement d'un soin (et la prise en charge du personnel).
const csStatutsPaiementSoin = [
  CsStatutLu('non_reglee', 'Non réglée', 'attention'),
  CsStatutLu('partielle', 'Partiellement réglée', 'info'),
  CsStatutLu('reglee', 'Réglée', 'succes'),
  CsStatutLu('pris_en_charge', 'Pris en charge M10', 'navy'),
];

CsStatutLu csStatutPaiementSoinLu(String code) => csStatutsPaiementSoin.firstWhere((s) => s.code == code, orElse: () => csStatutsPaiementSoin.first);

/// Le statut de paiement d'une prescription de soins : la pièce de caisse liée s'il y en a une, sinon le statut écrit par la caisse sur la prescription.
String csStatutPaiementSoin(CsSuiviFiche prescription, {Iterable<CsSuiviFiche> factures = const []}) {
  final f = _v(prescription['factureId']) ? factures.where((x) => x['id'] == prescription['factureId']).firstOrNull : null;
  if (f != null) {
    if (_v(f['priseEnChargePersonnel'])) return 'pris_en_charge';
    if (f['statutPaiement'] == 'soldee') return 'reglee';
    if (f['statutPaiement'] == 'partielle') return 'partielle';
  }
  return switch ('${prescription['statutPaiement'] ?? ''}') { 'payee' => 'reglee', 'partielle' => 'partielle', _ => 'non_reglee' };
}
