import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:sigh_domaine/sigh_domaine.dart' as d;

import '../core/service_parametres.dart';
import 'gestes_magasin.dart';
import 'magasin.dart';

/// LA CAISSE PAR SESSIONS, côté poste (Direction, 23/11/2026) : l'orchestration du domaine `session_caisse.dart` sur le magasin. Les RÈGLES (billetage, écart, théorique, bon, remboursement,
/// alimentation, liquidité) sont au domaine ; ici on lit les fiches, on écrit ce que le domaine rend, on journalise (RG-12) et on pose les écritures comptables.
///
/// L'identité d'un caissier est la clé de l'acteur de la session (`cleActeur`), son poste est `Magasin.poste` : une seule session OUVERTE par caissier et par poste.
class SessionCaissePoste {
  const SessionCaissePoste._();

  /// INTERRUPTEUR D'ESSAI : les tests qui n'ont pas la session pour objet (parité des écrans, moteur de la facture…) le posent à `true` pour ne pas rouvrir une caisse à chaque fiche. Jamais posé
  /// par le logiciel : le verrou est la règle de la Direction (23/11/2026) ; `m8_sessions_caisse_test.dart` le laisse à `false` et prouve le verrou.
  @visibleForTesting
  static bool desactiveEnEssai = false;

  static Fiche? ouverte(Magasin m) =>
      d.sessionOuverteDe(m.collection(d.colSessionsCaisse).actives, utilisateur: m.cleActeur, poste: m.poste);

  /// Le verrou de la facturation et de l'encaissement : `null` quand une session est OUVERTE à ce nom et à ce poste.
  static d.RefusSession? verrou(Magasin m) => desactiveEnEssai
      ? null
      : d.refusSessionRequise(m.collection(d.colSessionsCaisse).actives, utilisateur: m.cleActeur, poste: m.poste);

  static List<d.Coupure> coupures(Magasin m) => d.coupuresEnService(m.collection(d.colCoupuresCaisse).toutes);

  static int fondFixe(Magasin m, DateTime date) => seuilClinique(m, 'caisse.fondDeCaisseFixe', date);
  static int reserveLiquidite(Magasin m, DateTime date) => seuilClinique(m, 'caisse.reserveLiquidite', date);
  static String compteCoffre(Magasin m, DateTime date) => '${serviceParametres(m, auteur: () => 'lecture').valeur('caisse.compteCoffre', d.parametreDateIso(date)) ?? ''}'.trim();

  /// La fiche à poser sur un journal (versement, contre-passation) de la session ouverte : `sessionId`, sans toucher la fiche d'origine.
  static Fiche rattacher(Magasin m, Fiche fiche) {
    final s = ouverte(m);
    return s == null ? fiche : {...fiche, 'sessionId': s['id']};
  }

  /// L'identifiant naît à l'insertion (préfixé de l'étiquette du poste) : un identifiant vide rendu par le domaine est retiré.
  static Fiche _sansId(Fiche f) => {...f}..remove('id');

  static d.DroitsGestes _gestes(Magasin m) => gestesDuMagasin(m);

  /// OUVRE la caisse. Une session valide est écrite ; l'écart d'ouverture est dit par les alertes du résultat.
  static d.ResultatSession ouvrir(Magasin m, {required String role, required Map<String, Object?> billetage, required DateTime maintenant, String motifEcart = ''}) {
    final r = d.ouvrirSession(
      sessions: m.collection(d.colSessionsCaisse).toutes,
      id: '',
      utilisateur: m.cleActeur,
      nomUtilisateur: m.utilisateur,
      role: role,
      gestes: _gestes(m),
      poste: m.poste,
      billetage: billetage,
      coupures: coupures(m),
      maintenant: maintenant.toIso8601String(),
      fondFixe: fondFixe(m, maintenant),
      motifEcart: motifEcart,
    );
    if (!r.ok) return r;
    final ins = m.collection(d.colSessionsCaisse).inserer(_sansId(r.fiche!), prefixe: 'SES');
    m.journaliser('Ouverture de caisse', 'M8', 'Session de caisse', '${ins.fiche['numero']}', null,
        {'fond': ins.fiche['montantOuverture'], 'attendu': ins.fiche['montantAttenduOuverture'], 'ecart': ins.fiche['ecartOuverture']});
    return d.ResultatSession(fiche: ins.fiche, alertes: r.alertes);
  }

