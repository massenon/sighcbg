import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../donnees/magasin.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import 'mvt_commun.dart';
import 'v2_commun.dart' show ecrireImpactComptable;

/// Le contexte d'une feuille d'inventaire. Dans la maquette il voyage par l'ADRESSE (`#magasin=gros&type=Mensuel…`) : une modale tient son contexte
/// de l'écran qui l'ouvre, une page se charge à froid et ne sait rien. Ici la navigation ne porte pas de paramètres : le registre dépose l'en-tête
/// dans [AdresseFeuille.enAttente], la feuille le consomme UNE fois à l'ouverture (usage unique, comme le retour du verrou de session). Ouverte
/// à froid, la feuille prend les valeurs par défaut de la maquette : magasin gros, type « Ponctuel », tous les articles.
class EnteteInventaire {
  const EnteteInventaire({this.magasin = 'gros', this.type = 'Ponctuel', this.date, this.perimetre = 'Tous les articles', this.operateur, this.retour = 'm6-inventaire'});
  final String magasin;
  final String type;
  final String? date;
  final String perimetre;
  final String? operateur;
  final String retour;
}

class AdresseFeuille {
  AdresseFeuille._();
  static EnteteInventaire? enAttente;
  static EnteteInventaire? _consommer() {
    final e = enAttente;
    enAttente = null;
    return e;
  }
}

/// `m6-inventaire-feuille` — la feuille de comptage : une PAGE, pas une fenêtre (on y compte deux cents articles, un par un, la main sur le rayon).
///
/// ELLE PORTE SUR UN MAGASIN NOMMÉ. Le stock théorique lu, l'écart calculé et la régularisation écrite portent tous sur CE stock — gros ou détail,
/// jamais le total des deux : compter les rayons de la pharmacie d'urgence et régulariser le magasin central était le défaut corrigé le 21/09/2026.
/// Les règles (théorique, écart au CUMP, un mouvement de régularisation par écart, jamais sous zéro) sont dans `packages/domaine`.
///
/// ON NE QUITTE PAS LA PAGE À LA VALIDATION, et c'est délibéré : l'annulation est une FONCTION — elle restitue les stocks et retire les mouvements —
/// et une fonction ne traverse pas une navigation. Partir au registre afficherait un message d'où « Annuler » aurait disparu, juste après
/// l'opération qui en a le plus besoin. La feuille se referme donc sur son résultat, et c'est l'agent qui repart.
class EcranInventaireFeuille extends StatefulWidget with EcranMaquette {
  const EcranInventaireFeuille({super.key});

  @override
  String get titre => 'Feuille d’inventaire';

  @override
  String get description => 'Comptage physique article par article sur un magasin nommé, écarts calculés en direct et valorisés au CUMP.';

  @override
  String get regle =>
      'Le comptage porte sur un magasin nommé : le stock théorique, l’écart et la régularisation ne concernent que lui. La validation écrit un mouvement de régularisation par écart (justificatif = référence de l’inventaire) — le stock ne se corrige jamais sans laisser de trace, et jamais en dessous de zéro.';

  /// « Valider l'inventaire » dans l'en-tête de la page : un raccourci vers la même fonction que le bouton du pied.
  @override
  List<Widget> actionsEntete(BuildContext context) {
    final c = ContexteEcran.maybeOf(context);
    if (c == null || !c.droit.editer) return const [];
    return [
      BoutonSigh(libelle: 'Valider l’inventaire', icone: LucideIcons.check, taille: TailleBouton.sm, onPressed: () => _EtatFeuille._courant?.valider()),
    ];
  }

  @override
  State<EcranInventaireFeuille> createState() => _EtatFeuille();
}

class _EtatFeuille extends State<EcranInventaireFeuille> {
  static _EtatFeuille? _courant;

  late final EnteteInventaire _entete;
  late final String _magasin;
  late final String _date;
  late final String _operateur;
  List<Fiche> _cible = const [];
  final Map<String, TextEditingController> _saisies = {};
  final Map<String, String> _edites = {};

