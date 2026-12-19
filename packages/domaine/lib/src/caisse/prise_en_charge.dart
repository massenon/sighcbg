/// PRISE EN CHARGE (RG-09) — port de `PR.repartir` (prototype_html/assets/js/parcours.js, vague 2 et vague 60).
///
/// Le moteur de la maquette lisait le magasin ; celui-ci reçoit les fiches EN ARGUMENT (couvertures, souscripteurs,
/// garanties) : même décision, aucun accès à une base — le poste, le mobile et la mère l'appellent avec ce qu'ils ont.
/// Les vecteurs (`test/vecteurs/prise_en_charge.json`) sont engendrés par la maquette, jamais écrits à la main.
///
/// Quatre questions, dans cet ordre, et chaque ligne repart avec son MOTIF (une part patient à 100 % doit toujours
/// pouvoir s'expliquer au guichet) :
///   1. la carte est-elle valide à la date de facturation ? (RG-09, la couverture se lit AUSSI à la date)
///   2. la ligne est-elle exclue par la convention ?
///   3. exige-t-elle un accord préalable, et l'a-t-on ?
///   4. quelle garantie couvre sa catégorie, à quel taux, sous quel plafond ?
library;

import '../format/format_fr.dart';
import '../format/js.dart';
import '../format/recherche.dart' show normaliser;

const _unitesPlafond = {
  'acte': 'par acte',
  'jour': 'par jour',
  'an': 'par an',
  'personne_an': 'par personne et par an',
  'personne_2ans': 'par personne, tous les deux ans',
  // Le plafond par SÉJOUR (Direction, 06/12/2026, INT-FIN-01) : cumulé sur toutes les pièces d'une hospitalisation par `totauxEmission` (`assPlafonnerParSejour`).
  'sejour': 'par séjour',
};

/// Résultat de la répartition d'une facture.
class Repartition {
  const Repartition(
      {required this.lignes,
      this.regles = const [],
      this.couvertureId,
      this.assureur,
      required this.souscripteurId,
      required this.carteValide,
      required this.grilleSaisie,
      this.provenanceGrille = provenanceGrilleAucune,
      required this.total,
      required this.partAssureur,
      required this.partPatient});
  final List<Map<String, Object?>> lignes;

  /// LA RÈGLE APPLIQUÉE à chaque ligne (même rang que [lignes]) : le niveau de la cascade qui a donné le taux, ou `null` quand la ligne n'est pas couverte (son `motif` dit pourquoi).
  final List<RegleAppliquee?> regles;

  /// La COUVERTURE du patient en vigueur à la date de la pièce (son identifiant), `null` pour un dossier sans historique ou un patient non assuré : c'est elle que la ligne de facture fige.
  final String? couvertureId;

  /// La COMPAGNIE de cette couverture (son code) : celle de la DATE DU SOIN, pas celle du profil du jour (un patient qui change de compagnie en juillet garde l'ancienne sur sa pièce de mai).
  final String? assureur;
  final String? souscripteurId;
  final bool carteValide;
  final bool grilleSaisie;

  /// D'OÙ VIENT LA GRILLE appliquée (11/12/2026) : `convention` (souscripteur), `compagnie`, `assure` (la grille propre de la couverture du patient) ou `aucune`.
  final String provenanceGrille;
  final double total;
  final double partAssureur;
  final double partPatient;

  /// LE REFUS NOMMÉ du tiers payant arrêté (Direction, 08/12/2026), lu sur les lignes (`refus`) : la part de l'assureur est passée au comptant ; `null` sinon.
  ({String code, String motif, String geste})? get refusTiersPayant {
    for (final l in lignes) {
      final c = '${l['refus'] ?? ''}';
      if (c == codeTiersPayantSuspendu || c == codeTiersPayantResilie) {
        return (code: c, motif: '${l['motif']}', geste: gesteTiersPayantArrete);
      }
    }
    return null;
  }
}

// --- la cascade des taux (Direction, 06/12/2026) -------------------------------------------------------------------------
/// LA CASCADE, du plus précis au plus général : (1) la prestation précise, (2) la famille de prestation (la catégorie de garantie), (3) le régime d'hospitalisation (type de chambre),
/// (4) le service exécutant, (5) le taux par défaut du contrat. La PREMIÈRE règle trouvée dans cet ordre donne le taux et le plafond de la ligne ; aucune n'est inventée : sans règle saisie,
/// la ligne reste à la charge du patient et le dit.
///
/// Une règle est une GARANTIE comme les autres (datée, versionnée, jamais réécrite : `ass_garanties.dart`) ; sa PORTÉE se lit dans son champ `categorie` : une catégorie de garantie
/// (niveau 2, l'existant) ou l'une des quatre portées ci-dessous, son `libelle` désignant alors la prestation, le type de chambre ou le service visé.
const porteeCascadePrestation = '@prestation';
const porteeCascadeRegime = '@regime';
const porteeCascadeService = '@service';
const porteeCascadeDefaut = '@defaut';

/// Un niveau de la cascade : son code (ce que la ligne de facture fige), son rang (1 = le plus précis) et le libellé dit à l'écran (« Règle appliquée »).
class NiveauCascade {
  const NiveauCascade(this.code, this.rang, this.libelle, this.portee);
  final String code;
  final int rang;
  final String libelle;

  /// La valeur du champ `categorie` des garanties de ce niveau ; `null` pour le niveau 2 (toute catégorie de garantie).
  final String? portee;
}

