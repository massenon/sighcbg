/// M10 (B) — planning & gardes, statistiques de garde / de permanence / de présence, registre des présences, évaluations NS 131, sanctions, primes NS 132.
/// Symboles préfixés `rhb` / `Rhb`. Source : `prototype_html/assets/js/modules/m10-rh.js` et `data.js` ; vecteurs : `test/vecteurs/rhb.json`
/// (engendrés par `prototype_html/build/vecteurs-rh-b.js`, écrans montés dans Chrome).
library;

import '../organisation/fonctions_clinique.dart' show FonctionsClinique;
import '../organisation/services_clinique.dart' show ServicesClinique;
import '../paie/pai_baremes.dart' show PaiTauxPaie, paiPrimeAnciennete;
import '../format/format_fr.dart';
import 'anciennete.dart' show ancienneteClinique;
import '../format/js.dart';
import '../format/recherche.dart' show trierPar;
import '../referentiels/periodes.dart';
import '../stock/points.dart' show dansBornesTexte;

typedef FicheRhb = Map<String, Object?>;

// ---------------------------------------------------------------------------------------------------------------------
// Référentiels (data.js)
// ---------------------------------------------------------------------------------------------------------------------

class RhbTypePlanning {
  const RhbTypePlanning(this.id, this.label, this.court, this.debut, this.fin, this.couleur, this.duree, {this.horairesARenseigner = false});
  final String id, label, court, couleur;
  final String? debut, fin;
  final double duree;

  /// Créneau semé SANS horaires (aucun document ne les fixe) : il se dit « horaires à renseigner » tant que le référentiel ne les porte pas.
  final bool horairesARenseigner;
}

/// La durée d'une vacation, en heures, d'après ses bornes « HH:MM » : une fin qui ne dépasse pas le début passe au lendemain (08:00 → 08:00 = 24 h). Bornes absentes ou illisibles : 0.
double rhbDureeVacation(Object? debut, Object? fin) {
  int? minutes(Object? v) {
    final m = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch('${v ?? ''}'.trim());
    if (m == null) return null;
    final h = int.parse(m.group(1)!), mn = int.parse(m.group(2)!);
    return h > 23 || mn > 59 ? null : h * 60 + mn;
  }

  final d = minutes(debut), f = minutes(fin);
  if (d == null || f == null) return 0;
  final ecart = f > d ? f - d : f - d + 24 * 60;
  return ecart / 60;
}

/// LE RÉFÉRENTIEL DES TYPES DE VACATION (Direction, 06/12/2026) : paramétrable. La graine [rhbTypesPlanningSemence] reprend l'existant ; la collection `typesVacation` du magasin
/// ajoute un type, en remplace un (même `code`) ou l'archive (il sort des listes de saisie, les vacations déjà posées gardent leur libellé). Même mécanique que les fonctions.
class TypesVacation {
  TypesVacation._();

  static const String collection = 'typesVacation';
  static const List<String> tons = ['danger', 'warning', 'info', 'navy', 'success', 'neutral'];

  static Iterable<Map<String, Object?>> Function()? _fiches;

  static void brancher(Iterable<Map<String, Object?>> Function() fiches) => _fiches = fiches;
  static void debrancher() => _fiches = null;

  static String _txt(Object? v) => '${v ?? ''}'.trim();

  static RhbTypePlanning? _depuis(Map<String, Object?> f) {
    final code = _txt(f['code']), libelle = _txt(f['libelle']);
    if (code.isEmpty || libelle.isEmpty) return null;
    final debut = _txt(f['debut']), fin = _txt(f['fin']);
    final ton = _txt(f['ton']);
    final sigle = _txt(f['sigle']);
    return RhbTypePlanning(code, libelle, sigle.isEmpty ? code : sigle, debut.isEmpty ? null : debut, fin.isEmpty ? null : fin, tons.contains(ton) ? ton : 'neutral',
        rhbDureeVacation(debut, fin));
  }

  /// Les types EN VIGUEUR : la graine dans son ordre, puis les ajouts dans l'ordre de la collection ; un type archivé n'y figure pas.
  static List<RhbTypePlanning> en() {
    final fiches = _fiches?.call() ?? const <Map<String, Object?>>[];
    if (fiches.isEmpty) return rhbTypesPlanningSemence;
    final m = <String, RhbTypePlanning>{for (final t in rhbTypesPlanningSemence) t.id: t};
    for (final f in fiches.toList().reversed) {
      final code = _txt(f['code']);
      if (code.isEmpty) continue;
      if (f['statut'] == 'archive') {
        m.remove(code);
        continue;
      }
      final t = _depuis(f);
      if (t != null) m[code] = t;
    }
    return m.values.toList();
  }

  /// Un type par son code, ARCHIVÉ COMPRIS (une vacation déjà posée garde son libellé) : la collection, sinon la graine.
  static RhbTypePlanning? parCode(Object? id) {
    for (final f in _fiches?.call() ?? const <Map<String, Object?>>[]) {
      if (_txt(f['code']) == '$id') {
        final t = _depuis(f);
        if (t != null) return t;
      }
    }
    for (final t in rhbTypesPlanningSemence) {
      if (t.id == id) return t;
    }
    return null;
  }

  /// Le contrôle d'une saisie du référentiel : un refus se nomme (`code`, `motif`, `geste`) ; `null` si la fiche est recevable.
  static ({String code, String motif, String geste})? controler(Map<String, Object?> saisie, {Iterable<Map<String, Object?>> existantes = const [], Object? idCourant}) {
    final code = _txt(saisie['code']), libelle = _txt(saisie['libelle']);
    if (!RegExp(r'^[a-z0-9_]{2,30}$').hasMatch(code)) {
      return (code: 'TYPE_VACATION_CODE', motif: 'Le code d’un type de vacation s’écrit en minuscules, chiffres et « _ » (2 à 30 caractères).', geste: 'Corriger le code.');
    }
    if (libelle.isEmpty) return (code: 'TYPE_VACATION_LIBELLE', motif: 'Le libellé du type de vacation est obligatoire.', geste: 'Saisir un libellé.');
    for (final f in existantes) {
      if (f['statut'] != 'archive' && f['id'] != idCourant && _txt(f['code']) == code) {
        return (code: 'TYPE_VACATION_DOUBLON', motif: 'Le code « $code » est déjà porté par un autre type de vacation.', geste: 'Modifier le type existant, ou choisir un autre code.');
      }
    }
    final debut = _txt(saisie['debut']), fin = _txt(saisie['fin']);
    if (debut.isEmpty != fin.isEmpty) {
      return (code: 'TYPE_VACATION_HORAIRES', motif: 'Une vacation porte ses deux horaires, ou aucun (repos, congé, absence).', geste: 'Saisir le début ET la fin, ou vider les deux.');
    }
    if (debut.isNotEmpty && rhbDureeVacation(debut, fin) == 0) {
      return (code: 'TYPE_VACATION_HORAIRES', motif: 'Les horaires s’écrivent « HH:MM » (08:00, 18:30).', geste: 'Corriger les horaires.');
    }
    return null;
  }
}

