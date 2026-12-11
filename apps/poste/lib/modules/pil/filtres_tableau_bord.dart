import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../impression/apercu.dart';
import '../../impression/piece.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import 'pil_filtres_stats.dart';

/// LES FILTRES AVANCÉS ET L'EXPORT DES TABLEAUX DE BORD (Direction, 06/12/2026 : « les tableaux de bord de la facturation, des assurances, du fiscal, de la
/// comptabilité, des stocks, des ressources humaines et de la paie n'ont ni filtre avancé ni bouton d'export »).
///
/// Une seule source : le bandeau, la liaison période / bornes et la fenêtre d'export sont ceux des statistiques (`pil_filtres_stats.dart`, kit `export_tableau.dart`).
/// Rien n'est recalculé ici : l'écran FILTRE ses registres avec [FiltreTb] puis rejoue ses propres calculs sur ce qui reste ; filtre vide = registre entier, donc
/// les chiffres d'avant. « Exporter » et « Imprimer » sortent ce que l'écran montre ([SortieTb]), les filtres en force écrits en tête ; ce sont les deux gestes
/// réservés du kit (`exporter`, `imprimer_tableau`) : refusés, les commandes sont ABSENTES ; les deux sont journalisés (RG-12, jamais le contenu).

/// Les périodes prédéfinies d'un tableau de bord : le jour, la semaine, le mois, le trimestre, l'année, ou des dates libres.
const List<(String, String)> tbPeriodes = [
  ('', 'Toute la période'),
  ('jour', 'Aujourd’hui'),
  ('semaine', 'Cette semaine'),
  ('mois', 'Ce mois-ci'),
  ('mois-1', 'Mois précédent'),
  ('trim', 'Ce trimestre'),
  ('annee', 'Cette année'),
  ('annee-1', 'Année précédente'),
  ('perso', 'Dates libres'),
];

/// Un champ « choix » dont la première option dit « tous », ou `null` s'il n'y a rien à choisir (un axe sans valeur n'est pas offert).
ChampDef? tbChoix(String nom, String libelle, String tous, Iterable<String> valeurs, {String Function(String)? etiquette}) {
  final l = pilClesTriees({
    for (final v in valeurs)
      if (v.isNotEmpty && v != 'null') v
  });
  return l.isEmpty ? null : pilChampChoix(nom, libelle, tous, l, etiquette: etiquette);
}

/// Un champ de texte libre (le patient : son nom ou son numéro de dossier).
ChampDef tbTexte(String nom, String libelle) => ChampDef(nom: nom, libelle: libelle, type: TypeChamp.texte);

/// Le filtre « Période » d'une LISTE (barre de filtres du tableau commun) : les mêmes périodes prédéfinies, jouées sur la date [champDate] de la ligne. L'export et
/// l'impression du tableau suivent ce filtre comme les autres.
FiltreTableau tbFiltrePeriode(String champDate, DateTime Function() aujourdhui) => FiltreTableau(
    nom: 'periode',
    libelle: 'Période',
    options: [
      for (final p in tbPeriodes)
        if (pilBornesPeriode(p.$1, DateTime(2000)) != null) OptionChamp(p.$1, p.$2)
    ],
    correspond: (r, v) {
      final b = pilBornesPeriode(v, aujourdhui());
      return b == null || (pilVrai(r[champDate]) && pilDansPlage(r[champDate], b.$1, b.$2));
    });

/// Le libellé d'un code sans libellé connu : ses mots séparés, première lettre en capitale (`en_attente` → « En attente »).
String tbLibelleCode(String code) {
  final t = code.replaceAll('_', ' ').trim();
  return t.isEmpty ? t : '${t[0].toUpperCase()}${t.substring(1)}';
}

/// Les valeurs distinctes d'un champ d'un registre.
Iterable<String> tbDistincts(Iterable<Map<String, Object?>> fiches, String champ) => {
      for (final r in fiches)
        if (pilVrai(r[champ])) '${r[champ]}'
    };

