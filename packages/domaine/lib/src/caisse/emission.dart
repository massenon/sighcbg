/// ÉMISSION DE FACTURE — port de `enregistrer()` et de `totaux()` de `m8-facturation` (prototype_html/assets/js/modules/m8-facturation.js).
///
/// L'écran de la maquette garde ces règles dans sa fermeture ; elles sont ici sans écran ni magasin : le poste, le mobile
/// de secours et la mère appellent la MÊME décision. Les vecteurs (`test/vecteurs/emission.json`) sont engendrés en
/// PILOTANT l'écran réel (`build/vecteurs-emission.js`), jamais écrits à la main.
///
/// Pourquoi DEUX pièces pour un assuré (`-A` couvert, `-B` non couvert) :
///   · les lignes couvertes se réclament à l'assureur (relevé, facture mensuelle — contestable ligne à ligne) ;
///   · les lignes qu'aucune compagnie ne couvre (certificats hors SOS, planification familiale, exclus de la convention)
///     ne regardent que le patient : les mêler à la pièce de l'assureur rendrait la créance indémontrable le jour du litige ;
///   · la base MECeF ne porte que la part réglée par le patient (exigence écrite du cahier de charge).
/// Un patient non assuré, ou dont toutes les lignes sont du même côté, reçoit UNE pièce sans suffixe.
///
/// Corrigé dans la maquette PUIS porté le 31/10/2026 (docs/architecture/ECARTS-MAQUETTE.md, E6, décision B10) : le millésime du numéro est lu sur la
/// DATE de la pièce (plus de « FN-2026- » en dur) et le rang est celui de la série de l'année, non le nombre total de factures.
library;

import '../format/js.dart';
import 'prise_en_charge.dart';
import '../numerotation/numerotation.dart';

/// Refus NOMMÉ d'une saisie ou d'une émission : `motif` s'affiche tel quel (RG-03, lignes manquantes…).
class RefusEmission implements Exception {
  const RefusEmission(this.code, this.motif, {this.geste});
  final String code;
  final String motif;

  /// Le geste qui corrige, quand le refus en connaît un.
  final String? geste;
  @override
  String toString() => motif;
}

bool _vrai(Object? v) => v != null && v != '' && v != 0 && v != false;
double _n(Object? v) => nombreOuZero(v);

/// `categorieDe(nature, designation, article)` : la catégorie de garantie décide du taux appliqué.
String categorieLigne(String nature, String? designation, {String? secteur}) {
  final d = designation ?? '';
  if (nature == 'analyse') return 'analyse';
  if (nature == 'hospitalisation') return 'hospitalisation';
  // Un CONSOMMABLE a sa PROPRE catégorie de garantie (Direction, 23/11/2026 : « créer une catégorie Consommable distincte ») : son taux de couverture se règle séparément, par assureur,
  // dans la convention (garantie de catégorie « consommable ») ; sans garantie saisie, il n'est pas couvert et la ligne le dit (« Aucune garantie pour la catégorie »).
  if (nature == 'consommable') return 'consommable';
  if (nature == 'medicament') {
    return RegExp('vitamin|fortifiant', caseSensitive: false).hasMatch(d)
        ? 'vitamine'
        : 'medicament';
  }
  if (nature == 'acte' && secteur != null && secteur.isNotEmpty) {
    bool a(String motif) =>
        RegExp(motif, caseSensitive: false).hasMatch(secteur);
    if (a('Imagerie')) return 'imagerie';
    if (a('Maternité')) return 'maternite';
    if (a('Chirurgie')) {
      return RegExp('[Cc]onsultation').hasMatch(d) ? 'consultation' : 'chirurgie';
    }
    if (a('Hospitalisation')) return 'hospitalisation';
    if (a('Médecine générale')) {
      return RegExp('[Cc]ertificat').hasMatch(d) ? 'certificat' : 'consultation';
    }
    if (a('Soins')) return 'soin';
  }
  if (RegExp('consultation', caseSensitive: false).hasMatch(d)) {
    return 'consultation';
  }
  if (RegExp('ambulance', caseSensitive: false).hasMatch(d)) return 'ambulance';
  return 'autre';
}

