/// ENCAISSEMENT — cœur arithmétique de `PR.encaisser` et de `ecrireEncaissement` (prototype_html/assets/js/parcours.js).
///
/// Porté ICI : quelles lignes un versement règle, l'état de la facture après versement (reliquat, solde, base MECeF),
/// et l'écriture comptable équilibrée (RG-10). Hors de ce fichier, dans l'orchestration du poste : le déblocage du
/// laboratoire, de l'imagerie et des tâches d'aval, la journalisation (RG-12), l'insertion en base.
///
/// Les vecteurs (`test/vecteurs/encaissement.json`) sont des SÉQUENCES de versements engendrées par la maquette.
///
/// Corrigés dans la maquette PUIS portés (docs/architecture/ECARTS-MAQUETTE.md, E1 et E3, décision du 30/10/2026) :
///   · la part assureur n'est constatée (411 / 706) qu'au PREMIER versement d'une facture ;
///   · le numéro de pièce est une série annuelle : millésime de la date, rang suivant, repris par les versements suivants.
/// Corrigé dans la maquette PUIS porté (E2, décision du 31/10/2026) : une pièce SANS lignes refuse un versement supérieur au dû, en nommant le défaut.
library;

import '../format/format_fr.dart';
import '../format/js.dart';
import '../mecef/montants.dart';
import '../mecef/etats.dart' show porteBlocFiscal;
import '../tarifs/tarifs.dart' show tarJourDe;
import 'valorisation.dart' show codeFactureEnAttenteDePrix, codePrixAValoriser, codePrixAssureADefinir, codeLigneSansMontant, ligneAValoriser, motifFactureEnAttenteDePrix, motifLigneSansMontant;
import '../numerotation/numerotation.dart';
import '../comptabilite/cpa_syscohada.dart' show CpaComptesSyscohada, cpaComptesTresorerieEnVigueur, cpaCompteTresorerieExplicite, cpaLignesCautionSortie, cpaReglageEnVigueur;
import 'remises.dart' show champLibelleRemiseConventionnelle, champRemiseConventionnelle, cleComptaRemisesTraitement, remisesTraitementCompte, traitementRemisesDe;

/// Le compte de caisse par défaut : « Caisse siège social » (571100), compte VALIDÉ par le comptable le 07/12/2026 (graine ; le compte du mode « espèces » se règle aux Paramètres).
const compteCaisse = '571100';

/// Le compte de la part assurée AVANT le référentiel SYSCOHADA du 07/12/2026 (qui en fait le compte des PATIENTS) : lu seulement pour reconnaître une créance d'assureur
/// déjà constatée par une écriture ancienne. Une créance nouvelle va au compte de la compagnie EN VIGUEUR ([CpaComptesSyscohada.creanceCompagnie]), marquée `creanceAssureur`.
const compteClientsAssurance = '411110';
const comptePrestations = '706000';

class ResultatEncaissement {
  const ResultatEncaissement(
      {required this.facture,
      required this.deja,
      required this.lignesReglees,
      required this.montantRegle,
      required this.restantDu,
      required this.ecritures,
      this.refus,
      this.refusCode,
      this.lignesRefusees = const []});

  /// La facture APRÈS versement (copie ; l'entrée n'est jamais modifiée).
  final Map<String, Object?> facture;

  /// La facture était déjà soldée : rien ne bouge.
  final bool deja;
  final List<String> lignesReglees;
  final double? montantRegle;
  final double? restantDu;
  final List<Map<String, Object?>> ecritures;

  /// Versement REFUSÉ (E2) : le motif nomme le défaut, rien n'est écrit ; `facture` est inchangée.
  final String? refus;

  /// Le code nommé du refus de la fenêtre « Facture normalisée » (`IFU_INVALIDE`, `NOM_ACHETEUR_ABSENT`, `AIB_TAUX_INVALIDE`) ; [codeFactureEnAttenteDePrix] quand une ligne
  /// de la facture attend son prix et que le réglage « encaisser le reste » est fermé (le défaut) ; [codePrixAValoriser] / [codePrixAssureADefinir] quand, réglage ouvert, TOUTES
  /// les lignes visées attendent leur prix ; sinon null.
  final String? refusCode;

  /// Les lignes qui attendent leur prix : celles que ce versement N'A PAS encaissées (réglage ouvert : les autres lignes s'encaissent), ou TOUTES celles de la facture quand le
  /// défaut refuse la pièce entière : `{id, designation, code, motif}`.
  final List<Map<String, Object?>> lignesRefusees;
}

