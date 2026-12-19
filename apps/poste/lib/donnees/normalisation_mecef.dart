import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:sigh_domaine/sigh_domaine.dart' as d;

import 'magasin.dart';
import 'emecef_poste.dart';
import 'journal_fiscal_poste.dart';
import 'mecef_poste.dart';

/// Ce que la normalisation d'une vente a rendu : un numéro, un refus nommé (code, motif, geste) ou rien à faire.
class ResultatNormalisation {
  const ResultatNormalisation.ok(this.numero, {required this.annuler})
      : code = null,
        motif = null,
        geste = null,
        ignore = false;
  const ResultatNormalisation.refus(this.code, this.motif, this.geste,
      {required this.annuler})
      : numero = null,
        ignore = false;
  const ResultatNormalisation.ignoree()
      : numero = null,
        code = null,
        motif = null,
        geste = null,
        ignore = true,
        annuler = _rien;
  final String? numero;
  final String? code;
  final String? motif;
  final String? geste;
  final bool ignore;

  /// Restitue ce que la normalisation a écrit (la pièce revient en attente).
  final VoidCallback annuler;
  bool get ok => numero != null;
}

void _rien() {}

/// Les numéros déjà portés par une facture ou un avoir : un numéro de pièce ne se reprend jamais.
Set<String> numerosPris(Magasin m) => {
      for (final c in ['factures', 'avoirs'])
        for (final f in m.collection(c).toutes)
          if ('${f['numeroMecef'] ?? ''}'.isNotEmpty) '${f['numeroMecef']}'
    };

