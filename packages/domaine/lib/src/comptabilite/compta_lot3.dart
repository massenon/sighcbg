/// COMPTA : « Rapprochement MECeF ↔ comptabilité », « Comptes de tiers & lettrage », « Clôture mensuelle », « Export comptable » (lot 2 des écrans décidés par la
/// Direction le 08/12/2026 ; fiche : `docs/suivi/LOTS-ECRANS-2026-12-08.md`, RD-L2-05 à 08).
///
///  * Rapprochement : l'état du domaine ([rapprocherMecefComptabilite], comptabilité à l'ENCAISSEMENT, définition adoptée le 08/12/2026, VC-14) MOIS PAR MOIS ; un écart
///    se JUSTIFIE (texte daté), jamais ne se compense. Lecture seule des pièces (décision : lecture seule pour les dossiers financiers et MECeF).
///  * Comptes de tiers : les lignes des comptes LETTRABLES ([cpcLettrable] : classes 40 à 47 du plan OHADA), rangées par type de tiers d'après le référentiel des comptes
///    en vigueur ([CpaComptesSyscohada] : 411110 patients, 411120 assureurs, 416 litiges, 419100 caution) ; le lettrage réutilise [cpcLettrer] / [cpcDelettrer].
///    L'échéance d'une ligne sans échéance propre est sa date plus un délai réglé (proposition à valider par le comptable).
///  * Clôture mensuelle : trois contrôles (pièces équilibrées, aucun brouillon, rapprochement MECeF concordant ou justifié) ; un mois CLOS ferme la saisie de ses
///    écritures ([cmGardeEcriture], tenue au moteur du magasin) ; le rouvrir est un geste réservé MOTIVÉ. Rien ne se supprime : la fiche du mois garde son historique.
///  * Export comptable : FEC générique, archive CSV, ou Sage Saari (gabarit à valider par le comptable, VC-10) ; l'historique garde les paramètres pour régénérer à l'identique.
///
/// Fonctions PURES ; un refus se nomme (code, motif, geste).
library;

import '../caisse/rapprochement_mecef_compta.dart';
import '../hospitalisation/hos_passerelles.dart' show RefusHosMat;
import 'cpa_referentiels.dart' show cpaJournalReserve;
import 'cpa_syscohada.dart' show CpaComptesSyscohada, cpaChampsIntangibles, cpaExportSage;
import 'cpa_v2.dart' show cpaExportFec;
import 'cpc_archive.dart' show cpcFormatEcrituresCsv;
import 'cpc_exercice.dart' show cpcLettrable;
import 'cpd_bareme_aib.dart' show cpdCompteAibRetenu, cpdCompteAibSubi, cpdCompteAibSubiAncienneGraine, cpdCompteAibSubiDecide;
import 'cpd_parametres_aib.dart' show cpaRubriqueComptes;

typedef FicheCpt = Map<String, Object?>;

String _t(Object? v) => '${v ?? ''}'.trim();
bool _archive(FicheCpt f) => f['statut'] == 'archive' || f['archive'] == true;
double _n(Object? v) => v is num ? v.toDouble() : (double.tryParse(_t(v).replaceAll(',', '.').replaceAll(' ', '')) ?? 0);
String _jour(Object? v) {
  final s = _t(v);
  return s.length >= 10 ? s.substring(0, 10) : s;
}

