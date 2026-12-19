/// LE VISA DU CHEF DE SERVICE (Direction, 07/12/2026, « Certificats, droits du comptable, visa des chefs de service »).
///
/// Un visa hiérarchique INTERMÉDIAIRE, avant la validation finale de la Direction ou des RH, sur : les expressions de besoins (achats) ; les propositions de planning, les heures
/// supplémentaires et les congés (RH). Il est ACTIVABLE par un paramètre daté ([visaCleActif], désactivé par défaut : rien ne change tant que la clinique ne l'active pas).
/// Le visa est un geste réservé (`viser_service`) LIÉ AU SERVICE DE L'AGENT : celui qui vise doit détenir le geste ET être le chef du service du document. « Chef du service » se lit
/// dans les données de la clinique, jamais dans le code : un poste ACTIF de l'organigramme marqué `chef`, dont le titulaire est l'agent, l'agent étant rattaché à ce service
/// (`service` de sa fiche du personnel). Refus nommé sinon.
/// Le PV de réception des réactifs garde son visa TECHNIQUE (biologiste ou chef de laboratoire, `achViserPvReactifs`) : ce n'est pas ce visa-ci.
library;

import '../format/recherche.dart' show normaliser;
import '../organisation/org_unites.dart' show chefDuService;

/// Le paramètre daté qui active le visa (booléen, faux par défaut).
const String visaCleActif = 'validations.visaChefService';

/// Les collections dont les pièces passent par le visa quand il est actif.
const List<String> visaCollectionsConcernees = ['besoins', 'propositionsPlanning', 'heuresSup', 'conges'];

const String visaCodeGesteRequis = 'VISA_SERVICE_GESTE_REQUIS';
const String visaCodePasChef = 'VISA_SERVICE_PAS_CHEF';
const String visaCodeSansService = 'VISA_SERVICE_SANS_SERVICE';
const String visaCodeDejaVise = 'VISA_SERVICE_DEJA_VISE';
const String visaCodeRequis = 'VISA_SERVICE_REQUIS';

/// Un refus nommé du visa.
class RefusVisaService {
  const RefusVisaService(this.code, this.motif, this.geste);
  final String code, motif, geste;
  @override
  String toString() => '$code : $motif — $geste';
}

String _t(Object? v) => v == null ? '' : '$v'.trim();
String _n(Object? v) => normaliser(_t(v)).trim();

/// L'agent [agent] (son nom ou son identifiant) est-il le CHEF du service [service] à la [date] ? La SOURCE est la désignation datée du service (`chefDuService` de
/// `organisation/org_unites.dart`, écran « Organisation & organigramme ») ; REPLI, quand le service n'a encore aucun chef désigné : un poste actif de l'organigramme ([postes]) marqué
/// `chef`, dont l'agent est le titulaire, sa fiche du personnel ([personnel]) étant rattachée à ce service.
bool visaEstChefDuService(String agent, String service,
    {required Iterable<Map<String, Object?>> personnel, required Iterable<Map<String, Object?>> postes, String date = '', Iterable<Map<String, Object?>> services = const []}) {
  final a = _n(agent), s = _n(service);
  if (a.isEmpty || s.isEmpty) return false;
  final designe = date.isEmpty ? null : chefDuService(service, date, services: services);
  if (designe != null) {
    final d = _n(designe);
    if (d == a) return true;
    // Le chef désigné peut être noté par l'identifiant de l'agent : on le rapproche de sa fiche du personnel.
    return personnel.any((p) {
      final nom = _n(p['nomComplet']).isNotEmpty ? _n(p['nomComplet']) : _n('${_t(p['nom'])} ${_t(p['prenom'])}');
      return _n(p['id']) == d && nom == a;
    });
  }
  final titulaire = postes.any((p) => p['statut'] != 'archive' && p['chef'] == true && _n(p['titulaire']) == a);
  if (!titulaire) return false;
  return personnel.any((p) {
    if (p['statut'] == 'archive') return false;
    final nom = _n(p['nomComplet']).isNotEmpty ? _n(p['nomComplet']) : _n('${_t(p['nom'])} ${_t(p['prenom'])}');
    return nom == a && _n(p['service']) == s;
  });
}

