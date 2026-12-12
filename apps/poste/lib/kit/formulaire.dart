import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../core/jetons_shell.dart';
import 'editeur_texte_riche.dart';
import 'oeil_mot_de_passe.dart';
import 'suivi_modales.dart';

enum TypeChamp {
  texte,
  nombre,
  date,

  /// `datetime-local` : « 2026-08-16T09:00 » (heure locale, sans fuseau).
  dateHeure,
  email,
  tel,
  textarea,
  select,
  multiselect,
  case_,
  section,

  /// `type="password"` : la saisie est masquée (M14 — le mot de passe est saisi, il n'est pas gardé).
  motDePasse,

  /// Texte riche (éditeur type Quill, [EditeurTexteRiche]) : la valeur est le document Delta en JSON (chaîne), vide quand le texte est vide.
  texteRiche
}

/// Largeur d'un champ dans la grille à SIX colonnes : `demi` (3), `tiers` (2), `plein` (6). Six se divise par deux ET par trois.
enum ColChamp {
  /// Un sixième de la largeur : deux champs étroits (quantité, prix) à côté de deux champs d'un tiers, sur une seule rangée.
  sixieme(1),
  demi(3),
  tiers(2),

  /// Deux tiers de la largeur : le champ large d'une rangée dont l'autre champ occupe un tiers (« Code » étroit, « Raison sociale » large, 10/12/2026).
  deuxTiers(4),
  plein(6);

  const ColChamp(this.colonnes);
  final int colonnes;
}

class OptionChamp {
  const OptionChamp(this.valeur, [String? libelle])
      : libelle = libelle ?? valeur;
  final String valeur;
  final String libelle;
}

/// CRÉATION À LA VOLÉE depuis une liste (Direction, 08/12/2026 : « Créer son dossier » quand la patiente n'est pas dans la liste). Une ligne de plus au bas du panneau
/// de la liste ; [creer] ouvre la création (sa propre modale, ses propres règles) et rend l'option créée, qui est AJOUTÉE à la liste et SÉLECTIONNÉE sans rien perdre de la
/// saisie en cours ; `null` (abandon ou refus) ne change rien. [visible] décide si la ligne existe pour l'agent (une commande interdite est absente, jamais grisée) ; il reçoit
/// le contexte du CHAMP (sous l'écran ou la modale), pas celui du panneau.
class CreationVolee {
  const CreationVolee({required this.libelle, required this.creer, this.visible});
  final String libelle;
  final Future<OptionChamp?> Function(BuildContext champ) creer;
  final bool Function(BuildContext champ)? visible;
}

class ChampDef {
  const ChampDef({
    required this.nom,
    required this.libelle,
    this.type = TypeChamp.texte,
    this.requis = false,
    this.col = ColChamp.demi,
    this.options = const [],
    this.aide,
    this.indicatif,
    this.lignes = 3,
    this.condition,
    this.valider,
    this.recherche,
    this.sansPreselection = false,
    this.requisSi,
    this.saisieLibre = false,
    this.suggestions = const [],
    this.variables = const [],
    this.panneauVariables = false,
    this.lectureSeule = false,
    this.proposition,
    this.propositionDepend,
    this.stockageTexte = false,
    this.creation,
  });

  /// Séparateur de section : `col-span-6 border-t pt-3`, libellé 12/16 en 600, majuscules, interlettrage large.
  const ChampDef.section(this.libelle)
      : nom = '',
        type = TypeChamp.section,
        requis = false,
        col = ColChamp.plein,
        options = const [],
        aide = null,
        indicatif = null,
        lignes = 3,
        condition = null,
        valider = null,
        recherche = null,
        sansPreselection = false,
        requisSi = null,
        saisieLibre = false,
        suggestions = const [],
        variables = const [],
        panneauVariables = false,
        lectureSeule = false,
        proposition = null,
        propositionDepend = null,
        stockageTexte = false,
        creation = null;

  final String nom;
  final String libelle;
  final TypeChamp type;
  final bool requis;
  final ColChamp col;
  final List<OptionChamp> options;
  final String? aide;
  final String? indicatif;
  final int lignes;

  /// « N'apparaît que si le champ `controle` prend l'une des valeurs `quand` ». Un champ masqué ne se valide ni ne s'enregistre.
  final ({String controle, List<String> quand})? condition;
  final String? Function(Object? valeur, Map<String, Object?> valeurs)? valider;

  /// `null` : automatique (panneau à recherche dès 9 entrées, comme `U.combo`).
  final bool? recherche;

  /// RIEN EN DUR : un champ obligatoire à liste ne présélectionne PAS sa première entrée (le logiciel n'invente pas une valeur que l'agent n'a pas choisie : sexe,
  /// catégorie…) ; la saisie reste vide et le formulaire l'exige.
  final bool sansPreselection;

  /// Obligatoire SOUS CONDITION (selon les autres valeurs du formulaire) : le titre d'un document de type « Autres ». Le refus est le même que celui d'un champ requis.
  final bool Function(Map<String, Object?> valeurs)? requisSi;

  /// Liste à choix multiples qui accepte aussi une SAISIE LIBRE (allergie ou antécédent absent de la liste) : une ligne de saisie au bas du panneau ajoute la valeur
  /// à la sélection. La liste n'est jamais bloquante.
  final bool saisieLibre;

  /// Champ TEXTE à saisie libre avec suggestions facultatives (quartiers déjà connus) : elles s'offrent sous le champ, jamais imposées.
  final List<String> suggestions;

  /// Texte riche : les variables insérables (sélecteur « Insérer une variable »), jeu fermé fourni par l'appelant.
  final List<VariableInsertable> variables;

  /// Texte riche : sous le champ, le panneau « Variables à utiliser » (chaque variable, ce qu'elle insère, un exemple, « Insérer » à la position du curseur), lu de [variables].
  final bool panneauVariables;