String _fr(String jour) {
  final d = DateTime.tryParse(jour);
  return d == null ? jour : dateFR(d);
}

/// Le filtre posé sur un tableau de bord, lu du bandeau.
class FiltreTb {
  FiltreTb(this._f);
  final ControleurFormulaire _f;

  bool _a(String nom) => _f.champs.any((c) => c.nom == nom);

  /// La valeur d'un axe ; vide s'il n'est pas posé ou pas offert.
  String operator [](String nom) => _a(nom) ? '${_f[nom] ?? ''}'.trim() : '';

  String get du => this['du'];
  String get au => this['au'];
  bool get periodeActive => du.isNotEmpty || au.isNotEmpty;

  /// Au moins un axe est-il posé ?
  bool get actif => _f.champs.any((c) => c.nom != 'periode' && this[c.nom].isNotEmpty);

  /// La date tombe-t-elle dans la période ? Sans borne : toujours.
  bool dansPeriode(Object? date) => !periodeActive || (pilVrai(date) && pilDansPlage(date, du, au));

  /// L'axe [nom] laisse-t-il passer la valeur [v] ? Axe vide : toujours.
  bool egal(String nom, Object? v) => this[nom].isEmpty || '${v ?? ''}' == this[nom];

  /// Le texte saisi dans [nom] se trouve-t-il dans l'un des [textes] (sans casse ni accents) ? Axe vide : toujours.
  bool contient(String nom, Iterable<Object?> textes) {
    final q = normaliser(this[nom]);
    return q.isEmpty || textes.any((t) => normaliser(t).contains(q));
  }

  /// Les fiches de [fiches] dont la date [champDate] tombe dans la période.
  List<Map<String, Object?>> periode(Iterable<Map<String, Object?>> fiches, String champDate) => [
        for (final r in fiches)
          if (dansPeriode(r[champDate])) r
      ];

  /// Les filtres EN FORCE, (libellé, valeur lisible) : l'export et l'impression disent ce qui les a bornés.
  List<(String, String)> enForce() {
    final l = <(String, String)>[];
    if (periodeActive) {
      l.add(('Période', du.isNotEmpty && au.isNotEmpty ? 'du ${_fr(du)} au ${_fr(au)}' : (du.isNotEmpty ? 'à partir du ${_fr(du)}' : 'jusqu’au ${_fr(au)}')));
    }
    for (final c in _f.champs) {
      if (c.nom == 'periode' || c.nom == 'du' || c.nom == 'au') continue;
      final v = this[c.nom];
      if (v.isEmpty) continue;
      final o = c.options.where((o) => o.valeur == v);
      l.add((c.libelle, o.isEmpty ? v : o.first.libelle));
    }
    return l;
  }
}

/// Ce que l'écran montre, noté au fil de sa construction : c'est ce que « Exporter » et « Imprimer » sortent.
class SortieTb {
  final List<Map<String, Object?>> lignes = [];

  void ligne(String rubrique, Object? libelle, Object? valeur, {String serie = ''}) =>
      lignes.add({'rubrique': rubrique, 'libelle': '${libelle ?? ''}', 'serie': serie, 'valeur': valeur is num ? nombre(valeur) : '${valeur ?? ''}'});

  /// Note les indicateurs et les rend tels quels (à poser dans la grille).
  List<KpiSigh> kpis(List<KpiSigh> l) {
    for (final k in l) {
      ligne('Indicateur', k.libelle, k.valeur);
    }
    return l;
  }

  /// Note une série d'un graphique : une ligne par étiquette.
  void serie(String rubrique, List<String> etiquettes, String serie, List<num> valeurs) {
    for (var i = 0; i < etiquettes.length && i < valeurs.length; i++) {
      ligne(rubrique, etiquettes[i], valeurs[i], serie: serie);
    }
  }
}

const List<ColonneTableau> _colonnesTb = [
  ColonneTableau(cle: 'rubrique', libelle: 'Rubrique'),
  ColonneTableau(cle: 'libelle', libelle: 'Libellé'),
  ColonneTableau(cle: 'serie', libelle: 'Série'),
  ColonneTableau(cle: 'valeur', libelle: 'Valeur', droite: true),
];