/// Le service [service] a-t-il un CHEF NOMMÉ à la [date] ? La désignation datée du service (`chefDuService`), à défaut un poste actif de l'organigramme marqué `chef`, pourvu
/// d'un titulaire dont la fiche du personnel (active) est rattachée à ce service. K7 (Direction, 09/12/2026) : c'est ce qui ACTIVE le visa d'une demande des services.
bool visaServiceAUnChef(String service,
    {required String date, Iterable<Map<String, Object?>> services = const [], Iterable<Map<String, Object?>> personnel = const [], Iterable<Map<String, Object?>> postes = const []}) {
  final s = _n(service);
  if (s.isEmpty) return false;
  if (date.isNotEmpty && chefDuService(service, date, services: services) != null) return true;
  for (final p in postes) {
    if (p['statut'] == 'archive' || p['chef'] != true) continue;
    final titulaire = _n(p['titulaire']);
    if (titulaire.isEmpty) continue;
    final rattache = personnel.any((x) {
      if (x['statut'] == 'archive') return false;
      final nom = _n(x['nomComplet']).isNotEmpty ? _n(x['nomComplet']) : _n('${_t(x['nom'])} ${_t(x['prenom'])}');
      return (nom == titulaire || _n(x['id']) == titulaire) && _n(x['service']) == s;
    });
    if (rattache) return true;
  }
  return false;
}

/// Le refus de VISER une pièce du service [service], ou `null` : le geste est détenu ([detientGeste]), la pièce porte un service, l'agent en est le chef, la pièce n'est pas déjà visée.
RefusVisaService? visaRefusViser({
  required bool detientGeste,
  required String agent,
  required String service,
  required Map<String, Object?> piece,
  required Iterable<Map<String, Object?>> personnel,
  required Iterable<Map<String, Object?>> postes,
  String date = '',
  Iterable<Map<String, Object?>> services = const [],
}) {
  if (!detientGeste) return const RefusVisaService(visaCodeGesteRequis, 'Le visa du chef de service est un geste réservé que votre rôle ne détient pas.', 'Demander à la Direction d’accorder « Viser au titre du service » à la fiche de rôle.');
  if (_t(service).isEmpty) return const RefusVisaService(visaCodeSansService, 'La pièce ne dit pas de quel service elle relève : aucun chef ne peut la viser.', 'Renseigner le service de la pièce.');
  if (_t(piece['visaServicePar']).isNotEmpty) return RefusVisaService(visaCodeDejaVise, 'La pièce est déjà visée par ${piece['visaServicePar']}.', 'Aucun geste : elle attend la validation finale.');
  if (!visaEstChefDuService(agent, service, personnel: personnel, postes: postes, date: date, services: services)) {
    return RefusVisaService(visaCodePasChef, '$agent n’est pas le chef du service « $service » (chef désigné à la date dans « Organisation & organigramme », à défaut poste de chef de l’organigramme).',
        'Faire viser par le chef de ce service, ou désigner le chef du service.');
  }
  return null;
}

/// Les champs du visa posés sur la pièce (qui, quand, quel service). Rien d'autre n'est touché.
Map<String, Object?> visaChamps({required String agent, required String service, required String instant}) =>
    {'visaServicePar': agent, 'visaServiceLe': instant, 'visaServiceService': service};

/// Le refus de la VALIDATION FINALE (Direction ou RH) tant que le visa manque, ou `null` : visa inactif, collection hors du périmètre, ou pièce visée.
RefusVisaService? visaRefusValidationFinale({required bool actif, required String collection, required Map<String, Object?> piece}) {
  if (!actif || !visaCollectionsConcernees.contains(collection) || _t(piece['visaServicePar']).isNotEmpty) return null;
  return const RefusVisaService(visaCodeRequis, 'Le visa du chef de service est requis avant la validation finale (paramètre « visa du chef de service » activé).',
      'Faire viser la pièce par le chef de son service, puis valider.');
}
