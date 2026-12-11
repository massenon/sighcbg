/// L'AFFECTATION DE POSTE : le fait, daté, qu'un agent occupe un poste de l'organigramme (domaine Dart pur, lot 1 du module RH, réponses de la Direction du 24/11/2026).
///
///  * une affectation ne se SUPPRIME jamais et ne se RÉÉCRIT jamais : elle se CLÔTURE (date de fin + motif de clôture) ; toute correction est une NOUVELLE VERSION datée de
///    la même lignée ([Affectation.lignee], [Affectation.version]) ; « supprimer » = archiver avec motif (RG-14) ;
///  * PLUSIEURS affectations principales simultanées sont permises (un agent occupe plusieurs postes) ; une MÊME paire agent + poste ne se chevauche pas avec elle-même ;
///  * un poste porte PLUSIEURS titulaires jusqu'à son effectif cible (réglable) ; poste vacant, places vacantes, sureffectif et taux d'occupation sont CALCULÉS ;
///  * les titulaires sont les affectations de type principale, mutation ou promotion en cours (un intérim ou un détachement n'est pas un titulaire) ;
///  * un refus se nomme (code, motif, geste) ; l'effectif cible atteint est SIGNALÉ, et ne bloque que si le réglage `rh.effectifCibleBloquant` le demande ;
///  * aucune règle ne lit l'horloge : toute date est un paramètre.
library;

/// Les types d'affectation (mutation, promotion, intérim, détachement sont des TYPES, pas des écrans).
enum TypeAffectation {
  principale,
  interim,
  mutation,
  promotion,
  detachement;

  static TypeAffectation? depuis(Object? v) {
    for (final t in TypeAffectation.values) {
      if (t.name == v) return t;
    }
    return null;
  }

  /// Le type fait-il de l'agent un TITULAIRE du poste ?
  bool get titulaire => this == principale || this == mutation || this == promotion;
}

/// Le statut d'une affectation : active ou archivée (saisie par erreur : elle reste lisible, elle ne compte plus).
const String statutAffectationActive = 'actif';
const String statutAffectationArchivee = 'archive';

/// Les codes de refus nommés.
const String affectationChevauchante = 'AFFECTATION_CHEVAUCHANTE';
const String affectationDejaCloturee = 'AFFECTATION_DEJA_CLOTUREE';
const String posteInconnu = 'POSTE_INCONNU';
const String agentInconnu = 'AGENT_INCONNU';
const String dateIncoherente = 'DATE_INCOHERENTE';
const String motifRequis = 'MOTIF_REQUIS';
const String effectifCibleAtteint = 'EFFECTIF_CIBLE_ATTEINT';

/// Un refus (ou un signalement) NOMMÉ : le code, le motif lisible et le geste de correction.
class RefusAffectation {
  const RefusAffectation(this.code, this.motif, this.geste);
  final String code;
  final String motif;
  final String geste;

  @override
  String toString() => '$code : $motif';
}

/// Le jour calendaire d'une date, porté à minuit UTC pour être comparable. Les composantes sont lues TELLES QUELLES : une date seule (« 2026-01-01 », lue
/// en heure locale par `DateTime.parse`) reste le 1er janvier, et l'horloge locale du poste donne le jour du mur. Ramener d'abord en UTC (`toUtc()`) faisait
/// reculer d'un jour toute date saisie sur un poste à l'est de Greenwich (Bénin, UTC+1).
DateTime _jour(DateTime d) => DateTime.utc(d.year, d.month, d.day);

