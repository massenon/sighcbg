/// M11 — PAIE & PRIMES : le moteur de calcul et les règles chiffrées des neuf écrans (`prototype_html/assets/js/modules/m11-paie.js`).
///
/// La maquette tient UN SEUL point d'entrée de calcul (`calculer`) que consomment le tableau de bord, le calcul, les bulletins, les cotisations et
/// l'état ORTB : cohérence garantie, et c'est ce qu'on conserve. Les fonctions reçoivent les fiches EN ARGUMENT (la maquette lisait le magasin) et
/// sont rejouées sur des vecteurs tirés des ÉCRANS RÉELS pilotés dans Chrome (`test/vecteurs/paie.json`, engendré par
/// `prototype_html/build/vecteurs-paie.js`) — plusieurs fonctions, bruts et mois, dont mars et juin pour l'ORTB. Aucun taux, barème ni montant n'est
/// inventé : tout vient de `D.PARAM_PAIE` et `D.NS132` de la maquette (constantes vérifiées contre elle par le test).
library;

import '../organisation/services_clinique.dart' show ServicesClinique;
import '../format/format_fr.dart';
import '../format/js.dart';
import '../comptabilite/cpa_referentiels.dart' show cpaCompteLibelle, cpaJournalLibelle;
import '../configuration/cfb_regles.dart' show CfbFermetures;
import '../rh/rhb_regles.dart' show RhbPrimeDef, rhbNs131Reference, rhbNs132Reference, rhbPrimesOrigine, rhbTypePlanning, vacationCompteRh, vacationEnAttenteRh, vacationsEnAttentePhrase;
import '../referentiels/versions_datees.dart' show isoJour, versionEnVigueur;
import '../rh/planning_rh.dart' show regimeRhALaDate;
import '../rh/rha_regles.dart' show rhaLibellesEnAttente;
import '../rh/remuneration.dart' show LigneRemuneration, salairePourPaie;
import '../comptabilite/aib_taux.dart' show aibControlerTaux, aibLireTaux;
import '../comptabilite/cpd_bareme_aib.dart' show cpdCompteAibRetenu;
import '../rh/anciennete.dart' show ancienneteAnnees;
import '../configuration/cfg_regles_versionnees.dart' show plafondAvanceMoisGraine;
import '../rh/double_paiement_prime.dart' show chevauchementsPrimeLignesRh, doublePaiementLigneRh;
import '../rh/regime_individuel.dart' show honoraireRegimeMoisRh;
import '../numerotation/numerotation.dart';
import 'pai_baremes.dart';
import '../parametres/enumerations.dart';

typedef PaiFiche = Map<String, Object?>;

// --- les paramètres de la paie (`D.PARAM_PAIE`) — CDCT §10.10 ------------------------------------------------------------------------------
// La CNSS, le VPS et le barème de l'ITS ne sont plus des constantes : ce sont des paramètres DATÉS (`pai_baremes.dart`, [PaiTauxPaie]), lus à la date du
// bulletin. Leurs semences (3,6 %, 16,4 %, 4 %, barème de la maquette) sont le défaut des définitions : aucun bulletin ne change.

/// Une redevance ORTB annuelle : DEUX redevances qui SE CUMULENT (Direction, 20/08/2026).
class PaiRedevance {
  const PaiRedevance(
      {required this.id,
      required this.code,
      required this.categorie,
      required this.libelle,
      required this.montant,
      required this.mois,
      required this.moisLabel,
      required this.seuilMin,
      required this.seuilMax,
      required this.assiette});
  final String id, code, categorie, libelle, moisLabel, assiette;
  final num montant;

  /// Mois de prélèvement, de 0 (janvier) à 11.
  final int mois;
  final num? seuilMin, seuilMax;

  /// Une redevance relue d'une fiche du magasin (ligne de `redevances` de la fiche `ORTB-PARAMETRES`, ou ligne stockée d'un bulletin : `montantAnnuel`
  /// y tient lieu de `montant`). Un champ absent retombe sur la redevance de MÊME identifiant de la semence, sinon sur une valeur vide, jamais inventée.
  factory PaiRedevance.depuisFiche(Map<String, Object?> r) {
    final s = paiRedevances.where((x) => x.id == r['id']).firstOrNull;
    num? n(Object? v) => v == null || v == '' ? null : nombreOuZero(v);
    return PaiRedevance(
        id: '${r['id'] ?? s?.id ?? ''}',
        code: '${r['code'] ?? s?.code ?? ''}',
        categorie: '${r['categorie'] ?? s?.categorie ?? ''}',
        libelle: '${r['libelle'] ?? s?.libelle ?? ''}',
        montant: n(r['montant']) ?? n(r['montantAnnuel']) ?? s?.montant ?? 0,
        mois: (n(r['mois']) ?? s?.mois ?? 0).toInt(),
        moisLabel: '${r['moisLabel'] ?? s?.moisLabel ?? ''}',
        seuilMin: r.containsKey('seuilMin') ? n(r['seuilMin']) : s?.seuilMin,
        seuilMax: r.containsKey('seuilMax') ? n(r['seuilMax']) : s?.seuilMax,
        assiette: '${r['assiette'] ?? s?.assiette ?? ''}');
  }

  /// La redevance sur la forme de la fiche `ORTB-PARAMETRES` (`D.PARAM_PAIE.ortb.redevances[]`).
  Map<String, Object?> get fiche => {
        'id': id,
        'code': code,
        'categorie': categorie,
        'libelle': libelle,
        'montant': montant,
        'mois': mois,
        'moisLabel': moisLabel,
        'seuilMin': seuilMin,
        'seuilMax': seuilMax,
        'assiette': assiette,
      };
}

/// Radio : 1 000 F pour TOUS les salariés, en mars. Télé : 3 000 F au-delà de 60 000 F de brut, en juin, EN SUS.
const List<PaiRedevance> paiRedevances = [
  PaiRedevance(
      id: 'radio',
      code: 'ORTB-RADIO',
      categorie: 'Radio',
      libelle: 'Redevance ORTB / Radio',
      montant: 1000,
      mois: 2,
      moisLabel: 'mars',
      seuilMin: null,
      seuilMax: null,
      assiette: 'Tous les salariés, sans exception'),
  PaiRedevance(
      id: 'tele',
      code: 'ORTB-TELE',
      categorie: 'Télé',
      libelle: 'Redevance ORTB / Télé',
      montant: 3000,
      mois: 5,
      moisLabel: 'juin',
      seuilMin: 60001,
      seuilMax: null,
      assiette: 'Salaire brut supérieur à 60 000 FCFA'),
];
const num paiSeuilTele = 60000;
const num paiCumulMaximum = 4000;

/// La fiche de paramètres ORTB du magasin : `type: 'parametres'`, `code: 'ORTB-PARAMETRES'` dans `obligationsFiscales` (versions antérieures dans
/// `historiqueObligations`).
const String paiCodeParametresOrtb = 'ORTB-PARAMETRES';

/// LES PARAMÈTRES ORTB SONT UNE DONNÉE DE RÉFÉRENCE DATÉE (Direction, 06/11/2026). Les constantes ci-dessus ([paiRedevances], [paiSeuilTele],
/// [paiCumulMaximum]) sont la SEMENCE ; le magasin porte la version en vigueur (fiche `ORTB-PARAMETRES`) et son historique, et c'est la version
/// EN VIGUEUR À LA DATE DU BULLETIN qui calcule la retenue : un seuil relevé en août ne touche pas le bulletin de juin, qui garde ses lignes.
class PaiParametresOrtb {
  const PaiParametresOrtb({required this.seuilTele, required this.redevances, required this.cumulMaximum, this.dateEffet});

  /// `D.PARAM_PAIE.ortb` : radio 1 000 F pour tous en mars, télé 3 000 F au-delà de 60 000 F en juin, EN SUS (cumul 4 000 F).
  static const semence = PaiParametresOrtb(seuilTele: paiSeuilTele, redevances: paiRedevances, cumulMaximum: paiCumulMaximum);

  /// La fiche `ORTB-PARAMETRES` (courante ou copie d'historique) relue ; `null` : la semence.
  factory PaiParametresOrtb.depuisFiche(Map<String, Object?>? f) {
    if (f == null) return semence;
    final reds = f['redevances'];
    final liste = reds is List ? [for (final r in reds.whereType<Map>()) PaiRedevance.depuisFiche(r.cast<String, Object?>())] : paiRedevances;
    return PaiParametresOrtb(
        seuilTele: f['seuilTele'] == null ? paiSeuilTele : nombreOuZero(f['seuilTele']),
        redevances: liste,
        cumulMaximum: f['cumulMaximum'] == null ? liste.fold<num>(0, (a, r) => a + r.montant) : nombreOuZero(f['cumulMaximum']),
        dateEffet: f['dateEffet'] == null ? null : isoJour(f['dateEffet']));
  }

  /// Les paramètres en vigueur à une date, lus dans les listes du magasin ([paiFicheOrtbALaDate]) ; sans fiche : la semence.
  factory PaiParametresOrtb.aLaDate(DateTime date, {required Iterable<PaiFiche> obligations, required Iterable<PaiFiche> historique}) =>
      PaiParametresOrtb.depuisFiche(paiFicheOrtbALaDate(obligations, historique, isoJour(date)));

  final num seuilTele, cumulMaximum;
  final List<PaiRedevance> redevances;

  /// La date d'effet de la version (ISO) ; `null` : la version d'origine.
  final String? dateEffet;

  PaiRedevance? get radio => redevances.where((r) => r.id == 'radio').firstOrNull;
  PaiRedevance? get tele => redevances.where((r) => r.id == 'tele').firstOrNull;

  /// Les champs de la fiche `ORTB-PARAMETRES` que portent ces paramètres (sans id, statut ni champs de version).
  Map<String, Object?> get fiche => {
        'seuilTele': seuilTele,
        'redevances': [for (final r in redevances) r.fiche],
        'cumulMaximum': cumulMaximum,
        'dateEffet': dateEffet,
      };
}

/// `D.ortbALaDate(date)` sur les listes du magasin : la fiche `ORTB-PARAMETRES` active si sa date d'effet est nulle ou passée, sinon la copie
/// d'historique qui couvre la date ; `null` quand le magasin n'en porte aucune (repli : la semence, chez l'appelant).
Map<String, Object?>? paiFicheOrtbALaDate(Iterable<PaiFiche> obligations, Iterable<PaiFiche> historique, String dateIso) {
  bool estParametres(PaiFiche f) => f['type'] == 'parametres' && f['code'] == paiCodeParametresOrtb && f['statut'] != 'archive';
  final courante = obligations.where(estParametres).firstOrNull;
  return versionEnVigueur(courante, historique.where(estParametres), dateIso);
}

/// Une prime de la note de service des primes/07/DM/DA/CBG/2026 : `fixe` = forfait mensuel, `occurrence` = selon le nombre de gardes / permanences.
class PaiPrime {
  const PaiPrime(this.id, this.libelle, this.mode, this.montants);
  final String id, libelle, mode;
  final Map<String, num> montants;
}

