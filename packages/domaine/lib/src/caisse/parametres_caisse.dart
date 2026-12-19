/// LES PARAMÈTRES DE CAISSE ET LES SUITES DE LA CAISSE PAR SESSIONS (Direction de Baguidi, réponses du 23/11/2026, nuit).
///
///  * COUPURES du franc CFA : un référentiel éditable (`coupuresCaisse`) : créer, modifier, archiver (RG-14, annulable) une coupure ; refus nommés (valeur, nature, doublon, dernière coupure).
///  * COMPTE DU COFFRE : choisi parmi les comptes de trésorerie du plan comptable, jamais la caisse elle-même (l'écriture d'alimentation serait nulle).
///  * REMISE EXCEPTIONNELLE : au-delà du seuil réglé (`caisse.seuilRemisePct`, PROPOSITION de 10 % à valider), la remise exige l'autorisation d'un rôle qui détient le geste
///    `caisse_autoriser_remise` ; refus nommé sans ([refusRemiseExceptionnelle]).
///  * CRÉDIT PATIENT : le reliquat d'un patient (trop-perçu, avoir non remboursé) est un CRÉDIT rattaché à son dossier, jamais au caissier. Il se rembourse (bon validé) ou s'IMPUTE sur la
///    prochaine pièce du patient : un versement de type [codeTypeCreditPatient], sans mouvement d'espèces, écriture équilibrée (débit 4191 : le crédit est consommé, crédit 706 : le produit
///    est constaté à l'ENCAISSEMENT, l'imputation en est un ; jamais de 411, que ce logiciel n'écrit pas pour un patient), plafonné au solde du crédit ([creditPatientDisponible] en tient compte).
///    Écritures du crédit (OPTION A, Direction, 23/11/2026) : trop-perçu conservé = débit 571 / crédit 4191 ; imputation = débit 4191 / crédit 706, son annulation = débit 706 / crédit 4191 ;
///    remboursement du crédit = débit 4191 / crédit 571 ; avoir non remboursé en espèces = débit 706 (ou compte de rabais) / crédit 4191, puis remboursement débit 4191 / crédit 571 (net : débit 706 /
///    crédit 571, sans 411). Les comptes viennent de [ComptesCaisse] (paramètres, graines « à valider »).
///  * NATURE « CONSOMMABLE » : la nature de ligne et la nature de facture « Consommables » (graine « à valider ») ventilent le brouillard de caisse.
///
/// Ne confondre : le crédit patient (argent que la clinique DOIT au patient) et le « reliquat » d'une facture (reste dû par le patient) sont deux choses ; l'écran « Reliquats » garde le second sens.
library;

import '../droits/gestes_reserves.dart' show DroitsGestes, gesteCaisseAutoriserRemise, gesteCaisseParametres;
import '../format/js.dart';
import '../parametres/definitions.dart' show cleCaisseSeuilRemisePct, definitionDeParametre;
import 'avoir.dart' show montantCreditDeLAvoir;
import 'comptes_caisse.dart';
import 'encaissement.dart' show compteCaisse;
import 'session_caisse.dart';
import 'versements.dart';

double _n(Object? v) => nombreOuZero(v);
bool _actif(Map<String, Object?> f) => f['statut'] != 'archive' && f['actif'] != false;

// ---------------------------------------------------------------------------------------------------------------------------------------------
// GESTE ET COUPURES
// ---------------------------------------------------------------------------------------------------------------------------------------------

const String codeParametresCaisseGeste = 'CAISSE_PARAMETRES_GESTE_RESERVE';
const String codeCoupureValeur = 'COUPURE_VALEUR_INVALIDE';
const String codeCoupureNature = 'COUPURE_NATURE_INCONNUE';
const String codeCoupureDoublon = 'COUPURE_DOUBLON';
const String codeCoupureIntrouvable = 'COUPURE_INTROUVABLE';
const String codeCoupureDerniere = 'COUPURE_DERNIERE_EN_SERVICE';
const String codeCoffreCompteInconnu = 'COFFRE_COMPTE_INCONNU';
const String codeCoffreCompteCaisse = 'COFFRE_COMPTE_EST_LA_CAISSE';

