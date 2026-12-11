/// LES COMPLÉMENTS DE LA MATERNITÉ (décisions de l'utilisateur du 10/12/2026 ; ANALYSE-MATERNITE-2026-12-08.md § 5, A-FAIRE RD-18 à RD-21) : registre des naissances complet
/// (plus de deux enfants, mort-né frais ou macéré), alerte de pré-éclampsie lue sur les bornes vitales en vigueur, code confidentiel du registre PTME, imputation analytique de
/// la maternité sur les sous-comptes PROPOSÉS, sortie de stock FEFO d'un soin (vaccin du nouveau-né, méthode de planification familiale), refus des gestes du dossier
/// obstétrical (« Marquer GHR », « Référer »). Aucune valeur clinique n'est écrite ici : seuils et comptes viennent des réglages, et ce qui n'est pas décidé le dit.
///
/// Vecteurs : `test/vecteurs/mat_complements_1012.json`.
library;

import '../patients/pat_bornes_vitales.dart';
import '../stock/stock_v2.dart';
import 'mat_specification.dart';

String _t(Object? v) => '${v ?? ''}'.trim();
num? _num(Object? v) => v is num ? v : num.tryParse(_t(v).replaceAll(',', '.'));

// ---------------------------------------------------------------------------------------------------------------------------------------------
// REGISTRE DES NAISSANCES : plus de deux enfants, mort-né frais / macéré
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// L'issue d'une naissance (registre) : né vivant, mort-né frais, mort-né macéré (distinction de la spécification du 08/12/2026, décidée le 10/12/2026).
const List<({String code, String libelle})> matIssuesNaissance = [
  (code: 'vivant', libelle: 'Né vivant'),
  (code: 'mort_ne_frais', libelle: 'Mort-né frais'),
  (code: 'mort_ne_macere', libelle: 'Mort-né macéré'),
];

/// Le type de mort-né porté par une fiche de naissance (`mortNeType`) : `frais` ou `macere`.
const List<({String code, String libelle})> matTypesMortNe = [
  (code: 'frais', libelle: 'Mort-né frais'),
  (code: 'macere', libelle: 'Mort-né macéré'),
];

/// Le nombre d'enfants qu'un accouchement peut déclarer d'un seul geste : une BORNE D'ÉCRAN (le formulaire), pas une valeur clinique. Au-delà, chaque naissance se saisit au
/// registre des naissances.
const int matEnfantsMaxParSaisie = 8;

/// Le libellé de l'issue d'une naissance : « Né vivant », « Mort-né frais », « Mort-né macéré », ou « Mort-né (frais ou macéré non précisé) » pour une fiche d'avant.
String matLibelleIssueNaissance(Map<String, Object?> n) {
  final v = n['vivant'];
  if (v == null || v == true || v == 'true') return 'Né vivant';
  return switch (_t(n['mortNeType'])) {
    'frais' => 'Mort-né frais',
    'macere' => 'Mort-né macéré',
    _ => 'Mort-né (frais ou macéré non précisé)',
  };
}

