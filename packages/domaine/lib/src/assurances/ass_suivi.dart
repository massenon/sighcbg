/// LE SUIVI DES ASSURANCES (Direction, 06/12/2026) : ce qui se lit APRÈS la facture, le bordereau et le lettrage, sans rien réécrire.
///
/// 1. Les LIGNES OUVERTES et la balance âgée : la créance d'une compagnie se compte sur les lignes NON LETTRÉES (non encaissées, hors pertes et reports sur le patient), avec une tranche
///    « non échu » tant que le délai de paiement contractuel de la compagnie court.
/// 2. Le RÈGLEMENT GLOBAL : un virement réparti sur plusieurs relevés de la même compagnie.
/// 3. L'EXTRAIT DE COMPTE d'une compagnie, à la manière d'un grand livre : date, type de pièce, référence, débit, crédit, solde progressif ; la ventilation par service et par mois.
/// 4. Le BON (accord préalable de prise en charge) : une fiche, son circuit (en attente, validée, refusée, facturée), ses refus nommés.
/// 5. Le plafond PAR SÉJOUR (cumulé sur les pièces d'une même hospitalisation) et la consommation ANNUELLE d'un assuré.
/// 6. La suspension d'une couverture.
/// 7. Les RELANCES : la file des relevés échus non soldés, le niveau de courrier proposé, le journal (appel, promesse de paiement, date de suivi, chargé).
/// 8. Les indicateurs du tableau de bord.
///
/// Fonctions PURES : elles reçoivent les fiches en argument et rendent ce qu'il faut afficher ou écrire, ou un refus nommé (code, motif, geste). Aucune valeur de clinique n'est écrite ici :
/// les bornes d'ancienneté viennent des réglages, le délai de paiement et le plafond global de la fiche de la compagnie, les niveaux de relance de la liste de référence.
library;

import '../format/format_fr.dart';
import '../parametres/listes_reference.dart';
import '../parametres/parametres_clinique.dart' show seuilEntierA, seuilSeme;
import 'ass_facture_compagnie.dart';
import 'ass_recouvrement.dart';
import 'ass_regles.dart';

double _n(Object? v) => v is num ? v.toDouble() : (double.tryParse('${v ?? ''}'.trim().replaceAll(',', '.')) ?? 0);
String _t(Object? v) => '${v ?? ''}'.trim();
String _jour(Object? v) {
  final s = _t(v);
  return s.length >= 10 ? s.substring(0, 10) : s;
}

bool _archive(AssFiche f) => f['statut'] == 'archive';
VerdictFactureCompagnie _non(String code, String motif, String geste) => VerdictFactureCompagnie.refus(RefusFactureCompagnie(code, motif, geste));

// --- la fiche de la compagnie ----------------------------------------------------------------------------------------------------------------

/// Les deux modes de facturation d'une compagnie : chaque facture lui est adressée (`individuelle`), ou toutes sont réunies sur le bordereau du mois (`bordereau`).
const List<(String, String)> assModesFacturation = [
  ('bordereau', 'Bordereau mensuel'),
  ('individuelle', 'Facture individuelle'),
];

/// Le libellé du mode de facturation d'une compagnie ; « Non renseigné » quand la fiche ne le dit pas (rien n'est supposé).
String assLibelleModeFacturation(Object? code) {
  for (final x in assModesFacturation) {
    if (x.$1 == '$code') return x.$2;
  }
  return 'Non renseigné';
}

/// Le délai de paiement CONTRACTUEL d'une compagnie, en jours (`delaiPaiementJours` de sa fiche) ; 0 quand la fiche ne le dit pas : aucun délai n'est inventé.
int assDelaiPaiement(AssFiche? assureur) {
  final v = _n(assureur?['delaiPaiementJours']);
  return v > 0 ? v.round() : 0;
}

/// L'échéance d'une créance : la date de [base] plus le délai contractuel. Vide quand la date de base n'est pas lisible.
String assEcheance(Object? base, int delaiJours) {
  final j = _jour(base);
  if (j.isEmpty || !assDateValide(j)) return '';
  return iso(assDate(j).add(Duration(days: delaiJours)));
}

// --- les lignes ouvertes et la balance âgée ---------------------------------------------------------------------------------------------------

/// La tranche « non échu » de la balance âgée : le délai de paiement contractuel court encore.
const String assTrancheNonEchu = 'nonEchu';

/// Les états d'une ligne ouverte : pas encore portée sur un relevé validé, en attente de paiement, en litige (rejet sans issue), en recours (à re-soumettre).
const Map<String, String> assEtatsLigneOuverte = {
  'a_facturer': 'À porter sur un relevé',
  'attente': 'En attente de paiement',
  'litige': 'En litige — issue à décider',
  'recours': 'En recours — à re-soumettre',
};

/// La part d'un avoir qui revient à la compagnie sur une facture patient : toute sa part quand la facture est contre-passée en entier, sinon au prorata.
double assAvoirPartAssureur(AssFiche f) {
  final av = _n(f['montantAvoirs']), ttc = _n(f['montantTTC']), part = _n(f['partAssurance']);
  if (!(av > 0) || !(part > 0)) return 0;
  if (!(ttc > 0) || av >= ttc) return part;
  return (part * av / ttc).roundToDouble();
}

/// LES LIGNES OUVERTES : ce que les compagnies doivent ENCORE, ligne par ligne. C'est la base de la balance âgée (Direction, 06/12/2026 : « calculée sur les lignes non lettrées, hors pertes et
/// reports patient »).
///
/// - Une facture patient qu'aucun relevé VALIDÉ ne réclame est ouverte pour sa part assurance (moins la part d'un avoir) : état `a_facturer`.
/// - Sur un relevé validé, les règlements reçus (globaux) s'imputent aux lignes ACCORDÉES de la plus ancienne à la plus récente ; ce qui n'est pas couvert reste ouvert (`attente`).
/// - Un montant rejeté sans issue reste ouvert (`litige`) ; en recours, il reste ouvert (`recours`) tant qu'un autre relevé validé ne le reprend pas (il est alors compté UNE fois, sur la
///   ligne re-soumise). Reporté sur le patient ou passé en perte, il n'est plus dû par la compagnie.
/// - Un relevé dont le détail n'est plus lisible (pièce ancienne) donne UNE ligne pour son solde.
///
/// L'ANCIENNETÉ se compte de la date des soins à [auj] (le même découpage que le filtre des compagnies) ; la tranche est « non échu » tant que l'échéance n'est pas passée, l'échéance étant la
/// date du dépôt du relevé (à défaut son émission ; pour une facture non encore relevée, sa date) plus le DÉLAI CONTRACTUEL de la compagnie. Sans délai sur la fiche, rien n'est « non échu ».
List<AssFiche> assLignesOuvertes({
  required Iterable<AssFiche> factures,
  required Iterable<AssFiche> meres,
  required Iterable<AssFiche> assureurs,
  required DateTime auj,
  AssBornes? bornes,
}) {
  final parCode = {for (final a in assureurs) '${a['code']}': a};
  final codeParNom = {for (final a in assureurs) '${a['nom']}': '${a['code']}'};
  String codeDe(Object? v) => parCode.containsKey(_t(v)) ? _t(v) : (codeParNom[_t(v)] ?? _t(v));
  final toutes = factures.toList();
  final valides = [for (final m in meres) if (!_archive(m) && !assEstBrouillonMere(m)) m];
  final reprisesValidees = {for (final m in valides) for (final x in assReprisesDeLaMere(m)) '${x['origineMereId']}|${x['origineCle']}'};
  final reclamees = <String>{};
  final lignes = <AssFiche>[];
  final jourAuj = iso(auj);

  AssFiche ligne({required String code, required String id, required Object? base, required Object? dateSoin, required double montant, required String etat, AssFiche? mere, AssFiche source = const {}}) {
    final a = parCode[code];
    final delai = assDelaiPaiement(a);
    final echeance = assEcheance(base, delai);
    final jours = assDateValide(_jour(dateSoin)) ? assJours(_jour(dateSoin), auj) : 0;
    final nonEchu = delai > 0 && echeance.isNotEmpty && jourAuj.compareTo(echeance) <= 0;
    return {
      'id': id,
      'compagnieCode': code,
      'compagnie': a != null ? '${a['nom']}' : (mere != null ? '${mere['compagnie'] ?? code}' : code),
      'cle': source['cle'],
      'factureNumero': source['factureNumero'] ?? source['numero'],
      'factureId': source['factureId'] ?? (mere == null ? source['id'] : null),
      'patientNom': source['patientNom'] ?? source['patient'],
      'patientCode': source['patientCode'],
      'date': _jour(dateSoin),
      'mereId': mere?['id'],
      'mereNumero': mere?['numero'],
      'echeance': echeance,
      'delai': delai,
      'jours': jours,
      'tranche': nonEchu ? assTrancheNonEchu : assTrancheDe(jours, bornes: bornes),
      'etat': etat,
      'etatLibelle': assEtatsLigneOuverte[etat],
      'montant': montant,
    };
  }

  for (final m in valides) {
    final code = codeDe(m['compagnieCode']);
    for (final n in (m['piecesFilles'] as List? ?? const [])) {
      reclamees.add('$n');
    }
    final base = _jour(m['deposeeLe']).isNotEmpty ? _jour(m['deposeeLe']) : _jour(m['dateEmission']);
    var aImputer = assTotalRegle(m);
    var emis = 0.0;
    var recoursRepris = 0.0;
    for (final l in assLettrageLignes(m, toutes)) {
      final accorde = _n(l['accorde']);
      final impute = aImputer < accorde ? aImputer : accorde;
      aImputer -= impute;
      final rejete = _n(l['rejete']);
      final issue = _t(l['issue']);
      var ouvertRejet = 0.0;
      var etat = 'attente';
      if (rejete > 0 && issue.isEmpty) {
        ouvertRejet = rejete;
        etat = 'litige';
      } else if (rejete > 0 && issue == assIssueRecours) {
        if (reprisesValidees.contains('${m['id']}|${l['cle']}')) {
          recoursRepris += rejete;
        } else {
          ouvertRejet = rejete;
          etat = 'recours';
        }
      }
      final montant = (accorde - impute) + ouvertRejet;
      if (montant <= 0.001) continue;
      emis += montant;
      lignes.add(ligne(code: code, id: '${m['id']}|${l['cle']}', base: base, dateSoin: _t(l['date']).isEmpty ? m['dateEmission'] : l['date'], montant: montant, etat: etat, mere: m, source: l));
    }
    // Le solde que le détail ne retrouve pas (relevé ancien sans passages lisibles) : une ligne, datée de l'émission.
    final solde = assResteDuMere(m) - recoursRepris - emis;
    if (solde > 0.001) {
      lignes.add(ligne(code: code, id: '${m['id']}|solde', base: base, dateSoin: m['dateEmission'], montant: solde, etat: 'attente', mere: m, source: {'cle': 'solde', 'factureNumero': m['numero'], 'patientNom': 'Solde du relevé (détail non conservé)'}));
    }
  }
  for (final f in assFacturesAssurance(toutes)) {
    // Une facture du personnel (M10) n'entre dans aucun bordereau : elle n'est pas une créance sur une compagnie.
    if (assFactureDuPersonnel(f) || reclamees.contains('${f['numero'] ?? f['id']}')) continue;
    final montant = _n(f['partAssurance']) - assAvoirPartAssureur(f);
    if (montant <= 0.001) continue;
    lignes.add(ligne(code: codeDe(f['assureur']), id: 'F|${f['numero'] ?? f['id']}', base: f['date'], dateSoin: f['date'], montant: montant, etat: 'a_facturer', source: f));
  }
  return lignes;
}

