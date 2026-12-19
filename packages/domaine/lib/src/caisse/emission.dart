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

import '../format/format_fr.dart' show money;
import '../format/js.dart';
import 'prise_en_charge.dart';
import 'remises.dart'
    show
        appliquerRemiseConventionnelle,
        appliquerRemisesApresCascade,
        champLibelleRemiseConventionnelle,
        champRemiseConventionnelle,
        champTauxRemiseConventionnelle,
        libelleRemiseConventionnelle,
        repartirRemiseProrata,
        remiseGlobalePartAssure,
        remiseGlobaleTotal,
        remiseLigneApresCascade,
        remiseLigneAvantCascade,
        tauxRemiseConventionnelleDe;
import '../assurances/ass_suivi.dart' show assConsommeParSejour, assPlafonnerParSejour, assRefusBonALaFacturation, assUniteSejour;
import '../mecef/emecef_config.dart' show mecefGroupeTaxeDeLigne, mecefChampGroupePrestation;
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
  String? regime,
  num remise = 0,
  String typeRemise = 'pct',
  String? motifRemise,
  num? stockDetail,
  num dejaSurLaFacture = 0,
  String? groupeTaxePrestation,
  // La catégorie de la cascade RÉGLÉE sur la fiche acte à la date de la pièce (Configuration, finitions du 07/12/2026) ; absente : la déduction par la nature, le libellé et le secteur.
  String? categorieCascade,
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
    'categorie': (categorieCascade != null && categorieCascade.trim().isNotEmpty) ? categorieCascade.trim() : categorieLigne(nature, designation, secteur: secteur),
    // Ce que la CASCADE des taux lit (06/12/2026) : le service exécutant et le régime d'hospitalisation (type de chambre) ; absents, la ligne ne les porte pas.
    if (secteur != null && secteur.isNotEmpty) 'secteur': secteur,
    if (regime != null && regime.isNotEmpty) 'regime': regime,
    // Le groupe de taxe DE LA PRESTATION (Configuration v2, 07/12/2026), recopié de la fiche tarifée : il l'emporte sur la table par catégorie (`mecefGroupeTaxeDeLigne`).
    if (groupeTaxePrestation != null && groupeTaxePrestation.trim().isNotEmpty) mecefChampGroupePrestation: groupeTaxePrestation.trim().toUpperCase(),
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
      required this.repartition,
      this.complementaire,
      this.remiseGlobale = 0,
      this.remiseConventionnelle = 0,
      this.tauxRemiseConventionnelle = 0,
      this.remiseConventionnelleComplementaire = 0,
      this.tauxRemiseConventionnelleComplementaire = 0});
  final double brut;

  /// LA REMISE CONVENTIONNELLE DE LA COMPLÉMENTAIRE (rang 2 ; Direction, 09/12/2026) : prise d'office sur SA part, au taux de SA fiche ; portée par la facture n°2 (709000).
  /// Elle ne change pas ce que le patient paie : [partComplementaire] est la part NETTE que la complémentaire règle.
  final double remiseConventionnelleComplementaire;
  final num tauxRemiseConventionnelleComplementaire;

  /// TOUTES les remises ACCORDÉES de la pièce (Direction, 08/12/2026) : celles des lignes et la remise globale (la remise conventionnelle est à part : [remiseConventionnelle]).
  final double remises;

  /// LA REMISE CONVENTIONNELLE (VD-03, 08/12/2026) : prise d'office sur la part de l'assureur principal, au taux de sa fiche ([tauxRemiseConventionnelle]) ; hors plafond.
  final double remiseConventionnelle;
  final num tauxRemiseConventionnelle;

  /// La part de [remises] qui vient de la remise GLOBALE (répartie au prorata des lignes).
  final double remiseGlobale;
  final double total;
  final double partAssureur;
  final double partPatient;
  final Repartition repartition;

  /// LA DOUBLE ASSURANCE (Direction, 06/12/2026) : la répartition de l'assurance COMPLÉMENTAIRE (rang 2) sur le ticket modérateur des lignes que la principale couvre ;
  /// `null` sans complémentaire en vigueur à la date du soin, ou quand elle ne couvre rien.
  final Repartition? complementaire;

  /// Ce que la complémentaire prend sur le ticket modérateur.
  double get partComplementaire => complementaire?.partAssureur ?? 0;

  /// Ce que le patient paie au bout de la chaîne : la SEULE somme que la caisse encaisse (et que MECeF normalise).
  double get resteAPayer => partPatient - partComplementaire - remiseConventionnelleComplementaire;
}

/// La répartition de rang 2 : sa BASE est le ticket modérateur de chaque ligne que la principale couvre (une ligne que la principale ne couvre pas du tout reste au patient).
/// Les lignes gardent leur rang : une ligne hors base y figure pour un montant nul.
Repartition? _repartirComplementaire(Map<String, Object?>? patient, List<Map<String, Object?>> lignes, Repartition r1, String date,
    List<Map<String, Object?>> couvertures, List<Map<String, Object?>> souscripteurs, List<Map<String, Object?>> garanties, {List<Map<String, Object?>> assureurs = const []}) {
  if (patient == null || couvertureALaDate(patient, couvertures, date, rang: 2) == null) return null;
  final r2 = repartir(
    patient: patient,
    lignes: [
      for (var i = 0; i < lignes.length; i++)
        {
          'libelle': lignes[i]['designation'],
          'categorie': _vrai(lignes[i]['categorie']) ? lignes[i]['categorie'] : 'autre',
          'montant': i < r1.lignes.length && _n(r1.lignes[i]['partAssureur']) > 0 ? _n(r1.lignes[i]['partPatient']) : 0,
          'code': lignes[i]['produitId'] ?? lignes[i]['code'],
          'regime': lignes[i]['regime'],
          'service': lignes[i]['secteur'] ?? lignes[i]['service'],
          'quantite': lignes[i]['quantite'],
        }
    ],
    date: date,
    couvertures: couvertures,
    souscripteurs: souscripteurs,
    garanties: garanties,
    rang: 2,
    assureurs: assureurs,
  );
  return r2.partAssureur > 0 ? r2 : null;
}

