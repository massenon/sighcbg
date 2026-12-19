/// L'AGRÉGATION DES PRESTATIONS D'UN SÉJOUR (Direction, 02/12/2026) : tout ce qui a été CONSOMMÉ pendant un séjour (ou un parcours ambulatoire) et n'est pas encore facturé se range ici,
/// pour que la facture de sortie le porte en une seule pièce : soins et actes, administrations, examens de laboratoire et d'imagerie, médicaments dispensés, visites et consultations,
/// actes du bloc (intervention, anesthésie, consommables), accouchement et nouveau-né.
///
/// Règle PURE (Dart, aucune lecture de base) : l'appelant remet des PRESTATIONS CANDIDATES (une par enregistrement du séjour, sous la forme décrite ci-dessous), les pièces déjà établies et
/// le résolveur de prix (le moteur de prix UNIQUE, jamais un prix recopié). Elle rend :
///   - les LIGNES à facturer (prêtes pour `emettreFacture`), regroupées par prestation et par prix, chacune portant ses sources (`sejourSources`) ;
///   - ce qui est DÉJÀ FACTURÉ ou RÉGLÉ à la caisse (modèle « caisse d'abord ») : exclu, jamais refacturé, mais dit ;
///   - ce qui est SANS PRIX (aucun code de prestation, ou prix absent) : une ligne signalée avec son refus NOMMÉ (code, motif, geste), jamais à zéro, jamais facturée à un prix supposé.
///
/// Une prestation candidate (`Map`) : `collection` et `id` (l'enregistrement source), `service` (voir [hosServicesPrestation]), `admissionId`, `patientId`, `code` (le code de la prestation
/// tarifée ; absent : non facturable automatiquement), `designation`, `quantite` (1 si absente), `date` (le jour de la consommation : le prix est celui EN VIGUEUR à ce jour), `secteur`,
/// `nature` (facultative, sinon celle du service), `realisee` (`false` : planifiée, pas encore faite, donc ignorée), `factureId` (la pièce qui la porte), `reglee` (`true` : réglée à la caisse
/// sans pièce portée par l'enregistrement).
///
/// RG-14 : aucune suppression. Un enregistrement ARCHIVÉ est ignoré ; une pièce ARCHIVÉE libère les lignes qu'elle portait (elles redeviennent à facturer).
library;

import '../caisse/emission.dart';
import 'hos_regles.dart' show hosVersDate;

/// Un refus NOMMÉ de la facture de sortie : un code, un motif, le geste qui débloque.
class HosRefusSortie {
  const HosRefusSortie(this.code, this.motif, this.geste);
  final String code;
  final String motif;
  final String geste;
  @override
  String toString() => '$code : $motif';
}

/// Les services dont les consommations s'agrègent, et leur libellé à l'écran.
const Map<String, String> hosServicesPrestation = {
  'soin': 'Soins et actes',
  'administration': 'Administrations',
  'examen': 'Examens',
  'medicament': 'Médicaments dispensés',
  'visite': 'Visites et consultations',
  'consultation': 'Consultation',
  'bloc': 'Bloc opératoire',
  'maternite': 'Maternité',
  'naissance': 'Nouveau-né',
};

/// La nature de ligne de facture d'un service (la catégorie de garantie en découle, voir `categorieLigne`).
const Map<String, String> _natureDuService = {
  'soin': 'acte',
  'administration': 'acte',
  'examen': 'acte',
  'medicament': 'medicament',
  'visite': 'acte',
  'consultation': 'acte',
  'bloc': 'acte',
  'maternite': 'acte',
  'naissance': 'acte',
};

/// Le prix en vigueur d'une prestation, tel que le moteur de prix le rend : `montant` `null` = pas de prix en vigueur (jamais un zéro).
typedef HosPrixPrestation = ({num? montant, String? libelle, String? secteur});

/// Un résolveur : le prix de [code] à [date], ou `null` si le code est inconnu du référentiel.
typedef HosResolveurPrix = HosPrixPrestation? Function(String code, Object? date);

/// Une prestation écartée de la facture : déjà facturée ou réglée.
class HosPrestationEcartee {
  const HosPrestationEcartee({required this.service, required this.designation, required this.quantite, required this.piece, required this.reglee, required this.motif, required this.sources});
  final String service;
  final String designation;
  final num quantite;

  /// Le numéro de la pièce qui la porte (`null` : réglée à la caisse sans pièce portée).
  final String? piece;
  final bool reglee;