  /// Texte riche : affiché en LECTURE SEULE (sans barre d'outils) ; la valeur reste celle du formulaire.
  final bool lectureSeule;

  /// La valeur PROPOSÉE du champ à partir des autres : recalculée à chaque changement du champ [propositionDepend] (le texte du modèle quand on change de type de pièce).
  final String Function(Map<String, Object?> valeurs)? proposition;
  final String? propositionDepend;

  /// Texte riche RÉTRO-COMPATIBLE (audit du 25/11/2026) : un champ multiligne d'avant l'éditeur riche garde son nom et son TEXTE BRUT ([nom] : impressions, exports, recherche, synchronisation
  /// inchangés) ; le document Delta est rangé à côté, sous [nomRiche]. À l'ouverture, le Delta est relu s'il existe, sinon l'ancien texte brut est converti sans perte.
  final bool stockageTexte;

  /// Liste simple : la ligne de création à la volée (« Créer son dossier »), `null` sans elle.
  final CreationVolee? creation;

  /// Le champ qui porte le document Delta d'un champ à [stockageTexte] : `<nom>Riche`.
  String get nomRiche => '${nom}Riche';
}

/// Le document Delta d'une valeur de champ riche : un Delta lisible tel quel, un ancien texte brut converti (sans perte), vide sinon.
String deltaDeValeur(Object? v) {
  final s = '${v ?? ''}';
  if (s.trim().isEmpty) return '';
  return texteRicheRefus(s) == null ? s : texteRicheDepuisTexte(s);
}

/// La valeur INITIALE d'un champ riche à [ChampDef.stockageTexte] dans une fiche : son Delta (`<nom>Riche`) s'il existe, sinon son ancien texte brut converti.
String valeurRicheDeFiche(Map<String, Object?> fiche, String nom) {
  final riche = '${fiche['${nom}Riche'] ?? ''}';
  return riche.trim().isNotEmpty && !texteRicheVide(riche) ? riche : deltaDeValeur(fiche[nom]);
}

/// Les documents `<nom>Riche` d'une saisie validée (champs à [ChampDef.stockageTexte]), à ranger avec la fiche à côté du texte brut ([noms] : les noms des champs). Un champ vidé
/// range un document vide : l'ancienne mise en forme ne revient pas à l'ouverture suivante (RD-N76, 09/12/2026).
Map<String, Object?> richesDe(Map<String, Object?> v, List<String> noms) => {for (final n in noms) '${n}Riche': '${v['${n}Riche'] ?? ''}'};

/// Les valeurs INITIALES d'un formulaire pour des champs riches à [ChampDef.stockageTexte] lus d'une fiche : le texte brut et le document (`<nom>Riche`).
Map<String, Object?> initialRiches(Map<String, Object?> fiche, List<String> noms) => {
      for (final n in noms) ...{n: '${fiche[n] ?? ''}', '${n}Riche': '${fiche['${n}Riche'] ?? ''}'},
    };

/// État d'un formulaire. Les valeurs sont des chaînes (texte, date ISO, nombre saisi), des `bool` (case) ou des `List<String>`.
class ControleurFormulaire extends ChangeNotifier {
  ControleurFormulaire(this.champs, [Map<String, Object?> initial = const {}]) {
    for (final c in champs) {
      if (c.type == TypeChamp.section) continue;
      var v = initial[c.nom];
      if (c.type == TypeChamp.texteRiche && c.stockageTexte) v = valeurRicheDeFiche(initial, c.nom);
      // Une liste à choix multiples reçoit parfois d'une fiche ancienne un TEXTE (« Pénicilline, Aspirine ») : la modale d'édition levait une erreur de type (cliquet du 25/11/2026).
      // Le texte devient la liste de ses éléments, rien n'est perdu.
      if (c.type == TypeChamp.multiselect && v is String) v = [for (final x in v.split(RegExp(r'\s*[,;\n]\s*'))) if (x.trim().isNotEmpty) x.trim()];
      if (c.type == TypeChamp.multiselect && v is List && v is! List<String>) v = [for (final x in v) '$x'];
      // Une liste native sélectionne d'office sa première entrée : conservé pour les champs obligatoires.
      if (c.type == TypeChamp.select &&
          c.requis &&
          !c.sansPreselection &&
          (v == null || v == '') &&
          c.options.isNotEmpty) v = c.options.first.valeur;
      _valeurs[c.nom] = v ??
          (c.type == TypeChamp.multiselect
              ? <String>[]
              : c.type == TypeChamp.case_
                  ? false
                  : '');
    }
    // Un champ à valeur PROPOSÉE (le texte du modèle) la reçoit à l'ouverture, sauf si une valeur initiale est déjà posée.
    for (final c in champs) {
      if (c.proposition != null && '${_valeurs[c.nom] ?? ''}'.isEmpty) _valeurs[c.nom] = c.proposition!(_valeurs);
    }
  }

  final List<ChampDef> champs;
  final Map<String, Object?> _valeurs = {};
  final Map<String, String> erreurs = {};

  /// LE CHAMP À CORRIGER (pilotage du 05/12/2026 : « Le formulaire comporte des erreurs » ne disait pas lequel, et sur un long formulaire il fallait le chercher en faisant
  /// défiler). Le dernier contrôleur refusé est retenu quelques secondes : le message d'erreur le nomme et l'écran défile jusqu'à lui.
  static ControleurFormulaire? dernierRefus;
  static DateTime? _dernierRefusLe;

  /// Le contrôleur refusé à l'instant (dans les deux dernières secondes), sinon `null`.
  static ControleurFormulaire? get refusRecent {
    final t = _dernierRefusLe;
    if (t == null || DateTime.now().difference(t) > const Duration(seconds: 2)) return null;
    return dernierRefus;
  }

