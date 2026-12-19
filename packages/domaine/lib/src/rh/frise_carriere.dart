/// M10, LOT 2 du module RH (Direction, 24/11/2026) : la FRISE DE CARRIÈRE d'un agent.
///
/// Une fonction PURE fusionne, par ordre chronologique, les affectations (interface minimale [AffectationCarriere], injectée : le lot 1 la porte), les lignes de rémunération VALIDÉES,
/// les évaluations, les sanctions, les formations, les missions et les promotions. Un événement : date, type, libellé, détail, montant. Sans le droit de consultation de la rémunération
/// (paramètre booléen, calculé par l'appelant depuis le geste `rh_consulter_remuneration`), les montants et les taux sont MASQUÉS : le champ `montant` est `null`, `montantMasque` vrai, et
/// le détail ne cite ni montant ni taux (RG-13). Aucune horloge, aucun nom de rôle.
library;

import 'remuneration.dart';

/// Les types d'événements de la frise.
const String evtAffectation = 'affectation', evtFinAffectation = 'fin_affectation', evtRemuneration = 'remuneration', evtPromotion = 'promotion', evtEvaluation = 'evaluation', evtSanction = 'sanction', evtFormation = 'formation', evtMission = 'mission';

/// L'interface MINIMALE d'une affectation (le lot 1 la réalise) : le poste, le début et la fin éventuelle (`null` : en cours).
class AffectationCarriere {
  const AffectationCarriere({required this.posteLibelle, required this.debut, this.fin, this.type});
  final String posteLibelle, debut;
  final String? fin, type;
}

class EvenementCarriere {
  const EvenementCarriere({required this.date, required this.type, required this.libelle, this.detail = '', this.montant, this.montantMasque = false});
  final String date, type, libelle, detail;
  final num? montant;
  final bool montantMasque;
  Map<String, Object?> toJson() => {'date': date, 'type': type, 'libelle': libelle, 'detail': detail, 'montant': montant, 'montantMasque': montantMasque};
}

String _j(Object? d) {
  final s = '${d ?? ''}';
  return s.length > 10 ? s.substring(0, 10) : s;
}

String _t(Object? v) => '${v ?? ''}'.trim();

/// Le premier champ renseigné parmi [cles] (les fiches existantes nomment la date et le libellé de façon différente).
String _lire(Map<String, Object?> f, List<String> cles) {
  for (final c in cles) {
    final v = _t(f[c]);
    if (v.isNotEmpty) return v;
  }
  return '';
}

const Map<String, int> _ordreType = {evtFinAffectation: 0, evtAffectation: 1, evtPromotion: 2, evtRemuneration: 3, evtEvaluation: 4, evtSanction: 5, evtFormation: 6, evtMission: 7};

/// Le mois d'une période d'évaluation « Octobre 2026 » vers une date ISO `2026-10-01` ; vide si illisible.
String _datePeriode(String p) {
  const mois = ['janvier', 'février', 'mars', 'avril', 'mai', 'juin', 'juillet', 'août', 'septembre', 'octobre', 'novembre', 'décembre'];
  final m = RegExp(r'^\s*(\S+)\s+(\d{4})\s*$').firstMatch(p);
  if (m == null) return '';
  final i = mois.indexOf(m.group(1)!.toLowerCase());
  return i < 0 ? '' : '${m.group(2)}-${(i + 1).toString().padLeft(2, '0')}-01';
}