bool _vrai(Object? v) => v != null && v != '' && v != 0 && v != false;

double _n(Object? v) => nombreOuZero(v);

/// `PR.encaisser(factureId, {lignes | montant, mode})`. `aujourdhui` : `YYYY-MM-DD` de l'écriture ; `maintenant` : ISO.
///
/// [encaisserResteSansPrix] : le réglage de clinique `caisse.encaisserResteLigneSansPrix` (Non par défaut, complément du 16/11/2026, §7), lu par l'appelant. Fermé, RIEN de la
/// facture ne s'encaisse tant qu'une de ses lignes attend son prix : refus nommé [codeFactureEnAttenteDePrix], qui nomme les lignes en attente, rien n'est écrit. Ouvert, l'encaissement
/// ligne par ligne de la v21 s'applique (la ligne sans prix est refusée nommément, les autres passent).
///
/// [mecefActif] : l'état du module MECEF, lu par l'appelant dans les fermetures en vigueur et passé en paramètre (PRD Baguidi, P0-5). Module fermé,
/// le versement ne pose NI `statutMecef` NI `baseMecef` : une pièce émise pendant que MECeF était ouvert GARDE les champs qu'elle porte (ils ne sont
/// ni réécrits ni retirés), une pièce émise module fermé n'en reçoit aucun.
ResultatEncaissement encaisser(
  Map<String, Object?> facture, {
  List<String>? lignes,
  num? montant,
  String? mode,
  required String aujourdhui,
  required String maintenant,
  String utilisateur = '',
  bool mecefActif = true,
  List<Map<String, Object?>> ecritures = const [],
  Map<String, Object?>? acheteur,
  int? aibParDefaut,
  int? longueurIfu,
  bool encaisserResteSansPrix = false,
  String? compteCreanceCompagnie,
  Object? comptesParMode,
}) {
  if (facture['statutPaiement'] == 'soldee') {
    return ResultatEncaissement(
        facture: facture,
        deja: true,
        lignesReglees: const [],
        montantRegle: null,
        restantDu: null,
        ecritures: const []);
  }
  final jourPiece = tarJourDe(facture['date'], aujourdhui);
  // LIGNE SANS PRIX (complément du 16/11/2026, §7) : par DÉFAUT, une seule ligne en attente de prix suspend TOUTE la facture — la pièce n'est encaissée qu'entière, au prix lu à sa date.
  // Rien n'est écrit ; le refus nomme chaque ligne en attente et ce qui la débloque.
  if (!encaisserResteSansPrix) {
    final attente = [
      for (final l in (facture['lignes'] as List? ?? const []))
        if (l is Map && l['statutPaiement'] != 'paye' && ligneAValoriser(l.cast<String, Object?>())) l.cast<String, Object?>()
    ];
    if (attente.isNotEmpty) {
      final dues = [
        for (final l in (facture['lignes'] as List? ?? const []))
          if (l is Map && l['statutPaiement'] != 'paye') l.cast<String, Object?>()
      ];
      return ResultatEncaissement(
          facture: facture,
          deja: false,
          lignesReglees: const [],
          montantRegle: 0,
          restantDu: dues.fold<double>(0, (n, l) => n + _n(l['partPatient'])),
          ecritures: const [],
          refus: '$codeFactureEnAttenteDePrix : ${motifFactureEnAttenteDePrix(facture, attente, jourPiece: jourPiece)}',
          refusCode: codeFactureEnAttenteDePrix,
          lignesRefusees: [
            for (final l in attente)
              {'id': l['id'], 'designation': l['designation'], 'code': codeLigneSansMontant(l), 'motif': motifLigneSansMontant(l, jourPiece: jourPiece)}
          ]);
    }
  }
  // La fenêtre « Facture normalisée » (IFU de l'acheteur, nom, AIB) se contrôle AVANT toute écriture : un refus nommé n'écrit rien (E2299).
  // MECeF fermé (bascule P0-5) : la fenêtre n'existe pas, aucun acheteur n'est contrôlé ni porté.
  AcheteurMecef? acheteurSaisi;
  if (acheteur != null && mecefActif) {
    final v = validerAcheteurMecef(
        ifu: acheteur['ifu'],
        nom: acheteur['nom'],
        aibTaux: acheteur['aibTaux'],
        aibSituation: acheteur['aibSituation'],
        aibParDefaut: aibParDefaut,
        longueurIfu: longueurIfu);
    if (v.refus != null) {
      final lignesDues = ((facture['lignes'] ?? const []) as List)
          .map((l) => (l as Map).cast<String, Object?>())
          .where((l) => l['statutPaiement'] != 'paye');
      return ResultatEncaissement(
          facture: facture,
          deja: false,
          lignesReglees: const [],
          montantRegle: 0,
          restantDu: lignesDues.fold<double>(0, (n, l) => n + _n(l['partPatient'])),
          ecritures: const [],
          refus: '${v.refus!.code} : ${v.refus!.motif} ${v.refus!.geste}',
          refusCode: v.refus!.code);
    }
    acheteurSaisi = v.acheteur;
  }
  final toutes = ((facture['lignes'] ?? const []) as List)
      .map((l) => (l as Map).cast<String, Object?>())
      .toList();
  final duTotal = facture['partPatient'] != null
      ? _n(facture['partPatient'])
      : _n(facture['montantTTC']);

  final reglees = <Map<String, Object?>>[];
  // Une ligne « prix à valoriser » n'a pas de montant : elle ne s'encaisse JAMAIS (ni pour 0, ni au jugé). Réglage « encaisser le reste » ouvert (sinon on n'arrive pas ici avec
  // une ligne en attente), elle est refusée nommément et n'empêche pas les autres.
  final refusees = <Map<String, Object?>>[];
  // La cause est NOMMÉE ligne par ligne : prix d'achat à valoriser, ou prix ASSURÉ à définir (AJ, 16/11/2026 : jamais facturée au prix non assuré).
  void refuser(Map<String, Object?> l) =>
      refusees.add({'id': l['id'], 'designation': l['designation'], 'code': codeLigneSansMontant(l), 'motif': motifLigneSansMontant(l, jourPiece: jourPiece)});
  String codeRefus() => refusees.every((r) => r['code'] == codePrixAssureADefinir) ? codePrixAssureADefinir : codePrixAValoriser;
  ResultatEncaissement refusPrix() => ResultatEncaissement(
          facture: facture,
          deja: false,
          lignesReglees: const [],
          montantRegle: 0,
          restantDu: toutes.where((l) => l['statutPaiement'] != 'paye').fold<double>(0, (n, l) => n + _n(l['partPatient'])),
          ecritures: const [],
          refus: '${codeRefus()} : ${refusees.map((r) => r['motif']).join(' ')}',
          refusCode: codeRefus(),
          lignesRefusees: refusees);
  var paye = 0.0;
  if (lignes != null && lignes.isNotEmpty) {
    final vises = lignes.toSet();
    for (final l in toutes) {
      if (l['statutPaiement'] == 'paye' || !vises.contains(l['id'])) continue;
      if (ligneAValoriser(l)) {
        refuser(l);
        continue;
      }
      reglees.add(l);
      paye += _n(l['partPatient']);
    }
    if (reglees.isEmpty && refusees.isNotEmpty) return refusPrix();
  } else if (toutes.isNotEmpty) {
    // Allocation d'un montant global : les lignes dues, dans l'ordre, tant que la somme versée les couvre ENTIÈREMENT.
    var reste = montant != null ? montant.toDouble() : duTotal;
    for (final l in toutes) {
      if (l['statutPaiement'] == 'paye') continue;
      if (ligneAValoriser(l)) {
        refuser(l);
        continue;
      }
      final part = _n(l['partPatient']);
      if (part <= reste) {
        reglees.add(l);
        reste -= part;
        paye += part;
      }
    }
    // Il ne restait que des lignes « prix à valoriser » : rien à encaisser, refus nommé (rien n'est écrit).
    if (reglees.isEmpty && refusees.isNotEmpty && !toutes.any((l) => l['statutPaiement'] != 'paye' && !ligneAValoriser(l))) return refusPrix();
  } else {
    // Pièce antérieure au modèle par lignes : on conserve le comportement par montant, mais JAMAIS au-delà du dû (E2, corrigé le 31/10/2026).
    final restantPiece = (duTotal - _n(facture['montantPaye'])) > 0
        ? duTotal - _n(facture['montantPaye'])
        : 0.0;
    final voulu = montant != null ? montant.toDouble() : restantPiece;
    if (!(voulu >= 0) || voulu > restantPiece) {
      final ref = _vrai(facture['numero']) ? facture['numero'] : facture['id'];
      return ResultatEncaissement(
          facture: facture,
          deja: false,
          lignesReglees: const [],
          montantRegle: 0,
          restantDu: restantPiece,
          ecritures: const [],
          refus:
              'Versement de ${money(voulu)} refusé : la pièce $ref ne porte aucune ligne et ne doit plus que ${money(restantPiece)}. '
              'Un versement ne dépasse jamais le dû.');
    }
    paye = voulu;
  }

  final lignesMaj = toutes.map((l) {
    if (!reglees.any((r) => identical(r, l))) return l;
    return {
      ...l,
      'statutPaiement': 'paye',
      'montantRegle': l['partPatient'],
      'payeLe': maintenant,
      'payePar': utilisateur
    };
  }).toList();
  final totalPaye = _n(facture['montantPaye']) + paye;
  final restantDu = lignesMaj.isNotEmpty
      ? lignesMaj
          .where((l) => l['statutPaiement'] != 'paye')
          .fold(0.0, (n, l) => n + _n(l['partPatient']))
      : (duTotal - totalPaye) > 0
          ? duTotal - totalPaye
          : 0.0;
  // Une ligne qui attend son prix laisse la pièce OUVERTE : jamais « soldée » (ni normalisée) avec une prestation qui n'a pas encore de montant.
  final enAttenteDePrix = lignesMaj.where((l) => l['statutPaiement'] != 'paye' && ligneAValoriser(l)).length;
  final solde = restantDu <= 0 && enAttenteDePrix == 0;
  // LA BASE MECeF EST LA FACTURE ENTIÈRE (Direction, 06/12/2026) : le total de la pièce, part de l'assureur comprise, hors part du personnel ([baseMecefDePiece]). Elle ne
  // suit plus ce qui est encaissé. Une ligne que la fonction des montants refuse (prix décimal d'une pièce ancienne) ne bloque pas l'encaissement : c'est la NORMALISATION
  // qui refuse en nommant la ligne. La facture complémentaire d'une double assurance (rang 2) n'a pas de base : elle ne se normalise pas.
  final rang2 = _n(facture['rangAssurance']) == 2;
  final baseMecef = rang2 ? 0.0 : baseMecefDePiece({...facture, 'lignes': lignesMaj}).toDouble();
  final modeRetenu = _vrai(mode) ? mode! : 'especes';

  final apres = <String, Object?>{
    ...facture,
    'lignes': lignesMaj,
    'montantPaye': totalPaye,
    'reliquat': restantDu,
    if (enAttenteDePrix > 0 || facture.containsKey('lignesAValoriser')) 'lignesAValoriser': enAttenteDePrix,
    'modePaiement': modeRetenu,
    'statutPaiement':
        solde ? 'soldee' : (totalPaye > 0 ? 'partielle' : 'impayee'),
    // TOUTE VENTE EST NORMALISÉE (Direction, 07/11/2026) : un encaissement ne dit jamais « normalisée » de lui-même. La pièce attend sa
    // normalisation (geste du registre fiscal, appareil de la caisse) : l'état « normalisée » n'existe qu'avec un numéro rendu par l'appareil.
    // MECeF fermé (bascule P0-5) : ni `statutMecef` ni `baseMecef` ni acheteur ne sont posés.
    // Une facture complémentaire (rang 2) reste hors registre fiscal : son statut n'est pas touché.
    // Une pièce DÉJÀ normalisée (facture à crédit, normalisée dès l'émission : 06/12/2026) garde son état fiscal : un encaissement ne le touche jamais.
    if (mecefActif && !rang2 && !porteBlocFiscal(facture)) 'statutMecef': 'en_attente',
    // Le point fiscal : la facture ENTIÈRE est normalisée (part patient et part assureur ; ni la part du personnel, ni les remises).
    if (mecefActif && !porteBlocFiscal(facture)) 'baseMecef': baseMecef,
    if (mecefActif && acheteurSaisi != null) ...{
      'ifuClient': acheteurSaisi.ifu,
      'acheteurNom': acheteurSaisi.nom,
      'aibTaux': acheteurSaisi.aibTaux,
      if (acheteurSaisi.aibSituation != null) 'aibSituation': acheteurSaisi.aibSituation,
      if (acheteurSaisi.aibRepli) 'aibRepli': true,
    },
    'dernierReglement': {
      'date': maintenant,
      'montant': paye,
      'mode': modeRetenu,
      'lignes': reglees.map((l) => l['id']).toList(),
      'encaissePar': utilisateur
    },
  };

  // LE COMPTE DE TRÉSORERIE DU MODE (référentiel SYSCOHADA, 07/12/2026) : la ligne EXPRESSE du mode dans la correspondance en vigueur ([comptesParMode]) ; sans ligne
  // propre, la caisse, comme avant.
  final tresorerie = cpaCompteTresorerieExplicite(comptesParMode ?? cpaComptesTresorerieEnVigueur(), modeRetenu);
  final posees = paye > 0
      ? ecritureEncaissementSur(apres, paye.toDouble(), aujourdhui, ecritures, compteTresorerie: tresorerie, compteCreanceCompagnie: compteCreanceCompagnie)
      : <Map<String, Object?>>[];
  return ResultatEncaissement(
    facture: apres,
    deja: false,
    lignesReglees: [for (final l in reglees) '${l['id']}'],
    montantRegle: paye,
    restantDu: restantDu,
    ecritures: posees,
    lignesRefusees: refusees,
  );
}

