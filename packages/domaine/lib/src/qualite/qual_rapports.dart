/// RAPPORTS DE SATISFACTION POUR LA DIRECTION, MODÉRATION DES COMMENTAIRES ET APPRÉCIATION DU PERSONNEL (Direction, 23/11/2026 : décision AV, priorité 1 « modération »).
///
/// Fonctions PURES : elles reçoivent les fiches lues au magasin (enquête, réponses, paramètres déjà lus) et rendent une lecture ou un refus nommé ; elles n'écrivent rien et ne
/// lisent jamais l'horloge. Aucune constante métier ici : les points de collecte, les thèmes, les catégories du personnel et l'effectif minimal sont des PARAMÈTRES EN BASE
/// (`qualite.*`, versionnés par date) ; les valeurs par défaut sont des propositions marquées « à valider ».
///
/// Règles :
///  - MODÉRATION : un commentaire libre naît « à modérer » ; un rôle qui détient le geste réservé le PUBLIE ou le MASQUE (motif obligatoire pour masquer). Seul un commentaire
///    PUBLIÉ entre dans un rapport, un thème ou une impression : un commentaire non modéré ou masqué n'y figure jamais, ni en entier ni en extrait. Sur les publiés, les numéros
///    de téléphone et adresses électroniques sont encore masqués (jamais de donnée nominative dans un rapport) ;
///  - TAUX : satisfaction = notes 4 ou 5 sur les notes valides (entières de 1 à 5) ; recommandation = « Oui » ou « Plutôt oui » sur les réponses ; réponse = « Non calculable » tant que
///    les passages à l'accueil ne sont pas comptés ;
///  - TENDANCE : par semaine (ISO) ou par mois, sur la période demandée ;
///  - THÈMES : classement par mots-clés d'un référentiel en base, sur les seuls commentaires publiés ;
///  - APPRÉCIATION DU PERSONNEL : enquête DISTINCTE (portée `personnel`), rapport agrégé par catégorie, jamais un nom, jamais un texte libre ; règle de PETIT EFFECTIF
///    (`PETIT_EFFECTIF`) : une catégorie de moins de N réponses n'est jamais détaillée, N étant le réglage en base mais JAMAIS moins de 5.
library;

import '../droits/gestes_reserves.dart';
import '../format/format_fr.dart';
import '../format/js.dart';
import '../format/recherche.dart' show normaliser, trierPar;
import 'qual_enquetes.dart' show qualCodeCategorie;
import 'qual_points_collecte.dart';

// --- paramètres en base ---------------------------------------------------------------------------------------------------------------------

const String qualCleThemesCommentaires = 'qualite.themesCommentaires';
const String qualCleCategoriesPersonnel = 'qualite.categoriesPersonnelAppreciation';
const String qualCleEffectifMinimal = 'qualite.effectifMinimalAppreciation';
const String qualCleQuestionsPersonnel = 'qualite.questionsAppreciationPersonnel';

/// Le plancher de la règle de petit effectif : aucun réglage ne descend dessous (décision de la Direction, 23/11/2026).
const int qualEffectifMinimalPlancher = 5;

/// Les thèmes proposés, écrits « identifiant:Libellé:mot,mot,mot » et séparés par des points-virgules. VALEUR D'ATTENTE à valider par la Direction : aucun document ne les fixe.
const String qualThemesSemence = 'attente:Temps d’attente:attente,patient,longtemps,retard,file;'
    'accueil:Accueil:accueil,reception,sourire,aimable,poli,courtois;'
    'proprete:Propreté et hygiène:propre,sale,hygiene,toilette,odeur;'
    'soins:Qualité des soins:soin,medecin,docteur,infirmier,traitement,guerison;'
    'cout:Coût et facturation:cout,cher,prix,facture,tarif,paiement;'
    'medicaments:Médicaments:medicament,pharmacie,rupture,ordonnance;'
    'communication:Information et explications:explication,information,comprendre,expliquer;'
    'confort:Confort et locaux:confort,chambre,lit,climatisation,chaise,salle';