/// NORMALISER UNE VENTE (E2299, lot L3). La décision (refus nommés, montants entiers) est celle du domaine. L'ÉMISSION du numéro est celle de l'ADAPTATEUR du
/// mode en vigueur (`mecef.mode`) : tant qu'aucun adaptateur n'est configuré (boîtier ou e-MECeF, lot M3), le poste ne fabrique AUCUN numéro : la vente reste
/// EN ATTENTE de certification, avec le code, le motif et le geste du refus nommé `MECEF_NON_CONFIGURE`. L'encaissement reste acquis. Une vente déjà normalisée
/// ne se renormalise jamais ; un numéro déjà porté n'est jamais réécrit ; l'état `en_attente` est écrit AVANT l'émission ; un refus des montants écrit la pièce
/// `refusee` (identifiant stocké `rejete`) en nommant le code.
///
/// LA FACTURE ENTIÈRE EST NORMALISÉE (Direction, 06/12/2026) : la base est le total de la pièce, part de l'assureur comprise (hors part du personnel, question ouverte) ; une
/// pièce dont le patient ne doit rien (100 % assureur) se normalise aussi. La facture complémentaire d'une double assurance (rang 2) ne se normalise PAS : elle reçoit le
/// numéro et le code MECeF de sa facture n°1. Chaque étape (demande, validation, rejet, retransmission) s'écrit au JOURNAL FISCAL inaltérable.
///
/// UNE FACTURE DE LA CAISSE EST CELLE D'UN PATIENT (décision de la Direction de Baguidi du 16/11/2026, E3770) : elle se normalise SANS acheteur ni AIB — le
/// patient paie le total. Aucun acheteur n'est saisi ni lu, le barème de l'AIB n'est pas consulté, aucun refus d'acheteur n'est possible. L'ancienne règle (la
/// fenêtre « Facture normalisée » et le taux par défaut lu au barème, D1) a été portée puis corrigée par cette décision ; le moteur de l'acheteur reste au
/// domaine pour une vente à un tiers payeur, qu'aucune porte du poste n'émet aujourd'hui.
ResultatNormalisation normaliserVente(
  Magasin m,
  String factureId, {
  required DateTime maintenant,
  num tauxTvaCourant = 0,
  d.AdaptateurMecef? adaptateur,
}) {
  final col = m.collection('factures');
  final fac = col.parId(factureId);
  if (fac == null) {
    return ResultatNormalisation.refus(
        'FACTURE_INTROUVABLE',
        'La facture $factureId n’existe pas.',
        'Rouvrir la caisse et choisir une pièce du registre.',
        annuler: _rien);
  }
  // MECeF fermé (bascule P0-5 de Baguidi) : rien à normaliser, la pièce ne porte aucun champ fiscal.
  final mecefActif = d.fermeturesEnVigueur(m.collection('modulesActifs').toutes).mecefEnService;
  // FACTURE SIMPLE (choix du caissier à la vente, 02/12/2026) : jamais transmise à la DGI, elle ne se normalise pas (ni maintenant, ni à l'encaissement du solde).
  if (fac['factureSimple'] == true) return const ResultatNormalisation.ignoree();
  // LE BON DE PRISE EN CHARGE DU PERSONNEL n'est pas fiscalisé (Direction, 06/12/2026) : ni appel à l'appareil, ni journal fiscal, ni champ écrit.
  if (d.estBonPriseEnChargePersonnel(fac)) return const ResultatNormalisation.ignoree();
  // La facture complémentaire (rang 2) ne se normalise pas : rien à faire ici, elle porte le numéro et le code MECeF de sa facture n°1.
  if (mecefActif && d.estFactureComplementaireRang2(fac)) {
    final parente = col.parId(fac['factureParenteId']);
    if (parente != null) reporterMecefSurComplementaire(m, '${parente['id']}');
    return const ResultatNormalisation.ignoree();
  }
  // Une pièce qui a déjà connu une demande ou un refus se RETRANSMET (journal fiscal).
  final reprise = '${fac['codeRetour'] ?? ''}'.isNotEmpty || '${fac['uidMecef'] ?? ''}'.isNotEmpty || fac['statutMecef'] == 'rejete' || d.nombreOuZero(fac['retransmissions']) > 0;
  final typeDemande = reprise ? jfRetransmission : jfDemandeSignature;
  final numeroPiece = '${fac['numero'] ?? fac['id']}';
  final prep = d.preparerNormalisation(fac,
      modeDesactive: !mecefActif,
      tauxTvaCourant: tauxTvaCourant,
      facturePatient: true);
  if (prep.ignore) return const ResultatNormalisation.ignoree();
  final annulations = <VoidCallback>[];
  void undo() {
    for (final u in annulations.reversed) {
      u();
    }
  }

  if (!prep.ok) {
    final r = prep.refus!;
    // Un refus des MONTANTS écrit la pièce refusée en nommant le code ; les autres refus (pro-forma, règlement absent, déjà normalisée, prix à valoriser)
    // n'écrivent rien.
    const deMontants = {
      'AUCUNE_LIGNE',
      'QUANTITE_INVALIDE',
      'PRIX_DECIMAL',
      'MONTANT_DECIMAL',
      'REMISE_INVALIDE',
      'TOTAL_INCOHERENT',
      'AIB_TAUX_INVALIDE'
    };
    if (deMontants.contains(r.code)) {
      // Facture patient (E3770) : aucun acheteur ni taux n'est porté, la retransmission se fera sous la même règle.
      annulations.add(col.mettreAJour(factureId, {
        'statutMecef': 'rejete',
        'codeRetour': r.code,
        'motifRefusMecef': r.motif,
      }));
      m.journaliser('Normalisation refusée', 'MECEF', 'facture',
          '${fac['numero']}', {'statutMecef': fac['statutMecef']}, {'code': r.code});
      journaliserEvenementFiscal(m, type: jfRejet, facture: numeroPiece, resultat: 'refusée avant envoi : ${r.code}', detail: r.motif, maintenant: maintenant);
    }
    return ResultatNormalisation.refus(r.code, r.motif, r.geste, annuler: undo);
  }
  // Ce que la pièce portait encore d'un acheteur ou d'un taux (pièce encaissée avant la décision du 16/11/2026) : retiré, et dit au journal (RG-12).
  final ancienAcheteur = {
    for (final k in ['ifuClient', 'acheteurNom', 'aibTaux', 'aibSituation'])
      if ('${fac[k] ?? ''}'.isNotEmpty && !(k == 'aibTaux' && '${fac[k]}' == '${d.mecefAibFacturePatient}')) k: fac[k]
  };
  final bascule = {...d.champsFacturePatientSansAib};
  // L'état est écrit AVANT l'émission (un redémarrage reprend au bon endroit).
  annulations.add(col.mettreAJour(factureId,
      {'statutMecef': 'en_attente', 'codeRetour': null, 'motifRefusMecef': null, ...bascule}));
  final porte = '${fac['numeroMecef'] ?? ''}';
  if (porte.isEmpty) {
    // MODE e-MECeF (02/12/2026) : configuration incomplète, le refus nomme ce qui manque ; complète, la pièce reste « en attente » le temps de la TRANSMISSION à l'API de la DGI
    // (deux temps, asynchrone) qui la normalise en arrière-plan ; en échec elle reste en attente avec son motif et se retransmet.
    if (adaptateur == null && modeMecefDuPoste(m, maintenant) == 'emecef') {
      final config = configEmecefDuPoste(m, maintenant);
      final refusConfig = config.refus;
      final d.RefusMecef refus = refusConfig ??
          const d.RefusMecef('MECEF_TRANSMISSION_EN_COURS', 'Transmission à la DGI en cours : la facture est normalisée dès la confirmation de l’API e-MECeF.',
              'Rien à faire ; en cas d’échec la vente reste en attente et se retransmet (« Retransmettre »).');
      annulations.add(col.mettreAJour(factureId, {...d.champsEnAttenteCertification(refus, 'emecef'), 'aibMontant': prep.montants!.aib}));
      m.journaliser('Normalisation en attente (e-MECeF)', 'MECEF', 'facture', '${fac['numero']}', {'statutMecef': fac['statutMecef']}, {'statutMecef': 'en_attente', 'code': refus.code, 'mode': 'emecef'});
      if (refusConfig == null) {
        unawaited(transmettreEmecef(m, factureId, maintenant: maintenant, retransmission: reprise));
      } else {
        journaliserEvenementFiscal(m, type: typeDemande, facture: numeroPiece, resultat: 'non aboutie : ${refus.code}', detail: refus.motif, jeton: config.jeton, maintenant: maintenant);
      }
      return ResultatNormalisation.refus(refus.code, refus.motif, refus.geste, annuler: undo);
    }
    // Aucun numéro à poser sans l'appareil : l'adaptateur configuré émettra (asynchrone, lot M3) ; sinon la vente RESTE en attente de certification.
    final ad = adaptateur ?? adaptateurDuPoste(m, maintenant);
    if (ad.configure) {
      throw StateError('Adaptateur MECeF configuré : l’émission est asynchrone (lot M3), normaliserVente doit le devenir.');
    }
    final refus = ad.refus!;
    // Le MODÈLE du boîtier (réglage de clinique) est porté là où le mode l'est : sur la pièce et au journal MECeF (mode boîtier seulement).
    final modele = ad is d.AdaptateurNonConfigure ? ad.modeleBoitier : null;
    final appareil = d.champsAppareilMecef(ad.mode, modele);
    annulations.add(col.mettreAJour(factureId, {...d.champsEnAttenteCertification(refus, ad.mode), ...appareil, 'aibMontant': prep.montants!.aib}));
    m.journaliser('Normalisation en attente (adaptateur non configuré)', 'MECEF', 'facture', '${fac['numero']}',
        {'statutMecef': fac['statutMecef'], ...ancienAcheteur},
        {'statutMecef': 'en_attente', 'code': refus.code, 'mode': ad.mode, if (appareil.isNotEmpty) 'boitier': modele, 'aib': _aibJournal(ancienAcheteur)});
    journaliserEvenementFiscal(m,
        type: typeDemande, facture: numeroPiece, resultat: 'en attente : ${refus.code}', detail: '${refus.motif} Base : ${prep.montants!.base} FCFA (facture entière).', maintenant: maintenant);
    return ResultatNormalisation.refus(refus.code, refus.motif, refus.geste, annuler: undo);
  }
  // Un numéro déjà porté (pièce ancienne, ou réponse réconciliée) n'est JAMAIS réécrit : on ne rappelle pas l'appareil.
  annulations.add(col.mettreAJour(factureId, {
    'statutMecef': 'valide',
    'numeroMecef': porte,
    'codeRetour': 'OK-200',
    'dateTransmission': maintenant.toIso8601String(),
    'aibMontant': prep.montants!.aib,
    'baseMecef': prep.montants!.base,
    'normalisePar': m.utilisateur,
  }));
  journaliserEvenementFiscal(m,
      type: jfValidationDgi, facture: numeroPiece, codeMecef: '${fac['codeMecefDgi'] ?? porte}', nim: '${fac['nimMecef'] ?? ''}', resultat: 'numéro déjà porté par la pièce',
      detail: 'Aucun appel à l’appareil : le numéro porté n’est jamais réécrit${fac['mecefSimule'] == true ? ' (exemple de démonstration, numéro non fiscal)' : ''}.', maintenant: maintenant);
  reporterMecefSurComplementaire(m, factureId);
  m.journaliser('Normalisation', 'MECEF', 'facture', '${fac['numero']}',
      {'statutMecef': 'en_attente'}, {'statutMecef': 'valide', 'numero': porte, 'aib': _aibJournal(ancienAcheteur)});
  return ResultatNormalisation.ok(porte, annuler: undo);
}