/// `D.NS132.primes` : le barème d'origine de la note (repli quand la grille n'est pas au magasin ; l'ORDRE des primes est celui du bulletin). UNE SEULE GRAINE
/// (lot 1 de l'inventaire des valeurs en dur) : la liste se LIT dans `rhbPrimesOrigine` (rh), la graine de la collection `grillePrimes` ; elle n'est plus
/// recopiée ici, une seconde copie aurait divergé à la première correction de la note.
final List<PaiPrime> paiPrimesNs132 = List.unmodifiable([for (final p in rhbPrimesOrigine) PaiPrime(p.id, p.label, p.mode, p.montants)]);

/// `D.FONCTIONS` (id → libellé) : les colonnes de la grille des primes et les fonctions du personnel.
Map<String, String> get paiFonctions => enumFonctionsPaie.libelles;

/// `fonctionLabel(id)` : le libellé, ou l'identifiant lui-même s'il est inconnu.
String paiFonctionLibelle(Object? id) => paiFonctions['$id'] ?? '${id ?? ''}';

/// `D.SERVICES`.
List<String> get paiServices => ServicesClinique.libelles();

/// `C.MOIS` (minuscules, comme la maquette) et sa forme capitalisée « Octobre ».
const List<String> paiMois = [
  'janvier',
  'février',
  'mars',
  'avril',
  'mai',
  'juin',
  'juillet',
  'août',
  'septembre',
  'octobre',
  'novembre',
  'décembre'
];
String paiMoisCap(int mois) => paiMois[mois][0].toUpperCase() + paiMois[mois].substring(1);

/// « Octobre 2026 » : le libellé de période des évaluations NS 131, des bulletins et des déclarations d'heures.
String paiPeriodeLibelle(int annee, int mois) => '${paiMoisCap(mois)} $annee';

// --- aides ---------------------------------------------------------------------------------------------------------------------------------
double _n(Object? v) => nombreOuZero(v);
bool _actif(PaiFiche f) => f['statut'] != 'archive';
bool _vrai(Object? v) => v != null && v != '' && v != 0 && v != false;
String _p2(int n) => n.toString().padLeft(2, '0');
double _somme(Iterable<PaiFiche> l, String k) => l.fold(0.0, (a, x) => a + _n(x[k]));

final _dateSeule = RegExp(r'^\d{4}-\d{2}-\d{2}$');

/// `C.toDate` : `YYYY-MM-DD` seul = minuit UTC (la sémantique de `new Date(texte)`).
DateTime paiDate(Object? v) {
  if (v is DateTime) return v;
  final t = '${v ?? ''}';
  if (_dateSeule.hasMatch(t)) return DateTime.parse('${t}T00:00:00Z');
  return DateTime.tryParse(t) ?? DateTime.fromMillisecondsSinceEpoch(0);
}

/// L'ancienneté en années entières à [aujourdhui] (la date de référence, jamais l'horloge) : UNE formule (`ancienneteEntre`, 24/11/2026), qui remplace les années de 365,25 jours.
int paiAnciennete(PaiFiche employe, DateTime aujourdhui) => ancienneteAnnees(employe['dateEmbauche'], aujourdhui);

/// `calculITS(base)` : barème progressif par tranches, arrondi au franc. `+ 1` sauf pour la première tranche (qui commence à 0). [bareme] : la version EN
/// VIGUEUR à la date du bulletin ([PaiTauxPaie.baremeIts]) ; absent, le barème semé (ce que la maquette fait sans magasin).
int paiCalculIts(num base, [List<PaiTranche>? bareme]) => paiCalculItsSur(base, bareme ?? PaiTauxPaie.semence.baremeIts);

// --- la redevance ORTB ---------------------------------------------------------------------------------------------------------------------
/// Une ligne de redevance applicable à un brut : [montant] n'est porté que sur le bulletin du mois de prélèvement ([du]), [montantAnnuel] toujours.
class PaiLigneOrtb {
  const PaiLigneOrtb(this.def, this.montant, this.du);
  final PaiRedevance def;
  final num montant;
  final bool du;
  String get id => def.id;
  String get categorie => def.categorie;
  String get libelle => def.libelle;
  String get moisLabel => def.moisLabel;
  int get mois => def.mois;
  num get montantAnnuel => def.montant;
}

class PaiOrtb {
  const PaiOrtb(this.lignes);
  final List<PaiLigneOrtb> lignes;
  PaiLigneOrtb? get radio => lignes.where((l) => l.id == 'radio').firstOrNull;
  PaiLigneOrtb? get tele => lignes.where((l) => l.id == 'tele').firstOrNull;
  PaiLigneOrtb? parCategorie(String id) => lignes.where((l) => l.id == id).firstOrNull;
  num get montant => lignes.fold<num>(0, (a, l) => a + l.montant);
  num get montantAnnuel => lignes.fold<num>(0, (a, l) => a + l.montantAnnuel);
  bool get du => montant > 0;
  String get resume => lignes.map((l) => '${l.categorie} ${money(l.montantAnnuel, avecDevise: false)} en ${l.moisLabel}').join(' · ');
}

/// `calculOrtb(brut, mois, date)` : UNE LIGNE PAR CATÉGORIE APPLICABLE, chacune ne portant son montant que sur le bulletin de SON mois — la compter
/// chaque mois majorerait les retenues de onze douzièmes. Les deux redevances se CUMULENT : filtrer pour n'en garder qu'une dispenserait de la radio
/// les salaires élevés. Le seuil se lit sur le BRUT (avant sanction). [parametres] : la version EN VIGUEUR À LA DATE DU BULLETIN
/// ([PaiParametresOrtb.aLaDate], ou [paiCalculOrtbALaDate]) ; par défaut la semence, ce que la maquette fait sans magasin.
PaiOrtb paiCalculOrtb(num brut, int mois, {PaiParametresOrtb parametres = PaiParametresOrtb.semence}) => PaiOrtb([
      for (final r in parametres.redevances)
        if ((r.seuilMin == null || brut >= r.seuilMin!) && (r.seuilMax == null || brut <= r.seuilMax!)) PaiLigneOrtb(r, mois == r.mois ? r.montant : 0, mois == r.mois)
    ]);

/// `calculOrtb(brut, mois, date)` de `m11-paie.js` : les paramètres sont ceux en vigueur à [date] (le premier jour de la période de paie) dans les
/// listes du magasin (`obligationsFiscales`, `historiqueObligations`) ; sans fiche, la semence.
PaiOrtb paiCalculOrtbALaDate(num brut, int mois, DateTime date, {required Iterable<PaiFiche> obligations, required Iterable<PaiFiche> historique}) =>
    paiCalculOrtb(brut, mois, parametres: PaiParametresOrtb.aLaDate(date, obligations: obligations, historique: historique));

/// Une ligne de retenue ORTB d'un bulletin (`lignesOrtb`) : une catégorie non prélevée ce mois-ci reste affichée (tiret) — le bulletin dit de quoi
/// l'agent est redevable, pas seulement ce qu'il paie ce mois.
class PaiLigneRetenueOrtb {
  const PaiLigneRetenueOrtb(this.libelle, this.base, this.montant);
  final String libelle, base, montant;
}

List<PaiLigneRetenueOrtb> paiLignesOrtb(PaiOrtb? d) {
  if (d == null || d.lignes.isEmpty) return [PaiLigneRetenueOrtb('Redevance ORTB', 'Non applicable', money(0, avecDevise: false))];
  return [
    for (final l in d.lignes)
      PaiLigneRetenueOrtb(l.libelle, l.du ? 'Annuelle, prélevée ce mois' : 'Annuelle, prélevée en ${l.moisLabel}', l.du ? money(l.montant, avecDevise: false) : '—')
  ];
}

/// Le détail ORTB tel que le bulletin STOCKÉ le porte (`detailOrtb` : lignes, id, libellé, mois, montants) — relu en [PaiOrtb]. Un bulletin
/// déjà calculé n'est JAMAIS recalculé : ses lignes sont relues telles qu'écrites (libellé, mois, montant annuel de SA version des paramètres),
/// et non reconstruites depuis les paramètres du jour.
PaiOrtb? paiOrtbDeFiche(Object? detail) {
  if (detail is! Map) return null;
  final lignes = detail['lignes'];
  if (lignes is! List) return null;
  return PaiOrtb([
    for (final l in lignes.whereType<Map>())
      if (l['id'] != null) PaiLigneOrtb(PaiRedevance.depuisFiche(l.cast<String, Object?>()), _n(l['montant']), l['du'] == true)
  ]);
}

/// Le détail ORTB d'un calcul, tel qu'il s'ÉCRIT dans le bulletin stocké.
Map<String, Object?> paiOrtbVersFiche(PaiOrtb d) {
  Map<String, Object?> ligne(PaiLigneOrtb l) => {
        'id': l.id,
        'code': l.def.code,
        'categorie': l.categorie,
        'libelle': l.libelle,
        'assiette': l.def.assiette,
        'moisLabel': l.moisLabel,
        'mois': l.mois,
        'montantAnnuel': l.montantAnnuel,
        'montant': l.montant,
        'du': l.du,
      };
  return {
      'lignes': [for (final l in d.lignes) ligne(l)],
      'parCategorie': {for (final l in d.lignes) l.id: ligne(l)},
      'montant': d.montant,
      'montantAnnuel': d.montantAnnuel,
      'du': d.du,
      'resume': d.resume,
    };
}

// --- la grille des primes NS 132, lue À LA DATE ---------------------------------------------------------------------------------------------
/// `D.NS132.montantOrigine(primeId, fonctionId)` : le barème d'origine de la note, indépendant du magasin.
num paiMontantOrigine(String primeId, String fonction) {
  final p = paiPrimesNs132.where((x) => x.id == primeId).firstOrNull;
  final m = p?.montants[fonction];
  return (m == null || m == 0) ? 0 : m;
}

num _montantDe(Object? montants, String fonction) {
  if (montants is! Map) return 0;
  final v = montants[fonction];
  return _vrai(v) ? (v as num) : 0;
}

/// `D.NS132.montant(primeId, fonctionId, date)` : la grille vit au magasin (`grillePrimes`), chaque prime porte sa date d'effet ; pour une date
/// ANTÉRIEURE on remonte `historiquePrimes` jusqu'à la version en vigueur ce jour-là. Une prime relevée en octobre ne gonfle pas le bulletin de
/// juillet, déjà calculé et souvent payé. Sans fiche courante pour cette prime, c'est le barème d'origine qui répond.
num paiMontantPrime(String primeId, String fonction, String? date, List<PaiFiche> grille, List<PaiFiche> historique) {
  final courant = grille.where(_actif).where((x) => x['primeId'] == primeId).firstOrNull;
  if (courant == null) return paiMontantOrigine(primeId, fonction);
  if (!_vrai(date) || !_vrai(courant['dateEffet']) || date!.compareTo('${courant['dateEffet']}') >= 0) {
    return _montantDe(courant['montants'], fonction);
  }
  final versions = historique.where(_actif).where((x) => x['primeId'] == primeId).where((v) {
    final debut = !_vrai(v['dateEffet']) || date.compareTo('${v['dateEffet']}') >= 0;
    final fin = !_vrai(v['dateFin']) || date.compareTo('${v['dateFin']}') <= 0;
    return debut && fin;
  }).toList();
  // `sort` décroissant sur la date d'effet : l'Array.prototype.sort de JS est stable, l'indice d'origine départage.
  final tries = [for (final (i, v) in versions.indexed) (i, v)]..sort((a, b) {
      final c = '${b.$2['dateEffet']}'.compareTo('${a.$2['dateEffet']}');
      return c != 0 ? c : a.$1.compareTo(b.$1);
    });
  if (tries.isNotEmpty) return _montantDe(tries.first.$2['montants'], fonction);
  return paiMontantOrigine(primeId, fonction);
}

