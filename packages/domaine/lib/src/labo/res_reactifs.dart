/// LES RÉACTIFS NON VISÉS SONT BLOQUÉS AU LABORATOIRE (Direction, 06/12/2026, point 6 quinquies de la passe d'intégration) : un lot de réactifs reçu par un PV de réception qui
/// n'a pas le VISA DU BIOLOGISTE (ou qui conclut « Non conforme ») ne s'utilise pas. La règle est celle des achats (`achRefusUtilisationReactifs`) : ce fichier la RELIE à la
/// saisie d'un résultat — un lot saisi dans une variable de traçabilité de type « lot » est retrouvé sur les bons de livraison (`lignes[].lot`), puis sur le PV de réactifs de ce
/// bon (`livraisonRef`). Un lot qu'aucun bon de livraison ne porte (stock d'ouverture, saisie libre) n'est pas jugé ici : aucun PV ne le couvre, rien n'est présumé.
library;

import '../achats/achats_v2.dart' show AchRefus, achRefusUtilisationReactifs;
import '../achats/pv_reception.dart' show natureReactifs;

String _t(Object? v) => v == null ? '' : '$v'.trim();

/// Le code du refus d'un lot de réactif reçu sur un bon de livraison qu'AUCUN PV de réception de réactifs ne couvre (Direction, 07/12/2026 : le visa technique est obligatoire ;
/// sans PV, il n'y a pas de visa).
const String resCodePvReactifsAbsent = 'PV_REACTIFS_ABSENT';

/// Le refus d'utiliser les lots saisis dans [valeurs] (variables [variables] de l'examen), ou `null`. [livraisons] : les bons de livraison ; [pvs] : les PV de réception.
/// Le refus NOMME le lot et le PV.
///
/// [exigerPv] (une NOUVELLE saisie, décision du 07/12/2026) : un lot d'un RÉACTIF ([produits], catégorie `reactif`) reçu sur un bon de livraison qu'aucun PV de réactifs ne couvre
/// est refusé ([resCodePvReactifsAbsent]). Un lot déjà porté par le résultat enregistré ([lotsDejaSaisis]) n'est pas rejugé sur ce point : un résultat existant de la base
/// installée n'est ni bloqué ni réécrit (le refus d'un PV non visé ou non conforme, lui, vaut toujours).
AchRefus? resRefusLotsReactifs({
  required Iterable<Map<String, Object?>> variables,
  required Map<String, Object?> valeurs,
  required Iterable<Map<String, Object?>> livraisons,
  required Iterable<Map<String, Object?>> pvs,
  bool exigerPv = false,
  Iterable<Map<String, Object?>> produits = const [],
  Set<String> lotsDejaSaisis = const {},
}) {
  final reactifs = {for (final p in produits) if (p['categorie'] == 'reactif') _t(p['id'])}..remove('');
  final lots = <String>{
    for (final v in variables)
      if (v['type'] == 'lot' && _t(valeurs['${v['code']}']).isNotEmpty) _t(valeurs['${v['code']}'])
  };
  for (final lot in lots) {
    final refs = <String>{
      for (final l in livraisons)
        if (l['statut'] != 'archive' && (l['lignes'] as List? ?? const []).whereType<Map>().any((x) => _t(x['lot']) == lot)) _t(l['reference'])
    }..remove('');
    var couvert = false;
    for (final pv in pvs) {
      if (pv['statut'] == 'archive' || pv['nature'] != natureReactifs || !refs.contains(_t(pv['livraisonRef']))) continue;
      couvert = true;
      final r = achRefusUtilisationReactifs(pv);
      if (r != null) return AchRefus(r.code, 'Lot $lot : ${r.motif}', r.geste);
    }
    if (!exigerPv || couvert || refs.isEmpty || lotsDejaSaisis.contains(lot)) continue;
    final estReactif = livraisons.any((l) =>
        l['statut'] != 'archive' && (l['lignes'] as List? ?? const []).whereType<Map>().any((x) => _t(x['lot']) == lot && reactifs.contains(_t(x['produitId']))));
    if (estReactif) {
      return AchRefus(resCodePvReactifsAbsent,
          'Lot $lot : le bon de livraison ${(refs.toList()..sort()).join(', ')} n’a aucun PV de réception de réactifs, donc aucun visa technique du biologiste ou du chef de laboratoire : ce réactif ne s’utilise pas au laboratoire.',
          'Établir le PV de réception, puis le faire viser par le biologiste');
    }
  }
  return null;
}
