/// EXAMENS › LABORATOIRE : « Contrôle qualité » et « Analyses sous-traitées » (Direction, 08/12/2026, nuit, arbitré ; fiche : `docs/suivi/LOTS-ECRANS-2026-12-08.md`).
///
///  * Contrôle qualité : un point de contrôle (automate, analyse, niveau, lot du contrôle, valeur cible, écart type, valeur mesurée) se lit en écarts types (z) et se
///    juge par des RÈGLES DE CONTRÔLE nommées (1-2s, 1-3s, 2-2s, R-4s, 4-1s, 10x) sur la série du même automate, de la même analyse, du même niveau et du même lot. Les
///    règles retenues pour le rejet et pour l'alerte sont des PARAMÈTRES datés, « proposition à valider par le biologiste » : rien n'est déclaré officiel ici. Le statut
///    calculé est une PROPOSITION ; accepter ou rejeter est le geste réservé du biologiste, et accepter un point qui viole une règle de rejet exige un motif.
///  * Analyses sous-traitées : le bordereau d'envoi à un laboratoire partenaire (préparé → envoyé → résultat reçu → visé par le biologiste), le retard au-delà d'un délai
///    réglé (proposition à valider par le biologiste), le rapprochement de la facture du partenaire. Les demandes envoyables se LISENT au registre des demandes
///    d'analyses (analyse du catalogue marquée « sous-traitée ») : aucune demande n'est recopiée.
///
/// Fonctions PURES ; un refus se nomme (code, motif, geste).
library;

import '../hospitalisation/hos_passerelles.dart' show RefusHosMat;

typedef FicheCq = Map<String, Object?>;