/// `C.referenceSuivante(prefixe, largeur, fiches)` : le plus grand rang déjà écrit pour ce préfixe — fiches archivées COMPRISES —, plus un. La série suit
/// le registre, jamais un compteur de page (E680 : `C.nextRef` redonnait « HS-0001 » à la première déclaration, déjà portée par une fiche du jeu).
String paiReferenceSuivante(String prefixe, int largeur, Iterable<PaiFiche> fiches) {
  var max = 0;
  for (final f in fiches) {
    final r = '${f['reference'] ?? ''}';
    if (r.startsWith(prefixe)) {
      final m = RegExp(r'^\s*[-+]?\d+').stringMatch(r.substring(prefixe.length));
      final k = m == null ? 0 : (int.tryParse(m.trim()) ?? 0);
      if (k > max) max = k;
    }
  }
  return '$prefixe${(max + 1).toString().padLeft(largeur, '0')}';
}

// --- le moteur de calcul de la paie ----------------------------------------------------------------------------------------------------------
/// Ce que le moteur lit au magasin : planning validé, évaluations NS 131, avances, participations imputées sur salaire, grille des primes et son historique,
/// heures supplémentaires (seules les VALIDÉES de la période entrent au brut, E691) et prêts (une échéance au seul mois de son échéance, E689).
class PaiEntrees {
  const PaiEntrees(
      {this.planning = const [],
      this.evaluations = const [],
      this.avances = const [],
      this.participations = const [],
      this.grille = const [],
      this.historique = const [],
      this.heuresSup = const [],
      this.prets = const [],
      this.primesNs132 = true,
      this.sanctionsNs131 = true,
      this.obligationsFiscales = const [],
      this.historiqueObligations = const [],
      this.regimesTravail = const [],
      this.regimesIndividuels,
      this.parametres = const [],
      this.lignesRemuneration = const []});
  final List<PaiFiche> planning, evaluations, avances, participations, grille, historique, heuresSup, prets;

  /// PLANNING INDIVIDUEL (16/11/2026) : les régimes de la catégorie (`regimesTravail`, actifs) et les versions de régime individuel (`regimesIndividuels`, actives).
  /// Avec elles, le bulletin porte l'HONORAIRE DU RÉGIME EFFECTIF de l'agent (`honoraireRegimeMoisRh`, une seule résolution : `regimeRhALaDate`). [regimesIndividuels]
  /// absent (`null`) : aucun honoraire de régime, la forme de la maquette (vecteurs de paie inchangés). Comme les lignes de la note de service des primes, l'honoraire suit la
  /// bascule [primesNs132] : la seule source d'honoraire de régime documentée est la prime d'incinération de cette note.
  final List<PaiFiche> regimesTravail;
  final List<PaiFiche>? regimesIndividuels;

  /// Les deux activités pilotées depuis Paramètres système (PRD P0-5), lues dans `modulesActifs` par [paiActivites] : OUVERTES par défaut (décision de
  /// la Direction du 06/11/2026). [primesNs132] fermée : aucune prime de la note de service des primes n'entre au brut (garde et permanence comprises, ce sont deux
  /// lignes de la note). [sanctionsNs131] fermée : la retenue de l'évaluation NS 131 vaut zéro. La prime d'ancienneté et les heures supplémentaires ne
  /// relèvent d'aucune des deux notes : elles restent.
  final bool primesNs132, sanctionsNs131;

  /// Les paramètres ORTB datés : la collection `obligationsFiscales` (fiche `ORTB-PARAMETRES`) et `historiqueObligations`. Vides : la semence.
  final List<PaiFiche> obligationsFiscales, historiqueObligations;

  /// LES TAUX ET LE BARÈME DATÉS (lot 1) : les versions de la collection `parametres` (CNSS, VPS, barème ITS, [PaiTauxPaie.aLaDate]), lues au premier jour
  /// de la période du bulletin. Vide : les valeurs semées, celles d'avant le lot.
  final List<PaiFiche> parametres;

  /// LOT 2 RH (Direction, 24/11/2026) : les LIGNES DE RÉMUNÉRATION (fiches de la collection `remunerations`). Le salaire de base du bulletin est celui de la ligne VALIDÉE en
  /// vigueur au premier jour de la période (jamais l'horloge) ; sans ligne validée, REPLI sur le salaire du dossier, signalé « non validé » ([PaiCalcul.salaireSource]).
  /// Vide : le comportement d'avant le lot (le salaire du dossier). POINT DE JONCTION : le lot 3 (persistance) branche `remunerations` dans `entreesPaie`.
  final List<PaiFiche> lignesRemuneration;
}

// --- les deux activités de la paie pilotées depuis Paramètres système (PRD P0-5) ------------------------------------------------------------
/// Une bascule d'activité : la fiche `modulesActifs` qu'elle écrit (code, libellé, module, écrans fermés). L'état ne se stocke NULLE PART ailleurs :
/// il se lit dans les fermetures en vigueur, sur l'écran [ecranPilote] (celui où l'activité se SAISIT). Une fermeture posée depuis « Activité des
/// modules » sur le même écran, ou la fermeture du module entier, ferme donc aussi la bascule : une seule source de vérité.
class PaiBascule {
  const PaiBascule({required this.code, required this.libelle, required this.module, required this.ecrans, required this.source, required this.effet});
  final String code, libelle, module;
  final List<String> ecrans;

  /// La note de service d'où vient le barème : l'écran la NOMME, parce qu'un barème dont on ignore l'origine ne se contrôle pas.
  final String source;

  /// Ce que la fermeture retire au bulletin, en une phrase (affichée sur la bascule et dans la confirmation).
  final String effet;

  String get ecranPilote => ecrans.first;
}

/// Primes NS 132 : l'écran des primes (grille par fonction). L'onglet « Primes » de la fiche employé suit la bascule.
const paiBasculeNs132 = PaiBascule(
    code: 'PAIE-NS132',
    libelle: 'Primes',
    module: 'M10',
    ecrans: ['m10-primes'],
    source: rhbNs132Reference,
    effet: 'Aucune prime de la note de service n’entre au bulletin : garde, permanence, aide bloc, bloc fixe, caisse, accueil, incinération et les autres.');

/// Évaluations et sanctions NS 131 : l'écran des évaluations (où la retenue se décide) et celui des sanctions (qui en découle).
const paiBasculeNs131 = PaiBascule(
    code: 'PAIE-NS131',
    libelle: 'Évaluations & sanctions',
    module: 'M10',
    ecrans: ['m10-evaluations', 'm10-sanctions'],
    source: rhbNs131Reference,
    effet: 'Aucune retenue d’évaluation ne remonte à la paie : la sanction du bulletin vaut zéro.');

const paiBascules = [paiBasculeNs132, paiBasculeNs131];

/// La bascule est-elle ouverte ? Lue dans les fermetures en vigueur, jamais dans un drapeau à part.
bool paiBasculeOuverte(CfbFermetures fermetures, PaiBascule b) => fermetures.ecranActif(b.ecranPilote, b.module);

/// Les deux drapeaux du moteur, lus dans la collection `modulesActifs` (une fiche archivée ne ferme rien, RG-14).
({bool primesNs132, bool sanctionsNs131}) paiActivites(Iterable<PaiFiche> modulesActifs) {
  final f = CfbFermetures.depuis(modulesActifs);
  return (primesNs132: paiBasculeOuverte(f, paiBasculeNs132), sanctionsNs131: paiBasculeOuverte(f, paiBasculeNs131));
}

/// La fiche `modulesActifs` propre à une bascule (non archivée), `null` tant qu'elle n'a jamais été actionnée.
PaiFiche? paiFicheBascule(Iterable<PaiFiche> modulesActifs, PaiBascule b) =>
    modulesActifs.where(_actif).where((f) => f['code'] == b.code).firstOrNull;

// --- les signataires de la paie, lus au personnel ------------------------------------------------------------------------------------------
/// Qui signe une pièce de paie : la qualité se reconnaît au POSTE du dossier du personnel (et à la fonction), jamais à un nom écrit dans le code. Un
/// établissement qui change de comptable n'a rien à reprogrammer.
enum PaiQualite { comptable, daf, direction, surveillant, directeurMedical, gestionnaireStock, pharmacien, laborantin }

String _min(Object? v) => '${v ?? ''}'.toLowerCase();

/// Le nom complet de l'agent qui porte la qualité [q], `null` si personne ne la porte (la pièce imprime alors une ligne de signature sans nom).
///
/// * comptable : fonction « comptable » dont le poste dit « comptable » (l'assistant de direction, rangé dans la même fonction, ne signe pas) ;
/// * DAF : le poste « administrati(f/on) » de la direction ;
/// * direction : le poste de directeur général, puis de directeur médical, puis tout poste de direction qui n'est ni administratif ni assistant ;
/// * surveillant : le poste « surveillant » ;
/// * directeur médical : le poste de directeur médical, et lui seul (la direction générale ne signe pas à sa place) ;
/// * gestionnaire de stock : le poste de gestionnaire (ou de magasinier) de stock ;
/// * pharmacien : le poste « pharmac… » ou de dispensation (la Caissière-Dispensatrice tient la pharmacie) ;
/// * laborantin : le poste « laborantin », « biologiste » ou de laboratoire.
String? paiSignataire(Iterable<PaiFiche> personnel, PaiQualite q) {
  final f = _ficheSignataire(personnel, q);
  if (f == null) return null;
  final nom = '${f['nomComplet'] ?? [f['nom'], f['prenom']].where((x) => x != null && '$x'.isNotEmpty).join(' ')}'.trim();
  return nom.isEmpty ? null : nom;
}

/// L'INTITULÉ du poste qui porte la qualité [q], lu à l'ORGANIGRAMME ([postes], collection `postes`) par la même lecture que [paiSignataire] (jamais un intitulé écrit dans le code) ;
/// `null` quand l'organigramme n'a aucun poste de cette qualité : l'appelant garde alors son libellé.
String? paiIntituleSignataire(Iterable<PaiFiche> postes, PaiQualite q) {
  final f = _ficheSignataire(postes, q);
  final t = '${f?['poste'] ?? ''}'.trim();
  return t.isEmpty ? null : t;
}

