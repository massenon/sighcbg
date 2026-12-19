/// M10, LOT 3 du module RH (réponses de la Direction du 24/11/2026) : la REPRISE DU DOSSIER (migration n° 3 du schéma des données), le POSTE AFFICHÉ lu des affectations, l'ORGANIGRAMME
/// des postes par service et les GARDES des trois collections (affectations, lignes de rémunération, grilles salariales).
///
/// Fonctions PURES : elles reçoivent des fiches et rendent des fiches à écrire, une projection ou un motif de refus nommé ; elles n'écrivent rien, ne lisent ni l'horloge ni un nom de rôle.
///
///  * la reprise est NON DESTRUCTIVE (le dossier n'est pas touché), IDEMPOTENTE (un agent qui a déjà une affectation, ou déjà une ligne, n'en reçoit pas d'autre ; l'identifiant de reprise est
///    déterministe : la mère et chaque fileul aboutissent aux mêmes fiches) et n'INVENTE rien : sans date d'embauche, sans poste reconnu à l'organigramme ou sans salaire au dossier, rien n'est
///    créé et le journal le COMPTE ;
///  * le poste affiché d'un agent est LU de ses affectations en cours (le principal d'abord, les autres ensuite) ; sans affectation, le texte du dossier est rendu et marqué comme tel ;
///  * une affectation ne se réécrit jamais (une nouvelle version de sa lignée), une ligne de rémunération ne change que par sa décision (proposée vers validée ou refusée), une version de grille
///    ne se réécrit jamais.
library;

import 'affectation_poste.dart';
import 'remuneration.dart';
import 'grille_salariale.dart' show champsDecisionGrille, decisionGrilleRejetee, decisionGrilleValidee, grilleEstProposition;

/// Les trois collections du lot.
const String colAffectations = 'affectations';
const String colLignesRemuneration = 'lignesRemuneration';
const String colGrillesSalariales = 'grillesSalariales';
const List<String> collectionsRhCarriere = [colAffectations, colLignesRemuneration, colGrillesSalariales];

/// Les préfixes des identifiants créés à l'écran (précédés de l'étiquette du poste : `F1-AFP00003`).
const String prefixeAffectation = 'AFP';
const String prefixeLigneRemuneration = 'REM';
const String prefixeGrilleSalariale = 'GRS';

/// Le motif d'une affectation reprise du dossier, et l'auteur (et valideur) des fiches de reprise.
const String motifRepriseDossier = 'reprise du dossier';
const String motifRemReprise = 'reprise';
const String auteurReprise = 'reprise';

/// La clé du réglage daté qui rend bloquant l'effectif cible atteint (défaut : non).
const String cleRhEffectifCibleBloquant = 'rh.effectifCibleBloquant';

/// Les identifiants DÉTERMINISTES des fiches de reprise d'un agent.
/// Ce ne sont pas des références de pièce (aucune numérotation) : l'identité technique de la fiche reprise, la même sur chaque poste.
String idRepriseAffectation(String agentId) => [prefixeAffectation, 'reprise', agentId].join('-');
String idRepriseRemuneration(String agentId) => [prefixeLigneRemuneration, 'reprise', agentId].join('-');