  /// Les articles que l'agent déclare « NON COMPTÉS » (Q12) : ligne enregistrée comme telle, ni écart ni régularisation.
  final Set<String> _nonComptes = {};
  String _filtre = '';
  Fiche? _valide;
  bool _pret = false;

  /// Le lot du comptage IMPORTÉ dont les quantités ont été reprises dans cette feuille (`null` : saisie à la main). Le comptage n'est qu'une saisie : la
  /// régularisation du stock reste le geste de « Valider l'inventaire », jamais automatique.
  String? _lotComptage;
  final List<Fiche> _comptagesRepris = [];

  String get _label => magasinLabelInventaire(_magasin);

  void _preparer(ContexteEcran c) {
    _pret = true;
    _courant = this;
    _entete = AdresseFeuille._consommer() ?? const EnteteInventaire();
    _magasin = _entete.magasin == 'detail' ? 'detail' : 'gros';
    _date = _entete.date ?? iso(c.aujourdhui);
    _operateur = _entete.operateur ?? acteur(c).nom;
    _cible = ciblesInventaire(produitsActifs(c), _entete.perimetre);
    _reprendreComptageImporte(c);
  }

  /// Reprend, pour ce magasin, les quantités du DERNIER comptage importé (`imp-inventaire`) non encore régularisé : elles s'affichent dans la colonne « Physique »,
  /// modifiables, et l'agent valide (ou non) lui-même. Un comptage d'un autre magasin n'est jamais repris (la feuille porte sur UN magasin nommé).
  void _reprendreComptageImporte(ContexteEcran c) {
    final ouverts = [
      for (final x in c.magasin.collection('comptagesInventaire').actives)
        if (x['magasin'] == _magasin && x['regularise'] != true) x
    ];
    if (ouverts.isEmpty) return;
    final dernier = ouverts.map((x) => '${x['lot']}').reduce((a, b) => a.compareTo(b) >= 0 ? a : b);
    final ids = {for (final p in _cible) '${p['id']}'};
    for (final x in ouverts.where((x) => '${x['lot']}' == dernier && ids.contains('${x['produitId']}'))) {
      _edites['${x['produitId']}'] = nombreBrut(n(x['physique']));
      _comptagesRepris.add(x);
    }
    if (_comptagesRepris.isNotEmpty) _lotComptage = dernier;
  }

  @override
  void dispose() {
    if (_courant == this) _courant = null;
    for (final t in _saisies.values) {
      t.dispose();
    }
    super.dispose();
  }

  /// Une ligne est COMPTÉE quand sa case porte un nombre (décision AP de la Direction, 23/11/2026) : la case part VIDE, et un article dont la case reste vide reste « non compté » (jamais zéro,
  /// jamais son stock théorique recopié). Une case saisie mais illisible n'est pas un comptage.
  bool _compte(Fiche p) {
    final t = (_edites['${p['id']}'] ?? '').trim().replaceAll(',', '.');
    return t.isNotEmpty && num.tryParse(t) != null;
  }

  /// Les articles du périmètre que l'agent n'a pas comptés : la case vide, ou la déclaration explicite « non compté ».
  Set<String> _nonComptesEffectifs() => {for (final p in _cible) if (!_compte(p) || _nonComptes.contains('${p['id']}')) '${p['id']}'};

  Fiche _ligne(Fiche p) => ligneComptage(p, _magasin, _compte(p) ? n(_edites['${p['id']}']!.replaceAll(',', '.')) : stockTheorique(p, _magasin),
      nonCompte: !_compte(p) || _nonComptes.contains('${p['id']}'));

  TextEditingController _ctl(Fiche p) => _saisies.putIfAbsent('${p['id']}', () => TextEditingController(text: _edites['${p['id']}'] ?? ''));

  static String nombreBrut(num v) => v == v.truncate() ? '${v.toInt()}' : '$v';