const niveauxCascade = [
  NiveauCascade('prestation', 1, 'Prestation précise', porteeCascadePrestation),
  NiveauCascade('categorie', 2, 'Famille de prestation', null),
  NiveauCascade('regime', 3, 'Régime d’hospitalisation', porteeCascadeRegime),
  NiveauCascade('service', 4, 'Service exécutant', porteeCascadeService),
  NiveauCascade('defaut', 5, 'Taux par défaut du contrat', porteeCascadeDefaut),
];

/// Le niveau de la cascade d'une garantie, lu à sa portée (`categorie`) : une catégorie de garantie ordinaire est le niveau 2.
NiveauCascade niveauCascadeDe(Map<String, Object?> garantie) {
  final c = garantie['categorie'];
  for (final n in niveauxCascade) {
    if (n.portee != null && n.portee == c) return n;
  }
  return niveauxCascade[1];
}

/// Le niveau d'un code figé sur une ligne de facture (`regle`), ou `null`.
NiveauCascade? niveauCascadeParCode(Object? code) {
  for (final n in niveauxCascade) {
    if (n.code == code) return n;
  }
  return null;
}

/// La règle retenue pour une ligne : le niveau de la cascade et la garantie (la version en vigueur à la date de la pièce) qui a donné le taux et le plafond.
class RegleAppliquee {
  const RegleAppliquee(this.niveau, this.garantie);
  final NiveauCascade niveau;
  final Map<String, Object?> garantie;

  /// Ce que l'écran de caisse écrit dans la colonne « Règle appliquée » : le niveau, puis ce qu'il vise (« Famille de prestation : Consultation généraliste »).
  String get libelle => niveau.code == 'defaut' ? niveau.libelle : '${niveau.libelle} : ${garantie['libelle']}';
}

/// LA CASCADE pour une ligne `{libelle, categorie, code?, regime?, service?}` parmi les garanties EN VIGUEUR ([grille]) : la première règle trouvée du niveau 1 au niveau 5, ou `null`.
RegleAppliquee? regleCascade(List<Map<String, Object?>> grille, Map<String, Object?> ligne, {String? categorie}) {
  final cat = categorie ?? (_vrai(ligne['categorie']) ? '${ligne['categorie']}' : 'autre');
  String cle(Object? t) => normaliser(t ?? '').trim();
  Map<String, Object?>? portee(String p, bool Function(Map<String, Object?>) vise) {
    for (final g in grille) {
      if (g['categorie'] == p && vise(g)) return g;
    }
    return null;
  }

  // 1. La prestation précise : l'article lui-même (son identifiant quand il en porte un : un médicament), sinon son libellé exact.
  final lib = cle(ligne['libelle']);
  final code = _vrai(ligne['code']) ? '${ligne['code']}' : null;
  final g1 = portee(porteeCascadePrestation, (g) => (code != null && _vrai(g['cibleId']) && '${g['cibleId']}' == code) || (lib.isNotEmpty && cle(g['libelle']) == lib));
  if (g1 != null) return RegleAppliquee(niveauxCascade[0], g1);
  // 2. La famille : une catégorie porte souvent plusieurs garanties (généraliste plafonnée à 5 000, spécialiste à 10 000) : la première venue appliquerait le mauvais plafond,
  // on retient celle dont le libellé colle le mieux à la ligne.
  final candidates = grille.where((x) => x['categorie'] == cat).toList();
  if (candidates.isNotEmpty) {
    var g = candidates.first;
    var meilleur = -1;
    for (final x in candidates) {
      final s = _proximite(x['libelle'], ligne['libelle']);
      if (s > meilleur) {
        meilleur = s;
        g = x;
      }
    }
    return RegleAppliquee(niveauxCascade[1], g);
  }
  // 3. Le régime d'hospitalisation : le type de chambre du séjour.
  final regime = cle(ligne['regime']);
  if (regime.isNotEmpty) {
    final g3 = portee(porteeCascadeRegime, (g) => cle(g['libelle']) == regime);
    if (g3 != null) return RegleAppliquee(niveauxCascade[2], g3);
  }
  // 4. Le service exécutant.
  final service = cle(ligne['service']);
  if (service.isNotEmpty) {
    final g4 = portee(porteeCascadeService, (g) => cle(g['libelle']) == service);
    if (g4 != null) return RegleAppliquee(niveauxCascade[3], g4);
  }
  // 5. Le taux par défaut du contrat.
  final g5 = portee(porteeCascadeDefaut, (_) => true);
  return g5 == null ? null : RegleAppliquee(niveauxCascade[4], g5);
}

// --- le bon de prise en charge (Direction, 06/12/2026) -------------------------------------------------------------------
/// Le refus d'une émission sans numéro de bon quand la convention de la compagnie l'exige.
const String codeBonPriseEnChargeRequis = 'BON_PRISE_EN_CHARGE_REQUIS';

/// La compagnie [code] EXIGE-t-elle un numéro de bon (accord de prise en charge) à la validation ? Le réglage se lit sur sa fiche (`bonExige`), posé par la clinique à l'écran
/// « Compagnies » ; sans réglage, rien n'est exigé (une exigence ne s'invente pas).
bool bonPriseEnChargeExige(Iterable<Map<String, Object?>> assureurs, Object? code) {
  if (!_vrai(code)) return false;
  for (final a in assureurs) {
    if (a['statut'] != 'archive' && (a['code'] == code || a['nom'] == code)) return a['bonExige'] == true;
  }
  return false;
}