/// Les catégories du personnel de l'appréciation, écrites « identifiant:Libellé ». VALEUR D'ATTENTE à valider.
const String qualCategoriesPersonnelSemence =
    'medecins:Médecins;infirmiers:Infirmiers et sages-femmes;accueil:Accueil et caisse;laboratoire:Laboratoire;pharmacie:Pharmacie;entretien:Entretien';

/// Les questions NOTÉES du questionnaire d'appréciation du personnel, écrites « code:Libellé » et séparées par des points-virgules. VALEUR D'ATTENTE à valider (aucun document ne fixe
/// le questionnaire) ; aucune question libre, aucune question qui nomme un agent.
const String qualQuestionsPersonnelSemence = 'Q_COURTOISIE:Courtoisie et respect;Q_DISPONIBILITE:Disponibilité;Q_EXPLICATIONS:Clarté des explications;Q_CONFIDENTIALITE:Respect de la confidentialité';

/// Les questions notées en vigueur d'après la valeur lue en base ; illisible ou vide : la semence (jamais aucune question).
List<({String code, String libelle})> qualQuestionsPersonnel(Object? valeur) {
  List<({String code, String libelle})> lire(String t) {
    final out = <({String code, String libelle})>[];
    for (final m in t.split(';')) {
      final p = m.split(':');
      final code = p.first.trim();
      final lib = p.length > 1 ? p.sublist(1).join(':').trim() : '';
      if (!RegExp(r'^Q_[A-Z0-9_]+$').hasMatch(code) || code == qualCodeCategorie || out.any((x) => x.code == code)) continue;
      out.add((code: code, libelle: lib.isEmpty ? code : lib));
    }
    return out;
  }

  final lus = valeur is String ? lire(valeur) : const <({String code, String libelle})>[];
  return lus.isEmpty ? lire(qualQuestionsPersonnelSemence) : lus;
}

class QualTheme {
  const QualTheme(this.id, this.libelle, this.motsCles);
  final String id, libelle;
  final List<String> motsCles;
}

/// Les thèmes en vigueur d'après la valeur lue en base ; illisible ou vide : la semence (jamais aucun thème).
List<QualTheme> qualThemes(Object? valeur) {
  List<QualTheme> lire(String t) {
    final out = <QualTheme>[];
    for (final m in t.split(';')) {
      final p = m.split(':');
      if (p.length < 3) continue;
      final id = p[0].trim();
      final mots = [for (final x in p.sublist(2).join(':').split(',')) if (normaliser(x).trim().isNotEmpty) normaliser(x).trim()];
      if (id.isEmpty || !RegExp(r'^[a-z0-9_]+$').hasMatch(id) || out.any((x) => x.id == id) || mots.isEmpty) continue;
      out.add(QualTheme(id, p[1].trim().isEmpty ? id : p[1].trim(), mots));
    }
    return out;
  }

  final lus = valeur is String ? lire(valeur) : const <QualTheme>[];
  return lus.isEmpty ? lire(qualThemesSemence) : lus;
}

class QualCategoriePersonnel {
  const QualCategoriePersonnel(this.id, this.libelle);
  final String id, libelle;
}

List<QualCategoriePersonnel> qualCategoriesPersonnel(Object? valeur) {
  List<QualCategoriePersonnel> lire(String t) {
    final out = <QualCategoriePersonnel>[];
    for (final m in t.split(';')) {
      final p = m.split(':');
      final id = p.first.trim();
      if (id.isEmpty || !RegExp(r'^[a-z0-9_]+$').hasMatch(id) || out.any((x) => x.id == id)) continue;
      final lib = p.length > 1 ? p.sublist(1).join(':').trim() : '';
      out.add(QualCategoriePersonnel(id, lib.isEmpty ? id : lib));
    }
    return out;
  }

  final lus = valeur is String ? lire(valeur) : const <QualCategoriePersonnel>[];
  return lus.isEmpty ? lire(qualCategoriesPersonnelSemence) : lus;
}

/// L'effectif minimal effectif : la valeur réglée, jamais moins de [qualEffectifMinimalPlancher] ; illisible : le plancher.
int qualEffectifMinimal(Object? valeur) {
  final n = valeur is num && valeur.isFinite && valeur == valeur.truncateToDouble() ? valeur.toInt() : null;
  return n == null || n < qualEffectifMinimalPlancher ? qualEffectifMinimalPlancher : n;
}

