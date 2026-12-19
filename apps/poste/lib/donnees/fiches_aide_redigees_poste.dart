import 'package:sigh_domaine/sigh_domaine.dart';

import 'magasin.dart';

/// LE CHARGEMENT DES NEUF FICHES D'AIDE RÉDIGÉES (Direction, 24/11/2026 ; validations du 25/11/2026) : au démarrage, le poste pose dans la collection `fichesAide` les fiches que le logiciel livre.
/// Les NEUF fiches, toutes VALIDÉES par la Direction le 25/11/2026 (Q4, Q29, Q58, Q64, Q68, Q80, Q84, Q94, Q99 ; la check-liste du bloc par la décision du 25/11/2026, suite), arrivent « validées »
/// (validée par : Direction, le 25/11/2026) et l'assistant les cite. La Q94 garde son domaine professionnel, à titre d'information (« relue par le professionnel nommé : à confirmer »).
///
/// Un poste DÉJÀ chargé avec ces fiches « proposées » (la Q94 comprise) les voit PASSER à « validées » (migration non destructive : seuls les champs de validation sont écrits). Une fiche que la Direction a
/// archivée, modifiée ou révisée n'est jamais touchée. Chaque validation livrée est tracée au journal d'audit comme la validation de la Direction du 25/11/2026 (une ligne par fiche).
///
/// Déterministe (identifiant fixe, date de validation fixe, aucune opération émise) : la mère et chaque fileul aboutissent au même état. Idempotent : rejoué, il ne fait rien. Rend le nombre de
/// fiches chargées (les fiches seulement migrées n'y comptent pas : [validerFichesAideLivrees] les compte).
int chargerFichesAideRedigees(Magasin m) {
  final col = m.collection(colFichesAide);
  final aCharger = fichesAideRedigeesACharger(existantes: col.toutes);
  for (final f in aCharger) {
    col.ajouterSansJournal(f, notifier: false);
    if (f['statut'] == ficheAideValidee) _journaliserValidationLivree(m, '${f['id']}', null);
  }
  final migrees = validerFichesAideLivrees(m, notifier: false);
  if (aCharger.isNotEmpty || migrees > 0) col.signaler();
  return aCharger.length;
}

/// La MIGRATION de la validation livrée sur un poste déjà chargé ([fichesAideRedigeesAValider]) : rend le nombre de fiches passées de « proposée » à « validée ».
int validerFichesAideLivrees(Magasin m, {bool notifier = true}) {
  final col = m.collection(colFichesAide);
  final patchs = fichesAideRedigeesAValider(existantes: col.toutes);
  for (final e in patchs.entries) {
    col.mettreAJour(e.key, e.value, journaliser: false);
    _journaliserValidationLivree(m, e.key, ficheAideProposee);
  }
  if (notifier && patchs.isNotEmpty) col.signaler();
  return patchs.length;
}

void _journaliserValidationLivree(Magasin m, String id, String? statutAvant) => m.journaliser('Validation', 'CFG', 'Fiche d’aide', id, statutAvant == null ? null : {'statut': statutAvant}, {
      'statut': ficheAideValidee,
      'validePar': ficheAideValidationLivreePar,
      'valideLe': ficheAideValidationLivreeLe,
      'motif': ficheAideValidationLivreeMotif,
    });
