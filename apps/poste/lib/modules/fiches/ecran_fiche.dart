import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../donnees/magasin.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import 'blocs_fiche.dart';

/// Ce qu'il faut pour faire une FICHE ouvrable PAR IDENTIFIANT (Direction, 23/11/2026) : le type, l'écran, la collection des éléments, le libellé du sélecteur et le corps de la fiche.
class DefFiche {
  const DefFiche({
    required this.type,
    required this.ecran,
    required this.titre,
    required this.description,
    required this.retour,
    required this.libelleRetour,
    required this.collections,
    required this.elements,
    required this.libelle,
    required this.corps,
    this.etiquetteSelecteur = 'Élément',
    this.colonnes,
    this.jeuImport,
    this.videIndice,
  });
  final TypeFiche type;

  /// L'identifiant de l'écran de la fiche.
  final String ecran;
  final String titre, description;

  /// L'écran de la liste (bouton « Retour à la liste ») et son libellé.
  final String retour, libelleRetour;

  /// Les collections qui font redessiner la fiche.
  final List<String> collections;

  /// TOUS les éléments qu'on peut ouvrir (archivés compris : RG-14, un élément archivé reste lisible).
  final List<Fiche> Function(ContexteEcran) elements;
  final String Function(Fiche) libelle;
  final String etiquetteSelecteur;

  /// Les colonnes du SÉLECTEUR affiché sans élément choisi ([FicheSansSelectionSigh]) ; absentes : le libellé de l'élément et son statut.
  final List<ColonneTableau>? colonnes;

  /// Le jeu d'import des éléments de la fiche (`jeuxImport`), proposé à l'état vide sous le droit d'importer ; absent : pas de commande d'import.
  final String? jeuImport;

  /// D'où viennent les éléments (état vide) ; absent : la phrase générique qui renvoie à la liste.
  final String? videIndice;

  /// Le corps de la fiche : identité, historiques, actions autorisées par les droits.
  final Widget Function(BuildContext, ContexteEcran, Fiche) corps;
}

/// UNE FICHE REPRÉSENTATIVE PAR ÉCRAN : un sélecteur à recherche (comme « Fiche patient » et « Fiche employé »), prérempli par la RECHERCHE GLOBALE qui passe l'identifiant, puis le corps de
/// la fiche. Un écran déjà ouvert reçoit la demande suivante sans se refermer.
class EcranFicheParId extends StatefulWidget with EcranMaquette {
  const EcranFicheParId(this.def, {super.key});
  final DefFiche def;

  @override
  String get titre => def.titre;
  @override
  String get description => def.description;

  @override
  State<EcranFicheParId> createState() => _EtatFiche();
}

class _EtatFiche extends State<EcranFicheParId> {
  ControleurFormulaire? _ctl;
  VoidCallback? _desabonner;
  String? _demande;

  @override
  void initState() {
    super.initState();
    _demande = CiblesFiches.prendre(widget.def.type, ecran: widget.def.ecran);
    _desabonner = CiblesFiches.abonner(widget.def.type, (id) {
      if (!mounted) return;
      if (_ctl != null) {
        _ctl!.poser('element', id);
      } else {
        setState(() => _demande = id);
      }
    }, ecran: widget.def.ecran);
  }

  @override
  void dispose() {
    _desabonner?.call();
    _ctl?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final d = widget.def;
    return ListenableBuilder(
        listenable: Listenable.merge([for (final n in d.collections) c.magasin.collection(n)]),
        builder: (context, _) {
          final tous = d.elements(c);
          // Sans élément demandé (ouverture depuis le ruban) : le sélecteur, ou l'état vide utile. Une fiche ouverte depuis une liste ou la recherche porte son identifiant.
          if (_ctl == null && !tous.any((f) => '${f['id']}' == _demande)) {
            return FicheSansSelectionSigh(
                titre: 'Choisir : ${d.etiquetteSelecteur.toLowerCase()}',
                lignes: [for (final f in tous) {...f, 'libelleFiche': '${d.libelle(f)}'}],
                colonnes: d.colonnes ??
                    [
                      ColonneTableau(cle: 'libelleFiche', libelle: d.etiquetteSelecteur, texte: (r) => '${r['libelleFiche']}'),
                      ColonneTableau(cle: 'statut', libelle: 'Statut', texte: (r) => r['statut'] == 'archive' ? 'Archivé' : 'Actif', rendu: (_, r) => statutBadge(r['statut'] == 'archive' ? 'archive' : 'actif')),
                    ],
                triInitial: d.colonnes?.first.cle ?? 'libelleFiche',
                alChoisir: (id) => setState(() => _demande = id),
                videMessage: 'Aucun élément enregistré pour cette fiche.',
                videIndice: d.videIndice ?? 'Les éléments de cette fiche viennent de sa liste : ouvrez-la pour en créer ou en importer.',
                videActions: actionsVideFiche(context, c, d));
          }
          final options = [for (final f in tous) OptionChamp('${f['id']}', '${d.libelle(f)}${f['statut'] == 'archive' ? ' (archivé)' : ''}')];
          if (_ctl == null) {
            _ctl = ControleurFormulaire([
              ChampDef(nom: 'element', libelle: d.etiquetteSelecteur, type: TypeChamp.select, recherche: true, options: options),
            ], {'element': _demande!});
            _ctl!.addListener(() => setState(() {}));
          }
          final courant = tous.where((f) => '${f['id']}' == '${_ctl!['element']}').firstOrNull ?? tous.first;
          final peutRetour = c.ouvre?.call(d.retour) ?? true;
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            CarteSigh(
                child: Wrap(spacing: 12, runSpacing: 12, crossAxisAlignment: WrapCrossAlignment.end, children: [
              ConstrainedBox(constraints: const BoxConstraints(maxWidth: 512, minWidth: 280), child: FormulaireSigh(controleur: _ctl!)),
              if (peutRetour)
                BoutonSigh(libelle: d.libelleRetour, icone: LucideIcons.arrowLeft, variante: VarianteBouton.secondaire, onPressed: () => c.aller(d.retour)),
            ])),
            const SizedBox(height: 16),
            KeyedSubtree(key: ValueKey('${d.ecran}:${courant['id']}'), child: d.corps(context, c, courant)),
          ]);
        });
  }
}
