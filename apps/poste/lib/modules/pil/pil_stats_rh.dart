import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../donnees/magasin.dart';
import '../../donnees/stats_rh_poste.dart';
import '../../impression/apercu.dart';
import '../../impression/piece.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../../shell/gestes_ecran.dart';
import 'pil_commun.dart';

/// `pil-stats-rh` — « Statistiques RH » (module RH, lot 5b, Direction, 24/11/2026) : effectifs, âges, ancienneté, mouvements, postes vacants et, avec le droit de consulter la rémunération,
/// masse salariale et salaire moyen. Aucune règle ici : `statsRhCalculer` (domaine) calcule, masque les petits effectifs et écarte les montants ; `statsRhTuiles` et `statsRhFeuilles` décrivent
/// ce que l'écran et l'export lisent (UNE description, donc l'export ne montre jamais ce que l'écran cache). L'écran s'ouvre sous le geste réservé « Ouvrir les statistiques RH » ; sans le droit de
/// rémunération, les blocs de montants sont ABSENTS (pas grisés). Aucun nom d'agent n'est lu ni affiché : rien de nominatif (RG-13).

/// Les droits de la session sur les statistiques RH (gestes réservés lus à chaque appel, jamais un nom de rôle).
({bool statistiques, bool remuneration}) droitsStatsRh(ContexteEcran c) => (statistiques: gestePeutEcran(c, gesteRhStatistiques), remuneration: gestePeutEcran(c, gesteRhConsulterRemuneration));

String _isoJour(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Le calcul pour les filtres donnés, avec les droits EN FORCE à l'appel.
StatsRh calculerStatsRh(ContexteEcran c, {required String du, required String au, required String reference, required String service}) {
  final d = droitsStatsRh(c);
  return statsRhCalculer(entreeStatsRhDuMagasin(c.magasin,
      aujourdhui: c.aujourdhui, dateReference: reference, du: du, au: au, droitStatistiques: d.statistiques, droitRemuneration: d.remuneration, service: service));
}

// =====================================================================================================================================================
// Les graphiques : simples, hors ligne, lisibles (étiquette, valeur écrite, contraste, texte alternatif)
// =====================================================================================================================================================

const double _hautBarre = 10;
const TextStyle _styleEtiquette = TextStyle(color: JetonsShell.slate700, fontSize: 13, height: 18 / 13);
const TextStyle _styleValeur = TextStyle(color: JetonsShell.slate900, fontSize: 13, height: 18 / 13, fontWeight: FontWeight.w600);
const TextStyle _styleMasque = TextStyle(color: JetonsShell.slate600, fontSize: 12, height: 16 / 12, fontStyle: FontStyle.italic);

/// Le texte alternatif d'un graphique : le titre, puis chaque étiquette et sa valeur écrite (« Effectif trop faible » comprise).
String _alternatif(String titre, List<(String, String)> lignes) => 'Graphique en barres, $titre. ${[for (final l in lignes) '${l.$1} : ${l.$2}'].join(', ')}.';

/// Un bloc non calculable : le dit, et nomme la donnée manquante. Jamais zéro.
class _NonCalculable extends StatelessWidget {
  const _NonCalculable(this.manque);
  final String manque;

  @override
  Widget build(BuildContext context) => Semantics(
      container: true,
      label: '$statRhTexteNonCalculable. Donnée manquante : $manque.',
      child: ExcludeSemantics(
          child: Padding(
              key: const Key('stat:non-calculable'),
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Icon(LucideIcons.circleSlash, size: 16, color: JetonsShell.slate500),
                const SizedBox(width: 8),
                Expanded(
                    child: Text.rich(TextSpan(children: [
                  const TextSpan(text: '$statRhTexteNonCalculable. ', style: TextStyle(fontWeight: FontWeight.w600, color: JetonsShell.slate700)),
                  TextSpan(text: 'Donnée manquante : $manque.', style: const TextStyle(color: JetonsShell.slate600)),
                ]), style: const TextStyle(fontSize: 13, height: 18 / 13))),
              ]))));
}