/// La créance sur l'assureur est-elle déjà constatée pour cette facture : une écriture non archivée marquée `creanceAssureur`, ou portée au compte de la compagnie
/// ([compteCompagnie], en vigueur si absent), ou à l'ancien compte de la part assurée ([compteClientsAssurance], écritures d'avant le 07/12/2026) ?
bool creanceAssureurConstatee(Map<String, Object?> facture, List<Map<String, Object?>> ecritures, {String? compteCompagnie}) {
  final compagnie = compteCompagnie ?? CpaComptesSyscohada.enVigueur().creanceCompagnie;
  return ecritures.any((e) =>
      e['pieceId'] == facture['id'] &&
      e['statut'] != 'archive' &&
      (e['creanceAssureur'] == true || e['compte'] == compagnie || e['compte'] == compteClientsAssurance));
}

/// Numéro de pièce de caisse : celui de la première écriture de la facture, sinon `CAI-AAAA-NNNNN` (rang suivant de l'année).
String numeroPieceCaisse(Map<String, Object?> facture, String date,
    List<Map<String, Object?>> ecritures) {
  for (final e in ecritures) {
    if (e['pieceId'] == facture['id'] &&
        e['journal'] == 'CAI' &&
        _vrai(e['numero'])) return '${e['numero']}';
  }
  return numeroSuivant('caisse.pieces', date: date, existants: ecritures);
}