/// Les nouveau-nés déclarés par un accouchement, dans l'ordre : le 1ᵉʳ (`nouveauNeSexe`, `nouveauNePoids`, `nouveauNeVivant`, `nouveauNeMortNe`), le 2ᵉ (`nouveauNe2Sexe`,
/// `nouveauNe2Poids`, `nouveauNe2Issue`) et, au-delà, `nouveauNe<k>…` jusqu'au nombre déclaré (`nombreEnfants`). Un enfant sans sexe n'est pas déclaré. Une issue vide reprend
/// « né vivant » du premier (comportement d'avant pour les jumeaux).
List<({int rang, String sexe, num? poids, bool vivant, String? mortNeType})> matEnfantsDeAccouchement(Map<String, Object?> a) {
  final premierVivant = a['nouveauNeVivant'] != false && a['nouveauNeVivant'] != 'false';
  final declares = int.tryParse(_t(a['nombreEnfants'])) ?? 2;
  final r = <({int rang, String sexe, num? poids, bool vivant, String? mortNeType})>[];
  for (var k = 1; k <= matEnfantsMaxParSaisie; k++) {
    if (k >= 3 && k > declares) break;
    final p = k == 1 ? 'nouveauNe' : 'nouveauNe$k';
    final sexe = _t(a['${p}Sexe']);
    if (sexe.isEmpty) continue;
    bool vivant;
    String? type;
    if (k == 1) {
      vivant = premierVivant;
      type = vivant ? null : (const {'frais', 'macere'}.contains(_t(a['nouveauNeMortNe'])) ? _t(a['nouveauNeMortNe']) : null);
    } else {
      final issue = _t(a['${p}Issue']);
      vivant = issue.isEmpty ? premierVivant : issue == 'vivant';
      type = switch (issue) { 'mort_ne_frais' => 'frais', 'mort_ne_macere' => 'macere', _ => null };
    }
    r.add((rang: r.length + 1, sexe: sexe, poids: _num(a['${p}Poids']), vivant: vivant, mortNeType: type));
  }
  return r;
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// CPN : l'alerte de pré-éclampsie, lue sur les bornes vitales EN VIGUEUR
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Les seuils HAUTS de tension applicables à la patiente (le plus bas des maxima des entrées « tas » / « tad » du réglage `constantes.bornesVitales` qui la concernent : sexe,
/// âge), ou `null` quand le réglage n'en porte pas. Aucun seuil n'est écrit ici.
({num? tas, num? tad}) matSeuilsTensionHauts(Object? reglageBornes, {Map<String, Object?>? patient, DateTime? jour}) {
  final quand = jour ?? DateTime.now();
  final sexe = patSexeBorne(patient);
  final age = patAgeMoisAu(patient, quand);
  num? tas, tad;
  for (final b in patBornesVitalesRegles(reglageBornes)) {
    if (b.cle != 'tas' && b.cle != 'tad') continue;
    if (b.max == null || b.contexte != null) continue;
    if (b.sexe != null && b.sexe != sexe) continue;
    if ((b.ageMinMois != null || b.ageMaxMois != null) && (age == null || (b.ageMinMois != null && age < b.ageMinMois!) || (b.ageMaxMois != null && age > b.ageMaxMois!))) continue;
    if (b.cle == 'tas' && (tas == null || b.max! < tas)) tas = b.max;
    if (b.cle == 'tad' && (tad == null || b.max! < tad)) tad = b.max;
  }
  return (tas: tas, tad: tad);
}

/// L'ALERTE DE PRÉ-ÉCLAMPSIE d'une visite CPN (règle `matSuspicionPreEclampsie`, posée au domaine le 08/12/2026, branchée à l'écran le 10/12/2026) : tension AU-DELÀ du seuil
/// haut réglé, ou protéinurie (albumine urinaire) positive. Rend le motif (ou `null`) et dit si des bornes de tension sont réglées (sinon, seule la protéinurie est jugée).
({String? motif, bool bornesReglees}) matAlertePreEclampsieCpn(
    {Object? tas, Object? tad, Object? proteinurie, Object? reglageBornes, Map<String, Object?>? patient, DateTime? jour}) {
  final s = matSeuilsTensionHauts(reglageBornes, patient: patient, jour: jour);
  // Le réglage dit « alerte AU-DELÀ du maximum » (bornes comprises dans la norme) ; la règle compare « à partir de » : le seuil est le maximum, strictement dépassé.
  const ecart = 0.000001;
  final motif = matSuspicionPreEclampsie(
      tas: tas, tad: tad, proteinurie: proteinurie, alerteTas: s.tas == null ? null : s.tas! + ecart, alerteTad: s.tad == null ? null : s.tad! + ecart);
  return (motif: motif, bornesReglees: s.tas != null || s.tad != null);
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// PTME : le code confidentiel
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// LE CODE CONFIDENTIEL d'une fiche PTME : le rang dans l'année de [date] (le plus grand rang de l'année, archivés compris, plus un : jamais réutilisé, jamais modifié), mis au
/// [format] réglé (« {n} », « {aaaa} »). C'est sous ce code qu'un agent non habilité voit la fiche (sans nom ni donnée VIH), et c'est lui que les exports portent.
({String code, int rang, int annee}) matCodeConfidentielPtme(Iterable<Map<String, Object?>> existants, DateTime date, {String format = matFormatCodePtmeGraine}) {
  var max = 0;
  for (final x in existants) {
    if (_t(x['anneeCodeConfidentiel']) != '${date.year}') continue;
    final k = x['rangCodeConfidentiel'] is num ? (x['rangCodeConfidentiel'] as num).toInt() : int.tryParse(_t(x['rangCodeConfidentiel'])) ?? 0;
    if (k > max) max = k;
  }
  final rang = max + 1;
  final f = format.contains('{n}') ? format : matFormatCodePtmeGraine;
  return (code: f.replaceAll('{n}', rang.toString().padLeft(4, '0')).replaceAll('{aaaa}', '${date.year}'), rang: rang, annee: date.year);
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// COMPTABILITÉ : l'imputation analytique de la maternité (sous-comptes validés le 10/12/2026, sous le 7061 : 706110, 706120, 706130 ; modifiables par le comptable)
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Le centre de coût de la maternité (code du référentiel `centresCouts`).
const String matCentreCout = 'maternite';

/// Le RANG du sous-compte d'une ligne de facture dans le réglage `maternite.comptesProduits` (dans l'ordre de la graine : 0 accouchements, 1 CPN-CPoN-PF, 2 hospitalisation et
/// suites de couches), `-1` pour une ligne de la maternité sans sous-compte reconnu (imputée au centre « Maternité » sur le compte des prestations), `null` hors maternité.
/// [sejourMaternite] : la pièce est celle d'un séjour sur un lit de la maternité (ses journées d'hospitalisation vont au troisième sous-compte).
int? matRangSousCompte(Map<String, Object?> ligne, {bool sejourMaternite = false}) {
  final cat = _t(ligne['categorie']).toLowerCase();
  final secteur = _t(ligne['secteur'] ?? ligne['service']).toLowerCase();
  final d = _t(ligne['designation'] ?? ligne['libelle']).toLowerCase();
  final maternite = cat == 'maternite' || secteur.contains('maternit');
  if (maternite) {
    if (RegExp(r'accouch|c[ée]sar|d[ée]livrance|[ée]pisio|gatpa').hasMatch(d)) return 0;
    if (RegExp(r'\bcpn\b|\bcpon\b|pr[ée]natal|post-?natal|planification|contracep|\bpf\b').hasMatch(d)) return 1;
    if (RegExp(r'hospitalis|suites? de couches|journ[ée]e').hasMatch(d)) return 2;
    return -1;
  }
  if (sejourMaternite && (cat == 'hospitalisation' || RegExp(r'hospitalis|journ[ée]e|chambre').hasMatch(d))) return 2;
  return null;
}

/// IMPUTE les lignes de PRODUIT ([comptePrestations], crédit à l'encaissement, débit à la contre-passation) d'une écriture de caisse sur les sous-comptes de la maternité, au
/// prorata des lignes de la pièce qu'elle règle ([lignesVisees] : leurs identifiants ; vide : toutes), et pose le centre de coût « Maternité » sur la part de la maternité. Les
/// montants se répartissent en francs entiers (le reste à la dernière part) : l'écriture reste ÉQUILIBRÉE (RG-10). Sans ligne de la maternité, l'écriture ressort telle quelle.
/// [comptes] : `matComptesProduits(réglage)` ; un rang sans compte réglé reste au compte des prestations, au centre « Maternité ».
List<Map<String, Object?>> matImputerProduitsMaternite(List<Map<String, Object?>> ecriture,
    {required Map<String, Object?> facture,
    List<String> lignesVisees = const [],
    required List<({String compte, String libelle})> comptes,
    bool sejourMaternite = false,
    String comptePrestations = '706000'}) {
  final toutes = [for (final l in (facture['lignes'] as List? ?? const [])) (l as Map).cast<String, Object?>()];
  final base = lignesVisees.isEmpty ? toutes : [for (final l in toutes) if (lignesVisees.contains('${l['id']}')) l];
  // Les poids : le montant de chaque ligne, rangé par sous-compte (`null` : hors maternité).
  final poids = <int?, double>{};
  for (final l in base) {
    final m = _num(l['montant']) ?? ((_num(l['quantite']) ?? 0) * (_num(l['prixNet'] ?? l['prixUnitaire']) ?? 0));
    if (m <= 0) continue;
    final r = matRangSousCompte(l, sejourMaternite: sejourMaternite);
    poids[r] = (poids[r] ?? 0) + m.toDouble();
  }
  if (!poids.keys.any((k) => k != null)) return ecriture;
  final total = poids.values.fold<double>(0, (a, b) => a + b);
  final ordre = poids.keys.toList()..sort((a, b) => (a ?? 99).compareTo(b ?? 99));
  String compteDe(int? rang) => rang == null || rang < 0 || rang >= comptes.length ? comptePrestations : comptes[rang].compte;
  final sortie = <Map<String, Object?>>[];
  for (final e in ecriture) {
    final credit = _num(e['credit']) ?? 0, debit = _num(e['debit']) ?? 0;
    if (_t(e['compte']) != comptePrestations || e['remiseAccordee'] == true || (credit <= 0 && debit <= 0)) {
      sortie.add(e);
      continue;
    }
    final sens = credit > 0 ? 'credit' : 'debit';
    final montant = (credit > 0 ? credit : debit).toDouble();
    var reste = montant;
    for (var i = 0; i < ordre.length; i++) {
      final rang = ordre[i];
      final part = i == ordre.length - 1 ? reste : (montant * poids[rang]! / total).floorToDouble();
      reste -= part;
      if (part <= 0) continue;
      sortie.add({
        ...e,
        'compte': compteDe(rang),
        'credit': sens == 'credit' ? part : 0.0,
        'debit': sens == 'debit' ? part : 0.0,
        if (rang != null) 'centreCout': matCentreCout,
        if (rang != null && rang >= 0 && rang < comptes.length) 'imputationMaternite': 'proposée, à valider par le comptable',
      });
    }
  }
  return sortie;
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// STOCK : la sortie FEFO d'un soin (vaccin du nouveau-né, méthode de planification familiale)
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// LA SORTIE D'UN SOIN par lot, dans l'ordre FEFO (RG-05) : le mécanisme EXISTANT des lots et péremptions (`stkAllouerFefo`, par la sortie interne du stock de détail), valorisée
/// au PAMP. RG-03 : si le stock de détail ne couvre pas la quantité, RIEN ne sort et le refus nomme l'article (`STOCK_INSUFFISANT`). Le mouvement porte son circuit ([circuit]) et
/// son libellé ([libelle]), le patient ([destination]) et la pièce ([justificatif]). Rend ce que la sortie de dotation rend (mouvements, correctifs, lignes servies lot par lot).
({List<StkFiche> mouvements, List<({Object? id, StkFiche patch, StkFiche avant})> produits, List<({Object? id, StkFiche patch, StkFiche avant})> lots, List<StkFiche> lignes, num? valeur})
    stkSortieSoinFefo({
  required Object? produitId,
  required num quantite,
  required Iterable<StkFiche> produits,
  required Iterable<StkFiche> lots,
  required Iterable<StkFiche> mouvementsExistants,
  required String destination,
  required String justificatif,
  required String circuit,
  required String libelle,
  required String instant,
  required String utilisateur,
}) {
  if (!(quantite > 0)) throw const StkRefus('QUANTITE_INVALIDE', 'La quantité sortie doit être strictement positive.', 'Corriger la quantité.');
  final s = stkSortieDotationPersonnel(
      lignes: [
        {'produitId': produitId, 'quantite': quantite}
      ],
      produits: produits,
      lots: lots,
      mouvementsExistants: mouvementsExistants,
      beneficiaire: destination,
      justificatif: justificatif,
      instant: instant,
      utilisateur: utilisateur);
  return (
    mouvements: [for (final mv in s.mouvements) {...mv, 'typeLabel': libelle, 'circuit': circuit}],
    produits: s.produits,
    lots: s.lots,
    lignes: s.lignes,
    valeur: s.valeur,
  );
}

/// Le numéro du lot pris par la sortie (le premier lot FEFO servi), ou `null` quand la quantité est sortie sans lot suivi ; plusieurs lots : leurs numéros joints.
String? stkLotsServis(List<StkFiche> lignes) {
  final l = [for (final x in lignes) if (_t(x['lot']).isNotEmpty) _t(x['lot'])];
  return l.isEmpty ? null : l.toSet().join(', ');
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// DOSSIER OBSTÉTRICAL : groupe / Rhésus, utérus cicatriciel, GHR, référence
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// L'ALERTE D'INCOMPATIBILITÉ RHÉSUS : la mère est Rhésus NÉGATIF et le procréateur Rhésus positif ou inconnu (surveillance, prévention anti-D à décider par le praticien).
/// `null` sans alerte (mère Rhésus positif, ou groupe de la mère non renseigné).
String? matAlerteRhesus({Object? groupeMere, Object? groupeProcreateur}) {
  final m = _t(groupeMere).replaceAll(' ', '');
  if (m.isEmpty || !matAntiDRequis(m)) return null;
  final p = _t(groupeProcreateur).replaceAll(' ', '');
  if (p.endsWith('-') || p.toLowerCase().contains('neg')) return null;
  return p.isEmpty
      ? 'Mère Rhésus négatif ($m), Rhésus du procréateur inconnu : risque d’incompatibilité, à surveiller.'
      : 'Mère Rhésus négatif ($m), procréateur Rhésus positif ($p) : risque d’incompatibilité Rhésus, à surveiller.';
}

/// L'UTÉRUS CICATRICIEL : une ou plusieurs césariennes antérieures (signalé, jamais classé à la place de la sage-femme).
String? matAlerteUterusCicatriciel(Object? cesariennesAnterieures) {
  final n = _num(cesariennesAnterieures) ?? 0;
  return n > 0 ? 'Utérus cicatriciel : ${n.toInt()} césarienne(s) antérieure(s).' : null;
}

/// « Marquer GHR » (grossesse à haut risque) : le motif est obligatoire.
({String code, String motif, String geste})? matRefusMarquerGhr(Object? motif) =>
    _t(motif).isEmpty ? (code: 'MOTIF_GHR_REQUIS', motif: 'Une grossesse se classe « à haut risque » avec son motif.', geste: 'Écrire le motif du classement.') : null;

/// « Référer » : la structure de destination et le motif sont obligatoires.
({String code, String motif, String geste})? matRefusReference({Object? structure, Object? motif}) {
  if (_t(structure).isEmpty) return (code: 'STRUCTURE_REQUISE', motif: 'Une référence nomme la structure qui reçoit la patiente.', geste: 'Saisir la structure de destination.');
  if (_t(motif).isEmpty) return (code: 'MOTIF_REFERENCE_REQUIS', motif: 'Une référence porte son motif.', geste: 'Écrire le motif de la référence.');
  return null;
}
