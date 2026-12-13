/// LES MIGRATIONS DE DROITS PAR DÉFAUT (décision de l'utilisateur du 10/12/2026). Une décision de la Direction ajoute un droit PAR DÉFAUT à un rôle : un poste NEUF le reçoit par
/// sa fiche de rôle livrée (la graine, `jeu/rbac.json`) ; un poste DÉJÀ INSTALLÉ garde la fiche semée avant la décision. Cette liste VERSIONNÉE dit, décision par décision, quelles
/// clés de la fiche reprennent la valeur de la graine livrée, UNE SEULE FOIS, au premier démarrage de la mère dans la nouvelle version.
///
/// Les règles, toutes ici (le poste ne fait que les appliquer par la voie ordinaire des décisions de droits, `ServiceDroits.decider`) :
///  * la VALEUR vient de la graine livrée avec la version, jamais de ce fichier : la même liste sert à toutes les installations ; une installation dont la graine ne porte pas la
///    clé n'a rien à migrer (`sans_objet`) ;
///  * la migration est TRACÉE (une décision de droits datée, genre `mise_a_jour`, qui porte l'identifiant de la migration et voyage vers tous les postes) et REJOUABLE sans doublon
///    (une migration déjà tracée ne se rejoue pas : `deja`) ;
///  * elle ne touche JAMAIS une fiche que l'administrateur a déjà réglée lui-même : une décision humaine (tout autre genre que `mise_a_jour`) sur ce rôle, ou une clé migrée qui porte
///    déjà une valeur différente de la graine, et la migration s'abstient (`reglee_par_admin`), en le disant au journal ;
///  * elle ne court qu'à la MÈRE (ou sur un poste qui n'a rejoint aucune clinique) ; la fiche migrée part ensuite vers les fileuls comme toute fiche `rbac` (configuration diffusée).
library;

import 'decisions_droits.dart' show FicheDr, drAplatir, drCollectionDecisions;
import 'gestes_reserves.dart' show gesteReserve;

/// Le genre des décisions écrites par une mise à jour du logiciel (et non par un agent).
const String migGenreMiseAJour = 'mise_a_jour';

/// Le champ d'une décision de droits qui porte l'identifiant de la migration qui l'a écrite.
const String migChampMigration = 'migration';

/// L'auteur des décisions écrites par une mise à jour du logiciel.
const String migAuteurMiseAJour = 'mise à jour du logiciel';

/// Une migration de droits : son identifiant (jamais réutilisé), sa date de décision, le rôle, les CLÉS de la fiche (forme aplatie : `droits.M9`, `droitsEcrans.m9-assures`) dont la
/// valeur est reprise de la graine livrée, le libellé du journal et le motif (la décision de la Direction).
class MigrationDroits {
  const MigrationDroits({required this.id, required this.date, required this.role, required this.cles, required this.journal, required this.motif});
  final String id;
  final String date;
  final String role;
  final List<String> cles;
  final String journal;
  final String motif;
}

/// LA LISTE VERSIONNÉE, la plus ancienne d'abord. On AJOUTE une ligne par décision ; on ne modifie ni ne retire une ligne publiée (son identifiant est la trace sur les postes).
const List<MigrationDroits> migrationsDroits = [
  MigrationDroits(
    id: 'RD-1012-STOCK-M9',
    date: '2026-12-10',
    role: 'stock',
    cles: ['droits.M9'],
    journal: 'Mise à jour du logiciel : le module Assurances ouvert au Gestionnaire de stock',
    motif: 'Décision du 10/12/2026 : le Gestionnaire de stock tient aussi le module Assurances (M9), en lecture et en écriture, sans annulation, quand la fiche livrée de '
        'l’installation le prévoit ; les gestes réservés (validations, décisions) restent à leurs détenteurs.',
  ),
  MigrationDroits(
    id: 'M-DROITS-1012-SANG',
    date: '2026-12-10',
    role: 'laborantin',
    cles: ['droitsEcrans.m5-banque-sang', 'droitsEcrans.m5-donneurs'],
    journal: 'Mise à jour du logiciel : la banque de sang et les donneurs ouverts au laborantin',
    motif: 'Décision de l’utilisateur du 10/12/2026 : le laborantin voit et édite « Banque de sang » et « Donneurs » (annuler reste fermé), comme le prévoit la fiche livrée.',
  ),
  MigrationDroits(
    id: 'RD-1112-ADMIN-LIASSE',
    date: '2026-12-11',
    role: 'admin',
    cles: ['geste.documents_fiscaux_importer'],
    journal: 'Mise à jour du logiciel : l’import de la liasse fiscale et du classeur de baseline ouvert à l’administrateur',
    motif: 'Demande de l’utilisateur du 11/12/2026 : l’administrateur système détient aussi le geste réservé « Importer ou archiver la liasse fiscale déposée et le classeur de '
        'baseline » (rôles d’origine : comptable, Direction et administrateur).',
  ),
  MigrationDroits(
    id: 'RD-1112-ADMIN-CARRIERE',
    date: '2026-12-11',
    role: 'admin',
    cles: ['geste.rh_consulter_carriere'],
    journal: 'Mise à jour du logiciel : la consultation de la carrière d’un agent ouverte à l’administrateur',
    motif: 'Demande de l’utilisateur du 11/12/2026 : l’administrateur système détient aussi le geste réservé « Consulter la carrière d’un agent » (frise des affectations, '
        'onglet « Sanctions disciplinaires ») ; rôles d’origine : RH, DAF, Direction et administrateur.',
  ),
  MigrationDroits(
    id: 'RD-1312-ADMIN-GRILLE',
    date: '2026-12-13',
    role: 'admin',
    cles: ['geste.rh_regler_grille'],
    journal: 'Mise à jour du logiciel : le réglage de la grille salariale ouvert à l’administrateur',
    motif: 'Demande de l’utilisateur du 13/12/2026 : l’administrateur système détient aussi le geste réservé « Régler la grille salariale » (bouton « Ajouter une grille '
        'salariale », nouvelle version datée) ; rôles d’origine : RH, DAF, Direction et administrateur. La validation d’une version reste au geste « Valider une rémunération ».',
  ),
];

