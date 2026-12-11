import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/service_parametres.dart' show seuilClinique;
import '../../donnees/tarifs_poste.dart';
import '../../impression/apercu.dart';
import '../../impression/piece.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import 'pil_commun.dart';
import 'pil_filtres_stats.dart';

/// Les statistiques CLINIQUES du pilotage : m5-stats-examens, m2-stats-echographie (imagerie médicale), m2-stats-consultations, m3-stats-bloc,
/// m3-stats-hospitalisations, m4-stats-maternite. Tout est CALCULÉ depuis les registres (jamais fourni) par `pilotage/pil_stats.dart` du domaine, rejoué
/// sur les vecteurs des écrans réels de la maquette ; l'écran peint la vue et ne recalcule rien.

/// Une carte de graphique cherchée par son titre dans la vue ; absente (aucune donnée), elle dit pourquoi au lieu de disparaître.
Widget _carteGraphique(PilVue v, String titre, String vide, IconData icone, {double hauteur = 260}) {
  PilGraphique? g;
  for (final x in v.graphiques) {
    if (x.titre == titre) g = x;
  }
  return CarteSigh(titre: titre, child: g != null ? pilGraphique(g, hauteur: hauteur) : VideSigh(vide, icone: icone));
}

/// Le nombre de fiches par valeur d'un champ, du plus fréquent au moins fréquent (une valeur vide est comptée « Non renseigné »).
List<(String, num)> _compter(Iterable<Map<String, Object?>> rows, String champ) {
  final m = <String, int>{};
  for (final r in rows) {
    final k = pilVrai(r[champ]) ? '${r[champ]}' : 'Non renseigné';
    m[k] = (m[k] ?? 0) + 1;
  }
  final l = <(String, num)>[for (final e in m.entries) (e.key, e.value)];
  l.sort((a, b) => b.$2.compareTo(a.$2));
  return l;
}

// =====================================================================================================================================================
// m5-stats-examens
// =====================================================================================================================================================

/// `m5-stats-examens` — « Statistiques des examens » : les examens du laboratoire selon PLUSIEURS AXES (service demandeur, sexe, tranche d'âge, interne ou
/// externe, plage de dates). Chaque axe est un FILTRE : les compteurs, les graphiques et le tableau se recalculent sur la population filtrée, jamais fournis.
class EcranStatsExamens extends StatefulWidget with EcranMaquette {
  const EcranStatsExamens({super.key});

  @override
  String get titre => 'Statistiques des examens';

  @override
  String get description => 'Les examens du laboratoire selon plusieurs axes : service demandeur, âge, sexe, période, interne ou externe.';

  @override
  String get regle =>
      'La demande écrite du laboratoire : « les statistiques des examens selon plusieurs axes ». Chaque axe est un filtre — les compteurs, les graphiques et le tableau se recalculent sur la population filtrée, jamais fournis. Le périmètre suit le RBAC du manifeste.';

  @override
  State<EcranStatsExamens> createState() => _EtatStatsExamens();
}

class _EtatStatsExamens extends State<EcranStatsExamens> {
  ControleurFormulaire? _f;

  ControleurFormulaire _creer(List<String> services) => ControleurFormulaire([
        const ChampDef(nom: 'du', libelle: 'Du', type: TypeChamp.date),
        const ChampDef(nom: 'au', libelle: 'Au', type: TypeChamp.date),
        ChampDef(nom: 'service', libelle: 'Service demandeur', type: TypeChamp.select, options: [
          const OptionChamp('', 'Tous les services'),
          for (final s in services) OptionChamp(s),
        ]),
        const ChampDef(nom: 'sexe', libelle: 'Sexe', type: TypeChamp.select, options: [
          OptionChamp('', 'Deux sexes'),
          OptionChamp('F', 'Féminin'),
          OptionChamp('M', 'Masculin'),
        ]),
        ChampDef(nom: 'age', libelle: 'Tranche d’âge', type: TypeChamp.select, options: [
          const OptionChamp('', 'Tous les âges'),
          for (final t in pilTranchesAgeExamens) OptionChamp(t.$1, t.$2),
        ]),
        const ChampDef(nom: 'origine', libelle: 'Origine', type: TypeChamp.select, options: [
          OptionChamp('', 'Internes et externes'),
          OptionChamp('interne', 'Patients internes'),
          OptionChamp('externe', 'Patients externes'),
        ]),
      ]);