/// LE PLAFOND PAR SÉJOUR À LA CAISSE (INT-FIN-01, Direction, 06/12/2026) : une garantie plafonnée « par séjour » ne paie pas plus que son plafond sur toute l'hospitalisation. Les pièces
/// déjà émises du même séjour ([admissionId]) ont consommé leur part (`assConsommeParSejour`) ; les lignes de la pièce en cours sont plafonnées dans l'ordre (`assPlafonnerParSejour`) et ce qui
/// dépasse passe en part patient, la ligne le disant. Sans ligne « par séjour », la répartition ressort telle quelle.
Repartition _plafonnerParSejour(Repartition r, Object? admissionId, List<Map<String, Object?>> factures) {
  if (!r.regles.any((g) => g?.garantie['unitePlafond'] == assUniteSejour)) return r;
  final avant = [
    for (var i = 0; i < r.lignes.length; i++)
      {
        ...r.lignes[i],
        'motifCouverture': r.lignes[i]['motif'],
        if (i < r.regles.length && r.regles[i] != null) ...{
          'garantieId': r.regles[i]!.garantie['id'],
          'unitePlafond': r.regles[i]!.garantie['unitePlafond'],
        },
      }
  ];
  final apres = assPlafonnerParSejour(avant, dejaConsomme: assConsommeParSejour(admissionId, factures));
  final lignes = [
    for (final l in apres)
      {
        for (final e in l.entries)
          if (e.key != 'garantieId' && e.key != 'unitePlafond' && e.key != 'motifCouverture') e.key: e.value,
        'motif': l['motifCouverture'],
      }
  ];
  double somme(String cle) => lignes.fold(0.0, (a, x) => a + nombreOuZero(x[cle]));
  return Repartition(
      lignes: lignes,
      regles: r.regles,
      couvertureId: r.couvertureId,
      assureur: r.assureur,
      souscripteurId: r.souscripteurId,
      carteValide: r.carteValide,
      grilleSaisie: r.grilleSaisie,
      provenanceGrille: r.provenanceGrille,
      total: r.total,
      partAssureur: somme('partAssureur'),
      partPatient: somme('partPatient'));
}

/// LES REMISES APRÈS LA CASCADE sur une répartition (Direction, 08/12/2026) : sans remise, la répartition ressort TELLE QUELLE (les pièces d'avant ne bougent pas) ; sinon ses
/// lignes portent `remiseApresCascade` / `remiseGlobale` et ses totaux sont recalculés. [poidsGlobale] : voir [appliquerRemisesApresCascade] (double assurance).
Repartition _avecRemises(Repartition r, {List<num> remisesApres = const [], num globalePartAssure = 0, List<int> partsTotal = const [], List<num>? poidsGlobale}) {
  if (!remisesApres.any((x) => x > 0) && globalePartAssure <= 0 && !partsTotal.any((x) => x > 0)) return r;
  final lignes = appliquerRemisesApresCascade(r.lignes, remisesLigne: remisesApres, remiseGlobale: globalePartAssure, poidsGlobale: poidsGlobale);
  for (var i = 0; i < lignes.length && i < partsTotal.length; i++) {
    if (partsTotal[i] > 0) lignes[i]['remiseGlobale'] = partsTotal[i];
  }
  return _recalculee(r, lignes);
}

/// La LIGNE DE LA REMISE CONVENTIONNELLE (VD-03) sur la répartition principale : sans taux, ou sans part d'assureur, elle ressort TELLE QUELLE.
Repartition _avecRemiseConventionnelle(Repartition r, num taux) {
  if (!(taux > 0) || !(r.partAssureur > 0)) return r;
  return _recalculee(r, appliquerRemiseConventionnelle(r.lignes, taux));
}

/// La complémentaire APRÈS la remise globale (double assurance, 08/12/2026) : sa part d'assureur ne bouge pas (calculée sur le vrai reste à charge) ; sa base, le ticket modérateur
/// de la principale, perd la part de remise globale de la ligne ; ce que le patient paie lui-même en perd autant.
Repartition _complementaireApresRemise(Repartition c, Repartition principale) {
  final lignes = [
    for (var i = 0; i < c.lignes.length; i++)
      () {
        final l = {...c.lignes[i]};
        final part = i < principale.lignes.length ? nombreOuZero(principale.lignes[i]['remiseGlobale']) : 0;
        if (part > 0 && nombreOuZero(l['montant']) > 0) {
          l['montant'] = nombreOuZero(l['montant']) - part;
          l['partPatient'] = nombreOuZero(l['partPatient']) - part;
        }
        return l;
      }()
  ];
  return _recalculee(c, lignes);
}

Repartition _recalculee(Repartition r, List<Map<String, Object?>> lignes) {
  double somme(String cle) => lignes.fold(0.0, (a, x) => a + nombreOuZero(x[cle]));
  return Repartition(
      lignes: lignes,
      regles: r.regles,
      couvertureId: r.couvertureId,
      assureur: r.assureur,
      souscripteurId: r.souscripteurId,
      carteValide: r.carteValide,
      grilleSaisie: r.grilleSaisie,
      provenanceGrille: r.provenanceGrille,
      total: somme('montant'),
      partAssureur: somme('partAssureur'),
      partPatient: somme('partPatient'));
}