  final Map<String, GlobalKey> _cles = {};

  /// La clé qui situe le champ à l'écran (pour y faire défiler).
  GlobalKey cleDe(String nom) => _cles.putIfAbsent(nom, () => GlobalKey(debugLabel: 'champ:$nom'));

  /// Le premier champ VISIBLE en erreur, dans l'ordre du formulaire, avec son motif ; `null` sans erreur.
  ({ChampDef champ, String motif})? get premiereErreur {
    for (final c in champs) {
      if (c.type == TypeChamp.section || !visible(c)) continue;
      final m = erreurs[c.nom];
      if (m != null) return (champ: c, motif: m);
    }
    return null;
  }

  void _retenirRefus() {
    if (erreurs.isEmpty) return;
    dernierRefus = this;
    _dernierRefusLe = DateTime.now();
  }

  /// Fait défiler jusqu'au premier champ en erreur (sans effet s'il n'est pas monté).
  void montrerPremiereErreur() {
    final e = premiereErreur;
    if (e == null) return;
    final ctx = _cles[e.champ.nom]?.currentContext;
    if (ctx != null && ctx.mounted) Scrollable.ensureVisible(ctx, alignment: 0.2);
  }

  Object? operator [](String nom) => _valeurs[nom];

  /// Les options AJOUTÉES en cours de saisie par une création à la volée ([CreationVolee]) : la déclaration du champ est figée, la liste s'enrichit ici.
  final Map<String, List<OptionChamp>> _optionsAjoutees = {};

  /// Les options d'une liste : celles de la déclaration, puis celles créées à la volée.
  List<OptionChamp> optionsDe(ChampDef c) => [...c.options, ...?_optionsAjoutees[c.nom]];

  /// Ajoute l'option créée à la volée et la SÉLECTIONNE ; le reste de la saisie est intact.
  void ajouterEtChoisir(String nom, OptionChamp o) {
    final l = _optionsAjoutees.putIfAbsent(nom, () => []);
    if (!l.any((x) => x.valeur == o.valeur)) l.add(o);
    poser(nom, o.valeur);
  }

  /// Le champ est-il obligatoire MAINTENANT (`requis`, ou `requisSi` selon les valeurs saisies) ?
  bool exige(ChampDef c) => c.requis || (c.requisSi?.call(_valeurs) ?? false);

  /// Pose un refus sur un champ (contrôle fait hors du contrôleur, par une règle du domaine) et redessine.
  void refuser(String nom, String motif) {
    erreurs[nom] = motif;
    _retenirRefus();
    notifyListeners();
  }

  void poser(String nom, Object? v) {
    _valeurs[nom] = v;
    for (final c in champs) {
      if (c.proposition != null && c.propositionDepend == nom) _valeurs[c.nom] = c.proposition!(_valeurs);
    }
    erreurs.remove(nom);
    notifyListeners();
  }

  bool visible(ChampDef c) {
    final cond = c.condition;
    if (cond == null) return true;
    // Un champ qui dépend d'un champ MASQUÉ est masqué aussi (la valeur oubliée d'un champ caché ne fait pas reparaître ses dépendants).
    final pere = champs.where((x) => x.nom == cond.controle && x.condition != null).firstOrNull;
    if (pere != null && !visible(pere)) return false;
    final v = _valeurs[cond.controle];
    return v is List
        ? v.any((x) => cond.quand.contains(x))
        : cond.quand.contains('$v');
  }

  /// Valide les champs VISIBLES ; renvoie les valeurs enregistrables (champs masqués exclus) ou `null` si une erreur subsiste.
  Map<String, Object?>? valider() {
    erreurs.clear();
    final sortie = <String, Object?>{};
    for (final c in champs) {
      if (c.type == TypeChamp.section || !visible(c)) continue;
      final v = _valeurs[c.nom];
      final vide = v == null || v == '' || (v is List && v.isEmpty);
      if (exige(c) && (vide || (c.type == TypeChamp.case_ && false))) {
        erreurs[c.nom] = 'Ce champ est obligatoire.';
      } else if (c.valider != null && !vide) {
        final m = c.valider!(v, _valeurs);
        if (m != null) erreurs[c.nom] = m;
      }
      if (c.type == TypeChamp.texteRiche && c.stockageTexte) {
        // Le texte brut garde le nom du champ (rien ne change pour qui le lit) ; le Delta va à côté.
        final delta = deltaDeValeur(v);
        sortie[c.nom] = texteRicheVide(delta) ? '' : texteRicheEnTexte(delta);
        sortie[c.nomRiche] = texteRicheVide(delta) ? '' : delta;
        continue;
      }
      sortie[c.nom] = v;
    }
    _retenirRefus();
    notifyListeners();
    return erreurs.isEmpty ? sortie : null;
  }
}

InputDecoration decorationChamp(
    {String? indicatif,
    bool erreur = false,
    Widget? prefixe,
    Widget? suffixe,
    bool verrouille = false}) {
  OutlineInputBorder b(Color c, [double w = 1]) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(8),
      borderSide: BorderSide(color: c, width: w));
  return InputDecoration(
    isDense: true,
    filled: true,
    // Un champ VERROUILLÉ (lecture seule) ne ressemble pas à un champ ouvert : fond gris et cadenas (pilotage du 05/12/2026).
    fillColor: verrouille ? JetonsShell.slate100 : Colors.white,
    hintText: indicatif,
    hintStyle: const TextStyle(
        color: JetonsShell.slate400, fontSize: 14, height: 20 / 14),
    // `.input` : px 12 py 8 + bordure de 1 px AUTOUR (h 38) — la bordure Flutter est intérieure, d'où 9.
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
    prefixIcon: prefixe,
    suffixIcon: suffixe ??
        (verrouille
            ? const Padding(padding: EdgeInsets.only(right: 10), child: Icon(LucideIcons.lock, size: 14, color: JetonsShell.slate400))
            : null),
    prefixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
    suffixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
    border: b(erreur ? JetonsShell.danger400 : JetonsShell.slate300),
    enabledBorder: b(erreur ? JetonsShell.danger400 : JetonsShell.slate300),
    focusedBorder: b(erreur ? JetonsShell.danger500 : JetonsShell.navy500, 2),
    disabledBorder: b(JetonsShell.slate300),
    errorText: null,
  );
}

