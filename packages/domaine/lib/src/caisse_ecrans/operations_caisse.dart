/// LES GESTES DE CAISSE COMPLÉTÉS LE 06/12/2026 : l'écart de clôture PAR MODALITÉ (espèces comptées, totaux TPE et Mobile Money déclarés), les OPÉRATIONS
/// LIBRES (entrées et sorties d'espèces hors facture), les GUICHETS et le PLAFOND DE DÉCAISSEMENT par caissier, l'ÉCHÉANCIER d'un reliquat, l'alerte de
/// reliquat d'un patient, et la VALIDATION par un superviseur d'un remboursement ou d'une annulation.
///
/// Aucune valeur de clinique n'est écrite ici : un guichet, un plafond, un compte de contrepartie se SAISISSENT (fiches datées) ; sans fiche, rien n'est supposé
/// (pas de plafond = aucun plafond réglé, et l'écran le dit). Un refus se nomme (`code`, `motif`, `geste`).
library;

import '../caisse/encaissement.dart' show compteCaisse;
import '../comptabilite/cpa_syscohada.dart' show CpaComptesSyscohada, cpaTypeCaution;
import '../caisse/session_caisse.dart';
import '../caisse/versements.dart';
import '../droits/gestes_reserves.dart' show DroitsGestes, gesteCaisseParametres, gesteCaisseSession;
import '../format/js.dart' show nombreOuZero;
import '../numerotation/numerotation.dart';

bool _vide(Object? v) => v == null || '$v'.trim().isEmpty || '$v' == 'null';
String _t(Object? v) => _vide(v) ? '' : '$v'.trim();
double _n(Object? v) => nombreOuZero(v);
String _jour(Object? v) {
  final s = _t(v);
  return s.length > 10 ? s.substring(0, 10) : s;
}

String _fcfa(num v) {
  final s = v.abs().round().toString();
  final b = StringBuffer(v < 0 ? '-' : '');
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(' ');
    b.write(s[i]);
  }
  return '$b FCFA';
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// CLIENT LIBRE (Direction, 06/12/2026) : ni crédit patient, ni avance, ni caution
// ---------------------------------------------------------------------------------------------------------------------------------------------

const String codeCreditSansDossier = 'CREDIT_SANS_DOSSIER';
const String motifCreditSansDossier = 'Impossible de créer un crédit patient sans dossier nominatif : rembourser directement en caisse';

/// La pièce est-elle celle d'un CLIENT LIBRE (vente sans dossier patient) ? Opération détachée du dossier, ou aucun dossier désigné.
bool pieceDeClientLibre(Map<String, Object?>? f) => f != null && (f['operationDissociee'] == true || _vide(f['patientId']));

/// RL-CL-06 : sur la pièce d'un client libre, un retour ou une annulation ne bascule JAMAIS en crédit patient. Refus nommé, ou `null`.
RefusSession? refusCreditClientLibre(Map<String, Object?>? f) =>
    pieceDeClientLibre(f) ? const RefusSession(codeCreditSansDossier, motifCreditSansDossier, geste: 'Rembourser en espèces, ou convertir d’abord le client en dossier patient.') : null;

// ---------------------------------------------------------------------------------------------------------------------------------------------
// CLÔTURE : L'ÉCART PAR MODALITÉ
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Une ligne de l'état de clôture : un type de versement, ce que le journal de la session en attend, ce que le caissier déclare, l'écart.
class EcartModalite {
  const EcartModalite({required this.type, required this.libelle, required this.theorique, required this.declare, required this.especes});
  final String type, libelle;
  final num theorique;

  /// `null` : rien n'est déclaré pour ce mode (« non déclaré », jamais zéro).
  final num? declare;
  final bool especes;
  num? get ecart => declare == null ? null : declare! - theorique;

  Map<String, Object?> enFiche() => {'type': type, 'libelle': libelle, 'theorique': theorique, 'declare': declare, 'ecart': ecart, 'especes': especes};
}

