/// M10, LOT 2 du module RH (Direction, 24/11/2026, `docs/prd/DECISIONS-2026-11-21.md`, « Module RH : réponses de la Direction du 24/11/2026 ») : la LIGNE DE RÉMUNÉRATION.
///
/// Une augmentation est une NOUVELLE ligne datée, jamais l'écrasement d'une ancienne (RG-14). La ligne EN VIGUEUR à une date est la dernière ligne VALIDÉE dont la date
/// d'effet est antérieure ou égale à cette date ; la PAIE lit cette ligne à la date de sa période, jamais l'horloge.
///
/// Circuit : PROPOSÉE par un rôle qui détient le geste de proposition, VALIDÉE (ou refusée) par un SECOND agent, différent de l'auteur, qui détient le geste de validation.
/// La rétroactivité est permise, SAUF si la date d'effet touche une période de paie déjà VALIDÉE (`PAIE_DEJA_VALIDEE`, avec la période).
///
/// Fonctions PURES : elles reçoivent des lignes et des drapeaux de droit, et rendent un refus nommé (code, motif, geste) ou la ligne à écrire ; elles n'écrivent rien et ne lisent
/// ni l'horloge ni un nom de rôle. Les droits arrivent en BOOLÉENS calculés par l'appelant (`DroitsGestes.peut(role, geste)`).
///
/// POINT DE JONCTION AVEC LE LOT 1 : les trois gestes ci-dessous sont déclarés dans `gestes_reserves.dart` par le lot 1 ; en attendant la fusion, ce module ne les référence que
/// par leur identifiant littéral (constantes locales). La fusion rapprochera les deux déclarations.
library;

import 'planning_rh.dart' show RefusRh;

/// Les identifiants littéraux des gestes (déclarés par le lot 1 ; voir l'en-tête).
const String gesteRemunerationProposer = 'rh_proposer_remuneration';
const String gesteRemunerationValider = 'rh_valider_remuneration';
const String gesteRemunerationConsulter = 'rh_consulter_remuneration';

/// Les motifs d'une ligne (identifiants STOCKÉS).
const String motifRemAnciennete = 'anciennete',
    motifRemPromotion = 'promotion',
    motifRemMerite = 'merite',
    motifRemConvention = 'convention',
    motifRemIndexation = 'indexation',
    motifRemEmbauche = 'embauche',
    motifRemAutre = 'autre';

const Map<String, String> libellesMotifsRemuneration = {
  motifRemAnciennete: 'Ancienneté',
  motifRemPromotion: 'Promotion',
  motifRemMerite: 'Mérite',
  motifRemConvention: 'Convention collective',
  motifRemIndexation: 'Indexation',
  motifRemEmbauche: 'Embauche',
  motifRemAutre: 'Autre (à préciser)',
};

/// Les états d'une ligne.
const String statutRemProposee = 'proposee', statutRemValidee = 'validee', statutRemRefusee = 'refusee', statutRemAnnulee = 'annulee';

/// Les types d'une ligne : une rémunération ordinaire, ou une ANNULATION (nouvelle ligne datée et motivée qui annule une ligne validée).
const String typeRemRemuneration = 'remuneration', typeRemAnnulation = 'annulation';

const Map<String, String> libellesStatutsRemuneration = {
  statutRemProposee: 'Proposée',
  statutRemValidee: 'Validée',
  statutRemRefusee: 'Refusée',
  statutRemAnnulee: 'Annulée',
};

String _iso(Object? d) {
  if (d == null) return '';
  final s = d is DateTime ? '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}' : '$d';
  return s.length > 10 ? s.substring(0, 10) : s;
}

final RegExp _dateIso = RegExp(r'^\d{4}-\d{2}-\d{2}$');
bool _dateValide(String s) {
  if (!_dateIso.hasMatch(s)) return false;
  final d = DateTime.tryParse(s);
  return d != null && _iso(d) == s;
}

num? _num(Object? v) => v is num ? v : (v is String ? num.tryParse(v.replaceAll(',', '.')) : null);

String _dateFr(String iso) {
  final p = iso.split('-');
  return p.length == 3 ? '${p[2]}/${p[1]}/${p[0]}' : iso;
}

String _norm(String? s) => (s ?? '').trim().toLowerCase();

