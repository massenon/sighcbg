/// LES STATISTIQUES RH (lot 5a, Direction du 24/11/2026) : effectifs, pyramides, mouvements, turnover, vacance, masse salariale, absentéisme, heures supplémentaires.
///
/// Domaine pur : le calcul ne lit ni horloge ni magasin. Il reçoit des LISTES de fiches (personnel, affectations de poste, postes, lignes de rémunération, pointages, congés,
/// heures supplémentaires) et une date de référence ; le registre des affectations et celui des rémunérations sont ceux des lots 1 et 2, lus par une INTERFACE MINIMALE (voir
/// [EntreeStatsRh]) pour que ce lot ne dépende pas de leur fusion. Rien n'est inventé :
///  - une statistique dont la donnée source manque est « non calculable » (code `NON_CALCULABLE`) et NOMME la donnée manquante (date de naissance, date de sortie, registre des
///    affectations…), jamais zéro ;
///  - PETIT EFFECTIF (`PETIT_EFFECTIF`, RG-13) : toute cellule dont l'effectif est inférieur au seuil (réglage `rh.statistiques.seuilPetitEffectif`, défaut et plancher 5,
///    [ventSeuilPetitEffectif]) est masquée, jamais calculée sur une personne identifiable. Le masquage résiste à la DIFFÉRENCE : une ligne voisine est masquée par complément
///    pour que le total, le tableau croisé ou un autre indicateur ne permette pas de retrouver une cellule masquée (voir [statRhMasquer]) ;
///  - la masse salariale et le salaire moyen sont RÉSERVÉS au droit de consulter la rémunération : sans lui, ces blocs sont ABSENTS du résultat (pas à zéro) ;
///  - sans le droit « Statistiques RH » (Direction, DAF, RH, administrateur, réglable), le calcul est refusé (`DROIT_STATISTIQUES_REQUIS`).
///
/// Convention des dates : « AAAA-MM-JJ ». La date de sortie est le DERNIER jour de présence (les affectations en cours se clôturent à cette date, bornes incluses). Un agent archivé
/// SANS date de sortie n'est compté dans aucun effectif (on ignore quand il est parti) : le nombre de ces fiches est dit en avertissement, sans nom.
library;

import '../format/format_fr.dart' show dateFR;
import '../mere/ventilations_clinique.dart' show ventSeuilPetitEffectif;
import '../organisation/services_clinique.dart' show cleDeService;
import '../paie/pai_moteur.dart' show paiPeriodeLibelle;
import '../rh/planning_rh.dart' show RefusRh;
import '../rh/rha_regles.dart' show rhaFonctionLabel;

/// Les codes nommés des deux états d'une cellule qui n'est pas un nombre.
const String statRhCodePetitEffectif = 'PETIT_EFFECTIF';
const String statRhCodeNonCalculable = 'NON_CALCULABLE';

/// Les clés des réglages en base (`rh.statistiques.*`) ; les graines ne valent que tant que la base n'a pas de valeur (valeurs d'attente à valider par la Direction).
const String statRhCleSeuil = 'rh.statistiques.seuilPetitEffectif';
const String statRhCleBornesAge = 'rh.statistiques.tranchesAge';
const String statRhCleBornesAnciennete = 'rh.statistiques.tranchesAnciennete';
const String statRhBornesAgeSemence = '25,35,45,55';
const String statRhBornesAncienneteSemence = '1,3,5,10';

typedef FicheStatRh = Map<String, Object?>;

/// Les entrées. Les listes `null` disent « le registre n'existe pas (encore) » : les statistiques qui en dépendent sont non calculables.
///
/// Interface minimale attendue (à aligner à l'intégration des lots 1 et 2) :
///  - `personnel` : `id`, `service`, `fonction`, `sexe` (`F`, `M`, sinon « non renseigné »), `categorie`, `dateEmbauche`, `dateNaissance`, `dateSortie`, `salaireBase`, `statut` ;
///  - `affectations` : `employeId`, `posteId`, `type` (`principale`, `interim`, `mutation`, `promotion`, `detachement`), `dateDebut`, `dateFin` (vide = en cours), `statut` ;
///  - `postes` : `id`, `intitule`, `service`, `effectif` (effectif cible), `statut` ;
///  - `remunerations` : `employeId`, `nouveauMontant`, `dateEffet`, `statut` (`valide` ; une ligne sans statut compte) ;
///  - `presences` : `employeId`, `service`, `date`, `etat` (`present`, `retard`, `absent`) ; `conges` : `employeId`, `dateDebut`, `duree`, `statutConge` (`valide`) ;
///    `heuresSup` : `employeId`, `service`, `periode` (« Novembre 2026 »), `heures`, `valide`.
class EntreeStatsRh {
  EntreeStatsRh({
    required this.personnel,
    required this.dateReference,
    required this.du,
    required this.au,
    required this.droitStatistiques,
    this.droitRemuneration = false,
    this.seuil = ventSeuilPetitEffectif,
    this.service = '',
    this.affectations,
    this.postes,
    this.remunerations,
    this.presences,
    this.conges,
    this.heuresSup,
    List<int>? bornesAge,
    List<int>? bornesAnciennete,
  })  : bornesAge = bornesAge ?? statRhBornes(statRhBornesAgeSemence, const []),
        bornesAnciennete = bornesAnciennete ?? statRhBornes(statRhBornesAncienneteSemence, const []);

  final List<FicheStatRh> personnel;
  final String dateReference, du, au;

  /// Le droit d'ouvrir les statistiques RH (geste `rh_statistiques`, lot 1) : sans lui, le calcul est refusé.
  final bool droitStatistiques;

  /// Le droit de consulter la rémunération : sans lui, masse salariale et salaire moyen sont absents du résultat.
  final bool droitRemuneration;

  /// Le seuil de petit effectif lu en base (`statRhSeuil` le borne par le bas).
  final int seuil;

  /// Filtre de service (vide = tous).
  final String service;
  final List<FicheStatRh>? affectations, postes, remunerations, presences, conges, heuresSup;

  /// Bornes basses des tranches d'âge (ans) et d'ancienneté (ans), lues en base ([statRhBornes]).
  final List<int> bornesAge, bornesAnciennete;
}