/// Les types de vacation EN VIGUEUR (graine + référentiel `typesVacation` du magasin).
List<RhbTypePlanning> get rhbTypesPlanning => TypesVacation.en();

/// LA GRAINE du référentiel (`D.TYPES_PLANNING` de la maquette) : modifiable au référentiel. Les créneaux matin, après-midi, nuit et astreinte (Direction, 06/12/2026) sont semés SANS
/// horaires : aucun document ne les fixe, ils se disent « horaires à renseigner » et ne comptent aucune heure tant que le référentiel ne les porte pas.
const rhbTypesPlanningSemence = <RhbTypePlanning>[
  RhbTypePlanning('garde', 'Garde 24h', 'G', '08:00', '08:00', 'danger', 24),
  RhbTypePlanning('garde_hospi', 'Garde hospitalisation', 'GH', '08:00', '08:00', 'danger', 24),
  RhbTypePlanning('garde_soins', 'Garde soins', 'GS', '08:00', '18:30', 'warning', 10.5),
  RhbTypePlanning('permanence', 'Permanence', 'P', '08:00', '18:00', 'info', 10),
  RhbTypePlanning('soiree', 'Soirée', 'S', '18:00', '08:00', 'navy', 14),
  RhbTypePlanning('entretien_general', 'Entretien général de la journée', 'EGJ', '08:00', '18:00', 'info', 10),
  RhbTypePlanning('repos24', 'Repos 24h', 'R', null, null, 'neutral', 0),
  RhbTypePlanning('repos48', 'Repos 48h', 'R48', null, null, 'neutral', 0),
  RhbTypePlanning('conge', 'Congé', 'C', null, null, 'success', 0),
  RhbTypePlanning('absence', 'Absence', 'A', null, null, 'warning', 0),
  RhbTypePlanning('remplacement', 'Remplacement', 'Rp', null, null, 'navy', 0),
  RhbTypePlanning('incineration', 'Incinération des déchets', 'INC', '16:00', '18:00', 'warning', 2),
  RhbTypePlanning('matin', 'Matin', 'M', null, null, 'info', 0, horairesARenseigner: true),
  RhbTypePlanning('apres_midi', 'Après-midi', 'AM', null, null, 'info', 0, horairesARenseigner: true),
  RhbTypePlanning('nuit', 'Nuit', 'N', null, null, 'navy', 0, horairesARenseigner: true),
  RhbTypePlanning('astreinte', 'Astreinte', 'AST', null, null, 'warning', 0, horairesARenseigner: true),
];

RhbTypePlanning? rhbTypePlanning(Object? id) => TypesVacation.parCode(id);

String rhbTypePlanningLabel(Object? id) => rhbTypePlanning(id)?.label ?? '$id';
String rhbTypePlanningTon(Object? id) => rhbTypePlanning(id)?.couleur ?? 'neutral';

/// `REGLES_PLANNING` — le régime de travail de chaque catégorie, relevé sur les plannings. Le MAGASIN les porte aussi (`regimesTravail`,
/// administrable) ; cette liste est le repli (`D.regleDe`).
class RhbRegle {
  const RhbRegle(this.fonctions, this.libelle, this.vacations, this.repos, this.cycle, this.source, this.mention,
      {this.honoraire, this.honorairePeriodicite});
  final List<String> fonctions, vacations;
  final String libelle, source, mention;
  final String? repos, honorairePeriodicite;
  final int cycle;
  final int? honoraire;
}

/// L'honoraire mensuel de l'incinération : la prime d'incinération de la note de service des primes (aide-soignant, forfait mensuel). UN SEUL LITTÉRAL (lot 1 de l'inventaire des
/// valeurs en dur) : la graine de la grille NS 132 ([rhbPrimesOrigine]) et celle du régime « Incinération » ([rhbReglesPlanning]) le lisent ; les valeurs en vigueur
/// vivent au magasin (`grillePrimes`, `regimesTravail`), versionnées.
const int rhbIncinerationMensuelleSemence = 5000;

const rhbReglesPlanning = <RhbRegle>[
  RhbRegle(['medecin'], 'Médecins', ['garde'], 'repos48', 2, 'Planning de travail des médecins',
      'Garde de 24 h (08h→08h), suivie d’un repos de 48 h.'),
  RhbRegle(['infirmier'], 'Infirmiers', ['garde_soins', 'garde_hospi'], 'repos48', 3, 'Planning de travail des infirmiers',
      'Deux postes distincts : garde soins de 08h à 18h30 et garde hospitalisation de 08h à 08h. Vingt jours travaillés par mois et par agent.'),
  RhbRegle(['sage_femme'], 'Sages-femmes', ['garde'], 'repos24', 2, 'Planning de travail des sages-femmes',
      'Garde de 24 h en alternance quotidienne, suivie d’un repos de 24 h.'),
  RhbRegle(['aide_soignant'], 'Aides-soignants', ['garde'], 'repos48', 3, 'Planning de travail des aides-soignants',
      'Rotation à trois : un agent de garde, deux au repos.'),
  RhbRegle(['accueil', 'caissiere'], 'Secrétaires médicaux et caisse', ['garde', 'permanence'], 'repos24', 3,
      'Planning de travail des secrétaires', 'Garde de 24 h et permanence de 08h à 18h ; pas de permanence le dimanche.'),
  RhbRegle(['entretien'], 'Agents d’entretien', ['permanence', 'entretien_general'], null, 3, 'Planning des agents d’entretien',
      'Rotation « P » (permanence) et « EGJ » (entretien général de la journée).'),
  RhbRegle(['securite'], 'Agents de sécurité', ['garde', 'soiree'], 'repos24', 3, 'Planning des agents de sécurité',
      'Rotation « G » (garde 24 h), « S » (soirée de 18h à 8h) et « R » (repos).'),
  RhbRegle(['aide_soignant', 'entretien'], 'Incinération des déchets de l’hôpital', ['incineration'], null, 7,
      'NS n° 132/07/DM/DA/CBG/2026 — prime d’incinération',
      'Incinération des déchets hospitaliers, poste hebdomadaire rémunéré 5 000 FCFA par mois au titre de la prime d’incinération.',
      honoraire: rhbIncinerationMensuelleSemence, honorairePeriodicite: 'mensuelle'),
];

RhbRegle? rhbRegleDe(String? fonction) {
  for (final r in rhbReglesPlanning) {
    if (r.fonctions.contains(fonction)) return r;
  }
  return null;
}

/// Un régime lu au magasin (`regimesTravail`) ou, à défaut, au repli : ce que l'écran en fait (libellé, vacations, repos, mention).
class RhbRegimeVu {
  const RhbRegimeVu(this.libelle, this.vacations, this.repos, this.mention);
  final String libelle, mention;
  final List<String> vacations;
  final String? repos;
}

List<String> _liste(Object? v) => [for (final x in (v as List? ?? const [])) '$x'];