  /// CLÔTURE la session ouverte : comptage, écart, EN_ATTENTE_VALIDATION.
  static d.ResultatSession cloturer(Magasin m, Fiche session, {required String role, required Map<String, Object?> billetage, required DateTime maintenant, String motifEcart = ''}) {
    final r = d.cloturerSession(
      session: session,
      utilisateur: m.cleActeur,
      role: role,
      gestes: _gestes(m),
      billetage: billetage,
      coupures: coupures(m),
      maintenant: maintenant.toIso8601String(),
      versements: m.collection(d.colVersements).toutes,
      mouvements: m.collection(d.colMouvementsCaisse).toutes,
      typesFiches: m.collection(d.colTypesVersement).toutes,
      motifEcart: motifEcart,
    );
    if (!r.ok) return r;
    m.collection(d.colSessionsCaisse).mettreAJour(session['id'], {for (final e in r.fiche!.entries) if (e.key != 'id') e.key: e.value});
    m.journaliser('Clôture de caisse', 'M8', 'Session de caisse', '${session['numero']}', null,
        {'theorique': r.fiche!['montantTheorique'], 'reel': r.fiche!['montantReel'], 'ecart': r.fiche!['ecart'], if (r.fiche!['motifEcart'] != null) 'motif': r.fiche!['motifEcart']});
    return d.ResultatSession(fiche: m.collection(d.colSessionsCaisse).parId(session['id']), alertes: r.alertes);
  }

  /// VALIDE la clôture : EN_ATTENTE_VALIDATION devient CLOTUREE.
  static d.ResultatSession validerCloture(Magasin m, Fiche session, {required String role, required DateTime maintenant, String observation = ''}) {
    final r = d.validerCloture(session: session, utilisateur: m.utilisateur, role: role, gestes: _gestes(m), maintenant: maintenant.toIso8601String(), observation: observation);
    if (!r.ok) return r;
    m.collection(d.colSessionsCaisse).mettreAJour(session['id'], {for (final e in r.fiche!.entries) if (e.key != 'id') e.key: e.value});
    m.journaliser('Validation de clôture de caisse', 'M8', 'Session de caisse', '${session['numero']}', null, {'ecart': session['ecart']});
    return d.ResultatSession(fiche: m.collection(d.colSessionsCaisse).parId(session['id']));
  }

  /// PROPOSE un bon de retour sur un avoir.
  static d.ResultatBon proposerBon(Magasin m, String avoirId, {required num montant, required String motifCode, required DateTime maintenant, String observations = ''}) {
    final r = d.proposerBon(
      avoir: m.collection('avoirs').parId(avoirId),
      bons: m.collection(d.colBonsRetour).toutes,
      mouvements: m.collection(d.colMouvementsCaisse).toutes,
      id: '',
      montant: montant,
      motifCode: motifCode,
      utilisateur: m.utilisateur,
      maintenant: maintenant.toIso8601String(),
      observations: observations,
    );
    if (!r.ok) return r;
    final ins = m.collection(d.colBonsRetour).inserer(_sansId(r.fiche!), prefixe: 'BRT');
    m.journaliser('Proposition de bon de retour', 'M8', 'Bon de retour', '${ins.fiche['numero']}', null, {'avoir': ins.fiche['avoirReference'], 'montant': montant, 'motif': ins.fiche['motif']});
    return d.ResultatBon(fiche: ins.fiche);
  }