String _t(Object? v) => '${v ?? ''}'.trim();
bool _archive(FicheCq f) => f['statut'] == 'archive' || f['archive'] == true;
double? _nb(Object? v) => v is num ? v.toDouble() : double.tryParse(_t(v).replaceAll(',', '.').replaceAll(' ', ''));
String _jour(Object? v) {
  final s = _t(v);
  return s.length >= 10 ? s.substring(0, 10) : s;
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// PARAMÈTRES (définitions, graines et sources dans `parametres/definitions.dart`)
// ---------------------------------------------------------------------------------------------------------------------------------------------

const String cleCqAutomates = 'listes.m5.automatesControleQualite';
const String cleCqNiveaux = 'listes.m5.niveauxControleQualite';
const String cleCqReglesRejet = 'laboratoire.cqReglesRejet';
const String cleCqReglesAlerte = 'laboratoire.cqReglesAlerte';
/// Graine VIDE (aucun partenaire n'est nommé par le logiciel) : un réglage texte de la famille « laboratoire », pas une liste de référence (qui ne peut être vide).
const String cleStPartenaires = 'laboratoire.sousTraitancePartenaires';
const String cleStDelaiJours = 'laboratoire.sousTraitanceDelaiJours';

// ---------------------------------------------------------------------------------------------------------------------------------------------
// 1. CONTRÔLE QUALITÉ
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Les règles de contrôle que le moteur sait lire : (code, libellé).
const List<({String code, String libelle})> cqRegles = [
  (code: '1-2s', libelle: 'Un point au-delà de 2 écarts types'),
  (code: '1-3s', libelle: 'Un point au-delà de 3 écarts types'),
  (code: '2-2s', libelle: 'Deux points consécutifs au-delà de 2 écarts types, du même côté'),
  (code: 'R-4s', libelle: 'Deux points consécutifs l’un au-delà de +2, l’autre en deçà de −2 écarts types'),
  (code: '4-1s', libelle: 'Quatre points consécutifs au-delà d’un écart type, du même côté'),
  (code: '10x', libelle: 'Dix points consécutifs du même côté de la cible'),
];

/// Les codes de règle lus d'un réglage (« 1-3s; 2-2s ») : seuls les codes connus de [cqRegles] sont gardés, sans doublon.
List<String> cqReglesDe(Object? reglage) {
  final connus = {for (final r in cqRegles) r.code.toLowerCase(): r.code};
  final out = <String>[];
  for (final x in _t(reglage).split(';')) {
    final c = connus[x.trim().toLowerCase()];
    if (c != null && !out.contains(c)) out.add(c);
  }
  return out;
}

const String cqAccepte = 'accepte';
const String cqAlerte = 'alerte';
const String cqRejete = 'rejete';

const List<({String code, String libelle})> cqStatuts = [
  (code: cqAccepte, libelle: 'Accepté'),
  (code: cqAlerte, libelle: 'En alerte'),
  (code: cqRejete, libelle: 'Rejeté'),
];

String cqLibelleStatut(String c) => cqStatuts.where((e) => e.code == c).map((e) => e.libelle).firstOrNull ?? c;

/// L'écart à la cible en ÉCARTS TYPES ; `null` si la cible, l'écart type (> 0) ou la valeur est illisible.
double? cqZ(FicheCq p) {
  final v = _nb(p['valeur']), m = _nb(p['cible']), s = _nb(p['ecartType']);
  if (v == null || m == null || s == null || s <= 0) return null;
  return (v - m) / s;
}

/// La SÉRIE d'un point : les points non archivés du même automate, de la même analyse, du même niveau et du même lot, du plus ancien au plus récent, jusqu'à lui inclus.
List<FicheCq> cqSerie(FicheCq point, Iterable<FicheCq> points) {
  bool meme(FicheCq x) => ['automate', 'analyseCode', 'niveau', 'lot'].every((k) => _t(x[k]) == _t(point[k]));
  final l = [for (final x in points) if (!_archive(x) && meme(x) && _t(x['id']) != _t(point['id'])) x]
    ..sort((a, b) => _t(a['dateHeure']).compareTo(_t(b['dateHeure'])));
  return [
    for (final x in l)
      if (_t(x['dateHeure']).compareTo(_t(point['dateHeure'])) <= 0) x,
    point
  ];
}

/// LES RÈGLES VIOLÉES par le DERNIER point de [serie] (codes, dans l'ordre de [cqRegles]). Un point sans z lisible ne viole rien.
List<String> cqReglesViolees(List<FicheCq> serie) {
  final z = [for (final p in serie) cqZ(p)];
  if (z.isEmpty || z.last == null) return const [];
  final n = z.length;
  final dernier = z.last!;
  List<double>? derniers(int k) {
    if (n < k) return null;
    final l = z.sublist(n - k);
    return l.any((x) => x == null) ? null : [for (final x in l) x!];
  }

  final out = <String>[];
  if (dernier.abs() > 2) out.add('1-2s');
  if (dernier.abs() > 3) out.add('1-3s');
  final d2 = derniers(2);
  if (d2 != null && ((d2[0] > 2 && d2[1] > 2) || (d2[0] < -2 && d2[1] < -2))) out.add('2-2s');
  if (d2 != null && ((d2[0] > 2 && d2[1] < -2) || (d2[0] < -2 && d2[1] > 2))) out.add('R-4s');
  final d4 = derniers(4);
  if (d4 != null && (d4.every((x) => x > 1) || d4.every((x) => x < -1))) out.add('4-1s');
  final d10 = derniers(10);
  if (d10 != null && (d10.every((x) => x > 0) || d10.every((x) => x < 0))) out.add('10x');
  return out;
}

/// Le STATUT PROPOSÉ : rejeté si une règle de [rejet] est violée, en alerte si une règle d'[alerte] l'est, accepté sinon.
String cqStatutPropose(List<String> violees, {required List<String> rejet, required List<String> alerte}) {
  if (violees.any(rejet.contains)) return cqRejete;
  if (violees.any(alerte.contains)) return cqAlerte;
  return cqAccepte;
}

/// Le STATUT en vigueur d'un point : la décision du biologiste si elle existe, sinon la proposition.
String cqStatut(FicheCq p, String propose) => _t(p['decision']).isNotEmpty ? _t(p['decision']) : propose;

/// Le refus d'une SAISIE de contrôle, ou `null` : automate, analyse, niveau, lot, cible et écart type (> 0) lisibles, valeur mesurée lisible.
RefusHosMat? cqRefusSaisie(FicheCq p) {
  for (final c in const [('automate', 'l’automate'), ('analyseCode', 'l’analyse'), ('niveau', 'le niveau'), ('lot', 'le lot du contrôle')]) {
    if (_t(p[c.$1]).isEmpty) return RefusHosMat('CQ_CHAMP_REQUIS', 'Le contrôle ne nomme pas ${c.$2}.', 'Renseigner ${c.$2}.');
  }
  if (_nb(p['cible']) == null) return const RefusHosMat('CQ_CIBLE_ILLISIBLE', 'La valeur cible du contrôle n’est pas un nombre.', 'Saisir la valeur cible (notice du lot).');
  final s = _nb(p['ecartType']);
  if (s == null || s <= 0) return const RefusHosMat('CQ_ECART_TYPE_INVALIDE', 'L’écart type du contrôle doit être un nombre positif.', 'Saisir l’écart type (notice du lot).');
  if (_nb(p['valeur']) == null) return const RefusHosMat('CQ_VALEUR_ILLISIBLE', 'La valeur mesurée n’est pas un nombre.', 'Saisir la valeur mesurée.');
  return null;
}

/// Le refus d'une DÉCISION du biologiste (accepter ou rejeter), ou `null` : déjà décidé ; accepter un point qui viole une règle de rejet, ou rejeter, sans motif.
RefusHosMat? cqRefusDecision(FicheCq p, {required String decision, required List<String> violees, required List<String> rejet, String motif = ''}) {
  if (_t(p['decision']).isNotEmpty) return const RefusHosMat('CQ_DEJA_DECIDE', 'Ce contrôle est déjà accepté ou rejeté.', 'Saisir un nouveau contrôle.');
  if (decision != cqAccepte && decision != cqRejete) return const RefusHosMat('CQ_DECISION_INCONNUE', 'La décision est « accepter » ou « rejeter ».', 'Choisir la décision.');
  if (decision == cqAccepte && violees.any(rejet.contains) && motif.trim().isEmpty) {
    return RefusHosMat('CQ_ACCEPTER_MOTIF_REQUIS', 'Ce contrôle viole une règle de rejet (${[for (final v in violees) if (rejet.contains(v)) v].join(', ')}).',
        'Écrire le motif de l’acceptation, ou rejeter le contrôle.');
  }
  if (decision == cqRejete && motif.trim().isEmpty) return const RefusHosMat('CQ_REJET_MOTIF_REQUIS', 'Un rejet porte son motif et l’action engagée.', 'Écrire le motif du rejet.');
  return null;
}

/// UN CONTRÔLE REJETÉ BLOQUE LA SÉRIE (relecture des manuels, 09/12/2026) : le refus de VALIDER un résultat patient de l'analyse [analyseCode], ou `null`.
/// Pour chaque série de contrôle de cette analyse (automate, niveau, lot ; l'automate du résultat seulement quand [automate] est nommé), le DERNIER point non archivé
/// (jusqu'à [moment] quand il est donné) fait foi : s'il est REJETÉ par le biologiste, les résultats de la série ne se valident pas tant qu'un nouveau contrôle
/// n'est pas passé. Un rejet seulement proposé (non décidé) ne bloque pas : le biologiste en est déjà avisé.
RefusHosMat? cqRefusValidationPatient({required String analyseCode, required Iterable<FicheCq> points, String automate = '', String moment = ''}) {
  final code = analyseCode.trim();
  if (code.isEmpty) return null;
  final derniers = <String, FicheCq>{};
  for (final p in points) {
    if (_archive(p) || _t(p['analyseCode']) != code) continue;
    if (automate.trim().isNotEmpty && _t(p['automate']) != automate.trim()) continue;
    if (moment.isNotEmpty && _t(p['dateHeure']).compareTo(moment) > 0) continue;
    final cle = '${_t(p['automate'])}|${_t(p['niveau'])}|${_t(p['lot'])}';
    final avant = derniers[cle];
    if (avant == null || _t(p['dateHeure']).compareTo(_t(avant['dateHeure'])) >= 0) derniers[cle] = p;
  }
  final rejetes = [for (final p in derniers.values) if (_t(p['decision']) == cqRejete) p]..sort((a, b) => _t(a['dateHeure']).compareTo(_t(b['dateHeure'])));
  if (rejetes.isEmpty) return null;
  final p = rejetes.first;
  final j = _jour(p['dateHeure']);
  final date = j.length == 10 ? '${j.substring(8, 10)}/${j.substring(5, 7)}/${j.substring(0, 4)}' : j;
  return RefusHosMat(
      'CQ_SERIE_REJETEE',
      'Le contrôle qualité de ${_t(p['analyse']).isEmpty ? code : _t(p['analyse'])} (automate ${_t(p['automate'])}, niveau ${_t(p['niveau'])}, lot ${_t(p['lot'])}) du $date est rejeté : '
          'les résultats patients de cette série ne se valident pas.',
      'Passer un nouveau contrôle accepté sur cet automate (après l’action corrective), puis valider.');
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// 2. ANALYSES SOUS-TRAITÉES
// ---------------------------------------------------------------------------------------------------------------------------------------------

const String stPrepare = 'prepare';
const String stEnvoye = 'envoye';
const String stRecu = 'recu';
const String stVise = 'vise';

const List<({String code, String libelle})> stStatuts = [
  (code: stPrepare, libelle: 'Préparé'),
  (code: stEnvoye, libelle: 'Envoyé'),
  (code: stRecu, libelle: 'Résultat reçu'),
  (code: stVise, libelle: 'Visé par le biologiste'),
];

String stLibelleStatut(String c) => stStatuts.where((e) => e.code == c).map((e) => e.libelle).firstOrNull ?? c;

/// L'ÉTAT d'un bordereau, lu de ses dates : visé, reçu, envoyé, sinon préparé.
String stEtat(FicheCq b) {
  if (_t(b['viseLe']).isNotEmpty) return stVise;
  if (_t(b['recuLe']).isNotEmpty) return stRecu;
  if (_t(b['envoyeLe']).isNotEmpty) return stEnvoye;
  return stPrepare;
}

/// Le bordereau est-il EN RETARD au [jour] ? Envoyé, résultat non reçu, et envoyé depuis plus de [delaiJours] jours.
bool stEnRetard(FicheCq b, {required String jour, required int delaiJours}) {
  if (_archive(b) || stEtat(b) != stEnvoye) return false;
  final e = DateTime.tryParse(_jour(b['envoyeLe'])), j = DateTime.tryParse(jour);
  return e != null && j != null && j.difference(e).inDays > delaiJours;
}

/// LES DEMANDES ENVOYABLES : demandes d'analyses non archivées, prélevées, dont l'analyse est marquée « sous-traitée » au catalogue ([analyses] : `code`,
/// `realisation`), sans résultat validé, et qu'aucun bordereau non archivé ne porte déjà.
List<FicheCq> stDemandesEnvoyables(Iterable<FicheCq> demandes, Iterable<FicheCq> analyses, Iterable<FicheCq> bordereaux) {
  final sousTraitees = {for (final a in analyses) if (!_archive(a) && a['realisation'] == 'sous_traitee') _t(a['code'])};
  final portees = {
    for (final b in bordereaux)
      if (!_archive(b)) ...[for (final x in (b['demandeIds'] as List? ?? const [])) '$x']
  };
  return [
    for (final d in demandes)
      if (!_archive(d) &&
          sousTraitees.contains(_t(d['analyseCode'])) &&
          _t(d['preleveLe']).isNotEmpty &&
          !_t(d['etatAnalyse']).startsWith('valid') &&
          !portees.contains(_t(d['id'])))
        d
  ];
}

/// Le refus d'un BORDEREAU, ou `null` : partenaire nommé, au moins une demande, chaque demande encore envoyable.
RefusHosMat? stRefusBordereau({required String partenaire, required List<String> demandeIds, required Set<String> envoyables}) {
  if (partenaire.trim().isEmpty) return const RefusHosMat('ST_PARTENAIRE_REQUIS', 'Le laboratoire partenaire n’est pas nommé.', 'Nommer le laboratoire partenaire.');
  if (demandeIds.isEmpty) return const RefusHosMat('ST_BORDEREAU_VIDE', 'Le bordereau ne porte aucune analyse.', 'Choisir au moins une demande à envoyer.');
  final hors = [for (final d in demandeIds) if (!envoyables.contains(d)) d];
  if (hors.isNotEmpty) {
    return RefusHosMat('ST_DEMANDE_NON_ENVOYABLE', 'Une demande n’est plus envoyable (déjà sur un bordereau, validée ou non prélevée) : ${hors.join(', ')}.', 'Retirer cette demande du bordereau.');
  }
  return null;
}

RefusHosMat _etat(String attendu, String geste) =>
    RefusHosMat('ST_ETAT', 'Ce geste se fait sur un bordereau « ${stLibelleStatut(attendu)} ».', geste);

/// Le refus d'ENVOYER, ou `null` : bordereau préparé.
RefusHosMat? stRefusEnvoyer(FicheCq b) => stEtat(b) == stPrepare ? null : _etat(stPrepare, 'Le bordereau est déjà parti.');

/// Le refus de RECEVOIR le résultat, ou `null` : bordereau envoyé, date de réception ni future ni antérieure à l'envoi, référence du résultat écrite.
RefusHosMat? stRefusRecevoir(FicheCq b, {required String date, required String reference, required String jour}) {
  if (stEtat(b) != stEnvoye) return _etat(stEnvoye, 'Envoyer le bordereau d’abord.');
  if (date.trim().isEmpty || _jour(date).compareTo(jour) > 0 || _jour(date).compareTo(_jour(b['envoyeLe'])) < 0) {
    return const RefusHosMat('ST_RECEPTION_DATE', 'La date de réception est vide, future ou antérieure à l’envoi.', 'Corriger la date de réception.');
  }
  if (reference.trim().isEmpty) return const RefusHosMat('ST_RESULTAT_REFERENCE', 'Le résultat reçu n’est pas référencé.', 'Écrire la référence du compte rendu du partenaire.');
  return null;
}

/// Le refus de VISER (geste réservé du biologiste), ou `null` : résultat reçu.
RefusHosMat? stRefusViser(FicheCq b) => stEtat(b) == stRecu ? null : _etat(stRecu, stEtat(b) == stVise ? 'Le bordereau est déjà visé.' : 'Recevoir le résultat d’abord.');

/// Le refus de RAPPROCHER LA FACTURE du partenaire, ou `null` : résultat reçu (ou visé), facture non encore rapprochée, référence et montant positif.
RefusHosMat? stRefusRapprocher(FicheCq b, {required String reference, required Object? montant}) {
  final e = stEtat(b);
  if (e != stRecu && e != stVise) return _etat(stRecu, 'Recevoir le résultat avant de rapprocher la facture.');
  if (_t(b['factureReference']).isNotEmpty) return const RefusHosMat('ST_FACTURE_DEJA', 'La facture de ce bordereau est déjà rapprochée.', 'Aucun geste.');
  if (reference.trim().isEmpty) return const RefusHosMat('ST_FACTURE_REFERENCE', 'La facture du partenaire n’est pas référencée.', 'Écrire le numéro de la facture.');
  final m = _nb(montant);
  if (m == null || m <= 0) return const RefusHosMat('ST_FACTURE_MONTANT', 'Le montant de la facture doit être un nombre positif.', 'Saisir le montant facturé.');
  return null;
}