/// [admissionId] et [factures] : le séjour de la pièce (facture de sortie, prestations d'une hospitalisation) et les pièces déjà émises, pour le plafond par séjour (INT-FIN-01).
TotauxEmission totauxEmission({
  required Map<String, Object?>? patient,
  required List<Map<String, Object?>> lignes,
  required String date,
  List<Map<String, Object?>> couvertures = const [],
  List<Map<String, Object?>> souscripteurs = const [],
  List<Map<String, Object?>> garanties = const [],
  Object? admissionId,
  List<Map<String, Object?>> factures = const [],
  List<Map<String, Object?>> assureurs = const [],
  // LES REMISES (Direction, 08/12/2026, règles validées) : [remiseGlobale] en francs ; [assietteRemiseGlobale] `part_assure` (défaut) ou `total` ; [ordreRemiseLigne]
  // `avant_cascade` (défaut : la cascade lit le net remisé, comme avant) ou `apres_cascade` (la remise de ligne ne réduit que la part assuré).
  num remiseGlobale = 0,
  String assietteRemiseGlobale = remiseGlobalePartAssure,
  String ordreRemiseLigne = remiseLigneAvantCascade,
}) {
  final apres = ordreRemiseLigne == remiseLigneApresCascade;
  final globaleSurTotal = remiseGlobale > 0 && assietteRemiseGlobale == remiseGlobaleTotal;
  // La remise globale « sur le total » se répartit AVANT la cascade, au prorata du montant de chaque ligne.
  final avantCascade = [for (final l in lignes) apres ? _n(l['quantite']) * _n(l['prixUnitaire']) : _montantNet(l)];
  final partsTotal = globaleSurTotal ? repartirRemiseProrata(remiseGlobale.round(), avantCascade) : List<int>.filled(lignes.length, 0);
  // [assureurs] (Direction, 08/12/2026) : une compagnie au tiers payant SUSPENDU ou RÉSILIÉ ne prend plus rien en charge (`Repartition.refusTiersPayant`, refus nommé).
  final r0 = repartir(
    assureurs: assureurs,
    patient: patient,
    lignes: [
      for (final (i, l) in lignes.indexed)
        {
          'libelle': l['designation'],
          'categorie': _vrai(l['categorie']) ? l['categorie'] : 'autre',
          'montant': avantCascade[i] - partsTotal[i],
          // La cascade : l'article précis, le régime d'hospitalisation, le service exécutant ; le plafond par acte ou par jour compte la quantité.
          'code': l['produitId'] ?? l['code'],
          'regime': l['regime'],
          'service': l['secteur'] ?? l['service'],
          'quantite': l['quantite'],
          // Le TAUX SAISI à la caisse (10/12/2026) : il remplace le taux du barème pour cette ligne de l'assurance principale ; le plafond s'applique toujours.
          if (lireTauxSaisi(l['tauxSaisi']) != null) 'tauxSaisi': lireTauxSaisi(l['tauxSaisi']),
        }
    ],
    date: date,
    couvertures: couvertures,
    souscripteurs: souscripteurs,
    garanties: garanties,
  );
  final r1 = _plafonnerParSejour(r0, admissionId, factures);
  // LA REMISE CONVENTIONNELLE (VD-03, 08/12/2026) : d'office, au taux de la fiche de la compagnie principale, sur sa seule part ; hors plafond des remises manuelles.
  final tauxConv = tauxRemiseConventionnelleDe(assureurs, r1.assureur);
  final rc = _avecRemiseConventionnelle(r1, tauxConv);
  final globalePartAssure = remiseGlobale > 0 && !globaleSurTotal ? remiseGlobale : 0;
  final remisesApres = apres ? [for (final l in lignes) _n(l['quantite']) * _n(l['remiseUnitaire'])] : const <num>[];
  // DOUBLE ASSURANCE (Direction, 08/12/2026) : la complémentaire de rang 2 calcule sa part sur le VRAI reste à charge (avant la remise globale) ; la remise globale réduit
  // ensuite ce que le patient paie lui-même, au prorata de ce reste. Sans complémentaire, le calcul est celui d'avant (prorata des parts assuré).
  final rSansGlobale = _avecRemises(rc, remisesApres: remisesApres, partsTotal: partsTotal);
  final comp0 = _repartirComplementaire(patient, lignes, rSansGlobale, date, couvertures, souscripteurs, garanties, assureurs: assureurs);
  final r = _avecRemises(rc,
      remisesApres: remisesApres,
      globalePartAssure: globalePartAssure,
      partsTotal: partsTotal,
      poidsGlobale: comp0 == null || globalePartAssure <= 0
          ? null
          : [
              for (var i = 0; i < rSansGlobale.lignes.length; i++)
                _n(rSansGlobale.lignes[i]['partPatient']) - (i < comp0.lignes.length ? _n(comp0.lignes[i]['partAssureur']) : 0)
            ]);
  final compBrute = comp0 == null || globalePartAssure <= 0 ? comp0 : _complementaireApresRemise(comp0, r);
  // F3 (Direction, 09/12/2026) : la REMISE CONVENTIONNELLE DE LA COMPLÉMENTAIRE, au taux de SA fiche, sur SA seule part (après la remise globale, qui ne touche que ce que le
  // patient paie lui-même) ; le reste du patient ne bouge pas.
  final tauxConv2 = compBrute == null ? 0 : tauxRemiseConventionnelleDe(assureurs, compBrute.assureur);
  final comp = compBrute == null ? null : _avecRemiseConventionnelle(compBrute, tauxConv2);
  final conv2 = comp == null ? 0.0 : comp.lignes.fold(0.0, (a, l) => a + _n(l[champRemiseConventionnelle]));
  final remisesLignes = apres
      ? r.lignes.fold(0.0, (a, l) => a + _n(l['remiseApresCascade']))
      : lignes.fold(0.0, (a, l) => a + _n(l['quantite']) * _n(l['remiseUnitaire']));
  final globale = r.lignes.fold(0.0, (a, l) => a + _n(l['remiseGlobale']));
  final conv = r.lignes.fold(0.0, (a, l) => a + _n(l[champRemiseConventionnelle]));
  return TotauxEmission(
    brut: lignes.fold(0.0, (a, l) => a + _n(l['quantite']) * _n(l['prixUnitaire'])),
    remises: remisesLignes + globale,
    remiseGlobale: globale,
    remiseConventionnelle: conv,
    tauxRemiseConventionnelle: conv > 0 ? tauxConv : 0,
    remiseConventionnelleComplementaire: conv2,
    tauxRemiseConventionnelleComplementaire: conv2 > 0 ? tauxConv2 : 0,
    total: r.total,
    partAssureur: r.partAssureur,
    partPatient: r.partPatient,
    repartition: r,
    complementaire: comp,
  );
}