/// Une ligne de la balance âgée des lignes ouvertes : par compagnie, le non-échu puis les trois tranches d'ancienneté (les bornes sont des réglages).
class AssLigneCreanceOuverte {
  AssLigneCreanceOuverte(this.code, this.nom);
  final String code, nom;
  int nbLignes = 0;
  double nonEchu = 0, tranche1 = 0, tranche2 = 0, tranche3 = 0;
  double get total => nonEchu + tranche1 + tranche2 + tranche3;

  /// Ce qui est ÉCHU : tout sauf le non-échu.
  double get echu => tranche1 + tranche2 + tranche3;
  double montantDe(String id) => switch (id) { assTrancheNonEchu => nonEchu, 'tranche1' => tranche1, 'tranche2' => tranche2, _ => tranche3 };
}

/// LA BALANCE ÂGÉE sur les lignes ouvertes ([lignes] : `assLignesOuvertes`). Filtres (vide = tout) : [du]/[au] sur la date des soins, [compagnie] (code), [anciennete] (une tranche, « non échu »
/// compris), [seuil] (créance minimale). Les compagnies sans rien d'ouvert n'y figurent pas.
List<AssLigneCreanceOuverte> assBalanceAgeeOuverte({
  required Iterable<AssFiche> lignes,
  String du = '',
  String au = '',
  String compagnie = '',
  String anciennete = '',
  num seuil = 0,
}) {
  final par = <String, AssLigneCreanceOuverte>{};
  for (final l in lignes) {
    final d = _jour(l['date']);
    if (du.isNotEmpty && d.compareTo(du) < 0) continue;
    if (au.isNotEmpty && d.compareTo(au) > 0) continue;
    final code = '${l['compagnieCode']}';
    if (compagnie.isNotEmpty && code != compagnie) continue;
    final r = par.putIfAbsent(code, () => AssLigneCreanceOuverte(code, '${l['compagnie']}'));
    final montant = _n(l['montant']);
    r.nbLignes++;
    switch ('${l['tranche']}') {
      case assTrancheNonEchu:
        r.nonEchu += montant;
      case 'tranche1':
        r.tranche1 += montant;
      case 'tranche2':
        r.tranche2 += montant;
      default:
        r.tranche3 += montant;
    }
  }
  return [
    for (final r in par.values)
      if (r.total > 0 && (anciennete.isEmpty || r.montantDe(anciennete) > 0) && !(seuil > 0 && r.total < seuil)) r
  ];
}

/// L'ENCOURS d'une compagnie : la somme de ses lignes ouvertes. [plafond] : le plafond global de sa fiche (`plafondGlobal`), `null` quand il n'est pas réglé ; [depasse] ne se dit qu'avec un plafond.
({double encours, double? plafond, bool depasse}) assEncoursCompagnie(AssFiche assureur, Iterable<AssFiche> lignes) {
  final code = '${assureur['code']}';
  final encours = lignes.fold(0.0, (n, l) => n + ('${l['compagnieCode']}' == code ? _n(l['montant']) : 0));
  final p = _t(assureur['plafondGlobal']).isEmpty ? null : _n(assureur['plafondGlobal']);
  return (encours: encours, plafond: p, depasse: p != null && p > 0 && encours > p + 0.001);
}

// --- le règlement global ------------------------------------------------------------------------------------------------------------------------

/// Les relevés d'une compagnie qui attendent encore un versement, du plus ancien au plus récent (émission, puis numéro).
List<AssFiche> assRelevesARegler(Iterable<AssFiche> meres, String compagnieCode) {
  final l = [
    for (final m in meres)
      if (!_archive(m) && !assEstBrouillonMere(m) && '${m['compagnieCode']}' == compagnieCode && assResteARecouvrer(m) > 0) m
  ];
  l.sort((a, b) {
    final c = _jour(a['dateEmission']).compareTo(_jour(b['dateEmission']));
    return c != 0 ? c : '${a['numero']}'.compareTo('${b['numero']}');
  });
  return l;
}

/// LA RÉPARTITION PROPOSÉE d'un virement global : le montant est imputé aux relevés de la compagnie du plus ancien au plus récent, chacun dans la limite de ce qui lui reste à recevoir.
/// Rend la part de chaque relevé (zéro compris) et ce qui n'a pas pu être imputé ([nonImpute] : le virement dépasse tout ce que la compagnie doit).
({List<({AssFiche mere, double reste, double part})> parts, double nonImpute}) assRepartirVirement(Iterable<AssFiche> meres, String compagnieCode, num montant) {
  var reste = montant.toDouble();
  final parts = <({AssFiche mere, double reste, double part})>[];
  for (final m in assRelevesARegler(meres, compagnieCode)) {
    final du = assResteARecouvrer(m);
    final part = reste <= 0 ? 0.0 : (reste < du ? reste : du);
    reste -= part;
    parts.add((mere: m, reste: du, part: part));
  }
  return (parts: parts, nonImpute: reste > 0.001 ? reste : 0.0);
}

/// Le contrôle d'un RÈGLEMENT GLOBAL avant toute écriture : [parts] (`id` du relevé → part imputée) doit porter au moins une part, sur des relevés validés de LA compagnie, chacune dans la
/// limite de ce qui reste à recevoir, et la somme des parts doit faire le montant du virement. `null` : permis.
RefusFactureCompagnie? assRefusReglementGlobal({required String compagnieCode, required num montant, required Map<String, num> parts, required Iterable<AssFiche> meres}) {
  if (!(montant > 0)) {
    return const RefusFactureCompagnie('REGLEMENT_GLOBAL_MONTANT', 'Le montant du virement doit être strictement supérieur à 0 FCFA.', 'Saisir le montant reçu de la compagnie.');
  }
  final retenues = {for (final e in parts.entries) if (e.value > 0) e.key: e.value};
  if (retenues.isEmpty) {
    return const RefusFactureCompagnie('REGLEMENT_GLOBAL_VIDE', 'Le virement n’est imputé à aucun relevé.', 'Répartir le montant sur au moins un relevé de la compagnie.');
  }
  final parId = {for (final m in meres) '${m['id']}': m};
  var somme = 0.0;
  for (final e in retenues.entries) {
    final m = parId[e.key];
    if (m == null || _archive(m) || assEstBrouillonMere(m)) {
      return RefusFactureCompagnie('REGLEMENT_GLOBAL_RELEVE_INCONNU', 'Le relevé « ${e.key} » n’existe pas, est archivé ou n’est pas validé.', 'Ne répartir que sur des relevés validés.');
    }
    if ('${m['compagnieCode']}' != compagnieCode) {
      return RefusFactureCompagnie('REGLEMENT_GLOBAL_AUTRE_COMPAGNIE', 'Le relevé ${m['numero']} est adressé à ${m['compagnie'] ?? m['compagnieCode']} : un virement ne se répartit que sur les relevés de la compagnie qui paie.',
          'Retirer ce relevé de la répartition.');
    }
    final du = assResteARecouvrer(m);
    if (e.value > du + 0.001) {
      return RefusFactureCompagnie('REGLEMENT_GLOBAL_DEPASSE', 'La part imputée à ${m['numero']} (${money(e.value)}) dépasse ce qui reste à recevoir sur ce relevé (${money(du)}).', 'Imputer au plus ${money(du)} à ce relevé.');
    }
    somme += e.value;
  }
  if ((somme - montant).abs() > 0.001) {
    return RefusFactureCompagnie('REGLEMENT_GLOBAL_NE_TOMBE_PAS', 'La répartition (${money(somme)}) ne fait pas le montant du virement (${money(montant)}).',
        'Corriger les parts : leur somme doit égaler le virement reçu.');
  }
  return null;
}

// --- l'extrait de compte ------------------------------------------------------------------------------------------------------------------------