/// `regleDe(fonction)` de l'écran de planning : le premier régime ACTIF du magasin qui couvre la fonction, sinon le repli de `data.js`.
RhbRegimeVu? rhbRegimeDe(List<FicheRhb> regimesActifs, String? fonction) {
  for (final r in regimesActifs) {
    if (_liste(r['fonctions']).contains(fonction)) {
      return RhbRegimeVu('${r['libelle']}', _liste(r['vacations']), r['repos'] == null || r['repos'] == '' ? null : '${r['repos']}', '${r['mention'] ?? ''}');
    }
  }
  final d = rhbRegleDe(fonction);
  return d == null ? null : RhbRegimeVu(d.libelle, d.vacations, d.repos, d.mention);
}

List<String> get rhbServices => ServicesClinique.libelles();

class RhbFonction {
  const RhbFonction(this.id, this.label, this.categorie);
  final String id, label, categorie;
}

const rhbFonctions = <RhbFonction>[
  RhbFonction('aide_soignant', 'Aide-soignant(e)', 'Paramédical'),
  RhbFonction('caissiere', 'Caissière', 'Administratif'),
  RhbFonction('accueil', 'Accueil / Secrétaire médical', 'Administratif'),
  RhbFonction('infirmier', 'Infirmier(ère)', 'Paramédical'),
  RhbFonction('sage_femme', 'Sage-femme', 'Paramédical'),
  RhbFonction('tsl', 'TSL (Technicien Supérieur de Laboratoire)', 'Technique'),
  RhbFonction('biomedical', 'Ingénieur biomédical', 'Technique'),
  RhbFonction('medecin', 'Médecin', 'Médical'),
  RhbFonction('direction', 'Direction', 'Direction'),
  RhbFonction('comptable', 'Comptable', 'Administratif'),
  RhbFonction('stock', 'Gestionnaire de stock', 'Logistique'),
  RhbFonction('dispensatrice', 'Dispensatrice', 'Pharmacie'),
  RhbFonction('securite', 'Agent de sécurité', 'Support'),
  RhbFonction('entretien', 'Agent d’entretien', 'Support'),
  RhbFonction('chauffeur', 'Chauffeur coursier', 'Support'),
];

/// `fonctionLabel(id)` — l'identifiant lui-même s'il est inconnu.
String rhbFonctionLabel(Object? id) {
  for (final f in rhbFonctions) {
    if (f.id == id) return f.label;
  }
  return '$id';
}

// ---------------------------------------------------------------------------------------------------------------------
// NS 131 : barème d'évaluation et de sanction (la note d'origine ; les évaluations lisent le barème EN VIGUEUR À LEUR DATE, voir rhbCriteresALaDate)
// ---------------------------------------------------------------------------------------------------------------------

const rhbNs131Reference = 'NS 131/07/DM/DA/CBG/2026';

/// Un texte TEL QU'UN ÉCRAN LE MONTRE, sans mention de note de service (Direction, 25/11/2026, images 179 et 181) : aucune « (NS 131) », « — NS 131/07/… » ni
/// « NS n° 132/… » ne s'affiche sur un écran. La donnée de base (référence de la note, source d'un barème, journal, pièces imprimées) reste entière ; seul l'affichage
/// passe par cette fonction. Une référence seule devient [siVide].
String sansMentionNoteService(String texte, {String siVide = ''}) {
  // Un texte SANS mention reste EXACTEMENT ce qu'il est (« — aperçu — » garde ses tirets) : le nettoyage ne s'applique qu'à ce qui contenait une référence.
  if (!_mentionNoteService.hasMatch(texte)) return texte.trim().isEmpty ? siVide : texte;
  final t = texte
      .replaceAll(_mentionNoteService, '')
      .replaceAll(RegExp(r' {2,}'), ' ')
      .replaceAll(' ,', ',')
      .replaceAll(' .', '.')
      .trim()
      .replaceFirst(RegExp(r'^[—:,]\s*'), '')
      .replaceFirst(RegExp(r'\s*[—:]$'), '');
  return t.isEmpty ? siVide : t;
}
final _mentionNoteService =
    RegExp(r'\s*\((?:[^()]*?\s)?NS (?:n° )?\d+(?:/[A-Za-z0-9]+)*\)|\s*—\s*NS (?:n° )?\d+(?:/[A-Za-z0-9]+)*|\s*\bNS (?:n° )?\d+(?:/[A-Za-z0-9]+)*');
const rhbNs131DateEffet = '2026-07-13';
const rhbNs131DateSignature = '2026-07-13';
const rhbNs131Version = 1;
const rhbNs131Statut = 'ACTIVE';
/// Le signataire d'une note de service est une QUALITÉ : son nom se lit au dossier du personnel (`paiSignataire`), jamais dans le code.
const rhbNs131Signataire = 'Directeur Médical';
const rhbNs131Ampliation = 'Intéressés 41 — Archive 01';
const rhbNs131Mention = 'Abroge toute disposition antérieure contraire.';

class RhbNiveau {
  const RhbNiveau(this.id, this.label, this.aide);
  final String id, label, aide;
}

const rhbNiveaux = <RhbNiveau>[
  RhbNiveau('bonne', 'Bonne', 'Aucune sanction'),
  RhbNiveau('moyenne', 'Moyenne', '1er niveau de faute — 1 à 2 manquements'),
  RhbNiveau('faible', 'Faible à mauvaise', '2e niveau de faute — 3 manquements et plus'),
];

class RhbCritere {
  const RhbCritere(this.num, this.id, this.label, this.criteres, this.moyenne, this.faible, {this.bonne = 0});
  final String num, id, label;
  final List<String> criteres;
  final int moyenne, faible, bonne;

  /// `sanctions[niveau]` : « bonne » vaut 0 au barème d'origine (le barème administrable peut en porter une autre).
  int sanction(Object? niveau) => niveau == 'moyenne' ? moyenne : niveau == 'faible' ? faible : niveau == 'bonne' ? bonne : 0;
}

const rhbCriteres = <RhbCritere>[
  RhbCritere('01', 'ponctualite', 'Ponctualité et assiduité',
      ['Retard', 'Sortie non autorisée', 'Absence au poste', 'Assemblée de bavardage', 'Dormir aux heures de travail', 'Usage de portable'], 6, 10),
  RhbCritere('02', 'execution', 'Exécution des tâches', ['Tâches non exécutées', 'Tâches mal exécutées'], 10, 15),
  RhbCritere('03', 'attitude', 'Attitude envers les patients',
      ['Parler mal au malade', 'Dispute avec malade', 'Insulter ou critiquer le malade', 'Renvoi de malade'], 6, 10),
  RhbCritere('04', 'hierarchie', 'Respect de la hiérarchie', ['Manque de courtoisie', 'Indiscrétion', 'Manque d’intégrité'], 6, 10),
];

/// Le total (% du brut) pour `{critereId: niveauId}` sur le barème d'ORIGINE de la note. Les évaluations n'utilisent plus que
/// [rhbPrelevementALaDate] (écart E650 levé) ; celui-ci reste le repli d'un magasin sans barème.
int rhbPrelevement(Map<String, Object?> criteres) =>
    rhbCriteres.fold<int>(0, (t, c) => t + c.sanction(criteres[c.id]));

int _entierRhb(Object? v) => nombreOuZero(v).toInt();