// --- dates : la sémantique de `new Date(texte)` de JavaScript ---------------------------------------------------------
final _dateSeule = RegExp(r'^\d{4}-\d{2}-\d{2}$');
final _avecFuseau = RegExp(r'(Z|[+-]\d{2}:?\d{2})$');

/// `YYYY-MM-DD` seul = minuit UTC ; avec heure sans fuseau = heure locale ; avec fuseau = cet instant (comme `Date`).
DateTime _dateJs(String texte) {
  if (_dateSeule.hasMatch(texte)) return DateTime.parse('${texte}T00:00:00Z');
  if (texte.contains('T') && !_avecFuseau.hasMatch(texte))
    return DateTime.parse(texte);
  return DateTime.parse(texte);
}

/// `C.iso(date)` : le jour **local** de l'instant (getFullYear/getMonth/getDate).
String _jourLocal(String texte) => iso(_dateJs(texte).toLocal());

/// Une fiche archivée (RG-14) porte `statut: 'archive'` ; le magasin de la maquette ne lit que les autres (`active()`).
bool _actif(Map f) => f['statut'] != 'archive';

// --- couverture datée --------------------------------------------------------------------------------------------------
/// La couverture EN FORCE à une date. Sans historique, la fiche du dossier fait foi (dossiers antérieurs au mécanisme) ;
/// avec un historique dont aucune période ne contient la date : aucune couverture.
///
/// [rang] (Direction, 06/12/2026) : 1 = l'assurance PRINCIPALE (toute couverture sans rang), 2 = la COMPLÉMENTAIRE (mutuelle). La fiche du dossier ne dit que la principale :
/// sans couverture de rang 2 écrite, il n'y a pas de complémentaire.
Map<String, Object?>? couvertureALaDate(Map<String, Object?>? patient,
    List<Map<String, Object?>> couvertures, String date, {int rang = 1}) {
  if (patient == null) return null;
  final d = _jourLocal(date);
  // Plusieurs couvertures ouvertes (conflit hors ligne, décision du 16/11/2026) : celle dont le DÉBUT est le plus récent prend la main, jamais deux en même temps ; à début égal, la
  // dernière dans l'ordre des fiches (le tri de Dart n'est pas stable : le rang est départagé explicitement).
  final propres = couvertures.where((c) => _actif(c) && c['patientId'] == patient['id'] && rangCouverture(c) == rang).toList();
  final ordre = {for (var i = 0; i < propres.length; i++) propres[i]: i};
  final hist = propres
    ..sort((a, b) {
      final c = '${b['debut'] ?? '0000-00-00'}'.compareTo('${a['debut'] ?? '0000-00-00'}');
      return c != 0 ? c : ordre[b]!.compareTo(ordre[a]!);
    });
  for (final c in hist) {
    final debut = c['debut'] as String?;
    final fin = c['fin'] as String?;
    if (debut != null && debut.isNotEmpty && d.compareTo(debut) < 0) continue;
    if (fin != null && fin.isNotEmpty && d.compareTo(fin) > 0) continue;
    return c;
  }
  if (hist.isNotEmpty || rang != 1) return null;
  if (!_vrai(patient['assureur'])) return null;
  return {
    'origine': 'fiche',
    'patientId': patient['id'],
    'assureur': patient['assureur'],
    'assureurNom': patient['assureurNom'],
    'numeroPolice': patient['numeroPolice'],
    'categorieAssurance': patient['categorieAssurance'],
    'tauxPriseEnCharge': patient['tauxPriseEnCharge'],
    'carteExpiration': patient['carteExpiration'],
    'souscripteurId': patient['souscripteurId'],
    'debut': null,
    'fin': null,
  };
}

/// Le rang d'une couverture : 2 pour la complémentaire, 1 pour toute autre (les couvertures d'avant le mécanisme n'en portent pas).
int rangCouverture(Map<String, Object?> c) => c['rang'] == 2 || c['rang'] == '2' ? 2 : 1;

/// RG-09 se lit À LA DATE : la carte est valide si elle existe, porte une expiration, et expire au plus tôt à la date.
bool carteValide(Map<String, Object?>? patient,
    List<Map<String, Object?>> couvertures, String date, {int rang = 1}) {
  if (patient == null) return false;
  final c = couvertureALaDate(patient, couvertures, date, rang: rang);
  if (c == null || !_vrai(c['assureur']) || !_vrai(c['carteExpiration']))
    return false;
  // INT-FIN-01 (Direction, 06/12/2026) : une couverture SUSPENDUE par la compagnie ne couvre rien à partir du jour de la suspension (levée : `suspendue` repasse à faux).
  if (couvertureSuspendueLe(c, date)) return false;
  // E4 (corrigé dans la maquette le 31/10/2026 puis porté) : une date de pièce est un JOUR ; on compare les jours, non des millisecondes.
  // La carte qui expire LE JOUR même reste valide, que la date soit « 2026-08-16 » ou l'instant « 2026-08-16T12:00:00Z ».
  return _jourEcrit('${c['carteExpiration']}').compareTo(_jourEcrit(date)) >= 0;
}

