import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import 'tbb_commun.dart';

/// Tableau de bord de poste du Responsable Maternité (sage-femme), rôle créé le 10/11/2026 (décision de la Direction de Baguidi). Lecture seule.
/// Les règles de lecture sont au domaine (`tbb_regles.dart`). Les tableaux des Responsables Radiologie et Assurance sont dans `tbb_radiologie.dart` et
/// `tbb_assurance.dart` (demande de la Direction du 25/11/2026).

// ---------------------------------------------------------------------------------------------------------------------------------------------
// dash-sage-femme — le poste de la maternité : la même lecture que `dash-maternite`, avec ce que le profil ne voit pas.
// ---------------------------------------------------------------------------------------------------------------------------------------------

class EcranDashSageFemme extends StatelessWidget with EcranMaquette {
  const EcranDashSageFemme({super.key});

  @override
  String get titre => 'Tableau de bord — Responsable Maternité';

  @override
  String get description => 'Travail en cours, termes proches, grossesses à risque et activité de la maternité — sans finance.';

  @override
  Widget build(BuildContext context) => TableauTbb(
        collections: const ['dossiersObstetricaux', 'partogrammes', 'accouchements', 'naissances'],
        construire: (c) => TbbDisposition(
          releve: tbbMaternite(
              dossiers: lire(c, 'dossiersObstetricaux'),
              partogrammes: lire(c, 'partogrammes'),
              accouchements: lire(c, 'accouchements'),
              naissances: lire(c, 'naissances'),
              auj: c.aujourdhui),
          raccourcis: [
            raccourci('m4-partogramme', 'activity', 'Partogrammes', 'Travail en cours'),
            raccourci('m4-dossier-obstetrical', 'folder-open', 'Dossiers obstétricaux', 'Le cahier de la parturiente'),
            raccourci('m4-cpn', 'stethoscope', 'Consultations prénatales', 'Grille CPN'),
            raccourci('m4-accouchements', 'baby', 'Accouchements', 'Registre et délivrance'),
          ],
          parcours: const [
            ParcoursDef('Suivre une grossesse jusqu’à l’accouchement', 'baby', action: 'Dossiers obstétricaux', detail: 'Le cahier est ouvert à la première CPN.', [
              EtapeDef('Ouvrir le dossier obstétrical', ecran: 'm4-dossier-obstetrical'),
              EtapeDef('Tenir les consultations prénatales', ecran: 'm4-cpn'),
              EtapeDef('Suivre le travail au partogramme', ecran: 'm4-partogramme'),
              EtapeDef('Enregistrer l’accouchement et le nouveau-né', ecran: 'm4-accouchements'),
              EtapeDef('Surveiller les suites de couches', ecran: 'm4-cpon'),
            ]),
          ],
          sections: const [
            CarteSigh(
                titre: 'Ce que votre profil ne voit pas',
                child: NoteSigh(
                    'La maternité (M4) est votre module : vous y écrivez. Les dossiers patients et les consultations se lisent sans se modifier, et vous ne lisez '
                    'que les résultats d’analyses de votre secteur — pas ceux demandés par la chirurgie. Aucun accès financier : ni caisse, ni assurances, ni '
                    'comptabilité.',
                    icone: LucideIcons.shield)),
          ],
        ),
      );
}