/// `criteresBaremeALaDate(date)` (E650) : le barème EN VIGUEUR à [date] (ISO). [bareme] et [historique] sont les fiches ACTIVES de `baremeNS131`
/// (version courante, `dateEffet`) et `historiqueBareme` (versions sorties, `dateEffet` à `dateFin`). Antérieure à la version courante : la version
/// sortante qui couvrait la date, à défaut la note d'origine. Un critère retiré reste en vigueur aux dates que sa version couvre. Sans aucune fiche,
/// la note d'origine. Triés par numéro.
List<RhbCritere> rhbCriteresALaDate(List<FicheRhb> bareme, List<FicheRhb> historique, String date) {
  RhbCritere entree(FicheRhb b, String id) {
    final sa = (b['sanctions'] as Map?) ?? const {};
    return RhbCritere('${b['num']}', id, '${b['label']}', [for (final x in (b['criteres'] as List?) ?? const []) '$x'], _entierRhb(sa['moyenne']),
        _entierRhb(sa['faible']),
        bonne: _entierRhb(sa['bonne']));
  }

  bool vide(Object? v) => v == null || v == '';
  final out = <RhbCritere>[];
  final vus = <String>{};
  for (final b in bareme) {
    final id = '${b['critereId']}';
    vus.add(id);
    if (vide(b['dateEffet']) || date.compareTo('${b['dateEffet']}') >= 0) {
      out.add(entree(b, id));
      continue;
    }
    final v = trierPar([
      for (final x in historique)
        if (x['critereId'] == b['critereId'] &&
            (vide(x['dateEffet']) || date.compareTo('${x['dateEffet']}') >= 0) &&
            (vide(x['dateFin']) || date.compareTo('${x['dateFin']}') <= 0))
          x
    ], (x) => '${x['dateEffet']}', descendant: true);
    if (v.isNotEmpty) {
      out.add(entree(v.first, id));
      continue;
    }
    final o = rhbCriteres.where((c) => c.id == id).firstOrNull;
    if (o != null) out.add(o);
  }
  for (final x in historique) {
    final id = '${x['critereId']}';
    if (vus.contains(id)) continue;
    if ((vide(x['dateEffet']) || date.compareTo('${x['dateEffet']}') >= 0) && (vide(x['dateFin']) || date.compareTo('${x['dateFin']}') <= 0)) {
      vus.add(id);
      out.add(entree(x, id));
    }
  }
  if (bareme.isEmpty && historique.isEmpty) out.addAll(rhbCriteres);
  out.sort((a, b) => a.num.compareTo(b.num));
  return out;
}

/// `prelevementALaDate(criteres, date)` (E650) : le total (% du brut) pour `{critereId: niveauId}` sous le barème de [date].
int rhbPrelevementALaDate(Map<String, Object?> criteres, List<FicheRhb> bareme, List<FicheRhb> historique, String date) =>
    rhbCriteresALaDate(bareme, historique, date).fold<int>(0, (t, c) => t + c.sanction(criteres[c.id]));

/// La date du barème d'une évaluation : celle qu'elle porte (`dateBareme`), sinon la date d'effet de la note d'origine.
String rhbDateBaremeDe(Map<String, Object?>? evaluation) {
  final d = evaluation?['dateBareme'];
  return d == null || d == '' ? rhbNs131DateEffet : '$d';
}

/// `Math.round(salaire * pct / 100)`.
int rhbMontantPrelevement(Object? salaire, Object? pct) => arrondiJs(nombreOuZero(salaire) * nombreOuZero(pct) / 100).toInt();

// ---------------------------------------------------------------------------------------------------------------------
// NS 132 — grille des primes diverses, DATÉE (RG-11 : jamais changer une prime déjà calculée)
// ---------------------------------------------------------------------------------------------------------------------

const rhbNs132Reference = 'NS n° 132/07/DM/DA/CBG/2026';
const rhbNs132Objet = 'Primes diverses';
const rhbNs132DateEffet = '2026-07-13';
const rhbNs132DateSignature = '2026-07-13';
const rhbNs132Version = 1;
const rhbNs132Statut = 'ACTIVE';
const rhbNs132Signataire = 'Directeur Médical';
const rhbNs132RecuPar = 'l’agent destinataire — reçu le 13/07/2026';

class RhbPrimeOrigine {
  const RhbPrimeOrigine(this.id, this.label, this.mode, this.montants);
  final String id, label, mode;
  final Map<String, int> montants;
}

/// Le barème d'ORIGINE de la note (`NS132.primes`) : repli du moteur, indépendant du magasin. C'est la GRAINE UNIQUE de la grille (lot 1 de l'inventaire des valeurs
/// en dur) : la paie la lit (`paiPrimesNs132`) au lieu d'en tenir une seconde copie ; la grille en vigueur vit au magasin (`grillePrimes`, semée et versionnée).
const rhbPrimesOrigine = <RhbPrimeOrigine>[
  RhbPrimeOrigine('permanence', 'Permanence', 'occurrence', {'aide_soignant': 600, 'caissiere': 600, 'accueil': 700, 'infirmier': 800, 'sage_femme': 800, 'tsl': 800}),
  RhbPrimeOrigine('garde', 'Garde', 'occurrence', {'aide_soignant': 900, 'caissiere': 900, 'accueil': 900, 'infirmier': 1500, 'sage_femme': 1500, 'tsl': 1500}),
  RhbPrimeOrigine('aide_bloc', 'Aide bloc', 'occurrence', {'aide_soignant': 500, 'caissiere': 500, 'accueil': 500, 'infirmier': 500, 'sage_femme': 500}),
  RhbPrimeOrigine('bloc_fixe', 'Prime de bloc fixe', 'fixe', {'aide_soignant': 10000, 'infirmier': 10000}),
  RhbPrimeOrigine('hydrotubation', 'Hydrotubation', 'occurrence', {'infirmier': 1300}),
  RhbPrimeOrigine('accouchement', 'Accouchement', 'occurrence', {'sage_femme': 1000}),
  RhbPrimeOrigine('caisse', 'Caisse', 'fixe', {'caissiere': 10000}),
  RhbPrimeOrigine('urgence', 'Urgence', 'occurrence', {'tsl': 2500}),
  RhbPrimeOrigine('incineration', 'Incinération', 'fixe', {'aide_soignant': rhbIncinerationMensuelleSemence}),
  RhbPrimeOrigine('accueil', 'Accueil', 'fixe', {'accueil': 7000}),
  RhbPrimeOrigine('circoncision', 'Circoncision', 'occurrence', {'sage_femme': 1000}),
];

/// Les six colonnes de la grille imprimée (fonctions éligibles aux primes).
const rhbColonnesPrimes = ['aide_soignant', 'caissiere', 'accueil', 'infirmier', 'sage_femme', 'tsl'];

/// LES FONCTIONS QUI PEUVENT PORTER UNE PRIME (Direction, 26/11/2026) : toutes les fonctions actives de la clinique ([FonctionsClinique] : fonctions de départ et fonctions créées à l'écran « Fonctions »),
/// plus celles qu'une prime de [grilles] porte déjà (même devenue archivée). Une fonction créée après coup peut donc recevoir une prime, sans qu'aucune liste ne soit écrite ici ;
/// [rhbColonnesPrimes] reste la liste de la note de service d'origine, imprimée telle quelle.
List<String> rhbFonctionsDePrime(Iterable<Map<String, Object?>> grilles) {
  final codes = <String>[for (final e in FonctionsClinique.en()) e.key];
  for (final g in grilles) {
    final m = g['montants'];
    if (m is Map) {
      for (final k in m.keys) {
        if (!codes.contains('$k')) codes.add('$k');
      }
    }
  }
  return codes;
}

