/// RESSOURCES HUMAINES, écrans hybrides et compléments (Direction, 06/12/2026, `docs/prd/DECISIONS-2026-11-21.md`) : saisie disciplinaire, événements de carrière, formations et
/// congrès, opérations d'hygiène, clôture du départ d'un agent, statuts et vie d'un contrat, compteurs de congés, type de jour (semaine, week-end, férié), jeton signé du badge,
/// indicateurs du tableau de bord. Dart pur ; symboles préfixés `rh2` / `Rh2`. Un refus se nomme (`code`, `motif`, `geste`) ; « à renseigner » n'est jamais zéro ; aucun nombre de
/// jours, aucun horaire, aucune liste de contrôle n'est inventé : ce qui n'a pas de source se saisit. Vecteurs : `test/vecteurs/rh_v2.json`.
library;

import 'dart:convert';

import '../documents/doc_sha256.dart' show docSha256;
import '../format/format_fr.dart' show nombre;

// Le second lot de compléments (agent sorti, planning dupliqué et publié, lot des primes, campagnes, vacations des prestataires, lot de badges) : exporté d'ici, sans toucher
// la liste des exports du paquet.
export 'rh2_complements.dart';

typedef FicheRh2 = Map<String, Object?>;

/// Un refus nommé du module.
class RefusRh2 {
  const RefusRh2(this.code, this.motif, this.geste);
  final String code, motif, geste;
  Map<String, Object?> toJson() => {'ok': false, 'code': code, 'motif': motif, 'geste': geste};
  @override
  String toString() => motif;
}

String _t(Object? v) => '${v ?? ''}'.trim();
bool _vrai(Object? v) => _t(v).isNotEmpty;

/// « AAAA-MM-JJ » d'une date ou d'un instant ISO ; vide si illisible.
String rh2Jour(Object? v) {
  if (v is DateTime) return '${v.year.toString().padLeft(4, '0')}-${v.month.toString().padLeft(2, '0')}-${v.day.toString().padLeft(2, '0')}';
  final s = _t(v);
  if (s.length < 10) return '';
  final j = s.substring(0, 10);
  return RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(j) && DateTime.tryParse(j) != null ? j : '';
}

DateTime? _date(Object? v) {
  final j = rh2Jour(v);
  if (j.isEmpty) return null;
  final p = j.split('-');
  return DateTime.utc(int.parse(p[0]), int.parse(p[1]), int.parse(p[2]));
}

double _nombre(Object? v) {
  if (v is num) return v.isFinite ? v.toDouble() : 0;
  return double.tryParse(_t(v).replaceAll(RegExp(r'[\s  ]'), '').replaceAll(',', '.')) ?? 0;
}

bool _archive(FicheRh2 f) => f['statut'] == 'archive';

/// Un couple (identifiant, libellé) de référentiel.
class Rh2Choix {
  const Rh2Choix(this.id, this.label, [this.ton = 'neutral']);
  final String id, label, ton;
}

String rh2Libelle(List<Rh2Choix> l, Object? id) {
  for (final c in l) {
    if (c.id == id) return c.label;
  }
  return _t(id).isEmpty ? '—' : '$id';
}

String rh2Ton(List<Rh2Choix> l, Object? id) {
  for (final c in l) {
    if (c.id == id) return c.ton;
  }
  return 'neutral';
}

// ---------------------------------------------------------------------------------------------------------------------
// SANCTIONS DISCIPLINAIRES (collection `sanctionsDisciplinaires`) — s'AJOUTENT au calcul des retenues d'évaluation.
// ---------------------------------------------------------------------------------------------------------------------

const String rh2ColSanctions = 'sanctionsDisciplinaires';

const rh2TypesSanction = <Rh2Choix>[
  Rh2Choix('avertissement', 'Avertissement', 'warning'),
  Rh2Choix('blame', 'Blâme', 'warning'),
  Rh2Choix('mise_a_pied', 'Mise à pied', 'danger'),
];

/// Contrôle d'une saisie disciplinaire. La durée d'une mise à pied se SAISIT (aucune durée proposée) ; les faits ne sont jamais postérieurs à la saisie.
RefusRh2? rh2ControlerSanction(FicheRh2 s, {required String aujourdhui}) {
  if (!_vrai(s['employeId'])) return const RefusRh2('SANCTION_AGENT_REQUIS', 'Une sanction disciplinaire vise un agent.', 'Choisir l’agent.');
  if (!rh2TypesSanction.any((t) => t.id == s['type'])) {
    return const RefusRh2('SANCTION_TYPE_INCONNU', 'La nature de la sanction est obligatoire : avertissement, blâme ou mise à pied.', 'Choisir la nature de la sanction.');
  }
  if (!_vrai(s['motif'])) return const RefusRh2('SANCTION_MOTIF_REQUIS', 'Une sanction disciplinaire porte son motif.', 'Décrire les faits reprochés.');
  final faits = rh2Jour(s['dateFaits']);
  if (faits.isEmpty) return const RefusRh2('SANCTION_DATE_FAITS_REQUISE', 'La date des faits est obligatoire.', 'Saisir la date des faits.');
  if (faits.compareTo(aujourdhui) > 0) return const RefusRh2('SANCTION_FAITS_FUTURS', 'La date des faits ne peut pas être postérieure à aujourd’hui.', 'Corriger la date des faits.');
  if (s['type'] == 'mise_a_pied') {
    final j = _nombre(s['dureeJours']);
    if (j < 1 || j != j.roundToDouble()) {
      return const RefusRh2('SANCTION_DUREE_REQUISE', 'Une mise à pied porte sa durée en jours entiers : elle se saisit, aucune durée n’est proposée.', 'Saisir le nombre de jours.');
    }
    if (rh2Jour(s['dateDebut']).isEmpty) return const RefusRh2('SANCTION_DEBUT_REQUIS', 'Une mise à pied porte sa date de début.', 'Saisir la date de début.');
  }
  return null;
}