/// Une ligne de rémunération. [nouveauMontant] est le SALAIRE DE BASE à partir de la date d'effet ; [elements] porte, à titre d'information, les éléments nommés (indemnités,
/// primes fixes) que le salaire de base ne contient pas. Le taux d'évolution est CALCULÉ ([taux]) : `null` quand l'ancien montant manque (non calculable, jamais zéro).
class LigneRemuneration {
  const LigneRemuneration({
    required this.id,
    required this.agentId,
    required this.dateEffet,
    required this.motif,
    required this.nouveauMontant,
    required this.auteur,
    required this.statut,
    this.type = typeRemRemuneration,
    this.ancienMontant,
    this.categorie,
    this.echelon,
    this.elements = const {},
    this.precision,
    this.piece,
    this.dateProposition,
    this.validateur,
    this.dateValidation,
    this.motifDecision,
    this.retroactive = false,
    this.annuleLigneId,
  });

  final String id, agentId, dateEffet, motif, auteur, statut, type;
  final num nouveauMontant;
  final num? ancienMontant;
  final String? categorie, precision, piece, dateProposition, validateur, dateValidation, motifDecision, annuleLigneId;
  final int? echelon;
  final Map<String, num> elements;
  final bool retroactive;

  bool get estAnnulation => type == typeRemAnnulation;

  /// Le taux d'évolution en % (deux décimales), `null` si l'ancien montant manque ou vaut zéro : non calculable.
  num? get taux => tauxEvolution(ancienMontant, nouveauMontant);

  LigneRemuneration avec({String? statut, String? validateur, String? dateValidation, String? motifDecision}) => LigneRemuneration(
        id: id,
        agentId: agentId,
        dateEffet: dateEffet,
        motif: motif,
        nouveauMontant: nouveauMontant,
        auteur: auteur,
        statut: statut ?? this.statut,
        type: type,
        ancienMontant: ancienMontant,
        categorie: categorie,
        echelon: echelon,
        elements: elements,
        precision: precision,
        piece: piece,
        dateProposition: dateProposition,
        validateur: validateur ?? this.validateur,
        dateValidation: dateValidation ?? this.dateValidation,
        motifDecision: motifDecision ?? this.motifDecision,
        retroactive: retroactive,
        annuleLigneId: annuleLigneId,
      );

  Map<String, Object?> toFiche() => {
        'id': id,
        'agentId': agentId,
        'type': type,
        'dateEffet': dateEffet,
        'motif': motif,
        if (precision != null) 'precision': precision,
        'nouveauMontant': nouveauMontant,
        if (ancienMontant != null) 'ancienMontant': ancienMontant,
        if (taux != null) 'taux': taux,
        if (categorie != null) 'categorie': categorie,
        if (echelon != null) 'echelon': echelon,
        if (elements.isNotEmpty) 'elements': elements,
        'auteur': auteur,
        if (dateProposition != null) 'dateProposition': dateProposition,
        'statut': statut,
        if (validateur != null) 'validateur': validateur,
        if (dateValidation != null) 'dateValidation': dateValidation,
        if (motifDecision != null) 'motifDecision': motifDecision,
        if (piece != null) 'piece': piece,
        'retroactive': retroactive,
        if (annuleLigneId != null) 'annuleLigneId': annuleLigneId,
      };

  /// Lit une fiche du magasin. Une fiche sans identifiant, agent, date d'effet ou montant n'est pas une ligne : `null`.
  static LigneRemuneration? depuisFiche(Map<String, Object?> f) {
    final id = f['id'], agent = f['agentId'] ?? f['employeId'];
    final montant = _num(f['nouveauMontant']);
    final effet = _iso(f['dateEffet']);
    if (id == null || agent == null || montant == null || effet.isEmpty) return null;
    return LigneRemuneration(
      id: '$id',
      agentId: '$agent',
      dateEffet: effet,
      motif: '${f['motif'] ?? ''}',
      nouveauMontant: montant,
      auteur: '${f['auteur'] ?? ''}',
      statut: '${f['statut'] ?? statutRemProposee}',
      type: '${f['type'] ?? typeRemRemuneration}',
      ancienMontant: _num(f['ancienMontant']),
      categorie: f['categorie'] as String?,
      echelon: (_num(f['echelon']))?.toInt(),
      elements: {
        for (final e in ((f['elements'] as Map?) ?? const {}).entries)
          if (_num(e.value) != null) '${e.key}': _num(e.value)!
      },
      precision: f['precision'] as String?,
      piece: f['piece'] as String?,
      dateProposition: f['dateProposition'] as String?,
      validateur: f['validateur'] as String?,
      dateValidation: f['dateValidation'] as String?,
      motifDecision: f['motifDecision'] as String?,
      retroactive: f['retroactive'] == true,
      annuleLigneId: f['annuleLigneId'] as String?,
    );
  }
}

