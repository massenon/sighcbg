/// LE RAPPORT D'ACTIVITÉ PAR SECTEUR (décision de l'utilisateur du 11/12/2026) : la grille « Répartition des activités permettant l'évaluation des différents secteurs de
/// la clinique », portée au logiciel. Huit secteurs ; chacun compte, sur une période, les actes FACTURÉS qui lui sont rattachés (une ligne par acte, un total par secteur).
/// Deux secteurs ne comptent pas des actes : l'ACCUEIL rend le nombre total des consultations (toutes spécialités confondues, déjà comptées dans leur secteur), la
/// PHARMACIE rend un MONTANT (le total des recettes de ses lignes), jamais un nombre d'actes.
///
/// LE RATTACHEMENT EST UN RÉGLAGE (paramètres datés de la famille `listes_rap`, graine propre à l'installation, jamais une constante lue par l'écran) :
///  * [actCleSecteurs] : les secteurs, entrées « code=Libellé|mode » séparées par un point-virgule (`mode` : `actes`, `consultations` ou `recettes`) ;
///  * [actCleRattachements] : les rattachements, entrées « clé=secteur|libellé de la grille » séparées par un point-virgule. La clé est le CODE d'un acte du catalogue des
///    prestations et tarifs, ou `famille:<FAMILLE>` (tout acte de cette famille du catalogue qui n'est pas rattaché lui-même), ou `categorie:<catégorie>` (une ligne de
///    facture de cette catégorie ou de cette nature que rien d'autre ne rattache : `analyse`, `medicament`…). Le libellé de la grille est facultatif : il est AFFICHÉ tel
///    quel (fautes du papier comprises) et deux rattachements d'un même secteur au même libellé ne font qu'une ligne.
///
/// Rien n'est deviné : un acte du catalogue que rien ne rattache est SIGNALÉ ([RapportActiviteSecteurs.nonRattaches]), une ligne facturée qu'aucun acte du catalogue ni aucune
/// catégorie ne rattache aussi ([RapportActiviteSecteurs.horsRattachement]) ; un comptage impossible est « non calculable » (`null`), jamais zéro ; une clé rattachée deux
/// fois n'est comptée qu'une fois (la première entrée fait foi) et la remarque le dit. Le rapport ne lit ni ne rend AUCUN champ de patient : des nombres et des montants.
///
/// Dart pur, aucune horloge : la période est fournie (AAAA-MM-JJ, bornes incluses).
library;

import '../format/recherche.dart' show normaliser;
import '../parametres/parametres.dart' show DefinitionParametre, TypeParametre;

/// Les clés des deux réglages.
const String actCleSecteurs = 'pilotage.activiteSecteurs.secteurs';
const String actCleRattachements = 'pilotage.activiteSecteurs.rattachements';

/// Les trois façons de compter un secteur.
const String actModeActes = 'actes';
const String actModeConsultations = 'consultations';
const String actModeRecettes = 'recettes';
const List<String> actModes = [actModeActes, actModeConsultations, actModeRecettes];

/// Les préfixes des clés qui ne sont pas un code d'acte.
const String actPrefixeFamille = 'famille:';
const String actPrefixeCategorie = 'categorie:';

/// Le motif d'un comptage impossible, dit à l'écran à la place d'un nombre.
const String actNonCalculable = 'non calculable';

// ---------------------------------------------------------------------------------------------------------------------------------------------
// LA GRAINE DE CETTE INSTALLATION (secteurs génériques, actes de son propre catalogue). Proposition à valider par la Direction ; se règle par une version datée.
// ---------------------------------------------------------------------------------------------------------------------------------------------

const String actSecteursGraine = 'medecine=Médecine générale|actes; chirurgie=Chirurgie|actes; maternite=Maternité|actes; imagerie=Imagerie médicale|actes; '
    'laboratoire=Laboratoire|actes; accueil=Accueil (nombre total de consultations)|consultations; soins=Soins, pansements et hospitalisation|actes; '
    'pharmacie=Pharmacie (total des recettes)|recettes';