// --- modération des commentaires --------------------------------------------------------------------------------------------------------------

const String modAModerer = 'a_moderer', modPublie = 'publie', modMasque = 'masque';
const Map<String, String> libellesModeration = {modAModerer: 'À modérer', modPublie: 'Publié', modMasque: 'Masqué'};

/// Un refus nommé (code, motif, geste).
class QualRefus {
  const QualRefus(this.code, this.motif, this.geste);
  final String code, motif, geste;
  Map<String, Object?> toJson() => {'ok': false, 'code': code, 'motif': motif, 'geste': geste};
}

/// Un commentaire libre reçu, avec son état de modération.
class QualCommentaire {
  const QualCommentaire({required this.reponseId, required this.code, required this.libelleQuestion, required this.date, required this.texte, required this.etat, this.motif, this.par, this.le, this.point});
  final String reponseId, code, libelleQuestion, date, texte, etat;
  final String? motif, par, le;
  final QualPointCollecte? point;
  String get libelleEtat => libellesModeration[etat] ?? etat;
}

Map<String, Object?>? _fiche(Object? v) => v is Map ? v.cast<String, Object?>() : null;

/// L'état de modération d'un commentaire : sans décision, « à modérer ».
String qualEtatModeration(Map<String, Object?> reponse, String code) {
  final m = _fiche(_fiche(reponse['moderation'])?[code]);
  final e = '${m?['etat'] ?? ''}';
  return e == modPublie || e == modMasque ? e : modAModerer;
}

/// Tous les commentaires libres des réponses de l'enquête, du plus récent au plus ancien. Un texte vide n'est pas un commentaire.
List<QualCommentaire> qualCommentairesLibres(Map<String, Object?> enquete, Iterable<Map<String, Object?>> reponses, {List<QualPointCollecte> points = const []}) {
  final questions = [for (final q in (enquete['questions'] as List? ?? const [])) (q as Map).cast<String, Object?>()];
  final libres = [for (final q in questions) if (q['type'] == 'texte') q];
  final out = <QualCommentaire>[];
  for (final r in reponses) {
    if (r['enqueteId'] != enquete['id'] || r['statut'] == 'archive') continue;
    final rep = _fiche(r['reponses']) ?? const <String, Object?>{};
    final point = qualPointDeReponse(rep[qualCodePoint], points);
    for (final q in libres) {
      final t = '${rep[q['code']] ?? ''}'.trim();
      if (t.isEmpty) continue;
      final code = '${q['code']}';
      final m = _fiche(_fiche(r['moderation'])?[code]);
      out.add(QualCommentaire(
          reponseId: '${r['id']}',
          code: code,
          libelleQuestion: '${q['libelle']}',
          date: '${r['date']}',
          texte: t,
          etat: qualEtatModeration(r, code),
          motif: m?['motif'] as String?,
          par: m?['par'] as String?,
          le: m?['le'] as String?,
          point: point));
    }
  }
  // Du plus récent au plus ancien ; à date égale, le dernier recueilli d'abord (tri STABLE puis inversion, comme la lecture de la satisfaction).
  return trierPar(out, (c) => c.date).reversed.toList();
}

/// La FILE de modération : les commentaires de l'état demandé (par défaut « à modérer »).
List<QualCommentaire> qualFileModeration(List<QualCommentaire> tous, {String etat = modAModerer}) => [for (final c in tous) if (c.etat == etat) c];

