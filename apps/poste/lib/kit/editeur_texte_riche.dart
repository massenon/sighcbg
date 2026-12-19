import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../core/jetons_shell.dart';
import 'bouton.dart';
import 'modale.dart';

/// `EditeurTexteRiche` : l'éditeur de texte riche du logiciel (type Quill, paquet `flutter_quill`, licence MIT). Le contenu est un document DELTA en JSON (chaîne) ; le RENDU (texte brut, HTML
/// assaini, lignes du PDF) est en Dart pur dans le domaine (`texte_riche.dart`). Le composant est HORS LIGNE : il ne charge rien d'Internet (aucune image, aucune police distante ; les liens ne
/// s'ouvrent pas d'ici).
///
///  * barre d'outils dans le style du kit, cibles de 36 × 36 px : gras, italique, souligné, titres 1 à 3, puces, numéros, alignement, annuler / rétablir ; raccourcis Ctrl+B, Ctrl+I, Ctrl+U,
///    Ctrl+Z, Ctrl+Y (ceux de l'éditeur) ;
///  * [lectureSeule] : le MÊME composant sans barre d'outils ni curseur, pour un texte figé ou un rôle sans droit (la commande de modification est ABSENTE, pas grisée) ;
///  * les tableaux ne sont PAS pris en charge : le paquet n'en propose pas dans son noyau (voir la doc `docs/modifications/editeur-texte-riche-modeles-rapports-23-11.md`).
///
/// [onChanged] reçoit le document JSON, ou `''` quand le texte est vide.
class EditeurTexteRiche extends StatefulWidget {
  const EditeurTexteRiche({
    super.key,
    this.valeur = '',
    this.onChanged,
    this.lectureSeule = false,
    this.hauteur = 200,
    this.indicatif,
    this.libelle,
    this.erreur = false,
    this.variables = const [],
    this.panneauVariables = false,
  });

  /// Le document Delta (JSON) ; vide : aucun texte. Un contenu qui n'est pas un document Delta (ancien texte brut) s'affiche comme texte simple, sans perte (voir `texteRicheDepuisTexte`).
  final String valeur;
  final ValueChanged<String>? onChanged;
  final bool lectureSeule;

  /// Hauteur de la zone d'écriture ; en lecture seule, la zone s'adapte au contenu (bornée par [hauteur]).
  final double hauteur;
  final String? indicatif;

  /// Le nom lu par les lecteurs d'écran.
  final String? libelle;
  final bool erreur;

  /// Les variables INSÉRABLES (sélecteur « Insérer une variable » de la barre d'outils) : un jeu FERMÉ défini par l'appelant (au domaine, jamais ici). Vide : pas de sélecteur.
  final List<VariableInsertable> variables;

  /// L'EXPLICATION DES VARIABLES (Direction, 25/11/2026) : sous la zone d'écriture, le panneau « Variables à utiliser », REPLIÉ par défaut : pour chaque variable de [variables] (jeu fourni par
  /// l'appelant, lu du moteur), le nom exact à écrire, ce qu'elle insère et un exemple de rendu, avec « Insérer » à la position du curseur (absent en lecture seule).
  final bool panneauVariables;

  @override
  State<EditeurTexteRiche> createState() => _EditeurTexteRicheState();
}

class _EditeurTexteRicheState extends State<EditeurTexteRiche> {
  late QuillController _c;
  final FocusNode _focus = FocusNode();
  final ScrollController _defile = ScrollController();
  String _dernier = '';
  bool _panneauOuvert = false;

  @override
  void initState() {
    super.initState();
    _c = _creer(widget.valeur);
    _dernier = widget.valeur;
  }

  QuillController _creer(String json) {
    Document doc;
    try {
      // RÉTRO-COMPATIBLE (25/11/2026) : un ancien TEXTE BRUT (champ multiligne d'avant l'éditeur riche) n'est pas un document Delta ; il s'ouvre tel quel, sans perte, et se réécrit en Delta.
      final source = (json.trim().isNotEmpty && texteRicheRefus(json) != null) ? texteRicheDepuisTexte(json) : json;
      doc = (texteRicheRefus(source) == null && !texteRicheVide(source)) ? Document.fromJson(_ops(source)) : Document();
    } catch (_) {
      doc = Document();
    }
    final c = QuillController(document: doc, selection: const TextSelection.collapsed(offset: 0), readOnly: widget.lectureSeule);
    c.addListener(_surChangement);
    return c;
  }