  @override
  void dispose() {
    _f?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    _f ??= _creer(pilServicesExamens(pilActives(c, 'demandesAnalyses')));
    final f = _f!;
    return ListenableBuilder(
      listenable: Listenable.merge([pilEcoute(c, ['demandesAnalyses', 'patients']), f]),
      builder: (context, _) {
        final dem = pilActives(c, 'demandesAnalyses'), pat = pilActives(c, 'patients');
        final filtre = PilFiltreExamens(
            du: pilBorne(f, 'du'), au: pilBorne(f, 'au'), service: pilBorne(f, 'service'), sexe: pilBorne(f, 'sexe'), age: pilBorne(f, 'age'), origine: pilBorne(f, 'origine'));
        final v = pilStatsExamens(dem, pat, filtre, c.aujourdhui);
        final detail = pilDetailExamens(pilExamensRetenus(dem, pat, filtre, c.aujourdhui));
        return pilPile([
          pilBandeau(f, const ['du', 'au', 'service', 'sexe', 'age', 'origine'], colonnes: 6),
          pilKpis(v.kpis, const [LucideIcons.flaskConical, LucideIcons.fileCheck2, LucideIcons.siren, LucideIcons.userPlus]),
          pilDeux(
              _carteGraphique(v, 'Par section d’examen', 'Aucun examen dans la population filtrée.', LucideIcons.flaskConical),
              _carteGraphique(v, 'Par service demandeur', 'Aucun service à compter.', LucideIcons.building2)),
          _carteGraphique(v, 'Par tranche d’âge', '', LucideIcons.chartColumn, hauteur: 220),
          TableauSigh(
            titre: 'Détail par examen',
            taillePage: 15,
            nomExport: 'stats-examens',
            messageVide: 'Rien à compter sur ces axes.',
            lignes: [for (final d in detail) {'examen': d.$1, 'compte': d.$2}],
            colonnes: [
              const ColonneTableau(cle: 'examen', libelle: 'Examen'),
              ColonneTableau(cle: 'compte', libelle: 'Demandes', droite: true, texte: (r) => nombre(r['compte'])),
            ],
          ),
          pilSource('Registre demandesAnalyses du magasin — recalculé à chaque filtre. Les axes sont ceux de la demande écrite du laboratoire (reunions/).'),
        ]);
      },
    );
  }
}

// =====================================================================================================================================================
// m2-stats-echographie
// =====================================================================================================================================================

/// `m2-stats-echographie` — « Statistiques de l'imagerie médicale » : examens par type, par mois, délais et part obstétricale, calculés depuis les
/// demandes et les comptes rendus. Un indicateur à zéro se lit : il dit qu'aucun registre ne porte la donnée, pas que l'activité n'existe pas.
class EcranStatsImagerie extends StatefulWidget with EcranMaquette {
  const EcranStatsImagerie({super.key});

  @override
  String get titre => 'Statistiques de l’imagerie médicale';

  @override
  String get description => 'Activité d’imagerie calculée depuis les registres : examens par type, par mois, délais et part obstétricale.';

  @override
  String get regle =>
      'Les chiffres sont calculés depuis les demandes et les comptes rendus — jamais fournis. Un indicateur à zéro se lit : il dit qu’aucun registre ne porte la donnée, pas que l’activité n’existe pas.';

  @override
  State<EcranStatsImagerie> createState() => _EtatStatsImagerie();
}

class _EtatStatsImagerie extends State<EcranStatsImagerie> {
  ControleurFormulaire? _f;
  static const _noms = ['periode', 'du', 'au', 'sexe', 'age', 'modalite'];

  @override
  void dispose() {
    _f?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    if (_f == null) {
      final modalites = pilClesTriees({for (final r in pilActives(c, 'demandesImagerie')) if (pilVrai(r['modalite'])) '${r['modalite']}'});
      _f = pilControleurAvance(extras: [pilChampChoix('modalite', 'Modalité', 'Toutes les modalités', modalites, etiquette: pilLibelleModalite)]);
      pilLierPeriode(_f!, () => c.aujourdhui);
    }
    final f = _f!;
    return ListenableBuilder(
      listenable: Listenable.merge([pilEcoute(c, ['demandesImagerie', 'resultatsImagerie', 'patients']), f]),
      builder: (context, _) {
        final du = pilBorne(f, 'du'), au = pilBorne(f, 'au'), mod = pilBorne(f, 'modalite');
        final axes = pilAxes(f);
        final pats = pilParPatient(pilActives(c, 'patients'));
        bool retenue(Map<String, Object?> r, String date) =>
            pilDansPlage(r[date], du, au) && (mod.isEmpty || r['modalite'] == mod) && pilPatientRetenu(r, pats, axes, c.aujourdhui);
        final dem = [for (final r in pilActives(c, 'demandesImagerie')) if (retenue(r, 'dateHeure')) r];
        final cr = [for (final r in pilActives(c, 'resultatsImagerie')) if (retenue(r, 'date')) r];
        final v = pilStatsImagerie(dem, cr, delaiAberrationJours: seuilClinique(c.magasin, pilCleDelaiAberrationImagerie, c.aujourdhui));
        return pilPile([
          pilBandeauAvance(f, _noms, commandes: [pilBoutonExportVue(context, nom: 'stats-imagerie', titre: 'Statistiques de l’imagerie médicale', vue: () => v)]),
          pilKpis(v.kpis, const [LucideIcons.scanLine, LucideIcons.fileCheck2, LucideIcons.baby, LucideIcons.clock]),
          pilDeux(
              _carteGraphique(v, 'Examens par type', 'Aucun compte rendu à compter.', LucideIcons.scanLine),
              _carteGraphique(v, 'Évolution mensuelle', 'Aucun mois à tracer.', LucideIcons.calendar)),
          pilDeux(
              CarteSigh(
                  titre: 'Par tranche d’âge du patient',
                  child: cr.isEmpty
                      ? const VideSigh('Aucun compte rendu sur ces axes.', icone: LucideIcons.chartColumn)
                      : pilGraphique(pilGraphParTranche(cr, pats, c.aujourdhui, 'Comptes rendus', 'Par tranche d’âge du patient'), hauteur: 220)),
              CarteSigh(
                  titre: 'Par modalité',
                  child: cr.isEmpty ? const VideSigh('Aucun compte rendu sur ces axes.', icone: LucideIcons.scanLine) : PilClassementSigh([for (final e in _compter(cr, 'modalite')) (pilLibelleModalite(e.$1), e.$2)]))),
          CarteSigh(
              titre: 'Par réalisateur — le pied des pièces réelles porte « Réalisé par »',
              child: PilClassementSigh(v.classements.first.items)),
          TableauSigh(
            titre: 'Détail des comptes rendus',
            taillePage: 15,
            nomExport: 'stats-imagerie-detail',
            messageVide: 'Aucun compte rendu sur ces axes.',
            lignes: [
              for (final r in cr)
                {
                  'date': pilJour(r['date']),
                  'patient': '${r['patientCode'] ?? ''}',
                  'examen': '${r['examen'] ?? ''}',
                  'modalite': pilLibelleModalite('${r['modalite'] ?? ''}'),
                  'realisateur': '${r['realisateur'] ?? ''}',
                  'statut': '${r['statut'] ?? ''}',
                }
            ],
            colonnes: const [
              ColonneTableau(cle: 'date', libelle: 'Date'),
              ColonneTableau(cle: 'patient', libelle: 'Dossier'),
              ColonneTableau(cle: 'examen', libelle: 'Examen'),
              ColonneTableau(cle: 'modalite', libelle: 'Modalité'),
              ColonneTableau(cle: 'realisateur', libelle: 'Réalisé par'),
              ColonneTableau(cle: 'statut', libelle: 'Statut'),
            ],
          ),
          pilSource('Registres demandesImagerie et resultatsImagerie du magasin — indicateurs recalculés à chaque filtre.'),
        ]);
      },
    );
  }
}