/// La couverture [c] est-elle SUSPENDUE à la [date] du soin ? Elle porte `suspendue: true` (posé par `assSuspendreCouverture`), n'est pas close, et la suspension date d'au plus tard
/// ce jour (une suspension sans date vaut dès maintenant). Rien n'est effacé : le motif et l'auteur restent sur la couverture.
bool couvertureSuspendueLe(Map<String, Object?> c, String date) {
  if (c['suspendue'] != true || _vrai(c['fin'])) return false;
  final le = '${c['suspendueLe'] ?? ''}';
  return le.isEmpty || _jourEcrit(le).compareTo(_jourEcrit(date)) <= 0;
}

/// LE TIERS PAYANT ARRÊTÉ D'UNE COMPAGNIE (Direction, 08/12/2026) : la fiche de la compagnie porte son statut contractuel (`statutContrat`) ; « suspendu » (impayés,
/// double validation Direction et Comptabilité) ou « résilié » arrête TOUTE nouvelle prise en charge à la date d'effet (`statutContratLe`, vide : dès maintenant) : à l'accueil,
/// à la caisse et à la pharmacie, la part de l'assureur passe au comptant et le refus est NOMMÉ (pas un bandeau). Les pièces déjà émises ne changent pas.
const String codeTiersPayantSuspendu = 'TIERS_PAYANT_SUSPENDU';
const String codeTiersPayantResilie = 'TIERS_PAYANT_RESILIE';
const String motifTiersPayantSuspendu = 'Tiers payant suspendu pour cet organisme — encaissement comptant requis';
const String motifTiersPayantResilie = 'Convention résiliée avec cet organisme — encaissement comptant requis';
const String gesteTiersPayantArrete = 'Encaisser au comptant : la prise en charge reprendra quand la compagnie sera réactivée (« Compagnies partenaires »).';

/// La fiche de la compagnie [compagnie] (code, à défaut raison sociale), archivée comprise, ou `null`.
Map<String, Object?>? compagnieDe(Iterable<Map<String, Object?>> assureurs, Object? compagnie) {
  final c = '${compagnie ?? ''}'.trim();
  if (c.isEmpty) return null;
  for (final a in assureurs) {
    if ('${a['code'] ?? ''}' == c) return a;
  }
  for (final a in assureurs) {
    if ('${a['nom'] ?? ''}' == c) return a;
  }
  return null;
}

/// Le tiers payant de [compagnie] est-il ARRÊTÉ au [date] ? Rend le refus nommé (code, motif, geste), ou `null` (compagnie active, sous surveillance, inconnue).
({String code, String motif, String geste})? tiersPayantArreteLe(Iterable<Map<String, Object?>> assureurs, Object? compagnie, String date) {
  final a = compagnieDe(assureurs, compagnie);
  if (a == null) return null;
  final st = '${a['statutContrat'] ?? ''}';
  if (st != 'suspendu' && st != 'resilie') return null;
  final le = '${a['statutContratLe'] ?? ''}';
  if (le.isNotEmpty && date.isNotEmpty && _jourEcrit(le).compareTo(_jourEcrit(date)) > 0) return null;
  return st == 'suspendu'
      ? (code: codeTiersPayantSuspendu, motif: motifTiersPayantSuspendu, geste: gesteTiersPayantArrete)
      : (code: codeTiersPayantResilie, motif: motifTiersPayantResilie, geste: gesteTiersPayantArrete);
}

final _debutDate = RegExp(r'^(\d{4}-\d{2}-\d{2})');

/// Le jour ÉCRIT quand la valeur commence par une date, sinon le jour local de l'instant (`jourDe` de parcours.js).
String _jourEcrit(String texte) =>
    _debutDate.firstMatch(texte)?.group(1) ?? _jourLocal(texte);

Map<String, Object?>? souscripteurDe(
    Map<String, Object?>? patient,
    List<Map<String, Object?>> couvertures,
    List<Map<String, Object?>> souscripteurs,
    String date, {int rang = 1}) {
  if (patient == null) return null;
  final c = couvertureALaDate(patient, couvertures, date, rang: rang);
  if (c == null) return null;
  final id = c['souscripteurId'];
  if (!_vrai(id)) return null;
  for (final s in souscripteurs) {
    if (s['id'] == id) return s;
  }
  return null;
}

/// LES GARANTIES SONT DATÉES (T13, 14/11/2026) : une garantie est une SÉRIE (souscripteur, catégorie, libellé normalisé) ; chaque changement de taux ou de plafond est une nouvelle ligne
/// de la série, qui porte sa `dateEffet` et son rang `version`. Une ligne sans `dateEffet` vaut « depuis l'ouverture » : la date que personne n'a saisie ne s'invente pas.
/// Une garantie de la compagnie (sans souscripteur) a pour clé `~` + le code de la compagnie.
///
/// LA GRILLE PROPRE D'UN ASSURÉ (décision de l'utilisateur du 11/12/2026) : une ligne qui porte `couvertureId` appartient à la grille de CETTE couverture ; sa série a pour clé `@` + la couverture.
String cleSerieGarantie(Map<String, Object?> g) => [
      _vrai(g['couvertureId'])
          ? '@${g['couvertureId']}'
          : _vrai(g['souscripteurId'])
              ? '${g['souscripteurId']}'
              : '~${g['assureur'] ?? ''}',
      '${g['categorie'] ?? ''}',
      normaliser(g['libelle'] ?? '').trim()
    ].join('|');