/// Les natures d'une coupure (une donnée d'affichage : `billet` ou `piece`).
const Map<String, String> naturesCoupure = {'billet': 'Billet', 'piece': 'Pièce'};

/// Le geste réservé des paramètres de caisse : `null` s'il est détenu, sinon le refus nommé.
RefusSession? refusParametresCaisse(DroitsGestes gestes, String role) => gestes.peut(role, gesteCaisseParametres)
    ? null
    : const RefusSession(codeParametresCaisseGeste, 'Régler les paramètres de caisse est le geste réservé « Régler les paramètres de caisse » : votre rôle ne le détient pas.', geste: gesteCaisseParametres);

/// Les coupures du référentiel à AFFICHER : celles de la base ; référentiel vide, les valeurs d'attente (même règle que [coupuresEnService]). Archivées comprises, la plus grande d'abord.
List<Map<String, Object?>> coupuresPourEcran(Iterable<Map<String, Object?>> fiches) {
  final f = fiches.toList();
  final l = [...(f.isEmpty ? coupuresCaisseSemence() : f)]..sort((a, b) {
      final c = _n(b['valeur']).compareTo(_n(a['valeur']));
      return c != 0 ? c : '${a['nature']}'.compareTo('${b['nature']}');
    });
  return l;
}

/// Le contrôle d'une coupure à créer ou à modifier. [idExclu] : la coupure modifiée (elle ne fait pas doublon avec elle-même). Rend le refus nommé, ou `null`.
RefusSession? refusCoupure({
  required DroitsGestes gestes,
  required String role,
  required Object? valeur,
  required String nature,
  required Iterable<Map<String, Object?>> existantes,
  String? idExclu,
}) {
  final g = refusParametresCaisse(gestes, role);
  if (g != null) return g;
  final v = valeur is num ? valeur : num.tryParse('${valeur ?? ''}'.trim());
  if (v == null || !(v > 0) || v != v.truncate()) {
    return const RefusSession(codeCoupureValeur, 'La valeur d’une coupure est un entier de francs strictement supérieur à 0.', geste: 'Corriger la valeur.');
  }
  if (!naturesCoupure.containsKey(nature)) {
    return const RefusSession(codeCoupureNature, 'La nature d’une coupure est « billet » ou « pièce ».', geste: 'Choisir billet ou pièce.');
  }
  for (final x in existantes.isEmpty ? coupuresCaisseSemence() : existantes) {
    if ('${x['id']}' == idExclu || !_actif(x)) continue;
    if (_n(x['valeur']) == v && '${x['nature']}' == nature) {
      return RefusSession(codeCoupureDoublon, 'Une coupure en service a déjà cette valeur et cette nature (${x['libelle'] ?? '${x['valeur']}'}).', geste: 'Modifier la coupure existante, ou l’archiver avant d’en créer une autre.');
    }
  }
  return null;
}

/// La fiche d'une coupure créée par la clinique : sa valeur n'est plus une valeur d'attente.
Map<String, Object?> ficheCoupure({required Object? valeur, required String nature, required int ordre, String libelle = ''}) {
  final v = _n(valeur).toInt();
  return {
    'valeur': v,
    'nature': nature,
    'libelle': libelle.trim().isEmpty ? '${naturesCoupure[nature]} de $v' : libelle.trim(),
    'actif': true,
    'ordre': ordre,
    'aConfirmer': false,
    'source': 'Saisie par la clinique (Paramètres de caisse).',
  };
}

/// Archiver une coupure : jamais la DERNIÈRE en service (aucun billetage ne serait plus possible).
RefusSession? refusArchivageCoupure({required DroitsGestes gestes, required String role, required Iterable<Map<String, Object?>> existantes, required String id}) {
  final g = refusParametresCaisse(gestes, role);
  if (g != null) return g;
  final toutes = existantes.isEmpty ? coupuresCaisseSemence() : existantes;
  if (!toutes.any((x) => '${x['id']}' == id)) return const RefusSession(codeCoupureIntrouvable, 'Cette coupure n’existe pas.', geste: 'Choisir une coupure du référentiel.');
  if (!toutes.any((x) => '${x['id']}' != id && _actif(x))) {
    return const RefusSession(codeCoupureDerniere, 'C’est la dernière coupure en service : sans elle, aucun billetage n’est possible.', geste: 'Créer une autre coupure avant d’archiver celle-ci.');
  }
  return null;
}