/// L'ÉCART DE CLÔTURE PAR MODALITÉ d'une session : pour les ESPÈCES, le théorique est celui du tiroir ([totauxSession] : ouverture, encaissements, entrées,
/// sorties) et le déclaré est le billetage compté ; pour chaque autre type (TPE, Mobile Money…), le théorique est le NET encaissé du journal de la session
/// (contre-passations déduites) et le déclaré est le total relevé par le caissier (ticket de télécollecte, solde du compte marchand). Le crédit patient imputé
/// n'est pas une entrée d'argent : il n'a pas de ligne.
List<EcartModalite> ecartsClotureParModalite({
  required Map<String, Object?> session,
  required Iterable<Map<String, Object?>> versements,
  Iterable<Map<String, Object?>> mouvements = const [],
  Iterable<Map<String, Object?>> typesFiches = const [],
  num? especesComptees,
  Map<String, num?> declares = const {},
}) {
  final id = '${session['id']}';
  final especes = codesTypesEspeces(typesFiches);
  final t = totauxSession(session, versements: versements, mouvements: mouvements, typesFiches: typesFiches);
  final nets = <String, num>{};
  for (final v in versements) {
    if ('${v['sessionId']}' != id || v['statut'] == 'archive') continue;
    final type = _t(v['type']);
    if (type == codeTypeCreditPatient || especes.contains(type)) continue;
    nets[type] = (nets[type] ?? 0) + (v['sens'] == sensContrepassation ? -1 : 1) * _n(v['montant']);
  }
  // Un type en service sans versement figure aussi : le caissier peut déclarer un total que le journal n'attend pas (anomalie visible).
  for (final ty in typesVersementEnService(typesFiches)) {
    if (!especes.contains(ty.code) && ty.code != codeTypeCreditPatient) nets.putIfAbsent(ty.code, () => 0);
  }
  for (final k in declares.keys) {
    if (!especes.contains(k)) nets.putIfAbsent(k, () => 0);
  }
  return [
    EcartModalite(
        type: especes.isEmpty ? '' : especes.first,
        libelle: especes.isEmpty ? 'Espèces' : libelleDeType(typesFiches, especes.first),
        theorique: t.theorique,
        declare: especesComptees,
        especes: true),
    for (final e in nets.entries) EcartModalite(type: e.key, libelle: libelleDeType(typesFiches, e.key), theorique: e.value, declare: declares[e.key], especes: false),
  ];
}

const String codeClotureMotifEcartModalite = 'CLOTURE_MOTIF_ECART_MODALITE_REQUIS';