  /// La mention dite à l'écran (« Déjà réglé à la caisse (pièce FAC-0001) »).
  final String motif;
  final List<({String collection, String id})> sources;
}

/// Une prestation sans prix : la ligne est signalée avec son refus nommé, elle ne se facture pas.
class HosPrestationSansPrix {
  const HosPrestationSansPrix({required this.service, required this.designation, required this.quantite, required this.refus, required this.sources});
  final String service;
  final String designation;
  final num quantite;
  final HosRefusSortie refus;
  final List<({String collection, String id})> sources;
}

/// Le classement des prestations candidates.
class HosClassementPrestations {
  const HosClassementPrestations({required this.lignes, required this.dejaFacturees, required this.sansPrix});

  /// Les lignes à facturer (`ligneSaisie` + `sejourSources` + `codePrestation`).
  final List<Map<String, Object?>> lignes;
  final List<HosPrestationEcartee> dejaFacturees;
  final List<HosPrestationSansPrix> sansPrix;

  num get total => lignes.fold<num>(0, (a, l) => a + (l['quantite'] as num) * (l['prixUnitaire'] as num));
  bool get vide => lignes.isEmpty;
}

bool _archive(Map<String, Object?> f) => f['statut'] == 'archive' || f['archive'] == true;

/// Les sources d'une ligne : `[{collection, id}]` lues dans `sejourSources`.
List<({String collection, String id})> hosSourcesDeLigne(Map<String, Object?> ligne) {
  final s = ligne['sejourSources'];
  return [
    if (s is List)
      for (final x in s)
        if (x is Map && '${x['collection'] ?? ''}'.isNotEmpty && '${x['id'] ?? ''}'.isNotEmpty) (collection: '${x['collection']}', id: '${x['id']}')
  ];
}