/// Les fonctions à montrer en COLONNES de la grille : celles qu'une prime porte (un montant non nul), dans l'ordre des fonctions de la clinique ; la grille ne s'élargit pas de vingt colonnes vides.
List<String> rhbColonnesDeGrille(Iterable<Map<String, Object?>> grilles) {
  final portees = <String>{};
  for (final g in grilles) {
    final m = g['montants'];
    if (m is Map) {
      for (final e in m.entries) {
        if (e.value is num && (e.value as num) != 0) portees.add('${e.key}');
      }
    }
  }
  return [for (final f in rhbFonctionsDePrime(grilles)) if (portees.contains(f)) f];
}

num _montantDe(Object? montants, String fonction) {
  final v = (montants as Map?)?[fonction];
  return v is num && v != 0 ? v : 0;
}

num rhbMontantOrigine(String primeId, String fonction) {
  for (final p in rhbPrimesOrigine) {
    if (p.id == primeId) return p.montants[fonction] ?? 0;
  }
  return 0;
}

/// `D.NS132.montant(primeId, fonction, date)` — [grille] et [historique] sont les fiches ACTIVES des collections `grillePrimes` et `historiquePrimes`.
///
/// Sans date, ou si la version courante était déjà en vigueur : la grille du jour. Sinon on remonte l'historique jusqu'à la version en vigueur ce
/// jour-là ; faute d'en trouver, le barème d'origine. UNE PRIME RETIRÉE (archivée) reçoit une DATE DE FIN (E651) : la version sortante s'applique
/// jusqu'à elle (incluse), la paie ne la lit plus après ni sans date.
num rhbMontantPrime(List<FicheRhb> grille, List<FicheRhb> historique, String primeId, String fonction, [String? date]) {
  FicheRhb? courant;
  for (final x in grille) {
    if (x['primeId'] == primeId) {
      courant = x;
      break;
    }
  }
  if (courant == null) {
    final traces = [for (final v in historique) if (v['primeId'] == primeId) v];
    if (traces.isEmpty) return rhbMontantOrigine(primeId, fonction);
    if (date != null && date.isNotEmpty) {
      final couvrantes = trierPar([
        for (final v in traces)
          if ((v['dateEffet'] == null || v['dateEffet'] == '' || date.compareTo('${v['dateEffet']}') >= 0) &&
              (v['dateFin'] == null || v['dateFin'] == '' || date.compareTo('${v['dateFin']}') <= 0))
            v
      ], (v) => '${v['dateEffet']}', descendant: true);
      if (couvrantes.isNotEmpty) return _montantDe(couvrantes.first['montants'], fonction);
    }
    if (traces.any((v) => v['retiree'] == true)) {
      final debuts = [for (final v in traces) '${v['dateEffet'] ?? ''}']..sort();
      if (date == null || date.isEmpty || date.compareTo(debuts.first) >= 0) return 0;
    }
    return rhbMontantOrigine(primeId, fonction);
  }
  final effet = courant['dateEffet'];
  if (date == null || date.isEmpty || effet == null || effet == '' || date.compareTo('$effet') >= 0) {
    return _montantDe(courant['montants'], fonction);
  }
  final versions = [
    for (final v in historique)
      if (v['primeId'] == primeId &&
          (v['dateEffet'] == null || v['dateEffet'] == '' || date.compareTo('${v['dateEffet']}') >= 0) &&
          (v['dateFin'] == null || v['dateFin'] == '' || date.compareTo('${v['dateFin']}') <= 0))
        v
  ];
  final tri = trierPar(versions, (v) => '${v['dateEffet']}', descendant: true);
  if (tri.isNotEmpty) return _montantDe(tri.first['montants'], fonction);
  return rhbMontantOrigine(primeId, fonction);
}

class RhbPrimeDef {
  const RhbPrimeDef(this.id, this.label, this.mode);
  final String id, label, mode;
}

/// `D.NS132.primesALaDate()` (E651) : le barème d'origine PLUS les primes créées à l'écran (grille ou historique) : une prime créée entre ainsi
/// dans les primes fixes du mois.
List<RhbPrimeDef> rhbPrimesALaDate(List<FicheRhb> grille, List<FicheRhb> historique) {
  final out = [for (final p in rhbPrimesOrigine) RhbPrimeDef(p.id, p.label, p.mode)];
  final ids = {for (final p in out) p.id};
  for (final x in [...grille, ...historique]) {
    final id = '${x['primeId'] ?? ''}';
    if (id.isEmpty || ids.contains(id)) continue;
    ids.add(id);
    out.add(RhbPrimeDef(id, '${x['label']}', '${x['mode']}'));
  }
  return out;
}

/// `D.NS132.beneficiaires(primeId, date)` (E654) : `null` tant que la prime fixe n'a AUCUNE désignation (règle d'attente : tous les agents de la
/// fonction) ; sinon les identifiants des agents désignés à [date] (`debut` à `fin`). [designations] : fiches ACTIVES de `beneficiairesPrimes`.
List<String>? rhbBeneficiaires(List<FicheRhb> designations, String primeId, [String? date]) {
  final l = [for (final x in designations) if (x['primeId'] == primeId) x];
  if (l.isEmpty) return null;
  final sans = date == null || date.isEmpty;
  return [
    for (final x in l)
      if ((sans || x['debut'] == null || x['debut'] == '' || date.compareTo('${x['debut']}') >= 0) &&
          (sans || x['fin'] == null || x['fin'] == '' || date.compareTo('${x['fin']}') <= 0))
        '${x['agentId']}'
  ];
}

/// `D.NS132.montantAgent(primeId, agent, date)` (E654) : le montant pour UN agent ; un forfait désigné ne revient qu'à ses bénéficiaires.
num rhbMontantAgent(List<FicheRhb> grille, List<FicheRhb> historique, List<FicheRhb> designations, String primeId, Object? agentId, String fonction,
    [String? date]) {
  final m = rhbMontantPrime(grille, historique, primeId, fonction, date);
  if (m == 0) return 0;
  final def = rhbPrimesALaDate(grille, historique).where((p) => p.id == primeId).firstOrNull;
  if (def != null && def.mode == 'fixe') {
    final liste = rhbBeneficiaires(designations, primeId, date);
    if (liste != null && !liste.contains('$agentId')) return 0;
  }
  return m;
}

// ---------------------------------------------------------------------------------------------------------------------
// Planning : comptages, incompatibilité, portée
// ---------------------------------------------------------------------------------------------------------------------

