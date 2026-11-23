import 'package:sigh_domaine/sigh_domaine.dart';

import '../core/service_parametres.dart';
import 'gestes_magasin.dart';
import 'magasin.dart';

/// La satisfaction au poste (Direction, 23/11/2026, décision AV) : la colle entre `packages/domaine/lib/src/qualite/qual_rapports.dart` et le magasin. Aucune règle ici : les points
/// de collecte, les thèmes, les catégories du personnel et l'effectif minimal se LISENT en base (`qualite.*`, versionnés par date), la modération, le rapport et la règle de petit
/// effectif sont ceux du domaine. La modération s'écrit sur la réponse elle-même (champ `moderation`, une décision par commentaire, historique conservé : RG-14).
class SatisfactionPoste {
  SatisfactionPoste(this.m, {required this.auteur, required this.role, DateTime Function()? horloge, this.gestesEnForce}) : _horloge = horloge ?? DateTime.now;
  final Magasin m;
  final String Function() auteur;
  final String role;
  final DroitsGestes Function()? gestesEnForce;
  final DateTime Function() _horloge;

  String get aujourdhui => parametreDateIso(_horloge());
  ServiceParametres get _service => serviceParametres(m, auteur: auteur, horloge: _horloge);
  DroitsGestes get _gestes => gestesEnForce?.call() ?? gestesDuMagasin(m);

  List<QualPointCollecte> points() => qualPointsCollecte(_service.valeur(qualClePointsCollecte, aujourdhui));
  List<QualTheme> themes() => qualThemes(_service.valeur(qualCleThemesCommentaires, aujourdhui));
  List<QualCategoriePersonnel> categories() => qualCategoriesPersonnel(_service.valeur(qualCleCategoriesPersonnel, aujourdhui));
  int effectifMinimal() => qualEffectifMinimal(_service.valeur(qualCleEffectifMinimal, aujourdhui));

  /// L'enquête de satisfaction des patients (jamais celle du personnel).
  Fiche? enquetePatients() => qualEnqueteSatisfaction(m.collection('enquetes').actives);

  /// L'enquête d'appréciation du personnel, si elle existe.
  Fiche? enquetePersonnel() => m.collection('enquetes').actives.where((e) => qualPorteeEnquete(e) == 'personnel').firstOrNull;

  /// Tous les commentaires libres de l'enquête des patients, avec leur état de modération.
  List<QualCommentaire> commentaires() {
    final e = enquetePatients();
    return e == null ? const [] : qualCommentairesLibres(e, m.collection('reponsesEnquetes').actives, points: points());
  }

  /// Modérer un commentaire : publier ou masquer (motif). Rend `{ok}` ou le refus nommé ; journalisé (RG-12).
  Map<String, Object?> moderer(String reponseId, String code, String decision, {String? motif}) {
    final col = m.collection('reponsesEnquetes');
    final r = qualModerer(
        role: role,
        reponse: col.actives.where((x) => x['id'] == reponseId).firstOrNull,
        code: code,
        decision: decision,
        motif: motif,
        auteur: auteur(),
        date: aujourdhui,
        gestes: _gestes);
    if (r.refus != null) return r.refus!.toJson();
    col.mettreAJour(reponseId, r.patch!);
    m.journaliser(decision == modPublie ? 'Commentaire de satisfaction publié' : 'Commentaire de satisfaction masqué', 'M13', 'reponseEnquete', reponseId, null,
        {'code': code, 'decision': decision, if (motif != null && motif.trim().isNotEmpty) 'motif': motif.trim()});
    return {'ok': true, 'decision': decision};
  }

  /// Le rapport de la Direction (satisfaction des patients) sur la période ; `null` sans enquête.
  QualRapportDirection? rapport({String du = '', String au = '', String granularite = 'mois'}) {
    final e = enquetePatients();
    if (e == null) return null;
    return qualRapportDirection(
        enquete: e, reponses: m.collection('reponsesEnquetes').actives, points: points(), themes: themes(), du: du, au: au, granularite: granularite);
  }

  /// L'appréciation du personnel (agrégée par catégorie, règle de petit effectif) ; `null` sans enquête du personnel.
  QualAppreciationPersonnel? appreciation({String du = '', String au = ''}) {
    final e = enquetePersonnel();
    if (e == null) return null;
    return qualAppreciationPersonnel(
        enquete: e, reponses: m.collection('reponsesEnquetes').actives, categories: categories(), effectifMinimal: _service.valeur(qualCleEffectifMinimal, aujourdhui), du: du, au: au);
  }

  /// Crée le modèle d'appréciation du personnel (une fois) : une collecte distincte, marquée « à valider ». Rend la fiche créée ou `{ok: false, code: 'DEJA_CREE'}`.
  Map<String, Object?> creerEnquetePersonnel() {
    if (enquetePersonnel() != null) {
      return {'ok': false, 'code': 'DEJA_CREE', 'motif': 'Le questionnaire d’appréciation du personnel existe déjà.', 'geste': 'Le modifier à l’écran des enquêtes.'};
    }
    final f = m.collection('enquetes').inserer({...qualModeleAppreciationPersonnel([for (final c in categories()) c.libelle], qualQuestionsPersonnel(_service.valeur(qualCleQuestionsPersonnel, aujourdhui)), aujourdhui: aujourdhui), 'statut': 'actif'}, prefixe: 'ENQ').fiche;
    m.journaliser('Questionnaire d’appréciation du personnel créé', 'M13', 'enquete', '${f['id']}', null, {'portee': 'personnel'});
    return {'ok': true, 'id': f['id']};
  }
}