/// Le refus d'un article SANS PRIX à la composition (décision AM de la Direction, 23/11/2026, qui REMPLACE la décision locale du 16/11/2026 « prix à valoriser » : caisse manuelle, vente de la
/// pharmacie et prescription) : aucune ligne n'est créée sans prix.
const String codeArticleSansPrix = 'ARTICLE_SANS_PRIX';

/// « PLUS AUCUN MONTANT NUL » (arbitrage du 16/11/2026) : une ligne dont le prix unitaire est absent ou nul se REFUSE en le disant « prix à définir » : ni zéro, ni prix valorisé à la place de la Direction.
/// La gratuité passe par la remise motivée ou la prise en charge du personnel, jamais par un prix à 0. Rend le refus, ou `null`. À appeler AVANT [ligneSaisie] par l'écran qui propose un prix.
RefusEmission? refusPrixADefinir(String designation, Object? prixUnitaire) {
  final prix = prixUnitaire is num ? prixUnitaire : num.tryParse('${prixUnitaire ?? ''}'.replaceAll(',', '.'));
  if (prix != null && prix > 0) return null;
  return RefusEmission(codeArticleSansPrix,
      'Article sans prix : « $designation » n’a pas de prix en vigueur. Une ligne ne se compose jamais sans prix ni à 0 ; l’article se tarife (« Référentiel produits » pour un médicament, « Tarifs et prix » pour une prestation), puis se compose.',
      geste: 'Tarifer la prestation, ou choisir une prestation tarifée.');
}

/// L'ajout d'une prestation à la facture (bouton « Ajouter »). Lève [RefusEmission] — la ligne n'est alors PAS ajoutée.
/// [dejaSurLaFacture] : quantité du même médicament déjà posée sur la pièce ; [stockDetail] : disponible en pharmacie.
Map<String, Object?> ligneSaisie({
  required String nature,
  required String designation,
  required num quantite,
  required num prixUnitaire,
  String? produitId,
  String? secteur,
  num remise = 0,
  String typeRemise = 'pct',
  String? motifRemise,
  num? stockDetail,
  num dejaSurLaFacture = 0,
}) {
  if (nature == 'libre' && designation.trim().isEmpty) {
    throw const RefusEmission('DESIGNATION_VIDE', 'Saisir une désignation.');
  }
  final q = _n(quantite), prix = _n(prixUnitaire);
  if (q <= 0) {
    throw const RefusEmission(
        'QUANTITE_NULLE', 'La quantité doit être positive.');
  }
  if (produitId != null && stockDetail != null && q + dejaSurLaFacture > stockDetail) {
    throw RefusEmission('RG03_STOCK',
        'Stock insuffisant en pharmacie (${_texte(stockDetail)} disponibles).');
  }
  final rem = _n(remise);
  final pct = typeRemise == 'pct';
  final remiseMontant = pct
      ? arrondiJs(prix * (rem < 100 ? rem : 100) / 100)
      : (rem < prix ? rem : prix);
  return {
    'nature': nature,
    'designation': designation,
    'quantite': q,
    'prixUnitaire': prix,
    'produitId': produitId,
    'remisePct': pct ? (rem < 100 ? rem : 100) : null,
    'remiseUnitaire': remiseMontant,
    'motifRemise': _vrai(motifRemise) ? motifRemise : null,
    'prixNet': prix - remiseMontant,
    'categorie': categorieLigne(nature, designation, secteur: secteur),
  };
}

String _texte(num v) => v == v.truncate() ? '${v.truncate()}' : '$v';

num _montantNet(Map l) =>
    _n(l['quantite']) * (l['prixNet'] != null ? _n(l['prixNet']) : _n(l['prixUnitaire']));