/// CLASSE les prestations candidates (voir la documentation de la bibliothèque). [factures] : TOUTES les pièces, archivées comprises (une pièce archivée libère ses lignes).
HosClassementPrestations hosClasserPrestations({
  required Iterable<Map<String, Object?>> prestations,
  required Iterable<Map<String, Object?>> factures,
  required HosResolveurPrix prix,
}) {
  final parId = {for (final f in factures) '${f['id']}': f};
  final groupes = <String, Map<String, Object?>>{};
  final sources = <String, List<({String collection, String id})>>{};
  final ecartees = <HosPrestationEcartee>[];
  final sansPrix = <HosPrestationSansPrix>[];

  for (final p in prestations) {
    if (_archive(p) || p['realisee'] == false) continue;
    final service = '${p['service'] ?? ''}';
    final src = (collection: '${p['collection'] ?? ''}', id: '${p['id'] ?? ''}');
    final code = '${p['code'] ?? ''}'.trim();
    final designation = '${p['designation'] ?? ''}'.trim().isEmpty ? (code.isEmpty ? '(prestation sans désignation)' : code) : '${p['designation']}'.trim();
    final qBrute = p['quantite'];
    final quantite = qBrute == null || '$qBrute'.isEmpty ? 1 : (qBrute is num ? qBrute : num.tryParse('$qBrute'.replaceAll(',', '.')) ?? 0);

    // 1. Déjà portée par une pièce ? Une pièce archivée (ou pro-forma) libère la ligne : RG-14, elle redevient à facturer.
    final fid = '${p['factureId'] ?? ''}';
    if (fid.isNotEmpty) {
      final f = parId[fid];
      if (f == null || (!_archive(f) && f['proforma'] != true)) {
        final numero = f == null ? fid : '${f['numero'] ?? f['id']}';
        final surSortie = f != null && f['origine'] == 'sortie';
        final soldee = f != null && f['statutPaiement'] == 'soldee';
        ecartees.add(HosPrestationEcartee(
            service: service,
            designation: designation,
            quantite: quantite,
            piece: numero,
            reglee: soldee,
            motif: surSortie
                ? 'Déjà sur la facture de sortie (pièce $numero)'
                : (soldee ? 'Déjà réglé à la caisse (pièce $numero)' : 'Déjà facturé à la caisse (pièce $numero)'),
            sources: [src]));
        continue;
      }
    } else if (p['reglee'] == true) {
      ecartees.add(HosPrestationEcartee(service: service, designation: designation, quantite: quantite, piece: null, reglee: true, motif: 'Déjà réglé à la caisse', sources: [src]));
      continue;
    }

    // 2. Facturable ? Un code, une quantité positive, un prix en vigueur : sinon un refus NOMMÉ, jamais un zéro.
    HosPrestationSansPrix non(String c, String motif, String geste) =>
        HosPrestationSansPrix(service: service, designation: designation, quantite: quantite, refus: HosRefusSortie(c, motif, geste), sources: [src]);
    if (quantite <= 0) {
      sansPrix.add(non('LIGNE_QUANTITE_NULLE', 'La ligne « $designation » n’a pas de quantité positive : elle ne se facture pas.', 'Corriger la quantité sur l’enregistrement du séjour.'));
      continue;
    }
    if (code.isEmpty) {
      sansPrix.add(non('LIGNE_SANS_CODE', 'La ligne « $designation » ne porte pas le code d’une prestation tarifée : elle ne se facture pas automatiquement.',
          'Choisir la prestation tarifée sur l’enregistrement, ou l’ajouter à la main dans « Nouvelle facture » avec son prix.'));
      continue;
    }
    final r = prix(code, p['date']);
    if (r == null) {
      sansPrix.add(non('LIGNE_SANS_PRIX', 'La prestation « $designation » ($code) n’existe pas au référentiel des prix : elle ne se facture ni à zéro ni à un prix supposé.',
          'Créer la prestation à « Tarifs et prix », ou corriger son code, puis établir la facture.'));
      continue;
    }
    final montant = r.montant;
    if (montant == null || montant <= 0) {
      sansPrix.add(non('LIGNE_SANS_PRIX', 'La prestation « $designation » ($code) n’a pas de prix en vigueur : elle ne se facture ni à zéro ni à un prix supposé.',
          'Fixer le prix à « Tarifs et prix », puis établir la facture.'));
      continue;
    }

    // 3. Regroupement : même service, même prestation, même prix = une ligne, quantités additionnées.
    final nature = '${p['nature'] ?? _natureDuService[service] ?? 'acte'}';
    // Le libellé est celui du référentiel (une seule source), à défaut celui de l'enregistrement : les gestes d'une même prestation au même prix font UNE ligne.
    final lib = (r.libelle ?? '').trim().isNotEmpty ? r.libelle!.trim() : designation;
    final cle = '$nature|$code|$montant';
    final g = groupes.putIfAbsent(cle, () => {'nature': nature, 'code': code, 'designation': lib, 'prix': montant, 'quantite': 0, 'secteur': r.secteur ?? p['secteur']});
    g['quantite'] = (g['quantite'] as num) + quantite;
    (sources[cle] ??= []).add(src);
  }

  final lignes = <Map<String, Object?>>[];
  for (final e in groupes.entries) {
    final g = e.value;
    final l = ligneSaisie(
        nature: '${g['nature']}', designation: '${g['designation']}', quantite: g['quantite'] as num, prixUnitaire: g['prix'] as num, secteur: g['secteur'] == null ? null : '${g['secteur']}');
    l['codePrestation'] = g['code'];
    l['sejourSources'] = [
      for (final s in sources[e.key]!) {'collection': s.collection, 'id': s.id}
    ];
    lignes.add(l);
  }
  return HosClassementPrestations(lignes: lignes, dejaFacturees: ecartees, sansPrix: sansPrix);
}

/// Les prestations candidates qui appartiennent à un séjour : celles qui portent son `admissionId` (absent : non rattachée, non facturable automatiquement).
List<Map<String, Object?>> hosPrestationsDeAdmission(Object? admissionId, Iterable<Map<String, Object?>> candidates) => [
      for (final p in candidates)
        if ('${p['admissionId'] ?? ''}' == '$admissionId' && '${p['admissionId'] ?? ''}'.isNotEmpty) p
    ];

/// Les prestations d'un patient HORS admission (parcours ambulatoire, bloc sans hospitalisation, urgences, consultation) : sans `admissionId`, du patient, éventuellement d'un [service].
List<Map<String, Object?>> hosPrestationsAmbulatoires(Object? patientId, Iterable<Map<String, Object?>> candidates, {Set<String>? services}) => [
      for (final p in candidates)
        if ('${p['patientId'] ?? ''}' == '$patientId' && '${p['admissionId'] ?? ''}'.isEmpty && (services == null || services.contains(p['service']))) p
    ];