const TextStyle styleSaisie =
    TextStyle(color: JetonsShell.slate900, fontSize: 14, height: 20 / 14);

/// `.label` : 12/16 en 500 slate-600, marge basse 6 ; « * » ajouté aux champs obligatoires.
class LibelleChamp extends StatelessWidget {
  const LibelleChamp(this.texte, {super.key});
  final String texte;
  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(texte,
          style: const TextStyle(
              color: JetonsShell.slate600,
              fontSize: 12,
              height: 16 / 12,
              fontWeight: FontWeight.w500)));
}

/// `U.form(champs, valeurs)` : grille à six colonnes, espace 16. Sous 600 px, une colonne (seuil abaissé de 640 à 600 le 01/12/2026, Direction : les fenêtres
/// moyennes, 632 px de formulaire, affichent deux champs par rangée).
class FormulaireSigh extends StatelessWidget {
  const FormulaireSigh({super.key, required this.controleur});
  final ControleurFormulaire controleur;

  @override
  Widget build(BuildContext context) {
    // VERROUILLAGE : un formulaire affiché dans une modale du kit s'y inscrit, pour que sa saisie soit mise de côté si la session se verrouille.
    PorteeModale.de(context)?.inscrire(controleur);
    return _construire(context);
  }

  Widget _construire(BuildContext context) => ListenableBuilder(
        listenable: controleur,
        builder: (context, _) => LayoutBuilder(builder: (context, c) {
          final large = c.maxWidth >= 600;
          final unite = (c.maxWidth - 5 * 16) / 6;
          double largeur(ChampDef f) => !large || f.col == ColChamp.plein
              ? c.maxWidth
              : f.col.colonnes * unite + (f.col.colonnes - 1) * 16 - 0.001;
          return Wrap(
            key: const Key('kit:formulaire'),
            spacing: 16,
            runSpacing: 16,
            children: [
              for (final (i, f)
                  in controleur.champs.where(controleur.visible).indexed)
                SizedBox(
                    key: f.type == TypeChamp.section || f.nom.isEmpty ? null : controleur.cleDe(f.nom),
                    width: largeur(f),
                    child: _Champ(controleur, f, premier: i == 0)),
            ],
          );
        }),
      );
}

class _Champ extends StatelessWidget {
  const _Champ(this.ctl, this.def, {this.premier = false});
  final ControleurFormulaire ctl;
  final ChampDef def;

  /// `first:border-0 first:pt-0` : une section en tête de formulaire n'a ni filet ni marge.
  final bool premier;

  @override
  Widget build(BuildContext context) {
    if (def.type == TypeChamp.section) {
      return Container(
        key: const Key('kit:section'),
        padding: EdgeInsets.only(top: premier ? 0 : 12),
        decoration: premier
            ? null
            : const BoxDecoration(
                border: Border(top: BorderSide(color: JetonsShell.slate200))),
        child: Text(def.libelle.toUpperCase(),
            style: const TextStyle(
                color: JetonsShell.slate500,
                fontSize: 12,
                height: 16 / 12,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.6)),
      );
    }
    final erreur = ctl.erreurs[def.nom];
    final corps = switch (def.type) {
      TypeChamp.case_ => _Case(ctl, def),
      TypeChamp.select ||
      TypeChamp.multiselect =>
        _Liste(ctl, def, erreur != null),
      TypeChamp.date => _Date(ctl, def, erreur != null),
      TypeChamp.dateHeure => _DateHeure(ctl, def, erreur != null),
      TypeChamp.textarea =>
        _Texte(ctl, def, erreur != null, lignes: def.lignes),
      TypeChamp.texteRiche => EditeurTexteRiche(
          key: Key('kit:champ:${def.nom}:riche'),
          valeur: '${ctl[def.nom] ?? ''}',
          libelle: def.libelle,
          indicatif: def.indicatif,
          erreur: erreur != null,
          hauteur: (def.lignes * 22.0 + 60).clamp(160.0, 420.0),
          variables: def.variables,
          panneauVariables: def.panneauVariables,
          lectureSeule: def.lectureSeule,
          onChanged: (v) => ctl.poser(def.nom, v)),
      _ => _Texte(ctl, def, erreur != null),
    };
    return Column(
        key: Key('kit:champ:${def.nom}'),
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (def.type != TypeChamp.case_)
            LibelleChamp(def.libelle + (ctl.exige(def) ? ' *' : '')),
          corps,
          if (def.aide != null)
            Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(def.aide!,
                    style: const TextStyle(
                        color: JetonsShell.slate400,
                        fontSize: 12,
                        height: 16 / 12))),
          if (erreur != null)
            Semantics(
                liveRegion: true,
                child: Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(erreur,
                        style: const TextStyle(
                            color: JetonsShell.danger600,
                            fontSize: 12,
                            height: 16 / 12)))),
        ]);
  }
}

class _Texte extends StatefulWidget {
  const _Texte(this.ctl, this.def, this.erreur, {this.lignes});
  final ControleurFormulaire ctl;
  final ChampDef def;
  final bool erreur;
  final int? lignes;
  @override
  State<_Texte> createState() => _TexteState();
}