  static List<dynamic> _ops(String json) {
    final d = jsonDecode(json);
    return d is Map ? d['ops'] as List : d as List;
  }

  String _json() {
    final j = jsonEncode(_c.document.toDelta().toJson());
    return texteRicheVide(j) ? '' : j;
  }

  void _surChangement() {
    if (mounted) setState(() {}); // l'état des boutons suit la sélection
    final j = _json();
    if (j == _dernier) return;
    _dernier = j;
    widget.onChanged?.call(j);
  }

  @override
  void didUpdateWidget(EditeurTexteRiche old) {
    super.didUpdateWidget(old);
    if (old.lectureSeule != widget.lectureSeule) _c.readOnly = widget.lectureSeule;
    // Une valeur posée de l'extérieur (autre version, autre modèle) remplace le contenu ; l'écho de notre propre saisie n'y touche pas.
    if (widget.valeur != _dernier) {
      _c.removeListener(_surChangement);
      _c.dispose();
      _c = _creer(widget.valeur);
      _dernier = widget.valeur;
    }
  }

  @override
  void dispose() {
    _c.removeListener(_surChangement);
    _c.dispose();
    _focus.dispose();
    _defile.dispose();
    super.dispose();
  }

  bool _actif(Attribute a) {
    final s = _c.getSelectionStyle().attributes;
    final cur = s[a.key];
    if (cur == null) return false;
    return a.value == null ? true : cur.value == a.value;
  }

  void _bascule(Attribute a) => _c.formatSelection(_actif(a) ? Attribute.clone(a, null) : a);