  void valider() {
    if (!mounted || _valide != null) return;
    final c = ContexteEcran.of(context);
    if (!c.droit.editer) return;
    final m = c.magasin;
    final inventaires = m.collection('inventaires');
    final mouvements = m.collection('mouvements');
    final produits = m.collection('produits');
    final v = validerInventaire(
      entete: {'magasin': _magasin, 'type': _entete.type, 'date': _date, 'perimetre': _entete.perimetre, 'operateur': _operateur},
      cible: _cible,
      physiques: {for (final p in _cible) if (_compte(p)) '${p['id']}': n(_edites['${p['id']}']!.replaceAll(',', '.'))},
      nonComptes: _nonComptesEffectifs(),
      inventaires: inventaires.toutes,
      mouvements: mouvements.toutes,
    );
    final annulations = <VoidCallback>[];
    final res = inventaires.inserer(v.inventaire, prefixe: 'INV');
    annulations.add(res.annuler);
    // La régularisation : le magasin compté, et le total qui en découle — un mouvement par écart, justificatif = n° d'inventaire (RG-03).
    for (var i = 0; i < v.produits.length; i++) {
      produits.mettreAJour(v.produits[i].id, v.produits[i].patch);
      annulations.add(mouvements.inserer(v.mouvements[i], prefixe: 'MVT').annuler);
    }
    // Les quantités reprises d'un comptage importé sont désormais régularisées : le comptage porte la référence de l'inventaire qui les a consommées.
    final comptages = c.magasin.collection('comptagesInventaire');
    for (final x in _comptagesRepris) {
      comptages.mettreAJour(x['id'], {'regularise': true, 'inventaire': v.inventaire['reference']});
    }
    annulations.add(() {
      for (final x in _comptagesRepris) {
        comptages.mettreAJour(x['id'], {'regularise': false, 'inventaire': null});
      }
    });
    // L'IMPACT COMPTABLE (Direction, 06/12/2026) : manquants et excédents passent en pièces ÉQUILIBRÉES (RG-10), comptes lus à l'automatisation du plan.
    var ecrites = 0;
    for (final impact in stkImpactInventaire(v.inventaire)) {
      final e = ecrireImpactComptable(context, c, impact, pieceId: res.fiche['id']);
      if (e == null) continue;
      ecrites += e.ecritures.length;
      annulations.add(e.annuler);
    }
    final avant = v.avant;
    final nbEcarts = v.inventaire['nbEcarts'];
    final nbNc = n(v.inventaire['nbNonComptes']).toInt();
    annonce(context, 'Inventaire ${v.inventaire['reference']} validé — $nbEcarts écart(s) régularisé(s) sur le ${_label.toLowerCase()}${nbNc > 0 ? ', $nbNc article(s) non compté(s) laissé(s) tels quels' : ''}.',
        detail: ecrites > 0 ? '$ecrites ligne(s) d’écriture comptable passée(s) en brouillon (écart d’inventaire, pièce équilibrée).' : null,
        duree: const Duration(seconds: 12), annuler: () {
      for (final a in avant) {
        produits.mettreAJour(a.id, a.patch);
      }
      for (final u in annulations) {
        u();
      }
    });
    setState(() => _valide = res.fiche);
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    if (!_pret) _preparer(c);
    if (!c.droit.editer) {
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const NoteSigh('Votre profil consulte les inventaires sans les saisir. Le comptage appartient au gestionnaire de stock et au pharmacien.',
            ton: TonSigh.attention, icone: LucideIcons.lock),
        const SizedBox(height: 12),
        BoutonSigh(libelle: 'Revenir au registre', icone: LucideIcons.arrowLeft, variante: VarianteBouton.secondaire, onPressed: () => c.aller(_entete.retour)),
      ]);
    }
    final vals = [for (final p in _cible) _ligne(p)];
    final ecarts = vals.where((x) => x['nonCompte'] != true && n(x['ecart']) != 0).toList();
    final nonComptes = vals.where((x) => x['nonCompte'] == true).length;
    final valeurEcarts = ecarts.fold<num>(0, (a, x) => a + n(x['valeur']));
    final principal = _valide == null ? _comptage(vals) : _resultat(c, _valide!);
    final aside = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      CarteSigh(
          titre: 'Enchaînement du parcours',
          child: Column(children: [
            _etape('Lancement', '${_entete.type} — $_label', 'Étape 1', JetonsShell.success600),
            _etape('Comptage physique', '${nombre(_cible.length)} article(s) au périmètre « ${_entete.perimetre} »', 'Étape 2', JetonsShell.navy700),
            _etape('Validation', 'L’inventaire est enregistré et les écarts régularisés', 'Étape 3', JetonsShell.info600),
            _etape('Mouvements de régularisation', 'Un mouvement par écart, justificatif = n° d’inventaire (M6)', 'Étape 4', JetonsShell.warning600),
            _etape('État d’inventaire', 'Pièce signée magasinier, pharmacien et Direction', 'Étape 5', JetonsShell.slate600, dernier: true),
          ])),
      const SizedBox(height: 16),
      // COMPTAGE À L'AVEUGLE (Direction, 06/12/2026) : tant que l'inventaire n'est pas validé, ni stock théorique, ni écart, ni valeur ne paraissent à l'écran.
      if (_valide == null)
        CarteSigh(
            titre: 'Comptage en cours',
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              KpiSigh(libelle: 'Articles à compter', valeur: nombre(vals.length), icone: LucideIcons.package),
              const SizedBox(height: 12),
              KpiSigh(libelle: 'Articles non comptés', valeur: nombre(nonComptes), icone: LucideIcons.circleHelp, ton: nonComptes > 0 ? TonSigh.attention : TonSigh.neutre),
            ]))
      else
      CarteSigh(
          titre: 'Écarts constatés',
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            KpiSigh(libelle: 'Articles inventoriés', valeur: nombre(vals.length), icone: LucideIcons.package),
            const SizedBox(height: 12),
            KpiSigh(
                libelle: 'Écarts constatés',
                valeur: nombre(ecarts.length),
                icone: LucideIcons.triangleAlert,
                ton: ecarts.isNotEmpty ? TonSigh.attention : TonSigh.succes),
            const SizedBox(height: 12),
            KpiSigh(libelle: 'Valeur des écarts', valeur: money(valeurEcarts), icone: LucideIcons.wallet, ton: valeurEcarts < 0 ? TonSigh.danger : TonSigh.succes),
            const SizedBox(height: 12),
            KpiSigh(libelle: 'Articles non comptés', valeur: nombre(nonComptes), icone: LucideIcons.circleHelp, ton: nonComptes > 0 ? TonSigh.attention : TonSigh.neutre),
          ])),
      const SizedBox(height: 16),
      CarteSigh(
          titre: 'La feuille en cours',
          child: DescListeSigh([
            ('Magasin', _label),
            ('Type', _entete.type),
            ('Date', dateDe(_date)),
            ('Périmètre', _entete.perimetre),
            ('Réalisé par', _operateur),
          ])),
    ]);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      LayoutBuilder(builder: (_, w) {
        if (w.maxWidth >= 1024) {
          return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(flex: 2, child: principal),
            const SizedBox(width: 16),
            Expanded(child: aside),
          ]);
        }
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [principal, const SizedBox(height: 16), aside]);
      }),
      if (_valide == null && nonComptes > 0) ...[
        const SizedBox(height: 16),
        NoteSigh(
            key: const Key('inv:note-non-comptes'),
            '${nombre(nonComptes)} article(s) non compté(s) : la validation n’est pas bloquée, ils restent « non comptés » (ni écart, ni régularisation) et le registre le dit. $noteNonCompte',
            ton: TonSigh.attention,
            icone: LucideIcons.circleHelp),
      ],
      const SizedBox(height: 16),
      Container(
        padding: const EdgeInsets.only(top: 16),
        decoration: const BoxDecoration(border: Border(top: BorderSide(color: JetonsShell.slate200))),
        child: Wrap(alignment: WrapAlignment.end, spacing: 8, runSpacing: 8, children: [
          BoutonSigh(libelle: 'Annuler', icone: LucideIcons.x, variante: VarianteBouton.secondaire, onPressed: () => c.aller(_entete.retour)),
          BoutonSigh(libelle: 'Valider l’inventaire', icone: LucideIcons.check, onPressed: valider),
        ]),
      ),
    ]);
  }

  Widget _etape(String titre, String detail, String date, Color couleur, {bool dernier = false}) => Padding(
        padding: EdgeInsets.only(bottom: dernier ? 0 : 12),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(padding: const EdgeInsets.only(top: 5), child: Container(width: 10, height: 10, decoration: BoxDecoration(color: couleur, shape: BoxShape.circle))),
          const SizedBox(width: 10),
          Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(titre, style: const TextStyle(color: JetonsShell.slate800, fontSize: 14, height: 20 / 14, fontWeight: FontWeight.w500)),
            Text(detail, style: const TextStyle(color: JetonsShell.slate500, fontSize: 12, height: 16 / 12)),
            Text(date, style: const TextStyle(color: JetonsShell.slate400, fontSize: 11, height: 15 / 11)),
          ])),
        ]),
      );

  // --------------------------------------------------------------------------
  // Le comptage
  // --------------------------------------------------------------------------
  Widget _comptage(List<Fiche> vals) {
    final q = _filtre.trim().toLowerCase();
    final visibles = [
      for (final x in vals)
        if (q.isEmpty || '${(x['produit'] as Map)['designation']} ${(x['produit'] as Map)['code']}'.toLowerCase().contains(q)) x
    ];
    Widget entete(String t, {bool droite = false, int flex = 1}) => Expanded(
        flex: flex,
        child: Text(t.toUpperCase(), textAlign: droite ? TextAlign.right : TextAlign.left, style: const TextStyle(color: JetonsShell.slate500, fontSize: 12, fontWeight: FontWeight.w600, letterSpacing: 0.6)));
    return CarteSigh(
      titre: 'Comptage — ${_entete.perimetre}',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (_lotComptage != null) ...[
          NoteSigh(
              '${nombre(_comptagesRepris.length)} quantité(s) reprise(s) du comptage importé (lot $_lotComptage). Elles restent modifiables ; rien n’est régularisé tant que vous n’avez pas validé l’inventaire.',
              ton: TonSigh.info,
              icone: LucideIcons.fileUp),
          const SizedBox(height: 12),
        ],
        NoteSigh(
            'Comptage à l’aveugle : saisir la quantité physique comptée de chaque article. Le stock théorique du $_label n’est pas montré ; les écarts, valorisés au CUMP, paraissent après la validation.',
            icone: LucideIcons.clipboardList),
        const SizedBox(height: 12),
        TextField(
            key: const Key('inv:filtre'),
            style: styleSaisie,
            decoration: decorationChamp(indicatif: 'Filtrer par désignation ou code…'),
            onChanged: (v) => setState(() => _filtre = v)),
        const SizedBox(height: 12),
        Container(
          decoration: BoxDecoration(border: Border.all(color: JetonsShell.slate200), borderRadius: BorderRadius.circular(8)),
          child: Column(children: [
            Container(
                color: JetonsShell.slate50,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                child: Row(children: [
                  entete('Article', flex: 4),
                  entete('Physique', droite: true, flex: 2),
                  entete('Non compté', droite: true),
                ])),
            SizedBox(
              height: 512,
              child: ListView.builder(
                itemCount: visibles.length,
                itemBuilder: (_, i) => _rangee(visibles[i]),
              ),
            ),
          ]),
        ),
      ]),
    );
  }

  Widget _rangee(Fiche x) {
    final pr = x['produit'] as Fiche;
    final nc = x['nonCompte'] == true;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: const BoxDecoration(border: Border(top: BorderSide(color: JetonsShell.slate100))),
      child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
        Expanded(
            flex: 4,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${pr['designation']}', style: const TextStyle(color: JetonsShell.slate700, fontSize: 14, height: 20 / 14)),
              Text('${pr['code']}', style: styleMono.copyWith(color: JetonsShell.slate400)),
            ])),
        Expanded(
            flex: 2,
            child: Align(
              alignment: Alignment.centerRight,
              child: SizedBox(
                  width: 96,
                  child: TextField(
                    key: Key('inv:${pr['code']}'),
                    controller: _ctl(pr),
                    enabled: !_nonComptes.contains('${pr['id']}'),
                    textAlign: TextAlign.right,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    style: styleSaisie,
                    decoration: decorationChamp(),
                    onChanged: (v) => setState(() => _edites['${pr['id']}'] = v),
                  )),
            )),
        Expanded(
            child: Align(
                alignment: Alignment.centerRight,
                child: Checkbox(
                    key: Key('inv:nc:${pr['code']}'),
                    value: nc,
                    onChanged: (v) => setState(() {
                          if (v == true) {
                            _nonComptes.add('${pr['id']}');
                          } else {
                            _nonComptes.remove('${pr['id']}');
                          }
                        })))),
      ]),
    );
  }

  // --------------------------------------------------------------------------
  // La feuille se referme sur son résultat
  // --------------------------------------------------------------------------
  Widget _resultat(ContexteEcran c, Fiche enr) => CarteSigh(
        titre: 'Inventaire ${enr['reference']} — validé',
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          DescListeSigh([
            ('Référence', enr['reference']),
            ('Magasin', _label),
            ('Type', enr['type']),
            ('Périmètre', enr['perimetre']),
            ('Articles inventoriés', nombre(enr['nbArticles'])),
            ('Écarts régularisés', nombre(enr['nbEcarts'])),
            ('Articles non comptés', nombre(enr['nbNonComptes'] ?? 0)),
            ('Valeur des écarts', money(enr['valeurEcart'] ?? 0)),
          ]),
          const SizedBox(height: 12),
          // L'ÉCART APPARAÎT APRÈS LA VALIDATION (comptage à l'aveugle) : théorique, compté, écart et valeur de chaque article.
          CarteSigh(
              titre: 'Écarts constatés',
              sansRemplissage: true,
              child: MiniTableauSigh(colonnes: [
                ColonneMini('Article', (l) => '${l['designation'] ?? l['produit'] ?? ''}'),
                ColonneMini('Théorique', (l) => nombre(l['theorique']), droite: true),
                ColonneMini('Compté', (l) => l['nonCompte'] == true ? libelleNonCompte : nombre(l['physique']), droite: true),
                ColonneMini('Écart', (l) => l['nonCompte'] == true ? '—' : '${n(l['ecart']) > 0 ? '+' : ''}${nombre(l['ecart'])}', droite: true),
                ColonneMini('Valeur', (l) => l['nonCompte'] == true ? '—' : m(l['valeur']), droite: true),
              ], lignes: [
                for (final l in (enr['lignes'] as List? ?? const []))
                  if (l is Map && (l['nonCompte'] == true || n(l['ecart']) != 0)) l.cast<String, Object?>()
              ])),
          const SizedBox(height: 12),
          const NoteSigh(
              'Les mouvements de régularisation sont écrits. Tant que le message est affiché, « Annuler » revient sur l’opération entière — stocks et mouvements compris.',
              icone: LucideIcons.undo2),
          const SizedBox(height: 12),
          Align(
              alignment: Alignment.centerLeft,
              child: BoutonSigh(
                  libelle: 'Revenir au registre des inventaires', icone: LucideIcons.arrowLeft, onPressed: () => c.aller(_entete.retour))),
        ]),
      );
}