/// Les ÉTATS de validation d'une VACATION (`validationEtat`) : les seules chaînes qui les désignent dans le code. Une vacation posée par un fileul naît [vacationEtatAValider]
/// jusqu'à l'application de la mère, qui la passe [vacationEtatValidee] ; [vacationEtatRefusee] clôt une proposition écartée. Un état ABSENT (jeu d'origine, pose directe d'avant le circuit)
/// se lit validé : compatibilité, aucune vacation ancienne n'est perdue. (Les pièces à circuit — pointage, congé, mission — ont leurs propres états, `valide`/`refuse`.)
const String vacationEtatValidee = 'validee';
const String vacationEtatAValider = 'a_valider';
const String vacationEtatRefusee = 'refuse';

/// RG-11 — UNE SEULE FONCTION dit si une vacation du planning COMPTE (primes, honoraires du régime, bulletin, « Mon espace », statistiques de garde et de
/// permanence) : elle est validée, ou elle date d'avant le circuit de validation (aucun état écrit = lue validée). Une vacation « à valider » (ou refusée)
/// ne rapporte RIEN tant qu'elle n'est pas validée ; une fois validée (état [vacationEtatValidee]), elle compte, sans autre geste. Toute vue qui compte des gardes ou des
/// permanences passe par elle : un filtre recopié à chaque endroit diverge au premier état ajouté.
bool vacationCompteRh(Map<String, Object?> vacation) {
  final e = vacation['validationEtat'];
  return e == null || e == '' || e == vacationEtatValidee;
}

/// Une vacation EN ATTENTE de validation par la mère : ni comptée, ni perdue — l'écran de paie et le bulletin la SIGNALENT ([vacationsEnAttentePhrase]).
bool vacationEnAttenteRh(Map<String, Object?> vacation) => vacation['validationEtat'] == vacationEtatAValider;

/// Le libellé lu à l'écran : « Validée » (état validé ou absent), « À valider » ou « Refusée ». Un seul mot par état, partout.
String vacationEtatLibelleRh(Map<String, Object?> vacation) => switch (vacation['validationEtat']) {
      vacationEtatAValider => 'À valider',
      vacationEtatRefusee => 'Refusée',
      _ => 'Validée',
    };

/// La phrase d'avertissement du bulletin et de l'écran de paie : « N vacation(s) en attente de validation ne sont pas payées ». `null` quand [n] est nul.
String? vacationsEnAttentePhrase(int n) => n <= 0 ? null : '$n vacation(s) en attente de validation ne sont pas payées';

/// `compter(employeId, annee, mois, type)` — [mois] de 1 à 12. Seules les vacations VALIDÉES comptent ([vacationCompteRh]).
int rhbCompter(List<FicheRhb> planning, Object? employeId, int annee, int mois, String type) {
  var n = 0;
  for (final p in planning) {
    if (p['employeId'] != employeId || p['type'] != type || !vacationCompteRh(p)) continue;
    final d = '${p['date']}';
    if (d.length >= 7 && int.tryParse(d.substring(0, 4)) == annee && int.tryParse(d.substring(5, 7)) == mois) n++;
  }
  return n;
}

/// Le jour [n] jours avant [jour] (ISO), en jours calendaires.
String rhbJourAvant(DateTime jour, int n) => iso(ajouterJours(jour, -n));

/// Le contrôle d'incompatibilité de l'affectation (`affecter`) : une garde de 24 h interdit d'en programmer une autre pendant le repos qui la
/// suit (24 h, ou 48 h pour un régime à `repos48`). Renvoie le JOUR de la garde en cause (ISO), ou `null` si l'affectation est possible.
String? rhbIncompatibiliteGarde(List<FicheRhb> planningActif,
    {required Object? employeId, required DateTime jour, required String type, required String? repos}) {
  if (type != 'garde' && type != 'garde_hospi') return null;
  final joursRepos = repos == 'repos48' ? 2 : 1;
  for (var k = 1; k <= joursRepos; k++) {
    final veille = rhbJourAvant(jour, k);
    final trouvee = planningActif.any((p) => p['employeId'] == employeId && p['date'] == veille && (p['type'] == 'garde' || p['type'] == 'garde_hospi'));
    if (trouvee) return veille;
  }
  return null;
}

/// Les vacations proposées à l'affectation : celles du régime de la catégorie, plus le repos et les quatre absences (aucun poste étranger à la fonction).
List<String> rhbVacationsAutorisees(RhbRegimeVu? regime) => regime == null
    ? [for (final t in rhbTypesPlanning) t.id]
    : [...regime.vacations, ...[regime.repos, 'conge', 'absence', 'remplacement'].whereType<String>().where((s) => s.isNotEmpty)];

/// Les vacations qu'une modification de régime touche : adossées à l'une de ses fonctions, déjà effectuées (avant [aujourdhui]) ou à venir.
({List<FicheRhb> concernees, List<FicheRhb> passees, List<FicheRhb> futures}) rhbVacationsDuRegime(
    List<FicheRhb> planningActif, List<String> fonctions, String aujourdhui) {
  final c = [for (final v in planningActif) if (fonctions.contains(v['fonction'])) v];
  return (
    concernees: c,
    passees: [for (final v in c) if ('${v['date']}'.compareTo(aujourdhui) < 0) v],
    futures: [for (final v in c) if ('${v['date']}'.compareTo(aujourdhui) >= 0) v],
  );
}

// ---------------------------------------------------------------------------------------------------------------------
// Statistiques de garde
// ---------------------------------------------------------------------------------------------------------------------

class RhbPeriodeGarde {
  const RhbPeriodeGarde(this.id, this.label, this.jours);
  final String id, label;
  final int? jours;
}

const rhbPeriodesGarde = <RhbPeriodeGarde>[
  RhbPeriodeGarde('semaine', 'Semaine', 7),
  RhbPeriodeGarde('mois', 'Mois', 30),
  RhbPeriodeGarde('trimestre', 'Trimestre', 91),
  RhbPeriodeGarde('semestre', 'Semestre', 182),
  RhbPeriodeGarde('annee', 'Année', 365),
  RhbPeriodeGarde('libre', 'Plage libre', null),
];

/// Les types de vacation qui comptent comme du travail effectué : repos et congés en sont EXCLUS (les compter ferait des agents les plus reposés
/// les plus chargés).
const rhbVacationsTravaillees = [
  'garde', 'garde_hospi', 'garde_soins', 'permanence', 'soiree', 'entretien_general', 'incineration', 'remplacement',
];

/// La plage posée par une périodicité (`appliquerPeriode`) : `(du, au)` en ISO, ou `null` pour la plage libre.
(String, String)? rhbPlageDePeriode(String periode, DateTime aujourdhui) {
  for (final p in rhbPeriodesGarde) {
    if (p.id == periode && p.jours != null) return (iso(ajouterJours(aujourdhui, -p.jours! + 1)), iso(aujourdhui));
  }
  return null;
}

