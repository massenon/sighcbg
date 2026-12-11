/// LA FACTURE À UN TIERS (Direction de Baguidi, décisions BE 1 à BE 12 du 23/11/2026) : l'entreprise, l'assureur ou la convention qui prend en charge, EN TOUT OU PARTIE, des prestations de
/// UN OU PLUSIEURS patients. Ce module porte les règles PURES (rien n'y écrit, aucune horloge, aucun nom de rôle) : la fiche du tiers (versions datées), la proposition d'une pièce à partir
/// des LIGNES des factures patients (plusieurs patients par pièce, une prestation pour un seul tiers), la décision de l'AIB (geste `aib_tenir`, jamais le caissier), l'émission avec son
/// numéro `FT-AAAA-…` (rang PROVISOIRE du poste émetteur, rang DÉFINITIF donné par la mère), le MONTANT DÛ selon le réglage de clinique à deux modes, les écritures comptables équilibrées
/// (RG-10), la créance par tiers, le règlement reçu et son lettrage, la balance âgée aux tranches lues en base.
///
/// Elle COMPLÈTE la facture à une entreprise née du relevé de M9 (`mecef/facture_tiers_payeur.dart`) : les deux circuits écrivent la MÊME pièce (collection `facturesTiers`, type
/// `tiers_payeur`), lisent le même geste d'émission, réclament les mêmes factures patients et alimentent la MÊME créance (BE 9). La règle de la couverture valide À LA DATE DE FACTURATION
/// (RG-09) n'est PAS ici : elle vit dans `assurances/` et n'est pas touchée.
///
/// AIB ET D4 (« aucune écriture d'AIB subi ») : l'AIB d'une facture à un tiers est de l'AIB COLLECTÉ (la clinique l'ajoute à ce que le tiers lui doit et le reverse à l'État) quand le montant dû
/// est « base + AIB » : l'écriture existe, au compte d'AIB retenu des Paramètres. Dans l'autre mode (le tiers VERSE la base moins l'AIB), ce que le tiers retient est de l'AIB SUBI par la
/// clinique : l'écriture n'est PAS passée (D4), la pièce le dit (`ecritureStatut`) et la décision reste à prendre.
library;

import '../assurances/ass_regles.dart' show AssBornes, assTrancheDe;
import '../droits/gestes_reserves.dart';
import '../mecef/facture_tiers_payeur.dart' show RefusTiersPayeur, colFacturesTiers, fillesDejaReclamees, serieFactureTiers, typeFactureTiersPayeur;
import '../mecef/montants.dart';
import 'aib_taux.dart';
import '../numerotation/numerotation.dart';
import 'cpd_bareme_aib.dart' show CpdFiche;
import 'cpd_parametres_aib.dart' show CpdComptesAib, CpdParametresAib;

/// Les collections propres au tiers (la pièce reste dans [colFacturesTiers], l'avoir dans `avoirs`, BE 12).
const String colTiersPayeurs = 'tiersPayeurs';
const String colReglementsTiers = 'reglementsTiers';
const String colLettragesTiers = 'lettragesTiers';

/// Les séries : le code du tiers (`TP-001`) et le règlement reçu (`RGT-AAAA-nnnn`).
const String serieTiersPayeurs = 'caisse.tiers-payeurs';
const String serieReglementsTiers = 'caisse.reglements-tiers';

/// Les types d'un tiers (le type `assureur` converge avec la facture mensuelle par assureur et la facture mère de M9, BE 9).
const List<String> tiersTypes = ['entreprise', 'assureur', 'convention'];

/// LE RÉGLAGE DU MONTANT DÛ (BE 2) : `base_plus_aib` = le net à payer du moteur MECeF (base + AIB) ; `aib_soustrait` = le tiers verse la base moins l'AIB qu'il retient.
const String cleTiersModeMontantDu = 'tiers.modeMontantDu';
const String tiersModeBasePlusAib = 'base_plus_aib';
const String tiersModeAibSoustrait = 'aib_soustrait';
const List<String> tiersModes = [tiersModeBasePlusAib, tiersModeAibSoustrait];

/// Les bornes de la balance âgée des tiers (jours), lues en base (BE 7) ; valeurs d'attente 30 et 90.
const String cleTiersBalanceBorne1 = 'tiers.balanceAgeeBorne1Jours';
const String cleTiersBalanceBorne2 = 'tiers.balanceAgeeBorne2Jours';

/// Le type porté par l'avoir d'une facture à un tiers (la collection `avoirs` est UNE, BE 12).
const String typeAvoirTiers = 'avoir_tiers_payeur';

/// L'origine d'une pièce : née des lignes d'un ou plusieurs patients, ou du relevé de M9.
const String origineFactureTiersLignes = 'lignes';
const String origineFactureTiersReleve = 'releve';

const String statutFactureTiersBrouillon = 'brouillon';
const String statutFactureTiersEmise = 'actif';

typedef FicheTiers = Map<String, Object?>;

