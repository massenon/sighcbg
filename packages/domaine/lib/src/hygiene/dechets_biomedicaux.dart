/// DÉCHETS BIOMÉDICAUX (DASRI, M10, écran `m10-dechets-biomedicaux`, demande de la Direction du 11/12/2026).
///
/// Un BORDEREAU (DASRI-AAAA-NNNNN) trace une collecte d'un service : les PESÉES par type (boîtes à objets piquants, coupants et tranchants ; déchets mous
/// infectieux ; pièces anatomiques et placentas ; déchets chimiques et pharmaceutiques), la DURÉE DE STOCKAGE depuis la collecte (alerte à 24, 48 et 72 h,
/// seuils proposés à valider) et la FILIÈRE de traitement : l'incinérateur de la clinique (cycle, température, combustible, cendres) ou un PRESTATAIRE agréé
/// (pris parmi les fournisseurs, avec son numéro d'enlèvement).
///
/// Le DÉCOMPTE des lots enlevés par un prestataire multiplie le poids par le TARIF AU KILO que la clinique SAISIT (aucun tarif n'est écrit ici) ; il prépare
/// un bon de décaissement, et le décaissement de ce bon marque les lots payés.
///
/// Fonctions PURES ; un refus se nomme (code, motif, geste). Un bordereau ne se supprime pas (RG-14) ; traité, il ne se modifie plus.
library;

import '../hospitalisation/hos_passerelles.dart' show RefusHosMat;
import '../numerotation/numerotation.dart' show numeroSuivant;
import '../parametres/parametres.dart' show DefinitionParametre, TypeParametre;

typedef FicheDasri = Map<String, Object?>;

String _t(Object? v) => '${v ?? ''}'.trim();
double _n(Object? v) => v is num ? v.toDouble() : (double.tryParse(_t(v).replaceAll(',', '.').replaceAll(' ', '')) ?? 0);
bool _archive(FicheDasri f) => f['statut'] == 'archive' || f['archive'] == true;

// ---------------------------------------------------------------------------------------------------------------------------------------------
// RÉFÉRENTIELS
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Les types de déchets et le champ de pesée de chacun. Les déchets chimiques se mesurent en kg OU en litres (`uniteChimiques`).
const List<({String code, String libelle, String champ})> dasriTypes = [
  (code: 'pct', libelle: 'Objets piquants, coupants, tranchants (boîtes)', champ: 'kgPct'),
  (code: 'mous', libelle: 'Déchets mous infectieux', champ: 'kgMous'),
  (code: 'anatomiques', libelle: 'Pièces anatomiques et placentas', champ: 'kgAnatomiques'),
  (code: 'chimiques', libelle: 'Déchets chimiques et pharmaceutiques', champ: 'qteChimiques'),
];

const String dasriCollecte = 'collecte';
const String dasriAttenteEnlevement = 'attente_enlevement';
const String dasriTraite = 'traite';

const List<({String code, String libelle})> dasriStatuts = [
  (code: dasriCollecte, libelle: 'Collecté'),
  (code: dasriAttenteEnlevement, libelle: 'En attente d’enlèvement'),
  (code: dasriTraite, libelle: 'Traité / incinéré'),
];

String dasriLibelleStatut(String c) => dasriStatuts.where((e) => e.code == c).map((e) => e.libelle).firstOrNull ?? c;

const String dasriFiliereIncinerateur = 'incinerateur';
const String dasriFilierePrestataire = 'prestataire';

const List<({String code, String libelle})> dasriFilieres = [
  (code: dasriFiliereIncinerateur, libelle: 'Incinérateur de la clinique'),
  (code: dasriFilierePrestataire, libelle: 'Prestataire agréé (enlèvement)'),
];

String dasriLibelleFiliere(String c) => dasriFilieres.where((e) => e.code == c).map((e) => e.libelle).firstOrNull ?? c;