PaiFiche? _ficheSignataire(Iterable<PaiFiche> personnel, PaiQualite q) {
  final actifs = personnel.where(_actif).where((p) => '${p['statut'] ?? 'actif'}' != 'inactif').toList();
  bool poste(PaiFiche p, String m) => _min(p['poste']).contains(m);
  PaiFiche? premier(bool Function(PaiFiche) t) => actifs.where(t).firstOrNull;
  final PaiFiche? f = switch (q) {
    PaiQualite.comptable => premier((p) => _min(p['fonction']) == 'comptable' && poste(p, 'comptable') && !poste(p, 'assistant')) ??
        premier((p) => poste(p, 'comptable') && !poste(p, 'assistant') && !poste(p, 'aide')),
    PaiQualite.daf => premier((p) => poste(p, 'direct') && poste(p, 'administrati')),
    PaiQualite.direction => premier((p) => poste(p, 'direct') && poste(p, 'génér')) ??
        premier((p) => poste(p, 'direct') && poste(p, 'médical')) ??
        premier((p) => poste(p, 'direct') && !poste(p, 'administrati') && !poste(p, 'assistant')),
    PaiQualite.surveillant => premier((p) => poste(p, 'surveillant')),
    PaiQualite.directeurMedical => premier((p) => poste(p, 'direct') && poste(p, 'médical')),
    PaiQualite.gestionnaireStock => premier((p) => poste(p, 'stock') && (poste(p, 'gestionn') || poste(p, 'magasin'))),
    PaiQualite.pharmacien => premier((p) => poste(p, 'pharmac') || poste(p, 'dispensat')),
    PaiQualite.laborantin => premier((p) => poste(p, 'laborantin') || poste(p, 'biolog') || poste(p, 'laboratoire')),
  };
  return f;
}

/// Le signataire écrit pour une note ou une pièce : « NOM Prénom, Qualité » quand le dossier du personnel désigne un titulaire, sinon la qualité seule
/// ([role]) — jamais un nom écrit dans le code.
String paiSignataireLibelle(Iterable<PaiFiche> personnel, PaiQualite q, String role) {
  final nom = paiSignataire(personnel, q);
  return nom == null ? role : '$nom, $role';
}

/// L'exercice de la paie : celui de la collection `exercices` qui contient [aujourdhui] et n'est pas clos ; à défaut, l'année de l'horloge du poste.
int paiExercice(Iterable<PaiFiche> exercices, DateTime aujourdhui) {
  final jour = '${aujourdhui.year.toString().padLeft(4, '0')}-${_p2(aujourdhui.month)}-${_p2(aujourdhui.day)}';
  for (final x in exercices.where(_actif)) {
    final debut = '${x['debut'] ?? ''}', fin = '${x['fin'] ?? ''}';
    if (debut.isEmpty || fin.isEmpty || x['etat'] == 'clos') continue;
    if (jour.compareTo(debut) >= 0 && jour.compareTo(fin) <= 0) {
      final a = x['annee'];
      if (a is num) return a.toInt();
      final lu = int.tryParse('$a');
      if (lu != null) return lu;
    }
  }
  return aujourdhui.year;
}

class PaiLignePrime {
  const PaiLignePrime(this.id, this.libelle, this.unitaire, this.nombre, this.total);
  final String id, libelle;
  final num unitaire, total;
  final int nombre;
}

/// Le résultat de `calculer(employe, annee, mois)`. [coutEmployeur] (brut après sanction + CNSS patronale + VPS) et les retenues de l'AGENT
/// (CNSS ouvrière, ITS, ORTB, avances, participations) sont DEUX grandeurs qui ne s'additionnent jamais.
class PaiCalcul {
  PaiCalcul(
      {required this.employe,
      required this.periode,
      required this.annee,
      required this.mois,
      required this.gardes,
      required this.permanences,
      required this.salaireBase,
      required this.anciennete,
      required this.primeAnciennete,
      required this.lignesPrimes,
      required this.totalPrimes,
      required this.brut,
      required this.pctSanction,
      required this.sanction,
      required this.brutApresSanction,
      required this.cnssOuvriere,
      required this.cnssPatronale,
      required this.vps,
      required this.its,
      required this.ortb,
      required this.detailOrtb,
      required this.ortbRadio,
      required this.ortbTele,
      required this.avances,
      required this.avancesDetail,
      required this.participations,
      required this.participationsDetail,
      required this.totalRetenues,
      required this.net,
      required this.coutEmployeur,
      this.heuresSupMontant = 0,
      this.heuresSupNb = 0,
      this.heuresSupDetail = const [],
      this.prets = 0,
      this.pretsDetail = const [],
      this.honorairesExclus = const [],
      this.chevauchementsPrimes = const [],
      this.vacationsEnAttente = const [],
      this.tauxApplique,
      this.aib = 0,
      this.aibTaux = 0,
      this.salaireSource = 'dossier_non_valide',
      this.salaireLigneId});

  /// L'AIB RETENUE SUR LE SALAIRE (décision du 01/12/2026) : [aibTaux] % du brut après sanction, comprise dans [totalRetenues] ; 0 sans taux général réglé.
  final num aib, aibTaux;

  /// LOT 2 RH : d'où vient le salaire de base : `ligne_validee` (ligne de rémunération validée en vigueur à la période, [salaireLigneId]) ou `dossier_non_valide` (repli : aucune ligne
  /// validée, salaire du dossier, à dire sur le bulletin).
  final String salaireSource;
  final String? salaireLigneId;
  bool get salaireNonValide => salaireSource != 'ligne_validee';
  final PaiFiche employe;
  final String periode;
  final int annee, mois, gardes, permanences, anciennete;
  final num salaireBase, primeAnciennete, totalPrimes, brut, pctSanction, sanction, brutApresSanction;
  final List<PaiLignePrime> lignesPrimes;
  final num cnssOuvriere, cnssPatronale, vps, its, ortb, ortbRadio, ortbTele, avances, participations, totalRetenues, net, coutEmployeur;
  final PaiOrtb detailOrtb;
  final List<PaiFiche> avancesDetail, participationsDetail;

  /// Heures supplémentaires validées de la période (montant et nombre d'heures, déjà comprises dans le brut) et échéances de prêt retenues ce mois.
  final num heuresSupMontant, heuresSupNb, prets;
  final List<PaiFiche> heuresSupDetail, pretsDetail;

  /// Les honoraires de régime ÉCARTÉS du bulletin parce qu'ils répétaient une prime NS 132 déjà versée (`DOUBLE_PAIEMENT_PRIME`, point 3 du 17/11/2026) : chaque entrée porte son
  /// message nommé, lu par le validateur. Vide dans le cas général.
  final List<PaiFiche> honorairesExclus;

  /// Les honoraires de régime individuels qui s'AJOUTENT, pour la même vacation, à une prime NS 132 de MONTANT DIFFÉRENT (avertissement, jamais un refus : les deux sont versés) ;
  /// chaque entrée porte son message nommé, lu par le validateur.
  final List<PaiFiche> chevauchementsPrimes;

  /// Les vacations de l'agent, dans le mois, EN ATTENTE de validation par la mère (RG-11) : ni comptées en prime ni en honoraire, mais SIGNALÉES, jamais perdues (`id`, `date`, `type`).
  final List<PaiFiche> vacationsEnAttente;

  /// « N vacation(s) en attente de validation ne sont pas payées », ou `null` s'il n'y en a pas.
  String? get avertissementVacations => vacationsEnAttentePhrase(vacationsEnAttente.length);

  /// Les taux et le barème qui ont calculé ce bulletin (en vigueur au premier jour de la période) ; absent : les valeurs semées.
  final PaiTauxPaie? tauxApplique;
  PaiTauxPaie get taux => tauxApplique ?? PaiTauxPaie.semence;

  String get matricule => '${employe['matricule'] ?? ''}';
  String get nomComplet => '${employe['nomComplet'] ?? ''}';
}

/// RG-11 : seules les vacations VALIDÉES comptent (`vacationCompteRh`, la fonction unique du domaine).
int _compter(List<PaiFiche> planning, String employeId, int annee, int mois, String type) => planning.where(_actif).where(vacationCompteRh).where((p) {
      if (p['employeId'] != employeId || p['type'] != type) return false;
      final d = paiDate(p['date']).toLocal();
      return d.year == annee && d.month - 1 == mois;
    }).length;

bool _dansMois(Object? date, int annee, int mois) {
  final d = paiDate(date).toLocal();
  return d.year == annee && d.month - 1 == mois;
}