/// La réponse de l'agent se joint APRÈS la sanction, jamais avant les faits ; elle ne se réécrit pas (une seconde réponse est refusée).
RefusRh2? rh2ControlerReponseAgent(FicheRh2 sanction, {required Object? texte, required Object? date, Object? piece}) {
  if (_vrai(sanction['reponseLe'])) return const RefusRh2('SANCTION_REPONSE_DEJA_JOINTE', 'La réponse de l’agent est déjà jointe à cette sanction.', 'Rien à faire : la réponse enregistrée fait foi.');
  if (!_vrai(texte) && !_vrai(piece)) return const RefusRh2('SANCTION_REPONSE_VIDE', 'La réponse de l’agent se joint par son texte ou par la référence de sa pièce.', 'Saisir la réponse ou la référence de la pièce.');
  final j = rh2Jour(date);
  if (j.isEmpty) return const RefusRh2('SANCTION_REPONSE_DATE', 'La réponse de l’agent porte sa date.', 'Saisir la date de la réponse.');
  if (j.compareTo(rh2Jour(sanction['dateFaits'])) < 0) return const RefusRh2('SANCTION_REPONSE_AVANT_FAITS', 'La réponse ne peut pas précéder les faits.', 'Corriger la date de la réponse.');
  return null;
}

// ---------------------------------------------------------------------------------------------------------------------
// ÉVÉNEMENTS DE CARRIÈRE (collection `evenementsCarriere`, sans cotisation) et lien vers les ayants droit M10.
// ---------------------------------------------------------------------------------------------------------------------

const String rh2ColCarriere = 'evenementsCarriere';

/// Les natures de CARRIÈRE : elles n'engendrent AUCUNE participation du personnel ; elles alertent les Ressources humaines.
const rh2NaturesCarriere = <Rh2Choix>[
  Rh2Choix('promotion', 'Promotion', 'success'),
  Rh2Choix('depart_retraite', 'Mise à la retraite', 'warning'),
  Rh2Choix('fin_contrat', 'Fin de contrat', 'danger'),
];

bool rh2EstNatureCarriere(Object? nature) => rh2NaturesCarriere.any((n) => n.id == nature);

/// Le lien de parenté qu'un événement familial propose pour « Ajouter comme ayant droit M10 » ; `null` : l'événement n'en ouvre pas.
String? rh2LienAyantDroitDe(Object? nature) => switch (nature) { 'mariage' => 'conjoint', 'naissance' => 'enfant', _ => null };

RefusRh2? rh2ControlerEvenementCarriere(FicheRh2 e) {
  if (!rh2EstNatureCarriere(e['nature'])) return const RefusRh2('CARRIERE_NATURE_INCONNUE', 'La nature de l’événement de carrière est obligatoire.', 'Choisir promotion, mise à la retraite ou fin de contrat.');
  if (!_vrai(e['beneficiaireId'])) return const RefusRh2('CARRIERE_AGENT_REQUIS', 'Un événement de carrière concerne un agent.', 'Choisir l’agent.');
  if (rh2Jour(e['date']).isEmpty) return const RefusRh2('CARRIERE_DATE_REQUISE', 'La date d’effet est obligatoire.', 'Saisir la date d’effet.');
  if (e['nature'] == 'promotion' && !_vrai(e['nouveauPoste'])) {
    return const RefusRh2('CARRIERE_POSTE_REQUIS', 'Une promotion nomme le nouveau poste.', 'Saisir le nouveau poste.');
  }
  return null;
}

/// LES ALERTES RH : les événements de carrière NON TRAITÉS, à venir dans l'horizon ou déjà échus. Triées par date ; `retard` : la date d'effet est passée.
List<({FicheRh2 fiche, int jours, bool retard})> rh2AlertesCarriere(Iterable<FicheRh2> evenements, {required String aujourdhui, required int horizonJours}) {
  final auj = _date(aujourdhui);
  if (auj == null) return const [];
  final l = <({FicheRh2 fiche, int jours, bool retard})>[];
  for (final e in evenements) {
    if (_archive(e) || !rh2EstNatureCarriere(e['nature']) || _vrai(e['traiteLe'])) continue;
    final d = _date(e['date']);
    if (d == null) continue;
    final jours = d.difference(auj).inDays;
    if (jours <= horizonJours) l.add((fiche: e, jours: jours, retard: jours < 0));
  }
  l.sort((a, b) => a.jours.compareTo(b.jours));
  return l;
}

// ---------------------------------------------------------------------------------------------------------------------
// FORMATIONS ET CONGRÈS (collection `formationsPersonnel`) : demandé → approuvé → payé (ou refusé).
// ---------------------------------------------------------------------------------------------------------------------

const String rh2ColFormations = 'formationsPersonnel';

const rh2EtatsFormation = <Rh2Choix>[
  Rh2Choix('demande', 'Demandé', 'warning'),
  Rh2Choix('approuve', 'Approuvé', 'info'),
  Rh2Choix('paye', 'Payé', 'success'),
  Rh2Choix('refuse', 'Refusé', 'danger'),
];

const rh2TypesFormation = <Rh2Choix>[Rh2Choix('formation', 'Formation'), Rh2Choix('congres', 'Congrès'), Rh2Choix('seminaire', 'Séminaire')];

RefusRh2? rh2ControlerFormation(FicheRh2 f) {
  if (!_vrai(f['employeId'])) return const RefusRh2('FORMATION_AGENT_REQUIS', 'Une demande de participation concerne un agent.', 'Choisir l’agent.');
  if (!_vrai(f['intitule'])) return const RefusRh2('FORMATION_INTITULE_REQUIS', 'L’intitulé de la formation ou du congrès est obligatoire.', 'Saisir l’intitulé.');
  final d = rh2Jour(f['dateDebut']), fin = rh2Jour(f['dateFin']);
  if (d.isEmpty) return const RefusRh2('FORMATION_DATE_REQUISE', 'La date de début est obligatoire.', 'Saisir la date de début.');
  if (fin.isNotEmpty && fin.compareTo(d) < 0) return const RefusRh2('FORMATION_DATES_INCOHERENTES', 'La fin précède le début.', 'Corriger les dates.');
  if (_nombre(f['montantDemande']) <= 0) return const RefusRh2('FORMATION_MONTANT_REQUIS', 'Le montant demandé est obligatoire (frais de participation, en FCFA).', 'Saisir le montant demandé.');
  return null;
}