/// Une valeur de cellule : un nombre, ou un code (`PETIT_EFFECTIF`, `NON_CALCULABLE`). Jamais zéro à la place d'un manque.
class ValeurStatRh {
  const ValeurStatRh.nombre(num this.nombre) : code = null;
  const ValeurStatRh.masquee()
      : nombre = null,
        code = statRhCodePetitEffectif;
  const ValeurStatRh.nonCalculable()
      : nombre = null,
        code = statRhCodeNonCalculable;
  final num? nombre;
  final String? code;
  bool get masquee => code == statRhCodePetitEffectif;
  bool get calculable => code != statRhCodeNonCalculable;
  Object? toJson() => nombre == null ? code : (nombre! % 1 == 0 ? nombre!.toInt() : nombre);
}

class ColonneStatRh {
  const ColonneStatRh(this.cle, this.libelle, this.unite);
  final String cle, libelle, unite;
  Map<String, Object?> toJson() => {'cle': cle, 'libelle': libelle, 'unite': unite};
}

class LigneStatRh {
  const LigneStatRh(this.cle, this.etiquette, this.cellules);
  final String cle, etiquette;
  final List<ValeurStatRh> cellules;
  Map<String, Object?> toJson() => {'cle': cle, 'etiquette': etiquette, 'cellules': [for (final c in cellules) c.toJson()]};
}

/// Un bloc de l'écran : un tableau (lignes × colonnes), prêt à être dessiné en tableau, en barres ou en pyramide.
class BlocStatRh {
  const BlocStatRh({
    required this.id,
    required this.titre,
    required this.colonnes,
    required this.lignes,
    required this.note,
    this.calculable = true,
    this.manque = '',
    this.reserveRemuneration = false,
  });
  final String id, titre, note;
  final List<ColonneStatRh> colonnes;
  final List<LigneStatRh> lignes;
  final bool calculable;

  /// La donnée manquante, nommée, quand le bloc n'est pas calculable.
  final String manque;
  final bool reserveRemuneration;

  int get nbMasquees => lignes.fold(0, (a, l) => a + l.cellules.where((c) => c.masquee).length);
  Map<String, Object?> toJson() => {
        'id': id,
        'titre': titre,
        'calculable': calculable,
        if (!calculable) 'manque': manque,
        'colonnes': [for (final c in colonnes) c.toJson()],
        'lignes': [for (final l in lignes) l.toJson()],
        'note': note,
      };
}

/// Un indicateur seul (une tuile de l'écran).
class IndicateurStatRh {
  const IndicateurStatRh(this.id, this.libelle, this.valeur, this.unite, this.definition, {this.manque = ''});
  final String id, libelle, unite, definition;
  final ValeurStatRh valeur;

  /// La donnée manquante, nommée, quand la valeur est `NON_CALCULABLE`.
  final String manque;
  Map<String, Object?> toJson() => {'id': id, 'libelle': libelle, 'valeur': valeur.toJson(), 'unite': unite, if (manque.isNotEmpty) 'manque': manque, 'definition': definition};
}

class StatsRh {
  const StatsRh({
    required this.dateReference,
    required this.du,
    required this.au,
    required this.seuil,
    this.indicateurs = const [],
    this.blocs = const [],
    this.notes = const [],
    this.avertissements = const [],
    this.refus,
  });
  final String dateReference, du, au;
  final int seuil;
  final List<IndicateurStatRh> indicateurs;
  final List<BlocStatRh> blocs;
  final List<String> notes, avertissements;
  final RefusRh? refus;
  bool get ok => refus == null;

  IndicateurStatRh? indicateur(String id) => indicateurs.where((x) => x.id == id).firstOrNull;
  BlocStatRh? bloc(String id) => blocs.where((x) => x.id == id).firstOrNull;