class _TexteState extends State<_Texte> {
  late final TextEditingController _t =
      TextEditingController(text: '${widget.ctl[widget.def.nom] ?? ''}');

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.def;
    final externe = '${widget.ctl[d.nom] ?? ''}';
    if (_t.text != externe) _t.text = externe;
    if (d.type == TypeChamp.motDePasse) {
      // Mot de passe : masqué par défaut, avec l'œil du kit (clé `form:<nom>:oeil`).
      return BasculeMotDePasse(
        cleOeil: Key('form:${d.nom}:oeil'),
        constructeur: (_, masque, oeil) => Semantics(
          textField: true,
          label: d.libelle,
          child: TextField(
            controller: _t,
            style: styleSaisie,
            obscureText: masque,
            enableSuggestions: false,
            autocorrect: false,
            decoration: decorationChamp(
                indicatif: d.indicatif, erreur: widget.erreur, suffixe: oeil),
            onChanged: (v) => widget.ctl.poser(d.nom, v),
          ),
        ),
      );
    }
    final champ = Semantics(
      textField: true,
      label: d.libelle,
      child: TextField(
        controller: _t,
        readOnly: d.lectureSeule,
        minLines: widget.lignes,
        maxLines: widget.lignes ?? 1,
        keyboardType: switch (d.type) {
          TypeChamp.nombre =>
            const TextInputType.numberWithOptions(decimal: true),
          TypeChamp.email => TextInputType.emailAddress,
          TypeChamp.tel => TextInputType.phone,
          _ => widget.lignes != null
              ? TextInputType.multiline
              : TextInputType.text,
        },
        style: d.lectureSeule ? styleSaisie.copyWith(color: JetonsShell.slate500) : styleSaisie,
        obscureText: d.type == TypeChamp.motDePasse,
        enableSuggestions: d.type != TypeChamp.motDePasse,
        autocorrect: d.type != TypeChamp.motDePasse,
        decoration:
            decorationChamp(indicatif: d.indicatif, erreur: widget.erreur, verrouille: d.lectureSeule),
        onChanged: (v) => widget.ctl.poser(d.nom, v),
      ),
    );
    if (d.suggestions.isEmpty) return champ;
    // Suggestions FACULTATIVES (valeurs déjà connues) : elles se proposent sous le champ, la saisie reste libre.
    final proposees = [
      for (final s in d.suggestions)
        if (s != externe && correspond(s, externe)) s
    ].take(6).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      champ,
      if (proposees.isNotEmpty)
        Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Wrap(spacing: 6, runSpacing: 4, children: [
              for (final s in proposees)
                InkWell(
                    key: Key('kit:suggestion:${d.nom}:$s'),
                    borderRadius: BorderRadius.circular(99),
                    onTap: () => widget.ctl.poser(d.nom, s),
                    child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                        decoration: BoxDecoration(color: JetonsShell.slate50, borderRadius: BorderRadius.circular(99), border: Border.all(color: JetonsShell.slate200)),
                        child: Text(s, style: const TextStyle(color: JetonsShell.slate600, fontSize: 12, height: 16 / 12)))),
            ])),
    ]);
  }
}

class _Case extends StatelessWidget {
  const _Case(this.ctl, this.def);
  final ControleurFormulaire ctl;
  final ChampDef def;
  @override
  Widget build(BuildContext context) {
    final coche = ctl[def.nom] == true;
    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: InkWell(
        onTap: () => ctl.poser(def.nom, !coche),
        child: Semantics(
          checked: coche,
          label: def.libelle,
          excludeSemantics: true,
          onTap: () => ctl.poser(def.nom, !coche),
          child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
            Container(
              width: 16,
              height: 16,
              decoration: BoxDecoration(
                  color: coche ? JetonsShell.navy900 : Colors.white,
                  border: Border.all(
                      color:
                          coche ? JetonsShell.navy900 : JetonsShell.slate300),
                  borderRadius: BorderRadius.circular(4)),
              child: coche
                  ? const Icon(LucideIcons.check, size: 12, color: Colors.white)
                  : null,
            ),
            const SizedBox(width: 8),
            Flexible(
                child: Text(def.libelle,
                    style: const TextStyle(
                        color: JetonsShell.slate700,
                        fontSize: 14,
                        height: 20 / 14))),
          ]),
        ),
      ),
    );
  }
}

class _Date extends StatelessWidget {
  const _Date(this.ctl, this.def, this.erreur);
  final ControleurFormulaire ctl;
  final ChampDef def;
  final bool erreur;

  @override
  Widget build(BuildContext context) {
    final v = '${ctl[def.nom] ?? ''}';
    return Semantics(
      button: true,
      label: '${def.libelle}, ${v.isEmpty ? 'non renseignée' : v}',
      excludeSemantics: true,
      child: InkWell(
        onTap: () async {
          final base = DateTime.tryParse(v) ?? DateTime.now();
          final d = await showDatePicker(
            barrierColor: JetonsShell.scrim,
              context: context,
              initialDate: base,
              firstDate: DateTime(1900),
              lastDate: DateTime(2100));
          // `locale: Locale('fr')` levait « No MaterialLocalizations found » : l'application ne déclare pas flutter_localizations (le sélecteur
          // d'un champ date ne s'ouvrait donc jamais). Sans locale, il s'ouvre avec les libellés par défaut ; la francisation est à décider.
          if (d != null)
            ctl.poser(def.nom,
                '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}');
        },
        child: InputDecorator(
          decoration: decorationChamp(
              erreur: erreur,
              suffixe: const Padding(
                  padding: EdgeInsets.only(right: 10),
                  child: Icon(LucideIcons.calendar,
                      size: 16, color: JetonsShell.slate400))),
          child: Text(v.isEmpty ? 'jj/mm/aaaa' : _fr(v),
              style: v.isEmpty
                  ? styleSaisie.copyWith(color: JetonsShell.slate400)
                  : styleSaisie),
        ),
      ),
    );
  }