/// Le taux d'évolution en % arrondi à deux décimales ; `null` (non calculable) sans ancien montant strictement positif.
num? tauxEvolution(num? ancien, num nouveau) {
  if (ancien == null || ancien <= 0) return null;
  final t = (nouveau - ancien) / ancien * 100;
  return (t * 100).round() / 100;
}

/// Le résultat d'une opération : le refus nommé, ou la ligne à écrire.
class ResultatRemuneration {
  const ResultatRemuneration.refus(RefusRh this.refus) : ligne = null;
  const ResultatRemuneration.ok(LigneRemuneration this.ligne) : refus = null;
  final RefusRh? refus;
  final LigneRemuneration? ligne;
  bool get ok => refus == null;
}

ResultatRemuneration _non(String code, String motif, String geste, [Map<String, Object?> extra = const {}]) => ResultatRemuneration.refus(RefusRh(code, motif, geste, extra));

/// Le statut EFFECTIF d'une ligne : une ligne validée qu'annule une ligne d'annulation VALIDÉE est « annulée ».
String statutEffectifRemuneration(LigneRemuneration l, Iterable<LigneRemuneration> lignes) {
  if (l.statut == statutRemValidee && !l.estAnnulation && lignes.any((a) => a.estAnnulation && a.statut == statutRemValidee && a.annuleLigneId == l.id)) {
    return statutRemAnnulee;
  }
  return l.statut;
}

/// Le mois `AAAA-MM` d'une date ISO.
String _mois(String iso) => iso.length >= 7 ? iso.substring(0, 7) : iso;

/// Une date d'effet touche-t-elle une période de paie déjà validée ? [dernierePeriodeValidee] : `AAAA-MM` de la DERNIÈRE période de paie validée (`null` : aucune). Toute
/// date d'effet dont le mois est antérieur ou égal à cette période est refusée : le bulletin validé ne se réécrit pas.
RefusRh? _refusPaieValidee(String dateEffet, String? dernierePeriodeValidee) {
  if (dernierePeriodeValidee == null || dernierePeriodeValidee.isEmpty) return null;
  final periode = _mois(dateEffet);
  if (periode.compareTo(dernierePeriodeValidee) <= 0) {
    return RefusRh('PAIE_DEJA_VALIDEE', 'La date d’effet (${_dateFr(dateEffet)}) touche la période de paie $periode, déjà validée : un bulletin validé ne se réécrit pas.',
        'Choisir une date d’effet postérieure à la période $dernierePeriodeValidee ; le rappel de salaire sur une paie validée est traité plus tard.', {'periode': periode, 'dernierePeriodeValidee': dernierePeriodeValidee});
  }
  return null;
}

/// La ligne EN VIGUEUR de [agentId] à [date] : la dernière ligne VALIDÉE (non annulée, hors lignes d'annulation) dont la date d'effet est ≤ [date]. À date d'effet égale,
/// la plus tardivement validée l'emporte, puis l'identifiant le plus grand (ordre déterministe). `null` : aucune ligne validée à cette date (la paie se replie sur le dossier).
LigneRemuneration? ligneEnVigueur(Iterable<LigneRemuneration> lignes, String agentId, String date) {
  final d = _iso(date);
  final toutes = lignes.toList();
  final candidates = [
    for (final l in toutes)
      if (l.agentId == agentId && !l.estAnnulation && l.statut == statutRemValidee && l.dateEffet.compareTo(d) <= 0 && statutEffectifRemuneration(l, toutes) == statutRemValidee) l
  ];
  if (candidates.isEmpty) return null;
  candidates.sort((a, b) {
    final c = a.dateEffet.compareTo(b.dateEffet);
    if (c != 0) return c;
    final v = (a.dateValidation ?? '').compareTo(b.dateValidation ?? '');
    return v != 0 ? v : a.id.compareTo(b.id);
  });
  return candidates.last;
}

/// L'historique d'un agent, du plus récent au plus ancien (date d'effet, puis identifiant) : toutes les lignes, quel que soit leur statut.
List<LigneRemuneration> historiqueRemunerationAgent(Iterable<LigneRemuneration> lignes, String agentId) =>
    [for (final l in lignes) if (l.agentId == agentId) l]..sort((a, b) {
        final c = b.dateEffet.compareTo(a.dateEffet);
        return c != 0 ? c : b.id.compareTo(a.id);
      });

