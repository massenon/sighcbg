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

  /// Le SEUIL de remise exceptionnelle EN VIGUEUR (PROPOSITION de 10 % tant que la Direction ne l'a pas arrêté : défaut du paramètre `caisse.seuilRemisePct`).
  static num seuilRemise(Magasin m, DateTime date) => d.seuilRemiseDe(serviceParametres(m, auteur: () => 'lecture').valeur(d.cleCaisseSeuilRemisePct, d.parametreDateIso(date)));

  /// Le SOLDE du crédit d'un patient (avoirs non remboursés en espèces, moins remboursements, bons promis et imputations), rattaché au DOSSIER du patient. Patient inconnu : 0.
  static num creditDuPatient(Magasin m, String patientId) => patientId.isEmpty
      ? 0
      : d.soldeCredit(patientId,
          avoirs: m.collection('avoirs').actives,
          bons: m.collection(d.colBonsRetour).toutes,
          mouvements: m.collection(d.colMouvementsCaisse).toutes,
          versements: m.collection(d.colVersements).toutes);

  /// Les COMPTES de la caisse (crédit patient 4191, attente d'écart 471, manquant 658, excédent 758, produit d'avoir 706) lus des paramètres à la date : jamais écrits dans une règle.
  static d.ComptesCaisse comptes(Magasin m, DateTime date) {
    final s = serviceParametres(m, auteur: () => 'lecture');
    return d.ComptesCaisse.depuis((cle) => s.valeur(cle, d.parametreDateIso(date)));
  }

  /// Le réglage de clinique « plusieurs sessions par guichet » (oui par défaut, Direction 30/11/2026) : seul un `false` explicite le retire.
  static bool plusieursParGuichet(Magasin m, DateTime date) => serviceParametres(m, auteur: () => 'lecture').valeur(d.cleCaissePlusieursSessionsParGuichet, d.parametreDateIso(date)) != false;

  static int fondFixe(Magasin m, DateTime date) => seuilClinique(m, 'caisse.fondDeCaisseFixe', date);
  static int reserveLiquidite(Magasin m, DateTime date) => seuilClinique(m, 'caisse.reserveLiquidite', date);
  static String compteCoffre(Magasin m, DateTime date) => '${serviceParametres(m, auteur: () => 'lecture').valeur('caisse.compteCoffre', d.parametreDateIso(date)) ?? ''}'.trim();

  /// La fiche à poser sur un journal (versement, contre-passation) de la session ouverte : `sessionId`, sans toucher la fiche d'origine.
  ///
  /// Un VERSEMENT y reçoit aussi son CAISSIER (Direction, 06/12/2026) : `encaissePar` (le nom de l'agent connecté) et `encaisseParId` (son compte), pour que le registre
  /// des factures se filtre par caissier. Une contre-passation n'encaisse rien : elle n'en porte pas (son auteur reste `caissier`).
  static Fiche rattacher(Magasin m, Fiche fiche) {
    final s = ouverte(m);
    return {
      ...fiche,
      if (s != null) 'sessionId': s['id'],
      if (fiche['sens'] == d.sensVersement && '${fiche[d.champEncaissePar] ?? ''}'.isEmpty) ...{
        d.champEncaissePar: m.utilisateur,
        if (m.cleActeur.isNotEmpty && m.cleActeur != m.utilisateur) d.champEncaisseParId: m.cleActeur,
      },
    };
  }

  /// L'identifiant naît à l'insertion (préfixé de l'étiquette du poste) : un identifiant vide rendu par le domaine est retiré.
  static Fiche _sansId(Fiche f) => {...f}..remove('id');

  static d.DroitsGestes _gestes(Magasin m) => gestesDuMagasin(m);

  /// OUVRE la caisse. Une session valide est écrite ; l'écart d'ouverture est dit par les alertes du résultat.
  static d.ResultatSession ouvrir(Magasin m,
      {required String role, required Map<String, Object?> billetage, required DateTime maintenant, String motifEcart = '', String tiroir = '', bool rapide = false, String motifRapide = '', int? totalDeclare}) {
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
      plusieursParGuichet: plusieursParGuichet(m, maintenant),
      tiroir: tiroir,
      rapide: rapide,
      motifRapide: motifRapide,
      totalDeclare: totalDeclare,
    );
    if (!r.ok) return r;
    final ins = m.collection(d.colSessionsCaisse).inserer(_sansId(r.fiche!), prefixe: 'SES');
    m.journaliser(rapide ? 'Ouverture rapide de caisse' : 'Ouverture de caisse', 'M8', 'Session de caisse', '${ins.fiche['numero']}', null,
        {'fond': ins.fiche['montantOuverture'], 'attendu': ins.fiche['montantAttenduOuverture'], 'ecart': ins.fiche['ecartOuverture'], if (rapide) 'motifRapide': motifRapide.trim(), if (tiroir.isNotEmpty) 'tiroir': tiroir});
    return d.ResultatSession(fiche: ins.fiche, alertes: r.alertes);
  }

  /// CLÔTURE la session ouverte : comptage, écart, EN_ATTENTE_VALIDATION.
  ///
  /// [declares] (06/12/2026) : les totaux DÉCLARÉS par type hors espèces (TPE, Mobile Money : ticket de télécollecte, solde marchand). L'écart par modalité est
  /// calculé par le domaine ([d.ecartsClotureParModalite]) AVANT la clôture et gardé sur la session (`ecartsModalites`) ; un écart non motivé est refusé.
  static d.ResultatSession cloturer(Magasin m, Fiche session,
      {required String role, required Map<String, Object?> billetage, required DateTime maintenant, String motifEcart = '', int? totalDeclare, Map<String, num?> declares = const {}}) {
    final especes = totalDeclare ?? (billetage.isEmpty ? null : d.totalBilletage(billetage, coupures(m)).total);
    final ecarts = d.ecartsClotureParModalite(
        session: session,
        versements: m.collection(d.colVersements).toutes,
        mouvements: m.collection(d.colMouvementsCaisse).toutes,
        typesFiches: m.collection(d.colTypesVersement).toutes,
        especesComptees: especes,
        declares: declares);
    final refusModalite = d.refusClotureEcartsModalites(ecarts, motif: motifEcart);
    if (refusModalite != null) return d.ResultatSession(refus: refusModalite);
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
      comptes: comptes(m, maintenant),
      totalDeclare: totalDeclare,
    );
    if (!r.ok) return r;
    // RG-10 (Direction, 06/12/2026) : l'écriture de l'écart passe le contrôle commun d'équilibre avant toute écriture.
    final desequilibre = d.cpaRefusEquilibreAuto(r.ecritures, origine: 'Écriture de l’écart de caisse');
    if (desequilibre != null) return d.ResultatSession(refus: d.RefusSession(desequilibre.code, desequilibre.motif, geste: desequilibre.geste));
    m.collection(d.colSessionsCaisse).mettreAJour(session['id'], {
      for (final e in r.fiche!.entries) if (e.key != 'id') e.key: e.value,
      'ecartsModalites': [for (final e in ecarts) e.enFiche()],
      // Un écart hors espèces se motive aussi : le motif est gardé même quand le tiroir est juste.
      if (motifEcart.trim().isNotEmpty) 'motifEcart': motifEcart.trim(),
    });
    // L'écart repose au compte d'ATTENTE tant que le comptable ne l'a pas qualifié : écriture équilibrée en brouillon.
    for (final e in r.ecritures) {
      m.collection('ecritures').inserer(e, prefixe: 'ECR');
    }
    m.journaliser('Clôture de caisse', 'M8', 'Session de caisse', '${session['numero']}', null,
        {
          'theorique': r.fiche!['montantTheorique'],
          'reel': r.fiche!['montantReel'],
          'ecart': r.fiche!['ecart'],
          if (motifEcart.trim().isNotEmpty) 'motif': motifEcart.trim(),
          for (final e in ecarts)
            if (!e.especes && e.declare != null) 'declare_${e.type}': e.declare,
        });
    return d.ResultatSession(fiche: m.collection(d.colSessionsCaisse).parId(session['id']), alertes: r.alertes);
  }

  /// VALIDE la clôture : EN_ATTENTE_VALIDATION devient CLOTUREE.
  static d.ResultatSession validerCloture(Magasin m, Fiche session, {required String role, required DateTime maintenant, String observation = ''}) {
    final r = d.validerCloture(session: session, utilisateur: m.cleActeur, nomUtilisateur: m.utilisateur, role: role, gestes: _gestes(m), maintenant: maintenant.toIso8601String(), observation: observation);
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
      // Un bon ne dépasse pas ce qui reste du crédit du patient (une partie a pu être imputée sur une pièce ou promise à un autre bon).
      creditDisponible: '${m.collection('avoirs').parId(avoirId)?['patientId'] ?? ''}'.isEmpty ? null : creditDuPatient(m, '${m.collection('avoirs').parId(avoirId)!['patientId']}'),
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
    // RG-10 : l'écriture d'une opération de caisse passe le contrôle commun d'équilibre ; déséquilibrée, ni le mouvement ni l'écriture ne s'écrivent.
    final desequilibre = d.cpaRefusEquilibreAuto(r.ecritures, origine: 'Écriture d’une opération de caisse');
    if (desequilibre != null) return d.ResultatMouvement(refus: d.RefusSession(desequilibre.code, desequilibre.motif, geste: desequilibre.geste));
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
      comptes: comptes(m, maintenant),
    );
    if (!r.ok) return r;
    return _ecrire(m, r, 'Remboursement en caisse', 'Mouvement de caisse');
  }

  /// CONSERVE un TROP-PERÇU comme crédit patient (débit 571 / crédit 4191), rattaché au dossier du patient, dans la session ouverte.
  static d.ResultatMouvement conserverTropPercu(Magasin m, String patientId, {required String role, required num montant, required DateTime maintenant, String factureId = '', String motif = ''}) {
    final p = m.collection('patients').parId(patientId);
    final f = factureId.isEmpty ? null : m.collection('factures').parId(factureId);
    final r = d.conserverTropPercu(
      session: ouverte(m),
      utilisateur: m.cleActeur,
      role: role,
      gestes: _gestes(m),
      mouvements: m.collection(d.colMouvementsCaisse).toutes,
      id: '',
      montant: montant,
      patientId: patientId,
      patient: p == null ? '' : '${p['nom'] ?? ''} ${p['prenom'] ?? ''}'.trim(),
      patientCode: '${p?['code'] ?? ''}',
      factureId: factureId,
      factureNumero: '${f?['numero'] ?? ''}',
      maintenant: maintenant.toIso8601String(),
      comptes: comptes(m, maintenant),
      motif: motif,
    );
    if (!r.ok) return r;
    return _ecrire(m, r, 'Trop-perçu conservé en crédit patient', 'Mouvement de caisse');
  }

  /// RENDRE un trop-perçu en espèces : choix tracé, aucun crédit.
  static d.ResultatMouvement rendreTropPercu(Magasin m, {required String role, required num montant, required DateTime maintenant, String factureId = '', String motif = ''}) {
    final f = factureId.isEmpty ? null : m.collection('factures').parId(factureId);
    final r = d.rendreTropPercu(
      session: ouverte(m),
      utilisateur: m.cleActeur,
      role: role,
      gestes: _gestes(m),
      mouvements: m.collection(d.colMouvementsCaisse).toutes,
      id: '',
      montant: montant,
      maintenant: maintenant.toIso8601String(),
      factureNumero: '${f?['numero'] ?? ''}',
      motif: motif,
    );
    if (!r.ok) return r;
    return _ecrire(m, r, 'Trop-perçu rendu en espèces', 'Mouvement de caisse');
  }

  /// PROPOSE un bon de restitution d'un crédit (trop-perçu conservé).
  static d.ResultatBon proposerBonCredit(Magasin m, String tropPercuId, {required num montant, required String motifCode, required DateTime maintenant, String observations = ''}) {
    final tp = m.collection(d.colMouvementsCaisse).parId(tropPercuId);
    final r = d.proposerBonCredit(
      tropPercu: tp,
      bons: m.collection(d.colBonsRetour).toutes,
      id: '',
      montant: montant,
      motifCode: motifCode,
      utilisateur: m.utilisateur,
      maintenant: maintenant.toIso8601String(),
      creditDisponible: tp == null ? 0 : creditDuPatient(m, '${tp['patientId'] ?? ''}'),
      observations: observations,
    );
    if (!r.ok) return r;
    final ins = m.collection(d.colBonsRetour).inserer(_sansId(r.fiche!), prefixe: 'BRT');
    m.journaliser('Proposition de bon de restitution de crédit', 'M8', 'Bon de retour', '${ins.fiche['numero']}', null, {'trop_percu': ins.fiche['tropPercuNumero'], 'montant': montant, 'motif': ins.fiche['motif']});
    return d.ResultatBon(fiche: ins.fiche);
  }

  /// QUALIFIE et VALIDE l'écart d'une session close (comptable) : manquant ou excédent, écriture de régularisation datée et motivée ; la session n'est pas réécrite.
  static d.ResultatMouvement qualifierEcart(Magasin m, Fiche session, {required String role, required String qualification, required String motif, required DateTime maintenant}) {
    final r = d.qualifierEcart(
      session: session,
      qualification: qualification,
      motif: motif,
      utilisateur: m.cleActeur,
      role: role,
      gestes: _gestes(m),
      mouvements: m.collection(d.colMouvementsCaisse).toutes,
      id: '',
      maintenant: maintenant.toIso8601String(),
      comptes: comptes(m, maintenant),
    );
    if (!r.ok) return r;
    return _ecrire(m, r, 'Régularisation d’un écart de caisse', 'Mouvement de caisse');
  }

  /// APPROVISIONNE la caisse depuis le coffre (geste `approvisionner_caisse`) : la session visée est la session OUVERTE [session] d'un caissier (à défaut, la sienne) ; le mouvement porte
  /// l'auteur qui le signe.
  static d.ResultatMouvement alimenter(Magasin m, {required String role, required num montant, required DateTime maintenant, String motif = '', Fiche? session}) {
    final r = d.alimenterCaisse(
      session: session ?? ouverte(m),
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

  // ---------------------------------------------------------------------------------------------------------------------------------------------
  // OPÉRATIONS LIBRES, GUICHETS, PLAFOND DE DÉCAISSEMENT, DEMANDES DE REMBOURSEMENT (06/12/2026)
  // ---------------------------------------------------------------------------------------------------------------------------------------------

  /// Le PLAFOND de décaissement EN VIGUEUR du caissier connecté (fiche datée des paramètres de caisse), ou `null` : aucun plafond réglé pour lui.
  static num? plafondDecaissement(Magasin m, DateTime date) =>
      d.plafondDecaissementDe(m.collection(d.colPlafondsDecaissement).toutes, caissier: m.cleActeur, date: d.parametreDateIso(date));

  /// Le GUICHET auquel ce poste est rattaché (paramètres de caisse), ou `null` : non rattaché.
  static Fiche? guichet(Magasin m) => d.guichetDuPoste(m.collection(d.colGuichetsCaisse).toutes, m.poste);

  /// PASSE UNE OPÉRATION LIBRE (entrée ou sortie d'espèces hors facture) dans la session ouverte : mouvement de journal, écriture équilibrée en brouillon, RG-12.
  static d.ResultatMouvement operationLibre(Magasin m,
      {required String role,
      required String categorie,
      required num montant,
      required String motif,
      required String compteContrepartie,
      required DateTime maintenant,
      String piece = '',
      String patientId = ''}) {
    final p = patientId.isEmpty ? null : m.collection('patients').parId(patientId);
    final r = d.enregistrerOperationLibre(
      session: ouverte(m),
      utilisateur: m.cleActeur,
      nomUtilisateur: m.utilisateur,
      role: role,
      gestes: _gestes(m),
      mouvements: m.collection(d.colMouvementsCaisse).toutes,
      versements: m.collection(d.colVersements).toutes,
      typesFiches: m.collection(d.colTypesVersement).toutes,
      planComptable: m.collection('comptes').actives,
      id: '',
      categorie: categorie,
      montant: montant,
      motif: motif,
      compteContrepartie: compteContrepartie,
      maintenant: maintenant.toIso8601String(),
      piece: piece,
      patientId: patientId,
      patient: p == null ? '' : '${p['nom'] ?? ''} ${p['prenom'] ?? ''}'.trim(),
      plafond: plafondDecaissement(m, maintenant),
    );
    if (!r.ok) return r;
    // L'écriture porte l'identifiant du mouvement ÉCRIT (il naît à l'insertion) : la pièce comptable se retrouve.
    final ins = m.collection(d.colMouvementsCaisse).inserer(_sansId(r.mouvement!), prefixe: 'MVC');
    for (final e in r.ecritures) {
      m.collection('ecritures').inserer({...e, 'pieceId': ins.fiche['id']}, prefixe: 'ECR');
    }
    m.journaliser('Opération de caisse', 'M8', 'Mouvement de caisse', '${ins.fiche['numero']}', null,
        {'categorie': ins.fiche['categorie'], 'montant': ins.fiche['montant'], 'session': ins.fiche['sessionId'], 'contrepartie': ins.fiche['compteContrepartie'], if ('${ins.fiche['pieceJustificative'] ?? ''}'.isNotEmpty) 'piece': ins.fiche['pieceJustificative']});
    return d.ResultatMouvement(mouvement: ins.fiche, ecritures: r.ecritures);
  }

  /// CRÉE ou MODIFIE un guichet (geste `caisse_parametres`). Refus nommé, ou `null`.
  static d.RefusSession? enregistrerGuichet(Magasin m, {required String role, required String libelle, String service = '', List<String> postes = const [], required DateTime maintenant, String? id}) {
    final col = m.collection(d.colGuichetsCaisse);
    final refus = d.refusGuichet(gestes: _gestes(m), role: role, libelle: libelle, existants: col.toutes, idExclu: id);
    if (refus != null) return refus;
    final fiche = d.ficheGuichet(libelle: libelle, service: service, postes: postes, depuis: d.parametreDateIso(maintenant), auteur: m.utilisateur);
    if (id == null) {
      final ins = col.inserer(fiche, prefixe: 'GCH');
      m.journaliser('Création d’un guichet de caisse', 'M8', 'Guichet de caisse', '${ins.fiche['libelle']}', null, {'service': service, 'postes': postes.join(', ')});
    } else {
      col.mettreAJour(id, {...fiche, 'service': service.trim()}..remove('statut'));
      m.journaliser('Modification d’un guichet de caisse', 'M8', 'Guichet de caisse', libelle.trim(), null, {'service': service, 'postes': postes.join(', ')});
    }
    return null;
  }

  /// ARCHIVE un guichet (RG-14, annulable par la restauration).
  static d.RefusSession? archiverGuichet(Magasin m, String id, {required String role, bool restaurer = false}) {
    final refus = d.refusParametresCaisse(_gestes(m), role);
    if (refus != null) return refus;
    final col = m.collection(d.colGuichetsCaisse);
    restaurer ? col.restaurer(id) : col.archiver(id);
    m.journaliser(restaurer ? 'Restauration d’un guichet de caisse' : 'Archivage d’un guichet de caisse', 'M8', 'Guichet de caisse', id, null, null);
    return null;
  }

  /// POSE un plafond de décaissement DATÉ pour un caissier : une nouvelle fiche (l'ancienne reste, l'historique se lit). Refus nommé, ou `null`.
  static d.RefusSession? poserPlafond(Magasin m, {required String role, required String caissier, required String nomCaissier, required Object? montant, required String depuis}) {
    final refus = d.refusPlafond(gestes: _gestes(m), role: role, caissier: caissier, montant: montant, depuis: depuis);
    if (refus != null) return refus;
    final v = d.nombreOuZero(montant).toInt();
    m.collection(d.colPlafondsDecaissement).inserer({'caissier': caissier, 'caissierNom': nomCaissier, 'montant': v, 'depuis': depuis, 'auteur': m.utilisateur, 'statut': 'actif'}, prefixe: 'PLD');
    m.journaliser('Plafond de décaissement réglé', 'M8', 'Plafond de décaissement', nomCaissier.isEmpty ? caissier : nomCaissier, null, {'montant': v, 'depuis': depuis});
    return null;
  }

  // ---------------------------------------------------------------------------------------------------------------------------------------------
  // LES COUPURES (référentiel `coupuresCaisse`) : créer, modifier, archiver (annulable), sous le geste `caisse_parametres`
  // ---------------------------------------------------------------------------------------------------------------------------------------------

  /// Un poste neuf n'a aucune fiche : les valeurs d'attente servent au billetage sans être modifiables. Avant toute modification, elles sont ENREGISTRÉES (mêmes identifiants), pour que la clinique
  /// les règle. Idempotent.
  static void enregistrerCoupuresAttente(Magasin m) {
    final col = m.collection(d.colCoupuresCaisse);
    if (col.toutes.isNotEmpty) return;
    for (final f in d.coupuresCaisseSemence()) {
      col.inserer(f);
    }
  }

  /// CRÉE une coupure. Rend le refus nommé, ou `null`.
  static d.RefusSession? creerCoupure(Magasin m, {required String role, required Object? valeur, required String nature, String libelle = ''}) {
    final col = m.collection(d.colCoupuresCaisse);
    final refus = d.refusCoupure(gestes: _gestes(m), role: role, valeur: valeur, nature: nature, existantes: col.toutes);
    if (refus != null) return refus;
    enregistrerCoupuresAttente(m);
    final ordre = col.toutes.length + 1;
    final ins = col.inserer(d.ficheCoupure(valeur: valeur, nature: nature, ordre: ordre, libelle: libelle), prefixe: 'CP');
    m.journaliser('Création d’une coupure', 'M8', 'Coupure de caisse', '${ins.fiche['libelle']}', null, {'valeur': ins.fiche['valeur'], 'nature': nature});
    return null;
  }

  /// MODIFIE une coupure (valeur, nature, libellé) : la valeur d'une coupure déjà comptée reste gelée sur ses billetages passés.
  static d.RefusSession? modifierCoupure(Magasin m, String id, {required String role, required Object? valeur, required String nature, String libelle = ''}) {
    final col = m.collection(d.colCoupuresCaisse);
    final refus = d.refusCoupure(gestes: _gestes(m), role: role, valeur: valeur, nature: nature, existantes: col.toutes, idExclu: id);
    if (refus != null) return refus;
    enregistrerCoupuresAttente(m);
    final v = d.nombreOuZero(valeur).toInt();
    col.mettreAJour(id, {'valeur': v, 'nature': nature, 'libelle': libelle.trim().isEmpty ? '${d.naturesCoupure[nature]} de $v' : libelle.trim(), 'aConfirmer': false, 'source': 'Saisie par la clinique (Paramètres de caisse).'});
    m.journaliser('Modification d’une coupure', 'M8', 'Coupure de caisse', id, null, {'valeur': v, 'nature': nature});
    return null;
  }

  /// ARCHIVE une coupure (RG-14, annulable : [restaurerCoupure]). Jamais la dernière en service.
  static d.RefusSession? archiverCoupure(Magasin m, String id, {required String role}) {
    final col = m.collection(d.colCoupuresCaisse);
    final refus = d.refusArchivageCoupure(gestes: _gestes(m), role: role, existantes: col.toutes, id: id);
    if (refus != null) return refus;
    enregistrerCoupuresAttente(m);
    col.archiver(id);
    m.journaliser('Archivage d’une coupure', 'M8', 'Coupure de caisse', id, null, null);
    return null;
  }

  static d.RefusSession? restaurerCoupure(Magasin m, String id, {required String role}) {
    final refus = d.refusParametresCaisse(_gestes(m), role);
    if (refus != null) return refus;
    final col = m.collection(d.colCoupuresCaisse);
    final f = col.parId(id);
    if (f != null) {
      final doublon = d.refusCoupure(gestes: _gestes(m), role: role, valeur: f['valeur'], nature: '${f['nature']}', existantes: col.toutes, idExclu: id);
      if (doublon != null) return doublon;
    }
    col.restaurer(id);
    m.journaliser('Restauration d’une coupure', 'M8', 'Coupure de caisse', id, null, null);
    return null;
  }

  // ---------------------------------------------------------------------------------------------------------------------------------------------
  // LA REMISE EXCEPTIONNELLE
  // ---------------------------------------------------------------------------------------------------------------------------------------------

  /// Les utilisateurs actifs dont le rôle détient le geste « Autoriser une remise exceptionnelle » : ceux dont l'autorisation vaut (nom affiché, rôle).
  static List<({String nom, String role})> autorisateursRemise(Magasin m) {
    final g = _gestes(m);
    return [
      for (final u in m.collection('utilisateurs').actives)
        if (u['actif'] != false && '${u['role'] ?? ''}'.isNotEmpty && g.peut('${u['role']}', d.gesteCaisseAutoriserRemise)) (nom: '${u['nomComplet'] ?? u['identifiant'] ?? u['id']}', role: '${u['role']}')
    ];
  }

  /// Le contrôle d'une remise à l'ÉMISSION : refus nommé, ou `null`. [autorisePar] est le nom d'un autorisateur (voir [autorisateursRemise]).
  static d.RefusSession? controlerRemise(Magasin m, {required String role, required num brut, required num remises, required DateTime date, String autorisePar = ''}) {
    final auto = autorisePar.isEmpty ? null : autorisateursRemise(m).where((a) => a.nom == autorisePar).firstOrNull;
    return d.refusRemiseExceptionnelle(
        brut: brut, remises: remises, seuilPct: seuilRemise(m, date), role: role, gestes: _gestes(m), autorisePar: autorisePar, roleAutorisateur: auto?.role ?? '');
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