// =====================================================================================================================================================
// m2-stats-consultations
// =====================================================================================================================================================

/// `m2-stats-consultations` — « Statistiques des consultations » : par praticien (et son service à l'organigramme), par type, dans le temps. Le « secteur »
/// affiché est le service du praticien à l'organigramme : la consultation ne porte pas de secteur propre, et l'écran le dit plutôt que d'inventer une donnée.
class EcranStatsConsultations extends StatefulWidget with EcranMaquette {
  const EcranStatsConsultations({super.key});

  @override
  String get titre => 'Statistiques des consultations';

  @override
  String get description => 'L’activité de consultation par praticien, par type et dans le temps — calculée depuis le registre.';

  @override
  String get regle =>
      'Par praticien et par type, depuis le registre des consultations. Le « secteur » affiché est le service du praticien à l’organigramme — la consultation ne porte pas de secteur propre, et l’écran le dit plutôt que d’inventer une donnée. Seules les consultations qui ont eu lieu (en cours, terminées) sont comptées : les rendez-vous planifiés ou reportés s’affichent à part, les non honorés sont annoncés sous le volume.';

  @override
  State<EcranStatsConsultations> createState() => _EtatStatsConsultations();
}

class _EtatStatsConsultations extends State<EcranStatsConsultations> {
  ControleurFormulaire? _f;
  static const _noms = ['periode', 'du', 'au', 'sexe', 'age', 'praticien', 'type'];

