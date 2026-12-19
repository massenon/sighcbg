import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/jetons_shell.dart';
import 'importer.dart';
import 'ton.dart';

/// `.card` : rayon 12, bordure slate-200, ombre `card`.
BoxDecoration decorationCarte() => BoxDecoration(
    color: Colors.white,
    borderRadius: BorderRadius.circular(12),
    border: Border.all(color: JetonsShell.slate200),
    boxShadow: JetonsShell.ombreCarte);

/// `U.card(titre, corps, actions)` : en-tête (px 20 py 14, filet bas), titre 14/20 en 600, corps p 20.
class CarteSigh extends StatelessWidget {
  const CarteSigh(
      {super.key,
      this.titre,
      required this.child,
      this.actions = const [],
      this.sansRemplissage = false});
  final String? titre;
  final Widget child;
  final List<Widget> actions;

  /// Tableaux : le corps touche les bords (`overflow-hidden`, pas de `card-body`).
  final bool sansRemplissage;

  @override
  Widget build(BuildContext context) => Container(
        decoration: decorationCarte(),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(11),
          child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (titre != null)
                  Container(
                    key: const Key('kit:carte-entete'),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 20, vertical: 14),
                    decoration: const BoxDecoration(
                        border: Border(
                            bottom: BorderSide(color: JetonsShell.slate200))),
                    child: Row(children: [
                      Expanded(
                          child: Text(titre!,
                              key: const Key('kit:carte-titre'),
                              style: const TextStyle(
                                  color: JetonsShell.slate900,
                                  fontSize: 14,
                                  height: 20 / 14,
                                  fontWeight: FontWeight.w600))),
                      ...actions,
                    ]),
                  ),
                Padding(
                    key: const Key('kit:carte-corps'),
                    padding: sansRemplissage
                        ? EdgeInsets.zero
                        : const EdgeInsets.all(20),
                    child: child),
              ]),
        ),
      );
}

/// La valeur d'un compteur est-elle un TEXTE DE REMPLACEMENT (aucun chiffre, et une phrase ou un mot long : « non disponible », « montant réservé (…) ») ?
/// Un tiret, un chiffre, un montant ou un mot court (« Oui », « Fermé ») ne le sont pas.
bool kpiValeurTextuelle(String valeur) {
  final v = valeur.trim();
  if (v.isEmpty || RegExp(r'[0-9]').hasMatch(v)) return false;
  return v.contains(RegExp(r'\s')) || v.length > 12;
}

/// `.kpi` : carte p 16 ; libellé 12/16 en 500 slate-500, valeur 24/32 en 600 (interligne −0,025 em), pastille d'icône 36×36 rayon 8.
class KpiSigh extends StatelessWidget {
  const KpiSigh(
      {super.key,
      required this.libelle,
      required this.valeur,
      this.icone,
      this.ton = TonSigh.navy,
      this.indice});
  final String libelle;
  final String valeur;
  final IconData? icone;
  final TonSigh ton;
  final String? indice;

  @override
  Widget build(BuildContext context) => Semantics(
        container: true,
        label: '$libelle : $valeur',
        excludeSemantics: true,
        child: Container(
          key: const Key('kit:kpi'),
          padding: const EdgeInsets.all(16),
          decoration: decorationCarte(),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(libelle,
                        key: const Key('kit:kpi-libelle'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            color: JetonsShell.slate500,
                            fontSize: 12,
                            height: 16 / 12,
                            fontWeight: FontWeight.w500)),
                    const SizedBox(height: 4),
                    // UN TEXTE DE REMPLACEMENT n'est pas un chiffre (Direction, 08/12/2026) : une phrase sans chiffre (« non disponible », « réservé… ») se lit en taille
                    // normale sur deux lignes au plus ; jamais à la taille d'un montant. Un tiret ou un chiffre gardent la taille de la valeur.
                    if (kpiValeurTextuelle(valeur))
                      Text(valeur,
                          key: const Key('kit:kpi-valeur'),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: JetonsShell.slate700,
                              fontSize: 14,
                              height: 20 / 14,
                              fontWeight: FontWeight.w500))
                    else
                      Text(valeur,
                          key: const Key('kit:kpi-valeur'),
                          style: const TextStyle(
                              color: JetonsShell.slate900,
                              fontSize: 24,
                              height: 32 / 24,
                              letterSpacing: -0.6,
                              fontWeight: FontWeight.w600,
                              fontFeatures: [FontFeature.tabularFigures()])),
                    if (indice != null)
                      Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(indice!,
                              key: const Key('kit:kpi-indice'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              softWrap: false,
                              style: const TextStyle(
                                  color: JetonsShell.slate400,
                                  fontSize: 12,
                                  height: 16 / 12))),
                  ]),
            ),
            if (icone != null) ...[
              const SizedBox(width: 12),
              Container(
                key: const Key('kit:kpi-pastille'),
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                    color: ton.fond50, borderRadius: BorderRadius.circular(8)),
                child: Icon(icone, size: 20, color: ton.icone600),
              ),
            ],
          ]),
        ),
      );
}