/// `lignes()` de `m10-stats-gardes` : les vacations travaillées dans la plage et selon les cinq filtres (« » = pas de filtre).
List<FicheRhb> rhbLignesGardes(List<FicheRhb> planningActif,
    {String du = '', String au = '', String agent = '', String service = '', String type = '', String fonction = ''}) {
  return [
    for (final v in planningActif)
      if (rhbVacationsTravaillees.contains(v['type']) &&
          vacationCompteRh(v) &&
          !(du.isNotEmpty && '${v['date']}'.compareTo(du) < 0) &&
          !(au.isNotEmpty && '${v['date']}'.compareTo(au) > 0) &&
          !(agent.isNotEmpty && v['employeId'] != agent) &&
          !(service.isNotEmpty && !ServicesClinique.memeService(v['service'], service)) &&
          !(type.isNotEmpty && v['type'] != type) &&
          !(fonction.isNotEmpty && v['fonction'] != fonction))
        v
  ];
}

class RhbStatAgent {
  const RhbStatAgent(this.employeId, this.agent, this.fonction, this.fonctionLabel, this.service, this.total, this.gardes, this.permanences,
      this.soirees, this.autres, this.heures);
  final String employeId, agent, fonctionLabel, service;
  final String? fonction;
  final int total, gardes, permanences, soirees, autres;
  final double heures;
}

/// `parAgent(rows)` : le détail par agent, le plus chargé d'abord (tri STABLE : à égalité, l'ordre du planning).
List<RhbStatAgent> rhbParAgentGardes(List<FicheRhb> rows) {
  final g = <String, List<FicheRhb>>{};
  for (final r in rows) {
    (g['${r['employeId']}'] ??= []).add(r);
  }
  final out = <RhbStatAgent>[];
  for (final e in g.entries) {
    final v = e.value;
    final gardes = v.where((x) => '${x['type']}'.startsWith('garde')).length;
    final heures = v.fold<double>(0, (s, x) => s + (rhbTypePlanning(x['type'])?.duree ?? 0));
    final perm = v.where((x) => x['type'] == 'permanence').length;
    final soir = v.where((x) => x['type'] == 'soiree').length;
    final svc = v.first['service'];
    out.add(RhbStatAgent(
        e.key,
        '${v.first['employe']}',
        v.first['fonction'] as String?,
        rhbFonctionLabel(v.first['fonction']),
        svc == null || svc == '' ? '—' : '$svc',
        v.length,
        gardes,
        perm,
        soir,
        v.length - gardes - perm - soir,
        arrondiJs(heures * 10) / 10));
  }
  return trierPar(out, (a) => a.total, descendant: true);
}

/// `String(Math.round(x * 10) / 10)` : le nombre tel que JavaScript l'écrit (point décimal, pas de « .0 »).
String rhbDecimalJs(double x) {
  final v = arrondiJs(x * 10) / 10;
  return v == v.truncateToDouble() ? v.toInt().toString() : v.toString();
}

/// Les jours que couvre la plage (`sur N jour(s)`) : 0 si une borne manque ; au moins 1 sinon.
int rhbJoursPlage(String du, String au) {
  if (du.isEmpty || au.isEmpty) return 0;
  final a = DateTime.tryParse(du), b = DateTime.tryParse(au);
  if (a == null || b == null) return 0;
  final n = arrondiJs((b.millisecondsSinceEpoch - a.millisecondsSinceEpoch) / 86400000).toInt() + 1;
  return n < 1 ? 1 : n;
}

/// `libellePeriode()` de `m10-stats-gardes`.
String rhbLibellePlageGardes(String du, String au) {
  if (du.isEmpty || au.isEmpty) return 'toutes périodes';
  return 'du ${_dateIso(du)} au ${_dateIso(au)}';
}

String _dateIso(String s) {
  final d = DateTime.tryParse(s);
  return d == null ? 'NaN/NaN/NaN' : dateFR(d);
}

/// Les groupes d'un tableau de lignes selon une clé, dans l'ordre de première apparition.
Map<String, List<FicheRhb>> rhbGrouper(Iterable<FicheRhb> rows, String Function(FicheRhb) cle) {
  final g = <String, List<FicheRhb>>{};
  for (final r in rows) {
    (g[cle(r)] ??= []).add(r);
  }
  return g;
}

// ---------------------------------------------------------------------------------------------------------------------
// Statistiques des permanences
// ---------------------------------------------------------------------------------------------------------------------

/// `estPermanence(v)` : la permanence (08h–18h) n'est PAS la garde de 24 h.
bool rhbEstPermanence(FicheRhb v) {
  final t = '${(v['type'] == null || v['type'] == '') ? (v['regimeLibelle'] ?? '') : v['type']}'.toLowerCase();
  return t.contains('permanence');
}

class RhbPermanenceAgent {
  RhbPermanenceAgent(this.id, this.agent, this.matricule, this.service, this.fonction);
  final String id, agent, matricule, service, fonction;
  int nombre = 0;
}

/// `parAgent()` de `m10-stats-permanences`. [service] vaut « — Tous les services — » (ou vide) pour ne rien filtrer.
List<RhbPermanenceAgent> rhbPermanencesParAgent(List<FicheRhb> planningActif, List<FicheRhb> personnelActif, Bornes b, String service) {
  FicheRhb? agentDe(Object? id) {
    for (final a in personnelActif) {
      if (a['id'] == id) return a;
    }
    return null;
  }

  final par = <String, RhbPermanenceAgent>{};
  for (final v in planningActif) {
    if (!dansBornesTexte(v['date'], b)) continue;
    if (!rhbEstPermanence(v) || !vacationCompteRh(v)) continue;
    final a = agentDe(v['employeId'] ?? v['personnelId']);
    if (service.isNotEmpty && !service.contains('Tous')) {
      if (a == null || !ServicesClinique.memeService(a['service'], service)) continue;
    }
    final cle = a != null ? '${a['id']}' : '${v['agent'] ?? 'inconnu'}';
    final x = par.putIfAbsent(
        cle,
        () => RhbPermanenceAgent(cle, a != null ? '${a['nomComplet']}' : '${v['agent'] ?? '—'}', a != null ? '${a['matricule']}' : '—',
            a != null ? '${a['service']}' : '—', a != null ? '${a['poste']}' : '—'));
    x.nombre++;
  }
  return trierPar(par.values.toList(), (x) => x.nombre, descendant: true);
}

// ---------------------------------------------------------------------------------------------------------------------
// Présences
// ---------------------------------------------------------------------------------------------------------------------

class RhbServicePresence {
  const RhbServicePresence(this.service, this.observes, this.presents, this.retards, this.absents, this.agents, this.taux, this.tauxRetard);
  final String service;
  final int observes, presents, retards, absents, agents;
  final double taux, tauxRetard;
}

/// Les pointages de la plage (`pointages()` de `m10-stats-presence`) : la date se lit sur ses dix premiers caractères.
List<FicheRhb> rhbPointagesDans(List<FicheRhb> presencesActives, String du, String au) => [
      for (final x in presencesActives)
        if (_dansPlageTexte('${x['date'] ?? ''}'.length > 10 ? '${x['date']}'.substring(0, 10) : '${x['date'] ?? ''}', du, au)) x
    ];

bool _dansPlageTexte(String d, String du, String au) => !(du.isNotEmpty && d.compareTo(du) < 0) && !(au.isNotEmpty && d.compareTo(au) > 0);