  @override
  void dispose() {
    _f?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    if (_f == null) {
      final reg = pilActives(c, 'consultations');
      _f = pilControleurAvance(extras: [
        pilChampChoix('praticien', 'Praticien', 'Tous les praticiens', pilClesTriees({for (final r in reg) if (pilVrai(r['medecin'])) '${r['medecin']}'})),
        pilChampChoix('type', 'Type de consultation', 'Tous les types', pilClesTriees({for (final r in reg) if (pilVrai(r['type'])) '${r['type']}'})),
      ]);
      pilLierPeriode(_f!, () => c.aujourdhui);
    }
    final f = _f!;
    return ListenableBuilder(
      listenable: Listenable.merge([pilEcoute(c, ['consultations', 'personnel', 'patients']), f]),
      builder: (context, _) {
        final du = pilBorne(f, 'du'), au = pilBorne(f, 'au'), prat = pilBorne(f, 'praticien'), type = pilBorne(f, 'type');
        final axes = pilAxes(f);
        final pats = pilParPatient(pilActives(c, 'patients'));
        final retenues = [
          for (final r in pilActives(c, 'consultations'))
            if ((prat.isEmpty || r['medecin'] == prat) && (type.isEmpty || r['type'] == type) && pilPatientRetenu(r, pats, axes, c.aujourdhui)) r
        ];
        final v = pilStatsConsultations(retenues, pilActives(c, 'personnel'), du, au, c.aujourdhui);
        final dansPlage = [for (final r in retenues) if (pilDansPlage(r['date'], du, au)) r];
        return pilPile([
          pilBandeauAvance(f, _noms, commandes: [pilBoutonExportVue(context, nom: 'stats-consultations', titre: 'Statistiques des consultations', vue: () => v)]),
          // Direction, 01/12/2026 : quatre cartes, jamais cinq (la cinquième, « Rendez-vous planifiés, non encore honorés », retombait seule sur une 2e rangée).
          pilKpis(v.kpis.take(4).toList(), const [LucideIcons.stethoscope, LucideIcons.calendar, LucideIcons.users, LucideIcons.house]),
          CarteSigh(titre: 'Par praticien — et son service à l’organigramme', child: PilClassementSigh(v.classements.first.items)),
          pilDeux(
              _carteGraphique(v, 'Par type', '', LucideIcons.chartColumn),
              _carteGraphique(v, 'Évolution mensuelle', '', LucideIcons.calendar, hauteur: 240)),
          CarteSigh(
              titre: 'Par tranche d’âge du patient',
              child: dansPlage.isEmpty
                  ? const VideSigh('Aucune consultation sur ces axes.', icone: LucideIcons.chartColumn)
                  : pilGraphique(pilGraphParTranche(dansPlage, pats, c.aujourdhui, 'Consultations', 'Par tranche d’âge du patient'), hauteur: 220)),
          TableauSigh(
            titre: 'Détail des consultations',
            taillePage: 15,
            nomExport: 'stats-consultations-detail',
            messageVide: 'Aucune consultation sur ces axes.',
            lignes: [
              for (final r in dansPlage)
                {
                  'date': pilJour(r['date']),
                  'patient': '${r['patientCode'] ?? ''}',
                  'medecin': '${r['medecin'] ?? ''}',
                  'type': '${r['type'] ?? ''}',
                  'specialite': '${r['specialiteLibelle'] ?? ''}',
                  'statut': '${r['statut'] ?? ''}',
                }
            ],
            colonnes: const [
              ColonneTableau(cle: 'date', libelle: 'Date'),
              ColonneTableau(cle: 'patient', libelle: 'Dossier'),
              ColonneTableau(cle: 'medecin', libelle: 'Praticien'),
              ColonneTableau(cle: 'type', libelle: 'Type'),
              ColonneTableau(cle: 'specialite', libelle: 'Spécialité'),
              ColonneTableau(cle: 'statut', libelle: 'Statut'),
            ],
          ),
          pilSource(v.notes.first),
        ]);
      },
    );
  }
}

// =====================================================================================================================================================
// m3-stats-bloc
// =====================================================================================================================================================

/// `m3-stats-bloc` — « Statistiques du bloc & de l'anesthésie » : comptes rendus opératoires, d'anesthésie et CPA. Les interventions SANS CPA sont comptées —
/// signalées, jamais bloquées : l'urgence n'attend pas une fiche. Un incident per-opératoire compte dès qu'il est NOMMÉ.
class EcranStatsBloc extends StatefulWidget with EcranMaquette {
  const EcranStatsBloc({super.key});

  @override
  String get titre => 'Statistiques du bloc & de l’anesthésie';

  @override
  String get description => 'Comptes rendus opératoires, comptes rendus d’anesthésie et CPA — calculés depuis les registres du bloc.';

  @override
  String get regle =>
      'Les interventions sans CPA sont comptées — signalées, jamais bloquées : l’urgence n’attend pas une fiche. Un incident per-opératoire compte dès qu’il est nommé — « aucun incident » s’écrit et ne compte pas.';

  @override
  State<EcranStatsBloc> createState() => _EtatStatsBloc();
}

class _EtatStatsBloc extends State<EcranStatsBloc> {
  ControleurFormulaire? _f;
  static const _noms = ['periode', 'du', 'au', 'sexe', 'age', 'operateur', 'technique'];