/// La frise de l'agent [agentId], chronologique (ordre croissant ; à date égale, l'ordre des types puis le libellé : déterministe). Les entrées sans date lisible sont ÉCARTÉES
/// de la frise et comptées par l'appelant si besoin (jamais datées d'office).
///
///  * [lignes] : seules les lignes VALIDÉES non annulées et hors annulation donnent un événement (date d'effet) ; un motif « promotion » donne un événement `promotion`, les autres
///    un événement `remuneration`. Les lignes proposées, refusées ou annulées n'y figurent pas.
///  * [evaluations] : fiches `evaluations` (date : `date`, sinon la période « Mois AAAA » ; une retenue `prelevementPct` > 0 donne EN PLUS un événement `sanction`).
///  * [sanctions], [formations], [missions], [promotions] : fiches de l'agent (clés tolérantes : `date`, `dateDebut`, `dateDepart`, `dateFaits` ; `libelle`, `objet`, `nature`, `motif`).
///  * [peutVoirRemuneration] : sans lui, montant et taux masqués.
List<EvenementCarriere> friseCarriere({
  required String agentId,
  required bool peutVoirRemuneration,
  Iterable<AffectationCarriere> affectations = const [],
  Iterable<LigneRemuneration> lignes = const [],
  Iterable<Map<String, Object?>> evaluations = const [],
  Iterable<Map<String, Object?>> sanctions = const [],
  Iterable<Map<String, Object?>> formations = const [],
  Iterable<Map<String, Object?>> missions = const [],
  Iterable<Map<String, Object?>> promotions = const [],
}) {
  final ev = <EvenementCarriere>[];
  for (final a in affectations) {
    if (_j(a.debut).isEmpty) continue;
    ev.add(EvenementCarriere(date: _j(a.debut), type: evtAffectation, libelle: 'Affectation : ${a.posteLibelle}', detail: a.type == null ? '' : 'Type : ${a.type}'));
    if (a.fin != null && _j(a.fin).isNotEmpty) ev.add(EvenementCarriere(date: _j(a.fin), type: evtFinAffectation, libelle: 'Fin d’affectation : ${a.posteLibelle}'));
  }
  final toutes = lignes.toList();
  for (final l in toutes) {
    if (l.agentId != agentId || l.estAnnulation || l.statut != statutRemValidee || statutEffectifRemuneration(l, toutes) != statutRemValidee) continue;
    final promo = l.motif == motifRemPromotion;
    final motifTexte = libellesMotifsRemuneration[l.motif] ?? l.motif;
    final detailBase = [
      'Motif : $motifTexte',
      if (l.categorie != null) 'Catégorie ${l.categorie}${l.echelon != null ? ', échelon ${l.echelon}' : ''}',
      if (l.retroactive) 'Rétroactive',
      if (_t(l.piece).isNotEmpty) 'Pièce : ${l.piece}',
    ];
    final taux = l.taux;
    ev.add(EvenementCarriere(
      date: l.dateEffet,
      type: promo ? evtPromotion : evtRemuneration,
      libelle: promo ? 'Promotion' : 'Évolution de la rémunération',
      detail: [...detailBase, if (peutVoirRemuneration && taux != null) 'Évolution : $taux %'].join(' ; '),
      montant: peutVoirRemuneration ? l.nouveauMontant : null,
      montantMasque: !peutVoirRemuneration,
    ));
  }
  for (final e in evaluations) {
    if ('${e['employeId']}' != agentId && '${e['agentId']}' != agentId) continue;
    final periode = _t(e['periode']);
    final d = _j(e['date']).isNotEmpty ? _j(e['date']) : _datePeriode(periode);
    if (d.isEmpty) continue;
    ev.add(EvenementCarriere(date: d, type: evtEvaluation, libelle: 'Évaluation${periode.isEmpty ? '' : ' $periode'}', detail: _lire(e, ['appreciation', 'observation'])));
    final pct = e['prelevementPct'];
    if (pct is num && pct > 0) ev.add(EvenementCarriere(date: d, type: evtSanction, libelle: 'Retenue de l’évaluation${_suffixe(periode)}', detail: 'Retenue : $pct %'));
  }
  void ajouter(Iterable<Map<String, Object?>> src, String type, String prefixe, List<String> datesCles, List<String> libellesCles) {
    for (final f in src) {
      if ('${f['employeId']}' != agentId && '${f['agentId']}' != agentId) continue;
      final d = _j(_lire(f, datesCles));
      if (d.isEmpty) continue;
      final lib = _lire(f, libellesCles);
      ev.add(EvenementCarriere(date: d, type: type, libelle: lib.isEmpty ? prefixe : '$prefixe : $lib', detail: _lire(f, ['detail', 'observation', 'motif'])));
    }
  }

  ajouter(sanctions, evtSanction, 'Sanction', ['date', 'dateFaits', 'dateEffet'], ['libelle', 'nature', 'motif']);
  ajouter(formations, evtFormation, 'Formation', ['date', 'dateDebut'], ['libelle', 'intitule', 'objet']);
  ajouter(missions, evtMission, 'Mission', ['dateDepart', 'date', 'dateDebut'], ['objet', 'libelle', 'destination']);
  ajouter(promotions, evtPromotion, 'Promotion', ['date', 'dateEffet'], ['libelle', 'poste', 'motif']);

  ev.sort((a, b) {
    final c = a.date.compareTo(b.date);
    if (c != 0) return c;
    final o = (_ordreType[a.type] ?? 99).compareTo(_ordreType[b.type] ?? 99);
    return o != 0 ? o : a.libelle.compareTo(b.libelle);
  });
  return ev;
}

/// Le suffixe de libellé d'une période (aide interne).
String _suffixe(String periode) => periode.isEmpty ? '' : ' $periode';