String _s(Object? v) => v == null ? '' : '$v';
bool _vide(Object? v) => v == null || v == '';
String _jour(Object? d) => _s(d).length > 10 ? _s(d).substring(0, 10) : _s(d);
bool _entier(Object? x) => x is num && x.isFinite && x == x.floor();
num _n(Object? v) => v is num ? v : (num.tryParse(_s(v)) ?? 0);
int _i(Object? v) => _n(v).round();
String _montant(num n) => n.round().toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ' ');
String _aaaammjj(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Le verdict d'une fonction pure : les données à écrire, ou le refus nommé (code, motif, geste).
class VerdictTiers {
  const VerdictTiers.ok(Map<String, Object?> this.donnees) : refus = null;
  const VerdictTiers.refus(RefusTiersPayeur this.refus) : donnees = null;
  final Map<String, Object?>? donnees;
  final RefusTiersPayeur? refus;
  bool get ok => donnees != null;
  Map<String, Object?> toJson() => ok ? {'ok': true, ...donnees!} : refus!.toJson();
}

VerdictTiers _non(String code, String motif, String geste) => VerdictTiers.refus(RefusTiersPayeur(code, motif, geste));

DroitsGestes _g(DroitsGestes? g) => g ?? gestesOrigine();

/// Le refus d'un geste réservé, ou null. [quoi] : ce que le rôle voulait faire.
VerdictTiers? _refusGeste(DroitsGestes? gestes, String role, String geste, String code, String quoi) {
  if (role.isNotEmpty && _g(gestes).peut(role, geste)) return null;
  return _non(code, '$quoi est un geste réservé (« $geste ») que votre rôle ne détient pas.',
      'Demander ce geste à un rôle qui le détient, ou le faire accorder au rôle dans « Rôles et permissions › Gestes réservés ».');
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Le réglage du montant dû
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Le mode lu d'une valeur brute : tout ce qui n'est pas un mode connu retombe sur le défaut d'attente `base_plus_aib` (à valider par la Direction).
String tiersModeDe(Object? valeur) => tiersModes.contains(valeur) ? '$valeur' : tiersModeBasePlusAib;

/// LE MONTANT DÛ par le tiers : `base + AIB` (le net à payer du moteur MECeF) ou `base - AIB` (le tiers retient l'AIB sur ce qu'il verse). Sans AIB, les deux modes coïncident.
int tiersMontantDu({required num base, required num aib, required String mode}) => tiersModeDe(mode) == tiersModeAibSoustrait ? (base - aib).round() : (base + aib).round();

/// Le montant dû porté par une pièce : celui que son émission a figé (`montantDu`), sinon le net à payer, sinon le total. Une pièce émise ne se recalcule pas quand le réglage change.
int tiersDuDeLaPiece(FicheTiers f) => f['montantDu'] != null ? _i(f['montantDu']) : (f['netAPayer'] != null ? _i(f['netAPayer']) : (f['net'] != null ? _i(f['net']) : _i(f['montantTTC'])));

/// Une pièce de la créance : émise, du circuit des tiers (les deux origines).
bool tiersEstEmise(FicheTiers f) => f['type'] == typeFactureTiersPayeur && f['statut'] == statutFactureTiersEmise;

/// Le tiers d'une pièce : son code, à défaut (pièce née du relevé avant la convergence) l'IFU de l'acheteur.
String tiersCleDe(FicheTiers f) => !_vide(f['tiersCode']) ? _s(f['tiersCode']) : 'ifu:${_s(f['acheteurIfu'] ?? f['ifuAcheteur'])}';

// ---------------------------------------------------------------------------------------------------------------------------------------------
// La fiche du tiers (versions datées)
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Les champs d'une fiche de tiers (création ou nouvelle version) : refus nommé ou `{champs}`. L'IFU est facultatif à la fiche (exigé à la première facture) mais, s'il est posé, c'est
/// 13 chiffres ([longueurIfu] lu des Paramètres de l'AIB). Le délai de paiement est un entier de 0 à 365 jours ou vide (échéance « non calculable »).
VerdictTiers tiersLireChamps(Map<String, Object?> o, {int longueurIfu = 13}) {
  final nom = _s(o['nom']).trim();
  if (nom.isEmpty) return _non('TIERS_NOM_ABSENT', 'Le nom du tiers payeur est obligatoire.', 'Saisir le nom de l’entreprise, de l’assureur ou de la convention.');
  final ifu = _s(o['ifu']).replaceAll(RegExp('[\\s  ]'), '');
  if (ifu.isNotEmpty && !RegExp('^\\d{$longueurIfu}\$').hasMatch(ifu)) {
    return _non('IFU_INVALIDE', 'L’IFU du tiers payeur (« $ifu ») doit comporter exactement $longueurIfu chiffres.', 'Corriger l’IFU, ou le laisser vide : il sera exigé à la première facture.');
  }
  if (!tiersTypes.contains(o['type'])) {
    return _non('TIERS_TYPE_INCONNU', 'Le type « ${_s(o['type'])} » n’existe pas (${tiersTypes.join(', ')}).', 'Choisir un type de la liste.');
  }
  int? delai;
  if (!_vide(o['delaiPaiementJours'])) {
    final d = o['delaiPaiementJours'] is num ? o['delaiPaiementJours'] as num : num.tryParse(_s(o['delaiPaiementJours']));
    if (d == null || !_entier(d) || d < 0 || d > 365) {
      return _non('TIERS_DELAI_INVALIDE', 'Le délai de paiement (« ${o['delaiPaiementJours']} ») est un nombre entier de jours de 0 à 365.',
          'Saisir un entier, ou laisser vide (délai non convenu : l’échéance est alors non calculable).');
    }
    delai = d.toInt();
  }
  return VerdictTiers.ok({'nom': nom, 'ifu': ifu.isEmpty ? null : ifu, 'type': o['type'], 'delaiPaiementJours': delai});
}

/// La version d'un tiers EN VIGUEUR à [date] parmi les [versions] (une pièce lit SA date), ou null.
FicheTiers? tiersALaDate(Iterable<FicheTiers> versions, String code, String date) {
  FicheTiers? r;
  final tri = [for (final v in versions) if (v['statut'] != 'archive' && v['code'] == code) v]..sort((a, b) => _s(a['dateEffet']).compareTo(_s(b['dateEffet'])));
  for (final v in tri) {
    if (_s(v['dateEffet']).compareTo(date) <= 0 && (_vide(v['dateFin']) || _s(v['dateFin']).compareTo(date) >= 0)) r = v;
  }
  return r;
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// La proposition (brouillon) à partir des lignes des factures patients
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Ce que le tiers a déjà pris d'une ligne de facture patient : la somme des montants des pièces des tiers (brouillons compris : un brouillon RÉSERVE sa ligne) hors [saufId], hors
/// pièces entièrement contre-passées par avoir.
int tiersDejaAuxTiers(Iterable<FicheTiers> pieces, Object? factureId, Object? ligneId, {Object? saufId}) {
  var t = 0;
  for (final f in pieces) {
    if (f['statut'] == 'archive' || f['type'] != typeFactureTiersPayeur || (saufId != null && f['id'] == saufId)) continue;
    if (_n(f['montantAvoirs']) > 0 && _n(f['montantAvoirs']) >= _n(f['montantTTC']) && tiersEstEmise(f)) continue;
    for (final l in (f['lignes'] as List? ?? const [])) {
      final x = (l as Map).cast<String, Object?>();
      if (x['factureId'] == factureId && x['ligneId'] == ligneId) t += _i(x['montant']);
    }
  }
  return t;
}

/// Les lignes d'une facture patient avec ce qui reste facturable à un tiers : montant de la ligne, moins la part de l'assureur, moins la part du personnel, moins ce qui est déjà aux
/// tiers. Une ligne SANS prix est « non calculable » (disponible `null`, jamais zéro). Une ligne déjà encaissée par le patient n'est pas facturable (BE 11 : le tiers est facturé AVANT
/// l'encaissement). Refus nommé pour une pro-forma, un avoir, une facture archivée ou introuvable.
VerdictTiers tiersLignesFacturables(FicheTiers? facture, Iterable<FicheTiers> piecesTiers, {Object? saufId}) {
  if (facture == null || facture['statut'] == 'archive') {
    return _non('FACTURE_PATIENT_INTROUVABLE', 'La facture du patient demandée n’existe pas.', 'Choisir une facture du registre.');
  }
  if (facture['proforma'] == true) return _non('FACTURE_PATIENT_PROFORMA', 'Une pro-forma n’est pas une vente : elle ne se refacture pas à un tiers.', 'Choisir la facture de vente.');
  if (facture['type'] == 'Avoir' || _n(facture['montantTTC']) < 0) return _non('FACTURE_PATIENT_AVOIR', 'Un avoir ne se refacture pas à un tiers.', 'Choisir la facture de vente.');
  // BE 11 : le tiers se facture AVANT l'encaissement. Une facture patient déjà NORMALISÉE (numéro MECeF posé) ne se réduit plus : elle ne se réécrit pas.
  if (_s(facture['numeroMecef']).isNotEmpty) {
    return _non('FACTURE_PATIENT_NORMALISEE', 'La facture ${_s(facture['numero'])} est déjà normalisée (${_s(facture['numeroMecef'])}) : une pièce normalisée ne se réécrit pas, le tiers se facture AVANT l’encaissement.', 'Choisir une facture non normalisée, ou corriger celle-ci par un avoir.');
  }
  return VerdictTiers.ok({
    'facture': facture,
    'lignes': [
      for (final l0 in (facture['lignes'] as List? ?? const []))
        () {
          final l = (l0 as Map).cast<String, Object?>();
          final net = l['montant'] == null ? null : _i(l['montant']);
          final ass = _i(l['partAssureur']), pers = _i(l['partPersonnel']);
          final deja = tiersDejaAuxTiers(piecesTiers, facture['id'], l['id'], saufId: saufId);
          final manque = l['prixManquant'] != null && l['prixManquant'] != false;
          final encaissee = _n(l['montantRegle']) > 0;
          final dispo = net == null || manque ? null : (encaissee ? 0 : (net - ass - pers - deja < 0 ? 0 : net - ass - pers - deja));
          return <String, Object?>{'ligneId': l['id'], 'designation': l['designation'], 'montant': net, 'dejaAuxTiers': deja, 'disponible': dispo, 'encaissee': encaissee};
        }()
    ],
  });
}

/// PROPOSER une facture à un tiers (brouillon, AUCUN numéro, aucune décision d'AIB) : [demandees] = `{factureId, ligneId, montant}`. Plusieurs patients par pièce sont permis (BE 4) ;
/// une ligne n'est jamais facturée deux fois au-delà de ce qui reste (une prestation, un seul tiers), jamais si une facture du relevé de M9 ou une facture mère la réclame déjà.
/// Ordre des refus : geste, date, tiers, version à la date, acheteur (IFU et nom), lignes.
VerdictTiers tiersProposer({
  required String role,
  DroitsGestes? gestes,
  required String tiersCode,
  required String date,
  required Iterable<FicheTiers> tiersVersions,
  required List<Map<String, Object?>> demandees,
  required FicheTiers? Function(Object? factureId) facturePatient,
  Iterable<FicheTiers> piecesTiers = const [],
  Iterable<FicheTiers> facturesMere = const [],
  required String auteur,
  required String instant,
  int longueurIfu = 13,
  String? note,
}) {
  final droit = _refusGeste(gestes, role, gesteEmettreFactureTiers, 'FACTURE_TIERS_RESERVEE', 'Proposer une facture à un tiers payeur');
  if (droit != null) return droit;
  if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(date)) return _non('FACTURE_TIERS_DATE_INVALIDE', 'La date de la pièce est illisible.', 'Choisir la date de la facture.');
  final versions = [for (final v in tiersVersions) if (v['statut'] != 'archive' && v['code'] == tiersCode) v];
  if (versions.isEmpty) return _non('TIERS_INCONNU', 'Le tiers payeur « $tiersCode » n’existe pas.', 'Choisir un tiers payeur de la liste, ou le créer.');
  final t = tiersALaDate(versions, tiersCode, date);
  if (t == null) return _non('TIERS_SANS_VERSION', 'Le tiers payeur $tiersCode n’a pas de version en vigueur au $date.', 'Choisir une date postérieure à sa première version, ou poser une version.');
  final ifu = _s(t['ifu']).replaceAll(RegExp('[\\s  ]'), '');
  // L'IFU N'EST PLUS EXIGÉ d'un tiers payeur (décision du 01/12/2026 : l'IFU ne se demande qu'au paiement des salaires et des prestations de service) ; posé, il est contrôlé.
  if (ifu.isNotEmpty && !RegExp('^\\d{$longueurIfu}\$').hasMatch(ifu)) return _non('IFU_INVALIDE', 'L’IFU du tiers (« $ifu ») doit comporter exactement $longueurIfu chiffres.', 'Corriger l’IFU du tiers payeur.');
  if (_s(t['nom']).trim().isEmpty) return _non('NOM_ACHETEUR_ABSENT', 'Le nom du tiers payeur est obligatoire sur la pièce.', 'Renseigner le nom du tiers sur sa fiche.');
  if (demandees.isEmpty) return _non('FACTURE_TIERS_SANS_LIGNE', 'Une facture à un tiers se rattache à au moins une prestation d’un patient.', 'Choisir une ou plusieurs lignes de factures de patients.');
  final reclamees = fillesDejaReclamees(facturesMere: facturesMere, facturesTiers: [for (final f in piecesTiers) if (f['origine'] != origineFactureTiersLignes) f]);
  final lignes = <Map<String, Object?>>[];
  final vus = <String>{};
  var reste = 0;
  final patients = <String, Map<String, Object?>>{};
  for (final d in demandees) {
    final cle = '${d['factureId']}#${d['ligneId']}';
    if (!vus.add(cle)) return _non('FACTURE_TIERS_LIGNE_DOUBLE', 'La ligne ${d['ligneId']} est répétée dans la pièce.', 'Une ligne ne figure qu’une fois : saisir son montant en une fois.');
    final fac = facturePatient(d['factureId']);
    final lf = tiersLignesFacturables(fac, piecesTiers);
    if (!lf.ok) return VerdictTiers.refus(lf.refus!);
    final f = lf.donnees!['facture'] as FicheTiers;
    final rec = reclamees['${f['numero'] ?? f['id']}'];
    if (rec != null) {
      return _non('FILLE_DEJA_FACTUREE', 'La facture ${f['numero']} est déjà réclamée par $rec : une prestation ne se facture qu’à un seul tiers.', 'Retirer la pièce qui la réclame par un avoir, ou choisir une autre ligne.');
    }
    final lg = [for (final l in (lf.donnees!['lignes'] as List).cast<Map<String, Object?>>()) if (l['ligneId'] == d['ligneId']) l].firstOrNull;
    if (lg == null) return _non('FACTURE_TIERS_LIGNE_INCONNUE', 'La ligne « ${d['ligneId']} » n’existe pas sur la facture ${f['numero']}.', 'Choisir une ligne de la facture du patient.');
    if (lg['encaissee'] == true) {
      return _non('FACTURE_TIERS_APRES_ENCAISSEMENT', 'La ligne « ${lg['designation']} » est déjà encaissée par le patient : le tiers se facture AVANT l’encaissement.', 'Facturer le tiers avant que la caisse n’encaisse la ligne.');
    }
    if (lg['disponible'] == null) {
      return _non('FACTURE_TIERS_PRIX_MANQUANT', 'La ligne « ${lg['designation']} » n’a pas de prix : son montant est non calculable (ce n’est pas zéro).', 'Poser le prix de la prestation avant de la facturer au tiers.');
    }
    final mt = d['montant'] is num ? d['montant'] as num : num.tryParse(_s(d['montant']));
    if (mt == null || !_entier(mt) || mt <= 0) {
      return _non('FACTURE_TIERS_MONTANT_INVALIDE', 'Le montant pris en charge de « ${lg['designation']} » (« ${d['montant']} ») est un entier de FCFA strictement positif.', 'Saisir le montant que le tiers prend en charge.');
    }
    final dispo = _i(lg['disponible']);
    if (mt > dispo) {
      return _non('FACTURE_TIERS_MONTANT_DEPASSE',
          'Le montant demandé pour « ${lg['designation']} » (${_montant(mt)}) dépasse ce qui reste facturable à un tiers (${_montant(dispo)} : montant de la ligne, moins la part de l’assureur, moins ce qui est déjà facturé à un tiers).', 'Réduire le montant.');
    }
    lignes.add({
      'factureId': f['id'],
      'factureNumero': f['numero'],
      'ligneId': lg['ligneId'],
      'designation': lg['designation'],
      'montant': mt.toInt(),
      'patientId': f['patientId'],
      'patientNom': f['patient'],
      'patientCode': f['patientCode'],
    });
    patients['${f['patientId']}'] = {'patientId': f['patientId'], 'patientNom': f['patient'], 'patientCode': f['patientCode']};
    reste += dispo - mt.toInt();
  }
  final base = lignes.fold<int>(0, (n, l) => n + (l['montant'] as int));
  final cles = [for (final l in lignes) '${l['factureNumero']}#${l['ligneId']}:${l['montant']}']..sort();
  final m = mecefMontants(lignes: _lignesMecef(lignes), totalAttendu: base, aibTaux: 0);
  if (!m.ok) return _non(m.refus!.code, m.refus!.motif, m.refus!.geste);
  return VerdictTiers.ok({
    'statut': statutFactureTiersBrouillon,
    'type': typeFactureTiersPayeur,
    'origine': origineFactureTiersLignes,
    'tiersCode': tiersCode,
    'tiersVersionId': t['id'],
    'tiersVersion': t['version'],
    'tiersNom': t['nom'],
    'tiersType': t['type'],
    'acheteurIfu': ifu,
    'acheteurNom': _s(t['nom']).trim(),
    'tiersAdresse': t['adresse'],
    'delaiPaiementJours': t['delaiPaiementJours'],
    'patients': patients.values.toList(),
    'patientIds': patients.keys.toList(),
    'date': date,
    'lignes': lignes,
    'piecesFilles': [for (final l in lignes) '${l['factureNumero']}'].toSet().toList(),
    'base': base,
    'montantTTC': base,
    'partPatientRestante': reste,
    'sourcesCle': cles.join('|'),
    'numero': null,
    'aibDecision': null,
    'proposePar': auteur,
    'proposeLe': instant,
    if (_s(note).trim().isNotEmpty) 'note': _s(note).trim(),
  });
}

List<Map<String, Object?>> _lignesMecef(List<Map<String, Object?>> lignes) => [
      for (final l in lignes)
        {
          'id': l['ligneId'],
          'designation': l['designation'],
          'quantite': 1,
          'prixUnitaire': l['montant'],
          'montantBrut': l['montant'],
          'remise': 0,
          'partAssureur': 0,
          'partPersonnel': 0,
        }
    ];

// ---------------------------------------------------------------------------------------------------------------------------------------------
// La décision de l'AIB (jamais le caissier)
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// La DÉCISION de l'AIB d'un brouillon, par un rôle qui détient `aib_tenir` (décision du 01/12/2026) : appliquer au TAUX SAISI (décimal permis) en disant QUI la porte — la clinique
/// l'AJOUTE à sa facture (`base_plus_aib`) ou l'assureur la RETIENT au règlement (`aib_soustrait`) : tous les assureurs ne la retiennent pas — ou ne pas appliquer (motif
/// obligatoire, taux 0). Plus de barème, plus de refus `AIB_SANS_BAREME` (D1, D8 supprimées). Une pièce émise ne se redécide pas.
VerdictTiers tiersDeciderAib({
  required String role,
  DroitsGestes? gestes,
  required FicheTiers facture,
  required Map<String, Object?> saisie,
  required String acteur,
  required String instant,
  // Barème fermé (01/12/2026) : ces deux arguments ne sont plus lus ; ils restent acceptés le temps que les appelants cessent de les passer.
  Iterable<CpdFiche> situations = const [],
  Iterable<CpdFiche> versions = const [],
  CpdParametresAib? parametres,
}) {
  final droit = _refusGeste(gestes, role, gesteAibTenir, 'IMPUTATION_AIB_RESERVEE', 'Décider de l’AIB d’une facture à un tiers');
  if (droit != null) return droit;
  if (facture['statut'] != statutFactureTiersBrouillon) {
    return _non('FACTURE_TIERS_EMISE', 'La facture ${_s(facture['numero'])} est émise : une pièce émise ne se réécrit jamais, son AIB non plus.', 'La corriger par un avoir, puis refaire la facture.');
  }
  final appliquer = saisie['appliquer'];
  if (appliquer != true && appliquer != false) {
    return _non('AIB_DECISION_ABSENTE', 'Le comptable n’a pas décidé : appliquer l’AIB à cette facture ou non. Le logiciel propose, il ne décide jamais.', 'Répondre « appliquer » ou « ne pas appliquer ».');
  }
  final motif = _s(saisie['motif']).trim();
  final dec = <String, Object?>{'appliquer': appliquer, 'decidePar': acteur, 'decideRole': role, 'decideLe': instant};
  if (appliquer == false) {
    if (motif.isEmpty) return _non('AIB_MOTIF_ABSENT', 'Ne pas appliquer l’AIB se motive (l’acheteur paie lui-même son AIB, exonération).', 'Saisir le motif de la décision.');
    dec..['motif'] = motif..['taux'] = 0;
    return VerdictTiers.ok({'decision': dec});
  }
  final refusTaux = aibControlerTaux(saisie['taux']);
  if (refusTaux != null) return _non('AIB_TAUX_INVALIDE', refusTaux.replaceFirst('AIB_TAUX_INVALIDE : ', ''), 'Saisir le taux de l’AIB de cette facture (exemple : 2,5).');
  final t = aibLireTaux(saisie['taux'])!;
  if (t == 0) return _non('AIB_TAUX_NUL', 'Appliquer l’AIB à 0 % ne retient rien.', 'Saisir le taux, ou choisir « ne pas appliquer l’AIB » avec son motif.');
  // QUI PORTE L'AIB (01/12/2026) : dit par l'agent (la clinique l'ajoute / l'assureur la retient) ; non dit, la pièce suit le réglage de la clinique (`tiers.modeMontantDu`).
  final mode = _s(saisie['mode']).trim();
  if (mode.isNotEmpty && !tiersModes.contains(mode)) {
    return _non('AIB_MODE_INCONNU', 'Le mode « $mode » n’existe pas : la clinique ajoute l’AIB à sa facture, ou l’assureur la retient au règlement.', 'Choisir l’une des deux.');
  }
  dec
    ..['taux'] = t == t.roundToDouble() ? t.toInt() : t;
  if (mode.isNotEmpty) dec['mode'] = mode;
  if (motif.isNotEmpty) dec['motif'] = motif;
  return VerdictTiers.ok({'decision': dec});
}

/// Le taux d'AIB effectif d'une pièce : celui de la DÉCISION (0 si « ne pas appliquer »). Sans décision : null (le contrôle d'émission refuse).
num? tiersTauxEffectif(FicheTiers f) {
  final dec = f['aibDecision'];
  if (dec is! Map || (dec['appliquer'] != true && dec['appliquer'] != false)) return null;
  if (dec['appliquer'] != true) return 0;
  return aibLireTaux(dec['taux']) ?? 0;
}

/// Qui porte l'AIB d'une pièce : le mode de SA décision (01/12/2026), sinon [modeReglage] (le réglage `tiers.modeMontantDu`, pièces antérieures).
String tiersModeDeLaPiece(FicheTiers f, String modeReglage) {
  final dec = f['aibDecision'];
  return dec is Map && tiersModes.contains(dec['mode']) ? '${dec['mode']}' : tiersModeDe(modeReglage);
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Le numéro : rang provisoire du poste, rang définitif de la mère
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Un numéro provisoire porte `PROV-` à la place du rang (aucun numéro définitif ne lui ressemble) : `FT-2026-PROV-PF1-0001`.
bool tiersNumeroProvisoire(Object? numero) => RegExp(r'^[A-Z]+-\d{4}-PROV-').hasMatch(_s(numero));

/// Le numéro PROVISOIRE d'une pièce émise sur le poste [poste] : l'année est celle de la DATE DE LA PIÈCE, le rang suit les provisoires de CE poste déjà écrites (archivées comprises).
String tiersNumeroFactureProvisoire({required Object? date, required String poste, required Iterable<FicheTiers> pieces}) {
  final p = poste.replaceAll(RegExp(r'[^A-Za-z0-9]'), '').toUpperCase();
  final cle = p.isEmpty ? 'X' : p;
  final an = anneeDePiece(date);
  var max = 0;
  for (final f in pieces) {
    final m = RegExp('^[A-Z]+-$an-PROV-$cle-(\\d+)\$').firstMatch(_s(f['numero']));
    if (m != null) {
      final n = int.parse(m.group(1)!);
      if (n > max) max = n;
    }
  }
  return numeroProvisoire(serieFactureTiers, date: date, suffixe: '$cle-${(max + 1).toString().padLeft(4, '0')}');
}

/// Le numéro DÉFINITIF (la mère, ou un poste qui tient la numérotation) : le plus grand rang définitif de l'année de la pièce, plus un ; les provisoires ne comptent pas.
String tiersNumeroFactureDefinitif({required Object? date, required Iterable<FicheTiers> pieces}) => numeroSuivant(serieFactureTiers, date: date, existants: [
      for (final f in pieces)
        if (!tiersNumeroProvisoire(f['numero'])) f
    ]);

/// LA MÈRE : le rang définitif d'une pièce reçue avec un numéro PROVISOIRE ; `null` si le numéro est déjà définitif (il ne se réécrit jamais). [numeros] : tous les numéros de la mère.
String? tiersNumeroDefinitifDe(String provisoire, Iterable<Object?> numeros) {
  final m = RegExp(r'^([A-Z]+)-(\d{4})-PROV-').firstMatch(provisoire);
  if (m == null) return null;
  return tiersNumeroFactureDefinitif(date: m.group(2), pieces: [for (final n in numeros) {'numero': n}]);
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// L'émission
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Les montants de la pièce à une date, au taux de la DÉCISION et selon le MODE du réglage : les champs à poser à l'émission. Les montants de la normalisation sont entiers.
VerdictTiers tiersMontantsEmission(FicheTiers f, {required String mode, num tauxTvaCourant = 0}) {
  final taux = tiersTauxEffectif(f);
  if (taux == null) {
    return _non('TIERS_AIB_DECISION_ABSENTE', 'L’AIB de cette facture n’est pas décidé : le logiciel propose le taux du barème, il ne l’impose jamais.',
        'Faire poser la décision (appliquer ou non, taux, qui la porte) par un rôle qui détient le geste « Tenir l’AIB ».');
  }
  final lignes = [for (final l in (f['lignes'] as List)) (l as Map).cast<String, Object?>()];
  final m = mecefMontants(lignes: _lignesMecef(lignes), totalAttendu: f['base'] as num, aibTaux: taux, tauxTvaCourant: tauxTvaCourant);
  if (!m.ok) return _non(m.refus!.code, m.refus!.motif, m.refus!.geste);
  final mt = m.montants!;
  final mm = tiersModeDeLaPiece(f, mode);
  return VerdictTiers.ok({
    'aibTaux': taux,
    'aibMontant': mt.aib,
    if ((f['aibDecision'] as Map)['situation'] != null) 'aibSituation': (f['aibDecision'] as Map)['situation'],
    'montantTTC': mt.total,
    'montantHT': mt.ht,
    'tva': mt.tva,
    'netAPayer': mt.net,
    'baseMecef': mt.base,
    'modeMontantDu': mm,
    'montantDu': tiersMontantDu(base: mt.base, aib: mt.aib, mode: mm),
  });
}

/// Le contrôle d'ÉMISSION d'un brouillon : geste, pièce encore brouillon, acheteur, décision de l'AIB posée. Refus nommé ou null.
VerdictTiers? tiersControleEmission({required String role, DroitsGestes? gestes, required FicheTiers facture}) {
  final droit = _refusGeste(gestes, role, gesteEmettreFactureTiers, 'FACTURE_TIERS_RESERVEE', 'Émettre une facture à un tiers payeur');
  if (droit != null) return droit;
  if (facture['statut'] != statutFactureTiersBrouillon) {
    return _non('FACTURE_TIERS_DEJA_EMISE', 'La facture ${_s(facture['numero'])} est déjà émise : elle ne se réémet ni ne se réécrit.', 'La corriger par un avoir.');
  }
  if (_s(facture['acheteurIfu']).isEmpty) return _non('IFU_ACHETEUR_REQUIS', 'L’IFU de l’acheteur est obligatoire.', 'Poser l’IFU sur la fiche du tiers.');
  if (_s(facture['acheteurNom']).trim().isEmpty) return _non('NOM_ACHETEUR_ABSENT', 'Le nom de l’acheteur est obligatoire.', 'Renseigner le nom du tiers.');
  if (tiersTauxEffectif(facture) == null) {
    return _non('TIERS_AIB_DECISION_ABSENTE', 'Le comptable n’a pas décidé de l’AIB de cette facture : le logiciel propose le taux du barème, il ne l’impose jamais.',
        'Faire poser la décision (appliquer ou non, taux, qui la porte) par un rôle qui détient le geste « Tenir l’AIB ».');
  }
  return null;
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Les écritures de la facture et de l'avoir (RG-10)
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Ce que la comptabilité reçoit : les écritures (équilibrées, en BROUILLON) ou la raison pour laquelle aucune n'est passée.
class EcrituresTiers {
  const EcrituresTiers(this.ecritures, {this.nonPassee, this.motif});
  final List<Map<String, Object?>> ecritures;

  /// `aib_subi` : le mode « AIB soustrait du montant versé » ferait de l'AIB retenu par le tiers de l'AIB SUBI (D4 : aucune écriture).
  final String? nonPassee;
  final String? motif;
  bool get passee => ecritures.isNotEmpty;
}

const String ecritureNonPasseeAibSubi = 'aib_subi';

Map<String, Object?> _baseEcriture(FicheTiers f, String date, String libelleOrigine, String pieceId) => {
      'numero': _s(f['numero']),
      'date': date,
      'journal': 'VTE',
      'journalLibelle': 'Journal des ventes',
      'pieceId': pieceId,
      'pieceNumero': _s(f['numero']),
      'origine': libelleOrigine,
      'statut': 'brouillon',
    };

bool _equilibre(List<Map<String, Object?>> e) => e.fold<int>(0, (n, x) => n + _i(x['debit'])) == e.fold<int>(0, (n, x) => n + _i(x['credit']));

/// L'écriture de la facture à un tiers à l'émission : débit Clients du montant dû ; crédit Prestations du hors taxes, crédit TVA. Équilibrée par construction ; une pièce qui ne le
/// serait pas est refusée (RG-10). L'AIB (décision du 01/12/2026) :
/// * la clinique l'AJOUTE à sa facture (`base_plus_aib`) : crédit du compte d'AIB retenu ou collecté (dette envers l'État) ; dû = base + AIB ;
/// * l'assureur la RETIENT au règlement (`aib_soustrait`) : débit du compte d'AIB SUBI (créance sur l'État, récupérable sur l'impôt sur les bénéfices) ; dû = base − AIB.
///   L'ancienne règle (D4 : aucune écriture d'AIB subi) ne bloque plus l'écriture : la Direction veut la facture passée en comptabilité.
EcrituresTiers ecrituresFactureTiers(FicheTiers f, {required CpdComptesAib comptes, String? compteClients, String? compteProduit, String? compteTva}) {
  final aib = _i(f['aibMontant']);
  final retenueParLeTiers = aib > 0 && tiersModeDe(f['modeMontantDu']) == tiersModeAibSoustrait;
  final ht = _i(f['montantHT']), tva = _i(f['tva']), du = _i(f['montantDu']);
  final b = _baseEcriture(f, _jour(f['date']), 'Facture à un tiers payeur', _s(f['id']));
  final e = <Map<String, Object?>>[
    {...b, 'compte': compteClients ?? '411000', 'compteLibelle': 'Clients', 'libelle': 'Facture ${_s(f['numero'])} — ${_s(f['tiersNom'] ?? f['acheteurNom'])}', 'debit': du, 'credit': 0},
    if (retenueParLeTiers)
      {...b, 'compte': comptes.subi, 'compteLibelle': 'AIB subi (créance sur l’État)', 'libelle': 'AIB retenu par ${_s(f['tiersNom'] ?? f['acheteurNom'])} — ${_s(f['numero'])}', 'debit': aib, 'credit': 0},
    {...b, 'compte': compteProduit ?? '706000', 'compteLibelle': 'Prestations de services', 'libelle': 'Prise en charge par ${_s(f['tiersNom'] ?? f['acheteurNom'])} — ${_s(f['numero'])}', 'debit': 0, 'credit': ht},
    if (tva > 0) {...b, 'compte': compteTva ?? '443000', 'compteLibelle': 'État — TVA facturée', 'libelle': 'TVA — ${_s(f['numero'])}', 'debit': 0, 'credit': tva},
    if (aib > 0 && !retenueParLeTiers) {...b, 'compte': comptes.retenu, 'compteLibelle': 'AIB retenu (dette envers l’État)', 'libelle': 'AIB collecté — ${_s(f['numero'])}', 'debit': 0, 'credit': aib},
  ];
  return _equilibre(e) ? EcrituresTiers(e) : const EcrituresTiers([], nonPassee: 'desequilibre', motif: 'La pièce ne s’équilibre pas : aucune écriture n’est passée.');
}

/// La contre-passation d'un AVOIR (partiel ou total) de [montant] sur la pièce [f] : chaque composante (hors taxes, TVA, AIB) se répartit au prorata CUMULÉ, de sorte que la somme des
/// avoirs refasse exactement la facture. Débit Prestations, débit TVA, débit AIB retenu ; crédit Clients de la somme. Sans écriture d'émission (mode AIB soustrait, pièce antérieure),
/// l'avoir n'en passe pas non plus.
EcrituresTiers ecrituresAvoirFactureTiers(FicheTiers f, {required num montant, required String numeroAvoir, required String pieceAvoirId, required String jour, required CpdComptesAib comptes, String? compteClients, String? compteProduit, String? compteTva}) {
  final aib = _i(f['aibMontant']);
  final retenueParLeTiers = aib > 0 && tiersModeDe(f['modeMontantDu']) == tiersModeAibSoustrait;
  // Une pièce émise AVANT le 01/12/2026 en mode « AIB soustrait » n'a passé aucune écriture (ancienne D4) : son avoir n'en passe pas non plus.
  if (retenueParLeTiers && f['ecritureStatut'] == 'non_passee') {
    return const EcrituresTiers([], nonPassee: ecritureNonPasseeAibSubi, motif: 'La facture n’a passé aucune écriture (ancienne règle D4) : son avoir n’en passe pas non plus.');
  }
  final ttc = _n(f['montantTTC']);
  if (ttc <= 0) return const EcrituresTiers([]);
  final avant = _n(f['montantAvoirs']);
  int part(num total) {
    final cumul = avant + montant;
    final apres = cumul >= ttc ? total : (total * cumul / ttc).round();
    final av = avant >= ttc ? total : (total * avant / ttc).round();
    return (apres - av).round();
  }

  final ht = part(_n(f['montantHT'])), tva = part(_n(f['tva'])), a = part(aib);
  final b = {..._baseEcriture({...f, 'numero': numeroAvoir}, jour, 'Facture d’avoir', pieceAvoirId), 'journal': 'VTE', 'journalLibelle': 'Journal des ventes'};
  final e = <Map<String, Object?>>[
    {...b, 'compte': compteProduit ?? '706000', 'compteLibelle': 'Prestations de services', 'libelle': 'Contre-passation — ${_s(f['numero'])}', 'debit': ht, 'credit': 0},
    if (tva > 0) {...b, 'compte': compteTva ?? '443000', 'compteLibelle': 'État — TVA facturée', 'libelle': 'TVA — avoir $numeroAvoir', 'debit': tva, 'credit': 0},
    if (a > 0 && !retenueParLeTiers) {...b, 'compte': comptes.retenu, 'compteLibelle': 'AIB retenu (dette envers l’État)', 'libelle': 'AIB annulé — avoir $numeroAvoir', 'debit': a, 'credit': 0},
    if (a > 0 && retenueParLeTiers) {...b, 'compte': comptes.subi, 'compteLibelle': 'AIB subi (créance sur l’État)', 'libelle': 'AIB subi annulé — avoir $numeroAvoir', 'debit': 0, 'credit': a},
    {...b, 'compte': compteClients ?? '411000', 'compteLibelle': 'Clients', 'libelle': 'Créance réduite — avoir $numeroAvoir', 'debit': 0, 'credit': retenueParLeTiers ? ht + tva - a : ht + tva + a},
  ];
  return _equilibre(e) ? EcrituresTiers(e) : const EcrituresTiers([], nonPassee: 'desequilibre', motif: 'L’avoir ne s’équilibre pas : aucune écriture n’est passée.');
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// La créance, le règlement reçu, le lettrage, la balance âgée
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Le lien d'un lettrage à sa FACTURE : l'identifiant de la pièce (partagé entre postes), ou, à défaut, son numéro.
bool tiersLieAFacture(FicheTiers piece, FicheTiers f) {
  if (piece['factureTiersId'] != null && piece['factureTiersId'] == f['id']) return true;
  final n = _s(piece['factureNumero']);
  return piece['factureTiersId'] == null && n.isNotEmpty && n == _s(f['numero']) && _s(piece['tiersCode'] ?? tiersCleDe(f)) == tiersCleDe(f);
}

/// Le lien d'un lettrage à son RÈGLEMENT : l'identifiant, ou (tiers, référence du paiement), unique par tiers.
bool tiersLieAReglement(FicheTiers lettrage, FicheTiers r) {
  if (lettrage['reglementId'] != null && lettrage['reglementId'] == r['id']) return true;
  final ref = _s(lettrage['reglementRef']).toLowerCase();
  return lettrage['reglementId'] == null && ref.isNotEmpty && ref == _s(r['referencePaiement']).toLowerCase() && _s(lettrage['tiersCode']) == _s(r['tiersCode']);
}

/// Ce qu'un avoir retire de la créance d'une pièce : le dû en entier si les avoirs couvrent la pièce, sinon au prorata.
int tiersReductionAvoirs(FicheTiers f) {
  final av = _n(f['montantAvoirs']), ttc = _n(f['montantTTC']);
  if (av <= 0 || ttc <= 0) return 0;
  final du = tiersDuDeLaPiece(f);
  return av >= ttc ? du : (du * av / ttc).round();
}

/// La créance d'UNE pièce émise : montant dû, moins les avoirs, moins les lettrages actifs. Jamais négative ; 0 pour une pièce non émise.
int tiersCreanceFacture(FicheTiers f, Iterable<FicheTiers> lettrages) {
  if (!tiersEstEmise(f)) return 0;
  var l = 0;
  for (final x in lettrages) {
    if (x['statut'] != 'archive' && tiersLieAFacture(x, f)) l += _i(x['montant']);
  }
  final dette = tiersDuDeLaPiece(f) - tiersReductionAvoirs(f) - l;
  return dette < 0 ? 0 : dette;
}

/// Ce qui reste à lettrer d'un règlement reçu (un TROP-PERÇU reste non lettré, sans remboursement géré).
int tiersResteNonLettre(FicheTiers r, Iterable<FicheTiers> lettrages) {
  var l = 0;
  for (final x in lettrages) {
    if (x['statut'] != 'archive' && tiersLieAReglement(x, r)) l += _i(x['montant']);
  }
  return _i(r['montant']) - l;
}

/// Un règlement reçu d'un tiers : contrôles de saisie (le geste d'émission l'autorise). Refus nommé ou les champs à écrire.
VerdictTiers tiersValiderReglement({
  required String role,
  DroitsGestes? gestes,
  required Map<String, Object?> saisie,
  required Iterable<FicheTiers> tiersVersions,
  required Iterable<FicheTiers> reglements,
  required String aujourdhui,
}) {
  final droit = _refusGeste(gestes, role, gesteEmettreFactureTiers, 'REGLEMENT_TIERS_RESERVE', 'Enregistrer un règlement reçu d’un tiers payeur');
  if (droit != null) return droit;
  final code = _s(saisie['tiersCode']);
  if (![for (final v in tiersVersions) if (v['statut'] != 'archive' && v['code'] == code) v].isNotEmpty) {
    return _non('TIERS_INCONNU', 'Le tiers payeur « $code » n’existe pas.', 'Choisir un tiers payeur de la liste.');
  }
  final mt = saisie['montant'] is num ? saisie['montant'] as num : num.tryParse(_s(saisie['montant']));
  if (mt == null || !_entier(mt) || mt <= 0) return _non('REGLEMENT_TIERS_MONTANT_INVALIDE', 'Le montant du règlement (« ${saisie['montant']} ») est un entier de FCFA strictement positif.', 'Saisir le montant reçu.');
  final ref = _s(saisie['referencePaiement']).trim();
  if (ref.isEmpty) return _non('REGLEMENT_TIERS_REFERENCE_ABSENTE', 'La référence du paiement (chèque, virement, bordereau) est obligatoire.', 'Saisir la référence portée par le moyen de paiement.');
  final date = _s(saisie['date']).isEmpty ? aujourdhui : _jour(saisie['date']);
  if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(date)) return _non('REGLEMENT_TIERS_DATE_INVALIDE', 'La date du règlement est illisible.', 'Choisir la date de réception.');
  if (_s(saisie['mode']).trim().isEmpty) return _non('REGLEMENT_TIERS_MODE_ABSENT', 'Le mode de règlement est obligatoire (virement, chèque, espèces).', 'Choisir le mode.');
  for (final r in reglements) {
    if (r['statut'] != 'archive' && r['tiersCode'] == code && _s(r['referencePaiement']).toLowerCase() == ref.toLowerCase()) {
      return _non('REGLEMENT_TIERS_DEJA_SAISI', 'Le règlement $ref de ce tiers est déjà enregistré (${r['numero']}).', 'Ne pas le saisir deux fois.');
    }
  }
  return VerdictTiers.ok({'tiersCode': code, 'date': date, 'montant': mt.toInt(), 'mode': _s(saisie['mode']).trim(), 'referencePaiement': ref});
}

/// Le LETTRAGE d'un règlement sur des factures : `{lettre, resteNonLettre}` ou le refus nommé, dans l'ordre : geste, règlement, vide, puis par pièce (doublon, émise, autre tiers, montant
/// entier positif, au-delà du dû), enfin au-delà du reste du règlement. N'écrit rien.
VerdictTiers tiersLettrer({
  required String role,
  DroitsGestes? gestes,
  required FicheTiers? reglement,
  required List<Map<String, Object?>> affectations,
  required Iterable<FicheTiers> factures,
  required Iterable<FicheTiers> lettrages,
}) {
  final droit = _refusGeste(gestes, role, gesteCorrigerFactureTiers, 'LETTRAGE_TIERS_RESERVE', 'Lettrer un règlement de tiers payeur');
  if (droit != null) return droit;
  if (reglement == null || reglement['statut'] == 'archive') return _non('REGLEMENT_TIERS_INTROUVABLE', 'Le règlement demandé n’existe pas.', 'Choisir un règlement de la liste.');
  if (affectations.isEmpty) return _non('LETTRAGE_TIERS_VIDE', 'Aucune facture n’est choisie : un lettrage affecte le règlement à au moins une facture.', 'Choisir la ou les factures.');
  final reste = tiersResteNonLettre(reglement, lettrages);
  var somme = 0;
  final vues = <Object?>{};
  for (final a in affectations) {
    final id = a['factureTiersId'];
    final f = [for (final x in factures) if (x['id'] == id) x].firstOrNull;
    if (!vues.add(id)) return _non('LETTRAGE_TIERS_FACTURE_DOUBLE', 'La facture est répétée dans le lettrage.', 'Une ligne par facture.');
    if (f == null || !tiersEstEmise(f)) return _non('LETTRAGE_TIERS_FACTURE_INCONNUE', 'La facture « ${_s(id)} » n’existe pas ou n’est pas émise.', 'Choisir une facture émise.');
    if (tiersCleDe(f) != _s(reglement['tiersCode'])) {
      return _non('LETTRAGE_TIERS_AUTRE_TIERS', 'La facture ${f['numero']} est celle du tiers ${tiersCleDe(f)}, le règlement vient de ${reglement['tiersCode']}.', 'Lettrer un règlement sur les factures de SON tiers.');
    }
    final m = a['montant'] is num ? a['montant'] as num : num.tryParse(_s(a['montant']));
    if (m == null || !_entier(m) || m <= 0) {
      return _non('LETTRAGE_TIERS_MONTANT_INVALIDE', 'Le montant lettré sur ${f['numero']} (« ${_s(a['montant'])} ») est un entier de FCFA strictement positif.', 'Saisir le montant.');
    }
    final du = tiersCreanceFacture(f, lettrages);
    if (m > du) return _non('LETTRAGE_TIERS_DEPASSE', 'Le montant lettré sur ${f['numero']} dépasse ce qui reste dû ($du).', 'Réduire le montant.');
    somme += m.toInt();
  }
  if (somme > reste) return _non('LETTRAGE_TIERS_AU_DELA_DU_REGLEMENT', 'Le lettrage ($somme) dépasse le reste à lettrer du règlement ${reglement['numero']} ($reste).', 'Réduire les montants.');
  return VerdictTiers.ok({'lettre': somme, 'resteNonLettre': reste - somme});
}

/// L'échéance d'une pièce : sa date + le délai du tiers ; sans délai convenu, `null` (« non calculable », jamais zéro).
String? tiersEcheance(FicheTiers f) {
  final delai = f['delaiPaiementJours'];
  if (delai == null || _s(delai).isEmpty) return null;
  final d = DateTime.tryParse('${_jour(f['date'])}T00:00:00Z');
  if (d == null) return null;
  return _aaaammjj(d.add(Duration(days: _i(delai))));
}

/// La BALANCE ÂGÉE des tiers à [date] : une ligne par tiers (facturé, dû, tranches d'ancienneté lues en base), les règlements non lettrés dits à part. Les pièces non émises n'y comptent pas ;
/// une échéance sans délai convenu est NON CALCULABLE (comptée à part, jamais zéro). Les deux circuits (lignes, relevé) y figurent (BE 9).
Map<String, Object?> tiersCreances({
  required String date,
  required Iterable<FicheTiers> factures,
  required Iterable<FicheTiers> lettrages,
  required Iterable<FicheTiers> reglements,
  required AssBornes bornes,
}) {
  final par = <String, Map<String, Object?>>{};
  for (final f in factures) {
    if (!tiersEstEmise(f)) continue;
    final dette = tiersCreanceFacture(f, lettrages);
    final l = par.putIfAbsent(
        tiersCleDe(f),
        () => {'code': tiersCleDe(f), 'nom': f['tiersNom'] ?? f['acheteurNom'], 'type': f['tiersType'], 'factures': 0, 'facture': 0, 'du': 0, 'tranche1': 0, 'tranche2': 0, 'tranche3': 0, 'enRetard': 0, 'echeanceIncalculable': 0});
    l['factures'] = (l['factures'] as int) + 1;
    l['facture'] = (l['facture'] as int) + tiersDuDeLaPiece(f);
    l['du'] = (l['du'] as int) + dette;
    if (dette > 0) {
      final age = DateTime.parse('${date}T00:00:00Z').difference(DateTime.parse('${_jour(f['date'])}T00:00:00Z')).inDays;
      final t = assTrancheDe(age, bornes: bornes);
      l[t] = (l[t] as int) + dette;
      final ech = tiersEcheance(f);
      if (ech == null) {
        l['echeanceIncalculable'] = (l['echeanceIncalculable'] as int) + dette;
      } else if (ech.compareTo(date) < 0) {
        l['enRetard'] = (l['enRetard'] as int) + dette;
      }
    }
  }
  final cles = par.keys.toList()..sort();
  final lignes = [for (final k in cles) par[k]!];
  final nonLettres = [
    for (final r in reglements)
      if (r['statut'] != 'archive' && tiersResteNonLettre(r, lettrages) > 0) {'id': r['id'], 'tiersCode': r['tiersCode'], 'reste': tiersResteNonLettre(r, lettrages)}
  ];
  return {
    'lignes': lignes,
    'total': lignes.fold<int>(0, (n, l) => n + (l['du'] as int)),
    'nonLettre': nonLettres.fold<int>(0, (n, r) => n + (r['reste'] as int)),
    'nonLettres': nonLettres,
  };
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Ce qui ne se réécrit plus
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Les champs d'une pièce ÉMISE qui ne se réécrivent plus (les traces MECeF, les avoirs portés et le numéro provisoire remplacé par la mère évoluent).
const List<String> tiersChampsFiges = [
  'tiersCode', 'tiersVersionId', 'tiersVersion', 'tiersNom', 'acheteurIfu', 'acheteurNom', 'tiersAdresse', 'delaiPaiementJours', 'date', 'lignes', 'base', 'montantHT', 'tva', 'montantTTC',
  'aibDecision', 'aibTaux', 'aibMontant', 'netAPayer', 'montantDu', 'modeMontantDu', 'partPatientRestante', 'sourcesCle', 'patients'
];

/// Le refus d'une écriture qui réécrit une pièce émise, tenu par la MÈRE au rejeu comme par le magasin du poste. [avant] : la fiche d'avant (null à la création) ; [apres] : telle qu'elle
/// serait. Le numéro ne change que de provisoire à définitif de la même année. Rend `{code, motif, geste}` ou null.
Map<String, String>? tiersRefusRejeu(FicheTiers? avant, FicheTiers apres) {
  if (avant == null || avant['statut'] != statutFactureTiersEmise || avant['origine'] != origineFactureTiersLignes) return null;
  String j(Object? o) => _s(o is Map || o is List ? o.toString() : o);
  for (final k in tiersChampsFiges) {
    if (avant.containsKey(k) && j(avant[k]) != j(apres[k])) {
      return {
        'code': 'FACTURE_TIERS_FIGEE',
        'motif': 'La facture à un tiers ${_s(avant['numero'])} est émise : le champ « $k » ne se réécrit jamais (une pièce émise se corrige par un avoir).',
        'geste': 'Émettre un avoir, puis refaire la facture.'
      };
    }
  }
  final na = _s(avant['numero']), nb = _s(apres['numero']);
  if (na != nb) {
    final annee = RegExp(r'^[A-Z]+-(\d{4})-').firstMatch(na)?.group(1);
    final okChange = tiersNumeroProvisoire(na) && !tiersNumeroProvisoire(nb) && annee != null && RegExp('^[A-Z]+-$annee-\\d+\$').hasMatch(nb);
    if (!okChange) {
      return {'code': 'FACTURE_TIERS_NUMERO_FIGE', 'motif': 'Le numéro $na est posé : seul le rang définitif de la mère remplace un numéro provisoire.', 'geste': 'Laisser le numéro tel que la mère l’a attribué.'};
    }
  }
  if (_s(avant['numeroMecef']).isNotEmpty && _s(avant['numeroMecef']) != _s(apres['numeroMecef'])) {
    return {'code': 'FACTURE_TIERS_NUMERO_MECEF_FIGE', 'motif': 'Un numéro MECeF posé ne se réécrit jamais.', 'geste': 'Laisser le numéro tel que l’appareil l’a rendu.'};
  }
  return null;
}