/// Le bandeau de filtres avancés d'un tableau de bord, ses commandes « Exporter » et « Imprimer », puis l'écran construit sur le filtre.
class FiltresTableauBord extends StatefulWidget {
  const FiltresTableauBord(
      {super.key,
      required this.nom,
      required this.titre,
      required this.construire,
      this.axes,
      this.periode = true,
      this.ecoute,
      this.libellePeriode = 'Période',
      this.periodeInitiale = '',
      this.signatures = const []});

  /// La période posée à l'ouverture (un code de [tbPeriodes], `mois` par exemple) ; vide : toute la période.
  final String periodeInitiale;

  /// Les signatures de l'impression A4 (le nom du signataire est lu au personnel, sous la ligne) ; vide : aucune.
  final List<Signature> signatures;

  /// La base du nom du fichier d'export, et la clé des commandes (`tb:exporter:<nom>`, `tb:imprimer:<nom>`).
  final String nom;
  final String titre;

  /// Le bandeau porte-t-il la période (prédéfinie, « Du », « Au ») ? Un écran dont rien n'est daté ne l'offre pas.
  final bool periode;
  final String libellePeriode;

  /// Les axes propres à l'écran, lus une fois à l'ouverture (un axe `null` — rien à choisir — n'est pas offert).
  final List<ChampDef?> Function(ContexteEcran c)? axes;

  /// Les registres dont l'écran dépend.
  final Listenable? ecoute;
  final Widget Function(BuildContext context, FiltreTb filtre, SortieTb sortie) construire;

  @override
  State<FiltresTableauBord> createState() => _EtatFiltresTableauBord();
}