  static String _fr(String iso) {
    final p = iso.split('-');
    return p.length == 3 ? '${p[2]}/${p[1]}/${p[0]}' : iso;
  }
}

/// `<input type="datetime-local">` : le jour puis l'heure se choisissent l'un après l'autre ; la valeur est « AAAA-MM-JJTHH:mm » (heure locale).
class _DateHeure extends StatelessWidget {
  const _DateHeure(this.ctl, this.def, this.erreur);
  final ControleurFormulaire ctl;
  final ChampDef def;
  final bool erreur;

  @override
  Widget build(BuildContext context) {
    final v = '${ctl[def.nom] ?? ''}';
    return Semantics(
      button: true,
      label: '${def.libelle}, ${v.isEmpty ? 'non renseignée' : v}',
      excludeSemantics: true,
      child: InkWell(
        onTap: () async {
          final base = DateTime.tryParse(v) ?? DateTime.now();
          final d = await showDatePicker(
            barrierColor: JetonsShell.scrim,
              context: context,
              initialDate: base,
              firstDate: DateTime(1900),
              lastDate: DateTime(2100));
          if (d == null || !context.mounted) return;
          final h = await showTimePicker(
            barrierColor: JetonsShell.scrim,
              context: context,
              initialTime: TimeOfDay(hour: base.hour, minute: base.minute));
          if (h == null) return;
          String p(int n) => n.toString().padLeft(2, '0');
          ctl.poser(def.nom,
              '${d.year.toString().padLeft(4, '0')}-${p(d.month)}-${p(d.day)}T${p(h.hour)}:${p(h.minute)}');
        },
        child: InputDecorator(
          decoration: decorationChamp(
              erreur: erreur,
              suffixe: const Padding(
                  padding: EdgeInsets.only(right: 10),
                  child: Icon(LucideIcons.calendarClock,
                      size: 16, color: JetonsShell.slate400))),
          child: Text(v.isEmpty ? 'jj/mm/aaaa --:--' : _fr(v),
              style: v.isEmpty
                  ? styleSaisie.copyWith(color: JetonsShell.slate400)
                  : styleSaisie),
        ),
      ),
    );
  }

  static String _fr(String iso) {
    final t = iso.split('T');
    final p = t.first.split('-');
    if (p.length != 3) return iso;
    return '${p[2]}/${p[1]}/${p[0]}${t.length > 1 ? ' ${t[1]}' : ''}';
  }
}

/// `U.combo` : liste simple, ou panneau à recherche dès NEUF entrées (ou `recherche: true`) ; `multiselect` : cases à cocher,
/// le panneau reste ouvert d'un choix à l'autre.
class _Liste extends StatelessWidget {
  const _Liste(this.ctl, this.def, this.erreur);
  final ControleurFormulaire ctl;
  final ChampDef def;
  final bool erreur;

  bool get _multi => def.type == TypeChamp.multiselect;

  String _resume() {
    final v = ctl[def.nom];
    if (_multi) {
      final l = (v as List).cast<String>();
      if (l.isEmpty) return '';
      // `U.combo` : un ou deux libellés, puis « N sélectionnées ».
      if (l.length > 2) return '${l.length} sélectionnées';
      return l
          .map((x) => def.options
              .firstWhere((o) => o.valeur == x, orElse: () => OptionChamp(x))
              .libelle)
          .join(', ');
    }
    return ctl.optionsDe(def)
            .where((o) => o.valeur == v)
            .map((o) => o.libelle)
            .firstOrNull ??
        '';
  }

  @override
  Widget build(BuildContext context) {
    final resume = _resume();
    final vide = resume.isEmpty;
    return Semantics(
      button: true,
      label: '${def.libelle}, ${vide ? 'aucune sélection' : resume}',
      excludeSemantics: true,
      child: Builder(
        builder: (ctx) => InkWell(
          onTap: () => _ouvrir(ctx),
          child: InputDecorator(
            decoration: decorationChamp(
                erreur: erreur,
                suffixe: const Padding(
                    padding: EdgeInsets.only(right: 10),
                    child: Icon(LucideIcons.chevronDown,
                        size: 16, color: JetonsShell.slate400))),
            child: Text(
                vide
                    ? (def.indicatif ??
                        (_multi ? '— Aucune sélection —' : '— Sélectionner —'))
                    : resume,
                overflow: TextOverflow.ellipsis,
                maxLines: 1,
                style: vide
                    ? styleSaisie.copyWith(color: JetonsShell.slate400)
                    : styleSaisie),
          ),
        ),
      ),
    );
  }

  void _ouvrir(BuildContext ctx) {
    final box = ctx.findRenderObject() as RenderBox;
    final pos = box.localToGlobal(Offset.zero);
    showGeneralDialog<void>(
      context: ctx,
      barrierDismissible: true,
      barrierLabel: 'Fermer la liste',
      barrierColor: Colors.transparent,
      transitionDuration: Duration.zero,
      pageBuilder: (_, __, ___) => Stack(children: [
        Positioned(
            left: pos.dx,
            top: pos.dy + box.size.height + 4,
            width: box.size.width,
            child: _PanneauListe(
                ctl, def, _multi, def.recherche ?? ctl.optionsDe(def).length >= 9,
                origine: ctx)),
      ]),
    );
  }
}

class _PanneauListe extends StatefulWidget {
  const _PanneauListe(this.ctl, this.def, this.multi, this.recherche, {this.origine});
  final ControleurFormulaire ctl;
  final ChampDef def;
  final bool multi;
  final bool recherche;