/// LE RYTHME D'ESPACEMENT DU KIT (échelle Tailwind de la maquette, pas de 4 px) : `gap-2` 8, `gap-3` 12, `space-y-4` 16, `p-5` 20, `space-y-6` 24.
/// Entre deux blocs empilés d'un écran (bandeau d'état, rangée de compteurs, carte, tableau), l'écart vertical est UN de ces jetons : jamais 0 (blocs collés),
/// jamais une valeur hors échelle. `kpi_rangees_test.dart` le mesure sur les écrans à rangée de compteurs.
abstract final class EspaceSigh {
  static const double s2 = 8;
  static const double s3 = 12;
  static const double s4 = 16;
  static const double s5 = 20;
  static const double s6 = 24;

  /// Les écarts admis entre deux blocs empilés.
  static const List<double> rythme = [s2, s3, s4, s5, s6];
}

/// `U.kpiGrid(specs, cols)` : grille gap 12, 4 colonnes en large (2 en dessous de 1024 px, 1 sous 640 px quand `serre`).
/// [selonNombre] : autant de colonnes que de compteurs (quatre au plus) dès 1024 px, deux dès 640 px, une en dessous (consoles de la mère).
/// Toutes les cartes d'une rangée ont la hauteur de la plus haute ([RangeesEgalesSigh]) : un compteur à sous-texte n'allonge jamais seul sa carte.
class KpiGrilleSigh extends StatelessWidget {
  const KpiGrilleSigh({super.key, required this.kpis, this.colonnes, this.selonNombre = false});
  final List<Widget> kpis;
  final int? colonnes;
  final bool selonNombre;

  /// QUATRE CARTES AU PLUS (Direction, 07/12/2026, sans exception) : au-delà de la quatrième carte de la grille, chaque indicateur passe dans la ligne de synthèse dessinée sous la
  /// grille ([SyntheseSigh]) — même libellé, même valeur, aucun calcul retiré. Un enfant qui n'est pas une carte de chiffre reste à sa place.
  static const int cartesVisibles = 4;

  @override
  Widget build(BuildContext context) {
    final cartes = <Widget>[];
    final reste = <(String, String)>[];
    final indices = <String?>[];
    var n = 0;
    for (final k in kpis) {
      if (k is KpiSigh && n >= cartesVisibles) {
        reste.add((k.libelle, k.valeur));
        indices.add(k.indice);
        continue;
      }
      if (k is KpiSigh) n++;
      cartes.add(k);
    }
    final grille = LayoutBuilder(builder: (_, c) {
      final n = colonnes ??
          (selonNombre
              ? (c.maxWidth >= 1024 ? cartes.length.clamp(1, 4) : (c.maxWidth >= 640 ? 2 : 1))
              : (c.maxWidth >= 1024 ? 4 : 2));
      return RangeesEgalesSigh(colonnes: n, enfants: cartes, espace: EspaceSigh.s3);
    });
    if (reste.isEmpty) return grille;
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [grille, SyntheseSigh(elements: reste, indices: indices)]);
  }
}

/// UNE RANGÉE DE CHIFFRES SECONDAIRE, NON CARTÉE (Direction, 07/12/2026 : quatre cartes au plus par écran) : la seconde grille d'un écran devient une ligne de synthèse — mêmes
/// indicateurs (libellé, valeur), même ordre, aucun calcul retiré.
class SyntheseKpisSigh extends StatelessWidget {
  const SyntheseKpisSigh({super.key, required this.kpis});
  final List<Widget> kpis;