/// Des barres horizontales triées (la plus grande d'abord ; les cellules masquées et non calculables à la suite, sans barre). [colonne] : la colonne du bloc lue ; [ordre] : garder l'ordre du bloc
/// (les mois se lisent dans le temps, pas par taille).
class BarresStatRh extends StatelessWidget {
  const BarresStatRh(this.bloc, {super.key, this.colonne = 0, this.ordre = false});
  final BlocStatRh bloc;
  final int colonne;
  final bool ordre;

  @override
  Widget build(BuildContext context) {
    if (!bloc.calculable) return _NonCalculable(bloc.manque);
    if (bloc.lignes.isEmpty) return const VideSigh('Aucune donnée pour ces filtres.', icone: LucideIcons.chartColumn);
    final unite = colonne < bloc.colonnes.length ? bloc.colonnes[colonne].unite : '';
    final lignes = bloc.lignes.where((l) => colonne < l.cellules.length).toList();
    final avecValeur = [for (final l in lignes) if (l.cellules[colonne].nombre != null) l];
    final sansValeur = [for (final l in lignes) if (l.cellules[colonne].nombre == null) l];
    if (!ordre) avecValeur.sort((a, b) => b.cellules[colonne].nombre!.compareTo(a.cellules[colonne].nombre!));
    final rangees = ordre ? lignes : [...avecValeur, ...sansValeur];
    final max = avecValeur.fold<num>(0, (a, l) => l.cellules[colonne].nombre! > a ? l.cellules[colonne].nombre! : a);
    final textes = [for (final l in rangees) (l.etiquette, statRhTexteValeur(l.cellules[colonne], unite))];
    return Semantics(
        container: true,
        label: _alternatif(bloc.titre, textes),
        child: ExcludeSemantics(
            child: Column(key: Key('stat:barres:${bloc.id}'), crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final (i, l) in rangees.indexed)
            Padding(
                padding: EdgeInsets.only(top: i == 0 ? 0 : 8),
                child: _Rangee(etiquette: l.etiquette, valeur: l.cellules[colonne], texte: textes[i].$2, max: max)),
        ])));
  }
}

class _Rangee extends StatelessWidget {
  const _Rangee({required this.etiquette, required this.valeur, required this.texte, required this.max});
  final String etiquette, texte;
  final ValeurStatRh valeur;
  final num max;

  @override
  Widget build(BuildContext context) {
    final n = valeur.nombre;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
        Expanded(child: Text(etiquette, overflow: TextOverflow.ellipsis, style: _styleEtiquette)),
        const SizedBox(width: 12),
        Text(texte, style: n == null ? _styleMasque : _styleValeur),
      ]),
      const SizedBox(height: 3),
      ClipRRect(
          borderRadius: BorderRadius.circular(99),
          child: SizedBox(
              height: _hautBarre,
              child: LayoutBuilder(
                  builder: (_, k) => Stack(children: [
                        Container(color: JetonsShell.slate100),
                        if (n != null && max > 0) Container(width: k.maxWidth * (n / max).clamp(0.02, 1.0), color: JetonsShell.navy600),
                      ])))),
    ]);
  }
}

/// La pyramide : une ligne par tranche, féminin à gauche, masculin à droite, la tranche au centre. Une cellule masquée s'écrit « Effectif trop faible » à la place de sa barre.
class PyramideStatRh extends StatelessWidget {
  const PyramideStatRh(this.bloc, {super.key});
  final BlocStatRh bloc;