/// La transition d'une demande : le patch à écrire, ou le refus. L'auteur d'une demande ne l'approuve pas lui-même ; un paiement exige l'approbation, un montant et la
/// référence de la pièce justificative ; le montant payé ne dépasse pas le montant approuvé.
({RefusRh2? refus, FicheRh2 patch}) rh2TransitionFormation(FicheRh2 f, String vers, {required String auteur, required String instant, Object? montant, Object? piece, Object? motif}) {
  ({RefusRh2? refus, FicheRh2 patch}) non(String c, String m, String g) => (refus: RefusRh2(c, m, g), patch: const {});
  if (_t(auteur).isEmpty) return non('FORMATION_AUTEUR_REQUIS', 'Aucune action n’est anonyme.', 'Ouvrir une session nominative.');
  final etat = _t(f['etat']).isEmpty ? 'demande' : _t(f['etat']);
  switch (vers) {
    case 'approuve':
      if (etat != 'demande') return non('FORMATION_ETAT', 'Seule une demande en attente s’approuve (état actuel : ${rh2Libelle(rh2EtatsFormation, etat)}).', 'Rien à faire.');
      if (_t(f['demandePar']) == _t(auteur)) return non('FORMATION_AUTO_APPROBATION', 'L’auteur d’une demande ne l’approuve pas lui-même.', 'Faire approuver par un autre agent habilité.');
      final m = _vrai(montant) ? _nombre(montant) : _nombre(f['montantDemande']);
      if (m <= 0) return non('FORMATION_MONTANT_REQUIS', 'Le montant approuvé est obligatoire.', 'Saisir le montant approuvé.');
      if (m > _nombre(f['montantDemande'])) return non('FORMATION_MONTANT_DEPASSE', 'Le montant approuvé dépasse le montant demandé.', 'Réduire le montant, ou faire modifier la demande.');
      return (refus: null, patch: {'etat': 'approuve', 'montantApprouve': m, 'approuvePar': _t(auteur), 'approuveLe': instant});
    case 'refuse':
      if (etat != 'demande') return non('FORMATION_ETAT', 'Seule une demande en attente se refuse (état actuel : ${rh2Libelle(rh2EtatsFormation, etat)}).', 'Rien à faire.');
      if (!_vrai(motif)) return non('FORMATION_MOTIF_REQUIS', 'Un refus porte son motif.', 'Saisir le motif du refus.');
      return (refus: null, patch: {'etat': 'refuse', 'refusMotif': _t(motif), 'refusePar': _t(auteur), 'refuseLe': instant});
    case 'paye':
      if (etat != 'approuve') return non('FORMATION_NON_APPROUVEE', 'Seule une demande approuvée se paie (état actuel : ${rh2Libelle(rh2EtatsFormation, etat)}).', 'Faire approuver la demande.');
      final m = _vrai(montant) ? _nombre(montant) : _nombre(f['montantApprouve']);
      if (m <= 0) return non('FORMATION_MONTANT_REQUIS', 'Le montant payé est obligatoire.', 'Saisir le montant payé.');
      if (m > _nombre(f['montantApprouve'])) return non('FORMATION_MONTANT_DEPASSE', 'Le montant payé dépasse le montant approuvé.', 'Réduire le montant, ou faire approuver un complément.');
      if (!_vrai(piece)) return non('FORMATION_PIECE_REQUISE', 'Un paiement porte la référence de sa pièce justificative.', 'Saisir la référence de la pièce.');
      return (refus: null, patch: {'etat': 'paye', 'montantPaye': m, 'pieceReference': _t(piece), 'payePar': _t(auteur), 'payeLe': instant});
  }
  return non('FORMATION_ETAT', 'Transition inconnue.', 'Rien à faire.');
}

/// Les totaux du registre : demandé (en attente), approuvé (à payer), payé.
({double demande, double approuve, double paye, int enAttente}) rh2BilanFormations(Iterable<FicheRh2> fiches) {
  double d = 0, a = 0, p = 0;
  var n = 0;
  for (final f in fiches) {
    if (_archive(f)) continue;
    switch (_t(f['etat']).isEmpty ? 'demande' : f['etat']) {
      case 'demande':
        d += _nombre(f['montantDemande']);
        n++;
      case 'approuve':
        a += _nombre(f['montantApprouve']);
      case 'paye':
        p += _nombre(f['montantPaye']);
    }
  }
  return (demande: d, approuve: a, paye: p, enAttente: n);
}

// ---------------------------------------------------------------------------------------------------------------------
// OPÉRATIONS D'HYGIÈNE (collection `operationsHygiene`) : bionettoyage, DASRI, rondes, incidents.
// ---------------------------------------------------------------------------------------------------------------------

const String rh2ColHygiene = 'operationsHygiene';

const rh2TypesHygiene = <Rh2Choix>[
  Rh2Choix('bionettoyage_chambre', 'Bionettoyage d’une chambre libérée', 'info'),
  Rh2Choix('bionettoyage_bloc', 'Bionettoyage du bloc opératoire', 'navy'),
  Rh2Choix('collecte_dasri', 'Collecte des DASRI', 'warning'),
  Rh2Choix('ronde', 'Ronde de sécurité', 'neutral'),
  Rh2Choix('incident', 'Incident', 'danger'),
];

const rh2EtatsHygiene = <Rh2Choix>[Rh2Choix('planifiee', 'Planifiée', 'warning'), Rh2Choix('en_cours', 'En cours', 'info'), Rh2Choix('faite', 'Exécutée', 'success')];

/// Les points d'une liste de contrôle saisie « une ligne par point » : lignes vides et doublons ôtés, ordre gardé. AUCUN point n'est proposé par le logiciel.
List<String> rh2PointsControle(Object? texte) {
  final vus = <String>{};
  return [
    for (final l in '${texte ?? ''}'.split(RegExp(r'\r?\n')))
      if (l.trim().isNotEmpty && vus.add(l.trim())) l.trim()
  ];
}

RefusRh2? rh2ControlerOperationHygiene(FicheRh2 o) {
  if (!rh2TypesHygiene.any((t) => t.id == o['type'])) return const RefusRh2('HYGIENE_TYPE_REQUIS', 'Le type d’opération est obligatoire.', 'Choisir le type d’opération.');
  if (rh2Jour(o['date']).isEmpty) return const RefusRh2('HYGIENE_DATE_REQUISE', 'La date de l’opération est obligatoire.', 'Saisir la date.');
  if (!_vrai(o['lieu'])) return const RefusRh2('HYGIENE_LIEU_REQUIS', 'Le lieu est obligatoire (chambre, salle, circuit, point de collecte).', 'Saisir le lieu.');
  if (o['type'] == 'incident') {
    if (!_vrai(o['description'])) return const RefusRh2('HYGIENE_INCIDENT_DESCRIPTION', 'Un incident se décrit.', 'Décrire l’incident.');
    return null;
  }
  if (rh2PointsControle(o['points']).isEmpty) {
    return const RefusRh2('HYGIENE_POINTS_REQUIS', 'Une opération porte sa liste de contrôle : les points à exécuter se saisissent, le logiciel n’en invente aucun.', 'Saisir au moins un point, une ligne par point.');
  }
  return null;
}