/// Les totaux de la pièce à émettre (`totaux()` de l'écran) : la répartition passe ligne par ligne par le moteur RG-09.
class TotauxEmission {
  const TotauxEmission(
      {required this.brut,
      required this.remises,
      required this.total,
      required this.partAssureur,
      required this.partPatient,
      required this.repartition});
  final double brut;
  final double remises;
  final double total;
  final double partAssureur;
  final double partPatient;
  final Repartition repartition;
}

TotauxEmission totauxEmission({
  required Map<String, Object?>? patient,
  required List<Map<String, Object?>> lignes,
  required String date,
  List<Map<String, Object?>> couvertures = const [],
  List<Map<String, Object?>> souscripteurs = const [],
  List<Map<String, Object?>> garanties = const [],
}) {
  final r = repartir(
    patient: patient,
    lignes: [
      for (final l in lignes)
        {
          'libelle': l['designation'],
          'categorie': _vrai(l['categorie']) ? l['categorie'] : 'autre',
          'montant': _montantNet(l),
        }
    ],
    date: date,
    couvertures: couvertures,
    souscripteurs: souscripteurs,
    garanties: garanties,
  );
  return TotauxEmission(
    brut: lignes.fold(0.0, (a, l) => a + _n(l['quantite']) * _n(l['prixUnitaire'])),
    remises: lignes.fold(0.0, (a, l) => a + _n(l['quantite']) * _n(l['remiseUnitaire'])),
    total: r.total,
    partAssureur: r.partAssureur,
    partPatient: r.partPatient,
    repartition: r,
  );
}

/// Une sortie de stock née d'une facture réglée (CDCT §10.7) : RG-03, justificatif = numéro de la première pièce.
class SortieStock {
  const SortieStock(this.produitId, this.quantite, this.justificatif,
      {required this.avant, required this.apres});
  final String produitId;
  final double quantite;
  final String justificatif;
  final ({double stockDetail, double stock}) avant;
  final ({double stockDetail, double stock}) apres;
}

class ResultatEmission {
  const ResultatEmission({required this.pieces, required this.sorties});

  /// Les pièces dans l'ordre d'émission : `-A` (couvert) puis `-B` (non couvert), ou une seule.
  /// `mecef` dit si la pièce part à la normalisation (le numéro est tiré par l'appelant : un hasard n'est pas une règle).
  final List<Map<String, Object?>> pieces;
  final List<SortieStock> sorties;
}

/// Le préfixe de la SÉRIE ANNUELLE d'une pièce de caisse : `FN-AAAA-` (`PRO-AAAA-` en pro-forma), le millésime étant celui de la DATE de la pièce.
/// Écart E6, corrigé dans la maquette le 31/10/2026 : il était écrit en dur (`FN-2026-`).
String prefixeSerieFacture({required bool proforma, required String dateFacture}) =>
    racineNumero(serieFacture(proforma), date: dateFacture);

/// La série du référentiel de numérotation d'une pièce de caisse (normalisée ou pro-forma).
String serieFacture(bool proforma) => proforma ? 'caisse.proformas' : 'caisse.factures';

/// Rang suivant d'une série annuelle (`PR.rangSerieFactures`) : le plus grand rang déjà porté par les factures du même [prefixe]
/// (archivées comprises : une pièce archivée garde son numéro, RG-14), plus un. Les volets `-A` / `-B` d'une même émission portent deux rangs consécutifs (E6b).
int rangSerieFactures(String prefixe, Iterable<Map<String, Object?>> factures) {
  var max = 0;
  for (final f in factures) {
    final n = '${f['numero'] ?? ''}';
    if (!n.startsWith(prefixe)) continue;
    final r = int.tryParse(RegExp(r'^\d+').stringMatch(n.substring(prefixe.length)) ?? '') ?? 0;
    if (r > max) max = r;
  }
  return max + 1;
}