  @override
  Widget build(BuildContext context) {
    if (!bloc.calculable) return _NonCalculable(bloc.manque);
    final f = bloc.colonnes.indexWhere((c) => c.cle == 'f'), m = bloc.colonnes.indexWhere((c) => c.cle == 'm');
    final nr = bloc.colonnes.indexWhere((c) => c.cle == 'nr');
    if (bloc.lignes.isEmpty || f < 0 || m < 0) return const VideSigh('Aucune donnée pour ces filtres.', icone: LucideIcons.chartColumn);
    final rangees = bloc.lignes.reversed.toList();
    num max = 0;
    for (final l in rangees) {
      for (final j in [f, m]) {
        final n = l.cellules[j].nombre;
        if (n != null && n > max) max = n;
      }
    }
    String t(LigneStatRh l, int j) => statRhTexteValeur(l.cellules[j], 'personnes');
    final alt = _alternatif(bloc.titre, [for (final l in rangees) (l.etiquette, 'féminin ${t(l, f)}, masculin ${t(l, m)}')]);
    Widget cote(LigneStatRh l, int j, {required bool gauche}) {
      final v = l.cellules[j];
      final n = v.nombre;
      final barre = n == null || max == 0
          ? const SizedBox.shrink()
          : LayoutBuilder(
              builder: (_, k) => Align(
                  alignment: gauche ? Alignment.centerRight : Alignment.centerLeft,
                  child: Container(
                      height: _hautBarre + 4,
                      width: (k.maxWidth * (n / max).clamp(0.03, 1.0)).toDouble(),
                      decoration: BoxDecoration(color: gauche ? JetonsShell.navy900 : JetonsShell.navy400, borderRadius: BorderRadius.circular(3)))));
      final texte = Text(t(l, j), style: n == null ? _styleMasque : _styleValeur);
      return Column(crossAxisAlignment: gauche ? CrossAxisAlignment.end : CrossAxisAlignment.start, children: [
        Align(alignment: gauche ? Alignment.centerRight : Alignment.centerLeft, child: texte),
        const SizedBox(height: 2),
        SizedBox(height: _hautBarre + 4, child: barre),
      ]);
    }

    return Semantics(
        container: true,
        label: alt,
        child: ExcludeSemantics(
            child: Column(key: Key('stat:pyramide:${bloc.id}'), crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(children: [
                Expanded(child: Align(alignment: Alignment.centerRight, child: _legende('Féminin', JetonsShell.navy900))),
                const SizedBox(width: 120),
                Expanded(child: Align(alignment: Alignment.centerLeft, child: _legende('Masculin', JetonsShell.navy400))),
              ])),
          for (final l in rangees)
            Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Expanded(child: cote(l, f, gauche: true)),
                  SizedBox(width: 120, child: Padding(padding: const EdgeInsets.only(bottom: 2), child: Text(l.etiquette, textAlign: TextAlign.center, style: _styleEtiquette))),
                  Expanded(child: cote(l, m, gauche: false)),
                ])),
          if (nr >= 0)
            const Padding(padding: EdgeInsets.only(top: 12), child: Text('Les agents dont le sexe n’est pas renseigné ne figurent pas sur la pyramide ; ils sont dans l’export.', style: TextStyle(color: JetonsShell.slate600, fontSize: 12, height: 16 / 12))),
        ])));
  }

  Widget _legende(String texte, Color c) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 10, height: 10, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(2))),
        const SizedBox(width: 6),
        Text(texte, style: const TextStyle(color: JetonsShell.slate700, fontSize: 12, height: 16 / 12)),
      ]);
}

/// Un bloc du domaine en tableau : l'étiquette, puis une colonne par mesure (l'unité dans l'en-tête), les mêmes textes que l'export.
class TableauBlocStatRh extends StatelessWidget {
  const TableauBlocStatRh(this.bloc, {super.key});
  final BlocStatRh bloc;

  @override
  Widget build(BuildContext context) {
    if (!bloc.calculable) return _NonCalculable(bloc.manque);
    final colonnes = bloc.colonnes;
    final lignes = <Fiche>[
      for (final l in bloc.lignes)
        {'e': l.etiquette, for (var j = 0; j < colonnes.length && j < l.cellules.length; j++) 'c$j': statRhTexteValeur(l.cellules[j], colonnes[j].unite)}
    ];
    return MiniTableauSigh(key: Key('stat:tableau:${bloc.id}'), vide: 'Aucune ligne pour ces filtres.', lignes: lignes, colonnes: [
      ColonneMini('Libellé', (r) => '${r['e']}'),
      for (var j = 0; j < colonnes.length; j++) ColonneMini(statRhEnteteColonne(colonnes[j]), (r) => '${r['c$j']}', droite: true),
    ]);
  }
}

// =====================================================================================================================================================
// L'écran
// =====================================================================================================================================================

class EcranStatsRh extends StatefulWidget with EcranMaquette {
  const EcranStatsRh({super.key});

  @override
  String get titre => 'Statistiques RH';

  @override
  String get description => 'Effectifs, âges, ancienneté, mouvements et postes vacants du personnel, sur la période et à la date choisies.';

  @override
  State<EcranStatsRh> createState() => _EtatStatsRh();
}

class _EtatStatsRh extends State<EcranStatsRh> {
  ControleurFormulaire? _f;