/// Les seuils d'alerte de la durée de stockage, en heures (proposition à valider par le service d'hygiène).
/// Clé du réglage daté des seuils d'alerte de stockage (heures depuis la collecte), écrits « 24,48,72 » : trois paliers croissants. Proposition à valider par
/// la Direction ; se règle par une nouvelle version datée (Paramètres), sans toucher aux bordereaux déjà saisis.
const String dasriCleSeuilsStockage = 'rh.dasri.seuilsStockageHeures';
const String dasriSeuilsStockageSemence = '24,48,72';

/// Les seuils en vigueur d'après la valeur lue en base ; illisible, vide, non croissant ou non positif : la semence.
List<int> dasriSeuilsDe(Object? valeur) {
  final t = valeur is List ? valeur.map((x) => '$x').join(',') : _t(valeur);
  List<int>? lire(String x) {
    final l = [
      for (final p in x.split(RegExp(r'[,;]')))
        if (p.trim().isNotEmpty) int.tryParse(p.trim())
    ];
    if (l.isEmpty || l.any((v) => v == null || v <= 0)) return null;
    final b = l.cast<int>();
    for (var i = 1; i < b.length; i++) {
      if (b[i] <= b[i - 1]) return null;
    }
    return b;
  }

  return lire(t) ?? lire(dasriSeuilsStockageSemence)!;
}

/// Les seuils par défaut (la semence), pour un appel sans réglage lu.
final List<int> dasriSeuilsStockageHeures = dasriSeuilsDe(null);

/// Le réglage daté, versé au registre des paramètres (definitions.dart).
List<DefinitionParametre> dasriDefinitionsParametres() => const [
      DefinitionParametre(
        cle: dasriCleSeuilsStockage,
        famille: 'rh',
        type: TypeParametre.texte,
        defaut: dasriSeuilsStockageSemence,
        libelle: 'Déchets biomédicaux : seuils d’alerte de stockage (heures)',
        aide:
            'Les paliers d’alerte d’un bordereau DASRI non traité, en heures depuis la collecte, séparés par des virgules (« 24,48,72 ») et croissants. Le dernier palier passe l’alerte en rouge. Une valeur illisible retombe sur 24, 48 et 72 h. Se règle par une nouvelle version datée.',
        source: 'Proposition à valider par la Direction : aucun document remis ne fixe la durée de stockage des DASRI',
        branche: true,
        appliquePar: 'Registre des déchets biomédicaux (m10-dechets-biomedicaux)',
      ),
    ];

/// Le numéro suivant de la série `rh.bordereaux-dasri` (DASRI-AAAA-NNNNN, remise à un chaque année).
String dasriNumeroSuivant(String date, Iterable<FicheDasri> existants) => numeroSuivant('rh.bordereaux-dasri', date: date, existants: existants);

// ---------------------------------------------------------------------------------------------------------------------------------------------
// LECTURES
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// L'état d'un bordereau, lu de ses dates : traité, sinon en attente d'enlèvement (filière prestataire), sinon collecté.
String dasriEtat(FicheDasri b) {
  if (_t(b['traiteLe']).isNotEmpty) return dasriTraite;
  if (_t(b['filiere']) == dasriFilierePrestataire) return dasriAttenteEnlevement;
  return dasriCollecte;
}

/// Le POIDS en kg d'un bordereau : la somme des pesées en kg (les déchets chimiques n'y entrent que mesurés en kg).
double dasriPoidsKg(FicheDasri b) => _n(b['kgPct']) + _n(b['kgMous']) + _n(b['kgAnatomiques']) + (_t(b['uniteChimiques']) == 'L' ? 0 : _n(b['qteChimiques']));

/// Les types présents (pesée non nulle), en libellés courts, pour la colonne « Type ».
List<String> dasriTypesPresents(FicheDasri b) => [
      if (_n(b['kgPct']) > 0 || _n(b['nbBoitesPct']) > 0) 'PCT',
      if (_n(b['kgMous']) > 0) 'Mous',
      if (_n(b['kgAnatomiques']) > 0) 'Anatomiques',
      if (_n(b['qteChimiques']) > 0) 'Chimiques',
    ];