/// COCHER un point : horodaté et signé, jamais décoché ni recoché (une exécution ne se réécrit pas). Rend la liste des exécutions mise à jour et l'état de l'opération.
({RefusRh2? refus, List<Map<String, Object?>> executions, String etat}) rh2CocherPoint(FicheRh2 o, String point, {required String auteur, required String instant}) {
  final points = rh2PointsControle(o['points']);
  final faites = [for (final x in (o['executions'] as List? ?? const [])) (x as Map).cast<String, Object?>()];
  ({RefusRh2? refus, List<Map<String, Object?>> executions, String etat}) non(String c, String m, String g) => (refus: RefusRh2(c, m, g), executions: faites, etat: _t(o['etat']));
  if (_t(auteur).isEmpty) return non('HYGIENE_AUTEUR_REQUIS', 'Aucune action n’est anonyme.', 'Ouvrir une session nominative.');
  if (!points.contains(point)) return non('HYGIENE_POINT_INCONNU', 'Ce point ne figure pas sur la liste de contrôle de l’opération.', 'Choisir un point de la liste.');
  if (faites.any((x) => x['point'] == point)) return non('HYGIENE_POINT_DEJA_FAIT', 'Ce point est déjà exécuté : une exécution horodatée ne se réécrit pas.', 'Rien à faire.');
  final l = [...faites, <String, Object?>{'point': point, 'par': _t(auteur), 'le': instant}];
  return (refus: null, executions: l, etat: l.length >= points.length ? 'faite' : 'en_cours');
}

/// (exécutés, total) d'une opération ; un incident n'a pas de liste.
({int faits, int total}) rh2AvancementHygiene(FicheRh2 o) => (faits: (o['executions'] as List? ?? const []).length, total: rh2PointsControle(o['points']).length);

// ---------------------------------------------------------------------------------------------------------------------
// CLÔTURER LE DÉPART D'UN AGENT : date, motif, auteur ; cascade nommée. Rien n'est supprimé (RG-14), les dossiers restent.
// ---------------------------------------------------------------------------------------------------------------------

/// Le plan de la cascade : ce que le poste écrit, collection par collection. Les droits M10 de l'agent et de sa famille sont clos PAR LA FONCTION M10 (jamais ici).
class Rh2PlanDepart {
  const Rh2PlanDepart({required this.agent, required this.contrats, required this.comptes, required this.badges, required this.date, required this.motif});
  final FicheRh2 agent;
  final List<({Object? id, FicheRh2 patch})> contrats, comptes, badges;
  final String date, motif;
}

({RefusRh2? refus, Rh2PlanDepart? plan}) rh2PlanCloturerDepart({
  required FicheRh2 agent,
  required Object? date,
  required Object? motif,
  required String auteur,
  required String instant,
  required Iterable<FicheRh2> contrats,
  required Iterable<FicheRh2> utilisateurs,
  required Iterable<FicheRh2> badges,
}) {
  ({RefusRh2? refus, Rh2PlanDepart? plan}) non(String c, String m, String g) => (refus: RefusRh2(c, m, g), plan: null);
  if (_vrai(agent['departClotureLe'])) {
    return non('DEPART_DEJA_CLOS', 'Le départ de cet agent est déjà clôturé (sortie du ${rh2Jour(agent['dateSortie'])}).', 'Rien à faire.');
  }
  final j = rh2Jour(date);
  if (j.isEmpty) return non('DEPART_DATE_REQUISE', 'La clôture du départ porte la date de sortie.', 'Saisir la date de sortie.');
  if (!_vrai(motif)) return non('DEPART_MOTIF_REQUIS', 'La clôture du départ porte son motif.', 'Saisir le motif du départ.');
  if (_t(auteur).isEmpty) return non('DEPART_AUTEUR_REQUIS', 'Aucune action n’est anonyme : la clôture porte son auteur.', 'Ouvrir une session nominative.');
  final embauche = rh2Jour(agent['dateEmbauche']);
  if (embauche.isNotEmpty && j.compareTo(embauche) < 0) return non('DEPART_AVANT_EMBAUCHE', 'La date de sortie ($j) précède la date d’embauche ($embauche).', 'Corriger la date de sortie.');
  final id = agent['id'];
  final m = _t(motif);
  return (
    refus: null,
    plan: Rh2PlanDepart(
      date: j,
      motif: m,
      agent: {'dateSortie': j, 'motifSortie': m, 'departClotureLe': instant, 'departCloturePar': _t(auteur), 'statutEmploi': 'sorti'},
      contrats: [
        for (final c in contrats)
          if (!_archive(c) && c['employeId'] == id && c['statutContrat'] != 'resilie' && (rh2Jour(c['dateFin']).isEmpty || rh2Jour(c['dateFin']).compareTo(j) > 0))
            (id: c['id'], patch: <String, Object?>{'statutContrat': 'resilie', 'resilieLe': j, 'resiliationMotif': 'Départ de l’agent : $m', 'resiliePar': _t(auteur)})
      ],
      comptes: [
        for (final u in utilisateurs)
          if (!_archive(u) && u['employeId'] == id && u['actif'] != false)
            (id: u['id'], patch: <String, Object?>{'actif': false, 'suspenduLe': j, 'suspensionMotif': 'Départ de l’agent : $m', 'suspenduPar': _t(auteur)})
      ],
      badges: [
        for (final b in badges)
          if (!_archive(b) && b['personnelId'] == id && b['etat'] != 'retire' && b['etat'] != 'perdu')
            (id: b['id'], patch: <String, Object?>{'etat': 'retire', 'retireLe': j, 'motifRetrait': 'Départ de l’agent', 'retirePar': _t(auteur)})
      ],
    )
  );
}

// ---------------------------------------------------------------------------------------------------------------------
// CONTRATS : statut calculé, renouvellement, résiliation, avenants (collection `avenantsContrat`).
// ---------------------------------------------------------------------------------------------------------------------

const String rh2ColAvenants = 'avenantsContrat';

const rh2StatutsContrat = <Rh2Choix>[
  Rh2Choix('en_cours', 'En cours', 'success'),
  Rh2Choix('essai', 'Période d’essai', 'info'),
  Rh2Choix('a_echeance', 'À échéance', 'warning'),
  Rh2Choix('expire', 'Expiré', 'danger'),
  Rh2Choix('resilie', 'Résilié', 'neutral'),
];