/// Le libellé du type de pièce d'un mouvement de l'extrait de compte (`facture`, `releve`, `reglement`, `avoir`, `rejet`).
String assLibelleTypePiece(Object? type) => switch ('$type') {
      'facture' => 'Facture',
      'releve' => 'Relevé',
      'reglement' => 'Règlement',
      'avoir' => 'Avoir',
      'rejet' => 'Rejet',
      _ => '${type ?? ''}',
    };

/// L'extrait de compte d'une compagnie : le solde antérieur à la période, les mouvements, les totaux et le solde final.
class AssExtraitCompte {
  const AssExtraitCompte({required this.soldeInitial, required this.lignes, required this.totalDebit, required this.totalCredit});
  final double soldeInitial, totalDebit, totalCredit;

  /// Chaque mouvement : `date`, `type`, `typeLibelle`, `reference`, `libelle`, `debit`, `credit`, `solde` (progressif).
  final List<AssFiche> lignes;
  double get soldeFinal => soldeInitial + totalDebit - totalCredit;
}

/// L'EXTRAIT DE COMPTE d'une compagnie, à la manière d'un grand livre (Direction, 06/12/2026) : ce que la clinique lui a réclamé (débit) et ce qui a éteint la créance (crédit), dans l'ordre des
/// dates, avec le solde progressif.
///
/// - DÉBIT : chaque RELEVÉ validé, pour son montant hors créances re-soumises (elles ont déjà été débitées par le relevé d'origine) ; chaque FACTURE patient qu'aucun relevé validé ne réclame
///   encore, pour sa part assurance.
/// - CRÉDIT : chaque RÈGLEMENT reçu (le montant imputé, retenue d'AIB comprise) ; chaque REJET clôturé (reporté sur le patient, ou passé en perte), à la date de son issue ; l'AVOIR d'une
///   facture non encore relevée, pour la part de la compagnie.
/// - Un rejet en recours ou sans issue n'est PAS un mouvement : la compagnie le doit toujours.
///
/// [du]/[au] (vide = sans borne) : les mouvements antérieurs à [du] sont résumés dans le solde initial. Le solde final de l'extrait complet égale la somme des lignes ouvertes de la compagnie.
AssExtraitCompte assExtraitCompte({required String code, String nom = '', required Iterable<AssFiche> meres, required Iterable<AssFiche> factures, String du = '', String au = ''}) {
  bool aElle(Object? v) => _t(v) == code || (nom.isNotEmpty && _t(v) == nom);
  final mouvements = <AssFiche>[];
  void poser(String date, String type, Object? reference, String libelle, {double debit = 0, double credit = 0, int ordre = 0, Object? pieceId}) => mouvements.add({
        'date': _jour(date),
        'type': type,
        'typeLibelle': assLibelleTypePiece(type),
        'reference': _t(reference),
        'libelle': libelle,
        'debit': debit,
        'credit': credit,
        'ordre': ordre,
        if (pieceId != null) 'pieceId': pieceId,
      });
  final reclamees = <String>{};
  for (final m in meres) {
    if (_archive(m) || assEstBrouillonMere(m) || !aElle(m['compagnieCode'])) continue;
    for (final n in (m['piecesFilles'] as List? ?? const [])) {
      reclamees.add('$n');
    }
    final reprises = assMontantReprises(m);
    final net = _n(m['montantReclame']) - reprises;
    if (net > 0 || reprises > 0) {
      poser('${m['dateEmission'] ?? ''}', 'releve', m['numero'],
          'Relevé ${_t(m['periodeLabel']).toLowerCase()} du ${_t(m['debut']).isEmpty ? '—' : dateFR(assDate(m['debut']))} au ${_t(m['fin']).isEmpty ? '—' : dateFR(assDate(m['fin']))} (${m['nbFactures'] ?? 0} facture(s))${reprises > 0 ? ' ; ${money(reprises)} de créances re-soumises, déjà débitées' : ''}',
          debit: net, ordre: 1, pieceId: m['id']);
    }
    for (final r in assReglementsDe(m)) {
      poser('${r['date'] ?? ''}', 'reglement', r['reference'],
          'Règlement de ${m['numero']}${_t(r['modeLibelle']).isEmpty ? '' : ' — ${r['modeLibelle']}'}${_n(r['aibRetenu']) > 0 ? ' (dont AIB retenu ${money(r['aibRetenu'])})' : ''}',
          credit: _n(r['montant']), ordre: 3, pieceId: m['id']);
    }
    for (final r in assRejetsDe(m)) {
      final issue = _t(r['issue']);
      if (issue != assIssuePatient && issue != assIssuePerte) continue;
      poser('${r['issueLe'] ?? r['lettreLe'] ?? m['dateEmission'] ?? ''}', 'rejet', issue == assIssuePatient ? (r['factureRegularisation'] ?? r['numeroEcriture']) : r['numeroEcriture'],
          '${assLibelleIssue(issue)} — ${m['numero']}, ${r['factureNumero'] ?? r['cle']}${_t(r['patientNom']).isEmpty ? '' : ', ${r['patientNom']}'} (${r['motifLibelle']})',
          credit: _n(r['rejete']), ordre: 4, pieceId: m['id']);
    }
  }
  for (final f in factures) {
    if (_archive(f) || !aElle(f['assureur']) || !(_n(f['partAssurance']) > 0) || assFactureDuPersonnel(f) || f['clientLibre'] == true) continue;
    if (reclamees.contains('${f['numero'] ?? f['id']}')) continue;
    poser('${f['date'] ?? ''}', 'facture', f['numero'], 'Facture ${_t(f['type'])} — ${_t(f['patient'])}${_t(f['bonPriseEnCharge']).isEmpty ? '' : ' (bon ${f['bonPriseEnCharge']})'}',
        debit: _n(f['partAssurance']), ordre: 0, pieceId: f['id']);
    final av = assAvoirPartAssureur(f);
    if (av > 0) {
      poser('${f['dateAvoir'] ?? f['date'] ?? ''}', 'avoir', f['numero'], 'Avoir sur la facture ${f['numero']} — ${_t(f['patient'])} (part de la compagnie)', credit: av, ordre: 2, pieceId: f['id']);
    }
  }
  mouvements.sort((a, b) {
    final c = '${a['date']}'.compareTo('${b['date']}');
    if (c != 0) return c;
    final o = (a['ordre'] as int).compareTo(b['ordre'] as int);
    return o != 0 ? o : '${a['reference']}'.compareTo('${b['reference']}');
  });
  var solde = 0.0, initial = 0.0, debit = 0.0, credit = 0.0;
  final lignes = <AssFiche>[];
  for (final x in mouvements) {
    final d = '${x['date']}';
    if (au.isNotEmpty && d.compareTo(au) > 0) continue;
    solde += _n(x['debit']) - _n(x['credit']);
    if (du.isNotEmpty && d.compareTo(du) < 0) {
      initial = solde;
      continue;
    }
    debit += _n(x['debit']);
    credit += _n(x['credit']);
    lignes.add({...x, 'solde': solde}..remove('ordre'));
  }
  return AssExtraitCompte(soldeInitial: initial, lignes: lignes, totalDebit: debit, totalCredit: credit);
}

/// Une ligne de ventilation : la clé, son libellé, le nombre de pièces, le total facturé, la part de la compagnie et la part de l'assuré.
typedef AssVentilationLigne = ({String cle, String libelle, int nb, double montant, double partAssurance, double partPatient});

/// LA VENTILATION des prestations assurées de [rows] (`assHistorique`) : PAR SERVICE ([service] rend le service d'une facture ; à défaut, la nature de la pièce) et PAR MOIS. Triées par part
/// assurance décroissante (services) et par mois (chronologique).
({List<AssVentilationLigne> parService, List<AssVentilationLigne> parMois}) assVentilationHistorique(Iterable<AssFiche> rows, {String Function(AssFiche)? service}) {
  final s = <String, (int, double, double, double)>{}, m = <String, (int, double, double, double)>{};
  void cumuler(Map<String, (int, double, double, double)> a, String cle, AssFiche f) {
    final v = a[cle] ?? (0, 0.0, 0.0, 0.0);
    a[cle] = (v.$1 + 1, v.$2 + _n(f['montantTTC']), v.$3 + _n(f['partAssurance']), v.$4 + _n(f['partPatient']));
  }

  for (final f in rows) {
    final svc = _t(service != null ? service(f) : f['type']);
    cumuler(s, svc.isEmpty ? 'Non renseigné' : svc, f);
    final j = _jour(f['date']);
    cumuler(m, j.length >= 7 ? j.substring(0, 7) : 'Sans date', f);
  }
  AssVentilationLigne ligne(String cle, String libelle, (int, double, double, double) v) => (cle: cle, libelle: libelle, nb: v.$1, montant: v.$2, partAssurance: v.$3, partPatient: v.$4);
  final parService = [for (final e in s.entries) ligne(e.key, e.key, e.value)]
    ..sort((a, b) => b.partAssurance != a.partAssurance ? b.partAssurance.compareTo(a.partAssurance) : a.libelle.compareTo(b.libelle));
  final parMois = [
    for (final e in m.entries) ligne(e.key, RegExp(r'^\d{4}-\d{2}$').hasMatch(e.key) ? moisAnnee(DateTime(int.parse(e.key.substring(0, 4)), int.parse(e.key.substring(5, 7)))) : e.key, e.value)
  ]..sort((a, b) => a.cle.compareTo(b.cle));
  return (parService: parService, parMois: parMois);
}

/// Les règlements reçus d'une compagnie, tous relevés confondus, du plus récent au plus ancien : chaque ligne porte le relevé qu'elle règle.
List<AssFiche> assReglementsCompagnie(String code, Iterable<AssFiche> meres) {
  final l = [
    for (final m in meres)
      if (!_archive(m) && '${m['compagnieCode']}' == code)
        for (final r in assReglementsDe(m)) {...r, 'mereId': m['id'], 'mereNumero': m['numero']}
  ];
  l.sort((a, b) => _jour(b['date']).compareTo(_jour(a['date'])));
  return l;
}