/// Écriture d'encaissement : débit 571 de la part réglée, débit 411 de la part assureur (au premier versement seulement),
/// crédit 706 du total. Contrôlée ÉQUILIBRÉE avant d'exister (RG-10) : un déséquilibre rend une liste vide. Brouillon.
List<Map<String, Object?>> ecritureEncaissement(
        Map<String, Object?> facture, double montantRegle, String aujourdhui,
        [List<Map<String, Object?>> ecritures = const []]) =>
    ecritureEncaissementSur(facture, montantRegle, aujourdhui, ecritures);

/// L'écriture d'un versement sur le compte de TRÉSORERIE [compteTresorerie] (le compte du TYPE de versement choisi : caisse 571, banque, Mobile Money…). Sans compte, la
/// caisse (571000) : le comportement d'avant les versements. Même contrôle d'équilibre (RG-10), même brouillon.
///
/// RÉFÉRENTIEL SYSCOHADA (07/12/2026, à valider par le comptable) : la part assurée est débitée au compte de la COMPAGNIE ([compteCreanceCompagnie], en vigueur si absent ;
/// 411120 par défaut), marquée `creanceAssureur`. La facture de RÉGULARISATION née d'un rejet reporté sur le patient (`creanceTransferee`) n'est pas une vente : son
/// encaissement solde la créance du PATIENT ([compteCreancePatient], 411110 par défaut) au lieu de créditer le produit.
List<Map<String, Object?>> ecritureEncaissementSur(
    Map<String, Object?> facture, double montantRegle, String aujourdhui, List<Map<String, Object?>> ecritures,
    {String? compteTresorerie, String? complementLibelle, String? compteCreanceCompagnie, String? compteCreancePatient, bool caution = false}) {
  final referentiel = CpaComptesSyscohada.enVigueur();
  final compagnie = compteCreanceCompagnie ?? referentiel.creanceCompagnie;
  final transferee = facture['creanceTransferee'] == true;
  // L'EN-TÊTE d'une facture porte `partAssurance` ; `partAssureur` n'existe que sur les LIGNES (E2260) : lire ce dernier sur l'en-tête donnait zéro,
  // et la créance de l'assureur (débit 411, crédit 706) n'entrait jamais au journal.
  final partAssureur = transferee || creanceAssureurConstatee(facture, ecritures, compteCompagnie: compagnie)
      ? 0.0
      : _n(facture['partAssurance'] ?? facture['partAssureur']);
  final total = montantRegle + partAssureur;
  if (total <= 0) return const [];

  final ref = '${_vrai(facture['numero']) ? facture['numero'] : facture['id']}';
  final numero = numeroPieceCaisse(facture, aujourdhui, ecritures);
  final base = <String, Object?>{
    'numero': numero,
    'date': aujourdhui,
    'journal': 'CAI',
    'journalLibelle': 'Journal de caisse-dépenses',
    'libelle': 'Encaissement facture $ref — ${facture['patient'] ?? ''}${complementLibelle == null || complementLibelle.isEmpty ? '' : ' — $complementLibelle'}',
    'pieceId': facture['id'],
    'pieceNumero': facture['numero'],
    'origine': 'Automatique — Caisse',
    'statut': 'brouillon',
  };
  final l = <Map<String, Object?>>[];
  // LA CAUTION IMPUTÉE À LA SORTIE (arbitrage de clôture, 07/12/2026) : 4191 au débit, en déduction de la créance du patient (411110), qui est constatée sur la part réglée par
  // la caution ; le produit de cette part est porté par ces lignes ([cpaLignesCautionSortie]), le reste de l'écriture est inchangé.
  final parCaution = caution && montantRegle > 0 && !transferee;
  if (parCaution) l.addAll(cpaLignesCautionSortie(montantRegle, comptePrestations: comptePrestations, base: base, comptes: referentiel));
  if (montantRegle > 0 && !parCaution)
    l.add({
      ...base,
      'compte': (compteTresorerie == null || compteTresorerie.isEmpty) ? compteCaisse : compteTresorerie,
      'debit': montantRegle,
      'credit': 0.0
    });
  if (partAssureur > 0) {
    l.add({
      ...base,
      'compte': compagnie,
      'creanceAssureur': true,
      'debit': partAssureur,
      'credit': 0.0,
      'libelle':
          '${base['libelle']} — part ${_vrai(facture['assureur']) ? facture['assureur'] : 'assureur'}'
    });
  }
  if (transferee) {
    l.add({...base, 'compte': compteCreancePatient ?? referentiel.creancePatient, 'creancePatient': true, 'debit': 0.0, 'credit': total});
  } else {
    final produit = parCaution ? total - montantRegle : total;
    if (produit > 0) l.add({...base, 'compte': comptePrestations, 'debit': 0.0, 'credit': produit});
    // LA REMISE ACCORDÉE (Direction, 08/12/2026 ; compte et traitement à valider par le comptable) : au PREMIER encaissement de la pièce, débit du compte des rabais, remises et
    // ristournes accordés et crédit du 706 pour le montant de la remise (le 706 porte alors le brut). En « déduction du 706 », rien de plus : le 706 porte le net. Équilibrée.
    // LA REMISE CONVENTIONNELLE (VD-03, Direction, 08/12/2026) : comprise dans `montantRemises`, donc au même compte, mais en une paire de lignes À PART, libellée « remise
    // conventionnelle » (adopté par la Direction, à contresigner par le comptable) : le comptable la distingue de la remise accordée au guichet.
    final total709 = _n(facture['montantRemises']);
    final conv = _n(facture[champRemiseConventionnelle]) > total709 ? total709 : _n(facture[champRemiseConventionnelle]);
    final remise = total709 - conv;
    final dejaRemise = ecritures.any((e) => e['pieceId'] == facture['id'] && e['remiseAccordee'] == true && e['statut'] != 'archive');
    if (total709 > 0 && !dejaRemise && traitementRemisesDe(cpaReglageEnVigueur(cleComptaRemisesTraitement)) == remisesTraitementCompte) {
      for (final (montant, quoi) in [(remise, 'remise accordée'), (conv, '${facture[champLibelleRemiseConventionnelle] ?? 'remise conventionnelle'}'.toLowerCase())]) {
        if (montant <= 0) continue;
        l.add({...base, 'compte': referentiel.remisesAccordees, 'remiseAccordee': true, 'debit': montant, 'credit': 0.0, 'libelle': '${base['libelle']} — $quoi'});
        l.add({...base, 'compte': comptePrestations, 'remiseAccordee': true, 'debit': 0.0, 'credit': montant, 'libelle': '${base['libelle']} — $quoi'});
      }
    }
  }

  final debit = l.fold(0.0, (n, x) => n + (x['debit']! as double));
  final credit = l.fold(0.0, (n, x) => n + (x['credit']! as double));
  if (debit != credit) return const [];
  return l;
}