  @override
  void dispose() {
    _f?.dispose();
    super.dispose();
  }

  ControleurFormulaire _controleur(ContexteEcran c) => _f ??= ControleurFormulaire([
        const ChampDef(nom: 'du', libelle: 'Période du', type: TypeChamp.date),
        const ChampDef(nom: 'au', libelle: 'au', type: TypeChamp.date),
        ChampDef(nom: 'service', libelle: 'Service', type: TypeChamp.select, options: [const OptionChamp('', 'Tous les services'), ...optionsServices(existants: servicesStatsRh(c.magasin))]),
        const ChampDef(nom: 'ref', libelle: 'Date de référence', type: TypeChamp.date),
      ], {
        'du': _isoJour(DateTime(c.aujourdhui.year, 1, 1)),
        'au': _isoJour(c.aujourdhui),
        'service': '',
        'ref': _isoJour(c.aujourdhui),
      });

  StatsRh _calcul(ContexteEcran c, ControleurFormulaire f) => calculerStatsRh(c, du: '${f['du']}', au: '${f['au']}', reference: '${f['ref']}', service: '${f['service']}');

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final f = _controleur(c);
    return ListenableBuilder(
      listenable: Listenable.merge([pilEcoute(c, ['personnel', 'postes', colAffectations, colLignesRemuneration, 'presences', 'conges', 'heuresSup', parCollectionParametres, 'rbac']), f]),
      builder: (context, _) {
        final droits = droitsStatsRh(c);
        final s = _calcul(c, f);
        final peutExporter = droits.statistiques && peutExporterTableau(c);
        final bandeau = pilBandeau(f, const ['du', 'au', 'service', 'ref'], colonnes: 4, commandes: [
          if (peutExporter)
            BoutonSigh(key: const Key('stat:exporter'), libelle: 'Exporter', icone: LucideIcons.download, taille: TailleBouton.sm, variante: VarianteBouton.secondaire, onPressed: () => _ouvrirExport(context, c, f)),
        ]);
        if (!s.ok) {
          return pilPile([bandeau, NoteSigh('${s.refus!.motif} ${s.refus!.geste}', ton: TonSigh.attention, icone: LucideIcons.circleAlert)]);
        }
        if (c.magasin.collection('personnel').toutes.isEmpty) {
          return pilPile([
            bandeau,
            CarteSigh(
                child: VideSigh('Aucun agent enregistré : les statistiques se calculent à partir du dossier du personnel.',
                    icone: LucideIcons.users,
                    action: (c.ouvre?.call('m10-personnel') ?? true) ? BoutonSigh(key: const Key('stat:vers-personnel'), libelle: 'Ouvrir le personnel', icone: LucideIcons.users, variante: VarianteBouton.secondaire, onPressed: () => c.aller('m10-personnel')) : null)),
          ]);
        }
        final tuiles = statsRhTuiles(s, droitRemuneration: droits.remuneration);
        final sansAgent = s.indicateur('effectif')?.valeur.nombre == 0;
        return pilPile([
          bandeau,
          KpiGrilleSigh(kpis: [
            // Direction, 01/12/2026 : quatre cartes, jamais cinq ni six (l’ancienneté moyenne et la masse salariale du mois restent calculées ; la masse salariale a son bloc plus bas).
            for (final (i, t) in tuiles.where((x) => x.id != 'anciennete_moyenne' && x.id != 'masse_salariale_mois').indexed)
              KpiSigh(
                  libelle: t.libelle,
                  valeur: t.texte,
                  indice: !t.calculable ? 'Donnée manquante : ${t.manque}' : (t.masquee ? 'Moins de ${s.seuil} agents' : null),
                  ton: !t.calculable || t.masquee ? TonSigh.neutre : (t.id == 'places_vacantes' ? TonSigh.attention : TonSigh.navy),
                  icone: _iconeTuile(t.id, i)),
          ]),
          if (sansAgent)
            const CarteSigh(child: VideSigh('Aucun agent à cette date pour ce service.', indice: 'Changer la date de référence ou le service.', icone: LucideIcons.userX))
          else
            ..._blocs(s, droits.remuneration),
          if (s.avertissements.isNotEmpty) _remarques(s),
        ]);
      },
    );
  }

  IconData _iconeTuile(String id, int i) => switch (id) {
        'effectif' => LucideIcons.users,
        'anciennete_moyenne' => LucideIcons.hourglass,
        'turnover' => LucideIcons.repeat,
        'taux_occupation' => LucideIcons.gauge,
        'places_vacantes' => LucideIcons.userX,
        'masse_salariale_mois' => LucideIcons.wallet,
        _ => LucideIcons.chartColumn,
      };

  Widget _carte(String titre, Widget child, {String? note}) => CarteSigh(
      titre: titre,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        child,
        if (note != null && note.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 10), child: Text(note, style: const TextStyle(color: JetonsShell.slate600, fontSize: 12, height: 16 / 12))),
      ]));

  Widget _barresBloc(StatsRh s, String id, {int colonne = 0, bool ordre = false, String? titre}) {
    final b = s.bloc(id);
    if (b == null) return const SizedBox.shrink();
    return _carte(titre ?? b.titre, BarresStatRh(b, colonne: colonne, ordre: ordre), note: b.calculable ? b.note : null);
  }

  List<Widget> _blocs(StatsRh s, bool remuneration) {
    final b = s.bloc;
    final mouvements = <(String, String)>[];
    for (final id in const ['arrivees', 'departs', 'mutations', 'promotions', 'interims_debutes', 'interims_en_cours', 'effectif_moyen', 'duree_moyenne_poste']) {
      final i = s.indicateur(id);
      if (i != null) mouvements.add((i.libelle, statRhTexteValeur(i.valeur, i.unite, manque: i.manque, avecUnite: true)));
    }
    final masse = remuneration ? b('masse_salariale') : null;
    final salaire = remuneration ? b('salaire_categorie') : null;
    return [
      pilDeux(_barresBloc(s, 'effectif_service'), _barresBloc(s, 'effectif_fonction')),
      pilDeux(_barresBloc(s, 'effectif_sexe'), _barresBloc(s, 'effectif_categorie')),
      pilDeux(
          _carte('Pyramide des âges', PyramideStatRh(b('pyramide_age')!), note: b('pyramide_age')!.calculable ? b('pyramide_age')!.note : null),
          _barresBloc(s, 'effectif_anciennete', titre: 'Tranches d’ancienneté', ordre: true)),
      _carte('Mouvements de la période', MiniTableauSigh(key: const Key('stat:mouvements'), lignes: [for (final m in mouvements) {'l': m.$1, 'v': m.$2}], colonnes: [
        ColonneMini('Indicateur', (r) => '${r['l']}'),
        ColonneMini('Valeur', (r) => '${r['v']}', droite: true),
      ])),
      if (b('vacance_service') != null) _carte('Postes vacants', TableauBlocStatRh(b('vacance_service')!), note: b('vacance_service')!.calculable ? b('vacance_service')!.note : null),
      if (b('postes_vacants') != null) _carte(b('postes_vacants')!.titre, TableauBlocStatRh(b('postes_vacants')!), note: b('postes_vacants')!.calculable ? b('postes_vacants')!.note : null),
      if (masse != null) _carte('Évolution de la masse salariale', Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [BarresStatRh(masse, colonne: 1, ordre: true)]), note: masse.calculable ? masse.note : null),
      if (salaire != null) _carte('Salaire moyen par catégorie', BarresStatRh(salaire, colonne: 1), note: salaire.calculable ? salaire.note : null),
      for (final id in const ['absenteisme', 'conges', 'heures_sup'])
        if (b(id) != null) _carte(b(id)!.titre, TableauBlocStatRh(b(id)!), note: b(id)!.calculable ? b(id)!.note : null),
    ];
  }

  Widget _remarques(StatsRh s) => CarteSigh(
      titre: 'Remarques sur les données',
      child: Column(key: const Key('stat:remarques'), crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final a in s.avertissements) Padding(padding: const EdgeInsets.only(bottom: 4), child: Text(a, style: const TextStyle(color: JetonsShell.slate700, fontSize: 13, height: 18 / 13))),
      ]));

  // ---------------------------------------------------------------------------------------------------------------------------------------------
  // Export
  // ---------------------------------------------------------------------------------------------------------------------------------------------

  void _ouvrirExport(BuildContext ctx, ContexteEcran c, ControleurFormulaire f) {
    afficherModale<void>(ctx,
        titre: 'Exporter les statistiques RH',
        taille: TailleModale.sm,
        corps: const Text(
            'Le fichier reprend les filtres de l’écran et les mêmes droits : les montants ne sont inclus que si votre profil peut consulter la rémunération, et une cellule d’effectif trop faible reste masquée.',
            style: TextStyle(color: JetonsShell.slate700, fontSize: 14, height: 20 / 14)),
        pied: (fermer) => [
              BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
              BoutonSigh(
                  key: const Key('stat:export-pdf'),
                  libelle: 'PDF',
                  icone: LucideIcons.fileText,
                  variante: VarianteBouton.secondaire,
                  onPressed: () {
                    fermer();
                    exporterStatsRhPdf(ctx, c, du: '${f['du']}', au: '${f['au']}', reference: '${f['ref']}', service: '${f['service']}');
                  }),
              BoutonSigh(
                  key: const Key('stat:export-xlsx'),
                  libelle: 'Excel (.xlsx)',
                  icone: LucideIcons.fileSpreadsheet,
                  onPressed: () async {
                    fermer();
                    await exporterStatsRhXlsx(ctx, c, du: '${f['du']}', au: '${f['au']}', reference: '${f['ref']}', service: '${f['service']}');
                  }),
            ]);
  }
}