/// Les lignes rejetées par une compagnie, tous relevés confondus : chaque ligne porte le relevé d'origine, son motif et son issue.
List<AssFiche> assRejetsCompagnie(String code, Iterable<AssFiche> meres) => [
      for (final m in meres)
        if (!_archive(m) && !assEstBrouillonMere(m) && '${m['compagnieCode']}' == code)
          for (final r in assRejetsDe(m)) {...r, 'mereId': m['id'], 'mereNumero': m['numero'], 'issueLibelle': assLibelleIssue(r['issue'])}
    ];

// --- le bon de prise en charge (accord préalable) -----------------------------------------------------------------------------------------------

/// La collection des bons de prise en charge / accords préalables.
const String assColBons = 'bonsPriseEnCharge';

/// Les statuts d'un bon : (code, libellé). « Facturée » se DÉRIVE des factures qui portent le numéro du bon ; il ne se saisit pas.
const List<(String, String)> assStatutsBon = [
  ('en_attente', 'En attente d’accord'),
  ('validee', 'Validée'),
  ('refusee', 'Refusée'),
  ('facturee', 'Facturée'),
];

String assLibelleStatutBon(Object? code) {
  for (final s in assStatutsBon) {
    if (s.$1 == '$code') return s.$2;
  }
  return '${code ?? ''}';
}

/// Les factures (non archivées) qui portent le numéro de ce bon, pour la même compagnie : sur la pièce ou sur l'une de ses lignes. C'est le LIEN entre le bon et la facturation.
List<AssFiche> assFacturesDuBon(AssFiche bon, Iterable<AssFiche> factures) {
  final numero = _t(bon['numeroBon']);
  if (numero.isEmpty) return const [];
  bool porte(AssFiche f) {
    if (_t(f['bonPriseEnCharge']) == numero) return true;
    for (final l in (f['lignes'] as List? ?? const [])) {
      if (l is Map && _t(l['bonPriseEnCharge']) == numero) return true;
    }
    return false;
  }

  return [
    for (final f in factures)
      if (!_archive(f) && (_t(bon['assureur']).isEmpty || _t(f['assureur']).isEmpty || _t(f['assureur']) == _t(bon['assureur'])) && porte(f)) f
  ];
}

/// Le statut d'un bon tel qu'il se lit : « facturée » dès qu'une facture porte son numéro (un bon validé seulement), sinon le statut de la fiche (en attente par défaut).
String assStatutBon(AssFiche bon, Iterable<AssFiche> factures) {
  final s = _t(bon['statutBon']).isEmpty ? 'en_attente' : _t(bon['statutBon']);
  if (s == 'validee' && assFacturesDuBon(bon, factures).isNotEmpty) return 'facturee';
  return s;
}

/// Le bon est-il encore VALIDE à [date] (`AAAA-MM-JJ`) : dans sa période de validité ; une borne absente n'est pas une borne.
bool assBonValideLe(AssFiche bon, String date) {
  final du = _jour(bon['validiteDu']), au = _jour(bon['validiteAu']);
  if (du.isNotEmpty && date.compareTo(du) < 0) return false;
  if (au.isNotEmpty && date.compareTo(au) > 0) return false;
  return true;
}

/// ENREGISTRER un bon (création, ou correction d'un bon encore en attente : [avant]). [saisie] : `{numeroBon, assureur, patientId, patient, patientCode, objet, consultationId?, admissionId?,
/// validiteDu, validiteAu, montantEstime, tauxValide, documentId?, observations}`. Refus nommés : numéro, compagnie ou patient absent ; numéro déjà porté par un autre bon de la compagnie ;
/// validité à l'envers ; montant négatif ; taux hors de 0 à 100 ; bon déjà décidé (il ne se corrige plus). Rend la fiche à écrire. Aucun montant ni taux n'est proposé : ils se saisissent.
VerdictFactureCompagnie assBonEnregistrer(AssFiche saisie, {required Iterable<AssFiche> existants, AssFiche? avant, required String auteur, required String date}) {
  if (avant != null && _t(avant['statutBon']).isNotEmpty && _t(avant['statutBon']) != 'en_attente') {
    return _non('BON_DEJA_DECIDE', 'Le bon ${avant['numeroBon']} est ${assLibelleStatutBon(avant['statutBon']).toLowerCase()} : il ne se corrige plus.', 'Enregistrer un nouveau bon si l’accord a changé.');
  }
  final numero = _t(saisie['numeroBon']);
  if (numero.isEmpty) return _non('BON_SANS_NUMERO', 'Le numéro du bon (ou de l’accord préalable) est obligatoire.', 'Saisir le numéro porté par le bon de la compagnie.');
  if (_t(saisie['assureur']).isEmpty) return _non('BON_SANS_COMPAGNIE', 'La compagnie qui délivre le bon est obligatoire.', 'Choisir la compagnie.');
  if (_t(saisie['patientId']).isEmpty) return _non('BON_SANS_PATIENT', 'Le bon doit désigner le patient pris en charge.', 'Choisir le patient.');
  for (final b in existants) {
    if (_archive(b) || (avant != null && b['id'] == avant['id'])) continue;
    if (_t(b['numeroBon']) == numero && _t(b['assureur']) == _t(saisie['assureur'])) {
      return _non('BON_EN_DOUBLE', 'Le bon n° $numero est déjà enregistré pour cette compagnie (${_t(b['patient'])}).', 'Ouvrir le bon existant, ou corriger le numéro.');
    }
  }
  final du = _jour(saisie['validiteDu']), au = _jour(saisie['validiteAu']);
  if (du.isNotEmpty && au.isNotEmpty && au.compareTo(du) < 0) {
    return _non('BON_VALIDITE_INVALIDE', 'La fin de validité (${dateFR(assDate(au))}) précède son début (${dateFR(assDate(du))}).', 'Corriger la période de validité.');
  }
  final montant = _t(saisie['montantEstime']).isEmpty ? null : _n(saisie['montantEstime']);
  if (montant != null && montant < 0) return _non('BON_MONTANT_INVALIDE', 'Le montant estimé ne peut pas être négatif.', 'Corriger le montant estimé, ou le laisser vide.');
  final taux = _t(saisie['tauxValide']).isEmpty ? null : _n(saisie['tauxValide']);
  if (taux != null && (taux < 0 || taux > 100)) return _non('BON_TAUX_INVALIDE', 'Le taux validé doit être compris entre 0 et 100 %.', 'Corriger le taux, ou le laisser vide tant que la compagnie n’a pas répondu.');
  return VerdictFactureCompagnie.ok({
    'numeroBon': numero,
    'assureur': _t(saisie['assureur']),
    if (_t(saisie['assureurNom']).isNotEmpty) 'assureurNom': _t(saisie['assureurNom']),
    'patientId': saisie['patientId'],
    'patient': _t(saisie['patient']),
    'patientCode': _t(saisie['patientCode']),
    'objet': _t(saisie['objet']),
    if (_t(saisie['consultationId']).isNotEmpty) 'consultationId': saisie['consultationId'],
    if (_t(saisie['admissionId']).isNotEmpty) 'admissionId': saisie['admissionId'],
    'validiteDu': du.isEmpty ? null : du,
    'validiteAu': au.isEmpty ? null : au,
    'montantEstime': montant,
    'tauxValide': taux,
    if (_t(saisie['documentId']).isNotEmpty) 'documentId': saisie['documentId'],
    'observations': _t(saisie['observations']),
    if (avant == null) ...{'statutBon': 'en_attente', 'statut': 'actif', 'creePar': auteur, 'creeLe': _jour(date)},
  });
}

/// DÉCIDER d'un bon en attente : la compagnie l'a VALIDÉ ([decision] `validee`, avec au choix le taux qu'elle valide) ou REFUSÉ (`refusee`, motif obligatoire). Rend le patch à écrire.
/// Refus nommés : bon introuvable, déjà décidé, décision inconnue, refus sans motif, taux hors de 0 à 100.
VerdictFactureCompagnie assBonDecider(AssFiche? bon, String decision, {required String auteur, required String date, String motif = '', Object? tauxValide}) {
  if (bon == null || _archive(bon)) return _non('BON_INTROUVABLE', 'Ce bon n’existe pas ou est archivé.', 'Choisir un bon du registre.');
  final s = _t(bon['statutBon']).isEmpty ? 'en_attente' : _t(bon['statutBon']);
  if (s != 'en_attente') return _non('BON_DEJA_DECIDE', 'Le bon ${bon['numeroBon']} est déjà ${assLibelleStatutBon(s).toLowerCase()}.', 'Une décision ne se prend qu’une fois : enregistrer un nouveau bon si l’accord a changé.');
  if (decision != 'validee' && decision != 'refusee') return _non('BON_DECISION_INCONNUE', 'La décision « $decision » n’existe pas.', 'Choisir : validée ou refusée.');
  if (decision == 'refusee' && motif.trim().isEmpty) return _non('BON_REFUS_SANS_MOTIF', 'Le refus d’un bon porte son motif : c’est lui qu’on relit quand le patient conteste.', 'Saisir le motif donné par la compagnie.');
  final taux = tauxValide == null || _t(tauxValide).isEmpty ? null : _n(tauxValide);
  if (taux != null && (taux < 0 || taux > 100)) return _non('BON_TAUX_INVALIDE', 'Le taux validé doit être compris entre 0 et 100 %.', 'Corriger le taux validé par la compagnie.');
  return VerdictFactureCompagnie.ok({
    'statutBon': decision,
    'decideLe': _jour(date),
    'decidePar': auteur,
    if (motif.trim().isNotEmpty) 'motifDecision': motif.trim(),
    if (taux != null) 'tauxValide': taux,
  });
}

