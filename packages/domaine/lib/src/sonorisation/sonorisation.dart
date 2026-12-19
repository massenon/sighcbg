// LA SONORISATION PERSONNALISÉE (lot 1, PRD `docs/prd/PRD-sonorisation.md`, décisions du 02/12/2026).
//
// Dart pur, aucune lecture audio ici : le catalogue des événements sonores, les règles de gestion (aucune donnée nominative dans une phrase parlée, volume,
// sourdine, plages silencieuses, activation par événement, anti-rafale) et les réglages versionnés par date. Le poste lit et parle (`apps/poste/lib/sonorisation/`).
//
// Les valeurs par défaut ci-dessous sont des VALEURS D'ATTENTE (graine) « à valider » par la Direction (PRD, Q1) : ni source officielle ni décision ne les porte.

import 'dart:convert';

/// Gravité d'un événement sonore. [critique] : l'annonce PASSE TOUJOURS (décision de la Direction du 03/12/2026) : ni la sourdine, ni les plages silencieuses, ni l'anti-rafale ne la retiennent.
/// Elle reste réglable (volume) et désactivable événement par événement (écran « Sonorisation »).
enum GraviteSon { information, important, critique }

/// Un événement sonore du catalogue. [code] est STABLE (on ne le renomme jamais : il nomme le fichier `<code>.wav`).
class EvenementSonore {
  const EvenementSonore(this.code, this.libelle, this.categorie, this.gabarit, this.gravite, {this.branche = false});
  final String code;
  final String libelle;
  final String categorie;

  /// La phrase GÉNÉRIQUE parlée ; ses seules variables admises sont celles de [sonVariablesAutorisees].
  final String gabarit;
  final GraviteSon gravite;

  /// Branché à un événement réel du poste dans ce lot (les autres sont déclarés, réglables et audibles à l'écran).
  final bool branche;

  /// Une alerte CRITIQUE passe malgré la sourdine, les plages silencieuses et l'anti-rafale (voir [MoteurAnnonces.decider]).
  bool get critique => gravite == GraviteSon.critique;
}

/// Les seules variables d'un gabarit : jamais nominatives. `clinique` : le nom de la clinique, pris de l'identité par l'appelant.
const Set<String> sonVariablesAutorisees = {'clinique', 'nombre'};

/// Variables NOMINATIVES connues : un gabarit qui en porte une est refusé avec le code [sonRefusNominatif] (S-1). Toute autre variable inconnue est refusée avec [sonRefusVariable].
const Set<String> sonVariablesNominatives = {
  'nom', 'prenom', 'prenoms', 'patient', 'patiente', 'agent', 'medecin', 'docteur', 'infirmier', 'soignant', 'telephone', 'tel', 'dossier', 'numero', 'matricule', 'adresse', 'ifu', 'assure', 'client',
};

const String sonRefusNominatif = 'SON_DONNEE_NOMINATIVE';
const String sonRefusVariable = 'SON_VARIABLE_INCONNUE';
const String sonRefusVolume = 'SON_VOLUME_HORS_BORNES';
const String sonRefusPlage = 'SON_PLAGE_INVALIDE';
const String sonRefusDelai = 'SON_DELAI_INVALIDE';
const String sonRefusEvenement = 'SON_EVENEMENT_INCONNU';
const String sonRefusPlancher = 'SON_PLANCHER_HORS_BORNES';

/// Un refus nommé : le code, le motif (ce qui est refusé) et le geste (ce que l'on peut faire).
class RefusSonorisation {
  const RefusSonorisation(this.code, this.motif, this.geste);
  final String code, motif, geste;
  @override
  String toString() => '$code : $motif ($geste)';
}

/// Les variables `{{x}}` d'un gabarit, dans l'ordre.
List<String> sonVariablesDe(String gabarit) => [for (final m in RegExp(r'\{\{\s*([^{}\s]+)\s*\}\}').allMatches(gabarit)) m.group(1)!.toLowerCase()];