/// Les deux horizons d'échéance des contrats (demande de la Direction du 06/12/2026) : des PARAMÈTRES datés de la clinique. L'écran lit leur valeur en vigueur ; les
/// valeurs de départ sont celles des définitions (`definitions.dart`), jamais un nombre écrit ici.
const String rh2CleEcheanceProche = 'rh.contratEcheanceProcheJours';
const String rh2CleEcheance = 'rh.contratEcheanceJours';

/// La fin de la période d'essai : la date `finEssai` si elle est saisie, sinon la date de début plus la durée LUE du contrat (« 3 mois ») ; `null` si rien ne la donne.
String? rh2FinEssai(FicheRh2 c) {
  final saisie = rh2Jour(c['finEssai']);
  if (saisie.isNotEmpty) return saisie;
  final d = _date(c['dateDebut']);
  final m = RegExp(r'^(\d+)\s*mois$').firstMatch(_t(c['essai']).toLowerCase());
  if (d == null || m == null) return null;
  return rh2Jour(DateTime.utc(d.year, d.month + int.parse(m.group(1)!), d.day));
}

/// LE STATUT d'un contrat à la date : résilié (écrit) > expiré (fin passée) > à échéance (fin dans l'horizon) > essai (avant la fin d'essai) > en cours.
String rh2StatutContrat(FicheRh2 c, {required String aujourdhui, required int horizonJours}) {
  if (c['statutContrat'] == 'resilie') return 'resilie';
  final fin = rh2Jour(c['dateFin']);
  if (fin.isNotEmpty) {
    if (fin.compareTo(aujourdhui) < 0) return 'expire';
    final jours = _date(fin)!.difference(_date(aujourdhui)!).inDays;
    if (jours <= horizonJours) return 'a_echeance';
  }
  final essai = rh2FinEssai(c);
  if (essai != null && aujourdhui.compareTo(essai) <= 0) return 'essai';
  return 'en_cours';
}

/// Les contrats NON résiliés dont la fin tombe dans [jours] jours (échéance d'aujourd'hui comprise, expirés exclus).
List<FicheRh2> rh2ContratsAEcheance(Iterable<FicheRh2> contrats, {required String aujourdhui, required int jours}) {
  final auj = _date(aujourdhui);
  if (auj == null) return const [];
  return [
    for (final c in contrats)
      if (!_archive(c) && c['statutContrat'] != 'resilie' && _date(c['dateFin']) != null)
        if (_date(c['dateFin'])!.difference(auj).inDays >= 0 && _date(c['dateFin'])!.difference(auj).inDays <= jours) c
  ];
}

({RefusRh2? refus, FicheRh2 patch}) rh2ResilierContrat(FicheRh2 c, {required Object? date, required Object? motif, required String auteur}) {
  ({RefusRh2? refus, FicheRh2 patch}) non(String code, String m, String g) => (refus: RefusRh2(code, m, g), patch: const {});
  if (c['statutContrat'] == 'resilie') return non('CONTRAT_DEJA_RESILIE', 'Ce contrat est déjà résilié depuis le ${rh2Jour(c['resilieLe'])}.', 'Rien à faire.');
  final j = rh2Jour(date);
  if (j.isEmpty) return non('CONTRAT_RESILIATION_DATE', 'La résiliation porte sa date d’effet.', 'Saisir la date d’effet.');
  if (!_vrai(motif)) return non('CONTRAT_RESILIATION_MOTIF', 'La résiliation porte son motif.', 'Saisir le motif de la résiliation.');
  if (_t(auteur).isEmpty) return non('CONTRAT_AUTEUR_REQUIS', 'Aucune action n’est anonyme.', 'Ouvrir une session nominative.');
  final debut = rh2Jour(c['dateDebut']);
  if (debut.isNotEmpty && j.compareTo(debut) < 0) return non('CONTRAT_RESILIATION_AVANT_DEBUT', 'La résiliation ($j) précède le début du contrat ($debut).', 'Corriger la date.');
  return (refus: null, patch: {'statutContrat': 'resilie', 'resilieLe': j, 'resiliationMotif': _t(motif), 'resiliePar': _t(auteur)});
}

/// RENOUVELER : un contrat à durée déterminée reçoit une nouvelle fin, postérieure à l'ancienne ; l'ancienne fin reste dans l'historique des renouvellements.
({RefusRh2? refus, FicheRh2 patch}) rh2RenouvelerContrat(FicheRh2 c, {required Object? nouvelleFin, required String auteur, required String instant}) {
  ({RefusRh2? refus, FicheRh2 patch}) non(String code, String m, String g) => (refus: RefusRh2(code, m, g), patch: const {});
  if (c['statutContrat'] == 'resilie') return non('CONTRAT_RESILIE', 'Un contrat résilié ne se renouvelle pas.', 'Établir un nouveau contrat.');
  final fin = rh2Jour(c['dateFin']);
  if (fin.isEmpty) return non('CONTRAT_SANS_TERME', 'Ce contrat n’a pas de terme : il ne se renouvelle pas.', 'Passer par un avenant.');
  final n = rh2Jour(nouvelleFin);
  if (n.isEmpty) return non('CONTRAT_NOUVELLE_FIN_REQUISE', 'Le renouvellement porte la nouvelle date de fin.', 'Saisir la nouvelle date de fin.');
  if (n.compareTo(fin) <= 0) return non('CONTRAT_NOUVELLE_FIN_ANTERIEURE', 'La nouvelle fin ($n) doit être postérieure à la fin actuelle ($fin).', 'Corriger la date.');
  if (_t(auteur).isEmpty) return non('CONTRAT_AUTEUR_REQUIS', 'Aucune action n’est anonyme.', 'Ouvrir une session nominative.');
  final hist = [for (final x in (c['renouvellements'] as List? ?? const [])) x, <String, Object?>{'ancienneFin': fin, 'nouvelleFin': n, 'par': _t(auteur), 'le': instant}];
  return (refus: null, patch: {'dateFin': n, 'renouvellements': hist});
}