/// `calculer(employe, annee, mois)` — UN SEUL point d'entrée : toutes les vues consomment ce calcul.
///
/// La chaîne : planning validé → primes NS 132 (grille lue À LA DATE du bulletin, le 28 du mois) → prime d'ancienneté (taux daté du salaire de base par
/// année, dès le seuil daté — semés à 2 % dès 2 ans) → sanction NS 131 de la période (pourcentage du BRUT) → cotisations (CNSS, VPS, ITS sur le brut après sanction moins
/// la part ouvrière) → ORTB (sur le brut AVANT sanction, une ligne par catégorie, au seul mois de prélèvement) → avances en cours → participations
/// imputées sur CE mois seulement. La sanction n'entre PAS dans les retenues : elle diminue le brut.
PaiCalcul paiCalculer(PaiFiche employe, int annee, int mois, PaiEntrees e, DateTime aujourdhui) {
  final id = employe['id'];
  final gardes = _compter(e.planning, '$id', annee, mois, 'garde');
  final permanences = _compter(e.planning, '$id', annee, mois, 'permanence');
  final fonction = '${employe['fonction'] ?? ''}';

  final dateBulletin = '${annee.toString().padLeft(4, '0')}-${_p2(mois + 1)}-28';
  final lignesPrimes = <PaiLignePrime>[];
  // Primes NS 132 fermées (Paramètres système) : aucune ligne de la note, garde et permanence comprises. Les compteurs restent (le planning existe).
  for (final pr in e.primesNs132 ? paiPrimesNs132 : const <PaiPrime>[]) {
    final montant = paiMontantPrime(pr.id, fonction, dateBulletin, e.grille, e.historique);
    if (montant == 0) continue;
    final nb = pr.mode == 'fixe' ? 1 : (pr.id == 'garde' ? gardes : (pr.id == 'permanence' ? permanences : 0));
    if (nb == 0) continue;
    lignesPrimes.add(PaiLignePrime(pr.id, pr.libelle, montant, nb, montant * nb));
  }
  final honorairesExclus = <Map<String, Object?>>[];
  final chevauchementsPrimes = <Map<String, Object?>>[];
  final versionsAgent = e.regimesIndividuels;
  if (e.primesNs132 && versionsAgent != null) {
    final mesVersions = [for (final v in versionsAgent) if (v['employeId'] == id) v];
    final hr = honoraireRegimeMoisRh(
        vacations: e.planning.where(_actif).toList(),
        employeId: id,
        annee: annee,
        mois: mois + 1,
        regimeDe: (d) => regimeRhALaDate(regimesActifs: e.regimesTravail, versions: mesVersions, fonction: employe['fonction'] as String?, date: d),
        // DOUBLE PAIEMENT (17/11/2026, point 3) : un honoraire de régime INDIVIDUEL qui répète une prime de la note de service des primes déjà versée sur CE bulletin pour la même vacation est EXCLU ;
        // le bulletin garde la prime de la grille et DIT ce qu'il a écarté (message nommé, lu par le validateur).
        doublon: (l) => doublePaiementLigneRh(l,
            primes: [for (final p in paiPrimesNs132) RhbPrimeDef(p.id, p.libelle, p.mode)],
            montantPrime: (id, _) => lignesPrimes.where((x) => x.id == id && x.nombre > 0).map((x) => x.unitaire).firstOrNull ?? 0));
    for (final x in hr.exclus) {
      final d = (x['doublePaiement'] as Map).cast<String, Object?>();
      honorairesExclus.add({
        ...d,
        'regime': x['regime'],
        'message': 'Honoraire exclu du bulletin de ${employe['nomComplet'] ?? id} : ${x['phrase']}. Seule la prime de la grille est versée.',
      });
    }
    // Chevauchement économique : un honoraire individuel d'un AUTRE montant que la prime de la même vacation est versé, mais SIGNALÉ au validateur.
    for (final c in chevauchementsPrimeLignesRh(hr.lignes,
        primes: [for (final p in paiPrimesNs132) RhbPrimeDef(p.id, p.libelle, p.mode)],
        montantPrime: (id, _) => lignesPrimes.where((x) => x.id == id && x.nombre > 0).map((x) => x.unitaire).firstOrNull ?? 0)) {
      chevauchementsPrimes.add({...c.toJson(), 'message': 'Bulletin de ${employe['nomComplet'] ?? id} : ${c.phrase()}'});
    }
    // Une ligne par périodicité et par montant : un honoraire relevé en cours de mois se lit à son montant, sans moyenne.
    final groupes = <String, (String, num, int)>{};
    for (final l in hr.lignes) {
      final per = '${l['periodicite']}';
      final k = '$per/${l['montant']}';
      final g = groupes[k];
      groupes[k] = (per, l['montant'] as num, (g?.$3 ?? 0) + 1);
    }
    for (final g in groupes.values) {
      lignesPrimes.add(PaiLignePrime(g.$1 == 'occurrence' ? 'honoraire_regime_occurrence' : 'honoraire_regime_mensuel',
          g.$1 == 'occurrence' ? 'Honoraire du régime de travail (par occurrence)' : 'Honoraire du régime de travail (mensuel)', g.$2, g.$3, g.$2 * g.$3));
    }
  }
  final totalPrimes = lignesPrimes.fold<num>(0, (a, l) => a + l.total);
  // RG-11 : les vacations du mois « à valider » (posées par un fileul, non encore appliquées par la mère) ne sont pas comptées ci-dessus ; on les NOMME pour que le bulletin le dise.
  final vacationsEnAttente = <Map<String, Object?>>[
    for (final p in e.planning.where(_actif))
      if (p['employeId'] == id && vacationEnAttenteRh(p) && (rhbTypePlanning(p['type'])?.duree ?? 0) > 0 && _dansMois(p['date'], annee, mois))
        {'id': p['id'], 'date': '${p['date']}'.length >= 10 ? '${p['date']}'.substring(0, 10) : p['date'], 'type': p['type']}
  ];

  // Les taux EN VIGUEUR au PREMIER JOUR de la période (paramètres datés, lot 1) : une version datée du 1er janvier ne touche pas le bulletin de décembre.
  final taux = PaiTauxPaie.aLaDate(e.parametres, paiDateTauxBulletin(annee, mois));
  final ans = paiAnciennete(employe, aujourdhui);
  // LOT 2 RH : le salaire de base est celui de la LIGNE de rémunération VALIDÉE en vigueur au premier jour de la période ; sans ligne validée, le salaire du dossier, signalé
  // « non validé » (`salaireSource`). Sans aucune ligne (`lignesRemuneration` vide), le résultat est celui d'avant le lot.
  final lignesRem = <LigneRemuneration>[
    for (final f in e.lignesRemuneration)
      if (f['statut'] != 'archive' && LigneRemuneration.depuisFiche(f) != null) LigneRemuneration.depuisFiche(f)!
  ];
  final salaireLu = salairePourPaie(lignesRem, '$id',paiDateTauxBulletin(annee, mois), salaireDossier: nombreOuNul(employe['salaireBase']));
  final salaireBase = (salaireLu.montant ?? 0).toDouble();
  final primeAnciennete = paiPrimeAnciennete(salaireBase, ans, taux);

  final periode = paiPeriodeLibelle(annee, mois);
  final heuresSupDetail = e.heuresSup.where(_actif).where((h) => h['employeId'] == id && _vrai(h['valide']) && h['periode'] == periode).toList();
  final heuresSupMontant = _somme(heuresSupDetail, 'montant');
  final heuresSupNb = _somme(heuresSupDetail, 'heures');
  final brut = salaireBase + primeAnciennete + totalPrimes + heuresSupMontant;

  final evaluation = e.evaluations.where(_actif).where((x) => x['employeId'] == id && x['periode'] == periode).firstOrNull;
  // Évaluations NS 131 fermées : la retenue ne remonte pas, quelle que soit l'évaluation enregistrée.
  final pctSanction = (evaluation == null || !e.sanctionsNs131) ? 0 : _n(evaluation['prelevementPct']);
  final sanction = arrondiJs(brut * pctSanction / 100);
  final brutApresSanction = brut - sanction;

  final cnssOuvriere = arrondiJs(brutApresSanction * taux.cnssOuvriere / 100);
  final cnssPatronale = arrondiJs(brutApresSanction * taux.cnssPatronale / 100);
  final vps = arrondiJs(brutApresSanction * taux.vps / 100);
  final its = paiCalculIts(brutApresSanction - cnssOuvriere, taux.baremeIts);
  // Les paramètres ORTB en vigueur au PREMIER JOUR de la période de paie (`calculer()` de la maquette passe cette date) : un bulletin de juin
  // calculé après un relèvement du seuil en août garde la télé due.
  // Un agent EXONÉRÉ de la redevance (fiche de l'agent, geste de l'écran ORTB, Direction 06/12/2026) n'en porte aucune ligne.
  final detailOrtb = employe['exonereOrtb'] == true
      ? const PaiOrtb([])
      : paiCalculOrtbALaDate(brut, mois, DateTime(annee, mois + 1, 1), obligations: e.obligationsFiscales, historique: e.historiqueObligations);
  final ortb = detailOrtb.montant;

  final avancesEnCours = e.avances.where(_actif).where((a) => a['employeId'] == id && a['statutAvance'] == 'en_cours').toList();
  final totalAvances = _somme(avancesEnCours, 'mensualite');

  final moisRetenue = '${annee.toString().padLeft(4, '0')}-${_p2(mois + 1)}';
  final participationsMois = e.participations.where(_actif).where((x) => x['employeId'] == id && x['mode'] == 'salaire' && x['periodeRetenue'] == moisRetenue).toList();
  final totalParticipations = _somme(participationsMois, 'montant');

  final pretsDetail = <PaiFiche>[
    // PRÊTS (Direction, 06/12/2026) : un prêt « à valider » par la Direction, refusé ou SUSPENDU ne retient rien ; une échéance REPORTÉE glisse au mois suivant (`paiEcheancier`).
    for (final pr in e.prets.where(_actif).where((x) => x['employeId'] == id).where(paiPretRetenable))
      for (final ech in paiEcheancier(pr).where((x) => x.mois == moisRetenue))
        {
          'pretId': pr['id'],
          'reference': pr['reference'],
          'nature': pr['nature'],
          'objet': pr['objet'],
          'rang': ech.rang,
          'nbEcheances': _n(pr['nbEcheances']) == 0 ? 1 : _n(pr['nbEcheances']).toInt(),
          'mois': ech.mois,
          'montant': ech.montant,
        }
  ];
  final totalPrets = _somme(pretsDetail, 'montant');

  // L'AIB SUR LE SALAIRE (décision du 01/12/2026) : au taux général en vigueur au premier jour de la période, sur le brut après sanction ; elle réduit le net.
  final aibTaux = taux.aibSalaires;
  final aib = aibTaux == 0 ? 0 : arrondiJs(brutApresSanction * aibTaux / 100);
  final totalRetenues = cnssOuvriere + its + ortb + totalAvances + totalParticipations + totalPrets + aib;
  return PaiCalcul(
      employe: employe,
      periode: periode,
      annee: annee,
      mois: mois,
      gardes: gardes,
      permanences: permanences,
      salaireBase: salaireBase,
      salaireSource: salaireLu.source,
      salaireLigneId: salaireLu.ligneId,
      anciennete: ans,
      primeAnciennete: primeAnciennete,
      lignesPrimes: lignesPrimes,
      totalPrimes: totalPrimes,
      brut: brut,
      pctSanction: pctSanction,
      sanction: sanction,
      brutApresSanction: brutApresSanction,
      cnssOuvriere: cnssOuvriere,
      cnssPatronale: cnssPatronale,
      vps: vps,
      its: its,
      ortb: ortb,
      detailOrtb: detailOrtb,
      ortbRadio: detailOrtb.radio?.montant ?? 0,
      ortbTele: detailOrtb.tele?.montant ?? 0,
      avances: totalAvances,
      avancesDetail: avancesEnCours,
      participations: totalParticipations,
      participationsDetail: participationsMois,
      totalRetenues: totalRetenues,
      aib: aib,
      aibTaux: aibTaux,
      net: brutApresSanction - totalRetenues,
      coutEmployeur: brutApresSanction + cnssPatronale + vps,
      heuresSupMontant: heuresSupMontant,
      heuresSupNb: heuresSupNb,
      heuresSupDetail: heuresSupDetail,
      prets: totalPrets,
      pretsDetail: pretsDetail,
      honorairesExclus: honorairesExclus,
      chevauchementsPrimes: chevauchementsPrimes,
      vacationsEnAttente: vacationsEnAttente,
      tauxApplique: taux);
}

/// Sans salaire de base, un agent ne se calcule pas (`agentPaye`) : le vidage des jeux de test retire les salaires de démonstration et garde l'effectif ;
/// calculer une paie sur un salaire inconnu produirait des zéros qui se liraient comme des bulletins à zéro.
bool paiAgentPaye(PaiFiche e) => nombreOuNul(e['salaireBase']) != null;

/// `calculerTous(annee, mois)` : le personnel ACTIF DONT LE SALAIRE EST RENSEIGNÉ, dans l'ordre de la collection.
List<PaiCalcul> paiCalculerTous(Iterable<PaiFiche> personnel, int annee, int mois, PaiEntrees e, DateTime aujourdhui) =>
    [for (final p in personnel.where(_actif).where(paiAgentPaye)) paiCalculer(p, annee, mois, e, aujourdhui)];

/// `C.sum(calc, 'clé')` sur un champ numérique d'un calcul.
num paiSomme(Iterable<PaiCalcul> l, num Function(PaiCalcul) f) => l.fold<num>(0, (a, c) => a + f(c));