/// PROPOSE une ligne. Refus nommés : `GESTE_RESERVE`, `AGENT_REQUIS`, `MONTANT_INVALIDE`, `DATE_INVALIDE`, `DATE_EFFET_ANTERIEURE_A_EMBAUCHE`, `MOTIF_REQUIS`, `PAIE_DEJA_VALIDEE`.
///
///  * [peutProposer] : le rôle de l'auteur détient `rh_proposer_remuneration` (calculé par l'appelant, jamais un nom de rôle).
///  * [aujourdhui] : date du jour ISO, injectée (jamais l'horloge) ; une date d'effet antérieure rend la ligne RÉTROACTIVE.
///  * [dateEmbauche] : absente, le contrôle d'embauche n'a pas lieu (le dossier n'en porte pas).
///  * [montantDossier] : repli pour l'ancien montant quand aucune ligne validée n'est en vigueur.
///  * [dernierePeriodeValidee] : `AAAA-MM` de la dernière paie validée.
///  * Un motif « autre » exige une [precision] ; toute BAISSE exige aussi une précision.
ResultatRemuneration proposerRemuneration({
  required String id,
  required String agentId,
  required Iterable<LigneRemuneration> lignes,
  required num? nouveauMontant,
  required String? motif,
  required String? dateEffet,
  required String auteur,
  required bool peutProposer,
  required String aujourdhui,
  String? precision,
  String? categorie,
  int? echelon,
  Map<String, num> elements = const {},
  String? piece,
  String? dateEmbauche,
  num? montantDossier,
  String? dernierePeriodeValidee,
}) {
  if (!peutProposer) {
    return _non('GESTE_RESERVE', 'Proposer une rémunération est réservé aux rôles qui détiennent ce droit.', 'Demander à la Direction de vous accorder le geste « $gesteRemunerationProposer ».', {'geste': gesteRemunerationProposer});
  }
  if (agentId.trim().isEmpty) return _non('AGENT_REQUIS', 'Aucun agent n’est désigné.', 'Choisir l’agent concerné.');
  if (auteur.trim().isEmpty) return _non('AUTEUR_REQUIS', 'Aucune action anonyme : l’auteur de la proposition est requis.', 'Se connecter avec son compte.');
  if (nouveauMontant == null || !nouveauMontant.isFinite || nouveauMontant <= 0) {
    return _non('MONTANT_INVALIDE', 'Le nouveau montant doit être un nombre strictement positif.', 'Saisir le salaire de base en francs CFA, supérieur à zéro.');
  }
  final effet = _iso(dateEffet);
  if (!_dateValide(effet)) return _non('DATE_INVALIDE', 'La date d’effet est absente ou illisible.', 'Saisir une date d’effet au format JJ/MM/AAAA.');
  final emb = _iso(dateEmbauche);
  if (emb.isNotEmpty && effet.compareTo(emb) < 0) {
    return _non('DATE_EFFET_ANTERIEURE_A_EMBAUCHE', 'La date d’effet (${_dateFr(effet)}) précède l’embauche de l’agent (${_dateFr(emb)}).', 'Choisir une date d’effet à partir de l’embauche.', {'dateEmbauche': emb});
  }
  if (motif == null || !libellesMotifsRemuneration.containsKey(motif)) {
    return _non('MOTIF_REQUIS', 'Le motif de la ligne est absent ou inconnu.', 'Choisir un motif : ancienneté, promotion, mérite, convention, indexation, embauche ou autre.');
  }
  final prec = (precision ?? '').trim();
  final toutes = lignes.toList();
  final ancienLigne = ligneEnVigueur(toutes, agentId, effet);
  final ancien = ancienLigne?.nouveauMontant ?? montantDossier;
  if (motif == motifRemAutre && prec.isEmpty) return _non('MOTIF_REQUIS', 'Le motif « autre » se précise.', 'Écrire la précision du motif.');
  if (ancien != null && nouveauMontant < ancien && prec.isEmpty) {
    return _non('MOTIF_REQUIS', 'Une baisse de rémunération se motive.', 'Écrire la précision du motif de la baisse.');
  }
  final paie = _refusPaieValidee(effet, dernierePeriodeValidee);
  if (paie != null) return ResultatRemuneration.refus(paie);
  return ResultatRemuneration.ok(LigneRemuneration(
    id: id,
    agentId: agentId,
    dateEffet: effet,
    motif: motif,
    nouveauMontant: nouveauMontant,
    auteur: auteur,
    statut: statutRemProposee,
    ancienMontant: ancien,
    categorie: categorie,
    echelon: echelon,
    elements: elements,
    precision: prec.isEmpty ? null : prec,
    piece: (piece ?? '').trim().isEmpty ? null : piece!.trim(),
    dateProposition: _iso(aujourdhui),
    retroactive: effet.compareTo(_iso(aujourdhui)) < 0,
  ));
}

