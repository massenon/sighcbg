import 'package:flutter/foundation.dart' show VoidCallback;
import 'package:sigh_domaine/sigh_domaine.dart' as d;

import '../core/service_parametres.dart' show serviceParametres;
import 'magasin.dart';

/// LE VISA DU CHEF DE SERVICE AU POSTE (Direction, 07/12/2026) : la colle entre la règle du domaine (`validation/visa_service.dart`) et les écrans des expressions de besoins
/// (achats), des propositions de planning, des heures supplémentaires et des congés (RH). Aucune règle ici :
///  * le paramètre daté `validations.visaChefService` (désactivé par défaut) se LIT en base à la date ; inactif, rien ne change ;
///  * le chef du service se lit à l'organigramme (désignation datée du service, à défaut poste de chef dont l'agent est titulaire) ;
///  * « Viser » n'est offert qu'au chef du service de la pièce qui détient le geste réservé `viser_service` (absent, pas grisé, pour les autres) ;
///  * la validation finale (Direction ou RH) est refusée sans visa, par le refus nommé `VISA_SERVICE_REQUIS`.

/// Le visa est-il actif à [date] (paramètre daté en base, défaut : non) ?
bool visaServiceActif(Magasin m, DateTime date) => serviceParametres(m, auteur: () => 'lecture').valeur(d.visaCleActif, d.parametreDateIso(date)) == true;

/// Le service dont relève une pièce : son champ `service`, sinon le service de l'agent qu'elle concerne (`employeId`, fiche du personnel).
String visaServiceDe(Magasin m, Map<String, Object?> piece) {
  final s = '${piece['service'] ?? ''}'.trim();
  if (s.isNotEmpty) return s;
  final id = piece['employeId'] ?? piece['agentId'];
  if (id == null) return '';
  for (final p in m.collection('personnel').toutes) {
    if (p['id'] == id) return '${p['service'] ?? ''}'.trim();
  }
  return '';
}

/// Le refus de VISER [piece] pour [agent] (nom de l'agent connecté) sous [role], ou `null`.
d.RefusVisaService? visaRefusViserPoste(Magasin m, Map<String, Object?> piece, {required String role, required String agent, required d.DroitsGestes gestes, required DateTime date}) =>
    d.visaRefusViser(
        detientGeste: gestes.peut(role, d.gesteViserService),
        agent: agent,
        service: visaServiceDe(m, piece),
        piece: piece,
        personnel: m.collection('personnel').toutes,
        postes: m.collection('postes').toutes,
        date: d.parametreDateIso(date),
        services: m.collection('secteurs').toutes);

/// La commande « Viser » s'offre-t-elle ? Visa actif à la date, collection concernée, pièce non visée, et l'agent est le chef du service de la pièce (avec le geste).
/// Faux : la commande est ABSENTE.
bool visaOffert(Magasin m, String collection, Map<String, Object?> piece, {required String role, required String agent, required d.DroitsGestes gestes, required DateTime date}) =>
    visaServiceActif(m, date) &&
    d.visaCollectionsConcernees.contains(collection) &&
    '${piece['visaServicePar'] ?? ''}'.trim().isEmpty &&
    visaRefusViserPoste(m, piece, role: role, agent: agent, gestes: gestes, date: date) == null;

/// VISER la pièce [id] de [collection] : contrôle du domaine, puis les champs du visa (qui, quand, quel service), journalisés (RG-12). Rend le refus nommé, ou de quoi défaire.
({d.RefusVisaService? refus, VoidCallback? annuler}) viserPieceService(Magasin m, String collection, Object? id,
    {required String role, required String agent, required d.DroitsGestes gestes, required DateTime maintenant}) {
  final col = m.collection(collection);
  final piece = col.parId(id);
  if (piece == null) return (refus: const d.RefusVisaService('VISA_SERVICE_PIECE_INTROUVABLE', 'La pièce à viser n’existe pas ou est archivée.', 'Rouvrir la liste.'), annuler: null);
  if (!visaServiceActif(m, maintenant)) {
    return (refus: const d.RefusVisaService('VISA_SERVICE_INACTIF', 'Le visa du chef de service n’est pas activé.', 'L’activer aux Paramètres (règles versionnées), si la Direction le décide.'), annuler: null);
  }
  final refus = visaRefusViserPoste(m, piece, role: role, agent: agent, gestes: gestes, date: maintenant);
  if (refus != null) return (refus: refus, annuler: null);
  final service = visaServiceDe(m, piece);
  final annuler = col.mettreAJour(id, d.visaChamps(agent: agent, service: service, instant: maintenant.toIso8601String()), journaliser: false);
  m.journaliser('Visa du chef de service', collection == 'besoins' ? 'M7' : 'M10', collection, '${piece['reference'] ?? piece['numero'] ?? id}', null, {'service': service, 'visePar': agent});
  return (refus: null, annuler: annuler);
}

/// Le refus de la VALIDATION FINALE de [piece] tant que le visa manque (visa actif à [date]), ou `null`.
d.RefusVisaService? visaRefusValidationFinalePoste(Magasin m, String collection, Map<String, Object?> piece, DateTime date) =>
    d.visaRefusValidationFinale(actif: visaServiceActif(m, date), collection: collection, piece: piece);