/// La facture des prestations d'un patient SANS admission (bloc ambulatoire, urgences, consultation avec observation) : les lignes non facturées, ou un refus nommé s'il n'y en a pas.
class HosFacturePrestations {
  const HosFacturePrestations({required this.classement});
  final HosClassementPrestations classement;
  List<Map<String, Object?>> get lignes => classement.lignes;
  num get total => classement.total;
}

class HosResultatFacturePrestations {
  const HosResultatFacturePrestations.ok(HosFacturePrestations f)
      : facture = f,
        refus = null;
  const HosResultatFacturePrestations.refuse(HosRefusSortie r)
      : facture = null,
        refus = r;
  final HosFacturePrestations? facture;
  final HosRefusSortie? refus;
  bool get ok => refus == null;
}

HosResultatFacturePrestations hosFacturePrestations({
  required Iterable<Map<String, Object?>> prestations,
  required Iterable<Map<String, Object?>> factures,
  required HosResolveurPrix prix,
}) {
  final c = hosClasserPrestations(prestations: prestations, factures: factures, prix: prix);
  if (c.lignes.isEmpty) {
    final reste = c.sansPrix.isNotEmpty;
    return HosResultatFacturePrestations.refuse(HosRefusSortie(
        'AUCUNE_PRESTATION_A_FACTURER',
        reste
            ? 'Aucune prestation facturable : ${c.sansPrix.length} ligne(s) sans prix (${c.sansPrix.first.refus.code}).'
            : (c.dejaFacturees.isNotEmpty ? 'Tout ce qui a été consommé est déjà facturé ou réglé à la caisse.' : 'Aucune prestation non facturée.'),
        reste ? c.sansPrix.first.refus.geste : 'Rien à établir : la caisse a déjà tout encaissé.'));
  }
  return HosResultatFacturePrestations.ok(HosFacturePrestations(classement: c));
}

/// Le code de l'acte d'ACCOUCHEMENT du référentiel d'actes pour un type d'accouchement de la nomenclature (Eutocique, Dystocique, Césarienne, Dirigé, Gémellaire…), lu au LIBELLÉ des actes
/// du référentiel : aucun code n'est écrit en dur. `null` : le référentiel n'a pas cet acte (la ligne sera « sans prix », avec son refus nommé).
String? hosCodeActeAccouchement(String? type, Iterable<Map<String, Object?>> actes) {
  final t = _sansAccent('${type ?? ''}').toLowerCase().trim();
  if (t.isEmpty) return null;
  final motsDuType = <String>[
    if (t.contains('cesar')) 'cesarienne',
    if (t.contains('dystoc')) 'dystocique',
    if (t.contains('eutoc')) 'eutocique',
    if (t.contains('gemell')) 'gemellaire',
    if (t.contains('trimell')) 'trimellaire',
    if (t.contains('dirig')) 'dirige',
  ];
  if (motsDuType.isEmpty) return null;
  for (final a in actes) {
    final l = _sansAccent('${a['libelle'] ?? ''}').toLowerCase();
    if (!l.contains('accouch') && !l.contains('cesarienne')) continue;
    if (motsDuType.every(l.contains)) return '${a['code']}';
  }
  // L'eutocique (voie basse sans difficulté) est l'accouchement COURANT : l'acte nommé « Accouchement normal » ou « par voie basse », sinon l'acte simplement nommé « Accouchement ».
  if (t.contains('eutoc')) {
    for (final a in actes) {
      final l = _sansAccent('${a['libelle'] ?? ''}').toLowerCase().trim();
      if (l.contains('accouchement') && (l.contains('normal') || l.contains('voie basse')) && !l.contains('dystoc') && !l.contains('cesar')) return '${a['code']}';
    }
    for (final a in actes) {
      if (_sansAccent('${a['libelle'] ?? ''}').toLowerCase().trim() == 'accouchement') return '${a['code']}';
    }
  }
  return null;
}

String _sansAccent(String s) {
  const de = 'àâäéèêëîïôöùûüçÀÂÄÉÈÊËÎÏÔÖÙÛÜÇ';
  const vers = 'aaaeeeeiioouuucAAAEEEEIIOOUUUC';
  final b = StringBuffer();
  for (final r in s.runes) {
    final c = String.fromCharCode(r);
    final i = de.indexOf(c);
    b.write(i < 0 ? c : vers[i]);
  }
  return b.toString();
}

/// Date du jour d'une prestation, ou `null` (garde de lecture pour les appelants qui ordonnent).
DateTime? hosJourPrestation(Map<String, Object?> p) => hosVersDate(p['date']);