/// Modérer un commentaire : publier ou masquer. Le refus se nomme ; sinon le champ `moderation` à poser sur la réponse (l'historique des décisions est conservé).
/// Le commentaire n'est jamais supprimé (RG-14) : masquer le retire des rapports, il reste consultable à la file.
({QualRefus? refus, Map<String, Object?>? patch}) qualModerer({
  required String role,
  required Map<String, Object?>? reponse,
  required String code,
  required String decision,
  String? motif,
  required String auteur,
  required String date,
  DroitsGestes? gestes,
}) {
  ({QualRefus? refus, Map<String, Object?>? patch}) non(QualRefus r) => (refus: r, patch: null);
  if (!(gestes ?? gestesOrigine()).peut(role, gesteQualiteModerer)) {
    return non(const QualRefus('MODERATION_RESERVEE', 'La modération des commentaires se fait au poste d’un rôle qui détient le droit « Modérer les commentaires de satisfaction » (fiche de droits du rôle).', 'Demander à la Direction ou à la Directrice Administrative.'));
  }
  if (decision != modPublie && decision != modMasque) {
    return non(QualRefus('DECISION_INCONNUE', 'La décision « $decision » n’existe pas : un commentaire se publie ou se masque.', 'Choisir « Publier » ou « Masquer ».'));
  }
  if (reponse == null || reponse['statut'] == 'archive') {
    return non(const QualRefus('COMMENTAIRE_INCONNU', 'Cette réponse n’existe plus.', 'Actualiser la file de modération.'));
  }
  final rep = _fiche(reponse['reponses']);
  if (rep == null || '${rep[code] ?? ''}'.trim().isEmpty) {
    return non(const QualRefus('COMMENTAIRE_INCONNU', 'Cette réponse ne porte pas de commentaire libre à cet endroit.', 'Actualiser la file de modération.'));
  }
  final m = (motif ?? '').trim();
  if (decision == modMasque && m.isEmpty) {
    return non(const QualRefus('MOTIF_MASQUAGE_OBLIGATOIRE', 'Masquer un commentaire exige un motif (propos injurieux, donnée nominative, hors sujet…).', 'Écrire le motif du masquage.'));
  }
  final avant = _fiche(_fiche(reponse['moderation'])?[code]);
  final historique = [
    ...(avant?['historique'] as List? ?? const []),
    if (avant != null) {'etat': avant['etat'], 'motif': avant['motif'], 'par': avant['par'], 'le': avant['le']},
  ];
  final nouveau = <String, Object?>{'etat': decision, 'motif': decision == modMasque ? m : null, 'par': auteur, 'le': date, if (historique.isNotEmpty) 'historique': historique};
  return (refus: null, patch: {'moderation': {...?_fiche(reponse['moderation']), code: nouveau}});
}

/// Les numéros de téléphone et les adresses électroniques sont masqués dans un commentaire publié (jamais de donnée nominative dans un rapport).
String qualMasquerCoordonnees(String texte) => texte
    .replaceAll(RegExp(r'[\w.+-]+@[\w-]+(\.[\w-]+)+'), '[adresse masquée]')
    .replaceAll(RegExp(r'\+?\d[\d\s.\-]{6,}\d'), '[numéro masqué]');

/// Les seuls commentaires qui peuvent paraître dans un rapport : les PUBLIÉS, coordonnées masquées.
List<({String date, String texte, String? point})> qualCommentairesPublies(List<QualCommentaire> tous) => [
      for (final c in tous)
        if (c.etat == modPublie) (date: c.date, texte: qualMasquerCoordonnees(c.texte), point: c.point?.libelle)
    ];

// --- rapport de la Direction -------------------------------------------------------------------------------------------------------------------

/// Une ligne du rapport : un point, un service, une période ou l'ensemble.
class QualLigneRapport {
  const QualLigneRapport({required this.id, required this.libelle, this.service, this.reponses = 0, this.notesValides = 0, this.notesSatisfaites = 0, this.recommandent = 0, this.sommeNotes = 0});
  final String id, libelle;
  final String? service;
  final int reponses, notesValides, notesSatisfaites, recommandent;
  final num sommeNotes;

  String get tauxSatisfaction => notesValides == 0 ? 'Non calculable' : pourcent(notesSatisfaites / notesValides * 100);
  String get recommandation => reponses == 0 ? '—' : pourcent(recommandent / reponses * 100);
  double? get noteMoyenne => notesValides == 0 ? null : arrondiJs(sommeNotes / notesValides * 10) / 10;
}

class QualThemeCompte {
  const QualThemeCompte(this.id, this.libelle, this.nombre);
  final String id, libelle;
  final int nombre;
}