  /// « Insérer une variable » : la liste fermée s'ouvre dans une modale du kit, groupée ; le choix s'écrit à la position du curseur (ou remplace la sélection).
  void _choisirVariable() {
    final groupes = <String, List<VariableInsertable>>{};
    for (final v in widget.variables) {
      (groupes[v.groupe] ??= []).add(v);
    }
    afficherModale<void>(context,
        titre: 'Insérer une variable',
        sousTitre: 'Remplacée par la valeur réelle à la délivrance du certificat ; l’aperçu montre des valeurs d’exemple.',
        taille: TailleModale.md,
        corps: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          for (final g in groupes.entries) ...[
            Padding(
                padding: const EdgeInsets.only(top: 8, bottom: 4),
                child: Text(g.key.toUpperCase(), style: const TextStyle(fontSize: 12, height: 16 / 12, fontWeight: FontWeight.w600, letterSpacing: 0.6, color: JetonsShell.slate500))),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final v in g.value)
                Builder(
                    builder: (ctx) => BoutonSigh(
                        key: Key('kit:texte-riche:variable:${v.cle}'),
                        libelle: v.libelle,
                        variante: VarianteBouton.secondaire,
                        taille: TailleBouton.sm,
                        onPressed: () {
                          Navigator.of(ctx, rootNavigator: true).pop();
                          _inserer(v.jeton);
                        })),
            ]),
          ],
        ]),
        pied: (fermer) => [BoutonSigh(libelle: 'Fermer', variante: VarianteBouton.secondaire, onPressed: fermer)]);
  }

  void _inserer(String texte) {
    final fin = _c.document.length - 1;
    final sel = _c.selection;
    final debut = sel.start.clamp(0, fin);
    final long = (sel.end.clamp(0, fin) - debut).clamp(0, fin - debut);
    _c.replaceText(debut, long, texte, TextSelection.collapsed(offset: debut + texte.length));
    _focus.requestFocus();
  }

  void _alignement(Attribute a) => _c.formatSelection(_actif(a) ? Attribute.clone(Attribute.leftAlignment, null) : a);

  @override
  Widget build(BuildContext context) {
    // La famille de caractères vient du thème (jamais écrite ici) : un style sans famille, hors d'un `Material`, retomberait sur la police d'erreur.
    final base = Theme.of(context).textTheme.bodyMedium ?? const TextStyle();
    final styles = DefaultStyles(
      paragraph: DefaultTextBlockStyle(base.copyWith(color: JetonsShell.slate900, fontSize: 14, height: 20 / 14), HorizontalSpacing.zero, const VerticalSpacing(0, 6), VerticalSpacing.zero, null),
      lists: DefaultListBlockStyle(base.copyWith(color: JetonsShell.slate900, fontSize: 14, height: 20 / 14), HorizontalSpacing.zero, const VerticalSpacing(0, 2), VerticalSpacing.zero, null, null),
      h1: DefaultTextBlockStyle(base.copyWith(color: JetonsShell.navy900, fontSize: 20, height: 28 / 20, fontWeight: FontWeight.w700), HorizontalSpacing.zero, const VerticalSpacing(8, 6), VerticalSpacing.zero, null),
      h2: DefaultTextBlockStyle(base.copyWith(color: JetonsShell.navy900, fontSize: 17, height: 24 / 17, fontWeight: FontWeight.w700), HorizontalSpacing.zero, const VerticalSpacing(6, 4), VerticalSpacing.zero, null),
      h3: DefaultTextBlockStyle(base.copyWith(color: JetonsShell.slate800, fontSize: 15, height: 22 / 15, fontWeight: FontWeight.w600), HorizontalSpacing.zero, const VerticalSpacing(4, 4), VerticalSpacing.zero, null),
    );
    final bordure = widget.erreur ? JetonsShell.danger400 : JetonsShell.slate300;
    final editeur = QuillEditor(
      controller: _c,
      focusNode: _focus,
      scrollController: _defile,
      config: QuillEditorConfig(
        placeholder: widget.indicatif,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        scrollable: !widget.lectureSeule,
        showCursor: !widget.lectureSeule,
        enableInteractiveSelection: true,
        customStyles: styles,
        // Hors ligne et sans surprise : aucun objet intégré, aucun lien ouvert d'ici.
        embedBuilders: const [],
        onLaunchUrl: (_) async {},
      ),
    );
    final zone = widget.lectureSeule
        ? ConstrainedBox(constraints: BoxConstraints(maxHeight: widget.hauteur), child: SingleChildScrollView(child: editeur))
        : SizedBox(height: widget.hauteur, child: editeur);
    return Semantics(
      container: true,
      label: widget.libelle,
      readOnly: widget.lectureSeule,
      child: Container(
        key: Key(widget.lectureSeule ? 'kit:texte-riche:lecture' : 'kit:texte-riche'),
        decoration: BoxDecoration(
            color: widget.lectureSeule ? JetonsShell.slate50 : Colors.white, borderRadius: BorderRadius.circular(8), border: Border.all(color: bordure)),
        clipBehavior: Clip.antiAlias,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          if (!widget.lectureSeule) _barre(),
          zone,
          if (widget.panneauVariables && widget.variables.isNotEmpty) _panneauVariables(),
        ]),
      ),
    );
  }

  /// « Variables à utiliser » : un en-tête cliquable (replié par défaut), puis une ligne par variable.
  Widget _panneauVariables() => Container(
        key: const Key('kit:texte-riche:variables'),
        decoration: const BoxDecoration(color: JetonsShell.slate50, border: Border(top: BorderSide(color: JetonsShell.slate200))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Semantics(
            button: true,
            expanded: _panneauOuvert,
            label: 'Variables à utiliser',
            excludeSemantics: true,
            child: InkWell(
              key: const Key('kit:texte-riche:variables:basculer'),
              onTap: () => setState(() => _panneauOuvert = !_panneauOuvert),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                child: Row(children: [
                  Icon(_panneauOuvert ? LucideIcons.chevronDown : LucideIcons.chevronRight, size: 16, color: JetonsShell.slate600),
                  const SizedBox(width: 6),
                  const Icon(LucideIcons.braces, size: 16, color: JetonsShell.navy700),
                  const SizedBox(width: 6),
                  Text('Variables à utiliser (${widget.variables.length})',
                      style: const TextStyle(fontSize: 13, height: 18 / 13, fontWeight: FontWeight.w600, color: JetonsShell.slate800)),
                  const SizedBox(width: 8),
                  const Expanded(
                      child: Text('Écrites entre doubles accolades, remplacées par la valeur réelle à la délivrance.',
                          overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, height: 16 / 12, color: JetonsShell.slate500))),
                ]),
              ),
            ),
          ),
          if (_panneauOuvert)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
                for (final v in widget.variables)
                  Container(
                    key: Key('kit:texte-riche:variables:${v.cle}'),
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: JetonsShell.slate200))),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                          SelectableText(v.jeton,
                              style: const TextStyle(fontFamily: 'LiberationMono', fontSize: 13, height: 18 / 13, fontWeight: FontWeight.w600, color: JetonsShell.navy800)),
                          const SizedBox(height: 2),
                          Text(v.insere.isEmpty ? v.libelle : v.insere, style: const TextStyle(fontSize: 12, height: 16 / 12, color: JetonsShell.slate700)),
                          if (v.exemple.isNotEmpty)
                            Text('Exemple de rendu : ${v.exemple}', style: const TextStyle(fontSize: 12, height: 16 / 12, color: JetonsShell.slate500)),
                        ]),
                      ),
                      if (!widget.lectureSeule) ...[
                        const SizedBox(width: 8),
                        BoutonSigh(
                            key: Key('kit:texte-riche:inserer:${v.cle}'),
                            libelle: 'Insérer',
                            icone: LucideIcons.plus,
                            variante: VarianteBouton.secondaire,
                            taille: TailleBouton.sm,
                            onPressed: () => _inserer(v.jeton)),
                      ],
                    ]),
                  ),
              ]),
            ),
        ]),
      );

  Widget _barre() => Container(
        decoration: const BoxDecoration(color: JetonsShell.slate50, border: Border(bottom: BorderSide(color: JetonsShell.slate200))),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        child: Wrap(spacing: 2, runSpacing: 2, crossAxisAlignment: WrapCrossAlignment.center, children: [
          _Outil(cle: 'gras', icone: LucideIcons.bold, aide: 'Gras (Ctrl+B)', actif: _actif(Attribute.bold), onTap: () => _bascule(Attribute.bold)),
          _Outil(cle: 'italique', icone: LucideIcons.italic, aide: 'Italique (Ctrl+I)', actif: _actif(Attribute.italic), onTap: () => _bascule(Attribute.italic)),
          _Outil(cle: 'souligne', icone: LucideIcons.underline, aide: 'Souligné (Ctrl+U)', actif: _actif(Attribute.underline), onTap: () => _bascule(Attribute.underline)),
          const _Separateur(),
          _Outil(cle: 'titre1', icone: LucideIcons.heading1, aide: 'Titre 1', actif: _actif(Attribute.h1), onTap: () => _bascule(Attribute.h1)),
          _Outil(cle: 'titre2', icone: LucideIcons.heading2, aide: 'Titre 2', actif: _actif(Attribute.h2), onTap: () => _bascule(Attribute.h2)),
          _Outil(cle: 'titre3', icone: LucideIcons.heading3, aide: 'Titre 3', actif: _actif(Attribute.h3), onTap: () => _bascule(Attribute.h3)),
          const _Separateur(),
          _Outil(cle: 'puces', icone: LucideIcons.list, aide: 'Liste à puces', actif: _actif(Attribute.ul), onTap: () => _bascule(Attribute.ul)),
          _Outil(cle: 'numeros', icone: LucideIcons.listOrdered, aide: 'Liste numérotée', actif: _actif(Attribute.ol), onTap: () => _bascule(Attribute.ol)),
          const _Separateur(),
          _Outil(cle: 'gauche', icone: LucideIcons.textAlignStart, aide: 'Aligner à gauche', actif: !_actif(Attribute.centerAlignment) && !_actif(Attribute.rightAlignment) && !_actif(Attribute.justifyAlignment), onTap: () => _c.formatSelection(Attribute.clone(Attribute.leftAlignment, null))),
          _Outil(cle: 'centre', icone: LucideIcons.textAlignCenter, aide: 'Centrer', actif: _actif(Attribute.centerAlignment), onTap: () => _alignement(Attribute.centerAlignment)),
          _Outil(cle: 'droite', icone: LucideIcons.textAlignEnd, aide: 'Aligner à droite', actif: _actif(Attribute.rightAlignment), onTap: () => _alignement(Attribute.rightAlignment)),
          _Outil(cle: 'justifie', icone: LucideIcons.textAlignJustify, aide: 'Justifier', actif: _actif(Attribute.justifyAlignment), onTap: () => _alignement(Attribute.justifyAlignment)),
          if (widget.variables.isNotEmpty) ...[
            const _Separateur(),
            _BoutonVariable(onTap: _choisirVariable),
          ],
          const _Separateur(),
          _Outil(cle: 'annuler', icone: LucideIcons.undo2, aide: 'Annuler (Ctrl+Z)', actif: false, onTap: _c.hasUndo ? () => _c.undo() : null),
          _Outil(cle: 'retablir', icone: LucideIcons.redo2, aide: 'Rétablir (Ctrl+Y)', actif: false, onTap: _c.hasRedo ? () => _c.redo() : null),
        ]),
      );
}