  @override
  Widget build(BuildContext context) => SyntheseSigh(
      elements: [for (final k in kpis) if (k is KpiSigh) (k.libelle, k.valeur)], indices: [for (final k in kpis) if (k is KpiSigh) k.indice]);
}

/// LA LIGNE DE SYNTHÈSE NON CARTÉE (Direction, 07/12/2026 : quatre cartes au plus par écran, sans exception) : les indicateurs qui ne tiennent pas dans les quatre cartes se lisent
/// ici, sous la grille, en une ligne de texte « libellé : valeur » (rien n'est retiré du calcul, seule la présentation change). Vide : rien n'est dessiné.
class SyntheseSigh extends StatelessWidget {
  const SyntheseSigh({super.key, required this.elements, this.indices = const []});

  /// (libellé, valeur) dans l'ordre d'affichage.
  final List<(String, String)> elements;

  /// L'indice de chaque élément (même rang que [elements]), dit entre parenthèses après la valeur ; absent ou vide : rien. Rien de ce que la carte disait n'est perdu.
  final List<String?> indices;

  @override
  Widget build(BuildContext context) {
    if (elements.isEmpty) return const SizedBox.shrink();
    const libelle = TextStyle(fontSize: 12, height: 16 / 12, color: JetonsShell.slate500);
    const valeur = TextStyle(fontSize: 12, height: 16 / 12, color: JetonsShell.slate600, fontWeight: FontWeight.w600);
    return Padding(
        key: const Key('kit:synthese'),
        padding: const EdgeInsets.only(top: 8),
        child: Wrap(spacing: 16, runSpacing: 4, children: [
          for (final (i, (l, v)) in elements.indexed)
            Row(mainAxisSize: MainAxisSize.min, children: [
              // Des séparateurs NON constants : chaque texte est une instance propre (un test qui retrouve un texte par son widget n'en voit qu'un).
              // ignore: prefer_const_constructors
              Text(l, style: libelle),
              // ignore: prefer_const_constructors
              Text(' : ', style: libelle),
              Text(v, style: valeur),
              if (i < indices.length && (indices[i] ?? '').trim().isNotEmpty) ...[
                // ignore: prefer_const_constructors
                Text(' (', style: libelle),
                Flexible(child: Text(indices[i]!, style: libelle)),
                // ignore: prefer_const_constructors
                Text(')', style: libelle),
              ],
            ]),
        ]));
  }
}

/// LE SEUL COMPOSANT DE GRILLE DE CARTES : [colonnes] colonnes d'égale largeur, espace 12, et TOUTES les cartes d'une même rangée à la hauteur de la plus haute
/// (jamais une carte plus courte que sa voisine). Les enfants doivent remplir leur hauteur (une carte est un `Container`/`Material` sans hauteur propre).
/// Utilisé par la grille de compteurs ([KpiGrilleSigh]) et par les pages de cartes d'accès ([CarteAccesSigh]).
class RangeesEgalesSigh extends StatelessWidget {
  const RangeesEgalesSigh({super.key, required this.enfants, required this.colonnes, this.espace = 12});
  final List<Widget> enfants;
  final int colonnes;
  final double espace;

  @override
  Widget build(BuildContext context) {
    final n = colonnes < 1 ? 1 : colonnes;
    final rangees = <Widget>[];
    for (var i = 0; i < enfants.length; i += n) {
      if (rangees.isNotEmpty) rangees.add(SizedBox(height: espace));
      rangees.add(IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (var j = 0; j < n; j++) ...[
          if (j > 0) SizedBox(width: espace),
          Expanded(child: i + j < enfants.length ? enfants[i + j] : const SizedBox.shrink()),
        ],
      ])));
    }
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: rangees);
  }
}

/// LA CARTE D'ACCÈS (hubs, pages de cartes, accueil du module d'import, modules de l'aide) : pastille d'icône 40×40 à gauche, titre (2 lignes au plus),
/// description (2 lignes au plus), pied facultatif (1 ligne), flèche à droite. Tout texte plus long est coupé par « … » : rien ne sort de la carte.
/// Placée dans une [RangeesEgalesSigh], elle prend la hauteur de la rangée.
class CarteAccesSigh extends StatelessWidget {
  const CarteAccesSigh({
    super.key,
    required this.titre,
    required this.description,
    required this.icone,
    required this.surClic,
    this.cleCarte,
    this.badge,
    this.pied,
  });
  final String titre;
  final String description;
  final IconData icone;
  final VoidCallback surClic;
  final Key? cleCarte;
  final Widget? badge;
  final String? pied;