class QualRapportDirection {
  const QualRapportDirection({
    required this.titre,
    required this.du,
    required this.au,
    required this.granularite,
    required this.global,
    required this.parPoint,
    required this.parService,
    required this.tendance,
    required this.themes,
    required this.commentaires,
    required this.aModerer,
    required this.masques,
  });
  final String titre, du, au, granularite;
  final QualLigneRapport global;
  final List<QualLigneRapport> parPoint, parService, tendance;
  final List<QualThemeCompte> themes;

  /// Les seuls commentaires publiés (coordonnées masquées).
  final List<({String date, String texte, String? point})> commentaires;

  /// Les commentaires encore à modérer et les masqués : des NOMBRES, jamais leur texte.
  final int aModerer, masques;

  /// « Non calculable » tant que les passages à l'accueil ne sont pas comptés.
  String get tauxReponse => 'Non calculable';
}

({int valides, int satisfaites, num somme}) _notesDe(Map<String, Object?> rep, List<Map<String, Object?>> questions) {
  var v = 0, s = 0;
  num somme = 0;
  for (final q in questions) {
    if (q['type'] != 'note') continue;
    final x = rep['${q['code']}'];
    final d = x is num ? x.toDouble() : double.tryParse('${x ?? ''}'.trim());
    if (d != null && d.isFinite && d >= 1 && d <= 5 && d == d.truncateToDouble()) {
      v++;
      somme += d;
      if (d >= 4) s++;
    }
  }
  return (valides: v, satisfaites: s, somme: somme);
}

final RegExp _motReco = RegExp(r'^(oui|plutôt oui)', caseSensitive: false);

bool _recommande(Map<String, Object?> rep, List<Map<String, Object?>> questions) {
  for (final q in questions) {
    if (q['code'] == 'Q_RECO' || RegExp('recommand', caseSensitive: false).hasMatch('${q['libelle']}')) {
      return _motReco.hasMatch('${rep[q['code']] ?? ''}');
    }
  }
  return false;
}

/// La clé de tendance d'une date : `AAAA-Sss` (semaine ISO) ou `AAAA-MM`.
String qualClePeriode(String dateIso, String granularite) {
  final d = DateTime.tryParse(dateIso.length >= 10 ? dateIso.substring(0, 10) : dateIso);
  if (d == null) return '';
  if (granularite != 'semaine') return '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}';
  final j = DateTime.utc(d.year, d.month, d.day);
  final jeudi = j.add(Duration(days: DateTime.thursday - j.weekday));
  final premier = DateTime.utc(jeudi.year, 1, 1);
  final sem = ((jeudi.difference(premier).inDays) ~/ 7) + 1;
  return '${jeudi.year.toString().padLeft(4, '0')}-S${sem.toString().padLeft(2, '0')}';
}

const List<String> _moisCourts = ['janvier', 'février', 'mars', 'avril', 'mai', 'juin', 'juillet', 'août', 'septembre', 'octobre', 'novembre', 'décembre'];

String qualLibellePeriode(String cle) {
  final s = RegExp(r'^(\d{4})-S(\d{2})$').firstMatch(cle);
  if (s != null) return 'Semaine ${int.parse(s.group(2)!)} de ${s.group(1)}';
  final m = RegExp(r'^(\d{4})-(\d{2})$').firstMatch(cle);
  if (m != null) {
    final i = int.parse(m.group(2)!) - 1;
    return i >= 0 && i < 12 ? '${_moisCourts[i][0].toUpperCase()}${_moisCourts[i].substring(1)} ${m.group(1)}' : cle;
  }
  return cle;
}

QualLigneRapport _ligne(String id, String libelle, String? service, Iterable<Map<String, Object?>> reps, List<Map<String, Object?>> questions) {
  var v = 0, s = 0, reco = 0, n = 0;
  num somme = 0;
  for (final r in reps) {
    n++;
    final rep = _fiche(r['reponses']) ?? const <String, Object?>{};
    final x = _notesDe(rep, questions);
    v += x.valides;
    s += x.satisfaites;
    somme += x.somme;
    if (_recommande(rep, questions)) reco++;
  }
  return QualLigneRapport(id: id, libelle: libelle, service: service, reponses: n, notesValides: v, notesSatisfaites: s, recommandent: reco, sommeNotes: somme);
}