/// La mention de l'AIB au journal MECeF : la facture d'un patient n'en porte pas ; une pièce qui portait encore un acheteur ou un taux le dit.
String _aibJournal(Map<String, Object?> ancien) => ancien.isEmpty
    ? 'aucun — facture patient, normalisée sans acheteur ni AIB'
    : 'aucun — facture patient, normalisée sans acheteur ni AIB (retiré : ${ancien.entries.map((e) => '${e.key} ${e.value}').join(', ')})';

/// Code du refus quand la pièce n'est pas une facture pro-forma à normaliser (déjà normalisée, devis, bon du personnel, facture simple).
const String codePasProFormaANormaliser = 'PAS_PRO_FORMA_A_NORMALISER';

/// La pièce de [f] peut-elle recevoir la commande « Normaliser » ? Oui pour une facture émise PRO-FORMA (règle du 10/12/2026), quand le MECeF est en service : ni devis, ni bon
/// du personnel, ni facture simple (jamais transmise), ni pièce déjà normalisée. Sinon la commande est ABSENTE (la mention pro-forma dit déjà pourquoi).
bool commandeNormaliserPossible(Fiche f, {required bool mecefEnService}) =>
    mecefEnService &&
    f['factureSimple'] != true &&
    // La facture complémentaire (rang 2) ne se normalise jamais : elle reçoit le numéro et le code MECeF de sa facture n°1.
    !d.estFactureComplementaireRang2(f) &&
    d.natureFactureImprimee(f, mecefEnService: true) == d.NatureFactureImprimee.proFormaNonNormalisee;

