/// LA CAISSE PAR SESSIONS (VACATIONS) (Direction de Baguidi, 23/11/2026, « Caisse : sessions de caisse », « reliquats et remboursements »).
///
/// Une SESSION est ce qu'un caissier tient entre l'instant où il OUVRE sa caisse (il déclare, par BILLETAGE, le fond en espèces du tiroir) et l'instant où il la CLÔTURE (il compte, le
/// système compare à ce qu'il doit y avoir). Tant qu'aucune session n'est OUVERTE à son nom et à son poste, la facturation et l'encaissement sont VERROUILLÉS : refus nommé
/// [codeSessionRequise], et l'écran n'offre aucune commande (absentes, pas grisées).
///
///  * OUVERTURE ([ouvrirSession]) : fond déclaré = somme du billetage (coupures lues d'un RÉFÉRENTIEL, `coupuresCaisse`, jamais écrites dans une règle). Il est comparé au montant ATTENDU : le montant
///    FIXE réglé (`caisse.fondDeCaisseFixe`, 0 = aucun), sinon le montant réel compté à la dernière clôture du poste. L'écart est SIGNALÉ dès l'ouverture (`ecartOuverture`) et écrit sur la session ; il
///    n'empêche pas d'ouvrir. UNE SEULE session OUVERTE par caissier et par poste ([codeSessionDejaOuverte]).
///  * RATTACHEMENT : chaque versement, contre-passation, remboursement et alimentation porte `sessionId` (posé par l'appelant avec [sessionOuverteDe]).
///  * THÉORIQUE ([totauxSession]) = ouverture + encaissements espèces − contre-passations espèces − remboursements espèces + alimentations. « Espèces » se lit au COMPTE de trésorerie du type de
///    versement (le compte de la caisse), jamais à un code de type écrit ici.
///  * CLÔTURE ([cloturerSession]) : comptage par billetage, écart = réel − théorique (motif obligatoire s'il n'est pas nul), BROUILLARD par mode et par catégorie ([brouillardDeSession]), statut
///    EN_ATTENTE_VALIDATION ; la VALIDATION ([validerCloture]) est un geste réservé qui la passe à CLOTUREE.
///  * REMBOURSEMENT : un décaissement qui exige un BON validé (`bonsRetour`, [proposerBon] puis [validerBon] par le pharmacien ou le comptable), lié à un AVOIR et donc à son REÇU d'origine : un
///    même avoir ne se rembourse jamais deux fois (cumul plafonné, [codeBonDepasseAvoir]). L'écriture est équilibrée (RG-10) : débit 411 (la créance que l'avoir avait réduite), crédit caisse.
///  * RELIQUAT PATIENT : le crédit d'un patient est l'avoir non remboursé en espèces, rattaché à son DOSSIER ([creditPatientDisponible]), jamais au caissier.
///  * ALIMENTATION depuis le coffre : mouvement interne, écriture équilibrée (débit caisse, crédit compte du coffre réglé aux paramètres).
///  * LIQUIDITÉ ([alerteLiquidite]) : alerte quand les espèces attendues ne couvrent pas les remboursements en attente.
///
/// Les fiches de journal (`mouvementsCaisse`) sont en ajout seul (RG-14) ; une session ne se supprime jamais (statut).
library;

import '../droits/gestes_reserves.dart' show DroitsGestes, gesteCaisseSession, gesteCaisseValiderBonRetour, gesteCaisseValiderCloture;
import '../format/js.dart';
import '../numerotation/numerotation.dart';
import 'encaissement.dart' show compteCaisse;
import 'versements.dart';

const String colSessionsCaisse = 'sessionsCaisse';
const String colMouvementsCaisse = 'mouvementsCaisse';
const String colBonsRetour = 'bonsRetour';
const String colCoupuresCaisse = 'coupuresCaisse';

// Statuts d'une session.
const String statutSessionOuverte = 'OUVERTE';
const String statutSessionEnAttente = 'EN_ATTENTE_VALIDATION';
const String statutSessionCloturee = 'CLOTUREE';

// Sens d'un mouvement de caisse (journal).
const String sensRemboursement = 'remboursement';
const String sensAlimentation = 'alimentation';

// Statuts d'un bon de retour.
const String statutBonPropose = 'PROPOSE';
const String statutBonValide = 'VALIDE';
const String statutBonRefuse = 'REFUSE';

// Refus nommés.
const String codeSessionRequise = 'SESSION_CAISSE_REQUISE';
const String codeSessionDejaOuverte = 'SESSION_DEJA_OUVERTE';
const String codePosteDejaOuvert = 'SESSION_POSTE_DEJA_OUVERT';
const String codeSessionGesteReserve = 'SESSION_GESTE_RESERVE';
const String codeSessionNonOuverte = 'SESSION_NON_OUVERTE';
const String codeSessionAutreCaissier = 'SESSION_AUTRE_CAISSIER';
const String codeSessionNonEnAttente = 'SESSION_NON_EN_ATTENTE';
const String codeBilletageCoupureInconnue = 'BILLETAGE_COUPURE_INCONNUE';
const String codeBilletageQuantiteInvalide = 'BILLETAGE_QUANTITE_INVALIDE';
const String codeClotureMotifEcart = 'CLOTURE_MOTIF_ECART_REQUIS';
const String codeBonAvoirRequis = 'BON_AVOIR_REQUIS';
const String codeBonMotifInconnu = 'BON_MOTIF_INCONNU';
const String codeBonMontantInvalide = 'BON_MONTANT_INVALIDE';
const String codeBonDepasseAvoir = 'BON_DEPASSE_AVOIR';
const String codeBonDepasseCredit = 'BON_DEPASSE_CREDIT';
const String codeBonAvoirDejaRembourse = 'BON_AVOIR_DEJA_REMBOURSE';
const String codeBonGesteReserve = 'BON_GESTE_RESERVE';
const String codeBonNonPropose = 'BON_NON_PROPOSE';
const String codeBonNonValide = 'BON_NON_VALIDE';
const String codeBonDejaRembourse = 'BON_DEJA_REMBOURSE';
const String codeRemboursementEspecesInsuffisantes = 'REMBOURSEMENT_ESPECES_INSUFFISANTES';
const String codeAlimentationMontant = 'ALIMENTATION_MONTANT_INVALIDE';
const String codeAlimentationCompteCoffre = 'ALIMENTATION_COMPTE_COFFRE_A_REGLER';
const String codeAlertLiquidite = 'LIQUIDITE_FAIBLE';
const String codeOuvertureEcart = 'OUVERTURE_ECART';
const String codeMouvementNonModifiable = 'MOUVEMENT_CAISSE_NON_MODIFIABLE';