/// Refuse un gabarit qui porte une variable nominative (S-1) ou inconnue ; `null` s'il est admis.
RefusSonorisation? refusGabaritSonore(String gabarit) {
  for (final v in sonVariablesDe(gabarit)) {
    if (sonVariablesNominatives.contains(v)) {
      return RefusSonorisation(sonRefusNominatif, 'La phrase parlée contient la variable nominative « {{$v}} » : aucune donnée de patient n’est jamais prononcée.',
          'Retirer la variable : une annonce dit le fait, jamais la personne (la fiche, elle, reste à l’écran).');
    }
    if (!sonVariablesAutorisees.contains(v)) {
      return RefusSonorisation(sonRefusVariable, 'La variable « {{$v}} » n’est pas admise dans une phrase parlée.', 'N’employer que ${sonVariablesAutorisees.map((x) => '{{$x}}').join(', ')}.');
    }
  }
  return null;
}

/// La phrase à dire pour [e] : le gabarit où chaque variable est remplacée. Une variable sans valeur retire la phrase entière (`null`) plutôt que de dire un trou.
/// Un gabarit refusé ne produit rien (`refus` renseigné).
({String? phrase, RefusSonorisation? refus}) phraseParlee(EvenementSonore e, {Map<String, String> variables = const {}}) {
  final refus = refusGabaritSonore(e.gabarit);
  if (refus != null) return (phrase: null, refus: refus);
  var manque = false;
  final p = e.gabarit.replaceAllMapped(RegExp(r'\{\{\s*([^{}\s]+)\s*\}\}'), (m) {
    final v = (variables[m.group(1)!.toLowerCase()] ?? '').trim();
    if (v.isEmpty) manque = true;
    return v;
  });
  return manque ? (phrase: null, refus: null) : (phrase: p.replaceAll(RegExp(r'\s+'), ' ').trim(), refus: null);
}

/// Le NOM DE LA CLINIQUE tel qu'on le DIT : l'identité s'écrit en capitales (« CLINIQUE EXEMPLE »), la voix dit « Clinique Exemple ». « La » est dans le gabarit.
String nomParleDeLIdentite(String nom) {
  final mots = nom.trim().split(RegExp(r'\s+')).where((m) => m.isNotEmpty).toList();
  const petits = {'de', 'du', 'des', 'la', 'le', 'les', 'l', 'd', 'et', 'à', 'au', 'aux'};
  return [
    for (final (i, m) in mots.indexed)
      i > 0 && petits.contains(m.toLowerCase())
          ? m.toLowerCase()
          : m.length <= 1 ? m : m[0].toUpperCase() + m.substring(1).toLowerCase()
  ].join(' ');
}