String _iso(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

DateTime? _date(Object? v) {
  final t = '${v ?? ''}'.trim();
  if (t.length < 10) return null;
  final d = DateTime.tryParse(t.substring(0, 10));
  if (d == null || _iso(d) != t.substring(0, 10)) return null;
  return DateTime.utc(d.year, d.month, d.day);
}

num? _num(Object? v) => v is num ? v : (v is String ? num.tryParse(v.trim().replaceAll(' ', '').replaceAll(',', '.')) : null);

const Map<String, String> _accents = {
  'à': 'a', 'â': 'a', 'ä': 'a', 'á': 'a', 'ç': 'c', 'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e', 'î': 'i', 'ï': 'i', 'í': 'i', 'ô': 'o', 'ö': 'o', 'ó': 'o', 'ù': 'u', 'û': 'u', 'ü': 'u', 'ú': 'u', 'ÿ': 'y', 'œ': 'oe', 'æ': 'ae',
};

/// Un intitulé comparable : minuscules, sans accents, ponctuation et espaces réduits à un espace.
String normaliserIntitule(Object? v) {
  final b = StringBuffer();
  for (final r in '${v ?? ''}'.toLowerCase().runes) {
    final ch = String.fromCharCode(r);
    b.write(_accents[ch] ?? ch);
  }
  return b.toString().replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();
}

bool _archivee(Map<String, Object?> f) => f['statut'] == 'archive';

/// L'intitulé d'un poste de l'organigramme (champ `poste` de la configuration, `intitule` à défaut).
String intitulePoste(Map<String, Object?> p) => '${p['poste'] ?? p['intitule'] ?? p['code'] ?? p['id'] ?? ''}';

/// Le poste de l'organigramme tel que la RH le lit (effectif cible : champ `effectif`, 1 à défaut).
PosteRh posteRhDepuisFiche(Map<String, Object?> p) => PosteRh(
    id: '${p['id']}',
    intitule: intitulePoste(p),
    fonction: p['fonction'] == null ? null : '${p['fonction']}',
    effectifCible: (_num(p['effectif'] ?? p['effectifCible']))?.toInt() ?? 1,
    archive: _archivee(p));

/// UNE CORRESPONDANCE EXPLICITE entre l'intitulé du dossier d'un agent du JEU DE DÉMONSTRATION et son poste à l'organigramme (24/11/2026, Direction : « il faut corriger ces limites »).
/// L'intitulé du dossier (« Comptable ») ne se lit pas tel quel à l'organigramme (« Responsable Comptable » ou « Facturation Caisse » : deux comptables, deux postes) : la table est POSÉE ICI,
/// documentée, et non devinée à la volée. Elle ne s'applique qu'à un agent marqué `fictif`, dont l'identifiant ET l'intitulé du dossier sont ceux de la table ; [poste] se lit comme le code
/// du poste à l'organigramme, ou, à défaut de code, comme son intitulé. Tout autre agent (vrai magasin) garde la règle prudente de [posteCorrespondant] : poste non reconnu, rien n'est créé.
class CorrespondancePosteDossier {
  const CorrespondancePosteDossier(this.agentId, this.intituleDossier, this.poste);
  final String agentId, intituleDossier, poste;
}

const List<CorrespondancePosteDossier> correspondancesPosteDossierJeu = [
  CorrespondancePosteDossier('m-001', 'Directeur Général', 'DG/ MC'),
  CorrespondancePosteDossier('m-002', 'Comptable', 'Responsable Comptable'),
  CorrespondancePosteDossier('m-003', 'Responsable des ressources humaines', 'CARH'),
  CorrespondancePosteDossier('m-004', 'Médecin', 'MG'),
  CorrespondancePosteDossier('m-005', 'Infirmier', 'RSI'),
  CorrespondancePosteDossier('m-006', 'Direction', 'Assistant de Direction'),
  CorrespondancePosteDossier('m-007', 'Comptable', 'FC'),
  CorrespondancePosteDossier('m-008', 'Responsable des ressources humaines', 'CARH'),
];

/// Les agents actifs SANS affectation en cours (leur nom, pour la liste « à affecter à la main » de l'écran de migration ; jamais écrite au journal).
List<String> agentsSansAffectation({required Iterable<Map<String, Object?>> personnel, required Iterable<Map<String, Object?>> affectations}) {
  final affectes = {for (final a in affectations) if (!_archivee(a)) '${a['agentId'] ?? ''}'};
  return [
    for (final e in personnel)
      if (!_archivee(e) && '${e['id'] ?? ''}'.isNotEmpty && !affectes.contains('${e['id']}'))
        '${e['nomComplet'] ?? '${e['nom'] ?? ''} ${e['prenom'] ?? ''}'}'.trim()
  ];
}

/// LE POSTE DE L'ORGANIGRAMME qui correspond au dossier d'un agent : d'abord la table explicite du jeu ([correspondancesPosteDossierJeu], agent fictif seulement), puis l'intitulé identique (sans casse ni accents), puis le poste dont l'agent est le titulaire nommé à l'organigramme,
/// puis le SEUL poste dont l'intitulé commence par celui du dossier. Aucun ou plusieurs candidats : `null` (on ne devine pas).
Map<String, Object?>? posteCorrespondant(Map<String, Object?> agent, Iterable<Map<String, Object?>> postes) {
  final actifs = [for (final p in postes) if (!_archivee(p)) p];
  final texte = normaliserIntitule(agent['poste']);
  if (agent['fictif'] == true) {
    for (final c in correspondancesPosteDossierJeu) {
      if (c.agentId != '${agent['id']}' || normaliserIntitule(c.intituleDossier) != texte) continue;
      final cle = normaliserIntitule(c.poste);
      final vus = [for (final p in actifs) if (normaliserIntitule(p['code']) == cle || normaliserIntitule(intitulePoste(p)) == cle) p];
      if (vus.length == 1) return vus.first;
    }
  }
  final nom = normaliserIntitule(agent['nomComplet'] ?? '${agent['nom'] ?? ''} ${agent['prenom'] ?? ''}');
  if (texte.isNotEmpty) {
    final exacts = [for (final p in actifs) if (normaliserIntitule(intitulePoste(p)) == texte) p];
    if (exacts.length == 1) return exacts.first;
  }
  if (nom.isNotEmpty) {
    final titulaire = [for (final p in actifs) if (normaliserIntitule(p['titulaire']) == nom) p];
    if (titulaire.length == 1) return titulaire.first;
  }
  if (texte.isNotEmpty) {
    final debut = [for (final p in actifs) if (normaliserIntitule(intitulePoste(p)).startsWith('$texte ')) p];
    if (debut.length == 1) return debut.first;
  }
  return null;
}

/// Ce que la reprise des affectations a fait : les fiches à AJOUTER et des COMPTES (jamais de nom).
class RepriseAffectations {
  RepriseAffectations(this.fiches, {required this.reprises, required this.dejaAffectes, required this.sansPoste, required this.sansCorrespondance, required this.sansDateEmbauche, required this.archives});
  final List<Map<String, Object?>> fiches;
  final int reprises, dejaAffectes, sansPoste, sansCorrespondance, sansDateEmbauche, archives;
  Map<String, Object?> get detail => {
        'affectationsReprises': reprises,
        'agentsDejaAffectes': dejaAffectes,
        'agentsSansPoste': sansPoste,
        'postesSansCorrespondance': sansCorrespondance,
        'affectationsSansDateEmbauche': sansDateEmbauche,
        'agentsArchivesIgnores': archives,
      };
}

Map<String, Object?> _sansNuls(Map<String, Object?> f) => {for (final e in f.entries) if (e.value != null) e.key: e.value};

/// REPRISE DES AFFECTATIONS (migration n° 3) : pour chaque agent ACTIF sans aucune affectation, le poste du dossier devient une PREMIÈRE AFFECTATION principale (début = date d'embauche,
/// motif « reprise du dossier », auteur « reprise »), si le poste se reconnaît à l'organigramme ([posteCorrespondant]) et si la date d'embauche se lit. La date d'embauche provisoire
/// est marquée (`debutProvisoire`), un agent fictif du jeu de démonstration donne une affectation fictive (le vidage du jeu la traite comme l'agent).
RepriseAffectations repriseAffectations({required Iterable<Map<String, Object?>> personnel, required Iterable<Map<String, Object?>> postes, Iterable<Map<String, Object?>> existantes = const []}) {
  final dejaAgents = {for (final a in existantes) '${a['agentId'] ?? ''}'};
  final dejaIds = {for (final a in existantes) '${a['id'] ?? ''}'};
  final fiches = <Map<String, Object?>>[];
  var reprises = 0, deja = 0, sansPoste = 0, sansCorr = 0, sansDate = 0, archives = 0;
  for (final e in personnel) {
    final id = '${e['id'] ?? ''}';
    if (id.isEmpty) continue;
    if (_archivee(e)) {
      archives++;
      continue;
    }
    if (dejaAgents.contains(id) || dejaIds.contains(idRepriseAffectation(id))) {
      deja++;
      continue;
    }
    if (normaliserIntitule(e['poste']).isEmpty) {
      sansPoste++;
      continue;
    }
    final debut = _date(e['dateEmbauche']);
    if (debut == null) {
      sansDate++;
      continue;
    }
    final p = posteCorrespondant(e, postes);
    if (p == null) {
      sansCorr++;
      continue;
    }
    final a = Affectation(
        id: idRepriseAffectation(id),
        agentId: id,
        posteId: '${p['id']}',
        serviceId: '${e['service'] ?? ''}',
        debut: debut,
        motif: motifRepriseDossier,
        auteur: auteurReprise);
    fiches.add(_sansNuls({
      ...a.toJson(),
      'reprise': true,
      if (e['dateEmbaucheProvisoire'] == true) 'debutProvisoire': true,
      if (e['fictif'] == true) 'fictif': true,
    }));
    reprises++;
  }
  return RepriseAffectations(fiches, reprises: reprises, dejaAffectes: deja, sansPoste: sansPoste, sansCorrespondance: sansCorr, sansDateEmbauche: sansDate, archives: archives);
}

/// Ce que la reprise des rémunérations a fait : les lignes à AJOUTER et des COMPTES (jamais de montant).
class RepriseRemunerations {
  RepriseRemunerations(this.fiches, {required this.reprises, required this.dejaPresentes, required this.sansSalaire, required this.sansDateEmbauche, required this.archives});
  final List<Map<String, Object?>> fiches;
  final int reprises, dejaPresentes, sansSalaire, sansDateEmbauche, archives;
  Map<String, Object?> get detail => {
        'lignesReprises': reprises,
        'agentsAvecLigne': dejaPresentes,
        'agentsSansSalaire': sansSalaire,
        'lignesSansDateEmbauche': sansDateEmbauche,
      };
}

/// REPRISE DES RÉMUNÉRATIONS (migration n° 3) : pour chaque agent ACTIF sans aucune ligne, le salaire de base du DOSSIER devient une PREMIÈRE LIGNE VALIDÉE (motif « reprise », date d'effet =
/// date d'embauche, auteur et valideur « reprise »). AUCUN montant n'est inventé : sans salaire au dossier (vide, nul ou illisible), ou sans date d'embauche, aucune ligne. Un salaire d'attente
/// reste marqué (`salaireProvisoire`), la catégorie du dossier est reprise si elle est renseignée.
RepriseRemunerations repriseRemunerations({required Iterable<Map<String, Object?>> personnel, Iterable<Map<String, Object?>> existantes = const []}) {
  final dejaAgents = {for (final l in existantes) '${l['agentId'] ?? l['employeId'] ?? ''}'};
  final dejaIds = {for (final l in existantes) '${l['id'] ?? ''}'};
  final fiches = <Map<String, Object?>>[];
  var reprises = 0, deja = 0, sansSalaire = 0, sansDate = 0, archives = 0;
  for (final e in personnel) {
    final id = '${e['id'] ?? ''}';
    if (id.isEmpty) continue;
    if (_archivee(e)) {
      archives++;
      continue;
    }
    if (dejaAgents.contains(id) || dejaIds.contains(idRepriseRemuneration(id))) {
      deja++;
      continue;
    }
    final montant = _num(e['salaireBase']);
    if (montant == null || !montant.isFinite || montant <= 0) {
      sansSalaire++;
      continue;
    }
    final debut = _date(e['dateEmbauche']);
    if (debut == null) {
      sansDate++;
      continue;
    }
    final effet = _iso(debut);
    final categorie = '${e['categorie'] ?? ''}'.trim();
    final l = LigneRemuneration(
        id: idRepriseRemuneration(id),
        agentId: id,
        dateEffet: effet,
        motif: motifRemReprise,
        nouveauMontant: montant,
        auteur: auteurReprise,
        statut: statutRemValidee,
        categorie: categorie.isEmpty ? null : categorie,
        dateProposition: effet,
        validateur: auteurReprise,
        dateValidation: effet);
    fiches.add({
      ...l.toFiche(),
      'reprise': true,
      if (e['salaireProvisoire'] == true) 'salaireProvisoire': true,
      if (e['fictif'] == true) 'fictif': true,
    });
    reprises++;
  }
  return RepriseRemunerations(fiches, reprises: reprises, dejaPresentes: deja, sansSalaire: sansSalaire, sansDateEmbauche: sansDate, archives: archives);
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Le poste affiché
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Le POSTE AFFICHÉ d'un agent à une date : l'affectation principale (le titulaire d'abord : principale, promotion, mutation, la plus ancienne en premier), puis les autres postes occupés
/// (intérim, détachement, autres postes titulaires). Sans affectation en cours : le texte du DOSSIER ([posteDossier]), marqué [horsAffectation].
class PosteAffiche {
  const PosteAffiche({this.principale, this.autres = const [], this.posteDossier = ''});
  final Affectation? principale;
  final List<Affectation> autres;
  final String posteDossier;

  bool get horsAffectation => principale == null;

  /// « Intitulé » ; plusieurs postes : « Intitulé principal (+ autre, autre) » ; sans affectation : le texte du dossier.
  String texte(String Function(String posteId) intitule) {
    final p = principale;
    if (p == null) return posteDossier;
    final reste = [for (final a in autres) intitule(a.posteId)];
    return reste.isEmpty ? intitule(p.posteId) : '${intitule(p.posteId)} (+ ${reste.join(', ')})';
  }
}

int _rangType(TypeAffectation t) => switch (t) {
      TypeAffectation.principale => 0,
      TypeAffectation.promotion => 1,
      TypeAffectation.mutation => 2,
      TypeAffectation.interim => 3,
      TypeAffectation.detachement => 4,
    };

/// LA PROJECTION « Poste » du dossier : lue des affectations en cours à [date] (versions courantes, archivées exclues).
PosteAffiche posteAfficheAgent(Iterable<Affectation> affectations, String agentId, DateTime date, {String posteDossier = ''}) {
  final l = affectationsDeLAgentALaDate(affectations, agentId, date)
    ..sort((a, b) {
      final t = _rangType(a.type).compareTo(_rangType(b.type));
      if (t != 0) return t;
      final d = a.debut.compareTo(b.debut);
      return d != 0 ? d : a.lignee.compareTo(b.lignee);
    });
  if (l.isEmpty) return PosteAffiche(posteDossier: posteDossier);
  return PosteAffiche(principale: l.first, autres: l.sublist(1), posteDossier: posteDossier);
}

/// La durée d'une affectation à [date] : du début à la fin (ou à la date si elle est en cours), en jours civils, bornes incluses ; `null` si elle n'a pas commencé.
int? dureeAffectationJours(Affectation a, DateTime date) {
  final j = DateTime.utc(date.year, date.month, date.day);
  final fin = a.fin == null || a.fin!.isAfter(j) ? j : a.fin!;
  if (fin.isBefore(a.debut)) return null;
  return fin.difference(a.debut).inDays + 1;
}

/// Les libellés des types d'affectation (écran, filtres, export).
const Map<TypeAffectation, String> libellesTypesAffectation = {
  TypeAffectation.principale: 'Principale',
  TypeAffectation.interim: 'Intérim',
  TypeAffectation.mutation: 'Mutation',
  TypeAffectation.promotion: 'Promotion',
  TypeAffectation.detachement: 'Détachement',
};

// ---------------------------------------------------------------------------------------------------------------------------------------------
// L'organigramme des postes
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Une ligne de l'organigramme : un poste, ses titulaires (agents), son effectif cible, ses places vacantes, son sureffectif et son taux d'occupation.
class LigneOrganigramme {
  const LigneOrganigramme({required this.posteId, required this.intitule, required this.service, required this.vacance, required this.titulaires});
  final String posteId, intitule, service;
  final VacancePoste vacance;
  final List<String> titulaires;
}

/// Un service de l'organigramme : ses postes, et ses totaux.
class ServiceOrganigramme {
  const ServiceOrganigramme(this.service, this.lignes);
  final String service;
  final List<LigneOrganigramme> lignes;
  int get effectifCible => lignes.fold(0, (a, l) => a + l.vacance.effectifCible);
  int get titulaires => lignes.fold(0, (a, l) => a + l.vacance.titulaires);
  int get placesVacantes => lignes.fold(0, (a, l) => a + l.vacance.placesVacantes);
  int? get tauxOccupationPct => tauxOccupationGlobalPct([for (final l in lignes) l.vacance]);
}

/// Le libellé d'un service non renseigné (ni au poste, ni aux affectations de ses titulaires).
const String serviceNonRenseigne = 'Service non renseigné';

/// L'ORGANIGRAMME DES POSTES PAR SERVICE à [date] : chaque poste actif, ses titulaires lus des affectations (jamais du champ texte de la configuration), sa vacance. Le service d'un poste est
/// celui que porte la configuration (`service`), sinon celui des affectations en cours à ce poste (le premier rencontré), sinon [serviceNonRenseigne]. Services dans l'ordre d'apparition des postes.
List<ServiceOrganigramme> organigrammeParService(Iterable<Map<String, Object?>> postes, Iterable<Affectation> affectations, DateTime date) {
  final courantes = versionsCourantes(affectations);
  final groupes = <String, List<LigneOrganigramme>>{};
  for (final p in postes) {
    if (_archivee(p)) continue;
    final r = posteRhDepuisFiche(p);
    final titulaires = titulairesDuPoste(courantes, r.id, date);
    var service = '${p['service'] ?? ''}'.trim();
    if (service.isEmpty) {
      service = courantes.where((a) => a.posteId == r.id && a.enCoursA(date) && a.serviceId.trim().isNotEmpty).map((a) => a.serviceId.trim()).firstOrNull ?? serviceNonRenseigne;
    }
    (groupes[service] ??= []).add(LigneOrganigramme(
        posteId: r.id,
        intitule: r.intitule,
        service: service,
        vacance: VacancePoste(posteId: r.id, effectifCible: r.effectifCible, titulaires: titulaires.length),
        titulaires: titulaires));
  }
  return [for (final e in groupes.entries) ServiceOrganigramme(e.key, e.value)];
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Les gardes des collections (tenues AU MAGASIN : masquer un bouton ne protège rien)
// ---------------------------------------------------------------------------------------------------------------------------------------------

String _motif(String code, String motif, String geste) => '$code : $motif Geste : $geste';

/// LA GARDE DES AFFECTATIONS. `modifier` et `archiver` sont refusés (une affectation ne se réécrit jamais : clôturer, corriger ou archiver AJOUTE une version). `inserer` : la fiche se lit,
/// une version 1 repasse le contrôle complet du domaine ([affecter] : agent, poste, dates, motif, chevauchement, effectif cible s'il bloque) ; une version n exige la version n-1 de sa lignée,
/// le même agent et le même poste, et repasse le contrôle sauf pour une clôture ou un archivage. Rend le motif du refus (code, motif, geste) ou `null`.
String? gardeAffectationRh(String operation, Map<String, Object?> fiche, {required ContexteRh Function() contexte}) {
  if (operation == 'modifier' || operation == 'archiver') {
    return _motif('AFFECTATION_IMMUABLE', 'Une affectation ne se réécrit jamais et ne s’archive pas sur place.', 'Clôturer, corriger ou archiver l’affectation : une nouvelle version est ajoutée, l’ancienne reste lisible.');
  }
  if (operation != 'inserer') return null;
  final a = Affectation.depuisJson(fiche);
  if (a == null) return _motif('AFFECTATION_INCOMPLETE', 'L’agent, le poste ou la date de début manque.', 'Choisir l’agent, le poste et la date de début.');
  final ctx = contexte();
  if (a.version > 1) {
    final lignee = [for (final x in ctx.existantes) if (x.lignee == a.lignee) x];
    final prec = lignee.where((x) => x.version == a.version - 1).firstOrNull;
    final max = lignee.fold<int>(0, (m, x) => x.version > m ? x.version : m);
    if (prec == null || max != a.version - 1 || prec.agentId != a.agentId || prec.posteId != a.posteId) {
      return _motif('AFFECTATION_VERSION_INVALIDE', 'La version ${a.version} ne suit pas la dernière version de l’affectation, ou en change l’agent ou le poste.', 'Repartir de la version courante ; un autre poste se prend par une mutation ou une nouvelle affectation.');
    }
    final cloture = prec.fin == null && a.fin != null && a.debut == prec.debut && a.type == prec.type;
    if (a.archivee || cloture) return null;
  }
  final r = affecter(a, ctx);
  final refus = r.refus;
  return refus == null ? null : _motif(refus.code, refus.motif, refus.geste);
}

const Set<String> _champsDecision = {'statut', 'validateur', 'dateValidation', 'motifDecision'};

/// LA GARDE DES LIGNES DE RÉMUNÉRATION. `inserer` : la ligne se lit et naît PROPOSÉE (la validation est un second geste, par un autre agent) ; `modifier` : seule la DÉCISION d'une ligne proposée
/// passe (statut vers validée ou refusée, valideur différent de l'auteur, date et motif de décision), rien d'autre ne change ; `archiver` : refusé (on annule une ligne par une ligne d'annulation).
/// [avant] : la fiche enregistrée (`null` à l'insertion).
String? gardeLigneRemunerationRh(String operation, Map<String, Object?> fiche, Map<String, Object?>? avant) {
  switch (operation) {
    case 'inserer':
      // L'identifiant est attribué par le magasin APRÈS la garde : son absence n'est pas un manque.
      final l = LigneRemuneration.depuisFiche({...fiche, 'id': fiche['id'] ?? '(à attribuer)'});
      if (l == null) return _motif('LIGNE_INCOMPLETE', 'L’agent, la date d’effet ou le montant de la ligne manque.', 'Compléter la ligne avant de l’enregistrer.');
      if (l.statut != statutRemProposee) {
        return _motif('LIGNE_NON_PROPOSEE', 'Une ligne de rémunération naît proposée : sa validation est un second geste, par un autre agent.', 'Enregistrer la ligne comme proposée, puis la faire valider.');
      }
      return null;
    case 'modifier':
      if (avant == null) return null;
      final changes = {for (final k in {...avant.keys, ...fiche.keys}) if ('${avant[k]}' != '${fiche[k]}') k};
      final decision = avant['statut'] == statutRemProposee && (fiche['statut'] == statutRemValidee || fiche['statut'] == statutRemRefusee) && changes.every(_champsDecision.contains);
      if (!decision) {
        return _motif('LIGNE_IMMUABLE', 'Une ligne de rémunération ne se réécrit pas : seule la décision d’une ligne proposée s’y inscrit.', 'Proposer une nouvelle ligne datée, ou l’annulation de celle-ci.');
      }
      if ('${fiche['validateur'] ?? ''}'.trim().toLowerCase() == '${avant['auteur'] ?? ''}'.trim().toLowerCase()) {
        return _motif('VALIDATEUR_EST_AUTEUR', 'Le valideur ne peut pas être l’auteur de la proposition.', 'Faire valider la ligne par un autre agent habilité.');
      }
      return null;
    case 'archiver':
      return _motif('LIGNE_IMMUABLE', 'Une ligne de rémunération ne s’archive pas.', 'Proposer l’annulation de la ligne : une ligne d’annulation datée et motivée.');
  }
  return null;
}

/// LA GARDE DES GRILLES SALARIALES : une version datée ne se réécrit jamais et ne s'archive pas sur place (on ajoute une version, avec sa date d'effet) ; elle naît avec une date d'effet.
/// Seule exception (Direction, 25/11/2026) : la DÉCISION d'une version PROPOSÉE ([grilleEstProposition]) s'y inscrit — validée ou rejetée, par un autre agent que son auteur, rien d'autre ne
/// change ([champsDecisionGrille]). [avant] : la fiche enregistrée (`null` : aucune exception).
String? gardeGrilleSalarialeRh(String operation, Map<String, Object?> fiche, [Map<String, Object?>? avant]) {
  if (operation == 'modifier' && avant != null && grilleEstProposition(avant)) {
    final changes = {for (final k in {...avant.keys, ...fiche.keys}) if ('${avant[k]}' != '${fiche[k]}') k};
    final decision = (fiche['decision'] == decisionGrilleValidee || fiche['decision'] == decisionGrilleRejetee) && changes.every(champsDecisionGrille.contains);
    if (decision) {
      if ('${fiche['validateur'] ?? ''}'.trim().toLowerCase() == '${avant['auteur'] ?? ''}'.trim().toLowerCase()) {
        return _motif('VALIDATEUR_EST_AUTEUR', 'Le valideur ne peut pas être l’auteur de la version proposée.', 'Faire valider la version par un autre agent habilité.');
      }
      return null;
    }
  }
  if (operation == 'modifier' || operation == 'archiver') {
    return _motif('GRILLE_VERSION_IMMUABLE', 'Une version de la grille salariale ne se réécrit jamais.', 'Ajouter une nouvelle version datée de la grille.');
  }
  if (operation == 'inserer' && _date(fiche['dateEffet']) == null) {
    return _motif('GRILLE_SANS_DATE', 'Une version de la grille porte une date d’effet.', 'Saisir la date d’effet de la version.');
  }
  return null;
}