/// Le compte du coffre : vide (désactivé, l'alimentation est alors refusée en le disant), sinon un compte de TRÉSORERIE du plan (si le plan est connu) et jamais la caisse.
RefusSession? refusCompteCoffre(String compte, Iterable<Map<String, Object?>> plan) {
  final c = compte.trim();
  if (c.isEmpty) return null;
  if (c == compteCaisse) {
    return const RefusSession(codeCoffreCompteCaisse, 'Le compte du coffre ne peut pas être celui de la caisse : l’écriture d’alimentation serait nulle.', geste: 'Choisir le compte du coffre (classe 5), distinct de la caisse.');
  }
  final tresorerie = comptesTresorerieDuPlan(plan);
  if (plan.isNotEmpty && !tresorerie.any((x) => x.num == c)) {
    return RefusSession(codeCoffreCompteInconnu, 'Le compte « $c » n’est pas un compte de trésorerie du plan comptable.', geste: 'Choisir un compte de la classe 5 du plan comptable.');
  }
  return null;
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// REMISE EXCEPTIONNELLE
// ---------------------------------------------------------------------------------------------------------------------------------------------

const String codeRemiseAuDela = 'REMISE_AU_DELA_DU_SEUIL';
const String codeRemiseAutorisationInvalide = 'REMISE_AUTORISATION_INVALIDE';

/// Le seuil EN VIGUEUR : la valeur du paramètre `caisse.seuilRemisePct` ; hors de 0 à 100, ou absente, le défaut de sa définition (la PROPOSITION de 10 % de la pièce, à valider par la Direction).
num seuilRemiseDe(Object? v) => v is num && v.isFinite && v >= 0 && v <= 100 ? v : (definitionDeParametre(cleCaisseSeuilRemisePct)!.defaut as num);

/// La remise de la pièce, en % de son brut.
double pourcentageRemise(num brut, num remises) => brut > 0 ? remises * 100 / brut : 0;

/// Le contrôle d'une remise au regard du seuil : `null` si elle ne dépasse pas le seuil, ou si elle est autorisée (le rôle émetteur détient le geste, ou un autre rôle autorisé la couvre :
/// [autorisePar] et son [roleAutorisateur]). Sinon le refus nommé, qui dit le seuil, son statut « à valider » et le geste.
RefusSession? refusRemiseExceptionnelle({
  required num brut,
  required num remises,
  required num seuilPct,
  required String role,
  required DroitsGestes gestes,
  String autorisePar = '',
  String roleAutorisateur = '',
  // LE PLAFOND EN MONTANT (Direction, 08/12/2026) : au-delà de ce montant par pièce, même sous le pourcentage, la validation est exigée ; 0 = aucun plafond en montant.
  num plafondMontant = 0,
}) {
  final pct = pourcentageRemise(brut, remises);
  final auDelaMontant = plafondMontant > 0 && remises > plafondMontant;
  if (remises <= 0 || (remises * 100 <= seuilPct * brut && !auDelaMontant)) return null;
  if (gestes.peut(role, gesteCaisseAutoriserRemise)) return null;
  if (autorisePar.trim().isNotEmpty) {
    if (roleAutorisateur.isNotEmpty && gestes.peut(roleAutorisateur, gesteCaisseAutoriserRemise)) return null;
    return RefusSession(codeRemiseAutorisationInvalide, '« ${autorisePar.trim()} » ne détient pas le geste réservé « Autoriser une remise exceptionnelle » : son autorisation ne vaut pas.',
        geste: 'Faire autoriser la remise par un rôle qui détient le geste ${gesteCaisseAutoriserRemise}.');
  }
  return RefusSession(codeRemiseAuDela,
      auDelaMontant && remises * 100 <= seuilPct * brut
          ? 'Remise de ${_entier(remises)} F sur la facture : elle dépasse le plafond de ${_entier(plafondMontant)} F (décision de la Direction). Au-delà, seule la Direction accorde la remise.'
          : 'Remise de ${_pct(pct)} % sur la facture : elle dépasse le plafond de ${_pct(seuilPct)} % (décision de la Direction). Au-delà, seule la Direction accorde la remise.',
      geste: 'Faire accorder la remise par la Direction (geste « Autoriser une remise exceptionnelle »), ou la réduire sous le plafond.');
}

String _pct(num v) => (v == v.roundToDouble() ? v.round().toString() : v.toStringAsFixed(1)).replaceAll('.', ',');
String _entier(num v) => v.round().toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ' ');