/// Un refus nommé : le code, ce qui s'est passé, le geste qui corrige (RG : un refus se nomme).
class RefusSession {
  const RefusSession(this.code, this.motif, {this.geste});
  final String code;
  final String motif;
  final String? geste;
  @override
  String toString() => '$code : $motif';
}

bool _vide(Object? v) => v == null || v == '' || v == false;
double _n(Object? v) => nombreOuZero(v);
String _jour(Object? v) {
  final t = '${v ?? ''}';
  return t.length >= 10 ? t.substring(0, 10) : t;
}

bool _actif(Map<String, Object?> f) => f['statut'] != 'archive' && f['actif'] != false;

// ---------------------------------------------------------------------------------------------------------------------------------------------
// LES COUPURES (référentiel) ET LE BILLETAGE
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Une coupure du franc CFA (billet ou pièce), telle que le référentiel la porte.
class Coupure {
  const Coupure({required this.id, required this.valeur, required this.nature, this.libelle = ''});
  final String id;
  final int valeur;

  /// `billet` ou `piece`.
  final String nature;
  final String libelle;
}

/// Les coupures d'attente du franc CFA (BCEAO) : billets de 10 000 à 500, pièces de 500 à 5. Des valeurs d'attente, marquées « à confirmer par la Direction » : la clinique les règle (ajout,
/// archivage annulable) dans le référentiel `coupuresCaisse` ; la semence ne sert qu'à un poste dont le référentiel est vide.
List<Map<String, Object?>> coupuresCaisseSemence() => [
      for (final (i, c) in const [
        ('billet', 10000),
        ('billet', 5000),
        ('billet', 2000),
        ('billet', 1000),
        ('billet', 500),
        ('piece', 500),
        ('piece', 250),
        ('piece', 200),
        ('piece', 100),
        ('piece', 50),
        ('piece', 25),
        ('piece', 10),
        ('piece', 5),
      ].indexed)
        {
          'id': 'CP${(i + 1).toString().padLeft(2, '0')}',
          'valeur': c.$2,
          'nature': c.$1,
          'libelle': '${c.$1 == 'billet' ? 'Billet' : 'Pièce'} de ${c.$2}',
          'actif': true,
          'ordre': i + 1,
          'aConfirmer': true,
          'source': 'Valeur d’attente (coupures du franc CFA) — à confirmer par la Direction.',
        }
    ];

/// Les coupures EN SERVICE : les fiches actives du référentiel ; référentiel vide, les valeurs d'attente ; la plus grande d'abord.
List<Coupure> coupuresEnService(Iterable<Map<String, Object?>> fiches) {
  final f = fiches.toList();
  final src = f.isEmpty ? coupuresCaisseSemence() : f;
  final l = [
    for (final x in src)
      if (_actif(x) && _n(x['valeur']) > 0)
        Coupure(id: '${x['id']}', valeur: _n(x['valeur']).toInt(), nature: '${x['nature'] ?? 'billet'}', libelle: '${x['libelle'] ?? x['valeur']}')
  ]..sort((a, b) {
      final c = b.valeur.compareTo(a.valeur);
      return c != 0 ? c : a.nature.compareTo(b.nature);
    });
  return l;
}

/// Le résultat d'un comptage : les lignes écrites (la valeur est GELÉE sur la ligne : changer le référentiel ne réécrit pas un comptage passé) et le total, ou le refus.
class ResultatBilletage {
  const ResultatBilletage({this.lignes = const [], this.total = 0, this.refus});
  final List<Map<String, Object?>> lignes;
  final int total;
  final RefusSession? refus;
  bool get ok => refus == null;
}