/// Les pointages du registre (`dansPlage()` de `m10-presences`) : la date se compare TELLE QUELLE.
List<FicheRhb> rhbPointagesRegistre(List<FicheRhb> presencesActives, String du, String au) => [
      for (final r in presencesActives)
        if (_dansPlageTexte('${r['date'] ?? ''}', du, au)) r
    ];

/// `parService()` : le taux se calcule sur les journées EFFECTIVEMENT renseignées ; le retard est une présence (l'agent est là).
List<RhbServicePresence> rhbPresenceParService(List<FicheRhb> pointages) {
  final par = rhbGrouper(pointages, (x) => '${x['service']}');
  final out = <RhbServicePresence>[];
  for (final e in par.entries) {
    final g = e.value;
    final presents = g.where((x) => x['etat'] == 'present').length;
    final retards = g.where((x) => x['etat'] == 'retard').length;
    final absents = g.where((x) => x['etat'] == 'absent').length;
    final obs = g.length;
    out.add(RhbServicePresence(
        e.key == '' ? 'Non renseigné' : e.key,
        obs,
        presents,
        retards,
        absents,
        g.map((x) => '${x['employeId']}').toSet().length,
        obs > 0 ? arrondiJs((presents + retards) / obs * 1000) / 10 : 0,
        obs > 0 ? arrondiJs(retards / obs * 1000) / 10 : 0));
  }
  return trierPar(out, (x) => x.taux, descendant: true);
}

// ---------------------------------------------------------------------------------------------------------------------
// Évaluations, fiche de solde
// ---------------------------------------------------------------------------------------------------------------------

/// `anciennete(e)` : années et mois pleins depuis l'embauche.
({int ans, int mois}) rhbAnciennete(Object? dateEmbauche, DateTime aujourdhui) {
  final a = ancienneteClinique(dateEmbauche, aujourdhui);
  return (ans: a?.ans ?? 0, mois: a?.mois ?? 0);
}

/// Le solde d'une fiche d'évaluation : base + primes du mois = brut ; le prélèvement s'applique au brut AINSI RECOMPOSÉ. La prime d'ancienneté
/// (taux daté par année dès le seuil daté — semés à 2 % dès deux ans, `paiPrimeAnciennete`) figure sur la fiche imprimée mais n'entre PAS dans le brut (écart E652, porté fidèlement).
class RhbSolde {
  const RhbSolde(this.primeGarde, this.primePermanence, this.primeAccueil, this.primeAnciennete, this.brut, this.prelevement);
  final num primeGarde, primePermanence, primeAccueil;
  final int primeAnciennete;
  final num brut;
  final int prelevement;
}

RhbSolde rhbSolde(
    {required Object? salaireBrut,
    required Object? prelevementPct,
    required int gardes,
    required int permanences,
    required num montantGarde,
    required num montantPermanence,
    required num montantAccueil,
    required int ans,
    bool primesNs132 = true,
    bool sanctionsNs131 = true,
    PaiTauxPaie? taux}) {
  // Les deux activités de Paramètres système (PRD P0-5), comme au bulletin : primes NS 132 fermées, garde, permanence et accueil valent zéro ;
  // évaluations NS 131 fermées, le prélèvement vaut zéro.
  final pg = primesNs132 ? montantGarde * gardes : 0;
  final pp = primesNs132 ? montantPermanence * permanences : 0;
  final pa = primesNs132 ? montantAccueil : 0;
  final sb = nombreOuZero(salaireBrut);
  final brut = sb + pg + pp + pa;
  // La prime d'ancienneté : la MÊME règle que le bulletin (`paiPrimeAnciennete`, taux et seuil datés, [taux] en vigueur à la date de l'évaluation).
  final anc = paiPrimeAnciennete(sb, ans, taux).toInt();
  final pct = sanctionsNs131 ? nombreOuZero(prelevementPct) : 0;
  return RhbSolde(pg, pp, pa, anc, brut, arrondiJs(brut * pct / 100).toInt());
}

// ---------------------------------------------------------------------------------------------------------------------
// Primes acquises du mois
// ---------------------------------------------------------------------------------------------------------------------

class RhbPrimeAcquise {
  const RhbPrimeAcquise(this.id, this.matricule, this.employe, this.fonction, this.service, this.gardes, this.permanences, this.primeGarde,
      this.primePermanence, this.primesFixes, this.total, {this.honoraireRegime = 0});
  final String id, matricule, employe, service;
  final String? fonction;
  final int gardes, permanences;
  final num primeGarde, primePermanence, primesFixes, total;

  /// PLANNING INDIVIDUEL (16/11/2026) : l'honoraire du régime EFFECTIF de l'agent (catégorie, dérogation ou remplacement), compris dans [total].
  final num honoraireRegime;
}

/// RG-11 : les primes du mois calculées depuis le planning et la grille en vigueur. [honoraireRegimeDe] (planning individuel) rend l'honoraire du régime EFFECTIF
/// de l'agent pour le mois (`honoraireRegimeMoisRh`) ; absent, aucun honoraire de régime (la forme de la maquette). Les primes FIXES sont celles du barème d'origine PLUS les primes
/// créées à l'écran (E651), retirées exclues après leur date de fin, et un forfait désigné ne revient qu'à ses [designations] (E654) à la date [date].
List<RhbPrimeAcquise> rhbPrimesAcquises(
    {required List<FicheRhb> personnelActif,
    required List<FicheRhb> planningActif,
    required List<FicheRhb> grille,
    required List<FicheRhb> historique,
    List<FicheRhb> designations = const [],
    String? date,
    required int annee,
    required int mois,
    num Function(FicheRhb agent)? honoraireRegimeDe}) {
  final out = <RhbPrimeAcquise>[];
  for (final e in personnelActif) {
    final f = '${e['fonction']}';
    final gardes = rhbCompter(planningActif, e['id'], annee, mois, 'garde');
    final perm = rhbCompter(planningActif, e['id'], annee, mois, 'permanence');
    final pg = rhbMontantPrime(grille, historique, 'garde', f) * gardes;
    final pp = rhbMontantPrime(grille, historique, 'permanence', f) * perm;
    final fixes = rhbPrimesALaDate(grille, historique)
        .where((p) => p.mode == 'fixe')
        .fold<num>(0, (s, p) => s + rhbMontantAgent(grille, historique, designations, p.id, e['id'], f, date));
    final hr = honoraireRegimeDe == null ? 0 : honoraireRegimeDe(e);
    final total = pg + pp + fixes + hr;
    if (total > 0) {
      out.add(RhbPrimeAcquise('${e['id']}', '${e['matricule']}', '${e['nomComplet']}', e['fonction'] as String?, '${e['service']}', gardes, perm, pg, pp, fixes, total,
          honoraireRegime: hr));
    }
  }
  return out;
}

/// `x.toFixed(1)` : le nombre tel que JavaScript l'écrit (point décimal), contrairement à `C.num` qui met une virgule.
String rhbUneDecimale(double x) => toFixedJs(x, 1);

/// Le libellé d'une vacation à l'affectation : « Garde 24h (08:00 → 08:00) » ; sans horaire, le libellé seul.
String rhbLibelleVacation(RhbTypePlanning t) => t.debut != null ? '${t.label} (${t.debut} → ${t.fin})' : t.label;