// ---------------------------------------------------------------------------------------------------------------------------------------------
// CRÉDIT PATIENT
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Le type de versement « Crédit patient » ([codeTypeCreditPatient], défini avec les versements) : intégré, il n'est pas un choix de la clinique mais une règle de comptabilité (le crédit est une
/// dette envers le patient, au 4191).
const String codeCreditInsuffisant = 'CREDIT_INSUFFISANT';
const String codeCreditAutrePatient = 'CREDIT_AUTRE_PATIENT';
const String codeCreditIndisponible = 'CREDIT_PATIENT_INDISPONIBLE';

TypeVersement typeCreditPatient({ComptesCaisse comptes = const ComptesCaisse()}) => TypeVersement(code: codeTypeCreditPatient, libelle: 'Crédit patient (imputé)', compte: comptes.creditPatient, referenceExigee: false);

/// Une ligne de l'historique du crédit d'un patient (le plus ancien d'abord).
class LigneCredit {
  const LigneCredit({required this.date, required this.nature, required this.libelle, required this.montant, this.reference = ''});
  final String date;

  /// `avoir`, `bon`, `remboursement`, `imputation`.
  final String nature;
  final String libelle;

  /// Signé : positif quand le crédit augmente, négatif quand il diminue.
  final num montant;
  final String reference;
}

/// Les patients qui ont un crédit ou un historique de crédit : l'identifiant du patient.
Set<String> patientsAvecCredit(Iterable<Map<String, Object?>> avoirs, {Iterable<Map<String, Object?>> mouvements = const []}) => {
      for (final a in avoirs)
        if (a['statut'] != 'archive' && montantCreditDeLAvoir(a) > 0 && '${a['patientId'] ?? ''}'.isNotEmpty) '${a['patientId']}',
      for (final x in mouvements)
        if (x['sens'] == sensTropPercu && x['statut'] != 'archive' && '${x['patientId'] ?? ''}'.isNotEmpty) '${x['patientId']}',
    };

Set<String> _imputationsAnnulees(Iterable<Map<String, Object?>> versements) => {for (final v in versements) if (v['sens'] == sensContrepassation) '${v['annule']}'};

/// Ce que des versements « Crédit patient » ont consommé du crédit de [patientId] (contre-passations déduites).
num creditImpute(String patientId, Iterable<Map<String, Object?>> versements) {
  final annules = _imputationsAnnulees(versements);
  return versements
      .where((v) => '${v['type']}' == codeTypeCreditPatient && '${v['patientId']}' == patientId && v['sens'] != sensContrepassation && v['statut'] != 'archive' && !annules.contains('${v['id']}'))
      .fold<num>(0, (a, v) => a + _n(v['montant']));
}