/// Le CATALOGUE : événements, codes stables, phrases génériques. Aucune phrase ne porte de donnée de patient.
///
/// CRITIQUES (décision du 03/12/2026 : elles passent toujours) : `alerte_critique` (critique par définition : c'est l'alerte que le poste classe « critique ») et `stock_rupture`
/// (un produit en rupture bloque les soins : c'est l'exemple cité par la Direction, et le seul événement critique déjà branché sur un fait réel du poste). Les autres restent « important »
/// ou « information » : la nouvelle demande du laboratoire ne porte aucune notion d'urgence dans ses données et il n'existe pas d'événement « urgence » au catalogue ; en créer un ou
/// qualifier une demande d'« urgente » serait inventer une règle clinique, ce que ce lot ne fait pas. Une alerte critique additionnelle s'ajoute en changeant la gravité de l'entrée.
const List<EvenementSonore> catalogueSonore = [
  EvenementSonore('accueil_bienvenue', 'Bienvenue à la connexion', 'accueil', 'Soyez les bienvenus à la {{clinique}}.', GraviteSon.information, branche: true),
  EvenementSonore('accueil_orientation', 'Orientation à l’accueil', 'accueil', 'Veuillez vous présenter à l’accueil.', GraviteSon.information),
  EvenementSonore('notification_recue', 'Notification reçue', 'notification', 'Vous avez une nouvelle notification.', GraviteSon.information, branche: true),
  EvenementSonore('notification_importante', 'Alerte importante', 'notification', 'Attention, une alerte importante demande votre attention.', GraviteSon.important),
  EvenementSonore('alerte_critique', 'Alerte critique', 'notification', 'Attention, alerte critique.', GraviteSon.critique),
  EvenementSonore('stock_rupture', 'Rupture de stock', 'stock', 'Attention, un produit est en rupture de stock.', GraviteSon.critique, branche: true),
  EvenementSonore('stock_seuil', 'Stock sous le seuil', 'stock', 'Un produit est passé sous son seuil d’alerte.', GraviteSon.information),
  EvenementSonore('stock_peremption', 'Péremption proche', 'stock', 'Des produits arrivent à péremption.', GraviteSon.information),
  EvenementSonore('rdv_rappel', 'Rappel de rendez-vous', 'rendez-vous', 'Rappel : un rendez-vous commence dans quelques minutes.', GraviteSon.information, branche: true),
  EvenementSonore('labo_nouvelle_demande', 'Nouvelle demande au laboratoire', 'laboratoire', 'Une nouvelle demande d’analyse est arrivée au laboratoire.', GraviteSon.information, branche: true),
  EvenementSonore('labo_resultat_disponible', 'Résultat disponible', 'laboratoire', 'Un résultat d’analyse est disponible.', GraviteSon.information),
  EvenementSonore('imagerie_nouvelle_demande', 'Nouvelle demande d’imagerie', 'laboratoire', 'Une nouvelle demande d’imagerie est arrivée.', GraviteSon.information),
  EvenementSonore('demande_nouvelle', 'Nouvelle demande', 'demande', 'Une nouvelle demande attend votre traitement.', GraviteSon.information),
  EvenementSonore('validation_en_attente', 'Validation en attente', 'demande', 'Une validation de la Direction est en attente.', GraviteSon.information),
  EvenementSonore('caisse_alerte', 'Alerte caisse', 'caisse', 'Alerte caisse : une situation demande votre attention.', GraviteSon.important),
  EvenementSonore('facture_rejetee', 'Facture rejetée', 'caisse', 'Une facture a été rejetée par le boîtier fiscal.', GraviteSon.important),
  EvenementSonore('sortie_a_facturer', 'Sortie à facturer', 'hospitalisation', 'Une sortie de patient est à facturer.', GraviteSon.important, branche: true),
  EvenementSonore('sync_terminee', 'Synchronisation terminée', 'synchronisation', 'La synchronisation est terminée.', GraviteSon.information),
  EvenementSonore('sync_echouee', 'Synchronisation échouée', 'synchronisation', 'La synchronisation a échoué.', GraviteSon.important),
  EvenementSonore('session_verrouillee', 'Verrouillage de session', 'securite', 'La session est verrouillée.', GraviteSon.information),
  EvenementSonore('enquete_recue', 'Enquête reçue', 'enquete', 'Une nouvelle réponse d’enquête est arrivée.', GraviteSon.information),
  EvenementSonore('sauvegarde_terminee', 'Sauvegarde terminée', 'sauvegarde', 'La sauvegarde est terminée.', GraviteSon.information),
  EvenementSonore('sauvegarde_echouee', 'Sauvegarde échouée', 'sauvegarde', 'La sauvegarde a échoué.', GraviteSon.important),
];

EvenementSonore? evenementSonore(String code) {
  for (final e in catalogueSonore) {
    if (e.code == code) return e;
  }
  return null;
}

/// Les libellés des catégories, dans l'ordre d'affichage.
const Map<String, String> categoriesSonores = {
  'accueil': 'Accueil',
  'notification': 'Notifications',
  'stock': 'Stock',
  'rendez-vous': 'Rendez-vous',
  'laboratoire': 'Laboratoire et imagerie',
  'demande': 'Demandes',
  'caisse': 'Caisse',
  'hospitalisation': 'Hospitalisation',
  'synchronisation': 'Synchronisation',
  'securite': 'Sécurité',
  'enquete': 'Enquêtes',
  'sauvegarde': 'Sauvegardes',
};

/// Une plage silencieuse, en minutes depuis minuit. Une plage dont le début dépasse la fin passe minuit (22:00–06:00). Début = fin : plage vide.
class PlageSilencieuse {
  const PlageSilencieuse(this.debutMin, this.finMin);
  final int debutMin, finMin;

  bool contient(DateTime t) {
    final m = t.hour * 60 + t.minute;
    if (debutMin == finMin) return false;
    return debutMin < finMin ? (m >= debutMin && m < finMin) : (m >= debutMin || m < finMin);
  }