const String actRattachementsGraine = 'MG01=medecine; MG02=medecine; CONS-DOM-GEN=medecine; MG03=medecine; MG04=medecine; MG05=medecine; MG06=medecine; '
    'famille:CERTIFICAT=medecine|Certificats; MT01=medecine; MT02=medecine; MT03=medecine; MT04=medecine; MT05=medecine; '
    'CH01=chirurgie; CONS-SPE-SRV=chirurgie; CH02=chirurgie; CONS-DOM-SPE=chirurgie; CH03=chirurgie; CH04=chirurgie; CH05=chirurgie; CH06=chirurgie; CH07=chirurgie; '
    'CH08=chirurgie; CH09=chirurgie; CH10=chirurgie; CH11=chirurgie; CH12=chirurgie; '
    'MA01=maternite; MA02=maternite; MA03=maternite; MA04=maternite; MA05=maternite; MA06=maternite; MA07=maternite; MA08=maternite; MA09=maternite; MA10=maternite; '
    'MA11=maternite; MA12=maternite; MA13=maternite; MA14=maternite; MA15=maternite; MA16=maternite; MA17=maternite; MA18=maternite; GY-SAA=maternite; '
    'famille:GYNECO=maternite|Autres actes de maternité; '
    'IM01=imagerie; IM02=imagerie; IM03=imagerie; IM04=imagerie; IM05=imagerie; IM06=imagerie; famille:IMAGERIE=imagerie|Autres examens d’imagerie; '
    'categorie:imagerie=imagerie|Autres examens d’imagerie; '
    'famille:LABO=laboratoire|Analyses de laboratoire; categorie:analyse=laboratoire|Analyses de laboratoire; '
    'SO01=soins; SO02=soins; SO03=soins; SO04=soins; SO05=soins; SO06=soins; SO07=soins; SO08=soins; SO09=soins; SO10=soins; SO11=soins; SO12=soins; SO13=soins; '
    'SO14=soins; SO15=soins; SO16=soins; SO17=soins; SO18=soins; SO19=soins; SO20=soins; SO21=soins; SO22=soins; SO23=soins; SO24=soins; SO25=soins; SO26=soins; '
    'SO27=soins; HO01=soins; HO02=soins; HO03=soins; famille:AMI=soins|Autres soins infirmiers; '
    'categorie:medicament=pharmacie|Total des recettes; categorie:vitamine=pharmacie|Total des recettes';

const String _sourceGraine = 'Proposition à valider par la Direction : huit secteurs génériques et les actes du catalogue de la clinique (décision de l’utilisateur du 11/12/2026)';

/// Les deux réglages du rapport (famille « Listes de référence — Rapports »).
List<DefinitionParametre> actDefinitionsParametres() => const [
      DefinitionParametre(
        cle: actCleSecteurs,
        famille: 'listes_rap',
        type: TypeParametre.texte,
        defaut: actSecteursGraine,
        libelle: 'Rapport d’activité par secteur : secteurs',
        aide: 'Les secteurs du rapport, entrées « code=Libellé|mode » séparées par un point-virgule. Le mode dit ce que le secteur compte : « actes » (les actes '
            'facturés qui lui sont rattachés), « consultations » (le nombre total des consultations, toutes spécialités confondues) ou « recettes » (le montant facturé '
            'des lignes rattachées). Proposition à valider par la Direction ; se règle par une nouvelle version datée.',
        source: _sourceGraine,
        branche: true,
        appliquePar: 'Rapport d’activité par secteur (Pilotage)',
      ),
      DefinitionParametre(
        cle: actCleRattachements,
        famille: 'listes_rap',
        type: TypeParametre.texte,
        defaut: actRattachementsGraine,
        libelle: 'Rapport d’activité par secteur : rattachement des actes',
        aide: 'Le secteur de chaque acte du catalogue des prestations et tarifs, entrées « code=secteur » (ou « code=secteur|libellé affiché ») séparées par un '
            'point-virgule. « famille:FAMILLE=secteur » rattache les actes d’une famille du catalogue qui ne le sont pas eux-mêmes ; « categorie:analyse=secteur » '
            'rattache les lignes facturées d’une catégorie (analyse, imagerie, medicament…). Un acte que rien ne rattache est signalé par le rapport. Proposition à '
            'valider par la Direction ; se règle par une nouvelle version datée.',
        source: _sourceGraine,
        branche: true,
        appliquePar: 'Rapport d’activité par secteur (Pilotage)',
      ),
    ];