// --- la chaîne des factures de la double assurance : ses refus -------------------------------------------------------------
const String codeTicketModerateurReporte = 'TICKET_MODERATEUR_REPORTE';
const String codeFactureComplementaireBloquee = 'FACTURE_COMPLEMENTAIRE_BLOQUEE';
const String codeFactureComplementaireReglee = 'FACTURE_COMPLEMENTAIRE_REGLEE';

/// La facture de rang 2 ACTIVE liée à une facture de rang 1 (par son identifiant, ou par son numéro pour une pièce pas encore liée) : ni archivée, ni bloquée. `null` sinon.
Map<String, Object?>? factureComplementaireDe(Map<String, Object?> facture, Iterable<Map<String, Object?>> factures) {
  for (final f in factures) {
    if (f['statut'] == 'archive' || f['bloquee'] == true || f['rangAssurance'] != 2) continue;
    // L'identifiant de la parente fait foi ; le numéro ne sert que pour une pièce pas encore liée.
    final liee = _vrai(f['factureParenteId']) ? f['factureParenteId'] == facture['id'] : (_vrai(f['factureParenteNumero']) && f['factureParenteNumero'] == facture['numero']);
    if (liee) return f;
  }
  return null;
}

/// Le refus NOMMÉ d'un encaissement sur une facture de la chaîne, ou `null` : le ticket modérateur d'une facture de rang 1 ne s'encaisse pas tant que sa facture de rang 2 est
/// active (le patient ne paie que le reste final) ; une facture complémentaire BLOQUÉE par l'annulation de sa parente ne s'encaisse plus.
RefusEmission? refusEncaissementChaine(Map<String, Object?> facture, Iterable<Map<String, Object?>> factures) {
  if (facture['bloquee'] == true) {
    return RefusEmission(codeFactureComplementaireBloquee, 'La facture ${facture['numero']} est bloquée : sa facture parente ${facture['factureParenteNumero'] ?? ''} a été annulée par un avoir.',
        geste: 'Refaire la facturation du patient : la chaîne des deux assurances se recalcule.');
  }
  final c = factureComplementaireDe(facture, factures);
  if (c == null) return null;
  return RefusEmission(codeTicketModerateurReporte,
      'Le ticket modérateur de la facture ${facture['numero']} est reporté sur la facture complémentaire ${c['numero']} : il ne s’encaisse pas ici.',
      geste: 'Encaisser le reste à la charge du patient sur la facture ${c['numero']}.');
}

/// L'AVOIR d'une facture de rang 1 : refusé (nommé) quand sa facture complémentaire a déjà été réglée, même en partie — on annule d'abord la complémentaire. Sinon `null` : l'avoir
/// passe, et l'appelant BLOQUE la complémentaire ([factureComplementaireDe]).
RefusEmission? refusAvoirChaine(Map<String, Object?> facture, Iterable<Map<String, Object?>> factures) {
  final c = factureComplementaireDe(facture, factures);
  if (c == null || _n(c['montantPaye']) <= 0) return null;
  return RefusEmission(codeFactureComplementaireReglee,
      'La facture complémentaire ${c['numero']} liée à la facture ${facture['numero']} a déjà reçu un règlement de ${money(c['montantPaye'])}.',
      geste: 'Émettre d’abord l’avoir de la facture ${c['numero']}, puis celui de la facture ${facture['numero']}.');
}