  /// `HH:mm` → minutes ; `null` si illisible.
  static int? minutesDe(String hhmm) {
    final m = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(hhmm.trim());
    if (m == null) return null;
    final h = int.parse(m.group(1)!), mn = int.parse(m.group(2)!);
    return h > 23 || mn > 59 ? null : h * 60 + mn;
  }

  static String hhmm(int min) => '${(min ~/ 60).toString().padLeft(2, '0')}:${(min % 60).toString().padLeft(2, '0')}';

  Map<String, Object?> versJson() => {'debut': hhmm(debutMin), 'fin': hhmm(finMin)};
  static PlageSilencieuse? depuisJson(Object? j) {
    if (j is! Map) return null;
    final d = minutesDe('${j['debut']}'), f = minutesDe('${j['fin']}');
    return d == null || f == null ? null : PlageSilencieuse(d, f);
  }

  @override
  bool operator ==(Object o) => o is PlageSilencieuse && o.debutMin == debutMin && o.finMin == finMin;
  @override
  int get hashCode => Object.hash(debutMin, finMin);
}

/// Valeurs d'attente (« à valider » par la Direction, PRD Q1).
const int sonVolumeDefaut = 70;

/// PLANCHER DE VOLUME DES ALERTES CRITIQUES (décision du 03/12/2026, OUI) : un événement critique ne se joue jamais en dessous de ce volume. Un volume réglé plus bas est RELEVÉ au plancher
/// pour les critiques seulement (jamais pour les autres) ; la désactivation d'un événement critique par l'administrateur reste possible. Valeur par défaut (graine), versionnée par date avec les réglages.
const int sonVolumePlancherCritiqueDefaut = 50;
const int sonDelaiAntiRafaleDefautSecondes = 30;
const int sonDelaiAntiRafaleMaxSecondes = 3600;

/// Combien de minutes avant l'heure d'un rendez-vous le rappel est dit (valeur d'attente, à valider ; au plus une journée).
const int sonRappelRdvMinutesDefaut = 15;
const int sonRappelRdvMinutesMax = 1440;
const List<PlageSilencieuse> sonPlagesDefaut = [PlageSilencieuse(22 * 60, 6 * 60)];

/// Les réglages de sonorisation d'UN poste.
class ReglagesSonorisation {
  const ReglagesSonorisation({
    this.volume = sonVolumeDefaut,
    this.sourdine = false,
    this.plages = sonPlagesDefaut,
    this.desactives = const {},
    this.delaiAntiRafaleSecondes = sonDelaiAntiRafaleDefautSecondes,
    this.rappelRendezVousMinutes = sonRappelRdvMinutesDefaut,
    this.volumePlancherCritique = sonVolumePlancherCritiqueDefaut,
  });
  final int volume;
  final bool sourdine;
  final List<PlageSilencieuse> plages;

  /// Codes des événements DÉSACTIVÉS (par défaut tous sont actifs) : un événement ajouté plus tard au catalogue est actif sans migration.
  final Set<String> desactives;
  final int delaiAntiRafaleSecondes;

  /// Avance du rappel de rendez-vous, en minutes ; 0 : pas de rappel.
  final int rappelRendezVousMinutes;

  /// Le volume minimum (0 à 100) des alertes critiques : voir [sonVolumePlancherCritiqueDefaut].
  final int volumePlancherCritique;

  bool actif(String code) => !desactives.contains(code);

  /// Le volume auquel [code] se JOUE : le volume réglé, relevé au plancher quand l'événement est critique (jamais pour les autres, jamais pour un code inconnu).
  int volumeEffectif(String code) {
    final e = evenementSonore(code);
    return (e != null && e.critique && volume < volumePlancherCritique) ? volumePlancherCritique : volume;
  }

  ReglagesSonorisation avec({int? volume, bool? sourdine, List<PlageSilencieuse>? plages, Set<String>? desactives, int? delaiAntiRafaleSecondes, int? rappelRendezVousMinutes, int? volumePlancherCritique}) => ReglagesSonorisation(
      volume: volume ?? this.volume,
      sourdine: sourdine ?? this.sourdine,
      plages: plages ?? this.plages,
      desactives: desactives ?? this.desactives,
      delaiAntiRafaleSecondes: delaiAntiRafaleSecondes ?? this.delaiAntiRafaleSecondes,
      rappelRendezVousMinutes: rappelRendezVousMinutes ?? this.rappelRendezVousMinutes,
      volumePlancherCritique: volumePlancherCritique ?? this.volumePlancherCritique);

