/// L'ÉTAT DE RAPPROCHEMENT MECeF ↔ COMPTABILITÉ (contrôle exigé par l'expert-comptable de la Direction, passe d'intégration du 08/12/2026).
///
/// Comptabilité à l'ENCAISSEMENT (cas B validé le 07/12/2026) : la part du patient non encaissée n'entre pas en comptabilité ; la facture est pourtant normalisée pour son montant
/// total (base MECeF : facture entière, part de l'assureur comprise, hors part prise en charge du personnel, décision du 06/12/2026). L'identité contrôlée est donc :
///
///   total des factures normalisées (FV) − total des avoirs normalisés (FA) − reste à encaisser − pertes constatées sur créances = encaissements comptabilisés
///
/// - FV : les factures du patient normalisées (`statutMecef` « valide »), hors pro-forma, hors facture de rang 2 (jamais normalisée à nouveau, décision du 07/12/2026) et hors
///   facture de régularisation d'un rejet reporté sur le patient (`creanceTransferee`, ce n'est pas une vente), pour leur base MECeF ([baseMecefDePiece]). Les bons internes du
///   personnel (M10, collection `bonsPersonnel`) ne sont pas lus ; la part du personnel d'une facture est hors base.
/// - FA : les avoirs normalisés (`statutMecef` « valide »), pour leur montant.
/// - Reste à encaisser : les crédits des patients (reliquat des factures rattachées), les parts assurées pas encore constatées (aucun versement sur la facture), et le solde
///   débiteur des créances sur les compagnies (411120) et litigieuses (416100), tel que le journal le porte.
/// - Pertes constatées : les débits des comptes de perte sur créance (651100, 831000) ; sans elles, une perte validée ferait un écart.
/// - Encaissements comptabilisés : sur les pièces RATTACHÉES aux ventes (factures, avoirs, pièces de règlement des compagnies), le net débit − crédit des comptes de trésorerie
///   (classe 5), de la caution imputée (419100) et des comptes d'AIB passés au règlement d'une compagnie (subi au débit, ajouté au crédit), fournis par l'appelant.
///
/// Les comptes sont ceux du référentiel en vigueur ([CpaComptesSyscohada.enVigueur]) : aucun numéro n'est écrit ici. Les écritures archivées ne comptent pas ; les brouillons
/// comptent (les écritures automatiques de caisse naissent en brouillon). Aucun écran n'est branché sur cette lecture (hors périmètre de la passe d'intégration).
library;

import '../comptabilite/cpa_syscohada.dart' show CpaComptesSyscohada;
import '../mecef/montants.dart' show baseMecefDePiece;
import 'encaissement.dart' show creanceAssureurConstatee;

/// Une ligne de l'état, en francs (arrondis au franc à la lecture).
class RapprochementMecefCompta {
  const RapprochementMecefCompta({
    required this.totalFacturesNormalisees,
    required this.totalAvoirsNormalises,
    required this.creditsPatients,
    required this.partsAssureursNonConstatees,
    required this.creancesCompagnies,
    required this.pertesConstatees,
    required this.encaissementsComptabilises,
    required this.encaissementsHorsVentes,
    required this.facturesNormalisees,
    required this.avoirsNormalises,
  });

  final num totalFacturesNormalisees;
  final num totalAvoirsNormalises;
  final num creditsPatients;
  final num partsAssureursNonConstatees;
  final num creancesCompagnies;
  final num pertesConstatees;
  final num encaissementsComptabilises;

  /// Pour information : trésorerie passée sur une pièce de caisse dont la facture n'est pas rattachée (non normalisée, archivée) : à expliquer, jamais compensée.
  final num encaissementsHorsVentes;
  final int facturesNormalisees;
  final int avoirsNormalises;

  num get resteAEncaisser => creditsPatients + partsAssureursNonConstatees + creancesCompagnies;

  /// Ce que la comptabilité devrait porter d'après le registre MECeF.
  num get encaissementsAttendus => totalFacturesNormalisees - totalAvoirsNormalises - resteAEncaisser - pertesConstatees;