String _nomFichier(DateTime d, String ext) => 'statistiques-rh-${d.year.toString().padLeft(4, '0')}${d.month.toString().padLeft(2, '0')}${d.day.toString().padLeft(2, '0')}.$ext';

List<(String, String)> _filtresExport(StatsRh s, String service) => [
      ('Service', service.isEmpty ? 'Tous les services' : service),
    ];

CelluleXlsx _cellule(Object v) {
  if (v is num) return CelluleNombre(v, v is int && v.abs() >= 1000 ? FormatNombre.entierMilliers : FormatNombre.general);
  final t = '$v';
  return t.isEmpty ? const CelluleVide() : CelluleTexte(t);
}

/// Les octets du classeur : une feuille par bloc, « Synthèse » (filtres, période, date), « Indicateurs », « Notes de méthode ». Les droits sont relus au moment de l'export.
List<int>? classeurStatsRh(ContexteEcran c, {required String du, required String au, required String reference, required String service}) {
  final d = droitsStatsRh(c);
  final s = calculerStatsRh(c, du: du, au: au, reference: reference, service: service);
  if (!s.ok) return null;
  final feuilles = statsRhFeuilles(s, droitRemuneration: d.remuneration, filtres: _filtresExport(s, service), edite: dateFR(c.aujourdhui), auteur: acteur(c).nom);
  return ecrireClasseurXlsx([
    for (final f in feuilles)
      FeuilleDeClasseur(nom: f.nom, entetes: f.entetes, lignes: [for (final l in f.lignes) [for (final v in l) _cellule(v)]], filtre: f.nom != 'Synthèse' && f.nom != 'Notes de méthode'),
  ], maintenant: c.aujourdhui);
}