/// UNE version par série : la plus récente dont la date d'effet est atteinte au [jour] dit (une ligne sans date vaut « depuis l'ouverture ») ; l'ordre d'origine est conservé.
/// À date égale, la DERNIÈRE ligne saisie l'emporte (décision de la Direction du 16/11/2026) : une seconde saisie à la même date d'effet est une correction de la première, qui reste écrite.
/// « La dernière » se lit au rang `version` quand les deux le portent, sinon à l'ordre des fiches (un jeu d'avant le mécanisme qui portait deux fois la même garantie sans date).
List<Map<String, Object?>> garantiesEnVigueur(Iterable<Map<String, Object?>> lignes, String jour) {
  final parSerie = <String, ({Map<String, Object?> g, int i})>{};
  var i = -1;
  num rang(Map<String, Object?> g) => g['version'] is num ? g['version'] as num : -1;
  for (final g in lignes) {
    i++;
    final d = '${g['dateEffet'] ?? ''}';
    if (d.isNotEmpty && d.compareTo(jour) > 0) continue;
    final k = cleSerieGarantie(g), cur = parSerie[k];
    if (cur == null) {
      parSerie[k] = (g: g, i: i);
      continue;
    }
    final c = d.compareTo('${cur.g['dateEffet'] ?? ''}');
    // Date égale : la dernière saisie (rang le plus haut, à défaut la dernière dans l'ordre des fiches) prend la main.
    if (c > 0 || (c == 0 && rang(g) >= rang(cur.g))) parSerie[k] = (g: g, i: i);
  }
  final out = parSerie.values.toList()..sort((a, b) => a.i.compareTo(b.i));
  return [for (final x in out) x.g];
}

/// Garanties applicables : celles du souscripteur de la date, sinon celles de la compagnie (sans souscripteur), chacune dans sa VERSION EN VIGUEUR au [jour] de la pièce
/// (jamais la plus récente : une pièce émise garde la garantie sous laquelle elle a été émise).
///
/// Les lignes d'une GRILLE PROPRE D'ASSURÉ (`couvertureId`) ne sont jamais lues ici : voir [grilleAppliqueeDe].
List<Map<String, Object?>> garantiesDe(
    Map<String, Object?>? sous, List<Map<String, Object?>> garanties, {required String jour}) {
  if (sous == null) return const [];
  final toutes = garanties.where((g) => _actif(g) && !_vrai(g['couvertureId'])).toList();
  final propres =
      toutes.where((g) => g['souscripteurId'] == sous['id']).toList();
  // Un souscripteur qui porte sa propre grille la porte seule, même si aucune de ses versions n'est encore en vigueur à cette date : pas de repli sur la compagnie.
  if (propres.isNotEmpty) return garantiesEnVigueur(propres, jour);
  return garantiesEnVigueur(
      toutes.where((g) => !_vrai(g['souscripteurId']) && g['assureur'] == sous['assureur']), jour);
}

/// Les provenances d'une grille (11/12/2026).
const String provenanceGrilleAucune = 'aucune';
const String provenanceGrilleConvention = 'convention';
const String provenanceGrilleCompagnie = 'compagnie';
const String provenanceGrilleAssure = 'assure';

/// La grille retenue pour une couverture à une date, et d'où elle vient.
class GrilleRetenue {
  const GrilleRetenue(this.provenance, this.lignes);
  final String provenance;
  final List<Map<String, Object?>> lignes;
}

/// LA GRILLE PROPRE D'UNE COUVERTURE : ses lignes (`couvertureId`), une version par série, celle EN VIGUEUR au [jour] (jamais la plus récente).
List<Map<String, Object?>> grilleAssureDe(Map<String, Object?>? couverture, List<Map<String, Object?>> garanties, {required String jour}) {
  if (couverture == null || !_vrai(couverture['id'])) return const [];
  return garantiesEnVigueur(garanties.where((g) => _actif(g) && g['couvertureId'] == couverture['id']), jour);
}

/// LA GRILLE APPLIQUÉE (décision de l'utilisateur du 11/12/2026, PRD-M8-M9-grilles-par-patient §10 bis) : la convention du souscripteur, sinon la grille de la compagnie ;
/// la grille propre de l'assuré (portée par sa couverture) ne s'applique QUE s'il n'existe aucune autre grille à la date, et elle s'applique alors ENTIÈRE.
GrilleRetenue grilleAppliqueeDe(Map<String, Object?>? sous, Map<String, Object?>? couverture, List<Map<String, Object?>> garanties, {required String jour}) {
  final g = garantiesDe(sous, garanties, jour: jour);
  if (g.isNotEmpty) {
    final propre = garanties.any((x) => _actif(x) && !_vrai(x['couvertureId']) && sous != null && x['souscripteurId'] == sous['id']);
    return GrilleRetenue(propre ? provenanceGrilleConvention : provenanceGrilleCompagnie, g);
  }
  final a = grilleAssureDe(couverture, garanties, jour: jour);
  return a.isEmpty ? const GrilleRetenue(provenanceGrilleAucune, []) : GrilleRetenue(provenanceGrilleAssure, a);
}

/// CE QUE LA CAISSE LIT de la grille d'un patient à une date (bloc Synthèse et bloc Assurance, 11/12/2026) : la provenance, les lignes en vigueur, le motif quand aucune grille ne
/// s'applique (LE MÊME que celui que [repartir] pose sur les lignes), et la grille propre de l'assuré ÉCARTÉE parce qu'une autre grille existe (affichée « remplacée »).
class GrilleApplicable {
  const GrilleApplicable(
      {required this.provenance, this.lignes = const [], this.motif, this.souscripteur, this.couverture, this.grilleAssureEcartee = const []});
  final String provenance;
  final List<Map<String, Object?>> lignes;
  final String? motif;
  final Map<String, Object?>? souscripteur;
  final Map<String, Object?>? couverture;
  final List<Map<String, Object?>> grilleAssureEcartee;