/// Ce qu'une migration ferait sur une fiche : son issue (`a_poser`, `deja`, `sans_fiche`, `sans_objet`, `reglee_par_admin`) et, pour `a_poser`, les changements à décider
/// (forme aplatie, valeurs de la graine).
class PlanMigrationDroits {
  const PlanMigrationDroits(this.issue, [this.changements = const {}, this.motif = '']);
  final String issue;
  final Map<String, Object?> changements;
  final String motif;
}

/// Le plan de [migration] pour la [fiche] installée du rôle, la [graine] livrée avec cette version et le registre des [decisions] de droits (toutes, diffusées).
PlanMigrationDroits planMigrationDroits(MigrationDroits migration, FicheDr? fiche, FicheDr? graine, Iterable<FicheDr> decisions) {
  if (decisions.any((d) => d[migChampMigration] == migration.id)) return const PlanMigrationDroits('deja', {}, 'migration déjà tracée');
  if (fiche == null || fiche['statut'] == 'archive') return const PlanMigrationDroits('sans_fiche', {}, 'aucune fiche active du rôle : la graine fait foi');
  final g = drAplatir(graine), a = drAplatir(fiche);
  // Un GESTE RÉSERVÉ absent de la graine vaut son défaut d'origine (`rolesDefaut` du référentiel, 11/12/2026) : la fiche livrée ne recopie pas les gestes accordés d'origine.
  for (final k in migration.cles) {
    if (k.startsWith('geste.') && !g.containsKey(k) && (gesteReserve(k.substring(6))?.rolesDefaut.contains(migration.role) ?? false)) g[k] = true;
  }
  final cles = [for (final k in migration.cles) if (g.containsKey(k) && g[k] != null) k];
  if (cles.isEmpty) return const PlanMigrationDroits('sans_objet', {}, 'la fiche livrée de cette installation ne porte pas ce droit');
  final humaines = decisions.where((d) => d['role'] == migration.role && '${d['genre'] ?? ''}' != migGenreMiseAJour && d['statut'] != 'archive');
  if (humaines.isNotEmpty) {
    return PlanMigrationDroits('reglee_par_admin', {}, 'la fiche du rôle a été réglée par l’administrateur (${humaines.length} décision(s)) : elle n’est pas touchée');
  }
  final changements = <String, Object?>{};
  for (final k in cles) {
    if (_egal(a[k], g[k])) continue;
    if (a[k] != null) return PlanMigrationDroits('reglee_par_admin', {}, 'la clé $k porte déjà une valeur propre à cette fiche : elle n’est pas touchée');
    changements[k] = g[k];
  }
  if (changements.isEmpty) return const PlanMigrationDroits('deja', {}, 'la fiche porte déjà ce droit');
  return PlanMigrationDroits('a_poser', changements);
}

bool _egal(Object? a, Object? b) => '${_canon(a)}' == '${_canon(b)}';
Object? _canon(Object? v) => v is Map ? (v.entries.toList()..sort((x, y) => '${x.key}'.compareTo('${y.key}'))).map((e) => '${e.key}=${_canon(e.value)}').join(',') : v;

/// La collection des décisions (rappel, pour les appelants qui ne lisent que ce fichier).
const String migCollectionDecisions = drCollectionDecisions;