/// Ce qu'une ligne de facture FIGE de la règle appliquée : son code (niveau de la cascade), son rang, son libellé, le plafond et la version de garantie lue.
Map<String, Object?> _figerRegle(RegleAppliquee? r) => r == null
    ? const {}
    : {
        'regle': r.niveau.code,
        'regleNiveau': r.niveau.rang,
        'regleLibelle': r.libelle,
        'plafond': r.garantie['plafond'],
        'unitePlafond': r.garantie['unitePlafond'],
        if (r.garantie['id'] != null) 'garantieId': r.garantie['id'],
      };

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
  List<Map<String, Object?>> assureurs = const [],
  String? bonPriseEnCharge,
  String? bonComplementaire,
  Map<String, String> groupesTaxeParCategorie = const {},
  String groupeTaxeDefaut = '',
  Object? admissionId,
  List<Map<String, Object?>> facturesSejour = const [],
  List<Map<String, Object?>> bonsPriseEnCharge = const [],
  // LES REMISES (Direction, 08/12/2026) : voir [totauxEmission]. [traceRemise] : les champs de trace (motif, auteur, date, validateur : `traceRemise()` de remises.dart),
  // posés sur chaque pièce remisée ; le CONTRÔLE (geste, motif, plafond) est `refusRemiseALEmission`, appelé avant par l'écran.
  num remiseGlobale = 0,
  String assietteRemiseGlobale = remiseGlobalePartAssure,
  String ordreRemiseLigne = remiseLigneAvantCascade,
  Map<String, Object?> traceRemise = const {},
}) {
  if (lignes.isEmpty) {
    throw const RefusEmission(
        'SANS_PRESTATION', 'Ajouter au moins une prestation.');
  }
  // LE GROUPE DE TAXE PAR LIGNE (06/12/2026) : lu par l'appelant au réglage daté (correspondance catégorie → groupe, à défaut le groupe global) et FIGÉ ici sur chaque ligne.
  // MECeF fermé, ou rien de réglé : la ligne ne porte pas le champ (rien n'est inventé).
  String? groupeDe(Map<String, Object?> l) {
    if (!mecefActif) return null;
    final g = mecefGroupeTaxeDeLigne(l, groupesTaxeParCategorie, groupeTaxeDefaut);
    return g.isEmpty ? null : g;
  }

  final t = totauxEmission(
      patient: patient,
      lignes: lignes,
      date: dateRepartition,
      couvertures: couvertures,
      souscripteurs: souscripteurs,
      garanties: garanties,
      admissionId: admissionId,
      factures: facturesSejour,
      // Tiers payant suspendu ou résilié (Direction, 08/12/2026) : la part de l'assureur passe au comptant, la ligne le dit (refus nommé, `Repartition.refusTiersPayant`).
      assureurs: assureurs,
      remiseGlobale: remiseGlobale,
      assietteRemiseGlobale: assietteRemiseGlobale,
      ordreRemiseLigne: ordreRemiseLigne);
  final couvre = t.partAssureur > 0;
  // La compagnie de la pièce est celle de la couverture EN VIGUEUR À LA DATE DU SOIN, jamais celle du profil du jour.
  final compagnie = t.repartition.assureur ?? patient['assureur'];
  final bon = (bonPriseEnCharge ?? '').trim();
  // LE BON DE PRISE EN CHARGE (06/12/2026) : exigé à la validation quand la convention de la compagnie l'exige ; une pro-forma n'engage personne, elle ne l'exige pas.
  if (couvre && !proforma && bon.isEmpty && bonPriseEnChargeExige(assureurs, compagnie)) {
    throw RefusEmission(codeBonPriseEnChargeRequis,
        'La compagnie exige un numéro de bon (accord de prise en charge) : sans lui, la part assurance de ${money(t.partAssureur)} ne lui sera pas opposable.',
        geste: 'Saisir le numéro du bon de prise en charge remis par le patient, ou facturer sans prise en charge.');
  }
  // INT-FIN-01 (Direction, 06/12/2026) : le BON saisi est contrôlé à la facturation contre sa fiche (« Prises en charge ») : refusé, en attente d'accord ou hors de sa validité, il est refusé
  // en le nommant. Un numéro qu'aucune fiche ne porte passe (le bon papier n'est pas toujours enregistré).
  if (couvre && !proforma && bon.isNotEmpty) {
    final refus = assRefusBonALaFacturation(bon, compagnie, dateRepartition, bonsPriseEnCharge);
    if (refus != null) throw RefusEmission(refus.code, refus.motif, geste: refus.geste);
  }

  // LA DOUBLE ASSURANCE : la facture complémentaire (rang 2) naît avec la facture principale, sur le ticket modérateur ; une pro-forma n'engage aucun assureur, elle ne se chaîne pas.
  final comp = proforma ? null : t.complementaire;
  final bon2 = (bonComplementaire ?? '').trim();
  if (comp != null && bon2.isEmpty && bonPriseEnChargeExige(assureurs, comp.assureur)) {
    throw RefusEmission(codeBonPriseEnChargeRequis,
        'L’assurance complémentaire exige son propre numéro de bon (accord de prise en charge) : sans lui, sa part de ${money(comp.partAssureur)} ne lui sera pas opposable.',
        geste: 'Saisir le numéro du bon de l’assurance complémentaire.');
  }
  if (comp != null && bon2.isNotEmpty) {
    final refus = assRefusBonALaFacturation(bon2, comp.assureur, dateRepartition, bonsPriseEnCharge);
    if (refus != null) throw RefusEmission(refus.code, refus.motif, geste: refus.geste);
  }

  final enrichies = <Map<String, Object?>>[
    for (var i = 0; i < lignes.length; i++)
      () {
        final l = lignes[i];
        final d = i < t.repartition.lignes.length
            ? t.repartition.lignes[i]
            : const <String, Object?>{};
        // LES REMISES APRÈS LA CASCADE (Direction, 08/12/2026) : la remise de ligne « après » et la part de la remise globale réduisent le montant de la ligne ; sans elles, rien ne change.
        final remApres = _n(d['remiseApresCascade']), partGlobale = _n(d['remiseGlobale']), conv = _n(d[champRemiseConventionnelle]);
        final q = _n(l['quantite']);
        final net = ordreRemiseLigne == remiseLigneApresCascade
            ? (q > 0 ? (q * _n(l['prixUnitaire']) - remApres) / q : _n(l['prixUnitaire']))
            : (l['prixNet'] != null ? _n(l['prixNet']) : _n(l['prixUnitaire']));
        // La remise CONVENTIONNELLE (VD-03) réduit aussi le montant net de la ligne (sur la part de l'assureur seule) : la normalisation reçoit le net.
        final montant = q * net - partGlobale - conv;
        return {
          ...l,
          'prixNet': net,
          'montant': montant,
          if (remApres > 0) 'remiseApresCascade': remApres,
          if (partGlobale > 0) 'remiseGlobale': partGlobale,
          if (conv > 0) champRemiseConventionnelle: conv,
          'partAssureur': _n(d['partAssureur']),
          'partPatient': d['partPatient'] != null ? _n(d['partPatient']) : montant,
          'motifCouverture': _vrai(d['motif']) ? d['motif'] : null,
          // EXCLU DE LA COUVERTURE (convention de la compagnie : actes ou produits exclus) : part assureur nulle, le patient paie tout ; la facture et le ticket le disent.
          if (d['exclu'] == true) 'exclu': true,
          'taux': _vrai(d['taux']) ? d['taux'] : 0,
          // « Taux saisi » (10/12/2026) : la ligne le porte, avec le taux du barème qu'il a remplacé ; il voyage avec la pièce jusqu'à la facture mensuelle de la compagnie.
          if (d['tauxSaisi'] != null) 'tauxSaisi': d['tauxSaisi'],
          if (d['tauxSaisi'] != null) 'tauxBareme': d['tauxBareme'],
          // LA LIGNE EST FIGÉE (06/12/2026) : la règle de la cascade qui a donné le taux, son plafond, la garantie (sa version) et la couverture du patient à la date du soin.
          // Une modification ultérieure du barème ou un changement de compagnie ne réécrit jamais ces champs.
          ..._figerRegle(i < t.repartition.regles.length ? t.repartition.regles[i] : null),
          if (t.repartition.couvertureId != null && _n(d['partAssureur']) > 0) 'couvertureId': t.repartition.couvertureId,
          if (bon.isNotEmpty && _n(d['partAssureur']) > 0) 'bonPriseEnCharge': bon,
          if (groupeDe(l) != null) 'groupeTaxe': groupeDe(l),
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
  // Le patient ne doit, au bout de la chaîne, que ce que ni la principale ni la complémentaire ne prennent : c'est la seule somme encaissable.
  final du = comp == null ? t.partPatient : t.resteAPayer;
  final saisi = reglement == null ? du : _n(reglement);
  final pieces = <Map<String, Object?>>[];
  var dejaRegle = 0.0;
  final indice = <Map<String, Object?>, int>{for (var i = 0; i < enrichies.length; i++) enrichies[i]: i};
  // Les volets chaînés : (pièce de rang 1, ses lignes), à compléter après les volets.
  final chaines = <(Map<String, Object?>, List<Map<String, Object?>>)>[];

  for (var rang = 0; rang < volets.length; rang++) {
    final (ls, volet) = volets[rang];
    final totalPiece = somme(ls, (l) => _n(l['montant']));
    final assPiece = somme(ls, (l) => _n(l['partAssureur']));
    // LE TICKET MODÉRATEUR du volet ; quand la complémentaire en prend une part, il est REPORTÉ sur la facture de rang 2 : ce volet ne demande plus rien au patient.
    final ticket = somme(ls, (l) => _n(l['partPatient']));
    final assComp = comp == null || assPiece <= 0 ? 0.0 : somme(ls, (l) => _n(comp.lignes[indice[l]!]['partAssureur']));
    final chaine = assComp > 0;
    final patPiece = chaine ? 0.0 : ticket;
    // Toutes les remises du volet (Direction, 08/12/2026) : celles des lignes et la part de la remise globale.
    final convPiece = somme(ls, (l) => _n(l[champRemiseConventionnelle]));
    // Toutes les remises du volet, CONVENTIONNELLE comprise (VD-03 : comptée au 709000 comme les autres remises).
    final remisePiece = somme(ls,
            (l) => (ordreRemiseLigne == remiseLigneApresCascade ? _n(l['remiseApresCascade']) : _n(l['quantite']) * _n(l['remiseUnitaire'])) + _n(l['remiseGlobale'])) +
        convPiece;
    final globalePiece = somme(ls, (l) => _n(l['remiseGlobale']));
    // Le règlement saisi couvre d'abord la pièce à la charge du patient.
    final aRegler = proforma ? 0.0 : (saisi < du ? saisi : du);
    var reglePiece = proforma ? 0.0 : (aRegler < patPiece ? aRegler : patPiece);
    if (rang > 0) {
      final reste = aRegler - dejaRegle;
      final borne = reste < patPiece ? reste : patPiece;
      reglePiece = borne > 0 ? borne : 0.0;
    }
    dejaRegle += reglePiece;

    final suffixe = volet == 'couvert' ? '-A' : (volet == 'non_couvert' ? '-B' : '');
    // TOUTE VENTE SOLDÉE EST NORMALISÉE (E2299), POUR SON MONTANT ENTIER (Direction, 06/12/2026) : la base est le total de la pièce, part de l'assureur comprise ; une pièce
    // à la charge de l'assureur seul (part patient nulle, ou ticket modérateur reporté sur la facture de rang 2) se normalise donc AUSSI, dès l'émission. Le numéro
    // fiscal ne naît JAMAIS à l'émission : il vient de la normalisation (appareil), l'émission laisse la pièce `en_attente`.
    final statutPiece = proforma
        ? 'impayee'
        : (reglePiece >= patPiece ? 'soldee' : (reglePiece > 0 ? 'partielle' : 'impayee'));
    // LA FACTURE À CRÉDIT PATIENT (Direction, 06/12/2026, raccordée le 07/12/2026) : normalisée DÈS L'ÉMISSION, sur le total, quel que soit le règlement ; la part non encaissée
    // (patient ou assureur) est dite à l'e-MCF en paiement CREDIT. Un encaissement ultérieur ne la renormalise jamais.
    final anormaliser = !proforma && totalPiece > 0;
    pieces.add({
      'numero':
          '${numeroFormate(serieFacture(proforma), date: dateFacture, rang: rangDebut + 1 + rang)}$suffixe',
      // MECeF fermé (bascule P0-5) : aucun champ fiscal n'est posé, ni ici, ni `statutMecef` plus bas.
      if (mecefActif) 'mecef': anormaliser,
      if (mecefActif) 'baseMecef': proforma ? 0.0 : totalPiece,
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
      'lignes': !chaine
          ? ls
          : [
              for (final l in ls) {...l, 'ticketModerateur': l['partPatient'], 'partComplementaire': l['partPatient'], 'partPatient': 0.0}
            ],
      if (chaine) 'rangAssurance': 1,
      if (chaine) 'ticketModerateur': ticket,
      if (chaine) 'partComplementaire': ticket,
      'montantHT': totalPiece,
      'montantTTC': totalPiece,
      'montantRemises': remisePiece,
      // LA TRACE DE LA REMISE (RG-12) : motif, auteur, date, validateur ; seulement sur un volet remisé (une pièce sans remise ne change pas).
      if (remisePiece - convPiece > 0) ...traceRemise,
      if (globalePiece > 0) 'remiseGlobale': globalePiece,
      // LA REMISE CONVENTIONNELLE tracée sur la pièce (VD-03) : son montant, son taux et son libellé (« Remise conventionnelle x % »).
      if (convPiece > 0) ...{
        champRemiseConventionnelle: convPiece,
        champTauxRemiseConventionnelle: t.tauxRemiseConventionnelle,
        champLibelleRemiseConventionnelle: libelleRemiseConventionnelle(t.tauxRemiseConventionnelle),
      },
      'assureur': assPiece > 0 ? compagnie : null,
      if (assPiece > 0 && t.repartition.couvertureId != null) 'couvertureId': t.repartition.couvertureId,
      // LA GRILLE PROPRE DE L'ASSURÉ (11/12/2026) : la pièce dit qu'elle a été calculée sur la grille de la couverture (saisie à la caisse ou à « Assurés et cartes »), jamais
      // sur une convention ; la synthèse de l'encaissement et la régularisation le lisent ici. Absent sinon (les pièces d'avant ne changent pas).
      if (assPiece > 0 && t.repartition.provenanceGrille == provenanceGrilleAssure) 'grilleAppliquee': provenanceGrilleAssure,
      if (assPiece > 0 && bon.isNotEmpty) 'bonPriseEnCharge': bon,
      'souscripteur': sous?['nom'],
      // Le souscripteur de la DATE DU SOIN est figé avec la pièce : le relevé mensuel le lit ici, jamais sur le profil du jour.
      if (assPiece > 0 && sous != null) 'souscripteurId': sous['id'],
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
    if (chaine) chaines.add((pieces.last, ls));
  }

  // LA FACTURE N°2 (rang 2), LIÉE à sa facture parente : calculée sur la BASE du ticket modérateur, elle ne montre que SES montants (aucune somme ni nom de l'assureur principal),
  // porte SON numéro de bon et part au bordereau de SA compagnie. Le caissier n'encaisse que sur elle.
  for (final (parente, ls) in chaines) {
    final c2 = comp!;
    final sous2 = c2.souscripteurId == null ? null : souscripteurs.where((s) => '${s['id']}' == c2.souscripteurId).firstOrNull;
    final ls2 = <Map<String, Object?>>[
      for (final l in ls)
        () {
          final i = indice[l]!;
          final d2 = c2.lignes[i];
          final base = _n(l['partPatient']), q = _n(l['quantite']);
          final part2 = _n(d2['partAssureur']);
          // F3 (09/12/2026) : la remise conventionnelle de la complémentaire réduit SA part et le net de la ligne ; la part du patient ne bouge pas.
          final conv2 = _n(d2[champRemiseConventionnelle]);
          final net = base - conv2;
          return <String, Object?>{
            'nature': l['nature'],
            'designation': l['designation'],
            'quantite': l['quantite'],
            'prixUnitaire': q > 0 ? base / q : base,
            'prixNet': q > 0 ? net / q : net,
            'categorie': l['categorie'],
            if (l['secteur'] != null) 'secteur': l['secteur'],
            if (l['regime'] != null) 'regime': l['regime'],
            // L'article se reconnaît encore (cascade), mais la ligne ne porte pas `produitId` : le stock ne sort qu'une fois, par la facture parente.
            if (l['produitId'] != null) 'code': l['produitId'],
            'montant': net,
            'partAssureur': part2,
            'partPatient': net - part2,
            if (conv2 > 0) champRemiseConventionnelle: conv2,
            'motifCouverture': _vrai(d2['motif']) ? d2['motif'] : null,
            if (d2['exclu'] == true || l['exclu'] == true) 'exclu': true,
            'taux': _vrai(d2['taux']) ? d2['taux'] : 0,
            ..._figerRegle(i < c2.regles.length ? c2.regles[i] : null),
            if (c2.couvertureId != null && part2 > 0) 'couvertureId': c2.couvertureId,
            if (bon2.isNotEmpty && part2 > 0) 'bonPriseEnCharge': bon2,
            if (l['groupeTaxe'] != null) 'groupeTaxe': l['groupeTaxe'],
          };
        }()
    ];
    final base = somme(ls2, (l) => _n(l['montant']));
    final conv2Piece = somme(ls2, (l) => _n(l[champRemiseConventionnelle]));
    final ass2 = somme(ls2, (l) => _n(l['partAssureur']));
    final pat2 = base - ass2;
    final aRegler = saisi < du ? saisi : du;
    final reste = aRegler - dejaRegle;
    final regle2 = reste <= 0 ? 0.0 : (reste < pat2 ? reste : pat2);
    dejaRegle += regle2;
    final statut2 = regle2 >= pat2 ? 'soldee' : (regle2 > 0 ? 'partielle' : 'impayee');
    final numero2 = numeroFormate(serieFacture(false), date: dateFacture, rang: rangDebut + 1 + pieces.length);
    parente['factureComplementaireNumero'] = numero2;
    pieces.add({
      'numero': numero2,
      // LA FACTURE N°2 NE SE NORMALISE PAS (Direction, arbitrage de clôture du 07/12/2026) : sa base, le ticket modérateur, est déjà dans la facture n°1, normalisée
      // sur son montant brut. Elle ne porte ni base ni attente de certification ; l'appelant lui pose le numéro et le code MECeF de la facture n°1 dès qu'ils existent.
      if (mecefActif) 'mecef': false,
      if (mecefActif) 'baseMecef': 0.0,
      if (mecefActif) 'normaliseeParFactureParente': true,
      'patientId': patient['id'],
      'patient': '${patient['nom']} ${patient['prenom']}',
      'patientCode': dissocier ? null : patient['code'],
      'operationDissociee': dissocier,
      'date': dateFacture,
      'type': type,
      'volet': null,
      'libelleVolet': 'Facture complémentaire — sur le ticket modérateur',
      'rangAssurance': 2,
      'factureParenteNumero': parente['numero'],
      'lignes': ls2,
      'montantHT': base,
      'montantTTC': base,
      // F3 (Direction, 09/12/2026) : la remise conventionnelle de la complémentaire, portée par SA facture, au 709000 (paire d'écriture « remise conventionnelle »).
      'montantRemises': conv2Piece,
      if (conv2Piece > 0) ...{
        champRemiseConventionnelle: conv2Piece,
        champTauxRemiseConventionnelle: t.tauxRemiseConventionnelleComplementaire,
        champLibelleRemiseConventionnelle: libelleRemiseConventionnelle(t.tauxRemiseConventionnelleComplementaire),
      },
      'assureur': c2.assureur,
      if (c2.couvertureId != null) 'couvertureId': c2.couvertureId,
      if (bon2.isNotEmpty) 'bonPriseEnCharge': bon2,
      'souscripteur': sous2?['nom'],
      if (sous2 != null) 'souscripteurId': sous2['id'],
      'numeroPolice': sous2?['police'],
      'tauxPriseEnCharge': base != 0 ? arrondiJs(ass2 * 100 / base) : 0,
      'partAssurance': ass2,
      'partPatient': pat2,
      'montantPaye': regle2,
      'reliquat': pat2 - regle2,
      'modePaiement': mode,
      'statutPaiement': statut2,
      // Hors registre fiscal (comme un avoir sans objet) : jamais « en attente de transmission », rien ne sera transmis pour elle.
      if (mecefActif) 'statutMecef': 'sans_objet',
      'proforma': false,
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

// --- LE CLIENT LIBRE (Direction, 06/12/2026, RL-CL-01 à RL-CL-12) ------------------------------------------------------------
const String codeClientLibreComptant = 'CLIENT_LIBRE_COMPTANT';
const String codeClientLibreSansCredit = 'CLIENT_LIBRE_SANS_CREDIT';
const String codeClientLibreSansCheque = 'CLIENT_LIBRE_SANS_CHEQUE_NI_VIREMENT';
const String codeConversionFactureNormalisee = 'CONVERSION_FACTURE_NORMALISEE';
const String codeConversionPasClientLibre = 'CONVERSION_PAS_CLIENT_LIBRE';

final RegExp _modeChequeVirement = RegExp('ch[eè]que|virement', caseSensitive: false);
final RegExp _modeCreditAvance = RegExp('cr[eé]dit|avance|caution', caseSensitive: false);

/// Le mode est-il un CHÈQUE ou un VIREMENT (réservés aux assureurs et aux tiers) ? [mode] : le code ou le libellé du type de versement.
bool modeChequeOuVirement(Object? mode) => _modeChequeVirement.hasMatch('${mode ?? ''}');

/// Le mode est-il un CRÉDIT PATIENT, une AVANCE ou une CAUTION (jamais pour un client libre) ?
bool modeCreditOuAvance(Object? mode) => _modeCreditAvance.hasMatch('${mode ?? ''}');

/// LE REFUS NOMMÉ du règlement d'un CLIENT LIBRE, ou `null` : il règle 100 % au comptant (RL-CL-01 : le total encaissé égale le total de la facture, aucun reliquat, aucun
/// différé), en un ou plusieurs modes (RL-CL-03 : la somme fait 100 %), sans chèque ni virement (RL-CL-04), sans crédit patient, avance ni caution (RL-CL-05).
/// [modes] : les codes ou libellés des modes saisis ; [encaisse] : leur somme ; [differe] : un règlement différé est demandé.
RefusEmission? refusReglementClientLibre({required num total, required num encaisse, required Iterable<Object?> modes, bool differe = false}) {
  if (differe || (encaisse - total).abs() > 0.5) {
    return RefusEmission(codeClientLibreComptant, 'Un Client libre doit régler 100 % au comptant (${money(total)}) ; pour un différé, ouvrir un dossier patient.',
        geste: 'Encaisser le total de la facture, ou choisir un patient du répertoire.');
  }
  for (final m in modes) {
    if (modeChequeOuVirement(m)) {
      return const RefusEmission(codeClientLibreSansCheque, 'Un Client libre ne règle ni par chèque ni par virement : ces modes sont réservés aux assureurs et aux tiers.',
          geste: 'Choisir espèces, Mobile Money ou TPE/carte.');
    }
    if (modeCreditOuAvance(m)) {
      return const RefusEmission(codeClientLibreSansCredit, 'Un Client libre n’a ni crédit patient, ni avance, ni caution : il n’a pas de dossier.',
          geste: 'Choisir espèces, Mobile Money ou TPE/carte ; pour un crédit, ouvrir un dossier patient.');
    }
  }
  return null;
}

/// « CONVERTIR EN DOSSIER PATIENT » (RL-CL-12) : tant que la facture d'un client libre n'est PAS normalisée, elle peut être rattachée au dossier [patient] (créé ou choisi par
/// l'appelant). Rend le patch à écrire sur la facture, ou le refus nommé : une facture normalisée est immuable (RL-CL-08 : elle se corrige par un avoir).
({Map<String, Object?>? patch, RefusEmission? refus}) convertirClientLibreEnPatient(Map<String, Object?> facture, Map<String, Object?> patient, {required String par, required String le}) {
  if (facture['clientLibre'] != true) {
    return (patch: null, refus: RefusEmission(codeConversionPasClientLibre, 'La facture ${facture['numero']} n’est pas celle d’un client libre.', geste: 'Rien à convertir.'));
  }
  if (facture['statutMecef'] == 'valide' && '${facture['numeroMecef'] ?? ''}'.isNotEmpty) {
    return (
      patch: null,
      refus: RefusEmission(codeConversionFactureNormalisee, 'La facture ${facture['numero']} est normalisée (${facture['numeroMecef']}) : elle ne se modifie plus.',
          geste: 'La corriger par un avoir, puis facturer le patient sur son dossier.')
    );
  }
  return (
    patch: {
      'patientId': patient['id'],
      'patient': '${patient['nom'] ?? ''} ${patient['prenom'] ?? ''}'.trim(),
      'patientCode': patient['code'],
      'clientLibre': false,
      'venteComptoir': false,
      'operationDissociee': false,
      'convertiDepuisClientLibre': true,
      'convertiPar': par,
      'convertiLe': le,
    },
    refus: null
  );
}