/// « NORMALISER » UNE FACTURE PRO-FORMA (décision de l'utilisateur, 10/12/2026) : la pièce part au MECeF par la RETRANSMISSION EXISTANTE ([normaliserVente], mêmes refus nommés,
/// même geste réservé `mecef_retransmettre`) ; une fois certifiée, sa réimpression est la facture normalisée, SOUS LE MÊME NUMÉRO (la série `FN-` ne change jamais). Une pièce émise
/// pendant que le module était fermé (aucun état fiscal) part comme une première transmission. Aucun délai n'est supposé (aucun délai de la DGI n'est documenté). Chaque demande,
/// aboutie ou refusée, est écrite au journal (RG-12) ; la normalisation elle-même l'est aussi au journal fiscal par [normaliserVente].
ResultatNormalisation normaliserFactureProForma(
  Magasin m,
  String factureId, {
  required String role,
  required d.DroitsGestes gestes,
  required DateTime maintenant,
  d.AdaptateurMecef? adaptateur,
}) {
  final col = m.collection('factures');
  final f = col.parId(factureId);
  final numero = '${f?['numero'] ?? factureId}';
  ResultatNormalisation refuser(String code, String motif, String geste) {
    m.journaliser('Normaliser une facture pro-forma', 'MECEF', 'facture', numero, null, {'resultat': 'refusée', 'code': code});
    return ResultatNormalisation.refus(code, motif, geste, annuler: _rien);
  }

  if (f == null) return refuser('FACTURE_INTROUVABLE', 'La facture $factureId n’existe pas.', 'Rouvrir le registre des factures et choisir une pièce.');
  final enService = d.fermeturesEnVigueur(m.collection('modulesActifs').toutes).mecefEnService;
  if (!enService) {
    return refuser(d.mecefCodeNonConfigure, 'Le module MECeF n’est pas en service : la facture reste une pro-forma.', 'Ouvrir le module MECeF (« Activité des modules »), puis normaliser.');
  }
  if (!commandeNormaliserPossible(f, mecefEnService: true)) {
    return refuser(codePasProFormaANormaliser, 'La pièce $numero n’est pas une facture pro-forma à normaliser (déjà normalisée, devis, bon du personnel, facture simple ou facture complémentaire).',
        'Aucune action : imprimer la pièce telle qu’elle est.');
  }
  final sansEtat = '${f['statutMecef'] ?? ''}'.isEmpty;
  final refus = d.refusRetransmission(sansEtat ? {...f, 'statutMecef': 'en_attente'} : f, role, gestes: gestes);
  if (refus != null) return refuser(refus.code, refus.motif, refus.geste);
  final annulations = <VoidCallback>[];
  if (!sansEtat && f['statutMecef'] != 'en_attente') {
    annulations.add(col.mettreAJour(factureId, {'retransmissions': d.nombreOuZero(f['retransmissions']).toInt() + 1}));
  }
  final r = normaliserVente(m, factureId, maintenant: maintenant, adaptateur: adaptateur);
  m.journaliser('Normaliser une facture pro-forma', 'MECEF', 'facture', numero, {'statutMecef': f['statutMecef']},
      {'resultat': r.ok ? 'normalisée' : (r.ignore ? 'sans objet' : 'non aboutie'), if (r.ok) 'numeroMecef': r.numero, if (!r.ok && !r.ignore) 'code': r.code});
  if (r.ok) {
    return ResultatNormalisation.ok(r.numero, annuler: () {
      r.annuler();
      for (final u in annulations.reversed) {
        u();
      }
    });
  }
  // Une transmission non aboutie ne compte pas comme retransmission (comme au registre MECeF) ; l'état écrit par la normalisation (en attente, refusée) reste.
  if (r.code != 'MECEF_TRANSMISSION_EN_COURS') {
    for (final u in annulations.reversed) {
      u();
    }
  }
  return r;
}