  @override
  void dispose() {
    _f?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    if (_f == null) {
      final cros = pilActives(c, 'crOperatoires');
      final techniques = {
        for (final r in [...pilActives(c, 'crAnesthesie'), ...pilActives(c, 'cpa')]) if (pilVrai(r['technique'])) '${r['technique']}'
      };
      _f = pilControleurAvance(extras: [
        pilChampChoix('operateur', 'Opérateur (comptes rendus opératoires)', 'Tous les opérateurs', pilClesTriees({for (final r in cros) if (pilVrai(r['operateur'])) '${r['operateur']}'})),
        pilChampChoix('technique', 'Technique d’anesthésie (CRA et CPA)', 'Toutes les techniques', pilClesTriees(techniques)),
      ]);
      pilLierPeriode(_f!, () => c.aujourdhui);
    }
    final f = _f!;
    return ListenableBuilder(
      listenable: Listenable.merge([pilEcoute(c, ['crOperatoires', 'crAnesthesie', 'cpa', 'patients']), f]),
      builder: (context, _) {
        final du = pilBorne(f, 'du'), au = pilBorne(f, 'au'), op = pilBorne(f, 'operateur'), tech = pilBorne(f, 'technique');
        final axes = pilAxes(f);
        final pats = pilParPatient(pilActives(c, 'patients'));
        bool patient(Map<String, Object?> r) => pilPatientRetenu(r, pats, axes, c.aujourdhui);
        final cros = [for (final r in pilActives(c, 'crOperatoires')) if ((op.isEmpty || r['operateur'] == op) && patient(r)) r];
        final cras = [for (final r in pilActives(c, 'crAnesthesie')) if ((tech.isEmpty || r['technique'] == tech) && patient(r)) r];
        final cpas = [for (final r in pilActives(c, 'cpa')) if ((tech.isEmpty || r['technique'] == tech) && patient(r)) r];
        final v = pilStatsBloc(cros, cras, cpas, du, au);
        final dansPlage = [for (final r in cros) if (pilDansPlage(r['dateOperation'], du, au)) r];
        return pilPile([
          pilBandeauAvance(f, _noms, commandes: [pilBoutonExportVue(context, nom: 'stats-bloc', titre: 'Statistiques du bloc & de l’anesthésie', vue: () => v)]),
          pilKpis(v.kpis.take(4).toList(), const [LucideIcons.scissors, LucideIcons.syringe, LucideIcons.stethoscope, LucideIcons.shieldAlert]),
          CarteSigh(
              titre: 'Interventions par opérateur',
              child: v.classements.isNotEmpty
                  ? PilClassementSigh(v.classements.first.items)
                  : const VideSigh('Aucun compte rendu opératoire au registre.', icone: LucideIcons.scissors)),
          pilDeux(
              _carteGraphique(v, 'Anesthésies par technique', 'Aucun compte rendu d’anesthésie.', LucideIcons.syringe, hauteur: 220),
              _carteGraphique(v, 'Conclusions des CPA', 'Aucune CPA au registre.', LucideIcons.stethoscope, hauteur: 220)),
          pilDeux(
              CarteSigh(
                  titre: 'Interventions par mois',
                  child: dansPlage.isEmpty
                      ? const VideSigh('Aucune intervention sur ces axes.', icone: LucideIcons.calendar)
                      : pilGraphique(pilGraphParMois(dansPlage, 'dateOperation', 'Interventions', 'Interventions par mois'), hauteur: 220)),
              CarteSigh(
                  titre: 'Par tranche d’âge du patient',
                  child: dansPlage.isEmpty
                      ? const VideSigh('Aucune intervention sur ces axes.', icone: LucideIcons.chartColumn)
                      : pilGraphique(pilGraphParTranche(dansPlage, pats, c.aujourdhui, 'Interventions', 'Par tranche d’âge du patient'), hauteur: 220))),
          // Quatre cartes au plus par écran (Direction, 07/12/2026) : les indicateurs suivants se lisent en synthèse.
          pilSynthese(v.kpis.skip(4).toList()),
          TableauSigh(
            titre: 'Détail des interventions',
            taillePage: 15,
            nomExport: 'stats-bloc-detail',
            messageVide: 'Aucune intervention sur ces axes.',
            lignes: [
              for (final r in dansPlage)
                {
                  'date': pilJour(r['dateOperation']),
                  'patient': '${r['patientCode'] ?? ''}',
                  'intervention': '${r['intervention'] ?? ''}',
                  'operateur': '${r['operateur'] ?? ''}',
                  'anesthesiste': '${r['anesthesiste'] ?? ''}',
                  'anesthesie': '${r['anesthesie'] ?? ''}',
                }
            ],
            colonnes: const [
              ColonneTableau(cle: 'date', libelle: 'Date'),
              ColonneTableau(cle: 'patient', libelle: 'Dossier'),
              ColonneTableau(cle: 'intervention', libelle: 'Intervention'),
              ColonneTableau(cle: 'operateur', libelle: 'Opérateur'),
              ColonneTableau(cle: 'anesthesiste', libelle: 'Anesthésiste'),
              ColonneTableau(cle: 'anesthesie', libelle: 'Anesthésie'),
            ],
          ),
          pilSource('Registres crOperatoires, crAnesthesie et cpa du magasin.'),
        ]);
      },
    );
  }
}

// =====================================================================================================================================================
// m3-stats-hospitalisations
// =====================================================================================================================================================

/// `m3-stats-hospitalisations` — « Statistiques des hospitalisations » : séjours, durée moyenne, occupation des lits et motifs d'admission. La durée moyenne
/// de séjour ne se calcule que sur les séjours TERMINÉS (un séjour en cours est toujours plus court que ce qu'il sera) ; le taux d'occupation se lit à une
/// DATE, quand la durée se lit sur une PÉRIODE.
class EcranStatsHospitalisations extends StatefulWidget with EcranMaquette {
  const EcranStatsHospitalisations({super.key});

  @override
  String get titre => 'Statistiques des hospitalisations';

  @override
  String get description => 'Séjours, durée moyenne, occupation des lits et motifs d’admission — calculés depuis le registre.';

  @override
  String get regle =>
      'La durée moyenne de séjour ne se calcule que sur les séjours TERMINÉS : un séjour en cours est toujours plus court que ce qu’il sera, et l’inclure abaisserait la moyenne sans que rien ne le signale. Le taux d’occupation rapporte les lits occupés au parc réel des chambres — il se lit à une DATE, quand la durée se lit sur une PÉRIODE.';

  @override
  State<EcranStatsHospitalisations> createState() => _EtatStatsHospitalisations();
}

class _EtatStatsHospitalisations extends State<EcranStatsHospitalisations> {
  ControleurFormulaire? _fn;
  ControleurFormulaire get _f => _fn!;
  static const _noms = ['periode', 'du', 'au', 'sexe', 'age', 'chambre', 'sejour'];

  @override
  void dispose() {
    _fn?.dispose();
    super.dispose();
  }