/// Le total d'un billetage `{idCoupure: nombre}`. Une coupure inconnue du référentiel, ou un nombre qui n'est pas un entier positif ou nul, est REFUSÉ en le nommant.
ResultatBilletage totalBilletage(Map<String, Object?> billetage, List<Coupure> coupures) {
  final par = {for (final c in coupures) c.id: c};
  final lignes = <Map<String, Object?>>[];
  var total = 0;
  for (final e in billetage.entries) {
    final c = par[e.key];
    final brut = e.value;
    final nb = brut is num ? brut : num.tryParse('${brut ?? ''}'.trim());
    if (nb == null || nb < 0 || nb != nb.truncate()) {
      return ResultatBilletage(refus: RefusSession(codeBilletageQuantiteInvalide, 'Le nombre de coupures « ${c?.libelle ?? e.key} » doit être un entier positif ou nul.', geste: 'Corriger la quantité comptée.'));
    }
    if (c == null) {
      if (nb == 0) continue;
      return ResultatBilletage(refus: RefusSession(codeBilletageCoupureInconnue, 'La coupure « ${e.key} » n’est pas au référentiel des coupures.', geste: 'Choisir une coupure du référentiel (Configuration › Coupures de caisse).'));
    }
    if (nb == 0) continue;
    final montant = c.valeur * nb.toInt();
    total += montant;
    lignes.add({'coupure': c.id, 'valeur': c.valeur, 'nature': c.nature, 'libelle': c.libelle, 'nombre': nb.toInt(), 'montant': montant});
  }
  return ResultatBilletage(lignes: lignes, total: total);
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// OUVERTURE
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Les types de versement qui sont de l'ESPÈCE : ceux dont le compte de trésorerie est le compte de la caisse.
Set<String> codesTypesEspeces(Iterable<Map<String, Object?>> typesFiches) => {
      for (final t in typesVersementEnService(typesFiches))
        if (t.compte == compteCaisse) t.code
    };

/// La session OUVERTE de ce caissier à ce poste (la caisse ne se verrouille que si elle manque), ou `null`. [poste] vide : seul le caissier compte.
Map<String, Object?>? sessionOuverteDe(Iterable<Map<String, Object?>> sessions, {required String utilisateur, String poste = ''}) {
  for (final s in sessions) {
    if (!_actif(s) || s['statut'] != statutSessionOuverte) continue;
    if ('${s['utilisateur']}' != utilisateur) continue;
    if (poste.isNotEmpty && '${s['poste'] ?? ''}'.isNotEmpty && '${s['poste']}' != poste) continue;
    return s;
  }
  return null;
}

/// Le verrou de la facturation et de l'encaissement : `null` si le caissier a une session OUVERTE, sinon le refus nommé.
RefusSession? refusSessionRequise(Iterable<Map<String, Object?>> sessions, {required String utilisateur, String poste = ''}) =>
    sessionOuverteDe(sessions, utilisateur: utilisateur, poste: poste) != null
        ? null
        : const RefusSession(codeSessionRequise, 'Aucune session de caisse n’est ouverte à votre nom : la facturation et l’encaissement sont verrouillés.',
            geste: 'Ouvrir ma caisse : déclarer le fond de caisse par billetage.');

/// Le montant que le fond devrait avoir à l'ouverture : le fond FIXE réglé s'il y en a un (> 0), sinon le montant réel compté à la dernière clôture de ce poste ; `null` : rien à comparer.
({int? montant, String source, String? sessionPrecedente}) montantAttenduOuverture(Iterable<Map<String, Object?>> sessions, {required String poste, int fondFixe = 0}) {
  if (fondFixe > 0) return (montant: fondFixe, source: 'fond_fixe', sessionPrecedente: null);
  Map<String, Object?>? derniere;
  for (final s in sessions) {
    if (!_actif(s) || s['statut'] == statutSessionOuverte || s['montantReel'] == null) continue;
    if (poste.isNotEmpty && '${s['poste'] ?? ''}' != poste) continue;
    if (derniere == null || '${s['fermeLe'] ?? ''}'.compareTo('${derniere['fermeLe'] ?? ''}') > 0) derniere = s;
  }
  if (derniere == null) return (montant: null, source: 'aucun', sessionPrecedente: null);
  return (montant: _n(derniere['montantReel']).toInt(), source: 'cloture_precedente', sessionPrecedente: '${derniere['id']}');
}

class ResultatSession {
  const ResultatSession({this.fiche, this.refus, this.alertes = const []});
  final Map<String, Object?>? fiche;
  final RefusSession? refus;

  /// Ce que l'on SIGNALE sans refuser (écart d'ouverture, écart de clôture).
  final List<RefusSession> alertes;
  bool get ok => refus == null;
}

ResultatSession _r(String code, String motif, {String? geste}) => ResultatSession(refus: RefusSession(code, motif, geste: geste));

/// OUVRE la caisse. [billetage] : `{idCoupure: nombre}` du fond de caisse déclaré. [fondFixe] : le montant fixe réglé (0 = comparer à la clôture précédente).
ResultatSession ouvrirSession({
  required Iterable<Map<String, Object?>> sessions,
  required String id,
  required String utilisateur,
  String nomUtilisateur = '',
  required String role,
  required DroitsGestes gestes,
  required String poste,
  required Map<String, Object?> billetage,
  required List<Coupure> coupures,
  required String maintenant,
  int fondFixe = 0,
  String motifEcart = '',
}) {
  if (!gestes.peut(role, gesteCaisseSession)) {
    return _r(codeSessionGesteReserve, 'Ouvrir ou clôturer une session de caisse est le geste réservé « Tenir sa caisse » : votre rôle ne le détient pas.', geste: gesteCaisseSession);
  }
  final deja = sessionOuverteDe(sessions, utilisateur: utilisateur);
  if (deja != null) {
    return _r(codeSessionDejaOuverte, 'Vous avez déjà une session ouverte (${deja['numero'] ?? deja['id']}${'${deja['poste'] ?? ''}'.isEmpty ? '' : ' au poste ${deja['poste']}'}) : une seule à la fois.', geste: 'Clôturer la session ouverte avant d’en ouvrir une autre.');
  }
  if (poste.isNotEmpty) {
    for (final s in sessions) {
      if (_actif(s) && s['statut'] == statutSessionOuverte && '${s['poste'] ?? ''}' == poste) {
        return _r(codePosteDejaOuvert, 'Ce poste a déjà une session ouverte (${s['numero'] ?? s['id']}, ${s['utilisateurNom'] ?? s['utilisateur']}) : un guichet n’a qu’une session à la fois.', geste: 'Faire clôturer la session en cours à ce poste.');
      }
    }
  }
  final b = totalBilletage(billetage, coupures);
  if (!b.ok) return ResultatSession(refus: b.refus);
  final attendu = montantAttenduOuverture(sessions, poste: poste, fondFixe: fondFixe);
  final ecart = attendu.montant == null ? null : b.total - attendu.montant!;
  final alertes = <RefusSession>[
    if (ecart != null && ecart != 0)
      RefusSession(codeOuvertureEcart,
          'Fond déclaré ${_fcfa(b.total)} contre ${_fcfa(attendu.montant!)} attendu (${attendu.source == 'fond_fixe' ? 'fond fixe réglé' : 'montant compté à la dernière clôture'}) : écart de ${_fcfa(ecart)}.',
          geste: 'Recompter le tiroir ; l’écart reste écrit sur la session et se justifie au comptable.')
  ];
  final date = _jour(maintenant);
  final numero = numeroSuivant('caisse.sessions', date: date, existants: sessions);
  final fiche = <String, Object?>{
    'id': id,
    'numero': numero,
    'utilisateur': utilisateur,
    'utilisateurNom': nomUtilisateur.isEmpty ? utilisateur : nomUtilisateur,
    'poste': poste,
    'ouvreLe': maintenant,
    'date': date,
    'montantOuverture': b.total,
    'billetageOuverture': b.lignes,
    'montantAttenduOuverture': attendu.montant,
    'sourceAttenduOuverture': attendu.source,
    if (attendu.sessionPrecedente != null) 'sessionPrecedente': attendu.sessionPrecedente,
    'ecartOuverture': ecart,
    if (motifEcart.trim().isNotEmpty) 'motifEcartOuverture': motifEcart.trim(),
    'statut': statutSessionOuverte,
  };
  return ResultatSession(fiche: fiche, alertes: alertes);
}

String _fcfa(num v) {
  final s = v.abs().round().toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(' ');
    b.write(s[i]);
  }
  return '${v < 0 ? '−' : ''}$b FCFA';
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// TOTAUX, BROUILLARD, CLÔTURE
// ---------------------------------------------------------------------------------------------------------------------------------------------

class TotauxSession {
  const TotauxSession({required this.ouverture, required this.encaissementsEspeces, required this.contrepassationsEspeces, required this.remboursementsEspeces, required this.alimentations, required this.parMode});
  final num ouverture;
  final num encaissementsEspeces;
  final num contrepassationsEspeces;
  final num remboursementsEspeces;
  final num alimentations;

  /// Net encaissé par type de versement (libellé, contre-passations déduites), tous modes.
  final Map<String, num> parMode;

  /// ouverture + encaissements espèces − contre-passations espèces − remboursements espèces + alimentations.
  num get theorique => ouverture + encaissementsEspeces - contrepassationsEspeces - remboursementsEspeces + alimentations;
  num get totalEncaisse => parMode.values.fold<num>(0, (a, v) => a + v);
}

/// Les totaux d'une session, lus des lignes de journal qui portent son `sessionId`.
TotauxSession totauxSession(
  Map<String, Object?> session, {
  Iterable<Map<String, Object?>> versements = const [],
  Iterable<Map<String, Object?>> mouvements = const [],
  Iterable<Map<String, Object?>> typesFiches = const [],
}) {
  final id = '${session['id']}';
  final especes = codesTypesEspeces(typesFiches);
  num enc = 0, contre = 0, remb = 0, alim = 0;
  final parMode = <String, num>{};
  for (final v in versements) {
    if ('${v['sessionId']}' != id || v['statut'] == 'archive') continue;
    final m = _n(v['montant']);
    final signe = v['sens'] == sensContrepassation ? -1 : 1;
    final lib = '${v['typeLibelle'] ?? libelleDeType(typesFiches, v['type'])}${_vide(v['modaliteLibelle']) ? '' : ' — ${v['modaliteLibelle']}'}';
    parMode[lib] = (parMode[lib] ?? 0) + signe * m;
    if (especes.contains('${v['type']}')) {
      if (signe > 0) {
        enc += m;
      } else {
        contre += m;
      }
    }
  }
  for (final x in mouvements) {
    if ('${x['sessionId']}' != id || x['statut'] == 'archive') continue;
    if (x['sens'] == sensRemboursement) remb += _n(x['montant']);
    if (x['sens'] == sensAlimentation) alim += _n(x['montant']);
  }
  return TotauxSession(ouverture: _n(session['montantOuverture']), encaissementsEspeces: enc, contrepassationsEspeces: contre, remboursementsEspeces: remb, alimentations: alim, parMode: parMode);
}

/// Les catégories du brouillard : les clés sont stables, les libellés se lisent ici (un affichage, pas une règle de clinique).
const Map<String, String> libellesCategoriesBrouillard = {
  'medicaments': 'Médicaments',
  'consommables': 'Consommables',
  'actes': 'Actes et prestations',
  'non_ventile': 'Non ventilé',
};

/// La catégorie de brouillard d'une ligne de facture : sa nature (`medicament`, `consommable`), sinon « actes et prestations ».
String categorieBrouillard(Map<String, Object?> ligne) {
  final nature = '${ligne['nature'] ?? ''}';
  if (nature == 'consommable' || '${ligne['categorie'] ?? ''}' == 'consommable') return 'consommables';
  if (nature == 'medicament' || '${ligne['categorie'] ?? ''}' == 'medicament' || '${ligne['categorie'] ?? ''}' == 'vitamine') return 'medicaments';
  return 'actes';
}

/// Le brouillard de caisse : pour chaque mode (libellé) et chaque catégorie, ce que la session a encaissé (contre-passations déduites) ; un versement se ventile sur les lignes de la pièce qu'il
/// couvre au PRORATA de leur part patient, le dernier rang absorbe l'arrondi ; sans ligne retrouvée il tombe en « Non ventilé ». Le total général est la somme exacte des cellules.
class Brouillard {
  const Brouillard({required this.modes, required this.categories, required this.cellules});
  final List<String> modes;
  final List<String> categories;
  final Map<String, Map<String, num>> cellules;
  num totalMode(String mode) => (cellules[mode] ?? const {}).values.fold<num>(0, (a, v) => a + v);
  num totalCategorie(String categorie) => modes.fold<num>(0, (a, m) => a + (cellules[m]?[categorie] ?? 0));
  num get total => modes.fold<num>(0, (a, m) => a + totalMode(m));
}

Brouillard brouillardDeSession(
  Map<String, Object?> session, {
  required Iterable<Map<String, Object?>> versements,
  required Iterable<Map<String, Object?>> factures,
  Iterable<Map<String, Object?>> typesFiches = const [],
}) {
  final id = '${session['id']}';
  final parFacture = {for (final f in factures) '${f['id']}': f};
  final cellules = <String, Map<String, num>>{};
  void poser(String mode, String cat, num m) {
    final l = cellules.putIfAbsent(mode, () => {});
    l[cat] = (l[cat] ?? 0) + m;
  }

  for (final v in versements) {
    if ('${v['sessionId']}' != id || v['statut'] == 'archive') continue;
    final signe = v['sens'] == sensContrepassation ? -1 : 1;
    final m = signe * _n(v['montant']);
    final mode = '${v['typeLibelle'] ?? libelleDeType(typesFiches, v['type'])}${_vide(v['modaliteLibelle']) ? '' : ' — ${v['modaliteLibelle']}'}';
    final f = parFacture['${v['factureId']}'];
    final ids = {for (final x in (v['lignes'] as List? ?? const [])) '$x'};
    final lignes = [
      for (final l in (f?['lignes'] as List? ?? const []))
        if (l is Map && ids.contains('${l['id']}')) l.cast<String, Object?>()
    ];
    final poids = [for (final l in lignes) _n(l['partPatient'] ?? l['montant'])];
    final somme = poids.fold<double>(0, (a, p) => a + p);
    if (lignes.isEmpty || somme <= 0) {
      poser(mode, 'non_ventile', m);
      continue;
    }
    num reste = m;
    for (var i = 0; i < lignes.length; i++) {
      final part = i == lignes.length - 1 ? reste : (m * poids[i] / somme).roundToDouble();
      reste -= part;
      poser(mode, categorieBrouillard(lignes[i]), part);
    }
  }
  final modes = cellules.keys.toList()..sort();
  final cats = [for (final k in libellesCategoriesBrouillard.keys) if (cellules.values.any((l) => l.containsKey(k))) k];
  return Brouillard(modes: modes, categories: cats, cellules: cellules);
}

/// CLÔTURE sa session : comptage par billetage, écart contre le théorique, passage à EN_ATTENTE_VALIDATION. Le caissier ne clôture que SA session. Un écart non nul exige un motif.
ResultatSession cloturerSession({
  required Map<String, Object?> session,
  required String utilisateur,
  required String role,
  required DroitsGestes gestes,
  required Map<String, Object?> billetage,
  required List<Coupure> coupures,
  required String maintenant,
  Iterable<Map<String, Object?>> versements = const [],
  Iterable<Map<String, Object?>> mouvements = const [],
  Iterable<Map<String, Object?>> typesFiches = const [],
  String motifEcart = '',
}) {
  if (!gestes.peut(role, gesteCaisseSession)) {
    return _r(codeSessionGesteReserve, 'Clôturer une session de caisse est le geste réservé « Tenir sa caisse » : votre rôle ne le détient pas.', geste: gesteCaisseSession);
  }
  if (session['statut'] != statutSessionOuverte) {
    return _r(codeSessionNonOuverte, 'La session ${session['numero'] ?? session['id']} n’est pas ouverte (${session['statut']}).', geste: 'Choisir une session ouverte.');
  }
  if ('${session['utilisateur']}' != utilisateur) {
    return _r(codeSessionAutreCaissier, 'La session ${session['numero'] ?? session['id']} est celle de ${session['utilisateurNom'] ?? session['utilisateur']} : chacun clôture la sienne.', geste: 'Faire clôturer par le caissier de la session.');
  }
  final b = totalBilletage(billetage, coupures);
  if (!b.ok) return ResultatSession(refus: b.refus);
  final t = totauxSession(session, versements: versements, mouvements: mouvements, typesFiches: typesFiches);
  final ecart = b.total - t.theorique;
  if (ecart != 0 && motifEcart.trim().isEmpty) {
    return _r(codeClotureMotifEcart, 'Écart de clôture de ${_fcfa(ecart)} (compté ${_fcfa(b.total)}, théorique ${_fcfa(t.theorique)}) : un motif est obligatoire.', geste: 'Recompter, puis écrire le motif de l’écart.');
  }
  return ResultatSession(fiche: {
    ...session,
    'fermeLe': maintenant,
    'montantTheorique': t.theorique,
    'montantReel': b.total,
    'billetageCloture': b.lignes,
    'ecart': ecart,
    if (motifEcart.trim().isNotEmpty) 'motifEcart': motifEcart.trim(),
    'encaissementsEspeces': t.encaissementsEspeces,
    'contrepassationsEspeces': t.contrepassationsEspeces,
    'remboursementsEspeces': t.remboursementsEspeces,
    'alimentations': t.alimentations,
    'statut': statutSessionEnAttente,
  }, alertes: [
    if (ecart != 0) RefusSession(codeOuvertureEcart, 'Écart de clôture de ${_fcfa(ecart)} : la session part en validation avec son motif.', geste: 'Le comptable valide ou conteste.')
  ]);
}

/// VALIDE une clôture (geste réservé : comptable, DAF, administrateur d'origine) : EN_ATTENTE_VALIDATION devient CLOTUREE.
ResultatSession validerCloture({
  required Map<String, Object?> session,
  required String utilisateur,
  required String role,
  required DroitsGestes gestes,
  required String maintenant,
  String observation = '',
}) {
  if (!gestes.peut(role, gesteCaisseValiderCloture)) {
    return _r(codeSessionGesteReserve, 'Valider la clôture d’une session de caisse est le geste réservé « Valider une clôture de caisse » : votre rôle ne le détient pas.', geste: gesteCaisseValiderCloture);
  }
  if (session['statut'] != statutSessionEnAttente) {
    return _r(codeSessionNonEnAttente, 'La session ${session['numero'] ?? session['id']} n’attend pas de validation (${session['statut']}).', geste: 'Choisir une session en attente de validation.');
  }
  return ResultatSession(fiche: {
    ...session,
    'statut': statutSessionCloturee,
    'valideePar': utilisateur,
    'valideeLe': maintenant,
    if (observation.trim().isNotEmpty) 'observationValidation': observation.trim(),
  });
}

/// La garde du JOURNAL `mouvementsCaisse` : ajout seul.
String? gardeMouvementCaisse(String operation, Map<String, Object?> fiche) => operation == 'inserer'
    ? null
    : '$codeMouvementNonModifiable : un mouvement de caisse est une ligne de journal, elle ne se modifie ni ne s’archive. Pour corriger, passer un mouvement inverse motivé.';

// ---------------------------------------------------------------------------------------------------------------------------------------------
// BONS DE RETOUR, REMBOURSEMENT, CRÉDIT PATIENT
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Les motifs d'un remboursement (Direction, 23/11/2026) : retour de médicament, erreur de facturation, prise en charge tardive.
const Map<String, String> motifsRemboursement = {
  'retour_medicament': 'Retour de médicament',
  'erreur_facturation': 'Erreur de facturation',
  'prise_en_charge_tardive': 'Prise en charge tardive',
};

class ResultatBon {
  const ResultatBon({this.fiche, this.refus});
  final Map<String, Object?>? fiche;
  final RefusSession? refus;
  bool get ok => refus == null;
}

ResultatBon _rb(String code, String motif, {String? geste}) => ResultatBon(refus: RefusSession(code, motif, geste: geste));

/// Ce qu'un avoir a déjà donné en espèces : remboursé à l'émission (`remboursement == especes`), ou par des mouvements.
num dejaRembourseSurAvoir(String avoirId, Iterable<Map<String, Object?>> mouvements) =>
    mouvements.where((x) => x['sens'] == sensRemboursement && '${x['avoirId']}' == avoirId && x['statut'] != 'archive').fold<num>(0, (a, x) => a + _n(x['montant']));

/// PROPOSE un bon de retour : il rattache le remboursement à un AVOIR (donc à la facture, le reçu d'origine). Refus : pas d'avoir, avoir déjà remboursé en espèces à l'émission, motif inconnu,
/// montant non strictement positif ou au-delà de ce que l'avoir laisse (cumul des bons non refusés compris : pas de double remboursement).
ResultatBon proposerBon({
  required Map<String, Object?>? avoir,
  required Iterable<Map<String, Object?>> bons,
  required Iterable<Map<String, Object?>> mouvements,
  required String id,
  required num montant,
  required String motifCode,
  required String utilisateur,
  required String maintenant,
  String observations = '',
  num? creditDisponible,
}) {
  if (avoir == null || avoir['statut'] == 'archive') {
    return _rb(codeBonAvoirRequis, 'Un remboursement se rattache à un avoir, donc au reçu d’origine : aucun avoir désigné.', geste: 'Émettre l’avoir (Remboursements › Facture avoir), puis proposer le bon.');
  }
  if (!motifsRemboursement.containsKey(motifCode)) {
    return _rb(codeBonMotifInconnu, 'Motif « $motifCode » inconnu : retour de médicament, erreur de facturation ou prise en charge tardive.', geste: 'Choisir un des trois motifs.');
  }
  if (avoir['remboursement'] == 'especes') {
    return _rb(codeBonAvoirDejaRembourse, 'L’avoir ${avoir['reference']} a été remboursé en espèces à son émission : il ne se rembourse pas une seconde fois.', geste: 'Choisir un autre avoir.');
  }
  if (!(montant > 0) || montant != montant.truncate()) {
    return _rb(codeBonMontantInvalide, 'Le montant du bon est un entier strictement supérieur à 0 FCFA.', geste: 'Corriger le montant.');
  }
  final avoirId = '${avoir['id']}';
  final engage = bons.where((b) => '${b['avoirId']}' == avoirId && b['statut'] != statutBonRefuse && b['statutArchive'] != true && b['statut'] != 'archive').fold<num>(0, (a, b) => a + _n(b['montant']));
  final rembourse = dejaRembourseSurAvoir(avoirId, mouvements);
  final reste = _n(avoir['montant']) - (engage > rembourse ? engage : rembourse);
  if (montant > reste) {
    return _rb(codeBonDepasseAvoir, 'Le bon (${_fcfa(montant)}) dépasse ce que l’avoir ${avoir['reference']} laisse à rembourser (${_fcfa(reste < 0 ? 0 : reste)}) : pas de double remboursement.', geste: 'Réduire le montant.');
  }
  if (creditDisponible != null && montant > creditDisponible) {
    return _rb(codeBonDepasseCredit, 'Le bon (${_fcfa(montant)}) dépasse le crédit disponible du patient (${_fcfa(creditDisponible < 0 ? 0 : creditDisponible)}) : une partie en a été imputée sur une pièce ou promise à un autre bon.', geste: 'Réduire le montant.');
  }
  return ResultatBon(fiche: {
    'id': id,
    'numero': numeroSuivant('caisse.bons-retour', date: _jour(maintenant), existants: bons),
    'avoirId': avoirId,
    'avoirReference': avoir['reference'],
    'factureId': avoir['factureId'],
    'factureNumero': avoir['factureNumero'],
    'patientId': avoir['patientId'],
    'patient': avoir['patient'],
    'patientCode': avoir['patientCode'],
    'montant': montant,
    'motifCode': motifCode,
    'motif': motifsRemboursement[motifCode],
    if (observations.trim().isNotEmpty) 'observations': observations.trim(),
    'propositionPar': utilisateur,
    'propositionLe': maintenant,
    'statut': statutBonPropose,
  });
}

/// VALIDE (ou REFUSE) un bon : geste réservé (pharmacien, comptable d'origine ; la fiche de rôle règle).
ResultatBon validerBon({
  required Map<String, Object?> bon,
  required String utilisateur,
  required String role,
  required DroitsGestes gestes,
  required String maintenant,
  bool refuser = false,
  String motifRefus = '',
}) {
  if (!gestes.peut(role, gesteCaisseValiderBonRetour)) {
    return _rb(codeBonGesteReserve, 'Valider un bon de retour est le geste réservé « Valider un bon de retour » : votre rôle ne le détient pas.', geste: gesteCaisseValiderBonRetour);
  }
  if (bon['statut'] != statutBonPropose) {
    return _rb(codeBonNonPropose, 'Le bon ${bon['id']} n’est pas à valider (${bon['statut']}).', geste: 'Choisir un bon proposé.');
  }
  if (refuser && motifRefus.trim().isEmpty) {
    return _rb(codeBonMotifInconnu, 'Un refus de bon se motive.', geste: 'Écrire le motif du refus.');
  }
  return ResultatBon(fiche: {
    ...bon,
    'statut': refuser ? statutBonRefuse : statutBonValide,
    'decisionPar': utilisateur,
    'decisionRole': role,
    'decisionLe': maintenant,
    if (refuser) 'motifRefus': motifRefus.trim(),
  });
}

/// Un bon VALIDÉ dont il reste du montant à rembourser : la file « Remboursements à effectuer ».
List<({Map<String, Object?> bon, num reste})> remboursementsAEffectuer(Iterable<Map<String, Object?>> bons, Iterable<Map<String, Object?>> mouvements) {
  final l = <({Map<String, Object?> bon, num reste})>[];
  for (final b in bons) {
    if (b['statut'] != statutBonValide) continue;
    final reste = _n(b['montant']) - mouvements.where((x) => x['sens'] == sensRemboursement && '${x['bonId']}' == '${b['id']}' && x['statut'] != 'archive').fold<num>(0, (a, x) => a + _n(x['montant']));
    if (reste > 0) l.add((bon: b, reste: reste));
  }
  return l;
}

class ResultatMouvement {
  const ResultatMouvement({this.mouvement, this.ecritures = const [], this.refus});
  final Map<String, Object?>? mouvement;
  final List<Map<String, Object?>> ecritures;
  final RefusSession? refus;
  bool get ok => refus == null;
}

ResultatMouvement _rm(String code, String motif, {String? geste}) => ResultatMouvement(refus: RefusSession(code, motif, geste: geste));

/// Les écritures plates d'un mouvement : deux lignes de même montant (RG-10 construit, pas contrôlé après coup), en brouillon, au journal de caisse.
List<Map<String, Object?>> _ecrituresMouvement(String numero, String jour, String libelle, String debit, String credit, num montant, {required String pieceId}) {
  final base = <String, Object?>{
    'numero': numero,
    'date': jour,
    'journal': 'CAI',
    'journalLibelle': 'Journal de caisse-dépenses',
    'libelle': libelle,
    'pieceId': pieceId,
    'pieceNumero': numero,
    'origine': 'Automatique — Caisse (session)',
    'statut': 'brouillon',
  };
  return [
    {...base, 'compte': debit, 'debit': montant, 'credit': 0.0},
    {...base, 'compte': credit, 'debit': 0.0, 'credit': montant},
  ];
}

/// REMBOURSE un bon validé (décaissement d'espèces) dans la session OUVERTE du caissier : le montant ne dépasse ni ce qu'il reste du bon, ni les espèces que la session détient.
/// Écriture : débit 411 (créance réduite par l'avoir), crédit caisse.
ResultatMouvement rembourserBon({
  required Map<String, Object?> bon,
  required Map<String, Object?>? session,
  required String utilisateur,
  required String role,
  required DroitsGestes gestes,
  required Iterable<Map<String, Object?>> mouvements,
  Iterable<Map<String, Object?>> versements = const [],
  Iterable<Map<String, Object?>> typesFiches = const [],
  required String id,
  required String maintenant,
  num? montant,
  String comptePatients = '411000',
}) {
  if (session == null || session['statut'] != statutSessionOuverte || '${session['utilisateur']}' != utilisateur) {
    return _rm(codeSessionRequise, 'Un remboursement se paie dans une session ouverte à votre nom.', geste: 'Ouvrir ma caisse.');
  }
  if (!gestes.peut(role, gesteCaisseSession)) {
    return _rm(codeSessionGesteReserve, 'Rembourser en caisse relève du geste réservé « Tenir sa caisse » : votre rôle ne le détient pas.', geste: gesteCaisseSession);
  }
  if (bon['statut'] != statutBonValide) {
    return _rm(codeBonNonValide, 'Le bon ${bon['id']} n’est pas validé (${bon['statut']}) : aucun remboursement sans bon d’avoir ou de retour validé.', geste: 'Faire valider le bon par le pharmacien ou le comptable.');
  }
  final file = remboursementsAEffectuer([bon], mouvements);
  if (file.isEmpty) {
    return _rm(codeBonDejaRembourse, 'Le bon ${bon['id']} est déjà remboursé en totalité (pas de double remboursement).', geste: 'Choisir un autre bon.');
  }
  final reste = file.first.reste;
  final m = montant ?? reste;
  if (!(m > 0) || m != m.truncate() || m > reste) {
    return _rm(codeBonMontantInvalide, 'Le montant du remboursement (${_fcfa(m)}) doit être un entier positif qui ne dépasse pas ce qu’il reste du bon (${_fcfa(reste)}).', geste: 'Corriger le montant.');
  }
  final t = totauxSession(session, versements: versements, mouvements: mouvements, typesFiches: typesFiches);
  if (m > t.theorique) {
    return _rm(codeRemboursementEspecesInsuffisantes, 'La caisse ne détient que ${_fcfa(t.theorique)} d’espèces : impossible de rembourser ${_fcfa(m)}.', geste: 'Alimenter la caisse depuis le coffre, puis rembourser.');
  }
  final jour = _jour(maintenant);
  final numero = numeroSuivant('caisse.mouvements', date: jour, existants: mouvements);
  final mouvement = <String, Object?>{
    'id': id,
    'numero': numero,
    'sens': sensRemboursement,
    'montant': m,
    'sessionId': session['id'],
    'utilisateur': utilisateur,
    'bonId': bon['id'],
    'avoirId': bon['avoirId'],
    'avoirReference': bon['avoirReference'],
    'factureId': bon['factureId'],
    'factureNumero': bon['factureNumero'],
    'patientId': bon['patientId'],
    'patient': bon['patient'],
    'motif': bon['motif'],
    'date': jour,
    'dateHeure': maintenant,
    'statut': 'actif',
  };
  final ecr = _ecrituresMouvement(numero, jour, 'Remboursement ${bon['avoirReference'] ?? ''} — reçu ${bon['factureNumero'] ?? ''} (${bon['motif'] ?? ''})', comptePatients, compteCaisse, m, pieceId: id);
  return ResultatMouvement(mouvement: mouvement, ecritures: ecr);
}

/// ALIMENTE la caisse depuis le coffre : mouvement INTERNE (aucune recette), écriture équilibrée débit caisse, crédit compte du coffre. [compteCoffre] vient des paramètres ; vide, refus nommé.
ResultatMouvement alimenterCaisse({
  required Map<String, Object?>? session,
  required String utilisateur,
  required String role,
  required DroitsGestes gestes,
  required Iterable<Map<String, Object?>> mouvements,
  required String id,
  required num montant,
  required String compteCoffre,
  required String maintenant,
  String motif = '',
}) {
  if (session == null || session['statut'] != statutSessionOuverte || '${session['utilisateur']}' != utilisateur) {
    return _rm(codeSessionRequise, 'Une alimentation se pose dans une session ouverte à votre nom.', geste: 'Ouvrir ma caisse.');
  }
  if (!gestes.peut(role, gesteCaisseSession)) {
    return _rm(codeSessionGesteReserve, 'Alimenter la caisse relève du geste réservé « Tenir sa caisse » : votre rôle ne le détient pas.', geste: gesteCaisseSession);
  }
  if (!(montant > 0) || montant != montant.truncate()) {
    return _rm(codeAlimentationMontant, 'Le montant de l’alimentation est un entier strictement supérieur à 0 FCFA.', geste: 'Corriger le montant.');
  }
  if (compteCoffre.trim().isEmpty) {
    return _rm(codeAlimentationCompteCoffre, 'Le compte du coffre n’est pas réglé : l’écriture ne peut pas être équilibrée.', geste: 'Régler « Compte du coffre » aux paramètres de clinique (caisse), à valider par le comptable.');
  }
  final jour = _jour(maintenant);
  final numero = numeroSuivant('caisse.mouvements', date: jour, existants: mouvements);
  return ResultatMouvement(
    mouvement: {
      'id': id,
      'numero': numero,
      'sens': sensAlimentation,
      'montant': montant,
      'sessionId': session['id'],
      'utilisateur': utilisateur,
      'compteCoffre': compteCoffre.trim(),
      if (motif.trim().isNotEmpty) 'motif': motif.trim(),
      'date': jour,
      'dateHeure': maintenant,
      'statut': 'actif',
    },
    ecritures: _ecrituresMouvement(numero, jour, 'Alimentation de la caisse depuis le coffre${motif.trim().isEmpty ? '' : ' — ${motif.trim()}'}', compteCaisse, compteCoffre.trim(), montant, pieceId: id),
  );
}

/// L'alerte de liquidité : les espèces de la session ne couvrent pas les remboursements en attente (plus la réserve réglée) ; `null` sinon.
RefusSession? alerteLiquidite({required num especes, required num remboursementsEnAttente, num reserve = 0}) {
  if (remboursementsEnAttente <= 0 && reserve <= 0) return null;
  if (especes >= remboursementsEnAttente + reserve) return null;
  return RefusSession(codeAlertLiquidite,
      'Espèces en caisse ${_fcfa(especes)} pour ${_fcfa(remboursementsEnAttente)} de remboursements en attente${reserve > 0 ? ' et ${_fcfa(reserve)} de réserve' : ''} : le fond est faible.',
      geste: 'Alimenter la caisse depuis le coffre.');
}

/// Le CRÉDIT d'un patient (reliquat patient) : les avoirs sans remboursement en espèces à l'émission, moins ce que des mouvements de caisse en ont déjà remboursé, moins ce qu'une imputation
/// sur une pièce en a consommé ([versements] : les versements « Crédit patient », contre-passations déduites). Rattaché au PATIENT, jamais au caissier.
///
/// Avec [bons], les bons PROPOSÉS ou VALIDÉS réservent leur montant (un crédit déjà promis en remboursement ne s'impute pas une seconde fois) ; sans eux, seuls les mouvements versés comptent.
num creditPatientDisponible(String patientId, Iterable<Map<String, Object?>> avoirs, Iterable<Map<String, Object?>> mouvements, {Iterable<Map<String, Object?>>? versements, Iterable<Map<String, Object?>>? bons}) {
  num credit = 0;
  for (final a in avoirs) {
    if (a['statut'] == 'archive' || '${a['patientId']}' != patientId || a['remboursement'] == 'especes') continue;
    credit += _n(a['montant']);
  }
  final bonsRetenus = <String>{};
  if (bons != null) {
    for (final b in bons) {
      if ('${b['patientId']}' != patientId || b['statut'] == 'archive' || (b['statut'] != statutBonPropose && b['statut'] != statutBonValide)) continue;
      bonsRetenus.add('${b['id']}');
      credit -= _n(b['montant']);
    }
  }
  for (final x in mouvements) {
    if (x['sens'] == sensRemboursement && '${x['patientId']}' == patientId && x['statut'] != 'archive' && !bonsRetenus.contains('${x['bonId']}')) credit -= _n(x['montant']);
  }
  if (versements != null) {
    final annules = {for (final v in versements) if (v['sens'] == sensContrepassation) '${v['annule']}'};
    for (final v in versements) {
      if ('${v['type']}' == 'credit_patient' && '${v['patientId']}' == patientId && v['sens'] != sensContrepassation && v['statut'] != 'archive' && !annules.contains('${v['id']}')) credit -= _n(v['montant']);
    }
  }
  return credit;
}