/// Exporte le classeur .xlsx : refus nommé à l'écran, journal (RG-12 : qui, quand, filtres, sans valeur ni agent).
Future<void> exporterStatsRhXlsx(BuildContext ctx, ContexteEcran c, {required String du, required String au, required String reference, required String service}) async {
  final d = droitsStatsRh(c);
  final s = calculerStatsRh(c, du: du, au: au, reference: reference, service: service);
  if (!d.statistiques || !s.ok || !peutExporterTableau(c)) {
    ToastsSigh.afficher(ctx, 'Export refusé.', type: TypeToast.erreur, detail: s.refus == null ? 'Votre profil n’a pas le droit d’exporter ces statistiques.' : '${s.refus!.motif} ${s.refus!.geste}');
    journaliserSortie(c, action: actionJournalExport, reference: 'statistiques-rh', succes: false, detail: {'format': 'xlsx', 'refus': s.refus?.code ?? 'EXPORT_RESERVE'});
    return;
  }
  try {
    final octets = classeurStatsRh(c, du: du, au: au, reference: reference, service: service)!;
    final chemin = await ExportPoste.enregistrer(octets, _nomFichier(c.aujourdhui, 'xlsx'));
    journaliserSortie(c, action: actionJournalExport, reference: 'statistiques-rh', detail: statsRhDetailJournal(s, droitRemuneration: d.remuneration, format: 'xlsx', filtres: _filtresExport(s, service)));
    if (ctx.mounted) ToastsSigh.afficher(ctx, 'Classeur exporté.', type: TypeToast.succes, detail: chemin);
  } on RefusExport catch (e) {
    if (ctx.mounted) ToastsSigh.afficher(ctx, 'Export refusé.', type: TypeToast.erreur, detail: '${e.motif} ${e.geste}');
  } catch (e) {
    if (ctx.mounted) ToastsSigh.afficher(ctx, 'Export impossible : le fichier n’a pas pu être écrit.', type: TypeToast.erreur, detail: '$e');
  }
}