/// Le contrôle d'un numéro de bon AU MOMENT DE FACTURER (à brancher à la caisse) : le bon enregistré sous ce numéro pour cette compagnie ne doit être ni refusé, ni encore en attente, ni hors
/// validité à la date de la pièce. Un numéro qu'aucune fiche ne porte n'est pas refusé ici (la fiche n'est pas obligatoire). `null` : permis.
RefusFactureCompagnie? assRefusBonALaFacturation(Object? numeroBon, Object? assureur, String date, Iterable<AssFiche> bons) {
  final numero = _t(numeroBon);
  if (numero.isEmpty) return null;
  for (final b in bons) {
    if (_archive(b) || _t(b['numeroBon']) != numero || (_t(assureur).isNotEmpty && _t(b['assureur']) != _t(assureur))) continue;
    final s = _t(b['statutBon']).isEmpty ? 'en_attente' : _t(b['statutBon']);
    if (s == 'refusee') return RefusFactureCompagnie('BON_REFUSE', 'Le bon n° $numero a été refusé par la compagnie${_t(b['motifDecision']).isEmpty ? '' : ' (${b['motifDecision']})'}.', 'Facturer sans ce bon, ou obtenir un nouvel accord.');
    if (s == 'en_attente') return RefusFactureCompagnie('BON_EN_ATTENTE', 'Le bon n° $numero attend encore l’accord de la compagnie.', 'Enregistrer la réponse de la compagnie à « Prises en charge », puis facturer.');
    if (!assBonValideLe(b, _jour(date))) {
      return RefusFactureCompagnie('BON_HORS_VALIDITE', 'Le bon n° $numero n’est pas valide au ${dateFR(assDate(_jour(date)))} (validité : ${_jour(b['validiteDu']).isEmpty ? '—' : dateFR(assDate(b['validiteDu']))} au ${_jour(b['validiteAu']).isEmpty ? '—' : dateFR(assDate(b['validiteAu']))}).',
          'Faire prolonger le bon par la compagnie, ou en obtenir un nouveau.');
    }
  }
  return null;
}

// --- le plafond par séjour et la consommation annuelle -------------------------------------------------------------------------------------------

/// L'unité « par séjour » d'un plafond (`assUnitesPlafond`).
const String assUniteSejour = 'sejour';

/// Ce que les pièces DÉJÀ émises d'un séjour ont consommé par garantie plafonnée « par séjour » : identifiant de la garantie → part assurance cumulée. [factures] : les factures actives ;
/// une pièce appartient au séjour par son `admissionId` (ou celui de ses lignes). [saufFactureId] : la pièce en cours de recalcul.
Map<String, double> assConsommeParSejour(Object? admissionId, Iterable<AssFiche> factures, {Object? saufFactureId}) {
  final r = <String, double>{};
  if (_t(admissionId).isEmpty) return r;
  for (final f in factures) {
    if (_archive(f) || (saufFactureId != null && f['id'] == saufFactureId)) continue;
    for (final x in (f['lignes'] as List? ?? const [])) {
      if (x is! Map) continue;
      if (_t(x['admissionId'] ?? f['admissionId']) != _t(admissionId) || x['unitePlafond'] != assUniteSejour || _t(x['garantieId']).isEmpty) continue;
      r['${x['garantieId']}'] = (r['${x['garantieId']}'] ?? 0) + _n(x['partAssureur']);
    }
  }
  return r;
}

/// LE PLAFOND PAR SÉJOUR (Direction, 06/12/2026) : une garantie plafonnée « par séjour » ne paie pas plus que son plafond sur TOUTE l'hospitalisation, quelle que soit la ligne et quelle que soit
/// la pièce. [lignes] : les lignes réparties de la pièce en cours (`partAssureur`, `partPatient`, `garantieId`, `plafond`, `unitePlafond`) ; [dejaConsomme] : `assConsommeParSejour`.
/// Les lignes sont plafonnées dans l'ordre : ce qui dépasse bascule en part patient, et la ligne le dit (`motifCouverture`). Les lignes sans plafond « par séjour » ressortent inchangées.
List<AssFiche> assPlafonnerParSejour(List<AssFiche> lignes, {Map<String, double> dejaConsomme = const {}}) {
  final cumul = {...dejaConsomme};
  return [
    for (final l in lignes)
      () {
        final g = _t(l['garantieId']);
        if (l['unitePlafond'] != assUniteSejour || l['plafond'] == null || g.isEmpty) return l;
        final plafond = _n(l['plafond']), part = _n(l['partAssureur']);
        final deja = cumul[g] ?? 0;
        final permis = plafond - deja > 0 ? plafond - deja : 0.0;
        final retenu = part < permis ? part : permis;
        cumul[g] = deja + retenu;
        if (part - retenu <= 0.001) return l;
        final excedent = part - retenu;
        return <String, Object?>{
          ...l,
          'partAssureur': retenu,
          'partPatient': _n(l['partPatient']) + excedent,
          'excedentSejour': excedent,
          'motifCouverture': '${_t(l['motifCouverture']).isEmpty ? '' : '${_t(l['motifCouverture'])} ; '}plafond par séjour de ${money(plafond, avecDevise: false)} atteint (${money(deja, avecDevise: false)} déjà pris en charge sur ce séjour)',
        };
      }(),
  ];
}

/// LA CONSOMMATION ANNUELLE d'un assuré : par garantie plafonnée « par an » (ou « par personne et par an »), ce que ses factures de l'année [annee] ont déjà fait prendre en charge, le plafond
/// figé sur la dernière ligne, et le reste. [totalPartAssurance] : toute la part assurance de l'année, plafonnée ou non. Lu sur les lignes émises (elles figent la garantie et son plafond).
({double totalPartAssurance, List<AssFiche> garanties}) assConsommationAnnuelle(Object? patientId, Iterable<AssFiche> factures, int annee) {
  var total = 0.0;
  final par = <String, AssFiche>{};
  for (final f in factures) {
    if (_archive(f) || f['patientId'] != patientId || !_jour(f['date']).startsWith('$annee-')) continue;
    total += _n(f['partAssurance']);
    for (final x in (f['lignes'] as List? ?? const [])) {
      if (x is! Map) continue;
      final u = x['unitePlafond'];
      if ((u != 'an' && u != 'personne_an') || x['plafond'] == null) continue;
      final cle = _t(x['garantieId']).isEmpty ? _t(x['regleLibelle'] ?? x['categorie']) : _t(x['garantieId']);
      final g = par.putIfAbsent(cle, () => {'garantieId': x['garantieId'], 'libelle': _t(x['regleLibelle']).isEmpty ? assLibelleCategorie(x['categorie']) : _t(x['regleLibelle']), 'consomme': 0.0});
      g['consomme'] = _n(g['consomme']) + _n(x['partAssureur']);
      g['plafond'] = _n(x['plafond']);
      g['unitePlafond'] = u;
    }
  }
  return (
    totalPartAssurance: total,
    garanties: [
      for (final g in par.values) {...g, 'reste': _n(g['plafond']) - _n(g['consomme']) > 0 ? _n(g['plafond']) - _n(g['consomme']) : 0.0, 'atteint': _n(g['consomme']) >= _n(g['plafond'])}
    ],
  );
}

// --- la suspension d'une couverture --------------------------------------------------------------------------------------------------------------

/// SUSPENDRE la couverture en cours (la compagnie suspend la prise en charge : prime impayée, litige…). Rien n'est clos ni effacé : la couverture porte `suspendue`, le motif, l'auteur et
/// la date. Refus nommés : couverture introuvable ou close, déjà suspendue, motif absent.
VerdictFactureCompagnie assSuspendreCouverture(AssFiche? couverture, {required String motif, required String date, required String auteur}) {
  if (couverture == null || _archive(couverture)) return _non('COUVERTURE_INTROUVABLE', 'Cette couverture n’existe pas ou est archivée.', 'Choisir la couverture en cours de l’assuré.');
  if (_t(couverture['fin']).isNotEmpty) return _non('COUVERTURE_CLOSE', 'Cette couverture est close depuis le ${dateFR(assDate(couverture['fin']))} : elle ne se suspend pas.', 'Suspendre la couverture en cours.');
  if (assCouvertureSuspendue(couverture)) return _non('COUVERTURE_DEJA_SUSPENDUE', 'Cette couverture est déjà suspendue.', 'Lever la suspension quand la compagnie rétablit la prise en charge.');
  if (motif.trim().isEmpty) return _non('SUSPENSION_SANS_MOTIF', 'Le motif de la suspension est obligatoire.', 'Saisir le motif donné par la compagnie.');
  return VerdictFactureCompagnie.ok({'suspendue': true, 'suspendueLe': _jour(date), 'suspenduePar': auteur, 'suspendueMotif': motif.trim()});
}

/// LEVER la suspension : la couverture redevient « en cours » ; la trace de la suspension reste (dates, motif, auteurs).
VerdictFactureCompagnie assLeverSuspension(AssFiche? couverture, {required String date, required String auteur}) {
  if (couverture == null || _archive(couverture)) return _non('COUVERTURE_INTROUVABLE', 'Cette couverture n’existe pas ou est archivée.', 'Choisir la couverture en cours de l’assuré.');
  if (!assCouvertureSuspendue(couverture)) return _non('COUVERTURE_NON_SUSPENDUE', 'Cette couverture n’est pas suspendue.', 'Rien à lever.');
  return VerdictFactureCompagnie.ok({'suspendue': false, 'suspensionLeveeLe': _jour(date), 'suspensionLeveePar': auteur});
}