/// PROPOSE l'ANNULATION d'une ligne VALIDÉE : une nouvelle ligne d'annulation, datée et motivée (RG-14), qui suit le même circuit de validation. Refus : `GESTE_RESERVE`,
/// `LIGNE_INTROUVABLE`, `LIGNE_DEJA_TRAITEE` (ligne non validée, déjà annulée, ou annulation en attente), `MOTIF_REQUIS`, `PAIE_DEJA_VALIDEE` (la ligne annulée est en vigueur
/// sur une période de paie validée). La ligne d'annulation reprend le montant et la date d'effet de la ligne visée.
ResultatRemuneration proposerAnnulationRemuneration({
  required String id,
  required String ligneId,
  required Iterable<LigneRemuneration> lignes,
  required String? motif,
  required String auteur,
  required bool peutProposer,
  required String aujourdhui,
  String? dernierePeriodeValidee,
}) {
  if (!peutProposer) {
    return _non('GESTE_RESERVE', 'Annuler une rémunération est réservé aux rôles qui détiennent le droit de la proposer.', 'Demander à la Direction de vous accorder le geste « $gesteRemunerationProposer ».', {'geste': gesteRemunerationProposer});
  }
  final toutes = lignes.toList();
  final cible = toutes.where((l) => l.id == ligneId && !l.estAnnulation).firstOrNull;
  if (cible == null) return _non('LIGNE_INTROUVABLE', 'La ligne « $ligneId » n’existe pas.', 'Choisir une ligne de l’historique.');
  if (cible.statut != statutRemValidee || statutEffectifRemuneration(cible, toutes) != statutRemValidee) {
    return _non('LIGNE_DEJA_TRAITEE', 'Seule une ligne validée et non annulée s’annule.', 'Une ligne proposée se refuse ; une ligne déjà annulée ne se rouvre pas.');
  }
  if (toutes.any((a) => a.estAnnulation && a.annuleLigneId == ligneId && a.statut == statutRemProposee)) {
    return _non('LIGNE_DEJA_TRAITEE', 'Une annulation de cette ligne attend déjà sa validation.', 'La faire valider ou refuser.');
  }
  if ((motif ?? '').trim().isEmpty) return _non('MOTIF_REQUIS', 'L’annulation se motive.', 'Écrire le motif de l’annulation.');
  final paie = _refusPaieValidee(cible.dateEffet, dernierePeriodeValidee);
  if (paie != null) return ResultatRemuneration.refus(paie);
  return ResultatRemuneration.ok(LigneRemuneration(
    id: id,
    agentId: cible.agentId,
    dateEffet: cible.dateEffet,
    motif: motifRemAutre,
    precision: motif!.trim(),
    nouveauMontant: cible.nouveauMontant,
    ancienMontant: cible.ancienMontant,
    auteur: auteur,
    statut: statutRemProposee,
    type: typeRemAnnulation,
    annuleLigneId: ligneId,
    dateProposition: _iso(aujourdhui),
  ));
}