/// Un écart sur un mode HORS ESPÈCES (TPE, Mobile Money déclaré contre le journal) se motive, comme l'écart du tiroir : refus nommé, ou `null`.
RefusSession? refusClotureEcartsModalites(List<EcartModalite> ecarts, {required String motif}) {
  if (motif.trim().isNotEmpty) return null;
  for (final e in ecarts) {
    if (!e.especes && e.ecart != null && e.ecart != 0) {
      return RefusSession(codeClotureMotifEcartModalite, 'Écart de ${_fcfa(e.ecart!)} sur « ${e.libelle} » (déclaré ${_fcfa(e.declare!)}, journal ${_fcfa(e.theorique)}) : un motif est obligatoire.',
          geste: 'Vérifier le ticket de télécollecte ou le solde marchand, puis écrire le motif de l’écart.');
    }
  }
  return null;
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// GUICHETS ET PLAFOND DE DÉCAISSEMENT (fiches datées, saisies par la clinique)
// ---------------------------------------------------------------------------------------------------------------------------------------------

const String colGuichetsCaisse = 'guichetsCaisse';
const String colPlafondsDecaissement = 'plafondsDecaissementCaisse';

const String codeGuichetLibelle = 'GUICHET_LIBELLE_REQUIS';
const String codeGuichetDoublon = 'GUICHET_DOUBLON';
const String codePlafondMontant = 'PLAFOND_MONTANT_INVALIDE';
const String codePlafondCaissier = 'PLAFOND_CAISSIER_REQUIS';
const String codePlafondDate = 'PLAFOND_DATE_REQUISE';
const String codeParametresCaisseGesteEcrans = 'PARAMETRES_CAISSE_GESTE_RESERVE';

RefusSession? _refusReglage(DroitsGestes gestes, String role) => gestes.peut(role, gesteCaisseParametres)
    ? null
    : const RefusSession(codeParametresCaisseGesteEcrans, 'Régler les guichets et les plafonds est le geste réservé « Régler les paramètres de caisse » : votre rôle ne le détient pas.', geste: gesteCaisseParametres);

/// Le contrôle d'un guichet à créer ou à modifier : libellé obligatoire, pas deux guichets en service du même libellé.
RefusSession? refusGuichet({required DroitsGestes gestes, required String role, required String libelle, required Iterable<Map<String, Object?>> existants, String? idExclu}) {
  final r = _refusReglage(gestes, role);
  if (r != null) return r;
  if (libelle.trim().isEmpty) return const RefusSession(codeGuichetLibelle, 'Un guichet porte un libellé (caisse centrale, urgences, pharmacie…).', geste: 'Écrire le libellé du guichet.');
  for (final x in existants) {
    if (x['statut'] == 'archive' || '${x['id']}' == idExclu) continue;
    if (_t(x['libelle']).toLowerCase() == libelle.trim().toLowerCase()) {
      return RefusSession(codeGuichetDoublon, 'Un guichet en service s’appelle déjà « ${_t(x['libelle'])} ».', geste: 'Modifier le guichet existant, ou choisir un autre libellé.');
    }
  }
  return null;
}

/// La fiche d'un guichet : libellé, service de rattachement (libre, vide = non rattaché), postes rattachés (étiquettes de poste), date d'effet.
Map<String, Object?> ficheGuichet({required String libelle, String service = '', List<String> postes = const [], required String depuis, required String auteur}) => {
      'libelle': libelle.trim(),
      if (service.trim().isNotEmpty) 'service': service.trim(),
      'postes': [for (final p in postes) if (p.trim().isNotEmpty) p.trim()],
      'depuis': depuis,
      'auteur': auteur,
      'statut': 'actif',
    };

/// Le guichet auquel un poste est rattaché (première fiche en service qui le cite), ou `null` : « non rattaché ».
Map<String, Object?>? guichetDuPoste(Iterable<Map<String, Object?>> guichets, String poste) {
  if (poste.trim().isEmpty) return null;
  for (final g in guichets) {
    if (g['statut'] == 'archive') continue;
    if ((g['postes'] as List? ?? const []).any((p) => '$p' == poste)) return g;
  }
  return null;
}

/// Le contrôle d'un plafond de décaissement : un caissier, une date d'effet, un montant entier strictement positif.
RefusSession? refusPlafond({required DroitsGestes gestes, required String role, required String caissier, required Object? montant, required String depuis}) {
  final r = _refusReglage(gestes, role);
  if (r != null) return r;
  if (caissier.trim().isEmpty) return const RefusSession(codePlafondCaissier, 'Un plafond de décaissement se rattache à un caissier.', geste: 'Choisir le caissier.');
  if (_jour(depuis).length != 10) return const RefusSession(codePlafondDate, 'Un plafond porte sa date d’effet : il vaut à partir de ce jour.', geste: 'Saisir la date d’effet.');
  final m = _n(montant);
  if (!(m > 0) || m != m.truncateToDouble()) return const RefusSession(codePlafondMontant, 'Le plafond est un entier de francs strictement supérieur à 0.', geste: 'Corriger le montant.');
  return null;
}

/// LE PLAFOND EN VIGUEUR d'un caissier à une date : la fiche en service la plus récente dont la date d'effet n'est pas postérieure. `null` : AUCUN plafond réglé
/// pour ce caissier (rien n'est supposé).
num? plafondDecaissementDe(Iterable<Map<String, Object?>> fiches, {required String caissier, required String date}) {
  Map<String, Object?>? retenue;
  for (final f in fiches) {
    if (f['statut'] == 'archive' || _t(f['caissier']) != caissier) continue;
    final d = _jour(f['depuis']);
    if (d.isEmpty || d.compareTo(_jour(date)) > 0) continue;
    if (retenue == null || d.compareTo(_jour(retenue['depuis'])) >= 0) retenue = f;
  }
  return retenue == null ? null : _n(retenue['montant']);
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// OPÉRATIONS LIBRES : entrées et sorties d'espèces hors facture
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Les catégories d'une opération libre : (code, libellé, sens). Un vocabulaire de l'écran, pas une valeur de clinique : aucun compte n'y est attaché, le
/// compte de contrepartie se CHOISIT au plan comptable à chaque opération.
const List<({String code, String libelle, bool entree})> categoriesOperationLibre = [
  (code: 'approvisionnement', libelle: 'Approvisionnement de la caisse', entree: true),
  (code: 'caution_hospitalisation', libelle: 'Caution d’hospitalisation', entree: true),
  (code: 'autre_entree', libelle: 'Autre entrée', entree: true),
  (code: 'petite_depense', libelle: 'Petite dépense', entree: false),
  (code: 'remise_banque', libelle: 'Remise en banque', entree: false),
  (code: 'versement_coffre', libelle: 'Versement au coffre', entree: false),
  // « Cautions & avances » (Direction, 08/12/2026, nuit) : la caution non consommée se REND au patient par une sortie d'espèces, au compte de la caution.
  (code: 'restitution_caution', libelle: 'Restitution de caution', entree: false),
  (code: 'autre_sortie', libelle: 'Autre sortie', entree: false),
];

/// La marque d'un mouvement né d'une opération libre (champ `nature` du mouvement).
const String natureOperationLibre = 'operation_libre';

const String codeOperationCategorie = 'OPERATION_CATEGORIE_INCONNUE';
const String codeOperationMontant = 'OPERATION_MONTANT_INVALIDE';
const String codeOperationMotif = 'OPERATION_MOTIF_REQUIS';
const String codeOperationCompte = 'OPERATION_COMPTE_CONTREPARTIE';
const String codeOperationPlafond = 'OPERATION_PLAFOND_DEPASSE';
const String codeOperationEspeces = 'OPERATION_ESPECES_INSUFFISANTES';
const String codeOperationPatient = 'OPERATION_PATIENT_REQUIS';

String libelleCategorieOperation(Object? code) {
  for (final c in categoriesOperationLibre) {
    if (c.code == '$code') return c.libelle;
  }
  return _t(code);
}

ResultatMouvement _rm(String code, String motif, String geste) => ResultatMouvement(refus: RefusSession(code, motif, geste: geste));

/// ENREGISTRE UNE OPÉRATION LIBRE dans la session OUVERTE du caissier : une ligne du journal `mouvementsCaisse` et une écriture ÉQUILIBRÉE par construction
/// (deux lignes du même montant, en brouillon, journal de caisse) entre le compte de la caisse et le compte de contrepartie CHOISI au plan comptable.
///
/// Le mouvement porte le sens que le solde théorique de la session sait lire ([sensAlimentation] pour une entrée, [sensRemboursement] pour une sortie) et la
/// marque [natureOperationLibre] avec sa catégorie : le tiroir attendu à la clôture en tient compte sans autre règle.
///
/// Refus nommés : pas de session, geste « Tenir sa caisse » absent, catégorie inconnue, montant, motif vide, compte de contrepartie absent du plan ou égal à
/// celui de la caisse, caution sans patient, sortie au-delà du PLAFOND du caissier ([plafond], `null` = aucun plafond réglé), sortie au-delà des espèces du tiroir.
ResultatMouvement enregistrerOperationLibre({
  required Map<String, Object?>? session,
  required String utilisateur,
  required String nomUtilisateur,
  required String role,
  required DroitsGestes gestes,
  required Iterable<Map<String, Object?>> mouvements,
  required Iterable<Map<String, Object?>> versements,
  required Iterable<Map<String, Object?>> typesFiches,
  required Iterable<Map<String, Object?>> planComptable,
  required String id,
  required String categorie,
  required num montant,
  required String motif,
  required String compteContrepartie,
  required String maintenant,
  String piece = '',
  String patientId = '',
  String patient = '',
  num? plafond,
}) {
  if (session == null || session['statut'] != statutSessionOuverte) {
    return _rm(codeSessionRequise, 'Une opération de caisse s’écrit dans une session ouverte à votre nom.', 'Ouvrir ma caisse.');
  }
  if (!gestes.peut(role, gesteCaisseSession)) {
    return _rm(codeSessionGesteReserve, 'Passer une opération de caisse relève du geste réservé « Tenir sa caisse » : votre rôle ne le détient pas.', gesteCaisseSession);
  }
  final cat = categoriesOperationLibre.where((c) => c.code == categorie).firstOrNull;
  if (cat == null) return _rm(codeOperationCategorie, 'La catégorie « $categorie » n’est pas une catégorie d’opération de caisse.', 'Choisir une catégorie de la liste.');
  if (!(montant > 0) || montant != montant.truncate()) {
    return _rm(codeOperationMontant, 'Le montant d’une opération de caisse est un entier de francs strictement supérieur à 0.', 'Corriger le montant.');
  }
  if (motif.trim().isEmpty) return _rm(codeOperationMotif, 'Une opération de caisse se motive (qui, pourquoi, quelle pièce).', 'Écrire le motif.');
  if ((cat.code == 'caution_hospitalisation' || cat.code == 'restitution_caution') && patientId.trim().isEmpty) {
    return _rm(codeOperationPatient, 'Une caution d’hospitalisation se rattache au dossier du patient qui la verse.', 'Choisir le patient.');
  }
  // LA CAUTION (arbitrage de clôture, 07/12/2026) : trésorerie au débit, 4191 au CRÉDIT — le compte du référentiel SYSCOHADA (paramètre daté, à valider par le comptable), pas un
  // compte choisi à la main. Une caution n'est jamais un produit.
  final compte = cat.code == cpaTypeCaution || cat.code == 'restitution_caution' ? CpaComptesSyscohada.enVigueur().caution : compteContrepartie.trim();
  final auPlan = planComptable.any((c) => c['statut'] != 'archive' && _t(c['num'] ?? c['numero'] ?? c['compte']) == compte);
  if (compte.isEmpty || compte == compteCaisse || !auPlan) {
    return _rm(
        codeOperationCompte,
        compte == compteCaisse
            ? 'Le compte de contrepartie ne peut pas être celui de la caisse : l’écriture serait nulle.'
            : 'Le compte de contrepartie « ${compte.isEmpty ? 'non choisi' : compte} » n’est pas un compte du plan comptable : sans lui l’écriture ne peut pas être équilibrée.',
        'Choisir le compte de contrepartie au plan comptable.');
  }
  if (!cat.entree) {
    if (plafond != null && montant > plafond) {
      return _rm(codeOperationPlafond, 'Cette sortie (${_fcfa(montant)}) dépasse votre plafond de décaissement (${_fcfa(plafond)}).', 'Faire passer l’opération par un caissier habilité, ou faire relever le plafond (Paramètres de caisse).');
    }
    final t = totauxSession(session, versements: versements, mouvements: mouvements, typesFiches: typesFiches);
    if (montant > t.theorique) {
      return _rm(codeOperationEspeces, 'La caisse ne détient que ${_fcfa(t.theorique)} d’espèces : impossible d’en sortir ${_fcfa(montant)}.', 'Réduire le montant, ou approvisionner la caisse.');
    }
  }
  final jour = _jour(maintenant);
  final numero = numeroSuivant('caisse.mouvements', date: jour, existants: mouvements);
  final libelle = '${cat.libelle} — ${motif.trim()}';
  final base = <String, Object?>{
    'numero': numero,
    'date': jour,
    'journal': 'CAI',
    'journalLibelle': 'Journal de caisse-dépenses',
    'libelle': libelle,
    'pieceId': id,
    'pieceNumero': numero,
    'origine': 'Automatique — Caisse (opération libre)',
    'statut': 'brouillon',
  };
  final debit = cat.entree ? compteCaisse : compte;
  final credit = cat.entree ? compte : compteCaisse;
  return ResultatMouvement(mouvement: {
    'id': id,
    'numero': numero,
    'sens': cat.entree ? sensAlimentation : sensRemboursement,
    'nature': natureOperationLibre,
    'categorie': cat.code,
    'categorieLibelle': cat.libelle,
    'entree': cat.entree,
    'montant': montant,
    'sessionId': session['id'],
    'utilisateur': utilisateur,
    'auteur': nomUtilisateur.isEmpty ? utilisateur : nomUtilisateur,
    'caissier': session['utilisateur'],
    'motif': motif.trim(),
    'compteContrepartie': compte,
    if (piece.trim().isNotEmpty) 'pieceJustificative': piece.trim(),
    if (patientId.trim().isNotEmpty) 'patientOperationId': patientId.trim(),
    if (patient.trim().isNotEmpty) 'patientOperation': patient.trim(),
    'date': jour,
    'dateHeure': maintenant,
    'statut': 'actif',
  }, ecritures: [
    {...base, 'compte': debit, 'debit': montant, 'credit': 0.0},
    {...base, 'compte': credit, 'debit': 0.0, 'credit': montant},
  ]);
}

/// Les opérations libres d'un journal de mouvements (les autres mouvements — remboursement d'un bon, alimentation depuis le coffre, trop-perçu — n'en sont pas).
List<Map<String, Object?>> operationsLibres(Iterable<Map<String, Object?>> mouvements) => [
      for (final x in mouvements)
        if (x['nature'] == natureOperationLibre && x['statut'] != 'archive') x
    ];

// ---------------------------------------------------------------------------------------------------------------------------------------------
// RELIQUATS : L'ÉCHÉANCIER À PLUSIEURS ÉCHÉANCES, L'ALERTE À L'ACCUEIL
// ---------------------------------------------------------------------------------------------------------------------------------------------

const String codeEcheancierVide = 'ECHEANCIER_VIDE';
const String codeEcheancierMontant = 'ECHEANCIER_MONTANT_INVALIDE';
const String codeEcheancierDate = 'ECHEANCIER_DATE_INVALIDE';
const String codeEcheancierOrdre = 'ECHEANCIER_DATES_DESORDONNEES';
const String codeEcheancierTotal = 'ECHEANCIER_TOTAL_DIFFERENT';

/// Une échéance : une date promise et un montant.
typedef Echeance = ({String date, num montant});

/// PROPOSE un échéancier de [nombre] échéances égales (le reste sur la dernière), espacées de [pasJours] à partir de [premiere] : une proposition que le
/// comptable corrige échéance par échéance.
List<Echeance> proposerEcheancier({required num montant, required int nombre, required String premiere, required int pasJours}) {
  final k = nombre < 1 ? 1 : nombre;
  final d0 = DateTime.tryParse(premiere);
  if (d0 == null || !(montant > 0)) return const [];
  final part = (montant / k).floor();
  return [
    for (var i = 0; i < k; i++)
      (date: DateTime.utc(d0.year, d0.month, d0.day + pasJours * i).toIso8601String().substring(0, 10), montant: i == k - 1 ? montant - part * (k - 1) : part)
  ];
}

/// LIT un échéancier saisi « date ; montant » (une échéance par ligne ; point-virgule, tabulation ou espaces). Une ligne illisible garde une date vide : le
/// contrôle la nomme.
List<Echeance> lireEcheancier(String texte) {
  final out = <Echeance>[];
  for (final brut in texte.split('\n')) {
    final l = brut.trim();
    if (l.isEmpty) continue;
    final p = l.split(RegExp(r'[;\t]|\s{1,}')).where((x) => x.trim().isNotEmpty).toList();
    final date = p.isEmpty ? '' : p.first.trim();
    final fr = RegExp(r'^(\d{2})/(\d{2})/(\d{4})$').firstMatch(date);
    final isoDate = fr != null ? '${fr.group(3)}-${fr.group(2)}-${fr.group(1)}' : (RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(date) && DateTime.tryParse(date) != null ? date : '');
    final m = p.length < 2 ? 0 : (num.tryParse(p.sublist(1).join().replaceAll(RegExp(r'[^0-9,.\-]'), '').replaceAll(',', '.')) ?? 0);
    out.add((date: isoDate, montant: m));
  }
  return out;
}

/// CONTRÔLE un échéancier : au moins une échéance, des montants entiers positifs, des dates valides et croissantes, et un TOTAL ÉGAL au reste dû.
RefusSession? refusEcheancier(List<Echeance> echeances, {required num reliquat}) {
  if (echeances.isEmpty) return const RefusSession(codeEcheancierVide, 'L’échéancier ne porte aucune échéance.', geste: 'Saisir au moins une échéance (date ; montant).');
  String? avant;
  num total = 0;
  for (final (i, e) in echeances.indexed) {
    if (e.date.isEmpty) return RefusSession(codeEcheancierDate, 'Échéance ${i + 1} : la date n’est pas lisible (JJ/MM/AAAA).', geste: 'Corriger la date.');
    if (!(e.montant > 0) || e.montant != e.montant.truncate()) {
      return RefusSession(codeEcheancierMontant, 'Échéance ${i + 1} : le montant est un entier de francs strictement supérieur à 0.', geste: 'Corriger le montant.');
    }
    if (avant != null && e.date.compareTo(avant) <= 0) {
      return RefusSession(codeEcheancierOrdre, 'Échéance ${i + 1} : sa date doit suivre celle de l’échéance précédente.', geste: 'Ranger les échéances par date croissante.');
    }
    avant = e.date;
    total += e.montant;
  }
  if (total != reliquat) {
    return RefusSession(codeEcheancierTotal, 'Les échéances totalisent ${_fcfa(total)} pour un reste dû de ${_fcfa(reliquat)} : l’échéancier couvre exactement le reste dû.',
        geste: 'Ajuster les montants des échéances.');
  }
  return null;
}

/// L'état d'un échéancier à une date : chaque échéance est « soldée » quand le RÉGLÉ DEPUIS l'engagement la couvre (les règlements s'imputent dans l'ordre des
/// échéances), « en retard » quand sa date est passée sans l'être, « à venir » sinon.
List<({String date, num montant, num regle, String etat})> etatEcheancier(List<Echeance> echeances, {required num regleDepuis, required String aujourdhui}) {
  var dispo = regleDepuis;
  return [
    for (final e in echeances)
      () {
        final r = dispo >= e.montant ? e.montant : (dispo > 0 ? dispo : 0);
        dispo -= r;
        return (date: e.date, montant: e.montant, regle: r, etat: r >= e.montant ? 'soldee' : (e.date.compareTo(_jour(aujourdhui)) < 0 ? 'en_retard' : 'a_venir'));
      }()
  ];
}

/// Les échéances d'un engagement écrit sur une facture (`engagement.echeances`), ou vide.
List<Echeance> echeancesDeFacture(Map<String, Object?> f) {
  final e = f['engagement'];
  if (e is! Map) return const [];
  return [
    for (final x in (e['echeances'] as List? ?? const []))
      if (x is Map) (date: _jour(x['date']), montant: _n(x['montant']))
  ];
}

/// Le réglé depuis l'engagement : le montant de l'engagement moins le reste dû d'aujourd'hui (jamais négatif).
num regleDepuisEngagement(Map<String, Object?> f) {
  final e = f['engagement'];
  if (e is! Map) return 0;
  final r = _n(e['montant']) - _n(f['reliquat']);
  return r < 0 ? 0 : r;
}

/// L'ALERTE DE RELIQUAT d'un patient, pour l'accueil : le nombre de ses factures avec un reste dû, leur total, le nombre d'échéances en retard, et s'il est
/// déclaré insolvable. `null` : le patient ne doit rien.
({int factures, num total, int echeancesEnRetard, bool insolvable})? alerteReliquatPatient(Iterable<Map<String, Object?>> factures, Object? patientId, {required String aujourdhui}) {
  if (_vide(patientId)) return null;
  var k = 0, retard = 0;
  num total = 0;
  var insolvable = false;
  for (final f in factures) {
    if (f['statut'] == 'archive' || f['proforma'] == true || '${f['patientId']}' != '$patientId' || !(_n(f['reliquat']) > 0)) continue;
    k++;
    total += _n(f['reliquat']);
    if (f['insolvable'] == true) insolvable = true;
    final ech = echeancesDeFacture(f);
    if (ech.isNotEmpty) {
      retard += etatEcheancier(ech, regleDepuis: regleDepuisEngagement(f), aujourdhui: aujourdhui).where((e) => e.etat == 'en_retard').length;
    } else if (f['engagement'] is Map && _jour((f['engagement'] as Map)['date']).isNotEmpty && _jour((f['engagement'] as Map)['date']).compareTo(_jour(aujourdhui)) < 0) {
      retard++;
    }
  }
  return k == 0 ? null : (factures: k, total: total, echeancesEnRetard: retard, insolvable: insolvable);
}

/// Le texte de la pastille de l'accueil, ou `null`.
String? libelleAlerteReliquat(({int factures, num total, int echeancesEnRetard, bool insolvable})? a) {
  if (a == null) return null;
  final b = StringBuffer('Reliquat : ${_fcfa(a.total)} sur ${a.factures} facture${a.factures > 1 ? 's' : ''}');
  if (a.echeancesEnRetard > 0) b.write(' — ${a.echeancesEnRetard} échéance${a.echeancesEnRetard > 1 ? 's' : ''} en retard');
  if (a.insolvable) b.write(' — client insolvable');
  return '$b';
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// REMBOURSEMENTS ET ANNULATIONS : LA VALIDATION PAR UN SUPERVISEUR
// ---------------------------------------------------------------------------------------------------------------------------------------------

const String colDemandesRemboursement = 'demandesRemboursement';
const String statutDemandeProposee = 'PROPOSEE';
const String statutDemandeValidee = 'VALIDEE';
const String statutDemandeRefusee = 'REFUSEE';

/// LE SUPERVISEUR est celui qui détient le droit « annuler » de l'écran « Remboursements & annulations » (matrice des droits : le troisième droit d'un écran, que le
/// caissier n'a pas) : aucun rôle n'est écrit ici, la matrice décide et une fiche de rôle l'accorde ou le retire.
const String codeDemandeMotif = 'DEMANDE_MOTIF_OBLIGATOIRE';
const String codeDemandeFacture = 'DEMANDE_FACTURE_REQUISE';
const String codeDemandeGeste = 'DEMANDE_VALIDATION_GESTE_RESERVE';
const String codeDemandeEtat = 'DEMANDE_NON_PROPOSEE';
const String codeDemandeRefusMotif = 'DEMANDE_REFUS_MOTIF_OBLIGATOIRE';

/// PROPOSE un remboursement ou une annulation : la SAISIE est gardée telle quelle, rien n'est exécuté. Motif obligatoire.
({Map<String, Object?>? fiche, RefusSession? refus}) proposerDemandeRemboursement({required Map<String, Object?> saisie, required Map<String, Object?>? facture, required String demandeur, required String maintenant}) {
  if (facture == null) return (fiche: null, refus: const RefusSession(codeDemandeFacture, 'La demande désigne une facture.', geste: 'Choisir la facture concernée.'));
  if (_t(saisie['motif']).isEmpty) {
    return (fiche: null, refus: const RefusSession(codeDemandeMotif, 'Un remboursement ou une annulation se motive : le motif est obligatoire.', geste: 'Écrire le motif.'));
  }
  return (
    fiche: {
      'saisie': {...saisie},
      'factureId': facture['id'],
      'factureNumero': facture['numero'],
      'patient': facture['patient'],
      'nature': saisie['nature'],
      'montant': _n(saisie['montant']),
      'motif': _t(saisie['motif']),
      'demandePar': demandeur,
      'demandeLe': maintenant,
      'date': _jour(maintenant),
      'etat': statutDemandeProposee,
      'statut': 'actif',
    },
    refus: null
  );
}

/// DÉCIDE d'une demande (geste réservé du superviseur) : rend le correctif à poser sur la demande. La validation n'exécute rien elle-même : l'écran passe alors
/// la saisie au moteur des opérations, qui peut encore refuser (la demande reste alors proposée).
({Map<String, Object?>? patch, RefusSession? refus}) deciderDemandeRemboursement({
  required Map<String, Object?> demande,
  required bool droitAnnuler,
  required String superviseur,
  required String maintenant,
  bool refuser = false,
  String motifRefus = '',
}) {
  if (!droitAnnuler) {
    return (
      patch: null,
      refus: const RefusSession(codeDemandeGeste, 'Valider un remboursement ou une annulation est réservé au superviseur (droit « annuler » de l’écran « Remboursements & annulations ») : votre rôle ne le détient pas.',
          geste: 'Faire valider la demande par un superviseur.')
    );
  }
  if (demande['etat'] != statutDemandeProposee) {
    return (patch: null, refus: RefusSession(codeDemandeEtat, 'Cette demande n’attend pas de décision (${demande['etat']}).', geste: 'Choisir une demande proposée.'));
  }
  if (refuser && motifRefus.trim().isEmpty) {
    return (patch: null, refus: const RefusSession(codeDemandeRefusMotif, 'Un refus se motive.', geste: 'Écrire le motif du refus.'));
  }
  return (
    patch: {
      'etat': refuser ? statutDemandeRefusee : statutDemandeValidee,
      'decidePar': superviseur,
      'decideLe': maintenant,
      if (refuser) 'motifRefus': motifRefus.trim(),
    },
    refus: null
  );
}