  bool get existe => lignes.isNotEmpty;

  /// La date d'effet la plus récente des lignes en vigueur (AAAA-MM-JJ), ou `null` quand toutes valent « depuis l'ouverture ».
  String? get depuis {
    String? d;
    for (final l in lignes) {
      final x = '${l['dateEffet'] ?? ''}';
      if (x.isNotEmpty && (d == null || x.compareTo(d) > 0)) d = x;
    }
    return d;
  }
}

/// La grille applicable au [patient] à la [date] (voir [GrilleApplicable]).
GrilleApplicable grilleApplicable({
  required Map<String, Object?>? patient,
  required String date,
  List<Map<String, Object?>> couvertures = const [],
  List<Map<String, Object?>> souscripteurs = const [],
  List<Map<String, Object?>> garanties = const [],
  List<Map<String, Object?>> assureurs = const [],
}) {
  final jour = _jourEcrit(date);
  final couverture = couvertureALaDate(patient, couvertures, date);
  final sous = souscripteurDe(patient, couvertures, souscripteurs, date);
  final retenue = grilleAppliqueeDe(sous, couverture, garanties, jour: jour);
  final motif = _motifAvantGrille(patient, couverture, sous, retenue, date, couvertures, assureurs, 1);
  final propre = grilleAssureDe(couverture, garanties, jour: jour);
  return GrilleApplicable(
    provenance: motif == null ? retenue.provenance : provenanceGrilleAucune,
    lignes: motif == null ? retenue.lignes : const [],
    motif: motif?.motif,
    souscripteur: sous,
    couverture: couverture,
    grilleAssureEcartee: retenue.provenance == provenanceGrilleAssure ? const [] : propre,
  );
}

/// Le motif COMMUN à toutes les lignes quand la grille ne peut pas s'appliquer (non assuré, tiers payant arrêté, couverture suspendue, carte non valide, sans souscripteur ni grille
/// propre, convention non saisie), ou `null` : la grille s'applique ligne à ligne.
({String motif, String? refus})? _motifAvantGrille(Map<String, Object?>? patient, Map<String, Object?>? couverture, Map<String, Object?>? sous, GrilleRetenue retenue,
    String date, List<Map<String, Object?>> couvertures, List<Map<String, Object?>> assureurs, int rang) {
  if (rang == 1 ? (patient == null || !_vrai(patient['assureur'])) : couverture == null) {
    return (motif: rang == 1 ? 'Patient non assuré' : 'Aucune assurance complémentaire à la date du soin', refus: null);
  }
  final arret = assureurs.isEmpty ? null : tiersPayantArreteLe(assureurs, couverture?['assureur'] ?? (rang == 1 ? (patient?['assureur']) : null), date);
  if (arret != null) return (motif: arret.motif, refus: arret.code);
  final valide = carteValide(patient, couvertures, date, rang: rang);
  if (!valide && couverture != null && couvertureSuspendueLe(couverture, date)) {
    return (motif: 'Couverture suspendue par la compagnie${_vrai(couverture['suspendueMotif']) ? ' (${couverture['suspendueMotif']})' : ''}', refus: null);
  }
  if (!valide) return (motif: 'Carte non valide à la date de facturation', refus: null);
  // La grille propre de l'assuré tient lieu de convention quand il n'y en a aucune (11/12/2026) : « non rattaché » ne vaut que sans elle.
  if (sous == null && retenue.provenance != provenanceGrilleAssure) return (motif: 'Assuré non rattaché à un souscripteur', refus: null);
  if (retenue.lignes.isEmpty) return (motif: 'Convention non saisie pour ${sous!['nom']}', refus: null);
  return null;
}

// --- proximité de libellés ---------------------------------------------------------------------------------------------
const _accents = {
  'à': 'a',
  'á': 'a',
  'â': 'a',
  'ã': 'a',
  'ä': 'a',
  'å': 'a',
  'ç': 'c',
  'è': 'e',
  'é': 'e',
  'ê': 'e',
  'ë': 'e',
  'ì': 'i',
  'í': 'i',
  'î': 'i',
  'ï': 'i',
  'ñ': 'n',
  'ò': 'o',
  'ó': 'o',
  'ô': 'o',
  'õ': 'o',
  'ö': 'o',
  'ù': 'u',
  'ú': 'u',
  'û': 'u',
  'ü': 'u',
  'ý': 'y',
  'ÿ': 'y',
};

List<String> _mots(Object? t) {
  final s = ('${t ?? ''}')
      .toLowerCase()
      .split('')
      .map((c) => _accents[c] ?? c)
      .join();
  return s.split(RegExp(r'[^a-z0-9]+'));
}

int _proximite(Object? a, Object? b) {
  final ma = _mots(a).where((m) => m.length > 3);
  final mb = _mots(b).where((m) => m.length > 3).toList();
  var n = 0;
  for (final m in ma) {
    if (mb.contains(m)) n++;
  }
  return n;
}

String? _contient(Object? liste, Object? texte) {
  if (liste is! List || liste.isEmpty || !_vrai(texte)) return null;
  final t = '$texte'.toLowerCase();
  for (final e in liste) {
    final s = '$e'.toLowerCase();
    if (t.contains(s) || s.contains(t)) return '$e';
  }
  return null;
}