  void _etat(BuildContext ctx, ContexteEcran c, PilHospitalisations h) {
    final du = pilBorne(_f, 'du'), au = pilBorne(_f, 'au');
    ColonneEtat n(String l, num Function(Map<String, Object?>) k) =>
        ColonneEtat(libelle: l, valeur: (r) => nombre(k(r)), droite: true, somme: k);
    afficherApercu(
        ctx,
        PieceA4(
          titre: 'Statistiques des hospitalisations',
          sousTitre: 'Période : ${du.isNotEmpty ? dateFR(DateTime.parse(du)) : 'origine'} au ${au.isNotEmpty ? dateFR(DateTime.parse(au)) : dateFR(c.aujourdhui)}',
          reference: PieceA4.reference_(c.aujourdhui, ImpressionPoste.prochainNumero()),
          utilisateur: acteur(c).nom,
          edite: c.aujourdhui,
          cartouche: pilCartoucheHospitalisations(h, du, au),
          blocs: [
            BlocTableau(TableauEtat(colonnes: [
              ColonneEtat(libelle: 'Type de chambre', valeur: (r) => '${r['type']}'),
              ColonneEtat(libelle: 'Prix de journée', valeur: (r) => moneyOu(r['tarif'], '—', false), droite: true),
              n('Séjours', (r) => r['sejours'] as num),
              n('Journées', (r) => r['journees'] as num),
              ColonneEtat(libelle: 'Durée moyenne', valeur: (r) => '${pilTexteNombre(r['dms'] as num)} j', droite: true),
              ColonneEtat(libelle: 'Produit théorique', valeur: (r) => money(r['produit'], avecDevise: false), droite: true, somme: (r) => r['produit'] as num),
            ], lignes: [
              for (final r in h.parType)
                {'type': r.type, 'tarif': r.tarif, 'sejours': r.sejours, 'journees': r.journees, 'dms': r.dms, 'produit': r.produit}
            ])),
            const BlocTexte(
                'La durée moyenne ne porte que sur les séjours TERMINÉS : un séjour en cours est toujours plus court que ce qu’il sera. Le produit théorique applique le prix de journée aux journées constatées — il ne remplace pas la facturation réelle.',
                italique: true),
          ],
          signatures: const [Signature('Le Directeur Médical', qualite: PaiQualite.directeurMedical), Signature('La Direction', qualite: PaiQualite.daf)],
        ));
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    if (_fn == null) {
      _fn = pilControleurAvance(extras: [
        pilChampChoix('chambre', 'Type de chambre', 'Tous les types', pilClesTriees({for (final r in pilActives(c, 'admissions')) if (pilVrai(r['typeChambre'])) '${r['typeChambre']}'})),
        const ChampDef(nom: 'sejour', libelle: 'Séjour', type: TypeChamp.select, options: [
          OptionChamp('', 'En cours et terminés'),
          OptionChamp('encours', 'En cours'),
          OptionChamp('termine', 'Terminés'),
        ]),
      ]);
      pilLierPeriode(_fn!, () => c.aujourdhui);
    }
    return ListenableBuilder(
      listenable: Listenable.merge([pilEcoute(c, ['admissions', 'patients']), _f]),
      builder: (context, _) {
        final du = pilBorne(_f, 'du'), au = pilBorne(_f, 'au'), chambre = pilBorne(_f, 'chambre'), sejour = pilBorne(_f, 'sejour');
        final axes = pilAxes(_f);
        final pats = pilParPatient(pilActives(c, 'patients'));
        final adm = [
          for (final r in pilActives(c, 'admissions'))
            if ((chambre.isEmpty || r['typeChambre'] == chambre) &&
                (sejour.isEmpty || (sejour == 'encours') == !pilVrai(r['dateSortie'])) &&
                pilPatientRetenu(r, pats, axes, c.aujourdhui))
              r
        ];
        final h = pilStatsHospitalisations(adm, du, au, c.aujourdhui, refMois: c.aujourdhui, tarifsJournee: TarifsPoste.tarifsJournee(c.magasin, aujourdhui: c.aujourdhui));
        final v = h.vue;
        final dansPlage = [for (final r in adm) if (pilDansPlage(r['dateEntree'], du, au)) r];
        int? jours(Map<String, Object?> r) {
          final a = DateTime.tryParse(pilJour(r['dateEntree'])), b = pilVrai(r['dateSortie']) ? DateTime.tryParse(pilJour(r['dateSortie'])) : c.aujourdhui;
          return a == null || b == null ? null : b.difference(a).inDays;
        }

        return pilPile([
          pilBandeauAvance(_f, _noms, commandes: [pilBoutonExportVue(context, nom: 'stats-hospitalisations', titre: 'Statistiques des hospitalisations', vue: () => v)]),
          // Direction, 01/12/2026 : quatre cartes, jamais six (« Séjours terminés » et « Séjours en cours » ne s’affichent plus ; les calculs restent).
          pilKpis([for (final i in const [0, 2, 3, 5]) if (i < v.kpis.length) v.kpis[i]], const [LucideIcons.bedDouble, LucideIcons.calendarDays, LucideIcons.timer, LucideIcons.layoutGrid]),
          pilCarteTable(v.tables[0], titre: 'Par type de chambre'),
          pilDeux(
              _carteGraphique(v, 'Diagnostics d’entrée les plus fréquents', 'Aucun séjour sur la période.', LucideIcons.bedDouble, hauteur: 240),
              _carteGraphique(v, 'Séjours par mois', '', LucideIcons.calendar, hauteur: 240)),
          CarteSigh(
              titre: 'Séjours par tranche d’âge du patient',
              child: dansPlage.isEmpty
                  ? const VideSigh('Aucun séjour sur ces axes.', icone: LucideIcons.chartColumn)
                  : pilGraphique(pilGraphParTranche(dansPlage, pats, c.aujourdhui, 'Séjours', 'Séjours par tranche d’âge du patient'), hauteur: 220)),
          pilCarteTable(v.tables[1], titre: 'Durée moyenne par diagnostic — sur les séjours terminés'),
          TableauSigh(
            titre: 'Détail des séjours',
            taillePage: 15,
            nomExport: 'stats-hospitalisations-detail',
            messageVide: 'Aucun séjour sur ces axes.',
            lignes: [
              for (final r in dansPlage)
                {
                  'patient': '${r['patientCode'] ?? ''}',
                  'chambre': '${r['typeChambre'] ?? ''}',
                  'entree': pilJour(r['dateEntree']),
                  'sortie': pilVrai(r['dateSortie']) ? pilJour(r['dateSortie']) : 'En cours',
                  'jours': jours(r)?.toString() ?? '',
                  'diagnostic': '${r['diagnosticEntree'] ?? ''}',
                }
            ],
            colonnes: const [
              ColonneTableau(cle: 'patient', libelle: 'Dossier'),
              ColonneTableau(cle: 'chambre', libelle: 'Chambre'),
              ColonneTableau(cle: 'entree', libelle: 'Entrée'),
              ColonneTableau(cle: 'sortie', libelle: 'Sortie'),
              ColonneTableau(cle: 'jours', libelle: 'Jours', droite: true),
              ColonneTableau(cle: 'diagnostic', libelle: 'Diagnostic d’entrée'),
            ],
          ),
          Wrap(spacing: 8, runSpacing: 8, children: [
            BoutonSigh(key: const Key('pil:editer-etat'), libelle: 'Éditer l’état', icone: LucideIcons.printer, onPressed: () => _etat(context, c, h)),
          ]),
          pilSource('Registre des admissions et référentiel des chambres — recalculé à chaque filtre.'),
        ]);
      },
    );
  }
}