  /// Le contexte du CHAMP (sous l'écran ou la modale) : la création à la volée y lit le contexte de l'écran ; le panneau, lui, vit dans le calque racine.
  final BuildContext? origine;
  @override
  State<_PanneauListe> createState() => _PanneauListeState();
}

class _PanneauListeState extends State<_PanneauListe> {
  String _q = '';
  final TextEditingController _libre = TextEditingController();

  @override
  void dispose() {
    _libre.dispose();
    super.dispose();
  }

  /// Saisie libre : la valeur est ajoutée à la sélection (libellé canonique, sans doublon sans accent ni casse) ; une valeur déjà proposée est simplement cochée.
  void _ajouterLibre() {
    final d = widget.def;
    final saisi = refLibelleSaisi(_libre.text);
    if (saisi.isEmpty) return;
    final l = [...(widget.ctl[d.nom] as List).cast<String>()];
    final connue = [...d.options.map((o) => o.valeur), ...l].where((x) => refCle(x) == refCle(saisi)).firstOrNull;
    final v = connue ?? saisi;
    if (!l.contains(v)) l.add(v);
    widget.ctl.poser(d.nom, l);
    _libre.clear();
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.def;
    final valeur = widget.ctl[d.nom];
    // Une valeur déjà saisie hors liste (saisie libre d'un autre jour) reste visible et décochable.
    final horsListe = widget.multi && d.saisieLibre
        ? [for (final x in (valeur as List).cast<String>()) if (!d.options.any((o) => o.valeur == x)) OptionChamp(x)]
        : const <OptionChamp>[];
    final options = [...widget.ctl.optionsDe(d), ...horsListe].where((o) => correspond(o.libelle, _q)).toList();
    final origine = widget.origine;
    final creation = d.creation;
    final avecCreation = !widget.multi &&
        creation != null &&
        origine != null &&
        origine.mounted &&
        (creation.visible?.call(origine) ?? true);
    return Material(
      color: Colors.white,
      elevation: 0,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: JetonsShell.slate200)),
      child: DecoratedBox(
        decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            boxShadow: JetonsShell.ombrePop),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (widget.recherche)
                  Padding(
                    padding: const EdgeInsets.all(8),
                    child: TextField(
                      autofocus: true,
                      style: styleSaisie,
                      decoration: decorationChamp(
                          indicatif: 'Rechercher…',
                          prefixe: const Padding(
                              padding: EdgeInsets.only(left: 10, right: 6),
                              child: Icon(LucideIcons.search,
                                  size: 16, color: JetonsShell.slate400))),
                      onChanged: (v) => setState(() => _q = v),
                    ),
                  ),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 288),
                  child: ListView(
                      shrinkWrap: true,
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      children: [
                        // Une option dont la valeur EST vide (« Automatique ») tient déjà la place de « — Aucun — » : les deux, cochés ensemble, disaient deux choix à la fois.
                        if (!widget.multi && !d.requis && !options.any((o) => o.valeur == ''))
                          _Ligne(
                              libelle: d.indicatif ?? '— Aucun —',
                              actif: valeur == '',
                              multi: false,
                              surClic: () {
                                widget.ctl.poser(d.nom, '');
                                Navigator.of(context).pop();
                              }),
                        for (final o in options)
                          _Ligne(
                            libelle: o.libelle,
                            multi: widget.multi,
                            actif: widget.multi
                                ? (valeur as List).contains(o.valeur)
                                : valeur == o.valeur,
                            surClic: () {
                              if (widget.multi) {
                                final l = [...(valeur as List).cast<String>()];
                                l.contains(o.valeur)
                                    ? l.remove(o.valeur)
                                    : l.add(o.valeur);
                                widget.ctl.poser(d.nom, l);
                                setState(() {});
                              } else {
                                widget.ctl.poser(d.nom, o.valeur);
                                Navigator.of(context).pop();
                              }
                            },
                          ),
                        if (options.isEmpty)
                          const Padding(
                              padding: EdgeInsets.all(12),
                              child: Text('Aucun résultat',
                                  style: TextStyle(
                                      color: JetonsShell.slate500,
                                      fontSize: 14))),
                      ]),
                ),
                // La création à la volée : TOUJOURS au bas du panneau, hors de la recherche (la personne cherchée n'y est justement pas).
                if (avecCreation)
                  DecoratedBox(
                    decoration: const BoxDecoration(border: Border(top: BorderSide(color: JetonsShell.slate200))),
                    child: InkWell(
                      key: Key('kit:creation:${d.nom}'),
                      onTap: () async {
                        Navigator.of(context).pop();
                        final o = await creation.creer(origine);
                        if (o != null) widget.ctl.ajouterEtChoisir(d.nom, o);
                      },
                      child: Semantics(
                        button: true,
                        label: creation.libelle,
                        excludeSemantics: true,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          child: Row(children: [
                            const Icon(LucideIcons.userPlus, size: 16, color: JetonsShell.navy700),
                            const SizedBox(width: 8),
                            Expanded(
                                child: Text(creation.libelle,
                                    style: const TextStyle(color: JetonsShell.navy700, fontSize: 14, height: 20 / 14, fontWeight: FontWeight.w600))),
                          ]),
                        ),
                      ),
                    ),
                  ),
                if (widget.multi && d.saisieLibre)
                  Padding(
                      padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
                      child: Row(children: [
                        Expanded(
                            child: TextField(
                                key: Key('kit:libre:${d.nom}'),
                                controller: _libre,
                                style: styleSaisie,
                                decoration: decorationChamp(indicatif: 'Autre… (saisir, puis Entrée)'),
                                onSubmitted: (_) => _ajouterLibre())),
                        const SizedBox(width: 6),
                        IconButton(
                            key: Key('kit:libre-ajouter:${d.nom}'),
                            tooltip: 'Ajouter à la sélection',
                            icon: const Icon(LucideIcons.plus, size: 16, color: JetonsShell.navy900),
                            onPressed: _ajouterLibre),
                      ])),
              ]),
        ),
      ),
    );
  }
}