  Map<String, Object?> toJson() => refus != null
      ? refus!.toJson()
      : {
          'ok': true,
          'dateReference': dateReference,
          'periode': {'du': du, 'au': au},
          'seuil': seuil,
          'indicateurs': [for (final i in indicateurs) i.toJson()],
          'blocs': [for (final b in blocs) b.toJson()],
          'notes': notes,
          'avertissements': avertissements,
        };
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Réglages (en base, avec une graine)
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Le seuil de petit effectif d'après la valeur lue en base : illisible, vide ou inférieur au plancher, la graine ([ventSeuilPetitEffectif], jamais moins de 5).
int statRhSeuil(Object? valeur) {
  final n = valeur is num ? valeur.toInt() : int.tryParse('${valeur ?? ''}'.trim());
  return n == null || n < ventSeuilPetitEffectif ? ventSeuilPetitEffectif : n;
}

/// Les bornes basses des tranches (« 25,35,45,55 ») d'après la valeur lue en base ; illisible, non croissant ou vide : la graine.
List<int> statRhBornes(Object? valeur, List<int> graine) {
  final t = valeur is List ? valeur.map((x) => '$x').join(',') : '${valeur ?? ''}';
  final l = [for (final p in t.split(RegExp(r'[,;]'))) if (p.trim().isNotEmpty) int.tryParse(p.trim())];
  if (l.isEmpty || l.any((x) => x == null || x <= 0)) return graine;
  final b = l.cast<int>();
  for (var i = 1; i < b.length; i++) {
    if (b[i] <= b[i - 1]) return graine;
  }
  return b;
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Dates
// ---------------------------------------------------------------------------------------------------------------------------------------------

DateTime? _date(Object? v) {
  final s = '${v ?? ''}'.trim();
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(s);
  if (m == null) return null;
  final d = DateTime.utc(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!));
  return d.month == int.parse(m[2]!) ? d : null;
}

/// Mois révolus entre deux dates civiles (formule d'ancienneté EX-14 : l'anniversaire de la date) ; négatif si `b` précède `a`.
int _moisRevolus(DateTime a, DateTime b) {
  final m = (b.year - a.year) * 12 + b.month - a.month;
  return b.day < a.day ? m - 1 : m;
}

bool _dans(DateTime? d, DateTime du, DateTime au) => d != null && !d.isBefore(du) && !d.isAfter(au);

double _r1(num x) => (x * 10).roundToDouble() / 10;

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Masquage des petits effectifs
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Quelles cellules d'une grille d'effectifs sont masquées (RG-13, `PETIT_EFFECTIF`).
///
/// 1. MASQUAGE PRIMAIRE : une cellule dont l'effectif est de 1 à `seuil − 1` est masquée (un effectif nul ne désigne personne ; il est masqué seulement dans une ligne de moins de
///    `seuil` personnes, pour ne pas dire « l'autre catégorie est vide »).
/// 2. MASQUAGE PAR COMPLÉMENT : un total ou un tableau voisin révèle une cellule masquée par soustraction. Dans chaque ligne (et chaque colonne d'un tableau croisé) qui porte une
///    cellule masquée, la somme des cellules masquées doit atteindre `seuil` : sinon on masque aussi la plus petite cellule visible de la ligne, jusqu'à y arriver. Chaque ligne
///    masquée comporte alors au moins deux cellules masquées dont la somme est d'au moins `seuil` : la soustraction ne donne plus qu'un effectif d'au moins `seuil`, partagé entre
///    plusieurs cellules.
///
/// Une grille à une seule ligne est une simple répartition (les colonnes ne sont pas des lignes de total).
List<List<bool>> statRhMasquer(List<List<int>> m, int seuil) {
  final nl = m.length;
  final nc = nl == 0 ? 0 : m.first.length;
  final totalLigne = [for (final r in m) r.fold<int>(0, (a, b) => a + b)];
  final masque = [
    for (var i = 0; i < nl; i++)
      [
        for (var j = 0; j < nc; j++) (m[i][j] > 0 && m[i][j] < seuil) || (m[i][j] == 0 && totalLigne[i] > 0 && totalLigne[i] < seuil)
      ]
  ];
  bool completer(List<(int, int)> cellules) {
    var s = 0;
    for (final (i, j) in cellules) {
      if (masque[i][j]) s += m[i][j];
    }
    if (s == 0 || s >= seuil) return false;
    (int, int)? meilleure;
    for (final (i, j) in cellules) {
      if (!masque[i][j] && m[i][j] > 0 && (meilleure == null || m[i][j] < m[meilleure.$1][meilleure.$2])) meilleure = (i, j);
    }
    if (meilleure == null) return false;
    masque[meilleure.$1][meilleure.$2] = true;
    return true;
  }

  var change = true;
  while (change) {
    change = false;
    for (var i = 0; i < nl; i++) {
      while (completer([for (var j = 0; j < nc; j++) (i, j)])) {
        change = true;
      }
    }
    if (nl > 1 && nc > 1) {
      for (var j = 0; j < nc; j++) {
        while (completer([for (var i = 0; i < nl; i++) (i, j)])) {
          change = true;
        }
      }
    }
  }
  return masque;
}

ValeurStatRh _compte(int n, int seuil) => n > 0 && n < seuil ? const ValeurStatRh.masquee() : ValeurStatRh.nombre(n);

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Le calcul
// ---------------------------------------------------------------------------------------------------------------------------------------------

class _Agent {
  _Agent(this.fiche)
      : id = '${fiche['id'] ?? ''}',
        service = '${fiche['service'] ?? ''}'.trim(),
        fonction = '${fiche['fonction'] ?? ''}'.trim(),
        categorie = '${fiche['categorie'] ?? ''}'.trim(),
        sexe = fiche['sexe'] == 'F' ? 'F' : (fiche['sexe'] == 'M' ? 'M' : ''),
        embauche = _date(fiche['dateEmbauche']),
        sortie = _date(fiche['dateSortie']),
        naissance = _date(fiche['dateNaissance']),
        archive = fiche['statut'] == 'archive';
  final FicheStatRh fiche;
  final String id, service, fonction, categorie, sexe;
  final DateTime? embauche, sortie, naissance;
  final bool archive;