/// DÉCIDE d'une ligne proposée : [valider] vrai (validation) ou faux (refus, motif requis). Refus nommés : `GESTE_RESERVE`, `LIGNE_DEJA_TRAITEE`, `VALIDATEUR_EST_AUTEUR`
/// (le valideur n'est jamais l'auteur de la proposition, comparaison sans casse), `MOTIF_REQUIS` (refus sans motif), `PAIE_DEJA_VALIDEE` (une paie a été validée entre-temps).
/// Rend la ligne mise à jour (la même, statut `validee` ou `refusee`, valideur, date et motif de décision) : l'appelant l'écrit.
ResultatRemuneration deciderRemuneration({
  required LigneRemuneration ligne,
  required bool valider,
  required String valideur,
  required bool peutValider,
  required String aujourdhui,
  String? motif,
  String? dernierePeriodeValidee,
}) {
  if (!peutValider) {
    return _non('GESTE_RESERVE', 'Valider une rémunération est réservé aux rôles qui détiennent ce droit.', 'Demander à la Direction de vous accorder le geste « $gesteRemunerationValider ».', {'geste': gesteRemunerationValider});
  }
  if (ligne.statut != statutRemProposee) {
    return _non('LIGNE_DEJA_TRAITEE', 'La ligne ${ligne.id} est déjà ${libellesStatutsRemuneration[ligne.statut]?.toLowerCase() ?? ligne.statut}.', 'Une ligne traitée ne se décide pas deux fois ; pour la défaire, proposer une annulation.');
  }
  if (valideur.trim().isEmpty) return _non('AUTEUR_REQUIS', 'Aucune action anonyme : le valideur est requis.', 'Se connecter avec son compte.');
  if (_norm(valideur) == _norm(ligne.auteur)) {
    return _non('VALIDATEUR_EST_AUTEUR', 'Le valideur ne peut pas être l’auteur de la proposition.', 'Faire valider la ligne par un autre agent habilité (RH, DAF ou Direction).');
  }
  if (!valider && (motif ?? '').trim().isEmpty) return _non('MOTIF_REQUIS', 'Un refus se motive.', 'Écrire le motif du refus.');
  if (valider) {
    final paie = _refusPaieValidee(ligne.dateEffet, dernierePeriodeValidee);
    if (paie != null) return ResultatRemuneration.refus(paie);
  }
  return ResultatRemuneration.ok(ligne.avec(
    statut: valider ? statutRemValidee : statutRemRefusee,
    validateur: valideur,
    dateValidation: _iso(aujourdhui),
    motifDecision: (motif ?? '').trim().isEmpty ? null : motif!.trim(),
  ));
}

/// LA DERNIÈRE PÉRIODE DE PAIE VALIDÉE (`AAAA-MM`) parmi des bulletins (fiches `bulletins` : `annee`, `mois` de 0 à 11, `statutBulletin`) : la plus récente dont un bulletin est validé ou
/// diffusé, pour [agentId] s'il est donné (un bulletin validé ne se réécrit pas, celui des autres agents ne fige pas cet agent). Les bulletins archivés sont ignorés. `null` : aucune.
/// Module RH, lot 4 (24/11/2026) : l'écran la passe à [proposerRemuneration] et à [deciderRemuneration] (`PAIE_DEJA_VALIDEE`).
String? dernierePeriodePaieValidee(Iterable<Map<String, Object?>> bulletins, {String? agentId}) {
  String? max;
  for (final b in bulletins) {
    if (b['statut'] == 'archive') continue;
    final s = b['statutBulletin'];
    if (s != 'valide' && s != 'diffuse') continue;
    if (agentId != null && '${b['employeId'] ?? b['agentId'] ?? ''}' != agentId) continue;
    final a = _num(b['annee']), m = _num(b['mois']);
    if (a == null || m == null || m < 0 || m > 11) continue;
    final p = '${a.toInt().toString().padLeft(4, '0')}-${(m.toInt() + 1).toString().padLeft(2, '0')}';
    if (max == null || p.compareTo(max) > 0) max = p;
  }
  return max;
}

/// Le NOUVEAU MONTANT tiré d'un POURCENTAGE d'évolution appliqué à l'[ancien] montant, arrondi au franc. `null` (non calculable, jamais zéro) sans ancien montant strictement positif ou
/// sans pourcentage lisible. Module RH, lot 4 (24/11/2026) : la modale « Proposer une augmentation » l'affiche avant d'écrire.
int? montantDepuisPourcentage(num? ancien, num? pourcentage) {
  if (ancien == null || ancien <= 0 || pourcentage == null || !pourcentage.isFinite) return null;
  return (ancien * (1 + pourcentage / 100)).round();
}

/// Le salaire que la PAIE lit pour [agentId] à [date] : la ligne en vigueur, ou le repli défini. `source` : `ligne_validee`, ou `dossier_non_valide` (aucune ligne validée : on
/// utilise le salaire du dossier, signalé « non validé »). `montant` nul : ni ligne ni salaire au dossier (non calculable).
({num? montant, String source, String? ligneId, bool valide}) salairePourPaie(Iterable<LigneRemuneration> lignes, String agentId, String date, {num? salaireDossier}) {
  final l = ligneEnVigueur(lignes, agentId, date);
  if (l != null) return (montant: l.nouveauMontant, source: 'ligne_validee', ligneId: l.id, valide: true);
  return (montant: salaireDossier, source: 'dossier_non_valide', ligneId: null, valide: false);
}