// ---------------------------------------------------------------------------------------------------------------------------------------------
// La lecture des réglages
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Un secteur du rapport.
class SecteurActivite {
  const SecteurActivite(this.code, this.libelle, this.mode);
  final String code;
  final String libelle;

  /// [actModeActes], [actModeConsultations] ou [actModeRecettes].
  final String mode;
}

/// Un rattachement : la clé (code d'acte, `famille:…`, `categorie:…`), le secteur, le libellé de la grille (vide : celui du catalogue).
class RattachementActivite {
  const RattachementActivite(this.cle, this.secteur, this.libelleGrille);
  final String cle;
  final String secteur;
  final String libelleGrille;
}

List<String> _entrees(Object? texte) => [
      for (final e in '${texte ?? ''}'.split(';'))
        if (e.trim().isNotEmpty) e.trim()
    ];

/// Les secteurs lus du réglage ; une entrée sans code, ou d'un mode inconnu, est écartée et nommée dans [illisibles].
List<SecteurActivite> actLireSecteurs(Object? texte, {List<String>? illisibles}) {
  final out = <SecteurActivite>[];
  for (final e in _entrees(texte)) {
    final i = e.indexOf('=');
    final code = (i < 0 ? '' : e.substring(0, i)).trim();
    final reste = i < 0 ? '' : e.substring(i + 1);
    final j = reste.lastIndexOf('|');
    final libelle = (j < 0 ? reste : reste.substring(0, j)).trim();
    final mode = j < 0 ? actModeActes : reste.substring(j + 1).trim();
    if (code.isEmpty || !actModes.contains(mode) || out.any((s) => s.code == code)) {
      illisibles?.add(e);
      continue;
    }
    out.add(SecteurActivite(code, libelle.isEmpty ? code : libelle, mode));
  }
  return out;
}