/// « Vrai » au sens de JavaScript pour les valeurs de fiche : null, '', 0 et false ne comptent pas.
bool _vrai(Object? v) => v != null && v != '' && v != 0 && v != false;

String _texteJs(Object? v) =>
    v is double && v == v.truncateToDouble() ? v.toInt().toString() : '$v';

double _montant(Object? v) => nombreOuZero(v);

/// `PR.repartir(patient, lignes, {date})`. `lignes` : `{libelle, categorie, montant, accordObtenu}`, et, pour la cascade (06/12/2026), `{code?, regime?, service?, quantite?}`.
/// Le plafond « par acte » ou « par jour » se compte PAR UNITÉ : il est multiplié par la quantité de la ligne (trois nuits = trois plafonds) ; l'excédent bascule en part patient.
Repartition repartir({
  required Map<String, Object?>? patient,
  required List<Map<String, Object?>> lignes,
  required String date,
  List<Map<String, Object?>> couvertures = const [],
  List<Map<String, Object?>> souscripteurs = const [],
  List<Map<String, Object?>> garanties = const [],
  int rang = 1,
  List<Map<String, Object?>> assureurs = const [],
}) {
  // [rang] 2 : la répartition de l'assurance COMPLÉMENTAIRE, sur la base que l'appelant passe en `montant` (le ticket modérateur laissé par la principale).
  final sous = souscripteurDe(patient, couvertures, souscripteurs, date, rang: rang);
  final valide = carteValide(patient, couvertures, date, rang: rang);
  final couverture = couvertureALaDate(patient, couvertures, date, rang: rang);
  // LA GRILLE APPLIQUÉE (11/12/2026) : convention, sinon compagnie, sinon la grille propre de l'assuré (rang 1 seulement : aucune grille propre pour la complémentaire).
  final retenue = rang == 1
      ? grilleAppliqueeDe(sous, couverture, garanties, jour: _jourEcrit(date))
      : (() {
          final g = garantiesDe(sous, garanties, jour: _jourEcrit(date));
          return GrilleRetenue(g.isEmpty ? provenanceGrilleAucune : provenanceGrilleConvention, g);
        })();
  final grille = retenue.lignes;
  final regles = <RegleAppliquee?>[];
  // [assureurs] (Direction, 08/12/2026) : les fiches des compagnies ; une compagnie au tiers payant ARRÊTÉ (suspendu, résilié) ne prend plus rien en charge.
  final avantGrille = _motifAvantGrille(patient, couverture, sous, retenue, date, couvertures, assureurs, rang);

  final detail = lignes.map((l) {
    regles.add(null);
    final montant = _montant(l['montant']);
    final categorie = _vrai(l['categorie']) ? '${l['categorie']}' : 'autre';
    final base = <String, Object?>{
      'libelle': l['libelle'],
      'categorie': categorie,
      'montant': montant,
      'partAssureur': 0,
      'partPatient': montant,
      'taux': 0,
      'plafond': null,
      'garantie': null,
    };
    Map<String, Object?> avec(Map<String, Object?> extra) =>
        {...base, ...extra};

    if (avantGrille != null) return avec({'motif': avantGrille.motif, if (avantGrille.refus != null) 'refus': avantGrille.refus});

    // Les exclusions et les accords préalables sont ceux de la CONVENTION : la grille propre de l'assuré s'applique entière, sans rien emprunter (11/12/2026).
    final conv = retenue.provenance == provenanceGrilleAssure ? null : sous;
    final exclu = _contient(conv?['actesExclus'], l['libelle']) ??
        _contient(conv?['produitsExclus'], l['libelle']);
    if (exclu != null)
      return avec({'motif': 'Exclu de la convention : $exclu', 'exclu': true});

    final accord = _contient(conv?['accordPrealable'], l['libelle']);
    if (accord != null && !_vrai(l['accordObtenu'])) {
      return avec({
        'motif': 'Accord préalable requis et non obtenu : $accord',
        'accordRequis': accord
      });
    }

    // LE TAUX SAISI À LA CAISSE (décision de l'utilisateur du 10/12/2026) : le caissier peut changer LIBREMENT le taux d'une ligne (0 à 100 %, décimales permises), sans
    // validation ; il remplace le taux du barème pour cette ligne seulement (le barème n'est jamais modifié) ; le plafond de la garantie continue de s'appliquer.
    final saisi = lireTauxSaisi(l['tauxSaisi']);
    final regle = regleCascade(grille, l, categorie: categorie);
    if (regle == null) {
      if (saisi == null) {
        return avec(
            {'motif': 'Aucune garantie pour la catégorie « $categorie »'});
      }
      final couvertLibre = arrondiJs(montant * saisi / 100);
      return avec({
        'partAssureur': couvertLibre,
        'partPatient': montant - couvertLibre,
        'taux': saisi,
        'tauxSaisi': saisi,
        'tauxBareme': 0,
        'motif': 'Taux saisi à la caisse — ${texteTaux(saisi)} % (aucune garantie pour la catégorie « $categorie »)',
      });
    }
    regles[regles.length - 1] = regle;
    final g = regle.garantie;

    final tauxBareme = _vrai(g['taux']) ? (g['taux'] as num).toDouble() : 0.0;
    final taux = saisi ?? tauxBareme;
    var couvert = arrondiJs(montant * taux / 100);
    final tauxTexte = _texteJs(g['taux'] is num ? (g['taux'] as num).toDouble() : g['taux']);
    var motif = saisi != null
        ? 'Taux saisi à la caisse — ${texteTaux(saisi)} % (barème : ${tauxTexte.isEmpty ? '0' : tauxTexte} %, ${regle.niveau.libelle.toLowerCase()} ${g['libelle'] ?? ''})'.replaceAll(' )', ')')
        : switch (regle.niveau.code) {
            'categorie' => 'Garantie ${g['libelle']} — $tauxTexte %',
            'defaut' => '${regle.niveau.libelle} — $tauxTexte %',
            _ => '${regle.niveau.libelle} ${g['libelle']} — $tauxTexte %',
          };
    final plafond = g['plafond'] as num?;
    final unite = g['unitePlafond'];
    // Le plafond par acte ou par jour vaut POUR CHAQUE unité de la ligne ; les autres unités (par an, par personne) plafonnent la ligne.
    final q = (unite == 'acte' || unite == 'jour') && _montant(l['quantite']) > 0 ? _montant(l['quantite']) : 1.0;
    if (plafond != null && couvert > plafond * q) {
      couvert = plafond * q;
      motif +=
          ', plafonnée à ${money(plafond, avecDevise: false)}${_vrai(unite) ? ' ${_unitesPlafond[unite] ?? unite}' : ''}${q != 1 ? ' × ${_texteJs(q)}' : ''}';
    }
    return avec({
      'partAssureur': couvert,
      'partPatient': montant - couvert,
      'taux': saisi ?? g['taux'],
      if (saisi != null) 'tauxSaisi': saisi,
      if (saisi != null) 'tauxBareme': g['taux'] ?? 0,
      'plafond': g['plafond'],
      'garantie': g['libelle'],
      'motif': motif
    });
  }).toList();

  double somme(String cle) =>
      detail.fold(0.0, (a, x) => a + nombreOuZero(x[cle]));
  return Repartition(
    lignes: detail,
    regles: regles,
    couvertureId: couverture == null || !_vrai(couverture['id']) ? null : '${couverture['id']}',
    assureur: couverture == null || !_vrai(couverture['assureur']) ? null : '${couverture['assureur']}',
    souscripteurId: sous == null ? null : '${sous['id']}',
    carteValide: valide,
    grilleSaisie: grille.isNotEmpty,
    provenanceGrille: retenue.provenance,
    total: somme('montant'),
    partAssureur: somme('partAssureur'),
    partPatient: somme('partPatient'),
  );
}