/// `montantPaie(calc, clé)` : le total d'une colonne du calcul, ou « Non calculable » quand aucun agent n'est calculable.
String paiMontant(Iterable<PaiCalcul> l, num Function(PaiCalcul) f) => l.isEmpty ? 'Non calculable' : money(paiSomme(l, f));

/// `avisSansSalaire()` : le bandeau qui nomme les agents exclus du calcul faute de salaire ; `null` s'ils sont tous calculables.
String? paiAvisSansSalaire(Iterable<PaiFiche> personnel) {
  final actifs = personnel.where(_actif).toList();
  final sans = actifs.where((e) => !paiAgentPaye(e)).length;
  if (sans == 0) return null;
  return sans == actifs.length
      ? 'Aucun salaire de base n’est renseigné : la paie n’est pas calculable. Renseigner les salaires à l’écran Personnel (M10), ou régénérer le jeu de démonstration.'
      : '${nombre(sans)} agent(s) sans salaire de base sont exclus du calcul.';
}

/// Le « reste » d'une avance affiché au calcul : la somme des restes dus des avances en cours (jamais négatif).
num paiResteAvances(Iterable<PaiFiche> avances) => avances.fold<num>(0, (a, x) {
      final r = _n(x['montant']) - _n(x['rembourse']);
      return a + (r > 0 ? r : 0);
    });

// --- le bulletin STOCKÉ --------------------------------------------------------------------------------------------------------------------
/// La fiche que « Générer les bulletins » insère, un bulletin par agent : AUCUN montant n'est saisi, tout découle du calcul. Statut `a_valider` :
/// aucun bulletin ne se diffuse sans la validation formelle de la Direction. Le détail ORTB et les participations voyagent avec la pièce (E682).
/// [genereePar] est l'agent qui génère (A2 : le validateur sera un AUTRE), [dateGeneration] la date du jour au format `AAAA-MM-JJ`.
PaiFiche paiBulletinDe(PaiCalcul c, String reference, {String? genereePar, String? genereeParId, String? dateGeneration}) => {
      'reference': reference,
      'periode': c.periode,
      'annee': c.annee,
      'mois': c.mois,
      'employeId': c.employe['id'],
      'employe': c.employe['nomComplet'],
      'matricule': c.employe['matricule'],
      'fonction': c.employe['fonction'],
      'service': c.employe['service'],
      'categorie': c.employe['categorie'],
      'cnss': c.employe['cnss'],
      'situation': c.employe['situation'],
      'telephone': c.employe['telephone'],
      'salaireBase': c.salaireBase,
      'primeAnciennete': c.primeAnciennete,
      'lignesPrimes': [
        for (final l in c.lignesPrimes) {'id': l.id, 'label': l.libelle, 'unitaire': l.unitaire, 'nombre': l.nombre, 'total': l.total}
      ],
      'totalPrimes': c.totalPrimes,
      'heuresSupMontant': c.heuresSupMontant,
      'heuresSupNb': c.heuresSupNb,
      // Les honoraires écartés pour double paiement : le validateur le lit sur la pièce (le champ n'est écrit que s'il y en a, comme tout champ nul).
      if (c.honorairesExclus.isNotEmpty) 'honorairesExclus': c.honorairesExclus,
      // L'AVERTISSEMENT d'une paie qui ne compte pas tout le planning : écrit à la génération (instantané — un bulletin déjà généré n'est jamais réécrit), absent s'il n'y a rien à dire.
      if (c.chevauchementsPrimes.isNotEmpty) 'chevauchementsPrimes': c.chevauchementsPrimes,
      if (c.vacationsEnAttente.isNotEmpty) 'vacationsEnAttente': c.vacationsEnAttente,
      'brut': c.brut,
      'pctSanction': c.pctSanction,
      'sanction': c.sanction,
      'cnssOuvriere': c.cnssOuvriere,
      'cnssPatronale': c.cnssPatronale,
      'vps': c.vps,
      'its': c.its,
      'ortb': c.ortb,
      'avances': c.avances,
      'detailOrtb': paiOrtbVersFiche(c.detailOrtb),
      'participations': c.participations,
      'participationsDetail': [
        for (final x in c.participationsDetail) {'evenementLibelle': x['evenementLibelle'], 'montant': x['montant']}
      ],
      'prets': c.prets,
      'pretsDetail': c.pretsDetail,
      // L'AIB sur le salaire : écrite seulement quand un taux s'applique (les bulletins sans AIB gardent leur forme).
      if (c.aibTaux != 0) 'aibTaux': c.aibTaux,
      if (c.aibTaux != 0) 'aib': c.aib,
      'totalRetenues': c.totalRetenues,
      'net': c.net,
      'coutEmployeur': c.coutEmployeur,
      // Les taux qui ont calculé le bulletin (lot 1) : la pièce imprime SES taux, jamais ceux du jour ; un bulletin ne se recalcule pas.
      'tauxPaie': c.taux.fiche,
      // Les VALEURS D'ATTENTE de l'agent au jour du calcul (salaire, catégorie, date d'embauche, CNSS « provisoires ») : le bulletin les porte, la pièce les dit,
      // et la validation du lot les nomme. Absent quand l'agent n'en porte aucune (les bulletins sans attente ne changent pas de forme).
      if (rhaLibellesEnAttente(c.employe).isNotEmpty) 'valeursAttente': rhaLibellesEnAttente(c.employe),
      'statutBulletin': 'a_valider',
      'genereePar': genereePar,
      // A1 : l'IDENTIFIANT du compte de l'agent qui génère. Le contrôle de séparation le compare, jamais le seul nom.
      if (genereeParId != null) 'genereeParId': genereeParId,
      'dateGeneration': dateGeneration,
    };

/// Un lot de paie par période (`parPeriode` de la validation) : l'ordre est celui de la PREMIÈRE apparition de la période dans la collection.
class PaiLot {
  const PaiLot(this.periode, this.nb, this.brut, this.net, this.cnss, this.aValider, this.valides, [this.aDiffuser = 0]);
  final String periode;

  /// [aDiffuser] : les bulletins VALIDES et pas encore DIFFUSES. Un lot sans bulletin à valider ni à diffuser est entièrement diffusé.
  final int nb, aValider, valides, aDiffuser;
  final num brut, net, cnss;
}

List<PaiLot> paiLots(Iterable<PaiFiche> bulletinsActifs) {
  final g = <String, List<PaiFiche>>{};
  for (final b in bulletinsActifs) {
    g.putIfAbsent('${b['periode']}', () => []).add(b);
  }
  return [
    for (final k in g.keys)
      PaiLot(k, g[k]!.length, _somme(g[k]!, 'brut'), _somme(g[k]!, 'net'), _somme(g[k]!, 'cnssOuvriere') + _somme(g[k]!, 'cnssPatronale'),
          g[k]!.where((x) => x['statutBulletin'] == 'a_valider').length, g[k]!.where((x) => x['statutBulletin'] != 'a_valider').length,
          g[k]!.where((x) => x['statutBulletin'] == 'valide').length)
  ];
}

// --- l'écriture de paie (B6) et la séparation des tâches (A2) ---------------------------------------------------------------------------------
/// Les comptes du plan de la clinique. La fiche de paie parle de 421 ; le plan porte 422000 pour les rémunérations dues.
const paiComptes = {
  'remuneration': '661100',
  'chargesSociales': '664120',
  'vps': '641300',
  'personnelDu': '422000',
  'cnss': '431000',
  'etat': '447000',
  'avances': '423000',
};

/// Une ligne de la pièce de paie : [debit] vrai = sens débit.
class PaiLigneEcriture {
  const PaiLigneEcriture(this.compte, this.debit, this.montant, this.libelle);
  final String compte, libelle;
  final bool debit;
  final num montant;
}

/// Les lignes plates de la pièce de paie d'un lot, dans l'ordre de la maquette (débits puis crédits), sans les lignes nulles. Débit : rémunérations
/// (brut après sanction), CNSS patronale, VPS. Crédit : net, participations retenues (à reverser), CNSS (deux parts), ITS, ORTB, VPS, AIB retenue sur les salaires
/// (décision du 01/12/2026, au compte de l'AIB retenu [compteAibRetenu], lu aux Paramètres de l'AIB à la date de la pièce ; graine 4478), avances, prêts.
List<PaiLigneEcriture> paiLignesEcriturePaie(Iterable<PaiFiche> lot, {String compteAibRetenu = cpdCompteAibRetenu}) {
  num tot(String k) => lot.fold<num>(0, (a, b) => a + _n(b[k]));
  final charge = tot('brut') - tot('sanction');
  final lignes = <PaiLigneEcriture>[
    PaiLigneEcriture(paiComptes['remuneration']!, true, charge, 'Rémunérations du personnel'),
    PaiLigneEcriture(paiComptes['chargesSociales']!, true, tot('cnssPatronale'), 'CNSS part patronale'),
    PaiLigneEcriture(paiComptes['vps']!, true, tot('vps'), 'VPS'),
    PaiLigneEcriture(paiComptes['personnelDu']!, false, tot('net'), 'Net à payer aux agents'),
    PaiLigneEcriture(paiComptes['personnelDu']!, false, tot('participations'), 'Participations aux événements retenues, à reverser'),
    PaiLigneEcriture(paiComptes['cnss']!, false, tot('cnssOuvriere') + tot('cnssPatronale'), 'CNSS parts ouvrière et patronale'),
    PaiLigneEcriture(paiComptes['etat']!, false, tot('its'), 'ITS retenu'),
    PaiLigneEcriture(paiComptes['etat']!, false, tot('ortb'), 'Redevances ORTB retenues'),
    PaiLigneEcriture(paiComptes['etat']!, false, tot('vps'), 'VPS à reverser'),
    PaiLigneEcriture(compteAibRetenu, false, tot('aib'), 'AIB retenue sur les salaires, à reverser'),
    PaiLigneEcriture(paiComptes['avances']!, false, tot('avances'), 'Remboursements d’avances sur salaire'),
    PaiLigneEcriture(paiComptes['avances']!, false, tot('prets'), 'Échéances de prêts retenues'),
  ];
  return [
    for (final l in lignes)
      if (l.montant > 0) l
  ];
}

/// Le prochain numéro de pièce `SAL-AAAA-NNNNN` : le plus grand numéro de l'année sur TOUTES les écritures (archivées comprises) plus un.
String paiNumeroPiecePaie(String date, Iterable<PaiFiche> ecritures) => numeroSuivant('paie.pieces', date: date, existants: ecritures);

/// L'identifiant de la pièce de paie d'une période (`PAIE-AAAA-MM`) : série dérivée du référentiel de numérotation.
String paiIdentifiantPiece(Object? periode) => numeroDerive('paie.piece-periode', '$periode');

/// La pièce de paie d'un lot : [fiches] à insérer dans `ecritures` (statut brouillon), ou [refus] nommé (rien n'est à écrire).
class PaiPiece {
  const PaiPiece({this.numero, this.fiches = const [], this.debit = 0, this.credit = 0, this.refus});
  final String? numero, refus;
  final List<PaiFiche> fiches;
  final num debit, credit;
  bool get ok => refus == null;
}