  /// À l'effectif à la date `d` : embauché (ou embauche inconnue), pas encore parti ; un agent archivé sans date de sortie n'est compté nulle part.
  bool present(DateTime d) {
    if (archive && sortie == null) return false;
    if (embauche != null && embauche!.isAfter(d)) return false;
    if (sortie != null && sortie!.isBefore(d)) return false;
    return true;
  }
}

String _libelleSexe(String s) => s == 'F' ? 'Féminin' : (s == 'M' ? 'Masculin' : 'Non renseigné');

/// Calcule les statistiques RH. Voir la bibliothèque pour les règles (non calculable, petit effectif, droit de rémunération).
StatsRh statsRhCalculer(EntreeStatsRh e) {
  final seuil = e.seuil < ventSeuilPetitEffectif ? ventSeuilPetitEffectif : e.seuil;
  StatsRh refuse(RefusRh r) => StatsRh(dateReference: e.dateReference, du: e.du, au: e.au, seuil: seuil, refus: r);
  if (!e.droitStatistiques) {
    return refuse(const RefusRh('DROIT_STATISTIQUES_REQUIS', 'Les statistiques RH sont réservées à la Direction, à la DAF, à la RH et à l’administrateur.',
        'Demandez à l’administrateur d’accorder le droit « Statistiques RH » à votre rôle.'));
  }
  final ref = _date(e.dateReference), du = _date(e.du), au = _date(e.au);
  if (ref == null) return refuse(const RefusRh('DATE_REFERENCE_INVALIDE', 'La date de référence n’est pas une date valide.', 'Choisissez une date de référence au format jour/mois/année.'));
  if (du == null || au == null || du.isAfter(au)) {
    return refuse(const RefusRh('PERIODE_INVALIDE', 'La période est vide ou son début suit sa fin.', 'Choisissez un début de période qui précède (ou égale) la fin.'));
  }

  final tous = [
    for (final f in e.personnel)
      if (e.service.isEmpty || cleDeService(f['service']) == cleDeService(e.service)) _Agent(f)
  ];
  final aLaDate = [for (final a in tous) if (a.present(ref)) a];
  final parId = {for (final a in tous) a.id: a};
  final avert = <String>[];
  final archivesSansSortie = tous.where((a) => a.archive && a.sortie == null).length;
  if (archivesSansSortie > 0) {
    avert.add('$archivesSansSortie fiche(s) archivée(s) sans date de sortie : non comptées dans les effectifs (on ne sait pas quand ces agents sont partis).');
  }
  final sansEmbauche = aLaDate.where((a) => a.embauche == null).length;
  if (sansEmbauche > 0) avert.add('$sansEmbauche agent(s) sans date d’embauche : comptés dans les effectifs, absents des arrivées et des anciennetés.');

  final indicateurs = <IndicateurStatRh>[];
  final blocs = <BlocStatRh>[];
  final nbRef = aLaDate.length;

  // --- effectifs répartis --------------------------------------------------------------------------------------------------------------
  ColonneStatRh colN(String cle, String lib) => ColonneStatRh(cle, lib, 'personnes');
  BlocStatRh repartition(String id, String titre, String note, List<(String, String, int)> lignes) {
    final masque = statRhMasquer([[for (final l in lignes) l.$3]], seuil)[0];
    return BlocStatRh(
        id: id,
        titre: titre,
        note: note,
        colonnes: [colN('effectif', 'Effectif')],
        lignes: [
          for (var i = 0; i < lignes.length; i++)
            LigneStatRh(lignes[i].$1, lignes[i].$2, [masque[i] ? const ValeurStatRh.masquee() : ValeurStatRh.nombre(lignes[i].$3)])
        ]);
  }

  BlocStatRh nonCalculable(String id, String titre, String manque, {List<ColonneStatRh> colonnes = const [], bool reserve = false}) =>
      BlocStatRh(id: id, titre: titre, note: 'Non calculable : $manque.', colonnes: colonnes, lignes: const [], calculable: false, manque: manque, reserveRemuneration: reserve);

  List<(String, String, int)> parCle(Iterable<_Agent> agents, String Function(_Agent) cle, String Function(String) libelle, String vide) {
    final g = <String, int>{};
    for (final a in agents) {
      g[cle(a)] = (g[cle(a)] ?? 0) + 1;
    }
    final l = [for (final x in g.entries) (x.key, x.key.isEmpty ? vide : libelle(x.key), x.value)];
    l.sort((a, b) {
      if (a.$1.isEmpty != b.$1.isEmpty) return a.$1.isEmpty ? 1 : -1;
      final c = b.$3.compareTo(a.$3);
      return c != 0 ? c : a.$2.compareTo(b.$2);
    });
    return l;
  }

  indicateurs.add(IndicateurStatRh('effectif', 'Effectif à la date de référence', _compte(nbRef, seuil), 'personnes',
      'Agents présents le ${dateFR(ref)} : embauchés, pas encore partis, non archivés sans date de sortie.'));
  blocs.add(repartition('effectif_service', 'Effectif par service', 'Un service de moins de $seuil agents est masqué (petit effectif).',
      parCle(aLaDate, (a) => a.service, (s) => s, 'Service non renseigné')));
  blocs.add(repartition('effectif_fonction', 'Effectif par fonction', 'Une fonction de moins de $seuil agents est masquée (petit effectif).',
      parCle(aLaDate, (a) => a.fonction, rhaFonctionLabel, 'Fonction non renseignée')));
  blocs.add(repartition('effectif_categorie', 'Effectif par catégorie', 'Une catégorie de moins de $seuil agents est masquée (petit effectif).',
      parCle(aLaDate, (a) => a.categorie, (s) => s, 'Catégorie non renseignée')));
  final nF = aLaDate.where((a) => a.sexe == 'F').length, nM = aLaDate.where((a) => a.sexe == 'M').length, nN = nbRef - nF - nM;
  blocs.add(repartition('effectif_sexe', 'Effectif par sexe', 'Un agent dont le sexe n’est pas renseigné est compté « Non renseigné », jamais présumé.', [
    ('F', 'Féminin', nF),
    ('M', 'Masculin', nM),
    if (nN > 0) ('', 'Non renseigné', nN),
  ]));

  // --- tranches d'âge et d'ancienneté, pyramides -----------------------------------------------------------------------------------------
  String ans(int n) => n == 1 ? '1 an' : '$n ans';
  List<String> etiquettesTranches(List<int> b) => [
        'Moins de ${ans(b.first)}',
        for (var i = 0; i + 1 < b.length; i++) b[i + 1] - b[i] == 1 ? ans(b[i]) : '${b[i]} à ${ans(b[i + 1] - 1)}',
        '${ans(b.last)} et plus',
      ];
  int tranche(int annees, List<int> b) {
    var t = 0;
    while (t < b.length && annees >= b[t]) {
      t++;
    }
    return t;
  }

  void tranches(String idRep, String idPyr, String titre, String titrePyr, List<int> bornes, int? Function(_Agent) mesure, String manque, String libVide, String noteMesure) {
    final avec = aLaDate.where((a) => mesure(a) != null).toList();
    if (avec.isEmpty) {
      blocs.add(nonCalculable(idRep, titre, manque, colonnes: [colN('effectif', 'Effectif')]));
      blocs.add(nonCalculable(idPyr, titrePyr, manque));
      return;
    }
    final et = etiquettesTranches(bornes);
    final sansDonnee = aLaDate.length - avec.length;
    final sexes = ['F', 'M', if (nN > 0) ''];
    final grille = [for (var t = 0; t <= bornes.length; t++) [for (var j = 0; j < sexes.length; j++) 0]];
    for (final a in avec) {
      grille[tranche(mesure(a)!, bornes)][sexes.indexOf(a.sexe)]++;
    }
    final lignesRep = [
      for (var t = 0; t < et.length; t++) ('t$t', et[t], grille[t].fold<int>(0, (x, y) => x + y)),
      if (sansDonnee > 0) ('inconnu', libVide, sansDonnee),
    ];
    blocs.add(repartition(idRep, titre, '$noteMesure Moins de $seuil agents dans une tranche : masqué (petit effectif).', lignesRep));
    final sansGrille = [
      if (sansDonnee > 0) [for (final s in sexes) aLaDate.where((a) => mesure(a) == null && a.sexe == s).length]
    ];
    final tout = [...grille, ...sansGrille];
    final masque = statRhMasquer(tout, seuil);
    final nomsLignes = [...et, if (sansDonnee > 0) libVide];
    blocs.add(BlocStatRh(
        id: idPyr,
        titre: titrePyr,
        note: '$noteMesure Une cellule de moins de $seuil agents est masquée, avec une cellule voisine au besoin pour qu’aucune soustraction ne la retrouve.',
        colonnes: [for (final s in sexes) colN(s.isEmpty ? 'nr' : s.toLowerCase(), _libelleSexe(s))],
        lignes: [
          for (var i = 0; i < tout.length; i++)
            LigneStatRh(i < et.length ? 't$i' : 'inconnu', nomsLignes[i],
                [for (var j = 0; j < sexes.length; j++) masque[i][j] ? const ValeurStatRh.masquee() : ValeurStatRh.nombre(tout[i][j])])
        ]));
  }

  tranches('effectif_age', 'pyramide_age', 'Effectif par tranche d’âge', 'Pyramide des âges', e.bornesAge,
      (a) => a.naissance == null ? null : _moisRevolus(a.naissance!, ref) ~/ 12, 'date de naissance', 'Date de naissance non renseignée', 'Âge en années révolues à la date de référence.');
  tranches('effectif_anciennete', 'pyramide_anciennete', 'Effectif par tranche d’ancienneté', 'Pyramide des anciennetés', e.bornesAnciennete,
      (a) => a.embauche == null ? null : _moisRevolus(a.embauche!, ref) ~/ 12, 'date d’embauche', 'Date d’embauche non renseignée',
      'Ancienneté en années révolues depuis la date d’embauche (les interruptions ne sont pas déduites).');

  // --- moyennes --------------------------------------------------------------------------------------------------------------------------
  ValeurStatRh moyenne(List<num> v) {
    if (v.isEmpty) return const ValeurStatRh.nonCalculable();
    if (v.length < seuil) return const ValeurStatRh.masquee();
    final m = v.fold<num>(0, (a, b) => a + b) / v.length;
    return ValeurStatRh.nombre(_r1(m));
  }

  final anciennetes = [for (final a in aLaDate) if (a.embauche != null) _moisRevolus(a.embauche!, ref) / 12];
  indicateurs.add(IndicateurStatRh('anciennete_moyenne', 'Ancienneté moyenne', moyenne(anciennetes), 'ans',
      'Moyenne des années depuis la date d’embauche, sur les agents qui en ont une (arrondie au dixième).',
      manque: anciennetes.isEmpty ? 'date d’embauche' : ''));

  // --- affectations : durée dans le poste, mouvements, vacance ---------------------------------------------------------------------------
  final aff = e.affectations == null ? null : [for (final x in e.affectations!) if (x['statut'] != 'archive') x];
  bool enCours(FicheStatRh x, DateTime d) {
    final debut = _date(x['dateDebut']), fin = _date(x['dateFin']);
    return debut != null && !debut.isAfter(d) && (fin == null || !fin.isBefore(d));
  }

  const manqueAff = 'registre des affectations de poste';
  if (aff == null) {
    indicateurs.add(IndicateurStatRh('duree_moyenne_poste', 'Durée moyenne dans le poste', const ValeurStatRh.nonCalculable(), 'mois', 'Moyenne des mois écoulés depuis le début de l’affectation principale en cours.',
        manque: manqueAff));
  } else {
    final enc = [
      for (final x in aff)
        if ('${x['type'] ?? 'principale'}' == 'principale' && enCours(x, ref) && (e.service.isEmpty || parId.containsKey('${x['employeId']}'))) x
    ];
    final durees = [for (final x in enc) _moisRevolus(_date(x['dateDebut'])!, ref)];
    final agentsDistincts = {for (final x in enc) '${x['employeId']}'}.length;
    indicateurs.add(IndicateurStatRh(
        'duree_moyenne_poste',
        'Durée moyenne dans le poste',
        durees.isEmpty
            ? const ValeurStatRh.nonCalculable()
            : agentsDistincts < seuil
                ? const ValeurStatRh.masquee()
                : ValeurStatRh.nombre(_r1(durees.fold<int>(0, (a, b) => a + b) / durees.length)),
        'mois',
        'Moyenne des mois révolus depuis le début de chaque affectation principale en cours à la date de référence (arrondie au dixième).',
        manque: durees.isEmpty ? 'affectation principale en cours' : ''));
  }

  // mouvements
  final aDateSortie = tous.any((a) => a.sortie != null);
  final arrivees = [for (final a in tous) if (_dans(a.embauche, du, au)) a].length;
  final departs = [for (final a in tous) if (_dans(a.sortie, du, au)) a].length;
  ValeurStatRh nbPersonnes(Iterable<String> ids) => _compte(ids.toSet().length, seuil);
  indicateurs.add(IndicateurStatRh('arrivees', 'Arrivées de la période', _compte(arrivees, seuil), 'personnes', 'Agents dont la date d’embauche tombe dans la période.'));
  indicateurs.add(IndicateurStatRh('departs', 'Départs de la période', aDateSortie ? _compte(departs, seuil) : const ValeurStatRh.nonCalculable(), 'personnes',
      'Agents dont la date de sortie (dernier jour de présence) tombe dans la période.',
      manque: aDateSortie ? '' : 'date de sortie'));
  Iterable<String> debutsDe(String type) => [
        for (final x in aff ?? const <FicheStatRh>[])
          if (x['type'] == type && _dans(_date(x['dateDebut']), du, au) && (e.service.isEmpty || parId.containsKey('${x['employeId']}'))) '${x['employeId']}'
      ];
  void parType(String id, String libelle, String type, String def) {
    indicateurs.add(IndicateurStatRh(id, libelle, aff == null ? const ValeurStatRh.nonCalculable() : nbPersonnes(debutsDe(type)), 'personnes', def, manque: aff == null ? manqueAff : ''));
  }

  parType('mutations', 'Mutations de la période', 'mutation', 'Agents ayant une affectation de type mutation qui débute dans la période.');
  parType('promotions', 'Promotions de la période', 'promotion', 'Agents ayant une affectation de type promotion qui débute dans la période.');
  parType('interims_debutes', 'Intérims débutés', 'interim', 'Agents ayant une affectation de type intérim qui débute dans la période.');
  final interimsEnCours = [
    for (final x in aff ?? const <FicheStatRh>[])
      if (x['type'] == 'interim' && enCours(x, au) && (e.service.isEmpty || parId.containsKey('${x['employeId']}'))) '${x['employeId']}'
  ];
  indicateurs.add(IndicateurStatRh('interims_en_cours', 'Intérims en cours à la fin de la période', aff == null ? const ValeurStatRh.nonCalculable() : nbPersonnes(interimsEnCours), 'personnes',
      'Agents ayant une affectation de type intérim en cours le dernier jour de la période.',
      manque: aff == null ? manqueAff : ''));

  // effectif moyen et turnover : la différence entre l'effectif de début, l'effectif de fin, les arrivées et les départs retrouverait un mouvement masqué ; on les masque ensemble.
  final veille = du.subtract(const Duration(days: 1));
  final debut = tous.where((a) => a.present(veille)).length, fin = tous.where((a) => a.present(au)).length;
  final sensible = (arrivees > 0 && arrivees < seuil) || (departs > 0 && departs < seuil);
  final moyenEff = (debut + fin) / 2;
  ValeurStatRh effMoyen, turnover;
  String manqueTurnover = '';
  if (!aDateSortie) {
    turnover = const ValeurStatRh.nonCalculable();
    manqueTurnover = 'date de sortie';
    effMoyen = sensible ? const ValeurStatRh.masquee() : ValeurStatRh.nombre(_r1(moyenEff));
  } else {
    effMoyen = sensible ? const ValeurStatRh.masquee() : ValeurStatRh.nombre(_r1(moyenEff));
    if (departs == 0) {
      turnover = moyenEff == 0 ? const ValeurStatRh.nonCalculable() : const ValeurStatRh.nombre(0);
      if (moyenEff == 0) manqueTurnover = 'effectif moyen nul';
    } else if (sensible || (moyenEff > 0 && moyenEff < seuil)) {
      turnover = const ValeurStatRh.masquee();
    } else {
      turnover = ValeurStatRh.nombre(_r1(departs / moyenEff * 100));
    }
  }
  indicateurs.add(IndicateurStatRh('effectif_moyen', 'Effectif moyen de la période', effMoyen, 'personnes',
      'Moyenne de l’effectif la veille du début de la période et de l’effectif le dernier jour (arrondie au dixième). Masqué si les arrivées ou les départs sont masqués.'));
  indicateurs.add(IndicateurStatRh('turnover', 'Turnover de la période', turnover, '%',
      'Départs de la période divisés par l’effectif moyen, en pourcentage. Masqué dès que les arrivées ou les départs sont masqués (leur différence avec les effectifs les retrouverait).',
      manque: manqueTurnover));

  // vacance
  final postes = e.postes == null ? null : [for (final p in e.postes!) if (p['statut'] != 'archive') p];
  final cibles = postes == null ? <FicheStatRh>[] : [for (final p in postes) if (p['effectif'] is num && (p['effectif'] as num) > 0) p];
  const colVac = [
    ColonneStatRh('cible', 'Places cibles', 'places'),
    ColonneStatRh('occupees', 'Places occupées', 'places'),
    ColonneStatRh('vacantes', 'Places vacantes', 'places'),
    ColonneStatRh('sureffectif', 'Sureffectif', 'places'),
    ColonneStatRh('taux', 'Taux d’occupation', '%'),
  ];
  if (postes == null || cibles.isEmpty || aff == null) {
    final manque = aff == null ? manqueAff : (postes == null ? 'registre des postes' : 'effectif cible des postes');
    indicateurs.add(IndicateurStatRh('places_vacantes', 'Places vacantes', const ValeurStatRh.nonCalculable(), 'places', 'Places cibles moins places occupées, poste par poste (jamais négatif).', manque: manque));
    indicateurs.add(IndicateurStatRh('taux_occupation', 'Taux d’occupation des postes', const ValeurStatRh.nonCalculable(), '%',
        'Places occupées (plafonnées à l’effectif cible de chaque poste) divisées par les places cibles.',
        manque: manque));
    blocs.add(nonCalculable('vacance_service', 'Vacance et taux d’occupation par service', manque, colonnes: colVac));
    blocs.add(nonCalculable('postes_vacants', 'Postes sans titulaire', manque));
  } else {
    final occupees = <String, int>{};
    for (final x in aff) {
      if (enCours(x, ref)) occupees['${x['posteId']}'] = (occupees['${x['posteId']}'] ?? 0) + 1;
    }
    final par = <String, List<int>>{}; // service -> cible, occupées, vacantes, sureffectif
    var totCible = 0, totOcc = 0, totVac = 0, totOccPlaf = 0;
    final vides = <(String, String, int)>[];
    for (final p in cibles) {
      final svc = '${p['service'] ?? ''}'.trim();
      if (e.service.isNotEmpty && cleDeService(svc) != cleDeService(e.service)) continue;
      final cible = (p['effectif'] as num).toInt();
      final occ = occupees['${p['id']}'] ?? 0;
      final l = par.putIfAbsent(svc, () => [0, 0, 0, 0]);
      l[0] += cible;
      l[1] += occ;
      l[2] += cible > occ ? cible - occ : 0;
      l[3] += occ > cible ? occ - cible : 0;
      totCible += cible;
      totOcc += occ;
      totVac += cible > occ ? cible - occ : 0;
      totOccPlaf += occ > cible ? cible : occ;
      if (occ == 0) vides.add(('${p['id']}', '${p['intitule'] ?? p['id']}${svc.isEmpty ? '' : ' — $svc'}', cible));
    }
    final liste = par.entries.toList()..sort((a, b) => b.value[0].compareTo(a.value[0]) != 0 ? b.value[0].compareTo(a.value[0]) : a.key.compareTo(b.key));
    final masque = statRhMasquer([[for (final x in liste) x.value[1]]], seuil)[0];
    final sansMasque = totOcc == 0 || totOcc >= seuil;
    indicateurs.add(IndicateurStatRh('places_vacantes', 'Places vacantes', sansMasque ? ValeurStatRh.nombre(totVac) : const ValeurStatRh.masquee(), 'places',
        'Places cibles moins places occupées, poste par poste (jamais négatif) : un poste en sureffectif ne compense pas un poste vacant.'));
    indicateurs.add(IndicateurStatRh('taux_occupation', 'Taux d’occupation des postes', !sansMasque ? const ValeurStatRh.masquee() : ValeurStatRh.nombre(_r1(totOccPlaf / totCible * 100)), '%',
        'Places occupées (plafonnées à l’effectif cible de chaque poste) divisées par les places cibles, en pourcentage.'));
    blocs.add(BlocStatRh(
        id: 'vacance_service',
        titre: 'Vacance et taux d’occupation par service',
        note: 'Places cibles (effectif cible des postes) et places occupées par les affectations en cours à la date de référence. Les places occupées d’un service de moins de $seuil sont masquées, '
            'ainsi que les places vacantes, le sureffectif et le taux qui les retrouveraient.',
        colonnes: colVac,
        lignes: [
          for (var i = 0; i < liste.length; i++)
            LigneStatRh(liste[i].key.isEmpty ? 'sans_service' : liste[i].key, liste[i].key.isEmpty ? 'Service non renseigné' : liste[i].key, [
              ValeurStatRh.nombre(liste[i].value[0]),
              if (masque[i]) ...[const ValeurStatRh.masquee(), const ValeurStatRh.masquee(), const ValeurStatRh.masquee(), const ValeurStatRh.masquee()] else ...[
                ValeurStatRh.nombre(liste[i].value[1]),
                ValeurStatRh.nombre(liste[i].value[2]),
                ValeurStatRh.nombre(liste[i].value[3]),
                ValeurStatRh.nombre(_r1((liste[i].value[0] - liste[i].value[2]) / liste[i].value[0] * 100)),
              ]
            ])
        ]));
    blocs.add(BlocStatRh(
        id: 'postes_vacants',
        titre: 'Postes sans titulaire',
        note: 'Les postes dont aucune affectation n’est en cours à la date de référence (aucune personne n’est concernée : rien n’est masqué).',
        colonnes: const [ColonneStatRh('cible', 'Places cibles', 'places')],
        lignes: [for (final v in vides) LigneStatRh(v.$1, v.$2, [ValeurStatRh.nombre(v.$3)])]));
  }

  // --- absentéisme, congés, heures supplémentaires -----------------------------------------------------------------------------------------
  String serviceDe(FicheStatRh r) {
    final s = '${r['service'] ?? ''}'.trim();
    return s.isNotEmpty ? s : (parId['${r['employeId']}']?.service ?? '');
  }

  bool dansLePerimetre(FicheStatRh r) => e.service.isEmpty || serviceDe(r) == e.service;

  BlocStatRh parServiceMasque(String id, String titre, String note, Map<String, (Set<String>, List<num>)> g, List<ColonneStatRh> colonnes, List<ValeurStatRh> Function(List<num>) cellules) {
    final l = g.entries.toList()..sort((a, b) => b.value.$1.length.compareTo(a.value.$1.length) != 0 ? b.value.$1.length.compareTo(a.value.$1.length) : a.key.compareTo(b.key));
    return BlocStatRh(id: id, titre: titre, note: note, colonnes: colonnes, lignes: [
      for (final x in l)
        LigneStatRh(x.key.isEmpty ? 'sans_service' : x.key, x.key.isEmpty ? 'Service non renseigné' : x.key, [
          if (x.value.$1.length < seuil) ...[for (final _ in colonnes) const ValeurStatRh.masquee()] else ...cellules(x.value.$2),
        ])
    ]);
  }

  final pres = e.presences == null
      ? <FicheStatRh>[]
      : [for (final r in e.presences!) if (r['statut'] != 'archive' && _dans(_date(r['date']), du, au) && dansLePerimetre(r)) r];
  const colAbs = [
    ColonneStatRh('agents', 'Agents pointés', 'personnes'),
    ColonneStatRh('observes', 'Journées pointées', 'jours'),
    ColonneStatRh('absences', 'Journées d’absence', 'jours'),
    ColonneStatRh('taux', 'Taux d’absentéisme', '%'),
  ];
  if (pres.isEmpty) {
    blocs.add(nonCalculable('absenteisme', 'Absentéisme par service', 'pointages de présence de la période (aucun pointage enregistré)', colonnes: colAbs));
  } else {
    final g = <String, (Set<String>, List<num>)>{};
    for (final r in pres) {
      final x = g.putIfAbsent(serviceDe(r), () => ({}, [0, 0]));
      x.$1.add('${r['employeId']}');
      x.$2[0]++;
      if (r['etat'] == 'absent') x.$2[1]++;
    }
    blocs.add(_avecAgents(
        parServiceMasque(
            'absenteisme',
            'Absentéisme par service',
            'Journées d’absence divisées par les journées pointées, sur les seuls jours renseignés. Un service de moins de $seuil agents pointés est masqué (petit effectif).',
            g,
            colAbs,
            (v) => [ValeurStatRh.nombre(0), ValeurStatRh.nombre(v[0]), ValeurStatRh.nombre(v[1]), ValeurStatRh.nombre(_r1(v[1] / v[0] * 100))]),
        g));
  }

  final congesPer = e.conges == null
      ? <FicheStatRh>[]
      : [for (final r in e.conges!) if (r['statut'] != 'archive' && r['statutConge'] == 'valide' && _dans(_date(r['dateDebut']), du, au) && dansLePerimetre(r)) r];
  const colCg = [ColonneStatRh('agents', 'Agents en congé', 'personnes'), ColonneStatRh('jours', 'Jours accordés', 'jours')];
  if (e.conges == null || e.conges!.isEmpty) {
    blocs.add(nonCalculable('conges', 'Congés par service', 'registre des congés (aucun congé enregistré)', colonnes: colCg));
  } else {
    final g = <String, (Set<String>, List<num>)>{};
    for (final r in congesPer) {
      final x = g.putIfAbsent(serviceDe(r), () => ({}, [0]));
      x.$1.add('${r['employeId']}');
      x.$2[0] += r['duree'] is num ? r['duree'] as num : (num.tryParse('${r['duree'] ?? ''}') ?? 0);
    }
    blocs.add(_avecAgents(
        parServiceMasque('conges', 'Congés par service',
            'Jours des congés accordés qui débutent dans la période. Un service de moins de $seuil agents en congé est masqué (petit effectif).', g, colCg, (v) => [ValeurStatRh.nombre(0), ValeurStatRh.nombre(v[0])]),
        g));
  }

  final mois = <String>{};
  for (var d = DateTime.utc(du.year, du.month, 1); !d.isAfter(au); d = DateTime.utc(d.year, d.month + 1, 1)) {
    mois.add(paiPeriodeLibelle(d.year, d.month - 1));
  }
  final hs = e.heuresSup == null
      ? <FicheStatRh>[]
      : [for (final r in e.heuresSup!) if (r['statut'] != 'archive' && r['valide'] == true && mois.contains('${r['periode']}') && dansLePerimetre(r)) r];
  const colHs = [ColonneStatRh('agents', 'Agents concernés', 'personnes'), ColonneStatRh('heures', 'Heures supplémentaires validées', 'heures')];
  if (e.heuresSup == null || e.heuresSup!.isEmpty) {
    blocs.add(nonCalculable('heures_sup', 'Heures supplémentaires par service', 'registre des heures supplémentaires (aucune déclaration enregistrée)', colonnes: colHs));
  } else {
    final g = <String, (Set<String>, List<num>)>{};
    for (final r in hs) {
      final x = g.putIfAbsent(serviceDe(r), () => ({}, [0]));
      x.$1.add('${r['employeId']}');
      x.$2[0] += r['heures'] is num ? r['heures'] as num : (num.tryParse('${r['heures'] ?? ''}') ?? 0);
    }
    blocs.add(_avecAgents(
        parServiceMasque('heures_sup', 'Heures supplémentaires par service',
            'Heures des déclarations VALIDÉES dont la période (mois) rencontre la période choisie. Un service de moins de $seuil agents concernés est masqué (petit effectif).', g, colHs,
            (v) => [ValeurStatRh.nombre(0), ValeurStatRh.nombre(v[0])]),
        g));
  }

  // --- rémunération : réservée au droit de la consulter (sinon ABSENTE du résultat) ---------------------------------------------------------
  if (e.droitRemuneration) {
    final lignesRem = e.remunerations == null
        ? null
        : [for (final r in e.remunerations!) if (r['statut'] != 'archive' && (r['statut'] == null || r['statut'] == 'valide') && _date(r['dateEffet']) != null && r['nouveauMontant'] is num) r];
    num? salaireA(_Agent a, DateTime d) {
      if (lignesRem == null) {
        final s = a.fiche['salaireBase'];
        return s is num && s > 0 ? s : null;
      }
      FicheStatRh? meilleure;
      for (final r in lignesRem) {
        if ('${r['employeId']}' != a.id) continue;
        final eff = _date(r['dateEffet'])!;
        if (eff.isAfter(d)) continue;
        if (meilleure == null || !eff.isBefore(_date(meilleure['dateEffet'])!)) meilleure = r;
      }
      return meilleure == null ? null : meilleure['nouveauMontant'] as num;
    }

    if (lignesRem == null) {
      avert.add('Aucun historique de rémunération fourni : le salaire de la fiche est appliqué à chaque mois (estimation, sans les augmentations passées).');
    }
    final colMasse = [colN('effectif', 'Agents rémunérés'), const ColonneStatRh('masse', 'Masse salariale', 'FCFA')];
    final lignesMasse = <LigneStatRh>[];
    var m = DateTime.utc(du.year, du.month, 1);
    while (!m.isAfter(au)) {
      final finMois = DateTime.utc(m.year, m.month + 1, 0);
      var n = 0;
      num masse = 0;
      for (final a in tous) {
        if (!a.present(finMois)) continue;
        final s = salaireA(a, finMois);
        if (s == null) continue;
        n++;
        masse += s;
      }
      final cle = '${m.year.toString().padLeft(4, '0')}-${m.month.toString().padLeft(2, '0')}';
      lignesMasse.add(LigneStatRh(cle, paiPeriodeLibelle(m.year, m.month - 1), n == 0
          ? [const ValeurStatRh.nonCalculable(), const ValeurStatRh.nonCalculable()]
          : n < seuil
              ? [const ValeurStatRh.masquee(), const ValeurStatRh.masquee()]
              : [ValeurStatRh.nombre(n), ValeurStatRh.nombre(masse)]));
      m = DateTime.utc(m.year, m.month + 1, 1);
    }
    blocs.add(BlocStatRh(
        id: 'masse_salariale',
        titre: 'Masse salariale par mois',
        note: lignesRem == null
            ? 'Somme des salaires de base des agents présents le dernier jour du mois (estimation : aucun historique de rémunération). Un mois de moins de $seuil agents rémunérés est masqué.'
            : 'Somme des salaires en vigueur (dernière ligne validée à la date d’effet) des agents présents le dernier jour du mois. Un mois de moins de $seuil agents rémunérés est masqué ; '
                'les agents sans ligne de rémunération ne sont pas comptés.',
        colonnes: colMasse,
        lignes: lignesMasse,
        reserveRemuneration: true));

    final sal = <String, List<num>>{};
    for (final a in aLaDate) {
      final s = salaireA(a, ref);
      if (s != null) sal.putIfAbsent(a.categorie, () => []).add(s);
    }
    const colSal = [ColonneStatRh('effectif', 'Agents rémunérés', 'personnes'), ColonneStatRh('moyen', 'Salaire moyen', 'FCFA')];
    if (sal.isEmpty) {
      blocs.add(nonCalculable('salaire_categorie', 'Salaire moyen par catégorie', 'salaire des agents (aucune ligne de rémunération en vigueur)', colonnes: colSal, reserve: true));
    } else {
      final cats = sal.entries.toList()..sort((a, b) => b.value.length.compareTo(a.value.length) != 0 ? b.value.length.compareTo(a.value.length) : a.key.compareTo(b.key));
      final masque = statRhMasquer([[for (final c in cats) c.value.length]], seuil)[0];
      blocs.add(BlocStatRh(
          id: 'salaire_categorie',
          titre: 'Salaire moyen par catégorie',
          note: 'Salaire en vigueur à la date de référence, moyenne arrondie au dixième. Une catégorie de moins de $seuil agents est masquée, avec une catégorie voisine au besoin '
              'pour que la masse totale ne la retrouve pas.',
          colonnes: colSal,
          reserveRemuneration: true,
          lignes: [
            for (var i = 0; i < cats.length; i++)
              LigneStatRh(cats[i].key.isEmpty ? 'sans_categorie' : cats[i].key, cats[i].key.isEmpty ? 'Catégorie non renseignée' : cats[i].key, masque[i]
                  ? [const ValeurStatRh.masquee(), const ValeurStatRh.masquee()]
                  : [ValeurStatRh.nombre(cats[i].value.length), ValeurStatRh.nombre(_r1(cats[i].value.fold<num>(0, (a, b) => a + b) / cats[i].value.length))])
          ]));
    }
  }

  final notes = [
    'Règle « $statRhCodePetitEffectif » : aucune statistique n’est calculée ni montrée pour moins de $seuil agents ; une ligne voisine est masquée en complément pour qu’une soustraction ne retrouve pas un petit effectif.',
    'Une statistique dont la donnée manque est « non calculable » et dit laquelle ; ce n’est jamais zéro.',
    'Tranches d’âge et d’ancienneté : bornes réglables en base (valeurs d’attente à valider par la Direction).',
    'Les services, fonctions et catégories sont ceux de la fiche de l’agent aujourd’hui (le dossier ne garde pas l’historique de ces champs).',
    if (!e.droitRemuneration) 'Masse salariale et salaire moyen : réservés au droit de consulter la rémunération.',
  ];
  return StatsRh(dateReference: e.dateReference, du: e.du, au: e.au, seuil: seuil, indicateurs: indicateurs, blocs: blocs, notes: notes, avertissements: avert);
}

/// Remet le nombre d'agents (colonne « agents ») dans un bloc par service : la ligne masquée garde son code, la ligne visible reçoit l'effectif réel de ses agents distincts.
BlocStatRh _avecAgents(BlocStatRh b, Map<String, (Set<String>, List<num>)> g) => BlocStatRh(
    id: b.id,
    titre: b.titre,
    note: b.note,
    colonnes: b.colonnes,
    lignes: [
      for (final l in b.lignes)
        LigneStatRh(l.cle, l.etiquette, [
          l.cellules.first.masquee ? l.cellules.first : ValeurStatRh.nombre(g[l.cle == 'sans_service' ? '' : l.cle]!.$1.length),
          ...l.cellules.skip(1)
        ])
    ]);