RefusRh2? rh2ControlerAvenant(FicheRh2 a, {required FicheRh2? contrat}) {
  if (contrat == null) return const RefusRh2('AVENANT_CONTRAT_REQUIS', 'Un avenant se rattache à un contrat.', 'Choisir le contrat.');
  if (contrat['statutContrat'] == 'resilie') return const RefusRh2('AVENANT_CONTRAT_RESILIE', 'Un contrat résilié ne reçoit plus d’avenant.', 'Établir un nouveau contrat.');
  if (!_vrai(a['objet'])) return const RefusRh2('AVENANT_OBJET_REQUIS', 'Un avenant porte son objet (ce qu’il modifie).', 'Saisir l’objet de l’avenant.');
  final j = rh2Jour(a['dateEffet']);
  if (j.isEmpty) return const RefusRh2('AVENANT_DATE_REQUISE', 'Un avenant porte sa date d’effet.', 'Saisir la date d’effet.');
  final debut = rh2Jour(contrat['dateDebut']);
  if (debut.isNotEmpty && j.compareTo(debut) < 0) return const RefusRh2('AVENANT_AVANT_CONTRAT', 'La date d’effet précède le début du contrat.', 'Corriger la date d’effet.');
  return null;
}

// ---------------------------------------------------------------------------------------------------------------------
// CONGÉS : compteurs acquis / pris / restants par agent et par type ; règle d'acquisition PARAMÉTRÉE (collection `droitsConges`).
// ---------------------------------------------------------------------------------------------------------------------

const String rh2ColDroitsConges = 'droitsConges';

class Rh2CompteurConge {
  const Rh2CompteurConge(this.nature, this.acquis, this.pris, this.enAttente);
  final String nature;

  /// `null` : aucune règle d'acquisition n'est renseignée pour ce type — « à renseigner », jamais zéro.
  final double? acquis;
  final double pris, enAttente;
  double? get restants => acquis == null ? null : acquis! - pris;
}

RefusRh2? rh2ControlerDroitConge(FicheRh2 d, {Iterable<FicheRh2> existants = const []}) {
  if (!_vrai(d['nature'])) return const RefusRh2('DROIT_CONGE_NATURE', 'La règle d’acquisition vise un type de congé.', 'Choisir le type de congé.');
  final j = _nombre(d['joursParAn']);
  if (!_vrai(d['joursParAn']) || j <= 0) return const RefusRh2('DROIT_CONGE_JOURS', 'Le nombre de jours acquis par an se saisit : aucun nombre n’est proposé.', 'Saisir le nombre de jours par an.');
  for (final e in existants) {
    if (!_archive(e) && e['id'] != d['id'] && _t(e['nature']) == _t(d['nature'])) {
      return RefusRh2('DROIT_CONGE_DOUBLON', 'Une règle d’acquisition existe déjà pour « ${_t(d['nature'])} ».', 'Modifier la règle existante.');
    }
  }
  return null;
}

/// Les jours acquis sur l'année pour une règle : le nombre annuel, au prorata des MOIS ENTAMÉS depuis l'embauche si la règle le demande et que l'embauche tombe dans l'année.
double rh2JoursAcquis(FicheRh2 regle, {required int annee, Object? dateEmbauche}) {
  final j = _nombre(regle['joursParAn']);
  final e = _date(dateEmbauche);
  if (regle['prorata'] != true || e == null || e.year < annee) return j;
  if (e.year > annee) return 0;
  final mois = 12 - e.month + 1;
  return (j * mois / 12 * 100).round() / 100;
}

/// Les compteurs d'un agent pour [annee] : un par type de congé rencontré (règles et congés de l'agent), triés par libellé. « Pris » = congés VALIDÉS dont le début tombe dans
/// l'année ; « en attente » = demandes non tranchées. Un type sans règle a `acquis == null`.
List<Rh2CompteurConge> rh2CompteursConges({required Object? employeId, required Iterable<FicheRh2> conges, required Iterable<FicheRh2> droits, required int annee, Object? dateEmbauche}) {
  final regles = <String, FicheRh2>{
    for (final d in droits)
      if (!_archive(d) && _vrai(d['nature'])) _t(d['nature']): d
  };
  final pris = <String, double>{}, attente = <String, double>{};
  for (final c in conges) {
    if (_archive(c) || c['employeId'] != employeId || !rh2Jour(c['dateDebut']).startsWith('$annee-')) continue;
    final n = _t(c['nature']);
    if (c['statutConge'] == 'valide') pris[n] = (pris[n] ?? 0) + _nombre(c['duree']);
    if (c['statutConge'] == 'en_attente') attente[n] = (attente[n] ?? 0) + _nombre(c['duree']);
  }
  final natures = {...regles.keys, ...pris.keys, ...attente.keys}.toList()..sort();
  return [
    for (final n in natures)
      Rh2CompteurConge(n, regles[n] == null ? null : rh2JoursAcquis(regles[n]!, annee: annee, dateEmbauche: dateEmbauche), pris[n] ?? 0, attente[n] ?? 0)
  ];
}

/// LE CONGÉ VALIDÉ qui couvre [date] pour cet agent (bornes comprises), ou `null` : le planning s'en sert pour bloquer ou alerter.
FicheRh2? rh2CongeValideCouvrant(Object? employeId, Object? date, Iterable<FicheRh2> conges) {
  final j = rh2Jour(date);
  if (j.isEmpty) return null;
  for (final c in conges) {
    if (_archive(c) || c['employeId'] != employeId || c['statutConge'] != 'valide') continue;
    final d = rh2Jour(c['dateDebut']), f = rh2Jour(c['dateFin']);
    if (d.isNotEmpty && d.compareTo(j) <= 0 && (f.isEmpty ? d : f).compareTo(j) >= 0) return c;
  }
  return null;
}

/// Le refus d'une vacation de TRAVAIL posée sur un congé validé (les types sans heures — repos, congé, absence — ne sont pas concernés).
RefusRh2? rh2RefusVacationSurConge({required Object? employeId, required Object? date, required bool vacationDeTravail, required Iterable<FicheRh2> conges}) {
  if (!vacationDeTravail) return null;
  final c = rh2CongeValideCouvrant(employeId, date, conges);
  if (c == null) return null;
  return RefusRh2('PLANNING_CONGE_VALIDE', 'Cet agent est en congé validé (${_t(c['nature'])}, du ${rh2Jour(c['dateDebut'])} au ${rh2Jour(c['dateFin'])}) : aucune vacation de travail ne s’y pose.',
      'Choisir un autre agent ou une autre date, ou faire modifier le congé.');
}

// ---------------------------------------------------------------------------------------------------------------------
// TYPE DE JOUR : semaine, week-end, férié (référentiel daté `joursFeries`, graine VIDE).
// ---------------------------------------------------------------------------------------------------------------------

const String rh2ColJoursFeries = 'joursFeries';

