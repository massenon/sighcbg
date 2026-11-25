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
///    même avoir ne se rembourse jamais deux fois (cumul plafonné, [codeBonDepasseAvoir]). L'écriture est équilibrée (RG-10) : débit 4191 (le crédit patient que l'avoir avait créé), crédit caisse.
///  * RELIQUAT PATIENT : le crédit d'un patient est l'avoir non remboursé en espèces, rattaché à son DOSSIER ([creditPatientDisponible]), jamais au caissier.
///  * ALIMENTATION depuis le coffre : mouvement interne, écriture équilibrée (débit caisse, crédit compte du coffre réglé aux paramètres).
///  * LIQUIDITÉ ([alerteLiquidite]) : alerte quand les espèces attendues ne couvrent pas les remboursements en attente.
///
/// Les fiches de journal (`mouvementsCaisse`) sont en ajout seul (RG-14) ; une session ne se supprime jamais (statut).
library;

import '../droits/gestes_reserves.dart' show DroitsGestes, gesteApprovisionnerCaisse, gesteCaisseQualifierEcart, gesteCaisseSession, gesteCaisseValiderBonRetour, gesteCaisseValiderCloture;
import 'comptes_caisse.dart';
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

/// Un TROP-PERÇU CONSERVÉ : le patient laisse plus que le dû, la clinique le garde comme crédit (4191, jamais un produit). Entrée d'espèces de la session.
const String sensTropPercu = 'trop_percu';

/// La RÉGULARISATION d'un écart de caisse (écriture datée et motivée du comptable) : un mouvement de journal, sans espèces, qui ne réécrit jamais la session close.
const String sensRegularisationEcart = 'regularisation_ecart';

// Qualification d'un écart de caisse.
const String qualificationManquant = 'manquant';
const String qualificationExcedent = 'excedent';

// Statuts de l'écart d'une session close.
const String ecartEnAttenteQualification = 'EN_ATTENTE_QUALIFICATION';
const String ecartQualifie = 'QUALIFIE';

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
const String codeSessionTiroirRequis = 'SESSION_TIROIR_REQUIS';
const String codeSessionTiroirDejaUtilise = 'SESSION_TIROIR_DEJA_UTILISE';
const String codeOuvertureRapideMotif = 'OUVERTURE_RAPIDE_MOTIF_REQUIS';
const String codeOuvertureRapide = 'OUVERTURE_RAPIDE';
const String codeClotureValideeParSonAgent = 'CLOTURE_VALIDEE_PAR_SON_AGENT';
const String codeFondAConfirmer = 'FOND_ATTENDU_A_CONFIRMER';
const String codeEcartGesteReserve = 'ECART_GESTE_RESERVE';
const String codeEcartParSonAgent = 'ECART_QUALIFIE_PAR_SON_AGENT';
const String codeEcartNul = 'ECART_NUL';
const String codeEcartDejaQualifie = 'ECART_DEJA_QUALIFIE';
const String codeEcartSessionOuverte = 'ECART_SESSION_OUVERTE';
const String codeEcartMotifRequis = 'ECART_MOTIF_REQUIS';
const String codeEcartQualificationIncoherente = 'ECART_QUALIFICATION_INCOHERENTE';
const String codeTropPercuMontant = 'TROP_PERCU_MONTANT_INVALIDE';
const String codeTropPercuDossier = 'TROP_PERCU_DOSSIER_REQUIS';
const String codeBonRecuRequis = 'BON_RECU_REQUIS';
const String codeBonValidationFinanciere = 'BON_VALIDATION_MOTIF_FINANCIER';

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

/// Le montant que le fond devrait avoir à l'ouverture : le fond FIXE réglé s'il y en a un (> 0), sinon le montant réel compté à la dernière clôture de ce poste (de ce TIROIR s'il en est un) ;
/// `null` : rien à comparer. [aConfirmer] : la clôture précédente n'est pas encore VALIDÉE (EN_ATTENTE_VALIDATION) : le fond attendu est « à confirmer » (BK 10), l'ouverture n'est jamais bloquée.
({int? montant, String source, String? sessionPrecedente, bool aConfirmer}) montantAttenduOuverture(Iterable<Map<String, Object?>> sessions, {required String poste, int fondFixe = 0, String tiroir = ''}) {
  if (fondFixe > 0) return (montant: fondFixe, source: 'fond_fixe', sessionPrecedente: null, aConfirmer: false);
  Map<String, Object?>? derniere;
  for (final s in sessions) {
    if (!_actif(s) || s['statut'] == statutSessionOuverte || s['montantReel'] == null) continue;
    if (tiroir.isNotEmpty) {
      if ('${s['tiroir'] ?? ''}' != tiroir) continue;
    } else if (poste.isNotEmpty && '${s['poste'] ?? ''}' != poste) {
      continue;
    }
    if (derniere == null || '${s['fermeLe'] ?? ''}'.compareTo('${derniere['fermeLe'] ?? ''}') > 0) derniere = s;
  }
  if (derniere == null) return (montant: null, source: 'aucun', sessionPrecedente: null, aConfirmer: false);
  return (montant: _n(derniere['montantReel']).toInt(), source: 'cloture_precedente', sessionPrecedente: '${derniere['id']}', aConfirmer: derniere['statut'] == statutSessionEnAttente);
}

