import 'package:sigh_domaine/sigh_domaine.dart';

import 'magasin.dart';
import 'service_droits.dart';

/// LA MIGRATION DES DROITS PAR DÉFAUT DES POSTES DÉJÀ INSTALLÉS (décision de l'utilisateur du 10/12/2026), sur le modèle de `migration_droits_accueil.dart` du 08/12/2026.
///
/// Au démarrage de la MÈRE (ou d'un poste qui n'a rejoint aucune clinique : là où la fiche `rbac` s'écrit), chaque migration de la liste VERSIONNÉE du domaine
/// (`migrationsDroits`) est jugée (`planMigrationDroits`) puis, si elle est à poser, appliquée par la voie de toute décision de droits : une DÉCISION datée et immuable
/// (`decisionsDroits`, genre `mise_a_jour`, auteur « mise à jour du logiciel », motif de la décision, identifiant de la migration), appliquée clé par clé à la fiche du rôle et
/// journalisée (RG-12). La valeur vient de la GRAINE livrée avec cette version (`ServiceDroits.graineDuRole`) : une installation dont la graine ne porte pas le droit n'a rien à
/// migrer. Une migration tracée ne se rejoue jamais ; une fiche que l'administrateur a réglée lui-même n'est jamais touchée (c'est dit au journal). Un fileul rattaché ne
/// l'exécute pas : il reçoit la fiche migrée par la configuration diffusée de la mère, comme toute modification des droits, et la coque l'applique à chaud.
///
/// [graine] : la graine d'un rôle (par défaut celle du jeu livré) — injectable pour les essais. Rend, par migration, son identifiant et son issue
/// (`posee`, `deja`, `sans_fiche`, `sans_objet`, `reglee_par_admin`).
List<({String id, String issue, String motif})> migrerDroitsParDefaut(Magasin m, {List<MigrationDroits> migrations = migrationsDroits, Fiche? Function(String role)? graine}) {
  final droits = ServiceDroits.de(m);
  final issues = <({String id, String issue, String motif})>[];
  for (final mig in migrations) {
    final plan = planMigrationDroits(mig, droits.ficheDuRole(mig.role), (graine ?? droits.graineDuRole)(mig.role), droits.decisions.toutes);
    if (plan.issue != 'a_poser') {
      // Une fiche réglée par l'administrateur n'est pas touchée : on le DIT (une fois : la trace au journal d'audit porte l'identifiant de la migration).
      if (plan.issue == 'reglee_par_admin' && !m.collection('audit').toutes.any((a) => a['action'] == 'Migration de droits écartée' && a['reference'] == mig.id)) {
        m.journaliser('Migration de droits écartée', 'M14', 'Migration', mig.id, null, {'rôle': mig.role, 'motif': plan.motif});
      }
      issues.add((id: mig.id, issue: plan.issue, motif: plan.motif));
      continue;
    }
    final ancien = m.utilisateur;
    m.utilisateur = migAuteurMiseAJour;
    try {
      final r = droits.poserMigration(role: mig.role, changements: plan.changements, journal: mig.journal, motif: mig.motif, migration: mig.id);
      issues.add((id: mig.id, issue: r.issue == 'sans_effet' ? 'deja' : 'posee', motif: mig.motif));
    } finally {
      m.utilisateur = ancien;
    }
  }
  return issues;
}