String _iso(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

DateTime? _lireDate(Object? v) {
  final t = '${v ?? ''}'.trim();
  if (t.isEmpty) return null;
  final d = DateTime.tryParse(t);
  return d == null ? null : _jour(d);
}

/// Un poste de l'organigramme, tel que la RH le lit.
class PosteRh {
  const PosteRh({required this.id, this.intitule = '', this.fonction, this.effectifCible = 1, this.archive = false});
  final String id;
  final String intitule;

  /// La fonction (métier) exercée au poste ; sert à l'ancienneté dans la fonction.
  final String? fonction;
  final int effectifCible;
  final bool archive;
}

/// Une affectation (une VERSION de sa lignée).
class Affectation {
  const Affectation({
    required this.id,
    required this.agentId,
    required this.posteId,
    required this.debut,
    this.serviceId = '',
    this.fin,
    this.type = TypeAffectation.principale,
    this.motif = '',
    this.motifCloture = '',
    this.auteur = '',
    this.piece = '',
    this.statut = statutAffectationActive,
    String? lignee,
    this.version = 1,
    this.creeLe,
  }) : lignee = lignee ?? id;

  /// L'identifiant de CETTE version.
  final String id;

  /// L'identifiant stable de l'affectation à travers ses versions.
  final String lignee;
  final int version;
  final String agentId;
  final String posteId;
  final String serviceId;
  final DateTime debut;

  /// Vide : en cours.
  final DateTime? fin;
  final TypeAffectation type;
  final String motif;
  final String motifCloture;
  final String auteur;

  /// La pièce ou la décision qui la fonde (référence).
  final String piece;
  final String statut;

  /// La date de création de cette version.
  final DateTime? creeLe;

  bool get archivee => statut == statutAffectationArchivee;
  bool get cloturee => fin != null;

  /// L'affectation couvre-t-elle [date] (bornes incluses) ? Une archivée ne couvre rien.
  bool enCoursA(DateTime date) {
    if (archivee) return false;
    final d = _jour(date);
    if (d.isBefore(debut)) return false;
    final f = fin;
    return f == null || !d.isAfter(f);
  }

  Affectation copie({
    String? id,
    String? serviceId,
    DateTime? debut,
    Object? fin = _inchange,
    TypeAffectation? type,
    String? motif,
    String? motifCloture,
    String? auteur,
    String? piece,
    String? statut,
    int? version,
    DateTime? creeLe,
  }) =>
      Affectation(
        id: id ?? this.id,
        lignee: lignee,
        version: version ?? this.version,
        agentId: agentId,
        posteId: posteId,
        serviceId: serviceId ?? this.serviceId,
        debut: debut ?? this.debut,
        fin: identical(fin, _inchange) ? this.fin : fin as DateTime?,
        type: type ?? this.type,
        motif: motif ?? this.motif,
        motifCloture: motifCloture ?? this.motifCloture,
        auteur: auteur ?? this.auteur,
        piece: piece ?? this.piece,
        statut: statut ?? this.statut,
        creeLe: creeLe ?? this.creeLe,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'lignee': lignee,
        'version': version,
        'agentId': agentId,
        'posteId': posteId,
        'serviceId': serviceId,
        'debut': _iso(debut),
        'fin': fin == null ? null : _iso(fin!),
        'type': type.name,
        'motif': motif,
        'motifCloture': motifCloture,
        'auteur': auteur,
        'piece': piece,
        'statut': statut,
        'creeLe': creeLe == null ? null : _iso(creeLe!),
      };

  /// Relit une fiche ; `null` si l'agent, le poste ou la date de début manque.
  static Affectation? depuisJson(Map<String, Object?> j) {
    final debut = _lireDate(j['debut']);
    final agent = '${j['agentId'] ?? ''}', poste = '${j['posteId'] ?? ''}';
    if (debut == null || agent.isEmpty || poste.isEmpty) return null;
    final id = '${j['id'] ?? ''}';
    return Affectation(
      id: id,
      lignee: (j['lignee'] == null || '${j['lignee']}'.isEmpty) ? null : '${j['lignee']}',
      version: (j['version'] as num?)?.toInt() ?? 1,
      agentId: agent,
      posteId: poste,
      serviceId: '${j['serviceId'] ?? ''}',
      debut: debut,
      fin: _lireDate(j['fin']),
      type: TypeAffectation.depuis(j['type']) ?? TypeAffectation.principale,
      motif: '${j['motif'] ?? ''}',
      motifCloture: '${j['motifCloture'] ?? ''}',
      auteur: '${j['auteur'] ?? ''}',
      piece: '${j['piece'] ?? ''}',
      statut: '${j['statut'] ?? statutAffectationActive}',
      creeLe: _lireDate(j['creeLe']),
    );
  }
}

const Object _inchange = Object();

/// Ce que les règles savent du monde : les postes, les agents connus, les affectations existantes (toutes versions), et le réglage `rh.effectifCibleBloquant`.
class ContexteRh {
  const ContexteRh({required this.postes, required this.agents, required this.existantes, this.effectifCibleBloquant = false});
  final List<PosteRh> postes;
  final Set<String> agents;
  final List<Affectation> existantes;
  final bool effectifCibleBloquant;

  PosteRh? poste(String id) {
    for (final p in postes) {
      if (p.id == id) return p;
    }
    return null;
  }

  ContexteRh avecExistantes(List<Affectation> l) =>
      ContexteRh(postes: postes, agents: agents, existantes: l, effectifCibleBloquant: effectifCibleBloquant);
}

/// Le résultat d'un geste : les affectations à ÉCRIRE (nouvelles versions ou nouvelles lignées), un refus nommé, ou des signalements non bloquants.
class ResultatAffectation {
  const ResultatAffectation({this.ecrites = const [], this.refus, this.signalements = const []});
  final List<Affectation> ecrites;
  final RefusAffectation? refus;
  final List<RefusAffectation> signalements;
  bool get accepte => refus == null;
  Affectation? get premiere => ecrites.isEmpty ? null : ecrites.first;
}

ResultatAffectation _refus(String code, String motif, String geste) => ResultatAffectation(refus: RefusAffectation(code, motif, geste));

/// La version COURANTE de chaque lignée (la plus haute), dans l'ordre d'apparition des lignées.
List<Affectation> versionsCourantes(Iterable<Affectation> toutes) {
  final m = <String, Affectation>{};
  for (final a in toutes) {
    final c = m[a.lignee];
    if (c == null || a.version >= c.version) m[a.lignee] = a;
  }
  return m.values.toList();
}

bool _chevauche(Affectation a, DateTime debut, DateTime? fin) {
  if (a.archivee) return false;
  final aFin = a.fin;
  final finAvantMoi = aFin != null && aFin.isBefore(debut);
  final debutApresMoi = fin != null && a.debut.isAfter(fin);
  return !(finAvantMoi || debutApresMoi);
}

/// Les titulaires DISTINCTS d'un poste à une date (agents, ordre d'apparition).
List<String> titulairesDuPoste(Iterable<Affectation> affectations, String posteId, DateTime date) {
  final vus = <String>[];
  for (final a in versionsCourantes(affectations)) {
    if (a.posteId == posteId && a.type.titulaire && a.enCoursA(date) && !vus.contains(a.agentId)) vus.add(a.agentId);
  }
  return vus;
}

/// Les affectations (tous types) de l'agent en cours à une date : les postes qu'il occupe.
List<Affectation> affectationsDeLAgentALaDate(Iterable<Affectation> affectations, String agentId, DateTime date) =>
    [for (final a in versionsCourantes(affectations)) if (a.agentId == agentId && a.enCoursA(date)) a];

/// Les identifiants des postes occupés par l'agent à une date (sans doublon).
List<String> postesOccupesParAgent(Iterable<Affectation> affectations, String agentId, DateTime date) {
  final l = <String>[];
  for (final a in affectationsDeLAgentALaDate(affectations, agentId, date)) {
    if (!l.contains(a.posteId)) l.add(a.posteId);
  }
  return l;
}

/// L'HISTORIQUE chronologique d'un agent (la frise) : versions courantes, archivées comprises (elles restent lisibles), du plus ancien au plus récent.
List<Affectation> historiqueAgent(Iterable<Affectation> affectations, String agentId) {
  final l = [for (final a in versionsCourantes(affectations)) if (a.agentId == agentId) a];
  l.sort((x, y) {
    final c = x.debut.compareTo(y.debut);
    if (c != 0) return c;
    final fx = x.fin, fy = y.fin;
    if (fx == null && fy != null) return 1;
    if (fx != null && fy == null) return -1;
    if (fx != null && fy != null) {
      final cf = fx.compareTo(fy);
      if (cf != 0) return cf;
    }
    return x.lignee.compareTo(y.lignee);
  });
  return l;
}

/// La vacance d'un poste à une date.
class VacancePoste {
  const VacancePoste({required this.posteId, required this.effectifCible, required this.titulaires});
  final String posteId;
  final int effectifCible;
  final int titulaires;

  /// Les places vacantes : jamais négatives.
  int get placesVacantes => effectifCible > titulaires ? effectifCible - titulaires : 0;
  bool get vacant => placesVacantes > 0;

  /// Un sureffectif se DIT : les titulaires au-delà de l'effectif cible.
  int get sureffectif => titulaires > effectifCible ? titulaires - effectifCible : 0;

  /// Le taux d'occupation en % entier (titulaires / effectif cible) ; `null` sans effectif cible (non calculable).
  int? get tauxOccupationPct => effectifCible <= 0 ? null : (titulaires * 100 / effectifCible).round();
}

/// La vacance de chaque poste NON archivé, dans l'ordre des postes.
List<VacancePoste> vacanceDesPostes(Iterable<PosteRh> postes, Iterable<Affectation> affectations, DateTime date) => [
      for (final p in postes)
        if (!p.archive) VacancePoste(posteId: p.id, effectifCible: p.effectifCible, titulaires: titulairesDuPoste(affectations, p.id, date).length)
    ];

/// Le taux d'occupation global en % entier : titulaires comptés dans la limite de l'effectif cible de chaque poste / somme des effectifs cibles ; `null` sans effectif cible.
int? tauxOccupationGlobalPct(List<VacancePoste> v) {
  final cible = v.fold<int>(0, (a, x) => a + (x.effectifCible > 0 ? x.effectifCible : 0));
  if (cible == 0) return null;
  final occupees = v.fold<int>(0, (a, x) => a + (x.titulaires > x.effectifCible ? x.effectifCible : x.titulaires));
  return (occupees * 100 / cible).round();
}

ResultatAffectation _controler(Affectation n, ContexteRh ctx, {bool verifierMotif = true}) {
  if (!ctx.agents.contains(n.agentId)) {
    return _refus(agentInconnu, 'L’agent « ${n.agentId} » n’existe pas au personnel.', 'Choisir un agent de la liste du personnel.');
  }
  final p = ctx.poste(n.posteId);
  if (p == null || p.archive) {
    return _refus(posteInconnu, 'Le poste « ${n.posteId} » n’existe pas à l’organigramme ou est archivé.', 'Choisir un poste actif de l’organigramme.');
  }
  final fin = n.fin;
  if (fin != null && fin.isBefore(n.debut)) {
    return _refus(dateIncoherente, 'La date de fin ${_iso(fin)} précède la date de début ${_iso(n.debut)}.', 'Corriger les dates : la fin ne précède pas le début.');
  }
  if (verifierMotif && n.motif.trim().isEmpty) {
    return _refus(motifRequis, 'Le motif de l’affectation est obligatoire.', 'Indiquer le motif de l’affectation.');
  }
  for (final a in versionsCourantes(ctx.existantes)) {
    if (a.agentId == n.agentId && a.posteId == n.posteId && a.lignee != n.lignee && _chevauche(a, n.debut, fin)) {
      return _refus(
          affectationChevauchante,
          'L’agent a déjà une affectation à ce poste du ${_iso(a.debut)} ${a.fin == null ? 'et elle est en cours' : 'au ${_iso(a.fin!)}'}, qui chevauche la nouvelle.',
          'Clôturer l’affectation en cours à la veille de la nouvelle date de début, ou choisir d’autres dates.');
    }
  }
  final signalements = <RefusAffectation>[];
  if (n.type.titulaire && !n.archivee) {
    final deja = titulairesDuPoste(ctx.existantes.where((a) => a.lignee != n.lignee), n.posteId, n.debut).where((x) => x != n.agentId).length;
    if (deja >= p.effectifCible) {
      final r = RefusAffectation(
          effectifCibleAtteint,
          'Le poste « ${p.intitule.isEmpty ? p.id : p.intitule} » a déjà $deja titulaire(s) pour un effectif cible de ${p.effectifCible}.',
          'Relever l’effectif cible du poste ou choisir un autre poste.');
      if (ctx.effectifCibleBloquant) return ResultatAffectation(refus: r);
      signalements.add(r);
    }
  }
  return ResultatAffectation(ecrites: [n], signalements: signalements);
}

/// AFFECTER : ouvrir une affectation (tous types). Refus nommés ; l'effectif cible atteint est signalé, et bloque si [ContexteRh.effectifCibleBloquant].
ResultatAffectation affecter(Affectation nouvelle, ContexteRh ctx) => _controler(nouvelle, ctx);

/// CLÔTURER : poser la date de fin et le motif de clôture. L'affectation n'est pas réécrite : la NOUVELLE VERSION de sa lignée est rendue.
ResultatAffectation cloturer(Affectation aff, DateTime fin, String motif, String auteur, {DateTime? creeLe}) {
  if (aff.archivee || aff.fin != null) {
    return _refus(affectationDejaCloturee, aff.archivee ? 'Cette affectation est archivée.' : 'Cette affectation est déjà clôturée au ${_iso(aff.fin!)}.',
        'Une affectation close ne se rouvre pas : ouvrir une nouvelle affectation, ou la corriger par une nouvelle version.');
  }
  final f = _jour(fin);
  if (f.isBefore(aff.debut)) {
    return _refus(dateIncoherente, 'La date de fin ${_iso(f)} précède le début de l’affectation (${_iso(aff.debut)}).', 'Choisir une date de fin postérieure ou égale au début.');
  }
  if (motif.trim().isEmpty) {
    return _refus(motifRequis, 'Le motif de clôture est obligatoire.', 'Indiquer le motif de la clôture.');
  }
  return ResultatAffectation(ecrites: [aff.copie(id: '${aff.lignee}#v${aff.version + 1}', fin: f, motifCloture: motif.trim(), auteur: auteur, version: aff.version + 1, creeLe: creeLe)]);
}

/// ARCHIVER (RG-14) : une affectation saisie par erreur reste lisible mais ne compte plus. Nouvelle version, motif obligatoire.
ResultatAffectation archiverAffectation(Affectation aff, String motif, String auteur, {DateTime? creeLe}) {
  if (aff.archivee) return _refus(affectationDejaCloturee, 'Cette affectation est déjà archivée.', 'Rien à faire.');
  if (motif.trim().isEmpty) return _refus(motifRequis, 'Le motif d’archivage est obligatoire.', 'Indiquer le motif de l’archivage.');
  return ResultatAffectation(
      ecrites: [aff.copie(id: '${aff.lignee}#v${aff.version + 1}', statut: statutAffectationArchivee, motifCloture: motif.trim(), auteur: auteur, version: aff.version + 1, creeLe: creeLe)]);
}

/// CORRIGER : une nouvelle VERSION datée de la même lignée (service, type, motif, pièce, dates), jamais une réécriture. Le contrôle complet rejoue (chevauchement compris).
ResultatAffectation corrigerAffectation(Affectation aff, ContexteRh ctx, String auteur,
    {String? serviceId, DateTime? debut, Object? fin = _inchange, TypeAffectation? type, String? motif, String? piece, DateTime? creeLe}) {
  if (aff.archivee) return _refus(affectationDejaCloturee, 'Cette affectation est archivée.', 'Ouvrir une nouvelle affectation.');
  final n = aff.copie(
      id: '${aff.lignee}#v${aff.version + 1}',
      serviceId: serviceId,
      debut: debut == null ? null : _jour(debut),
      fin: fin is DateTime ? _jour(fin) : fin,
      type: type,
      motif: motif,
      piece: piece,
      auteur: auteur,
      version: aff.version + 1,
      creeLe: creeLe);
  return _controler(n, ctx);
}

ResultatAffectation _changer(Affectation ancienne, TypeAffectation type, String posteId, String serviceId, DateTime dateEffet, String motif, String auteur, ContexteRh ctx,
    {required String idNouvelle, String piece = '', DateTime? creeLe}) {
  final d = _jour(dateEffet);
  if (!d.isAfter(ancienne.debut)) {
    return _refus(dateIncoherente, 'La date d’effet ${_iso(d)} ne suit pas le début de l’affectation actuelle (${_iso(ancienne.debut)}).', 'Choisir une date d’effet postérieure au début de l’affectation actuelle.');
  }
  if (motif.trim().isEmpty) return _refus(motifRequis, 'Le motif est obligatoire.', 'Indiquer le motif.');
  final veille = d.subtract(const Duration(days: 1));
  final close = cloturer(ancienne, veille, motif, auteur, creeLe: creeLe);
  if (!close.accepte) return close;
  final fermee = close.premiere!;
  final reste = [for (final a in ctx.existantes) if (a.lignee != ancienne.lignee) a, fermee];
  final nouvelle = Affectation(
      id: idNouvelle, agentId: ancienne.agentId, posteId: posteId, serviceId: serviceId, debut: d, type: type, motif: motif.trim(), auteur: auteur, piece: piece, creeLe: creeLe);
  final r = _controler(nouvelle, ctx.avecExistantes(reste));
  if (!r.accepte) return r;
  return ResultatAffectation(ecrites: [fermee, nouvelle], signalements: r.signalements);
}

/// MUTER : clôturer l'affectation à la veille de la date d'effet et ouvrir la suivante (type mutation), d'un seul geste ; rien n'est écrit si l'une des deux est refusée.
ResultatAffectation muter(Affectation ancienne, String posteId, String serviceId, DateTime dateEffet, String motif, String auteur, ContexteRh ctx,
        {required String idNouvelle, String piece = '', DateTime? creeLe}) =>
    _changer(ancienne, TypeAffectation.mutation, posteId, serviceId, dateEffet, motif, auteur, ctx, idNouvelle: idNouvelle, piece: piece, creeLe: creeLe);

/// PROMOUVOIR : même mécanique, type promotion.
ResultatAffectation promouvoir(Affectation ancienne, String posteId, String serviceId, DateTime dateEffet, String motif, String auteur, ContexteRh ctx,
        {required String idNouvelle, String piece = '', DateTime? creeLe}) =>
    _changer(ancienne, TypeAffectation.promotion, posteId, serviceId, dateEffet, motif, auteur, ctx, idNouvelle: idNouvelle, piece: piece, creeLe: creeLe);

/// INTÉRIM : une affectation de type intérim, en plus des autres (rien n'est clôturé).
ResultatAffectation ouvrirInterim(Affectation interim, ContexteRh ctx) =>
    _controler(interim.type == TypeAffectation.interim ? interim : interim.copie(type: TypeAffectation.interim), ctx);