class _Separateur extends StatelessWidget {
  const _Separateur();
  @override
  Widget build(BuildContext context) => Container(width: 1, height: 20, margin: const EdgeInsets.symmetric(horizontal: 4), color: JetonsShell.slate300);
}

/// Un bouton de la barre : cible 36 × 36 px, état « actif » visible, infobulle qui dit aussi le raccourci.
class _Outil extends StatelessWidget {
  const _Outil({required this.cle, required this.icone, required this.aide, required this.actif, required this.onTap});
  final String cle;
  final IconData icone;
  final String aide;
  final bool actif;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        toggled: actif,
        enabled: onTap != null,
        label: aide,
        excludeSemantics: true,
        child: Tooltip(
          message: aide,
          waitDuration: const Duration(milliseconds: 500),
          child: InkWell(
            key: Key('kit:texte-riche:outil:$cle'),
            borderRadius: BorderRadius.circular(6),
            onTap: onTap,
            child: Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(color: actif ? JetonsShell.navy100 : Colors.transparent, borderRadius: BorderRadius.circular(6)),
              child: Icon(icone, size: 18, color: onTap == null ? JetonsShell.slate300 : (actif ? JetonsShell.navy900 : JetonsShell.slate700)),
            ),
          ),
        ),
      );
}

/// Une variable insérable par le sélecteur « Insérer une variable » : [jeton] est ce qui s'écrit dans le texte (`{{cle}}`), [groupe] regroupe le sélecteur. Le jeu est défini par l'appelant.
class VariableInsertable {
  const VariableInsertable(this.cle, this.libelle, this.groupe, {this.insere = '', this.exemple = ''}) : jeton = '{{$cle}}';
  final String cle;
  final String libelle;
  final String groupe;
  final String jeton;

  /// Ce que la variable insère (panneau « Variables à utiliser ») ; vide : le libellé.
  final String insere;

  /// Un exemple de rendu (fictif).
  final String exemple;
}

/// Le bouton « Insérer une variable » de la barre d'outils : icône et libellé visibles (une cible de 36 px de haut).
class _BoutonVariable extends StatelessWidget {
  const _BoutonVariable({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: 'Insérer une variable',
        excludeSemantics: true,
        child: InkWell(
          key: const Key('kit:texte-riche:outil:variable'),
          borderRadius: BorderRadius.circular(6),
          onTap: onTap,
          child: Container(
            height: 36,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(color: JetonsShell.navy50, borderRadius: BorderRadius.circular(6)),
            child: const Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(LucideIcons.braces, size: 16, color: JetonsShell.navy700),
              SizedBox(width: 6),
              Text('Insérer une variable', style: TextStyle(fontSize: 12, height: 16 / 12, fontWeight: FontWeight.w600, color: JetonsShell.navy700)),
            ]),
          ),
        ),
      );
}
