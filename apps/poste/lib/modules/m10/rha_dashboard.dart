import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../pil/filtres_tableau_bord.dart';
import '../m9/commun.dart' show ecoute;
import 'rha_commun.dart';
import 'rhe_complements.dart' show RheIndicateursRh;

/// `m10-dashboard` — « Tableau de bord — Ressources humaines » : effectif, plannings, présences, évaluations, primes et masse salariale. Tout est CALCULÉ
/// depuis le personnel et le planning du jour (jamais fourni) ; les règles viennent des notes NS 131 / NS 132 en vigueur.
class EcranDashboardRh extends StatelessWidget with EcranMaquette {
  const EcranDashboardRh({super.key});
  @override
  String get titre => 'Tableau de bord — Ressources humaines';
  @override
  String get description => 'Effectif, plannings, présences, évaluations, primes et masse salariale.';

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    // Filtres avancés et export (Direction, 06/12/2026) : le service, la fonction et la période d'EMBAUCHE bornent le personnel ; le planning du jour suit les agents
    // retenus. Filtre vide = tout le personnel actif, donc les chiffres d'avant.
    return FiltresTableauBord(
        nom: 'tableau-bord-rh',
        titre: 'Tableau de bord — Ressources humaines',
        libellePeriode: 'Période d’embauche',
        ecoute: ecoute(c, ['personnel', 'planning', 'evaluations', 'contrats']),
        axes: (c) {
          final tous = c.magasin.collection('personnel').actives;
          // TYPE DE CONTRAT (Direction, 06/12/2026) : la nature du contrat EN COURS de l'agent (« sans contrat en cours » quand aucun ne court) ; aucune liste écrite ici.
          final contrats = c.magasin.collection('contrats').actives;
          final types = {for (final r in tous) rh2TypeContratEnCours(r['id'], contrats, date: rh2Jour(c.aujourdhui))};
          return [
            tbChoix('service', 'Service', 'Tous les services', tbDistincts(tous, 'service')),
            tbChoix('fonction', 'Fonction', 'Toutes les fonctions', tbDistincts(tous, 'fonction'), etiquette: tbLibelleCode),
            tbChoix('typeContrat', 'Type de contrat', 'Tous les contrats', types, etiquette: (v) => v == rh2SansContrat ? 'Sans contrat en cours' : v),
          ];
        },
        construire: (context, fl, x) {
          final contrats = c.magasin.collection('contrats').actives;
          final p = [
            for (final r in c.magasin.collection('personnel').actives)
              if (fl.dansPeriode(r['dateEmbauche']) && fl.egal('service', r['service']) && fl.egal('fonction', r['fonction']) &&
                  fl.egal('typeContrat', rh2TypeContratEnCours(r['id'], contrats, date: rh2Jour(c.aujourdhui))))
                r
          ];
          final retenus = {for (final r in p) r['id']};
          final jour = [
            for (final v in rhaPlanningDuJour(c.magasin.collection('planning').actives, c.aujourdhui))
              if (!fl.actif || retenus.contains(v['employeId'])) v
          ];
          final parService = rhaParService(p);
          final planning = rhaRepartitionPlanning(jour);
          // CONFIDENTIALITÉ (module RH, lot 4, 24/11/2026) : masse salariale et salaire moyen exigent le geste `rh_consulter_remuneration` ; sans lui, « Masqué » (jamais zéro).
          final remuneration = voitRemunerationAgent(c);
          final kpis = [
            for (final k in rhaKpisDashboard(p, jour, c.aujourdhui, evaluations: c.magasin.collection('evaluations').actives))
              remuneration || (k.libelle != 'Masse salariale (base)' && k.libelle != 'Salaire moyen') ? k : RhaKpi(k.libelle, 'Masqué', ton: k.ton)
          ];
          for (final e in rhaEffectifParFonction(p)) {
            x.ligne('Effectif par fonction', e.libelle, e.valeur);
          }
          x.serie('Répartition par service', [for (final s in parService) s.service], 'Effectif', [for (final s in parService) s.effectif]);
          // La masse salariale ne sort que pour qui a le droit de la lire (geste `rh_consulter_remuneration`) : sinon elle n'est pas dans l'export non plus.
          if (remuneration) x.serie('Masse salariale par service', [for (final s in parService) s.service], 'Masse salariale', [for (final s in parService) s.masse]);
          x.serie('Planning du jour', [for (final s in planning) s.libelle], 'Agents', [for (final s in planning) s.nombre]);
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SectionSigh(
              titre: 'Accès rapides',
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: RaccourcisSigh(aller: c.aller, items: const [
                  RaccourciDef(id: 'm10-planning', icone: LucideIcons.calendarDays, libelle: 'Planning & gardes', detail: 'Garde 24h, permanence, repos'),
                  RaccourciDef(id: 'm10-evaluations', icone: LucideIcons.clipboardCheck, libelle: 'Évaluations', detail: 'Barème d’évaluation'),
                  RaccourciDef(id: 'm10-primes', icone: LucideIcons.gift, libelle: 'Primes', detail: 'Grille des primes'),
                  RaccourciDef(id: 'm11-calcul', icone: LucideIcons.calculator, libelle: 'Calcul de la paie', detail: 'CNSS, ITS, VPS'),
                ]),
              ),
            ),
            const SizedBox(height: 16),
            KpiGrilleSigh(
                kpis: x.kpis(rhaKpisW(kpis, const [
              LucideIcons.usersRound,
              LucideIcons.banknote,
              LucideIcons.calculator,
              LucideIcons.award,
              LucideIcons.moon,
              LucideIcons.sun,
              LucideIcons.bed,
              LucideIcons.clipboardCheck,
            ]))),
            const SizedBox(height: 16),
            rhaCartes([
              CarteSigh(
                  titre: 'Effectif par fonction',
                  child: RhaClassement([for (final x in rhaEffectifParFonction(p)) (libelle: x.libelle, valeur: x.valeur, rouge: false)])),
              CarteSigh(
                  titre: 'Répartition par service',
                  child: GraphiqueAnneau(etiquettes: [for (final x in parService) x.service], valeurs: [for (final x in parService) x.effectif])),
            ]),
            const SizedBox(height: 16),
            rhaCartes([
              CarteSigh(
                  titre: 'Masse salariale par service',
                  child: !remuneration
                      ? const MentionRemunerationReservee()
                      : sommeOuNul(p.map((e) => e['salaireBase'])) == null
                      ? const Text('Aucun salaire de base renseigné : la masse salariale par service n’est pas calculable.', key: Key('rha:masse:vide'))
                      : GraphiqueBarres(
                          horizontal: true,
                          hauteur: 320,
                          etiquettes: [for (final x in parService) x.service],
                          series: [SerieGraphique('Masse salariale', [for (final x in parService) x.masse])])),
              CarteSigh(
                  titre: 'Planning du jour',
                  child: GraphiqueAnneau(etiquettes: [for (final x in planning) x.libelle], valeurs: [for (final x in planning) x.nombre])),
            ]),
            const SizedBox(height: 16),
            SectionSigh(
                titre: 'Règles métier en vigueur',
                child: MiniTableauSigh(colonnes: [
                  ColonneMini('Objet', (n) => '${n['objet']}'),
                  ColonneMini('Version', (n) => 'v${n['version']}'),
                  ColonneMini('Date d’effet', (n) => rhaDateFR(n['dateEffet'])),
                  ColonneMini('Statut', (n) => '${n['statut']}', rendu: (n) => BadgeSigh('${n['statut']}', ton: TonSigh.succes)),
                  ColonneMini('Signataire', (n) => '${n['signataire']}'),
                ], lignes: [
                  for (final n in [admNs131, admNs132])
                    {'objet': n.objet, 'version': n.version, 'dateEffet': n.dateEffet, 'statut': n.statut, 'signataire': paiSignataireLibelle(c.magasin.collection('personnel').actives, PaiQualite.directeurMedical, n.signataire)}
                ])),
            // SUIVI DU MOIS ET ÉCHÉANCES (Direction, 06/12/2026) : sexe, absentéisme, gardes planifiées contre réalisées, contrats à échéance, congés en attente.
            const SizedBox(height: 16),
            const RheIndicateursRh(),
          ]);
        });
  }
}