String _mois(Object? v) {
  final s = _t(v);
  return s.length >= 7 ? s.substring(0, 7) : '';
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// PARAMÈTRES (définitions dans `parametres/definitions_lot3.dart`)
// ---------------------------------------------------------------------------------------------------------------------------------------------

const String cleCtEcheanceJours = 'comptabilite.tiersEcheanceJours';

/// Les comptes d'AIB lus par le rapprochement (retenu et subi), graines du référentiel AIB, et l'ancienne graine de l'AIB subi (4492, avant RD-N70).
const List<String> rmcComptesAib = [cpdCompteAibRetenu, cpdCompteAibSubi, cpdCompteAibSubiAncienneGraine];

/// LES COMPTES D'AIB DU RAPPROCHEMENT (passe d'intégration du 09/12/2026) : ceux qu'ont pu porter les écritures ÉMISES, sans en réécrire aucune — les comptes retenu et subi
/// de TOUTES les versions de la rubrique `comptes` des paramètres de l'AIB ([versionsAib] : la collection `parametresAib`, archivées comprises : une pièce garde le compte de
/// sa date), la graine du code, et le compte d'AIB subi DÉCIDÉ (VC-15, tableau des comptes du 07/12/2026 : [cpdCompteAibSubiDecide], 449200). Une écriture d'AIB subi
/// passée en 4492 (graine d'avant la décision) comme en 449200 est ainsi comptée au même titre.
List<String> rmcComptesAibDe(Iterable<FicheCpt> versionsAib) {
  final s = <String>{...rmcComptesAib, cpdCompteAibSubiDecide};
  for (final f in versionsAib) {
    if ('${f['rubrique'] ?? ''}' != cpaRubriqueComptes) continue;
    for (final k in const ['compteAibSubi', 'compteAibRetenu']) {
      final c = '${f[k] ?? ''}'.trim();
      if (c.isNotEmpty) s.add(c);
    }
  }
  return s.toList()..sort();
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// 1. RAPPROCHEMENT MECeF ↔ COMPTABILITÉ, MOIS PAR MOIS
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Le rapprochement du [mois] (`AAAA-MM`) : les pièces et les écritures DATÉES de ce mois, hors journaux réservés de clôture et d'à-nouveaux (CL, AN : des soldes
/// reportés d'une période antérieure, pas des mouvements du mois).
/// [comptesAib] : les comptes d'AIB à lire ([rmcComptesAibDe] des paramètres de l'AIB) ; absent, la graine et le compte décidé.
RapprochementMecefCompta rmcDuMois(String mois,
        {required Iterable<FicheCpt> factures,
        required Iterable<FicheCpt> avoirs,
        required Iterable<FicheCpt> ecritures,
        Iterable<String> piecesCompagnies = const [],
        Iterable<String>? comptesAib}) =>
    rapprocherMecefComptabilite(
        factures: [for (final f in factures) if (_mois(f['date']) == mois) f],
        avoirs: [for (final a in avoirs) if (_mois(a['date']) == mois) a],
        ecritures: [for (final e in ecritures) if (_mois(e['date']) == mois && !cpaJournalReserve(e['journal'])) e],
        piecesCompagnies: piecesCompagnies,
        comptesAib: comptesAib ?? rmcComptesAibDe(const []));

/// Les mois qui portent une pièce normalisée ou une écriture, du plus récent au plus ancien.
List<String> rmcMois({required Iterable<FicheCpt> factures, required Iterable<FicheCpt> ecritures}) {
  final s = <String>{
    for (final f in factures) if (!_archive(f) && _mois(f['date']).isNotEmpty) _mois(f['date']),
    for (final e in ecritures) if (!_archive(e) && _mois(e['date']).isNotEmpty) _mois(e['date']),
  };
  return s.toList()..sort((a, b) => b.compareTo(a));
}

const String rmcConcorde = 'concorde';
const String rmcExcedent = 'excedent';
const String rmcManque = 'manque';

const List<({String code, String libelle})> rmcTypesEcart = [
  (code: rmcConcorde, libelle: 'Concordant'),
  (code: rmcExcedent, libelle: 'Comptabilisé au-delà du MECeF'),
  (code: rmcManque, libelle: 'Comptabilisé en deçà du MECeF'),
];

String rmcLibelleType(String c) => rmcTypesEcart.where((e) => e.code == c).map((e) => e.libelle).firstOrNull ?? c;

/// Le TYPE D'ÉCART : concordant (au franc près), comptabilisé au-delà (écart positif) ou en deçà (écart négatif).
String rmcTypeEcart(RapprochementMecefCompta r) => r.concorde ? rmcConcorde : (r.ecart > 0 ? rmcExcedent : rmcManque);

/// La justification EN VIGUEUR d'un mois (la plus récente non archivée), ou `null`.
FicheCpt? rmcJustification(String mois, Iterable<FicheCpt> justifications) {
  final l = [for (final j in justifications) if (!_archive(j) && _t(j['mois']) == mois) j]..sort((a, b) => _t(a['le']).compareTo(_t(b['le'])));
  return l.lastOrNull;
}

/// Le refus de JUSTIFIER un écart, ou `null` : il y a un écart, et le texte dit pourquoi (dix caractères au moins).
RefusHosMat? rmcRefusJustifier(RapprochementMecefCompta r, String texte) {
  if (r.concorde) return const RefusHosMat('RAPPROCHEMENT_CONCORDANT', 'Ce mois concorde : il n’y a pas d’écart à justifier.', 'Aucun geste.');
  if (texte.trim().length < 10) return const RefusHosMat('JUSTIFICATION_REQUISE', 'La justification d’un écart dit sa cause (dix caractères au moins).', 'Écrire la cause de l’écart et la pièce qui le prouve.');
  return null;
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// 2. COMPTES DE TIERS & LETTRAGE
// ---------------------------------------------------------------------------------------------------------------------------------------------

const List<({String code, String libelle})> ctTypesTiers = [
  (code: 'patients', libelle: 'Patients'),
  (code: 'assureurs', libelle: 'Compagnies d’assurance'),
  (code: 'litiges', libelle: 'Créances litigieuses'),
  (code: 'caution', libelle: 'Cautions reçues'),
  (code: 'fournisseurs', libelle: 'Fournisseurs'),
  (code: 'personnel', libelle: 'Personnel'),
  (code: 'etat', libelle: 'État et organismes'),
  (code: 'autres', libelle: 'Autres tiers'),
];

String ctLibelleType(String c) => ctTypesTiers.where((e) => e.code == c).map((e) => e.libelle).firstOrNull ?? c;

/// Le TYPE DE TIERS d'un compte : d'abord les comptes du référentiel en vigueur (patients, assureurs, litiges, caution), puis la classe du plan OHADA (40 fournisseurs,
/// 42 et 43 personnel, 44 État) ; `null` pour un compte non lettrable.
String? ctTypeDe(Object? compte, CpaComptesSyscohada r) {
  final c = _t(compte);
  if (!cpcLettrable(c)) return null;
  if (c == r.creancePatient) return 'patients';
  if (c == r.creanceCompagnie) return 'assureurs';
  if (c == r.creanceLitigieuse) return 'litiges';
  if (c == r.caution) return 'caution';
  if (c.startsWith('40')) return 'fournisseurs';
  if (c.startsWith('42') || c.startsWith('43')) return 'personnel';
  if (c.startsWith('44')) return 'etat';
  return 'autres';
}

/// L'ÉCHÉANCE d'une ligne : la sienne (`echeance`), sinon sa date plus [delaiJours].
String ctEcheance(FicheCpt e, int delaiJours) {
  if (_jour(e['echeance']).isNotEmpty) return _jour(e['echeance']);
  final d = DateTime.tryParse(_jour(e['date']));
  if (d == null) return '';
  final x = d.add(Duration(days: delaiJours));
  return '${x.year}-${'${x.month}'.padLeft(2, '0')}-${'${x.day}'.padLeft(2, '0')}';
}

/// LES LIGNES DES COMPTES DE TIERS (non archivées) : type de tiers, tiers lu (`tiersNom`, sinon libellé du compte), montant net, lettrée ou non, échéance, échue (non
/// lettrée, au débit, échéance passée au [jour]).
List<FicheCpt> ctLignes(Iterable<FicheCpt> ecritures, {required String jour, required int delaiJours, CpaComptesSyscohada? comptes}) {
  final r = comptes ?? CpaComptesSyscohada.enVigueur();
  final out = <FicheCpt>[];
  for (final e in ecritures) {
    if (_archive(e)) continue;
    final type = ctTypeDe(e['compte'], r);
    if (type == null) continue;
    final net = _n(e['debit']) - _n(e['credit']);
    final lettre = _t(e['lettrage']).isNotEmpty;
    final ech = ctEcheance(e, delaiJours);
    out.add({
      ...e,
      'typeTiers': type,
      'tiers': _t(e['tiersNom']).isNotEmpty ? _t(e['tiersNom']) : (_t(e['tiers']).isNotEmpty ? _t(e['tiers']) : _t(e['compteLibelle'])),
      'net': net,
      'lettre': lettre ? 'oui' : 'non',
      'echeanceCalc': ech,
      'echu': !lettre && net > 0 && ech.isNotEmpty && ech.compareTo(jour) < 0 ? 'oui' : 'non',
    });
  }
  return out;
}

/// Les SOLDES d'un ensemble de lignes ([ctLignes]) : solde, non lettré, échu.
({double solde, double nonLettre, double echu}) ctSoldes(Iterable<FicheCpt> lignes) {
  var s = 0.0, nl = 0.0, ech = 0.0;
  for (final l in lignes) {
    final net = _n(l['net']);
    s += net;
    if (l['lettre'] != 'oui') nl += net;
    if (l['echu'] == 'oui') ech += net;
  }
  return (solde: s, nonLettre: nl, echu: ech);
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// 3. CLÔTURE MENSUELLE
// ---------------------------------------------------------------------------------------------------------------------------------------------

const String cmOuvert = 'ouvert';
const String cmClos = 'clos';
const String cmRouvert = 'rouvert';

const List<({String code, String libelle})> cmStatuts = [
  (code: cmOuvert, libelle: 'Ouvert'),
  (code: cmClos, libelle: 'Clos'),
  (code: cmRouvert, libelle: 'Rouvert'),
];

String cmLibelleStatut(String c) => cmStatuts.where((e) => e.code == c).map((e) => e.libelle).firstOrNull ?? c;

/// La fiche de clôture d'un mois, ou `null`.
FicheCpt? cmFiche(String mois, Iterable<FicheCpt> clotures) => clotures.where((c) => !_archive(c) && _t(c['mois']) == mois).firstOrNull;

/// L'ÉTAT d'un mois : clos, rouvert (une clôture puis une réouverture), sinon ouvert (aucune fiche, ou une fiche qui ne porte que des contrôles).
String cmEtat(String mois, Iterable<FicheCpt> clotures) {
  final e = _t(cmFiche(mois, clotures)?['etat']);
  return e == cmClos || e == cmRouvert ? e : cmOuvert;
}

/// LES CONTRÔLES d'un mois : `(code, libelle, ok, detail)`. Pièces équilibrées (RG-10, par numéro de pièce), aucun brouillon, rapprochement MECeF concordant ou justifié.
List<({String code, String libelle, bool ok, String detail})> cmControles(String mois,
    {required Iterable<FicheCpt> ecritures, required RapprochementMecefCompta rapprochement, FicheCpt? justification}) {
  final ecr = [for (final e in ecritures) if (!_archive(e) && _mois(e['date']) == mois) e];
  final parPiece = <String, double>{};
  for (final e in ecr) {
    final k = '${_t(e['journal'])}|${_t(e['numero'])}';
    parPiece[k] = (parPiece[k] ?? 0) + _n(e['debit']) - _n(e['credit']);
  }
  final desequilibrees = [for (final x in parPiece.entries) if (x.value.abs() >= 1) x.key.split('|').last];
  final brouillons = {for (final e in ecr) if (_t(e['statut']) == 'brouillon') _t(e['numero'])};
  final rmcOk = rapprochement.concorde || justification != null;
  return [
    (
      code: 'pieces_equilibrees',
      libelle: 'Pièces équilibrées (débit = crédit)',
      ok: desequilibrees.isEmpty,
      detail: desequilibrees.isEmpty ? '${parPiece.length} pièce(s)' : 'Déséquilibrées : ${desequilibrees.take(5).join(', ')}${desequilibrees.length > 5 ? '…' : ''}'
    ),
    (
      code: 'aucun_brouillon',
      libelle: 'Aucune écriture en brouillon',
      ok: brouillons.isEmpty,
      detail: brouillons.isEmpty ? 'Toutes validées' : '${brouillons.length} pièce(s) en brouillon : ${brouillons.take(5).join(', ')}${brouillons.length > 5 ? '…' : ''}'
    ),
    (
      code: 'rapprochement_mecef',
      libelle: 'Rapprochement MECeF ↔ comptabilité',
      ok: rmcOk,
      detail: rapprochement.concorde ? 'Concordant' : (justification != null ? 'Écart justifié' : 'Écart non justifié')
    ),
  ];
}

/// UNE ALERTE de la clôture mensuelle (L3, Direction, 09/12/2026) : elle SIGNALE et nomme le poste en cause, elle ne bloque jamais la clôture.
typedef AlerteClotureMois = ({String code, String poste, String detail});

const String cmAlerteTrou = 'PLAGE_NUMEROS_MANQUANTS';
const String cmAlertePosteNonSynchronise = 'POSTE_NON_SYNCHRONISE';

final RegExp _numeroEcriture = RegExp(r'^([A-Z0-9]+)-(\d{4})-(\d+)$');

/// LES PLAGES D'ÉCRITURES PAR POSTE (VD-19, L3 du 09/12/2026) : ALERTES seulement, jamais un refus.
///  * TROUS : dans chaque journal, un rang compris entre le plus petit et le plus grand numéro des écritures DATÉES du [mois] qui n'est porté par aucune écriture de l'année
///    (archivées comprises : un numéro ne se réutilise jamais). Le trou est attribué au poste de la PLAGE qui le contient ([plages] : `journal`, `annee`, `debut`, `fin`,
///    `appareil` ou `poste` — attribuées par la mère, RD-N19), à défaut au poste que portent les écritures voisines (`appareil` ou `poste`), sinon « poste non identifié ».
///  * POSTE NON SYNCHRONISÉ : un poste de la clinique ([postes] : `id` ou `poste`, et `vuLe`, le dernier battement reçu par la mère) qui ne s'est pas manifesté depuis la FIN
///    du mois : ses écritures du mois peuvent ne pas être arrivées. Un poste jamais vu est signalé aussi.
List<AlerteClotureMois> cmAlertesPlagesPostes(String mois,
    {required Iterable<FicheCpt> ecritures, Iterable<FicheCpt> plages = const [], Iterable<FicheCpt> postes = const []}) {
  if (!RegExp(r'^\d{4}-\d{2}$').hasMatch(mois)) return const [];
  final annee = mois.substring(0, 4);
  final alertes = <AlerteClotureMois>[];
  // Les rangs de l'année, par journal ; ceux du mois ; le poste de chaque rang quand l'écriture le porte.
  final rangsAnnee = <String, Set<int>>{};
  final rangsMois = <String, Set<int>>{};
  final posteDuRang = <String, Map<int, String>>{};
  for (final e in ecritures) {
    final m = _numeroEcriture.firstMatch(_t(e['numero']));
    if (m == null || m.group(2) != annee) continue;
    final j = m.group(1)!, r = int.parse(m.group(3)!);
    rangsAnnee.putIfAbsent(j, () => {}).add(r);
    final p = _t(e['appareil']).isNotEmpty ? _t(e['appareil']) : _t(e['poste']);
    if (p.isNotEmpty) posteDuRang.putIfAbsent(j, () => {})[r] = p;
    if (!_archive(e) && _mois(e['date']) == mois) rangsMois.putIfAbsent(j, () => {}).add(r);
  }
  String posteDe(String journal, int r) {
    for (final p in plages) {
      if (_archive(p) || _t(p['journal']) != journal) continue;
      if (_t(p['annee']).isNotEmpty && _t(p['annee']) != annee) continue;
      if (r >= _n(p['debut']) && r <= _n(p['fin'])) return _t(p['appareil']).isNotEmpty ? _t(p['appareil']) : _t(p['poste']);
    }
    final connus = posteDuRang[journal] ?? const <int, String>{};
    final avant = connus.keys.where((k) => k < r).fold<int?>(null, (a, k) => a == null || k > a ? k : a);
    final apres = connus.keys.where((k) => k > r).fold<int?>(null, (a, k) => a == null || k < a ? k : a);
    if (avant != null && apres != null && connus[avant] == connus[apres]) return connus[avant]!;
    return 'poste non identifié';
  }

  final journaux = rangsMois.keys.toList()..sort();
  for (final j in journaux) {
    final du = rangsMois[j]!;
    final lo = du.reduce((a, b) => a < b ? a : b), hi = du.reduce((a, b) => a > b ? a : b);
    final parPoste = <String, List<int>>{};
    for (var r = lo; r <= hi; r++) {
      if (!rangsAnnee[j]!.contains(r)) parPoste.putIfAbsent(posteDe(j, r), () => []).add(r);
    }
    for (final x in (parPoste.entries.toList()..sort((a, b) => a.key.compareTo(b.key)))) {
      final n = [for (final r in x.value) '$j-$annee-${'$r'.padLeft(5, '0')}'];
      alertes.add((
        code: cmAlerteTrou,
        poste: x.key,
        detail: 'Journal $j : ${n.length} numéro(s) manquant(s) (${n.take(5).join(', ')}${n.length > 5 ? '…' : ''}) — poste en cause : ${x.key}.'
      ));
    }
  }

  // La fin du mois : le premier jour du mois suivant.
  final a = int.parse(annee), mm = int.parse(mois.substring(5, 7));
  final suivant = '${mm == 12 ? a + 1 : a}-${'${mm == 12 ? 1 : mm + 1}'.padLeft(2, '0')}-01';
  final vus = [...postes]..sort((x, y) => (_t(x['poste']).isNotEmpty ? _t(x['poste']) : _t(x['id'])).compareTo(_t(y['poste']).isNotEmpty ? _t(y['poste']) : _t(y['id'])));
  for (final p in vus) {
    if (_archive(p)) continue;
    final nom = _t(p['poste']).isNotEmpty ? _t(p['poste']) : _t(p['id']);
    if (nom.isEmpty) continue;
    final vu = _t(p['vuLe']);
    if (vu.isEmpty || vu.substring(0, vu.length < 10 ? vu.length : 10).compareTo(suivant) < 0) {
      alertes.add((
        code: cmAlertePosteNonSynchronise,
        poste: nom,
        detail: vu.isEmpty
            ? 'Le poste $nom ne s’est jamais synchronisé : ses écritures du mois peuvent manquer.'
            : 'Le poste $nom ne s’est pas synchronisé depuis le ${_jourFr(vu)} : ses écritures de la fin du mois peuvent manquer.'
      ));
    }
  }
  return alertes;
}

String _jourFr(String iso) => iso.length >= 10 ? '${iso.substring(8, 10)}/${iso.substring(5, 7)}/${iso.substring(0, 4)}' : iso;

/// Le refus de CLÔTURER un mois (geste réservé), ou `null` : mois terminé au [jour], pas déjà clos, tous les contrôles passés.
RefusHosMat? cmRefusCloturer(String mois, {required String jour, required Iterable<FicheCpt> clotures, required List<({String code, String libelle, bool ok, String detail})> controles}) {
  if (!RegExp(r'^\d{4}-\d{2}$').hasMatch(mois)) return const RefusHosMat('MOIS_ILLISIBLE', 'Le mois n’est pas lisible (AAAA-MM).', 'Choisir le mois.');
  if (mois.compareTo(_mois(jour)) >= 0) return const RefusHosMat('MOIS_NON_TERMINE', 'Un mois se clôt quand il est terminé.', 'Attendre le premier jour du mois suivant.');
  if (cmEtat(mois, clotures) == cmClos) return const RefusHosMat('MOIS_DEJA_CLOS', 'Ce mois est déjà clos.', 'Aucun geste.');
  final ko = [for (final c in controles) if (!c.ok) c.libelle];
  if (ko.isNotEmpty) return RefusHosMat('CLOTURE_CONTROLE_ECHEC', 'Contrôle en échec : ${ko.join(' ; ')}.', 'Corriger ce que le contrôle signale, puis relancer les contrôles.');
  return null;
}

/// Le refus de ROUVRIR un mois (geste réservé), ou `null` : le mois est clos et le motif est écrit.
RefusHosMat? cmRefusRouvrir(String mois, {required Iterable<FicheCpt> clotures, required String motif}) {
  if (cmEtat(mois, clotures) != cmClos) return const RefusHosMat('MOIS_NON_CLOS', 'Ce mois n’est pas clos.', 'Aucun geste.');
  if (motif.trim().length < 3) return const RefusHosMat('REOUVERTURE_MOTIF_REQUIS', 'La réouverture d’un mois clos porte son motif.', 'Écrire le motif de la réouverture.');
  return null;
}

/// LA GARDE de la collection `ecritures` : une écriture datée d'un mois CLOS ne s'insère pas, ne s'archive pas et ne change ni ses champs comptables ni son statut ;
/// le lettrage et le rattachement d'un document restent ouverts. `null` : permis.
String? cmGardeEcriture(String op, FicheCpt fiche, FicheCpt? avant, Iterable<FicheCpt> clotures) {
  final mois = _mois((avant ?? fiche)['date']);
  final moisApres = _mois(fiche['date']);
  bool clos(String m) => m.isNotEmpty && cmEtat(m, clotures) == cmClos;
  if (!clos(mois) && !clos(moisApres)) return null;
  final m = clos(mois) ? mois : moisApres;
  const geste = 'Geste : écrire la correction sur un mois ouvert, ou faire rouvrir le mois (geste réservé, motif).';
  if (op == 'inserer') return 'MOIS_CLOS : le mois $m est clos, aucune écriture ne s’y ajoute. $geste';
  if (op == 'archiver') return 'MOIS_CLOS : le mois $m est clos, ses écritures ne s’archivent pas. $geste';
  if (op != 'modifier' || avant == null) return null;
  for (final k in [...cpaChampsIntangibles, 'statut']) {
    if (_t(avant[k]) != _t(fiche[k]) && !((k == 'debit' || k == 'credit') && (_n(avant[k]) * 100).round() == (_n(fiche[k]) * 100).round())) {
      return 'MOIS_CLOS : le mois $m est clos, le champ « $k » de ses écritures ne se modifie plus. $geste';
    }
  }
  return null;
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// 4. EXPORT COMPTABLE
// ---------------------------------------------------------------------------------------------------------------------------------------------

const String exFec = 'fec';
const String exArchive = 'archive';
// Le code du format (passe du 09/12/2026, cliquet `messages_supprimes`) : « sage_saari », jamais le seul mot du logiciel de l'inventaire d'origine.
const String exSage = 'sage_saari';

const List<({String code, String libelle})> exFormats = [
  (code: exFec, libelle: 'FEC générique (CSV)'),
  (code: exArchive, libelle: 'Archive des écritures (CSV)'),
  (code: exSage, libelle: 'Sage Saari (gabarit à valider par le comptable)'),
];

String exLibelleFormat(String c) => exFormats.where((e) => e.code == c).map((e) => e.libelle).firstOrNull ?? c;

/// Les écritures EXPORTÉES : non archivées, datées dans [du]…[au] (bornes incluses), du [journal] (vide = tous), triées par date puis numéro.
List<FicheCpt> exEcritures(Iterable<FicheCpt> ecritures, {required String du, required String au, String journal = ''}) => [
      for (final e in ecritures)
        if (!_archive(e) && _jour(e['date']).compareTo(du) >= 0 && _jour(e['date']).compareTo(au) <= 0 && (journal.isEmpty || _t(e['journal']) == journal)) e
    ]..sort((a, b) => '${_jour(a['date'])}${_t(a['numero'])}'.compareTo('${_jour(b['date'])}${_t(b['numero'])}'));

/// Le refus d'un EXPORT, ou `null` : format connu, période lisible et dans l'ordre, au moins une écriture.
///
/// [ecritures] (11/12/2026) : toutes les écritures du poste ; données, le refus `EXPORT_VIDE` DIT où se trouvent les écritures (première et dernière date, du [journal]) et
/// propose la période des dernières écritures, au lieu d'un simple « élargir la période ».
RefusHosMat? exRefus({required String format, required String du, required String au, required int nbEcritures, Iterable<FicheCpt>? ecritures, String journal = ''}) {
  if (!exFormats.any((f) => f.code == format)) return const RefusHosMat('EXPORT_FORMAT_INCONNU', 'Le format d’export n’est pas connu.', 'Choisir le format.');
  if (DateTime.tryParse(du) == null || DateTime.tryParse(au) == null || au.compareTo(du) < 0) {
    return const RefusHosMat('EXPORT_PERIODE', 'La période de l’export est vide ou à l’envers.', 'Choisir le début et la fin de la période.');
  }
  if (nbEcritures == 0) {
    if (ecritures == null) return const RefusHosMat('EXPORT_VIDE', 'Aucune écriture sur cette période (et ce journal).', 'Élargir la période, ou choisir un autre journal.');
    final periode = 'du ${_jourFr(du)} au ${_jourFr(au)}${journal.isEmpty ? '' : ' (journal $journal)'}';
    final e = exEtendue(ecritures, journal: journal);
    if (e == null) {
      return RefusHosMat('EXPORT_VIDE', 'Aucune écriture $periode : ${journal.isEmpty ? 'ce poste ne porte encore aucune écriture' : 'ce journal ne porte encore aucune écriture'}.',
          'Les écritures naissent des encaissements, des dépenses et des saisies au journal ; ${journal.isEmpty ? 'en saisir ou attendre la synchronisation' : 'choisir « Tous les journaux »'}.');
    }
    final d = exPeriodeDernieres(ecritures, journal: journal)!;
    return RefusHosMat(
        'EXPORT_VIDE',
        'Aucune écriture $periode. Les écritures ${journal.isEmpty ? '' : 'du journal $journal '}vont du ${_jourFr(e.du)} au ${_jourFr(e.au)} (${e.nombre} ligne${e.nombre > 1 ? 's' : ''}).',
        'Choisir la période des dernières écritures : du ${_jourFr(d.du)} au ${_jourFr(d.au)}.');
  }
  return null;
}

/// L'ÉTENDUE des écritures (11/12/2026) : première et dernière date des écritures non archivées du [journal] (vide = tous) et leur nombre de lignes ; `null` s'il n'y en a aucune.
({String du, String au, int nombre})? exEtendue(Iterable<FicheCpt> ecritures, {String journal = ''}) {
  String? du, au;
  var n = 0;
  for (final e in ecritures) {
    if (_archive(e) || (journal.isNotEmpty && _t(e['journal']) != journal)) continue;
    final j = _jour(e['date']);
    if (DateTime.tryParse(j) == null) continue;
    n++;
    if (du == null || j.compareTo(du) < 0) du = j;
    if (au == null || j.compareTo(au) > 0) au = j;
  }
  return du == null ? null : (du: du, au: au!, nombre: n);
}

/// La PÉRIODE DES DERNIÈRES ÉCRITURES : le mois civil de la dernière écriture (du premier au dernier jour du mois) ; `null` sans écriture.
({String du, String au})? exPeriodeDernieres(Iterable<FicheCpt> ecritures, {String journal = ''}) {
  final e = exEtendue(ecritures, journal: journal);
  if (e == null) return null;
  final d = DateTime.parse(e.au);
  String p(int x) => x.toString().padLeft(2, '0');
  final fin = DateTime(d.year, d.month + 1, 0);
  return (du: '${d.year}-${p(d.month)}-01', au: '${fin.year}-${p(fin.month)}-${p(fin.day)}');
}

/// La PÉRIODE PROPOSÉE à l'ouverture de « Exporter les écritures » (11/12/2026) : le mois précédant [aujourdhui] s'il porte des écritures ; sinon la période des dernières
/// écritures ; sans aucune écriture, le mois précédent (le refus dira alors qu'il n'y en a pas).
({String du, String au}) exPeriodeParDefaut(Iterable<FicheCpt> ecritures, {required DateTime aujourdhui}) {
  String p(int x) => x.toString().padLeft(2, '0');
  final debut = DateTime(aujourdhui.year, aujourdhui.month - 1, 1);
  final fin = DateTime(aujourdhui.year, aujourdhui.month, 0);
  final prec = (du: '${debut.year}-${p(debut.month)}-01', au: '${fin.year}-${p(fin.month)}-${p(fin.day)}');
  if (exEcritures(ecritures, du: prec.du, au: prec.au).isNotEmpty) return prec;
  return exPeriodeDernieres(ecritures) ?? prec;
}

/// Le CONTENU d'un export au [format] (le même pour les mêmes écritures : « télécharger à nouveau » régénère le fichier à l'identique).
String exContenu(String format, List<FicheCpt> ecritures, {Iterable<FicheCpt> comptes = const []}) => switch (format) {
      exSage => cpaExportSage(ecritures),
      exArchive => cpcFormatEcrituresCsv(ecritures),
      _ => cpaExportFec(ecritures, comptes: comptes),
    };

/// Le NOM du fichier d'un export.
String exNomFichier(String format, {required String du, required String au, String journal = ''}) =>
    'export-${format == exSage ? 'sage-saari-a-valider' : format}-${journal.isEmpty ? 'tous' : journal.toLowerCase()}-$du-$au.${format == exSage ? 'txt' : 'csv'}';