// =====================================================================================================================================================
// m4-stats-maternite
// =====================================================================================================================================================

/// `m4-stats-maternite` — « Statistiques maternité & naissances » : les indicateurs DHIS2/SNIS, CALCULÉS depuis les
/// registres (CPN, accouchements, naissances, PF, SONU) — un chiffre fourni à la main divergerait du registre au premier correctif.
class EcranStatsMaternite extends StatefulWidget with EcranMaquette {
  const EcranStatsMaternite({super.key});

  @override
  String get titre => 'Statistiques maternité & naissances';

  @override
  String get description => 'Indicateurs DHIS2/SNIS : CPN, SP, MILDA, GAR, accouchements, PF, vaccination et mortalité.';

  @override
  String get regle =>
      'Chaque indicateur est calculé depuis les registres (CPN, accouchements, naissances, PF, SONU) — le rapport demande leur agrégation automatique pour la saisie DHIS2, et un chiffre fourni à la main divergerait du registre au premier correctif.';

  @override
  State<EcranStatsMaternite> createState() => _EtatStatsMaternite();
}

class _EtatStatsMaternite extends State<EcranStatsMaternite> {
  ControleurFormulaire? _f;
  static const _noms = ['periode', 'du', 'au', 'age', 'typeAcc', 'sexeNn'];

