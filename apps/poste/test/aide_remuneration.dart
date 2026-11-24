import 'package:sigh_domaine/sigh_domaine.dart' show gesteRhConsulterRemuneration;
import 'package:sigh_poste/donnees/magasin.dart';

/// MODULE RH, lot 4 (24/11/2026) : la rémunération ne se lit plus qu'avec le geste `rh_consulter_remuneration` (DAF et Direction d'origine). Les tests de PARITÉ avec la maquette mesurent
/// l'écran tel que l'administrateur le voyait (salaire, masse salariale) : sa fiche de rôle lui ACCORDE le geste, comme la Direction peut le faire (écart voulu, daté).
Magasin accorderConsultationRemuneration(Magasin m, {String role = 'admin'}) {
  final col = m.collection('rbac');
  final id = 'RBAC-TEST-REM-$role';
  if (col.parId(id) == null) {
    col.ajouterSansJournal({'id': id, 'role': role, 'statut': 'actif', 'droitsGestes': {gesteRhConsulterRemuneration: true}});
  }
  return m;
}