/// Construit la pièce de paie d'un lot (RG-10 contrôlé AVANT toute écriture). Refus nommés : une pièce existe déjà pour la période (active), ou la
/// pièce n'est pas équilibrée (l'écart est dit). Centre de coûts « direction » : aucun document ne donne la clé qui répartirait la masse salariale
/// entre les six secteurs. [date] : `AAAA-MM-JJ`. [montantTexte] formate un montant pour le message de refus (la maquette emploie `C.money`).
PaiPiece paiPieceDePaie(String periode, Iterable<PaiFiche> lot,
    {required String date, required Iterable<PaiFiche> ecritures, required String Function(num) montantTexte, String compteAibRetenu = cpdCompteAibRetenu}) {
  final pieceId = paiIdentifiantPiece(periode);
  final existante = ecritures.where(_actif).where((e) => e['pieceId'] == pieceId).firstOrNull;
  if (existante != null) {
    return PaiPiece(
        refus: 'La paie de $periode a déjà son écriture (${existante['numero']}). Archiver cette pièce avant de valider un second lot de la même période.');
  }
  final lignes = paiLignesEcriturePaie(lot, compteAibRetenu: compteAibRetenu);
  final debit = lignes.where((l) => l.debit).fold<num>(0, (a, l) => a + l.montant);
  final credit = lignes.where((l) => !l.debit).fold<num>(0, (a, l) => a + l.montant);
  if (debit != credit) {
    final ecart = debit > credit ? debit - credit : credit - debit;
    return PaiPiece(
        debit: debit,
        credit: credit,
        refus: 'L’écriture de paie de $periode n’est pas équilibrée : débit ${montantTexte(debit)}, crédit ${montantTexte(credit)}, '
            'écart ${montantTexte(ecart)}. Vérifier les bulletins du lot avant de valider.');
  }
  final numero = paiNumeroPiecePaie(date, ecritures);
  return PaiPiece(numero: numero, debit: debit, credit: credit, fiches: [
    for (final l in lignes)
      {
        'numero': numero,
        'date': date,
        'journal': 'SAL',
        'journalLibelle': cpaJournalLibelle('SAL'),
        'libelle': 'Paie de $periode : ${l.libelle}',
        'centreCout': 'direction',
        'origine': 'Automatique — Paie',
        'statut': 'brouillon',
        'pieceId': pieceId,
        'pieceNumero': periode,
        'compte': l.compte,
        // La LIGNE de l'AIB (et non tout le compte) se nomme « AIB retenu » : depuis la validation du comptable (07/12/2026), l'AIB retenu et l'ITS partagent le 447000.
        'compteLibelle': l.compte == compteAibRetenu && l.libelle.startsWith('AIB') ? 'AIB retenu (dette envers l’État)' : cpaCompteLibelle(l.compte),
        'debit': l.debit ? l.montant : 0,
        'credit': l.debit ? 0 : l.montant,
      }
  ]);
}

String _nomNormalise(Object? n) => '${n ?? ''}'.replaceAll(RegExp(r'\s+'), ' ').trim().toLowerCase();

/// A2 : le validateur ne peut pas être celui qui a généré le lot. Rend le motif de refus, ou `null`. Une pièce sans `genereePar` (antérieure au
/// contrôle) n'est pas contestée : on ne devine pas son auteur. Un validateur non identifié est refusé (RG-12, aucune action anonyme).
///
/// A1 : [validateurId] est l'identifiant du compte du validateur. Quand la pièce porte aussi `genereeParId`, la comparaison se fait sur les
/// IDENTIFIANTS (deux agents de même nom ne sont pas la même personne, et une même personne sous deux libellés l'est) ; sinon, sur le nom, comme avant.
String? paiControleSeparation(Iterable<PaiFiche> lot, String validateur, {String? validateurId}) {
  final v = _nomNormalise(validateur);
  if (v.isEmpty) return 'Validation refusée : l’agent connecté n’est pas identifié.';
  bool memePersonne(PaiFiche b) {
    final gid = b['genereeParId'];
    if (gid != null && validateurId != null) return gid == validateurId;
    return _nomNormalise(b['genereePar']) == v;
  }

  final meme = lot.where(memePersonne).firstOrNull;
  if (meme == null) return null;
  return 'Séparation des tâches : la paie de ${meme['periode']} a été générée par ${meme['genereePar']} ; elle doit être validée par une autre personne.';
}

/// Les valeurs d'attente que portent les bulletins d'un lot, par agent : `valeursAttente` (libellés) ; un bulletin d'avant ce champ qui porte `salaireProvisoire`
/// est lu « salaire de base ». Un bulletin se lit tel qu'il a été généré : lever l'attente au dossier ne change pas un bulletin déjà calculé.
List<({String matricule, String employe, List<String> valeurs})> paiValeursAttenteDuLot(Iterable<PaiFiche> lot) => [
      for (final b in lot)
        if (_valeursAttenteBulletin(b).isNotEmpty) (matricule: '${b['matricule'] ?? ''}', employe: '${b['employe'] ?? ''}', valeurs: _valeursAttenteBulletin(b))
    ];

List<String> _valeursAttenteBulletin(PaiFiche b) {
  final l = [for (final x in (b['valeursAttente'] as List? ?? const [])) '$x'];
  if (l.isEmpty && b['salaireProvisoire'] == true) return const ['salaire de base'];
  return l;
}

/// Le SIGNALEMENT NOMMÉ d'une paie qui s'appuie sur des valeurs d'attente : « un agent à valeur d'attente n'entre pas dans une paie validée » sans que la Direction
/// l'ait lu. Rend le texte (agents et valeurs en cause, où lever l'attente), ou `null` quand le lot n'en porte aucune. Il ne bloque pas : la paie d'un jeu entier
/// d'agents à salaire d'attente se valide sciemment, mais jamais en silence.
String? paiSignalementValeursAttente(Iterable<PaiFiche> lot) {
  final l = paiValeursAttenteDuLot(lot);
  if (l.isEmpty) return null;
  final noms = [for (final x in l) '${x.employe} (${x.valeurs.join(', ')})'].join(' ; ');
  return '${l.length} agent(s) du lot portent des valeurs d’attente non confirmées : $noms. Les confirmer (ou saisir la valeur remise) se fait à la fiche de l’agent, écran Personnel.';
}

/// E1175 (arbitrage du 04/11/2026) : un bulletin dont le net est NÉGATIF ne se valide pas. Aucun plafond de retenue n'est inventé : le refus nomme l'agent,
/// le déficit et les retenues en cause, et dit où corriger. Rend le motif de refus, ou `null`.
String? paiControleNetNegatif(Iterable<PaiFiche> lot) {
  final fautifs = lot.where((b) => _n(b['net']) < 0).toList();
  if (fautifs.isEmpty) return null;
  final noms = fautifs.map((b) {
    final causes = <String>[
      if (_n(b['prets']) > 0) 'échéance de prêt ${money(_n(b['prets']))}',
      if (_n(b['avances']) > 0) 'avance ${money(_n(b['avances']))}',
      if (_n(b['participations']) > 0) 'participation ${money(_n(b['participations']))}',
    ];
    return '${b['employe']} (net ${money(_n(b['net']))}, déficit ${money(-_n(b['net']))}${causes.isEmpty ? '' : ' ; retenues en cause : ${causes.join(', ')}'})';
  }).join(' ; ');
  return 'Net négatif : $noms. Reporter l’échéance ou réduire la retenue à l’écran du prêt, de l’avance ou de la participation, puis régénérer le bulletin.';
}

/// Une écriture à poser sur une fiche d'une autre collection à la validation d'un lot.
class PaiImputation {
  const PaiImputation(this.collection, this.id, this.champs);
  final String collection;
  final Object? id;
  final Map<String, Object?> champs;
}

/// E1174 (arbitrage du 04/11/2026) : la validation d'un lot ÉCRIT les retenues qu'il porte. Échéance de prêt : le mois est ajouté à `retenues`. Avance en
/// cours : `rembourse` augmente de la mensualité, soldée quand elle atteint le montant. Participation sur salaire : réglée par retenue. Idempotent : ce
/// qui est déjà imputé n'est pas retouché. Fonction pure : l'appelant pose les écritures (une seule voie d'écriture, annulable d'un bloc).
List<PaiImputation> paiImputationsDeRetenues(
  Iterable<PaiFiche> lot, {
  required Iterable<PaiFiche> prets,
  required Iterable<PaiFiche> avances,
  required Iterable<PaiFiche> participations,
  required String date,
  required String acteur,
}) {
  final out = <PaiImputation>[];
  for (final b in lot) {
    final moisRetenue = '${_n(b['annee']).toInt().toString().padLeft(4, '0')}-${(_n(b['mois']).toInt() + 1).toString().padLeft(2, '0')}';
    for (final d in (b['pretsDetail'] as List? ?? const [])) {
      final dm = d as Map;
      final pr = prets.where((x) => x['id'] == dm['pretId']).firstOrNull;
      if (pr == null) continue;
      final deja = [for (final m in (pr['retenues'] as List? ?? const [])) '$m'];
      if (deja.contains('${dm['mois']}')) continue;
      out.add(PaiImputation('pretsEtudes', pr['id'], {'retenues': [...deja, '${dm['mois']}']}));
    }
    for (final a in avances.where((a) => a['employeId'] == b['employeId'] && a['statutAvance'] == 'en_cours')) {
      final montant = _n(a['montant']);
      final rembourse = (_n(a['rembourse']) + _n(a['mensualite'])).clamp(0, montant);
      out.add(PaiImputation('avances', a['id'], {'rembourse': rembourse, if (rembourse >= montant) 'statutAvance': 'solde'}));
    }
    for (final x in participations.where((x) => x['employeId'] == b['employeId'] && x['mode'] == 'salaire' && x['periodeRetenue'] == moisRetenue && x['statutPaiement'] != 'paye')) {
      out.add(PaiImputation('participations', x['id'], {'statutPaiement': 'paye', 'datePaiement': date, 'recu': 'Retenue sur salaire $moisRetenue', 'encaissePar': acteur}));
    }
  }
  return out;
}

// --- heures supplémentaires ---------------------------------------------------------------------------------------------------------------
/// Le taux horaire majoré : salaire de base / 173,33, majoré de `Number(majoration) || 25` %, arrondi au franc.
int paiTauxHoraire(num salaireBase, Object? majoration) {
  final m = _n(majoration);
  return arrondiJs(salaireBase / 173.33 * (1 + (m == 0 ? 25 : m) / 100)).toInt();
}

/// `transform` de la déclaration d'heures : l'agent, son taux horaire (recalculé à chaque enregistrement), le montant = heures × taux.
PaiFiche paiHeuresSupTransform(PaiFiche v, PaiFiche? employe, {required String Function() reference}) {
  final r = {...v};
  if (employe != null) {
    r['employe'] = employe['nomComplet'];
    r['matricule'] = employe['matricule'];
    r['service'] = employe['service'];
    if (paiAgentPaye(employe)) r['tauxHoraire'] = paiTauxHoraire(_n(employe['salaireBase']), v['majoration']);
  }
  r['montant'] = _n(v['heures']) * _n(r['tauxHoraire']);
  if (!_vrai(r['reference'])) r['reference'] = reference();
  return r;
}