// --- le taux saisi à la caisse (décision de l'utilisateur du 10/12/2026) -------------------------------------------------------------------

/// Le refus d'un taux saisi hors bornes ou illisible.
const String codeTauxSaisiInvalide = 'TAUX_SAISI_INVALIDE';

/// Le taux saisi d'une ligne, lu (nombre ou texte « 72,5 ») : un nombre de 0 à 100, décimales permises ; `null` s'il n'y en a pas ou s'il est hors bornes (le barème s'applique alors).
double? lireTauxSaisi(Object? v) {
  if (v == null || v == '' || v == false) return null;
  final n = v is num ? v.toDouble() : double.tryParse('$v'.trim().replaceAll(RegExp(r'[\s  %]'), '').replaceAll(',', '.'));
  if (n == null || n.isNaN || n < 0 || n > 100) return null;
  return n;
}

/// Le contrôle de la saisie du taux d'une ligne (l'écran l'appelle AVANT de poser le taux) : `null` si le texte est un taux de 0 à 100 %, le refus nommé sinon. Vide : rien à refuser
/// (le barème reprend la ligne).
({String code, String motif, String geste})? refusTauxSaisi(Object? saisie) {
  final t = '${saisie ?? ''}'.trim();
  if (t.isEmpty) return null;
  if (lireTauxSaisi(t) != null) return null;
  return (code: codeTauxSaisiInvalide, motif: 'Le taux « $t » n’est pas un pourcentage de 0 à 100.', geste: 'Saisir un taux de 0 à 100 % (décimales permises, ex. 72,5), ou vider le champ pour reprendre le barème.');
}

/// LA TRACE d'un changement de taux (RG-12) : qui, quand, l'ancien et le nouveau taux, la ligne. [ancien] : le taux en vigueur avant (barème ou saisie précédente) ; [nouveau] :
/// `null` quand la saisie est retirée (retour au barème).
Map<String, Object?> traceTauxSaisi({required Object? designation, required num? ancien, required num? nouveau, required String par, required String le}) => {
      'designation': designation,
      'ancienTaux': ancien,
      'nouveauTaux': nouveau,
      'par': par,
      'le': le,
    };

/// La mention « taux saisi » d'une ligne (récapitulatif de la prise en charge, pièce imprimée) : `null` quand la ligne suit le barème.
String? mentionTauxSaisi(Map<String, Object?> ligne) {
  final s = lireTauxSaisi(ligne['tauxSaisi']);
  if (s == null) return null;
  final b = ligne['tauxBareme'];
  return 'taux saisi ${texteTaux(s)} %${b == null ? '' : ' (barème ${(b is num ? texteTaux(b) : b)} %)'}';
}

/// Un taux en clair, à la française : « 72,5 », « 80 » (jamais « 72.5 »).
String texteTaux(num v) => v == v.truncateToDouble() ? '${v.toInt()}' : '$v'.replaceAll('.', ',');
