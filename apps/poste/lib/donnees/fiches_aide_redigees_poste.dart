import 'package:sigh_domaine/sigh_domaine.dart';

import 'magasin.dart';

/// LE CHARGEMENT DES NEUF FICHES D'AIDE RÉDIGÉES (Direction, 24/11/2026) : au démarrage, le poste pose dans la collection `fichesAide` les fiches que le logiciel livre, à l'état « proposée »
/// (écrite, en attente de validation). JAMAIS validées : la validation est un acte de la Direction (la check-liste du bloc, par le professionnel nommé), et l'assistant répond « pas de fiche
/// validée » tant qu'elle n'a pas eu lieu.
///
/// Déterministe (identifiant fixe, aucune date saisie, aucune opération émise) : la mère et chaque fileul aboutissent au même état, la validation voyageant ensuite par la synchronisation. Idempotent : une fiche
/// déjà présente (même validée, même archivée par la Direction) n'est jamais recréée. Rend le nombre de fiches chargées.
int chargerFichesAideRedigees(Magasin m) {
  final col = m.collection(colFichesAide);
  final aCharger = fichesAideRedigeesACharger(existantes: col.toutes);
  for (final f in aCharger) {
    col.ajouterSansJournal(f, notifier: false);
  }
  if (aCharger.isNotEmpty) col.signaler();
  return aCharger.length;
}