/// `enregistrer(proforma)` : une pièce pour un patient non assuré, DEUX pour un assuré dont les lignes se partagent.
///
/// [lignes] : lignes de [ligneSaisie] ; [reglement] : montant saisi (`null` = la part patient proposée par l'écran) ;
/// [rangDebut] : le plus grand rang DÉJÀ porté par la série de l'année (`rangSerieFactures(...) - 1`, E6) ; [produits] : `{id, stockDetail, stock}`
/// des médicaments.
///
/// [mecefActif] : l'état du module MECEF, lu par l'APPELANT dans les fermetures en vigueur (`CfbFermetures.mecefEnService`) et passé en paramètre :
/// le moteur reste pur, sans dépendance au magasin (PRD Baguidi, P0-5). Module fermé, la pièce ne porte NI `mecef`, NI `statutMecef`, NI `baseMecef` :
/// l'appelant, qui ne voit pas `mecef: true`, ne tire alors aucun identifiant fiscal. Rouvrir le module rend les pièces suivantes normalisées ;
/// une pièce déjà émise garde ses champs, elle n'est jamais réécrite.
ResultatEmission emettreFacture({
  required Map<String, Object?> patient,
  required List<Map<String, Object?>> lignes,
  required String dateRepartition,
  required String dateFacture,
  required String type,
  required String mode,
  required int rangDebut,
  num? reglement,
  bool proforma = false,
  bool dissocier = false,
  bool mecefActif = true,
  List<Map<String, Object?>> couvertures = const [],
  List<Map<String, Object?>> souscripteurs = const [],
  List<Map<String, Object?>> garanties = const [],
  List<Map<String, Object?>> produits = const [],
}) {
  if (lignes.isEmpty) {
    throw const RefusEmission(
        'SANS_PRESTATION', 'Ajouter au moins une prestation.');
  }
  final t = totauxEmission(
      patient: patient,
      lignes: lignes,
      date: dateRepartition,
      couvertures: couvertures,
      souscripteurs: souscripteurs,
      garanties: garanties);
  final couvre = t.partAssureur > 0;

  final enrichies = <Map<String, Object?>>[
    for (var i = 0; i < lignes.length; i++)
      () {
        final l = lignes[i];
        final d = i < t.repartition.lignes.length
            ? t.repartition.lignes[i]
            : const <String, Object?>{};
        final net = l['prixNet'] != null ? _n(l['prixNet']) : _n(l['prixUnitaire']);
        final montant = _n(l['quantite']) * net;
        return {
          ...l,
          'prixNet': net,
          'montant': montant,
          'partAssureur': _n(d['partAssureur']),
          'partPatient': d['partPatient'] != null ? _n(d['partPatient']) : montant,
          'motifCouverture': _vrai(d['motif']) ? d['motif'] : null,
          'taux': _vrai(d['taux']) ? d['taux'] : 0,
        };
      }()
  ];
  final couvertes = enrichies.where((l) => _n(l['partAssureur']) > 0).toList();
  final nonCouvertes =
      enrichies.where((l) => _n(l['partAssureur']) == 0).toList();

  final volets = (!couvre || couvertes.isEmpty || nonCouvertes.isEmpty)
      ? [(enrichies, null as String?)]
      : [(couvertes, 'couvert'), (nonCouvertes, 'non_couvert')];

  double somme(List<Map<String, Object?>> ls, double Function(Map) f) =>
      ls.fold(0.0, (a, l) => a + f(l));

  final sous = t.repartition.souscripteurId == null
      ? null
      : souscripteurs
          .where((s) => '${s['id']}' == t.repartition.souscripteurId)
          .firstOrNull;
  final saisi = reglement == null ? t.partPatient : _n(reglement);
  final pieces = <Map<String, Object?>>[];
  var dejaRegle = 0.0;

  for (var rang = 0; rang < volets.length; rang++) {
    final (ls, volet) = volets[rang];
    final totalPiece = somme(ls, (l) => _n(l['montant']));
    final assPiece = somme(ls, (l) => _n(l['partAssureur']));
    final patPiece = somme(ls, (l) => _n(l['partPatient']));
    final remisePiece = somme(
        ls, (l) => _n(l['quantite']) * _n(l['remiseUnitaire']));
    // Le règlement saisi couvre d'abord la pièce à la charge du patient.
    final aRegler = proforma ? 0.0 : (saisi < t.partPatient ? saisi : t.partPatient);
    var reglePiece = proforma ? 0.0 : (aRegler < patPiece ? aRegler : patPiece);
    if (rang > 0) {
      final reste = aRegler - dejaRegle;
      final borne = reste < patPiece ? reste : patPiece;
      reglePiece = borne > 0 ? borne : 0.0;
    }
    dejaRegle += reglePiece;

    final suffixe = volet == 'couvert' ? '-A' : (volet == 'non_couvert' ? '-B' : '');
    // TOUTE VENTE SOLDÉE EST NORMALISÉE (E2299) ; une pièce à la charge de l'assureur seul (part patient nulle) n'a rien à normaliser. Le numéro
    // fiscal ne naît JAMAIS à l'émission : il vient de la normalisation (appareil), l'émission laisse la pièce `en_attente`.
    final statutPiece = proforma
        ? 'impayee'
        : (reglePiece >= patPiece ? 'soldee' : (reglePiece > 0 ? 'partielle' : 'impayee'));
    final anormaliser = !proforma && patPiece > 0 && statutPiece == 'soldee';
    pieces.add({
      'numero':
          '${numeroFormate(serieFacture(proforma), date: dateFacture, rang: rangDebut + 1 + rang)}$suffixe',
      // MECeF fermé (bascule P0-5) : aucun champ fiscal n'est posé, ni ici, ni `statutMecef` plus bas.
      if (mecefActif) 'mecef': anormaliser,
      if (mecefActif) 'baseMecef': proforma ? 0.0 : reglePiece,
      'patientId': patient['id'],
      'patient': '${patient['nom']} ${patient['prenom']}',
      'patientCode': dissocier ? null : patient['code'],
      'operationDissociee': dissocier,
      'date': dateFacture,
      'type': type,
      'volet': volet,
      'libelleVolet': volet == 'couvert'
          ? 'Prestations couvertes par l’assurance'
          : (volet == 'non_couvert'
              ? 'Prestations non couvertes — à la charge du patient'
              : null),
      'lignes': ls,
      'montantHT': totalPiece,
      'montantTTC': totalPiece,
      'montantRemises': remisePiece,
      'assureur': assPiece > 0 ? patient['assureur'] : null,
      'souscripteur': sous?['nom'],
      'numeroPolice': sous?['police'],
      'tauxPriseEnCharge': totalPiece != 0 ? arrondiJs(assPiece * 100 / totalPiece) : 0,
      'partAssurance': assPiece,
      'partPatient': patPiece,
      'montantPaye': reglePiece,
      'reliquat': patPiece - reglePiece,
      'modePaiement': mode,
      'statutPaiement': proforma
          ? 'impayee'
          : (reglePiece >= patPiece ? 'soldee' : (reglePiece > 0 ? 'partielle' : 'impayee')),
      if (mecefActif) 'statutMecef': 'en_attente',
      'proforma': proforma,
    });
  }

  // Sortie automatique du stock pour les médicaments facturés (CDCT §10.7) — jamais sur une pro-forma.
  final sorties = <SortieStock>[];
  if (!proforma) {
    final stocks = {
      for (final p in produits)
        '${p['id']}': (stockDetail: _n(p['stockDetail']), stock: _n(p['stock']))
    };
    for (final l in lignes.where((l) => l['produitId'] != null)) {
      final id = '${l['produitId']}';
      final avant = stocks[id];
      if (avant == null) continue;
      final q = _n(l['quantite']);
      final apres = (
        stockDetail: avant.stockDetail - q > 0 ? avant.stockDetail - q : 0.0,
        stock: avant.stock - q > 0 ? avant.stock - q : 0.0,
      );
      stocks[id] = apres;
      sorties.add(SortieStock(id, q, 'Facture ${pieces.first['numero']}',
          avant: avant, apres: apres));
    }
  }
  return ResultatEmission(pieces: pieces, sorties: sorties);
}