/// La couverture EN COURS d'un patient pour un rang (1 par défaut) : la plus récente sans date de fin, ou `null`.
AssFiche? assCouvertureEnCours(Object? patientId, Iterable<AssFiche> couvertures, {int rang = 1}) {
  AssFiche? r;
  for (final c in couvertures) {
    if (_archive(c) || c['patientId'] != patientId || _t(c['fin']).isNotEmpty || ((c['rang'] == 2 || c['rang'] == '2') ? 2 : 1) != rang) continue;
    if (r == null || '${c['debut'] ?? ''}'.compareTo('${r['debut'] ?? ''}') > 0) r = c;
  }
  return r;
}

// --- l'ayant droit externe -----------------------------------------------------------------------------------------------------------------------

/// La qualité d'une couverture tenue au titre d'un autre assuré (Direction, 06/12/2026) : l'enfant, le conjoint ou le parent à charge porté sur la carte d'assurance d'un parent.
const String assQualiteAyantDroit = 'ayant_droit';

/// La liste de référence des liens de parenté d'un ayant droit (réglage daté, entrées « code=Libellé »).
const String assCleLiensParente = 'listes.m9.liensParenteAyantDroit';

/// Les liens de parenté d'un ayant droit avec l'adhérent principal EN VIGUEUR : (code, libellé).
List<(String, String)> get assLiensParente => [for (final e in ListesReference.entrees(assCleLiensParente)) (e.code, e.libelle)];

String assLibelleLienParente(Object? code) {
  for (final l in assLiensParente) {
    if (l.$1 == '$code') return l.$2;
  }
  return '${code ?? ''}';
}

/// La couverture est-elle celle d'un AYANT DROIT (tenue sur la police d'un adhérent principal) ?
bool assEstAyantDroit(AssFiche c) => c['qualite'] == assQualiteAyantDroit;

/// RATTACHER une couverture à la police d'un ADHÉRENT PRINCIPAL : l'ayant droit garde son dossier patient propre ; sa couverture prend la compagnie, le numéro de police (ou de carte) et
/// le souscripteur de l'adhérent — la cascade appliquée est donc celle de la police du parent —, et porte l'adhérent (son dossier quand il en a un, toujours son nom), le lien de parenté et
/// la qualité « ayant droit ». [adherent] : le dossier patient du parent, ou `null` s'il n'est pas patient de la clinique ([adherentNom] et [police] sont alors saisis).
/// Refus nommés : couverture introuvable ou close, adhérent non désigné, lien absent ou inconnu, ayant droit de lui-même, adhérent non assuré, adhérent lui-même ayant droit.
VerdictFactureCompagnie assRattacherAyantDroit(AssFiche? couverture,
    {AssFiche? adherent, AssFiche? couvertureAdherent, String adherentNom = '', required Object? lien, Object? police, required String auteur, required String date}) {
  if (couverture == null || _archive(couverture)) return _non('COUVERTURE_INTROUVABLE', 'Cette couverture n’existe pas ou est archivée.', 'Choisir la couverture en cours du bénéficiaire.');
  if (_t(couverture['fin']).isNotEmpty) return _non('COUVERTURE_CLOSE', 'Cette couverture est close : elle ne se rattache plus à un adhérent.', 'Rattacher la couverture en cours.');
  final nom = adherent != null ? '${adherent['nom'] ?? ''} ${adherent['prenom'] ?? ''}'.trim() : adherentNom.trim();
  if (nom.isEmpty) return _non('AYANT_DROIT_SANS_ADHERENT', 'L’adhérent principal (le parent titulaire de la carte) n’est pas désigné.', 'Choisir son dossier patient, ou saisir son nom s’il n’est pas patient de la clinique.');
  if (!assLiensParente.any((l) => l.$1 == '$lien')) return _non('AYANT_DROIT_SANS_LIEN', 'Le lien de parenté avec l’adhérent principal est obligatoire.', 'Choisir : enfant, conjoint(e) ou parent à charge.');
  if (adherent != null && adherent['id'] == couverture['patientId']) return _non('AYANT_DROIT_DE_SOI_MEME', 'Un patient n’est pas l’ayant droit de lui-même.', 'Désigner le parent titulaire de la carte.');
  if (couvertureAdherent != null && assEstAyantDroit(couvertureAdherent)) {
    return _non('ADHERENT_AYANT_DROIT', '$nom est lui-même ayant droit d’un autre adhérent : il ne peut pas être adhérent principal.', 'Désigner le titulaire de la police.');
  }
  final source = couvertureAdherent ?? adherent;
  if (adherent != null && !(_t(source?['assureur']).isNotEmpty)) return _non('ADHERENT_NON_ASSURE', '$nom n’a aucune assurance en cours : aucune police à laquelle rattacher l’ayant droit.', 'Enregistrer d’abord l’assurance de l’adhérent.');
  final numero = _t(source?['numeroPolice']).isNotEmpty ? _t(source?['numeroPolice']) : _t(police);
  return VerdictFactureCompagnie.ok({
    'qualite': assQualiteAyantDroit,
    'adherentNom': nom,
    if (adherent != null) 'adherentPatientId': adherent['id'],
    if (adherent != null && _t(adherent['code']).isNotEmpty) 'adherentCode': adherent['code'],
    'lienParente': '$lien',
    if (source != null) ...{
      'assureur': source['assureur'],
      if (_t(source['assureurNom']).isNotEmpty) 'assureurNom': source['assureurNom'],
      'souscripteurId': source['souscripteurId'],
      if (_t(source['carteExpiration']).isNotEmpty) 'carteExpiration': source['carteExpiration'],
    },
    if (numero.isNotEmpty) 'numeroPolice': numero,
    'rattachePar': auteur,
    'rattacheLe': _jour(date),
  });
}

/// Les couvertures EN COURS des ayants droit rattachés au dossier de l'adhérent [adherentPatientId].
List<AssFiche> assAyantsDroitDe(Object? adherentPatientId, Iterable<AssFiche> couvertures) => [
      for (final c in couvertures)
        if (!_archive(c) && assEstAyantDroit(c) && _t(c['fin']).isEmpty && adherentPatientId != null && c['adherentPatientId'] == adherentPatientId) c
    ];

/// LE CHANGEMENT DE COMPAGNIE DU PARENT S'APPLIQUE À SES AYANTS DROIT : pour chaque ayant droit rattaché, la couverture en cours est CLOSE et une nouvelle est OUVERTE à la MÊME date
/// d'effet, sur la nouvelle police du parent ([v] : la saisie de « Changer d'assurance » du parent), en gardant l'adhérent, le lien et la qualité. Le calcul est celui de
/// `assChangerCouverture` (rien n'est écrasé). Rend, par ayant droit, son dossier et ce qu'il faut écrire ; un ayant droit dont le changement est refusé (date antérieure au début de sa
/// couverture…) est rendu avec son refus, les autres ne sont pas bloqués.
List<({AssFiche patient, AssFiche couverture, AssChangement changement})> assChangementsAyantsDroit(
  AssFiche adherent,
  AssFiche v, {
  required Iterable<AssFiche> couvertures,
  required Iterable<AssFiche> patients,
  required DateTime maintenant,
  String? auteur,
}) {
  final r = <({AssFiche patient, AssFiche couverture, AssChangement changement})>[];
  for (final c in assAyantsDroitDe(adherent['id'], couvertures)) {
    final p = patients.where((x) => x['id'] == c['patientId']).firstOrNull;
    if (p == null) continue;
    final ch = assChangerCouverture(
        p,
        [for (final x in couvertures) if (!_archive(x) && x['patientId'] == p['id']) x],
        {
          ...v,
          'rang': c['rang'] == 2 || c['rang'] == '2' ? 2 : 1,
          'matricule': c['matricule'],
          'motif': 'Changement d’assurance de l’adhérent principal (${adherent['nom'] ?? ''} ${adherent['prenom'] ?? ''}) : ${v['motif'] ?? ''}',
        },
        maintenant,
        auteur: auteur);
    if (ch.ok) {
      ch.nouvelle!.addAll({
        'qualite': assQualiteAyantDroit,
        'adherentPatientId': adherent['id'],
        'adherentNom': c['adherentNom'],
        if (c['adherentCode'] != null) 'adherentCode': c['adherentCode'],
        'lienParente': c['lienParente'],
      });
    }
    r.add((patient: p, couverture: c, changement: ch));
  }
  return r;
}

/// LE RELEVÉ NOMME L'ADHÉRENT, SA POLICE ET LE BÉNÉFICIAIRE SOIGNÉ : chaque ligne (passage d'un relevé, facture) est complétée, quand la couverture de la pièce est celle d'un ayant droit,
/// de `adherentNom`, `lienParente`, `policeAdherent` et `beneficiaire`. La couverture est celle FIGÉE sur la facture (`couvertureId`) ; à défaut, celle de l'ayant droit en vigueur à la
/// date de la pièce. Une ligne d'un assuré en son nom propre ressort inchangée.
List<AssFiche> assNommerAdherents(Iterable<AssFiche> lignes, {required Iterable<AssFiche> factures, required Iterable<AssFiche> couvertures}) {
  final parNumero = {for (final f in factures) '${f['numero'] ?? f['id']}': f};
  final parId = {for (final c in couvertures) '${c['id']}': c};
  AssFiche? couvertureDe(AssFiche f) {
    final fige = parId['${f['couvertureId'] ?? ''}'];
    if (fige != null) return fige;
    final d = _jour(f['date']);
    for (final c in couvertures) {
      if (_archive(c) || !assEstAyantDroit(c) || c['patientId'] != f['patientId']) continue;
      if (_t(c['debut']).isNotEmpty && d.compareTo(_jour(c['debut'])) < 0) continue;
      if (_t(c['fin']).isNotEmpty && d.compareTo(_jour(c['fin'])) > 0) continue;
      return c;
    }
    return null;
  }

  return [
    for (final l in lignes)
      () {
        final f = l.containsKey('partAssurance') && l.containsKey('patientId') && !l.containsKey('net') ? l : parNumero['${l['factureNumero'] ?? ''}'];
        final c = f == null ? null : couvertureDe(f);
        if (c == null || !assEstAyantDroit(c)) return l;
        return <String, Object?>{
          ...l,
          'adherentNom': c['adherentNom'],
          'lienParente': c['lienParente'],
          'policeAdherent': c['numeroPolice'],
          'beneficiaire': l['patientNom'] ?? l['patient'] ?? f?['patient'],
        };
      }(),
  ];
}