// --- avances sur salaire --------------------------------------------------------------------------------------------------------------------
/// `beforeSave` de l'avance : au plus [plafondMois] mois de salaire (paramètre daté `paie.plafondAvanceMoisSalaire`, décision du 06/12/2026 : 3 par défaut, lu par l'appelant ;
/// absent : la graine du registre). Un refus se nomme ; `null` = accepté (pile au plafond compris).
String? paiAvanceRefus(num montant, PaiFiche? employe, {int? plafondMois}) {
  if (employe == null) return null;
  final mois = plafondMois ?? plafondAvanceMoisGraine;
  final dits = '${_moisEnLettres(mois)} mois de salaire';
  if (!paiAgentPaye(employe)) return 'Le salaire de base de l’agent n’est pas renseigné : le plafond de $dits ne peut pas être vérifié.';
  final plafond = _n(employe['salaireBase']) * mois;
  if (montant > plafond) return 'Le montant de l’avance ne peut excéder $dits (${money(plafond)}).';
  return null;
}

/// Un nombre de mois en lettres (« trois »), en chiffres au-delà de douze.
String _moisEnLettres(int n) =>
    const ['zéro', 'un', 'deux', 'trois', 'quatre', 'cinq', 'six', 'sept', 'huit', 'neuf', 'dix', 'onze', 'douze'].elementAtOrNull(n) ?? '$n';

/// `transform` de l'avance : la mensualité = montant / nombre de mensualités (arrondi), remboursé à 0, statut « en cours ».
PaiFiche paiAvanceTransform(PaiFiche v, PaiFiche? employe, {required String Function() reference}) {
  final r = {...v};
  if (employe != null) {
    r['employe'] = employe['nomComplet'];
    r['matricule'] = employe['matricule'];
    r['service'] = employe['service'];
  }
  final nb = _n(v['nbMensualites']);
  r['mensualite'] = arrondiJs(_n(v['montant']) / (nb == 0 ? 1 : nb)).toInt();
  r['rembourse'] ??= 0;
  if (!_vrai(r['statutAvance'])) r['statutAvance'] = 'en_cours';
  if (!_vrai(r['reference'])) r['reference'] = reference();
  return r;
}

// --- prêts-études et avances ----------------------------------------------------------------------------------------------------------------
/// Une échéance du prêt : son rang, le mois de retenue (`AAAA-MM`), son montant, et si elle a DÉJÀ été retenue au bulletin de ce mois.
class PaiEcheance {
  const PaiEcheance(this.rang, this.mois, this.montant, this.retenue);
  final int rang;
  final String mois;
  final num montant;
  final bool retenue;
}

/// L'échéancier, CALCULÉ et jamais saisi : le total des échéances vaut exactement le montant accordé, au franc près (le reliquat d'arrondi tombe sur
/// la DERNIÈRE échéance). Une échéance n'est retenue qu'au bulletin du SEUL mois de son échéance.
List<PaiEcheance> paiEcheancier(PaiFiche p) {
  final nSaisi = _n(p['nbEcheances']).toInt();
  final n = nSaisi == 0 ? 1 : nSaisi;
  final montant = _n(p['montant']);
  final base = (montant / n).floorToDouble();
  final premiere = '${p['premiereEcheance'] ?? ''}';
  final an = int.tryParse(premiere.length >= 4 ? premiere.substring(0, 4) : '') ?? 0;
  final mo = (int.tryParse(premiere.length >= 7 ? premiere.substring(5, 7) : '') ?? 0) - 1;
  final retenues = (p['retenues'] as List?)?.map((x) => '$x').toList() ?? const <String>[];
  // REPORTS (Direction, 06/12/2026) : un mois reporté ne porte aucune échéance ; l'échéancier glisse d'autant (le total reste le montant accordé). Sans report : l'échéancier d'avant.
  final reports = {for (final x in (p['reports'] as List? ?? const [])) '$x'};
  final out = <PaiEcheance>[];
  var decalage = 0;
  for (var i = 0; i < n; i++) {
    while (true) {
      final d = DateTime(an, mo + 1 + i + decalage, 1);
      final m = '${d.year}-${_p2(d.month)}';
      if (reports.contains(m) && !retenues.contains(m) && decalage < 240) {
        decalage++;
        continue;
      }
      out.add(PaiEcheance(i + 1, m, i == n - 1 ? montant - base * (n - 1) : base, retenues.contains(m)));
      break;
    }
  }
  return out;
}

/// Un prêt RETIENT-il au bulletin ? Ni suspendu, ni « à valider » par la Direction, ni refusé. Un prêt d'avant la validation (aucun `statutPret`) se lit validé.
bool paiPretRetenable(PaiFiche p) => p['suspendu'] != true && p['statutPret'] != 'a_valider' && p['statutPret'] != 'refuse';

/// Le reste à recouvrer : la somme des échéances pas encore retenues.
num paiSoldePret(PaiFiche p) => paiEcheancier(p).where((e) => !e.retenue).fold<num>(0, (a, e) => a + e.montant);

String paiNaturePret(Object? n) =>
    enumNaturesPret.libelles['$n'] ?? '$n';

/// `transform` du prêt à la création : référence, agent et matricule recopiés du dossier, aucune échéance retenue.
PaiFiche paiPretTransform(PaiFiche v, PaiFiche? agent, {required String reference}) => {
      ...v,
      'reference': reference,
      'agent': agent == null ? '—' : agent['nomComplet'],
      'matricule': agent?['matricule'],
      'retenues': <String>[],
    };

// --- la redevance ORTB par agent (écran `m11-ortb`) -----------------------------------------------------------------------------------------
class PaiLigneOrtbAgent {
  const PaiLigneOrtbAgent(
      {required this.id,
      required this.matricule,
      required this.agent,
      required this.poste,
      required this.brut,
      required this.radio,
      required this.tele,
      required this.totalAnnuel,
      required this.categorie,
      required this.categorieLabel,
      required this.duCeMois,
      required this.libelleDuCeMois,
      required this.prelevee,
      required this.aPrelever,
      required this.resume});
  final Object? id;
  final String matricule, agent, poste, categorie, categorieLabel, libelleDuCeMois, resume;
  final num brut, radio, tele, totalAnnuel, duCeMois;
  final int prelevee, aPrelever;
}

/// `lignes()` de l'écran ORTB : un agent, ses deux parts, son état sur l'exercice (ce qui est prélevé, dû ce mois, à prélever).
List<PaiLigneOrtbAgent> paiLignesOrtbAgents(Iterable<PaiFiche> personnel, int annee, int mois, PaiEntrees e, DateTime aujourdhui) => [
      for (final p in personnel.where(_actif).where(paiAgentPaye))
        () {
          final c = paiCalculer(p, annee, mois, e, aujourdhui);
          final d = c.detailOrtb;
          final radio = d.radio, tele = d.tele;
          return PaiLigneOrtbAgent(
              id: p['id'],
              matricule: '${p['matricule']}',
              agent: '${p['nomComplet']}',
              poste: '${p['poste'] ?? ''}',
              brut: c.brut,
              radio: radio?.montantAnnuel ?? 0,
              tele: tele?.montantAnnuel ?? 0,
              totalAnnuel: d.montantAnnuel,
              categorie: p['exonereOrtb'] == true ? 'exonere' : (tele != null ? 'les_deux' : (radio != null ? 'radio' : 'aucune')),
              categorieLabel: p['exonereOrtb'] == true ? 'Exonéré' : (tele != null ? 'Radio + Télé' : (radio != null ? 'Radio seule' : 'Non redevable')),
              duCeMois: d.montant,
              libelleDuCeMois: d.lignes.where((l) => l.du).map((l) => l.categorie).join(' + '),
              prelevee: d.lignes.where((l) => mois > l.mois).length,
              aPrelever: d.lignes.where((l) => mois < l.mois).length,
              resume: d.lignes.isEmpty ? '—' : d.resume);
        }()
    ];

// --- tableau de bord : l'évolution de la masse salariale -------------------------------------------------------------------------------------
/// `G.moisGlissants(12)` : DOUZE mois qui finissent au mois de [reference] (l'horloge du poste ; la maquette les ancrait en août 2026 — corrigé au lot 0,
/// E3833) — « sept. 25 »…
List<String> paiMoisGlissants(DateTime reference, [int n = 12]) => [
      for (var i = n - 1; i >= 0; i--)
        () {
          final m = DateTime(reference.year, reference.month - i, 1);
          final nom = paiMois[m.month - 1];
          // `String.prototype.slice(0, 4)` : « mai » reste « mai » (Dart lèverait une erreur de bornes).
          return '${nom.length > 4 ? nom.substring(0, 4) : nom}. ${(m.year % 100).toString().padLeft(2, '0')}';
        }()
    ];

/// La courbe « Évolution de la masse salariale (12 mois) » : un tirage à graine (`C.seeded(1733)`) autour du total des salaires de base — une
/// ILLUSTRATION, non une série comptable ; l'écran la porte telle quelle (écart signalé).
List<int> paiEvolutionMasse(num base, [int n = 12]) {
  var s = 1733;
  double rnd() {
    s = (s * 9301 + 49297) % 233280;
    return s / 233280;
  }

  return [for (var i = 0; i < n; i++) arrondiJs(base * (0.93 + rnd() * 0.14)).toInt()];
}

/// MODIFIER L'AIB D'UN BULLETIN (décision du 01/12/2026) : le taux général s'applique d'office à tous les agents ; sur UN bulletin encore À VALIDER, l'agent RH ou le comptable
/// peut en saisir un autre (décimal permis, 0 = pas d'AIB). Rend les champs à réécrire (`aibTaux`, `aib`, `totalRetenues`, `net`, `aibModifie`) ou un refus nommé : un bulletin
/// validé ne se réécrit jamais (`BULLETIN_FIGE`).
({String? refus, Map<String, Object?>? maj}) paiModifierAibBulletin(Map<String, Object?> bulletin, Object? taux) {
  if ('${bulletin['statutBulletin'] ?? ''}' != 'a_valider') {
    return (refus: 'BULLETIN_FIGE : ce bulletin n’est plus à valider ; son AIB ne se modifie plus.', maj: null);
  }
  final refus = aibControlerTaux(taux);
  if (refus != null) return (refus: refus, maj: null);
  final t = aibLireTaux(taux)!;
  num n(Object? v) => v is num ? v : (num.tryParse('${v ?? ''}') ?? 0);
  final base = n(bulletin['brut']) - n(bulletin['sanction']);
  final ancien = n(bulletin['aib']);
  final nouveau = t == 0 ? 0 : arrondiJs(base * t / 100);
  return (
    refus: null,
    maj: <String, Object?>{
      'aibTaux': t,
      'aib': nouveau,
      'totalRetenues': n(bulletin['totalRetenues']) - ancien + nouveau,
      'net': n(bulletin['net']) + ancien - nouveau,
      'aibModifie': true,
    }
  );
}
