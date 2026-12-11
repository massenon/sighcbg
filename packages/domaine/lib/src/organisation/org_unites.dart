/// L'ORGANISATION EN PÔLES ET UNITÉS (Configuration v2, 07/12/2026, écran « Organisation & organigramme ») : chaque service (collection `secteurs`) porte son PÔLE, son
/// TYPE D'UNITÉ (clinique, technique, administratif) et son CHEF DE SERVICE, désigné à une DATE. La désignation est une liste DATÉE sur la fiche du service (`chefs` :
/// agent et date de début), qui ne se réécrit jamais : un nouveau chef s'AJOUTE à partir de sa date. Le chef en force à une date se lit par [chefDuService] : c'est la source
/// du visa hiérarchique décidé le 07/12/2026 (geste `viser_service`, raccordé ailleurs). Aucun pôle, aucun chef n'est semé. Fonctions PURES.
library;

import '../format/recherche.dart' show normaliser;

/// Les types d'unité : identifiant → libellé.
const Map<String, String> typesUnite = {'clinique': 'Clinique', 'technique': 'Technique', 'administratif': 'Administratif'};

String _t(Object? v) => v == null ? '' : '$v'.trim();

/// Le service désigné par [serviceId] : son identifiant, son code ou son libellé (comparés sans accents ni casse).
Map<String, Object?>? serviceParIdentifiant(String serviceId, Iterable<Map<String, Object?>> services) {
  final k = normaliser(serviceId).trim();
  if (k.isEmpty) return null;
  for (final s in services) {
    if (s['statut'] == 'archive') continue;
    if ([s['id'], s['code'], s['libelle']].any((x) => normaliser(_t(x)).trim() == k)) return s;
  }
  return null;
}

/// Les désignations d'un service, triées par date de début.
List<({String agent, String depuis})> designationsChef(Map<String, Object?> service) {
  final l = [
    for (final d in (service['chefs'] as List? ?? const []))
      if (d is Map && _t(d['agent']).isNotEmpty && _t(d['depuis']).length == 10) (agent: _t(d['agent']), depuis: _t(d['depuis']))
  ]..sort((a, b) => a.depuis.compareTo(b.depuis));
  return l;
}

/// LE CHEF DU SERVICE [serviceId] À LA DATE [date] (`AAAA-MM-JJ`) : la dernière désignation dont la date de début est antérieure ou égale ; `null` si aucune (ou service inconnu).
/// Une désignation à vide (`agent` vide) n'est pas un chef : elle n'est jamais écrite (la fin d'une fonction est la désignation du suivant).
String? chefDuService(String serviceId, String date, {required Iterable<Map<String, Object?>> services}) {
  final s = serviceParIdentifiant(serviceId, services);
  if (s == null) return null;
  String? chef;
  for (final d in designationsChef(s)) {
    if (d.depuis.compareTo(date) <= 0) chef = d.agent;
  }
  return chef;
}

/// LA DÉSIGNATION d'un chef : le patch de la fiche du service (la liste datée augmentée), ou un refus nommé (code, motif) : agent vide, date illisible, date antérieure ou égale
/// à la dernière désignation (on n'écrit pas le passé), même agent déjà en force.
({Map<String, Object?>? patch, String? code, String? motif}) designerChef(Map<String, Object?> service, {required String agent, required String depuis}) {
  final a = agent.trim();
  if (a.isEmpty) return (patch: null, code: 'CHEF_VIDE', motif: 'Choisir l’agent désigné chef du service.');
  if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(depuis)) return (patch: null, code: 'DATE_ILLISIBLE', motif: 'Saisir la date de début de la désignation.');
  final l = designationsChef(service);
  if (l.isNotEmpty && depuis.compareTo(l.last.depuis) <= 0) {
    return (patch: null, code: 'DATE_ANTERIEURE', motif: 'Une désignation existe déjà au ${l.last.depuis} : la nouvelle part d’une date postérieure (le passé ne se réécrit pas).');
  }
  if (l.isNotEmpty && normaliser(l.last.agent) == normaliser(a)) return (patch: null, code: 'DEJA_CHEF', motif: '$a est déjà le chef de ce service.');
  return (
    patch: {
      'chefs': [
        for (final d in l) {'agent': d.agent, 'depuis': d.depuis},
        {'agent': a, 'depuis': depuis},
      ],
    },
    code: null,
    motif: null,
  );
}