  /// L'écart : zéro quand les deux registres concordent (au franc près).
  num get ecart => encaissementsComptabilises - encaissementsAttendus;
  bool get concorde => ecart.abs() < 1;
}

num _n(Object? v) => v is num ? v : (num.tryParse('${v ?? ''}') ?? 0);
bool _actif(Map<String, Object?> f) => f['statut'] != 'archive' && f['archive'] != true;
bool _normalise(Map<String, Object?> f) => '${f['statutMecef'] ?? ''}' == 'valide';

/// Le rapprochement sur les pièces données (l'appelant filtre la période). [piecesCompagnies] : les identifiants des pièces de règlement et de recouvrement des compagnies
/// (factures mères, bordereaux), dont les écritures portent `pieceId`. [comptesAib] : les comptes d'AIB subi et retenu en vigueur (paramètres AIB).
RapprochementMecefCompta rapprocherMecefComptabilite({
  required Iterable<Map<String, Object?>> factures,
  required Iterable<Map<String, Object?>> avoirs,
  required Iterable<Map<String, Object?>> ecritures,
  Iterable<String> piecesCompagnies = const [],
  Iterable<String> comptesAib = const [],
  CpaComptesSyscohada? comptes,
}) {
  final r = comptes ?? CpaComptesSyscohada.enVigueur();
  final fs = [for (final f in factures) if (_actif(f) && f['proforma'] != true) f];
  final ecr = [for (final e in ecritures) if (_actif(e)) e];

  num fv = 0, fa = 0, credits = 0, nonConstatees = 0;
  var nFv = 0, nFa = 0;
  final rattachees = <String>{};
  for (final f in fs) {
    final vente = f['rangAssurance'] != 2 && f['creanceTransferee'] != true;
    if (vente && !_normalise(f)) continue;
    if (vente) {
      final base = baseMecefDePiece(f);
      if (base <= 0) continue; // bon du personnel intégral : hors MECeF
      fv += base;
      nFv++;
    }
    rattachees.add('${f['id']}');
    final reliquat = _n(f['reliquat']);
    if (reliquat > 0) credits += reliquat;
    final pa = _n(f['partAssurance']);
    if (pa > 0 && f['creanceTransferee'] != true && !creanceAssureurConstatee(f, ecr, compteCompagnie: r.creanceCompagnie)) nonConstatees += pa;
  }
  for (final a in avoirs) {
    if (!_actif(a) || !_normalise(a)) continue;
    fa += _n(a['montant'] ?? a['montantCredit']);
    nFa++;
    rattachees.add('${a['id']}');
  }
  rattachees.addAll(piecesCompagnies);

  num creances = 0, pertes = 0, encaisse = 0, horsVentes = 0;
  final aib = comptesAib.where((c) => c.trim().isNotEmpty).toSet();
  for (final e in ecr) {
    final c = '${e['compte'] ?? ''}';
    final net = _n(e['debit']) - _n(e['credit']);
    if (c == r.creanceCompagnie || c == r.creanceLitigieuse) creances += net;
    if (c == r.perteCreance || c == r.perteCreanceHao) pertes += net;
    final tresorerie = c.startsWith('5') || c == r.caution || aib.contains(c);
    if (!tresorerie) continue;
    final piece = '${e['pieceId'] ?? e['factureId'] ?? ''}';
    if (rattachees.contains(piece)) {
      encaisse += net;
    } else if (e['origine'] == 'Automatique — Caisse') {
      horsVentes += net;
    }
  }
  return RapprochementMecefCompta(
    totalFacturesNormalisees: fv,
    totalAvoirsNormalises: fa,
    creditsPatients: credits,
    partsAssureursNonConstatees: nonConstatees,
    creancesCompagnies: creances,
    pertesConstatees: pertes,
    encaissementsComptabilises: encaisse,
    encaissementsHorsVentes: horsVentes,
    facturesNormalisees: nFv,
    avoirsNormalises: nFa,
  );
}