class ResultatSession {
  const ResultatSession({this.fiche, this.refus, this.alertes = const [], this.ecritures = const []});
  final Map<String, Object?>? fiche;

  /// Les écritures à poser avec la fiche (l'écart de caisse repose au compte d'attente tant qu'il n'est pas qualifié).
  final List<Map<String, Object?>> ecritures;
  final RefusSession? refus;

  /// Ce que l'on SIGNALE sans refuser (écart d'ouverture, écart de clôture).
  final List<RefusSession> alertes;
  bool get ok => refus == null;
}

ResultatSession _r(String code, String motif, {String? geste}) => ResultatSession(refus: RefusSession(code, motif, geste: geste));

/// OUVRE la caisse. [billetage] : `{idCoupure: nombre}` du fond de caisse déclaré (le « fond de caisse reporté » du tiroir). [fondFixe] : le montant fixe réglé (0 = comparer à la clôture précédente).
///
/// UNE session par agent et par guichet par défaut. Avec le réglage de clinique `caisse.plusieursSessionsParGuichet` ([plusieursParGuichet]), un guichet peut en porter plusieurs SEULEMENT si chacune
/// porte son propre identifiant de [tiroir] (un tiroir = une session, pour garder la traçabilité des espèces). [rapide] : OUVERTURE RAPIDE (fond 0, motif obligatoire) pour ne jamais bloquer
/// un encaissement urgent.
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
  bool plusieursParGuichet = false,
  String tiroir = '',
  bool rapide = false,
  String motifRapide = '',
}) {
  if (!gestes.peut(role, gesteCaisseSession)) {
    return _r(codeSessionGesteReserve, 'Ouvrir ou clôturer une session de caisse est le geste réservé « Tenir sa caisse » : votre rôle ne le détient pas.', geste: gesteCaisseSession);
  }
  final deja = sessionOuverteDe(sessions, utilisateur: utilisateur);
  if (deja != null) {
    return _r(codeSessionDejaOuverte, 'Vous avez déjà une session ouverte (${deja['numero'] ?? deja['id']}${'${deja['poste'] ?? ''}'.isEmpty ? '' : ' au poste ${deja['poste']}'}) : une seule à la fois.', geste: 'Clôturer la session ouverte avant d’en ouvrir une autre.');
  }
  final tiroirId = tiroir.trim();
  if (rapide && motifRapide.trim().isEmpty) {
    return _r(codeOuvertureRapideMotif, 'Une ouverture rapide (fond 0) se motive : le motif dit pourquoi l’encaissement ne pouvait pas attendre le comptage.', geste: 'Écrire le motif de l’ouverture rapide.');
  }
  if (tiroirId.isNotEmpty) {
    for (final s in sessions) {
      if (_actif(s) && s['statut'] == statutSessionOuverte && '${s['tiroir'] ?? ''}' == tiroirId) {
        return _r(codeSessionTiroirDejaUtilise, 'Le tiroir « $tiroirId » porte déjà la session ${s['numero'] ?? s['id']} (${s['utilisateurNom'] ?? s['utilisateur']}) : un tiroir n’a qu’une session à la fois.', geste: 'Choisir un autre tiroir, ou faire clôturer la session en cours.');
      }
    }
  }
  if (poste.isNotEmpty) {
    for (final s in sessions) {
      if (_actif(s) && s['statut'] == statutSessionOuverte && '${s['poste'] ?? ''}' == poste) {
        if (!plusieursParGuichet) {
          return _r(codePosteDejaOuvert, 'Ce poste a déjà une session ouverte (${s['numero'] ?? s['id']}, ${s['utilisateurNom'] ?? s['utilisateur']}) : un guichet n’a qu’une session à la fois.',
              geste: 'Faire clôturer la session en cours à ce poste, ou autoriser plusieurs sessions par guichet (réglage de clinique « caisse.plusieursSessionsParGuichet », chaque session avec son tiroir).');
        }
        if (tiroirId.isEmpty) {
          return _r(codeSessionTiroirRequis, 'Ce guichet porte déjà la session ${s['numero'] ?? s['id']} : une deuxième session n’y est permise qu’avec son propre tiroir (un tiroir = une session).', geste: 'Renseigner l’identifiant du tiroir.');
        }
        if ('${s['tiroir'] ?? ''}'.isEmpty) {
          return _r(codeSessionTiroirRequis, 'La session ${s['numero'] ?? s['id']} de ce guichet n’a pas de tiroir identifié : on ne partage pas un tiroir inconnu entre deux sessions.', geste: 'Faire clôturer la session en cours à ce poste.');
        }
      }
    }
  }
  final b = rapide ? const ResultatBilletage() : totalBilletage(billetage, coupures);
  if (!b.ok) return ResultatSession(refus: b.refus);
  final attendu = montantAttenduOuverture(sessions, poste: poste, fondFixe: fondFixe, tiroir: tiroirId);
  final ecart = rapide || attendu.montant == null ? null : b.total - attendu.montant!;
  final alertes = <RefusSession>[
    if (rapide)
      RefusSession(codeOuvertureRapide, 'Ouverture rapide : fond déclaré 0 FCFA (motif : ${motifRapide.trim()}). Le fond de caisse reporté se déclare dès que possible.', geste: 'Compter le tiroir et le déclarer au comptable.'),
    if (attendu.aConfirmer && attendu.montant != null)
      RefusSession(codeFondAConfirmer, 'Le fond attendu (${_fcfa(attendu.montant!)}) vient d’une clôture que la Direction ou le comptable n’a pas encore validée : il est « à confirmer ».', geste: 'Faire valider la clôture précédente.'),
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
    if (tiroirId.isNotEmpty) 'tiroir': tiroirId,
    'montantOuverture': b.total,
    'billetageOuverture': b.lignes,
    'montantAttenduOuverture': attendu.montant,
    'sourceAttenduOuverture': attendu.source,
    if (attendu.aConfirmer) 'attenduAConfirmer': true,
    if (rapide) 'ouvertureRapide': true,
    if (rapide) 'motifOuvertureRapide': motifRapide.trim(),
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
  const TotauxSession({required this.ouverture, required this.encaissementsEspeces, required this.contrepassationsEspeces, required this.remboursementsEspeces, required this.alimentations, required this.parMode, this.tropPercus = 0});
  final num ouverture;

  /// Les trop-perçus conservés (entrées d'espèces gardées comme crédit patient).
  final num tropPercus;
  final num encaissementsEspeces;
  final num contrepassationsEspeces;
  final num remboursementsEspeces;
  final num alimentations;

  /// Net encaissé par type de versement (libellé, contre-passations déduites), tous modes.
  final Map<String, num> parMode;

  /// ouverture + encaissements espèces + trop-perçus conservés − contre-passations espèces − remboursements espèces + alimentations.
  num get theorique => ouverture + encaissementsEspeces + tropPercus - contrepassationsEspeces - remboursementsEspeces + alimentations;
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
  num enc = 0, contre = 0, remb = 0, alim = 0, trop = 0;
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
    if (x['sens'] == sensTropPercu) trop += _n(x['montant']);
  }
  return TotauxSession(ouverture: _n(session['montantOuverture']), encaissementsEspeces: enc, contrepassationsEspeces: contre, remboursementsEspeces: remb, alimentations: alim, parMode: parMode, tropPercus: trop);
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
  ComptesCaisse comptes = const ComptesCaisse(),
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
    'tropPercus': t.tropPercus,
    if (ecart != 0) 'ecartStatut': ecartEnAttenteQualification,
    'statut': statutSessionEnAttente,
  }, ecritures: [
    // L'ÉCART repose au compte d'ATTENTE tant que le comptable ne l'a pas qualifié (BK 12) : excédent = la caisse reçoit (débit 571) contre l'attente ; manquant = l'attente reçoit contre la caisse.
    if (ecart != 0)
      ..._ecrituresMouvement('${session['numero']}-ECART', _jour(maintenant), 'Écart de caisse ${session['numero']} (${ecart > 0 ? 'excédent' : 'manquant'}) en attente de qualification',
          ecart > 0 ? compteCaisse : comptes.attenteEcart, ecart > 0 ? comptes.attenteEcart : compteCaisse, ecart.abs(), pieceId: '${session['id']}'),
  ], alertes: [
    if (ecart != 0) RefusSession(codeOuvertureEcart, 'Écart de clôture de ${_fcfa(ecart)} : la session part en validation avec son motif ; l’écart repose au compte d’attente jusqu’à sa qualification par le comptable.', geste: 'Le comptable qualifie l’écart (manquant ou excédent) et valide.')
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
  String nomUtilisateur = '',
}) {
  if ('${session['utilisateur']}' == utilisateur) {
    return _r(codeClotureValideeParSonAgent, 'La session ${session['numero'] ?? session['id']} est la vôtre : on ne valide jamais sa propre clôture (le caissier clôture seul, la Direction ou le comptable valide).', geste: 'Faire valider par la Direction ou le comptable.');
  }
  if (!gestes.peut(role, gesteCaisseValiderCloture)) {
    return _r(codeSessionGesteReserve, 'Valider la clôture d’une session de caisse est le geste réservé « Valider une clôture de caisse » : votre rôle ne le détient pas.', geste: gesteCaisseValiderCloture);
  }
  if (session['statut'] != statutSessionEnAttente) {
    return _r(codeSessionNonEnAttente, 'La session ${session['numero'] ?? session['id']} n’attend pas de validation (${session['statut']}).', geste: 'Choisir une session en attente de validation.');
  }
  return ResultatSession(fiche: {
    ...session,
    'statut': statutSessionCloturee,
    'valideePar': nomUtilisateur.isEmpty ? utilisateur : nomUtilisateur,
    'valideeParCle': utilisateur,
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
  'restitution_credit': 'Restitution d’un crédit patient',
};

/// Le motif qui relève du PHARMACIEN (retour de médicament) : les autres motifs relèvent de la validation financière (DAF, comptable) : voir [validerBon].
const String motifRetourMedicament = 'retour_medicament';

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
  // BK 13 : un SEUL geste (valider un remboursement) ; le retour de médicament se valide par lui seul (pharmacien), les autres motifs exigent en plus la validation financière
  // (le geste de valider une clôture de caisse : DAF, comptable) : aucun nom de rôle n'est écrit ici.
  if (bon['motifCode'] != motifRetourMedicament && !gestes.peut(role, gesteCaisseValiderCloture)) {
    return _rb(codeBonValidationFinanciere, 'Ce bon n’est pas un retour de médicament (${bon['motif'] ?? bon['motifCode']}) : sa validation relève de la direction financière (Direction, comptable), pas du pharmacien.', geste: gesteCaisseValiderCloture);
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
/// Écriture : débit 4191 (le crédit patient, que l'avoir non remboursé a créé ; OPTION A, Direction 23/11/2026 : aucun 411 n'est écrit pour un patient), crédit caisse.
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
  String? comptePatients,
  ComptesCaisse comptes = const ComptesCaisse(),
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
  // (c) le remboursement d'un CRÉDIT (trop-perçu conservé) et (d) celui d'une facture payée sur avoir validé soldent le même compte : le crédit patient (4191), que le trop-perçu (Dr 571 / Cr 4191)
  // ou l'avoir (Dr 706 / Cr 4191) a créé. Net de l'avoir : débit 706 / crédit 571, sans 411 (OPTION A). Un avoir émis AVANT cette décision (crédité au 411) se reclasse à la main.
  final ecr = _ecrituresMouvement(numero, jour, 'Remboursement ${bon['avoirReference'] ?? bon['tropPercuNumero'] ?? ''} — reçu ${bon['factureNumero'] ?? ''} (${bon['motif'] ?? ''})', (comptePatients ?? '').trim().isEmpty ? comptes.creditPatient : comptePatients!.trim(), compteCaisse, m, pieceId: id);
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
  if (session == null || session['statut'] != statutSessionOuverte) {
    return _rm(codeSessionRequise, 'Une alimentation se verse dans une session OUVERTE : le caissier doit avoir ouvert sa caisse.', geste: 'Faire ouvrir la caisse du caissier.');
  }
  if (!gestes.peut(role, gesteApprovisionnerCaisse)) {
    return _rm(codeSessionGesteReserve, 'Approvisionner la caisse relève du geste réservé « Approvisionner la caisse depuis le coffre » : votre rôle ne le détient pas.', geste: gesteApprovisionnerCaisse);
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
      'approuvePar': utilisateur,
      'caissier': session['utilisateur'],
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
    if (x['sens'] == sensTropPercu && '${x['patientId']}' == patientId && x['statut'] != 'archive') credit += _n(x['montant']);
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

// ---------------------------------------------------------------------------------------------------------------------------------------------
// TROP-PERÇU CONSERVÉ ET BON DE RESTITUTION DU CRÉDIT (BK 16 et correction des écritures du crédit patient, 23/11/2026)
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// CONSERVE un TROP-PERÇU : le patient laisse plus que le dû, la clinique le garde comme CRÉDIT PATIENT, rattaché à son DOSSIER (jamais au caissier). Ce n'est pas un produit : l'écriture
/// est débit caisse (571) contre crédit « clients, avances et acomptes reçus » (4191, compte lu du paramètre). L'argent entre dans les espèces de la session. [factureId] et [factureNumero] :
/// le reçu d'origine, que tout remboursement ultérieur référence.
ResultatMouvement conserverTropPercu({
  required Map<String, Object?>? session,
  required String utilisateur,
  required String role,
  required DroitsGestes gestes,
  required Iterable<Map<String, Object?>> mouvements,
  required String id,
  required num montant,
  required String patientId,
  String patient = '',
  String patientCode = '',
  String factureId = '',
  String factureNumero = '',
  required String maintenant,
  ComptesCaisse comptes = const ComptesCaisse(),
  String motif = '',
}) {
  if (session == null || session['statut'] != statutSessionOuverte || '${session['utilisateur']}' != utilisateur) {
    return _rm(codeSessionRequise, 'Un trop-perçu se conserve dans une session ouverte à votre nom.', geste: 'Ouvrir ma caisse.');
  }
  if (!gestes.peut(role, gesteCaisseSession)) {
    return _rm(codeSessionGesteReserve, 'Conserver un trop-perçu relève du geste réservé « Tenir sa caisse » : votre rôle ne le détient pas.', geste: gesteCaisseSession);
  }
  if (patientId.trim().isEmpty) {
    return _rm(codeTropPercuDossier, 'Un crédit patient se rattache à un dossier : un client libre (sans dossier) n’a pas de crédit.', geste: 'Ouvrir le dossier du patient, ou rendre la monnaie.');
  }
  if (!(montant > 0) || montant != montant.truncate()) {
    return _rm(codeTropPercuMontant, 'Le trop-perçu est un entier de francs strictement supérieur à 0.', geste: 'Corriger le montant.');
  }
  final jour = _jour(maintenant);
  final numero = numeroSuivant('caisse.mouvements', date: jour, existants: mouvements);
  return ResultatMouvement(
    mouvement: {
      'id': id,
      'numero': numero,
      'sens': sensTropPercu,
      'montant': montant,
      'sessionId': session['id'],
      'utilisateur': utilisateur,
      'patientId': patientId,
      'patient': patient,
      'patientCode': patientCode,
      if (factureId.isNotEmpty) 'factureId': factureId,
      if (factureNumero.isNotEmpty) 'factureNumero': factureNumero,
      'compteCredit': comptes.creditPatient,
      if (motif.trim().isNotEmpty) 'motif': motif.trim(),
      'date': jour,
      'dateHeure': maintenant,
      'statut': 'actif',
    },
    ecritures: _ecrituresMouvement(numero, jour, 'Trop-perçu conservé en crédit patient${patient.isEmpty ? '' : ' — $patient'}${factureNumero.isEmpty ? '' : ' (reçu $factureNumero)'}', compteCaisse, comptes.creditPatient, montant, pieceId: id),
  );
}

/// PROPOSE un bon de RESTITUTION d'un crédit (trop-perçu conservé) : il se rattache au mouvement du trop-perçu, donc au reçu d'origine ; cumul des bons jamais supérieur à ce trop-perçu, ni au
/// crédit disponible du patient.
ResultatBon proposerBonCredit({
  required Map<String, Object?>? tropPercu,
  required Iterable<Map<String, Object?>> bons,
  required String id,
  required num montant,
  required String motifCode,
  required String utilisateur,
  required String maintenant,
  required num creditDisponible,
  String observations = '',
}) {
  if (tropPercu == null || tropPercu['sens'] != sensTropPercu || tropPercu['statut'] == 'archive') {
    return _rb(codeBonRecuRequis, 'Une restitution se rattache au trop-perçu conservé, donc au reçu d’origine : aucun trop-perçu désigné.', geste: 'Choisir le trop-perçu du patient.');
  }
  if (!motifsRemboursement.containsKey(motifCode)) {
    return _rb(codeBonMotifInconnu, 'Motif « $motifCode » inconnu.', geste: 'Choisir un motif de la liste.');
  }
  if (!(montant > 0) || montant != montant.truncate()) {
    return _rb(codeBonMontantInvalide, 'Le montant du bon est un entier strictement supérieur à 0 FCFA.', geste: 'Corriger le montant.');
  }
  final tid = '${tropPercu['id']}';
  final engage = bons.where((b) => '${b['tropPercuId']}' == tid && b['statut'] != statutBonRefuse && b['statut'] != 'archive').fold<num>(0, (a, b) => a + _n(b['montant']));
  final reste = _n(tropPercu['montant']) - engage;
  if (montant > reste) {
    return _rb(codeBonDepasseAvoir, 'Le bon (${_fcfa(montant)}) dépasse ce que le trop-perçu ${tropPercu['numero']} laisse à restituer (${_fcfa(reste < 0 ? 0 : reste)}) : pas de double remboursement.', geste: 'Réduire le montant.');
  }
  if (montant > creditDisponible) {
    return _rb(codeBonDepasseCredit, 'Le bon (${_fcfa(montant)}) dépasse le crédit disponible du patient (${_fcfa(creditDisponible < 0 ? 0 : creditDisponible)}).', geste: 'Réduire le montant.');
  }
  return ResultatBon(fiche: {
    'id': id,
    'numero': numeroSuivant('caisse.bons-retour', date: _jour(maintenant), existants: bons),
    'source': 'credit',
    'tropPercuId': tid,
    'tropPercuNumero': tropPercu['numero'],
    'factureId': tropPercu['factureId'],
    'factureNumero': tropPercu['factureNumero'],
    'patientId': tropPercu['patientId'],
    'patient': tropPercu['patient'],
    'patientCode': tropPercu['patientCode'],
    'montant': montant,
    'motifCode': motifCode,
    'motif': motifsRemboursement[motifCode],
    if (observations.trim().isNotEmpty) 'observations': observations.trim(),
    'propositionPar': utilisateur,
    'propositionLe': maintenant,
    'statut': statutBonPropose,
  });
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// ÉCART DE CAISSE : QUALIFICATION ET RÉGULARISATION (BK 12)
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// La régularisation déjà posée sur l'écart d'une session (le mouvement du journal), ou `null`. La session close n'est JAMAIS réécrite : sa qualification se lit ici.
Map<String, Object?>? regularisationDeEcart(Map<String, Object?> session, Iterable<Map<String, Object?>> mouvements) {
  for (final x in mouvements) {
    if (x['sens'] == sensRegularisationEcart && '${x['sessionId']}' == '${session['id']}' && x['statut'] != 'archive') return x;
  }
  return null;
}

/// Le statut lisible de l'écart d'une session : `null` (aucun écart), EN_ATTENTE_QUALIFICATION, ou QUALIFIE.
String? statutEcart(Map<String, Object?> session, Iterable<Map<String, Object?>> mouvements) {
  if (session['ecart'] == null || _n(session['ecart']) == 0) return null;
  return regularisationDeEcart(session, mouvements) == null ? ecartEnAttenteQualification : ecartQualifie;
}

/// Les sessions closes dont l'écart attend sa qualification (la file du comptable).
List<Map<String, Object?>> ecartsAQualifier(Iterable<Map<String, Object?>> sessions, Iterable<Map<String, Object?>> mouvements) => [
      for (final s in sessions)
        if (_actif(s) && s['statut'] != statutSessionOuverte && statutEcart(s, mouvements) == ecartEnAttenteQualification) s
    ];

/// QUALIFIE et VALIDE l'écart d'une session clôturée : le COMPTABLE (geste réservé, réglable par la fiche de rôle) dit s'il s'agit d'un MANQUANT (charge, compte réglé aux paramètres) ou d'un
/// EXCÉDENT (produit, compte réglé), par une écriture de RÉGULARISATION datée et motivée qui solde le compte d'attente. L'agent de la session ne qualifie jamais son propre écart. Rien n'est réécrit
/// sur la session.
ResultatMouvement qualifierEcart({
  required Map<String, Object?> session,
  required String qualification,
  required String motif,
  required String utilisateur,
  required String role,
  required DroitsGestes gestes,
  required Iterable<Map<String, Object?>> mouvements,
  required String id,
  required String maintenant,
  ComptesCaisse comptes = const ComptesCaisse(),
}) {
  if (!gestes.peut(role, gesteCaisseQualifierEcart)) {
    return _rm(codeEcartGesteReserve, 'Qualifier un écart de caisse est le geste réservé « Qualifier un écart de caisse » : votre rôle ne le détient pas.', geste: gesteCaisseQualifierEcart);
  }
  if ('${session['utilisateur']}' == utilisateur) {
    return _rm(codeEcartParSonAgent, 'L’écart de la session ${session['numero'] ?? session['id']} est celui de votre propre caisse : l’agent de la session ne qualifie jamais son écart.', geste: 'Faire qualifier l’écart par le comptable.');
  }
  if (session['statut'] == statutSessionOuverte) {
    return _rm(codeEcartSessionOuverte, 'La session ${session['numero'] ?? session['id']} est encore ouverte : son écart n’existe qu’à la clôture.', geste: 'Attendre la clôture.');
  }
  final ecart = _n(session['ecart']);
  if (ecart == 0) {
    return _rm(codeEcartNul, 'La session ${session['numero'] ?? session['id']} n’a pas d’écart à qualifier.', geste: 'Choisir une session avec écart.');
  }
  if (regularisationDeEcart(session, mouvements) != null) {
    return _rm(codeEcartDejaQualifie, 'L’écart de la session ${session['numero'] ?? session['id']} est déjà qualifié : une régularisation ne se rejoue pas (pour corriger, passer une écriture inverse motivée).', geste: 'Choisir une autre session.');
  }
  if (qualification != qualificationManquant && qualification != qualificationExcedent) {
    return _rm(codeEcartQualificationIncoherente, 'La qualification d’un écart est « manquant » (charge) ou « excédent » (produit).', geste: 'Choisir manquant ou excédent.');
  }
  if ((ecart < 0) != (qualification == qualificationManquant)) {
    return _rm(codeEcartQualificationIncoherente, 'L’écart de ${_fcfa(ecart)} est ${ecart < 0 ? 'un manquant' : 'un excédent'} : il ne peut pas être qualifié ${qualification == qualificationManquant ? 'manquant' : 'excédent'}.', geste: 'Qualifier selon le signe de l’écart.');
  }
  if (motif.trim().isEmpty) {
    return _rm(codeEcartMotifRequis, 'La régularisation d’un écart de caisse se motive.', geste: 'Écrire le motif de la régularisation.');
  }
  final jour = _jour(maintenant);
  final numero = numeroSuivant('caisse.mouvements', date: jour, existants: mouvements);
  final m = ecart.abs();
  final manquant = qualification == qualificationManquant;
  return ResultatMouvement(
    mouvement: {
      'id': id,
      'numero': numero,
      'sens': sensRegularisationEcart,
      'montant': m,
      'sessionId': session['id'],
      'sessionNumero': session['numero'],
      'agentSession': session['utilisateur'],
      'qualification': qualification,
      'compteRegularisation': manquant ? comptes.ecartManquant : comptes.ecartExcedent,
      'motif': motif.trim(),
      'utilisateur': utilisateur,
      'date': jour,
      'dateHeure': maintenant,
      'statut': 'actif',
    },
    ecritures: manquant
        ? _ecrituresMouvement(numero, jour, 'Régularisation du manquant de caisse ${session['numero'] ?? ''} — ${motif.trim()}', comptes.ecartManquant, comptes.attenteEcart, m, pieceId: id)
        : _ecrituresMouvement(numero, jour, 'Régularisation de l’excédent de caisse ${session['numero'] ?? ''} — ${motif.trim()}', comptes.attenteEcart, comptes.ecartExcedent, m, pieceId: id),
  );
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// TROP-PERÇU RENDU, VIEILLISSEMENT DES CRÉDITS, REJEU APRÈS CLÔTURE (compléments BK, 23/11/2026)
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Le choix TRACÉ du caissier devant un trop-perçu : [choixLaisserAuCredit] (crédit patient, [conserverTropPercu]) ou [choixRendre] ([rendreTropPercu]).
const String choixLaisserAuCredit = 'laisser_au_credit';
const String choixRendre = 'rendre';

/// Le trop-perçu RENDU en espèces : aucun crédit n'est créé, aucune écriture (la monnaie rendue défait l'excédent reçu) ; la décision est TRACÉE (mouvement de journal) pour que l'écart de
/// caisse n'ait pas à l'expliquer. Même session, même geste que [conserverTropPercu].
ResultatMouvement rendreTropPercu({
  required Map<String, Object?>? session,
  required String utilisateur,
  required String role,
  required DroitsGestes gestes,
  required Iterable<Map<String, Object?>> mouvements,
  required String id,
  required num montant,
  required String maintenant,
  String factureNumero = '',
  String motif = '',
}) {
  if (session == null || session['statut'] != statutSessionOuverte || '${session['utilisateur']}' != utilisateur) {
    return _rm(codeSessionRequise, 'Un trop-perçu se rend dans une session ouverte à votre nom.', geste: 'Ouvrir ma caisse.');
  }
  if (!gestes.peut(role, gesteCaisseSession)) {
    return _rm(codeSessionGesteReserve, 'Rendre un trop-perçu relève du geste réservé « Tenir sa caisse » : votre rôle ne le détient pas.', geste: gesteCaisseSession);
  }
  if (!(montant > 0) || montant != montant.truncate()) {
    return _rm(codeTropPercuMontant, 'Le trop-perçu est un entier de francs strictement supérieur à 0.', geste: 'Corriger le montant.');
  }
  final jour = _jour(maintenant);
  return ResultatMouvement(mouvement: {
    'id': id,
    'numero': numeroSuivant('caisse.mouvements', date: jour, existants: mouvements),
    'sens': sensTropPercuRendu,
    'montant': montant,
    'sessionId': session['id'],
    'utilisateur': utilisateur,
    'choix': choixRendre,
    if (factureNumero.isNotEmpty) 'factureNumero': factureNumero,
    if (motif.trim().isNotEmpty) 'motif': motif.trim(),
    'date': jour,
    'dateHeure': maintenant,
    'statut': 'actif',
  });
}

/// Un trop-perçu rendu : un mouvement de journal, sans espèces ni crédit.
const String sensTropPercuRendu = 'trop_percu_rendu';

/// L'ÉTAT DE VIEILLISSEMENT des crédits patients (le comptable) : un crédit ne périme jamais ; on montre, par patient au solde positif, l'âge du plus ancien crédit (avoir non remboursé en
/// espèces ou trop-perçu conservé). [jour] : `AAAA-MM-JJ`.
List<({String patientId, String patient, num solde, int plusAncienJours, String depuis})> vieillissementCredits({
  required Iterable<Map<String, Object?>> avoirs,
  required Iterable<Map<String, Object?>> mouvements,
  required String jour,
  Iterable<Map<String, Object?>> bons = const [],
  Iterable<Map<String, Object?>> versements = const [],
}) {
  final dates = <String, String>{};
  final noms = <String, String>{};
  void noter(Object? pid, Object? date, Object? nom) {
    final p = '${pid ?? ''}';
    if (p.isEmpty) return;
    final dj = _jour(date);
    if (dj.isEmpty) return;
    if (!dates.containsKey(p) || dj.compareTo(dates[p]!) < 0) dates[p] = dj;
    noms[p] = '${nom ?? noms[p] ?? ''}';
  }

  for (final a in avoirs) {
    if (a['statut'] != 'archive' && a['remboursement'] != 'especes') noter(a['patientId'], a['date'], a['patient']);
  }
  for (final x in mouvements) {
    if (x['sens'] == sensTropPercu && x['statut'] != 'archive') noter(x['patientId'], x['date'], x['patient']);
  }
  final aujourdhui = DateTime.tryParse(jour);
  final l = <({String patientId, String patient, num solde, int plusAncienJours, String depuis})>[];
  for (final e in dates.entries) {
    final solde = creditPatientDisponible(e.key, avoirs, mouvements, versements: versements, bons: bons);
    if (solde <= 0) continue;
    final d0 = DateTime.tryParse(e.value);
    l.add((patientId: e.key, patient: noms[e.key] ?? '', solde: solde, plusAncienJours: aujourdhui == null || d0 == null ? 0 : aujourdhui.difference(d0).inDays, depuis: e.value));
  }
  l.sort((a, b) => b.plusAncienJours.compareTo(a.plusAncienJours));
  return l;
}

const String codeSessionCloturee = 'SESSION_CLOTUREE_REJEU';

/// La MÈRE refuse au rejeu un encaissement (versement ou mouvement de caisse) daté APRÈS la clôture de sa session : une session close ne reçoit plus rien. [session] : la fiche de la session
/// que l'opération nomme, telle que la mère la détient (`null` : inconnue, rien à juger). La régularisation d'écart du comptable, posée après coup, n'est pas un encaissement : elle passe.
RefusSession? refusRejeuSessionCloturee(String collection, Map<String, Object?> champs, Map<String, Object?>? session) {
  if (collection != 'versements' && collection != colMouvementsCaisse) return null;
  if (session == null || session['statut'] == statutSessionOuverte || '${session['fermeLe'] ?? ''}'.isEmpty) return null;
  if (champs['sens'] == sensRegularisationEcart) return null;
  final quand = '${champs['dateHeure'] ?? ''}';
  if (quand.isEmpty || quand.compareTo('${session['fermeLe']}') <= 0) return null;
  return RefusSession(codeSessionCloturee,
      'La session ${session['numero'] ?? session['id']} est close depuis le ${session['fermeLe']} : un encaissement daté du $quand ne s’y rattache plus (une session close ne se réécrit jamais).',
      geste: 'Rattacher l’opération à la session ouverte du caissier.');
}