  /// VALIDE ou REFUSE un bon.
  static d.ResultatBon validerBon(Magasin m, Fiche bon, {required String role, required DateTime maintenant, bool refuser = false, String motifRefus = ''}) {
    final r = d.validerBon(bon: bon, utilisateur: m.utilisateur, role: role, gestes: _gestes(m), maintenant: maintenant.toIso8601String(), refuser: refuser, motifRefus: motifRefus);
    if (!r.ok) return r;
    m.collection(d.colBonsRetour).mettreAJour(bon['id'], {for (final e in r.fiche!.entries) if (e.key != 'id') e.key: e.value});
    m.journaliser(refuser ? 'Refus de bon de retour' : 'Validation de bon de retour', 'M8', 'Bon de retour', '${bon['numero']}', null, {'montant': bon['montant']});
    return d.ResultatBon(fiche: m.collection(d.colBonsRetour).parId(bon['id']));
  }

  static d.ResultatMouvement _ecrire(Magasin m, d.ResultatMouvement r, String action, String entite) {
    final ins = m.collection(d.colMouvementsCaisse).inserer(_sansId(r.mouvement!), prefixe: 'MVC');
    for (final e in r.ecritures) {
      m.collection('ecritures').inserer(e, prefixe: 'ECR');
    }
    m.journaliser(action, 'M8', entite, '${ins.fiche['numero']}', null, {'montant': ins.fiche['montant'], 'session': ins.fiche['sessionId']});
    // La fiche rendue est celle qui est écrite (identifiant du poste compris).
    return d.ResultatMouvement(mouvement: ins.fiche, ecritures: r.ecritures);
  }

  /// REMBOURSE un bon validé en espèces, dans la session ouverte.
  static d.ResultatMouvement rembourser(Magasin m, Fiche bon, {required String role, required DateTime maintenant, num? montant}) {
    final r = d.rembourserBon(
      bon: bon,
      session: ouverte(m),
      utilisateur: m.cleActeur,
      role: role,
      gestes: _gestes(m),
      mouvements: m.collection(d.colMouvementsCaisse).toutes,
      versements: m.collection(d.colVersements).toutes,
      typesFiches: m.collection(d.colTypesVersement).toutes,
      id: '',
      maintenant: maintenant.toIso8601String(),
      montant: montant,
    );
    if (!r.ok) return r;
    return _ecrire(m, r, 'Remboursement en caisse', 'Mouvement de caisse');
  }

  /// ALIMENTE la caisse depuis le coffre.
  static d.ResultatMouvement alimenter(Magasin m, {required String role, required num montant, required DateTime maintenant, String motif = ''}) {
    final r = d.alimenterCaisse(
      session: ouverte(m),
      utilisateur: m.cleActeur,
      role: role,
      gestes: _gestes(m),
      mouvements: m.collection(d.colMouvementsCaisse).toutes,
      id: '',
      montant: montant,
      compteCoffre: compteCoffre(m, maintenant),
      maintenant: maintenant.toIso8601String(),
      motif: motif,
    );
    if (!r.ok) return r;
    return _ecrire(m, r, 'Alimentation de caisse', 'Mouvement de caisse');
  }

  /// Les espèces que la session ouverte détient, et l'alerte de liquidité contre les remboursements en attente.
  static ({num especes, num enAttente, d.RefusSession? alerte}) liquidite(Magasin m, DateTime date) {
    final s = ouverte(m);
    final mouvements = m.collection(d.colMouvementsCaisse).toutes;
    final enAttente = d.remboursementsAEffectuer(m.collection(d.colBonsRetour).toutes, mouvements).fold<num>(0, (a, e) => a + e.reste);
    final especes = s == null ? 0 : d.totauxSession(s, versements: m.collection(d.colVersements).toutes, mouvements: mouvements, typesFiches: m.collection(d.colTypesVersement).toutes).theorique;
    return (especes: especes, enAttente: enAttente, alerte: d.alerteLiquidite(especes: especes, remboursementsEnAttente: enAttente, reserve: reserveLiquidite(m, date)));
  }
}