  @override
  void dispose() {
    _f?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    if (_f == null) {
      _f = pilControleurAvance(sexe: false, libelleAge: 'Tranche d’âge de la mère', extras: [
        pilChampChoix('typeAcc', 'Type d’accouchement', 'Tous les types', pilClesTriees({for (final r in pilActives(c, 'accouchements')) if (pilVrai(r['type'])) '${r['type']}'})),
        const ChampDef(nom: 'sexeNn', libelle: 'Sexe du nouveau-né', type: TypeChamp.select, options: [
          OptionChamp('', 'Les deux sexes'),
          OptionChamp('F', 'Féminin'),
          OptionChamp('M', 'Masculin'),
        ]),
      ]);
      pilLierPeriode(_f!, () => c.aujourdhui);
    }
    final f = _f!;
    return ListenableBuilder(
      listenable: Listenable.merge([pilEcoute(c, ['grossesses', 'accouchements', 'naissances', 'planificationFamiliale', 'registreSONU', 'soinsCuratifsMaternite', 'patients']), f]),
      builder: (context, _) {
        final du = pilBorne(f, 'du'), au = pilBorne(f, 'au'), typeAcc = pilBorne(f, 'typeAcc'), sexeNn = pilBorne(f, 'sexeNn');
        final axes = PilAxesPatient(age: pilBorne(f, 'age'));
        final pats = pilParPatient(pilActives(c, 'patients'));
        bool dans(Map<String, Object?> r, String champ) => pilDansPlage(r[champ], du, au);
        bool mere(Map<String, Object?> r, {String cle = 'patientId'}) => pilPatientRetenu(r, pats, axes, c.aujourdhui, cle: cle);
        String dateDe(Map<String, Object?> r) => pilVrai(r['date']) ? 'date' : 'dateHeure';
        final grossesses = [for (final r in pilActives(c, 'grossesses')) if (dans(r, 'ddr') && mere(r)) r];
        final accouchements = [for (final r in pilActives(c, 'accouchements')) if (dans(r, 'dateHeure') && (typeAcc.isEmpty || r['type'] == typeAcc) && mere(r)) r];
        final naissances = [for (final r in pilActives(c, 'naissances')) if (dans(r, 'dateHeure') && (sexeNn.isEmpty || r['sexe'] == sexeNn) && mere(r, cle: 'mereId')) r];
        final planification = [for (final r in pilActives(c, 'planificationFamiliale')) if (dans(r, dateDe(r)) && mere(r)) r];
        final sonu = [for (final r in pilActives(c, 'registreSONU')) if (dans(r, dateDe(r)) && mere(r)) r];
        final curatifs = [for (final r in pilActives(c, 'soinsCuratifsMaternite')) if (dans(r, dateDe(r)) && mere(r)) r];
        final v = pilStatsMaternite(grossesses: grossesses, accouchements: accouchements, naissances: naissances, planification: planification, sonu: sonu, curatifs: curatifs);
        return pilPile([
          pilBandeauAvance(f, _noms, commandes: [pilBoutonExportVue(context, nom: 'stats-maternite', titre: 'Statistiques maternité & naissances', vue: () => v)]),
          pilKpis(v.kpis.take(4).toList(), const [LucideIcons.shieldCheck, LucideIcons.tent, LucideIcons.triangleAlert, LucideIcons.heartHandshake]),
          // Quatre cartes au plus par écran (Direction, 07/12/2026) : les indicateurs suivants se lisent en synthèse.
          pilSynthese(v.kpis.skip(4).toList()),
          pilDeux(
              _carteGraphique(v, 'Types d’accouchement', '', LucideIcons.baby),
              _carteGraphique(v, 'Méthodes PF adoptées', '', LucideIcons.heartHandshake)),
          pilDeux(
              CarteSigh(
                  titre: 'Accouchements par mois',
                  child: accouchements.isEmpty
                      ? const VideSigh('Aucun accouchement sur ces axes.', icone: LucideIcons.calendar)
                      : pilGraphique(pilGraphParMois(accouchements, 'dateHeure', 'Accouchements', 'Accouchements par mois'), hauteur: 220)),
              CarteSigh(
                  titre: 'Accouchements par tranche d’âge de la mère',
                  child: accouchements.isEmpty
                      ? const VideSigh('Aucun accouchement sur ces axes.', icone: LucideIcons.chartColumn)
                      : pilGraphique(pilGraphParTranche(accouchements, pats, c.aujourdhui, 'Accouchements', 'Accouchements par tranche d’âge de la mère'), hauteur: 220))),
          pilDeux(
              CarteSigh(
                  titre: 'Naissances par mois',
                  child: naissances.isEmpty
                      ? const VideSigh('Aucune naissance sur ces axes.', icone: LucideIcons.calendar)
                      : pilGraphique(pilGraphParMois(naissances, 'dateHeure', 'Naissances', 'Naissances par mois'), hauteur: 220)),
              CarteSigh(
                  titre: 'Naissances par tranche d’âge de la mère',
                  child: naissances.isEmpty
                      ? const VideSigh('Aucune naissance sur ces axes.', icone: LucideIcons.chartColumn)
                      : pilGraphique(pilGraphParTranche(naissances, pats, c.aujourdhui, 'Naissances', 'Naissances par tranche d’âge de la mère', cle: 'mereId'), hauteur: 220))),
          pilCarteTable(v.tables.first, titre: 'Vaccination et soins de naissance (J0)'),
          TableauSigh(
            titre: 'Détail des accouchements',
            taillePage: 15,
            nomExport: 'stats-maternite-accouchements',
            messageVide: 'Aucun accouchement sur ces axes.',
            lignes: [
              for (final r in accouchements)
                {
                  'date': pilJour(r['dateHeure']),
                  'patient': '${r['patientCode'] ?? ''}',
                  'age': pilAgePatient(pats[r['patientId']], c.aujourdhui)?.toString() ?? '',
                  'type': '${r['type'] ?? ''}',
                  'voie': '${r['voie'] ?? ''}',
                  'sageFemme': '${r['sageFemme'] ?? ''}',
                }
            ],
            colonnes: const [
              ColonneTableau(cle: 'date', libelle: 'Date'),
              ColonneTableau(cle: 'patient', libelle: 'Dossier'),
              ColonneTableau(cle: 'age', libelle: 'Âge de la mère', droite: true),
              ColonneTableau(cle: 'type', libelle: 'Type'),
              ColonneTableau(cle: 'voie', libelle: 'Voie'),
              ColonneTableau(cle: 'sageFemme', libelle: 'Sage-femme'),
            ],
          ),
          pilSource('Les chiffres sont recalculés à chaque filtre depuis les registres.'),
        ]);
      },
    );
  }
}
