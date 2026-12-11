import 'package:sigh_domaine/sigh_domaine.dart';

import 'magasin.dart';

/// L'AMORÇAGE DES FICHES DE POSTE (Direction, 29/11/2026 : « créer toutes les fiches de poste de tous les postes ») : chaque poste ACTIF de l'organigramme a sa description de poste en base. La fiche
/// ne porte que ce que l'organigramme sait (l'intitulé du poste, son niveau) ; le reste est dit « à compléter par la Direction » et la fiche est « à rédiger » : le contenu des missions n'a pas été
/// remis pour ces postes, il n'est jamais inventé ([fpFicheDuPoste]). L'identifiant est déterministe (`FDP-<identifiant du poste>`) : deux postes qui amorcent n'engendrent pas deux fiches pour le
/// même poste, la synchronisation les réunit.
///
/// Idempotent : un poste déjà décrit (ou dont la fiche a été archivée par la Direction) n'en reçoit pas de seconde. La MISE EN PRODUCTION (archivage ou suppression du jeu de démonstration) retire les fiches
/// de poste avec le jeu, mais l'organigramme reste : la fiche archivée par le jeu est RÉTABLIE, et une fiche effacée est recréée, au démarrage suivant. Rend le nombre de fiches créées ou rétablies.
int amorcerFichesPoste(Magasin m) {
  final postes = m.collection('postes');
  final col = m.collection('fichesPoste');
  // Une fiche archivée par la mise en production du jeu ne compte pas comme une description du poste : l'organigramme est conservé, sa fiche aussi.
  final decrits = [for (final f in col.toutesAvecSupprimees) if (!CollectionMagasin.archiveeParLeJeu(f)) f];
  var n = 0;
  for (final p in fpPostesSansFiche(postes.actives, decrits)) {
    final id = 'FDP-${p['id']}';
    final existante = col.toutesAvecSupprimees.where((f) => f['id'] == id).firstOrNull;
    if (existante != null) {
      if (CollectionMagasin.archiveeParLeJeu(existante)) {
        col.restaurer(id);
        n++;
      }
      continue;
    }
    col.ajouterSansJournal({'id': id, 'statut': 'actif', ...fpFicheDuPoste(p)}, notifier: false);
    n++;
  }
  if (n > 0) col.signaler();
  return n;
}