class _Ligne extends StatelessWidget {
  const _Ligne(
      {required this.libelle,
      required this.actif,
      required this.multi,
      required this.surClic});
  final String libelle;
  final bool actif;
  final bool multi;
  final VoidCallback surClic;
  @override
  Widget build(BuildContext context) => InkWell(
        onTap: surClic,
        hoverColor: JetonsShell.slate50,
        child: Semantics(
          selected: actif,
          button: true,
          label: libelle,
          excludeSemantics: true,
          child: Container(
            color: actif && !multi ? JetonsShell.navy50 : null,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(children: [
              if (multi) ...[
                Container(
                    width: 16,
                    height: 16,
                    decoration: BoxDecoration(
                        color: actif ? JetonsShell.navy900 : Colors.white,
                        border: Border.all(
                            color: actif
                                ? JetonsShell.navy900
                                : JetonsShell.slate300),
                        borderRadius: BorderRadius.circular(4)),
                    child: actif
                        ? const Icon(LucideIcons.check,
                            size: 12, color: Colors.white)
                        : null),
                const SizedBox(width: 8),
              ],
              Expanded(
                  child: Text(libelle,
                      style: TextStyle(
                          color: JetonsShell.slate900,
                          fontSize: 14,
                          height: 20 / 14,
                          fontWeight: actif && !multi
                              ? FontWeight.w600
                              : FontWeight.w400))),
              if (actif && !multi)
                const Icon(LucideIcons.check,
                    size: 16, color: JetonsShell.navy900),
            ]),
          ),
        ),
      );
}

/// LA LISTE DÉROULANTE du kit pour un champ posé HORS d'un [FormulaireSigh] (un écran construit à la main, une modale de console) : le MÊME panneau que `U.combo`
/// (fond blanc, rayon 12, ombre `pop`, recherche dès neuf entrées), à la place du menu natif de Material (`DropdownButton`, `DropdownButtonFormField`), dont le
/// fond, le rayon et l'ombre ne suivent pas le design system. Un test garde (`modaux_design_test.dart`) interdit le menu natif hors du kit.
///
/// [valeur] est la valeur courante (`''` si rien n'est choisi) ; [surChange] reçoit la valeur choisie. Une option de valeur `''` est une entrée comme une autre
/// (« — », « Aucun commentaire général »).
class SelecteurSigh extends StatefulWidget {
  const SelecteurSigh(
      {super.key,
      required this.libelle,
      required this.options,
      required this.valeur,
      required this.surChange,
      this.indicatif,
      this.recherche});

  /// Le libellé lu par les lecteurs d'écran (le libellé visible est posé par l'appelant, comme pour un champ natif).
  final String libelle;
  final List<OptionChamp> options;
  final String valeur;
  final ValueChanged<String> surChange;
  final String? indicatif;
  final bool? recherche;

  @override
  State<SelecteurSigh> createState() => _SelecteurSighState();
}

class _SelecteurSighState extends State<SelecteurSigh> {
  late ControleurFormulaire _ctl;
  late ChampDef _def;

  void _creer() {
    // `requis` masque la ligne « Aucun » (les options portent leur propre entrée vide) ; la valeur initiale est posée telle quelle, sans présélection.
    _def = ChampDef(
        nom: 'v',
        libelle: widget.libelle,
        type: TypeChamp.select,
        requis: true,
        options: widget.options,
        indicatif: widget.indicatif,
        recherche: widget.recherche);
    _ctl = ControleurFormulaire([_def])..poser('v', widget.valeur);
    _ctl.addListener(_surChoix);
  }

  void _surChoix() {
    final v = '${_ctl['v'] ?? ''}';
    if (v != widget.valeur) widget.surChange(v);
  }

  @override
  void initState() {
    super.initState();
    _creer();
  }

  /// Les mêmes options (valeur et libellé, dans le même ordre) : la liste de l'appelant est une nouvelle instance à chaque construction, son CONTENU seul compte.
  static bool _memesOptions(List<OptionChamp> a, List<OptionChamp> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].valeur != b[i].valeur || a[i].libelle != b[i].libelle) return false;
    }
    return true;
  }

  // BOGUE DU 10/12/2026 (« Rôles & permissions » : le rôle choisi revenait sur « Administrateur système ») : le contrôleur était JETÉ et recréé à CHAQUE reconstruction du parent. Or
  // ouvrir la liste (une route posée au-dessus) reconstruit le parent : le panneau ouvert gardait l'ANCIEN contrôleur, déjà jeté et sans écouteur, et le choix s'y perdait. Le contrôleur
  // est désormais GARDÉ tant que le champ ne change pas (libellé, options) ; une valeur imposée par l'appelant y est seulement reposée.
  @override
  void didUpdateWidget(SelecteurSigh ancien) {
    super.didUpdateWidget(ancien);
    final memeChamp = ancien.libelle == widget.libelle && ancien.indicatif == widget.indicatif && ancien.recherche == widget.recherche && _memesOptions(ancien.options, widget.options);
    if (!memeChamp) {
      _ctl.removeListener(_surChoix);
      _ctl.dispose();
      _creer();
      return;
    }
    if ('${_ctl['v'] ?? ''}' != widget.valeur) {
      _ctl.removeListener(_surChoix);
      _ctl.poser('v', widget.valeur);
      _ctl.addListener(_surChoix);
    }
  }

  @override
  void dispose() {
    _ctl.removeListener(_surChoix);
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _Liste(_ctl, _def, false);
}