RefusRh2? rh2ControlerJourFerie(FicheRh2 f, {Iterable<FicheRh2> existants = const []}) {
  final j = rh2Jour(f['date']);
  if (j.isEmpty) return const RefusRh2('FERIE_DATE_REQUISE', 'Un jour férié porte sa date.', 'Saisir la date.');
  if (!_vrai(f['libelle'])) return const RefusRh2('FERIE_LIBELLE_REQUIS', 'Un jour férié porte son libellé.', 'Saisir le libellé.');
  for (final e in existants) {
    if (!_archive(e) && e['id'] != f['id'] && rh2Jour(e['date']) == j) return RefusRh2('FERIE_DOUBLON', 'Le $j est déjà au référentiel des jours fériés.', 'Modifier la fiche existante.');
  }
  return null;
}

/// `ferie` (au référentiel) > `weekend` (samedi, dimanche) > `semaine` ; vide si la date est illisible.
String rh2TypeJour(Object? date, Iterable<FicheRh2> joursFeries) {
  final d = _date(date);
  if (d == null) return '';
  final j = rh2Jour(d);
  for (final f in joursFeries) {
    if (!_archive(f) && rh2Jour(f['date']) == j) return 'ferie';
  }
  return d.weekday >= DateTime.saturday ? 'weekend' : 'semaine';
}

/// La répartition de vacations (gardes) par type de jour.
({int semaine, int weekend, int ferie}) rh2RepartitionParJour(Iterable<FicheRh2> vacations, Iterable<FicheRh2> joursFeries) {
  var s = 0, w = 0, f = 0;
  for (final v in vacations) {
    switch (rh2TypeJour(v['date'], joursFeries)) {
      case 'semaine':
        s++;
      case 'weekend':
        w++;
      case 'ferie':
        f++;
    }
  }
  return (semaine: s, weekend: w, ferie: f);
}

// ---------------------------------------------------------------------------------------------------------------------
// BADGE : QR SIGNÉ. Le jeton dérive d'une clé du poste (HMAC-SHA-256) ; le seul matricule ne suffit plus à fabriquer un badge.
// ---------------------------------------------------------------------------------------------------------------------

const String rh2MarqueSignature = '|SIG:';

/// Longueur du jeton porté par le QR, en caractères hexadécimaux (le QR du poste s'arrête à 106 octets).
const int rh2LongueurJeton = 16;

List<int> _hex(String h) => [for (var i = 0; i + 1 < h.length; i += 2) int.parse(h.substring(i, i + 2), radix: 16)];

/// HMAC-SHA-256 (RFC 2104), en hexadécimal.
String rh2HmacSha256(List<int> cle, List<int> message) {
  var k = cle.length > 64 ? _hex(docSha256(cle)) : [...cle];
  k = [...k, for (var i = k.length; i < 64; i++) 0];
  final interne = docSha256([for (final b in k) b ^ 0x36, ...message]);
  return docSha256([for (final b in k) b ^ 0x5c, ..._hex(interne)]);
}

/// Le jeton de vérification d'une charge de badge (la charge NON signée : sigle, matricule, numéro de série).
String rh2JetonBadge(String cle, String charge) => rh2HmacSha256(utf8.encode(cle), utf8.encode(charge)).substring(0, rh2LongueurJeton);

/// La charge du QR signée : `<charge>|SIG:<jeton>`.
String rh2SignerQr(String cle, String charge) => '$charge$rh2MarqueSignature${rh2JetonBadge(cle, charge)}';

/// Sépare la charge et son jeton ; `jeton == null` : charge non signée (badge d'avant la signature, ou numéro saisi à la main).
({String charge, String? jeton}) rh2LireQrSigne(Object? texte) {
  final t = _t(texte);
  final i = t.lastIndexOf(rh2MarqueSignature);
  if (i < 0) return (charge: t, jeton: null);
  return (charge: t.substring(0, i), jeton: t.substring(i + rh2MarqueSignature.length).trim());
}

/// Le verdict de la signature : `valide`, `absente` (badge à rééditer : il ne prouve rien par lui-même) ou `invalide` (refus `BADGE_SIGNATURE_INVALIDE`).
({String verdict, RefusRh2? refus}) rh2VerifierSignature(String cle, Object? texte) {
  final l = rh2LireQrSigne(texte);
  if (l.jeton == null) return (verdict: 'absente', refus: null);
  if (l.jeton == rh2JetonBadge(cle, l.charge)) return (verdict: 'valide', refus: null);
  return (
    verdict: 'invalide',
    refus: const RefusRh2('BADGE_SIGNATURE_INVALIDE', 'Le jeton de ce badge ne correspond pas à la clé de vérification du poste : badge falsifié, ou émis sous une autre clé.',
        'Retenir le badge et prévenir la Direction ; vérifier l’agent par son numéro de série.')
  );
}

// ---------------------------------------------------------------------------------------------------------------------
// TABLEAU DE BORD RH, PRÉSENCES, PERMANENCES
// ---------------------------------------------------------------------------------------------------------------------

/// Effectif par sexe ; « Non renseigné » pour une fiche sans sexe (jamais rangée d'office).
Map<String, int> rh2RepartitionSexe(Iterable<FicheRh2> personnel) {
  final m = <String, int>{};
  for (final p in personnel) {
    if (_archive(p)) continue;
    final k = switch (rh2SexeLu(p['sexe'])) { 'M' => 'Hommes', 'F' => 'Femmes', _ => 'Non renseigné' };
    m[k] = (m[k] ?? 0) + 1;
  }
  return m;
}

/// L'ABSENTÉISME du mois « AAAA-MM » : absences / pointages du mois, en pourcentage ; `null` (« non calculable ») sans aucun pointage.
({int absences, int pointages, double? taux}) rh2Absenteisme(Iterable<FicheRh2> presences, String mois) {
  var a = 0, n = 0;
  for (final p in presences) {
    if (_archive(p) || !rh2Jour(p['date']).startsWith('$mois-')) continue;
    n++;
    if (p['etat'] == 'absent') a++;
  }
  return (absences: a, pointages: n, taux: n == 0 ? null : (a / n * 1000).round() / 10);
}

/// Gardes PLANIFIÉES du mois contre gardes RÉALISÉES : une garde est réalisée quand l'agent a un pointage non « absent » ce jour-là. [estGarde] désigne les types comptés.
({int planifiees, int realisees}) rh2GardesPlanifieesRealisees(Iterable<FicheRh2> planning, Iterable<FicheRh2> presences, String mois, {required bool Function(Object? type) estGarde}) {
  final presents = <String>{
    for (final p in presences)
      if (!_archive(p) && p['etat'] != 'absent') '${p['employeId']}|${rh2Jour(p['date'])}'
  };
  var pl = 0, re = 0;
  for (final v in planning) {
    if (_archive(v) || !rh2Jour(v['date']).startsWith('$mois-') || !estGarde(v['type'])) continue;
    pl++;
    if (presents.contains('${v['employeId']}|${rh2Jour(v['date'])}')) re++;
  }
  return (planifiees: pl, realisees: re);
}