  ReglagesSonorisation avecEvenement(String code, bool actif) => avec(desactives: {...desactives}..remove(code)..addAll(actif ? const {} : {code}));

  /// Les refus de ces réglages (liste vide : valides).
  List<RefusSonorisation> refus() => [
        if (volume < 0 || volume > 100)
          RefusSonorisation(sonRefusVolume, 'Le volume $volume n’est pas compris entre 0 et 100.', 'Choisir un volume de 0 (muet) à 100.'),
        if (delaiAntiRafaleSecondes < 0 || delaiAntiRafaleSecondes > sonDelaiAntiRafaleMaxSecondes)
          RefusSonorisation(sonRefusDelai, 'Le délai anti-rafale de $delaiAntiRafaleSecondes s n’est pas compris entre 0 et $sonDelaiAntiRafaleMaxSecondes.', 'Choisir un délai de 0 à $sonDelaiAntiRafaleMaxSecondes secondes.'),
        if (rappelRendezVousMinutes < 0 || rappelRendezVousMinutes > sonRappelRdvMinutesMax)
          RefusSonorisation(sonRefusDelai, 'L’avance du rappel de rendez-vous de $rappelRendezVousMinutes min n’est pas comprise entre 0 et $sonRappelRdvMinutesMax.', 'Choisir une avance de 0 (pas de rappel) à $sonRappelRdvMinutesMax minutes.'),
        if (volumePlancherCritique < 0 || volumePlancherCritique > 100)
          RefusSonorisation(sonRefusPlancher, 'Le volume minimum des alertes critiques ($volumePlancherCritique) n’est pas compris entre 0 et 100.', 'Choisir un plancher de 0 à 100.'),
        for (final p in plages)
          if (p.debutMin < 0 || p.debutMin > 1439 || p.finMin < 0 || p.finMin > 1439)
            RefusSonorisation(sonRefusPlage, 'Une plage silencieuse sort de la journée.', 'Saisir des heures de 00:00 à 23:59.'),
      ];

  Map<String, Object?> versJson() => {
        'volume': volume,
        'sourdine': sourdine,
        'plages': [for (final p in plages) p.versJson()],
        'desactives': desactives.toList()..sort(),
        'delaiAntiRafaleSecondes': delaiAntiRafaleSecondes,
        'rappelRendezVousMinutes': rappelRendezVousMinutes,
        'volumePlancherCritique': volumePlancherCritique,
      };

  /// Lecture tolérante : une clé absente ou illisible retombe sur le défaut (jamais d'exception sur un fichier abîmé).
  static ReglagesSonorisation depuisJson(Object? j) {
    if (j is! Map) return const ReglagesSonorisation();
    final v = j['volume'];
    final d = j['delaiAntiRafaleSecondes'];
    final rv = j['rappelRendezVousMinutes'];
    final pc = j['volumePlancherCritique'];
    final pl = j['plages'];
    return ReglagesSonorisation(
      volume: v is num ? v.toInt() : sonVolumeDefaut,
      sourdine: j['sourdine'] == true,
      plages: pl is List ? [for (final p in pl) PlageSilencieuse.depuisJson(p)].whereType<PlageSilencieuse>().toList() : sonPlagesDefaut,
      desactives: j['desactives'] is List ? {for (final c in j['desactives'] as List) '$c'} : const {},
      delaiAntiRafaleSecondes: d is num ? d.toInt() : sonDelaiAntiRafaleDefautSecondes,
      rappelRendezVousMinutes: rv is num ? rv.toInt() : sonRappelRdvMinutesDefaut,
      volumePlancherCritique: pc is num ? pc.toInt() : sonVolumePlancherCritiqueDefaut,
    );
  }
}

/// Une VERSION des réglages, datée (`depuis`, ISO `AAAA-MM-JJ` ou ISO complet) : on n'écrase jamais, on ajoute.
class VersionReglagesSonorisation {
  const VersionReglagesSonorisation(this.depuis, this.reglages, {this.auteur = ''});
  final DateTime depuis;
  final ReglagesSonorisation reglages;
  final String auteur;