/// La mention d'une ligne de relevé pour un ayant droit : « adhérent : NOM (lien) », ou vide pour un assuré en son nom propre.
String assMentionAdherent(AssFiche l) => _t(l['adherentNom']).isEmpty ? '' : 'adhérent : ${l['adherentNom']} (${assLibelleLienParente(l['lienParente']).toLowerCase()})';

// --- les relances -------------------------------------------------------------------------------------------------------------------------------

/// Les genres d'une ligne du journal des relances : le courrier (relance, mise en demeure), l'appel, la promesse de paiement.
const List<(String, String)> assGenresRelance = [
  ('courrier', 'Courrier'),
  ('appel', 'Appel'),
  ('promesse', 'Promesse de paiement'),
];

/// Le genre d'une fiche du registre des relances ; une fiche d'avant le journal est un courrier.
String assGenreRelance(AssFiche r) => _t(r['genre']).isEmpty ? 'courrier' : _t(r['genre']);

String assLibelleGenreRelance(Object? code) {
  for (final g in assGenresRelance) {
    if (g.$1 == '$code') return g.$2;
  }
  return 'Courrier';
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// F7 (VD-11, Direction, 09/12/2026) : LES DÉLAIS DES RELANCES — relance 1, relance 2, mise en demeure à 30 / 60 / 90 jours après le DÉPÔT du bordereau (à défaut, son émission).
// Paramètres datés (`recouvrement.relance1Jours`, `…2Jours`, `…3Jours`) ; adoptés par la Direction, à contresigner par le comptable.
// ---------------------------------------------------------------------------------------------------------------------------------------------

const String assCleRelance1Jours = 'recouvrement.relance1Jours';
const String assCleRelance2Jours = 'recouvrement.relance2Jours';
const String assCleRelance3Jours = 'recouvrement.relance3Jours';

/// Les trois délais semés (30, 60, 90), lus sur les définitions : un seul endroit les dit.
({int r1, int r2, int r3}) get assBornesRelanceSemees => (r1: seuilSeme(assCleRelance1Jours), r2: seuilSeme(assCleRelance2Jours), r3: seuilSeme(assCleRelance3Jours));

/// Les trois délais tirés de valeurs brutes : une suite qui n'est pas STRICTEMENT croissante retombe sur les valeurs semées ENSEMBLE (corriger un seul délai ferait passer la
/// mise en demeure avant une relance).
({int r1, int r2, int r3}) assBornesRelanceDe(Object? a, Object? b, Object? c) {
  int? e(Object? v) => v is num && v.isFinite && v == v.truncateToDouble() ? v.toInt() : int.tryParse('${v ?? ''}'.trim());
  final x = e(a), y = e(b), z = e(c);
  if (x != null && y != null && z != null && x >= 1 && x < y && y < z) return (r1: x, r2: y, r3: z);
  return assBornesRelanceSemees;
}

/// Les trois délais EN VIGUEUR à [date] (AAAA-MM-JJ) : la version datée de chaque paramètre, contrôlés ensemble.
({int r1, int r2, int r3}) assBornesRelanceA(Iterable<Map<String, Object?>> fichesParametres, String date) => assBornesRelanceDe(
    seuilEntierA(fichesParametres, assCleRelance1Jours, date), seuilEntierA(fichesParametres, assCleRelance2Jours, date), seuilEntierA(fichesParametres, assCleRelance3Jours, date));

/// Le RANG DE RELANCE DÛ [joursDepuisDepot] jours après le dépôt : 0 (rien n'est dû), 1 (1re relance), 2 (2e relance), 3 (mise en demeure). À 30 jours pile, la 1re est due.
int assRangRelanceDu(int joursDepuisDepot, ({int r1, int r2, int r3}) bornes) =>
    joursDepuisDepot >= bornes.r3 ? 3 : (joursDepuisDepot >= bornes.r2 ? 2 : (joursDepuisDepot >= bornes.r1 ? 1 : 0));

/// Le jour (AAAA-MM-JJ) où la relance de rang [rang] (1 à 3) devient due pour un bordereau déposé le [depot] ; `''` hors rang ou sans date.
String assDateRelanceDue(String depot, int rang, ({int r1, int r2, int r3}) bornes) {
  final d = DateTime.tryParse(depot);
  if (d == null || rang < 1 || rang > 3) return '';
  final j = rang == 1 ? bornes.r1 : (rang == 2 ? bornes.r2 : bornes.r3);
  return iso(DateTime.utc(d.year, d.month, d.day + j));
}

/// LA FILE DES RELANCES : les relevés validés, ÉCHUS (échéance = dépôt, à défaut émission, plus le délai contractuel de la compagnie) et NON SOLDÉS (reste dû réel > 0), du plus en retard au
/// moins en retard. Chaque entrée porte le retard, le reste dû, les courriers déjà envoyés pour ce relevé, le NIVEAU du prochain courrier (le suivant dans [niveaux], plafonné au dernier), la
/// dernière action et la promesse en cours. [relances] : le registre (courriers et journal). [niveaux] : la liste de référence des niveaux (celle du registre par défaut).
List<AssFiche> assFileRelances({
  required Iterable<AssFiche> meres,
  required Iterable<AssFiche> assureurs,
  required Iterable<AssFiche> relances,
  required DateTime auj,
  List<String>? niveaux,
  String compagnie = '',
  ({int r1, int r2, int r3})? bornesRelance,
}) {
  final bornes = bornesRelance ?? assBornesRelanceSemees;
  final parCode = {for (final a in assureurs) '${a['code']}': a};
  final liste = niveaux ?? assNiveauxRelance;
  final jourAuj = iso(auj);
  final file = <AssFiche>[];
  for (final m in meres) {
    if (_archive(m) || assEstBrouillonMere(m)) continue;
    final code = '${m['compagnieCode']}';
    if (compagnie.isNotEmpty && code != compagnie) continue;
    final reste = assResteDuMere(m);
    if (!(reste > 0)) continue;
    final base = _jour(m['deposeeLe']).isNotEmpty ? _jour(m['deposeeLe']) : _jour(m['dateEmission']);
    final delai = assDelaiPaiement(parCode[code]);
    final echeance = assEcheance(base, delai);
    if (echeance.isEmpty || jourAuj.compareTo(echeance) <= 0) continue;
    final actions = [for (final r in relances) if (!_archive(r) && '${r['mereId'] ?? ''}' == '${m['id']}') r]..sort((a, b) => _jour(a['date']).compareTo(_jour(b['date'])));
    final courriers = [for (final r in actions) if (assGenreRelance(r) == 'courrier') r];
    final promesses = [for (final r in actions) if (assGenreRelance(r) == 'promesse' && _jour(r['datePromesse']).compareTo(jourAuj) >= 0) r];
    final rang = courriers.length + 1 > liste.length ? liste.length : courriers.length + 1;
    final suivis = [for (final r in actions) if (_jour(r['dateSuivi']).isNotEmpty) _jour(r['dateSuivi'])]..sort();
    // F7 (09/12/2026) : le rang de relance DÛ à ce jour (30 / 60 / 90 jours après le dépôt), et s'il manque un courrier.
    final depuis = assJours(base, auj);
    final rangDu = assRangRelanceDu(depuis, bornes);
    file.add({
      'joursDepuisDepot': depuis,
      'rangDu': rangDu,
      'niveauDu': rangDu == 0 || liste.isEmpty ? '' : liste[(rangDu > liste.length ? liste.length : rangDu) - 1],
      'relanceDue': rangDu > courriers.length,
      'prochaineRelanceLe': rangDu >= 3 ? '' : assDateRelanceDue(base, rangDu + 1, bornes),
      'id': m['id'],
      'mereId': m['id'],
      'numero': m['numero'],
      'compagnieCode': code,
      'compagnie': '${m['compagnie'] ?? parCode[code]?['nom'] ?? code}',
      'dateEmission': _jour(m['dateEmission']),
      'deposeeLe': _jour(m['deposeeLe']),
      'echeance': echeance,
      'delai': delai,
      'retard': assJours(echeance, auj),
      'montantReclame': _n(m['montantReclame']),
      'reste': reste,
      'nbCourriers': courriers.length,
      'rangProchain': liste.isEmpty ? 0 : rang,
      'niveauProchain': liste.isEmpty ? '' : liste[rang - 1],
      'derniereAction': actions.isEmpty ? '' : '${assLibelleGenreRelance(assGenreRelance(actions.last))} du ${dateFR(assDate(actions.last['date']))}',
      'promesse': promesses.isEmpty ? '' : '${money(promesses.last['montantPromis'] ?? promesses.last['montant'])} promis pour le ${dateFR(assDate(promesses.last['datePromesse']))}',
      'dateSuivi': suivis.isEmpty ? '' : suivis.last,
    });
  }
  file.sort((a, b) {
    final c = (b['retard'] as int).compareTo(a['retard'] as int);
    return c != 0 ? c : '${a['numero']}'.compareTo('${b['numero']}');
  });
  return file;
}

/// Une ligne du JOURNAL des relances (appel, promesse de paiement) prête à écrire. [saisie] : `{genre, assureur, date, mereId?, mereNumero?, montant?, datePromesse?, montantPromis?,
/// dateSuivi?, charge, observations}`. Refus nommés : genre inconnu, compagnie ou date absente, promesse sans date ou sans montant, date promise antérieure à la saisie, suivi antérieur à la
/// saisie, compte rendu d'appel vide.
VerdictFactureCompagnie assActionRelance(AssFiche saisie, {required String auteur}) {
  final genre = _t(saisie['genre']);
  if (genre != 'appel' && genre != 'promesse') return _non('RELANCE_GENRE_INCONNU', 'Le journal ne reçoit qu’un appel ou une promesse de paiement.', 'Choisir : appel ou promesse de paiement.');
  if (_t(saisie['assureur']).isEmpty) return _non('RELANCE_SANS_COMPAGNIE', 'La compagnie relancée est obligatoire.', 'Choisir la compagnie.');
  final date = _jour(saisie['date']);
  if (date.isEmpty || !assDateValide(date)) return _non('RELANCE_SANS_DATE', 'La date de l’action est obligatoire.', 'Saisir la date de l’appel ou de la promesse.');
  final suivi = _jour(saisie['dateSuivi']);
  if (suivi.isNotEmpty && suivi.compareTo(date) < 0) return _non('RELANCE_SUIVI_ANTERIEUR', 'La date de suivi (${dateFR(assDate(suivi))}) précède l’action (${dateFR(assDate(date))}).', 'Choisir une date de suivi à venir.');
  final promesse = _jour(saisie['datePromesse']);
  final promis = _t(saisie['montantPromis']).isEmpty ? null : _n(saisie['montantPromis']);
  if (genre == 'promesse') {
    if (promesse.isEmpty) return _non('PROMESSE_SANS_DATE', 'Une promesse de paiement porte la date à laquelle la compagnie s’engage à payer.', 'Saisir la date promise.');
    if (promesse.compareTo(date) < 0) return _non('PROMESSE_DATE_PASSEE', 'La date promise (${dateFR(assDate(promesse))}) précède la promesse elle-même (${dateFR(assDate(date))}).', 'Corriger la date promise.');
    if (promis == null || !(promis > 0)) return _non('PROMESSE_SANS_MONTANT', 'Une promesse de paiement porte le montant promis.', 'Saisir le montant que la compagnie s’engage à payer.');
  } else if (_t(saisie['observations']).isEmpty) {
    return _non('APPEL_SANS_COMPTE_RENDU', 'Un appel se consigne avec son compte rendu (interlocuteur, réponse obtenue).', 'Saisir le compte rendu de l’appel.');
  }
  return VerdictFactureCompagnie.ok({
    'statut': 'actif',
    'genre': genre,
    'assureur': _t(saisie['assureur']),
    if (_t(saisie['assureurNom']).isNotEmpty) 'assureurNom': _t(saisie['assureurNom']),
    'date': date,
    if (_t(saisie['mereId']).isNotEmpty) 'mereId': saisie['mereId'],
    if (_t(saisie['mereNumero']).isNotEmpty) 'mereNumero': _t(saisie['mereNumero']),
    'periode': _t(saisie['periode']),
    'montant': genre == 'promesse' ? promis : _n(saisie['montant']),
    if (genre == 'promesse') ...{'datePromesse': promesse, 'montantPromis': promis},
    if (suivi.isNotEmpty) 'dateSuivi': suivi,
    'charge': _t(saisie['charge']).isEmpty ? auteur : _t(saisie['charge']),
    'niveau': assLibelleGenreRelance(genre),
    'canal': genre == 'appel' ? 'Téléphone' : _t(saisie['canal']),
    'statutRelance': 'en_attente',
    'observations': _t(saisie['observations']),
    'saisiPar': auteur,
  });
}

/// Les actions à SUIVRE aujourd'hui : les lignes du journal dont la date de suivi est atteinte, et les promesses dont la date est passée sans que le relevé soit soldé ([soldes] : les
/// identifiants des relevés soldés). Triées par date.
List<AssFiche> assSuivisRelance(Iterable<AssFiche> relances, DateTime auj, {Set<String> soldes = const {}}) {
  final jour = iso(auj);
  final l = <AssFiche>[];
  for (final r in relances) {
    if (_archive(r) || r['statutRelance'] == 'regularisee' || soldes.contains('${r['mereId'] ?? ''}')) continue;
    final suivi = _jour(r['dateSuivi']), promesse = _jour(r['datePromesse']);
    if (suivi.isNotEmpty && suivi.compareTo(jour) <= 0) {
      l.add({...r, 'aSuivre': 'Suivi prévu le ${dateFR(assDate(suivi))}', 'echeanceSuivi': suivi});
    } else if (assGenreRelance(r) == 'promesse' && promesse.isNotEmpty && promesse.compareTo(jour) < 0) {
      l.add({...r, 'aSuivre': 'Promesse du ${dateFR(assDate(promesse))} non tenue', 'echeanceSuivi': promesse});
    }
  }
  l.sort((a, b) => '${a['echeanceSuivi']}'.compareTo('${b['echeanceSuivi']}'));
  return l;
}

// --- le tableau de bord ---------------------------------------------------------------------------------------------------------------------------

/// La part des assurés réellement ENCAISSÉE sur les factures prises en charge : ce que chaque patient a payé, dans la limite de sa part.
double assPartAssureEncaissee(Iterable<AssFiche> facturesAssurance) => facturesAssurance.fold(0.0, (n, f) {
      final paye = _n(f['montantPaye']), part = _n(f['partPatient']);
      return n + (paye < part ? paye : part);
    });

/// Le taux de rejet global des relevés instruits : rejeté ÷ net instruit, sur les axes par compagnie d'un recouvrement. `null` (non calculable) sans base, jamais zéro.
double? assTauxRejetGlobal(AssRecouvrement rec) {
  final base = rec.parCompagnie.fold(0.0, (n, t) => n + t.base), rejete = rec.parCompagnie.fold(0.0, (n, t) => n + t.rejete);
  return base > 0 ? rejete / base * 100 : null;
}

/// ENCAISSEMENTS ET REJETS PAR MOIS, sur les [nb] derniers mois jusqu'à [auj] : les règlements reçus des compagnies (à leur date) et les montants rejetés (à la date du lettrage).
/// Rend les mois (`AAAA-MM`) dans l'ordre, et les deux séries.
({List<String> mois, List<double> encaisse, List<double> rejete}) assEncaissementsRejetsParMois(Iterable<AssFiche> meres, DateTime auj, {required int nb, String compagnie = ''}) {
  final mois = [
    for (var i = nb - 1; i >= 0; i--)
      () {
        final d = DateTime(auj.year, auj.month - i, 1);
        return '${d.year}-${d.month.toString().padLeft(2, '0')}';
      }()
  ];
  final enc = List<double>.filled(nb, 0), rej = List<double>.filled(nb, 0);
  for (final m in meres) {
    if (_archive(m) || assEstBrouillonMere(m) || (compagnie.isNotEmpty && '${m['compagnieCode']}' != compagnie)) continue;
    for (final r in assReglementsDe(m)) {
      final j = _jour(r['date']);
      final i = j.length >= 7 ? mois.indexOf(j.substring(0, 7)) : -1;
      if (i >= 0) enc[i] += _n(r['montant']);
    }
    for (final r in assRejetsDe(m)) {
      final j = _jour(r['lettreLe'] ?? (m['lettrage'] as Map?)?['le']);
      final i = j.length >= 7 ? mois.indexOf(j.substring(0, 7)) : -1;
      if (i >= 0) rej[i] += _n(r['rejete']);
    }
  }
  return (mois: mois, encaisse: enc, rejete: rej);
}

/// Les FACTURES MENSUELLES PRÊTES À GÉNÉRER : par compagnie, les factures d'assurés qu'aucun relevé (brouillon ou validé) ne porte encore. [lignes] : `assLignesOuvertes` ; les factures
/// réservées par un BROUILLON ([meres]) sont retirées : leur relevé est déjà en préparation.
List<({String code, String nom, int nb, double montant})> assRelevesAGenerer(Iterable<AssFiche> lignes, Iterable<AssFiche> meres) {
  final brouillon = {
    for (final m in meres)
      if (!_archive(m) && assEstBrouillonMere(m))
        for (final n in (m['piecesFilles'] as List? ?? const [])) '$n'
  };
  final par = <String, (String, int, double)>{};
  for (final l in lignes) {
    if (l['etat'] != 'a_facturer' || brouillon.contains('${l['factureNumero']}')) continue;
    final v = par['${l['compagnieCode']}'] ?? ('${l['compagnie']}', 0, 0.0);
    par['${l['compagnieCode']}'] = (v.$1, v.$2 + 1, v.$3 + _n(l['montant']));
  }
  final r = [for (final e in par.entries) (code: e.key, nom: e.value.$1, nb: e.value.$2, montant: e.value.$3)];
  r.sort((a, b) => b.montant.compareTo(a.montant));
  return r;
}

/// Les créances plus vieilles que chacune des bornes RÉGLÉES de la balance des assureurs : (borne en jours, montant échu au-delà). Le non-échu n'y entre pas.
List<({int jours, double montant})> assCreancesAuDela(Iterable<AssFiche> lignes, {AssBornes? bornes}) {
  final b = bornes ?? assBornesAttente;
  double auDela(int j) => lignes.fold(0.0, (n, l) => n + (l['tranche'] != assTrancheNonEchu && (l['jours'] as int? ?? 0) > j ? _n(l['montant']) : 0));
  return [(jours: b.borne1, montant: auDela(b.borne1)), (jours: b.borne2, montant: auDela(b.borne2))];
}