/// La pièce A4 des statistiques, sur le papier à en-tête officiel (en-tête légal et pied normalisé du gabarit des états).
PieceA4? pieceStatsRh(ContexteEcran c, {required String du, required String au, required String reference, required String service, String? numero}) {
  final d = droitsStatsRh(c);
  final s = calculerStatsRh(c, du: du, au: au, reference: reference, service: service);
  if (!s.ok) return null;
  final feuilles = statsRhFeuilles(s, droitRemuneration: d.remuneration, filtres: _filtresExport(s, service), edite: dateFR(c.aujourdhui), auteur: acteur(c).nom);
  final blocs = <BlocPiece>[];
  for (final f in feuilles) {
    if (f.nom == 'Synthèse') continue;
    final largeur = f.entetes.length;
    final lignes = <Map<String, Object?>>[
      for (final l in f.lignes)
        {for (var j = 0; j < largeur; j++) 'c$j': j < l.length ? (l[j] is num ? nombre(l[j] as num, (l[j] as num) % 1 == 0 ? 0 : 1) : l[j]) : ''}
    ];
    blocs.add(BlocTableau(
        TableauEtat(colonnes: [for (var j = 0; j < largeur; j++) ColonneEtat(libelle: f.entetes[j], valeur: (r) => r['c$j'], droite: j > 0 && f.nom != 'Indicateurs' && f.nom != 'Notes de méthode')], lignes: lignes),
        titre: f.nom));
  }
  return PieceA4(
    titre: 'Statistiques RH',
    sousTitre: 'Du ${dateFR(DateTime.parse(s.du))} au ${dateFR(DateTime.parse(s.au))}, situation au ${dateFR(DateTime.parse(s.dateReference))}',
    reference: numero ?? PieceA4.reference_(c.aujourdhui, ImpressionPoste.prochainNumero()),
    utilisateur: acteur(c).nom,
    edite: c.aujourdhui,
    filtres: _filtresExport(s, service),
    cartouche: [
      ('Établi par', acteur(c).nom),
      ('Date d’édition', dateFR(c.aujourdhui)),
      ('Montants', d.remuneration ? 'Inclus' : 'Non inclus'),
      ('Seuil de petit effectif', '${s.seuil} agents'),
    ],
    blocs: blocs,
  );
}

/// Ouvre l'aperçu de la pièce (« Enregistrer en PDF » dans l'aperçu) et journalise la sortie.
void exporterStatsRhPdf(BuildContext ctx, ContexteEcran c, {required String du, required String au, required String reference, required String service}) {
  final d = droitsStatsRh(c);
  final p = pieceStatsRh(c, du: du, au: au, reference: reference, service: service);
  if (!d.statistiques || p == null || !peutExporterTableau(c)) {
    ToastsSigh.afficher(ctx, 'Export refusé.', type: TypeToast.erreur, detail: 'Votre profil n’a pas le droit d’exporter ces statistiques.');
    journaliserSortie(c, action: actionJournalExport, reference: 'statistiques-rh', succes: false, detail: {'format': 'pdf', 'refus': 'EXPORT_RESERVE'});
    return;
  }
  final s = calculerStatsRh(c, du: du, au: au, reference: reference, service: service);
  journaliserSortie(c, action: actionJournalExport, reference: 'statistiques-rh', detail: statsRhDetailJournal(s, droitRemuneration: d.remuneration, format: 'pdf', filtres: _filtresExport(s, service)));
  afficherApercu(ctx, p);
}