/// LE RAPPORT de la Direction sur [enquete] (satisfaction des patients), du [du] au [au] inclus (AAAA-MM-JJ ; vide : sans borne).
/// [points] : les points de collecte en vigueur ; [themes] : le référentiel de mots-clés ; [granularite] : `semaine` ou `mois`.
QualRapportDirection qualRapportDirection({
  required Map<String, Object?> enquete,
  required Iterable<Map<String, Object?>> reponses,
  required List<QualPointCollecte> points,
  required List<QualTheme> themes,
  String du = '',
  String au = '',
  String granularite = 'mois',
}) {
  final questions = [for (final q in qualQuestionsAvecPoints(enquete, points)) q];
  final dansPeriode = [
    for (final r in reponses)
      if (r['enqueteId'] == enquete['id'] &&
          r['statut'] != 'archive' &&
          (du.isEmpty || '${r['date']}'.compareTo(du) >= 0) &&
          (au.isEmpty || '${r['date']}'.compareTo(au) <= 0))
        r
  ];
  QualPointCollecte? pointDe(Map<String, Object?> r) => qualPointDeReponse(_fiche(r['reponses'])?[qualCodePoint], points);

  final parPoint = <QualLigneRapport>[
    for (final p in points) _ligne(p.id, p.libelle, p.serviceLu, [for (final r in dansPeriode) if (pointDe(r)?.id == p.id) r], questions),
  ];
  final sansPoint = [for (final r in dansPeriode) if (pointDe(r) == null) r];
  if (sansPoint.isNotEmpty) parPoint.add(_ligne(qualPointNonPrecise, 'Point non précisé', 'Point non précisé', sansPoint, questions));

  final services = <String>[];
  for (final p in points) {
    if (!services.contains(p.serviceLu)) services.add(p.serviceLu);
  }
  final parService = <QualLigneRapport>[
    for (final s in services) _ligne(s, s, s, [for (final r in dansPeriode) if (pointDe(r)?.serviceLu == s) r], questions),
    if (sansPoint.isNotEmpty) _ligne(qualPointNonPrecise, 'Point non précisé', 'Point non précisé', sansPoint, questions),
  ];

  final cles = <String>{for (final r in dansPeriode) qualClePeriode('${r['date']}', granularite)}..remove('');
  final tendance = [
    for (final k in (cles.toList()..sort())) _ligne(k, qualLibellePeriode(k), null, [for (final r in dansPeriode) if (qualClePeriode('${r['date']}', granularite) == k) r], questions),
  ];

  final tous = qualCommentairesLibres(enquete, dansPeriode, points: points);
  final publies = qualCommentairesPublies(tous);
  final comptes = <QualThemeCompte>[];
  for (final t in themes) {
    var n = 0;
    for (final c in publies) {
      final txt = normaliser(c.texte);
      if (t.motsCles.any(txt.contains)) n++;
    }
    if (n > 0) comptes.add(QualThemeCompte(t.id, t.libelle, n));
  }
  comptes.sort((a, b) {
    final c = b.nombre.compareTo(a.nombre);
    return c != 0 ? c : a.libelle.compareTo(b.libelle);
  });

  return QualRapportDirection(
      titre: '${enquete['titre'] ?? ''}',
      du: du,
      au: au,
      granularite: granularite == 'semaine' ? 'semaine' : 'mois',
      global: _ligne('tout', 'Ensemble', null, dansPeriode, questions),
      parPoint: parPoint,
      parService: parService,
      tendance: tendance,
      themes: comptes,
      commentaires: publies,
      aModerer: tous.where((c) => c.etat == modAModerer).length,
      masques: tous.where((c) => c.etat == modMasque).length);
}

// --- appréciation du personnel -------------------------------------------------------------------------------------------------------------------

class QualLigneCategorie {
  const QualLigneCategorie({required this.id, required this.libelle, required this.reponses, this.detaille = true, this.noteMoyenne, this.tauxSatisfaction = 'Non calculable'});
  final String id, libelle;

  /// Les réponses de la catégorie : le nombre n'est montré que si [detaille].
  final int reponses;
  final bool detaille;
  final double? noteMoyenne;
  final String tauxSatisfaction;
}