  Map<String, Object?> versJson() => {'depuis': depuis.toUtc().toIso8601String(), 'auteur': auteur, 'reglages': reglages.versJson()};
  static VersionReglagesSonorisation? depuisJson(Object? j) {
    if (j is! Map) return null;
    final d = DateTime.tryParse('${j['depuis']}');
    return d == null ? null : VersionReglagesSonorisation(d, ReglagesSonorisation.depuisJson(j['reglages']), auteur: '${j['auteur'] ?? ''}');
  }
}

/// Les réglages EN VIGUEUR à [date] : la version la plus récente dont la date est atteinte ; aucune : le défaut.
ReglagesSonorisation reglagesSonorisationAu(List<VersionReglagesSonorisation> versions, DateTime date) {
  VersionReglagesSonorisation? v;
  for (final x in versions) {
    if (x.depuis.isAfter(date)) continue;
    if (v == null || !x.depuis.isBefore(v.depuis)) v = x;
  }
  return v?.reglages ?? const ReglagesSonorisation();
}

String versionsSonorisationVersJson(List<VersionReglagesSonorisation> versions) =>
    const JsonEncoder.withIndent('  ').convert({'versions': [for (final v in versions) v.versJson()]});

List<VersionReglagesSonorisation> versionsSonorisationDepuisJson(String texte) {
  try {
    final j = jsonDecode(texte);
    final l = j is Map ? j['versions'] : null;
    return l is List ? [for (final x in l) VersionReglagesSonorisation.depuisJson(x)].whereType<VersionReglagesSonorisation>().toList() : const [];
  } catch (_) {
    return const [];
  }
}

/// Pourquoi une annonce se tait (ou `annoncer`).
enum RaisonSon { annoncer, evenementInconnu, sourdine, evenementDesactive, plageSilencieuse, antiRafale, volumeNul }

extension RaisonSonCode on RaisonSon {
  String get code => switch (this) {
        RaisonSon.annoncer => 'annoncer',
        RaisonSon.evenementInconnu => 'evenement_inconnu',
        RaisonSon.sourdine => 'sourdine',
        RaisonSon.evenementDesactive => 'evenement_desactive',
        RaisonSon.plageSilencieuse => 'plage_silencieuse',
        RaisonSon.antiRafale => 'anti_rafale',
        RaisonSon.volumeNul => 'volume_nul',
      };
}

/// Le moteur de décision : porte la mémoire de l'anti-rafale. Une annonce décidée `annoncer` est AUSSITÔT comptée (elle ouvre la fenêtre anti-rafale).
///
/// Une alerte CRITIQUE ([EvenementSonore.critique]) n'est retenue ni par la sourdine, ni par une plage silencieuse, ni par l'anti-rafale (elle n'ouvre pas non plus de fenêtre). Seuls la
/// désactivation de CET événement la taisent encore. Le volume reste réglable, mais jamais sous le PLANCHER des critiques ([ReglagesSonorisation.volumeEffectif], 50 % par défaut) : un volume
/// réglé plus bas est relevé ; seul un plancher réglé à 0 laisse l'alerte muette ([RaisonSon.volumeNul]).
class MoteurAnnonces {
  final Map<String, DateTime> _derniere = {};

  RaisonSon decider(String code, DateTime maintenant, ReglagesSonorisation r) {
    final e = evenementSonore(code);
    if (e == null) return RaisonSon.evenementInconnu;
    if (e.critique) {
      if (!r.actif(code)) return RaisonSon.evenementDesactive;
      if (r.volumeEffectif(code) <= 0) return RaisonSon.volumeNul;
      return RaisonSon.annoncer;
    }
    if (r.sourdine) return RaisonSon.sourdine;
    if (!r.actif(code)) return RaisonSon.evenementDesactive;
    if (r.plages.any((p) => p.contient(maintenant))) return RaisonSon.plageSilencieuse;
    if (r.volume <= 0) return RaisonSon.volumeNul;
    final vu = _derniere[code];
    if (vu != null && maintenant.difference(vu).inSeconds < r.delaiAntiRafaleSecondes) return RaisonSon.antiRafale;
    _derniere[code] = maintenant;
    return RaisonSon.annoncer;
  }

  void oublier() => _derniere.clear();
}
