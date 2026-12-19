import 'package:flutter/material.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import 'tba_commun.dart';

/// `dash-rh` — « Tableau de bord — Ressources humaines ». Relevé du 07/12/2026 : le rôle RH est ACTIF à la clinique (« compte RH fermé » était faux, hérité de la
/// clinique d'origine) ; le premier regard compte les demandes de congé en attente, et s'ajoutent congés en cours, contrats à échéance proche et badges.
class EcranDashRh extends StatelessWidget with EcranMaquette {
  const EcranDashRh({super.key});

  @override
  String get titre => 'Tableau de bord — Ressources humaines';

  @override
  String get description =>
      'Effectif, plannings, présences, évaluations, primes et masse salariale.';

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    return ListenableBuilder(
      listenable: tbaEcoute(c, ['personnel', 'planning', 'evaluations', 'conges', 'contrats', 'badges']),
      builder: (context, _) {
        final d = tbaRh(
            personnel: tbaActives(c, 'personnel'),
            planning: tbaActives(c, 'planning'),
            auj: c.aujourdhui,
            evaluations: tbaActives(c, 'evaluations'),
            conges: tbaActives(c, 'conges'),
            contrats: tbaActives(c, 'contrats'),
            badges: tbaActives(c, 'badges'));
        return TbaDash(
          premier: d.premier,
          rapides: [
            tbaAccesRapides(c, const [
              ('m10-planning', 'calendar-days', 'Planning & gardes', 'Garde 24h, permanence'),
              ('m10-evaluations', 'clipboard-check', 'Évaluations', '4 critères, barème de sanction'),
              ('m10-primes', 'gift', 'Primes', 'Grille par fonction'),
              ('m11-calcul', 'calculator', 'Calcul de la paie', 'CNSS, ITS, VPS'),
              ('m10-conges', 'plane', 'Congés', 'Demandes et circuit de validation'),
              ('m10-contrats', 'file-clock', 'Contrats', 'Échéances à suivre'),
              ('m10-badges', 'id-card', 'Badges', 'Pointage des agents'),
            ]),
          ],
          kpis: d.kpis,
          sections: [
            tbaCarte('Effectif par fonction', ClassementTba([for (final f in d.parFonction) (f.$1, f.$2)]),
                actions: [tbaLien(c, 'm10-personnel', 'Gérer le personnel', 'arrow-right')]),
            tbaDeuxCartes(
              CarteSigh(
                  titre: 'Répartition du personnel par service',
                  child: GraphiqueAnneau(etiquettes: d.parService.etiquettes, valeurs: d.parService.series.first.donnees)),
              CarteSigh(
                  titre: 'Planning du jour',
                  child: GraphiqueBarres(
                      horizontal: true,
                      hauteur: 240,
                      etiquettes: d.planningDuJour.etiquettes,
                      series: [SerieGraphique('Agents', d.planningDuJour.series.first.donnees)])),
            ),
          ],
        );
      },
    );
  }
}