/// La durée de stockage en heures (collecte → traitement, ou → [maintenant] tant que le lot n'est pas traité).
int dasriHeuresStockage(FicheDasri b, DateTime maintenant) {
  final debut = DateTime.tryParse(_t(b['collecteLe']));
  if (debut == null) return 0;
  final fin = DateTime.tryParse(_t(b['traiteLe'])) ?? maintenant;
  final h = fin.difference(debut).inHours;
  return h < 0 ? 0 : h;
}

/// Le NIVEAU d'alerte de stockage d'un lot NON traité : 0 (aucune), 1 (≥ 24 h), 2 (≥ 48 h), 3 (≥ 72 h). Un lot traité n'alerte plus.
int dasriNiveauAlerte(FicheDasri b, DateTime maintenant, {List<int>? seuils}) {
  seuils ??= dasriSeuilsStockageHeures;
  if (dasriEtat(b) == dasriTraite) return 0;
  final h = dasriHeuresStockage(b, maintenant);
  var niv = 0;
  for (var i = 0; i < seuils.length; i++) {
    if (h >= seuils[i]) niv = i + 1;
  }
  return niv;
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// SAISIE ET TRAITEMENT
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Le refus d'une SAISIE de bordereau, ou `null` : service, au moins une pesée, quantités positives, unité des chimiques, filière (et prestataire si la
/// filière l'exige).
RefusHosMat? dasriRefusSaisie(FicheDasri v) {
  if (_t(v['service']).isEmpty) return const RefusHosMat('DASRI_SERVICE', 'Le bordereau ne dit pas quel service a produit les déchets.', 'Choisir le service.');
  for (final c in const ['nbBoitesPct', 'kgPct', 'kgMous', 'kgAnatomiques', 'qteChimiques']) {
    if (_n(v[c]) < 0) return const RefusHosMat('DASRI_NEGATIF', 'Une pesée ne peut pas être négative.', 'Corriger la pesée.');
  }
  if (dasriTypesPresents(v).isEmpty) return const RefusHosMat('DASRI_VIDE', 'Le bordereau ne porte aucune pesée.', 'Saisir au moins une pesée.');
  if (_n(v['nbBoitesPct']) > 0 && _n(v['kgPct']) <= 0) {
    return const RefusHosMat('DASRI_PCT_POIDS', 'Les boîtes PCT sont comptées sans leur poids.', 'Peser les boîtes et saisir le poids en kg.');
  }
  if (_n(v['qteChimiques']) > 0 && !const {'kg', 'L'}.contains(_t(v['uniteChimiques']))) {
    return const RefusHosMat('DASRI_UNITE', 'Les déchets chimiques n’ont pas d’unité.', 'Choisir kg ou L.');
  }
  final f = _t(v['filiere']);
  if (f.isEmpty) return const RefusHosMat('DASRI_FILIERE', 'Le bordereau ne dit pas où vont les déchets.', 'Choisir l’incinérateur ou un prestataire.');
  if (f == dasriFilierePrestataire && _t(v['prestataire']).isEmpty) {
    return const RefusHosMat('DASRI_PRESTATAIRE', 'La filière « prestataire » ne nomme pas le prestataire.', 'Choisir le prestataire parmi les fournisseurs.');
  }
  return null;
}

/// Le refus du TRAITEMENT d'un bordereau, ou `null`. Incinérateur : numéro de cycle et température ; prestataire : numéro d'enlèvement.
RefusHosMat? dasriRefusTraitement(FicheDasri b, FicheDasri v) {
  if (dasriEtat(b) == dasriTraite) return const RefusHosMat('DASRI_DEJA_TRAITE', 'Le bordereau est déjà traité.', 'Aucun geste à faire.');
  if (_t(b['filiere']) == dasriFiliereIncinerateur) {
    if (_t(v['cycle']).isEmpty) return const RefusHosMat('DASRI_CYCLE', 'L’incinération ne porte pas son numéro de cycle.', 'Saisir le numéro de cycle.');
    if (_n(v['temperature']) <= 0) return const RefusHosMat('DASRI_TEMPERATURE', 'L’incinération ne porte pas sa température.', 'Saisir la température atteinte (°C).');
  } else if (_t(v['numeroEnlevement']).isEmpty) {
    return const RefusHosMat('DASRI_ENLEVEMENT', 'L’enlèvement ne porte pas le numéro du prestataire.', 'Saisir le numéro d’enlèvement.');
  }
  return null;
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// DÉCOMPTE ET LIEN AU BON DE DÉCAISSEMENT
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Les lots À PAYER d'un prestataire : traités par lui (filière prestataire), non archivés, sans bon de décaissement lié.
List<FicheDasri> dasriLotsAPayer(Iterable<FicheDasri> bordereaux, String prestataire) => [
      for (final b in bordereaux)
        if (!_archive(b) && _t(b['filiere']) == dasriFilierePrestataire && _t(b['prestataire']) == prestataire && dasriEtat(b) == dasriTraite && _t(b['bdNumero']).isEmpty) b
    ];

typedef DasriDecompte = ({List<FicheDasri> lots, double poidsKg, int montantHt, String motif});

/// Le DÉCOMPTE d'un prestataire : poids total × [tarifKg] SAISI par la clinique. Refusé sans lot ou sans tarif (jamais un tarif supposé).
({DasriDecompte? decompte, RefusHosMat? refus}) dasriDecompte(Iterable<FicheDasri> bordereaux, String prestataire, Object? tarifKg) {
  if (prestataire.trim().isEmpty) return (decompte: null, refus: const RefusHosMat('DASRI_DECOMPTE_PRESTATAIRE', 'Le décompte ne nomme pas le prestataire.', 'Choisir le prestataire.'));
  final lots = dasriLotsAPayer(bordereaux, prestataire);
  if (lots.isEmpty) {
    return (decompte: null, refus: RefusHosMat('DASRI_DECOMPTE_VIDE', 'Aucun lot traité de $prestataire n’attend de paiement.', 'Constater l’enlèvement des lots d’abord.'));
  }
  final t = _n(tarifKg);
  if (t <= 0) {
    return (decompte: null, refus: const RefusHosMat('DASRI_TARIF', 'Le tarif au kilo n’est pas saisi.', 'Saisir le tarif convenu avec le prestataire.'));
  }
  final poids = lots.fold<double>(0, (a, b) => a + dasriPoidsKg(b));
  final dates = [for (final b in lots) _t(b['date'])]..sort();
  final periode = dates.first == dates.last ? 'du ${dates.first}' : 'du ${dates.first} au ${dates.last}';
  return (
    decompte: (
      lots: lots,
      poidsKg: poids,
      montantHt: (poids * t).round(),
      motif: 'Enlèvement des déchets biomédicaux ${lots.length} bordereau(x) $periode (${poids.toStringAsFixed(1)} kg)',
    ),
    refus: null,
  );
}

/// Les numéros des bordereaux couverts par un bon de décaissement (champ `dasriNumeros` du bon).
List<String> dasriNumerosDuBon(Map<String, Object?> bon) => [for (final x in (bon['dasriNumeros'] is List ? bon['dasriNumeros'] as List : const [])) _t(x)];

typedef DasriIndicateurs = ({int nb, double poidsKg, int enStockage, int alertes, int aPayer});

/// Les indicateurs de l'écran sur les bordereaux [rows] retenus par les filtres.
DasriIndicateurs dasriIndicateurs(Iterable<FicheDasri> rows, DateTime maintenant, {List<int>? seuils}) {
  var nb = 0, stock = 0, alertes = 0, aPayer = 0;
  var poids = 0.0;
  for (final b in rows) {
    nb++;
    poids += dasriPoidsKg(b);
    if (dasriEtat(b) != dasriTraite) stock++;
    if (dasriNiveauAlerte(b, maintenant, seuils: seuils) >= 1) alertes++;
    if (_t(b['filiere']) == dasriFilierePrestataire && dasriEtat(b) == dasriTraite && _t(b['bdNumero']).isEmpty) aPayer++;
  }
  return (nb: nb, poidsKg: poids, enStockage: stock, alertes: alertes, aPayer: aPayer);
}