/// L'historique du crédit d'un patient : l'avoir qui le crée, le bon de remboursement (validé), le remboursement versé et l'imputation sur une pièce.
List<LigneCredit> historiqueCredit(
  String patientId, {
  required Iterable<Map<String, Object?>> avoirs,
  Iterable<Map<String, Object?>> bons = const [],
  Iterable<Map<String, Object?>> mouvements = const [],
  Iterable<Map<String, Object?>> versements = const [],
}) {
  final l = <LigneCredit>[];
  for (final a in avoirs) {
    // Seule la tranche « trop-payé » d'un avoir est un crédit (07/12/2026) : l'avoir qui solde un reste dû n'apparaît pas.
    if (a['statut'] == 'archive' || '${a['patientId']}' != patientId || montantCreditDeLAvoir(a) <= 0) continue;
    l.add(LigneCredit(date: '${a['date'] ?? ''}', nature: 'avoir', libelle: 'Avoir ${a['reference'] ?? ''} sur la facture ${a['factureNumero'] ?? ''}', montant: montantCreditDeLAvoir(a), reference: '${a['reference'] ?? ''}'));
  }
  for (final x in mouvements) {
    if (x['sens'] == sensTropPercu && '${x['patientId']}' == patientId && x['statut'] != 'archive') {
      l.add(LigneCredit(date: '${x['date'] ?? ''}', nature: 'trop_percu', libelle: 'Trop-perçu conservé${'${x['factureNumero'] ?? ''}'.isEmpty ? '' : ' (reçu ${x['factureNumero']})'}', montant: _n(x['montant']), reference: '${x['numero'] ?? ''}'));
    }
    if (x['sens'] == sensRemboursement && '${x['patientId']}' == patientId && x['statut'] != 'archive') {
      l.add(LigneCredit(date: '${x['date'] ?? ''}', nature: 'remboursement', libelle: 'Remboursé en espèces (${x['motif'] ?? 'remboursement'})', montant: -_n(x['montant']), reference: '${x['numero'] ?? ''}'));
    }
  }
  final annules = _imputationsAnnulees(versements);
  for (final v in versements) {
    if ('${v['type']}' == codeTypeCreditPatient && '${v['patientId']}' == patientId && v['sens'] != sensContrepassation && v['statut'] != 'archive' && !annules.contains('${v['id']}')) {
      l.add(LigneCredit(date: '${v['date'] ?? ''}', nature: 'imputation', libelle: 'Imputé sur la pièce ${v['factureNumero'] ?? ''}', montant: -_n(v['montant']), reference: '${v['numero'] ?? ''}'));
    }
  }
  for (final b in bons) {
    if ('${b['patientId']}' == patientId && (b['statut'] == statutBonPropose || b['statut'] == statutBonValide)) {
      l.add(LigneCredit(date: '${b['propositionLe'] ?? ''}'.length >= 10 ? '${b['propositionLe']}'.substring(0, 10) : '', nature: 'bon', libelle: 'Bon ${b['numero'] ?? ''} ${b['statut'] == statutBonValide ? 'validé' : 'à valider'} (${b['motif'] ?? ''})', montant: 0, reference: '${b['numero'] ?? ''}'));
    }
  }
  l.sort((a, b) => a.date.compareTo(b.date));
  return l;
}

/// Le SOLDE du crédit d'un patient, tel que l'imputation et le bon de remboursement le lisent.
num soldeCredit(String patientId, {required Iterable<Map<String, Object?>> avoirs, Iterable<Map<String, Object?>> bons = const [], Iterable<Map<String, Object?>> mouvements = const [], Iterable<Map<String, Object?>> versements = const []}) =>
    creditPatientDisponible(patientId, avoirs, mouvements, versements: versements, bons: bons);

// ---------------------------------------------------------------------------------------------------------------------------------------------
// NATURE « CONSOMMABLE »
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// La nature de LIGNE « consommable » (à côté de médicament, acte, analyse…) : elle ventile le brouillard de caisse.
const String natureLigneConsommable = 'consommable';

/// Les catégories de PRODUIT du stock qui se vendent comme consommables au patient (le stock les nomme ainsi ; les réactifs et les consommables de laboratoire ne se vendent pas).
const Set<String> categoriesProduitConsommable = {'conso_medical', 'petit_materiel'};

bool produitEstConsommable(Map<String, Object?> produit) => categoriesProduitConsommable.contains('${produit['categorie'] ?? ''}');

/// La graine de la NATURE DE FACTURE « Consommables » (référentiel `naturesFacture`) : « à valider » par la Direction ; la clinique la renomme ou l'archive (RG-14).
Map<String, Object?> natureFactureConsommablesSemence({required int ordre}) => {
      'code': 'CSMB',
      'libelle': 'Consommables',
      'secteur': 'Pharmacie',
      'ordre': ordre,
      'aConfirmer': true,
      'source': 'Graine « à valider » (nature « consommable », brouillard de caisse par médicaments, consommables et actes).',
    };
