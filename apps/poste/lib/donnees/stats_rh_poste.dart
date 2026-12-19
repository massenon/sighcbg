import 'package:sigh_domaine/sigh_domaine.dart';

import '../core/service_parametres.dart';
import 'affectations_poste.dart' hide isoJour;
import 'magasin.dart';

/// Les ENTRÉES des statistiques RH (lot 5b, 24/11/2026) : ce fichier ne fait que lire le magasin et remettre des listes de fiches au domaine (`statsRhCalculer`), qui décide de tout
/// (masquage des petits effectifs, « non calculable », blocs de montants réservés). Aucune règle ici. Rien n'est écrit, rien ne part vers le relais ni le mobile (RG-13).
///
/// Un registre ABSENT du calcul (`null`) dit « cette donnée n'existe pas encore » : une statistique qui en dépend est « Non calculable » et nomme ce qui manque, jamais zéro.
///  - Aucune affectation enregistrée : registre des affectations absent (sinon tous les postes se diraient vacants).
///  - Aucune ligne de rémunération validée : le calcul reprend le salaire de la fiche et le dit (estimation).

/// Le service d'un poste (celui de la configuration, sinon celui de ses affectations en cours) : même résolution que l'organigramme des postes.
Map<String, String> _servicesDesPostes(Magasin m, List<Affectation> courantes, DateTime ref) {
  final r = <String, String>{};
  for (final s in organigrammeParService(m.collection('postes').toutes, courantes, DateTime.utc(ref.year, ref.month, ref.day))) {
    if (s.service == serviceNonRenseigne) continue;
    for (final l in s.lignes) {
      r[l.posteId] = s.service;
    }
  }
  return r;
}

/// Les réglages en vigueur à [jour] : seuil de petit effectif (jamais moins de 5), bornes des tranches d'âge et d'ancienneté.
({int seuil, List<int> bornesAge, List<int> bornesAnciennete}) reglagesStatsRh(Magasin m, DateTime jour) {
  final s = serviceParametres(m, auteur: () => 'lecture', horloge: () => jour);
  final iso = parametreDateIso(jour);
  return (
    seuil: statRhSeuil(s.valeur(statRhCleSeuil, iso)),
    bornesAge: statRhBornes(s.valeur(statRhCleBornesAge, iso), statRhBornes(statRhBornesAgeSemence, const [])),
    bornesAnciennete: statRhBornes(s.valeur(statRhCleBornesAnciennete, iso), statRhBornes(statRhBornesAncienneteSemence, const [])),
  );
}

/// Les services que propose le filtre : ceux des dossiers du personnel et des postes, sans doublon, dans l'ordre alphabétique.
List<String> servicesStatsRh(Magasin m) {
  final noms = <String>{
    for (final p in m.collection('personnel').toutes)
      if ('${p['service'] ?? ''}'.trim().isNotEmpty) '${p['service']}'.trim(),
    for (final p in m.collection('postes').actives)
      if ('${p['service'] ?? ''}'.trim().isNotEmpty) '${p['service']}'.trim(),
  };
  return noms.toList()..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
}

/// L'entrée du calcul, lue du magasin. [droitStatistiques] et [droitRemuneration] sont les droits de la SESSION (gestes réservés lus à l'appel) ; le domaine les applique.
EntreeStatsRh entreeStatsRhDuMagasin(
  Magasin m, {
  required DateTime aujourdhui,
  required String dateReference,
  required String du,
  required String au,
  required bool droitStatistiques,
  required bool droitRemuneration,
  String service = '',
}) {
  final reglages = reglagesStatsRh(m, aujourdhui);
  final ref = DateTime.tryParse(dateReference) ?? aujourdhui;
  final courantes = AffectationsPoste(m).courantes();
  final affectations = courantes.isEmpty
      ? null
      : [
          for (final a in courantes)
            <String, Object?>{
              'employeId': a.agentId,
              'posteId': a.posteId,
              'type': a.type.name,
              'dateDebut': isoJour(a.debut),
              'dateFin': a.fin == null ? null : isoJour(a.fin!),
              'statut': a.statut,
            }
        ];
  final services = _servicesDesPostes(m, courantes, ref);
  final postes = [
    for (final f in m.collection('postes').toutes)
      () {
        final r = posteRhDepuisFiche(f);
        return <String, Object?>{'id': r.id, 'intitule': r.intitule, 'service': services[r.id] ?? '', 'effectif': r.effectifCible, 'statut': CollectionMagasin.archiveeParLeJeu(f) || f['statut'] == 'archive' ? 'archive' : 'actif'};
      }()
  ];
  // Les lignes de rémunération EN VIGUEUR (validées, non annulées). Jamais lues sans le droit : le magasin n'est même pas ouvert à cette collection.
  List<Map<String, Object?>>? remunerations;
  if (droitRemuneration) {
    final lignes = [for (final f in m.collection(colLignesRemuneration).actives) LigneRemuneration.depuisFiche(f)].whereType<LigneRemuneration>().toList();
    final valides = [
      for (final l in lignes)
        if (!l.estAnnulation && l.statut == statutRemValidee && statutEffectifRemuneration(l, lignes) == statutRemValidee)
          <String, Object?>{'employeId': l.agentId, 'nouveauMontant': l.nouveauMontant, 'dateEffet': l.dateEffet, 'statut': 'valide'}
    ];
    remunerations = valides.isEmpty ? null : valides;
  }
  return EntreeStatsRh(
    personnel: [for (final f in m.collection('personnel').toutes) f],
    dateReference: dateReference,
    du: du,
    au: au,
    droitStatistiques: droitStatistiques,
    droitRemuneration: droitRemuneration,
    seuil: reglages.seuil,
    service: service,
    affectations: affectations,
    postes: postes,
    remunerations: remunerations,
    presences: m.collection('presences').actives.toList(),
    conges: m.collection('conges').actives.toList(),
    heuresSup: m.collection('heuresSup').actives.toList(),
    bornesAge: reglages.bornesAge,
    bornesAnciennete: reglages.bornesAnciennete,
  );
}