/// Les rattachements lus du réglage, dans l'ordre ; les entrées illisibles (sans `=` ou sans secteur) sont nommées dans [illisibles].
List<RattachementActivite> actLireRattachements(Object? texte, {List<String>? illisibles}) {
  final out = <RattachementActivite>[];
  for (final e in _entrees(texte)) {
    final i = e.indexOf('=');
    final cle = (i < 0 ? '' : e.substring(0, i)).trim();
    final reste = i < 0 ? '' : e.substring(i + 1);
    final j = reste.indexOf('|');
    final secteur = (j < 0 ? reste : reste.substring(0, j)).trim();
    final libelle = j < 0 ? '' : reste.substring(j + 1).trim();
    if (cle.isEmpty || secteur.isEmpty) {
      illisibles?.add(e);
      continue;
    }
    out.add(RattachementActivite(cle, secteur, libelle));
  }
  return out;
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Le rapport
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Une ligne d'un secteur : le libellé affiché, les actes du catalogue qu'elle regroupe, le nombre (ou le montant pour un secteur « recettes ») ; `null` = non calculable.
class LigneActivite {
  LigneActivite(this.libelle, this.actes, this.valeur, this.motif);
  final String libelle;
  final List<String> actes;
  num? valeur;
  String motif;

  Map<String, Object?> versJson() => {'libelle': libelle, 'actes': actes, 'valeur': valeur, if (motif.isNotEmpty) 'motif': motif};
}

/// Un secteur du rapport : ses lignes et son total (`null` = non calculable, [motif] dit pourquoi).
class SecteurRapport {
  SecteurRapport(this.secteur, this.lignes, this.total, this.motif);
  final SecteurActivite secteur;
  final List<LigneActivite> lignes;
  final num? total;
  final String motif;

  Map<String, Object?> versJson() => {
        'code': secteur.code,
        'libelle': secteur.libelle,
        'mode': secteur.mode,
        'total': total,
        if (motif.isNotEmpty) 'motif': motif,
        'lignes': [for (final l in lignes) l.versJson()],
      };
}

/// Un acte (ou une ligne facturée) que rien ne rattache : sa clé, son libellé, le nombre de fois où il a été facturé sur la période.
class NonRattacheActivite {
  const NonRattacheActivite(this.code, this.libelle, this.nombre);
  final String code;
  final String libelle;
  final num nombre;

  Map<String, Object?> versJson() => {'code': code, 'libelle': libelle, 'nombre': nombre};
}

/// Un refus nommé (période illisible).
class RefusActivite {
  const RefusActivite(this.code, this.motif, this.geste);
  final String code;
  final String motif;
  final String geste;
}

class RapportActiviteSecteurs {
  RapportActiviteSecteurs({
    required this.du,
    required this.au,
    this.secteurs = const [],
    this.nonRattaches = const [],
    this.horsRattachement = const [],
    this.remarques = const [],
    this.refus,
  });
  final String du;
  final String au;
  final List<SecteurRapport> secteurs;

  /// Les actes du catalogue (non archivés) que rien ne rattache à un secteur.
  final List<NonRattacheActivite> nonRattaches;

  /// Les lignes facturées sur la période que ni un acte du catalogue ni une catégorie ne rattache (consommables, libellés libres…).
  final List<NonRattacheActivite> horsRattachement;

  /// Ce que le lecteur doit savoir : double compte de l'accueil, montant de la pharmacie, doublons et entrées illisibles du réglage.
  final List<String> remarques;
  final RefusActivite? refus;

  bool get ok => refus == null;

  Map<String, Object?> versJson() => {
        'du': du,
        'au': au,
        if (refus != null) 'refus': refus!.code,
        'secteurs': [for (final s in secteurs) s.versJson()],
        'nonRattaches': [for (final n in nonRattaches) n.versJson()],
        'horsRattachement': [for (final n in horsRattachement) n.versJson()],
        'remarques': remarques,
      };
}

final RegExp _jour = RegExp(r'^\d{4}-\d{2}-\d{2}$');

String _t(Object? v) => v == null ? '' : '$v'.trim();

/// La clé de comparaison d'un libellé : sans accents ni casse, apostrophes et espaces unifiés.
String _cleLibelle(Object? s) => normaliser(s).replaceAll(RegExp('[’‘`´]'), '\'').replaceAll(RegExp(r'\s+'), ' ').trim();

/// Le jour [j] est-il dans la période ? Une borne vide est ouverte.
bool _dansPeriode(String j, String du, String au) => (du.isEmpty || j.compareTo(du) >= 0) && (au.isEmpty || j.compareTo(au) <= 0);

bool _vivante(Map<String, Object?> f) {
  final s = _t(f['statut']);
  return s != 'archive' && s != 'annulee' && s != 'annule' && f['annulee'] != true;
}

/// LE RAPPORT D'ACTIVITÉ PAR SECTEUR de la période [du]–[au] (AAAA-MM-JJ, bornes incluses).
///
/// [catalogue] : le catalogue des prestations et tarifs (`tarifs` : `code`, `libelle`, `famille`, `statut`, `codesAlias`, `variantesGrille`, `codeGrille`).
/// [factures] : les pièces (`date`, `statut`, `proforma`, `annulee`, `lignes` : `acteCode`, `designation`, `categorie`, `nature`, `quantite`, `montant`) ; une pro-forma,
/// une pièce archivée ou annulée ne compte pas. [consultations] : le registre des consultations (`date`, `statut`) ; `null` = registre non lu (le secteur « consultations »
/// est alors non calculable).
RapportActiviteSecteurs actRapportSecteurs({
  required Object? secteursTexte,
  required Object? rattachementsTexte,
  required Iterable<Map<String, Object?>> catalogue,
  required Iterable<Map<String, Object?>> factures,
  Iterable<Map<String, Object?>>? consultations,
  required String du,
  required String au,
}) {
  // Une borne VIDE est ouverte (« Toute la période ») ; une borne posée doit se lire, et la fin ne précède pas le début.
  if ((du.isNotEmpty && !_jour.hasMatch(du)) || (au.isNotEmpty && !_jour.hasMatch(au)) || (du.isNotEmpty && au.isNotEmpty && du.compareTo(au) > 0)) {
    return RapportActiviteSecteurs(
        du: du,
        au: au,
        refus: const RefusActivite('PERIODE_INVALIDE', 'La période est illisible ou sa fin précède son début.', 'Choisir une période (le mois par défaut) ou deux dates dans l’ordre.'));
  }
  final remarques = <String>[];
  final illisibles = <String>[];
  final secteurs = actLireSecteurs(secteursTexte, illisibles: illisibles);
  final tous = actLireRattachements(rattachementsTexte, illisibles: illisibles);
  for (final e in illisibles) {
    remarques.add('Entrée du réglage illisible, ignorée : « $e ».');
  }
  final parCodeSecteur = {for (final s in secteurs) s.code: s};

  // Le catalogue : par code (la première fiche non archivée fait foi), par libellé, et le parent de chaque code de grille, alias ou variante.
  final fiches = <String, Map<String, Object?>>{};
  final parLibelle = <String, String>{};
  final parent = <String, String>{};
  for (final f in catalogue) {
    if (_t(f['statut']) == 'archive') continue;
    final code = _t(f['code']);
    if (code.isEmpty || fiches.containsKey(code)) continue;
    fiches[code] = f;
    parLibelle.putIfAbsent(_cleLibelle(f['libelle']), () => code);
  }
  for (final f in fiches.values) {
    final code = _t(f['code']);
    for (final x in [...(f['codesAlias'] as List? ?? const []), ...(f['variantesGrille'] as List? ?? const []), f['codeGrille']]) {
      final c = _t(x);
      if (c.isNotEmpty && c != code) parent.putIfAbsent(c, () => code);
    }
  }

  // Les rattachements : la première entrée d'une clé fait foi ; un doublon et un secteur inconnu se disent.
  final rattache = <String, RattachementActivite>{};
  for (final r in tous) {
    final deja = rattache[r.cle];
    final nom = fiches[r.cle] != null ? '« ${r.libelleGrille.isEmpty ? _t(fiches[r.cle]!['libelle']) : r.libelleGrille} » (${r.cle})' : '« ${r.cle} »';
    if (deja != null) {
      remarques.add('$nom est rattaché deux fois : compté une seule fois, au secteur « ${parCodeSecteur[deja.secteur]?.libelle ?? deja.secteur} ».');
      continue;
    }
    if (!parCodeSecteur.containsKey(r.secteur)) {
      remarques.add('$nom est rattaché au secteur « ${r.secteur} », absent de la liste des secteurs : il n’est pas compté.');
      continue;
    }
    rattache[r.cle] = r;
  }

  // La clé qui rattache une fiche du catalogue : son code, puis l'acte dont elle est un alias ou une variante, puis sa famille.
  RattachementActivite? rattacheFiche(String code) {
    final direct = rattache[code];
    if (direct != null) return direct;
    final p = parent[code];
    if (p != null && rattache[p] != null) return rattache[p];
    final f = fiches[code];
    final fam = f == null ? '' : _t(f['famille']);
    return fam.isEmpty ? null : rattache['$actPrefixeFamille$fam'];
  }

  // Les lignes de chaque secteur, dans l'ordre des rattachements ; un même libellé ne fait qu'une ligne.
  final lignes = <String, List<LigneActivite>>{for (final s in secteurs) s.code: []};
  final ligneDe = <String, LigneActivite>{};
  for (final r in rattache.values) {
    final s = parCodeSecteur[r.secteur]!;
    if (s.mode == actModeConsultations) {
      remarques.add('« ${r.cle} » est rattaché au secteur « ${s.libelle} », qui compte les consultations : le rattachement n’y change rien.');
      continue;
    }
    final f = fiches[r.cle];
    final String libelle;
    if (r.libelleGrille.isNotEmpty) {
      libelle = r.libelleGrille;
    } else if (f != null) {
      libelle = _t(f['libelle']);
    } else if (r.cle.startsWith(actPrefixeFamille)) {
      libelle = 'Famille ${r.cle.substring(actPrefixeFamille.length)}';
    } else if (r.cle.startsWith(actPrefixeCategorie)) {
      libelle = 'Catégorie ${r.cle.substring(actPrefixeCategorie.length)}';
    } else {
      libelle = '${r.cle} (absent du catalogue)';
    }
    final cleLigne = s.mode == actModeRecettes ? '${s.code}|' : '${s.code}|${_cleLibelle(libelle)}';
    var l = ligneDe[cleLigne];
    if (l == null) {
      l = LigneActivite(s.mode == actModeRecettes ? 'Total des recettes' : libelle, [], 0, '');
      ligneDe[cleLigne] = l;
      lignes[s.code]!.add(l);
    }
    if (f != null && !l.actes.contains(_t(f['libelle']))) l.actes.add(_t(f['libelle']));
    ligneDe['cle:${r.cle}'] = l;
  }

  // Les pièces de la période.
  final hors = <String, ({String libelle, num nombre})>{};
  for (final fa in factures) {
    if (!_vivante(fa) || fa['proforma'] == true) continue;
    final jour = _t(fa['date']);
    if (jour.length < 10) continue;
    if (!_dansPeriode(jour.substring(0, 10), du, au)) continue;
    for (final x in (fa['lignes'] as List? ?? const [])) {
      if (x is! Map) continue;
      final ligne = x.cast<String, Object?>();
      if (ligne['annulee'] == true || _t(ligne['statut']) == 'archive') continue;
      // 1. L'acte de la ligne : son code, sinon son libellé (entier, puis sans son dernier complément « — … », et ainsi de suite).
      var code = _t(ligne['acteCode']).isNotEmpty ? _t(ligne['acteCode']) : _t(ligne['code']);
      if (code.isEmpty) {
        var d = _t(ligne['designation']);
        while (code.isEmpty && d.isNotEmpty) {
          code = parLibelle[_cleLibelle(d)] ?? '';
          final i = d.lastIndexOf('—');
          d = i < 0 ? '' : d.substring(0, i).trim();
        }
      }
      RattachementActivite? r = code.isEmpty ? null : rattacheFiche(code);
      // 2. Sinon, sa catégorie ou sa nature.
      for (final c in [ligne['categorie'], ligne['nature']]) {
        if (r != null) break;
        final cc = _t(c);
        if (cc.isNotEmpty) r = rattache['$actPrefixeCategorie$cc'];
      }
      final ld = r == null ? null : ligneDe['cle:${r.cle}'];
      if (r == null || ld == null) {
        // Rien ne la rattache (ou elle l'est au secteur des consultations) : signalée, jamais comptée ailleurs.
        final cle = code.isNotEmpty ? code : _cleLibelle(ligne['designation']);
        final lib = code.isNotEmpty && fiches[code] != null ? _t(fiches[code]!['libelle']) : _t(ligne['designation']);
        final q = ligne['quantite'];
        final n = q is num && q > 0 ? q : 1;
        final avant = hors[cle];
        hors[cle] = (libelle: avant?.libelle ?? (lib.isEmpty ? 'Ligne sans libellé' : lib), nombre: (avant?.nombre ?? 0) + n);
        continue;
      }
      final s = parCodeSecteur[r.secteur]!;
      if (ld.valeur == null) continue;
      if (s.mode == actModeRecettes) {
        final m = ligne['montant'];
        if (m is num && m.isFinite) {
          ld.valeur = ld.valeur! + m;
        } else {
          ld.valeur = null;
          ld.motif = 'une ligne sans montant lisible';
        }
      } else {
        final q = ligne['quantite'];
        if (q == null) {
          ld.valeur = ld.valeur! + 1;
        } else if (q is num && q.isFinite && q > 0) {
          ld.valeur = ld.valeur! + q;
        } else {
          ld.valeur = null;
          ld.motif = 'une ligne à la quantité illisible';
        }
      }
    }
  }

  // Les secteurs, leur total.
  final rapport = <SecteurRapport>[];
  for (final s in secteurs) {
    if (s.mode == actModeConsultations) {
      remarques.add('« ${s.libelle} » : le nombre total des consultations, toutes spécialités confondues ; ces consultations sont aussi comptées dans leur secteur, '
          'les totaux ne s’additionnent donc pas.');
      if (consultations == null) {
        rapport.add(SecteurRapport(s, [LigneActivite('Nombre total des consultations', const [], null, 'registre des consultations non lu')], null,
            'registre des consultations non lu'));
        continue;
      }
      var n = 0;
      var illisible = 0;
      for (final c in consultations) {
        if (!_vivante(c)) continue;
        final d = _t(c['date']);
        if (d.length < 10 || !_jour.hasMatch(d.substring(0, 10))) {
          illisible++;
          continue;
        }
        if (_dansPeriode(d.substring(0, 10), du, au)) n++;
      }
      if (illisible > 0) {
        rapport.add(SecteurRapport(s, [LigneActivite('Nombre total des consultations', const [], null, '$illisible consultation(s) sans date lisible')], null,
            '$illisible consultation(s) sans date lisible'));
      } else {
        rapport.add(SecteurRapport(s, [LigneActivite('Nombre total des consultations', const [], n, '')], n, ''));
      }
      continue;
    }
    final ls = lignes[s.code]!;
    if (s.mode == actModeRecettes) {
      remarques.add('« ${s.libelle} » : un montant (total facturé des lignes rattachées sur la période), pas un nombre d’actes.');
    }
    if (ls.isEmpty) {
      rapport.add(SecteurRapport(s, ls, null, s.mode == actModeRecettes ? 'aucune catégorie rattachée' : 'aucun acte rattaché'));
      continue;
    }
    final nc = ls.where((l) => l.valeur == null).toList();
    if (nc.isNotEmpty) {
      rapport.add(SecteurRapport(s, ls, null, '${nc.length} ligne(s) non calculable(s)'));
      continue;
    }
    rapport.add(SecteurRapport(s, ls, ls.fold<num>(0, (a, l) => a + l.valeur!), ''));
  }

  // Les actes du catalogue que rien ne rattache.
  final nonRattaches = <NonRattacheActivite>[
    for (final e in fiches.entries)
      if (rattacheFiche(e.key) == null) NonRattacheActivite(e.key, _t(e.value['libelle']), hors[e.key]?.nombre ?? 0)
  ];
  final horsRattachement = <NonRattacheActivite>[
    // Un acte du catalogue facturé sans rattachement est déjà dit dans [nonRattaches] (avec son nombre) : il n'est pas répété ici.
    for (final e in hors.entries)
      if (!fiches.containsKey(e.key)) NonRattacheActivite(parent.containsKey(e.key) ? e.key : '', e.value.libelle, e.value.nombre)
  ]..sort((a, b) => b.nombre.compareTo(a.nombre) != 0 ? b.nombre.compareTo(a.nombre) : a.libelle.compareTo(b.libelle));

  return RapportActiviteSecteurs(
      du: du, au: au, secteurs: rapport, nonRattaches: nonRattaches, horsRattachement: horsRattachement, remarques: remarques);
}

/// La valeur affichée d'une ligne ou d'un total : le nombre, le montant (secteur « recettes », mis en forme par [montant]), ou « non calculable ».
String actValeurAffichee(num? v, String mode, String Function(num) montant, String Function(num) nombre) =>
    v == null ? actNonCalculable : (mode == actModeRecettes ? montant(v) : nombre(v));