  @override
  Widget build(BuildContext context) => Material(
        color: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: const BorderSide(color: JetonsShell.slate200)),
        elevation: 0,
        child: InkWell(
          key: cleCarte,
          borderRadius: BorderRadius.circular(12),
          onTap: surClic,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(color: JetonsShell.navy50, borderRadius: BorderRadius.circular(8)),
                child: Icon(icone, size: 20, color: JetonsShell.navy700),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Flexible(
                        child: Text(titre,
                            key: const Key('kit:carte-acces-titre'),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 14, height: 20 / 14, fontWeight: FontWeight.w600, color: JetonsShell.slate900))),
                    if (badge != null) ...[const SizedBox(width: 8), badge!],
                  ]),
                  const SizedBox(height: 4),
                  Text(description,
                      key: const Key('kit:carte-acces-description'),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12, height: 1.625, color: JetonsShell.slate500)),
                  if (pied != null) ...[
                    const SizedBox(height: 4),
                    Text(pied!,
                        key: const Key('kit:carte-acces-pied'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: JetonsShell.slate400, fontSize: 11, height: 16 / 11)),
                  ],
                ]),
              ),
              const SizedBox(width: 12),
              const Icon(LucideIcons.arrowRight, size: 16, color: JetonsShell.slate300),
            ]),
          ),
        ),
      );
}

/// `K.note` : encadré ton-50 / bordure ton-200, icône ton-600, texte 12/16 ton-900 ; px 12 py 8, rayon 8.
class NoteSigh extends StatelessWidget {
  const NoteSigh(this.texte,
      {super.key, this.ton = TonSigh.info, this.icone = LucideIcons.info});
  final String texte;
  final TonSigh ton;
  final IconData icone;

  @override
  Widget build(BuildContext context) => texte.trim().isEmpty ? const SizedBox.shrink() : Container(
        key: const Key('kit:note'),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
            color: ton.fond50,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: ton.bordure200)),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(
              padding: const EdgeInsets.only(top: 0),
              child: Icon(icone, size: 16, color: ton.icone600)),
          const SizedBox(width: 8),
          Expanded(
              child: Text(texte,
                  style: TextStyle(
                      color: ton.texte900, fontSize: 12, height: 16 / 12))),
        ]),
      );
}

/// `U.empty` : icône 48 dans un disque slate-100, message 14/20 en 500, indice 12/16 ; py 56, px 24, espace 12.
class VideSigh extends StatelessWidget {
  const VideSigh(this.message,
      {super.key, this.indice, this.icone = LucideIcons.inbox, this.action, this.proposerImport = false});
  final String message;
  final String? indice;
  final IconData icone;
  final Widget? action;

  /// Vrai : sans action propre, propose « Importer » si l'écran déclare un jeu d'import (tableau vide d'un module qui importe ses données).
  final bool proposerImport;

  @override
  Widget build(BuildContext context) {
    final act = action ?? (proposerImport ? actionImporterTableauVide(context) : null);
    return Padding(
        key: const Key('kit:vide'),
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 56),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
              key: const Key('kit:vide-icone'),
              width: 48,
              height: 48,
              decoration: const BoxDecoration(
                  color: JetonsShell.slate100, shape: BoxShape.circle),
              child: Icon(icone, size: 24, color: JetonsShell.slate400)),
          const SizedBox(height: 12),
          Text(message,
              textAlign: TextAlign.center,
              style: const TextStyle(
                  color: JetonsShell.slate700,
                  fontSize: 14,
                  height: 20 / 14,
                  fontWeight: FontWeight.w500)),
          if (indice != null) ...[
            const SizedBox(height: 12),
            ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 384),
                child: Text(indice!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        color: JetonsShell.slate500,
                        fontSize: 12,
                        height: 16 / 12))),
          ],
          if (act != null) ...[const SizedBox(height: 12), act],
        ]),
      );
  }
}