/// Les heures RÉALISÉES d'un pointage (« HH:MM » d'arrivée et de départ ; un départ qui ne dépasse pas l'arrivée passe au lendemain) ; `null` si l'un des deux manque.
double? rh2HeuresRealisees(FicheRh2 presence) {
  int? mn(Object? v) {
    final m = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(_t(v));
    return m == null ? null : int.parse(m.group(1)!) * 60 + int.parse(m.group(2)!);
  }

  final a = mn(presence['heureArrivee']), d = mn(presence['heureDepart']);
  if (a == null || d == null) return null;
  return (d > a ? d - a : d - a + 1440) / 60;
}

/// Heures PRÉVUES (durée des vacations du planning) contre heures RÉALISÉES (pointages complets) pour le mois ; [dureeType] donne la durée d'un type de vacation.
({double prevues, double realisees, int pointagesIncomplets}) rh2HeuresPrevuesRealisees(Iterable<FicheRh2> planning, Iterable<FicheRh2> presences, String mois,
    {required double Function(Object? type) dureeType, Object? employeId}) {
  double pv = 0, re = 0;
  var inc = 0;
  for (final v in planning) {
    if (_archive(v) || !rh2Jour(v['date']).startsWith('$mois-') || (employeId != null && v['employeId'] != employeId)) continue;
    pv += dureeType(v['type']);
  }
  for (final p in presences) {
    if (_archive(p) || !rh2Jour(p['date']).startsWith('$mois-') || (employeId != null && p['employeId'] != employeId) || p['etat'] == 'absent') continue;
    final h = rh2HeuresRealisees(p);
    if (h == null) {
      inc++;
    } else {
      re += h;
    }
  }
  return (prevues: pv, realisees: re, pointagesIncomplets: inc);
}

/// Les états d'une PERMANENCE : planifiée, effectuée (pointage non absent le jour), remplacée (la vacation porte un remplaçant).
const rh2EtatsPermanence = <Rh2Choix>[Rh2Choix('planifiee', 'Planifiée', 'info'), Rh2Choix('effectuee', 'Effectuée', 'success'), Rh2Choix('remplacee', 'Remplacée', 'warning')];

String rh2EtatPermanence(FicheRh2 vacation, Iterable<FicheRh2> presences) {
  if (_vrai(vacation['remplacePar']) || _vrai(vacation['remplacantId'])) return 'remplacee';
  final j = rh2Jour(vacation['date']);
  for (final p in presences) {
    if (!_archive(p) && p['employeId'] == vacation['employeId'] && rh2Jour(p['date']) == j && p['etat'] != 'absent') return 'effectuee';
  }
  return 'planifiee';
}

/// Les motifs d'absence justifiée ajoutés au registre des présences (Direction, 06/12/2026).
const rh2MotifsAbsence = <Rh2Choix>[Rh2Choix('permission', 'Permission', 'info'), Rh2Choix('arret_maladie', 'Arrêt maladie', 'warning')];

RefusRh2? rh2ControlerAbsenceJustifiee(FicheRh2 p) {
  if (!_vrai(p['employeId'])) return const RefusRh2('ABSENCE_AGENT_REQUIS', 'L’absence concerne un agent.', 'Choisir l’agent.');
  if (rh2Jour(p['date']).isEmpty) return const RefusRh2('ABSENCE_DATE_REQUISE', 'La date de l’absence est obligatoire.', 'Saisir la date.');
  if (!rh2MotifsAbsence.any((m) => m.id == p['motifAbsence'])) return const RefusRh2('ABSENCE_MOTIF_REQUIS', 'Le motif est obligatoire : permission ou arrêt maladie.', 'Choisir le motif.');
  if (p['motifAbsence'] == 'arret_maladie' && !_vrai(p['justificatif'])) {
    return const RefusRh2('ABSENCE_JUSTIFICATIF_REQUIS', 'Un arrêt maladie porte la référence de son justificatif.', 'Saisir la référence du certificat.');
  }
  return null;
}

/// La charge portée par le QR d'un badge : la charge nue suivie du jeton ENREGISTRÉ sur le badge à son émission, si le tout tient dans [octetsMax] ; sinon la charge nue
/// (badge d'avant la signature, ou charge trop longue : la vérification le dira « sans jeton »).
String rh2ChargeBadge(String chargeNue, Object? jeton, {required int octetsMax}) {
  if (!_vrai(jeton)) return chargeNue;
  final signee = '$chargeNue$rh2MarqueSignature${_t(jeton)}';
  return utf8.encode(signee).length <= octetsMax ? signee : chargeNue;
}

// ---------------------------------------------------------------------------------------------------------------------
// SEXE DES AGENTS : lu, jamais déduit (constat de la Direction du 06/12/2026 : agents semés sans sexe, indicateur « 0 / 0 »).
// ---------------------------------------------------------------------------------------------------------------------

/// La valeur du filtre « Sexe non renseigné ».
const String rh2SexeNonRenseigne = 'non_renseigne';

/// Le sexe LU d'une valeur saisie ou d'une colonne de fichier : `F`, `M`, ou `null` quand la valeur est absente ou n'est pas reconnue. JAMAIS déduit d'un prénom.
String? rh2SexeLu(Object? v) => switch (_t(v).toLowerCase()) {
      'f' || 'féminin' || 'feminin' || 'femme' => 'F',
      'm' || 'masculin' || 'homme' || 'h' => 'M',
      _ => null,
    };

/// L'indicateur « Femmes / Hommes » : « 26 / 18 », suivi de « · N non renseigné(s) » dès qu'une fiche n'a pas de sexe (elle n'est rangée ni d'un côté ni de l'autre).
String rh2FemmesHommes(Iterable<FicheRh2> personnel) {
  var f = 0, h = 0, n = 0;
  for (final p in personnel) {
    switch (rh2SexeLu(p['sexe'])) {
      case 'F':
        f++;
      case 'M':
        h++;
      default:
        n++;
    }
  }
  return '${nombre(f)} / ${nombre(h)}${n > 0 ? ' · ${nombre(n)} non renseigné${n > 1 ? 's' : ''}' : ''}';
}