class _EtatFiltresTableauBord extends State<FiltresTableauBord> {
  ControleurFormulaire? _f;
  SortieTb _sortie = SortieTb();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_f != null) return;
    final c = ContexteEcran.of(context);
    final axes = [...?widget.axes?.call(c).whereType<ChampDef>()];
    _f = ControleurFormulaire([
      if (widget.periode) ...[
        ChampDef(nom: 'periode', libelle: widget.libellePeriode, type: TypeChamp.select, options: [for (final p in tbPeriodes) OptionChamp(p.$1, p.$2)]),
        const ChampDef(nom: 'du', libelle: 'Du', type: TypeChamp.date),
        const ChampDef(nom: 'au', libelle: 'Au', type: TypeChamp.date),
      ],
      ...axes,
    ]);
    if (widget.periode) pilLierPeriode(_f!, () => c.aujourdhui);
    // La période d'ouverture (le mois en cours pour un rapport d'activité) : la liaison pose ses bornes « Du » et « Au ».
    if (widget.periode && widget.periodeInitiale.isNotEmpty) _f!.poser('periode', widget.periodeInitiale);
    // « Voir » d'une notification (relecture des manuels, 09/12/2026) : le filtre posé par le lien (`FiltreDeLien`) choisit l'axe de même nom du bandeau ; l'agent le retire
    // comme tout filtre (« Réinitialiser les filtres »).
    for (final a in axes) {
      final v = FiltreDeLien.consommer(c.ecranId, a.nom);
      if (v != null) _f!.poser(a.nom, a.type == TypeChamp.multiselect ? [v] : v);
    }
  }

  @override
  void dispose() {
    _f?.dispose();
    super.dispose();
  }

  /// Les lignes sorties : les filtres en force d'abord, puis ce que l'écran montre.
  List<Map<String, Object?>> _lignes(FiltreTb filtre) {
    final enForce = filtre.enForce();
    return [
      if (enForce.isEmpty) {'rubrique': 'Filtre', 'libelle': 'Aucun filtre posé', 'serie': '', 'valeur': 'Toutes les données'},
      for (final e in enForce) {'rubrique': 'Filtre', 'libelle': e.$1, 'serie': '', 'valeur': e.$2},
      ..._sortie.lignes,
    ];
  }

  void _exporter(FiltreTb filtre) {
    final lignes = _lignes(filtre);
    ouvrirExport(
        context,
        SourceExport(
          nom: widget.nom,
          titre: widget.titre,
          colonnes: () => _colonnesTb,
          lignes: (_) => lignes,
          nbSelection: 0,
          nbFiltre: lignes.length,
          nbTout: lignes.length,
          // Les lignes sont DÉJÀ celles du filtre (écrit en tête du fichier) : « sans le filtre » n'est pas proposé ici, il suffit de réinitialiser le bandeau.
          filtreActif: false,
        ));
  }

  Future<void> _imprimer(FiltreTb filtre) async {
    final c = ContexteEcran.capturer(context);
    final lignes = _sortie.lignes;
    Map<String, Object?> detail({RefusExport? refus}) => detailJournalExport(
        portee: PorteeExport.toutAvecFiltre, lignes: lignes.length, filtreActif: filtre.actif, colonnes: _colonnesTb.length, mode: 'tableau', refus: refus, identifiants: const []);
    if (!peutImprimerTableau(c)) {
      ToastsSigh.afficher(context, 'Impression refusée : votre profil n’a pas le droit d’imprimer depuis ce tableau.',
          type: TypeToast.erreur, detail: 'Le droit se règle par rôle (Rôles et permissions › Gestes réservés).');
      journaliserSortie(c, action: actionJournalImpression, reference: widget.titre, succes: false, detail: detail(refus: const RefusExport('IMPRESSION_RESERVEE', 'droit retiré', '')));
      return;
    }
    final maintenant = c?.aujourdhui ?? DateTime.now();
    final enForce = filtre.enForce();
    journaliserSortie(c, action: actionJournalImpression, reference: widget.titre, detail: detail());
    await afficherApercu(
        context,
        PieceA4(
          titre: widget.titre,
          reference: PieceA4.reference_(maintenant, ImpressionPoste.prochainNumero()),
          utilisateur: c == null || c.agent.nom.isEmpty ? 'Utilisateur' : c.agent.nom,
          edite: maintenant,
          filtres: enForce.isEmpty ? const [('Filtre', 'aucun')] : enForce,
          blocs: [
            BlocTableau(TableauEtat(colonnes: [
              for (final col in _colonnesTb) ColonneEtat(libelle: col.libelle, valeur: (r) => r[col.cle], droite: col.droite),
            ], lignes: lignes)),
          ],
          signatures: widget.signatures,
        ));
  }

  @override
  Widget build(BuildContext context) {
    final f = _f!;
    final c = ContexteEcran.maybeOf(context);
    final noms = [for (final ch in f.champs) ch.nom];
    return ListenableBuilder(
        listenable: Listenable.merge([f, if (widget.ecoute != null) widget.ecoute!]),
        builder: (context, _) {
          final filtre = FiltreTb(f);
          final sortie = SortieTb();
          final corps = widget.construire(context, filtre, sortie);
          _sortie = sortie;
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            pilBandeauAvance(f, noms, commandes: [
              // Deux gestes réservés : refusés, les commandes sont absentes (jamais grisées).
              if (peutExporterTableau(c))
                BoutonSigh(
                    key: Key('tb:exporter:${widget.nom}'),
                    libelle: 'Exporter',
                    icone: LucideIcons.download,
                    taille: TailleBouton.sm,
                    variante: VarianteBouton.secondaire,
                    onPressed: () => _exporter(filtre)),
              if (peutImprimerTableau(c))
                BoutonSigh(
                    key: Key('tb:imprimer:${widget.nom}'),
                    libelle: 'Imprimer',
                    icone: LucideIcons.printer,
                    taille: TailleBouton.sm,
                    variante: VarianteBouton.secondaire,
                    onPressed: () => _imprimer(filtre)),
            ]),
            const SizedBox(height: 16),
            corps,
          ]);
        });
  }
}