class QualAppreciationPersonnel {
  const QualAppreciationPersonnel({required this.lignes, required this.effectifMinimal, this.total, this.supprimees = 0});
  final List<QualLigneCategorie> lignes;
  final int effectifMinimal;

  /// Le total des réponses : montré seulement s'il ne permet pas de déduire l'effectif d'une catégorie masquée (`null` sinon).
  final int? total;

  /// Le nombre de catégories dont l'effectif est inférieur au minimum (jamais détaillées).
  final int supprimees;

  /// La règle nommée, dite à l'écran.
  static const String codeRegle = 'PETIT_EFFECTIF';
  String get regle => 'Règle « $codeRegle » : une catégorie de moins de $effectifMinimal réponses n’est jamais détaillée (le plancher est de $qualEffectifMinimalPlancher).';
}

/// Le rapport d'appréciation du personnel : agrégé par catégorie. Une catégorie sous l'effectif minimal n'est jamais détaillée ; les catégories masquées dont la somme atteint le
/// minimum sont regroupées en « Autres catégories » ; sinon elles disparaissent du rapport ET le total n'est pas donné (il permettrait de retrouver leur effectif).
QualAppreciationPersonnel qualAppreciationPersonnel({
  required Map<String, Object?> enquete,
  required Iterable<Map<String, Object?>> reponses,
  required List<QualCategoriePersonnel> categories,
  required Object? effectifMinimal,
  String du = '',
  String au = '',
}) {
  final nmin = qualEffectifMinimal(effectifMinimal);
  final questions = [for (final q in (enquete['questions'] as List? ?? const [])) (q as Map).cast<String, Object?>()];
  final actives = [
    for (final r in reponses)
      if (r['enqueteId'] == enquete['id'] && r['statut'] != 'archive' && (du.isEmpty || '${r['date']}'.compareTo(du) >= 0) && (au.isEmpty || '${r['date']}'.compareTo(au) <= 0)) r
  ];
  String? categorieDe(Map<String, Object?> r) {
    final v = normaliser('${_fiche(r['reponses'])?[qualCodeCategorie] ?? ''}').trim();
    for (final c in categories) {
      if (v == normaliser(c.libelle).trim() || v == c.id) return c.id;
    }
    return null;
  }

  QualLigneCategorie agreger(String id, String libelle, List<Map<String, Object?>> reps) {
    var v = 0, s = 0;
    num somme = 0;
    for (final r in reps) {
      final x = _notesDe(_fiche(r['reponses']) ?? const <String, Object?>{}, questions);
      v += x.valides;
      s += x.satisfaites;
      somme += x.somme;
    }
    return QualLigneCategorie(
        id: id,
        libelle: libelle,
        reponses: reps.length,
        noteMoyenne: v == 0 ? null : arrondiJs(somme / v * 10) / 10,
        tauxSatisfaction: v == 0 ? 'Non calculable' : pourcent(s / v * 100));
  }

  final lignes = <QualLigneCategorie>[];
  final masquees = <Map<String, Object?>>[];
  var nSupprimees = 0;
  for (final c in categories) {
    final reps = [for (final r in actives) if (categorieDe(r) == c.id) r];
    if (reps.isEmpty) continue;
    if (reps.length < nmin) {
      masquees.addAll(reps);
      nSupprimees++;
    } else {
      lignes.add(agreger(c.id, c.libelle, reps));
    }
  }
  // Une réponse sans catégorie reconnue est traitée comme une catégorie masquée (jamais détaillée).
  final sans = [for (final r in actives) if (categorieDe(r) == null) r];
  masquees.addAll(sans);
  if (sans.isNotEmpty) nSupprimees++;
  var total = actives.length;
  if (masquees.isNotEmpty) {
    if (masquees.length >= nmin) {
      lignes.add(agreger('autres', 'Autres catégories (effectifs insuffisants regroupés)', masquees));
    } else {
      total = -1;
    }
  }
  return QualAppreciationPersonnel(lignes: lignes, effectifMinimal: nmin, total: total < 0 ? null : total, supprimees: nSupprimees);
}
